import 'dart:ui' show DisplayFeature;

import 'package:material_ui/material_ui.dart';

/// Default display density multiplier (100% native screen size).
const double kSkiftUiDpiScale = 1.0;

/// Signature baseline logical width measured on the reference device
/// (1080x2400 @ 400 dpi -> 432.0 x 960.0 logical dp at 100%).
///
/// Devices with a smaller logical shortest side (e.g. 360–412 dp phones) are
/// automatically scaled down to match this exact proportion, while wider
/// screens (tablets/foldables) stay at 1.0x instead of zooming in.
const double kSkiftReferenceLogicalWidth = 432.0;

/// Floor for automatic viewport normalization so very narrow displays stay
/// legible.
const double kSkiftMinAutoDpiScale = 0.78;

/// AppleX adjusts text independently of viewport density and artwork size.
enum AppleXFontSize {
  small(90),
  normal(100),
  large(110),
  extraLarge(120);

  const AppleXFontSize(this.percent);
  final int percent;
  String get label => '$percent%';

  static AppleXFontSize fromPercent(int? percent) =>
      values.where((size) => size.percent == percent).firstOrNull ?? normal;
}

class _AppTextScaler extends TextScaler {
  const _AppTextScaler(this.system, this.factor);
  final TextScaler system;
  final double factor;

  @override
  double scale(double fontSize) => system.scale(fontSize) * factor;

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _AppTextScaler &&
      other.system == system &&
      other.factor == factor;

  @override
  int get hashCode => Object.hash(system, factor);
}

/// User-selectable screen size / DPI presets applied live across Skift.
enum AppScreenSize {
  compact75(
    id: '75',
    label: '75%',
    caption: '75% · Wider screen',
    subtitle: 'Smaller DPI · More fits on screen',
    scale: 0.90,
  ),
  normal100(
    id: '100',
    label: '100%',
    caption: '100% · Default',
    subtitle: 'Standard native screen size',
    scale: 1.0,
  ),
  large125(
    id: '125',
    label: '125%',
    caption: '125% · Larger text & UI',
    subtitle: 'Bigger layout for easier reading',
    scale: 1.12,
  );

  const AppScreenSize({
    required this.id,
    required this.label,
    required this.caption,
    required this.subtitle,
    required this.scale,
  });

  final String id;
  final String label;
  final String caption;
  final String subtitle;
  final double scale;

  static AppScreenSize fromId(String? raw) {
    for (final preset in AppScreenSize.values) {
      if (preset.id == raw) return preset;
    }
    return AppScreenSize.normal100;
  }
}

/// Scales the entire descendant widget tree uniformly by [scale] while
/// inversely scaling [MediaQueryData] (`size`, `padding`, `viewPadding`,
/// `viewInsets`, `systemGestureInsets`, `displayFeatures`) and adjusting
/// `devicePixelRatio` so physical pixel resolution is preserved.
class UiDpiScaleScope extends StatelessWidget {
  const UiDpiScaleScope({
    super.key,
    this.scale = kSkiftUiDpiScale,
    this.textScale = 1,
    this.referenceLogicalWidth = kSkiftReferenceLogicalWidth,
    required this.child,
  });

  final double scale;
  final double textScale;

  /// When non-null, automatically normalizes viewports narrower than this
  /// logical width so Skift maintains its signature proportions across phones.
  /// Pass `null` to disable auto-normalization and apply only [scale].
  final double? referenceLogicalWidth;

  final Widget child;

  /// Computes the automatic scale factor for [viewportSize] against
  /// [referenceWidth]. Never zooms above [maxScale] (1.0) on larger screens
  /// or below [minScale] on ultra-narrow displays.
  static double autoScaleForViewport(
    Size viewportSize, {
    double referenceWidth = kSkiftReferenceLogicalWidth,
    double minScale = kSkiftMinAutoDpiScale,
    double maxScale = 1.0,
  }) {
    final shortestSide = viewportSize.shortestSide;
    if (!shortestSide.isFinite ||
        shortestSide <= 0 ||
        !referenceWidth.isFinite ||
        referenceWidth <= 0) {
      return 1.0;
    }
    return (shortestSide / referenceWidth).clamp(minScale, maxScale).toDouble();
  }

  /// Resolves the combined user [scale] and viewport auto-normalization factor.
  static double resolveEffectiveScale(
    Size viewportSize, {
    double scale = kSkiftUiDpiScale,
    double? referenceLogicalWidth = kSkiftReferenceLogicalWidth,
  }) {
    if (!scale.isFinite || scale <= 0) {
      return 1.0;
    }
    if (referenceLogicalWidth == null) {
      return scale;
    }
    return scale *
        autoScaleForViewport(
          viewportSize,
          referenceWidth: referenceLogicalWidth,
        );
  }

  /// Pure [MediaQueryData] transform testable without a widget tree.
  static MediaQueryData scaleMediaQuery(MediaQueryData data, double scale) {
    if (!scale.isFinite || scale <= 0 || (scale - 1.0).abs() < 0.0001) {
      return data;
    }
    final inv = 1.0 / scale;
    return data.copyWith(
      size: Size(data.size.width * inv, data.size.height * inv),
      devicePixelRatio: data.devicePixelRatio * scale,
      padding: data.padding * inv,
      viewPadding: data.viewPadding * inv,
      viewInsets: data.viewInsets * inv,
      systemGestureInsets: data.systemGestureInsets * inv,
      displayFeatures: data.displayFeatures
          .map(
            (feature) => DisplayFeature(
              bounds: Rect.fromLTRB(
                feature.bounds.left * inv,
                feature.bounds.top * inv,
                feature.bounds.right * inv,
                feature.bounds.bottom * inv,
              ),
              type: feature.type,
              state: feature.state,
            ),
          )
          .toList(growable: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    final mq = textScale == 1
        ? data
        : data.copyWith(textScaler: _AppTextScaler(data.textScaler, textScale));
    final effectiveScale = resolveEffectiveScale(
      mq.size,
      scale: scale,
      referenceLogicalWidth: referenceLogicalWidth,
    );
    if (!effectiveScale.isFinite ||
        effectiveScale <= 0 ||
        (effectiveScale - 1.0).abs() < 0.0001) {
      return MediaQuery(data: mq, child: child);
    }
    final scaledMq = scaleMediaQuery(mq, effectiveScale);

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasValidBounds = constraints.hasBoundedWidth &&
            constraints.hasBoundedHeight &&
            constraints.maxWidth > 0 &&
            constraints.maxHeight > 0;
        if (!hasValidBounds) {
          return MediaQuery(
            data: scaledMq,
            child: child,
          );
        }
        final logicalWidth = constraints.maxWidth / effectiveScale;
        final logicalHeight = constraints.maxHeight / effectiveScale;
        return FittedBox(
          fit: BoxFit.contain,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: logicalWidth,
            height: logicalHeight,
            child: MediaQuery(
              data: scaledMq,
              child: child,
            ),
          ),
        );
      },
    );
  }
}
