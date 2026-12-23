import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Photo-quality problems the Smart Photo Guide can detect.
enum QualityIssue { unreadable, tooDark, tooBright, blurry }

class QualityReport {
  const QualityReport({required this.issues, this.brightness = 0, this.sharpness = 0});

  final List<QualityIssue> issues;

  /// Average brightness 0 (black) – 255 (white).
  final double brightness;

  /// Variance of the Laplacian: higher = sharper edges.
  final double sharpness;

  /// Passing only means the PHOTO is usable. It says nothing about the wound.
  bool get passed => issues.isEmpty;

  /// Value saved with each assessment.
  String get statusKey => passed ? 'passed' : issues.map((i) => i.name).join(',');
}

/// Prepares a photo picked from the phone's gallery for the same flow as a
/// camera photo: fixes rotation from EXIF, shrinks very large images and
/// re-saves as a smaller JPEG so it fits the quality check and encrypted
/// history without using too much memory.
///
/// Runs in a background isolate (`compute`). Returns null if the file cannot
/// be read as an image.
Uint8List? preparePickedPhoto(Uint8List bytes) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
    if (decoded != null) decoded = img.bakeOrientation(decoded);
  } catch (_) {
    decoded = null;
  }
  if (decoded == null) return null;
  const maxSide = 1600;
  final longest = decoded.width > decoded.height ? decoded.width : decoded.height;
  if (longest > maxSide) {
    decoded = decoded.width >= decoded.height
        ? img.copyResize(decoded, width: maxSide, interpolation: img.Interpolation.average)
        : img.copyResize(decoded, height: maxSide, interpolation: img.Interpolation.average);
  }
  return img.encodeJpg(decoded, quality: 88);
}

/// Checks brightness and blur of a JPEG photo.
///
/// Runs in a background isolate (see `compute` in the camera screen) so the
/// screen does not freeze on slow phones.
///
/// ⚠ The thresholds are starting values. Tune them with real photos taken on
/// the low-end test phones (Milestone 10) and record the final values.
abstract final class ImageQuality {
  static const double minBrightness = 55;
  static const double maxBrightness = 215;
  static const double minSharpness = 40;

  /// Width the photo is shrunk to before measuring, so every phone camera
  /// gives comparable numbers and the check stays fast.
  static const int analysisWidth = 320;

  static QualityReport check(Uint8List jpegBytes) {
    // `scale: 4` decodes at quarter size — much faster and lighter on memory.
    // A damaged file can make the decoder throw, so treat that as unreadable.
    img.Image? decoded;
    try {
      decoded = img.decodeJpg(jpegBytes, scale: 4) ?? img.decodeImage(jpegBytes);
    } catch (_) {
      decoded = null;
    }
    if (decoded == null) {
      return const QualityReport(issues: [QualityIssue.unreadable]);
    }
    final small = decoded.width > analysisWidth ? img.copyResize(decoded, width: analysisWidth) : decoded;

    final w = small.width, h = small.height;
    final gray = Float64List(w * h);
    var sum = 0.0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = small.getPixel(x, y);
        final lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
        gray[y * w + x] = lum;
        sum += lum;
      }
    }
    final brightness = sum / (w * h);

    // Laplacian (4-neighbour) variance: blurry photos have weak edges.
    var lapSum = 0.0, lapSqSum = 0.0, n = 0;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final lap = gray[i - w] + gray[i + w] + gray[i - 1] + gray[i + 1] - 4 * gray[i];
        lapSum += lap;
        lapSqSum += lap * lap;
        n++;
      }
    }
    final mean = n == 0 ? 0.0 : lapSum / n;
    final sharpness = n == 0 ? 0.0 : lapSqSum / n - mean * mean;

    final issues = <QualityIssue>[
      if (brightness < minBrightness) QualityIssue.tooDark,
      if (brightness > maxBrightness) QualityIssue.tooBright,
      // A very dark photo always looks "blurry"; report only the darkness.
      if (sharpness < minSharpness && brightness >= minBrightness) QualityIssue.blurry,
    ];
    return QualityReport(issues: issues, brightness: brightness, sharpness: sharpness);
  }
}
