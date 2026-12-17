"""Build data/manifests/manifest.csv from downloaded raw datasets + data/label_map.yaml.

Usage:
    py scripts/build_manifest.py

Re-runnable: rewrites manifest.csv from scratch for every source whose raw folder
exists. Adding a new dataset later = write one adapter function + add its block in
label_map.yaml; nothing else in the pipeline changes.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import re
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

import numpy as np
import yaml
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data"
RAW = DATA / "raw"
MANIFEST = DATA / "manifests" / "manifest.csv"
LABEL_MAP = DATA / "label_map.yaml"

IMAGE_EXT = {".jpg", ".jpeg", ".png", ".bmp", ".webp", ".gif"}
COLUMNS = [
    "image_id", "source", "source_split", "rel_path", "sha256", "width", "height",
    "task", "wound_type", "source_label", "tier", "clinical_flags", "patient_group",
    "bbox_xmin", "bbox_ymin", "bbox_xmax", "bbox_ymax", "mask_path", "split",
    "skin_tone", "lighting", "license", "notes",
]


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def image_size(path: Path) -> tuple[int, int]:
    with Image.open(path) as im:
        return im.size


def slug(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")


def make_row(source_cfg: dict, source: str, image_id: str, rel_path: str, fs_path: Path,
             source_split: str, task: str, label: str, entry: dict, patient_group: str,
             notes: str = "", bbox: tuple[int, int, int, int] | None = None) -> dict:
    w, h = image_size(fs_path)
    row = {c: "" for c in COLUMNS}
    row.update({
        "image_id": image_id,
        "source": source,
        "source_split": source_split,
        "rel_path": rel_path,
        "sha256": sha256(fs_path),
        "width": str(w),
        "height": str(h),
        "task": task,
        "wound_type": entry.get("wound_type", source_cfg["wound_type"]),
        "source_label": label,
        "tier": "" if entry.get("tier") is None else str(entry["tier"]),
        "clinical_flags": entry.get("clinical_flags", ""),
        "patient_group": patient_group,
        "license": source_cfg.get("license", ""),
        "notes": notes,
    })
    if bbox is not None:
        row["bbox_xmin"], row["bbox_ymin"], row["bbox_xmax"], row["bbox_ymax"] = map(str, bbox)
    return row


# --------------------------------------------------------------------------- adapters

def adapt_kaggle_dfu(cfg: dict, rows: list[dict]) -> None:
    """Patches/Normal(Healthy skin) -> normal; Patches/Abnormal(Ulcer) -> abnormal.
    Other folders (Original Images, TestSet, Transfer-Learning images) are unlabeled and
    are intentionally NOT entered into the manifest."""
    base = RAW / "kaggle_dfu" / "DFU" / "Patches"
    mapping = cfg["labels"]
    folders = [
        ("Normal(Healthy skin)", "normal"),
        ("Abnormal(Ulcer)", "abnormal"),
    ]
    for folder, label in folders:
        entry = mapping[label]
        if entry.get("tier") is None and label not in mapping:
            continue
        files = sorted(p for p in (base / folder).iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXT)
        for i, p in enumerate(files, start=1):
            image_id = f"kaggle_dfu_{label}_{i:04d}"
            rel = p.relative_to(RAW / "kaggle_dfu").as_posix()
            rows.append(make_row(cfg, "kaggle_dfu", image_id, rel, p, "all", cfg["task"], label, entry,
                                 f"kaggle_dfu:image:{image_id}"))


def adapt_kaggle_pu_stages(cfg: dict, rows: list[dict]) -> None:
    base = RAW / "kaggle_pu_stages" / "Dataset"
    mapping = cfg["labels"]
    for folder in sorted(p for p in base.iterdir() if p.is_dir()):
        label = folder.name
        if label not in mapping:
            continue
        entry = mapping[label]
        if entry.get("tier") is None:
            continue  # excluded label (Invalid)
        files = sorted(p for p in folder.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXT)
        for i, p in enumerate(files, start=1):
            image_id = f"kaggle_pu_stages_{slug(label)}_{i:04d}"
            rel = p.relative_to(RAW / "kaggle_pu_stages").as_posix()
            notes = "provisional tier (draft label_map); RGBA source -> convert RGB on load" if p.suffix.lower() == ".png" else "provisional tier (draft label_map)"
            rows.append(make_row(cfg, "kaggle_pu_stages", image_id, rel, p, "all", cfg["task"], label, entry,
                                 f"kaggle_pu_stages:image:{image_id}", notes))


def _pu_detection_group(p: Path) -> tuple[str, str]:
    """Return (patient_group, note) for derived/augmented copies; fall back to image-level."""
    stem = p.stem
    m = re.match(r"^aug_\d+_(\d+)$", stem, re.I)
    if m:
        return f"kaggle_pu_detection:orig:{m.group(1)}", "augmented copy (grouped by source id)"
    m = re.match(r"^(.*?)_?(?:jpg|jpeg|png)\.rf\.[0-9a-f]+$", stem, re.I)
    if m:
        return f"kaggle_pu_detection:rf:{slug(m.group(1))}", "Roboflow-derived copy (grouped by base name)"
    m = re.match(r"^(.*?) \(\d+\)$", stem)
    if m:
        return f"kaggle_pu_detection:copy:{slug(m.group(1))}", "filename copy variant (grouped by base name)"
    return "", ""


def adapt_kaggle_pu_detection(cfg: dict, rows: list[dict]) -> None:
    base = RAW / "kaggle_pu_detection" / "pressure_ulcers_expanded"
    mapping = cfg["labels"]
    for folder in sorted(p for p in base.iterdir() if p.is_dir()):
        label = folder.name
        if label not in mapping:
            continue
        entry = mapping[label]
        if entry.get("tier") is None:
            continue  # excluded label (Invalid)
        files = sorted(p for p in folder.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXT)
        for i, p in enumerate(files, start=1):
            image_id = f"kaggle_pu_detection_{slug(label)}_{i:04d}"
            rel = p.relative_to(RAW / "kaggle_pu_detection").as_posix()
            grp, note = _pu_detection_group(p)
            patient_group = grp or f"kaggle_pu_detection:image:{image_id}"
            notes = "; ".join(x for x in ["provisional tier (draft label_map)", note] if x)
            rows.append(make_row(cfg, "kaggle_pu_detection", image_id, rel, p, "all", cfg["task"], label, entry,
                                 patient_group, notes))


# --------------------------------------------------------------------------- DFUC adapters
# Layouts are discovered from the delivered archives (formats vary slightly between
# releases / how the zip was unpacked). Adapters parse what they find and print a clear
# diagnostic if annotations are not recognized. Tested on synthetic fixtures in
# scripts/test_dfuc_adapters.py (run after any change).

def _norm_col(c: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", str(c).strip().lower()).strip("_")


def _infer_split(*parts: str) -> str:
    text = " ".join(p for p in parts if p).lower()
    for name, pats in (("test", (r"(?:^|[/\\_])test(?:[/\\_]|$)",)),
                       ("val", (r"(?:^|[/\\_])(?:val|valid|validation)(?:[/\\_]|$)",)),
                       ("train", (r"(?:^|[/\\_])train(?:[/\\_]|$)",)),
                       ("unlabeled", (r"\bunlabel(?:l)?ed\b",))):
        if any(re.search(p, text) for p in pats):
            return name
    return "all"


def _index_images(base: Path) -> dict[str, Path]:
    """stem.lower() -> image path (first in sorted order; warns on stem collisions)."""
    idx: dict[str, Path] = {}
    collisions = 0
    for p in sorted(base.rglob("*")):
        if p.is_file() and p.suffix.lower() in IMAGE_EXT:
            key = p.stem.lower()
            if key in idx:
                collisions += 1
                if idx[key] != p:
                    # keep list-less simple index; prefer path containing 'images'
                    pass
            else:
                idx[key] = p
    if collisions:
        print(f"  NOTE: {collisions} duplicate image stems under {base} (matched by stem)")
    return idx


def _read_table(path: Path, encoding: str = "utf-8-sig") -> list[dict]:
    delim = "\t" if path.suffix.lower() == ".tsv" else ","
    for enc in (encoding, "latin-1"):
        try:
            with path.open(newline="", encoding=enc) as f:
                sample = f.read(4096)
                if not sample.strip():
                    return []
                f.seek(0)
                # sniff delimiter
                try:
                    dialect = csv.Sniffer().sniff(sample, delimiters=",\t;")
                    d = dialect.delimiter
                except csv.Error:
                    d = delim
                return list(csv.DictReader(f, delimiter=d))
        except UnicodeDecodeError:
            continue
    return []


def adapt_dfuc2021(cfg: dict, rows: list[dict]) -> None:
    """DFUC 2021 classifier patches.
    Expected raw layout: data/raw/dfuc2021/ with images anywhere below and one or more
    CSV/TSV metadata files containing:
      - image filename column (image / filename / file / image_name / ...)
      - label columns (binary one-hot: none & control & infection & ischaemia/ischemia & both)
        OR a single label column (label / class) with Control/Infection/Ischaemia/Both
      - patient/case id column (patient_id / patient / case_id / case / subject_id ...)
      - optional split column (split / set) or split encoded in path/filename
    Rows with all-zero label columns are unlabeled -> skipped (counted in log).
    """
    base = RAW / "dfuc2021"
    if not base.exists():
        return
    mapping = cfg["labels"]
    canon = {"none": "Control", "control": "Control", "no": "Control",
             "infection": "Infection", "ischaemia": "Ischaemia", "ischemia": "Ischaemia",
             "both": "Both", "infection_and_ischaemia": "Both", "infection_and_ischemia": "Both"}
    map_lookup = {k.lower(): (k, v) for k, v in mapping.items()}
    images = _index_images(base)
    tables = sorted([p for p in base.rglob("*") if p.is_file() and p.suffix.lower() in (".csv", ".tsv", ".txt")])
    print(f"  dfuc2021: {len(images)} images indexed, {len(tables)} table file(s): {[str(t.relative_to(base)) for t in tables[:5]]}")
    parsed_any = False
    skipped_unlabeled = skipped_unknown = missing_img = no_patient = 0
    counter = 0
    seen_files: set[str] = set()
    img_col_candidates = ("image", "filename", "file_name", "file", "image_name", "img", "image_id", "name", "id")
    pat_cols = ("patient_id", "patient", "case_id", "case", "caseid", "subject_id", "subject", "patientid")
    split_cols = ("split", "set", "subset", "group")
    label_cols = ("none", "control", "infection", "ischaemia", "ischemia", "both")
    long_cols = ("label", "class", "pathology", "category", "diagnosis")

    for tab in tables:
        table_rows = _read_table(tab)
        if not table_rows:
            continue
        cols = [_norm_col(c) for c in table_rows[0].keys()]
        colmap = {_norm_col(c): c for c in table_rows[0].keys()}
        img_col = next((colmap[c] for c in cols if c in img_col_candidates), None)
        present_label_cols = [c for c in label_cols if c in cols]
        long_col = next((colmap[c] for c in long_cols if c in cols), None)
        if not img_col or (not present_label_cols and not long_col):
            continue
        parsed_any = True
        pat_col = next((colmap[c] for c in pat_cols if c in cols), None)
        split_col = next((colmap[c] for c in split_cols if c in cols), None)
        for rec in table_rows:
            fname = str(rec.get(img_col, "")).strip().replace("\\", "/")
            if not fname or fname.lower() == "nan":
                continue
            p = images.get(Path(fname).stem.lower())
            if p is None:
                p = next((ip for s, ip in images.items() if ip.name.lower() == Path(fname).name.lower()), None)
            if p is None:
                missing_img += 1
                continue
            key = str(p.resolve()).lower()
            if key in seen_files:
                continue
            label = None
            if present_label_cols:
                active = []
                for c in present_label_cols:
                    try:
                        v = float(str(rec.get(colmap[c], "0")).strip() or 0)
                    except ValueError:
                        v = 0.0
                    if v > 0:
                        active.append(c)
                if not active:
                    skipped_unlabeled += 1
                    continue
                if "both" in active or ("infection" in active and ("ischaemia" in active or "ischemia" in active)):
                    label = "Both"
                elif "infection" in active:
                    label = "Infection"
                elif "ischaemia" in active or "ischemia" in active:
                    label = "Ischaemia"
                elif "none" in active or "control" in active:
                    label = "Control"
            elif long_col:
                raw_label = str(rec.get(long_col, "")).strip()
                low = _norm_col(raw_label)
                if low in ("", "nan", "unlabeled", "unlabelled", "unknown"):
                    skipped_unlabeled += 1
                    continue
                label = None
                for k, v in canon.items():
                    if low == _norm_col(k):
                        label = v
                        break
                if label is None:
                    # try substring match e.g. "dfu with infection"
                    for k, v in canon.items():
                        if _norm_col(k) in low:
                            label = v
                            break
            if label is None:
                skipped_unknown += 1
                continue
            mapped = map_lookup.get(label.lower())
            if mapped is None or mapped[1].get("tier") is None:
                skipped_unlabeled += 1
                continue
            key_label, entry = mapped
            # split
            split = "all"
            if split_col:
                sv = _norm_col(str(rec.get(split_col, "") or ""))
                if sv:
                    split = "val" if sv in ("val", "valid", "validation", "dev") else \
                            "test" if sv == "test" else "train" if sv == "train" else \
                            "unlabeled" if sv.startswith("unlabel") else "all"
            if split == "all":
                split = _infer_split(str(p.relative_to(base)), fname, tab.stem)
            case = str(rec.get(pat_col, "")).strip() if pat_col else ""
            if case.lower() in ("nan", "none", ""):
                case = ""
            counter += 1
            image_id = f"dfuc2021_{slug(split)}_{slug(label)}_{counter:05d}"
            if case:
                patient_group = f"dfuc2021:case:{case}"
            else:
                patient_group = f"dfuc2021:image:{image_id}"
                no_patient += 1
            notes = "provisional tier (draft label_map)"
            if not case:
                notes += "; no patient/case id found -> image-level group"
            seen_files.add(key)
            rows.append(make_row(cfg, "dfuc2021", image_id, p.relative_to(base).as_posix(), p,
                                 split, cfg["task"], key_label, entry, patient_group, notes))
    if not parsed_any:
        print("  WARNING dfuc2021: could not recognize a metadata table. Files present: "
              f"{[str(p.relative_to(base)) for p in base.rglob('*') if p.is_file()][:15]}")
        return
    print(f"  dfuc2021: kept {counter} labelled rows; skipped unlabeled={skipped_unlabeled}, unknown_label={skipped_unknown}, "
          f"missing_image={missing_img}, no_patient_id={no_patient}")


def _num(v) -> float | None:
    try:
        s = str(v).strip().replace(",", "")
        if s == "" or s.lower() == "nan":
            return None
        return float(s)
    except (TypeError, ValueError):
        return None


def _parse_boxes_csv(tab: Path) -> dict[str, list[tuple[float, float, float, float]]]:
    out: dict[str, list[tuple[float, float, float, float]]] = {}
    table_rows = _read_table(tab)
    if not table_rows:
        return out
    cols = [_norm_col(c) for c in table_rows[0].keys()]
    colmap = {_norm_col(c): c for c in table_rows[0].keys()}
    img_col = next((colmap[c] for c in cols if c in ("image", "filename", "file_name", "file", "image_name", "img", "name", "image_id", "case")), None)
    if not img_col:
        return out
    xyxy = None
    for cand in (("xmin", "ymin", "xmax", "ymax"), ("x_min", "y_min", "x_max", "y_max"),
                 ("xmin", "ymin", "xmax", "ymax_px"), ("x1", "y1", "x2", "y2"), ("left", "top", "right", "bottom")):
        if all(c in cols for c in cand):
            xyxy = cand  # type: ignore
            break
    xywh = None
    if xyxy is None:
        for cand in (("x", "y", "w", "h"), ("x", "y", "width", "height"), ("xmin", "ymin", "width", "height")):
            if all(c in cols for c in cand):
                xywh = cand  # type: ignore
                break
    if xyxy is None and xywh is None:
        return out
    for rec in table_rows:
        fname = str(rec.get(img_col, "")).strip().replace("\\", "/")
        if not fname or fname.lower() == "nan":
            continue
        stem = Path(fname).stem.lower()
        if xyxy:
            vals = [_num(rec.get(colmap[c])) for c in xyxy]
            if any(v is None for v in vals):
                continue
            x0, y0, x1, y1 = vals  # type: ignore
        else:
            vals = [_num(rec.get(colmap[c])) for c in xywh]  # type: ignore
            if any(v is None for v in vals):
                continue
            x, y, w, h = vals  # type: ignore
            x0, y0, x1, y1 = x, y, x + w, y + h
        if x1 > 0 and y1 > 0 and x0 >= 0 and y0 >= 0:
            out.setdefault(stem, []).append((float(x0), float(y0), float(x1), float(y1)))
    return out


def _parse_boxes_json(j: Path) -> dict[str, list[tuple[float, float, float, float]]]:
    out: dict[str, list[tuple[float, float, float, float]]] = {}
    try:
        data = json.loads(j.read_text(encoding="utf-8"))
    except Exception:
        return out
    if isinstance(data, dict) and "images" in data and "annotations" in data:
        id2name = {}
        for im in data["images"]:
            fid = im.get("id")
            name = im.get("file_name") or im.get("filename") or im.get("image")
            if fid is not None and name:
                id2name[fid] = Path(str(name).replace("\\", "/")).stem.lower()
        for an in data["annotations"]:
            stem = id2name.get(an.get("image_id"))
            bb = an.get("bbox")
            if not stem or not bb or len(bb) != 4:
                continue
            x, y, w, h = [float(v) for v in bb]
            if w > 0 and h > 0:
                out.setdefault(stem, []).append((x, y, x + w, y + h))
    return out


def _parse_boxes_voc(base: Path) -> dict[str, list[tuple[float, float, float, float]]]:
    out: dict[str, list[tuple[float, float, float, float]]] = {}
    for x in sorted(base.rglob("*.xml")):
        try:
            root = ET.parse(x).getroot()
        except Exception:
            continue
        fn = root.findtext("filename") or (root.find("annotation/filename").text if root.find("annotation/filename") is not None else None)
        if not fn:
            fn = x.stem + ".jpg"
        stem = Path(str(fn).replace("\\", "/")).stem.lower()
        boxes = []
        for obj in root.iter("object"):
            bb = obj.find("bndbox")
            if bb is None:
                continue
            vals = [_num(bb.findtext(tag)) for tag in ("xmin", "ymin", "xmax", "ymax")]
            if any(v is None for v in vals):
                continue
            boxes.append(tuple(vals))  # type: ignore
        if boxes:
            out.setdefault(stem, []).extend(boxes)  # type: ignore
    return out


def adapt_dfuc2020(cfg: dict, rows: list[dict]) -> None:
    """DFUC 2020 detection photos + bounding boxes.
    Expected raw layout: data/raw/dfuc2020/ with images anywhere below and annotations as
    CSV/TSV (image + xmin,ymin,xmax,ymax or x,y,w,h), COCO-style JSON, or Pascal VOC XML.
    Files can be split in train/val/test folders or via a split column.
    Manifest stores one row per image with the first bbox (primary); the YOLO exporter
    (scripts/export_yolo_dataset.py) uses the manifest bbox; full multi-box support noted.
    """
    base = RAW / "dfuc2020"
    if not base.exists():
        return
    images = _index_images(base)
    boxes: dict[str, list[tuple[float, float, float, float]]] = {}
    ann_files = [p for p in base.rglob("*") if p.is_file() and p.suffix.lower() in (".csv", ".tsv", ".txt", ".json", ".xml")]
    for a in ann_files:
        su = a.suffix.lower()
        if su in (".csv", ".tsv", ".txt"):
            got = _parse_boxes_csv(a)
        elif su == ".json":
            got = _parse_boxes_json(a)
        else:
            got = {}  # XML handled once over the tree below
        for stem, bl in got.items():
            boxes.setdefault(stem, []).extend(bl)
    # VOC xml handled once over tree
    voc = _parse_boxes_voc(base)
    for stem, bl in voc.items():
        boxes.setdefault(stem, []).extend(bl)
    print(f"  dfuc2020: {len(images)} images indexed, {len(boxes)} image stems with boxes; annotation files: "
          f"{[str(a.relative_to(base)) for a in ann_files[:6]]}")
    if not boxes:
        print("  WARNING dfuc2020: no boxes parsed. Inspect annotation files above and extend adapt_dfuc2020 if format differs.")
    counter = 0
    with_boxes = without_boxes = skipped_bad = 0
    for stem, p in sorted(images.items()):
        rel = p.relative_to(base).as_posix()
        split = _infer_split(rel)
        counter += 1
        image_id = f"dfuc2020_{slug(split)}_{counter:05d}"
        bl = boxes.get(stem, [])
        patient_group = f"dfuc2020:image:{image_id}"
        if bl:
            try:
                w, h = image_size(p)
            except Exception:
                skipped_bad += 1
                continue
            # clip + keep valid boxes
            valid = []
            for (x0, y0, x1, y1) in bl:
                x0, x1 = sorted((max(0.0, x0), min(float(w), x1)))
                y0, y1 = sorted((max(0.0, y0), min(float(h), y1)))
                if x1 - x0 >= 1 and y1 - y0 >= 1:
                    valid.append((int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))))
            if not valid:
                skipped_bad += 1
                continue
            primary = valid[0]
            note = "bbox primary box stored in manifest" + (f"; {len(valid)} boxes in source" if len(valid) > 1 else "")
            entry = {"tier": None, "wound_type": "dfu"}
            rows.append(make_row(cfg, "dfuc2020", image_id, rel, p, split, "detect", "DFU", entry,
                                 patient_group, note, bbox=primary))
            with_boxes += 1
        else:
            # images without a box: negatives (healthy/other conditions in test) or missing annotation
            entry = {"tier": None, "wound_type": "unknown"}
            note = "no bbox found in annotations (negative / healthy / other condition, or unannotated)"
            rows.append(make_row(cfg, "dfuc2020", image_id, rel, p, split, "detect", "no_dfu", entry,
                                 patient_group, note))
            without_boxes += 1
    print(f"  dfuc2020: kept {with_boxes} with boxes, {without_boxes} without boxes, skipped_bad={skipped_bad}")


TISSUE_ID_TO_FLAG = {
    1: "epithelial_tissue", 2: "slough", 3: "granulation_tissue", 4: "necrotic_tissue",
    5: "other_tissue", 6: "maceration", 7: "tendon", 8: "bone",
}


def adapt_woundai_refined(cfg: dict, rows: list[dict]) -> None:
    """WoundAI_Refined_Dataset: LUTSeg tissue masks (141, patient-level train/val) + YOLO
    boxes derived from binary wound masks; plus 13 WoundTissue supplemental mask pairs.

    - task = detect+segment (LUTSeg) / segment (WoundTissue)
    - tier kept blank: this source has NO triage/urgency labels
    - clinical_flags derived from classes actually present in the mask
    - mask_path stored relative to data/raw/woundai_refined
    - LUTSeg split preserved from source; WoundTissue stays supplemental_unassigned
    """
    base = RAW / "woundai_refined"
    if not base.exists():
        return
    found = sorted(base.rglob("dataset_manifest.csv"))
    if not found:
        print(f"  WARNING woundai_refined: dataset_manifest.csv not found under {base}")
        return
    meta_path = found[0]
    root = meta_path.parent.parent
    table = list(csv.DictReader(meta_path.open(newline="", encoding="utf-8-sig")))
    labels_cfg = cfg.get("labels", {})
    counts = Counter()
    warn_missing_img = 0
    for rec in table:
        subset = str(rec.get("source", "")).strip()
        if subset not in labels_cfg:
            print(f"  WARNING woundai_refined: unknown source subset '{subset}' (add to label_map)")
            continue
        img_rel = str(rec.get("image", "")).strip()
        mask_rel = str(rec.get("mask", "")).strip()
        img_path = root / img_rel
        mask_path = root / mask_rel
        if not img_rel or not img_path.exists():
            warn_missing_img += 1
            continue
        entry = dict(labels_cfg[subset])
        task = entry.get("task", cfg["task"])
        # clinical_flags from classes actually present in the indexed tissue mask
        if mask_rel and mask_path.exists():
            try:
                arr = np.asarray(Image.open(mask_path))
                if arr.ndim == 3:
                    arr = arr[..., 0]
                vals = sorted({int(v) for v in np.unique(arr)})
                entry["clinical_flags"] = ";".join(TISSUE_ID_TO_FLAG[v] for v in vals if v in TISSUE_ID_TO_FLAG)
            except Exception as e:  # noqa: BLE001
                print(f"  WARNING woundai_refined: mask read failed {mask_rel}: {e}")
        # bbox from YOLO label (normalized cx cy w h -> pixels, clipped) or mask tight box fallback
        w, h = image_size(img_path)
        bbox = None
        yl_rel = str(rec.get("yolo_label", "") or "").strip()
        if yl_rel and (root / yl_rel).exists():
            for line in (root / yl_rel).read_text(encoding="utf-8").splitlines():
                parts = line.split()
                if len(parts) == 5:
                    try:
                        cx, cy, bw, bh = map(float, parts[1:])
                    except ValueError:
                        continue
                    x0, y0 = (cx - bw / 2) * w, (cy - bh / 2) * h
                    x1, y1 = (cx + bw / 2) * w, (cy + bh / 2) * h
                    bbox = (int(round(max(0, min(w, x0)))), int(round(max(0, min(h, y0)))),
                            int(round(max(0, min(w, x1)))), int(round(max(0, min(h, y1)))))
                    break
        if bbox is None and task == "detect+segment" and mask_path.exists():
            try:
                arr = np.asarray(Image.open(mask_path))
                if arr.ndim == 3:
                    arr = arr[..., 0]
                ys, xs = np.nonzero(arr > 0)
                if len(xs):
                    bbox = (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)
            except Exception:
                pass

        sample_id = str(rec.get("sample_id") or Path(img_rel).stem)
        image_id = f"woundai_{slug(subset)}_{slug(sample_id)}"
        s_split = str(rec.get("split", "") or "").strip()
        if s_split in ("train", "val", "valid", "validation", "test"):
            source_split = "val" if s_split.startswith("valid") else s_split
        elif "supplemental" in s_split or "unassigned" in s_split:
            source_split = "supplemental_unassigned"
        else:
            source_split = "all"
        pg_raw = str(rec.get("patient_group", "") or "").strip()
        if pg_raw.lower() in ("", "unknown", "nan", "none"):
            patient_group = f"woundai_refined:image:{image_id}"
        else:
            patient_group = f"woundai_refined:{subset}:{pg_raw}"

        notes = []
        if subset == "LUTSeg":
            notes.append("tissue mask 0=bg,1=epithelial,2=slough,3=granulation,4=necrotic,5=other; "
                         "YOLO box derived from binary wound mask (not expert detector label); "
                         "LUTSeg CC BY 4.0 (cite LUTSeg + CO2Wounds); leprosy chronic ulcers")
        else:
            notes.append("supplemental_unassigned ONLY (13 pairs supplied; README describes 147); "
                         "CC BY-NC-SA 4.0 non-commercial; do not add to default train/val/test without confirmation")
        notes.append("tier NOT provided by source (blank)")
        if bbox is not None:
            notes.append("primary box stored in manifest")
        rel = img_path.relative_to(base).as_posix()
        if mask_rel and mask_path.exists():
            mask_rel_path = mask_path.relative_to(base).as_posix()
        else:
            mask_rel_path = ""
            notes.append("mask missing")
        row = make_row(cfg, "woundai_refined", image_id, rel, img_path, source_split, task,
                       subset, entry, patient_group, "; ".join(notes), bbox=bbox)
        row["mask_path"] = mask_rel_path
        rows.append(row)
        counts[subset] += 1
    if warn_missing_img:
        print(f"  WARNING woundai_refined: {warn_missing_img} manifest rows with missing image file")
    print(f"  woundai_refined: {dict(counts)} (flags derived from mask; boxes from YOLO labels; no tiers)")


# (source_id, adapter) — future sources (dfuc2022, burns, cuts, ...) plug in here.
ADAPTERS = [
    ("kaggle_dfu", adapt_kaggle_dfu),
    ("kaggle_pu_stages", adapt_kaggle_pu_stages),
    ("kaggle_pu_detection", adapt_kaggle_pu_detection),
    ("dfuc2020", adapt_dfuc2020),
    ("dfuc2021", adapt_dfuc2021),
    ("woundai_refined", adapt_woundai_refined),
]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest-out", default=str(MANIFEST),
                    help="where to write manifest.csv (default: data/manifests/manifest.csv)")
    args = ap.parse_args()
    manifest_out = Path(args.manifest_out)
    manifest_out.parent.mkdir(parents=True, exist_ok=True)

    cfg = yaml.safe_load(LABEL_MAP.open(encoding="utf-8"))
    sources = cfg["sources"]
    rows: list[dict] = []
    seen_hash: dict[str, dict] = {}
    dedup_rows: list[dict] = []

    for source, adapter in ADAPTERS:
        raw_dir = RAW / source
        if not raw_dir.exists():
            print(f"SKIP {source}: {raw_dir} not found")
            continue
        if source not in sources:
            print(f"SKIP {source}: no block in label_map.yaml")
            continue
        batch: list[dict] = []
        adapter(sources[source], batch)
        added = 0
        for r in batch:
            kept = seen_hash.get(r["sha256"])
            if kept is not None:
                dedup_rows.append({
                    "sha256": r["sha256"],
                    "kept_image_id": kept["image_id"], "kept_source": kept["source"],
                    "kept_label": kept["source_label"],
                    "skipped_image_id": r["image_id"], "skipped_source": r["source"],
                    "skipped_label": r["source_label"], "skipped_rel_path": r["rel_path"],
                })
                continue
            seen_hash[r["sha256"]] = r
            rows.append(r)
            added += 1
        print(f"{source}: {added} unique rows (+{len(batch) - added} exact duplicates skipped)")

    rows.sort(key=lambda r: (r["source"], r["source_label"], r["rel_path"]))
    with manifest_out.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=COLUMNS)
        w.writeheader()
        w.writerows(rows)

    dedup_path = manifest_out.parent / "dedup_report.csv"
    with dedup_path.open("w", newline="", encoding="utf-8") as f:
        cols = ["sha256", "kept_image_id", "kept_source", "kept_label",
                "skipped_image_id", "skipped_source", "skipped_label", "skipped_rel_path"]
        w = csv.DictWriter(f, fieldnames=cols)
        w.writeheader()
        w.writerows(dedup_rows)
    print(f"wrote {len(dedup_rows)} skipped-duplicate entries -> {dedup_path}")

    print(f"\nwrote {len(rows)} rows -> {manifest_out}")
    print("by source/label/tier:")
    c = Counter((r["source"], r["source_label"], r["tier"] or "-") for r in rows)
    for (src, label, tier), n in sorted(c.items()):
        print(f"  {src:20s} {label:12s} tier={tier:2s} {n}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
