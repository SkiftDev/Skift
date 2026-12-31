import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'classic_lab_style.dart';

import '../../../core/models/audio_fx_state.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import 'studio_fx_controls.dart';

/// Descriptor for a node in the Master OLED Signal-Flow Routing Bridge.
class StudioSignalNode {
  const StudioSignalNode({
    required this.code,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  final String code;
  final bool active;
  final Color accent;
  final VoidCallback onTap;
}

/// Recessed anti-reflective OLED Master Bus Meter & 8-Stage Signal Routing
/// Bridge inspired by Universal Audio Console and SSL Master Bus hardware.
class StudioSignalChainBridge extends StatelessWidget {
  const StudioSignalChainBridge({
    required this.fx,
    required this.isPlaying,
    required this.positionListenable,
    required this.trackDuration,
    required this.nodes,
    super.key,
  });

  final AudioFxState fx;
  final bool isPlaying;
  final ValueListenable<Duration> positionListenable;
  final Duration trackDuration;
  final List<StudioSignalNode> nodes;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Deterministic L/R stereo bus base drive derived from the DSP gain chain.
    final baseDrive = fx.masterBypass
        ? 0.58
        : (0.58 +
                (fx.bassGainDb.clamp(-6.0, 12.0) * 0.012) +
                (fx.trebleGainDb.clamp(-6.0, 12.0) * 0.008) +
                (fx.overdrive * 0.14) +
                (fx.compMakeupDb * 0.015) -
                (fx.estimatedGainReductionDb * 0.012))
            .clamp(0.22, 0.96);
    final panBias = fx.masterBypass ? 0.0 : fx.stereoPan * 0.18;

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF07060B) : const Color(0xFFE7E2F0),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: isDark
                ? Colors.white.withAlpha(22)
                : tokens.border.withAlpha(220),
            width: 0.75,
          ),
          boxShadow: isDark
              ? [
                  BoxShadow(
                    color: Colors.black.withAlpha(140),
                    blurRadius: 8,
                    spreadRadius: -2,
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Dual Stereo L/R 24-segment Peak/RMS Bus Bargraph (isolated repaint)
            Row(
              children: [
                Text(
                  'OUT L/R',
                  style: SkiftTheme.mono(
                    color: tokens.inkMuted,
                    size: 8.0,
                    weight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RepaintBoundary(
                    child: SizedBox(
                      height: 13,
                      child: ValueListenableBuilder<Duration>(
                        valueListenable: positionListenable,
                        builder: (context, pos, _) {
                          final totalMs = trackDuration.inMilliseconds;
                          final progress = totalMs > 0
                              ? (pos.inMilliseconds / totalMs).clamp(0.0, 1.0)
                              : (pos.inMilliseconds % 10000) / 10000.0;
                          final phase = progress * 140.0;
                          final leftLevel = isPlaying
                              ? (baseDrive *
                                      (0.86 +
                                          0.14 * math.sin(phase * 1.7 + 0.4)) *
                                      (1.0 - panBias))
                                  .clamp(0.08, 0.98)
                              : (fx.activeModuleCount > 0 && !fx.masterBypass
                                  ? (baseDrive * 0.46).clamp(0.12, 0.52)
                                  : 0.10);
                          final rightLevel = isPlaying
                              ? (baseDrive *
                                      (0.86 +
                                          0.14 * math.cos(phase * 1.3 + 1.1)) *
                                      (1.0 + panBias))
                                  .clamp(0.08, 0.98)
                              : (fx.activeModuleCount > 0 && !fx.masterBypass
                                  ? (baseDrive * 0.44).clamp(0.12, 0.50)
                                  : 0.10);
                          return CustomPaint(
                            painter: _StereoBusMeterPainter(
                              leftNorm: leftLevel,
                              rightNorm: rightLevel,
                              bypassed: fx.masterBypass,
                              accent: tokens.accent,
                              isDark: isDark,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  fx.masterBypass ? 'BYP' : '0dB',
                  style: SkiftTheme.mono(
                    color: fx.masterBypass
                        ? SkiftPalette.coralRed
                        : tokens.inkMuted,
                    size: 7.8,
                    weight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            // Interactive 8-Stage Signal Chain Routing Strip
            Row(
              children: [
                for (var i = 0; i < nodes.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 4,
                      height: 1,
                      color: (nodes[i - 1].active || nodes[i].active) &&
                              !fx.masterBypass
                          ? tokens.accent.withAlpha(135)
                          : (isDark
                              ? Colors.white.withAlpha(26)
                              : Colors.black.withAlpha(26)),
                    ),
                  Expanded(
                    child: _SignalStagePill(
                      node: nodes[i],
                      bypassed: fx.masterBypass,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SignalStagePill extends StatelessWidget {
  const _SignalStagePill({
    required this.node,
    required this.bypassed,
  });

  final StudioSignalNode node;
  final bool bypassed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lit = node.active && !bypassed;
    final readable = isDark
        ? node.accent
        : HSLColor.fromColor(node.accent)
            .withLightness(
              (HSLColor.fromColor(node.accent).lightness * 0.56)
                  .clamp(0.22, 0.40),
            )
            .toColor();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        node.onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 3.5),
        decoration: BoxDecoration(
          color: lit
              ? node.accent.withAlpha(isDark ? 36 : 30)
              : (isDark
                  ? Colors.white.withAlpha(8)
                  : Colors.white.withAlpha(155)),
          borderRadius: BorderRadius.circular(4.5),
          border: Border.all(
            color: lit
                ? readable.withAlpha(185)
                : (isDark
                    ? Colors.white.withAlpha(18)
                    : Colors.black.withAlpha(18)),
            width: lit ? 0.8 : 0.5,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 1.8,
              decoration: BoxDecoration(
                color: lit
                    ? readable
                    : (isDark
                        ? Colors.white.withAlpha(26)
                        : Colors.black.withAlpha(22)),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              node.code,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: SkiftTheme.mono(
                color: lit ? readable : tokens.inkMuted,
                size: 7.4,
                weight: lit ? FontWeight.w800 : FontWeight.w600,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StereoBusMeterPainter extends CustomPainter {
  const _StereoBusMeterPainter({
    required this.leftNorm,
    required this.rightNorm,
    required this.bypassed,
    required this.accent,
    required this.isDark,
  });

  final double leftNorm;
  final double rightNorm;
  final bool bypassed;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const segments = 24;
    const gap = 1.6;
    final segW = ((size.width - gap * (segments - 1)) / segments)
        .clamp(1.5, double.infinity);
    final rowH = (size.height - 2.2) / 2.0;

    void drawChannel(double y, double norm) {
      final litCount = (norm * segments).round().clamp(0, segments);
      for (var i = 0; i < segments; i++) {
        final x = i * (segW + gap);
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, segW, rowH),
          const Radius.circular(1.1),
        );
        final lit = i < litCount;
        final Color segColor;
        if (bypassed) {
          segColor = SkiftPalette.coralRed.withAlpha(165);
        } else if (i >= 20) {
          segColor = SkiftPalette.coralRed;
        } else if (i >= 15) {
          segColor = SkiftPalette.sunnyYellow;
        } else {
          segColor = accent;
        }
        canvas.drawRRect(
          rect,
          Paint()
            ..color = lit
                ? segColor
                : (isDark
                    ? Colors.white.withAlpha(18)
                    : Colors.black.withAlpha(18)),
        );
      }
    }

    drawChannel(0, leftNorm);
    drawChannel(rowH + 2.2, rightNorm);
  }

  @override
  bool shouldRepaint(covariant _StereoBusMeterPainter oldDelegate) {
    return oldDelegate.leftNorm != leftNorm ||
        oldDelegate.rightNorm != rightNorm ||
        oldDelegate.bypassed != bypassed ||
        oldDelegate.isDark != isDark;
  }
}

/// Studer / TP-7 inspired compact varispeed dual-reel telemetry & 1-tap speed
/// detent bar for the Tempo & Tape module.
class StudioTapeTransportStrip extends StatelessWidget {
  const StudioTapeTransportStrip({
    required this.speed,
    required this.tapeVarispeed,
    required this.wobble,
    required this.crackle,
    required this.accent,
    required this.onSpeedSelected,
    super.key,
  });

  final double speed;
  final bool tapeVarispeed;
  final double wobble;
  final double crackle;
  final Color accent;
  final ValueChanged<double> onSpeedSelected;

  static const _detents = <double>[0.80, 0.90, 1.00, 1.15, 1.25];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final studio = ClassicLabStyle.of(context);
    if (studio != null) {
      return Row(children: [
        for (final rate in _detents)
          Expanded(child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: (speed-rate).abs()<.015 ? tokens.classicControl : tokens.surface,
                foregroundColor: (speed-rate).abs()<.015 ? tokens.onClassicControl : tokens.ink,
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                onSpeedSelected(rate);
              },
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('${rate.toStringAsFixed(2)}×')),
            ),
          ),),
      ],);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: ClassicLabStyle.of(context) != null ? tokens.surface : isDark ? const Color(0xFF08070C) : const Color(0xFFEAE5F2),
        borderRadius: BorderRadius.circular(ClassicLabStyle.of(context) != null ? 19 : 9),
        border: Border.all(
          color: isDark
              ? Colors.white.withAlpha(20)
              : tokens.border.withAlpha(200),
          width: 0.65,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 22,
            child: CustomPaint(
              painter: _TapeReelsPainter(
                speed: speed,
                wobble: wobble,
                accent: accent,
                isDark: isDark,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tapeVarispeed ? 'VARISPEED' : 'TIME-STRETCH',
                style: SkiftTheme.mono(
                  color: tapeVarispeed ? accent : tokens.inkMuted,
                  size: 7.5,
                  weight: FontWeight.w800,
                ),
              ),
              Text(
                '${(speed * 30.0).toStringAsFixed(1)} IPS',
                style: SkiftTheme.mono(
                  color: tokens.ink,
                  size: 8.5,
                  weight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: SkiftScrollPhysics.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < _detents.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSpeedSelected(_detents[i]);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5.5,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (speed - _detents[i]).abs() < 0.015
                                ? accent.withAlpha(isDark ? 38 : 30)
                                : (isDark
                                    ? Colors.white.withAlpha(8)
                                    : Colors.white.withAlpha(170)),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: (speed - _detents[i]).abs() < 0.015
                                  ? accent.withAlpha(185)
                                  : tokens.border.withAlpha(140),
                              width: 0.6,
                            ),
                          ),
                          child: Text(
                            '${_detents[i].toStringAsFixed(2)}x',
                            style: SkiftTheme.mono(
                              color: (speed - _detents[i]).abs() < 0.015
                                  ? accent
                                  : tokens.inkMuted,
                              size: 7.8,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TapeReelsPainter extends CustomPainter {
  const _TapeReelsPainter({
    required this.speed,
    required this.wobble,
    required this.accent,
    required this.isDark,
  });

  final double speed;
  final double wobble;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height * 0.44;
    final left = Offset(r + 1, size.height / 2);
    final right = Offset(size.width - r - 1, size.height / 2);
    final strokeColor = isDark ? Colors.white60 : Colors.black54;

    // Tape path across capstan heads
    final tapePath = Path()
      ..moveTo(left.dx, left.dy + r * 0.85)
      ..quadraticBezierTo(
        size.width / 2,
        size.height - 1 + wobble * 3.0,
        right.dx,
        right.dy + r * 0.85,
      );
    canvas.drawPath(
      tapePath,
      Paint()
        ..color = accent.withAlpha(190)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final angleOffset = (speed - 1.0) * math.pi * 1.4;
    for (final c in [left, right]) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      canvas.drawCircle(c, 2.2, Paint()..color = accent);
      for (var k = 0; k < 3; k++) {
        final a = angleOffset + k * (math.pi * 2 / 3);
        canvas.drawLine(
          Offset(c.dx + math.cos(a) * 2.8, c.dy + math.sin(a) * 2.8),
          Offset(c.dx + math.cos(a) * (r - 1.5), c.dy + math.sin(a) * (r - 1.5)),
          Paint()
            ..color = strokeColor
            ..strokeWidth = 1.0,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TapeReelsPainter oldDelegate) {
    return oldDelegate.speed != speed ||
        oldDelegate.wobble != wobble ||
        oldDelegate.isDark != isDark;
  }
}

/// FabFilter Pro-R / Bricasti M7 style Convolution Impulse Response Decay Scope.
class StudioReverbIrScope extends StatelessWidget {
  const StudioReverbIrScope({
    required this.space,
    required this.wet,
    required this.decaySec,
    required this.preDelayMs,
    required this.hfDampingHz,
    required this.accent,
    super.key,
  });

  final ReverbSpaceType space;
  final double wet;
  final double decaySec;
  final double preDelayMs;
  final double hfDampingHz;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _OledScopeFrame(
      height: 46,
      leftTag: 'IR // ${space.label.toUpperCase()}',
      rightTag:
          'RT60 ${decaySec.toStringAsFixed(1)}s · PD ${preDelayMs.round()}ms',
      accent: accent,
      painter: _ReverbIrPainter(
        reverse: space == ReverbSpaceType.reverse,
        wet: wet,
        decayNorm: ((decaySec - 0.3) / 7.7).clamp(0.0, 1.0),
        preDelayNorm: (preDelayMs / 200.0).clamp(0.0, 1.0),
        brightNorm: ((hfDampingHz - 800.0) / 15200.0).clamp(0.0, 1.0),
        accent: accent,
        isDark: isDark,
      ),
    );
  }
}

class _ReverbIrPainter extends CustomPainter {
  const _ReverbIrPainter({
    required this.reverse,
    required this.wet,
    required this.decayNorm,
    required this.preDelayNorm,
    required this.brightNorm,
    required this.accent,
    required this.isDark,
  });

  final bool reverse;
  final double wet;
  final double decayNorm;
  final double preDelayNorm;
  final double brightNorm;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final baseY = size.height - 4.0;
    final startX = 8.0 + preDelayNorm * (size.width * 0.22);
    final tailW = (size.width - startX - 6.0).clamp(20.0, size.width);
    final ampScale = (0.28 + wet * 0.72) * (size.height - 15.0);

    // Dry impulse spike at x = 6
    canvas.drawLine(
      Offset(6, baseY),
      Offset(6, baseY - (size.height - 15.0) * 0.85),
      Paint()
        ..color = isDark ? Colors.white70 : Colors.black54
        ..strokeWidth = 1.4,
    );

    // Envelope path + reflection comb lines
    final path = Path()..moveTo(startX, baseY);
    const steps = 34;
    final rate = 1.4 + (1.0 - decayNorm) * 4.2;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = startX + tailW * t;
      final env = reverse
          ? math.pow(t, 2.2 - decayNorm * 1.1).toDouble()
          : math.exp(-rate * t);
      final ripple = 0.86 + 0.14 * math.sin(t * (14.0 + brightNorm * 22.0));
      final h = (ampScale * env * ripple).clamp(0.5, size.height - 12.0);
      path.lineTo(x, baseY - h);

      if (i % 2 == 0) {
        canvas.drawLine(
          Offset(x, baseY),
          Offset(x, baseY - h * 0.92),
          Paint()
            ..color = accent.withAlpha((35 + (brightNorm * 55).round()))
            ..strokeWidth = 1.0,
        );
      }
    }
    path
      ..lineTo(startX + tailW, baseY)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withAlpha(isDark ? 90 : 70),
            accent.withAlpha(10),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35,
    );
  }

  @override
  bool shouldRepaint(covariant _ReverbIrPainter oldDelegate) {
    return oldDelegate.reverse != reverse ||
        oldDelegate.wet != wet ||
        oldDelegate.decayNorm != decayNorm ||
        oldDelegate.preDelayNorm != preDelayNorm ||
        oldDelegate.brightNorm != brightNorm ||
        oldDelegate.isDark != isDark;
  }
}

/// Stereo Ping-Pong / Dual-Channel Echo Tap Visualizer for Stereo Delay.
class StudioDelayTapScope extends StatelessWidget {
  const StudioDelayTapScope({
    required this.pingPong,
    required this.mix,
    required this.timeMs,
    required this.feedback,
    required this.toneHz,
    required this.accent,
    super.key,
  });

  final bool pingPong;
  final double mix;
  final double timeMs;
  final double feedback;
  final double toneHz;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _OledScopeFrame(
      height: 44,
      leftTag: pingPong ? 'TAP // PING-PONG L⇄R' : 'TAP // STEREO LOCKED',
      rightTag: '${timeMs.round()}ms · FB ${(feedback * 100).round()}%',
      accent: accent,
      painter: _DelayTapPainter(
        pingPong: pingPong,
        mix: mix,
        timeNorm: ((timeMs - 20.0) / 980.0).clamp(0.0, 1.0),
        feedback: feedback,
        toneNorm: ((toneHz - 400.0) / 13600.0).clamp(0.0, 1.0),
        accent: accent,
        isDark: isDark,
      ),
    );
  }
}

class _DelayTapPainter extends CustomPainter {
  const _DelayTapPainter({
    required this.pingPong,
    required this.mix,
    required this.timeNorm,
    required this.feedback,
    required this.toneNorm,
    required this.accent,
    required this.isDark,
  });

  final bool pingPong;
  final double mix;
  final double timeNorm;
  final double feedback;
  final double toneNorm;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.58;
    canvas.drawLine(
      Offset(4, midY),
      Offset(size.width - 4, midY),
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(24)
            : Colors.black.withAlpha(22)
        ..strokeWidth = 0.8,
    );

    final spacing = 11.0 + timeNorm * 28.0;
    final maxAmp = (size.height * 0.34) * (0.30 + mix * 0.70);
    var amp = maxAmp;
    var tapIdx = 0;
    for (var x = 12.0; x < size.width - 8 && tapIdx < 12; x += spacing) {
      final alpha = (70 + (185 * (amp / (maxAmp + 0.001)))).round().clamp(30, 255);
      final paint = Paint()
        ..color = accent.withAlpha(alpha)
        ..strokeWidth = 2.6 + toneNorm * 1.4
        ..strokeCap = StrokeCap.round;

      if (!pingPong) {
        canvas.drawLine(Offset(x, midY - amp), Offset(x, midY + amp), paint);
      } else if (tapIdx.isEven) {
        canvas.drawLine(Offset(x, midY), Offset(x, midY - amp), paint);
      } else {
        canvas.drawLine(Offset(x, midY), Offset(x, midY + amp), paint);
      }
      amp *= (0.28 + feedback * 0.66);
      tapIdx++;
    }
  }

  @override
  bool shouldRepaint(covariant _DelayTapPainter oldDelegate) {
    return oldDelegate.pingPong != pingPong ||
        oldDelegate.mix != mix ||
        oldDelegate.timeNorm != timeNorm ||
        oldDelegate.feedback != feedback ||
        oldDelegate.toneNorm != toneNorm ||
        oldDelegate.isDark != isDark;
  }
}

/// Rhythmic LFO Gate Shaper & Stereo Auto-Pan Scope.
class StudioLfoGateScope extends StatelessWidget {
  const StudioLfoGateScope({
    required this.shape,
    required this.stutterDepth,
    required this.stutterRateHz,
    required this.panDepth,
    required this.panRateHz,
    required this.accent,
    super.key,
  });

  final StutterShape shape;
  final double stutterDepth;
  final double stutterRateHz;
  final double panDepth;
  final double panRateHz;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _OledScopeFrame(
      height: 44,
      leftTag: 'LFO // ${shape.id.toUpperCase()}',
      rightTag:
          '${stutterRateHz.toStringAsFixed(1)}Hz · PAN ${(panDepth * 100).round()}%',
      accent: accent,
      painter: _LfoGatePainter(
        shape: shape,
        depth: stutterDepth,
        rateNorm: ((stutterRateHz - 0.5) / 23.5).clamp(0.0, 1.0),
        panDepth: panDepth,
        panRateNorm: ((panRateHz - 0.1) / 9.9).clamp(0.0, 1.0),
        accent: accent,
        isDark: isDark,
      ),
    );
  }
}

class _LfoGatePainter extends CustomPainter {
  const _LfoGatePainter({
    required this.shape,
    required this.depth,
    required this.rateNorm,
    required this.panDepth,
    required this.panRateNorm,
    required this.accent,
    required this.isDark,
  });

  final StutterShape shape;
  final double depth;
  final double rateNorm;
  final double panDepth;
  final double panRateNorm;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const topY = 14.0;
    final botY = size.height - 4.0;
    final h = botY - topY;
    final cycles = 2.0 + rateNorm * 7.0;
    final effDepth = (0.20 + depth * 0.80).clamp(0.0, 1.0);

    final gatePath = Path();
    const samples = 84;
    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      final x = 6.0 + (size.width - 12.0) * t;
      final phase = (t * cycles) % 1.0;
      final raw = switch (shape) {
        StutterShape.square => phase < 0.5 ? 1.0 : 0.0,
        StutterShape.saw => 1.0 - phase,
        StutterShape.sine => 0.5 + 0.5 * math.sin(phase * math.pi * 2),
      };
      final yVal = 1.0 - effDepth * (1.0 - raw);
      final y = botY - h * yVal;
      if (i == 0) {
        gatePath.moveTo(x, y);
      } else {
        gatePath.lineTo(x, y);
      }
    }

    canvas.drawPath(
      gatePath,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    if (panDepth > 0.01) {
      final panPath = Path();
      final panCycles = 1.0 + panRateNorm * 4.0;
      for (var i = 0; i <= samples; i++) {
        final t = i / samples;
        final x = 6.0 + (size.width - 12.0) * t;
        final y = topY +
            h *
                0.5 *
                (1.0 - panDepth * math.sin(t * panCycles * math.pi * 2));
        if (i == 0) {
          panPath.moveTo(x, y);
        } else {
          panPath.lineTo(x, y);
        }
      }
      canvas.drawPath(
        panPath,
        Paint()
          ..color = SkiftPalette.iceCyan.withAlpha(190)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.15,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LfoGatePainter oldDelegate) {
    return oldDelegate.shape != shape ||
        oldDelegate.depth != depth ||
        oldDelegate.rateNorm != rateNorm ||
        oldDelegate.panDepth != panDepth ||
        oldDelegate.panRateNorm != panRateNorm ||
        oldDelegate.isDark != isDark;
  }
}

/// Harmonic Waveshaper, Bitcrush Quantizer & Chorus Doubler Scope.
class StudioWaveshaperScope extends StatelessWidget {
  const StudioWaveshaperScope({
    required this.overdrive,
    required this.bitcrusher,
    required this.chorusMix,
    required this.chorusRateHz,
    required this.accent,
    super.key,
  });

  final double overdrive;
  final double bitcrusher;
  final double chorusMix;
  final double chorusRateHz;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bits = (16 - (bitcrusher * 13).round()).clamp(3, 16);
    return _OledScopeFrame(
      height: 44,
      leftTag: 'THD // TUBE + ${bits}BIT',
      rightTag:
          'DRV ${(overdrive * 100).round()}% · CHO ${(chorusMix * 100).round()}%',
      accent: accent,
      painter: _WaveshaperPainter(
        overdrive: overdrive,
        bitcrusher: bitcrusher,
        chorusMix: chorusMix,
        chorusRateHz: chorusRateHz,
        accent: accent,
        isDark: isDark,
      ),
    );
  }
}

class _WaveshaperPainter extends CustomPainter {
  const _WaveshaperPainter({
    required this.overdrive,
    required this.bitcrusher,
    required this.chorusMix,
    required this.chorusRateHz,
    required this.accent,
    required this.isDark,
  });

  final double overdrive;
  final double bitcrusher;
  final double chorusMix;
  final double chorusRateHz;
  final Color accent;
  final bool isDark;

  double _tanh(double x) {
    final e2x = math.exp(2.0 * x.clamp(-10.0, 10.0));
    return (e2x - 1.0) / (e2x + 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final midY = 14.0 + (size.height - 18.0) * 0.5;
    final amp = (size.height - 20.0) * 0.46;
    const samples = 90;
    final driveGain = 1.0 + overdrive * 4.8;
    final quantSteps = bitcrusher > 0.02
        ? (2.0 + (1.0 - bitcrusher) * 14.0)
        : 0.0;

    Path buildWave(double phaseShift) {
      final p = Path();
      for (var i = 0; i <= samples; i++) {
        final t = i / samples;
        final x = 6.0 + (size.width - 12.0) * t;
        var s = math.sin(t * math.pi * 4.0 + phaseShift);
        s = _tanh(s * driveGain) / _tanh(driveGain);
        if (quantSteps > 0) {
          s = (s * quantSteps).round() / quantSteps;
        }
        final y = midY - s * amp;
        if (i == 0) {
          p.moveTo(x, y);
        } else {
          p.lineTo(x, y);
        }
      }
      return p;
    }

    if (chorusMix > 0.02) {
      canvas.drawPath(
        buildWave(0.45 + chorusRateHz * 0.15),
        Paint()
          ..color = SkiftPalette.electricViolet
              .withAlpha((70 + chorusMix * 140).round())
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    canvas.drawPath(
      buildWave(0.0),
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveshaperPainter oldDelegate) {
    return oldDelegate.overdrive != overdrive ||
        oldDelegate.bitcrusher != bitcrusher ||
        oldDelegate.chorusMix != chorusMix ||
        oldDelegate.chorusRateHz != chorusRateHz ||
        oldDelegate.isDark != isDark;
  }
}

/// Dual-Shelf Baxandall / Pultec Tone Curve Scope for Tone Shaper.
class StudioToneShelfScope extends StatelessWidget {
  const StudioToneShelfScope({
    required this.bassGainDb,
    required this.bassFreqHz,
    required this.trebleGainDb,
    required this.trebleFreqHz,
    required this.bassAccent,
    required this.trebleAccent,
    super.key,
  });

  final double bassGainDb;
  final double bassFreqHz;
  final double trebleGainDb;
  final double trebleFreqHz;
  final Color bassAccent;
  final Color trebleAccent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _OledScopeFrame(
      height: 44,
      leftTag: 'LOW ${bassFreqHz.round()}Hz',
      rightTag: 'HIGH ${(trebleFreqHz / 1000).toStringAsFixed(1)}kHz',
      accent: trebleAccent,
      painter: _ToneShelfPainter(
        bassGainDb: bassGainDb,
        bassFreqNorm: ((bassFreqHz - 50.0) / 150.0).clamp(0.0, 1.0),
        trebleGainDb: trebleGainDb,
        trebleFreqNorm: ((trebleFreqHz - 3000.0) / 9000.0).clamp(0.0, 1.0),
        bassAccent: bassAccent,
        trebleAccent: trebleAccent,
        isDark: isDark,
      ),
    );
  }
}

class _ToneShelfPainter extends CustomPainter {
  const _ToneShelfPainter({
    required this.bassGainDb,
    required this.bassFreqNorm,
    required this.trebleGainDb,
    required this.trebleFreqNorm,
    required this.bassAccent,
    required this.trebleAccent,
    required this.isDark,
  });

  final double bassGainDb;
  final double bassFreqNorm;
  final double trebleGainDb;
  final double trebleFreqNorm;
  final Color bassAccent;
  final Color trebleAccent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const topY = 14.0;
    final botY = size.height - 4.0;
    final zeroY = (topY + botY) * 0.5;
    final halfH = (botY - topY) * 0.46;

    canvas.drawLine(
      Offset(6, zeroY),
      Offset(size.width - 6, zeroY),
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(24)
            : Colors.black.withAlpha(24)
        ..strokeWidth = 0.8,
    );

    final lowPivot = 0.16 + bassFreqNorm * 0.18;
    final highPivot = 0.62 + trebleFreqNorm * 0.22;
    final curve = Path();
    const pts = 64;
    for (var i = 0; i <= pts; i++) {
      final t = i / pts;
      final x = 6.0 + (size.width - 12.0) * t;
      final lowShelf =
          1.0 / (1.0 + math.exp((t - lowPivot) * 14.0));
      final highShelf =
          1.0 / (1.0 + math.exp(-(t - highPivot) * 14.0));
      final db = (bassGainDb * lowShelf + trebleGainDb * highShelf)
          .clamp(-12.0, 12.0);
      final y = zeroY - (db / 12.0) * halfH;
      if (i == 0) {
        curve.moveTo(x, y);
      } else {
        curve.lineTo(x, y);
      }
    }

    canvas.drawPath(
      curve,
      Paint()
        ..shader = LinearGradient(
          colors: [bassAccent, trebleAccent],
        ).createShader(Offset.zero & size)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
  }

  @override
  bool shouldRepaint(covariant _ToneShelfPainter oldDelegate) {
    return oldDelegate.bassGainDb != bassGainDb ||
        oldDelegate.bassFreqNorm != bassFreqNorm ||
        oldDelegate.trebleGainDb != trebleGainDb ||
        oldDelegate.trebleFreqNorm != trebleFreqNorm ||
        oldDelegate.isDark != isDark;
  }
}

/// FabFilter Pro-C 2 / SSL Master Buss style side-by-side Transfer Knee Curve
/// and 20-segment Gain Reduction Bargraph for Dynamics Compressor.
class StudioCompTransferBridge extends StatelessWidget {
  const StudioCompTransferBridge({
    required this.thresholdDb,
    required this.ratio,
    required this.makeupDb,
    required this.mix,
    required this.grDb,
    required this.accent,
    super.key,
  });

  final double thresholdDb;
  final double ratio;
  final double makeupDb;
  final double mix;
  final double grDb;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const segments = 18;
    final litCount = ((grDb / 18.0) * segments).round().clamp(0, segments);

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: ClassicLabStyle.of(context) != null ? tokens.surface : isDark ? const Color(0xFF07060B) : const Color(0xFFE7E2F0),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? Colors.white.withAlpha(22)
              : tokens.border.withAlpha(210),
          width: 0.7,
        ),
      ),
      child: Row(
        children: [
          // Left: 1:1 / Ratio Transfer Knee Curve box
          Container(
            width: 56,
            height: 48,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withAlpha(7)
                  : Colors.white.withAlpha(150),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isDark
                    ? Colors.white.withAlpha(18)
                    : Colors.black.withAlpha(16),
                width: 0.6,
              ),
            ),
            child: CustomPaint(
              painter: _CompKneePainter(
                thresholdDb: thresholdDb,
                ratio: ratio,
                makeupDb: makeupDb,
                active: mix > 0.01,
                accent: accent,
                isDark: isDark,
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Right: Gain Reduction LED Bargraph + Telemetry
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      'GAIN REDUCTION',
                      style: SkiftTheme.mono(
                        color: tokens.inkMuted,
                        size: 8.2,
                        weight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      grDb <= 0.05
                          ? '0.0 dB'
                          : '-${grDb.toStringAsFixed(1)} dB',
                      style: SkiftTheme.mono(
                        color: litCount > 0
                            ? SkiftPalette.sunnyYellow
                            : tokens.inkMuted,
                        size: 9.2,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: List.generate(segments, (i) {
                    final lit = i < litCount;
                    final segColor = i >= 13
                        ? SkiftPalette.coralRed
                        : (i >= 7
                            ? SkiftPalette.sunnyYellow
                            : SkiftPalette.wordmarkLilac);
                    return Expanded(
                      child: Container(
                        height: 8,
                        margin: EdgeInsets.only(
                          right: i == segments - 1 ? 0 : 2.0,
                        ),
                        decoration: BoxDecoration(
                          color: lit
                              ? segColor
                              : (isDark
                                  ? Colors.white.withAlpha(16)
                                  : Colors.black.withAlpha(16)),
                          borderRadius: BorderRadius.circular(1.6),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final mark in const ['0', '-3', '-6', '-12', '-18'])
                      Text(
                        mark,
                        style: SkiftTheme.mono(
                          color: tokens.inkMuted.withAlpha(155),
                          size: 7.2,
                          weight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompKneePainter extends CustomPainter {
  const _CompKneePainter({
    required this.thresholdDb,
    required this.ratio,
    required this.makeupDb,
    required this.active,
    required this.accent,
    required this.isDark,
  });

  final double thresholdDb;
  final double ratio;
  final double makeupDb;
  final bool active;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 5.0;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;

    // 1:1 Unity reference diagonal
    canvas.drawLine(
      Offset(pad, pad + h),
      Offset(pad + w, pad),
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(24)
            : Colors.black.withAlpha(22)
        ..strokeWidth = 0.8,
    );

    double mapDbToX(double db) =>
        pad + ((db + 48.0) / 48.0).clamp(0.0, 1.0) * w;
    double mapDbToY(double db) =>
        pad + h - ((db + 48.0) / 48.0).clamp(0.0, 1.0) * h;

    final path = Path();
    const steps = 28;
    for (var i = 0; i <= steps; i++) {
      final inDb = -48.0 + (48.0 * i / steps);
      final over = inDb - thresholdDb;
      final outDb = (over <= 0 ? inDb : thresholdDb + over / ratio) +
          (active ? makeupDb * 0.7 : 0.0);
      final pt = Offset(mapDbToX(inDb), mapDbToY(outDb));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = active ? accent : (isDark ? Colors.white54 : Colors.black45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    final kneeOut = thresholdDb + (active ? makeupDb * 0.7 : 0.0);
    canvas.drawCircle(
      Offset(mapDbToX(thresholdDb), mapDbToY(kneeOut)),
      2.6,
      Paint()..color = active ? SkiftPalette.sunnyYellow : accent,
    );
  }

  @override
  bool shouldRepaint(covariant _CompKneePainter oldDelegate) {
    return oldDelegate.thresholdDb != thresholdDb ||
        oldDelegate.ratio != ratio ||
        oldDelegate.makeupDb != makeupDb ||
        oldDelegate.active != active ||
        oldDelegate.isDark != isDark;
  }
}

/// Interactive 2D XY Touch Pad for sweeping Resonant Filter Cutoff (X) and
/// Resonance Q (Y) simultaneously with one thumb.
class StudioFilterXyPad extends StatefulWidget {
  const StudioFilterXyPad({
    required this.filterType,
    required this.cutoffNorm,
    required this.resonanceQ,
    required this.cutoffLabel,
    required this.accent,
    required this.onChanged,
    super.key,
  });

  final SweepFilterType filterType;
  final double cutoffNorm;
  final double resonanceQ;
  final String cutoffLabel;
  final Color accent;
  final void Function(double cutoffNorm, double resonanceQ) onChanged;

  @override
  State<StudioFilterXyPad> createState() => _StudioFilterXyPadState();
}

class _StudioFilterXyPadState extends State<StudioFilterXyPad> {
  DateTime? _lastTapAt;
  bool _isInteracting = false;
  bool _hasDragged = false;
  Offset _downPos = Offset.zero;
  StudioScrollLockController? _heldScrollLock;

  void _acquireScrollLock() {
    if (_heldScrollLock != null) return;
    final lock = StudioScrollLockScope.maybeOf(context);
    if (lock != null) {
      lock.acquire();
      _heldScrollLock = lock;
    }
  }

  void _releaseScrollLock() {
    _heldScrollLock?.release();
    _heldScrollLock = null;
  }

  void _endInteraction() {
    _releaseScrollLock();
    if (_isInteracting) {
      setState(() {
        _isInteracting = false;
        _hasDragged = false;
      });
    }
  }

  @override
  void dispose() {
    _releaseScrollLock();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resNorm = ((widget.resonanceQ - 0.5) / 17.5).clamp(0.0, 1.0);
    final enabled = widget.filterType != SweepFilterType.off;

    return SizedBox(
      height: 82,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;

          void handleTouch(Offset local) {
            if (w <= 0 || h <= 0) return;
            final nextCut = (local.dx / w).clamp(0.0, 1.0);
            final nextResNorm = (1.0 - (local.dy / h)).clamp(0.0, 1.0);
            final nextQ = 0.5 + nextResNorm * 17.5;
            widget.onChanged(nextCut, nextQ);
          }

          return RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: <Type, GestureRecognizerFactory>{
              StudioImmediateTouchRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                      StudioImmediateTouchRecognizer>(
                () => StudioImmediateTouchRecognizer(debugOwner: this),
                (instance) {
                  instance
                    ..onDown = (e) {
                      _acquireScrollLock();
                      _downPos = e.localPosition;
                      _hasDragged = false;
                      HapticFeedback.selectionClick();
                      setState(() => _isInteracting = true);
                    }
                    ..onMove = (e) {
                      if (!_hasDragged &&
                          (e.localPosition - _downPos).distance >= 4.0) {
                        _hasDragged = true;
                      }
                      if (_hasDragged) {
                        handleTouch(e.localPosition);
                      }
                    }
                    ..onUp = (e) {
                      if (!_hasDragged) {
                        final now = DateTime.now();
                        if (_lastTapAt != null &&
                            now.difference(_lastTapAt!).inMilliseconds < 280) {
                          _lastTapAt = null;
                          HapticFeedback.lightImpact();
                          widget.onChanged(1.0, 1.0);
                        } else {
                          _lastTapAt = now;
                          handleTouch(e.localPosition);
                        }
                      }
                      _endInteraction();
                    }
                    ..onCancel = _endInteraction;
                },
              ),
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              decoration: BoxDecoration(
                color:
                    isDark ? const Color(0xFF07060B) : const Color(0xFFE7E2F0),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _isInteracting
                      ? widget.accent
                      : (enabled
                          ? widget.accent.withAlpha(150)
                          : (isDark
                              ? Colors.white.withAlpha(22)
                              : tokens.border.withAlpha(200))),
                  width: _isInteracting ? 1.15 : (enabled ? 0.85 : 0.65),
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _FilterXyPadPainter(
                        xNorm: widget.cutoffNorm.clamp(0.0, 1.0),
                        yNorm: resNorm,
                        enabled: enabled,
                        accent: widget.accent,
                        isDark: isDark,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 7,
                    top: 5,
                    child: IgnorePointer(
                      child: Text(
                        'XY // ${widget.filterType.label.toUpperCase()}',
                        style: SkiftTheme.mono(
                          color: enabled ? widget.accent : tokens.inkMuted,
                          size: 7.5,
                          weight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 7,
                    bottom: 5,
                    child: IgnorePointer(
                      child: Text(
                        '${widget.cutoffLabel} · Q ${widget.resonanceQ.toStringAsFixed(1)}',
                        style: SkiftTheme.mono(
                          color: tokens.ink.withAlpha(205),
                          size: 7.8,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FilterXyPadPainter extends CustomPainter {
  const _FilterXyPadPainter({
    required this.xNorm,
    required this.yNorm,
    required this.enabled,
    required this.accent,
    required this.isDark,
  });

  final double xNorm;
  final double yNorm;
  final bool enabled;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = isDark
          ? Colors.white.withAlpha(14)
          : Colors.black.withAlpha(14)
      ..strokeWidth = 0.7;

    for (var i = 1; i <= 3; i++) {
      final gx = size.width * (i / 4.0);
      final gy = size.height * (i / 4.0);
      canvas.drawLine(Offset(gx, 0), Offset(gx, size.height), gridPaint);
      canvas.drawLine(Offset(0, gy), Offset(size.width, gy), gridPaint);
    }

    final px = (6.0 + (size.width - 12.0) * xNorm).clamp(6.0, size.width - 6.0);
    final py = (8.0 + (size.height - 16.0) * (1.0 - yNorm))
        .clamp(8.0, size.height - 8.0);

    final crossColor = enabled
        ? accent.withAlpha(110)
        : (isDark ? Colors.white.withAlpha(45) : Colors.black.withAlpha(40));
    canvas.drawLine(
      Offset(px, 0),
      Offset(px, size.height),
      Paint()
        ..color = crossColor
        ..strokeWidth = 0.85,
    );
    canvas.drawLine(
      Offset(0, py),
      Offset(size.width, py),
      Paint()
        ..color = crossColor
        ..strokeWidth = 0.85,
    );

    if (enabled && isDark) {
      canvas.drawCircle(
        Offset(px, py),
        10,
        Paint()
          ..color = accent.withAlpha(75)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
    canvas.drawCircle(
      Offset(px, py),
      4.5,
      Paint()..color = enabled ? accent : Colors.grey,
    );
    canvas.drawCircle(
      Offset(px, py),
      1.8,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _FilterXyPadPainter oldDelegate) {
    return oldDelegate.xNorm != xNorm ||
        oldDelegate.yNorm != yNorm ||
        oldDelegate.enabled != enabled ||
        oldDelegate.isDark != isDark;
  }
}

/// Micro Harman target compensation curve glyph for Headphone AutoEQ cards.
class StudioAutoEqCurveGlyph extends StatelessWidget {
  const StudioAutoEqCurveGlyph({
    required this.seed,
    required this.selected,
    required this.accent,
    super.key,
  });

  final int seed;
  final bool selected;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: 34,
      height: 16,
      child: CustomPaint(
        painter: _AutoEqGlyphPainter(
          seed: seed,
          selected: selected,
          accent: accent,
          isDark: isDark,
        ),
      ),
    );
  }
}

class _AutoEqGlyphPainter extends CustomPainter {
  const _AutoEqGlyphPainter({
    required this.seed,
    required this.selected,
    required this.accent,
    required this.isDark,
  });

  final int seed;
  final bool selected;
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height * 0.55;
    final p = Path()..moveTo(0, mid + ((seed % 3) - 1) * 2.2);
    p.cubicTo(
      size.width * 0.28,
      mid - 4.0 - (seed % 2) * 1.8,
      size.width * 0.62,
      mid + 3.5,
      size.width,
      mid - 2.5 - ((seed + 1) % 2) * 2.0,
    );
    canvas.drawPath(
      p,
      Paint()
        ..color = selected
            ? accent
            : (isDark ? Colors.white38 : Colors.black38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _AutoEqGlyphPainter oldDelegate) {
    return oldDelegate.selected != selected || oldDelegate.isDark != isDark;
  }
}

class _OledScopeFrame extends StatelessWidget {
  const _OledScopeFrame({
    required this.height,
    required this.leftTag,
    required this.rightTag,
    required this.accent,
    required this.painter,
  });

  final double height;
  final String leftTag;
  final String rightTag;
  final Color accent;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: ClassicLabStyle.of(context) != null ? height + 26 : height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: ClassicLabStyle.of(context) != null ? tokens.surface : isDark ? const Color(0xFF07060B) : const Color(0xFFE7E2F0),
        borderRadius: BorderRadius.circular(ClassicLabStyle.of(context) != null ? 19 : 9),
        border: Border.all(
          color: isDark
              ? Colors.white.withAlpha(20)
              : tokens.border.withAlpha(205),
          width: 0.65,
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            top: ClassicLabStyle.of(context) != null ? 15 : 0,
            child: CustomPaint(painter: painter),
          ),
          Positioned(
            left: 7,
            top: 3.5,
            right: 7,
            child: IgnorePointer(
              child: Row(
                children: [
                  Text(
                    leftTag,
                    style: SkiftTheme.mono(
                      color: accent.withAlpha(220),
                      size: ClassicLabStyle.of(context) != null ? 9.0 : 7.4,
                      weight: FontWeight.w800,
                      letterSpacing: 0.35,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    rightTag,
                    style: SkiftTheme.mono(
                      color: tokens.inkMuted,
                      size: ClassicLabStyle.of(context) != null ? 9.0 : 7.4,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
