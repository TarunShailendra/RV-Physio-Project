import 'package:flutter/material.dart';

import '../../../core/theme/glass_theme.dart';
import '../../../core/theme/patient_colors.dart';
import '../../../core/widgets/patient_feedback.dart';
import '../../../l10n/app_localizations.dart';

class AssessmentChoiceQuestion extends StatelessWidget {
  const AssessmentChoiceQuestion({
    super.key,
    required this.title,
    required this.choices,
    required this.value,
    required this.showError,
    required this.onChanged,
    this.scoreLabel,
  });

  final String title;
  final Map<int, String> choices;
  final int? value;
  final bool showError;
  final ValueChanged<int> onChanged;
  final String? scoreLabel;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final error = showError && value == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: title,
            children: [
              TextSpan(
                text: ' *',
                style: TextStyle(color: palette.error),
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
          child: RadioGroup<int>(
            groupValue: value,
            onChanged: (choice) {
              if (choice == null || choice == value) return;
              PatientFeedback.selection();
              onChanged(choice);
            },
            child: Column(
              children: [
                for (final choice in choices.entries)
                  RadioListTile<int>(
                    value: choice.key,
                    selected: value == choice.key,
                    activeColor: palette.accent,
                    selectedTileColor: palette.tint,
                    title: Text(choice.value),
                    subtitle: value == choice.key && scoreLabel != null
                        ? Text(scoreLabel!)
                        : null,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
              ],
            ),
          ),
        ),
        if (error)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              AppLocalizations.of(context)!.completeAllQuestions,
              style: TextStyle(color: palette.error, fontSize: 13),
            ),
          ),
      ],
    );
  }
}
