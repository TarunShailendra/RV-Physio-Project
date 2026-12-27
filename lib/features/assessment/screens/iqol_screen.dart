import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/locale/digits.dart';
import '../../../core/theme/glass_theme.dart';
import '../../../core/theme/patient_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../dashboard/dashboard_notifier.dart';
import '../../exercise/exercise_notifier.dart';
import '../notifiers/assessment_summary_notifier.dart';
import '../save_feedback.dart';
import '../models/iqol_model.dart';
import '../notifiers/iqol_notifier.dart';
import '../widgets/assessment_choice_question.dart';
import '../widgets/assessment_result_card.dart';

class IqolScreen extends StatefulWidget {
  const IqolScreen({super.key});

  @override
  State<IqolScreen> createState() => _IqolScreenState();
}

class _IqolScreenState extends State<IqolScreen> {
  final PageController _controller = PageController();
  int _page = 0;
  bool _triedToAdvance = false;

  /// Guards the submit. Assessments are inserted rather than upserted, by
  /// design — the protocol keeps a history and the restore takes the newest —
  /// so a double tap would otherwise store the same answers twice.
  bool _isSubmitting = false;

  /// Page index of the background questions, after the 22 Likert items.
  static const int _backgroundPage = IQOLModel.itemCount;

  /// Page index of the result summary.
  static const int _resultPage = IQOLModel.itemCount + 1;

  bool _isCurrentPageAnswered(IqolNotifier notifier) {
    final model = notifier.model;
    if (_page < IQOLModel.itemCount) {
      return model.items[_page] != IQOLModel.unanswered;
    }
    if (_page == _backgroundPage) {
      return model.hasBackground;
    }
    return true;
  }

