import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// Smooth counting-up number widget.
///
/// Counts every numeric value in [text] from `0` up to its target when first
/// mounted (page open), and smoothly counts from the previous value to the new
/// value whenever [text] changes (e.g., switching time ranges). Uses tabular
/// figures to prevent horizontal jitter and respects [reduceMotion].
class RollingNumberText extends StatefulWidget {
  const RollingNumberText({
    required this.text,
    required this.style,
    this.unitStyle,
    this.duration = const Duration(milliseconds: 900),
    this.delay = Duration.zero,
    this.staggerPerDigit = Duration.zero,
    this.reduceMotion = false,
    this.semanticsLabel,
    super.key,
  });

  /// Formatted numeric string (e.g., `'142'`, `'12h 45m'`, `'3.4x'`, `'7d'`).
  final String text;

  /// Base style applied to digits (and non-digits unless [unitStyle] is set).
  final TextStyle style;

  /// Optional style applied to non-digit unit characters (e.g. `h`, `m`, `s`).
  final TextStyle? unitStyle;

  final Duration duration;
  final Duration delay;
  final Duration staggerPerDigit;
  final bool reduceMotion;
  final String? semanticsLabel;

  @override
  State<RollingNumberText> createState() => _RollingNumberTextState();
}

typedef CountingNumberText = RollingNumberText;

class _NumericSegment {
  const _NumericSegment.literal(this.literal)
      : isNumber = false,
        value = 0.0,
        decimals = 0;

  const _NumericSegment.number(this.value, this.decimals)
      : isNumber = true,
        literal = '';

  final bool isNumber;
  final String literal;
  final double value;
  final int decimals;
}

class _RollingNumberTextState extends State<RollingNumberText>
    with SingleTickerProviderStateMixin {
  static final RegExp _kNumberPattern = RegExp(r'\d+(?:\.\d+)?');
  static const Curve _kCountCurve = Cubic(0.16, 1.0, 0.3, 1.0);

  late final AnimationController _ctrl;
  late List<_NumericSegment> _toSegments;
  late List<double> _fromNumbers;

  @override
  void initState() {
    super.initState();
    _toSegments = _parseSegments(widget.text);
    _fromNumbers = List<double>.filled(
      _toSegments.where((s) => s.isNumber).length,
      0.0,
      growable: false,
    );
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.reduceMotion ? Duration.zero : widget.duration,
      value: widget.reduceMotion ? 1.0 : 0.0,
    );
    if (!widget.reduceMotion) {
      if (widget.delay == Duration.zero) {
        _ctrl.forward(from: 0.0);
      } else {
        Future<void>.delayed(widget.delay, () {
          if (mounted) _ctrl.forward(from: 0.0);
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant RollingNumberText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      final prevNumbers = _currentDisplayedNumbers();
      _toSegments = _parseSegments(widget.text);
      final newCount = _toSegments.where((s) => s.isNumber).length;
      _fromNumbers = List<double>.generate(
        newCount,
        (i) => i < prevNumbers.length ? prevNumbers[i] : 0.0,
        growable: false,
      );
      if (widget.reduceMotion) {
        _ctrl.value = 1.0;
      } else {
        _ctrl.duration = widget.duration;
        _ctrl.forward(from: 0.0);
      }
    } else if (oldWidget.reduceMotion != widget.reduceMotion &&
        widget.reduceMotion) {
      _ctrl.value = 1.0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  static List<_NumericSegment> _parseSegments(String input) {
    final segments = <_NumericSegment>[];
    var cursor = 0;
    for (final match in _kNumberPattern.allMatches(input)) {
      if (match.start > cursor) {
        segments.add(_NumericSegment.literal(input.substring(cursor, match.start)));
      }
      final raw = match.group(0)!;
      final dotIdx = raw.indexOf('.');
      final decimals = dotIdx >= 0 ? raw.length - dotIdx - 1 : 0;
      final parsed = double.tryParse(raw) ?? 0.0;
      segments.add(_NumericSegment.number(parsed, decimals));
      cursor = match.end;
    }
    if (cursor < input.length) {
      segments.add(_NumericSegment.literal(input.substring(cursor)));
    }
    return segments;
  }

  List<double> _currentDisplayedNumbers() {
    final eased = _kCountCurve.transform(_ctrl.value.clamp(0.0, 1.0));
    final out = <double>[];
    var idx = 0;
    for (final seg in _toSegments) {
      if (!seg.isNumber) continue;
      final start = idx < _fromNumbers.length ? _fromNumbers[idx] : 0.0;
      out.add(lerpDouble(start, seg.value, eased) ?? seg.value);
      idx++;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final digitStyle = widget.style.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final nonDigitStyle = widget.unitStyle ?? widget.style;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = widget.reduceMotion
            ? 1.0
            : _kCountCurve.transform(_ctrl.value.clamp(0.0, 1.0));
        var numIdx = 0;
        final spans = <InlineSpan>[];
        for (final seg in _toSegments) {
          if (!seg.isNumber) {
            spans.add(TextSpan(text: seg.literal, style: nonDigitStyle));
          } else {
            final start =
                numIdx < _fromNumbers.length ? _fromNumbers[numIdx] : 0.0;
            final current = t >= 0.999
                ? seg.value
                : (lerpDouble(start, seg.value, t) ?? seg.value);
            final formatted = seg.decimals > 0
                ? current.toStringAsFixed(seg.decimals)
                : current.round().toString();
            spans.add(TextSpan(text: formatted, style: digitStyle));
            numIdx++;
          }
        }
        return Text.rich(
          TextSpan(children: spans),
          semanticsLabel: widget.semanticsLabel ?? widget.text,
          maxLines: 1,
          softWrap: false,
        );
      },
    );
  }
}
