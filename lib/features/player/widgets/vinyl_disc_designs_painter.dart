import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/models/player_appearance.dart';

/// Mathematically exact annular (donut) clipper that isolates the **outer
/// vinyl groove ring only** and cuts out the center album artwork label so
/// user-uploaded vinyl images/videos NEVER cover the center cover art.
class VinylOuterRingClipper extends CustomClipper<Path> {
  const VinylOuterRingClipper({
    required this.outerRadius,
    required this.innerRadius,
  });

  final double outerRadius;
  final double innerRadius;

  /// Pure geometric helper for testing & painting exact outer-ring boundaries.
  static Path buildAnnulusPath(
    Size size, {
    required double outerRadius,
    required double innerRadius,
  }) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final safeOuter = math.max(0.0, outerRadius);
    final safeInner = innerRadius.clamp(0.0, safeOuter);
    final path = Path()..fillType = PathFillType.evenOdd;
    if (safeOuter > 0) {
      path.addOval(Rect.fromCircle(center: center, radius: safeOuter));
    }
    if (safeInner > 0) {
      path.addOval(Rect.fromCircle(center: center, radius: safeInner));
    }
    return path;
  }

  @override
  Path getClip(Size size) => buildAnnulusPath(
        size,
        outerRadius: outerRadius,
        innerRadius: innerRadius,
      );

  @override
  bool shouldReclip(covariant VinylOuterRingClipper oldClipper) {
    return oldClipper.outerRadius != outerRadius ||
        oldClipper.innerRadius != innerRadius;
  }
}

/// Paints the static base material body for any of the 4 [VinylDiscDesign]
/// pressings inside `_EdgeVinylDiscPainter`.
void paintVinylDesignBaseWax({
  required Canvas canvas,
  required Offset center,
  required double radius,
  required double labelRadius,
  required Rect discRect,
  required VinylDiscDesign design,
  required Color neonAccent,
  required Color neonSoft,
  required bool isMinimal,
}) {
  switch (design) {
    case VinylDiscDesign.obsidianMaster:
      final basePaint = Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.18, -0.22),
          radius: 1.05,
          colors: [
            Color(0xFF1A1922),
            Color(0xFF0E0D13),
            Color(0xFF07070A),
            Color(0xFF14131B),
          ],
          stops: [0.0, 0.54, 0.86, 1.0],
        ).createShader(discRect);
      canvas.drawCircle(center, radius, basePaint);
      // Subtle cover-kissed satin undertone on upgraded obsidian master
      if (!isMinimal) {
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(-0.26, 0.24),
              radius: 0.98,
              colors: [
                neonAccent.withAlpha(20),
                Colors.transparent,
                neonSoft.withAlpha(14),
              ],
              stops: const [0.0, 0.55, 1.0],
            ).createShader(discRect),
        );
      }

    case VinylDiscDesign.pearlWhite:
      // Luminous pure-white 180g collector pressing with studio pearl sheen
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.18, -0.22),
            radius: 1.05,
            colors: [
              Color(0xFFFFFFFF),
              Color(0xFFF6F7FA),
              Color(0xFFE7E9F0),
              Color(0xFFFDFDFF),
            ],
            stops: [0.0, 0.48, 0.86, 1.0],
          ).createShader(discRect),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const SweepGradient(
            colors: [
              Color(0x38FFFFFF),
              Color(0x16B8C0D0),
              Color(0x42FFFFFF),
              Color(0x1AC4CBD8),
              Color(0x38FFFFFF),
            ],
            stops: [0.0, 0.24, 0.50, 0.76, 1.0],
            transform: GradientRotation(-0.55),
          ).createShader(discRect),
      );

    case VinylDiscDesign.liquidNebula:
      final coreAccent = isMinimal
          ? const Color(0xFFA78BFA)
          : Color.lerp(neonAccent, const Color(0xFFC084FC), 0.34)!;
      final deepAura = Color.lerp(const Color(0xFF130B22), coreAccent, 0.28)!;
      final midAura = Color.lerp(const Color(0xFF281842), coreAccent, 0.48)!;
      final pearlRim = Color.lerp(const Color(0xFFF3E4FF), neonSoft, 0.42)!;

      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.18, -0.24),
            radius: 1.06,
            colors: [
              midAura,
              deepAura,
              const Color(0xFF0D0818),
              Color.lerp(deepAura, pearlRim, 0.32)!,
            ],
            stops: const [0.0, 0.48, 0.82, 1.0],
          ).createShader(discRect),
      );
      // Subsurface translucent glow sweep inside dyed marble wax
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = SweepGradient(
            colors: [
              coreAccent.withAlpha(56),
              const Color(0xFFF472B6).withAlpha(32),
              Colors.transparent,
              pearlRim.withAlpha(48),
              const Color(0xFF38BDF8).withAlpha(34),
              coreAccent.withAlpha(56),
            ],
            stops: const [0.0, 0.20, 0.44, 0.64, 0.82, 1.0],
            transform: const GradientRotation(-0.4),
          ).createShader(discRect),
      );

    case VinylDiscDesign.gold24k:
      // Authentic spun 24K audiophile master pressing with conical metal anisotropy
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.12, -0.18),
            radius: 1.02,
            colors: [
              Color(0xFFF4D98B),
              Color(0xFFD6A442),
              Color(0xFF9C6E1E),
              Color(0xFFE7BD5F),
            ],
            stops: [0.0, 0.46, 0.84, 1.0],
          ).createShader(discRect),
      );
      // Conical brushed-gold metallic sweep reflections
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const SweepGradient(
            colors: [
              Color(0x78FFF6D4),
              Color(0x185C3A07),
              Color(0x90543406),
              Color(0x28D4A23C),
              Color(0x88FFF3C4),
              Color(0x7A4B2E05),
              Color(0x36F7D87E),
              Color(0x78FFF6D4),
            ],
            stops: [0.0, 0.14, 0.29, 0.45, 0.56, 0.74, 0.88, 1.0],
            transform: GradientRotation(-0.58),
          ).createShader(discRect),
      );

    case VinylDiscDesign.animeSakura:
      // Neo-Tokyo twilight indigo-crimson lacquer with sakura moonlit wash
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.22, -0.26),
            radius: 1.08,
            colors: [
              Color(0xFF47124C),
              Color(0xFF230B35),
              Color(0xFF10061F),
              Color(0xFF390F3B),
            ],
            stops: [0.0, 0.46, 0.82, 1.0],
          ).createShader(discRect),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const SweepGradient(
            colors: [
              Color(0x52FF4D8D),
              Color(0x34FFB7D5),
              Color(0x1810061F),
              Color(0x4438BDF8),
              Color(0x5AFF2E7E),
              Color(0x52FF4D8D),
            ],
            stops: [0.0, 0.22, 0.46, 0.66, 0.84, 1.0],
            transform: GradientRotation(-0.42),
          ).createShader(discRect),
      );

    case VinylDiscDesign.aestheticDream:
      // Ethereal pastel orchid, sunset peach, rose-quartz & mint silk lacquer
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.24, -0.22),
            radius: 1.06,
            colors: [
              Color(0xFFFDE2EE),
              Color(0xFFD9B6F8),
              Color(0xFFA7B8F0),
              Color(0xFFFFC5B8),
            ],
            stops: [0.0, 0.42, 0.78, 1.0],
          ).createShader(discRect),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const SweepGradient(
            colors: [
              Color(0x66FFB6A3),
              Color(0x52F9A8D4),
              Color(0x56C4B5FD),
              Color(0x5099F6E4),
              Color(0x58FDE68A),
              Color(0x66FFB6A3),
            ],
            stops: [0.0, 0.20, 0.42, 0.64, 0.82, 1.0],
            transform: GradientRotation(-0.48),
          ).createShader(discRect),
      );

    case VinylDiscDesign.astrophileCosmos:
      // Deep Hubble space void bathed in Carina/Orion ionized nebula clouds
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.18, -0.16),
            radius: 1.08,
            colors: [
              Color(0xFF14183A),
              Color(0xFF090C1F),
              Color(0xFF04050D),
              Color(0xFF0E1128),
            ],
            stops: [0.0, 0.48, 0.84, 1.0],
          ).createShader(discRect),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const SweepGradient(
            colors: [
              Color(0x563B1D7A),
              Color(0x4C0EA5E9),
              Color(0x1604050D),
              Color(0x4CDB2777),
              Color(0x3CF59E0B),
              Color(0x563B1D7A),
            ],
            stops: [0.0, 0.22, 0.44, 0.66, 0.84, 1.0],
            transform: GradientRotation(-0.55),
          ).createShader(discRect),
      );

    case VinylDiscDesign.neonGrooves:
      // Ultra-deep darkroom pitch-black virgin 180g vinyl base
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0.18, 0.14),
            radius: 1.04,
            colors: [
              Color(0xFF070A10),
              Color(0xFF030407),
              Color(0xFF010103),
              Color(0xFF050609),
            ],
            stops: [0.0, 0.46, 0.84, 1.0],
          ).createShader(discRect),
      );
      // Deep darkroom cobalt-cyan subsurface studio bounce along the reflection fan
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = const SweepGradient(
            colors: [
              Color(0x00000000),
              Color(0x280066CC),
              Color(0x4400B4FF),
              Color(0x220055AA),
              Color(0x00000000),
              Color(0x00000000),
              Color(0x1A0055AA),
              Color(0x00000000),
            ],
            stops: [0.0, 0.08, 0.18, 0.29, 0.38, 0.56, 0.66, 0.78],
            transform: GradientRotation(-0.12),
          ).createShader(discRect),
      );
  }
}

