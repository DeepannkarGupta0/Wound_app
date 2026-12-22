import 'risk_tier.dart';

/// What a "Yes" answer to a question does clinically.
enum ClinicalRule {
  /// "Yes" forces at least Tier 3 (urgent).
  urgentIfYes('urgent_if_yes'),

  /// "Yes" forces at least Tier 2 (warning / slow-healing).
  warningIfYes('warning_if_yes'),

  /// Answer is saved and shown, but does not change the tier.
  recordOnly('record_only');

  const ClinicalRule(this.key);
  final String key;

  static ClinicalRule? fromKey(Object? key) => values.where((r) => r.key == key).firstOrNull;
}

/// Result of combining the image model with the symptom answers.
class TriageDecision {
  const TriageDecision({required this.finalTier, required this.imageTier, required this.symptomOverride});

  /// The tier shown to the patient.
  final RiskTier finalTier;

  /// What the image model alone suggested.
  final RiskTier imageTier;

  /// True when a symptom rule raised the tier above the image result.
  final bool symptomOverride;
}

/// The medical safety-rule layer.
///
/// Deliberately separate from the UI, the question text and the AI model,
/// so none of them can skip or weaken it. The key rule from the project
/// specification:
///
///   Urgent symptom answers OVERRIDE a reassuring image result and force at
///   least Tier 3. A low-risk image prediction can never lower the tier set
///   by a symptom rule.
///
/// ⚠ PROVISIONAL — [approvedRules] must be confirmed by the project doctors.
/// Change it only with their written approval AND update the tests in
/// test/domain_test.dart. The question JSON is rejected if it disagrees.
abstract final class SafetyRules {
  /// Question ID → rule. Diabetes/numbness = Yes raises the tier to at least
  /// Tier 2 (warning / slow-healing) as decided on 22 Dec 2026.
  static const Map<String, ClinicalRule> approvedRules = {
    'heat_or_swelling': ClinicalRule.urgentIfYes,
    'pus_odour_fever': ClinicalRule.urgentIfYes,
    'diabetes_or_numbness': ClinicalRule.warningIfYes,
  };

  /// [requiredQuestionIds]: every one must be answered, or triage refuses.
  static TriageDecision decide({
    required RiskTier imageTier,
    required Map<String, bool> answers,
    required Iterable<String> requiredQuestionIds,
  }) {
    for (final id in requiredQuestionIds) {
      if (!answers.containsKey(id)) {
        throw ArgumentError('Question "$id" must be answered before triage.');
      }
    }

    var floor = RiskTier.healthy;
    for (final entry in answers.entries) {
      if (!entry.value) continue;
      switch (approvedRules[entry.key]) {
        case ClinicalRule.urgentIfYes:
          floor = RiskTier.max(floor, RiskTier.urgent);
        case ClinicalRule.warningIfYes:
          floor = RiskTier.max(floor, RiskTier.warning);
        case ClinicalRule.recordOnly:
        case null:
          break;
      }
    }

    final finalTier = RiskTier.max(imageTier, floor);
    return TriageDecision(finalTier: finalTier, imageTier: imageTier, symptomOverride: finalTier != imageTier);
  }
}
