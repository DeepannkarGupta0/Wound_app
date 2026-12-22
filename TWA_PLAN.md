# TWA_PLAN.md — new direction after clinical feedback (21 Dec 2026)

## Confirmed decision (from Wound Care App group + Deepankar)
- **Old T0–T3 tier model is ARCHIVED, not deleted** → `archive/tier_model_v1/`, git tag
  `tier-model-v1-archive` (commit `68a7054`). Old raw data stays under `data/raw/` (gitignored).
- **New medical basis:** Triangle of Wound Assessment (TWA) from the doctors:
  - Wound bed: tissue type (% necrotic / sloughy / granulating / epithelialising), exudate
    (level + type), infection (local / spreading-systemic)
  - Wound edge: maceration, dehydration, undermining, rolled edges
  - Periwound skin: maceration, excoriation, dry skin, hyperkeratosis, callus, eczema
  - Plus size/location and progress (first visit / improving / static / deteriorating)
- **Patient-facing output = 4 simple labels** (model works in medical terms internally):
  1. Healed
  2. Healing
  3. Not healing
  4. Go to hospital
  (exact mapping from TWA findings → 4 labels to be confirmed with doctors; draft rule table pending)
- **TWA sheets are for testing the app**, not training labels. Real doctor-labelled wound photos
  will come later in small numbers, only for testing.
- **Training data:** WoundAI_Refined_Dataset (LUTSeg 141 + WoundTissue 13) — the teammate trained
  on this same dataset and reached ~60% with ~115 images; we train here again and beat that —
  plus any open datasets we can find online (internet use allowed).
- DFUC permission datasets are dropped from the plan (likely not obtainable).

## Open datasets found (21 Dec 2026)
| Dataset | Size | TWA-relevant labels | License / status |
|---|---|---|---|
| **WoundAI_Refined** (already integrated) | LUTSeg 141 + WoundTissue 13 | tissue masks (epithelial/slough/granulation/necrotic/other; maceration/tendon/bone), derived wound boxes, patient-level train/val | LUTSeg CC BY 4.0; WoundTissue CC BY-NC-SA 4.0 |
| **DFUTissueSegNet** (`uwm-bigdata/DFUTissueSegNet`) | 110 labeled DFU images (94 trainval + 16 test) with pixel tissue masks (fibrin, granulation, callus) + 600 unlabeled DFU images | wound bed tissue (DFU) | downloaded; cite Dhar et al. 2024; dataset license not explicit in repo (treat research-only) |
| **WoundTissue** (`akabircs/WoundTissue`) | GitHub has only 14 image/label pairs (full 147 not released; 13 already in WoundAI zip) | granulation, slough, maceration, necrosis, tendon, bone | CC BY-NC-SA 4.0 |
| **WoundcareVQA** (OSF `xsj5u`) | 477 instances / ~748 images; train 279 / val 105 / test 93 | **wound type, thickness/stage, tissue colour (epithelial/granulating/slough/necrotic), drainage amount + type (exudate), infection status**, location | downloaded (check OSF license); expert-annotated, includes social-media images |
| **SurgWound** (`Sonulee/SurgWound` HF) | 697 surgical wound images | healing status, exudate type, erythema, oedema, infection risk, urgency | available; huge JSON with embedded images (~400 MB); surgical wounds only |
| Redscar | 394 post-surgical wound images | infection yes/no + wound masks | available (redscar.uib.es) |
| Wound images segmentation 2760 (Kaggle `leoscode/...`) | 2760 | wound-region masks (Medetec+FUSeg+WSNET, some not clinician validated) | research-only; ~? |
| CO2Wounds-V2 / WoundTiLS-MG | 764 / 788 | wound masks; WoundTiLS-MG has 5-class tissue masks | available |

## Model plan (limited data → precision)
1. **Tissue composition (wound bed)** — segmentation model with ImageNet-pretrained encoder
   (e.g. DeepLabV3 / LRASPP MobileNetV3 / UNet), heavy augmentation, train on harmonized
   LUTSeg + DFUTissueSegNet (+ WoundTissue 13) with source-aware label mapping; evaluate
   per-class Dice/IoU on held-out LUTSeg val and DFUTissue test. Output: tissue % per image.
2. **TWA attribute classifiers** — multi-task MobileNetV3/EfficientNet/ViT on WoundcareVQA
   (+ SurgWound if useful) for tissue colour, exudate amount/type, infection, thickness,
   wound type; report accuracy/macro-F1 on official val/test splits.
3. **Wound detection** — YOLO11n on LUTSeg boxes + DFUTissue/WoundcareVQA bounding boxes derived
   from masks/labels (if available) / public wound-seg datasets.