/// Paints design-specific physical surface details that physically **rotate**
/// with the spinning vinyl platter (painted once inside the rotating
/// `RepaintBoundary` -> zero per-frame CPU cost!).
void paintVinylDesignRotatingTexture({
  required Canvas canvas,
  required Offset center,
  required double discRadius,
  required double labelRadius,
  required VinylDiscDesign design,
  required Color neonAccent,
  required Color neonSoft,
  required int seed,
}) {
  final outerR = discRadius - 4.0;
  final innerR = labelRadius + 4.0;
  if (outerR <= innerR + 4.0) return;

  final rng = math.Random(seed ^ 0x3D91F5);
  canvas.save();
  // Restrict rotating wax textures strictly to the outer vinyl ring
  final annulus = VinylOuterRingClipper.buildAnnulusPath(
    Size(center.dx * 2, center.dy * 2),
    outerRadius: outerR,
    innerRadius: innerR,
  );
  canvas.clipPath(annulus);

  switch (design) {
    case VinylDiscDesign.obsidianMaster:
      // Subtle organic PVC pressing tonal sheen
      final waxRingR = (innerR + outerR) * 0.5;
      canvas.drawCircle(
        center,
        waxRingR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = outerR - innerR
          ..shader = const SweepGradient(
            colors: [
              Colors.transparent,
              Color(0x10FFFFFF),
              Colors.transparent,
              Color(0x12000000),
              Color(0x0CFFF8EC),
              Colors.transparent,
            ],
            stops: [0.0, 0.18, 0.36, 0.58, 0.78, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: outerR)),
      );

    case VinylDiscDesign.pearlWhite:
      // Whisper-fine satin-pearl sweep & concentric ivory micro-groove shimmer
      final pearlRingR = (innerR + outerR) * 0.5;
      canvas.drawCircle(
        center,
        pearlRingR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = outerR - innerR
          ..shader = const SweepGradient(
            colors: [
              Colors.transparent,
              Color(0x22FFFFFF),
              Colors.transparent,
              Color(0x1494A3B8),
              Color(0x1EFFFFFF),
              Colors.transparent,
            ],
            stops: [0.0, 0.16, 0.38, 0.58, 0.80, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: outerR)),
      );
      for (var i = 0; i < 18; i++) {
        final a = (i / 18) * math.pi * 2.0 + rng.nextDouble() * 0.14;
        final r = innerR + rng.nextDouble() * (outerR - innerR);
        final sweep = 0.22 + rng.nextDouble() * 0.48;
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: r),
          a,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.65 + rng.nextDouble() * 0.85
            ..color = (i.isEven
                    ? const Color(0xFFFFFFFF)
                    : const Color(0xFF9AA3B5))
                .withAlpha(i.isEven ? 95 : 42),
        );
      }

    case VinylDiscDesign.liquidNebula:
      // Hand-poured swirled liquid marble ribbons & pearl nebula plumes
      final swirlColors = <Color>[
        Color.lerp(neonAccent, const Color(0xFFF472B6), 0.35)!.withAlpha(118),
        Color.lerp(neonSoft, const Color(0xFFFDF2FF), 0.48)!.withAlpha(96),
        const Color(0xFF38BDF8).withAlpha(74),
        const Color(0xFF0A0614).withAlpha(122),
        Color.lerp(neonAccent, const Color(0xFFFFD166), 0.26)!.withAlpha(82),
      ];
      const ribbonCount = 16;
      for (var i = 0; i < ribbonCount; i++) {
        final baseAngle = (i / ribbonCount) * math.pi * 2.0 +
            rng.nextDouble() * 0.32;
        final sweep = 0.72 + rng.nextDouble() * 1.15;
        final rStart =
            innerR + (outerR - innerR) * (0.06 + rng.nextDouble() * 0.72);
        final rDrift = (rng.nextDouble() - 0.5) * (outerR - innerR) * 0.42;
        final path = Path();
        const segs = 24;
        for (var s = 0; s <= segs; s++) {
          final t = s / segs;
          final a = baseAngle + sweep * t;
          final wave = math.sin(t * math.pi * 2.0 + i) * 7.5;
          final r = (rStart + rDrift * t + wave).clamp(innerR, outerR);
          final px = center.dx + r * math.cos(a);
          final py = center.dy + r * math.sin(a);
          if (s == 0) {
            path.moveTo(px, py);
          } else {
            path.lineTo(px, py);
          }
        }
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.5 + rng.nextDouble() * 14.0
            ..strokeCap = StrokeCap.round
            ..color = swirlColors[i % swirlColors.length],
        );
      }
      // Fine champagne-pearl marble veining
      for (var v = 0; v < 10; v++) {
        final a0 = rng.nextDouble() * math.pi * 2.0;
        final r0 = innerR + rng.nextDouble() * (outerR - innerR);
        final sweep = 0.45 + rng.nextDouble() * 0.85;
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: r0),
          a0,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1 + rng.nextDouble() * 1.5
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFFFFF5FF).withAlpha(64 + rng.nextInt(46)),
        );
      }

    case VinylDiscDesign.gold24k:
      // Brushed metallic radial lacquer grain & master-stamper shimmer arcs
      for (var i = 0; i < 28; i++) {
        final a = (i / 28) * math.pi * 2.0 + rng.nextDouble() * 0.08;
        final r = innerR + rng.nextDouble() * (outerR - innerR);
        final sweep = 0.16 + rng.nextDouble() * 0.42;
        final isBright = i.isEven;
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: r),
          a,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.7 + rng.nextDouble() * 1.4
            ..color = (isBright
                    ? const Color(0xFFFFF7D1)
                    : const Color(0xFF4F3105))
                .withAlpha(isBright ? 58 : 48),
        );
      }

    case VinylDiscDesign.animeSakura:
      final ringSpan = outerR - innerR;
      final sc = (discRadius / 180.0).clamp(0.16, 1.45);
      final isMicro = discRadius < 36.0;

      // 1. Dynamic radial manga speedlines radiating outward
      final rayCount = isMicro ? 20 : 54;
      for (var i = 0; i < rayCount; i++) {
        final a = (i / rayCount) * math.pi * 2.0 + rng.nextDouble() * 0.04;
        final r0 = innerR + ringSpan * (0.04 + rng.nextDouble() * 0.45);
        final r1 = outerR - ringSpan * (rng.nextDouble() * 0.18);
        final isHot = i % 5 == 0;
        canvas.drawLine(
          Offset(center.dx + r0 * math.cos(a), center.dy + r0 * math.sin(a)),
          Offset(center.dx + r1 * math.cos(a), center.dy + r1 * math.sin(a)),
          Paint()
            ..color = (isHot
                    ? const Color(0xFFFFB7D5)
                    : const Color(0xFFFF4D8D))
                .withAlpha(isHot ? 74 : 38)
            ..strokeWidth = (isHot ? 1.6 : 0.85) * sc
            ..strokeCap = StrokeCap.round,
        );
      }

      // 2. Ben-Day manga halftone dot bands (skipped at micro swatch size)
      if (!isMicro) {
        for (var band = 0; band < 2; band++) {
          final bandR = innerR + ringSpan * (band == 0 ? 0.24 : 0.76);
          final dotCount = band == 0 ? 40 : 60;
          final dotRadius = (band == 0 ? 2.1 : 1.7) * sc;
          final dotPaint = Paint()
            ..color = (band == 0
                    ? const Color(0xFFFF5C9E)
                    : const Color(0xFF38BDF8))
                .withAlpha(78);
          for (var d = 0; d < dotCount; d++) {
            final a = (d / dotCount) * math.pi * 2.0 + band * 0.06;
            canvas.drawCircle(
              Offset(
                center.dx + bandR * math.cos(a),
                center.dy + bandR * math.sin(a),
              ),
              dotRadius,
              dotPaint,
            );
          }
        }
      }

      // 3. Cel-shaded glowing katana / moonlight energy slash arcs
      for (var s = 0; s < 2; s++) {
        final startA = s * math.pi + 0.35;
        final slashR = innerR + ringSpan * (s == 0 ? 0.52 : 0.44);
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: slashR),
          startA,
          1.25,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.2 * sc
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFFFF3B8D).withAlpha(115),
        );
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: slashR),
          startA + 0.06,
          1.08,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.9 * sc
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFFFFF0F6).withAlpha(220),
        );
      }

      // 4. Intricate 5-petal Sakura cherry blossoms drifting along the outer ring
      final blossomCount = isMicro ? 5 : 13;
      for (var b = 0; b < blossomCount; b++) {
        final a = (b / blossomCount) * math.pi * 2.0 + 0.22;
        final radialT = 0.22 + ((b * 37) % 100) / 100.0 * 0.60;
        final r = innerR + ringSpan * radialT;
        final pos = Offset(
          center.dx + r * math.cos(a),
          center.dy + r * math.sin(a),
        );
        final flowerSize = (isMicro ? 2.8 : (6.8 + (b % 3) * 3.1)) * sc;
        _drawSakuraBlossom(
          canvas,
          pos,
          flowerSize,
          rotation: a + b * 0.7,
          blushColor: b.isEven
              ? const Color(0xFFFFC1DC)
              : const Color(0xFFFF7EB6),
        );
      }

    case VinylDiscDesign.aestheticDream:
      final ringSpan = outerR - innerR;
      final sc = (discRadius / 180.0).clamp(0.16, 1.45);
      final isMicro = discRadius < 36.0;

      // 1. Flowing translucent pearl silk ribbons gliding smoothly around the disc
      for (var w = 0; w < 2; w++) {
        final ribbonPath = Path();
        final steps = isMicro ? 48 : 120;
        final baseR = innerR + ringSpan * (w == 0 ? 0.36 : 0.66);
        final amp = ringSpan * 0.13;
        for (var i = 0; i <= steps; i++) {
          final theta = (i / steps) * math.pi * 2.0;
          final r = baseR + math.sin(theta * 3.0 + w * 1.6) * amp;
          final px = center.dx + r * math.cos(theta);
          final py = center.dy + r * math.sin(theta);
          if (i == 0) {
            ribbonPath.moveTo(px, py);
          } else {
            ribbonPath.lineTo(px, py);
          }
        }
        ribbonPath.close();
        canvas.drawPath(
          ribbonPath,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = (w == 0 ? 9.5 : 6.5) * sc
            ..color = Colors.white.withAlpha(56),
        );
      }

      // 2. Iridescent dreamy glass bokeh bubbles with crescent highlights
      final orbCount = isMicro ? 5 : 14;
      for (var i = 0; i < orbCount; i++) {
        final a = (i / orbCount) * math.pi * 2.0 + 0.3;
        final r = innerR + ringSpan * (0.20 + ((i * 29) % 100) / 100.0 * 0.62);
        final pos = Offset(
          center.dx + r * math.cos(a),
          center.dy + r * math.sin(a),
        );
        final orbR = (isMicro ? 2.6 : (6.5 + (i % 4) * 3.4)) * sc;
        canvas.drawCircle(
          pos,
          orbR,
          Paint()..color = Colors.white.withAlpha(52),
        );
        canvas.drawCircle(
          pos,
          orbR,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.95 * sc
            ..color = const Color(0xFFFFF8FA).withAlpha(142),
        );
      }

      // 3. Fine-line rose-gold celestial rings, crescent moons & Y2K 4-point sparkles
      final goldStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.95 * sc
        ..color = const Color(0xFFFFF1D0).withAlpha(178);
      canvas.drawCircle(center, innerR + ringSpan * 0.50, goldStroke);

      final moonCount = isMicro ? 2 : 4;
      for (var m = 0; m < moonCount; m++) {
        final a = (m / moonCount) * math.pi * 2.0 + 0.4;
        final r = innerR + ringSpan * 0.50;
        _drawCrescentMoon(
          canvas,
          Offset(center.dx + r * math.cos(a), center.dy + r * math.sin(a)),
          (isMicro ? 2.8 : 7.8) * sc,
          rotation: a + 0.6,
          color: const Color(0xFFFFF7E2).withAlpha(228),
        );
      }

      final sparkleCount = isMicro ? 4 : 12;
      for (var s = 0; s < sparkleCount; s++) {
        final a = (s / sparkleCount) * math.pi * 2.0 + 0.8;
        final r = innerR + ringSpan * (s.isEven ? 0.28 : 0.74);
        _drawFourPointSparkle(
          canvas,
          Offset(center.dx + r * math.cos(a), center.dy + r * math.sin(a)),
          (isMicro ? 2.4 : (4.8 + (s % 3) * 2.2)) * sc,
          color: const Color(0xFFFFFFFF).withAlpha(225),
        );
      }

    case VinylDiscDesign.astrophileCosmos:
      final ringSpan = outerR - innerR;
      final sc = (discRadius / 180.0).clamp(0.16, 1.45);
      final isMicro = discRadius < 36.0;

      // 1. Swirling asymmetric Carina/Orion nebula dust clouds
      const nebulaClouds = <(double angle, double rFrac, double cloudR, Color col)>[
        (0.45, 0.52, 54.0, Color(0x644F46E5)),
        (1.15, 0.42, 46.0, Color(0x5E0EA5E9)),
        (2.35, 0.58, 52.0, Color(0x58DB2777)),
        (3.60, 0.46, 56.0, Color(0x4CF59E0B)),
        (4.85, 0.54, 48.0, Color(0x5E8B5CF6)),
        (5.65, 0.36, 42.0, Color(0x5422D3EE)),
      ];
      for (final cloud in nebulaClouds) {
        final r = innerR + ringSpan * cloud.$2;
        final pos = Offset(
          center.dx + r * math.cos(cloud.$1),
          center.dy + r * math.sin(cloud.$1),
        );
        final cr = cloud.$3 * sc;
        canvas.drawCircle(
          pos,
          cr,
          Paint()
            ..shader = RadialGradient(
              colors: [cloud.$4, cloud.$4.withAlpha(0)],
            ).createShader(Rect.fromCircle(center: pos, radius: cr)),
        );
      }

      // 2. Golden astrolabe & planetary orbital paths
      for (final frac in const <double>[0.30, 0.70]) {
        canvas.drawCircle(
          center,
          innerR + ringSpan * frac,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.85 * sc
            ..color = const Color(0xFFFDE68A).withAlpha(115),
        );
      }

      // 3. Multi-magnitude crisp starfield + James Webb 4-spike diffraction stars
      final starCount = isMicro ? 22 : 92;
      const starColors = <Color>[
        Color(0xFFFFFFFF),
        Color(0xFFBAE6FD),
        Color(0xFFFDE68A),
        Color(0xFFE9D5FF),
      ];
      for (var s = 0; s < starCount; s++) {
        final a = rng.nextDouble() * math.pi * 2.0;
        final r = innerR + rng.nextDouble() * ringSpan;
        final pos = Offset(
          center.dx + r * math.cos(a),
          center.dy + r * math.sin(a),
        );
        final col = starColors[s % starColors.length];
        final isBrightGiant = s < (isMicro ? 3 : 7);
        if (isBrightGiant) {
          _drawFourPointSparkle(
            canvas,
            pos,
            (isMicro ? 2.5 : (5.5 + (s % 3) * 2.2)) * sc,
            color: col.withAlpha(235),
          );
        } else {
          canvas.drawCircle(
            pos,
            (0.6 + rng.nextDouble() * 1.25) * sc,
            Paint()..color = col.withAlpha(120 + rng.nextInt(125)),
          );
        }
      }

      // 4. Miniature ringed Saturn + golden crescent moon along orbital rings
      final saturnR = innerR + ringSpan * 0.70;
      const saturnAngle = 0.92;
      _drawRingedSaturn(
        canvas,
        Offset(
          center.dx + saturnR * math.cos(saturnAngle),
          center.dy + saturnR * math.sin(saturnAngle),
        ),
        (isMicro ? 3.2 : 9.2) * sc,
        tilt: -0.42,
      );

      final moonR = innerR + ringSpan * 0.30;
      const moonAngle = 3.85;
      _drawCrescentMoon(
        canvas,
        Offset(
          center.dx + moonR * math.cos(moonAngle),
          center.dy + moonR * math.sin(moonAngle),
        ),
        (isMicro ? 2.4 : 6.8) * sc,
        rotation: moonAngle + 0.5,
        color: const Color(0xFFE0F2FE).withAlpha(232),
      );

      // 5. Atmospheric solar-eclipse corona arc hugging the dead-wax shoulder
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: innerR + 3.0 * sc),
        -1.15,
        1.85,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.6 * sc
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFBBF24).withAlpha(125),
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: innerR + 2.4 * sc),
        -1.05,
        1.65,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 * sc
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFFFBEB).withAlpha(220),
      );

    case VinylDiscDesign.neonGrooves:
      // Rotating subtle organic darkroom PVC pressing micro-variation
      // (main electric-cyan studio reflection & live crimson/amber trails are
      // painted in stationary/animated optical passes so lighting stays physical!)
      for (var i = 0; i < 6; i++) {
        final a = (i / 6) * math.pi * 2.0 + 0.35;
        final r = innerR + (outerR - innerR) * (0.18 + (i % 3) * 0.28);
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: r),
          a,
          0.42,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = const Color(0x1200B8FF),
        );
      }
  }

  canvas.restore();
}

