import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/iciq_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/ipaq_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/iqol_notifier.dart';
import 'package:telerehab_app/features/assessment/screens/iciq_screen.dart';
import 'package:telerehab_app/features/assessment/screens/ipaq_screen.dart';
import 'package:telerehab_app/features/assessment/screens/iqol_screen.dart';
import 'package:telerehab_app/features/bladder_diary/screens/bladder_diary_screen.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

/// English left in the questionnaires and the diary, shown to a patient who
/// had chosen Kannada.
void main() {
  final kn = lookupAppLocalizations(const Locale('kn'));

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

  Future<void> pumpInKannada(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => IciqNotifier()),
          ChangeNotifierProvider(create: (_) => IpaqNotifier()),
          ChangeNotifierProvider(create: (_) => IqolNotifier()),
          ChangeNotifierProvider(create: (_) => AssessmentSummaryNotifier()),
          ChangeNotifierProvider(create: (_) => DashboardNotifier()),
          ChangeNotifierProvider(create: (_) => ExerciseNotifier()),
        ],
        child: MaterialApp(
          locale: const Locale('kn'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapNext(WidgetTester tester) async {
    await tester.tap(find.text(kn.assessmentNext));
    await tester.pumpAndSettle();
  }

  testWidgets('the ICIQ asks for a missing answer in Kannada', (tester) async {
    await pumpInKannada(tester, const IciqScreen());
    await tapNext(tester);

    expect(find.text('Please answer all questions'), findsNothing);
    expect(find.text(kn.completeAllQuestions), findsWidgets);
  });

  testWidgets('the IPAQ asks for a missing answer in Kannada', (tester) async {
    await pumpInKannada(tester, const IpaqScreen());
    await tapNext(tester);

    // The message sits under both sliders, below the fold of a test window.
    final message = find.text(kn.completeAllQuestions);
    await tester.scrollUntilVisible(
      message,
      100,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Please answer all questions'), findsNothing);
    expect(message, findsOneWidget);
  });

  testWidgets('the IPAQ activity examples are in Kannada', (tester) async {
    await pumpInKannada(tester, const IpaqScreen());
    // Sitting answered, to reach the walking step.
    await tester.tap(find.byType(Slider).first);
    await tester.pumpAndSettle();
    await tapNext(tester);

    expect(find.textContaining('Examples'), findsNothing);
    expect(find.textContaining(kn.ipaqWalkingExamples), findsOneWidget);
  });

  testWidgets('the I-QOL asks for a missing answer in Kannada', (tester) async {
    await pumpInKannada(tester, const IqolScreen());
    await tapNext(tester);

    expect(find.text('Please answer all questions'), findsNothing);
    expect(find.text(kn.completeAllQuestions), findsOneWidget);
  });

  testWidgets('the I-QOL item score is in Kannada', (tester) async {
    await pumpInKannada(tester, const IqolScreen());
    await tester.tap(
      find.widgetWithText(RadioListTile<int>, kn.iqolModerately),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Score'), findsNothing);
    expect(find.text(kn.iqolItemScore(3)), findsOneWidget);
  });

  testWidgets('a diary bed marker is summarised in Kannada', (tester) async {
    await pumpInKannada(tester, const BladderDiaryScreen());
    await tester.tap(find.text(kn.time6am).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(kn.bed));
    await tester.pumpAndSettle();

    await tester.tap(find.text(kn.diaryEntryDone));
    await tester.pumpAndSettle();

    expect(find.text('BED'), findsNothing);
    expect(
      find.text(kn.bed),
      findsOneWidget,
      reason: 'the time slot shows the chosen marker',
    );
  });
}
