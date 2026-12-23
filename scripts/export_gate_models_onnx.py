"""Export wound-type gate classifier + binary wound segmentation model to ONNX with sidecars.

Usage:
  .venv\\Scripts\\python.exe scripts\\export_gate_models_onnx.py \
    --wound-type-ckpt runs\\kaggle_woundtype_small_20261222-125557\\best.pt \
    --binseg-ckpt runs\\footulcer_binseg_20261222-130044\\best.pt
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
from torchvision import models
from torchvision.models.segmentation import deeplabv3_mobilenet_v3_large

ROOT = Path(__file__).resolve().parents[1]
MEAN = [0.485, 0.456, 0.406]
STD = [0.229, 0.224, 0.225]


def export_wound_type(ckpt_path: Path, out_dir: Path):
    ck = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    classes = ck["classes"]; size = int(ck.get("size", 192))
    arch = ck.get("arch", "mobilenet_v3_small")
    if arch == "mobilenet_v3_large":
        m = models.mobilenet_v3_large(weights=None)
    elif arch == "efficientnet_b0":
        m = models.efficientnet_b0(weights=None)
    else:
        m = models.mobilenet_v3_small(weights=None)
    m.classifier[-1] = nn.Linear(m.classifier[-1].in_features, len(classes))
    m.load_state_dict(ck["model"]); m.eval()
    out = out_dir / "wound_type_gate_v1.onnx"
    dummy = torch.randn(1, 3, size, size)
    torch.onnx.export(m, dummy, str(out), input_names=["input"], output_names=["logits"],
                      dynamic_axes={"input": {0: "batch"}, "logits": {0: "batch"}},
                      opset_version=18, do_constant_folding=True, dynamo=False)
    import onnxruntime as ort
    sess = ort.InferenceSession(str(out), providers=["CPUExecutionProvider"])
    x = np.random.RandomState(0).randn(2, 3, size, size).astype(np.float32)
    with torch.no_grad():
        t = m(torch.from_numpy(x)).numpy()
    o = sess.run(["logits"], {"input": x})[0]
    diff = float(np.max(np.abs(t - o)))
    sidecar = {
        "kind": "wound_type_gate_classifier",
        "onnx_file": out.name, "onnx_size_bytes": out.stat().st_size,
        "checkpoint": str(ckpt_path), "checkpoint_epoch": ck.get("epoch"),
        "classes": classes,
        "class_groups": {
            "normal": ["Normal"], "ulcer_in_scope": ["Diabetic Wounds", "Pressure Wounds", "Venous Wounds"],
            "out_of_scope_v1": ["Burns", "Cut", "Laseration", "Abrasions", "Bruises", "Surgical Wounds"],
        },
        "input": {"name": "input", "shape": ["batch", 3, size, size], "dtype": "float32", "layout": "NCHW",
                  "color": "RGB", "value_range": "0..1 (uint8/255)", "normalization_mean": MEAN,
                  "normalization_std": STD, "resize": f"bilinear resize to {size}x{size} (raw image, no CLAHE)"},
        "output": {"name": "logits", "shape": ["batch", len(classes)], "dtype": "float32",
                   "apply": "softmax; argmax -> classes[i]"},
        "torch_vs_ort_max_abs_diff": diff,
        "metrics_note": "test accuracy 0.913 / macro-F1 0.910 on 447 held-out images (image-level split; Kaggle license Unknown).",
    }
    (out_dir / "wound_type_gate_v1.json").write_text(json.dumps(sidecar, indent=2), encoding="utf-8")
    print(f"exported wound_type_gate: {out} ({out.stat().st_size / 1e6:.2f} MB) diff={diff:.2e}")
    return sidecar


def export_binseg(ckpt_path: Path, out_dir: Path):
    ck = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    classes = ck["classes"]; size = int(ck.get("size", 256))
    m = deeplabv3_mobilenet_v3_large(weights=None, weights_backbone=None, aux_loss=True)
    m.aux_classifier = None
    m.classifier[4] = nn.Conv2d(256, len(classes), kernel_size=1)
    m.load_state_dict(ck["model"]); m.eval()
    out = out_dir / "wound_binseg_v1.onnx"
    dummy = torch.randn(1, 3, size, size)
    torch.onnx.export(m, dummy, str(out), input_names=["input"], output_names=["logits"],
                      dynamic_axes={"input": {0: "batch"}, "logits": {0: "batch"}},
                      opset_version=18, do_constant_folding=True, dynamo=False)
    import onnxruntime as ort
    sess = ort.InferenceSession(str(out), providers=["CPUExecutionProvider"])
    x = np.random.RandomState(0).randn(2, 3, size, size).astype(np.float32)
    with torch.no_grad():
        t = m(torch.from_numpy(x))["out"].numpy()
    o = sess.run(["logits"], {"input": x})[0]
    diff = float(np.max(np.abs(t - o)))
    sidecar = {
        "kind": "binary_wound_region_segmentation",
        "onnx_file": out.name, "onnx_size_bytes": out.stat().st_size,
        "checkpoint": str(ckpt_path), "checkpoint_epoch": ck.get("epoch"),
        "classes": classes,
        "input": {"name": "input", "shape": ["batch", 3, size, size], "dtype": "float32", "layout": "NCHW",
                  "color": "RGB", "value_range": "0..1 (uint8/255)", "normalization_mean": MEAN,
                  "normalization_std": STD, "resize": f"bilinear resize to {size}x{size} (raw image, no CLAHE)"},
        "output": {"name": "logits", "shape": ["batch", len(classes), size, size], "dtype": "float32",
                   "apply": "softmax over dim=1; argmax -> 0 background, 1 wound",
                   "use": "wound_area_percent = mean(prob_wound >= 0.5) * 100; bounding box from mask; resize mask nearest for crops"},
        "torch_vs_ort_max_abs_diff": diff,
        "metrics_note": "validation wound Dice 0.806 / IoU 0.675 on 200 foot-ulcer images; test labels not provided.",
    }
    (out_dir / "wound_binseg_v1.json").write_text(json.dumps(sidecar, indent=2), encoding="utf-8")
    print(f"exported wound_binseg: {out} ({out.stat().st_size / 1e6:.2f} MB) diff={diff:.2e}")
    return sidecar


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--wound-type-ckpt", required=True)
    ap.add_argument("--binseg-ckpt", default="")
    ap.add_argument("--skip-binseg", action="store_true")
    ap.add_argument("--out-dir", default=str(ROOT / "contracts" / "models"))
    args = ap.parse_args()
    out_dir = Path(args.out_dir); out_dir.mkdir(parents=True, exist_ok=True)
    export_wound_type(Path(args.wound_type_ckpt), out_dir)
    if not args.skip_binseg:
        export_binseg(Path(args.binseg_ckpt), out_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