/// Paints the signature **Neon Grooves** darkroom stationary surface:
/// pitch-black glossy LP valleys + razor-sharp concentric micro-grooves catching
/// an electric ice-cyan / cobalt studio key-light reflection fan.
void paintNeonGroovesCyanMicroGrooves({
  required Canvas canvas,
  required Offset center,
  required double radius,
  required double labelRadius,
  bool isMiniature = false,
}) {
  final innerR = labelRadius + (isMiniature ? 1.6 : 3.2);
  final outerR = radius - (isMiniature ? 1.2 : 2.2);
  final ringSpan = outerR - innerR;
  if (ringSpan <= 2.0) return;

  final sc = (radius / 180.0).clamp(0.16, 1.45);
  final discRect = Rect.fromCircle(center: center, radius: outerR);

  canvas.save();
  canvas.clipPath(
    VinylOuterRingClipper.buildAnnulusPath(
      Size(center.dx * 2, center.dy * 2),
      outerRadius: outerR,
      innerRadius: innerR,
    ),
  );

  // Soft electric-cyan ambient bloom in the mid-groove reflection cone
  canvas.drawCircle(
    center,
    outerR,
    Paint()
      ..blendMode = BlendMode.screen
      ..shader = const RadialGradient(
        center: Alignment(0.32, 0.28),
        radius: 0.74,
        colors: [
          Color(0x6E00C4FF),
          Color(0x320070D6),
          Color(0x00000000),
        ],
        stops: [0.0, 0.46, 1.0],
      ).createShader(discRect),
  );

  // Shared SweepGradient shader that lights individual micro-groove ridges in
  // razor-sharp electric ice-cyan across ~1:30–6:30 o'clock (plus soft opposing
  // cobalt bounce) while letting shadow zones fall into pure jet black.
  final cyanPrimaryShader = const SweepGradient(
    colors: [
      Color(0x06003066),
      Color(0x520090FF),
      Color(0xE824D6FF),
      Color(0xFFD6FAFF),
      Color(0xEC16C8FF),
      Color(0x5A007AD6),
      Color(0x06002244),
      Color(0x02000000),
      Color(0x340072C8),
      Color(0x6820C2FF),
      Color(0x24004E94),
      Color(0x02000000),
    ],
    stops: [
      0.0,
      0.06,
      0.135,
      0.195,
      0.26,
      0.34,
      0.41,
      0.56,
      0.62,
      0.68,
      0.75,
      0.84,
    ],
    transform: GradientRotation(-0.14),
  ).createShader(discRect);

  final cyanSoftShader = const SweepGradient(
    colors: [
      Color(0x04002244),
      Color(0x2E0078CC),
      Color(0x8818C6FF),
      Color(0xB490F0FF),
      Color(0x7200A6EC),
      Color(0x22005599),
      Color(0x00000000),
      Color(0x00000000),
      Color(0x1C005599),
      Color(0x3819B0FF),
      Color(0x00000000),
    ],
    stops: [
      0.0,
      0.065,
      0.145,
      0.205,
      0.275,
      0.35,
      0.43,
      0.57,
      0.63,
      0.69,
      0.78,
    ],
    transform: GradientRotation(-0.14),
  ).createShader(discRect);

  final ridgePaint = Paint()..style = PaintingStyle.stroke;
  final valleyPaint = Paint()
    ..style = PaintingStyle.stroke
    ..color = const Color(0xE0010103);

  final grooveCount = isMiniature ? 14 : 68;
  for (var i = 0; i < grooveCount; i++) {
    final norm = i / (grooveCount - 1);
    final r = innerR + ringSpan * norm;

    // Authentic LP track-gap silence valleys
    final isTrackGap = !isMiniature &&
        ((norm > 0.31 && norm < 0.332) || (norm > 0.69 && norm < 0.712));
    if (isTrackGap) {
      valleyPaint.strokeWidth = 1.5 * sc;
      canvas.drawCircle(center, r, valleyPaint);
      continue;
    }

    // Radial falloff: cyan studio reflection peaks crisply in mid grooves
    // (~22%..72% of outer ring) with subtle dark shadow trough right by the label
    final bandFocus = 1.0 - ((norm - 0.48).abs() * 1.15).clamp(0.0, 0.78);
    final dynamics = 0.52 +
        0.30 * math.sin(norm * 33.0 + 0.5) +
        0.18 * math.cos(norm * 73.0 - 0.4);

    if (i.isEven) {
      final isHotRidge = bandFocus > 0.52 && dynamics > 0.58;
      ridgePaint
        ..shader = isHotRidge ? cyanPrimaryShader : cyanSoftShader
        ..strokeWidth = (isMiniature ? 0.55 : (0.44 + dynamics * 0.48)) * sc;
      canvas.drawCircle(center, r, ridgePaint);
    } else {
      valleyPaint.strokeWidth = (isMiniature ? 0.48 : 0.62) * sc;
      canvas.drawCircle(center, r, valleyPaint);
    }
  }

  // Deep darkroom Fresnel vignette around extreme outer rim & dead-wax well
  canvas.drawCircle(
    center,
    outerR,
    Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0x9A010103),
          Color(0x00000000),
          Color(0x00000000),
          Color(0xB8010103),
        ],
        stops: [0.48, 0.57, 0.88, 1.0],
      ).createShader(discRect),
  );

  canvas.restore();
}

