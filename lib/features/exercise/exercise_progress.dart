import 'models/protocol.dart';
import 'protocols/protocol_tables.dart';

/// Completed items within the current prescription, indexed by week and day.
Map<int, Map<int, Set<int>>> completedFromRows(
  Iterable<Map<String, dynamic>> rows,
  Protocol protocol,
) {
  final completed = <int, Map<int, Set<int>>>{};
  for (final row in rows) {
    final week = row['week_number'] as int?;
    final day = row['day_number'] as int?;
    final session = row['session_number'] as int?;
    if (week == null ||
        week < 1 ||
        week > 8 ||
        day == null ||
        session == null) {
      continue;
    }
    final block = protocol.blockForWeek(week);
    if (day < 1 ||
        day > block.daysPerWeek ||
        session < 1 ||
        session > block.items.length) {
      continue;
    }
    final item = block.items[session - 1];
    final expectedKey = block.prescriptionKeyAt(session - 1);
    final key = row['prescription_key'] as String?;
    if (key != null && key.isNotEmpty) {
      if (key != expectedKey) continue;
    } else if (!_matchesLegacy(row, week, day, session, item, expectedKey)) {
      continue;
    }
    completed
        .putIfAbsent(week, () => <int, Set<int>>{})
        .putIfAbsent(day, () => <int>{})
        .add(session);
  }
  return completed;
}

bool _matchesLegacy(
  Map<String, dynamic> row,
  int week,
  int day,
  int session,
  PrescribedItem item,
  String expectedKey,
) {
  bool matches(PrescribedItem candidate) =>
      row['exercise_key'] == candidate.exerciseKey &&
      row['reps'] == candidate.reps &&
      row['hold_seconds'] == candidate.holdSeconds &&
      row['rest_seconds'] == candidate.relaxSeconds &&
      row['duration_seconds'] ==
          (candidate.reps ?? 0) *
              ((candidate.holdSeconds ?? 0) + (candidate.relaxSeconds ?? 0)) *
              candidate.sets;

  if (!matches(item)) return false;
  // Older rows lack position and set count. Preserve credit only when the
  // stored details identify the same prescription across the possible plans.
  for (final protocol in allProtocols) {
    final block = protocol.blockForWeek(week);
    if (day > block.daysPerWeek || session > block.items.length) continue;
    final candidate = block.items[session - 1];
    if (block.prescriptionKeyAt(session - 1) != expectedKey &&
        matches(candidate)) {
      return false;
    }
  }
  return true;
}
