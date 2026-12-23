# TWA_DATASETS_AUDIT.md — top 4 new open datasets downloaded & audited (22 Dec 2026)

All downloaded under `data/raw/` (gitignored, not redistributed). Status: **audited, not yet integrated into training**.

## Summary

| # | Dataset | Local path | Size | License | Verdict |
|---|---|---|---|---|---|
| 1 | **WoundTiLS-MG** (public sample, GitHub) | `data/raw/woundtils_mg_github` | 17.7 MB | **CC BY-NC 4.0** (non-commercial, attribution) | ⭐ Best new tissue data — 101 images with 5-class tissue masks (incl. epithelial + necrotic + granulation + slough) |
| 2 | **Lower Limb & Feet Wound** (Mendeley) | `data/raw/lowerlimb_wound` | ~150 MB extracted | **CC BY 4.0** | ⭐ Good for healthy-vs-wound + binary masks, but noisy/lossy masks & duplicates → clean first |
| 3 | **rupeshsah/wound** (Hugging Face) | `data/raw/rupeshsah_wound` | ~183 MB (1,564 PNG 350×350) | **Apache-2.0** | ⚠️ Useful auxiliary (10 wound types + severity + text descriptions) but description/severity provenance questionable → spot-check before trusting |
| 4 | **SurgWound** (Hugging Face) | `data/raw/surgwound` | 452 MB (JSON with base64 images) | **CC BY-SA 4.0** (share-alike) | ⚠️ Good auxiliary for healing/urgency/exudate/infection/erythema/edema heads; surgical wounds only, many missing labels, severe imbalance |

---

## 1. WoundTiLS-MG — Wound Tissue Longitudinal Segmentation (Madagascar)
- **Source:** Zenodo record 24790614 (full 788 images, 101 wounds) is **Restricted** (login/request; license CC BY-NC 4.0).
  Public sample extract: https://github.com/petermich29/WoundTiLS-MG → **101 image/mask pairs** (1 median-visit image per wound), downloaded.
- **Contents:** `images/` 101 JPG (1024×1024 RGB), `masks/` 101 single-channel PNG indexed masks (0–4), `metadata.csv` (101 rows), `LICENSE.md`.
- **Mask classes:** `0 background, 1 necrotic, 2 slough/fibrin (Atone), 3 granulation, 4 epithelial`.
- **Class presence (images):** background 101, necrotic 24, slough/fibrin 56, granulation 35, epithelial 56.
- **Split:** metadata has `Fold` 0–4 (wound-level grouped stratified 5-fold; 18–21 images per fold), `Wound_ID` (101 unique wounds), `Wound_Profile`.
- **Labels quality:** clinician-collected, anonymized (EXIF stripped), 1024×1024; tissue masks single-channel. Full dataset has 788 longitudinal images from 96+ patients and 4 etiologies (burn 234, diabetic 24, infection 108, trauma 422) — request access if needed.
- **Use for us:** retrain/expand tissue segmentation (adds epithelial + necrotic examples and 5-fold CV), weak-class boost; non-commercial research → keep separate from commercial deployment.
- **Caveats:** only 101 of 788 images public; non-commercial license; no external test split beyond folds; single median visit per wound in sample.

## 2. Lower Limb and Feet Wound Image Dataset (Mendeley Data, DOI 10.17632/hsj38fwnvr.3)
- **Source:** https://data.mendeley.com/datasets/hsj38fwnvr/3 (zip 151.9 MB) — downloaded & extracted.
- **License:** **CC BY 4.0** (attribution; check third-party content note).
- **Contents (exact):**
  - `wound_main/`: **2,686** wound JPG (331×331 RGB)
  - `wound_mask/`: **2,686** masks — **JPG grayscale 224×224 (lossy JPEG!)**, values 0–255 after compression → must threshold (e.g. >127) and resize nearest; mask size ≠ image size.
  - `Nomal/` (typo for Normal): **2,757** healthy feet JPG (331×331), not 2,575 as in description; male+female.
- **Quality findings:**
  - **178 extra exact-duplicate files** in `wound_main` (139 duplicate groups; 2,508 unique of 2,686). `wound_mask` and `Nomal` had no duplicates.
  - No patient IDs, no wound-type labels in the archive (only 3 folders; description mentions 8 types but labels not present in zip).
  - Masks are lossy JPEG and 224×224 vs 331×331 images → segmentation quality ceiling limited; threshold & visual check needed.