/// Paints the live animated **crimson-red & molten-amber** multi-groove neon
/// light streaks orbiting inside the vinyl grooves (exact match to reference).
///
/// At `phaseRadians == 0.0`, the arcs rest in the signature hero framing:
/// - Outer primary laser-crimson -> fiery orange -> molten-amber ribbon curving
///   across the outer rim (~11:00 -> 6:30) with its incandescent gold head at ~3:15
/// - Outer companion deep-crimson trail hugging the lower-right outer grooves
/// - Inner-mid molten-amber & fire-orange runner curving across ~5:30–8:00
void paintNeonGroovesLiveTrails({
  required Canvas canvas,
  required Offset center,
  required double discRadius,
  required double labelRadius,
  required double phaseRadians,
  bool isMiniature = false,
  bool paintOuterGroup = true,
  bool paintInnerGroup = true,
}) {
  final innerR = labelRadius + (isMiniature ? 1.6 : 3.2);
  final outerR = discRadius - (isMiniature ? 1.0 : 1.8);
  final ringSpan = outerR - innerR;
  if (ringSpan <= 2.0) return;

  final sc = (discRadius / 180.0).clamp(0.16, 1.45);

  canvas.save();
  canvas.clipPath(
    VinylOuterRingClipper.buildAnnulusPath(
      Size(center.dx * 2, center.dy * 2),
      outerRadius: outerR,
      innerRadius: innerR,
    ),
  );

  // 1 & 2. Outer ribbons + rim kiss (all rigidly rotate together at 2.35x platter angle)
  if (paintOuterGroup) {
    final outerPhase = phaseRadians * 2.35;
    _drawNeonGrooveRibbon(
      canvas: canvas,
      center: center,
      radius: innerR + ringSpan * 0.87,
      startAngle: -1.48 + outerPhase,
      sweepAngle: 3.35, // ~192 degrees
      scale: sc,
      isMiniature: isMiniature,
      bloomWidth: 16.5 * sc,
      coreWidth: 2.3 * sc,
      grooveSpacing: 2.4 * sc,
      bloomColors: const [
        Color(0x00FF0028),
        Color(0x48FF062C),
        Color(0x78FF2E1A),
        Color(0x94FF8A22),
        Color(0x64FF2424),
        Color(0x00FF0028),
      ],
      bloomStops: const [0.0, 0.22, 0.48, 0.68, 0.88, 1.0],
      coreColors: const [
        Color(0x00FF0028),
        Color(0xC8FF0832),
        Color(0xF5FF2A1C),
        Color(0xFFFF9828),
        Color(0xFFFFF5D0),
        Color(0xFFFF7A22),
        Color(0xD8FF0E34),
        Color(0x00FF0028),
      ],
      coreStops: const [0.0, 0.16, 0.36, 0.56, 0.66, 0.76, 0.90, 1.0],
      companionColors: const [
        Color(0x00FF0028),
        Color(0x78FF0832),
        Color(0xB8FF3C1C),
        Color(0xDCFFA030),
        Color(0x88FF1A32),
        Color(0x00FF0028),
      ],
      companionStops: const [0.0, 0.20, 0.46, 0.66, 0.86, 1.0],
    );

    // Outer Companion Deep-Crimson Trailing Streak (twin bottom-right red band)
    _drawNeonGrooveRibbon(
      canvas: canvas,
      center: center,
      radius: innerR + ringSpan * 0.77,
      startAngle: 0.55 + outerPhase,
      sweepAngle: 2.08, // ~119 degrees
      scale: sc,
      isMiniature: isMiniature,
      bloomWidth: 11.5 * sc,
      coreWidth: 1.75 * sc,
      grooveSpacing: 2.0 * sc,
      bloomColors: const [
        Color(0x00FF0028),
        Color(0x52FF062C),
        Color(0x7EFF182A),
        Color(0x58FF4A1C),
        Color(0x00FF0028),
      ],
      bloomStops: const [0.0, 0.25, 0.55, 0.82, 1.0],
      coreColors: const [
        Color(0x00FF0028),
        Color(0xC8FF0830),
        Color(0xFFFF1A36),
        Color(0xFFFF6E24),
        Color(0xD0FF0A32),
        Color(0x00FF0028),
      ],
      coreStops: const [0.0, 0.18, 0.48, 0.72, 0.88, 1.0],
      companionColors: const [
        Color(0x00FF0028),
        Color(0x80FF0832),
        Color(0xB8FF282E),
        Color(0x00FF0028),
      ],
      companionStops: const [0.0, 0.35, 0.70, 1.0],
    );

    // Subtle sympathetic crimson-amber rim kiss along the extreme outer edge
    if (!isMiniature) {
      final rimRect = Rect.fromCircle(center: center, radius: outerR - 0.8);
      canvas.drawArc(
        rimRect,
        -0.2 + outerPhase,
        1.75,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * sc
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: 0.0,
            endAngle: 1.75,
            colors: const [
              Color(0x00FF082E),
              Color(0x72FF1A32),
              Color(0x94FF9830),
              Color(0x00FF082E),
            ],
            stops: const [0.0, 0.35, 0.70, 1.0],
            transform: GradientRotation(-0.2 + outerPhase),
          ).createShader(rimRect),
      );
    }
  }

  // 3. Inner-Mid Molten-Amber & Fire-Orange Runner (rigidly rotates at 3.10x platter angle)
  if (paintInnerGroup) {
    final innerPhase = phaseRadians * 3.10;
    _drawNeonGrooveRibbon(
      canvas: canvas,
      center: center,
      radius: innerR + ringSpan * 0.25,
      startAngle: 0.78 + innerPhase,
      sweepAngle: 1.98, // ~113 degrees
      scale: sc,
      isMiniature: isMiniature,
      bloomWidth: 13.5 * sc,
      coreWidth: 2.0 * sc,
      grooveSpacing: 2.2 * sc,
      bloomColors: const [
        Color(0x00FF2A00),
        Color(0x4AFF1A2A),
        Color(0x86FF7A1C),
        Color(0x98FFB836),
        Color(0x44FF3814),
        Color(0x00FF2A00),
      ],
      bloomStops: const [0.0, 0.22, 0.52, 0.74, 0.90, 1.0],
      coreColors: const [
        Color(0x00FF2A00),
        Color(0xB8FF1C2C),
        Color(0xF0FF6818),
        Color(0xFFFFBC3E),
        Color(0xFFFFF8DC),
        Color(0xE8FF8C24),
        Color(0x00FF2A00),
      ],
      coreStops: const [0.0, 0.18, 0.42, 0.64, 0.76, 0.88, 1.0],
      companionColors: const [
        Color(0x00FF2A00),
        Color(0x74FF2E1E),
        Color(0xC0FF9A28),
        Color(0x96FFD062),
        Color(0x00FF2A00),
      ],
      companionStops: const [0.0, 0.28, 0.60, 0.80, 1.0],
    );
  }

  canvas.restore();
}

