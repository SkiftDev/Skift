import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../../core/audio/skift_audio_controller.dart';

/// Shared single-source-of-truth morph progress (`0.0 -> 1.0`) powering both
/// the GPU ink-morph shader and every `Color.lerp(oldPalette, newPalette, t)`
/// control/scrim color in lockstep.
///
/// Supports [setSilent] for build-phase resets (so sibling listeners read the
/// new initial progress during the same build pass without triggering
/// `setState() called during build`) and normal [value] assignment on vsync
/// ticks to drive 60/120fps frame-by-frame interpolation.
class MorphProgressNotifier extends ChangeNotifier
    implements ValueListenable<double> {
  MorphProgressNotifier([double initial = 1.0])
      : _value = initial.clamp(0.0, 1.0);

  double _value;

  @override
  double get value => _value;

  set value(double next) {
    final clamped = next.clamp(0.0, 1.0);
    if (_value == clamped) return;
    _value = clamped;
    notifyListeners();
  }

  /// Updates the value without firing listeners (safe during `build` /
  /// `didUpdateWidget` when sibling consumers are already building in this pass).
  void setSilent(double next) {
    _value = next.clamp(0.0, 1.0);
  }
}

/// Keep one live, interactive child. Only the outgoing pixels travel through
/// the transition, so there is never a second player, marquee or blur stack.
///
/// For album artwork (`backdrop: true`), renders a GPU Simplex-noise organic
/// ink-morph / liquid dissolve (`shaders/ink_morph_dissolve.frag`) with a
/// smooth cross-dissolve fallback if the fragment shader is unavailable.
/// Progress stays locked 1:1 to the active audio [TrackCrossfade] when present,
/// and falls back to a crisp ~500ms ink morph on manual skips without crossfade.
class MixifyTrackFade extends StatefulWidget {
  const MixifyTrackFade({
    required this.trackId,
    required this.fade,
    required this.child,
    this.backdrop = false,
    this.enabled = true,
    this.blurStart = 2.0,
    this.blurEnd = 3.0,
    this.inkColor,
    this.progressNotifier,
    this.manualMorphDuration = defaultManualMorphDuration,
    super.key,
  });

  /// Asset path of the compiled GLSL ink-morph fragment shader.
  static const String shaderAsset = 'shaders/ink_morph_dissolve.frag';

  /// Default duration for the organic ink morph on manual skips without crossfade.
  static const Duration defaultManualMorphDuration =
      Duration(milliseconds: 950);

  static ui.FragmentProgram? _cachedProgram;
  static Future<ui.FragmentProgram?>? _loadingProgram;
  static bool _shaderLoadFailed = false;

  /// Forces the smooth cross-dissolve fallback in tests to exercise both paths.
  @visibleForTesting
  static bool debugForceFallback = false;

  /// Eagerly loads and caches the compiled GPU fragment shader once so the
  /// first track transition renders without compilation latency.
  static Future<ui.FragmentProgram?> preloadShader() {
    if (debugForceFallback || _shaderLoadFailed) {
      return Future<ui.FragmentProgram?>.value(null);
    }
    final cached = _cachedProgram;
    if (cached != null) {
      return Future<ui.FragmentProgram?>.value(cached);
    }
    return _loadingProgram ??= ui.FragmentProgram.fromAsset(shaderAsset).then(
      (program) {
        _cachedProgram = program;
        return program;
      },
      onError: (Object _, StackTrace __) {
        _shaderLoadFailed = true;
        _loadingProgram = null;
        return null;
      },
    );
  }

  /// Clears cached shader state for isolated test runs.
  @visibleForTesting
  static void debugResetShaderCache() {
    _cachedProgram = null;
    _loadingProgram = null;
    _shaderLoadFailed = false;
    debugForceFallback = false;
  }

  final String trackId;
  final TrackCrossfade? fade;

  /// Use the organic ink-morph reveal for album artwork & glued blur backdrops.
  final bool backdrop;

  /// Allows callers (e.g. app-level Reduce Motion) to disable transitions even
  /// when [fade] is null on manual skips.
  final bool enabled;

