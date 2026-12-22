import 'dart:math';

/// Numeric Patient IDs: generation, checking and display.
///
/// FORMAT (v2): exactly 6 digits, kept as a String so leading zeros are
/// never lost ("004219" stays "004219"). All 1,000,000 combinations are
/// usable — there is no check digit, so no part of the space is wasted.
///
/// UNIQUENESS: guaranteed only on THIS phone (the generator re-draws until
/// the ID is unused here). Two offline phones can produce the same ID;
/// with 1,000,000 IDs this becomes likely once a few hundred patients are
/// registered across many phones. Records therefore also carry an internal
/// UUID, which is the real identity. Any future server must not rely on the
/// 6-digit ID being globally unique. See docs/DECISIONS.md.
///
/// SECURITY: an ID is an identifier, NOT a password. It only re-opens
/// records already stored on the same phone.
///
/// LEGACY: patients registered before v2 have a 10-digit ID; those are still
/// accepted when typed in (see [isLegacy]).
abstract final class PatientId {
  static const int length = 6;
  static const int legacyLength = 10;
  static const int _space = 1000000;

  /// Creates a new 6-digit ID that [isTaken] says is not in use yet.
  static Future<String> generate(
    Future<bool> Function(String id) isTaken, {
    Random? random,
    int maxAttempts = 200,
  }) async {
    final rng = random ?? Random.secure();
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final id = rng.nextInt(_space).toString().padLeft(length, '0');
      if (!await isTaken(id)) return id;
    }
    throw StateError('Could not generate a free Patient ID.');
  }

  /// Removes spaces/dashes a user may have typed.
  static String normalise(String input) => input.replaceAll(RegExp(r'[^0-9]'), '');

  /// True for exactly six digits (leading zeros allowed).
  static bool isValid(String id) => RegExp(r'^[0-9]{6}$').hasMatch(id);

  /// True for a pre-v2 ten-digit ID.
  static bool isLegacy(String id) => RegExp(r'^[1-9][0-9]{9}$').hasMatch(id);

  /// "004219" → "004 219" (easier to read and copy).
  static String format(String id) => id.length == length ? '${id.substring(0, 3)} ${id.substring(3)}' : id;

  /// "004219" → "0 0 4, 2 1 9" so text-to-speech reads digit by digit.
  static String forSpeech(String id) {
    final digits = id.split('');
    if (digits.length != length) return digits.join(' ');
    return '${digits.sublist(0, 3).join(' ')}, ${digits.sublist(3).join(' ')}';
  }

  /// Random RFC-4122 version-4 UUID — the internal, permanent patient identity.
  static String newUuid([Random? random]) {
    final rng = random ?? Random.secure();
    final b = List<int>.generate(16, (_) => rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }
}
