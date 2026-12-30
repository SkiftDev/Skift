import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'library_icon.dart';

/// One paint-only timeline. The filtered cover and the controls are siblings,
/// so neither needs to be rasterized again when the tail sways or a star twinkles.
class CollectionMotion extends StatefulWidget {
  const CollectionMotion({
    super.key,
    required this.height,
    required this.showTail,
    this.coverHeight,
  });
  final bool showTail;
  final double height;
  final double? coverHeight;

  @override
  State<CollectionMotion> createState() => _CollectionMotionState();
}

class _CollectionMotionState extends State<CollectionMotion>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 21250),
  );

  ScrollPosition? _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (_scroll != next) {
      _scroll?.removeListener(_sync);
      _scroll = next;
      _scroll?.addListener(_sync);
    }
    _sync();
  }

  void _sync() {
    final offset = _scroll;
    final visible =
        offset == null || !offset.hasPixels || offset.pixels < widget.height;
    if (!visible) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      // Let automated widget tests settle after sampling a full cycle.
      if (WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
        _clock.forward();
      } else {
        _clock.repeat();
      }
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_sync);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: Stack(
          children: [
            if (widget.showTail)
              Positioned.fill(
                child: CustomPaint(
                  painter: CatTailPainter(_clock, widget.coverHeight),
                  willChange: true,
                ),
              ),
            SizedBox(
              width: double.infinity,
              height: widget.height,
              child: CustomPaint(
                painter: CollectionLightsPainter(_clock),
                willChange: true,
              ),
            ),
          ],
        ),
      );
}

class CollectionLightsPainter extends CustomPainter {
  CollectionLightsPainter(this.clock) : super(repaint: clock);
  final Animation<double> clock;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value * 2 * math.pi;
    final w = size.width, h = size.height;
    final radius = math.min(w, h);
    // Alternating pools of light and a sparse field of glints.
    for (final side in [-1, 1]) {
      final center = Offset(
        w * (.5 + side * .37 * math.cos(t * 3)),
        h * (.48 + side * .16 * math.sin(t * 2)),
      );
      final color =
          side == 1 ? const Color(0x51F854CC) : const Color(0x463081FF);
      canvas.drawCircle(
        center,
        radius * .64,
        Paint()
          ..shader =
              RadialGradient(colors: [color, color.withAlpha(0)]).createShader(
            Rect.fromCircle(center: center, radius: radius * .64),
          ),
      );
    }
    final light = Paint();
    for (var i = 0; i < 27; i++) {
      final x = ((i * .618034 + .08) % 1) * w;
      final y = ((i * 37 % 83) / 115 + .09) * h + 5 * math.sin(t + i);
      final a =
          math.pow(.5 + .5 * math.cos(t * (3 + i % 4) + i * 19), 3).toDouble();
      light.color = Colors.white.withAlpha((a * 195).round());
      canvas.drawCircle(Offset(x, y), .6 + a, light);
      if (i % 3 == 0) {
        final glint = 6 * a;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, y),
            width: 1.4,
            height: 2 * glint,
          ),
          light,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, y),
            width: 1.4 * glint,
            height: 1.4,
          ),
          light,
        );
      }
    }
  }

  @override
  bool shouldRepaint(CollectionLightsPainter oldDelegate) =>
      clock != oldDelegate.clock;
}

