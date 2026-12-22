import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'app_strings.dart';

/// Holds the currently selected language and tells listeners when it changes.
class LanguageController extends ValueNotifier<AppLanguage> {
  LanguageController(super.initial, {this.onChanged});

  final Future<void> Function(AppLanguage language)? onChanged;

  Future<void> setLanguage(AppLanguage language) async {
    value = language;
    await onChanged?.call(language);
  }
}

class LanguageScope extends InheritedNotifier<LanguageController> {
  const LanguageScope({super.key, required LanguageController controller, required super.child})
    : super(notifier: controller);

  static LanguageController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LanguageScope>();
    assert(scope != null, 'No LanguageScope found above this widget.');
    return scope!.notifier!;
  }
}

/// Shortcuts so any widget can write `context.strings.checkMyWound`.
extension LanguageContext on BuildContext {
  AppLanguage get language => LanguageScope.of(this).value;
  AppStrings get strings => AppStrings.of(language);
}
