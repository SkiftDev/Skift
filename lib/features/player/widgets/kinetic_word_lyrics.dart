import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/lyrics_document.dart';

/// Single timed syllable/token span inside a [KineticWordCluster].
class KineticSyllableSpan {
  const KineticSyllableSpan({
    required this.text,
    required this.startMs,
    required this.endMs,
  });

  final String text;
  final int startMs;
  final int endMs;
}

/// Intact word composed of one or more [KineticSyllableSpan] syllables so
/// wrapping never splits a word across lines or inserts spaces mid-word.
class KineticWordCluster {
  const KineticWordCluster({
    required this.text,
    required this.startMs,
    required this.endMs,
    required this.syllables,
  });

  final String text;
  final int startMs;
  final int endMs;
  final List<KineticSyllableSpan> syllables;
}

/// Groups word/syllable tokens from a synced [LyricLine] into intact word
/// clusters so syllables stay glued together without inter-syllable spaces
/// while each syllable still animates continuously at 60/120fps.
List<KineticWordCluster> buildKineticWordClusters(
  LyricLine line, {
  required int fallbackLineEndMs,
}) {
  final words = line.words;
  if (words.isEmpty) return const <KineticWordCluster>[];

  final hasEmbeddedSpacing = words.any((w) => w.text.contains(RegExp(r'\s')));
  final rawConcatNoSpaces =
      words.map((w) => w.text.replaceAll(RegExp(r'\s+'), '')).join();
  final normalizedLine = line.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final lineNoSpaces = normalizedLine.replaceAll(' ', '');
  final matchesLineByChars = normalizedLine.isNotEmpty &&
      rawConcatNoSpaces.toLowerCase() == lineNoSpaces.toLowerCase();

  final rawConcat = words.map((w) => w.text).join();
  final treatEachAsWord = !hasEmbeddedSpacing &&
      !matchesLineByChars &&
      words.length > 1 &&
      rawConcat.trim().toLowerCase() != normalizedLine.toLowerCase();

  final lowerLine = normalizedLine.toLowerCase();
  var lineCursor = 0;

  final clusters = <KineticWordCluster>[];
  final currentSyllables = <KineticSyllableSpan>[];

  void flushCluster() {
    if (currentSyllables.isEmpty) return;
    final combined = currentSyllables.map((s) => s.text).join().trim();
    if (combined.isNotEmpty) {
      clusters.add(
        KineticWordCluster(
          text: combined,
          startMs: currentSyllables.first.startMs,
          endMs: currentSyllables.last.endMs,
          syllables: List<KineticSyllableSpan>.unmodifiable(currentSyllables),
        ),
      );
    }
    currentSyllables.clear();
  }

  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    final startMs = w.start.inMilliseconds;
    final nextStartMs = (i + 1 < words.length)
        ? words[i + 1].start.inMilliseconds
        : fallbackLineEndMs;
    final rawEndMs = w.end.inMilliseconds;
    final endMs = rawEndMs > startMs + 40
        ? rawEndMs
        : math.max(
            startMs + 180,
            nextStartMs > startMs ? nextStartMs : startMs + 340,
          );

    final rawText = w.text.replaceAll(RegExp(r'\s+'), ' ');
    final startsWithSpace = rawText.startsWith(' ');
    final endsWithSpace = rawText.endsWith(' ');
    final cleaned = rawText.trim();
    if (cleaned.isEmpty) {
      flushCluster();
      continue;
    }

    if (startsWithSpace) {
      flushCluster();
    }

    currentSyllables.add(
      KineticSyllableSpan(text: cleaned, startMs: startMs, endMs: endMs),
    );

    if (!hasEmbeddedSpacing && matchesLineByChars) {
      while (lineCursor < lowerLine.length && lowerLine[lineCursor] == ' ') {
        lineCursor++;
      }
      lineCursor += cleaned.length;
      if (lineCursor < lowerLine.length && lowerLine[lineCursor] == ' ') {
        flushCluster();
        lineCursor++;
      }
    } else if (treatEachAsWord || endsWithSpace) {
      flushCluster();
    }
  }
  flushCluster();
  return clusters;
}

/// Evaluates continuous fill progress `0.0..1.0` across a word cluster by
/// interpolating through its syllable spans for buttery sub-word liquid wipes.
double computeWordFillProgress(
  KineticWordCluster cluster,
  double effectiveMs,
) {
  if (effectiveMs <= cluster.startMs) return 0.0;
  if (effectiveMs >= cluster.endMs) return 1.0;

  final totalChars = math.max(1, cluster.text.runes.length);
  var filledChars = 0.0;
  for (final syl in cluster.syllables) {
    final sylLen = syl.text.runes.length.toDouble();
    if (effectiveMs >= syl.endMs) {
      filledChars += sylLen;
    } else if (effectiveMs > syl.startMs) {
      final span = math.max(1.0, (syl.endMs - syl.startMs).toDouble());
      final localT = ((effectiveMs - syl.startMs) / span).clamp(0.0, 1.0);
      final eased = Curves.easeOutCubic.transform(localT);
      filledChars += sylLen * eased;
      break;
    } else {
      break;
    }
  }
  return (filledChars / totalChars).clamp(0.0, 1.0);
}

