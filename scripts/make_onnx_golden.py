"""Generate golden ONNX outputs for a few calibration images (integration check).

Usage:
    .venv\\Scripts\\python.exe scripts/make_onnx_golden.py contracts/models/<model>.onnx
Writes <model>_golden.json next to the ONNX: for each sample image_id ->
input PNG path, expected logits + softmax probs + argmax tier.
"""
from __future__ import annotations

import argparse
import csv
import json
from collections import OrderedDict
from pathlib import Path

import numpy as np
import onnxruntime as ort
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("onnx")
    ap.add_argument("--per-tier", type=int, default=1)
    args = ap.parse_args()

    onnx_path = Path(args.onnx)
    contract = json.loads(onnx_path.with_suffix(".json").read_text(encoding="utf-8"))
    mean = np.array(contract["input"]["normalization_mean"], dtype=np.float32)
    std = np.array(contract["input"]["normalization_std"], dtype=np.float32)

    calib_dir = ROOT / "contracts" / "calibration" / contract["preprocess_version"]
    with (calib_dir / "calibration.csv").open(newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))

    # pick first image of each tier, preferring diversity across sources
    chosen: "OrderedDict[str, dict]" = OrderedDict()
    for tier in ("0", "1", "2", "3"):
        cands = [r for r in rows if r["tier"] == tier]
        if cands:
            chosen[tier] = cands[0]

    sess = ort.InferenceSession(str(onnx_path), providers=["CPUExecutionProvider"])
    in_name = contract["input"]["name"]
    out_name = contract["output"]["name"]
    golden = []
    for tier, r in chosen.items():
        img_path = calib_dir / r["calib_image"]
        arr = np.asarray(Image.open(img_path).convert("RGB").resize((224, 224)), dtype=np.float32) / 255.0
        x = ((arr - mean) / std).transpose(2, 0, 1)[None, ...].astype(np.float32)
        logits = sess.run([out_name], {in_name: x})[0][0]
        e = np.exp(logits - logits.max())
        probs = e / e.sum()
        golden.append({
            "image_id": r["image_id"], "tier_true": tier, "source": r["source"],
            "input_png": img_path.relative_to(ROOT).as_posix(),
            "logits": [float(v) for v in logits],
            "probs": [float(v) for v in probs],
            "argmax_tier": int(probs.argmax()),
        })
        print(f"{r['image_id']} (true T{tier}) -> argmax T{int(probs.argmax())} probs={[round(float(p), 4) for p in probs]}")

    out = onnx_path.with_name(onnx_path.stem + "_golden.json")
    out.write_text(json.dumps({
        "onnx_file": onnx_path.name, "preprocess_version": contract["preprocess_version"],
        "note": "Input PNGs are already preprocessed outputs of wound.preprocess.preprocess_rgb; apply /255 + Imagenet normalize. Compare logits/probs with tolerance (e.g. 1e-3 fp32, more for INT8).",
        "cases": golden,
    }, indent=2), encoding="utf-8")
    print("wrote", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
