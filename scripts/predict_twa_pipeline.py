"""Full TWA on-device-style pipeline using exported ONNX models:

  1. wound_type_gate_v1    -> Normal / ulcer-type / out-of-scope wound type
  2. wound_binseg_v1       -> binary wound mask (area %, bbox)
  3. twa_tissue_seg_v1     -> tissue % (restricted to predicted wound mask, flip TTA un-flipped)
  4. twa_attrs_v1          -> wound-bed attributes (type, thickness, tissue colour, exudate, infection)
  5. draft rules           -> DRAFT 4-label patient output (contracts/TWA_TO_4_LABELS_DRAFT.md)

Usage:
  .venv\\Scripts\\python.exe scripts\\predict_twa_pipeline.py --image <photo.jpg> [--progress first_visit]
NOT a medical device; all outputs are research/DRAFT until doctor sign-off.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts.predict_twa import MODELS, MEAN, STD, softmax, prep, run_attrs, draft_four_label, DISCLAIMER  # noqa: E402


def load_sidecar(name: str) -> dict:
    return json.loads((MODELS / f"{name}.json").read_text(encoding="utf-8"))


def run_gate(path: Path, sidecar: dict) -> dict:
    import onnxruntime as ort
    sess = ort.InferenceSession(str(MODELS / sidecar["onnx_file"]), providers=["CPUExecutionProvider"])
    size = sidecar["input"]["shape"][2]
    x = prep(path, size)
    out = sess.run([sidecar["output"]["name"]], {sidecar["input"]["name"]: x})[0][0]
    probs = softmax(out)
    idx = int(probs.argmax())
    label = sidecar["classes"][idx]
    groups = sidecar["class_groups"]
    scope = "in_scope_ulcer" if label in groups["ulcer_in_scope"] else ("normal" if label in groups["normal"] else "out_of_scope")
    return {"label": label, "confidence": round(float(probs[idx]), 3), "scope": scope,
            "top3": [{"label": sidecar["classes"][i], "prob": round(float(probs[i]), 3)} for i in np.argsort(probs)[::-1][:3]]}


def run_binseg(path: Path, sidecar: dict) -> tuple[dict, np.ndarray]:
    import onnxruntime as ort
    sess = ort.InferenceSession(str(MODELS / sidecar["onnx_file"]), providers=["CPUExecutionProvider"])
    size = sidecar["input"]["shape"][2]
    x = prep(path, size)
    logits = sess.run([sidecar["output"]["name"]], {sidecar["input"]["name"]: x})[0][0]
    probs = softmax(logits, axis=0)  # [2,H,W]
    wound_prob = probs[1]
    mask = wound_prob >= 0.5
    area_pct = float(mask.mean() * 100.0)
    ys, xs = np.nonzero(mask)
    if len(xs):
        bbox = [round(float(xs.min()) / size, 3), round(float(ys.min()) / size, 3),
                round(float(xs.max()) / size, 3), round(float(ys.max()) / size, 3)]
    else:
        bbox = None
    wound_detected = area_pct >= 1.0
    return {"wound_detected": bool(wound_detected), "wound_area_percent": round(area_pct, 2),
            "bbox_norm_xyxy": bbox, "mean_wound_prob": round(float(wound_prob.mean()), 3)}, mask


def run_tissue_masked(path: Path, sidecar: dict, wound_mask: np.ndarray | None) -> dict:
    import onnxruntime as ort
    sess = ort.InferenceSession(str(MODELS / sidecar["onnx_file"]), providers=["CPUExecutionProvider"])
    size = sidecar["input"]["shape"][2]
    x = prep(path, size)
    in_name = sidecar["input"]["name"]; out_name = sidecar["output"]["name"]
    probs = softmax(sess.run([out_name], {in_name: x})[0], axis=1)
    for axes in ((2,), (3,), (2, 3)):
        out = sess.run([out_name], {in_name: np.flip(x, axis=axes).copy()})[0]
        out = np.flip(out, axis=axes)  # un-flip before averaging
        probs = probs + softmax(out, axis=1)
    probs = probs / 4.0  # [1,C,H,W]
    if wound_mask is not None and wound_mask.any():
        m = Image.fromarray((wound_mask.astype(np.uint8) * 255)).resize((size, size), Image.NEAREST)
        m = np.array(m) > 127
    else:
        m = None
    p = probs[0]
    if m is not None and m.sum() > 0:
        mass = p[:, m].sum(axis=1)
    else:
        mass = p.sum(axis=(1, 2))
    fg = mass[1:]
    fg = fg / max(fg.sum(), 1e-9)
    names = sidecar["classes"]
    pct = {names[i]: round(float(fg[i - 1]) * 100, 1) for i in range(1, len(names))}
    return {"tissue_pct": pct, "restricted_to_wound_mask": bool(m is not None and m.sum() > 0)}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--image", required=True)
    ap.add_argument("--heat-swelling", action="store_true")
    ap.add_argument("--pus-odor-fever", action="store_true")
    ap.add_argument("--spreading-signs", action="store_true")
    ap.add_argument("--progress", default="", choices=["", "improving", "static", "deteriorating", "first_visit"])
    ap.add_argument("--edge-problem", action="store_true")
    ap.add_argument("--periwound-problem", action="store_true")
    args = ap.parse_args()
    img = Path(args.image)

    gate_side = load_sidecar("wound_type_gate_v1")
    seg_side = load_sidecar("wound_binseg_v1")
    tissue_side = load_sidecar("twa_tissue_seg_v1")
    attrs_side = load_sidecar("twa_attrs_v1")

    gate = run_gate(img, gate_side)
    binseg, mask = run_binseg(img, seg_side)
    attrs = run_attrs(img, attrs_side)
    medical = {
        "wound_type_gate": gate,
        "wound_region": binseg,
        "attributes": {k: {"label": v["label"], "confidence": v["confidence"]} for k, v in attrs.items()},
    }
    reasons = []
    questions = []
    wound_detected = binseg["wound_detected"]
    if not wound_detected:
        # binary wound segmentation finds no wound region (<1% of image): normal/no-wound path
        raw_label = "Healed"
        tissue = run_tissue_masked(img, tissue_side, None)
        medical["wound_bed_tissue_pct"] = tissue["tissue_pct"]
        reasons.append(f"binary wound segmentation found only {binseg['wound_area_percent']}% wound area (<1%) — no clear wound seen")
        reasons.append(f"wound-type gate prediction: '{gate['label']}' ({gate['confidence']:.2f}) — may disagree on healthy-skin photos")
        questions.append("Confirm: show 'Recovering' or a separate 'No wound seen / normal skin' message when no wound mask is found?")
        questions.append("Confirm: should wound-type gate be ignored when segmentation finds no wound?")
    elif gate["scope"] == "out_of_scope":
        raw_label = "Not healing"
        reasons.append(f"out-of-scope wound type '{gate['label']}' ({gate['confidence']:.2f}) — guidelines-based rules apply; not clinically validated for this wound type")
        questions.append("Confirm how app should route burns/cuts/surgical/abrasions/bruises.")
        tissue = run_tissue_masked(img, tissue_side, mask)
        medical["wound_bed_tissue_pct"] = tissue["tissue_pct"]
    else:
        tissue = run_tissue_masked(img, tissue_side, mask)
        medical["wound_bed_tissue_pct"] = tissue["tissue_pct"]
        raw_label, reasons, questions = draft_four_label(tissue["tissue_pct"], attrs, vars(args))
        if gate["scope"] == "normal":
            reasons.insert(0, f"note: wound-type gate said Normal but wound mask found {binseg['wound_area_percent']}% area — segmentation wins")

    # Final 2 patient labels (22 Dec): Tier 0/1/2 -> Recovering; Tier 3 -> Not Recovering + hospital remark.
    label = "Not Recovering" if raw_label == "Go to hospital" else "Recovering"
    remark = {"Go to hospital": "Go to hospital now", "Not healing": "Visit clinic / ASHA soon",
              "Healing": "Keep clean, monitor", "Healed": "Routine care"}.get(raw_label, "")
    medical["internal_rule_bucket"] = raw_label
    out = {
        "image": str(img),
        "medical_findings": medical,
        "patient_label_DRAFT": label,
        "remark": remark,
        "reasons": reasons,
        "open_questions_for_doctors": list(dict.fromkeys(questions)),
        "disclaimer": DISCLAIMER,
    }
    print(json.dumps(out, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
