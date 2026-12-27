import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:telerehab_app/core/locale/locale_notifier.dart';
import 'package:telerehab_app/core/theme/theme_preference.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/profile/profile_notifier.dart';
import 'package:telerehab_app/features/profile/screens/profile_screen.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_supabase.dart';

/// The profile screen against a fake Supabase: what it shows when the profile
/// cannot be loaded, and whether a long answer fits on a phone.
void main() {
  late FakeSupabaseBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  const userId = '55555555-5555-5555-5555-555555555555';
  const email = 'asha@example.com';

  Map<String, dynamic> row({String occupation = 'Teacher'}) => {
    'id': userId,
    'full_name': 'Asha R',
    'city': 'Bengaluru',
    'occupation': occupation,
    'incontinence_type': 'Stress',
    'symptom_duration_months': 12,
    'has_sought_treatment': false,
    'date_of_birth': '1990-04-02',
    'profile_completed_at': '2026-03-01T10:00:00Z',
    'phone': '9999999999',
    'email': email,
    'marital_status': 'Married',
    'has_children': false,
    'delivery_type': null,
    'children_ages': null,
    'childbirth_pain_level': null,
    'height_cm': 160,
    'weight_kg': 60,
    'has_diabetes': false,
    'has_hypertension': false,
    'gender': 'Female',
  };

  /// [profileStatus] is what the screen's full profile select answers.
  void serve({int profileStatus = 200, Map<String, dynamic>? profile}) {
    backend.handler = (request) {
      if (isPasswordSignIn(request)) {
        return jsonResponse(request, 200, sessionJson(userId, email));
      }
      if (request.url.path == '/auth/v1/logout') {
        return jsonResponse(request, 204, null);
      }
      if (isProfilesSelect(request)) {
        final full = request.url.query.contains('occupation');
        if (full && profileStatus != 200) {
          return jsonResponse(request, profileStatus, {'message': 'down'});
        }
        return jsonResponse(request, 200, [profile ?? row()]);
      }
      // The dashboard's own reads, which this file is not about.
      return jsonResponse(request, 200, <Object>[]);
    };
  }

  late AuthNotifier auth;

  Future<void> pumpProfile(
    WidgetTester tester, {
    ThemePreference? appearance,
  }) async {
    auth = AuthNotifier();
    await tester.runAsync(() async {
      await auth.initialize();
      await auth.login(email, 'Password!1');
      await settle();
    });
    final router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
        for (final path in ['/dashboard', '/profile-setup', '/login'])
          GoRoute(path: path, builder: (_, _) => Text('at $path')),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider(create: (_) => ProfileNotifier()),
          ChangeNotifierProvider(create: (_) => DashboardNotifier()),
          ChangeNotifierProvider(create: (_) => AssessmentSummaryNotifier()),
          ChangeNotifierProvider(create: (_) => LocaleNotifier()),
          if (appearance != null)
            ChangeNotifierProvider.value(value: appearance),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    // No runAsync from here on: the fake backend answers without real I/O,
    // and real async would let google_fonts try, and fail, to download fonts.
    await tester.pumpAndSettle();
  }

  setUp(() => backend.reset());

  tearDown(() async {
    await auth.signOut();
    auth.dispose();
  });

  testWidgets('a_failed_profile_load_offers_retry_not_blank_rows', (
    tester,
  ) async {
    serve(profileStatus: 500);
    await pumpProfile(tester);

    expect(find.text('We could not load your profile.'), findsOneWidget);
    expect(
      find.text('Not provided'),
      findsNothing,
      reason: 'a failed load is not a profile with nothing in it',
    );

    serve();
    await tester.tap(find.widgetWithText(TextButton, 'Retry'));
    await tester.pumpAndSettle();

    expect(find.text('We could not load your profile.'), findsNothing);
    expect(find.text('Bengaluru'), findsOneWidget);
  });

  testWidgets('the Profile appearance options update the device preference', (
    tester,
  ) async {
    final appearance = ThemePreference();
    addTearDown(appearance.dispose);
    serve();
    await pumpProfile(tester, appearance: appearance);

    final dark = find.widgetWithText(RadioListTile<ThemeMode>, 'Dark');
    await tester.ensureVisible(dark);
    await tester.pumpAndSettle();
    await tester.tap(dark);
    await tester.pumpAndSettle();

    expect(appearance.mode, ThemeMode.dark);
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('the language choices are English and Kannada only', (
    tester,
  ) async {
    serve();
    await pumpProfile(tester);

    final options = tester.widgetList<RadioListTile<String>>(
      find.byType(RadioListTile<String>),
    );
    expect(options.map((option) => option.value), ['en', 'kn']);
    expect(find.text('Use device language'), findsNothing);

    // Nothing chosen yet: the language on screen is the one marked.
    final group = find.byType(RadioGroup<String>);
    expect(tester.widget<RadioGroup<String>>(group).groupValue, 'en');

    final kannada = find.widgetWithText(RadioListTile<String>, 'Kannada');
    await tester.ensureVisible(kannada);
    await tester.pumpAndSettle();
    await tester.tap(kannada);
    await tester.pumpAndSettle();

    expect(tester.widget<RadioGroup<String>>(group).groupValue, 'kn');
    final profile = tester.element(find.byType(ProfileScreen));
    expect(profile.read<LocaleNotifier>().locale, const Locale('kn'));
  });

  testWidgets('a_long_value_wraps_instead_of_overflowing', (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const longOccupation =
        'Senior community health and pelvic floor rehabilitation coordinator';
    serve(profile: row(occupation: longOccupation));
    await pumpProfile(tester);

    expect(tester.takeException(), isNull, reason: 'no RenderFlex overflow');
    expect(find.text(longOccupation), findsOneWidget);
  });

  // Each value sat right after its own label, so a longer label pushed its
  // value further right and the column zig-zagged on a wide screen.
  testWidgets('values line up on the right edge, whatever the label', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1500, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    serve(profile: row());
    await pumpProfile(tester);

    final rights = [
      'Teacher', // beside "Occupation", a long label
      'Bengaluru', // beside "City", a short one
      email,
      '9999999999',
    ].map((v) => tester.getBottomRight(find.text(v).last).dx).toList();
    for (final r in rights) {
      expect(r, moreOrLessEquals(rights.first, epsilon: 1));
    }
    // And against the card's right side, not somewhere in the middle.
    expect(rights.first, greaterThan(1500 * 0.85));
  });

  testWidgets('deleting the account asks first, then deletes and signs out', (
    tester,
  ) async {
    serve();
    await pumpProfile(tester);
    final button = find.byKey(const ValueKey('delete-account'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Delete your account?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      backend.requestsTo('POST', '/rest/v1/rpc/delete_my_account'),
      isEmpty,
      reason: 'cancelled',
    );

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete permanently'));
    // The sign-out after the deletion goes through the fake backend's
    // stream-based response, which needs real async to finish.
    await tester.runAsync(() => settle());
    await tester.pumpAndSettle();

    expect(
      backend.requestsTo('POST', '/rest/v1/rpc/delete_my_account'),
      hasLength(1),
    );
    expect(find.text('at /login'), findsOneWidget);
    expect(auth.currentUser, isNull);
  });
}
