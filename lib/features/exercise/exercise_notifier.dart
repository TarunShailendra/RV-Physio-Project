import 'dart:async';

import 'package:flutter/foundation.dart';

import 'exercise_log_store.dart';
import 'models/exercise_model.dart';
import 'models/protocol.dart';
import 'protocols/protocol_lookup.dart';
import 'videos/exercise_video.dart';

/// What the patient should be doing right now.
///
/// [betweenReps] is where an exercise rests when the document gives it no
/// relax time. Only the slow pelvic floor holds are prescribed an explicit
/// rest; for a bridge or a leg raise the lowering of the limb is the rest, and
/// putting a number on it would be inventing clinical content. The patient
/// starts the next rep when they are ready.
///
/// [moveIn] and [moveOut] are the movement into and back out of the hold
/// position, timed to the demonstration video. They last no time for an
/// exercise that has no video.
enum ExercisePhase { ready, moveIn, hold, moveOut, rest, betweenReps, finished }

class ExerciseNotifier extends ChangeNotifier {
  ExerciseNotifier({
    this.videoLookup = videoFor,
    ExerciseLogStore store = const SupabaseExerciseLogStore(),
  }) : _store = store;

  final ExerciseLogStore _store;

  /// Finds the demonstration video for an exercise. A seam so tests can stand
  /// in a session that has none.
  final ExerciseVideo? Function(String exerciseKey, ExercisePosition? position)
  videoLookup;

  /// Every completed item, week -> day -> session numbers, exactly as the
  /// log holds them. The source of truth for progress.
  ///
  /// The plans and completed weeks are derived from this for whichever
  /// protocol is current, by [_rebuild]. They used to be the only record,
  /// built once from the protocol held when progress loaded — the severe
  /// fallback, at sign-in — and discarded by applyProtocol, so a patient on
  /// any other protocol lost their ticks and could be locked back into week 1.
  final Map<int, Map<int, Set<int>>> _completed = {};

  /// Items ticked locally whose write has not returned yet. A load that
  /// lands meanwhile must not untick them.
  final Set<(int, int, int)> _pending = {};

  final Map<int, WeeklyPlan> _plans = {};
  final Set<int> _completedWeeks = {};

  /// True when the last attempt to load progress failed. The weeks on screen
  /// are then only what was already known, so the screen offers a retry
  /// rather than presenting them as the whole story.
  bool progressLoadFailed = false;
  DateTime? _protocolStartDate;

  /// Bumped when the shape of the protocol changes — a week completed,
  /// progress reloaded, the start week moved, a reset.
  ///
  /// Separate from the notifier itself so the route guard can listen to
  /// protocol changes without also waking on every tick of the countdown,
  /// which notifies once a second while a session is running.
  final ValueNotifier<int> protocolRevision = ValueNotifier<int>(0);

  WeeklyPlan? currentPlan;
  int currentDayIndex = 0;
  int currentSessionIndex = 0;
  bool isTimerRunning = false;

  /// Seconds left in the current phase.
  ///
  /// Exposed as a ValueNotifier so the countdown does not go through
  /// notifyListeners: it ticks once a second, and every widget watching this
  /// notifier — both chip rows and all four cards — used to rebuild each time
  /// to update one line of text.
  final ValueNotifier<int> secondsRemaining = ValueNotifier<int>(0);

  int get timerSecondsRemaining => secondsRemaining.value;

  /// Which part of the rep the patient is in.
  ExercisePhase phase = ExercisePhase.ready;

  /// 1-based rep the patient is on, out of the session's reps.
  int currentRep = 0;

  /// 1-based set the patient is on, out of the item's sets.
  ///
  /// The document prescribes most items as "reps x sets" and gives no rest
  /// between sets, so the timer finishes a set and waits: the patient starts
  /// the next one when they are ready.
  int currentSet = 0;

  Timer? _timer;

