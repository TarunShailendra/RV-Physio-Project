import 'package:flutter/material.dart';

/// Shared colors for the patient interface.
abstract final class PatientColors {
  static const page = Color(0xFFF6F8F5);
  static const ink = Color(0xFF172920);
  static const muted = Color(0xFF53665B);
  static const border = Color(0xFFDCE5DE);
  static const error = Color(0xFFB3261E);
  static const forest = Color(0xFF143E32);
  static const teal = Color(0xFF26745B);
  static const mint = Color(0xFFDAF3E3);
  static const progressTrack = Color(0xFF45695A);
  static const progressFill = Color(0xFF9EE0BF);

  /// The one warm colour, kept for celebrating finished work. Buttons and
  /// everything else stay green, which is what makes this stand out.
  static const coral = Color(0xFFE8694F);
}

/// Colors for content that sits directly on the current theme's surfaces.
/// The forest hero cards use the fixed colors above as a separate contrast pair.
class PatientPalette {
  const PatientPalette({
    required this.page,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.border,
    required this.accent,
    required this.onAccent,
    required this.teal,
    required this.tint,
    required this.error,
    required this.warning,
    required this.celebration,
  });

  final Color page;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color border;
  final Color accent;
  final Color onAccent;
  final Color teal;
  final Color tint;
  final Color error;
  final Color warning;

  /// Background of the finished-day card, behind [PatientColors.coral].
  final Color celebration;

  static const light = PatientPalette(
    page: PatientColors.page,
    surface: Colors.white,
    ink: PatientColors.ink,
    muted: PatientColors.muted,
    border: PatientColors.border,
    accent: PatientColors.forest,
    onAccent: Colors.white,
    teal: PatientColors.teal,
    tint: PatientColors.mint,
    error: PatientColors.error,
    warning: Color(0xFF9A4B28),
    celebration: Color(0xFFFCE9E3),
  );

  static const dark = PatientPalette(
    page: Color(0xFF111B17),
    surface: Color(0xFF1D2B24),
    ink: Color(0xFFECF4EE),
    muted: Color(0xFFB0C4B6),
    border: Color(0xFF475D51),
    accent: Color(0xFFACE3C1),
    onAccent: Color(0xFF10291D),
    teal: Color(0xFF8BD3AE),
    tint: Color(0xFF294638),
    error: Color(0xFFFFB4AB),
    warning: Color(0xFFFFBB95),
    celebration: Color(0xFF45291F),
  );

  static PatientPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
