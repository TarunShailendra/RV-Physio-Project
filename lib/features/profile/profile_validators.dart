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

/// Letters in any script, the marks that combine with them (Kannada vowel
/// signs and viramas are marks), the joiners Kannada text can carry, and the
/// punctuation names use.
final RegExp _namePattern = RegExp(r"^[\p{L}\p{M}\u200C\u200D .'-]+$", unicode: true);

/// Was `^[A-Za-z .'-]+$`, which refused every Kannada name and any accented
/// one, though sign-up accepts them.
String? validateProfileName(String? value, AppLocalizations l10n) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return l10n.enterYourName;
  if (!_namePattern.hasMatch(name)) return l10n.invalidNameFormat;
  return null;
}
