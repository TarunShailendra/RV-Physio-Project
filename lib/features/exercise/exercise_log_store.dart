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
  /// session_number, prescription identity, and completed_at.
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
    final rows = <Map<String, dynamic>>[];
    const pageSize = 500;
    while (true) {
      final page = await _client
          .from('exercise_logs')
          .select(
            'week_number, day_number, session_number, completed_at, '
            'prescription_key, exercise_key, reps, hold_seconds, rest_seconds, '
            'duration_seconds',
          )
          .eq('user_id', userId)
          .eq('completed', true)
          .order('id')
          .range(rows.length, rows.length + pageSize - 1);
      rows.addAll(page);
      if (page.length < pageSize) return rows;
    }
  }

  @override
  Future<void> saveCompleted(Map<String, dynamic> row) async {
    await _client
        .from('exercise_logs')
        .upsert(
          row,
          onConflict:
              'user_id,week_number,day_number,session_number,prescription_key',
        );
  }
}
