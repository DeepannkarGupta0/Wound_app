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


def load_samples():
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
            samples.append({"path": p, "label": ci, "split": split})
    return samples, classes


class WoundTypeDataset(Dataset):
    def __init__(self, samples, size, train=False):
        self.samples = samples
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
    args = ap.parse_args()
    random.seed(args.seed); np.random.seed(args.seed); torch.manual_seed(args.seed)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    samples, classes = load_samples()
    by_split = {sp: [s for s in samples if s["split"] == sp] for sp in ("train", "val", "test")}
    print("classes:", classes)
    print("samples:", {k: len(v) for k, v in by_split.items()}, "device:", device)
    train_loader = DataLoader(WoundTypeDataset(by_split["train"], args.size, True), batch_size=args.batch, shuffle=True,
                              num_workers=args.workers, drop_last=True)
    val_loader = DataLoader(WoundTypeDataset(by_split["val"], args.size), batch_size=args.batch, shuffle=False, num_workers=args.workers)
    test_loader = DataLoader(WoundTypeDataset(by_split["test"], args.size), batch_size=args.batch, shuffle=False, num_workers=args.workers)
    m = models.mobilenet_v3_small(weights=models.MobileNet_V3_Small_Weights.DEFAULT)
    m.classifier[-1] = nn.Linear(m.classifier[-1].in_features, len(classes))
    model = m.to(device)
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-4)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=args.epochs)
    ce = nn.CrossEntropyLoss()
    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = ROOT / "runs" / f"{args.tag}_{ts}"
    run_dir.mkdir(parents=True, exist_ok=True)
    (run_dir / "config.json").write_text(json.dumps(vars(args) | {"classes": classes}, indent=2), encoding="utf-8")
    best = -1.0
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
        print(f"epoch {epoch}/{args.epochs} loss={loss_sum / nseen:.3f} val_acc={vm['accuracy']:.3f} val_macroF1={vm['macro_f1']:.3f} ({time.time() - t0:.1f}s)", flush=True)
        if vm["accuracy"] > best:
            best = vm["accuracy"]
            torch.save({"model": model.state_dict(), "classes": classes, "size": args.size, "epoch": epoch}, run_dir / "best.pt")
        gc.collect(); torch.cuda.empty_cache()
    ck = torch.load(run_dir / "best.pt", map_location=device, weights_only=False)
    model.load_state_dict(ck["model"])
    tm = evaluate(model, test_loader, device, len(classes))
    for c in range(len(classes)):
        r = tm["per_class_recall"][str(c)]
        print(f"  TEST {classes[c]:16s} support={r['support']:3d} recall={r['recall'] if r['recall'] is None else round(r['recall'], 3)}")
    print("BEST epoch", ck["epoch"], "| TEST acc:", round(tm["accuracy"], 3), "macro F1:", round(tm["macro_f1"], 3))
    (run_dir / "metrics.json").write_text(json.dumps({"best_epoch": ck["epoch"], "classes": classes, "val_acc": best, "test": tm}, indent=2), encoding="utf-8")
    print("outputs ->", run_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
