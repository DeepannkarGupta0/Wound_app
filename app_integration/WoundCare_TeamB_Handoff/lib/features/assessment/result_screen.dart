import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/layout.dart';
import '../../core/widgets/notices.dart';
import '../../core/widgets/speaker_button.dart';
import '../../data/models.dart';

/// Shows one assessment: tier, next action, all photos (marking the one the
/// model checked), answers and the disclaimer.
///
/// [onDone] set → a just-finished check (Done returns to Home).
/// [onDone] null → an old report opened from history (can be moved to trash).
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.assessmentId, this.onDone});

  final int assessmentId;
  final VoidCallback? onDone;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  Future<(Assessment?, List<AssessmentPhoto>)>? _data;

  bool get _isNew => widget.onDone != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data == null) {
      final repo = context.services.wounds;
      _data = Future.wait([repo.assessmentById(widget.assessmentId), repo.assessmentPhotos(widget.assessmentId)])
          .then((r) => (r[0] as Assessment?, r[1] as List<AssessmentPhoto>));
    }
  }

  Future<void> _moveToTrash() async {
    final s = context.strings;
    final ok = await confirmAction(context, message: s.confirmTrashReport, confirmLabel: s.moveToTrash);
    if (!ok || !mounted) return;
    await context.services.wounds.moveAssessmentToTrash(widget.assessmentId);
    if (!mounted) return;
    context.sessionNoListen.dataChanged();
    showMessage(context, s.movedToTrash);
    Navigator.pop(context);
  }

  static String _voice(AppStrings s, Assessment a) =>
      '${a.isDemo ? '${s.demoBanner} ' : ''}${s.tierTitle(a.finalTier)}. '
      '${s.nextStepLabel}: ${s.tierAction(a.finalTier)} ${s.disclaimer}';

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    final questionSet = context.services.questions.set;
    return PopScope(
      // After a new check, the system back button behaves like "Done".
      canPop: !_isNew,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isNew) widget.onDone!();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !_isNew,
          title: Text(_isNew ? s.resultTitle : s.reportTitle),
          actions: [
            if (!_isNew)
              IconButton(
                tooltip: s.moveToTrash,
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: _moveToTrash,
              ),
          ],
        ),
        body: SafeArea(
          child: FutureBuilder<(Assessment?, List<AssessmentPhoto>)>(
            future: _data,
            builder: (context, snap) {
              final a = snap.data?.$1;
              final photos = snap.data?.$2 ?? const <AssessmentPhoto>[];
              if (a == null) {
                return const Center(child: CircularProgressIndicator(color: AppColors.forestGreen));
              }
              final style = tierStyle(a.finalTier);
              final analysedPhotos = a.isDemo ? const <AssessmentPhoto>[] : photos.where((p) => p.analysedByModel).toList();
              final analysed = analysedPhotos.firstOrNull;
              return ScreenBody(
                bottom: _isNew
                    ? PrimaryButton(label: s.done, icon: Icons.home_rounded, onPressed: widget.onDone)
                    : null,
                children: [
                  if (a.isDemo) ...[const DemoBanner(), const SizedBox(height: AppSpacing.md)],
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: style.background,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                    ),
                    child: Row(
                      children: [
                        Icon(style.icon, size: 44, color: style.foreground),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            s.tierTitle(a.finalTier),
                            style: theme.textTheme.headlineSmall?.copyWith(color: style.foreground),
                          ),
                        ),
                        SpeakerButton(text: (s) => _voice(s, a)),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(s.nextStepLabel, style: theme.textTheme.titleMedium?.copyWith(color: AppColors.inkMuted)),
                  const SizedBox(height: AppSpacing.xs),
                  Text(s.tierAction(a.finalTier), style: theme.textTheme.titleLarge),
                  const SizedBox(height: AppSpacing.lg),
                  const DisclaimerNote(),

                  SectionTitle(s.photosLabel),
                  Text(
                    [if (a.region != null) s.region(a.region!), formatDateTime(a.takenAt)].join(' · '),
                    style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: AppSpacing.sm,
                    crossAxisSpacing: AppSpacing.sm,
                    children: [
                      for (final p in photos)
                        Stack(
                          fit: StackFit.expand,
                          children: [
                            StoredPhoto(photoId: p.photoId, decodeWidth: 500),
                            Positioned(
                              left: 6,
                              top: 6,
                              child: _PhotoTag(
                                text: s.photoLabel(p.position + 1),
                                // Never mark a photo as analysed on a DEMO result
                                // (also covers DEMO results saved before v2.0.1).
                                icon: p.analysedByModel && !a.isDemo ? Icons.memory_rounded : null,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  // DEMO: say plainly that no photo was analysed.
                  if (a.isDemo) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.science_outlined, color: AppColors.inkMuted, size: 20),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            s.demoPhotosNotAnalysed,
                            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
                          ),
                        ),
                      ],
                    ),
                  ] else if (analysed != null && photos.length > 1) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.memory_rounded, color: AppColors.inkMuted, size: 20),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            s.analysedPhotoNote(analysedPhotos.length),
                            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
                          ),
                        ),
                      ],
                    ),
                  ],

                  // ---- Answers (saved by question ID + set version) ----
                  SectionTitle(s.answersLabel),
                  for (final entry
                      in a.answers.entries.toList()..sort(
                        (x, y) =>
                            (questionSet?.byId(x.key)?.order ?? 999).compareTo(questionSet?.byId(y.key)?.order ?? 999),
                      ))
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              // Old answers keep their ID even if the wording
                              // is later retired; show the ID then.
                              questionSet?.byId(entry.key)?.textFor(context.language) ?? entry.key,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Text(entry.value ? s.yes : s.no, style: theme.textTheme.titleMedium),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PhotoTag extends StatelessWidget {
  const _PhotoTag({required this.text, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: AppColors.forestGreen, borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 16, color: AppColors.white), const SizedBox(width: 4)],
        Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.white)),
      ],
    ),
  );
}
