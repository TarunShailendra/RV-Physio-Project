import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:telerehab_app/core/locale/app_localizations_delegates.dart';
import 'package:telerehab_app/core/locale/digits.dart';
import 'package:telerehab_app/core/locale/locale_notifier.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';
import 'package:telerehab_app/features/dashboard/dashboard_notifier.dart';
import 'package:telerehab_app/features/profile/profile_notifier.dart';
import 'package:telerehab_app/features/profile/profile_validators.dart';
import 'package:telerehab_app/features/profile/screens/profile_screen.dart';
import 'package:telerehab_app/features/profile/screens/profile_setup_screen.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_supabase.dart';

/// The profile in Kannada: figures in Kannada digits, the patient's own
/// identifiers exactly as typed, and Kannada digits typed into the setup form
/// saved as ASCII.
void main() {
  late FakeSupabaseBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  const kannada = Locale('kn');
  const english = Locale('en');
  final kn = KannadaDigitLocalizations();
  final en = lookupAppLocalizations(english);

  const userId = '66666666-6666-6666-6666-666666666666';
  // Digits in both, so a conversion would show.
  const email = 'asha1990@example.com';
  const phone = '9876543210';

  final row = <String, dynamic>{
    'id': userId,
    'full_name': 'Asha R',
    'city': 'Bengaluru',
    'occupation': 'Teacher',
    'incontinence_type': 'Stress',
    'symptom_duration_months': 12,
    'has_sought_treatment': false,
    'date_of_birth': '1990-04-02',
    'profile_completed_at': '2026-03-01T10:00:00Z',
    'phone': phone,
    'email': email,
    'marital_status': 'Married',
    'has_children': true,
    'delivery_type': 'Caesarean section',
    'children_ages': '3, 7',
    'childbirth_pain_level': 4,
    'height_cm': 160.5,
    'weight_kg': 60,
    'has_diabetes': false,
    'has_hypertension': false,
    'gender': 'Female',
  };

  void serve() {
    backend.handler = (request) {
      if (isPasswordSignIn(request)) {
        return jsonResponse(request, 200, sessionJson(userId, email));
      }
      if (request.url.path == '/auth/v1/logout') {
        return jsonResponse(request, 204, null);
      }
      if (isProfilesSelect(request)) {
        return jsonResponse(request, 200, [row]);
      }
      if (isProfilesUpsert(request)) {
        return jsonResponse(request, 201, null);
      }
      // The dashboard's reads: nothing done yet.
      return jsonResponse(request, 200, <Object>[]);
    };
  }

  AuthNotifier? auth;

  Future<void> pump(
    WidgetTester tester, {
    required Locale locale,
    required String path,
  }) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final signedIn = AuthNotifier();
    auth = signedIn;
    await tester.runAsync(() async {
      await signedIn.initialize();
      await signedIn.login(email, 'Password!1');
      await settle();
    });
    final router = GoRouter(
      initialLocation: path,
      routes: [
        GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
        GoRoute(
          path: '/profile-setup',
          builder: (_, _) => const ProfileSetupScreen(),
        ),
        for (final other in ['/dashboard', '/login', '/iciq'])
          GoRoute(path: other, builder: (_, _) => Text('at $other')),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: signedIn),
          ChangeNotifierProvider(create: (_) => ProfileNotifier()),
          ChangeNotifierProvider(create: (_) => DashboardNotifier()),
          ChangeNotifierProvider(create: (_) => AssessmentSummaryNotifier()),
          ChangeNotifierProvider(create: (_) => LocaleNotifier()),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    // The profile page uses google_fonts, which real async would let try,
    // and fail, to download fonts; setup's form needs its load settled.
    if (path == '/profile-setup') await tester.runAsync(settle);
    await tester.pumpAndSettle();
  }

  setUp(() {
    backend.reset();
    serve();
  });

  tearDown(() async {
    final signedIn = auth;
    if (signedIn == null) return;
    auth = null;
    await signedIn.signOut();
    signedIn.dispose();
  });

  int age() {
    final today = DateTime.now();
    var age = today.year - 1990;
    if (today.month < 4 || (today.month == 4 && today.day < 2)) age--;
    return age;
  }

  group('profile page', () {
    testWidgets('figures are in Kannada digits', (tester) async {
      await pump(tester, locale: kannada, path: '/profile');

      expect(find.text(toKannadaDigits('${age()}')), findsOneWidget);
      expect(find.text('೧೬೦.೫'), findsOneWidget, reason: 'height');
      expect(find.text('೬೦'), findsOneWidget, reason: 'weight');
      expect(find.text('೧೨ ${kn.months}'), findsOneWidget);
      expect(find.text('೩, ೭'), findsOneWidget, reason: "children's ages");
      expect(find.text('೪ / ೧೦'), findsOneWidget, reason: 'childbirth pain');
      expect(find.text('೧'), findsWidgets, reason: 'the week stat card');
      expect(find.text('೦%'), findsOneWidget, reason: 'adherence');
    });

    testWidgets("the patient's email and phone keep their digits", (
      tester,
    ) async {
      await pump(tester, locale: kannada, path: '/profile');

      expect(find.text(email), findsWidgets);
      expect(find.text(phone), findsOneWidget);
      expect(find.text(toKannadaDigits(email)), findsNothing);
      expect(find.text(toKannadaDigits(phone)), findsNothing);
    });

    testWidgets('English keeps 0-9', (tester) async {
      await pump(tester, locale: english, path: '/profile');

      expect(find.text('${age()}'), findsOneWidget);
      expect(find.text('160.5'), findsOneWidget);
      expect(find.text('12 ${en.months}'), findsOneWidget);
      expect(find.text('4 / 10'), findsOneWidget);
      expect(find.text(email), findsWidgets);
    });
  });

  group('profile setup', () {
    Map<String, dynamic> lastUpsert() {
      final body = jsonDecode(
        backend.requestsTo('POST', '/rest/v1/profiles').last.body,
      );
      return Map<String, dynamic>.from(body is List ? body.first : body);
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);

    testWidgets('the date of birth is in Kannada digits', (tester) async {
      await pump(tester, locale: kannada, path: '/profile-setup');
      expect(find.text('೦೨/೦೪/೧೯೯೦'), findsOneWidget);
    });

    testWidgets('English keeps the date of birth in 0-9', (tester) async {
      await pump(tester, locale: english, path: '/profile-setup');
      expect(find.text('02/04/1990'), findsOneWidget);
    });

    testWidgets('Kannada digits typed into the form are saved as ASCII', (
      tester,
    ) async {
      await pump(tester, locale: kannada, path: '/profile-setup');

      await tester.enterText(field(kn.symptomDurationMonths), '೨೪');
      await tester.enterText(field(kn.heightCmOptional), '೧೬೫.೫');
      await tester.enterText(field(kn.weightKgOptional), '೬೨');
      await tester.enterText(field(kn.phone), '೯೮೭೬೫೪೩೨೧೦');
      await tester.enterText(field(kn.childrenAgesLabel), '೪, ೯');
      await tester.tap(find.widgetWithText(FilledButton, kn.continueText));
      await tester.runAsync(settle);
      await tester.pumpAndSettle();

      final saved = lastUpsert();
      expect(saved['symptom_duration_months'], 24);
      expect(saved['height_cm'], 165.5);
      expect(saved['weight_kg'], 62);
      expect(saved['phone'], '9876543210');
      expect(saved['children_ages'], '4, 9');
      expect(saved['email'], email);
    });
  });

  group('validators', () {
    test('accept Kannada digits', () {
      expect(validateSymptomDuration('೧೨', kn), isNull);
      expect(validateSymptomDuration('೯೯೯೯', kn), kn.durationOutOfRange);
      expect(validateHeightCm('೧೬೫', kn), isNull);
      expect(validateWeightKg('೬೨,೫', kn), isNull);
      expect(parseMeasurement('೬೨,೫'), 62.5);
      expect(parseSymptomDuration('೦'), 0);
    });
  });
}
