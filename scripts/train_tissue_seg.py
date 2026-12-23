"""Train a tissue segmentation baseline for the TWA "wound bed" (tissue type).

Data:
  - LUTSeg (via WoundAI refined): 111 train / 30 val, masks IDs: 0 bg,1 epithelial,2 slough,3 granulation,4 necrotic,5 other(ignore)
  - DFUTissueSegNet: 78 train / 16 val / 16 test, masks: 0 bg,1 fibrin->slough,2 granulation,3 callus->ignore
Unified target classes: 0 background, 1 epithelial, 2 slough, 3 granulation, 4 necrotic, 255 ignore.
Model: torchvision DeepLabV3 + MobileNetV3-Large (COCO-pretrained), 256x256 input.

Usage:
    .venv\\Scripts\\python.exe scripts\\train_tissue_seg.py --epochs 25
Outputs: runs/tissue_seg_<ts>/best.pt, metrics.json
"""
from __future__ import annotations

import argparse
import gc
import json
import random
import sys
import time
from collections import Counter, defaultdict
from datetime import datetime
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from PIL import Image
from torch.utils.data import DataLoader, Dataset
import torchvision.transforms.functional as TF
from torchvision import transforms
from torchvision.models.segmentation import DeepLabV3_MobileNet_V3_Large_Weights, deeplabv3_mobilenet_v3_large

ROOT = Path(__file__).resolve().parents[1]
SIZE = 256
IGNORE = 255
CLASSES = ["background", "epithelial", "slough", "granulation", "necrotic"]
NUM_CLASSES = len(CLASSES)
MEAN = [0.485, 0.456, 0.406]
STD = [0.229, 0.224, 0.225]


