import 'package:supabase_flutter/supabase_flutter.dart';

/// Where completed exercise items are read from and written to.
///
/// The exercise_logs table, behind a seam so the notifiers that depend on it
/// can be driven in a test without a signed-in Supabase session.
abstract class ExerciseLogStore {
  const ExerciseLogStore();

  /// The signed-in patient, or null when no one is.
  String? get currentUserId;

  /// Every completed row for [userId]: week_number, day_number,
  /// session_number and completed_at.
  Future<List<Map<String, dynamic>>> fetchCompleted(String userId);

  /// Records one completed item. Throws if the write is refused.
  Future<void> saveCompleted(Map<String, dynamic> row);
}

class SupabaseExerciseLogStore extends ExerciseLogStore {
  const SupabaseExerciseLogStore();

  // Resolved on use, so constructing a notifier never needs Supabase to have
  // been initialised.
  SupabaseClient get _client => Supabase.instance.client;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Future<List<Map<String, dynamic>>> fetchCompleted(String userId) async {
    final rows = await _client
        .from('exercise_logs')
        .select('week_number, day_number, session_number, completed_at')
        .eq('user_id', userId)
        .eq('completed', true);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<void> saveCompleted(Map<String, dynamic> row) async {
    await _client
        .from('exercise_logs')
        .upsert(
          row,
          onConflict: 'user_id,week_number,day_number,session_number',
        );
  }
}

/// Completed items as week -> day -> session numbers, from exercise_logs rows.
///
/// Rows outside the eight weeks, or missing any of the three numbers, are
/// skipped rather than trusted.
Map<int, Map<int, Set<int>>> completedFromRows(
  Iterable<Map<String, dynamic>> rows,
) {
  final completed = <int, Map<int, Set<int>>>{};
  for (final row in rows) {
    final week = row['week_number'] as int?;
    final day = row['day_number'] as int?;
    final session = row['session_number'] as int?;
    if (week == null || day == null || session == null) continue;
    if (week < 1 || week > 8) continue;
    completed
        .putIfAbsent(week, () => <int, Set<int>>{})
        .putIfAbsent(day, () => <int>{})
        .add(session);
  }
  return completed;
}
