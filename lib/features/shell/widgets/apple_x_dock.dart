import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/media_track.dart';
import '../../../core/models/music_style.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../../shared/widgets/tyfs_widgets.dart';
import '../../player/now_playing_sheet.dart';
import '../../player/widgets/mini_player_cover_anchor.dart';

const double _kAppleXDockMaxWidth = 560.0;
const int appleXSearchTabIndex = 4;
const double _kAppleXDockHorizontalMargin = 14.0;

/// Signature Skift cream ivory accent used across AppleX active navigation,
/// currently playing tracks, and interactive highlights.
const Color kAppleXAccent = SkiftPalette.brandCream;

/// Resolves the readable AppleX cream ivory accent for dark surfaces and a
/// warm espresso-bronze counterpart on light surfaces.
Color appleXAccent(BuildContext context, {bool forceDark = false}) {
  final dark = forceDark || Theme.of(context).brightness == Brightness.dark;
  return dark ? kAppleXAccent : const Color(0xFF7A5622);
}

/// Apple-grade optical Liquid Glass backdrop filter: crisp medium blur with
/// mirror edge refraction + Rec.709 1.4x vibrancy saturation lift (each row
/// sums to 1.0 so neutral grays stay 100% neutral with zero color cast).
final ui.ImageFilter kAppleXLiquidGlassFilter = ui.ImageFilter.compose(
  outer: ui.ImageFilter.blur(
    sigmaX: 13.5,
    sigmaY: 13.5,
    tileMode: ui.TileMode.mirror,
  ),
  inner: const ColorFilter.matrix(<double>[
    1.3150, -0.2861, -0.0289, 0.0, 0.0,
    -0.0850, 1.1139, -0.0289, 0.0, 0.0,
    -0.0850, -0.2861, 1.3711, 0.0, 0.0,
    0.0, 0.0, 0.0, 1.0, 0.0,
  ]),
);

/// Marks subtrees already hosted inside [MobileShell] so pushed playlist routes
/// know when to render [AppleXFloatingOverlayDock] themselves.
class AppleXShellHostScope extends InheritedWidget {
  const AppleXShellHostScope({
    super.key,
    required super.child,
    this.onLibraryTintChanged,
  });

  final ValueChanged<Color?>? onLibraryTintChanged;

  static AppleXShellHostScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppleXShellHostScope>();

  @override
  bool updateShouldNotify(AppleXShellHostScope oldWidget) =>
      onLibraryTintChanged != oldWidget.onLibraryTintChanged;
}

/// A uniform glass tint keeps the backdrop visible without a bevel or shadow.
class AppleXGlassCapsule extends StatelessWidget {
  const AppleXGlassCapsule({
    super.key,
    required this.borderRadius,
    required this.dark,
    required this.child,
    this.deeper = false,
    this.tintColor,
  });

  final BorderRadius borderRadius;
  final bool dark;
  final bool deeper;
  final Color? tintColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Lift the collection wash just enough to separate glass from the page.
    // Keep the neutral material everywhere else.
    final tint = tintColor != null
        ? Color.lerp(tintColor, Colors.white, .13)!.withAlpha(deeper ? 194 : 178)
        : dark
            ? const Color(0xFF202020).withAlpha(deeper ? 194 : 178)
            : const Color(0xFFECECEF).withAlpha(deeper ? 180 : 164);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: kAppleXLiquidGlassFilter,
        child: ColoredBox(color: tint, child: child),
      ),
    );
  }
}

/// Crisp double-bar solid pause glyph matching the AppleX reference.
class _AppleXPauseGlyph extends StatelessWidget {
  const _AppleXPauseGlyph({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 18,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 5.5,
            height: 17,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(1.8),
            ),
          ),
          Container(
            width: 5.5,
            height: 17,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(1.8),
            ),
          ),
        ],
      ),
    );
  }
}

