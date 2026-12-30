import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/artwork_url_resolver.dart';
import '../../../core/models/media_track.dart';

/// Pre-baked 32×32 ambient artwork mesh backdrop generator:
/// - Averages the decoded cover (`120×120`) into a `6×6` grid flipped
///   vertically so row 0 is the exact bottom edge of the sleeve.
/// - Lifts saturation (`1.12×`) and floors lightness (`0.045`) via HSL.
/// - Cyclically rotates rows `1..5` (seeded) to prevent face/logo mirroring.
/// - Smoothstep-resamples to `32×32` and applies 3 passes of radius-1 box blur.
/// - Draws row 0 stretched above [seamY] and the full `32×32` mesh stretched
///   below [seamY] with GPU bilinear interpolation, under a subtle
///   `0.06 → 0.30` dark scrim.
class AmbientArtworkMeshGenerator {
  AmbientArtworkMeshGenerator._();

  static const int _meshPx = 160;
  static const int _meshGrid = 8;
  static const int _meshTex = 64;
  static const int _meshBlurRadius = 2;
  static const int _meshBlurPasses = 3;
  static const double _meshVibrance = 1.12;
  static const double _meshFloor = 0.045;
  static const int _maxCacheEntries = 32;

  static final LinkedHashMap<String, ui.Image> _cache =
      LinkedHashMap<String, ui.Image>();

  static String cacheKeyFor(MediaTrack track) {
    final local = track.localCoverPath.trim();
    if (local.isNotEmpty) return 'file:$local';
    final url = track.artworkUrl.trim();
    if (url.isNotEmpty) return 'url:$url';
    return '';
  }

  static ui.Image? peekCached(MediaTrack track) {
    final key = cacheKeyFor(track);
    if (key.isEmpty) return null;
    final img = _cache.remove(key);
    if (img != null) {
      _cache[key] = img;
    }
    return img;
  }

