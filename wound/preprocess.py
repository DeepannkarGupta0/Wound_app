"""Frozen shared preprocessing module — v1.0 (train = serve).

ONE module, ONE version hash. Both training code and the Android app must call
this exact logic (or a port verified against the test vectors produced by
`scripts/make_preprocess_vectors.py`).

Contract (v1):
  input : RGB image (H, W, 3) uint8 — Stage-2 crop (square-ish) OR any RGB image
  steps : 1. optional color constancy (Shades-of-Gray, p=6) on RGB
          2. CLAHE on L channel of LAB (clipLimit, tileGridSize fixed)
          3. resize to (224, 224) RGB uint8 (bilinear)
  output: (224, 224, 3) uint8 RGB, value range 0..255
  on-device tensor: model input wraps this (e.g. /255 or int8 zero-point per model card).

NOTE: changing ANY parameter or step changes `version_hash()` — tag every model
with the hash it was trained under. Mismatch = suspect results.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import cv2
import numpy as np

PARAMS = {
    "output_size": 224,
    "resample": "bilinear",
    "color_constancy": "shades_of_gray",
    "cc_power": 6,
    "cc_eps": 1e-6,
    "clahe_clip_limit": 2.0,
    "clahe_tile_grid": [8, 8],
    "input_dtype": "uint8_rgb",
    "output_dtype": "uint8_rgb",
}

_CODE_PATH = Path(__file__).resolve()


def _version_hash() -> str:
    h = hashlib.sha256()
    h.update(json.dumps(PARAMS, sort_keys=True).encode())
    h.update(_CODE_PATH.read_bytes())
    return h.hexdigest()


VERSION_HASH = _version_hash()
VERSION = f"preprocess-v1-{VERSION_HASH[:12]}"


def shades_of_gray(rgb: np.ndarray, power: int = PARAMS["cc_power"], eps: float = PARAMS["cc_eps"]) -> np.ndarray:
    """Shades-of-Gray color constancy (Finlayson & Trezzi). Deterministic; RGB uint8 -> RGB uint8."""
    x = rgb.astype(np.float32) / 255.0
    x = np.power(np.clip(x, 0.0, 1.0), power)
    illum = np.power(x.mean(axis=(0, 1)), 1.0 / power) + eps
    illum = illum / max(float(illum.max()), eps)
    out = (rgb.astype(np.float32) / illum[None, None, :])
    return np.clip(out, 0, 255).astype(np.uint8)


def clahe_lab(rgb: np.ndarray, clip_limit: float = PARAMS["clahe_clip_limit"], tile=(8, 8)) -> np.ndarray:
    lab = cv2.cvtColor(rgb, cv2.COLOR_RGB2LAB)
    clahe = cv2.createCLAHE(clipLimit=clip_limit, tileGridSize=tuple(tile))
    lab[:, :, 0] = clahe.apply(lab[:, :, 0])
    return cv2.cvtColor(lab, cv2.COLOR_LAB2RGB)


def preprocess_rgb(rgb: np.ndarray, size: int = PARAMS["output_size"]) -> np.ndarray:
    """rgb: (H, W, 3) uint8 RGB. Returns (size, size, 3) uint8 RGB."""
    if rgb.ndim != 3 or rgb.shape[2] != 3:
        raise ValueError(f"expected HxWx3 RGB, got shape {rgb.shape}")
    if rgb.dtype != np.uint8:
        raise ValueError(f"expected uint8 RGB, got {rgb.dtype}")
    x = shades_of_gray(rgb)
    x = clahe_lab(x)
    x = cv2.resize(x, (size, size), interpolation=cv2.INTER_LINEAR)
    return x


def load_rgb(path: str | Path) -> np.ndarray:
    """Load image as RGB uint8, honoring EXIF orientation and flattening alpha/grayscale."""
    path = str(path)
    raw = np.fromfile(path, dtype=np.uint8)
    bgr = cv2.imdecode(raw, cv2.IMREAD_UNCHANGED)
    if bgr is None:
        raise ValueError(f"could not decode image: {path}")
    if bgr.ndim == 2:
        bgr = cv2.cvtColor(bgr, cv2.COLOR_GRAY2BGR)
    if bgr.shape[2] == 4:
        # composite RGBA over white so alpha does not become black
        alpha = bgr[:, :, 3:4].astype(np.float32) / 255.0
        bgr = (bgr[:, :, :3].astype(np.float32) * alpha + 255.0 * (1 - alpha)).astype(np.uint8)
    rgb = cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
    # EXIF orientation (PIL-free: let Pillow handle orientation if available)
    try:
        from PIL import Image, ImageOps
        with Image.open(path) as im:
            exif = im.getexif()
            if exif and exif.get(0x0112, 1) != 1:
                oriented = ImageOps.exif_transpose(im).convert("RGB")
                return np.asarray(oriented, dtype=np.uint8)
    except Exception:
        pass
    return rgb


def preprocess_file(path: str | Path) -> np.ndarray:
    return preprocess_rgb(load_rgb(path))


def info() -> dict:
    return {"version": VERSION, "version_hash": VERSION_HASH, "params": PARAMS}


if __name__ == "__main__":
    import sys
    print(json.dumps(info(), indent=2))
    if len(sys.argv) > 1:
        out = preprocess_file(sys.argv[1])
        print("output:", out.shape, out.dtype, "min/max/mean:", int(out.min()), int(out.max()), round(float(out.mean()), 2))
