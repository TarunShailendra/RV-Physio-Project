import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/locale/digits.dart';
import '../../../core/theme/glass_theme.dart';
import '../../../core/theme/patient_colors.dart';
import '../../../core/widgets/patient_feedback.dart';
import '../../../l10n/app_localizations.dart';
import '../../dashboard/dashboard_notifier.dart';
import '../../exercise/exercise_notifier.dart';
import '../notifiers/assessment_summary_notifier.dart';
import '../save_feedback.dart';
import '../notifiers/iciq_notifier.dart';
import '../widgets/assessment_choice_question.dart';
import '../widgets/assessment_result_card.dart';

class IciqScreen extends StatefulWidget {
  const IciqScreen({super.key});

  @override
  State<IciqScreen> createState() => _IciqScreenState();
}

class _IciqScreenState extends State<IciqScreen> {
  int _step = 0;
  bool _triedToAdvance = false;

  /// Guards the submit. Assessments are inserted rather than upserted, by
  /// design — the protocol keeps a history and the restore takes the newest —
  /// so a double tap would otherwise store the same answers twice.
  bool _isSubmitting = false;

  bool _isCurrentStepAnswered(IciqNotifier notifier) {
    // Delegated to the model so the "answered" rule lives with the sentinel it
    // depends on, rather than being restated here against a literal -1.
    final model = notifier.model;
    switch (_step) {
      case 0:
        return model.hasLeakFrequency;
      case 1:
        return model.hasLeakAmount;
      case 2:
        return model.hasLifeInterference;
      case 3:
        return model.hasWhenLeaks;
      default:
        return true;
    }
  }

  void _handleNext(IciqNotifier notifier) {
    setState(() => _triedToAdvance = true);
    if (_isCurrentStepAnswered(notifier)) {
      setState(() {
        _triedToAdvance = false;
        _step++;
      });
    }
  }

  Future<void> _handleIciqComplete(
    BuildContext context,
    IciqNotifier notifier,
  ) async {
    setState(() => _triedToAdvance = true);
    if (!_isCurrentStepAnswered(notifier)) return;
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    final summary = context.read<AssessmentSummaryNotifier>();
    final saved = await summary.saveIciq(await notifier.submit());
    if (!context.mounted) return;
    setState(() => _isSubmitting = false);
    if (!reportAssessmentSave(context, saved)) return;

    context.read<DashboardNotifier>().applyAssessmentSummary(summary);
    context.read<ExerciseNotifier>().applyProtocol(summary.protocol);

    final severity = notifier.severityBand;

    if (severity == 'severe') {
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(AppLocalizations.of(ctx)!.iciqHighSeverityTitle),
          content: Text(AppLocalizations.of(ctx)!.iciqHighSeverityMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(AppLocalizations.of(ctx)!.ok),
            ),
          ],
        ),
      );
      if (!context.mounted) return;
      context.go('/ipaq');
    } else {
      // Presented as a Yes/No, but both answers ran the same navigation and
      // the result was never read. The sequence requires the IPAQ next either
      // way, so the choice could not be honoured; it is stated rather than
      // asked. Making it a real choice means letting the gating accept a
      // decline, which is a product decision.
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(AppLocalizations.of(ctx)!.iciqOfferExercisesTitle),
          content: Text(AppLocalizations.of(ctx)!.iciqOfferExercisesMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(AppLocalizations.of(ctx)!.ok),
            ),
          ],
        ),
      );
      if (!context.mounted) return;
      context.go('/ipaq');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final notifier = context.watch<IciqNotifier>();
    final steps = [
      for (final question in [
        _FrequencyStep(notifier: notifier, showError: _triedToAdvance),
        _AmountStep(notifier: notifier, showError: _triedToAdvance),
        _InterferenceStep(notifier: notifier, showError: _triedToAdvance),
      ])
        SingleChildScrollView(
          key: ValueKey(question.runtimeType),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: question,
        ),
      _WhenLeaksStep(notifier: notifier, showError: _triedToAdvance),
      _ResultStep(notifier: notifier),
    ];
    final questionCount = steps.length - 1;
    final showingResult = _step == questionCount;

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
        title: Text(l10n.iciqTitle),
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
                  value: showingResult ? 1 : (_step + 1) / questionCount,
                  minHeight: 6,
                  color: palette.teal,
                  backgroundColor: palette.border,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  showingResult
                      ? l10n.assessmentResult
                      : l10n.assessmentStep(_step + 1, questionCount),
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: palette.ink),
                ),
              ),
            ),
            Expanded(child: steps[_step]),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  if (_step > 0)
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
                        onPressed: () => setState(() {
                          _triedToAdvance = false;
                          _step--;
                        }),
                        child: Text(l10n.assessmentBack),
                      ),
                    ),
                  if (_step > 0) const SizedBox(width: 12),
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
                          : _step == steps.length - 1
                          ? () => _handleIciqComplete(context, notifier)
                          : () => _handleNext(notifier),
                      child: Text(
                        _step == steps.length - 1
                            ? l10n.continueText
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
}

