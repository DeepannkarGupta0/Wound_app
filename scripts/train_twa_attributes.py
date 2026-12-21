"""Train a multi-task TWA wound-bed attribute classifier on WoundcareVQA.

Predicts 6 medical attributes from a wound image:
  wound_type, wound_thickness, tissue_color, drainage_amount, drainage_type, infection
(medical/TWA descriptors; patient-facing 4 labels are derived separately by doctor-approved rules.)

Usage:
    .venv\\Scripts\\python.exe scripts\\train_twa_attributes.py --epochs 20
Outputs: runs/twa_attrs_<ts>/best.pt, metrics.json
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
import torch
import torch.nn as nn
from PIL import Image
from sklearn.metrics import f1_score
from torch.utils.data import DataLoader, Dataset
from torchvision import models, transforms

ROOT = Path(__file__).resolve().parents[1]
ATTRS = ["wound_type", "wound_thickness", "tissue_color", "drainage_amount", "drainage_type", "infection"]
MEAN = [0.485, 0.456, 0.406]
STD = [0.229, 0.224, 0.225]


def load_data():
    base = ROOT / "data" / "raw" / "woundcarevqa"
    js = json.loads((base / "woundcarevqa.json").read_text(encoding="utf-8"))
    extracted = base / "extracted"
    by_name = {p.name: p for p in extracted.rglob("*") if p.is_file()}
    # class vocab per attribute (sorted deterministic)
    vocabs = {a: sorted({str(x[a]) for x in js}) for a in ATTRS}
    samples = []
    for x in js:
        split = x["split"]
        labels = {a: vocabs[a].index(str(x[a])) for a in ATTRS}
        for img_id in x["image_ids"]:
            p = by_name.get(img_id)
            if p is None:
                continue
            samples.append({"path": p, "split": split, "labels": np.array([labels[a] for a in ATTRS], dtype=np.int64),
                            "id": img_id, "instance": x.get("encounter_id", x.get("post_id"))})
    return samples, vocabs


class AttrDataset(Dataset):
    def __init__(self, samples, train=False):
        self.samples = samples
        tf = [transforms.Resize((224, 224))]
        if train:
            tf += [transforms.RandomHorizontalFlip(), transforms.RandomVerticalFlip(),
                   transforms.RandomRotation(12), transforms.ColorJitter(0.12, 0.12, 0.08, 0.02)]
        tf += [transforms.ToTensor(), transforms.Normalize(MEAN, STD)]
        self.tf = transforms.Compose(tf)

    def __len__(self):
        return len(self.samples)

    def __getitem__(self, i):
        s = self.samples[i]
        img = Image.open(s["path"]).convert("RGB")
        return self.tf(img), torch.from_numpy(s["labels"]), i


def forward_heads(model, x, splits):
    out = model(x)
    return torch.split(out, splits, dim=1)


@torch.no_grad()
def evaluate(model, loader, device, splits, vocabs):
    model.eval()
    all_true = [[] for _ in ATTRS]; all_pred = [[] for _ in ATTRS]
    for x, y, _ in loader:
        x = x.to(device)
        outs = forward_heads(model, x, splits)
        for j, o in enumerate(outs):
            all_pred[j].extend(o.argmax(1).cpu().tolist())
            all_true[j].extend(y[:, j].tolist())
    res = {}
    accs = []
    for j, a in enumerate(ATTRS):
        t = np.array(all_true[j]); p = np.array(all_pred[j])
        acc = float((t == p).mean()) if len(t) else None
        f1 = float(f1_score(t, p, average="macro", zero_division=0)) if len(t) else None
        accs.append(acc or 0.0)
        per_class = {}
        for ci, name in enumerate(vocabs[a]):
            m = t == ci
            if m.sum():
                per_class[name] = {"support": int(m.sum()), "recall": float((p[m] == ci).mean()), "precision": float((p == ci)[m].mean()) if (p == ci).sum() else 0.0}
        res[a] = {"accuracy": acc, "macro_f1": f1, "n": int(len(t)), "per_class": per_class}
    res["mean_accuracy"] = float(np.mean(accs))
    return res


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--epochs", type=int, default=20)
    ap.add_argument("--batch", type=int, default=32)
    ap.add_argument("--lr", type=float, default=3e-4)
    ap.add_argument("--workers", type=int, default=4)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--tag", default="exp")
    ap.add_argument("--arch", default="mobilenet_v3_small", choices=["mobilenet_v3_small", "mobilenet_v3_large", "efficientnet_b0"])
    ap.add_argument("--weighted", action="store_true", help="use class-balanced CE loss")
    args = ap.parse_args()
    random.seed(args.seed); np.random.seed(args.seed); torch.manual_seed(args.seed)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    print("device:", device)

    samples, vocabs = load_data()
    by_split = defaultdict(list)
    for s in samples:
        by_split[s["split"]].append(s)
    print("samples by split:", {k: len(v) for k, v in by_split.items()})
    print("vocab sizes:", {a: len(vocabs[a]) for a in ATTRS})
    splits = [len(vocabs[a]) for a in ATTRS]

    train_ds = AttrDataset(by_split["train"], train=True)
    val_ds = AttrDataset(by_split["valid"], train=False)
    test_ds = AttrDataset(by_split["test"], train=False)
    dl_kw = dict(batch_size=args.batch, num_workers=args.workers, pin_memory=False, persistent_workers=args.workers > 0)
    train_loader = DataLoader(train_ds, shuffle=True, **dl_kw)
    val_loader = DataLoader(val_ds, shuffle=False, **dl_kw)
    test_loader = DataLoader(test_ds, shuffle=False, **dl_kw)

    if args.arch == "mobilenet_v3_small":
        m = models.mobilenet_v3_small(weights=models.MobileNet_V3_Small_Weights.DEFAULT)
        in_f = m.classifier[-1].in_features
    elif args.arch == "mobilenet_v3_large":
        m = models.mobilenet_v3_large(weights=models.MobileNet_V3_Large_Weights.DEFAULT)
        in_f = m.classifier[-1].in_features
    else:
        m = models.efficientnet_b0(weights=models.EfficientNet_B0_Weights.DEFAULT)
        in_f = m.classifier[-1].in_features
    m.classifier[-1] = nn.Linear(in_f, sum(splits))
    model = m.to(device)
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-4)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=args.epochs)

    # optional class-balanced loss per attribute (inverse sqrt frequency, capped)
    losses_ce = []
    for j, a in enumerate(ATTRS):
        if args.weighted:
            cnt = np.bincount([s["labels"][j] for s in by_split["train"]], minlength=len(vocabs[a])).astype(np.float64)
            freq = cnt / max(cnt.sum(), 1)
            w = np.power(1.0 / np.maximum(freq, 1e-8), 0.5)
            w = np.clip(w, 0.2, 5.0)
            w = w / w.mean()
            losses_ce.append(nn.CrossEntropyLoss(weight=torch.tensor(w, dtype=torch.float32, device=device)))
        else:
            losses_ce.append(nn.CrossEntropyLoss())

    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = ROOT / "runs" / f"twa_attrs_{args.tag}_{ts}"
    run_dir.mkdir(parents=True, exist_ok=True)
    (run_dir / "config.json").write_text(json.dumps(vars(args) | {"attrs": ATTRS, "vocabs": vocabs}, indent=2), encoding="utf-8")

    best = -1.0; history = []  # selection metric: mean over attrs of (accuracy + macro_f1)/2
    for epoch in range(1, args.epochs + 1):
        model.train(); t0 = time.time(); loss_sum = 0.0; nseen = 0
        for x, y, _ in train_loader:
            x, y = x.to(device), y.to(device)
            opt.zero_grad(set_to_none=True)
            outs = forward_heads(model, x, splits)
            loss = sum(losses_ce[j](outs[j], y[:, j]) for j in range(len(ATTRS))) / len(ATTRS)
            loss.backward(); opt.step()
            loss_sum += loss.item() * x.size(0); nseen += x.size(0)
        sched.step()
        vm = evaluate(model, val_loader, device, splits, vocabs)
        val_score = float(np.mean([(vm[a]["accuracy"] + vm[a]["macro_f1"]) / 2 for a in ATTRS]))
        history.append({"epoch": epoch, "loss": loss_sum / nseen, "val_mean_acc": vm["mean_accuracy"], "val_score": val_score})
        accs = " ".join(f"{a[:6]}={vm[a]['accuracy']:.3f}/{vm[a]['macro_f1']:.2f}" for a in ATTRS)
        print(f"epoch {epoch:2d}/{args.epochs} loss={loss_sum / nseen:.3f} val_score={val_score:.3f} {accs} ({time.time() - t0:.1f}s)", flush=True)
        if val_score > best:
            best = val_score
            torch.save({"model": model.state_dict(), "arch": args.arch, "splits": splits, "vocabs": vocabs,
                        "epoch": epoch, "history": history}, run_dir / "best.pt")
        gc.collect()
        torch.cuda.empty_cache()
    ckpt = torch.load(run_dir / "best.pt", map_location=device, weights_only=False)
    model.load_state_dict(ckpt["model"])
    tm = evaluate(model, test_loader, device, splits, vocabs)
    result = {"run_dir": str(run_dir), "best_epoch": ckpt["epoch"], "val": best, "history": history,
              "test": tm, "vocabs": vocabs}
    (run_dir / "metrics.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print("\nBEST epoch", ckpt["epoch"], "val_mean_acc", round(best, 3))
    for a in ATTRS:
        print(f"  TEST {a:16s} acc={tm[a]['accuracy']:.3f} macro_f1={tm[a]['macro_f1']:.3f} n={tm[a]['n']}")
    print("TEST mean accuracy:", round(tm["mean_accuracy"], 3))
    print("outputs ->", run_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
