# Archive — Tier T0–T3 model (v1)

**Status: ARCHIVED on 21 Dec 2026. Not removed. Do not use for active development.**

## Why archived
The 4-tier classification (T0 healthy / T1 healing / T2 warning / T3 urgent) was our own
devised scheme. In the Wound Care App group, the clinical advisors said it is not a standard
medical classification ("healing and healthy" overlap) and asked for a practical,
medical-grounded assessment. The direction changed to the **Triangle of Wound Assessment
(TWA)** for medical output and simple patient-facing outcomes
(Healed / Healing / Not healing / Go to hospital).

## What is in here
- `train_classifier.py` — MobileNetV3/EfficientNet-B0 Stage-2 tier classifier training script (snapshot)
- `export_onnx.py`, `make_onnx_golden.py`, `make_calibration_set.py`, `infer_pipeline.py` — export/handoff/demo scripts (snapshot)
- `HANDOFF_snapshot.md` — contract at archive time
- `README_snapshot.md` — root README at archive time
- `label_map_snapshot.yaml` — old source-label → tier mapping
- `contracts/*.json` — old model sidecars/golden metadata (weights are gitignored under `runs/` and `contracts/models/*.onnx`)

## Old results (smoke test only, not clinical)
- MobileNetV3-Small, 12 epochs on RTX 4060; cached training ~4.2 s/epoch
- Test (n=402): accuracy 0.935, macro recall 0.942, Tier-3 recall 0.939 (95% CI 0.896–0.965)
- ONNX fp32 6.10 MB, PyTorch ↔ ONNXRuntime max abs diff 3.8e-06
- Caveat: provisional labels + source-confounded data (T0/T1 = Kaggle DFU patches; T2/T3 = pressure-ulcer photos)

## Git history
- Commit `68a7054` — last active state before archiving
- Git tag `tier-model-v1-archive` → `68a7054`
- Active code and old data remain in git history; raw datasets stay under `data/raw/` (gitignored).
