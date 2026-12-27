import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telerehab_app/core/locale/app_localizations_delegates.dart';
import 'package:telerehab_app/core/locale/digits.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

final _ascii = RegExp('[0-9]');
final _kannada = RegExp('[೦-೯]');

/// Every string in app_kn.arb with a placeholder, called with numbers.
///
/// Must list exactly the placeholder keys of app_kn.arb, so a new string with
/// a placeholder cannot be added without also being checked here. Each call
/// passes numbers with every digit, so a missing override in
/// KannadaDigitLocalizations shows up as ASCII digits in the output.
final Map<String, String Function(AppLocalizations)> _placeholderCalls = {
  'weekXofY': (l) => l.weekXofY(1234567890, 1234567890),
  'week': (l) => l.week(1234567890),
  'iciqComparison': (l) => l.iciqComparison(1234567890, 1234567890),
  'weekNumber': (l) => l.weekNumber(1234567890),
  'weekProgress': (l) => l.weekProgress(1234567890, 1234567890),
  'weekDifficulty': (l) => l.weekDifficulty('Endurance', 1234567890),
  'completedCount': (l) => l.completedCount(1234567890, 1234567890),
  'seconds': (l) => l.seconds(1234567890),
  'minutesAndSeconds': (l) => l.minutesAndSeconds(1234567890, 1234567890),
  'iqolAnsweredCount': (l) => l.iqolAnsweredCount(1234567890, 1234567890),
  'assessmentStep': (l) => l.assessmentStep(1234567890, 1234567890),
  'childbirthPainLevel': (l) => l.childbirthPainLevel(1234567890),
  'dayNumber': (l) => l.dayNumber(1234567890),
  'itemsDoneOfTotal': (l) => l.itemsDoneOfTotal(1234567890, 1234567890),
  'daysDoneOfTotal': (l) => l.daysDoneOfTotal(1234567890, 1234567890),
  'weeksDoneOfTotal': (l) => l.weeksDoneOfTotal(1234567890, 1234567890),
  'dayDoneTitle': (l) => l.dayDoneTitle(1234567890),
  'weekDoneTitle': (l) => l.weekDoneTitle(1234567890),
  'repsOnly': (l) => l.repsOnly(1234567890),
  'repsAndHold': (l) => l.repsAndHold(1234567890, 1234567890),
  'setsLabel': (l) => l.setsLabel(1234567890),
  'daysOfTotal': (l) => l.daysOfTotal(1234567890, 1234567890),
  'exerciseRepProgress': (l) => l.exerciseRepProgress(1234567890, 1234567890),
  'setOfTotal': (l) => l.setOfTotal(1234567890, 1234567890),
  'iqolItemScore': (l) => l.iqolItemScore(1234567890),
};

/// Strings whose placeholder is something the patient typed, which keeps its
/// own digits. Each is called with a value holding ASCII digits.
final Map<String, String Function(AppLocalizations)> _typedTextCalls = {
  'confirmEmailMessage': (l) => l.confirmEmailMessage('asha1990@example.com'),
};

Map<String, dynamic> _readArb(String name) =>
    jsonDecode(File('lib/l10n/$name').readAsStringSync())
        as Map<String, dynamic>;

Future<T> _load<T>(Locale locale) async {
  final delegate = appLocalizationsDelegates.firstWhere(
    (d) => d.type == T && d.isSupported(locale),
  );
  return await delegate.load(locale) as T;
}

