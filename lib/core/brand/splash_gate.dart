import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_constants.dart';
import '../theme/patient_colors.dart';
import 'rv_physio_logo.dart';

/// Plays the opening animation each time the app starts, and shows the app
/// once both the animation and [start] have finished.
///
/// [start] runs behind the animation, so restoring the session costs the
/// patient no extra waiting unless it takes longer than the animation does.
class SplashGate extends StatefulWidget {
  const SplashGate({required this.start, super.key});

  /// Prepares the app and returns it.
  final Future<Widget> Function() start;

  /// The flower opening and the name appearing.
  static const Duration introDuration = Duration(milliseconds: 2400);

  /// The splash fading away to the app.
  static const Duration exitDuration = Duration(milliseconds: 350);

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: SplashGate.introDuration,
  );
  late final AnimationController _exit = AnimationController(
    vsync: this,
    duration: SplashGate.exitDuration,
  );

  Widget? _app;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    // A failed start is left uncaught on purpose: it reaches the crash
    // reporting hook, as it did when main() awaited these steps itself.
    late final Widget app;
    await Future.wait([
      widget.start().then((value) => app = value),
      _playIntro(),
    ]);
    if (!mounted) return;
    setState(() => _app = app);
    // Let the app lay out its first frame before uncovering it.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _exit.forward();
    if (!mounted) return;
    setState(() => _finished = true);
  }

  Future<void> _playIntro() async {
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (reduceMotion) {
      // The finished logo, held still.
      _intro.value = 1;
      await Future<void>.delayed(const Duration(milliseconds: 800));
      return;
    }
    await _intro.forward();
  }

  @override
  void dispose() {
    _intro.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = _app;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (app != null) KeyedSubtree(key: const ValueKey('app'), child: app),
          if (!_finished)
            FadeTransition(
              key: const ValueKey('splash'),
              opacity: ReverseAnimation(_exit),
              child: _Splash(intro: _intro),
            ),
        ],
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.intro});

  final Animation<double> intro;

  static const double _logoSize = 190;

  static double _part(double t, double begin, double end, Curve curve) =>
      Interval(begin, end, curve: curve).transform(t);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: PatientColors.forest,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Semantics(
        label: AppConstants.appName,
        container: true,
        excludeSemantics: true,
        child: ColoredBox(
          color: PatientColors.forest,
          child: AnimatedBuilder(
            animation: intro,
            builder: (context, _) {
              final t = intro.value;
              final bloom = _part(t, 0.04, 0.6, Curves.linear);
              final turn = _part(t, 0.04, 0.66, Curves.easeOutCubic);
              // One squeeze and release, like the exercise itself.
              final squeeze = _part(t, 0.64, 0.9, Curves.easeInOut);
              final name = _part(t, 0.56, 0.8, Curves.easeOutCubic);
              return Stack(
                alignment: Alignment.center,
                children: [
                  // Dead centre, where the native launch screen puts its dot.
                  CustomPaint(
                    size: const Size.square(_logoSize),
                    painter: RvPhysioLogoPainter(
                      petals: petalsOnDark,
                      bloom: bloom,
                      turn: -math.pi / 4 * (1 - turn),
                      scale: 1 - 0.12 * math.sin(math.pi * squeeze),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(0, _logoSize / 2 + 44 + 14 * (1 - name)),
                    child: Opacity(
                      opacity: name,
                      child: const Text(
                        AppConstants.appName,
                        maxLines: 1,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
