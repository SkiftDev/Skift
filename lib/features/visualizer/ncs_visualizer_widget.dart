import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';
import 'ncs_visualizer_state.dart';

/// Real-time telemetry emitted by the native hardware-accelerated Android
/// WebGL2 `ncs-visualizer.js` PlatformView.
class NcsWebGlTelemetry {
  const NcsWebGlTelemetry({
    this.ready = false,
    this.fps = 60.0,
    this.audioFlowing = false,
    this.sampleRate = 48000,
  });

  final bool ready;
  final double fps;
  final bool audioFlowing;
  final int sampleRate;
}

/// Hosts Skift Web's exact Three.js WebGL2 Trapcode Form visualizer
/// (`assets/ncs_webgl/ncs-visualizer.js`) inside a native hardware-accelerated
/// Android Hybrid Composition `PlatformView` (`com.skift.app/ncs_webgl_view`).
class NcsVisualizerWidget extends ConsumerStatefulWidget {
  const NcsVisualizerWidget({
    this.track,
    this.onTelemetryChanged,
    this.onTapStage,
    this.eagerTouchCapture = true,
    super.key,
  });

  /// Active track (used when `backgroundMode == NcsBackgroundMode.albumCover`).
  final MediaTrack? track;

  /// Invoked periodically (~2.5 Hz) with live WebGL2 FPS & audio stream health.
  final ValueChanged<NcsWebGlTelemetry>? onTelemetryChanged;

  /// Invoked on a quick non-drag single tap on the WebGL stage.
  final VoidCallback? onTapStage;

  /// When true, forwards drags directly into WebGL2 for 3D tilt/orbit.
  final bool eagerTouchCapture;

  @override
  ConsumerState<NcsVisualizerWidget> createState() =>
      _NcsVisualizerWidgetState();
}

class _NcsVisualizerWidgetState extends ConsumerState<NcsVisualizerWidget> {
  static const String _viewType = 'com.skift.app/ncs_webgl_view';

  MethodChannel? _channel;
  NcsWebGlTelemetry _telemetry = const NcsWebGlTelemetry();
  bool _viewCreated = false;
  String? _lastBackgroundKey;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String _resolveBackgroundSource(
    NcsVisualizerSettings settings,
    MediaTrack? track,
  ) {
    switch (settings.backgroundMode) {
      case NcsBackgroundMode.black:
      case NcsBackgroundMode.nebula:
        return '';
      case NcsBackgroundMode.custom:
        return settings.customBackgroundPath;
      case NcsBackgroundMode.albumCover:
        final local = track?.localCoverPath.trim() ?? '';
        if (local.isNotEmpty) return local;
        return track?.artworkUrl.trim() ?? '';
    }
  }

  Future<void> _pushBackgroundIfNeeded(
    NcsVisualizerSettings settings,
    MediaTrack? track, {
    bool force = false,
  }) async {
    final source = _resolveBackgroundSource(settings, track);
    final key =
        '${settings.backgroundMode.id}|$source|${settings.mediaRevision}';
    if (!force && _lastBackgroundKey == key) return;
    _lastBackgroundKey = key;
    await _invoke('setBackground', <String, Object>{
      'mode': settings.backgroundMode.id,
      'source': source,
    });
  }

  void _onPlatformViewCreated(int viewId) {
    _channel?.setMethodCallHandler(null);
    final ch = MethodChannel('${_viewType}_$viewId');
    ch.setMethodCallHandler(_handleNativeCall);
    _channel = ch;
    _viewCreated = true;

    final settings = ref.read(ncsVisualizerSettingsProvider);
    final playback = ref.read(audioControllerProvider);
    unawaited(_syncAll(settings, playback.isPlaying, widget.track ?? playback.currentTrack));
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (!mounted) return null;
    switch (call.method) {
      case 'onReady':
        final next = NcsWebGlTelemetry(
          ready: true,
          fps: _telemetry.fps,
          audioFlowing: _telemetry.audioFlowing,
          sampleRate: _telemetry.sampleRate,
        );
        _telemetry = next;
        widget.onTelemetryChanged?.call(next);
        final settings = ref.read(ncsVisualizerSettingsProvider);
        final playback = ref.read(audioControllerProvider);
        unawaited(
          _syncAll(
            settings,
            playback.isPlaying,
            widget.track ?? playback.currentTrack,
          ),
        );
        return null;
      case 'onStageTap':
        widget.onTapStage?.call();
        return null;
      case 'onTelemetry':
        final map = call.arguments;
        if (map is Map<Object?, Object?>) {
          final fps = (map['fps'] as num?)?.toDouble() ?? _telemetry.fps;
          final flowing = map['audioFlowing'] == true;
          final sr = (map['sampleRate'] as num?)?.toInt() ?? 48000;
          final next = NcsWebGlTelemetry(
            ready: true,
            fps: fps.isFinite ? fps.clamp(1.0, 240.0) : 60.0,
            audioFlowing: flowing,
            sampleRate: sr,
          );
          _telemetry = next;
          widget.onTelemetryChanged?.call(next);
        }
        return null;
      default:
        return null;
    }
  }

