import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../models/media_track.dart';
import '../network/direct_ytmusic_client.dart';
import '../network/resolved_video_stream.dart';
import 'native_video_engine_bridge.dart';
import 'skift_video_cache_proxy.dart';

/// Active media presentation inside the music player, matching YouTube Music's
/// Song | Video segmented toggle.
enum PlayerMediaMode { song, video }

/// Factory hook so tests can inject a stub or skip native channels cleanly.
typedef VideoControllerFactory = VideoPlayerController Function(
  ResolvedVideoStream stream,
);

/// Prepared standby video controller for instant zero-load next-track swap.
class _PreparedStandbyVideo {
  const _PreparedStandbyVideo({
    required this.trackId,
    required this.bundle,
    required this.stream,
    required this.controller,
    required this.aspectRatio,
  });

  final String trackId;
  final ResolvedVideoBundle bundle;
  final ResolvedVideoStream stream;
  final VideoPlayerController controller;
  final double aspectRatio;
}

/// Immutable state for the YT Music-style Video Mode player.
class VideoPlaybackState {
  const VideoPlaybackState({
    this.mode = PlayerMediaMode.song,
    this.isResolving = false,
    this.isReady = false,
    this.isBuffering = false,
    this.isFullscreen = false,
    this.trackHasVideo = false,
    this.isCheckingAvailability = false,
    this.availabilityTrackId,
    this.boundTrackId,
    this.activeVideoId,
    this.isCounterpartVideo = false,
    this.videoTitle = '',
    this.bundle,
    this.activeStream,
    this.qualityPreference = VideoQualityPreference.auto,
    this.aspectRatio = 16 / 9,
    this.nativeTextureId,
    this.nativeVideoWidth = 0,
    this.nativeVideoHeight = 0,
    this.availableHeights = const <int>[],
    this.errorMessage,
    this.unavailableMessage,
  });

  final PlayerMediaMode mode;
  final bool isResolving;
  final bool isReady;
  final bool isBuffering;
  final bool isFullscreen;
  final bool trackHasVideo;
  final bool isCheckingAvailability;
  final String? availabilityTrackId;
  final String? boundTrackId;
  final String? activeVideoId;
  final bool isCounterpartVideo;
  final String videoTitle;
  final ResolvedVideoBundle? bundle;
  final ResolvedVideoStream? activeStream;
  final VideoQualityPreference qualityPreference;
  final double aspectRatio;
  final int? nativeTextureId;
  final int nativeVideoWidth;
  final int nativeVideoHeight;
  final List<int> availableHeights;
  final String? errorMessage;
  final String? unavailableMessage;

  bool get isVideoMode => mode == PlayerMediaMode.video;

  List<VideoQualityPreference> get availablePreferences {
    if (availableHeights.isNotEmpty) {
      final out = <VideoQualityPreference>[VideoQualityPreference.auto];
      if (availableHeights.any((h) => h >= 1000)) {
        out.add(VideoQualityPreference.p1080);
      }
      if (availableHeights.any((h) => h >= 680 && h < 1000)) {
        out.add(VideoQualityPreference.p720);
      }
      if (availableHeights.any((h) => h >= 440 && h < 680)) {
        out.add(VideoQualityPreference.p480);
      }
      if (availableHeights.any((h) => h > 0 && h < 440)) {
        out.add(VideoQualityPreference.p360);
      }
      return out;
    }
    return bundle?.availablePreferences ?? const [VideoQualityPreference.auto];
  }

  VideoPlaybackState copyWith({
    PlayerMediaMode? mode,
    bool? isResolving,
    bool? isReady,
    bool? isBuffering,
    bool? isFullscreen,
    bool? trackHasVideo,
    bool? isCheckingAvailability,
    String? availabilityTrackId,
    bool clearAvailabilityTrack = false,
    String? boundTrackId,
    bool clearBoundTrack = false,
    String? activeVideoId,
    bool clearActiveVideo = false,
    bool? isCounterpartVideo,
    String? videoTitle,
    ResolvedVideoBundle? bundle,
    bool clearBundle = false,
    ResolvedVideoStream? activeStream,
    bool clearActiveStream = false,
    VideoQualityPreference? qualityPreference,
    double? aspectRatio,
    int? nativeTextureId,
    bool clearNativeTexture = false,
    int? nativeVideoWidth,
    int? nativeVideoHeight,
    List<int>? availableHeights,
    String? errorMessage,
    bool clearError = false,
    String? unavailableMessage,
    bool clearUnavailable = false,
  }) {
    return VideoPlaybackState(
      mode: mode ?? this.mode,
      isResolving: isResolving ?? this.isResolving,
      isReady: isReady ?? this.isReady,
      isBuffering: isBuffering ?? this.isBuffering,
      isFullscreen: isFullscreen ?? this.isFullscreen,
      trackHasVideo: trackHasVideo ?? this.trackHasVideo,
      isCheckingAvailability:
          isCheckingAvailability ?? this.isCheckingAvailability,
      availabilityTrackId: clearAvailabilityTrack
          ? null
          : (availabilityTrackId ?? this.availabilityTrackId),
      boundTrackId:
          clearBoundTrack ? null : (boundTrackId ?? this.boundTrackId),
      activeVideoId:
          clearActiveVideo ? null : (activeVideoId ?? this.activeVideoId),
      isCounterpartVideo: isCounterpartVideo ?? this.isCounterpartVideo,
      videoTitle: videoTitle ?? this.videoTitle,
      bundle: clearBundle ? null : (bundle ?? this.bundle),
      activeStream:
          clearActiveStream ? null : (activeStream ?? this.activeStream),
      qualityPreference: qualityPreference ?? this.qualityPreference,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      nativeTextureId: clearNativeTexture
          ? null
          : (nativeTextureId ?? this.nativeTextureId),
      nativeVideoWidth: nativeVideoWidth ?? this.nativeVideoWidth,
      nativeVideoHeight: nativeVideoHeight ?? this.nativeVideoHeight,
      availableHeights: availableHeights ?? this.availableHeights,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      unavailableMessage: clearUnavailable
          ? null
          : (unavailableMessage ?? this.unavailableMessage),
    );
  }
}

