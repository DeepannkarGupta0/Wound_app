import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/language_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../domain/body_region.dart';

class BodySideToggle extends StatelessWidget {
  const BodySideToggle({super.key, required this.side, required this.onChanged});

  final BodySide side;
  final ValueChanged<BodySide> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return SegmentedButton<BodySide>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(0, AppSpacing.minTouchTarget),
        selectedBackgroundColor: AppColors.forestGreen,
        selectedForegroundColor: AppColors.white,
        foregroundColor: AppColors.forestGreen,
        textStyle: Theme.of(context).textTheme.labelLarge,
      ),
      segments: [
        ButtonSegment(value: BodySide.front, label: Text(s.frontLabel)),
        ButtonSegment(value: BodySide.back, label: Text(s.backLabel)),
      ],
      selected: {side},
      onSelectionChanged: (set) => onChanged(set.first),
    );
  }
}

/// A simple human figure made of tappable body regions.
///
/// * [selected] — region drawn dark green (the user's current choice).
/// * [marked] — regions that already have a wound (light green with a dot).
/// * [onTap] — null makes the diagram display-only.
class BodyDiagram extends StatelessWidget {
  const BodyDiagram({
    super.key,
    required this.side,
    this.selected,
    this.marked = const {},
    this.onTap,
    this.maxHeight = 380,
  });

  final BodySide side;
  final BodyRegion? selected;
  final Set<BodyRegion> marked;
  final ValueChanged<BodyRegion>? onTap;
  final double maxHeight;

  // Non-tappable parts that make the figure look complete.
  static const _neck = Rect.fromLTWH(92, 58, 16, 14);
  static const _backHands = [Rect.fromLTWH(34, 172, 28, 34), Rect.fromLTWH(138, 172, 28, 34)];

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final labelStyle = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.inkMuted);
    // In the front view the patient's right is on the viewer's left.
    final leftLabel = side == BodySide.front ? s.yourRight : s.yourLeft;
    final rightLabel = side == BodySide.front ? s.yourLeft : s.yourRight;

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = math.min(constraints.maxWidth / BodyRegion.diagramWidth, maxHeight / BodyRegion.diagramHeight);
        final width = BodyRegion.diagramWidth * scale;
        final height = BodyRegion.diagramHeight * scale;

        Widget decoration(Rect r) => Positioned(
          left: r.left * scale,
          top: r.top * scale,
          width: r.width * scale,
          height: r.height * scale,
          child: DecoratedBox(
            decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(8 * scale)),
          ),
        );

        // Side labels use the full available width (not just the figure's),
        // so long words in Hindi/Chhattisgarhi never overflow on small phones.
        final labelWidth = math.min(constraints.maxWidth, math.max(width + 120, 220.0));
        Widget label(String text, TextAlign align) => Expanded(
          child: Text(text, style: labelStyle, textAlign: align, maxLines: 2, overflow: TextOverflow.ellipsis),
        );

        return Center(
          child: SizedBox(
            width: labelWidth,
            child: Column(
              children: [
                Row(
                  children: [
                    label(leftLabel, TextAlign.start),
                    const SizedBox(width: AppSpacing.sm),
                    label(rightLabel, TextAlign.end),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                SizedBox(
                  width: width,
                  height: height,
                  child: Stack(
                    children: [
                      decoration(_neck),
                      if (side == BodySide.back) ..._backHands.map(decoration),
                      for (final region in BodyRegion.forSide(side))
                        Positioned(
                          left: region.x * scale,
                          top: region.y * scale,
                          width: region.width * scale,
                          height: region.height * scale,
                          child: _RegionShape(
                            region: region,
                            label: s.region(region),
                            isSelected: region == selected,
                            isMarked: marked.contains(region),
                            radius: region.round
                                ? region.width * scale / 2
                                : math.min(12 * scale, region.width * scale / 2),
                            onTap: onTap == null ? null : () => onTap!(region),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RegionShape extends StatelessWidget {
  const _RegionShape({
    required this.region,
    required this.label,
    required this.isSelected,
    required this.isMarked,
    required this.radius,
    required this.onTap,
  });

  final BodyRegion region;
  final String label;
  final bool isSelected;
  final bool isMarked;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fill = isSelected
        ? AppColors.forestGreen
        : isMarked
        ? AppColors.softGreen
        : AppColors.paleGreen;
    return Semantics(
      label: label,
      button: onTap != null,
      selected: isSelected,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: isSelected ? AppColors.forestGreen : AppColors.softGreen, width: 1.5),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
          onTap: onTap,
          child: isMarked
              ? Center(
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected ? AppColors.white : AppColors.forestGreen,
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
