part of 'boombox_deck.dart';

double _deskDriver(Size s) => math.min(s.width * .319, s.height * .97);

const _pink = Color(0xffff42c0);
const _violet = Color(0xff9361ff);

const _jblRgbColors = <Color>[
  Color(0xFFFF1E56),
  Color(0xFFFF8A00),
  Color(0xFFE6FF2E),
  Color(0xFF00F5A0),
  Color(0xFF00D9FF),
  Color(0xFF6A4DFF),
  Color(0xFFFF2EE6),
  Color(0xFFFF1E56),
];

const _jblRgbStops = <double>[
  0.0,
  0.14,
  0.29,
  0.44,
  0.59,
  0.74,
  0.88,
  1.0,
];

Color _sampleJblRgb(double phase) {
  final p = phase % 1.0;
  final scaled = p * (_jblRgbColors.length - 1);
  final idx = scaled.floor().clamp(0, _jblRgbColors.length - 2);
  return Color.lerp(_jblRgbColors[idx], _jblRgbColors[idx + 1], scaled - idx)!;
}

Color _neon(double phase) {
  const colors = [_pink, _violet, _ice, _violet, _pink];
  final x = (phase % 1) * 4;
  return Color.lerp(colors[x.floor()], colors[x.floor() + 1], x % 1)!;
}

/// The 36 log-spaced bins come from the same frame as both moving coils.
/// Pair neighbouring bins to avoid single-bin flicker on narrow peaks.
class _SpeakerLights extends CustomPainter {
  _SpeakerLights(this.s, this.mode, this.accent, this.channel)
      : super(repaint: s);
  final _Signal s;
  final LightShow mode;
  final Color accent;
  final int channel;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final kick = s.drivers[channel].light;
    final level = (s.level[channel] * 3).clamp(0.0, 1.0);
    if (mode == LightShow.rgb) {
      _paintJblRgbRing(canvas, center, kick, level);
      return;
    }
    final blackout = mode == LightShow.blackout;
    final color =
        mode == LightShow.neon ? _neon(s.seconds * .13 + channel * .5) : accent;
    final power = switch (mode) {
      LightShow.bass || LightShow.blackout => kick,
      LightShow.spectrum => level,
      _ => .34 + .36 * kick + .30 * level,
    };
    if (!blackout) {
      _light(canvas, center, 58, color, .04 + power * .18);
    }
    final rim = Rect.fromCircle(center: center, radius: 51);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const step = 2 * math.pi / 36;
    for (int i = 0; i < 36; i++) {
      final bin = channel == 0 ? i : 35 - i;
      final band = math.max(s.bands[bin], s.bands[(bin + 1).clamp(0, 35)]);
      final intensity = mode == LightShow.spectrum ? band * band : power;
      final hue = switch (mode) {
        LightShow.spectrum => _Meter._palette[bin],
        LightShow.neon => _neon(s.seconds * .18 + bin / 36 + .08 * level),
        _ => color,
      };
      final angle = i * step - math.pi / 2;
      if (!blackout && intensity > .15) {
        brush
          ..color = hue.withValues(alpha: .19 * intensity)
          ..strokeWidth = 6 + 3 * intensity;
        canvas.drawArc(rim, angle, step, false, brush);
      }
      brush
        ..color = Color.lerp(hue, _ivory, intensity * .25)!.withValues(
          alpha: (blackout ? .08 : .21) + intensity * .77,
        )
        ..strokeWidth = (blackout ? .9 : 2.1) + intensity * 1.8;
      canvas.drawArc(rim, angle + .025, step - .055, false, brush);
    }
  }

  /// JBL PartyBox-style rotating diffused RGB speaker ring with twin
  /// beat-reactive comet chasers, bass bloom, and subtle 36-LED diffuser beads.
  void _paintJblRgbRing(
    Canvas canvas,
    Offset center,
    double kick,
    double level,
  ) {
    final beat = s.rgbBeat;
    final energy =
        (.28 + .42 * kick + .36 * beat + .22 * level).clamp(0.0, 1.0);
    final spin = channel == 0 ? s.rgbAngle : -s.rgbAngle + math.pi;
    final phase = (spin / (math.pi * 2)) % 1.0;
    final leadHue = _sampleJblRgb(phase < 0 ? phase + 1.0 : phase);
    final rim = Rect.fromCircle(center: center, radius: 51);
    final sweep = SweepGradient(
      colors: _jblRgbColors,
      stops: _jblRgbStops,
      transform: GradientRotation(spin),
    ).createShader(rim);

    // 1. Live RGB reflection cast onto the woofer surround and cone.
    _light(canvas, center, 62, leadHue, .07 + energy * .26);

    // 2. Outer polycarbonate diffuser RGB glow halo that blooms on bass hits.
    canvas.drawCircle(
      center,
      51,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.8 + 4.8 * energy
        ..color = Colors.white.withValues(alpha: .16 + .14 * beat)
        ..shader = sweep,
    );

    // 3. Main continuous rotating RGB LED ring tube.
    canvas.drawCircle(
      center,
      51,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0 + 1.9 * energy
        ..shader = sweep,
    );

    // 4. Twin opposing beat-reactive comet chasers orbiting 180 deg apart.
    final cometArc = 0.58 + 0.62 * energy;
    final cometHead = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.4 + 2.2 * energy;
    for (int c = 0; c < 2; c++) {
      final headAngle = spin + c * math.pi;
      final tailStart = headAngle - (channel == 0 ? cometArc : -cometArc);
      final sweepLen = channel == 0 ? cometArc : -cometArc;
      final cometColor = _sampleJblRgb(
        ((headAngle / (math.pi * 2)) % 1.0 + 1.0) % 1.0,
      );
      cometHead.color = Color.lerp(cometColor, Colors.white, .45 + .40 * beat)!
          .withValues(alpha: (.42 + .52 * energy).clamp(0.0, 1.0));
      canvas.drawArc(rim, tailStart, sweepLen, false, cometHead);

      // Hot specular LED head point.
      final headPos = center + Offset.fromDirection(headAngle, 51);
      canvas.drawCircle(
        headPos,
        2.1 + 1.6 * beat,
        Paint()
          ..color = Colors.white.withValues(
            alpha: (.55 + .45 * beat).clamp(0.0, 1.0),
          ),
      );
    }

    // 5. Subtle 36-LED physical diffuser nodes reacting to the live spectrum.
    const step = 2 * math.pi / 36;
    final bead = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 36; i++) {
      final bin = channel == 0 ? i : 35 - i;
      final band = math.max(s.bands[bin], s.bands[(bin + 1).clamp(0, 35)]);
      final angle = i * step - math.pi / 2;
      final spark = (band * .55 + beat * .45).clamp(0.0, 1.0);
      if (spark < .18) continue;
      bead
        ..color = Colors.white.withValues(alpha: .16 + .48 * spark)
        ..strokeWidth = 1.1 + 1.1 * spark;
      canvas.drawArc(rim, angle + .04, step - .08, false, bead);
    }
  }

  @override
  bool shouldRepaint(_SpeakerLights old) =>
      old.mode != mode ||
      old.accent != accent ||
      old.s != s ||
      old.channel != channel;
}

