import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../core/models/profile_avatars.dart';
import '../../core/theme/skift_theme.dart';
import 'inline_svg_icons.dart';
import 'jigg_icon.dart';
import 'tyfs_icons.dart';

/// Circular dark-glass or pure-white TYFS icon button matching the TYFS
/// top bar and onboarding controls, with optional live coral notification dot.
class TyfsCircleButton extends StatelessWidget {
  const TyfsCircleButton({
    required this.icon,
    required this.onTap,
    super.key,
    this.size = 42,
    this.iconSize = 19,
    this.inverted = false,
    this.showAlertDot = false,
    this.semanticLabel,
    this.backgroundColor,
    this.iconColor,
  });

  final TyfsIconGlyph icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final bool inverted;
  final bool showAlertDot;
  final String? semanticLabel;
  final Color? backgroundColor;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bg = backgroundColor ??
        (inverted ? tokens.pureControl : tokens.surfaceHigh);
    final fg = iconColor ??
        (inverted ? tokens.onPureControl : tokens.ink);

    final button = JiggTapRegion(
      enabled: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: inverted
                    ? null
                    : Border.all(
                        color: tokens.border.withAlpha(180),
                        width: 1,
                      ),
              ),
              child: Center(
                child: TyfsIcon(
                  icon,
                  size: iconSize,
                  color: fg,
                ),
              ),
            ),
            if (showAlertDot)
              Positioned(
                bottom: -4,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: tokens.coral,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: tokens.coral.withAlpha(180),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (semanticLabel == null) return button;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: button,
    );
  }
}

/// Signature TYFS curved dark sheet container with a subtle concave top dip
/// and centered pill grabber handle (seen on TYFS Dashboard & Overview screens).
class TyfsCurvedSheet extends StatelessWidget {
  const TyfsCurvedSheet({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 26, 16, 20),
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fill = color ?? tokens.sheet;

    return CustomPaint(
      painter: _CurvedSheetPainter(
        fillColor: fill,
        borderColor: tokens.border.withAlpha(140),
        handleColor: tokens.inkMuted.withAlpha(130),
      ),
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

class _CurvedSheetPainter extends CustomPainter {
  const _CurvedSheetPainter({
    required this.fillColor,
    required this.borderColor,
    required this.handleColor,
  });

  final Color fillColor;
  final Color borderColor;
  final Color handleColor;

  @override
  void paint(Canvas canvas, Size size) {
    const cornerR = 30.0;
    const dipDepth = 10.0;
    final midX = size.width / 2;

    final path = Path()
      ..moveTo(0, cornerR)
      ..quadraticBezierTo(0, 0, cornerR, 0)
      ..lineTo(midX - 58, 0)
      ..cubicTo(
        midX - 24,
        0,
        midX - 20,
        dipDepth,
        midX,
        dipDepth,
      )
      ..cubicTo(
        midX + 20,
        dipDepth,
        midX + 24,
        0,
        midX + 58,
        0,
      )
      ..lineTo(size.width - cornerR, 0)
      ..quadraticBezierTo(size.width, 0, size.width, cornerR)
      ..lineTo(size.width, size.height - cornerR)
      ..quadraticBezierTo(
        size.width,
        size.height,
        size.width - cornerR,
        size.height,
      )
      ..lineTo(cornerR, size.height)
      ..quadraticBezierTo(0, size.height, 0, size.height - cornerR)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Subtle pill grabber tucked just above the concave dip
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(midX, 3.5),
          width: 26,
          height: 3.2,
        ),
        const Radius.circular(999),
      ),
      Paint()..color = handleColor,
    );
  }

  @override
  bool shouldRepaint(covariant _CurvedSheetPainter oldDelegate) {
    return oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor;
  }
}

