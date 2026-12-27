import 'package:flutter/material.dart';

import '../../../core/theme/patient_colors.dart';

class AssessmentResultCard extends StatelessWidget {
  const AssessmentResultCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.detail,
    this.progress,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? detail;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final type = Theme.of(context).textTheme;
    final detail = this.detail;
    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: PatientColors.forest,
                  borderRadius: BorderRadius.circular(25),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        backgroundColor: PatientColors.mint,
                        foregroundColor: PatientColors.forest,
                        child: Icon(icon),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        label,
                        style: type.titleMedium?.copyWith(
                          color: PatientColors.mint,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        value,
                        style: type.displaySmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (progress != null) ...[
                        const SizedBox(height: 18),
                        ExcludeSemantics(
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(8),
                            backgroundColor: PatientColors.progressTrack,
                            color: PatientColors.progressFill,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: 10),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      detail,
                      style: type.titleMedium?.copyWith(
                        color: palette.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