/// Renders syllable-grouped kinetic word-synced lyrics with smooth sub-word
/// liquid ink wipes, soft bell-curve vocal lift, and an optional glowing pill.
class KineticWordSyncParagraph extends StatefulWidget {
  const KineticWordSyncParagraph({
    required this.clusters,
    this.clock,
    double? effectiveMs,
    required this.textStyle,
    required this.ink,
    required this.reduceMotion,
    required this.compact,
    this.accentColor,
    this.alignment = WrapAlignment.start,
    this.maxHeight,
    this.wordSpacing = 2.0,
    this.singleLine = false,
    super.key,
  })  : assert(clock != null || effectiveMs != null),
        _sample = effectiveMs;

  final List<KineticWordCluster> clusters;
  final ValueListenable<double>? clock;
  final double? _sample;
  double get effectiveMs => clock?.value ?? _sample!;
  final TextStyle textStyle;
  final Color ink;
  final Color? accentColor;
  final bool reduceMotion;
  final bool compact;
  final WrapAlignment alignment;
  final double? maxHeight;
  final double wordSpacing;
  final bool singleLine;

  @override
  State<KineticWordSyncParagraph> createState() => _ParagraphState();
}

typedef _LayoutKey = ({
  List<KineticWordCluster> line,
  TextStyle style,
  double width,
  double spacing,
  bool single,
  bool compact,
  TextDirection direction,
  TextScaler scaler,
  Locale? locale,
  WrapAlignment alignment,
  Color ink,
});

class _Word {
  _Word(this.pending, this.sung, this.active);
  final TextPainter pending, sung, active;
  Offset offset = Offset.zero;
  double get width =>
      math.max(active.width, math.max(sung.width, pending.width)) + 2;
  double get height =>
      math.max(active.height, math.max(sung.height, pending.height));
}

/// Retain exactly one layout. All painters, including partial layouts, belong
/// to this state and are released together on replacement or unmount.
class _ParagraphState extends State<KineticWordSyncParagraph> {
  _LayoutKey? _key;
  final _painters = <TextPainter>[];
  List<_Word> _words = [];
  double _width = 0;
  double _height = 0;

  void _release() {
    for (final painter in _painters) {
      painter.dispose();
    }
    _painters.clear();
    _key = null;
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _layout(_LayoutKey key) {
    if (key == _key) return;
    _release();
    final light = key.ink.computeLuminance() > 0.5;
    TextPainter measure(String text, Color color, FontWeight? weight) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: key.style.copyWith(color: color, fontWeight: weight),
        ),
        textDirection: key.direction,
        textScaler: key.scaler,
        locale: key.locale,
        maxLines: 1,
      );
      _painters.add(painter);
      painter.layout();
      return painter;
    }

    _words = [
      for (final cluster in key.line)
        _Word(
          measure(
            cluster.text,
            key.ink.withAlpha(light ? 116 : 82),
            FontWeight.w600,
          ),
          measure(
            cluster.text,
            light ? Colors.white : const Color(0xFF09090C),
            FontWeight.w700,
          ),
          measure(cluster.text, Colors.white, key.style.fontWeight),
        ),
    ];
    _height = 0;
    _width = 0;
    var start = 0;
    while (start < _words.length) {
      var end = start;
      var width = 0.0;
      var height = 0.0;
      while (end < _words.length) {
        final word = _words[end];
        final next = width + (end == start ? 0 : key.spacing) + word.width;
        if (!key.single && end > start && next > key.width) break;
        width = next;
        height = math.max(height, word.height);
        end++;
      }
      _width = math.max(_width, width);
      final available =
          key.width.isFinite ? math.max(0.0, key.width - width) : 0.0;
      var x = switch (key.alignment) {
        WrapAlignment.center => available / 2,
        WrapAlignment.end => available,
        _ => 0.0,
      };
      if (start > 0) _height += key.compact ? 2 : 3;
      for (var i = start; i < end; i++) {
        final word = _words[i];
        final right = key.width.isFinite ? math.max(width, key.width) : width;
        final dx =
            key.direction == TextDirection.rtl ? right - x - word.width : x;
        word.offset = Offset(dx, _height + (height - word.height) / 2);
        x += word.width + key.spacing;
      }
      _height += height;
      start = end;
    }
    _key = key;
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.textStyle);
    final scale = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    return Semantics(
      label: widget.clusters.map((word) => word.text).join(' '),
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            _layout(
              (
                line: widget.clusters,
                style: style,
                width: width,
                spacing: widget.wordSpacing,
                single: widget.singleLine,
                compact: widget.compact,
                direction: direction,
                scaler: scale,
                locale: locale,
                alignment: widget.alignment,
                ink: widget.ink,
              ),
            );
            final height = widget.singleLine
                ? _height + 8
                : math.min(
                    _height,
                    widget.maxHeight ?? (widget.compact ? 42.0 : 66.0),
                  );
            return CustomPaint(
              size: Size(width.isFinite ? width : _width, height),
              painter: _WordSweep(widget, _words, _width, _height),
            );
          },
        ),
      ),
    );
  }
}

