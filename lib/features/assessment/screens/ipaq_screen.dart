import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/locale/digits.dart';
import '../../../core/theme/glass_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../dashboard/dashboard_notifier.dart';
import '../../exercise/exercise_notifier.dart';
import '../models/ipaq_model.dart';
import '../notifiers/assessment_summary_notifier.dart';
import '../save_feedback.dart';
import '../notifiers/ipaq_notifier.dart';

class IpaqScreen extends StatefulWidget {
  const IpaqScreen({super.key});

  @override
  State<IpaqScreen> createState() => _IpaqScreenState();
}

class _IpaqScreenState extends State<IpaqScreen> {
  int _step = 0;
  bool _triedToAdvance = false;

  /// Guards the submit. Assessments are inserted rather than upserted, by
  /// design — the protocol keeps a history and the restore takes the newest —
  /// so a double tap would otherwise store the same answers twice.
  bool _isSubmitting = false;

  /// The hours and minutes typed for each activity.
  ///
  /// Held here, one pair per activity, rather than inside the fields. The
  /// three activity steps used to be the same unkeyed widget in the same
  /// place, and each field read its value once, so after Next or Back the
  /// fields showed the previous activity's numbers while the model held this
  /// one's. Owning the text here also keeps input that is not valid yet —
  /// "1.5", say — on screen with its error, rather than losing it.
  late final Map<IpaqQuestion, _TimeControllers> _time;

  @override
  void initState() {
    super.initState();
    final model = context.read<IpaqNotifier>().model;
    _time = {
      IpaqQuestion.walking: _TimeControllers(model.walkHours, model.walkMins),
      IpaqQuestion.moderate: _TimeControllers(
        model.moderateHours,
        model.moderateMins,
      ),
      IpaqQuestion.vigorous: _TimeControllers(
        model.vigorousHours,
        model.vigorousMins,
      ),
    };
  }

  @override
  void dispose() {
    for (final controllers in _time.values) {
      controllers.dispose();
    }
    super.dispose();
  }

  /// Whether the hours and minutes typed for [question] can be stored, and
  /// add up to some time. Not checked when no days were chosen: the fields
  /// are hidden then.
  bool _timesValid(IpaqQuestion question, int days) {
    if (days == 0) return true;
    return _typedTimesReadable(question) && !_timeMissing(question, days);
  }

  bool _typedTimesReadable(IpaqQuestion question) {
    final time = _time[question]!;
    return IPAQModel.parseHours(time.hours.text).isValid &&
        IPAQModel.parseMinutes(time.mins.text).isValid;
  }

  /// Days were chosen but both fields are empty or 0. Most saved answers
  /// looked like this, which scores the activity as nothing and puts the
  /// patient in the low-activity programme.
  bool _timeMissing(IpaqQuestion question, int days) {
    if (days == 0 || !_typedTimesReadable(question)) return false;
    final time = _time[question]!;
    return IPAQModel.parseHours(time.hours.text).value! == 0 &&
        IPAQModel.parseMinutes(time.mins.text).value! == 0;
  }

  bool _isCurrentStepAnswered(IpaqNotifier notifier) {
    // Answered, not non-zero. Zero days of activity is a valid response.
    final model = notifier.model;
    switch (_step) {
      case 0:
        return notifier.isAnswered(IpaqQuestion.sitting);
      case 1:
        return notifier.isAnswered(IpaqQuestion.walking) &&
            _timesValid(IpaqQuestion.walking, model.walkDays);
      case 2:
        return notifier.isAnswered(IpaqQuestion.moderate) &&
            _timesValid(IpaqQuestion.moderate, model.moderateDays);
      case 3:
        return notifier.isAnswered(IpaqQuestion.vigorous) &&
            _timesValid(IpaqQuestion.vigorous, model.vigorousDays);
      default:
        return true;
    }
  }

  /// Stores a typed hours or minutes value once it is a whole number in
  /// range. Anything else stays in the field with its error and is not
  /// stored: `int.tryParse("1.5") ?? 0` used to save it as 0.
  void _onTimeChanged(
    IpaqQuestion question,
    String raw, {
    required bool isHours,
  }) {
    final parsed = isHours
        ? IPAQModel.parseHours(raw)
        : IPAQModel.parseMinutes(raw);
    // Rebuild for the error message even when nothing is stored.
    setState(() {});
    final value = parsed.value;
    if (value == null) return;

    final notifier = context.read<IpaqNotifier>();
    final update = switch (question) {
      IpaqQuestion.walking => notifier.updateWalking,
      IpaqQuestion.moderate => notifier.updateModerate,
      IpaqQuestion.vigorous => notifier.updateVigorous,
      IpaqQuestion.sitting => throw ArgumentError.value(question),
    };
    if (isHours) {
      update(hours: value);
    } else {
      update(mins: value);
    }
  }

