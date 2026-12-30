import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import 'aether_icons.dart';
import 'chroma_icons.dart';
import 'frosted_icons.dart';
import 'groove_icons.dart';
import 'inline_svg_icons.dart';
import 'jigg_icon.dart';
import 'lumino_icons.dart';
import 'prism_icons.dart';
import 'studio_icons.dart';

/// Custom geometric thin-stroke icon set inspired by the TYFS reference UI:
/// crisp rounded-cap 1.65px outlines designed for circular dark glass buttons
/// and the floating frosted bottom navigation dock.
enum TyfsIconGlyph {
  /// 4-cell rounded bento grid (Home / Speed Dial — matches TYFS active dock icon)
  bentoHome,

  /// Circular compass / magnifier spark (Explore)
  search,

  /// Minimalist broadcast wave rings (Live Radio Tuner)
  radioWave,

  /// Precision 3-slider / gear console (Sound Lab / Deck)
  slidersDeck,

  /// Minimalist help / guide circle (TYFS top bar)
  help,

  /// Crisp thin left chevron
  chevronLeft,

  /// Crisp thin right chevron
  chevronRight,

  /// Crisp thin down chevron (collapse Now Playing)
  chevronDown,

  /// Crisp diagonal expand arrow (TYFS bento card top-right corner)
  arrowUpRight,

  /// Minimalist heart outline (Liked music)
  heart,

  /// Filled heart (Liked active)
  heartFilled,

  /// Sculpted optically-centered play/resume SVG prism with forward echo
  play,

  /// Sculpted dual-monolith pause SVG bars with machined halo
  pause,

  /// Minimalist skip next
  skipNext,

  /// Minimalist skip previous
  skipPrevious,

  /// Minimalist broadcast/cast output icon
  cast,

  /// Vertical 3-dot overflow menu
  moreVertical,

  /// Shuffle cross-arrows
  shuffle,

  /// Minimalist sun / moon theme toggle
  sun,
  moon,

  /// Minimalist plus
  plus,

  /// Minimalist queue list
  queue,

  /// Minimalist lyrics lines
  lyrics,

  /// Minimalist local music folder icon
  folderMusic,

  /// Minimalist offline / no-signal icon
  wifiOff,

  /// Minimalist circular refresh arrow
  refresh,

  /// Minimalist musical note glyph (clean placeholder for tracks without cover art)
  musicNote,

  /// Minimalist trash / unlink bin
  trash,

  /// Minimalist repeat loop arrows
  repeat,

  /// Minimalist repeat-one loop arrows with center badge
  repeatOne,

  /// Minimalist copy icon (overlapping frames)
  copy,

  /// Minimalist thin close cross
  close,

  /// Minimalist 3-spine music library shelf (bottom nav Library tab)
  libraryStack,

  /// Minimalist downward arrow into tray (Download music)
  download,

  /// Minimalist checkmark inside circle (Downloaded / Saved offline)
  checkCircle,

  /// Minimalist connected-nodes share icon (Share music)
  share,
}

JiggMotion jiggMotionForTyfsGlyph(TyfsIconGlyph glyph) {
  return switch (glyph) {
    TyfsIconGlyph.heart || TyfsIconGlyph.heartFilled => JiggMotion.heartbeat,
    TyfsIconGlyph.refresh ||
    TyfsIconGlyph.repeat ||
    TyfsIconGlyph.repeatOne =>
      JiggMotion.fullSpin,
    TyfsIconGlyph.shuffle => JiggMotion.spinSpring,
    TyfsIconGlyph.slidersDeck => JiggMotion.elasticPop,
    TyfsIconGlyph.sun || TyfsIconGlyph.moon => JiggMotion.pendulumRock,
    TyfsIconGlyph.folderMusic ||
    TyfsIconGlyph.download ||
    TyfsIconGlyph.share ||
    TyfsIconGlyph.arrowUpRight ||
    TyfsIconGlyph.libraryStack =>
      JiggMotion.liftTilt,
    TyfsIconGlyph.radioWave ||
    TyfsIconGlyph.lyrics ||
    TyfsIconGlyph.musicNote ||
    TyfsIconGlyph.trash ||
    TyfsIconGlyph.help =>
      JiggMotion.chimeWiggle,
    TyfsIconGlyph.cast ||
    TyfsIconGlyph.queue ||
    TyfsIconGlyph.checkCircle =>
      JiggMotion.surgeUp,
    _ => JiggMotion.elasticPop,
  };
}