/// AppleX mini player with rounded artwork and playback controls.
class AppleXMiniPlayer extends StatefulWidget {
  const AppleXMiniPlayer({
    super.key,
    required this.title,
    required this.artist,
    required this.artworkUrl,
    required this.localCoverPath,
    required this.seed,
    required this.isLive,
    required this.isPlaying,
    required this.isBuffering,
    required this.duration,
    required this.positionListenable,
    this.showProgressBar = false,
    this.swipeToSkipEnabled = true,
    this.forceDark = false,
    this.tintColor,
    required this.onExpand,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrevious,
    this.onDockDragStart,
    this.onDockDragUpdate,
    this.onDockDragEnd,
  });

  final String title;
  final String artist;
  final String artworkUrl;
  final String localCoverPath;
  final int seed;
  final bool isLive;
  final bool isPlaying;
  final bool isBuffering;
  final Duration duration;
  final ValueListenable<Duration> positionListenable;
  final bool showProgressBar;
  final bool swipeToSkipEnabled;
  final bool forceDark;
  final Color? tintColor;
  final VoidCallback? onExpand;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback? onDockDragStart;
  final ValueChanged<double>? onDockDragUpdate;
  final ValueChanged<double>? onDockDragEnd;

  @override
  State<AppleXMiniPlayer> createState() => _AppleXMiniPlayerState();
}

