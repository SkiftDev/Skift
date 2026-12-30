import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Smooth GPU-composited horizontal marquee for overflowing track titles & artist lines,
/// modeled on Skift Web's `spTitleMarquee` (`normal-player.css`):
/// - Renders plain static [Text] with zero overhead when the string fits.
/// - When overflowing, applies a soft edge-fade [ShaderMask] and glides smoothly
///   start -> end -> start with comfortable reading pauses at both ends.
class MarqueeText extends StatefulWidget {
  const MarqueeText(
    this.text, {
    required this.style,
    super.key,
    this.enabled = true,
    this.velocityPxPerSec = 36.0,
    this.startPause = const Duration(milliseconds: 1800),
    this.endPause = const Duration(milliseconds: 1400),
    this.trailingPadding = 16.0,
  });

  final String text;
  final TextStyle? style;
  final bool enabled;
  final double velocityPxPerSec;
  final Duration startPause;
  final Duration endPause;
  final double trailingPadding;

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText> {
  final ScrollController _scrollController = ScrollController();
  Timer? _pauseTimer;
  int _cycleToken = 0;
  bool _isOverflowing = false;
  bool _scrolledFromStart = false;
  bool _atEnd = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScrollChange);
  }

  @override
  void didUpdateWidget(covariant MarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.style != widget.style) {
      _stopLoop(resetPosition: true);
    }
  }

  @override
  void dispose() {
    _cycleToken++;
    _pauseTimer?.cancel();
    _scrollController
      ..removeListener(_handleScrollChange)
      ..dispose();
    super.dispose();
  }

  void _handleScrollChange() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final fromStart = pos.pixels > 2.0;
    final nearEnd =
        pos.maxScrollExtent > 0 && pos.pixels >= pos.maxScrollExtent - 2.0;
    if (fromStart != _scrolledFromStart || nearEnd != _atEnd) {
      setState(() {
        _scrolledFromStart = fromStart;
        _atEnd = nearEnd;
      });
    }
  }

  void _stopLoop({bool resetPosition = false}) {
    _cycleToken++;
    _pauseTimer?.cancel();
    _pauseTimer = null;
    if (resetPosition && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    if (_scrolledFromStart || _atEnd) {
      _scrolledFromStart = false;
      _atEnd = false;
    }
  }

  void _ensureLoopRunning(bool overflowing) {
    if (overflowing == _isOverflowing) return;
    _isOverflowing = overflowing;
    if (!overflowing) {
      _stopLoop(resetPosition: true);
      return;
    }
    final token = ++_cycleToken;
    _pauseTimer?.cancel();
    _pauseTimer = Timer(widget.startPause, () => _runScrollCycle(token));
  }

  Future<void> _runScrollCycle(int token) async {
    if (!mounted || token != _cycleToken || !_isOverflowing) return;
    if (!_scrollController.hasClients) {
      _pauseTimer = Timer(const Duration(milliseconds: 250), () {
        _runScrollCycle(token);
      });
      return;
    }

    final maxExtent = _scrollController.position.maxScrollExtent;
    if (maxExtent <= 1.0) return;

    final forwardMs = ((maxExtent / widget.velocityPxPerSec) * 1000)
        .round()
        .clamp(1600, 12000);
    final returnMs = math.max(900, (forwardMs * 0.65).round());

    try {
      await _scrollController.animateTo(
        maxExtent,
        duration: Duration(milliseconds: forwardMs),
        curve: Curves.easeInOutSine,
      );
    } catch (_) {
      return;
    }
    if (!mounted || token != _cycleToken) return;

    _pauseTimer = Timer(widget.endPause, () async {
      if (!mounted || token != _cycleToken || !_scrollController.hasClients) {
        return;
      }
      try {
        await _scrollController.animateTo(
          0,
          duration: Duration(milliseconds: returnMs),
          curve: Curves.easeInOutSine,
        );
      } catch (_) {
        return;
      }
      if (!mounted || token != _cycleToken) return;
      _pauseTimer = Timer(widget.startPause, () => _runScrollCycle(token));
    });
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(
      widget.style,
    );
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite || maxWidth <= 0) {
          return Text(
            widget.text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: widget.style,
          );
        }

        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: effectiveStyle),
          maxLines: 1,
          textDirection: textDirection,
          textScaler: textScaler,
        )..layout();

        final overflows = painter.width > maxWidth + 1.0;
        painter.dispose();
        final shouldScroll = widget.enabled && overflows;
        if (shouldScroll != _isOverflowing) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _ensureLoopRunning(shouldScroll);
          });
        }

        if (!overflows) {
          return Text(
            widget.text,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: widget.style,
          );
        }

        final leftFadeStop = _scrolledFromStart ? (10.0 / maxWidth).clamp(0.02, 0.12) : 0.0;
        final rightFadeStop = _atEnd ? 1.0 : (1.0 - (18.0 / maxWidth)).clamp(0.84, 0.98);

        return RepaintBoundary(
          child: ShaderMask(
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                _scrolledFromStart ? Colors.transparent : Colors.white,
                Colors.white,
                Colors.white,
                _atEnd ? Colors.white : Colors.transparent,
              ],
              stops: [0.0, leftFadeStop, rightFadeStop, 1.0],
            ).createShader(bounds),
            blendMode: BlendMode.dstIn,
            child: SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              child: Padding(
                padding: EdgeInsets.only(right: widget.trailingPadding),
                child: Text(
                  widget.text,
                  maxLines: 1,
                  softWrap: false,
                  style: widget.style,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
