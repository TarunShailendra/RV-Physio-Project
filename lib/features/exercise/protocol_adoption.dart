import 'package:flutter/foundation.dart';

import '../assessment/notifiers/assessment_summary_notifier.dart';
import 'exercise_notifier.dart';

/// Keeps [exercise] on the protocol [summary] chooses for the patient, for as
/// long as the app runs. Returns a function that stops it.
///
/// This used to happen only inside the Exercise screen, while it was open. A
/// load that failed at sign-in and was retried anywhere else left the
/// exercise notifier on the severe fallback until that screen was next
/// opened — and isIqolAvailable, which the route guard reads, was worked out
/// from the fallback meanwhile.
///
/// Nothing is adopted until the questionnaires have been read back in full:
/// until then [AssessmentSummaryNotifier.protocol] is the fallback, or is
/// worked out from whichever half of the answers did load.
VoidCallback adoptPatientProtocol({
  required AssessmentSummaryNotifier summary,
  required ExerciseNotifier exercise,
}) {
  void adopt() {
    if (!summary.hasExercisePrescription) return;
    final protocol = summary.protocol;
    if (protocol.id == exercise.protocol.id) return;
    exercise.applyProtocol(protocol);
  }

  summary.addListener(adopt);
  adopt();
  return () => summary.removeListener(adopt);
}
