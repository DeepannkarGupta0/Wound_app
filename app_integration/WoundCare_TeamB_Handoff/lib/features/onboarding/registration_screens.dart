import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/layout.dart';
import '../../core/widgets/notices.dart';
import '../../core/widgets/speaker_button.dart';
import '../../data/models.dart';
import '../../domain/patient_id.dart';
import '../../domain/person_text.dart';
import 'open_patient.dart';

/// Details typed on the registration form, kept in memory until consent.
class RegistrationDraft {
  const RegistrationDraft({required this.name, required this.age, required this.village});

  final String name;
  final int age;
  final String village;
}

/// Shared form for name / age / village. Also used by Edit profile.
class PatientDetailsForm extends StatelessWidget {
  const PatientDetailsForm({
    super.key,
    required this.formKey,
    required this.name,
    required this.age,
    required this.village,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController name;
  final TextEditingController age;
  final TextEditingController village;

  static int? parseAge(String text) {
    final value = int.tryParse(text.trim());
    return (value == null || value < 0 || value > 120) ? null : value;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    InputDecoration deco(String label) =>
        InputDecoration(labelText: label, filled: true, fillColor: AppColors.white, border: const OutlineInputBorder());
    return Form(
      key: formKey,
      child: Column(
        children: [
          _PersonTextField(
            controller: name,
            decoration: deco(s.nameLabel),
            textInputAction: TextInputAction.next,
            requiredMessage: s.nameRequired,
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: age,
            decoration: deco(s.ageLabel),
            style: Theme.of(context).textTheme.bodyLarge,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            textInputAction: TextInputAction.next,
            validator: (v) => parseAge(v ?? '') == null ? s.ageInvalid : null,
          ),
          const SizedBox(height: AppSpacing.md),
          _PersonTextField(
            controller: village,
            decoration: deco(s.villageLabel),
            textInputAction: TextInputAction.done,
            requiredMessage: s.villageRequired,
          ),
        ],
      ),
    );
  }
}

/// Name or village field: letters and single spaces only, for typed and
/// pasted text. Shows a message as soon as a character is refused.
class _PersonTextField extends StatefulWidget {
  const _PersonTextField({
    required this.controller,
    required this.decoration,
    required this.textInputAction,
    required this.requiredMessage,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final TextInputAction textInputAction;
  final String requiredMessage;

  @override
  State<_PersonTextField> createState() => _PersonTextFieldState();
}

class _PersonTextFieldState extends State<_PersonTextField> {
  bool _refused = false;

  late final _formatter = PersonTextInputFormatter(
    onChecked: (rejected) {
      if (rejected != _refused) setState(() => _refused = rejected);
    },
  );

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return TextFormField(
      controller: widget.controller,
      decoration: _refused ? widget.decoration.copyWith(errorText: s.lettersOnly, errorMaxLines: 3) : widget.decoration,
      style: Theme.of(context).textTheme.bodyLarge,
      textCapitalization: TextCapitalization.words,
      textInputAction: widget.textInputAction,
      inputFormatters: [_formatter],
      validator: (v) {
        final text = PersonText.clean(v ?? '');
        if (text.isEmpty) return widget.requiredMessage;
        return PersonText.isValid(text) ? null : s.lettersOnly;
      },
    );
  }
}

/// Step 1 of registration: name, age, village.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _village = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _village.dispose();
    super.dispose();
  }

  void _continue() {
    if (!_formKey.currentState!.validate()) return;
    final draft = RegistrationDraft(
      name: PersonText.clean(_name.text),
      age: PatientDetailsForm.parseAge(_age.text)!,
      village: PersonText.clean(_village.text),
    );
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ConsentScreen(draft: draft)));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Scaffold(
      appBar: AppBar(actions: const [LanguageButton()]),
      body: SafeArea(
        child: ScreenBody(
          bottom: PrimaryButton(label: s.continueLabel, icon: Icons.arrow_forward_rounded, onPressed: _continue),
          children: [
            ScreenHeader(title: s.registerTitle, subtitle: s.registerIntro, voice: (s) => s.registerVoice),
            PatientDetailsForm(formKey: _formKey, name: _name, age: _age, village: _village),
          ],
        ),
      ),
    );
  }
}

/// Step 2: plain-language consent and privacy. Nothing is saved until the
/// user agrees here.
class ConsentScreen extends StatefulWidget {
  const ConsentScreen({super.key, required this.draft});

  final RegistrationDraft draft;

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  bool _saving = false;

  Future<void> _agree() async {
    setState(() => _saving = true);
    try {
      final patient = await context.services.patients.register(
        name: widget.draft.name,
        age: widget.draft.age,
        village: widget.draft.village,
        language: context.language,
      );
      if (!mounted) return;
      // Replace the form pages so "back" cannot register the patient twice.
      await Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute<void>(builder: (_) => PatientIdScreen(patient: patient)),
        (route) => route.isFirst,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, context.strings.somethingWentWrong);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    final icons = [
      Icons.photo_camera_outlined,
      Icons.medical_information_outlined,
      Icons.lock_outline_rounded,
      Icons.badge_outlined,
      Icons.delete_outline_rounded,
    ];
    return Scaffold(
      appBar: AppBar(actions: const [LanguageButton()]),
      body: SafeArea(
        child: ScreenBody(
          bottom: PrimaryButton(label: s.consentAgree, icon: Icons.check_rounded, onPressed: _saving ? null : _agree),
          children: [
            ScreenHeader(title: s.consentTitle, voice: (s) => s.consentVoice),
            for (var i = 0; i < s.consentPoints.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icons[i], color: AppColors.forestGreen, size: 28),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: Text(s.consentPoints[i], style: theme.textTheme.bodyLarge)),
                  ],
                ),
              ),
            const DisclaimerNote(),
          ],
        ),
      ),
    );
  }
}

/// Step 3: show the new Patient ID clearly and ask the user to write it down.
class PatientIdScreen extends StatelessWidget {
  const PatientIdScreen({super.key, required this.patient});

  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    final id = patient.patientNumber;
    return PopScope(
      canPop: false, // the record is already saved; only "Go to home" leaves
      child: Scaffold(
        body: SafeArea(
          child: ScreenBody(
            bottom: PrimaryButton(
              label: s.goToHome,
              icon: Icons.home_rounded,
              onPressed: () {
                // Explain how to use the app, by voice, on first arrival.
                // Started before leaving this page, while its context is valid.
                if (context.voiceSettings.enabled) {
                  SpeakerButton.speak(context, (s) => s.homeVoice);
                }
                openPatientRecords(context, patient);
              },
            ),
            children: [
              ScreenHeader(
                title: s.yourPatientId,
                voice: (s) => '${s.yourPatientId}: ${PatientId.forSpeech(id)}. ${s.patientIdWriteDown}',
              ),
              AppCard(
                color: AppColors.paleGreen,
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl, horizontal: AppSpacing.md),
                child: Column(
                  children: [
                    Text(s.patientIdLabel, style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.sm),
                    FittedBox(
                      child: SelectableText(
                        PatientId.format(id),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontSize: 40,
                          letterSpacing: 3,
                          color: AppColors.forestGreen,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.edit_note_rounded, size: 32, color: AppColors.forestGreen),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: Text(s.patientIdWriteDown, style: theme.textTheme.bodyLarge)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
