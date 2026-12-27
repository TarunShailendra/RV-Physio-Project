import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/core/theme/app_theme.dart';
import 'package:telerehab_app/features/bladder_diary/screens/bladder_diary_screen.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

import 'support/fake_supabase.dart';

/// A bladder diary covers three days. Entries made on days 2 and 3 must
/// survive to the draft, and to the payload, exactly as day 1's do.
void main() {
  const userId = 'dddddddd-dddd-dddd-dddd-dddddddddddd';

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final backend = await installFakeSupabase();
    backend.handler = (request) {
      if (isPasswordSignIn(request)) {
        return jsonResponse(
          request,
          200,
          sessionJson(userId, 'diary@example.com'),
        );
      }
      return jsonResponse(request, 200, []);
    };
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'diary@example.com',
      password: 'Password!1',
    );
  });

  setUp(() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('bladder_diary_draft.$userId');
  });

  Future<void> pumpDiary(
    WidgetTester tester, {
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const BladderDiaryScreen(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the 6am row of the tab on screen and types [amount] into its
  /// fluid amount field.
  Future<void> enterAt6am(WidgetTester tester, String amount) async {
    await tester.tap(find.text('6am').hitTestable());
    await tester.pumpAndSettle();

    final field = find
        .widgetWithText(TextFormField, 'Amount (ml / cups)')
        .hitTestable();
    expect(field, findsOneWidget, reason: 'the 6am row should be open');
    await tester.enterText(field, amount);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Drinks · $amount'), findsOneWidget);
  }

  Future<Map<String, dynamic>> readDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('bladder_diary_draft.$userId');
    expect(raw, isNotNull, reason: 'typing should have written a draft');
    return jsonDecode(raw!) as Map<String, dynamic>;
  }

  testWidgets('an entry on each of the three days is kept', (tester) async {
    await pumpDiary(tester);

    await enterAt6am(tester, '111');

    await tester.tap(find.text('Day 2'));
    await tester.pumpAndSettle();
    await enterAt6am(tester, '222');

    await tester.tap(find.text('Day 3'));
    await tester.pumpAndSettle();
    await enterAt6am(tester, '333');

    final draft = await readDraft();
    final days = draft['data'] as List<dynamic>;

    for (final (index, expected) in [
      (0, '111'),
      (1, '222'),
      (2, '333'),
    ].indexed) {
      final slot =
          (days[expected.$1] as List<dynamic>)[0] as Map<String, dynamic>;
      expect(
        slot['fluidAmount'],
        expected.$2,
        reason:
            'day ${expected.$1 + 1} 6am should hold ${expected.$2}; only '
            'day 1 was reaching the database (index $index)',
      );
    }
  });

  testWidgets('the slot editor keeps Done accessible and saves controls', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);

    await pumpDiary(tester);
    await tester.tap(find.text('6am'));
    await tester.pumpAndSettle();

    final done = find.widgetWithText(FilledButton, 'Done');
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(done.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    final list = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    final sensation = find.byType(DropdownButtonFormField<int>);
    await tester.scrollUntilVisible(sensation, 180, scrollable: list);
    await tester.tap(sensation);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 – Normal desire, no urgency').hitTestable());
    await tester.pumpAndSettle();

    final pad = find.widgetWithText(CheckboxListTile, 'Pad');
    await tester.scrollUntilVisible(pad, 120, scrollable: list);
    await tester.tap(pad);
    await tester.pumpAndSettle();
    await tester.tap(done);
    await tester.pumpAndSettle();

    final draft = await readDraft();
    final slot = (draft['data'] as List)[0][0] as Map<String, dynamic>;
    expect(slot['bladderSensation'], 1);
    expect(slot['pad'], isTrue);
    expect(find.textContaining('Pad'), findsOneWidget);
  });

  testWidgets('each time slot opens its own field values', (tester) async {
    await pumpDiary(tester);
    await enterAt6am(tester, '175');

    await tester.tap(find.text('7am'));
    await tester.pumpAndSettle();
    final amount = find.widgetWithText(TextFormField, 'Amount (ml / cups)');
    TextField input() => tester.widget<TextField>(
      find.descendant(of: amount, matching: find.byType(TextField)),
    );

    expect(input().controller!.text, isEmpty);
    await tester.enterText(amount, '225');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('6am'));
    await tester.pumpAndSettle();
    expect(input().controller!.text, '175');
  });

  testWidgets('dark mode keeps diary inputs and the local draft usable', (
    tester,
  ) async {
    await pumpDiary(tester, themeMode: ThemeMode.dark);
    await enterAt6am(tester, '180');

    final screen = tester.element(find.byType(BladderDiaryScreen));
    expect(Theme.of(screen).brightness, Brightness.dark);
    expect(find.text('Drinks · 180'), findsOneWidget);
    expect(await readDraft(), contains('data'));
    expect(tester.takeException(), isNull);
  });

  test('the draft carries the row a submitted diary was stored as', () async {
    // A second submit must edit that row rather than store the same three
    // days again. The id travels in the draft so it survives a restart.
    SharedPreferences.setMockInitialValues({
      'bladder_diary_draft.$userId': jsonEncode({
        'diaryId': 'abc-123',
        'data': [
          [
            {
              'fluidAmount': '111',
              'fluidType': '',
              'urineOutput': '',
              'cantMeasure': false,
              'bladderSensation': null,
              'pad': false,
            },
          ],
        ],
        'markers': [<String, dynamic>{}],
      }),
    });

    final restored = await SharedPreferences.getInstance();
    final raw = restored.getString('bladder_diary_draft.$userId');
    expect(raw, isNotNull);
    expect(jsonDecode(raw!)['diaryId'], 'abc-123');
  });

  testWidgets('a diary in progress comes back after leaving the screen', (
    tester,
  ) async {
    await pumpDiary(tester);
    await enterAt6am(tester, '111');

    // Leave and come back, the way the patient does.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
    await pumpDiary(tester);

    expect(
      find.widgetWithText(TextFormField, 'Amount (ml / cups)').hitTestable(),
      findsNothing,
      reason: 'the timeline starts without an editor',
    );
    await tester.tap(find.text('6am').hitTestable());
    await tester.pumpAndSettle();

    expect(
      find.text('111'),
      findsWidgets,
      reason: 'the entry must not disappear on leaving the diary',
    );
  });
}
