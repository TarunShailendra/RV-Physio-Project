import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/locale/digits.dart';
import '../../../core/theme/patient_colors.dart';
import '../../../core/widgets/patient_feedback.dart';
import '../../../l10n/app_localizations.dart';
import '../content/exercise_content.dart';
import '../exercise_notifier.dart';
import '../models/exercise_model.dart';
import '../models/protocol.dart';
import 'exercise_demo_video.dart';

/// Opens one exercise: what it is, how to do it, what not to do, and — when
/// the document prescribes a hold — a timer for it.
///
/// Before this existed the app showed an exercise name and a rep count and
/// left the patient to work out the rest. The instructions come from the
/// protocol document and are the same text a physiotherapist would read out.
Future<void> showExerciseDetail(
  BuildContext context,
  ExerciseSession session,
  int dayIndex,
  int sessionIndex,
) {
  // The timer runs whichever item the notifier has selected, so opening an
  // item has to select it.
  // Reopening the item already selected must not reset a running timer.
  final notifier = context.read<ExerciseNotifier>();
  if (notifier.currentSessionIndex != sessionIndex) {
    notifier.selectSession(sessionIndex);
  }
  final protocolId = notifier.protocol.id;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scrollController) => _ExerciseDetail(
        session: session,
        protocolId: protocolId,
        dayIndex: dayIndex,
        sessionIndex: sessionIndex,
        scrollController: scrollController,
      ),
    ),
    // The countdown is only on this sheet. Left running behind it, it went on
    // counting reps the patient could no longer see.
  ).whenComplete(notifier.pauseTimer);
}

class _ExerciseDetail extends StatefulWidget {
  const _ExerciseDetail({
    required this.session,
    required this.protocolId,
    required this.dayIndex,
    required this.sessionIndex,
    required this.scrollController,
  });

  final ExerciseSession session;
  final String protocolId;
  final int dayIndex;
  final int sessionIndex;
  final ScrollController scrollController;

  @override
  State<_ExerciseDetail> createState() => _ExerciseDetailState();
}

class _ExerciseDetailState extends State<_ExerciseDetail> {
  /// True while "Mark as done" is waiting on the save. A second tap used to
  /// save twice and pop twice.
  bool _saving = false;

  ExerciseSession get session => widget.session;
  int get dayIndex => widget.dayIndex;
  int get sessionIndex => widget.sessionIndex;
  ScrollController get scrollController => widget.scrollController;

  /// Whether this item is done, as the notifier has it now. The session the
  /// sheet was opened with is a snapshot and never changes.
  bool _isDone(ExerciseNotifier notifier) {
    final days = notifier.currentPlan?.days;
    if (days == null || dayIndex >= days.length) return session.isCompleted;
    final sessions = days[dayIndex].sessions;
    if (sessionIndex >= sessions.length) return session.isCompleted;
    final live = sessions[sessionIndex];
    if (live.week != session.week ||
        live.day != session.day ||
        live.sessionNumber != session.sessionNumber) {
      return session.isCompleted;
    }
    return live.isCompleted;
  }

