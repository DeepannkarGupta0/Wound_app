"""Export the new TWA models (tissue segmentation + wound-bed attributes) to ONNX
with sidecar contract JSONs and verify PyTorch <-> ONNXRuntime parity.

Usage:
    .venv\\Scripts\\python.exe scripts\\export_twa_onnx.py \
      --tissue-ckpt runs/tissue_seg_.../best.pt \
      --attrs-ckpt runs/twa_attrs_.../best.pt \
      --out-dir contracts/models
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
sys.path.insert(0, str(ROOT))
try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass

MEAN = [0.485, 0.456, 0.406]
STD = [0.229, 0.224, 0.225]


def verify(sess, x, torch_out, in_name, out_name):
    ort_out = sess.run([out_name], {in_name: x})[0]
    return float(np.max(np.abs(torch_out - ort_out)))


def export_tissue(ckpt_path: Path, out_dir: Path, name: str = "twa_tissue_seg_v1") -> dict:
    ck = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    classes = ck.get("classes", ["background", "epithelial", "slough", "granulation", "necrotic"])
    size = int(ck.get("size", 256))
    m = deeplabv3_mobilenet_v3_large(weights=None, weights_backbone=None, aux_loss=True)
    m.aux_classifier = None
    m.classifier[4] = nn.Conv2d(256, len(classes), kernel_size=1)
    m.load_state_dict(ck["model"])
    m.eval()
    out = out_dir / f"{name}.onnx"
    dummy = torch.randn(1, 3, size, size)
    torch.onnx.export(m, dummy, str(out), input_names=["input"], output_names=["logits"],
                      dynamic_axes={"input": {0: "batch"}, "logits": {0: "batch"}},
                      opset_version=18, do_constant_folding=True, dynamo=False)
    import onnxruntime as ort
    sess = ort.InferenceSession(str(out), providers=["CPUExecutionProvider"])
    x = np.random.RandomState(0).randn(2, 3, size, size).astype(np.float32)
    with torch.no_grad():
        t_out = m(torch.from_numpy(x))["out"].numpy()
    diff = verify(sess, x, t_out, "input", "logits")
    sidecar = {
        "kind": "twa_tissue_segmentation",
        "onnx_file": out.name, "onnx_size_bytes": out.stat().st_size,
        "checkpoint": str(ckpt_path), "checkpoint_epoch": ck.get("epoch"),
        "classes": classes,
        "ignore_index_training_only": 255,
        "input": {
            "name": "input", "shape": ["batch", 3, size, size], "dtype": "float32", "layout": "NCHW",
            "color": "RGB", "value_range": "0..1 (uint8/255)",
            "normalization_mean": MEAN, "normalization_std": STD,
            "resize": "bilinear resize of the RGB image to size x size (no CLAHE/color-constancy; raw resized image)",
            "note": "Trained on LUTSeg + DFUTissueSegNet images resized 256x256; masks nearest-neighbour only during training.",
        },
        "output": {
            "name": "logits", "shape": ["batch", len(classes), size, size], "dtype": "float32",
            "apply": "softmax over channel dim (dim=1)",
            "tissue_percent": "sum softmax probabilities (or argmax counts) per class over foreground classes [1..4]; class 0 is background",
            "label_map": {"1": "epithelial (TWA epithelialising/pink-white)", "2": "slough",
                           "3": "granulation", "4": "necrotic", "0": "background"},
        },
        "torch_vs_ort_max_abs_diff": diff,
        "metrics_note": "baseline trained 21 Dec 2026 on small data; research/decision-support only, not diagnosis.",
    }
    (out_dir / f"{name}.json").write_text(json.dumps(sidecar, indent=2), encoding="utf-8")
    print(f"exported tissue seg: {out} ({out.stat().st_size / 1e6:.2f} MB) diff={diff:.2e}")
    return sidecar


def build_attrs_model(arch: str, splits: list[int]):
    if arch == "mobilenet_v3_small":
        m = models.mobilenet_v3_small(weights=None)
    elif arch == "mobilenet_v3_large":
        m = models.mobilenet_v3_large(weights=None)
    elif arch == "efficientnet_b0":
        m = models.efficientnet_b0(weights=None)
    elif arch == "efficientnet_b1":
        m = models.efficientnet_b1(weights=None)
    else:
        raise ValueError(arch)
    if arch.startswith("mobilenet"):
        in_f = m.classifier[-1].in_features
        m.classifier[-1] = nn.Linear(in_f, sum(splits))
    else:
        in_f = m.classifier[-1].in_features
        m.classifier[-1] = nn.Linear(in_f, sum(splits))
    return m


def export_attrs(ckpt_path: Path, out_dir: Path, name: str = "twa_attrs_v1") -> dict:
    ck = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    arch = ck["arch"]; splits = ck["splits"]; vocabs = ck["vocabs"]
    size = int(ck.get("size", 224))
    m = build_attrs_model(arch, splits)
    m.load_state_dict(ck["model"])
    m.eval()
    out = out_dir / f"{name}.onnx"
    dummy = torch.randn(1, 3, size, size)
    torch.onnx.export(m, dummy, str(out), input_names=["input"], output_names=["logits"],
                      dynamic_axes={"input": {0: "batch"}, "logits": {0: "batch"}},
                      opset_version=18, do_constant_folding=True, dynamo=False)
    import onnxruntime as ort
    sess = ort.InferenceSession(str(out), providers=["CPUExecutionProvider"])
    x = np.random.RandomState(0).randn(2, 3, size, size).astype(np.float32)
    with torch.no_grad():
        t_out = m(torch.from_numpy(x)).numpy()
    diff = verify(sess, x, t_out, "input", "logits")
    attrs = list(vocabs.keys())
    sidecar = {
        "kind": "twa_wound_bed_attributes",
        "onnx_file": out.name, "onnx_size_bytes": out.stat().st_size,
        "checkpoint": str(ckpt_path), "checkpoint_epoch": ck.get("epoch"), "arch": arch,
        "input": {
            "name": "input", "shape": ["batch", 3, size, size], "dtype": "float32", "layout": "NCHW",
            "color": "RGB", "value_range": "0..1 (uint8/255)",
            "normalization_mean": MEAN, "normalization_std": STD,
            "resize": f"bilinear resize to {size}x{size} (raw image; no CLAHE)",
        },
        "output": {
            "name": "logits", "dtype": "float32", "layout": "concatenated attribute logits",
            "attribute_order": attrs,
            "logit_slice_lengths": splits,
            "vocabularies": vocabs,
            "apply": "softmax per attribute slice; argmax gives predicted class",
        },
        "torch_vs_ort_max_abs_diff": diff,
        "metrics_note": "baseline trained 21 Dec 2026 on WoundcareVQA (social-media wound images with expert labels); research only. Low macro-F1 on rare classes.",
    }
    (out_dir / f"{name}.json").write_text(json.dumps(sidecar, indent=2), encoding="utf-8")
    print(f"exported attrs: {out} ({out.stat().st_size / 1e6:.2f} MB) diff={diff:.2e}")
    return sidecar


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tissue-ckpt", default="")
    ap.add_argument("--attrs-ckpt", default="")
    ap.add_argument("--out-dir", default=str(ROOT / "contracts" / "models"))
    ap.add_argument("--tissue-name", default="twa_tissue_seg_v1")
    ap.add_argument("--attrs-name", default="twa_attrs_v1")
    ap.add_argument("--skip-tissue", action="store_true")
    ap.add_argument("--skip-attrs", action="store_true")
    args = ap.parse_args()
    out_dir = Path(args.out_dir); out_dir.mkdir(parents=True, exist_ok=True)
    if not args.skip_tissue:
        export_tissue(Path(args.tissue_ckpt), out_dir, args.tissue_name)
    if not args.skip_attrs:
        export_attrs(Path(args.attrs_ckpt), out_dir, args.attrs_name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
