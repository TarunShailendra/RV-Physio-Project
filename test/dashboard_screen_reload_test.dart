import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:telerehab_app/core/brand/rv_physio_logo.dart';
import 'package:telerehab_app/features/assessment/models/iciq_model.dart';
import 'package:telerehab_app/features/assessment/models/ipaq_model.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/dashboard/screens/dashboard_screen.dart';
import 'package:telerehab_app/features/exercise/protocols/protocol_lookup.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_exercise_log_store.dart';

/// A summary whose questionnaires arrive when the test says so.
class _Summary extends AssessmentSummaryNotifier {
  int retries = 0;

  @override
  Future<void> retryLoadIfFailed() async => retries++;

  void arrive({required ICIQModel iciq, required IPAQModel ipaq}) {
    this.iciq = iciq;
    this.ipaq = ipaq;
    assessmentsLoaded = true;
    notifyListeners();
  }
}

/// ICIQ score 4: the mild band.
const _mild = ICIQModel(leakFrequency: 1, leakAmount: 2, lifeInterference: 1);

const _failed =
    'Could not load your dashboard. Please check your connection and try '
    'again.';

void main() {
  final severe = protocolFor();
  final mildLow = protocolFor(
    severityBand: 'mild',
    activity: IPAQActivityLevel.low,
  );

  late FakeExerciseLogStore store;
  late DashboardNotifier dashboard;
  late _Summary summary;

  setUp(() {
    // Day 1 of week 1 done under the mild low protocol.
    store = FakeExerciseLogStore(
      rows: completedRows(
        week: 1,
        days: 1,
        itemsPerDay: mildLow.blockForWeek(1).items.length,
        protocol: mildLow,
      ),
    );
    dashboard = DashboardNotifier(store: store);
    summary = _Summary();
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    bool settle = true,
    TextScaler? textScaler,
  }) async {
    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(path: '/dashboard', builder: (_, _) => const DashboardScreen()),
        GoRoute(
          path: '/exercise',
          builder: (_, _) => const Text('Exercise route'),
        ),
        GoRoute(
          path: '/bladder-diary',
          builder: (_, _) => const Text('Diary route'),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DashboardNotifier>.value(value: dashboard),
          ChangeNotifierProvider<AssessmentSummaryNotifier>.value(
            value: summary,
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          builder: textScaler == null
              ? null
              : (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: textScaler),
                  child: child!,
                ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  testWidgets(
    'dashboard actions stay usable on a narrow phone with larger text',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpScreen(tester, textScaler: TextScaler.linear(1.6));
      expect(tester.takeException(), isNull);
      expect(find.text('Week 1 of 8'), findsOneWidget);

      final home = find.byType(DashboardScreen);
      final router = GoRouter.of(tester.element(home));
      final exercise = find.widgetWithText(FilledButton, 'Continue exercise');
      final diary = find.text('Log Bladder Diary');
      expect(exercise.hitTestable(), findsOneWidget);
      expect(diary, findsOneWidget);
      expect(
        tester.getTopLeft(exercise).dy,
        lessThan(tester.getTopLeft(diary).dy),
      );

      await tester.tap(exercise);
      await tester.pumpAndSettle();
      expect(find.text('Exercise route'), findsOneWidget);

      router.go('/dashboard');
      await tester.pumpAndSettle();
      await tester.ensureVisible(diary);
      await tester.pumpAndSettle();
      await tester.tap(diary);
      await tester.pumpAndSettle();
      expect(find.text('Diary route'), findsOneWidget);
    },
  );

  testWidgets('the app name is at the top of the dashboard', (tester) async {
    await pumpScreen(tester);

    final bar = find.byType(AppBar);
    expect(
      find.descendant(of: bar, matching: find.text('RV Physio')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bar, matching: find.byType(RvPhysioLogo)),
      findsOneWidget,
    );
  });

  testWidgets('a petal fills for each completed week', (tester) async {
    await pumpScreen(tester);
    summary.arrive(iciq: _mild, ipaq: const IPAQModel());
    await tester.pumpAndSettle();
    List<bool> petals() =>
        tester.widget<WeekFlower>(find.byType(WeekFlower)).weeksDone;

    // One day of week 1 is done, which is not yet a week.
    expect(petals(), List.filled(8, false));
    expect(find.text('0 of 8 weeks completed'), findsOneWidget);

    final week = mildLow.blockForWeek(1);
    store.rows
      ..clear()
      ..addAll(
        completedRows(
          week: 1,
          days: week.daysPerWeek,
          itemsPerDay: week.items.length,
          protocol: mildLow,
        ),
      );
    await dashboard.loadDashboard(protocol: mildLow);
    await tester.pumpAndSettle();

    expect(petals(), [true, ...List.filled(7, false)]);
    expect(find.text('1 of 8 weeks completed'), findsOneWidget);
  });

  testWidgets('weekly progress appears after the first logged exercise', (
    tester,
  ) async {
    store.rows.clear();
    await pumpScreen(tester);

    final heading = find.text('Today’s exercise session');
    final empty = find.text(
      'Finish an exercise to see your weekly progress here.',
    );
    expect(heading.hitTestable(), findsOneWidget);
    expect(empty, findsOneWidget);
    expect(find.byType(BarChart), findsNothing);

    store.rows.add(completedRows(week: 1, days: 1, itemsPerDay: 1).single);
    await dashboard.loadDashboard(protocol: severe);
    await tester.pumpAndSettle();

    expect(dashboard.data!.exercisesCompletedThisWeek, 0);
    expect(empty, findsNothing);
    final chart = find.byType(BarChart);
    expect(chart, findsOneWidget);
    expect(
      tester.getTopLeft(heading).dy,
      lessThan(tester.getTopLeft(chart).dy),
    );
  });

  testWidgets('I4 — the dashboard reloads when the assessments arrive', (
    tester,
  ) async {
    await pumpScreen(tester);
    final severeDays = severe.blockForWeek(1).daysPerWeek;
    expect(find.text('0/$severeDays days'), findsOneWidget);

    summary.arrive(iciq: _mild, ipaq: const IPAQModel());
    await tester.pumpAndSettle();

    final mildDays = mildLow.blockForWeek(1).daysPerWeek;
    expect(find.text('1/$mildDays days'), findsOneWidget);
    expect(store.fetchCount, 2);
    // Day 1 is done, so today is the next one.
    final items = mildLow.blockForWeek(1).items.length;
    expect(find.text('Day 2 · 0 of $items done'), findsOneWidget);
  });

  testWidgets('the first frame shows no failure before anything loaded', (
    tester,
  ) async {
    await pumpScreen(tester, settle: false);
    expect(find.text(_failed), findsNothing);
    expect(find.text('Failed to load dashboard'), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('a failed load says so, in the patient\'s language, with a '
      'retry', (tester) async {
    store.fetchError = Exception('offline');
    await pumpScreen(tester);
    expect(find.text(_failed), findsOneWidget);

    store.fetchError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text(_failed), findsNothing);
    expect(find.textContaining('days'), findsWidgets);
  });

  testWidgets('opening the dashboard retries a failed assessment load', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(summary.retries, 1);
  });

  testWidgets('its Retry also retries the assessments', (tester) async {
    store.fetchError = Exception('offline');
    await pumpScreen(tester);
    final before = summary.retries;

    store.fetchError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(summary.retries, before + 1);
  });
}