  Future<void> _syncAll(
    NcsVisualizerSettings s,
    bool isPlaying,
    MediaTrack? track,
  ) async {
    await _invoke('setPosition', <String, Object>{
      'position': s.visualizerPosition.id,
    });
    await _pushBackgroundIfNeeded(s, track, force: true);
    await _invoke('setLogo', <String, Object>{
      'mode': s.logoMode.id,
      'source': s.customLogoPath,
      'position': s.logoPosition.id,
      'scale': s.logoScale,
    });
    await _invoke('setGenre', <String, Object>{'genre': s.genre.id});
    await _invoke('setParams', <String, Object>{
      'glow': s.glow,
      'particles': s.particles,
      'pump': s.pump,
    });
    await _invoke('setFps', <String, Object>{'fps': s.fps});
    await _invoke('setDemoMode', <String, Object>{'enabled': s.demoMode});
    await _invoke('setPlaybackActive', <String, Object>{'playing': isPlaying});
  }

  Future<void> _invoke(String method, Map<String, Object> args) async {
    final ch = _channel;
    if (!_viewCreated || ch == null) return;
    try {
      await ch.invokeMethod<Object?>(method, args);
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    } on PlatformException {
      // Safe no-op during teardown.
    }
  }

  @override
  void didUpdateWidget(covariant NcsVisualizerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final settings = ref.read(ncsVisualizerSettingsProvider);
    final oldSource = _resolveBackgroundSource(settings, oldWidget.track);
    final newSource = _resolveBackgroundSource(settings, widget.track);
    if (oldSource != newSource &&
        settings.backgroundMode == NcsBackgroundMode.albumCover) {
      unawaited(_pushBackgroundIfNeeded(settings, widget.track));
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    _channel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(ncsVisualizerSettingsProvider);
    final playbackSnap = ref.watch(
      audioControllerProvider.select(
        (s) => (isPlaying: s.isPlaying, track: s.currentTrack),
      ),
    );
    final activeTrack = widget.track ?? playbackSnap.track;

    ref.listen<NcsVisualizerSettings>(
      ncsVisualizerSettingsProvider,
      (prev, next) {
        if (prev == null) return;
        if (prev.genre != next.genre) {
          unawaited(_invoke('setGenre', <String, Object>{'genre': next.genre.id}));
        }
        if (prev.glow != next.glow ||
            prev.particles != next.particles ||
            prev.pump != next.pump) {
          unawaited(
            _invoke('setParams', <String, Object>{
              'glow': next.glow,
              'particles': next.particles,
              'pump': next.pump,
            }),
          );
        }
        if (prev.fps != next.fps) {
          unawaited(_invoke('setFps', <String, Object>{'fps': next.fps}));
        }
        if (prev.demoMode != next.demoMode) {
          unawaited(
            _invoke('setDemoMode', <String, Object>{'enabled': next.demoMode}),
          );
        }
        if (prev.visualizerPosition != next.visualizerPosition) {
          unawaited(
            _invoke('setPosition', <String, Object>{
              'position': next.visualizerPosition.id,
            }),
          );
        }
        if (prev.backgroundMode != next.backgroundMode ||
            prev.customBackgroundPath != next.customBackgroundPath ||
            prev.mediaRevision != next.mediaRevision) {
          unawaited(
            _pushBackgroundIfNeeded(
              next,
              activeTrack,
              force: prev.mediaRevision != next.mediaRevision,
            ),
          );
        }
        if (prev.logoMode != next.logoMode ||
            prev.customLogoPath != next.customLogoPath ||
            prev.logoPosition != next.logoPosition ||
            prev.logoScale != next.logoScale ||
            prev.mediaRevision != next.mediaRevision) {
          unawaited(
            _invoke('setLogo', <String, Object>{
              'mode': next.logoMode.id,
              'source': next.customLogoPath,
              'position': next.logoPosition.id,
              'scale': next.logoScale,
            }),
          );
        }
      },
    );

    ref.listen<bool>(
      audioControllerProvider.select((s) => s.isPlaying),
      (prev, next) {
        if (prev != next) {
          unawaited(
            _invoke('setPlaybackActive', <String, Object>{'playing': next}),
          );
        }
      },
    );

    // Automatically push updated cover art whenever the active track advances
    // or a local cover finishes resolving (both inline Now Playing & fullscreen).
    ref.listen<({String id, String local, String art})>(
      audioControllerProvider.select(
        (s) => (
          id: s.currentTrack?.id ?? '',
          local: s.currentTrack?.localCoverPath.trim() ?? '',
          art: s.currentTrack?.artworkUrl.trim() ?? '',
        ),
      ),
      (prev, next) {
        if (prev == next) return;
        final currentSettings = ref.read(ncsVisualizerSettingsProvider);
        if (currentSettings.backgroundMode != NcsBackgroundMode.albumCover) {
          return;
        }
        final currentTrack =
            widget.track ?? ref.read(audioControllerProvider).currentTrack;
        unawaited(_pushBackgroundIfNeeded(currentSettings, currentTrack));
      },
    );

    if (!_isAndroid) {
      return _NonAndroidPreviewPlaceholder(
        settings: settings,
        onTap: widget.onTapStage,
      );
    }

    final creationParams = <String, Object>{
      'genre': settings.genre.id,
      'glow': settings.glow,
      'particles': settings.particles,
      'pump': settings.pump,
      'fps': settings.fps,
      'demoMode': settings.demoMode,
      'playing': playbackSnap.isPlaying,
      'visualizerPosition': settings.visualizerPosition.id,
      'backgroundMode': settings.backgroundMode.id,
      'backgroundSource': _resolveBackgroundSource(settings, activeTrack),
      'logoMode': settings.logoMode.id,
      'logoSource': settings.customLogoPath,
      'logoPosition': settings.logoPosition.id,
      'logoScale': settings.logoScale,
    };

    final gestureRecognizers = widget.eagerTouchCapture
        ? const <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          }
        : const <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(
              HorizontalDragGestureRecognizer.new,
            ),
          };

