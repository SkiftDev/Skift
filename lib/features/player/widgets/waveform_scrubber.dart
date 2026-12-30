import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/waveform.dart';
import '../../../core/theme/skift_theme.dart';

String waveformClock(int ms, {bool precise = false}) {
  final seconds = (ms ~/ 1000 % 60).toString().padLeft(2, '0');
  final tenths = precise ? '.${ms ~/ 100 % 10}' : '';
  return '${ms ~/ 60000}:$seconds$tenths';
}

class WaveformViewport {
  const WaveformViewport()
      : start = 0,
        zoom = 1;
  const WaveformViewport._(this.start, this.zoom);
  final double start;
  final double zoom;
  double get end => start + 1 / zoom;

  double at(double fraction) => start + fraction.clamp(0.0, 1.0) / zoom;
  double relative(double fraction) => (fraction - start) * zoom;

  WaveformViewport focus(double factor, double position, {double anchor = .5}) {
    final scale = factor.clamp(1.0, 16.0);
    final offset = (position - anchor / scale).clamp(0.0, 1 - 1 / scale);
    return WaveformViewport._(offset, scale);
  }
}

/// A plain timeline remains seekable while an overview is being decoded.
class WaveformScrubber extends StatefulWidget {
  const WaveformScrubber({
    required this.progress,
    required this.onSeekFraction,
    super.key,
    this.data,
    this.cues = const {},
    this.viewport = const WaveformViewport(),
    this.onViewChanged,
    this.onLongPress,
    this.isLive = false,
    this.duration,
    this.accentColor,
    this.height = 52,
    this.compact = false,
    this.forceDark = false,
  });

  final double progress;
  final WaveformData? data;
  final Map<int, String> cues;
  final WaveformViewport viewport;
  final ValueChanged<WaveformViewport>? onViewChanged;
  final VoidCallback? onLongPress;
  final ValueChanged<double> onSeekFraction;
  final bool isLive;
  final Duration? duration;
  final Color? accentColor;
  final double height;
  final bool compact;
  final bool forceDark;

  @override
  State<WaveformScrubber> createState() => _WaveformScrubberState();
}

class _WaveformScrubberState extends State<WaveformScrubber> {
  double? _drag;
  bool _pinching = false;
  int _pointers = 0;
  double _origin = 0;
  double _zoom = 1;
  double _initialScale = 1;
  bool _canSeek = false;

