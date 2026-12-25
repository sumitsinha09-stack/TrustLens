"""Train and evaluate the Phase 2 Image Tampering Detector (CASIA2).

Architecture:
  6-channel ResNet18 fusing:
    - Canonical RGB (3 channels, ImageNet-normalized)
    - Error Level Analysis map (3 channels, centered to [-1, 1])

Saved outputs (<project>/backend/models/image/):
  - tamper_detector.pt   (weights + config metadata)
  - metrics.json         (overall test metrics + strict JPG-only subset metrics)
"""

from __future__ import annotations

import json
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import numpy as np
import pandas as pd
import torch
import torch.nn as nn
from PIL import Image
from sklearn.metrics import (
    accuracy_score,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
    roc_auc_score,
)
from torch.utils.data import DataLoader, Dataset
from torchvision import models, transforms

PROJECT_ROOT = Path(__file__).resolve().parents[3]
DATA_DIR = PROJECT_ROOT / "backend" / "data" / "image"
MODELS_DIR = PROJECT_ROOT / "backend" / "models" / "image"

if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

IMAGENET_MEAN = (0.485, 0.456, 0.406)
IMAGENET_STD = (0.229, 0.224, 0.225)
EPOCHS = 8
BATCH_SIZE = 32
LR = 3e-4


def pick_device() -> torch.device:
    if torch.backends.mps.is_available():
        return torch.device("mps")
    if torch.cuda.is_available():
        return torch.device("cuda")
    return torch.device("cpu")


class CasiaDualStreamDataset(Dataset):
    def __init__(self, df: pd.DataFrame, train: bool = False) -> None:
        self.df = df.reset_index(drop=True)
        self.train = train
        self.to_tensor = transforms.ToTensor()
        self.norm_rgb = transforms.Normalize(IMAGENET_MEAN, IMAGENET_STD)
        self.norm_ela = transforms.Normalize((0.5, 0.5, 0.5), (0.5, 0.5, 0.5))

    def __len__(self) -> int:
        return len(self.df)

    def __getitem__(self, idx: int) -> tuple[torch.Tensor, int]:
        row = self.df.iloc[idx]
        with Image.open(PROJECT_ROOT / row["rgb_cache"]) as rgb_im:
            rgb = rgb_im.convert("RGB")
        with Image.open(PROJECT_ROOT / row["ela_cache"]) as ela_im:
            ela = ela_im.convert("RGB")

        # Paired geometric flips preserve pixel alignment between RGB and ELA
        if self.train:
            if torch.rand(1).item() < 0.5:
                rgb = rgb.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
                ela = ela.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            if torch.rand(1).item() < 0.25:
                rgb = rgb.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
                ela = ela.transpose(Image.Transpose.FLIP_TOP_BOTTOM)

        rgb_t = self.norm_rgb(self.to_tensor(rgb))
        ela_t = self.norm_ela(self.to_tensor(ela))
        x = torch.cat([rgb_t, ela_t], dim=0)  # (6, 224, 224)
        return x, int(row["label"])


def build_model(pretrained: bool = True) -> nn.Module:
    weights = models.ResNet18_Weights.DEFAULT if pretrained else None
    model = models.resnet18(weights=weights)

    old_conv = model.conv1
    new_conv = nn.Conv2d(
        in_channels=6,
        out_channels=old_conv.out_channels,
        kernel_size=old_conv.kernel_size,
        stride=old_conv.stride,
        padding=old_conv.padding,
        bias=False,
    )
    if pretrained:
        with torch.no_grad():
            new_conv.weight[:, :3] = old_conv.weight * 0.5
            new_conv.weight[:, 3:] = old_conv.weight * 0.5
    model.conv1 = new_conv

    model.fc = nn.Sequential(
        nn.Dropout(p=0.3),
        nn.Linear(model.fc.in_features, 2),
    )
    return model


@torch.no_grad()
def evaluate_loader(model: nn.Module, loader: DataLoader, device: torch.device) -> dict:
    model.eval()
    y_true: list[int] = []
    y_prob: list[float] = []
    for x, y in loader:
        x = x.to(device)
        logits = model(x)
        probs = torch.softmax(logits, dim=1)[:, 1].cpu().numpy()
        y_true.extend(y.numpy().tolist())
        y_prob.extend(probs.tolist())

    y_true_arr = np.asarray(y_true)
    y_prob_arr = np.asarray(y_prob)
    y_pred_arr = (y_prob_arr >= 0.5).astype(int)

    auc = float(roc_auc_score(y_true_arr, y_prob_arr)) if len(np.unique(y_true_arr)) > 1 else 0.0
    return {
        "count": int(len(y_true_arr)),
        "accuracy": round(float(accuracy_score(y_true_arr, y_pred_arr)), 4),
        "precision_tampered": round(float(precision_score(y_true_arr, y_pred_arr, zero_division=0)), 4),
        "recall_tampered": round(float(recall_score(y_true_arr, y_pred_arr, zero_division=0)), 4),
        "f1_tampered": round(float(f1_score(y_true_arr, y_pred_arr, zero_division=0)), 4),
        "f1_macro": round(float(f1_score(y_true_arr, y_pred_arr, average="macro", zero_division=0)), 4),
        "roc_auc": round(auc, 4),
        "confusion_matrix": confusion_matrix(y_true_arr, y_pred_arr, labels=[0, 1]).tolist(),
    }