  /// One-shot timer for the movement phases, kept apart from the periodic
  /// countdown so pausing can cancel whichever is running.
  Timer? _movement;

  void _cancelTimers() {
    _timer?.cancel();
    _movement?.cancel();
  }

  /// The video for the item the timer is running, if it has one.
  ExerciseVideo? get currentVideo {
    final session = currentSession;
    if (session == null) return null;
    return videoLookup(session.exerciseKey, _videoPosition(session));
  }

  /// The position the current item's video should show.
  ///
  /// The protocol tables give quick squeezes no position of their own, and
  /// their written steps say to do them in the same position as the slow
  /// squeezes "depending on your plan". So they borrow the position of the
  /// nearest slow squeeze before them in the day — the more advanced one in
  /// the weeks that prescribe two. Without this the video stayed lying down
  /// from week 3 on, while the plan had moved to sitting and then standing.
  ExercisePosition? _videoPosition(ExerciseSession session) {
    if (session.position != null || session.exerciseKey != 'pfmt_quick') {
      return session.position;
    }
    final sessions = currentDay?.sessions ?? const <ExerciseSession>[];
    for (var i = currentSessionIndex - 1; i >= 0; i--) {
      if (sessions[i].exerciseKey == 'pfmt_slow') return sessions[i].position;
    }
    return null;
  }

  /// Index into [ExerciseVideo.sides] for [currentRep]: 0 unless the video
  /// alternates, when the sides go A, B, A, B and restart on A each set.
  int get currentSideIndex {
    final video = currentVideo;
    if (video == null || currentRep < 1) return 0;
    return video.sideForRep(currentRep) == video.sides.first ? 0 : 1;
  }

  /// Makes the item at [sessionIndex] the one the timer runs, and resets it.
  ///
  /// The detail sheet used to leave this unsaid, so its timer always ran the
  /// day's first unfinished item whatever the patient had opened.
  void selectSession(int sessionIndex) {
    final day = currentDay;
    if (day == null ||
        sessionIndex < 0 ||
        sessionIndex >= day.sessions.length) {
      return;
    }
    currentSessionIndex = sessionIndex;
    _resetTimer();
    notifyListeners();
  }

  /// The programme this patient is following, chosen from their ICIQ severity
  /// band and IPAQ activity level.
  ///
  /// Defaults to the severe protocol, which is the most conservative the
  /// document defines. A patient whose questionnaires have not loaded yet must
  /// never be shown a harder plan than they should have.
  Protocol get protocol => _protocol;
  Protocol _protocol = protocolFor();

  /// Adopts the protocol chosen from the patient's questionnaires and
  /// rebuilds every plan for it from the completed items.
  ///
  /// This used to discard the plans and keep the completed weeks worked out
  /// under the previous protocol. A week open on screen now stays open,
  /// rebuilt under the new protocol, so the screen never loses its plan.
  ///
  /// Replaces loadRecommendedWeek, which took a start week derived from the
  /// same two scores and skipped the patient forward to it. Now that those
  /// scores choose the programme itself, skipping would drop the patient past
  /// their own protocol's baseline activation block.
  void applyProtocol(Protocol protocol) {
    if (protocol.id == _protocol.id) return;
    _protocol = protocol;
    _rebuild();
    final openWeek = currentPlan?.weekNumber;
    if (openWeek != null) {
      // The week's days and items have changed shape; a day or item index
      // from the old plan means nothing in the new one.
      _openWeek(canAccessWeek(openWeek) ? openWeek : highestUnlockedWeek);
    }
    protocolRevision.value++;
    notifyListeners();
  }

  /// Rebuilds the plans and completed weeks from [_completed] for the current
  /// protocol. A week with nothing completed is built when it is opened.
  void _rebuild() {
    _plans.clear();
    _completedWeeks.clear();
    for (final week in _completed.keys) {
      if (week < 1 || week > 8) continue;
      final plan = _planFor(week);
      _plans[week] = plan;
      if (plan.isCompleted) _completedWeeks.add(week);
    }
    final openWeek = currentPlan?.weekNumber;
    if (openWeek != null) currentPlan = _plans[openWeek] ??= _planFor(openWeek);
  }

