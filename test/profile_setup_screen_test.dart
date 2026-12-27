import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';
import 'package:telerehab_app/features/profile/profile_notifier.dart';
import 'package:telerehab_app/features/profile/screens/profile_setup_screen.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_supabase.dart';

/// Drives profile setup against a fake Supabase, for the behaviour a
/// source-level check cannot see: what is shown when a save fails, and what
/// actually goes into the row.
void main() {
  late FakeSupabaseBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  const userId = '44444444-4444-4444-4444-444444444444';
  const email = 'asha@example.com';

  /// The stored profile, as the full select in ProfileNotifier returns it.
  Map<String, dynamic> storedRow({
    String city = 'Bengaluru',
    bool? hasChildren,
    String? deliveryType,
    String? childrenAges,
    double? heightCm,
    String? completedAt = '2026-03-01T10:00:00Z',
  }) => {
    'id': userId,
    'full_name': 'Asha R',
    'city': city,
    'occupation': 'Teacher',
    'incontinence_type': 'Stress',
    'symptom_duration_months': 12,
    'has_sought_treatment': false,
    'date_of_birth': '1990-04-02',
    'profile_completed_at': city.isEmpty ? null : completedAt,
    'phone': '9999999999',
    'email': email,
    'marital_status': null,
    'has_children': hasChildren,
    'delivery_type': deliveryType,
    'children_ages': childrenAges,
    'childbirth_pain_level': null,
    'height_cm': heightCm,
    'weight_kg': null,
    'has_diabetes': false,
    'has_hypertension': false,
    'gender': 'Female',
  };

  /// Serves a signed-in patient whose profile is [row]. [saveStatus] is what
  /// the upsert answers.
  ///
  /// [holdScreenLoad] keeps the screen's own profile read (the full select)
  /// unanswered until it completes.
  void serve(
    Map<String, dynamic> row, {
    int saveStatus = 201,
    Future<void>? holdScreenLoad,
    int screenLoadStatus = 200,
    int authReadStatus = 200,
  }) {
    backend.handler = (request) async {
      if (isPasswordSignIn(request)) {
        return jsonResponse(request, 200, sessionJson(userId, email));
      }
      if (request.url.path == '/auth/v1/logout') {
        return jsonResponse(request, 204, null);
      }
      if (isProfilesSelect(request)) {
        if (holdScreenLoad != null &&
            request.url.query.contains('occupation')) {
          await holdScreenLoad;
        }
        if (screenLoadStatus != 200 &&
            request.url.query.contains('occupation')) {
          return jsonResponse(request, screenLoadStatus, {'message': 'down'});
        }
        // AuthNotifier's own, narrower read.
        if (authReadStatus != 200 &&
            !request.url.query.contains('occupation')) {
          return jsonResponse(request, authReadStatus, {'message': 'down'});
        }
        return jsonResponse(request, 200, [row]);
      }
      if (isProfilesUpsert(request)) {
        if (saveStatus >= 300) {
          return jsonResponse(request, saveStatus, {
            'code': '42501',
            'message': 'new row violates row-level security policy',
          });
        }
        return jsonResponse(request, saveStatus, null);
      }
      return jsonResponse(request, 500, {'message': 'unexpected'});
    };
  }

  Map<String, dynamic> lastUpsert() {
    final body = jsonDecode(
      backend.requestsTo('POST', '/rest/v1/profiles').last.body,
    );
    return Map<String, dynamic>.from(body is List ? body.first : body);
  }

  late AuthNotifier auth;

  /// [waitForLoad] false stops at the first frames, for a load that is held
  /// open: its spinner never lets pumpAndSettle finish.
  Future<void> pumpSetup(WidgetTester tester, {bool waitForLoad = true}) async {
    // Tall enough for the whole form, so nothing needs scrolling into view
    // (a focused field scrolls itself back, away from the button).
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    auth = AuthNotifier();
    await tester.runAsync(() async {
      await auth.initialize();
      await auth.login(email, 'Password!1');
      await settle();
    });
    final router = GoRouter(
      initialLocation: '/profile-setup',
      routes: [
        GoRoute(
          path: '/profile-setup',
          builder: (_, _) => const ProfileSetupScreen(),
        ),
        for (final path in ['/profile', '/login', '/iciq'])
          GoRoute(path: path, builder: (_, _) => Text('at $path')),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider(create: (_) => ProfileNotifier()),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    if (!waitForLoad) {
      await tester.pump();
      return;
    }
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
  }

  Future<void> tapContinue(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  setUp(() => backend.reset());

  tearDown(() async {
    await auth.signOut();
    auth.dispose();
  });

  testWidgets('a_failed_save_shows_a_message_not_the_exception', (
    tester,
  ) async {
    serve(storedRow(), saveStatus: 401);
    await pumpSetup(tester);

    await tapContinue(tester);

    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('row-level security'), findsNothing);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.text('at /profile'), findsNothing);
  });

  testWidgets('an absurd symptom duration is refused before it is sent', (
    tester,
  ) async {
    serve(storedRow());
    await pumpSetup(tester);

    await tester.enterText(field('Symptom duration in months'), '99999999999');
    await tapContinue(tester);

    expect(
      find.text('Enter a number of months from 0 to 1200'),
      findsOneWidget,
    );
    expect(backend.requestsTo('POST', '/rest/v1/profiles'), isEmpty);
  });

  testWidgets('Continue scrolls back to the first invalid field', (
    tester,
  ) async {
    serve(storedRow());
    await pumpSetup(tester);
    tester.view.physicalSize = const Size(390, 740);
    await tester.pumpAndSettle();

    await tester.enterText(field('City'), '');
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Continue');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    expect(field('City').hitTestable(), findsNothing);

    await tapContinue(tester);

    expect(field('City').hitTestable(), findsOneWidget);
    expect(find.text('Enter your city').hitTestable(), findsOneWidget);
    expect(backend.requestsTo('POST', '/rest/v1/profiles'), isEmpty);
  });

  testWidgets('an unreadable height is refused rather than saved as null', (
    tester,
  ) async {
    // double.tryParse turned anything unreadable into null, and null went
    // into the row, so a typo silently erased the stored height.
    serve(storedRow(heightCm: 160));
    await pumpSetup(tester);

    await tester.enterText(field('Height (cm) — optional'), '16O');
    await tapContinue(tester);

    expect(find.text('Enter a number, for example 62.5'), findsOneWidget);
    expect(backend.requestsTo('POST', '/rest/v1/profiles'), isEmpty);
  });

  testWidgets('a decimal weight is saved as typed', (tester) async {
    serve(storedRow(heightCm: 160));
    await pumpSetup(tester);

    await tester.enterText(field('Weight (kg) — optional'), '62.5');
    await tapContinue(tester);

    expect(lastUpsert()['weight_kg'], 62.5);
    expect(lastUpsert()['height_cm'], 160);
  });

  testWidgets('no_children_clears_the_hidden_childbirth_answers', (
    tester,
  ) async {
    serve(
      storedRow(
        hasChildren: true,
        deliveryType: 'Caesarean section',
        childrenAges: '4, 7',
      ),
    );
    await pumpSetup(tester);

    // Switching this off hides the delivery and ages fields, but their
    // values stayed in the form state and were saved anyway.
    await tester.tap(
      find.widgetWithText(SwitchListTile, 'Do you have children?'),
    );
    await tester.pumpAndSettle();
    await tapContinue(tester);

    final row = lastUpsert();
    expect(row['has_children'], isFalse);
    expect(row.containsKey('delivery_type'), isTrue);
    expect(row['delivery_type'], isNull);
    expect(row['children_ages'], isNull);
    expect(row['childbirth_pain_level'], isNull);
  });

  testWidgets('editing_keeps_the_original_profile_completed_at', (
    tester,
  ) async {
    serve(storedRow(completedAt: '2026-03-01T10:00:00Z'));
    await pumpSetup(tester);

    await tester.enterText(field('Occupation'), 'Nurse');
    await tapContinue(tester);

    final row = lastUpsert();
    expect(row['occupation'], 'Nurse');
    expect(
      DateTime.parse(row['profile_completed_at'] as String),
      DateTime.utc(2026, 3, 1, 10),
      reason: 'completion happened once; an edit is not a new completion',
    );
  });

  testWidgets('first-time setup stamps profile_completed_at now', (
    tester,
  ) async {
    serve(storedRow(city: ''));
    await pumpSetup(tester);

    await tester.enterText(field('City'), 'Mysuru');
    final before = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
    await tapContinue(tester);

    final stamped = DateTime.parse(
      lastUpsert()['profile_completed_at'] as String,
    );
    expect(stamped.isAfter(before), isTrue);
  });

  testWidgets('first_time_setup_offers_sign_out_instead_of_a_dead_back', (
    tester,
  ) async {
    // Back went to /login, which the guard bounces straight back here for a
    // signed-in patient with no profile, so it did nothing and there was no
    // other way out.
    serve(storedRow(city: ''));
    await pumpSetup(tester);

    expect(find.byIcon(Icons.arrow_back), findsNothing);
    await tester.tap(find.byTooltip('Log Out'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();

    expect(auth.currentUser, isNull);
    expect(find.text('at /login'), findsOneWidget);
  });

  testWidgets('back in edit mode returns to the profile even before load', (
    tester,
  ) async {
    // Edit mode was only known once the profile had loaded, so an early tap
    // went to /login as if this were first-time setup.
    final screenLoad = Completer<void>();
    serve(storedRow(), holdScreenLoad: screenLoad.future);
    await pumpSetup(tester, waitForLoad: false);
    expect(find.text('Teacher'), findsNothing, reason: 'not loaded yet');

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('at /profile'), findsOneWidget);
    expect(auth.currentUser, isNotNull);
    screenLoad.complete();
    await tester.runAsync(settle);
  });

  testWidgets('a_failed_load_blocks_saving_a_blank_form_until_retried', (
    tester,
  ) async {
    // With the load failed the form is blank, and saving it would write
    // nulls over every optional answer the patient had given.
    serve(storedRow(), screenLoadStatus: 500);
    await pumpSetup(tester);

    expect(find.text('We could not load your profile.'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Continue'),
    );
    expect(button.onPressed, isNull);

    serve(storedRow());
    await tester.tap(find.widgetWithText(TextButton, 'Retry'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();

    expect(find.text('We could not load your profile.'), findsNothing);
    await tapContinue(tester);
    expect(lastUpsert()['occupation'], 'Teacher');
  });

  testWidgets('a full saved form still saves', (tester) async {
    serve(storedRow());
    await pumpSetup(tester);

    await tapContinue(tester);

    expect(lastUpsert()['city'], 'Bengaluru');
    expect(find.text('at /profile'), findsOneWidget);
  });

  testWidgets('a retry that finds a finished profile tells the route guard', (
    tester,
  ) async {
    // A new device, offline at sign-in: nothing remembered, nothing read, so
    // the patient is taken to be mid-setup. Retry loaded their finished
    // profile and offered Back to /profile, but AuthNotifier still said
    // setup was not done, so the guard sent them straight back here.
    SharedPreferences.setMockInitialValues({});
    serve(storedRow(), screenLoadStatus: 500, authReadStatus: 500);
    await pumpSetup(tester);
    expect(auth.currentUser!.isProfileComplete, isFalse);
    expect(find.text('We could not load your profile.'), findsOneWidget);

    serve(storedRow());
    await tester.tap(find.widgetWithText(TextButton, 'Retry'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(
      auth.currentUser!.isProfileComplete,
      isTrue,
      reason: 'or the guard bounces Back to /profile straight back here',
    );
  });
}
