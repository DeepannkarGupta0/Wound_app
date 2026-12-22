import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/layout.dart';
import '../../data/models.dart';

/// Trash Bin: restore deleted wounds/reports, or delete them forever
/// (always after an explicit confirmation).
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  Future<List<TrashItem>>? _items;
  int _loadedRevision = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = context.session;
    if (session.revision != _loadedRevision) {
      _loadedRevision = session.revision;
      _items = context.services.wounds.trash(session.patient!.id);
    }
  }

  Future<void> _restore(TrashItem item) async {
    final repo = context.services.wounds;
    final s = context.strings;
    if (item.wound != null) {
      await repo.restoreWound(item.wound!.id);
    } else {
      await repo.restoreAssessment(item.assessment!.id);
    }
    if (!mounted) return;
    context.sessionNoListen.dataChanged();
    showMessage(context, s.restored);
  }

  Future<void> _deleteForever(TrashItem item) async {
    final s = context.strings;
    final ok = await confirmAction(
      context,
      message: s.confirmDeleteForever,
      confirmLabel: s.deleteForever,
      danger: true,
    );
    if (!ok || !mounted) return;
    final repo = context.services.wounds;
    if (item.wound != null) {
      await repo.deleteWoundForever(item.wound!.id);
    } else {
      await repo.deleteAssessmentForever(item.assessment!.id);
    }
    if (!mounted) return;
    context.sessionNoListen.dataChanged();
    showMessage(context, s.deletedForever);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.trashBin)),
      body: SafeArea(
        child: FutureBuilder<List<TrashItem>>(
          future: _items,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator(color: AppColors.forestGreen));
            }
            final items = snap.data!;
            return ScreenBody(
              children: [
                if (items.isEmpty)
                  EmptyMessage(icon: Icons.delete_outline_rounded, text: s.trashEmpty)
                else
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                if (item.assessment != null)
                                  SizedBox(
                                    width: 56,
                                    height: 56,
                                    child: StoredPhoto(photoId: item.assessment!.analysedPhotoId, decodeWidth: 140),
                                  )
                                else
                                  const Icon(Icons.healing_rounded, size: 40, color: AppColors.forestGreen),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${item.wound != null ? s.trashWound : s.trashReport}: '
                                        '${s.region(item.wound?.region ?? item.assessment!.region!)}',
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      if (item.assessment != null)
                                        Text(
                                          formatDateTime(item.assessment!.takenAt),
                                          style: theme.textTheme.bodyMedium,
                                        ),
                                      Text(
                                        '${s.deletedOn}: ${formatDate(item.deletedAt)}',
                                        style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _restore(item),
                                    icon: const Icon(Icons.restore_rounded),
                                    label: Text(s.restore),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: TextButton.icon(
                                    style: TextButton.styleFrom(foregroundColor: AppColors.alertRed),
                                    onPressed: () => _deleteForever(item),
                                    icon: const Icon(Icons.delete_forever_outlined),
                                    label: Text(s.deleteForever),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}
