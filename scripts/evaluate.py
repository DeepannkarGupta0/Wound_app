"""Shared evaluation harness — works for PyTorch checkpoints and any ONNX model
(fp32 or INT8) that follows contracts/HANDOFF.md.

Usage:
  # evaluate a model on a manifest split
  .venv\\Scripts\\python.exe scripts/evaluate.py --model contracts/models/classifier_mobilenet_v3_small_smoketest.onnx
  .venv\\Scripts\\python.exe scripts/evaluate.py --model runs/.../best.pt --split test

  # guardrail comparison (e.g. fp32 baseline vs INT8 candidate) — exit 1 if Tier-3 recall drops too much
  .venv\\Scripts\\python.exe scripts/evaluate.py --compare reports/eval_fp32.json reports/eval_int8.json --max-tier3-drop 0.02

Outputs JSON + Markdown into reports/ (or --out-dir), plus predictions.csv in the same folder.
Metrics: confusion matrix, per-class recall/precision/support, macro recall, accuracy,
Tier-3 recall with 95% Wilson CI, stratified breakdowns (source, wound_type, skin_tone, lighting
when present).
"""
from __future__ import annotations

import argparse
import csv
import json
import math
import sys
from collections import Counter, defaultdict
from datetime import datetime
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from wound import preprocess  # noqa: E402

CLASSES = ["T0_healthy", "T1_healing", "T2_warning", "T3_urgent"]
IMAGENET_MEAN = np.array([0.485, 0.456, 0.406], dtype=np.float32)
IMAGENET_STD = np.array([0.229, 0.224, 0.225], dtype=np.float32)


def wilson_ci(k: int, n: int, z: float = 1.96) -> list[float]:
    if n == 0:
        return [0.0, 1.0]
    p = k / n
    denom = 1 + z * z / n
    centre = (p + z * z / (2 * n)) / denom
    half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / denom
    return [max(0.0, centre - half), min(1.0, centre + half)]


def metrics_block(records: list[dict]) -> dict:
    """records: list of {tier:int, pred:int, prob:list[float]}."""
    cm = np.zeros((4, 4), dtype=np.int64)
    for r in records:
        cm[r["tier"], r["pred"]] += 1
    per_class = {}
    for c in range(4):
        tp = int(cm[c, c])
        support = int(cm[c].sum())
        pred_pos = int(cm[:, c].sum())
        per_class[str(c)] = {
            "name": CLASSES[c], "support": support, "recall": (tp / support) if support else None,
            "precision": (tp / pred_pos) if pred_pos else None,
        }
    recalls = [per_class[str(c)]["recall"] for c in range(4) if per_class[str(c)]["recall"] is not None]
    t3 = per_class["3"]
    return {
        "n": len(records),
        "confusion_matrix": cm.tolist(),
        "per_class": per_class,
        "macro_recall": float(np.mean(recalls)) if recalls else None,
        "accuracy": float(np.trace(cm) / max(cm.sum(), 1)) if records else None,
        "tier3_recall": t3["recall"],
        "tier3_support": t3["support"],
        "tier3_recall_ci95_wilson": wilson_ci(int(cm[3, 3]), int(cm[3].sum())),
    }


class Backend:
    def __init__(self, model_path: Path):
        self.model_path = model_path
        self.kind = ""
        self.contract = {}
        if model_path.suffix.lower() == ".onnx":
            import onnxruntime as ort
            self.kind = "onnx"
            sidecar = model_path.with_suffix(".json")
            if sidecar.exists():
                self.contract = json.loads(sidecar.read_text(encoding="utf-8"))
            self.sess = ort.InferenceSession(str(model_path), providers=["CPUExecutionProvider"])
            self.in_name = self.sess.get_inputs()[0].name
            self.out_name = self.sess.get_outputs()[0].name
        elif model_path.suffix.lower() in (".pt", ".pth"):
            import torch
            from scripts.train_classifier import build_model
            self.kind = "pt"
            ckpt = torch.load(model_path, map_location="cpu", weights_only=False)
            self.arch = ckpt["arch"]
            self.torch = torch
            self.net = build_model(self.arch, 4)
            self.net.load_state_dict(ckpt["model"])
            self.net.eval()
        else:
            raise ValueError(f"unsupported model file: {model_path}")

    def predict(self, batch_np: np.ndarray) -> np.ndarray:
        """batch_np: float32 NCHW normalized."""
        if self.kind == "onnx":
            return self.sess.run([self.out_name], {self.in_name: batch_np})[0]
        with self.torch.no_grad():
            return self.net(self.torch.from_numpy(batch_np)).numpy()


def load_normalized(rows: list[dict], cache_dir: Path) -> np.ndarray:
    arr = np.empty((len(rows), 224, 224, 3), dtype=np.float32)
    for i, r in enumerate(rows):
        cached = cache_dir / f"{r['image_id']}.png"
        if cached.exists():
            img = np.asarray(Image.open(cached).convert("RGB"), dtype=np.uint8)
        else:
            raw = ROOT / "data" / "raw" / r["source"] / r["rel_path"]
            img = preprocess.preprocess_rgb(preprocess.load_rgb(raw))
        arr[i] = img.astype(np.float32) / 255.0
    arr = (arr - IMAGENET_MEAN) / IMAGENET_STD
    return arr.transpose(0, 3, 1, 2)


