import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_language.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/layout.dart';
import '../../core/widgets/speaker_button.dart';
import 'registration_screens.dart';
import 'returning_patient_screen.dart';

/// First launch only: choose the app language.
class LanguageSelectScreen extends StatelessWidget {
  const LanguageSelectScreen({super.key, required this.onConfirmed});

  final VoidCallback onConfirmed;

  @override
  Widget build(BuildContext context) {
    final controller = LanguageScope.of(context);
    final s = context.strings;
    return Scaffold(
      body: SafeArea(
        child: ScreenBody(
          bottom: PrimaryButton(label: s.continueLabel, icon: Icons.arrow_forward_rounded, onPressed: onConfirmed),
          children: [
            const SizedBox(height: AppSpacing.md),
            const Center(child: _AppMark()),
            const SizedBox(height: AppSpacing.md),
            ScreenHeader(title: s.chooseLanguage, voice: (s) => s.chooseLanguage),
            for (final language in AppLanguage.values) ...[
              LanguageOption(
                language: language,
                selected: controller.value == language,
                onTap: () => controller.setLanguage(language),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ),
      ),
    );
  }
}

/// Start screen: New patient or Already registered. No login, no password.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ScreenBody(
          children: [
            const Row(mainAxisAlignment: MainAxisAlignment.end, children: [LanguageButton()]),
            const SizedBox(height: AppSpacing.lg),
            const Center(child: _AppMark()),
            const SizedBox(height: AppSpacing.lg),
            Text(s.welcomeTitle, textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(
              s.welcomeSubtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.inkMuted),
            ),
            const SizedBox(height: AppSpacing.md),
            Center(child: SpeakerButton(text: (s) => s.welcomeVoice)),
            const SizedBox(height: AppSpacing.xl),
            PrimaryButton(
              label: s.newPatient,
              icon: Icons.person_add_alt_1_rounded,
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RegisterScreen())),
            ),
            const SizedBox(height: AppSpacing.md),
            SecondaryButton(
              label: s.alreadyRegistered,
              icon: Icons.badge_outlined,
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ReturningPatientScreen())),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 96,
    height: 96,
    decoration: const BoxDecoration(color: AppColors.paleGreen, shape: BoxShape.circle),
    child: const Icon(Icons.healing_rounded, size: 52, color: AppColors.forestGreen),
  );
}
