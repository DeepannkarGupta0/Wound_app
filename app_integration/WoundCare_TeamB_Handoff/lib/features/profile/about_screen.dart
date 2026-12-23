import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/layout.dart';
import '../../core/widgets/notices.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  /// Must match `version:` in pubspec.yaml (name+build). A test enforces it.
  static const appVersion = '2.0.3';
  static const appBuild = 5;

  /// People who designed and developed this application.
  /// (Dataset acknowledgements are added only after names, authors and
  /// licences are verified — see docs/DECISIONS.md.)
  static const developers = ['Aradhy Dwivedi', 'Sakshi Patel'];

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    final model = context.services.model;

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
          Text(value, style: theme.textTheme.titleMedium),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(s.aboutApp)),
      body: SafeArea(
        child: ScreenBody(
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(color: AppColors.paleGreen, shape: BoxShape.circle),
                  child: const Icon(Icons.healing_rounded, color: AppColors.forestGreen, size: 30),
                ),
                const SizedBox(width: AppSpacing.md),
                Text(s.appName, style: theme.textTheme.headlineSmall),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(s.aboutBody, style: theme.textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.lg),
            row(s.applicationLabel, s.appName),
            row(s.projectTitleLabel, s.projectTitle),
            row(s.versionLabel, '$appVersion ($appBuild)'),
            row(s.modelLabel, model.isDemo ? s.modelDemo : model.modelVersion),
            const Divider(),
            const SizedBox(height: AppSpacing.md),
            Text(s.designedBy, style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
            const SizedBox(height: AppSpacing.xs),
            for (final name in developers)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(name, style: theme.textTheme.titleLarge),
              ),
            const SizedBox(height: AppSpacing.sm),
            Text(s.modelTeamNote, style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
            const SizedBox(height: AppSpacing.lg),
            const DisclaimerNote(),
          ],
        ),
      ),
    );
  }
}