- **Use for us:** healthy-vs-wound "no wound / normal" gate + binary wound region masks; add healthy feet images (also diverse skin tones from Bangladesh volunteers — useful for skin-tone robustness); dedupe wound_main first.
- **Caveats:** lossy masks, no wound types/patient IDs, duplicates.

## 3. rupeshsah/wound — Clinical Wound Image & Description Dataset (Hugging Face)
- **Source:** https://huggingface.co/datasets/rupeshsah/wound — downloaded (README, `metadata.csv`, `images/` 1,564 PNG).
- **License:** **Apache-2.0** (per dataset card).
- **Contents:** 1,564 images 350×350 RGB PNG + `metadata.csv` (`img_path, type, severity, description`).
  - **Types (10):** Pressure 335, Diabetic 307, Venous 245, Surgical 215, Bruises 135, Burn 87, Abrasion 84, Laceration 70, Normal 52, Cut 34.
  - **Severity (3):** Severe 784, Moderate 572, Mild 208.
  - **Descriptions:** mean 38.5 words; mention counts (of 1,564): infection 1,143 (73%), erythema/redness 1,216 (78%), depth 769, size 774, edge/margin 497, edema/swelling 399, necrotic 323, exudate/drainage/fluid 221, odor 137, granulation 100, pus 41, slough 22, epithelial 26, maceration 3.
  - No hash duplicates in a 400-image sample.
- **Quality/provenance caveat:** descriptions look templated/LLM-style and "infection" is mentioned in ~73% of all wounds (likely includes "no infection" sentences too — keyword count not exact); severity labels have no documented clinical protocol. Treat as **weak/auxiliary labels**, spot-check images/descriptions before clinical use; good for text→TWA attribute weak-supervision experiments and 10-class wound type/normal gating.
- **Use for us:** auxiliary wound-type + severity classification; mine descriptions for TWA-like fields (exudate, erythema, infection, edges, depth) as weak labels; do NOT report as clinical ground truth.

## 4. SurgWound (Hugging Face: `Sonulee/SurgWound` = `xuxuxuxuxu/SurgWound`)
- **Source:** https://huggingface.co/datasets/Sonulee/SurgWound — downloaded 6 JSON files + README (451.9 MB).
- **License:** **CC BY-SA 4.0** (attribution, share-alike).
- **Structure:** `train/val/test_question.json` (VQA rows with base64 JPEG image + field + question + options + answer) + `report.json`.
- **Images:** **686 unique images** (README says 697 in places): train 480 / val 69 / test 137; **0 exact duplicate hashes across splits**.
- **Labels per image (8 fields, many missing):**
  - Healing Status (Healed / Not Healed): test 82 / 55
  - Urgency Level: Home Care 121 / Clinic Visit 12 / Emergency 4 (test)
  - Infection Risk: Low 117 / Medium 15 / High 5 (test)
  - Exudate Type: Non-existent 109 / Serous 8 / Sanguineous 4 / Purulent 3 / Seropurulent 1 / missing 12 (test)
  - Erythema (Existent 40 / Non-existent 91 / missing 6), Edema (Existent 21 / Non-existent 94 / missing 22), Location, Closure Method.
  - Only 244/480 train and 65/137 test images have all 8 fields.
- **Quality caveats:** surgical wounds only (not ulcers), severe class imbalance, many missing fields; images embedded in JSON need extraction; reports JSON is additional text.
- **Use for us:** auxiliary multi-task head for **Healing Status / Urgency / Exudate / Infection risk / Erythema / Edema** — conceptually closest open data to our 4 labels + TWA signs; use transfer/auxiliary pretraining, not primary DFU/pressure training.

---

## Integration status (22 Dec 2026)
- **LowerLimb cleaned:** `scripts/clean_lowerlimb.py` → `data/raw/lowerlimb_wound_clean/` (manifest.csv, summary.json):
  2,686 raw → **2,508 unique wound images kept** (178 dups removed in `duplicates_removed.csv`), **2,508 binary PNG masks**
  (thresholded from lossy JPG >127, resized 331×331), **2,757 healthy images**; image-level split 70/15/15
  (wound 1,755/376/377, healthy 1,929/414/414). No patient IDs → splits caveat.
