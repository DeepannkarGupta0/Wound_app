import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/layout.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  Future<void> _deleteAll(BuildContext context) async {
    final s = context.strings;
    final ok = await confirmAction(context, message: s.confirmDeleteAll, confirmLabel: s.deleteForever, danger: true);
    if (!ok || !context.mounted) return;
    final session = context.sessionNoListen;
    final navigator = Navigator.of(context);
    await context.services.patients.deleteForever(session.patient!);
    navigator.popUntil((route) => route.isFirst);
    session.patientDeleted(); // back to the Welcome screen
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    final points = [
      (Icons.lock_outline_rounded, s.consentPoint3),
      (Icons.badge_outlined, s.consentPoint4),
      (Icons.phonelink_lock_outlined, s.idIsNotPassword),
      (Icons.visibility_off_outlined, s.cameraPrivacyTip),
      (Icons.medical_information_outlined, s.consentPoint2),
      (Icons.delete_outline_rounded, s.consentPoint5),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.privacy)),
      body: SafeArea(
        child: ScreenBody(
          children: [
            ScreenHeader(
              title: s.privacy,
              voice: (s) => [
                s.consentPoint3,
                s.consentPoint4,
                s.idIsNotPassword,
                s.cameraPrivacyTip,
                s.consentPoint2,
                s.consentPoint5,
              ].join(' '),
            ),
            for (final (icon, text) in points)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: AppColors.forestGreen, size: 28),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: s.deleteAllData,
              icon: Icons.delete_forever_outlined,
              danger: true,
              onPressed: () => _deleteAll(context),
            ),
          ],
        ),
      ),
    );
  }
}
