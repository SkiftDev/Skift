import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Flatten expensive, self-contained artwork at device resolution. A normal
/// repaint boundary retains drawing commands, which can still run every blur
/// or groove stroke on the GPU when the player animates over the artwork.
///
/// Only use for bounded artwork that doesn't sample the scene behind it.
/// Nested layers remain attached so late cover decodes invalidate the image.
class PlayerArtworkBoundary extends SingleChildRenderObjectWidget {
  const PlayerArtworkBoundary({
    required super.child,
    this.maxPixelRatio = double.infinity,
    super.key,
  }) : assert(maxPixelRatio > 0);

  /// Limit only the offscreen texture, without changing image provider keys
  /// or layout in the subtree. Useful for already-blurred artwork.
  final double maxPixelRatio;

  double _ratio(BuildContext context) =>
      MediaQuery.devicePixelRatioOf(context).clamp(0.0, maxPixelRatio);

  @override
  RenderRepaintBoundary createRenderObject(BuildContext context) =>
      _ArtworkBoundary(_ratio(context));

  @override
  void updateRenderObject(
    BuildContext context,
    RenderRepaintBoundary renderObject,
  ) {
    (renderObject as _ArtworkBoundary).pixelRatio = _ratio(context);
  }
}

class _ArtworkBoundary extends RenderRepaintBoundary {
  _ArtworkBoundary(this._pixelRatio);
  double _pixelRatio;
  set pixelRatio(double value) {
    if (_pixelRatio == value) return;
    _pixelRatio = value;
    markNeedsPaint();
  }

  @override
  OffsetLayer updateCompositedLayer({required OffsetLayer? oldLayer}) {
    final layer = (oldLayer as _ArtworkLayer?) ?? _ArtworkLayer();
    layer.size = size;
    layer.ratio = _pixelRatio;
    return layer;
  }
}

class _ArtworkLayer extends OffsetLayer {
  late Size size;
  late double ratio;

  @override
  void addToScene(ui.SceneBuilder builder) {
    final width = (size.width * ratio).ceil();
    final height = (size.height * ratio).ceil();
    if (kIsWeb ||
        width <= 0 ||
        height <= 0 ||
        width > 4096 ||
        height > 4096 ||
        width * height > 5000000 ||
        !supportsRasterization()) {
      super.addToScene(builder);
      return;
    }

    // Flutter retains the resulting engine layer until a descendant changes.
    // Do not call buildScene here, which would include this layer recursively.
    final offscreen = ui.SceneBuilder()
      ..pushTransform(Matrix4.diagonal3Values(ratio, ratio, 1).storage);
    addChildrenToScene(offscreen);
    offscreen.pop();
    final scene = offscreen.build();
    final ui.Image image;
    try {
      image = scene.toImageSync(width, height);
    } finally {
      scene.dispose();
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(1 / ratio);
    canvas.drawImage(
      image,
      Offset.zero,
      Paint()..filterQuality = FilterQuality.low,
    );
    final picture = recorder.endRecording();
    image.dispose();
    try {
      engineLayer = builder.pushOffset(
        offset.dx,
        offset.dy,
        oldLayer: engineLayer as ui.OffsetEngineLayer?,
      );
      builder.addPicture(Offset.zero, picture);
      builder.pop();
    } finally {
      picture.dispose();
    }
  }
}
