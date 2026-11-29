/// Validation for the profile setup form.
///
/// Kept apart from the screen so the rules can be tested directly.
library;

import '../../core/locale/digits.dart';
import '../../l10n/app_localizations.dart';
import 'profile_notifier.dart';

/// symptom_duration_months is an int4. Without a ceiling, a long enough
/// number parsed fine in Dart and then failed the save as an overflow.
const int maxSymptomDurationMonths = 1200;

/// Reads the symptom duration as typed, in ASCII or Kannada digits.
int? parseSymptomDuration(String? value) => parseLocalInt(value);

String? validateSymptomDuration(String? value, AppLocalizations l10n) {
  final duration = parseSymptomDuration(value);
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
final RegExp _namePattern = RegExp(
  r"^[\p{L}\p{M}\u200C\u200D .'-]+$",
  unicode: true,
);

/// Was `^[A-Za-z .'-]+$`, which refused every Kannada name and any accented
/// one, though sign-up accepts them.
String? validateProfileName(String? value, AppLocalizations l10n) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return l10n.enterYourName;
  if (!_namePattern.hasMatch(name)) return l10n.invalidNameFormat;
  return null;
}

/// Plausible adult ranges. Wide on purpose: these catch a slipped digit or a
/// value in the wrong unit, not anyone's real measurements.
const double minHeightCm = 50;
const double maxHeightCm = 250;
const double minWeightKg = 20;
const double maxWeightKg = 300;

final RegExp _decimalPattern = RegExp(r'^\d+(\.\d+)?$');

/// Reads a height or weight as typed, "62.5" or "62,5", in ASCII or Kannada
/// digits. Null for a blank field and for anything that is not a plain
/// positive decimal, including the "NaN" and "Infinity" that double.tryParse
/// would otherwise accept.
double? parseMeasurement(String? value) {
  final text = toAsciiDigits(value ?? '').trim().replaceAll(',', '.');
  if (!_decimalPattern.hasMatch(text)) return null;
  final number = double.tryParse(text);
  return (number != null && number.isFinite) ? number : null;
}

String? _validateMeasurement(
  String? value,
  double min,
  double max,
  String outOfRange,
  AppLocalizations l10n,
) {
  if ((value ?? '').trim().isEmpty) return null; // Optional.
  final number = parseMeasurement(value);
  if (number == null) return l10n.enterValidNumber;
  if (number < min || number > max) return outOfRange;
  return null;
}

String? validateHeightCm(String? value, AppLocalizations l10n) =>
    _validateMeasurement(
      value,
      minHeightCm,
      maxHeightCm,
      l10n.heightOutOfRange,
      l10n,
    );

String? validateWeightKg(String? value, AppLocalizations l10n) =>
    _validateMeasurement(
      value,
      minWeightKg,
      maxWeightKg,
      l10n.weightOutOfRange,
      l10n,
    );
