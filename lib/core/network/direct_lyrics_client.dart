import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/lyrics_document.dart';
import '../models/media_track.dart';
import 'direct_ytmusic_client.dart';
import 'skift_api_client.dart';

class RawLyricsCandidate {
  RawLyricsCandidate({
    required this.provider,
    required this.artistName,
    required this.trackName,
    required this.albumName,
    required this.durationSec,
    required this.syncedLyrics,
    required this.plainLyrics,
    this.wordSync = const [],
  });

  final String provider;
  final String artistName;
  final String trackName;
  final String albumName;
  final double durationSec;
  final String syncedLyrics;
  final String plainLyrics;
  final List<Map<String, dynamic>> wordSync;
}

class _VerifiedSyncedCandidate {
  _VerifiedSyncedCandidate({
    required this.provider,
    required this.artistName,
    required this.trackName,
    required this.durationSec,
    required this.lines,
    required this.plainLyrics,
    required this.firstTimeSec,
    required this.lastTimeSec,
    required this.sungLineCount,
    required this.editions,
    required this.hasWordSync,
  });

  final String provider;
  final String artistName;
  final String trackName;
  final double durationSec;
  final List<LyricLine> lines;
  final String plainLyrics;
  final double? firstTimeSec;
  final double? lastTimeSec;
  final int sungLineCount;
  final Map<String, bool> editions;
  final bool hasWordSync;
  double score = 0.0;
}

class _PlainLyricsCandidate {
  _PlainLyricsCandidate({
    required this.provider,
    required this.artistName,
    required this.trackName,
    required this.durationSec,
    required this.plainLyrics,
    required this.lineCount,
    required this.attribution,
    required this.editions,
  });

  final String provider;
  final String artistName;
  final String trackName;
  final double durationSec;
  final String plainLyrics;
  final int lineCount;
  final String attribution;
  final Map<String, bool> editions;
  double score = 0.0;
}