  /// Normalized vertical `[blurStart, blurEnd]` band (in `0..1` of height)
  /// where the sharp cover melts into the bottom blur/gradient overlay.
  /// Values `>= 1.5` disable the blur-zone softening (e.g. for square covers).
  final double blurStart;
  final double blurEnd;

  /// Optional cover-adapted color that dyes the liquid ink-morph frontier when
  /// Adaptive Player Theme is active. Null keeps the pure untinted dissolve.
  final Color? inkColor;

  /// Optional external single-source-of-truth progress notifier driven directly
  /// by this widget's shader ticker so sibling UI controls interpolate colors
  /// in exact frame-by-frame lockstep with the ink-morph shader.
  final MorphProgressNotifier? progressNotifier;

  /// Morph duration when skipping manually without an active audio crossfade.
  final Duration manualMorphDuration;

  final Widget child;

  @override
  State<MixifyTrackFade> createState() => _MixifyTrackFadeState();
}

class _MixifyTrackFadeState extends State<MixifyTrackFade>
    with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  MorphProgressNotifier? _ownedProgress;
  Ticker? _ticker;
  _OutgoingFrame? _frame;
  TrackCrossfade? _activeFade;
  Duration? _manualDuration;
  late bool _enabled;
  late double _dpr;

  MorphProgressNotifier get _progress =>
      widget.progressNotifier ?? (_ownedProgress ??= MorphProgressNotifier(1));

  @override
  void initState() {
    super.initState();
    if (widget.backdrop) {
      unawaited(MixifyTrackFade.preloadShader());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dpr = MediaQuery.devicePixelRatioOf(context);
    _enabled = TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (!_enabled || !widget.enabled) _clear(silent: true);
  }

  @override
  void didUpdateWidget(MixifyTrackFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.backdrop && !oldWidget.backdrop) {
      unawaited(MixifyTrackFade.preloadShader());
    }
    if (!_enabled || !widget.enabled) {
      _clear(silent: true);
      return;
    }

    final fade = widget.fade;
    if (oldWidget.trackId == widget.trackId && oldWidget.fade == fade) {
      _frame?.updateBlurBand(widget.blurStart, widget.blurEnd);
      _frame?.updateInkColor(widget.inkColor);
      return;
    }

    // Track stayed the same while crossfade ended or was cancelled: snap clean.
    if (oldWidget.trackId == widget.trackId) {
      _clear(silent: true);
      return;
    }

    _clear(silent: true);

    final hasActiveCrossfade =
        fade != null && fade.trackId == widget.trackId;
    if (hasActiveCrossfade) {
      if (fade.duration <= Duration.zero) return;
      final initial = _crossfadePhase(fade);
      if (initial >= 1) return;
      _startTransition(
        oldTrackId: oldWidget.trackId,
        newTrackId: widget.trackId,
        initialProgress: initial,
        crossfade: fade,
        manualDuration: null,
      );
      return;
    }

    // Manual skip without crossfade: lush ink morph on artwork only.
    // Non-artwork metadata stays static during manual skips.
    if (!widget.backdrop || widget.manualMorphDuration <= Duration.zero) {
      return;
    }
    _startTransition(
      oldTrackId: oldWidget.trackId,
      newTrackId: widget.trackId,
      initialProgress: 0.0,
      crossfade: null,
      manualDuration: widget.manualMorphDuration,
    );
  }

  void _startTransition({
    required String oldTrackId,
    required String newTrackId,
    required double initialProgress,
    required TrackCrossfade? crossfade,
    required Duration? manualDuration,
  }) {
    final boundary = _boundary.currentContext?.findRenderObject();
    if (boundary is! _FrameBoundaryBox) return;
    final image = boundary.previousFrame(_dpr, widget.backdrop);
    if (image == null) return;

    final progress = _progress;
    final program = MixifyTrackFade.debugForceFallback
        ? null
        : MixifyTrackFade._cachedProgram;
    final frame = _OutgoingFrame(
      image: image,
      progress: progress,
      backdrop: widget.backdrop,
      program: program,
      seed: _seedFor(oldTrackId, newTrackId),
      blurStart: widget.blurStart,
      blurEnd: widget.blurEnd,
      inkColor: widget.inkColor,
    );
    _frame = frame;
    _activeFade = crossfade;
    _manualDuration = manualDuration;
    progress.setSilent(initialProgress);

    // If the shader is still loading on the very first transition, attach it
    // seamlessly as soon as compilation finishes (fallback runs in the interim).
    if (widget.backdrop &&
        program == null &&
        !MixifyTrackFade.debugForceFallback &&
        !MixifyTrackFade._shaderLoadFailed) {
      unawaited(
        MixifyTrackFade.preloadShader().then((loaded) {
          if (loaded != null && identical(_frame, frame) && mounted) {
            frame.attachProgram(loaded);
          }
        }),
      );
    }

    (_ticker ??= createTicker(_sample)).start();
  }

  double _crossfadePhase(TrackCrossfade fade) {
    final duration = fade.duration.inMicroseconds;
    // Long DJ overlaps should never leave two titles superimposed for seconds.
    final span = widget.backdrop ? duration : math.min(duration, 760000);
    return (fade.elapsed().inMicroseconds / span).clamp(0.0, 1.0);
  }

  void _sample(Duration tickerElapsed) {
    final activeFade = _activeFade;
    final manualDuration = _manualDuration;
    final double t;
    if (activeFade != null) {
      t = _crossfadePhase(activeFade);
    } else if (manualDuration != null) {
      final raw = (tickerElapsed.inMicroseconds /
              manualDuration.inMicroseconds)
          .clamp(0.0, 1.0);
      t = raw >= 1.0 ? 1.0 : Curves.easeInOutSine.transform(raw);
    } else {
      setState(_clear);
      return;
    }

    if (t >= 1.0) {
      setState(_clear);
    } else {
      _progress.value = t;
    }
  }

  void _clear({bool silent = false}) {
    final progress = _progress;
    if (_frame == null) {
      if (silent) {
        progress.setSilent(1.0);
      } else {
        progress.value = 1.0;
      }
      return;
    }
    _ticker?.stop();
    _frame!.dispose();
    _frame = null;
    _activeFade = null;
    _manualDuration = null;
    if (silent) {
      progress.setSilent(1.0);
    } else {
      progress.value = 1.0;
    }
  }

  static double _seedFor(String fromId, String toId) {
    var hash = 2166136261;
    for (final unit in fromId.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }
    hash ^= 0x5a;
    for (final unit in toId.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return (hash % 997) / 997.0;
  }

  @override
  void dispose() {
    _frame?.dispose();
    _ticker?.dispose();
    _ownedProgress?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = _FrameBoundary(key: _boundary, child: widget.child);
    final painted = CustomPaint(
      foregroundPainter: _frame,
      willChange: _frame != null,
      child: widget.backdrop || _frame == null
          ? child
          : ValueListenableBuilder<double>(
              valueListenable: _progress,
              child: child,
              builder: (context, t, child) {
                final enter =
                    const Interval(0.32, 1, curve: Curves.easeOutCubic)
                        .transform(t);
                return Transform.translate(
                  offset: Offset(0, 9 * (1 - enter)),
                  child: Opacity(opacity: enter, child: child),
                );
              },
            ),
    );
    // Isolate the transition into its own GPU layer so surrounding Now Playing
    // controls never repaint during the 60/120fps ink morph.
    return RepaintBoundary(child: painted);
  }
}

