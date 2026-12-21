"""Evaluate / ensemble multiple TWA attribute checkpoints (same dataset/vocabs).

Usage:
    .venv\\Scripts\\python.exe scripts\\eval_twa_ensemble.py --ckpts runs\\a\\best.pt runs\\b\\best.pt --split test
Averages softmax probabilities across models; reports per-attribute accuracy + macro-F1.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
import torch
from sklearn.metrics import f1_score
from torch.utils.data import DataLoader

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.train_twa_attributes import ATTRS, AttrDataset, load_data  # noqa: E402
from scripts.export_twa_onnx import build_attrs_model  # noqa: E402


def eval_models(ckpts: list[Path], samples: list[dict], device):
    ds = AttrDataset(samples, train=False)
    dl = DataLoader(ds, batch_size=32, num_workers=0, shuffle=False)
    models_probs = []
    y_true = None
    for ckpt_path in ckpts:
        ck = torch.load(ckpt_path, map_location=device, weights_only=False)
        splits = ck["splits"]
        m = build_attrs_model(ck["arch"], splits).to(device)
        m.load_state_dict(ck["model"]); m.eval()
        probs_all = [[] for _ in ATTRS]
        y_all = []
        with torch.no_grad():
            for x, y, _ in dl:
                x = x.to(device)
                out = m(x)
                for j, o in enumerate(torch.split(out, splits, dim=1)):
                    probs_all[j].append(torch.softmax(o, dim=1).cpu().numpy())
                y_all.append(y.numpy())
        models_probs.append([np.concatenate(p, 0) for p in probs_all])
        y_true = np.concatenate(y_all, 0)
    return models_probs, y_true


def metrics(probs_list, y_true, vocabs):
    res = {}; accs = []; f1s = []
    for j, a in enumerate(ATTRS):
        p_avg = sum(pr[j] for pr in probs_list) / len(probs_list)
        p = p_avg.argmax(1)
        t = y_true[:, j]
        acc = float((p == t).mean()); f1 = float(f1_score(t, p, average="macro", zero_division=0))
        res[a] = {"accuracy": acc, "macro_f1": f1}
        accs.append(acc); f1s.append(f1)
    res["mean_accuracy"] = float(np.mean(accs)); res["mean_macro_f1"] = float(np.mean(f1s))
    return res


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ckpts", nargs="+", required=True)
    ap.add_argument("--split", default="test", choices=["valid", "test"])
    ap.add_argument("--out", default="")
    args = ap.parse_args()
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    samples, vocabs = load_data()
    samples = [s for s in samples if s["split"] == args.split]
    print(f"split={args.split} n={len(samples)} device={device}")
    ckpts = [Path(c) for c in args.ckpts]
    model_probs, y_true = eval_models(ckpts, samples, device)
    rows = {}
    for c, pr in zip(ckpts, model_probs):
        m = metrics([pr], y_true, vocabs)
        rows[str(c)] = m
        print(f"{c.parent.name:45s} acc={m['mean_accuracy']:.3f} f1={m['mean_macro_f1']:.3f} " +
              " ".join(f"{a[:6]}={m[a]['accuracy']:.2f}/{m[a]['macro_f1']:.2f}" for a in ATTRS))
    if len(ckpts) > 1:
        ens = metrics(model_probs, y_true, vocabs)
        rows["ENSEMBLE"] = ens
        print(f"{'ENSEMBLE':45s} acc={ens['mean_accuracy']:.3f} f1={ens['mean_macro_f1']:.3f} " +
              " ".join(f"{a[:6]}={ens[a]['accuracy']:.2f}/{ens[a]['macro_f1']:.2f}" for a in ATTRS))
    if args.out:
        Path(args.out).write_text(json.dumps(rows, indent=2), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