double _pan(double progress) {
  final t = ((progress - 0.1) / 0.8).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

Shader _edgeFade(Rect rect, double left, double right) => LinearGradient(
      colors: [
        left > 4 ? Colors.transparent : Colors.white,
        Colors.white,
        Colors.white,
        right > 4 ? Colors.transparent : Colors.white,
      ],
      stops: const [0, 0.09, 0.91, 1],
    ).createShader(rect);

class _WordSweep extends CustomPainter {
  _WordSweep(this.config, this.words, this.width, this.height)
      : sample = config.effectiveMs,
        super(repaint: config.clock);
  final double sample;
  final KineticWordSyncParagraph config;
  final List<_Word> words;
  final double width, height;
  final _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    if (words.isEmpty || size.isEmpty) return;
    final ms = config.effectiveMs;
    final overflow =
        config.singleLine && width > size.width ? width + 6 - size.width : 0.0;
    var shift = 0.0;
    final bounds = Offset.zero & size;
    canvas.save();
    canvas.clipRect(bounds);
    if (overflow > 0) {
      if (!config.reduceMotion) {
        var sum = 0.0;
        for (final cluster in config.clusters) {
          sum += computeWordFillProgress(cluster, ms);
        }
        shift = overflow * (words.length == 1 ? sum : _pan(sum / words.length));
      }
      canvas.saveLayer(bounds, Paint());
      canvas.translate(3 - shift, 0);
    }
    final dy = config.singleLine ? (size.height - height) / 2 : 0.0;
    final light = config.ink.computeLuminance() > 0.5;
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final origin = word.offset + Offset(0, dy);
      if (origin.dy > size.height ||
          origin.dx + word.width < shift - 16 ||
          origin.dx > shift + size.width + 16) {
        continue;
      }
      final fill = computeWordFillProgress(config.clusters[i], ms);
      final active = !config.reduceMotion && fill > 0 && fill < 1;
      final bell = active ? math.sin(fill * math.pi) : 0.0;
      final waiting = fill < 1 && !active && !config.reduceMotion;
      final scale = waiting ? 0.985 : 1 + 0.048 * bell;
      final painter = active
          ? word.active
          : fill >= 1
              ? word.sung
              : word.pending;
      final half = word.width / 2;
      canvas.save();
      canvas.translate(
        origin.dx + half,
        origin.dy + word.height + (waiting ? 1 : -2.4 * bell),
      );
      canvas.scale(scale);
      canvas.translate(-half, -word.height);
      final offset =
          Offset(half - painter.width / 2, (word.height - painter.height) / 2);
      if (active) {
        final pill = RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, word.width, word.height),
          const Radius.circular(5),
        );
        final accent = config.accentColor;
        if (accent != null) {
          _paint.color = accent.withAlpha((92 * bell).round());
          _paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.27);
          canvas.drawRRect(pill.inflate(0.5), _paint);
          _paint.maskFilter = null;
        }
        _paint.color = (accent ?? config.ink).withAlpha(
          ((accent != null
                      ? 132
                      : light
                          ? 34
                          : 18) *
                  bell)
              .round(),
        );
        canvas.drawRRect(pill, _paint);
        final rect = offset & painter.size;
        canvas.saveLayer(rect.inflate(2), Paint());
        painter.paint(canvas, offset);
        _paint.blendMode = BlendMode.srcIn;
        _paint.shader = LinearGradient(
          colors: [
            light ? Colors.white : const Color(0xFF09090C),
            config.ink,
            config.ink.withAlpha(light ? 116 : 82),
          ],
          stops: [math.max(0.0, fill - 0.12), fill, math.min(1.0, fill + 0.12)],
        ).createShader(rect);
        _paint.color = Colors.white;
        canvas.drawRect(rect.inflate(2), _paint);
        _paint.shader = null;
        _paint.blendMode = BlendMode.srcOver;
        canvas.restore();
      } else {
        painter.paint(canvas, offset);
      }
      canvas.restore();
    }
    if (overflow > 0) {
      canvas.translate(shift - 3, 0);
      canvas.drawRect(
        bounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = _edgeFade(bounds, shift, overflow - shift),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WordSweep old) =>
      old.words != words ||
      old.config.clock != config.clock ||
      old.sample != sample ||
      old.config.reduceMotion != config.reduceMotion ||
      old.config.accentColor != config.accentColor;
}

