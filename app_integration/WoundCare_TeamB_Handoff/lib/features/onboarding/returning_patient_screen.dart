import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/layout.dart';
import '../../domain/patient_id.dart';
import 'open_patient.dart';
import 'registration_screens.dart';

/// "Already registered": type the numeric Patient ID to open the records
/// saved on this phone. The language can be changed from the top bar.
class ReturningPatientScreen extends StatefulWidget {
  const ReturningPatientScreen({super.key});

  @override
  State<ReturningPatientScreen> createState() => _ReturningPatientScreenState();
}

enum _LookupState { idle, searching, invalid, notFound }

class _ReturningPatientScreenState extends State<ReturningPatientScreen> {
  final _controller = TextEditingController();
  _LookupState _state = _LookupState.idle;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final id = PatientId.normalise(_controller.text);
    if (!PatientId.isValid(id)) {
      setState(() => _state = _LookupState.invalid);
      return;
    }
    setState(() => _state = _LookupState.searching);
    try {
      final patient = await context.services.patients.findByNumber(id);
      if (!mounted) return;
      if (patient == null) {
        setState(() => _state = _LookupState.notFound);
      } else {
        await openPatientRecords(context, patient);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _state = _LookupState.idle);
      showMessage(context, context.strings.somethingWentWrong);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(actions: const [LanguageButton()]),
      body: SafeArea(
        child: ScreenBody(
          bottom: PrimaryButton(
            label: s.findRecord,
            icon: Icons.folder_open_rounded,
            onPressed: _state == _LookupState.searching ? null : _find,
          ),
          children: [
            ScreenHeader(title: s.enterPatientId, voice: (s) => s.returningVoice, clipKey: 'returningVoice'),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _find(),
              onChanged: (_) {
                if (_state != _LookupState.idle) setState(() => _state = _LookupState.idle);
              },
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(PatientId.length),
              ],
              style: theme.textTheme.headlineSmall?.copyWith(letterSpacing: 6),
              decoration: InputDecoration(
                labelText: s.patientIdLabel,
                hintText: s.patientIdHint,
                filled: true,
                fillColor: AppColors.white,
                border: const OutlineInputBorder(),
                errorText: _state == _LookupState.invalid ? s.idInvalid : null,
                errorMaxLines: 3,
              ),
            ),
            if (_state == _LookupState.notFound) ...[
              const SizedBox(height: AppSpacing.lg),
              AppCard(
                color: AppColors.paleGreen,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.phone_android_rounded, color: AppColors.forestGreen),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(child: Text(s.idNotFound, style: theme.textTheme.bodyLarge)),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    // No approved cloud service exists, so the only recovery
                    // option on this phone is to register as a new patient.
                    SecondaryButton(
                      label: s.registerInstead,
                      icon: Icons.person_add_alt_1_rounded,
                      onPressed: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute<void>(builder: (_) => const RegisterScreen()),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
