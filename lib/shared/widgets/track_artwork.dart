import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/artwork_url_resolver.dart';
import '../../core/models/media_track.dart';
import '../../core/models/music_style.dart';
import '../../core/theme/cover_color_extractor.dart';
import '../../core/theme/skift_theme.dart';
import 'skift_skeleton.dart';
import 'tyfs_icons.dart';

/// Displays real track artwork — either a privately cached local cover file
/// (`localCoverPath` / file path) or a remote HTTP/HTTPS URL — with automatic
/// high-resolution CDN upgrading, HD fallback chaining (e.g. YouTube
/// `maxresdefault` → `sddefault` → `hqdefault`), high-quality filtering, a
/// smooth shimmer skeleton while loading, and a clean neutral placeholder when
/// no cover is available.
class TrackArtwork extends StatelessWidget {
  const TrackArtwork({
    required this.imageUrl,
    required this.seed,
    super.key,
    this.localPath = '',
    this.size = 56,
    this.radius = 14,
    this.isLive = false,
    this.isLoadingCover = false,
    this.deviceCover = false,
    this.cropYoutubeLetterbox = true,
    this.disableOuterClip = false,
    this.disableInnerRepaintBoundary = false,
    this.disableFade = false,
    this.fallbackVideoId = '',
  });

  static const monochromeFilter = ColorFilter.matrix([
    .213, .715, .072, 0, 0,
    .213, .715, .072, 0, 0,
    .213, .715, .072, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  static const int _maxFileExistenceEntries = 512;
  static final Map<String, bool> _localFileExistsCache = <String, bool>{};
  static final Set<String> _inFlightPrewarms = <String>{};

  /// Maps logical widget [displaySize] and [dpr] onto canonical decode buckets
  /// (`192`, `384`, `720`) so prewarmed covers share the exact same
  /// [ImageCache] key across Mini-Player, Queue, Search, Classic, Immersive,
  /// and Vinyl Deck views regardless of screen dimensions or DPR.
  static int resolveTargetPx(double displaySize, double dpr) {
    if (!displaySize.isFinite || displaySize <= 0) return 192;
    final effectiveDpr = (dpr.isFinite && dpr > 0) ? dpr : 2.5;
    final raw = (displaySize * effectiveDpr).ceil();
    if (raw <= 192) return 192;
    if (raw <= 384) return 384;
    return 720;
  }

  static Future<bool> _isInImageCache(ImageProvider provider) async {
    try {
      final key = await provider.obtainKey(ImageConfiguration.empty);
      final status = PaintingBinding.instance.imageCache.statusForKey(key);
      return status.keepAlive || status.live || status.pending;
    } catch (_) {
      return false;
    }
  }

  /// Optional test hook to intercept network thumbnail prewarming in headless tests.
  @visibleForTesting
  static Future<void> Function(
    List<String> urls,
    double displaySize,
    int targetPx,
  )? prewarmOverrideForTest;

  /// Optional test hook to observe silent upcoming player track cover prewarming.
  @visibleForTesting
  static Future<void> Function(
    List<MediaTrack> tracks,
    List<int> targetPixels,
    bool prewarmAdaptiveColors,
  )? prewarmTracksOverrideForTest;

  @visibleForTesting
  static void clearPrewarmMemoForTest() {
    _inFlightPrewarms.clear();
  }

  /// Silently preloads upcoming music player covers (both remote CDN URLs and
  /// local cover files) into disk cache and Flutter's in-memory [ImageCache] at
  /// the exact pixel dimensions used by Now Playing and Mini-Player, plus
  /// optional [CoverColorExtractor] palette warming so the next track renders
  /// with zero cover loading delay.
  static Future<void> prewarmTracks(
    BuildContext context,
    Iterable<MediaTrack> tracks, {
    required List<double> displaySizes,
    bool prewarmAdaptiveColors = false,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final trackList = tracks.toList(growable: false);
    if (trackList.isEmpty || displaySizes.isEmpty || !context.mounted) return;

    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.5;
    final targetPixels = <int>[];
    for (final s in displaySizes) {
      if (!s.isFinite || s <= 0) continue;
      final px = resolveTargetPx(s, dpr);
      if (!targetPixels.contains(px)) {
        targetPixels.add(px);
      }
    }
    if (targetPixels.isEmpty) return;

    if (prewarmTracksOverrideForTest != null) {
      try {
        await prewarmTracksOverrideForTest!(
          trackList,
          targetPixels,
          prewarmAdaptiveColors,
        );
      } catch (_) {}
      return;
    }

    final jobs = <Future<void> Function()>[];
    for (final track in trackList) {
      final localCandidate = track.localCoverPath.trim();
      final remoteCandidate = track.artworkUrl.trim();
      final isRemote = remoteCandidate.startsWith('http://') ||
          remoteCandidate.startsWith('https://') ||
          remoteCandidate.startsWith('//');

      for (final px in targetPixels) {
        if (!kIsWeb && localCandidate.isNotEmpty) {
          var path = localCandidate;
          if (path.startsWith('file://')) {
            try {
              path = Uri.parse(path).toFilePath();
            } catch (_) {
              path = path.replaceFirst('file://', '');
            }
          }
          final flightKey = 'file:$path|$px';
          if (!_inFlightPrewarms.contains(flightKey) && _fileExistsCached(path)) {
            jobs.add(() async {
              if (!context.mounted || !_inFlightPrewarms.add(flightKey)) return;
              try {
                final provider = ResizeImage.resizeIfNeeded(
                  null,
                  px,
                  FileImage(File(path)),
                );
                if (await _isInImageCache(provider) || !context.mounted) return;
                try {
                  await precacheImage(
                    provider,
                    context,
                    onError: (_, __) {},
                  );
                } catch (_) {}
              } finally {
                _inFlightPrewarms.remove(flightKey);
              }
            });
            continue;
          }
        }

        if (isRemote) {
          final flightKey = 'url:$remoteCandidate|$px';
          if (!_inFlightPrewarms.contains(flightKey)) {
            jobs.add(() async {
              if (!context.mounted || !_inFlightPrewarms.add(flightKey)) return;
              try {
                await _prewarmSingleUrl(
                  context,
                  rawUrl: remoteCandidate,
                  targetPx: px,
                );
              } finally {
                _inFlightPrewarms.remove(flightKey);
              }
            });
          }
        }
      }

      if (prewarmAdaptiveColors &&
          CoverColorExtractor.peekCached(track) == null) {
        final paletteKey = 'palette:${CoverColorExtractor.cacheKeyFor(track)}';
        if (!_inFlightPrewarms.contains(paletteKey)) {
          jobs.add(() async {
            if (!_inFlightPrewarms.add(paletteKey)) return;
            try {
              await CoverColorExtractor.resolve(track);
            } catch (_) {
            } finally {
              _inFlightPrewarms.remove(paletteKey);
            }
          });
        }
      }
    }

    if (jobs.isEmpty) return;

    // Low-concurrency background worker pool (2 concurrent) so silent cover
    // warming never competes with active playback or UI frame pacing.
    final workerCount = math.min(2, jobs.length);
    var nextIdx = 0;

    Future<void> runWorker() async {
      while (true) {
        final i = nextIdx++;
        if (i >= jobs.length || !context.mounted) return;
        await jobs[i]();
      }
    }

    try {
      await Future.wait<void>(
        List<Future<void>>.generate(workerCount, (_) => runWorker()),
      ).timeout(timeout);
    } catch (_) {
      // Silent background prewarming is strictly non-fatal.
    }
  }

  /// Selects up to [maxCount] unique remote HTTP(S) artwork URLs for initial
  /// viewport prewarming.
  static List<String> selectInitialPrewarmUrls(
    Iterable<String> rawUrls, {
    int maxCount = 10,
  }) {
    if (maxCount <= 0) return const [];
    final picked = <String>[];
    final seen = <String>{};
    for (final raw in rawUrls) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (!trimmed.startsWith('http://') &&
          !trimmed.startsWith('https://') &&
          !trimmed.startsWith('//')) {
        continue;
      }
      if (seen.add(trimmed)) {
        picked.add(trimmed);
        if (picked.length >= maxCount) break;
      }
    }
    return picked;
  }

  /// Pre-fetches and decodes the initial visible thumbnails into Flutter's
  /// `ImageCache` using the exact same `ResizeImage` + `CachedNetworkImageProvider`
  /// keys and fallback candidate memory used by [TrackArtwork].
  ///
  /// Bounded by [maxCount], [maxConcurrency], and an overall [timeout] budget so
  /// initial search covers appear instantly without hurting scrolling, RAM, or
  /// slow-network responsiveness.
  static Future<void> prewarmUrls(
    BuildContext context,
    Iterable<String> rawUrls, {
    double displaySize = 52.0,
    int maxCount = 10,
    int maxConcurrency = 5,
    Duration timeout = const Duration(milliseconds: 900),
  }) async {
    final urls = selectInitialPrewarmUrls(rawUrls, maxCount: maxCount);
    if (urls.isEmpty || !context.mounted) return;

    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.5;
    final targetPx = resolveTargetPx(displaySize, dpr);

    if (prewarmOverrideForTest != null) {
      try {
        await prewarmOverrideForTest!(urls, displaySize, targetPx)
            .timeout(timeout);
      } catch (_) {}
      return;
    }

    final workerCount = math.min(maxConcurrency.clamp(1, 6), urls.length);
    var nextIndex = 0;

    Future<void> runWorker() async {
      while (true) {
        final idx = nextIndex++;
        if (idx >= urls.length || !context.mounted) return;
        await _prewarmSingleUrl(
          context,
          rawUrl: urls[idx],
          targetPx: targetPx,
        );
      }
    }

    try {
      await Future.wait<void>(
        List<Future<void>>.generate(workerCount, (_) => runWorker()),
      ).timeout(timeout);
    } catch (_) {
      // Non-fatal: timeout or individual CDN failure lets search results appear promptly.
    }
  }

  /// Context-free silent prewarming for background playback/prefetch hooks
  /// before any player or artist UI is opened. Decodes and stores images in
  /// disk cache and Flutter's in-memory [ImageCache] at [targetPixels].
  static Future<void> prewarmUrlsSilent(
    Iterable<String> rawUrls, {
    List<int> targetPixels = const [192, 720],
    int maxCount = 6,
    int maxConcurrency = 3,
  }) async {
    final urls = selectInitialPrewarmUrls(rawUrls, maxCount: maxCount);
    if (urls.isEmpty || targetPixels.isEmpty) return;

    if (prewarmOverrideForTest != null) {
      for (final px in targetPixels) {
        try {
          await prewarmOverrideForTest!(urls, px <= 192 ? 42.0 : 360.0, px);
        } catch (_) {}
      }
      return;
    }

    try {
      PaintingBinding.instance;
    } catch (_) {
      return;
    }

    final jobs = <Future<void> Function()>[];
    for (final url in urls) {
      for (final px in targetPixels) {
        final flightKey = 'url:$url|$px';
        if (_inFlightPrewarms.contains(flightKey)) continue;
        jobs.add(() async {
          if (!_inFlightPrewarms.add(flightKey)) return;
          try {
            await _prewarmSingleUrl(
              null,
              rawUrl: url,
              targetPx: px,
            );
          } finally {
            _inFlightPrewarms.remove(flightKey);
          }
        });
      }
    }
    if (jobs.isEmpty) return;

    final workerCount = math.min(maxConcurrency.clamp(1, 4), jobs.length);
    var nextIndex = 0;

    Future<void> runWorker() async {
      while (true) {
        final idx = nextIndex++;
        if (idx >= jobs.length) return;
        await jobs[idx]();
      }
    }

    try {
      await Future.wait<void>(
        List<Future<void>>.generate(workerCount, (_) => runWorker()),
      );
    } catch (_) {}
  }

  static Future<void> _prewarmSingleProvider(
    ImageProvider provider, {
    BuildContext? context,
  }) async {
    if (context != null) {
      if (!context.mounted) return;
      var failed = false;
      try {
        await precacheImage(
          provider,
          context,
          onError: (_, __) {
            failed = true;
          },
        );
      } catch (_) {
        failed = true;
      }
      if (failed) throw StateError('precache failed');
      return;
    }

    final completer = Completer<void>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        info.dispose();
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete();
      },
      onError: (Object error, StackTrace? _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.completeError(error);
      },
    );
    stream.addListener(listener);
    await completer.future;
  }

