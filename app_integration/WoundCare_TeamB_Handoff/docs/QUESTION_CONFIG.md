# Symptom question configuration

Questions are clinical content, kept apart from the screen code in
`lib/features/assessment/data/questions/`.

| File | Role |
|---|---|
| `woundcare_symptoms_v1.json` | The active question set (version `1.0.0-draft`) |
| `question_set.dart` | Model, loader and validator |

## Format

```json
{
  "id": "woundcare_symptoms",
  "version": "1.0.0-draft",
  "status": "draft_pending_doctor_approval",
  "questions": [
    {
      "id": "heat_or_swelling",          // stable ID, saved with answers
      "order": 1,                         // display order (unique)
      "type": "yes_no",                   // only type supported today
      "required": true,
      "clinical_rule": "urgent_if_yes",   // must match SafetyRules
      "text": { "en": "...", "hi": "...", "hi-Latn": "...", "hne": "..." }
    }
  ]
}
```

## Approval status (enforced in code, v2.0.1)

| `status` | Allowed in DEMO checks | Allowed in clinical checks |
|---|---|---|
| `draft_pending_doctor_approval` (shipped today) | Yes — shown as "DEMO testing — these questions are drafts" | **No** — the questions screen shows a blocked message and `AssessmentService` throws `ClinicalUseBlocked` before any model call or save |
| `doctor_approved` | Yes | Yes |

A "clinical check" is any check made with a non-DEMO model
(`WoundModelService.isDemo == false`). `doctor_approved` **must** include a
written approval record, otherwise the file is rejected:

```json
"status": "doctor_approved",
"approval": { "approved_by": "Dr. Name, Department", "approved_on": "YYYY-MM-DD" }
```

Only the project doctors may authorise changing `status`. Tests:
`domain_test.dart` (status parsing) and `repository_test.dart` /
`widget_test.dart` ("CLINICAL model + DRAFT questions is blocked").

## Validation (the file is rejected if any fails)

- `id`, `version`, non-empty `questions`
- `status` is one of the two values above; `doctor_approved` has `approval.approved_by` and `approval.approved_on`
- unique question IDs and unique integer `order`
- known `type`
- text present for all four languages
- `clinical_rule` equals the rule in `SafetyRules.approvedRules` for that ID
- every approved urgent question is present

If the file is rejected, the app still opens but **wound checks are
blocked** with an explanation — a check never runs with half the questions.

## Changing questions (needs doctor approval)

1. Copy the file to `woundcare_symptoms_v2.json`, change `version`
   (keep `status` as draft until the doctors sign off; then set
   `doctor_approved` and fill in `approval`).
2. Wording changes only: edit `text`. Keep IDs.
3. New meaning = new ID (never reuse an old ID).
4. A different clinical effect: change `SafetyRules.approvedRules` **with
   written doctor approval**, update `test/domain_test.dart`, then the JSON.
5. Point `QuestionSetLoader.activeAsset` at the new file.
6. Run `flutter test`.

Every assessment stores `question_set_id`, `question_set_version` and the
answers by question ID, so old reports stay readable.