class TyfsIcon extends StatelessWidget {
  const TyfsIcon(
    this.glyph, {
    super.key,
    this.size = 20,
    this.color = Colors.white,
    this.strokeWidth = 1.65,
    this.animateOnTap = true,
    this.motion,
    this.iconFamily,
  });

  final TyfsIconGlyph glyph;
  final double size;
  final Color color;
  final double strokeWidth;
  final bool animateOnTap;
  final JiggMotion? motion;
  final AppIconFamily? iconFamily;

  @override
  Widget build(BuildContext context) {
    final resolvedFamily = iconFamily ?? context.tokens.iconFamily;
    final Widget iconWidget;
    if (resolvedFamily == AppIconFamily.lumino) {
      iconWidget = SizedBox(
        width: size,
        height: size,
        child: LuminoIcons.buildTyfsGlyph(
          context,
          glyph,
          size: size,
          requestedColor: color,
        ),
      );
    } else if (resolvedFamily == AppIconFamily.chroma) {
      iconWidget = SizedBox(
        width: size,
        height: size,
        child: ChromaIcons.buildTyfsGlyph(
          context,
          glyph,
          size: size,
          requestedColor: color,
        ),
      );
    } else if (resolvedFamily == AppIconFamily.prism) {
      iconWidget = SizedBox(
        width: size,
        height: size,
        child: PrismIcons.buildTyfsGlyph(
          context,
          glyph,
          size: size,
          requestedColor: color,
        ),
      );
    } else if (resolvedFamily == AppIconFamily.studio) {
      iconWidget = SizedBox(
        width: size,
        height: size,
        child: StudioIcons.buildTyfsGlyph(
          glyph,
          size: size,
          color: color,
        ),
      );
    } else if (resolvedFamily == AppIconFamily.groove) {
      iconWidget = SizedBox(
        width: size,
        height: size,
        child: GrooveIcons.buildTyfsGlyph(
          glyph,
          size: size,
          color: color,
        ),
      );
    } else if (resolvedFamily == AppIconFamily.aether) {
      iconWidget = SizedBox(
        width: size,
        height: size,
        child: AetherIcons.buildTyfsGlyph(
          glyph,
          size: size,
          color: color,
        ),
      );
    } else if (resolvedFamily == AppIconFamily.frosted) {
      iconWidget = SizedBox(
        width: size,
        height: size,
        child: FrostedIcons.buildTyfsGlyph(
          context,
          glyph,
          size: size,
          requestedColor: color,
        ),
      );
    } else if (glyph == TyfsIconGlyph.play ||
        glyph == TyfsIconGlyph.pause ||
        glyph == TyfsIconGlyph.heart ||
        glyph == TyfsIconGlyph.heartFilled) {
      final assetPath = switch (glyph) {
        TyfsIconGlyph.play => kTyfsPlayIconAsset,
        TyfsIconGlyph.pause => kTyfsPauseIconAsset,
        TyfsIconGlyph.heart => kTyfsHeartIconAsset,
        TyfsIconGlyph.heartFilled => kTyfsHeartFilledIconAsset,
        _ => kTyfsPlayIconAsset,
      };
      iconWidget = SizedBox(
        width: size,
        height: size,
        child: buildInlineOrAssetSvg(
          assetPath,
          size: size,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        ),
      );
    } else {
      iconWidget = SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _TyfsIconPainter(
            glyph: glyph,
            color: color,
            strokeWidth: strokeWidth,
          ),
        ),
      );
    }
    if (!animateOnTap) return iconWidget;
    return JiggAnimatedChild(
      motion: motion ?? jiggMotionForTyfsGlyph(glyph),
      child: iconWidget,
    );
  }
}

class _TyfsIconPainter extends CustomPainter {
  const _TyfsIconPainter({
    required this.glyph,
    required this.color,
    required this.strokeWidth,
  });