void _drawNeonGrooveRibbon({
  required Canvas canvas,
  required Offset center,
  required double radius,
  required double startAngle,
  required double sweepAngle,
  required double scale,
  required bool isMiniature,
  required double bloomWidth,
  required double coreWidth,
  required double grooveSpacing,
  required List<Color> bloomColors,
  required List<double> bloomStops,
  required List<Color> coreColors,
  required List<double> coreStops,
  required List<Color> companionColors,
  required List<double> companionStops,
}) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  final rot = GradientRotation(startAngle);

  final bloomShader = SweepGradient(
    startAngle: 0.0,
    endAngle: sweepAngle,
    colors: bloomColors,
    stops: bloomStops,
    transform: rot,
  ).createShader(rect);

  final coreShader = SweepGradient(
    startAngle: 0.0,
    endAngle: sweepAngle,
    colors: coreColors,
    stops: coreStops,
    transform: rot,
  ).createShader(rect);

  // Pass 1: Wide soft darkroom atmospheric neon bloom (zero MaskFilter.blur FBOs)
  final bloomPaint = Paint()
    ..style = PaintingStyle.stroke
    ..blendMode = BlendMode.screen
    ..strokeCap = StrokeCap.round
    ..shader = bloomShader;
  if (isMiniature) {
    bloomPaint.strokeWidth = bloomWidth;
    canvas.drawArc(rect, startAngle, sweepAngle, false, bloomPaint);
  } else {
    bloomPaint
      ..strokeWidth = bloomWidth * 2.15
      ..color = const Color(0x36FFFFFF);
    canvas.drawArc(rect, startAngle, sweepAngle, false, bloomPaint);

    bloomPaint
      ..strokeWidth = bloomWidth * 1.50
      ..color = const Color(0x52FFFFFF);
    canvas.drawArc(rect, startAngle, sweepAngle, false, bloomPaint);

    bloomPaint
      ..strokeWidth = bloomWidth * 0.95
      ..color = const Color(0x78FFFFFF);
    canvas.drawArc(rect, startAngle, sweepAngle, false, bloomPaint);

    bloomPaint
      ..strokeWidth = bloomWidth * 0.52
      ..color = const Color(0x96FFFFFF);
    canvas.drawArc(rect, startAngle, sweepAngle, false, bloomPaint);
  }

  // Pass 2: Tighter intense plasma halo (reuses coreShader, zero blur FBO)
  final corePaint = Paint()
    ..style = PaintingStyle.stroke
    ..blendMode = BlendMode.screen
    ..strokeCap = StrokeCap.round
    ..shader = coreShader;
  if (isMiniature) {
    corePaint
      ..strokeWidth = coreWidth * 2.5
      ..color = const Color(0xCCFFFFFF);
    canvas.drawArc(rect, startAngle, sweepAngle, false, corePaint);
  } else {
    corePaint
      ..strokeWidth = coreWidth * 3.8
      ..color = const Color(0x52FFFFFF);
    canvas.drawArc(rect, startAngle, sweepAngle, false, corePaint);

    corePaint
      ..strokeWidth = coreWidth * 2.1
      ..color = const Color(0x94FFFFFF);
    canvas.drawArc(rect, startAngle, sweepAngle, false, corePaint);
  }

  // Pass 3: Parallel individual glowing vinyl micro-groove filaments
  if (!isMiniature) {
    final compShader = SweepGradient(
      startAngle: 0.0,
      endAngle: sweepAngle,
      colors: companionColors,
      stops: companionStops,
      transform: rot,
    ).createShader(rect);
    final compPaint = Paint()
      ..style = PaintingStyle.stroke
      ..blendMode = BlendMode.screen
      ..strokeCap = StrokeCap.round
      ..shader = compShader;

    compPaint.strokeWidth = coreWidth * 0.56;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - grooveSpacing),
      startAngle + 0.06,
      sweepAngle - 0.12,
      false,
      compPaint,
    );
    compPaint.strokeWidth = coreWidth * 0.52;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius + grooveSpacing),
      startAngle + 0.04,
      sweepAngle - 0.08,
      false,
      compPaint,
    );
    compPaint.strokeWidth = coreWidth * 0.34;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - grooveSpacing * 2.0),
      startAngle + 0.16,
      sweepAngle - 0.30,
      false,
      compPaint,
    );
  }

  // Pass 4: Razor-sharp incandescent primary groove filament (reuses coreShader)
  corePaint
    ..strokeWidth = coreWidth
    ..color = const Color(0xFFFFFFFF);
  canvas.drawArc(rect, startAngle, sweepAngle, false, corePaint);
}

