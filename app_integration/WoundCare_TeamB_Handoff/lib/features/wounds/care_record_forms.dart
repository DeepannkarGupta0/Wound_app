import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/layout.dart';
import '../../data/models.dart';

InputDecoration _deco(String label) => InputDecoration(
  labelText: label,
  filled: true,
  fillColor: AppColors.white,
  border: const OutlineInputBorder(),
  alignLabelWithHint: true,
);

class _EnteredByPicker extends StatelessWidget {
  const _EnteredByPicker({required this.value, required this.onChanged});
  final EnteredBy value;
  final ValueChanged<EnteredBy> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.enteredByLabel, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
        const SizedBox(height: AppSpacing.xs),
        SegmentedButton<EnteredBy>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            minimumSize: const Size(0, AppSpacing.minTouchTarget),
            selectedBackgroundColor: AppColors.forestGreen,
            selectedForegroundColor: AppColors.white,
          ),
          segments: [
            ButtonSegment(value: EnteredBy.patientOrCaregiver, label: Text(s.enteredByPatient)),
            ButtonSegment(value: EnteredBy.healthWorker, label: Text(s.enteredByHealthWorker)),
          ],
          selected: {value},
          onSelectionChanged: (v) => onChanged(v.first),
        ),
      ],
    );
  }
}

/// Add a medicine to ONE wound. Typed in by a person; never suggested.
class MedicationFormScreen extends StatefulWidget {
  const MedicationFormScreen({super.key, required this.woundId});
  final int woundId;

  @override
  State<MedicationFormScreen> createState() => _MedicationFormScreenState();
}

class _MedicationFormScreenState extends State<MedicationFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _instructions = TextEditingController();
  final _notes = TextEditingController();
  DateTime _start = DateTime.now();
  DateTime? _end;
  EnteredBy _by = EnteredBy.patientOrCaregiver;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _instructions.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final s = context.strings;
    setState(() => _saving = true);
    try {
      await context.services.careRecords.addMedication(
        woundId: widget.woundId,
        name: _name.text,
        instructions: _instructions.text,
        startDate: _start,
        endDate: _end,
        notes: _notes.text,
        enteredBy: _by,
      );
      if (!mounted) return;
      context.sessionNoListen.dataChanged();
      showMessage(context, s.recordSaved);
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
    final style = Theme.of(context).textTheme.bodyLarge;
    return Scaffold(
      appBar: AppBar(title: Text(s.addMedicine)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ScreenBody(
            bottom: PrimaryButton(label: s.saveLabel, icon: Icons.save_outlined, onPressed: _saving ? null : _save),
            children: [
              Text(s.medicinesNote, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _name,
                style: style,
                decoration: _deco(s.medicineName),
                validator: (v) => (v == null || v.trim().isEmpty) ? s.medicineNameRequired : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _instructions,
                style: style,
                maxLines: 3,
                decoration: _deco(s.medicineInstructions),
              ),
              const SizedBox(height: AppSpacing.md),
              DateField(label: s.startDate, value: _start, onChanged: (d) => setState(() => _start = d ?? _start)),
              const SizedBox(height: AppSpacing.md),
              DateField(label: s.endDate, value: _end, optional: true, onChanged: (d) => setState(() => _end = d)),
              const SizedBox(height: AppSpacing.md),
              TextFormField(controller: _notes, style: style, maxLines: 3, decoration: _deco(s.notesLabel)),
              const SizedBox(height: AppSpacing.md),
              _EnteredByPicker(value: _by, onChanged: (v) => setState(() => _by = v)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Add a doctor / health-worker visit to ONE wound. Typed in by a person.
class DoctorNoteFormScreen extends StatefulWidget {
  const DoctorNoteFormScreen({super.key, required this.woundId});
  final int woundId;

  @override
  State<DoctorNoteFormScreen> createState() => _DoctorNoteFormScreenState();
}

class _DoctorNoteFormScreenState extends State<DoctorNoteFormScreen> {
  final _name = TextEditingController();
  final _observations = TextEditingController();
  final _advice = TextEditingController();
  DateTime _visit = DateTime.now();
  DateTime? _followUp;
  EnteredBy _by = EnteredBy.patientOrCaregiver;
  bool _saving = false;
  bool _missingText = false;

  @override
  void dispose() {
    _name.dispose();
    _observations.dispose();
    _advice.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = context.strings;
    if (_observations.text.trim().isEmpty && _advice.text.trim().isEmpty) {
      setState(() => _missingText = true);
      return;
    }
    setState(() => _saving = true);
    try {
      await context.services.careRecords.addDoctorNote(
        woundId: widget.woundId,
        visitDate: _visit,
        professionalName: _name.text,
        observations: _observations.text,
        advice: _advice.text,
        followUpDate: _followUp,
        enteredBy: _by,
      );
      if (!mounted) return;
      context.sessionNoListen.dataChanged();
      showMessage(context, s.recordSaved);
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
    final style = Theme.of(context).textTheme.bodyLarge;
    return Scaffold(
      appBar: AppBar(title: Text(s.addDoctorVisit)),
      body: SafeArea(
        child: ScreenBody(
          bottom: PrimaryButton(label: s.saveLabel, icon: Icons.save_outlined, onPressed: _saving ? null : _save),
          children: [
            Text(s.doctorNotesNote, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.md),
            DateField(label: s.visitDate, value: _visit, onChanged: (d) => setState(() => _visit = d ?? _visit)),
            const SizedBox(height: AppSpacing.md),
            TextField(controller: _name, style: style, decoration: _deco(s.professionalName)),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _observations,
              style: style,
              maxLines: 4,
              onChanged: (_) => _missingText ? setState(() => _missingText = false) : null,
              decoration: _deco(s.observations).copyWith(errorText: _missingText ? s.noteNeedsText : null),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _advice,
              style: style,
              maxLines: 4,
              onChanged: (_) => _missingText ? setState(() => _missingText = false) : null,
              decoration: _deco(s.advice),
            ),
            const SizedBox(height: AppSpacing.md),
            DateField(
              label: s.followUpDate,
              value: _followUp,
              optional: true,
              onChanged: (d) => setState(() => _followUp = d),
            ),
            const SizedBox(height: AppSpacing.md),
            _EnteredByPicker(value: _by, onChanged: (v) => setState(() => _by = v)),
          ],
        ),
      ),
    );
  }
}