- **SurgWound extracted:** `scripts/extract_surgwound.py` → `data/raw/surgwound/extracted/{train,val,test}/<image>.jpg`
  + `surgwound_labels.csv`: **686 images** (train 480 / val 69 / test 137), 0 decode failures.
- **WoundTiLS-MG added to tissue training** (`scripts/train_tissue_seg.py` now loads it: fold1=test 21, fold2=val 20,
  folds3-5=train 60; masks mapped 1 necrotic→class4, 2 slough→2, 3 granulation→3, 4 epithelial→1).
  Fine-tuned v2 for 15 epochs on 249 train images (LUTSeg 111 + DFU 78 + WoundTiLS 60); best combined val mDice
  stayed at resume baseline (v2, 0.4466) — WoundTiLS domain is harder:
  - WoundTiLS val (n=20): mDice 0.341, dom acc 65.0%; epithelial 0.323, slough 0.455, granulation 0.396, necrotic 0.189
  - WoundTiLS test (n=21): mDice 0.332, dom acc 66.7%; epithelial 0.368, slough 0.496, granulation 0.465, **necrotic 0.0**
  - DFU test (n=16) unchanged 0.497/68.8%; LUTSeg val unchanged 0.477/56.7% (best checkpoint = resume v2)
  - Next: oversample necrotic images / stronger class weights; use all 5 folds or request full 788.
- **SurgWound auxiliary multi-task model trained** (`scripts/train_surgwound_attrs.py`, MobileNetV3-Small, 18 epochs,
  missing labels ignored in loss; best epoch 10, `runs/surgwound_small_20261222-093722/`):
  - Test (n=137): **mean accuracy 0.791, mean macro-F1 0.517**
  - healing_status acc 0.672 / F1 0.644 · urgency 0.861 / 0.477 · infection_risk 0.832 / 0.579 ·
    exudate_type 0.864 / 0.297 · erythema 0.725 / 0.628 · edema 0.791 / 0.480
  - Caveat: surgical wounds only, class imbalance (urgency emergency/clinic rare), 137 test images; auxiliary research model only.
- **rupeshsah/wound:** audited only (weak/templated labels); not used for training yet.

## More immediate downloads (22 Dec, no permission)
- **`data/raw/kaggle_wound_classification`** — Kaggle `ibrahimfateen/wound-classification`, 2,940 JPG in 10 folders
  (Abrasions 164, Bruises 242, Burns 134, Cut 100, Diabetic Wounds 462, Laceration 122, Normal 200, Pressure Wounds 602,
  Surgical Wounds 420, Venous Wounds 494). License shown as **Unknown** on Kaggle → research/weak auxiliary only; also
  overlaps AZH/UWM wound-type sets.
- **`data/raw/kaggle_dfu_4class`** — Kaggle `khalidsiddiqui2003/dfu-dataset-annotated-into-4-classes`, **MIT**,
  Roboflow-exported DFU Wagner–Meggitt Grades 1–4: train 7,329 imgs, valid 1,414, test 141 (10,064 files). Heavy
  Roboflow augmentation (`*.rf.*` copies) → dedupe/group before use; not tissue masks.
- **`data/raw/kaggle_footulcer`** — Kaggle `adrijadas267/footulcer` (288 MB zip): 1,210 PNG (train 810 with masks,
  validation 200 with masks, test 200 images only) — **binary foot-ulcer segmentation masks** (label = mask PNG).
  Good extra wound-region segmentation data; check license page.
- **`introvoyz041/Foot_Ulcer_Segmentation`** HF repo is empty (README only) — ignored.
- **CO2Wounds-V2** Mendeley is open (CC BY-NC 3.0) but hosts ~2,500 individual files instead of one zip; not downloaded yet
  (could script download if needed).

