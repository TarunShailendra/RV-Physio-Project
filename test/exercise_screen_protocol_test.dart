import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:telerehab_app/features/assessment/models/iciq_model.dart';
import 'package:telerehab_app/features/assessment/models/ipaq_model.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/features/exercise/screens/exercise_screen.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_exercise_log_store.dart';

/// A summary whose questionnaires arrive when the test says so.
class _Summary extends AssessmentSummaryNotifier {
  void arrive({required ICIQModel iciq, required IPAQModel ipaq}) {
    this.iciq = iciq;
    this.ipaq = ipaq;
    assessmentsLoaded = true;
    notifyListeners();
  }
}

/// ICIQ score 4: the mild band.
const _mild = ICIQModel(leakFrequency: 1, leakAmount: 2, lifeInterference: 1);

void main() {
  late FakeExerciseLogStore store;
  late ExerciseNotifier exercise;
  late _Summary summary;

  setUp(() {
    store = FakeExerciseLogStore();
    exercise = ExerciseNotifier(videoLookup: (_, _) => null, store: store);
    summary = _Summary();
  });

  Future<void> pumpScreen(WidgetTester tester) async {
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
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('I3 — the screen adopts the protocol once assessments arrive', (
    tester,
  ) async {
    await pumpScreen(tester);
    // Opened before the questionnaires loaded: the severe fallback.
    expect(exercise.protocol.id, 'severe');
    expect(find.text('0 of 6 done'), findsOneWidget);

    summary.arrive(iciq: _mild, ipaq: const IPAQModel());
    await tester.pumpAndSettle();

    expect(exercise.protocol.id, 'mild_low');
    expect(find.text('0 of 12 done'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('I3 — no rows for the open week never leaves a spinner', (
    tester,
  ) async {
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
}