  static Future<ui.Image?> resolve(MediaTrack track) async {
    final key = cacheKeyFor(track);
    if (key.isEmpty) return null;

    final cached = peekCached(track);
    if (cached != null) return cached;

    final providers = _providersFor(track);
    for (final provider in providers) {
      try {
        final resized = ResizeImage(provider, width: _meshPx, height: _meshPx);
        final decoded = await _decodeRgba(resized);
        if (decoded == null) continue;

        final meshRgba = _buildMeshRgba(
          decoded.rgba,
          decoded.width,
          decoded.height,
          key.hashCode,
        );
        if (meshRgba == null) continue;

        final uiImage = await _rgbaToImage(meshRgba, _meshTex, _meshTex);
        if (_cache.length >= _maxCacheEntries) {
          final oldestKey = _cache.keys.first;
          _cache.remove(oldestKey);
        }
        _cache[key] = uiImage;
        return uiImage;
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  static List<ImageProvider> _providersFor(MediaTrack track) {
    final providers = <ImageProvider>[];
    if (!kIsWeb) {
      final candidate = track.localCoverPath.trim().isNotEmpty
          ? track.localCoverPath.trim()
          : track.artworkUrl.trim();
      if (candidate.isNotEmpty &&
          !candidate.startsWith('http://') &&
          !candidate.startsWith('https://')) {
        final file = File(candidate);
        if (file.existsSync()) {
          providers.add(FileImage(file));
        }
      }
    }
    final url = track.artworkUrl.trim();
    if (url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('//')) {
      for (final c in ArtworkUrlResolver.candidatesFor(url)) {
        providers.add(CachedNetworkImageProvider(c));
      }
    }
    return providers;
  }

  static Future<({Uint8List rgba, int width, int height})?> _decodeRgba(
    ImageProvider provider,
  ) {
    final completer = Completer<({Uint8List rgba, int width, int height})?>();
    final stream = provider.resolve(const ImageConfiguration());
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool _) async {
        stream.removeListener(listener);
        try {
          final byteData = await info.image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          if (byteData == null) {
            if (!completer.isCompleted) completer.complete(null);
            return;
          }
          final result = (
            rgba: byteData.buffer.asUint8List(
              byteData.offsetInBytes,
              byteData.lengthInBytes,
            ),
            width: info.image.width,
            height: info.image.height,
          );
          if (!completer.isCompleted) completer.complete(result);
        } catch (_) {
          if (!completer.isCompleted) completer.complete(null);
        } finally {
          info.dispose();
        }
      },
      onError: (_, __) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(null);
      },
    );
    stream.addListener(listener);
    return completer.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () {
        stream.removeListener(listener);
        return null;
      },
    );
  }

  static Future<ui.Image> _rgbaToImage(Uint8List rgba, int width, int height) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  /// Builds the pre-baked ambient mesh texture:
  /// 1) 6×6 cell mean grid, flipped vertically so row 0 = bottom edge of art.
  /// 2) HSL vibrance lift (`1.12×`) + lightness floor (`0.045`).
  /// 3) Seeded cyclic row shift + optional horizontal mirror for rows `1..5`.
  /// 4) Smoothstep resample to `32×32`.
  /// 5) 3 passes of radius-1 separable box blur.
  static Uint8List? _buildMeshRgba(
    Uint8List rgba,
    int width,
    int height,
    int seed,
  ) {
    if (width < 1 || height < 1 || rgba.length < width * height * 4) {
      return null;
    }

    final cols = math.min(_meshGrid, width);
    final rows = math.min(_meshGrid, height);
    final cells = rows * cols;
    final red = Int64List(cells);
    final green = Int64List(cells);
    final blue = Int64List(cells);
    final count = Int32List(cells);

    for (var y = 0; y < height; y++) {
      // Flip vertically so row 0 is the bottom edge of the cover.
      final rowBase = (((height - 1 - y) * rows) ~/ height) * cols;
      final rowOffset = y * width * 4;
      for (var x = 0; x < width; x++) {
        final cell = rowBase + (x * cols) ~/ width;
        final idx = rowOffset + x * 4;
        red[cell] += rgba[idx];
        green[cell] += rgba[idx + 1];
        blue[cell] += rgba[idx + 2];
        count[cell]++;
      }
    }

    final grid = Int32List(cells);
    for (var c = 0; c < cells; c++) {
      final n = math.max(1, count[c]);
      final r = (red[c] ~/ n).clamp(0, 255);
      final g = (green[c] ~/ n).clamp(0, 255);
      final b = (blue[c] ~/ n).clamp(0, 255);
      grid[c] = _liftRgb(r, g, b);
    }

    final rotated = _rotateBelowSeam(grid, cols, rows, seed);
    final texels = _resampleSmoothstep(rotated, cols, rows, _meshTex);
    final scratch = Int32List(texels.length);

    for (var pass = 0; pass < _meshBlurPasses; pass++) {
      _boxBlurPass(texels, scratch, _meshTex, _meshTex, _meshBlurRadius, true);
      _boxBlurPass(scratch, texels, _meshTex, _meshTex, _meshBlurRadius, false);
    }

    final out = Uint8List(_meshTex * _meshTex * 4);
    for (var i = 0; i < texels.length; i++) {
      final argb = texels[i];
      final o = i * 4;
      out[o] = (argb >> 16) & 0xFF;
      out[o + 1] = (argb >> 8) & 0xFF;
      out[o + 2] = argb & 0xFF;
      out[o + 3] = 0xFF;
    }
    return out;
  }

  static int _liftRgb(int r, int g, int b) {
    final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
    final lifted = hsl
        .withSaturation((hsl.saturation * _meshVibrance).clamp(0.0, 1.0))
        .withLightness(math.max(hsl.lightness, _meshFloor))
        .toColor();
    return (0xFF << 24) |
        ((lifted.r * 255.0).round().clamp(0, 255) << 16) |
        ((lifted.g * 255.0).round().clamp(0, 255) << 8) |
        (lifted.b * 255.0).round().clamp(0, 255);
  }

  static Int32List _rotateBelowSeam(
    Int32List grid,
    int cols,
    int rows,
    int seed,
  ) {
    if (rows <= 1) return grid;
    final rng = math.Random(seed);
    final mirror = rng.nextBool();
    final shift = rng.nextInt(cols);
    final out = Int32List.fromList(grid);
    for (var row = 1; row < rows; row++) {
      final base = row * cols;
      for (var x = 0; x < cols; x++) {
        final src = mirror ? (cols - 1 - x) : x;
        out[base + x] = grid[base + (src + shift) % cols];
      }
    }
    return out;
  }

  static Int32List _resampleSmoothstep(
    Int32List grid,
    int cols,
    int rows,
    int size,
  ) {
    final out = Int32List(size * size);
    for (var ty = 0; ty < size; ty++) {
      final fy = (ty + 0.5) / size * rows - 0.5;
      final y0 = fy.floor().clamp(0, rows - 1);
      final y1 = math.min(y0 + 1, rows - 1);
      final wy = _smoothstep(fy - y0);
      for (var tx = 0; tx < size; tx++) {
        final fx = (tx + 0.5) / size * cols - 0.5;
        final x0 = fx.floor().clamp(0, cols - 1);
        final x1 = math.min(x0 + 1, cols - 1);
        final wx = _smoothstep(fx - x0);
        final top = _lerpArgb(grid[y0 * cols + x0], grid[y0 * cols + x1], wx);
        final bottom =
            _lerpArgb(grid[y1 * cols + x0], grid[y1 * cols + x1], wx);
        out[ty * size + tx] = _lerpArgb(top, bottom, wy);
      }
    }
    return out;
  }

  static double _smoothstep(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3.0 - 2.0 * x);
  }

  static int _lerpArgb(int from, int to, double t) {
    if (t <= 0.0) return from;
    if (t >= 1.0) return to;
    final r0 = (from >> 16) & 0xFF;
    final g0 = (from >> 8) & 0xFF;
    final b0 = from & 0xFF;
    final r1 = (to >> 16) & 0xFF;
    final g1 = (to >> 8) & 0xFF;
    final b1 = to & 0xFF;
    final r = (r0 + (r1 - r0) * t).round().clamp(0, 255);
    final g = (g0 + (g1 - g0) * t).round().clamp(0, 255);
    final b = (b0 + (b1 - b0) * t).round().clamp(0, 255);
    return (0xFF << 24) | (r << 16) | (g << 8) | b;
  }

  static void _boxBlurPass(
    Int32List source,
    Int32List target,
    int width,
    int height,
    int radius,
    bool horizontal,
  ) {
    final major = horizontal ? width : height;
    final minor = horizontal ? height : width;
    final window = radius * 2 + 1;

    for (var fixed = 0; fixed < minor; fixed++) {
      int pixelAt(int pos) {
        final clamped = pos.clamp(0, major - 1);
        return horizontal
            ? source[fixed * width + clamped]
            : source[clamped * width + fixed];
      }

      var r = 0;
      var g = 0;
      var b = 0;
      for (var o = -radius; o <= radius; o++) {
        final c = pixelAt(o);
        r += (c >> 16) & 0xFF;
        g += (c >> 8) & 0xFF;
        b += c & 0xFF;
      }
      for (var moving = 0; moving < major; moving++) {
        final idx = horizontal ? fixed * width + moving : moving * width + fixed;
        target[idx] = (0xFF << 24) |
            (((r + window ~/ 2) ~/ window).clamp(0, 255) << 16) |
            (((g + window ~/ 2) ~/ window).clamp(0, 255) << 8) |
            ((b + window ~/ 2) ~/ window).clamp(0, 255);
        final leaving = pixelAt(moving - radius);
        final entering = pixelAt(moving + radius + 1);
        r += ((entering >> 16) & 0xFF) - ((leaving >> 16) & 0xFF);
        g += ((entering >> 8) & 0xFF) - ((leaving >> 8) & 0xFF);
        b += (entering & 0xFF) - (leaving & 0xFF);
      }
    }
  }
}

