"""Preprocess CASIA2 into cached canonical RGB + ELA thumbnails and split manifest.

Inputs (read-only):
  <project>/image dataset/CASIA2/Au/
  <project>/image dataset/CASIA2/Tp/
  <project>/image dataset/CASIA2/CASIA 2 Groundtruth/

Outputs:
  <project>/backend/data/image/cache/rgb/*.jpg
  <project>/backend/data/image/cache/ela/*.png
  <project>/backend/data/image/manifest.csv
  <project>/backend/data/image/data_summary.json
"""

from __future__ import annotations

import hashlib
import json
import sys
from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path

import pandas as pd
from sklearn.model_selection import train_test_split

PROJECT_ROOT = Path(__file__).resolve().parents[3]
CASIA_DIR = PROJECT_ROOT / "image dataset" / "CASIA2"
OUT_DIR = PROJECT_ROOT / "backend" / "data" / "image"
RGB_CACHE_DIR = OUT_DIR / "cache" / "rgb"
ELA_CACHE_DIR = OUT_DIR / "cache" / "ela"

if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from backend.ml.image.ela import compute_canonical_rgb_and_ela

IMG_EXTS = {".jpg", ".jpeg", ".png", ".tif", ".tiff", ".bmp"}


def _file_sha1(path: Path) -> str:
    h = hashlib.sha1()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def _process_one(item: tuple[int, Path, int, str, bool]) -> dict | None:
    idx, path, label, label_name, has_gt = item
    file_hash = _file_sha1(path)
    sample_id = f"{label_name}_{idx:05d}_{file_hash[:10]}"
    rgb_path = RGB_CACHE_DIR / f"{sample_id}.jpg"
    ela_path = ELA_CACHE_DIR / f"{sample_id}.png"

    try:
        rgb_img, ela_img, (w, h) = compute_canonical_rgb_and_ela(path)
        rgb_img.save(rgb_path, format="JPEG", quality=95)
        ela_img.save(ela_path, format="PNG")
    except Exception:
        return None

    return {
        "id": sample_id,
        "sha1": file_hash,
        "orig_path": str(path.relative_to(PROJECT_ROOT)),
        "orig_ext": path.suffix.lower(),
        "label": label,
        "label_name": label_name,
        "width": w,
        "height": h,
        "has_gt_mask": int(has_gt),
        "rgb_cache": str(rgb_path.relative_to(PROJECT_ROOT)),
        "ela_cache": str(ela_path.relative_to(PROJECT_ROOT)),
    }


def main() -> None:
    if not CASIA_DIR.exists():
        raise FileNotFoundError(f"CASIA2 folder not found at {CASIA_DIR}")

    RGB_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    ELA_CACHE_DIR.mkdir(parents=True, exist_ok=True)

    au_dir = CASIA_DIR / "Au"
    tp_dir = CASIA_DIR / "Tp"
    gt_dir = CASIA_DIR / "CASIA 2 Groundtruth"

    gt_stems = {
        p.stem.replace("_gt", "")
        for p in gt_dir.iterdir()
        if p.is_file() and p.suffix.lower() in IMG_EXTS
    } if gt_dir.exists() else set()

    tasks: list[tuple[int, Path, int, str, bool]] = []
    idx = 0
    for folder, label, label_name in ((au_dir, 0, "authentic"), (tp_dir, 1, "tampered")):
        for p in sorted(folder.iterdir()):
            if not p.is_file() or p.suffix.lower() not in IMG_EXTS:
                continue
            has_gt = (label == 1) and (p.stem in gt_stems)
            tasks.append((idx, p, label, label_name, has_gt))
            idx += 1

    print(f"Processing {len(tasks)} CASIA2 images -> cached 224x224 canonical RGB + ELA...")
    rows: list[dict] = []
    failed = 0
    done = 0

    with ThreadPoolExecutor(max_workers=8) as pool:
        futures = [pool.submit(_process_one, t) for t in tasks]
        for fut in as_completed(futures):
            res = fut.result()
            done += 1
            if res is None:
                failed += 1
            else:
                rows.append(res)
            if done % 2000 == 0 or done == len(tasks):
                print(f"    {done}/{len(tasks)} processed (failed={failed})")

    df = pd.DataFrame(rows)
    # Deduplicate by exact file SHA-1 (keeping tampered label if collision)
    before_dedup = len(df)
    df = df.sort_values(by=["label", "id"], ascending=[False, True]).drop_duplicates(
        subset=["sha1"], keep="first"
    )
    df = df.sort_values(by="id").reset_index(drop=True)
    duplicates_removed = before_dedup - len(df)

    # Stratified 70 / 15 / 15 split on (label, orig_ext) for honest evaluation
    strat_key = df["label_name"].astype(str) + "_" + df["orig_ext"].astype(str)
    # Fall back to label_name if any rare stratum has < 6 items
    counts = strat_key.value_counts()
    rare = set(counts[counts < 6].index)
    strat_key = strat_key.where(~strat_key.isin(rare), df["label_name"])

    train_idx, temp_idx = train_test_split(
        df.index, test_size=0.30, random_state=42, stratify=strat_key
    )
    val_idx, test_idx = train_test_split(
        temp_idx, test_size=0.50, random_state=42, stratify=strat_key.loc[temp_idx]
    )

    df["split"] = "train"
    df.loc[val_idx, "split"] = "val"
    df.loc[test_idx, "split"] = "test"

    manifest_path = OUT_DIR / "manifest.csv"
    df.to_csv(manifest_path, index=False)

    ext_by_label = {
        k: Counter(df[df["label_name"] == k]["orig_ext"]).most_common()
        for k in ("authentic", "tampered")
    }
    summary = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "dataset": "CASIA2",
        "total_scanned": len(tasks),
        "failed": failed,
        "duplicates_removed": int(duplicates_removed),
        "total_clean": int(len(df)),
        "label_counts": df["label_name"].value_counts().to_dict(),
        "split_counts": df["split"].value_counts().to_dict(),
        "ext_by_label": {k: dict(v) for k, v in ext_by_label.items()},
        "gt_masks_matched": int(df["has_gt_mask"].sum()),
    }
    summary_path = OUT_DIR / "data_summary.json"
    summary_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")

    print(f"\nDone! Clean images: {len(df)} (duplicates_removed={duplicates_removed}, failed={failed})")
    print(f"Splits: {summary['split_counts']} | Labels: {summary['label_counts']}")
    print(f"Saved manifest -> {manifest_path.relative_to(PROJECT_ROOT)}")


if __name__ == "__main__":
    main()
