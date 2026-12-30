import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../local/private_cover_vault.dart';
import '../models/audio_fx_state.dart';
import '../models/media_track.dart';
import '../network/direct_lossless_providers_client.dart';
import '../network/direct_ytmusic_client.dart';
import '../network/resolved_audio_stream.dart';

const String _kDownloadedTracksKey = 'skift_downloaded_tracks_v1';
const String _kCustomDownloadsDirKey = 'skift_custom_downloads_dir_v1';

/// Metadata for a permanently downloaded track stored on device for offline playback.
class DownloadedTrackRecord {
  const DownloadedTrackRecord({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.filePath,
    required this.sizeBytes,
    required this.downloadedAtEpochMs,
    this.videoId = '',
    this.album = '',
    this.durationSec = 0,
    this.artworkUrl = '',
    this.localCoverPath = '',
    this.formatLabel = '',
    this.providerLabel = 'YouTube Music',
    this.isLossless = false,
    this.accentSeed = 0,
  });

  final String trackId;
  final String videoId;
  final String title;
  final String artist;
  final String album;
  final int durationSec;
  final String artworkUrl;
  final String localCoverPath;
  final String filePath;
  final String formatLabel;
  final String providerLabel;
  final int sizeBytes;
  final int downloadedAtEpochMs;
  final bool isLossless;
  final int accentSeed;

  String get formattedFileSize {
    if (sizeBytes <= 0) return '';
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 10) return '${mb.toStringAsFixed(0)} MB';
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    final kb = (sizeBytes / 1024).round();
    return '$kb KB';
  }

  String get compactSubtitle {
    final parts = <String>[];
    if (formatLabel.isNotEmpty) parts.add(formatLabel);
    if (providerLabel.isNotEmpty &&
        providerLabel.toLowerCase() != 'youtube music') {
      parts.add(providerLabel);
    }
    if (formattedFileSize.isNotEmpty) parts.add(formattedFileSize);
    return parts.isEmpty ? 'Saved offline' : parts.join(' · ');
  }

  MediaTrack toMediaTrack() {
    return MediaTrack(
      id: trackId,
      title: title,
      artist: artist,
      album: album,
      provider: TrackProvider.local,
      videoId: videoId.isNotEmpty ? videoId : null,
      durationSec: durationSec,
      artworkUrl: artworkUrl,
      localFilePath: filePath,
      localCoverPath: localCoverPath,
      isLosslessAvailable: isLossless,
      accentSeed: accentSeed != 0 ? accentSeed : trackId.hashCode,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'trackId': trackId,
      'videoId': videoId,
      'title': title,
      'artist': artist,
      'album': album,
      'durationSec': durationSec,
      'artworkUrl': artworkUrl,
      'localCoverPath': localCoverPath,
      'filePath': filePath,
      'formatLabel': formatLabel,
      'providerLabel': providerLabel,
      'sizeBytes': sizeBytes,
      'downloadedAtEpochMs': downloadedAtEpochMs,
      'isLossless': isLossless,
      'accentSeed': accentSeed,
    };
  }

  factory DownloadedTrackRecord.fromJson(Map<String, dynamic> json) {
    final id = (json['trackId'] ?? '').toString().trim();
    return DownloadedTrackRecord(
      trackId: id,
      videoId: (json['videoId'] ?? '').toString().trim(),
      title: (json['title'] ?? 'Untitled').toString().trim(),
      artist: (json['artist'] ?? 'Unknown Artist').toString().trim(),
      album: (json['album'] ?? '').toString().trim(),
      durationSec: _parseInt(json['durationSec']),
      artworkUrl: (json['artworkUrl'] ?? '').toString().trim(),
      localCoverPath: (json['localCoverPath'] ?? '').toString().trim(),
      filePath: (json['filePath'] ?? '').toString().trim(),
      formatLabel: (json['formatLabel'] ?? '').toString().trim(),
      providerLabel: (json['providerLabel'] ?? 'YouTube Music').toString().trim(),
      sizeBytes: _parseInt(json['sizeBytes']),
      downloadedAtEpochMs: _parseInt(json['downloadedAtEpochMs']),
      isLossless: json['isLossless'] == true,
      accentSeed: _parseInt(json['accentSeed']) != 0
          ? _parseInt(json['accentSeed'])
          : id.hashCode,
    );
  }

  static int _parseInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }
}

enum DownloadTaskStatus {
  resolving,
  downloading,
  completed,
  failed,
  cancelled,
}

class ActiveDownloadTask {
  const ActiveDownloadTask({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.status,
    this.videoId = '',
    this.progress,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.formatLabel = '',
    this.providerLabel = '',
    this.errorMessage,
  });

  final String trackId;
  final String videoId;
  final String title;
  final String artist;
  final DownloadTaskStatus status;
  final double? progress;
  final int receivedBytes;
  final int totalBytes;
  final String formatLabel;
  final String providerLabel;
  final String? errorMessage;

  bool get isInFlight =>
      status == DownloadTaskStatus.resolving ||
      status == DownloadTaskStatus.downloading;

  String get statusLabel {
    final prefix = providerLabel.isNotEmpty &&
            providerLabel.toLowerCase() != 'youtube music'
        ? '$providerLabel · '
        : '';
    switch (status) {
      case DownloadTaskStatus.resolving:
        return '${prefix}Preparing stream...';
      case DownloadTaskStatus.downloading:
        if (progress != null) {
          final pct = (progress!.clamp(0.0, 1.0) * 100).round();
          if (totalBytes > 0) {
            final recMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
            final totMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
            return '${prefix}Downloading $pct% · $recMb / $totMb MB';
          }
          return '${prefix}Downloading $pct%';
        }
        if (receivedBytes > 0) {
          final recMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
          return '${prefix}Downloading · $recMb MB';
        }
        return '${prefix}Downloading...';
      case DownloadTaskStatus.completed:
        return 'Downloaded';
      case DownloadTaskStatus.failed:
        return errorMessage ?? 'Download failed';
      case DownloadTaskStatus.cancelled:
        return 'Download cancelled';
    }
  }

