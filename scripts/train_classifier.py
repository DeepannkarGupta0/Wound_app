"""Stage-2 classifier baseline on the unified manifest (GPU if available).

PURPOSE RIGHT NOW: pipeline smoke test + first baseline on Kaggle data only.
Current labels are provisional and cross-source confounded (T0/T1 from DFU patches,
T2/T3 from pressure-ulcer photos). Treat results as a code-path test, NOT medical
performance. Re-run on DFUC 2021 + doctor-confirmed labels when available.

Usage:
    .venv\\Scripts\\python.exe scripts/train_classifier.py --arch mobilenet_v3_small --epochs 15
    .venv\\Scripts\\python.exe scripts/train_classifier.py --arch efficientnet_b0 --epochs 15 --tag v1_b0
Outputs -> runs/classifier_<tag>_<ts>/ : best.pt, last.pt, metrics.json
"""
from __future__ import annotations

import argparse
import csv
import json
import math
import sys
import time
from collections import Counter
from datetime import datetime
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
from PIL import Image
from torch.utils.data import DataLoader, Dataset
from torchvision import models, transforms

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from wound import preprocess  # noqa: E402

IMAGENET_MEAN = [0.485, 0.456, 0.406]
IMAGENET_STD = [0.229, 0.224, 0.225]
TIER_NAMES = {0: "T0_healthy", 1: "T1_healing", 2: "T2_warning", 3: "T3_urgent"}


def wilson_ci(k: int, n: int, z: float = 1.96) -> tuple[float, float]:
    if n == 0:
        return (0.0, 1.0)
    p = k / n
    denom = 1 + z * z / n
    centre = (p + z * z / (2 * n)) / denom
    half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / denom
    return (max(0.0, centre - half), min(1.0, centre + half))


class TierDataset(Dataset):
    def __init__(self, rows: list[dict], train: bool, cache_dir: Path | None = None):
        self.rows = rows
        self.train = train
        self.cache_dir = cache_dir
        if train:
            self.tf = transforms.Compose([
                transforms.RandomHorizontalFlip(),
                transforms.RandomApply([transforms.RandomRotation(15)], p=0.5),
                transforms.ColorJitter(brightness=0.1, contrast=0.1, saturation=0.05),
                transforms.ToTensor(),
                transforms.Normalize(IMAGENET_MEAN, IMAGENET_STD),
            ])
        else:
            self.tf = transforms.Compose([
                transforms.ToTensor(),
                transforms.Normalize(IMAGENET_MEAN, IMAGENET_STD),
            ])

    def __len__(self):
        return len(self.rows)

    def __getitem__(self, i):
        r = self.rows[i]
        cached = self.cache_dir / f"{r['image_id']}.png" if self.cache_dir else None
        if cached is not None and cached.exists():
            img = Image.open(cached).convert("RGB")
        else:
            path = ROOT / "data" / "raw" / r["source"] / r["rel_path"]
            rgb = preprocess.load_rgb(path)
            x = preprocess.preprocess_rgb(rgb)
            img = Image.fromarray(x)
        return self.tf(img), int(r["tier"])


def build_model(arch: str, num_classes: int = 4):
    if arch == "mobilenet_v3_small":
        m = models.mobilenet_v3_small(weights=models.MobileNet_V3_Small_Weights.DEFAULT)
        m.classifier[-1] = nn.Linear(m.classifier[-1].in_features, num_classes)
    elif arch == "mobilenet_v3_large":
        m = models.mobilenet_v3_large(weights=models.MobileNet_V3_Large_Weights.DEFAULT)
        m.classifier[-1] = nn.Linear(m.classifier[-1].in_features, num_classes)
    elif arch == "efficientnet_b0":
        m = models.efficientnet_b0(weights=models.EfficientNet_B0_Weights.DEFAULT)
        m.classifier[1] = nn.Linear(m.classifier[1].in_features, num_classes)
    else:
        raise ValueError(arch)
    return m


