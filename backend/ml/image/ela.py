"""Reusable image normalization and Error Level Analysis (ELA) utilities.

Shared by CASIA2 preprocessing/training and FastAPI inference endpoints.
Canonical JPEG re-encoding helps reduce file-format leakage (.tif vs .jpg)
between authentic and tampered datasets.
"""

from __future__ import annotations

import io
from pathlib import Path
from typing import Union

import numpy as np
from PIL import Image, ImageChops, ImageEnhance

IMAGE_SIZE = (224, 224)
MAX_ELA_SIDE = 1024


def load_rgb_image(source: Union[str, Path, bytes]) -> Image.Image:
    """Open an image path or raw bytes and return an RGB PIL Image."""
    if isinstance(source, (bytes, bytearray)):
        with Image.open(io.BytesIO(source)) as img:
            return img.convert("RGB")
    with Image.open(source) as img:
        return img.convert("RGB")


def _cap_size(img: Image.Image, max_side: int = MAX_ELA_SIDE) -> Image.Image:
    w, h = img.size
    if max(w, h) <= max_side:
        return img
    scale = max_side / float(max(w, h))
    new_size = (max(1, int(round(w * scale))), max(1, int(round(h * scale))))
    return img.resize(new_size, Image.Resampling.BILINEAR)


def _jpeg_roundtrip(img: Image.Image, quality: int) -> Image.Image:
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=quality, subsampling=0)
    buf.seek(0)
    with Image.open(buf) as decoded:
        return decoded.convert("RGB")


def compute_canonical_rgb_and_ela(
    source: Union[str, Path, bytes],
    size: tuple[int, int] = IMAGE_SIZE,
    canonical_quality: int = 95,
    ela_quality: int = 85,
    ela_scale: float = 15.0,
) -> tuple[Image.Image, Image.Image, tuple[int, int]]:
    """Return (canonical_rgb_224, ela_224, (orig_width, orig_height)).

    1. Converts input to RGB and caps huge images at 1024px max side.
    2. Passes image through a canonical JPEG (Q=95) so lossless formats (.tif/.bmp)
       and .jpg share a comparable baseline before ELA computation.
    3. Computes pixel-wise difference against a Q=85 re-compression, amplified by
       `ela_scale` (clipped to 0..255).
    4. Resizes both RGB and ELA maps to `size`.
    """
    raw = load_rgb_image(source)
    orig_size = raw.size
    capped = _cap_size(raw, MAX_ELA_SIDE)

    # Canonical RGB baseline (reduces format artifact bias)
    canonical = _jpeg_roundtrip(capped, canonical_quality)
    recompressed = _jpeg_roundtrip(canonical, ela_quality)

    diff = ImageChops.difference(canonical, recompressed)
    arr = np.asarray(diff, dtype=np.float32) * ela_scale
    arr = np.clip(arr, 0, 255).astype(np.uint8)
    ela_full = Image.fromarray(arr, mode="RGB")

    rgb_out = canonical.resize(size, Image.Resampling.BILINEAR)
    ela_out = ela_full.resize(size, Image.Resampling.BILINEAR)
    return rgb_out, ela_out, orig_size


def make_visual_ela_bytes(
    source: Union[str, Path, bytes],
    ela_quality: int = 90,
) -> bytes:
    """Create a contrast-normalized PNG ELA heatmap for UI display."""
    raw = _cap_size(load_rgb_image(source), MAX_ELA_SIDE)
    recompressed = _jpeg_roundtrip(raw, ela_quality)
    diff = ImageChops.difference(raw, recompressed)
    extrema = diff.getextrema()
    max_diff = max(ex[1] for ex in extrema) or 1
    scale = 255.0 / max_diff
    enhanced = ImageEnhance.Brightness(diff).enhance(scale)
    buf = io.BytesIO()
    enhanced.save(buf, format="PNG")
    return buf.getvalue()
