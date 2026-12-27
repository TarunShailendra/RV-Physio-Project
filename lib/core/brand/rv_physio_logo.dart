import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/patient_colors.dart';

/// The RV Physio mark: a flower of eight petals, one for each week of the
/// programme. Drawn rather than shipped as an image, so it is sharp at every
/// size and the splash can open it petal by petal.
///
/// The Android launcher icon draws the same petals in
/// `android/app/src/main/res/drawable/ic_launcher_foreground.xml`.
class RvPhysioLogo extends StatelessWidget {
  const RvPhysioLogo({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: RvPhysioLogoPainter(
          petals: dark ? petalsOnDark : petalsOnLight,
        ),
      ),
    );
  }
}

/// The logo as a progress picture, for a forest card: one petal for each week
/// of the programme, filled once that week is complete.
///
/// Decorative. Whoever shows it says the same thing in words beside it.
class WeekFlower extends StatelessWidget {
  const WeekFlower({required this.weeksDone, required this.size, super.key});

  /// Whether each week is complete, week 1 first.
  final List<bool> weeksDone;

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: RvPhysioLogoPainter(
        petals: [
          for (final done in weeksDone)
            done ? PatientColors.mint : PatientColors.progressTrack,
        ],
      ),
    ),
  );
}

/// Petal colours for a light page, clockwise from the top.
const List<Color> petalsOnLight = [
  Color(0xFF143E32),
  Color(0xFF1B5443),
  Color(0xFF226A54),
  Color(0xFF26745B),
  Color(0xFF45957A),
  Color(0xFF6BB498),
  Color(0xFF95CFB6),
  Color(0xFFB4DFCA),
];

/// Petal colours for a dark page or the forest splash, clockwise from the top.
const List<Color> petalsOnDark = [
  Color(0xFFFFFFFF),
  Color(0xFFDAF3E3),
  Color(0xFFBCEBD2),
  Color(0xFF9EE0BF),
  Color(0xFF7CCFA8),
  Color(0xFF5DBB92),
  Color(0xFF4AA784),
  Color(0xFF3F9273),
];

class RvPhysioLogoPainter extends CustomPainter {
  const RvPhysioLogoPainter({
    required this.petals,
    this.bloom = 1,
    this.scale = 1,
    this.turn = 0,
  });

  final List<Color> petals;

  /// How far the flower has opened: 0 is a bud, 1 is all eight petals. The
  /// petals open one after another, clockwise from the top.
  final double bloom;

  /// Size of the whole flower, 1 being its normal size.
  final double scale;

  /// Rotation in radians.
  final double turn;

  /// How long after one petal the next starts, as a share of the time one
  /// petal takes.
  static const double _stagger = 0.35;

  // On a 200 x 200 canvas, pointing up from the centre.
  static final Path _petal = Path()
    ..moveTo(100, 82)
    ..cubicTo(79, 66, 80, 40, 100, 20)
    ..cubicTo(120, 40, 121, 66, 100, 82)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = true;
    canvas
      ..save()
      ..scale(size.width / 200, size.height / 200)
      ..translate(100, 100)
      ..rotate(turn)
      ..scale(scale);

    // The bud, matching the dot on the native launch screen.
    final bud = (1 - bloom * 2.5).clamp(0.0, 1.0);
    if (bud > 0) {
      canvas.drawCircle(Offset.zero, 7 * bud, paint..color = petals.first);
    }

    final span = 1 + _stagger * (petals.length - 1);
    for (var i = 0; i < petals.length; i++) {
      final t = (bloom * span - i * _stagger).clamp(0.0, 1.0);
      if (t == 0) continue;
      canvas
        ..save()
        ..rotate(i * 2 * math.pi / petals.length)
        ..scale(Curves.easeOutBack.transform(t))
        ..translate(-100, -100)
        ..drawPath(_petal, paint..color = petals[i])
        ..restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RvPhysioLogoPainter old) =>
      old.bloom != bloom ||
      old.scale != scale ||
      old.turn != turn ||
      old.petals != petals;
}