    return ColoredBox(
      color: Colors.black,
      child: PlatformViewLink(
        viewType: _viewType,
        surfaceFactory: (context, controller) {
          return AndroidViewSurface(
            controller: controller as AndroidViewController,
            gestureRecognizers: gestureRecognizers,
            hitTestBehavior: PlatformViewHitTestBehavior.opaque,
          );
        },
        onCreatePlatformView: (params) {
          final controller = PlatformViewsService.initExpensiveAndroidView(
            id: params.id,
            viewType: _viewType,
            layoutDirection: TextDirection.ltr,
            creationParams: creationParams,
            creationParamsCodec: const StandardMessageCodec(),
            onFocus: () => params.onFocusChanged(true),
          );
          controller.addOnPlatformViewCreatedListener((id) {
            params.onPlatformViewCreated(id);
            _onPlatformViewCreated(id);
          });
          controller.create();
          return controller;
        },
      ),
    );
  }
}

class _NonAndroidPreviewPlaceholder extends StatelessWidget {
  const _NonAndroidPreviewPlaceholder({
    required this.settings,
    this.onTap,
  });

  final NcsVisualizerSettings settings;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = settings.genre.primary;
    final align = switch (settings.visualizerPosition) {
      NcsStageAlignment.left => Alignment.centerLeft,
      NcsStageAlignment.center => Alignment.center,
      NcsStageAlignment.right => Alignment.centerRight,
    };
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ColoredBox(
        color: Colors.black,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Align(
            alignment: align,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: accent, width: 6),
                boxShadow: [
                  BoxShadow(
                    color: accent.withAlpha(
                      (settings.glow * 1.8).round().clamp(0, 200),
                    ),
                    blurRadius: 24,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  'NCS 16:9',
                  style: SkiftTheme.mono(
                    color: Colors.white.withAlpha(210),
                    size: 9.5,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
