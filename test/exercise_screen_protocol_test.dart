import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:telerehab_app/core/brand/rv_physio_logo.dart';
import 'package:telerehab_app/features/assessment/models/iciq_model.dart';
import 'package:telerehab_app/features/assessment/models/ipaq_model.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/features/exercise/protocol_adoption.dart';
import 'package:telerehab_app/features/exercise/screens/exercise_screen.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_exercise_log_store.dart';

/// A summary whose questionnaires arrive when the test says so.
class _Summary extends AssessmentSummaryNotifier {
  int retries = 0;

  /// Run by [retryLoadIfFailed], standing in for the reads it would make.
  VoidCallback? onRetry;

  void arrive({required ICIQModel iciq, required IPAQModel ipaq}) {
    this.iciq = iciq;
    this.ipaq = ipaq;
    assessmentsLoaded = true;
    assessmentsLoadFailed = false;
    notifyListeners();
  }

  void failLoad() {
    assessmentsLoadFailed = true;
    notifyListeners();
  }

  @override
  Future<void> retryLoadIfFailed() async {
    retries++;
    onRetry?.call();
  }
}

const _assessmentsUnreadable =
    'We could not load your questionnaire results, so your exercise plan '
    'cannot be shown yet. Check your connection and try again.';

/// ICIQ score 4: the mild band.
const _mild = ICIQModel(leakFrequency: 1, leakAmount: 2, lifeInterference: 1);
const _severe = ICIQModel(
  leakFrequency: 5,
  leakAmount: 6,
  lifeInterference: 10,
);

