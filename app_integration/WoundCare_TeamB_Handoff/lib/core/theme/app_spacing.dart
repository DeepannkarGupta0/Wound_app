/// Spacing, sizes and corner radii used across the app.
///
/// Using a small fixed scale (4, 8, 16, 24, 32) keeps layouts tidy and
/// stops every screen from inventing its own padding values.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;

  /// Minimum height/width of anything the user can tap (accessibility rule).
  static const double minTouchTarget = 48;

  static const double buttonHeight = 56;

  static const double radiusMd = 14;
  static const double radiusLg = 20;

  /// Content never grows wider than this, so tablets and desktop look tidy.
  static const double maxContentWidth = 600;
}
