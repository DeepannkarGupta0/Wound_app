# TWA → patient labels — DRAFT rule table (needs doctor sign-off)

> **UPDATE 22 Dec 2026 — patient labels changed to 2 (confirmed by team/doctor message):**
> "The label classification is usually for doctors. For patients we just need 2 labels: **Recovering / Not Recovering**."
> - Patient-facing label only: **Recovering** or **Not Recovering**.
> - Detailed medical/TWA findings remain internal (for doctors, saved in history).
> - Action/remark is separate: red-flag cases get an explicit **"Go to hospital now"** remark with the
>   **Not Recovering** label; warning cases get **"Visit clinic / ASHA soon"**; healing cases get routine advice.
> - Mapping from risk tiers (updated 22 Dec, second confirmation):
>   **Tier 0 (healthy/healed) + Tier 1 (healing) + Tier 2 (warning/slow-healing) → Recovering**
>   (slow-healing counts as Recovering for now — to be verified later by actual doctors);
>   **Tier 3 (urgent) → Not Recovering + remark "Go to hospital now"**.
>   Tier 2 can still show its clinic-visit advice as a remark under the Recovering label.
> - Diabetes/numbness = Yes → minimum Tier 2 (slow-healing) → **Recovering** label with the
>   "Visit clinic / ASHA soon" remark (Tier 2 counts as Recovering for now; doctor review pending).
> - The 4-tier detail below is kept as internal clinical logic only.

Status: **DRAFT v0.2 (22 Dec 2026)** — for Dr. Shreya / Dr. Gajanan review. Not clinical advice.
Purpose: the model predicts **medical/TWA findings**; the app shows the patient one of **four simple labels**:

| Patient label | Plain meaning | Intended action shown to patient |
|---|---|---|
| **Healed** | Wound is closed / fully covered with new skin | Routine care; protect new skin; re-check if it changes |
| **Healing** | Open wound but looks like it is improving normally | Keep clean, protect, follow care advice, monitor; follow-up if not improving |
| **Not healing** | Open wound that is not improving / warning signs | Visit clinic / ASHA / nurse soon |
| **Go to hospital** | Danger signs | Go to hospital now |

## Model inputs available now (wound bed only)
From `twa_tissue_seg_v1` and `twa_attrs_v1`:
- Tissue %: **necrotic, slough, granulation, epithelialising** (from segmentation probabilities over wound area)
- **Exudate amount**: dry/no_exudate, scant, minimal, moderate, copious
- **Exudate type**: sanguineous, serous, serosanguinous, purulent
- **Infection** label: infected / not_infected / unclear (WoundcareVQA categories)
- **Wound thickness/stage**: stage_I..IV, unstageable, not_applicable
- **Wound type**: pressure / arterial / venous / surgical / diabetic / traumatic / atypical / unknown

## Not predicted by model yet (need app checklist / manual tick boxes)
- Wound edge: maceration, dehydration, undermining, rolled edges
- Periwound skin: maceration, excoriation, dry skin, hyperkeratosis, callus, eczema
- Wound size/length/width/depth (cm), location, progress (first visit / improving / static / deteriorating)
- Pain, warmth, odour, fever, spreading redness (3 yes/no symptom questions)

These come from the TWA sheets the doctors gave — the app can ask the patient/clinician or leave blank.
Never fabricate them from tissue masks.

## Draft decision logic (to be confirmed)

### 1) Go to hospital — ANY of these (urgent / red flags)
- Urgent symptom answer: new/increasing pain, spreading redness, marked swelling/warmth, pus/odour/fever
  (old hard safety rule: any urgent symptom answer forces urgent regardless of image).
- Exudate type **purulent** (yellow/green/brown thick) OR infected label + any spreading/systemic sign
  (fever, wound breakdown, cellulitis, malaise, lymphangitis, raised WBC).
- Large **necrotic** area (e.g. > 10–15% of wound bed — threshold to confirm) or wet gangrene.
- Deep wound with exposed **bone / tendon** (thickness stage_IV) or unstageable with spreading infection.
- Severe ischaemia signs (black dry necrotic digit/foot, cold pale foot, rest pain) — clinician input.

### 2) Healed — ALL of these
- No open wound: tissue is **epithelialising ~100%** (or wound area ≈ 0 on follow-up); no slough/necrosis/granulation.
- No exudate (dry), infection = not_infected, no urgent signs.

### 3) Not healing — ANY of these (no hospital red flags)
- High **slough** (e.g. > 30–50% of wound bed) or any **necrotic** tissue below hospital threshold (e.g. 1–10%).
- Exudate **moderate/copious** or type **sanguineous**? (confirm) / repeated bleeding.
- Infection label **infected** without spreading/systemic signs (local infection: pain, erythema, oedema,
  warmth, increased exudate, delayed healing, friable bleeding granulation, malodour, pocketing).
- Progress **static or deteriorating** after 2–4 weeks, or wound larger/deeper than before.
- Wound edge/periwound problem ticked: undermining, rolled edges, maceration, hyperkeratosis/callus, etc.

### 4) Healing — ALL of these
- Mostly **granulation** and/or **epithelialising** tissue; slough low (< ~10–20%), necrotic 0%.
- Exudate none/scant/minimal, serous/serosanguinous (not purulent).
- Infection = not_infected/unclear without local infection signs.
- Progress **improving** (smaller/cleaner) or first visit with no warning signs.

## Questions for doctors (please correct)
1. Exact thresholds for necrotic % and slough % that should trigger "Not healing" vs "Go to hospital"?
2. Is **local infection** (infected label without spreading signs) "Not healing — clinic soon" or "Go to hospital"?
   What about **purulent discharge** alone?
3. Dry black eschar on heel vs wet necrosis — different labels? How should app handle "can't tell"?
4. What defines **Healed** from a photo — fully closed / pink-white epithelium only, or do you require clinician confirmation?
5. How many weeks without improvement = "Not healing"? 2 weeks or 4 weeks?
6. For diabetes/numbness question: automatic "Not healing" floor or ignored? (Old rule forced urgent — too many false alarms.)
7. Should "Not healing" say "visit clinic soon" only, or also include home-care tips?
8. If model confidence is low or photo is blurry/not a wound → what label should app show? ("Retake photo / ask health worker")
