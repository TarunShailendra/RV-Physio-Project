import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import '../../l10n/app_localizations.dart';
import '../../l10n/app_localizations_kn.dart';
import 'digits.dart';

/// The localization delegates the app runs with, in place of
/// [AppLocalizations.localizationsDelegates].
///
/// Identical to the generated list except that Kannada shows Kannada digits:
/// the app's own strings through [KannadaDigitLocalizations], and the
/// framework's dates and numbers (the date of birth picker) through
/// [KannadaDigitMaterialLocalizations]. English is untouched.
const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates =
    <LocalizationsDelegate<dynamic>>[
      _AppLocalizationsDelegate(),
      _MaterialLocalizationsDelegate(),
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ];

/// The Kannada strings with every inserted number in Kannada digits.
///
/// gen-l10n inserts a placeholder with toString(), which is always ASCII, so
/// each method with a placeholder is overridden here. The digits written
/// into the strings themselves are Kannada in app_kn.arb already.
///
/// A new string with a placeholder needs an override here too;
/// test/kannada_digits_test.dart fails until it has one.
class KannadaDigitLocalizations extends AppLocalizationsKn {
  KannadaDigitLocalizations([super.locale]);

  @override
  String weekXofY(Object currentWeek, Object totalWeeks) =>
      toKannadaDigits(super.weekXofY(currentWeek, totalWeeks));

  @override
  String week(Object week) => toKannadaDigits(super.week(week));

  @override
  String iciqComparison(Object post, Object pre) =>
      toKannadaDigits(super.iciqComparison(post, pre));

  @override
  String weekNumber(Object week) => toKannadaDigits(super.weekNumber(week));

  @override
  String weekProgress(Object currentWeek, Object totalWeeks) =>
      toKannadaDigits(super.weekProgress(currentWeek, totalWeeks));

  @override
  String weekDifficulty(Object difficulty, Object weekNumber) =>
      toKannadaDigits(super.weekDifficulty(difficulty, weekNumber));

  @override
  String completedCount(Object completed, Object total) =>
      toKannadaDigits(super.completedCount(completed, total));

  @override
  String seconds(Object seconds) => toKannadaDigits(super.seconds(seconds));

  @override
  String minutesAndSeconds(Object minutes, Object seconds) =>
      toKannadaDigits(super.minutesAndSeconds(minutes, seconds));

  @override
  String iqolAnsweredCount(Object answered, Object total) =>
      toKannadaDigits(super.iqolAnsweredCount(answered, total));

  @override
  String assessmentStep(Object step, Object total) =>
      toKannadaDigits(super.assessmentStep(step, total));

  @override
  String childbirthPainLevel(Object level) =>
      toKannadaDigits(super.childbirthPainLevel(level));

  @override
  String dayNumber(int day) => toKannadaDigits(super.dayNumber(day));

  @override
  String itemsDoneOfTotal(int done, int total) =>
      toKannadaDigits(super.itemsDoneOfTotal(done, total));

  @override
  String daysDoneOfTotal(int done, int total) =>
      toKannadaDigits(super.daysDoneOfTotal(done, total));

  @override
  String weeksDoneOfTotal(int done, int total) =>
      toKannadaDigits(super.weeksDoneOfTotal(done, total));

  @override
  String dayDoneTitle(int day) => toKannadaDigits(super.dayDoneTitle(day));

  @override
  String weekDoneTitle(int week) => toKannadaDigits(super.weekDoneTitle(week));

  @override
  String repsOnly(int reps) => toKannadaDigits(super.repsOnly(reps));

  @override
  String repsAndHold(int reps, int hold) =>
      toKannadaDigits(super.repsAndHold(reps, hold));

  @override
  String setsLabel(int sets) => toKannadaDigits(super.setsLabel(sets));

  @override
  String daysOfTotal(int done, int total) =>
      toKannadaDigits(super.daysOfTotal(done, total));

  @override
  String exerciseRepProgress(int current, int total) =>
      toKannadaDigits(super.exerciseRepProgress(current, total));

