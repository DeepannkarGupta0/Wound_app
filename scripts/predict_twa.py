"""End-to-end TWA inference demo: wound-bed tissue segmentation + attributes -> DRAFT 4-label output.

Uses the exported ONNX models managed by contracts/TWA_HANDOFF.md.
NOT a medical device. Rule thresholds are DRAFT pending doctor sign-off
(contracts/TWA_TO_4_LABELS_DRAFT.md).

Usage:
  .venv\\Scripts\\python.exe scripts\\predict_twa.py --image <photo.jpg> [--heat-swelling] [--pus-odor-fever]
      [--spreading-signs] [--progress improving|static|deteriorating|first_visit]
      [--edge-problem] [--periwound-problem]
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

MEAN = np.array([0.485, 0.456, 0.406], dtype=np.float32)
STD = np.array([0.229, 0.224, 0.225], dtype=np.float32)
MODELS = ROOT / "contracts" / "models"
DISCLAIMER = "Research/decision-support only - not a medical diagnosis. DRAFT rule thresholds need doctor sign-off."


def prep(path: Path, size: int) -> np.ndarray:
    im = Image.open(path).convert("RGB").resize((size, size), Image.BILINEAR)
    arr = np.array(im, dtype=np.float32) / 255.0
    arr = (arr - MEAN) / STD
    return arr.transpose(2, 0, 1)[None].astype(np.float32)


def softmax(x: np.ndarray, axis: int = -1) -> np.ndarray:
    x = x - x.max(axis=axis, keepdims=True)
    e = np.exp(x)
    return e / e.sum(axis=axis, keepdims=True)


def run_tissue(path: Path, sidecar: dict) -> dict:
    import onnxruntime as ort
    sess = ort.InferenceSession(str(MODELS / sidecar["onnx_file"]), providers=["CPUExecutionProvider"])
    size = sidecar["input"]["shape"][2]
    x = prep(path, size)
    in_name = sidecar["input"]["name"]; out_name = sidecar["output"]["name"]
    # flip TTA (un-flip model output before averaging)
    probs = softmax(sess.run([out_name], {in_name: x})[0], axis=1)
    for axes in ((2,), (3,), (2, 3)):
        out = sess.run([out_name], {in_name: np.flip(x, axis=axes).copy()})[0]
        out = np.flip(out, axis=axes)
        probs = probs + softmax(out, axis=1)
    probs = probs / 4.0
    # aggregate probabilities over spatial dims (batch=1)
    class_prob_mass = probs[0].sum(axis=(1, 2))  # [C]
    fg = class_prob_mass[1:]
    fg = fg / max(fg.sum(), 1e-9)
    names = sidecar["classes"]
    pct = {names[i]: round(float(fg[i - 1]) * 100, 1) for i in range(1, len(names))}
    return {"tissue_pct": pct}


def run_attrs(path: Path, sidecar: dict) -> dict:
    import onnxruntime as ort
    sess = ort.InferenceSession(str(MODELS / sidecar["onnx_file"]), providers=["CPUExecutionProvider"])
    x = prep(path, 224)
    out = sess.run([sidecar["output"]["name"]], {sidecar["input"]["name"]: x})[0][0]
    attrs = sidecar["output"]["attribute_order"]
    splits = sidecar["output"]["logit_slice_lengths"]
    vocabs = sidecar["output"]["vocabularies"]
    res = {}
    start = 0
    for a, n in zip(attrs, splits):
        p = softmax(out[start:start + n]); start += n
        idx = int(p.argmax())
        res[a] = {"label": vocabs[a][idx], "confidence": round(float(p[idx]), 3)}
    return res


def draft_four_label(tissue_pct: dict, attrs: dict, symptoms: dict) -> tuple[str, list[str], list[str]]:
    """DRAFT mapping (see contracts/TWA_TO_4_LABELS_DRAFT.md). Returns (label, reasons, questions)."""
    nec = tissue_pct.get("necrotic", 0.0); slough = tissue_pct.get("slough", 0.0)
    epi = tissue_pct.get("epithelial", 0.0); gran = tissue_pct.get("granulation", 0.0)
    ex_amt = attrs["drainage_amount"]["label"]; ex_type = attrs["drainage_type"]["label"]
    infection = attrs["infection"]["label"]; thickness = attrs["wound_thickness"]["label"]
    progress = symptoms.get("progress", "")
    reasons = []; questions = []

    # 1) Go to hospital — red flags (draft thresholds)
    urgent = False
    if symptoms.get("heat_swelling") or symptoms.get("pus_odor_fever"):
        urgent = True; reasons.append("urgent symptom answer (heat/swelling or pus/odour/fever)")
    if ex_type == "purulent":
        urgent = True; reasons.append("exudate type purulent")
    if infection == "infected" and symptoms.get("spreading_signs"):
        urgent = True; reasons.append("infected + spreading/systemic signs")
    if nec >= 10.0:
        urgent = True; reasons.append(f"necrotic tissue {nec}% >= 10% (draft threshold)")
    if thickness == "stage_IV" and infection == "infected":
        urgent = True; reasons.append("deep stage_IV + infected")
    if urgent:
        questions.append("Confirm: should purulent discharge / necrotic >=10% always map to Go to hospital?")
        return "Go to hospital", reasons, questions

    # 2) Healed
    if epi >= 90.0 and slough < 5.0 and nec < 1.0 and ex_amt in ("no_exudate", "scant") and infection != "infected":
        reasons.append(f"epithelialising {epi}% >= 90% (draft), low slough/necrotic, no infection")
        questions.append("Confirm: can a photo alone call 'Healed', or only clinician confirmation?")
        return "Healed", reasons, questions

    # 3) Not healing
    nh = False
    if slough >= 30.0:
        nh = True; reasons.append(f"slough {slough}% >= 30% (draft)")
    if nec > 0.0:
        nh = True; reasons.append(f"necrotic tissue present ({nec}%)")
    if ex_amt in ("moderate", "copious"):
        nh = True; reasons.append(f"exudate level {ex_amt}")
    if infection == "infected":
        nh = True; reasons.append("local infection label (without spreading signs)")
    if progress in ("static", "deteriorating"):
        nh = True; reasons.append(f"progress {progress}")
    if symptoms.get("edge_problem") or symptoms.get("periwound_problem"):
        nh = True; reasons.append("wound edge / periwound problem ticked")
    if nh:
        questions.append("Confirm: is local infection / moderate-copious exudate clinic-soon (Not healing) or hospital?")
        return "Not healing", reasons, questions

    # 4) Healing
    if gran + epi >= 50.0 or epi > 0 or gran > 0:
        reasons.append(f"granulation {gran}% + epithelial {epi}%, low slough/necrotic, no red flags")
        if symptoms.get("progress") in ("", "improving", "first_visit"):
            return "Healing", reasons, questions
    reasons.append("no red flags and low warning signs (draft default)")
    questions.append("Confirm default when findings are borderline (e.g. low tissue signal).")
    return "Healing", reasons, questions


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--image", required=True)
    ap.add_argument("--heat-swelling", action="store_true")
    ap.add_argument("--pus-odor-fever", action="store_true")
    ap.add_argument("--spreading-signs", action="store_true")
    ap.add_argument("--progress", default="", choices=["", "improving", "static", "deteriorating", "first_visit"])
    ap.add_argument("--edge-problem", action="store_true")
    ap.add_argument("--periwound-problem", action="store_true")
    ap.add_argument("--no-tta", action="store_true")
    args = ap.parse_args()
    tissue_side = json.loads((MODELS / "twa_tissue_seg_v1.json").read_text(encoding="utf-8"))
    attrs_side = json.loads((MODELS / "twa_attrs_v1.json").read_text(encoding="utf-8"))
    img = Path(args.image)
    tissue = run_tissue(img, tissue_side)
    attrs = run_attrs(img, attrs_side)
    raw_label, reasons, questions = draft_four_label(tissue["tissue_pct"], attrs, vars(args))
    # Final 2 patient labels (22 Dec): Tier 0/1/2 -> Recovering; Tier 3 -> Not Recovering + hospital remark.
    label = "Not Recovering" if raw_label == "Go to hospital" else "Recovering"
    remark = {"Go to hospital": "Go to hospital now",
              "Not healing": "Visit clinic / ASHA soon",
              "Healing": "Keep clean, monitor", "Healed": "Routine care"}.get(raw_label, "")
    out = {
        "image": str(img),
        "medical_findings": {
            "wound_bed_tissue_pct": tissue["tissue_pct"],
            "attributes": {k: v["label"] for k, v in attrs.items()},
            "attribute_confidences": {k: v["confidence"] for k, v in attrs.items()},
            "internal_rule_bucket": raw_label,
        },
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