/// Signature TYFS diagonal-striped typography (as seen in "story" on Screen 1).
/// Uses pixel-exact 45-degree repeated bands (`ui.Gradient.linear`) so stripes
/// stay mathematically crisp at any word width, with optional contour hairline
/// and bottom fade.
class TyfsHatchedText extends StatelessWidget {
  const TyfsHatchedText(
    this.text, {
    required this.style,
    super.key,
    this.stripeColor = Colors.white,
    this.stripePeriod = 8.5,
    this.fadeBottom = true,
    this.showContour = true,
  });

  final String text;
  final TextStyle style;
  final Color stripeColor;
  final double stripePeriod;
  final bool fadeBottom;
  final bool showContour;

  @override
  Widget build(BuildContext context) {
    Widget hatched = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        return ui.Gradient.linear(
          Offset.zero,
          Offset(stripePeriod, stripePeriod),
          [
            stripeColor,
            stripeColor,
            Colors.transparent,
            Colors.transparent,
          ],
          const [0.0, 0.43, 0.43, 1.0],
          TileMode.repeated,
        );
      },
      child: Text(text, style: style),
    );

    if (showContour) {
      hatched = Stack(
        children: [
          ExcludeSemantics(
            child: Text(
              text,
              style: style.copyWith(
                color: null,
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 0.85
                  ..color = stripeColor.withAlpha(72),
              ),
            ),
          ),
          hatched,
        ],
      );
    }

    if (fadeBottom) {
      hatched = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) {
          return const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white,
              Color(0xE8FFFFFF),
              Color(0x5CFFFFFF),
            ],
            stops: [0.0, 0.58, 1.0],
          ).createShader(bounds);
        },
        child: hatched,
      );
    }

    return hatched;
  }
}

/// Diagonal-hatched fill bar used in TYFS comparison widgets (Coral Red card)
/// and harmonic spectrum charts.
class TyfsHatchedBar extends StatelessWidget {
  const TyfsHatchedBar({
    required this.height,
    required this.fraction,
    super.key,
    this.stripeColor = Colors.white,
    this.radius = 8,
  });

