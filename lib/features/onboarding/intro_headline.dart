import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';

/// Canonical content slides shared by [SkiftIntroScreen] and [AuthMotionHeroStage]
/// (excludes the onboarding-only UI style picker slide).
const List<({String lead, String highlight, String description})>
    kIntroContentSlides = [
  (
    lead: 'Hear your',
    highlight: 'music.',
    description: 'Your library, YouTube Music, and SoundCloud in one place.',
  ),
  (
    lead: 'Find new',
    highlight: 'favorites.',
    description: 'Find a track across services or tune in to live radio.',
  ),
  (
    lead: 'Shape your',
    highlight: 'sound.',
    description:
        'Fine-tune your headphones with AutoEQ and play 24-bit lossless audio.',
  ),
];

/// Highlight stamp accent color for each intro slide index.
Color introHeadlineAccent(int index) => const [
      Color(0xFFCEEF36),
      Color(0xFFB4C7FF),
      Color(0xFFFF9DE4),
      Color(0xFF65EAB8),
    ][index.clamp(0, 3)];

/// The text animates once per arrival, independently of the prop loop.
/// A single semantic heading keeps the split letters out of screen readers.
class IntroHeadline extends StatelessWidget {
  const IntroHeadline({
    super.key,
    required this.lead,
    required this.highlight,
    required this.index,
    required this.animate,
    this.leadColor = SkiftPalette.brandCream,
    this.alignment = Alignment.center,
    this.leftAlignHighlight = false,
  });

  final String lead, highlight;
  final int index;
  final bool animate;
  final Color leadColor;
  final AlignmentGeometry alignment;
  final bool leftAlignHighlight;

  @override
  Widget build(BuildContext context) {
    final accent = introHeadlineAccent(index);
    final style = SkiftTheme.editorial(
      color: leadColor,
      size: 64,
      weight: FontWeight.w500,
      height: 1.07,
      letterSpacing: -.75,
    );
    return Semantics(
      container: true,
      label: '$lead $highlight',
      header: true,
      excludeSemantics: true,
      child: RepaintBoundary(
          child: FittedBox(
        fit: BoxFit.contain,
        alignment: alignment,
        child: SizedBox(
          width: 375,
          height: 172,
          child: TweenAnimationBuilder<double>(
            key: ValueKey(animate),
            duration:
                animate ? const Duration(milliseconds: 880) : Duration.zero,
            tween: Tween(begin: animate ? 0.0 : 1.0, end: 1),
            child: Text(highlight,
                textScaler: TextScaler.noScaling,
                style: style.copyWith(color: const Color(0xFF171717))),
            builder: (context, t, child) {
              final stamp =
                  Curves.easeOutBack.transform(((t - .37) / .58).clamp(0, 1));
              final spin =
                  Curves.easeOutCubic.transform(((t - .18) / .82).clamp(0, 1));
              return Stack(clipBehavior: Clip.none, children: [
                Positioned(
                    left: 4,
                    top: 2,
                    child: ClipRect(
                        child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (int i = 0; i < lead.length; i++)
                          Transform.translate(
                            offset: Offset(
                                0,
                                80 *
                                    (1 -
                                        Curves.easeOutCubic.transform(
                                            ((t - i * .033) / .52)
                                                .clamp(0, 1)))),
                            child: Text(lead[i],
                                textScaler: TextScaler.noScaling, style: style),
                          ),
                      ],
                    ))),
                Positioned(
                    left: leftAlignHighlight ? 2 : (index == 1 ? 20 : 82),
                    top: 94,
                    child: Transform.rotate(
                      angle: (1 - spin) * math.pi + index * .3,
                      child: Transform.scale(
                          scale: spin,
                          child: CustomPaint(
                              size: const Size.square(52),
                              painter: _Accent(index))),
                    )),
                Positioned(
                    left: leftAlignHighlight ? (index == 1 ? 62 : 68) : null,
                    right: leftAlignHighlight ? null : 5,
                    top: 79,
                    child: Transform.rotate(
                      angle: (index == 1 ? .044 : -.047) + (1 - stamp) * .18,
                      child: Transform.scale(
                          scale: stamp,
                          alignment: Alignment.bottomLeft,
                          child: DecoratedBox(
                              decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: BorderRadius.circular(6)),
                              child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(13, 0, 16, 7),
                                  child: child))),
                    )),
              ]);
            },
          ),
        ),
      )),
    );
  }
}

class _Accent extends CustomPainter {
  const _Accent(this.index);
  final int index;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final brush = Paint();
    switch (index) {
      case 0:
        final blade = Path()
          ..moveTo(0, 0)
          ..lineTo(0, -26)
          ..lineTo(25, -26)
          ..quadraticBezierTo(25, 0, 0, 0)
          ..close();
        for (int i = 0; i < 4; i++) {
          brush.color =
              i.isEven ? const Color(0xFFFF693D) : const Color(0xFFFFAADB);
          canvas.drawPath(blade, brush);
          canvas.rotate(math.pi / 2);
        }
      case 1:
        brush
          ..color = const Color(0xFFCAEB25)
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round;
        for (int i = 0; i < 5; i++) {
          canvas.drawLine(const Offset(0, -23), const Offset(0, 23), brush);
          canvas.rotate(math.pi / 5);
        }
      case 2:
        brush
          ..color = const Color(0xFF65EAB8)
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round;
        for (int i = -2; i <= 2; i++) {
          final h = 22.0 - 8 * i.abs();
          canvas.drawLine(Offset(i * 11, -h), Offset(i * 11, h), brush);
        }
      case 3:
        for (int i = 0; i < 4; i++) {
          brush.color =
              i.isEven ? const Color(0xFFFF9DE4) : const Color(0xFFB4C7FF);
          canvas.drawCircle(const Offset(12, 12), 11, brush);
          canvas.rotate(math.pi / 2);
        }
    }
  }

  @override
  bool shouldRepaint(_Accent old) => old.index != index;
}