  void _handleNext(IqolNotifier notifier) {
    setState(() => _triedToAdvance = true);
    if (!_isCurrentPageAnswered(notifier)) return;

    setState(() => _triedToAdvance = false);
    _controller.nextPage(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  Future<void> _handleSubmit() async {
    final notifier = context.read<IqolNotifier>();

    // Gate on the entire questionnaire, not just the page in view. The page
    // check alone returns true on the result page, so it never established
    // that the 22 items had been answered at all.
    if (!notifier.model.isComplete) {
      _goToFirstGap(notifier.model);
      return;
    }
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    final summary = context.read<AssessmentSummaryNotifier>();
    final dashboardNotifier = context.read<DashboardNotifier>();
    final exerciseNotifier = context.read<ExerciseNotifier>();
    final saved = await summary.saveIqol(await notifier.submit());
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (!reportAssessmentSave(context, saved)) return;
    dashboardNotifier.applyAssessmentSummary(summary);
    exerciseNotifier.applyProtocol(summary.protocol);
    context.go('/dashboard');
  }

  /// Moves to the first unanswered question and says what is missing, so an
  /// incomplete submit explains itself instead of doing nothing.
  void _goToFirstGap(IQOLModel model) {
    final target = model.firstUnansweredItemIndex ?? _backgroundPage;
    setState(() => _triedToAdvance = true);
    _controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.completeAllQuestions)));
  }

  void _goBack() {
    setState(() => _triedToAdvance = false);
    _controller.previousPage(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final notifier = context.watch<IqolNotifier>();
    final options = [
      l10n.iqolExtremely,
      l10n.iqolQuiteABit,
      l10n.iqolModerately,
      l10n.iqolALittle,
      l10n.iqolNotAtAll,
    ];
    final questions = _questions(l10n);

    return Scaffold(
      backgroundColor: palette.page,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          // Usually entered by a redirect or a context.go(), both of
          // which replace the stack, so there is often nothing to pop.
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/assessment'),
        ),
        title: Text(l10n.iqolTitle),
        backgroundColor: palette.page,
        foregroundColor: palette.ink,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (_page + 1) / (_resultPage + 1),
                  minHeight: 6,
                  color: palette.teal,
                  backgroundColor: palette.border,
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                // Swiping used to move between pages without any validation,
                // so all 22 questions could be skipped and submitted as
                // zeros. Paging is driven by the Back and Next buttons,
                // which check the current page, matching how the ICIQ and
                // IPAQ screens already behave.
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (value) => setState(() {
                  _page = value;
                  _triedToAdvance = false;
                }),
                itemCount: _resultPage + 1,
                itemBuilder: (context, index) {
                  if (index < IQOLModel.itemCount) {
                    return _QuestionPage(
                      title: questions[index],
                      value: notifier.model.items[index],
                      showError: _triedToAdvance,
                      options: options,
                      onChanged: (v) => notifier.updateItem(index, v),
                    );
                  }
                  if (index == _backgroundPage) {
                    return _AboutPage(
                      notifier: notifier,
                      showError: _triedToAdvance,
                      l10n: l10n,
                    );
                  }
                  return _IqolResultPage(notifier: notifier);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  if (_page > 0)
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.accent,
                          side: BorderSide(color: palette.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        onPressed: _goBack,
                        child: Text(l10n.assessmentBack),
                      ),
                    ),
                  if (_page > 0) const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: palette.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : _page == _resultPage
                          ? _handleSubmit
                          : () => _handleNext(notifier),
                      child: Text(
                        _page == _resultPage
                            ? l10n.submit
                            : l10n.assessmentNext,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<String> _questions(AppLocalizations l10n) => [
    l10n.iqolQ1,
    l10n.iqolQ2,
    l10n.iqolQ3,
    l10n.iqolQ4,
    l10n.iqolQ5,
    l10n.iqolQ6,
    l10n.iqolQ7,
    l10n.iqolQ8,
    l10n.iqolQ9,
    l10n.iqolQ10,
    l10n.iqolQ11,
    l10n.iqolQ12,
    l10n.iqolQ13,
    l10n.iqolQ14,
    l10n.iqolQ15,
    l10n.iqolQ16,
    l10n.iqolQ17,
    l10n.iqolQ18,
    l10n.iqolQ19,
    l10n.iqolQ20,
    l10n.iqolQ21,
    l10n.iqolQ22,
  ];
}

class _QuestionPage extends StatelessWidget {
  const _QuestionPage({
    required this.title,
    required this.value,
    required this.showError,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final int value;
  final bool showError;
  final List<String> options;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        AssessmentChoiceQuestion(
          title: title,
          choices: {
            for (final (index, label) in options.indexed) index + 1: label,
          },
          value: value == 0 ? null : value,
          showError: showError,
          onChanged: onChanged,
          scoreLabel: value == 0 ? null : l10n.iqolItemScore(value),
        ),
      ],
    );
  }
}

class _RequiredQuestionLabel extends StatelessWidget {
  const _RequiredQuestionLabel({required this.label, this.style});

  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return Text.rich(
      TextSpan(
        text: label,
        children: [
          TextSpan(
            text: ' *',
            style: TextStyle(color: palette.error),
          ),
        ],
      ),
      style: style,
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage({
    required this.notifier,
    required this.showError,
    required this.l10n,
  });

  final IqolNotifier notifier;
  final bool showError;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final model = notifier.model;
    final hasDuration = model.hasDuration;

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        _RequiredQuestionLabel(
          label: l10n.iqolAboutTitle,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(color: palette.ink),
        ),
        const SizedBox(height: 8),
        GlassLabeledSlider(
          title: l10n.iqol_about_q1,
          value: model.durationYears,
          min: 0,
          max: 80,
          showError: showError,
          // Answered together: either slider answers "how long", and 0 is a
          // real value on both once the patient has set it.
          isAnswered: hasDuration,
          currentLabel: hasDuration ? '${model.durationYears}' : '',
          minLabel: '0',
          maxLabel: '80',
          onChanged: (v) => notifier.updateBackground(durationYears: v),
        ),
        const SizedBox(height: 20),
        GlassLabeledSlider(
          title: l10n.iqol_about_q2,
          value: model.durationMonths,
          min: 0,
          max: 11,
          showError: showError,
          isAnswered: hasDuration,
          currentLabel: model.isLessThanAMonth
              ? l10n.iqolLessThanAMonth
              : hasDuration
              ? '${model.durationMonths}'
              : '',
          minLabel: '0',
          maxLabel: '11',
          onChanged: (v) => notifier.updateBackground(durationMonths: v),
        ),
        const SizedBox(height: 20),
        GlassLabeledSlider(
          title: l10n.iqol_about_q3,
          value: model.severity,
          min: IQOLModel.backgroundMin,
          max: IQOLModel.backgroundMax,
          // Required, and unanswered until the patient sets it. It used to
          // start at 1 and count as answered, so an untouched slider was
          // submitted as the patient's own rating.
          showError: showError,
          isAnswered: model.hasSeverity,
          currentLabel: model.hasSeverity ? '${model.severity}' : '',
          minLabel: l10n.notAtAll,
          maxLabel: l10n.severityVerySevere,
          onChanged: (v) => notifier.updateBackground(severity: v),
        ),
        const SizedBox(height: 16),
        PatientFormCard(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            children: [
              SwitchListTile(
                title: Text(
                  l10n.iqol_about_q4,
                  style: TextStyle(color: palette.ink),
                ),
                activeThumbColor: palette.teal,
                onChanged: (value) =>
                    notifier.updateBackground(stressLeak: value),
                value: notifier.model.stressLeak,
                activeTrackColor: const Color(
                  0xFF00897B,
                ).withValues(alpha: 0.5),
              ),
              SwitchListTile(
                title: Text(
                  l10n.iqol_about_q5,
                  style: TextStyle(color: palette.ink),
                ),
                activeThumbColor: palette.teal,
                onChanged: (value) =>
                    notifier.updateBackground(urgeLeak: value),
                value: notifier.model.urgeLeak,
                activeTrackColor: const Color(
                  0xFF00897B,
                ).withValues(alpha: 0.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GlassLabeledSlider(
          title: l10n.iqol_about_q6,
          value: model.freqCode,
          min: IQOLModel.backgroundMin,
          max: IQOLModel.backgroundMax,
          showError: showError,
          isAnswered: model.hasFreqCode,
          currentLabel: model.hasFreqCode ? '${model.freqCode}' : '',
          minLabel: l10n.never,
          maxLabel: l10n.allTheTime,
          onChanged: (v) => notifier.updateBackground(freqCode: v),
        ),
        if (showError && !model.hasBackground)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              l10n.completeAllQuestions,
              style: TextStyle(color: palette.error, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

class _IqolResultPage extends StatelessWidget {
  const _IqolResultPage({required this.notifier});

  final IqolNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final score = notifier.score.clamp(0.0, 100.0);
    return AssessmentResultCard(
      icon: Icons.favorite_outline,
      label: l10n.iqolScoreOutOf100,
      value: localDigits(context, score.toStringAsFixed(1)),
      progress: score / 100,
    );
  }
}
