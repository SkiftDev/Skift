import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../models/audio_fx_state.dart';
import '../models/audio_quality_catalog.dart';
import '../models/media_track.dart';
import '../models/music_style.dart';
import '../models/ytm_search_models.dart';
import '../network/direct_lossless_providers_client.dart';
import '../network/direct_radio_client.dart';
import '../network/direct_soundcloud_client.dart';
import '../network/direct_ytmusic_client.dart';
import '../network/skift_api_client.dart';
import '../network/resolved_audio_stream.dart';
import '../providers/audio_provider_extensions_controller.dart';
import 'automix.dart';
import 'crossfade_replaygain.dart';
import 'skift_audio_handler.dart';
import 'skift_sound_lab_dsp.dart';
import 'next_track_audio_cache.dart';
import 'playback_session.dart';
import 'sound_lab_presets.dart';
import 'spatial_stream_policy.dart';

export 'playback_session.dart' show PlaybackRepeatMode;

part 'playback_sessions.dart';
part 'automix_playback.dart';

/// The actual two-track overlap, excluding same-track quality switches.
/// Read on demand so animations can follow the gain clock at display refresh
/// rate without sending progress events through playback state.
typedef TrackCrossfade = ({
  String trackId,
  Duration duration,
  Duration Function() elapsed,
});

class PlaybackState {
  const PlaybackState({
    this.currentTrack,
    this.queue = const [],
    this.queueIndex = -1,
    this.isPlaying = false,
    this.isBuffering = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.errorMessage,
    this.activeStreamSource,
    this.activeStream,
    this.qualityFallbackNotice,
    this.isSwitchingQuality = false,
    this.isShuffled = false,
    this.repeatMode = PlaybackRepeatMode.off,
    this.prefetchedNextTrackId,
    this.relatedTracks = const [],
    this.isLoadingRelated = false,
    this.relatedSeedTrackId,
    this.autoplayRelated = true,
    this.fixedQueueId = '',
    this.radioTunerChips = const [],
    this.activeRadioTunerLabel = 'All',
    this.androidAudioSessionId,
    this.playerVolume = 1.0,
    this.manualPlaySeq = 0,
  });

  final MediaTrack? currentTrack;
  final List<MediaTrack> queue;
  final int queueIndex;
  final bool isPlaying;
  final bool isBuffering;
  final Duration position;
  final Duration duration;
  final String? errorMessage;
  final String? activeStreamSource;
  final ResolvedAudioStream? activeStream;
  final String? qualityFallbackNotice;
  final bool isSwitchingQuality;
  final bool isShuffled;
  final PlaybackRepeatMode repeatMode;
  final String? prefetchedNextTrackId;
  final List<MediaTrack> relatedTracks;
  final bool isLoadingRelated;
  final String? relatedSeedTrackId;
  final bool autoplayRelated;
  /// An explicitly ordered, finite program such as a two-sided mixtape.
  final String fixedQueueId;
  bool get canAutoplayRelated => fixedQueueId.isEmpty && autoplayRelated;
  final List<YtmRadioTunerChip> radioTunerChips;
  final String activeRadioTunerLabel;
  final int? androidAudioSessionId;
  final double playerVolume;
  final int manualPlaySeq;

  double get progress {
    if (currentTrack?.isLive == true) return 1.0;
    final totalMs = duration.inMilliseconds;
    if (totalMs <= 0) return 0.0;
    return (position.inMilliseconds / totalMs).clamp(0.0, 1.0);
  }

  PlaybackState copyWith({
    MediaTrack? currentTrack,
    List<MediaTrack>? queue,
    int? queueIndex,
    bool? isPlaying,
    bool? isBuffering,
    Duration? position,
    Duration? duration,
    String? errorMessage,
    bool clearError = false,
    String? activeStreamSource,
    bool clearSource = false,
    ResolvedAudioStream? activeStream,
    bool clearActiveStream = false,
    String? qualityFallbackNotice,
    bool clearQualityFallback = false,
    bool? isSwitchingQuality,
    bool? isShuffled,
    PlaybackRepeatMode? repeatMode,
    String? prefetchedNextTrackId,
    bool clearPrefetched = false,
    List<MediaTrack>? relatedTracks,
    bool? isLoadingRelated,
    String? relatedSeedTrackId,
    bool clearRelatedSeed = false,
    bool? autoplayRelated,
    String? fixedQueueId,
    List<YtmRadioTunerChip>? radioTunerChips,
    String? activeRadioTunerLabel,
    int? androidAudioSessionId,
    bool clearAndroidAudioSessionId = false,
    double? playerVolume,
    int? manualPlaySeq,
  }) {
    return PlaybackState(
      currentTrack: currentTrack ?? this.currentTrack,
      queue: queue ?? this.queue,
      queueIndex: queueIndex ?? this.queueIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      activeStreamSource:
          clearSource ? null : (activeStreamSource ?? this.activeStreamSource),
      activeStream: (clearActiveStream || clearSource)
          ? null
          : (activeStream ?? this.activeStream),
      qualityFallbackNotice: (clearQualityFallback || clearSource)
          ? null
          : (qualityFallbackNotice ?? this.qualityFallbackNotice),
      isSwitchingQuality: isSwitchingQuality ?? this.isSwitchingQuality,
      isShuffled: isShuffled ?? this.isShuffled,
      repeatMode: repeatMode ?? this.repeatMode,
      prefetchedNextTrackId: clearPrefetched
          ? null
          : (prefetchedNextTrackId ?? this.prefetchedNextTrackId),
      relatedTracks: relatedTracks ?? this.relatedTracks,
      isLoadingRelated: isLoadingRelated ?? this.isLoadingRelated,
      relatedSeedTrackId: clearRelatedSeed
          ? null
          : (relatedSeedTrackId ?? this.relatedSeedTrackId),
      autoplayRelated: autoplayRelated ?? this.autoplayRelated,
      fixedQueueId: fixedQueueId ?? this.fixedQueueId,
      radioTunerChips: radioTunerChips ?? this.radioTunerChips,
      activeRadioTunerLabel:
          activeRadioTunerLabel ?? this.activeRadioTunerLabel,
      androidAudioSessionId: clearAndroidAudioSessionId
          ? null
          : (androidAudioSessionId ?? this.androidAudioSessionId),
      playerVolume: playerVolume ?? this.playerVolume,
      manualPlaySeq: manualPlaySeq ?? this.manualPlaySeq,
    );
  }
}

class _PreparedStandbyTrack {
  const _PreparedStandbyTrack({
    required this.trackId,
    required this.qualityKey,
    required this.sourceLabel,
    this.stream,
    this.duration,
    this.isLocalFile = false,
    this.replayGain,
  });

  final String trackId;
  final String qualityKey;
  final String sourceLabel;
  final ResolvedAudioStream? stream;
  final Duration? duration;
  final bool isLocalFile;
  final Future<ReplayGainInfo>? replayGain;
}

class _ResolvedPrefetchTarget {
  const _ResolvedPrefetchTarget({
    required this.trackId,
    required this.qualityKey,
    required this.url,
    required this.headers,
    required this.isHls,
    required this.isDash,
    required this.sourceLabel,
    this.stream,
    this.durationSec = 0,
  });

  final String trackId;
  final String qualityKey;
  final String url;
  final Map<String, String> headers;
  final bool isHls;
  final bool isDash;
  final String sourceLabel;
  final ResolvedAudioStream? stream;
  final int durationSec;
}

class _DirectResolutionResult {
  const _DirectResolutionResult({
    required this.candidates,
    this.fallbackNotice,
  });

  final List<ResolvedAudioStream> candidates;
  final String? fallbackNotice;
}

/// Manages real `just_audio` playback across:
/// - Local on-device audio files (`AudioSource.file`, works 100% offline)
/// - Direct on-device YouTube Music & SoundCloud streams
/// - Live Radio & Skift Vault streams
class SkiftAudioController extends StateNotifier<PlaybackState> {
  SkiftAudioController({
    required this.readConfig,
    required this.readFx,
    required this.ytMusicClient,
    required this.soundCloudClient,
    this.apiClient,
    DirectLosslessProvidersClient? losslessClient,
    DirectRadioClient? radioClient,
    NextTrackAudioCache? audioCache,
    SkiftAudioHandler? audioHandler,
    this.onFavorite,
    MusicStyle musicStyle = const MusicStyle(),
    SkiftSoundLabDsp? soundLabDsp,
    this.readOfflineMode,
    this.readGaplessPlayback,
    this.readCellularDataSaver,
    this.readCrossfadeSeconds,
    this.readAutomixEnabled,
    this.readAutomixStyle,
    this.readWindow = readMixWindow,
    this.readReplayGainMode,
    this.readReplayGainPreampDb,
    this.readReplayGainPreventClipping,
    this.onReplayGainOffsetDbChanged,
    this.readPauseOnHeadsetDisconnect,
    this.readIsDirectUsbActive,
    this.readPauseOnMute,
    this.readAutoShuffleQueue,
    this.readSeekStepSeconds,
    this.readSkipPreviousRestartSeconds,
    this.readSmoothPlayPauseFade,
    this.readMaxVolumePercent,
    this.lookupDownloadedFilePath,
    this.onTrackStarted,
    this.onTrackDurationResolved,
    this.onListeningSecondsElapsed,
    this.onTrackPlaybackEnded,
    this.rankRelated,
    this.captureSessionSound,
    this.restoreSessionSound,
    this.sessionSoundReady,
    MediaTrack? initialLastPlayedTrack,
    bool autoHydrateLastPlayed = true,
    @visibleForTesting AudioPlayer? audioPlayer,
  })  : losslessClient = losslessClient ?? DirectLosslessProvidersClient(),
        radioClient = radioClient ?? DirectRadioClient(),
        _audioCache = audioCache ?? NextTrackAudioCache(),
        _musicStyle = musicStyle,
        _audioHandler = audioHandler,
        _soundLabDsp = soundLabDsp ?? SkiftSoundLabDsp(),
        _player = audioPlayer ??
            AudioPlayer(
              useProxyForRequestHeaders: false,
              audioLoadConfiguration: _buildResilientLoadConfig(),
            ),
        super(_initialPlaybackStateFor(initialLastPlayedTrack)) {
    if (state.currentTrack != null) {
      _originalQueue = List<MediaTrack>.unmodifiable(state.queue);
    }
    _attachMediaSession();
    _initAudioSession();
    _bindPlayerStreams();
    unawaited(_audioCache.ensureHydrated());
    unawaited(_hydrateAutoplayPreference());
    if (autoHydrateLastPlayed && state.currentTrack == null) {
      unawaited(_hydrateLastPlayedTrack());
    }
    unawaited(
      _soundLabDsp.updateParams(
        readFx(),
        isLiveTrack: false,
        masterVolumeDb: _currentMasterVolumeDb(),
        softwareMasterVolume: false,
        initial: true,
      ),
    );
  }

  final SkiftAppConfig Function() readConfig;
  final AudioFxState Function() readFx;
  final Map<String, dynamic> Function()? captureSessionSound;
  final void Function(Map<String, dynamic>)? restoreSessionSound;
  final Future<void>? sessionSoundReady;
  late final sessions = PlaybackSessions._(this);
  PlaybackState get _playback => state;
  bool get _alive => mounted;
  Duration? _pendingPosition;
  bool _streamVersion = false;

  Future<void> _clearSessionPlayer({bool clearTrack = true}) async {
    _pendingPosition = null;
    _relatedRequestSeq++;
    _preparedNext = null;
    _inFlightResolvedNext = null;
    _activeCacheKey = null;
    _activeRadioContinuationToken = '';
    _activeRadioPlaylistId = '';
    _activeRadioSeedVideoId = '';
    _recentPlayedIds.clear();
    _relatedSessionCache.clear();
    _relatedSource = const [];
    _autoAddedIds.clear();
    _streamVersion = false;
    await stop();
    if (!mounted || !clearTrack) return;
    _originalQueue = const [];
    state = PlaybackState(
      autoplayRelated: state.autoplayRelated,
      playerVolume: state.playerVolume,
      manualPlaySeq: state.manualPlaySeq,
    );
    _syncMediaSession(syncTrack: true, syncQueue: true);
  }

  void _installSession(PlaybackSession session) {
    _originalQueue = List.unmodifiable(session.original);
    _pendingPosition = session.position;
    _streamVersion = session.streamVersion;
    state = PlaybackState(
      currentTrack: session.current,
      fixedQueueId: session.fixedQueueId,
      queue: List.unmodifiable(session.queue),
      queueIndex: session.index,
      duration: Duration(seconds: session.current.durationSec),
      position: session.position,
      isShuffled: session.shuffled,
      repeatMode: session.repeat,
      autoplayRelated: state.autoplayRelated,
      playerVolume: state.playerVolume,
      manualPlaySeq: state.manualPlaySeq,
    );
    _positionNotifier.value = session.position;
    restoreSessionSound?.call(session.sound);
    _syncMediaSession(syncTrack: true, syncQueue: true);
  }

  final DirectYtMusicClient ytMusicClient;
  final DirectSoundCloudClient soundCloudClient;
  final SkiftApiClient? apiClient;
  final DirectLosslessProvidersClient losslessClient;
  final DirectRadioClient radioClient;
  final NextTrackAudioCache _audioCache;
  SkiftAudioHandler? _audioHandler;
  final SkiftSoundLabDsp _soundLabDsp;
  final bool Function()? readOfflineMode;
  final bool Function()? readGaplessPlayback;
  final bool Function()? readCellularDataSaver;
  final int Function()? readCrossfadeSeconds;
  final bool Function()? readAutomixEnabled;
  final AutomixStyle Function()? readAutomixStyle;
  final WindowReader readWindow;
  final _mixAnalysis = _MixAnalysis();
  _MixControls? _mixControls;
  Timer? _mixCue;
  final ReplayGainMode Function()? readReplayGainMode;
  final double Function()? readReplayGainPreampDb;
  final bool Function()? readReplayGainPreventClipping;
  final void Function(double? gainDb)? onReplayGainOffsetDbChanged;
  final bool Function()? readPauseOnHeadsetDisconnect;
  final bool Function()? readIsDirectUsbActive;
  final bool Function()? readPauseOnMute;
  final bool Function()? readAutoShuffleQueue;
  final int Function()? readSeekStepSeconds;
  final int Function()? readSkipPreviousRestartSeconds;
  final bool Function()? readSmoothPlayPauseFade;
  final int Function()? readMaxVolumePercent;
  final String? Function(MediaTrack track)? lookupDownloadedFilePath;
  bool _bitPerfectEnabled = false;
  double _sleepFadeMultiplier = 1.0;
  int _playPauseFadeSeq = 0;
  final void Function(MediaTrack track, MediaTrack? nextTrack)? onTrackStarted;
  final List<MediaTrack> Function(List<MediaTrack>)? rankRelated;
  final void Function(String trackId, int durationSec)? onTrackDurationResolved;
  final void Function(
    MediaTrack track,
    int deltaSec, {
    bool forcePersist,
  })? onListeningSecondsElapsed;
  final void Function(
    MediaTrack track,
    int listenedSec,
    int durationSec,
  )? onTrackPlaybackEnded;
  SkiftMediaCommandDelegate? _mediaCommandDelegate;
  String? _activeCounterpartVideoId;
  final List<void Function(Duration)> _seekListeners = [];

  void addSeekListener(void Function(Duration target) listener) {
    if (!_seekListeners.contains(listener)) {
      _seekListeners.add(listener);
    }
  }

  void removeSeekListener(void Function(Duration target) listener) {
    _seekListeners.remove(listener);
  }

  final Map<String, String> _spotifyMatchedVideoIds = <String, String>{};

  bool get isOfflineMode => readOfflineMode?.call() ?? false;
  bool get isGaplessPlaybackEnabled => readGaplessPlayback?.call() ?? true;
  bool get isCellularDataSaverEnabled => readCellularDataSaver?.call() ?? false;
  int get crossfadeSeconds => (readCrossfadeSeconds?.call() ?? 0).clamp(0, 12);
  bool get isAutomixEnabled => readAutomixEnabled?.call() ?? false;
  bool get isCrossfadeOrAutomixActive =>
      crossfadeSeconds > 0 || isAutomixEnabled;
  ReplayGainMode get replayGainMode =>
      readReplayGainMode?.call() ?? ReplayGainMode.off;
  double get replayGainPreampDb =>
      (readReplayGainPreampDb?.call() ?? 0.0).clamp(-6.0, 6.0);
  bool get replayGainPreventClipping =>
      readReplayGainPreventClipping?.call() ?? true;
  int get seekStepSeconds => (readSeekStepSeconds?.call() ?? 15).clamp(5, 60);
  int get skipPreviousRestartSeconds =>
      (readSkipPreviousRestartSeconds?.call() ?? 3).clamp(0, 30);
  bool get isSmoothPlayPauseFadeEnabled =>
      readSmoothPlayPauseFade?.call() ?? false;
  int get maxVolumePercent =>
      (readMaxVolumePercent?.call() ?? 100).clamp(50, 100);

  /// Applies a temporary volume multiplier (used by Sleep Timer gentle fade-out)
  /// without mutating the user's saved [PlaybackState.playerVolume].
  Future<void> setSleepFadeMultiplier(double factor) async {
    final clamped = factor.clamp(0.0, 1.0);
    if ((_sleepFadeMultiplier - clamped).abs() < 0.002) return;
    _sleepFadeMultiplier = clamped;
    await _applyEffectivePlayerVolume();
  }

  /// Re-applies the active effective volume (e.g., after Safe Hearing Volume
  /// Limiter changes in settings).
  Future<void> refreshEffectiveVolume() => _applyEffectivePlayerVolume();

  /// Relative seek helper clamped to `[0, duration]` (no-op for live streams).
  Future<void> seekByDelta(Duration delta) async {
    final track = state.currentTrack;
    if (track == null || track.isLive) return;
    final current = positionListenable.value;
    final target = current + delta;
    await seek(target < Duration.zero ? Duration.zero : target);
  }

  StreamQuality _effectiveQualityFor(StreamQuality requested) {
    if (!isCellularDataSaverEnabled) return requested;
    return requested == StreamQuality.low
        ? StreamQuality.low
        : StreamQuality.medium;
  }

  /// Applies the `Gapless Queue Transitions` setting immediately.
  void onGaplessPlaybackChanged(bool enabled) {
    if (!enabled && !isCrossfadeOrAutomixActive) {
      _prefetchTimer?.cancel();
      _prefetchSeq++;
      _inFlightPrefetchTrackId = null;
      _inFlightPrefetchQualityKey = null;
      _inFlightResolvedNext = null;
      _audioCache.cancelInFlight(slot: 'next');
      _preparedNext = null;
      _updateProtectedCacheIds();
      if (state.prefetchedNextTrackId != null) {
        state = state.copyWith(clearPrefetched: true);
      }
      return;
    }
    _scheduleNextTrackPrefetch();
  }

  /// Applies Crossfade / Automix settings immediately.
  void onCrossfadeSettingsChanged() {
    _mixCue?.cancel();
    if (!isAutomixEnabled) {
      _mixAnalysis.reset();
      _mixControls?.restore();
      _mixControls = null;
    }
    if (!isCrossfadeOrAutomixActive) {
      _cancelActiveCrossfade(keepCurrentTrack: true);
      if (!isGaplessPlaybackEnabled) {
        _prefetchTimer?.cancel();
        _prefetchSeq++;
        _inFlightPrefetchTrackId = null;
        _inFlightPrefetchQualityKey = null;
        _inFlightResolvedNext = null;
        _audioCache.cancelInFlight(slot: 'next');
        _preparedNext = null;
        _updateProtectedCacheIds();
        if (state.prefetchedNextTrackId != null) {
          state = state.copyWith(clearPrefetched: true);
        }
      }
      return;
    }
    _scheduleNextTrackPrefetch();
  }

  /// Re-applies ReplayGain / Loudness Normalization to the active track.
  Future<void> onReplayGainSettingsChanged() async {
    final track = state.currentTrack;
    if (track != null) {
      await _refreshActiveReplayGain(track, stream: state.activeStream);
    }
    await _applyEffectivePlayerVolume();
  }

  /// Applies a change to the Dolby Atmos / spatial bitstream mode immediately:
  /// clears preloaded upcoming tracks and quality caches, then reloads the
  /// active online track at its current playback position.
  Future<void> onSpatialStreamModeChanged(SpatialStreamMode mode) async {
    _cancelActiveCrossfade();
    _preparedNext = null;
    _prefetchTimer?.cancel();
    _qualityPreloadTimer?.cancel();
    _prefetchSeq++;
    _inFlightPrefetchTrackId = null;
    _inFlightPrefetchQualityKey = null;
    _inFlightResolvedNext = null;
    _qualityBundles.clear();
    _qualityBundleRevisions.clear();
    _audioCache.cancelInFlight(slot: 'next');
    _updateProtectedCacheIds();

    if (isOfflineMode) return;
    final current = state.currentTrack;
    if (current == null || current.isLocal || current.isLive) {
      _scheduleNextTrackPrefetch();
      return;
    }
    if (!_isDirectResolvable(current)) {
      _scheduleNextTrackPrefetch();
      return;
    }
    final pinned = _trackFormatOverrides[current.id];
    if (pinned != null && pinned.isSpatial && !mode.allowsSpatial) {
      _trackFormatOverrides.remove(current.id);
    }
    await _reloadActiveTrackAtCurrentPosition(
      current,
      quality: _effectiveQualityFor(readFx().quality),
    );
  }

  /// Applies the `Cellular Data Saver` setting immediately to queued/active streams.
  Future<void> onCellularDataSaverChanged(bool enabled) async {
    await onQualityPresetChanged(readFx().quality);
  }

  bool _isOfflinePlayable(MediaTrack track) {
    if (track.isLocal) return true;
    final downloaded = lookupDownloadedFilePath?.call(track);
    if (downloaded != null && downloaded.isNotEmpty) return true;
    final activeKey = _qualityCacheKeyFor(track, readFx().quality);
    if (_audioCache.getCachedEntry(activeKey) != null) return true;
    return _audioCache.getAnyCachedEntryForPrefix('${track.id}__') != null;
  }

  static const String _prefAutoplayRelatedKey = 'skift_autoplay_related_v1';
  static const String prefLastPlayedTrackKey = 'skift_last_played_track_v1';