  void _finish(bool commit) {
    final target = _drag;
    if (target != null) setState(() => _drag = null);
    if (commit && target != null && !_pinching && _canSeek) {
      HapticFeedback.selectionClick();
      widget.onSeekFraction(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final dark =
        widget.forceDark || Theme.of(context).brightness == Brightness.dark;
    final total = math.max(0, widget.duration?.inMilliseconds ?? 0);
    final view = widget.viewport;
    _canSeek = !widget.isLive && total > 0;
    final progress =
        widget.isLive ? 1.0 : (_drag ?? widget.progress).clamp(0.0, 1.0);
    final head = view.relative(progress);
    final accent = widget.isLive ? c.coral : (widget.accentColor ?? c.accent);
    final ink = dark ? Colors.white : c.ink;
    final currentMs = (total * progress).round();
    final label = waveformClock(currentMs, precise: true);
    final nextMs = (currentMs + 5000).clamp(0, total);
    final previousMs = (currentMs - 5000).clamp(0, total);
    return Semantics(
      label: widget.isLive ? 'Live broadcast' : 'Playback position',
      slider: _canSeek,
      value: _canSeek ? label : null,
      increasedValue: _canSeek ? waveformClock(nextMs, precise: true) : null,
      decreasedValue:
          _canSeek ? waveformClock(previousMs, precise: true) : null,
      onIncrease: _canSeek ? () => widget.onSeekFraction(nextMs / total) : null,
      onDecrease:
          _canSeek ? () => widget.onSeekFraction(previousMs / total) : null,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = math.max(1.0, bounds.maxWidth);
          double fraction(Offset p) => view.at(p.dx / width);
          final zoomable = widget.onViewChanged != null && _canSeek;
          return Listener(
            onPointerDown: (_) {
              if (_pointers++ == 0) _pinching = false;
              if (_pointers > 1) {
                _pinching = true;
                _initialScale = 0;
                _finish(false);
              }
            },
            onPointerUp: (_) => _pointers--,
            onPointerCancel: (_) {
              _pointers--;
              _finish(false);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: _canSeek ? widget.onLongPress : null,
              onTapUp: !_canSeek
                  ? null
                  : (d) {
                      if (_pinching) return;
                      HapticFeedback.selectionClick();
                      widget.onSeekFraction(fraction(d.localPosition));
                    },
              onHorizontalDragUpdate: !_canSeek || zoomable
                  ? null
                  : (d) => setState(() => _drag = fraction(d.localPosition)),
              onHorizontalDragCancel:
                  !_canSeek || zoomable ? null : () => _finish(false),
              onHorizontalDragEnd:
                  !_canSeek || zoomable ? null : (_) => _finish(true),
              onScaleStart: !zoomable
                  ? null
                  : (d) {
                      _origin = fraction(d.localFocalPoint);
                      _zoom = view.zoom;
                      _initialScale = d.pointerCount > 1 ? 1 : 0;
                    },
              onScaleUpdate: !zoomable
                  ? null
                  : (d) {
                      if (d.pointerCount > 1) {
                        _pinching = true;
                        if (_initialScale == 0) {
                          _origin = fraction(d.localFocalPoint);
                          _zoom = view.zoom;
                          _initialScale = d.scale;
                        }
                        if (_initialScale > 0) {
                          widget.onViewChanged!(
                            view.focus(
                              _zoom * d.scale / _initialScale,
                              _origin,
                              anchor: (d.localFocalPoint.dx / width)
                                  .clamp(0.0, 1.0),
                            ),
                          );
                        }
                      } else if (!_pinching) {
                        setState(() => _drag = fraction(d.localFocalPoint));
                      }
                    },
              onScaleEnd: zoomable ? (_) => _finish(true) : null,
              child: SizedBox(
                height: widget.height,
                width: double.infinity,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _WaveformPainter(
                            view: view,
                            head: head,
                            data: widget.data,
                            cues: widget.cues,
                            total: total,
                            accent: accent,
                            ink: ink,
                            live: widget.isLive,
                            compact: widget.compact,
                            scrubbing: _drag != null,
                          ),
                        ),
                      ),
                    ),
                    if (_drag != null)
                      Positioned(
                        left: (head * width - 38)
                            .clamp(0.0, math.max(0.0, width - 76)),
                        top: -27,
                        child: IgnorePointer(
                          child: Container(
                            alignment: Alignment.center,
                            width: 76,
                            height: 24,
                            decoration: BoxDecoration(
                              color: ink,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              label,
                              style: context.text.labelSmall?.copyWith(
                                color: dark ? Colors.black : Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.view,
    required this.head,
    required this.data,
    required this.cues,
    required this.total,
    required this.accent,
    required this.ink,
    required this.live,
    required this.compact,
    required this.scrubbing,
  });

  final WaveformViewport view;
  final double head;
  final WaveformData? data;
  final Map<int, String> cues;
  final int total;
  final Color accent, ink;
  final bool live, compact, scrubbing;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 2) return;
    final mid = size.height / 2;
    final x = (head * size.width).clamp(1.0, size.width - 1);
    final paint = Paint()..strokeCap = StrokeCap.round;
    final wave = data;
    if (wave == null || live) {
      paint
        ..strokeWidth = 3
        ..color = ink.withAlpha(68);
      canvas.drawLine(Offset(1, mid), Offset(size.width - 1, mid), paint);
      paint.color = accent;
      if (head > 0) canvas.drawLine(Offset(1, mid), Offset(x, mid), paint);
    } else {
      final n = math.max(1, (size.width / (compact ? 4.5 : 3.1)).floor());
      final step = size.width / n;
      final low = waveformBass(ink == Colors.white);
      final high = waveformTreble(ink == Colors.white);
      final center = waveformMiddle(ink == Colors.white);
      for (var i = 0; i < n; i++) {
        final bin = wave.column(view.at(i / n), view.at((i + 1) / n));
        final frequency = Color.lerp(
          Color.lerp(center, low, bin.bass),
          high,
          bin.treble,
        )!;
        final t = (i + .5) / n;
        final active = t <= head;
        final color = compact ? Color.lerp(accent, frequency, .55)! : frequency;
        paint.color = active ? color : color.withAlpha(compact ? 99 : 120);
        final h = 2 + (size.height - 9) * bin.level;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(t * size.width, mid),
              width: step * .69,
              height: h,
            ),
            const Radius.circular(2),
          ),
          paint,
        );
      }
    }
    if (live) return;
    if (total > 0) {
      for (final ms in cues.keys) {
        final pos = view.relative(ms / total);
        if (pos < 0 || pos > 1) continue;
        final cx = (pos * size.width).clamp(0.0, size.width);
        paint
          ..color = accent
          ..strokeWidth = 1.5;
        canvas.drawLine(Offset(cx, 3), Offset(cx, size.height - 1), paint);
        canvas.drawCircle(Offset(cx, 3), 3, paint);
      }
    }
    if (head < 0 || head > 1) return;
    paint
      ..color = ink
      ..strokeWidth = scrubbing ? 3 : 2;
    canvas.drawLine(Offset(x, 1), Offset(x, size.height - 1), paint);
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.head != head ||
      old.view != view ||
      old.data != data ||
      old.cues != cues ||
      old.total != total ||
      old.accent != accent ||
      old.ink != ink ||
      old.live != live ||
      old.compact != compact ||
      old.scrubbing != scrubbing;
}

Color waveformBass(bool dark) =>
    dark ? const Color(0xffffa268) : const Color(0xffbb5020);
Color waveformMiddle(bool dark) =>
    dark ? const Color(0xffc0a3ff) : const Color(0xff7640c1);
Color waveformTreble(bool dark) =>
    dark ? const Color(0xff58dccd) : const Color(0xff007c75);
