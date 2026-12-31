import '../../../shared/widgets/classic_heading.dart';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/media_track.dart';
import '../../../core/models/music_style.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/animated_playing_bars.dart';
import '../../../shared/widgets/inline_svg_icons.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import '../../../shared/widgets/skift_liquid_glass_surface.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../deck/widgets/sound_lab_minimal_widgets.dart';
import '../../player/widgets/glued_cover_blur_backdrop.dart';
import '../../shell/widgets/apple_x_dock.dart';
import 'collection_motion.dart';
import 'library_artwork.dart';
import 'library_icon.dart';
import 'library_motion.dart';

/// MediaTrack equality only compares IDs. Watch the artwork separately so a
/// cover arriving after playback starts also refreshes the open collection.
({MediaTrack? track, bool isPlaying}) watchCollectionPlayback(WidgetRef ref) {
  final playback = ref.watch(
    audioControllerProvider.select(
      (s) => (
        track: s.currentTrack,
        artwork: s.currentTrack?.effectiveArtwork,
        isPlaying: s.isPlaying,
      ),
    ),
  );
  return (track: playback.track, isPlaying: playback.isPlaying);
}

MediaTrack? collectionCover(
  List<MediaTrack> tracks, {
  MediaTrack? current,
  MediaTrack? fallback,
}) {
  bool hasArt(MediaTrack track) => track.effectiveArtwork.trim().isNotEmpty;
  if (current != null) {
    final member = tracks.where((track) => track.id == current.id).firstOrNull;
    if (member != null) {
      if (hasArt(current)) return current;
      if (hasArt(member)) return member;
    }
  }
  return fallback ?? tracks.where(hasArt).firstOrNull;
}

double _heroSmootherStep(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * x * (x * (x * 6.0 - 15.0) + 10.0);
}

Color _collectionWashColor(CoverAtmosphere atmosphere) =>
    Color.lerp(atmosphere.darkBottom, const Color(0xFF0A0A0F), 0.30)!;

/// Rich muted cover-tinted atmospheric dark tone matching the AppleX editorial
/// playlist canvas (deep tinted hue derived from cover art, never pitch black).
Color _appleXWashColor(CoverAtmosphere atmosphere) {
  final blended =
      Color.lerp(atmosphere.darkMid, atmosphere.darkBottom, 0.50)!;
  final tinted = Color.lerp(blended, atmosphere.glowColor, 0.14)!;
  return Color.lerp(tinted, const Color(0xFF121212), 0.24)!;
}

class _CollectionBackdropScope extends InheritedWidget {
  const _CollectionBackdropScope({
    required this.washColor,
    required super.child,
  });

  final Color? washColor;

  static Color? maybeWashOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_CollectionBackdropScope>()
      ?.washColor;

  @override
  bool updateShouldNotify(_CollectionBackdropScope oldWidget) =>
      washColor != oldWidget.washColor;
}

/// Floating navigation stays reachable as the artwork scrolls away, while a
/// full-viewport Apple Music / Mixify-style atmospheric wash continues the
/// hero's deep dominant hue seamlessly down behind the tracklist and dock.
class CollectionFrame extends StatefulWidget {
  const CollectionFrame({
    super.key,
    required this.child,
    this.onBack,
    this.backKey,
    this.backLabel,
    this.showFloatingDock = true,
    this.toolbarKey,
    this.actions = const [],
    this.glyph,
    this.coverTrack,
    this.plainBackground = false,
  });

  final Widget child;
  final VoidCallback? onBack;
  final Key? backKey;
  final String? backLabel;
  final bool showFloatingDock;
  final Key? toolbarKey;
  final List<Widget> actions;
  final LibraryGlyph? glyph;
  final MediaTrack? coverTrack;
  final bool plainBackground;

  @override
  State<CollectionFrame> createState() => _CollectionFrameState();
}

class _CollectionFrameState extends State<CollectionFrame> {
  Future<CoverAtmosphere>? _colors;
  ValueChanged<Color?>? _shellTint;
  Color? _lastWash;

