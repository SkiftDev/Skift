import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/artwork_url_resolver.dart';
import '../../core/models/ytm_search_models.dart';
import '../../core/providers/skift_providers.dart';
import '../../shared/widgets/progressive_artwork_blur.dart';

typedef ArtistPortraitRequest = ({String name, String trackArt});

/// Statistics store track covers. Resolve a separate profile photo and keep
/// it accessible by artist name even after the in-memory search cache expires.
final listeningArtistPortraitProvider = FutureProvider.autoDispose
    .family<ImageProvider?, ArtistPortraitRequest>((ref, request) async {
  final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
  final client = ref.watch(directYtMusicClientProvider);
  final cache = CachedNetworkImageProvider.defaultCacheManager;
  final name = request.name.trim();
  final key = 'listening-portrait:${name.toLowerCase()}';
  const timeout = Duration(seconds: 5);
  var disposed = false;
  ref.onDispose(() => disposed = true);
  final saved = kIsWeb ? null : await cache.getFileFromCache(key);
  if (saved != null && (offline || saved.validTill.isAfter(DateTime.now()))) {
    return FileImage(saved.file);
  }

  // The general search resolver can return a different artist as its last
  // resort. Only accept matching names and exclude channel cover fallbacks.
  String normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
  bool matches(YtmArtistResult artist) {
    final url = artist.artworkUrl.trim();
    return normalize(artist.name) == normalize(name) &&
        url.isNotEmpty &&
        url != request.trackArt.trim() &&
        !ArtworkUrlResolver.isYoutubeVideoThumb(url);
  }

  final previous = saved == null ? null : FileImage(saved.file);
  try {
    var artist = client.peekCachedArtistByName(name);
    if (artist == null || !matches(artist)) {
      if (offline || disposed) return previous;
      final results =
          await client.searchArtists(name, limit: 8).timeout(timeout);
      artist = results.where(matches).firstOrNull;
    }
    if (artist == null || disposed) return previous;
    final url = artist.artworkUrl.trim();
    final urls = ArtworkUrlResolver.candidatesFor(url, maxTargetPx: 384);
    if (kIsWeb) return offline ? null : CachedNetworkImageProvider(urls.first);

    // Playback prewarms portraits by URL. Retain a copy by artist so that
    // offline launches need neither the search response nor the CDN URL.
    final variants = ArtworkUrlResolver.candidatesFor(url, maxTargetPx: 192);
    for (final candidate in {...urls, ...variants}) {
      final hit = await cache.getFileFromCache(candidate);
      if (hit != null) {
        try {
          await cache.putFileStream(candidate, hit.file.openRead(), key: key);
        } catch (_) {
          // A cache write failure should not hide an available photo.
        }
        return FileImage(hit.file);
      }
    }
    for (final candidate in urls) {
      if (offline || disposed) return previous;
      try {
        final file =
            await cache.getSingleFile(candidate, key: key).timeout(timeout);
        return FileImage(file);
      } catch (_) {
        // Retry the original URL if the larger CDN variant fails.
      }
    }
  } catch (_) {
    // A stale portrait is still useful when the device loses connectivity.
  }
  return previous;
});

class ListeningArtistPortrait extends ConsumerWidget {
  const ListeningArtistPortrait({
    required this.request,
    required this.reduceMotion,
    required this.fallback,
    this.progressiveBlur = false,
    super.key,
  });

  final ArtistPortraitRequest? request;
  final bool reduceMotion;
  final Widget fallback;
  final bool progressiveBlur;

  // Feather the photo itself into the live card gradient. Keep the face
  // clear and let the top and right edges run to the card's rounded corners.
  static final _left = _fade(Alignment.centerLeft, 0.14, 0.56);
  static final _bottom = _fade(Alignment.bottomCenter, 0.04, 0.42);
  static final _blur = ui.ImageFilter.blur(
    sigmaX: 28,
    sigmaY: 28,
    tileMode: ui.TileMode.clamp,
  );

