import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../assessment/notifiers/assessment_summary_notifier.dart';
import '../../exercise/exercise_notifier.dart';

class AssessmentScreen extends StatefulWidget {
  const AssessmentScreen({super.key});

  @override
  State<AssessmentScreen> createState() => _AssessmentScreenState();
}

class _AssessmentScreenState extends State<AssessmentScreen> {
  @override
  void initState() {
    super.initState();
    // If the results could not be read back at sign-in — an offline launch —
    // this list cannot tell which questionnaires are done. Opening it is a
    // good moment to try again; it does nothing once a load has worked.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AssessmentSummaryNotifier>().retryLoadIfFailed();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Watched, not read: the results usually arrive after this opens (the
    // restore at sign-in), and a read left the tiles showing what was known
    // at first build — unticked and locked.
    final summary = context.watch<AssessmentSummaryNotifier>();
    final exercise = context.watch<ExerciseNotifier>();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => context.go('/dashboard'),
        ),
        title: Text(l10n.assessmentResult),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (summary.assessmentsLoadFailed)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.cloud_off, color: Colors.orange),
                  title: Text(l10n.assessmentLoadFailed),
                  trailing: TextButton(
                    onPressed: summary.retryLoadIfFailed,
                    child: Text(l10n.retry),
                  ),
                ),
              ),
            _AssessmentTile(
              title: l10n.iciqTitle,
              icon: Icons.assignment_outlined,
              completed: summary.iciq != null,
              onTap: () => context.go('/assessment/iciq'),
            ),
            _AssessmentTile(
              title: l10n.ipaqTitle,
              icon: Icons.directions_walk,
              completed: summary.ipaq != null,
              locked: summary.iciq == null,
              onTap: summary.iciq == null
                  ? null
                  : () => context.go('/assessment/ipaq'),
            ),
            _AssessmentTile(
              title: l10n.iqolTitle,
              icon: Icons.favorite_outline,
              completed: summary.iqol != null,
              locked:
                  summary.iciq == null ||
                  summary.ipaq == null ||
                  !exercise.isIqolAvailable,
              onTap:
                  summary.iciq == null ||
                      summary.ipaq == null ||
                      !exercise.isIqolAvailable
                  ? null
                  : () => context.go('/assessment/iqol'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssessmentTile extends StatelessWidget {
  const _AssessmentTile({
    required this.title,
    required this.icon,
    this.completed = false,
    this.locked = false,
    this.onTap,
  });

  final String title;
  final IconData icon;
  final bool completed;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.primaryColor.withAlpha(24),
          foregroundColor: AppTheme.primaryColor,
          child: Icon(icon),
        ),
        title: Text(
          title,
          style: TextStyle(color: locked ? Colors.grey : null),
        ),
        trailing: locked
            ? const Icon(Icons.lock, color: Colors.grey)
            : completed
            ? const Icon(Icons.check_circle, color: Colors.green)
            : const Icon(Icons.chevron_right),
        onTap: locked ? null : onTap,
      ),
    );
  }
}