  static Future<bool> _prewarmSingleUrl(
    BuildContext? context, {
    required String rawUrl,
    required int targetPx,
  }) async {
    final candidates = ArtworkUrlResolver.candidatesFor(
      rawUrl,
      maxTargetPx: targetPx,
    );
    if (candidates.isEmpty) return false;

    final startIdx = _ResilientNetworkArtworkState.rememberedIndexFor(rawUrl)
        .clamp(0, candidates.length - 1);

    for (var i = startIdx; i < candidates.length; i++) {
      if (context != null && !context.mounted) return false;
      final url = candidates[i];
      final isLandscapeYt = ArtworkUrlResolver.isYoutubeVideoThumb(url);
      final provider = ResizeImage.resizeIfNeeded(
        isLandscapeYt ? null : targetPx,
        isLandscapeYt ? targetPx : null,
        CachedNetworkImageProvider(url),
      );

      if (await _isInImageCache(provider)) {
        return true;
      }
      if (context != null && !context.mounted) return false;

      var failed = false;
      try {
        await _prewarmSingleProvider(provider, context: context);
      } catch (_) {
        failed = true;
      }

      if (!failed) {
        if (i != startIdx) {
          _ResilientNetworkArtworkState.rememberWorkingIndex(rawUrl, i);
        }
        return true;
      }
    }
    return false;
  }