  Future<void> _markDone(ExerciseNotifier notifier) async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context)!;
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _saving = true);

    final saved = await notifier.completeSession(
      dayIndex,
      sessionIndex,
      expected: session,
    );

    if (mounted) {
      setState(() => _saving = false);
      if (saved && route?.isCurrent == true) PatientFeedback.success();
    }
    // Close the sheet only if it is still the route on top. The patient may
    // have dismissed it while the save was out, or the route guard moved
    // them on; popping regardless took the page beneath the sheet instead.
    // It closes on a failure too, so the message below is not hidden by it.
    if (route != null && route.isCurrent) navigator.pop();
    if (!saved) {
      messenger?.showSnackBar(SnackBar(content: Text(l10n.exerciseSaveFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final notifier = context.watch<ExerciseNotifier>();
    if (notifier.protocol.id != widget.protocolId ||
        notifier.currentPlan?.weekNumber != session.week ||
        notifier.currentDayIndex != dayIndex) {
      return Center(
        child: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.close),
        ),
      );
    }
    final language = Localizations.localeOf(context).languageCode;
    final text = exerciseContent[session.exerciseKey]?.forLocale(language);

    // The video is pinned above the scrollable content so it stays in view
    // (and mounted) while the patient scrolls to the timer.
    return LayoutBuilder(
      builder: (context, constraints) {
        // Leave room for the timer when the sheet is short. On a phone the
        // video can use more of the available height while staying 16:9.
        final videoFraction = constraints.maxWidth < 600 ? 0.46 : 0.4;
        final videoHeight = constraints.maxHeight * videoFraction;
        final maxWidth = ((videoHeight - 16) * 16 / 9).clamp(0.0, 640.0);
        // "Mark as done" stays in reach without scrolling past the
        // instructions, unless the sheet is too short to spare the room. Then
        // it is at the end of the list.
        final pinned = constraints.maxHeight >= 360;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: ExerciseDemoVideo(session: session),
                ),
              ),
            ),
            Expanded(child: _content(context, l10n, notifier, text, pinned)),
            if (pinned)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: PatientPalette.of(context).border),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: _markDoneButton(l10n, notifier),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _content(
    BuildContext context,
    AppLocalizations l10n,
    ExerciseNotifier notifier,
    ExerciseText? text,
    bool pinned,
  ) {
    final palette = PatientPalette.of(context);
    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        Text(
          session.exerciseName,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        // Exercises the document prescribes without a hold are counted by the
        // patient, not timed, so there is no countdown to show for them.
        if (session.holdSeconds != null) ...[
          _Timer(
            session: session,
            dayIndex: dayIndex,
            sessionIndex: sessionIndex,
            notifier: notifier,
          ),
          const SizedBox(height: 20),
        ],

        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (session.position != null)
              _Chip(label: _positionLabel(session.position!, l10n)),
            if (session.reps != null)
              _Chip(
                label: session.holdSeconds == null
                    ? l10n.repsOnly(session.reps!)
                    : l10n.repsAndHold(session.reps!, session.holdSeconds!),
              ),
            if (session.sets > 1) _Chip(label: l10n.setsLabel(session.sets)),
          ],
        ),
        const SizedBox(height: 20),

        if (text != null) ...[
          _Heading(l10n.startingPosition),
          Text(text.startingPosition),
          const SizedBox(height: 20),
          _Heading(l10n.howToDoIt),
          for (var i = 0; i < text.steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      localDigits(context, '${i + 1}.'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(child: Text(text.steps[i])),
                ],
              ),
            ),
          if (text.tip != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.tint,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(text.tip!)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          _RuleList(
            title: l10n.doLabel,
            rules: text.dos,
            icon: Icons.check_circle_outline,
            color: palette.teal,
          ),
          const SizedBox(height: 12),
          _RuleList(
            title: l10n.dontLabel,
            rules: text.donts,
            icon: Icons.cancel_outlined,
            color: palette.error,
          ),
          const SizedBox(height: 24),
        ],

        if (!pinned) _markDoneButton(l10n, notifier),
      ],
    );
  }

  Widget _markDoneButton(AppLocalizations l10n, ExerciseNotifier notifier) {
    final palette = PatientPalette.of(context);
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: palette.accent,
        foregroundColor: palette.onAccent,
        minimumSize: const Size.fromHeight(48),
      ),
      onPressed: _saving || _isDone(notifier)
          ? null
          : () => _markDone(notifier),
      child: Text(l10n.markAsDone),
    );
  }

  String _positionLabel(ExercisePosition position, AppLocalizations l10n) =>
      switch (position) {
        ExercisePosition.supine => l10n.positionSupine,
        ExercisePosition.sitting => l10n.positionSitting,
        ExercisePosition.standing => l10n.positionStanding,
      };
}

class _Timer extends StatelessWidget {
  const _Timer({
    required this.session,
    required this.dayIndex,
    required this.sessionIndex,
    required this.notifier,
  });

  final int dayIndex;
  final int sessionIndex;

  /// Starts the timer on the item this sheet shows. Opening the sheet selected
  /// it, but loadProgress can move the selection back to the day's first
  /// unfinished item while the sheet is open, after a login on a slow network.
  void _start() {
    if (notifier.currentDayIndex != dayIndex) notifier.selectDay(dayIndex);
    if (notifier.currentSessionIndex != sessionIndex) {
      notifier.selectSession(sessionIndex);
    }
    notifier.startTimer();
  }

  final ExerciseSession session;
  final ExerciseNotifier notifier;

