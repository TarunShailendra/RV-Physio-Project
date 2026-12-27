import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:telerehab_app/core/widgets/app_bottom_navigation.dart';
import 'package:telerehab_app/core/widgets/patient_slider.dart';
import 'package:telerehab_app/l10n/app_localizations.dart';

void main() {
  testWidgets('a stationary minimum tap answers an untouched slider once', (
    tester,
  ) async {
    final answers = <int>[];
    final haptics = <Object?>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    try {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: PatientSlider(
                  min: 0,
                  max: 10,
                  value: 0,
                  isAnswered: false,
                  onChanged: answers.add,
                ),
              ),
            ),
          ),
        ),
      );

      final track = tester.getRect(find.byType(Slider));
      await tester.tapAt(track.centerLeft + const Offset(24, 0));

      expect(answers, [0]);
      expect(haptics, ['HapticFeedbackType.selectionClick']);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('navigation fits large Kannada labels and keeps its routes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(
          path: '/dashboard',
          builder: (context, state) =>
              const Scaffold(bottomNavigationBar: AppBottomNavigation()),
        ),
        GoRoute(
          path: '/bladder-diary',
          builder: (context, state) =>
              const Scaffold(body: Text('Diary route')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        locale: const Locale('kn'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(AppBottomNavigation)),
    )!;
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.text(l10n.diary)).dy,
      greaterThan(tester.getTopLeft(find.text(l10n.navHome)).dy),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text(l10n.navHome)),
    );
    await gesture.moveTo(tester.getCenter(find.text(l10n.diary)));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Diary route'), findsOneWidget);
  });
}