void main() {
  group('digit conversion', () {
    test('toKannadaDigits converts every ASCII digit and nothing else', () {
      expect(toKannadaDigits('0123456789'), '೦೧೨೩೪೫೬೭೮೯');
      expect(toKannadaDigits('Set 1 / 2 · 10s'), 'Set ೧ / ೨ · ೧೦s');
      expect(toKannadaDigits('ವಾರ'), 'ವಾರ');
      expect(toKannadaDigits(''), '');
    });

    test('toAsciiDigits converts every Kannada digit and nothing else', () {
      expect(toAsciiDigits('೦೧೨೩೪೫೬೭೮೯'), '0123456789');
      expect(toAsciiDigits('೧೬೫.೫'), '165.5');
      expect(toAsciiDigits('12 ಕಪ್'), '12 ಕಪ್');
    });

    test('the two are inverses', () {
      const text = 'ವಾರ 3 / 8 — 42% at 10:05';
      expect(toAsciiDigits(toKannadaDigits(text)), text);
    });

    test('only Kannada locales use Kannada digits', () {
      expect(usesKannadaDigits('kn'), isTrue);
      expect(usesKannadaDigits('kn_IN'), isTrue);
      expect(usesKannadaDigits('kn-IN'), isTrue);
      expect(usesKannadaDigits('en'), isFalse);
      expect(usesKannadaDigits('en_US'), isFalse);
      expect(usesKannadaDigits(null), isFalse);
      expect(digitsForLocale('kn', 42), '೪೨');
      expect(digitsForLocale('en', 42), '42');
      expect(digitsForLocale('kn', 12.5), '೧೨.೫');
    });

    test('typed numbers parse in either digit set', () {
      expect(parseLocalInt('೨'), 2);
      expect(parseLocalInt(' ೧೨ '), 12);
      expect(parseLocalInt('12'), 12);
      expect(parseLocalInt('1೨'), 12);
      expect(parseLocalInt('abc'), isNull);
      expect(parseLocalInt(null), isNull);
      expect(parseLocalDouble('೧೬೫.೫'), 165.5);
      expect(parseLocalDouble('62'), 62);
      expect(parseLocalDouble(''), isNull);
    });

    testWidgets('localDigits follows the locale on screen', (tester) async {
      late String kn;
      late String en;
      await tester.pumpWidget(
        Localizations(
          locale: const Locale('kn'),
          delegates: const [DefaultWidgetsLocalizations.delegate],
          child: Builder(
            builder: (context) {
              kn = localDigits(context, '3 / 10');
              return Localizations.override(
                context: context,
                locale: const Locale('en'),
                child: Builder(
                  builder: (context) {
                    en = localDigits(context, '3 / 10');
                    return const SizedBox();
                  },
                ),
              );
            },
          ),
        ),
      );
      expect(kn, '೩ / ೧೦');
      expect(en, '3 / 10');
    });
  });

  group('Kannada strings', () {
    test('the app runs with the Kannada-digit delegates', () {
      final source = File('lib/app.dart').readAsStringSync();
      expect(
        source,
        contains('localizationsDelegates: appLocalizationsDelegates'),
        reason:
            'AppLocalizations.localizationsDelegates shows Kannada numbers in '
            'ASCII digits.',
      );
    });

    test('no Kannada string has an ASCII digit written into it', () {
      final kn = _readArb('app_kn.arb');
      for (final entry in kn.entries) {
        if (entry.key.startsWith('@')) continue;
        expect(
          entry.value as String,
          isNot(contains(_ascii)),
          reason:
              '"${entry.key}" in app_kn.arb has ASCII digits. Write them as '
              'Kannada digits (೦೧೨೩೪೫೬೭೮೯).',
        );
      }
    });

    test('every string with a placeholder is checked below', () {
      final kn = _readArb('app_kn.arb');
      final withPlaceholders = {
        for (final entry in kn.entries)
          if (!entry.key.startsWith('@') &&
              RegExp(r'\{\w+\}').hasMatch(entry.value as String))
            entry.key,
      };
      expect(
        {..._placeholderCalls.keys, ..._typedTextCalls.keys},
        withPlaceholders,
        reason:
            'A Kannada string with a placeholder must be overridden in '
            'KannadaDigitLocalizations and added to _placeholderCalls, or, '
            'if the placeholder is something the patient typed, added to '
            '_typedTextCalls.',
      );
    });

    test('what the patient typed keeps its own digits', () async {
      final kn = await _load<AppLocalizations>(const Locale('kn'));
      for (final entry in _typedTextCalls.entries) {
        final text = entry.value(kn);
        expect(text, contains('asha1990@example.com'), reason: entry.key);
        expect(
          text.replaceAll('asha1990@example.com', ''),
          isNot(contains(_ascii)),
          reason: entry.key,
        );
      }
    });

    test('every inserted number comes out in Kannada digits', () async {
      final kn = await _load<AppLocalizations>(const Locale('kn'));
      expect(kn, isA<KannadaDigitLocalizations>());
      for (final entry in _placeholderCalls.entries) {
        final text = entry.value(kn);
        expect(
          text,
          isNot(contains(_ascii)),
          reason:
              '${entry.key} put ASCII digits into "$text". Override it in '
              'KannadaDigitLocalizations.',
        );
        expect(text, contains('೧೨೩೪೫೬೭೮೯೦'), reason: entry.key);
      }
    });

    test('English is unchanged', () async {
      final en = await _load<AppLocalizations>(const Locale('en'));
      expect(en.seconds(10), '10s');
      expect(en.week(3), 'W3');
      expect(en.daysDoneOfTotal(2, 5), '2 of 5 days completed');
      expect(en.time4pm, '4pm');
      for (final call in _placeholderCalls.values) {
        expect(call(en), isNot(contains(_kannada)));
      }
    });

    test('static Kannada strings read in Kannada digits', () async {
      final kn = await _load<AppLocalizations>(const Locale('kn'));
      expect(kn.time4pm, '೪pm');
      expect(kn.day1, 'ದಿನ ೧');
      expect(kn.week(1), 'W೧');
      expect(kn.seconds(10), '೧೦ ಸೆಕೆಂಡುಗಳು');
    });
  });

  group('Kannada Material strings', () {
    test('the date picker shows dates and numbers in Kannada digits', () async {
      final kn = await _load<MaterialLocalizations>(const Locale('kn'));
      final date = DateTime(1990, 3, 14);
      for (final text in [
        kn.formatDecimal(31),
        kn.formatYear(date),
        kn.formatCompactDate(date),
        kn.formatShortDate(date),
        kn.formatMediumDate(date),
        kn.formatFullDate(date),
        kn.formatMonthYear(date),
        kn.formatShortMonthDay(date),
        kn.formatTimeOfDay(const TimeOfDay(hour: 16, minute: 5)),
      ]) {
        expect(text, isNot(contains(_ascii)), reason: text);
        expect(text, contains(_kannada), reason: text);
      }
      expect(kn.formatYear(date), '೧೯೯೦');
      expect(kn.formatDecimal(31), '೩೧');
    });

    test('a date typed in either digit set is read', () async {
      final kn = await _load<MaterialLocalizations>(const Locale('kn'));
      final date = DateTime(1990, 3, 14);
      expect(kn.parseCompactDate(kn.formatCompactDate(date)), date);
      expect(
        kn.parseCompactDate(toAsciiDigits(kn.formatCompactDate(date))),
        date,
      );
    });

    test('English dates are unchanged', () async {
      final en = await _load<MaterialLocalizations>(const Locale('en'));
      expect(en.formatYear(DateTime(1990)), '1990');
      expect(en.formatDecimal(31), '31');
    });
  });
}