  ActiveDownloadTask copyWith({
    DownloadTaskStatus? status,
    double? progress,
    bool clearProgress = false,
    int? receivedBytes,
    int? totalBytes,
    String? formatLabel,
    String? providerLabel,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ActiveDownloadTask(
      trackId: trackId,
      videoId: videoId,
      title: title,
      artist: artist,
      status: status ?? this.status,
      progress: clearProgress ? null : (progress ?? this.progress),
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      formatLabel: formatLabel ?? this.formatLabel,
      providerLabel: providerLabel ?? this.providerLabel,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Verified downloadable progressive audio streams discovered for a track
/// across off-YouTube lossless/HQ providers (Tidal, Monochrome, Arcod/Qobuz,
/// Kuwo FLAC, JioSaavn 320k AAC) and YouTube Music (Opus / AAC).
class DownloadQualityOptions {
  const DownloadQualityOptions({
    required this.trackId,
    required this.formats,
    this.losslessChecked = false,
    this.checkedAtEpochSec = 0,
  });

  final String trackId;
  final List<ResolvedAudioStream> formats;
  final bool losslessChecked;
  final int checkedAtEpochSec;

  bool get hasLossless => formats.any((f) => f.isLossless);
  bool get hasHiRes => formats.any((f) => f.isHiRes);

  List<ResolvedAudioStream> get losslessFormats =>
      formats.where((f) => f.isLossless).toList(growable: false);

  List<ResolvedAudioStream> get hq320Formats => formats
      .where((f) => !f.isLossless && f.isNonYoutubeProvider)
      .toList(growable: false);

  List<ResolvedAudioStream> get youtubeFormats => formats
      .where((f) => !f.isLossless && !f.isNonYoutubeProvider)
      .toList(growable: false);
}

/// Preset options for 1-click batch downloading of third-party imported playlists.
enum BatchDownloadQualityPreset {
  ytmHighest(
    id: 'ytm_highest',
    label: 'Highest YTM Audio',
    badge: 'Recommended',
    subtitle: 'Best available YouTube Music stream (OPUS 160k / AAC 256k)',
  ),
  dataSaverMediumOpus(
    id: 'data_saver_medium_opus',
    label: 'Data Saving (Medium OPUS)',
    badge: 'OPUS ~68k',
    subtitle:
        'Balanced OPUS (~68 kbps) — saves data without dropping to lowest quality',
  );

  const BatchDownloadQualityPreset({
    required this.id,
    required this.label,
    required this.badge,
    required this.subtitle,
  });

  final String id;
  final String label;
  final String badge;
  final String subtitle;
}

/// Live progress snapshot for an active or finished playlist batch download.
class BatchPlaylistDownloadProgress {
  const BatchPlaylistDownloadProgress({
    required this.playlistId,
    required this.playlistName,
    required this.preset,
    required this.total,
    this.completed = 0,
    this.skipped = 0,
    this.failed = 0,
    this.currentTrackTitle = '',
    this.isRunning = true,
    this.isCancelled = false,
  });

  final String playlistId;
  final String playlistName;
  final BatchDownloadQualityPreset preset;
  final int total;
  final int completed;
  final int skipped;
  final int failed;
  final String currentTrackTitle;
  final bool isRunning;
  final bool isCancelled;

  int get processed => completed + skipped + failed;
  double get fraction => total > 0 ? (processed / total).clamp(0.0, 1.0) : 0.0;

  BatchPlaylistDownloadProgress copyWith({
    int? completed,
    int? skipped,
    int? failed,
    String? currentTrackTitle,
    bool? isRunning,
    bool? isCancelled,
  }) {
    return BatchPlaylistDownloadProgress(
      playlistId: playlistId,
      playlistName: playlistName,
      preset: preset,
      total: total,
      completed: completed ?? this.completed,
      skipped: skipped ?? this.skipped,
      failed: failed ?? this.failed,
      currentTrackTitle: currentTrackTitle ?? this.currentTrackTitle,
      isRunning: isRunning ?? this.isRunning,
      isCancelled: isCancelled ?? this.isCancelled,
    );
  }
}

class MusicDownloadState {
  const MusicDownloadState({
    this.downloads = const {},
    this.activeTasks = const {},
    this.downloadsDirPath,
    this.customDownloadsDirPath,
    this.initialized = false,
    this.activeBatchDownload,
  });

  final Map<String, DownloadedTrackRecord> downloads;
  final Map<String, ActiveDownloadTask> activeTasks;
  final String? downloadsDirPath;
  final String? customDownloadsDirPath;
  final bool initialized;
  final BatchPlaylistDownloadProgress? activeBatchDownload;

  String? get folderLabel {
    final path = downloadsDirPath;
    if (path == null || !path.startsWith('content://')) return path;
    return Uri.parse(path).pathSegments.last.replaceFirst('primary:', 'Internal storage / ');
  }

  bool get usingCustomDownloadsDir =>
      customDownloadsDirPath != null &&
      customDownloadsDirPath!.trim().isNotEmpty;

  List<DownloadedTrackRecord> get sortedRecords {
    final list = downloads.values.toList(growable: false);
    list.sort((a, b) => b.downloadedAtEpochMs.compareTo(a.downloadedAtEpochMs));
    return list;
  }

  DownloadedTrackRecord? recordFor(MediaTrack track) {
    final direct = downloads[track.id];
    if (direct != null) return direct;
    final vid = track.videoId?.trim() ?? '';
    if (vid.isNotEmpty) {
      for (final rec in downloads.values) {
        if (rec.videoId == vid) return rec;
      }
    }
    return null;
  }

  ActiveDownloadTask? activeTaskFor(MediaTrack track) {
    final direct = activeTasks[track.id];
    if (direct != null) return direct;
    final vid = track.videoId?.trim() ?? '';
    if (vid.isNotEmpty) {
      for (final task in activeTasks.values) {
        if (task.videoId == vid) return task;
      }
    }
    return null;
  }

  bool isDownloaded(MediaTrack track) => recordFor(track) != null;

  bool isDownloading(MediaTrack track) =>
      activeTaskFor(track)?.isInFlight == true;

  MusicDownloadState copyWith({
    Map<String, DownloadedTrackRecord>? downloads,
    Map<String, ActiveDownloadTask>? activeTasks,
    String? downloadsDirPath,
    String? customDownloadsDirPath,
    bool clearCustomDownloadsDir = false,
    bool? initialized,
    BatchPlaylistDownloadProgress? activeBatchDownload,
    bool clearBatchDownload = false,
  }) {
    return MusicDownloadState(
      downloads: downloads ?? this.downloads,
      activeTasks: activeTasks ?? this.activeTasks,
      downloadsDirPath: downloadsDirPath ?? this.downloadsDirPath,
      customDownloadsDirPath: clearCustomDownloadsDir
          ? null
          : (customDownloadsDirPath ?? this.customDownloadsDirPath),
      initialized: initialized ?? this.initialized,
      activeBatchDownload: clearBatchDownload
          ? null
          : (activeBatchDownload ?? this.activeBatchDownload),
    );
  }
}

class MusicDownloadResult {
  const MusicDownloadResult({
    required this.success,
    required this.message,
    this.record,
    this.cancelled = false,
  });

  final bool success;
  final String message;
  final DownloadedTrackRecord? record;
  final bool cancelled;
}

/// Manages permanent on-device downloads of YouTube Music tracks with live
/// progress updates, cancellation, atomic `.part` writes, and persistence.
class MusicDownloadController extends StateNotifier<MusicDownloadState> {
  MusicDownloadController({
    required DirectYtMusicClient ytMusicClient,
    required DirectLosslessProvidersClient losslessClient,
    required StreamQuality Function() readQuality,
    PrivateCoverVault? coverVault,
    Dio? dio,
    Future<Directory> Function()? downloadsDirProvider,
    Future<void> Function(DownloadedTrackRecord record)? onDownloadCompleted,
    Future<void> Function(String filePath)? onDownloadRemoved,
    int minValidBytes = 8 * 1024,
  })  : _ytMusicClient = ytMusicClient,
        _losslessClient = losslessClient,
        _readQuality = readQuality,
        _coverVault = coverVault,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(minutes: 4),
                followRedirects: true,
                headers: const {
                  'User-Agent': _kDownloadUserAgent,
                  'Accept-Language': 'en-US,en;q=0.9',
                },
                validateStatus: (s) => s != null && s < 500,
              ),
            ),
        _downloadsDirProvider = downloadsDirProvider,
        _onDownloadCompleted = onDownloadCompleted,
        _onDownloadRemoved = onDownloadRemoved,
        _minValidBytes = minValidBytes,
        super(const MusicDownloadState()) {
    unawaited(_hydrateFromStorage());
  }

  static const int _maxFileBytes = 250 * 1024 * 1024; // 250 MB safety cap
  static const String _kDownloadUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  final DirectYtMusicClient _ytMusicClient;
  final DirectLosslessProvidersClient _losslessClient;
  final StreamQuality Function() _readQuality;
  final PrivateCoverVault? _coverVault;
  final Dio _dio;
  final Future<Directory> Function()? _downloadsDirProvider;
  final Future<void> Function(DownloadedTrackRecord record)?
      _onDownloadCompleted;
  final Future<void> Function(String filePath)? _onDownloadRemoved;
  bool _batchCancelRequested = false;
  final int _minValidBytes;

  final Map<String, CancelToken> _cancelTokens = <String, CancelToken>{};
  Directory? _downloadsDir;
  String? _customDownloadsDirPath;

  static const _folders = MethodChannel('com.skift.app/local_folder');

  Future<String?> pickAndroidDownloadsDirectory() =>
      _folders.invokeMethod<String>('pickDownloadsDirectory');

  String? get _downloadTree =>
      _customDownloadsDirPath?.startsWith('content://') == true
          ? _customDownloadsDirPath
          : null;

  Future<bool> _exists(String path) async {
    if (!path.startsWith('content://')) return File(path).existsSync();
    try {
      return await _folders.invokeMethod<bool>('downloadExists', {'uri': path}) == true;
    } on PlatformException {
      return false;
    }
  }

  /// Verifies that [dir] can be created and written to directly.
  /// Returns `false` when scoped storage or read-only media rejects writes.
  static Future<bool> isDirectoryWritable(Directory dir) async {
    if (kIsWeb) return false;
    try {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final probe = File(
        '${dir.path}${Platform.pathSeparator}.skift_write_probe_${DateTime.now().microsecondsSinceEpoch}',
      );
      await probe.writeAsString('ok', flush: true);
      if (await probe.exists()) {
        await probe.delete();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Accepts a writable path or a tree grant from the Android picker.
  /// Existing tracks keep their original file paths or document URIs.
  Future<bool> setCustomDownloadsDirectory(String rawPath) async {
    if (kIsWeb) return false;
    final clean = rawPath.trim();
    if (clean.isEmpty) return false;
    // Android returns a persisted document tree grant, not a filesystem path.
    final target = clean.startsWith('content://') ? null : Directory(clean);
    if (target != null && !await isDirectoryWritable(target)) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(_kCustomDownloadsDirKey, clean)) return false;
    } catch (_) {
      return false;
    }
    _customDownloadsDirPath = clean;
    _downloadsDir = target;
    if (mounted) {
      state = state.copyWith(
        downloadsDirPath: clean,
        customDownloadsDirPath: clean,
      );
    }
    return true;
  }

  /// Reverts future music downloads back to the app-managed default folder.
  Future<void> resetDownloadsDirectoryToDefault() async {
    _customDownloadsDirPath = null;
    _downloadsDir = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kCustomDownloadsDirKey);
    } catch (_) {}
    final resolved = await _ensureDownloadsDir();
    if (mounted) {
      state = state.copyWith(
        downloadsDirPath: resolved?.path,
        clearCustomDownloadsDir: true,
      );
    }
  }

  /// True when a track can be downloaded via the YouTube Music pipeline.
  static bool canDownloadTrack(MediaTrack track) {
    if (track.isLive || track.isLocal) return false;
    return track.provider == TrackProvider.ytmusic &&
        (track.videoId?.trim().isNotEmpty ?? false);
  }

  Future<Directory?> _ensureDownloadsDir() async {
    if (kIsWeb) return null;
    if (_downloadsDir != null && await _downloadsDir!.exists()) {
      return _downloadsDir;
    }
    try {
      if (_downloadTree == null &&
          _downloadsDirProvider == null &&
          _customDownloadsDirPath != null &&
          _customDownloadsDirPath!.trim().isNotEmpty) {
        final custom = Directory(_customDownloadsDirPath!.trim());
        if (await isDirectoryWritable(custom)) {
          _downloadsDir = custom;
          if (mounted && state.downloadsDirPath != custom.path) {
            state = state.copyWith(
              downloadsDirPath: custom.path,
              customDownloadsDirPath: custom.path,
            );
          }
          return custom;
        }
      }
      final root = _downloadsDirProvider != null
          ? await _downloadsDirProvider()
          : await _defaultDownloadsRoot();
      final target = _downloadsDirProvider != null
          ? root
          : Directory(
              '${root.path}${Platform.pathSeparator}SkiftDownloads',
            );
      if (!await target.exists()) {
        await target.create(recursive: true);
      }
      _downloadsDir = target;
      if (mounted && _downloadTree == null && state.downloadsDirPath != target.path) {
        state = state.copyWith(downloadsDirPath: target.path);
      }
      return target;
    } catch (_) {
      return null;
    }
  }

  static Future<Directory> _defaultDownloadsRoot() async {
    if (Platform.isAndroid) {
      try {
        final dirs = await getExternalStorageDirectories(
          type: StorageDirectory.music,
        );
        if (dirs != null && dirs.isNotEmpty) {
          return dirs.first;
        }
      } catch (_) {}
    }
    return getApplicationDocumentsDirectory();
  }

  Future<void> _hydrateFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedCustomDir = prefs.getString(_kCustomDownloadsDirKey)?.trim();
      _customDownloadsDirPath =
          (savedCustomDir != null && savedCustomDir.isNotEmpty)
              ? savedCustomDir
              : null;
      final raw = prefs.getString(_kDownloadedTracksKey);
      final restored = <String, DownloadedTrackRecord>{};

      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final rec = DownloadedTrackRecord.fromJson(item);
              if (rec.trackId.isEmpty || rec.filePath.isEmpty) continue;
              if (rec.filePath.startsWith('content://')) {
                if (!await _exists(rec.filePath)) continue;
              } else if (!kIsWeb) {
                final f = File(rec.filePath);
                if (!f.existsSync()) continue;
                try {
                  if (f.lengthSync() < _minValidBytes) continue;
                } catch (_) {
                  continue;
                }
              }
              restored[rec.trackId] = rec;
            }
          }
        }
      }

      final dir = _downloadTree == null ? await _ensureDownloadsDir() : null;
      if (!mounted) return;
      state = state.copyWith(
        downloads: restored,
        downloadsDirPath: _downloadTree ?? dir?.path,
        customDownloadsDirPath: _customDownloadsDirPath,
        clearCustomDownloadsDir: _customDownloadsDirPath == null,
        initialized: true,
      );
      if (raw != null && restored.isEmpty) {
        await _persistRecords();
      }
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(initialized: true);
    }
  }

  Future<void> _persistRecords() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        state.downloads.values.map((r) => r.toJson()).toList(growable: false),
      );
      await prefs.setString(_kDownloadedTracksKey, encoded);
    } catch (_) {}
  }

  /// Synchronously validates and returns the on-disk downloaded file path for
  /// [track], or `null` if not downloaded or missing on disk.
  String? lookupValidDownloadedFilePath(MediaTrack track) {
    if (kIsWeb) return null;
    final rec = state.recordFor(track);
    if (rec == null || rec.filePath.isEmpty) return null;
    if (rec.filePath.startsWith('content://')) return rec.filePath;
    final file = File(rec.filePath);
    if (!file.existsSync()) return null;
    try {
      if (file.lengthSync() < _minValidBytes) return null;
    } catch (_) {
      return null;
    }
    return rec.filePath;
  }

  /// Probes ALL verified downloadable progressive audio streams available for
  /// [track] across lossless FLAC providers (Tidal, Monochrome, Arcod/Qobuz,
  /// Kuwo), JioSaavn 320k HQ AAC, and YouTube Music (Opus / AAC).
  Future<DownloadQualityOptions> inspectDownloadableStreams(
    MediaTrack track, {
    bool forceRefresh = false,
    void Function(DownloadQualityOptions partial)? onPartial,
  }) async {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (!canDownloadTrack(track)) {
      return DownloadQualityOptions(
        trackId: track.id,
        formats: const [],
        losslessChecked: false,
        checkedAtEpochSec: nowSec,
      );
    }

    final videoId = track.videoId?.trim() ?? '';
    final seenIds = <String>{};
    final seenUrls = <String>{};
    final progressive = <ResolvedAudioStream>[];

    bool addValidStreams(Iterable<ResolvedAudioStream> incoming) {
      var changed = false;
      for (final stream in incoming) {
        if (stream.url.isEmpty || stream.isExpired || stream.isPreview) {
          continue;
        }
        if (isHlsStream(stream) || isDashStream(stream)) continue;
        if (seenUrls.add(stream.url) && seenIds.add(stream.stableId)) {
          progressive.add(stream);
          changed = true;
        }
      }
      if (changed) {
        progressive.sort(_compareDownloadOptionsDesc);
      }
      return changed;
    }

    DownloadQualityOptions snapshot({required bool losslessChecked}) {
      return DownloadQualityOptions(
        trackId: track.id,
        formats: List<ResolvedAudioStream>.unmodifiable(progressive),
        losslessChecked: losslessChecked,
        checkedAtEpochSec: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );
    }

    void emitPartial() {
      if (onPartial == null || progressive.isEmpty) return;
      onPartial(snapshot(losslessChecked: false));
    }

    await Future.wait<void>([
      () async {
        try {
          final all = await _ytMusicClient.resolveAllAudioFormats(
            videoId,
            bypassCache: forceRefresh,
          );
          if (all.isNotEmpty) {
            if (addValidStreams(all)) emitPartial();
            return;
          }
        } catch (_) {}
        try {
          final primary = await _ytMusicClient.resolveAudioStream(
            videoId,
            quality: StreamQuality.opus,
            bypassCache: forceRefresh,
          );
          if (primary != null && primary.url.isNotEmpty) {
            if (addValidStreams([primary])) emitPartial();
          }
        } catch (_) {}
      }(),
      () async {
        try {
          final found = await _losslessClient.discoverAllProviderStreams(
            title: track.title,
            artist: track.artist,
            durationSec: track.durationSec,
            bypassCache: forceRefresh,
            onStreamFound: (stream) {
              if (addValidStreams([stream])) emitPartial();
            },
          );
          if (addValidStreams(found)) emitPartial();
        } catch (_) {}
      }(),
    ]);

    return snapshot(losslessChecked: true);
  }

  /// Pure selector picking the exact YouTube Music progressive audio stream for
  /// a [BatchDownloadQualityPreset]:
  /// - [BatchDownloadQualityPreset.ytmHighest]: highest bitrate YTM stream
  ///   (preferring OPUS on bitrate ties).
  /// - [BatchDownloadQualityPreset.dataSaverMediumOpus]: targets Medium OPUS
  ///   (~68 kbps, 55..85 kbps) rather than dropping to lowest-tier ~48k OPUS;
  ///   falls back cleanly to highest sub-96k OPUS, then lowest OPUS, then closest
  ///   non-OPUS stream to 68 kbps.
  static ResolvedAudioStream? pickYtmBatchStream(
    List<ResolvedAudioStream> formats,
    BatchDownloadQualityPreset preset,
  ) {
    final valid = formats.where((s) {
      if (s.url.isEmpty || s.isExpired || s.isPreview) return false;
      if (isHlsStream(s) || isDashStream(s)) return false;
      if (s.isLossless || s.isNonYoutubeProvider) return false;
      return true;
    }).toList();
    if (valid.isEmpty) return null;

    if (preset == BatchDownloadQualityPreset.ytmHighest) {
      valid.sort((a, b) {
        final cmpBr = b.bitrateKbps.compareTo(a.bitrateKbps);
        if (cmpBr != 0) return cmpBr;
        final aOpus = a.codec.toUpperCase().contains('OPUS');
        final bOpus = b.codec.toUpperCase().contains('OPUS');
        if (aOpus != bOpus) return aOpus ? -1 : 1;
        return 0;
      });
      return valid.first;
    }

    // Data Saving (Medium OPUS ~68k+ or below, avoiding lowest ~48k tier when medium exists)
    final opusStreams = valid
        .where((s) => s.codec.toUpperCase().contains('OPUS'))
        .toList();

    if (opusStreams.isNotEmpty) {
      // 1. Prefer OPUS in the medium band (55..85 kbps), closest to 68 kbps
      final mediumOpus = opusStreams
          .where((s) => s.bitrateKbps >= 55 && s.bitrateKbps <= 85)
          .toList();
      if (mediumOpus.isNotEmpty) {
        mediumOpus.sort((a, b) {
          final da = (a.bitrateKbps - 68).abs();
          final db = (b.bitrateKbps - 68).abs();
          if (da != db) return da.compareTo(db);
          return b.bitrateKbps.compareTo(a.bitrateKbps);
        });
        return mediumOpus.first;
      }

      // 2. Otherwise pick the highest OPUS <= 96 kbps (keeps quality above lowest tier)
      final sub96Opus =
          opusStreams.where((s) => s.bitrateKbps > 0 && s.bitrateKbps <= 96).toList();
      if (sub96Opus.isNotEmpty) {
        sub96Opus.sort((a, b) => b.bitrateKbps.compareTo(a.bitrateKbps));
        return sub96Opus.first;
      }

      // 3. Otherwise pick the lowest available OPUS stream
      opusStreams.sort((a, b) => a.bitrateKbps.compareTo(b.bitrateKbps));
      return opusStreams.first;
    }

    // Fallback if no OPUS streams exist: prefer <= 96 kbps highest, else closest to 68k
    final sub96 =
        valid.where((s) => s.bitrateKbps > 0 && s.bitrateKbps <= 96).toList();
    if (sub96.isNotEmpty) {
      sub96.sort((a, b) => b.bitrateKbps.compareTo(a.bitrateKbps));
      return sub96.first;
    }
    valid.sort(
      (a, b) => (a.bitrateKbps - 68).abs().compareTo((b.bitrateKbps - 68).abs()),
    );
    return valid.first;
  }

  /// Cancels an active playlist batch download after the current track step.
  void cancelBatchDownload() {
    _batchCancelRequested = true;
    final active = state.activeBatchDownload;
    if (active != null && active.isRunning && mounted) {
      state = state.copyWith(
        activeBatchDownload: active.copyWith(
          isCancelled: true,
          isRunning: false,
        ),
      );
    }
  }

  /// Sequentially downloads all downloadable songs in a third-party imported
  /// playlist using the selected [BatchDownloadQualityPreset].
  Future<BatchPlaylistDownloadProgress> downloadPlaylistBatch({
    required String playlistId,
    required String playlistName,
    required List<MediaTrack> tracks,
    BatchDownloadQualityPreset preset = BatchDownloadQualityPreset.ytmHighest,
  }) async {
    if (state.activeBatchDownload?.isRunning == true) {
      return state.activeBatchDownload!;
    }
    _batchCancelRequested = false;

    var progress = BatchPlaylistDownloadProgress(
      playlistId: playlistId,
      playlistName: playlistName,
      preset: preset,
      total: tracks.length,
      isRunning: true,
    );
    if (mounted) {
      state = state.copyWith(activeBatchDownload: progress);
    }

    for (final track in tracks) {
      if (_batchCancelRequested || !mounted) {
        progress = progress.copyWith(isRunning: false, isCancelled: true);
        if (mounted) {
          state = state.copyWith(activeBatchDownload: progress);
        }
        return progress;
      }

      progress = progress.copyWith(currentTrackTitle: track.title);
      if (mounted) {
        state = state.copyWith(activeBatchDownload: progress);
      }

      // Skip already-downloaded files on disk
      final existing = state.recordFor(track);
      if (existing != null && await _exists(existing.filePath)) {
        progress = progress.copyWith(skipped: progress.skipped + 1);
        if (mounted) state = state.copyWith(activeBatchDownload: progress);
        continue;
      }

      var resolvedTrack = track;
      if (!canDownloadTrack(resolvedTrack) &&
          !resolvedTrack.isLocal &&
          !resolvedTrack.isLive &&
          resolvedTrack.title.trim().isNotEmpty) {
        final query = resolvedTrack.artist.trim().isNotEmpty
            ? '${resolvedTrack.title.trim()} ${resolvedTrack.artist.trim()}'
            : resolvedTrack.title.trim();
        try {
          final matches = await _ytMusicClient.search(query, limit: 5);
          final best = matches.cast<MediaTrack?>().firstWhere(
                (m) => m != null && (m.videoId?.trim().isNotEmpty ?? false),
                orElse: () => null,
              );
          if (best != null && best.videoId != null) {
            resolvedTrack = MediaTrack(
              id: resolvedTrack.id,
              title: resolvedTrack.title,
              artist: resolvedTrack.artist,
              album: resolvedTrack.album.isNotEmpty
                  ? resolvedTrack.album
                  : best.album,
              provider: TrackProvider.ytmusic,
              videoId: best.videoId,
              durationSec: resolvedTrack.durationSec > 0
                  ? resolvedTrack.durationSec
                  : best.durationSec,
              artworkUrl: resolvedTrack.artworkUrl.isNotEmpty
                  ? resolvedTrack.artworkUrl
                  : best.artworkUrl,
              isLosslessAvailable: true,
              accentSeed: resolvedTrack.accentSeed,
            );
          }
        } catch (_) {}
      }

      if (!canDownloadTrack(resolvedTrack)) {
        progress = progress.copyWith(failed: progress.failed + 1);
        if (mounted) state = state.copyWith(activeBatchDownload: progress);
        continue;
      }

      ResolvedAudioStream? chosen;
      final videoId = resolvedTrack.videoId?.trim() ?? '';
      if (videoId.isNotEmpty) {
        try {
          final allYtm = await _ytMusicClient.resolveAllAudioFormats(videoId);
          chosen = pickYtmBatchStream(allYtm, preset);
        } catch (_) {}
      }

      if (_batchCancelRequested || !mounted) {
        progress = progress.copyWith(isRunning: false, isCancelled: true);
        if (mounted) state = state.copyWith(activeBatchDownload: progress);
        return progress;
      }

      final res = await downloadTrack(
        resolvedTrack,
        selectedStream: chosen,
        qualityOverride: chosen == null
            ? (preset == BatchDownloadQualityPreset.dataSaverMediumOpus
                ? StreamQuality.auto
                : StreamQuality.opus)
            : null,
      );

      if (res.success) {
        progress = progress.copyWith(completed: progress.completed + 1);
      } else {
        progress = progress.copyWith(failed: progress.failed + 1);
      }
      if (mounted) {
        state = state.copyWith(activeBatchDownload: progress);
      }
    }

    progress = progress.copyWith(
      isRunning: false,
      currentTrackTitle: '',
    );
    if (mounted) {
      state = state.copyWith(activeBatchDownload: progress);
    }
    return progress;
  }

  static int _compareDownloadOptionsDesc(
    ResolvedAudioStream a,
    ResolvedAudioStream b,
  ) {
    if (a.isHiRes != b.isHiRes) return a.isHiRes ? -1 : 1;
    if (a.isLossless != b.isLossless) return a.isLossless ? -1 : 1;
    if (a.isNonYoutubeProvider != b.isNonYoutubeProvider) {
      return a.isNonYoutubeProvider ? -1 : 1;
    }
    final cmpDepth = b.bitDepth.compareTo(a.bitDepth);
    if (cmpDepth != 0) return cmpDepth;
    final cmpSr = b.sampleRateHz.compareTo(a.sampleRateHz);
    if (cmpSr != 0) return cmpSr;
    final cmpBr = b.bitrateKbps.compareTo(a.bitrateKbps);
    if (cmpBr != 0) return cmpBr;
    final aOpus = a.codec.toUpperCase().contains('OPUS');
    final bOpus = b.codec.toUpperCase().contains('OPUS');
    if (aOpus != bOpus) return aOpus ? -1 : 1;
    return 0;
  }

  /// Resolves candidate progressive audio streams for a YouTube Music track.
  Future<List<ResolvedAudioStream>> _resolveDownloadCandidates(
    MediaTrack track, {
    required StreamQuality quality,
  }) async {
    final videoId = track.videoId?.trim() ?? '';
    if (videoId.isEmpty) return const [];

    final rawCandidates = <ResolvedAudioStream>[];

    if (quality.wantsLossless) {
      try {
        final flac = await _losslessClient.resolveBestLosslessStream(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
          preferHiRes: quality == StreamQuality.hires,
          progressiveOnly: true,
        );
        if (flac != null && flac.url.isNotEmpty) {
          rawCandidates.add(flac);
        }
      } catch (_) {}
      try {
        final hq320 = await _losslessClient.resolveHq320Stream(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
        );
        if (hq320 != null && hq320.url.isNotEmpty) {
          rawCandidates.add(hq320);
        }
      } catch (_) {}
    } else if (quality == StreamQuality.hq320) {
      try {
        final hq320 = await _losslessClient.resolveHq320Stream(
          title: track.title,
          artist: track.artist,
          durationSec: track.durationSec,
        );
        if (hq320 != null && hq320.url.isNotEmpty) {
          rawCandidates.add(hq320);
        }
      } catch (_) {}
    }

    final ytQuality = quality.wantsLossless || quality == StreamQuality.hq320
        ? StreamQuality.opus
        : quality;
    try {
      final primary = await _ytMusicClient.resolveAudioStream(
        videoId,
        quality: ytQuality,
      );
      if (primary != null && primary.url.isNotEmpty) {
        rawCandidates.add(primary);
      }
    } catch (_) {}

    try {
      final all = await _ytMusicClient.resolveAllAudioFormats(videoId);
      rawCandidates.addAll(all);
    } catch (_) {}

    final seenUrls = <String>{};
    final progressive = <ResolvedAudioStream>[];
    for (final stream in rawCandidates) {
      if (stream.url.isEmpty) continue;
      if (isHlsStream(stream) || isDashStream(stream)) continue;
      if (seenUrls.add(stream.url)) {
        progressive.add(stream);
      }
    }
    return progressive;
  }

  /// Downloads a YouTube Music [track] permanently into app downloads storage.
  ///
  /// When [selectedStream] is provided, downloads that exact verified stream
  /// (e.g. a user-selected Qobuz/Tidal/Monochrome/Kuwo FLAC, JioSaavn 320k AAC,
  /// or YouTube Opus/AAC format) instead of auto-selecting from global quality.
  /// Set [replaceExisting] to true to upgrade/replace an existing downloaded file.
  Future<MusicDownloadResult> downloadTrack(
    MediaTrack track, {
    StreamQuality? qualityOverride,
    ResolvedAudioStream? selectedStream,
    bool replaceExisting = false,
  }) async {
    if (kIsWeb) {
      return const MusicDownloadResult(
        success: false,
        message: 'Music downloads are supported on Android, iOS, and Desktop.',
      );
    }

    if (!canDownloadTrack(track)) {
      return const MusicDownloadResult(
        success: false,
        message: 'Only YouTube Music tracks can be downloaded here.',
      );
    }

    final existing = state.recordFor(track);
    if (!replaceExisting &&
        existing != null &&
        await _exists(existing.filePath)) {
      return MusicDownloadResult(
        success: true,
        message: 'Already downloaded (${existing.compactSubtitle}).',
        record: existing,
      );
    }

    if (state.isDownloading(track)) {
      return const MusicDownloadResult(
        success: false,
        message: 'Download is already in progress.',
      );
    }

    final tree = _downloadTree;
    final dir = await _ensureDownloadsDir();
    if (dir == null) {
      return const MusicDownloadResult(
        success: false,
        message: 'Could not access device storage for downloads.',
      );
    }

    final token = CancelToken();
    _cancelTokens[track.id] = token;
    final vid = track.videoId?.trim() ?? '';

    _setTask(
      ActiveDownloadTask(
        trackId: track.id,
        videoId: vid,
        title: track.title,
        artist: track.artist,
        status: DownloadTaskStatus.resolving,
        formatLabel: selectedStream?.specSummary ?? '',
        providerLabel: selectedStream?.resolvedProviderLabel ?? '',
      ),
    );

    try {
      final List<ResolvedAudioStream> candidates;
      if (selectedStream != null) {
        if (selectedStream.url.isEmpty ||
            isHlsStream(selectedStream) ||
            isDashStream(selectedStream)) {
          _setTaskFailed(track.id, 'Selected stream cannot be downloaded.');
          return const MusicDownloadResult(
            success: false,
            message: 'Selected stream is not a downloadable progressive audio file.',
          );
        }
        if (selectedStream.isExpired) {
          _setTaskFailed(
            track.id,
            'Selected stream link expired. Refresh qualities and try again.',
          );
          return const MusicDownloadResult(
            success: false,
            message:
                'Selected stream link expired. Refresh available qualities and try again.',
          );
        }
        candidates = <ResolvedAudioStream>[selectedStream];
      } else {
        final quality = qualityOverride ?? _readQuality();
        candidates = await _resolveDownloadCandidates(
          track,
          quality: quality,
        );
      }

      if (token.isCancelled) {
        _clearTask(track.id);
        return const MusicDownloadResult(
          success: false,
          cancelled: true,
          message: 'Download cancelled.',
        );
      }

      if (candidates.isEmpty) {
        _setTaskFailed(track.id, 'No downloadable audio stream found.');
        return const MusicDownloadResult(
          success: false,
          message: 'No downloadable audio stream found for this track.',
        );
      }

      String? lastError;
      for (final stream in candidates) {
        if (token.isCancelled) {
          _clearTask(track.id);
          return const MusicDownloadResult(
            success: false,
            cancelled: true,
            message: 'Download cancelled.',
          );
        }

        final ext = extensionForStream(stream);
        final fileName = buildSafeFilename(track, ext);
        var finalPath = '${dir.path}${Platform.pathSeparator}$fileName';
        final partPath = '$finalPath.part';

        _setTask(
          ActiveDownloadTask(
            trackId: track.id,
            videoId: vid,
            title: track.title,
            artist: track.artist,
            status: DownloadTaskStatus.downloading,
            progress: 0.0,
            totalBytes: stream.contentLength > 0 ? stream.contentLength : 0,
            formatLabel: stream.specSummary,
            providerLabel: stream.resolvedProviderLabel,
          ),
        );

        var lastNotifyMs = 0;
        var lastPct = -1;
        final isFlacStream = stream.isLossless || ext == 'flac';

        try {
          await _deleteQuietly(partPath);

          int status;
          String contentType;

          void handleProgress(int received, int total) {
            final effectiveTotal = total > 0
                ? total
                : (stream.contentLength > 0 ? stream.contentLength : 0);
            if (received > _maxFileBytes ||
                (effectiveTotal > 0 && effectiveTotal > _maxFileBytes)) {
              if (!token.isCancelled) {
                token.cancel('Audio file exceeds download size cap');
              }
              return;
            }
            final progress = effectiveTotal > 0
                ? (received / effectiveTotal).clamp(0.0, 1.0)
                : null;
            final pct = progress != null ? (progress * 100).round() : -1;
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            if (nowMs - lastNotifyMs >= 100 ||
                (pct >= 0 && (pct - lastPct).abs() >= 2)) {
              lastNotifyMs = nowMs;
              lastPct = pct;
              if (mounted && !token.isCancelled) {
                _setTask(
                  ActiveDownloadTask(
                    trackId: track.id,
                    videoId: vid,
                    title: track.title,
                    artist: track.artist,
                    status: DownloadTaskStatus.downloading,
                    progress: progress,
                    receivedBytes: received,
                    totalBytes: effectiveTotal,
                    formatLabel: stream.specSummary,
                    providerLabel: stream.resolvedProviderLabel,
                  ),
                );
              }
            }
          }

          final reqHeaders = <String, String>{
            'User-Agent': _kDownloadUserAgent,
            ...stream.headers,
          };
          final response = await _dio.download(
            stream.url,
            partPath,
            cancelToken: token,
            deleteOnError: true,
            options: Options(
              headers: reqHeaders,
              responseType: ResponseType.stream,
            ),
            onReceiveProgress: handleProgress,
          );
          status = response.statusCode ?? 0;
          contentType =
              (response.headers.value(Headers.contentTypeHeader) ?? '')
                  .toLowerCase();

          if (token.isCancelled) {
            await _deleteQuietly(partPath);
            _clearTask(track.id);
            return const MusicDownloadResult(
              success: false,
              cancelled: true,
              message: 'Download cancelled.',
            );
          }

          if (status < 200 ||
              status >= 300 ||
              contentType.contains('text/html') ||
              contentType.contains('application/json')) {
            await _deleteQuietly(partPath);
            lastError = 'Upstream rejected stream (HTTP $status).';
            continue;
          }

          final partFile = File(partPath);
          if (!await partFile.exists()) {
            lastError = 'Temporary download file missing.';
            continue;
          }
          final size = await partFile.length();
          if (size < _minValidBytes) {
            await _deleteQuietly(partPath);
            lastError = 'Downloaded audio file was incomplete ($size bytes).';
            continue;
          }

          if (isFlacStream) {
            final headerOk = await _verifyFlacFileHeader(partFile);
            if (!headerOk) {
              await _deleteQuietly(partPath);
              lastError =
                  '${stream.resolvedProviderLabel} returned an invalid FLAC file.';
              continue;
            }
          }

          if (tree != null) {
            try {
              final document = await _folders.invokeMethod<String>(
                'saveDownload',
                {'uri': tree, 'source': partPath, 'name': fileName},
              );
              if (document == null) throw StateError('No document returned');
              finalPath = document;
            } catch (_) {
              const message = 'Could not save to the selected folder. Check free space or select the folder again.';
              _setTaskFailed(track.id, message);
              return const MusicDownloadResult(success: false, message: message);
            } finally {
              await _deleteQuietly(partPath);
            }
          } else {
            final finalFile = File(finalPath);
            if (await finalFile.exists()) await finalFile.delete();
            await partFile.rename(finalPath);
          }

          if (replaceExisting &&
              existing != null &&
              existing.filePath.isNotEmpty &&
              existing.filePath != finalPath) {
            await _deleteQuietly(existing.filePath);
          }

          // Best-effort private cover caching so downloaded track displays art offline.
          var localCover = track.localCoverPath;
          if (localCover.isEmpty && _coverVault != null) {
            try {
              final coverRes = await _coverVault.resolveAndCacheCover(track);
              if (coverRes != null && coverRes.localPath.isNotEmpty) {
                localCover = coverRes.localPath;
              }
            } catch (_) {}
          }

          final record = DownloadedTrackRecord(
            trackId: track.id,
            videoId: vid,
            title: track.title,
            artist: track.artist,
            album: track.album,
            durationSec:
                track.durationSec > 0 ? track.durationSec : stream.durationSec,
            artworkUrl: track.artworkUrl,
            localCoverPath: localCover,
            filePath: finalPath,
            formatLabel: stream.specSummary,
            providerLabel: stream.resolvedProviderLabel,
            sizeBytes: size,
            downloadedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
            isLossless: stream.isLossless,
            accentSeed: track.accentSeed,
          );

          if (!mounted) {
            return MusicDownloadResult(
              success: true,
              message: 'Downloaded "${track.title}".',
              record: record,
            );
          }

          final nextDownloads =
              Map<String, DownloadedTrackRecord>.from(state.downloads);
          nextDownloads[track.id] = record;
          final nextTasks =
              Map<String, ActiveDownloadTask>.from(state.activeTasks)
                ..remove(track.id);
          state = state.copyWith(
            downloads: nextDownloads,
            activeTasks: nextTasks,
          );
          await _persistRecords();
          if (_onDownloadCompleted != null) {
            try {
              await _onDownloadCompleted(record);
            } catch (_) {}
          }

          return MusicDownloadResult(
            success: true,
            message: 'Downloaded "${track.title}" (${record.compactSubtitle}).',
            record: record,
          );
        } on DioException catch (e) {
          await _deleteQuietly(partPath);
          if (CancelToken.isCancel(e) || token.isCancelled) {
            _clearTask(track.id);
            return const MusicDownloadResult(
              success: false,
              cancelled: true,
              message: 'Download cancelled.',
            );
          }
          lastError = e.message ?? 'Network error during download.';
        } catch (e) {
          await _deleteQuietly(partPath);
          lastError = 'Download failed: $e';
        }
      }

      final failureMsg = lastError ?? 'Could not download audio stream.';
      _setTaskFailed(track.id, failureMsg);
      return MusicDownloadResult(
        success: false,
        message: failureMsg,
      );
    } finally {
      if (identical(_cancelTokens[track.id], token)) {
        _cancelTokens.remove(track.id);
      }
    }
  }

  /// Ensures and returns the active downloads directory on disk.
  Future<Directory?> ensureDownloadsDirectory() => _ensureDownloadsDir();

  /// Public read-only snapshot of the current download state for sibling
  /// services (such as direct Wi-Fi transfer) without accessing protected
  /// `StateNotifier.state` outside the subclass.
  MusicDownloadState get currentSnapshot => state;

  /// Minimum valid audio file size enforced for persisted downloads.
  int get minValidFileBytes => _minValidBytes;

  /// Registers a track transferred directly from another Skift device over
  /// Wi-Fi into permanent offline downloads without requiring manual re-import.
  Future<DownloadedTrackRecord> importTransferredDownload(
    DownloadedTrackRecord record,
  ) async {
    if (!mounted) return record;
    final nextDownloads =
        Map<String, DownloadedTrackRecord>.from(state.downloads);
    nextDownloads[record.trackId] = record;
    state = state.copyWith(downloads: nextDownloads);
    await _persistRecords();
    if (_onDownloadCompleted != null) {
      try {
        await _onDownloadCompleted(record);
      } catch (_) {}
    }
    return record;
  }

  /// Cancels an active in-flight download for [trackId].
  void cancelDownload(String trackId) {
    final token = _cancelTokens.remove(trackId);
    if (token != null && !token.isCancelled) {
      token.cancel('Cancelled by user');
    }
    _clearTask(trackId);
  }

  /// Removes a downloaded track from disk and clears its persisted record.
  Future<bool> deleteDownload(MediaTrack track) async {
    final record = state.recordFor(track);
    if (record == null) return false;

    if (!kIsWeb && record.filePath.isNotEmpty) {
      if (!await _deleteQuietly(record.filePath)) return false;
    }

    if (!mounted) return true;
    final nextDownloads =
        Map<String, DownloadedTrackRecord>.from(state.downloads)
          ..remove(record.trackId)
          ..remove(track.id);
    final nextTasks = Map<String, ActiveDownloadTask>.from(state.activeTasks)
      ..remove(record.trackId)
      ..remove(track.id);
    state = state.copyWith(
      downloads: nextDownloads,
      activeTasks: nextTasks,
    );
    await _persistRecords();
    if (_onDownloadRemoved != null) {
      try {
        await _onDownloadRemoved(record.filePath);
      } catch (_) {}
    }
    return true;
  }

  void _setTask(ActiveDownloadTask task) {
    if (!mounted) return;
    final next = Map<String, ActiveDownloadTask>.from(state.activeTasks);
    next[task.trackId] = task;
    state = state.copyWith(activeTasks: next);
  }

  void _setTaskFailed(String trackId, String message) {
    if (!mounted) return;
    final existing = state.activeTasks[trackId];
    if (existing == null) return;
    final next = Map<String, ActiveDownloadTask>.from(state.activeTasks);
    next[trackId] = existing.copyWith(
      status: DownloadTaskStatus.failed,
      errorMessage: message,
    );
    state = state.copyWith(activeTasks: next);
  }

  void _clearTask(String trackId) {
    if (!mounted) return;
    if (!state.activeTasks.containsKey(trackId)) return;
    final next = Map<String, ActiveDownloadTask>.from(state.activeTasks)
      ..remove(trackId);
    state = state.copyWith(activeTasks: next);
  }

  Future<bool> _deleteQuietly(String path) async {
    try {
      if (path.startsWith('content://')) {
        return await _folders.invokeMethod<bool>(
          'deleteDownload',
          {'uri': path},
        ) == true;
      }
      final f = File(path);
      if (await f.exists()) await f.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool isValidFlacHeaderBytes(List<int> bytes) {
    return bytes.length >= 4 &&
        bytes[0] == 0x66 &&
        bytes[1] == 0x4C &&
        bytes[2] == 0x61 &&
        bytes[3] == 0x43;
  }

  Future<bool> _verifyFlacFileHeader(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      final header = await raf.read(4);
      return isValidFlacHeaderBytes(header);
    } catch (_) {
      return false;
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
    }
  }

  static bool isHlsStream(ResolvedAudioStream stream) {
    final u = stream.url.toLowerCase();
    final m = stream.mimeType.toLowerCase();
    return u.contains('.m3u8') || m.contains('mpegurl');
  }

  static bool isDashStream(ResolvedAudioStream stream) {
    final u = stream.url.toLowerCase();
    final m = stream.mimeType.toLowerCase();
    return u.contains('.mpd') || m.contains('dash+xml');
  }

  static String extensionForStream(ResolvedAudioStream stream) {
    final m = stream.mimeType.toLowerCase();
    final c = stream.resolvedContainer.toLowerCase();
    final u = stream.url.toLowerCase();
    if (m.contains('flac') || c == 'flac' || stream.isLossless) return 'flac';
    if (m.contains('mp4') || m.contains('m4a') || c == 'm4a' || u.contains('.m4a')) {
      return 'm4a';
    }
    if (m.contains('webm') || c == 'webm' || u.contains('.webm')) return 'webm';
    if (m.contains('ogg') || m.contains('opus') || c == 'ogg') return 'ogg';
    if (m.contains('mpeg') || m.contains('mp3') || c == 'mp3' || u.contains('.mp3')) {
      return 'mp3';
    }
    return 'm4a';
  }

  /// Builds a cross-platform safe filename (`Artist - Title [videoId].ext`).
  static String buildSafeFilename(MediaTrack track, String ext) {
    String clean(String input) {
      return input
          .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim()
          .replaceAll(RegExp(r'^\.+|\.+$'), '')
          .trim();
    }

    final cleanArtist = clean(track.artist);
    final cleanTitle = clean(track.title);
    var base = cleanArtist.isNotEmpty && cleanTitle.isNotEmpty
        ? '$cleanArtist - $cleanTitle'
        : (cleanTitle.isNotEmpty ? cleanTitle : 'track');
    if (base.length > 84) {
      base = base.substring(0, 84).trim();
    }

    final vid = (track.videoId ?? '')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')
        .trim();
    final suffix = vid.isNotEmpty ? ' [$vid]' : '';
    final cleanExt = ext.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toLowerCase();
    final finalExt = cleanExt.isEmpty ? 'm4a' : cleanExt;
    return '$base$suffix.$finalExt';
  }

  @override
  void dispose() {
    for (final token in _cancelTokens.values) {
      if (!token.isCancelled) {
        token.cancel('Controller disposed');
      }
    }
    _cancelTokens.clear();
    super.dispose();
  }
}
