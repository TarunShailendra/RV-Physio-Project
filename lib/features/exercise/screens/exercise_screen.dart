import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/brand/rv_physio_logo.dart';
import '../../../core/theme/patient_colors.dart';
import '../../../core/widgets/patient_feedback.dart';
import '../../../l10n/app_localizations.dart';
import '../../assessment/notifiers/assessment_summary_notifier.dart';
import '../content/exercise_content.dart';
import '../exercise_notifier.dart';
import '../models/exercise_model.dart';
import '../protocols/exercise_catalogue.dart';
import 'exercise_detail_sheet.dart';

class ExerciseScreen extends StatefulWidget {
  const ExerciseScreen({super.key});

  @override
  State<ExerciseScreen> createState() => _ExerciseScreenState();
}

class _ExerciseScreenState extends State<ExerciseScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AssessmentSummaryNotifier>().retryLoadIfFailed();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final notifier = context.watch<ExerciseNotifier>();
    final summary = context.watch<AssessmentSummaryNotifier>();
    final plan = notifier.currentPlan;
    final l10n = AppLocalizations.of(context)!;
    final ready =
        summary.hasExercisePrescription &&
        summary.protocol.id == notifier.protocol.id;
    if (ready && plan == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            notifier.currentPlan != null ||
            !summary.hasExercisePrescription ||
            summary.protocol.id != notifier.protocol.id) {
          return;
        }
        notifier.loadWeek(notifier.highestUnlockedWeek);
      });
    }

    // Until the questionnaires have been read back the plan on offer is the
    // severe fallback, not this patient's. Showing it let them work through
    // a whole session of the wrong items, logged under the fallback's
    // session numbers. While loading that lasts a moment; once a load has
    // failed it lasts until the network is back, so say so instead.
    final Widget body;
    if (summary.assessmentsLoadFailed && !summary.assessmentsLoaded) {
      body = _AssessmentsUnavailable(
        onRetry: () =>
            context.read<AssessmentSummaryNotifier>().retryLoadIfFailed(),
      );
    } else if (!ready || plan == null) {
      body = Center(child: CircularProgressIndicator(color: palette.teal));
    } else {
      body = _ExerciseContent(notifier: notifier, plan: plan);
    }

    return Scaffold(
      backgroundColor: palette.page,
      appBar: AppBar(
        title: Text(l10n.exercise),
        backgroundColor: palette.page,
        foregroundColor: palette.ink,
        surfaceTintColor: palette.page,
        centerTitle: false,
        titleTextStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
          color: palette.ink,
          fontSize: 23,
          fontWeight: FontWeight.w700,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.health_and_safety_outlined),
            tooltip: l10n.safetyGuidance,
            onPressed: () => _showSafety(context),
          ),
        ],
      ),
      body: body,
    );
  }
}

