part of '../deck_screen.dart';

extension _ToolPalette on _SoundLabSection {
  Color get tint => switch (this) {
        _SoundLabSection.equalizer => const Color(0xffacdfff),
        _SoundLabSection.systemEq => const Color(0xffbbcfff),
        _SoundLabSection.tempo => const Color(0xffffcc97),
        _SoundLabSection.pitch => const Color(0xffffbad2),
        _SoundLabSection.reverb => const Color(0xffacecd7),
        _SoundLabSection.delay => const Color(0xffc5b6ff),
        _SoundLabSection.stutter => const Color(0xffffb9d7),
        _SoundLabSection.drive => const Color(0xffffbe99),
        _SoundLabSection.tone => const Color(0xffffdc90),
        _SoundLabSection.compressor => const Color(0xffc1e6b5),
        _SoundLabSection.spatial => const Color(0xffc4baff),
        _SoundLabSection.autoeq => const Color(0xffa2e6eb),
      };
  Color get ink => Color.lerp(tint, const Color(0xff140e24), .82)!;
}

class _Adjustment {
  const _Adjustment(
    this.title,
    this.label,
    this.value,
    this.min,
    this.max,
    this.step,
    this.update,
  );
  final String title, label;
  final double value, min, max, step;
  final ValueChanged<double> update;

  void nudge(int direction) {
    HapticFeedback.selectionClick();
    final next = ((value + direction * step) * 1000).round() / 1000;
    update(next.clamp(min, max));
  }
}

class _ToolPanel extends StatelessWidget {
  const _ToolPanel({
    required this.section,
    required this.fx,
    required this.ctrl,
    required this.sys,
    required this.still,
  });
  final _SoundLabSection section;
  final AudioFxState fx;
  final AudioFxNotifier ctrl;
  final SystemEqualizerState sys;
  final bool still;

