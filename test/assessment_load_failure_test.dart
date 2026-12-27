import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/core/routing/redirect_policy.dart';
import 'package:telerehab_app/features/assessment/models/ipaq_model.dart';
import 'package:telerehab_app/features/assessment/notifiers/assessment_summary_notifier.dart';
import 'package:telerehab_app/features/exercise/exercise_notifier.dart';
import 'package:telerehab_app/features/exercise/protocol_adoption.dart';
import 'package:telerehab_app/features/exercise/protocols/protocol_lookup.dart';

import 'support/fake_exercise_log_store.dart';
import 'support/fake_supabase.dart';

/// AssessmentSummaryNotifier.checkCompletedAssessments when the reads fail, and
/// when the patient changes while they are in flight.
///
/// It marked the assessments loaded whatever happened, so an offline launch
/// told the route guard that a patient who had finished onboarding had no
/// ICIQ, and sent them back to fill it in again — a duplicate row. And a
/// sign-out while the reads were pending let them land after reset(), handing
/// the next patient on the device the previous one's results.
void main() {
  late FakeSupabaseBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  const idA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
  const idB = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
  const emailA = 'asha@example.com';
  const emailB = 'bina@example.com';

  const iciqRow = {
    'leak_frequency': 3,
    'leak_amount': 2,
    'life_interference': 7,
    'when_leaks': ['coughSneeze'],
  };
  const ipaqRow = {
    'sitting_hours': 6,
    'sitting_mins': 0,
    'walk_days': 5,
    'walk_hours': 0,
    'walk_mins': 30,
    'moderate_days': 0,
    'moderate_hours': 0,
    'moderate_mins': 0,
    'vigorous_days': 0,
    'vigorous_hours': 0,
    'vigorous_mins': 0,
  };

  bool isAssessmentRead(http.Request request) =>
      request.method == 'GET' &&
      (request.url.path == '/rest/v1/iciq_results' ||
          request.url.path == '/rest/v1/ipaq_results' ||
          request.url.path == '/rest/v1/iqol_results');

  /// Serves sign-in and sign-out, and hands assessment reads to [onRead].
  void serve(FutureOr<http.Response> Function(http.Request request) onRead) {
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
      if (isAssessmentRead(request)) return await onRead(request);
      return jsonResponse(request, 500, {'message': 'unexpected'});
    };
  }

  /// Answers ICIQ and IPAQ with a stored row each, IQOL with none.
  Future<http.Response> answerRows(http.Request request) async {
    final path = request.url.path;
    if (path.endsWith('iciq_results')) {
      return jsonResponse(request, 200, [iciqRow]);
    }
    if (path.endsWith('ipaq_results')) {
      return jsonResponse(request, 200, [ipaqRow]);
    }
    return jsonResponse(request, 200, []);
  }

  Future<http.Response> fail(http.Request request) async =>
      jsonResponse(request, 500, {'message': 'unreadable'});

  Future<void> signIn(String email) => Supabase.instance.client.auth
      .signInWithPassword(email: email, password: 'Password!1');

  setUp(() async {
    serve(answerRows);
    if (Supabase.instance.client.auth.currentUser != null) {
      await Supabase.instance.client.auth.signOut();
    }
    backend.reset();
    serve(answerRows);
  });

  String? guardFor(AssessmentSummaryNotifier summary) => resolveRedirect(
    path: '/dashboard',
    isSignedIn: true,
    hasCompletedProfile: true,
    assessmentsLoaded: summary.assessmentsLoaded,
    hasIciq: summary.iciq != null,
    hasIpaq: summary.ipaq != null,
    hasIqol: summary.iqol != null,
    isIqolAvailable: false,
  );

  test('a failed load is not reported as loaded', () async {
    serve(fail);
    await signIn(emailA);

    final summary = AssessmentSummaryNotifier();
    await summary.checkCompletedAssessments();

    expect(summary.assessmentsLoaded, isFalse);
    expect(summary.assessmentsLoadFailed, isTrue);
    expect(
      guardFor(summary),
      isNull,
      reason: 'an unreadable ICIQ is not a missing one: no redirect to /iciq',
    );
  });

  test('a failed load can be retried once the network is back', () async {
    serve(fail);
    await signIn(emailA);

    final summary = AssessmentSummaryNotifier();
    await summary.checkCompletedAssessments();
    expect(summary.assessmentsLoadFailed, isTrue);

    serve(answerRows);
    await summary.retryLoadIfFailed();

    expect(summary.assessmentsLoaded, isTrue);
    expect(summary.assessmentsLoadFailed, isFalse);
    expect(summary.iciq?.leakFrequency, 3);
    expect(summary.ipaq?.walkDays, 5);
    expect(summary.iqol, isNull);
  });

  test('retryLoadIfFailed does nothing after a good load', () async {
    await signIn(emailA);
    final summary = AssessmentSummaryNotifier();
    await summary.checkCompletedAssessments();
    final reads = backend.requests.where(isAssessmentRead).length;

    await summary.retryLoadIfFailed();

    expect(backend.requests.where(isAssessmentRead).length, reads);
  });

  test('a failed reload keeps results that were already loaded', () async {
    await signIn(emailA);
    final summary = AssessmentSummaryNotifier();
    await summary.checkCompletedAssessments();
    expect(summary.iciq, isNotNull);

    serve(fail);
    await summary.checkCompletedAssessments();

    expect(summary.iciq?.leakFrequency, 3, reason: 'not wiped by a blip');
    expect(summary.ipaq?.walkDays, 5);
    expect(summary.assessmentsLoaded, isTrue);
    expect(summary.assessmentsLoadFailed, isTrue);
    expect(guardFor(summary), isNull);
  });

  test('results landing after reset() are discarded', () async {
    final gate = Completer<void>();
    serve((request) async {
      await gate.future;
      return answerRows(request);
    });
    await signIn(emailA);

    final summary = AssessmentSummaryNotifier();
    final load = summary.checkCompletedAssessments();
    await settle();

    summary.reset();
    gate.complete();
    await load;

    expect(summary.iciq, isNull);
    expect(summary.ipaq, isNull);
    expect(summary.assessmentsLoaded, isFalse);
  });

  test(
    'an IPAQ save acknowledged after session reset cannot restore answers',
    () async {
      final handle = backend.handler!;
      final gate = Completer<void>();
      backend.handler = (request) async {
        if (request.method == 'POST' &&
            request.url.path == '/rest/v1/ipaq_results') {
          await gate.future;
          return jsonResponse(request, 201, null);
        }
        return handle(request);
      };
      await signIn(emailA);
      final summary = AssessmentSummaryNotifier();
      final save = summary.saveIpaq(const IPAQModel(walkDays: 5, walkMins: 30));
      await settle();

      summary.reset();
      gate.complete();
      expect(await save, AssessmentSaveResult.notSignedIn);
      expect(summary.ipaq, isNull);
    },
  );

  test("the next patient does not inherit the previous one's load", () async {
    final gate = Completer<void>();
    serve((request) async {
      await gate.future;
      return answerRows(request);
    });
    await signIn(emailA);

    final summary = AssessmentSummaryNotifier();
    final load = summary.checkCompletedAssessments();
    await settle();

    // Sign-out and the next sign-in, without the reset() the app would run.
    // The load must notice on its own that its patient has gone.
    await Supabase.instance.client.auth.signOut();
    await signIn(emailB);
    gate.complete();
    await load;

    expect(summary.iciq, isNull, reason: "A's ICIQ must not reach B");
    expect(summary.ipaq, isNull);
    expect(summary.assessmentsLoaded, isFalse);
  });

  test("a retry that works moves exercise onto the patient's protocol, "
      'with no screen open', () async {
    // An offline launch leaves the exercise notifier on the severe fallback.
    // Adoption used to happen only in the Exercise screen, so a retry that
    // worked elsewhere left the fallback in place — and isIqolAvailable
    // worked out from it — until that screen was next opened.
    serve(fail);
    await signIn(emailA);

    final summary = AssessmentSummaryNotifier();
    final exercise = ExerciseNotifier(
      videoLookup: (_, _) => null,
      store: FakeExerciseLogStore(),
    );
    final stop = adoptPatientProtocol(summary: summary, exercise: exercise);
    addTearDown(stop);

    await summary.checkCompletedAssessments();
    expect(summary.assessmentsLoadFailed, isTrue);
    expect(exercise.protocol.id, protocolFor().id, reason: 'the fallback');

    serve(answerRows);
    await summary.retryLoadIfFailed();

    final own = protocolFor(
      severityBand: summary.iciq!.severityBand,
      activity: summary.ipaq!.activityLevel,
    );
    expect(own.id, isNot(protocolFor().id), reason: 'a meaningful check');
    expect(exercise.protocol.id, own.id);
  });

  test('a partial load does not adopt a protocol worked out from half the '
      'answers', () async {
    serve((request) async {
      if (request.url.path.endsWith('ipaq_results')) return fail(request);
      return answerRows(request);
    });
    await signIn(emailA);

    final summary = AssessmentSummaryNotifier();
    final exercise = ExerciseNotifier(
      videoLookup: (_, _) => null,
      store: FakeExerciseLogStore(),
    );
    addTearDown(adoptPatientProtocol(summary: summary, exercise: exercise));

    await summary.checkCompletedAssessments();

    expect(summary.iciq, isNotNull);
    expect(summary.assessmentsLoaded, isFalse);
    expect(exercise.protocol.id, protocolFor().id);
  });
}
