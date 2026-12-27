import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/iciq_model.dart';
import '../models/ipaq_model.dart';
import '../../exercise/models/protocol.dart';
import '../../exercise/protocols/protocol_lookup.dart';
import '../models/iqol_model.dart';

/// What happened to a save. The screens need to tell these apart: a rejected
/// write is worth retrying, a lapsed session is not.
enum AssessmentSaveResult { saved, notSignedIn, incomplete, failed }

class AssessmentSummaryNotifier extends ChangeNotifier {
  ICIQModel? iciq;
  IQOLModel? iqol;
  IPAQModel? ipaq;

  /// Whether [checkCompletedAssessments] has run for the current session.
  ///
  /// Until it has, a null questionnaire means "not fetched yet", not "not
  /// done". The route guard could not tell the two apart, so signing in threw
  /// the patient back into the ICIQ they had already filled in: sign-in
  /// publishes the user before the results have been read back.
  bool assessmentsLoaded = false;

  bool get hasExercisePrescription =>
      assessmentsLoaded && iciq != null && ipaq != null;

  // Resolved lazily. As an eager field initialiser this threw whenever the
  // notifier was built before Supabase.initialize(), which made the class
  // impossible to construct in a test and made AppProviders' own
  // `?? AssessmentSummaryNotifier()` fallback unusable.
  SupabaseClient get _client => Supabase.instance.client;

  /// The exercise protocol for this patient, from their ICIQ severity band and
  /// IPAQ activity level.
  ///
  /// This replaces recommendedStartWeek, which used the same two scores to
  /// skip a milder, more active patient forward to week 2 or 3. Now that those
  /// scores select the programme itself — its exercises, reps, hold times and
  /// days per week — skipping would drop the patient past their own protocol's
  /// baseline activation block, which is where the document puts the
  /// foundational work.
  Protocol get protocol => protocolFor(
    severityBand: iciq?.severityBand,
    activity: ipaq?.activityLevel,
  );

  /// Saves the ICIQ.
  ///
  /// The in-memory value is set only once the write lands. Setting it first
  /// meant a failed save still left the app — and the route guard — believing
  /// the questionnaire was done.
  ///
  /// Answers are sent as given. They used to be clamped with `< 0 ? 0 :`,
  /// which stored an unanswered question as the mildest possible response,
  /// indistinguishable in the database from a genuinely asymptomatic patient.
  Future<AssessmentSaveResult> saveIciq(ICIQModel value) async {
    if (!value.isComplete) return AssessmentSaveResult.incomplete;

    final userId = _client.auth.currentUser?.id;
    if (userId == null) return AssessmentSaveResult.notSignedIn;
    final session = _session;

    try {
      await _client.from('iciq_results').insert({
        'user_id': userId,
        'leak_frequency': value.leakFrequency,
        'leak_amount': value.leakAmount,
        'life_interference': value.lifeInterference,
        'when_leaks': value.whenLeaks,
      });
    } catch (e) {
      debugPrint('ICIQ save error: $e');
      return AssessmentSaveResult.failed;
    }

    if (!_isCurrent(session, userId)) return AssessmentSaveResult.notSignedIn;
    iciq = value;
    notifyListeners();
    return AssessmentSaveResult.saved;
  }

  Future<AssessmentSaveResult> saveIqol(IQOLModel value) async {
    if (!value.isComplete) return AssessmentSaveResult.incomplete;

    final userId = _client.auth.currentUser?.id;
    if (userId == null) return AssessmentSaveResult.notSignedIn;
    final session = _session;

    try {
      final qMap = <String, dynamic>{
        for (var i = 0; i < IQOLModel.itemColumns.length; i++)
          IQOLModel.itemColumns[i]: value.items[i],
      };
      await _client.from('iqol_results').insert({
        'user_id': userId,
        ...qMap,
        'duration_years': value.durationYears,
        'duration_months': value.durationMonths,
        'severity': value.severity,
        'stress_leak': value.stressLeak,
        'urge_leak': value.urgeLeak,
        'freq_code': value.freqCode,
        // `iqol_score` is deliberately absent: it is a generated column in
        // Postgres, which rejects an insert that supplies a value for one
        // (SQLSTATE 428C9). The database derives it from the items above.
      });
    } catch (e) {
      debugPrint('IQOL save error: $e');
      return AssessmentSaveResult.failed;
    }

    if (!_isCurrent(session, userId)) return AssessmentSaveResult.notSignedIn;
    iqol = value;
    notifyListeners();
    return AssessmentSaveResult.saved;
  }

  Future<AssessmentSaveResult> saveIpaq(IPAQModel value) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return AssessmentSaveResult.notSignedIn;
    final session = _session;

