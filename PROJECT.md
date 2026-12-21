# PROJECT.md — Wound App

Offline-first Android app that helps people at home in rural India (focus:
Chhattisgarh) understand whether a wound/ulcer is healing normally, needs a
clinic visit soon, or needs urgent medical attention.

This is a **research / winter-internship project**, not a commercial product.
It is **decision-support / triage**, not diagnosis.

---

## 1. Users & context

- **Who holds the phone:** an individual or family member at home — *not* a
  trained health worker. Assume low literacy and limited medical knowledge.
- **Where:** rural Chhattisgarh, unreliable or no connectivity. Must work 100%
  offline.
- **Devices:** low-end Android phones common in rural India (~₹10k class:
  ~2–4 GB RAM, mid-range/entry chipsets, Android 9–12). Must stay tiny and fast.
- **Languages:** **Hindi** and **Chhattisgarhi** (both Devanagari). Because many
  users cannot read comfortably, **offline voice guidance is a first-class
  requirement**, not an add-on.

## 2. Product principles

1. **Offline only.** No network calls at inference or runtime. Models ship in the
   app.
2. **Voice + icon first, text second.** Speak the result and instructions; keep
   on-screen text simple and large.
3. **Conservative triage.** When unsure, err toward "see a doctor." Missing a
   dangerous wound is far worse than a false alarm.
4. **Never diagnose.** Output is a risk tier + clear next action, not a disease
   name.
5. **Extensible.** Built for ulcers first (diabetic foot + pressure ulcers), with
   room for other wound types later.

## 3. Scope

**v1 (in scope)**
- Ulcers: diabetic foot ulcers (DFU) and pressure ulcers.
- One photo + 3 yes/no symptom questions → triage tier + recommended action.
- Offline history: save timestamped photos + tier over time (day-to-day healing
  trend), stored locally.
- Hindi + Chhattisgarhi UI with voice.

**Out of scope (v1)**
- Burns, cuts, surgical wounds (architecture should allow later).
- Any diagnosis, prescription, or treatment advice.
- Cloud sync, accounts, analytics, social features.
- iOS, Raspberry Pi, microcontrollers.

## 4. Triage output (4 tiers)

| Tier | Meaning | Action shown to user |
|---|---|---|
| 0 | Healthy / healed skin | Routine care; re-check if it changes |
| 1 | Healing / uncomplicated | Keep clean, monitor, follow-up if not improving |
| 2 | Warning / slow-healing | Visit a clinic/ASHA/nurse soon |
| 3 | Urgent | Go to hospital now |

The photo prediction is **combined with 3 offline symptom questions** (heat/new
swelling, pus/odor/fever, diabetes/numbness). Any urgent symptom answer forces
at least Tier 3 regardless of the image — this is a hard safety rule.

## 5. Technical constraints

| Constraint | Target |
|---|---|
| Total model size | ~~< 20 MB~~ → **app download budget 100–200 MB (team decision 22 Dec 2026, TWA phase)** |
| Peak RAM (app inference) | < 120 MB |
| Inference latency | < 150 ms/photo on target class |
| Connectivity | none required |
| Min Android | TBD (assume Android 9+) |

Pipeline: **Stage 1** detect + crop wound (YOLO11n/YOLOv8n, 15% padded box) →
**Stage 2** classify tissue status (MobileNetV3 / EfficientNet-B0, distilled from
a heavier teacher, INT8). Preprocessing (CLAHE / color constancy) is a **single
shared, versioned module** used identically in training and on-device.

## 6. Team

- 4 people, 2 teams of 2 (see `PHASE0.md` for the split).
- Doctors available on board for labeling and validation.
- Training on free Colab/Kaggle GPU (teacher model), not local GPU.
- Android/ML experience to be built up as we go.

## 7. Safety, ethics, regulation

- Keep all language non-diagnostic; show a clear "this is not a medical
  diagnosis" notice at onboarding and on every result.
- Real patient photos are sensitive personal data: need consent, de-identification
  (no faces/tattoos/ID bands), secure local storage, and the host institution's
  ethics review before collecting.
- For a research project, dataset research licenses are acceptable — but verify
  each dataset's terms before use (see `PHASE0.md`).

## 8. Docs

- `PHASE0.md` — dataset/license audit, label mapping, evaluation protocol, shared
  preprocessing contract, 3-week team plan, localization plan.
