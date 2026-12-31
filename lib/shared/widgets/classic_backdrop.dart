import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';

/// Put artwork inside the screen's own surface and below its scrolling content.
extension ClassicSurface on Widget {
  Widget withClassicArt(BuildContext context) {
    if (!context.tokens.isClassic) return this;
    return Stack(
      children: [
        const Positioned.fill(child: ClassicArt()),
        this,
      ],
    );
  }
}

class ClassicArt extends ConsumerWidget {
  const ClassicArt({super.key, this.artistHeroHeight, this.reduceMotion});
  final double? artistHeroHeight;
  final bool? reduceMotion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cleanMode = ref.watch(
      appSettingsProvider.select((s) => s.classicCleanMode),
    );
    if (cleanMode) return const SizedBox.shrink();
    return ClassicBackdrop(
      artistHeroHeight: artistHeroHeight,
      reduceMotion: reduceMotion ??
          ref.watch(appSettingsProvider.select((s) => s.reduceMotion)),
    );
  }
}

/// Decorative layer. Only the canvas repaints while the feed is stationary.
class ClassicBackdrop extends StatefulWidget {
  const ClassicBackdrop(
      {super.key, required this.reduceMotion, this.artistHeroHeight});
  final double? artistHeroHeight;
  final bool reduceMotion;

  @override
  State<ClassicBackdrop> createState() => _ClassicBackdropState();
}

class _ClassicBackdropState extends State<ClassicBackdrop>
    with WidgetsBindingObserver {
  final _phase = ValueNotifier<double>(0);
  Timer? _timer;
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled =
        TickerMode.of(context) && !MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(ClassicBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _sync();

  void _sync() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (!_enabled ||
        widget.reduceMotion ||
        (state != null && state != AppLifecycleState.resumed)) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    // Limit the slow drift to 25 paints per second, even on 120 Hz devices.
    _timer ??= Timer.periodic(const Duration(milliseconds: 40), (_) {
      _phase.value = (_phase.value + math.pi / 150) % (2 * math.pi);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            isComplex: true,
            willChange: _timer != null,
            painter: _ExpressiveShapesPainter(
                _phase,
                widget.artistHeroHeight,
                Theme.of(context).brightness == Brightness.dark,
                context.tokens.monochromeArt ? context.tokens.ink : null),
            child: const SizedBox.expand(),
          ),
        ),
      );
}

class _ExpressiveShapesPainter extends CustomPainter {
  _ExpressiveShapesPainter(
      this.phase, this.artistHeroHeight, this.dark, this.tint)
      : super(repaint: phase);
  final ValueNotifier<double> phase;
  final double? artistHeroHeight;
  final bool dark;
  final Color? tint;

  // Build the silhouettes once. Each frame only moves and rotates them.
  static final _flower = _petals();
  static final _pill = Path()
    ..addRRect(RRect.fromRectAndRadius(
        const Rect.fromLTWH(-31, -55, 62, 110), const Radius.circular(31)));
  static final _gem = Path()
    ..moveTo(-39, -92)
    ..quadraticBezierTo(-15, -102, 9, -91)
    ..lineTo(79, -57)
    ..quadraticBezierTo(100, -46, 100, -22)
    ..lineTo(96, 40)
    ..quadraticBezierTo(94, 67, 70, 75)
    ..lineTo(4, 97)
    ..quadraticBezierTo(-19, 105, -40, 89)
    ..lineTo(-88, 49)
    ..quadraticBezierTo(-107, 33, -100, 7)
    ..lineTo(-81, -58)
    ..quadraticBezierTo(-75, -80, -39, -92)
    ..close();
  static final _halfMoon = Path()
    ..moveTo(-50, 23)
    ..cubicTo(-50, -44, 50, -44, 50, 23)
    ..quadraticBezierTo(50, 30, 43, 30)
    ..lineTo(-43, 30)
    ..quadraticBezierTo(-50, 30, -50, 23)
    ..close();

  static Path _petals() {
    final path = Path()..moveTo(78, 0);
    const step = math.pi / 4;
    for (var i = 0; i < 8; i++) {
      final left = Offset.fromDirection((i + .22) * step, 132);
      final right = Offset.fromDirection((i + .78) * step, 132);
      final end = Offset.fromDirection((i + 1) * step, 78);
      path.cubicTo(left.dx, left.dy, right.dx, right.dy, end.dx, end.dy);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = phase.value;
    final scale = (size.width / 393).clamp(.77, 1.25);
    final width = size.width / scale;
    final lower = math.min(size.height / scale * .75, 640.0);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(scale);
    final paint = Paint();

    void floatShape(Path shape, Color color, double x, double y, double angle) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      paint.color = (tint ?? color).withValues(alpha: dark ? .13 : .105);
      canvas.drawPath(shape, paint);
      canvas.restore();
    }

    // The artist page has a dark cover in both themes. Frame the controls
    // at the portrait fade, leaving the face and centered text unobstructed.
    if (artistHeroHeight case final hero?) {
      final y = math.min(hero, size.height) / scale;
      final bottom = size.height / scale;
      floatShape(_flower, const Color(0xffff87b9),
          width - 22 + 18 * math.sin(t), .82 * y + 16 * math.cos(t), t / 8);
      floatShape(_pill, const Color(0xffffc565), width - 86 + 14 * math.cos(t),
          .92 * y + 13 * math.sin(t), .62 + .25 * math.sin(t));
      floatShape(_gem, const Color(0xff79e1d4), 8 + 16 * math.sin(t),
          .91 * y + 16 * math.cos(t), -.48 + .32 * math.sin(t));
      floatShape(_halfMoon, const Color(0xffc0a1ff), 65 + 12 * math.cos(t),
          .79 * y + 12 * math.sin(t), .25 + .3 * math.cos(t));
      if (bottom > y + 230) {
        floatShape(_gem, const Color(0xffb49aff), width - 14 + 15 * math.cos(t),
            bottom - 130 + 13 * math.sin(t), .32 * math.cos(t));
      }
      canvas.restore();
      return;
    }

    // Keep the left side clear for the heading and shelf labels.
    final gold = dark ? const Color(0xffffba47) : const Color(0xffe98304);
    floatShape(
        _flower,
        dark ? const Color(0xffff679e) : const Color(0xffc01868),
        width - 43 + 12 * math.sin(t),
        158 + 9 * math.cos(t),
        .16 + t / 8);
    floatShape(_pill, gold, width - 126 + 10 * math.cos(t),
        188 - 13 * math.sin(t), .58 + .19 * math.cos(t));

    floatShape(
        _gem,
        dark ? const Color(0xff62e0c3) : const Color(0xff007967),
        width - 38 + 15 * math.cos(t),
        lower + 12 * math.sin(t),
        -.33 + .24 * math.sin(t));
    floatShape(_halfMoon, gold, width - 138 + 12 * math.sin(t),
        lower + 6 + 12 * math.cos(t), -.27 + .19 * math.sin(t));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ExpressiveShapesPainter oldDelegate) =>
      oldDelegate.artistHeroHeight != artistHeroHeight ||
      oldDelegate.dark != dark ||
      oldDelegate.tint != tint ||
      oldDelegate.phase != phase;
}
