# CHECKPOINTS.md — safe points to revert to

Git is our undo history. Tags are permanent named marks on GitHub so we can jump back safely.

## Current best checkpoint — 22 Dec 2026
- **Git tag:** `checkpoint-twa-22dec2026`
- **What it contains:** TWA direction (Triangle of Wound Assessment), archived old T0–T3 model (`archive/tier_model_v1/`),
  tissue segmentation v2 + 384 ensemble exports, TWA attribute model export, draft 4-label rule table, new dataset
  audit + cleaning/extraction scripts, pseudo-label/copy-paste experiment (negative result recorded).
- **Best exported models at this mark:**
  - `contracts/models/twa_tissue_seg_v1.onnx` (+ `.json`) — tissue segmentation 256px v2, 42 MB
  - `contracts/models/twa_tissue_seg_v1_384.onnx` (+ `.json`) — tissue segmentation 384px for 2-model ensemble, 42 MB
  - `contracts/models/twa_attrs_v1.onnx` (+ `.json`) — TWA wound-bed attributes, 5.9 MB
  - Old T0–T3 model: archived under `archive/tier_model_v1/` (tag `tier-model-v1-archive` → commit `68a7054`)
- **Local training checkpoints (gitignored, kept on this PC in `runs/`):**
  - `runs/tissue_seg_combined_ft_20261221-235812/best.pt` — best tissue v2 (exported)
  - `runs/tissue_seg_combined_384_20261222-001827/best.pt` — 384 tissue model
  - `runs/tissue_seg_combined_20261221-233052/best.pt` — tissue v1
  - `runs/twa_attrs_mobilenet_v3_small_20261221-233340/best.pt` — best attrs (0.613 test acc)
  - `runs/twa_attrs_balanced_20261222-000141/best.pt` — balanced attrs (macro-F1 0.251)
  - `runs/twa_attrs_mbv3large_20261222-002353/best.pt` — MobileNetV3-Large attrs
  - `runs/surgwound_small_20261222-093722/best.pt` — SurgWound auxiliary model
- **Non-git data (kept on disk in `data/raw/`, not in GitHub):** downloaded datasets; do not delete unless sure.

## How to revert if something breaks
```powershell
# see all marks
git tag -n

# go back to this checkpoint (detached state — just to inspect/run)
git checkout checkpoint-twa-22dec2026

# or move main branch back to it (this rewrites branch history — use only if needed)
git checkout main
git reset --hard checkpoint-twa-22dec2026
git push --force-with-lease
```
- Previous checkpoint: `tier-model-v1-archive` (commit `68a7054`, old T0–T3 world before TWA).
- Commit history also lists every step: `git log --oneline`.