  _Adjustment? get adjustment {
    _Adjustment mix(String label, double value, ValueChanged<double> update) =>
        _Adjustment(
          label,
          '${(value * 100).round()}%',
          value,
          0,
          1,
          .05,
          update,
        );
    return switch (section) {
      _SoundLabSection.tempo => _Adjustment(
          'Speed',
          '${fx.speed.toStringAsFixed(2)}×',
          fx.speed,
          .25,
          2.5,
          .05,
          ctrl.setSpeed,
        ),
      _SoundLabSection.pitch => _Adjustment(
          'Semitones',
          '${fx.pitchSemitones > 0 ? "+" : ""}${fx.pitchSemitones.toStringAsFixed(1)} st',
          fx.pitchSemitones,
          -12,
          12,
          .5,
          ctrl.setPitchSemitones,
        ),
      _SoundLabSection.reverb =>
        mix('Wet mix', fx.reverbWet, ctrl.setReverbWet),
      _SoundLabSection.delay => mix('Echo mix', fx.delayMix, ctrl.setDelayMix),
      _SoundLabSection.stutter =>
        mix('Gate depth', fx.stutterDepth, ctrl.setStutterDepth),
      _SoundLabSection.drive =>
        mix('Overdrive', fx.overdrive, ctrl.setOverdrive),
      _SoundLabSection.tone => _Adjustment(
          'Bass gain',
          '${fx.bassGainDb.toStringAsFixed(1)} dB',
          fx.bassGainDb,
          0,
          15,
          .5,
          ctrl.setBassGainDb,
        ),
      _SoundLabSection.compressor =>
        mix('Compression mix', fx.compMix, ctrl.setCompMix),
      _SoundLabSection.spatial => _Adjustment(
          'Stereo width',
          '${(fx.stereoWidth * 100).round()}%',
          fx.stereoWidth,
          0,
          2,
          .05,
          ctrl.setStereoWidth,
        ),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final a = adjustment;
    final locked = section == _SoundLabSection.tone && fx.boomBoxBassPlus ||
        section == _SoundLabSection.spatial && fx.monoDownmix;
    final ink = section.ink;
    final system = section == _SoundLabSection.systemEq;
    final global = system && sys.mode == SystemEqEngineMode.globalMix;
    final title = a?.title ??
        (system ? (global ? 'Global mix' : 'Attached players') : 'Calibration');
    final value = a?.label ??
        (system
            ? (!sys.enabled
                ? 'Off'
                : sys.suspendedForInternalPlayback
                    ? 'Paused'
                    : global
                        ? (sys.globalMixAttached ? 'Active' : 'Waiting')
                        : '${sys.attachedCount}')
            : (fx.activeAutoEq?.model ?? 'No profile'));

    return Container(
      key: Key('lab_panel_${section.id}'),
      padding: const EdgeInsets.fromLTRB(17, 13, 8, 12),
      decoration: BoxDecoration(
        color: section.tint,
        borderRadius: BorderRadius.circular(27),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 49,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    style: TextStyle(
                      color: ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                if (a == null && !system)
                  Text(
                    value,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 21,
                      height: 1.1,
                      color: ink,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      style: TextStyle(
                        color: ink,
                        letterSpacing: -1.6,
                        fontSize: 37,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                if (locked)
                  Text(
                    fx.boomBoxBassPlus && section == _SoundLabSection.tone
                        ? 'Bass+ locked'
                        : 'Mono enabled',
                    style: TextStyle(color: ink),
                  )
                else if (a != null)
                  Row(
                    children: [
                      for (final direction in [-1, 1])
                        Padding(
                          padding: const EdgeInsets.only(right: 7),
                          child: IconButton.filled(
                            key: Key('lab_step_${section.id}_$direction'),
                            tooltip:
                                '${direction < 0 ? "Decrease" : "Increase"} $title',
                            style: IconButton.styleFrom(
                              backgroundColor: ink,
                              foregroundColor: section.tint,
                              disabledBackgroundColor: ink.withAlpha(28),
                              disabledForegroundColor: ink.withAlpha(105),
                              minimumSize: const Size.square(42),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: (direction < 0
                                    ? a.value <= a.min
                                    : a.value >= a.max)
                                ? null
                                : () {
                                    a.nudge(direction);
                                  },
                            icon: Icon(
                              direction < 0
                                  ? Icons.remove_rounded
                                  : Icons.add_rounded,
                              size: 21,
                            ),
                          ),
                        ),
                    ],
                  )
                else
                  Text(
                    system
                        ? '${sys.knownApps.length} detected'
                        : (fx.activeAutoEq?.target ?? 'Choose headphones'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 51,
            child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(
                  (
                    section,
                    a?.value,
                    fx.reverbSpace,
                    fx.stutterShape,
                    fx.activeAutoEq,
                    sys.enabled,
                    fx.spatial8d
                  ),
                ),
                duration: still
                    ? Duration.zero
                    : Duration(
                        milliseconds: section == _SoundLabSection.tempo
                            ? (1750 / fx.speed).round().clamp(850, 2400)
                            : 1250,
                      ),
                tween: Tween(begin: still ? 1 : 0, end: 1),
                builder: (_, t, __) => SizedBox(
                  height: 111,
                  child: CustomPaint(painter: _ToolArt(section, fx, sys, t)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated illustrations of the controls. Measured data stays in the DSP scopes.
class _ToolArt extends CustomPainter {
  const _ToolArt(this.section, this.fx, this.sys, this.t);
  final _SoundLabSection section;
  final AudioFxState fx;
  final SystemEqualizerState sys;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 160, size.height / 112);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    final ink = section.ink;
    const white = Color(0xfffff7e9),
        pink = Color(0xffff7599),
        orange = Color(0xffff9851),
        mint = Color(0xff69e2c1),
        violet = Color(0xff9563ed);
    final p = Paint();
    void dot(double x, double y, double r, Color c) =>
        canvas.drawCircle(Offset(x, y), r, p..color = c);
    void box(double x, double y, double w, double h, double r, Color c) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          p..color = c,
        );
    void line(double x, double y, double u, double v, double w, Color c) =>
        canvas.drawLine(
          Offset(x, y),
          Offset(u, v),
          p
            ..color = c
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round,
        );
    Paint stroke(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..color = c
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    final phase = math.pi * 2 * t;
    final pulse = math.sin(phase) * (1 - t);
    canvas.rotate(.06 * pulse);
    switch (section) {
      case _SoundLabSection.tempo:
        canvas.rotate(.105);
        box(-67, -39, 134, 84, 14, ink);
        box(-63, -35, 126, 74, 11, white);
        box(-58, -30, 116, 53, 8, fx.tapeVarispeed ? pink : orange);
        for (int i = 0; i < 3; i++) {
          box(-52, -24 + i * 4, 104, 2, 1, ink);
        }
        box(-48, -12, 96, 31, 16, ink);
        box(-16, -3, 32, 13, 3, section.tint);
        for (final x in [-31.0, 31.0]) {
          dot(x, 3, 12, white);
          dot(x, 3, 8, ink);
          for (int j = 0; j < 5; j++) {
            final a = j * math.pi * .4 + phase * 2;
            dot(x + math.cos(a) * 7, 3 + math.sin(a) * 7, 2.2, white);
          }
          dot(x, 3, 2.5, white);
        }
        box(-39, 28, 78, 13, 6, ink);
        for (final x in [-28.0, 28.0]) {
          dot(x, 35, 3, white);
        }
      case _SoundLabSection.pitch:
        canvas.rotate(-.09);
        box(-69, -27, 138, 64, 10, ink);
        final note = 7 + fx.pitchSemitones * 7 / 12;
        for (int i = 0; i < 15; i++) {
          final x = -65 + i * 8.75;
          box(x, -23, 7.8, 55, 3, i == note.round() ? orange : white);
          if (![2, 6].contains(i % 7) && i < 14) box(x + 5, -23, 6, 33, 2, ink);
        }
        final x = -61 + note * 8.75;
        dot(x, -36 - 9 * pulse, 6, ink);
        line(x, -35 - 9 * pulse, x, -29, 3, ink);
      case _SoundLabSection.reverb:
        // The headphone echoes widen as the wet signal increases.
        final wet = fx.reverbWet;
        final bounce = math.sin(phase * 1.5) * (1 - t);
        final spread = 5 * wet + 4 * math.sin(phase);
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(0, 47),
            width: 59 - 9 * bounce,
            height: 7,
          ),
          p..color = ink.withAlpha(35),
        );
        canvas.translate(0, -5 * bounce);
        canvas.rotate(-.10 + .12 * pulse);
        for (final side in [-1.0, 1.0]) {
          for (int i = 0; i < 2; i++) {
            final radius = 18 + i * 8 + spread;
            canvas.drawArc(
              Rect.fromCircle(center: Offset(40 * side, 10), radius: radius),
              (side < 0 ? math.pi : 0) - .48,
              .96,
              false,
              stroke(ink.withAlpha(i == 0 ? 220 : 115), 3.6),
            );
          }
        }
        canvas.drawArc(
          const Rect.fromLTWH(-41, -33, 82, 84),
          math.pi,
          math.pi,
          false,
          stroke(ink, 8),
        );
        canvas.drawArc(
          const Rect.fromLTWH(-41, -33, 82, 84),
          math.pi,
          math.pi,
          false,
          stroke(white, 3),
        );
        final drop = Path()
          ..moveTo(-4, -43)
          ..quadraticBezierTo(0, -48, 4, -43)
          ..cubicTo(13, -31, 35, -12, 35, 7)
          ..cubicTo(35, 51, -35, 51, -35, 7)
          ..cubicTo(-35, -12, -13, -31, -4, -43)
          ..close();
        canvas.drawPath(drop, p..color = const Color(0xff9ce7ff));
        canvas.save();
        canvas.clipPath(drop);
        final level = 30 - wet * 63;
        final swell = 7 + 5 * pulse;
        canvas.drawPath(
          Path()
            ..moveTo(-38, level)
            ..cubicTo(-11, level - swell, 9, level + swell, 38, level - 3)
            ..lineTo(38, 43)
            ..lineTo(-38, 43)
            ..close(),
          p..color = const Color(0xff64b9fa),
        );
        canvas.restore();
        canvas.drawPath(drop, stroke(ink, 4));
        line(-13, -15, -6, -24, 4, white);
        for (final side in [-1.0, 1.0]) {
          final x = 36 * side;
          box(x - 11, -9, 22, 37, 11, ink);
          box(x - 7, -5, 14, 29, 7, orange);
          line(x - 2, 1, x - 2, 7, 3, white);
          final eye = 11 * side;
          line(eye, 2 + 2 * bounce, eye, 6 - 2 * bounce, 4.8, ink);
          dot(16 * side, 12, 3.4, pink);
        }
        canvas.drawArc(
          const Rect.fromLTWH(-6, 5, 12, 11),
          .28,
          math.pi - .56,
          false,
          stroke(ink, 3.2),
        );
      case _SoundLabSection.delay:
        for (int i = 5; i >= 0; i--) {
          final x =
              -46 + i * (16 + fx.delayTimeMs.clamp(0, 900) / 180) + pulse * 14;
          final y = fx.delayPingPong ? (i.isEven ? -13.0 : 13.0) : 0.0;
          final r = 30 - i * (4 - fx.delayFeedback * 2);
          dot(x, y, r, ink);
          dot(x, y, r - 3, [orange, white, pink, mint, violet, white][i]);
        }
        for (int i = 0; i < 5; i++) {
          final h = 7 + (2 - (i - 2).abs()) * (3 + fx.delayMix * 4);
          final x = -58 + i * 6 + pulse * 14;
          final y = fx.delayPingPong ? -13.0 : 0.0;
          line(x, y - h, x, y + h, 3, ink);
        }
      case _SoundLabSection.stutter:
        for (int i = 0; i < 16; i++) {
          final u = ((i + t * 4) % 4) / 4;
          final level = switch (fx.stutterShape) {
            StutterShape.square => u < .5 ? 1.0 : 0.0,
            StutterShape.saw => 1 - u,
            StutterShape.sine => .5 + .5 * math.sin(u * math.pi * 2)
          };
          final h = 12 + (level * (18 + fx.stutterDepth * 14));
          final x = -64 + i * 8.5;
          final y = fx.autoPanDepth * math.sin(i * .4 + phase) * 10;
          line(x, y - h, x, y + h, 6, i % 4 < 2 ? ink : violet);
        }
        dot(-63 + 126 * t, 45, 4, ink);
      case _SoundLabSection.drive:
        box(-69, -40, 138, 80, 24, ink);
        for (int j = 2; j >= 0; j--) {
          final path = Path();
          for (int i = 0; i <= 120; i++) {
            final v =
                math.sin(i * .105 + phase + j * (.25 + fx.chorusMix * .5)) *
                    (1 + fx.overdrive * 4);
            final y = v.clamp(-1.0, 1.0) * 22 + (j - 1) * 6;
            if (i == 0) {
              path.moveTo(-60, y);
            } else {
              path.lineTo(i - 60, y);
            }
          }
          canvas.drawPath(path, stroke([white, orange, pink][j], 4));
        }
      case _SoundLabSection.tone:
        for (final low in [true, false]) {
          final x = low ? -29.0 : 29.0;
          final r = (low ? 37.0 : 30.0) + pulse * 5;
          dot(x, 0, r, ink);
          dot(x, 0, r - 4, low ? orange : mint);
          dot(x, 0, r - 12, ink);
          final a = (low ? fx.bassGainDb : fx.trebleGainDb) * math.pi / 10 +
              math.pi * .75 +
              phase;
          line(
            x,
            0,
            x + (r - 16) * math.cos(a),
            (r - 16) * math.sin(a),
            4,
            white,
          );
        }
      case _SoundLabSection.compressor:
        box(-68, -44, 136, 88, 20, ink);
        final k = fx.compThresholdDb / 45 + 1;
        final x = -52 + 76 * k, y = 28 - 56 * k;
        final end = y - 56 * (1 - k) / fx.compRatio;
        line(-52, 28, 24, -28, 2, white.withAlpha(70));
        line(-52, 28, x, y, 4, mint);
        line(x, y, 24, end, 4, mint);
        dot(x, y, 6, white);
        for (int i = 0; i < 9; i++) {
          box(
            38,
            24 - i * 6.5,
            14,
            4,
            2,
            i + 1 <= fx.estimatedGainReductionDb.clamp(0, 12) * t * .66
                ? orange
                : white.withAlpha(45),
          );
        }
      case _SoundLabSection.spatial:
        final width = fx.monoDownmix
            ? 0.0
            : (fx.stereoWidth + fx.stereoExpander * .95).clamp(0.0, 2.0);
        canvas.rotate(-.26);
        final rx = 34 + 18 * width;
        for (int i = 0; i < 3; i++) {
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: 2 * rx + i * 9,
              height: 43 + i * 13,
            ),
            stroke(ink.withAlpha(95 + i * 55), 2),
          );
        }
        canvas.rotate(.26);
        dot(0, 0, 22, ink);
        dot(-6, -3, 2.7, white);
        dot(6, -3, 2.7, white);
        canvas.drawArc(
          const Rect.fromLTWH(-8, -5, 16, 16),
          .4,
          2.35,
          false,
          stroke(white, 2.5),
        );
        canvas.rotate(-.26);
        for (final a in [phase, phase + math.pi]) {
          final x = rx * math.cos(a), y = 22 * math.sin(a);
          dot(x, y, 12, ink);
          dot(x, y, 9, a == phase ? pink : mint);
        }
      case _SoundLabSection.autoeq:
        canvas.rotate(.14);
        canvas.drawArc(
          const Rect.fromLTWH(-47, -44, 94, 106),
          math.pi,
          math.pi,
          false,
          stroke(ink, 12),
        );
        for (final d in [-1.0, 1.0]) {
          box(d * 46 - 15, 0, 30, 44, 12, ink);
          box(d * 48 - 10, 5, 20, 34, 9, d > 0 ? orange : violet);
        }
        final bands = fx.activeAutoEq?.bands;
        if (bands != null && bands.isNotEmpty) {
          final path = Path();
          for (int i = 0; i < bands.length; i++) {
            final x = -25 + 50 * i / math.max(1, bands.length - 1),
                y = 12 - bands[i].clamp(-15, 15) * 1.4 * t;
            if (i == 0) {
              path.moveTo(x, y);
            } else {
              path.lineTo(x, y);
            }
          }
          canvas.drawPath(path, stroke(ink, 3));
        } else {
          dot(-6, 21, 8, ink);
          line(0, 21, 0, -7, 4, ink);
          line(0, -7, 12, -10, 5, ink);
        }
      case _SoundLabSection.systemEq:
        for (int i = 0; i < 3; i++) {
          final x = -46 + i * 46.0;
          box(x - 20, -29, 40, 58, 12, ink);
          final y = math.sin(phase + i) * 6;
          for (int j = 0; j < 3; j++) {
            final h = 6.0 + (j == 1 ? 9 : 1) + (sys.attachedCount > 0 ? y : 0);
            line(
              x - 9 + 9 * j,
              -h,
              x - 9 + 9 * j,
              h,
              4,
              [mint, pink, orange][i],
            );
          }
          dot(
            x,
            38,
            4,
            sys.enabled && i < sys.attachedCount ? ink : ink.withAlpha(65),
          );
        }
      case _SoundLabSection.equalizer:
        break;
    }
  }

  @override
  bool shouldRepaint(_ToolArt old) =>
      old.section != section || old.fx != fx || old.t != t || old.sys != sys;
}