4. **4 simple patient labels** — doctor-approved rule table from TWA medical outputs
   (Healed / Healing / Not healing / Go to hospital); evaluate against doctor TWA test cases when received.
5. **Precision with small data**: transfer learning, test-time augmentation, cross-dataset
   harmonization, external validation, calibration; compare against teammate's ~60% baseline.

## Status (21 Dec 2026)
- [x] Archived old T0–T3 model (`archive/tier_model_v1/`, tag `tier-model-v1-archive`)
- [x] Downloaded/inspected DFUTissueSegNet, WoundTissue GitHub, WoundcareVQA metadata + images
- [x] **Tissue segmentation baseline trained** (`scripts/train_tissue_seg.py`, DeepLabV3-MobileNetV3, LUTSeg 111 + DFUTissueSegNet 78 train; 18 epochs):
  - Test DFUTissueSegNet (n=16): **dominant-tissue accuracy 81.3%** (13/16, 95% CI 57–93%), foreground mean Dice **0.540**, composition MAE 0.109
  - Val LUTSeg (n=30): foreground mean Dice 0.452, dominant-tissue accuracy 46.7% (epithelial/slough hard: class imbalance)
  - Per-class Dice (DFU test): granulation 0.93, slough 0.69, epithelial/necrotic absent in that test
- [x] **TWA wound-bed attribute classifier trained** (`scripts/train_twa_attributes.py`, MobileNetV3-Small multi-head, WoundcareVQA train 449 images; 20 epochs):
  - Val best epoch 3 mean accuracy **0.642**; Test (n=152) mean accuracy **0.613**
  - Test per attribute accuracy: wound_type 0.829, wound_thickness 0.428, tissue_color 0.513, drainage_amount 0.539, drainage_type 0.618, infection 0.750
  - Note: many rare classes → low macro-F1; needs class balancing / more data / better model
- [x] Compared with teammate's ~60% baseline on WoundAI (~115 images): tissue-dominant DFU test **81.3%** / mean Dice 0.54; TWA attributes 61.3% (different task/dataset). Next: improve LUTSeg epithelial/slough + rare-class attributes with more augment/epochs/weights, combine external data.
- [x] **Tissue fine-tune (22 Dec, v2 fine-tuned from v1 with Dice loss + rotation augmentation + boosted epithelial/slough/necrotic weights, 18 more epochs):**
  - LUTSeg val improved: mDice 0.452 → **0.477**, dominant-tissue acc 46.7% → **56.7%**; epithelial 0.328→0.344, slough 0.342→0.386, necrotic 0.483→0.516, granulation 0.656→0.663
  - Tradeoff on tiny DFU test (n=16): dominant acc 81.3% → 68.8%, mDice 0.540 → 0.497 (over-fit to LUTSeg; keep both v1 and v2 checkpoints, select after doctor test set)
  - Checkpoints: `runs/tissue_seg_combined_20261221-233052/best.pt` (v1), `runs/tissue_seg_combined_ft_20261221-235812/best.pt` (v2)
- [x] **Attribute class-balanced variant trained** (22 Dec, inverse-sqrt class weights, 22 epochs):
  test mean accuracy 0.556 (vs 0.613 baseline) BUT macro-F1 improves 0.222 → 0.251 (infection 0.390, thickness 0.320, drainage_type 0.312); kept as alternative checkpoint.
- [x] Draft TWA → 4-label rule table for doctors: `contracts/TWA_TO_4_LABELS_DRAFT.md` (needs sign-off)
- [x] **ONNX exported + verified** (22 Dec, `scripts/export_twa_onnx.py`):
  `contracts/models/twa_tissue_seg_v1.onnx` (44.1 MB fp32, parity diff 5.48e-06) + sidecar;
  `contracts/models/twa_attrs_v1.onnx` (6.2 MB fp32, parity diff 2.15e-06) + sidecar; handoff in `contracts/TWA_HANDOFF.md`.
  **Size decision (22 Dec 2026): app download budget 100–200 MB is acceptable** → fp32 pair (~50 MB) fits;
  INT8 quantization is now optional (speed/RAM/battery win), and larger/ensemble/better backbones become possible within budget.
  Still watch peak RAM (<120 MB) and latency (<150 ms/phone) on the real low-end device.