/// Paints the pre-baked ambient mesh backdrop:
/// row 0 held from `0` to [seamY], full `32×32` mesh stretched from [seamY]
/// to `size.height`, topped with a subtle `0.06 → 0.30` vertical scrim.
class AmbientMeshBackdropPainter extends CustomPainter {
  const AmbientMeshBackdropPainter({
    required this.meshImage,
    required this.seamY,
    required this.fallbackTop,
    required this.fallbackBottom,
  });

  final ui.Image? meshImage;
  final double seamY;
  final Color fallbackTop;
  final Color fallbackBottom;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Fallback atmospheric gradient while the 32x32 mesh decodes (~20-50ms).
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [fallbackTop, fallbackBottom],
        ).createShader(rect),
    );

    final image = meshImage;
    if (image != null) {
      final clampedSeam = seamY.clamp(0.0, size.height);
      final paint = Paint()
        ..filterQuality = FilterQuality.high
        ..isAntiAlias = true;

      // Above seam: sample a multi-row band (not a 1px row!) with high-quality
      // filtering so there are zero vertical pixel column streaks.
      if (clampedSeam > 0.5) {
        final topSampleH = math.max(8.0, image.height * 0.28);
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), topSampleH),
          Rect.fromLTWH(0, 0, size.width, clampedSeam + 2.0),
          paint,
        );
      }

      // Below seam: stretch the smooth 64x64 mesh down to the bottom of the screen.
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(0, clampedSeam, size.width, size.height - clampedSeam),
        paint,
      );
    }

    // Gentle vertical scrim: Black @ 0.06 (top) -> Black @ 0.30 (bottom).
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withAlpha(15), // 0.06
            Colors.black.withAlpha(77), // 0.30
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(AmbientMeshBackdropPainter oldDelegate) =>
      oldDelegate.meshImage != meshImage ||
      (oldDelegate.seamY - seamY).abs() > 0.5 ||
      oldDelegate.fallbackTop != fallbackTop ||
      oldDelegate.fallbackBottom != fallbackBottom;
}
