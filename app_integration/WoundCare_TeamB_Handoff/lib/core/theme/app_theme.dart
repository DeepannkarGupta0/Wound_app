import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_spacing.dart';

abstract final class AppTheme {
  /// Large, readable type. Line heights are generous (1.4–1.5) because
  /// Devanagari letters have marks above and below the line that get
  /// clipped when lines are packed too tightly.
  static const _textTheme = TextTheme(
    headlineMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.3),
    headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.35),
    titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, height: 1.35),
    titleMedium: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.4),
    bodyLarge: TextStyle(fontSize: 18, height: 1.5),
    bodyMedium: TextStyle(fontSize: 16, height: 1.5),
    bodySmall: TextStyle(fontSize: 14, height: 1.45),
    labelLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.3),
    labelMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.3),
  );

  static ThemeData light() {
    // fromSeed fills in the dozens of colour roles Material needs; we then
    // pin the important ones to our exact brand colours.
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.forestGreen).copyWith(
      primary: AppColors.forestGreen,
      onPrimary: AppColors.white,
      primaryContainer: AppColors.paleGreen,
      onPrimaryContainer: AppColors.forestGreen,
      secondary: AppColors.forestGreen,
      onSecondary: AppColors.white,
      secondaryContainer: AppColors.softGreen,
      onSecondaryContainer: AppColors.forestGreen,
      tertiary: AppColors.warningAmber,
      onTertiary: AppColors.ink,
      error: AppColors.alertRed,
      onError: AppColors.white,
      surface: AppColors.warmWhite,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkMuted,
      surfaceContainerLowest: AppColors.white,
      surfaceContainerLow: AppColors.white,
      surfaceContainer: AppColors.white,
      outline: AppColors.border,
      outlineVariant: AppColors.border,
      surfaceTint: Colors.transparent, // no tinted "elevation" overlays
    );

    final textTheme = _textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);

    const buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppSpacing.radiusMd)));
    const buttonSize = Size(AppSpacing.minTouchTarget, AppSpacing.buttonHeight);
    const buttonPadding = EdgeInsets.symmetric(horizontal: AppSpacing.lg);

    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.warmWhite,
      textTheme: textTheme,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      // Simple ripple: cheaper to draw than the default sparkle on low-end phones.
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarThemeData(
        backgroundColor: AppColors.warmWhite,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: textTheme.titleLarge,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: AppColors.white,
        indicatorColor: AppColors.softGreen,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.forestGreen : AppColors.inkMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(size: 28, color: selected ? AppColors.forestGreen : AppColors.inkMuted);
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
          backgroundColor: AppColors.forestGreen,
          foregroundColor: AppColors.white,
          // Default disabled colours are very faint; keep them readable.
          disabledBackgroundColor: AppColors.border,
          disabledForegroundColor: AppColors.inkMuted,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
          foregroundColor: AppColors.forestGreen,
          side: const BorderSide(color: AppColors.softGreen, width: 1.5),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          foregroundColor: AppColors.forestGreen,
          textStyle: textTheme.labelLarge,
        ),
      ),
      listTileTheme: ListTileThemeData(
        minVerticalPadding: 12,
        iconColor: AppColors.forestGreen,
        textColor: AppColors.ink,
        titleTextStyle: textTheme.titleMedium,
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.warmWhite,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusLg))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        // Float above the full-width main button at the bottom of screens,
        // so a message never hides the screen's primary action.
        insetPadding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 96),
        backgroundColor: AppColors.ink,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: AppColors.white),
      ),
    );
  }
}