class _FrequencyStep extends StatelessWidget {
  const _FrequencyStep({required this.notifier, required this.showError});

  final IciqNotifier notifier;
  final bool showError;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AssessmentChoiceQuestion(
      title: l10n.iciq_q3,
      choices: {
        0: l10n.never,
        1: l10n.onceAWeekOrLess,
        2: l10n.twoOrThreeTimesAWeek,
        3: l10n.onceADay,
        4: l10n.severalTimesADay,
        5: l10n.allTheTime,
      },
      value: notifier.model.hasLeakFrequency
          ? notifier.model.leakFrequency
          : null,
      showError: showError,
      onChanged: notifier.setLeakFrequency,
    );
  }
}

class _AmountStep extends StatelessWidget {
  const _AmountStep({required this.notifier, required this.showError});

  final IciqNotifier notifier;
  final bool showError;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AssessmentChoiceQuestion(
      title: l10n.iciq_q4,
      // These scores keep the ICIQ-SF total on its published 0–21 scale.
      choices: {
        0: l10n.none,
        2: l10n.smallAmount,
        4: l10n.moderateAmount,
        6: l10n.largeAmount,
      },
      value: notifier.model.hasLeakAmount ? notifier.model.leakAmount : null,
      showError: showError,
      onChanged: notifier.setLeakAmount,
    );
  }
}

class _InterferenceStep extends StatelessWidget {
  const _InterferenceStep({required this.notifier, required this.showError});

  final IciqNotifier notifier;
  final bool showError;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return GlassLabeledSlider(
      title: l10n.iciq_q5,
      value: notifier.model.lifeInterference,
      min: 0,
      max: 10,
      showError: showError,
      isRequired: true,
      errorMessage: l10n.completeAllQuestions,
      isAnswered: notifier.model.hasLifeInterference,
      currentLabel: notifier.model.hasLifeInterference
          ? '${notifier.model.lifeInterference}'
          : '',
      minLabel: l10n.notAtAll,
      maxLabel: l10n.aGreatDeal,
      onChanged: (value) => notifier.setLifeInterference(value),
    );
  }
}

class _WhenLeaksStep extends StatelessWidget {
  const _WhenLeaksStep({required this.notifier, required this.showError});

  final IciqNotifier notifier;
  final bool showError;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    // Stable keys, not labels. This stored whichever translation the patient
    // happened to be reading, so two patients in different languages produced
    // values that could not be compared — and the language picker makes that
    // far more likely than a device-wide setting did.
    const keys = [
      'never',
      'beforeToilet',
      'coughSneeze',
      'asleep',
      'activity',
      'afterUrination',
      'noReason',
      'allTime',
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _RequiredQuestionLabel(
          label: l10n.iciq_q6,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(color: palette.ink),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.selectAllThatApply,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 14),
        for (final key in keys) ...[
          _LeakChoice(
            label: _whenLeakLabel(key, l10n),
            selected: notifier.model.whenLeaks.contains(key),
            onChanged: (_) {
              PatientFeedback.selection();
              notifier.toggleWhenLeak(key);
            },
          ),
          const SizedBox(height: 8),
        ],
        if (showError && notifier.model.whenLeaks.isEmpty)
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

class _LeakChoice extends StatelessWidget {
  const _LeakChoice({
    required this.label,
    required this.selected,
    required this.onChanged,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    return Material(
      color: selected ? palette.tint : palette.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? palette.teal : palette.border),
      ),
      child: CheckboxListTile(
        value: selected,
        activeColor: palette.accent,
        checkColor: palette.onAccent,
        controlAffinity: ListTileControlAffinity.leading,
        checkboxShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        title: Text(
          label,
          style: TextStyle(
            color: palette.ink,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        onChanged: onChanged,
      ),
    );
  }
}

/// Display text for a stored when-leaks key.
String _whenLeakLabel(String key, AppLocalizations l10n) => switch (key) {
  'never' => l10n.iciqWhenLeaksNever,
  'beforeToilet' => l10n.iciqWhenLeaksBeforeToilet,
  'coughSneeze' => l10n.iciqWhenLeaksCoughSneeze,
  'asleep' => l10n.iciqWhenLeaksAsleep,
  'activity' => l10n.iciqWhenLeaksActivity,
  'afterUrination' => l10n.iciqWhenLeaksAfterUrination,
  'noReason' => l10n.iciqWhenLeaksNoReason,
  _ => l10n.iciqWhenLeaksAllTime,
};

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

class _ResultStep extends StatelessWidget {
  const _ResultStep({required this.notifier});

  final IciqNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final severity = switch (notifier.severityBand) {
      'mild' => l10n.severityMild,
      'moderate' => l10n.severityModerate,
      _ => l10n.severitySevere,
    };

    return AssessmentResultCard(
      icon: Icons.assignment_outlined,
      label: l10n.iciqScore,
      value: localDigits(context, notifier.score),
      detail: '${l10n.iciqSeverity}: $severity',
    );
  }
}