def evaluate(model, loader, device, num_classes=4):
    model.eval()
    cm = np.zeros((num_classes, num_classes), dtype=np.int64)
    with torch.no_grad():
        for x, y in loader:
            x = x.to(device, non_blocking=True)
            logits = model(x)
            pred = logits.argmax(1).cpu().numpy()
            y_np = y.numpy()
            for t, p in zip(y_np, pred):
                cm[t, p] += 1
    recalls = {}
    for c in range(num_classes):
        n = cm[c].sum()
        recalls[c] = float(cm[c, c] / n) if n else float("nan")
    t3_n = int(cm[3].sum())
    t3_k = int(cm[3, 3])
    lo, hi = wilson_ci(t3_k, t3_n)
    metrics = {
        "confusion_matrix": cm.tolist(),
        "per_class_recall": {str(c): recalls[c] for c in range(num_classes)},
        "per_class_support": {str(c): int(cm[c].sum()) for c in range(num_classes)},
        "macro_recall": float(np.nanmean([recalls[c] for c in range(num_classes)])),
        "accuracy": float(np.trace(cm) / max(cm.sum(), 1)),
        "tier3_recall": recalls[3],
        "tier3_recall_ci95_wilson": [lo, hi],
        "tier3_support": t3_n,
    }
    return metrics


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--arch", default="mobilenet_v3_small",
                    choices=["mobilenet_v3_small", "mobilenet_v3_large", "efficientnet_b0"])
    ap.add_argument("--epochs", type=int, default=15)
    ap.add_argument("--batch", type=int, default=32)
    ap.add_argument("--lr", type=float, default=3e-4)
    ap.add_argument("--workers", type=int, default=4)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--tag", default="kaggle_baseline")
    ap.add_argument("--manifest", default=str(ROOT / "data" / "manifests" / "manifest.csv"))
    ap.add_argument("--cache-dir", default="auto", help="'auto' = use data/cache/<preprocess version> if present; 'none' = raw on-the-fly")
    args = ap.parse_args()

    torch.manual_seed(args.seed)
    np.random.seed(args.seed)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    print(f"device: {device}" + (f" ({torch.cuda.get_device_name(0)})" if device.type == "cuda" else ""))
    print(f"preprocess version: {preprocess.VERSION}")

    with open(args.manifest, newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    rows = [r for r in rows if (r.get("tier") or "").strip() and (r.get("split") or "").strip()
            and "classify" in (r.get("task") or "")]
    by_split = {s: [r for r in rows if r["split"] == s] for s in ("train", "val", "test")}
    print("rows:", {s: len(v) for s, v in by_split.items()})
    if not by_split["train"]:
        print("ERROR: no training rows")
        return 1

    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = ROOT / "runs" / f"classifier_{args.tag}_{ts}"
    run_dir.mkdir(parents=True, exist_ok=True)
    (run_dir / "config.json").write_text(json.dumps(vars(args) | {"preprocess_version": preprocess.VERSION,
                                                                   "device": str(device), "run_dir": str(run_dir)}, indent=2), encoding="utf-8")

    cache_dir: Path | None = None
    if args.cache_dir == "auto":
        cand = ROOT / "data" / "cache" / preprocess.VERSION
        if cand.exists():
            cache_dir = cand
    elif args.cache_dir.lower() != "none":
        cache_dir = Path(args.cache_dir)
    n_cached = sum(1 for r in rows if cache_dir and (cache_dir / f"{r['image_id']}.png").exists())
    print(f"preprocess cache: {n_cached}/{len(rows)} rows cached ({cache_dir if cache_dir else 'raw on-the-fly'})")

    train_ds = TierDataset(by_split["train"], train=True, cache_dir=cache_dir)
    val_ds = TierDataset(by_split["val"], train=False, cache_dir=cache_dir)
    test_ds = TierDataset(by_split["test"], train=False, cache_dir=cache_dir)
    dl_kw = dict(batch_size=args.batch, num_workers=args.workers, pin_memory=(device.type == "cuda"),
                 persistent_workers=args.workers > 0)
    train_loader = DataLoader(train_ds, shuffle=True, **dl_kw)
    val_loader = DataLoader(val_ds, shuffle=False, **dl_kw)
    test_loader = DataLoader(test_ds, shuffle=False, **dl_kw)

    counts = Counter(int(r["tier"]) for r in by_split["train"])
    n = sum(counts.values())
    weights = torch.tensor([n / (4 * max(counts[c], 1)) for c in range(4)], dtype=torch.float32, device=device)
    print("train tier counts:", dict(sorted(counts.items())), " class weights:", [round(w, 2) for w in weights.tolist()])

    model = build_model(args.arch).to(device)
    criterion = nn.CrossEntropyLoss(weight=weights)
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-4)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=args.epochs)

    best_score = -1.0
    history = []
    for epoch in range(1, args.epochs + 1):
        model.train()
        t0 = time.time()
        loss_sum, n_seen = 0.0, 0
        for x, y in train_loader:
            x, y = x.to(device, non_blocking=True), y.to(device, non_blocking=True)
            opt.zero_grad(set_to_none=True)
            loss = criterion(model(x), y)
            loss.backward()
            opt.step()
            loss_sum += loss.item() * x.size(0)
            n_seen += x.size(0)
        sched.step()
        val_m = evaluate(model, val_loader, device)
        score = (val_m["tier3_recall"] + val_m["macro_recall"]) / 2
        history.append({"epoch": epoch, "train_loss": loss_sum / n_seen, "val": val_m})
        print(f"epoch {epoch:2d}/{args.epochs}  loss={loss_sum / n_seen:.4f}  "
              f"val_acc={val_m['accuracy']:.3f}  val_recalls=" +
              ",".join(f"{k}:{v:.2f}" for k, v in val_m["per_class_recall"].items()) +
              f"  t3_recall={val_m['tier3_recall']:.3f}  ({time.time() - t0:.1f}s)")
        if score > best_score:
            best_score = score
            torch.save({"model": model.state_dict(), "arch": args.arch, "epoch": epoch,
                        "preprocess_version": preprocess.VERSION, "args": vars(args)}, run_dir / "best.pt")
    torch.save({"model": model.state_dict(), "arch": args.arch, "epoch": args.epochs,
                "preprocess_version": preprocess.VERSION, "args": vars(args)}, run_dir / "last.pt")

    # final test on best checkpoint
    ckpt = torch.load(run_dir / "best.pt", map_location=device, weights_only=False)
    model.load_state_dict(ckpt["model"])
    test_m = evaluate(model, test_loader, device)
    result = {"run_dir": str(run_dir), "best_epoch": ckpt["epoch"], "history": history,
              "test": test_m, "preprocess_version": preprocess.VERSION}
    (run_dir / "metrics.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print("\nBEST epoch", ckpt["epoch"], "| TEST:")
    print("  confusion matrix (rows=true, cols=pred):")
    for c, row in enumerate(test_m["confusion_matrix"]):
        print(f"    {TIER_NAMES[c]:12s} {row}")
    print("  per-class recall:", {k: round(v, 3) for k, v in test_m["per_class_recall"].items()})
    print(f"  macro_recall={test_m['macro_recall']:.3f}  accuracy={test_m['accuracy']:.3f}  "
          f"tier3_recall={test_m['tier3_recall']:.3f} CI={tuple(round(x, 3) for x in test_m['tier3_recall_ci95_wilson'])}")
    print(f"outputs -> {run_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
