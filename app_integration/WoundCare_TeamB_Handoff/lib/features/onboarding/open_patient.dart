import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/l10n/language_scope.dart';
import '../../data/models.dart';

/// Opens a patient's records: remembers them on this phone (15-day lock
/// starts), closes the onboarding pages and shows Home. The language in use
/// right now becomes their saved preference.
Future<void> openPatientRecords(BuildContext context, Patient patient) async {
  final services = context.services;
  final session = context.sessionNoListen;
  final language = LanguageScope.of(context).value;
  final navigator = Navigator.of(context);

  var current = patient;
  if (patient.language != language) {
    current = await services.patients.update(patient.copyWith(language: language));
  }
  navigator.popUntil((route) => route.isFirst);
  await session.open(current);
}
