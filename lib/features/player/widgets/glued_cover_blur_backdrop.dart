import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/media_track.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../shared/widgets/progressive_artwork_blur.dart';
import '../../../shared/widgets/track_artwork.dart';
import 'player_artwork_boundary.dart';

/// True Apple Music-grade pixel-aligned progressive blur backdrop used by
/// Aurelia and Classic Mixify.
///
/// Every layer shares the exact same `screenW × screenH` coordinate space and
/// artwork scale (zero zoom mismatch, zero `heroH` clipping seams):
/// - Base canvas: sharp cover (`0..coverH`) seamlessly extended downward by
///   vertically stretching its bottom strip so left/center/right edge colors
///   flow straight down behind the controls.
/// - Progressive stack: `sigma: 68` (full screen) → `sigma: 28` → `sigma: 10`
///   → razor-sharp cover, each feathered via 24-stop C2 smootherStep masks so
///   the artwork melts in-place into luminous frosted blur with zero line.
class GluedCoverBlurBackdrop extends StatefulWidget {
  const GluedCoverBlurBackdrop({
    this.track,
    this.artwork,
    required this.screenW,
    required this.screenH,
    required this.heroH,
    required this.atmosphere,
    this.oldAtmosphere,
    this.morphProgress,
    this.fullBlur = false,
    this.onDoubleTap,
    super.key,
  }) : assert((track == null) != (artwork == null));

  final MediaTrack? track;

  /// A custom cover for collections without album art. As with [track], the
  /// same artwork is used at every blur level and in the extended bottom strip.
  final Widget? artwork;
  final double screenW;
  final double screenH;
  final double heroH;
  final CoverAtmosphere atmosphere;
  final CoverAtmosphere? oldAtmosphere;
  final ValueListenable<double>? morphProgress;
  final bool fullBlur;
  final VoidCallback? onDoubleTap;

  /// Normalized vertical `[start, end]` band (in `0..1` of `screenH`) where the
  /// sharp cover transitions into the progressive bottom blur and gradient veil.
  /// Shared with [MixifyTrackFade] so the ink-morph shader softens seamlessly
  /// across the exact same region with zero visible edge.
  static ({double start, double end}) blurBandFor({
    required double screenH,
    required double heroH,
    bool fullBlur = false,
  }) {
    if (fullBlur) {
      return (start: 0.0, end: 0.01);
    }
    final safeH = math.max(1.0, screenH);
    final coverH = math.max(heroH, safeH * 0.68).clamp(1.0, safeH);
    final coverFrac = (coverH / safeH).clamp(0.45, 0.92);
    final start = (coverFrac * 0.62).clamp(0.28, 0.50);
    final end = math.min(0.88, coverFrac + 0.16);
    return (start: start, end: end);
  }

  Widget _buildCoverTile(double coverH, {double? decodeSize}) {
    final track = this.track;
    return SizedBox(
      width: screenW,
      height: coverH,
      child: FittedBox(
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        clipBehavior: Clip.hardEdge,
        child: track == null
            ? SizedBox.square(
                dimension: math.max(screenW, coverH),
                child: artwork,
              )
            : TrackArtwork(
                imageUrl: track.artworkUrl,
                localPath: track.localCoverPath,
                seed: track.accentSeed,
                size: decodeSize ?? math.max(screenW, coverH),
                radius: 0,
                isLive: track.isLive,
                disableOuterClip: true,
                disableFade: true,
              ),
      ),
    );
  }

