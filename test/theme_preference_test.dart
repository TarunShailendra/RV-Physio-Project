import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:telerehab_app/app.dart';
import 'package:telerehab_app/core/theme/patient_colors.dart';
import 'package:telerehab_app/core/theme/theme_preference.dart';
import 'package:telerehab_app/features/auth/screens/login_screen.dart';
import 'package:telerehab_app/features/auth/screens/signup_screen.dart';
import 'package:telerehab_app/main.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:1',
      anonKey: 'test-anon-key',
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
        autoRefreshToken: false,
      ),
    );
  });

  test(
    'appearance persists and an unknown saved value follows the device',
    () async {
      SharedPreferences.setMockInitialValues({'app_theme_mode': 'unknown'});
      final preference = ThemePreference();
      addTearDown(preference.dispose);
      await preference.load();
      expect(preference.mode, ThemeMode.system);

      for (final mode in ThemeMode.values) {
        await preference.setMode(mode);
        final restored = ThemePreference();
        addTearDown(restored.dispose);
        await restored.load();
        expect(restored.mode, mode);
      }
    },
  );

  testWidgets(
    'device and app appearance changes keep the current route and form',
    (tester) async {
      final platform = tester.binding.platformDispatcher;
      platform.platformBrightnessTestValue = Brightness.dark;
      addTearDown(platform.clearPlatformBrightnessTestValue);
      final appearance = ThemePreference();
      await tester.pumpWidget(
        AppProviders(themePreference: appearance, child: const TelerehabApp()),
      );
      await tester.pumpAndSettle();
      final login = tester.element(find.byType(LoginScreen));
      expect(Theme.of(login).brightness, Brightness.dark);
      expect(Theme.of(login).scaffoldBackgroundColor, PatientPalette.dark.page);

      GoRouter.of(login).go('/signup');
      await tester.pumpAndSettle();
      final signup = find.byType(SignupScreen);
      final name = find.byType(TextFormField).first;
      await tester.enterText(name, 'Test Patient');

      await appearance.setMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(signup)).brightness, Brightness.light);
      expect(find.text('Test Patient'), findsOneWidget);

      await appearance.setMode(ThemeMode.system);
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(signup)).brightness, Brightness.dark);

      platform.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(signup)).brightness, Brightness.light);
      await appearance.setMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(signup)).brightness, Brightness.dark);
      expect(find.text('Test Patient'), findsOneWidget);
    },
  );

  test('both palettes keep text and controls distinguishable', () {
    double contrast(Color a, Color b) {
      final first = a.computeLuminance();
      final second = b.computeLuminance();
      return first > second
          ? (first + 0.05) / (second + 0.05)
          : (second + 0.05) / (first + 0.05);
    }

    for (final palette in [PatientPalette.light, PatientPalette.dark]) {
      expect(contrast(palette.ink, palette.page), greaterThanOrEqualTo(4.5));
      expect(
        contrast(palette.muted, palette.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(palette.error, palette.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(palette.onAccent, palette.accent),
        greaterThanOrEqualTo(4.5),
      );
      expect(contrast(palette.ink, palette.tint), greaterThanOrEqualTo(4.5));
      expect(
        contrast(palette.ink, palette.celebration),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
}
