import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/features/assessment/models/iqol_model.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/iqol_notifier.dart';
import 'package:telerehab_app/features/assessment/screens/iqol_screen.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

/// The I-QOL background page.
///
/// Severity and leak frequency started at 1 and 0 and counted as answered,
/// so a patient who never touched them submitted those values as their own.
/// And the leakage duration required at least a month, so a patient whose
/// leakage had only just started could not finish the questionnaire.
void main() {
  List<int> answered() => List<int>.filled(IQOLModel.itemCount, 4);

  group('model', () {
    test('severity and frequency start unanswered', () {
      final model = IqolNotifier().model;
      expect(model.hasSeverity, isFalse);
      expect(model.hasFreqCode, isFalse);
    });

    test('items and duration alone are not complete', () {
      final notifier = IqolNotifier();
      for (var i = 0; i < IQOLModel.itemCount; i++) {
        notifier.updateItem(i, 4);
      }
      notifier.updateBackground(durationYears: 2);
      expect(notifier.model.isComplete, isFalse);

      notifier.updateBackground(severity: 3);
      expect(notifier.model.isComplete, isFalse, reason: 'frequency missing');

      notifier.updateBackground(freqCode: 2);
      expect(notifier.model.isComplete, isTrue);
    });

    test('0 is a real answer for severity and frequency', () {
      final notifier = IqolNotifier();
      notifier.updateBackground(severity: 0, freqCode: 0);
      expect(notifier.model.hasSeverity, isTrue);
      expect(notifier.model.hasFreqCode, isTrue);
      expect(notifier.model.severity, 0);
      expect(notifier.model.freqCode, 0);
    });

    test('less than a month is an answer once the patient sets it', () {
      final notifier = IqolNotifier();
      expect(notifier.model.hasDuration, isFalse, reason: 'untouched');

      notifier.updateBackground(durationYears: 0);
      expect(notifier.model.hasDuration, isTrue);
      expect(notifier.model.durationYears, 0);
      expect(notifier.model.durationMonths, 0);
      expect(notifier.model.isLessThanAMonth, isTrue);

      notifier.updateBackground(severity: 1, freqCode: 1);
      for (var i = 0; i < IQOLModel.itemCount; i++) {
        notifier.updateItem(i, 4);
      }
      expect(notifier.model.isComplete, isTrue);
    });

    test('reset clears the background answers', () {
      final notifier = IqolNotifier();
      notifier.updateBackground(durationMonths: 0, severity: 2, freqCode: 2);
      notifier.reset();
      expect(notifier.model.hasDuration, isFalse);
      expect(notifier.model.hasSeverity, isFalse);
      expect(notifier.model.hasFreqCode, isFalse);
    });

    test('a stored row restores as answered', () {
      final model = IQOLModel.fromSupabaseRow({
        for (final column in IQOLModel.itemColumns) column: 4,
        'duration_years': 0,
        'duration_months': 0,
        'severity': 0,
        'stress_leak': false,
        'urge_leak': false,
        'freq_code': 0,
      });
      expect(model.isComplete, isTrue);
    });

    test('a duration of months or years still counts on its own', () {
      expect(
        IQOLModel(items: answered(), durationYears: 2).hasDuration,
        isTrue,
      );
      expect(
        IQOLModel(items: answered(), durationMonths: 6).hasDuration,
        isTrue,
      );
    });
  });

  group('screen', () {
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

    /// Opens the I-QOL with every item answered and Next pressed through to
    /// the background page.
    Future<IqolNotifier> toBackgroundPage(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final iqol = IqolNotifier();
      for (var i = 0; i < IQOLModel.itemCount; i++) {
        iqol.updateItem(i, 4);
      }
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: iqol),
            ChangeNotifierProvider(create: (_) => AssessmentSummaryNotifier()),
            ChangeNotifierProvider(create: (_) => DashboardNotifier()),
            ChangeNotifierProvider(create: (_) => ExerciseNotifier()),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: IqolScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < IQOLModel.itemCount; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(find.text('How severe is your urinary problem?'), findsOneWidget);
      return iqol;
    }

    testWidgets('the sliders say what their ends mean', (tester) async {
      await toBackgroundPage(tester);
      expect(find.text('Not at all'), findsOneWidget);
      expect(find.text('Very Severe'), findsOneWidget);
      expect(find.text('Never'), findsOneWidget);
      expect(find.text('All the time'), findsOneWidget);
    });

    testWidgets('untouched severity and frequency block Next', (tester) async {
      final iqol = await toBackgroundPage(tester);
      iqol.updateBackground(durationYears: 3);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(
        find.text('How severe is your urinary problem?'),
        findsOneWidget,
        reason: 'still on the background page',
      );
      expect(find.text('This question is required'), findsNWidgets(2));

      iqol.updateBackground(severity: 2, freqCode: 1);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('Submit'), findsOneWidget, reason: 'on the result page');
    });

    testWidgets('setting the duration to 0 reads as less than a month', (
      tester,
    ) async {
      final iqol = await toBackgroundPage(tester);
      expect(find.text('Less than a month'), findsNothing);

      // Tap the years slider at its lowest end.
      final years = find.byType(Slider).first;
      final box = tester.getRect(years);
      await tester.tapAt(Offset(box.left + 2, box.center.dy));
      await tester.pumpAndSettle();

      expect(iqol.model.hasDuration, isTrue);
      expect(iqol.model.durationYears, 0);
      expect(find.text('Less than a month'), findsOneWidget);
    });
  });
}
