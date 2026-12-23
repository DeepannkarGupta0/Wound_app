"""Binary wound-region segmentation (wound vs background) on Kaggle footulcer dataset
(FootUlcer: train 810 with masks, validation 200 with masks, test 200 no masks).

Model: DeepLabV3 + MobileNetV3-Large (COCO-pretrained), 256x256, 2 classes (0 bg, 1 wound).
Useful for: Stage-1 wound crop / wound area %, healthy gate.

Optional extra data (for fine-tuning experiments):
  --cache-dir data/cache/binseg_256 --extra-lowerlimb --healthy-train 800
    cache layout: kaggle_train, kaggle_val, lower_train_wound, lower_train_healthy,
                  lower_val_wound, lower_val_healthy (images/ + labels/)
  --init-ckpt runs/.../best.pt   start from an existing checkpoint

Usage: .venv\\Scripts\\python.exe scripts/train_wound_seg_binary.py --epochs 6 --batch 4 --workers 0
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
from torch.utils.data import ConcatDataset, DataLoader, Dataset
from torchvision.models.segmentation import DeepLabV3_MobileNet_V3_Large_Weights, deeplabv3_mobilenet_v3_large

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "data" / "raw" / "kaggle_footulcer" / "FootUlcer"
MEAN = [0.485, 0.456, 0.406]
STD = [0.229, 0.224, 0.225]
SIZE = 256


class FolderSegDataset(Dataset):
    """Images from a folder + optional masks (same stem .png; missing = all background)."""

    def __init__(self, image_dir, mask_dir=None, size=256, train=False, limit=0, seed=42):
        self.image_dir = Path(image_dir)
        self.mask_dir = Path(mask_dir) if mask_dir else None
        self.size = size
        self.train = train
        files = sorted([p for p in self.image_dir.glob("*") if p.suffix.lower() in (".png", ".jpg", ".jpeg")])
        if limit and limit > 0 and len(files) > limit:
            rnd = random.Random(seed)
            files = rnd.sample(files, limit)
        self.images = files
        self.labels = sorted((self.mask_dir).glob("*.png")) if self.mask_dir and self.mask_dir.exists() else []

    def __len__(self):
        return len(self.images)

    def __getitem__(self, i):
        p = self.images[i]
        im = Image.open(p)
        try:
            img = np.array(im.convert("RGB").resize((self.size, self.size), Image.BILINEAR), dtype=np.float32) / 255.0
        finally:
            im.close()
        mp = self.mask_dir / f"{p.stem}.png" if self.mask_dir else None
        if mp is not None and mp.exists():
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


class BinSegDataset(FolderSegDataset):
    """Original Kaggle footulcer split layout (base/split/images + labels)."""

    def __init__(self, split, size, train=False):
        super().__init__(BASE / split / "images", BASE / split / "labels", size=size, train=train)


def dice_loss(logits, target):
    probs = F.softmax(logits, dim=1)[:, 1]
    t = target.float()
    inter = (probs * t).sum()
    return 1 - (2 * inter + 1e-5) / (probs.sum() + t.sum() + 1e-5)


@torch.no_grad()
def evaluate(model, loader, device, amp=False):
    model.eval()
    tp = fp = fn = tn = 0
    for x, y in loader:
        x = x.to(device)
        with torch.amp.autocast(device_type=device.type, enabled=amp):
            logits = model(x)["out"]
        pred = logits.argmax(1).cpu().numpy()
        t = y.numpy()
        tp += int(((pred == 1) & (t == 1)).sum()); fp += int(((pred == 1) & (t == 0)).sum())
        fn += int(((pred == 0) & (t == 1)).sum()); tn += int(((pred == 0) & (t == 0)).sum())
    dice = 2 * tp / max(2 * tp + fp + fn, 1)
    iou = tp / max(tp + fp + fn, 1)
    return {"wound_dice": float(dice), "wound_iou": float(iou), "pixel_acc": float((tp + tn) / max(tp + tn + fp + fn, 1)),
            "tp": tp, "fp": fp, "fn": fn, "tn": tn,
            "pred_positive_rate": float((tp + fp) / max(tp + fp + fn + tn, 1))}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--epochs", type=int, default=6)
    ap.add_argument("--batch", type=int, default=4)
    ap.add_argument("--lr", type=float, default=1.5e-4)
    ap.add_argument("--workers", type=int, default=0)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--tag", default="footulcer_binseg")
    ap.add_argument("--cache-dir", default="", help="optional pre-resized cache folder")
    ap.add_argument("--extra-lowerlimb", action="store_true", help="add LowerLimb wound train/val data")
    ap.add_argument("--healthy-train", type=int, default=0, help="number of LowerLimb healthy train images (0 none)")
    ap.add_argument("--init-ckpt", default="", help="optional checkpoint to start from")
    ap.add_argument("--amp", action="store_true")
    args = ap.parse_args()
    random.seed(args.seed); np.random.seed(args.seed); torch.manual_seed(args.seed)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    cache = Path(args.cache_dir) if args.cache_dir else None
    if cache is not None:
        train_ds = FolderSegDataset(cache / "kaggle_train" / "images", cache / "kaggle_train" / "labels", SIZE, True)
        val_ds = FolderSegDataset(cache / "kaggle_val" / "images", cache / "kaggle_val" / "labels", SIZE, False)
    else:
        train_ds = BinSegDataset("train", SIZE, True)
        val_ds = BinSegDataset("validation", SIZE, False)
    lower_val_w = lower_val_h = None
    if args.extra_lowerlimb and cache is not None:
        extra_train = [train_ds, FolderSegDataset(cache / "lower_train_wound" / "images", cache / "lower_train_wound" / "labels", SIZE, True)]
        if args.healthy_train > 0:
            extra_train.append(FolderSegDataset(cache / "lower_train_healthy" / "images", None, SIZE, True,
                                                limit=args.healthy_train, seed=args.seed))
        train_ds = ConcatDataset(extra_train)
        lower_val_w = FolderSegDataset(cache / "lower_val_wound" / "images", cache / "lower_val_wound" / "labels", SIZE, False)
        lower_val_h = FolderSegDataset(cache / "lower_val_healthy" / "images", None, SIZE, False)
    print("samples train/val:", len(train_ds), len(val_ds), "device:", device)
    dl_kw = dict(batch_size=args.batch, num_workers=args.workers, pin_memory=False)
    train_loader = DataLoader(train_ds, shuffle=True, drop_last=len(train_ds) > args.batch, **dl_kw)
    val_loader = DataLoader(val_ds, shuffle=False, **dl_kw)
    lower_val_w_loader = DataLoader(lower_val_w, shuffle=False, **dl_kw) if lower_val_w else None
    lower_val_h_loader = DataLoader(lower_val_h, shuffle=False, **dl_kw) if lower_val_h else None
    model = deeplabv3_mobilenet_v3_large(weights=DeepLabV3_MobileNet_V3_Large_Weights.DEFAULT, aux_loss=True)
    model.aux_classifier = None
    model.classifier[4] = nn.Conv2d(256, 2, kernel_size=1)
    if args.init_ckpt:
        ck0 = torch.load(args.init_ckpt, map_location="cpu", weights_only=False)
        model.load_state_dict(ck0["model"])
        print("init from", args.init_ckpt, "epoch", ck0.get("epoch"))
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
    scaler = torch.amp.GradScaler("cuda", enabled=args.amp and device.type == "cuda")
    history = []
    for epoch in range(1, args.epochs + 1):
        model.train(); t0 = time.time(); loss_sum = 0.0; nseen = 0
        for x, y in train_loader:
            x, y = x.to(device), y.to(device)
            opt.zero_grad(set_to_none=True)
            with torch.amp.autocast(device_type=device.type, enabled=args.amp):
                logits = model(x)["out"]
                loss = ce(logits, y) + 0.5 * dice_loss(logits.float(), y)
            scaler.scale(loss).backward(); scaler.step(opt); scaler.update()
            loss_sum += loss.item() * x.size(0); nseen += x.size(0)
        sched.step()
        vm = evaluate(model, val_loader, device, amp=args.amp)
        row = {"epoch": epoch, "loss": loss_sum / nseen, "kaggle_val_dice": vm["wound_dice"], "kaggle_val_iou": vm["wound_iou"]}
        msg = f"epoch {epoch}/{args.epochs} loss={loss_sum / nseen:.3f} kaggle_val dice={vm['wound_dice']:.3f} iou={vm['wound_iou']:.3f}"
        if lower_val_w_loader is not None:
            lw = evaluate(model, lower_val_w_loader, device, amp=args.amp)
            lh = evaluate(model, lower_val_h_loader, device, amp=args.amp) if lower_val_h_loader is not None else None
            row["lower_val_wound_dice"] = lw["wound_dice"]
            row["lower_val_wound_iou"] = lw["wound_iou"]
            msg += f" | lower_val wound dice={lw['wound_dice']:.3f} iou={lw['wound_iou']:.3f}"
            if lh is not None:
                fp_rate = lh["pred_positive_rate"]
                row["lower_val_healthy_pred_positive_rate"] = fp_rate
                msg += f" healthy_pred_pos={fp_rate:.4f}"
        history.append(row)
        print(msg + f" ({time.time() - t0:.1f}s)", flush=True)
        if vm["wound_dice"] > best:
            best = vm["wound_dice"]
            torch.save({"model": model.state_dict(), "classes": ["background", "wound"], "size": SIZE, "epoch": epoch,
                        "history": history}, run_dir / "best.pt")
        gc.collect(); torch.cuda.empty_cache()
    print("BEST kaggle val Dice:", round(best, 3), "out ->", run_dir)
    (run_dir / "metrics.json").write_text(json.dumps({"best_val_dice": best, "history": history}, indent=2), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