  static bool _fileExistsCached(String path) {
    final cached = _localFileExistsCache[path];
    if (cached == true) return true;
    final exists = File(path).existsSync();
    if (_localFileExistsCache.length >= _maxFileExistenceEntries &&
        !_localFileExistsCache.containsKey(path)) {
      _localFileExistsCache.remove(_localFileExistsCache.keys.first);
    }
    _localFileExistsCache[path] = exists;
    return exists;
  }

  final String imageUrl;
  final String localPath;
  final int seed;
  final double size;
  final double radius;
  final bool isLive;
  final bool isLoadingCover;
  /// Keep the import placeholder until the first decoded device image.
  final bool deviceCover;
  final bool cropYoutubeLetterbox;
  final bool disableOuterClip;
  final bool disableInnerRepaintBoundary;
  final bool disableFade;
  final String fallbackVideoId;

  String _resolvedLocalFilePath() {
    final candidate =
        localPath.trim().isNotEmpty ? localPath.trim() : imageUrl.trim();
    if (candidate.isEmpty) return '';
    if (candidate.startsWith('http://') || candidate.startsWith('https://')) {
      return '';
    }
    if (candidate.startsWith('file://')) {
      try {
        return Uri.parse(candidate).toFilePath();
      } catch (_) {
        return candidate.replaceFirst('file://', '');
      }
    }
    return candidate;
  }