  @override
  String setOfTotal(int current, int total) =>
      toKannadaDigits(super.setOfTotal(current, total));

  @override
  String iqolItemScore(int value) =>
      toKannadaDigits(super.iqolItemScore(value));

  // confirmEmailMessage is deliberately not overridden: its placeholder is
  // the patient's email address, whose digits must stay as typed.
}

/// [AppLocalizations.delegate], except that Kannada loads
/// [KannadaDigitLocalizations].
class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(
      locale.languageCode == 'kn'
          ? KannadaDigitLocalizations()
          : lookupAppLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.delegate.isSupported(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

/// Flutter's Kannada Material strings with dates and numbers in Kannada
/// digits.
///
/// Built from the same formats [GlobalMaterialLocalizations.delegate] uses
/// for Kannada; only the digits of what they produce change. Dates typed into
/// the picker's text mode are read in either digit set.
class KannadaDigitMaterialLocalizations extends MaterialLocalizationKn {
  KannadaDigitMaterialLocalizations()
    : super(
        fullYearFormat: intl.DateFormat.y('kn'),
        compactDateFormat: intl.DateFormat.yMd('kn'),
        shortDateFormat: intl.DateFormat.yMMMd('kn'),
        mediumDateFormat: intl.DateFormat.MMMEd('kn'),
        longDateFormat: intl.DateFormat.yMMMMEEEEd('kn'),
        yearMonthFormat: intl.DateFormat.yMMMM('kn'),
        shortMonthDayFormat: intl.DateFormat.MMMd('kn'),
        decimalFormat: intl.NumberFormat.decimalPattern('kn'),
        twoDigitZeroPaddedFormat: intl.NumberFormat('00', 'kn'),
      );

  @override
  String formatHour(
    TimeOfDay timeOfDay, {
    bool alwaysUse24HourFormat = false,
  }) => toKannadaDigits(
    super.formatHour(timeOfDay, alwaysUse24HourFormat: alwaysUse24HourFormat),
  );

  @override
  String formatMinute(TimeOfDay timeOfDay) =>
      toKannadaDigits(super.formatMinute(timeOfDay));

  @override
  String formatYear(DateTime date) => toKannadaDigits(super.formatYear(date));

  @override
  String formatCompactDate(DateTime date) =>
      toKannadaDigits(super.formatCompactDate(date));

  @override
  String formatShortDate(DateTime date) =>
      toKannadaDigits(super.formatShortDate(date));

  @override
  String formatMediumDate(DateTime date) =>
      toKannadaDigits(super.formatMediumDate(date));

  @override
  String formatFullDate(DateTime date) =>
      toKannadaDigits(super.formatFullDate(date));

  @override
  String formatMonthYear(DateTime date) =>
      toKannadaDigits(super.formatMonthYear(date));

  @override
  String formatShortMonthDay(DateTime date) =>
      toKannadaDigits(super.formatShortMonthDay(date));

  @override
  String formatDecimal(int number) =>
      toKannadaDigits(super.formatDecimal(number));

  @override
  DateTime? parseCompactDate(String? inputString) => super.parseCompactDate(
    inputString == null ? null : toAsciiDigits(inputString),
  );
}

/// [GlobalMaterialLocalizations.delegate], except that Kannada loads
/// [KannadaDigitMaterialLocalizations].
class _MaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _MaterialLocalizationsDelegate();

  static KannadaDigitMaterialLocalizations? _kannada;

  @override
  bool isSupported(Locale locale) =>
      GlobalMaterialLocalizations.delegate.isSupported(locale);

  @override
  Future<MaterialLocalizations> load(Locale locale) {
    final stock = GlobalMaterialLocalizations.delegate.load(locale);
    if (locale.languageCode != 'kn') return stock;
    // Loading the stock translation first is what loads intl's Kannada date
    // symbols, which the formats above need. It completes synchronously.
    return stock.then<MaterialLocalizations>(
      (_) => _kannada ??= KannadaDigitMaterialLocalizations(),
    );
  }

  @override
  bool shouldReload(_MaterialLocalizationsDelegate old) => false;
}