/// Shown in place of the plan while the patient's questionnaires cannot be
/// read, since without them there is no knowing which plan is theirs.
class _AssessmentsUnavailable extends StatelessWidget {
  const _AssessmentsUnavailable({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, size: 32, color: palette.teal),
            const SizedBox(height: 12),
            Text(
              l10n.exercisePlanNeedsAssessments,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: palette.onAccent,
              ),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}

void _showSafety(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Text(
            l10n.safetyGuidance,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.doLabel,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          for (final rule in generalDos)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 18,
                    color: PatientPalette.of(context).teal,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(rule)),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Text(
            l10n.dontLabel,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          for (final rule in generalDonts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.cancel_outlined,
                    size: 18,
                    color: PatientPalette.of(context).error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(rule)),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _ExerciseContent extends StatefulWidget {
  const _ExerciseContent({required this.notifier, required this.plan});

  final ExerciseNotifier notifier;
  final WeeklyPlan plan;

  @override
  State<_ExerciseContent> createState() => _ExerciseContentState();
}

class _ExerciseContentState extends State<_ExerciseContent> {
  final _scroll = ScrollController();

  /// The day on screen at the last build, and whether it was finished.
  (int, int)? _day;
  bool _dayDone = false;

  ExerciseNotifier get notifier => widget.notifier;
  WeeklyPlan get plan => widget.plan;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Finishing a day leaves the patient at the bottom of the list, below the
  /// card that celebrates it. Bring that card into view.
  void _showCelebration(DayPlan day) {
    final id = (plan.weekNumber, day.dayNumber);
    final justFinished = id == _day && !_dayDone && day.isCompleted;
    _day = id;
    _dayDone = day.isCompleted;
    if (!justFinished) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(0);
      } else {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final currentDay = notifier.currentDay;

    if (currentDay == null) {
      return Center(child: CircularProgressIndicator(color: palette.teal));
    }
    _showCelebration(currentDay);

    return SafeArea(
      top: false,
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inset = ((constraints.maxWidth - 680) / 2)
              .clamp(16.0, double.infinity)
              .toDouble();
          return ListView(
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(inset, 12, inset, 28),
            children: [
              if (notifier.progressLoadFailed) ...[
                _ProgressLoadError(
                  onRetry: () {
                    notifier.loadProgress();
                    context
                        .read<AssessmentSummaryNotifier>()
                        .retryLoadIfFailed();
                  },
                ),
                const SizedBox(height: 14),
              ],
              _WeekCard(plan: plan, notifier: notifier),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (var index = 0; index < plan.days.length; index++)
                    _DayChip(
                      day: plan.days[index],
                      selected: index == notifier.currentDayIndex,
                      onSelected: () {
                        if (index != notifier.currentDayIndex) {
                          PatientFeedback.selection();
                        }
                        notifier.selectDay(index);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.dayNumber(currentDay.dayNumber),
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    l10n.itemsDoneOfTotal(
                      currentDay.completedCount,
                      currentDay.sessions.length,
                    ),
                    style: TextStyle(
                      color: palette.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (currentDay.isCompleted) ...[
                _DayDoneCard(
                  key: ValueKey((plan.weekNumber, currentDay.dayNumber)),
                  day: currentDay,
                  plan: plan,
                ),
                const SizedBox(height: 14),
              ],
              _DayItems(day: currentDay, dayIndex: notifier.currentDayIndex),
            ],
          );
        },
      ),
    );
  }
}

/// Congratulates the patient on a finished day, or on the whole week when this
/// day was the last of it.
class _DayDoneCard extends StatelessWidget {
  const _DayDoneCard({required this.day, required this.plan, super.key});

  final DayPlan day;
  final WeeklyPlan plan;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.celebration,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const CelebrationFlower(size: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.isCompleted
                        ? l10n.weekDoneTitle(plan.weekNumber)
                        : l10n.dayDoneTitle(day.dayNumber),
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(l10n.dayDoneBody, style: TextStyle(color: palette.ink)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The day's items, in the document's order, under a heading for each group.
class _DayItems extends StatelessWidget {
  const _DayItems({required this.day, required this.dayIndex});

  final DayPlan day;
  final int dayIndex;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final groups = <ExerciseGroup, List<int>>{};
    for (var index = 0; index < day.sessions.length; index++) {
      groups
          .putIfAbsent(
            exerciseGroupOf(day.sessions[index].exerciseKey),
            () => [],
          )
          .add(index);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: group, value: items) in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Semantics(
              header: true,
              child: Text(
                switch (group) {
                  ExerciseGroup.pelvicFloor => l10n.groupPelvicFloor,
                  ExerciseGroup.breathing => l10n.groupBreathing,
                  ExerciseGroup.strength => l10n.groupStrength,
                },
                style: TextStyle(
                  color: palette.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Material(
            color: palette.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: palette.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final index in items)
                  _ItemRow(
                    session: day.sessions[index],
                    dayIndex: dayIndex,
                    sessionIndex: index,
                    isLast: index == items.last,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.plan, required this.notifier});

  final WeeklyPlan plan;
  final ExerciseNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: PatientColors.forest,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PopupMenuButton<int>(
              tooltip: l10n.chooseExerciseWeek,
              initialValue: plan.weekNumber,
              onSelected: (week) {
                if (week != plan.weekNumber) PatientFeedback.selection();
                notifier.loadWeek(week);
              },
              position: PopupMenuPosition.under,
              itemBuilder: (context) => [
                for (var week = 1; week <= 8; week++)
                  PopupMenuItem<int>(
                    value: week,
                    enabled: notifier.canAccessWeek(week),
                    child: Row(
                      children: [
                        Expanded(child: Text(l10n.weekNumber(week))),
                        if (!notifier.canAccessWeek(week))
                          const Padding(
                            padding: EdgeInsets.only(left: 12),
                            child: Icon(Icons.lock_outline, size: 17),
                          ),
                      ],
                    ),
                  ),
              ],
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.weekNumber(plan.weekNumber),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 27,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: Icon(Icons.expand_more, color: PatientColors.mint),
                    ),
                  ],
                ),
              ),
            ),
            Text(
              plan.progressionFocus,
              style: const TextStyle(color: PatientColors.mint, fontSize: 14),
            ),
            const SizedBox(height: 14),
            Text(
              l10n.daysDoneOfTotal(plan.completedDays, plan.daysPerWeek),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: plan.daysPerWeek == 0
                    ? 0
                    : plan.completedDays / plan.daysPerWeek,
                minHeight: 6,
                borderRadius: BorderRadius.circular(6),
                backgroundColor: PatientColors.progressTrack,
                color: PatientColors.progressFill,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.day,
    required this.selected,
    required this.onSelected,
  });

  final DayPlan day;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final foreground = selected ? palette.onAccent : palette.accent;
    return ChoiceChip(
      label: Text(l10n.dayNumber(day.dayNumber)),
      selected: selected,
      showCheckmark: false,
      avatar: day.isCompleted
          ? Icon(
              Icons.check,
              size: 18,
              color: foreground,
              semanticLabel: l10n.exerciseCompleted,
            )
          : null,
      selectedColor: palette.accent,
      backgroundColor: day.isCompleted ? palette.tint : palette.surface,
      side: BorderSide(color: selected ? palette.accent : palette.border),
      labelStyle: TextStyle(color: foreground, fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (_) => onSelected(),
    );
  }
}

class _ProgressLoadError extends StatelessWidget {
  const _ProgressLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.exerciseProgressLoadFailed,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(onPressed: onRetry, child: Text(l10n.retry)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.session,
    required this.dayIndex,
    required this.sessionIndex,
    required this.isLast,
  });

  final ExerciseSession session;
  final int dayIndex;
  final int sessionIndex;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final dose = _dose(session, l10n);
    final subtitleParts = <String>[
      if (dose.isNotEmpty) dose,
      if (session.sets > 1) l10n.setsLabel(session.sets),
    ];

    return Column(
      children: [
        ListTile(
          // ListView recycles elements, and a row without a stable key picks
          // up its neighbour's state. The bladder diary shipped exactly that
          // bug once already.
          key: ValueKey(
            'item-${session.week}-${session.day}-${session.sessionNumber}',
          ),
          minTileHeight: 74,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          leading: _ItemPicture(session: session, sessionIndex: sessionIndex),
          title: Text(
            session.exerciseName,
            style: TextStyle(color: palette.ink, fontWeight: FontWeight.w600),
          ),
          subtitle: subtitleParts.isEmpty
              ? null
              : Text(
                  subtitleParts.join(' · '),
                  style: TextStyle(color: palette.muted),
                ),
          trailing: Icon(Icons.chevron_right_rounded, color: palette.accent),
          onTap: () =>
              showExerciseDetail(context, session, dayIndex, sessionIndex),
        ),
        if (!isLast)
          Divider(height: 1, indent: 104, endIndent: 16, color: palette.border),
      ],
    );
  }

  /// "12 reps - 10s hold", "12 reps", or nothing at all for an item the
  /// document prescribes without a count, such as diaphragmatic breathing.
  String _dose(ExerciseSession session, AppLocalizations l10n) {
    final reps = session.reps;
    if (reps == null) return '';
    final hold = session.holdSeconds;
    return hold == null ? l10n.repsOnly(reps) : l10n.repsAndHold(reps, hold);
  }
}

/// A still of the exercise, ticked once it is done.
class _ItemPicture extends StatelessWidget {
  const _ItemPicture({required this.session, required this.sessionIndex});

  final ExerciseSession session;
  final int sessionIndex;

  static const double _width = 72;
  static const double _height = 54;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final notifier = context.read<ExerciseNotifier>();
    final video = notifier.videoLookup(
      session.exerciseKey,
      notifier.protocol.blockForWeek(session.week).positionAt(sessionIndex),
    );
    final blank = ColoredBox(
      color: palette.tint,
      child: Icon(Icons.play_arrow_rounded, color: palette.accent),
    );

    return SizedBox(
      width: _width,
      height: _height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (video == null)
              blank
            else
              Image.asset(
                video.thumbnail,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => blank,
              ),
            if (session.isCompleted)
              ColoredBox(
                color: PatientColors.forest.withValues(alpha: 0.62),
                child: Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 28,
                  semanticLabel: l10n.exerciseCompleted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
