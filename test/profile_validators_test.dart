import 'package:flutter_test/flutter_test.dart';
import 'package:telerehab_app/features/profile/profile_validators.dart';
import 'package:telerehab_app/l10n/app_localizations_en.dart';

void main() {
  final l10n = AppLocalizationsEn();

  group('validateProfileName', () {
    // Sign-up takes any non-empty name, and profile setup used to allow only
    // A-Z, so a patient who signed up as ಆಶಾ or José could not save their
    // profile without changing their name.
    test('kannada_and_accented_names_are_accepted', () {
      for (final name in [
        'ಆಶಾ ರಾವ್',
        'ಶ್ರೀ',
        'José Álvarez',
        'Zoë',
        "Mary-Jane O'Neil",
        'A. Kumar',
      ]) {
        expect(validateProfileName(name, l10n), isNull, reason: name);
      }
    });

    test('a blank name is refused', () {
      expect(validateProfileName('   ', l10n), l10n.enterYourName);
      expect(validateProfileName(null, l10n), l10n.enterYourName);
    });

    test('digits and symbols are still refused', () {
      for (final name in ['Asha 2', 'asha@example.com', '<script>']) {
        expect(
          validateProfileName(name, l10n),
          l10n.invalidNameFormat,
          reason: name,
        );
      }
    });
  });

  group('validateSymptomDuration', () {
    test('accepts 0 to 1200 months', () {
      for (final value in ['0', '12', '1200']) {
        expect(validateSymptomDuration(value, l10n), isNull, reason: value);
      }
    });

    test('refuses what the int4 column or common sense cannot hold', () {
      expect(validateSymptomDuration('1201', l10n), l10n.durationOutOfRange);
      expect(
        validateSymptomDuration('99999999999', l10n),
        l10n.durationOutOfRange,
      );
      expect(
        validateSymptomDuration('-1', l10n),
        l10n.durationCannotBeNegative,
      );
      expect(validateSymptomDuration('ten', l10n), l10n.enterValidDuration);
    });
  });
  group('height and weight', () {
    test('decimals_are_accepted_and_text_or_nan_is_refused', () {
      expect(validateWeightKg('62.5', l10n), isNull);
      expect(parseMeasurement('62.5'), 62.5);
      expect(parseMeasurement(' 62,5 '), 62.5, reason: 'a decimal comma');
      expect(validateHeightCm('165', l10n), isNull);

      for (final value in ['abc', 'NaN', 'Infinity', '-60', '1e2', '6 2']) {
        expect(
          validateWeightKg(value, l10n),
          l10n.enterValidNumber,
          reason: value,
        );
        expect(parseMeasurement(value), isNull, reason: value);
      }
    });

    test('both are optional', () {
      expect(validateHeightCm('', l10n), isNull);
      expect(validateWeightKg(null, l10n), isNull);
      expect(parseMeasurement('  '), isNull);
    });

    test('implausible values are refused', () {
      expect(validateHeightCm('5', l10n), l10n.heightOutOfRange);
      expect(validateHeightCm('1650', l10n), l10n.heightOutOfRange);
      expect(validateWeightKg('0', l10n), l10n.weightOutOfRange);
      expect(validateWeightKg('650', l10n), l10n.weightOutOfRange);
    });
  });
}
