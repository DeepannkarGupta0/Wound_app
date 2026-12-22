"""Extract SurgWound VQA JSONs (base64 embedded images) into normal image files + label CSV.

Input : data/raw/surgwound/{train,val,test}_question.json
Output: data/raw/surgwound/extracted/{train,val,test}/<image_name>
        data/raw/surgwound/extracted/surgwound_labels.csv
"""
from __future__ import annotations

import base64
import csv
import json
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "data" / "raw" / "surgwound"
OUT = BASE / "extracted"

FIELD_MAP = {
    "wound_location": "wound_location", "healing_status": "healing_status", "closure_method": "closure_method",
    "exudate_type": "exudate_type", "erythema": "erythema", "edema": "edema",
    "infection_risk_assessment": "infection_risk", "urgency_level": "urgency_level",
}


def norm_field(f: str) -> str:
    return FIELD_MAP.get(f.strip().lower().replace(" ", "_"), f.strip().lower().replace(" ", "_"))


def main() -> int:
    rows = []
    missing_csv = 0
    for split in ("train", "val", "test"):
        j = json.loads((BASE / f"{split}_question.json").read_text(encoding="utf-8"))
        by_img: dict[str, dict] = defaultdict(dict)
        img_b64: dict[str, str] = {}
        for rec in j:
            name = rec["image_name"]
            if name not in img_b64:
                img_b64[name] = rec["image"]
            by_img[name][norm_field(rec["field"])] = rec["answer"]
        out_dir = OUT / split
        out_dir.mkdir(parents=True, exist_ok=True)
        fields = ["wound_location", "healing_status", "closure_method", "exudate_type", "erythema",
                  "edema", "infection_risk", "urgency_level"]
        for name, labels in sorted(by_img.items()):
            p = out_dir / name
            if not p.exists():
                try:
                    p.write_bytes(base64.b64decode(img_b64[name]))
                except Exception:
                    missing_csv += 1
                    continue
            row = {"split": split, "image_name": name, "rel_path": f"{split}/{name}"}
            row.update({f: labels.get(f, "") for f in fields})
            rows.append(row)
        print(f"{split}: images={len(by_img)} rows={len(rows)}")
    cols = ["split", "image_name", "rel_path", "wound_location", "healing_status", "closure_method",
            "exudate_type", "erythema", "edema", "infection_risk", "urgency_level"]
    with (OUT / "surgwound_labels.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols); w.writeheader(); w.writerows(rows)
    print("total rows:", len(rows), "decode failures:", missing_csv)
    for f in ("healing_status", "urgency_level", "infection_risk", "exudate_type", "erythema", "edema"):
        print(" ", f, dict(Counter(r[f] or "(missing)" for r in rows)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
