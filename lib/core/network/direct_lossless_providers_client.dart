import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../audio/spatial_stream_policy.dart';
import '../providers/audio_provider_extensions_controller.dart';
import 'http_addon_client.dart';
import 'resolved_audio_stream.dart';

/// Parsed FLAC `STREAMINFO` header telemetry decoded directly from the first
/// 42+ bytes of a remote `.flac` stream (`Range: bytes=0-127`).
class FlacStreamInfo {
  const FlacStreamInfo({
    required this.sampleRateHz,
    required this.bitDepth,
    required this.channels,
    required this.durationSec,
    required this.contentLength,
    required this.bitrateKbps,
    required this.isHiRes,
  });

  final int sampleRateHz;
  final int bitDepth;
  final int channels;
  final double durationSec;
  final int contentLength;
  final int bitrateKbps;
  final bool isHiRes;
}

/// Result of scoring a candidate track from an alternate provider against a
/// requested YouTube Music track.
class TrackCandidateMatch {
  const TrackCandidateMatch({
    required this.accepted,
    required this.score,
    required this.reason,
  });

  final bool accepted;
  final double score;
  final String reason;
}

/// Parsed MPEG-DASH `.mpd` FLAC manifest metadata extracted from Tidal's
/// `application/dash+xml` track manifests (`codecs="flac"`).
class DashFlacManifestInfo {
  const DashFlacManifestInfo({
    required this.streamInfo,
    required this.initSegmentUrl,
  });

  final FlacStreamInfo streamInfo;
  final String initSegmentUrl;
}

class _FlacProbeResult {
  const _FlacProbeResult({
    this.info,
    this.statusCode = 0,
    this.isDashManifest = false,
  });

  final FlacStreamInfo? info;
  final int statusCode;
  final bool isDashManifest;
}

class _ProviderCandidate {
  const _ProviderCandidate({
    required this.providerId,
    required this.providerName,
    required this.trackId,
    required this.title,
    required this.artist,
    required this.durationSec,
    this.mediaToken = '',
    this.offers320 = true,
    this.isHiResHint = false,
  });

  final String providerId;
  final String providerName;
  final String trackId;
  final String title;
  final String artist;
  final int durationSec;
  final String mediaToken;
  final bool offers320;
  final bool isHiResHint;
}

class _CircuitState {
  int consecutiveFailures = 0;
  int openUntilEpochSec = 0;
}

class _TimedCache<T> {
  _TimedCache(this.value, this.expiresAtEpochSec);
  final T value;
  final int expiresAtEpochSec;

  bool get isValid =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 < expiresAtEpochSec;
}

