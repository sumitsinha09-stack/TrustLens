"""Inference wrapper for the Phase 2 Image Tampering Detector (CASIA2).

Ready for direct use inside FastAPI endpoints and CLI verification.
"""

from __future__ import annotations

import sys
from pathlib import Path
from typing import Any, Union

import pandas as pd
import torch
from torchvision import transforms

PROJECT_ROOT = Path(__file__).resolve().parents[3]
MODELS_DIR = PROJECT_ROOT / "backend" / "models" / "image"
DATA_DIR = PROJECT_ROOT / "backend" / "data" / "image"

if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from backend.ml.image.ela import compute_canonical_rgb_and_ela
from backend.ml.image.train import build_model, pick_device


class ImageTamperDetector:
    """Loads the trained RGB+ELA ResNet18 model for tampering detection."""

    def __init__(self, model_path: Path = MODELS_DIR / "tamper_detector.pt") -> None:
        self.device = pick_device()
        ckpt = torch.load(model_path, map_location=self.device, weights_only=True)
        self.labels: list[str] = ckpt["labels"]
        self.image_size = tuple(ckpt["image_size"])
        self.canonical_quality = int(ckpt["canonical_quality"])
        self.ela_quality = int(ckpt["ela_quality"])
        self.ela_scale = float(ckpt["ela_scale"])

        self.model = build_model(pretrained=False)
        self.model.load_state_dict(ckpt["model_state_dict"])
        self.model.to(self.device)
        self.model.eval()

        self.to_tensor = transforms.ToTensor()
        self.norm_rgb = transforms.Normalize(ckpt["imagenet_mean"], ckpt["imagenet_std"])
        self.norm_ela = transforms.Normalize((0.5, 0.5, 0.5), (0.5, 0.5, 0.5))

    @torch.no_grad()
    def predict(self, source: Union[str, Path, bytes]) -> dict[str, Any]:
        rgb_img, ela_img, (w, h) = compute_canonical_rgb_and_ela(
            source,
            size=self.image_size,
            canonical_quality=self.canonical_quality,
            ela_quality=self.ela_quality,
            ela_scale=self.ela_scale,
        )
        rgb_t = self.norm_rgb(self.to_tensor(rgb_img))
        ela_t = self.norm_ela(self.to_tensor(ela_img))
        x = torch.cat([rgb_t, ela_t], dim=0).unsqueeze(0).to(self.device)

        logits = self.model(x)
        probs_arr = torch.softmax(logits, dim=1)[0].cpu().tolist()
        probs = {label: round(float(p), 4) for label, p in zip(self.labels, probs_arr)}
        tampered_score = probs["tampered"]
        verdict = "tampered" if tampered_score >= 0.5 else "authentic"
        risk_level = (
            "high" if tampered_score >= 0.75 else "medium" if tampered_score >= 0.45 else "low"
        )
        return {
            "modality": "image_tampering",
            "verdict": verdict,
            "risk_level": risk_level,
            "confidence": probs[verdict],
            "tampered_score": tampered_score,
            "probabilities": probs,
            "image_dimensions": {"width": w, "height": h},
            "red_flags": (
                ["Detected compression/editing inconsistencies across image regions (RGB+ELA)"]
                if verdict == "tampered"
                else []
            ),
        }


def _run_demo() -> None:
    detector = ImageTamperDetector()
    manifest = pd.read_csv(DATA_DIR / "manifest.csv")
    test_df = manifest[manifest["split"] == "test"]
    samples = pd.concat(
        [
            test_df[test_df["label"] == 0].head(2),
            test_df[(test_df["label"] == 1) & (test_df["orig_ext"] == ".jpg")].head(2),
            test_df[(test_df["label"] == 1) & (test_df["orig_ext"] == ".tif")].head(1),
        ]
    )
    print(f"=== Image Tampering Predictions (device={detector.device}) ===")
    for _, row in samples.iterrows():
        path = PROJECT_ROOT / row["orig_path"]
        res = detector.predict(path)
        print(
            f"  [{row['label_name']:9s} {row['orig_ext']:4s}] -> "
            f"verdict={res['verdict']:9s} | score={res['tampered_score']:.4f} | "
            f"risk={res['risk_level']} | {Path(row['orig_path']).name}"
        )


if __name__ == "__main__":
    _run_demo()
