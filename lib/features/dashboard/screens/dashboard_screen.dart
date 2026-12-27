import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/brand/rv_physio_logo.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/locale/digits.dart';
import '../../../core/theme/patient_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../assessment/notifiers/assessment_summary_notifier.dart';
import '../dashboard_notifier.dart';
import '../models/dashboard_model.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final AssessmentSummaryNotifier _summary;

  /// What the last load was for. The summary notifies for things the
  /// dashboard does not show, such as the I-QOL, and those need no reload.
  String? _loadedFor;

  String get _summaryKey =>
      '${_summary.assessmentsLoaded}|${_summary.protocol.id}|'
      '${_summary.iciq?.iciqScore}';

  @override
  void initState() {
    super.initState();
    _summary = context.read<AssessmentSummaryNotifier>();
    // The first load can run before the questionnaires arrive, on the severe
    // fallback, and it used to be the only one: the dashboard then measured
    // the patient against a protocol that was not theirs until they left the
    // screen and came back.
    _summary.addListener(_reloadIfChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A load that failed at sign-in — an offline launch — is not retried
      // by anything else, and until it works the dashboard measures the
      // patient against the severe fallback. A retry that lands reloads the
      // dashboard through _reloadIfChanged.
      _summary.retryLoadIfFailed();
      _load();
    });
  }

  /// The Retry button: the connection is presumably back for both.
  void _retry() {
    _summary.retryLoadIfFailed();
    _load();
  }

  @override
  void dispose() {
    _summary.removeListener(_reloadIfChanged);
    super.dispose();
  }

  void _reloadIfChanged() {
    if (_loadedFor != null && _summaryKey != _loadedFor) _load();
  }

  void _load() {
    if (!mounted) return;
    _loadedFor = _summaryKey;
    // Hand the protocol and the intake score straight in. Every assessment
    // screen calls applyAssessmentSummary before this notifier has any data,
    // so passing them here is what actually makes them land.
    context.read<DashboardNotifier>().loadDashboard(
      protocol: _summary.protocol,
      iciqScorePre: _summary.iciq?.iciqScore,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final notifier = context.watch<DashboardNotifier>();
    final data = notifier.data;
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      backgroundColor: palette.page,
      appBar: AppBar(
        toolbarHeight: 72,
        title: _DashboardTitle(section: l10n.dashboard),
        backgroundColor: palette.page,
        foregroundColor: palette.ink,
        surfaceTintColor: palette.page,
        elevation: 0,
        centerTitle: false,
      ),
      body: data == null
          ? Center(
              child: notifier.loadFailed && !notifier.isLoading
                  ? _DashboardLoadError(onRetry: _retry)
                  : CircularProgressIndicator(color: palette.teal),
            )
          : SafeArea(
              top: false,
              bottom: false,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final inset = ((constraints.maxWidth - 680) / 2)
                      .clamp(16.0, double.infinity)
                      .toDouble();
                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(inset, 12, inset, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TodayExerciseCard(data: data),
                        const SizedBox(height: 16),
                        _WeeklyProgress(data: data, l10n: l10n),
                        const SizedBox(height: 16),
                        const _DiaryLink(),
                        if (data.iciqScorePre > 0 &&
                            data.iciqScorePost > 0) ...[
                          const SizedBox(height: 16),
                          _IciqComparison(data: data, l10n: l10n),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// The logo and the app's name, over the name of this screen.
class _DashboardTitle extends StatelessWidget {
  const _DashboardTitle({required this.section});

  final String section;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return Row(
      children: [
        const RvPhysioLogo(size: 42),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppConstants.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: 22,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                section,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.muted,
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DashboardLoadError extends StatelessWidget {
  const _DashboardLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined, size: 32, color: palette.teal),
              const SizedBox(height: 16),
              Text(l10n.dashboardLoadFailed, textAlign: TextAlign.center),
              const SizedBox(height: 16),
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
      ),
    );
  }
}

class _TodayExerciseCard extends StatelessWidget {
  const _TodayExerciseCard({required this.data});

  final DashboardModel data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final week = l10n.weekProgress(data.currentWeek, data.totalWeeks);
    final weeksDone = data.weeksDone;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: PatientColors.forest,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.todayExerciseSession,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                WeekFlower(weeksDone: weeksDone, size: 76),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        week,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.weeksDoneOfTotal(
                          weeksDone.where((done) => done).length,
                          data.totalWeeks,
                        ),
                        style: const TextStyle(
                          color: PatientColors.mint,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/exercise'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                backgroundColor: PatientColors.mint,
                foregroundColor: PatientColors.forest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.play_arrow_rounded, size: 23),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      l10n.startExercise,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            if (data.itemsToday > 0) ...[
              const SizedBox(height: 14),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: data.itemsDoneToday / data.itemsToday,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(6),
                  backgroundColor: PatientColors.progressTrack,
                  color: PatientColors.progressFill,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${l10n.dayNumber(data.currentDay)} · '
                '${l10n.itemsDoneOfTotal(data.itemsDoneToday, data.itemsToday)}',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WeeklyProgressStat extends StatelessWidget {
  const _WeeklyProgressStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: palette.muted, fontSize: 13)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: palette.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _DiaryLink extends StatelessWidget {
  const _DiaryLink();

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        minTileHeight: 68,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: palette.tint,
          foregroundColor: palette.accent,
          child: Icon(Icons.edit_note_rounded),
        ),
        title: Text(
          l10n.logBladderDiary,
          style: TextStyle(color: palette.ink, fontWeight: FontWeight.w600),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: palette.accent),
        onTap: () => context.go('/bladder-diary'),
      ),
    );
  }
}

class _WeeklyProgress extends StatelessWidget {
  const _WeeklyProgress({required this.data, required this.l10n});

  final DashboardModel data;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final hasActivity = data.hasExerciseActivity;
    final days = l10n.daysOfTotal(
      data.exercisesCompletedThisWeek,
      data.exercisesTargetThisWeek,
    );
    final adherence = localDigits(
      context,
      '${data.adherencePercentage.toStringAsFixed(0)}%',
    );
    final axisStyle = TextStyle(color: palette.muted, fontSize: 11);
    final textScaler = MediaQuery.textScalerOf(context);
    final axisWidth = TextPainter(
      text: TextSpan(text: localDigits(context, '100%'), style: axisStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
    )..layout();
    final percentLabelSpace = axisWidth.width + 8;
    axisWidth.dispose();

    return _DashboardPanel(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.weeklyAdherence,
              style: TextStyle(
                color: palette.ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!hasActivity)
            Row(
              children: [
                const RvPhysioLogo(size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    l10n.dashboardNoData,
                    style: TextStyle(color: palette.muted),
                  ),
                ),
              ],
            )
          else ...[
            Wrap(
              spacing: 20,
              runSpacing: 12,
              children: [
                _WeeklyProgressStat(label: l10n.thisWeek, value: days),
                _WeeklyProgressStat(label: l10n.adherence, value: adherence),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 184,
              child: BarChart(
                BarChartData(
                  minY: 0,
                  maxY: 100,
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (value) =>
                        FlLine(color: palette.border, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(show: false),
                  // fl_chart's own tooltip, with its digits in the locale's.
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => PatientColors.forest,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final item = defaultBarTooltipItem(
                          group,
                          groupIndex,
                          rod,
                          rodIndex,
                        );
                        if (item == null) return null;
                        return BarTooltipItem(
                          localDigits(context, item.text),
                          item.textStyle,
                          textAlign: item.textAlign,
                          textDirection: item.textDirection,
                          children: item.children,
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: percentLabelSpace,
                        interval: 25,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            localDigits(context, '${value.toInt()}%'),
                            style: axisStyle,
                            softWrap: false,
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: textScaler.scale(14) + 9,
                        getTitlesWidget: (value, meta) {
                          final week = value.toInt() + 1;
                          if (week < 1 || week > data.weeklyAdherence.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              l10n.week(week),
                              style: axisStyle,
                              softWrap: false,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (
                      var index = 0;
                      index < data.weeklyAdherence.length;
                      index++
                    )
                      BarChartGroupData(
                        x: index,
                        barRods: [
                          BarChartRodData(
                            toY: data.weeklyAdherence[index],
                            width: 13,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                            color: index + 1 == data.currentWeek
                                ? palette.teal
                                : const Color(0xFF8FBEA6),
                            backDrawRodData: BackgroundBarChartRodData(
                              show: true,
                              toY: 100,
                              color: palette.page,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _IciqComparison extends StatelessWidget {
  const _IciqComparison({required this.data, required this.l10n});

  final DashboardModel data;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return _DashboardPanel(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.iciqComparison(data.iciqScorePre, data.iciqScorePost),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: palette.ink),
            ),
          ),
          Icon(
            // Lower ICIQ is better, so a fall is an improvement. This arrow
            // used to point down unconditionally.
            data.iciqScorePost < data.iciqScorePre
                ? Icons.arrow_downward
                : Icons.arrow_upward,
            color: data.iciqScorePost < data.iciqScorePre
                ? palette.teal
                : palette.warning,
          ),
        ],
      ),
    );
  }
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({required this.padding, required this.child});

  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(18),
      ),
      child: child,
    );
  }
}