  WeeklyPlan _planFor(int week) => WeeklyPlan.forProtocol(
    _protocol,
    week,
    completed: _completed[week] ?? const {},
  );

  /// Rebuilds one week after an item in it was ticked or unticked.
  void _refreshWeek(int week) {
    final plan = _planFor(week);
    _plans[week] = plan;
    if (plan.isCompleted) {
      _completedWeeks.add(week);
    } else {
      _completedWeeks.remove(week);
    }
    if (currentPlan?.weekNumber == week) currentPlan = plan;
  }

  /// Opens [week] at its first unfinished day and item, with a fresh timer.
  void _openWeek(int week) {
    currentPlan = _plans[week] ??= _planFor(week);
    currentDayIndex = _firstIncompleteDay(currentPlan!);
    currentSessionIndex = _firstIncompleteSession();
    _resetTimer();
  }

  /// Furthest week the patient may open: the first one they have not finished.
  ///
  /// This used to be floored at a recommended start week. Every patient now
  /// begins their own protocol at week 1.
  int get highestUnlockedWeek {
    for (var week = 1; week < 8; week++) {
      if (!_completedWeeks.contains(week)) return week;
    }
    return 8;
  }

  bool canAccessWeek(int week) => week >= 1 && week <= highestUnlockedWeek;
  bool get isWeekOneComplete => _completedWeeks.contains(1);

  /// Days the exercise protocol is meant to run for before reassessment.
  /// Descriptive only: it no longer gates [isIqolAvailable].
  static const int protocolDurationDays = 7;

  /// When the patient's protocol began — their earliest completed session, or
  /// the first time they opened a week.
  DateTime? get protocolStartDate => _protocolStartDate;

  @visibleForTesting
  set protocolStartDate(DateTime? value) => _protocolStartDate = value;

  int get daysSinceProtocolStart {
    final start = _protocolStartDate;
    if (start == null) return 0;
    return DateTime.now().difference(start).inDays;
  }

  /// The I-QOL opens once a full week of the protocol is done.
  ///
  /// "A full week" means any week the patient has finished, not week 1
  /// specifically: asking for week 1 stranded anyone whose assessments start
  /// them at week 2 or 3, since they would finish their own first week and
  /// never be offered the questionnaire.
  ///
  /// Completing a week no longer also requires that a week has elapsed. The
  /// protocol places the I-QOL after seven days of exercises, and all 35
  /// sessions can be tapped through in a couple of minutes, so with the app
  /// alone the questionnaire can now be reached the same day the protocol
  /// starts. [daysSinceProtocolStart] still records how long it actually
  /// took, which is the figure that matters when reading the results back.
  bool get isIqolAvailable => _completedWeeks.isNotEmpty;

  DayPlan? get currentDay =>
      currentPlan != null && currentDayIndex < currentPlan!.days.length
      ? currentPlan!.days[currentDayIndex]
      : null;

  ExerciseSession? get currentSession =>
      currentDay != null && currentSessionIndex < currentDay!.sessions.length
      ? currentDay!.sessions[currentSessionIndex]
      : null;

  void loadWeek(int week) {
    if (!canAccessWeek(week)) return;
    _protocolStartDate ??= DateTime.now();
    _openWeek(week);
    notifyListeners();
  }

  void selectDay(int dayIndex) {
    if (currentPlan == null) return;
    currentDayIndex = dayIndex;
    currentSessionIndex = _firstIncompleteSession();
    _resetTimer();
    notifyListeners();
  }