  static LinearGradient _fade(Alignment edge, double start, double end) {
    const steps = 24;
    // Smoothstep reaches both ends with a flat slope. Explicit 0.0 and 1.0
    // endpoints keep Impeller's 1D gradient LUT clamped cleanly at both edges.
    Color opacity(double t) =>
        Colors.black.withAlpha((255 * t * t * (3 - 2 * t)).round());
    return LinearGradient(
      begin: edge,
      end: -edge,
      tileMode: TileMode.clamp,
      colors: [
        Colors.transparent,
        for (var i = 0; i <= steps; i++) opacity(i / steps),
        Colors.black,
      ],
      stops: [
        0.0,
        for (var i = 0; i <= steps; i++) start + (end - start) * (i / steps),
        1.0,
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artist = request;
    if (artist == null || artist.name.trim().isEmpty) {
      return ref.watch(listeningStatsProvider.select((s) => s.hydrated))
          ? fallback
          : const SizedBox.shrink();
    }
    final portrait = ref.watch(listeningArtistPortraitProvider(artist));
    if (portrait.isLoading) return const SizedBox.shrink();
    final image = portrait.valueOrNull;
    if (image == null) return fallback;

    return Image(
      key: ValueKey(artist.name),
      image: ResizeImage.resizeIfNeeded(720, null, image),
      fit: BoxFit.cover,
      alignment: progressiveBlur
          ? const Alignment(-.26, .14)
          : const Alignment(-.26, -.32),
      semanticLabel: 'Top artist, ${artist.name}',
      errorBuilder: (_, __, ___) => fallback,
      frameBuilder: (context, child, frame, synchronous) => AnimatedOpacity(
        opacity: frame == null ? 0 : 1,
        duration: reduceMotion || synchronous
            ? Duration.zero
            : const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        child: progressiveBlur
            ? _AppleXPortraitGlass(image: child)
            : Stack(
                fit: StackFit.expand,
                children: [
                  // Both layers share the same decoded frame, even during a range change.
                  ClipRect(
                    child: Opacity(
                      opacity: 0.18,
                      child: ImageFiltered(imageFilter: _blur, child: child),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topRight,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: FractionallySizedBox(
                        widthFactor: 0.58,
                        heightFactor: 0.87,
                        alignment: Alignment.topRight,
                        child: RepaintBoundary(
                          key: const Key('listening_stats_artist_portrait'),
                          child: _FeatheredPortraitMask(
                            leftFade: _left,
                            bottomFade: _bottom,
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Keep the same crop at every blur level. Fade left toward the time and
/// down toward the chart, leaving the face sharp in the top right.
class _AppleXPortraitGlass extends StatelessWidget {
  const _AppleXPortraitGlass({required this.image});
  final Widget image;

  // The deep blur has finite paint bounds on Android. Fade the composite
  // before that boundary so the card gradient continues under the time.
  static final _left =
      ProgressiveArtworkBlur.fade(.34, .74, from: Alignment.centerRight);
  static final _bottom = ProgressiveArtworkBlur.fade(.36, .99);
  static final _sharpLeft =
      ProgressiveArtworkBlur.fade(.23, .50, from: Alignment.centerRight);
  static final _softLeft =
      ProgressiveArtworkBlur.fade(.29, .59, from: Alignment.centerRight);
  static final _midLeft =
      ProgressiveArtworkBlur.fade(.36, .74, from: Alignment.centerRight);
  static final _sharpBottom = ProgressiveArtworkBlur.fade(.50, .85);
  static final _softBottom = ProgressiveArtworkBlur.fade(.45, .95);
  static final _midBottom = ProgressiveArtworkBlur.fade(.39, .99);

  static Widget _mask(LinearGradient fade, Widget child) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => fade.createShader(bounds),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final crop = Align(
      alignment: Alignment.topRight,
      child: FractionallySizedBox(
        widthFactor: .58,
        heightFactor: 1,
        child: image,
      ),
    );
    Widget blurred(ui.ImageFilter filter) => ClipRect(
          child: ImageFiltered(imageFilter: filter, child: crop),
        );
    return RepaintBoundary(
      key: const Key('listening_stats_artist_portrait'),
      child: ClipRect(
        child: _mask(
          _bottom,
          _mask(
            _left,
            Stack(
              fit: StackFit.expand,
              children: [
                Opacity(
                  opacity: .46,
                  child: blurred(ProgressiveArtworkBlur.deep),
                ),
                _mask(
                  _midLeft,
                  _mask(_midBottom, blurred(ProgressiveArtworkBlur.mid)),
                ),
                _mask(
                  _softLeft,
                  _mask(_softBottom, blurred(ProgressiveArtworkBlur.soft)),
                ),
                _mask(_sharpLeft, _mask(_sharpBottom, crop)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Applies both left and bottom smoothstep alpha masks in a single `saveLayer`.
///
/// Nested [ShaderMask] widgets at fractional horizontal offsets can leave an
/// unmasked 1px vertical edge sliver on Impeller when the layer texture rounds
/// outward past `maskRect`. Clipping the photo slightly inside the already-zero
/// fade margins and over-painting the `dstIn` gradients prevents any edge seam.
class _FeatheredPortraitMask extends SingleChildRenderObjectWidget {
  const _FeatheredPortraitMask({
    required this.leftFade,
    required this.bottomFade,
    super.child,
  });

  final LinearGradient leftFade;
  final LinearGradient bottomFade;

  @override
  _RenderFeatheredPortraitMask createRenderObject(BuildContext context) =>
      _RenderFeatheredPortraitMask(leftFade: leftFade, bottomFade: bottomFade);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderFeatheredPortraitMask renderObject,
  ) {
    renderObject
      ..leftFade = leftFade
      ..bottomFade = bottomFade;
  }
}

class _RenderFeatheredPortraitMask extends RenderProxyBox {
  _RenderFeatheredPortraitMask({
    required LinearGradient leftFade,
    required LinearGradient bottomFade,
  })  : _leftFade = leftFade,
        _bottomFade = bottomFade;

  LinearGradient _leftFade;
  LinearGradient _bottomFade;

  set leftFade(LinearGradient value) {
    if (_leftFade == value) return;
    _leftFade = value;
    markNeedsPaint();
  }

  set bottomFade(LinearGradient value) {
    if (_bottomFade == value) return;
    _bottomFade = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    final rect = offset & size;
    final maskPaintRect = rect.inflate(4.0);
    final insetLeft = math.min(2.0, size.width * 0.10);
    final insetBottom = math.min(2.0, size.height * 0.02);
    final childClip = Rect.fromLTRB(
      rect.left + insetLeft,
      rect.top,
      rect.right,
      rect.bottom - insetBottom,
    );

    final canvas = context.canvas;
    canvas.saveLayer(rect, Paint());
    canvas.save();
    canvas.clipRect(childClip);
    super.paint(context, offset);
    canvas.restore();

    final leftPaint = Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = _leftFade.createShader(rect);
    canvas.drawRect(maskPaintRect, leftPaint);

    final bottomPaint = Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = _bottomFade.createShader(rect);
    canvas.drawRect(maskPaintRect, bottomPaint);

    canvas.restore();
  }
}
