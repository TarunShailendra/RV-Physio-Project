import 'dart:async';

import 'package:telerehab_app/features/exercise/exercise_log_store.dart';
import 'package:telerehab_app/features/exercise/models/protocol.dart';
import 'package:telerehab_app/features/exercise/protocols/protocol_lookup.dart';

/// An in-memory exercise_logs table for one patient.
class FakeExerciseLogStore extends ExerciseLogStore {
  FakeExerciseLogStore({
    this.currentUserId = 'patient-1',
    List<Map<String, dynamic>>? rows,
  }) : rows = rows ?? [];

  @override
  String? currentUserId;

  /// What fetchCompleted returns.
  final List<Map<String, dynamic>> rows;

  /// Rows saveCompleted accepted.
  final List<Map<String, dynamic>> saved = [];

  /// When set, fetchCompleted throws it.
  Object? fetchError;

  /// When set, saveCompleted throws it.
  Object? saveError;

  /// When set, fetchCompleted waits for it before answering.
  Completer<void>? fetchGate;

  /// When set, saveCompleted waits for it before answering.
  Completer<void>? saveGate;

  int fetchCount = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchCompleted(String userId) async {
    fetchCount++;
    if (fetchGate != null) await fetchGate!.future;
    if (fetchError != null) throw fetchError!;
    return List.of(rows);
  }

  @override
  Future<void> saveCompleted(Map<String, dynamic> row) async {
    if (saveGate != null) await saveGate!.future;
    if (saveError != null) throw saveError!;
    saved.add(row);
  }
}

/// exercise_logs rows marking every item of [days] days of [week] done.
List<Map<String, dynamic>> completedRows({
  required int week,
  required int days,
  required int itemsPerDay,
  Protocol? protocol,
}) {
  final block = (protocol ?? protocolFor()).blockForWeek(week);
  return [
    for (var day = 1; day <= days; day++)
      for (var session = 1; session <= itemsPerDay; session++)
        {
          'week_number': week,
          'day_number': day,
          'session_number': session,
          if (session <= block.items.length)
            'prescription_key': block.prescriptionKeyAt(session - 1),
          'completed_at': '2026-11-0${day}T09:00:00Z',
        },
  ];
}
