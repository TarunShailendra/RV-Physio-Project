import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/core/locale/app_localizations_delegates.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/iciq_notifier.dart';
import 'package:telerehab_app/features/assessment/screens/iciq_screen.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

/// The questionnaires' navigation reads as questions, not steps: "Question 2
/// of 4" in English, ಪ್ರಶ್ನೆ ೨ / ೪ with ಹಿಂದಿನ / ಮುಂದಿನ ಪ್ರಶ್ನೆ in Kannada,
/// and the longer Kannada buttons still fit a narrow phone.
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

  Future<void> openSecondQuestion(WidgetTester tester, Locale locale) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final iciq = IciqNotifier();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: iciq),
          ChangeNotifierProvider(create: (_) => AssessmentSummaryNotifier()),
          ChangeNotifierProvider(create: (_) => DashboardNotifier()),
          ChangeNotifierProvider(create: (_) => ExerciseNotifier()),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const IciqScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    iciq.setLeakFrequency(3);
    await tester.pumpAndSettle();
    final l10n = lookupAppLocalizations(locale);
    await tester.tap(find.text(l10n.assessmentNext));
    await tester.pumpAndSettle();
  }

  testWidgets('Kannada: question counter and both buttons fit at 320 px', (
    tester,
  ) async {
    await openSecondQuestion(tester, const Locale('kn'));

    expect(tester.takeException(), isNull);
    expect(find.textContaining('ಪ್ರಶ್ನೆ ೨ / '), findsOneWidget);
    expect(find.text('ಹಿಂದಿನ ಪ್ರಶ್ನೆ'), findsOneWidget);
    expect(find.text('ಮುಂದಿನ ಪ್ರಶ್ನೆ'), findsOneWidget);
    expect(find.textContaining('ಹಂತ'), findsNothing);
  });

  testWidgets('English: the counter says Question, not Step', (tester) async {
    await openSecondQuestion(tester, const Locale('en'));

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Question 2 of '), findsOneWidget);
    expect(find.textContaining('Step '), findsNothing);
  });
}