  final TyfsIconGlyph glyph;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (glyph) {
      case TyfsIconGlyph.bentoHome:
        // Clean modern monoline house with subtle eaves and open portal doorway
        final roof = Path()
          ..moveTo(s * 0.14, s * 0.44)
          ..lineTo(s * 0.50, s * 0.17)
          ..lineTo(s * 0.86, s * 0.44);
        canvas.drawPath(roof, stroke);
        final walls = Path()
          ..moveTo(s * 0.225, s * 0.38)
          ..lineTo(s * 0.225, s * 0.77)
          ..quadraticBezierTo(s * 0.225, s * 0.835, s * 0.29, s * 0.835)
          ..lineTo(s * 0.40, s * 0.835)
          ..lineTo(s * 0.40, s * 0.61)
          ..quadraticBezierTo(s * 0.40, s * 0.565, s * 0.445, s * 0.565)
          ..lineTo(s * 0.555, s * 0.565)
          ..quadraticBezierTo(s * 0.60, s * 0.565, s * 0.60, s * 0.61)
          ..lineTo(s * 0.60, s * 0.835)
          ..lineTo(s * 0.71, s * 0.835)
          ..quadraticBezierTo(s * 0.775, s * 0.835, s * 0.775, s * 0.77)
          ..lineTo(s * 0.775, s * 0.38);
        canvas.drawPath(walls, stroke);

      case TyfsIconGlyph.search:
        canvas.drawCircle(Offset(s * 0.45, s * 0.45), s * 0.28, stroke);
        canvas.drawLine(
          Offset(s * 0.66, s * 0.66),
          Offset(s * 0.86, s * 0.86),
          stroke,
        );

      case TyfsIconGlyph.radioWave:
        canvas.drawCircle(Offset(s * 0.5, s * 0.54), s * 0.09, fill);
        canvas.drawArc(
          Rect.fromCircle(center: Offset(s * 0.5, s * 0.54), radius: s * 0.25),
          -math.pi * 0.78,
          math.pi * 0.56,
          false,
          stroke,
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(s * 0.5, s * 0.54), radius: s * 0.40),
          -math.pi * 0.82,
          math.pi * 0.64,
          false,
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.5, s * 0.64),
          Offset(s * 0.5, s * 0.86),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.34, s * 0.86),
          Offset(s * 0.66, s * 0.86),
          stroke,
        );

      case TyfsIconGlyph.slidersDeck:
        // Geometric 3-channel audio console faders
        for (final entry in [
          (0.24, 0.34),
          (0.50, 0.66),
          (0.76, 0.42),
        ]) {
          final x = s * entry.$1;
          final knobY = s * entry.$2;
          canvas.drawLine(
            Offset(x, s * 0.16),
            Offset(x, knobY - s * 0.11),
            stroke,
          );
          canvas.drawCircle(Offset(x, knobY), s * 0.09, stroke);
          canvas.drawLine(
            Offset(x, knobY + s * 0.11),
            Offset(x, s * 0.84),
            stroke,
          );
        }

      case TyfsIconGlyph.help:
        canvas.drawCircle(Offset(s * 0.5, s * 0.5), s * 0.36, stroke);
        final q = Path()
          ..moveTo(s * 0.40, s * 0.41)
          ..arcToPoint(
            Offset(s * 0.52, s * 0.52),
            radius: Radius.circular(s * 0.11),
          )
          ..lineTo(s * 0.50, s * 0.58);
        canvas.drawPath(q, stroke);
        canvas.drawCircle(Offset(s * 0.50, s * 0.68), s * 0.035, fill);

      case TyfsIconGlyph.chevronLeft:
        final p = Path()
          ..moveTo(s * 0.62, s * 0.22)
          ..lineTo(s * 0.34, s * 0.50)
          ..lineTo(s * 0.62, s * 0.78);
        canvas.drawPath(p, stroke);

      case TyfsIconGlyph.chevronRight:
        final p = Path()
          ..moveTo(s * 0.38, s * 0.22)
          ..lineTo(s * 0.66, s * 0.50)
          ..lineTo(s * 0.38, s * 0.78);
        canvas.drawPath(p, stroke);

      case TyfsIconGlyph.chevronDown:
        final p = Path()
          ..moveTo(s * 0.22, s * 0.38)
          ..lineTo(s * 0.50, s * 0.66)
          ..lineTo(s * 0.78, s * 0.38);
        canvas.drawPath(p, stroke);

      case TyfsIconGlyph.arrowUpRight:
        canvas.drawLine(
          Offset(s * 0.28, s * 0.72),
          Offset(s * 0.72, s * 0.28),
          stroke,
        );
        final head = Path()
          ..moveTo(s * 0.38, s * 0.28)
          ..lineTo(s * 0.72, s * 0.28)
          ..lineTo(s * 0.72, s * 0.62);
        canvas.drawPath(head, stroke);

      case TyfsIconGlyph.heart:
      case TyfsIconGlyph.heartFilled:
        final h = Path()
          ..moveTo(s * 0.50, s * 0.80)
          ..cubicTo(s * 0.14, s * 0.58, s * 0.14, s * 0.24, s * 0.35, s * 0.24)
          ..cubicTo(s * 0.44, s * 0.24, s * 0.50, s * 0.31, s * 0.50, s * 0.35)
          ..cubicTo(s * 0.50, s * 0.31, s * 0.56, s * 0.24, s * 0.65, s * 0.24)
          ..cubicTo(s * 0.86, s * 0.24, s * 0.86, s * 0.58, s * 0.50, s * 0.80)
          ..close();
        canvas.drawPath(
          h,
          glyph == TyfsIconGlyph.heartFilled ? fill : stroke,
        );

      case TyfsIconGlyph.play:
        final tri = Path()
          ..moveTo(s * 0.30, s * 0.20)
          ..lineTo(s * 0.80, s * 0.50)
          ..lineTo(s * 0.30, s * 0.80)
          ..close();
        canvas.drawPath(tri, fill);

      case TyfsIconGlyph.pause:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.26, s * 0.20, s * 0.16, s * 0.60),
            Radius.circular(s * 0.06),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.58, s * 0.20, s * 0.16, s * 0.60),
            Radius.circular(s * 0.06),
          ),
          fill,
        );

      case TyfsIconGlyph.skipNext:
        final tri = Path()
          ..moveTo(s * 0.24, s * 0.24)
          ..lineTo(s * 0.64, s * 0.50)
          ..lineTo(s * 0.24, s * 0.76)
          ..close();
        canvas.drawPath(tri, fill);
        canvas.drawLine(
          Offset(s * 0.76, s * 0.24),
          Offset(s * 0.76, s * 0.76),
          stroke..strokeWidth = strokeWidth * 1.25,
        );

      case TyfsIconGlyph.skipPrevious:
        final tri = Path()
          ..moveTo(s * 0.76, s * 0.24)
          ..lineTo(s * 0.36, s * 0.50)
          ..lineTo(s * 0.76, s * 0.76)
          ..close();
        canvas.drawPath(tri, fill);
        canvas.drawLine(
          Offset(s * 0.24, s * 0.24),
          Offset(s * 0.24, s * 0.76),
          stroke..strokeWidth = strokeWidth * 1.25,
        );

      case TyfsIconGlyph.cast:
        final display = Path()
          ..moveTo(s * 0.40, s * 0.26)
          ..lineTo(s * 0.24, s * 0.26)
          ..quadraticBezierTo(s * 0.16, s * 0.26, s * 0.16, s * 0.34)
          ..lineTo(s * 0.16, s * 0.60)
          ..quadraticBezierTo(s * 0.16, s * 0.68, s * 0.24, s * 0.68)
          ..lineTo(s * 0.40, s * 0.68);
        canvas.drawPath(display, stroke);
        canvas.drawLine(
          Offset(s * 0.30, s * 0.79),
          Offset(s * 0.40, s * 0.79),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.50, s * 0.21, s * 0.34, s * 0.58),
            Radius.circular(s * 0.09),
          ),
          stroke,
        );
        canvas.drawCircle(Offset(s * 0.67, s * 0.35), s * 0.042, fill);
        canvas.drawCircle(Offset(s * 0.67, s * 0.59), s * 0.092, stroke);

      case TyfsIconGlyph.moreVertical:
        canvas.drawCircle(Offset(s * 0.50, s * 0.24), s * 0.065, fill);
        canvas.drawCircle(Offset(s * 0.50, s * 0.50), s * 0.065, fill);
        canvas.drawCircle(Offset(s * 0.50, s * 0.76), s * 0.065, fill);

      case TyfsIconGlyph.shuffle:
        final p1 = Path()
          ..moveTo(s * 0.18, s * 0.32)
          ..lineTo(s * 0.36, s * 0.32)
          ..lineTo(s * 0.64, s * 0.68)
          ..lineTo(s * 0.82, s * 0.68);
        final p2 = Path()
          ..moveTo(s * 0.18, s * 0.68)
          ..lineTo(s * 0.36, s * 0.68)
          ..lineTo(s * 0.64, s * 0.32)
          ..lineTo(s * 0.82, s * 0.32);
        canvas.drawPath(p1, stroke);
        canvas.drawPath(p2, stroke);
        canvas.drawLine(
          Offset(s * 0.73, s * 0.23),
          Offset(s * 0.82, s * 0.32),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.73, s * 0.77),
          Offset(s * 0.82, s * 0.68),
          stroke,
        );

      case TyfsIconGlyph.sun:
        canvas.drawCircle(Offset(s * 0.5, s * 0.5), s * 0.18, stroke);
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset(
              s * 0.5 + math.cos(a) * s * 0.28,
              s * 0.5 + math.sin(a) * s * 0.28,
            ),
            Offset(
              s * 0.5 + math.cos(a) * s * 0.38,
              s * 0.5 + math.sin(a) * s * 0.38,
            ),
            stroke,
          );
        }

      case TyfsIconGlyph.moon:
        final moon = Path()
          ..moveTo(s * 0.62, s * 0.20)
          ..arcToPoint(
            Offset(s * 0.80, s * 0.62),
            radius: Radius.circular(s * 0.32),
            largeArc: true,
            clockwise: false,
          )
          ..arcToPoint(
            Offset(s * 0.62, s * 0.20),
            radius: Radius.circular(s * 0.24),
          );
        canvas.drawPath(moon, stroke);

      case TyfsIconGlyph.plus:
        canvas.drawLine(
          Offset(s * 0.50, s * 0.22),
          Offset(s * 0.50, s * 0.78),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.22, s * 0.50),
          Offset(s * 0.78, s * 0.50),
          stroke,
        );

      case TyfsIconGlyph.queue:
        canvas.drawLine(
          Offset(s * 0.18, s * 0.28),
          Offset(s * 0.82, s * 0.28),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.18, s * 0.50),
          Offset(s * 0.82, s * 0.50),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.18, s * 0.72),
          Offset(s * 0.56, s * 0.72),
          stroke,
        );
        final miniPlay = Path()
          ..moveTo(s * 0.66, s * 0.62)
          ..lineTo(s * 0.84, s * 0.72)
          ..lineTo(s * 0.66, s * 0.82)
          ..close();
        canvas.drawPath(miniPlay, fill);

      case TyfsIconGlyph.lyrics:
        canvas.drawLine(
          Offset(s * 0.20, s * 0.26),
          Offset(s * 0.80, s * 0.26),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.20, s * 0.48),
          Offset(s * 0.68, s * 0.48),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.20, s * 0.70),
          Offset(s * 0.52, s * 0.70),
          stroke,
        );

      case TyfsIconGlyph.folderMusic:
        final folder = Path()
          ..moveTo(s * 0.14, s * 0.30)
          ..lineTo(s * 0.14, s * 0.74)
          ..quadraticBezierTo(s * 0.14, s * 0.82, s * 0.22, s * 0.82)
          ..lineTo(s * 0.78, s * 0.82)
          ..quadraticBezierTo(s * 0.86, s * 0.82, s * 0.86, s * 0.74)
          ..lineTo(s * 0.86, s * 0.38)
          ..quadraticBezierTo(s * 0.86, s * 0.30, s * 0.78, s * 0.30)
          ..lineTo(s * 0.48, s * 0.30)
          ..lineTo(s * 0.40, s * 0.20)
          ..lineTo(s * 0.22, s * 0.20)
          ..quadraticBezierTo(s * 0.14, s * 0.20, s * 0.14, s * 0.30)
          ..close();
        canvas.drawPath(folder, stroke);
        // Tiny music note inside folder
        canvas.drawCircle(Offset(s * 0.48, s * 0.65), s * 0.055, fill);
        canvas.drawLine(
          Offset(s * 0.53, s * 0.65),
          Offset(s * 0.53, s * 0.46),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.53, s * 0.46),
          Offset(s * 0.64, s * 0.49),
          stroke,
        );

      case TyfsIconGlyph.wifiOff:
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(s * 0.50, s * 0.74),
            width: s * 0.76,
            height: s * 0.76,
          ),
          -math.pi * 0.78,
          math.pi * 0.56,
          false,
          stroke,
        );
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(s * 0.50, s * 0.74),
            width: s * 0.46,
            height: s * 0.46,
          ),
          -math.pi * 0.76,
          math.pi * 0.52,
          false,
          stroke,
        );
        canvas.drawCircle(Offset(s * 0.50, s * 0.76), s * 0.05, fill);
        canvas.drawLine(
          Offset(s * 0.18, s * 0.18),
          Offset(s * 0.82, s * 0.82),
          stroke,
        );

      case TyfsIconGlyph.refresh:
        canvas.drawArc(
          Rect.fromCircle(center: Offset(s * 0.50, s * 0.50), radius: s * 0.31),
          -math.pi * 0.25,
          math.pi * 1.55,
          false,
          stroke,
        );
        final arrow = Path()
          ..moveTo(s * 0.72, s * 0.18)
          ..lineTo(s * 0.75, s * 0.34)
          ..lineTo(s * 0.59, s * 0.32);
        canvas.drawPath(arrow, stroke);

      case TyfsIconGlyph.musicNote:
        canvas.drawCircle(Offset(s * 0.36, s * 0.72), s * 0.10, stroke);
        canvas.drawCircle(Offset(s * 0.68, s * 0.65), s * 0.10, stroke);
        canvas.drawLine(
          Offset(s * 0.46, s * 0.72),
          Offset(s * 0.46, s * 0.26),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.78, s * 0.65),
          Offset(s * 0.78, s * 0.20),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.46, s * 0.26),
          Offset(s * 0.78, s * 0.20),
          stroke,
        );

      case TyfsIconGlyph.trash:
        canvas.drawLine(
          Offset(s * 0.20, s * 0.28),
          Offset(s * 0.80, s * 0.28),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.38, s * 0.20),
          Offset(s * 0.62, s * 0.20),
          stroke,
        );
        final bin = Path()
          ..moveTo(s * 0.28, s * 0.28)
          ..lineTo(s * 0.32, s * 0.80)
          ..lineTo(s * 0.68, s * 0.80)
          ..lineTo(s * 0.72, s * 0.28);
        canvas.drawPath(bin, stroke);

      case TyfsIconGlyph.repeat:
      case TyfsIconGlyph.repeatOne:
        // Top path going right with arrowhead
        final topPath = Path()
          ..moveTo(s * 0.18, s * 0.44)
          ..lineTo(s * 0.18, s * 0.36)
          ..quadraticBezierTo(s * 0.18, s * 0.24, s * 0.30, s * 0.24)
          ..lineTo(s * 0.78, s * 0.24);
        canvas.drawPath(topPath, stroke);
        final topArrow = Path()
          ..moveTo(s * 0.66, s * 0.13)
          ..lineTo(s * 0.80, s * 0.24)
          ..lineTo(s * 0.66, s * 0.35);
        canvas.drawPath(topArrow, stroke);

        // Bottom path going left with arrowhead
        final botPath = Path()
          ..moveTo(s * 0.82, s * 0.56)
          ..lineTo(s * 0.82, s * 0.64)
          ..quadraticBezierTo(s * 0.82, s * 0.76, s * 0.70, s * 0.76)
          ..lineTo(s * 0.22, s * 0.76);
        canvas.drawPath(botPath, stroke);
        final botArrow = Path()
          ..moveTo(s * 0.34, s * 0.65)
          ..lineTo(s * 0.20, s * 0.76)
          ..lineTo(s * 0.34, s * 0.87);
        canvas.drawPath(botArrow, stroke);

        if (glyph == TyfsIconGlyph.repeatOne) {
          // Crisp miniature "1" in the center
          final onePath = Path()
            ..moveTo(s * 0.46, s * 0.44)
            ..lineTo(s * 0.51, s * 0.39)
            ..lineTo(s * 0.51, s * 0.61);
          canvas.drawPath(onePath, stroke);
        }

      case TyfsIconGlyph.copy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.34, s * 0.34, s * 0.48, s * 0.48),
            Radius.circular(s * 0.11),
          ),
          stroke,
        );
        final back = Path()
          ..moveTo(s * 0.28, s * 0.66)
          ..lineTo(s * 0.24, s * 0.66)
          ..quadraticBezierTo(s * 0.18, s * 0.66, s * 0.18, s * 0.60)
          ..lineTo(s * 0.18, s * 0.24)
          ..quadraticBezierTo(s * 0.18, s * 0.18, s * 0.24, s * 0.18)
          ..lineTo(s * 0.60, s * 0.18)
          ..quadraticBezierTo(s * 0.66, s * 0.18, s * 0.66, s * 0.24)
          ..lineTo(s * 0.66, s * 0.28);
        canvas.drawPath(back, stroke);

      case TyfsIconGlyph.close:
        canvas.drawLine(
          Offset(s * 0.24, s * 0.24),
          Offset(s * 0.76, s * 0.76),
          stroke,
        );
        canvas.drawLine(
          Offset(s * 0.76, s * 0.24),
          Offset(s * 0.24, s * 0.76),
          stroke,
        );

      case TyfsIconGlyph.libraryStack:
        // Left upright book/vinyl spine
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.14, s * 0.18, s * 0.20, s * 0.66),
            Radius.circular(s * 0.06),
          ),
          stroke,
        );
        // Middle upright spine (slightly shorter)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(s * 0.41, s * 0.26, s * 0.20, s * 0.58),
            Radius.circular(s * 0.06),
          ),
          stroke,
        );
        // Right angled leaning spine
        canvas.save();
        canvas.translate(s * 0.77, s * 0.55);
        canvas.rotate(-0.22);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: s * 0.17,
              height: s * 0.56,
            ),
            Radius.circular(s * 0.055),
          ),
          stroke,
        );
        canvas.restore();

      case TyfsIconGlyph.download:
        // Vertical arrow shaft + chevron head into bottom tray
        canvas.drawLine(
          Offset(s * 0.50, s * 0.16),
          Offset(s * 0.50, s * 0.64),
          stroke,
        );
        final head = Path()
          ..moveTo(s * 0.30, s * 0.46)
          ..lineTo(s * 0.50, s * 0.66)
          ..lineTo(s * 0.70, s * 0.46);
        canvas.drawPath(head, stroke);
        final tray = Path()
          ..moveTo(s * 0.18, s * 0.68)
          ..lineTo(s * 0.18, s * 0.80)
          ..quadraticBezierTo(s * 0.18, s * 0.86, s * 0.25, s * 0.86)
          ..lineTo(s * 0.75, s * 0.86)
          ..quadraticBezierTo(s * 0.82, s * 0.86, s * 0.82, s * 0.80)
          ..lineTo(s * 0.82, s * 0.68);
        canvas.drawPath(tray, stroke);

      case TyfsIconGlyph.checkCircle:
        canvas.drawCircle(Offset(s * 0.50, s * 0.50), s * 0.36, stroke);
        final check = Path()
          ..moveTo(s * 0.34, s * 0.51)
          ..lineTo(s * 0.46, s * 0.63)
          ..lineTo(s * 0.67, s * 0.39);
        canvas.drawPath(check, stroke);

      case TyfsIconGlyph.share:
        // Three nodes connected by two angled lines
        final r = s * 0.115;
        final left = Offset(s * 0.24, s * 0.50);
        final topRight = Offset(s * 0.74, s * 0.24);
        final bottomRight = Offset(s * 0.74, s * 0.76);
        canvas.drawLine(
          Offset(left.dx + r * 0.85, left.dy - r * 0.45),
          Offset(topRight.dx - r * 0.85, topRight.dy + r * 0.45),
          stroke,
        );
        canvas.drawLine(
          Offset(left.dx + r * 0.85, left.dy + r * 0.45),
          Offset(bottomRight.dx - r * 0.85, bottomRight.dy - r * 0.45),
          stroke,
        );
        canvas.drawCircle(left, r, stroke);
        canvas.drawCircle(topRight, r, stroke);
        canvas.drawCircle(bottomRight, r, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _TyfsIconPainter oldDelegate) {
    return oldDelegate.glyph != glyph ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