class _FrameBoundary extends SingleChildRenderObjectWidget {
  const _FrameBoundary({required super.key, required super.child});

  @override
  RenderRepaintBoundary createRenderObject(BuildContext context) =>
      _FrameBoundaryBox();
}

class _FrameBoundaryBox extends RenderRepaintBoundary {
  ui.Image? previousFrame(double dpr, bool backdrop) {
    // A marquee tick or cover update can already have invalidated the next
    // paint. Sample only the existing layer, if this child was ever painted.
    final previous = layer;
    if (previous is! OffsetLayer || !hasSize || size.isEmpty) return null;
    // Match the 720px cover decode bucket. Bound the texture on tablets,
    // and keep small text at native resolution.
    final ratio = backdrop
        ? math.min(
            dpr,
            math.min(720 / size.shortestSide, 1600 / size.longestSide),
          )
        : dpr;
    return previous.toImageSync(Offset.zero & size, pixelRatio: ratio);
  }
}

class _OutgoingFrame extends CustomPainter {
  _OutgoingFrame({
    required this.image,
    required this.progress,
    required this.backdrop,
    required ui.FragmentProgram? program,
    required this.seed,
    required double blurStart,
    required double blurEnd,
    Color? inkColor,
  })  : _blurStart = blurStart,
        _blurEnd = blurEnd,
        _inkColor = inkColor,
        super(repaint: progress) {
    if (backdrop && program != null) {
      _bindShader(program);
    }
  }

