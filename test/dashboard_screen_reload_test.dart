import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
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
      ),
    );
    dashboard = DashboardNotifier(store: store);
    summary = _Summary();
  });

  Future<void> pumpScreen(WidgetTester tester, {bool settle = true}) async {
    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(path: '/dashboard', builder: (_, _) => const DashboardScreen()),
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
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  testWidgets('I4 — the dashboard reloads when the assessments arrive', (
    tester,
  ) async {
    await pumpScreen(tester);
    final severeDays = severe.blockForWeek(1).daysPerWeek;
    expect(find.text('1/$severeDays days'), findsOneWidget);

    summary.arrive(iciq: _mild, ipaq: const IPAQModel());
    await tester.pumpAndSettle();

    final mildDays = mildLow.blockForWeek(1).daysPerWeek;
    expect(find.text('1/$mildDays days'), findsOneWidget);
    expect(store.fetchCount, 2);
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
