part of 'boombox_deck.dart';

const _modes = ['Spectrum', 'Stereo levels', 'VU meters'];
double _db(double x) => 20 * math.log(math.max(x, .000001)) / math.ln10;
String _readDb(double x) => x < .001 ? '−∞' : _db(x).toStringAsFixed(1);

/// The platform producer is sampled at ~30 Hz; the display interpolates on
/// vsync. RMS, peak hold and VU ballistics all share a single frame clock.
class _Signal extends ChangeNotifier {
  final bands = List<double>.filled(36, 0);
  final _target = List<double>.filled(36, 0);
  final level = [0.0, 0.0], peak = [0.0, 0.0], needle = [0.0, 0.0];
  final _velocity = [0.0, 0.0], _hold = [0.0, 0.0];
  final drivers = [WooferResponse(), WooferResponse()];
  double seconds = 0;
  double rgbAngle = 0;
  double rgbBeat = 0;
  double _prevRgbBass = 0;
  double get bass => math.max(drivers.first.light, drivers.last.light);
  int hz = 0;
  void feed(List<double>? data) {
    if (data == null || data.length < 36) {
      reset();
      return;
    }
    _target.setRange(0, 36, data);
    for (int i = 0; i < drivers.length; i++) {
      if (data.length >= 45) {
        drivers[i].sample(data[41 + 2 * i], data[42 + 2 * i]);
      } else {
        drivers[i].spectrum(data);
      }
    }
    if (data.length < 41) return;
    hz = data[40].round();
    for (int i = 0; i < 2; i++) {
      level[i] = data[36 + i];
      if (data[38 + i] >= peak[i]) {
        peak[i] = data[38 + i];
        _hold[i] = seconds + .62;
      }
    }
  }

  void reset() {
    for (final a in [bands, _target, level, peak, needle, _velocity, _hold]) {
      a.fillRange(0, a.length, 0);
    }
    hz = 0;
    for (final driver in drivers) {
      driver.reset();
    }
    rgbAngle = 0;
    rgbBeat = 0;
    _prevRgbBass = 0;
    notifyListeners();
  }

  void advance(double dt) {
    dt = dt.clamp(0.0, .066);
    seconds += dt;
    final attack = 1 - math.exp(-dt * 38), release = 1 - math.exp(-dt * 10);
    for (final driver in drivers) {
      driver.advance(dt);
    }
    final currentBass = bass;
    final bassRise = math.max(0.0, currentBass - _prevRgbBass);
    _prevRgbBass = currentBass;
    if (bassRise > .022) {
      rgbBeat = math.max(
        rgbBeat,
        (bassRise * 4.8 + currentBass * .42).clamp(0.0, 1.0),
      );
    }
    rgbBeat *= math.exp(-dt * 6.5);
    final levelAvg = ((level[0] + level[1]) * 1.5).clamp(0.0, 1.0);
    final rgbSpeed =
        0.78 + 3.9 * currentBass + 3.4 * rgbBeat + 0.85 * levelAvg;
    rgbAngle = (rgbAngle + rgbSpeed * dt) % (math.pi * 2);
    for (int i = 0; i < 36; i++) {
      final delta = _target[i] - bands[i];
      bands[i] += delta * (delta > 0 ? attack : release);
    }
    for (int i = 0; i < 2; i++) {
      if (seconds > _hold[i]) peak[i] *= math.exp(-dt * 2.8);
      // 0 VU at -18 dBFS, with 6 dB above the reference on the scale.
      final target = ((_db(level[i]) + 48) / 36).clamp(0.0, 1.0);
      // Small bounded substeps keep the spring stable after a dropped frame.
      for (int step = 0; step < 4; step++) {
        _velocity[i] +=
            (295 * (target - needle[i]) - 26 * _velocity[i]) * dt / 4;
        needle[i] = (needle[i] + _velocity[i] * dt / 4).clamp(0.0, 1.0);
      }
    }
    notifyListeners();
  }

  // Reuse glyph layouts across frames. Bound the cache because the numerical
  // level readouts can take hundreds of distinct values during a song.
  final _labels = <(String, double, Color), TextPainter>{};
  @override
  void dispose() {
    for (final label in _labels.values) {
      label.dispose();
    }
    super.dispose();
  }

  void lettering(
    Canvas c,
    String text,
    double x,
    double y,
    double size,
    Color color,
  ) {
    final key = (text, size, color);
    if (_labels.length >= 48 && !_labels.containsKey(key)) {
      _labels.remove(_labels.keys.first)?.dispose();
    }
    final painter = _labels.putIfAbsent(
      key,
      () => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Urbanist',
            fontWeight: FontWeight.w800,
            color: color,
            fontSize: size,
            letterSpacing: .42,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
    painter.paint(c, Offset(x - painter.width / 2, y - painter.height / 2));
  }
}

class _Reading extends CustomPainter {
  _Reading(this.s, this.index) : super(repaint: s);
  final _Signal s;
  final int index;
  @override
  void paint(Canvas c, Size size) {
    final text = s.hz == 0
        ? 'NO SIGNAL'
        : index == 0
            ? '${s.hz} Hz'
            : '${_readDb(s.level[index - 1])} dBFS';
    s.lettering(c, text, size.width / 2, 11, 9, _acid);
  }

