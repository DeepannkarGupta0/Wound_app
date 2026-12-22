"""Auxiliary multi-task classifier on SurgWound (surgical wounds, 6 TWA-like fields).

Fields: healing_status, urgency_level, infection_risk, exudate_type, erythema, edema
Missing labels are ignored in the loss (ignore_index=-1). Outputs per-field metrics on test split.

Usage: .venv\\Scripts\\python.exe scripts\\train_surgwound_attrs.py --epochs 18 --batch 16 --workers 0
"""
from __future__ import annotations

import argparse
import gc
import json
import random
import time
from collections import Counter, defaultdict
from datetime import datetime
from pathlib import Path

import numpy as np
import pandas as pd
import torch
import torch.nn as nn
from PIL import Image
from sklearn.metrics import f1_score
from torch.utils.data import DataLoader, Dataset
from torchvision import models, transforms

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "data" / "raw" / "surgwound" / "extracted"
FIELDS = ["healing_status", "urgency_level", "infection_risk", "exudate_type", "erythema", "edema"]
MEAN = [0.485, 0.456, 0.406]
STD = [0.229, 0.224, 0.225]


def load_data():
    df = pd.read_csv(BASE / "surgwound_labels.csv")
    vocabs = {}
    for f in FIELDS:
        vals = sorted({str(v).strip() for v in df[f].dropna().tolist() if str(v).strip()})
        vocabs[f] = vals
    samples = []
    for _, r in df.iterrows():
        labels = []
        for f in FIELDS:
            v = "" if pd.isna(r[f]) else str(r[f]).strip()
            labels.append(vocabs[f].index(v) if v in vocabs[f] else -1)
        samples.append({"path": BASE / r["rel_path"], "split": str(r["split"]),
                        "labels": np.array(labels, dtype=np.int64), "id": r["image_name"], "row": r})
    return samples, vocabs


class SWDataset(Dataset):
    def __init__(self, samples, train=False):
        self.samples = samples
        tf = [transforms.Resize((224, 224))]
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
            img = im.convert("RGB")
            x = self.tf(img)
        finally:
            im.close()
        return x, torch.from_numpy(s["labels"]), i


def forward_heads(model, x, splits):
    return torch.split(model(x), splits, dim=1)


@torch.no_grad()
def evaluate(model, loader, device, splits, vocabs):
    model.eval()
    true = [[] for _ in FIELDS]; pred = [[] for _ in FIELDS]
    for x, y, _ in loader:
        x = x.to(device)
        outs = forward_heads(model, x, splits)
        for j, o in enumerate(outs):
            pr = o.argmax(1).cpu().numpy(); t = y[:, j].numpy()
            m = t >= 0
            pred[j].extend(pr[m].tolist()); true[j].extend(t[m].tolist())
    res = {}; accs = []; f1s = []
    for j, f in enumerate(FIELDS):
        t = np.array(true[j]); p = np.array(pred[j])
        acc = float((t == p).mean()) if len(t) else 0.0
        f1 = float(f1_score(t, p, average="macro", zero_division=0)) if len(t) else 0.0
        res[f] = {"accuracy": acc, "macro_f1": f1, "n": int(len(t))}
        accs.append(acc); f1s.append(f1)
    res["mean_accuracy"] = float(np.mean(accs)); res["mean_macro_f1"] = float(np.mean(f1s))
    return res


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--epochs", type=int, default=18)
    ap.add_argument("--batch", type=int, default=16)
    ap.add_argument("--lr", type=float, default=2e-4)
    ap.add_argument("--workers", type=int, default=0)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--tag", default="surgwound_small")
    args = ap.parse_args()
    random.seed(args.seed); np.random.seed(args.seed); torch.manual_seed(args.seed)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    print("device:", device)
    samples, vocabs = load_data()
    by_split = defaultdict(list)
    for s in samples:
        by_split[s["split"]].append(s)
    print("samples:", {k: len(v) for k, v in by_split.items()}, "vocabs:", {k: len(v) for k, v in vocabs.items()})
    splits = [len(vocabs[f]) for f in FIELDS]
    train_loader = DataLoader(SWDataset(by_split["train"], True), batch_size=args.batch, shuffle=True, num_workers=args.workers, drop_last=True)
    val_loader = DataLoader(SWDataset(by_split["val"]), batch_size=args.batch, shuffle=False, num_workers=args.workers)
    test_loader = DataLoader(SWDataset(by_split["test"]), batch_size=args.batch, shuffle=False, num_workers=args.workers)

    m = models.mobilenet_v3_small(weights=models.MobileNet_V3_Small_Weights.DEFAULT)
    m.classifier[-1] = nn.Linear(m.classifier[-1].in_features, sum(splits))
    model = m.to(device)
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-4)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=args.epochs)
    ce = nn.CrossEntropyLoss(ignore_index=-1)
    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = ROOT / "runs" / f"{args.tag}_{ts}"
    run_dir.mkdir(parents=True, exist_ok=True)
    (run_dir / "config.json").write_text(json.dumps(vars(args) | {"fields": FIELDS, "vocabs": vocabs}, indent=2), encoding="utf-8")
    best = -1.0
    for epoch in range(1, args.epochs + 1):
        model.train(); t0 = time.time(); loss_sum = 0.0; nseen = 0
        for x, y, _ in train_loader:
            x, y = x.to(device), y.to(device)
            opt.zero_grad(set_to_none=True)
            outs = forward_heads(model, x, splits)
            loss = sum(ce(outs[j], y[:, j]) for j in range(len(FIELDS))) / len(FIELDS)
            loss.backward(); opt.step()
            loss_sum += loss.item() * x.size(0); nseen += x.size(0)
        sched.step()
        vm = evaluate(model, val_loader, device, splits, vocabs)
        print(f"epoch {epoch:2d}/{args.epochs} loss={loss_sum / nseen:.3f} val_acc={vm['mean_accuracy']:.3f} "
              f"val_f1={vm['mean_macro_f1']:.3f} " + " ".join(f"{f[:6]}={vm[f]['accuracy']:.2f}/{vm[f]['macro_f1']:.2f}" for f in FIELDS) +
              f" ({time.time() - t0:.1f}s)", flush=True)
        score = (vm["mean_accuracy"] + vm["mean_macro_f1"]) / 2
        if score > best:
            best = score
            torch.save({"model": model.state_dict(), "splits": splits, "vocabs": vocabs, "epoch": epoch}, run_dir / "best.pt")
        gc.collect(); torch.cuda.empty_cache()
    ckpt = torch.load(run_dir / "best.pt", map_location=device, weights_only=False)
    model.load_state_dict(ckpt["model"])
    tm = evaluate(model, test_loader, device, splits, vocabs)
    (run_dir / "metrics.json").write_text(json.dumps({"test": tm, "vocabs": vocabs}, indent=2), encoding="utf-8")
    print("\nBEST epoch", ckpt["epoch"])
    for f in FIELDS:
        print(f"  TEST {f:18s} acc={tm[f]['accuracy']:.3f} macro_f1={tm[f]['macro_f1']:.3f} n={tm[f]['n']}")
    print("TEST mean accuracy:", round(tm["mean_accuracy"], 3), "mean macro_f1:", round(tm["mean_macro_f1"], 3))
    print("outputs ->", run_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