  Widget _activityStep(
    IpaqQuestion question, {
    required String label,
    required int days,
    required bool answered,
    required void Function({int? days, int? hours, int? mins}) onChanged,
  }) {
    final time = _time[question]!;
    return _ActivityStep(
      // One widget per activity. Unkeyed, the three steps were taken for one
      // widget whose inputs changed, and its state carried across.
      key: ValueKey(question),
      question: question,
      label: label,
      days: days,
      hours: time.hours,
      mins: time.mins,
      showError: _triedToAdvance,
      timeMissing: _triedToAdvance && _timeMissing(question, days),
      answered: answered,
      onDaysChanged: (value) => onChanged(days: value),
      onHoursChanged: (raw) => _onTimeChanged(question, raw, isHours: true),
      onMinsChanged: (raw) => _onTimeChanged(question, raw, isHours: false),
    );
  }

  void _handleNext(IpaqNotifier notifier) {
    setState(() => _triedToAdvance = true);
    if (_isCurrentStepAnswered(notifier)) {
      setState(() {
        _triedToAdvance = false;
        _step++;
      });
    }
  }

  void _handleSubmit() async {
    final notifier = context.read<IpaqNotifier>();
    if (!_isCurrentStepAnswered(notifier)) return;
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    final summary = context.read<AssessmentSummaryNotifier>();
    final saved = await summary.saveIpaq(notifier.model);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (!reportAssessmentSave(context, saved)) return;
    context.read<DashboardNotifier>().applyAssessmentSummary(summary);
    context.read<ExerciseNotifier>().applyProtocol(summary.protocol);
    context.go('/dashboard');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final notifier = context.watch<IpaqNotifier>();
    final steps = [
      _SittingStep(notifier: notifier, showError: _triedToAdvance),
      _activityStep(
        IpaqQuestion.walking,
        label: '${l10n.ipaq_q2}\n${l10n.ipaqWalkingExamples}',
        days: notifier.model.walkDays,
        answered: notifier.isAnswered(IpaqQuestion.walking),
        onChanged: notifier.updateWalking,
      ),
      _activityStep(
        IpaqQuestion.moderate,
        label: '${l10n.ipaq_q3}\n${l10n.ipaqModerateExamples}',
        days: notifier.model.moderateDays,
        answered: notifier.isAnswered(IpaqQuestion.moderate),
        onChanged: notifier.updateModerate,
      ),
      _activityStep(
        IpaqQuestion.vigorous,
        label: '${l10n.ipaq_q4}\n${l10n.ipaqVigorousExamples}',
        days: notifier.model.vigorousDays,
        answered: notifier.isAnswered(IpaqQuestion.vigorous),
        onChanged: notifier.updateVigorous,
      ),
      _IpaqResultStep(notifier: notifier),
    ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          // Usually entered by a redirect or a context.go(), both of
          // which replace the stack, so there is often nothing to pop.
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/assessment'),
        ),
        title: Text(l10n.ipaqTitle),
        backgroundColor: const Color(0xFF00897B),
        foregroundColor: Colors.white,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (_step + 1) / steps.length,
                    minHeight: 6,
                    color: const Color(0xFF4DB6AC),
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
              ),
              Expanded(child: IntrinsicHeight(child: steps[_step])),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    if (_step > 0)
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.5),
                            ),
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
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                          onPressed: _isSubmitting
                              ? null
                              : _step == steps.length - 1
                              ? _handleSubmit
                              : () => _handleNext(notifier),
                          child: Text(
                            _step == steps.length - 1
                                ? l10n.submit
                                : l10n.assessmentNext,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SittingStep extends StatelessWidget {
  const _SittingStep({required this.notifier, required this.showError});

  final IpaqNotifier notifier;
  final bool showError;

  bool get _answered => notifier.isAnswered(IpaqQuestion.sitting);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        _RequiredQuestionLabel(
          label: l10n.ipaq_q1,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(color: Colors.white),
        ),
        const SizedBox(height: 16),
        GlassLabeledSlider(
          title: l10n.hours,
          value: notifier.model.sittingHours,
          min: 0,
          max: 24,
          showError: showError && !_answered,
          isAnswered: _answered,
          currentLabel: notifier.model.sittingHours == 0
              ? ''
              : '${notifier.model.sittingHours} ${l10n.hours}',
          minLabel: '0 ${l10n.hours}',
          maxLabel: '24 ${l10n.hours}',
          onChanged: (value) => notifier.updateSitting(hours: value),
        ),
        const SizedBox(height: 20),
        GlassLabeledSlider(
          title: l10n.minutes,
          value: notifier.model.sittingMins,
          min: 0,
          max: 59,
          showError: showError && !_answered,
          isAnswered: _answered,
          currentLabel: notifier.model.sittingMins == 0
              ? ''
              : '${notifier.model.sittingMins} ${l10n.minutes}',
          minLabel: '0 ${l10n.minutes}',
          maxLabel: '59 ${l10n.minutes}',
          onChanged: (value) => notifier.updateSitting(mins: value),
        ),
        if (showError && !_answered)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              l10n.completeAllQuestions,
              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

/// The hours and minutes fields' text for one activity.
class _TimeControllers {
  _TimeControllers(int hours, int mins)
    : hours = TextEditingController(text: hours == 0 ? '' : '$hours'),
      mins = TextEditingController(text: mins == 0 ? '' : '$mins');

  final TextEditingController hours;
  final TextEditingController mins;

  void dispose() {
    hours.dispose();
    mins.dispose();
  }
}

/// The localized message for a time field, or null when it is valid.
String? _timeErrorText(
  IpaqTimeInput input,
  AppLocalizations l10n, {
  required bool isHours,
}) {
  return switch (input.error) {
    null => null,
    IpaqTimeInputError.notWholeNumber => l10n.ipaqWholeNumber,
    IpaqTimeInputError.outOfRange =>
      isHours ? l10n.ipaqHoursRange : l10n.ipaqMinutesRange,
  };
}

class _ActivityStep extends StatelessWidget {
  const _ActivityStep({
    super.key,
    required this.question,
    required this.label,
    required this.days,
    required this.hours,
    required this.mins,
    required this.showError,
    required this.timeMissing,
    required this.answered,
    required this.onDaysChanged,
    required this.onHoursChanged,
    required this.onMinsChanged,
  });

  final IpaqQuestion question;
  final String label;
  final bool answered;
  final int days;
  final TextEditingController hours;
  final TextEditingController mins;
  final bool showError;
  final bool timeMissing;
  final ValueChanged<int> onDaysChanged;
  final ValueChanged<String> onHoursChanged;
  final ValueChanged<String> onMinsChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        _RequiredQuestionLabel(
          label: label,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(color: Colors.white),
        ),
        const SizedBox(height: 16),
        GlassLabeledSlider(
          title: l10n.days,
          value: days,
          min: 0,
          max: 7,
          showError: showError && !answered,
          isAnswered: answered,
          currentLabel: days == 0 ? '' : '$days ${l10n.days}',
          minLabel: l10n.noDays,
          maxLabel: l10n.allSevenDays,
          onChanged: onDaysChanged,
        ),
        if (days > 0) ...[
          const SizedBox(height: 20),
          _NumberField(
            key: ValueKey('ipaq-${question.name}-hours'),
            label: l10n.hours,
            controller: hours,
            errorText: _timeErrorText(
              IPAQModel.parseHours(hours.text),
              l10n,
              isHours: true,
            ),
            onChanged: onHoursChanged,
          ),
          const SizedBox(height: 12),
          _NumberField(
            key: ValueKey('ipaq-${question.name}-mins'),
            label: l10n.minutes,
            controller: mins,
            errorText: _timeErrorText(
              IPAQModel.parseMinutes(mins.text),
              l10n,
              isHours: false,
            ),
            onChanged: onMinsChanged,
          ),
          if (timeMissing)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                l10n.ipaqTimeRequired,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ),
        ],
        if (showError && !answered)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              l10n.completeAllQuestions,
              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
            ),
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
    return Text.rich(
      TextSpan(
        text: label,
        children: const [
          TextSpan(
            text: ' *',
            style: TextStyle(color: Colors.redAccent),
          ),
        ],
      ),
      style: style,
    );
  }
}

