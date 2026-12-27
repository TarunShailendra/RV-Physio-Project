import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/patient_colors.dart';
import '../../../l10n/app_localizations.dart';

class ReassessmentScreen extends StatelessWidget {
  const ReassessmentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.reassessmentTitle)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.assignment_outlined,
                        size: 32,
                        color: palette.accent,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.reassessmentUnavailable,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => context.go('/dashboard'),
                        child: Text(l10n.navHome),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
