"""Export a trained Stage-2 classifier checkpoint to ONNX + sidecar contract JSON.

Usage:
    .venv\\Scripts\\python.exe scripts/export_onnx.py runs/classifier_.../best.pt
    .venv\\Scripts\\python.exe scripts/export_onnx.py <ckpt> --out contracts/models/classifier_v1.onnx

Outputs:
  <out>.onnx            # float32 NCHW 1x3x224x224, input 'input', output 'logits' (N,4)
  <out>.json            # tensor contract + preprocessing version + label order + normalization
Verifies ONNX Runtime output matches PyTorch on random input.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
import torch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
try:  # torch's exporter prints emoji progress lines; Windows cp1252 stdout would crash
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass
from scripts.train_classifier import build_model, IMAGENET_MEAN, IMAGENET_STD  # noqa: E402


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("ckpt")
    ap.add_argument("--out", default=None)
    ap.add_argument("--opset", type=int, default=18)
    args = ap.parse_args()

    ckpt_path = Path(args.ckpt)
    ckpt = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    arch = ckpt["arch"]
    model = build_model(arch, 4)
    model.load_state_dict(ckpt["model"])
    model.eval()

    out = Path(args.out) if args.out else ROOT / "contracts" / "models" / f"classifier_{arch}_ep{ckpt.get('epoch', 'x')}.onnx"
    out.parent.mkdir(parents=True, exist_ok=True)

    dummy = torch.randn(1, 3, 224, 224)
    torch.onnx.export(
        model, dummy, str(out),
        input_names=["input"], output_names=["logits"],
        dynamic_axes={"input": {0: "batch"}, "logits": {0: "batch"}},
        opset_version=args.opset, do_constant_folding=True,
        dynamo=False,
    )

    # verify parity with onnxruntime
    import onnxruntime as ort
    sess = ort.InferenceSession(str(out), providers=["CPUExecutionProvider"])
    x = np.random.RandomState(0).randn(2, 3, 224, 224).astype(np.float32)
    with torch.no_grad():
        torch_out = model(torch.from_numpy(x)).numpy()
    ort_out = sess.run(None, {"input": x})[0]
    max_diff = float(np.max(np.abs(torch_out - ort_out)))

    contract = {
        "kind": "stage2_classifier",
        "onnx_file": out.name,
        "onnx_size_bytes": out.stat().st_size,
        "arch": arch,
        "checkpoint": str(ckpt_path),
        "checkpoint_epoch": ckpt.get("epoch"),
        "preprocess_version": ckpt.get("preprocess_version"),
        "input": {
            "name": "input", "shape": ["batch", 3, 224, 224], "dtype": "float32", "layout": "NCHW",
            "color": "RGB", "value_range": "0..1 (divide uint8 by 255)",
            "normalization_mean": IMAGENET_MEAN, "normalization_std": IMAGENET_STD,
            "source": "output of wound.preprocess.preprocess_rgb() -> uint8 224x224 RGB",
        },
        "output": {
            "name": "logits", "shape": ["batch", 4], "dtype": "float32",
            "label_order": ["0 = T0 healthy", "1 = T1 healing", "2 = T2 warning", "3 = T3 urgent"],
            "apply_softmax": True,
        },
        "torch_vs_ort_max_abs_diff": max_diff,
    }
    sidecar = out.with_suffix(".json")
    sidecar.write_text(json.dumps(contract, indent=2), encoding="utf-8")
    print(f"exported: {out} ({out.stat().st_size / 1e6:.2f} MB)")
    print(f"sidecar : {sidecar}")
    print(f"torch vs onnxruntime max abs diff: {max_diff:.2e}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
