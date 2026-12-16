"""Create a doctor sign-off pack (contact sheet + CSV) for provisional mappings.

Usage:
    .venv\\Scripts\\python.exe scripts/make_doctor_review_pack.py

Outputs under contracts/doctor_review/:
  review.html            printable contact sheet with proposed tier per sample
  review_items.csv       one row per sample/question for the doctor to fill in
  README.md              the questions to ask + instructions
  images/*.jpg           thumbnails
"""
from __future__ import annotations

import csv
import sys
from collections import defaultdict
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from wound import preprocess  # noqa: E402

OUT = ROOT / "contracts" / "doctor_review"
IMGS = OUT / "images"


def thumb(src: Path, dst: Path, size: int = 320) -> None:
    with Image.open(src) as im:
        im = im.convert("RGB")
        im = ImageOps.contain(im, (size, size))
        canvas = Image.new("RGB", (size, size), (245, 245, 245))
        canvas.paste(im, ((size - im.width) // 2, (size - im.height) // 2))
        canvas.save(dst, quality=88)


def main() -> int:
    IMGS.mkdir(parents=True, exist_ok=True)
    manifest = ROOT / "data" / "manifests" / "manifest.csv"
    with manifest.open(newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))

    # 1) representative samples per (source, source_label)
    by_src_label = defaultdict(list)
    for r in sorted(rows, key=lambda r: r["image_id"]):
        by_src_label[(r["source"], r["source_label"])].append(r)

    picks: list[dict] = []
    quotas = {
        ("kaggle_dfu", "normal"): 4, ("kaggle_dfu", "abnormal"): 4,
        ("kaggle_pu_stages", "Stage_I"): 2, ("kaggle_pu_stages", "Stage_II"): 2,
        ("kaggle_pu_stages", "Stage_III"): 2, ("kaggle_pu_stages", "Stage_IV"): 2,
        ("kaggle_pu_stages", "Unstageable"): 2, ("kaggle_pu_stages", "SDTI"): 2,
    }
    qid = 0
    for (src, label), q in quotas.items():
        rs = by_src_label.get((src, label), [])
        if not rs:
            continue
        # spread samples across the sorted list
        idxs = sorted({min(len(rs) - 1, int((i + 0.5) * len(rs) / q)) for i in range(q)})
        for i in idxs:
            r = rs[i]
            qid += 1
            picks.append({
                "review_id": f"R{qid:02d}",
                "question": "provisional tier mapping - is this tier correct for this image?",
                "source": src, "source_label": label, "tier_proposed": r["tier"],
                "image_id": r["image_id"], "rel_path": r["rel_path"],
                "tier_confirmed": r["tier"], "doctor_verdict": "", "comments": "",
            })

    # 2) exact-duplicate images with conflicting labels (Stage III vs Stage IV)
    dedup = ROOT / "data" / "manifests" / "dedup_report.csv"
    if dedup.exists():
        with dedup.open(newline="", encoding="utf-8") as f:
            for d in csv.DictReader(f):
                if d["kept_label"] != d["skipped_label"]:
                    kept = next((r for r in rows if r["image_id"] == d["kept_image_id"]), None)
                    qid += 1
                    picks.append({
                        "review_id": f"R{qid:02d}",
                        "question": f"CONFLICT: same image appears as {d['kept_label']} and {d['skipped_label']} in kaggle_pu_detection - which is correct?",
                        "source": d["skipped_source"], "source_label": f"{d['kept_label']} / {d['skipped_label']}",
                        "tier_proposed": kept["tier"] if kept else "",
                        "image_id": d["skipped_image_id"], "rel_path": d["skipped_rel_path"],
                        "tier_confirmed": "", "doctor_verdict": "", "comments": "",
                    })

    for p in picks:
        src = ROOT / "data" / "raw" / p["source"] / p["rel_path"]
        dst = IMGS / f"{p['review_id']}.jpg"
        thumb(src, dst)
        p["image_file"] = f"images/{dst.name}"

    cols = ["review_id", "question", "source", "source_label", "tier_proposed", "tier_confirmed",
            "doctor_verdict", "comments", "image_id", "rel_path", "image_file"]
    with (OUT / "review_items.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols)
        w.writeheader()
        w.writerows(picks)

    # HTML contact sheet
    tier_names = {"0": "Tier 0 - Healthy", "1": "Tier 1 - Healing", "2": "Tier 2 - Warning (clinic soon)", "3": "Tier 3 - Urgent (hospital now)"}
    cards = []
    for p in picks:
        t = p["tier_proposed"]
        conflict = "CONFLICT" in p["question"]
        cards.append(f"""
    <div class="card{' conflict' if conflict else ''}">
      <div class="rid">{p['review_id']} · {p['source']} / {p['source_label']}</div>
      <img src="{p['image_file']}" alt="{p['review_id']}">
      <div class="tier">Proposed: <b>{tier_names.get(t, t or 'excluded')}</b></div>
      <div class="q">{p['question']}</div>
    </div>""")
    html = f"""<!doctype html><html><head><meta charset="utf-8"><title>Wound App - Doctor Review Sheet</title>
<style>
 body {{ font-family: Segoe UI, Arial, sans-serif; margin: 24px; color: #111; }}
 h1 {{ margin-bottom: 4px; }}
 .note {{ color: #444; margin-bottom: 18px; max-width: 980px; }}
 .grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(240px, 1fr)); gap: 14px; }}
 .card {{ border: 1px solid #bbb; border-radius: 8px; padding: 10px; background: #fff; page-break-inside: avoid; }}
 .card.conflict {{ border: 2px solid #c62828; background: #fff5f5; }}
 .rid {{ font-size: 13px; font-weight: 600; margin-bottom: 6px; }}
 .card img {{ width: 100%; height: 220px; object-fit: contain; background: #f5f5f5; }}
 .tier {{ margin-top: 8px; font-size: 13px; }}
 .q {{ font-size: 12px; color: #444; margin-top: 4px; }}
</style></head><body>
<h1>Wound App — provisional label mapping review</h1>
<div class="note">Please review each image against the proposed triage tier and note any correction in
<code>review_items.csv</code> (columns <code>tier_confirmed</code>, <code>doctor_verdict</code>, <code>comments</code>).
This is triage urgency, not diagnosis. Tiers: T0 healthy / T1 healing uncomplicated / T2 warning (clinic soon) / T3 urgent (hospital now).</div>
<div class="grid">{''.join(cards)}</div></body></html>"""
    (OUT / "review.html").write_text(html, encoding="utf-8")

    readme = """# Doctor review pack — provisional mappings

Open `review.html` in a browser (or print) and fill `review_items.csv`.

## Questions for Dr. Gajanan

1. **Pressure-ulcer stage → triage tier** (currently provisional):
   - Stage I & II → Tier 2 (warning: visit clinic soon)
   - Stage III, Stage IV, Unstageable, SDTI → Tier 3 (urgent: hospital now)
   Is this clinically right for a home-based triage app? Any changes?
2. **Kaggle DFU `abnormal`** (ulcer patch with no infection/ischaemia label) → proposed **Tier 1**. Right default?
3. **DFUC 2021 `Ischaemia`** → proposed **Tier 3** always. Or can mild ischaemia be Tier 2?
4. **Conflicting exact duplicates** (flagged red in the HTML, `review_items.csv` shows CONFLICT):
   same image appears as both Stage III and Stage IV in kaggle_pu_detection — which is correct?
5. **Tier 2 data source**: DFUC has no clean slow-healing bucket. Other than pressure-ulcer
   Stage I/II, what visual criteria / source should define Tier 2 for DFU?
6. **Clinical flags**: is infection/ischaemia/necrosis/slough a useful separate tag list, or should any of them force a tier directly?
7. **Out-of-scope wounds** (burns, cuts, surgical): confirm app should refuse them and route to clinic.
"""
    (OUT / "README.md").write_text(readme, encoding="utf-8")
    print(f"wrote {len(picks)} review items -> {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
