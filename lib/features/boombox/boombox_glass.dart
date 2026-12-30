part of 'boombox_player.dart';

const ColorFilter _kBoomBoxGlassVibrancy = ColorFilter.matrix(<double>[
  1.3150,
  -0.2861,
  -0.0289,
  0.0,
  0.0,
  -0.0850,
  1.1139,
  -0.0289,
  0.0,
  0.0,
  -0.0850,
  -0.2861,
  1.3711,
  0.0,
  0.0,
  0.0,
  0.0,
  0.0,
  1.0,
  0.0,
]);

typedef _GlassKey = ({String artwork, int width, int height, double sigma});

/// Flatten the optical filter into a single texture in Flutter's image cache.
/// Only the soft artwork is sampled at a bounded size. The rim, highlights,
/// controls and cabinet still render at the display's native resolution.
class _GlassCover extends ImageProvider<_GlassKey> {
  _GlassCover(this.track, Size viewport, bool desk)
      : key = _key(track, viewport, desk);

  final MediaTrack track;
  final _GlassKey key;

  @override
  bool operator ==(Object other) => other is _GlassCover && other.key == key;

  @override
  int get hashCode => key.hashCode;

  static _GlassKey _key(MediaTrack track, Size viewport, bool desk) {
    final scale = math.min(1.0, 512 / viewport.longestSide);
    return (
      artwork: track.effectiveArtwork,
      width: math.max(1, (viewport.width * scale).round()),
      height: math.max(1, (viewport.height * scale).round()),
      sigma: (desk ? 26 : 16) * scale,
    );
  }

  @override
  Future<_GlassKey> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(key);

  @override
  ImageStreamCompleter loadImage(_GlassKey key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_render(key));

  Future<ImageInfo> _render(_GlassKey key) async {
    final frame = await CoverColorExtractor.loadCoverFrame(track, 512);
    if (frame == null) {
      PaintingBinding.instance.imageCache.evict(key);
      throw StateError('No cover available for the BoomBox background');
    }
    final source = frame.image;
    final input = Size(source.width.toDouble(), source.height.toDouble());
    final output = Size(key.width.toDouble(), key.height.toDouble());
    final crop = applyBoxFit(BoxFit.cover, input, output).source;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final bounds = Offset.zero & output;
    final filter = ui.ImageFilter.compose(
      outer: ui.ImageFilter.blur(
        sigmaX: key.sigma,
        sigmaY: key.sigma,
        tileMode: ui.TileMode.mirror,
      ),
      inner: _kBoomBoxGlassVibrancy,
    );
    canvas.saveLayer(bounds, Paint()..imageFilter = filter);
    canvas.drawImageRect(
        source,
        Alignment.center.inscribe(crop, Offset.zero & input),
        bounds,
        Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
    final picture = recorder.endRecording();
    try {
      return ImageInfo(image: await picture.toImage(key.width, key.height));
    } finally {
      picture.dispose();
      frame.dispose();
    }
  }
}

class _BoomBoxCoverBackdrop extends StatelessWidget {
  const _BoomBoxCoverBackdrop({
    required this.track,
    required this.cover,
    required this.desk,
    required this.reduce,
  });

  final MediaTrack track;
  final CoverAtmosphere? cover;
  final bool desk;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final atm = cover ?? CoverAtmosphere.defaultObsidian;
    final topWash = Color.lerp(atm.darkTop, const Color(0xFF0A0A0F), 0.24)!;
    final midWash = Color.lerp(atm.darkMid, const Color(0xFF0A0A0F), 0.30)!;
    final bottomWash =
        Color.lerp(atm.darkBottom, const Color(0xFF06060B), 0.36)!;

    return RepaintBoundary(
      key: const Key('boombox_cover_liquid_glass'),
      child: LayoutBuilder(
        builder: (_, bounds) {
          final w = math.max(1.0, bounds.maxWidth);
          final h = math.max(1.0, bounds.maxHeight);
          final image = _GlassCover(track, Size(w, h), desk);
          return Stack(
            fit: StackFit.expand,
            children: [
              AnimatedSwitcher(
                duration:
                    reduce ? Duration.zero : const Duration(milliseconds: 450),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: Image(
                  key: ValueKey(image.key),
                  image: image,
                  width: w,
                  height: h,
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                  errorBuilder: (_, __, ___) => const SizedBox.expand(),
                ),
              ),
              // 2. Cover-tinted atmospheric Liquid Glass body wash
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.48, 1.0],
                    colors: [
                      topWash.withAlpha(desk ? 148 : 96),
                      midWash.withAlpha(desk ? 168 : 118),
                      bottomWash.withAlpha(desk ? 204 : 162),
                    ],
                  ),
                ),
              ),
              // 3. Playlist-style top status-bar & header legibility scrim
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: topPad + 92,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.0, 0.55, 1.0],
                      colors: [
                        Color(0x66000000),
                        Color(0x22000000),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              // 4. Full-screen Liquid Glass top/bottom meniscus sheen
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.08, 0.92, 1.0],
                    colors: [
                      Color(0x1EFFFFFF),
                      Colors.transparent,
                      Colors.transparent,
                      Color(0x0CFFFFFF),
                    ],
                  ),
                ),
              ),
              // 5. Whisper-subtle diagonal wet-glass refraction sweep
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    stops: [0.0, 0.22, 0.78, 1.0],
                    colors: [
                      Color(0x1AFFFFFF),
                      Color(0x06FFFFFF),
                      Colors.transparent,
                      Color(0x0EFFFFFF),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
