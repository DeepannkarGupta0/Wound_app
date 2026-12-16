# Doctor review pack — provisional mappings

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