- [x] **"Try everything" round (22 Dec)** — experiments run & results:
  | Experiment | Result |
  |---|---|
  | Tissue v2 @ 384px + flip TTA fine-tune (12 ep, batch 2) | LUTSeg val mDice 0.374 (worse); DFU test dominant 87.5% (14/16, higher but tiny n; mDice 0.477). Overfits DFU, loses LUTSeg — not exported |
  | TWA attrs EfficientNet-B0 | CUDA OOM at batch 16 (small pagefile/VRAM regression); not completed |
  | TWA attrs MobileNetV3-Large unweighted | Ran 12 epochs before system pagefile MemoryError; last checkpoint saved: test acc 0.569, macro-F1 0.267 (better macro-F1 than baseline 0.221 but lower accuracy) |
  | Attr model ensemble (original small + balanced + MBv3-Large, softmax average) | test acc 0.602, mean macro-F1 **0.255** (best macro-F1; original single model still best accuracy 0.613) |
  | `scripts/predict_twa.py` end-to-end demo (tissue ONNX + attrs ONNX + DRAFT rules) | working on test image; shows model conflict (tissue necrotic 26.8% vs attrs pink_white/no_exudate) → "Go to hospital" by draft threshold — good example of why doctor thresholds are needed |
  **Conclusion:** with current data, best exported pair remains tissue v2 (256) + attrs MobileNetV3-Small original (0.613 acc). Bigger models/backbones do not help much on ~450–190 images and hit machine memory limits. Gains now need MORE DATA (600 unlabeled DFU pool, doctor TWA test photos) + lighter/medical-pretrained backbones, not longer training.
- [x] **Flip-TTA bug fixed + ensemble re-evaluated (22 Dec):**
  - Corrected flip TTA (un-flip output before averaging) improves tissue v2 256: LUTSeg val mDice **0.500** (was 0.477), dom acc **63.3%** (was 56.7%); DFU test mDice 0.519/dom 81.2%.
  - Exported second tissue model: `contracts/models/twa_tissue_seg_v1_384.onnx` (+ sidecar) for 2-model ensemble.
  - 2-model ensemble (256+384 TTA): LUTSeg val mDice **0.509**; DFU test mDice 0.544; combined dom 66.7%.
  - 3-model ensemble (v1+v2+384 TTA): LUTSeg val mDice 0.508; DFU test mDice 0.548; combined dominant acc **71.7%** (best; ~132 MB models, fits 200 MB budget or use 2-model ~88 MB).
- [x] **Top 4 extra datasets downloaded & audited (22 Dec):** see `TWA_DATASETS_AUDIT.md`
  - `data/raw/woundtils_mg_github` (101 pairs, 5-class tissue masks incl. epithelial/necrotic; CC BY-NC 4.0; public sample; full 788 restricted)
  - `data/raw/lowerlimb_wound` (2,686 wound + 2,686 lossy JPG masks + 2,757 healthy feet; CC BY 4.0; 178 duplicate wound images; no type labels)
  - `data/raw/rupeshsah_wound` (1,564 PNG, 10 types, 3 severity, templated text descriptions; Apache-2.0; weak labels — spot-check)
  - `data/raw/surgwound` (686 images/JSON; healing/urgency/exudate/infection/erythema/edema; CC BY-SA 4.0; missing fields/imbalance; surgical wounds)
- [x] **Integrated new datasets (22 Dec):**
  - WoundTiLS-MG added to `train_tissue_seg.py`; v2 fine-tune on 249 train images (LUTSeg+DFU+WoundTiLS). WoundTiLS val mDice 0.341/dom 65%, test mDice 0.332/dom 66.7% (epithelial 0.368, slough 0.496, granulation 0.465, necrotic 0.0) — v2 baseline remains best overall; necrotic needs oversampling.
  - LowerLimb cleaned: `scripts/clean_lowerlimb.py` → `data/raw/lowerlimb_wound_clean/` (2,508 unique wound + 2,508 thresholded PNG masks + 2,757 healthy; 178 dups removed; image-level split only).
  - SurgWound extracted: `scripts/extract_surgwound.py` → 686 images + `surgwound_labels.csv`.
  - SurgWound auxiliary model trained (`scripts/train_surgwound_attrs.py`): test mean acc **0.791**, mean macro-F1 **0.517** (healing 0.672/0.644, infection risk 0.832/0.579, erythema 0.725/0.628, edema 0.791/0.480, exudate 0.864/0.297, urgency 0.861/0.477) — surgical domain, auxiliary only.
- [x] **Pseudo-labelling + copy-paste experiment (22 Dec):** generated pseudo masks for all **600 unlabeled DFU images**
  (`scripts/make_pseudo_masks.py`, confidence threshold 0.85 → 86.6% pixels confident on average; masks in `data/raw/dfutissuesegnet_pseudo/`).
  Fine-tuned v2 for 8 epochs with 249 labelled + 600 pseudo images and copy-paste augmentation (pasting wound crops onto healthy feet photos).
  Result: val mDice peaked 0.4338 vs resume baseline 0.4466 → **did not beat v2** (pseudo-labels from the same model reinforce its own errors;
  copy-paste synthetic images slightly hurt). Checkpoint saved `runs/tissue_seg_pseudo_cp_20261222-095641/` but not exported — v2 remains best.
