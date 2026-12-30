import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/models/lyrics_document.dart';

/// Smooth sparse audio samples only while a synced lyric is on screen.
/// Restarting the ticker gives the first visible frame a fresh time origin.
class KineticLyricsClock extends ChangeNotifier
    implements ValueListenable<double> {
  KineticLyricsClock(TickerProvider vsync) {
    _ticker = vsync.createTicker(_onFrame);
  }

  final lineIndex = ValueNotifier<int>(-1);
  List<LyricLine> _lines = const [];
  int _offset = 0;
  bool _round = false;
  bool _hideAtZero = false;

  @override
  double get value => positionMs + _offset;

  void configure(
    List<LyricLine> lines, {
    required int offsetMs,
    bool round = false,
    bool hideAtZero = false,
  }) {
    _offset = offsetMs;
    _round = round;
    _hideAtZero = hideAtZero;
    _lines = lines;
    _updateIndex();
  }

  void _updateIndex() {
    if (_lines.isEmpty || (_hideAtZero && positionMs <= 0)) {
      lineIndex.value = -1;
      return;
    }
    final ms = _round ? value.round() : value.floor();
    final i = lineIndex.value;
    bool reached(int index) =>
        index < _lines.length && _lines[index].timestamp.inMilliseconds <= ms;
    if (i == -1 || reached(i)) {
      if (!reached(i + 1)) return;
      if (!reached(i + 2)) {
        lineIndex.value = i + 1;
        return;
      }
    }
    // Backwards seeks, duplicate timestamps and multi-line jumps.
    lineIndex.value = LyricsDocument.activeIndexForLines(_lines, ms);
  }

  late final Ticker _ticker;
  ValueListenable<Duration>? _source;
  bool _visible = false;
  double _anchorMs = 0;
  Duration _sampleTime = Duration.zero;
  Duration _elapsed = Duration.zero;

  double get positionMs {
    if (!_ticker.isActive) return _source!.value.inMilliseconds.toDouble();
    final delta = (_elapsed - _sampleTime).inMicroseconds / 1000.0;
    return _anchorMs + delta.clamp(0.0, 380.0);
  }

  /// Returns true only when revealing a previously covered lyric stage.
  bool bind(ValueListenable<Duration> source, {required bool visible}) {
    if (_source == source && _visible == visible) return false;
    final resuming = _source != null && !_visible && visible;
    _source?.removeListener(_onSample);
    if (_ticker.isActive) _ticker.stop();
    _source = source;
    _visible = visible;
    if (visible) source.addListener(_onSample);
    return resuming;
  }

  void setRunning(bool running) {
    if (_visible && running) {
      if (_ticker.isActive) return;
      _anchorMs = _source!.value.inMilliseconds.toDouble();
      _sampleTime = _elapsed = Duration.zero;
      _ticker.start();
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onSample() {
    final incoming = _source!.value.inMilliseconds.toDouble();
    final predicted = positionMs;
    final drift = incoming - predicted;
    _anchorMs = drift.abs() <= 140 ? predicted + drift * 0.45 : incoming;
    _sampleTime = _elapsed;
    _updateIndex();
    notifyListeners();
  }

  void _onFrame(Duration elapsed) {
    _elapsed = elapsed;
    _updateIndex();
    notifyListeners();
  }

  @override
  void dispose() {
    _source?.removeListener(_onSample);
    lineIndex.dispose();
    _ticker.dispose();
    super.dispose();
  }
}
