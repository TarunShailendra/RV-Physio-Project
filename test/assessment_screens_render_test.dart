import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/core/theme/app_theme.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/iciq_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/ipaq_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/iqol_notifier.dart';
import 'package:telerehab_app/features/assessment/screens/iciq_screen.dart';
import 'package:telerehab_app/features/assessment/screens/ipaq_screen.dart';
import 'package:telerehab_app/features/assessment/screens/iqol_screen.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

/// The three questionnaires must render without throwing.
///
/// The ICIQ screen wrapped each step in IntrinsicHeight while the first three
/// steps returned an Expanded as their root. Expanded requires a Flex
/// ancestor, so Flutter threw "Incorrect use of ParentDataWidget" — a red
/// error screen on the questionnaire every new patient is sent to first, and
/// invisible to flutter analyze.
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

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    Locale? locale,
    double textScale = 1,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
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
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          locale: locale,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the ICIQ screen renders its first step', (tester) async {
    await pumpScreen(tester, const IciqScreen());
    expect(tester.takeException(), isNull);
    expect(find.byType(IciqScreen), findsOneWidget);
  });

  testWidgets('the ICIQ screen renders every step', (tester) async {
    await pumpScreen(tester, const IciqScreen());

    // Answer each step and advance, so the choice, slider and checkbox steps
    // are all built. The first three used to be the broken ones.
    final iciq = tester.element(find.byType(IciqScreen)).read<IciqNotifier>();

    expect(find.byType(RadioListTile<int>), findsNWidgets(6));
    await tester.tap(find.text('About once a day'));
    await tester.pumpAndSettle();
    expect(iciq.model.leakFrequency, 3);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'leak amount step');

    expect(find.byType(RadioListTile<int>), findsNWidgets(4));
    await tester.tap(find.text('A small amount'));
    await tester.pumpAndSettle();
    expect(iciq.model.leakAmount, 2);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'interference step');

    expect(find.byType(Slider), findsOneWidget);
    iciq.setLifeInterference(7);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'when-leaks step');

    final choice = find.text('Leaks when coughing or sneezing');
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(iciq.model.whenLeaks, contains('coughSneeze'));
    expect(
      tester
          .widget<CheckboxListTile>(
            find.widgetWithText(
              CheckboxListTile,
              'Leaks when coughing or sneezing',
            ),
          )
          .value,
      isTrue,
    );

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'result step');
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Severity: Moderate'), findsOneWidget);
  });

  testWidgets('ICIQ scrolls on a narrow phone with large Kannada text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpScreen(
      tester,
      const IciqScreen(),
      locale: const Locale('kn'),
      textScale: 1.5,
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(RadioListTile<int>), findsNWidgets(6));
    expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
  });

  testWidgets('the ICIQ answer and required error render in dark mode', (
    tester,
  ) async {
    await pumpScreen(tester, const IciqScreen(), themeMode: ThemeMode.dark);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Please complete all questions'), findsOneWidget);

    final never = find.widgetWithText(RadioListTile<int>, 'Never');
    await tester.tap(never);
    await tester.pumpAndSettle();
    expect(tester.widget<RadioListTile<int>>(never).selected, isTrue);
    expect(find.text('Please complete all questions'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the IPAQ screen renders its first step', (tester) async {
    await pumpScreen(tester, const IpaqScreen());
    expect(tester.takeException(), isNull);
    expect(find.byType(IpaqScreen), findsOneWidget);
  });

  testWidgets('the I-QOL screen renders its first page', (tester) async {
    await pumpScreen(tester, const IqolScreen());
    expect(tester.takeException(), isNull);
    expect(find.byType(IqolScreen), findsOneWidget);
  });
}
