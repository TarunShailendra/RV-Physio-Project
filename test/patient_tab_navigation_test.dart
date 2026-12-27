import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/app.dart';
import 'package:telerehab_app/core/widgets/app_bottom_navigation.dart';
import 'package:telerehab_app/features/assessment/models/iciq_model.dart';
import 'package:telerehab_app/features/assessment/models/ipaq_model.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/assessment/screens/iciq_screen.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/main.dart';

import 'support/fake_supabase.dart';

void main() {
  late FakeSupabaseBackend backend;
  late AuthNotifier auth;
  late AssessmentSummaryNotifier summary;
  final island = find.byType(AppBottomNavigation);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    bool completedAssessments = true,
  }) async {
    backend.reset();
    const userId = '55555555-5555-5555-5555-555555555555';
    const email = 'patient@example.com';
    backend.handler = (request) {
      if (isPasswordSignIn(request)) {
        return jsonResponse(request, 200, sessionJson(userId, email));
      }
      if (request.url.path == '/auth/v1/logout') {
        return jsonResponse(request, 204, null);
      }
      if (isProfilesSelect(request)) {
        return jsonResponse(request, 200, [
          {
            'id': userId,
            'full_name': 'Test Patient',
            'email': email,
            'city': 'Bengaluru',
            'occupation': 'Teacher',
          },
        ]);
      }
      return jsonResponse(request, 200, []);
    };
    auth = AuthNotifier();
    summary = AssessmentSummaryNotifier()..assessmentsLoaded = true;
    if (completedAssessments) {
      summary.iciq = const ICIQModel(leakFrequency: 1);
      summary.ipaq = const IPAQModel();
    }

    final exercise = ExerciseNotifier()..applyProtocol(summary.protocol);
    await auth.initialize();
    await auth.login(email, 'Password!1');
    await tester.pumpWidget(
      AppProviders(
        authNotifier: auth,
        assessmentSummaryNotifier: summary,
        exerciseNotifier: exercise,
        child: const TelerehabApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tab(String label) =>
      find.descendant(of: island, matching: find.text(label));

  tearDown(() async {
    await Supabase.instance.client.auth.signOut();
  });

  testWidgets('press and drag previews each tab, then opens it on release', (
    tester,
  ) async {
    await pumpApp(tester);
    final element = tester.element(island);
    final router = GoRouter.of(element);
    const tabs = [
      ('Home', '/dashboard'),
      ('Tests', '/assessment'),
      ('Exercise', '/exercise'),
      ('Diary', '/bladder-diary'),
      ('Learn', '/education'),
      ('Profile', '/profile'),
    ];
    expect(router.routeInformationProvider.value.uri.path, '/dashboard');

    for (var index = 1; index < tabs.length; index++) {
      final previous = tabs[index - 1];
      final next = tabs[index];
      final gesture = await tester.startGesture(
        tester.getCenter(tab(previous.$1)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      final pill = find.byKey(const ValueKey('navigation-highlight'));
      final startX = tester.getCenter(pill).dx;
      final target = tester.getCenter(tab(next.$1));
      await gesture.moveTo(target);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final animatedX = tester.getCenter(pill).dx;
      expect(
        (animatedX - startX) / (target.dx - startX),
        allOf(greaterThan(0.0), lessThan(1.0)),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(pill).contains(tester.getCenter(tab(next.$1))),
        isTrue,
      );
      expect(router.routeInformationProvider.value.uri.path, previous.$2);

      await gesture.up();
      await tester.pump();
      await tester.runAsync(settle);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, next.$2);
      expect(tester.element(island), same(element));
    }

    final gesture = await tester.startGesture(tester.getCenter(tab('Profile')));
    await gesture.moveTo(tester.getCenter(tab('Learn')));
    await gesture.moveBy(const Offset(0, -200));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/profile');

    await tester.tap(tab('Home'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/dashboard');
    expect(tester.element(island), same(element));
  });

  testWidgets('diary overlays close and leave the island on Diary', (
    tester,
  ) async {
    await pumpApp(tester);
    final router = GoRouter.of(tester.element(island));
    await tester.tap(tab('Diary'));
    await tester.pump();
    await tester.runAsync(settle);
    await tester.pumpAndSettle();

    await tester.tap(find.text('6am').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Day 1 · 6am'), findsOneWidget);
    expect(island.hitTestable(), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/bladder-diary');
    expect(island.hitTestable(), findsOneWidget);

    await tester.tap(find.byTooltip('Sensation codes'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Close'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(router.routeInformationProvider.value.uri.path, '/bladder-diary');
    expect(island, findsOneWidget);
  });

  testWidgets('required onboarding assessment opens outside the main tabs', (
    tester,
  ) async {
    await pumpApp(tester, completedAssessments: false);
    expect(find.byType(IciqScreen), findsOneWidget);
    expect(island, findsNothing);
  });
}