/// Manages YT Music-style Video Mode playback locked to `SkiftAudioController`:
/// - Local disk-cached HTTP proxy ([SkiftVideoCacheProxy]) caches every played
///   video byte so repeats and Song<->Video switches never re-buffer.
/// - Keeps the active track's [VideoPlayerController] warm (paused, not disposed)
///   when toggling Video -> Song so switching back to Video is instantaneous.
/// - Automatically prefetches the first 30 seconds of the active track's video
///   AND the next track in queue (plus a warm standby controller when in Video
///   mode so the next music video starts automatically with zero spinner).
/// - Slow-internet (< 5 Mbps) friendly: adapts Auto resolution from measured
///   throughput (360p/480p/720p) and falls back immediately to 360p on timeout.
class SkiftVideoController extends StateNotifier<VideoPlaybackState>
    with WidgetsBindingObserver {
  SkiftVideoController({
    required this.ytMusicClient,
    required this.readCurrentTrack,
    required this.readAudioIsPlaying,
    required this.readAudioPosition,
    required this.readPlaybackSpeed,
    required this.readVideoModeEnabled,
    required this.readOfflineMode,
    required this.readCellularDataSaver,
    required this.switchCounterpartAudio,
    this.readUpcomingTrack,
    SkiftVideoCacheProxy? cacheProxy,
    VideoControllerFactory? controllerFactory,
    NativeVideoEngineBridge? nativeEngine,
    bool ownsCacheProxy = false,
  })  : _cacheProxy = cacheProxy,
        _ownsCacheProxy = ownsCacheProxy,
        _controllerFactory = controllerFactory ?? _defaultControllerFactory,
        _nativeEngine = nativeEngine ??
            (controllerFactory == null && NativeVideoEngineBridge.isSupported
                ? NativeVideoEngineBridge()
                : null),
        super(const VideoPlaybackState()) {
    WidgetsBinding.instance.addObserver(this);
    if (_nativeEngine != null) {
      _nativeEventsSub = _nativeEngine.events.listen(_onNativeEngineSnapshot);
    }
    final initialTrack = readCurrentTrack();
    if (initialTrack != null) {
      unawaited(probeAvailabilityForTrack(initialTrack));
    }
  }

  static const int _maxBundleCacheEntries = 8;
  static const int _prefetchSeconds = 30;

  final DirectYtMusicClient ytMusicClient;
  final MediaTrack? Function() readCurrentTrack;
  final MediaTrack? Function()? readUpcomingTrack;
  final bool Function() readAudioIsPlaying;
  final Duration Function() readAudioPosition;
  final double Function() readPlaybackSpeed;
  final bool Function() readVideoModeEnabled;
  final bool Function() readOfflineMode;
  final bool Function() readCellularDataSaver;
  final Future<void> Function(String? counterpartVideoId) switchCounterpartAudio;
  final SkiftVideoCacheProxy? _cacheProxy;
  final bool _ownsCacheProxy;
  final VideoControllerFactory _controllerFactory;
  final NativeVideoEngineBridge? _nativeEngine;
  StreamSubscription<NativeVideoEngineSnapshot>? _nativeEventsSub;

  bool get _useNativeEngine => _nativeEngine != null;

  static int _nativeMaxHeightFor(
    VideoQualityPreference preference,
    bool dataSaver,
  ) {
    if (preference == VideoQualityPreference.auto) {
      return dataSaver ? 480 : 1080;
    }
    return dataSaver
        ? (preference.targetMaxHeight < 480 ? preference.targetMaxHeight : 360)
        : preference.targetMaxHeight;
  }

  void _onNativeEngineSnapshot(NativeVideoEngineSnapshot snap) {
    if (!mounted) return;
    if (snap.videoId != null &&
        state.activeVideoId != null &&
        snap.videoId != state.activeVideoId) {
      return;
    }

    final height = snap.activeHeight > 0 ? snap.activeHeight : snap.height;
    final syntheticStream = (snap.videoId != null && (height > 0 || snap.isHls))
        ? ResolvedVideoStream(
            url: '',
            mimeType: snap.mimeType.isNotEmpty ? snap.mimeType : 'video/mp4',
            codec: snap.isHls ? 'HLS' : 'AVC1',
            source: 'native',
            width: snap.width,
            height: height,
            isVideoOnly: !snap.isHls,
            isHls: snap.isHls,
          )
        : state.activeStream;

    final hasError = snap.error != null && snap.error!.isNotEmpty;
    final ready = snap.isReady || snap.firstFrameRendered;
    state = state.copyWith(
      nativeTextureId: snap.textureId,
      clearNativeTexture: snap.textureId == null,
      nativeVideoWidth: snap.width > 0 ? snap.width : state.nativeVideoWidth,
      nativeVideoHeight: snap.height > 0 ? snap.height : state.nativeVideoHeight,
      aspectRatio: snap.aspectRatio,
      availableHeights: snap.availableHeights.isNotEmpty
          ? snap.availableHeights
          : state.availableHeights,
      activeStream: syntheticStream,
      isResolving: state.isVideoMode && !ready && !hasError && snap.isBuffering,
      isReady: ready,
      isBuffering: snap.isBuffering,
      errorMessage: hasError ? snap.error : null,
      clearError: !hasError,
    );
  }

  VideoPlayerController? _videoController;
  _PreparedStandbyVideo? _standbyVideo;
  final Map<String, ResolvedVideoBundle> _prefetchedBundles = {};
  Timer? _syncTimer;
  Timer? _nextPrefetchTimer;
  int _loadSeq = 0;
  int _availabilitySeq = 0;
  int _activePrefetchSeq = 0;
  int _nextPrefetchSeq = 0;
  bool _isSeekingVideo = false;
  bool _isAppInBackground = false;
  bool _hasActiveCounterpartAudio = false;

  VideoPlayerController? get videoController => _videoController;

  static VideoPlayerController _defaultControllerFactory(
    ResolvedVideoStream stream,
  ) {
    return VideoPlayerController.networkUrl(
      Uri.parse(stream.url),
      httpHeaders: stream.headers,
      // Mixify composites this texture into both the backdrop and the mask.
      viewType: VideoViewType.textureView,
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: true,
        allowBackgroundPlayback: false,
      ),
    );
  }

  /// Evaluates whether [track] can play video under current Settings.
  static String? videoUnavailableReason({
    required MediaTrack? track,
    required bool videoModeEnabled,
    required bool offlineMode,
    bool? trackHasVideo,
  }) {
    if (!videoModeEnabled) {
      return 'Video Mode is turned off in Settings.';
    }
    if (track == null) {
      return 'No track selected.';
    }
    if (track.isLive) {
      return 'Video is unavailable for Live Radio stations.';
    }
    if (offlineMode) {
      return 'Video is unavailable while Offline Mode is enabled.';
    }
    if (track.provider != TrackProvider.ytmusic ||
        !DirectYtMusicClient.isValidVideoId(track.videoId ?? '')) {
      return 'Video is only available for YouTube Music videos.';
    }
    if (trackHasVideo == false) {
      return 'Video is unavailable for this song.';
    }
    return null;
  }

  void _storePrefetchedBundle(String trackId, ResolvedVideoBundle bundle) {
    _prefetchedBundles.remove(trackId);
    _prefetchedBundles[trackId] = bundle;
    while (_prefetchedBundles.length > _maxBundleCacheEntries) {
      _prefetchedBundles.remove(_prefetchedBundles.keys.first);
    }
  }

  ResolvedVideoBundle? _getValidPrefetchedBundle(String trackId) {
    final b = _prefetchedBundles[trackId];
    if (b == null) return null;
    if (!b.isValid) {
      _prefetchedBundles.remove(trackId);
      return null;
    }
    return b;
  }

  /// Checks with YouTube Music whether [track] has a linked Official Music
  /// Video counterpart or is already a video (disabling Video for audio-only
  /// ATV songs without searching for a video). When video is available, also
  /// starts caching the first 30 seconds in the background for instant switch.
  Future<bool> probeAvailabilityForTrack(
    MediaTrack? track, {
    bool forceRefresh = false,
  }) async {
    final seq = ++_availabilitySeq;
    if (track == null ||
        !readVideoModeEnabled() ||
        readOfflineMode() ||
        track.isLive ||
        track.provider != TrackProvider.ytmusic ||
        !DirectYtMusicClient.isValidVideoId(track.videoId ?? '')) {
      if (mounted) {
        state = state.copyWith(
          trackHasVideo: false,
          isCheckingAvailability: false,
          availabilityTrackId: track?.id,
          clearAvailabilityTrack: track == null,
        );
      }
      return false;
    }

    if (!forceRefresh &&
        state.availabilityTrackId == track.id &&
        !state.isCheckingAvailability) {
      if (state.trackHasVideo) {
        _scheduleActiveTrackPrefetch(track);
      }
      return state.trackHasVideo;
    }

    state = state.copyWith(
      isCheckingAvailability: true,
      availabilityTrackId: track.id,
    );

    try {
      final avail = await ytMusicClient.checkVideoAvailabilityForTrack(
        track,
        forceRefresh: forceRefresh,
      );
      if (!mounted || seq != _availabilitySeq) return false;
      state = state.copyWith(
        trackHasVideo: avail.hasVideo,
        isCheckingAvailability: false,
        availabilityTrackId: track.id,
      );
      if (!avail.hasVideo) {
        if (state.isVideoMode) {
          unawaited(switchToSong(disposeWarmController: true));
        }
        // Still prefetch next track in queue in case the next song has a video
        _scheduleNextTrackVideoPrefetch();
      } else {
        _scheduleActiveTrackPrefetch(track);
      }
      return avail.hasVideo;
    } catch (_) {
      if (!mounted || seq != _availabilitySeq) return false;
      state = state.copyWith(
        trackHasVideo: false,
        isCheckingAvailability: false,
        availabilityTrackId: track.id,
      );
      if (state.isVideoMode) {
        unawaited(switchToSong(disposeWarmController: true));
      }
      return false;
    }
  }

  /// Automatically caches the first 30 seconds of [track]'s video in the
  /// background so switching Song -> Video is immediate without waiting.
  void _scheduleActiveTrackPrefetch(MediaTrack track) {
    if (_useNativeEngine) return;
    if (!readVideoModeEnabled() || readOfflineMode() || track.isLive) return;
    final seq = ++_activePrefetchSeq;
    unawaited(_runActiveTrackPrefetch(track, seq));
  }

  Future<void> _runActiveTrackPrefetch(MediaTrack track, int seq) async {
    try {
      final proxy = _cacheProxy;
      // Already 100% cached on disk -> skip YouTube resolve & network entirely!
      if (proxy != null &&
          proxy.isSupported &&
          state.qualityPreference == VideoQualityPreference.auto) {
        final completeHit = await proxy.prepareCompleteCachedStream(
          trackId: track.id,
          videoId: track.videoId,
        );
        if (!mounted || seq != _activePrefetchSeq) return;
        if (completeHit != null) {
          return;
        }
      }

      var bundle = _getValidPrefetchedBundle(track.id);
      if (bundle == null) {
        bundle = await ytMusicClient.resolveVideoForTrack(track);
        if (!mounted || seq != _activePrefetchSeq) return;
        if (bundle == null || bundle.streams.isEmpty) {
          _scheduleNextTrackVideoPrefetch();
          return;
        }
        _storePrefetchedBundle(track.id, bundle);
      }

      if (proxy != null && proxy.isSupported) {
        final cachedStream = state.qualityPreference ==
                VideoQualityPreference.auto
            ? await proxy.findBestCachedStream(
                videoId: bundle.videoId,
                candidates: bundle.streams,
              )
            : null;
        if (!mounted || seq != _activePrefetchSeq) return;
        final stream = cachedStream ??
            bundle.pickBestStream(
              preference: state.qualityPreference,
              dataSaver: readCellularDataSaver(),
              estimatedMbps: proxy.estimatedMbps,
            );
        if (stream != null && !stream.isHls) {
          final keepKey = SkiftVideoCacheProxy.cacheKeyFor(
            bundle.videoId,
            stream,
          );
          proxy.cancelPrefetchesExcept(keepKey: keepKey);
          await proxy.prefetchFirstSeconds(
            videoId: bundle.videoId,
            stream: stream,
            durationSec: bundle.durationSec > 0
                ? bundle.durationSec
                : track.durationSec,
            seconds: _prefetchSeconds,
          );
        }
      }
    } catch (_) {
      // Background prefetch failures are silent and never disrupt playback.
    } finally {
      if (mounted && seq == _activePrefetchSeq) {
        _scheduleNextTrackVideoPrefetch();
      }
    }
  }

  /// Schedules 30-second video caching + warm standby preparation for the next
  /// track in queue so when the current track finishes, the next video starts
  /// automatically without a preloader.
  void onQueueOrUpcomingChanged() {
    if (!readVideoModeEnabled() || readOfflineMode()) return;
    _scheduleNextTrackVideoPrefetch(delay: const Duration(milliseconds: 900));
  }

  void _scheduleNextTrackVideoPrefetch({
    Duration delay = const Duration(milliseconds: 600),
  }) {
    _nextPrefetchTimer?.cancel();
    if (_useNativeEngine) return;
    if (!readVideoModeEnabled() || readOfflineMode()) return;
    final upcoming = readUpcomingTrack?.call();
    final current = readCurrentTrack();
    if (upcoming == null ||
        upcoming.id == current?.id ||
        upcoming.isLive ||
        upcoming.provider != TrackProvider.ytmusic ||
        !DirectYtMusicClient.isValidVideoId(upcoming.videoId ?? '')) {
      return;
    }

    if (_standbyVideo?.trackId == upcoming.id &&
        _standbyVideo!.controller.value.isInitialized) {
      return;
    }

    final seq = ++_nextPrefetchSeq;
    _nextPrefetchTimer = Timer(delay, () {
      if (!mounted || seq != _nextPrefetchSeq) return;
      unawaited(_runNextTrackVideoPrefetch(upcoming, seq));
    });
  }

  Future<void> _runNextTrackVideoPrefetch(MediaTrack upcoming, int seq) async {
    if (!readVideoModeEnabled() || readOfflineMode()) return;
    try {
      final avail = await ytMusicClient.checkVideoAvailabilityForTrack(upcoming);
      if (!mounted || seq != _nextPrefetchSeq || !avail.hasVideo) return;

      var bundle = _getValidPrefetchedBundle(upcoming.id);
      if (bundle == null) {
        bundle = await ytMusicClient.resolveVideoForTrack(upcoming);
        if (!mounted || seq != _nextPrefetchSeq) return;
        if (bundle == null || bundle.streams.isEmpty) return;
        _storePrefetchedBundle(upcoming.id, bundle);
      }

      final proxy = _cacheProxy;
      final stream = bundle.pickBestStream(
        preference: state.qualityPreference,
        dataSaver: readCellularDataSaver(),
        estimatedMbps: proxy?.estimatedMbps,
      );
      if (stream == null) return;

      if (proxy != null && proxy.isSupported && !stream.isHls) {
        await proxy.prefetchFirstSeconds(
          videoId: bundle.videoId,
          stream: stream,
          durationSec: bundle.durationSec > 0
              ? bundle.durationSec
              : upcoming.durationSec,
          seconds: _prefetchSeconds,
        );
      }
      if (!mounted || seq != _nextPrefetchSeq) return;

      // Pre-warm a standby VideoPlayerController pointing at the local cached
      // proxy URL so auto-advancing in Video mode swaps in 1 frame with zero load!
      if (state.isVideoMode && _standbyVideo?.trackId != upcoming.id) {
        await _prepareStandbyController(upcoming, bundle, stream, seq);
      }
    } catch (_) {
      // Non-fatal background prefetch error.
    }
  }

  Future<void> _prepareStandbyController(
    MediaTrack upcoming,
    ResolvedVideoBundle bundle,
    ResolvedVideoStream stream,
    int seq,
  ) async {
    VideoPlayerController? ctrl;
    try {
      final playable = _cacheProxy != null
          ? await _cacheProxy.preparePlayableStream(
              videoId: bundle.videoId,
              stream: stream,
            )
          : stream;
      if (!mounted || seq != _nextPrefetchSeq) return;

      ctrl = _controllerFactory(playable);
      await ctrl.initialize().timeout(const Duration(seconds: 9));
      if (!mounted || seq != _nextPrefetchSeq) {
        unawaited(ctrl.dispose().catchError((_) {}));
        return;
      }

      await ctrl.setVolume(0.0);
      await ctrl.setLooping(false);

      final rawAr = ctrl.value.aspectRatio;
      final safeAr = (rawAr.isFinite && rawAr >= 0.5 && rawAr <= 3.0)
          ? rawAr
          : stream.aspectRatio;

      _disposeStandbyController();
      _standbyVideo = _PreparedStandbyVideo(
        trackId: upcoming.id,
        bundle: bundle,
        stream: stream,
        controller: ctrl,
        aspectRatio: safeAr,
      );
    } catch (_) {
      if (ctrl != null) {
        unawaited(ctrl.dispose().catchError((_) {}));
      }
    }
  }

  bool canUseVideoFor(MediaTrack? track) {
    final checkedForTrack =
        track != null && state.availabilityTrackId == track.id;
    return videoUnavailableReason(
          track: track,
          videoModeEnabled: readVideoModeEnabled(),
          offlineMode: readOfflineMode(),
          trackHasVideo: checkedForTrack
              ? (!state.isCheckingAvailability && state.trackHasVideo)
              : false,
        ) ==
        null;
  }

  /// Switches the player to Video mode (or refreshes if [forceRefresh] is true).
  ///
  /// Fast path: if this track's [VideoPlayerController] is already warm in
  /// memory (from earlier Video playback or Song<->Video toggle), resumes
  /// instantaneously with ZERO preloader!
  Future<void> switchToVideo({bool forceRefresh = false}) async {
    final track = readCurrentTrack();
    final staticReason = videoUnavailableReason(
      track: track,
      videoModeEnabled: readVideoModeEnabled(),
      offlineMode: readOfflineMode(),
    );
    if (staticReason != null || track == null) {
      return;
    }

    if (_useNativeEngine) {
      if (!forceRefresh &&
          state.boundTrackId == track.id &&
          state.nativeTextureId != null &&
          state.activeVideoId != null &&
          state.errorMessage == null) {
        final needsCounterpart = state.isCounterpartVideo &&
            state.activeVideoId!.isNotEmpty &&
            state.activeVideoId != track.videoId;
        if (needsCounterpart && !_hasActiveCounterpartAudio) {
          _hasActiveCounterpartAudio = true;
          unawaited(
            switchCounterpartAudio(state.activeVideoId).catchError((_) {}),
          );
        }
        state = state.copyWith(
          mode: PlayerMediaMode.video,
          isResolving: false,
          isReady: true,
          isBuffering: false,
          clearUnavailable: true,
          clearError: true,
        );
        await _syncVideoNow(forceSeek: true);
        _startSyncLoop();
        return;
      }

      final hasVideo = await probeAvailabilityForTrack(
        track,
        forceRefresh: forceRefresh,
      );
      if (!mounted || !hasVideo) {
        return;
      }
      await _loadVideoForTrack(track, bypassCache: forceRefresh);
      return;
    }

    // Fast Path: warm controller already initialized for this exact track!
    // Zero loading spinner, instant seek to audio position (served from local disk cache).
    final warmCtrl = _videoController;
    if (!forceRefresh &&
        warmCtrl != null &&
        warmCtrl.value.isInitialized &&
        !warmCtrl.value.hasError &&
        state.boundTrackId == track.id) {
      final bundle = state.bundle;
      final needsCounterpart = bundle != null &&
          bundle.isCounterpart &&
          bundle.videoId.isNotEmpty &&
          bundle.videoId != track.videoId;
      if (needsCounterpart && !_hasActiveCounterpartAudio) {
        _hasActiveCounterpartAudio = true;
        unawaited(switchCounterpartAudio(bundle.videoId).catchError((_) {}));
      }

      state = state.copyWith(
        mode: PlayerMediaMode.video,
        isResolving: false,
        isReady: true,
        isBuffering: false,
        clearUnavailable: true,
        clearError: true,
      );
      await _syncVideoNow(forceSeek: true);
      _startSyncLoop();
      _scheduleNextTrackVideoPrefetch();
      return;
    }

    final hasVideo = await probeAvailabilityForTrack(
      track,
      forceRefresh: forceRefresh,
    );
    if (!mounted || !hasVideo) {
      return;
    }

    await _loadVideoForTrack(track, bypassCache: forceRefresh);
  }

  /// Switches back to Song (Album Art / Vinyl) mode.
  ///
  /// By default (`disposeWarmController: false`), pauses and keeps the active
  /// track's [VideoPlayerController] warm in memory so toggling Song -> Video
  /// again is instantaneous with zero preloader. Pass
  /// `disposeWarmController: true` on track change, Offline Mode, or Settings
  /// Video Mode disable.
  Future<void> switchToSong({
    bool clearUnavailable = true,
    bool disposeWarmController = false,
  }) async {
    _loadSeq++;
    _stopSyncLoop();
    final wasCounterpart = _hasActiveCounterpartAudio;
    _hasActiveCounterpartAudio = false;

    if (_useNativeEngine) {
      if (disposeWarmController) {
        unawaited(_nativeEngine!.unload(release: false).catchError((_) {}));
        state = state.copyWith(
          mode: PlayerMediaMode.song,
          isResolving: false,
          isReady: false,
          isBuffering: false,
          isFullscreen: false,
          isCounterpartVideo: false,
          clearNativeTexture: true,
          nativeVideoWidth: 0,
          nativeVideoHeight: 0,
          availableHeights: const <int>[],
          clearActiveVideo: true,
          clearActiveStream: true,
          clearError: true,
          clearUnavailable: clearUnavailable,
        );
      } else {
        unawaited(_nativeEngine!.pause().catchError((_) {}));
        state = state.copyWith(
          mode: PlayerMediaMode.song,
          isResolving: false,
          isBuffering: false,
          isFullscreen: false,
          clearError: true,
          clearUnavailable: clearUnavailable,
        );
      }
      if (wasCounterpart) {
        unawaited(switchCounterpartAudio(null).catchError((_) {}));
      }
      return;
    }

    if (disposeWarmController) {
      _disposeCurrentController();
      _disposeStandbyController();
      state = state.copyWith(
        mode: PlayerMediaMode.song,
        isResolving: false,
        isReady: false,
        isBuffering: false,
        isFullscreen: false,
        isCounterpartVideo: false,
        clearActiveVideo: true,
        clearActiveStream: true,
        clearError: true,
        clearUnavailable: clearUnavailable,
      );
    } else {
      // Keep warm controller paused in memory for instant re-entry!
      final ctrl = _videoController;
      if (ctrl != null && ctrl.value.isInitialized && ctrl.value.isPlaying) {
        unawaited(ctrl.pause().catchError((_) {}));
      }
      state = state.copyWith(
        mode: PlayerMediaMode.song,
        isResolving: false,
        isBuffering: false,
        isFullscreen: false,
        clearError: true,
        clearUnavailable: clearUnavailable,
      );
    }

    if (wasCounterpart) {
      unawaited(switchCounterpartAudio(null).catchError((_) {}));
    }
  }

  Future<void> toggleMode() async {
    if (state.isVideoMode) {
      await switchToSong();
    } else {
      await switchToVideo();
    }
  }

  void setFullscreen(bool fullscreen) {
    if (state.isFullscreen == fullscreen) return;
    state = state.copyWith(isFullscreen: fullscreen);
  }

  void clearUnavailableMessage() {
    if (state.unavailableMessage == null) return;
    state = state.copyWith(clearUnavailable: true);
  }

  /// Changes video resolution preference and swaps streams smoothly at the
  /// current playback position without interrupting audio.
  Future<void> setQualityPreference(VideoQualityPreference preference) async {
    if (state.qualityPreference == preference) return;
    state = state.copyWith(qualityPreference: preference);

    // Standby controller would have old quality; re-prepare on next tick
    _disposeStandbyController();

    if (!state.isVideoMode) return;
    if (_useNativeEngine) {
      final cap = _nativeMaxHeightFor(preference, readCellularDataSaver());
      await _nativeEngine!.setQuality(cap);
      return;
    }
    final bundle = state.bundle;
    final track = readCurrentTrack();
    if (bundle == null || track == null) return;

    final picked = bundle.pickBestStream(
      preference: preference,
      dataSaver: readCellularDataSaver(),
      estimatedMbps: _cacheProxy?.estimatedMbps,
    );
    if (picked == null || picked.url == state.activeStream?.url) return;

    final seq = ++_loadSeq;
    await _attachStreamController(
      track: track,
      bundle: bundle,
      preferredStream: picked,
      seq: seq,
    );
  }

  /// Called when Settings -> Video Mode is toggled ON or OFF.
  void onVideoModeSettingChanged(bool enabled) {
    if (!enabled) {
      _nextPrefetchTimer?.cancel();
      _activePrefetchSeq++;
      _nextPrefetchSeq++;
      _cacheProxy?.cancelPrefetchesExcept();
      unawaited(switchToSong(disposeWarmController: true));
    } else {
      clearUnavailableMessage();
      unawaited(probeAvailabilityForTrack(readCurrentTrack(), forceRefresh: true));
    }
  }

  /// Called when Settings -> Offline Mode changes.
  void onOfflineModeChanged(bool isOffline) {
    if (isOffline) {
      _nextPrefetchTimer?.cancel();
      _activePrefetchSeq++;
      _nextPrefetchSeq++;
      _cacheProxy?.cancelPrefetchesExcept();
      if (state.isVideoMode || _videoController != null) {
        unawaited(switchToSong(disposeWarmController: true));
      }
      state = state.copyWith(
        trackHasVideo: false,
        isCheckingAvailability: false,
      );
    } else {
      unawaited(probeAvailabilityForTrack(readCurrentTrack(), forceRefresh: true));
    }
  }

  /// Called when Settings -> Cellular Data Saver changes.
  void onCellularDataSaverChanged(bool dataSaver) {
    _disposeStandbyController();
    if (!state.isVideoMode) return;
    if (_useNativeEngine) {
      final cap = _nativeMaxHeightFor(state.qualityPreference, dataSaver);
      unawaited(_nativeEngine!.setQuality(cap).catchError((_) {}));
      return;
    }
    final bundle = state.bundle;
    final track = readCurrentTrack();
    if (bundle == null || track == null) return;
    final picked = bundle.pickBestStream(
      preference: state.qualityPreference,
      dataSaver: dataSaver,
      estimatedMbps: _cacheProxy?.estimatedMbps,
    );
    if (picked != null && picked.url != state.activeStream?.url) {
      final seq = ++_loadSeq;
      unawaited(
        _attachStreamController(
          track: track,
          bundle: bundle,
          preferredStream: picked,
          seq: seq,
        ),
      );
    }
  }

  /// Called whenever the active track changes in `SkiftAudioController`.
  ///
  /// - In Song mode: disposes the old track's warm controller and immediately
  ///   probes + caches the first 30s of the new track's video (and next track).
  /// - In Video mode: if a warm standby controller was already prepared for the
  ///   new track, swaps it in instantaneously (zero preloader!) so the next
  ///   music video plays automatically!
  void onTrackChanged(MediaTrack? track) {
    _hasActiveCounterpartAudio = false;
    _nextPrefetchTimer?.cancel();

    // Same track (e.g. repeat-one): keep warm controller & cached bytes intact!
    if (track != null && state.boundTrackId == track.id) {
      if (_useNativeEngine && state.nativeTextureId != null) {
        if (state.isVideoMode) {
          unawaited(_syncVideoNow(forceSeek: true));
        }
        return;
      }
      if (_videoController != null && _videoController!.value.isInitialized) {
        if (state.isVideoMode) {
          unawaited(_syncVideoNow(forceSeek: true));
        }
        return;
      }
    }

    if (!state.isVideoMode) {
      if (state.boundTrackId != track?.id) {
        if (_useNativeEngine) {
          unawaited(_nativeEngine!.unload(release: false).catchError((_) {}));
        }
        _disposeCurrentController();
        state = state.copyWith(
          boundTrackId: track?.id,
          clearBoundTrack: track == null,
          trackHasVideo: false,
          isReady: false,
          clearNativeTexture: true,
          nativeVideoWidth: 0,
          nativeVideoHeight: 0,
          availableHeights: const <int>[],
          clearBundle: true,
          clearActiveStream: true,
          clearActiveVideo: true,
          clearError: true,
          clearUnavailable: true,
        );
      }
      unawaited(probeAvailabilityForTrack(track));
      return;
    }

    if (track == null ||
        !readVideoModeEnabled() ||
        readOfflineMode() ||
        track.isLive ||
        track.provider != TrackProvider.ytmusic ||
        !DirectYtMusicClient.isValidVideoId(track.videoId ?? '')) {
      unawaited(switchToSong(disposeWarmController: true));
      unawaited(probeAvailabilityForTrack(track));
      return;
    }

    // Fast Path: Instant zero-load swap from pre-warmed standby controller!
    final standby = _standbyVideo;
    if (standby != null &&
        standby.trackId == track.id &&
        standby.controller.value.isInitialized &&
        !standby.controller.value.hasError) {
      _standbyVideo = null;
      _loadSeq++;
      _stopSyncLoop();
      _disposeCurrentController();

      _videoController = standby.controller;
      standby.controller.addListener(_onVideoControllerTick);

      final needsCounterpart = standby.bundle.isCounterpart &&
          standby.bundle.videoId.isNotEmpty &&
          standby.bundle.videoId != track.videoId;
      if (needsCounterpart) {
        _hasActiveCounterpartAudio = true;
        unawaited(
          switchCounterpartAudio(standby.bundle.videoId).catchError((_) {}),
        );
      }

      state = state.copyWith(
        mode: PlayerMediaMode.video,
        isResolving: false,
        isReady: true,
        isBuffering: false,
        trackHasVideo: true,
        isCheckingAvailability: false,
        availabilityTrackId: track.id,
        boundTrackId: track.id,
        activeVideoId: standby.bundle.videoId,
        isCounterpartVideo: standby.bundle.isCounterpart,
        videoTitle: standby.bundle.videoTitle.isNotEmpty
            ? standby.bundle.videoTitle
            : track.title,
        bundle: standby.bundle,
        activeStream: standby.stream,
        aspectRatio: standby.aspectRatio,
        clearError: true,
        clearUnavailable: true,
      );

      unawaited(_syncVideoNow(forceSeek: true));
      _startSyncLoop();
      _scheduleNextTrackVideoPrefetch();
      return;
    }

    // Otherwise dispose old track controller & load the new track's video
    // (which will read straight from disk if its first 30s were prefetched!)
    _disposeCurrentController();
    unawaited(_probeAndLoadVideoForTrack(track));
  }

  Future<void> _probeAndLoadVideoForTrack(MediaTrack track) async {
    final hasVideo = await probeAvailabilityForTrack(track);
    if (!mounted || readCurrentTrack()?.id != track.id) return;
    if (!hasVideo) {
      await switchToSong(disposeWarmController: true);
      return;
    }
    if (state.isVideoMode) {
      await _loadVideoForTrack(track);
    }
  }

  /// Called when `SkiftAudioController` play/pause state toggles.
  void onAudioPlayingChanged(bool isPlaying) {
    if (!state.isVideoMode || _isAppInBackground) return;
    if (_useNativeEngine) {
      unawaited(_syncVideoNow(forceSeek: false));
      return;
    }
    final ctrl = _videoController;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (isPlaying) {
      unawaited(_syncVideoNow(forceSeek: false));
    } else if (ctrl.value.isPlaying) {
      unawaited(ctrl.pause().catchError((_) {}));
    }
  }

  /// Called when `AudioFxState` speed or bypass changes.
  void onPlaybackSpeedChanged(double speed) {
    if (_useNativeEngine) {
      if (state.isVideoMode && !_isAppInBackground) {
        unawaited(_syncVideoNow(forceSeek: false));
      }
      return;
    }
    final ctrl = _videoController;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final clamped = speed.clamp(0.25, 2.0);
    if ((ctrl.value.playbackSpeed - clamped).abs() > 0.01) {
      unawaited(ctrl.setPlaybackSpeed(clamped).catchError((_) {}));
    }
  }

  /// Called immediately after the user seeks via scrubber or double-tap ±10s.
  Future<void> onAudioSeek(Duration target) async {
    if (!state.isVideoMode) return;
    if (_useNativeEngine) {
      await _nativeEngine!.syncClock(
        positionMs: target.inMilliseconds.clamp(0, 1 << 30),
        isPlaying: readAudioIsPlaying() && !_isAppInBackground,
        speed: readPlaybackSpeed().clamp(0.25, 2.0),
        forceSeek: true,
      );
      return;
    }
    final ctrl = _videoController;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    await _seekVideoSafely(ctrl, target);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _isAppInBackground = true;
      if (_useNativeEngine) {
        unawaited(_nativeEngine!.setForeground(false).catchError((_) {}));
        return;
      }
      final ctrl = _videoController;
      if (ctrl != null && ctrl.value.isInitialized && ctrl.value.isPlaying) {
        unawaited(ctrl.pause().catchError((_) {}));
      }
    } else if (state == AppLifecycleState.resumed) {
      _isAppInBackground = false;
      if (_useNativeEngine) {
        unawaited(_nativeEngine!.setForeground(true).catchError((_) {}));
        if (this.state.isVideoMode) {
          unawaited(_syncVideoNow(forceSeek: true));
        }
        return;
      }
      if (this.state.isVideoMode && this.state.isReady) {
        unawaited(_syncVideoNow(forceSeek: true));
      }
    }
  }

  Future<void> _loadVideoForTrack(
    MediaTrack track, {
    bool bypassCache = false,
  }) async {
    final seq = ++_loadSeq;
    _stopSyncLoop();
    _disposeCurrentController();

    if (_useNativeEngine) {
      state = state.copyWith(
        mode: PlayerMediaMode.video,
        isResolving: true,
        isReady: false,
        isBuffering: true,
        boundTrackId: track.id,
        videoTitle: track.title,
        clearBundle: true,
        clearActiveStream: true,
        clearActiveVideo: true,
        clearError: true,
        clearUnavailable: true,
      );

      try {
        final avail = await ytMusicClient.checkVideoAvailabilityForTrack(
          track,
          forceRefresh: bypassCache,
        );
        if (!mounted || seq != _loadSeq) return;
        if (!avail.hasVideo || !DirectYtMusicClient.isValidVideoId(avail.videoId)) {
          state = state.copyWith(
            isResolving: false,
            isReady: false,
            isBuffering: false,
            errorMessage: 'No playable music video found for this track.',
          );
          return;
        }

        final needsCounterpartAudio = avail.isCounterpart &&
            avail.videoId.isNotEmpty &&
            avail.videoId != track.videoId;
        if (needsCounterpartAudio) {
          _hasActiveCounterpartAudio = true;
          unawaited(switchCounterpartAudio(avail.videoId).catchError((_) {}));
        } else if (_hasActiveCounterpartAudio) {
          _hasActiveCounterpartAudio = false;
          unawaited(switchCounterpartAudio(null).catchError((_) {}));
        }

        state = state.copyWith(
          activeVideoId: avail.videoId,
          isCounterpartVideo: avail.isCounterpart,
          videoTitle: avail.title.isNotEmpty ? avail.title : track.title,
        );

        final cap = _nativeMaxHeightFor(
          state.qualityPreference,
          readCellularDataSaver(),
        );
        final textureId = await _nativeEngine!.load(
          videoId: avail.videoId,
          maxHeight: cap,
          positionMs: readAudioPosition().inMilliseconds.clamp(0, 1 << 30),
          isPlaying: readAudioIsPlaying() && !_isAppInBackground,
          speed: readPlaybackSpeed().clamp(0.25, 2.0),
          bypassCache: bypassCache,
        );
        if (!mounted || seq != _loadSeq) return;
        if (textureId != null) {
          state = state.copyWith(nativeTextureId: textureId);
        }
        _startSyncLoop();
      } catch (e) {
        if (!mounted || seq != _loadSeq) return;
        state = state.copyWith(
          isResolving: false,
          isReady: false,
          isBuffering: false,
          errorMessage: _formatVideoError(e),
        );
      }
      return;
    }

    final cachedBundle =
        bypassCache ? null : _getValidPrefetchedBundle(track.id);

    state = state.copyWith(
      mode: PlayerMediaMode.video,
      isResolving: true,
      isReady: false,
      isBuffering: true,
      boundTrackId: track.id,
      videoTitle: track.title,
      bundle: cachedBundle,
      clearBundle: cachedBundle == null,
      clearActiveStream: true,
      clearActiveVideo: true,
      clearError: true,
      clearUnavailable: true,
    );

    try {
      // Zero-data fast path: if this track's full video is already 100% cached
      // on local disk, attach directly from loopback cache without resolving or
      // consuming any mobile/Wi-Fi data!
      if (!bypassCache &&
          _cacheProxy != null &&
          _cacheProxy.isSupported &&
          state.qualityPreference == VideoQualityPreference.auto) {
        final completeHit = await _cacheProxy.prepareCompleteCachedStream(
          trackId: track.id,
          videoId: track.videoId,
        );
        if (!mounted || seq != _loadSeq) return;
        if (completeHit != null) {
          final syntheticBundle = cachedBundle ??
              ResolvedVideoBundle(
                videoId: completeHit.videoId,
                streams: <ResolvedVideoStream>[completeHit.playableStream],
                videoTitle: completeHit.videoTitle.isNotEmpty
                    ? completeHit.videoTitle
                    : track.title,
                isCounterpart: completeHit.isCounterpart,
                durationSec: track.durationSec,
              );
          final needsCounterpartAudio = completeHit.isCounterpart &&
              completeHit.videoId.isNotEmpty &&
              completeHit.videoId != track.videoId;
          if (needsCounterpartAudio) {
            _hasActiveCounterpartAudio = true;
            unawaited(
              switchCounterpartAudio(completeHit.videoId).catchError((_) {}),
            );
          } else if (_hasActiveCounterpartAudio) {
            _hasActiveCounterpartAudio = false;
            unawaited(switchCounterpartAudio(null).catchError((_) {}));
          }
          await _attachStreamController(
            track: track,
            bundle: syntheticBundle,
            preferredStream: completeHit.playableStream,
            seq: seq,
            alreadyProxied: true,
          );
          if (mounted && seq == _loadSeq && state.isReady) {
            return;
          }
        }
      }

      final bundle = cachedBundle ??
          await ytMusicClient.resolveVideoForTrack(
            track,
            bypassCache: bypassCache,
          );
      if (!mounted || seq != _loadSeq) return;

      if (bundle == null || bundle.streams.isEmpty) {
        state = state.copyWith(
          isResolving: false,
          isReady: false,
          isBuffering: false,
          errorMessage: 'No playable music video found for this track.',
        );
        return;
      }

      _storePrefetchedBundle(track.id, bundle);

      // Align audio track when switching Song (ATV) -> Official Music Video (OMV)
      final needsCounterpartAudio = bundle.isCounterpart &&
          bundle.videoId.isNotEmpty &&
          bundle.videoId != track.videoId;
      if (needsCounterpartAudio) {
        _hasActiveCounterpartAudio = true;
        unawaited(
          switchCounterpartAudio(bundle.videoId).catchError((_) {}),
        );
      } else if (_hasActiveCounterpartAudio) {
        _hasActiveCounterpartAudio = false;
        unawaited(switchCounterpartAudio(null).catchError((_) {}));
      }

      // Prefer an already-cached stream/itag in Auto mode so repeating a song
      // never switches resolution and re-downloads over the network.
      final cachedPreferred =
          (!bypassCache &&
                  _cacheProxy != null &&
                  _cacheProxy.isSupported &&
                  state.qualityPreference == VideoQualityPreference.auto)
              ? await _cacheProxy.findBestCachedStream(
                  videoId: bundle.videoId,
                  candidates: bundle.streams,
                )
              : null;
      if (!mounted || seq != _loadSeq) return;

      final preferred = cachedPreferred ??
          bundle.pickBestStream(
            preference: state.qualityPreference,
            dataSaver: readCellularDataSaver(),
            estimatedMbps: _cacheProxy?.estimatedMbps,
          );
      if (preferred == null) {
        state = state.copyWith(
          isResolving: false,
          isReady: false,
          isBuffering: false,
          errorMessage: 'No compatible video format available.',
        );
        return;
      }

      await _attachStreamController(
        track: track,
        bundle: bundle,
        preferredStream: preferred,
        seq: seq,
      );
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      state = state.copyWith(
        isResolving: false,
        isReady: false,
        isBuffering: false,
        errorMessage: _formatVideoError(e),
      );
    }
  }

  Future<void> _attachStreamController({
    required MediaTrack track,
    required ResolvedVideoBundle bundle,
    required ResolvedVideoStream preferredStream,
    required int seq,
    bool alreadyProxied = false,
  }) async {
    // Slow-network-safe fallback chain:
    // 1) Preferred stream (already 360p/480p on < 5 Mbps connections)
    // 2) Lowest-bitrate direct 360p H.264 fallback (if preferred stalls/times out)
    // 3) Remaining formats in bundle (e.g. HLS)
    final slowFallback = bundle.pickSlowNetworkFallback();
    final candidates = <ResolvedVideoStream>[
      preferredStream,
      if (slowFallback != null && slowFallback.url != preferredStream.url)
        slowFallback,
      for (final s in bundle.streams)
        if (s.url != preferredStream.url && s.url != slowFallback?.url) s,
    ];

    state = state.copyWith(
      isResolving: true,
      isBuffering: true,
      bundle: bundle,
      activeVideoId: bundle.videoId,
      isCounterpartVideo: bundle.isCounterpart,
      videoTitle: bundle.videoTitle.isNotEmpty ? bundle.videoTitle : track.title,
      clearError: true,
    );

    Object? lastError;
    for (var i = 0; i < candidates.length && i < 4; i++) {
      final candidate = candidates[i];
      if (!mounted || seq != _loadSeq) return;
      VideoPlayerController? nextCtrl;
      try {
        // Route direct MP4 through the local loopback disk-caching proxy so
        // prefetched 30s start at 0ms latency and active viewing caches all
        // remaining bytes to disk automatically!
        final playableStream = (alreadyProxied && i == 0)
            ? candidate
            : (_cacheProxy != null
                ? await _cacheProxy.preparePlayableStream(
                    videoId: bundle.videoId,
                    stream: candidate,
                  )
                : candidate);
        if (!mounted || seq != _loadSeq) return;

        if (!alreadyProxied && _cacheProxy != null && !candidate.isHls) {
          unawaited(
            _cacheProxy.rememberTrackVideoMapping(
              trackId: track.id,
              videoId: bundle.videoId,
              stream: candidate,
              videoTitle: bundle.videoTitle.isNotEmpty
                  ? bundle.videoTitle
                  : track.title,
              isCounterpart: bundle.isCounterpart,
            ),
          );
        }

        nextCtrl = _controllerFactory(playableStream);
        final initTimeout = i == 0 && candidates.length > 1
            ? const Duration(seconds: 8)
            : const Duration(seconds: 12);
        await nextCtrl.initialize().timeout(initTimeout);
        if (!mounted || seq != _loadSeq) {
          unawaited(nextCtrl.dispose().catchError((_) {}));
          return;
        }

        await nextCtrl.setVolume(0.0);
        await nextCtrl.setLooping(false);

        final speed = readPlaybackSpeed().clamp(0.25, 2.0);
        if ((speed - 1.0).abs() > 0.01) {
          await nextCtrl.setPlaybackSpeed(speed);
        }

        final targetPos = readAudioPosition();
        if (targetPos > Duration.zero) {
          await _seekVideoSafely(nextCtrl, targetPos);
        }
        if (!mounted || seq != _loadSeq) {
          unawaited(nextCtrl.dispose().catchError((_) {}));
          return;
        }

        _disposeCurrentController();
        _videoController = nextCtrl;
        nextCtrl.addListener(_onVideoControllerTick);

        final rawAr = nextCtrl.value.aspectRatio;
        final safeAr = (rawAr.isFinite && rawAr >= 0.5 && rawAr <= 3.0)
            ? rawAr
            : candidate.aspectRatio;

        state = state.copyWith(
          isResolving: false,
          isReady: true,
          isBuffering: nextCtrl.value.isBuffering,
          activeStream: candidate,
          aspectRatio: safeAr,
          clearError: true,
        );

        if (readAudioIsPlaying() && !_isAppInBackground) {
          await nextCtrl.play();
        }
        _startSyncLoop();
        // Now that the active video is running smoothly, make sure the next
        // track in queue has its first 30s cached & standby controller warmed!
        _scheduleNextTrackVideoPrefetch();
        return;
      } catch (e) {
        lastError = e;
        if (nextCtrl != null) {
          unawaited(nextCtrl.dispose().catchError((_) {}));
        }
      }
    }

    if (!mounted || seq != _loadSeq) return;
    state = state.copyWith(
      isResolving: false,
      isReady: false,
      isBuffering: false,
      errorMessage: _formatVideoError(lastError),
    );
  }

  static String _formatVideoError(Object? error) {
    if (error == null) return 'Unable to play video stream.';
    final raw = error.toString();
    final low = raw.toLowerCase();
    if (low.contains('channel-error') ||
        low.contains('missingpluginexception') ||
        low.contains('unable to establish connection on channel')) {
      return 'Native video player needs a full app rebuild/reinstall (not hot reload).';
    }
    if (low.contains('unimplementederror')) {
      return 'Video playback is not supported on this platform.';
    }
    if (low.contains('timeoutexception')) {
      return 'Video stream timed out. Tap Retry to try again.';
    }
    return 'Unable to play video stream right now. Tap Retry.';
  }

  void _onVideoControllerTick() {
    final ctrl = _videoController;
    if (!mounted || ctrl == null) return;
    final v = ctrl.value;
    if (v.hasError && state.errorMessage == null) {
      state = state.copyWith(
        isBuffering: false,
        errorMessage: v.errorDescription ?? 'Video stream interrupted.',
      );
      return;
    }
    if (v.isBuffering != state.isBuffering && state.isReady) {
      state = state.copyWith(isBuffering: v.isBuffering);
    }
  }

  void _startSyncLoop() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(milliseconds: 450), (_) {
      if (!mounted || !state.isVideoMode || _isAppInBackground) return;
      unawaited(_syncVideoNow(forceSeek: false));
    });
  }

  void _stopSyncLoop() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  Future<void> _syncVideoNow({required bool forceSeek}) async {
    if (_isAppInBackground) return;
    if (_useNativeEngine) {
      if (state.activeVideoId == null) return;
      try {
        await _nativeEngine!.syncClock(
          positionMs: readAudioPosition().inMilliseconds.clamp(0, 1 << 30),
          isPlaying: readAudioIsPlaying(),
          speed: readPlaybackSpeed().clamp(0.25, 2.0),
          forceSeek: forceSeek,
        );
      } catch (_) {}
      return;
    }

    final ctrl = _videoController;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    final audioPlaying = readAudioIsPlaying();
    final audioPos = readAudioPosition();
    final vVal = ctrl.value;

    // Keep speed matched
    final desiredSpeed = readPlaybackSpeed().clamp(0.25, 2.0);
    if ((vVal.playbackSpeed - desiredSpeed).abs() > 0.02) {
      try {
        await ctrl.setPlaybackSpeed(desiredSpeed);
      } catch (_) {}
    }

    // Keep volume muted so just_audio owns 100% of audio
    if (vVal.volume > 0.001) {
      try {
        await ctrl.setVolume(0.0);
      } catch (_) {}
    }

    // Drift correction & seamless Repeat-One restart (420ms threshold avoids
    // micro-stutter on ExoPlayer/AVPlayer; explicit loop-wrap restarts immediately
    // even if video reached EOF/buffering at the end of the track).
    final driftMs = (vVal.position.inMilliseconds - audioPos.inMilliseconds).abs();
    final loopedToStart = audioPos.inMilliseconds < 1500 &&
        (vVal.isCompleted || vVal.position.inMilliseconds > 8000);
    if (forceSeek ||
        (loopedToStart && !_isSeekingVideo) ||
        (driftMs > 420 && !vVal.isBuffering && !_isSeekingVideo)) {
      await _seekVideoSafely(ctrl, audioPos);
    }

    if (audioPlaying && !ctrl.value.isPlaying) {
      try {
        await ctrl.play();
      } catch (_) {}
    } else if (!audioPlaying && ctrl.value.isPlaying) {
      try {
        await ctrl.pause();
      } catch (_) {}
    }
  }

  Future<void> _seekVideoSafely(
    VideoPlayerController ctrl,
    Duration target,
  ) async {
    if (_isSeekingVideo) return;
    _isSeekingVideo = true;
    try {
      final vidDur = ctrl.value.duration;
      final clamped = vidDur > Duration.zero
          ? Duration(
              milliseconds: target.inMilliseconds.clamp(
                0,
                (vidDur.inMilliseconds - 250).clamp(0, vidDur.inMilliseconds),
              ),
            )
          : target;
      await ctrl.seekTo(clamped);
    } catch (_) {
      // Ignore transient seek errors during teardown
    } finally {
      _isSeekingVideo = false;
    }
  }

  void _disposeCurrentController() {
    final old = _videoController;
    _videoController = null;
    if (old != null) {
      old.removeListener(_onVideoControllerTick);
      unawaited(old.pause().catchError((_) {}));
      unawaited(old.dispose().catchError((_) {}));
    }
  }

  void _disposeStandbyController() {
    final old = _standbyVideo;
    _standbyVideo = null;
    if (old != null) {
      unawaited(old.controller.pause().catchError((_) {}));
      unawaited(old.controller.dispose().catchError((_) {}));
    }
  }

  @override
  void dispose() {
    _loadSeq++;
    _availabilitySeq++;
    _activePrefetchSeq++;
    _nextPrefetchSeq++;
    _nextPrefetchTimer?.cancel();
    _stopSyncLoop();
    _nativeEventsSub?.cancel();
    _nativeEventsSub = null;
    if (_nativeEngine != null) {
      unawaited(_nativeEngine.unload(release: true).catchError((_) {}));
    }
    _disposeCurrentController();
    _disposeStandbyController();
    if (_ownsCacheProxy && _cacheProxy != null) {
      unawaited(_cacheProxy.dispose());
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