  /// Reads the patient's completed items back and rebuilds every plan from
  /// them for the current protocol.
  ///
  /// The protocol may not be known yet when this runs, and that no longer
  /// loses anything: the rows are kept, and [applyProtocol] rebuilds from
  /// them.
  Future<void> loadProgress() async {
    final String? userId;
    final List<Map<String, dynamic>> rows;
    try {
      userId = _store.currentUserId;
      if (userId == null) return;
      rows = await _store.fetchCompleted(userId);
    } catch (e) {
      debugPrint('loadProgress failed: $e');
      // Keep whatever is already known rather than presenting an empty week
      // as the truth. The screen offers a retry.
      progressLoadFailed = true;
      notifyListeners();
      return;
    }

    // The patient signed out, or someone else signed in, while this was in
    // flight. These rows are not theirs.
    if (_store.currentUserId != userId) return;

    progressLoadFailed = false;
    _completed
      ..clear()
      ..addAll(completedFromRows(rows));
    for (final (week, day, session) in _pending) {
      _completed
          .putIfAbsent(week, () => <int, Set<int>>{})
          .putIfAbsent(day, () => <int>{})
          .add(session);
    }
    _rebuild();

    // Any plan on screen was replaced. Keep the week the patient was on.
    final plan = currentPlan;
    if (plan != null) {
      final day = _firstIncompleteDay(plan);
      final moved = day != currentDayIndex;
      currentDayIndex = day;
      final index = _firstIncompleteSession();
      if (moved || index != currentSessionIndex) {
        // The timer belonged to another item; never carry its rep and
        // phase over to this one.
        currentSessionIndex = index;
        _resetTimer();
      } else if (phase == ExercisePhase.ready) {
        // Same item: refresh the idle readout, but never overwrite a
        // countdown the patient is in the middle of.
        secondsRemaining.value = _secondsForCurrentSession();
      }
    }

    protocolRevision.value++;

    // The protocol started when the patient first exercised, not when this
    // device happened to load their progress.
    for (final row in rows) {
      final at = DateTime.tryParse(row['completed_at']?.toString() ?? '');
      if (at == null) continue;
      if (_protocolStartDate == null || at.isBefore(_protocolStartDate!)) {
        _protocolStartDate = at;
      }
    }

    notifyListeners();
  }

  void startTimer() {
    if (isTimerRunning || currentPlan == null) return;
    final session = currentSession;
    if (session == null || session.isCompleted) return;

    final hold = session.holdSeconds;
    // Items prescribed without a hold — clamshells, leg circles, the quick
    // pelvic floor squeezes — are counted by the patient, not timed. There is
    // nothing to count down, so the detail sheet offers "mark done" instead.
    if (hold == null) return;

    switch (phase) {
      case ExercisePhase.ready:
      case ExercisePhase.finished:
        currentRep = 1;
        currentSet = 1;
        phase = ExercisePhase.moveIn;
        secondsRemaining.value = hold;
      case ExercisePhase.betweenReps:
        currentRep++;
        phase = ExercisePhase.moveIn;
        secondsRemaining.value = hold;
      case ExercisePhase.moveIn:
      case ExercisePhase.hold:
      case ExercisePhase.moveOut:
      case ExercisePhase.rest:
        break; // resuming; a paused movement replays from its beginning
    }

    isTimerRunning = true;
    notifyListeners();
    _runPhase(session);
  }

