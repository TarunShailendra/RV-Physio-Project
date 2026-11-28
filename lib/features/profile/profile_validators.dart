/// Validation for the profile setup form.
///
/// Kept apart from the screen so the rules can be tested directly.
library;

import '../../l10n/app_localizations.dart';
import 'profile_notifier.dart';

/// symptom_duration_months is an int4. Without a ceiling, a long enough
/// number parsed fine in Dart and then failed the save as an overflow.
const int maxSymptomDurationMonths = 1200;

String? validateSymptomDuration(String? value, AppLocalizations l10n) {
  final duration = int.tryParse(value?.trim() ?? '');
  if (duration == null) return l10n.enterValidDuration;
  if (duration < 0) return l10n.durationCannotBeNegative;
  if (duration > maxSymptomDurationMonths) return l10n.durationOutOfRange;
  return null;
}

/// A message a patient can act on, for why a profile load or save failed.
String profileFailureMessage(ProfileFailure failure, AppLocalizations l10n) {
  switch (failure) {
    case ProfileFailure.network:
      return l10n.networkUnavailable;
    case ProfileFailure.none:
    case ProfileFailure.unknown:
      return l10n.somethingWentWrong;
  }
}
