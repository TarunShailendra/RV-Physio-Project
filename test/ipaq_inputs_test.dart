import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/ipaq_notifier.dart';
import 'package:telerehab_app/features/assessment/screens/ipaq_screen.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

/// The IPAQ hours and minutes fields.
///
/// The walking, moderate and vigorous steps were the same unkeyed widget in
/// the same place, and the fields read their value once, so moving between
/// steps carried one activity's typed numbers onto the next while the model
/// held something else. And the fields took anything: "1.5" was stored as 0
/// and 900 hours a day was accepted.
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

  Future<IpaqNotifier> pump(WidgetTester tester) async {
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
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: IpaqScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ipaq;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// Answers the slider on screen (first one) by tapping its middle.
  Future<void> answerFirstSlider(WidgetTester tester) async {
    await tester.tap(find.byType(Slider).first);
    await tester.pumpAndSettle();
  }

  /// Past sitting, onto walking with some days chosen.
  Future<void> toWalkingWithDays(WidgetTester tester) async {
    await answerFirstSlider(tester);
    await tapText(tester, 'Next');
    await answerFirstSlider(tester);
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  String textOf(WidgetTester tester, String label) => tester
      .widget<TextField>(
        find.descendant(of: field(label), matching: find.byType(TextField)),
      )
      .controller!
      .text;

  testWidgets("one activity's numbers do not appear on the next", (
    tester,
  ) async {
    final ipaq = await pump(tester);
    await toWalkingWithDays(tester);
    expect(ipaq.model.walkDays, greaterThan(0));

    await tester.enterText(field('Hours'), '2');
    await tester.enterText(field('Minutes'), '15');
    await tester.pumpAndSettle();
    expect(ipaq.model.walkHours, 2);

    await tapText(tester, 'Next');
    await answerFirstSlider(tester);
    expect(ipaq.model.moderateDays, greaterThan(0));

    expect(textOf(tester, 'Hours'), isEmpty, reason: 'moderate hours is 0');
    expect(textOf(tester, 'Minutes'), isEmpty);
    expect(ipaq.model.moderateHours, 0);

    await tester.enterText(field('Hours'), '1');
    await tester.pumpAndSettle();
    expect(ipaq.model.moderateHours, 1);
    expect(ipaq.model.walkHours, 2, reason: 'walking keeps its own answer');

    await tapText(tester, 'Back');
    expect(textOf(tester, 'Hours'), '2', reason: "walking's own hours");
    expect(textOf(tester, 'Minutes'), '15');
  });

  testWidgets('a decimal is refused with a message, not stored as 0', (
    tester,
  ) async {
    final ipaq = await pump(tester);
    await toWalkingWithDays(tester);
    await tester.enterText(field('Hours'), '2');
    await tester.pumpAndSettle();

    await tester.enterText(field('Hours'), '1.5');
    await tester.pumpAndSettle();

    expect(find.text('Enter a whole number, for example 30'), findsOneWidget);
    expect(ipaq.model.walkHours, 2, reason: 'the bad input is not stored');

    await tapText(tester, 'Next');
    expect(
      find.text('Enter a whole number, for example 30'),
      findsOneWidget,
      reason: 'still on the walking step',
    );
    expect(ipaq.isAnswered(IpaqQuestion.moderate), isFalse);
  });

  testWidgets('hours above 16 and minutes above 59 are refused', (
    tester,
  ) async {
    final ipaq = await pump(tester);
    await toWalkingWithDays(tester);

    await tester.enterText(field('Hours'), '17');
    await tester.enterText(field('Minutes'), '60');
    await tester.pumpAndSettle();

    expect(find.text('Enter hours from 0 to 16'), findsOneWidget);
    expect(find.text('Enter minutes from 0 to 59'), findsOneWidget);
    expect(ipaq.model.walkHours, 0);
    expect(ipaq.model.walkMins, 0);

    await tester.enterText(field('Hours'), '16');
    await tester.enterText(field('Minutes'), '59');
    await tester.pumpAndSettle();

    expect(find.text('Enter hours from 0 to 16'), findsNothing);
    expect(find.text('Enter minutes from 0 to 59'), findsNothing);
    expect(ipaq.model.walkHours, 16);
    expect(ipaq.model.walkMins, 59);

    await tapText(tester, 'Next');
    expect(
      find.textContaining('Moderate activity', findRichText: true),
      findsOneWidget,
      reason: 'valid input lets the patient move on',
    );
  });

  testWidgets('a negative number is refused', (tester) async {
    final ipaq = await pump(tester);
    await toWalkingWithDays(tester);

    await tester.enterText(field('Minutes'), '-5');
    await tester.pumpAndSettle();

    expect(find.text('Enter minutes from 0 to 59'), findsOneWidget);
    expect(ipaq.model.walkMins, 0);
  });

  testWidgets('clearing a field counts as 0', (tester) async {
    final ipaq = await pump(tester);
    await toWalkingWithDays(tester);

    await tester.enterText(field('Hours'), '3');
    await tester.pumpAndSettle();
    await tester.enterText(field('Hours'), '');
    await tester.pumpAndSettle();

    expect(ipaq.model.walkHours, 0);
    expect(find.text('Enter a whole number, for example 30'), findsNothing);
  });

  testWidgets('days chosen but no time given cannot move on', (tester) async {
    // Most saved answers had days but 0 hours 0 minutes: the fields were
    // optional, so tapping Next straight after the days slider scored the
    // activity as nothing and put the patient in the low-activity programme.
    final ipaq = await pump(tester);
    await toWalkingWithDays(tester);
    expect(ipaq.model.walkDays, greaterThan(0));

    await tapText(tester, 'Next');
    expect(find.text('Hours'), findsOneWidget, reason: 'still on walking');
    expect(
      find.text('Enter how long you spent on one of those days'),
      findsOneWidget,
    );

    await tester.enterText(field('Minutes'), '20');
    await tester.pumpAndSettle();
    expect(
      find.text('Enter how long you spent on one of those days'),
      findsNothing,
    );
    await tapText(tester, 'Next');
    expect(
      find.text('Hours'),
      findsNothing,
      reason: 'on moderate, no days chosen yet',
    );
    expect(ipaq.model.walkMins, 20);
  });

  testWidgets('no days needs no time', (tester) async {
    await pump(tester);
    await answerFirstSlider(tester);
    await tapText(tester, 'Next');
    // Walking: drag the slider to "no days" (its far left).
    final slider = find.byType(Slider).first;
    await tester.tapAt(tester.getTopLeft(slider) + const Offset(2, 20));
    await tester.pumpAndSettle();
    expect(find.text('Hours'), findsNothing);
    double progress() => tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value!;
    final before = progress();

    await tapText(tester, 'Next');
    expect(
      find.text('Enter how long you spent on one of those days'),
      findsNothing,
    );
    expect(progress(), greaterThan(before), reason: 'moved on');
  });
}
