import 'package:flutter/widgets.dart';

/// Kannada digits for the numbers the app shows, and back again for the
/// numbers a patient types.
///
/// intl formats Kannada dates and numbers with Latin digits, and gen-l10n
/// inserts placeholders with toString(), so neither produces ೦-೯ on its own.
/// Everything here is display-only: what is stored, sent to Supabase, parsed
/// or used as a key stays ASCII.

const int _asciiZero = 0x30;
const int _kannadaZero = 0x0CE6;

/// Replaces every ASCII digit in [text] with the Kannada digit of the same
/// value. Everything else is left as it is.
String toKannadaDigits(String text) =>
    _shiftDigits(text, _asciiZero, _kannadaZero);

/// Replaces every Kannada digit in [text] with the ASCII digit of the same
/// value, so input typed on a Kannada keyboard parses and stores as ASCII.
String toAsciiDigits(String text) =>
    _shiftDigits(text, _kannadaZero, _asciiZero);

String _shiftDigits(String text, int fromZero, int toZero) {
  final units = text.codeUnits;
  List<int>? out;
  for (var i = 0; i < units.length; i++) {
    final digit = units[i] - fromZero;
    if (digit >= 0 && digit <= 9) {
      out ??= List<int>.of(units);
      out[i] = toZero + digit;
    }
  }
  return out == null ? text : String.fromCharCodes(out);
}

/// Whether [localeName] ('kn', 'kn_IN', 'kn-IN') is one that shows Kannada
/// digits.
bool usesKannadaDigits(String? localeName) {
  if (localeName == null) return false;
  final language = localeName.split(RegExp('[_-]')).first.toLowerCase();
  return language == 'kn';
}

/// [value] as text in the digits of [localeName].
String digitsForLocale(String? localeName, Object? value) {
  final text = value?.toString() ?? '';
  return usesKannadaDigits(localeName) ? toKannadaDigits(text) : text;
}

/// [value] as text in the digits of the locale [context] is showing.
///
/// For numbers the app computes or displays. Never for something the patient
/// typed as an identifier or free text, such as an email address or a phone
/// number, and never for anything stored or sent.
String localDigits(BuildContext context, Object? value) =>
    digitsForLocale(Localizations.maybeLocaleOf(context)?.toString(), value);

/// Parses an integer the patient typed in either digit set.
int? parseLocalInt(String? input) {
  if (input == null) return null;
  return int.tryParse(toAsciiDigits(input).trim());
}

/// Parses a decimal number the patient typed in either digit set.
double? parseLocalDouble(String? input) {
  if (input == null) return null;
  return double.tryParse(toAsciiDigits(input).trim());
}