def softmax(x: np.ndarray) -> np.ndarray:
    x = x - x.max(axis=1, keepdims=True)
    e = np.exp(x)
    return e / e.sum(axis=1, keepdims=True)


def evaluate_model(args) -> int:
    model_path = Path(args.model)
    manifest = Path(args.manifest)
    with manifest.open(newline="", encoding="utf-8-sig") as f:
        all_rows = list(csv.DictReader(f))
    rows = [r for r in all_rows if r["split"] == args.split and (r.get("tier") or "").strip()
            and "classify" in (r.get("task") or "")]
    if not rows:
        print(f"ERROR: no labelled classify rows in split '{args.split}'")
        return 1

    cache_dir = Path(args.cache_dir) if args.cache_dir else ROOT / "data" / "cache" / preprocess.VERSION
    backend = Backend(model_path)
    if backend.kind == "onnx" and backend.contract.get("preprocess_version") not in (None, preprocess.VERSION):
        print(f"WARN: model sidecar preprocess_version={backend.contract.get('preprocess_version')} "
              f"!= current {preprocess.VERSION}")

    feats = load_normalized(rows, cache_dir)
    logits_all = []
    for i in range(0, len(rows), args.batch):
        logits_all.append(backend.predict(feats[i:i + args.batch]))
    logits = np.concatenate(logits_all, axis=0)
    probs = softmax(logits)
    preds = probs.argmax(axis=1)

    records = []
    pred_rows = []
    for r, p, pr in zip(rows, preds, probs):
        tier = int(r["tier"])
        rec = {"tier": tier, "pred": int(p), "prob": [float(v) for v in pr]}
        records.append(rec)
        pred_rows.append({
            "image_id": r["image_id"], "source": r["source"], "source_label": r["source_label"],
            "wound_type": r["wound_type"], "tier_true": tier, "tier_pred": int(p),
            "correct": int(p == tier), "prob_T0": f"{pr[0]:.5f}", "prob_T1": f"{pr[1]:.5f}",
            "prob_T2": f"{pr[2]:.5f}", "prob_T3": f"{pr[3]:.5f}",
            "skin_tone": r.get("skin_tone", ""), "lighting": r.get("lighting", ""),
        })

    overall = metrics_block(records)
    strata = {}
    for col in ("source", "wound_type", "skin_tone", "lighting"):
        vals = [r for r in rows if (r.get(col) or "").strip()]
        if not vals or col in ("source",):
            pass
        by_val = defaultdict(list)
        for r, rec in zip(rows, records):
            v = (r.get(col) or "").strip() or "(blank)"
            by_val[v].append(rec)
        if len(by_val) > 1 or (col in ("source", "wound_type")):
            strata[col] = {v: metrics_block(rs) for v, rs in sorted(by_val.items())}
        elif col in ("skin_tone", "lighting"):
            strata[col] = {"status": "no annotations yet (column blank)"}

    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    out_dir = Path(args.out_dir) if args.out_dir else ROOT / "reports"
    out_dir.mkdir(parents=True, exist_ok=True)
    stem = f"eval_{model_path.stem}_{args.split}_{ts}"
    result = {
        "model": str(model_path), "model_kind": backend.kind, "model_size_bytes": model_path.stat().st_size,
        "split": args.split, "preprocess_version": preprocess.VERSION,
        "model_preprocess_version": backend.contract.get("preprocess_version"),
        "generated_at": ts, "overall": overall, "strata": strata,
    }
    json_path = out_dir / f"{stem}.json"
    json_path.write_text(json.dumps(result, indent=2), encoding="utf-8")
    with (out_dir / f"{stem}_predictions.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(pred_rows[0].keys()))
        w.writeheader()
        w.writerows(pred_rows)

    # markdown report
    lines = [f"# Eval: {model_path.name} on split `{args.split}`", "",
             f"- model: `{model_path}` ({backend.kind}, {model_path.stat().st_size / 1e6:.2f} MB)",
             f"- preprocess version: `{preprocess.VERSION}` (model: `{backend.contract.get('preprocess_version')}`)",
             f"- n = {overall['n']}", "",
             "## Overall", "",
             f"- accuracy: **{overall['accuracy']:.3f}**",
             f"- macro recall: **{overall['macro_recall']:.3f}**",
             f"- Tier-3 recall: **{overall['tier3_recall']:.3f}** (95% CI {overall['tier3_recall_ci95_wilson'][0]:.3f}–{overall['tier3_recall_ci95_wilson'][1]:.3f}, support {overall['tier3_support']})",
             "", "### Confusion matrix (rows = true, cols = pred)", "",
             "| true \\ pred | " + " | ".join(CLASSES) + " | recall | support |",
             "|---|" + "---|" * 6]
    for c in range(4):
        row = overall["confusion_matrix"][c]
        pc = overall["per_class"][str(c)]
        lines.append(f"| {CLASSES[c]} | " + " | ".join(str(x) for x in row) + f" | {pc['recall']:.3f} | {pc['support']} |")
    def _f(x, nd=3):
        return "n/a" if x is None else f"{x:.{nd}f}"

    for col, vals in strata.items():
        lines += ["", f"## By `{col}`", ""]
        if "status" in vals:
            lines.append(vals["status"]); continue
        lines += ["| " + col + " | n | acc | macro recall | T3 recall (CI) | T3 support |",
                  "|---|---|---|---|---|---|"]
        for v, m in vals.items():
            ci = m["tier3_recall_ci95_wilson"]
            lines.append(f"| {v} | {m['n']} | {_f(m['accuracy'])} | {_f(m['macro_recall'])} | "
                         f"{_f(m['tier3_recall'])} ({ci[0]:.3f}–{ci[1]:.3f}) | {m['tier3_support']} |")
    md_path = out_dir / f"{stem}.md"
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"evaluated {model_path.name} on {args.split} (n={overall['n']}):")
    print(f"  accuracy={overall['accuracy']:.3f}  macro_recall={overall['macro_recall']:.3f}  "
          f"T3_recall={overall['tier3_recall']:.3f} CI={tuple(round(x, 3) for x in overall['tier3_recall_ci95_wilson'])}")
    for c in range(4):
        pc = overall["per_class"][str(c)]
        print(f"  {CLASSES[c]:12s} recall={pc['recall']:.3f} precision={(pc['precision'] or 0):.3f} support={pc['support']}")
    print("  confusion:", overall["confusion_matrix"])
    print(f"  reports -> {json_path} , {md_path}")
    return 0