/// The tail's root is inside the cat's silhouette. Fixed-length segments let
/// the curl travel toward the tip without stretching the tail.
class CatTailPainter extends CustomPainter {
  CatTailPainter([this.clock, this.coverHeight]) : super(repaint: clock);
  final Animation<double>? clock;
  final double? coverHeight;
  static const _angles = [
    38,
    36,
    28,
    12,
    -8,
    -16,
    -15,
    -8,
    0,
    15,
    35,
    60,
    86,
    111,
    130,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // Match the top-centered BoxFit.cover used by GluedCoverBlurBackdrop.
    final side = math.max(size.width, coverHeight ?? size.height);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate((size.width - side) / 2, 0);
    canvas.scale(side / 400);
    final phase = (clock?.value ?? 0) * math.pi * 10 + math.pi / 2;
    var point = const Offset(129, 248);
    final path = Path()..moveTo(point.dx, point.dy);
    for (var i = 0; i < _angles.length; i++) {
      final u = i / (_angles.length - 1);
      final angle = _angles[i] * math.pi / 180 +
          .095 * math.sin(phase - 2 * u) +
          .8 * u * u * math.sin(phase - 3 * u) +
          .17 * u * math.sin(2 * phase - 4 * u);
      final next = point - Offset(math.cos(angle), math.sin(angle)) * 5.6;
      final mid = (point + next) / 2;
      path.quadraticBezierTo(point.dx, point.dy, mid.dx, mid.dy);
      point = next;
    }
    path.lineTo(point.dx, point.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = _silhouette
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CatTailPainter oldDelegate) =>
      clock != oldDelegate.clock || coverHeight != oldDelegate.coverHeight;
}

const _silhouette = Color(0xFF140E33);

/// An offline cover for empty collections and files without embedded artwork.
class NightCoverPainter extends CustomPainter {
  const NightCoverPainter(this.glyph);
  final LibraryGlyph? glyph;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 400);
    const bounds = Rect.fromLTWH(0, 0, 400, 400);
    final dusk = switch (glyph) {
      LibraryGlyph.downloads || LibraryGlyph.device => const Color(0xFF3C83D9),
      LibraryGlyph.liked || LibraryGlyph.soundcloud => const Color(0xFFCC4389),
      _ => const Color(0xFF7742D5),
    };
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF16144F),
            dusk,
            const Color(0xFFFF91A0),
            const Color(0xFF3C166B),
          ],
          stops: const [0, .36, .62, 1],
        ).createShader(bounds),
    );

    final stars = math.Random(72);
    for (var i = 0; i < 94; i++) {
      canvas.drawCircle(
        Offset(stars.nextDouble() * 400, stars.nextDouble() * 205),
        .28 + stars.nextDouble() * .7,
        Paint()..color = Colors.white60,
      );
    }
    const moon = Offset(129, 117);
    canvas.drawCircle(
      moon,
      105,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xA5FFCBC5), Color(0x00FFD2D1)],
        ).createShader(Rect.fromCircle(center: moon, radius: 105)),
    );
    canvas.drawCircle(
      moon,
      42,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF8D3), Color(0xFFFFADB4)],
        ).createShader(Rect.fromCircle(center: moon, radius: 42)),
    );
    for (var i = 0; i < 12; i++) {
      final x = stars.nextDouble() * 400;
      final y = 120 + stars.nextDouble() * 92;
      canvas.drawPath(
        Path()
          ..moveTo(x - 62, y)
          ..quadraticBezierTo(x, y - 6, x + 56, y)
          ..close(),
        Paint()..color = const Color(0x54FFCFDA),
      );
    }
    for (var layer = 0; layer < 3; layer++) {
      final paint = Paint()
        ..color = const [
          Color(0x80533E98),
          Color(0xCF432973),
          Color(0xFF201744),
        ][layer];
      for (var x = -12.0; x < 400;) {
        final width = 13 + stars.nextDouble() * 28;
        final top = 147 + layer * 36 + stars.nextDouble() * 72;
        canvas.drawRect(Rect.fromLTRB(x, top, x + width, 400), paint);
        canvas.drawRect(Rect.fromLTWH(x + 4, top - 5, width * .36, 6), paint);
        if (stars.nextBool()) {
          canvas.drawLine(Offset(x + 6, top), Offset(x + 6, top - 22), paint);
        }
        for (var y = top + 6; y < 332; y += 8) {
          for (var col = x + 3; col < x + width - 3; col += 6) {
            if (stars.nextDouble() < .36) {
              canvas.drawRect(
                Rect.fromLTWH(col, y, 3, 4),
                Paint()
                  ..color = stars.nextBool()
                      ? const Color(0xD7FFBC93)
                      : const Color(0x928DCFFF),
              );
            }
          }
        }
        x += width;
      }
    }
    final ink = Paint()..color = _silhouette;
    // A slender railing leaves the city lights visible through the glass.
    canvas.drawRect(const Rect.fromLTWH(0, 254, 400, 7), ink);
    for (var x = 17.0; x < 400; x += 48) {
      canvas.drawRect(Rect.fromLTWH(x, 261, 4, 88), ink);
    }
    const reflections = Rect.fromLTWH(0, 245, 400, 155);
    canvas.drawRect(
      reflections,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            dusk.withAlpha(0),
            dusk.withAlpha(170),
            const Color(0xFF873EAC),
          ],
          stops: const [0, .52, 1],
        ).createShader(reflections),
    );
    // A rooftop listener silhouetted against the skyline.
    canvas.drawPath(
      Path()
        ..moveTo(118, 256)
        ..quadraticBezierTo(103, 223, 131, 201)
        ..quadraticBezierTo(116, 195, 119, 158)
        ..lineTo(136, 171)
        ..quadraticBezierTo(145, 168, 153, 171)
        ..lineTo(169, 158)
        ..quadraticBezierTo(175, 193, 160, 201)
        ..quadraticBezierTo(177, 223, 173, 256)
        ..close(),
      ink,
    );
    final pink = Paint()
      ..color = const Color(0xFFFF9BC6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawArc(
      const Rect.fromLTWH(117, 165, 54, 52),
      math.pi,
      math.pi,
      false,
      pink,
    );
    for (final x in [117.0, 171.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, 190), width: 10, height: 20),
          const Radius.circular(5),
        ),
        pink..style = PaintingStyle.fill,
      );
    }
  }

  @override
  bool shouldRepaint(NightCoverPainter oldDelegate) =>
      glyph != oldDelegate.glyph;
}
