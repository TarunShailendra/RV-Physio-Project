import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:telerehab_app/features/assessment/models/ipaq_model.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/exercise/protocols/protocol_lookup.dart';

import 'support/fake_exercise_log_store.dart';

void main() {
  final mildLow = protocolFor(
    severityBand: 'mild',
    activity: IPAQActivityLevel.low,
  );
  final weekOne = mildLow.blockForWeek(1);
  final items = weekOne.items.length;

  Map<String, dynamic> row(int day, int session) => {
    'week_number': 1,
    'day_number': day,
    'session_number': session,
    if (session <= items)
      'prescription_key': weekOne.prescriptionKeyAt(session - 1),
    'completed_at': '2026-11-01T09:00:00Z',
  };

  group('I5 — a day counts only when the protocol prescribes it', () {
    test('days past the week\'s own count are not counted', () async {
      // Every day but the last of the week's own, plus two days past it:
      // enough full days in total to have passed for a finished week.
      final store = FakeExerciseLogStore(
        rows: [
          for (final r in completedRows(
            week: 1,
            days: weekOne.daysPerWeek + 2,
            itemsPerDay: items,
            protocol: mildLow,
          ))
            if (r['day_number'] != weekOne.daysPerWeek) r,
        ],
      );
      final dashboard = DashboardNotifier(store: store);
      await dashboard.loadDashboard(protocol: mildLow);

      expect(dashboard.data!.currentWeek, 1, reason: 'week 1 is not done');
      expect(
        dashboard.data!.exercisesCompletedThisWeek,
        weekOne.daysPerWeek - 1,
      );
      expect(dashboard.data!.weeklyAdherence[0], lessThan(100));
    });

    test(
      'a day made of item numbers the week does not have is not done',
      () async {
        final store = FakeExerciseLogStore(
          rows: [
            for (var s = 1; s <= items; s++) row(1, s),
            // As many sessions as the day prescribes, but not the right ones.
            for (var s = 2; s <= items + 1; s++) row(2, s),
          ],
        );
        final dashboard = DashboardNotifier(store: store);
        await dashboard.loadDashboard(protocol: mildLow);

        expect(dashboard.data!.currentWeek, 1);
        expect(dashboard.data!.exercisesCompletedThisWeek, 1);
        expect(dashboard.data!.exercisesTargetThisWeek, weekOne.daysPerWeek);
      },
    );
  });

  group('a load that is overtaken', () {
    test('a sign-out during the load discards its rows', () async {
      final store = FakeExerciseLogStore(
        rows: completedRows(
          week: 1,
          days: 1,
          itemsPerDay: items,
          protocol: mildLow,
        ),
      )..fetchGate = Completer<void>();
      final dashboard = DashboardNotifier(store: store);

      final load = dashboard.loadDashboard(protocol: mildLow);
      store.currentUserId = 'patient-2';
      store.fetchGate!.complete();
      await load;

      expect(dashboard.data, isNull);
      expect(dashboard.isLoading, isFalse);
    });

    test('an earlier load never lands on top of a later one', () async {
      final store = FakeExerciseLogStore(
        rows: completedRows(
          week: 1,
          days: 1,
          itemsPerDay: items,
          protocol: mildLow,
        ),
      )..fetchGate = Completer<void>();
      final dashboard = DashboardNotifier(store: store);

      // Loaded first under the severe fallback, then for the real protocol.
      final first = dashboard.loadDashboard(protocol: protocolFor());
      final second = dashboard.loadDashboard(protocol: mildLow);
      store.fetchGate!.complete();
      await Future.wait([first, second]);

      expect(dashboard.data!.exercisesTargetThisWeek, weekOne.daysPerWeek);
      expect(dashboard.data!.exercisesCompletedThisWeek, 1);
    });
  });
}