/// Shader changes invalidate only the paint layer of the existing text.
class LyricMask extends SingleChildRenderObjectWidget {
  const LyricMask({
    required this.clock,
    required this.shader,
    required super.child,
    this.mode = BlendMode.srcIn,
    super.key,
  });
  final Listenable clock;
  final ShaderCallback shader;
  final BlendMode mode;

  @override
  RenderShaderMask createRenderObject(BuildContext context) =>
      LyricMaskRenderBox(clock, shader, mode);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant LyricMaskRenderBox renderObject,
  ) {
    renderObject
      ..clock = clock
      ..shaderCallback = shader
      ..blendMode = mode;
  }
}

class LyricMaskRenderBox extends RenderShaderMask {
  LyricMaskRenderBox(this._clock, ShaderCallback shader, BlendMode mode)
      : super(shaderCallback: shader, blendMode: mode);
  Listenable _clock;
  set clock(Listenable value) {
    if (value == _clock) return;
    if (attached) _clock.removeListener(markNeedsPaint);
    _clock = value;
    if (attached) _clock.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _clock.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _clock.removeListener(markNeedsPaint);
    super.detach();
  }
}

class SlidingLyric extends StatefulWidget {
  const SlidingLyric({
    required this.text,
    required this.style,
    required this.clock,
    required this.reduceMotion,
    required this.accentColor,
    this.startMs,
    this.durationMs = 1,
    super.key,
  });
  final String text;
  final TextStyle style;
  final ValueListenable<double> clock;
  final bool reduceMotion;
  final Color accentColor;
  final int? startMs;
  final int durationMs;

  double get progress => reduceMotion || startMs == null
      ? 0
      : ((clock.value - startMs!) / durationMs).clamp(0.0, 1.0);

  @override
  State<SlidingLyric> createState() => _SlidingState();
}

class _SlidingState extends State<SlidingLyric> {
  (String, TextStyle, TextDirection, TextScaler, Locale?, double)? _key;
  double _width = 0;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final key = (
            widget.text,
            style,
            direction,
            scaler,
            locale,
            constraints.maxWidth
          );
          if (_key != key) {
            final measure = TextPainter(
              text: TextSpan(text: widget.text, style: style),
              textDirection: direction,
              textScaler: scaler,
              locale: locale,
              maxLines: 1,
            );
            try {
              measure.layout();
              _width = measure.width;
              _key = key;
            } finally {
              measure.dispose();
            }
          }
          final overflow = _width + 6 - constraints.maxWidth;
          final text = LyricMask(
            clock: widget.clock,
            shader: (bounds) {
              final sweep = widget.reduceMotion || widget.startMs == null
                  ? 1.0
                  : (0.14 +
                          0.86 * Curves.easeOutSine.transform(widget.progress))
                      .clamp(0.0, 1.0);
              return LinearGradient(
                colors: [
                  Colors.white,
                  Color.lerp(Colors.white, widget.accentColor, 0.35)!,
                  Colors.white.withAlpha(118),
                ],
                stops: [
                  math.max(0.0, sweep - 0.04),
                  sweep,
                  math.min(1.0, sweep + 0.14),
                ],
              ).createShader(bounds);
            },
            child: Text(
              widget.text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: style,
            ),
          );
          final line = SizedBox(
            height: (style.fontSize ?? 18) * (style.height ?? 1.25) + 6,
            child: overflow <= 1
                ? Center(child: text)
                : Flow(delegate: _Slide(widget), children: [text]),
          );
          if (overflow <= 1) return line;
          return LyricMask(
            clock: widget.clock,
            mode: BlendMode.dstIn,
            shader: (bounds) {
              final shift = overflow * _pan(widget.progress);
              return _edgeFade(bounds, shift, overflow - shift);
            },
            child: line,
          );
        },
      ),
    );
  }
}

class _Slide extends FlowDelegate {
  _Slide(this.line) : super(repaint: line.clock);
  final SlidingLyric line;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext context) {
    final size = context.getChildSize(0)!;
    final overflow = size.width + 6 - context.size.width;
    final x = overflow <= 1
        ? (context.size.width - size.width) / 2
        : 3 - overflow * _pan(line.progress);
    context.paintChild(
      0,
      transform: Matrix4.translationValues(
        x,
        (context.size.height - size.height) / 2,
        0,
      ),
    );
  }

  @override
  bool shouldRepaint(_Slide oldDelegate) => oldDelegate.line != line;
}