/// Direct on-device Dart port of Skift Web's Levyra DeepSound multi-provider
/// audio engine (`includes/audio_providers.php`).
///
/// Resolves genuine non-YouTube Lossless / Hi-Res FLAC and 320 kbps HQ AAC
/// streams on-device:
/// - **Monochrome FLAC** (`tracks.monochrome.st`)
/// - **Tidal Hi-Res / CD FLAC** (`api.tidal.com` + `hifi.odskyler.com`)
/// - **Arcod / Qobuz FLAC** (`arcod.xyz`)
/// - **Kuwo FLAC** (`flac.music.hi.cn`)
/// - **JioSaavn 320k AAC** (`www.jiosaavn.com/api.php`)
class DirectLosslessProvidersClient {
  DirectLosslessProvidersClient({Dio? dio, HttpAddonClient? addonClient})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 4),
                receiveTimeout: const Duration(seconds: 7),
                sendTimeout: const Duration(seconds: 4),
                headers: const {
                  'User-Agent': _kUserAgent,
                  'Accept-Language': 'en-US,en;q=0.9',
                },
                validateStatus: (code) => code != null && code < 600,
              ),
            ),
        _customAddonClient = addonClient;

  final HttpAddonClient? _customAddonClient;
  late final HttpAddonClient _addonClient =
      _customAddonClient ?? HttpAddonClient(dio: _dio);

  static const String _kUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const int _kCircuitFailThreshold = 2;
  static const int _kCircuitCooldownSec = 90;
  static const int _kAuthBlockedCooldownSec = 600;
  static const Duration _kDiscoverProviderTimeout = Duration(seconds: 6);

  final Dio _dio;
  final Map<String, _CircuitState> _circuits = {};
  final Map<String, _TimedCache<String>> _tidalTokenCache = {};
  final Map<String, _TimedCache<List<ResolvedAudioStream>>> _discoverCache = {};
  final Map<String, _TimedCache<ResolvedAudioStream?>> _losslessBestCache = {};
  final Map<String, _TimedCache<ResolvedAudioStream?>> _hq320Cache = {};

  static final RegExp _numericIdRx = RegExp(r'^\d{1,24}$');
  static final RegExp _md5HexRx = RegExp(r'^[0-9a-f]{32}$');
  static final RegExp _contentRangeTotalRx = RegExp(r'/(\d+)$');

  static final Map<String, RegExp> _editionPatterns = {
    'remix': RegExp(
      r'\b(remix|rmx|rework|bootleg|flip|vip\s*mix|club\s*mix|dub\s*mix|mashup)\b',
      caseSensitive: false,
    ),
    'live': RegExp(
      r'\b(live|concert|unplugged|session|tour|ao\s+vivo|en\s+vivo)\b',
      caseSensitive: false,
    ),
    'acoustic': RegExp(
      r'\b(acoustic|piano\s+version|stripped)\b',
      caseSensitive: false,
    ),
    'slowed': RegExp(
      r'\b(slowed|reverb|chopped|screwed)\b',
      caseSensitive: false,
    ),
    'spedup': RegExp(
      r'\b(sped\s*up|speed\s*up|nightcore|fast\s*version)\b',
      caseSensitive: false,
    ),
    'instrumental': RegExp(
      r'\b(instrumental|karaoke|backing\s*track|minus\s*one)\b',
      caseSensitive: false,
    ),
    'acapella': RegExp(
      r'\b(a\s*capp?ella|vocals?\s*only)\b',
      caseSensitive: false,
    ),
    'cover': RegExp(
      r'\b(cover|tribute|originally\s+performed\s+by|in\s+the\s+style\s+of)\b',
      caseSensitive: false,
    ),
    '8d': RegExp(r'\b(8d|16d|3d\s*audio)\b', caseSensitive: false),
    'lofi': RegExp(r'\b(lo-?fi|lofi)\b', caseSensitive: false),
  };

  static const List<String> _strictEditions = [
    'remix',
    'live',
    'acoustic',
    'slowed',
    'spedup',
    'instrumental',
    'acapella',
    'cover',
    '8d',
    'lofi',
  ];

  // ===========================================================================
  // Pure Static Utilities (FLAC STREAMINFO Binary Parser + Track Matcher)
  // ===========================================================================

  /// Parses FLAC `STREAMINFO` metadata from raw leading bytes (`>= 42` bytes).
  /// Mirrors `levyra_probe_flac_header` / `st_parse_flac_streaminfo_bytes`.
  static FlacStreamInfo? parseFlacStreamInfoBytes(
    Uint8List bytes, {
    int totalFileSize = 0,
  }) {
    if (bytes.length < 42) return null;
    // Check 4-byte magic signature 'fLaC' (0x66 0x4C 0x61 0x43)
    if (bytes[0] != 0x66 ||
        bytes[1] != 0x4C ||
        bytes[2] != 0x61 ||
        bytes[3] != 0x43) {
      return null;
    }
    final blockType = bytes[4] & 0x7F;
    if (blockType != 0) return null; // Must be STREAMINFO (type 0)

    final b10 = bytes[18];
    final b11 = bytes[19];
    final b12 = bytes[20];
    final b13 = bytes[21];
    final b14 = bytes[22];
    final b15 = bytes[23];
    final b16 = bytes[24];
    final b17 = bytes[25];

    final sampleRate = (b10 << 12) | (b11 << 4) | ((b12 & 0xF0) >> 4);
    final channels = ((b12 & 0x0E) >> 1) + 1;
    final bitDepth = (((b12 & 0x01) << 4) | ((b13 & 0xF0) >> 4)) + 1;
    final totalSamples = ((b13 & 0x0F) << 32) |
        (b14 << 24) |
        (b15 << 16) |
        (b16 << 8) |
        b17;

    if (sampleRate < 8000 || sampleRate > 384000) return null;
    if (bitDepth < 8 || bitDepth > 32) return null;

    final durSec = totalSamples > 0 ? totalSamples / sampleRate : 0.0;
    final bitrate = (totalFileSize > 0 && durSec > 1.0)
        ? ((totalFileSize * 8.0) / durSec).round()
        : (sampleRate * channels * bitDepth * 0.62).round();
    final kbps = math.max(1, (bitrate / 1000.0).round());

    return FlacStreamInfo(
      sampleRateHz: sampleRate,
      bitDepth: bitDepth,
      channels: channels,
      durationSec: durSec,
      contentLength: totalFileSize,
      bitrateKbps: kbps,
      isHiRes: sampleRate > 48000 || bitDepth > 16,
    );
  }

  static final RegExp _mpdRepTagRx = RegExp(
    r'<Representation\b([^>]*)>',
    caseSensitive: false,
  );
  static final RegExp _mpdAttrRx = RegExp(
    r'''([a-zA-Z0-9_:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''',
  );
  static final RegExp _mpdChannelsRx = RegExp(
    r'''<AudioChannelConfiguration\b[^>]*\bvalue\s*=\s*(?:"(\d+)"|'(\d+)')''',
    caseSensitive: false,
  );
  static final RegExp _mpdInitUrlRx = RegExp(
    r'''\binitialization\s*=\s*(?:"([^"]+)"|'([^']+)')''',
    caseSensitive: false,
  );
  static final RegExp _mpdMediaUrlRx = RegExp(
    r'''\bmedia\s*=\s*(?:"([^"]+)"|'([^']+)')''',
    caseSensitive: false,
  );
  static final RegExp _mpdDurationRx = RegExp(
    r'''\bmediaPresentationDuration\s*=\s*(?:"PT(?:(\d+)H)?(?:(\d+)M)?(\d+(?:\.\d+)?)S"|'PT(?:(\d+)H)?(?:(\d+)M)?(\d+(?:\.\d+)?)S')''',
    caseSensitive: false,
  );

  /// Parses a Tidal MPEG-DASH `.mpd` XML manifest and extracts the highest-
  /// quality `codecs="flac"` representation metadata plus its initialization
  /// segment URL.
  static DashFlacManifestInfo? parseDashFlacManifest(
    String xml, {
    bool preferHiRes = true,
    int fallbackDurSec = 0,
  }) {
    if (!xml.contains('<MPD') && !xml.contains('<mpd')) return null;

    var durSec = fallbackDurSec.toDouble();
    final durMatch = _mpdDurationRx.firstMatch(xml);
    if (durMatch != null) {
      final hours = int.tryParse(durMatch.group(1) ?? durMatch.group(4) ?? '') ?? 0;
      final mins = int.tryParse(durMatch.group(2) ?? durMatch.group(5) ?? '') ?? 0;
      final secs =
          double.tryParse(durMatch.group(3) ?? durMatch.group(6) ?? '') ?? 0.0;
      final parsedDur = (hours * 3600) + (mins * 60) + secs;
      if (parsedDur > 1.0) durSec = parsedDur;
    }

    var channels = 2;
    final chMatch = _mpdChannelsRx.firstMatch(xml);
    if (chMatch != null) {
      final parsedCh =
          int.tryParse(chMatch.group(1) ?? chMatch.group(2) ?? '') ?? 2;
      if (parsedCh >= 1 && parsedCh <= 8) channels = parsedCh;
    }

    FlacStreamInfo? best;
    for (final repMatch in _mpdRepTagRx.allMatches(xml)) {
      final rawAttrs = repMatch.group(1) ?? '';
      final attrs = <String, String>{};
      for (final am in _mpdAttrRx.allMatches(rawAttrs)) {
        final key = (am.group(1) ?? '').toLowerCase();
        final val = am.group(2) ?? am.group(3) ?? '';
        if (key.isNotEmpty) attrs[key] = val;
      }

      final codec = (attrs['codecs'] ?? '').trim().toLowerCase();
      if (codec != 'flac') continue;

      final id = (attrs['id'] ?? '').trim();
      final idParts = id.split(',');
      var sampleRate = int.tryParse(attrs['audiosamplingrate'] ?? '') ?? 0;
      if (sampleRate <= 0 && idParts.length >= 2) {
        sampleRate = int.tryParse(idParts[1].trim()) ?? 0;
      }
      if (sampleRate < 8000 || sampleRate > 384000) continue;

      var bitDepth = 16;
      if (idParts.length >= 3) {
        final parsedDepth = int.tryParse(idParts[2].trim()) ?? 0;
        if (parsedDepth >= 8 && parsedDepth <= 32) {
          bitDepth = parsedDepth;
        }
      } else if (id.toUpperCase().contains('HIRES')) {
        bitDepth = 24;
      }

      final bandwidth = int.tryParse(attrs['bandwidth'] ?? '') ?? 0;
      final kbps = bandwidth > 0
          ? math.max(1, (bandwidth / 1000.0).round())
          : math.max(
              1,
              ((sampleRate * channels * bitDepth * 0.62) / 1000.0).round(),
            );
      final isHiRes = sampleRate > 48000 || bitDepth > 16;

      final candidate = FlacStreamInfo(
        sampleRateHz: sampleRate,
        bitDepth: bitDepth,
        channels: channels,
        durationSec: durSec,
        contentLength: 0,
        bitrateKbps: kbps,
        isHiRes: isHiRes,
      );

      if (best == null) {
        best = candidate;
      } else {
        final better = _isBetterDashFlacRep(
          candidate,
          best,
          preferHiRes: preferHiRes,
        );
        if (better) best = candidate;
      }
    }

    if (best == null) return null;

    // Locate the initialization (or media) HTTPS URL inside the manifest.
    final initMatches = _mpdInitUrlRx.allMatches(xml).toList();
    String initUrl = '';
    for (final m in initMatches.reversed) {
      final raw = decodeHtmlEntities(m.group(1) ?? m.group(2) ?? '');
      if (raw.startsWith('https://')) {
        initUrl = raw;
        break;
      }
    }
    if (initUrl.isEmpty) {
      final mediaMatch = _mpdMediaUrlRx.firstMatch(xml);
      final rawMedia =
          decodeHtmlEntities(mediaMatch?.group(1) ?? mediaMatch?.group(2) ?? '');
      if (!rawMedia.startsWith('https://')) return null;
    }

    return DashFlacManifestInfo(
      streamInfo: best,
      initSegmentUrl: initUrl,
    );
  }

  static bool _isBetterDashFlacRep(
    FlacStreamInfo cand,
    FlacStreamInfo cur, {
    required bool preferHiRes,
  }) {
    if (preferHiRes && cand.isHiRes != cur.isHiRes) return cand.isHiRes;
    if (!preferHiRes && cand.isHiRes != cur.isHiRes) return !cand.isHiRes;
    if (cand.bitDepth != cur.bitDepth) return cand.bitDepth > cur.bitDepth;
    if (cand.sampleRateHz != cur.sampleRateHz) {
      return cand.sampleRateHz > cur.sampleRateHz;
    }
    return cand.bitrateKbps > cur.bitrateKbps;
  }

  /// Extracts normalized edition flags (`remix`, `live`, `spedup`, etc.).
  static Set<String> extractEditionFlags(String title) {
    final flags = <String>{};
    for (final entry in _editionPatterns.entries) {
      if (entry.value.hasMatch(title)) {
        flags.add(entry.key);
      }
    }
    return flags;
  }

  static String decodeHtmlEntities(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  /// Normalizes a track title by stripping YouTube noise brackets & feat clauses.
  static String normalizeCoreTitle(String raw) {
    var s = decodeHtmlEntities(raw);
    s = s.replaceAll(
      RegExp(
        r'[\(\[\{][^)\]\}]*(?:official|music\s*video|lyric\s*video|lyrics|audio|hd|4k|hq|visualizer|mv|topic|remaster(?:ed)?|explicit|single\s*version)[^)\]\}]*[\)\]\}]',
        caseSensitive: false,
      ),
      ' ',
    );
    s = s.replaceAll(
      RegExp(
        r'[\(\[]?\s*(?:feat\.?|ft\.?|featuring|with)\s+[^)\]\-]+[\)\]]?',
        caseSensitive: false,
      ),
      ' ',
    );
    s = s.toLowerCase();
    s = s.replaceAll(RegExp(r'[^\p{L}\p{N}\s]+', unicode: true), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ');
    return s.trim();
  }

  static List<String> normalizeArtistTokens(String raw) {
    var s = decodeHtmlEntities(raw).toLowerCase();
    s = s.replaceAll(RegExp(r'\s*-\s*topic$'), '');
    s = s.replaceAll(
      RegExp(
        r'\b(vevo|official|music|records|channel|feat\.?|ft\.?|featuring|and|x)\b',
      ),
      ' ',
    );
    s = s.replaceAll(RegExp(r'[^\p{L}\p{N}\s]+', unicode: true), ' ');
    final tokens = <String>{};
    for (final part in s.trim().split(RegExp(r'\s+'))) {
      if (part.length >= 2) tokens.add(part);
    }
    return tokens.toList(growable: false);
  }

  static double tokenJaccard(List<String> a, List<String> b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    final setA = a.toSet();
    final setB = b.toSet();
    final inter = setA.intersection(setB).length;
    if (inter == 0) return 0.0;
    final union = setA.union(setB).length;
    return union > 0 ? inter / union : 0.0;
  }

  /// Strict cross-provider candidate verifier ported from
  /// `levyra_score_track_candidate` (`includes/audio_providers.php`).
  static TrackCandidateMatch scoreTrackCandidate({
    required String reqTitle,
    required String reqArtist,
    required int reqDurSec,
    required String candTitle,
    required String candArtist,
    required int candDurSec,
  }) {
    final reqFlags = extractEditionFlags(reqTitle);
    final candFlags = extractEditionFlags(candTitle);
    for (final ed in _strictEditions) {
      if (reqFlags.contains(ed) != candFlags.contains(ed)) {
        return TrackCandidateMatch(
          accepted: false,
          score: 0.0,
          reason: 'edition_mismatch:$ed',
        );
      }
    }

    var durDiff = 0;
    if (reqDurSec > 20 && candDurSec > 20) {
      durDiff = (reqDurSec - candDurSec).abs();
      if (durDiff > 15) {
        return TrackCandidateMatch(
          accepted: false,
          score: 0.0,
          reason: 'duration_mismatch:${durDiff}s',
        );
      }
    }

    final coreReq = normalizeCoreTitle(reqTitle);
    final coreCand = normalizeCoreTitle(candTitle);
    if (coreReq.isEmpty || coreCand.isEmpty) {
      return const TrackCandidateMatch(
        accepted: false,
        score: 0.0,
        reason: 'empty_title',
      );
    }

    final reqVariants = <String>{coreReq};
    if (reqTitle.contains(' - ')) {
      final split = reqTitle.split(' - ');
      if (split.length >= 2) {
        final right = normalizeCoreTitle(split.sublist(1).join(' - '));
        if (right.isNotEmpty) reqVariants.add(right);
      }
    }

    var titleScore = 0.0;
    for (final rt in reqVariants) {
      if (rt == coreCand) {
        titleScore = math.max(titleScore, 1.0);
      } else {
        final tA = rt.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
        final tB =
            coreCand.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
        final jac = tokenJaccard(tA, tB);
        final containBonus =
            (coreCand.contains(rt) || rt.contains(coreCand)) ? 0.15 : 0.0;
        titleScore = math.max(titleScore, math.min(0.98, jac + containBonus));
      }
    }

    if (titleScore < 0.52) {
      return TrackCandidateMatch(
        accepted: false,
        score: titleScore * 50.0,
        reason: 'title_low',
      );
    }

    final reqArtTokens = <String>{...normalizeArtistTokens(reqArtist)};
    if (reqTitle.contains(' - ')) {
      final left = reqTitle.split(' - ').first;
      reqArtTokens.addAll(normalizeArtistTokens(left));
    }
    final candArtTokens = normalizeArtistTokens(candArtist).toSet();

    var artistScore = 0.5;
    if (reqArtTokens.isNotEmpty && candArtTokens.isNotEmpty) {
      final inter = reqArtTokens.intersection(candArtTokens).length;
      if (inter == 0) {
        final joinedReq = reqArtTokens.join();
        final joinedCand = candArtTokens.join();
        if (joinedReq.isNotEmpty &&
            joinedCand.isNotEmpty &&
            (joinedCand.contains(joinedReq) ||
                joinedReq.contains(joinedCand))) {
          artistScore = 0.8;
        } else {
          return TrackCandidateMatch(
            accepted: false,
            score: titleScore * 40.0,
            reason: 'artist_mismatch',
          );
        }
      } else {
        final denom =
            math.max(1, math.min(reqArtTokens.length, candArtTokens.length));
        artistScore = math.min(1.0, inter / denom);
      }
    }

    var durBonus = 10.0;
    if (reqDurSec > 20 && candDurSec > 20) {
      if (durDiff <= 3) {
        durBonus = 18.0;
      } else if (durDiff <= 6) {
        durBonus = 12.0;
      } else if (durDiff <= 10) {
        durBonus = 5.0;
      } else {
        durBonus = -4.0;
      }
    }

    final score = (titleScore * 52.0) + (artistScore * 30.0) + durBonus;
    final rounded = (score * 100).round() / 100.0;
    return TrackCandidateMatch(
      accepted: rounded >= 66.0,
      score: rounded,
      reason: rounded >= 66.0 ? 'matched' : 'score_below_threshold',
    );
  }

  // ===========================================================================
  // Public High-Level Resolution & Multi-Provider Inspection API
  // ===========================================================================

  /// Resolves the best verified Lossless / Hi-Res FLAC stream off YouTube.
  ///
  /// When [progressiveOnly] is true (e.g. for file downloads), skips segmented
  /// DASH `.mpd` FLAC manifests and only returns direct progressive `.flac`
  /// streams. When [bypassCache] is true, resets tripped provider circuits so a
  /// manual user refresh retries all providers cleanly.
  Future<ResolvedAudioStream?> resolveBestLosslessStream({
    required String title,
    required String artist,
    int durationSec = 0,
    bool preferHiRes = false,
    bool bypassCache = false,
    bool progressiveOnly = false,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return null;

    if (bypassCache) {
      _circuits.clear();
    }

    final rev = AudioProviderExtensionsController.providerConfigRevision;
    final cacheKey =
        '${cleanTitle.toLowerCase()}|${artist.trim().toLowerCase()}|$durationSec|${preferHiRes ? 'hr' : 'cd'}|${progressiveOnly ? 'prog' : 'any'}|r$rev';
    if (!bypassCache) {
      final cached = _losslessBestCache[cacheKey];
      if (cached != null && cached.isValid) {
        final val = cached.value;
        if (val == null || !val.isExpired) return val;
      }
    }

    final query = _buildSearchQuery(cleanTitle, artist);
    final order = progressiveOnly
        ? const ['kuwo', 'arcod', 'monochrome', 'tidal']
        : const ['tidal', 'kuwo', 'arcod', 'monochrome'];

    ResolvedAudioStream? cdFallback;

    // 1. User-added external HTTP addons (only if enabled by the user).
    final allowSpatial =
        AudioProviderExtensionsController.shouldRequestSpatialStreams;
    for (final addon in AudioProviderExtensionsController.enabledHttpAddons) {
      if (!_circuitAllow(addon.providerId)) continue;
      final stream = await _resolveHttpAddonStream(
        addon: addon,
        query: query,
        reqTitle: cleanTitle,
        reqArtist: artist,
        reqDurSec: durationSec,
        progressiveOnly: progressiveOnly,
        requestSpatial: allowSpatial,
      );
      if (stream == null) continue;
      if (stream.isSpatial && allowSpatial) {
        _losslessBestCache[cacheKey] =
            _TimedCache(stream, _nowEpochSec() + 1200);
        return stream;
      }
      if (!stream.isLossless) continue;
      if (!preferHiRes || stream.isHiRes) {
        _losslessBestCache[cacheKey] =
            _TimedCache(stream, _nowEpochSec() + 1200);
        return stream;
      }
      cdFallback ??= stream;
    }

    // 2. Built-in Skift default lossless providers (respecting per-provider switches).
    for (final pid in order) {
      if (!AudioProviderExtensionsController.isBuiltInProviderEnabled(pid)) {
        continue;
      }
      if (!_circuitAllow(pid)) continue;
      final stream = await _resolveSingleProvider(
        providerId: pid,
        query: query,
        reqTitle: cleanTitle,
        reqArtist: artist,
        reqDurSec: durationSec,
        preferHiRes: preferHiRes,
        progressiveOnly: progressiveOnly,
      );
      if (stream == null) continue;
      if (!preferHiRes || stream.isHiRes) {
        _losslessBestCache[cacheKey] =
            _TimedCache(stream, _nowEpochSec() + 1200);
        return stream;
      }
      cdFallback ??= stream;
    }

    _losslessBestCache[cacheKey] =
        _TimedCache(cdFallback, _nowEpochSec() + (cdFallback != null ? 1200 : 120));
    return cdFallback;
  }

  /// Resolves a verified 320 kbps HQ AAC stream from JioSaavn.
  Future<ResolvedAudioStream?> resolveHq320Stream({
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty ||
        !AudioProviderExtensionsController.isBuiltInProviderEnabled('jiosaavn') ||
        !_circuitAllow('jiosaavn')) {
      return null;
    }

    final rev = AudioProviderExtensionsController.providerConfigRevision;
    final cacheKey =
        '${cleanTitle.toLowerCase()}|${artist.trim().toLowerCase()}|$durationSec|r$rev';
    if (!bypassCache) {
      final cached = _hq320Cache[cacheKey];
      if (cached != null && cached.isValid) {
        final val = cached.value;
        if (val == null || !val.isExpired) return val;
      }
    }

    final query = _buildSearchQuery(cleanTitle, artist);
    final stream = await _resolveSingleProvider(
      providerId: 'jiosaavn',
      query: query,
      reqTitle: cleanTitle,
      reqArtist: artist,
      reqDurSec: durationSec,
      preferHiRes: false,
    );
    _hq320Cache[cacheKey] =
        _TimedCache(stream, _nowEpochSec() + (stream != null ? 1200 : 300));
    return stream;
  }

  /// Clears circuit-breaker cooldowns so an explicit user refresh re-probes
  /// every built-in provider instead of skipping previously tripped ones.
  void resetCircuits() {
    _circuits.clear();
  }

  /// Probes all 5 non-YouTube sound providers in parallel and returns EVERY
  /// verified stream found for the given song, sorted Hi-Res FLAC -> CD FLAC
  /// -> 320k HQ AAC.
  Future<List<ResolvedAudioStream>> discoverAllProviderStreams({
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
    void Function(ResolvedAudioStream stream)? onStreamFound,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return const [];

    if (bypassCache) {
      _circuits.clear();
    }

    final rev = AudioProviderExtensionsController.providerConfigRevision;
    final cacheKey =
        '${cleanTitle.toLowerCase()}|${artist.trim().toLowerCase()}|$durationSec|r$rev';
    if (!bypassCache) {
      final cached = _discoverCache[cacheKey];
      if (cached != null &&
          cached.isValid &&
          cached.value.every((s) => !s.isExpired)) {
        if (onStreamFound != null) {
          for (final s in cached.value) {
            onStreamFound(s);
          }
        }
        return cached.value;
      }
    } else {
      resetCircuits();
    }

    final query = _buildSearchQuery(cleanTitle, artist);
    const providerIds = ['tidal', 'arcod', 'monochrome', 'kuwo', 'jiosaavn'];
    final enabledBuiltIns = providerIds
        .where(AudioProviderExtensionsController.isBuiltInProviderEnabled)
        .toList();
    final enabledAddons = AudioProviderExtensionsController.enabledHttpAddons;
    final allowSpatial =
        AudioProviderExtensionsController.shouldRequestSpatialStreams;

    final futures = <Future<ResolvedAudioStream?>>[
      ...enabledBuiltIns.map((pid) async {
        if (!bypassCache && !_circuitAllow(pid)) return null;
        try {
          final stream = await _resolveSingleProvider(
            providerId: pid,
            query: query,
            reqTitle: cleanTitle,
            reqArtist: artist,
            reqDurSec: durationSec,
            preferHiRes: true,
          ).timeout(_kDiscoverProviderTimeout);
          if (stream != null) {
            onStreamFound?.call(stream);
          }
          return stream;
        } catch (_) {
          return null;
        }
      }),
      ...enabledAddons.map((addon) async {
        if (!bypassCache && !_circuitAllow(addon.providerId)) return null;
        try {
          final stream = await _resolveHttpAddonStream(
            addon: addon,
            query: query,
            reqTitle: cleanTitle,
            reqArtist: artist,
            reqDurSec: durationSec,
            requestSpatial: allowSpatial,
          ).timeout(_kDiscoverProviderTimeout);
          if (stream != null) {
            onStreamFound?.call(stream);
          }
          return stream;
        } catch (_) {
          return null;
        }
      }),
    ];

    final results = await Future.wait(futures);

    final verified = results.whereType<ResolvedAudioStream>().toList()
      ..sort(_compareStreamsDesc);

    _discoverCache[cacheKey] =
        _TimedCache(verified, _nowEpochSec() + (verified.isNotEmpty ? 900 : 90));
    return verified;
  }

  /// Resolves the best spatial / Dolby Atmos stream from enabled HTTP addons
  /// when the active [SpatialStreamMode] allows requesting immersive audio.
  Future<ResolvedAudioStream?> resolvePreferredSpatialStream({
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return null;
    if (!AudioProviderExtensionsController.shouldRequestSpatialStreams) {
      return null;
    }
    final enabledAddons = AudioProviderExtensionsController.enabledHttpAddons;
    if (enabledAddons.isEmpty) return null;

    final query = _buildSearchQuery(cleanTitle, artist);
    for (final addon in enabledAddons) {
      if (!bypassCache && !_circuitAllow(addon.providerId)) continue;
      final stream = await _resolveHttpAddonStream(
        addon: addon,
        query: query,
        reqTitle: cleanTitle,
        reqArtist: artist,
        reqDurSec: durationSec,
        requestSpatial: true,
        requireSpatial: true,
      );
      if (stream != null && stream.isSpatial) {
        return stream;
      }
    }
    return null;
  }

  /// Probes one external HTTP JSON addon (`GET /search` -> `GET /stream/{id}`).
  Future<ResolvedAudioStream?> _resolveHttpAddonStream({
    required InstalledHttpAddon addon,
    required String query,
    required String reqTitle,
    required String reqArtist,
    required int reqDurSec,
    bool progressiveOnly = false,
    bool requestSpatial = false,
    bool requireSpatial = false,
  }) async {
    try {
      final mode = AudioProviderExtensionsController.spatialStreamModeFlag;
      final support =
          AudioProviderExtensionsController.spatialCodecSupportSnapshot;
      final effectiveRequestSpatial = requestSpatial && mode.allowsSpatial;

      final tracks = await _addonClient.search(
        baseUrl: addon.baseUrl,
        manifest: addon.manifest,
        query: query,
        tier: HttpAddonClient.tierLossless,
        pickedQuality: addon.pickedQuality,
        title: reqTitle,
        artist: reqArtist,
        requestSpatial: effectiveRequestSpatial,
        stereoOnly: !effectiveRequestSpatial,
      );
      if (tracks.isEmpty) return null;

      final ranked = <({AddonTrack track, double score})>[];
      for (final t in tracks) {
        if (t.isSpatialAudio &&
            !SpatialStreamPolicy.canAcceptSpatialFormat(
              spatialFormat: t.spatialFormat,
              mode: mode,
              support: support,
            )) {
          continue;
        }
        if (requireSpatial && !t.isSpatialAudio) {
          // Still consider rows if an addon returns Atmos dynamically on
          // /stream/{id} without tagging the search row.
        }
        final m = scoreTrackCandidate(
          reqTitle: reqTitle,
          reqArtist: reqArtist,
          reqDurSec: reqDurSec,
          candTitle: t.title,
          candArtist: t.artist,
          candDurSec: t.durationSec,
        );
        if (m.accepted) {
          final spatialBoost = (effectiveRequestSpatial && t.isSpatialAudio)
              ? 0.08
              : 0.0;
          final hiResBoost = (!t.isSpatialAudio && t.isHiRes) ? 0.04 : 0.0;
          ranked.add((track: t, score: m.score + spatialBoost + hiResBoost));
        }
      }
      if (ranked.isEmpty) return null;
      ranked.sort((a, b) => b.score.compareTo(a.score));

      for (final item in ranked.take(2)) {
        final tr = item.track;
        final stereoOnly = !effectiveRequestSpatial;
        AddonStream? addonStream;
        if (tr.streamUrl != null && tr.streamUrl!.isNotEmpty) {
          addonStream = AddonStream(
            url: tr.streamUrl!,
            format: tr.format,
            quality: tr.audioQuality,
            audioModes: tr.audioModes,
            explicitAtmos: tr.explicitAtmos,
          );
        } else if (tr.id.isNotEmpty) {
          addonStream = await _addonClient.fetchStream(
            baseUrl: addon.baseUrl,
            manifest: addon.manifest,
            trackId: tr.id,
            tier: HttpAddonClient.tierLossless,
            pickedQuality: addon.pickedQuality,
            requestSpatial: effectiveRequestSpatial && !stereoOnly,
            stereoOnly: stereoOnly,
          );
        }
        if (addonStream == null ||
            addonStream.url.isEmpty ||
            addonStream.encrypted) {
          continue;
        }
        if (progressiveOnly && (addonStream.isDash || addonStream.isHls)) {
          continue;
        }

        final spatialFormat = addonStream.spatialFormat.isNotEmpty
            ? addonStream.spatialFormat
            : tr.spatialFormat;
        final isSpatial = spatialFormat.isNotEmpty;

        if (SpatialStreamPolicy.shouldRejectUnexpectedSpatial(
          stereoOnly: stereoOnly,
          mode: mode,
          responseIsSpatial: isSpatial,
        )) {
          continue;
        }
        if (isSpatial &&
            !SpatialStreamPolicy.canAcceptSpatialFormat(
              spatialFormat: spatialFormat,
              mode: mode,
              support: support,
            )) {
          continue;
        }
        if (requireSpatial && !isSpatial) {
          continue;
        }

        var bitDepth = addonStream.bitDepth;
        var sampleRateHz = addonStream.sampleRateHz;
        var bitrateKbps = addonStream.bitrateKbps;
        var contentLength = 0;
        var isLossless = !isSpatial && addonStream.isLossless;
        var isHiRes = !isSpatial && addonStream.isHiRes;

        if (!isSpatial &&
            !addonStream.isDash &&
            !addonStream.isHls &&
            (isLossless ||
                addonStream.url.toLowerCase().contains('.flac')) &&
            (bitDepth == 0 || sampleRateHz == 0)) {
          final probe = await _probeFlacHeaderDetailed(addonStream.url);
          if (probe.info != null) {
            bitDepth = probe.info!.bitDepth;
            sampleRateHz = probe.info!.sampleRateHz;
            bitrateKbps = probe.info!.bitrateKbps;
            contentLength = probe.info!.contentLength;
            isLossless = true;
            isHiRes = probe.info!.isHiRes;
          }
        }

        final resolvedCodec = isSpatial
            ? (addonStream.codec.isNotEmpty
                ? addonStream.codec.toUpperCase()
                : spatialFormat)
            : (addonStream.codec.isNotEmpty
                ? addonStream.codec.toUpperCase()
                : (isLossless
                    ? 'FLAC'
                    : (addonStream.format.isNotEmpty
                        ? addonStream.format.toUpperCase()
                        : 'AUDIO')));
        final resolvedMime = addonStream.mimeType.isNotEmpty
            ? addonStream.mimeType
            : (isSpatial
                ? SpatialFormatClassifier.defaultMimeFor(spatialFormat)
                : (addonStream.isDash
                    ? 'application/dash+xml'
                    : (addonStream.isHls
                        ? 'application/vnd.apple.mpegurl'
                        : (isLossless ? 'audio/flac' : 'audio/mp4'))));

        _circuitRecordSuccess(addon.providerId);
        return ResolvedAudioStream(
          id: 'addon:${addon.id}:${tr.id.isNotEmpty ? tr.id : tr.title.hashCode}',
          url: addonStream.url,
          mimeType: resolvedMime,
          codec: resolvedCodec,
          container: addonStream.container.isNotEmpty
              ? addonStream.container.toUpperCase()
              : (addonStream.isDash
                  ? 'DASH'
                  : (addonStream.isHls ? 'HLS' : resolvedCodec)),
          source: 'addon_${addon.id}',
          providerId: addon.providerId,
          providerLabel: addon.displayName,
          bitrateKbps: bitrateKbps,
          sampleRateHz: sampleRateHz,
          bitDepth: bitDepth,
          durationSec: tr.durationSec > 0 ? tr.durationSec : reqDurSec,
          contentLength: contentLength,
          isLossless: isLossless,
          isHiRes: isHiRes,
          isSpatial: isSpatial,
          spatialFormat: spatialFormat,
          tier: isSpatial
              ? 'spatial'
              : (isHiRes ? 'hires' : (isLossless ? 'lossless' : 'high')),
          expiresAtEpochSec: _nowEpochSec() + 900,
        );
      }
      return null;
    } catch (_) {
      _circuitRecordFailure(addon.providerId);
      return null;
    }
  }

  static int _providerPriorityRank(String providerId) => switch (providerId) {
        'tidal' => 0,
        'arcod' => 1,
        'monochrome' => 2,
        'kuwo' => 3,
        'jiosaavn' => 4,
        'soundcloud' => 5,
        _ => 6,
      };

  static int _compareStreamsDesc(ResolvedAudioStream a, ResolvedAudioStream b) {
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
    final cmpProv = _providerPriorityRank(a.resolvedProviderId)
        .compareTo(_providerPriorityRank(b.resolvedProviderId));
    if (cmpProv != 0) return cmpProv;
    return a.stableId.compareTo(b.stableId);
  }

  // ===========================================================================
  // Per-Provider Search + Stream Resolution (Ported from audio_providers.php)
  // ===========================================================================

  Future<ResolvedAudioStream?> _resolveSingleProvider({
    required String providerId,
    required String query,
    required String reqTitle,
    required String reqArtist,
    required int reqDurSec,
    required bool preferHiRes,
    bool progressiveOnly = false,
  }) async {
    final candidates = switch (providerId) {
      'monochrome' => await _searchMonochrome(query),
      'tidal' => await _searchTidal(query),
      'arcod' => await _searchArcod(query),
      'kuwo' => await _searchKuwo(query),
      'jiosaavn' => await _searchJioSaavn(query),
      _ => const <_ProviderCandidate>[],
    };

    if (candidates.isEmpty) return null;

    final ranked = <({_ProviderCandidate cand, double score})>[];
    for (final cand in candidates) {
      final m = scoreTrackCandidate(
        reqTitle: reqTitle,
        reqArtist: reqArtist,
        reqDurSec: reqDurSec,
        candTitle: cand.title,
        candArtist: cand.artist,
        candDurSec: cand.durationSec,
      );
      if (m.accepted) {
        final hiResTiebreak = (preferHiRes && cand.isHiResHint) ? 0.5 : 0.0;
        ranked.add((cand: cand, score: m.score + hiResTiebreak));
      }
    }
    if (ranked.isEmpty) return null;
    ranked.sort((a, b) => b.score.compareTo(a.score));

    // Try up to the top 2 matched candidates so a single VIP stub or region-
    // restricted edition doesn't hide an otherwise playable FLAC row.
    final maxAttempts = math.min(2, ranked.length);
    for (var i = 0; i < maxAttempts; i++) {
      final cand = ranked[i].cand;
      final stream = await switch (providerId) {
        'monochrome' => _resolveMonochromeStream(cand),
        'tidal' => _resolveTidalStream(
            cand,
            preferHiRes: preferHiRes,
            progressiveOnly: progressiveOnly,
          ),
        'arcod' => _resolveArcodStream(cand),
        'kuwo' => _resolveKuwoStream(cand),
        'jiosaavn' => _resolveJioSaavnStream(cand),
        _ => Future<ResolvedAudioStream?>.value(null),
      };
      if (stream != null) return stream;
      if (!_circuitAllow(providerId)) break;
    }
    return null;
  }

  // --- Provider 1: Monochrome FLAC (tracks.monochrome.st) ---

  Future<List<_ProviderCandidate>> _searchMonochrome(String query) async {
    try {
      final res = await _dio.get<dynamic>(
        'https://tracks.monochrome.st/search/tracks',
        queryParameters: {'q': query, 'limit': 10},
        options: Options(headers: const {'Accept': 'application/json'}),
      );
      if ((res.statusCode ?? 0) != 200) {
        _circuitRecordFailure('monochrome');
        return const [];
      }
      final json = _asMap(res.data);
      final rawTracks = json?['tracks'];
      if (rawTracks is! List) {
        _circuitRecordFailure('monochrome');
        return const [];
      }
      _circuitRecordSuccess('monochrome');

      final out = <_ProviderCandidate>[];
      for (final row in rawTracks) {
        if (row is! Map) continue;
        if (row['playable'] == false) continue;
        final id = (row['trackId'] ?? row['id'] ?? '').toString().trim();
        if (!_numericIdRx.hasMatch(id)) continue;
        final title = (row['title'] ?? '').toString().trim();
        if (title.isEmpty) continue;

        final artists = <String>[];
        if (row['artistNames'] is List) {
          for (final a in row['artistNames'] as List) {
            final s = a.toString().trim();
            if (s.isNotEmpty) artists.add(s);
          }
        } else if (row['artists'] is List) {
          for (final a in row['artists'] as List) {
            if (a is Map) {
              final s = (a['name'] ?? a['displayName'] ?? '').toString().trim();
              if (s.isNotEmpty) artists.add(s);
            }
          }
        }
        if (artists.isEmpty) continue;

        final durRaw = _toDouble(row['duration']);
        if (durRaw <= 0) continue;
        final durSec =
            durRaw > 10000 ? (durRaw / 1000.0).round() : durRaw.round();
        if (durSec < 1 || durSec > 86400) continue;

        out.add(
          _ProviderCandidate(
            providerId: 'monochrome',
            providerName: 'MC FLAC',
            trackId: id,
            title: title,
            artist: artists.toSet().join(', '),
            durationSec: durSec,
          ),
        );
      }
      return out;
    } catch (_) {
      _circuitRecordFailure('monochrome');
      return const [];
    }
  }

  Future<ResolvedAudioStream?> _resolveMonochromeStream(
    _ProviderCandidate cand,
  ) async {
    final url = 'https://tracks.monochrome.st/track/${cand.trackId}';
    final probe = await _probeFlacHeaderDetailed(url);
    if (probe.info == null) {
      if (probe.statusCode == 401 || probe.statusCode == 403) {
        _circuitOpenFor('monochrome', _kAuthBlockedCooldownSec);
      } else {
        _circuitRecordFailure('monochrome');
      }
      return null;
    }
    _circuitRecordSuccess('monochrome');
    return _buildFlacStream(
      providerId: 'monochrome',
      providerLabel: probe.info!.isHiRes ? 'MC Hi-Res' : 'MC FLAC',
      trackId: cand.trackId,
      url: url,
      info: probe.info!,
      fallbackDurSec: cand.durationSec,
    );
  }

  // --- Provider 2: Tidal Hi-Res / CD FLAC (api.tidal.com + hifi.odskyler.com) ---

  Future<String?> _getTidalToken(
    String kind, {
    bool recordFailure = true,
  }) async {
    final cached = _tidalTokenCache[kind];
    if (cached != null && cached.isValid) return cached.value;

    final url = kind == 'stream'
        ? 'https://hifi.odskyler.com/token'
        : 'https://auth.odskyler.workers.dev/token';
    try {
      final res = await _dio.get<dynamic>(
        url,
        options: Options(headers: const {'Accept': 'application/json'}),
      );
      if ((res.statusCode ?? 0) != 200) {
        if (recordFailure) _circuitRecordFailure('tidal');
        return null;
      }
      final json = _asMap(res.data);
      final token = (json?['access_token'] ?? '').toString().trim();
      final exp = _toInt(json?['expires_in']);
      if (token.length < 16 || exp < 10) {
        if (recordFailure) _circuitRecordFailure('tidal');
        return null;
      }
      final ttl = math.min(86400, math.max(30, exp - 30));
      _tidalTokenCache[kind] = _TimedCache(token, _nowEpochSec() + ttl);
      return token;
    } catch (_) {
      if (recordFailure) _circuitRecordFailure('tidal');
      return null;
    }
  }

  Future<List<_ProviderCandidate>> _searchTidal(String query) async {
    // Pre-warm the stream token in parallel with the catalog token to shave
    // ~1 second off the multi-hop Tidal manifest path.
    final tokens = await Future.wait<String?>([
      _getTidalToken('catalog'),
      _getTidalToken('stream', recordFailure: false),
    ]);
    final token = tokens[0];
    if (token == null) return const [];
    try {
      final res = await _dio.get<dynamic>(
        'https://api.tidal.com/v1/search/tracks',
        queryParameters: {
          'countryCode': 'US',
          'query': query,
          'limit': 10,
          'offset': 0,
        },
        options: Options(
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ),
      );
      if ((res.statusCode ?? 0) != 200) {
        _circuitRecordFailure('tidal');
        return const [];
      }
      final json = _asMap(res.data);
      final items = json?['items'];
      if (items is! List) return const [];
      _circuitRecordSuccess('tidal');

      final out = <_ProviderCandidate>[];
      for (final item in items) {
        if (item is! Map) continue;
        final id = (item['id'] ?? '').toString().trim();
        if (!_numericIdRx.hasMatch(id)) continue;
        var title = (item['title'] ?? '').toString().trim();
        final version = (item['version'] ?? '').toString().trim();
        if (version.isNotEmpty &&
            !title.toLowerCase().contains(version.toLowerCase())) {
          title = '$title ($version)';
        }
        final dur = _toInt(item['duration']);
        if (title.isEmpty || dur <= 0) continue;

        final artists = <String>[];
        if (item['artists'] is List) {
          for (final a in item['artists'] as List) {
            if (a is Map) {
              final n = (a['name'] ?? '').toString().trim();
              if (n.isNotEmpty) artists.add(n);
            }
          }
        } else if (item['artist'] is Map) {
          final n = ((item['artist'] as Map)['name'] ?? '').toString().trim();
          if (n.isNotEmpty) artists.add(n);
        }
        if (artists.isEmpty) continue;

        final mediaMeta = item['mediaMetadata'];
        final tags = mediaMeta is Map ? mediaMeta['tags'] : null;
        final isHiRes = tags is List && tags.contains('HIRES_LOSSLESS');

        out.add(
          _ProviderCandidate(
            providerId: 'tidal',
            providerName: isHiRes ? 'TD Hi-Res' : 'TD FLAC',
            trackId: id,
            title: title,
            artist: artists.toSet().join(', '),
            durationSec: dur,
            mediaToken: isHiRes ? 'HI_RES_LOSSLESS' : 'LOSSLESS',
            isHiResHint: isHiRes,
          ),
        );
      }
      return out;
    } catch (_) {
      _circuitRecordFailure('tidal');
      return const [];
    }
  }

  Future<ResolvedAudioStream?> _resolveTidalStream(
    _ProviderCandidate cand, {
    required bool preferHiRes,
    bool progressiveOnly = false,
  }) async {
    final streamToken = await _getTidalToken('stream');
    if (streamToken == null) return null;

    final qualityOrder = (preferHiRes && cand.isHiResHint)
        ? const ['HI_RES_LOSSLESS', 'LOSSLESS']
        : const ['LOSSLESS'];

    var sawHardFailure = false;

    for (final requestedQuality in qualityOrder) {
      try {
        var res = await _dio.get<dynamic>(
          'https://hifi.odskyler.com/manifests',
          queryParameters: {'id': cand.trackId, 'quality': requestedQuality},
          options: Options(
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $streamToken',
            },
          ),
        );

        // Retry once after a short backoff if hifi.odskyler.com hits a
        // transient upstream Tidal 429 rate limit.
        if ((res.statusCode ?? 0) == 500 &&
            res.data.toString().contains('429')) {
          await Future<void>.delayed(const Duration(milliseconds: 650));
          res = await _dio.get<dynamic>(
            'https://hifi.odskyler.com/manifests',
            queryParameters: {'id': cand.trackId, 'quality': requestedQuality},
            options: Options(
              headers: {
                'Accept': 'application/json',
                'Authorization': 'Bearer $streamToken',
              },
            ),
          );
        }

        if ((res.statusCode ?? 0) != 200) {
          sawHardFailure = true;
          continue;
        }
        final json = _asMap(res.data);
        final data = json?['data'];
        final attrs = data is Map ? data['attributes'] : null;
        if (attrs is! Map || attrs['trackPresentation'] != 'FULL') {
          continue;
        }
        final uri = (attrs['uri'] ?? '').toString().trim();
        if (!uri.startsWith('https://')) continue;

        final parsedUri = Uri.tryParse(uri);
        final looksLikeMpd = parsedUri != null &&
            parsedUri.path.toLowerCase().endsWith('.mpd');

        if (looksLikeMpd) {
          if (progressiveOnly) return null;
          final dashInfo = await _probeTidalDashManifest(
            uri,
            preferHiRes: preferHiRes,
            fallbackDurSec: cand.durationSec,
          );
          if (dashInfo == null) continue;
          _circuitRecordSuccess('tidal');
          return _buildFlacStream(
            providerId: 'tidal',
            providerLabel: dashInfo.isHiRes ? 'TD Hi-Res' : 'TD FLAC',
            trackId: cand.trackId,
            url: uri,
            info: dashInfo,
            fallbackDurSec: cand.durationSec,
            mimeType: 'application/dash+xml',
          );
        }

        final probe = await _probeFlacHeaderDetailed(uri);
        if (probe.info != null) {
          _circuitRecordSuccess('tidal');
          return _buildFlacStream(
            providerId: 'tidal',
            providerLabel: probe.info!.isHiRes ? 'TD Hi-Res' : 'TD FLAC',
            trackId: cand.trackId,
            url: uri,
            info: probe.info!,
            fallbackDurSec: cand.durationSec,
          );
        }
        if (probe.isDashManifest && !progressiveOnly) {
          final dashInfo = await _probeTidalDashManifest(
            uri,
            preferHiRes: preferHiRes,
            fallbackDurSec: cand.durationSec,
          );
          if (dashInfo != null) {
            _circuitRecordSuccess('tidal');
            return _buildFlacStream(
              providerId: 'tidal',
              providerLabel: dashInfo.isHiRes ? 'TD Hi-Res' : 'TD FLAC',
              trackId: cand.trackId,
              url: uri,
              info: dashInfo,
              fallbackDurSec: cand.durationSec,
              mimeType: 'application/dash+xml',
            );
          }
        }
      } catch (_) {
        sawHardFailure = true;
      }
    }

    if (sawHardFailure) {
      _circuitRecordFailure('tidal');
    }
    return null;
  }

  Future<FlacStreamInfo?> _probeTidalDashManifest(
    String manifestUrl, {
    required bool preferHiRes,
    required int fallbackDurSec,
  }) async {
    try {
      final res = await _dio.get<String>(
        manifestUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: const {'Accept': 'application/dash+xml, application/xml, */*'},
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      if ((res.statusCode ?? 0) != 200 || res.data == null) return null;
      final parsed = parseDashFlacManifest(
        res.data!,
        preferHiRes: preferHiRes,
        fallbackDurSec: fallbackDurSec,
      );
      if (parsed == null) return null;

      // Verify the signed Tidal media initialization segment is actually live.
      if (parsed.initSegmentUrl.isNotEmpty) {
        final seg = await _dio.get<List<int>>(
          parsed.initSegmentUrl,
          options: Options(
            responseType: ResponseType.bytes,
            headers: const {'Range': 'bytes=0-31'},
            receiveTimeout: const Duration(seconds: 6),
          ),
        );
        if (!probeStatusOk(seg.statusCode) ||
            seg.data == null ||
            seg.data!.length < 8) {
          return null;
        }
      }

      return parsed.streamInfo;
    } catch (_) {
      return null;
    }
  }

  // --- Provider 3: Arcod / Qobuz FLAC (arcod.xyz) ---

  Future<List<_ProviderCandidate>> _searchArcod(String query) async {
    try {
      final res = await _dio.get<dynamic>(
        'https://arcod.xyz/api/get-music',
        queryParameters: {'q': query, 'offset': 0, 'source': 'qobuz'},
        options: Options(
          headers: const {
            'Accept': 'application/json',
            'Origin': 'https://arcod.xyz',
            'Referer': 'https://arcod.xyz/',
          },
        ),
      );
      if ((res.statusCode ?? 0) != 200) {
        _circuitRecordFailure('arcod');
        return const [];
      }
      final json = _asMap(res.data);
      final data = json?['data'];
      final tracksMap = data is Map ? data['tracks'] : null;
      final items = tracksMap is Map ? tracksMap['items'] : null;
      if (json?['success'] != true || items is! List) {
        _circuitRecordFailure('arcod');
        return const [];
      }
      _circuitRecordSuccess('arcod');

      final out = <_ProviderCandidate>[];
      for (final row in items) {
        if (row is! Map) continue;
        final tr = row['item'] is Map ? row['item'] as Map : row;
        final id = (tr['id'] ?? '').toString().trim();
        if (!_numericIdRx.hasMatch(id)) continue;
        var title = (tr['title'] ?? '').toString().trim();
        final version = (tr['version'] ?? '').toString().trim();
        if (version.isNotEmpty &&
            !title.toLowerCase().contains(version.toLowerCase())) {
          title = '$title ($version)';
        }
        final performer = tr['performer'];
        final artist =
            performer is Map ? (performer['name'] ?? '').toString().trim() : '';
        final dur = _toInt(tr['duration']);
        if (title.isEmpty || artist.isEmpty || dur < 1 || dur > 86400) {
          continue;
        }
        out.add(
          _ProviderCandidate(
            providerId: 'arcod',
            providerName: 'QB FLAC',
            trackId: id,
            title: title,
            artist: artist,
            durationSec: dur,
          ),
        );
      }
      return out;
    } catch (_) {
      _circuitRecordFailure('arcod');
      return const [];
    }
  }

  Future<ResolvedAudioStream?> _resolveArcodStream(
    _ProviderCandidate cand,
  ) async {
    try {
      final res = await _dio.get<dynamic>(
        'https://arcod.xyz/api/player/stream/${cand.trackId}',
        queryParameters: {'quality': 6},
        options: Options(
          headers: const {
            'Accept': 'application/json',
            'Referer': 'https://arcod.xyz/',
          },
        ),
      );
      if ((res.statusCode ?? 0) != 200) {
        _circuitRecordFailure('arcod');
        return null;
      }
      final json = _asMap(res.data);
      final streamUrl = (json?['url'] ?? '').toString().trim();
      final parsed = Uri.tryParse(streamUrl);
      if (parsed == null ||
          parsed.scheme != 'https' ||
          parsed.host != 'api.arcod.xyz' ||
          parsed.path != '/v2/stream/play') {
        _circuitRecordFailure('arcod');
        return null;
      }
      final info = await _probeFlacHeader(streamUrl);
      if (info == null) return null;
      _circuitRecordSuccess('arcod');
      return _buildFlacStream(
        providerId: 'arcod',
        providerLabel: info.isHiRes ? 'QB Hi-Res' : 'QB FLAC',
        trackId: cand.trackId,
        url: streamUrl,
        info: info,
        fallbackDurSec: cand.durationSec,
      );
    } catch (_) {
      _circuitRecordFailure('arcod');
      return null;
    }
  }

  // --- Provider 4: Kuwo FLAC (flac.music.hi.cn) ---

  Future<List<_ProviderCandidate>> _searchKuwo(String query) async {
    try {
      final res = await _dio.post<dynamic>(
        'https://flac.music.hi.cn/ajax.php?act=search',
        data: {
          'platform': 'kuwo',
          'keyword': query,
          'page': '1',
          'size': '15',
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: const {
            'Accept': 'application/json',
            'Origin': 'https://flac.music.hi.cn',
            'Referer': 'https://flac.music.hi.cn/',
          },
        ),
      );
      if ((res.statusCode ?? 0) != 200) {
        _circuitRecordFailure('kuwo');
        return const [];
      }
      final json = _asMap(res.data);
      if (json == null || _toInt(json['code']) != 0) {
        _circuitRecordFailure('kuwo');
        return const [];
      }
      _circuitRecordSuccess('kuwo');
      final data = json['data'];
      final rows = data is Map ? data['list'] : null;
      if (rows is! List) return const [];

      final out = <_ProviderCandidate>[];
      for (final row in rows) {
        if (row is! Map) continue;
        final id = (row['id'] ?? '').toString().trim();
        final time = (row['time'] ?? '').toString().trim();
        final sign = (row['sign'] ?? '').toString().trim();
        if (!_numericIdRx.hasMatch(id) ||
            !_numericIdRx.hasMatch(time) ||
            !_md5HexRx.hasMatch(sign)) {
          continue;
        }
        dynamic minfo = row['minfo'];
        if (minfo is String) {
          try {
            minfo = jsonDecode(minfo);
          } catch (_) {
            minfo = null;
          }
        }
        var bestFlacBitrate = 0;
        if (minfo is List) {
          for (final lv in minfo) {
            if (lv is Map &&
                (lv['format'] ?? '').toString().toLowerCase() == 'flac') {
              final br = _toInt(lv['bitrate']);
              if (br >= 700 && br <= 20000 && br > bestFlacBitrate) {
                bestFlacBitrate = br;
              }
            }
          }
        }
        if (bestFlacBitrate <= 0) continue;

        final title = decodeHtmlEntities((row['name'] ?? '').toString());
        final artist = decodeHtmlEntities((row['artist'] ?? '').toString())
            .replaceAll(RegExp(r'\s*[&、]\s*'), ', ');
        final dur = _toInt(row['duration']);
        if (title.isEmpty || artist.isEmpty || dur < 1 || dur > 86400) continue;

        out.add(
          _ProviderCandidate(
            providerId: 'kuwo',
            providerName: 'KW FLAC',
            trackId: id,
            title: title,
            artist: artist,
            durationSec: dur,
            mediaToken: '$time|$sign|$bestFlacBitrate',
          ),
        );
      }
      return out;
    } catch (_) {
      _circuitRecordFailure('kuwo');
      return const [];
    }
  }

  Future<ResolvedAudioStream?> _resolveKuwoStream(
    _ProviderCandidate cand,
  ) async {
    final parts = cand.mediaToken.split('|');
    if (parts.length != 3) return null;
    try {
      final res = await _dio.post<dynamic>(
        'https://flac.music.hi.cn/ajax.php?act=getUrl',
        data: {
          'platform': 'kuwo',
          'songid': cand.trackId,
          'format': 'flac',
          'bitrate': parts[2],
          'time': parts[0],
          'sign': parts[1],
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: const {
            'Accept': 'application/json',
            'Origin': 'https://flac.music.hi.cn',
            'Referer': 'https://flac.music.hi.cn/',
          },
        ),
      );
      if ((res.statusCode ?? 0) != 200) {
        _circuitRecordFailure('kuwo');
        return null;
      }
      final json = _asMap(res.data);
      final data = json?['data'];
      if (json == null || _toInt(json['code']) != 0 || data is! Map) {
        return null;
      }
      final fmt = (data['format'] ?? '').toString().toLowerCase();
      final url = (data['url'] ?? '').toString().trim();
      if (fmt != 'flac' || !url.startsWith('https://')) return null;

      final info = await _probeFlacHeader(url);
      if (info == null) return null;
      _circuitRecordSuccess('kuwo');
      return _buildFlacStream(
        providerId: 'kuwo',
        providerLabel: info.isHiRes ? 'KW Hi-Res' : 'KW FLAC',
        trackId: cand.trackId,
        url: url,
        info: info,
        fallbackDurSec: cand.durationSec,
      );
    } catch (_) {
      _circuitRecordFailure('kuwo');
      return null;
    }
  }

  // --- Provider 5: JioSaavn 320 kbps HQ AAC (www.jiosaavn.com/api.php) ---

  Future<List<_ProviderCandidate>> _searchJioSaavn(String query) async {
    try {
      final res = await _dio.get<dynamic>(
        'https://www.jiosaavn.com/api.php',
        queryParameters: {
          '__call': 'search.getResults',
          '_format': 'json',
          '_marker': '0',
          'api_version': '4',
          'ctx': 'web6dot0',
          'q': query,
          'n': 10,
          'p': 1,
        },
        options: Options(
          headers: const {
            'Accept': 'application/json',
            'Referer': 'https://www.jiosaavn.com/',
          },
        ),
      );
      if ((res.statusCode ?? 0) != 200) {
        _circuitRecordFailure('jiosaavn');
        return const [];
      }
      final json = _asMap(res.data);
      final results = json?['results'];
      if (results is! List) {
        _circuitRecordFailure('jiosaavn');
        return const [];
      }
      _circuitRecordSuccess('jiosaavn');

      final out = <_ProviderCandidate>[];
      for (final row in results) {
        if (row is! Map) continue;
        final info = row['more_info'] is Map
            ? row['more_info'] as Map
            : const <String, dynamic>{};
        if (info['is_dolby_content'] == true) continue;
        final id = (row['id'] ?? '').toString().trim();
        final title =
            decodeHtmlEntities((row['title'] ?? row['song'] ?? '').toString());
        final encryptedUrl =
            (info['encrypted_media_url'] ?? row['encrypted_media_url'] ?? '')
                .toString()
                .trim();
        if (id.isEmpty || title.isEmpty || encryptedUrl.isEmpty) continue;

        final dur = _toInt(info['duration'] ?? row['duration']);
        if (dur < 1 || dur > 86400) continue;

        final artists = <String>[];
        final artistMap = info['artistMap'];
        if (artistMap is Map && artistMap['primary_artists'] is List) {
          for (final a in artistMap['primary_artists'] as List) {
            if (a is Map) {
              final n = decodeHtmlEntities((a['name'] ?? '').toString());
              if (n.isNotEmpty) artists.add(n);
            }
          }
        }
        if (artists.isEmpty) {
          final rawArtist = decodeHtmlEntities(
            (row['subtitle'] ?? info['singers'] ?? '').toString(),
          );
          if (rawArtist.isNotEmpty) artists.add(rawArtist);
        }
        if (artists.isEmpty) continue;

        final o320 = info['320kbps'] ?? row['320kbps'];
        final offers320 = o320 == true || o320 == 'true' || o320 == '1';

        out.add(
          _ProviderCandidate(
            providerId: 'jiosaavn',
            providerName: 'JS 320k',
            trackId: id,
            title: title,
            artist: artists.toSet().join(', '),
            durationSec: dur,
            mediaToken: encryptedUrl,
            offers320: offers320,
          ),
        );
      }
      return out;
    } catch (_) {
      _circuitRecordFailure('jiosaavn');
      return const [];
    }
  }

  Future<ResolvedAudioStream?> _resolveJioSaavnStream(
    _ProviderCandidate cand,
  ) async {
    if (cand.mediaToken.isEmpty) return null;
    final kbps = cand.offers320 ? 320 : 160;
    try {
      final res = await _dio.get<dynamic>(
        'https://www.jiosaavn.com/api.php',
        queryParameters: {
          '__call': 'song.generateAuthToken',
          '_format': 'json',
          '_marker': '0',
          'api_version': '4',
          'ctx': 'web6dot0',
          'url': cand.mediaToken,
          'bitrate': '$kbps',
        },
        options: Options(headers: const {'Accept': 'application/json'}),
      );
      if ((res.statusCode ?? 0) != 200) {
        _circuitRecordFailure('jiosaavn');
        return null;
      }
      final json = _asMap(res.data);
      final signedUrl = (json?['auth_url'] ?? '').toString().trim();
      if (!signedUrl.startsWith('https://')) return null;

      // Quick range probe to confirm stream is live and read total size
      final probe = await _dio.get<List<int>>(
        signedUrl,
        options: Options(
          responseType: ResponseType.bytes,
          headers: const {'Range': 'bytes=0-15'},
          receiveTimeout: const Duration(seconds: 6),
        ),
      );
      final status = probe.statusCode ?? 0;
      if (status != 200 && status != 206) return null;
      final totalBytes = _parseContentRangeTotal(
        probe.headers.value('content-range') ?? '',
      );

      _circuitRecordSuccess('jiosaavn');
      return ResolvedAudioStream(
        id: 'hq:jiosaavn:${cand.trackId}',
        url: signedUrl,
        mimeType: 'audio/mp4',
        codec: 'AAC-$kbps',
        source: 'hq_jiosaavn',
        providerId: 'jiosaavn',
        providerLabel: 'JS ${kbps}k',
        container: 'M4A',
        bitrateKbps: kbps,
        sampleRateHz: 44100,
        channels: 2,
        durationSec: cand.durationSec,
        contentLength: totalBytes,
        isLossless: false,
        isHiRes: false,
        tier: kbps >= 256 ? 'hq320' : 'high',
        expiresAtEpochSec: _nowEpochSec() + 1800,
      );
    } catch (_) {
      _circuitRecordFailure('jiosaavn');
      return null;
    }
  }

  // ===========================================================================
  // Remote FLAC Header Prober & Helpers
  // ===========================================================================

  Future<FlacStreamInfo?> _probeFlacHeader(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    final res = await _probeFlacHeaderDetailed(url, headers: headers);
    return res.info;
  }

  Future<_FlacProbeResult> _probeFlacHeaderDetailed(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    try {
      final res = await _dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {
            ...headers,
            'Range': 'bytes=0-127',
          },
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final code = res.statusCode ?? 0;
      final ct = (res.headers.value('content-type') ?? '').toLowerCase();
      final bytes = res.data;
      final isDash = ct.contains('dash+xml') ||
          (bytes != null &&
              bytes.length >= 5 &&
              bytes[0] == 0x3C && // '<'
              bytes[1] == 0x3F); // '?'
      if (!probeStatusOk(code) || bytes == null || bytes.length < 42) {
        return _FlacProbeResult(statusCode: code, isDashManifest: isDash);
      }
      final totalBytes = _parseContentRangeTotal(
        res.headers.value('content-range') ?? '',
      );
      final info = parseFlacStreamInfoBytes(
        Uint8List.fromList(bytes),
        totalFileSize: totalBytes,
      );
      return _FlacProbeResult(
        info: info,
        statusCode: code,
        isDashManifest: isDash,
      );
    } catch (_) {
      return const _FlacProbeResult();
    }
  }

  ResolvedAudioStream _buildFlacStream({
    required String providerId,
    required String providerLabel,
    required String trackId,
    required String url,
    required FlacStreamInfo info,
    required int fallbackDurSec,
    String mimeType = 'audio/flac',
  }) {
    final durSec = info.durationSec > 1.0
        ? info.durationSec.round()
        : fallbackDurSec;
    return ResolvedAudioStream(
      id: 'flac:$providerId:$trackId',
      url: url,
      mimeType: mimeType,
      codec: 'FLAC',
      source: 'flac_$providerId',
      providerId: providerId,
      providerLabel: providerLabel,
      container: 'FLAC',
      bitrateKbps: info.bitrateKbps,
      sampleRateHz: info.sampleRateHz,
      bitDepth: info.bitDepth,
      channels: info.channels,
      durationSec: durSec,
      contentLength: info.contentLength,
      isLossless: true,
      isHiRes: info.isHiRes,
      tier: info.isHiRes ? 'hires' : 'lossless',
      expiresAtEpochSec: _nowEpochSec() + 1800,
    );
  }

  static bool probeStatusOk(int? code) => code == 200 || code == 206;

  static int _parseContentRangeTotal(String header) {
    final m = _contentRangeTotalRx.firstMatch(header);
    if (m == null) return 0;
    return int.tryParse(m.group(1) ?? '') ?? 0;
  }

  static String _buildSearchQuery(String title, String artist) {
    final cleanArtist = artist
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .trim();
    if (cleanArtist.isEmpty ||
        cleanArtist.toLowerCase() == 'youtube music' ||
        title.toLowerCase().contains(cleanArtist.toLowerCase())) {
      return title;
    }
    return '$title $cleanArtist';
  }

  bool _circuitAllow(String providerId) {
    final c = _circuits[providerId];
    if (c == null) return true;
    return _nowEpochSec() >= c.openUntilEpochSec;
  }

  void _circuitRecordSuccess(String providerId) {
    final c = _circuits.putIfAbsent(providerId, _CircuitState.new);
    c.consecutiveFailures = 0;
    c.openUntilEpochSec = 0;
  }

  void _circuitRecordFailure(String providerId) {
    final c = _circuits.putIfAbsent(providerId, _CircuitState.new);
    c.consecutiveFailures++;
    if (c.consecutiveFailures >= _kCircuitFailThreshold) {
      c.openUntilEpochSec = _nowEpochSec() + _kCircuitCooldownSec;
      c.consecutiveFailures = 0;
    }
  }

  void _circuitOpenFor(String providerId, int cooldownSec) {
    final c = _circuits.putIfAbsent(providerId, _CircuitState.new);
    c.openUntilEpochSec = _nowEpochSec() + cooldownSec;
    c.consecutiveFailures = 0;
  }

  static int _nowEpochSec() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  static Map<String, dynamic>? _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String && data.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  static int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v.trim()) ?? 0;
    return 0;
  }

  static double _toDouble(dynamic v) {
    if (v is double) return v;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? 0.0;
    return 0.0;
  }
}