    try {
      await _client.from('ipaq_results').insert({
        'user_id': userId,
        'sitting_hours': value.sittingHours,
        'sitting_mins': value.sittingMins,
        'walk_days': value.walkDays,
        'walk_hours': value.walkHours,
        'walk_mins': value.walkMins,
        'moderate_days': value.moderateDays,
        'moderate_hours': value.moderateHours,
        'moderate_mins': value.moderateMins,
        'vigorous_days': value.vigorousDays,
        'vigorous_hours': value.vigorousHours,
        'vigorous_mins': value.vigorousMins,
        // `activity_level` is deliberately absent: it is a generated column in
        // Postgres, which rejects an insert that supplies a value for one
        // (SQLSTATE 428C9). The database derives it from the answers above,
        // and IPAQModel.fromSupabaseRow recomputes it on the way back out.
      });
    } catch (e) {
      debugPrint('IPAQ save error: $e');
      return AssessmentSaveResult.failed;
    }

    if (!_isCurrent(session, userId)) return AssessmentSaveResult.notSignedIn;
    ipaq = value.copyWith(activityLevel: value.computedActivityLevel);
    notifyListeners();
    return AssessmentSaveResult.saved;
  }

  /// Whether the last [checkCompletedAssessments] could not read every
  /// questionnaire back. While it is set, a null questionnaire means "unknown",
  /// and [assessmentsLoaded] stays as it was, so the route guard does not send
  /// a patient who has already finished onboarding back to the ICIQ just
  /// because the app started offline. [retryLoadIfFailed] tries again.
  bool assessmentsLoadFailed = false;

  /// Bumped by [reset], so a load that started before the session ended can
  /// tell that its results no longer belong to anyone.
  int _session = 0;

  bool _isCurrent(int session, String userId) =>
      session == _session && _client.auth.currentUser?.id == userId;

  /// Restores each questionnaire's most recent submission from Supabase.
  ///
  /// A questionnaire with no stored row is reset to null rather than left as
  /// it was, so this is authoritative: signing in as a different patient
  /// cannot leave the previous one's results in memory.
  ///
  /// Each questionnaire is loaded in its own try/catch so that one unreadable
  /// table does not discard the other two. On failure the in-memory value is
  /// left untouched, so a transient network error does not wipe results that
  /// were already loaded — and the load is not marked complete. It used to
  /// be, which told the route guard that an unreadable ICIQ was a missing one.
  ///
  /// Everything read is discarded if the session ended, or another patient
  /// signed in, while the reads were pending: otherwise they landed after
  /// [reset] and the next patient on the device got the previous one's ICIQ.
  Future<void> checkCompletedAssessments() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    final session = _session;

    var failed = false;
    ICIQModel? fetchedIciq;
    IPAQModel? fetchedIpaq;
    IQOLModel? fetchedIqol;
    var gotIciq = false, gotIpaq = false, gotIqol = false;

    try {
      fetchedIciq = await _fetchIciq(userId);
      gotIciq = true;
    } catch (e) {
      failed = true;
      debugPrint('ICIQ restore failed: $e');
    }

    try {
      fetchedIpaq = await _fetchIpaq(userId);
      gotIpaq = true;
    } catch (e) {
      failed = true;
      debugPrint('IPAQ restore failed: $e');
    }

    try {
      fetchedIqol = await _fetchIqol(userId);
      gotIqol = true;
    } catch (e) {
      failed = true;
      debugPrint('IQOL restore failed: $e');
    }

    if (!_isCurrent(session, userId)) return;

    if (gotIciq) iciq = fetchedIciq;
    if (gotIpaq) ipaq = fetchedIpaq;
    if (gotIqol) iqol = fetchedIqol;
    assessmentsLoadFailed = failed;
    if (!failed) assessmentsLoaded = true;
    notifyListeners();
  }

  /// Runs [checkCompletedAssessments] again if the last one failed. Cheap to
  /// call from a screen as it opens: it does nothing once a load has worked.
  Future<void> retryLoadIfFailed() async {
    if (!assessmentsLoadFailed) return;
    await checkCompletedAssessments();
  }

  // Assessments are inserted rather than upserted, so a patient who retakes
  // one has several rows. Newest wins.
  Future<ICIQModel?> _fetchIciq(String userId) async {
    final row = await _client
        .from('iciq_results')
        .select('leak_frequency, leak_amount, life_interference, when_leaks')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();

    return row == null ? null : ICIQModel.fromSupabaseRow(row);
  }

  Future<IPAQModel?> _fetchIpaq(String userId) async {
    final row = await _client
        .from('ipaq_results')
        .select(
          'sitting_hours, sitting_mins, '
          'walk_days, walk_hours, walk_mins, '
          'moderate_days, moderate_hours, moderate_mins, '
          'vigorous_days, vigorous_hours, vigorous_mins',
        )
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();

    return row == null ? null : IPAQModel.fromSupabaseRow(row);
  }

  Future<IQOLModel?> _fetchIqol(String userId) async {
    final columns = [
      ...IQOLModel.itemColumns,
      'duration_years',
      'duration_months',
      'severity',
      'stress_leak',
      'urge_leak',
      'freq_code',
    ].join(', ');

    final row = await _client
        .from('iqol_results')
        .select(columns)
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();

    return row == null ? null : IQOLModel.fromSupabaseRow(row);
  }

  void reset() {
    iciq = null;
    iqol = null;
    ipaq = null;
    assessmentsLoaded = false;
    assessmentsLoadFailed = false;
    _session++;
    notifyListeners();
  }
}