class _DeskAtmosphere extends CustomPainter {
  _DeskAtmosphere(this.signal, this.mode, this.color) : super(repaint: signal);
  final _Signal signal;
  final LightShow mode;
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    if (mode == LightShow.blackout) return;
    final r = _deskDriver(size);
    for (int i = 0; i < 2; i++) {
      final o = Offset(size.width * (i == 0 ? .165 : .835), size.height * .5);
      final lamp = switch (mode) {
        LightShow.rgb => _sampleJblRgb(
            ((signal.rgbAngle / (math.pi * 2) + i * .5) % 1.0 + 1.0) % 1.0,
          ),
        LightShow.neon => _neon(signal.seconds * .13 + i * .5),
        LightShow.spectrum => i == 0 ? _fire : _ice,
        _ => color,
      };
      final energy = switch (mode) {
        LightShow.rgb =>
          math.max(signal.drivers[i].light, signal.rgbBeat * .85),
        LightShow.spectrum => signal.bands[i == 0 ? 6 : 25],
        _ => signal.drivers[i].light,
      };
      _light(c, o, r * .92, lamp, .28 + energy * .48);
      _ring(c, o, r * .505, lamp.withValues(alpha: .2 + energy * .4), 1);
    }
  }

  @override
  bool shouldRepaint(_DeskAtmosphere old) =>
      old.mode != mode || old.color != color || old.signal != signal;
}

extension _DeskHardware on _DeckState {
  Widget _deskFace(BoxConstraints box) {
    final size = box.biggest;
    final parts = _panels(false);
    final diameter = _deskDriver(size);
    Widget part(_Unit key) => _litPart(key, parts[key]!);
    Widget speaker(_Unit driver, _Unit mesh) => Positioned(
          left:
              size.width * (driver == _Unit.left ? .165 : .835) - diameter / 2,
          top: (size.height - diameter) / 2,
          width: diameter,
          height: diameter,
          child: FittedBox(
            child: SizedBox.square(
              dimension: 118,
              child: Stack(
                fit: StackFit.expand,
                children: [part(driver), part(mesh)],
              ),
            ),
          ),
        );
    return _stage(
      _labels(
        Stack(
          key: const Key('boombox_desk_hardware'),
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: _DeskAtmosphere(_signal, widget.lightShow, _lamp),
              ),
            ),
            speaker(_Unit.left, _Unit.leftMesh),
            speaker(_Unit.right, _Unit.rightMesh),
            Center(
              child: SizedBox(
                width: size.width * .318,
                height: size.height,
                child: FittedBox(
                  child: SizedBox(
                    width: 166,
                    height: 152,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: 0,
                          top: 0,
                          width: 166,
                          height: 24,
                          child: FittedBox(
                            child: SizedBox(
                              width: 332,
                              height: 48,
                              child: _display(false),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 30,
                          top: 32,
                          width: 106,
                          height: 78,
                          child: part(_Unit.tape),
                        ),
                        Positioned(
                          left: 0,
                          top: 56,
                          width: 28,
                          height: 30,
                          child: _hit(
                            'inspect',
                            'Inspect / disassemble',
                            _begin,
                            DecoratedBox(
                              decoration: _bezel(7),
                              child: const Icon(
                                Icons.layers_outlined,
                                color: _ivory,
                                size: 16,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 56,
                          width: 28,
                          height: 30,
                          child: FittedBox(
                            child: SizedBox.square(
                              dimension: 54,
                              child: HardwareDial(
                                key: const Key('boombox_chassis_volume'),
                                label: 'Volume',
                                fraction: widget.volume,
                                readout: widget.setVolume == null
                                    ? 'Direct'
                                    : '${(widget.volume * 100).round()}%',
                                color: _lamp,
                                change: widget.setVolume,
                                reduce: widget.reduceMotion,
                                haptics: widget.haptics,
                                mini: true,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 29,
                          top: 114,
                          width: 108,
                          height: 38,
                          child: part(_Unit.tray),
                        ),
                        for (int i = 0; i < 3; i++)
                          Positioned(
                            left: 30 + i * 35.33,
                            top: 115,
                            width: 35.33,
                            height: 36,
                            child: part(_keys[i]),
                          ),
                      ],
                    ),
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
