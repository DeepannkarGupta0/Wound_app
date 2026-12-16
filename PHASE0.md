# PHASE0.md — Foundations before any training code

Goal: settle data, labels, evaluation, the train↔serve contract, and the team
split *before* writing model code. Everything here is cheap to change now and
expensive to change later.

Owner: whole team. Status: draft.

---

## 1. Dataset & license audit (do first)

Confirm what each dataset actually contains and that its license allows a
research project. Record findings in a table (dataset, size, labels, skin-tone
diversity, license, usable?).

| Dataset | Gives us | Primary use | License check |
|---|---|---|---|
| DFUC 2020 | Full-foot photos + bounding boxes | Stage 1 detector | Research-only? confirm |
| DFUC 2022 | Pixel segmentation masks | Stage 1 (if we do seg) | confirm |
| DFUC 2021 | Ulcer patches: Control / Infection / Ischemia / Both | Stage 2 classifier | confirm |
| Kaggle DFU | Healthy vs abnormal ulcer patches | Healthy class / augmentation | Kaggle terms |
| Kaggle Pressure Ulcers | Stages I–IV, DTI, unstageable | Pressure-ulcer coverage | Kaggle terms |

Notes:
- Most are **research-use** — fine for this project, not for a commercial app.
- **Skin-tone diversity** is the biggest data gap. Chhattisgarh users are
  predominantly darker skin tones; several public DFU sets skew lighter. Plan to
  collect real photos and stratify evaluation by skin tone.
- Do NOT download/redistribute patient data without following each license.

## 2. Label mapping (Stage 2)

Map source labels into our 4 tiers. Document every mapping decision; this is a
clinical judgment call — get a doctor to confirm.

| Source label | → Tier |
|---|---|
| Healthy/intact skin (Kaggle DFU healthy) | 0 Healthy |
| DFUC-2021 "Control" (uncomplicated) | 1 Healing |
| Slough/mild inflammation (needs review) | 2 Warning |
| DFUC-2021 "Infection" | 3 Urgent |
| DFUC-2021 "Ischemia" | 3 Urgent |
| DFUC-2021 "Both" | 3 Urgent |
| Necrosis/gangrene, pus (visual) | 3 Urgent |

Open questions for the doctor:
- Is "Ischemia" always Tier 3, or can mild ischemia be Tier 2?
- How do we source Tier 2 (Warning) examples — DFUC doesn't have a clean bucket?

## 3. Evaluation protocol

- **Split by patient, never by image.** Image-level splits leak and inflate scores.
- Report **per-class recall**, with **Tier 3 (Urgent) recall as the headline
  metric** (target: > 90–95%, reported with confidence intervals).
- Stratify results by **skin tone** and by **lighting condition**; report gaps.
- Hold out a clinically-reviewed test set (doctor confirms labels).
- Define go/no-go thresholds explicitly before training, e.g.:
  - Tier 3 recall ≥ 0.90 on held-out set
  - Tier 0/1 vs 3 confusion acceptable to the doctor
  - Re-measure after INT8 quantization — reject if Tier 3 recall drops materially.

## 4. Shared preprocessing contract (train = serve)

One frozen module, one version. Both teams call it; do **not** reimplement.

- Color normalization: CLAHE + simple color constancy (deterministic, fixed
  params), applied identically to training and on-device frames.
- Input: RGB, resized to 224×224 for Stage 2; detector input size its own (e.g.
  416×416).
- Crop: Stage 1 box expanded by **15% padding**, then square, then resize.
- Output tensor spec: dtype, layout (NHWC/NCHW), value range — write it down.
- **Version hash** the preprocessing; tag every model with the version it trained
  under. Mismatch = suspect results.

## 5. Stage-to-stage contract

- Stage 1 in: raw camera image (RGB).
- Stage 1 out: padded 224×224 crop + detection confidence.
- Fallback: if confidence < 0.35, prompt retake / use guided center crop.
- Sequential memory: free Stage 1 buffers before running Stage 2.

## 6. Localization plan

- Languages: Hindi + Chhattisgarhi, Devanagari script.
- Extract **all** user-facing strings into one string table from day one; no
  hard-coded text in UI.
- Review Chhattisgarhi phrasing with a native speaker (not machine translation).
- Offline TTS/voice: evaluate a small offline TTS for Hindi; if none fits the
  size budget, ship recorded short audio clips for the fixed result/instruction
  set.
- Keep a glossary of the 4 tiers + actions in plain, non-clinical language.

## 7. Team split (2 × 2), 3 weeks

**Team A — Data & Training**
- Week 1: dataset download + license audit, labeling guidelines, YOLO format
  conversion, baseline detector.
- Week 2: train v1 detector + v1 classifier (teacher → distill).
- Week 3: retrain with real photos added; produce model card + eval report.
- Delivers: `detector.onnx`, `classifier.onnx`, ~100 stratified calibration
  images, preprocessing module + version hash, eval report.

**Team B — Edge & App**
- Week 1: Android app shell (camera, framing guide, blur check, big buttons,
  voice), run pipeline with dummy pretrained models.
- Week 2: INT8 quantize v1 models, integrate 2-stage pipeline, benchmark RAM +
  latency on a real low-end device.
- Week 3: 3-question rule engine, offline SQLite history + healing timeline,
  field test offline, Hindi/Chhattisgarhi strings + voice.

**Shared milestone:** freeze preprocessing module + contracts end of Week 1.

## 8. Ethics / data handling

- Consent script (Hindi/Chhattisgarhi) before any real photo is captured.
- De-identify: crop out faces, tattoos, jewelry, wristbands.
- Encrypted local DB for stored photos.
- Institutional ethics review before real-photo collection begins.

## 9. Open questions

1. Is "Ischemia" always urgent (Tier 3) per the doctors?
2. How do we source clean Tier 2 (Warning) training examples?
3. Which low-end phone model is our benchmark device?
4. Offline TTS: built-in Android TTS enough, or ship audio clips?
5. Do we do detection (boxes) or segmentation masks for Stage 1?