- [x] **More immediate datasets downloaded (22 Dec):** `kaggle_wound_classification` (2,940 images, 10 wound types),
  `kaggle_dfu_4class` (10,064 Roboflow-augmented DFU Grade 1–4 images, MIT), `kaggle_footulcer` (1,210 foot-ulcer images
  + 1,010 binary masks); `introvoyz041/Foot_Ulcer_Segmentation` HF repo was empty. Details in `TWA_DATASETS_AUDIT.md`.
- [x] **Trained on new Kaggle downloads (22 Dec):**
  - Wound-type / healthy gate classifier (`scripts/train_wound_type.py`, MobileNetV3-Small 192px, 5 epochs):
    **test accuracy 0.913, macro-F1 0.910** on 10 classes (Normal recall 1.0, Burns 0.905, Pressure 0.945, Venous 0.920, Diabetic 0.900).
  - Binary wound-region segmentation (`scripts/train_wound_seg_binary.py`, DeepLabV3-MobileNetV3 256px, 6 epochs) on
    kaggle_footulcer: **validation wound Dice 0.806, IoU 0.675** (n=200).
  - `scripts/make_pseudo_masks.py` generated pseudo masks for 600 unlabeled DFU images (conf threshold 0.85); pseudo+copy-paste
    training did not beat v2 (see below).
- [x] **End-to-end pipeline + exports (22 Dec):**
  - Exported `contracts/models/wound_type_gate_v1.onnx` (6.1 MB fp32, parity 1.3e-6) and
    `contracts/models/wound_binseg_v1.onnx` (44.1 MB fp32, parity 4.3e-6) + sidecars.
  - New `scripts/predict_twa_pipeline.py`: wound-type gate → wound mask/area/bbox → tissue % inside wound mask (TTA) →
    TWA attributes → DRAFT 4-label output. Tested on healthy foot photo (no wound → Healed/no-wound path) and foot-ulcer
    validation image (7.1% wound area, slough 72.7% → DRAFT "Not healing").
  - Total exported fp32 model set ≈96 MB (or ~138 MB with 384 tissue model) — fits 100–200 MB app budget.
- [x] **Free-GPU tissue training done (22 Dec, Kaggle, 50 epochs, best epoch 30, `runs/tissue_seg_freegpu_tissue_v3_20261222-161231/best.pt`):**
  - Val (combined 66): mDice **0.5278** (local v2 was 0.4466 combined / 0.477 LUTSeg-only)
  - LUTSeg val (30): mDice **0.5254**, dom 60.0%; epithelial 0.385, slough 0.377, granulation 0.712, necrotic **0.628**
  - WoundTiLS val (20): mDice **0.4551**, dom 55.0%; epithelial 0.485, slough 0.417, granulation 0.525, necrotic 0.394
  - DFU test (16): dominant acc **100%** (16/16), mDice 0.446; WoundTiLS test (21): mDice **0.4227**, dom 61.9%, epithelial 0.459, slough 0.597, necrotic 0.15
  - Combined DFU+WoundTiLS test (37): dominant acc **78.4%** (CI 62.8–88.6), mDice 0.4924, comp MAE 0.153
  - Much better than laptop limits — free GPU + 50 epochs fixed rare-class learning (necrotic 0.394–0.628 vs 0.0 before)
- [x] **Free-GPU TWA attributes trained (22 Dec):**
  - EfficientNet-B0 (`runs/twa_attrs_freegpu_effb0_20261222-162215/best.pt`, best ep24): test mean acc **0.604**, mean macro-F1 **0.293** (was 0.613 acc / 0.222 F1 for small local model) — big rare-class gain: thickness F1 0.311, infection F1 0.514, drainage_type 0.364, tissue_color 0.220; per-attr acc wound_type 0.829, infection 0.750, drainage_type 0.572, thickness 0.520, drainage_amount 0.480, tissue_color 0.474.
  - MobileNetV3-Large (`runs/twa_attrs_freegpu_mbv3large_20261222-162409/best.pt`, best ep22): test mean acc 0.579, mean macro-F1 0.263; per-attr acc .803/.487/.513/.421/.520/.730.
  - Ensemble evaluation (small + EfficientNet-B0 + MBv3-Large) pending after zip lands; pick best accuracy vs macro-F1 trade-off.
- [ ] Add adapters for new datasets into main manifest (currently training scripts read raw directly)
- [ ] Improve tissue model further (epithelial/slough still low; LRASPP smaller backbone / 600 unlabeled DFU pseudo-labels / external data)
- [ ] Evaluate exported TWA models against doctors' real TWA test photos when received