  /// Whether the notifier's timer is on the item this sheet shows.
  bool get _isThisItem =>
      notifier.currentDayIndex == dayIndex &&
      notifier.currentSessionIndex == sessionIndex;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final phase = _isThisItem ? notifier.phase : ExercisePhase.ready;
    final running = _isThisItem && notifier.isTimerRunning;
    final isBetweenReps = phase == ExercisePhase.betweenReps;
    final rep = _isThisItem && notifier.currentRep > 0
        ? notifier.currentRep
        : 1;
    final set = _isThisItem && notifier.currentSet > 0
        ? notifier.currentSet
        : 1;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.tint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ValueListenableBuilder<int>(
                  valueListenable: notifier.secondsRemaining,
                  builder: (context, seconds, _) => _TimerRing(
                    phase: phase,
                    running: running,
                    // Before a rep starts, the hold that is coming.
                    seconds: phase == ExercisePhase.ready || isBetweenReps
                        ? session.holdSeconds!
                        : seconds,
                    total: phase == ExercisePhase.rest
                        ? session.relaxSeconds ?? 0
                        : session.holdSeconds!,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _phaseLabel(phase, l10n),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: palette.accent,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 4),
                      if (session.reps != null)
                        Text(l10n.exerciseRepProgress(rep, session.reps!)),
                      if (session.sets > 1)
                        Text(l10n.setOfTotal(set, session.sets)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: palette.onAccent,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: running ? notifier.pauseTimer : _start,
              icon: Icon(
                running
                    ? Icons.pause
                    : isBetweenReps
                    ? Icons.skip_next
                    : Icons.play_arrow,
              ),
              label: Text(
                running
                    ? l10n.pause
                    : isBetweenReps
                    ? l10n.nextRep
                    : l10n.start,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _phaseLabel(ExercisePhase phase, AppLocalizations l10n) =>
      switch (phase) {
        ExercisePhase.moveIn => l10n.getIntoPosition,
        ExercisePhase.hold => l10n.hold,
        ExercisePhase.moveOut => l10n.returnToStart,
        ExercisePhase.rest => l10n.rest,
        ExercisePhase.betweenReps => l10n.nextRep,
        ExercisePhase.finished => l10n.markAsDone,
        ExercisePhase.ready => l10n.getIntoPosition,
      };
}

/// The countdown: a ring that fills through the hold and empties through the
/// rest, around the seconds left.
class _TimerRing extends StatelessWidget {
  const _TimerRing({
    required this.phase,
    required this.running,
    required this.seconds,
    required this.total,
  });

  final ExercisePhase phase;
  final bool running;

  /// Seconds left of [total] in a hold or a rest.
  final int seconds;
  final int total;

  static const double _size = 88;

  /// How full the ring is, or is heading for by the end of this second.
  double get _fill {
    // While the clock runs the ring is always moving towards the next tick,
    // so it reaches the end as the phase does.
    final left = running ? seconds - 1 : seconds;
    final double fill = switch (phase) {
      ExercisePhase.hold when total > 0 => 1 - left / total,
      ExercisePhase.rest when total > 0 => left / total,
      ExercisePhase.moveOut || ExercisePhase.finished => 1,
      _ => 0,
    };
    return fill.clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isMoving =
        phase == ExercisePhase.moveIn || phase == ExercisePhase.moveOut;
    final counting =
        running &&
        (phase == ExercisePhase.hold || phase == ExercisePhase.rest);
    final style = Theme.of(context).textTheme.headlineMedium?.copyWith(
      color: palette.ink,
      fontWeight: FontWeight.w700,
    );

    return SizedBox.square(
      dimension: _size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: _fill),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : counting
                ? const Duration(seconds: 1)
                : const Duration(milliseconds: 250),
            builder: (context, fill, _) => ExcludeSemantics(
              child: CircularProgressIndicator(
                value: fill,
                strokeWidth: 8,
                strokeAlign: CircularProgressIndicator.strokeAlignInside,
                strokeCap: StrokeCap.round,
                backgroundColor: palette.surface,
                color: phase == ExercisePhase.rest
                    ? palette.teal
                    : palette.accent,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: phase == ExercisePhase.finished
                  ? Icon(Icons.check_rounded, size: 40, color: palette.accent)
                  : Text(
                      isMoving ? '–' : localDigits(context, seconds),
                      semanticsLabel: isMoving ? null : l10n.seconds(seconds),
                      style: style,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

class _RuleList extends StatelessWidget {
  const _RuleList({
    required this.title,
    required this.rules,
    required this.icon,
    required this.color,
  });

  final String title;
  final List<String> rules;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Heading(title),
      for (final rule in rules)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(child: Text(rule)),
            ],
          ),
        ),
    ],
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: PatientPalette.of(context).tint,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(label, style: Theme.of(context).textTheme.bodySmall),
  );
}
