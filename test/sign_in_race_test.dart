import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:telerehab_app/features/auth/auth_notifier.dart';

import 'support/fake_supabase.dart';

/// Signing out while the previous patient's sign-in was still loading, then
/// signing in as someone else on the same device.
///
/// The in-flight sign-in load was never cleared on sign-out, so the second
/// patient joined the first one's load instead of getting their own; and a
/// profile read started for the first patient could land after the second
/// had signed in and replace them, because the only check was that somebody
/// was signed in.
void main() {
  late FakeSupabaseBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  setUp(() => backend.reset());

  const idA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
  const idB = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
  const emailA = 'asha@example.com';
  const emailB = 'bina@example.com';

  Map<String, dynamic> rowFor(String name) => {
    'full_name': name,
    'city': 'Bengaluru',
    'date_of_birth': '1990-04-02',
    'phone': '9999999999',
    'email': '${name.toLowerCase()}@example.com',
  };

  /// [holdA] keeps A's profile reads unanswered until it completes.
  void serve({Future<void>? holdA}) {
    backend.handler = (request) async {
      if (isPasswordSignIn(request, emailA)) {
        return jsonResponse(request, 200, sessionJson(idA, emailA));
      }
      if (isPasswordSignIn(request, emailB)) {
        return jsonResponse(request, 200, sessionJson(idB, emailB));
      }
      if (request.url.path == '/auth/v1/logout') {
        return jsonResponse(request, 204, null);
      }
      if (isProfilesSelect(request)) {
        final forA = request.url.query.contains(idA);
        if (forA && holdA != null) await holdA;
        return jsonResponse(request, 200, [rowFor(forA ? 'Asha' : 'Bina')]);
      }
      return jsonResponse(request, 500, {'message': 'unexpected'});
    };
  }

  test('the next patient gets their own sign-in load', () async {
    serve();
    final gates = <Completer<void>>[];
    final auth = AuthNotifier(
      onSignedIn: [
        () {
          final gate = Completer<void>();
          gates.add(gate);
          return gate.future;
        },
      ],
    );
    await auth.initialize();

    final loginA = auth.login(emailA, 'Password!1');
    await settle();
    expect(gates, hasLength(1), reason: "A's load is in flight");

    await auth.signOut();
    final loginB = auth.login(emailB, 'Password!1');
    await settle();

    expect(
      gates,
      hasLength(2),
      reason: "B must not join the load that was started for A",
    );

    for (final gate in gates) {
      gate.complete();
    }
    await loginA;
    await loginB;
    await settle();
    expect(auth.currentUser!.id, idB);

    await auth.signOut();
    auth.dispose();
  });

  test('a_late_profile_read_for_the_previous_patient_is_dropped', () async {
    final releaseA = Completer<void>();
    serve(holdA: releaseA.future);
    final auth = AuthNotifier();
    await auth.initialize();

    final loginA = auth.login(emailA, 'Password!1');
    await settle();

    await auth.signOut();
    await auth.login(emailB, 'Password!1');
    await settle();
    expect(auth.currentUser!.id, idB);

    // A's reads come back only now.
    releaseA.complete();
    await loginA;
    await settle();

    expect(
      auth.currentUser?.id,
      idB,
      reason: "A's profile must not replace the patient now signed in",
    );
    expect(auth.currentUser!.name, 'Bina');

    await auth.signOut();
    auth.dispose();
  });
}
