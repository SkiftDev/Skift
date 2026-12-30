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
  static const _settleDuration = Duration(milliseconds: 950);
  SoundLabTelemetry? telemetry;
  bool held = false;
  DateTime? ignoreUntil;

  bool get _settling =>
      ignoreUntil != null && DateTime.now().isBefore(ignoreUntil!);

  @override
  void didUpdateWidget(covariant TuningMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetToken != oldWidget.resetToken) {
      held = false;
      ignoreUntil = DateTime.now().add(_settleDuration);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = SoundLabSession.of(context);
    if (identical(telemetry, next)) return;
    telemetry?.overFullScale.removeListener(check);
    telemetry = next;
    next.overFullScale.addListener(check);
  }

  void check() {
    if (mounted &&
        !held &&
        !_settling &&
        widget.running &&
        telemetry!.overFullScale.value) {
      setState(() => held = true);
    }
  }

  @override
  void dispose() {
    telemetry?.overFullScale.removeListener(check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = telemetry!;
    final colors = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([t.meter, t.readout, t.overFullScale]),
      builder: (context, _) {
        final info = t.readout.value;
        final meter = t.meter.value;
        final active =
            widget.running && info != null && !info.preview && !info.bypass;
        final clip = held || (active && !_settling && t.overFullScale.value);
        final color = clip
            ? colors.coral
            : !active
                ? colors.inkMuted
                : meter.overload
                    ? colors.amber
                    : colors.accent;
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
                    clip
                        ? Icons.warning_amber_rounded
                        : Icons.graphic_eq_rounded,
                    color: color,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      clip
                          ? 'Clipping risk detected'
                          : !active
                              ? 'Clipping monitor · idle'
                              : meter.overload
                                  ? 'Limiter engaged'
                                  : 'Clipping monitor · live',
                      style: context.text.titleSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (clip)
                    IconButton(
                      tooltip: 'Clear warning',
                      onPressed: () => setState(() => held = false),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                ],
              ),
              if (clip)
                const Text(
                  'Samples exceeded full scale before final output protection. Lower the preamp or reduce the boost.',
                ),
              if (active) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: (meter.reduction / 12).clamp(0, 1),
                  minHeight: 5,
                  color: color,
                  backgroundColor: colors.border,
                ),
                const SizedBox(height: 6),
                Text(
                  'Limiter reduction  ${meter.reduction.toStringAsFixed(1)} dB',
                  style: context.text.bodySmall,
                ),
              ],
            ],
          ),
        );
      },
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
