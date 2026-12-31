import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/audio/sound_lab_telemetry.dart';
import '../../../core/audio/sound_tuning.dart';
import '../../../core/theme/skift_theme.dart';

class TuningMonitor extends StatefulWidget {
  const TuningMonitor({
    required this.running,
    this.resetToken = 0,
    super.key,
  });
  final bool running;
  final int resetToken;
  @override
  State<TuningMonitor> createState() => _TuningMonitorState();
}

class _TuningMonitorState extends State<TuningMonitor> {
  SoundLabTelemetry? telemetry;
  Timer? settling;
  double highestInput = 0;
  bool hadClip = false;

  @override
  void didUpdateWidget(covariant TuningMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetToken != oldWidget.resetToken) {
      highestInput = 0;
      hadClip = false;
      // Let already queued audio from the previous comparison drain.
      settling?.cancel();
      settling = Timer(const Duration(milliseconds: 950), () {
        settling = null;
        update();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = SoundLabSession.of(context);
    if (identical(telemetry, next)) return;
    telemetry?.tuningLevels.removeListener(update);
    telemetry = next;
    next.tuningLevels.addListener(update);
  }

  TuningLevels? get live =>
      widget.running && settling == null ? telemetry?.tuningLevels.value : null;

  void update() {
    final levels = live;
    setState(() {
      if (levels != null) {
        highestInput = math.max(highestInput, levels.input);
        hadClip |= levels.clipped;
      }
    });
  }

  @override
  void dispose() {
    settling?.cancel();
    telemetry?.tuningLevels.removeListener(update);
    super.dispose();
  }

  static double db(double value) => 20 * math.log(value) / math.ln10;

  static String peak(double value) {
    if (value == 0) return '−∞';
    final level = db(value);
    return '${level > 0 ? '+' : ''}${level.toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    final levels = live;
    final (status, color) = switch (levels) {
      null => (
          settling != null && widget.running
              ? 'Checking new settings…'
              : 'Clipping monitor · idle',
          colors.inkMuted,
        ),
      _ when levels.clipped => ('Output clipping', colors.coral),
      _ when levels.input > 1 => ('Peak protected', colors.amber),
      _ when levels.limiting => ('Limiter active', colors.accent),
      _ when levels.truePeak > 1 => ('Clean samples', colors.amber),
      _ => ('Clean', colors.accent),
    };
    final history = hadClip || highestInput > 1;
    final reduction = levels?.reduction ?? 0.0;
    final recommendation =
        highestInput > 1 ? ((db(highestInput) + 0.5) * 10).ceil() / 10 : null;
    String reading(double? value) => value == null ? '—' : peak(value);
    final style = context.text.bodySmall;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.border),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                levels?.clipped == true
                    ? Icons.warning_amber_rounded
                    : Icons.graphic_eq_rounded,
                color: color,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  status,
                  style: context.text.titleSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Clear peak history',
                visualDensity: VisualDensity.compact,
                onPressed: !history
                    ? null
                    : () => setState(() {
                          highestInput = 0;
                          hadClip = false;
                        }),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          // Keep the meter and history in place while A/B audio settles.
          // Otherwise the comparison buttons jump beneath the listener's finger.
          LinearProgressIndicator(
            value: (reduction / 12).clamp(0, 1),
            minHeight: 5,
            color: color,
            backgroundColor: colors.border,
          ),
          const SizedBox(height: 6),
          Text(
            'Limiter reduction  ${levels == null ? '—' : reduction.toStringAsFixed(1)} dB',
            style: style,
          ),
          Text('Before limiter  ${reading(levels?.input)} dBFS', style: style),
          Text('At PCM conversion  ${reading(levels?.pcm)} dBFS', style: style),
          Text('PCM true peak  ${reading(levels?.truePeak)} dBTP',
              style: style),
          const SizedBox(height: 6),
          Text(
            !history
                ? 'History · No overloads recorded'
                : hadClip
                    ? 'History · PCM clipping detected'
                    : 'History · Protected peak ${peak(highestInput)} dBFS',
            style: style?.copyWith(color: colors.inkMuted),
          ),
          // Reserve two lines for advice at the listener's text scale.
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.textScalerOf(context)
                      .scale(style?.fontSize ?? 12) *
                  (style?.height ?? 1.5) *
                  2,
            ),
            child: Text(
              levels != null && levels.truePeak > 1 && !levels.clipped
                  ? 'Intersample peak above 0 dBTP. PCM samples stayed in range.'
                  : recommendation != null
                      ? 'For 0.5 dB of headroom, try reducing preamp by $recommendation dB.'
                      : hadClip
                          ? 'Reduce the preamp or boost to prevent PCM clipping.'
                          : 'Peak readings are measured in Skift before device playback.',
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

class TuningResponseChart extends StatelessWidget {
  const TuningResponseChart({
    required this.before,
    required this.after,
    super.key,
  });
  final TuningCurve before;
  final TuningCurve after;
  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    final range = math.max(
      6.0,
      [...before.shape, ...after.shape]
          .map((v) => v.abs().ceilToDouble())
          .reduce(math.max),
    );
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              for (final entry in {
                'Before': colors.inkMuted,
                'After': colors.accent,
              }.entries)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 18, height: 3, color: entry.value),
                    const SizedBox(width: 6),
                    Text(
                      entry.key,
                      style:
                          context.text.labelLarge?.copyWith(color: entry.value),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('+${range.toInt()}', style: context.text.labelSmall),
                  const SizedBox(height: 38),
                  Text('0', style: context.text.labelSmall),
                  const SizedBox(height: 38),
                  Text('−${range.toInt()}', style: context.text.labelSmall),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  label:
                      'Estimated EQ response in decibels from 20 hertz to 20 kilohertz. Preamp and stereo width are shown separately.',
                  child: SizedBox(
                    height: 112,
                    child: CustomPaint(
                      painter: _ResponsePainter(
                        before.shape,
                        after.shape,
                        range,
                        colors,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final label in ['20 Hz', '200', '2k', '20k'])
                Text(
                  label,
                  style:
                      context.text.labelSmall?.copyWith(color: colors.inkMuted),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Estimated EQ response · dB before preamp',
            style: context.text.bodySmall?.copyWith(color: colors.inkMuted),
          ),
        ],
      ),
    );
  }
}

class _ResponsePainter extends CustomPainter {
  const _ResponsePainter(this.before, this.after, this.range, this.colors);
  final List<double> before;
  final List<double> after;
  final double range;
  final SkiftThemeTokens colors;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = colors.border
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final x = size.width * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (int i = 0; i <= 2; i++) {
      final y = size.height * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    Path line(List<double> values) {
      final path = Path();
      for (final (i, db) in values.indexed) {
        final x = size.width * i / (values.length - 1);
        final y = size.height * (1 - db / range) / 2;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      return path;
    }

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      line(before),
      paint
        ..strokeWidth = 4
        ..color = colors.inkMuted,
    );
    canvas.drawPath(
      line(after),
      paint
        ..strokeWidth = 2.5
        ..color = colors.accent,
    );
  }

  @override
  bool shouldRepaint(_ResponsePainter old) =>
      before != old.before || after != old.after || colors != old.colors;
}
