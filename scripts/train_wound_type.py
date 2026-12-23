"""Wound-type / healthy gate classifier on Kaggle wound-classification (2,940 images, 10 classes).

Useful for: (a) wound type attribute (diabetic/pressure/venous/surgical/burns/cuts/...),
(b) rejecting out-of-scope wounds / normal skin, (c) improving wound_type attribute from WoundcareVQA.

Usage: .venv\\Scripts\\python.exe scripts\\train_wound_type.py --epochs 5 --batch 24 --size 192 --workers 0
"""
from __future__ import annotations

import argparse
import gc
import json
import random
import time
from collections import Counter
from datetime import datetime
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
from PIL import Image
from sklearn.metrics import f1_score
from torch.utils.data import DataLoader, Dataset
from torchvision import models, transforms

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "data" / "raw" / "kaggle_wound_classification"
MEAN = [0.485, 0.456, 0.406]
STD = [0.229, 0.224, 0.225]


def load_samples(cache_dir: str = "", extra_dir: str = "", split_file: str = ""):
    root = None
    for d in BASE.rglob("*"):
        if d.is_dir() and len([x for x in d.iterdir() if x.is_dir()]) >= 10:
            root = d
            break
    if root is None:
        raise RuntimeError("dataset folder not found")
    classes = sorted([d.name for d in root.iterdir() if d.is_dir()])
    samples = []
    rnd = random.Random(42)
    for ci, c in enumerate(classes):
        files = sorted((root / c).glob("*.jpg")) + sorted((root / c).glob("*.jpeg")) + sorted((root / c).glob("*.png"))
        rnd.shuffle(files)
        n = len(files)
        n_train = int(0.70 * n); n_val = int(0.15 * n)
        for i, p in enumerate(files):
            split = "train" if i < n_train else ("val" if i < n_train + n_val else "test")
            if cache_dir:
                stem = Path(cache_dir) / c / p.stem
                png = stem.with_suffix(".png")
                path = png if png.exists() else stem.with_suffix(".jpg")
            else:
                path = p
            samples.append({"path": path, "label": ci, "split": split, "orig": p})
    if split_file:
        import csv as _csv
        lookup = {}
        with open(split_file, newline="", encoding="utf-8") as f:
            for r in _csv.DictReader(f):
                lookup[(r["class"], r["file_name"])] = (r["split"], r.get("group", ""))
        missing = 0
        for s in samples:
            key = (classes[s["label"]], s["orig"].name)
            if key in lookup:
                s["split"], s["group"] = lookup[key]
            else:
                missing += 1
        if missing:
            raise RuntimeError(f"split file missing {missing} images")
    if extra_dir:
        eroot = Path(extra_dir)
        for split in ("train", "val", "test"):
            sdir = eroot / split
            if not sdir.exists():
                continue
            for cdir in sorted([d for d in sdir.iterdir() if d.is_dir()]):
                if cdir.name not in classes:
                    continue
                ci = classes.index(cdir.name)
                for p in sorted(cdir.glob("*.jpg")):
                    samples.append({"path": p, "label": ci, "split": split, "orig": p, "extra": True})
    return samples, classes


class WoundTypeDataset(Dataset):
    def __init__(self, samples, size, train=False, aug: str = "basic"):
        self.samples = samples
        if train and aug == "strong":
            tf = [
                transforms.RandomResizedCrop(size, scale=(0.8, 1.0), ratio=(0.85, 1.15)),
                transforms.RandomHorizontalFlip(), transforms.RandomVerticalFlip(),
                transforms.RandomRotation(15),
                transforms.ColorJitter(0.2, 0.2, 0.1, 0.03),
            ]
        else:
            tf = [transforms.Resize((size, size))]
            if train:
                tf += [transforms.RandomHorizontalFlip(), transforms.RandomRotation(10),
                       transforms.ColorJitter(0.1, 0.1, 0.06, 0.02)]
        tf += [transforms.ToTensor(), transforms.Normalize(MEAN, STD)]
        self.tf = transforms.Compose(tf)

    def __len__(self):
        return len(self.samples)

    def __getitem__(self, i):
        s = self.samples[i]
        im = Image.open(s["path"])
        try:
            x = self.tf(im.convert("RGB"))
        finally:
            im.close()
        return x, s["label"]


