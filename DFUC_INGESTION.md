# DFUC_INGESTION.md — runbook for when DFUC 2020 / 2021 (and optional 2022) arrive

Everything is prepared so that the day the data-access email lands, ingestion is a short
sequence of commands. The adapters parse the archived layouts automatically and print a clear
diagnostic if a layout differs. **Never edit files inside `data/raw/`.**

Adapters live in `scripts/build_manifest.py`:
- `adapt_dfuc2020` — detection photos + bounding boxes
- `adapt_dfuc2021` — classifier patches + pathology labels + case IDs
- (DFUC 2022 is optional; no adapter yet — only add if segmentation is chosen.)

Tested against synthetic fixtures: `scripts/test_dfuc_adapters.py` (run after any adapter change).

---

## Step 0 — before the data arrives

- `.venv\Scripts\python.exe scripts\test_dfuc_adapters.py` should print `ALL FIXTURE ASSERTIONS PASSED`.
- Ask Dr. Gajanan to fill `contracts/doctor_review/review_items.csv` (label mappings sign-off).

## Step 1 — put the raw archives in place (unmodified)

```
data/raw/dfuc2020/     <- unzip DFUC 2020 training/validation/test images + annotations here
data/raw/dfuc2021/     <- unzip DFUC 2021 patches + ground-truth csv here
```

Quick look at what you received:
```powershell
Get-ChildItem data\raw\dfuc2020 -Recurse -Depth 2 | Select-Object -First 40 FullName
Get-ChildItem data\raw\dfuc2021 -Recurse -Depth 2 | Select-Object -First 40 FullName
```

### What the adapters understand

**DFUC 2020** (`adapt_dfuc2020`):
- Images anywhere under `data/raw/dfuc2020/` (`.jpg/.jpeg/.png/.bmp/.webp`, unique file stems).
- Split detected from folder/file names (`train` / `val` / `test` / `unlabeled`) or a split column.
- Annotations in **any** of these forms:
  - CSV/TSV/TXT table with an image-name column (`image`, `filename`, `file`, `image_name`, ...) and
    `xmin,ymin,xmax,ymax` (also accepts `x1,y1,x2,y2`, `left,top,right,bottom`) or `x,y,w,h` /
    `x,y,width,height` (one row per ulcer; multiple rows per image OK).
  - COCO-style JSON (`images` + `annotations` with `bbox=[x,y,w,h]`).
  - Pascal VOC XML (`<filename>` + `<bndbox>`).
- Each image becomes one manifest row, `task=detect`, `wound_type=dfu` if a box exists else
  `unknown` + `source_label=no_dfu` (negative/healthy/other-condition images). Primary bbox stored in
  manifest; multi-box images log "N boxes in source" in `notes` (manifest supports one primary box).

**DFUC 2021** (`adapt_dfuc2021`):
- Images anywhere under `data/raw/dfuc2021/`.
- One or more CSV/TSV/TXT metadata tables with:
  - image filename column (`image`, `filename`, `file`, `image_name`, ...)
  - label columns: binary one-hot `none`(or `control`), `infection`, `ischaemia`/`ischemia`, `both`
    **or** a single `label`/`class`/`pathology` column (`Control`/`Infection`/`Ischaemia`/`Both`)
  - patient/case id column: `patient_id`, `patient`, `case_id`, `case`, `subject_id`, ...
    (needed for patient-grouped splits — check the log says `no_patient_id=0`)
  - optional `split` column and/or split inferred from folders/filenames (`train`/`test`/...)
- Label → manifest:
  - `Control` → Tier 1 · flags: (none)
  - `Infection` → Tier 3 · `infection`
  - `Ischaemia` → Tier 3 · `ischaemia`
  - `Both` → Tier 3 · `infection_and_ischaemia`
  - unlabeled rows (all-zero labels) are skipped and counted.
- **Provisional tiers pending doctor sign-off** (see `data/label_map.yaml`).

If the log shows `WARNING ... could not recognize a metadata table` or `no boxes parsed`:
open the files printed in the warning and (only if needed) adjust the column candidates in the
corresponding adapter, then re-run the fixture test.

## Step 2 — rebuild the unified manifest

```powershell
.venv\Scripts\python.exe scripts\build_manifest.py
```

- Rewrites `data/manifests/manifest.csv` and `data/manifests/dedup_report.csv` from scratch and
  prints kept rows / skipped duplicates per source.
- **Note:** this resets the `split` column to blank for all rows. Re-run Step 4 to reassign splits.
- Expected DFUC 2021 log line: `kept ~11400+ labelled rows; skipped unlabeled=3994 ...`
  (5,955 train + 5,734 test labelled patches minus natural-augmentation duplicates if any).
