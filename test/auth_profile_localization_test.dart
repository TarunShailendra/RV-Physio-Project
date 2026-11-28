import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:telerehab_app/core/theme/glass_theme.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';
import 'package:telerehab_app/features/auth/screens/signup_screen.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';
import 'package:telerehab_app/l10n/app_localizations_kn.dart';

import 'support/fake_supabase.dart';

/// Text a Kannada-speaking patient was shown in English: the sign-up
/// password rules, the date-of-birth hints and month names, the duplicate
/// email message, the session-expired message in profile setup, and the
/// default "required" message on the assessment sliders.
void main() {
  final kn = AppLocalizationsKn();

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await installFakeSupabase();
  });

  Widget inKannada(Widget child) => ChangeNotifierProvider(
    create: (_) => AuthNotifier(),
    child: MaterialApp(
      locale: const Locale('kn'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );

  testWidgets('signup_date_hints_and_months_follow_the_locale', (tester) async {
    await tester.pumpWidget(inKannada(const SignupScreen()));
    await tester.pumpAndSettle();

    for (final english in ['Day', 'Month', 'Year']) {
      expect(find.text(english), findsNothing, reason: english);
    }
    expect(find.text(kn.dayLabel), findsOneWidget);
    expect(find.text(kn.monthLabel), findsWidgets);
    expect(find.text(kn.yearLabel), findsOneWidget);

    await tester.tap(find.text(kn.monthLabel).last);
    await tester.pumpAndSettle();

    expect(find.text('Jan'), findsNothing);
    expect(
      find.text(DateFormat.MMM('kn').format(DateTime(2000, 1))),
      findsWidgets,
    );
  });

  testWidgets('signup password rules are in Kannada', (tester) async {
    // Tall enough that the error lines do not push the button off screen.
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(inKannada(const SignupScreen()));
    await tester.pumpAndSettle();

    final password = find.byType(TextFormField).at(2);
    await tester.enterText(password, 'short');
    await tester.tap(find.widgetWithText(FilledButton, kn.signUp));
    await tester.pumpAndSettle();
    expect(find.text(kn.passwordMinEight), findsOneWidget);

    await tester.enterText(password, 'longenoughbutplain');
    await tester.tap(find.widgetWithText(FilledButton, kn.signUp));
    await tester.pumpAndSettle();
    expect(find.text(kn.passwordNeedsSpecial), findsOneWidget);
  });

  testWidgets('the slider "required" default is localized', (tester) async {
    await tester.pumpWidget(
      inKannada(
        Scaffold(
          body: GlassLabeledSlider(
            title: 'q',
            value: 0,
            min: 0,
            max: 10,
            showError: true,
            isAnswered: false,
            isRequired: true,
            currentLabel: '',
            minLabel: '',
            maxLabel: '',
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('This question is required'), findsNothing);
    expect(find.text(kn.thisQuestionIsRequired), findsOneWidget);
  });

  test('no English literals are left in the sign-up and setup screens', () {
    final signup = File(
      'lib/features/auth/screens/signup_screen.dart',
    ).readAsStringSync();
    final setup = File(
      'lib/features/profile/screens/profile_setup_screen.dart',
    ).readAsStringSync();

    for (final literal in [
      "'This email is already registered'",
      "'Password must be at least 8 characters'",
      "'Password must contain at least one special character'",
      "Text('Day')",
      "Text('Month')",
      "Text('Year')",
      "'Jan'",
    ]) {
      expect(signup, isNot(contains(literal)), reason: literal);
    }
    expect(
      setup,
      isNot(contains("'Your session has expired. Please sign in again.'")),
    );
    expect(setup, contains('.sessionExpired'));
  });
}
