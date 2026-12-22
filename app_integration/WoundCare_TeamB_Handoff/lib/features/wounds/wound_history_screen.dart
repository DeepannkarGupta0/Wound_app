import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/layout.dart';
import '../../core/widgets/notices.dart';
import '../../data/models.dart';
import '../assessment/assessment_draft.dart';
import '../camera/photo_capture_screen.dart';
import '../home/home_screen.dart';
import 'care_record_forms.dart';

/// Everything about ONE wound, in three tabs: reports (timeline), medicines
/// and doctor visits. Nothing from other wounds is ever shown here.
class WoundHistoryScreen extends StatefulWidget {
  const WoundHistoryScreen({super.key, required this.woundId, required this.onFinishCheck});

  final int woundId;
  final VoidCallback onFinishCheck;

  @override
  State<WoundHistoryScreen> createState() => _WoundHistoryScreenState();
}

class _WoundHistoryScreenState extends State<WoundHistoryScreen> {
  Future<(Wound?, List<Assessment>, List<Medication>, List<DoctorNote>)>? _data;
  int _loadedRevision = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = context.session.revision;
    if (revision != _loadedRevision) {
      _loadedRevision = revision;
      final wounds = context.services.wounds;
      final care = context.services.careRecords;
      final id = widget.woundId;
      _data = Future.wait([
        wounds.woundById(id),
        wounds.assessmentsForWound(id),
        care.medicationsForWound(id),
        care.doctorNotesForWound(id),
      ]).then((r) => (r[0] as Wound?, r[1] as List<Assessment>, r[2] as List<Medication>, r[3] as List<DoctorNote>));
    }
  }

  Future<void> _moveToTrash() async {
    final s = context.strings;
    final ok = await confirmAction(context, message: s.confirmTrashWound, confirmLabel: s.moveToTrash);
    if (!ok || !mounted) return;
    await context.services.wounds.moveWoundToTrash(widget.woundId);
    if (!mounted) return;
    context.sessionNoListen.dataChanged();
    showMessage(context, s.movedToTrash);
    Navigator.pop(context);
  }

  void _checkThisWound(Wound wound) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => PhotoCaptureScreen(
        target: AssessmentTarget.existing(wound.id, wound.region),
        onFinished: widget.onFinishCheck,
      ),
    ),
  );

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return FutureBuilder<(Wound?, List<Assessment>, List<Medication>, List<DoctorNote>)>(
      future: _data,
      builder: (context, snap) {
        final data = snap.data;
        final wound = data?.$1;
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Text(wound == null ? '' : '${s.region(wound.region)} (${s.side(wound.side)})'),
              actions: [
                IconButton(
                  tooltip: s.moveToTrash,
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: wound == null ? null : _moveToTrash,
                ),
              ],
              // Three equal tabs, always all visible; labels may wrap to two
              // lines (long Hindi/Chhattisgarhi words) instead of scrolling
              // off-screen where users would not find them.
              bottom: TabBar(
                labelStyle: Theme.of(context).textTheme.labelLarge,
                labelColor: AppColors.forestGreen,
                unselectedLabelColor: AppColors.inkMuted,
                indicatorColor: AppColors.forestGreen,
                tabs: [
                  for (final label in [s.reportsTitle, s.medicinesTitle, s.doctorVisitsTitle])
                    Tab(
                      height: 56,
                      child: Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                ],
              ),
            ),
            body: SafeArea(
              child: wound == null
                  ? const Center(child: CircularProgressIndicator(color: AppColors.forestGreen))
                  : TabBarView(
                      children: [
                        _ReportsTab(reports: data!.$2, onCheck: () => _checkThisWound(wound)),
                        _MedicinesTab(
                          medicines: data.$3,
                          onAdd: () => _open(MedicationFormScreen(woundId: wound.id)),
                        ),
                        _DoctorVisitsTab(
                          notes: data.$4,
                          onAdd: () => _open(DoctorNoteFormScreen(woundId: wound.id)),
                        ),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _ReportsTab extends StatelessWidget {
  const _ReportsTab({required this.reports, required this.onCheck});

  final List<Assessment> reports;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return ScreenBody(
      bottom: PrimaryButton(label: s.checkThisWound, icon: Icons.camera_alt_rounded, onPressed: onCheck),
      children: [
        if (reports.length >= 2) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(s.compareTitle, style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _ComparePhoto(label: s.compareFirst, report: reports.first),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _ComparePhoto(label: s.compareLatest, report: reports.last),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          // The app must not claim healing from two photos.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, color: AppColors.inkMuted, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(s.compareNote, style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
              ),
            ],
          ),
        ],
        SectionTitle(s.reportsTitle),
        if (reports.isEmpty)
          EmptyMessage(icon: Icons.description_outlined, text: s.historyEmpty)
        else
          for (final report in reports)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: ReportTile(report: report, showRegion: false),
            ),
        const SizedBox(height: AppSpacing.lg),
        const DisclaimerNote(),
      ],
    );
  }
}

