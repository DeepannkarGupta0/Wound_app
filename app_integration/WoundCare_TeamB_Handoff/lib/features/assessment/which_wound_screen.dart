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
import '../camera/photo_capture_screen.dart';
import '../wounds/body_diagram.dart';
import 'assessment_draft.dart';

/// Camera tab, step 1: which wound is being checked?
/// Pick an existing wound, or add a new wound by tapping the body diagram.
/// Each wound keeps its own photos, reports, medicines and doctor notes.
class WhichWoundScreen extends StatefulWidget {
  const WhichWoundScreen({super.key, required this.onFinished, this.startWithNewWound = false});

  final VoidCallback onFinished;

  /// Open directly on "Add a new wound" (from the Home button).
  final bool startWithNewWound;

  @override
  State<WhichWoundScreen> createState() => _WhichWoundScreenState();
}

class _WhichWoundScreenState extends State<WhichWoundScreen> {
  Future<List<Wound>>? _wounds;
  int _loadedRevision = -1;
  late bool _addingNew = widget.startWithNewWound;
  BodySide _side = BodySide.front;
  BodyRegion? _newRegion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = context.session;
    if (session.revision != _loadedRevision) {
      _loadedRevision = session.revision;
      _wounds = context.services.wounds.activeWounds(session.patient!.id);
    }
  }

  void _startPhotos(AssessmentTarget target) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => PhotoCaptureScreen(target: target, onFinished: widget.onFinished),
    ),
  );

  void _tapRegion(BodyRegion region, List<Wound> wounds) {
    // A place that already has a wound continues that wound's history.
    final existing = wounds.where((w) => w.region == region).firstOrNull;
    if (existing != null) {
      _startPhotos(AssessmentTarget.existing(existing.id, existing.region));
      return;
    }
    setState(() => _newRegion = region);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return FutureBuilder<List<Wound>>(
      future: _wounds,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator(color: AppColors.forestGreen));
        }
        final wounds = snap.data!;
        final showDiagram = _addingNew || wounds.isEmpty;

        if (!showDiagram) {
          // ---- Choose an existing wound ----
          return ScreenBody(
            bottom: SecondaryButton(
              label: s.addNewWound,
              icon: Icons.add_rounded,
              onPressed: () => setState(() => _addingNew = true),
            ),
            children: [
              ScreenHeader(title: s.whichWoundTitle, voice: (s) => s.whichWoundVoice, clipKey: 'whichWoundVoice'),
              Text(s.whichWoundExisting, style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              for (final wound in wounds)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: AppCard(
                    onTap: () => _startPhotos(AssessmentTarget.existing(wound.id, wound.region)),
                    child: Row(
                      children: [
                        const Icon(Icons.healing_rounded, color: AppColors.forestGreen, size: 32),
                        const SizedBox(width: AppSpacing.md),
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
            ],
          );
        }

        // ---- New wound: tap the body diagram ----
        return ScreenBody(
          bottom: PrimaryButton(
            label: s.continueLabel,
            icon: Icons.arrow_forward_rounded,
            onPressed: _newRegion == null ? null : () => _startPhotos(AssessmentTarget.newWound(_newRegion!)),
          ),
          children: [
            Row(
              children: [
                if (wounds.isNotEmpty)
                  IconButton(
                    tooltip: s.whichWoundTitle,
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => setState(() {
                      _addingNew = false;
                      _newRegion = null;
                    }),
                  ),
                Expanded(
                  child: ScreenHeader(title: s.locationTitle, voice: (s) => s.locationVoice, clipKey: 'locationVoice'),
                ),
              ],
            ),
            Text(s.locationTapBody, style: theme.textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: BodySideToggle(side: _side, onChanged: (v) => setState(() => _side = v)),
            ),
            const SizedBox(height: AppSpacing.md),
            BodyDiagram(
              side: _side,
              selected: _newRegion,
              marked: wounds.map((w) => w.region).toSet(),
              onTap: (r) => _tapRegion(r, wounds),
            ),
            if (_newRegion != null) ...[
              const SizedBox(height: AppSpacing.md),
              AppCard(
                color: AppColors.paleGreen,
                child: Row(
                  children: [
                    const Icon(Icons.place_rounded, color: AppColors.forestGreen),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        '${s.selectedLabel}: ${s.region(_newRegion!)} (${s.side(_newRegion!.side)})',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
