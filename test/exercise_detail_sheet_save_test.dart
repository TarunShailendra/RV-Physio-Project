import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/features/exercise/screens/exercise_detail_sheet.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_exercise_log_store.dart';

/// Covers the detail sheet's "Mark as done" and what happens around it.
///
/// The sheet captured its navigator and popped it once the save returned,
/// whatever had happened meanwhile: dismissing the sheet mid-save, or the
/// route guard moving the patient on, meant the pop took the page beneath.
/// A double tap saved twice and popped twice.
void main() {
  late FakeExerciseLogStore store;
  late ExerciseNotifier notifier;

  setUp(() {
    store = FakeExerciseLogStore();
    notifier = ExerciseNotifier(videoLookup: (_, _) => null, store: store)
      ..loadWeek(1);
  });

  /// Pumps a page with a button that opens the sheet for week 1 day 1 item
  /// [index].
  Future<void> openSheet(WidgetTester tester, int index) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<ExerciseNotifier>.value(
        value: notifier,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showExerciseDetail(
                  context,
                  notifier.currentPlan!.days[0].sessions[index],
                  0,
                  index,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder scrollable() => find.descendant(
    of: find.byType(ListView),
    matching: find.byType(Scrollable),
  );

  Future<void> scrollTo(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(target, 300, scrollable: scrollable());
    await tester.pump();
  }

  Finder markAsDone() => find.widgetWithText(FilledButton, 'Mark as done');

  testWidgets('Mark as done is in reach as soon as the sheet opens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openSheet(tester, 3);

    expect(markAsDone().hitTestable(), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(markAsDone().hitTestable(), findsOneWidget);

    await tester.tap(markAsDone());
    await tester.pumpAndSettle();
    expect(store.saved, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short sheet keeps Mark as done at the end of the list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openSheet(tester, 3);

    expect(markAsDone(), findsNothing);
    await scrollTo(tester, markAsDone());
    expect(markAsDone(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a double tap saves once and closes the sheet once', (
    tester,
  ) async {
    store.saveGate = Completer<void>();
    await openSheet(tester, 3);
    await scrollTo(tester, markAsDone());

    await tester.tap(markAsDone());
    await tester.pump();
    expect(
      tester.widget<FilledButton>(markAsDone()).onPressed,
      isNull,
      reason: 'the button is disabled while the save is in flight',
    );
    await tester.tap(markAsDone(), warnIfMissed: false);
    await tester.pump();

    store.saveGate!.complete();
    await tester.pumpAndSettle();

    expect(store.saved, hasLength(1));
    expect(find.text('open'), findsOneWidget, reason: 'the page is still up');
    expect(tester.takeException(), isNull);
  });

  testWidgets('dismissing the sheet mid-save leaves the page alone', (
    tester,
  ) async {
    store.saveGate = Completer<void>();
    await openSheet(tester, 3);
    await scrollTo(tester, markAsDone());
    await tester.tap(markAsDone());
    await tester.pump();

    // The patient swipes the sheet away while the save is still out.
    Navigator.of(tester.element(markAsDone())).pop();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);

    store.saveGate!.complete();
    await tester.pumpAndSettle();

    expect(find.text('open'), findsOneWidget, reason: 'nothing else popped');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed save says so and leaves the item undone', (
    tester,
  ) async {
    store.saveError = Exception('offline');
    await openSheet(tester, 3);
    await scrollTo(tester, markAsDone());
    await tester.tap(markAsDone());
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This exercise could not be saved. '
        'Please check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(notifier.currentPlan!.days[0].sessions[3].isCompleted, isFalse);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('dismissing the sheet pauses the timer', (tester) async {
    await openSheet(tester, 3);
    await scrollTo(tester, find.byIcon(Icons.play_arrow));
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(notifier.isTimerRunning, isTrue);

    Navigator.of(tester.element(find.byIcon(Icons.pause))).pop();
    await tester.pumpAndSettle();

    expect(notifier.isTimerRunning, isFalse);
  });

  testWidgets('an item of more than one set shows the set it is on', (
    tester,
  ) async {
    // Item 1 of the severe week 1 day: slow squeezes, 6 reps x 2 sets.
    await openSheet(tester, 0);
    await scrollTo(tester, find.byIcon(Icons.play_arrow));
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();

    expect(find.text('Set 1 / 2'), findsOneWidget);
    notifier.pauseTimer();
  });
}