- Expected DFUC 2020: ~2,000 train + 200 val + 2,000 test rows, most with boxes in train.

## Step 3 — validate manifest

```powershell
.venv\Scripts\python.exe scripts\validate_manifest.py data\manifests\manifest.csv --check-files
```

Expect **0 errors**. Warnings for detect rows without boxes (negatives) are expected.
If many duplicate-sha warnings appear across sources, inspect `dedup_report.csv` and resolve
before splitting (validator blocks cross-split duplicates once splits are set).

## Step 4 — reassign patient-grouped splits

```powershell
.venv\Scripts\python.exe scripts\split_manifest.py
.venv\Scripts\python.exe scripts\validate_manifest.py data\manifests\manifest.csv
```

- Deterministic (seed 42), stratified by (wound_type, tier), keeps every `patient_group` and every
  duplicate hash in one split. A backup `manifest.pre-split-*.csv` is saved.
- Check the printed per-source table: DFUC 2021 rows should be spread across train/val/test.

## Step 5 — refresh caches / calibration set

```powershell
.venv\Scripts\python.exe scripts\build_preprocessed_cache.py
.venv\Scripts\python.exe scripts\make_calibration_set.py --n 100
```

- Cache now contains DFUC rows too (preprocessing version unchanged: `preprocess-v1-5e58b4d768b7`).
- Calibration set is re-drawn stratified by source × tier from the **new train split** only.

## Step 6 — retrain Stage-2 classifier (after doctor sign-off on mapping)

```powershell
.venv\Scripts\python.exe scripts\train_classifier.py --arch mobilenet_v3_small --epochs 25 --tag dfuc_v1
# then consider: --arch mobilenet_v3_large / efficientnet_b0
```

- Outputs `runs/classifier_dfuc_v1_<ts>/` (`best.pt`, `last.pt`, `metrics.json`).
- Watch **Tier-3 recall + CI** and per-class recalls on the held-out test split.
- Recommended extra experiment once DFUC 2021 exists: train "clean" model on DFUC 2021 + Kaggle
  healthy (same domain patches) and compare against mixing pressure-ulcer photos — check whether
  source shortcuts disappear (stratified-by-source recall table in `evaluate.py`).
- Reminder: never report the old Kaggle smoke-test numbers as clinical performance.

## Step 7 — export + evaluate + handoff

```powershell
.venv\Scripts\python.exe scripts\export_onnx.py runs\classifier_dfuc_v1_<ts>\best.pt --out contracts\models\classifier_dfuc_v1.onnx
.venv\Scripts\python.exe scripts\make_onnx_golden.py contracts\models\classifier_dfuc_v1.onnx
.venv\Scripts\python.exe scripts\evaluate.py --model contracts\models\classifier_dfuc_v1.onnx --split test
# teammate: quantize to INT8 using contracts/calibration/..., evaluate, then:
.venv\Scripts\python.exe scripts\evaluate.py --compare reports\eval_<fp32>.json reports\eval_<int8>.json --max-tier3-drop 0.02
```

Update `contracts/HANDOFF.md` §7 with the new model paths/metrics and send the new calibration
set + golden JSON to the optimization teammate.

## Step 8 — Stage-1 detector (needs DFUC 2020 boxes)

```powershell
.venv\Scripts\python.exe scripts\export_yolo_dataset.py --out data\yolo\v1
.venv\Scripts\python.exe -c "from ultralytics import YOLO; m = YOLO('yolo11n.pt'); m.train(data=r'data\yolo\v1\data.yaml', imgsz=416, epochs=40, batch=16, device=0, project='runs', name='detector_dfuc_v1')"
```

- Then validate on DFUC 2020 test (mAP / recall at IoU 0.5), export ONNX:
  `YOLO('runs/detector_dfuc_v1/weights/best.pt').export(format='onnx', imgsz=416, opset=18)`
- Agree final detector tensor contract (1-class output, NMS ownership) with the optimization
  teammate and replace the placeholder in `contracts/models/` + `scripts/infer_pipeline.py`.

## Known caveats

- DFUC 2020/2021 are **research-only**; do not redistribute raw files or put them in git.
- DFUC 2020 test set includes healthy feet / other conditions → those `no_dfu` rows are useful
  hard negatives (keep them in the detector train/val pool, not as Tier 0 classifier labels).
- Only the primary bbox per image is in the manifest; if multi-box training is needed, extend the
  YOLO exporter to read the full annotation table.
- DFUC 2021 patches are naturally augmented copies of the same case; case IDs are preserved by the
  dataset and used as `patient_group`. Confirm the log shows `no_patient_id=0`.
- **DFUC 2022** (segmentation masks) has no adapter yet — add one only if segmentation is chosen.
