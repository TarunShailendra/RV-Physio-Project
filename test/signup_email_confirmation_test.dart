import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';
import 'package:telerehab_app/features/auth/screens/login_screen.dart';
import 'package:telerehab_app/features/auth/screens/signup_screen.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_supabase.dart';

/// With email confirmation on, sign-up creates the account but issues no
/// session. AuthNotifier used to treat the patient as signed in anyway: it set
/// currentUser and ran the loaders, the signup screen moved on to profile
/// setup, the profile save then failed RLS for want of a session, and with no
/// way to sign out the patient was stuck there.
void main() {
  late FakeSupabaseBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  setUp(() => backend.reset());

  const userId = '22222222-2222-2222-2222-222222222222';
  const email = 'asha@example.com';

  void answerSignupWithoutSession() {
    backend.handler = (request) {
      if (request.url.path == '/auth/v1/signup') {
        // What gotrue returns when the address still has to be confirmed: the
        // user, and no access token.
        return jsonResponse(request, 200, userJson(userId, email));
      }
      return jsonResponse(request, 500, {'message': 'unexpected'});
    };
  }

  test(
    'a sign-up awaiting confirmation does not sign the patient in',
    () async {
      answerSignupWithoutSession();
      var loaderRuns = 0;
      final auth = AuthNotifier(onSignedIn: [() async => loaderRuns++]);

      await auth.signup('Asha R', email, 'Password!1', '9999999999', 34);

      expect(auth.currentUser, isNull, reason: 'there is no session yet');
      expect(auth.pendingConfirmationEmail, email);
      expect(loaderRuns, 0, reason: 'nothing can be loaded without a session');
      expect(
        backend.requests.where((r) => r.url.path.startsWith('/rest/')),
        isEmpty,
        reason: 'a profile write without a session can only fail RLS',
      );
      expect(auth.failure, AuthFailure.none);
      auth.dispose();
    },
  );

  testWidgets(
    'signup_awaiting_confirmation_returns_to_login_with_the_email_filled_in',
    (tester) async {
      answerSignupWithoutSession();
      final auth = AuthNotifier();
      final router = GoRouter(
        initialLocation: '/signup',
        routes: [
          GoRoute(path: '/signup', builder: (_, _) => const SignupScreen()),
          GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
          GoRoute(
            path: '/profile-setup',
            builder: (_, _) => const Text('profile setup'),
          ),
        ],
      );
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Asha R');
      await tester.enterText(fields.at(1), email);
      await tester.enterText(fields.at(2), 'Password!1');
      await tester.enterText(fields.at(3), '9999999999');

      final lastYear = DateTime.now().year - 1;
      for (final (hint, item) in [
        ('Day', '1'),
        ('Month', 'Jan'),
        ('Year', '$lastYear'),
      ]) {
        await tester.tap(find.text(hint));
        await tester.pumpAndSettle();
        await tester.tap(find.text(item).last);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.widgetWithText(FilledButton, 'Sign up'));
      await tester.runAsync(settle);
      await tester.pumpAndSettle();

      expect(find.text('profile setup'), findsNothing);
      expect(find.text('Confirm your email'), findsOneWidget);
      expect(find.textContaining(email), findsWidgets);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      final emailField = tester.widget<TextFormField>(
        find.byType(TextFormField).first,
      );
      expect(emailField.controller!.text, email);
      auth.dispose();
    },
  );
}