  static bool _isRestorableTrack(MediaTrack? track) {
    if (track == null || track.isLive || track.id.isEmpty) return false;
    if (track.isLocal && !kIsWeb) {
      try {
        if (!track.localFilePath.startsWith('content://') &&
            !File(track.localFilePath).existsSync()) {
          return false;
        }
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  static PlaybackState _initialPlaybackStateFor(MediaTrack? restored) {
    if (!_isRestorableTrack(restored)) {
      return const PlaybackState();
    }
    final track = restored!;
    return PlaybackState(
      currentTrack: track,
      queue: <MediaTrack>[track],
      queueIndex: 0,
      isPlaying: false,
      isBuffering: false,
      position: Duration.zero,
      duration:
          Duration(seconds: track.durationSec > 0 ? track.durationSec : 0),
    );
  }

  /// Loads the last played music track saved before app restart, or `null` if
  /// none exists or its local file was removed. Never restores old playback
  /// position — playback always resets to `0:00` paused like YouTube Music.
  static Future<MediaTrack?> loadSavedLastPlayedTrack() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefLastPlayedTrackKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final track = MediaTrack.tryFromJson(decoded);
      if (!_isRestorableTrack(track)) return null;
      return track;
    } catch (_) {
      return null;
    }
  }

  final Map<String, ResolvedAudioStream> _trackFormatOverrides = {};
  final Map<String, TrackQualityBundle> _qualityBundles = {};
  final Map<String, int> _qualityBundleRevisions = {};
  final Map<String, Future<TrackQualityBundle>> _inFlightQualityInspections =
      {};
  final Map<String, List<MediaTrack>> _relatedSessionCache = {};
  final _autoAddedIds = <String>{};
  List<MediaTrack> _relatedSource = const [];

  /// Re-rank only automatic suggestions. Keep user-added songs and the
  /// currently playing item at their original positions.
  void refreshRecommendations() {
    final rank = rankRelated;
    if (rank == null || !mounted) return;
    final related =
        _relatedSource.isEmpty ? state.relatedTracks : _relatedSource;
    if (related.isEmpty && _autoAddedIds.isEmpty) return;
    final upcoming = state.queue
        .skip(state.queueIndex + 1)
        .where((t) => _autoAddedIds.contains(t.id))
        .toList();
    final order = {for (final (i, id) in _autoAddedIds.indexed) id: i};
    upcoming.sort((a, b) => order[a.id]!.compareTo(order[b.id]!));
    final ranked = rank(upcoming);
    final retained = ranked.map((t) => t.id).toSet();
    final removed = upcoming.map((t) => t.id).toSet().difference(retained);
    var index = 0;
    final queue = <MediaTrack>[];
    for (final (i, item) in state.queue.indexed) {
      if (i <= state.queueIndex || !_autoAddedIds.contains(item.id)) {
        queue.add(item);
      } else if (!removed.contains(item.id)) {
        queue.add(ranked[index++]);
      }
    }
    if (removed.isNotEmpty) {
      _originalQueue =
          _originalQueue.where((t) => !removed.contains(t.id)).toList();
      _autoAddedIds.removeAll(removed);
    }
    if (!state.isShuffled && upcoming.isNotEmpty) {
      _originalQueue = List.unmodifiable(queue);
    }
    state = state.copyWith(
      relatedTracks: isOfflineMode ? const [] : rank(related),
      queue: upcoming.isEmpty ? state.queue : List.unmodifiable(queue),
    );
    _scheduleNextTrackPrefetch();
    _syncMediaSession(syncQueue: true);
  }

  final List<String> _recentPlayedIds = [];
  int _relatedRequestSeq = 0;
  bool _isAdvancingRelated = false;
  bool _isToppingUpQueue = false;
  String _activeRadioContinuationToken = '';
  String _activeRadioPlaylistId = '';
  String _activeRadioVisitorData = '';
  String _activeRadioSeedVideoId = '';

  static const int _ytMusicQueueBatchSize = 25;
  static const int _ytMusicQueueRefillThreshold = 5;
  static const int _ytMusicMaxQueueLength = 120;
  static const int _ytMusicHistoryKeepCount = 30;

  // Disable just_audio's local cleartext 127.0.0.1 HTTP proxy:
  // SoundCloud HLS (.m3u8) playlists are served with `Content-Encoding: gzip`,
  // which just_audio's Dart proxy auto-decompresses while still forwarding the
  // `content-encoding: gzip` response header, causing ExoPlayer/AVPlayer to
  // fail/stall parsing the playlist. Native ExoPlayer (DefaultHttpDataSource)
  // and AVPlayer (AVURLAsset) handle HTTPS headers and gzip directly.
  AudioPlayer _player;
  AudioPlayer? _standbyPlayer;
  AudioPlayer? _fadingOutPlayer;
  AudioPlayer? _inFlightQualitySwitchPlayer;
  _PreparedStandbyTrack? _preparedNext;
  Timer? _prefetchTimer;
  Timer? _qualityPreloadTimer;
  Timer? _crossfadeTimer;
  bool _isCrossfading = false;
  TrackCrossfade? _trackCrossfade;
  TrackCrossfade? get trackCrossfade => _trackCrossfade;
  int _prefetchSeq = 0;
  int _currentTrackCacheSeq = 0;
  bool _isPlayingCurrentFromLocalFile = false;
  bool _isCurrentTrackCacheable = false;
  String? _activeCacheKey;
  String? _inFlightPrefetchTrackId;
  String? _inFlightPrefetchQualityKey;
  _ResolvedPrefetchTarget? _inFlightResolvedNext;
  bool _isEmergencyBufferingStandby = false;
  bool _isRecoveringFromCache = false;
  ReplayGainInfo _activeReplayGain = ReplayGainInfo.empty;
  final Map<String, ReplayGainInfo> _replayGainCache =
      <String, ReplayGainInfo>{};
  final Map<String, int> _knownTrackDurations = <String, int>{};
  final Set<String> _attemptedDurationVids = <String>{};
  bool _isResolvingQueueDurations = false;

  final List<StreamSubscription<dynamic>> _subs = [];
  final ValueNotifier<Duration> _positionNotifier =
      ValueNotifier(Duration.zero);
  List<MediaTrack> _originalQueue = const [];
  int _playRequestSeq = 0;
  bool _boomBoxPowerOff = false;

  int _completedHandledForSeq = -1;
  bool _isHandlingCompletion = false;
  bool _isResolvingStream = false;
  bool _keepForegroundDuringTransition = false;
  double _lastNonZeroVolume = 1.0;
  DateTime? _statsTickWallClock;
  MediaTrack? _statsActiveTrack;
  int _statsAccumulatedMs = 0;

  void _accumulateListeningProgress(
    MediaTrack? track, {
    required bool isPlaying,
    required bool isBuffering,
  }) {
    if (onListeningSecondsElapsed == null) return;
    if (track == null ||
        track.isLive ||
        track.provider == TrackProvider.radio ||
        !isPlaying ||
        isBuffering) {
      _flushListeningStats(forcePersist: true);
      _statsTickWallClock = null;
      return;
    }

    final now = DateTime.now();
    if (_statsActiveTrack != null && _statsActiveTrack!.id != track.id) {
      _flushListeningStats(forcePersist: true);
      _statsActiveTrack = track;
      _statsTickWallClock = now;
      return;
    }

    _statsActiveTrack = track;
    final last = _statsTickWallClock;
    _statsTickWallClock = now;
    if (last == null) return;

    final elapsedMs = now.difference(last).inMilliseconds;
    // Clamp to 5s per position tick so sleep/resume or seek jumps never
    // inflate listening duration.
    if (elapsedMs <= 0 || elapsedMs > 5000) return;

    _statsAccumulatedMs += elapsedMs;
    if (_statsAccumulatedMs >= 5000) {
      final wholeSec = _statsAccumulatedMs ~/ 1000;
      _statsAccumulatedMs = _statsAccumulatedMs % 1000;
      onListeningSecondsElapsed?.call(track, wholeSec, forcePersist: false);
    }
  }

  void _flushListeningStats({bool forcePersist = true}) {
    if (onListeningSecondsElapsed == null) return;
    final active = _statsActiveTrack;
    if (active != null && _statsAccumulatedMs >= 1000) {
      final wholeSec = _statsAccumulatedMs ~/ 1000;
      _statsAccumulatedMs = 0;
      onListeningSecondsElapsed?.call(
        active,
        wholeSec,
        forcePersist: forcePersist,
      );
    }
  }

  /// High-frequency playback position stream for smooth lyrics & scrubber sync
  /// without triggering full-tree Riverpod rebuilds on every audio position tick.
  ValueListenable<Duration> get positionListenable => _positionNotifier;

  /// Match the current player source, including downloaded files and the
  /// exact quality's completed disk cache. Never resolve a new stream here.
  String? get waveformPath {
    final track = state.currentTrack;
    if (kIsWeb || track == null || track.isLive) return null;
    if (track.isLocal) return track.localFilePath;
    if (state.activeStreamSource == null) return null;
    final source = _player.audioSource;
    if (source is UriAudioSource) {
      if (source.uri.scheme == 'file') return source.uri.toFilePath();
      if (source.uri.scheme == 'content') return source.uri.toString();
    }
    final key = _activeCacheKey;
    return key == null ? null : _audioCache.getCachedEntry(key)?.filePath;
  }

  /// Current loaded audio duration in seconds (safe to read from controller
  /// callbacks without touching `ref.read(audioControllerProvider)`).
  int get currentDurationSec => state.duration.inSeconds;

  /// Active track ID (safe to read from controller callbacks).
  String? get currentTrackId => state.currentTrack?.id;

  @override
  set state(PlaybackState value) {
    final previous = state;
    if (_pendingPosition != null &&
        value.currentTrack != null &&
        value.position != _pendingPosition) {
      value = value.copyWith(position: _pendingPosition);
    }
    final prevPosition = state.position;
    final prevTrackId = state.currentTrack?.id;
    super.state = value;
    // Only propagate explicit position changes or track transitions; never
    // overwrite `_positionNotifier` with a stale `state.position` when
    // unrelated playback fields (buffering, related tracks, duration, etc.) update.
    final trackChanged = value.currentTrack?.id != prevTrackId;
    if (trackChanged) unawaited(SoundLabPresets.track(value.currentTrack?.id));
    if ((value.position != prevPosition || trackChanged) &&
        _positionNotifier.value != value.position) {
      _positionNotifier.value = value.position;
    }
    if (trackChanged ||
        !identical(previous.queue, value.queue) ||
        previous.queueIndex != value.queueIndex ||
        previous.isShuffled != value.isShuffled ||
        previous.repeatMode != value.repeatMode) {
      sessions._changed();
    } else if (previous.isPlaying && !value.isPlaying) {
      unawaited(sessions.flush());
    }
  }

  static const Duration _sourceLoadTimeout = Duration(seconds: 16);
  static const Duration _fallbackLoadTimeout = Duration(seconds: 8);
  static const Duration _loopbackFallbackTimeout = Duration(milliseconds: 1500);
  static const Duration _prefetchDelay = Duration(seconds: 4);
  static const Duration _currentTrackDiskCacheDelay = Duration(seconds: 4);

  static String _normMeta(String value) {
    return value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static bool _isSameTrack(MediaTrack a, MediaTrack b) {
    if (a.id == b.id) return true;
    final vidA = (a.videoId ?? '').trim();
    final vidB = (b.videoId ?? '').trim();
    if (vidA.isNotEmpty && vidA == vidB) return true;
    if ((a.scId ?? 0) > 0 && a.scId == b.scId) return true;
    final titleA = _normMeta(a.title);
    final artistA = _normMeta(a.artist);
    if (titleA.isNotEmpty &&
        artistA.isNotEmpty &&
        titleA == _normMeta(b.title) &&
        artistA == _normMeta(b.artist)) {
      return true;
    }
    return false;
  }

  /// Whether [trackId] was automatically appended by YouTube Music / radio
  /// autoplay rather than explicitly queued by the user or a playlist.
  bool isAutoQueuedTrack(String trackId) => _autoAddedIds.contains(trackId);

  /// Radio can already have filled the queue from an earlier seed.
  /// Prefer that committed order over the current song's recommendations.
  MediaTrack? get upcomingRecommendation {
    final current = state.currentTrack;
    if (current == null ||
        current.isLive ||
        isOfflineMode ||
        state.repeatMode != PlaybackRepeatMode.off) {
      return null;
    }
    final nextIndex = state.queueIndex + 1;
    if (nextIndex >= 0 && nextIndex < state.queue.length) {
      final next = state.queue[nextIndex];
      return _autoAddedIds.contains(next.id) ? next : null;
    }
    if (state.relatedSeedTrackId != current.id) return null;
    return state.canAutoplayRelated ? nextRelatedTrack : null;
  }

  /// Pure helper selecting the next related track to autoplay, preferring songs
  /// not played recently while never repeating [currentTrack] or live streams.
  @visibleForTesting
  static MediaTrack? pickNextRelatedTrack({
    required MediaTrack? currentTrack,
    required List<MediaTrack> relatedTracks,
    Set<String> recentTrackIds = const {},
  }) {
    if (relatedTracks.isEmpty) return null;
    MediaTrack? fallback;
    for (final candidate in relatedTracks) {
      if (candidate.isLive) continue;
      if (currentTrack != null && _isSameTrack(candidate, currentTrack)) {
        continue;
      }
      fallback ??= candidate;
      final vid = (candidate.videoId ?? '').trim();
      final isRecent = recentTrackIds.contains(candidate.id) ||
          (vid.isNotEmpty && recentTrackIds.contains(vid));
      if (!isRecent) {
        return candidate;
      }
    }
    return fallback;
  }

  /// Pure helper selecting the next queue (or related-autoplay) track that
  /// should be pre-cached in the background (respecting Repeat One, Repeat Off
  /// end-of-queue, Related Autoplay, and live streams).
  static MediaTrack? peekUpcomingTrack(
    PlaybackState playback, {
    Set<String> recentTrackIds = const {},
    bool offlineMode = false,
  }) {
    final current = playback.currentTrack;
    if (current == null) return null;
    if (playback.repeatMode == PlaybackRepeatMode.one) return null;

    if (playback.queue.isNotEmpty &&
        playback.queueIndex >= 0 &&
        playback.queueIndex < playback.queue.length) {
      final isLast = playback.queueIndex >= playback.queue.length - 1;
      if (!isLast) {
        final next = playback.queue[playback.queueIndex + 1];
        if (next.id == current.id || next.isLive) return null;
        if (offlineMode && !next.isLocal) return null;
        return next;
      }
      if (playback.repeatMode == PlaybackRepeatMode.all) {
        if (playback.queue.length <= 1) return null;
        final next = playback.queue[0];
        if (next.id == current.id || next.isLive) return null;
        if (offlineMode && !next.isLocal) return null;
        return next;
      }
    }

    if (playback.repeatMode == PlaybackRepeatMode.off &&
        !offlineMode &&
        !current.isLive &&
        playback.canAutoplayRelated &&
        playback.relatedTracks.isNotEmpty) {
      return pickNextRelatedTrack(
        currentTrack: current,
        relatedTracks: playback.relatedTracks,
        recentTrackIds: recentTrackIds,
      );
    }
    return null;
  }

  /// Returns up to [maxTracks] prioritized adjacent tracks (next auto-advance
  /// track, the following queued/related track, and previous queued track) whose
  /// cover artwork should be silently preloaded into memory before transition.
  static List<MediaTrack> peekPrewarmTracks(
    PlaybackState playback, {
    Set<String> recentTrackIds = const {},
    bool offlineMode = false,
    int maxTracks = 3,
  }) {
    final current = playback.currentTrack;
    if (current == null || maxTracks <= 0) return const [];

    final picked = <MediaTrack>[];
    final seenIds = <String>{current.id};

    void tryAdd(MediaTrack? candidate) {
      if (candidate == null || picked.length >= maxTracks) return;
      if (offlineMode && !candidate.isLocal) return;
      if (candidate.effectiveArtwork.trim().isEmpty) return;
      if (seenIds.add(candidate.id)) {
        picked.add(candidate);
      }
    }

    // 1. Primary next track (exact track that will play on auto-advance / Next)
    final primaryNext = peekUpcomingTrack(
      playback,
      recentTrackIds: recentTrackIds,
      offlineMode: offlineMode,
    );
    tryAdd(primaryNext);

    // 2. Second upcoming track in queue (covers rapid double-skips)
    final q = playback.queue;
    final idx = playback.queueIndex;
    if (q.isNotEmpty && idx >= 0 && idx < q.length) {
      if (idx + 2 < q.length) {
        tryAdd(q[idx + 2]);
      } else if (playback.repeatMode == PlaybackRepeatMode.all &&
          q.length > 2) {
        tryAdd(q[(idx + 2) % q.length]);
      }
      // 3. Previous track in queue (covers tapping Skip Previous)
      if (idx - 1 >= 0) {
        tryAdd(q[idx - 1]);
      }
    }

    // Fallback second upcoming from Related Autoplay if queue had no +2 item
    if (picked.length < 2 &&
        !offlineMode &&
        !current.isLive &&
        playback.canAutoplayRelated &&
        playback.relatedTracks.isNotEmpty) {
      for (final rel in playback.relatedTracks) {
        if (picked.length >= maxTracks) break;
        tryAdd(rel);
      }
    }

    return picked;
  }

  /// Resolves the native [LoopMode] to apply on the active `just_audio` player.
  ///
  /// Uses native gapless [LoopMode.one] for Repeat One (and for Repeat All when
  /// the queue holds only a single track) so ExoPlayer/AVPlayer loop seamlessly
  /// without entering `STATE_ENDED`, tearing down the audio sink, or dropping
  /// audio focus. Live radio streams never loop.
  @visibleForTesting
  static LoopMode resolvePlayerLoopMode({
    required PlaybackRepeatMode repeatMode,
    required MediaTrack? currentTrack,
    required int queueLength,
    bool preferLocalSwapOnRepeat = false,
  }) {
    if (currentTrack == null || currentTrack.isLive) {
      return LoopMode.off;
    }
    if (preferLocalSwapOnRepeat) {
      return LoopMode.off;
    }
    if (repeatMode == PlaybackRepeatMode.one) {
      return LoopMode.one;
    }
    if (repeatMode == PlaybackRepeatMode.all && queueLength <= 1) {
      return LoopMode.one;
    }
    return LoopMode.off;
  }

  /// Pure helper determining whether track completion should restart the
  /// current track in place rather than advancing to a different queue item.
  @visibleForTesting
  static bool shouldRepeatCurrentTrackOnComplete({
    required PlaybackRepeatMode repeatMode,
    required MediaTrack? currentTrack,
    required int queueLength,
  }) {
    if (currentTrack == null || currentTrack.isLive) return false;
    return repeatMode == PlaybackRepeatMode.one ||
        (repeatMode == PlaybackRepeatMode.all && queueLength <= 1);
  }

  /// Builds the right `just_audio` [AudioSource] for a remote stream, choosing
  /// [HlsAudioSource] or [DashAudioSource] explicitly on native platforms when
  /// the stream is known to be HLS or MPEG-DASH (even if the CDN URL path does
  /// not end with `.m3u8` / `.mpd`).
  @visibleForTesting
  static AudioSource buildRemoteAudioSource({
    required Uri uri,
    Map<String, String>? headers,
    bool isHls = false,
    bool isDash = false,
    bool forWeb = kIsWeb,
  }) {
    final effectiveHeaders =
        forWeb || headers == null || headers.isEmpty ? null : headers;
    final pathLower = uri.path.toLowerCase();
    final fragLower = uri.fragment.toLowerCase();
    final looksLikeHls =
        isHls || pathLower.endsWith('.m3u8') || fragLower.endsWith('.m3u8');
    if (!forWeb && looksLikeHls) {
      return HlsAudioSource(uri, headers: effectiveHeaders);
    }
    final looksLikeDash =
        isDash || pathLower.endsWith('.mpd') || fragLower.endsWith('.mpd');
    if (!forWeb && looksLikeDash) {
      return DashAudioSource(uri, headers: effectiveHeaders);
    }
    return AudioSource.uri(uri, headers: effectiveHeaders);
  }

  /// Builds a local file [AudioSource], wrapping `.cue`-split virtual tracks
  /// in a [ClippingAudioSource] bounded by `[cueStartMs, cueEndMs)`.
  @visibleForTesting
  static AudioSource buildLocalAudioSourceForTrack(
    MediaTrack track,
    String localPath,
  ) {
    final fileSource = localPath.startsWith('content://')
        ? AudioSource.uri(Uri.parse(localPath))
        : AudioSource.file(localPath);
    if (!track.isCueTrack || track.cueStartMs == null) {
      return fileSource;
    }
    final start = Duration(milliseconds: track.cueStartMs!.clamp(0, 86400000));
    final endMs = track.cueEndMs;
    final end = (endMs != null && endMs > track.cueStartMs!)
        ? Duration(milliseconds: endMs)
        : null;
    return ClippingAudioSource(
      child: fileSource,
      start: start,
      end: end,
    );
  }

  static bool _isHlsStream(ResolvedAudioStream stream) {
    return stream.source.endsWith(':hls') ||
        stream.mimeType.toLowerCase().contains('mpegurl') ||
        stream.url.toLowerCase().contains('.m3u8');
  }

  static bool _isDashStream(ResolvedAudioStream stream) {
    return stream.mimeType.toLowerCase().contains('dash+xml') ||
        stream.url.toLowerCase().contains('.mpd');
  }

  /// Attaches [SkiftAudioHandler] asynchronously after Frame 1 so Android's
  /// `AudioService.init()` never stalls cold start.
  void attachAudioHandler(SkiftAudioHandler handler) {
    if (!mounted || identical(_audioHandler, handler)) return;
    _audioHandler = handler;
    _attachMediaSession();
    _syncMediaSession(syncTrack: true, syncQueue: true);
  }

  void _attachMediaSession() {
    final handler = _audioHandler;
    if (handler == null) return;
    final delegate = SkiftMediaCommandDelegate(
      onPlay: play,
      onPause: pause,
      onStop: stop,
      onSeek: seek,
      onSkipToNext: skipNext,
      onSkipToPrevious: skipPrevious,
      onSkipToQueueItem: skipToQueueItem,
      onSetSpeed: (speed) => applySpeedAndPitch(
        speed: speed,
        pitch: readFx().pitch,
      ),
      onLockAction: runLockAction,
      onSetRepeatMode: setRepeatMode,
      onSetShuffleMode: setShuffleEnabled,
      readPosition: () => _positionNotifier.value,
      readDuration: () => state.duration,
      isCurrentTrackLive: () => state.currentTrack?.isLive == true,
      readSeekStep: () => Duration(seconds: seekStepSeconds),
    );
    _mediaCommandDelegate = delegate;
    handler.attachDelegate(delegate);
  }

  static AudioLoadConfiguration _buildResilientLoadConfig() {
    return const AudioLoadConfiguration(
      androidLoadControl: AndroidLoadControl(
        minBufferDuration: Duration(seconds: 30),
        maxBufferDuration: Duration(seconds: 90),
        bufferForPlaybackDuration: Duration(milliseconds: 500),
        bufferForPlaybackAfterRebufferDuration: Duration(milliseconds: 1200),
        prioritizeTimeOverSizeThresholds: true,
        backBufferDuration: Duration(seconds: 15),
      ),
    );
  }

  final Future<void> Function(MediaTrack)? onFavorite;
  Set<String> _favorites = const {};
  void updateFavorites(Set<String> ids) {
    final id = state.currentTrack?.id;
    final changed = id != null && ids.contains(id) != _favorites.contains(id);
    _favorites = ids;
    if (changed) _syncMediaSession();
  }

  Future<void> runLockAction(LockAction action) async {
    final track = state.currentTrack;
    if (track == null || track.isLive) return;
    switch (action) {
      case LockAction.favorite:
        await onFavorite?.call(track);
      case LockAction.shuffle:
        toggleShuffle();
      case LockAction.repeat:
        cycleRepeatMode();
      case LockAction.rewind:
        await seekByDelta(Duration(seconds: -seekStepSeconds));
      case LockAction.forward:
        await seekByDelta(Duration(seconds: seekStepSeconds));
      case LockAction.none:
        break;
    }
  }

  MusicStyle _musicStyle;

  void updateMusicStyle(MusicStyle next) {
    if (_musicStyle.mediaSignature == next.mediaSignature) return;
    _musicStyle = next;
    if (state.currentTrack != null || state.queue.isNotEmpty) {
      _syncMediaSession(syncTrack: true, syncQueue: true);
    }
  }

  String _lastMediaSessionSig = '';
  int _lastMediaSessionSyncMs = 0;

  void _syncMediaSession({
    bool syncTrack = false,
    bool syncQueue = false,
    Duration? positionOverride,
  }) {
    final handler = _audioHandler;
    if (handler == null || !mounted) return;
    if (syncTrack) {
      handler.publishCurrentTrack(
        state.currentTrack,
        style: _musicStyle,
        overrideDuration:
            state.duration > Duration.zero ? state.duration : null,
      );
    }
    if (syncQueue) {
      handler.publishQueue(state.queue, style: _musicStyle);
    }
    final nextSig =
        '${state.currentTrack?.id}|${_player.playing}|$_isResolvingStream|'
        '$_keepForegroundDuringTransition|${_player.processingState.index}|'
        '${_player.speed.toStringAsFixed(2)}|${state.queue.length}|'
        '${state.queueIndex}|${state.isShuffled}|${state.repeatMode.index}|'
        '${state.errorMessage ?? ''}';
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!syncTrack &&
        !syncQueue &&
        positionOverride != null &&
        nextSig == _lastMediaSessionSig &&
        (nowMs - _lastMediaSessionSyncMs) < 4000) {
      return;
    }
    _lastMediaSessionSig = nextSig;
    _lastMediaSessionSyncMs = nowMs;
    handler.publishPlaybackState(
      SkiftAudioHandler.buildPlaybackState(
        firstAction: _musicStyle.firstAction,
        secondAction: _musicStyle.secondAction,
        favorite: _favorites.contains(state.currentTrack?.id),
        hasTrack: state.currentTrack != null,
        isPlaying: _player.playing,
        isResolvingStream: _isResolvingStream,
        keepForegroundDuringTransition: _keepForegroundDuringTransition,
        playerProcessingState: _player.processingState,
        position:
            _pendingPosition ?? positionOverride ?? _positionNotifier.value,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueLength: state.queue.length,
        queueIndex: state.queueIndex,
        isLive: state.currentTrack?.isLive == true,
        isShuffled: state.isShuffled,
        repeatMode: state.repeatMode,
        hasRelatedNext: !isOfflineMode &&
            state.canAutoplayRelated &&
            state.currentTrack?.isLive != true &&
            state.relatedTracks.isNotEmpty,
        errorMessage: state.errorMessage,
      ),
    );
  }

  Future<void> _hydrateAutoplayPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_prefAutoplayRelatedKey);
      if (saved != null && mounted && saved != state.autoplayRelated) {
        state = state.copyWith(autoplayRelated: saved);
        _scheduleNextTrackPrefetch();
        _syncMediaSession();
      }
    } catch (_) {
      // Safe fallback in headless unit/widget tests without plugin storage.
    }
  }

  Future<void> _hydrateLastPlayedTrack() async {
    final restored = await loadSavedLastPlayedTrack();
    if (!mounted || restored == null) return;
    // Never overwrite a track the user already started playing after launch.
    if (state.currentTrack != null || _playRequestSeq > 0) return;
    _positionNotifier.value = Duration.zero;
    final queue = <MediaTrack>[restored];
    _originalQueue = List<MediaTrack>.unmodifiable(queue);
    state = state.copyWith(
      currentTrack: restored,
      queue: queue,
      queueIndex: 0,
      isPlaying: false,
      isBuffering: false,
      position: Duration.zero,
      duration: Duration(
        seconds: restored.durationSec > 0 ? restored.durationSec : 0,
      ),
      clearError: true,
      clearSource: true,
      clearActiveStream: true,
    );
  }

  Future<void> _persistLastPlayedTrack(MediaTrack track) async {
    if (sessions._owner != null) return; // Only legacy controllers use v1.
    if (track.isLive || track.id.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefLastPlayedTrackKey,
        jsonEncode(track.toJson()),
      );
    } catch (_) {
      // Safe fallback in headless tests without SharedPreferences backing.
    }
  }

  void _recordRecentTrack(MediaTrack track) {
    void push(String id) {
      if (id.isEmpty) return;
      _recentPlayedIds.remove(id);
      _recentPlayedIds.add(id);
    }

    push(track.id);
    final vid = (track.videoId ?? '').trim();
    if (vid.isNotEmpty) push(vid);
    while (_recentPlayedIds.length > 60) {
      _recentPlayedIds.removeAt(0);
    }
  }

  /// Exposes the next related track that will autoplay when the queue ends.
  MediaTrack? get nextRelatedTrack => isOfflineMode
      ? null
      : pickNextRelatedTrack(
          currentTrack: state.currentTrack,
          relatedTracks: state.relatedTracks,
          recentTrackIds: _recentPlayedIds.toSet(),
        );

  /// Immediately purges online related recommendations, upcoming non-local queue
  /// entries, and in-flight online prefetches when Offline Mode is enabled.
  void enforceOfflineMode() {
    if (!mounted) return;
    _activeCounterpartVideoId = null;
    _relatedRequestSeq++;
    _qualityPreloadTimer?.cancel();
    _prefetchTimer?.cancel();
    _prefetchSeq++;
    _inFlightPrefetchTrackId = null;
    _inFlightPrefetchQualityKey = null;
    _inFlightResolvedNext = null;
    _audioCache.cancelInFlight();

    if (_preparedNext != null && !_preparedNext!.isLocalFile) {
      _preparedNext = null;
    }
    _updateProtectedCacheIds();

    final current = state.currentTrack;
    final filteredQueue = <MediaTrack>[
      for (final item in state.queue)
        if (_isOfflinePlayable(item) ||
            (current != null && item.id == current.id))
          item,
    ];
    final filteredOriginal = <MediaTrack>[
      for (final item in _originalQueue)
        if (_isOfflinePlayable(item) ||
            (current != null && item.id == current.id))
          item,
    ];
    _originalQueue = List<MediaTrack>.unmodifiable(filteredOriginal);

    final nextQueueIndex = current != null && filteredQueue.isNotEmpty
        ? filteredQueue
            .indexWhere((t) => t.id == current.id)
            .clamp(0, filteredQueue.length - 1)
        : (filteredQueue.isEmpty ? -1 : 0);

    final queueChanged = filteredQueue.length != state.queue.length ||
        nextQueueIndex != state.queueIndex;
    final relatedChanged = state.relatedTracks.isNotEmpty ||
        state.isLoadingRelated ||
        state.relatedSeedTrackId != null;

    if (queueChanged || relatedChanged || state.prefetchedNextTrackId != null) {
      state = state.copyWith(
        queue: List<MediaTrack>.unmodifiable(filteredQueue),
        queueIndex: nextQueueIndex,
        relatedTracks: const [],
        isLoadingRelated: false,
        clearRelatedSeed: true,
        clearPrefetched: _preparedNext == null,
      );
      _scheduleNextTrackPrefetch();
      unawaited(_syncPlayerLoopMode());
      _syncMediaSession(syncQueue: queueChanged);
    }
  }

  List<MediaTrack> _filterAndDedupeRelated(
    MediaTrack seed,
    Iterable<MediaTrack> raw,
  ) {
    final seenIds = <String>{seed.id};
    final seenVideoIds = <String>{
      if ((seed.videoId ?? '').trim().isNotEmpty) seed.videoId!.trim(),
    };
    final seenScIds = <int>{
      if ((seed.scId ?? 0) > 0) seed.scId!,
    };
    final seenMeta = <String>{
      '${_normMeta(seed.title)}|${_normMeta(seed.artist)}',
    };
    final cleaned = <MediaTrack>[];

    for (final item in raw) {
      if (item.isLive || item.title.trim().isEmpty) continue;
      if (_isSameTrack(item, seed)) continue;
      final vid = (item.videoId ?? '').trim();
      final scId = item.scId ?? 0;
      final metaKey = '${_normMeta(item.title)}|${_normMeta(item.artist)}';
      if (seenIds.contains(item.id)) continue;
      if (vid.isNotEmpty && seenVideoIds.contains(vid)) continue;
      if (scId > 0 && seenScIds.contains(scId)) continue;
      if (metaKey != '|' && seenMeta.contains(metaKey)) continue;

      seenIds.add(item.id);
      if (vid.isNotEmpty) seenVideoIds.add(vid);
      if (scId > 0) seenScIds.add(scId);
      if (metaKey != '|') seenMeta.add(metaKey);
      cleaned.add(item);
      if (cleaned.length >= 50) break;
    }
    return cleaned;
  }

  MediaTrack _withKnownDuration(MediaTrack t) {
    if (t.isLive || t.durationSec > 0) {
      if (!t.isLive && t.durationSec > 0) {
        _knownTrackDurations[t.id] = t.durationSec;
        final vid = (t.videoId ?? '').trim();
        if (vid.isNotEmpty) {
          DirectYtMusicClient.rememberDuration(vid, t.durationSec);
        }
      }
      return t;
    }
    var known = _knownTrackDurations[t.id] ?? 0;
    final vid = (t.videoId ?? '').trim();
    if (known <= 0 && vid.isNotEmpty) {
      known = DirectYtMusicClient.cachedDurationFor(vid);
    }
    return known > 0 ? t.copyWith(durationSec: known) : t;
  }

  void _backfillQueueDurationsFromCandidates(Iterable<MediaTrack> candidates) {
    final byId = <String, int>{};
    final byVid = <String, int>{};
    for (final c in candidates) {
      if (c.isLive || c.durationSec <= 0) continue;
      byId[c.id] = c.durationSec;
      _knownTrackDurations[c.id] = c.durationSec;
      final vid = (c.videoId ?? '').trim();
      if (vid.isNotEmpty) {
        byVid[vid] = c.durationSec;
        DirectYtMusicClient.rememberDuration(vid, c.durationSec);
      }
    }
    if (byId.isEmpty && byVid.isEmpty) return;
    _applyResolvedDurationsToState(byId: byId, byVid: byVid);
  }

  void _applyResolvedDurationsToState({
    Map<String, int> byId = const {},
    Map<String, int> byVid = const {},
  }) {
    if (!mounted) return;
    int lookup(MediaTrack t) {
      if (t.isLive || t.durationSec > 0) return 0;
      final direct = byId[t.id] ?? _knownTrackDurations[t.id] ?? 0;
      if (direct > 0) return direct;
      final vid = (t.videoId ?? '').trim();
      if (vid.isNotEmpty) {
        return byVid[vid] ?? DirectYtMusicClient.cachedDurationFor(vid);
      }
      return 0;
    }

    var queueChanged = false;
    final nextQueue = List<MediaTrack>.generate(
      state.queue.length,
      (i) {
        final item = state.queue[i];
        final dur = lookup(item);
        if (dur > 0) {
          queueChanged = true;
          return item.copyWith(durationSec: dur);
        }
        return item;
      },
      growable: false,
    );

    if (_originalQueue.isNotEmpty) {
      var origChanged = false;
      final nextOrig = List<MediaTrack>.generate(
        _originalQueue.length,
        (i) {
          final item = _originalQueue[i];
          final dur = lookup(item);
          if (dur > 0) {
            origChanged = true;
            return item.copyWith(durationSec: dur);
          }
          return item;
        },
        growable: false,
      );
      if (origChanged) {
        _originalQueue = List<MediaTrack>.unmodifiable(nextOrig);
      }
    }

    MediaTrack? nextCurrent;
    final current = state.currentTrack;
    if (current != null && !current.isLive && current.durationSec <= 0) {
      final dur = lookup(current);
      if (dur > 0) {
        nextCurrent = current.copyWith(durationSec: dur);
      }
    }

    if (queueChanged || nextCurrent != null) {
      state = state.copyWith(
        queue: queueChanged ? List<MediaTrack>.unmodifiable(nextQueue) : null,
        currentTrack: nextCurrent,
      );
    }
  }

  /// Resolves missing `durationSec` values for queued tracks (e.g. YouTube
  /// Music Home Quick Picks / TwoRow cards that omit duration in the shelf
  /// payload) in a single batched network call so Up Next shows real durations
  /// instead of `--:--`.
  Future<void> resolveMissingQueueDurations() async {
    if (!mounted) return;

    // 1. Instantly fill any durations already known in memory caches.
    _applyResolvedDurationsToState();

    if (isOfflineMode || _isResolvingQueueDurations) return;

    final missingVids = <String>[];
    final seen = <String>{};
    for (final item in state.queue) {
      if (item.isLive || item.durationSec > 0) continue;
      if (item.provider != TrackProvider.ytmusic) continue;
      final vid = (item.videoId ?? '').trim();
      if (vid.isEmpty ||
          _attemptedDurationVids.contains(vid) ||
          !seen.add(vid)) {
        continue;
      }
      missingVids.add(vid);
      if (missingVids.length >= 40) break;
    }
    if (missingVids.isEmpty) return;

    _isResolvingQueueDurations = true;
    _attemptedDurationVids.addAll(missingVids);
    try {
      final fetched = await ytMusicClient.fetchMissingDurations(missingVids);
      if (!mounted || fetched.isEmpty) return;
      for (final entry in fetched.entries) {
        if (entry.value > 0) {
          _knownTrackDurations['ytm_${entry.key}'] = entry.value;
        }
      }
      _applyResolvedDurationsToState(byVid: fetched);
    } catch (_) {
      // Non-fatal: duration backfill must never interfere with playback.
    } finally {
      _isResolvingQueueDurations = false;
    }
  }

  /// Appends fresh deduplicated YouTube Music radio tracks directly into the
  /// active Up Next queue (matching YouTube Music's full ~25+ track Up Next
  /// radio and continuous infinite extension as the queue nears its tail).
  /// Never modifies queues in Offline Mode or while playing local library music.
  bool _extendYtMusicQueueFromCandidates({
    required MediaTrack seedTrack,
    required List<MediaTrack> candidates,
  }) {
    if (!mounted || isOfflineMode) return false;
    final current = state.currentTrack;
    if (current == null ||
        current.isLive ||
        current.provider != TrackProvider.ytmusic ||
        current.id != seedTrack.id) {
      return false;
    }
    if (!state.canAutoplayRelated || state.repeatMode != PlaybackRepeatMode.off) {
      return false;
    }

    final currentQueue = state.queue.isNotEmpty
        ? List<MediaTrack>.from(state.queue)
        : <MediaTrack>[current];
    var queueIndex =
        state.queueIndex >= 0 && state.queueIndex < currentQueue.length
            ? state.queueIndex
            : currentQueue
                .indexWhere((t) => t.id == current.id)
                .clamp(0, currentQueue.length - 1);

    final remainingAhead = currentQueue.length - 1 - queueIndex;
    if (remainingAhead > _ytMusicQueueRefillThreshold) {
      return false;
    }

    final existingIds = <String>{for (final t in currentQueue) t.id};
    final existingVids = <String>{
      for (final t in currentQueue)
        if ((t.videoId ?? '').trim().isNotEmpty) t.videoId!.trim(),
    };
    final existingMeta = <String>{
      for (final t in currentQueue)
        '${_normMeta(t.title)}|${_normMeta(t.artist)}',
    };
    final recentIds = _recentPlayedIds.toSet();

    final fresh = <MediaTrack>[];
    final fallback = <MediaTrack>[];
    for (final item in candidates) {
      if (item.isLive || item.provider != TrackProvider.ytmusic) continue;
      final vid = (item.videoId ?? '').trim();
      final metaKey = '${_normMeta(item.title)}|${_normMeta(item.artist)}';
      if (existingIds.contains(item.id)) continue;
      if (vid.isNotEmpty && existingVids.contains(vid)) continue;
      if (metaKey != '|' && existingMeta.contains(metaKey)) continue;

      existingIds.add(item.id);
      if (vid.isNotEmpty) existingVids.add(vid);
      if (metaKey != '|') existingMeta.add(metaKey);

      final isRecent = recentIds.contains(item.id) ||
          (vid.isNotEmpty && recentIds.contains(vid));
      if (isRecent) {
        fallback.add(item);
      } else {
        fresh.add(item);
      }
      if (fresh.length >= _ytMusicQueueBatchSize) break;
    }

    final toAppend = fresh.length >= 12
        ? fresh
        : <MediaTrack>[...fresh, ...fallback]
            .take(_ytMusicQueueBatchSize)
            .toList();

    if (toAppend.isEmpty) {
      return false;
    }

    currentQueue.addAll(toAppend);
    _autoAddedIds.addAll(toAppend.map((track) => track.id));

    // Keep rolling window bounded while preserving generous Previous history.
    if (currentQueue.length > _ytMusicMaxQueueLength &&
        queueIndex > _ytMusicHistoryKeepCount) {
      final dropCount = (queueIndex - _ytMusicHistoryKeepCount)
          .clamp(0, currentQueue.length - _ytMusicMaxQueueLength);
      if (dropCount > 0) {
        currentQueue.removeRange(0, dropCount);
        queueIndex -= dropCount;
      }
    }

    final updated = List<MediaTrack>.unmodifiable(currentQueue);
    if (!state.isShuffled) {
      _originalQueue = updated;
    } else {
      final origSeen = _originalQueue.map((t) => t.id).toSet();
      _originalQueue = List<MediaTrack>.unmodifiable([
        ..._originalQueue,
        for (final t in toAppend)
          if (origSeen.add(t.id)) t,
      ]);
    }

    state = state.copyWith(
      queue: updated,
      queueIndex: queueIndex,
    );
    _scheduleNextTrackPrefetch();
    unawaited(_syncPlayerLoopMode());
    _syncMediaSession(syncQueue: true);
    return true;
  }

  /// Continuously expands a YouTube Music radio queue whenever the user
  /// approaches the last few queued songs — following the active session's
  /// `nextRadioContinuationData` token first (exact YT Music infinite Up Next
  /// behavior with zero genre drift), falling back to a fresh `RDAMVM` seed
  /// only when the continuation stream ends.
  Future<void> _topUpYtMusicQueueFromTail(MediaTrack activeTrack) async {
    if (_isToppingUpQueue || isOfflineMode || !mounted) return;
    if (activeTrack.provider != TrackProvider.ytmusic ||
        !state.canAutoplayRelated ||
        state.repeatMode != PlaybackRepeatMode.off) {
      return;
    }
    final remaining = state.queue.length - 1 - state.queueIndex;
    if (remaining > _ytMusicQueueRefillThreshold) return;

    final tail = state.queue.isNotEmpty ? state.queue.last : activeTrack;
    final tailVid = (tail.videoId ?? '').trim();
    if (tailVid.isEmpty) return;

    _isToppingUpQueue = true;
    try {
      final fetched = <MediaTrack>[];

      // 1. Primary (1:1 YT Music): continue the active neural radio session
      //    via its `nextRadioContinuationData` token using the same visitorData.
      if (_activeRadioContinuationToken.isNotEmpty) {
        try {
          final contPage = await ytMusicClient.fetchRadioSession(
            videoId: _activeRadioSeedVideoId.isNotEmpty
                ? _activeRadioSeedVideoId
                : tailVid,
            playlistId: _activeRadioPlaylistId,
            continuationToken: _activeRadioContinuationToken,
            visitorData: _activeRadioVisitorData,
          );
          _activeRadioContinuationToken = contPage.continuationToken;
          if (contPage.visitorData.isNotEmpty) {
            _activeRadioVisitorData = contPage.visitorData;
          }
          fetched.addAll(contPage.tracks);
        } catch (_) {
          _activeRadioContinuationToken = '';
        }
      }

      // 2. Fallback: if continuation was exhausted/empty, seed a fresh RDAMVM
      //    radio session from the tail track (preserving tuner/visitor context).
      if (fetched.isEmpty) {
        try {
          fetched.addAll(
            await ytMusicClient.fetchRadioTracks(
              tailVid,
              limit: _ytMusicQueueBatchSize,
              forceRefresh: true,
            ),
          );
          final freshSession = ytMusicClient.lastRadioSessionFor(tailVid);
          if (freshSession != null) {
            _activeRadioSeedVideoId = tailVid;
            _activeRadioPlaylistId = freshSession.playlistId;
            _activeRadioContinuationToken = freshSession.continuationToken;
            if (freshSession.visitorData.isNotEmpty) {
              _activeRadioVisitorData = freshSession.visitorData;
            }
          }
        } catch (_) {}
      }

      if (!mounted ||
          isOfflineMode ||
          state.currentTrack?.id != activeTrack.id) {
        return;
      }
      final raw = _filterAndDedupeRelated(activeTrack, fetched);
      final cleaned = rankRelated?.call(raw) ?? raw;
      _extendYtMusicQueueFromCandidates(
        seedTrack: activeTrack,
        candidates: cleaned,
      );
    } finally {
      _isToppingUpQueue = false;
    }
  }

  /// Applies an official YouTube Music Up Next tuner chip (`All`, `Popular`,
  /// `Discover`, `Deep cuts`, `Workout`, genre/decade filters), replacing the
  /// upcoming auto-queued tracks with the tuned neural radio stream.
  Future<void> tuneYtMusicRadio(YtmRadioTunerChip chip) async {
    final current = state.currentTrack;
    if (current == null ||
        current.isLive ||
        current.provider != TrackProvider.ytmusic ||
        isOfflineMode ||
        !mounted) {
      return;
    }
    final vid = (current.videoId ?? '').trim();
    if (vid.isEmpty) return;

    final seq = ++_relatedRequestSeq;
    state = state.copyWith(
      isLoadingRelated: true,
      activeRadioTunerLabel: chip.label,
    );

    try {
      final isResetToAll = chip.label.toLowerCase() == 'all' && !chip.canTune;
      final page = await ytMusicClient.fetchRadioSession(
        videoId: vid,
        playlistId: isResetToAll ? null : chip.playlistId,
        params: isResetToAll ? null : chip.params,
        visitorData: _activeRadioVisitorData,
        forceRefresh: true,
      );
      if (!mounted ||
          seq != _relatedRequestSeq ||
          state.currentTrack?.id != current.id) {
        return;
      }
      _relatedSource = _filterAndDedupeRelated(current, page.tracks);
      final cleaned = rankRelated?.call(_relatedSource) ?? _relatedSource;
      _activeRadioSeedVideoId = vid;
      _activeRadioPlaylistId = page.playlistId;
      _activeRadioContinuationToken = page.continuationToken;
      if (page.visitorData.isNotEmpty) {
        _activeRadioVisitorData = page.visitorData;
      }

      final nextChips = page.tunerChips.isNotEmpty
          ? page.tunerChips
          : state.radioTunerChips
              .map(
                (c) => YtmRadioTunerChip(
                  label: c.label,
                  playlistId: c.playlistId,
                  params: c.params,
                  isSelected: c.label.toLowerCase() == chip.label.toLowerCase(),
                ),
              )
              .toList(growable: false);

      // Replace upcoming queue items after current track with tuned radio tracks
      final currentQueue = state.queue.isNotEmpty
          ? List<MediaTrack>.from(state.queue)
          : <MediaTrack>[current];
      final qIdx =
          state.queueIndex >= 0 && state.queueIndex < currentQueue.length
              ? state.queueIndex
              : currentQueue
                  .indexWhere((t) => t.id == current.id)
                  .clamp(0, currentQueue.length - 1);
      final prefix = currentQueue.sublist(0, qIdx + 1);
      final prefixIds = prefix.map((t) => t.id).toSet();
      final prefixVids = prefix
          .map((t) => (t.videoId ?? '').trim())
          .where((v) => v.isNotEmpty)
          .toSet();
      final tunedTail = <MediaTrack>[
        for (final t in cleaned)
          if (!prefixIds.contains(t.id) &&
              ((t.videoId ?? '').trim().isEmpty ||
                  !prefixVids.contains(t.videoId!.trim())))
            t,
      ].take(_ytMusicQueueBatchSize).toList(growable: false);

      final updatedQueue =
          List<MediaTrack>.unmodifiable([...prefix, ...tunedTail]);
      _autoAddedIds
        ..clear()
        ..addAll(tunedTail.map((t) => t.id));
      if (!state.isShuffled) {
        _originalQueue = updatedQueue;
      }

      state = state.copyWith(
        queue: updatedQueue,
        queueIndex: qIdx,
        relatedTracks: List<MediaTrack>.unmodifiable(cleaned),
        isLoadingRelated: false,
        relatedSeedTrackId: current.id,
        radioTunerChips: nextChips,
        activeRadioTunerLabel: chip.label,
      );
      _scheduleNextTrackPrefetch();
      _syncMediaSession(syncQueue: true);
    } catch (_) {
      if (mounted && seq == _relatedRequestSeq) {
        state = state.copyWith(isLoadingRelated: false);
      }
    }
  }

  static String _buildRelatedSearchQuery(MediaTrack track) {
    final rawArtist = track.artist.trim();
    final lowerArtist = rawArtist.toLowerCase();
    final usableArtist = rawArtist.isNotEmpty &&
            lowerArtist != 'unknown artist' &&
            lowerArtist != 'unknown' &&
            lowerArtist != 'local device' &&
            lowerArtist != 'local file'
        ? rawArtist
        : '';
    final cleanTitle = track.title
        .replaceAll(
            RegExp(r'\.(mp3|flac|wav|m4a|ogg|opus|aac)$', caseSensitive: false),
            '')
        .trim();
    return [usableArtist, cleanTitle]
        .where((part) => part.isNotEmpty)
        .join(' ')
        .trim();
  }

  /// Loads tailored related tracks for any non-live song (YouTube Music,
  /// SoundCloud, Local device music, or Server Vault) so every song always has
  /// a Related list and seamless Autoplay Next.
  Future<List<MediaTrack>> loadRelatedForTrack(
    MediaTrack track, {
    bool forceRefresh = false,
  }) async {
    if (track.isLive || isOfflineMode) {
      _relatedRequestSeq++;
      _relatedSource = const [];
      if (mounted &&
          (state.relatedTracks.isNotEmpty ||
              state.isLoadingRelated ||
              state.relatedSeedTrackId != null)) {
        state = state.copyWith(
          relatedTracks: const [],
          isLoadingRelated: false,
          clearRelatedSeed: true,
        );
        _syncMediaSession();
      }
      return const [];
    }

    if (!forceRefresh &&
        state.relatedSeedTrackId == track.id &&
        (state.relatedTracks.isNotEmpty || state.isLoadingRelated)) {
      return state.relatedTracks;
    }

    if (!forceRefresh) {
      final raw = _relatedSessionCache[track.id];
      if (raw != null && raw.isNotEmpty) {
        final cached = rankRelated?.call(raw) ?? raw;
        if (mounted && state.currentTrack?.id == track.id) {
          _relatedSource = raw;
          state = state.copyWith(
            relatedTracks: cached,
            isLoadingRelated: false,
            relatedSeedTrackId: track.id,
          );
          final extended = _extendYtMusicQueueFromCandidates(
            seedTrack: track,
            candidates: cached,
          );
          if (!extended &&
              track.provider == TrackProvider.ytmusic &&
              state.canAutoplayRelated &&
              state.repeatMode == PlaybackRepeatMode.off &&
              (state.queue.length - 1 - state.queueIndex) <=
                  _ytMusicQueueRefillThreshold) {
            unawaited(_topUpYtMusicQueueFromTail(track));
          }
          _scheduleNextTrackPrefetch();
          _syncMediaSession();
        }
        return cached;
      }
    }

    final seq = ++_relatedRequestSeq;
    if (mounted && state.currentTrack?.id == track.id) {
      _relatedSource = const [];
      state = state.copyWith(
        relatedTracks: const [],
        isLoadingRelated: true,
        relatedSeedTrackId: track.id,
      );
    }

    final collected = <MediaTrack>[];
    var discoveredTunerChips = const <YtmRadioTunerChip>[];
    try {
      if (track.provider == TrackProvider.ytmusic &&
          (track.videoId ?? '').trim().isNotEmpty) {
        final vid = track.videoId!.trim();
        try {
          collected.addAll(
            await ytMusicClient.fetchRadioTracks(
              vid,
              limit: _ytMusicQueueBatchSize,
              forceRefresh: forceRefresh,
            ),
          );
          final session = ytMusicClient.lastRadioSessionFor(vid);
          if (session != null) {
            discoveredTunerChips = session.tunerChips;
            if (_activeRadioContinuationToken.isEmpty ||
                _activeRadioSeedVideoId.isEmpty ||
                forceRefresh) {
              _activeRadioSeedVideoId = vid;
              _activeRadioPlaylistId = session.playlistId;
              _activeRadioContinuationToken = session.continuationToken;
              if (session.visitorData.isNotEmpty) {
                _activeRadioVisitorData = session.visitorData;
              }
            }
          }
        } catch (_) {}

        if (collected.isEmpty && apiClient != null) {
          try {
            collected.addAll(
              await apiClient!.fetchYtmRelated(
                vid,
                limit: _ytMusicQueueBatchSize,
              ),
            );
          } catch (_) {}
        }

        // Sparse fallback ONLY when neural radio + MPTRt_ returned < 4 tracks
        // (e.g. unindexed tracks) — never dilute real 15-50 track YTM radios.
        if (collected.length < 4) {
          final query = _buildRelatedSearchQuery(track);
          if (query.isNotEmpty) {
            try {
              collected.addAll(
                await ytMusicClient.search(query, filter: 'songs', limit: 15),
              );
            } catch (_) {}
          }
        }
      } else if (track.provider == TrackProvider.soundcloud &&
          (track.scId ?? 0) > 0) {
        final scId = track.scId!;
        try {
          collected.addAll(
            await soundCloudClient.fetchRelatedTracks(
              scId,
              limit: 20,
              forceRefresh: forceRefresh,
            ),
          );
        } catch (_) {}

        if (collected.isEmpty && apiClient != null) {
          try {
            collected.addAll(
              await apiClient!.fetchSoundCloudRelated(scId, limit: 20),
            );
          } catch (_) {}
        }

        if (collected.length < 4) {
          final query = _buildRelatedSearchQuery(track);
          if (query.isNotEmpty) {
            try {
              collected.addAll(
                await soundCloudClient.searchTracks(query, limit: 15),
              );
            } catch (_) {}
          }
        }
      } else {
        // Local files, Server Vault, or tracks without a provider ID:
        // resolve a seed match on YouTube Music and fetch neural RDAMVM radio.
        final query = _buildRelatedSearchQuery(track);
        if (query.isNotEmpty) {
          var searchHits = const <MediaTrack>[];
          try {
            searchHits = await ytMusicClient.search(
              query,
              filter: 'songs',
              limit: 12,
            );
          } catch (_) {}

          final seedVid = searchHits
              .map((t) => (t.videoId ?? '').trim())
              .firstWhere((v) => v.isNotEmpty, orElse: () => '');
          if (seedVid.isNotEmpty) {
            try {
              collected.addAll(
                await ytMusicClient.fetchRadioTracks(
                  seedVid,
                  limit: 20,
                  forceRefresh: forceRefresh,
                ),
              );
            } catch (_) {}
          }
          if (collected.length < 6 && searchHits.isNotEmpty) {
            collected.addAll(searchHits);
          }
        }
      }
    } catch (_) {
      // Non-fatal: related lookup failures must never interrupt playback.
    }

    final raw = _filterAndDedupeRelated(track, collected);
    final cleaned = rankRelated?.call(raw) ?? raw;
    _backfillQueueDurationsFromCandidates(collected);
    if (raw.isNotEmpty) {
      _relatedSessionCache[track.id] = List<MediaTrack>.unmodifiable(raw);
      if (_relatedSessionCache.length > 24) {
        _relatedSessionCache.remove(_relatedSessionCache.keys.first);
      }
    }

    if (seq != _relatedRequestSeq ||
        !mounted ||
        state.currentTrack?.id != track.id) {
      return cleaned;
    }

    _relatedSource = raw;
    state = state.copyWith(
      relatedTracks: List<MediaTrack>.unmodifiable(cleaned),
      isLoadingRelated: false,
      relatedSeedTrackId: track.id,
      radioTunerChips: discoveredTunerChips.isNotEmpty
          ? List<YtmRadioTunerChip>.unmodifiable(discoveredTunerChips)
          : state.radioTunerChips,
    );
    final extended = _extendYtMusicQueueFromCandidates(
      seedTrack: track,
      candidates: cleaned,
    );
    if (!extended &&
        track.provider == TrackProvider.ytmusic &&
        state.canAutoplayRelated &&
        state.repeatMode == PlaybackRepeatMode.off &&
        (state.queue.length - 1 - state.queueIndex) <=
            _ytMusicQueueRefillThreshold) {
      unawaited(_topUpYtMusicQueueFromTail(track));
    }
    _scheduleNextTrackPrefetch();
    _syncMediaSession();
    return cleaned;
  }

  Future<void> refreshRelatedTracks() async {
    final current = state.currentTrack;
    if (current == null || current.isLive) return;
    await loadRelatedForTrack(current, forceRefresh: true);
  }

  void setAutoplayRelated(bool enabled) {
    if (state.autoplayRelated == enabled) return;
    state = state.copyWith(autoplayRelated: enabled);
    if (enabled && !isOfflineMode) {
      final current = state.currentTrack;
      if (current != null && current.provider == TrackProvider.ytmusic) {
        final extended = _extendYtMusicQueueFromCandidates(
          seedTrack: current,
          candidates: state.relatedTracks,
        );
        if (!extended && state.relatedTracks.isEmpty) {
          unawaited(loadRelatedForTrack(current));
        }
      }
    }
    _scheduleNextTrackPrefetch();
    _syncMediaSession();
    unawaited(_persistAutoplayPreference(enabled));
  }

  void toggleAutoplayRelated() {
    setAutoplayRelated(!state.autoplayRelated);
  }

  Future<void> _persistAutoplayPreference(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefAutoplayRelatedKey, enabled);
    } catch (_) {}
  }

  /// Appends [track] to the user's queue (ahead of any auto-added radio tail)
  /// without interrupting playback.
  void addToQueue(MediaTrack track) {
    if (isOfflineMode && !track.isLocal) {
      return;
    }
    final wasAutoQueued = _autoAddedIds.remove(track.id);
    if (state.queue.isEmpty) {
      state = state.copyWith(
        queue: [track],
        queueIndex: 0,
      );
      _originalQueue = List<MediaTrack>.unmodifiable(state.queue);
      _syncMediaSession(syncQueue: true);
      return;
    }

    final current = state.currentTrack;
    if (current != null && track.id == current.id) return;

    final updated = List<MediaTrack>.from(state.queue);
    var nextIndex = state.queueIndex.clamp(0, updated.length - 1);
    final existingIdx = updated.indexWhere((t) => t.id == track.id);
    if (existingIdx >= 0) {
      if (existingIdx > nextIndex && !wasAutoQueued) {
        // Already queued upcoming in the user's manual queue.
        return;
      }
      updated.removeAt(existingIdx);
      if (existingIdx < nextIndex) {
        nextIndex = (nextIndex - 1).clamp(0, updated.length - 1);
      }
    }
    var insertAt = updated.length;
    for (var i = nextIndex + 1; i < updated.length; i++) {
      if (_autoAddedIds.contains(updated[i].id)) {
        insertAt = i;
        break;
      }
    }
    updated.insert(insertAt, track);
    if (!state.isShuffled) {
      _originalQueue = List<MediaTrack>.unmodifiable(updated);
    }
    state = state.copyWith(
      queue: List<MediaTrack>.unmodifiable(updated),
      queueIndex: nextIndex,
    );
    _scheduleNextTrackPrefetch();
    unawaited(_syncPlayerLoopMode());
    _syncMediaSession(syncQueue: true);
  }

  /// Inserts [track] immediately after the currently playing track in Up Next.
  void playNext(MediaTrack track) {
    if (isOfflineMode && !track.isLocal) {
      return;
    }
    _autoAddedIds.remove(track.id);
    if (state.queue.isEmpty) {
      state = state.copyWith(
        queue: [track],
        queueIndex: 0,
      );
      _originalQueue = List<MediaTrack>.unmodifiable(state.queue);
      _syncMediaSession(syncQueue: true);
      return;
    }

    final current = state.currentTrack;
    if (current != null && track.id == current.id) return;

    final updated = List<MediaTrack>.from(state.queue);
    var nextIndex = state.queueIndex.clamp(0, updated.length - 1);
    final existingIdx = updated.indexWhere((t) => t.id == track.id);
    if (existingIdx >= 0) {
      updated.removeAt(existingIdx);
      if (existingIdx < nextIndex) {
        nextIndex = (nextIndex - 1).clamp(0, updated.length - 1);
      }
    }
    final insertAt = (nextIndex + 1).clamp(0, updated.length);
    updated.insert(insertAt, track);
    if (!state.isShuffled) {
      _originalQueue = List<MediaTrack>.unmodifiable(updated);
    }
    state = state.copyWith(
      queue: List<MediaTrack>.unmodifiable(updated),
      queueIndex: nextIndex,
    );
    _scheduleNextTrackPrefetch();
    unawaited(_syncPlayerLoopMode());
    _syncMediaSession(syncQueue: true);
  }

  /// Appends multiple [tracks] to the Up Next queue in order, skipping tracks
  /// that are already playing or already queued upcoming. Returns how many
  /// tracks were added.
  int addAllToQueue(List<MediaTrack> tracks) {
    if (tracks.isEmpty) return 0;
    final allowed = isOfflineMode
        ? tracks.where((t) => t.isLocal).toList(growable: false)
        : tracks;
    if (allowed.isEmpty) return 0;

    final updated = List<MediaTrack>.from(state.queue);
    var nextIndex =
        updated.isEmpty ? 0 : state.queueIndex.clamp(0, updated.length - 1);
    final currentId = state.currentTrack?.id;
    var added = 0;

    for (final track in allowed) {
      if (currentId != null && track.id == currentId) continue;
      final wasAutoQueued = _autoAddedIds.remove(track.id);
      final existingIdx = updated.indexWhere((t) => t.id == track.id);
      if (existingIdx >= 0) {
        if (updated.isNotEmpty && existingIdx > nextIndex && !wasAutoQueued) {
          continue;
        }
        updated.removeAt(existingIdx);
        if (existingIdx < nextIndex) {
          nextIndex = (nextIndex - 1).clamp(0, updated.length - 1);
        }
      }
      var insertAt = updated.length;
      for (var i = nextIndex + 1; i < updated.length; i++) {
        if (_autoAddedIds.contains(updated[i].id)) {
          insertAt = i;
          break;
        }
      }
      updated.insert(insertAt, track);
      added++;
    }

    if (added == 0) return 0;
    if (!state.isShuffled) {
      _originalQueue = List<MediaTrack>.unmodifiable(updated);
    }
    state = state.copyWith(
      queue: List<MediaTrack>.unmodifiable(updated),
      queueIndex: nextIndex,
    );
    _scheduleNextTrackPrefetch();
    unawaited(_syncPlayerLoopMode());
    _syncMediaSession(syncQueue: true);
    return added;
  }

  /// Reorders the Up Next queue by moving the track at [oldIndex] to
  /// [newIndex] (both inclusive 0-based queue indices) without interrupting
  /// active playback. Keeps [PlaybackState.queueIndex] aligned with the
  /// currently playing track and refreshes gapless next-track prefetching.
  void reorderQueue(int oldIndex, int newIndex) {
    final len = state.queue.length;
    if (len < 2) return;
    if (oldIndex < 0 || oldIndex >= len) return;
    final targetIndex = newIndex.clamp(0, len - 1);
    if (oldIndex == targetIndex) return;

    final updated = List<MediaTrack>.from(state.queue);
    final moved = updated.removeAt(oldIndex);
    _autoAddedIds.remove(moved.id);
    updated.insert(targetIndex, moved);

    var currentIndex = state.queueIndex;
    if (currentIndex < 0 || currentIndex >= len) {
      final currentId = state.currentTrack?.id;
      currentIndex =
          currentId != null ? updated.indexWhere((t) => t.id == currentId) : 0;
      if (currentIndex < 0) currentIndex = 0;
    } else if (currentIndex == oldIndex) {
      currentIndex = targetIndex;
    } else if (oldIndex < currentIndex && targetIndex >= currentIndex) {
      currentIndex -= 1;
    } else if (oldIndex > currentIndex && targetIndex <= currentIndex) {
      currentIndex += 1;
    }
    currentIndex = currentIndex.clamp(0, updated.length - 1);

    if (!state.isShuffled) {
      _originalQueue = List<MediaTrack>.unmodifiable(updated);
    }
    state = state.copyWith(
      queue: List<MediaTrack>.unmodifiable(updated),
      queueIndex: currentIndex,
    );
    _scheduleNextTrackPrefetch();
    unawaited(_syncPlayerLoopMode());
    _syncMediaSession(syncQueue: true);
  }

  /// Plays a track chosen from the Related list while keeping history for
  /// Previous and positioning the chosen track at the queue tail so its own
  /// related tracks continue autoplaying seamlessly.
  Future<void> playRelatedTrack(MediaTrack track) async {
    if (isOfflineMode && !track.isLocal) return;
    final historyPrefix = state.queue.isNotEmpty &&
            state.queueIndex >= 0 &&
            state.queueIndex < state.queue.length
        ? state.queue.sublist(0, state.queueIndex + 1)
        : (state.currentTrack != null
            ? <MediaTrack>[state.currentTrack!]
            : const <MediaTrack>[]);
    final trimmed = <MediaTrack>[
      for (final item in historyPrefix)
        if (item.id != track.id) item,
    ];
    if (trimmed.length > 48) {
      trimmed.removeRange(0, trimmed.length - 48);
    }
    trimmed.add(track);
    await playTrack(track, queue: trimmed, isManualPlay: false);
  }

  /// Advances playback to the next recommended Related track (used by both
  /// end-of-track Autoplay and manual Next at the end of a queue).
  Future<bool> playNextRelated() async {
    if (_isAdvancingRelated || isOfflineMode) return false;
    final current = state.currentTrack;
    if (current == null || current.isLive) return false;

    _isAdvancingRelated = true;
    try {
      var candidates = state.relatedTracks;
      if (candidates.isEmpty || state.relatedSeedTrackId != current.id) {
        candidates = await loadRelatedForTrack(current);
        if (!mounted || state.currentTrack?.id != current.id) return false;
      }

      final next = pickNextRelatedTrack(
        currentTrack: current,
        relatedTracks: candidates,
        recentTrackIds: _recentPlayedIds.toSet(),
      );
      if (next == null) return false;

      await playRelatedTrack(next);
      return true;
    } finally {
      _isAdvancingRelated = false;
    }
  }

  Future<void> _initAudioSession() async {
    if (kIsWeb) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _subs.add(
        session.becomingNoisyEventStream.listen((_) {
          if (!mounted) return;
          // Direct USB detaches Android's snd-usb-audio kernel driver when
          // claiming the DAC via libusb, which triggers a spurious
          // ACTION_AUDIO_BECOMING_NOISY broadcast; do not pause playback.
          if (readIsDirectUsbActive?.call() == true) return;
          final shouldPause = readPauseOnHeadsetDisconnect?.call() ?? true;
          if (shouldPause && state.isPlaying) {
            unawaited(pause());
          }
        }),
      );
    } catch (_) {
      // Non-fatal on platforms without native audio session plugin support.
    }
  }

  Future<void> _ensureAudioSessionActive() async {
    if (kIsWeb) return;
    try {
      final session = await AudioSession.instance;
      await session.setActive(true);
    } catch (_) {
      // Non-fatal on platforms/tests without native audio session plugin support.
    }
  }

  void _updateProtectedCacheIds() {
    final ids = <String>[
      if (_activeCacheKey != null && _activeCacheKey!.isNotEmpty)
        _activeCacheKey!,
      if (_preparedNext != null && _preparedNext!.qualityKey.isNotEmpty)
        _preparedNext!.qualityKey,
    ];
    _audioCache.setProtectedTrackIds(ids);
  }

  Future<void> _syncPlayerLoopMode() async {
    final target = resolvePlayerLoopMode(
      repeatMode: state.repeatMode,
      currentTrack: state.currentTrack,
      queueLength: state.queue.length,
      preferLocalSwapOnRepeat:
          !_isPlayingCurrentFromLocalFile && _isCurrentTrackCacheable,
    );
    try {
      if (_player.loopMode != target) {
        await _player.setLoopMode(target);
      }
    } catch (_) {}
    try {
      final standby = _standbyPlayer;
      if (standby != null && standby.loopMode != LoopMode.off) {
        await standby.setLoopMode(LoopMode.off);
      }
    } catch (_) {}
  }

  ({double dacVolume, double dspBoost}) _computeEffectiveVolumes({
    ReplayGainInfo? replayGainOverride,
  }) {
    if (_bitPerfectEnabled) {
      return (dacVolume: 1.0, dspBoost: 1.0);
    }
    final rgInfo = replayGainOverride ?? _activeReplayGain;
    final rgLinear = ReplayGainMath.computeLinearMultiplier(
      rgInfo,
      replayGainMode,
      preampDb: replayGainPreampDb,
      preventClipping: replayGainPreventClipping,
    );
    final maxCap = maxVolumePercent / 100.0;
    final combined = (state.playerVolume * rgLinear * _sleepFadeMultiplier)
        .clamp(0.0, maxCap);
    return (
      dacVolume: combined.clamp(0.0, 1.0),
      dspBoost: 1.0,
    );
  }

  double _currentMasterVolumeDb() {
    final v = state.playerVolume;
    if (v <= 0.0001) return -200.0;
    return (20.0 * (math.log(v) / math.ln10)).clamp(-200.0, 10.0);
  }

  Future<void> _applyEffectivePlayerVolume() async {
    if (_isCrossfading) return;
    _syncHardwareReplayGainOffset();
    final vols = _computeEffectiveVolumes();
    try {
      await _player.setVolume(vols.dacVolume);
    } catch (_) {}
    unawaited(_soundLabDsp.setVolumeBoost(vols.dspBoost));
    if (!_bitPerfectEnabled) {
      unawaited(
        _soundLabDsp.updateParams(
          readFx(),
          isLiveTrack: state.currentTrack?.isLive == true,
          volumeBoost: vols.dspBoost,
          masterVolumeDb: _currentMasterVolumeDb(),
          softwareMasterVolume: false,
        ),
      );
    }
  }

  void _syncHardwareReplayGainOffset([ReplayGainInfo? override]) {
    final cb = onReplayGainOffsetDbChanged;
    if (cb == null) return;
    final info = override ?? _activeReplayGain;
    final linear = ReplayGainMath.computeLinearMultiplier(
      info,
      replayGainMode,
      preampDb: replayGainPreampDb,
      preventClipping: replayGainPreventClipping,
    );
    if (replayGainMode == ReplayGainMode.off || !info.hasAnyData) {
      cb(0.0);
      return;
    }
    final safeDb = linear > 0.0
        ? (20.0 * (math.log(linear) / math.ln10)).clamp(-18.0, 12.0)
        : -18.0;
    cb(safeDb);
  }

  Future<ReplayGainInfo> _refreshActiveReplayGain(
    MediaTrack track, {
    ResolvedAudioStream? stream,
  }) async {
    if (track.isLive) {
      _activeReplayGain = ReplayGainInfo.empty;
      return _activeReplayGain;
    }

    ReplayGainInfo resolved =
        _replayGainCache[track.id] ?? ReplayGainInfo.empty;
    if (!resolved.hasAnyData) {
      final localPath = track.isLocal
          ? track.localFilePath
          : (lookupDownloadedFilePath?.call(track) ?? '');
      if (localPath.isNotEmpty) {
        resolved = await ReplayGainTagReader.readFromFile(localPath);
      }
    }
    if (stream?.loudnessDb != null && stream!.loudnessDb!.isFinite) {
      resolved = resolved.copyWith(loudnessDb: stream.loudnessDb);
    }
    if (resolved.hasAnyData) {
      if (_replayGainCache.length >= 64) {
        _replayGainCache.remove(_replayGainCache.keys.first);
      }
      _replayGainCache[track.id] = resolved;
    }
    if (mounted && state.currentTrack?.id == track.id) {
      _activeReplayGain = resolved;
      _syncHardwareReplayGainOffset(resolved);
    }
    return resolved;
  }

  void _cancelInFlightQualitySwitchPlayer() {
    final pending = _inFlightQualitySwitchPlayer;
    _inFlightQualitySwitchPlayer = null;
    if (pending != null &&
        !identical(pending, _player) &&
        !identical(pending, _fadingOutPlayer)) {
      unawaited(
        pending.stop().catchError((_) {}).whenComplete(() {
          if (!mounted) {
            pending.dispose();
          } else if (_standbyPlayer == null) {
            _standbyPlayer = pending;
          } else if (!identical(_standbyPlayer, pending)) {
            pending.dispose();
          }
        }),
      );
    }
  }

  Future<void> _fadePlayerVolume(
    AudioPlayer target, {
    required double from,
    required double to,
    required Duration duration,
    required int requestId,
  }) async {
    final totalMs = duration.inMilliseconds;
    if (totalMs <= 0) {
      try {
        await target.setVolume(to.clamp(0.0, 1.0));
      } catch (_) {}
      return;
    }
    const stepMs = 16;
    final steps = (totalMs / stepMs).ceil().clamp(1, 30);
    for (var i = 1; i <= steps; i++) {
      if (!mounted || requestId != _playRequestSeq) return;
      final t = i / steps;
      final smooth = 0.5 * (1.0 - math.cos(math.pi * t));
      final vol = (from + (to - from) * smooth).clamp(0.0, 1.0);
      try {
        await target.setVolume(vol);
      } catch (_) {}
      if (i < steps) {
        await Future<void>.delayed(const Duration(milliseconds: stepMs));
      }
    }
  }

  void _cancelActiveCrossfade({bool keepCurrentTrack = false}) {
    _mixCue?.cancel();
    _mixAnalysis.reset();
    _mixControls?.restore();
    _mixControls = null;
    final restoreIncoming = keepCurrentTrack && _trackCrossfade != null;
    _trackCrossfade = null;
    _cancelInFlightQualitySwitchPlayer();
    _crossfadeTimer?.cancel();
    _crossfadeTimer = null;
    _isCrossfading = false;
    final fading = _fadingOutPlayer;
    _fadingOutPlayer = null;
    // Seeking, pausing or disabling the blend keeps the incoming track.
    // Don't strand it at a partial gain or skip preparing its successor.
    if (restoreIncoming) {
      unawaited(_applyEffectivePlayerVolume());
      _scheduleNextTrackPrefetch();
    }
    if (fading != null) {
      unawaited(
        fading.stop().catchError((_) {}).whenComplete(() {
          if (!mounted) {
            fading.dispose();
          } else if (_standbyPlayer == null) {
            _standbyPlayer = fading;
          } else if (!identical(_standbyPlayer, fading)) {
            fading.dispose();
          }
        }),
      );
    }
  }

  void _maybeTriggerCrossfade(Duration pos) {
    if (_isCrossfading || _bitPerfectEnabled || _isResolvingStream) return;
    if (!isCrossfadeOrAutomixActive || !state.isPlaying) return;
    final current = state.currentTrack;
    if (current == null || current.isLive) return;
    if (state.repeatMode == PlaybackRepeatMode.one) return;
    final dur = state.duration;
    final fadeDuration = CrossfadeMath.effectiveFadeDuration(
      crossfadeSeconds: crossfadeSeconds,
      automixEnabled: isAutomixEnabled,
      trackDuration: dur,
    );
    if (fadeDuration <= Duration.zero) return;

    final remaining = dur - pos;
    if (remaining <= const Duration(milliseconds: 250)) return;
    final prepared = _preparedNext;
    final standby = _standbyPlayer;
    final plan = isAutomixEnabled && prepared != null && standby != null
        ? _mixAnalysis.plan(this, prepared, remaining.inMilliseconds)
        : null;
    final trigger = plan?.startBeforeEnd ?? fadeDuration;
    if (remaining > trigger + const Duration(seconds: 8)) return;

    final upcoming = peekUpcomingTrack(
      state,
      recentTrackIds: _recentPlayedIds.toSet(),
      offlineMode: isOfflineMode,
    );
    if (upcoming == null) return;

    // Slow-internet safety net: if the next track's disk download is still
    // running and we are within `fadeDuration + 8s` of the track end, attach
    // the already-resolved remote stream onto the standby player immediately
    // so Crossfade / Automix DJ still fires smoothly on cue without stalling.
    if ((prepared == null || prepared.trackId != upcoming.id) &&
        !_isEmergencyBufferingStandby) {
      final resolved = _inFlightResolvedNext;
      if (resolved != null && resolved.trackId == upcoming.id) {
        unawaited(_prepareEmergencyStandbyFromResolved(upcoming, resolved));
      }
      return;
    }

    if (prepared == null || standby == null ||
        upcoming.id != prepared.trackId || upcoming.isLive) {
      return;
    }
    final untilCue = remaining - trigger;
    if (untilCue > Duration.zero) {
      // Position updates can be 160 ms apart. Wake on the calculated cue,
      // then validate the actual position, queue and settings again.
      if (plan != null && untilCue.inMilliseconds < 1000 &&
          (_mixCue?.isActive != true) && _player.playing &&
          _player.processingState == ProcessingState.ready) {
        final bound = _player;
        _mixCue = Timer(untilCue, () {
          if (mounted && identical(bound, _player) && bound.playing &&
              _pendingPosition == null) {
            _maybeTriggerCrossfade(bound.position);
          }
        });
      }
      return;
    }
    _mixCue?.cancel();
    final timely = plan != null && untilCue.inMilliseconds >= -90;

    unawaited(
      _beginCrossfadeToPrepared(
        upcoming,
        prepared,
        standby,
        timely ? plan.fade : (plan == null ? fadeDuration :
            Duration(milliseconds: math.min(remaining.inMilliseconds, plan.fade.inMilliseconds))),
        timely ? plan : null,
      ),
    );
  }

  Future<void> _prepareEmergencyStandbyFromResolved(
    MediaTrack track,
    _ResolvedPrefetchTarget target,
  ) async {
    if (_isEmergencyBufferingStandby || _isCrossfading || !mounted) return;
    _isEmergencyBufferingStandby = true;
    final seq = _prefetchSeq;
    try {
      final existingDisk = _audioCache.getCachedEntry(target.qualityKey);
      final standby = _ensureStandbyPlayer();
      final AudioSource source;
      final String label;
      final bool isLocal;
      if (existingDisk != null) {
        source = AudioSource.file(existingDisk.filePath);
        label = '${target.sourceLabel} · CACHED';
        isLocal = true;
      } else {
        source = buildRemoteAudioSource(
          uri: Uri.parse(target.url),
          headers: target.headers,
          isHls: target.isHls,
          isDash: target.isDash,
        );
        label = '${target.sourceLabel} · PREBUFFERED';
        isLocal = false;
      }
      final loadedDuration = await standby
          .setAudioSource(source, presetTrackId: track.id)
          .timeout(_sourceLoadTimeout);
      if (seq != _prefetchSeq || !mounted || _isCrossfading) return;
      if (_preparedNext?.trackId == track.id && _preparedNext!.isLocalFile) {
        return;
      }
      _preparedNext = _PreparedStandbyTrack(
        trackId: track.id,
        qualityKey: target.qualityKey,
        sourceLabel: label,
        stream: target.stream,
        duration: (loadedDuration != null && loadedDuration > Duration.zero)
            ? loadedDuration
            : (target.durationSec > 0
                ? Duration(seconds: target.durationSec)
                : null),
        isLocalFile: isLocal,
      );
      _updateProtectedCacheIds();
      state = state.copyWith(prefetchedNextTrackId: track.id);
    } catch (_) {
    } finally {
      _isEmergencyBufferingStandby = false;
    }
  }

  Future<void> _beginCrossfadeToPrepared(
    MediaTrack nextTrack,
    _PreparedStandbyTrack prepared,
    AudioPlayer incomingPlayer,
    Duration fadeDuration,
    MixPlan? plan,
  ) async {
    if (_boomBoxPowerOff || _isCrossfading || !mounted) return;
    _isCrossfading = true;
    _mixAnalysis.reset();
    final requestId = ++_playRequestSeq;
    _completedHandledForSeq = -1;
    _keepForegroundDuringTransition = true;
    _preparedNext = null;
    _prefetchTimer?.cancel();
    _prefetchSeq++;
    _inFlightPrefetchTrackId = null;
    _inFlightPrefetchQualityKey = null;
    _inFlightResolvedNext = null;
    _isEmergencyBufferingStandby = false;
    _audioCache.cancelInFlight(slot: 'next');
    _activeCacheKey = prepared.qualityKey;
    _isPlayingCurrentFromLocalFile = prepared.isLocalFile;
    _isCurrentTrackCacheable = !nextTrack.isLive &&
        _audioCache.isSupported &&
        prepared.qualityKey != 'local';
    _updateProtectedCacheIds();

    final outBaseVol = _computeEffectiveVolumes().dacVolume;
    final oldPlayer = _player;
    _fadingOutPlayer = oldPlayer;
    _player = incomingPlayer;
    _standbyPlayer = null;
    _bindPlayerStreams();

    if (oldPlayer.loopMode != LoopMode.off) {
      unawaited(oldPlayer.setLoopMode(LoopMode.off).catchError((_) {}));
    }

    final existingIdx = state.queue.indexWhere((t) => t.id == nextTrack.id);
    final List<MediaTrack> resolvedQueue;
    final int resolvedIndex;
    if (existingIdx >= 0) {
      resolvedQueue = state.queue;
      resolvedIndex = existingIdx;
    } else {
      resolvedQueue = [...state.queue, nextTrack];
      resolvedIndex = resolvedQueue.length - 1;
    }

    _recordRecentTrack(nextTrack);
    if (!nextTrack.isLive) {
      unawaited(_persistLastPlayedTrack(nextTrack));
    }

    final nextDuration = prepared.duration ??
        (nextTrack.durationSec > 0
            ? Duration(seconds: nextTrack.durationSec)
            : Duration.zero);

    final incomingRg = await (prepared.replayGain ??
        _refreshActiveReplayGain(nextTrack, stream: prepared.stream));
    if (requestId != _playRequestSeq || !mounted || !_isCrossfading) return;
    final inVols = _computeEffectiveVolumes(replayGainOverride: incomingRg);
    final inBaseVol = inVols.dacVolume;
    _activeReplayGain = incomingRg;

    // Publish the timing before the incoming track. Hold at zero until
    // both players are ready and the gain ramp actually starts.
    final sw = Stopwatch();
    _trackCrossfade = (
      trackId: nextTrack.id,
      duration: fadeDuration,
      elapsed: () => _isCrossfading && requestId == _playRequestSeq
          ? sw.elapsed
          : fadeDuration,
    );
    state = state.copyWith(
      currentTrack: nextTrack,
      queue: resolvedQueue,
      queueIndex: resolvedIndex,
      isBuffering: false,
      isPlaying: true,
      position: Duration.zero,
      duration: nextDuration,
      activeStreamSource: prepared.sourceLabel,
      activeStream: prepared.stream,
      clearActiveStream: prepared.stream == null,
      clearQualityFallback: true,
      clearError: true,
      clearPrefetched: true,
    );

    final fx = readFx();
    await applySoundLabFx(fx);
    if (_trackCrossfade == null) return;
    if (requestId != _playRequestSeq || !mounted) {
      _cancelActiveCrossfade();
      return;
    }

    try {
      await incomingPlayer.setVolume(0.0);
    } catch (_) {}
    await _syncPlayerLoopMode();
    if (_trackCrossfade == null) return;
    if (requestId != _playRequestSeq || !mounted) {
      _cancelActiveCrossfade();
      return;
    }
    if (plan != null && isAutomixEnabled && !_bitPerfectEnabled &&
        incomingPlayer.speed == 1 && incomingPlayer.pitch == 1 &&
        oldPlayer.speed == 1 && !readFx().masterBypass) {
      _mixControls = _MixControls(oldPlayer, incomingPlayer, plan)..start();
    }
    unawaited(incomingPlayer.play().catchError((_) {}));

    final upcomingAfter = peekUpcomingTrack(
      state,
      recentTrackIds: _recentPlayedIds.toSet(),
      offlineMode: isOfflineMode,
    );
    onTrackStarted?.call(nextTrack, upcomingAfter);
    unawaited(loadRelatedForTrack(nextTrack));
    _scheduleQualityStreamsPreload(nextTrack);
    // Start downloading the NEXT upcoming track to disk immediately while
    // the previous song fades out (without touching _standbyPlayer yet!).
    _scheduleNextTrackPrefetch(diskCacheOnly: true);
    _syncMediaSession(
      syncTrack: true,
      syncQueue: true,
      positionOverride: Duration.zero,
    );

    final totalMs = fadeDuration.inMilliseconds;
    sw.start();
    _crossfadeTimer?.cancel();
    _crossfadeTimer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (!mounted || requestId != _playRequestSeq || !_isCrossfading) {
        t.cancel();
        return;
      }
      final progress = plan?.progress(sw.elapsedMilliseconds) ??
          (sw.elapsedMilliseconds / totalMs).clamp(0.0, 1.0);
      _mixControls?.update(progress);
      final gains = CrossfadeMath.equalPowerGains(progress);
      unawaited(
        oldPlayer
            .setVolume((outBaseVol * gains.outgoing).clamp(0.0, 1.0))
            .catchError((_) {}),
      );
      unawaited(
        incomingPlayer
            .setVolume((inBaseVol * gains.incoming).clamp(0.0, 1.0))
            .catchError((_) {}),
      );
      if (progress >= 1.0) {
        t.cancel();
        _crossfadeTimer = null;
        _mixControls?.restore();
        _mixControls = null;
        _trackCrossfade = null;
        _isCrossfading = false;
        _fadingOutPlayer = null;
        unawaited(
          oldPlayer.stop().catchError((_) {}).whenComplete(() {
            if (!mounted) {
              oldPlayer.dispose();
            } else if (_standbyPlayer == null) {
              _standbyPlayer = oldPlayer;
              _scheduleNextTrackPrefetch();
            } else if (!identical(_standbyPlayer, oldPlayer)) {
              oldPlayer.dispose();
            }
          }),
        );
        unawaited(_applyEffectivePlayerVolume());
      }
    });
  }

  /// Sets fine-grain in-app playback gain in `[0.0, 2.0]` (0%..200%, 1% steps):
  /// Sets fine-grain app player volume (`0.0..1.0`, 0%..100%) independently of
  /// OS device volume.
  Future<void> setPlayerVolume(double volume) async {
    if (_bitPerfectEnabled) {
      // Bit-Perfect mode bypasses software volume scaling.
      try {
        await _player.setVolume(1.0);
      } catch (_) {}
      unawaited(_soundLabDsp.setVolumeBoost(1.0));
      return;
    }
    final clamped = (volume.clamp(0.0, 1.0) * 100.0).round() / 100.0;
    if (clamped > 0.0) {
      _lastNonZeroVolume = clamped;
    }
    if ((state.playerVolume - clamped).abs() >= 0.001) {
      state = state.copyWith(playerVolume: clamped);
    }
    await _applyEffectivePlayerVolume();
    if (clamped <= 0.0 &&
        (readPauseOnMute?.call() ?? false) &&
        state.isPlaying) {
      unawaited(pause());
    }
  }

  /// Synchronizes ExoPlayer software volume, speed/pitch, and Sound Lab DSP
  /// immediately whenever Bit-Perfect mode is toggled on or off.
  Future<void> onBitPerfectModeChanged(bool enabled) async {
    _bitPerfectEnabled = enabled;
    final isLive = state.currentTrack?.isLive == true;
    if (enabled) {
      _cancelActiveCrossfade();
      unawaited(_soundLabDsp.cancelPauseTail(clearBuffers: true));
      // Stop any pre-buffered standby ExoPlayer so it can never compete with
      // the active player for the single exclusive USB / AAudio DAC handle.
      _preparedNext = null;
      try {
        await _standbyPlayer?.stop();
      } catch (_) {}
      try {
        await _player.setVolume(1.0);
      } catch (_) {}
      unawaited(
        _soundLabDsp.updateParams(
          readFx().copyWith(masterBypass: true),
          isLiveTrack: isLive,
          volumeBoost: 1.0,
          masterVolumeDb: 0.0,
          softwareMasterVolume: false,
        ),
      );
      await applySpeedAndPitch(speed: 1.0, pitch: 1.0);
    } else {
      await setPlayerVolume(state.playerVolume);
      await applySoundLabFx(readFx());
    }
  }

  /// Toggles instant mute (`0.0`) and restores the previous non-zero volume
  /// (including boosted levels above 100%).
  Future<void> toggleMute() async {
    if (state.playerVolume > 0.005) {
      _lastNonZeroVolume = state.playerVolume;
      await setPlayerVolume(0.0);
    } else {
      await setPlayerVolume(
        _lastNonZeroVolume > 0.05 ? _lastNonZeroVolume : 1.0,
      );
    }
  }

  /// Activates the OS audio session, ensures the user's chosen gain + native
  /// loop mode, clears any stale `playing == true` flag left over from
  /// `completed`, and starts playback without awaiting `just_audio`'s long-lived
  /// `play()`.
  Future<void> _startPlayerWithAudioFocus(
    int requestId, {
    String failurePrefix = 'Playback failed',
  }) async {
    if (_boomBoxPowerOff) return;
    await _ensureAudioSessionActive();
    if (requestId != _playRequestSeq || !mounted) return;
    final vols = _computeEffectiveVolumes();
    final dacVolume = vols.dacVolume;
    final dspBoost = vols.dspBoost;
    try {
      await _player.setVolume(dacVolume);
    } catch (_) {}
    unawaited(_soundLabDsp.setVolumeBoost(dspBoost));
    final activeTrack = state.currentTrack;
    if (activeTrack != null && replayGainMode != ReplayGainMode.off) {
      unawaited(
        _refreshActiveReplayGain(activeTrack, stream: state.activeStream)
            .then((_) {
          if (requestId == _playRequestSeq && mounted) {
            unawaited(_applyEffectivePlayerVolume());
          }
        }),
      );
    }
    await _syncPlayerLoopMode();
    if (requestId != _playRequestSeq || !mounted) return;
    // In `just_audio`, `play()` short-circuits (`if (playing) return;`) when
    // `_playingSubject` is still true (e.g. right after `ProcessingState.completed`
    // or a source swap without stopping), which would skip AudioSession
    // activation and the native platform `play` command.
    if (_player.playing) {
      try {
        await _player.pause();
      } catch (_) {}
      if (requestId != _playRequestSeq || !mounted) return;
    }
    final resume = _pendingPosition;
    if (resume != null) {
      final position =
          state.duration > Duration.zero && resume >= state.duration
              ? Duration.zero
              : resume;
      if (position > Duration.zero) await _player.seek(position);
      if (requestId != _playRequestSeq || !mounted) return;
      _pendingPosition = null;
      _positionNotifier.value = position;
      state = state.copyWith(position: position);
      _syncMediaSession(positionOverride: position);
    }
    unawaited(
      _player.play().catchError((Object e) {
        if (requestId == _playRequestSeq) {
          _isResolvingStream = false;
          _keepForegroundDuringTransition = false;
          state = state.copyWith(
            isBuffering: false,
            isPlaying: false,
            errorMessage: '$failurePrefix: $e',
          );
          _syncMediaSession();
        }
      }),
    );
  }

  void _bindPlayerStreams() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();

    final boundPlayer = _player;
    _subs.add(
      boundPlayer.positionStream.listen((pos) {
        if (!identical(boundPlayer, _player) || _pendingPosition != null)
          return;
        _positionNotifier.value = pos;
        sessions._progress(pos);
        final clearStaleBuffer = state.isBuffering &&
            state.isPlaying &&
            !_isResolvingStream &&
            pos > Duration.zero;
        final posDeltaMs = (pos - state.position).inMilliseconds.abs();
        if (clearStaleBuffer ||
            pos == Duration.zero ||
            (!AudioPlayer.isAppInBackground && posDeltaMs >= 500)) {
          state = state.copyWith(
            position: pos,
            isBuffering: clearStaleBuffer ? false : null,
          );
        }
        _accumulateListeningProgress(
          state.currentTrack,
          isPlaying: state.isPlaying,
          isBuffering: state.isBuffering,
        );
        _maybeTriggerCrossfade(pos);
      }),
    );
    _subs.add(
      boundPlayer.durationStream.listen((dur) {
        if (!identical(boundPlayer, _player)) return;
        if (dur != null) {
          final resolvedSec = dur.inSeconds;
          final current = state.currentTrack;
          MediaTrack? updatedCurrent;
          List<MediaTrack>? updatedQueue;
          if (current != null &&
              !current.isLive &&
              current.durationSec <= 0 &&
              resolvedSec > 0) {
            _knownTrackDurations[current.id] = resolvedSec;
            final curVid = (current.videoId ?? '').trim();
            if (curVid.isNotEmpty) {
              DirectYtMusicClient.rememberDuration(curVid, resolvedSec);
            }
            updatedCurrent = current.copyWith(durationSec: resolvedSec);
            updatedQueue = state.queue
                .map(
                  (t) => (t.id == current.id && t.durationSec <= 0)
                      ? t.copyWith(durationSec: resolvedSec)
                      : t,
                )
                .toList(growable: false);
            onTrackDurationResolved?.call(current.id, resolvedSec);
            unawaited(_persistLastPlayedTrack(updatedCurrent));
          }
          state = state.copyWith(
            duration: dur,
            currentTrack: updatedCurrent,
            queue: updatedQueue,
          );
          _audioHandler?.publishDuration(dur);
        }
      }),
    );
    _subs.add(
      boundPlayer.playerStateStream.listen((ps) {
        if (!identical(boundPlayer, _player)) return;
        if (_boomBoxPowerOff && ps.playing) {
          unawaited(boundPlayer.pause());
          return;
        }
        if (ps.playing && ps.processingState != ProcessingState.completed) {
          _keepForegroundDuringTransition = false;
        }
        final isLocal = state.currentTrack?.isLocal == true;
        final buffering = _isResolvingStream ||
            (!ps.playing && ps.processingState == ProcessingState.loading) ||
            (!isLocal &&
                !ps.playing &&
                ps.processingState == ProcessingState.buffering);
        if (ps.processingState != ProcessingState.completed &&
            _completedHandledForSeq != -1) {
          _completedHandledForSeq = -1;
        }
        final willAutoContinueOnComplete =
            ps.processingState == ProcessingState.completed &&
                (shouldRepeatCurrentTrackOnComplete(
                      repeatMode: state.repeatMode,
                      currentTrack: state.currentTrack,
                      queueLength: state.queue.length,
                    ) ||
                    (state.queue.isNotEmpty &&
                        state.queueIndex < state.queue.length - 1) ||
                    (state.repeatMode == PlaybackRepeatMode.all &&
                        state.queue.isNotEmpty) ||
                    (!isOfflineMode &&
                        state.canAutoplayRelated &&
                        state.currentTrack?.isLive != true));
        if (willAutoContinueOnComplete) {
          _keepForegroundDuringTransition = true;
        }
        state = state.copyWith(
          isPlaying: ps.playing,
          isBuffering: buffering,
        );
        _accumulateListeningProgress(
          state.currentTrack,
          isPlaying: ps.playing,
          isBuffering: buffering,
        );
        _syncMediaSession();
        if (ps.processingState == ProcessingState.completed &&
            !_isHandlingCompletion &&
            _completedHandledForSeq != _playRequestSeq) {
          _completedHandledForSeq = _playRequestSeq;
          unawaited(_handleTrackCompleted());
        }
      }),
    );
    _subs.add(
      boundPlayer.playbackEventStream.listen(
        (event) {
          if (!identical(boundPlayer, _player)) return;
          _syncMediaSession(positionOverride: event.updatePosition);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!identical(boundPlayer, _player)) return;
          // If the remote stream dropped (e.g. internet disconnected mid-song)
          // and we already cached this track to disk, seamlessly upgrade to
          // local disk playback at the current position instead of failing!
          final currentTrack = state.currentTrack;
          final cacheKey = _activeCacheKey;
          if (!_isPlayingCurrentFromLocalFile &&
              !_isRecoveringFromCache &&
              currentTrack != null &&
              cacheKey != null) {
            final cached = _audioCache.getCachedEntry(cacheKey) ??
                _audioCache.getAnyCachedEntryForPrefix('${currentTrack.id}__');
            if (cached != null) {
              unawaited(
                _upgradeActivePlayerToCachedFile(
                  cached,
                  targetPosition: _positionNotifier.value,
                  resumePlaying: true,
                ),
              );
              return;
            }
          }
          _isResolvingStream = false;
          _keepForegroundDuringTransition = false;
          state = state.copyWith(
            isBuffering: false,
            isPlaying: false,
            errorMessage: 'Stream playback error: $error',
          );
          _syncMediaSession();
        },
      ),
    );
    _subs.add(
      boundPlayer.speedStream.listen((_) {
        if (!identical(boundPlayer, _player)) return;
        _syncMediaSession();
      }),
    );
    _subs.add(
      boundPlayer.androidAudioSessionIdStream.listen((sessionId) {
        if (!identical(boundPlayer, _player)) return;
        if (sessionId != state.androidAudioSessionId) {
          state = state.copyWith(
            androidAudioSessionId: sessionId,
            clearAndroidAudioSessionId: sessionId == null,
          );
        }
      }),
    );
    final currentSessionId = boundPlayer.androidAudioSessionId;
    if (currentSessionId != state.androidAudioSessionId) {
      state = state.copyWith(
        androidAudioSessionId: currentSessionId,
        clearAndroidAudioSessionId: currentSessionId == null,
      );
    }
  }

  /// Automatically resolves, caches on disk (for progressive streams), and
  /// pre-buffers the next queue track onto a standby [AudioPlayer] so track
  /// transitions, Crossfade, and Automix DJ start immediately with zero delay.
  void _scheduleNextTrackPrefetch({bool diskCacheOnly = false}) {
    if (!isGaplessPlaybackEnabled && !isCrossfadeOrAutomixActive) {
      _prefetchTimer?.cancel();
      _prefetchSeq++;
      _inFlightPrefetchTrackId = null;
      _inFlightPrefetchQualityKey = null;
      _inFlightResolvedNext = null;
      _audioCache.cancelInFlight(slot: 'next');
      _preparedNext = null;
      _updateProtectedCacheIds();
      if (state.prefetchedNextTrackId != null) {
        state = state.copyWith(clearPrefetched: true);
      }
      return;
    }
    final upcoming = peekUpcomingTrack(
      state,
      recentTrackIds: _recentPlayedIds.toSet(),
      offlineMode: isOfflineMode,
    );
    if (upcoming == null) {
      _prefetchTimer?.cancel();
      _prefetchSeq++;
      _inFlightPrefetchTrackId = null;
      _inFlightPrefetchQualityKey = null;
      _inFlightResolvedNext = null;
      _audioCache.cancelInFlight(slot: 'next');
      // Keep a local Repeat-One pre-prepared standby for the current track intact.
      if (_preparedNext != null &&
          _preparedNext!.trackId != state.currentTrack?.id) {
        _preparedNext = null;
        _updateProtectedCacheIds();
      }
      if (state.prefetchedNextTrackId != null) {
        state = state.copyWith(clearPrefetched: true);
      }
      return;
    }

    final targetQualityKey = upcoming.isLocal
        ? 'local'
        : _qualityCacheKeyFor(upcoming, readFx().quality);

    if (_preparedNext?.trackId == upcoming.id &&
        _preparedNext?.qualityKey == targetQualityKey) {
      if (state.prefetchedNextTrackId != upcoming.id) {
        state = state.copyWith(prefetchedNextTrackId: upcoming.id);
      }
      return;
    }

    // Critical: if we are ALREADY downloading/resolving this exact upcoming
    // track at this quality, do NOT cancel and restart from 0% when unrelated
    // queue/related-track callbacks fire!
    if (!diskCacheOnly &&
        _inFlightPrefetchTrackId == upcoming.id &&
        _inFlightPrefetchQualityKey == targetQualityKey) {
      return;
    }
    if (diskCacheOnly &&
        _inFlightPrefetchTrackId == upcoming.id &&
        _inFlightPrefetchQualityKey == targetQualityKey) {
      return;
    }

    _prefetchTimer?.cancel();
    final seq = ++_prefetchSeq;
    _inFlightPrefetchTrackId = upcoming.id;
    _inFlightPrefetchQualityKey = targetQualityKey;
    _inFlightResolvedNext = null;
    _isEmergencyBufferingStandby = false;
    _audioCache.cancelInFlight(slot: 'next');
    _preparedNext = null;
    _updateProtectedCacheIds();
    if (state.prefetchedNextTrackId != null) {
      state = state.copyWith(clearPrefetched: true);
    }

    _prefetchTimer = Timer(_prefetchDelay, () {
      unawaited(
        _prefetchTrackInBackground(
          upcoming,
          seq,
          diskCacheOnly: diskCacheOnly,
        ),
      );
    });
  }

  /// Background-caches the currently playing progressive stream to disk on
  /// `slot: 'current'` so Repeat One, seeking, and replaying work 100% offline
  /// with zero redundant data usage.
  void _scheduleCurrentTrackDiskCache({
    required MediaTrack track,
    required String qualityKey,
    required String url,
    required Map<String, String> headers,
    required String mimeType,
    required String sourceLabel,
    required int durationSec,
    ResolvedAudioStream? stream,
  }) {
    if (track.isLive || !_audioCache.isSupported || url.isEmpty) return;
    if (_audioCache.getCachedEntry(qualityKey) != null) return;

    final cacheSeq = ++_currentTrackCacheSeq;
    unawaited(() async {
      // Give ExoPlayer uncontested bandwidth for the first few seconds so
      // playback starts instantly and builds a deep RAM buffer on 1-2 Mbps links
      // before starting the background full-file disk cache download.
      await Future<void>.delayed(_currentTrackDiskCacheDelay);
      if (!mounted || cacheSeq != _currentTrackCacheSeq) return;
      if (state.currentTrack?.id != track.id || _activeCacheKey != qualityKey) {
        return;
      }
      final entry = await _audioCache.cacheProgressiveStream(
        trackId: qualityKey,
        url: url,
        headers: headers,
        mimeType: mimeType,
        sourceLabel: sourceLabel,
        durationSec: durationSec,
        contentLengthHint: stream?.contentLength ?? 0,
        slot: 'current',
      );
      if (entry == null || !mounted || cacheSeq != _currentTrackCacheSeq)
        return;
      if (state.currentTrack?.id != track.id || _activeCacheKey != qualityKey) {
        return;
      }

      _updateProtectedCacheIds();
      final curSrc = state.activeStreamSource ?? sourceLabel;
      if (!curSrc.contains('CACHED')) {
        state = state.copyWith(activeStreamSource: '$curSrc · CACHED');
      }

      // If Repeat One (or 1-track Repeat All) is active and we are still on the
      // remote HTTP stream, pre-load the newly cached local file onto the
      // standby player so Play #1 -> Play #2 is a 0ms gapless local handoff!
      if (!_isPlayingCurrentFromLocalFile &&
          !_isCrossfading &&
          shouldRepeatCurrentTrackOnComplete(
            repeatMode: state.repeatMode,
            currentTrack: track,
            queueLength: state.queue.length,
          )) {
        try {
          final standby = _ensureStandbyPlayer();
          final loadedDur = await standby.setAudioSource(
            AudioSource.file(entry.filePath),
            presetTrackId: track.id,
          );
          if (!mounted ||
              cacheSeq != _currentTrackCacheSeq ||
              state.currentTrack?.id != track.id) {
            return;
          }
          _preparedNext = _PreparedStandbyTrack(
            trackId: track.id,
            qualityKey: qualityKey,
            sourceLabel: '${entry.sourceLabel} · CACHED',
            stream: stream ?? state.activeStream,
            duration: (loadedDur != null && loadedDur > Duration.zero)
                ? loadedDur
                : (durationSec > 0 ? Duration(seconds: durationSec) : null),
            isLocalFile: true,
          );
          _updateProtectedCacheIds();
        } catch (_) {}
      }
    }());
  }

  /// Seamlessly upgrades the active player from a remote HTTP URI to the
  /// already-cached local disk file at [targetPosition] (used on offline drop
  /// recovery and offline-safe seeking).
  Future<bool> _upgradeActivePlayerToCachedFile(
    CachedAudioEntry cached, {
    required Duration targetPosition,
    required bool resumePlaying,
  }) async {
    if (_boomBoxPowerOff || _isRecoveringFromCache || !mounted) return false;
    _isRecoveringFromCache = true;
    final requestId = ++_playRequestSeq;
    try {
      final track = state.currentTrack;
      if (track == null) return false;
      final curVol = _computeEffectiveVolumes().dacVolume;
      final isMidTrackSwap = targetPosition > Duration.zero;
      if (resumePlaying && isMidTrackSwap && curVol > 0.005) {
        await _fadePlayerVolume(
          _player,
          from: curVol,
          to: 0.0,
          duration: const Duration(milliseconds: 60),
          requestId: requestId,
        );
      }
      if (requestId != _playRequestSeq || !mounted) return false;
      try {
        await _player.stop();
      } catch (_) {}
      if (requestId != _playRequestSeq || !mounted) return false;

      final clampedMs = targetPosition.inMilliseconds.clamp(
        0,
        state.duration.inMilliseconds > 0
            ? state.duration.inMilliseconds
            : targetPosition.inMilliseconds,
      );
      final initialPos = Duration(milliseconds: clampedMs);
      final loadedDuration = await _player.setAudioSource(
        AudioSource.file(cached.filePath),
        presetTrackId: track.id,
        initialPosition: initialPos,
      );
      if (requestId != _playRequestSeq || !mounted) return false;

      _isPlayingCurrentFromLocalFile = true;
      _activeCacheKey = cached.trackId;
      _updateProtectedCacheIds();

      await applySoundLabFx(readFx());
      if (requestId != _playRequestSeq || !mounted) return false;

      _isResolvingStream = false;
      final curSrc = state.activeStreamSource ?? cached.sourceLabel;
      final nextSrc =
          curSrc.contains('CACHED') ? curSrc : '${cached.sourceLabel} · CACHED';
      state = state.copyWith(
        isBuffering: false,
        position: initialPos,
        duration: (loadedDuration != null && loadedDuration > Duration.zero)
            ? loadedDuration
            : null,
        activeStreamSource: nextSrc,
        clearError: true,
      );
      _positionNotifier.value = initialPos;

      await _syncPlayerLoopMode();
      if (requestId != _playRequestSeq || !mounted) return false;

      if (resumePlaying) {
        await _startPlayerWithAudioFocus(requestId);
      } else {
        await _applyEffectivePlayerVolume();
      }
      _syncMediaSession(syncTrack: true, positionOverride: initialPos);
      return true;
    } catch (_) {
      return false;
    } finally {
      _isRecoveringFromCache = false;
    }
  }

  AudioPlayer _ensureStandbyPlayer() {
    return _standbyPlayer ??= AudioPlayer(
      useProxyForRequestHeaders: false,
      audioLoadConfiguration: _buildResilientLoadConfig(),
    );
  }

  Future<void> _prefetchTrackInBackground(
    MediaTrack track,
    int seq, {
    bool diskCacheOnly = false,
  }) async {
    if (seq != _prefetchSeq || !mounted) return;
    if (isOfflineMode && !_isOfflinePlayable(track)) return;
    final fx = readFx();
    final config = readConfig();
    final qualityKey =
        track.isLocal ? 'local' : _qualityCacheKeyFor(track, fx.quality);

    try {
      await _audioCache.ensureHydrated();
      if (seq != _prefetchSeq || !mounted) return;

      // 1. Local file: pre-buffer directly on the standby player
      //    (skipped in Bit-Perfect mode so a second ExoPlayer never competes
      //    for the exclusive USB DAC handle).
      if (track.isLocal) {
        if (kIsWeb || _isCrossfading || _bitPerfectEnabled) return;
        if ((!track.localFilePath.startsWith('content://') &&
                !await File(track.localFilePath).exists()) ||
            seq != _prefetchSeq ||
            !mounted) {
          return;
        }
        final verifiedFlac = await verifyLocalFlacStream(
          trackId: track.id,
          filePath: track.localFilePath,
          fallbackDurationSec: track.durationSec,
        );
        final standby = _ensureStandbyPlayer();
        final loadedDuration = await standby.setAudioSource(
          buildLocalAudioSourceForTrack(track, track.localFilePath),
          presetTrackId: track.id,
        );
        if (seq != _prefetchSeq || !mounted) return;
        _preparedNext = _PreparedStandbyTrack(
          trackId: track.id,
          qualityKey: 'local',
          // Read tags while the deck is idle, away from the beat deadline.
          replayGain: isAutomixEnabled
              ? ReplayGainTagReader.readFromFile(track.localFilePath)
              : null,
          sourceLabel: verifiedFlac != null
              ? verifiedFlac.specSummary
              : (track.isLosslessAvailable ? 'LOCAL LOSSLESS' : 'LOCAL FILE'),
          stream: verifiedFlac,
          duration: (loadedDuration != null && loadedDuration > Duration.zero)
              ? loadedDuration
              : null,
          isLocalFile: true,
        );
        _updateProtectedCacheIds();
        state = state.copyWith(prefetchedNextTrackId: track.id);
        return;
      }

      // 2. Already cached on disk for this exact quality preset
      final existingCache = _audioCache.getCachedEntry(qualityKey);
      if (existingCache != null) {
        if (_isCrossfading || _bitPerfectEnabled) return;
        final standby = _ensureStandbyPlayer();
        final loadedDuration = await standby.setAudioSource(
          AudioSource.file(existingCache.filePath),
          presetTrackId: track.id,
        );
        if (seq != _prefetchSeq || !mounted) return;
        _preparedNext = _PreparedStandbyTrack(
          trackId: track.id,
          qualityKey: qualityKey,
          sourceLabel: '${existingCache.sourceLabel} · CACHED',
          duration: (loadedDuration != null && loadedDuration > Duration.zero)
              ? loadedDuration
              : (existingCache.durationSec > 0
                  ? Duration(seconds: existingCache.durationSec)
                  : null),
          isLocalFile: true,
        );
        _updateProtectedCacheIds();
        state = state.copyWith(prefetchedNextTrackId: track.id);
        return;
      }

      if (isOfflineMode) return;

      // 3. Online stream: resolve stream URLs, download progressive audio to
      //    disk cache, and pre-buffer on standby player.
      String? targetUrl;
      Map<String, String> targetHeaders = const {};
      bool targetIsHls = false;
      bool targetIsDash = false;
      String targetMime = '';
      String targetLabel = track.provider.badgeLabel;
      int resolvedDurSec = 0;
      ResolvedAudioStream? resolvedStream;

      if (_isDirectResolvable(track) && !kIsWeb) {
        final resolved = await _resolveDirectStreams(track, fx: fx);
        if (seq != _prefetchSeq || !mounted) return;
        if (resolved.candidates.isNotEmpty) {
          final best = resolved.candidates.firstWhere(
            (c) => c.url.isNotEmpty,
            orElse: () => resolved.candidates.first,
          );
          if (best.url.isNotEmpty) {
            resolvedStream = best;
            targetUrl = best.url;
            targetHeaders = best.headers;
            targetIsHls = _isHlsStream(best);
            targetIsDash = _isDashStream(best);
            targetMime = best.mimeType;
            targetLabel = best.telemetrySourceLabel;
            resolvedDurSec = best.durationSec;
          }
        }
      }

      if (targetUrl == null || targetUrl.isEmpty) {
        final fallbackUrl = track.resolvePlaybackUrl(
          config.apiBaseUrl,
          quality: fx.quality.apiValue,
        );
        if (fallbackUrl.isEmpty) return;
        targetUrl = fallbackUrl;
        targetHeaders = <String, String>{
          if (config.apiKey.isNotEmpty) 'X-API-Key': config.apiKey,
          if (config.deviceUid.isNotEmpty) 'X-Aether-UID': config.deviceUid,
        };
        targetIsHls = fallbackUrl.toLowerCase().contains('.m3u8');
        targetIsDash = fallbackUrl.toLowerCase().contains('.mpd');
        targetLabel = '${track.provider.badgeLabel}:proxy';
      }

      if (seq != _prefetchSeq || !mounted) return;

      // Publish the resolved remote stream immediately so slow-internet
      // Crossfade / Automix can still pre-buffer on cue if disk caching is
      // still downloading near track end.
      _inFlightResolvedNext = _ResolvedPrefetchTarget(
        trackId: track.id,
        qualityKey: qualityKey,
        url: targetUrl,
        headers: targetHeaders,
        isHls: targetIsHls,
        isDash: targetIsDash,
        sourceLabel: targetLabel,
        stream: resolvedStream,
        durationSec: resolvedDurSec,
      );

      // Download progressive audio to disk cache so transitions are 100% local,
      // instant, and work even if the connection drops before the next song.
      CachedAudioEntry? cachedEntry;
      if (!targetIsHls && !targetIsDash && _audioCache.isSupported) {
        cachedEntry = await _audioCache.cacheProgressiveStream(
          trackId: qualityKey,
          url: targetUrl,
          headers: targetHeaders,
          mimeType: targetMime,
          sourceLabel: targetLabel,
          durationSec: resolvedDurSec,
          contentLengthHint: resolvedStream?.contentLength ?? 0,
          slot: 'next',
        );
        if (seq != _prefetchSeq || !mounted) return;
      }

      // During an active crossfade or Bit-Perfect mode, stop after caching to
      // disk so no standby ExoPlayer competes for the exclusive USB DAC.
      if (_isCrossfading || _bitPerfectEnabled) return;

      final standby = _ensureStandbyPlayer();
      final AudioSource source;
      final String finalLabel;
      final bool isLocal;
      if (cachedEntry != null) {
        source = AudioSource.file(cachedEntry.filePath);
        finalLabel = '$targetLabel · CACHED';
        isLocal = true;
      } else {
        source = buildRemoteAudioSource(
          uri: Uri.parse(targetUrl),
          headers: targetHeaders,
          isHls: targetIsHls,
          isDash: targetIsDash,
        );
        finalLabel = '$targetLabel · PREBUFFERED';
        isLocal = false;
      }

      final loadedDuration = await standby
          .setAudioSource(source, presetTrackId: track.id)
          .timeout(_sourceLoadTimeout);
      if (seq != _prefetchSeq || !mounted || _isCrossfading) return;

      _preparedNext = _PreparedStandbyTrack(
        trackId: track.id,
        qualityKey: qualityKey,
        sourceLabel: finalLabel,
        stream: resolvedStream,
        duration: (loadedDuration != null && loadedDuration > Duration.zero)
            ? loadedDuration
            : (resolvedDurSec > 0 ? Duration(seconds: resolvedDurSec) : null),
        isLocalFile: isLocal,
      );
      _updateProtectedCacheIds();
      state = state.copyWith(prefetchedNextTrackId: track.id);
    } catch (_) {
      // Prefetch failures are silent and non-fatal; normal playback resolves on demand.
    } finally {
      if (seq == _prefetchSeq) {
        _inFlightPrefetchTrackId = null;
        _inFlightPrefetchQualityKey = null;
      }
    }
  }

  /// Live-updates artwork for the currently playing or queued local track once
  /// the background private cover vault saves its cover file.
  void updateTrackArtwork(String trackId, String localCoverPath) {
    if (localCoverPath.isEmpty) return;
    var changed = false;
    MediaTrack? nextCurrent = state.currentTrack;
    if (nextCurrent != null && nextCurrent.id == trackId) {
      nextCurrent = nextCurrent.copyWith(localCoverPath: localCoverPath);
      changed = true;
    }
    final nextQueue = state.queue.map((t) {
      if (t.id == trackId) {
        changed = true;
        return t.copyWith(localCoverPath: localCoverPath);
      }
      return t;
    }).toList(growable: false);

    if (changed) {
      state = state.copyWith(currentTrack: nextCurrent, queue: nextQueue);
      if (nextCurrent != null && nextCurrent.id == trackId) {
        unawaited(_persistLastPlayedTrack(nextCurrent));
      }
      _syncMediaSession(
        syncTrack: nextCurrent?.id == trackId,
        syncQueue: true,
      );
    }
  }

  @visibleForTesting
  bool canResolveTrackDirectly(MediaTrack track) => _isDirectResolvable(track);

  static final RegExp _ytVideoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final RegExp _scTrackIdPattern = RegExp(r'^sc[:_](\d+)$');

  static String? _effectiveVideoId(MediaTrack track) {
    final raw = (track.videoId ?? '').trim();
    if (raw.isNotEmpty) return raw;
    if (track.provider != TrackProvider.ytmusic) return null;
    var candidate = track.id.trim();
    if (candidate.startsWith('ytm:')) {
      candidate = candidate.substring(4);
    } else if (candidate.startsWith('yt_')) {
      candidate = candidate.substring(3);
    } else if (candidate.startsWith('yt:')) {
      candidate = candidate.substring(3);
    }
    return _ytVideoIdPattern.hasMatch(candidate) ? candidate : null;
  }

  static int? _effectiveScId(MediaTrack track) {
    if ((track.scId ?? 0) > 0) return track.scId;
    if (track.provider != TrackProvider.soundcloud) return null;
    final m = _scTrackIdPattern.firstMatch(track.id.trim());
    if (m != null) return int.tryParse(m.group(1)!);
    return null;
  }

  static bool _isImportedMetadataTrack(MediaTrack track) {
    final id = track.id;
    return id.startsWith('sp_') ||
        id.startsWith('spotify:') ||
        id.startsWith('tidal_') ||
        id.startsWith('dz_') ||
        id.startsWith('am_') ||
        id.startsWith('qobuz_') ||
        id.startsWith('txt_');
  }

  bool _isDirectResolvable(MediaTrack track) {
    if (track.provider == TrackProvider.ytmusic &&
        _effectiveVideoId(track) != null) {
      return true;
    }
    if (_isImportedMetadataTrack(track) && track.title.trim().isNotEmpty) {
      return true;
    }
    if (track.provider == TrackProvider.soundcloud &&
        _effectiveScId(track) != null) {
      return true;
    }
    return false;
  }

  String _qualityCacheKeyFor(MediaTrack track, StreamQuality quality) {
    final override = _trackFormatOverrides[track.id];
    if (override != null && !override.isExpired) {
      return '${track.id}__ov_${override.stableId}';
    }
    final spatialTag =
        AudioProviderExtensionsController.shouldRequestSpatialStreams
            ? '_sp1'
            : '_sp0';
    return '${track.id}__q_${quality.apiValue}$spatialTag';
  }

  /// Returns the pinned per-track stream override if the user manually picked a
  /// specific provider/format in the Quality Picker.
  ResolvedAudioStream? pinnedStreamFor(String trackId) {
    final ov = _trackFormatOverrides[trackId];
    if (ov == null || ov.isExpired) return null;
    return ov;
  }

  /// Resolves ordered candidate streams for [track] under [quality].
  ///
  /// When [quality] is `hires` or `lossless`, genuine FLAC streams from
  /// non-YouTube providers (Monochrome, Tidal, Arcod/Qobuz, Kuwo) are prioritized
  /// first so music is no longer sourced from YouTube when FLAC is available.
  /// When [quality] is `hq320`, JioSaavn 320 kbps AAC is prioritized first.
  @visibleForTesting
  Future<({List<ResolvedAudioStream> candidates, String? fallbackNotice})>
      resolveStreamCandidatesForTrack(
    MediaTrack track, {
    required StreamQuality quality,
    bool bypassCache = false,
  }) async {
    final res = await _resolveDirectStreams(
      track,
      fx: AudioFxState(quality: quality),
      bypassCache: bypassCache,
    );
    return (candidates: res.candidates, fallbackNotice: res.fallbackNotice);
  }

  Future<_DirectResolutionResult> _resolveDirectStreams(
    MediaTrack track, {
    required AudioFxState fx,
    bool bypassCache = false,
  }) async {
    final effectiveQuality = _effectiveQualityFor(fx.quality);

    // Imported/synced tracks (`sp_`, `spotify:`, `tidal_`, `dz_`, `am_`,
    // `qobuz_`, `txt_`) carry metadata without a YT videoId yet; resolve their
    // best YT Music / lossless stream on demand.
    if (_isImportedMetadataTrack(track) && (track.videoId ?? '').isEmpty) {
      final matchedVideoId = await _resolveVideoIdForSpotifyTrack(track);
      if (matchedVideoId != null && matchedVideoId.isNotEmpty) {
        final hydrated = MediaTrack(
          id: track.id,
          title: track.title,
          artist: track.artist,
          album: track.album,
          provider: TrackProvider.ytmusic,
          videoId: matchedVideoId,
          durationSec: track.durationSec,
          artworkUrl: track.artworkUrl,
          directStreamUrl: track.directStreamUrl,
          accentSeed: track.accentSeed,
        );
        final hydratedResult = await _resolveDirectStreams(
          hydrated,
          fx: fx,
          bypassCache: bypassCache,
        );
        if (hydratedResult.candidates.isNotEmpty) {
          return hydratedResult;
        }
      }

      // Even if YT Music search had no hit, still try lossless/HQ320 or preview.
      final fallbackCandidates = <ResolvedAudioStream>[];
      if (effectiveQuality.wantsLossless) {
        final flac = await losslessClient.resolveBestLosslessStream(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
          preferHiRes: effectiveQuality == StreamQuality.hires,
          bypassCache: bypassCache,
        );
        if (flac != null && flac.url.isNotEmpty) {
          fallbackCandidates.add(flac);
        }
      }
      if (fallbackCandidates.isEmpty) {
        final hq320 = await losslessClient.resolveHq320Stream(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
          bypassCache: bypassCache,
        );
        if (hq320 != null && hq320.url.isNotEmpty) {
          fallbackCandidates.add(hq320);
        }
      }
      if (fallbackCandidates.isNotEmpty) {
        return _DirectResolutionResult(candidates: fallbackCandidates);
      }
      return const _DirectResolutionResult(candidates: []);
    }

    final ytmVideoId = _effectiveVideoId(track);
    if (track.provider == TrackProvider.ytmusic && ytmVideoId != null) {
      final candidates = <ResolvedAudioStream>[];
      String? fallbackNotice;
      final ytEnabled = AudioProviderExtensionsController.ytMusicEnabledFlag;

      // 1. User-pinned per-track stream override takes absolute priority
      final pinned = _trackFormatOverrides[track.id];
      if (!bypassCache && pinned != null && !pinned.isExpired) {
        if (ytEnabled || pinned.isNonYoutubeProvider) {
          candidates.add(pinned);
          if (ytEnabled) {
            final ytFallback = await ytMusicClient.resolveAudioStream(
              ytmVideoId,
              quality: StreamQuality.opus,
            );
            if (ytFallback != null && ytFallback.url != pinned.url) {
              candidates.add(ytFallback);
            }
          }
          return _DirectResolutionResult(candidates: candidates);
        }
      }

      // 2. Lossless / Hi-Res FLAC requested (or FLAC/Hi-Res First enabled, or
      //    YouTube Music provider disabled -> try lossless providers first).
      final requestSpatial =
          AudioProviderExtensionsController.shouldRequestSpatialStreams &&
              AudioProviderExtensionsController.enabledHttpAddons.isNotEmpty;
      final forceLosslessFirst =
          AudioProviderExtensionsController.preferLosslessThenYtFallbackFlag;
      if (requestSpatial) {
        final spatial = await losslessClient.resolvePreferredSpatialStream(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
          bypassCache: bypassCache,
        );
        if (spatial != null && spatial.url.isNotEmpty) {
          candidates.add(spatial);
          if (ytEnabled) {
            final ytFallback = await ytMusicClient.resolveAudioStream(
              ytmVideoId,
              quality: StreamQuality.opus,
              bypassCache: bypassCache,
            );
            if (ytFallback != null) candidates.add(ytFallback);
          }
          return _DirectResolutionResult(candidates: candidates);
        }
      }
      if (effectiveQuality.wantsLossless || forceLosslessFirst || !ytEnabled) {
        final flac = await losslessClient.resolveBestLosslessStream(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
          preferHiRes:
              effectiveQuality == StreamQuality.hires || forceLosslessFirst,
          bypassCache: bypassCache,
        );
        if (flac != null && flac.url.isNotEmpty) {
          candidates.add(flac);
          if ((effectiveQuality == StreamQuality.hires || forceLosslessFirst) &&
              !flac.isHiRes) {
            fallbackNotice =
                '24-bit Hi-Res unavailable for this song · playing ${flac.specSummary} via ${flac.shortProviderName}';
          }
        } else if (forceLosslessFirst && ytEnabled) {
          fallbackNotice =
              'No FLAC or Hi-Res found · falling back to YouTube Music highest quality';
        } else {
          // Try JioSaavn 320k upgrade before falling back to YouTube
          final hq320 = await losslessClient.resolveHq320Stream(
            title: track.title,
            artist: track.artist,
            durationSec: track.durationSec,
            bypassCache: bypassCache,
          );
          if (hq320 != null && hq320.url.isNotEmpty) {
            candidates.add(hq320);
            fallbackNotice =
                'FLAC unavailable on lossless providers for this song · upgraded to ${hq320.shortProviderName} ${hq320.bitrateKbps}k';
          } else {
            fallbackNotice = ytEnabled
                ? 'FLAC unavailable on lossless providers for this song · using YouTube audio'
                : 'No non-YouTube streams found · YouTube Music is disabled in Extensions';
          }
        }
        if (ytEnabled) {
          final ytFallback = await ytMusicClient.resolveAudioStream(
            ytmVideoId,
            quality: StreamQuality.opus,
            bypassCache: bypassCache,
          );
          if (ytFallback != null) candidates.add(ytFallback);
        }
        return _DirectResolutionResult(
          candidates: candidates,
          fallbackNotice: fallbackNotice,
        );
      }

      // 3. 320 kbps HQ requested -> switch OFF YouTube to JioSaavn 320k AAC
      if (effectiveQuality == StreamQuality.hq320) {
        final hq320 = await losslessClient.resolveHq320Stream(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
          bypassCache: bypassCache,
        );
        if (hq320 != null && hq320.url.isNotEmpty) {
          candidates.add(hq320);
        } else {
          fallbackNotice = ytEnabled
              ? 'JS 320k unavailable for this song · using YouTube High'
              : 'JS 320k unavailable · YouTube Music is disabled in Extensions';
        }
        if (ytEnabled) {
          final ytFallback = await ytMusicClient.resolveAudioStream(
            ytmVideoId,
            quality: StreamQuality.opus,
            bypassCache: bypassCache,
          );
          if (ytFallback != null) candidates.add(ytFallback);
        }
        return _DirectResolutionResult(
          candidates: candidates,
          fallbackNotice: fallbackNotice,
        );
      }

      // 4. Standard YouTube Music tiers (Auto / High / Medium / Low)
      if (ytEnabled) {
        final ytCandidates = await ytMusicClient.resolveAudioCandidates(
          ytmVideoId,
          quality: effectiveQuality,
          bypassCache: bypassCache,
        );
        candidates.addAll(ytCandidates);
      }
      // Resilient fallback: if YouTube Music is temporarily bot-gated or
      // unreachable on this IP, fall back to JioSaavn 320k AAC so playback
      // still starts without getting stuck on loading.
      if (candidates.isEmpty) {
        final hqFallback = await losslessClient.resolveHq320Stream(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
          bypassCache: bypassCache,
        );
        if (hqFallback != null && hqFallback.url.isNotEmpty) {
          candidates.add(hqFallback);
          fallbackNotice =
              'YouTube stream temporarily unavailable · playing ${hqFallback.shortProviderName} ${hqFallback.bitrateKbps}k';
        }
      }
      return _DirectResolutionResult(
        candidates: candidates,
        fallbackNotice: fallbackNotice,
      );
    }

    final scId = _effectiveScId(track);
    if (track.provider == TrackProvider.soundcloud && scId != null) {
      final sc = await soundCloudClient.resolveAudioStreams(
        scId,
        preferHq: effectiveQuality != StreamQuality.auto &&
            effectiveQuality != StreamQuality.low &&
            effectiveQuality != StreamQuality.medium,
        bypassCache: bypassCache,
      );
      return _DirectResolutionResult(candidates: sc);
    }
    return const _DirectResolutionResult(candidates: []);
  }

  Future<String?> _resolveVideoIdForSpotifyTrack(MediaTrack track) async {
    final cached = _spotifyMatchedVideoIds[track.id];
    if (cached != null && cached.isNotEmpty) return cached;

    final cleanTitle = track.title.trim();
    if (cleanTitle.isEmpty) return null;
    final cleanArtist = track.artist.trim();
    final primaryArtist = cleanArtist.split(',').first.trim();

    final attempts = <({String query, String filter})>[
      (query: '$cleanTitle $cleanArtist'.trim(), filter: 'songs'),
      if (primaryArtist.isNotEmpty && primaryArtist != cleanArtist)
        (query: '$cleanTitle $primaryArtist'.trim(), filter: 'songs'),
      (query: '$cleanTitle $primaryArtist'.trim(), filter: 'all'),
    ];

    for (final attempt in attempts) {
      if (attempt.query.isEmpty) continue;
      try {
        final hits = await ytMusicClient.search(
          attempt.query,
          filter: attempt.filter,
          limit: 6,
        );
        MediaTrack? best;
        var bestDelta = 1 << 30;
        for (final hit in hits) {
          final vid = (hit.videoId ?? '').trim();
          if (vid.isEmpty) continue;
          if (track.durationSec <= 0 || hit.durationSec <= 0) {
            best = hit;
            break;
          }
          final delta = (hit.durationSec - track.durationSec).abs();
          if (delta < bestDelta) {
            bestDelta = delta;
            best = hit;
          }
        }
        final matchedId = (best?.videoId ?? '').trim();
        if (matchedId.isNotEmpty) {
          _spotifyMatchedVideoIds[track.id] = matchedId;
          return matchedId;
        }
      } catch (_) {
        // Try next fallback query.
      }
    }
    return null;
  }

  /// Reads the leading bytes of a local file and verifies the binary `fLaC`
  /// magic signature (`0x66 0x4C 0x61 0x43`) + `STREAMINFO` block so renamed
  /// lossy files are never misreported as Lossless FLAC.
  static Future<ResolvedAudioStream?> verifyLocalFlacStream({
    required String trackId,
    required String filePath,
    int fallbackDurationSec = 0,
  }) async {
    if (kIsWeb || filePath.trim().isEmpty) return null;
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final fileLen = await file.length();
      if (fileLen < 42) return null;
      final raf = await file.open();
      final Uint8List head;
      try {
        head = await raf.read(fileLen < 64 ? fileLen : 64);
      } finally {
        await raf.close();
      }
      final info = DirectLosslessProvidersClient.parseFlacStreamInfoBytes(
        head,
        totalFileSize: fileLen,
      );
      if (info == null) return null;
      return ResolvedAudioStream(
        id: 'local_flac:$trackId',
        url: filePath,
        mimeType: 'audio/flac',
        codec: 'FLAC',
        source: 'local_flac',
        providerId: 'local',
        providerLabel: info.isHiRes ? 'Local Hi-Res FLAC' : 'Local FLAC',
        container: 'FLAC',
        bitrateKbps: info.bitrateKbps,
        sampleRateHz: info.sampleRateHz,
        bitDepth: info.bitDepth,
        channels: info.channels,
        durationSec: info.durationSec > 0
            ? info.durationSec.round()
            : fallbackDurationSec,
        contentLength: fileLen,
        isLossless: true,
        isHiRes: info.isHiRes,
        tier: info.isHiRes ? 'hires' : 'lossless',
      );
    } catch (_) {
      return null;
    }
  }

  /// Synchronously returns a fresh cached [TrackQualityBundle] for [trackId]
  /// if background pre-loading already completed, enabling zero-wait opening
  /// of the Audio Quality modal.
  TrackQualityBundle? cachedQualityBundleFor(String trackId) {
    final cached = _qualityBundles[trackId];
    if (cached == null || !cached.isFresh) return null;
    if (_qualityBundleRevisions[trackId] !=
        AudioProviderExtensionsController.providerConfigRevision) {
      return null;
    }
    final fx = readFx();
    return cached.copyWith(
      requestedQuality: fx.quality,
      activeFormat: state.currentTrack?.id == trackId
          ? state.activeStream
          : cached.activeFormat,
      fallbackReason: state.currentTrack?.id == trackId
          ? (state.qualityFallbackNotice ?? cached.fallbackReason)
          : cached.fallbackReason,
    );
  }

  void _scheduleQualityStreamsPreload(MediaTrack track) {
    _qualityPreloadTimer?.cancel();
    if (kIsWeb ||
        isOfflineMode ||
        track.isLocal ||
        track.isLive ||
        !_isDirectResolvable(track)) {
      return;
    }
    if (cachedQualityBundleFor(track.id) != null ||
        _inFlightQualityInspections.containsKey(track.id)) {
      return;
    }
    _qualityPreloadTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted || state.currentTrack?.id != track.id) return;
      unawaited(
        inspectStreamsForTrack(track).catchError(
          (_) => TrackQualityBundle(
            trackId: track.id,
            requestedQuality: readFx().quality,
            formats: const [],
            checkedAtEpochSec: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ),
        ),
      );
    });
  }

  /// Inspects ALL verified streams available for [track] across YouTube Music
  /// and all non-YouTube lossless / HQ providers (Tidal, Monochrome, Arcod
  /// Qobuz, Kuwo, JioSaavn) in parallel for the Quality Picker UI.
  Future<TrackQualityBundle> inspectStreamsForTrack(
    MediaTrack track, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = cachedQualityBundleFor(track.id);
      if (cached != null) return cached;
      final inFlight = _inFlightQualityInspections[track.id];
      if (inFlight != null) return inFlight;
    }

    final future = _runInspectStreamsForTrack(
      track,
      forceRefresh: forceRefresh,
    );
    _inFlightQualityInspections[track.id] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightQualityInspections[track.id], future)) {
        _inFlightQualityInspections.remove(track.id);
      }
    }
  }

  Future<TrackQualityBundle> _runInspectStreamsForTrack(
    MediaTrack track, {
    required bool forceRefresh,
  }) async {
    final fx = readFx();

    final formats = <ResolvedAudioStream>[];
    var losslessChecked = false;
    var hq320Checked = false;

    final effectiveVideoId = (track.videoId ?? '').isNotEmpty
        ? track.videoId
        : (_isImportedMetadataTrack(track)
            ? await _resolveVideoIdForSpotifyTrack(track)
            : null);

    if (!isOfflineMode &&
        track.provider == TrackProvider.ytmusic &&
        ((effectiveVideoId ?? '').isNotEmpty ||
            _isImportedMetadataTrack(track))) {
      final ytEnabled = AudioProviderExtensionsController.ytMusicEnabledFlag;
      final results = await Future.wait([
        losslessClient.discoverAllProviderStreams(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
          bypassCache: forceRefresh,
        ),
        if (ytEnabled && (effectiveVideoId ?? '').isNotEmpty)
          ytMusicClient.resolveAllAudioFormats(
            effectiveVideoId!,
            bypassCache: forceRefresh,
          )
        else
          Future<List<ResolvedAudioStream>>.value(const []),
      ]);
      losslessChecked = true;
      hq320Checked = true;

      final altStreams = results[0];
      final ytStreams = results[1];
      formats
        ..addAll(altStreams)
        ..addAll(ytStreams);
    } else if (!isOfflineMode &&
        track.provider == TrackProvider.soundcloud &&
        (track.scId ?? 0) > 0) {
      final sc = await soundCloudClient.resolveAudioStreams(
        track.scId!,
        preferHq: true,
        bypassCache: forceRefresh,
      );
      formats.addAll(sc);
    }

    // Deduplicate and deterministically rank highest quality first so every
    // probe produces a consistent, reproducible provider ordering.
    final seen = <String>{};
    final deduped = <ResolvedAudioStream>[];
    for (final f in formats) {
      if (f.url.isEmpty) continue;
      if (seen.add(f.stableId)) deduped.add(f);
    }
    deduped.sort((a, b) {
      final preferSpatial =
          AudioProviderExtensionsController.shouldRequestSpatialStreams;
      if (a.isSpatial != b.isSpatial) {
        if (preferSpatial) return a.isSpatial ? -1 : 1;
        return a.isSpatial ? 1 : -1;
      }
      if (a.isHiRes != b.isHiRes) return a.isHiRes ? -1 : 1;
      if (a.isLossless != b.isLossless) return a.isLossless ? -1 : 1;
      final cmpDepth = b.bitDepth.compareTo(a.bitDepth);
      if (cmpDepth != 0) return cmpDepth;
      final cmpSr = b.sampleRateHz.compareTo(a.sampleRateHz);
      if (cmpSr != 0) return cmpSr;
      final cmpBr = b.bitrateKbps.compareTo(a.bitrateKbps);
      if (cmpBr != 0) return cmpBr;
      int rank(String pid) => switch (pid) {
            'tidal' => 0,
            'arcod' => 1,
            'monochrome' => 2,
            'kuwo' => 3,
            'jiosaavn' => 4,
            'soundcloud' => 5,
            _ => 6,
          };
      final cmpProv =
          rank(a.resolvedProviderId).compareTo(rank(b.resolvedProviderId));
      if (cmpProv != 0) return cmpProv;
      return a.stableId.compareTo(b.stableId);
    });

    final active =
        state.currentTrack?.id == track.id ? state.activeStream : null;
    final hasLossless = deduped.any((f) => f.isLossless);
    final hasHiRes = deduped.any((f) => f.isHiRes);
    final hasHq320 = deduped
        .any((f) => f.resolvedProviderId == 'jiosaavn' && f.bitrateKbps >= 256);

    var matched = true;
    var fallbackReason = state.currentTrack?.id == track.id
        ? (state.qualityFallbackNotice ?? '')
        : '';
    if (fx.quality == StreamQuality.hires && !hasHiRes) {
      matched = false;
      if (fallbackReason.isEmpty) {
        fallbackReason = hasLossless
            ? '24-bit Hi-Res FLAC unavailable for this song · standard 16-bit FLAC available'
            : 'FLAC unavailable on lossless providers for this song';
      }
    } else if (fx.quality == StreamQuality.lossless && !hasLossless) {
      matched = false;
      if (fallbackReason.isEmpty) {
        fallbackReason = 'FLAC unavailable on lossless providers for this song';
      }
    } else if (fx.quality == StreamQuality.hq320 && !hasHq320) {
      matched = false;
      if (fallbackReason.isEmpty) {
        fallbackReason = 'JS 320k unavailable for this song';
      }
    }

    final bundle = TrackQualityBundle(
      trackId: track.id,
      requestedQuality: fx.quality,
      formats: deduped,
      activeFormat: active,
      losslessChecked: losslessChecked,
      hq320Checked: hq320Checked,
      matchedRequested: matched,
      fallbackReason: fallbackReason,
      checkedAtEpochSec: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    );
    _qualityBundles[track.id] = bundle;
    _qualityBundleRevisions[track.id] =
        AudioProviderExtensionsController.providerConfigRevision;
    return bundle;
  }

  /// Called when the user switches the global streaming quality preset.
  /// Clears stale standby prefetch and seamlessly reloads the active online
  /// track at its current playback position using the new quality/provider.
  Future<void> onQualityPresetChanged(StreamQuality quality) async {
    _cancelActiveCrossfade();
    _preparedNext = null;
    _prefetchTimer?.cancel();
    _qualityPreloadTimer?.cancel();
    _prefetchSeq++;
    _inFlightPrefetchTrackId = null;
    _inFlightPrefetchQualityKey = null;
    _inFlightResolvedNext = null;
    _audioCache.cancelInFlight(slot: 'next');
    _updateProtectedCacheIds();

    if (isOfflineMode) return;
    final current = state.currentTrack;
    if (current == null || current.isLocal || current.isLive) return;
    if (!_isDirectResolvable(current)) return;

    _trackFormatOverrides.remove(current.id);
    await _reloadActiveTrackAtCurrentPosition(
      current,
      quality: _effectiveQualityFor(quality),
    );
  }

  /// Pins a specific verified stream from the Quality Picker (for example,
  /// Monochrome FLAC, Tidal Hi-Res, Arcod Qobuz FLAC, Kuwo FLAC, JioSaavn 320k,
  /// or a specific YouTube OPUS/AAC itag) and immediately reloads playback at
  /// the current position.
  Future<void> selectTrackStream(ResolvedAudioStream stream) async {
    final current = state.currentTrack;
    if (current == null || current.isLocal || current.isLive) return;

    _cancelActiveCrossfade();
    _trackFormatOverrides[current.id] = stream;
    _preparedNext = null;
    _prefetchTimer?.cancel();
    _qualityPreloadTimer?.cancel();
    _prefetchSeq++;
    _inFlightPrefetchTrackId = null;
    _inFlightPrefetchQualityKey = null;
    _inFlightResolvedNext = null;
    _audioCache.cancelInFlight(slot: 'next');
    _updateProtectedCacheIds();

    await _reloadActiveTrackAtCurrentPosition(
      current,
      quality: readFx().quality,
      explicitStream: stream,
    );
  }

  /// Removes a per-track pinned stream override and returns to the active
  /// default quality preset.
  Future<void> clearTrackStreamOverride() async {
    final current = state.currentTrack;
    if (current == null) return;
    _trackFormatOverrides.remove(current.id);
    if (current.isLocal || current.isLive || !_isDirectResolvable(current)) {
      return;
    }
    await _reloadActiveTrackAtCurrentPosition(
      current,
      quality: readFx().quality,
    );
  }

  /// Seamlessly aligns `just_audio` to a counterpart Official Music Video's
  /// audio track (when YT Music Video Mode switches from an ATV audio track to
  /// a distinct OMV videoId), or restores the original Song/Lossless stream
  /// when returning to Song mode (`counterpartVideoId == null`).
  Future<void> switchCounterpartVideoAudio(String? counterpartVideoId) async {
    final current = state.currentTrack;
    final cleanTarget = counterpartVideoId?.trim();
    final normalized = (cleanTarget != null &&
            cleanTarget.isNotEmpty &&
            current != null &&
            cleanTarget != current.videoId)
        ? cleanTarget
        : null;

    if (normalized == _activeCounterpartVideoId) return;
    if (current == null || current.isLive || isOfflineMode) {
      _activeCounterpartVideoId = null;
      return;
    }

    if (normalized != null) {
      final cpAudio = await ytMusicClient.resolveAudioStream(
        normalized,
        quality: isCellularDataSaverEnabled
            ? StreamQuality.medium
            : StreamQuality.auto,
      );
      if (!mounted || state.currentTrack?.id != current.id) return;
      if (cpAudio == null || cpAudio.url.isEmpty) return;
      _activeCounterpartVideoId = normalized;
      await _reloadActiveTrackAtCurrentPosition(
        current,
        quality: readFx().quality,
        explicitStream: cpAudio,
      );
    } else {
      _activeCounterpartVideoId = null;
      if (current.isLocal || !_isDirectResolvable(current)) return;
      await _reloadActiveTrackAtCurrentPosition(
        current,
        quality: _effectiveQualityFor(readFx().quality),
      );
    }
  }

  Duration _safeSwitchPosition(Duration livePos, Duration effectiveDur) {
    if (livePos <= Duration.zero) return Duration.zero;
    if (effectiveDur <= Duration.zero) return livePos;
    final maxMs = (effectiveDur.inMilliseconds - 1500)
        .clamp(0, effectiveDur.inMilliseconds);
    final safeMs = livePos.inMilliseconds.clamp(0, maxMs);
    return Duration(milliseconds: safeMs);
  }

  Future<void> _waitForPlayerReady(
    AudioPlayer target, {
    required Duration timeout,
  }) async {
    if (target.processingState == ProcessingState.ready) return;
    try {
      await target.processingStateStream
          .firstWhere(
            (s) => s == ProcessingState.ready || s == ProcessingState.completed,
          )
          .timeout(timeout);
    } catch (_) {}
  }

  /// Pre-buffers [source] onto a muted standby [AudioPlayer] while the active
  /// stream keeps playing uninterrupted, aligns playback position to the live
  /// clock, loudness-matches via ReplayGain, and executes a 200 ms equal-power
  /// micro-crossfade so switching between MP3/AAC/OPUS and FLAC/Hi-Res produces
  /// zero silence gap, zero intro burst, and zero switching pop.
  Future<void> _seamlessCrossfadeQualitySource({
    required MediaTrack track,
    required AudioFxState fx,
    required AudioSource source,
    required int requestId,
    required String targetCacheKey,
    required bool isLocalFile,
    required bool isCacheable,
    required String sourceLabel,
    required Duration durationHint,
    ResolvedAudioStream? stream,
    String? fallbackNotice,
  }) async {
    final incomingPlayer = _standbyPlayer ??
        AudioPlayer(
          useProxyForRequestHeaders: false,
          audioLoadConfiguration: _buildResilientLoadConfig(),
        );
    if (identical(_standbyPlayer, incomingPlayer)) {
      _standbyPlayer = null;
    }
    _inFlightQualitySwitchPlayer = incomingPlayer;

    try {
      try {
        await incomingPlayer.setVolume(0.0);
        await incomingPlayer.pause();
      } catch (_) {}
      if (requestId != _playRequestSeq || !mounted) {
        _cancelInFlightQualitySwitchPlayer();
        return;
      }

      // Match active speed & pitch on incoming player before decoding begins
      final isLive = track.isLive;
      final bypassAll = isLive || fx.masterBypass || _bitPerfectEnabled;
      final fxBypassed = bypassAll || !fx.soundLabFxEnabled;
      final targetSpeed = fxBypassed ? 1.0 : fx.speed.clamp(0.25, 2.50);
      final targetPitch = fxBypassed ? 1.0 : fx.pitch.clamp(0.5, 2.0);
      try {
        await _applyPlayerRate(incomingPlayer, targetSpeed, targetPitch);
      } catch (_) {}
      if (requestId != _playRequestSeq || !mounted) {
        _cancelInFlightQualitySwitchPlayer();
        return;
      }

      final initialPos =
          _safeSwitchPosition(_positionNotifier.value, durationHint);
      final loadedDuration = await incomingPlayer
          .setAudioSource(
            source,
            presetTrackId: track.id,
            initialPosition: initialPos > Duration.zero ? initialPos : null,
            preload: true,
          )
          .timeout(_sourceLoadTimeout);
      if (requestId != _playRequestSeq || !mounted) {
        _cancelInFlightQualitySwitchPlayer();
        return;
      }

      await _waitForPlayerReady(
        incomingPlayer,
        timeout: const Duration(seconds: 4),
      );
      if (requestId != _playRequestSeq || !mounted) {
        _cancelInFlightQualitySwitchPlayer();
        return;
      }

      final effectiveDur =
          (loadedDuration != null && loadedDuration > Duration.zero)
              ? loadedDuration
              : durationHint;

      // Precision time-alignment pass: while the new FLAC/MP3 stream was
      // buffering, the old player kept playing forward smoothly. Re-sync the
      // muted incoming player right before handoff (+55ms compensates for
      // ExoPlayer play-start pipeline wake latency).
      final liveNow = _player.position > Duration.zero
          ? _player.position
          : _positionNotifier.value;
      final alignedTarget = _safeSwitchPosition(
        liveNow + const Duration(milliseconds: 55),
        effectiveDur,
      );
      if (alignedTarget > Duration.zero &&
          (alignedTarget - incomingPlayer.position).inMilliseconds.abs() > 90) {
        try {
          await incomingPlayer.seek(alignedTarget);
          await _waitForPlayerReady(
            incomingPlayer,
            timeout: const Duration(seconds: 3),
          );
        } catch (_) {}
        if (requestId != _playRequestSeq || !mounted) {
          _cancelInFlightQualitySwitchPlayer();
          return;
        }
      }

      final outBaseVol = _computeEffectiveVolumes().dacVolume;
      final incomingRg = await _refreshActiveReplayGain(track, stream: stream);
      if (requestId != _playRequestSeq || !mounted) {
        _cancelInFlightQualitySwitchPlayer();
        return;
      }
      final inBaseVol =
          _computeEffectiveVolumes(replayGainOverride: incomingRg).dacVolume;

      // Handoff ownership: bind streams to incomingPlayer and micro-crossfade
      _inFlightQualitySwitchPlayer = null;
      final oldPlayer = _player;
      _fadingOutPlayer = oldPlayer;
      _player = incomingPlayer;
      _isCrossfading = true;
      _bindPlayerStreams();

      _isPlayingCurrentFromLocalFile = isLocalFile;
      _isCurrentTrackCacheable = isCacheable;
      _activeCacheKey = targetCacheKey;
      _updateProtectedCacheIds();

      try {
        await oldPlayer.setLoopMode(LoopMode.off);
      } catch (_) {}
      await _syncPlayerLoopMode();
      await applySoundLabFx(fx);
      if (requestId != _playRequestSeq || !mounted) {
        _cancelActiveCrossfade();
        return;
      }

      state = state.copyWith(
        isBuffering: false,
        isSwitchingQuality: false,
        duration: effectiveDur,
        activeStream: stream,
        activeStreamSource: sourceLabel,
        qualityFallbackNotice: fallbackNotice,
        clearQualityFallback: fallbackNotice == null,
        clearError: true,
      );
      _syncMediaSession(
        syncTrack: true,
        positionOverride: incomingPlayer.position,
      );

      if (isCacheable && stream != null) {
        _scheduleCurrentTrackDiskCache(
          track: track,
          qualityKey: targetCacheKey,
          url: stream.url,
          headers: stream.headers,
          mimeType: stream.mimeType,
          sourceLabel: stream.telemetrySourceLabel,
          durationSec: effectiveDur.inSeconds > 0
              ? effectiveDur.inSeconds
              : track.durationSec,
          stream: stream,
        );
      }

      try {
        await incomingPlayer.setVolume(0.0);
      } catch (_) {}
      if (requestId != _playRequestSeq || !mounted) return;
      unawaited(
        incomingPlayer.play().catchError((_) {
          if (requestId == _playRequestSeq) {
            _keepForegroundDuringTransition = false;
            _syncMediaSession();
          }
        }),
      );

      // Let the incoming decoder & AudioTrack flush their first silent frame
      // before opening gain, preventing codec-open transients on format change.
      await Future<void>.delayed(const Duration(milliseconds: 25));
      if (!mounted || requestId != _playRequestSeq || !_isCrossfading) return;

      const fadeTotalMs = 200;
      final sw = Stopwatch()..start();
      _crossfadeTimer?.cancel();
      _crossfadeTimer = Timer.periodic(const Duration(milliseconds: 16), (t) {
        if (!mounted || requestId != _playRequestSeq || !_isCrossfading) {
          t.cancel();
          return;
        }
        final progress = (sw.elapsedMilliseconds / fadeTotalMs).clamp(0.0, 1.0);
        final gains = CrossfadeMath.equalPowerGains(progress);
        unawaited(
          oldPlayer
              .setVolume((outBaseVol * gains.outgoing).clamp(0.0, 1.0))
              .catchError((_) {}),
        );
        unawaited(
          incomingPlayer
              .setVolume((inBaseVol * gains.incoming).clamp(0.0, 1.0))
              .catchError((_) {}),
        );
        if (progress >= 1.0) {
          t.cancel();
          _crossfadeTimer = null;
          _isCrossfading = false;
          _fadingOutPlayer = null;
          unawaited(
            oldPlayer.stop().catchError((_) {}).whenComplete(() {
              if (!mounted) {
                oldPlayer.dispose();
              } else if (_standbyPlayer == null) {
                _standbyPlayer = oldPlayer;
                _scheduleNextTrackPrefetch();
              } else if (!identical(_standbyPlayer, oldPlayer)) {
                oldPlayer.dispose();
              }
            }),
          );
          unawaited(_applyEffectivePlayerVolume());
        }
      });
    } catch (e) {
      if (identical(_inFlightQualitySwitchPlayer, incomingPlayer)) {
        _inFlightQualitySwitchPlayer = null;
      }
      unawaited(
        incomingPlayer.stop().catchError((_) {}).whenComplete(() {
          if (!mounted) {
            incomingPlayer.dispose();
          } else if (_standbyPlayer == null) {
            _standbyPlayer = incomingPlayer;
          } else if (!identical(_standbyPlayer, incomingPlayer)) {
            incomingPlayer.dispose();
          }
        }),
      );
      rethrow;
    }
  }

  /// Single-player clickless reload used when playback is paused or when
  /// Bit-Perfect exclusive DAC mode prevents running two simultaneous sinks.
  Future<void> _singlePlayerSmoothQualityReload({
    required MediaTrack track,
    required AudioFxState fx,
    required AudioSource source,
    required int requestId,
    required bool wasPlaying,
    required String targetCacheKey,
    required bool isLocalFile,
    required bool isCacheable,
    required String sourceLabel,
    required Duration durationHint,
    ResolvedAudioStream? stream,
    String? fallbackNotice,
  }) async {
    final outVol = _computeEffectiveVolumes().dacVolume;
    if (wasPlaying && outVol > 0.005) {
      await _fadePlayerVolume(
        _player,
        from: outVol,
        to: 0.0,
        duration: const Duration(milliseconds: 80),
        requestId: requestId,
      );
      if (requestId != _playRequestSeq || !mounted) return;
      try {
        await _player.pause();
      } catch (_) {}
    } else {
      try {
        await _player.setVolume(0.0);
      } catch (_) {}
    }
    if (requestId != _playRequestSeq || !mounted) return;

    final livePos = _player.position > Duration.zero
        ? _player.position
        : _positionNotifier.value;
    final initialPos = _safeSwitchPosition(livePos, durationHint);
    final loadedDuration = await _player
        .setAudioSource(
          source,
          presetTrackId: track.id,
          initialPosition: initialPos > Duration.zero ? initialPos : null,
          preload: true,
        )
        .timeout(_sourceLoadTimeout);
    if (requestId != _playRequestSeq || !mounted) return;

    _isPlayingCurrentFromLocalFile = isLocalFile;
    _isCurrentTrackCacheable = isCacheable;
    _activeCacheKey = targetCacheKey;
    _updateProtectedCacheIds();

    final effectiveDur =
        (loadedDuration != null && loadedDuration > Duration.zero)
            ? loadedDuration
            : durationHint;
    final incomingRg = await _refreshActiveReplayGain(track, stream: stream);
    if (requestId != _playRequestSeq || !mounted) return;
    final inVol =
        _computeEffectiveVolumes(replayGainOverride: incomingRg).dacVolume;

    await applySoundLabFx(fx);
    if (requestId != _playRequestSeq || !mounted) return;

    state = state.copyWith(
      isBuffering: false,
      isSwitchingQuality: false,
      duration: effectiveDur,
      activeStream: stream,
      activeStreamSource: sourceLabel,
      qualityFallbackNotice: fallbackNotice,
      clearQualityFallback: fallbackNotice == null,
      clearError: true,
    );
    await _syncPlayerLoopMode();

    if (isCacheable && stream != null) {
      _scheduleCurrentTrackDiskCache(
        track: track,
        qualityKey: targetCacheKey,
        url: stream.url,
        headers: stream.headers,
        mimeType: stream.mimeType,
        sourceLabel: stream.telemetrySourceLabel,
        durationSec: effectiveDur.inSeconds > 0
            ? effectiveDur.inSeconds
            : track.durationSec,
        stream: stream,
      );
    }

    if (wasPlaying) {
      _syncMediaSession(syncTrack: true, positionOverride: initialPos);
      try {
        await _player.setVolume(0.0);
      } catch (_) {}
      if (requestId != _playRequestSeq || !mounted) return;
      unawaited(
        _player.play().catchError((_) {
          if (requestId == _playRequestSeq) {
            _keepForegroundDuringTransition = false;
            _syncMediaSession();
          }
        }),
      );
      await Future<void>.delayed(const Duration(milliseconds: 25));
      if (requestId == _playRequestSeq && mounted) {
        await _fadePlayerVolume(
          _player,
          from: 0.0,
          to: inVol,
          duration: const Duration(milliseconds: 120),
          requestId: requestId,
        );
      }
    } else {
      _keepForegroundDuringTransition = false;
      await _applyEffectivePlayerVolume();
      _syncMediaSession(syncTrack: true, positionOverride: initialPos);
    }
    _scheduleNextTrackPrefetch();
  }

  Future<void> _reloadActiveTrackAtCurrentPosition(
    MediaTrack track, {
    required StreamQuality quality,
    ResolvedAudioStream? explicitStream,
  }) async {
    if (kIsWeb || _boomBoxPowerOff) return;
    _cancelInFlightQualitySwitchPlayer();
    final requestId = ++_playRequestSeq;
    final wasPlaying = state.isPlaying;
    final useDualCrossfade = wasPlaying && !_bitPerfectEnabled;
    final fx = readFx();
    _keepForegroundDuringTransition = wasPlaying;

    // Keep current playback uninterrupted (no buffering spinner flash) while
    // dual-player quality crossfade resolves and pre-buffers the new stream.
    state = state.copyWith(
      isSwitchingQuality: true,
      isBuffering: !useDualCrossfade,
      clearError: true,
    );
    _syncMediaSession();

    try {
      final List<ResolvedAudioStream> candidates;
      String? fallbackNotice;

      if (explicitStream != null && explicitStream.url.isNotEmpty) {
        candidates = [explicitStream];
      } else {
        final resolved = await _resolveDirectStreams(
          track,
          fx: fx.copyWith(quality: quality),
        );
        if (requestId != _playRequestSeq || !mounted) return;
        candidates = resolved.candidates;
        fallbackNotice = resolved.fallbackNotice;
      }

      final targetCacheKey = _qualityCacheKeyFor(track, quality);
      final cachedForQuality = _audioCache.getCachedEntry(targetCacheKey);
      if (cachedForQuality != null && explicitStream == null) {
        try {
          final fileSource = AudioSource.file(cachedForQuality.filePath);
          final cachedLabel = '${cachedForQuality.sourceLabel} · CACHED';
          if (useDualCrossfade) {
            await _seamlessCrossfadeQualitySource(
              track: track,
              fx: fx,
              source: fileSource,
              requestId: requestId,
              targetCacheKey: targetCacheKey,
              isLocalFile: true,
              isCacheable: true,
              sourceLabel: cachedLabel,
              durationHint: state.duration,
              fallbackNotice: fallbackNotice,
            );
          } else {
            await _singlePlayerSmoothQualityReload(
              track: track,
              fx: fx,
              source: fileSource,
              requestId: requestId,
              wasPlaying: wasPlaying,
              targetCacheKey: targetCacheKey,
              isLocalFile: true,
              isCacheable: true,
              sourceLabel: cachedLabel,
              durationHint: state.duration,
              fallbackNotice: fallbackNotice,
            );
          }
          return;
        } catch (_) {}
      }

      Object? lastErr;
      for (final candidate in candidates) {
        if (requestId != _playRequestSeq || !mounted) return;
        if (candidate.url.isEmpty) continue;
        try {
          final candIsHls = _isHlsStream(candidate);
          final candIsDash = _isDashStream(candidate);
          final source = buildRemoteAudioSource(
            uri: Uri.parse(candidate.url),
            headers: candidate.headers,
            isHls: candIsHls,
            isDash: candIsDash,
          );
          final cacheable = !candIsHls &&
              !candIsDash &&
              !track.isLive &&
              _audioCache.isSupported;
          final durHint = candidate.durationSec > 0
              ? Duration(seconds: candidate.durationSec)
              : state.duration;
          if (useDualCrossfade) {
            await _seamlessCrossfadeQualitySource(
              track: track,
              fx: fx,
              source: source,
              requestId: requestId,
              targetCacheKey: targetCacheKey,
              isLocalFile: false,
              isCacheable: cacheable,
              sourceLabel: candidate.telemetrySourceLabel,
              durationHint: durHint,
              stream: candidate,
              fallbackNotice: fallbackNotice,
            );
          } else {
            await _singlePlayerSmoothQualityReload(
              track: track,
              fx: fx,
              source: source,
              requestId: requestId,
              wasPlaying: wasPlaying,
              targetCacheKey: targetCacheKey,
              isLocalFile: false,
              isCacheable: cacheable,
              sourceLabel: candidate.telemetrySourceLabel,
              durationHint: durHint,
              stream: candidate,
              fallbackNotice: fallbackNotice,
            );
          }
          return;
        } catch (e) {
          lastErr = e;
        }
      }

      if (requestId != _playRequestSeq || !mounted) return;
      _keepForegroundDuringTransition = false;
      state = state.copyWith(
        isBuffering: false,
        isSwitchingQuality: false,
        errorMessage: lastErr != null
            ? 'Could not switch stream quality: $lastErr'
            : 'No playable stream found for selected quality.',
      );
      _syncMediaSession();
    } catch (e) {
      if (requestId != _playRequestSeq || !mounted) return;
      _keepForegroundDuringTransition = false;
      state = state.copyWith(
        isBuffering: false,
        isSwitchingQuality: false,
        errorMessage: 'Stream quality switch failed: $e',
      );
      _syncMediaSession();
    }
  }

  Future<void> playFixedQueue(String id, List<MediaTrack> tracks) {
    if (id.isEmpty || tracks.isEmpty) return Future.value();
    return _playTrack(
      tracks.first,
      queue: List.unmodifiable(tracks),
      fixedQueueId: id,
    );
  }

  Future<void> playTrack(
    MediaTrack track, {
    List<MediaTrack>? queue,
    bool isManualPlay = true,
  }) =>
      _playTrack(track, queue: queue, isManualPlay: isManualPlay);

  /// The listener explicitly chose a streaming version over a saved copy.
  /// Keep the normal download preference for all subsequent plays.
  Future<void> playStreamVersion(MediaTrack track) {
    if (track.isLocal || isOfflineMode || lookupDownloadedFilePath == null) {
      return playTrack(track, queue: [track]);
    }
    return _playTrack(track, queue: [track], bypassDownload: true);
  }

  Future<void> _playTrack(
    MediaTrack track, {
    List<MediaTrack>? queue,
    bool isManualPlay = true,
    bool bypassDownload = false,
    bool resumeSession = false,
    String fixedQueueId = '',
  }) async {
    if (_boomBoxPowerOff) return;
    final sessionEpoch = sessions._epoch;
    await _audioCache.ensureHydrated();
    if (_boomBoxPowerOff || !mounted || sessionEpoch != sessions._epoch) return;
    final offline = isOfflineMode;
    final downloadedPath = track.isLocal || (bypassDownload && !offline)
        ? null
        : lookupDownloadedFilePath?.call(track);
    final hasOfflineFile =
        track.isLocal || (downloadedPath != null && downloadedPath.isNotEmpty);
    final fxPrecheck = readFx();
    final precheckQualityKey = track.isLocal
        ? 'local'
        : _qualityCacheKeyFor(track, fxPrecheck.quality);
    final hasCachedDiskCopy = !hasOfflineFile &&
        (_audioCache.getCachedEntry(precheckQualityKey) != null ||
            _audioCache.getAnyCachedEntryForPrefix('${track.id}__') != null);
    if (offline && !hasOfflineFile && !hasCachedDiskCopy) {
      _keepForegroundDuringTransition = false;
      state = state.copyWith(
        isBuffering: false,
        errorMessage:
            'Offline Mode is on. Online streaming is disabled — play a local library track or turn off Offline Mode.',
      );
      _syncMediaSession();
      return;
    }

    if (track.provider == TrackProvider.local && !track.isLocal) {
      _keepForegroundDuringTransition = false;
      state = state.copyWith(
        isBuffering: false,
        errorMessage: 'Local audio file is unavailable on this device.',
      );
      _syncMediaSession();
      return;
    }

    final config = readConfig();
    final fx = readFx();
    final String? verifiedLocalPath;
    if (hasOfflineFile) {
      final localPath = track.isLocal ? track.localFilePath : downloadedPath!;
      final isDownloadedYtm = !track.isLocal;
      if (kIsWeb) {
        _keepForegroundDuringTransition = false;
        state = state.copyWith(
          isBuffering: false,
          errorMessage:
              'Local file playback requires Android, iOS, or Desktop.',
        );
        _syncMediaSession();
        return;
      }
      final preSeq = _playRequestSeq;
      final exists =
          localPath.startsWith('content://') || await File(localPath).exists();
      if (preSeq != _playRequestSeq || !mounted) return;
      if (!exists) {
        _keepForegroundDuringTransition = false;
        state = state.copyWith(
          isBuffering: false,
          errorMessage: isDownloadedYtm
              ? 'Downloaded audio file no longer exists on device.'
              : 'Local audio file no longer exists on device.',
        );
        _syncMediaSession();
        return;
      }
      verifiedLocalPath = localPath;
    } else {
      verifiedLocalPath = null;
      final canResolveDirect = _isDirectResolvable(track);
      final fallbackUrl = track.resolvePlaybackUrl(
        config.apiBaseUrl,
        quality: fx.quality.apiValue,
      );
      if (!canResolveDirect && fallbackUrl.isEmpty) {
        _keepForegroundDuringTransition = false;
        state = state.copyWith(
          isBuffering: false,
          errorMessage: 'No playable stream source found for this track.',
        );
        _syncMediaSession();
        return;
      }
    }

    _cancelActiveCrossfade();
    final previousTrack = state.currentTrack;
    if (previousTrack != null &&
        !previousTrack.isLive &&
        previousTrack.id != track.id) {
      final listenedSec = _positionNotifier.value.inSeconds;
      final knownDurSec = state.duration.inSeconds > 0
          ? state.duration.inSeconds
          : previousTrack.durationSec;
      onTrackPlaybackEnded?.call(previousTrack, listenedSec, knownDurSec);
    }
    final isNewExplicitQueue =
        queue != null && queue.isNotEmpty && !identical(queue, state.queue);
    final leavingFixedQueue = state.fixedQueueId.isNotEmpty &&
        queue == null && !state.queue.any((t) => t.id == track.id);
    if (isNewExplicitQueue && isManualPlay) sessions._newQueue();
    if (!resumeSession) _pendingPosition = null;
    _streamVersion = bypassDownload;
    if (isNewExplicitQueue || leavingFixedQueue) {
      if (fixedQueueId.isNotEmpty || state.fixedQueueId.isNotEmpty) {
        state = state.copyWith(
          fixedQueueId: fixedQueueId,
          isShuffled: fixedQueueId.isEmpty ? null : false,
        );
        if (fixedQueueId.isNotEmpty) setRepeatMode(PlaybackRepeatMode.off);
      }
      _autoAddedIds.clear();
      _relatedSource = const [];
      _activeRadioContinuationToken = '';
      _activeRadioPlaylistId = '';
      _activeRadioSeedVideoId = '';
    }
    final requestId = ++_playRequestSeq;
    if (isManualPlay &&
        !track.isLive &&
        track.provider != TrackProvider.radio) {
      state = state.copyWith(manualPlaySeq: state.manualPlaySeq + 1);
    }
    _activeCounterpartVideoId = null;
    _activeReplayGain = ReplayGainInfo.empty;
    _recordRecentTrack(track);
    if (!track.isLive) {
      unawaited(_persistLastPlayedTrack(track));
    }
    final rawQueue = leavingFixedQueue
        ? [track]
        : queue != null && queue.isNotEmpty
            ? queue
            : (state.queue.isNotEmpty ? state.queue : [track]);
    final filteredQueue = offline
        ? rawQueue.where(_isOfflinePlayable).toList(growable: false)
        : rawQueue;
    var activeQueue = filteredQueue;
    if (isNewExplicitQueue &&
        fixedQueueId.isEmpty &&
        filteredQueue.length >= 3 &&
        (readAutoShuffleQueue?.call() ?? false)) {
      final rest = filteredQueue.where((t) => t.id != track.id).toList()
        ..shuffle();
      activeQueue = <MediaTrack>[track, ...rest];
      state = state.copyWith(isShuffled: true);
    }
    final occurrence = activeQueue.indexOf(track);
    final index = occurrence >= 0
        ? occurrence
        : activeQueue.indexWhere((t) => t.id == track.id);
    final enrichedTrack = _withKnownDuration(track);
    final rawResolvedQueue =
        index >= 0 ? activeQueue : [enrichedTrack, ...activeQueue];
    final resolvedQueue = List<MediaTrack>.generate(
      rawResolvedQueue.length,
      (i) => _withKnownDuration(rawResolvedQueue[i]),
      growable: false,
    );
    final resolvedIndex = index >= 0 ? index : 0;

    if (isNewExplicitQueue) {
      _originalQueue = List<MediaTrack>.unmodifiable(filteredQueue);
    } else if (!state.isShuffled) {
      _originalQueue = List<MediaTrack>.unmodifiable(resolvedQueue);
    } else if (_originalQueue.isEmpty) {
      _originalQueue = List<MediaTrack>.unmodifiable(resolvedQueue);
    }

    final dspBoost = state.playerVolume > 1.0 ? state.playerVolume : 1.0;
    unawaited(_soundLabDsp.clearBuffers());
    unawaited(
      _soundLabDsp.updateParams(
        fx,
        isLiveTrack: track.isLive,
        volumeBoost: dspBoost,
        masterVolumeDb: _currentMasterVolumeDb(),
        softwareMasterVolume: false,
      ),
    );

    // Clear any in-flight online resolution flag before switching tracks so a
    // local file never inherits a stuck buffering indicator.
    _isResolvingStream = false;

    // Request Android 13+ notification permission non-blockingly so the media
    // notification & lock-screen player are never suppressed by the OS.
    final handler = _audioHandler;
    if (handler != null) {
      unawaited(handler.ensureAndroidNotificationPermission());
    }

    // Preserve Android foreground service across track transitions (e.g.
    // auto-next or lock-screen skip) so the notification never drops or hits
    // Android 12+ background FGS start restrictions while the screen is locked.
    final wasActivePlayback = _player.playing ||
        state.isPlaying ||
        (_audioHandler?.playbackState.valueOrNull?.playing ?? false);
    _keepForegroundDuringTransition = wasActivePlayback;

    // Fast Path 1: Instant zero-load swap if the standby player already
    // pre-cached and pre-buffered this exact track at the active quality!
    final activeQualityKey =
        track.isLocal ? 'local' : _qualityCacheKeyFor(track, fx.quality);
    final prepared = _preparedNext;
    final standby = _standbyPlayer;
    if (prepared != null &&
        standby != null &&
        prepared.trackId == track.id &&
        prepared.qualityKey == activeQualityKey) {
      _preparedNext = null;
      _prefetchTimer?.cancel();
      _prefetchSeq++;
      _inFlightPrefetchTrackId = null;
      _inFlightPrefetchQualityKey = null;
      _inFlightResolvedNext = null;
      _isEmergencyBufferingStandby = false;
      _audioCache.cancelInFlight(slot: 'next');
      _activeCacheKey = activeQualityKey;
      _isPlayingCurrentFromLocalFile = prepared.isLocalFile;
      _isCurrentTrackCacheable = !track.isLive &&
          _audioCache.isSupported &&
          activeQualityKey != 'local';
      _updateProtectedCacheIds();

      final oldPlayer = _player;
      _player = standby;
      _standbyPlayer = oldPlayer;
      _bindPlayerStreams();

      // Stop the previous player cleanly BEFORE starting the standby player so
      // oldPlayer teardown never races with or cuts off the new track's audio.
      try {
        await oldPlayer.setLoopMode(LoopMode.off);
      } catch (_) {}
      try {
        await oldPlayer.stop();
      } catch (_) {}
      if (requestId != _playRequestSeq || !mounted) return;

      final nextDuration = prepared.duration ??
          (track.durationSec > 0 ? Duration(seconds: track.durationSec) : null);

      state = state.copyWith(
        currentTrack: track,
        queue: resolvedQueue,
        queueIndex: resolvedIndex,
        isBuffering: false,
        isPlaying: true,
        position: Duration.zero,
        duration: nextDuration ?? Duration.zero,
        activeStreamSource: prepared.sourceLabel,
        activeStream: prepared.stream,
        clearActiveStream: prepared.stream == null,
        clearQualityFallback: true,
        clearError: true,
        clearPrefetched: true,
      );

      await applySoundLabFx(fx);
      if (requestId != _playRequestSeq || !mounted) return;

      final nextQueueTrack = peekUpcomingTrack(
        state,
        recentTrackIds: _recentPlayedIds.toSet(),
        offlineMode: offline,
      );
      onTrackStarted?.call(track, nextQueueTrack);
      unawaited(loadRelatedForTrack(track));
      unawaited(resolveMissingQueueDurations());
      _scheduleQualityStreamsPreload(track);
      _scheduleNextTrackPrefetch();
      _syncMediaSession(
        syncTrack: true,
        syncQueue: true,
        positionOverride: Duration.zero,
      );

      await _startPlayerWithAudioFocus(requestId);
      return;
    }

    // Fast Path 2: If this online track is already cached on disk for the
    // active quality preset (or any cached quality when offline), play straight
    // from disk with zero network traffic!
    final diskCached = !hasOfflineFile
        ? (_audioCache.getCachedEntry(activeQualityKey) ??
            (offline
                ? _audioCache.getAnyCachedEntryForPrefix('${track.id}__')
                : null))
        : null;
    if (diskCached != null) {
      _activeCacheKey = diskCached.trackId;
      _isPlayingCurrentFromLocalFile = true;
      _isCurrentTrackCacheable = true;
      _updateProtectedCacheIds();
      state = state.copyWith(
        currentTrack: track,
        queue: resolvedQueue,
        queueIndex: resolvedIndex,
        isBuffering: false,
        isPlaying: false,
        position: Duration.zero,
        duration: Duration(
          seconds: track.durationSec > 0
              ? track.durationSec
              : diskCached.durationSec,
        ),
        clearError: true,
        clearSource: true,
        clearPrefetched: true,
      );
      _syncMediaSession(
        syncTrack: true,
        syncQueue: true,
        positionOverride: Duration.zero,
      );
      unawaited(loadRelatedForTrack(track));
      try {
        // Stop prior playback first so `_player.playing` resets to false before
        // loading the cached file (prevents silent no-op play() after completed).
        try {
          await _player.stop();
        } catch (_) {}
        if (requestId != _playRequestSeq || !mounted) return;
        final loadedDuration = await _player.setAudioSource(
          AudioSource.file(diskCached.filePath),
          presetTrackId: track.id,
        );
        if (requestId != _playRequestSeq || !mounted) return;
        await applySoundLabFx(fx);
        if (requestId != _playRequestSeq || !mounted) return;
        final cachedFlac = await verifyLocalFlacStream(
          trackId: track.id,
          filePath: diskCached.filePath,
          fallbackDurationSec: track.durationSec > 0
              ? track.durationSec
              : diskCached.durationSec,
        );
        if (requestId != _playRequestSeq || !mounted) return;
        state = state.copyWith(
          isBuffering: false,
          duration: (loadedDuration != null && loadedDuration > Duration.zero)
              ? loadedDuration
              : null,
          activeStreamSource: '${diskCached.sourceLabel} · CACHED',
          activeStream: cachedFlac,
          clearActiveStream: cachedFlac == null,
          clearError: true,
        );
        final nextQueueTrack = peekUpcomingTrack(
          state,
          recentTrackIds: _recentPlayedIds.toSet(),
          offlineMode: offline,
        );
        onTrackStarted?.call(track, nextQueueTrack);
        _scheduleQualityStreamsPreload(track);
        _scheduleNextTrackPrefetch();
        _syncMediaSession(
          syncTrack: true,
          positionOverride: Duration.zero,
        );
        await _startPlayerWithAudioFocus(requestId);
        return;
      } catch (_) {
        // Fall through to normal online resolution if cached file failed to decode.
      }
    }

    _activeCacheKey = null;
    _isPlayingCurrentFromLocalFile = hasOfflineFile;
    _isCurrentTrackCacheable = false;
    _updateProtectedCacheIds();
    state = state.copyWith(
      currentTrack: track,
      queue: resolvedQueue,
      queueIndex: resolvedIndex,
      isBuffering: !hasOfflineFile,
      isPlaying: false,
      position: Duration.zero,
      duration: Duration(seconds: track.durationSec),
      clearError: true,
      clearSource: true,
      clearPrefetched: true,
    );
    _syncMediaSession(
      syncTrack: true,
      syncQueue: true,
      positionOverride: Duration.zero,
    );
    unawaited(loadRelatedForTrack(track));
    unawaited(resolveMissingQueueDurations());

    // 1. Native local or permanently downloaded file playback (works 100% offline)
    if (hasOfflineFile && verifiedLocalPath != null) {
      final localPath = verifiedLocalPath;
      final isDownloadedYtm = !track.isLocal;
      try {
        try {
          await _player.stop();
        } catch (_) {}
        if (requestId != _playRequestSeq || !mounted) return;
        final verifiedFlac = await verifyLocalFlacStream(
          trackId: track.id,
          filePath: localPath,
          fallbackDurationSec: track.durationSec,
        );
        if (requestId != _playRequestSeq || !mounted) return;
        final loadedDuration = await _player.setAudioSource(
          buildLocalAudioSourceForTrack(track, localPath),
          presetTrackId: track.id,
        );
        if (requestId != _playRequestSeq) return;
        await applySoundLabFx(fx);
        if (requestId == _playRequestSeq) {
          state = state.copyWith(
            isBuffering: false,
            duration: (loadedDuration != null && loadedDuration > Duration.zero)
                ? loadedDuration
                : null,
            activeStreamSource: verifiedFlac != null
                ? verifiedFlac.specSummary
                : isDownloadedYtm
                    ? 'DOWNLOADED · OFFLINE'
                    : (track.isLosslessAvailable
                        ? 'LOCAL LOSSLESS'
                        : 'LOCAL FILE'),
            activeStream: verifiedFlac,
            clearActiveStream: verifiedFlac == null,
            clearError: true,
          );
          final nextQueueTrack = peekUpcomingTrack(
            state,
            recentTrackIds: _recentPlayedIds.toSet(),
            offlineMode: offline,
          );
          onTrackStarted?.call(track, nextQueueTrack);
          _scheduleNextTrackPrefetch();
          _syncMediaSession(
            syncTrack: true,
            positionOverride: Duration.zero,
          );
        }
        await _startPlayerWithAudioFocus(
          requestId,
          failurePrefix: 'Could not play local file',
        );
      } catch (e) {
        if (requestId != _playRequestSeq) return;
        try {
          await _player.stop();
        } catch (_) {}
        _keepForegroundDuringTransition = false;
        state = state.copyWith(
          isBuffering: false,
          isPlaying: false,
          errorMessage: 'Could not play local file: $e',
        );
        _syncMediaSession();
      }
      return;
    }

    // 2. Online direct stream (YouTube Music / SoundCloud) or fallback URL
    final canResolveDirect = _isDirectResolvable(track);
    final fallbackUrl = track.resolvePlaybackUrl(
      config.apiBaseUrl,
      quality: fx.quality.apiValue,
    );

    if (!canResolveDirect && fallbackUrl.isEmpty) {
      try {
        await _player.stop();
      } catch (_) {}
      _keepForegroundDuringTransition = false;
      state = state.copyWith(
        isBuffering: false,
        isPlaying: false,
        errorMessage: 'No playable stream source found for this track.',
      );
      _syncMediaSession();
      return;
    }

    // Stop any previous playback cleanly while kicking off direct stream
    // resolution immediately in parallel so track switching feels instant.
    _isResolvingStream = true;
    _syncMediaSession(positionOverride: Duration.zero);
    final Future<_DirectResolutionResult>? preStartedDirect =
        (canResolveDirect && !kIsWeb)
            ? _resolveDirectStreams(track, fx: fx)
            : null;
    try {
      await _player.stop();
    } catch (_) {}
    if (requestId != _playRequestSeq) return;

    try {
      final fallbackHeaders = <String, String>{
        if (config.apiKey.isNotEmpty) 'X-API-Key': config.apiKey,
        if (config.deviceUid.isNotEmpty) 'X-Aether-UID': config.deviceUid,
      };

      Future<void> loadAndStart({
        required String url,
        required Map<String, String> hdrs,
        required bool isHls,
        bool isDash = false,
        required String? sourceLabel,
        ResolvedAudioStream? stream,
        String? fallbackNotice,
        int resolvedDurationSec = 0,
        Duration timeout = _sourceLoadTimeout,
      }) async {
        final source = buildRemoteAudioSource(
          uri: Uri.parse(url),
          headers: hdrs,
          isHls: isHls,
          isDash: isDash,
        );
        final loadedDuration = await _player
            .setAudioSource(source, presetTrackId: track.id)
            .timeout(timeout);
        if (requestId != _playRequestSeq) return;
        _isPlayingCurrentFromLocalFile = false;
        _isCurrentTrackCacheable =
            !isHls && !isDash && !track.isLive && _audioCache.isSupported;
        _activeCacheKey = activeQualityKey;
        _updateProtectedCacheIds();
        await applySoundLabFx(fx);
        if (requestId != _playRequestSeq) return;

        final nextDuration =
            (loadedDuration != null && loadedDuration > Duration.zero)
                ? loadedDuration
                : (track.durationSec <= 0 && resolvedDurationSec > 0
                    ? Duration(seconds: resolvedDurationSec)
                    : null);
        _isResolvingStream = false;
        state = state.copyWith(
          isBuffering: false,
          isSwitchingQuality: false,
          duration: nextDuration,
          activeStreamSource: sourceLabel,
          activeStream: stream,
          clearActiveStream: stream == null,
          qualityFallbackNotice: fallbackNotice,
          clearQualityFallback: fallbackNotice == null,
          clearError: true,
        );

        final nextQueueTrack = peekUpcomingTrack(
          state,
          recentTrackIds: _recentPlayedIds.toSet(),
          offlineMode: offline,
        );
        onTrackStarted?.call(track, nextQueueTrack);
        _scheduleQualityStreamsPreload(track);
        if (_isCurrentTrackCacheable) {
          _scheduleCurrentTrackDiskCache(
            track: track,
            qualityKey: activeQualityKey,
            url: url,
            headers: hdrs,
            mimeType: stream?.mimeType ?? '',
            sourceLabel: sourceLabel ?? track.provider.badgeLabel,
            durationSec: (nextDuration?.inSeconds ?? 0) > 0
                ? nextDuration!.inSeconds
                : (resolvedDurationSec > 0
                    ? resolvedDurationSec
                    : track.durationSec),
            stream: stream,
          );
        }
        _scheduleNextTrackPrefetch();
        _syncMediaSession(
          syncTrack: true,
          positionOverride: Duration.zero,
        );

        // Do NOT await _player.play(): in just_audio, play()'s Future only
        // completes when playback pauses, stops, or finishes.
        await _startPlayerWithAudioFocus(requestId);
      }

      if (canResolveDirect && !kIsWeb) {
        Object? lastError;

        Future<bool> tryCandidates(
          List<ResolvedAudioStream> candidates, {
          String? fallbackNotice,
        }) async {
          for (final candidate in candidates) {
            if (requestId != _playRequestSeq) return true;
            if (candidate.url.isEmpty) continue;
            try {
              await loadAndStart(
                url: candidate.url,
                hdrs: candidate.headers,
                isHls: _isHlsStream(candidate),
                isDash: _isDashStream(candidate),
                sourceLabel: candidate.telemetrySourceLabel,
                stream: candidate,
                fallbackNotice: fallbackNotice,
                resolvedDurationSec: candidate.durationSec,
              );
              return true;
            } catch (e) {
              lastError = e;
              if (candidate.source.startsWith('innertubex:')) {
                unawaited(ytMusicClient.reportStreamRefused(candidate.url));
              }
            }
          }
          return false;
        }

        final initial =
            await (preStartedDirect ?? _resolveDirectStreams(track, fx: fx));
        if (requestId != _playRequestSeq || !mounted) return;

        var started = await tryCandidates(
          initial.candidates,
          fallbackNotice: initial.fallbackNotice,
        );
        // Only retry with bypassCache when initial returned candidates that
        // failed in ExoPlayer (e.g. expired cached CDN URL). When initial was
        // already empty, DirectYtMusicClient already rotated visitorData and
        // exhausted fallbacks, so repeating the whole cascade only stalls UI.
        if (!started &&
            initial.candidates.isNotEmpty &&
            requestId == _playRequestSeq &&
            mounted) {
          final fresh = await _resolveDirectStreams(
            track,
            fx: fx,
            bypassCache: true,
          );
          if (requestId != _playRequestSeq || !mounted) return;
          started = await tryCandidates(
            fresh.candidates,
            fallbackNotice: fresh.fallbackNotice,
          );
        }

        if (started || requestId != _playRequestSeq || !mounted) return;

        // If direct playback failed on all candidates, try the Skift Web
        // proxy endpoint (`api.php?action=sc_stream` / `yt_stream`) if present.
        // Cap emulator/loopback hosts (`10.0.2.2`, `127.0.0.1`) at 1.5s so
        // physical phones never hang for 8-12s on an unreachable dev proxy.
        if (fallbackUrl.isNotEmpty) {
          final fallbackHost =
              Uri.tryParse(fallbackUrl)?.host.toLowerCase() ?? '';
          final isLoopbackHost = fallbackHost == '10.0.2.2' ||
              fallbackHost == '127.0.0.1' ||
              fallbackHost == 'localhost';
          try {
            await loadAndStart(
              url: fallbackUrl,
              hdrs: fallbackHeaders,
              isHls: false,
              sourceLabel: '${track.provider.badgeLabel}:proxy',
              timeout: isLoopbackHost
                  ? _loopbackFallbackTimeout
                  : _fallbackLoadTimeout,
            );
            return;
          } catch (_) {
            // Preserve the primary direct failure if local proxy is unreachable.
          }
        }

        // Offline/network-drop safety net: if direct resolution failed (e.g.
        // internet was disconnected without toggling Offline Mode) and we have
        // ANY cached quality of this track on disk, play it from disk!
        final fallbackCached =
            _audioCache.getAnyCachedEntryForPrefix('${track.id}__');
        if (fallbackCached != null && requestId == _playRequestSeq && mounted) {
          try {
            final loadedDuration = await _player.setAudioSource(
              AudioSource.file(fallbackCached.filePath),
              presetTrackId: track.id,
            );
            if (requestId != _playRequestSeq || !mounted) return;
            _activeCacheKey = fallbackCached.trackId;
            _isPlayingCurrentFromLocalFile = true;
            _isCurrentTrackCacheable = true;
            _updateProtectedCacheIds();
            await applySoundLabFx(fx);
            if (requestId != _playRequestSeq || !mounted) return;
            _isResolvingStream = false;
            state = state.copyWith(
              isBuffering: false,
              duration:
                  (loadedDuration != null && loadedDuration > Duration.zero)
                      ? loadedDuration
                      : null,
              activeStreamSource: '${fallbackCached.sourceLabel} · CACHED',
              clearError: true,
            );
            _syncMediaSession(syncTrack: true, positionOverride: Duration.zero);
            await _startPlayerWithAudioFocus(requestId);
            return;
          } catch (_) {}
        }

        if (requestId != _playRequestSeq || !mounted) return;
        _isResolvingStream = false;
        _keepForegroundDuringTransition = false;
        state = state.copyWith(
          isBuffering: false,
          isPlaying: false,
          errorMessage: lastError != null
              ? 'Could not play ${track.provider.badgeLabel} stream: $lastError'
              : 'You appear to be offline or ${track.provider.badgeLabel} stream is unreachable.',
        );
        _syncMediaSession();
        return;
      }

      // Web browser preview (uses Skift Web same-origin/CORS-safe proxy such
      // as `api.php?action=sc_stream&id=...` which assembles HLS to MP4/MP3)
      // or direct Radio / Server Vault URLs.
      if (fallbackUrl.isEmpty) {
        _isResolvingStream = false;
        _keepForegroundDuringTransition = false;
        state = state.copyWith(
          isBuffering: false,
          isPlaying: false,
          errorMessage: kIsWeb
              ? 'Direct ${track.provider.badgeLabel} stream requires Android/iOS or a configured Skift Web backend.'
              : 'No playable stream source found for this track.',
        );
        _syncMediaSession();
        return;
      }

      var resolvedFallbackUrl = fallbackUrl;
      if (track.provider == TrackProvider.radio &&
          !kIsWeb &&
          DirectRadioClient.isPlaylistWrapperUrl(resolvedFallbackUrl)) {
        resolvedFallbackUrl =
            await radioClient.resolvePlayableUrl(resolvedFallbackUrl);
        if (requestId != _playRequestSeq || !mounted) return;
      }

      final isBackendUrl = config.apiBaseUrl.isNotEmpty &&
          resolvedFallbackUrl.startsWith(config.apiBaseUrl);
      final directHeaders =
          isBackendUrl ? fallbackHeaders : const <String, String>{};

      await loadAndStart(
        url: resolvedFallbackUrl,
        hdrs: directHeaders,
        isHls: resolvedFallbackUrl.toLowerCase().contains('.m3u8'),
        sourceLabel: track.provider.badgeLabel,
      );
    } catch (e) {
      if (requestId != _playRequestSeq || !mounted) return;
      try {
        await _player.stop();
      } catch (_) {}
      if (requestId != _playRequestSeq || !mounted) return;
      _isResolvingStream = false;
      _keepForegroundDuringTransition = false;
      state = state.copyWith(
        isBuffering: false,
        isPlaying: false,
        errorMessage: 'Playback failed (check your connection): $e',
      );
      _syncMediaSession();
    }
  }

  /// Hold playback while the open BoomBox has an empty battery slot. Release
  /// on exit or reinsertion without starting the track automatically.
  void setBoomBoxPower(bool powered) {
    final powerOff = !powered;
    if (_boomBoxPowerOff == powerOff) return;
    _boomBoxPowerOff = powerOff;
    if (powered || !mounted) return;

    // Invalidate pending loads, fades and focus requests before pausing.
    _playRequestSeq++;
    _playPauseFadeSeq++;
    _cancelActiveCrossfade(keepCurrentTrack: true);
    unawaited(_soundLabDsp.cancelPauseTail(clearBuffers: true));
    if (state.isSwitchingQuality || state.isBuffering) {
      state = state.copyWith(isSwitchingQuality: false, isBuffering: false);
    }
    unawaited(pause());
  }

  Future<void> play() async {
    if (_boomBoxPowerOff) return;
    final track = state.currentTrack ??
        (state.queue.isNotEmpty
            ? state.queue[state.queueIndex.clamp(0, state.queue.length - 1)]
            : null);
    if (track == null) return;
    if (_pendingPosition != null) {
      if (state.isBuffering || _isResolvingStream) return;
      await _playTrack(
        track,
        queue: state.queue,
        isManualPlay: false,
        bypassDownload: _streamVersion,
        resumeSession: true,
      );
      return;
    }
    final handler = _audioHandler;
    if (handler != null) {
      unawaited(handler.ensureAndroidNotificationPermission());
    }
    if (_player.processingState == ProcessingState.idle ||
        (_player.processingState == ProcessingState.completed &&
            track.isLive)) {
      await playTrack(track, queue: state.queue, isManualPlay: false);
      return;
    }
    if (_player.processingState == ProcessingState.completed && !track.isLive) {
      await _restartCurrentTrackForRepeat(track);
      return;
    }
    _completedHandledForSeq = -1;
    if (!_player.playing) {
      final requestId = _playRequestSeq;
      final fadeSeq = ++_playPauseFadeSeq;
      final useSmoothFade = isSmoothPlayPauseFadeEnabled &&
          !_bitPerfectEnabled &&
          !track.isLive &&
          !_isCrossfading;
      // Stop any active pause reverb/delay tail seamlessly and sync live FX.
      unawaited(_soundLabDsp.cancelPauseTail(clearBuffers: false));
      unawaited(applySoundLabFx(readFx()));
      if (useSmoothFade) {
        try {
          await _player.setVolume(0.0);
        } catch (_) {}
      }
      await _startPlayerWithAudioFocus(requestId);
      if (useSmoothFade && _playPauseFadeSeq == fadeSeq) {
        final target = _computeEffectiveVolumes().dacVolume;
        const steps = 6;
        for (var i = 1; i <= steps; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 28));
          if (!mounted || _playPauseFadeSeq != fadeSeq || !_player.playing) {
            break;
          }
          try {
            await _player.setVolume((target * (i / steps)).clamp(0.0, 1.0));
          } catch (_) {}
        }
        if (mounted && _playPauseFadeSeq == fadeSeq) {
          await _applyEffectivePlayerVolume();
        }
      }
    }
  }

  Future<void> togglePlayPause() async {
    if (_boomBoxPowerOff) return;
    final track = state.currentTrack;
    if (track == null) return;
    if (state.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> pause() async {
    _keepForegroundDuringTransition = false;
    if (_trackCrossfade != null) {
      _cancelActiveCrossfade(keepCurrentTrack: true);
    }
    final fx = readFx();
    final isLive = state.currentTrack?.isLive == true;
    final wasPlaying = _player.playing || state.isPlaying;
    if (_isResolvingStream) {
      _playRequestSeq++;
      _isResolvingStream = false;
      state = state.copyWith(isBuffering: false, isPlaying: false);
    }
    if (wasPlaying) {
      final fadeSeq = ++_playPauseFadeSeq;
      final useSmoothFade = !_boomBoxPowerOff &&
          isSmoothPlayPauseFadeEnabled &&
          !_bitPerfectEnabled &&
          !isLive &&
          !_isCrossfading;
      if (useSmoothFade) {
        final startVol = _computeEffectiveVolumes().dacVolume;
        const steps = 6;
        for (var i = steps - 1; i >= 0; i--) {
          if (!mounted || _playPauseFadeSeq != fadeSeq) break;
          try {
            await _player.setVolume((startVol * (i / steps)).clamp(0.0, 1.0));
          } catch (_) {}
          if (i > 0) {
            await Future<void>.delayed(const Duration(milliseconds: 26));
          }
        }
      }
      // Trigger native Reverb / Delay tail drain immediately as playback pauses
      // so the acoustic decay rings out naturally even though the track stops.
      if (!_boomBoxPowerOff &&
          SkiftSoundLabDsp.shouldDrainPauseTail(fx, isLiveTrack: isLive)) {
        unawaited(_soundLabDsp.beginPauseTail());
      }
      await _player.pause();
      if (useSmoothFade && mounted && _playPauseFadeSeq == fadeSeq) {
        await _applyEffectivePlayerVolume();
      }
    }
    _syncMediaSession();
  }

  Future<void> stop() async {
    if (sessions.canSave) {
      _pendingPosition ??= _positionNotifier.value;
      unawaited(sessions.flush());
    }
    _cancelActiveCrossfade();
    final sequence = ++_playRequestSeq;
    _isResolvingStream = false;
    _keepForegroundDuringTransition = false;
    unawaited(_soundLabDsp.clearBuffers());
    _prefetchTimer?.cancel();
    _qualityPreloadTimer?.cancel();
    _prefetchSeq++;
    _audioCache.cancelInFlight();
    try {
      await _player.stop();
    } catch (_) {}
    try {
      await _standbyPlayer?.stop();
    } catch (_) {}
    if (!mounted || sequence != _playRequestSeq) return;
    _positionNotifier.value = _pendingPosition ?? Duration.zero;
    state = state.copyWith(
      isPlaying: false,
      isBuffering: false,
      position: Duration.zero,
      clearError: true,
    );
    _audioHandler?.publishPlaybackState(
      SkiftAudioHandler.buildPlaybackState(
        hasTrack: false,
        isPlaying: false,
        isResolvingStream: false,
        keepForegroundDuringTransition: false,
        playerProcessingState: ProcessingState.idle,
        position: Duration.zero,
        bufferedPosition: Duration.zero,
        speed: 1.0,
        queueLength: 0,
        queueIndex: -1,
        isLive: false,
        isShuffled: state.isShuffled,
        repeatMode: state.repeatMode,
      ),
    );
  }

  Future<void> seek(Duration target) async {
    if (_boomBoxPowerOff) return;
    final track = state.currentTrack;
    if (track == null || track.isLive) return;
    if (_pendingPosition != null) {
      final upper = state.duration > Duration.zero ? state.duration : target;
      final position =
          target.isNegative ? Duration.zero : (target > upper ? upper : target);
      _pendingPosition = position;
      _positionNotifier.value = position;
      state = state.copyWith(position: position);
      _syncMediaSession(positionOverride: position);
      await sessions.flush();
      return;
    }
    _cancelActiveCrossfade(keepCurrentTrack: true);
    unawaited(_soundLabDsp.cancelPauseTail(clearBuffers: true));
    if (_player.processingState == ProcessingState.idle) {
      // Restored track has not been loaded yet; keep position at 0:00 until played.
      _positionNotifier.value = Duration.zero;
      state = state.copyWith(position: Duration.zero);
      return;
    }
    final clampedMs = target.inMilliseconds.clamp(
      0,
      state.duration.inMilliseconds > 0 ? state.duration.inMilliseconds : 1,
    );
    final clamped = Duration(milliseconds: clampedMs);
    _completedHandledForSeq = -1;
    _positionNotifier.value = clamped;
    state = state.copyWith(position: clamped);
    unawaited(sessions.flush());
    for (final listener in List<void Function(Duration)>.of(_seekListeners)) {
      listener(clamped);
    }
    // If we are still on a remote HTTP stream and the background disk cache
    // for this track already finished, upgrade straight to the local file at
    // `clamped` so seeking works 100% offline with zero network re-buffering.
    if (!_isPlayingCurrentFromLocalFile && _activeCacheKey != null) {
      final cached = _audioCache.getCachedEntry(_activeCacheKey!);
      if (cached != null) {
        final upgraded = await _upgradeActivePlayerToCachedFile(
          cached,
          targetPosition: clamped,
          resumePlaying: state.isPlaying,
        );
        if (upgraded) return;
      }
    }
    await _player.seek(clamped);
    _syncMediaSession(positionOverride: clamped);
  }

  /// Reliably restarts [track] from `0:00` with fresh audio focus and unmuted
  /// volume. If the track was playing from a remote HTTP stream and is now
  /// cached on disk, hands off seamlessly to the local cached file and enables
  /// native gapless [LoopMode.one] so all subsequent repeats run 100% offline
  /// with zero data usage.
  Future<void> _restartCurrentTrackForRepeat(MediaTrack track) async {
    if (_boomBoxPowerOff) return;
    final requestId = ++_playRequestSeq;
    _completedHandledForSeq = -1;
    _keepForegroundDuringTransition = true;
    unawaited(_soundLabDsp.cancelPauseTail(clearBuffers: true));

    // Upgrade remote HTTP playback to the locally cached file on Repeat #2+.
    if (!_isPlayingCurrentFromLocalFile && !track.isLocal) {
      final key =
          _activeCacheKey ?? _qualityCacheKeyFor(track, readFx().quality);
      final cached = _audioCache.getCachedEntry(key) ??
          _audioCache.getAnyCachedEntryForPrefix('${track.id}__');

      // 0ms instant gapless swap if standby already pre-loaded the local file.
      final prepared = _preparedNext;
      final standby = _standbyPlayer;
      if (prepared != null &&
          standby != null &&
          prepared.trackId == track.id &&
          prepared.isLocalFile) {
        _preparedNext = null;
        final oldPlayer = _player;
        _player = standby;
        _standbyPlayer = oldPlayer;
        _bindPlayerStreams();
        try {
          await oldPlayer.setLoopMode(LoopMode.off);
        } catch (_) {}
        try {
          await oldPlayer.stop();
        } catch (_) {}
        if (requestId != _playRequestSeq || !mounted) return;
        _isPlayingCurrentFromLocalFile = true;
        _activeCacheKey = prepared.qualityKey;
        _updateProtectedCacheIds();
        state = state.copyWith(
          isBuffering: false,
          position: Duration.zero,
          activeStreamSource: prepared.sourceLabel,
          activeStream: prepared.stream,
          clearError: true,
        );
        _positionNotifier.value = Duration.zero;
        await applySoundLabFx(readFx());
        if (requestId != _playRequestSeq || !mounted) return;
        await _startPlayerWithAudioFocus(requestId);
        _syncMediaSession(syncTrack: true, positionOverride: Duration.zero);
        return;
      }

      if (cached != null) {
        final upgraded = await _upgradeActivePlayerToCachedFile(
          cached,
          targetPosition: Duration.zero,
          resumePlaying: true,
        );
        if (upgraded) return;
      }
    }

    try {
      await _player.pause();
    } catch (_) {}
    if (requestId != _playRequestSeq || !mounted) return;

    var seekSucceeded = false;
    try {
      _positionNotifier.value = Duration.zero;
      state = state.copyWith(position: Duration.zero);
      unawaited(sessions.flush());
      await _player.seek(Duration.zero);
      if (requestId != _playRequestSeq || !mounted) return;
      seekSucceeded = _player.processingState != ProcessingState.idle &&
          _player.processingState != ProcessingState.completed;
    } catch (_) {
      seekSucceeded = false;
    }

    if (!seekSucceeded) {
      // Ended remote HTTP/HLS stream could not seek back cleanly — reload it.
      await playTrack(track, queue: state.queue, isManualPlay: false);
      return;
    }

    await applySoundLabFx(readFx());
    if (requestId != _playRequestSeq || !mounted) return;
    await _startPlayerWithAudioFocus(requestId);
    _syncMediaSession(positionOverride: Duration.zero);
  }

  Future<void> _handleTrackCompleted() async {
    if (_isHandlingCompletion) return;
    _isHandlingCompletion = true;
    try {
      final track = state.currentTrack;
      if (track == null) return;
      if (shouldRepeatCurrentTrackOnComplete(
        repeatMode: state.repeatMode,
        currentTrack: track,
        queueLength: state.queue.length,
      )) {
        await _restartCurrentTrackForRepeat(track);
        return;
      }
      final hasNextInQueue =
          state.queue.isNotEmpty && state.queueIndex < state.queue.length - 1;
      if (hasNextInQueue) {
        await skipNext();
        return;
      }
      if (state.repeatMode == PlaybackRepeatMode.all &&
          state.queue.isNotEmpty) {
        await skipNext();
        return;
      }
      if (!isOfflineMode && state.canAutoplayRelated && !track.isLive) {
        final advanced = await playNextRelated();
        if (advanced || !mounted) return;
      }
      _keepForegroundDuringTransition = false;
      await _player.pause();
      if (!mounted) return;
      await seek(Duration.zero);
    } finally {
      _isHandlingCompletion = false;
    }
  }

  void setShuffleEnabled(bool enabled) {
    if (enabled == state.isShuffled) return;
    toggleShuffle();
  }

  void toggleShuffle() {
    if (state.queue.length <= 1) {
      state = state.copyWith(isShuffled: !state.isShuffled);
      _syncMediaSession();
      return;
    }
    final current = state.currentTrack;
    if (!state.isShuffled) {
      _originalQueue = List<MediaTrack>.unmodifiable(state.queue);
      final others = state.queue
          .where((t) => current == null || t.id != current.id)
          .toList()
        ..shuffle();
      final nextQueue = current != null ? [current, ...others] : others;
      state = state.copyWith(
        queue: nextQueue,
        queueIndex: 0,
        isShuffled: true,
      );
    } else {
      final restored = _originalQueue.isNotEmpty ? _originalQueue : state.queue;
      final restoredIdx = current != null
          ? restored
              .indexWhere((t) => t.id == current.id)
              .clamp(0, restored.length - 1)
          : 0;
      state = state.copyWith(
        queue: restored,
        queueIndex: restoredIdx,
        isShuffled: false,
      );
    }
    _scheduleNextTrackPrefetch();
    _syncMediaSession(syncQueue: true);
  }

  void setRepeatMode(PlaybackRepeatMode mode) {
    if (state.repeatMode == mode) return;
    state = state.copyWith(repeatMode: mode);
    _completedHandledForSeq = -1;
    unawaited(_syncPlayerLoopMode());
    _scheduleNextTrackPrefetch();
    _syncMediaSession();
    // If the user enabled repeat right as the track already hit `completed`
    // while active, kick off the repeat transition immediately.
    if (mode != PlaybackRepeatMode.off &&
        _player.processingState == ProcessingState.completed &&
        (_player.playing || state.isPlaying) &&
        !_isHandlingCompletion) {
      _completedHandledForSeq = _playRequestSeq;
      unawaited(_handleTrackCompleted());
    }
  }

  void cycleRepeatMode() {
    final next = switch (state.repeatMode) {
      PlaybackRepeatMode.off => PlaybackRepeatMode.all,
      PlaybackRepeatMode.all => PlaybackRepeatMode.one,
      PlaybackRepeatMode.one => PlaybackRepeatMode.off,
    };
    setRepeatMode(next);
  }

  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    await playTrack(
      state.queue[index],
      queue: state.queue,
      isManualPlay: false,
    );
  }

  Future<void> skipNext() async {
    if (_boomBoxPowerOff) return;
    if (state.queue.isEmpty) {
      if (!isOfflineMode &&
          state.canAutoplayRelated &&
          state.currentTrack?.isLive != true) {
        await playNextRelated();
      }
      return;
    }
    final isLast = state.queueIndex >= state.queue.length - 1;
    if (!isLast) {
      await playTrack(
        state.queue[state.queueIndex + 1],
        queue: state.queue,
        isManualPlay: false,
      );
      return;
    }
    if (state.repeatMode == PlaybackRepeatMode.all) {
      await playTrack(
        state.queue[0],
        queue: state.queue,
        isManualPlay: false,
      );
      return;
    }
    if (!isOfflineMode &&
        state.canAutoplayRelated &&
        state.currentTrack?.isLive != true) {
      final advanced = await playNextRelated();
      if (advanced) return;
    }
    final nextIdx = (state.queueIndex + 1) % state.queue.length;
    await playTrack(
      state.queue[nextIdx],
      queue: state.queue,
      isManualPlay: false,
    );
  }

  Future<void> skipPrevious() async {
    if (_boomBoxPowerOff) return;
    if (state.queue.isEmpty) return;
    final restartThreshold = skipPreviousRestartSeconds;
    if (restartThreshold > 0 &&
        positionListenable.value.inSeconds >= restartThreshold &&
        state.currentTrack?.isLive != true) {
      await seek(Duration.zero);
      return;
    }
    var activeQueue = state.queue;
    if (activeQueue.length < 3 && state.relatedTracks.isNotEmpty) {
      final seenIds = <String>{for (final t in activeQueue) t.id};
      final extras = <MediaTrack>[
        for (final rel in state.relatedTracks)
          if (!rel.isLive && seenIds.add(rel.id)) rel,
      ];
      if (extras.isNotEmpty) {
        activeQueue =
            List<MediaTrack>.unmodifiable([...activeQueue, ...extras]);
        state = state.copyWith(queue: activeQueue);
      }
    }
    final prevIdx =
        (state.queueIndex - 1 + activeQueue.length) % activeQueue.length;
    await playTrack(
      activeQueue[prevIdx],
      queue: activeQueue,
      isManualPlay: false,
    );
  }

  /// Syncs the complete 11-module Sound Lab DSP graph + speed/pitch to the
  /// native audio engine (respecting Master Bypass and Live Radio Pure Broadcast).
  Future<void> applySoundLabFx(AudioFxState fx) async {
    final isLive = state.currentTrack?.isLive == true;
    final bitPerfect = _bitPerfectEnabled;
    final bypassAll = isLive || fx.masterBypass || bitPerfect;
    final fxBypassed = bypassAll || !fx.soundLabFxEnabled;
    final effectiveSpeed = fxBypassed ? 1.0 : fx.speed;
    final effectivePitch = fxBypassed ? 1.0 : fx.pitch;
    final dspBoost = _computeEffectiveVolumes().dspBoost;
    unawaited(
      _soundLabDsp.updateParams(
        bitPerfect ? fx.copyWith(masterBypass: true) : fx,
        isLiveTrack: isLive,
        volumeBoost: dspBoost,
        masterVolumeDb: _currentMasterVolumeDb(),
        softwareMasterVolume: false,
      ),
    );
    await applySpeedAndPitch(
      speed: effectiveSpeed,
      pitch: effectivePitch,
    );
  }

  Future<bool> _applyPlayerRate(
    AudioPlayer player,
    double speed,
    double pitch,
  ) async {
    final speedChanged = (player.speed - speed).abs() > 0.0005;
    final pitchChanged = !kIsWeb && (player.pitch - pitch).abs() > 0.0005;
    if (speedChanged && pitchChanged) {
      await player.setSpeedAndPitch(speed, pitch);
    } else if (speedChanged) {
      await player.setSpeed(speed);
    } else if (pitchChanged) {
      await player.setPitch(pitch);
    }
    return speedChanged || pitchChanged;
  }

  Future<void> applySpeedAndPitch({
    required double speed,
    required double pitch,
  }) async {
    // Pure Broadcast Mode: live radio streams are locked to 1.0x speed & pitch
    // with zero FX alteration (mirrors `enforcePureBroadcastSpeed` in radio-player.js).
    final isLive = state.currentTrack?.isLive == true;
    final targetSpeed = isLive ? 1.0 : speed.clamp(0.25, 2.50);
    final targetPitch = isLive ? 1.0 : pitch.clamp(0.5, 2.0);
    try {
      if (await _applyPlayerRate(_player, targetSpeed, targetPitch)) {
        _syncMediaSession();
      }
    } catch (_) {
      // Pitch control may be unsupported on some codecs/platforms.
    }
  }

  @override
  void dispose() {
    _mixCue?.cancel();
    _mixAnalysis.reset();
    _mixControls?.restore();
    sessions._dispose();
    _flushListeningStats(forcePersist: true);
    unawaited(_soundLabDsp.cancelPauseTail(clearBuffers: true));
    final delegate = _mediaCommandDelegate;
    if (delegate != null) {
      _audioHandler?.detachDelegate(delegate);
      _mediaCommandDelegate = null;
    }
    _prefetchTimer?.cancel();
    _qualityPreloadTimer?.cancel();
    _crossfadeTimer?.cancel();
    _inFlightQualitySwitchPlayer?.dispose();
    _inFlightQualitySwitchPlayer = null;
    _fadingOutPlayer?.dispose();
    _fadingOutPlayer = null;
    _prefetchSeq++;
    unawaited(_audioCache.dispose());
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _positionNotifier.dispose();
    _player.dispose();
    _standbyPlayer?.dispose();
    super.dispose();
  }
}
