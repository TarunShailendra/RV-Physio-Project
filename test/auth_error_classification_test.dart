import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/features/auth/auth_feedback.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';
import 'package:telerehab_app/l10n/app_localizations_en.dart';
import 'package:telerehab_app/l10n/app_localizations_kn.dart';

import 'support/fake_supabase.dart';

/// Every AuthApiException used to be reported as a wrong password, so a
/// patient who had not confirmed their email, or had hit the rate limit, was
/// told their password was wrong and kept retyping it.
void main() {
  group('classifyAuthError reads the gotrue error code', () {
    AuthFailure classify(Object e) => AuthNotifier.classifyAuthError(e);

    test('invalid_credentials', () {
      expect(
        classify(AuthApiException('x', code: 'invalid_credentials')),
        AuthFailure.invalidCredentials,
      );
    });

    test('email_not_confirmed', () {
      expect(
        classify(AuthApiException('x', code: 'email_not_confirmed')),
        AuthFailure.emailNotConfirmed,
      );
    });

    test('weak_password, both as a code and as its own exception', () {
      expect(
        classify(AuthApiException('x', code: 'weak_password')),
        AuthFailure.weakPassword,
      );
      expect(
        classify(
          AuthWeakPasswordException(
            message: 'x',
            statusCode: '422',
            reasons: const ['length'],
          ),
        ),
        AuthFailure.weakPassword,
      );
    });

    test('rate limits', () {
      for (final code in [
        'over_email_send_rate_limit',
        'over_request_rate_limit',
      ]) {
        expect(
          classify(AuthApiException('x', code: code)),
          AuthFailure.rateLimited,
          reason: code,
        );
      }
      expect(
        classify(AuthApiException('x', statusCode: '429')),
        AuthFailure.rateLimited,
      );
    });

    test('an address that already has an account', () {
      for (final code in ['user_already_exists', 'email_exists']) {
        expect(
          classify(AuthApiException('x', code: code)),
          AuthFailure.emailAlreadyRegistered,
          reason: code,
        );
      }
    });

    test('network failures stay network failures', () {
      expect(
        classify(AuthRetryableFetchException(message: 'gateway')),
        AuthFailure.network,
      );
      expect(
        classify(Exception('SocketException: Failed host lookup')),
        AuthFailure.network,
      );
    });

    test('a reset to the password already in use', () {
      expect(
        classify(AuthApiException('x', code: 'same_password')),
        AuthFailure.samePassword,
      );
    });

    test('an unrecognised code is not blamed on the password', () {
      expect(
        classify(AuthApiException('x', code: 'validation_failed')),
        AuthFailure.unknown,
      );
    });

    test('every failure has a message in English and Kannada', () {
      final en = AppLocalizationsEn();
      final kn = AppLocalizationsKn();
      for (final failure in AuthFailure.values) {
        final english = authFailureMessage(failure, en);
        final kannada = authFailureMessage(failure, kn);
        expect(english, isNotEmpty, reason: '$failure');
        expect(kannada, isNot(english), reason: '$failure is untranslated');
      }
      expect(
        authFailureMessage(AuthFailure.emailNotConfirmed, en),
        isNot(authFailureMessage(AuthFailure.invalidCredentials, en)),
      );
    });
  });

  group('through the real client', () {
    late FakeSupabaseBackend backend;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      backend = await installFakeSupabase();
    });

    setUp(() => backend.reset());

    test('login_with_unconfirmed_email_reports_email_not_confirmed', () async {
      backend.handler = (request) => jsonResponse(
        request,
        400,
        authError('email_not_confirmed', 'Email not confirmed'),
      );
      final auth = AuthNotifier();

      await auth.login('asha@example.com', 'Password!1');

      expect(auth.currentUser, isNull);
      expect(auth.failure, AuthFailure.emailNotConfirmed);
      auth.dispose();
    });

    test('a duplicate sign-up reported by code sets the flag', () async {
      backend.handler = (request) => jsonResponse(
        request,
        422,
        authError('user_already_exists', 'User already registered'),
      );
      final auth = AuthNotifier();

      await auth.signup(
        'Asha R',
        'asha@example.com',
        'Password!1',
        '9999999999',
        34,
      );

      expect(auth.emailAlreadyRegistered, isTrue);
      auth.dispose();
    });

    test('a weak password on sign-up is reported as such', () async {
      backend.handler = (request) => jsonResponse(request, 422, {
        ...authError('weak_password', 'Password is too weak'),
        'weak_password': {
          'reasons': ['pwned'],
        },
      });
      final auth = AuthNotifier();

      await auth.signup(
        'Asha R',
        'asha@example.com',
        'Password!1',
        '9999999999',
        34,
      );

      expect(auth.failure, AuthFailure.weakPassword);
      expect(auth.emailAlreadyRegistered, isFalse);
      auth.dispose();
    });

    test('a rate-limited sign-up is reported as such', () async {
      backend.handler = (request) => jsonResponse(
        request,
        429,
        authError('over_email_send_rate_limit', 'Email rate limit exceeded'),
      );
      final auth = AuthNotifier();

      await auth.signup(
        'Asha R',
        'asha@example.com',
        'Password!1',
        '9999999999',
        34,
      );

      expect(auth.failure, AuthFailure.rateLimited);
      auth.dispose();
    });
  });
}
