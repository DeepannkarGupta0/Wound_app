"""End-to-end on-device-style inference demo (Stage 1 crop -> preprocessing -> Stage 2 -> rule engine).

Uses the smoke-test ONNX classifier + optional YOLO detector ONNX. Without a trained
detector, falls back to a centered square crop. This is a reference for the app team to
verify their on-device pipeline matches ours; NOT a diagnostic tool.

Usage:
  .venv\\Scripts\\python.exe scripts/infer_pipeline.py --image data/raw/kaggle_dfu/DFU/Original Images/23.jpg
  .venv\\Scripts\\python.exe scripts/infer_pipeline.py --image <img> --detector contracts/models/detector_yolo11n_coco_placeholder.onnx
  .venv\\Scripts\\python.exe scripts/infer_pipeline.py --image <img> --heat-swelling --pus-odor-fever
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from wound import preprocess  # noqa: E402

TIERS = {
    0: ("Healthy / healed skin", "Routine care; re-check if it changes"),
    1: ("Healing / uncomplicated", "Keep clean, monitor, follow up if not improving"),
    2: ("Warning / slow-healing", "Visit a clinic / ASHA / nurse soon"),
    3: ("Urgent", "Go to hospital now"),
}
DISCLAIMER = "This is not a medical diagnosis. Decision-support triage only."


def yolo_detect(detector_path: str, rgb: np.ndarray, conf_thres: float = 0.25, iou: float = 0.45,
                imgsz: int = 416) -> tuple[list[dict], int]:
    """Very small YOLOv8/11 ONNX postprocessor. Returns (boxes in original pixel coords, img_size)."""
    import onnxruntime as ort
    h, w = rgb.shape[:2]
    r = min(imgsz / h, imgsz / w)
    nh, nw = int(round(h * r)), int(round(w * r))
    resized = cv2.resize(rgb, (nw, nh), interpolation=cv2.INTER_LINEAR)
    canvas = np.full((imgsz, imgsz, 3), 114, dtype=np.uint8)
    top, left = (imgsz - nh) // 2, (imgsz - nw) // 2
    canvas[top:top + nh, left:left + nw] = resized
    x = canvas.astype(np.float32).transpose(2, 0, 1)[None] / 255.0
    sess = ort.InferenceSession(detector_path, providers=["CPUExecutionProvider"])
    in_name = sess.get_inputs()[0].name
    out = sess.run(None, {in_name: x})[0][0]          # (4+nc, anchors)
    pred = out.T                                      # (anchors, 4+nc)
    scores = pred[:, 4:].max(axis=1)
    cls = pred[:, 4:].argmax(axis=1)
    keep = scores >= conf_thres
    pred, scores, cls = pred[keep], scores[keep], cls[keep]
    boxes_xywh = pred[:, :4]
    # xywh(cx,cy,w,h) letterbox -> original pixels
    boxes_xyxy = np.empty_like(boxes_xywh)
    boxes_xyxy[:, 0] = (boxes_xywh[:, 0] - boxes_xywh[:, 2] / 2 - left) / r
    boxes_xyxy[:, 1] = (boxes_xywh[:, 1] - boxes_xywh[:, 3] / 2 - top) / r
    boxes_xyxy[:, 2] = (boxes_xywh[:, 0] + boxes_xywh[:, 2] / 2 - left) / r
    boxes_xyxy[:, 3] = (boxes_xywh[:, 1] + boxes_xywh[:, 3] / 2 - top) / r
    boxes_xyxy[:, [0, 2]] = boxes_xyxy[:, [0, 2]].clip(0, w)
    boxes_xyxy[:, [1, 3]] = boxes_xyxy[:, [1, 3]].clip(0, h)
    idx = cv2.dnn.NMSBoxes([list(map(float, b)) for b in boxes_xyxy], scores.tolist(), conf_thres, iou)
    dets = []
    if len(idx):
        for i in np.array(idx).reshape(-1):
            x0, y0, x1, y1 = boxes_xyxy[i]
            dets.append({"bbox": [float(x0), float(y0), float(x1), float(y1)], "conf": float(scores[i]), "cls": int(cls[i])})
    dets.sort(key=lambda d: -d["conf"])
    return dets, imgsz


def pad_square_crop(rgb: np.ndarray, box: tuple[float, float, float, float], padding: float = 0.15) -> np.ndarray:
    """Expand box by `padding` fraction, make square around center, clip, crop."""
    h, w = rgb.shape[:2]
    x0, y0, x1, y1 = box
    bw, bh = x1 - x0, y1 - y0
    x0 -= bw * padding
    x1 += bw * padding
    y0 -= bh * padding
    y1 += bh * padding
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    side = max(x1 - x0, y1 - y0)
    half = side / 2
    x0, x1 = max(0.0, cx - half), min(float(w), cx + half)
    y0, y1 = max(0.0, cy - half), min(float(h), cy + half)
    x0, y0, x1, y1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
    if x1 <= x0 or y1 <= y0:
        return rgb
    return rgb[y0:y1, x0:x1]


class Classifier:
    def __init__(self, onnx_path: str):
        import onnxruntime as ort
        p = Path(onnx_path)
        self.sess = ort.InferenceSession(str(p), providers=["CPUExecutionProvider"])
        self.in_name = self.sess.get_inputs()[0].name
        self.out_name = self.sess.get_outputs()[0].name
        sidecar = p.with_suffix(".json")
        contract = json.loads(sidecar.read_text(encoding="utf-8")) if sidecar.exists() else {}
        self.mean = np.array(contract.get("input", {}).get("normalization_mean", [0.485, 0.456, 0.406]), dtype=np.float32)
        self.std = np.array(contract.get("input", {}).get("normalization_std", [0.229, 0.224, 0.225]), dtype=np.float32)

    def predict(self, pre_rgb: np.ndarray) -> list[float]:
        arr = pre_rgb.astype(np.float32) / 255.0
        arr = (arr - self.mean) / self.std
        x = arr.transpose(2, 0, 1)[None].astype(np.float32)
        logits = self.sess.run([self.out_name], {self.in_name: x})[0][0]
        e = np.exp(logits - logits.max())
        return (e / e.sum()).tolist()


def apply_rules(image_tier: int, heat_swelling: bool, pus_odor_fever: bool, diabetes_numbness: bool) -> tuple[int, list[str]]:
    """Hard safety rule from PROJECT.md: any urgent symptom answer forces Tier 3 regardless of image.
    NOTE: diabetes/numbness as an automatic Tier 3 is an open clinical question (flagged in PHASE0/label_map);
    here we treat heat/swelling or pus/odor/fever as Tier-3-forcing, and diabetes/numbness as a floor of Tier 2.
    Doctor must confirm this rule table."""
    reasons = []
    tier = image_tier
    if heat_swelling or pus_odor_fever:
        tier = max(tier, 3)
        reasons.append("urgent symptom answer -> forced Tier 3 (independent of image)")
    if diabetes_numbness and tier < 2:
        tier = 2
        reasons.append("diabetes/numbness -> floor Tier 2 (pending doctor confirmation)")
    return tier, reasons


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--image", required=True, help="full input image (camera photo)")
    ap.add_argument("--classifier", default=str(ROOT / "contracts" / "models" / "classifier_mobilenet_v3_small_smoketest.onnx"))
    ap.add_argument("--detector", default="", help="optional YOLO ONNX; omit for centered-square fallback crop")
    ap.add_argument("--center-crop", action="store_true", help="force centered square crop (ignore detector)")
    ap.add_argument("--heat-swelling", action="store_true")
    ap.add_argument("--pus-odor-fever", action="store_true")
    ap.add_argument("--diabetes-numbness", action="store_true")
    ap.add_argument("--save-preprocessed", default="", help="optional path to save the 224x224 crop fed to the classifier")
    args = ap.parse_args()

    rgb = preprocess.load_rgb(args.image)
    h, w = rgb.shape[:2]
    det_info = None
    if args.detector and not args.center_crop:
        dets, _ = yolo_detect(args.detector, rgb)
        if dets and dets[0]["conf"] >= 0.35:
            box = tuple(dets[0]["bbox"])
            det_info = {"used": True, "conf": dets[0]["conf"], "bbox": list(box), "note": "placeholder COCO detector - box is not a wound"}
        else:
            side = min(h, w)
            box = ((w - side) / 2, (h - side) / 2, (w + side) / 2, (h + side) / 2)
            det_info = {"used": False, "reason": "no detection >= 0.35 conf -> center crop fallback"}
    else:
        side = min(h, w)
        box = ((w - side) / 2, (h - side) / 2, (w + side) / 2, (h + side) / 2)
        det_info = {"used": False, "reason": "no detector provided -> center crop fallback"}

    crop = pad_square_crop(rgb, box, padding=0.15)
    pre = preprocess.preprocess_rgb(crop)
    if args.save_preprocessed:
        from PIL import Image
        Image.fromarray(pre).save(args.save_preprocessed)
    probs = Classifier(args.classifier).predict(pre)
    image_tier = int(np.argmax(probs))
    final_tier, reasons = apply_rules(image_tier, args.heat_swelling, args.pus_odor_fever, args.diabetes_numbness)
    name, action = TIERS[final_tier]
    result = {
        "image": args.image,
        "image_size": [w, h],
        "detector": det_info,
        "crop_size": [int(crop.shape[1]), int(crop.shape[0])],
        "preprocess_version": preprocess.VERSION,
        "classifier_probs": {TIERS[i][0]: round(p, 4) for i, p in enumerate(probs)},
        "image_tier": image_tier,
        "final_tier": final_tier,
        "tier_name": name,
        "action": action,
        "rule_reasons": reasons,
        "disclaimer": DISCLAIMER,
        "warning": "SMOKE-TEST MODEL ONLY - not clinically validated",
    }
    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
