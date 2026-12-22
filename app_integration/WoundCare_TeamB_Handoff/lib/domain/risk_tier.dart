/// The four triage tiers from the project specification.
///
/// The wording users see (titles and next actions) lives in the language
/// files and is PROVISIONAL until approved by the project doctors.
enum RiskTier {
  /// Tier 0 — healthy / healed skin. Routine care; re-check if it changes.
  healthy(0),

  /// Tier 1 — healing / uncomplicated. Keep clean, monitor, follow up if not improving.
  healing(1),

  /// Tier 2 — warning / slow-healing. Visit a clinic, ASHA worker or nurse soon.
  warning(2),

  /// Tier 3 — urgent. Go to hospital now.
  urgent(3);

  const RiskTier(this.level);

  /// Number saved in the database (0–3).
  final int level;

  /// Stable key for the recommended action, saved with each assessment so
  /// the action can be shown in whatever language the user picks later.
  String get actionKey => 'tier_${level}_action';

  static RiskTier fromLevel(int level) => values.firstWhere((t) => t.level == level);

  static RiskTier max(RiskTier a, RiskTier b) => a.level >= b.level ? a : b;
}
