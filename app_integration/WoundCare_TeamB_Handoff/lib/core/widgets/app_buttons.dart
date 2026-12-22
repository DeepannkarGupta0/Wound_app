import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// The one main action on a screen (dark green, full width).
/// Pass `onPressed: null` to show it disabled.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.icon, required this.onPressed, this.danger = false});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  /// Red version, only for permanent deletion.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, textAlign: TextAlign.center);
    final style = danger
        ? FilledButton.styleFrom(backgroundColor: AppColors.alertRed, foregroundColor: AppColors.white)
        : null;
    return SizedBox(
      width: double.infinity,
      child: icon == null
          ? FilledButton(onPressed: onPressed, style: style, child: text)
          : FilledButton.icon(onPressed: onPressed, style: style, icon: Icon(icon, size: 26), label: text),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, this.icon, required this.onPressed});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, textAlign: TextAlign.center);
    return SizedBox(
      width: double.infinity,
      child: icon == null
          ? OutlinedButton(onPressed: onPressed, child: text)
          : OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon, size: 24), label: text),
    );
  }
}
