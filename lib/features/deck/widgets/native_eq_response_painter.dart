import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/audio/sound_lab_telemetry.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';

/// Shared inverse transforms keep hit testing and the native sample grid aligned.
abstract final class EqPlot {
  static const count = 512;
  static Rect bounds(Size size) =>
      Rect.fromLTRB(30, 10, size.width - 12, size.height - 22);
  static double x(Rect rect, double hz) =>
      rect.left + rect.width * math.log(hz / 20) / math.log(1000);
  static double frequency(Rect rect, double x) =>
      20.0 * math.pow(1000, ((x - rect.left) / rect.width).clamp(0, 1));
  static double y(Rect rect, double gain) =>
      rect.center.dy - gain * rect.height / 48;
  static double gain(Rect rect, double y) =>
      (rect.center.dy - y) * 48 / rect.height;
}

class NativeEqGraph extends ConsumerStatefulWidget {
  const NativeEqGraph({
    required this.accent,
    this.nodes = false,
    this.selected,
    super.key,
  });
  final Color accent;
  final bool nodes;
  final String? selected;
  @override
  ConsumerState<NativeEqGraph> createState() => _GraphState();
}

class _GraphState extends ConsumerState<NativeEqGraph> {
  final cache = EqPlotCache();
  late final ValueNotifier<AudioFxState> handles;
  @override
  void initState() {
    super.initState();
    handles = ValueNotifier(ref.read(audioFxProvider));
  }

  @override
  void dispose() {
    handles.dispose();
    cache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.nodes) {
      ref.listen(audioFxProvider, (_, value) => handles.value = value);
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: CustomPaint(
        painter: NativeEqResponsePainter(
          curve: SoundLabSession.of(context).curve,
          cache: cache,
          spectrum: widget.nodes ? null : SoundLabSession.of(context).spectrum,
          accent: widget.accent,
          muted: isDark
              ? Theme.of(context).colorScheme.onSurface.withAlpha(160)
              : const Color(0xFF5F5B54).withAlpha(195),
          handles: widget.nodes ? handles : null,
          selected: widget.selected,
        ),
        size: Size.infinite,
      ),
    );
  }
}

class EqPlotCache {
  Size? size;
  Color? muted;
  final x = Float64List(EqPlot.count);
  final left = Path(), right = Path(), grid = Path();
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeJoin = StrokeJoin.round;
  final node = Paint();
  final bars = Paint();
  final guide = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .65;
  final labels = <TextPainter, Offset>{};
  void dispose() {
    for (final label in labels.keys) {
      label.dispose();
    }
    labels.clear();
  }

  void prepare(Size next, Color color) {
    if (next == size && color == muted) return;
    dispose();
    size = next;
    muted = color;
    final rect = EqPlot.bounds(next);
    grid.reset();
    guide.color = color.withAlpha(52);
    void label(String text, Offset pos, {bool center = false}) {
      final t = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      labels[t] = pos - Offset(center ? t.width / 2 : 0, t.height / 2);
    }

    for (var i = 0; i < x.length; i++) {
      x[i] = rect.left + rect.width * i / (x.length - 1);
    }
    for (final hz in const [
      20,
      50,
      100,
      200,
      500,
      1000,
      2000,
      5000,
      10000,
      20000,
    ]) {
      final dx = EqPlot.x(rect, hz.toDouble());
      grid
        ..moveTo(dx, rect.top)
        ..lineTo(dx, rect.bottom);
      if (rect.width > 350 || ![50, 200, 2000, 10000].contains(hz)) {
        label(
          hz < 1000 ? '$hz' : '${hz ~/ 1000}k',
          Offset(dx, rect.bottom + 12),
          center: true,
        );
      }
    }
    for (final db in const [-24, -12, 0, 12, 24]) {
      final dy = EqPlot.y(rect, db.toDouble());
      grid
        ..moveTo(rect.left, dy)
        ..lineTo(rect.right, dy);
      label(
        db > 0
            ? '+$db'
            : db == 0
                ? '0 dB'
                : '$db',
        Offset(1, dy),
      );
    }
  }
}

