import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/core/locale/app_localizations_delegates.dart';
import 'package:telerehab_app/core/locale/digits.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/ipaq_notifier.dart';
import 'package:telerehab_app/features/assessment/screens/ipaq_screen.dart';
import 'package:telerehab_app/features/bladder_diary/screens/bladder_diary_screen.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/dashboard/screens/dashboard_screen.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/features/exercise/protocols/protocol_lookup.dart';
import 'package:telerehab_app/features/exercise/screens/exercise_detail_sheet.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_exercise_log_store.dart';

import 'support/fake_supabase.dart';

/// The screens a patient reads numbers on, in Kannada: the numbers are in
/// Kannada digits, and what they type in Kannada digits is stored as ASCII.
void main() {
  const kannada = Locale('kn');
  const english = Locale('en');
  final kn = KannadaDigitLocalizations();
  final ascii = RegExp('[0-9]');

  const userId = 'dddddddd-dddd-dddd-dddd-dddddddddddd';

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final backend = await installFakeSupabase();
    backend.handler = (request) {
      if (isPasswordSignIn(request)) {
        return jsonResponse(
          request,
          200,
          sessionJson(userId, 'diary@example.com'),
        );
      }
      return jsonResponse(request, 200, []);
    };
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'diary@example.com',
      password: 'Password!1',
    );
  });

  MaterialApp app({required Locale locale, required Widget home}) =>
      MaterialApp(
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      );

  group('exercise timer', () {
    late ExerciseNotifier notifier;

    setUp(() {
      notifier = ExerciseNotifier(
        videoLookup: (_, _) => null,
        store: FakeExerciseLogStore(),
      )..loadWeek(1);
    });

    /// The first item of week 1 day 1 counted in reps over several sets.
    int itemWithSets() => notifier.currentPlan!.days[0].sessions.indexWhere(
      (s) => s.reps != null && s.holdSeconds != null && s.sets > 1,
    );

    Future<void> openSheet(WidgetTester tester, Locale locale) async {
      final index = itemWithSets();
      expect(index, isNonNegative, reason: 'week 1 has an item with sets');
      await tester.pumpWidget(
        ChangeNotifierProvider<ExerciseNotifier>.value(
          value: notifier,
          child: app(
            locale: locale,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showExerciseDetail(
                    context,
                    notifier.currentPlan!.days[0].sessions[index],
                    0,
                    index,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byIcon(Icons.play_arrow),
        300,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pump();
    }

    testWidgets('the readout, rep and set counters are in Kannada digits', (
      tester,
    ) async {
      await openSheet(tester, kannada);
      final session = notifier.currentPlan!.days[0].sessions[itemWithSets()];

      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              RegExp(r'^[೦-೯]+$').hasMatch(w.data ?? '') &&
              (w.semanticsLabel ?? '').endsWith(' ಸೆಕೆಂಡುಗಳು'),
        ),
        findsOneWidget,
        reason: 'the countdown',
      );

      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();

      expect(
        find.text(kn.exerciseRepProgress(1, session.reps!)),
        findsOneWidget,
        reason: 'the rep counter',
      );
      expect(
        find.text(toKannadaDigits('ಸೆಟ್ 1 / ${session.sets}')),
        findsOneWidget,
        reason: 'the set counter',
      );
      notifier.pauseTimer();
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('English keeps 0-9', (tester) async {
      await openSheet(tester, english);
      final session = notifier.currentPlan!.days[0].sessions[itemWithSets()];
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();

      expect(find.text('Rep 1 / ${session.reps}'), findsOneWidget);
      expect(find.text('Set 1 / ${session.sets}'), findsOneWidget);
      notifier.pauseTimer();
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('dashboard', () {
    final severe = protocolFor();

    Future<void> pumpDashboard(WidgetTester tester, Locale locale) async {
      final store = FakeExerciseLogStore(
        rows: completedRows(
          week: 1,
          days: 1,
          itemsPerDay: severe.blockForWeek(1).items.length,
        ),
      );
      final router = GoRouter(
        initialLocation: '/dashboard',
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (_, _) => const DashboardScreen(),
          ),
        ],
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(
              create: (_) => DashboardNotifier(store: store),
            ),
            ChangeNotifierProvider(create: (_) => AssessmentSummaryNotifier()),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            locale: locale,
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    BarTooltipItem? tooltipFor(WidgetTester tester, int index) {
      final chart = tester.widget<BarChart>(find.byType(BarChart));
      final group = chart.data.barGroups[index];
      return chart.data.barTouchData.touchTooltipData.getTooltipItem(
        group,
        index,
        group.barRods.first,
        0,
      );
    }

    testWidgets('cards, chart labels and tooltips are in Kannada digits', (
      tester,
    ) async {
      await pumpDashboard(tester, kannada);
      final days = severe.blockForWeek(1).daysPerWeek;
      final adherence = (100 / days).toStringAsFixed(0);

      expect(find.text(kn.daysOfTotal(1, days)), findsOneWidget);
      expect(kn.daysOfTotal(1, days), isNot(contains(ascii)));
      expect(find.text(toKannadaDigits('$adherence%')), findsOneWidget);
      expect(find.text(kn.weekProgress(1, 8)), findsOneWidget);
      for (final label in ['0%', '25%', '50%', '75%', '100%']) {
        expect(find.text(toKannadaDigits(label)), findsOneWidget);
      }
      expect(find.text('W೧'), findsOneWidget);
      expect(find.text('W೮'), findsOneWidget);
      expect(find.textContaining(ascii), findsNothing);

      final tip = tooltipFor(tester, 0)!;
      expect(tip.text, isNot(contains(ascii)));
      expect(toAsciiDigits(tip.text), (100 / days).toString());
    });

    testWidgets('English keeps 0-9', (tester) async {
      await pumpDashboard(tester, english);
      final days = severe.blockForWeek(1).daysPerWeek;

      expect(find.text('1/$days days'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('W1'), findsOneWidget);
      expect(tooltipFor(tester, 0)!.text, (100 / days).toString());
    });
  });

  group('IPAQ', () {
    Future<IpaqNotifier> pumpIpaq(WidgetTester tester, Locale locale) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ipaq = IpaqNotifier();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: ipaq),
            ChangeNotifierProvider(create: (_) => AssessmentSummaryNotifier()),
            ChangeNotifierProvider(create: (_) => DashboardNotifier()),
            ChangeNotifierProvider(create: (_) => ExerciseNotifier()),
          ],
          child: app(locale: locale, home: const IpaqScreen()),
        ),
      );
      await tester.pumpAndSettle();
      return ipaq;
    }

    Future<void> answerFirstSlider(WidgetTester tester) async {
      await tester.tap(find.byType(Slider).first);
      await tester.pumpAndSettle();
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);

    testWidgets('hours typed in Kannada digits are stored as numbers', (
      tester,
    ) async {
      final ipaq = await pumpIpaq(tester, kannada);

      await answerFirstSlider(tester);
      expect(ipaq.model.sittingHours, greaterThan(0));
      expect(
        find.text(toKannadaDigits('${ipaq.model.sittingHours} ${kn.hours}')),
        findsOneWidget,
        reason: 'the slider value is in Kannada digits',
      );
      expect(find.text(toKannadaDigits('24 ${kn.hours}')), findsOneWidget);

      await tester.tap(find.text(kn.assessmentNext));
      await tester.pumpAndSettle();
      await answerFirstSlider(tester);
      expect(ipaq.model.walkDays, greaterThan(0));

      await tester.enterText(field(kn.hours), '೨');
      await tester.enterText(field(kn.minutes), '೧೫');
      await tester.pumpAndSettle();

      expect(ipaq.model.walkHours, 2);
      expect(ipaq.model.walkMins, 15);
      expect(find.text(kn.ipaqWholeNumber), findsNothing);
      expect(find.text(kn.ipaqHoursRange), findsNothing);
    });

    testWidgets('an out-of-range Kannada number is still refused', (
      tester,
    ) async {
      final ipaq = await pumpIpaq(tester, kannada);
      await answerFirstSlider(tester);
      await tester.tap(find.text(kn.assessmentNext));
      await tester.pumpAndSettle();
      await answerFirstSlider(tester);

      await tester.enterText(field(kn.hours), '೯೯');
      await tester.pumpAndSettle();

      expect(ipaq.model.walkHours, 0);
      expect(find.text(kn.ipaqHoursRange), findsOneWidget);
    });
  });

  group('bladder diary', () {
    setUp(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('bladder_diary_draft.$userId');
    });

    Future<Map<String, dynamic>> firstSlot() async {
      final prefs = await SharedPreferences.getInstance();
      final draft =
          jsonDecode(prefs.getString('bladder_diary_draft.$userId')!)
              as Map<String, dynamic>;
      return Map<String, dynamic>.from((draft['data'] as List)[0][0] as Map);
    }

    testWidgets('time slots read in Kannada digits and volumes are stored '
        'as ASCII', (tester) async {
      await tester.pumpWidget(
        app(locale: kannada, home: const BladderDiaryScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('೬am'), findsOneWidget);
      expect(find.text(kn.day1), findsOneWidget);
      expect(kn.day1, 'ದಿನ ೧');

      await tester.tap(find.text('೬am').hitTestable());
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, kn.amountMlCups).hitTestable(),
        '೨೫೦',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, kn.fluidType).hitTestable(),
        'Tea 2',
      );
      await tester.pumpAndSettle();

      final slot = await firstSlot();
      expect(slot['fluidAmount'], '250');
      expect(slot['fluidType'], 'Tea 2', reason: 'free text is kept as typed');
      await tester.tap(find.text(kn.diaryEntryDone));
      await tester.pumpAndSettle();
      expect(
        find.text('${kn.drinks} · ೨೫೦ Tea 2'),
        findsOneWidget,
        reason: 'the volume in Kannada digits, the drink as typed',
      );
    });
  });
}
