import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';

import 'support/fake_supabase.dart';

/// A restored session whose profile read stalls at startup.
///
/// Startup waited 8 s for the session to be adopted, but the profile read
/// inside it could take 15 s to time out. On a stalled network the app
/// started with nobody signed in — the login form — and a few seconds later
/// the read gave up, the patient was adopted, and the app jumped to the
/// dashboard.
///
/// Its own file, because Supabase is a singleton and this suite needs storage
/// that yields a session and a backend that can stall.
void main() {
  const userId = '55555555-5555-5555-5555-555555555555';
  const email = 'asha@example.com';

  /// Profile reads, in order. Each one waits for its completer, if any.
  final profileReads = <Completer<void>?>[];
  var profileReadCount = 0;

  final client = MockClient((request) async {
    if (isProfilesSelect(request)) {
      final index = profileReadCount++;
      final gate = index < profileReads.length ? profileReads[index] : null;
      if (gate != null) await gate.future;
      return jsonResponse(request, 200, [
        {
          'full_name': 'Asha R',
          'city': 'Bengaluru',
          'date_of_birth': '1990-04-02',
          'phone': '9999999999',
          'email': email,
        },
      ]);
    }
    return jsonResponse(request, 500, {'message': 'unexpected'});
  });

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      // Setup was finished the last time the profile was read here.
      'auth.profile_complete.$userId': true,
    });
    await Supabase.initialize(
      url: 'http://fake.supabase.test',
      anonKey: 'test-anon-key',
      httpClient: client,
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUri: false,
        localStorage: _StoredSessionStorage(userId: userId, email: email),
        autoRefreshToken: false,
      ),
    );
  });

  test('a stalled profile read gives up before startup does', () async {
    final stall = Completer<void>();
    profileReads
      ..clear()
      ..add(stall);
    profileReadCount = 0;

    final auth = AuthNotifier();
    final watch = Stopwatch()..start();
    await auth.initializeForStartup(
      limit: const Duration(seconds: 3),
      profileReadTimeout: const Duration(milliseconds: 100),
    );
    watch.stop();

    expect(
      auth.currentUser,
      isNotNull,
      reason: 'the first frame must not be the login form',
    );
    expect(auth.currentUser!.id, userId);
    expect(
      auth.currentUser!.isProfileComplete,
      isTrue,
      reason: 'remembered from the last read on this device',
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));

    // The read is tried again in the background, and fills the profile in.
    await settle();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await settle();
    expect(profileReadCount, 2);
    expect(auth.currentUser!.name, 'Asha R');

    stall.complete();
    auth.dispose();
  });

  test('the startup profile read is bounded below the startup limit by '
      'default', () {
    expect(
      AuthNotifier.startupProfileReadTimeout(),
      lessThan(AuthNotifier.startupLimit),
    );
    expect(
      AuthNotifier.startupProfileReadTimeout(const Duration(milliseconds: 200)),
      lessThan(const Duration(milliseconds: 200)),
    );
  });
}

/// A [LocalStorage] holding a session, standing in for one Supabase persisted
/// on the device during a previous run.
class _StoredSessionStorage extends LocalStorage {
  const _StoredSessionStorage({required this.userId, required this.email});

  final String userId;
  final String email;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => true;

  @override
  Future<String?> accessToken() async => jsonEncode({
    'access_token': 'stored-access-token',
    'token_type': 'bearer',
    'expires_in': 3600,
    // Far future, so recovery does not attempt a refresh.
    'expires_at': 4102444800,
    'refresh_token': 'stored-refresh-token',
    'user': userJson(userId, email),
  });

  @override
  Future<void> removePersistedSession() async {}

  @override
  Future<void> persistSession(String persistSessionString) async {}
}