class _AppleXMiniPlayerState extends State<AppleXMiniPlayer> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final dark =
        widget.forceDark || Theme.of(context).brightness == Brightness.dark;
    final primaryInk = dark ? Colors.white : const Color(0xFF0E1217);
    final secondaryInk =
        dark ? Colors.white.withAlpha(176) : const Color(0xFF56606C);
    final borderRadius = BorderRadius.circular(28);

    final innerContent = SizedBox(
      height: 56,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
            child: Row(
              children: [
                MiniPlayerCoverSlot(
                  borderRadius: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.white.withAlpha(dark ? 28 : 40),
                        width: 0.5,
                      ),
                    ),
                    child: TrackArtwork(
                      imageUrl: widget.artworkUrl,
                      localPath: widget.localCoverPath,
                      seed: widget.seed,
                      size: 38,
                      radius: 8,
                      isLive: widget.isLive,
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MarqueeText(
                        widget.title,
                        velocityPxPerSec: 30.0,
                        style: TextStyle(
                          fontSize: 13.8,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                          letterSpacing: -0.15,
                          color: primaryInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (widget.isLive)
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFF4D6A),
                                shape: BoxShape.circle,
                              ),
                            ),
                          Expanded(
                            child: MarqueeText(
                              widget.artist,
                              velocityPxPerSec: 26.0,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                height: 1.15,
                                color: secondaryInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Semantics(
                  button: true,
                  label: widget.isPlaying ? 'Pause' : 'Play',
                  child: JiggTapRegion(
                    child: GestureDetector(
                      key: const Key('mini_player_play_pause'),
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onPlayPause,
                      child: SizedBox(
                        width: 38,
                        height: 40,
                        child: Center(
                          child: widget.isBuffering
                              ? SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: primaryInk,
                                  ),
                                )
                              : (widget.isPlaying
                                  ? _AppleXPauseGlyph(color: primaryInk)
                                  : Icon(
                                      Icons.play_arrow_rounded,
                                      size: 28,
                                      color: primaryInk,
                                    )),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Semantics(
                  button: true,
                  label: 'Next track',
                  child: JiggTapRegion(
                    child: GestureDetector(
                      key: const Key('mini_player_next'),
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onNext,
                      child: SizedBox(
                        width: 38,
                        height: 40,
                        child: Center(
                          child: Icon(
                            CupertinoIcons.forward_fill,
                            size: 21,
                            color: primaryInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (widget.showProgressBar && !widget.isLive)
            Positioned(
              left: 24,
              right: 24,
              bottom: 0,
              child: RepaintBoundary(
                child: ValueListenableBuilder<Duration>(
                  valueListenable: widget.positionListenable,
                  builder: (_, pos, __) {
                    final totalMs = widget.duration.inMilliseconds;
                    final fraction = totalMs <= 0
                        ? 0.0
                        : (pos.inMilliseconds / totalMs).clamp(0.0, 1.0);
                    return SizedBox(
                      height: 1.5,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(1),
                        child: Stack(
                          children: [
                            ColoredBox(
                              color: primaryInk.withAlpha(24),
                              child: const SizedBox.expand(),
                            ),
                            FractionallySizedBox(
                              widthFactor: fraction,
                              alignment: Alignment.centerLeft,
                              child: ColoredBox(
                                color: primaryInk.withAlpha(115),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );

    return Padding(
      key: const Key('apple_x_mini_player'),
      padding: const EdgeInsets.fromLTRB(
        _kAppleXDockHorizontalMargin,
        0,
        _kAppleXDockHorizontalMargin,
        6,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kAppleXDockMaxWidth),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: widget.onExpand == null
                ? null
                : (_) => setState(() => _pressed = true),
            onTapUp: widget.onExpand == null
                ? null
                : (_) => setState(() => _pressed = false),
            onTapCancel: widget.onExpand == null
                ? null
                : () => setState(() => _pressed = false),
            onTap: widget.onExpand,
            onVerticalDragStart: widget.onDockDragStart != null
                ? (_) {
                    if (_pressed) setState(() => _pressed = false);
                    widget.onDockDragStart!();
                  }
                : null,
            onVerticalDragUpdate: widget.onDockDragUpdate != null
                ? (details) => widget.onDockDragUpdate!(details.delta.dy)
                : null,
            onVerticalDragEnd: widget.onDockDragEnd != null
                ? (details) =>
                    widget.onDockDragEnd!(details.primaryVelocity ?? 0.0)
                : null,
            onVerticalDragCancel: widget.onDockDragEnd != null
                ? () => widget.onDockDragEnd!(0.0)
                : null,
            onHorizontalDragEnd: widget.swipeToSkipEnabled
                ? (details) {
                    final v = details.primaryVelocity ?? 0.0;
                    if (v < -220) {
                      HapticFeedback.selectionClick();
                      widget.onNext();
                    } else if (v > 220) {
                      HapticFeedback.selectionClick();
                      widget.onPrevious();
                    }
                  }
                : null,
            child: AnimatedScale(
              scale: _pressed ? 0.98 : 1.0,
              duration: Duration(milliseconds: _pressed ? 80 : 160),
              curve: Curves.easeOutCubic,
              child: AppleXGlassCapsule(
                borderRadius: borderRadius,
                dark: dark,
                tintColor: widget.tintColor,
                child: innerContent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppleXNavSpec {
  const _AppleXNavSpec({
    required this.keyName,
    required this.label,
    required this.icon,
    this.tabIndex,
  });

  final String keyName;
  final String label;
  final IconData icon;
  final int? tabIndex;
}

const List<_AppleXNavSpec> _kAppleXNavSpecs = [
  _AppleXNavSpec(
    keyName: 'nav_tab_0',
    label: 'Home',
    icon: Icons.home_rounded,
    tabIndex: 0,
  ),
  _AppleXNavSpec(
    keyName: 'nav_tab_3',
    label: 'Lab',
    icon: Icons.grid_view_rounded,
    tabIndex: 3,
  ),
  _AppleXNavSpec(
    keyName: 'nav_tab_2',
    label: 'Radio',
    icon: CupertinoIcons.dot_radiowaves_left_right,
    tabIndex: 2,
  ),
  _AppleXNavSpec(
    keyName: 'nav_tab_1',
    label: 'Library',
    icon: CupertinoIcons.music_albums_fill,
    tabIndex: 1,
  ),
  _AppleXNavSpec(
    keyName: 'apple_x_nav_search',
    label: 'Search',
    icon: CupertinoIcons.search,
  ),
];

/// Five-tab AppleX navigation pill.
class AppleXBottomNavBar extends StatelessWidget {
  const AppleXBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.reduceMotion,
    required this.onSelectTab,
    required this.onSearch,
    this.searchActive = false,
    this.forceDark = false,
    this.tintColor,
  });

  final int currentIndex;
  final bool reduceMotion;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onSearch;
  final bool searchActive;
  final bool forceDark;
  final Color? tintColor;

  @override
  Widget build(BuildContext context) {
    final dark = forceDark || Theme.of(context).brightness == Brightness.dark;
    final inactiveIconColor = dark ? Colors.white : const Color(0xFF14181F);
    final inactiveLabelColor =
        dark ? Colors.white.withAlpha(232) : const Color(0xFF28303B);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomPad = math.max(10.0, bottomInset + 4.0);
    final pillRadius = BorderRadius.circular(32);

    return Padding(
      key: const Key('apple_x_bottom_nav_bar'),
      padding: EdgeInsets.fromLTRB(
        _kAppleXDockHorizontalMargin,
        0,
        _kAppleXDockHorizontalMargin,
        bottomPad,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kAppleXDockMaxWidth),
          child: AppleXGlassCapsule(
            borderRadius: pillRadius,
            dark: dark,
            tintColor: tintColor,
            deeper: true,
            child: SizedBox(
              height: 62,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    for (final item in _kAppleXNavSpecs)
                      Expanded(
                        child: _AppleXNavTabItem(
                          spec: item,
                          active: item.tabIndex != null
                              ? (!searchActive && item.tabIndex == currentIndex)
                              : searchActive,
                          activeColor: appleXAccent(context, forceDark: dark),
                          inactiveIconColor: inactiveIconColor,
                          inactiveLabelColor: inactiveLabelColor,
                          reduceMotion: reduceMotion,
                          onTap: () {
                            if (item.tabIndex != null) {
                              onSelectTab(item.tabIndex!);
                            } else {
                              onSearch();
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppleXNavTabItem extends StatelessWidget {
  const _AppleXNavTabItem({
    required this.spec,
    required this.active,
    required this.activeColor,
    required this.inactiveIconColor,
    required this.inactiveLabelColor,
    required this.reduceMotion,
    required this.onTap,
  });

  final _AppleXNavSpec spec;
  final bool active;
  final Color activeColor;
  final Color inactiveIconColor;
  final Color inactiveLabelColor;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconColor = active ? activeColor : inactiveIconColor;
    final labelColor = active ? activeColor : inactiveLabelColor;
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

    return Semantics(
      button: true,
      selected: active,
      label: spec.label,
      child: JiggTapRegion(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: Key(spec.keyName),
            onTap: onTap,
            borderRadius: BorderRadius.circular(24),
            splashColor: activeColor.withAlpha(26),
            highlightColor: activeColor.withAlpha(14),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedScale(
                    scale: active ? 1.06 : 1.0,
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      spec.icon,
                      size: 23,
                      color: iconColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    spec.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.8,
                      height: 1.05,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      letterSpacing: -0.1,
                      color: labelColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Circular user/guest profile avatar button for AppleX headers (Home, Search).
class AppleXProfileAvatarButton extends ConsumerWidget {
  const AppleXProfileAvatarButton({
    super.key,
    required this.onTap,
    this.size = 38.0,
  });

  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider.select((a) => a.user));
    final avatarUrl = ref.watch(
      appSettingsProvider.select((s) => s.effectiveAvatarUrlFor(user)),
    );
    return Semantics(
      button: true,
      label: 'Profile and settings',
      child: TyfsAvatarBadge(
        size: size,
        initials: user?.initials,
        imageUrl: avatarUrl,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
      ),
    );
  }
}

/// Floating AppleX Mini Player + Navigation Bar overlay mounted inside pushed
/// playlist routes (which sit above [MobileShell]'s root navigator).
class AppleXFloatingOverlayDock extends ConsumerWidget {
  const AppleXFloatingOverlayDock({
    super.key,
    this.tintColor,
    this.forceDark = true,
    this.searchActive = false,
    this.onSearchTap,
  });

  final Color? tintColor;
  final bool forceDark;
  final bool searchActive;
  final VoidCallback? onSearchTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabIndex = ref.watch(activeTabProvider);
    final mini = ref.watch(
      audioControllerProvider.select(
        (s) => (
          track: s.currentTrack,
          artwork: s.currentTrack?.effectiveArtwork,
          isPlaying: s.isPlaying,
          isBuffering: s.isBuffering,
          duration: s.duration,
        ),
      ),
    );
    final prefs = ref.watch(
      appSettingsProvider.select(
        (s) => (
          showProgress: s.miniPlayerShowProgress,
          swipeToSkip: s.miniPlayerSwipeToSkip,
          reduceMotion: s.reduceMotion,
          openLyrics: s.miscOpenOnLyricsTab,
        ),
      ),
    );
    final audioCtrl = ref.read(audioControllerProvider.notifier);
    final track = mini.track;
    final isLive = track != null &&
        (track.isLive || track.provider == TrackProvider.radio);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (track != null)
          AppleXMiniPlayer(
            title: context.musicTitle(track.title),
            artist: context.musicArtist(track.artist),
            artworkUrl: track.artworkUrl,
            localCoverPath: track.localCoverPath,
            seed: track.accentSeed,
            isLive: isLive,
            isPlaying: mini.isPlaying,
            isBuffering: mini.isBuffering,
            duration: mini.duration,
            positionListenable: audioCtrl.positionListenable,
            showProgressBar: prefs.showProgress,
            swipeToSkipEnabled: prefs.swipeToSkip,
            forceDark: forceDark,
            tintColor: tintColor,
            onExpand: isLive
                ? null
                : () {
                    JiggFeedback.playTap(ref);
                    NowPlayingSheet.show(
                      context,
                      initialTab: prefs.openLyrics
                          ? NowPlayingTab.lyrics
                          : NowPlayingTab.song,
                    );
                  },
            onPlayPause: () {
              JiggFeedback.playTap(ref);
              audioCtrl.togglePlayPause();
            },
            onNext: () {
              JiggFeedback.playTap(ref);
              audioCtrl.skipNext();
            },
            onPrevious: () {
              JiggFeedback.playTap(ref);
              audioCtrl.skipPrevious();
            },
          ),
        AppleXBottomNavBar(
          currentIndex: tabIndex,
          reduceMotion: prefs.reduceMotion,
          searchActive: searchActive || tabIndex == appleXSearchTabIndex,
          forceDark: forceDark,
          tintColor: tintColor,
          onSelectTab: (idx) {
            JiggFeedback.playTap(ref);
            ref.read(activeTabProvider.notifier).state = idx;
            Navigator.of(context).popUntil((route) => route.isFirst);
          },
          onSearch: () {
            JiggFeedback.playTap(ref);
            if (onSearchTap != null) {
              onSearchTap!();
              return;
            }
            ref.read(activeTabProvider.notifier).state = appleXSearchTabIndex;
            Navigator.of(context).popUntil((route) => route.isFirst);
          },
        ),
      ],
    );
  }
}

/// Docked AppleX Liquid Glass bottom bar uniting a centered mini player capsule
/// between circular Home and Quick-Tab Liquid Glass buttons — matching Skift
/// Classic UI's drag-down-to-dock / drag-up-to-undock gesture & spring physics.
class AppleXDockedMiniNavBar extends StatefulWidget {
  const AppleXDockedMiniNavBar({
    super.key,
    required this.dockProgress,
    this.squashImpact = 0.0,
    this.dragOffsetY = 0.0,
    required this.isDragging,
    required this.currentIndex,
    required this.searchActive,
    required this.reduceMotion,
    required this.title,
    required this.artist,
    required this.artworkUrl,
    required this.localCoverPath,
    required this.seed,
    required this.isLive,
    required this.isPlaying,
    required this.isBuffering,
    required this.duration,
    required this.positionListenable,
    required this.showProgressBar,
    required this.swipeToSkipEnabled,
    required this.onSelectTab,
    required this.onSearch,
    required this.onExpand,
    required this.onPlayPause,
    required this.onNext,
    required this.onPrevious,
    required this.onUndockDragStart,
    required this.onUndockDragUpdate,
    required this.onUndockDragEnd,
    this.forceDark = false,
    this.tintColor,
  });

  final double dockProgress;
  final double squashImpact;
  final double dragOffsetY;
  final bool isDragging;
  final int currentIndex;
  final bool searchActive;
  final bool reduceMotion;

  final String title;
  final String artist;
  final String artworkUrl;
  final String localCoverPath;
  final int seed;
  final bool isLive;
  final bool isPlaying;
  final bool isBuffering;
  final Duration duration;
  final ValueListenable<Duration> positionListenable;
  final bool showProgressBar;
  final bool swipeToSkipEnabled;

  final ValueChanged<int> onSelectTab;
  final VoidCallback onSearch;
  final VoidCallback? onExpand;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onUndockDragStart;
  final ValueChanged<double> onUndockDragUpdate;
  final ValueChanged<double> onUndockDragEnd;
  final bool forceDark;
  final Color? tintColor;

  @override
  State<AppleXDockedMiniNavBar> createState() => _AppleXDockedMiniNavBarState();
}

class _AppleXDockedMiniNavBarState extends State<AppleXDockedMiniNavBar> {
  bool _showQuickSwitcher = false;
  bool _pressedCenter = false;

  _AppleXNavSpec _rightSpec() {
    if (widget.searchActive) return _kAppleXNavSpecs.last;
    if (widget.currentIndex > 0) {
      for (final spec in _kAppleXNavSpecs) {
        if (spec.tabIndex == widget.currentIndex) return spec;
      }
    }
    // Default right circle to Library when Home is active.
    return _kAppleXNavSpecs[3];
  }

  Widget _buildCircleButton({
    required Key buttonKey,
    required IconData icon,
    required String label,
    required bool active,
    required bool dark,
    required Color activeColor,
    required Color inactiveColor,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    const double size = 54.0;
    final iconColor = active ? activeColor : inactiveColor;
    final duration = widget.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);

    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: AppleXGlassCapsule(
        borderRadius: BorderRadius.circular(size / 2),
        dark: dark,
        tintColor: widget.tintColor,
        deeper: true,
        child: SizedBox(
          width: size,
          height: size,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: buttonKey,
              onTap: onTap,
              onLongPress: onLongPress,
              customBorder: const CircleBorder(),
              splashColor: iconColor.withAlpha(32),
              highlightColor: iconColor.withAlpha(16),
              child: Center(
                child: AnimatedScale(
                  scale: active ? 1.08 : 1.0,
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  child: Icon(icon, size: 22.5, color: iconColor),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickSwitcher(
    BuildContext context, {
    required bool dark,
    required Color activeColor,
    required Color inactiveColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppleXGlassCapsule(
        key: const Key('apple_x_docked_quick_switcher'),
        borderRadius: BorderRadius.circular(28),
        dark: dark,
        tintColor: widget.tintColor,
        deeper: true,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                for (final item in _kAppleXNavSpecs)
                  Expanded(
                    child: _AppleXNavTabItem(
                      spec: item,
                      active: item.tabIndex != null
                          ? (!widget.searchActive &&
                              item.tabIndex == widget.currentIndex)
                          : widget.searchActive,
                      activeColor: activeColor,
                      inactiveIconColor: inactiveColor,
                      inactiveLabelColor: inactiveColor,
                      reduceMotion: widget.reduceMotion,
                      onTap: () {
                        setState(() => _showQuickSwitcher = false);
                        if (item.tabIndex != null) {
                          widget.onSelectTab(item.tabIndex!);
                        } else {
                          widget.onSearch();
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        widget.forceDark || Theme.of(context).brightness == Brightness.dark;
    final activeColor = appleXAccent(context, forceDark: dark);
    final primaryInk = dark ? Colors.white : const Color(0xFF0E1217);
    final secondaryInk =
        dark ? Colors.white.withAlpha(176) : const Color(0xFF56606C);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomPad = math.max(10.0, bottomInset + 4.0);

    final rawT = widget.dockProgress;
    final sideSlide = (1.0 - rawT) * 26.0;
    final sideScale = ui.lerpDouble(0.76, 1.0, rawT)!.clamp(0.72, 1.06);
    final centerScaleX =
        (ui.lerpDouble(1.06, 1.0, rawT)! + widget.squashImpact * 0.04)
            .clamp(0.92, 1.12);
    final centerScaleY =
        (ui.lerpDouble(0.92, 1.0, rawT)! - widget.squashImpact * 0.055)
            .clamp(0.86, 1.08);

    final homeActive = !widget.searchActive && widget.currentIndex == 0;
    final rightSpec = _rightSpec();
    final rightActive = widget.searchActive || widget.currentIndex > 0;

    final leftButton = Transform.translate(
      offset: Offset(sideSlide, 0),
      child: Transform.scale(
        scale: sideScale,
        child: _buildCircleButton(
          buttonKey: Key(
            _showQuickSwitcher ? 'apple_x_docked_home_nav' : 'nav_tab_0',
          ),
          icon: Icons.home_rounded,
          label: 'Home',
          active: homeActive,
          dark: dark,
          activeColor: activeColor,
          inactiveColor: primaryInk,
          onTap: () {
            if (_showQuickSwitcher) {
              setState(() => _showQuickSwitcher = false);
            }
            widget.onSelectTab(0);
          },
          onLongPress: () {
            HapticFeedback.selectionClick();
            setState(() => _showQuickSwitcher = !_showQuickSwitcher);
          },
        ),
      ),
    );

    final rightButton = Transform.translate(
      offset: Offset(-sideSlide, 0),
      child: Transform.scale(
        scale: sideScale,
        child: _buildCircleButton(
          buttonKey: const Key('apple_x_docked_right_nav'),
          icon: rightSpec.icon,
          label: rightActive ? 'Switch tab (${rightSpec.label})' : rightSpec.label,
          active: rightActive,
          dark: dark,
          activeColor: activeColor,
          inactiveColor: primaryInk,
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _showQuickSwitcher = !_showQuickSwitcher);
          },
          onLongPress: () {
            HapticFeedback.selectionClick();
            setState(() => _showQuickSwitcher = !_showQuickSwitcher);
          },
        ),
      ),
    );

    final centerCapsule = GestureDetector(
      key: const Key('apple_x_docked_mini_player'),
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onExpand == null
          ? null
          : (_) => setState(() => _pressedCenter = true),
      onTapUp: widget.onExpand == null
          ? null
          : (_) => setState(() => _pressedCenter = false),
      onTapCancel: widget.onExpand == null
          ? null
          : () => setState(() => _pressedCenter = false),
      onTap: widget.onExpand,
      onVerticalDragStart: (_) {
        if (_pressedCenter) setState(() => _pressedCenter = false);
        if (_showQuickSwitcher) setState(() => _showQuickSwitcher = false);
        widget.onUndockDragStart();
      },
      onVerticalDragUpdate: (details) =>
          widget.onUndockDragUpdate(details.delta.dy),
      onVerticalDragEnd: (details) =>
          widget.onUndockDragEnd(details.primaryVelocity ?? 0.0),
      onVerticalDragCancel: () => widget.onUndockDragEnd(0.0),
      onHorizontalDragEnd: widget.swipeToSkipEnabled
          ? (details) {
              final v = details.primaryVelocity ?? 0.0;
              if (v < -220) {
                HapticFeedback.selectionClick();
                widget.onNext();
              } else if (v > 220) {
                HapticFeedback.selectionClick();
                widget.onPrevious();
              }
            }
          : null,
      child: AnimatedScale(
        scale: _pressedCenter ? 0.98 : 1.0,
        duration: Duration(milliseconds: _pressedCenter ? 80 : 150),
        curve: Curves.easeOutCubic,
        child: AppleXGlassCapsule(
          borderRadius: BorderRadius.circular(28),
          dark: dark,
          tintColor: widget.tintColor,
          deeper: true,
          child: SizedBox(
            height: 54,
            child: Stack(
              children: [
                // Subtle top drag handle hinting drag-up to undock
                Positioned(
                  top: 4,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      width: 22,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: primaryInk.withAlpha(
                          widget.isDragging ? 135 : 54,
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(9, 7, 8, 7),
                  child: Row(
                    children: [
                      MiniPlayerCoverSlot(
                        borderRadius: 8,
                        child: TrackArtwork(
                          imageUrl: widget.artworkUrl,
                          localPath: widget.localCoverPath,
                          seed: widget.seed,
                          size: 36,
                          radius: 8,
                          isLive: widget.isLive,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            MarqueeText(
                              widget.title,
                              velocityPxPerSec: 28.0,
                              style: TextStyle(
                                fontSize: 13.2,
                                fontWeight: FontWeight.w600,
                                height: 1.15,
                                letterSpacing: -0.15,
                                color: primaryInk,
                              ),
                            ),
                            const SizedBox(height: 1.5),
                            MarqueeText(
                              widget.artist,
                              velocityPxPerSec: 24.0,
                              style: TextStyle(
                                fontSize: 11.4,
                                fontWeight: FontWeight.w400,
                                height: 1.15,
                                color: secondaryInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Semantics(
                        button: true,
                        label: widget.isPlaying ? 'Pause' : 'Play',
                        child: JiggTapRegion(
                          child: GestureDetector(
                            key: const Key('mini_player_play_pause'),
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.onPlayPause,
                            child: SizedBox(
                              width: 34,
                              height: 38,
                              child: Center(
                                child: widget.isBuffering
                                    ? SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: primaryInk,
                                        ),
                                      )
                                    : (widget.isPlaying
                                        ? _AppleXPauseGlyph(color: primaryInk)
                                        : Icon(
                                            Icons.play_arrow_rounded,
                                            size: 26,
                                            color: primaryInk,
                                          )),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Next track',
                        child: JiggTapRegion(
                          child: GestureDetector(
                            key: const Key('mini_player_next'),
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.onNext,
                            child: SizedBox(
                              width: 32,
                              height: 38,
                              child: Center(
                                child: Icon(
                                  CupertinoIcons.forward_fill,
                                  size: 19,
                                  color: primaryInk,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.showProgressBar && !widget.isLive)
                  Positioned(
                    left: 22,
                    right: 22,
                    bottom: 0,
                    child: RepaintBoundary(
                      child: ValueListenableBuilder<Duration>(
                        valueListenable: widget.positionListenable,
                        builder: (_, pos, __) {
                          final totalMs = widget.duration.inMilliseconds;
                          final fraction = totalMs <= 0
                              ? 0.0
                              : (pos.inMilliseconds / totalMs).clamp(0.0, 1.0);
                          return SizedBox(
                            height: 1.5,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(1),
                              child: Stack(
                                children: [
                                  ColoredBox(
                                    color: primaryInk.withAlpha(24),
                                    child: const SizedBox.expand(),
                                  ),
                                  FractionallySizedBox(
                                    widthFactor: fraction,
                                    alignment: Alignment.centerLeft,
                                    child: ColoredBox(
                                      color: activeColor.withAlpha(185),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    return Padding(
      key: const Key('apple_x_docked_mini_nav_bar'),
      padding: EdgeInsets.fromLTRB(
        _kAppleXDockHorizontalMargin,
        0,
        _kAppleXDockHorizontalMargin,
        bottomPad,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kAppleXDockMaxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: widget.reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: _showQuickSwitcher
                    ? _buildQuickSwitcher(
                        context,
                        dark: dark,
                        activeColor: activeColor,
                        inactiveColor: primaryInk,
                      )
                    : const SizedBox.shrink(),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  leftButton,
                  const SizedBox(width: 8),
                  Expanded(
                    child: Transform.translate(
                      offset: Offset(0, widget.dragOffsetY),
                      child: Transform(
                        alignment: Alignment.bottomCenter,
                        transform: Matrix4.diagonal3Values(
                          centerScaleX,
                          centerScaleY,
                          1.0,
                        ),
                        child: centerCapsule,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  rightButton,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