/// Zero-repaint GPU-rotated live light-trail layer for [VinylDiscDesign.neonGrooves].
///
/// Rasterizes the outer ribbon group (`2.35x` spin) and tightly-bounded inner
/// runner (`3.10x` spin) **once** into static [RepaintBoundary] textures and
/// rotates them purely on the GPU via [Transform.rotate] (0 CustomPainter
/// repaints/sec during playback, 0 Gaussian blur FBOs).
class NeonGrooveLiveTrailsLayer extends StatelessWidget {
  const NeonGrooveLiveTrailsLayer({
    required this.phaseListenable,
    required this.discRadius,
    required this.labelRadius,
    this.reduceMotion = false,
    super.key,
  });

  final ValueListenable<double> phaseListenable;
  final double discRadius;
  final double labelRadius;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final innerR = labelRadius + 3.2;
    final outerR = discRadius - 1.8;
    final ringSpan = math.max(0.0, outerR - innerR);
    final sc = (discRadius / 180.0).clamp(0.16, 1.45);
    final innerBoxRadius =
        math.min(discRadius, innerR + ringSpan * 0.25 + 18.0 * sc);

    final outerStatic = RepaintBoundary(
      child: CustomPaint(
        painter: _NeonGrooveStaticTrailsPainter(
          discRadius: discRadius,
          labelRadius: labelRadius,
          isOuterGroup: true,
        ),
      ),
    );

    final innerStatic = RepaintBoundary(
      child: CustomPaint(
        painter: _NeonGrooveStaticTrailsPainter(
          discRadius: discRadius,
          labelRadius: labelRadius,
          isOuterGroup: false,
        ),
      ),
    );

    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: reduceMotion
              ? outerStatic
              : ValueListenableBuilder<double>(
                  valueListenable: phaseListenable,
                  builder: (context, angle, child) => Transform.rotate(
                    angle: angle * 2.35,
                    child: child,
                  ),
                  child: outerStatic,
                ),
        ),
        SizedBox.square(
          dimension: innerBoxRadius * 2,
          child: reduceMotion
              ? innerStatic
              : ValueListenableBuilder<double>(
                  valueListenable: phaseListenable,
                  builder: (context, angle, child) => Transform.rotate(
                    angle: angle * 3.10,
                    child: child,
                  ),
                  child: innerStatic,
                ),
        ),
      ],
    );
  }
}

class _NeonGrooveStaticTrailsPainter extends CustomPainter {
  const _NeonGrooveStaticTrailsPainter({
    required this.discRadius,
    required this.labelRadius,
    required this.isOuterGroup,
  });

  final double discRadius;
  final double labelRadius;
  final bool isOuterGroup;

  @override
  void paint(Canvas canvas, Size size) {
    paintNeonGroovesLiveTrails(
      canvas: canvas,
      center: Offset(size.width * 0.5, size.height * 0.5),
      discRadius: discRadius,
      labelRadius: labelRadius,
      phaseRadians: 0.0,
      paintOuterGroup: isOuterGroup,
      paintInnerGroup: !isOuterGroup,
    );
  }

  @override
  bool shouldRepaint(covariant _NeonGrooveStaticTrailsPainter oldDelegate) {
    return oldDelegate.discRadius != discRadius ||
        oldDelegate.labelRadius != labelRadius ||
        oldDelegate.isOuterGroup != isOuterGroup;
  }
}

/// Live light-trail painter driven by `phaseListenable` for [VinylDiscDesign.neonGrooves].
/// Prefer [NeonGrooveLiveTrailsLayer] for zero-repaint GPU rotation during playback.
class NeonGrooveLiveTrailsPainter extends CustomPainter {
  const NeonGrooveLiveTrailsPainter({
    required this.phaseListenable,
    required this.center,
    required this.discRadius,
    required this.labelRadius,
    this.reduceMotion = false,
  }) : super(repaint: phaseListenable);

  final ValueListenable<double> phaseListenable;
  final Offset center;
  final double discRadius;
  final double labelRadius;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    paintNeonGroovesLiveTrails(
      canvas: canvas,
      center: center,
      discRadius: discRadius,
      labelRadius: labelRadius,
      phaseRadians: reduceMotion ? 0.0 : phaseListenable.value,
    );
  }

  @override
  bool shouldRepaint(covariant NeonGrooveLiveTrailsPainter oldDelegate) {
    return oldDelegate.phaseListenable != phaseListenable ||
        oldDelegate.center != center ||
        oldDelegate.discRadius != discRadius ||
        oldDelegate.labelRadius != labelRadius ||
        oldDelegate.reduceMotion != reduceMotion;
  }
}

void _drawSakuraBlossom(
  Canvas canvas,
  Offset center,
  double radius, {
  required double rotation,
  required Color blushColor,
}) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(rotation);
  final petalPaint = Paint()..color = blushColor.withAlpha(212);
  for (var p = 0; p < 5; p++) {
    canvas.save();
    canvas.rotate((p / 5) * math.pi * 2.0);
    final petal = Path()
      ..moveTo(0, 0)
      ..cubicTo(
        -radius * 0.44,
        -radius * 0.34,
        -radius * 0.40,
        -radius * 0.94,
        -radius * 0.10,
        -radius,
      )
      ..lineTo(0, -radius * 0.80) // classic sakura petal notch
      ..lineTo(radius * 0.10, -radius)
      ..cubicTo(
        radius * 0.40,
        -radius * 0.94,
        radius * 0.44,
        -radius * 0.34,
        0,
        0,
      )
      ..close();
    canvas.drawPath(petal, petalPaint);
    canvas.restore();
  }
  // Warm golden sakura stamen center
  canvas.drawCircle(
    Offset.zero,
    radius * 0.20,
    Paint()..color = const Color(0xFFFFE082).withAlpha(230),
  );
  canvas.restore();
}

void _drawFourPointSparkle(
  Canvas canvas,
  Offset center,
  double radius, {
  required Color color,
}) {
  final inner = radius * 0.22;
  final path = Path()
    ..moveTo(center.dx, center.dy - radius)
    ..quadraticBezierTo(
      center.dx + inner * 0.45,
      center.dy - inner * 0.45,
      center.dx + radius,
      center.dy,
    )
    ..quadraticBezierTo(
      center.dx + inner * 0.45,
      center.dy + inner * 0.45,
      center.dx,
      center.dy + radius,
    )
    ..quadraticBezierTo(
      center.dx - inner * 0.45,
      center.dy + inner * 0.45,
      center.dx - radius,
      center.dy,
    )
    ..quadraticBezierTo(
      center.dx - inner * 0.45,
      center.dy - inner * 0.45,
      center.dx,
      center.dy - radius,
    )
    ..close();
  canvas.drawPath(path, Paint()..color = color);
}

void _drawCrescentMoon(
  Canvas canvas,
  Offset center,
  double radius, {
  required double rotation,
  required Color color,
}) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(rotation);
  final outer = Path()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: radius));
  final cutout = Path()
    ..addOval(
      Rect.fromCircle(
        center: Offset(radius * 0.38, -radius * 0.14),
        radius: radius * 0.84,
      ),
    );
  final crescent = Path.combine(PathOperation.difference, outer, cutout);
  canvas.drawPath(crescent, Paint()..color = color);
  canvas.restore();
}

void _drawRingedSaturn(
  Canvas canvas,
  Offset center,
  double planetR, {
  required double tilt,
}) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(tilt);

  // Back ring half
  final ringRect = Rect.fromCenter(
    center: Offset.zero,
    width: planetR * 4.2,
    height: planetR * 1.25,
  );
  canvas.drawArc(
    ringRect,
    math.pi,
    math.pi,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = planetR * 0.30
      ..color = const Color(0xFFFDE68A).withAlpha(135),
  );

  // Illuminated planet sphere
  canvas.drawCircle(
    Offset.zero,
    planetR,
    Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.35, -0.35),
        colors: [
          Color(0xFFFFF3C4),
          Color(0xFFF59E0B),
          Color(0xFF78350F),
        ],
        stops: [0.0, 0.58, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: planetR)),
  );

  // Front ring half passing over planet equator
  canvas.drawArc(
    ringRect,
    0.0,
    math.pi,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = planetR * 0.32
      ..color = const Color(0xFFFFFBEB).withAlpha(205),
  );
  canvas.restore();
}