class _MedicinesTab extends StatelessWidget {
  const _MedicinesTab({required this.medicines, required this.onAdd});

  final List<Medication> medicines;
  final VoidCallback onAdd;

  Future<void> _end(BuildContext context, Medication m, MedicationStatus status) async {
    final s = context.strings;
    final ok = await confirmAction(
      context,
      message: s.confirmEndMedicine,
      confirmLabel: status == MedicationStatus.changed ? s.markChanged : s.markStopped,
    );
    if (!ok || !context.mounted) return;
    await context.services.careRecords.endMedication(m.id, status, DateTime.now());
    if (context.mounted) context.sessionNoListen.dataChanged();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return ScreenBody(
      bottom: PrimaryButton(label: s.addMedicine, icon: Icons.add_rounded, onPressed: onAdd),
      children: [
        const SizedBox(height: AppSpacing.sm),
        _Note(text: s.medicinesNote),
        const SizedBox(height: AppSpacing.md),
        if (medicines.isEmpty)
          EmptyMessage(icon: Icons.medication_outlined, text: s.medicinesEmpty)
        else
          for (final m in medicines)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(m.name, style: theme.textTheme.titleMedium)),
                        _StatusChip(status: m.status),
                      ],
                    ),
                    if (m.instructions != null) Text(m.instructions!, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${s.startDate}: ${formatDate(m.startDate)}'
                      '${m.endDate != null ? '  ·  ${formatDate(m.endDate!)}' : ''}',
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
                    ),
                    if (m.notes != null) Text(m.notes!, style: theme.textTheme.bodyMedium),
                    Text(
                      '${s.writtenBy}: ${m.enteredBy == EnteredBy.healthWorker ? s.enteredByHealthWorker : s.enteredByPatient}',
                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.inkMuted),
                    ),
                    if (m.status == MedicationStatus.active)
                      Wrap(
                        spacing: AppSpacing.xs,
                        children: [
                          TextButton(
                            onPressed: () => _end(context, m, MedicationStatus.changed),
                            child: Text(s.markChanged),
                          ),
                          TextButton(
                            onPressed: () => _end(context, m, MedicationStatus.stopped),
                            child: Text(s.markStopped),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _DoctorVisitsTab extends StatelessWidget {
  const _DoctorVisitsTab({required this.notes, required this.onAdd});

  final List<DoctorNote> notes;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    Widget field(String label, String? value) => value == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.inkMuted)),
                Text(value, style: theme.textTheme.bodyLarge),
              ],
            ),
          );
    return ScreenBody(
      bottom: PrimaryButton(label: s.addDoctorVisit, icon: Icons.add_rounded, onPressed: onAdd),
      children: [
        const SizedBox(height: AppSpacing.sm),
        _Note(text: s.doctorNotesNote),
        const SizedBox(height: AppSpacing.md),
        if (notes.isEmpty)
          EmptyMessage(icon: Icons.local_hospital_outlined, text: s.doctorVisitsEmpty)
        else
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${formatDate(n.visitDate)}${n.professionalName != null ? ' · ${n.professionalName}' : ''}',
                      style: theme.textTheme.titleMedium,
                    ),
                    field(s.observations, n.observations),
                    field(s.advice, n.advice),
                    field(s.followUpDate, n.followUpDate == null ? null : formatDate(n.followUpDate!)),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${s.writtenBy}: ${n.enteredBy == EnteredBy.healthWorker ? s.enteredByHealthWorker : s.enteredByPatient}',
                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.inkMuted),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(Icons.info_outline_rounded, color: AppColors.inkMuted, size: 20),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
      ),
    ],
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final MedicationStatus status;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final (text, color) = switch (status) {
      MedicationStatus.active => (s.statusActive, AppColors.softGreen),
      MedicationStatus.changed => (s.statusChanged, AppColors.border),
      MedicationStatus.stopped => (s.statusStopped, AppColors.border),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium),
    );
  }
}

class _ComparePhoto extends StatelessWidget {
  const _ComparePhoto({required this.label, required this.report});

  final String label;
  final Assessment report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(aspectRatio: 1, child: StoredPhoto(photoId: report.analysedPhotoId, decodeWidth: 500)),
        const SizedBox(height: AppSpacing.xs),
        Text(label, style: theme.textTheme.titleMedium),
        Text(formatDate(report.takenAt), style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
        const SizedBox(height: AppSpacing.xs),
        TierBadge(tier: report.finalTier, demo: report.isDemo),
      ],
    );
  }
}