/// Direct on-device multi-provider lyrics engine ported from
/// `.skift_web-reference-only/includes/lyrics_providers.php` (v9) and
/// `.skift_web-reference-only/assets/js/lyrics-engine.js`, optimized for
/// low-latency mobile playback:
/// - L1 bounded LRU memory cache + in-flight request deduplication + L2 disk cache
/// - Phase 0: Local sidecar `.lrc` file (for Local Vault tracks)
/// - Tier 1 (Fast-First Race): LRCLIB (`/api/get`, `/api/search`) + BetterLyrics /
///   LyricsPlus v2 word-sync mirrors (`binimum.org`, `atomix.one`) with early
///   resolution & `CancelToken` cancellation of slow tails
/// - Tier 2 (Fallback Synced Race, only if Tier 1 finds no synced match):
///   Pipelined Kugou, NetEase 163, and LrcCx with early return
/// - Phase 3B (Plain Fallback): Parallel YouTube Music native (`MPLYt_...`) +
///   Lyrics.ovh direct + parallel `/suggest` fallback
/// - Phase 4: Bounded optional Skift Web PHP backend fallback with cooldown
class DirectLyricsClient {
  DirectLyricsClient({
    required DirectYtMusicClient ytMusicClient,
    Dio? dio,
    bool enableDiskCache = true,
    bool Function()? isOfflineMode,
  })  : _ytMusic = ytMusicClient,
        _enableDiskCache = enableDiskCache,
        _isOfflineMode = isOfflineMode,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(milliseconds: 4500),
                receiveTimeout: const Duration(milliseconds: 6500),
                sendTimeout: const Duration(milliseconds: 4500),
                responseType: ResponseType.plain,
                headers: const <String, String>{
                  'User-Agent': 'Skift-Studio/2.5 (+https://larrbi.freedev.app)',
                  'Accept': 'application/json, text/plain, */*',
                },
                validateStatus: (status) => status != null && status < 600,
              ),
            );

  static const int _maxMemoryCacheEntries = 120;
  static const int _maxDiskCacheFiles = 120;
  static const Duration _negativeCacheTtl = Duration(seconds: 60);
  static const Duration _plainDiskCacheTtl = Duration(minutes: 5);
  static const Duration _hostCooldownDuration = Duration(seconds: 45);
  static const Duration _authBlockedCooldownDuration = Duration(minutes: 10);
  static const Duration _backendCooldownDuration = Duration(minutes: 2);

  final DirectYtMusicClient _ytMusic;
  final Dio _dio;
  final bool _enableDiskCache;
  final bool Function()? _isOfflineMode;

  final LinkedHashMap<String, LyricsDocument> _cache = LinkedHashMap();
  final Map<String, ({LyricsDocument doc, int expiresAtMs})> _negativeCache = {};
  final Map<String, Future<LyricsDocument>> _inFlight = {};
  final Set<String> _forceRefreshKeys = {};
  final Map<String, int> _hostCooldownUntilMs = {};
  final Map<String, int> _hostConsecutiveTimeouts = {};
  int _backendCooldownUntilMs = 0;
  Directory? _diskCacheDir;
  bool _diskCacheDisabled = false;

  static String _baseCacheKeyFor(MediaTrack track) {
    final vid = (track.videoId ?? '').trim();
    if (vid.isNotEmpty) return 'vid:$vid';
    final localPath = track.localFilePath.trim();
    if (localPath.isNotEmpty) return 'loc:${localPath.toLowerCase()}';
    final cleanArtist = cleanSearchTerm(track.artist).toLowerCase();
    final cleanTitle = cleanSearchTerm(track.title).toLowerCase();
    return 'trk:$cleanArtist|$cleanTitle';
  }

  /// Track-identity cache key that coalesces minor duration metadata variance
  /// (<= 5s) into one shared entry while separating genuinely different audio
  /// cuts (e.g., 248s YouTube Music Video vs 227s Lossless FLAC album cut).
  static String cacheKeyFor(MediaTrack track, {int? durationOverrideSec}) {
    final base = _baseCacheKeyFor(track);
    if (durationOverrideSec != null && durationOverrideSec > 10) {
      final trackDur = track.durationSec;
      if (trackDur <= 0 || (durationOverrideSec - trackDur).abs() > 5) {
        final bucket = (durationOverrideSec / 5).round() * 5;
        return '$base:d$bucket';
      }
    }
    return base;
  }

  /// Synchronous L1 cache peek for instant zero-flicker UI hydration.
  LyricsDocument? peekCached(MediaTrack track, {int? durationOverrideSec}) {
    final key = cacheKeyFor(track, durationOverrideSec: durationOverrideSec);
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit;
    }
    return hit;
  }

  /// Clear cached entry (and any duration variants) for a track (used on Refresh).
  void evictTrack(MediaTrack track, {int? durationOverrideSec}) {
    final base = _baseCacheKeyFor(track);
    final exactKey = cacheKeyFor(track, durationOverrideSec: durationOverrideSec);
    final keysToEvict = <String>{
      base,
      exactKey,
      ..._cache.keys.where((k) => k == base || k.startsWith('$base:')),
      ..._negativeCache.keys.where((k) => k == base || k.startsWith('$base:')),
      ..._inFlight.keys.where((k) => k == base || k.startsWith('$base:')),
    };
    for (final k in keysToEvict) {
      _cache.remove(k);
      _negativeCache.remove(k);
      _inFlight.remove(k);
      _forceRefreshKeys.add(k);
      if (_enableDiskCache && !kIsWeb) {
        final dir = _diskCacheDir;
        if (dir != null) {
          try {
            final file = File(
              '${dir.path}${Platform.pathSeparator}${_diskFileNameForKey(k)}',
            );
            if (file.existsSync()) file.deleteSync();
          } catch (_) {}
        } else {
          unawaited(_deleteDiskCacheEntry(k));
        }
      }
    }
  }

  void _putMemoryCache(String key, LyricsDocument doc) {
    _cache.remove(key);
    _cache[key] = doc;
    while (_cache.length > _maxMemoryCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  /// Full multi-provider lyrics lookup for [track] with L1/L2 caching and
  /// in-flight request deduplication.
  Future<LyricsDocument> fetchLyricsForTrack(
    MediaTrack track, {
    int? durationOverrideSec,
    bool forceRefresh = false,
    SkiftApiClient? optionalBackend,
  }) async {
    if (track.isLive) return const LyricsDocument.empty();

    final key = cacheKeyFor(track, durationOverrideSec: durationOverrideSec);
    final baseKey = _baseCacheKeyFor(track);
    final wasEvicted =
        _forceRefreshKeys.remove(key) | _forceRefreshKeys.remove(baseKey);
    final effectiveForceRefresh = forceRefresh || wasEvicted;

    if (!effectiveForceRefresh) {
      final memHit = _cache.remove(key);
      if (memHit != null) {
        _cache[key] = memHit;
        return memHit;
      }

      final running = _inFlight[key];
      if (running != null) {
        return running;
      }

      final neg = _negativeCache[key];
      if (neg != null) {
        if (DateTime.now().millisecondsSinceEpoch < neg.expiresAtMs) {
          return neg.doc;
        }
        _negativeCache.remove(key);
      }
    } else {
      _cache.remove(key);
      _negativeCache.remove(key);
      _inFlight.remove(key);
    }

    final future = _resolveTrackLyrics(
      track,
      key: key,
      durationOverrideSec: durationOverrideSec,
      forceRefresh: effectiveForceRefresh,
      optionalBackend: optionalBackend,
    );
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
      }
    }
  }

  Future<LyricsDocument> _resolveTrackLyrics(
    MediaTrack track, {
    required String key,
    int? durationOverrideSec,
    required bool forceRefresh,
    SkiftApiClient? optionalBackend,
  }) async {
    // Phase 0: Check local sidecar `.lrc` file next to local audio files
    if (!kIsWeb && track.localFilePath.trim().isNotEmpty) {
      final sidecar = await _tryReadLocalSidecarLrc(
        track.localFilePath,
        artist: track.artist,
        title: track.title,
      );
      if (sidecar != null && sidecar.found) {
        _putMemoryCache(key, sidecar);
        return sidecar;
      }
    }

    // L2: Fast persistent on-device cache hit (~1-3ms, zero network round-trips)
    if (!forceRefresh && _enableDiskCache && !kIsWeb) {
      final diskHit = await _readDiskCacheEntry(key);
      if (diskHit != null && (diskHit.found || diskHit.instrumental)) {
        _putMemoryCache(key, diskHit);
        return diskHit;
      }
    }

    if (_isOfflineMode?.call() ?? false) {
      return const LyricsDocument.empty();
    }

    final rawArtist = track.artist.trim();
    final rawTitle = track.title.trim();
    final effectiveDurSec =
        (durationOverrideSec != null && durationOverrideSec > 0)
            ? durationOverrideSec.toDouble()
            : track.durationSec.toDouble();

    final doc = await fetchLyrics(
      artist: rawArtist,
      title: rawTitle,
      videoId: track.videoId,
      durationSec: effectiveDurSec,
      optionalBackend: optionalBackend,
    );

    if (doc.found || doc.instrumental) {
      _putMemoryCache(key, doc);
      _negativeCache.remove(key);
      if (_enableDiskCache && !kIsWeb) {
        unawaited(_writeDiskCacheEntry(key, doc));
      }
    } else {
      final now = DateTime.now().millisecondsSinceEpoch;
      _negativeCache.removeWhere((_, entry) => entry.expiresAtMs <= now);
      if (_negativeCache.length >= _maxMemoryCacheEntries) {
        _negativeCache.remove(_negativeCache.keys.first);
      }
      _negativeCache[key] = (
        doc: doc,
        expiresAtMs:
            DateTime.now().millisecondsSinceEpoch + _negativeCacheTtl.inMilliseconds,
      );
    }
    return doc;
  }

  /// Core fast-first multi-provider waterfall matching `handle_lyrics_get`.
  Future<LyricsDocument> fetchLyrics({
    required String artist,
    required String title,
    String? videoId,
    double durationSec = 0.0,
    bool forcePlainOnly = false,
    SkiftApiClient? optionalBackend,
  }) async {
    var cleanArtist = cleanSearchTerm(artist);
    var cleanTrack = cleanSearchTerm(title);
    if (cleanArtist.isEmpty && cleanTrack.isEmpty) {
      return const LyricsDocument.empty();
    }

    // Handle combined "Artist - Title" inside title when artist is unknown/generic
    final artistLow = cleanArtist.toLowerCase();
    if ((cleanArtist.isEmpty ||
            artistLow == 'unknown artist' ||
            artistLow == 'local audio') &&
        cleanTrack.contains(' - ')) {
      final split = _splitArtistTrack(cleanTrack);
      if (split != null) {
        cleanArtist = cleanSearchTerm(split.$1);
        cleanTrack = cleanSearchTerm(split.$2);
      }
    }

    final fullTitleStr = '$artist $title';
    if (isInstrumentalOnlyTrack(fullTitleStr)) {
      return const LyricsDocument.empty(instrumental: true);
    }

    final reqEditions = extractEditions(fullTitleStr);
    final skipSynced =
        forcePlainOnly || isWarpedNonSyncableTrack(fullTitleStr) || reqEditions['remix'] == true;

    final baseTrack = skipSynced ? stripRemixTags(cleanTrack) : cleanTrack;
    final coreTrack = stripFeat(baseTrack).isNotEmpty ? stripFeat(baseTrack) : baseTrack;
    final primaryQ = [cleanArtist, baseTrack].where((s) => s.isNotEmpty).join(' ').trim();
    final coreQ = [cleanArtist, coreTrack].where((s) => s.isNotEmpty).join(' ').trim();
    final targetTrackName = coreTrack.isNotEmpty ? coreTrack : cleanTrack;

    final reqAllTokens = LyricsDocument.tokenizeForMatching(
      '$cleanArtist $cleanTrack $coreTrack',
    );
    final reqArtistTokens = LyricsDocument.tokenizeForMatching(cleanArtist);
    final reqTrackTokens = LyricsDocument.tokenizeForMatching(targetTrackName);

    final verified = <_VerifiedSyncedCandidate>[];
    final plainPool = <_PlainLyricsCandidate>[];
    var confirmedInstrumental = false;

    void ingestCandidate(RawLyricsCandidate item) {
      final candEditions = extractEditions(
        '${item.artistName} ${item.trackName} ${item.albumName}',
      );
      if (candEditions['tribute'] == true && reqEditions['tribute'] != true) {
        return;
      }
      if (!matchesRequestedSong(
        candArtistRaw: item.artistName,
        candTitleRaw: item.trackName,
        candDurSec: item.durationSec,
        reqArtistTokens: reqArtistTokens,
        reqTrackTokens: reqTrackTokens,
        reqAllTokens: reqAllTokens,
        reqDurationSec: skipSynced ? 0.0 : durationSec,
      )) {
        return;
      }

      // Collect verified plain-text candidates for fallback
      var rawPlainItem = item.plainLyrics.trim();
      if (rawPlainItem.isEmpty && item.syncedLyrics.isNotEmpty) {
        rawPlainItem = LyricsDocument.lrcToPlain(item.syncedLyrics);
      }
      if (rawPlainItem.isNotEmpty && candEditions['remix'] != true) {
        final cleanedPlain = LyricsDocument.sanitizePlainLyrics(
          rawPlainItem,
          artist: cleanArtist,
          track: targetTrackName,
        );
        final lineCount = cleanedPlain
            .split('\n')
            .where((l) => l.trim().isNotEmpty)
            .length;
        if (lineCount >= 3 && cleanedPlain.length >= 30) {
          plainPool.add(
            _PlainLyricsCandidate(
              provider: item.provider,
              artistName: item.artistName,
              trackName: item.trackName,
              durationSec: item.durationSec,
              plainLyrics: cleanedPlain,
              lineCount: lineCount,
              attribution: '',
              editions: candEditions,
            ),
          );
        }
      }

      if (skipSynced || candEditions['remix'] == true || item.syncedLyrics.isEmpty) {
        return;
      }

      var itDur = item.durationSec;
      if (durationSec > 35.0 && itDur > 15.0) {
        if (itDur > 900.0 && durationSec < 600.0) return;
        if ((itDur - durationSec) > 42.0) return;
        if ((durationSec - itDur) > 210.0) return;
      }

      var parsedLines = LyricsDocument.parseLrc(
        item.syncedLyrics,
        artist: cleanArtist,
        track: targetTrackName,
      );
      if (item.wordSync.isNotEmpty && parsedLines.isNotEmpty) {
        parsedLines = LyricsDocument.attachWordSync(parsedLines, item.wordSync);
      }

      final sungLines = parsedLines.where((l) => !l.isInstrumental).toList();
      if (sungLines.length < 4) return;
      final firstSec = sungLines.first.timestamp.inMilliseconds / 1000.0;
      final lastSec = sungLines.last.timestamp.inMilliseconds / 1000.0;
      if ((lastSec - firstSec) < 10.0) return;

      if (itDur <= 0.0) {
        itDur = lastSec + 10.0;
        if (durationSec > 35.0 && itDur > 15.0) {
          if ((itDur - durationSec) > 42.0 || (durationSec - itDur) > 210.0) {
            return;
          }
        }
      }

      final cleanPlainForSynced = item.plainLyrics.trim().isNotEmpty
          ? LyricsDocument.sanitizePlainLyrics(
              item.plainLyrics,
              artist: cleanArtist,
              track: targetTrackName,
            )
          : LyricsDocument.lrcToPlain(item.syncedLyrics);

      verified.add(
        _VerifiedSyncedCandidate(
          provider: item.provider,
          artistName: item.artistName,
          trackName: item.trackName,
          durationSec: itDur,
          lines: parsedLines,
          plainLyrics: cleanPlainForSynced,
          firstTimeSec: firstSec,
          lastTimeSec: lastSec,
          sungLineCount: sungLines.length,
          editions: candEditions,
          hasWordSync: parsedLines.any((l) => l.hasWords),
        ),
      );
    }

    bool hasStrongSyncedMatch() {
      for (final c in verified) {
        final editionMismatch =
            (c.editions['acoustic'] != reqEditions['acoustic']) ||
                (c.editions['live'] != reqEditions['live']) ||
                (c.editions['cover'] == true && reqEditions['cover'] != true);
        if (editionMismatch) continue;
        final durOk = durationSec <= 15.0 ||
            c.durationSec <= 15.0 ||
            (c.durationSec - durationSec).abs() <= 6.0;
        if (durOk) return true;
      }
      return false;
    }

    bool ingestLrclibResponse(String lKey, _HttpResult res) {
      if (!res.isOk) return false;
      final decoded = _tryDecodeJson(res.body);
      final items = lKey == 'lrclib_exact'
          ? (decoded is Map<String, dynamic> ? [decoded] : const <dynamic>[])
          : (decoded is List ? decoded : const <dynamic>[]);
      var ingestedWordSync = false;
      for (final it in items) {
        if (it is! Map<String, dynamic>) continue;
        final synced = (it['syncedLyrics'] ?? '').toString();
        final plain = (it['plainLyrics'] ?? '').toString();
        final lyricsfile = (it['lyricsfile'] ?? '').toString();
        if (it['instrumental'] == true &&
            synced.isEmpty &&
            plain.isEmpty &&
            lyricsfile.isEmpty) {
          confirmedInstrumental = true;
          continue;
        }

        final artistName = (it['artistName'] ?? '').toString();
        final trackName = (it['trackName'] ?? '').toString();
        final albumName = (it['albumName'] ?? '').toString();
        final durSec = _toDouble(it['duration']);

        // LRCLIB now ships Apple/Musixmatch word-by-word timing inside its
        // `lyricsfile` YAML payload (`hasWordSync: true`). Parse it directly so
        // word-sync works reliably even when BetterLyrics is auth-gated.
        if (lyricsfile.isNotEmpty) {
          final parsedLf = parseLrclibLyricsfile(
            lyricsfile,
            artistName: artistName,
            trackName: trackName,
            albumName: albumName,
            durationSec: durSec,
            plainFallback: plain,
          );
          if (parsedLf != null) {
            final beforeWs = verified.any((v) => v.hasWordSync);
            ingestCandidate(parsedLf);
            if (parsedLf.wordSync.isNotEmpty &&
                (!beforeWs ||
                    verified.any(
                      (v) => v.provider == 'lrclib' && v.hasWordSync,
                    ))) {
              if (verified.any(
                (v) => v.provider == 'lrclib' && v.hasWordSync,
              )) {
                ingestedWordSync = true;
              }
            }
            // If `lyricsfile` already delivered word-sync, skip duplicating the
            // lower-fidelity line-only LRC from the exact same LRCLIB entry.
            if (parsedLf.wordSync.isNotEmpty) {
              continue;
            }
          }
        }

        ingestCandidate(
          RawLyricsCandidate(
            provider: 'lrclib',
            artistName: artistName,
            trackName: trackName,
            albumName: albumName,
            durationSec: durSec,
            syncedLyrics: synced,
            plainLyrics: plain,
          ),
        );
      }
      return ingestedWordSync;
    }

    // -------------------------------------------------------------------------
    // TIER 1: BetterLyrics-first parallel race (BetterLyrics TTML + LyricsPlus
    // v2 word-sync mirrors + LRCLIB). Always prioritizes BetterLyrics word-sync
    // and gives BetterLyrics / word-sync providers a generous grace window
    // before settling on line-only LRCLIB.
    // -------------------------------------------------------------------------
    if (!skipSynced) {
      final tier1Cancel = CancelToken();
      final tier1Done = Completer<void>();
      Timer? graceTimer;
      Timer? budgetTimer;
      var pendingTier1 = 0;
      var pendingBetterLyrics = 0;
      var pendingWordSync = 0;
      var gotBetterLyricsWordSync = false;
      var gotAnyWordSync = false;

      void finishTier1() {
        if (tier1Done.isCompleted) return;
        graceTimer?.cancel();
        budgetTimer?.cancel();
        tier1Done.complete();
        if (!tier1Cancel.isCancelled) {
          tier1Cancel.cancel('tier1_resolved');
        }
      }

      void onTier1TaskSettled({
        bool isBetterLyricsTask = false,
        bool isWordSyncTask = false,
      }) {
        pendingTier1--;
        if (isBetterLyricsTask) pendingBetterLyrics--;
        if (isWordSyncTask) pendingWordSync--;
        if (tier1Done.isCompleted) return;

        if (gotBetterLyricsWordSync && hasStrongSyncedMatch()) {
          // BetterLyrics word-by-word karaoke arrived — top priority winner!
          finishTier1();
          return;
        }
        if (gotAnyWordSync && hasStrongSyncedMatch()) {
          if (pendingBetterLyrics <= 0) {
            // Word-sync arrived and BetterLyrics already settled — return now.
            finishTier1();
            return;
          }
          // Give BetterLyrics a short 750ms window to upgrade LyricsPlus/LRCLIB word-sync.
          graceTimer?.cancel();
          graceTimer = Timer(const Duration(milliseconds: 750), finishTier1);
          return;
        }
        if (hasStrongSyncedMatch()) {
          if (pendingWordSync <= 0) {
            // LRCLIB synced matched and all word-sync providers have finished.
            finishTier1();
            return;
          }
          // Give word-sync providers up to 1100ms to arrive and upgrade line-only LRCLIB.
          graceTimer ??= Timer(const Duration(milliseconds: 1100), finishTier1);
        }
        if (pendingTier1 <= 0) {
          finishTier1();
        }
      }

      void launchTier1(
        Future<void> Function() task, {
        bool isBetterLyricsTask = false,
        bool isWordSyncTask = false,
      }) {
        pendingTier1++;
        if (isBetterLyricsTask) pendingBetterLyrics++;
        if (isWordSyncTask) pendingWordSync++;
        task().whenComplete(
          () => onTier1TaskSettled(
            isBetterLyricsTask: isBetterLyricsTask,
            isWordSyncTask: isWordSyncTask,
          ),
        );
      }

      // 1a. BetterLyrics primary TTML word-by-word API (skipped automatically
      //     when cooled down after 401/403 auth-gate responses).
      if (coreTrack.isNotEmpty && cleanArtist.isNotEmpty) {
        const betterLyricsUrl = 'https://lyrics-api.boidu.dev/getLyrics';
        if (!_isHostOnCooldown(betterLyricsUrl)) {
          final blParams = <String, dynamic>{
            's': coreTrack,
            'a': cleanArtist,
            if (durationSec > 10.0) 'd': durationSec.round().toString(),
          };
          launchTier1(
            () async {
              final res = await _get(
                betterLyricsUrl,
                queryParameters: blParams,
                headers: const <String, String>{
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0 Mobile Safari/537.36',
                  'Accept': 'application/json',
                },
                timeoutMs: 4000,
                cancelToken: tier1Cancel,
              );
              if (!res.isOk) return;
              final parsed = parseBetterLyricsTtmlPayload(
                res.body,
                fallbackTrack: targetTrackName,
                fallbackArtist: cleanArtist,
                fallbackDurationSec: durationSec,
              );
              if (parsed != null) {
                ingestCandidate(parsed);
                if (verified.any(
                  (v) => v.provider == 'betterlyrics' && v.hasWordSync,
                )) {
                  gotBetterLyricsWordSync = true;
                  gotAnyWordSync = true;
                }
              }
            },
            isBetterLyricsTask: true,
            isWordSyncTask: true,
          );
        }
      }

      if (cleanArtist.isNotEmpty && coreTrack.isNotEmpty) {
        final exactParams = <String, dynamic>{
          'artist_name': cleanArtist,
          'track_name': coreTrack,
          if (durationSec > 10.0) 'duration': durationSec.round(),
        };
        launchTier1(() async {
          final res = await _get(
            'https://lrclib.net/api/get',
            queryParameters: exactParams,
            timeoutMs: 5000,
            cancelToken: tier1Cancel,
          );
          if (ingestLrclibResponse('lrclib_exact', res)) {
            gotAnyWordSync = true;
          }
        });
      }

      if (primaryQ.isNotEmpty) {
        launchTier1(() async {
          final res = await _get(
            'https://lrclib.net/api/search',
            queryParameters: {'q': primaryQ},
            timeoutMs: 6000,
            cancelToken: tier1Cancel,
          );
          if (ingestLrclibResponse('lrclib_primary', res)) {
            gotAnyWordSync = true;
          }
        });
      }

      if (coreQ.isNotEmpty && coreQ.toLowerCase() != primaryQ.toLowerCase()) {
        launchTier1(() async {
          final res = await _get(
            'https://lrclib.net/api/search',
            queryParameters: {'q': coreQ},
            timeoutMs: 6000,
            cancelToken: tier1Cancel,
          );
          if (ingestLrclibResponse('lrclib_core', res)) {
            gotAnyWordSync = true;
          }
        });
      }

      if (coreTrack.isNotEmpty && cleanArtist.isNotEmpty) {
        final lpParams = <String, dynamic>{
          'title': coreTrack,
          'artist': cleanArtist,
          if (durationSec > 10.0) 'duration': durationSec.round().toString(),
          'source': 'apple,lyricsplus,musixmatch,spotify',
        };
        for (final mirror in const [
          'https://lyricsplus.binimum.org/v2/lyrics/get',
        ]) {
          if (_isHostOnCooldown(mirror)) continue;
          launchTier1(
            () async {
              final res = await _get(
                mirror,
                queryParameters: lpParams,
                timeoutMs: 5500,
                cancelToken: tier1Cancel,
              );
              if (!res.isOk || gotBetterLyricsWordSync) return;
              final parsed = parseLyricsPlusPayload(
                res.body,
                fallbackTrack: targetTrackName,
                fallbackArtist: cleanArtist,
                fallbackDurationSec: durationSec,
              );
              if (parsed != null) {
                ingestCandidate(parsed);
                if (verified.any((v) => v.provider == 'lyricsplus' && v.hasWordSync)) {
                  gotAnyWordSync = true;
                }
              }
            },
            isWordSyncTask: true,
          );
        }
      }

      if (pendingTier1 > 0) {
        budgetTimer = Timer(const Duration(milliseconds: 6500), finishTier1);
        await tier1Done.future;
      }

      if (verified.isNotEmpty) {
        return _buildBestSyncedDocument(
          verified: verified,
          cleanArtist: cleanArtist,
          cleanTrack: cleanTrack,
          targetTrackName: targetTrackName,
          durationSec: durationSec,
          reqEditions: reqEditions,
        );
      }

      // -----------------------------------------------------------------------
      // TIER 2: Secondary synced providers (pipelined Kugou, NetEase, LrcCx).
      // Only runs when Tier 1 returned zero synced matches!
      // -----------------------------------------------------------------------
      final tier2Cancel = CancelToken();
      final tier2Done = Completer<void>();
      Timer? tier2Grace;
      Timer? tier2Budget;
      var pendingTier2 = 0;

      void finishTier2() {
        if (tier2Done.isCompleted) return;
        tier2Grace?.cancel();
        tier2Budget?.cancel();
        tier2Done.complete();
        if (!tier2Cancel.isCancelled) {
          tier2Cancel.cancel('tier2_resolved');
        }
      }

      void onTier2Settled() {
        pendingTier2--;
        if (tier2Done.isCompleted) return;
        if (verified.isNotEmpty) {
          tier2Grace ??= Timer(const Duration(milliseconds: 220), finishTier2);
        }
        if (pendingTier2 <= 0) {
          finishTier2();
        }
      }

      void launchTier2(Future<void> Function() task) {
        pendingTier2++;
        task().whenComplete(onTier2Settled);
      }

      // 2A. LrcCx JSON API
      if (coreTrack.isNotEmpty && !_isHostOnCooldown('https://api.lrc.cx')) {
        launchTier2(() async {
          final cxRes = await _get(
            'https://api.lrc.cx/jsonapi',
            queryParameters: {
              'title': coreTrack,
              if (cleanArtist.isNotEmpty) 'artist': cleanArtist,
            },
            timeoutMs: 4500,
            cancelToken: tier2Cancel,
          );
          if (!cxRes.isOk) return;
          final cxDecoded = _tryDecodeJson(cxRes.body);
          final cxItems = cxDecoded is List
              ? cxDecoded
              : (cxDecoded is Map<String, dynamic>
                  ? [cxDecoded]
                  : const <dynamic>[]);
          for (final cx in cxItems.take(6)) {
            if (cx is! Map<String, dynamic>) continue;
            final cxArtist = (cx['artist'] ?? '').toString().trim();
            final cxTitle = (cx['title'] ?? '').toString().trim();
            final cxLrc = (cx['lrc'] ?? cx['lyrics'] ?? '').toString().trim();
            if (cxArtist.isEmpty || cxTitle.isEmpty || cxLrc.isEmpty) continue;
            var cxDur = _toDouble(cx['duration']);
            if (cxDur > 2000.0) cxDur /= 1000.0;
            final isTimed = _timedTagRe.hasMatch(cxLrc);
            final cxPlain = isTimed
                ? ''
                : cxLrc.replaceFirst(_lrcCxTextPrefixRe, '').trim();
            ingestCandidate(
              RawLyricsCandidate(
                provider: 'lrccx',
                artistName: cxArtist,
                trackName: cxTitle,
                albumName: (cx['album'] ?? '').toString().trim(),
                durationSec: cxDur,
                syncedLyrics: isTimed ? cxLrc : '',
                plainLyrics: cxPlain,
              ),
            );
          }
        });
      }

      // 2B. Kugou pipelined search -> top-2 LRC downloads
      final kugouKeyword = (cleanArtist.isNotEmpty && coreTrack.isNotEmpty)
          ? '$cleanArtist $coreTrack'
          : primaryQ;
      if (kugouKeyword.isNotEmpty && !_isHostOnCooldown('https://krcs.kugou.com')) {
        launchTier2(() async {
          final durMs =
              durationSec > 10.0 ? (durationSec * 1000).round() : 210000;
          final kgRes = await _get(
            'https://krcs.kugou.com/search',
            queryParameters: {
              'ver': 1,
              'man': 'yes',
              'client': 'mobi',
              'keyword': kugouKeyword,
              'duration': durMs,
              'hash': '',
            },
            timeoutMs: 4200,
            cancelToken: tier2Cancel,
          );
          if (!kgRes.isOk || tier2Cancel.isCancelled) return;
          final kgJson = _tryDecodeJson(kgRes.body);
          final kgCands =
              kgJson is Map<String, dynamic> && kgJson['candidates'] is List
                  ? kgJson['candidates'] as List
                  : const <dynamic>[];
          final validKg = <({
            String id,
            String accesskey,
            String artist,
            String track,
            double dur,
            double kgScore,
          })>[];
          for (final kc in kgCands) {
            if (kc is! Map<String, dynamic>) continue;
            final id = (kc['id'] ?? '').toString();
            final accessKey = (kc['accesskey'] ?? '').toString();
            if (id.isEmpty || accessKey.isEmpty) continue;
            final kArtist = (kc['singer'] ?? '').toString();
            final kSong = (kc['song'] ?? '').toString();
            final kDur = _toDouble(kc['duration']) / 1000.0;
            if (!matchesRequestedSong(
              candArtistRaw: kArtist,
              candTitleRaw: kSong,
              candDurSec: kDur,
              reqArtistTokens: reqArtistTokens,
              reqTrackTokens: reqTrackTokens,
              reqAllTokens: reqAllTokens,
              reqDurationSec: durationSec,
            )) {
              continue;
            }
            validKg.add((
              id: id,
              accesskey: accessKey,
              artist: kArtist,
              track: kSong,
              dur: kDur,
              kgScore: _toDouble(kc['score']),
            ),);
          }
          if (validKg.isEmpty) return;
          validKg.sort((a, b) {
            if (durationSec > 10.0) {
              final da = (a.dur - durationSec).abs();
              final db = (b.dur - durationSec).abs();
              if ((da - db).abs() > 1.5) return da.compareTo(db);
            }
            return b.kgScore.compareTo(a.kgScore);
          });
          await Future.wait(
            validKg.take(2).map((vk) async {
              final dlRes = await _get(
                'https://lyrics.kugou.com/download',
                queryParameters: {
                  'ver': 1,
                  'client': 'pc',
                  'id': vk.id,
                  'accesskey': vk.accesskey,
                  'fmt': 'lrc',
                  'charset': 'utf8',
                },
                timeoutMs: 4200,
                cancelToken: tier2Cancel,
              );
              if (!dlRes.isOk) return;
              final dlJson = _tryDecodeJson(dlRes.body);
              if (dlJson is! Map<String, dynamic>) return;
              final b64 = (dlJson['content'] ?? '').toString().trim();
              if (b64.isEmpty) return;
              try {
                final lrcRaw =
                    utf8.decode(base64Decode(b64), allowMalformed: true);
                if (lrcRaw.trim().isNotEmpty) {
                  ingestCandidate(
                    RawLyricsCandidate(
                      provider: 'kugou',
                      artistName: vk.artist,
                      trackName: vk.track,
                      albumName: '',
                      durationSec: vk.dur,
                      syncedLyrics: lrcRaw,
                      plainLyrics: '',
                    ),
                  );
                }
              } catch (_) {}
            }),
          );
        });
      }

      // 2C. NetEase 163 pipelined search -> top-2 LRC downloads
      if (coreQ.isNotEmpty && !_isHostOnCooldown('https://music.163.com')) {
        launchTier2(() async {
          final neRes = await _get(
            'https://music.163.com/api/search/get',
            queryParameters: {'s': coreQ, 'type': 1, 'limit': 6},
            headers: const {'Referer': 'https://music.163.com/'},
            timeoutMs: 4200,
            cancelToken: tier2Cancel,
          );
          if (!neRes.isOk || tier2Cancel.isCancelled) return;
          final neJson = _tryDecodeJson(neRes.body);
          final neResult =
              neJson is Map<String, dynamic> ? neJson['result'] : null;
          final neSongs =
              neResult is Map<String, dynamic> && neResult['songs'] is List
                  ? neResult['songs'] as List
                  : const <dynamic>[];
          final validNe = <({
            int id,
            String artist,
            String track,
            String album,
            double dur,
          })>[];
          for (final ns in neSongs) {
            if (ns is! Map<String, dynamic>) continue;
            final id = _toInt(ns['id']);
            if (id <= 0) continue;
            final artistsList = ns['artists'] is List
                ? ns['artists'] as List
                : const <dynamic>[];
            final nArtists = artistsList
                .whereType<Map<String, dynamic>>()
                .map((a) => (a['name'] ?? '').toString().trim())
                .where((n) => n.isNotEmpty)
                .toList();
            final nArtistStr = nArtists.join(', ');
            final nTitle = (ns['name'] ?? '').toString();
            final nDur = _toDouble(ns['duration']) / 1000.0;
            if (!matchesRequestedSong(
              candArtistRaw: nArtistStr,
              candTitleRaw: nTitle,
              candDurSec: nDur,
              reqArtistTokens: reqArtistTokens,
              reqTrackTokens: reqTrackTokens,
              reqAllTokens: reqAllTokens,
              reqDurationSec: durationSec,
            )) {
              continue;
            }
            final albumMap = ns['album'];
            validNe.add((
              id: id,
              artist: nArtistStr,
              track: nTitle,
              album: albumMap is Map<String, dynamic>
                  ? (albumMap['name'] ?? '').toString()
                  : '',
              dur: nDur,
            ),);
          }
          if (validNe.isEmpty) return;
          if (durationSec > 10.0) {
            validNe.sort(
              (a, b) => (a.dur - durationSec)
                  .abs()
                  .compareTo((b.dur - durationSec).abs()),
            );
          }
          await Future.wait(
            validNe.take(2).map((vn) async {
              final dlRes = await _get(
                'https://music.163.com/api/song/lyric',
                queryParameters: {'os': 'pc', 'id': vn.id, 'lv': -1},
                headers: const {'Referer': 'https://music.163.com/'},
                timeoutMs: 4200,
                cancelToken: tier2Cancel,
              );
              if (!dlRes.isOk) return;
              final neLrcJson = _tryDecodeJson(dlRes.body);
              if (neLrcJson is! Map<String, dynamic>) return;
              final lrcObj = neLrcJson['lrc'];
              final lrcRaw = lrcObj is Map<String, dynamic>
                  ? (lrcObj['lyric'] ?? '').toString()
                  : '';
              if (lrcRaw.trim().isNotEmpty) {
                final hasTimeTags = _timedTagRe.hasMatch(lrcRaw);
                ingestCandidate(
                  RawLyricsCandidate(
                    provider: 'netease',
                    artistName: vn.artist,
                    trackName: vn.track,
                    albumName: vn.album,
                    durationSec: vn.dur,
                    syncedLyrics: hasTimeTags ? lrcRaw : '',
                    plainLyrics: hasTimeTags ? '' : lrcRaw,
                  ),
                );
              }
            }),
          );
        });
      }

      if (pendingTier2 > 0) {
        tier2Budget = Timer(const Duration(milliseconds: 5500), finishTier2);
        await tier2Done.future;
      }

      if (verified.isNotEmpty) {
        return _buildBestSyncedDocument(
          verified: verified,
          cleanArtist: cleanArtist,
          cleanTrack: cleanTrack,
          targetTrackName: targetTrackName,
          durationSec: durationSec,
          reqEditions: reqEditions,
        );
      }
    } else if (primaryQ.isNotEmpty) {
      // Plain-only track (remix/slowed/reverb): quick LRCLIB search for plain lyrics
      final lrclibPlainRes = await _get(
        'https://lrclib.net/api/search',
        queryParameters: {'q': primaryQ},
        timeoutMs: 2400,
      );
      ingestLrclibResponse('lrclib_primary', lrclibPlainRes);
    }

    // -------------------------------------------------------------------------
    // PHASE 3B: Fast Plain-Text Fallback (YouTube Music Native MPLYt_ +
    // Lyrics.ovh direct + LRCLIB/NetEase plain). Early-returns on strong hit!
    // -------------------------------------------------------------------------
    final validVid = (videoId ?? '').trim();
    final plainCancel = CancelToken();
    final plainDone = Completer<void>();
    Timer? plainBudget;
    var pendingPlain = 0;

    void finishPlain() {
      if (plainDone.isCompleted) return;
      plainBudget?.cancel();
      plainDone.complete();
      if (!plainCancel.isCancelled) {
        plainCancel.cancel('plain_resolved');
      }
    }

    void onPlainSettled({bool strongHit = false}) {
      pendingPlain--;
      if (plainDone.isCompleted) return;
      if (strongHit || pendingPlain <= 0) {
        finishPlain();
      }
    }

    if (DirectYtMusicClient.isValidVideoId(validVid)) {
      pendingPlain++;
      () async {
        var gotYtm = false;
        try {
          final ytmNative = await _ytMusic
              .fetchNativeLyrics(validVid)
              .timeout(const Duration(milliseconds: 2600));
          if (ytmNative != null && ytmNative.plainLyrics.isNotEmpty) {
            final cleaned = LyricsDocument.sanitizePlainLyrics(
              ytmNative.plainLyrics,
              artist: cleanArtist,
              track: targetTrackName,
            );
            final lc =
                cleaned.split('\n').where((l) => l.trim().isNotEmpty).length;
            if (lc >= 3 && cleaned.length >= 30) {
              plainPool.add(
                _PlainLyricsCandidate(
                  provider: 'ytmusic',
                  artistName: cleanArtist,
                  trackName: targetTrackName,
                  durationSec: durationSec,
                  plainLyrics: cleaned,
                  lineCount: lc,
                  attribution: ytmNative.attribution,
                  editions: reqEditions,
                ),
              );
              gotYtm = true;
            }
          }
        } catch (_) {}
        onPlainSettled(strongHit: gotYtm);
      }();
    }

    if (plainPool.isEmpty && !_isHostOnCooldown('https://api.lyrics.ovh')) {
      pendingPlain++;
      () async {
        var gotOvh = false;
        try {
          final ovhCandidates = await _fetchLyricsOvhFallback(
            cleanArtist: cleanArtist,
            coreTrack: targetTrackName,
            searchQ: coreQ.isNotEmpty ? coreQ : primaryQ,
            reqArtistTokens: reqArtistTokens,
            reqTrackTokens: reqTrackTokens,
            reqAllTokens: reqAllTokens,
            durationSec: skipSynced ? 0.0 : durationSec,
            cancelToken: plainCancel,
          );
          if (ovhCandidates.isNotEmpty) {
            plainPool.addAll(ovhCandidates);
            gotOvh = !DirectYtMusicClient.isValidVideoId(validVid);
          }
        } catch (_) {}
        onPlainSettled(strongHit: gotOvh);
      }();
    }

    if (pendingPlain > 0) {
      // If LRCLIB/NetEase already gave us plain text, cap extra wait to 900ms
      // so YTM native can still win when fast, without stalling playback.
      final budgetMs = plainPool.isNotEmpty ? 900 : 3000;
      plainBudget = Timer(Duration(milliseconds: budgetMs), finishPlain);
      await plainDone.future;
    }

    if (plainPool.isNotEmpty) {
      final normArtistP = cleanArtist.toLowerCase();
      final normTrackP = targetTrackName.toLowerCase();

      for (final pc in plainPool) {
        var ps = 200.0;
        final pa = pc.artistName.toLowerCase();
        final pt = pc.trackName.toLowerCase();
        if (normArtistP.isNotEmpty &&
            (pa == normArtistP ||
                pa.contains(normArtistP) ||
                normArtistP.contains(pa))) {
          ps += 110.0;
        }
        if (normTrackP.isNotEmpty &&
            (pt == normTrackP || pt.contains(normTrackP))) {
          ps += 110.0;
        }
        if (pc.editions['acoustic'] != reqEditions['acoustic']) {
          ps -= reqEditions['acoustic'] == true ? 80.0 : 180.0;
        }
        if (pc.editions['live'] != reqEditions['live']) {
          ps -= reqEditions['live'] == true ? 80.0 : 180.0;
        }
        if (pc.editions['cover'] == true && reqEditions['cover'] != true) {
          ps -= 240.0;
        }
        ps += (pc.lineCount * 1.6).clamp(0.0, 90.0);
        if (pc.provider == 'ytmusic') {
          ps += 220.0;
        } else if (pc.provider == 'lyricsovh') {
          ps += 32.0;
        } else if (pc.provider == 'lrclib') {
          ps += 28.0;
        } else if (pc.provider == 'netease') {
          ps += 14.0;
        }
        pc.score = ps;
      }

      plainPool.sort((a, b) => b.score.compareTo(a.score));
      final bestPlain = plainPool.first;

      return LyricsDocument(
        found: true,
        source: bestPlain.provider,
        syncedLines: const [],
        plainLyrics: bestPlain.plainLyrics,
        attribution: bestPlain.attribution,
        matchedArtist:
            bestPlain.artistName.isNotEmpty ? bestPlain.artistName : cleanArtist,
        matchedTrack:
            bestPlain.trackName.isNotEmpty ? bestPlain.trackName : cleanTrack,
        matchedDurationSec: bestPlain.durationSec,
        providersChecked:
            plainPool.map((p) => p.provider).toSet().toList(growable: false),
      );
    }

    // -------------------------------------------------------------------------
    // PHASE 4: Bounded optional Skift Web PHP backend fallback with cooldown
    // -------------------------------------------------------------------------
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (optionalBackend != null && nowMs >= _backendCooldownUntilMs) {
      try {
        final backendDoc = await optionalBackend
            .fetchLyrics(
              artist: cleanArtist,
              track: targetTrackName,
              videoId: videoId,
              durationSec: durationSec.round(),
            )
            .timeout(const Duration(milliseconds: 1500));
        if (backendDoc.found) return backendDoc;
      } catch (_) {
        // Cool down unreachable local backend so subsequent tracks never stall.
        _backendCooldownUntilMs =
            nowMs + _backendCooldownDuration.inMilliseconds;
      }
    }

    return LyricsDocument.empty(
      instrumental: confirmedInstrumental,
      providersChecked: const [
        'betterlyrics',
        'lyricsplus',
        'lrclib',
        'kugou',
        'netease',
        'ytmusic',
        'lyricsovh',
      ],
    );
  }

  LyricsDocument _buildBestSyncedDocument({
    required List<_VerifiedSyncedCandidate> verified,
    required String cleanArtist,
    required String cleanTrack,
    required String targetTrackName,
    required double durationSec,
    required Map<String, bool> reqEditions,
  }) {
    final normArtist = cleanArtist.toLowerCase();
    final normTrack = targetTrackName.toLowerCase();

    for (final cand in verified) {
      var score = 1000.0;
      final itArtist = cand.artistName.toLowerCase();
      final itTrack = cand.trackName.toLowerCase();

      if (normArtist.isNotEmpty &&
          (itArtist == normArtist ||
              itArtist.contains(normArtist) ||
              normArtist.contains(itArtist))) {
        score += 110.0;
      }
      if (normTrack.isNotEmpty &&
          (itTrack == normTrack || itTrack.contains(normTrack))) {
        score += 110.0;
      }

      final ed = cand.editions;
      if (ed['acoustic'] != reqEditions['acoustic']) {
        score -= reqEditions['acoustic'] == true ? 220.0 : 480.0;
      }
      if (ed['live'] != reqEditions['live']) {
        score -= reqEditions['live'] == true ? 180.0 : 460.0;
      }
      if (ed['cover'] == true && reqEditions['cover'] != true) {
        score -= 520.0;
      }
      if (ed['remix'] == true && reqEditions['remix'] != true) {
        score -= 480.0;
      }
      if ((ed['sped'] == true && reqEditions['sped'] != true) ||
          (ed['slowed'] == true && reqEditions['slowed'] != true)) {
        score -= 500.0;
      }

      score += (cand.sungLineCount * 1.8).clamp(0.0, 90.0);

      final cDur = cand.durationSec;
      double? durAbsDiff;
      if (durationSec > 15.0 && cDur > 15.0) {
        final absDiff = (cDur - durationSec).abs();
        durAbsDiff = absDiff;
        if (absDiff <= 2.2) {
          score += 460.0;
        } else if (absDiff <= 4.5) {
          score += 340.0 - (absDiff * 20.0);
        } else if (absDiff <= 7.0) {
          score += 140.0 - (absDiff * 16.0);
        } else {
          // Strongly penalize mismatched edits (e.g. 227s album cut vs 248s
          // music video with intro) so out-of-sync cuts never override an exact
          // duration match.
          score -= (absDiff * 28.0).clamp(0.0, 560.0);
        }
      }

      if (durationSec > 25.0 &&
          cand.lastTimeSec != null &&
          cand.lastTimeSec! > (durationSec + 5.5)) {
        score -= ((cand.lastTimeSec! - durationSec) * 35.0).clamp(0.0, 550.0);
      }

      // Same-duration-cluster first-line median consensus
      if (cand.firstTimeSec != null && cDur > 15.0) {
        final clusterFirsts = <double>[];
        for (final peer in verified) {
          if (peer.firstTimeSec != null &&
              peer.durationSec > 15.0 &&
              (peer.durationSec - cDur).abs() <= 3.5) {
            clusterFirsts.add(peer.firstTimeSec!);
          }
        }
        if (clusterFirsts.length >= 3) {
          clusterFirsts.sort();
          final med = clusterFirsts[clusterFirsts.length ~/ 2];
          final ftDiff = (cand.firstTimeSec! - med).abs();
          if (ftDiff <= 2.0) {
            score += 130.0;
          } else {
            score -= (ftDiff * 38.0).clamp(0.0, 320.0);
          }
        }
      }

      // Award full word-sync bonus ONLY when the candidate's duration is
      // compatible with the playing audio (<= 6.5s diff or unknown).
      final durCompatible = durAbsDiff == null || durAbsDiff <= 6.5;
      if (cand.provider == 'betterlyrics' && cand.hasWordSync) {
        score += durCompatible ? 620.0 : 60.0;
      } else if (cand.provider == 'lyricsplus' && cand.hasWordSync) {
        score += durCompatible ? 540.0 : 50.0;
      } else if (cand.provider == 'lrclib' && cand.hasWordSync) {
        score += durCompatible ? 500.0 : 45.0;
      } else if (cand.provider == 'betterlyrics') {
        score += 42.0;
      } else if (cand.provider == 'lrclib') {
        score += 18.0;
      } else if (cand.provider == 'kugou') {
        score += 14.0;
      } else if (cand.provider == 'netease') {
        score += 12.0;
      }

      cand.score = score;
    }

    verified.sort((a, b) => b.score.compareTo(a.score));
    final best = verified.first;

    // Collect up to 3 distinct synced alternate cuts
    final alternates = <LyricsAlternate>[];
    final chosenList = <_VerifiedSyncedCandidate>[best];
    for (final alt in verified.skip(1)) {
      if (alt.score < best.score - 650.0) continue;
      var distinct = true;
      for (final chosen in chosenList) {
        final durClose = (alt.durationSec - chosen.durationSec).abs() < 1.8;
        final ftClose = alt.firstTimeSec != null &&
            chosen.firstTimeSec != null &&
            (alt.firstTimeSec! - chosen.firstTimeSec!).abs() < 0.85;
        if (durClose && ftClose) {
          distinct = false;
          break;
        }
      }
      if (distinct) {
        chosenList.add(alt);
        alternates.add(
          LyricsAlternate(
            provider: alt.provider,
            durationSec: alt.durationSec,
            firstTimeSec: alt.firstTimeSec,
            syncedLines: alt.lines,
          ),
        );
        if (alternates.length >= 3) break;
      }
    }

    final providersMatched =
        verified.map((v) => v.provider).toSet().toList(growable: false);

    return LyricsDocument(
      found: true,
      source: best.provider,
      syncedLines: best.lines,
      plainLyrics: best.plainLyrics,
      matchedArtist:
          best.artistName.isNotEmpty ? best.artistName : cleanArtist,
      matchedTrack: best.trackName.isNotEmpty ? best.trackName : cleanTrack,
      matchedDurationSec: best.durationSec,
      alternates: alternates,
      providersChecked: providersMatched,
    );
  }

  /// Queries Lyrics.ovh direct `/v1/{artist}/{track}` and `/suggest/{query}`
  /// canonical resolver with parallel suggestion hydration.
  Future<List<_PlainLyricsCandidate>> _fetchLyricsOvhFallback({
    required String cleanArtist,
    required String coreTrack,
    required String searchQ,
    required List<String> reqArtistTokens,
    required List<String> reqTrackTokens,
    required List<String> reqAllTokens,
    required double durationSec,
    CancelToken? cancelToken,
  }) async {
    final out = <_PlainLyricsCandidate>[];
    final futures = <String, Future<_HttpResult>>{};

    if (cleanArtist.isNotEmpty && coreTrack.isNotEmpty) {
      futures['direct'] = _get(
        'https://api.lyrics.ovh/v1/${Uri.encodeComponent(cleanArtist)}/${Uri.encodeComponent(coreTrack)}',
        timeoutMs: 2400,
        cancelToken: cancelToken,
      );
    }
    if (searchQ.isNotEmpty) {
      futures['suggest'] = _get(
        'https://api.lyrics.ovh/suggest/${Uri.encodeComponent(searchQ)}',
        timeoutMs: 2200,
        cancelToken: cancelToken,
      );
    }
    if (futures.isEmpty) return out;

    final entries = futures.entries.toList();
    final vals = await Future.wait(entries.map((e) => e.value));
    final resMap = {
      for (var i = 0; i < entries.length; i++) entries[i].key: vals[i],
    };

    final directRes = resMap['direct'];
    if (directRes != null && directRes.isOk) {
      final decoded = _tryDecodeJson(directRes.body);
      final rawTxt =
          decoded is Map<String, dynamic> ? (decoded['lyrics'] ?? '').toString() : '';
      final cleaned = LyricsDocument.sanitizePlainLyrics(
        rawTxt,
        artist: cleanArtist,
        track: coreTrack,
      );
      final lc = cleaned.split('\n').where((l) => l.trim().isNotEmpty).length;
      if (lc >= 3 && cleaned.length >= 30) {
        out.add(
          _PlainLyricsCandidate(
            provider: 'lyricsovh',
            artistName: cleanArtist,
            trackName: coreTrack,
            durationSec: durationSec,
            plainLyrics: cleaned,
            lineCount: lc,
            attribution: '',
            editions: extractEditions('$cleanArtist $coreTrack'),
          ),
        );
        return out;
      }
    }

    if (cancelToken?.isCancelled == true) return out;

    final sugRes = resMap['suggest'];
    if (sugRes != null && sugRes.isOk) {
      final decoded = _tryDecodeJson(sugRes.body);
      final list = decoded is Map<String, dynamic> && decoded['data'] is List
          ? decoded['data'] as List
          : const <dynamic>[];
      final matched = <({String artist, String title, double dur})>[];
      for (final item in list.take(6)) {
        if (item is! Map<String, dynamic>) continue;
        final artObj = item['artist'];
        final sArtist = artObj is Map<String, dynamic>
            ? (artObj['name'] ?? '').toString().trim()
            : '';
        final sTitle =
            (item['title_short'] ?? item['title'] ?? '').toString().trim();
        final sDur = _toDouble(item['duration']);
        if (sArtist.isEmpty || sTitle.isEmpty) continue;
        if (!matchesRequestedSong(
          candArtistRaw: sArtist,
          candTitleRaw: sTitle,
          candDurSec: sDur,
          reqArtistTokens: reqArtistTokens,
          reqTrackTokens: reqTrackTokens,
          reqAllTokens: reqAllTokens,
          reqDurationSec: durationSec,
        )) {
          continue;
        }
        matched.add((artist: sArtist, title: sTitle, dur: sDur));
        if (matched.length >= 2) break;
      }

      if (matched.isNotEmpty) {
        await Future.wait(
          matched.map((m) async {
            final sugLyrRes = await _get(
              'https://api.lyrics.ovh/v1/${Uri.encodeComponent(m.artist)}/${Uri.encodeComponent(m.title)}',
              timeoutMs: 2200,
              cancelToken: cancelToken,
            );
            if (!sugLyrRes.isOk) return;
            final lJson = _tryDecodeJson(sugLyrRes.body);
            final rawTxt = lJson is Map<String, dynamic>
                ? (lJson['lyrics'] ?? '').toString()
                : '';
            final cleaned = LyricsDocument.sanitizePlainLyrics(
              rawTxt,
              artist: m.artist,
              track: m.title,
            );
            final lc =
                cleaned.split('\n').where((l) => l.trim().isNotEmpty).length;
            if (lc >= 3 && cleaned.length >= 30) {
              out.add(
                _PlainLyricsCandidate(
                  provider: 'lyricsovh',
                  artistName: m.artist,
                  trackName: m.title,
                  durationSec: m.dur,
                  plainLyrics: cleaned,
                  lineCount: lc,
                  attribution: '',
                  editions: extractEditions('${m.artist} ${m.title}'),
                ),
              );
            }
          }),
        );
      }
    }

    return out;
  }

  // ---------------------------------------------------------------------------
  // L2 Persistent Disk Cache (gracefully no-ops in tests or unsupported envs)
  // ---------------------------------------------------------------------------

  Future<Directory?> _resolveDiskCacheDir() async {
    if (_diskCacheDisabled || !_enableDiskCache || kIsWeb) return null;
    if (_diskCacheDir != null) return _diskCacheDir;
    try {
      final base = await getTemporaryDirectory();
      final dir = Directory('${base.path}${Platform.pathSeparator}skift_lyrics_v2');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _diskCacheDir = dir;
      return dir;
    } catch (_) {
      _diskCacheDisabled = true;
      return null;
    }
  }

  String _diskFileNameForKey(String key) {
    return '${sha1.convert(utf8.encode(key))}.json';
  }

  /// Search only lyrics already held on this device. List the bounded cache
  /// once instead of attempting a file read for every track in the library.
  Future<Map<String, String>> cachedSearchText(Iterable<MediaTrack> tracks) async {
    final names = <String>{};
    try {
      final dir = await _resolveDiskCacheDir();
      if (dir != null) {
        await for (final file in dir.list(followLinks: false)) {
          if (file is File) names.add(file.uri.pathSegments.last);
        }
      }
    } on FileSystemException {
      // The in-memory cache is still usable.
    }
    final found = <String, String>{};
    for (final track in tracks) {
      final key = cacheKeyFor(track);
      if (found.containsKey(key)) continue;
      final doc = _cache[key] ??
          (names.isNotEmpty && names.contains(_diskFileNameForKey(key))
              ? await _readDiskCacheEntry(key)
              : null);
      if (doc == null || !doc.found || doc.instrumental) continue;
      found[key] = doc.hasPlain
          ? doc.plainLyrics
          : doc.syncedLines.map((line) => line.text).join(' ');
    }
    return found;
  }

  Future<LyricsDocument?> _readDiskCacheEntry(String key) async {
    try {
      final dir = await _resolveDiskCacheDir();
      if (dir == null) return null;
      final file = File('${dir.path}${Platform.pathSeparator}${_diskFileNameForKey(key)}');
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      final decoded = _tryDecodeJson(raw);
      // Require v2 cache schema so stale pre-fix plain/desynced caches auto-refresh.
      if (decoded is! Map<String, dynamic> || decoded['v'] != 2) return null;
      final doc = LyricsDocument.fromCacheJson(decoded);
      // Never lock a plain-only fallback on disk permanently; expire after 5m
      // so transient synced-provider timeouts recover automatically.
      if (!doc.hasSynced && !doc.instrumental) {
        final cachedAtMs = decoded['cachedAtMs'] is num
            ? (decoded['cachedAtMs'] as num).round()
            : 0;
        final ageMs = DateTime.now().millisecondsSinceEpoch - cachedAtMs;
        if (cachedAtMs <= 0 || ageMs > _plainDiskCacheTtl.inMilliseconds) {
          return null;
        }
      }
      return doc;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeDiskCacheEntry(String key, LyricsDocument doc) async {
    try {
      final dir = await _resolveDiskCacheDir();
      if (dir == null) return;
      final file = File('${dir.path}${Platform.pathSeparator}${_diskFileNameForKey(key)}');
      await file.writeAsString(jsonEncode(doc.toCacheJson()), flush: false);
      // Opportunistically trim disk cache when over limit
      final files = await dir
          .list()
          .where((e) => e is File && e.path.endsWith('.json'))
          .cast<File>()
          .toList();
      if (files.length > _maxDiskCacheFiles) {
        final stats = await Future.wait(
          files.map((f) async => (file: f, modified: (await f.stat()).modified)),
        );
        stats.sort((a, b) => a.modified.compareTo(b.modified));
        final toDelete = stats.length - _maxDiskCacheFiles;
        for (var i = 0; i < toDelete; i++) {
          try {
            await stats[i].file.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  Future<void> _deleteDiskCacheEntry(String key) async {
    try {
      final dir = await _resolveDiskCacheDir();
      if (dir == null) return;
      final file = File('${dir.path}${Platform.pathSeparator}${_diskFileNameForKey(key)}');
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// Reads an optional sidecar `.lrc` file alongside a local audio track.
  Future<LyricsDocument?> _tryReadLocalSidecarLrc(
    String audioFilePath, {
    required String artist,
    required String title,
  }) async {
    try {
      final dotIdx = audioFilePath.lastIndexOf('.');
      if (dotIdx <= 0) return null;
      final lrcPath = '${audioFilePath.substring(0, dotIdx)}.lrc';
      final file = File(lrcPath);
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final parsed = LyricsDocument.parseLrc(raw, artist: artist, track: title);
      if (parsed.isEmpty) return null;
      return LyricsDocument(
        found: true,
        source: 'local_lrc',
        syncedLines: parsed,
        plainLyrics: LyricsDocument.lrcToPlain(raw),
        matchedArtist: artist,
        matchedTrack: title,
        providersChecked: const ['local_lrc'],
      );
    } catch (_) {
      return null;
    }
  }

  /// Exports any locally available offline lyrics (sidecar `.lrc` and/or L1/L2
  /// cached [LyricsDocument] with synced/word-timed cues) for BiShare Wi-Fi
  /// transfer. Returns `null` if no offline lyrics exist for [track].
  Future<Map<String, dynamic>?> exportOfflineLyricsForTransfer(
    MediaTrack track,
  ) async {
    if (kIsWeb) return null;
    String lrcText = '';
    if (track.localFilePath.isNotEmpty) {
      final dotIdx = track.localFilePath.lastIndexOf('.');
      if (dotIdx > 0) {
        final sidecar = File('${track.localFilePath.substring(0, dotIdx)}.lrc');
        try {
          if (await sidecar.exists()) {
            final raw = await sidecar.readAsString();
            if (raw.trim().isNotEmpty && raw.length <= 512 * 1024) {
              lrcText = raw;
            }
          }
        } catch (_) {}
      }
    }

    LyricsDocument? cachedDoc = peekCached(track);
    if (cachedDoc == null || !cachedDoc.found) {
      final key = cacheKeyFor(track);
      cachedDoc = await _readDiskCacheEntry(key);
    }
    if ((cachedDoc == null || !cachedDoc.found) &&
        track.artist.isNotEmpty &&
        track.title.isNotEmpty) {
      final fallbackKey =
          'trk:${cleanSearchTerm(track.artist).toLowerCase()}|${cleanSearchTerm(track.title).toLowerCase()}';
      cachedDoc = _cache[fallbackKey] ?? await _readDiskCacheEntry(fallbackKey);
    }

    final hasValidDoc = cachedDoc != null && cachedDoc.found;
    if (lrcText.isEmpty && hasValidDoc && cachedDoc.syncedLines.isNotEmpty) {
      lrcText = _formatSyncedLinesAsLrc(cachedDoc.syncedLines);
    }

    if (lrcText.isEmpty && !hasValidDoc) return null;
    return <String, dynamic>{
      if (lrcText.isNotEmpty) 'lrcText': lrcText,
      if (hasValidDoc) 'docJson': cachedDoc.toCacheJson(),
    };
  }

  /// Restores lyrics received via BiShare Wi-Fi transfer into both a permanent
  /// sidecar `.lrc` file next to [track.localFilePath] and the L1/L2 lyrics
  /// cache so synced & word-timed lyrics work immediately offline.
  Future<bool> importTransferredLyrics(
    MediaTrack track,
    Map<String, dynamic> payload,
  ) async {
    if (kIsWeb) return false;
    var savedAny = false;

    final rawLrc = (payload['lrcText'] ?? '').toString();
    if (rawLrc.trim().isNotEmpty &&
        rawLrc.length <= 512 * 1024 &&
        track.localFilePath.isNotEmpty) {
      final dotIdx = track.localFilePath.lastIndexOf('.');
      if (dotIdx > 0) {
        final lrcFile = File('${track.localFilePath.substring(0, dotIdx)}.lrc');
        final tmpFile = File('${lrcFile.path}.skift_part');
        try {
          await tmpFile.writeAsString(rawLrc, flush: true);
          if (await lrcFile.exists()) {
            await lrcFile.delete();
          }
          await tmpFile.rename(lrcFile.path);
          savedAny = true;
        } catch (_) {
          try {
            if (await tmpFile.exists()) await tmpFile.delete();
          } catch (_) {}
        }
      }
    }

    final rawDoc = payload['docJson'];
    if (rawDoc is Map<String, dynamic>) {
      try {
        final doc = LyricsDocument.fromCacheJson(rawDoc);
        if (doc.found) {
          final key = cacheKeyFor(track);
          _putMemoryCache(key, doc);
          await _writeDiskCacheEntry(key, doc);
          savedAny = true;
        }
      } catch (_) {}
    }

    return savedAny;
  }

  static String _formatSyncedLinesAsLrc(List<LyricLine> lines) {
    final buf = StringBuffer();
    for (final line in lines) {
      final totalMs = line.timestamp.inMilliseconds.clamp(0, 35999999);
      final mins = (totalMs ~/ 60000).toString().padLeft(2, '0');
      final secs = ((totalMs % 60000) ~/ 1000).toString().padLeft(2, '0');
      final centis = ((totalMs % 1000) ~/ 10).toString().padLeft(2, '0');
      buf.writeln('[$mins:$secs.$centis]${line.text}');
    }
    return buf.toString();
  }

  /// Parses BetterLyrics official TTML API (`https://lyrics-api.boidu.dev/getLyrics`)
  /// JSON `{ "ttml": "<tt ...>..." }` payload into word-by-word karaoke timing.
  @visibleForTesting
  static RawLyricsCandidate? parseBetterLyricsTtmlPayload(
    String body, {
    required String fallbackTrack,
    required String fallbackArtist,
    double fallbackDurationSec = 0.0,
  }) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;

    var ttml = trimmed;
    if (trimmed.startsWith('{')) {
      final root = _tryDecodeJson(trimmed);
      if (root is! Map<String, dynamic>) return null;
      final rawTtml = root['ttml'];
      if (rawTtml is! String || rawTtml.trim().isEmpty) return null;
      ttml = rawTtml.trim();
    }
    if (!ttml.contains('<p')) return null;

    var durSec = fallbackDurationSec;
    final bodyTagMatch = RegExp(
      r'<body\b[^>]*\bdur="([^"]+)"',
      caseSensitive: false,
    ).firstMatch(ttml);
    if (bodyTagMatch != null) {
      final parsedDur = _parseTtmlTimestampSec(bodyTagMatch.group(1) ?? '');
      if (parsedDur != null && parsedDur > 15.0) {
        durSec = parsedDur;
      }
    }

    final pRe = RegExp(
      r'<p\b([^>]*)>(.*?)</p>',
      caseSensitive: false,
      dotAll: true,
    );
    final beginAttrRe = RegExp(r'\bbegin="([^"]+)"', caseSensitive: false);
    final endAttrRe = RegExp(r'\bend="([^"]+)"', caseSensitive: false);
    final spanRe = RegExp(
      r'<span\b([^>]*)>([^<]*)</span>',
      caseSensitive: false,
      dotAll: true,
    );

    final lrcLines = <String>[];
    final plainLines = <String>[];
    final wordSync = <Map<String, dynamic>>[];
    var hasWords = false;

    for (final pMatch in pRe.allMatches(ttml)) {
      final pAttrs = pMatch.group(1) ?? '';
      final pBeginRaw = beginAttrRe.firstMatch(pAttrs)?.group(1);
      if (pBeginRaw == null) continue;
      final lineStartSec = _parseTtmlTimestampSec(pBeginRaw);
      if (lineStartSec == null || lineStartSec < 0) continue;

      final pEndRaw = endAttrRe.firstMatch(pAttrs)?.group(1);
      final parsedEndSec =
          pEndRaw != null ? _parseTtmlTimestampSec(pEndRaw) : null;
      final lineEndSec = (parsedEndSec != null && parsedEndSec > lineStartSec)
          ? parsedEndSec
          : (lineStartSec + 0.6);

      final rawInner = pMatch.group(2) ?? '';
      final cleanInner = _stripTtmlBackgroundSpans(rawInner);
      final spanMatches = spanRe.allMatches(cleanInner).toList(growable: false);

      final words = <Map<String, dynamic>>[];
      final builtText = StringBuffer();

      for (var i = 0; i < spanMatches.length; i++) {
        final sm = spanMatches[i];
        final sAttrs = sm.group(1) ?? '';
        final sBeginRaw = beginAttrRe.firstMatch(sAttrs)?.group(1);
        if (sBeginRaw == null) continue;
        final wStartSec = _parseTtmlTimestampSec(sBeginRaw);
        if (wStartSec == null || wStartSec < 0) continue;

        final sEndRaw = endAttrRe.firstMatch(sAttrs)?.group(1);
        final parsedWEnd =
            sEndRaw != null ? _parseTtmlTimestampSec(sEndRaw) : null;
        final wEndSec = (parsedWEnd != null && parsedWEnd > wStartSec)
            ? parsedWEnd
            : (wStartSec + 0.15);

        final rawWord = _decodeXmlEntities(sm.group(2) ?? '');
        if (rawWord.trim().isEmpty) continue;

        // Preserve exact Apple/BetterLyrics inter-span spacing:
        // "<span>I've</span> <span>been</span>" -> word boundary space,
        // "<span>e</span><span>nough</span>" -> split syllable, no space.
        var tokenText = rawWord;
        if (i + 1 < spanMatches.length) {
          final gap = cleanInner.substring(sm.end, spanMatches[i + 1].start);
          if (gap.contains(RegExp(r'\s')) && !tokenText.endsWith(' ')) {
            tokenText = '$tokenText ';
          }
        }

        words.add({
          'start': double.parse(wStartSec.toStringAsFixed(3)),
          'end': double.parse(wEndSec.toStringAsFixed(3)),
          'text': tokenText,
        });
        builtText.write(tokenText);
      }

      final fallbackText = _decodeXmlEntities(
        cleanInner.replaceAll(RegExp(r'<[^>]+>'), ' '),
      );
      final lineText = (words.isNotEmpty ? builtText.toString() : fallbackText)
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (lineText.isEmpty) continue;

      if (words.isNotEmpty) hasWords = true;

      final mm = (lineStartSec ~/ 60).toString().padLeft(2, '0');
      final rem = lineStartSec - ((lineStartSec ~/ 60) * 60.0);
      final ss = rem.floor().toString().padLeft(2, '0');
      final cs = ((rem - rem.floor()) * 100)
          .round()
          .clamp(0, 99)
          .toString()
          .padLeft(2, '0');
      lrcLines.add('[$mm:$ss.$cs] $lineText');
      plainLines.add(lineText);

      wordSync.add({
        'time': double.parse(lineStartSec.toStringAsFixed(3)),
        'end': double.parse(lineEndSec.toStringAsFixed(3)),
        'text': lineText,
        'words': words,
        'roman': '',
        'trans': '',
      });
    }

    if (lrcLines.length < 4) return null;

    return RawLyricsCandidate(
      provider: 'betterlyrics',
      artistName: fallbackArtist,
      trackName: fallbackTrack,
      albumName: '',
      durationSec: durSec,
      syncedLyrics: lrcLines.join('\n'),
      plainLyrics: plainLines.join('\n'),
      wordSync: hasWords ? wordSync : const [],
    );
  }

  static String _stripTtmlBackgroundSpans(String input) {
    if (!input.contains('x-bg') && !input.contains('X-BG')) return input;
    var out = input;
    final openBgRe = RegExp(
      r'<span\b[^>]*\bttm:role="x-bg"[^>]*>',
      caseSensitive: false,
    );
    final tagRe = RegExp(r'</?span\b[^>]*>', caseSensitive: false);

    while (true) {
      final startMatch = openBgRe.firstMatch(out);
      if (startMatch == null) break;
      var depth = 1;
      var endPos = out.length;
      for (final tm in tagRe.allMatches(out, startMatch.end)) {
        final tag = tm.group(0) ?? '';
        if (tag.startsWith('</')) {
          depth--;
          if (depth == 0) {
            endPos = tm.end;
            break;
          }
        } else if (!tag.endsWith('/>')) {
          depth++;
        }
      }
      out = out.substring(0, startMatch.start) + out.substring(endPos);
    }
    return out;
  }

  static double? _parseTtmlTimestampSec(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    if (s.endsWith('s') && !s.endsWith('ms')) {
      return double.tryParse(s.substring(0, s.length - 1));
    }
    if (s.endsWith('ms')) {
      final ms = double.tryParse(s.substring(0, s.length - 2));
      return ms == null ? null : ms / 1000.0;
    }
    final parts = s.split(':');
    if (parts.length == 1) {
      return double.tryParse(parts[0]);
    }
    if (parts.length == 2) {
      final m = double.tryParse(parts[0]);
      final sec = double.tryParse(parts[1]);
      if (m == null || sec == null) return null;
      return m * 60.0 + sec;
    }
    if (parts.length == 3) {
      final h = double.tryParse(parts[0]);
      final m = double.tryParse(parts[1]);
      final sec = double.tryParse(parts[2]);
      if (h == null || m == null || sec == null) return null;
      return h * 3600.0 + m * 60.0 + sec;
    }
    return null;
  }

  static String _decodeXmlEntities(String input) {
    if (!input.contains('&')) return input;
    var out = input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'");
    out = out.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1) ?? '', radix: 16);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });
    out = out.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1) ?? '');
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });
    return out;
  }

  /// Parses BetterLyrics / LyricsPlus v2 JSON payload (word-by-word syllabus +
  /// line timing + transliteration), ported from `lyrics_parse_lyricsplus_payload`.
  @visibleForTesting
  static RawLyricsCandidate? parseLyricsPlusPayload(
    String body, {
    required String fallbackTrack,
    required String fallbackArtist,
    double fallbackDurationSec = 0.0,
  }) {
    final root = _tryDecodeJson(body);
    if (root is! Map<String, dynamic>) return null;
    final lyricsRaw = root['lyrics'];
    if (lyricsRaw is! List || lyricsRaw.isEmpty) return null;

    final meta = root['metadata'] is Map<String, dynamic>
        ? root['metadata'] as Map<String, dynamic>
        : const <String, dynamic>{};

    final trackName = (meta['title'] ?? fallbackTrack).toString().trim();
    var artistName = fallbackArtist;
    if (meta['artists'] is List) {
      final names = (meta['artists'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (names.isNotEmpty) artistName = names.join(', ');
    } else if (meta['artist'] is String &&
        (meta['artist'] as String).trim().isNotEmpty) {
      artistName = (meta['artist'] as String).trim();
    }

    var durSec = 0.0;
    final rawTotalDur = meta['totalDuration'];
    if (rawTotalDur is num && rawTotalDur > 0) {
      final dVal = rawTotalDur.toDouble();
      durSec = dVal > 10000.0 ? dVal / 1000.0 : dVal;
    } else if (rawTotalDur is String && rawTotalDur.trim().isNotEmpty) {
      final parsedStrDur = _parseTtmlTimestampSec(rawTotalDur);
      if (parsedStrDur != null && parsedStrDur > 10.0) {
        durSec = parsedStrDur;
      }
    }
    if (durSec <= 0.0 && meta['songParts'] is List) {
      var maxPartEndMs = 0;
      for (final part in (meta['songParts'] as List)) {
        if (part is! Map<String, dynamic>) continue;
        final endMs = _toInt(part['time']) + _toInt(part['duration']);
        if (endMs > maxPartEndMs) maxPartEndMs = endMs;
      }
      if (maxPartEndMs > 15000) {
        durSec = maxPartEndMs / 1000.0;
      }
    }

    final type = (root['type'] ?? '').toString().trim().toLowerCase();
    if (type == 'none') {
      final plainLines = <String>[];
      for (final line in lyricsRaw) {
        if (line is Map<String, dynamic>) {
          final txt = (line['text'] ?? '').toString().trim();
          if (txt.isNotEmpty) plainLines.add(txt);
        }
      }
      if (plainLines.length < 3) return null;
      return RawLyricsCandidate(
        provider: 'lyricsplus',
        artistName: artistName,
        trackName: trackName,
        albumName: (meta['album'] ?? '').toString().trim(),
        durationSec: durSec,
        syncedLyrics: '',
        plainLyrics: plainLines.join('\n'),
      );
    }

    final lrcLines = <String>[];
    final plainLines = <String>[];
    final wordSync = <Map<String, dynamic>>[];
    var hasWords = false;

    for (final line in lyricsRaw) {
      if (line is! Map<String, dynamic>) continue;
      final startMs = _toInt(line['time']).clamp(0, 86400000);
      final durMs = _toInt(line['duration']).clamp(0, 86400000);
      final syllabus =
          line['syllabus'] is List ? line['syllabus'] as List : const <dynamic>[];
      final words = <Map<String, dynamic>>[];
      final builtText = StringBuffer();

      for (var si = 0; si < syllabus.length; si++) {
        final syl = syllabus[si];
        if (syl is! Map<String, dynamic>) continue;
        if (syl['isBackground'] == true) continue;
        final wTxt = (syl['text'] ?? '').toString();
        if (wTxt.trim().isEmpty) {
          if (wTxt.isNotEmpty && words.isNotEmpty) {
            final prevTxt = (words.last['text'] ?? '').toString();
            if (!prevTxt.endsWith(' ')) {
              words.last['text'] = '$prevTxt ';
              builtText.write(' ');
            }
          }
          continue;
        }
        final wStart = _toInt(syl['time'] ?? startMs).clamp(0, 86400000);
        final rawWDur = _toInt(syl['duration']);
        int wDur;
        if (rawWDur > 0) {
          wDur = rawWDur.clamp(45, 60000);
        } else {
          var nextStart = 0;
          for (var nj = si + 1; nj < syllabus.length; nj++) {
            final ns = syllabus[nj];
            if (ns is Map<String, dynamic> &&
                ns['isBackground'] != true &&
                (ns['text'] ?? '').toString().trim().isNotEmpty) {
              nextStart = _toInt(ns['time']);
              break;
            }
          }
          final fallbackEnd = nextStart > wStart
              ? nextStart
              : (durMs > 0 ? startMs + durMs : wStart + 200);
          wDur = (fallbackEnd - wStart).clamp(45, 60000);
        }
        words.add({
          'start': double.parse((wStart / 1000.0).toStringAsFixed(3)),
          'end': double.parse(((wStart + wDur) / 1000.0).toStringAsFixed(3)),
          'text': wTxt,
        });
        builtText.write(wTxt);
      }

      final rawLineText =
          words.isNotEmpty ? builtText.toString() : (line['text'] ?? '').toString();
      final lineText = rawLineText.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (lineText.isEmpty) continue;

      if (words.isNotEmpty) hasWords = true;

      final sec = startMs / 1000.0;
      final mm = (sec ~/ 60).toString().padLeft(2, '0');
      final rem = sec - ((sec ~/ 60) * 60.0);
      final ss = rem.floor().toString().padLeft(2, '0');
      final cs = ((rem - rem.floor()) * 100).round().clamp(0, 99).toString().padLeft(2, '0');
      lrcLines.add('[$mm:$ss.$cs] $lineText');
      plainLines.add(lineText);

      final translit = line['transliteration'];
      final translat = line['translation'];
      wordSync.add({
        'time': double.parse(sec.toStringAsFixed(3)),
        'end': double.parse(
          ((startMs + (durMs < 500 ? 500 : durMs)) / 1000.0).toStringAsFixed(3),
        ),
        'text': lineText,
        'words': words,
        'roman': translit is Map<String, dynamic>
            ? (translit['text'] ?? '').toString().trim()
            : '',
        'trans': translat is Map<String, dynamic>
            ? (translat['text'] ?? '').toString().trim()
            : '',
      });
    }

    if (lrcLines.length < 4) return null;

    return RawLyricsCandidate(
      provider: 'lyricsplus',
      artistName: artistName,
      trackName: trackName,
      albumName: (meta['album'] ?? '').toString().trim(),
      durationSec: durSec,
      syncedLyrics: lrcLines.join('\n'),
      plainLyrics: plainLines.join('\n'),
      wordSync: hasWords ? wordSync : const [],
    );
  }

  /// Parses LRCLIB's YAML `lyricsfile` payload (v1.0) containing line and
  /// word-by-word millisecond timestamps (`start_ms` / optional `end_ms`).
  @visibleForTesting
  static RawLyricsCandidate? parseLrclibLyricsfile(
    String rawYaml, {
    required String artistName,
    required String trackName,
    String albumName = '',
    double durationSec = 0.0,
    String plainFallback = '',
  }) {
    final trimmed = rawYaml.trim();
    if (trimmed.isEmpty || !trimmed.contains('lines:')) return null;

    String unquoteYaml(String raw) {
      final s = raw.trim();
      if (s.length >= 2 && s.startsWith("'") && s.endsWith("'")) {
        return s.substring(1, s.length - 1).replaceAll("''", "'");
      }
      if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) {
        try {
          final decoded = jsonDecode(s);
          if (decoded is String) return decoded;
        } catch (_) {}
        return s
            .substring(1, s.length - 1)
            .replaceAll(r'\"', '"')
            .replaceAll(r'\\', r'\');
      }
      return s;
    }

    final parsedLines = <Map<String, dynamic>>[];
    Map<String, dynamic>? curLine;
    Map<String, dynamic>? curWord;
    var inLines = false;
    var inWords = false;
    var metaDurSec = durationSec;

    for (final rawLine in trimmed.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trimRight();
      if (line.trim().isEmpty) continue;

      if (!inLines) {
        final t = line.trim();
        if (t == 'lines:') {
          inLines = true;
        } else if (t.startsWith('duration_ms:')) {
          final dMs = double.tryParse(t.substring('duration_ms:'.length).trim());
          if (dMs != null && dMs > 15000.0 && metaDurSec <= 0.0) {
            metaDurSec = dMs / 1000.0;
          }
        }
        continue;
      }

      if (line.startsWith('- ')) {
        // New lyric line entry
        curLine = <String, dynamic>{
          'text': '',
          'start_ms': -1,
          'end_ms': -1,
          'words': <Map<String, dynamic>>[],
        };
        parsedLines.add(curLine);
        curWord = null;
        inWords = false;
        final rest = line.substring(2).trim();
        if (rest.startsWith('text:')) {
          curLine['text'] = unquoteYaml(rest.substring(5));
        } else if (rest.startsWith('start_ms:')) {
          curLine['start_ms'] = _toInt(rest.substring(9).trim());
        } else if (rest.startsWith('end_ms:')) {
          curLine['end_ms'] = _toInt(rest.substring(7).trim());
        }
        continue;
      }

      if (curLine == null) continue;

      if (line.startsWith('  - ')) {
        // New word entry inside `words:`
        inWords = true;
        curWord = <String, dynamic>{
          'text': '',
          'start_ms': -1,
          'end_ms': -1,
        };
        (curLine['words'] as List<Map<String, dynamic>>).add(curWord);
        final rest = line.substring(4).trim();
        if (rest.startsWith('text:')) {
          curWord['text'] = unquoteYaml(rest.substring(5));
        } else if (rest.startsWith('start_ms:')) {
          curWord['start_ms'] = _toInt(rest.substring(9).trim());
        } else if (rest.startsWith('end_ms:')) {
          curWord['end_ms'] = _toInt(rest.substring(7).trim());
        }
        continue;
      }

      if (inWords && curWord != null && line.startsWith('    ')) {
        final t = line.trim();
        if (t.startsWith('text:')) {
          curWord['text'] = unquoteYaml(t.substring(5));
        } else if (t.startsWith('start_ms:')) {
          curWord['start_ms'] = _toInt(t.substring(9).trim());
        } else if (t.startsWith('end_ms:')) {
          curWord['end_ms'] = _toInt(t.substring(7).trim());
        }
        continue;
      }

      if (line.startsWith('  ')) {
        final t = line.trim();
        if (t == 'words:') {
          inWords = true;
          curWord = null;
        } else if (t.startsWith('text:')) {
          inWords = false;
          curLine['text'] = unquoteYaml(t.substring(5));
        } else if (t.startsWith('start_ms:')) {
          inWords = false;
          curLine['start_ms'] = _toInt(t.substring(9).trim());
        } else if (t.startsWith('end_ms:')) {
          inWords = false;
          curLine['end_ms'] = _toInt(t.substring(7).trim());
        }
      }
    }

    if (parsedLines.length < 4) return null;

    final lrcLines = <String>[];
    final plainLines = <String>[];
    final wordSync = <Map<String, dynamic>>[];
    var hasWords = false;

    for (var li = 0; li < parsedLines.length; li++) {
      final entry = parsedLines[li];
      final startMs = _toInt(entry['start_ms']);
      if (startMs < 0) continue;

      final rawEndMs = _toInt(entry['end_ms']);
      final nextLineStartMs = (li + 1 < parsedLines.length)
          ? _toInt(parsedLines[li + 1]['start_ms'])
          : -1;
      final lineEndMs = rawEndMs > startMs
          ? rawEndMs
          : (nextLineStartMs > startMs ? nextLineStartMs : startMs + 2400);

      final rawWords = entry['words'] as List<Map<String, dynamic>>;
      final words = <Map<String, dynamic>>[];
      final builtText = StringBuffer();

      for (var wi = 0; wi < rawWords.length; wi++) {
        final rw = rawWords[wi];
        final wText = (rw['text'] ?? '').toString();
        if (wText.trim().isEmpty) continue;
        final wStartMs = _toInt(rw['start_ms']) >= 0
            ? _toInt(rw['start_ms']).clamp(0, 86400000)
            : startMs;
        final rwEndMs = _toInt(rw['end_ms']);
        final nextWordStartMs = (wi + 1 < rawWords.length)
            ? _toInt(rawWords[wi + 1]['start_ms'])
            : -1;
        final wEndMs = rwEndMs > wStartMs
            ? rwEndMs
            : (nextWordStartMs > wStartMs
                ? nextWordStartMs
                : (lineEndMs > wStartMs ? lineEndMs : wStartMs + 220));
        words.add({
          'start': double.parse((wStartMs / 1000.0).toStringAsFixed(3)),
          'end': double.parse((wEndMs / 1000.0).toStringAsFixed(3)),
          'text': wText,
        });
        builtText.write(wText);
      }

      final rawLineText = (entry['text'] ?? '').toString();
      final lineText = (rawLineText.trim().isNotEmpty
              ? rawLineText
              : builtText.toString())
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (lineText.isEmpty) continue;
      if (words.isNotEmpty) hasWords = true;

      final sec = startMs / 1000.0;
      final mm = (sec ~/ 60).toString().padLeft(2, '0');
      final rem = sec - ((sec ~/ 60) * 60.0);
      final ss = rem.floor().toString().padLeft(2, '0');
      final cs = ((rem - rem.floor()) * 100)
          .round()
          .clamp(0, 99)
          .toString()
          .padLeft(2, '0');
      lrcLines.add('[$mm:$ss.$cs] $lineText');
      plainLines.add(lineText);

      wordSync.add({
        'time': double.parse(sec.toStringAsFixed(3)),
        'end': double.parse((lineEndMs / 1000.0).toStringAsFixed(3)),
        'text': lineText,
        'words': words,
        'roman': '',
        'trans': '',
      });
    }

    if (lrcLines.length < 4) return null;

    return RawLyricsCandidate(
      provider: 'lrclib',
      artistName: artistName,
      trackName: trackName,
      albumName: albumName,
      durationSec: metaDurSec,
      syncedLyrics: lrcLines.join('\n'),
      plainLyrics: plainFallback.trim().isNotEmpty
          ? plainFallback
          : plainLines.join('\n'),
      wordSync: hasWords ? wordSync : const [],
    );
  }

  // ---------------------------------------------------------------------------
  // Pure helper functions ported directly from `lyrics_providers.php`
  // ---------------------------------------------------------------------------

  static String cleanSearchTerm(String raw) {
    var s = raw.trim();
    s = s.replaceAll(
      RegExp(r'\.?(?:mp3|mp4|wav|flac|m4a|ogg|aac|webm|opus)\.?$', caseSensitive: false),
      '',
    );
    s = s.replaceAll('_', ' ');
    s = s.replaceAll(RegExp(r'[\u2013\u2014\u2212\uFF0D]'), '-');
    s = s.replaceAll(
      RegExp(
        r'\s*[\(\[](?:official\s*(?:music\s*)?(?:video|audio|lyric\s*video|visualizer|mv)|music\s*video|lyric\s*video|sub\s*espa[nñ]ol[^)\]]*|lyrics?|audio|hd|hq|4k|320\s*kbps|full\s*song|slowed(?:\s*\+?\s*reverb)?|reverb|nightcore|sped\s*up|8d(?:\s*audio)?|bass\s*boosted|remaster(?:ed)?|radio\s*edit|extended(?:\s*mix)?|prod\.?\s*by[^)\]]*)[\)\]]',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(
      RegExp(
        r'\s+-\s+(?:official\s*(?:audio|video|music\s*video)|lyrics?|slowed|nightcore|reverb|8d).*$',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(RegExp(r'\b(?:mp4|mp3|1080p|720p)\.?$', caseSensitive: false), '');
    if (!s.contains(' ') && '-'.allMatches(s).length >= 2) {
      s = s.replaceAll('-', ' ');
    }
    s = s.replaceAll(RegExp(r'\s{2,}'), ' ');
    return s.replaceAll(RegExp(r'^[\s\-|:.]+|[\s\-|:.]+$'), '');
  }

  static String stripFeat(String raw) {
    final s = raw.replaceAll(
      RegExp(r'\s*[\(\[]?(?:feat\.?|ft\.?|featuring)\s+[^)\]]+[\)\]]?', caseSensitive: false),
      '',
    );
    return s.replaceAll(RegExp(r'^[\s\-|:]+|[\s\-|:]+$'), '');
  }

  static String stripRemixTags(String raw) {
    var s = raw.replaceAll(
      RegExp(
        r'\s*[\(\[](?:[^)\]]*\b(?:remix(?:es)?|rmx|bootleg|rework|vip|flip|mashup|club\s*mix|dj\s*mix|extended|slowed|reverb|nightcore|sped\s*up)\b[^)\]]*)[\)\]]',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(
      RegExp(r'\s+-\s+.*?\b(?:remix|rmx|bootleg|vip|slowed|nightcore)\b.*$', caseSensitive: false),
      '',
    );
    return s.trim();
  }

  static bool isRemixTrack(String input) => RegExp(
        r'\b(?:remix(?:es)?|rmx|bootleg|rework|vip(?:\s*mix)?|flip|restrung|mashup|megamix|club\s*mix|dj\s*mix|dub\s*mix|extended\s*mix|festival\s*mix|radio\s*mix)\b',
        caseSensitive: false,
      ).hasMatch(input);

  static bool isInstrumentalOnlyTrack(String input) => RegExp(
        r'[\(\[\-]\s*(?:instrumental|karaoke|off\s*vocal|no\s*vocals?|backing\s*track)\s*[\)\]]?$',
        caseSensitive: false,
      ).hasMatch(input.trim());

  static bool isWarpedNonSyncableTrack(String input) => RegExp(
        r'\b(?:slowed(?:\s*\+?\s*reverb)?|sped\s*up|speed\s*up|nightcore|daycore|8d\s*audio)\b',
        caseSensitive: false,
      ).hasMatch(input);

  static Map<String, bool> extractEditions(String input) {
    final s = input.toLowerCase();
    return {
      'acoustic': RegExp(r'\b(?:acoustic|stripped|unplugged|piano\s*ver)').hasMatch(s),
      'live': RegExp(r'\b(?:live|concert|session|cozy\s*cove)\b').hasMatch(s),
      'cover': RegExp(r'\b(?:cover|翻唱)\b').hasMatch(s),
      'remix': isRemixTrack(s),
      'sped': RegExp(r'\b(?:sped\s*up|speed\s*up|nightcore)\b').hasMatch(s),
      'slowed': RegExp(r'\b(?:slowed|reverb)\b').hasMatch(s),
      'tribute': RegExp(
        r'\b(?:tribute|karaoke|made\s*famous|in\s*the\s*style\s*of|8[\s\-]*bit|lullaby)\b',
      ).hasMatch(s),
    };
  }

  /// Exact port of `lyrics_matches_requested_song` from `lyrics_providers.php`.
  static bool matchesRequestedSong({
    required String candArtistRaw,
    required String candTitleRaw,
    required double candDurSec,
    required List<String> reqArtistTokens,
    required List<String> reqTrackTokens,
    required List<String> reqAllTokens,
    required double reqDurationSec,
  }) {
    final primaryArtist = candArtistRaw
        .split(RegExp(r'\s*(?:&|,|/|、|\bfeat\.?|\bft\.?)\s*', caseSensitive: false))
        .first
        .trim();
    final candArtistTokens = LyricsDocument.tokenizeForMatching(primaryArtist);
    final candAllArtistTokens = LyricsDocument.tokenizeForMatching(candArtistRaw);
    final cleanedCandTitle = cleanSearchTerm(stripFeat(cleanSearchTerm(candTitleRaw)));
    final candTrackTokens = LyricsDocument.tokenizeForMatching(cleanedCandTitle);

    if (candTrackTokens.isEmpty) return false;

    final reqAllSet = reqAllTokens.toSet();
    final reqArtistSet = reqArtistTokens.toSet();
    final reqTrackSet = reqTrackTokens.toSet();
    final candTrackSet = candTrackTokens.toSet();
    final candAllArtistSet = candAllArtistTokens.toSet();

    // Support swapped "Song - Artist" filenames
    if (reqArtistTokens.isNotEmpty &&
        reqTrackTokens.isNotEmpty &&
        candAllArtistTokens.isNotEmpty) {
      final swapTitleCov =
          reqArtistTokens.where(candTrackSet.contains).length / reqArtistTokens.length;
      final swapArtistCov =
          reqTrackTokens.where(candAllArtistSet.contains).length / reqTrackTokens.length;
      final candTitleBySwap =
          candTrackTokens.where(reqArtistSet.contains).length / candTrackTokens.length;
      if (swapTitleCov >= 0.70 && swapArtistCov >= 0.70 && candTitleBySwap >= 0.60) {
        return true;
      }
    }

    var pureReqTrackTokens =
        reqTrackTokens.where((t) => !reqArtistSet.contains(t)).toList();
    if (pureReqTrackTokens.isEmpty) {
      pureReqTrackTokens =
          reqTrackTokens.where((t) => !candAllArtistSet.contains(t)).toList();
    }
    if (pureReqTrackTokens.isEmpty) {
      pureReqTrackTokens = reqTrackTokens;
    }

    // Allow community LRCLIB uploads where uploader is in artistName while both
    // real artist & title appear in trackName
    var embeddedMatch = false;
    if (reqArtistTokens.isNotEmpty &&
        pureReqTrackTokens.isNotEmpty &&
        !isRemixTrack(candTitleRaw)) {
      final embArtistCov =
          reqArtistTokens.where(candTrackSet.contains).length / reqArtistTokens.length;
      final embTitleCov =
          pureReqTrackTokens.where(candTrackSet.contains).length / pureReqTrackTokens.length;
      final durClose = reqDurationSec <= 35.0 ||
          candDurSec <= 15.0 ||
          (candDurSec - reqDurationSec).abs() <= 25.0;
      if (embArtistCov >= 0.75 && embTitleCov >= 0.75 && durClose) {
        embeddedMatch = true;
      }
    }

    if (!embeddedMatch) {
      if (candArtistTokens.isNotEmpty && reqArtistTokens.isNotEmpty) {
        final artistHitsInReq = candArtistTokens.where(reqAllSet.contains).length;
        final artistCov = artistHitsInReq / candArtistTokens.length;
        final directOverlap =
            reqArtistTokens.where(candAllArtistSet.contains).length;
        final artistInsideTrack =
            candArtistTokens.where(reqTrackSet.contains).length;
        if ((artistHitsInReq == 0 || artistCov < 0.5) &&
            directOverlap == 0 &&
            artistInsideTrack == 0) {
          return false;
        }
      }

      final candTitleHits = candTrackTokens.where(reqAllSet.contains).length;
      final candTitleCov = candTitleHits / candTrackTokens.length;
      if (candTitleHits == 0 || candTitleCov < 0.55) {
        return false;
      }

      if (pureReqTrackTokens.isNotEmpty) {
        final reqTitleHits = pureReqTrackTokens.where(candTrackSet.contains).length;
        final reqTitleCov = reqTitleHits / pureReqTrackTokens.length;
        if (reqTitleHits == 0 || reqTitleCov < 0.55) {
          return false;
        }
      }
    }

    return true;
  }

  static (String, String)? _splitArtistTrack(String raw) {
    final idx = raw.indexOf(' - ');
    if (idx <= 0 || idx + 3 >= raw.length) return null;
    return (raw.substring(0, idx).trim(), raw.substring(idx + 3).trim());
  }

  static final RegExp _timedTagRe = RegExp(r'\[\d{1,2}:\d{2}');
  static final RegExp _lrcCxTextPrefixRe =
      RegExp(r'^\[\!text\]\s*', caseSensitive: false);

  static String _hostOf(String url) => Uri.tryParse(url)?.host.toLowerCase() ?? '';

  bool _isHostOnCooldown(String url) {
    final host = _hostOf(url);
    if (host.isEmpty || host == 'lrclib.net') return false;
    final until = _hostCooldownUntilMs[host];
    if (until == null) return false;
    if (DateTime.now().millisecondsSinceEpoch >= until) {
      _hostCooldownUntilMs.remove(host);
      _hostConsecutiveTimeouts.remove(host);
      return false;
    }
    return true;
  }

  void _recordHostSuccess(String host) {
    if (host.isEmpty) return;
    _hostConsecutiveTimeouts.remove(host);
    _hostCooldownUntilMs.remove(host);
  }

  void _recordHostNetworkFailure(String host) {
    if (host.isEmpty || host == 'lrclib.net') return;
    final count = (_hostConsecutiveTimeouts[host] ?? 0) + 1;
    _hostConsecutiveTimeouts[host] = count;
    // Require 3 consecutive failures before cooling down so a single slow
    // mobile handshake never disables word-sync providers for 90s.
    if (count >= 3) {
      _hostCooldownUntilMs[host] =
          DateTime.now().millisecondsSinceEpoch + _hostCooldownDuration.inMilliseconds;
    }
  }

  void _recordHostAuthBlocked(String host) {
    if (host.isEmpty || host == 'lrclib.net') return;
    _hostCooldownUntilMs[host] = DateTime.now().millisecondsSinceEpoch +
        _authBlockedCooldownDuration.inMilliseconds;
  }

  Future<_HttpResult> _get(
    String url, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    int timeoutMs = 4500,
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) {
      return const _HttpResult(statusCode: 0, body: '');
    }
    final host = _hostOf(url);
    final reqCancel = CancelToken();
    if (cancelToken != null) {
      unawaited(
        cancelToken.whenCancel.then((_) {
          if (!reqCancel.isCancelled) reqCancel.cancel('parent_cancelled');
        }),
      );
    }
    try {
      final res = await _dio
          .get<String>(
            url,
            queryParameters: queryParameters,
            cancelToken: reqCancel,
            options: Options(
              headers: headers,
              receiveTimeout: Duration(milliseconds: timeoutMs),
              sendTimeout: Duration(milliseconds: timeoutMs),
            ),
          )
          .timeout(
            Duration(milliseconds: timeoutMs),
            onTimeout: () {
              if (!reqCancel.isCancelled) reqCancel.cancel('hard_timeout');
              throw TimeoutException('Hard timeout ($timeoutMs ms) for $url');
            },
          );
      final code = res.statusCode ?? 0;
      if (code == 401 || code == 403) {
        _recordHostAuthBlocked(host);
      } else if (code >= 200 && code < 500) {
        _recordHostSuccess(host);
      }
      return _HttpResult(
        statusCode: code,
        body: res.data ?? '',
      );
    } on DioException catch (e) {
      if (e.type != DioExceptionType.cancel) {
        if (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.connectionError) {
          _recordHostNetworkFailure(host);
        }
      }
      return const _HttpResult(statusCode: 0, body: '');
    } on TimeoutException {
      if (cancelToken?.isCancelled != true) {
        _recordHostNetworkFailure(host);
      }
      return const _HttpResult(statusCode: 0, body: '');
    } catch (_) {
      return const _HttpResult(statusCode: 0, body: '');
    }
  }

  static dynamic _tryDecodeJson(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  static int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }
}

class _HttpResult {
  const _HttpResult({required this.statusCode, required this.body});

  final int statusCode;
  final String body;

  bool get isOk => statusCode >= 200 && statusCode < 300 && body.trim().isNotEmpty;
}
