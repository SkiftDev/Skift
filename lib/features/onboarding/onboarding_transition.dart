import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';

/// Keeps both screens in stable slots so neither loses its navigation state.
class OnboardingTransition extends StatefulWidget {
  const OnboardingTransition({
    super.key,
    required this.onboardingDone,
    required this.reduceMotion,
    required this.intro,
    required this.home,
  });

  final bool onboardingDone;
  final bool reduceMotion;
  final Widget intro;
  final Widget home;

  @override
  State<OnboardingTransition> createState() => _OnboardingTransitionState();
}

class _OnboardingTransitionState extends State<OnboardingTransition>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 920),
    value: widget.onboardingDone ? 1 : 0,
  )..addStatusListener((status) {
      if (_moving && status == AnimationStatus.completed) {
        setState(() => _moving = false);
      }
    });

  bool _moving = false;

  @override
  void didUpdateWidget(OnboardingTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.onboardingDone || widget.reduceMotion) {
      _moving = false;
      _motion.value = widget.onboardingDone ? 1 : 0;
    } else if (!oldWidget.onboardingDone) {
      _moving = true;
      _motion.reset();
      // Let Home lay out and paint behind the opaque intro before starting.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _moving) _motion.forward();
      });
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: _moving,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.onboardingDone)
            ScaleTransition(
              key: const ValueKey('home_layer'),
              alignment: Alignment.bottomCenter,
              scale: _motion
                  .drive(
                    CurveTween(
                      curve:
                          const Interval(0.12, 1, curve: Curves.easeInOutCubic),
                    ),
                  )
                  .drive(Tween(begin: 1.055, end: 1.0)),
              child: RepaintBoundary(child: widget.home),
            ),
          if (!widget.onboardingDone || _moving)
            ExcludeSemantics(
              key: const ValueKey('intro_layer'),
              excluding: _moving,
              child: TickerMode(
                enabled: !_moving,
                child: AnimatedBuilder(
                  animation: _motion,
                  child: RepaintBoundary(child: widget.intro),
                  builder: (context, child) {
                    final t = const Cubic(0.55, 0.04, 0.23, 1).transform(
                      _motion.value,
                    );
                    final wave = _Wave(t);
                    return ClipPath(
                      clipper: wave,
                      clipBehavior: _moving ? Clip.antiAlias : Clip.none,
                      child: CustomPaint(
                        foregroundPainter: _moving ? _Ribbon(wave) : null,
                        child: FractionalTranslation(
                          translation: Offset(0, -0.09 * t),
                          child: child,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// The crest starts under the finish button, then rolls toward the left.
// All offsets vanish at both ends so the mask also fits wide screens.
class _Wave extends CustomClipper<Path> {
  const _Wave(this.t);
  final double t;

  Path edge(Size size, double layer) {
    final w = size.width;
    final y = size.height * (1 - t);
    final a = math.min(w * 0.23, size.height * 0.14) * math.sin(math.pi * t);
    final crest = w * (0.52 - 0.29 * t + 0.09 * layer);
    final peak = y - a * (0.82 + 0.56 * layer);
    final right = y + a * (0.48 - 0.91 * layer);
    return Path()
      ..moveTo(0, y - a * (0.14 + layer))
      ..cubicTo(
        crest * 0.36,
        y - a * (0.14 + layer),
        crest * 0.48,
        peak,
        crest,
        peak,
      )
      ..cubicTo(crest + w * 0.22, peak, w * 0.76, right, w, right);
  }

  @override
  Path getClip(Size size) => edge(size, 0)
    ..lineTo(size.width, 0)
    ..lineTo(0, 0)
    ..close();

  @override
  bool shouldReclip(_Wave oldClipper) => oldClipper.t != t;
}

class _Ribbon extends CustomPainter {
  const _Ribbon(this.wave);
  final _Wave wave;

  @override
  void paint(Canvas canvas, Size size) {
    if (wave.t <= 0 || wave.t >= 1) return;
    final bounds = Offset.zero & size;
    // The clip supplies the lower edge of both overlapping folds.
    void fold(double layer, List<Color> colors) {
      final path = wave.edge(size, layer)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            colors: colors,
            stops: [0, 0.28 + 0.44 * wave.t, 1],
          ).createShader(bounds),
      );
    }

    fold(1, const [
      Color(0xFFB89A71),
      SkiftPalette.brandCream,
      Color(0xFFFFF9EC),
    ]);
    fold(0.42, const [
      Color(0xFFFFF9EC),
      SkiftPalette.brandCream,
      Color(0xFFB89A71),
    ]);
  }

  @override
  bool shouldRepaint(_Ribbon oldDelegate) => oldDelegate.wave.t != wave.t;
}
