import 'package:material_ui/material_ui.dart';

/// Viewport & ergonomics classification used across Skift's shell and player.
enum AdaptiveFormFactor {
  phonePortrait,
  phoneLandscape,
  tabletSplit,
  carDap,
}

/// Pure responsive layout specification derived from viewport dimensions and
/// the user's Car/DAP ergonomics preference.
class AdaptiveLayoutSpec {
  const AdaptiveLayoutSpec({
    required this.formFactor,
    required this.size,
    required this.useNavigationRail,
    required this.useSplitNowPlaying,
    required this.isCarDapMode,
    required this.minTouchTarget,
    required this.transportPlaySize,
    required this.transportSkipSize,
    required this.railWidth,
  });

  final AdaptiveFormFactor formFactor;
  final Size size;
  final bool useNavigationRail;
  final bool useSplitNowPlaying;
  final bool isCarDapMode;
  final double minTouchTarget;
  final double transportPlaySize;
  final double transportSkipSize;
  final double railWidth;

  bool get isLandscape => size.width > size.height;

  /// Pure resolver testable without a widget tree.
  static AdaptiveLayoutSpec resolve(
    Size size, {
    bool carDapMode = false,
  }) {
    final isLandscape = size.width > size.height;
    // Material 3 Expanded breakpoint (>= 840dp) switches bottom bar to side rail.
    final isWideTablet = size.width >= 840;
    final useRail = isWideTablet;
    final useSplit = isLandscape && size.width >= 640;

    final AdaptiveFormFactor formFactor;
    if (carDapMode) {
      formFactor = AdaptiveFormFactor.carDap;
    } else if (isWideTablet) {
      formFactor = AdaptiveFormFactor.tabletSplit;
    } else if (isLandscape) {
      formFactor = AdaptiveFormFactor.phoneLandscape;
    } else {
      formFactor = AdaptiveFormFactor.phonePortrait;
    }

    return AdaptiveLayoutSpec(
      formFactor: formFactor,
      size: size,
      useNavigationRail: useRail,
      useSplitNowPlaying: useSplit,
      isCarDapMode: carDapMode,
      minTouchTarget: carDapMode ? 64.0 : 48.0,
      transportPlaySize: carDapMode ? 88.0 : 62.0,
      transportSkipSize: carDapMode ? 46.0 : 32.0,
      railWidth: carDapMode ? 96.0 : 80.0,
    );
  }

  static AdaptiveLayoutSpec of(
    BuildContext context, {
    bool carDapMode = false,
  }) {
    return resolve(MediaQuery.sizeOf(context), carDapMode: carDapMode);
  }
}