  @override
  Widget build(BuildContext context) {
    final style = context.musicStyle;
    final thumbnail = size.isFinite && size <= 100 && !disableOuterClip;
    final radius = !thumbnail ? this.radius : switch (style.thumbnails) {
      ThumbnailShape.original => this.radius,
      ThumbnailShape.square => 0.0,
      ThumbnailShape.soft => size * .24,
      ThumbnailShape.circle => size / 2,
    };
    final staticPlaceholder = _StaticCoverPlaceholder(
      size: size,
      radius: radius,
    );
    final emptyPlaceholder = _NeutralCoverPlaceholder(
      size: size,
      isLive: isLive,
    );

    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.5;
    final targetPx =
        size.isFinite && size > 0 ? resolveTargetPx(size, dpr) : null;

    Widget wrapClip(Widget child) {
      if (disableOuterClip) return child;
      final clipped = ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: child,
      );
      if (disableInnerRepaintBoundary) return clipped;
      return RepaintBoundary(child: clipped);
    }

    final still = disableFade ||
        ((deviceCover || isLoadingCover) && MediaQuery.disableAnimationsOf(context));

    Widget pendingCover() {
      final box = SkeletonBox(width: size, height: size, radius: radius);
      return still ? box : SkiftShimmer(child: box);
    }

