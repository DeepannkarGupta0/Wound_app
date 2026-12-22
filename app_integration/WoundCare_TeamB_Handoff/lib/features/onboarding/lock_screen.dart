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

/// Shown after 15+ days without use. Asks for the remembered patient's
/// Patient ID. Shows NO patient information — not even the name — and a
/// wrong number reveals nothing.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _controller = TextEditingController();
  bool _wrong = false;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (!PatientId.isValid(_controller.text)) {
      setState(() => _wrong = true);
      return;
    }
    setState(() => _busy = true);
    final ok = await context.sessionNoListen.unlock(_controller.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _wrong = !ok;
    });
  }

  Future<void> _switchPatient() async {
    final s = context.strings;
    final ok = await confirmAction(context, message: s.confirmSwitchPatient, confirmLabel: s.switchPatient);
    if (ok && mounted) await context.sessionNoListen.switchPatient();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false, actions: const [LanguageButton()]),
      body: SafeArea(
        child: ScreenBody(
          bottom: PrimaryButton(label: s.unlock, icon: Icons.lock_open_rounded, onPressed: _busy ? null : _unlock),
          children: [
            ScreenHeader(title: s.lockTitle, voice: (s) => s.lockBody, clipKey: 'lockBody'),
            Text(s.lockBody, style: theme.textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _unlock(),
              onChanged: (_) {
                if (_wrong) setState(() => _wrong = false);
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
                errorText: _wrong ? s.lockWrongId : null,
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Center(
              child: TextButton.icon(
                onPressed: _switchPatient,
                icon: const Icon(Icons.switch_account_outlined),
                label: Text(s.switchPatient),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
