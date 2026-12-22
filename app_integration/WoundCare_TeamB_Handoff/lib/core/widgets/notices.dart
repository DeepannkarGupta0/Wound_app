import 'package:material_ui/material_ui.dart';

import '../../domain/risk_tier.dart';
import '../l10n/language_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// The medical disclaimer required on onboarding and every result screen.
class DisclaimerNote extends StatelessWidget {
  const DisclaimerNote({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, color: AppColors.forestGreen),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(context.strings.disclaimer, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

/// Unmissable label shown whenever a result comes from the DEMO model.
class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(color: AppColors.warningAmber, borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
    child: Row(
      children: [
        const Icon(Icons.science_outlined, color: AppColors.ink),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            context.strings.demoBanner,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.ink),
          ),
        ),
      ],
    ),
  );
}

/// Colours and icon for each triage tier. Red is used ONLY for urgent.
({Color background, Color foreground, IconData icon}) tierStyle(RiskTier tier) => switch (tier) {
  RiskTier.healthy => (
    background: AppColors.paleGreen,
    foreground: AppColors.forestGreen,
    icon: Icons.check_circle_outline_rounded,
  ),
  RiskTier.healing => (background: AppColors.softGreen, foreground: AppColors.forestGreen, icon: Icons.healing_rounded),
  RiskTier.warning => (
    background: AppColors.warningAmber,
    foreground: AppColors.ink,
    icon: Icons.warning_amber_rounded,
  ),
  RiskTier.urgent => (background: AppColors.alertRed, foreground: AppColors.white, icon: Icons.local_hospital_rounded),
};

/// Small "DEMO" tag. Shown next to EVERY tier that came from the DEMO model,
/// wherever it appears, so a DEMO result is never mistaken for a real one.
class DemoTag extends StatelessWidget {
  const DemoTag({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs + 2),
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.warningAmber, width: 1.5),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text('DEMO', style: Theme.of(context).textTheme.labelMedium),
  );
}

/// Small coloured label with the tier name, used in lists.
/// [demo] adds the DEMO tag — pass the result's DEMO flag everywhere.
class TierBadge extends StatelessWidget {
  const TierBadge({super.key, required this.tier, required this.demo});

  final RiskTier tier;
  final bool demo;

  @override
  Widget build(BuildContext context) {
    if (!demo) return _badge(context);
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [_badge(context), const DemoTag()],
    );
  }

  Widget _badge(BuildContext context) {
    final style = tierStyle(tier);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm + 2, vertical: AppSpacing.xs + 2),
      decoration: BoxDecoration(color: style.background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 18, color: style.foreground),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              context.strings.tierTitle(tier),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: style.foreground),
            ),
          ),
        ],
      ),
    );
  }
}