  final ui.Image image;
  final ValueListenable<double> progress;
  final bool backdrop;
  final double seed;

  final Paint _paint = Paint()..filterQuality = FilterQuality.low;
  ui.FragmentShader? _shader;
  double _blurStart;
  double _blurEnd;
  Color? _inkColor;
  bool _disposed = false;

  void _applyInkUniforms(ui.FragmentShader shader) {
    final c = _inkColor;
    if (c != null) {
      shader
        ..setFloat(6, c.r)
        ..setFloat(7, c.g)
        ..setFloat(8, c.b)
        ..setFloat(9, 1.0);
    } else {
      shader
        ..setFloat(6, 0.0)
        ..setFloat(7, 0.0)
        ..setFloat(8, 0.0)
        ..setFloat(9, 0.0);
    }
  }

  void _bindShader(ui.FragmentProgram program) {
    if (_disposed || _shader != null) return;
    try {
      final shader = program.fragmentShader();
      shader
        ..setFloat(3, seed)
        ..setFloat(4, _blurStart)
        ..setFloat(5, _blurEnd)
        ..setImageSampler(0, image);
      _applyInkUniforms(shader);
      _shader = shader;
    } catch (_) {
      _shader = null;
    }
  }

  void attachProgram(ui.FragmentProgram program) {
    _bindShader(program);
  }

  void updateBlurBand(double blurStart, double blurEnd) {
    if (_blurStart == blurStart && _blurEnd == blurEnd) return;
    _blurStart = blurStart;
    _blurEnd = blurEnd;
    final shader = _shader;
    if (shader != null && !_disposed) {
      shader
        ..setFloat(4, _blurStart)
        ..setFloat(5, _blurEnd);
    }
  }

  void updateInkColor(Color? inkColor) {
    if (_inkColor == inkColor) return;
    _inkColor = inkColor;
    final shader = _shader;
    if (shader != null && !_disposed) {
      _applyInkUniforms(shader);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (_disposed || size.isEmpty) return;
    final t = progress.value.clamp(0.0, 1.0);
    if (t >= 1.0) return;

    if (backdrop) {
      final shader = _shader;
      if (shader != null) {
        shader
          ..setFloat(0, size.width)
          ..setFloat(1, size.height)
          ..setFloat(2, t);
        _paint
          ..shader = shader
          ..color = const Color(0xFFFFFFFF);
        canvas.drawRect(Offset.zero & size, _paint);
      } else {
        // Smooth cross-dissolve fallback when the GPU shader is unavailable.
        final alpha = ((1.0 - t) * 255.0).round().clamp(0, 255);
        if (alpha <= 0) return;
        _paint
          ..shader = null
          ..color = Color.fromARGB(alpha, 255, 255, 255);
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Offset.zero & size,
          _paint,
        );
      }
      return;
    }

    final exit = const Interval(0, 0.48, curve: Curves.easeInOut).transform(t);
    if (exit >= 1.0) return;
    _paint
      ..shader = null
      ..color = Color.fromARGB(((1.0 - exit) * 255.0).round(), 255, 255, 255);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset(0, -6 * exit) & size,
      _paint,
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _shader?.dispose();
    _shader = null;
    image.dispose();
  }

  @override
  bool shouldRepaint(_OutgoingFrame oldDelegate) =>
      image != oldDelegate.image ||
      _blurStart != oldDelegate._blurStart ||
      _blurEnd != oldDelegate._blurEnd ||
      _inkColor != oldDelegate._inkColor;
}