@torch.no_grad()
def evaluate(model, loader, device, num_classes):
    model.eval()
    yt, yp = [], []
    for x, y in loader:
        x = x.to(device)
        p = model(x).argmax(1).cpu().tolist()
        yp.extend(p); yt.extend(y.tolist())
    yt = np.array(yt); yp = np.array(yp)
    per = {}
    for c in range(num_classes):
        m = yt == c
        per[str(c)] = {"support": int(m.sum()), "recall": float((yp[m] == c).mean()) if m.sum() else None}
    return {"accuracy": float((yt == yp).mean()), "macro_f1": float(f1_score(yt, yp, average="macro", zero_division=0)),
            "per_class_recall": per, "confusion": None, "n": int(len(yt))}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--epochs", type=int, default=5)
    ap.add_argument("--batch", type=int, default=24)
    ap.add_argument("--size", type=int, default=192)
    ap.add_argument("--lr", type=float, default=3e-4)
    ap.add_argument("--workers", type=int, default=0)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--tag", default="kaggle_woundtype_small")
    ap.add_argument("--arch", default="mobilenet_v3_small", choices=["mobilenet_v3_small", "mobilenet_v3_large", "efficientnet_b0"])
    ap.add_argument("--aug", default="basic", choices=["basic", "strong"])
    ap.add_argument("--weight-power", type=float, default=0.0, help="class weight = inverse freq^power (0 = off)")
    ap.add_argument("--focal-gamma", type=float, default=0.0)
    ap.add_argument("--label-smoothing", type=float, default=0.0)
    ap.add_argument("--selection", default="score", choices=["acc", "score", "f1", "combined"])
    ap.add_argument("--warmup", type=int, default=0)
    ap.add_argument("--eta-min", type=float, default=0.0)
    ap.add_argument("--cache-dir", default="", help="optional folder with class/<name>.jpg pre-resized images")
    ap.add_argument("--extra-cache-dir", default="", help="optional extra dataset folder: split/class/*.jpg")
    ap.add_argument("--split-file", default="", help="optional CSV from make_wound_type_grouped_split.py")
    ap.add_argument("--init-ckpt", default="", help="optional checkpoint to start from")
    args = ap.parse_args()
    random.seed(args.seed); np.random.seed(args.seed); torch.manual_seed(args.seed)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    samples, classes = load_samples(args.cache_dir, args.extra_cache_dir, args.split_file)
    by_split_all = {sp: [s for s in samples if s["split"] == sp] for sp in ("train", "val", "test")}
    kag = {sp: [s for s in by_split_all[sp] if not s.get("extra")] for sp in ("val", "test")}
    ext = {sp: [s for s in by_split_all[sp] if s.get("extra")] for sp in ("val", "test")}
    train_samples = by_split_all["train"]
    by_split = {"train": train_samples, "val": kag["val"], "test": kag["test"]}
    print("classes:", classes)
    print("samples:", {k: len(v) for k, v in by_split_all.items()},
          "| kaggle val/test:", len(kag["val"]), len(kag["test"]),
          "| extra val/test:", len(ext["val"]), len(ext["test"]), "device:", device)
    train_loader = DataLoader(WoundTypeDataset(train_samples, args.size, True, aug=args.aug), batch_size=args.batch,
                              shuffle=True, num_workers=args.workers, drop_last=True)
    val_loader = DataLoader(WoundTypeDataset(by_split["val"], args.size), batch_size=args.batch, shuffle=False, num_workers=args.workers)
    test_loader = DataLoader(WoundTypeDataset(by_split["test"], args.size), batch_size=args.batch, shuffle=False, num_workers=args.workers)
    ext_val_loader = DataLoader(WoundTypeDataset(ext["val"], args.size), batch_size=args.batch, shuffle=False, num_workers=args.workers) if ext["val"] else None
    ext_test_loader = DataLoader(WoundTypeDataset(ext["test"], args.size), batch_size=args.batch, shuffle=False, num_workers=args.workers) if ext["test"] else None
    if args.arch == "mobilenet_v3_small":
        m = models.mobilenet_v3_small(weights=models.MobileNet_V3_Small_Weights.DEFAULT)
    elif args.arch == "mobilenet_v3_large":
        m = models.mobilenet_v3_large(weights=models.MobileNet_V3_Large_Weights.DEFAULT)
    else:
        m = models.efficientnet_b0(weights=models.EfficientNet_B0_Weights.DEFAULT)
    m.classifier[-1] = nn.Linear(m.classifier[-1].in_features, len(classes))
    if args.init_ckpt:
        ck0 = torch.load(args.init_ckpt, map_location="cpu", weights_only=False)
        m.load_state_dict(ck0["model"])
        print("init from", args.init_ckpt, "epoch", ck0.get("epoch"))
    model = m.to(device)
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-4)
    if args.warmup > 0:
        warm = torch.optim.lr_scheduler.LinearLR(opt, start_factor=0.1, total_iters=args.warmup)
        cos = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=max(1, args.epochs - args.warmup), eta_min=args.eta_min)
        sched = torch.optim.lr_scheduler.SequentialLR(opt, schedulers=[warm, cos], milestones=[args.warmup])
    else:
        sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=args.epochs, eta_min=args.eta_min)

    w = None
    if args.weight_power > 0:
        cnt = np.bincount([s["label"] for s in by_split["train"]], minlength=len(classes)).astype(np.float64)
        freq = cnt / max(cnt.sum(), 1)
        ww = np.power(1.0 / np.maximum(freq, 1e-8), args.weight_power)
        ww = np.clip(ww, 0.2, 5.0); ww = ww / ww.mean()
        w = torch.tensor(ww, dtype=torch.float32, device=device)

    def make_loss():
        if args.focal_gamma <= 0:
            return nn.CrossEntropyLoss(weight=w, label_smoothing=args.label_smoothing)
        gamma = args.focal_gamma
        def focal_loss(logits, target):
            logp = torch.log_softmax(logits, dim=1)
            ce = -logp.gather(1, target.unsqueeze(1)).squeeze(1)
            pt = torch.exp(-ce)
            loss = (1.0 - pt) ** gamma * ce
            if w is not None:
                loss = loss * w[target]
            return loss.mean()
        return focal_loss

    ce = make_loss()
    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = ROOT / "runs" / f"{args.tag}_{ts}"
    run_dir.mkdir(parents=True, exist_ok=True)
    (run_dir / "config.json").write_text(json.dumps(vars(args) | {"classes": classes}, indent=2), encoding="utf-8")
    best = -1.0; history = []
    for epoch in range(1, args.epochs + 1):
        model.train(); t0 = time.time(); loss_sum = 0.0; nseen = 0
        for x, y in train_loader:
            x, y = x.to(device), y.to(device)
            opt.zero_grad(set_to_none=True)
            loss = ce(model(x), y)
            loss.backward(); opt.step()
            loss_sum += loss.item() * x.size(0); nseen += x.size(0)
        sched.step()
        vm = evaluate(model, val_loader, device, len(classes))
        if args.selection == "acc":
            metric = vm["accuracy"]
        elif args.selection == "f1":
            metric = vm["macro_f1"]
        elif args.selection == "combined" and ext_val_loader is not None:
            ev = evaluate(model, ext_val_loader, device, len(classes))
            kag_score = (vm["accuracy"] + vm["macro_f1"]) / 2
            ext_score = (ev["accuracy"] + ev["macro_f1"]) / 2
            metric = (kag_score + ext_score) / 2
            print(f"  extra val acc={ev['accuracy']:.3f} f1={ev['macro_f1']:.3f}", flush=True)
        else:
            metric = (vm["accuracy"] + vm["macro_f1"]) / 2
        history.append({"epoch": epoch, "loss": loss_sum / nseen, "val_acc": vm["accuracy"],
                        "val_macro_f1": vm["macro_f1"], "metric": metric})
        print(f"epoch {epoch}/{args.epochs} loss={loss_sum / nseen:.3f} val_acc={vm['accuracy']:.3f} "
              f"val_macroF1={vm['macro_f1']:.3f} ({time.time() - t0:.1f}s)", flush=True)
        if metric > best:
            best = metric
            torch.save({"model": model.state_dict(), "classes": classes, "size": args.size, "arch": args.arch,
                        "epoch": epoch, "history": history}, run_dir / "best.pt")
        gc.collect(); torch.cuda.empty_cache()
    ck = torch.load(run_dir / "best.pt", map_location=device, weights_only=False)
    model.load_state_dict(ck["model"])
    tm = evaluate(model, test_loader, device, len(classes))
    for c in range(len(classes)):
        r = tm["per_class_recall"][str(c)]
        print(f"  TEST {classes[c]:16s} support={r['support']:3d} recall={r['recall'] if r['recall'] is None else round(r['recall'], 3)}")
    print("BEST epoch", ck["epoch"], "| TEST acc:", round(tm["accuracy"], 3), "macro F1:", round(tm["macro_f1"], 3))
    extra_metrics = {}
    if ext_val_loader is not None:
        extra_metrics["val"] = evaluate(model, ext_val_loader, device, len(classes))
        print("  EXTRA VAL acc:", round(extra_metrics["val"]["accuracy"], 3), "macro F1:", round(extra_metrics["val"]["macro_f1"], 3))
    if ext_test_loader is not None:
        extra_metrics["test"] = evaluate(model, ext_test_loader, device, len(classes))
        print("  EXTRA TEST acc:", round(extra_metrics["test"]["accuracy"], 3), "macro F1:", round(extra_metrics["test"]["macro_f1"], 3))
    (run_dir / "metrics.json").write_text(json.dumps({"best_epoch": ck["epoch"], "classes": classes, "val_metric": best,
                                                      "selection": args.selection, "history": history, "test": tm,
                                                      "extra": extra_metrics}, indent=2), encoding="utf-8")
    print("outputs ->", run_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