def main() -> None:
    torch.manual_seed(42)
    np.random.seed(42)

    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    manifest_path = DATA_DIR / "manifest.csv"
    df = pd.read_csv(manifest_path)

    train_df = df[df["split"] == "train"].copy()
    val_df = df[df["split"] == "val"].copy()
    test_df = df[df["split"] == "test"].copy()
    jpg_test_df = test_df[test_df["orig_ext"].isin([".jpg", ".jpeg"])].copy()

    device = pick_device()
    print(f"Using device: {device} | train={len(train_df)} val={len(val_df)} test={len(test_df)} (jpg_only={len(jpg_test_df)})")

    train_loader = DataLoader(CasiaDualStreamDataset(train_df, train=True), batch_size=BATCH_SIZE, shuffle=True, num_workers=0)
    val_loader = DataLoader(CasiaDualStreamDataset(val_df, train=False), batch_size=BATCH_SIZE, shuffle=False, num_workers=0)
    test_loader = DataLoader(CasiaDualStreamDataset(test_df, train=False), batch_size=BATCH_SIZE, shuffle=False, num_workers=0)
    jpg_test_loader = DataLoader(CasiaDualStreamDataset(jpg_test_df, train=False), batch_size=BATCH_SIZE, shuffle=False, num_workers=0)

    # Balanced class weights
    class_counts = train_df["label"].value_counts().sort_index().to_numpy(dtype=np.float32)
    weights = class_counts.sum() / (2.0 * class_counts)
    class_weights = torch.tensor(weights, dtype=torch.float32, device=device)

    model = build_model(pretrained=True).to(device)
    criterion = nn.CrossEntropyLoss(weight=class_weights, label_smoothing=0.05)
    optimizer = torch.optim.AdamW(model.parameters(), lr=LR, weight_decay=1e-4)
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=EPOCHS)

    best_val_f1 = -1.0
    best_epoch = 0
    ckpt_path = MODELS_DIR / "tamper_detector.pt"
    history: list[dict] = []

    t0 = time.time()
    for epoch in range(1, EPOCHS + 1):
        model.train()
        running_loss = 0.0
        steps = 0
        ep_start = time.time()

        for x, y in train_loader:
            x = x.to(device)
            y = y.to(device)
            optimizer.zero_grad()
            logits = model(x)
            loss = criterion(logits, y)
            loss.backward()
            optimizer.step()
            running_loss += float(loss.item())
            steps += 1

        scheduler.step()
        val_metrics = evaluate_loader(model, val_loader, device)
        avg_loss = round(running_loss / max(1, steps), 4)
        ep_sec = round(time.time() - ep_start, 1)

        history.append(
            {
                "epoch": epoch,
                "train_loss": avg_loss,
                "val_acc": val_metrics["accuracy"],
                "val_f1_macro": val_metrics["f1_macro"],
                "val_roc_auc": val_metrics["roc_auc"],
                "seconds": ep_sec,
            }
        )
        print(
            f"Epoch {epoch}/{EPOCHS} ({ep_sec}s) | loss={avg_loss:.4f} | "
            f"val_acc={val_metrics['accuracy']:.4f} | val_f1_macro={val_metrics['f1_macro']:.4f} | "
            f"val_auc={val_metrics['roc_auc']:.4f}"
        )

        if val_metrics["f1_macro"] > best_val_f1:
            best_val_f1 = val_metrics["f1_macro"]
            best_epoch = epoch
            torch.save(
                {
                    "model_state_dict": model.state_dict(),
                    "architecture": "resnet18_rgb_ela_6ch",
                    "image_size": [224, 224],
                    "labels": ["authentic", "tampered"],
                    "imagenet_mean": IMAGENET_MEAN,
                    "imagenet_std": IMAGENET_STD,
                    "canonical_quality": 95,
                    "ela_quality": 85,
                    "ela_scale": 15.0,
                    "best_epoch": best_epoch,
                    "best_val_f1_macro": best_val_f1,
                },
                ckpt_path,
            )

    total_sec = round(time.time() - t0, 1)
    print(f"\nTraining finished in {total_sec}s. Loading best checkpoint (epoch {best_epoch})...")

    ckpt = torch.load(ckpt_path, map_location=device, weights_only=True)
    model.load_state_dict(ckpt["model_state_dict"])

    test_all = evaluate_loader(model, test_loader, device)
    test_jpg = evaluate_loader(model, jpg_test_loader, device)

    print(
        f"Test (ALL formats, n={test_all['count']}): acc={test_all['accuracy']} | "
        f"f1_macro={test_all['f1_macro']} | f1_tampered={test_all['f1_tampered']} | auc={test_all['roc_auc']}"
    )
    print(
        f"Test (JPG-only,    n={test_jpg['count']}): acc={test_jpg['accuracy']} | "
        f"f1_macro={test_jpg['f1_macro']} | f1_tampered={test_jpg['f1_tampered']} | auc={test_jpg['roc_auc']}"
    )

    metrics = {
        "trained_at": datetime.now(timezone.utc).isoformat(),
        "dataset": "CASIA2",
        "architecture": "resnet18_rgb_ela_6ch",
        "device": str(device),
        "epochs": EPOCHS,
        "best_epoch": best_epoch,
        "training_seconds": total_sec,
        "labels": ["authentic", "tampered"],
        "split_sizes": {
            "train": int(len(train_df)),
            "val": int(len(val_df)),
            "test": int(len(test_df)),
            "test_jpg_only": int(len(jpg_test_df)),
        },
        "test_all": test_all,
        "test_jpg_only": test_jpg,
        "history": history,
        "note": (
            "JPG-only test evaluates authentic .jpg vs tampered .jpg strictly "
            "to verify tampering detection without file-format (.tif vs .jpg) bias."
        ),
    }
    metrics_path = MODELS_DIR / "metrics.json"
    metrics_path.write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    print(f"Saved model -> {ckpt_path.relative_to(PROJECT_ROOT)}")
    print(f"Saved metrics -> {metrics_path.relative_to(PROJECT_ROOT)}")


if __name__ == "__main__":
    main()
