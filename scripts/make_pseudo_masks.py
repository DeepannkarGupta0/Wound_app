"""Pseudo-label the 600 unlabeled DFU images with the current best tissue model.

Confident pixels only: pixels whose max softmax probability < --conf are set to 255 (ignore).
Outputs masks to data/raw/dfutissuesegnet_pseudo/masks/<stem>.png + manifest.csv
"""
from __future__ import annotations

import argparse
import csv
import json
import sys
import time
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from PIL import Image
from torchvision.models.segmentation import deeplabv3_mobilenet_v3_large

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.train_tissue_seg import CLASSES, MEAN, NUM_CLASSES, STD, IGNORE  # noqa: E402

UNLAB = ROOT / "data" / "raw" / "dfutissuesegnet" / "DFUTissueSegNet-main" / "DFUTissue" / "Unlabeled"
OUT = ROOT / "data" / "raw" / "dfutissuesegnet_pseudo"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ckpt", default=str(ROOT / "runs" / "tissue_seg_combined_ft_20261221-235812" / "best.pt"))
    ap.add_argument("--conf", type=float, default=0.85)
    ap.add_argument("--batch", type=int, default=4)
    args = ap.parse_args()
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    ck = torch.load(args.ckpt, map_location="cpu", weights_only=False)
    size = int(ck.get("size", 256))
    m = deeplabv3_mobilenet_v3_large(weights=None, weights_backbone=None, aux_loss=True)
    m.aux_classifier = None
    m.classifier[4] = nn.Conv2d(256, NUM_CLASSES, kernel_size=1)
    m.load_state_dict(ck["model"]); m.eval().to(device)
    print("model", args.ckpt, "epoch", ck.get("epoch"), "size", size, "device", device)
    imgs = sorted(UNLAB.glob("*.png")) + sorted(UNLAB.glob("*.jpg"))
    (OUT / "masks").mkdir(parents=True, exist_ok=True)
    rows = []
    conf_hist = []
    t0 = time.time()
    # process in batches
    def prep(p: Path):
        with Image.open(p) as im:
            im = im.convert("RGB").resize((size, size), Image.BILINEAR)
            arr = np.array(im, dtype=np.float32) / 255.0
        arr = (arr - np.array(MEAN, np.float32)) / np.array(STD, np.float32)
        return torch.from_numpy(arr.transpose(2, 0, 1)).float()

    for start in range(0, len(imgs), args.batch):
        batch_paths = imgs[start:start + args.batch]
        x = torch.stack([prep(p) for p in batch_paths]).to(device)
        with torch.no_grad():
            probs = F.softmax(m(x)["out"], dim=1)
            conf, pred = probs.max(dim=1)
            pred = pred.cpu().numpy(); conf = conf.cpu().numpy()
        for p, pr, cf in zip(batch_paths, pred, conf):
            mask = pr.astype(np.uint8)
            mask[cf < args.conf] = IGNORE
            out = OUT / "masks" / f"{p.stem}.png"
            Image.fromarray(mask, mode="L").save(out)
            fg = [(mask == c).sum() for c in range(1, NUM_CLASSES)]
            rows.append({"image_id": f"dfu_pseudo_{p.stem}", "image": p.relative_to(ROOT).as_posix(),
                         "mask": out.relative_to(ROOT).as_posix(), "conf_threshold": args.conf,
                         "confident_frac": float((cf >= args.conf).mean()),
                         "fg_pixels": int(sum(fg))})
            conf_hist.append(float((cf >= args.conf).mean()))
        if (start // args.batch) % 25 == 0:
            print(f"  {min(start + args.batch, len(imgs))}/{len(imgs)}  mean_conf_frac={np.mean(conf_hist):.3f}  ({time.time() - t0:.1f}s)", flush=True)
    with (OUT / "manifest.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["image_id", "image", "mask", "conf_threshold", "confident_frac", "fg_pixels"])
        w.writeheader(); w.writerows(rows)
    meta = {"n_images": len(rows), "conf_threshold": args.conf, "ckpt": args.ckpt,
            "mean_confident_frac": float(np.mean(conf_hist)), "size": size, "classes": CLASSES}
    (OUT / "meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print("done:", json.dumps(meta, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