class NativeEqResponsePainter extends CustomPainter {
  NativeEqResponsePainter({
    required this.curve,
    required this.cache,
    required this.accent,
    required this.muted,
    this.handles,
    this.selected,
    this.spectrum,
  }) : super(repaint: Listenable.merge([curve, handles, spectrum]));
  final ValueNotifier<Float64List?>? spectrum;
  final ValueNotifier<Float64List?> curve;
  final ValueNotifier<AudioFxState>? handles;
  final String? selected;
  final EqPlotCache cache;
  final Color accent, muted;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = EqPlot.bounds(size);
    if (rect.isEmpty) return;
    cache.prepare(size, muted);
    final bins = spectrum?.value;
    if (bins != null && bins.isNotEmpty) {
      final width = rect.width / bins.length;
      cache.bars.color = accent.withAlpha(36);
      for (var i = 0; i < bins.length; i++) {
        final h = rect.height * bins[i].clamp(0.0, 1.0);
        canvas.drawRect(
          Rect.fromLTWH(
            rect.left + i * width,
            rect.bottom - h,
            width * .78,
            h,
          ),
          cache.bars,
        );
      }
    }
    canvas.drawPath(cache.grid, cache.guide);
    cache.labels.forEach((p, o) => p.paint(canvas, o));
    final data = curve.value;
    final l = cache.left..reset(), r = cache.right..reset();
    if (data != null && data.length >= 1024) {
      var split = false;
      for (var i = 0; i < 512; i++) {
        final a = data[i], b = data[512 + i];
        if (!a.isFinite || !b.isFinite) break;
        split |= (a - b).abs() > 1e-7;
        final dx = cache.x[i];
        if (i == 0) {
          l.moveTo(dx, EqPlot.y(rect, a));
          r.moveTo(dx, EqPlot.y(rect, b));
        } else {
          l.lineTo(dx, EqPlot.y(rect, a));
          r.lineTo(dx, EqPlot.y(rect, b));
        }
      }
      canvas.save();
      canvas.clipRect(rect);
      canvas.drawPath(
        l,
        cache.line..color = split ? const Color(0xff38b6ff) : accent,
      );
      if (split) {
        canvas.drawPath(r, cache.line..color = const Color(0xffff737c));
      }
      canvas.restore();
    }
    final fx = handles?.value;
    if (fx == null) return;
    void handle(double freq, double gain, Color color, bool active) {
      if (freq > 20000 || freq < 20) return;
      final center = Offset(
        EqPlot.x(rect, freq),
        EqPlot.y(rect, gain).clamp(rect.top, rect.bottom),
      );
      if (active) {
        canvas.drawCircle(center, 10, cache.node..color = color.withAlpha(64));
      }
      canvas.drawCircle(center, active ? 6 : 4, cache.node..color = color);
      canvas.drawCircle(
        center,
        1.8,
        cache.node..color = const Color(0xff17191c),
      );
    }

    if (fx.eqMode == EqMode.parametric) {
      for (final b in fx.parametricBands) {
        handle(
          b.freqHz,
          b.type.usesGain ? b.gainDb : 0,
          !b.enabled
              ? muted
              : switch (b.channel) {
                  EqChannel.left => const Color(0xff38b6ff),
                  EqChannel.right => const Color(0xffff737c),
                  _ => accent,
                },
          selected == b.id,
        );
      }
    } else {
      final centers = fx.graphicCenters;
      final gains = fx.activeGraphicGains;
      for (var i = 0; i < centers.length; i++) {
        handle(centers[i], gains[i], accent, false);
      }
    }
  }

  @override
  bool shouldRepaint(NativeEqResponsePainter other) =>
      curve != other.curve ||
      handles != other.handles ||
      accent != other.accent ||
      muted != other.muted ||
      selected != other.selected;
}

class LabLimiterMeter extends StatelessWidget {
  const LabLimiterMeter({required this.accent, super.key});
  final Color accent;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
        key: const Key('lab_gr_boundary'),
        child: SizedBox(
          height: 26,
          width: double.infinity,
          child: CustomPaint(
            painter: _MeterPainter(
              SoundLabSession.of(context).meter,
              accent,
              Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      );
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(this.value, this.accent, this.ink) : super(repaint: value);
  final ValueNotifier<LabMeter> value;
  final Color accent, ink;
  final brush = Paint();
  @override
  void paint(Canvas canvas, Size size) {
    final hit = value.value;
    final color = hit.overload ? const Color(0xffff686c) : accent;
    final width = math.max(0.0, size.width - 148);
    void bar(double n, Color c) => canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 10, n, 6),
            const Radius.circular(3),
          ),
          brush..color = c,
        );
    bar(width, ink.withAlpha(30));
    bar(width * (hit.reduction / 24).clamp(0, 1), color);
    final text = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text:
            'GR  ${hit.reduction.toStringAsFixed(1)} dB   ${hit.overload ? 'OVERLOAD' : 'CLEAR'}',
        style: TextStyle(
          fontSize: 10,
          color: hit.overload ? color : ink,
          fontWeight: FontWeight.w600,
        ),
      ),
    )..layout();
    text.paint(canvas, Offset(width + 8, 13 - text.height / 2));
    text.dispose();
  }

  @override
  bool shouldRepaint(_MeterPainter old) =>
      value != old.value || accent != old.accent || ink != old.ink;
}
