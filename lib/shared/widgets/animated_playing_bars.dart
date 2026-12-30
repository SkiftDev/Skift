import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/skift_providers.dart';

/// Smooth, GPU-light animated 4-bar equalizer icon for active playing music
/// cards. Uses a single [AnimationController] feeding a [CustomPainter] inside
/// a [RepaintBoundary] so zero widget rebuilds happen per frame, and honors
/// `AppSettingsState.reduceMotion`.
class AnimatedPlayingBars extends ConsumerStatefulWidget {
  const AnimatedPlayingBars({
    required this.color,
    super.key,
    this.width = 13,
    this.height = 10.5,
    this.animate = true,
  });

  final Color color;
  final double width;
  final double height;
  final bool animate;

  @override
  ConsumerState<AnimatedPlayingBars> createState() =>
      _AnimatedPlayingBarsState();
}

class _AnimatedPlayingBarsState extends ConsumerState<AnimatedPlayingBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  );

  bool _lastShouldAnimate = false;

  void _syncAnimation(bool shouldAnimate) {
    if (_lastShouldAnimate == shouldAnimate &&
        (shouldAnimate == _controller.isAnimating)) {
      return;
    }
    _lastShouldAnimate = shouldAnimate;
    if (shouldAnimate) {
      _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final shouldAnimate = widget.animate && !reduceMotion;
    _syncAnimation(shouldAnimate);

    return RepaintBoundary(
      child: Semantics(
        label: 'Now playing',
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: CustomPaint(
            painter: _PlayingBarsPainter(
              progress: _controller,
              color: widget.color,
              staticMode: !shouldAnimate,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayingBarsPainter extends CustomPainter {
  _PlayingBarsPainter({
    required this.progress,
    required this.color,
    required this.staticMode,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;
  final bool staticMode;

  static const int _barCount = 4;
  static const List<double> _staticFractions = [0.46, 0.92, 0.64, 0.80];
  static const List<double> _phaseOffsets = [0.0, 1.55, 3.1, 4.45];
  static const List<double> _secondaryOffsets = [0.7, 2.3, 4.1, 5.2];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final gap = (size.width * 0.12).clamp(1.2, 2.4);
    final barWidth = (size.width - gap * (_barCount - 1)) / _barCount;
    final radius = Radius.circular(barWidth / 2);
    final t = progress.value * 2 * math.pi;

    for (var i = 0; i < _barCount; i++) {
      final double fraction;
      if (staticMode) {
        fraction = _staticFractions[i];
      } else {
        // Blend primary + harmonic sine waves so each bar flows seamlessly.
        final wave1 = 0.5 + 0.5 * math.sin(t + _phaseOffsets[i]);
        final wave2 = 0.5 + 0.5 * math.sin(2 * t + _secondaryOffsets[i]);
        fraction = (0.24 + 0.76 * (0.74 * wave1 + 0.26 * wave2))
            .clamp(0.22, 1.0);
      }

      final barHeight = (size.height * fraction).clamp(barWidth, size.height);
      final left = i * (barWidth + gap);
      final top = size.height - barHeight;

      canvas.drawRRect(
        RRect.fromLTRBR(left, top, left + barWidth, size.height, radius),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PlayingBarsPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.staticMode != staticMode ||
        oldDelegate.progress != progress;
  }
}
