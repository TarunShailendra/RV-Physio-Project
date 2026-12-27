import 'package:flutter/material.dart';

import 'patient_colors.dart';

class AppTheme {
  static final lightTheme = _build(Brightness.light, PatientPalette.light);
  static final darkTheme = _build(Brightness.dark, PatientPalette.dark);

  static ThemeData _build(Brightness brightness, PatientPalette palette) {
    final outline = OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide(color: palette.border),
    );
    const buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    );
    const buttonText = TextStyle(
      inherit: false,
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );
    final colors = ColorScheme.fromSeed(
      seedColor: PatientColors.forest,
      brightness: brightness,
      primary: palette.accent,
      onPrimary: palette.onAccent,
      error: palette.error,
      primaryContainer: palette.tint,
      onPrimaryContainer: palette.accent,
      surface: palette.surface,
      onSurface: palette.ink,
      onSurfaceVariant: palette.muted,
      outlineVariant: palette.border,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: palette.page,
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          color: palette.ink,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: palette.ink,
        ),
        bodyMedium: TextStyle(fontSize: 14, color: palette.ink),
        bodySmall: TextStyle(fontSize: 12, color: palette.muted),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.page,
        foregroundColor: palette.ink,
        surfaceTintColor: palette.page,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: palette.ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(18)),
          side: BorderSide(color: palette.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: buttonShape,
          textStyle: buttonText,
          side: BorderSide(color: palette.border),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: palette.onAccent,
          elevation: 0,
          minimumSize: const Size(48, 48),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surface,
        border: outline,
        enabledBorder: outline,
        focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: palette.accent, width: 2),
        ),
        labelStyle: TextStyle(color: palette.muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
    );
  }
}