/// Resolves design-tuned inline rim & groove highlight colors so 24K Gold gets
/// diamond-cut gold bevels, Prism gets chrome-rainbow accents, and Liquid Marble
/// gets pearlescent-aura rims.
({Color rimAccent, Color grooveLight, Color grooveDark, Color deadWaxColor})
    resolveVinylDesignOpticalPalette({
  required VinylDiscDesign design,
  required Color neonSoft,
  required bool isMinimal,
}) {
  return switch (design) {
    VinylDiscDesign.obsidianMaster => (
        rimAccent: isMinimal
            ? const Color(0xFFE4E6EE)
            : Color.lerp(const Color(0xFFE8EAF4), neonSoft, 0.42)!,
        grooveLight: const Color(0xFFF6F4F0),
        grooveDark: Colors.black,
        deadWaxColor: const Color(0xFF050507),
      ),
    VinylDiscDesign.pearlWhite => (
        rimAccent: const Color(0xFFFFFFFF),
        grooveLight: const Color(0xFFFFFFFF),
        grooveDark: const Color(0xFF9AA2B2),
        deadWaxColor: const Color(0x58D5DAE5),
      ),
    VinylDiscDesign.liquidNebula => (
        rimAccent: Color.lerp(const Color(0xFFF5E6FF), neonSoft, 0.50)!,
        grooveLight: const Color(0xFFFFF5FF),
        grooveDark: const Color(0xFF0B0615),
        deadWaxColor: const Color(0x88110820),
      ),
    VinylDiscDesign.gold24k => (
        rimAccent: const Color(0xFFFFF1BA),
        grooveLight: const Color(0xFFFFF8DC),
        grooveDark: const Color(0xFF3E2605),
        deadWaxColor: const Color(0xAA785213),
      ),
    VinylDiscDesign.animeSakura => (
        rimAccent: const Color(0xFFFFD6E7),
        grooveLight: const Color(0xFFFFECF4),
        grooveDark: const Color(0xFF160521),
        deadWaxColor: const Color(0x991C0729),
      ),
    VinylDiscDesign.aestheticDream => (
        rimAccent: const Color(0xFFFFEDF4),
        grooveLight: const Color(0xFFFFFFFF),
        grooveDark: const Color(0xFF7C5A8A),
        deadWaxColor: const Color(0x52B892D6),
      ),
    VinylDiscDesign.astrophileCosmos => (
        rimAccent: const Color(0xFFE2ECFF),
        grooveLight: const Color(0xFFF0F7FF),
        grooveDark: const Color(0xFF03040A),
        deadWaxColor: const Color(0xBC050712),
      ),
    VinylDiscDesign.neonGrooves => (
        rimAccent: const Color(0xFFFF5A3C),
        grooveLight: const Color(0xFF42D4FF),
        grooveDark: const Color(0xFF010103),
        deadWaxColor: const Color(0xE8020204),
      ),
  };
}

/// Renders the user's custom image or muted looping video **strictly inside
/// the outer vinyl groove ring** (clipped via [VinylOuterRingClipper], leaving
/// the center album artwork label 100% untouched).
class VinylOuterMediaLayer extends StatefulWidget {
  const VinylOuterMediaLayer({
    required this.filePath,
    required this.kind,
    required this.revision,
    required this.diameter,
    required this.outerRadius,
    required this.innerRadius,
    required this.opacity,
    required this.isPlaying,
    required this.reduceMotion,
    this.videoControllerBuilder,
    super.key,
  });

  final String filePath;
  final VinylCustomMediaKind kind;
  final int revision;
  final double diameter;
  final double outerRadius;
  final double innerRadius;
  final double opacity;
  final bool isPlaying;
  final bool reduceMotion;
  final VideoPlayerController Function(String path)? videoControllerBuilder;

  @override
  State<VinylOuterMediaLayer> createState() => _VinylOuterMediaLayerState();
}

class _VinylOuterMediaLayerState extends State<VinylOuterMediaLayer> {
  VideoPlayerController? _videoController;
  VoidCallback? _videoListener;
  bool _videoReady = false;
  bool _firstFrameRendered = false;
  int _initSeq = 0;
  bool _visible = true;
  bool get _shouldPlay => _visible && widget.isPlaying && !widget.reduceMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (_visible == visible) return;
    _visible = visible;
    _syncVideoPlayback();
  }

  @override
  void initState() {
    super.initState();
    if (widget.kind == VinylCustomMediaKind.video) {
      unawaited(_initVideo());
    }
  }

  @override
  void didUpdateWidget(covariant VinylOuterMediaLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sourceChanged = oldWidget.filePath != widget.filePath ||
        oldWidget.kind != widget.kind ||
        oldWidget.revision != widget.revision;
    if (sourceChanged) {
      _disposeVideo();
      if (widget.kind == VinylCustomMediaKind.video) {
        unawaited(_initVideo());
      }
      return;
    }
    if (widget.kind == VinylCustomMediaKind.video && _videoReady) {
      _syncVideoPlayback();
    }
  }

  Future<void> _initVideo() async {
    final seq = ++_initSeq;
    if (kIsWeb || widget.filePath.trim().isEmpty) return;
    final file = File(widget.filePath);
    if (!file.existsSync()) return;

    VideoPlayerController? controller;
    try {
      controller = widget.videoControllerBuilder != null
          ? widget.videoControllerBuilder!(widget.filePath)
          : VideoPlayerController.file(
              file,
              videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
            );
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0.0);
      if (!mounted || seq != _initSeq) {
        unawaited(controller.dispose());
        return;
      }
      void onTick() {
        if (!mounted || _videoController != controller) return;
        if (!_firstFrameRendered &&
            controller!.value.isInitialized &&
            controller.value.position > Duration.zero) {
          setState(() => _firstFrameRendered = true);
        }
      }

      _videoController = controller;
      _videoListener = onTick;
      controller.addListener(onTick);
      setState(() {
        _videoReady = true;
        _firstFrameRendered = controller!.value.position > Duration.zero;
      });

      final shouldPlay = _shouldPlay;
      if (shouldPlay) {
        await controller.play();
      } else if (_visible && !_firstFrameRendered) {
        // Prime the first video frame silently so Android ExoPlayer pushes a
        // real decoded frame to the SurfaceTexture instead of leaving it blank
        // white while paused on cold start.
        await _primePausedFirstFrame(controller, seq);
      }
    } catch (_) {
      unawaited(controller?.dispose());
    }
  }

  Future<void> _primePausedFirstFrame(
    VideoPlayerController controller,
    int seq,
  ) async {
    final frameReady = Completer<bool>();
    void checkFrame() {
      if (!frameReady.isCompleted &&
          controller.value.position > Duration.zero) {
        frameReady.complete(true);
      }
    }

    controller.addListener(checkFrame);
    try {
      await controller.play();
      final decoded = await frameReady.future.timeout(
        const Duration(milliseconds: 280),
        onTimeout: () => controller.value.position > Duration.zero,
      );
      if (!mounted || seq != _initSeq || _videoController != controller) {
        return;
      }
      final stillPaused = !_shouldPlay;
      if (stillPaused && controller.value.isPlaying) {
        await controller.pause();
      }
      if (decoded && mounted && seq == _initSeq && !_firstFrameRendered) {
        setState(() => _firstFrameRendered = true);
      }
    } catch (_) {
      // Keep _firstFrameRendered false so the real vinyl pressing remains
      // visible instead of exposing an uninitialized white texture.
    } finally {
      controller.removeListener(checkFrame);
    }
  }

  void _syncVideoPlayback() {
    final ctrl = _videoController;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final shouldPlay = _shouldPlay;
    if (shouldPlay && !ctrl.value.isPlaying) {
      unawaited(ctrl.play());
    } else if (!shouldPlay && ctrl.value.isPlaying) {
      unawaited(ctrl.pause());
    } else if (_visible && !shouldPlay && !_firstFrameRendered) {
      unawaited(_primePausedFirstFrame(ctrl, _initSeq));
    }
  }

  void _disposeVideo() {
    _initSeq++;
    final ctrl = _videoController;
    final listener = _videoListener;
    _videoController = null;
    _videoListener = null;
    _videoReady = false;
    _firstFrameRendered = false;
    if (ctrl != null) {
      if (listener != null) {
        ctrl.removeListener(listener);
      }
      unawaited(ctrl.dispose());
    }
  }

  @override
  void dispose() {
    _disposeVideo();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.kind == VinylCustomMediaKind.none ||
        widget.filePath.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    Widget? mediaChild;
    var revealOpacity = 1.0;
    if (widget.kind == VinylCustomMediaKind.image) {
      final file = File(widget.filePath);
      if (!kIsWeb && file.existsSync()) {
        mediaChild = Image.file(
          file,
          key: ValueKey<String>(
            'vinyl_outer_image_${widget.filePath}_${widget.revision}',
          ),
          width: widget.diameter,
          height: widget.diameter,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      }
    } else if (widget.kind == VinylCustomMediaKind.video) {
      final ctrl = _videoController;
      if (_videoReady && ctrl != null && ctrl.value.isInitialized) {
        final vSize = ctrl.value.size;
        final vW = vSize.width > 0 ? vSize.width : 16.0;
        final vH = vSize.height > 0 ? vSize.height : 9.0;
        // Keep the VideoPlayer mounted so Android attaches the SurfaceTexture
        // and decodes frame 1, while staying invisible until a real frame is
        // ready (preventing the blank white disc flash on cold start).
        revealOpacity = _firstFrameRendered ? 1.0 : 0.0;
        mediaChild = SizedBox(
          key: ValueKey<String>(
            'vinyl_outer_video_${widget.filePath}_${widget.revision}',
          ),
          width: widget.diameter,
          height: widget.diameter,
          child: FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: vW,
              height: vH,
              child: VideoPlayer(ctrl),
            ),
          ),
        );
      }
    }

    if (mediaChild == null) return const SizedBox.shrink();

    return SizedBox(
      width: widget.diameter,
      height: widget.diameter,
      child: ClipPath(
        key: const Key('vinyl_outer_custom_media_ring'),
        clipper: VinylOuterRingClipper(
          outerRadius: widget.outerRadius,
          innerRadius: widget.innerRadius,
        ),
        child: AnimatedOpacity(
          duration: widget.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          opacity: (widget.opacity.clamp(0.35, 1.0)) * revealOpacity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              mediaChild,
              // Subtle physical wax rim darkening so custom media nests seamlessly
              // inside the 180g groove-guard shoulder and dead-wax well.
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        Colors.black.withAlpha(54),
                        Colors.transparent,
                        Colors.transparent,
                        Colors.black.withAlpha(88),
                      ],
                      stops: const [0.48, 0.58, 0.88, 1.0],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Miniature photorealistic vinyl disc swatch painter used in both the
/// Appearance selector and the floating Vinyl Design Studio modal.
class VinylDesignSwatchPainter extends CustomPainter {
  const VinylDesignSwatchPainter({
    required this.design,
    required this.accent,
  });

  final VinylDiscDesign design;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final r = math.min(size.width, size.height) * 0.47;
    final labelR = r * 0.44;
    final discRect = Rect.fromCircle(center: center, radius: r);
    final neonSoft = Color.lerp(accent, Colors.white, 0.36)!;

    paintVinylDesignBaseWax(
      canvas: canvas,
      center: center,
      radius: r,
      labelRadius: labelR,
      discRect: discRect,
      design: design,
      neonAccent: accent,
      neonSoft: neonSoft,
      isMinimal: false,
    );

    paintVinylDesignRotatingTexture(
      canvas: canvas,
      center: center,
      discRadius: r,
      labelRadius: labelR,
      design: design,
      neonAccent: accent,
      neonSoft: neonSoft,
      seed: design.index * 7919 + 42,
    );

    final palette = resolveVinylDesignOpticalPalette(
      design: design,
      neonSoft: neonSoft,
      isMinimal: false,
    );

    if (design == VinylDiscDesign.neonGrooves) {
      paintNeonGroovesCyanMicroGrooves(
        canvas: canvas,
        center: center,
        radius: r,
        labelRadius: labelR,
        isMiniature: true,
      );
      paintNeonGroovesLiveTrails(
        canvas: canvas,
        center: center,
        discRadius: r,
        labelRadius: labelR,
        phaseRadians: 0.0,
        isMiniature: true,
      );
    } else {
      // Compact concentric micro-grooves
      final groovePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.55;
      for (var i = 0; i < 8; i++) {
        final gr = labelR + 2.5 + ((r - labelR - 4.5) * (i / 8));
        groovePaint.color = i.isEven
            ? palette.grooveLight.withAlpha(36)
            : palette.grooveDark.withAlpha(72);
        canvas.drawCircle(center, gr, groovePaint);
      }

      // Crisp bowtie specular gleam
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = const SweepGradient(
            colors: [
              Colors.transparent,
              Color(0x5AFFFFFF),
              Colors.transparent,
              Colors.transparent,
              Color(0x38FFFFFF),
              Colors.transparent,
            ],
            stops: [0.0, 0.12, 0.24, 0.54, 0.64, 0.78],
            transform: GradientRotation(-0.62),
          ).createShader(discRect),
      );
    }

    // Luxury inline bevel rim
    canvas.drawCircle(
      center,
      r - 0.8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = palette.rimAccent.withAlpha(195),
    );

    // Center cover label medallion + steel spindle dot
    canvas.drawCircle(
      center,
      labelR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.25, -0.25),
          colors: [neonSoft, accent, const Color(0xFF1A1724)],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: labelR)),
    );
    canvas.drawCircle(
      center,
      labelR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.black.withAlpha(185),
    );
    canvas.drawCircle(
      center,
      math.max(1.8, r * 0.11),
      Paint()..color = const Color(0xFF0A0B0E),
    );
    canvas.drawCircle(
      center,
      math.max(1.0, r * 0.06),
      Paint()..color = const Color(0xFFE6EAF4),
    );
  }

  @override
  bool shouldRepaint(covariant VinylDesignSwatchPainter oldDelegate) {
    return oldDelegate.design != design || oldDelegate.accent != accent;
  }
}

