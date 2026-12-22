import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../l10n/app_language.dart';
import '../l10n/language_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_buttons.dart';

/// "15/12/2026" — numbers only, readable in every language.
String formatDate(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

String formatDateTime(DateTime d) =>
    '${formatDate(d)}, ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Asks the user to confirm. Returns true only if they pressed [confirmLabel].
Future<bool> confirmAction(
  BuildContext context, {
  required String message,
  required String confirmLabel,
  bool danger = false,
}) async {
  final s = context.strings;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.warmWhite,
      content: Text(message, style: Theme.of(ctx).textTheme.bodyLarge),
      actionsPadding: const EdgeInsets.all(AppSpacing.md),
      actions: [
        PrimaryButton(label: confirmLabel, danger: danger, onPressed: () => Navigator.pop(ctx, true)),
        const SizedBox(height: AppSpacing.sm),
        SecondaryButton(label: s.cancel, onPressed: () => Navigator.pop(ctx, false)),
      ],
    ),
  );
  return result ?? false;
}

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.optional = false,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted)),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
                icon: const Icon(Icons.calendar_today_rounded),
                label: Text(value == null ? s.chooseDate : formatDate(value!)),
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: value ?? now,
                    firstDate: DateTime(now.year - 5),
                    lastDate: DateTime(now.year + 2),
                  );
                  if (picked != null) onChanged(picked);
                },
              ),
            ),
            if (optional && value != null)
              IconButton(tooltip: s.cancel, icon: const Icon(Icons.close_rounded), onPressed: () => onChanged(null)),
          ],
        ),
      ],
    );
  }
}

Future<void> showLanguagePicker(BuildContext context) {
  final controller = LanguageScope.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final s = ctx.strings;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.chooseLanguage, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              for (final language in AppLanguage.values) ...[
                LanguageOption(
                  language: language,
                  selected: controller.value == language,
                  onTap: () async {
                    await controller.setLanguage(language);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class LanguageOption extends StatelessWidget {
  const LanguageOption({super.key, required this.language, required this.selected, required this.onTap});

  final AppLanguage language;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? AppColors.paleGreen : AppColors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: BorderSide(color: selected ? AppColors.forestGreen : AppColors.border, width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(language.nativeName, style: theme.textTheme.titleLarge),
                      if (language.englishHint != language.nativeName)
                        Text(
                          language.englishHint,
                          style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
                        ),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: selected ? AppColors.forestGreen : AppColors.softGreen,
                  size: 28,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => showLanguagePicker(context),
    icon: const Icon(Icons.translate_rounded),
    label: Text(context.language.nativeName),
  );
}

/// Shows a photo stored in the encrypted database.
///
/// [decodeWidth] decodes the JPEG at a small size, so lists of thumbnails
/// don't fill the memory of low-end phones with full-size photos.
class StoredPhoto extends StatefulWidget {
  const StoredPhoto({super.key, required this.photoId, this.decodeWidth = 300, this.height});

  final int photoId;
  final int decodeWidth;
  final double? height;

  @override
  State<StoredPhoto> createState() => _StoredPhotoState();
}

class _StoredPhotoState extends State<StoredPhoto> {
  Future<Uint8List?>? _bytes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bytes ??= context.services.wounds.photo(widget.photoId);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: SizedBox(
        height: widget.height,
        child: FutureBuilder<Uint8List?>(
          future: _bytes,
          builder: (context, snap) {
            final bytes = snap.data;
            if (bytes == null) {
              return const ColoredBox(
                color: AppColors.paleGreen,
                child: Center(child: Icon(Icons.image_outlined, color: AppColors.softGreen, size: 40)),
              );
            }
            return Image.memory(bytes, fit: BoxFit.cover, cacheWidth: widget.decodeWidth, gaplessPlayback: true);
          },
        ),
      ),
    );
  }
}
