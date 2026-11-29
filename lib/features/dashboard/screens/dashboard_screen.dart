import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/locale/digits.dart';
import '../../../core/theme/glass_theme.dart';
import '../../../core/widgets/app_bottom_navigation.dart';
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
    final notifier = context.watch<DashboardNotifier>();
    final data = notifier.data;
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.dashboard),
        backgroundColor: const Color(0xFF00897B),
        foregroundColor: Colors.white,
      ),
      bottomNavigationBar: const AppBottomNavigation(),
      // Only a load that actually failed is reported as one. isLoading starts
      // false, so keying the message on missing data alone flashed it for a
      // frame on every first visit.
      body: data == null && notifier.loadFailed && !notifier.isLoading
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.dashboardLoadFailed, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _retry, child: Text(l10n.retry)),
                  ],
                ),
              ),
            )
          : data == null
          ? const Center(child: CircularProgressIndicator())
          : GlassBackground(
              child: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _GreetingCard(data: data, l10n: l10n),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            label: l10n.thisWeek,
                            // Both numbers count days, not exercises.
                            value: l10n.daysOfTotal(
                              data.exercisesCompletedThisWeek,
                              data.exercisesTargetThisWeek,
                            ),
                            icon: Icons.fitness_center,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _StatCard(
                            label: l10n.adherence,
                            value: localDigits(
                              context,
                              '${data.adherencePercentage.toStringAsFixed(0)}%',
                            ),
                            icon: Icons.trending_up,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _WeeklyAdherenceChart(data: data, l10n: l10n),
                    // Both scores, or there is nothing to compare. The post
                    // score is only set by a reassessment, which does not exist
                    // yet, so this card used to read "pre -> 0" with a
                    // downward arrow implying improvement.
                    if (data.iciqScorePre > 0 && data.iciqScorePost > 0) ...[
                      const SizedBox(height: 16),
                      _IciqComparison(data: data, l10n: l10n),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.4),
                              ),
                            ),
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () => context.go('/bladder-diary'),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.edit_note, size: 20),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      l10n.logBladderDiary,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF00897B,
                                  ).withValues(alpha: 0.5),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF00897B),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () => context.go('/exercise'),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.play_arrow, size: 20),
                                  const SizedBox(width: 8),
                                  Text(l10n.startExercise),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _GreetingCard extends StatelessWidget {
  const _GreetingCard({required this.data, required this.l10n});

  final DashboardModel data;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      opacity: 0.12,
      borderRadius: 20,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.weekXofY(data.currentWeek, data.totalWeeks),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Icon(Icons.spa, color: Colors.white70, size: 28),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      opacity: 0.12,
      borderRadius: 20,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyAdherenceChart extends StatelessWidget {
  const _WeeklyAdherenceChart({required this.data, required this.l10n});

  final DashboardModel data;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      opacity: 0.12,
      borderRadius: 20,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.weeklyAdherence,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: 100,
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: 25,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: Colors.white.withValues(alpha: 0.1),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                // fl_chart's own tooltip, with its digits in the locale's.
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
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
                      reservedSize: 40,
                      interval: 25,
                      getTitlesWidget: (value, meta) {
                        return Text(
                          localDigits(context, '${value.toInt()}%'),
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final week = value.toInt() + 1;
                        if (week < 1 || week > data.weeklyAdherence.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            l10n.week(week),
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11,
                            ),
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
                          width: 18,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                          color: data.weeklyAdherence[index] > 0
                              ? const Color(0xFF4DB6AC)
                              : Colors.white.withValues(alpha: 0.15),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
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
    return GlassCard(
      opacity: 0.12,
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.iciqComparison(data.iciqScorePre, data.iciqScorePost),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: Colors.white),
            ),
          ),
          Icon(
            // Lower ICIQ is better, so a fall is an improvement. This arrow
            // used to point down unconditionally.
            data.iciqScorePost < data.iciqScorePre
                ? Icons.arrow_downward
                : Icons.arrow_upward,
            color: data.iciqScorePost < data.iciqScorePre
                ? const Color(0xFF80CBC4)
                : Colors.orangeAccent,
          ),
        ],
      ),
    );
  }
}
