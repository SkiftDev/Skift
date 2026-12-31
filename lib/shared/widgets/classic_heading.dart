import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';

/// Shared by Classic's section headings and the home masthead.
class ClassicBloom extends StatelessWidget {
  const ClassicBloom({super.key, this.size = 26});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _BloomPainter(
            context.tokens.monochromeArt ? context.tokens.ink : null),
      );
}

class _BloomPainter extends CustomPainter {
  const _BloomPainter(this.tint);
  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final paint = Paint();
    if (tint != null) {
      paint.color = tint!;
    } else {
      paint.shader = const LinearGradient(
        colors: [Color(0xffff991c), Color(0xffff9f9d), Color(0xffdfafff)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Offset.zero & size);
    }
    final petals = Path();
    for (int i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + .18;
      final axis = Offset.fromDirection(a);
      final side = Offset(-axis.dy, axis.dx);
      final center = Offset(r, r);
      Offset point(double x, double y) =>
          center + axis * (x * r) + side * (y * r);
      final a1 = point(.92, -.39), tip = point(1, 0), a2 = point(.92, .39);
      petals.moveTo(r, r);
      petals.quadraticBezierTo(a1.dx, a1.dy, tip.dx, tip.dy);
      petals.quadraticBezierTo(a2.dx, a2.dy, r, r);
    }
    canvas.drawPath(petals, paint);
  }

  @override
  bool shouldRepaint(_BloomPainter oldDelegate) => tint != oldDelegate.tint;
}

class ClassicHeading extends StatelessWidget {
  const ClassicHeading(this.title, {super.key, this.titleKey, this.size = 32});
  final String title;
  final Key? titleKey;
  final double size;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(title,
              key: titleKey,
              style: context.text.headlineLarge?.copyWith(
                  fontSize: size,
                  letterSpacing: -size * .05,
                  height: 1.1,
                  color: context.tokens.ink,
                  fontWeight: FontWeight.w800)),
          const SizedBox(width: 7),
          ClassicBloom(size: size * .8),
        ]),
      );
}

class ClassicMasthead extends StatelessWidget {
  const ClassicMasthead({
    super.key,
    required this.reduceMotion,
    required this.onShuffle,
    this.cleanMode = false,
  });
  final bool reduceMotion;
  final VoidCallback onShuffle;
  final bool cleanMode;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink =
        dark && !tokens.isMinimal ? const Color(0xfffffbe2) : tokens.ink;
    final accent = tokens.classicControl;
    final onAccent = tokens.onClassicControl;
    final shuffleButton = OutlinedButton.icon(
      key: const Key('classic_mix_shuffle'),
      style: OutlinedButton.styleFrom(
        foregroundColor: onAccent,
        backgroundColor: accent,
        side: BorderSide(color: accent),
        visualDensity: VisualDensity.standard,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle:
            context.text.labelMedium?.copyWith(fontWeight: FontWeight.w700),
        shape: const StadiumBorder(),
      ),
      onPressed: onShuffle,
      icon: Icon(Icons.shuffle_rounded, size: 17, color: onAccent),
      label: const Text('Shuffle'),
    );
    if (cleanMode) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: shuffleButton,
        ),
      );
    }
    final style = TextStyle(
      fontFamily: 'BricolageGrotesque',
      fontSize: 42,
      fontWeight: FontWeight.w600,
      letterSpacing: .5,
      wordSpacing: 2,
      height: 1,
      color: ink,
    );
    final still = reduceMotion || MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 15),
      child: Row(children: [
        Expanded(
            child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  header: true,
                  label: 'Made for you',
                  excludeSemantics: true,
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _animatedTitle(
                          still,
                          style,
                          tokens.monochromeArt,
                          ink,
                          tokens.isClassic
                              ? SkiftPalette.sunsetPeach
                              : accent)),
                ))),
        const SizedBox(width: 10),
        shuffleButton,
      ]),
    );
  }

  Widget _animatedTitle(
          bool still, TextStyle style, bool minimal, Color ink, Color accent) =>
      TweenAnimationBuilder<double>(
        duration: still ? Duration.zero : const Duration(milliseconds: 780),
        tween: Tween(begin: still ? 1.0 : 0.0, end: 1.0),
        builder: (context, t, _) {
          final rise = Curves.easeOutCubic.transform(t);
          final follow =
              const Interval(.13, 1, curve: Curves.easeOutCubic).transform(t);
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.translate(
                    offset: Offset(0, 16 * (1 - rise)),
                    child: Row(children: [
                      Text('Made',
                          textScaler: TextScaler.noScaling, style: style),
                      const SizedBox(width: 10),
                      Transform.rotate(
                          angle: (1 - rise) * -2.2,
                          child: Transform.scale(
                              scale: .5 + .5 * rise,
                              child: const ClassicBloom(size: 35))),
                    ])),
                Transform.translate(
                    offset: Offset(12 * (1 - follow), -3),
                    child: Row(children: [
                      for (int i = 0; i < 5; i++)
                        Container(
                            width: 4.5,
                            height:
                                [10, 21, 31, 18, 11][i] * (.35 + .65 * follow),
                            margin: const EdgeInsets.only(right: 2),
                            decoration: BoxDecoration(
                                color: minimal ? ink : const Color(0xffad9bff),
                                borderRadius: BorderRadius.circular(10))),
                      const SizedBox(width: 6),
                      Text('for you',
                          textScaler: TextScaler.noScaling, style: style),
                      Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(left: 3, top: 25),
                          decoration: BoxDecoration(
                              shape: BoxShape.circle, color: accent)),
                    ])),
              ]);
        },
      );
}

/// Compact source and section label for Classic sheets and collections.
class ClassicTag extends StatelessWidget {
  const ClassicTag(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.classicControl,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(
                color: tokens.onClassicControl,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: .55,
              )),
        ),
      ),
    );
  }
}
