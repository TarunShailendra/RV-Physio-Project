import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';

import 'support/fake_supabase.dart';

/// Forgot password and account deletion.
///
/// A reset link signs the patient in with a passwordRecovery event, which the
/// app used to ignore: the link left them signed in to Supabase but not to the
/// app, and nothing asked for a new password.
void main() {
  late FakeSupabaseBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  setUp(() => backend.reset());

  const id = 'cccccccc-cccc-cccc-cccc-cccccccccccc';
  const email = 'chaya@example.com';

  final profileRow = {
    'full_name': 'Chaya',
    'city': 'Bengaluru',
    'date_of_birth': '1990-04-02',
    'phone': '9999999999',
    'email': email,
  };

  /// [rpcStatus] answers the delete_my_account call.
  void serve({int rpcStatus = 204}) {
    backend.handler = (request) {
      final path = request.url.path;
      if (request.method == 'POST' && path == '/auth/v1/recover') {
        return jsonResponse(request, 200, {});
      }
      if (request.method == 'POST' && path == '/auth/v1/token') {
        return jsonResponse(request, 200, sessionJson(id, email));
      }
      if (request.method == 'PUT' && path == '/auth/v1/user') {
        return jsonResponse(request, 200, userJson(id, email));
      }
      if (path == '/auth/v1/logout') return jsonResponse(request, 204, null);
      if (isProfilesSelect(request)) {
        return jsonResponse(request, 200, [profileRow]);
      }
      if (path == '/rest/v1/rpc/delete_my_account') {
        return jsonResponse(
          request,
          rpcStatus,
          rpcStatus == 204 ? null : {'message': 'failed'},
        );
      }
      return jsonResponse(request, 500, {'message': 'unexpected $path'});
    };
  }

  /// Opens the reset link the way the browser would hand it to the app.
  Future<void> openResetLink() async {
    await Supabase.instance.client.auth.getSessionFromUrl(
      Uri.parse('http://app.test/?code=reset-code'),
    );
    await settle();
  }

  tearDown(() async {
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
  });

  test('asking for a reset emails the address typed', () async {
    serve();
    final auth = AuthNotifier();
    await auth.initialize();

    expect(await auth.requestPasswordReset('  $email '), isTrue);

    final sent = backend.requestsTo('POST', '/auth/v1/recover');
    expect(sent, hasLength(1));
    expect((jsonDecode(sent.single.body) as Map)['email'], email);
    auth.dispose();
  });

  test('mobile recovery includes the registered callback', () async {
    serve();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final auth = AuthNotifier();
    addTearDown(auth.dispose);
    await auth.initialize();

    expect(await auth.requestPasswordReset(email), isTrue);
    final request = backend.requestsTo('POST', '/auth/v1/recover').single;
    expect(
      request.url.queryParameters['redirect_to'],
      'com.example.telerehab-app://login-callback',
    );
  });

  test('a refused reset request says why', () async {
    backend.handler = (request) => jsonResponse(
      request,
      429,
      authError('over_email_send_rate_limit', 'slow down'),
    );
    final auth = AuthNotifier();
    await auth.initialize();

    expect(await auth.requestPasswordReset(email), isFalse);
    expect(auth.failure, AuthFailure.rateLimited);
    auth.dispose();
  });

  test(
    'opening the reset link signs the patient in to set a password',
    () async {
      serve();
      final auth = AuthNotifier();
      await auth.initialize();
      await auth.requestPasswordReset(email);

      await openResetLink();

      expect(auth.isRecoveringPassword, isTrue);
      expect(auth.currentUser, isNotNull, reason: 'signed in to the app too');

      expect(await auth.updatePassword('NewPassword!1'), isTrue);
      expect(auth.isRecoveringPassword, isFalse);
      final put = backend.requestsTo('PUT', '/auth/v1/user').single;
      expect((jsonDecode(put.body) as Map)['password'], 'NewPassword!1');
      auth.dispose();
    },
  );

  test('signing out ends a reset', () async {
    serve();
    final auth = AuthNotifier();
    await auth.initialize();
    await auth.requestPasswordReset(email);
    await openResetLink();
    expect(auth.isRecoveringPassword, isTrue);

    await auth.signOut();

    expect(auth.isRecoveringPassword, isFalse);
    auth.dispose();
  });

  test('deleting the account removes it and signs out', () async {
    serve();
    final auth = AuthNotifier();
    await auth.initialize();
    await auth.login(email, 'Password!1');
    expect(auth.currentUser, isNotNull);

    expect(await auth.deleteAccount(), isTrue);

    expect(
      backend.requestsTo('POST', '/rest/v1/rpc/delete_my_account'),
      hasLength(1),
    );
    expect(auth.currentUser, isNull);
    expect(Supabase.instance.client.auth.currentUser, isNull);
    auth.dispose();
  });

  test('a failed deletion keeps the patient signed in', () async {
    serve(rpcStatus: 500);
    final auth = AuthNotifier();
    await auth.initialize();
    await auth.login(email, 'Password!1');

    expect(await auth.deleteAccount(), isFalse);

    expect(auth.currentUser, isNotNull);
    expect(auth.isLoading, isFalse);
    auth.dispose();
  });
}