  /// Starts whatever drives the current phase: a one-shot timer for a
  /// movement, the once-a-second countdown for a hold or rest.
  void _runPhase(ExerciseSession session) {
    switch (phase) {
      case ExercisePhase.moveIn:
        _runMovement(_side.intoDuration, () => _enterHold(session));
      case ExercisePhase.moveOut:
        _runMovement(_side.outDuration, () => _afterMoveOut(session));
      case ExercisePhase.hold:
      case ExercisePhase.rest:
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (secondsRemaining.value > 1) {
            secondsRemaining.value--;
            return;
          }
          timer.cancel();
          _advancePhase(session);
        });
      case ExercisePhase.ready:
      case ExercisePhase.betweenReps:
      case ExercisePhase.finished:
        break;
    }
  }

  /// Runs [then] after [duration]. A zero-length movement (a session with no
  /// video) completes immediately, so the timer behaves as it did before
  /// movements existed.
  void _runMovement(Duration duration, VoidCallback then) {
    if (duration <= Duration.zero) {
      then();
      return;
    }
    _movement = Timer(duration, then);
  }

  VideoSide get _side {
    final video = currentVideo;
    if (video == null) return _noMovement;
    return video.sideForRep(currentRep < 1 ? 1 : currentRep);
  }

  static const _noMovement = VideoSide(
    intoStartMs: 0,
    holdMs: 0,
    outStartMs: 0,
    outEndMs: 0,
  );

  void _enterHold(ExerciseSession session) {
    phase = ExercisePhase.hold;
    secondsRemaining.value = session.holdSeconds ?? 0;
    notifyListeners();
    _runPhase(session);
  }

  void _afterMoveOut(ExerciseSession session) {
    final relax = session.relaxSeconds;
    if (relax != null) {
      phase = ExercisePhase.rest;
      secondsRemaining.value = relax;
      notifyListeners();
      _runPhase(session);
      return;
    }
    // No prescribed rest: stop the clock and wait for the patient rather
    // than inventing a gap the document does not give.
    if (currentRep < (session.reps ?? 1)) {
      _cancelTimers();
      isTimerRunning = false;
      phase = ExercisePhase.betweenReps;
      secondsRemaining.value = 0;
      notifyListeners();
      return;
    }
    _finishReps();
  }

  /// Moves on once a hold or a rest has counted down; movements are handled
  /// by [_runMovement].
  ///
  /// The timer used to be one flat countdown of reps x (hold + rest) that did
  /// nothing on reaching zero: no cue for when to contract or release, which
  /// is the whole point of a pelvic floor protocol.
  void _advancePhase(ExerciseSession session) {
    if (phase == ExercisePhase.hold) {
      phase = ExercisePhase.moveOut;
      secondsRemaining.value = 0;
      notifyListeners();
      _runPhase(session);
      return;
    }

    // The rest is over.
    if (currentRep < (session.reps ?? 1)) {
      currentRep++;
      phase = ExercisePhase.moveIn;
      secondsRemaining.value = session.holdSeconds ?? 0;
      notifyListeners();
      _runPhase(session);
      return;
    }

    _finishReps();
  }

  /// Ends a set. If the item prescribes another one, the clock stops and waits
  /// for the patient rather than inventing a rest the document does not give.
  void _finishReps() {
    _cancelTimers();
    isTimerRunning = false;
    secondsRemaining.value = 0;

    final session = currentSession;
    if (session != null && currentSet < session.sets) {
      currentSet++;
      currentRep = 0;
      phase = ExercisePhase.betweenReps;
    } else {
      phase = ExercisePhase.finished;
    }
    notifyListeners();
  }

  void pauseTimer() {
    if (!isTimerRunning) return;
    _cancelTimers();
    isTimerRunning = false;
    notifyListeners();
  }

  /// Marks an item done and saves it. Returns whether the save landed.
  ///
  /// The tick shows straight away and is rolled back if the write fails. A
  /// failure used to be only logged, leaving the item ticked on screen and
  /// gone on the next launch.
  ///
  /// [protocolRevision] moves only once the write has landed. Moving it first
  /// let the route guard send the patient on to the I-QOL while the detail
  /// sheet was still waiting on the save, removing the page beneath it.
  Future<bool> completeSession(int dayIndex, int sessionIndex) async {
    final plan = currentPlan;
    if (plan == null) return false;
    if (dayIndex < 0 || dayIndex >= plan.days.length) return false;
    if (sessionIndex < 0 ||
        sessionIndex >= plan.days[dayIndex].sessions.length) {
      return false;
    }

    final session = plan.days[dayIndex].sessions[sessionIndex];
    if (session.isCompleted) return true;
    final key = (session.week, session.day, session.sessionNumber);

    // Nothing can be saved without a patient, so nothing is ticked.
    final userId = _store.currentUserId;
    if (userId == null) return false;

    _pending.add(key);
    _setCompleted(key, true);
    if (dayIndex == currentDayIndex) {
      currentSessionIndex = _firstIncompleteSession();
    }
    _resetTimer();
    notifyListeners();

    var saved = true;
    try {
      await _store.saveCompleted({
        'user_id': userId,
        'week_number': session.week,
        'day_number': session.day,
        'session_number': session.sessionNumber,
        'exercise_key': session.exerciseKey,
        'exercise_name': session.exerciseName,
        'reps': session.reps,
        'hold_seconds': session.holdSeconds,
        'rest_seconds': session.relaxSeconds,
        'completed': true,
        'duration_seconds': _durationSeconds(session),
        'completed_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('exercise_logs upsert failed: $e');
      saved = false;
    }

    // Signed out meanwhile: reset() has already cleared everything.
    if (!_pending.remove(key)) return saved;

    if (saved) {
      protocolRevision.value++;
    } else {
      _setCompleted(key, false);
      if (currentPlan?.weekNumber == session.week &&
          dayIndex == currentDayIndex) {
        currentSessionIndex = sessionIndex;
        _resetTimer();
      }
    }
    notifyListeners();
    return saved;
  }

  void _setCompleted((int, int, int) key, bool done) {
    final (week, day, session) = key;
    if (done) {
      _completed
          .putIfAbsent(week, () => <int, Set<int>>{})
          .putIfAbsent(day, () => <int>{})
          .add(session);
    } else {
      _completed[week]?[day]?.remove(session);
    }
    _refreshWeek(week);
  }

  int _firstIncompleteDay(WeeklyPlan plan) {
    final index = plan.days.indexWhere((d) => !d.isCompleted);
    return index == -1 ? plan.days.length - 1 : index;
  }

  int _firstIncompleteSession() {
    final day = currentDay;
    if (day == null) return 0;
    final index = day.sessions.indexWhere((s) => !s.isCompleted);
    return index == -1 ? day.sessions.length - 1 : index;
  }

  /// Prescribed seconds of work for [session]: reps x (hold + relax) x sets.
  ///
  /// Zero for items prescribed without a hold, which are counted rather than
  /// timed. Sets are included because one item now covers all of its sets.
  int _durationSeconds(ExerciseSession session) {
    final reps = session.reps ?? 0;
    final hold = session.holdSeconds ?? 0;
    final relax = session.relaxSeconds ?? 0;
    return reps * (hold + relax) * session.sets;
  }

  int _secondsForCurrentSession() {
    final session = currentSession;
    if (session == null) return 0;
    return _durationSeconds(session);
  }

  void _resetTimer() {
    _cancelTimers();
    isTimerRunning = false;
    phase = ExercisePhase.ready;
    currentRep = 0;
    currentSet = 0;
    secondsRemaining.value = _secondsForCurrentSession();
  }

  void reset() {
    _cancelTimers();
    _timer = null;
    _movement = null;
    _completed.clear();
    _pending.clear();
    _plans.clear();
    _completedWeeks.clear();
    progressLoadFailed = false;
    _protocol = protocolFor();
    _protocolStartDate = null;
    currentPlan = null;
    currentDayIndex = 0;
    currentSessionIndex = 0;
    isTimerRunning = false;
    phase = ExercisePhase.ready;
    currentRep = 0;
    currentSet = 0;
    secondsRemaining.value = 0;
    protocolRevision.value++;
    notifyListeners();
  }

  @override
  void dispose() {
    _cancelTimers();
    secondsRemaining.dispose();
    protocolRevision.dispose();
    super.dispose();
  }
}