def wilson_ci(k: int, n: int, z: float = 1.96):
    if n == 0:
        return (0.0, 1.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * ((p * (1 - p) / n + z * z / (4 * n * n)) ** 0.5) / d
    return (max(0.0, c - h), min(1.0, c + h))


def load_samples(include_pseudo: bool = False, cache_dir: str = "") -> list[dict]:
    samples = []
    # --- LUTSeg from WoundAI_Refined_Dataset metadata
    wroot = ROOT / "data" / "raw" / "woundai_refined"
    meta = next(wroot.rglob("dataset_manifest.csv"))
    wroot = meta.parent.parent
    import csv
    with meta.open(newline="", encoding="utf-8-sig") as f:
        for r in csv.DictReader(f):
            if r["source"] != "LUTSeg":
                continue
            if r["split"] not in ("train", "val"):
                continue
            samples.append({
                "id": r["sample_id"], "source": "LUTSeg", "split": r["split"],
                "image": wroot / r["image"], "mask": wroot / r["mask"],
                "map": {0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: IGNORE},
            })
    # --- WoundTiLS-MG public sample (101 pairs; 5-class masks 0 bg,1 necrotic,2 slough/fibrin,3 granulation,4 epithelial)
    # fold 1 -> test, fold 2 -> val, folds 3-5 -> train (wound-level grouped folds in metadata)
    wt_root = ROOT / "data" / "raw" / "woundtils_mg_github" / "WoundTiLS-MG-main"
    wt_meta = wt_root / "metadata.csv"
    if wt_meta.exists():
        with wt_meta.open(newline="", encoding="utf-8-sig") as f:
            for r in csv.DictReader(f):
                fold = str(r.get("Fold", "")).strip()
                split = "test" if fold == "1" else ("val" if fold == "2" else "train")
                iid = str(r.get("Image_ID", "")).strip()
                img = wt_root / "images" / f"{iid}.jpg"
                msk = wt_root / "masks" / f"{iid}.png"
                if img.exists() and msk.exists():
                    samples.append({
                        "id": f"wtils_{iid}", "source": "WoundTiLS-MG", "split": split,
                        "image": img, "mask": msk,
                        "map": {0: 0, 1: 4, 2: 2, 3: 3, 4: 1},
                    })
    # --- DFUTissueSegNet
    droot = ROOT / "data" / "raw" / "dfutissuesegnet" / "DFUTissueSegNet-main" / "DFUTissue" / "Labeled"
    split_files = {"train": "labeled_train_names.txt", "val": "labeled_val_names.txt", "test": "test_names.txt"}
    for split, fn in split_files.items():
        names = [ln.strip() for ln in (droot / fn).read_text().splitlines() if ln.strip()]
        sub = "Test" if split == "test" else "TrainVal"
        for n in names:
            stem = Path(n).stem
            img = droot / "Original" / "Images" / sub / f"{stem}.png"
            msk = droot / "Original" / "Annotations" / sub / f"{stem}.png"
            if img.exists() and msk.exists():
                samples.append({
                    "id": f"dfu_{stem}", "source": "DFUTissueSegNet", "split": split,
                    "image": img, "mask": msk, "map": {0: 0, 1: 2, 2: 3, 3: IGNORE},
                })
    # --- pseudo-labelled unlabeled DFU images (optional)
    if include_pseudo:
        pmeta = ROOT / "data" / "raw" / "dfutissuesegnet_pseudo" / "manifest.csv"
        if pmeta.exists():
            with pmeta.open(newline="", encoding="utf-8-sig") as f:
                for r in csv.DictReader(f):
                    img = ROOT / r["image"]; msk = ROOT / r["mask"]
                    if img.exists() and msk.exists():
                        samples.append({
                            "id": r["image_id"], "source": "DFUTissueSegNet-pseudo", "split": "train",
                            "image": img, "mask": msk, "map": {0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 255: IGNORE},
                        })
    if cache_dir:
        croot = Path(cache_dir)
        for s in samples:
            safe_id = str(s["id"]).replace("/", "_").replace("\\", "_")
            s["image"] = croot / s["split"] / f"{safe_id}.jpg"
            s["mask"] = croot / s["split"] / f"{safe_id}_mask.png"
    return samples


HEALTHY_DIR = ROOT / "data" / "raw" / "lowerlimb_wound_clean" / "healthy" / "images"


class SegDataset(Dataset):
    def __init__(self, samples: list[dict], train: bool = False, copy_paste: bool = False, aug: str = "basic"):
        self.samples = samples
        self.train = train
        self.copy_paste = copy_paste
        self.aug = aug
        self.healthy = sorted(HEALTHY_DIR.glob("*.jpg")) if (copy_paste and HEALTHY_DIR.exists()) else []

    def __len__(self):
        return len(self.samples)

    def __getitem__(self, i):
        s = self.samples[i]
        im = Image.open(s["image"])
        try:
            if im.format == "JPEG":
                # fast reduced decode for very large smartphone photos (prevents MemoryError)
                im.draft("RGB", (SIZE * 2, SIZE * 2))
            img = im.convert("RGB").resize((SIZE, SIZE), Image.BILINEAR)
            img_arr = np.array(img, dtype=np.float32) / 255.0
        finally:
            im.close()
        msk = Image.open(s["mask"])
        try:
            if msk.mode == "P":
                msk = msk.convert("L")
            msk = msk.resize((SIZE, SIZE), Image.NEAREST)
            m_arr = np.array(msk, dtype=np.int64)
        finally:
            msk.close()
        lut = np.full(256, IGNORE, dtype=np.int64)
        for k, v in s["map"].items():
            lut[k] = v
        m_arr = lut[np.clip(m_arr, 0, 255)]
        # copy-paste augmentation: paste wound crop+mask onto a random healthy-foot background
        if self.copy_paste and self.train and self.healthy and random.random() < 0.35:
            fg = (m_arr > 0) & (m_arr != IGNORE)
            ys, xs = np.nonzero(fg)
            if len(xs) > 20:
                y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
                # source image is decoded at 256 already (img_arr); use it as patch
                patch_img = img_arr[y0:y1, x0:x1].copy()
                patch_msk = m_arr[y0:y1, x0:x1].copy()
                hp = random.choice(self.healthy)
                try:
                    him = Image.open(hp)
                    try:
                        if him.format == "JPEG":
                            him.draft("RGB", (SIZE * 2, SIZE * 2))
                        hb = np.array(him.convert("RGB").resize((SIZE, SIZE), Image.BILINEAR), dtype=np.float32) / 255.0
                    finally:
                        him.close()
                    # random scale down of pasted patch (0.5 - 1.0) keeping aspect
                    scale = random.uniform(0.5, 1.0)
                    ph, pw = max(1, int(patch_img.shape[0] * scale)), max(1, int(patch_img.shape[1] * scale))
                    if ph < SIZE and pw < SIZE:
                        pi = np.array(Image.fromarray((patch_img * 255).astype(np.uint8)).resize((pw, ph), Image.BILINEAR), dtype=np.float32) / 255.0
                        pm = np.array(Image.fromarray(patch_msk.astype(np.uint8)).resize((pw, ph), Image.NEAREST))
                        ty = random.randint(0, SIZE - ph); tx = random.randint(0, SIZE - pw)
                        msk_patch = (pm != IGNORE) & (pm > 0)
                        hb[ty:ty + ph, tx:tx + pw][msk_patch] = pi[msk_patch]
                        # background stays 0 outside pasted wound
                        m_arr = np.zeros((SIZE, SIZE), dtype=np.int64)
                        sub = m_arr[ty:ty + ph, tx:tx + pw]
                        sub[msk_patch] = pm[msk_patch]
                        img_arr = hb
                except Exception:
                    pass
        if self.train:
            if random.random() < 0.5:
                img_arr = img_arr[:, ::-1].copy(); m_arr = m_arr[:, ::-1].copy()
            if random.random() < 0.5:
                img_arr = img_arr[::-1].copy(); m_arr = m_arr[::-1].copy()
            # mild brightness/contrast jitter
            if self.aug == "strong":
                if random.random() < 0.7:
                    alpha = random.uniform(0.85, 1.15); beta = random.uniform(-0.08, 0.08)
                    img_arr = np.clip(img_arr * alpha + beta, 0, 1)
                if random.random() < 0.3:
                    gain = np.array([random.uniform(0.95, 1.05) for _ in range(3)], dtype=np.float32)
                    img_arr = np.clip(img_arr * gain, 0, 1)
            elif random.random() < 0.5:
                alpha = random.uniform(0.9, 1.1); beta = random.uniform(-0.05, 0.05)
                img_arr = np.clip(img_arr * alpha + beta, 0, 1)
        x = torch.from_numpy(img_arr.transpose(2, 0, 1)).float()
        y = torch.from_numpy(m_arr).long()
        if self.train:
            if self.aug == "strong":
                angle = random.uniform(-20, 20)
                scale = random.uniform(0.9, 1.1)
                max_dx = int(SIZE * 0.06); max_dy = int(SIZE * 0.06)
                tx = random.randint(-max_dx, max_dx); ty = random.randint(-max_dy, max_dy)
                x = TF.affine(x, angle, translate=[tx, ty], scale=scale, shear=[0.0, 0.0],
                              interpolation=TF.InterpolationMode.BILINEAR, fill=0.0)
                y = TF.affine(y.unsqueeze(0).float(), angle, translate=[tx, ty], scale=scale, shear=[0.0, 0.0],
                              interpolation=TF.InterpolationMode.NEAREST, fill=float(IGNORE)).squeeze(0).round().long()
            elif random.random() < 0.5:
                angle = random.uniform(-15, 15)
                x = TF.rotate(x, angle, interpolation=TF.InterpolationMode.BILINEAR)
                y = TF.rotate(y.unsqueeze(0).float(), angle, interpolation=TF.InterpolationMode.NEAREST,
                              fill=float(IGNORE)).squeeze(0).round().long()
        x = TF.normalize(x, MEAN, STD)
        return x, y


def update_confusion(cm: np.ndarray, pred: np.ndarray, target: np.ndarray):
    valid = target != IGNORE
    p = pred[valid].astype(np.int64); t = target[valid].astype(np.int64)
    idx = t * NUM_CLASSES + p
    cm += np.bincount(idx, minlength=NUM_CLASSES * NUM_CLASSES).reshape(NUM_CLASSES, NUM_CLASSES)


def metrics_from_cm(cm: np.ndarray) -> dict:
    per = {}
    dices = []
    for c in range(NUM_CLASSES):
        tp = int(cm[c, c]); fp = int(cm[:, c].sum() - tp); fn = int(cm[c].sum() - tp)
        iou = tp / (tp + fp + fn) if (tp + fp + fn) else None
        dice = 2 * tp / (2 * tp + fp + fn) if (2 * tp + fp + fn) else None
        per[CLASSES[c]] = {"iou": iou, "dice": dice, "support_pixels": int(cm[c].sum())}
        if c > 0 and dice is not None:
            dices.append(dice)
    return {"per_class": per, "mean_foreground_dice": float(np.mean(dices)) if dices else None,
            "confusion_matrix": cm.tolist()}


@torch.no_grad()
def evaluate(model, loader, device, tta: bool = False, amp: bool = False):
    model.eval()
    cm_all = np.zeros((NUM_CLASSES, NUM_CLASSES), dtype=np.int64)
    cm_by_source = defaultdict(lambda: np.zeros((NUM_CLASSES, NUM_CLASSES), dtype=np.int64))
    dom_correct = 0; dom_total = 0; dom_by_source = defaultdict(lambda: [0, 0])
    comp_abs_err = []
    for x, y in loader:
        x = x.to(device, non_blocking=True)
        with torch.amp.autocast(device_type=device.type, enabled=amp):
            if tta:
                probs = F.softmax(model(x)["out"], dim=1).float()
                for dims in ((2,), (3,), (2, 3)):
                    out = model(torch.flip(x, dims))["out"]
                    out = torch.flip(out, dims)  # un-flip output before averaging
                    probs = probs + F.softmax(out, dim=1).float()
                pred = (probs / 4.0).argmax(1).cpu().numpy()
            else:
                logits = model(x)["out"]
                pred = logits.argmax(1).cpu().numpy()
        tgt = y.numpy()
        for i in range(len(tgt)):
            update_confusion(cm_all, pred[i], tgt[i])
            # per-sample dominant tissue accuracy + composition MAE (uses sample source stored separately? loader order tracked outside)
            t = tgt[i]; p = pred[i]
            tc = np.array([(t == c).sum() for c in range(1, NUM_CLASSES)], dtype=np.float64)
            pc = np.array([(p == c).sum() for c in range(1, NUM_CLASSES)], dtype=np.float64)
            if tc.sum() > 0:
                dom_total += 1
                dom_correct += int(tc.argmax() == pc.argmax())
                comp_abs_err.append(float(np.abs(tc / tc.sum() - pc / max(pc.sum(), 1)).mean()))
    return metrics_from_cm(cm_all), dom_correct, dom_total, comp_abs_err


def dice_loss(logits: torch.Tensor, target: torch.Tensor, num_classes: int = NUM_CLASSES) -> torch.Tensor:
    """Soft multi-class Dice loss over foreground classes (ignore 255)."""
    probs = F.softmax(logits, dim=1)
    valid = (target != IGNORE).float()
    loss = logits.new_tensor(0.0)
    n = 0
    for c in range(1, num_classes):
        p = probs[:, c] * valid
        t = (target == c).float() * valid
        inter = (p * t).sum()
        denom = p.sum() + t.sum()
        loss = loss + (1.0 - (2.0 * inter + 1e-5) / (denom + 1e-5))
        n += 1
    return loss / max(n, 1)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--epochs", type=int, default=25)
    ap.add_argument("--batch", type=int, default=8)
    ap.add_argument("--lr", type=float, default=3e-4)
    ap.add_argument("--workers", type=int, default=0)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--tag", default="combined")
    ap.add_argument("--resume", default="", help="path to checkpoint to fine-tune from")
    ap.add_argument("--dice-weight", type=float, default=0.5)
    ap.add_argument("--power", type=float, default=0.65, help="class-weight exponent on inverse pixel frequency")
    ap.add_argument("--size", type=int, default=256, help="input image size")
    ap.add_argument("--tta", action="store_true", help="test-time flip augmentation for val/test")
    ap.add_argument("--use-pseudo", action="store_true", help="include pseudo-labelled unlabeled DFU images in train")
    ap.add_argument("--copy-paste", action="store_true", help="copy-paste augmentation on healthy feet backgrounds")
    ap.add_argument("--aug", default="basic", choices=["basic", "strong"])
    ap.add_argument("--label-smoothing", type=float, default=0.0)
    ap.add_argument("--warmup", type=int, default=0)
    ap.add_argument("--eta-min", type=float, default=0.0)
    ap.add_argument("--cache-dir", default="", help="optional folder with pre-resized split/<id>.jpg + <id>_mask.png")
    ap.add_argument("--amp", action="store_true", help="mixed precision (less GPU memory)")
    ap.add_argument("--dropout", type=float, default=0.1, help="dropout in DeepLab classifier head")
    args = ap.parse_args()
    global SIZE
    SIZE = args.size
    random.seed(args.seed); np.random.seed(args.seed); torch.manual_seed(args.seed)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    print("device:", device, "| preprocess version: TWA-v1")

    all_samples = load_samples(include_pseudo=args.use_pseudo, cache_dir=args.cache_dir)
    by_split = defaultdict(list)
    for s in all_samples:
        by_split[s["split"]].append(s)
    print("samples:", {k: len(v) for k, v in by_split.items()},
          "by source:", Counter((s["source"], s["split"]) for s in all_samples))

    train_ds = SegDataset(by_split["train"], train=True, copy_paste=args.copy_paste, aug=args.aug)
    val_ds = SegDataset(by_split["val"], train=False)
    test_ds = SegDataset(by_split["test"], train=False)
    dl_kw = dict(batch_size=args.batch, num_workers=args.workers, pin_memory=False,
                 persistent_workers=args.workers > 0)
    train_loader = DataLoader(train_ds, shuffle=True, drop_last=len(train_ds) > args.batch, **dl_kw)
    val_loader = DataLoader(val_ds, shuffle=False, **dl_kw)
    test_loader = DataLoader(test_ds, shuffle=False, **dl_kw)

    # class weights from train pixel frequency (ignore 255)
    cnt = np.zeros(NUM_CLASSES, dtype=np.float64)
    for s in by_split["train"]:
        m = Image.open(s["mask"])
        if m.mode == "P":
            m = m.convert("L")
        arr = np.asarray(m.resize((128, 128), Image.NEAREST)).astype(np.int64)
        lut = np.full(256, IGNORE, dtype=np.int64)
        for k, v in s["map"].items():
            lut[k] = v
        a = lut[np.clip(arr, 0, 255)]
        a = a[a != IGNORE]
        cnt += np.bincount(a, minlength=NUM_CLASSES)
    freq = cnt / max(cnt.sum(), 1)
    w = np.power(1.0 / np.maximum(freq, 1e-8), args.power)
    w[0] *= 0.20  # down-weight background dominance
    w = w / w.mean()
    weights = torch.tensor(w, dtype=torch.float32, device=device)
    print("pixel counts:", cnt.astype(int).tolist(), "weights:", [round(x, 2) for x in w.tolist()])

    model = deeplabv3_mobilenet_v3_large(weights=DeepLabV3_MobileNet_V3_Large_Weights.DEFAULT, aux_loss=True)
    # torchvision's MobileNetV3 DeepLab head can use different aux channel dims; disable aux head for simplicity
    model.aux_classifier = None
    model.classifier[4] = nn.Conv2d(256, NUM_CLASSES, kernel_size=1)
    if len(model.classifier) > 3 and isinstance(model.classifier[3], nn.Dropout):
        model.classifier[3].p = args.dropout
    if args.resume:
        ck = torch.load(args.resume, map_location="cpu", weights_only=False)
        model.load_state_dict(ck["model"])
        print("resumed weights from", args.resume, "epoch", ck.get("epoch"))
    model = model.to(device)
    criterion = nn.CrossEntropyLoss(weight=weights, ignore_index=IGNORE, label_smoothing=args.label_smoothing)
    opt = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-4)
    if args.warmup > 0:
        warm = torch.optim.lr_scheduler.LinearLR(opt, start_factor=0.1, total_iters=args.warmup)
        cos = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=max(1, args.epochs - args.warmup), eta_min=args.eta_min)
        sched = torch.optim.lr_scheduler.SequentialLR(opt, schedulers=[warm, cos], milestones=[args.warmup])
    else:
        sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=args.epochs, eta_min=args.eta_min)

    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = ROOT / "runs" / f"tissue_seg_{args.tag}_{ts}"
    run_dir.mkdir(parents=True, exist_ok=True)
    (run_dir / "config.json").write_text(json.dumps(vars(args) | {"classes": CLASSES, "size": SIZE}, indent=2), encoding="utf-8")

    best_dice = -1.0; history = []
    scaler = torch.amp.GradScaler("cuda", enabled=args.amp and device.type == "cuda")
    if args.resume:
        m0, dc0, dt0, _ = evaluate(model, val_loader, device, tta=args.tta, amp=args.amp)
        best_dice = m0["mean_foreground_dice"] or -1.0
        torch.save({"model": model.state_dict(), "classes": CLASSES, "size": SIZE, "epoch": 0,
                    "args": vars(args), "history": []}, run_dir / "best.pt")
        print(f"resume baseline val_mDice={best_dice:.4f} dom={dc0}/{dt0}")
    for epoch in range(1, args.epochs + 1):
        model.train(); t0 = time.time(); loss_sum = 0.0; nseen = 0
        for x, y in train_loader:
            x, y = x.to(device), y.to(device)
            opt.zero_grad(set_to_none=True)
            with torch.amp.autocast(device_type=device.type, enabled=args.amp):
                out = model(x)
                logits = out["out"]
                loss = criterion(logits, y) + args.dice_weight * dice_loss(logits.float(), y)
                if "aux" in out and out["aux"] is not None:
                    aux = out["aux"]
                    if aux.shape[-2:] != y.shape[-2:]:
                        aux = F.interpolate(aux, size=y.shape[-2:], mode="bilinear", align_corners=False)
                    loss = loss + 0.4 * criterion(aux, y)
            scaler.scale(loss).backward()
            scaler.step(opt)
            scaler.update()
            loss_sum += loss.item() * x.size(0); nseen += x.size(0)
        sched.step()
        val_m, dc, dt, errs = evaluate(model, val_loader, device, tta=args.tta, amp=args.amp)
        md = val_m["mean_foreground_dice"]
        history.append({"epoch": epoch, "loss": loss_sum / nseen, "val_mdice": md})
        print(f"epoch {epoch:2d}/{args.epochs} loss={loss_sum / nseen:.4f} val_mDice={md:.4f} "
              f"epi={val_m['per_class']['epithelial']['dice']} slough={val_m['per_class']['slough']['dice']} "
              f"gran={val_m['per_class']['granulation']['dice']} necr={val_m['per_class']['necrotic']['dice']} "
              f"dom_acc={dc}/{dt} ({time.time() - t0:.1f}s)", flush=True)
        if md is not None and md > best_dice:
            best_dice = md
            torch.save({"model": model.state_dict(), "classes": CLASSES, "size": SIZE, "epoch": epoch,
                        "args": vars(args), "history": history}, run_dir / "best.pt")
        del val_m, errs
        gc.collect()
        torch.cuda.empty_cache()
    torch.save({"model": model.state_dict(), "classes": CLASSES, "size": SIZE, "epoch": args.epochs, "args": vars(args)}, run_dir / "last.pt")

    # final test
    ckpt = torch.load(run_dir / "best.pt", map_location=device, weights_only=False)
    model.load_state_dict(ckpt["model"])
    test_m, dc, dt, errs = evaluate(model, test_loader, device, tta=args.tta, amp=args.amp)
    # per-source val/test eval quickly
    def eval_subset(samples):
        if not samples: return None
        ds = SegDataset(samples, train=False)
        dl = DataLoader(ds, batch_size=args.batch, num_workers=0)
        m, c_, t_, e_ = evaluate(model, dl, device, tta=args.tta, amp=args.amp)
        return {"mdice": m["mean_foreground_dice"], "per_class_dice": {k: v["dice"] for k, v in m["per_class"].items()},
                "dominant_tissue_acc": c_ / t_ if t_ else None, "n": len(samples)}
    subset = {}
    for split in ("val", "test"):
        for src in sorted({s["source"] for s in all_samples}):
            rs = [s for s in by_split[split] if s["source"] == src]
            if rs:
                subset[f"{split}_{src}"] = eval_subset(rs)
    result = {"run_dir": str(run_dir), "best_epoch": ckpt["epoch"], "history": history, "size": SIZE, "tta": args.tta,
              "val": next((h["val_mdice"] for h in history if h["epoch"] == ckpt["epoch"]), None),
              "test": test_m, "subset": subset,
              "test_dominant_tissue_acc": dc / dt if dt else None, "test_dominant_n": dt,
              "test_composition_mae": float(np.mean(errs)) if errs else None}
    (run_dir / "metrics.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print("\nBEST epoch", ckpt["epoch"], "val_mDice", best_dice)
    for k, v in subset.items():
        if v:
            print(f"  {k}: mDice={v['mdice']:.4f} dom_acc={v['dominant_tissue_acc']} n={v['n']} per_class={ {kk: (round(vv,3) if vv is not None else None) for kk,vv in v['per_class_dice'].items()} }")
    print(f"TEST(DFU n={dt}): dominant = {dc}/{dt} = {dc/dt:.3f} CI={tuple(round(x,3) for x in wilson_ci(dc,dt))}  mDice={test_m['mean_foreground_dice']:.4f}  comp_MAE={result['test_composition_mae']:.3f}")
    print("outputs ->", run_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