### Trained on the new Kaggle downloads (22 Dec)
- **Wound-type / healthy-gate classifier** (`scripts/train_wound_type.py`, MobileNetV3-Small, 192px, 5 epochs,
  `runs/kaggle_woundtype_small_20261222-125557/`): 10 classes from `kaggle_wound_classification`
  (train 2,054 / val 439 / test 447, image-level random split).
  **Test accuracy 0.913, macro-F1 0.910**; per-class recall: Normal 1.000, Bruises 0.973, Pressure 0.945,
  Venous 0.920, Burns 0.905, Diabetic 0.900, Laceration 0.895, Cut 0.867, Surgical 0.857, Abrasions 0.808.
  Use: wound-type attribute + out-of-scope/healthy gate. Caveat: license Unknown on Kaggle; image-level split only.
- **Binary wound-region segmentation** (`scripts/train_wound_seg_binary.py`, DeepLabV3 + MobileNetV3-Large, 256px,
  6 epochs, `runs/footulcer_binseg_20261222-130044/`): trained on `kaggle_footulcer` 810 images with masks,
  validated on 200 images: **wound Dice 0.806, IoU 0.675** (Dice/IoU = overlap scores 0–1, 1 = perfect mask match).
  Use: Stage-1 wound crop / wound area % / healthy gate. Test split (200 images) has no masks → cannot score there.
- `kaggle_dfu_4class`: downloaded/audited only (10,064 Roboflow-augmented Wagner Grade 1–4 images; needs dedupe).

## Recommendations / next actions
1. **Integrate WoundTiLS-MG 101 sample** into tissue segmentation training/CV (adds 4-class tissue masks incl. epithelial/necrotic; non-commercial research only). Request full 788 from Zenodo if allowed (CC BY-NC).
2. **Clean Lower Limb dataset**: dedupe wound_main (178 files), threshold masks (>127) + align 224→331, use healthy `Nomal` images as "healthy/no wound" class and binary wound masks for Stage-1 detection/pseudo-labelling.
3. **Parse SurgWound JSON → images + multi-label CSV**; try auxiliary multi-task training for healing/urgency/exudate/infection/erythema/edema; handle missing values with masked loss.
4. **Use rupeshsah/wound carefully** for wound-type/severity auxiliary + text-weak labels after manual spot-check.
5. Still worth fetching later: FUSeg 2021 (1,210 foot ulcer masks), CO2Wounds-V2 (764 leprosy masks), WILLIE splits/weights, Kaggle 2760 wound-seg, AZH wound-type 400/730.
6. All these are research-use; check licenses before redistribution/commercial deployment. WoundTiLS-MG (NC) and SurgWound (SA) have share-alike/non-commercial conditions.


## 23 Dec 2026 follow-up: extra dataset experiments and leakage check
- **rupeshsah/wound rejected (leakage):** all 1,564 images are near-duplicates of the Kaggle wound-classification images (mirrored-aware perceptual hash distance <= 2); 359/1,089 rupesh train images match Kaggle test images. Gate fine-tune reached 97.1% on Kaggle test only by leaking test copies. Current app gate unchanged.
- **Kaggle wound-classification split has internal leakage:** 327/447 test images have mirrored/near duplicates in train (311 at hash distance <= 2). Duplicate-free subset (n=120): current gate 75.0% acc / 0.750 macro-F1; old gate 73.3% / 0.695. Needs grouped-split retraining before quoting accuracy.
- **LowerLimb for wound mask rejected:** base binary mask checkpoint Dice 0.258 on LowerLimb validation wounds vs 0.806 on Kaggle val. Fine-tune on Kaggle+LowerLimb wound images: LowerLimb val Dice 0.258 -> 0.656, but Kaggle val Dice 0.806 -> 0.707; not shipped. Healthy LowerLimb images produced 0% predicted wound pixels with the base model.
- **WoundTiLS-MG** remains in use in tissue training (60 train / 20 val / 21 test).

- **Grouped-split gate retrain (23 Dec 2026):** built 1,455 duplicate groups (mirror + near-duplicate copies; `data/manifests/kaggle_woundtype_grouped_split.csv`): 2,048 train / 434 val / 458 test, no overlap. MobileNetV3-Large 224 px best epoch 12: clean test **78.6% acc / 0.836 macro-F1** (was 75.0% / 0.750 old-model clean subset), group accuracy 90.2%, ulcer recall 92.9%. Bundled as app v2.0.4 (arm64 160.6 MB / arm32 148.2 MB).
