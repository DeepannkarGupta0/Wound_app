import 'package:material_ui/material_ui.dart';

/// The WoundCare colour palette.
///
/// Every colour in the app comes from here, so the look stays consistent.
/// Never write `Color(0xFF...)` inside a screen — add a named colour here.
abstract final class AppColors {
  // Brand palette (agreed in the project design brief).
  static const warmWhite = Color(0xFFF8F9F5); // page background
  static const paleGreen = Color(0xFFEAF5EF); // soft surfaces, highlights
  static const softGreen = Color(0xFFBBDCCB); // selected states, borders
  static const forestGreen = Color(0xFF174C38); // main brand colour, buttons
  static const warningAmber = Color(0xFFE8B547); // warnings (use as background, not text)
  static const alertRed = Color(0xFFC74747); // urgent alerts only

  static const white = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1C2B24); // main text — very dark green-grey
  static const inkMuted = Color(0xFF4F5F57); // secondary text, still readable
  static const border = Color(0xFFD5E2DA); // thin card outlines
  static const cameraBackdrop = Color(0xFF14201A); // dark area behind camera preview
}