    Widget deviceFrame(BuildContext context, Widget image, int? frame, bool sync) {
      if (sync || still) return frame == null ? pendingCover() : image;
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOut,
        child: frame == null ? pendingCover() : image,
      );
    }

    Widget resolveArtwork() {
      // 1. Privately saved local cover image file (for Local Music Library)
      if (!kIsWeb) {
        final filePath = _resolvedLocalFilePath();
        if (filePath.isNotEmpty && _fileExistsCached(filePath)) {
          return wrapClip(
            Image.file(
              File(filePath),
              width: size,
              height: size,
              fit: BoxFit.cover,
              alignment: Alignment.center,
              filterQuality: FilterQuality.medium,
              isAntiAlias: true,
              gaplessPlayback: true,
              frameBuilder: deviceCover ? deviceFrame : null,
              cacheHeight: targetPx,
              errorBuilder: (_, __, ___) {
                _localFileExistsCache.remove(filePath);
                return emptyPlaceholder;
              },
            ),
          );
        }
      }

      // 2. Remote cover artwork URL (YouTube Music / SoundCloud / Radio / Vault)
      final trimmedUrl = imageUrl.trim();
      if (trimmedUrl.startsWith('http://') ||
          trimmedUrl.startsWith('https://') ||
          trimmedUrl.startsWith('//')) {
        return wrapClip(
          _ResilientNetworkArtwork(
            rawUrl: trimmedUrl,
            size: size,
            memCacheSize: targetPx,
            cropYoutubeLetterbox: cropYoutubeLetterbox,
            disableFade: disableFade,
            loadingPlaceholder: staticPlaceholder,
            emptyPlaceholder: emptyPlaceholder,
            fallbackVideoId: fallbackVideoId,
          ),
        );
      }

      // 3. Clean neutral placeholder (no demo art)
      return disableOuterClip
          ? emptyPlaceholder
          : ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: emptyPlaceholder,
            );
    }

    // A refresh should leave an existing cover in place.
    if (isLoadingCover && localPath.trim().isEmpty) {
      return wrapClip(pendingCover());
    }
    final artwork = resolveArtwork();
    if (!thumbnail || !style.monochrome) return artwork;
    return ColorFiltered(colorFilter: monochromeFilter, child: artwork);
  }
}

/// Lightweight zero-ticker placeholder for scrolling image tiles so dozens of
/// simultaneously loading thumbnails never spawn concurrent ShaderMask layers.
class _StaticCoverPlaceholder extends StatelessWidget {
  const _StaticCoverPlaceholder({
    required this.size,
    required this.radius,
  });

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1820) : const Color(0xFFECE7F2),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Loads high-resolution remote artwork and steps smoothly through fallback
/// CDN URLs (e.g. YouTube `maxresdefault.jpg` → `sddefault.jpg` → `hqdefault.jpg`)
/// when a higher-resolution variant returns 404, caching the winning index per
/// source URL so subsequent views never re-hit 404s.
class _ResilientNetworkArtwork extends StatefulWidget {
  const _ResilientNetworkArtwork({
    required this.rawUrl,
    required this.size,
    required this.memCacheSize,
    required this.cropYoutubeLetterbox,
    this.disableFade = false,
    required this.loadingPlaceholder,
    required this.emptyPlaceholder,
    this.fallbackVideoId = '',
  });

  final String rawUrl;
  final double size;
  final int? memCacheSize;
  final bool cropYoutubeLetterbox;
  final bool disableFade;
  final Widget loadingPlaceholder;
  final Widget emptyPlaceholder;
  final String fallbackVideoId;

  @override
  State<_ResilientNetworkArtwork> createState() =>
      _ResilientNetworkArtworkState();
}

class _ResilientNetworkArtworkState extends State<_ResilientNetworkArtwork> {
  static const int _maxKnownEntries = 256;
  static final Map<String, int> _workingCandidateIndex = <String, int>{};

  static int rememberedIndexFor(String rawUrl) =>
      _workingCandidateIndex[rawUrl] ?? 0;

  static void rememberWorkingIndex(String rawUrl, int idx) {
    if (_workingCandidateIndex.length >= _maxKnownEntries &&
        !_workingCandidateIndex.containsKey(rawUrl)) {
      _workingCandidateIndex.remove(_workingCandidateIndex.keys.first);
    }
    _workingCandidateIndex[rawUrl] = idx;
  }

  late List<String> _candidates;
  late int _candidateIndex;
  bool _advancing = false;

  @override
  void initState() {
    super.initState();
    _initCandidates();
  }

