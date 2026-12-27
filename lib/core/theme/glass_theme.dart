import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../locale/digits.dart';
import '../widgets/patient_slider.dart';
import 'patient_colors.dart';

class PatientFormCard extends StatelessWidget {
  const PatientFormCard({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.padding,
    this.hasError = false,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final borderColor = hasError
        ? Theme.of(context).colorScheme.error
        : palette.border;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        side: BorderSide(color: borderColor, width: hasError ? 2 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );
  }
}

/// The labelled response control used by the questionnaires.
class GlassLabeledSlider extends StatelessWidget {
  const GlassLabeledSlider({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.showError,
    required this.isAnswered,
    required this.currentLabel,
    required this.minLabel,
    required this.maxLabel,
    required this.onChanged,
    this.isRequired = false,
    this.errorMessage,
    this.divisions,
  });

  final String title;
  final int value;
  final int min;
  final int max;
  final bool showError;
  final bool isAnswered;
  final String currentLabel;
  final String minLabel;
  final String maxLabel;
  final ValueChanged<int> onChanged;
  final bool isRequired;
  final String? errorMessage;
  final int? divisions;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final error = showError && !isAnswered;
    final errorColor = Theme.of(context).colorScheme.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: title,
            children: [
              if (isRequired)
                TextSpan(
                  text: ' *',
                  style: TextStyle(color: errorColor),
                ),
            ],
          ),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: palette.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        PatientFormCard(
          hasError: error,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PatientAnswerDisplay(
                label: localDigits(context, currentLabel),
                isAnswered: isAnswered,
              ),
              const SizedBox(height: 8),
              PatientSlider(
                min: min,
                max: max,
                divisions: divisions,
                value: value,
                isAnswered: isAnswered,
                showError: error,
                onChanged: onChanged,
                valueLabel: (step) => step == value && currentLabel.isNotEmpty
                    ? currentLabel
                    : '$step',
              ),
              PatientScaleEnds(
                minLabel: localDigits(context, minLabel),
                maxLabel: localDigits(context, maxLabel),
              ),
            ],
          ),
        ),
        if (error)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              errorMessage ??
                  AppLocalizations.of(context)!.thisQuestionIsRequired,
              style: TextStyle(color: errorColor, fontSize: 13),
            ),
          ),
      ],
    );
  }
}

class PatientAnswerDisplay extends StatelessWidget {
  const PatientAnswerDisplay({
    super.key,
    required this.label,
    required this.isAnswered,
  });

  final String label;
  final bool isAnswered;

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('en'));
    final color = isAnswered ? Colors.white : PatientColors.forest;
    final textTheme = Theme.of(context).textTheme;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 140),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isAnswered ? PatientColors.forest : PatientColors.mint,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              isAnswered ? Icons.check_circle_outline : Icons.tune,
              color: color,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isAnswered) ...[
                  Text(
                    l10n.selectedAnswer,
                    style: textTheme.labelMedium?.copyWith(
                      color: PatientColors.progressFill,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  isAnswered ? label : l10n.sliderAnswerHint,
                  style: textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PatientScaleEnds extends StatelessWidget {
  const PatientScaleEnds({
    super.key,
    required this.minLabel,
    required this.maxLabel,
  });

  final String minLabel;
  final String maxLabel;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final style = TextStyle(color: palette.muted, fontSize: 13);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(child: Text(minLabel, style: style)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(maxLabel, style: style, textAlign: TextAlign.end),
        ),
      ],
    );
  }
}
