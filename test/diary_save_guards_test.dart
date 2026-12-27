import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/features/bladder_diary/screens/bladder_diary_screen.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_supabase.dart';

/// The bladder diary's submit and load, against a signed-in patient.
///
/// - Submit had no in-flight guard: a double tap, or Retry while a save was
///   pending, inserted the diary twice.
/// - An update that matched no row (the diary was deleted) reported success.
/// - Retry could run after the screen was gone, and threw.
/// - "Can't measure" cleared the model but not the field showing it.
/// - The server copy, arriving late, overwrote what the patient was typing;
///   then, once that was stopped, typing first dropped the server copy and
///   submit stored a second, partial diary.
void main() {
  late FakeSupabaseBackend backend;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    backend = await installFakeSupabase();
  });

  const userId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
  const email = 'asha@example.com';
  const path = '/rest/v1/bladder_diaries';

  /// How the diary table answers. Each defaults to a working backend with no
  /// stored diary.
  FutureOr<http.Response> Function(http.Request)? onLoad;
  FutureOr<http.Response> Function(http.Request)? onInsert;
  FutureOr<http.Response> Function(http.Request)? onUpdate;

  void serve() {
    backend.handler = (request) async {
      if (isPasswordSignIn(request, email)) {
        return jsonResponse(request, 200, sessionJson(userId, email));
      }
      if (request.url.path == path) {
        switch (request.method) {
          case 'GET':
            return await (onLoad ?? (r) => jsonResponse(r, 200, []))(request);
          case 'POST':
            return await (onInsert ??
                (r) => jsonResponse(r, 201, {'id': 'new-diary'}))(request);
          case 'PATCH':
            return await (onUpdate ?? (r) => jsonResponse(r, 200, []))(request);
        }
      }
      return jsonResponse(request, 500, {'message': 'unexpected'});
    };
  }

  setUp(() async {
    backend.reset();
    onLoad = null;
    onInsert = null;
    onUpdate = null;
    serve();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('bladder_diary_draft.$userId');
    if (Supabase.instance.client.auth.currentUser == null) {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: 'Password!1',
      );
    }
    backend.requests.clear();
  });

  Future<void> writeDraft(Map<String, dynamic> draft) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('bladder_diary_draft.$userId', jsonEncode(draft));
  }

  Future<Map<String, dynamic>> readDraft() async {
    final prefs = await SharedPreferences.getInstance();
    return jsonDecode(prefs.getString('bladder_diary_draft.$userId')!)
        as Map<String, dynamic>;
  }

  /// A draft holding one 6am drink on day 1, saved as [diaryId].
  Map<String, dynamic> draftWith({String? diaryId, String amount = '250'}) => {
    'diaryId': diaryId,
    'data': [
      [
        {
          'fluidAmount': amount,
          'fluidType': 'water',
          'urineOutput': '',
          'cantMeasure': false,
          'bladderSensation': null,
          'pad': false,
        },
      ],
    ],
    'markers': [],
  };

  /// The diary behind a button, so a test can leave it.
  Future<void> pumpDiary(WidgetTester tester, {bool settle = true}) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const BladderDiaryScreen(),
                ),
              ),
              child: const Text('open diary'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open diary'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  Finder submitButton() =>
      find.widgetWithText(ElevatedButton, 'Submit 3-Day Diary');

  List<http.Request> inserts() => backend.requestsTo('POST', path);
  List<http.Request> updates() => backend.requestsTo('PATCH', path);

  Future<void> open6am(WidgetTester tester) async {
    await tester.tap(find.text('6am').hitTestable());
    await tester.pumpAndSettle();
  }

  Finder field(String label) =>
      find.widgetWithText(TextFormField, label).hitTestable();

  TextField textFieldOf(WidgetTester tester, String label) =>
      tester.widget<TextField>(
        find.descendant(
          of: find.widgetWithText(TextFormField, label),
          matching: find.byType(TextField),
        ),
      );

  group('submit', () {
    testWidgets('a double tap stores the diary once', (tester) async {
      await writeDraft(draftWith());
      final gate = Completer<void>();
      onInsert = (request) async {
        await gate.future;
        return jsonResponse(request, 201, {'id': 'new-diary'});
      };
      await pumpDiary(tester);

      await tester.tap(submitButton());
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(submitButton()).onPressed,
        isNull,
        reason: 'the button is disabled while saving',
      );
      await tester.tap(submitButton(), warnIfMissed: false);
      await tester.pump();

      gate.complete();
      await tester.pumpAndSettle();

      expect(inserts(), hasLength(1));
      expect(find.text('Diary Submitted'), findsOneWidget);
    });

    testWidgets('the button comes back after a failed save', (tester) async {
      await writeDraft(draftWith());
      onInsert = (request) => jsonResponse(request, 500, {'message': 'down'});
      await pumpDiary(tester);

      await tester.tap(submitButton());
      await tester.pumpAndSettle();

      expect(inserts(), hasLength(1));
      expect(
        tester.widget<ElevatedButton>(submitButton()).onPressed,
        isNotNull,
      );
    });

    testWidgets('Retry after leaving the diary does nothing, and does not '
        'throw', (tester) async {
      await writeDraft(draftWith());
      onInsert = (request) => jsonResponse(request, 500, {'message': 'down'});
      await pumpDiary(tester);

      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(BladderDiaryScreen), findsNothing);

      final retry = find.text('Retry');
      if (retry.evaluate().isNotEmpty) {
        await tester.tap(retry);
        await tester.pumpAndSettle();
      }

      expect(tester.takeException(), isNull);
      expect(inserts(), hasLength(1), reason: 'no save from a closed screen');
    });
  });

  group('updating a diary already submitted', () {
    testWidgets('updates the row it was saved as', (tester) async {
      await writeDraft(draftWith(diaryId: 'old-diary'));
      onUpdate = (request) => jsonResponse(request, 200, [
        {'id': 'old-diary'},
      ]);
      await pumpDiary(tester);

      await tester.tap(submitButton());
      await tester.pumpAndSettle();

      expect(updates(), hasLength(1));
      expect(updates().single.url.query, contains('old-diary'));
      expect(inserts(), isEmpty);
      expect(find.text('Diary Submitted'), findsOneWidget);
    });

    testWidgets('a row that no longer exists is saved anew, not reported '
        'saved', (tester) async {
      await writeDraft(draftWith(diaryId: 'deleted-diary'));
      // No row matched: PostgREST answers an empty list.
      onUpdate = (request) => jsonResponse(request, 200, []);
      await pumpDiary(tester);

      await tester.tap(submitButton());
      await tester.pumpAndSettle();

      expect(updates(), hasLength(1));
      expect(inserts(), hasLength(1), reason: 'the entries are not lost');
      final body = jsonDecode(inserts().single.body) as Map<String, dynamic>;
      expect(body['user_id'], userId);
      expect(find.text('Diary Submitted'), findsOneWidget);
      expect((await readDraft())['diaryId'], 'new-diary');
    });
  });

  group("Can't measure", () {
    testWidgets('ticking it empties the field showing the volume', (
      tester,
    ) async {
      await pumpDiary(tester);
      await open6am(tester);

      await tester.enterText(field('ml (or write LEAK)'), '200');
      await tester.pumpAndSettle();
      await tester.tap(find.text("Can't measure"));
      await tester.pumpAndSettle();

      final ticked = textFieldOf(tester, 'ml (or write LEAK)');
      expect(ticked.controller!.text, isEmpty);
      expect(ticked.enabled, isFalse);
      expect(
        ((await readDraft())['data'] as List)[0][0]['urineOutput'],
        isEmpty,
      );

      await tester.tap(find.text("Can't measure"));
      await tester.pumpAndSettle();

      final unticked = textFieldOf(tester, 'ml (or write LEAK)');
      expect(unticked.controller!.text, isEmpty, reason: 'no stale 200');
      expect(unticked.enabled, isNot(isFalse));

      await tester.enterText(field('ml (or write LEAK)'), '150');
      await tester.pumpAndSettle();
      expect(((await readDraft())['data'] as List)[0][0]['urineOutput'], '150');
    });
  });

  group('the server copy', () {
    testWidgets('the form waits for it, so typing cannot drop it', (
      tester,
    ) async {
      // Typing before it arrived used to discard the server copy and its id,
      // and submit then inserted a second, partial diary beside it.
      final gate = Completer<void>();
      onLoad = (request) async {
        await gate.future;
        return jsonResponse(request, 200, [
          {
            'id': 'server-diary',
            'diary': {
              'day1': {
                'time6am': {
                  'fluidAmount': '999',
                  'fluidType': 'tea',
                  'urineOutput': '',
                  'cantMeasure': false,
                  'bladderSensation': null,
                  'pad': false,
                },
              },
            },
          },
        ]);
      };
      onUpdate = (request) => jsonResponse(request, 200, [
        {'id': 'server-diary'},
      ]);
      await pumpDiary(tester, settle: false);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('6am').hitTestable(), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(
        tester.widget<ElevatedButton>(submitButton()).onPressed,
        isNull,
        reason: 'nothing to submit until the stored diary is known',
      );

      gate.complete();
      await tester.pumpAndSettle();
      await open6am(tester);
      expect(textFieldOf(tester, 'Amount (ml / cups)').controller!.text, '999');

      await tester.enterText(field('Amount (ml / cups)'), '111');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(submitButton());
      await tester.pumpAndSettle();

      expect(inserts(), isEmpty, reason: 'no second copy of the diary');
      expect(updates(), hasLength(1));
      expect(updates().single.url.query, contains('server-diary'));
    });

    testWidgets('a failed load still opens the form', (tester) async {
      onLoad = (request) => jsonResponse(request, 500, {'message': 'down'});
      await pumpDiary(tester);

      expect(find.byType(CircularProgressIndicator), findsNothing);
      await open6am(tester);
      await tester.enterText(field('Amount (ml / cups)'), '111');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ElevatedButton>(submitButton()).onPressed,
        isNotNull,
      );
    });

    testWidgets('still fills an untouched form', (tester) async {
      onLoad = (request) => jsonResponse(request, 200, [
        {
          'id': 'server-diary',
          'diary': {
            'day1': {
              'time6am': {
                'fluidAmount': '999',
                'fluidType': 'tea',
                'urineOutput': '',
                'cantMeasure': false,
                'bladderSensation': null,
                'pad': false,
              },
            },
          },
        },
      ]);
      await pumpDiary(tester);
      await open6am(tester);

      expect(textFieldOf(tester, 'Amount (ml / cups)').controller!.text, '999');
      expect((await readDraft())['diaryId'], 'server-diary');
    });
  });
}
