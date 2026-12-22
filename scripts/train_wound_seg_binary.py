"""Binary wound-region segmentation (wound vs background) on Kaggle footulcer dataset
(FootUlcer: train 810 with masks, validation 200 with masks, test 200 no masks).

Model: DeepLabV3 + MobileNetV3-Large (COCO-pretrained), 256x256, 2 classes (0 bg, 1 wound).
Useful for: Stage-1 wound crop / wound area %, healthy gate.

Usage: .venv\\Scripts\\python.exe scripts\\train_wound_seg_binary.py --epochs 6 --batch 4 --workers 0
"""
from __future__ import annotations

import argparse
import gc
import json
import random
import time
from datetime import datetime
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from PIL import Image
from torch.utils.data import DataLoader, Dataset
from torchvision.models.segmentation import DeepLabV3_MobileNet_V3_Large_Weights, deeplabv3_mobilenet_v3_large

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "data" / "raw" / "kaggle_footulcer" / "FootUlcer"
MEAN = [0.485, 0.456, 0.406]
STD = [0.229, 0.224, 0.225]
SIZE = 256


class BinSegDataset(Dataset):
    def __init__(self, split, size, train=False):
        self.split = split; self.size = size; self.train = train
        idir = BASE / split / "images"; ldir = BASE / split / "labels"
        if not idir.exists():
            idir = BASE / split
        self.images = sorted([p for p in (BASE / split / "images").glob("*") if p.suffix.lower() in (".png", ".jpg", ".jpeg")])
        self.labels = sorted([p for p in (BASE / split / "labels").glob("*.png") if True]) if ldir.exists() else []

    def __len__(self):
        return len(self.images)

    def __getitem__(self, i):
        p = self.images[i]
        im = Image.open(p)
        try:
            img = np.array(im.convert("RGB").resize((self.size, self.size), Image.BILINEAR), dtype=np.float32) / 255.0
        finally:
            im.close()
        mp = BASE / self.split / "labels" / f"{p.stem}.png"
        if mp.exists():
            mm = Image.open(mp)
            try:
                m = np.array(mm.convert("L").resize((self.size, self.size), Image.NEAREST), dtype=np.int64)
                m = (m > 127).astype(np.int64)
            finally:
                mm.close()
        else:
            m = np.zeros((self.size, self.size), dtype=np.int64)
        if self.train:
            if random.random() < 0.5:
                img = img[:, ::-1].copy(); m = m[:, ::-1].copy()
            if random.random() < 0.5:
                img = img[::-1].copy(); m = m[::-1].copy()
            if random.random() < 0.5:
                a = random.uniform(0.9, 1.1); b = random.uniform(-0.05, 0.05)
                img = np.clip(img * a + b, 0, 1)
        img = (img - np.array(MEAN, dtype=np.float32)) / np.array(STD, dtype=np.float32)
        return torch.from_numpy(img.transpose(2, 0, 1)).float(), torch.from_numpy(m).long()


def dice_loss(logits, target):
    probs = F.softmax(logits, dim=1)[:, 1]
    t = target.float()
    inter = (probs * t).sum()
    return 1 - (2 * inter + 1e-5) / (probs.sum() + t.sum() + 1e-5)


@torch.no_grad()
def evaluate(model, loader, device):
    model.eval()
    tp = fp = fn = tn = 0
    for x, y in loader:
        x = x.to(device)
        pred = model(x)["out"].argmax(1).cpu().numpy()
        t = y.numpy()
        tp += int(((pred == 1) & (t == 1)).sum()); fp += int(((pred == 1) & (t == 0)).sum())
        fn += int(((pred == 0) & (t == 1)).sum()); tn += int(((pred == 0) & (t == 0)).sum())
    dice = 2 * tp / max(2 * tp + fp + fn, 1)
    iou = tp / max(tp + fp + fn, 1)
    return {"wound_dice": float(dice), "wound_iou": float(iou), "pixel_acc": float((tp + tn) / max(tp + tn + fp + fn, 1)),
            "tp": tp, "fp": fp, "fn": fn}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--epochs", type=int, default=6)
    ap.add_argument("--batch", type=int, default=4)
    ap.add_argument("--lr", type=float, default=1.5e-4)
    ap.add_argument("--workers", type=int, default=0)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--tag", default="footulcer_binseg")
    args = ap.parse_args()
    random.seed(args.seed); np.random.seed(args.seed); torch.manual_seed(args.seed)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    train_ds = BinSegDataset("train", SIZE, True)
    val_ds = BinSegDataset("validation", SIZE, False)
    print("samples train/val:", len(train_ds), len(val_ds), "device:", device)
    dl_kw = dict(batch_size=args.batch, num_workers=args.workers, pin_memory=False)
    train_loader = DataLoader(train_ds, shuffle=True, drop_last=True, **dl_kw)
    val_loader = DataLoader(val_ds, shuffle=False, **dl_kw)
    model = deeplabv3_mobilenet_v3_large(weights=DeepLabV3_MobileNet_V3_Large_Weights.DEFAULT, aux_loss=True)
    model.aux_classifier = None
    model.classifier[4] = nn.Conv2d(256, 2, kernel_size=1)
    model = model.to(device)
    # background down-weight vs wound
    ce = nn.CrossEntropyLoss(weight=torch.tensor([0.35, 2.0], dtype=torch.float32, device=device))
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-4)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=args.epochs)
    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = ROOT / "runs" / f"{args.tag}_{ts}"
    run_dir.mkdir(parents=True, exist_ok=True)
    (run_dir / "config.json").write_text(json.dumps(vars(args) | {"classes": ["background", "wound"], "size": SIZE}, indent=2), encoding="utf-8")
    best = -1.0
    for epoch in range(1, args.epochs + 1):
        model.train(); t0 = time.time(); loss_sum = 0.0; nseen = 0
        for x, y in train_loader:
            x, y = x.to(device), y.to(device)
            opt.zero_grad(set_to_none=True)
            logits = model(x)["out"]
            loss = ce(logits, y) + 0.5 * dice_loss(logits, y)
            loss.backward(); opt.step()
            loss_sum += loss.item() * x.size(0); nseen += x.size(0)
        sched.step()
        vm = evaluate(model, val_loader, device)
        print(f"epoch {epoch}/{args.epochs} loss={loss_sum / nseen:.3f} val_dice={vm['wound_dice']:.3f} val_iou={vm['wound_iou']:.3f} ({time.time() - t0:.1f}s)", flush=True)
        if vm["wound_dice"] > best:
            best = vm["wound_dice"]
            torch.save({"model": model.state_dict(), "classes": ["background", "wound"], "size": SIZE, "epoch": epoch}, run_dir / "best.pt")
        gc.collect(); torch.cuda.empty_cache()
    print("BEST val Dice:", round(best, 3), "out ->", run_dir)
    (run_dir / "metrics.json").write_text(json.dumps({"best_val_dice": best}, indent=2), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