  // The Library tab and its dock are siblings. Notify the shell after layout
  // when the cover changes, and restore neutral glass on leaving the section.
  void _syncShellTint(ValueChanged<Color?>? listener, Color? wash) {
    if (_shellTint == listener && _lastWash == wash) return;
    final previous = _shellTint;
    _shellTint = listener;
    _lastWash = wash;
    if (previous == null && listener == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (previous != listener) previous?.call(null);
      if (mounted) listener?.call(wash);
    });
  }

  @override
  void dispose() {
    _syncShellTint(null, null);
    super.dispose();
  }

  void _load() {
    final track = widget.coverTrack;
    _colors = track == null ? null : CoverColorExtractor.resolve(track);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CollectionFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverTrack?.effectiveArtwork !=
        widget.coverTrack?.effectiveArtwork) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAppleX = context.tokens.isAppleX;
    final track = widget.coverTrack;
    final fallbackAtm = _nightCoverAtmosphere(widget.glyph);
    final shell = isAppleX ? AppleXShellHostScope.maybeOf(context) : null;
    final showAppleXDock = widget.showFloatingDock &&
        isAppleX && !widget.plainBackground && shell == null;

    Widget buildFrame(CoverAtmosphere atmosphere) {
      final useAtmosphericWash =
          !widget.plainBackground && (isDark || isAppleX);
      final wash = useAtmosphericWash
          ? (isAppleX
              ? _appleXWashColor(atmosphere)
              : _collectionWashColor(atmosphere))
          : null;
      _syncShellTint(shell?.onLibraryTintChanged, wash);
      final deepWash = wash == null
          ? null
          : Color.lerp(
              wash,
              isAppleX ? const Color(0xFF0D0D0D) : const Color(0xFF04060D),
              isAppleX ? 0.34 : 0.44,
            )!;
      const tailSteps = 10;
      const tailStart = 0.56;

      return _CollectionBackdropScope(
        washColor: wash,
        child: SafeArea(
          top: false,
          bottom: false,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (wash != null && deepWash != null)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          wash,
                          wash,
                          for (var i = 1; i <= tailSteps; i++)
                            Color.lerp(
                              wash,
                              deepWash,
                              _heroSmootherStep(i / tailSteps),
                            )!,
                        ],
                        stops: [
                          0.0,
                          tailStart,
                          for (var i = 1; i <= tailSteps; i++)
                            tailStart + (i / tailSteps) * (1.0 - tailStart),
                        ],
                      ),
                    ),
                  ),
                ),
              widget.child,
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    key: widget.toolbarKey,
                    padding: EdgeInsets.fromLTRB(
                      isAppleX ? 10 : 12,
                      8,
                      isAppleX ? 10 : 12,
                      0,
                    ),
                    // The action clips never overlap. One backdrop read can
                    // supply every glass button in the toolbar.
                    child: BackdropGroup(
                      child: Row(
                        children: [
                          CollectionAction(
                            key: widget.backKey,
                            label: widget.backLabel ?? (widget.onBack == null
                                ? 'Back'
                                : 'Back to Library'),
                            icon: isAppleX
                                ? Icons.arrow_back_rounded
                                : CupertinoIcons.chevron_back,
                            onPressed: widget.onBack ??
                                () => Navigator.of(context).pop(),
                          ),
                          const Spacer(),
                          ...widget.actions,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (showAppleXDock)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: RepaintBoundary(
                    child: AppleXFloatingOverlayDock(
                      tintColor: wash,
                      forceDark: true,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (widget.plainBackground || (!isDark && !isAppleX)) {
      return buildFrame(fallbackAtm);
    }
    // Keep the scroll view mounted while the next cover's colors load.
    return FutureBuilder<CoverAtmosphere>(
      future: _colors,
      initialData: track == null ? null : CoverColorExtractor.peekCached(track),
      builder: (_, snap) =>
          buildFrame(track == null ? fallbackAtm : snap.data ?? fallbackAtm),
    );
  }
}

class CollectionAction extends StatelessWidget {
  const CollectionAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.busy = false,
    this.active = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool busy;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final isAppleX = context.tokens.isAppleX;
    if (isAppleX) {
      return IconButton(
        tooltip: label,
        onPressed: busy ? null : onPressed,
        padding: const EdgeInsets.all(4),
        icon: ClipOval(
          child: BackdropFilter.grouped(
            filter: kAppleXLiquidGlassFilter,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active
                    ? kAppleXAccent.withAlpha(185)
                    : const Color(0xFF222222).withAlpha(108),
                border: Border.all(
                  color: Colors.white.withAlpha(56),
                  width: 0.75,
                ),
              ),
              child: Center(
                child: busy
                    ? const SizedBox.square(
                        dimension: 17,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Icon(
                        icon,
                        color: onPressed == null ? Colors.white54 : Colors.white,
                        size: 20.5,
                      ),
              ),
            ),
          ),
        ),
      );
    }
    return IconButton(
        tooltip: label,
        onPressed: busy ? null : onPressed,
        padding: const EdgeInsets.all(5),
        icon: SkiftLiquidGlassSurface(
          width: 37,
          height: 37,
          forceDark: true,
          showShadow: false,
          child: ColoredBox(
            color: active ? const Color(0x996C42D5) : const Color(0x55000000),
            child: Center(
              child: busy
                  ? const SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Icon(
                      icon,
                      color: onPressed == null ? Colors.white54 : Colors.white,
                      size: 21,
                    ),
            ),
          ),
        ),
      );
  }
}

String collectionArtists(List<MediaTrack> tracks) {
  final artists = <String>{};
  for (final track in tracks) {
    final artist = track.artist.trim();
    if (artist.isNotEmpty && artist.toLowerCase() != 'unknown artist') {
      artists.add(artist);
      if (artists.length > 12) break;
    }
  }
  if (artists.isEmpty) return '';
  return 'Featuring ${artists.take(12).join(', ')}${artists.length > 12 ? ' and more' : ''}.';
}

class CollectionHero extends StatelessWidget {
  const CollectionHero({
    super.key,
    required this.title,
    required this.subtitle,
    required this.metadata,
    required this.tracks,
    required this.reduceMotion,
    required this.playKey,
    required this.shuffleKey,
    required this.onPlay,
    required this.onShuffle,
    this.description = '',
    this.cover,
    this.glyph,
    this.pinned = false,
    this.editKey,
    this.onEdit,
    this.showPlayback = true,
    this.bottomFadeColor,
    this.secondaryActionKey,
    this.secondaryActionIcon = Icons.add_rounded,
    this.secondaryActionLabel = 'Add',
    this.onSecondaryAction,
  });

  final String title, subtitle, metadata, description;
  final List<MediaTrack> tracks;
  final MediaTrack? cover;
  final LibraryGlyph? glyph;
  final bool pinned, reduceMotion, showPlayback;
  final Key playKey, shuffleKey;
  final Key? editKey, secondaryActionKey;
  final IconData secondaryActionIcon;
  final String secondaryActionLabel;
  final VoidCallback? onPlay, onShuffle, onEdit, onSecondaryAction;
  final Color? bottomFadeColor;

  bool get _hasLosslessTracks => tracks.any((t) {
        final path = t.localFilePath.toLowerCase();
        return path.endsWith('.flac') ||
            path.endsWith('.wav') ||
            path.endsWith('.alac') ||
            path.endsWith('.aiff');
      });

  String _appleXMetadataLine() {
    final cleaned = metadata.trim();
    if (cleaned.isEmpty) return '';
    return cleaned.replaceAll(' · ', ' • ');
  }

  Widget _buildAppleXHero(
    BuildContext context, {
    required bool motionOff,
    required MediaTrack? lead,
    required String copy,
    required Size screen,
    required double top,
  }) {
    final metaDisplay = _appleXMetadataLine();
    final hasLossless = _hasLosslessTracks;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final scopeWash = _CollectionBackdropScope.maybeWashOf(context);
        final pageCanvas =
            scopeWash ?? bottomFadeColor ?? const Color(0xFF1A1A1A);

        // Tall full-bleed portrait artwork matching the AppleX reference:
        // crisp hero subject up top melting into deep cover-tinted backdrop.
        final artH = math.max(
          top + 258.0,
          math.min(width * 0.94, screen.height * 0.44),
        );
        final coverH = math.max(artH + 110.0, width * 1.05);
        final bottomPad = (showPlayback || copy.isNotEmpty) ? 16.0 : 20.0;

        const meltSteps = 24;
        const meltStart = 0.46;
        const meltEnd = 0.88;
        final meltColors = <Color>[
          Colors.transparent,
          Colors.transparent,
          for (var i = 1; i <= meltSteps; i++)
            pageCanvas.withAlpha(
              (_heroSmootherStep(i / meltSteps) * 255).round(),
            ),
          pageCanvas,
        ];
        final meltStops = <double>[
          0.0,
          meltStart,
          for (var i = 1; i <= meltSteps; i++)
            meltStart + (i / meltSteps) * (meltEnd - meltStart),
          1.0,
        ];

        return ClipRect(
          key: const Key('apple_x_collection_hero'),
          child: Stack(
            children: [
              Positioned.fill(
                child: ColoredBox(color: pageCanvas),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                bottom: 4,
                child: RepaintBoundary(
                  child: _CollectionBackdrop(
                    track: lead,
                    glyph: glyph,
                    coverHeight: coverH,
                  ),
                ),
              ),
              // Subtle top legibility scrim behind status bar & floating icons
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: top + 84,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x64000000),
                          Color(0x20000000),
                          Colors.transparent,
                        ],
                        stops: [0.0, 0.55, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              // Smooth editorial cover dissolve into the deep tinted wash
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: meltColors,
                        stops: meltStops,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 8,
                child: IgnorePointer(
                  child: ColoredBox(color: pageCanvas),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, artH, 20, bottomPad),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          key: editKey,
                          behavior: HitTestBehavior.opaque,
                          onTap: onEdit,
                          child: Column(
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  if (pinned) ...[
                                    const Icon(
                                      Icons.push_pin_rounded,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Flexible(
                                    child: Text(
                                      title,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Urbanist',
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                        fontSize: 25,
                                        height: 1.14,
                                        letterSpacing: -0.4,
                                        shadows: kSkiftLiquidGlassTextShadows,
                                      ),
                                    ),
                                  ),
                                  if (onEdit != null) ...[
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Icons.edit_outlined,
                                      size: 15,
                                      color: Colors.white70,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                subtitle,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Urbanist',
                                  color: Color(0xF5FFFFFF),
                                  fontSize: 18,
                                  height: 1.2,
                                  fontWeight: FontWeight.w400,
                                  shadows: kSkiftLiquidGlassTextShadows,
                                ),
                              ),
                              if (metaDisplay.isNotEmpty || hasLossless) ...[
                                const SizedBox(height: 7),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 5,
                                  runSpacing: 2,
                                  children: [
                                    if (metaDisplay.isNotEmpty)
                                      Text(
                                        metaDisplay,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: 'Urbanist',
                                          fontSize: 12.2,
                                          height: 1.2,
                                          letterSpacing: 0.1,
                                          color: Colors.white.withAlpha(186),
                                          fontWeight: FontWeight.w500,
                                          shadows: kSkiftLiquidGlassTextShadows,
                                        ),
                                      ),
                                    if (hasLossless) ...[
                                      Text(
                                        '•',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.white.withAlpha(160),
                                        ),
                                      ),
                                      buildInlineOrAssetSvg(
                                        'assets/icons/apple_lossless.svg',
                                        key: const Key(
                                          'apple_x_collection_lossless_logo',
                                        ),
                                        size: 19,
                                        colorFilter: ColorFilter.mode(
                                          Colors.white.withAlpha(196),
                                          BlendMode.srcIn,
                                        ),
                                      ),
                                      Text(
                                        'Lossless',
                                        style: TextStyle(
                                          fontFamily: 'Urbanist',
                                          fontSize: 12.2,
                                          color: Colors.white.withAlpha(186),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (showPlayback) ...[
                          const SizedBox(height: 18),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _appleXCircleButton(
                                key: shuffleKey,
                                icon: CupertinoIcons.shuffle,
                                tooltip: 'Shuffle',
                                onPressed: onShuffle,
                              ),
                              const SizedBox(width: 14),
                              FilledButton.icon(
                                key: playKey,
                                onPressed: onPlay,
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: const Color(0xFF0C1014),
                                  disabledBackgroundColor: Colors.white24,
                                  disabledForegroundColor: Colors.white60,
                                  minimumSize: const Size(164, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 28,
                                    vertical: 12,
                                  ),
                                  shape: const StadiumBorder(),
                                  elevation: 0,
                                  textStyle: const TextStyle(
                                    fontFamily: 'Urbanist',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.15,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 22,
                                ),
                                label: const Text('Play'),
                              ),
                              const SizedBox(width: 14),
                              _appleXCircleButton(
                                key: secondaryActionKey ??
                                    const Key('apple_x_hero_secondary_action'),
                                icon: secondaryActionIcon,
                                tooltip: secondaryActionLabel,
                                onPressed: onSecondaryAction,
                              ),
                            ],
                          ),
                        ],
                        if (copy.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          _Description(
                            key: ValueKey(copy),
                            copy: copy,
                            reduceMotion: motionOff,
                            appleX: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _appleXCircleButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: key,
            onTap: onPressed,
            customBorder: const CircleBorder(),
            splashColor: Colors.white24,
            highlightColor: Colors.white12,
            child: Ink(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withAlpha(enabled ? 34 : 18),
                border: Border.all(
                  color: Colors.white.withAlpha(enabled ? 32 : 16),
                  width: 0.65,
                ),
              ),
              child: Center(
                child: Icon(
                  icon,
                  size: 21.5,
                  color: enabled ? Colors.white : Colors.white38,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final motionOff = reduceMotion || MediaQuery.disableAnimationsOf(context);
    final lead = cover ?? collectionCover(tracks);
    final copy = description.trim().isEmpty
        ? collectionArtists(tracks)
        : description.trim();
    final screen = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    if (context.tokens.isAppleX) {
      return _buildAppleXHero(
        context,
        motionOff: motionOff,
        lead: lead,
        copy: copy,
        screen: screen,
        top: top,
      );
    }
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (context.tokens.isClassic) ...[
          const ClassicBloom(size: 22),
          const SizedBox(width: 8),
        ],
        if (pinned)
          const Icon(Icons.push_pin_rounded, size: 17, color: Colors.white),
        Flexible(
          child: Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Urbanist',
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontSize: 22,
              height: 1.15,
              letterSpacing: -.35,
              shadows: kSkiftLiquidGlassTextShadows,
            ),
          ),
        ),
        if (onEdit != null) ...[
          const SizedBox(width: 6),
          const Icon(Icons.edit_outlined, size: 15, color: Colors.white70),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final scopeWash = _CollectionBackdropScope.maybeWashOf(context);
        final pageCanvas = scopeWash ??
            bottomFadeColor ??
            (context.tokens.isMinxM3e
                ? MinxPalette.canvas(context)
                : SoundLabMinimalPalette.canvas(context));
        // Leave room for the folder browser, filters and selection bar while
        // keeping the cat & moon framed cleanly below the status bar and the
        // title nestled inside the glowing Mixify frosted-glass reflection.
        final compact =
            glyph == LibraryGlyph.device || glyph == LibraryGlyph.playlists;
        final artH = math.max(
          compact ? 156.0 : 132.0,
          math.min(
            width * (compact ? .54 : .78),
            screen.height * (compact ? .27 : .36),
          ),
        );
        final height = math.max(top + (compact ? 184.0 : 112.0), artH);
        final coverH = math.min(width, math.max(height * 0.96, 250.0));
        final bottomPad = (showPlayback || copy.isNotEmpty) ? 28.0 : 32.0;

        // 24-stop C2 smootherStep dissolve completing GluedCoverBlurBackdrop's
        // progressive blur into the exact full-screen wash color shared with
        // CollectionFrame so the artwork melts seamlessly down the entire page.
        const meltSteps = 24;
        final meltStart = scopeWash != null
            ? ((showPlayback || copy.isNotEmpty) ? 0.56 : 0.50)
            : ((showPlayback || copy.isNotEmpty) ? 0.44 : 0.40);
        const meltEnd = 0.96;
        final meltColors = <Color>[
          Colors.transparent,
          Colors.transparent,
          for (var i = 1; i <= meltSteps; i++)
            pageCanvas.withAlpha(
              (_heroSmootherStep(i / meltSteps) * 255).round(),
            ),
          pageCanvas,
        ];
        final meltStops = <double>[
          0.0,
          meltStart,
          for (var i = 1; i <= meltSteps; i++)
            meltStart + (i / meltSteps) * (meltEnd - meltStart),
          1.0,
        ];

        return ClipRect(
          child: Stack(
            children: [
              Positioned.fill(
                child: ColoredBox(color: pageCanvas),
              ),
              // Inset 4 dp above the bottom so the blurred RepaintBoundary
              // texture never touches the fractional clip edge of the Stack.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                bottom: 4,
                child: RepaintBoundary(
                  child: _CollectionBackdrop(
                    track: lead,
                    glyph: glyph,
                    coverHeight: coverH,
                  ),
                ),
              ),
              if (lead == null || (!motionOff && !context.tokens.isClassic))
                Positioned.fill(
                  child: IgnorePointer(
                    child: motionOff
                        ? CustomPaint(
                            painter: CatTailPainter(null, coverH),
                          )
                        : CollectionMotion(
                            height: height,
                            showTail: lead == null,
                            coverHeight: coverH,
                          ),
                  ),
                ),
              // Mixify-style top status-bar header shade for crisp legibility
              // over full-bleed artwork reaching behind the status bar.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: top + 96,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x76000000),
                          Color(0x2A000000),
                          Colors.transparent,
                        ],
                        stops: [0.0, 0.52, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              // Smooth 24-stop C2 liquid-glass dissolve melting cleanly into
              // the exact page canvas color with zero horizontal seam.
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: meltColors,
                        stops: meltStops,
                      ),
                    ),
                  ),
                ),
              ),
              // Solid bottom seal covering the inset backdrop boundary so no
              // subpixel blur edge can ever bleed through at any DPI.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 8,
                child: IgnorePointer(
                  child: ColoredBox(color: pageCanvas),
                ),
              ),
              if (context.tokens.isClassic && pageCanvas.computeLuminance() > .5)
                Positioned(
                  top: height - 80,
                  left: 0,
                  right: 0,
                  height: 200,
                  child: const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black54, Colors.black54, Colors.transparent],
                          stops: [0, .4, .75, 1],
                        ),
                      ),
                    ),
                  ),
                ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, height, 20, bottomPad),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          key: editKey,
                          behavior: HitTestBehavior.opaque,
                          onTap: onEdit,
                          child: Column(
                            children: [
                              if (glyph != null)
                                LibraryLanding(
                                  child: LibraryLabel(
                                    glyph!,
                                    title,
                                    heading: true,
                                  ),
                                )
                              else
                                label,
                              const SizedBox(height: 3),
                              Text(
                                subtitle,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  height: 1.2,
                                  fontWeight: FontWeight.w400,
                                  shadows: kSkiftLiquidGlassTextShadows,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                metadata,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  height: 1.2,
                                  letterSpacing: .55,
                                  color: Color(0xEEFFFFFF),
                                  fontWeight: FontWeight.w600,
                                  shadows: kSkiftLiquidGlassTextShadows,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (showPlayback) ...[
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              _action(
                                context,
                                playKey,
                                CupertinoIcons.play_fill,
                                'Play',
                                onPlay,
                              ),
                              const SizedBox(width: 18),
                              _action(
                                context,
                                shuffleKey,
                                CupertinoIcons.shuffle,
                                'Shuffle',
                                onShuffle,
                              ),
                            ],
                          ),
                        ],
                        if (copy.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _Description(
                            key: ValueKey(copy),
                            ink: context.tokens.isClassic && pageCanvas.computeLuminance() > .5
                                ? context.tokens.ink
                                : null,
                            copy: copy,
                            reduceMotion: motionOff,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _action(
    BuildContext context,
    Key key,
    IconData icon,
    String title,
    VoidCallback? onPressed,
  ) =>
      Expanded(
        child: TextButton.icon(
          key: key,
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xFF100D19),
            backgroundColor: context.tokens.useClassicPeach && key == playKey
                ? context.tokens.classicControl
                : const Color(0xF5FCF8FF),
            disabledBackgroundColor: Colors.white24,
            disabledForegroundColor: Colors.white60,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            shape: context.tokens.isClassic
                ? const StadiumBorder()
                : RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            textStyle: const TextStyle(
              fontFamily: 'Urbanist',
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          icon: Icon(icon, size: title == 'Play' ? 17 : 21),
          label: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
}

CoverAtmosphere _nightCoverAtmosphere(LibraryGlyph? glyph) => switch (glyph) {
      LibraryGlyph.downloads || LibraryGlyph.device => const CoverAtmosphere(
          darkTop: Color(0xFF161E52),
          darkMid: Color(0xFF1D2E6A),
          darkBottom: Color(0xFF1A2C64),
          glowColor: Color(0xFF3C83D9),
          lightTop: Color(0xFFE6EEFA),
          lightBottom: Color(0xFFF0F4FB),
        ),
      LibraryGlyph.liked || LibraryGlyph.soundcloud => const CoverAtmosphere(
          darkTop: Color(0xFF2D1242),
          darkMid: Color(0xFF421856),
          darkBottom: Color(0xFF3E1850),
          glowColor: Color(0xFFCC4389),
          lightTop: Color(0xFFF6E6F2),
          lightBottom: Color(0xFFFAF0F7),
        ),
      _ => const CoverAtmosphere(
          darkTop: Color(0xFF1E1352),
          darkMid: Color(0xFF311B6B),
          darkBottom: Color(0xFF2D1962),
          glowColor: Color(0xFF7742D5),
          lightTop: Color(0xFFEDE6FA),
          lightBottom: Color(0xFFF4F0FC),
        ),
    };

class _CollectionBackdrop extends StatefulWidget {
  const _CollectionBackdrop({
    required this.track,
    required this.glyph,
    required this.coverHeight,
  });
  final double coverHeight;
  final MediaTrack? track;
  final LibraryGlyph? glyph;

  @override
  State<_CollectionBackdrop> createState() => _CollectionBackdropState();
}

class _CollectionBackdropState extends State<_CollectionBackdrop> {
  Future<CoverAtmosphere>? _colors;
  void _load() {
    final track = widget.track;
    _colors = track == null ? null : CoverColorExtractor.resolve(track);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_CollectionBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track?.effectiveArtwork != widget.track?.effectiveArtwork) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, bounds) {
          final track = widget.track;
          return FutureBuilder(
            key: ValueKey(track?.effectiveArtwork),
            future: _colors,
            initialData:
                track == null ? null : CoverColorExtractor.peekCached(track),
            builder: (_, palette) => GluedCoverBlurBackdrop(
              compactBlur: true,
              track: track,
              artwork: track == null
                  ? CustomPaint(painter: NightCoverPainter(widget.glyph))
                  : null,
              screenW: bounds.maxWidth,
              screenH: bounds.maxHeight,
              heroH: widget.coverHeight,
              atmosphere: palette.data ??
                  (track == null
                      ? _nightCoverAtmosphere(widget.glyph)
                      : CoverAtmosphere.defaultObsidian),
            ),
          );
        },
      );
}

class _Description extends StatefulWidget {
  const _Description({
    super.key,
    required this.copy,
    required this.reduceMotion,
    this.appleX = false,
    this.ink,
  });
  final Color? ink;
  final String copy;
  final bool reduceMotion;
  final bool appleX;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = widget.appleX
        ? const TextStyle(
            fontFamily: 'Urbanist',
            color: Color(0xC8FFFFFF),
            fontSize: 14,
            height: 1.44,
            fontWeight: FontWeight.w400,
          )
        : TextStyle(
            fontFamily: 'Urbanist',
            color: widget.ink ?? const Color(0xF5FFFFFF),
            fontSize: 15.5,
            height: 1.45,
            fontWeight: FontWeight.w400,
          );
    final text = widget.copy;
    return LayoutBuilder(
      builder: (context, bounds) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 2,
        )..layout(maxWidth: bounds.maxWidth);
        final overflows = painter.didExceedMaxLines;
        final first =
            painter.getLineBoundary(const TextPosition(offset: 0)).end;
        painter.dispose();
        if (!overflows) {
          return Align(
            alignment: Alignment.centerLeft,
            child: Text(text, style: style),
          );
        }
        final toggle = Text(
          _expanded ? 'LESS' : 'MORE',
          style: TextStyle(
            fontFamily: 'Urbanist',
            color: widget.ink ?? Colors.white,
            fontSize: widget.appleX ? 12.5 : 13,
            fontWeight: FontWeight.w700,
            letterSpacing: widget.appleX ? 0.4 : 0.0,
          ),
        );
        return Semantics(
          button: true,
          expanded: _expanded,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _expanded = !_expanded),
            child: AnimatedSize(
              duration: widget.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_expanded) ...[
                    Text(text, style: style),
                    Align(alignment: Alignment.centerRight, child: toggle),
                  ] else ...[
                    Text(
                      text.substring(0, first).trimRight(),
                      style: style,
                      maxLines: 1,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: ShaderMask(
                            blendMode: BlendMode.dstIn,
                            shaderCallback: (rect) => const LinearGradient(
                              colors: [Colors.black, Colors.transparent],
                              stops: [.80, 1],
                            ).createShader(rect),
                            child: Text(
                              text.substring(first).trimLeft(),
                              style: style,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.clip,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        toggle,
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Returns true when [tracks] span more than one distinct non-empty artist,
/// so [AppleXTrackRow] knows whether to show an artist subline under the title.
bool appleXHasMixedArtists(List<MediaTrack> tracks, {String? headerArtist}) {
  final normalizedHeader = (headerArtist ?? '').trim().toLowerCase();
  final distinct = <String>{};
  for (final t in tracks) {
    final a = t.artist.trim().toLowerCase();
    if (a.isEmpty || a == 'unknown artist') continue;
    distinct.add(a);
    if (distinct.length > 1) return true;
    if (normalizedHeader.isNotEmpty && a != normalizedHeader) return true;
  }
  return false;
}

/// Hairline-separated numbered track row matching the AppleX playlist reference:
/// optional left dot / active bars, tabular index number, crisp white title
/// (plus subtle artist subtitle on mixed-artist playlists), and vertical 3-dot menu.
class AppleXTrackRow extends StatelessWidget {
  const AppleXTrackRow({
    super.key,
    required this.track,
    required this.index,
    required this.isActive,
    required this.onTap,
    this.isPlaying = false,
    this.showIndicatorDot = false,
    this.showArtistSubtitle = false,
    this.showTopDivider = false,
    this.showBottomDivider = true,
    this.themeAware = false,
    this.deviceCover = false,
    this.isLoadingCover = false,
    this.subtitleOverride,
    this.metaText,
    this.selected,
    this.onMore,
    this.onLongPress,
    this.moreKey,
  });

  final MediaTrack track;
  final int index;
  final bool isActive;
  final bool isPlaying;
  final bool showIndicatorDot;
  final bool showArtistSubtitle;
  final bool showTopDivider;
  final bool showBottomDivider;
  final bool themeAware;
  final bool deviceCover;
  final bool isLoadingCover;
  final String? subtitleOverride;
  final String? metaText;
  final bool? selected;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final VoidCallback? onLongPress;
  final Key? moreKey;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final useTheme = themeAware && !tokens.isAppleX;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = useTheme
        ? (isDark ? tokens.accent : tokens.ink)
        : kAppleXAccent;
    final dividerColor = useTheme
        ? tokens.ink.withAlpha(isDark ? 30 : 24)
        : Colors.white.withAlpha(34);
    final numberColor = isActive
        ? accent
        : (useTheme ? tokens.inkMuted : Colors.white.withAlpha(156));
    final titleColor = isActive
        ? accent
        : (useTheme ? tokens.ink : Colors.white);
    final subtitleColor =
        useTheme ? tokens.inkMuted : Colors.white.withAlpha(148);
    final dotColor = useTheme
        ? tokens.inkMuted.withAlpha(170)
        : Colors.white.withAlpha(122);
    final moreColor =
        useTheme ? tokens.ink.withAlpha(186) : Colors.white.withAlpha(186);
    final artist = subtitleOverride ?? context.musicArtist(track.artist);
    final showSubtitle = (showArtistSubtitle || subtitleOverride != null) &&
        artist.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showTopDivider)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Divider(height: 1, thickness: 0.65, color: dividerColor),
          ),
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            splashColor: useTheme ? tokens.ink.withAlpha(24) : Colors.white12,
            highlightColor:
                useTheme ? tokens.ink.withAlpha(14) : Colors.white.withAlpha(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (selected != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      selected!
                          ? CupertinoIcons.check_mark_circled_solid
                          : CupertinoIcons.circle,
                      color: selected! ? accent : subtitleColor,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                  ] else ...[
                    SizedBox(
                      width: 14,
                      child: Center(
                        child: isActive
                            ? Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                ),
                              )
                            : (showIndicatorDot
                                ? Container(
                                    width: 4.5,
                                    height: 4.5,
                                    decoration: BoxDecoration(
                                      color: dotColor,
                                      shape: BoxShape.circle,
                                    ),
                                  )
                                : null),
                      ),
                    ),
                    SizedBox(
                      width: 24,
                      child: Text(
                        '${index + 1}',
                        textAlign: TextAlign.left,
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 14,
                          fontWeight:
                              isActive ? FontWeight.w600 : FontWeight.w400,
                          color: numberColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          TrackArtwork(
                            imageUrl: track.artworkUrl,
                            localPath: track.localCoverPath,
                            seed: track.accentSeed,
                            size: 44,
                            radius: 7,
                            isLive: track.isLive,
                            deviceCover: deviceCover,
                            isLoadingCover: isLoadingCover,
                          ),
                          if (isActive && isPlaying)
                            ColoredBox(
                              color: const Color(0x88000000),
                              child: Center(
                                child: AnimatedPlayingBars(
                                  color: accent,
                                  width: 16,
                                  height: 14,
                                ),
                              ),
                            )
                          else if (isActive)
                            ColoredBox(
                              color: const Color(0x88000000),
                              child: Center(
                                child: Icon(
                                  CupertinoIcons.pause_fill,
                                  size: 16,
                                  color: accent,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          context.musicTitle(track.title),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Urbanist',
                            fontSize: 16,
                            height: 1.2,
                            fontWeight:
                                isActive ? FontWeight.w600 : FontWeight.w500,
                            letterSpacing: -0.15,
                            color: titleColor,
                          ),
                        ),
                        if (showSubtitle) ...[
                          const SizedBox(height: 2),
                          Text(
                            artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Urbanist',
                              fontSize: 12.5,
                              height: 1.15,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                        if (metaText != null && metaText!.isNotEmpty) ...[
                          const SizedBox(height: 1.5),
                          Text(
                            metaText!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Urbanist',
                              fontSize: 11,
                              height: 1.1,
                              color: subtitleColor.withAlpha(200),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (onMore != null && selected == null)
                    IconButton(
                      key: moreKey,
                      tooltip: 'Track options',
                      onPressed: onMore,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints.tightFor(width: 36, height: 36),
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 19,
                        color: moreColor,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (showBottomDivider)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Divider(height: 1, thickness: 0.65, color: dividerColor),
          ),
      ],
    );
  }
}
