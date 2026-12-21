"""Evaluate / ensemble tissue segmentation checkpoints (LUTSeg val + DFU test) with optional flip TTA.

Usage:
  .venv\\Scripts\\python.exe scripts\\eval_tissue_ensemble.py --ckpts runs\\v1\\best.pt runs\\v2\\best.pt --tta
Averages softmax probabilities across models at the evaluation resolution (256x256) and reports
per-class Dice + dominant-tissue accuracy overall and per source.
"""
from __future__ import annotations

import argparse
import json
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from PIL import Image
from torchvision.models.segmentation import deeplabv3_mobilenet_v3_large

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.train_tissue_seg import (CLASSES, IGNORE, NUM_CLASSES, load_samples, metrics_from_cm,  # noqa: E402
                                       update_confusion, MEAN, STD)

EVAL_SIZE = 256


def build_model(ckpt_path: Path, device):
    ck = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    m = deeplabv3_mobilenet_v3_large(weights=None, weights_backbone=None, aux_loss=True)
    m.aux_classifier = None
    m.classifier[4] = nn.Conv2d(256, NUM_CLASSES, kernel_size=1)
    m.load_state_dict(ck["model"])
    m.eval().to(device)
    return m, int(ck.get("size", 256)), ck.get("epoch")


def load_eval_item(s: dict):
    im = Image.open(s["image"])
    try:
        if im.format == "JPEG":
            im.draft("RGB", (512, 512))
        img = im.convert("RGB")
    finally:
        im.close()
    msk = Image.open(s["mask"])
    try:
        if msk.mode == "P":
            msk = msk.convert("L")
        msk = msk.resize((EVAL_SIZE, EVAL_SIZE), Image.NEAREST)
        m_arr = np.array(msk, dtype=np.int64)
    finally:
        msk.close()
    lut = np.full(256, IGNORE, dtype=np.int64)
    for k, v in s["map"].items():
        lut[k] = v
    m_arr = lut[np.clip(m_arr, 0, 255)]
    return img, m_arr


@torch.no_grad()
def infer_probs(model, img: Image.Image, size: int, device, tta: bool) -> np.ndarray:
    im = img.resize((size, size), Image.BILINEAR)
    arr = np.array(im, dtype=np.float32) / 255.0
    arr = (arr - np.array(MEAN, dtype=np.float32)) / np.array(STD, dtype=np.float32)
    x = torch.from_numpy(arr.transpose(2, 0, 1)[None]).float().to(device)
    probs = F.softmax(model(x)["out"], dim=1)
    if tta:
        for dims in ((2,), (3,), (2, 3)):
            out = model(torch.flip(x, dims))["out"]
            # un-flip the output before averaging probabilities
            out = torch.flip(out, dims)
            probs = probs + F.softmax(out, dim=1)
        probs = probs / 4.0
    probs = F.interpolate(probs, size=(EVAL_SIZE, EVAL_SIZE), mode="bilinear", align_corners=False)
    return probs[0].cpu().numpy()  # [C,H,W]


def evaluate_probs(probs_by_item, items, labels_arr):
    cm = np.zeros((NUM_CLASSES, NUM_CLASSES), dtype=np.int64)
    dom_c = 0; dom_t = 0; errs = []
    per_src = defaultdict(lambda: [np.zeros((NUM_CLASSES, NUM_CLASSES), dtype=np.int64), 0, 0, []])
    for key, (s, gt, _img) in items.items():
        pred = probs_by_item[key].argmax(0)
        update_confusion(cm, pred, gt)
        tc = np.array([(gt == c).sum() for c in range(1, NUM_CLASSES)], dtype=np.float64)
        pc = np.array([(pred == c).sum() for c in range(1, NUM_CLASSES)], dtype=np.float64)
        if tc.sum() > 0:
            dom_t += 1; dom_c += int(tc.argmax() == pc.argmax())
            e = float(np.abs(tc / tc.sum() - pc / max(pc.sum(), 1)).mean()); errs.append(e)
            src = per_src[s["source"] + ":" + s["split"]]
            update_confusion(src[0], pred, gt); src[1] += 1; src[2] += int(tc.argmax() == pc.argmax()); src[3].append(e)
    m = metrics_from_cm(cm)
    out = {"mdice": m["mean_foreground_dice"],
           "dice": {k: v["dice"] for k, v in m["per_class"].items()},
           "dom_acc": dom_c / dom_t if dom_t else None, "dom": f"{dom_c}/{dom_t}",
           "comp_mae": float(np.mean(errs)) if errs else None,
           "by_source": {k: {"mdice": metrics_from_cm(v[0])["mean_foreground_dice"],
                             "dice": {c: metrics_from_cm(v[0])["per_class"][c]["dice"] for c in CLASSES},
                             "dom_acc": v[2] / v[1] if v[1] else None, "n": v[1]}
                         for k, v in per_src.items()}}
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ckpts", nargs="+", required=True)
    ap.add_argument("--tta", action="store_true")
    ap.add_argument("--out", default="")
    args = ap.parse_args()
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    samples = [s for s in load_samples() if s["split"] in ("val", "test")]
    print("eval samples:", {sp: sum(1 for s in samples if s["split"] == sp) for sp in ("val", "test")}, "device:", device)

    # load images once
    items = {}
    for s in samples:
        img, gt = load_eval_item(s)
        items[s["id"]] = (s, gt, img)
    print("loaded", len(items), "items")

    all_probs = []
    for ckpt in args.ckpts:
        ckpt_path = Path(ckpt)
        model, size, epoch = build_model(ckpt_path, device)
        probs = {}
        for key, (s, gt, img) in items.items():
            probs[key] = infer_probs(model, img, size, device, args.tta)
        all_probs.append(probs)
        res = evaluate_probs(probs, items, None)
        print(f"{ckpt_path.parent.name:35s} (ep{epoch}, sz{size}) val(30) mDice={res['by_source']['LUTSeg:val']['mdice']:.3f} dom={res['by_source']['LUTSeg:val']['dom_acc']:.3f} | "
              f"DFU test mDice={res['by_source']['DFUTissueSegNet:test']['mdice']:.3f} dom={res['by_source']['DFUTissueSegNet:test']['dom_acc']:.3f} | "
              f"all dom={res['dom_acc']:.3f} mae={res['comp_mae']:.3f}")
        print("   LUTSeg val dice:", {k: round(v, 3) if v is not None else None for k, v in res['by_source']['LUTSeg:val']['dice'].items()})
        del model
        torch.cuda.empty_cache()
    if len(args.ckpts) > 1:
        ens = {k: sum(p[k] for p in all_probs) / len(all_probs) for k in items}
        res = evaluate_probs(ens, items, None)
        print(f"{'ENSEMBLE':35s} (n={len(args.ckpts)}) val(30) mDice={res['by_source']['LUTSeg:val']['mdice']:.3f} dom={res['by_source']['LUTSeg:val']['dom_acc']:.3f} | "
              f"DFU test mDice={res['by_source']['DFUTissueSegNet:test']['mdice']:.3f} dom={res['by_source']['DFUTissueSegNet:test']['dom_acc']:.3f} | "
              f"all dom={res['dom_acc']:.3f} mae={res['comp_mae']:.3f}")
        print("   LUTSeg val dice:", {k: round(v, 3) if v is not None else None for k, v in res['by_source']['LUTSeg:val']['dice'].items()})
        print("   DFU test dice:", {k: round(v, 3) if v is not None else None for k, v in res['by_source']['DFUTissueSegNet:test']['dice'].items()})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
