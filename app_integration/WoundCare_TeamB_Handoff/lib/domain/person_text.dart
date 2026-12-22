import 'package:flutter/services.dart';

/// Rules for the patient's Name and Village: letters (English or
/// Devanagari, including vowel signs) and single spaces between words.
/// Digits, punctuation, symbols and emojis are not allowed.
abstract final class PersonText {
  static final _allowedChar = RegExp(r'(?=[\p{Script=Latin}\p{Script=Devanagari}])[\p{L}\p{Mn}\p{Mc}]', unicode: true);
  static final _valid = RegExp(
    r'^(?:(?=[\p{Script=Latin}\p{Script=Devanagari}])[\p{L}\p{Mn}\p{Mc}])+'
    r'(?: (?:(?=[\p{Script=Latin}\p{Script=Devanagari}])[\p{L}\p{Mn}\p{Mc}])+)*$',
    unicode: true,
  );

  /// Trims the ends and turns any run of whitespace into one space.
  static String clean(String input) => input.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// True when [input], after [clean], is letters and single spaces only.
  static bool isValid(String input) => _valid.hasMatch(clean(input));

  /// Keeps allowed letters, turns whitespace into single spaces and drops a
  /// leading space. A trailing space is kept so the next word can be typed.
  static String filter(String input) {
    final out = StringBuffer();
    var lastWasSpace = true;
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      if (_allowedChar.hasMatch(ch)) {
        out.write(ch);
        lastWasSpace = false;
      } else if (ch.trim().isEmpty && !lastWasSpace) {
        out.write(' ');
        lastWasSpace = true;
      }
    }
    return out.toString();
  }

  /// True when [input] contains something other than letters and whitespace.
  static bool hasDisallowed(String input) => input.runes.any((r) {
    final ch = String.fromCharCode(r);
    return ch.trim().isNotEmpty && !_allowedChar.hasMatch(ch);
  });
}

/// Applies [PersonText.filter] to every edit, typed or pasted.
/// [onChecked] reports whether this edit contained a disallowed character.
class PersonTextInputFormatter extends TextInputFormatter {
  PersonTextInputFormatter({this.onChecked});

  final void Function(bool rejected)? onChecked;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    onChecked?.call(PersonText.hasDisallowed(newValue.text));
    final filtered = PersonText.filter(newValue.text);
    if (filtered == newValue.text) return newValue;
    final end = newValue.selection.end.clamp(0, newValue.text.length);
    final offset = PersonText.filter(newValue.text.substring(0, end)).length;
    return TextEditingValue(
      text: filtered,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