void main() {
  late FakeExerciseLogStore store;
  late ExerciseNotifier exercise;
  late _Summary summary;

  setUp(() {
    store = FakeExerciseLogStore();
    exercise = ExerciseNotifier(videoLookup: (_, _) => null, store: store);
    summary = _Summary();
    // As main.dart wires it: the protocol follows the assessments app-wide,
    // not only while this screen is open.
    addTearDown(adoptPatientProtocol(summary: summary, exercise: exercise));
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    bool settle = true,
    TextScaler? textScaler,
  }) async {
    final router = GoRouter(
      initialLocation: '/exercise',
      routes: [
        GoRoute(path: '/exercise', builder: (_, _) => const ExerciseScreen()),
        GoRoute(path: '/dashboard', builder: (_, _) => const SizedBox()),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ExerciseNotifier>.value(value: exercise),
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
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  testWidgets('the week menu reflects the existing unlock rules', (
    tester,
  ) async {
    summary.arrive(iciq: _mild, ipaq: const IPAQModel());
    await pumpScreen(tester);

    Finder option(int week) => find.byWidgetPredicate(
      (widget) => widget is PopupMenuItem<int> && widget.value == week,
    );

    await tester.tap(find.byTooltip('Select week'));
    await tester.pumpAndSettle();
    expect(tester.widget<PopupMenuItem<int>>(option(2)).enabled, isFalse);
    Navigator.of(tester.element(option(2))).pop();
    await tester.pumpAndSettle();
    expect(exercise.currentPlan?.weekNumber, 1);

    final firstWeek = exercise.protocol.blockForWeek(1);
    store.rows.addAll(
      completedRows(
        week: 1,
        days: firstWeek.daysPerWeek,
        itemsPerDay: firstWeek.items.length,
        protocol: exercise.protocol,
      ),
    );
    await exercise.loadProgress();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Select week'));
    await tester.pumpAndSettle();
    expect(tester.widget<PopupMenuItem<int>>(option(2)).enabled, isTrue);
    expect(tester.widget<PopupMenuItem<int>>(option(3)).enabled, isFalse);
    await tester.tap(option(2));
    await tester.pumpAndSettle();
    expect(exercise.currentPlan?.weekNumber, 2);
  });

  testWidgets('a narrow checklist opens and saves the chosen day and item', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    summary.arrive(iciq: _severe, ipaq: const IPAQModel());
    await pumpScreen(tester, textScaler: TextScaler.linear(1.5));
    expect(tester.takeException(), isNull);

    final day = find.widgetWithText(ChoiceChip, 'Day 2');
    await tester.ensureVisible(day);
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(exercise.currentDayIndex, 1);
    expect(tester.widget<ChoiceChip>(day).selected, isTrue);

    final row = find.byKey(const ValueKey('item-1-2-1'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(
        of: sheet,
        matching: find.text(exercise.currentDay!.sessions.first.exerciseName),
      ),
      findsOneWidget,
    );

    final save = find.widgetWithText(FilledButton, 'Mark as done');
    await tester.scrollUntilVisible(
      save,
      250,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)),
    );
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(store.saved.single['day_number'], 2);
    expect(store.saved.single['session_number'], 1);
    expect(exercise.currentDay!.sessions.first.isCompleted, isTrue);
    expect(
      find.descendant(of: row, matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('items are listed under their group, in the document order', (
    tester,
  ) async {
    summary.arrive(iciq: _severe, ipaq: const IPAQModel());
    await pumpScreen(tester);

    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Pelvic floor'), lessThan(top('Slow squeeze and hold')));
    expect(top('Quick squeezes'), lessThan(top('Breathing')));
    expect(top('Breathing'), lessThan(top('Diaphragmatic breathing')));
    expect(
      top('Diaphragmatic breathing'),
      lessThan(top('Strength and movement')),
    );
    expect(top('Strength and movement'), lessThan(top('Pelvic bridging')));
  });

  testWidgets('finishing a day celebrates it where the patient can see', (
    tester,
  ) async {
    summary.arrive(iciq: _severe, ipaq: const IPAQModel());
    final items = exercise.protocol.blockForWeek(1).items.length;
    store.rows.addAll(
      completedRows(
        week: 1,
        days: 1,
        itemsPerDay: items - 1,
        protocol: exercise.protocol,
      ),
    );
    await pumpScreen(tester);
    await exercise.loadProgress();
    await tester.pumpAndSettle();
    expect(find.byType(CelebrationFlower), findsNothing);

    // The last item is at the bottom of the list, below the card.
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(await exercise.completeSession(0, items - 1), isTrue);
    await tester.pumpAndSettle();

    expect(find.byType(CelebrationFlower), findsOneWidget);
    expect(find.text('Day 1 done!').hitTestable(), findsOneWidget);

    // It belongs to that day, not to the next one.
    exercise.selectDay(1);
    await tester.pumpAndSettle();
    expect(find.byType(CelebrationFlower), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('I3 — the screen adopts the protocol once assessments arrive', (
    tester,
  ) async {
    await pumpScreen(tester, settle: false);
    expect(exercise.protocol.id, 'severe');
    expect(find.text('0 of 6 done'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    summary.arrive(iciq: _mild, ipaq: const IPAQModel());
    await tester.pumpAndSettle();

    expect(exercise.protocol.id, 'mild_low');
    expect(find.text('0 of 12 done'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('I3 — no rows for the open week never leaves a spinner', (
    tester,
  ) async {
    summary.arrive(iciq: _severe, ipaq: const IPAQModel());
    await pumpScreen(tester);
    await exercise.loadProgress();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('0 of 6 done'), findsOneWidget);
  });

  testWidgets('I2 — a failed progress load says so and offers a retry', (
    tester,
  ) async {
    store.fetchError = Exception('offline');
    summary.arrive(iciq: _severe, ipaq: const IPAQModel());
    await pumpScreen(tester);
    await exercise.loadProgress();
    await tester.pumpAndSettle();

    const message =
        'Could not load your exercise progress. '
        'Please check your connection and try again.';
    expect(find.text(message), findsOneWidget);

    store.fetchError = null;
    final fetches = store.fetchCount;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(store.fetchCount, fetches + 1);
    expect(find.text(message), findsNothing);
  });

  testWidgets('opening the screen retries a failed assessment load', (
    tester,
  ) async {
    summary.failLoad();
    await pumpScreen(tester);
    expect(summary.retries, 1);
  });

  testWidgets('no plan is shown while the assessments could not be read', (
    tester,
  ) async {
    // The severe fallback is not this patient's plan. Showing it let them
    // tick off a whole session of the wrong items, stored under the
    // fallback's session numbers.
    summary.failLoad();
    await pumpScreen(tester);

    expect(find.text(_assessmentsUnreadable), findsOneWidget);
    expect(find.text('0 of 6 done'), findsNothing);
    expect(find.byType(ListTile), findsNothing, reason: 'no items to tick');

    summary.onRetry = () =>
        summary.arrive(iciq: _mild, ipaq: const IPAQModel());
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(summary.retries, 2, reason: 'once on opening, once from Retry');
    expect(find.text(_assessmentsUnreadable), findsNothing);
    expect(exercise.protocol.id, 'mild_low');
    expect(find.text('0 of 12 done'), findsOneWidget);
  });

  testWidgets('a reload failing after a good load keeps the plan', (
    tester,
  ) async {
    // The protocol is already known, so the plan is the patient's own.
    summary.arrive(iciq: _mild, ipaq: const IPAQModel());
    summary.failLoad();
    await pumpScreen(tester);

    expect(find.text(_assessmentsUnreadable), findsNothing);
    expect(find.text('0 of 12 done'), findsOneWidget);
  });

  testWidgets('the progress Retry also retries the assessments', (
    tester,
  ) async {
    summary.arrive(iciq: _mild, ipaq: const IPAQModel());
    store.fetchError = Exception('offline');
    await pumpScreen(tester);
    await exercise.loadProgress();
    await tester.pumpAndSettle();
    final before = summary.retries;

    store.fetchError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(summary.retries, before + 1);
  });
}
