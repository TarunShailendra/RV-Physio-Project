import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telerehab_app/core/brand/splash_gate.dart';

/// The opening animation: it always plays through, it waits for a slow start,
/// and it gets out of the way without rebuilding the app beneath it.
void main() {
  const app = MaterialApp(home: Scaffold(body: Text('The app')));
  final splash = find.byKey(const ValueKey('splash'));

  /// Comfortably past the app's first frame and the exit fade, in the small
  /// steps a phone would take.
  Future<void> leaveSplash(WidgetTester tester) async {
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the animation plays through even when the app is ready', (
    tester,
  ) async {
    await tester.pumpWidget(SplashGate(start: () async => app));
    await tester.pump(SplashGate.introDuration ~/ 2);

    expect(splash, findsOneWidget);
    expect(find.text('The app'), findsNothing);

    await tester.pump(SplashGate.introDuration);
    await leaveSplash(tester);

    expect(splash, findsNothing);
    expect(find.text('The app'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the finished logo stays up while a slow start completes', (
    tester,
  ) async {
    final ready = Completer<Widget>();
    await tester.pumpWidget(SplashGate(start: () => ready.future));
    await tester.pump(SplashGate.introDuration);
    await tester.pump(const Duration(seconds: 5));

    expect(find.text('RV Physio'), findsOneWidget);
    expect(find.text('The app'), findsNothing);

    ready.complete(app);
    await leaveSplash(tester);

    expect(splash, findsNothing);
    expect(find.text('The app'), findsOneWidget);
  });

  testWidgets('removing the splash keeps the state of the app', (tester) async {
    await tester.pumpWidget(
      SplashGate(
        start: () async => const MaterialApp(
          home: Scaffold(body: Center(child: TextField())),
        ),
      ),
    );
    await tester.pump(SplashGate.introDuration);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    final before = tester.state(find.byType(EditableText));

    await leaveSplash(tester);

    expect(splash, findsNothing);
    expect(tester.state(find.byType(EditableText)), same(before));
  });

  testWidgets('with reduced motion the logo is shown finished, briefly', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(SplashGate(start: () async => app));

    expect(find.text('RV Physio'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 800));
    await leaveSplash(tester);

    expect(splash, findsNothing);
    expect(find.text('The app'), findsOneWidget);
  });
}
