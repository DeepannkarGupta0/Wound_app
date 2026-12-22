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
import '../../domain/body_region.dart';
import '../../domain/patient_id.dart';
import '../assessment/result_screen.dart';
import '../wounds/body_diagram.dart';
import '../wounds/wound_history_screen.dart';

/// Home tab: patient, "Check my wound", "Add a new wound", the wounds
/// (each with its own history) and recent reports.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onCheckWound, required this.onAddWound, required this.onFinishCheck});

  final VoidCallback onCheckWound;
  final VoidCallback onAddWound;

  /// Used by "Check this wound" inside a wound's history.
  final VoidCallback onFinishCheck;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<(List<Wound>, List<Assessment>)>? _data;
  int _loadedRevision = -1;
  BodySide _side = BodySide.front;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = context.session; // rebuilds when data changes
    if (session.revision != _loadedRevision && session.patient != null) {
      _loadedRevision = session.revision;
      final repo = context.services.wounds;
      final id = session.patient!.id;
      _data = Future.wait([repo.activeWounds(id), repo.recentAssessments(id)])
          .then((r) => (r[0] as List<Wound>, r[1] as List<Assessment>));
    }
  }

  void _openWound(Wound wound) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => WoundHistoryScreen(woundId: wound.id, onFinishCheck: widget.onFinishCheck),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    final patient = context.session.patient;
    if (patient == null) return const SizedBox.shrink();
    return FutureBuilder<(List<Wound>, List<Assessment>)>(
      future: _data,
      builder: (context, snap) {
        final wounds = snap.data?.$1 ?? const <Wound>[];
        final reports = snap.data?.$2 ?? const <Assessment>[];
        final loading = snap.connectionState != ConnectionState.done;
        return ScreenBody(
          children: [
            ScreenHeader(title: '${s.homeGreeting}, ${patient.name}', voice: (s) => s.homeVoice, clipKey: 'homeVoice'),
            AppCard(
              color: AppColors.paleGreen,
              child: Row(
                children: [
                  const Icon(Icons.badge_outlined, color: AppColors.forestGreen, size: 32),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.patientIdLabel, style: theme.textTheme.bodyMedium),
                        Text(
                          PatientId.format(patient.patientNumber),
                          style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 3, color: AppColors.forestGreen),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(label: s.checkMyWound, icon: Icons.camera_alt_rounded, onPressed: widget.onCheckWound),
            if (wounds.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              SecondaryButton(label: s.addNewWound, icon: Icons.add_rounded, onPressed: widget.onAddWound),
            ],

            SectionTitle(s.myWoundsTitle),
            if (loading)
              const Center(child: CircularProgressIndicator(color: AppColors.forestGreen))
            else if (wounds.isEmpty)
              EmptyMessage(icon: Icons.accessibility_new_rounded, text: s.myWoundsEmpty)
            else ...[
              for (final wound in wounds)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: AppCard(
                    onTap: () => _openWound(wound),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.region(wound.region), style: theme.textTheme.titleMedium),
                              if (wound.latestAt != null)
                                Text(
                                  '${s.lastChecked}: ${formatDate(wound.latestAt!)}',
                                  style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
                                ),
                            ],
                          ),
                        ),
                        if (wound.latestTier != null)
                          Flexible(
                            child: TierBadge(tier: wound.latestTier!, demo: wound.latestIsDemo),
                          ),
                        const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: BodySideToggle(side: _side, onChanged: (v) => setState(() => _side = v)),
              ),
              const SizedBox(height: AppSpacing.md),
              BodyDiagram(
                side: _side,
                maxHeight: 280,
                marked: wounds.map((w) => w.region).toSet(),
                onTap: (region) {
                  final wound = wounds.where((w) => w.region == region).firstOrNull;
                  if (wound != null) _openWound(wound);
                },
              ),
            ],

            SectionTitle(s.reportsTitle),
            if (!loading && reports.isEmpty)
              EmptyMessage(icon: Icons.description_outlined, text: s.reportsEmpty)
            else
              for (final report in reports)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: ReportTile(report: report),
                ),
            const SizedBox(height: AppSpacing.lg),
            const DisclaimerNote(),
          ],
        );
      },
    );
  }
}

/// One saved report in a list: thumbnail, place, date and tier.
class ReportTile extends StatelessWidget {
  const ReportTile({super.key, required this.report, this.showRegion = true});

  final Assessment report;
  final bool showRegion;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm + 2),
      onTap: () =>
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ResultScreen(assessmentId: report.id))),
      child: Row(
        children: [
          SizedBox(width: 64, height: 64, child: StoredPhoto(photoId: report.analysedPhotoId, decodeWidth: 160)),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showRegion && report.region != null)
                  Text(s.region(report.region!), style: theme.textTheme.titleMedium),
                Text(
                  formatDateTime(report.takenAt),
                  style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
                ),
                const SizedBox(height: AppSpacing.xs),
                TierBadge(tier: report.finalTier, demo: report.isDemo),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
        ],
      ),
    );
  }
}