class _IpaqResultStep extends StatelessWidget {
  const _IpaqResultStep({required this.notifier});

  final IpaqNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final level = switch (notifier.model.activityLevel) {
      IPAQActivityLevel.high => l10n.activityHigh,
      IPAQActivityLevel.moderate => l10n.activityModerate,
      IPAQActivityLevel.low => l10n.activityLow,
    };

    return Center(
      child: GlassCard(
        padding: const EdgeInsets.all(28),
        opacity: 0.12,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.activityLevel,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF4DB6AC).withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0xFF80CBC4).withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                level,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '${l10n.totalMetMinutes}: '
              '${localDigits(context, notifier.model.totalMetMinutes.toStringAsFixed(1))}',
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    super.key,
    required this.label,
    required this.controller,
    required this.errorText,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;

  /// Why the text cannot be stored, or null when it can.
  final String? errorText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      hasError: errorText != null,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      borderRadius: 14,
      opacity: 0.12,
      child: TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white70),
          errorText: errorText,
          errorStyle: const TextStyle(color: Colors.redAccent),
          border: const OutlineInputBorder(borderSide: BorderSide.none),
          enabledBorder: const OutlineInputBorder(borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFF4DB6AC), width: 2),
          ),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.08),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
        onChanged: onChanged,
      ),
    );
  }
}