  final double height;
  final double fraction;
  final Color stripeColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final clamped = fraction.clamp(0.0, 1.0);
        final w = constraints.maxWidth * clamped;
        if (w <= 0.5) {
          return SizedBox(width: 0, height: height);
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            width: w,
            height: height,
            child: CustomPaint(
              painter: _DiagonalHatchPainter(
                color: stripeColor,
                spacing: 6.5,
                strokeWidth: 2.3,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DiagonalHatchPainter extends CustomPainter {
  const _DiagonalHatchPainter({
    required this.color,
    required this.spacing,
    required this.strokeWidth,
  });

  final Color color;
  final double spacing;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.square;

    for (var x = -size.height; x < size.width + size.height; x += spacing) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DiagonalHatchPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Signature TYFS Neon Magenta 10-lobe wavy scalloped seal card.
class TyfsScallopedSeal extends StatelessWidget {
  const TyfsScallopedSeal({
    required this.child,
    super.key,
    this.color = SkiftPalette.neonMagenta,
    this.size = 156,
    this.onTap,
  });

  final Widget child;
  final Color color;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _ScallopedSealPainter(color: color),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _ScallopedSealPainter extends CustomPainter {
  const _ScallopedSealPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseR = math.min(size.width, size.height) * 0.44;
    final amp = baseR * 0.11;
    const lobes = 10;
    const steps = 160;

    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * math.pi * 2;
      final r = baseR + amp * math.cos(lobes * theta);
      final pt = Offset(
        center.dx + r * math.cos(theta),
        center.dy + r * math.sin(theta),
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _ScallopedSealPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Sculpted luxury Hi-Res audio dial fusing TYFS's Sunny Yellow circular
/// silhouette with anodized champagne-gold metalwork, precision watchmaker
/// ticks, a recessed obsidian DAC core with luminous signal arc, and a glossy
/// ruby-coral enamel 24-bit jewel badge.
class TyfsDonutMetric extends StatelessWidget {
  const TyfsDonutMetric({
    required this.title,
    required this.centerValue,
    required this.satelliteLabel,
    super.key,
    this.subLabel = '96kHz',
    this.onTap,
    this.revealProgress = 1.0,
  });

  final String title;
  final String centerValue;
  final String satelliteLabel;
  final String subLabel;
  final VoidCallback? onTap;
  final double revealProgress;

  @override
  Widget build(BuildContext context) {
    final t = revealProgress.clamp(0.0, 1.0);
    final arcT = Curves.easeOutCubic.transform(t);
    final badgePulse =
        Curves.easeOutBack.transform(((t - 0.55) / 0.45).clamp(0.0, 1.0));
    final badgeScale = 0.92 + 0.08 * badgePulse;

    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x42FFD41F),
                blurRadius: 20,
                spreadRadius: -2,
                offset: Offset(0, 6),
              ),
              BoxShadow(
                color: Color(0x8A000000),
                blurRadius: 16,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final d = constraints.maxWidth;
              final coreSize = d * 0.49;
              final badgeSize = (d * 0.245).clamp(28.0, 35.0);

              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  // Machined anodized gold disc, chamfered bevel, radial ticks & glass glint
                  const Positioned.fill(
                    child: CustomPaint(
                      painter: _LuxuryHiResDialPainter(),
                    ),
                  ),

                  // Crisp engraved top label under 12-o'clock index pip
                  Positioned(
                    top: d * 0.135,
                    left: d * 0.17,
                    right: d * 0.17,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: SkiftTheme.display(
                          color: const Color(0xFF151208),
                          size: (d * 0.088).clamp(10.5, 13.5),
                          weight: FontWeight.w800,
                          height: 1.04,
                          letterSpacing: -0.35,
                          fontFamily: context.tokens.fontFamily,
                        ),
                      ),
                    ),
                  ),

                  // Recessed obsidian-carbon DAC core with luminous signal sweep
                  Positioned(
                    bottom: d * 0.11,
                    child: Container(
                      width: coreSize,
                      height: coreSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const RadialGradient(
                          center: Alignment(-0.32, -0.36),
                          radius: 0.92,
                          colors: [
                            Color(0xFF23232C),
                            Color(0xFF0E0E13),
                            Color(0xFF050507),
                          ],
                          stops: [0.0, 0.56, 1.0],
                        ),
                        border: Border.all(
                          color: const Color(0x66FFEFA0),
                          width: 1.1,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x9A000000),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                          BoxShadow(
                            color: Color(0x45FFF5B8),
                            blurRadius: 2,
                            offset: Offset(0, -1),
                          ),
                        ],
                      ),
                      child: CustomPaint(
                        painter: _ObsidianCoreRingPainter(sweepFactor: arcT),
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.all(coreSize * 0.16),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    centerValue,
                                    textAlign: TextAlign.center,
                                    style: SkiftTheme.mono(
                                      color: Colors.white,
                                      size: (d * 0.095).clamp(11.0, 14.5),
                                      weight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    subLabel,
                                    textAlign: TextAlign.center,
                                    style: SkiftTheme.mono(
                                      color: const Color(0xFFFFDF6B),
                                      size: (d * 0.056).clamp(6.8, 8.6),
                                      weight: FontWeight.w700,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Glossy ruby-coral enamel 24-bit jewel satellite pill (always visible)
                  Positioned(
                    right: d * 0.075,
                    top: d * 0.43,
                    child: Transform.scale(
                      scale: badgeScale.clamp(0.90, 1.06),
                      child: Container(
                        width: badgeSize,
                        height: badgeSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const RadialGradient(
                            center: Alignment(-0.35, -0.35),
                            radius: 0.88,
                            colors: [
                              Color(0xFFFF7266),
                              SkiftPalette.coralRed,
                              Color(0xFFB71515),
                            ],
                            stops: [0.0, 0.54, 1.0],
                          ),
                          border: Border.all(
                            color: Colors.white.withAlpha(155),
                            width: 1.1,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x99F23B3B),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                            BoxShadow(
                              color: Color(0x66000000),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                satelliteLabel,
                                style: SkiftTheme.mono(
                                  color: Colors.white,
                                  size: 8.5,
                                  weight: FontWeight.w800,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ),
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

class _LuxuryHiResDialPainter extends CustomPainter {
  const _LuxuryHiResDialPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Offset.zero & size;

    // 1. Satin-anodized champagne gold -> TYFS sunny yellow -> honey bronze base
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFF08A),
            SkiftPalette.sunnyYellow,
            Color(0xFFF3B300),
            Color(0xFFCF8700),
          ],
          stops: [0.0, 0.36, 0.74, 1.0],
        ).createShader(rect),
    );

    // 2. Soft off-center studio light bloom (satin metallic depth)
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.42, -0.48),
          radius: 0.78,
          colors: [
            Colors.white.withAlpha(115),
            Colors.white.withAlpha(20),
            Colors.transparent,
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(rect),
    );

    // 3. Subtle brushed-metal concentric lathe rings
    for (final factor in [0.94, 0.85, 0.76]) {
      canvas.drawCircle(
        center,
        radius * factor,
        Paint()
          ..color = const Color(0x16000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7,
      );
    }

    // 4. 36 fine audiophile / chronograph perimeter tick marks
    const ticks = 36;
    for (var i = 0; i < ticks; i++) {
      final angle = -math.pi / 2 + (i / ticks) * math.pi * 2;
      final isMajor = i % 3 == 0;
      final outerR = radius * 0.92;
      final innerR = radius * (isMajor ? 0.845 : 0.878);
      final p1 = Offset(
        center.dx + math.cos(angle) * innerR,
        center.dy + math.sin(angle) * innerR,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * outerR,
        center.dy + math.sin(angle) * outerR,
      );
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = Color(isMajor ? 0x5E1C1504 : 0x2E1C1504)
          ..strokeWidth = isMajor ? 1.25 : 0.8
          ..strokeCap = StrokeCap.round,
      );
    }

    // 5. Crisp 12-o'clock obsidian index jewel pip
    canvas.drawCircle(
      Offset(center.dx, center.dy - radius * 0.81),
      math.max(1.8, radius * 0.032),
      Paint()..color = const Color(0xFF151208),
    );

    // 6. Machined chamfered specular outer bezel rim
    canvas.drawCircle(
      center,
      radius - 0.9,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withAlpha(205),
            Colors.white.withAlpha(38),
            const Color(0x554E2F00),
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ObsidianCoreRingPainter extends CustomPainter {
  const _ObsidianCoreRingPainter({this.sweepFactor = 1.0});

  final double sweepFactor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;

    // Fine vinyl/DAC micro-groove inside the obsidian jewel
    canvas.drawCircle(
      center,
      r * 0.78,
      Paint()
        ..color = Colors.white.withAlpha(18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // Luminous 24-bit Hi-Res progress arc (Neon Magenta -> Soft Lavender -> Electric Violet)
    final sweep = (math.pi * 1.38) * sweepFactor.clamp(0.0, 1.0);
    if (sweep > 0.01) {
      final arcRect = Rect.fromCircle(center: center, radius: r * 0.86);
      canvas.drawArc(
        arcRect,
        -math.pi * 0.82,
        sweep,
        false,
        Paint()
          ..shader = const SweepGradient(
            startAngle: -math.pi * 0.85,
            endAngle: math.pi * 0.65,
            colors: [
              SkiftPalette.neonMagenta,
              SkiftPalette.softLavender,
              SkiftPalette.electricViolet,
            ],
          ).createShader(arcRect)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ObsidianCoreRingPainter oldDelegate) =>
      oldDelegate.sweepFactor != sweepFactor;
}

/// Signature TYFS Tangerine Orange vertical spectrum / bar card with a
/// diagonal-hatched peak bar and floating frosted pill tooltip.
class TyfsSpectrumBannerCard extends StatelessWidget {
  const TyfsSpectrumBannerCard({
    required this.title,
    required this.pillValue,
    required this.pillSubtitle,
    required this.seed,
    super.key,
    this.onTap,
    this.revealProgress = 1.0,
  });

  final String title;
  final String pillValue;
  final String pillSubtitle;
  final int seed;
  final VoidCallback? onTap;
  final double revealProgress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: SkiftPalette.tangerine,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(42),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          pillValue,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SkiftTheme.display(
                            color: Colors.white,
                            size: 13,
                            weight: FontWeight.w700,
                            height: 1.05,
                            letterSpacing: -0.3,
                            fontFamily: context.tokens.fontFamily,
                          ),
                        ),
                        Text(
                          pillSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SkiftTheme.mono(
                            color: Colors.white.withAlpha(215),
                            size: 8.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(34),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: TyfsIcon(
                      TyfsIconGlyph.arrowUpRight,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 56,
              width: double.infinity,
              child: CustomPaint(
                painter: _OrangeBarsPainter(
                  seed: seed,
                  revealProgress: revealProgress,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrangeBarsPainter extends CustomPainter {
  const _OrangeBarsPainter({
    required this.seed,
    this.revealProgress = 1.0,
  });

  final int seed;
  final double revealProgress;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 24;
    final step = size.width / count;
    final barW = math.max(3.5, step * 0.48);
    final whitePaint = Paint()..color = Colors.white;
    final softPaint = Paint()..color = Colors.white.withAlpha(115);
    final p = revealProgress.clamp(0.0, 1.0);

    for (var i = 0; i < count; i++) {
      // Bars stay visibly populated at a calm resting baseline and rise smoothly
      // in a staggered left-to-right harmonic wave on scroll-in.
      final delay = (i / (count - 1)) * 0.42;
      final localT = ((p - delay) / 0.58).clamp(0.0, 1.0);
      final eased = Curves.easeOutCubic.transform(localT);

      final amp = 0.24 +
          0.38 * (0.5 + 0.5 * math.sin(i * 0.58 + seed % 9)) +
          0.34 * (0.5 + 0.5 * math.cos(i * 1.24 + seed % 13));
      final targetH = (size.height * amp).clamp(10.0, size.height);
      final restH = math.max(barW * 1.5, targetH * 0.24);
      final h = restH + (targetH - restH) * eased;
      final left = i * step + (step - barW) / 2;
      final rect = Rect.fromLTWH(left, size.height - h, barW, h);
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(999));

      if (i == 16) {
        // Highlight diagonal-hatched pillar like TYFS Gross Margin chart
        canvas.save();
        canvas.clipRRect(rrect);
        canvas.drawRect(rect, softPaint);
        final hatch = Paint()
          ..color = Colors.white
          ..strokeWidth = 1.6;
        for (var y = rect.top - 10; y < rect.bottom + 10; y += 5) {
          canvas.drawLine(
            Offset(rect.left - 2, y),
            Offset(rect.right + 2, y + 6),
            hatch,
          );
        }
        canvas.restore();
      } else {
        canvas.drawRRect(rrect, i % 5 == 0 ? softPaint : whitePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _OrangeBarsPainter oldDelegate) =>
      oldDelegate.seed != seed || oldDelegate.revealProgress != revealProgress;
}

/// Signature TYFS Overview-style dark frequency spectrum chart (vertical solid
/// white capsules + diagonal-hatched vertical pillars + flowing neon-magenta
/// harmonic spline curve + checkerboard sparks). Used on Intro Slide 2 and
/// Live Radio Tuner.
class TyfsHarmonicOverviewChart extends StatelessWidget {
  const TyfsHarmonicOverviewChart({
    required this.seed,
    super.key,
    this.height = 178,
    this.accentColor = SkiftPalette.neonMagenta,
  });

  final int seed;
  final double height;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _HarmonicOverviewPainter(
          seed: seed,
          accentColor: accentColor,
          inkColor: tokens.ink,
          mutedColor: tokens.inkMuted,
        ),
      ),
    );
  }
}

class _HarmonicOverviewPainter extends CustomPainter {
  const _HarmonicOverviewPainter({
    required this.seed,
    required this.accentColor,
    required this.inkColor,
    required this.mutedColor,
  });

  final int seed;
  final Color accentColor;
  final Color inkColor;
  final Color mutedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Background faint horizontal striped pillars (left & right clusters)
    final thinBarPaint = Paint()
      ..color = mutedColor.withAlpha(70)
      ..strokeWidth = 1.2;

    for (final clusterX in [0.10, 0.28, 0.62, 0.78]) {
      final baseX = w * clusterX;
      final pillarH = h * (0.45 + 0.25 * math.sin(seed + clusterX * 10).abs());
      final topY = h * 0.14 + (h * 0.68 - pillarH) * 0.5;
      for (var y = topY; y < topY + pillarH; y += 4.2) {
        canvas.drawLine(
          Offset(baseX, y),
          Offset(baseX + 14, y - 3),
          thinBarPaint,
        );
      }
    }

    // 2. Signature solid white vertical capsules with subtle top-to-bottom fade
    final solidPositions = [0.22, 0.70];
    for (var i = 0; i < solidPositions.length; i++) {
      final cx = w * solidPositions[i];
      final barH = h * (i == 0 ? 0.52 : 0.60);
      final topY = h * (i == 0 ? 0.26 : 0.16);
      final rect = Rect.fromLTWH(cx, topY, 13, barH);
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [inkColor, inkColor.withAlpha(35)],
        ).createShader(rect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(999)),
        paint,
      );
    }

    // 3. Bold diagonal-striped accent capsules (TYFS COGS / Revenue bars)
    for (final spec in [(0.16, 0.44, 0.24), (0.63, 0.36, 0.28)]) {
      final rect = Rect.fromLTWH(w * spec.$1, h * spec.$2, 12, h * spec.$3);
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(999));
      canvas.save();
      canvas.clipRRect(rrect);
      final hatch = Paint()
        ..color = inkColor.withAlpha(220)
        ..strokeWidth = 2.0;
      for (var y = rect.top - 14; y < rect.bottom + 14; y += 5.5) {
        canvas.drawLine(
          Offset(rect.left - 3, y),
          Offset(rect.right + 3, y + 8),
          hatch,
        );
      }
      canvas.restore();
    }

    // 4. Tiny checkerboard spark accent (signature TYFS detail)
    final checkerPaint = Paint()..color = inkColor.withAlpha(210);
    const cell = 4.2;
    final checkOrigin = Offset(w * 0.44, h * 0.68);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 3; col++) {
        if ((row + col).isEven) {
          canvas.drawRect(
            Rect.fromLTWH(
              checkOrigin.dx + col * cell,
              checkOrigin.dy + row * cell,
              cell,
              cell,
            ),
            checkerPaint,
          );
        }
      }
    }

    // 5. Flowing thin Acid Lime spline wave curve
    final wavePath = Path();
    const samples = 48;
    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      final x = t * w;
      final y = h * 0.50 +
          math.sin(t * math.pi * 2.4 + seed * 0.5) * (h * 0.14) -
          t * (h * 0.16);
      if (i == 0) {
        wavePath.moveTo(x, y);
      } else {
        wavePath.lineTo(x, y);
      }
    }
    canvas.drawPath(
      wavePath,
      Paint()
        ..color = accentColor.withAlpha(190)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Subtle secondary echo curve
    final echoPath = Path();
    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      final x = t * w;
      final y = h * 0.56 +
          math.cos(t * math.pi * 2.1 + seed * 0.3) * (h * 0.11) -
          t * (h * 0.10);
      if (i == 0) {
        echoPath.moveTo(x, y);
      } else {
        echoPath.lineTo(x, y);
      }
    }
    canvas.drawPath(
      echoPath,
      Paint()
        ..color = inkColor.withAlpha(55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Glowing node dot on the lime curve
    final dotX = w * 0.24;
    final dotY = h * 0.50 +
        math.sin(0.24 * math.pi * 2.4 + seed * 0.5) * (h * 0.14) -
        0.24 * (h * 0.16);
    canvas.drawCircle(
      Offset(dotX, dotY),
      6,
      Paint()..color = accentColor.withAlpha(65),
    );
    canvas.drawCircle(
      Offset(dotX, dotY),
      2.6,
      Paint()..color = accentColor,
    );
  }

  @override
  bool shouldRepaint(covariant _HarmonicOverviewPainter oldDelegate) {
    return oldDelegate.seed != seed || oldDelegate.accentColor != accentColor;
  }
}

/// Editorial circular user avatar rendered cleanly with a subtle TYFS color ring.
///
/// Defaults to the custom Skift Guest Listener SVG profile icon when [initials]
/// is null or empty; pass explicit [initials] for text-monogram avatars.
class TyfsAvatarBadge extends StatelessWidget {
  const TyfsAvatarBadge({
    super.key,
    this.size = 40,
    this.initials,
    this.imageUrl,
    this.guestSvgAsset = kGuestProfileAvatarAsset,
    this.onTap,
  });

  final double size;
  final String? initials;
  final String? imageUrl;
  final String guestSvgAsset;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final monogram = initials?.trim() ?? '';
    final photoUrl = imageUrl?.trim() ?? '';
    final presetAsset = SkiftProfileAvatars.assetPathForUri(photoUrl);
    final localFilePath = SkiftProfileAvatars.localFilePathForUri(photoUrl);
    final ringWidth = size < 32 ? 1.5 : 2.0;
    final innerSize = math.max(0.0, size - ringWidth * 2);

    Widget buildFallback() {
      if (monogram.isEmpty) {
        return ClipOval(
          child: SizedBox(
            width: innerSize,
            height: innerSize,
            child: buildInlineOrAssetSvg(
              guestSvgAsset,
              size: innerSize,
            ),
          ),
        );
      }
      return Container(
        decoration: const BoxDecoration(
          color: SkiftPalette.darkSurface,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Text(
            monogram,
            style: SkiftTheme.display(
              color: Colors.white,
              size: size * 0.34,
              weight: FontWeight.w800,
              height: 1,
              letterSpacing: -0.4,
              fontFamily: context.tokens.fontFamily,
            ),
          ),
        ),
      );
    }

    final tokens = context.tokens;
    final List<Color>? ringColors = switch ((tokens.isMinimal, tokens.colorScheme)) {
      (false, AppColorScheme.emeraldGreen) => const [
          Color(0xFF8FF5B4),
          SkiftPalette.emeraldGreen,
          SkiftPalette.emeraldGreenDark,
        ],
      (false, AppColorScheme.orchidLilac) => const [
          SkiftPalette.softLavender,
          SkiftPalette.wordmarkLilac,
          SkiftPalette.electricViolet,
        ],
      _ => null,
    };

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(ringWidth),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: ringColors == null ? SkiftPalette.brandCream : null,
          gradient: ringColors == null
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: ringColors,
                ),
        ),
        child: presetAsset != null
            ? ClipOval(
                child: Image.asset(
                  presetAsset,
                  width: innerSize,
                  height: innerSize,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => buildFallback(),
                ),
              )
            : (localFilePath != null && !kIsWeb && File(localFilePath).existsSync()
                ? ClipOval(
                    child: Image.file(
                      File(localFilePath),
                      width: innerSize,
                      height: innerSize,
                      cacheWidth: (innerSize * 3).ceil().clamp(64, 256),
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, __, ___) => buildFallback(),
                    ),
                  )
                : (photoUrl.isNotEmpty && localFilePath == null
                    ? ClipOval(
                        child: CachedNetworkImage(
                          imageUrl: photoUrl,
                          width: innerSize,
                          height: innerSize,
                          memCacheWidth: (innerSize * 3).ceil().clamp(64, 256),
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          placeholder: (_, __) => buildFallback(),
                          errorWidget: (_, __, ___) => buildFallback(),
                        ),
                      )
                    : buildFallback())),
      ),
    );
  }
}
