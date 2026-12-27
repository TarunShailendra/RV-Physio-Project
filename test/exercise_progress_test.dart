import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:telerehab_app/features/assessment/models/ipaq_model.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/features/exercise/protocols/protocol_lookup.dart';

import 'support/fake_exercise_log_store.dart';

/// Covers progress surviving a restart for every protocol, not only severe.
///
/// loadProgress rebuilt the plans from whatever protocol the notifier held,
/// which at sign-in was still the severe default, and applyProtocol then
/// threw those plans away while keeping a severe-derived set of completed
/// weeks. A patient on any of the six other protocols came back to an
/// unticked week, and could be locked back into week 1.
void main() {
  final mildLow = protocolFor(
    severityBand: 'mild',
    activity: IPAQActivityLevel.low,
  );
  final mildLowWeekOne = mildLow.blockForWeek(1);

  FakeExerciseLogStore storeWithWeekOneDone() => FakeExerciseLogStore(
    rows: completedRows(
      week: 1,
      days: mildLowWeekOne.daysPerWeek,
      itemsPerDay: mildLowWeekOne.items.length,
      protocol: mildLow,
    ),
  );

  void expectWeekOneDone(ExerciseNotifier notifier) {
    expect(notifier.protocol.id, mildLow.id);
    expect(notifier.highestUnlockedWeek, 2, reason: 'week 1 is finished');
    expect(notifier.canAccessWeek(2), isTrue);
    expect(notifier.isIqolAvailable, isTrue);
    notifier.loadWeek(1);
    final plan = notifier.currentPlan!;
    expect(plan.days.length, mildLowWeekOne.daysPerWeek);
    expect(
      plan.days.every((d) => d.sessions.every((s) => s.isCompleted)),
      isTrue,
      reason: 'every item of week 1 is in the log',
    );
  }

  group('C1 — progress is rebuilt for the patient\'s own protocol', () {
    test(
      'mild low: loadProgress then applyProtocol keeps week 1 done',
      () async {
        final notifier = ExerciseNotifier(store: storeWithWeekOneDone());
        await notifier.loadProgress();
        notifier.applyProtocol(mildLow);
        expectWeekOneDone(notifier);
      },
    );

    test(
      'mild low: applyProtocol then loadProgress keeps week 1 done',
      () async {
        final notifier = ExerciseNotifier(store: storeWithWeekOneDone());
        notifier.applyProtocol(mildLow);
        await notifier.loadProgress();
        expectWeekOneDone(notifier);
      },
    );

    test('a week open on screen is rebuilt, ticks and all, on a protocol '
        'change', () async {
      final notifier = ExerciseNotifier(store: storeWithWeekOneDone());
      await notifier.loadProgress();
      notifier.loadWeek(1); // opened under the severe fallback
      notifier.applyProtocol(mildLow);
      final plan = notifier.currentPlan;
      expect(plan, isNotNull);
      expect(plan!.days.length, mildLowWeekOne.daysPerWeek);
      expect(plan.isCompleted, isTrue);
    });

    test(
      'a replacement exercise keeps its own tick and rejects an old sheet',
      () async {
        final store = FakeExerciseLogStore();
        final notifier = ExerciseNotifier(store: store)..applyProtocol(mildLow);
        notifier.loadWeek(1);
        final oldItem = notifier.currentPlan!.days.first.sessions.first;
        expect(await notifier.completeSession(0, 0), isTrue);

        notifier.applyProtocol(protocolFor());
        final replacement = notifier.currentPlan!.days.first.sessions.first;
        expect(replacement.prescriptionKey, isNot(oldItem.prescriptionKey));
        expect(replacement.isCompleted, isFalse);
        expect(
          await notifier.completeSession(0, 0, expected: oldItem),
          isFalse,
        );
        expect(store.saved, hasLength(1));

        expect(await notifier.completeSession(0, 0), isTrue);
        expect(store.saved, hasLength(2));
        notifier.applyProtocol(mildLow);
        expect(
          notifier.currentPlan!.days.first.sessions.first.isCompleted,
          isTrue,
        );
      },
    );

    test(
      'completing an item adds to the rows the plans are rebuilt from',
      () async {
        final store = FakeExerciseLogStore();
        final notifier = ExerciseNotifier(store: store)..applyProtocol(mildLow);
        notifier.loadWeek(1);
        expect(await notifier.completeSession(0, 0), isTrue);
        // A protocol round trip rebuilds every plan from the rows.
        notifier.applyProtocol(protocolFor());
        notifier.applyProtocol(mildLow);
        expect(notifier.currentPlan!.days[0].sessions[0].isCompleted, isTrue);
        expect(store.saved.single['session_number'], 1);
      },
    );
  });

  group('I2 — a save that fails is not shown as done', () {
    test('a refused write rolls the tick back and reports failure', () async {
      final store = FakeExerciseLogStore()..saveError = Exception('offline');
      final notifier = ExerciseNotifier(store: store)..loadWeek(1);
      final revision = notifier.protocolRevision.value;

      expect(await notifier.completeSession(0, 0), isFalse);
      expect(notifier.currentPlan!.days[0].sessions[0].isCompleted, isFalse);
      expect(notifier.protocolRevision.value, revision);
    });

    test(
      'with no one signed in nothing is saved, so nothing is ticked',
      () async {
        final store = FakeExerciseLogStore(currentUserId: null);
        final notifier = ExerciseNotifier(store: store)..loadWeek(1);
        expect(await notifier.completeSession(0, 0), isFalse);
        expect(notifier.currentPlan!.days[0].sessions[0].isCompleted, isFalse);
      },
    );

    test('a failed load keeps what is on screen and says so', () async {
      final store = FakeExerciseLogStore();
      final notifier = ExerciseNotifier(store: store)..loadWeek(1);
      expect(await notifier.completeSession(0, 0), isTrue);

      store.fetchError = Exception('offline');
      await notifier.loadProgress();
      expect(notifier.progressLoadFailed, isTrue);
      expect(notifier.currentPlan!.days[0].sessions[0].isCompleted, isTrue);

      store
        ..fetchError = null
        ..rows.addAll(store.saved);
      await notifier.loadProgress();
      expect(notifier.progressLoadFailed, isFalse);
      expect(notifier.currentPlan!.days[0].sessions[0].isCompleted, isTrue);
    });
  });

  group('I1 — the router hears of a finished item only once it is saved', () {
    test('protocolRevision moves after the write, not before', () async {
      final store = FakeExerciseLogStore()..saveGate = Completer<void>();
      final notifier = ExerciseNotifier(store: store)..loadWeek(1);
      final revision = notifier.protocolRevision.value;

      final done = notifier.completeSession(0, 0);
      await Future<void>.delayed(Duration.zero);
      expect(notifier.protocolRevision.value, revision);

      store.saveGate!.complete();
      expect(await done, isTrue);
      expect(notifier.protocolRevision.value, greaterThan(revision));
    });
  });

  group('I3 — an open week always has a plan', () {
    test(
      'loadProgress with no rows for the open week still shows it',
      () async {
        final notifier = ExerciseNotifier(store: FakeExerciseLogStore())
          ..loadWeek(1);
        await notifier.loadProgress();
        expect(notifier.currentPlan, isNotNull);
        expect(notifier.currentPlan!.weekNumber, 1);
      },
    );

    test('a protocol change keeps the open week open', () {
      final notifier = ExerciseNotifier(store: FakeExerciseLogStore())
        ..loadWeek(1);
      notifier.applyProtocol(mildLow);
      expect(notifier.currentPlan, isNotNull);
      expect(
        notifier.currentPlan!.days.first.sessions.length,
        mildLowWeekOne.items.length,
      );
    });
  });

  group('a sign-out during a load', () {
    test('discards the previous patient\'s rows', () async {
      final store = storeWithWeekOneDone()..fetchGate = Completer<void>();
      final notifier = ExerciseNotifier(store: store)..applyProtocol(mildLow);

      final load = notifier.loadProgress();
      store.currentUserId = 'patient-2';
      store.fetchGate!.complete();
      await load;

      expect(notifier.highestUnlockedWeek, 1);
      expect(notifier.isIqolAvailable, isFalse);
    });
  });
}
