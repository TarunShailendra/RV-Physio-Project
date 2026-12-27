import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';

import 'support/fake_supabase.dart';

/// A profile read that fails — offline launch, a timeout, a 5xx — used to be
/// taken for "this patient has no profile". The notifier then seeded the row
/// from sign-up metadata, overwriting any later edits if the write got
/// through, and reported the profile incomplete, which locked a patient who
/// had finished setup onto the setup screen.
void main() {
  late FakeSupabaseBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  setUp(() {
    backend.reset();
    SharedPreferences.setMockInitialValues({});
  });

  const userId = '33333333-3333-3333-3333-333333333333';
  const email = 'asha@example.com';
  final completeRow = {
    'full_name': 'Asha R',
    'city': 'Bengaluru',
    'date_of_birth': '1990-04-02',
    'phone': '9999999999',
    'email': email,
  };

  /// Answers sign-in and sign-out, and hands profile reads to [profiles].
  void serve(
    Object? Function() profiles, {
    Map<String, dynamic> signupMetadata = const {},
  }) {
    backend.handler = (request) {
      if (isPasswordSignIn(request)) {
        return jsonResponse(request, 200, {
          ...sessionJson(userId, email),
          'user': userJson(userId, email, metadata: signupMetadata),
        });
      }
      if (request.url.path == '/auth/v1/logout') {
        return jsonResponse(request, 204, null);
      }
      if (isProfilesSelect(request)) {
        final answer = profiles();
        if (answer is int) {
          return jsonResponse(request, answer, {'message': 'unavailable'});
        }
        return jsonResponse(request, 200, answer);
      }
      if (isProfilesUpsert(request)) return jsonResponse(request, 201, null);
      return jsonResponse(request, 500, {'message': 'unexpected'});
    };
  }

  Future<AuthNotifier> signedIn() async {
    final auth = AuthNotifier();
    await auth.initialize();
    await auth.login(email, 'Password!1');
    await settle();
    return auth;
  }

  test('a failed refresh keeps the profile the patient already had', () async {
    serve(() => [completeRow]);
    final auth = await signedIn();
    expect(auth.currentUser!.isProfileComplete, isTrue);

    serve(() => 500);
    await auth.refreshProfile();

    expect(auth.currentUser, isNotNull);
    expect(
      auth.currentUser!.isProfileComplete,
      isTrue,
      reason: 'a failed read says nothing about whether setup was done',
    );
    expect(auth.currentUser!.name, 'Asha R');
    expect(backend.requestsTo('POST', '/rest/v1/profiles'), isEmpty);

    await auth.signOut();
    auth.dispose();
  });

  test('a_failed_profile_read_never_seeds_the_row_from_metadata', () async {
    serve(() => 500);
    final auth = await signedIn();

    expect(auth.currentUser, isNotNull, reason: 'still a signed-in patient');
    expect(
      backend.requestsTo('POST', '/rest/v1/profiles'),
      isEmpty,
      reason: 'seeding could overwrite edits made since sign-up',
    );

    await auth.signOut();
    auth.dispose();
  });

  test('offline launch remembers that setup was finished', () async {
    // Signed in once with the profile readable...
    serve(() => [completeRow]);
    final first = await signedIn();
    expect(first.currentUser!.isProfileComplete, isTrue);
    await first.signOut();
    first.dispose();

    // ...then the profile cannot be read at all.
    serve(() => 500);
    final second = await signedIn();

    expect(
      second.currentUser!.isProfileComplete,
      isTrue,
      reason: 'a finished patient must not be sent back to setup',
    );
    await second.signOut();
    second.dispose();
  });

  test('an empty signup profile keeps the confirmed patient details', () async {
    serve(
      () => [
        {'full_name': null, 'city': null, 'phone': null, 'date_of_birth': null},
      ],
      signupMetadata: {
        'full_name': 'Asha R',
        'phone': '9999999999',
        'date_of_birth': '1990-04-02',
      },
    );
    final auth = await signedIn();

    expect(auth.currentUser!.name, 'Asha R');
    expect(auth.currentUser!.phone, '9999999999');
    expect(auth.currentUser!.dateOfBirth, DateTime(1990, 4, 2));
    expect(auth.currentUser!.isProfileComplete, isFalse);
    expect(backend.requestsTo('POST', '/rest/v1/profiles'), isEmpty);

    await auth.signOut();
    auth.dispose();
  });

  test('a read that succeeds with no row still seeds it', () async {
    serve(() => <Object>[]);
    final auth = await signedIn();

    expect(backend.requestsTo('POST', '/rest/v1/profiles'), isNotEmpty);
    expect(auth.currentUser!.isProfileComplete, isFalse);

    await auth.signOut();
    auth.dispose();
  });
}