  @override
  void didUpdateWidget(covariant _ResilientNetworkArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rawUrl != widget.rawUrl ||
        oldWidget.fallbackVideoId != widget.fallbackVideoId ||
        oldWidget.memCacheSize != widget.memCacheSize) {
      _initCandidates();
    }
  }

  void _initCandidates() {
    final base = ArtworkUrlResolver.candidatesFor(
      widget.rawUrl,
      maxTargetPx: widget.memCacheSize,
    );
    final vid = widget.fallbackVideoId.trim();
    if (vid.isNotEmpty) {
      final out = <String>[...base];
      for (final fb in [
        'https://i.ytimg.com/vi/$vid/hqdefault.jpg',
        'https://i.ytimg.com/vi/$vid/mqdefault.jpg',
      ]) {
        if (!out.contains(fb)) out.add(fb);
      }
      _candidates = out;
    } else {
      _candidates = base;
    }
    final remembered = _workingCandidateIndex[widget.rawUrl] ?? 0;
    _candidateIndex =
        remembered.clamp(0, math.max(0, _candidates.length - 1));
    _advancing = false;
  }

  void _rememberIndex(int idx) {
    if (_workingCandidateIndex.length >= _maxKnownEntries &&
        !_workingCandidateIndex.containsKey(widget.rawUrl)) {
      _workingCandidateIndex.remove(_workingCandidateIndex.keys.first);
    }
    _workingCandidateIndex[widget.rawUrl] = idx;
  }

  void _advanceCandidate(int failedIdx) {
    if (_advancing) return;
    final nextIdx = failedIdx + 1;
    if (nextIdx >= _candidates.length) return;
    _advancing = true;
    _rememberIndex(nextIdx);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _candidateIndex = nextIdx;
        _advancing = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_candidates.isEmpty || _candidateIndex >= _candidates.length) {
      return widget.emptyPlaceholder;
    }

    final currentIdx = _candidateIndex;
    final currentUrl = _candidates[currentIdx];
    final isLandscapeYt = ArtworkUrlResolver.isYoutubeVideoThumb(currentUrl);
    final isLetterboxedYt = widget.cropYoutubeLetterbox &&
        ArtworkUrlResolver.isLetterboxedYoutubeThumb(currentUrl);

    // For 16:9 / 4:3 YouTube video thumbnails, constrain decode height rather
    // than width so vertical resolution stays crisp when BoxFit.cover crops into
    // a square or circular vinyl disc.
    final image = CachedNetworkImage(
      key: ValueKey<String>(currentUrl),
      imageUrl: currentUrl,
      width: widget.size,
      height: widget.size,
      memCacheWidth: isLandscapeYt ? null : widget.memCacheSize,
      memCacheHeight: isLandscapeYt ? widget.memCacheSize : null,
      fit: BoxFit.cover,
      alignment: Alignment.center,
      filterQuality: FilterQuality.medium,
      fadeInDuration:
          widget.disableFade ? Duration.zero : const Duration(milliseconds: 110),
      fadeOutDuration:
          widget.disableFade ? Duration.zero : const Duration(milliseconds: 80),
      placeholder: (_, __) => widget.loadingPlaceholder,
      errorWidget: (_, __, ___) {
        if (currentIdx + 1 < _candidates.length) {
          _advanceCandidate(currentIdx);
          return widget.loadingPlaceholder;
        }
        return widget.emptyPlaceholder;
      },
    );

    if (isLetterboxedYt) {
      // 4:3 YouTube thumbs (`sddefault`/`hqdefault`) bake 12.5% black bars into
      // top & bottom (active 16:9 content is 75% of height -> 1.333x). Scaling by
      // 1.36x cleanly fills the square/circular frame with zero black bars.
      return Transform.scale(
        scale: 1.36,
        alignment: Alignment.center,
        child: image,
      );
    }
    return image;
  }
}

class _NeutralCoverPlaceholder extends StatelessWidget {
  const _NeutralCoverPlaceholder({
    required this.size,
    required this.isLive,
  });

  final double size;
  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1820) : const Color(0xFFEEEAF4),
        border: Border.all(
          color: tokens.border.withAlpha(135),
          width: 0.8,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: TyfsIcon(
              isLive ? TyfsIconGlyph.radioWave : TyfsIconGlyph.musicNote,
              size: (size * 0.34).clamp(14.0, 44.0),
              color: tokens.inkMuted.withAlpha(175),
              strokeWidth: 1.55,
            ),
          ),
          if (isLive)
            Positioned(
              right: math.max(5, size * 0.08),
              top: math.max(5, size * 0.08),
              child: Container(
                width: math.max(7, size * 0.11),
                height: math.max(7, size * 0.11),
                decoration: BoxDecoration(
                  color: SkiftPalette.coralRed,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: SkiftPalette.coralRed.withAlpha(170),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
