import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/layout.dart';
import '../../core/widgets/speaker_button.dart';

/// Audio assistance settings: listen buttons on/off, slower speech, sample.
class VoiceSettingsScreen extends StatelessWidget {
  const VoiceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final settings = context.voiceSettings;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.voiceSettingsTitle)),
      body: SafeArea(
        child: ScreenBody(
          children: [
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    title: Text(s.voiceOn, style: theme.textTheme.titleMedium),
                    value: settings.enabled,
                    onChanged: settings.setEnabled,
                  ),
                  const Divider(),
                  SwitchListTile(
                    title: Text(s.voiceSlow, style: theme.textTheme.titleMedium),
                    value: settings.slow,
                    onChanged: settings.setSlow,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SecondaryButton(
              label: s.voicePlaySample,
              icon: Icons.play_arrow_rounded,
              // Uses the same honest feedback as every Listen button.
              onPressed: () => SpeakerButton.speak(context, (s) => s.welcomeSubtitle),
            ),
          ],
        ),
      ),
    );
  }
}
