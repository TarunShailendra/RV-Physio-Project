import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/features/assessment/models/iciq_model.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/assessment/screens/assessment_screen.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

class _Summary extends AssessmentSummaryNotifier {
  int retries = 0;

  void restore(ICIQModel value) {
    iciq = value;
    notifyListeners();
  }

  void failLoad() {
    assessmentsLoadFailed = true;
    notifyListeners();
  }

  @override
  Future<void> retryLoadIfFailed() async => retries++;
}

/// The assessment list read the summary once, so results that arrived after
/// it opened — the restore at sign-in, typically — never ticked a tile off
/// or unlocked the next questionnaire.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:1',
      anonKey: 'test-anon-key',
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
        autoRefreshToken: false,
      ),
    );
  });

  Future<_Summary> pump(WidgetTester tester) async {
    final summary = _Summary();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AssessmentSummaryNotifier>.value(
            value: summary,
          ),
          ChangeNotifierProvider(create: (_) => ExerciseNotifier()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AssessmentScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return summary;
  }

  testWidgets('a result restored after opening ticks its tile off', (
    tester,
  ) async {
    final summary = await pump(tester);
    expect(find.byIcon(Icons.check_circle), findsNothing);
    expect(find.byIcon(Icons.lock), findsNWidgets(2));

    summary.restore(
      const ICIQModel(leakFrequency: 2, leakAmount: 2, lifeInterference: 3),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(
      find.byIcon(Icons.lock),
      findsOneWidget,
      reason: 'the IPAQ unlocks once the ICIQ is known to be done',
    );
  });

  testWidgets('opening the list retries a failed load', (tester) async {
    final summary = await pump(tester);
    expect(summary.retries, 1);
  });

  testWidgets('a failed load is shown, with a way to retry', (tester) async {
    final summary = await pump(tester);
    expect(find.text('Retry'), findsNothing);

    summary.failLoad();
    await tester.pumpAndSettle();

    expect(
      find.text(
        'We could not load your questionnaire results. '
        'Check your connection and try again.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(summary.retries, 2);
  });
}