  /// Full-screen `screenW × screenH` canvas where `0..coverH` is the cover at
  /// its exact hero scale and `coverH..screenH` is a vertical color-bleed
  /// stretch of the cover's bottom 16% strip (keeping left/center/right hues
  /// aligned directly under the cover).
  Widget _buildFullCanvas(double coverH, {double? decodeSize}) {
    final coverTile = _buildCoverTile(coverH, decodeSize: decodeSize);
    final tailH = math.max(0.0, screenH - coverH);

    return SizedBox(
      width: screenW,
      height: screenH,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: coverH,
            child: coverTile,
          ),
          if (tailH > 0)
            Positioned(
              top: coverH - 1.0,
              left: 0,
              right: 0,
              height: tailH + 1.0,
              child: Transform.flip(
                flipY: true,
                child: FittedBox(
                  fit: BoxFit.fill,
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      heightFactor: 0.16,
                      child: coverTile,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  State<GluedCoverBlurBackdrop> createState() => _GluedCoverBlurBackdropState();

  // Only these inputs affect the artwork, blur filters and feather masks.
  // Theme and image-provider changes still reach the mounted descendants.
  Object get _glassInputs => (
        screenW,
        screenH,
        heroH,
        morphProgress != null,
        artwork,
        track?.artworkUrl,
        track?.localCoverPath,
        track?.accentSeed,
        track?.isLive,
      );

  Widget _buildGlass({required bool deepOnly}) {
    final safeH = math.max(1.0, screenH);
    // Cover extends deep behind the title zone so sharp & soft blur layers
    // finish fading to 0 alpha well above the cover-to-tail transition.
    final coverH = math.max(heroH, safeH * 0.68).clamp(1.0, safeH);
    final coverFrac = (coverH / safeH).clamp(0.45, 0.92);

    // Progressive feather bands (in full-screen 0..1 coordinates):
    // Sharp melts 0.42..0.58 → Soft blur (10) melts 0.48..0.66 →
    // Mid blur (28) melts 0.54..0.76 → Deep blur (68) fills the rest.
    final sharpStart = (coverFrac * 0.62).clamp(0.28, 0.50);
    final sharpEnd = (coverFrac * 0.86).clamp(sharpStart + 0.12, 0.64);
    final softStart = (coverFrac * 0.70).clamp(0.34, 0.56);
    final softEnd = (coverFrac * 0.96).clamp(softStart + 0.14, 0.72);
    final midStart = (coverFrac * 0.78).clamp(0.40, 0.62);
    final midEnd = math.min(0.88, coverFrac + 0.16);

    // Decode compact 192px texture strictly for the sigma: 68 deep-blur cloud
    // (visually identical after a 68px Gaussian blur) while keeping sharp/soft/
    // mid layers at full resolution when `!fullBlur`.
    final deepBlurCanvas = _buildFullCanvas(coverH, decodeSize: 192.0);
    final fullCanvas = deepOnly ? null : _buildFullCanvas(coverH);

    Widget feather(Widget child, double start, double end) {
      final mask = ProgressiveArtworkBlur.fade(start, end);
      return IgnorePointer(
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => mask.createShader(bounds),
          child: child,
        ),
      );
    }

    final layers = Stack(
      fit: StackFit.expand,
      children: [
        ClipRect(
          child: ImageFiltered(
            imageFilter: ProgressiveArtworkBlur.deep,
            child: deepBlurCanvas,
          ),
        ),
        if (fullCanvas != null) ...[
          feather(
            ClipRect(
              child: ImageFiltered(
                imageFilter: ProgressiveArtworkBlur.mid,
                child: fullCanvas,
              ),
            ),
            midStart,
            midEnd,
          ),
          feather(
            ClipRect(
              child: ImageFiltered(
                imageFilter: ProgressiveArtworkBlur.soft,
                child: fullCanvas,
              ),
            ),
            softStart,
            softEnd,
          ),
          feather(fullCanvas, sharpStart, sharpEnd),
        ],
      ],
    );
    if (track == null) {
      return RepaintBoundary(child: layers);
    }
    return PlayerArtworkBoundary(child: layers);
  }
}

class _GluedCoverBlurBackdropState extends State<GluedCoverBlurBackdrop> {
  // Only the current artwork is retained. Tint and scrim animate separately.
  Widget? _glass;
  Widget? _deepGlass;

  Widget _artwork() {
    if (widget.morphProgress == null) {
      return _glass ??= widget._buildGlass(deepOnly: widget.fullBlur);
    }
    // Switching lyrics should never rebuild the feathered cover or re-run
    // its three filters. Keep only the two variants of the current artwork,
    // lazily instantiating each on its first use.
    if (widget.fullBlur) {
      _deepGlass ??= widget._buildGlass(deepOnly: true);
    } else {
      _glass ??= widget._buildGlass(deepOnly: false);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(offstage: widget.fullBlur, child: _glass),
        Offstage(offstage: !widget.fullBlur, child: _deepGlass),
      ],
    );
  }

  @override
  void didUpdateWidget(GluedCoverBlurBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget._glassInputs != widget._glassInputs ||
        (widget.morphProgress == null &&
            widget.fullBlur != oldWidget.fullBlur)) {
      _glass = _deepGlass = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Contrast-clamped dark-tinted atmospheric scrim over the lower blurred
    // half: lerps the extracted deep dominant cover tone toward a dark neutral
    // base and ramps smoothly via C2 smootherStep to ~92.5% opacity (alpha 236)
    // across the controls zone so even pure white/tan covers maintain >= 4.5:1
    // WCAG contrast without looking pale, hazy, or muddy.
    final sharpStart = GluedCoverBlurBackdrop.blurBandFor(
      screenH: widget.screenH,
      heroH: widget.heroH,
    ).start;
    final scrimStart = (sharpStart - 0.04).clamp(0.24, 0.46);
    final scrimStops = <double>[
      0.0,
      scrimStart,
      for (var i = 1; i <= 14; i++)
        scrimStart + (i / 14.0) * (0.86 - scrimStart),
      1.0,
    ];

    Color resolveRichScrimBase(Color darkBottom) =>
        Color.lerp(darkBottom, const Color(0xFF0A0A0F), 0.30)!;

    List<Color> buildScrimColors(Color darkBottom) {
      final base = resolveRichScrimBase(darkBottom);
      return <Color>[
        Colors.transparent,
        Colors.transparent,
        for (var i = 1; i <= 14; i++)
          base.withAlpha(
            (ProgressiveArtworkBlur.smootherStep(i / 14.0) * 234).round(),
          ),
        base.withAlpha(242),
      ];
    }

    final fullBlur = widget.fullBlur;
    final atmosphere = widget.atmosphere;
    final prevBottom =
        widget.oldAtmosphere?.darkBottom ?? atmosphere.darkBottom;
    final nextBottom = atmosphere.darkBottom;
    final progressListenable = widget.morphProgress;

    Widget buildScrimLayer(Color darkBottom) {
      final richBase = resolveRichScrimBase(darkBottom);
      return DecoratedBox(
        decoration: BoxDecoration(
          color: fullBlur ? richBase.withAlpha(206) : null,
          gradient: fullBlur
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: buildScrimColors(darkBottom),
                  stops: scrimStops,
                ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: widget.onDoubleTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (progressListenable != null && prevBottom != nextBottom)
            ListenableBuilder(
              listenable: progressListenable,
              builder: (_, __) => ColoredBox(
                color: Color.lerp(
                  prevBottom,
                  nextBottom,
                  progressListenable.value.clamp(0.0, 1.0),
                )!,
              ),
            )
          else
            ColoredBox(color: nextBottom),

          _artwork(),

          // 5. Subtle lower legibility veil — gradient stops interpolate frame-by-frame
          //    via Color.lerp(oldBottom, newBottom, morphProgress) with zero snap.
          Positioned.fill(
            child: IgnorePointer(
              child: (progressListenable != null && prevBottom != nextBottom)
                  ? ListenableBuilder(
                      listenable: progressListenable,
                      builder: (_, __) => buildScrimLayer(
                        Color.lerp(
                          prevBottom,
                          nextBottom,
                          progressListenable.value.clamp(0.0, 1.0),
                        )!,
                      ),
                    )
                  : buildScrimLayer(nextBottom),
            ),
          ),
        ],
      ),
    );
  }
}