/// Renders a bundled compressed WebP picture-disc artwork strictly inside the
/// **outer vinyl groove ring** (never covering the center album cover label),
/// nested smoothly beneath the translucent LP micro-grooves & specular sheen.
class VinylDesignArtworkRingLayer extends StatelessWidget {
  const VinylDesignArtworkRingLayer({
    required this.design,
    required this.diameter,
    required this.outerRadius,
    required this.innerRadius,
    super.key,
  });

  final VinylDiscDesign design;
  final double diameter;
  final double outerRadius;
  final double innerRadius;

  @override
  Widget build(BuildContext context) {
    final assetPath = design.artworkAssetPath;
    if (assetPath == null || assetPath.isEmpty) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: diameter,
      height: diameter,
      child: ClipPath(
        key: Key('vinyl_design_artwork_ring_${design.id}'),
        clipper: VinylOuterRingClipper(
          outerRadius: outerRadius,
          innerRadius: innerRadius,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              assetPath,
              width: diameter,
              height: diameter,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
            // Subtle physical groove-guard shoulder & dead-wax inner rim depth
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      Colors.black.withAlpha(56),
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withAlpha(82),
                    ],
                    stops: const [0.48, 0.57, 0.89, 1.0],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Unified miniature vinyl disc swatch widget that renders either the real
/// compressed WebP collector picture-disc artwork (for image-backed designs)
/// or [VinylDesignSwatchPainter] (for procedural wax designs).
class VinylDesignSwatchDisc extends StatelessWidget {
  const VinylDesignSwatchDisc({
    required this.design,
    required this.accent,
    this.size = 32,
    super.key,
  });

  final VinylDiscDesign design;
  final Color accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final assetPath = design.artworkAssetPath;
    if (assetPath == null || assetPath.isEmpty) {
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: VinylDesignSwatchPainter(
            design: design,
            accent: accent,
          ),
        ),
      );
    }

    final neonSoft = Color.lerp(accent, Colors.white, 0.36)!;
    final palette = resolveVinylDesignOpticalPalette(
      design: design,
      neonSoft: neonSoft,
      isMinimal: false,
    );
    final labelDiameter = size * 0.42;
    final spindleOuter = math.max(3.4, size * 0.11);
    final spindleInner = math.max(1.8, size * 0.055);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ClipOval(
            child: Image.asset(
              assetPath,
              width: size,
              height: size,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              cacheWidth: (size * 3).round().clamp(96, 320),
              errorBuilder: (_, __, ___) => CustomPaint(
                size: Size.square(size),
                painter: VinylDesignSwatchPainter(
                  design: design,
                  accent: accent,
                ),
              ),
            ),
          ),
          // Specular gleam + luxury rim bevel
          IgnorePointer(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const SweepGradient(
                  colors: [
                    Colors.transparent,
                    Color(0x48FFFFFF),
                    Colors.transparent,
                    Colors.transparent,
                    Color(0x2EFFFFFF),
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.12, 0.24, 0.54, 0.64, 0.78],
                  transform: GradientRotation(-0.62),
                ),
                border: Border.all(
                  color: palette.rimAccent.withAlpha(195),
                  width: size >= 60 ? 1.25 : 0.95,
                ),
              ),
            ),
          ),
          // Center label medallion + spindle
          Container(
            width: labelDiameter,
            height: labelDiameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.25, -0.25),
                colors: [neonSoft, accent, const Color(0xFF1A1724)],
                stops: const [0.0, 0.55, 1.0],
              ),
              border: Border.all(
                color: Colors.black.withAlpha(190),
                width: 0.9,
              ),
            ),
            child: Center(
              child: Container(
                width: spindleOuter,
                height: spindleOuter,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF0A0B0E),
                ),
                child: Center(
                  child: Container(
                    width: spindleInner,
                    height: spindleInner,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFE6EAF4),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
