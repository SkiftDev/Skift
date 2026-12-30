import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Silky, zero-backfire clamping physics tuned for 60/120Hz feeds on Android &
/// desktop:
/// - Low 3.5px drag-start threshold (matching iOS responsiveness) so vertical
///   scrolls engage immediately instead of lagging behind 18px touch slop or
///   losing diagonal gestures to horizontal carousels.
/// - Lower ballistic friction (0.0085 vs Flutter's sticky 0.015 default) for
///   long, effortless momentum coasting without edge bounce or top-scroll recoil.
class SkiftSmoothScrollPhysics extends ClampingScrollPhysics {
  const SkiftSmoothScrollPhysics({super.parent});

  static const double _silkyFriction = 0.0085;

  @override
  SkiftSmoothScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return SkiftSmoothScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  double? get dragStartDistanceMotionThreshold => 3.5;

  @override
  double get minFlingVelocity => 38.0;

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final tolerance = toleranceFor(position);
    if (position.outOfRange) {
      double? end;
      if (position.pixels > position.maxScrollExtent) {
        end = position.maxScrollExtent;
      }
      if (position.pixels < position.minScrollExtent) {
        end = position.minScrollExtent;
      }
      if (end != null) {
        return ScrollSpringSimulation(
          spring,
          position.pixels,
          end,
          velocity.clamp(-2400.0, 2400.0),
          tolerance: tolerance,
        );
      }
    }
    if (velocity.abs() < tolerance.velocity) {
      return null;
    }
    if (velocity > 0.0 && position.pixels >= position.maxScrollExtent) {
      return null;
    }
    if (velocity < 0.0 && position.pixels <= position.minScrollExtent) {
      return null;
    }
    return ClampingScrollSimulation(
      position: position.pixels,
      velocity: velocity,
      friction: _silkyFriction,
      tolerance: tolerance,
    );
  }
}

/// App-wide flagship scroll behavior modeled after Spotify & YouTube Music:
/// - Eliminates `StretchingOverscrollIndicator` so pull-to-refresh and top-edge
///   scrolls never stretch-recoil or backfire.
/// - Silky low-friction clamping glide on Android/desktop and native normal-rate
///   bouncing momentum on iOS/macOS.
/// - Full touch, mouse, trackpad, and stylus drag support across platforms.
class SkiftScrollBehavior extends MaterialScrollBehavior {
  const SkiftScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.unknown,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    final platform = getPlatform(context);
    if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
      return const BouncingScrollPhysics(
        decelerationRate: ScrollDecelerationRate.normal,
      );
    }
    return const SkiftSmoothScrollPhysics();
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // Zero stretch or glow overscroll wrappers so RefreshIndicator and
    // top-of-feed scrolling never conflict or backfire.
    return child;
  }
}

/// Shared scroll physics presets for consistent, silky scrolling across
/// vertical feeds, horizontal rails, carousels, and modal sheets.
class SkiftScrollPhysics {
  const SkiftScrollPhysics._();

  /// Primary vertical feed physics: always scrollable for RefreshIndicator
  /// pull-to-refresh with silky low-friction deceleration (or native iOS bounce).
  static ScrollPhysics get vertical =>
      defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.macOS
          ? const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(
                decelerationRate: ScrollDecelerationRate.normal,
              ),
            )
          : const AlwaysScrollableScrollPhysics(
              parent: SkiftSmoothScrollPhysics(),
            );

  /// Horizontal shelves, chip rails, and category strips: crisp edge clamping
  /// with smooth coasting and zero horizontal rubber-band snag.
  static const ScrollPhysics horizontal = SkiftSmoothScrollPhysics();

  /// Modal bottom sheets and drawers: silky scroll with clean edge stop.
  static const ScrollPhysics sheet = SkiftSmoothScrollPhysics();

  /// Horizontal swipeable page grids (e.g., Speed Dial): snappy page fling
  /// keeping standard touch slop so vertical drags down from the top win cleanly.
  static ScrollPhysics get page =>
      defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.macOS
          ? const PageScrollPhysics(
              parent: BouncingScrollPhysics(
                decelerationRate: ScrollDecelerationRate.normal,
              ),
            )
          : const PageScrollPhysics(parent: ClampingScrollPhysics());
}