  @override
  bool shouldRepaint(_Reading old) => index != old.index || old.s != s;
}

class _Meter extends CustomPainter {
  _Meter(this.s, this.mode, {required this.lyrics}) : super(repaint: s);
  final bool lyrics;
  final int mode;
  final _Signal s;
  @override
  void paint(Canvas c, Size size) {
    final p = Paint();
    final frame =
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4));
    c.drawRRect(frame, p..color = const Color(0xff544044));
    c.drawRRect(frame.deflate(1), p..color = const Color(0xff08090e));
    s.lettering(
      c,
      ['SPECTRUM', 'dBFS', 'VU  /  RMS'][mode],
      38,
      15,
      8.6,
      _ivory,
    );
    s.lettering(
      c,
      s.hz == 0 ? 'STANDBY' : '${(s.hz / 1000).toStringAsFixed(1)} kHz',
      38,
      27,
      8,
      _ice,
    );
    for (int i = 0; i < 3; i++) {
      c.drawRect(
        Rect.fromLTWH(24.0 + i * 10, 36, 7, 2),
        p..color = i == mode ? _acid : Colors.white24,
      );
    }
    c.drawLine(
      const Offset(73, 7),
      const Offset(73, 41),
      p..color = Colors.white24,
    );
    if (lyrics) {
      c.drawLine(const Offset(277, 7), const Offset(277, 41), p);
      s.lettering(c, 'LYRICS', 304, 24, 9, _acid);
      c.save();
      c.translate(73, 0);
      c.scale(.79, 1);
      c.translate(-73, 0);
    }
    if (mode == 0) {
      _bars(c);
    } else {
      for (int i = 0; i < 2; i++) {
        if (mode == 1) {
          _stereo(c, i);
        } else {
          _vu(c, i);
        }
      }
    }
    if (lyrics) c.restore();
    c.drawRRect(
      frame.deflate(1),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white12,
            Colors.white10,
            Colors.transparent,
            Colors.white10,
          ],
          stops: [
            0,
            .4,
            .406,
            1,
          ],
        ).createShader(frame.outerRect),
    );
  }

  void _bars(Canvas c) {
    final brush = Paint();
    for (int i = 0; i < 36; i++) {
      final x = 80 + i * 6.8;
      final lit = (s.bands[i] * 10).round();
      final color = _palette[i];
      for (int j = 0; j < 10; j++) {
        c.drawRect(
          Rect.fromLTWH(x, 38 - j * 3.5, 5.1, 2.6),
          brush..color = j < lit ? color : color.withAlpha(28),
        );
      }
      if (lit > 0) {
        c.drawRect(
          Rect.fromLTWH(x, 38 - (lit - 1) * 3.5, 5.1, 1),
          brush..color = Colors.white60,
        );
      }
    }
  }

  static final _palette = List.generate(36, (i) {
    const colors = [
      Color(0xffff4b25),
      _fire,
      _acid,
      Color(0xff59fdb1),
      _ice,
      Color(0xff9686ff),
      Color(0xffff5190),
    ];
    final t = i / 6;
    return Color.lerp(colors[t.floor()], colors[t.ceil()], t % 1)!;
  });
  void _stereo(Canvas c, int i) {
    final y = 14.0 + i * 20;
    s.lettering(c, i == 0 ? 'L' : 'R', 84, y, 9, _ivory);
    final p = Paint();
    final limit = (_db(s.level[i]) + 60).clamp(0, 60);
    final hold = (_db(s.peak[i]) + 60).round().clamp(0, 60);
    for (int j = 0; j < 60; j++) {
      final color = j >= 54
          ? _fire
          : j >= 45
              ? _acid
              : _ice;
      c.drawRect(
        Rect.fromLTWH(94 + j * 3.25, y - 4, 2.3, 8),
        p
          ..color = j < limit
              ? color
              : hold == j + 1
                  ? _ivory
                  : color.withAlpha(40),
      );
    }
    s.lettering(c, _readDb(s.level[i]), 308, y, 9, _ivory);
  }

  void _vu(Canvas c, int i) {
    final x = 142.0 + i * 121;
    final face = Rect.fromLTWH(x - 58, 5, 116, 38);
    c.drawRRect(
      RRect.fromRectAndRadius(face, const Radius.circular(3)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xffb69260),
            Color(0xffffe4ae),
            Color(0xffeac38f),
          ],
        ).createShader(face),
    );
    final o = Offset(x, 71);
    final p = Paint();
    for (int j = 0; j <= 24; j++) {
      final a = -math.pi / 2 + (j / 24 - .5) * 1.52;
      c.drawLine(
        o + Offset.fromDirection(a, 54),
        o + Offset.fromDirection(a, j % 4 == 0 ? 47 : 51),
        p
          ..color = j >= 20 ? const Color(0xffb4240b) : _black
          ..strokeWidth = j % 4 == 0 ? 1.5 : .75,
      );
    }
    s.lettering(c, i == 0 ? 'L     VU' : 'R     VU', x, 34, 8, _black);
    s.lettering(c, '−18', x - 14, 12, 6.4, _black);
    s.lettering(c, '0', x + 30, 18, 7, const Color(0xffa42407));
    c.save();
    c.clipRect(face);
    final a = -math.pi / 2 + (s.needle[i] - .5) * 1.52;
    c.drawLine(
      o,
      o + Offset.fromDirection(a, 59),
      p
        ..strokeWidth = 1.7
        ..color = const Color(0xff941f0e),
    );
    c.restore();
    final led = Offset(x + 49, 13);
    final hot = s.peak[i] > .94;
    c.drawCircle(
      led,
      3,
      p..color = hot ? const Color(0xffff2500) : const Color(0xff492825),
    );
    if (hot) _light(c, led, 10, _fire, .8);
  }

  @override
  bool shouldRepaint(_Meter old) =>
      mode != old.mode || s != old.s || lyrics != old.lyrics;
}
