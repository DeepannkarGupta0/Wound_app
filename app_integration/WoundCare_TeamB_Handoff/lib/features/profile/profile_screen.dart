import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/layout.dart';
import '../../domain/patient_id.dart';
import '../../domain/person_text.dart';
import '../onboarding/registration_screens.dart';
import 'about_screen.dart';
import 'privacy_screen.dart';
import 'trash_screen.dart';
import 'voice_settings_screen.dart';

/// Profile tab: patient details, edit, language, voice, trash, privacy, about.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  void _open(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    final patient = context.session.patient!;

    Widget detail(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.inkMuted)),
          ),
          Expanded(child: Text(value, style: theme.textTheme.titleMedium)),
        ],
      ),
    );

    Widget setting(IconData icon, String title, VoidCallback onTap, {String? subtitle}) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      minTileHeight: 60,
      onTap: onTap,
    );

    return ScreenBody(
      children: [
        ScreenHeader(title: s.profileTitle, voice: (s) => s.profileVoice),
        AppCard(
          child: Column(
            children: [
              detail(s.nameLabel, patient.name),
              detail(s.patientIdLabel, PatientId.format(patient.patientNumber)),
              detail(s.ageLabel, '${patient.age}'),
              detail(s.villageLabel, patient.village),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SecondaryButton(
          label: s.editProfile,
          icon: Icons.edit_outlined,
          onPressed: () => _open(context, const EditProfileScreen()),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              setting(
                Icons.translate_rounded,
                s.changeLanguage,
                () => showLanguagePicker(context),
                subtitle: context.language.nativeName,
              ),
              const Divider(),
              setting(
                Icons.record_voice_over_outlined,
                s.voiceSettingsTitle,
                () => _open(context, const VoiceSettingsScreen()),
              ),
              const Divider(),
              setting(Icons.delete_outline_rounded, s.trashBin, () => _open(context, const TrashScreen())),
              const Divider(),
              setting(Icons.lock_outline_rounded, s.privacy, () => _open(context, const PrivacyScreen())),
              const Divider(),
              setting(Icons.info_outline_rounded, s.aboutApp, () => _open(context, const AboutScreen())),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        // Close these records on this phone (they stay saved) and go back
        // to the Welcome screen — e.g. when a family shares one phone.
        Center(
          child: TextButton.icon(
            icon: const Icon(Icons.switch_account_outlined),
            label: Text(s.switchPatient),
            onPressed: () async {
              final session = context.sessionNoListen;
              final ok = await confirmAction(context, message: s.confirmSwitchPatient, confirmLabel: s.switchPatient);
              if (ok) await session.switchPatient();
            },
          ),
        ),
      ],
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _age;
  late final TextEditingController _village;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = context.sessionNoListen.patient!;
    _name = TextEditingController(text: p.name);
    _age = TextEditingController(text: '${p.age}');
    _village = TextEditingController(text: p.village);
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _village.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final s = context.strings;
    final session = context.sessionNoListen;
    setState(() => _saving = true);
    try {
      final updated = await context.services.patients.update(
        session.patient!.copyWith(
          name: PersonText.clean(_name.text),
          age: PatientDetailsForm.parseAge(_age.text),
          village: PersonText.clean(_village.text),
        ),
      );
      session.dataChanged(updatedPatient: updated);
      if (!mounted) return;
      showMessage(context, s.profileSaved);
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMessage(context, s.somethingWentWrong);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Scaffold(
      appBar: AppBar(title: Text(s.editProfile)),
      body: SafeArea(
        child: ScreenBody(
          bottom: PrimaryButton(label: s.saveProfile, icon: Icons.save_outlined, onPressed: _saving ? null : _save),
          children: [
            const SizedBox(height: AppSpacing.sm),
            PatientDetailsForm(formKey: _formKey, name: _name, age: _age, village: _village),
          ],
        ),
      ),
    );
  }
}