def compare_reports(args) -> int:
    base = json.loads(Path(args.compare[0]).read_text(encoding="utf-8"))
    cand = json.loads(Path(args.compare[1]).read_text(encoding="utf-8"))
    b, c = base["overall"], cand["overall"]
    lines = ["# Guardrail comparison (baseline -> candidate)", "",
             f"- baseline: `{base['model']}` ({base['model_size_bytes'] / 1e6:.2f} MB, split `{base['split']}`)",
             f"- candidate: `{cand['model']}` ({cand['model_size_bytes'] / 1e6:.2f} MB, split `{cand['split']}`)", ""]
    if base["split"] != cand["split"]:
        lines.append(f"WARN: splits differ ({base['split']} vs {cand['split']})")
    lines += ["| metric | baseline | candidate | delta |", "|---|---|---|---|",
              f"| accuracy | {b['accuracy']:.4f} | {c['accuracy']:.4f} | {c['accuracy'] - b['accuracy']:+.4f} |",
              f"| macro recall | {b['macro_recall']:.4f} | {c['macro_recall']:.4f} | {c['macro_recall'] - b['macro_recall']:+.4f} |",
              f"| Tier-3 recall | {b['tier3_recall']:.4f} | {c['tier3_recall']:.4f} | {c['tier3_recall'] - b['tier3_recall']:+.4f} |"]
    for k in range(4):
        rb, rc = b["per_class"][str(k)]["recall"], c["per_class"][str(k)]["recall"]
        if rb is not None and rc is not None:
            lines.append(f"| recall {CLASSES[k]} | {rb:.4f} | {rc:.4f} | {rc - rb:+.4f} |")
    drop = b["tier3_recall"] - c["tier3_recall"]
    passed = drop <= args.max_tier3_drop
    verdict = "PASS" if passed else "FAIL"
    lines += ["", f"**Guardrail: {verdict}** - Tier-3 recall drop = {drop:+.4f} (allowed <= {args.max_tier3_drop})"]
    if cand.get("model_size_bytes") and base.get("model_size_bytes"):
        lines.append(f"Size change: {base['model_size_bytes'] / 1e6:.2f} MB -> {cand['model_size_bytes'] / 1e6:.2f} MB")
    report = "\n".join(lines) + "\n"
    print(report)
    out_dir = Path(args.out_dir) if args.out_dir else ROOT / "reports"
    out_dir.mkdir(parents=True, exist_ok=True)
    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    (out_dir / f"compare_{ts}.md").write_text(report, encoding="utf-8")
    return 0 if passed else 1


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", help="path to .onnx or .pt checkpoint")
    ap.add_argument("--manifest", default=str(ROOT / "data" / "manifests" / "manifest.csv"))
    ap.add_argument("--split", default="test", choices=["train", "val", "test"])
    ap.add_argument("--batch", type=int, default=32)
    ap.add_argument("--cache-dir", default="")
    ap.add_argument("--out-dir", default="")
    ap.add_argument("--compare", nargs=2, metavar=("BASELINE_JSON", "CANDIDATE_JSON"),
                    help="compare two eval JSON reports (guardrail check)")
    ap.add_argument("--max-tier3-drop", type=float, default=0.02)
    args = ap.parse_args()
    if args.compare:
        return compare_reports(args)
    if not args.model:
        ap.error("--model is required unless --compare is used")
    return evaluate_model(args)


if __name__ == "__main__":
    raise SystemExit(main())
