import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/audio_engine_ffi.dart';
import '../../../core/audio/skift_audio_controller.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/models/lyrics_document.dart';
import '../../../core/models/media_track.dart';
import '../../../core/models/player_appearance.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/skift_liquid_glass_surface.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/track_artwork.dart';
import 'ambient_artwork_mesh.dart';
import 'kinetic_lyrics_clock.dart';
import 'kinetic_word_lyrics.dart';
import 'quality_picker_sheet.dart';
import 'video_stage.dart';
import '../player_visibility.dart';
import 'vinyl_player_svg_icons.dart';

/// Full-screen **Card Stack** music player appearance:
/// - Vinyl-style multi-orb liquid-glass backdrop adapted from album art
/// - Interactive 5-card fanned album carousel with cover-gradient borders,
///   circular previous-track cover filling, and swipe-to-skip
/// - Clean centered word-synced Flash Lyrics (without header badge/flourish)
/// - Vinyl-style wavy neon progress scrubber, 5-button transport, Bit-Perfect |
///   Signal Path capsule, 5-item feature dock with queue badge, and Up Next bar
class CardStackPlayerView extends ConsumerStatefulWidget {
  const CardStackPlayerView({
    required this.track,
    required this.playback,
    required this.controller,
    required this.fx,
    required this.atmosphere,
    required this.adaptiveColorEnabled,
    required this.isFav,
    required this.isVideoStageActive,
    required this.showDoubleTapHeart,
    required this.onDismiss,
    required this.onToggleFavorite,
    required this.onOpenAppearancePicker,
    required this.onOpenMore,
    required this.onOpenLyrics,
    required this.onOpenFx,
    required this.onOpenQueue,
    this.onOpenArtist,
    super.key,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final AudioFxState fx;
  final CoverAtmosphere atmosphere;
  final bool adaptiveColorEnabled;
  final bool isFav;
  final bool isVideoStageActive;
  final bool showDoubleTapHeart;
  final VoidCallback onDismiss;
  final void Function({bool showBurst}) onToggleFavorite;
  final VoidCallback onOpenAppearancePicker;
  final VoidCallback onOpenMore;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenQueue;
  final VoidCallback? onOpenArtist;

  @override
  ConsumerState<CardStackPlayerView> createState() =>
      _CardStackPlayerViewState();
}

class _CardStackPlayerViewState extends ConsumerState<CardStackPlayerView>
    with SingleTickerProviderStateMixin {
  static const Color _kFallbackAccent = Color(0xFFD8DCE6);
  static const Color _kFallbackObsidian = Color(0xFF0E0F13);

  final _meshCache = _CardPaintCache();
  late final AnimationController _ambientWaveController;
  final ValueNotifier<double> _throttledWaveNotifier = ValueNotifier<double>(
    0.0,
  );
  late final Animation<double> _throttledWaveAnimation =
      Animation<double>.fromValueListenable(_throttledWaveNotifier);
  int _lastWaveBucket = 0;
  bool _monochromeArtwork = false;
  final Map<String, List<CoverAtmosphere>> _paletteCandidatesByKey = {};
  final Set<String> _pendingPaletteKeys = {};
  static const String _kSelectedPalettesPrefsKey = 'skift_card_stack_palettes_v1';
  static const int _kMaxPersistedPalettes = 128;
  static final Map<String, int> _selectedPaletteIndexByTrack = {};
  static bool _palettesHydrated = false;

  @override
  void initState() {
    super.initState();
    _ambientWaveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..addListener(_onWaveTick);
    _primeTrackPalettes();
    unawaited(_hydrateSelectedPalettesIfNeeded());
  }

  Future<void> _hydrateSelectedPalettesIfNeeded() async {
    if (_palettesHydrated) return;
    _palettesHydrated = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kSelectedPalettesPrefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      var changed = false;
      decoded.forEach((k, v) {
        if (v is int && v >= 0 && !_selectedPaletteIndexByTrack.containsKey(k)) {
          _selectedPaletteIndexByTrack[k] = v;
          if (k == widget.track.id) changed = true;
        }
      });
      if (changed && mounted) setState(() {});
    } catch (_) {}
  }

  static Future<void> _persistSelectedPalettes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kSelectedPalettesPrefsKey,
        jsonEncode(_selectedPaletteIndexByTrack),
      );
    } catch (_) {}
  }

  void _selectPaletteIndex(String trackId, int index) {
    _selectedPaletteIndexByTrack.remove(trackId);
    _selectedPaletteIndexByTrack[trackId] = index;
    while (_selectedPaletteIndexByTrack.length > _kMaxPersistedPalettes) {
      _selectedPaletteIndexByTrack.remove(_selectedPaletteIndexByTrack.keys.first);
    }
    unawaited(_persistSelectedPalettes());
  }

  @override
  void didUpdateWidget(covariant CardStackPlayerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id ||
        oldWidget.track.artworkUrl != widget.track.artworkUrl ||
        oldWidget.track.localCoverPath != widget.track.localCoverPath) {
      _primeTrackPalettes();
    }
  }

  void _primeTrackPalettes() {
    final key = CoverColorExtractor.cacheKeyFor(widget.track);
    if (key.isEmpty ||
        _paletteCandidatesByKey.containsKey(key) ||
        _pendingPaletteKeys.contains(key)) {
      return;
    }
    final cached = CoverColorExtractor.peekPaletteCandidates(widget.track);
    if (cached != null && cached.isNotEmpty) {
      _rememberPalette(key, cached);
      return;
    }
    _pendingPaletteKeys.add(key);
    unawaited(
      CoverColorExtractor.resolvePaletteCandidates(widget.track).then((list) {
        _pendingPaletteKeys.remove(key);
        if (!mounted || list.isEmpty) return;
        setState(() {
          _rememberPalette(key, list);
        });
      }),
    );
  }

  void _rememberPalette(String key, List<CoverAtmosphere> colors) {
    _paletteCandidatesByKey[key] = colors;
    if (_paletteCandidatesByKey.length > 12) {
      _paletteCandidatesByKey.remove(_paletteCandidatesByKey.keys.first);
    }
  }

  List<CoverAtmosphere> _activePaletteCandidates() {
    final key = CoverColorExtractor.cacheKeyFor(widget.track);
    final list = _paletteCandidatesByKey[key];
    if (list != null && list.isNotEmpty) return list;
    if (!widget.atmosphere.isDefault) return [widget.atmosphere];
    return const [];
  }

  CoverAtmosphere _effectiveAtmosphere() {
    final candidates = _activePaletteCandidates();
    final selectedIdx = _selectedPaletteIndexByTrack[widget.track.id];
    if (selectedIdx != null &&
        selectedIdx >= 0 &&
        selectedIdx < candidates.length) {
      return candidates[selectedIdx];
    }
    if (!widget.atmosphere.isDefault) return widget.atmosphere;
    if (candidates.isNotEmpty) return candidates.first;
    return widget.atmosphere;
  }

  bool _hasPaletteOverride() {
    final candidates = _activePaletteCandidates();
    final selectedIdx = _selectedPaletteIndexByTrack[widget.track.id];
    return selectedIdx != null &&
        selectedIdx >= 0 &&
        selectedIdx < candidates.length;
  }

  void _onWaveTick() {
    final us = _ambientWaveController.lastElapsedDuration?.inMicroseconds ?? 0;
    final bucket = (us * 15 + 7) ~/ 1000000;
    if (bucket == _lastWaveBucket) return;
    _lastWaveBucket = bucket;
    _throttledWaveNotifier.value = _ambientWaveController.value;
  }

  void _syncWave({required bool reduceMotion}) {
    if (widget.playback.isPlaying && !reduceMotion &&
        TickerMode.valuesOf(context).enabled) {
      if (!_ambientWaveController.isAnimating) {
        _lastWaveBucket = 0;
        _ambientWaveController.repeat();
      }
    } else if (_ambientWaveController.isAnimating) {
      _ambientWaveController.stop();
    }
  }

  @override
  void dispose() {
    _meshCache.dispose();
    _ambientWaveController.removeListener(_onWaveTick);
    _ambientWaveController.dispose();
    _throttledWaveNotifier.dispose();
    super.dispose();
  }

  Color _resolveObsidian({
    required CoverAtmosphere atmosphere,
    required bool useAdaptive,
  }) {
    if (!useAdaptive || atmosphere.isDefault) {
      return _kFallbackObsidian;
    }
    final hsl = HSLColor.fromColor(atmosphere.glowColor);
    final isNearGray = hsl.saturation < 0.08;
    return HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      isNearGray ? 0.06 : (hsl.saturation * 0.72).clamp(0.22, 0.54),
      0.055,
    ).toColor();
  }

  Color _resolveVibrantAccent({
    required CoverAtmosphere atmosphere,
    required bool useAdaptive,
  }) {
    if (!useAdaptive || atmosphere.isDefault) {
      return _kFallbackAccent;
    }
    final hsl = HSLColor.fromColor(atmosphere.glowColor);
    if (hsl.saturation < 0.08) {
      return HSLColor.fromAHSL(1.0, hsl.hue, 0.14, 0.78).toColor();
    }
    return HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      (0.66 + hsl.saturation * 0.28).clamp(0.70, 0.94),
      0.62,
    ).toColor();
  }

  String _formatClock(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 35999);
    final mins = totalSec ~/ 60;
    final secs = totalSec % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  bool _isFxActive() {
    if (widget.fx.masterBypass) return false;
    return widget.fx.activeMacro != VibeMacro.original ||
        widget.fx.spatial8d ||
        widget.fx.eqBands.any((g) => g.abs() > 0.1) ||
        widget.fx.reverbWet > 0.01 ||
        widget.fx.delayMix > 0.01;
  }

  bool _isHiResOrLossless(AudioEngineTelemetry telemetry) {
    final stream = widget.playback.activeStream;
    if (stream != null) return stream.isHiRes || stream.isLossless;
    return telemetry.isSourceLossless ||
        widget.fx.quality == StreamQuality.hires ||
        widget.fx.quality == StreamQuality.lossless;
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(
      appSettingsProvider.select(
        (s) => (
          flashingLyrics: s.vinylDeckFlashingLyrics,
          reduceMotion: s.reduceMotion,
          glassStyle: s.cardStackGlassStyle,
          coverAnimation: s.cardStackCoverAnimation,
          showPalettePicker: s.cardStackShowPalettePicker,
          showSignalCapsule:
              s.cardStackShowSignalCapsule && s.miscShowAudioFormatBadges,
        ),
      ),
    );
    ref.watch(
      audioEngineProvider.select(
        (t) => (t.bitPerfectEnabled, t.isBitPerfectActive, t.isDirectOutput),
      ),
    );
    final audioTelemetry = ref.read(audioEngineProvider);
    final audioEngineCtrl = ref.read(audioEngineProvider.notifier);
    final localLibraryTracks = ref.watch(
      localLibraryProvider.select((s) => s.tracks),
    );

    _syncWave(reduceMotion: cfg.reduceMotion);

    final effectiveAtmosphere = _effectiveAtmosphere();
    final paletteCandidates = _activePaletteCandidates();
    final useAdaptive = widget.adaptiveColorEnabled || _hasPaletteOverride();
    final targetObsidian = _resolveObsidian(
      atmosphere: effectiveAtmosphere,
      useAdaptive: useAdaptive,
    );
    final targetAccent = _resolveVibrantAccent(
      atmosphere: effectiveAtmosphere,
      useAdaptive: useAdaptive,
    );
    final upcomingTrack = SkiftAudioController.peekUpcomingTrack(
      widget.playback,
    );
    final colorDuration = cfg.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 720);

    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: targetObsidian),
      duration: colorDuration,
      curve: Curves.easeInOutCubicEmphasized,
      builder: (context, animatedObsidian, _) {
        final obsidian = animatedObsidian ?? targetObsidian;
        return TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: targetAccent),
          duration: colorDuration,
          curve: Curves.easeInOutCubicEmphasized,
          builder: (context, animatedAccent, _) {
            final accent = animatedAccent ?? targetAccent;
            return Stack(
              key: const Key('card_stack_player_root'),
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: _CardStackLiquidGlassBackdrop(
                      key: const Key('card_stack_liquid_glass_backdrop'),
                      track: widget.track,
                      obsidianColor: obsidian,
                      accentColor: accent,
                      atmosphere: effectiveAtmosphere,
                      paletteCandidates: paletteCandidates,
                      adaptiveColorEnabled: useAdaptive,
                      monochromeArtwork: _monochromeArtwork,
                      glassStyle: cfg.glassStyle,
                      cache: _meshCache,
                      waveAnimation: _throttledWaveAnimation,
                      animateMesh:
                          widget.playback.isPlaying && !cfg.reduceMotion,
                    ),
                  ),
                ),
                SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final w = constraints.maxWidth;
                      final h = constraints.maxHeight;
                      final isLandscape = w > h && w >= 600;
                      if (isLandscape) {
                        return _buildLandscape(
                          context: context,
                          w: w,
                          h: h,
                          obsidian: obsidian,
                          accent: accent,
                          atmosphere: effectiveAtmosphere,
                          paletteCandidates: paletteCandidates,
                          showPalettePicker: cfg.showPalettePicker,
                          showSignalCapsule: cfg.showSignalCapsule,
                          coverAnimation: cfg.coverAnimation,
                          flashingLyrics: cfg.flashingLyrics,
                          reduceMotion: cfg.reduceMotion,
                          telemetry: audioTelemetry,
                          engineCtrl: audioEngineCtrl,
                          upcomingTrack: upcomingTrack,
                          extraPool: localLibraryTracks,
                        );
                      }
                      return _buildPortrait(
                        context: context,
                        w: w,
                        h: h,
                        obsidian: obsidian,
                        accent: accent,
                        atmosphere: effectiveAtmosphere,
                        paletteCandidates: paletteCandidates,
                        showPalettePicker: cfg.showPalettePicker,
                        showSignalCapsule: cfg.showSignalCapsule,
                        coverAnimation: cfg.coverAnimation,
                        flashingLyrics: cfg.flashingLyrics,
                        reduceMotion: cfg.reduceMotion,
                        telemetry: audioTelemetry,
                        engineCtrl: audioEngineCtrl,
                        upcomingTrack: upcomingTrack,
                        extraPool: localLibraryTracks,
                      );
                    },
                  ),
                ),
                if (widget.showDoubleTapHeart)
                  IgnorePointer(
                    child: Center(
                      child: Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          color: obsidian.withAlpha(215),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: accent.withAlpha(190),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withAlpha(120),
                              blurRadius: 24,
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.favorite_rounded,
                          size: 42,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildTopBar(
    BuildContext context, {
    required Color accent,
    required bool compact,
    required List<CoverAtmosphere> paletteCandidates,
    required bool showPalettePicker,
  }) {
    final showPicker = showPalettePicker && paletteCandidates.length >= 2;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18),
      child: Row(
        children: [
          if (showPicker)
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: _CardStackPalettePicker(
                    key: const Key('card_stack_palette_picker'),
                    candidates: paletteCandidates,
                    selectedIndex:
                        _selectedPaletteIndexByTrack[widget.track.id] ?? 0,
                    compact: compact,
                    onSelect: (index) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _selectPaletteIndex(widget.track.id, index);
                      });
                    },
                  ),
                ),
              ),
            )
          else
            const Spacer(),
          SizedBox(width: compact ? 8 : 10),
          if (context.tokens.isMinxM3e)
            MinxM3eConnectedPillDock(
              height: compact ? 36 : 40,
              padding: const EdgeInsets.all(3),
              gap: 3,
              forceDark: true,
              liquidGlass: true,
              children: [
                MinxM3eTonalIconButton(
                  key: const Key('card_stack_tone_toggle'),
                  width: compact ? 34 : 38,
                  height: compact ? 30 : 34,
                  iconSize: compact ? 16 : 17.5,
                  semanticLabel: _monochromeArtwork
                      ? 'Switch artwork to color'
                      : 'Switch artwork to monochrome',
                  icon: _monochromeArtwork
                      ? Icons.invert_colors_off_rounded
                      : Icons.water_drop_outlined,
                  active: _monochromeArtwork,
                  accent: accent,
                  connectedPos: MinxM3eConnectedPos.first,
                  forceDark: true,
                  glassSegment: true,
                  onTap: () {
                    setState(() => _monochromeArtwork = !_monochromeArtwork);
                  },
                ),
                MinxM3eTonalIconButton(
                  key: const Key('card_stack_appearance_button'),
                  width: compact ? 34 : 38,
                  height: compact ? 30 : 34,
                  iconSize: compact ? 16 : 17.5,
                  semanticLabel: 'Player Appearance',
                  icon: Icons.style_rounded,
                  accent: accent,
                  connectedPos: MinxM3eConnectedPos.middle,
                  forceDark: true,
                  glassSegment: true,
                  onTap: widget.onOpenAppearancePicker,
                ),
                MinxM3eTonalIconButton(
                  key: const Key('card_stack_top_more_button'),
                  width: compact ? 34 : 38,
                  height: compact ? 30 : 34,
                  iconSize: compact ? 16.5 : 18,
                  semanticLabel: 'More options',
                  icon: Icons.more_vert_rounded,
                  accent: accent,
                  connectedPos: MinxM3eConnectedPos.last,
                  forceDark: true,
                  glassSegment: true,
                  onTap: widget.onOpenMore,
                ),
              ],
            )
          else ...[
            _CardStackCircleIconButton(
              key: const Key('card_stack_tone_toggle'),
              semanticLabel: _monochromeArtwork
                  ? 'Switch artwork to color'
                  : 'Switch artwork to monochrome',
              icon: _monochromeArtwork
                  ? Icons.invert_colors_off_rounded
                  : Icons.water_drop_outlined,
              active: _monochromeArtwork,
              accent: accent,
              compact: compact,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _monochromeArtwork = !_monochromeArtwork);
              },
            ),
            SizedBox(width: compact ? 6 : 8),
            _CardStackCircleIconButton(
              key: const Key('card_stack_appearance_button'),
              semanticLabel: 'Player Appearance',
              icon: Icons.style_rounded,
              accent: accent,
              compact: compact,
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onOpenAppearancePicker();
              },
            ),
            SizedBox(width: compact ? 2 : 4),
            Semantics(
              button: true,
              label: 'More options',
              child: GestureDetector(
                key: const Key('card_stack_top_more_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onOpenMore();
                },
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.more_vert_rounded,
                    size: compact ? 18 : 20,
                    color: Colors.white.withAlpha(220),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPortrait({
    required BuildContext context,
    required double w,
    required double h,
    required Color obsidian,
    required Color accent,
    required CoverAtmosphere atmosphere,
    required List<CoverAtmosphere> paletteCandidates,
    required bool showPalettePicker,
    required bool showSignalCapsule,
    required CardStackCoverAnimation coverAnimation,
    required bool flashingLyrics,
    required bool reduceMotion,
    required AudioEngineTelemetry telemetry,
    required AudioEngineController engineCtrl,
    required MediaTrack? upcomingTrack,
    required List<MediaTrack> extraPool,
  }) {
    final isCompact = h < 700;
    final isTiny = h < 650;
    final cardWidth = isTiny
        ? math.min(w * 0.44, h * 0.23)
        : (isCompact
              ? math.min(w * 0.50, h * 0.26)
              : math.min(w * 0.60, h * 0.29));
    final cardHeight = cardWidth * (isTiny ? 1.20 : 1.24);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        _buildTopBar(
          context,
          accent: accent,
          compact: isCompact,
          paletteCandidates: paletteCandidates,
          showPalettePicker: showPalettePicker,
        ),
        SizedBox(height: isTiny ? 6 : (isCompact ? 8 : 12)),
        Center(
          child: _CardStackArtworkDeck(
            key: const Key('card_stack_artwork_deck'),
            track: widget.track,
            playback: widget.playback,
            controller: widget.controller,
            atmosphere: atmosphere,
            extraPool: extraPool,
            cardWidth: cardWidth,
            cardHeight: cardHeight,
            accentColor: accent,
            coverAnimation: coverAnimation,
            isFav: widget.isFav,
            isVideoStageActive: widget.isVideoStageActive,
            monochromeArtwork: _monochromeArtwork,
            reduceMotion: reduceMotion,
            waveAnimation: _throttledWaveAnimation,
            onToggleFavorite: widget.onToggleFavorite,
          ),
        ),
        SizedBox(height: isTiny ? 6 : 8),
        _CardStackTrackMetaLine(
          animate: widget.playback.isPlaying && !reduceMotion,
          track: widget.track,
          accent: accent,
          compact: isTiny,
          onOpenArtist: widget.onOpenArtist,
        ),
        SizedBox(height: isTiny ? 6 : (isCompact ? 8 : 10)),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _CardStackFlashLyrics(
                key: const Key('card_stack_flash_lyrics'),
                track: widget.track,
                playback: widget.playback,
                controller: widget.controller,
                flashingLyricsEnabled: flashingLyrics,
                accentColor: accent,
                reduceMotion: reduceMotion,
                compact: isCompact || isTiny,
                onOpenLyrics: widget.onOpenLyrics,
              ),
            ),
          ),
        ),
        _CardStackTransportRow(
          key: const Key('card_stack_transport_row'),
          track: widget.track,
          playback: widget.playback,
          controller: widget.controller,
          accentColor: accent,
          isPlaying: widget.playback.isPlaying && !reduceMotion,
          reduceMotion: reduceMotion,
          waveAnimation: _throttledWaveAnimation,
          formatClock: _formatClock,
          compact: isTiny,
        ),
        SizedBox(height: isTiny ? 5 : (isCompact ? 7 : 10)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isCompact ? 18 : 22),
          child: _CardStackVolumeSlider(
            key: const Key('card_stack_volume_slider'),
            accentColor: accent,
            compact: isTiny,
          ),
        ),
        SizedBox(height: isTiny ? 6 : (isCompact ? 8 : 11)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: _CardStackFeatureDock(
            key: const Key('card_stack_feature_dock'),
            playback: widget.playback,
            audioTelemetry: telemetry,
            fxActive: _isFxActive(),
            hiResOrLossless: _isHiResOrLossless(telemetry),
            accentColor: accent,
            compact: isTiny,
            onOpenQueue: widget.onOpenQueue,
            onOpenLyrics: widget.onOpenLyrics,
            onOpenFx: widget.onOpenFx,
            onOpenQuality: () {
              HapticFeedback.selectionClick();
              QualityPickerSheet.show(context);
            },
          ),
        ),
        SizedBox(height: isTiny ? 8 : (isCompact ? 10 : 12)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: _CardStackUpNextPill(
            key: const Key('card_stack_bottom_pill'),
            track: widget.track,
            upcomingTrack: upcomingTrack,
            playback: widget.playback,
            controller: widget.controller,
            accentColor: accent,
            compact: isTiny,
            formatClock: _formatClock,
            onOpenQueue: widget.onOpenQueue,
          ),
        ),
      ],
    );
  }

  Widget _buildLandscape({
    required BuildContext context,
    required double w,
    required double h,
    required Color obsidian,
    required Color accent,
    required CoverAtmosphere atmosphere,
    required List<CoverAtmosphere> paletteCandidates,
    required bool showPalettePicker,
    required bool showSignalCapsule,
    required CardStackCoverAnimation coverAnimation,
    required bool flashingLyrics,
    required bool reduceMotion,
    required AudioEngineTelemetry telemetry,
    required AudioEngineController engineCtrl,
    required MediaTrack? upcomingTrack,
    required List<MediaTrack> extraPool,
  }) {
    final compact = h < 420;
    final cardWidth = math.min(w * 0.23, h * 0.42).clamp(100.0, 185.0);
    final cardHeight = cardWidth * 1.22;
    return Column(
      children: [
        const SizedBox(height: 4),
        _buildTopBar(
          context,
          accent: accent,
          compact: true,
          paletteCandidates: paletteCandidates,
          showPalettePicker: showPalettePicker,
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
            child: Row(
              children: [
                Expanded(
                  flex: 46,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _CardStackArtworkDeck(
                        key: const Key('card_stack_artwork_deck'),
                        track: widget.track,
                        playback: widget.playback,
                        controller: widget.controller,
                        atmosphere: atmosphere,
                        extraPool: extraPool,
                        cardWidth: cardWidth,
                        cardHeight: cardHeight,
                        accentColor: accent,
                        coverAnimation: coverAnimation,
                        isFav: widget.isFav,
                        isVideoStageActive: widget.isVideoStageActive,
                        monochromeArtwork: _monochromeArtwork,
                        reduceMotion: reduceMotion,
                        waveAnimation: _throttledWaveAnimation,
                        onToggleFavorite: widget.onToggleFavorite,
                      ),
                      const SizedBox(height: 8),
                      _CardStackTrackMetaLine(
                        animate: widget.playback.isPlaying && !reduceMotion,
                        track: widget.track,
                        accent: accent,
                        compact: true,
                        onOpenArtist: widget.onOpenArtist,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  flex: 54,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Center(
                          child: _CardStackFlashLyrics(
                            key: const Key('card_stack_flash_lyrics'),
                            track: widget.track,
                            playback: widget.playback,
                            controller: widget.controller,
                            flashingLyricsEnabled: flashingLyrics,
                            accentColor: accent,
                            reduceMotion: reduceMotion,
                            compact: true,
                            onOpenLyrics: widget.onOpenLyrics,
                          ),
                        ),
                      ),
                      _CardStackTransportRow(
                        key: const Key('card_stack_transport_row'),
                        track: widget.track,
                        playback: widget.playback,
                        controller: widget.controller,
                        accentColor: accent,
                        isPlaying: widget.playback.isPlaying && !reduceMotion,
                        reduceMotion: reduceMotion,
                        waveAnimation: _throttledWaveAnimation,
                        formatClock: _formatClock,
                        compact: true,
                      ),
                      SizedBox(height: compact ? 6 : 10),
                      _CardStackUpNextPill(
                        key: const Key('card_stack_bottom_pill'),
                        track: widget.track,
                        upcomingTrack: upcomingTrack,
                        playback: widget.playback,
                        controller: widget.controller,
                        accentColor: accent,
                        compact: true,
                        formatClock: _formatClock,
                        onOpenQueue: widget.onOpenQueue,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// Vinyl-Style Clear/Frosted Liquid Glass Backdrop
// =============================================================================

class _CardStackLiquidGlassBackdrop extends StatelessWidget {
  const _CardStackLiquidGlassBackdrop({
    required this.cache,
    required this.track,
    required this.obsidianColor,
    required this.accentColor,
    required this.atmosphere,
    required this.paletteCandidates,
    required this.adaptiveColorEnabled,
    required this.monochromeArtwork,
    required this.glassStyle,
    required this.waveAnimation,
    required this.animateMesh,
    super.key,
  });

  final _CardPaintCache cache;
  final MediaTrack track;
  final Color obsidianColor;
  final Color accentColor;
  final CoverAtmosphere atmosphere;
  final List<CoverAtmosphere> paletteCandidates;
  final bool adaptiveColorEnabled;
  final bool monochromeArtwork;
  final CardStackGlassStyle glassStyle;
  final Animation<double> waveAnimation;
  final bool animateMesh;

  List<Color> _resolveMeshPalette() {
    if (monochromeArtwork) {
      return const [
        Color(0xFF4B5563),
        Color(0xFF9CA3AF),
        Color(0xFF1F2937),
        Color(0xFF6B7280),
      ];
    }

    final seeds = <Color>[];
    if (adaptiveColorEnabled) {
      if (!atmosphere.isDefault) seeds.add(atmosphere.glowColor);
      for (final c in paletteCandidates) {
        if (!c.isDefault) seeds.add(c.glowColor);
      }
    }
    if (seeds.isEmpty) {
      seeds.add(accentColor);
    }

    final primaryHsl = HSLColor.fromColor(seeds.first);
    final isNeutral = primaryHsl.saturation < 0.08;

    Color tune(Color raw, double satFloor, double lightness) {
      final h = HSLColor.fromColor(raw);
      if (isNeutral && h.saturation < 0.08) {
        return HSLColor.fromAHSL(1.0, h.hue, 0.08, lightness).toColor();
      }
      return HSLColor.fromAHSL(
        1.0,
        h.hue,
        h.saturation.clamp(satFloor, 0.88),
        lightness,
      ).toColor();
    }

    final c0 = tune(seeds.first, 0.58, 0.44);
    final c1 = seeds.length >= 2
        ? tune(seeds[1], 0.52, 0.48)
        : HSLColor.fromAHSL(
            1.0,
            (primaryHsl.hue + 38.0) % 360.0,
            isNeutral ? 0.10 : 0.68,
            0.46,
          ).toColor();
    final c2 = seeds.length >= 3
        ? tune(seeds[2], 0.48, 0.36)
        : HSLColor.fromAHSL(
            1.0,
            (primaryHsl.hue + 322.0) % 360.0,
            isNeutral ? 0.08 : 0.60,
            0.34,
          ).toColor();
    final c3 = seeds.length >= 4
        ? tune(seeds[3], 0.42, 0.32)
        : HSLColor.fromAHSL(
            1.0,
            (primaryHsl.hue + 72.0) % 360.0,
            isNeutral ? 0.06 : 0.56,
            0.30,
          ).toColor();

    return [c0, c1, c2, c3];
  }

  @override
  Widget build(BuildContext context) {
    if (glassStyle == CardStackGlassStyle.mesh) {
      final meshColors = _resolveMeshPalette();
      final baseColor =
          Color.lerp(const Color(0xFF050609), obsidianColor, 0.55)!;

      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: baseColor),
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  isComplex: true,
                  willChange: animateMesh,
                  key: const Key('card_stack_mesh_paint'),
                  painter: _CardStackMeshPainter(
                    cache: cache,
                    waveAnimation: waveAnimation,
                    colors: meshColors,
                    baseColor: baseColor,
                  ),
                ),
              ),
            ),
            // Static translucent liquid-glass specular sheen (smooth multi-stop to prevent banding)
            Positioned.fill(
              child: RepaintBoundary(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withAlpha(20),
                        Colors.white.withAlpha(7),
                        Colors.transparent,
                        Colors.black.withAlpha(32),
                        Colors.black.withAlpha(96),
                      ],
                      stops: const [0.0, 0.16, 0.42, 0.76, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isClear = glassStyle == CardStackGlassStyle.clear;
    final blurSigma = isClear ? 3.2 : 22.0;
    final scrimAlpha = isClear ? 46 : 84;
    final bodyGlassAlpha = isClear ? 44 : 96;
    final topSheenAlpha = isClear ? 30 : 22;
    final softAccent = Color.lerp(accentColor, Colors.white, 0.34)!;
    final deepTint = adaptiveColorEnabled && !atmosphere.isDefault
        ? atmosphere.darkTop
        : accentColor;
    final hasArt =
        track.artworkUrl.isNotEmpty || track.localCoverPath.isNotEmpty;

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: Color.lerp(const Color(0xFF090B10), obsidianColor, 0.72)!,
          ),
          // 1. Pre-blurred cover art + multi-stop seamless glow cached once
          Positioned.fill(
            child: RepaintBoundary(
              child: Transform.scale(
                scale: 1.28,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasArt)
                      if (isClear)
                        FittedBox(
                          fit: BoxFit.cover,
                          child: ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(
                              sigmaX: blurSigma,
                              sigmaY: blurSigma,
                              tileMode: ui.TileMode.clamp,
                            ),
                            child: monochromeArtwork
                                ? ColorFiltered(
                                    colorFilter: const ColorFilter.matrix(
                                      <double>[
                                        0.299, 0.587, 0.114, 0, -8,
                                        0.299, 0.587, 0.114, 0, -8,
                                        0.299, 0.587, 0.114, 0, -6,
                                        0, 0, 0, 1, 0,
                                      ],
                                    ),
                                    child: TrackArtwork(
                                      imageUrl: track.artworkUrl,
                                      localPath: track.localCoverPath,
                                      seed: track.accentSeed,
                                      size: 160.0,
                                      radius: 0,
                                      isLive: track.isLive,
                                      cropYoutubeLetterbox: true,
                                      disableOuterClip: true,
                                    ),
                                  )
                                : TrackArtwork(
                                    imageUrl: track.artworkUrl,
                                    localPath: track.localCoverPath,
                                    seed: track.accentSeed,
                                    size: 160.0,
                                    radius: 0,
                                    isLive: track.isLive,
                                    cropYoutubeLetterbox: true,
                                    disableOuterClip: true,
                                  ),
                          ),
                        )
                      else
                        _CardStackPrebakedMeshBackdrop(
                          track: track,
                          monochromeArtwork: monochromeArtwork,
                          fallbackTop: accentColor,
                          fallbackBottom: obsidianColor,
                        ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(-0.55, -0.45),
                          radius: 1.25,
                          colors: [
                            accentColor.withAlpha(isClear ? 90 : 124),
                            accentColor.withAlpha(isClear ? 42 : 62),
                            accentColor.withAlpha(isClear ? 10 : 18),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.38, 0.72, 1.0],
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.68, 0.32),
                          radius: 1.18,
                          colors: [
                            softAccent.withAlpha(isClear ? 58 : 88),
                            softAccent.withAlpha(isClear ? 26 : 42),
                            softAccent.withAlpha(isClear ? 6 : 12),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.38, 0.72, 1.0],
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(-0.25, 0.78),
                          radius: 1.15,
                          colors: [
                            (adaptiveColorEnabled && !atmosphere.isDefault
                                    ? atmosphere.glowColor
                                    : deepTint)
                                .withAlpha(isClear ? 76 : 112),
                            (adaptiveColorEnabled && !atmosphere.isDefault
                                    ? atmosphere.glowColor
                                    : deepTint)
                                .withAlpha(isClear ? 34 : 52),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                    ColoredBox(color: Colors.black.withAlpha(scrimAlpha)),
                  ],
                ),
              ),
            ),
          ),
          // 2. Seamless satin frosted glass veil & smooth multi-stop sheen
          Positioned.fill(
            child: RepaintBoundary(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withAlpha(isClear ? 22 : 20),
                      Color.lerp(
                        const Color(0xFF0E1114),
                        accentColor,
                        isClear ? 0.08 : 0.16,
                      )!.withAlpha(bodyGlassAlpha),
                      Color.lerp(
                        const Color(0xFF0B0D12),
                        accentColor,
                        isClear ? 0.05 : 0.10,
                      )!.withAlpha((bodyGlassAlpha * 0.78).round()),
                      Colors.white.withAlpha(isClear ? 14 : 10),
                    ],
                    stops: const [0.0, 0.38, 0.74, 1.0],
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withAlpha(topSheenAlpha),
                        Colors.white.withAlpha((topSheenAlpha * 0.38).round()),
                        Colors.transparent,
                        Colors.black.withAlpha(isClear ? 22 : 34),
                      ],
                      stops: const [0.0, 0.18, 0.54, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardStackPrebakedMeshBackdrop extends StatefulWidget {
  const _CardStackPrebakedMeshBackdrop({
    required this.track,
    required this.monochromeArtwork,
    required this.fallbackTop,
    required this.fallbackBottom,
  });

  final MediaTrack track;
  final bool monochromeArtwork;
  final Color fallbackTop;
  final Color fallbackBottom;

  @override
  State<_CardStackPrebakedMeshBackdrop> createState() =>
      _CardStackPrebakedMeshBackdropState();
}

class _CardStackPrebakedMeshBackdropState
    extends State<_CardStackPrebakedMeshBackdrop> {
  ui.Image? _meshImage;
  String _meshKey = '';

  @override
  void initState() {
    super.initState();
    _load(widget.track);
  }

  @override
  void didUpdateWidget(covariant _CardStackPrebakedMeshBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = AmbientArtworkMeshGenerator.cacheKeyFor(widget.track);
    if (next != _meshKey) _load(widget.track);
  }

  void _load(MediaTrack track) {
    final key = AmbientArtworkMeshGenerator.cacheKeyFor(track);
    _meshKey = key;
    final cached = AmbientArtworkMeshGenerator.peekCached(track);
    if (cached != null) {
      _meshImage = cached;
      return;
    }
    unawaited(
      AmbientArtworkMeshGenerator.resolve(track).then((img) {
        if (!mounted || _meshKey != key || img == null) return;
        setState(() => _meshImage = img);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget child = CustomPaint(
      painter: AmbientMeshBackdropPainter(
        meshImage: _meshImage,
        seamY: 0,
        fallbackTop: widget.fallbackTop,
        fallbackBottom: widget.fallbackBottom,
      ),
    );
    if (widget.monochromeArtwork) {
      child = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.299, 0.587, 0.114, 0, -8,
          0.299, 0.587, 0.114, 0, -8,
          0.299, 0.587, 0.114, 0, -6,
          0, 0, 0, 1, 0,
        ]),
        child: child,
      );
    }
    return child;
  }
}

class _CardPaintCache {
  late final contour = _ContourSamples();
  final _entries = <int, (Object, Paint)>{};
  final _lobes = <int, Rect>{};

  Rect lobe(int slot, double radius) {
    final rect = _lobes[slot];
    if (rect != null && rect.width == radius * 2) return rect;
    return _lobes[slot] = Rect.fromCircle(center: Offset.zero, radius: radius);
  }

  Paint get(int slot, Object key, Paint Function() create) {
    final old = _entries[slot];
    if (old != null && old.$1 == key) return old.$2;
    final paint = create();
    old?.$2.shader?.dispose();
    _entries[slot] = (key, paint);
    return paint;
  }

  void dispose() {
    for (final entry in _entries.values) {
      entry.$2.shader?.dispose();
    }
    _entries.clear();
    _lobes.clear();
  }
}

/// Lightweight GPU-only animated mesh gradient painter inspired by liquid
/// aurora ribbons on a deep obsidian void. Repaints directly off [waveAnimation]
/// (zero per-frame widget rebuilds, no BackdropFilter, no texture allocations).
class _CardStackMeshPainter extends CustomPainter {
  _CardStackMeshPainter({
    required this.cache,
    required this.waveAnimation,
    required this.colors,
    required this.baseColor,
  }) : super(repaint: waveAnimation);

  final _CardPaintCache cache;
  final Animation<double>? waveAnimation;
  final List<Color> colors;
  final Color baseColor;

  void _drawLobe(
    Canvas canvas,
    Size size, {
    required Offset center,
    required double radius,
    required Color color,
    required int alpha,
    required BlendMode blendMode,
  }) {
    final rect = cache.lobe(alpha, radius);
    final paint = cache.get(alpha, (radius, color, blendMode), () => Paint()
      ..blendMode = blendMode
      ..shader = RadialGradient(
        colors: [
          color.withAlpha(alpha),
          color.withAlpha((alpha * 0.56).round()),
          color.withAlpha((alpha * 0.16).round()),
          Colors.transparent,
        ],
        stops: const [0.0, 0.36, 0.70, 1.0],
      ).createShader(rect),
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final maxDim = math.max(w, h);
    final t = (waveAnimation?.value ?? 0.0) * math.pi * 2.0;

    final c0 = colors[0];
    final c1 = colors[1];
    final c2 = colors[2];
    final c3 = colors[3];

    final sinT = math.sin(t), cosT = math.cos(t);
    // Flowing organic ribbon lobes drifting along gentle Lissajous orbits
    _drawLobe(
      canvas,
      size,
      center: Offset(
        w * (0.34 + 0.22 * sinT),
        h * (0.28 + 0.14 * cosT),
      ),
      radius: maxDim * 0.68,
      color: c0,
      alpha: 215,
      blendMode: BlendMode.srcOver,
    );

    _drawLobe(
      canvas,
      size,
      center: Offset(
        w * (0.68 + 0.18 * math.cos(t - 0.7)),
        h * (0.42 + 0.18 * math.sin(t + 0.4)),
      ),
      radius: maxDim * 0.60,
      color: c1,
      alpha: 185,
      blendMode: BlendMode.screen,
    );

    _drawLobe(
      canvas,
      size,
      center: Offset(
        w * (0.26 + 0.20 * math.cos(t + 1.4)),
        h * (0.68 + 0.15 * math.sin(t - 1.1)),
      ),
      radius: maxDim * 0.62,
      color: c2,
      alpha: 175,
      blendMode: BlendMode.screen,
    );

    _drawLobe(
      canvas,
      size,
      center: Offset(
        w * (0.62 + 0.16 * math.sin(t * 2.0 - 0.5)),
        h * (0.76 + 0.10 * cosT),
      ),
      radius: maxDim * 0.48,
      color: c3,
      alpha: 145,
      blendMode: BlendMode.screen,
    );

    // Subtle diagonal aurora sweep contour for liquid glass depth
    final sweepRect = Offset.zero & size;
    final sweepPaint = cache.get(0, (c0, c1), () => Paint()
      ..blendMode = BlendMode.screen
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.transparent,
          Color.lerp(c0, c1, 0.5)!.withAlpha(52),
          Colors.transparent,
        ],
        stops: const [0.15, 0.52, 0.88],
      ).createShader(const Rect.fromLTWH(0, 0, 1, 1)),
    );
    final start = Alignment(-0.8 + 0.35 * sinT, -0.6).withinRect(sweepRect);
    final end = Alignment(0.85, 0.7 + 0.25 * cosT).withinRect(sweepRect);
    final axis = end - start;
    canvas.save();
    canvas.clipRect(sweepRect);
    canvas.translate(start.dx, start.dy);
    canvas.rotate(axis.direction);
    canvas.scale(axis.distance);
    canvas.drawPaint(sweepPaint);
    canvas.restore();

    // Deep obsidian vignette keeps foreground lyrics/controls crisp & airy
    final vignettePaint = cache.get(1, (size, baseColor), () => Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.0, -0.08),
        radius: 1.05,
        colors: [
          Colors.transparent,
          baseColor.withAlpha(110),
          baseColor.withAlpha(205),
        ],
        stops: const [0.32, 0.78, 1.0],
      ).createShader(sweepRect),
    );
    canvas.drawRect(sweepRect, vignettePaint);
  }

  @override
  bool shouldRepaint(covariant _CardStackMeshPainter oldDelegate) {
    if (oldDelegate.waveAnimation != waveAnimation ||
        oldDelegate.baseColor != baseColor) {
      return true;
    }
    if (oldDelegate.colors.length != colors.length) return true;
    for (var i = 0; i < colors.length; i++) {
      if (oldDelegate.colors[i] != colors[i]) return true;
    }
    return false;
  }
}

// =============================================================================
// Interactive 5-Card Fanned Album Carousel with Cover-Gradient Borders
// =============================================================================

class _CardStackArtworkDeck extends StatefulWidget {
  const _CardStackArtworkDeck({
    required this.track,
    required this.playback,
    required this.controller,
    required this.atmosphere,
    required this.extraPool,
    required this.cardWidth,
    required this.cardHeight,
    required this.accentColor,
    required this.coverAnimation,
    required this.isFav,
    required this.isVideoStageActive,
    required this.monochromeArtwork,
    required this.reduceMotion,
    required this.waveAnimation,
    required this.onToggleFavorite,
    super.key,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final CoverAtmosphere atmosphere;
  final List<MediaTrack> extraPool;
  final double cardWidth;
  final double cardHeight;
  final Color accentColor;
  final CardStackCoverAnimation coverAnimation;
  final bool isFav;
  final bool isVideoStageActive;
  final bool monochromeArtwork;
  final bool reduceMotion;
  final Animation<double> waveAnimation;
  final void Function({bool showBurst}) onToggleFavorite;

  @override
  State<_CardStackArtworkDeck> createState() => _CardStackArtworkDeckState();
}

/// Cache a rounded clip per card shape, independent of the parent transform.
class _CardClipper extends CustomClipper<RRect> {
  _CardClipper(this.radius);
  final double radius;
  Size? _size;
  late RRect _clip;

  @override
  RRect getClip(Size size) {
    if (_size != size) {
      _size = size;
      _clip = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    }
    return _clip;
  }

  @override
  bool shouldReclip(_CardClipper oldClipper) => radius != oldClipper.radius;
}

class _CardStackArtworkDeckState extends State<_CardStackArtworkDeck>
    with SingleTickerProviderStateMixin {
  static const int _maxCachedPalettes = 12;
  final _frontClip = _CardClipper(20.65);
  final _insideClip = _CardClipper(20 - 1.05);
  final _outsideClip = _CardClipper(20 - 0.85);

  double _dragDx = 0.0;
  int _introDirection = 1; // +1 forward/next, -1 previous
  int _lastQueueIndex = -1;
  bool _playedIntroForTrack = false;
  late final AnimationController _introController;

  final Map<String, CoverAtmosphere> _resolvedPalettes = {};
  final Set<String> _pendingPaletteKeys = {};

  @override
  void initState() {
    super.initState();
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1120),
    );
    final deck = _buildDeckRing();
    _lastQueueIndex = deck.currentIndex;
    _primeVisiblePalettes();
    if (widget.reduceMotion) {
      _introController.value = 1.0;
      _playedIntroForTrack = true;
    } else if (widget.playback.isPlaying) {
      _triggerSongStartAnimation();
    } else {
      _introController.value = 1.0;
    }
  }

  @override
  void dispose() {
    _introController.dispose();
    super.dispose();
  }

  void _triggerSongStartAnimation({int? direction}) {
    if (direction != null) {
      _introDirection = direction;
    }
    _playedIntroForTrack = true;
    if (widget.reduceMotion) {
      _introController.value = 1.0;
      return;
    }
    _introController.forward(from: 0.0);
  }

  @override
  void didUpdateWidget(covariant _CardStackArtworkDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    final trackChanged = oldWidget.track.id != widget.track.id;
    final startedPlaying =
        !oldWidget.playback.isPlaying && widget.playback.isPlaying;

    if (trackChanged ||
        oldWidget.track.artworkUrl != widget.track.artworkUrl ||
        oldWidget.track.localCoverPath != widget.track.localCoverPath ||
        oldWidget.playback.queue.length != widget.playback.queue.length ||
        oldWidget.extraPool.length != widget.extraPool.length) {
      _primeVisiblePalettes();
    }

    if (trackChanged) {
      final deck = _buildDeckRing();
      if (_lastQueueIndex >= 0 && deck.pool.length > 1) {
        final delta = deck.currentIndex - _lastQueueIndex;
        if (delta == -1 || delta > deck.pool.length ~/ 2) {
          _introDirection = -1;
        } else if (delta != 0) {
          _introDirection = 1;
        }
      }
      _lastQueueIndex = deck.currentIndex;
      _playedIntroForTrack = false;
      if (widget.playback.isPlaying) {
        _triggerSongStartAnimation();
      } else {
        _introController.value = 1;
      }
    } else if (startedPlaying && !_playedIntroForTrack) {
      _triggerSongStartAnimation();
    } else if ((!widget.playback.isPlaying || widget.reduceMotion) &&
        _introController.isAnimating) {
      _introController.value = 1.0;
    }
  }

  void _primeVisiblePalettes() {
    final deck = _buildDeckRing();
    _ensurePaletteFor(widget.track);
    for (final offset in const [-2, -1, 1, 2]) {
      final neighbor = _neighborTrack(
        offset,
        pool: deck.pool,
        currentIndex: deck.currentIndex,
      );
      if (neighbor != null) {
        _ensurePaletteFor(neighbor);
      }
    }
  }

  void _ensurePaletteFor(MediaTrack target) {
    final key = CoverColorExtractor.cacheKeyFor(target);
    if (key.isEmpty ||
        _resolvedPalettes.containsKey(key) ||
        _pendingPaletteKeys.contains(key)) {
      return;
    }
    final cached = CoverColorExtractor.peekCached(target);
    if (cached != null) {
      _resolvedPalettes[key] = cached;
      return;
    }
    _pendingPaletteKeys.add(key);
    unawaited(
      CoverColorExtractor.resolve(target).then((resolved) {
        _pendingPaletteKeys.remove(key);
        if (!mounted || resolved.isDefault) return;
        setState(() {
          if (_resolvedPalettes.length >= _maxCachedPalettes) {
            _resolvedPalettes.remove(_resolvedPalettes.keys.first);
          }
          _resolvedPalettes[key] = resolved;
        });
      }),
    );
  }

  CoverAtmosphere _atmosphereFor(MediaTrack? target, {required bool isFront}) {
    if (target == null) return CoverAtmosphere.defaultObsidian;
    if (isFront && !widget.atmosphere.isDefault) {
      return widget.atmosphere;
    }
    final key = CoverColorExtractor.cacheKeyFor(target);
    if (key.isNotEmpty) {
      final local = _resolvedPalettes[key];
      if (local != null && !local.isDefault) return local;
      final cached = CoverColorExtractor.peekCached(target);
      if (cached != null && !cached.isDefault) return cached;
    }
    if (isFront) return widget.atmosphere;
    return CoverAtmosphere.defaultObsidian;
  }

  Color _borderAccentFor(
    CoverAtmosphere atm, {
    required bool isFront,
    required bool monochrome,
  }) {
    if (monochrome) return const Color(0xFFD0D4DC);
    if (!atm.isDefault) {
      final hsl = HSLColor.fromColor(atm.glowColor);
      if (hsl.saturation < 0.08) {
        return HSLColor.fromAHSL(1.0, hsl.hue, 0.12, 0.72).toColor();
      }
      return HSLColor.fromAHSL(
        1.0,
        hsl.hue,
        (0.42 + hsl.saturation * 0.34).clamp(0.42, 0.78),
        isFront ? 0.60 : 0.54,
      ).toColor();
    }
    return Colors.white.withAlpha(isFront ? 140 : 96);
  }

  /// Builds a deduplicated circular track deck combining [playback.queue],
  /// [playback.relatedTracks], and [extraPool] so the previous (-2, -1) and
  /// upcoming (+1, +2) slots always resolve to real music covers.
  ({List<MediaTrack> pool, int currentIndex}) _buildDeckRing() {
    final pool = <MediaTrack>[];
    final seenIds = <String>{};

    void addUnique(MediaTrack item) {
      if (seenIds.add(item.id)) {
        pool.add(item);
      }
    }

    if (widget.playback.queue.isNotEmpty) {
      for (final t in widget.playback.queue) {
        addUnique(t);
      }
    }
    addUnique(widget.track);

    for (final t in widget.playback.relatedTracks) {
      if (!t.isLive) addUnique(t);
    }
    if (pool.length < 5) {
      for (final t in widget.extraPool) {
        if (!t.isLive) addUnique(t);
        if (pool.length >= 7) break;
      }
    }

    var idx = pool.indexWhere((t) => t.id == widget.track.id);
    if (idx < 0) idx = 0;
    return (pool: pool, currentIndex: idx);
  }

  MediaTrack? _neighborTrack(
    int offset, {
    required List<MediaTrack> pool,
    required int currentIndex,
  }) {
    if (pool.length <= 1) return null;
    final wrapped = (currentIndex + offset) % pool.length;
    final positive = wrapped < 0 ? wrapped + pool.length : wrapped;
    return pool[positive];
  }

  List<Color> _coverBorderColors({
    required MediaTrack? targetTrack,
    required bool isFront,
    int offset = 0,
  }) {
    final monochrome = isFront && widget.monochromeArtwork;
    final atm = _atmosphereFor(targetTrack, isFront: isFront);
    final hasCoverColor = !monochrome && !atm.isDefault;

    if (!hasCoverColor) {
      final topAlpha = isFront ? 128 : (offset.abs() == 1 ? 82 : 52);
      final midAlpha = isFront ? 54 : (offset.abs() == 1 ? 36 : 22);
      final lowAlpha = isFront ? 92 : (offset.abs() == 1 ? 58 : 34);
      final rim = monochrome ? const Color(0xFFD8DCE4) : Colors.white;
      final deep = monochrome
          ? const Color(0xFF282C34)
          : const Color(0xFF1A1D24);
      return isFront
          ? [
              rim.withAlpha(topAlpha),
              rim.withAlpha(midAlpha),
              deep.withAlpha(lowAlpha),
              rim.withAlpha((topAlpha * 0.78).round()),
            ]
          : [
              rim.withAlpha(topAlpha),
              rim.withAlpha(midAlpha),
              deep.withAlpha(lowAlpha),
            ];
    }

    final coverAccent = _borderAccentFor(
      atm,
      isFront: isFront,
      monochrome: monochrome,
    );
    final highlight = Color.lerp(
      coverAccent,
      Colors.white,
      isFront ? 0.24 : 0.14,
    )!;
    final mid = Color.lerp(coverAccent, atm.glowColor, 0.35)!;
    final deep = Color.lerp(atm.darkTop, coverAccent, 0.34)!;

    if (isFront) {
      return [
        highlight.withAlpha(205),
        mid.withAlpha(182),
        deep.withAlpha(168),
        highlight.withAlpha(155),
      ];
    }
    final alpha = offset.abs() == 1 ? 148 : 98;
    return [
      highlight.withAlpha(alpha),
      mid.withAlpha((alpha * 0.82).round()),
      deep.withAlpha((alpha * 0.72).round()),
    ];
  }

  Widget _buildNeighborCard({
    required int offset,
    required List<MediaTrack> pool,
    required int currentIndex,
    required double xShift,
    required double scale,
    required double angleRad,
    required double opacity,
  }) {
    final neighbor = _neighborTrack(
      offset,
      pool: pool,
      currentIndex: currentIndex,
    );
    final seed =
        neighbor?.accentSeed ?? (widget.track.accentSeed + offset * 37);
    final cardW = widget.cardWidth;
    final cardH = widget.cardHeight;
    final borderThickness = offset.abs() == 1 ? 1.05 : 0.85;
    final isInner = offset.abs() == 1;
    final startT = isInner ? 0.08 : 0.22;
    final endT = isInner ? 0.72 : 0.90;

    // Static rasterized card subtree: painted once per track change into a GPU
    // layer so the 120 fps motion-graphics fan-out only mutates transform/alpha.
    final staticCard = RepaintBoundary(
      child: Container(
        width: cardW,
        height: cardH,
        padding: EdgeInsets.all(borderThickness),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: offset < 0 ? Alignment.topLeft : Alignment.topRight,
            end: offset < 0 ? Alignment.bottomRight : Alignment.bottomLeft,
            colors: _coverBorderColors(
              targetTrack: neighbor,
              isFront: false,
              offset: offset,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(118),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          clipper: isInner ? _insideClip : _outsideClip,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.cover,
                child: TrackArtwork(
                  imageUrl: neighbor?.artworkUrl ?? '',
                  localPath: neighbor?.localCoverPath ?? '',
                  seed: seed,
                  size: cardH,
                  radius: 0,
                  isLive: neighbor?.isLive ?? false,
                  cropYoutubeLetterbox: true,
                  disableOuterClip: true,
                ),
              ),
              ColoredBox(
                color: Colors.black.withAlpha(isInner ? 48 : 92),
              ),
            ],
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _introController,
      child: staticCard,
      builder: (context, child) {
        final rawT = _introController.value;
        final seg = ((rawT - startT) / (endT - startT)).clamp(0.0, 1.0);
        // Elastic fan-out curve: springs slightly past resting wing position
        // before locking cleanly into place.
        final eased = Curves.easeOutBack.transform(seg);
        final fadeT = Curves.easeOutCubic.transform(
          ((rawT - startT * 0.7) / 0.36).clamp(0.0, 1.0),
        );

        final currentX = xShift * eased;
        final liftY = offset.abs() * 3.0 + (1.0 - eased) * (isInner ? 16.0 : 24.0);
        final currentAngle = angleRad * eased;
        final currentScale = (scale * (0.76 + 0.24 * eased)).clamp(0.55, 1.05);
        final yawY = (1.0 - eased) * (offset < 0 ? 0.28 : -0.28);
        final currentOpacity = (opacity * fadeT).clamp(0.0, 1.0);

        final matrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..translateByDouble(currentX, liftY, 0.0, 1.0)
          ..rotateZ(currentAngle)
          ..rotateY(yawY)
          ..scaleByDouble(currentScale, currentScale, 1.0, 1.0);

        return Transform(
          alignment: Alignment.center,
          transform: matrix,
          child: Opacity(
            opacity: currentOpacity,
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cardW = widget.cardWidth;
    final cardH = widget.cardHeight;
    final totalW = (cardW * 1.62).clamp(
      cardW + 80.0,
      MediaQuery.sizeOf(context).width - 16.0,
    );
    final dragNorm = (_dragDx / math.max(1.0, cardW)).clamp(-0.6, 0.6);
    final deck = _buildDeckRing();

    return RepaintBoundary(
      key: const Key('card_stack_deck_layer'),
      child: SizedBox(
      width: totalW,
      height: cardH + 14,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          _buildNeighborCard(
            offset: -2,
            pool: deck.pool,
            currentIndex: deck.currentIndex,
            xShift: -cardW * 0.40 + dragNorm * 14,
            scale: 0.77,
            angleRad: -0.22,
            opacity: 0.64,
          ),
          _buildNeighborCard(
            offset: 2,
            pool: deck.pool,
            currentIndex: deck.currentIndex,
            xShift: cardW * 0.40 + dragNorm * 14,
            scale: 0.77,
            angleRad: 0.22,
            opacity: 0.64,
          ),
          _buildNeighborCard(
            offset: -1,
            pool: deck.pool,
            currentIndex: deck.currentIndex,
            xShift: -cardW * 0.23 + dragNorm * 22,
            scale: 0.88,
            angleRad: -0.11,
            opacity: 0.86,
          ),
          _buildNeighborCard(
            offset: 1,
            pool: deck.pool,
            currentIndex: deck.currentIndex,
            xShift: cardW * 0.23 + dragNorm * 22,
            scale: 0.88,
            angleRad: 0.11,
            opacity: 0.86,
          ),

          // Front center active cover card with cover-scheme gradient border
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap: () {
              HapticFeedback.mediumImpact();
              widget.onToggleFavorite(showBurst: true);
            },
            onHorizontalDragUpdate: (d) {
              setState(() {
                _dragDx = (_dragDx + d.delta.dx).clamp(
                  -cardW * 0.65,
                  cardW * 0.65,
                );
              });
            },
            onHorizontalDragEnd: (d) {
              final vx = d.velocity.pixelsPerSecond.dx;
              if (_dragDx < -48 || vx < -420) {
                _introDirection = 1;
                HapticFeedback.mediumImpact();
                unawaited(widget.controller.skipNext());
              } else if (_dragDx > 48 || vx > 420) {
                _introDirection = -1;
                HapticFeedback.mediumImpact();
                unawaited(widget.controller.skipPrevious());
              }
              setState(() => _dragDx = 0.0);
            },
            onHorizontalDragCancel: () => setState(() => _dragDx = 0.0),
            child: AnimatedBuilder(
              animation: Listenable.merge(<Listenable>[
                widget.waveAnimation,
                _introController,
              ]),
              builder: (context, child) {
                final phase = widget.waveAnimation.value * math.pi * 2.0;
                final introRaw = _introController.value;
                final introSeg = (introRaw / 0.62).clamp(0.0, 1.0);
                final introEase = Curves.easeOutBack.transform(introSeg);
                final introRem = 1.0 - introEase;
                final introAlpha = Curves.easeOutCubic.transform(
                  (introRaw / 0.24).clamp(0.0, 1.0),
                );

                // Subtle directional 3D kinetic swoop & scale pop on song start
                final introDx = _introDirection * 34.0 * introRem;
                final introDy = 24.0 * introRem;
                final introRotY = -_introDirection * 0.30 * introRem;
                final introRotX = 0.13 * introRem;
                final introRotZ = _introDirection * 0.075 * introRem;
                final introScale = (0.85 + 0.15 * introEase).clamp(0.80, 1.06);

                final active = widget.playback.isPlaying &&
                    !widget.reduceMotion &&
                    _dragDx == 0.0 &&
                    introRaw >= 0.65 &&
                    widget.coverAnimation != CardStackCoverAnimation.off;

                var animScale = 1.0;
                var animDy = 0.0;
                var animRotX = 0.0;
                var animRotY = 0.0;

                if (active) {
                  switch (widget.coverAnimation) {
                    case CardStackCoverAnimation.breathe:
                      animScale = 1.0 + 0.026 * math.sin(phase);
                    case CardStackCoverAnimation.float:
                      animDy = -5.5 * math.sin(phase);
                    case CardStackCoverAnimation.tilt:
                      animRotY = 0.09 * math.sin(phase);
                      animRotX = 0.045 * math.cos(phase);
                    case CardStackCoverAnimation.off:
                      break;
                  }
                }

                final totalScale = animScale * introScale;
                final matrix = Matrix4.identity()
                  ..setEntry(3, 2, 0.00125)
                  ..translateByDouble(_dragDx + introDx, animDy + introDy, 0.0, 1.0)
                  ..rotateZ(dragNorm * 0.18 + introRotZ)
                  ..rotateX(animRotX + introRotX)
                  ..rotateY(animRotY + introRotY)
                  ..scaleByDouble(totalScale, totalScale, 1.0, 1.0);

                return Transform(
                  alignment: Alignment.center,
                  transform: matrix,
                  child: Opacity(
                    opacity: introAlpha,
                    child: child!,
                  ),
                );
              },
              child: RepaintBoundary(
                child: Container(
                  width: cardW,
                  height: cardH,
              padding: const EdgeInsets.all(1.35),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: _coverBorderColors(
                    targetTrack: widget.track,
                    isFront: true,
                  ),
                  stops: const [0.0, 0.36, 0.72, 1.0],
                ),
                boxShadow: [
                  BoxShadow(
                    color: _borderAccentFor(
                      _atmosphereFor(widget.track, isFront: true),
                      isFront: true,
                      monochrome: widget.monochromeArtwork,
                    ).withAlpha(
                      !widget.monochromeArtwork &&
                              !_atmosphereFor(widget.track, isFront: true)
                                  .isDefault
                          ? 92
                          : 34,
                    ),
                    blurRadius: 28,
                    spreadRadius: 1.0,
                  ),
                  BoxShadow(
                    color: Colors.black.withAlpha(160),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                clipper: _frontClip,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (widget.isVideoStageActive)
                      NowPlayingVideoStage(
                        track: widget.track,
                        maxWidth: cardW,
                        maxHeight: cardH,
                        accent: widget.accentColor,
                        isDark: true,
                        isPlaying: widget.playback.isPlaying,
                        isAudioBuffering: widget.playback.isBuffering,
                        duration: widget.playback.duration,
                        positionListenable: PlayerVisibility.positionOf(
                          context,
                          widget.controller.positionListenable,
                        ),
                        onTogglePlayPause: widget.controller.togglePlayPause,
                        onSkipNext: widget.controller.skipNext,
                        onSkipPrevious: widget.controller.skipPrevious,
                        onSeek: widget.controller.seek,
                      )
                    else if (widget.monochromeArtwork)
                      ColorFiltered(
                        colorFilter: const ColorFilter.matrix(<double>[
                          0.34, 0.56, 0.10, 0, -4,
                          0.34, 0.56, 0.10, 0, -4,
                          0.34, 0.56, 0.10, 0, -4,
                          0, 0, 0, 1, 0,
                        ]),
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: TrackArtwork(
                            imageUrl: widget.track.artworkUrl,
                            localPath: widget.track.localCoverPath,
                            seed: widget.track.accentSeed,
                            size: cardH,
                            radius: 0,
                            isLive: widget.track.isLive,
                            cropYoutubeLetterbox: true,
                            disableOuterClip: true,
                          ),
                        ),
                      )
                    else
                      FittedBox(
                        fit: BoxFit.cover,
                        child: TrackArtwork(
                          imageUrl: widget.track.artworkUrl,
                          localPath: widget.track.localCoverPath,
                          seed: widget.track.accentSeed,
                          size: cardH,
                          radius: 0,
                          isLive: widget.track.isLive,
                          cropYoutubeLetterbox: true,
                          disableOuterClip: true,
                        ),
                      ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.0, 0.25, 0.72, 1.0],
                          colors: [
                            Color(0x55000000),
                            Colors.transparent,
                            Colors.transparent,
                            Color(0x66000000),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      top: 12,
                      child: _CardStackLiveBars(
                        animation: widget.waveAnimation,
                        isPlaying:
                            widget.playback.isPlaying && !widget.reduceMotion,
                      ),
                    ),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: context.tokens.isMinxM3e
                          ? JiggTapRegion(
                              child: MinxM3eSpringTap(
                                key: const Key('card_stack_favorite_button'),
                                semanticLabel: widget.isFav
                                    ? 'Remove from favorites'
                                    : 'Add to favorites',
                                pressedScale: 0.88,
                                onTap: () {
                                  HapticFeedback.mediumImpact();
                                  widget.onToggleFavorite();
                                },
                                child: SizedBox(
                                  width: 34,
                                  height: 34,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    clipBehavior: Clip.none,
                                    children: [
                                      if (widget.isFav)
                                        AnimatedContainer(
                                          duration: MinxM3ePlayerMotion.morph,
                                          curve: MinxM3ePlayerMotion
                                              .expressiveSpring,
                                          width: 34,
                                          height: 34,
                                          decoration: BoxDecoration(
                                            color: widget.accentColor
                                                .withAlpha(224),
                                            borderRadius:
                                                BorderRadius.circular(11),
                                            border: Border.all(
                                              color:
                                                  Colors.white.withAlpha(88),
                                              width: 0.85,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: widget.accentColor
                                                    .withAlpha(96),
                                                blurRadius: 12,
                                                offset: const Offset(0, 3),
                                              ),
                                            ],
                                          ),
                                        )
                                      else
                                        SkiftLiquidGlassSurface(
                                          width: 34,
                                          height: 34,
                                          borderRadius:
                                              BorderRadius.circular(17),
                                          forceDark: true,
                                          compactShadow: true,
                                          child: const SizedBox.expand(),
                                        ),
                                      SuperHeartJigg(
                                        isLiked: widget.isFav,
                                        burstColor: widget.accentColor,
                                        burstRadius: 22,
                                        child: Icon(
                                          widget.isFav
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_outline_rounded,
                                          size: 17,
                                          color: widget.isFav
                                              ? MinxM3ePlayerPalette.playIcon(
                                                  context,
                                                  fillColor: widget.accentColor,
                                                  forceDark: true,
                                                )
                                              : Colors.white,
                                          shadows: widget.isFav
                                              ? null
                                              : kSkiftLiquidGlassTextShadows,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : Semantics(
                              button: true,
                              label: widget.isFav
                                  ? 'Remove from favorites'
                                  : 'Add to favorites',
                              child: JiggTapRegion(
                                child: GestureDetector(
                                  key: const Key('card_stack_favorite_button'),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.mediumImpact();
                                    widget.onToggleFavorite();
                                  },
                                  child: SizedBox(
                                    width: 30,
                                    height: 30,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      clipBehavior: Clip.none,
                                      children: [
                                        SkiftLiquidGlassSurface(
                                          width: 30,
                                          height: 30,
                                          borderRadius:
                                              BorderRadius.circular(15),
                                          forceDark: true,
                                          accentTint: widget.isFav
                                              ? widget.accentColor
                                              : null,
                                          compactShadow: true,
                                          child: const SizedBox.expand(),
                                        ),
                                        SuperHeartJigg(
                                          isLiked: widget.isFav,
                                          burstColor: widget.accentColor,
                                          burstRadius: 21,
                                          child: Icon(
                                            widget.isFav
                                                ? Icons.favorite_rounded
                                                : Icons.favorite_border_rounded,
                                            size: 16,
                                            color: widget.isFav
                                                ? widget.accentColor
                                                : Colors.white,
                                            shadows:
                                                kSkiftLiquidGlassTextShadows,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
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

class _CardStackTrackMetaLine extends StatelessWidget {
  const _CardStackTrackMetaLine({
    required this.animate,
    required this.track,
    required this.accent,
    required this.compact,
    this.onOpenArtist,
  });

  final bool animate;
  final MediaTrack track;
  final Color accent;
  final bool compact;
  final VoidCallback? onOpenArtist;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: MarqueeText(
              context.musicTitle(track.title),
              enabled: animate && TickerMode.valuesOf(context).enabled,
              key: const Key('now_playing_track_title'),
              style: context.text.titleSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: compact ? 12.2 : 13.2,
                letterSpacing: -0.15,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '·',
              style: TextStyle(
                color: Colors.white.withAlpha(135),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Flexible(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onOpenArtist,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: MarqueeText(
                      context.musicArtist(track.artist),
                      enabled: animate && TickerMode.valuesOf(context).enabled,
                      key: const Key('now_playing_track_artist'),
                      style: context.text.bodySmall?.copyWith(
                        color: Color.lerp(accent, Colors.white, 0.55)!,
                        fontSize: compact ? 11.4 : 12.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onOpenArtist != null)
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 14,
                      color: Colors.white.withAlpha(170),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Centered Flash Lyrics Stage (Clean: no indicator header, no flourish line)
// =============================================================================

class _CardStackFlashLyrics extends ConsumerStatefulWidget {
  const _CardStackFlashLyrics({
    required this.track,
    required this.playback,
    required this.controller,
    required this.flashingLyricsEnabled,
    required this.accentColor,
    required this.reduceMotion,
    required this.compact,
    required this.onOpenLyrics,
    super.key,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final bool flashingLyricsEnabled;
  final Color accentColor;
  final bool reduceMotion;
  final bool compact;
  final VoidCallback onOpenLyrics;

  @override
  ConsumerState<_CardStackFlashLyrics> createState() =>
      _CardStackFlashLyricsState();
}

class _CardStackFlashLyricsState extends ConsumerState<_CardStackFlashLyrics>
    with TickerProviderStateMixin {
  late final AnimationController _flashController;
  late final KineticLyricsClock _lyricsClock;
  late final Listenable _stageListenable;

  String _lastLyricKey = '';
  int _lastActiveIdx = -999;
  int _scrollDir = 1;
  LyricLine? _exitingTopLine;
  (String, LyricLine)? _cachedClusterKey;
  List<KineticWordCluster> _cachedClusters = const [];

  bool _hasActiveSyncedLine = false;

  @override
  void initState() {
    super.initState();
    _flashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
      value: 1.0,
    );
    _lyricsClock = KineticLyricsClock(this);
    _stageListenable = Listenable.merge([_lyricsClock.lineIndex, _flashController]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bindClock();
  }

  void _bindClock() {
    final resumed = _lyricsClock.bind(
      PlayerVisibility.positionOf(context, widget.controller.positionListenable),
      visible: TickerMode.valuesOf(context).enabled,
    );
    if (resumed) {
      _lastLyricKey = '';
      _lastActiveIdx = -999;
      _exitingTopLine = null;
      _flashController.value = 1.0;
    }
    _syncKineticTicker();
  }

  void _syncKineticTicker() {
    _lyricsClock.setRunning(
      widget.playback.isPlaying &&
          !widget.reduceMotion &&
          widget.flashingLyricsEnabled &&
          _hasActiveSyncedLine,
    );
  }

  @override
  void didUpdateWidget(covariant _CardStackFlashLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) _bindClock();
    if (!widget.playback.isPlaying && _flashController.isAnimating) {
      _flashController.value = 1;
    }
    if (oldWidget.track.id != widget.track.id) {
      _lastLyricKey = '';
      _lastActiveIdx = -999;
      _scrollDir = 1;
      _exitingTopLine = null;
      _cachedClusterKey = null;
      _cachedClusters = const [];
    }
    _syncKineticTicker();
  }

  @override
  void dispose() {
    _lyricsClock.dispose();
    _flashController.dispose();
    super.dispose();
  }

  void _triggerScrollIfChanged({
    required String nextKey,
    required int activeIdx,
    required List<LyricLine> lines,
  }) {
    if (nextKey == _lastLyricKey) return;
    final prevIdx = _lastActiveIdx;
    _lastLyricKey = nextKey;
    _lastActiveIdx = activeIdx;

    if (prevIdx == -999 || activeIdx < 0) {
      _exitingTopLine = null;
      _flashController.value = 1.0;
      return;
    }

    _scrollDir = activeIdx >= prevIdx ? 1 : -1;
    LyricLine? exiting;
    if (_scrollDir > 0) {
      for (var i = activeIdx - 2; i >= 0; i--) {
        if (lines[i].text.trim().isNotEmpty && !lines[i].isInstrumental) {
          exiting = lines[i];
          break;
        }
      }
    }
    _exitingTopLine = exiting;

    if (!widget.playback.isPlaying || widget.reduceMotion) {
      _flashController.value = 1.0;
    } else {
      _flashController.forward(from: 0.0);
    }
  }

  List<KineticWordCluster> _getCachedWordClusters({
    required String cacheKey,
    required LyricLine line,
    required int nextLineStartMs,
  }) {
    if (_cachedClusterKey == (cacheKey, line)) return _cachedClusters;
    _cachedClusterKey = (cacheKey, line);
    _cachedClusters = buildKineticWordClusters(
      line,
      fallbackLineEndMs: nextLineStartMs,
    );
    return _cachedClusters;
  }

  Widget _buildRollingWhisperText(
    BuildContext context, {
    Key? key,
    required String text,
    required TextStyle baseStyle,
    required double opacity,
    required double scale,
  }) {
    return Transform.scale(
      scale: scale,
      alignment: Alignment.center,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Text(
          text,
          key: key,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: baseStyle.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lyricsDoc =
        ref.watch(activeTrackLyricsProvider(widget.track)).valueOrNull;
    final offsetMs = ref.watch(
      lyricsOffsetMapProvider.select((m) => m[widget.track.id] ?? 0),
    );
    final lines = widget.flashingLyricsEnabled && lyricsDoc != null
        ? lyricsDoc.syncedLines
        : const <LyricLine>[];
    _lyricsClock.configure(lines, offsetMs: offsetMs);

    return RepaintBoundary(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onOpenLyrics();
        },
        child: AnimatedBuilder(
          animation: _stageListenable,
          builder: (context, _) {
            final effectiveMs = _lyricsClock.positionMs + offsetMs;
            final activeIdx = _lyricsClock.lineIndex.value;
            final activeLine = activeIdx >= 0 ? lines[activeIdx] : null;
            LyricLine? pastLine;
            for (var i = activeIdx - 1; i >= 0; i--) {
              if (lines[i].text.trim().isNotEmpty && !lines[i].isInstrumental) {
                pastLine = lines[i];
                break;
              }
            }
            LyricLine? nextLine;
            if (activeIdx >= 0) {
              for (var i = activeIdx + 1; i < lines.length; i++) {
                if (lines[i].text.trim().isNotEmpty &&
                    !lines[i].isInstrumental) {
                  nextLine = lines[i];
                  break;
                }
              }
            } else if (lines.isNotEmpty) {
              for (final line in lines) {
                if (line.text.trim().isNotEmpty && !line.isInstrumental) {
                  nextLine = line;
                  break;
                }
              }
            }
            final nextLineStartMs = nextLine?.timestamp.inMilliseconds ??
                ((activeLine?.timestamp.inMilliseconds ?? effectiveMs.round()) +
                    4200);

            final lyricIdentity = activeLine != null
                ? '${widget.track.id}:$activeIdx:${activeLine.timestamp.inMilliseconds}'
                : '${widget.track.id}:none:${widget.flashingLyricsEnabled}';

            final shouldTickNow = widget.flashingLyricsEnabled &&
                activeLine != null &&
                lines.isNotEmpty;
            if (shouldTickNow != _hasActiveSyncedLine) {
              _hasActiveSyncedLine = shouldTickNow;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _syncKineticTicker();
              });
            }
            _triggerScrollIfChanged(
              nextKey: lyricIdentity,
              activeIdx: activeIdx,
              lines: lines,
            );

            final rawT = _flashController.value.clamp(0.0, 1.0);
            final easeT = Curves.easeOutCubic.transform(rawT);
            final baseStyle = context.text.titleMedium!.copyWith(
              color: Colors.white,
              fontSize: widget.compact ? 16.0 : 18.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.35,
              height: 1.22,
            );

            Widget activeBody;
            if (activeLine != null && activeLine.hasWords) {
              final clusters = _getCachedWordClusters(
                cacheKey: '$lyricIdentity:$nextLineStartMs',
                line: activeLine,
                nextLineStartMs: nextLineStartMs,
              );
              if (clusters.isNotEmpty) {
                activeBody = KineticWordSyncParagraph(
                  key: const Key('card_stack_lyric_word_sync'),
                  clusters: clusters,
                  clock: _lyricsClock,
                  textStyle: baseStyle,
                  ink: Colors.white,
                  accentColor: widget.accentColor,
                  reduceMotion: widget.reduceMotion,
                  compact: widget.compact,
                  alignment: WrapAlignment.center,
                  wordSpacing: 1.6,
                  singleLine: true,
                );
              } else {
                activeBody = SlidingLyric(
                  text: activeLine.text.trim(),
                  style: baseStyle,
                  clock: _lyricsClock,
                  reduceMotion: widget.reduceMotion,
                  accentColor: widget.accentColor,
                );
              }
            } else if (activeLine != null) {
              final lineStartMs = activeLine.timestamp.inMilliseconds;
              final lineEndMs =
                  activeLine.endTime?.inMilliseconds ?? nextLineStartMs;
              final lineDurMs = math.max(900, lineEndMs - lineStartMs);
              activeBody = SlidingLyric(
                text: activeLine.text.trim(),
                style: baseStyle,
                startMs: lineStartMs,
                durationMs: lineDurMs,
                clock: _lyricsClock,
                reduceMotion: widget.reduceMotion,
                accentColor: widget.accentColor,
              );
            } else {
              final isInstrumental =
                  widget.flashingLyricsEnabled && lines.isNotEmpty;
              final message = !widget.flashingLyricsEnabled
                  ? 'Quick lyrics paused'
                  : (isInstrumental
                        ? '· · · instrumental · · ·'
                        : 'Just the music · Feel every note');
              final icon = !widget.flashingLyricsEnabled
                  ? Icons.lyrics_outlined
                  : Icons.graphic_eq_rounded;

              activeBody = isInstrumental
                  ? Text(
                      message,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: baseStyle.copyWith(
                        color: Colors.white.withAlpha(168),
                        fontSize: widget.compact ? 14.0 : 15.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                      ),
                    )
                  : Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: widget.compact ? 12 : 14,
                        vertical: widget.compact ? 5.5 : 6.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Color.lerp(
                            Colors.white,
                            widget.accentColor,
                            0.45,
                          )!.withAlpha(56),
                          width: 0.75,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            icon,
                            size: widget.compact ? 13 : 14.5,
                            color: Color.lerp(
                              widget.accentColor,
                              Colors.white,
                              0.35,
                            )!,
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              message,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: baseStyle.copyWith(
                                color: Colors.white.withAlpha(205),
                                fontSize: widget.compact ? 12.2 : 13.2,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                final desiredStep = widget.compact ? 29.0 : 34.0;
                final maxAvailH = constraints.hasBoundedHeight
                    ? constraints.maxHeight
                    : desiredStep * 3.25;
                final stageH = math.min(
                  desiredStep * 3.25,
                  math.max(54.0, maxAvailH),
                );
                final rowStep = stageH / 3.25;
                final animT = widget.reduceMotion ? 1.0 : easeT;
                final slideY = (1.0 - animT) * rowStep * _scrollDir;
                final pastScale = 1.0 - 0.22 * animT;
                final presentScale = 0.78 + 0.22 * animT;
                final pastOpacity = 1.0 - 0.42 * animT;
                final presentOpacity = 0.58 + 0.42 * animT;
                final futureOpacity = 0.58 * animT;

                return SizedBox(
                  height: stageH,
                  width: constraints.maxWidth,
                  child: ClipRect(
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (bounds) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.14, 0.32, 0.68, 0.86, 1.0],
                        colors: [
                          Color(0x00FFFFFF),
                          Color(0x99FFFFFF),
                          Color(0xFFFFFFFF),
                          Color(0xFFFFFFFF),
                          Color(0x99FFFFFF),
                          Color(0x00FFFFFF),
                        ],
                      ).createShader(bounds),
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          if (!widget.reduceMotion &&
                              _exitingTopLine != null &&
                              _scrollDir > 0 &&
                              animT < 0.99)
                            Transform.translate(
                              offset: Offset(0, -rowStep * 2 + slideY),
                              child: _buildRollingWhisperText(
                                context,
                                text: _exitingTopLine!.text.trim(),
                                baseStyle: baseStyle,
                                opacity: (1.0 - animT) * 0.58,
                                scale: 0.78,
                              ),
                            ),
                          if (pastLine != null)
                            Transform.translate(
                              offset: Offset(
                                0,
                                -rowStep + (_scrollDir > 0 ? slideY : 0.0),
                              ),
                              child: _buildRollingWhisperText(
                                context,
                                key: const Key('card_stack_lyric_past'),
                                text: pastLine.text.trim(),
                                baseStyle: baseStyle,
                                opacity: _scrollDir > 0 ? pastOpacity : 0.58,
                                scale: _scrollDir > 0 ? pastScale : 0.78,
                              ),
                            ),
                          Transform.translate(
                            offset: Offset(
                              0,
                              activeLine != null ? slideY : 0.0,
                            ),
                            child: Transform.scale(
                              scale: activeLine != null && _scrollDir > 0
                                  ? presentScale
                                  : 1.0,
                              alignment: Alignment.center,
                              child: Opacity(
                                opacity: activeLine != null && _scrollDir > 0
                                    ? presentOpacity
                                    : 1.0,
                                child: activeBody,
                              ),
                            ),
                          ),
                          if (nextLine != null)
                            Transform.translate(
                              offset: Offset(
                                0,
                                rowStep + (activeLine != null ? slideY : 0.0),
                              ),
                              child: _buildRollingWhisperText(
                                context,
                                key: const Key('card_stack_lyric_future'),
                                text: nextLine.text.trim(),
                                baseStyle: baseStyle,
                                opacity:
                                    activeLine != null ? futureOpacity : 0.58,
                                scale: 0.78,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// =============================================================================
// Vinyl-Style Wavy Progress Scrubber + Transport + Dual Capsule + Dock + Up Next
// =============================================================================

/// Computes the exact concentric outer corner radius for a duration indicator
/// ring surrounding a shape-morphing Play/Pause button of size [innerSize].
///
/// - When [shapeMorph] is `0.0` (paused / circle): returns [ringHalf] (circle).
/// - When [shapeMorph] is `1.0` (playing / squircle): returns
///   `innerSize * 0.30 + (ringHalf - innerSize * 0.50)`, matching the inner
///   button's straight edge length and corner arc centers exactly.
double cardStackConcentricRingRadius({
  required double ringHalf,
  required double innerSize,
  required double shapeMorph,
}) {
  final innerHalf = innerSize * 0.5;
  final gap = math.max(0.0, ringHalf - innerHalf);
  final innerCorner = ui.lerpDouble(
        innerSize * 0.50,
        innerSize * 0.30,
        shapeMorph,
      ) ??
      innerHalf;
  return (innerCorner + gap).clamp(ringHalf * 0.32, ringHalf);
}

/// Samples a point and C1-continuous unit outward normal at clockwise
/// perimeter fraction [t] in `[0, 1]` starting at 12 o'clock on a centered
/// rounded square of half-extent [half] and corner radius [cornerRadius].
({Offset point, Offset normal}) cardStackSampleRoundedSquarePerimeter({
  required Offset center,
  required double half,
  required double cornerRadius,
  required double t,
}) {
  final r = cornerRadius.clamp(0.0, half);
  final s = math.max(0.0, half - r);
  final arcLen = math.pi * 0.5 * r;
  final totalLen = 8.0 * s + 4.0 * arcLen;
  if (totalLen <= 0.0001) {
    return (point: center, normal: const Offset(0, -1));
  }

  var d = t.clamp(0.0, 1.0) * totalLen;
  final cx = center.dx;
  final cy = center.dy;

  // 1. Top-right straight: (cx, cy - half) -> (cx + s, cy - half)
  if (d <= s) {
    return (point: Offset(cx + d, cy - half), normal: const Offset(0, -1));
  }
  d -= s;

  // 2. Top-right corner arc: -pi/2 -> 0
  if (d <= arcLen && r > 0.0001) {
    final a = -math.pi * 0.5 + (d / r);
    final n = Offset(math.cos(a), math.sin(a));
    return (
      point: Offset(cx + s + n.dx * r, cy - s + n.dy * r),
      normal: n,
    );
  }
  d -= arcLen;

  // 3. Right straight: (cx + half, cy - s) -> (cx + half, cy + s)
  if (d <= 2.0 * s) {
    return (point: Offset(cx + half, cy - s + d), normal: const Offset(1, 0));
  }
  d -= 2.0 * s;

  // 4. Bottom-right corner arc: 0 -> pi/2
  if (d <= arcLen && r > 0.0001) {
    final a = d / r;
    final n = Offset(math.cos(a), math.sin(a));
    return (
      point: Offset(cx + s + n.dx * r, cy + s + n.dy * r),
      normal: n,
    );
  }
  d -= arcLen;

  // 5. Bottom straight: (cx + s, cy + half) -> (cx - s, cy + half)
  if (d <= 2.0 * s) {
    return (point: Offset(cx + s - d, cy + half), normal: const Offset(0, 1));
  }
  d -= 2.0 * s;

  // 6. Bottom-left corner arc: pi/2 -> pi
  if (d <= arcLen && r > 0.0001) {
    final a = math.pi * 0.5 + (d / r);
    final n = Offset(math.cos(a), math.sin(a));
    return (
      point: Offset(cx - s + n.dx * r, cy + s + n.dy * r),
      normal: n,
    );
  }
  d -= arcLen;

  // 7. Left straight: (cx - half, cy + s) -> (cx - half, cy - s)
  if (d <= 2.0 * s) {
    return (point: Offset(cx - half, cy + s - d), normal: const Offset(-1, 0));
  }
  d -= 2.0 * s;

  // 8. Top-left corner arc: pi -> 3*pi/2
  if (d <= arcLen && r > 0.0001) {
    final a = math.pi + (d / r);
    final n = Offset(math.cos(a), math.sin(a));
    return (
      point: Offset(cx - s + n.dx * r, cy - s + n.dy * r),
      normal: n,
    );
  }
  d -= arcLen;

  // 9. Top-left straight: (cx - s, cy - half) -> (cx, cy - half)
  return (
    point: Offset(cx - s + d.clamp(0.0, s), cy - half),
    normal: const Offset(0, -1),
  );
}

class _CardStackCircularWavyPlayButton extends StatefulWidget {
  const _CardStackCircularWavyPlayButton({
    required this.track,
    required this.playback,
    required this.controller,
    required this.accentColor,
    required this.isPlaying,
    required this.waveAnimation,
    required this.formatClock,
    required this.compact,
    this.reduceMotion = false,
    super.key,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final Color accentColor;
  final bool isPlaying;
  final bool reduceMotion;
  final Animation<double> waveAnimation;
  final String Function(Duration) formatClock;
  final bool compact;

  @override
  State<_CardStackCircularWavyPlayButton> createState() =>
      _CardStackCircularWavyPlayButtonState();
}

class _CardStackCircularWavyPlayButtonState
    extends State<_CardStackCircularWavyPlayButton> {
  final _cache = _CardPaintCache();
  double? _dragFraction;

  @override
  void dispose() {
    _cache.dispose();
    super.dispose();
  }

  double? _angleFraction(Offset localPos, double size) {
    final center = Offset(size * 0.5, size * 0.5);
    final delta = localPos - center;
    if (delta.distance < size * 0.16) return null;
    var angle = math.atan2(delta.dy, delta.dx) + math.pi * 0.5;
    if (angle < 0) angle += math.pi * 2.0;
    return (angle / (math.pi * 2.0)).clamp(0.0, 1.0);
  }

  void _commitSeek() {
    final frac = _dragFraction;
    if (frac != null && widget.playback.duration > Duration.zero) {
      final targetMs =
          (widget.playback.duration.inMilliseconds * frac).round();
      unawaited(widget.controller.seek(Duration(milliseconds: targetMs)));
    }
    setState(() => _dragFraction = null);
  }

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final outerSize = widget.compact ? 74.0 : 88.0;
    final innerSize = isMinx
        ? (widget.compact ? 50.0 : 62.0)
        : (widget.compact ? 52.0 : 62.0);
    final isLive = widget.track.isLive;
    final total = widget.playback.duration;
    final neonAccent = HSLColor.fromColor(widget.accentColor)
        .withLightness(0.62)
        .toColor();
    final neonSoft = Color.lerp(neonAccent, Colors.white, 0.50)!;
    final minxPlayFill = isMinx
        ? MinxM3ePlayerPalette.playFill(
            context,
            accent: widget.accentColor,
            forceDark: true,
          )
        : widget.accentColor;

    return ValueListenableBuilder<Duration>(
      valueListenable: PlayerVisibility.positionOf(
        context,
        widget.controller.positionListenable,
      ),
      builder: (context, pos, _) {
        final durationMs = total.inMilliseconds;
        final rawFrac = (!isLive && durationMs > 0)
            ? (pos.inMilliseconds / durationMs).clamp(0.0, 1.0)
            : 0.0;
        final progress = isLive ? 1.0 : (_dragFraction ?? rawFrac);
        final isDragging = _dragFraction != null;
        final displayPos = isDragging && total > Duration.zero
            ? Duration(milliseconds: (durationMs * progress).round())
            : pos;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: outerSize,
              height: outerSize,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: isLive || durationMs <= 0
                    ? null
                    : (d) {
                        final frac =
                            _angleFraction(d.localPosition, outerSize);
                        if (frac != null) {
                          setState(() => _dragFraction = frac);
                        }
                      },
                onPanUpdate: isLive || durationMs <= 0
                    ? null
                    : (d) {
                        if (_dragFraction == null) return;
                        final frac =
                            _angleFraction(d.localPosition, outerSize);
                        if (frac != null) {
                          setState(() => _dragFraction = frac);
                        }
                      },
                onPanEnd: isLive || durationMs <= 0
                    ? null
                    : (_) => _commitSeek(),
                onPanCancel: () => setState(() => _dragFraction = null),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              end: isMinx && widget.playback.isPlaying
                                  ? 1.0
                                  : 0.0,
                            ),
                            duration: !isMinx || widget.reduceMotion
                                ? Duration.zero
                                : MinxM3ePlayerMotion.morph,
                            curve: MinxM3ePlayerMotion.expressiveSpring,
                            builder: (context, shapeMorph, _) {
                                  return CustomPaint(
                                    key: const Key('card_stack_wave_paint'),
                                    painter: _CardStackCircularWavyPainter(
                                      progress: progress,
                                      cache: _cache,
                                      wave: widget.waveAnimation,
                                      isPlaying: widget.isPlaying,
                                      isDragging: isDragging,
                                      isLive: isLive,
                                      neonAccent: isMinx
                                          ? minxPlayFill
                                          : neonAccent,
                                      neonSoft: neonSoft,
                                      isMinx: isMinx,
                                      shapeMorph: shapeMorph,
                                      innerSize: innerSize,
                                    ),
                                  );
                            },
                          ),
                        ),
                      ),
                    ),
                    if (isMinx)
                      MinxM3eExpressivePlayButton(
                        key: const Key('card_stack_play_pause_button'),
                        isPlaying: widget.playback.isPlaying,
                        isBuffering: widget.playback.isBuffering,
                        width: innerSize,
                        height: innerSize,
                        iconSize: widget.compact ? 25 : 29,
                        fillColor: minxPlayFill,
                        iconColor: MinxM3ePlayerPalette.playIcon(
                          context,
                          fillColor: minxPlayFill,
                          forceDark: true,
                        ),
                        borderColor: Colors.white.withAlpha(
                          isDragging ? 115 : 58,
                        ),
                        forceDark: true,
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          widget.controller.togglePlayPause();
                        },
                      )
                    else
                      Semantics(
                      button: true,
                      label: widget.playback.isPlaying ? 'Pause' : 'Play',
                      child: JiggTapRegion(
                        child: GestureDetector(
                          key: const Key('card_stack_play_pause_button'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.mediumImpact();
                            widget.controller.togglePlayPause();
                          },
                          child: Container(
                            width: innerSize,
                            height: innerSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  widget.accentColor.withAlpha(115),
                                  widget.accentColor.withAlpha(44),
                                ],
                              ),
                              border: Border.all(
                                color: Colors.white.withAlpha(46),
                                width: 0.9,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: widget.accentColor.withAlpha(
                                    isDragging ? 150 : 95,
                                  ),
                                  blurRadius: isDragging ? 24 : 18,
                                  spreadRadius: isDragging ? 1.5 : 0.5,
                                ),
                              ],
                            ),
                            child: Center(
                              child: widget.playback.isBuffering
                                  ? SizedBox(
                                      width: widget.compact ? 20 : 22,
                                      height: widget.compact ? 20 : 22,
                                      child: const CircularProgressIndicator(
                                        strokeWidth: 2.3,
                                        color: Colors.white,
                                      ),
                                    )
                                  : VinylPlayerSvgIcon(
                                      widget.playback.isPlaying
                                          ? VinylPlayerGlyph.pause
                                          : VinylPlayerGlyph.play,
                                      size: widget.compact ? 22 : 26,
                                      color: Colors.white,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: isMinx ? 4 : 3),
            if (isMinx)
              SkiftLiquidGlassSurface(
                padding: EdgeInsets.symmetric(
                  horizontal: isDragging || isLive ? 8 : 7,
                  vertical: 2.2,
                ),
                borderRadius: BorderRadius.circular(999),
                forceDark: true,
                accentTint: (isDragging || isLive) ? widget.accentColor : null,
                borderColor: isDragging ? neonSoft.withAlpha(165) : null,
                showShadow: false,
                child: isLive
                    ? Text(
                        'LIVE',
                        style: SkiftTheme.mono(
                          color: neonSoft,
                          size: widget.compact ? 9.2 : 9.8,
                          weight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ).copyWith(shadows: kSkiftLiquidGlassTextShadows),
                      )
                    : Consumer(
                        builder: (context, ref, _) {
                          final showTotal = ref.watch(
                            appSettingsProvider.select(
                              (s) => s.playerShowTotalDuration,
                            ),
                          );
                          final remSec = (total.inSeconds -
                                  displayPos.inSeconds)
                              .clamp(0, 35999);
                          final rightTime = showTotal
                              ? widget.formatClock(total)
                              : '-${widget.formatClock(Duration(seconds: remSec))}';
                          return GestureDetector(
                            key: const Key('card_stack_duration_toggle'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(appSettingsProvider.notifier)
                                  .togglePlayerShowTotalDuration();
                            },
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: widget.formatClock(displayPos),
                                    style: SkiftTheme.mono(
                                      color: isDragging
                                          ? neonSoft
                                          : Colors.white,
                                      size: widget.compact ? 9.2 : 10.0,
                                      weight: FontWeight.w700,
                                      letterSpacing: 0.35,
                                    ).copyWith(
                                      shadows: kSkiftLiquidGlassTextShadows,
                                    ),
                                  ),
                                  TextSpan(
                                    text: ' / $rightTime',
                                    style: SkiftTheme.mono(
                                      color: Colors.white.withAlpha(196),
                                      size: widget.compact ? 9.2 : 10.0,
                                      weight: FontWeight.w600,
                                      letterSpacing: 0.35,
                                    ).copyWith(
                                      shadows: kSkiftLiquidGlassTextShadows,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              )
            else
              Consumer(
                builder: (context, ref, _) {
                  final showTotal = ref.watch(
                    appSettingsProvider.select(
                      (s) => s.playerShowTotalDuration,
                    ),
                  );
                  final remSec =
                      (total.inSeconds - displayPos.inSeconds).clamp(0, 35999);
                  final rightTime = showTotal
                      ? widget.formatClock(total)
                      : '-${widget.formatClock(Duration(seconds: remSec))}';
                  return GestureDetector(
                    key: const Key('card_stack_duration_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: isLive
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(appSettingsProvider.notifier)
                                .togglePlayerShowTotalDuration();
                          },
                    child: Text(
                      isLive
                          ? 'LIVE'
                          : '${widget.formatClock(displayPos)} / $rightTime',
                      style: SkiftTheme.mono(
                        color: Colors.white.withAlpha(isDragging ? 235 : 172),
                        size: widget.compact ? 9.5 : 10.2,
                        weight: FontWeight.w600,
                        letterSpacing: 0.4,
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

/// The perimeter, normals and taper are fixed between position samples.
/// Split sin(angle - phase) so only one sine/cosine pair changes per paint.
class _ContourSamples {
  // Up to 180 intervals, plus the exact end point.
  final _points = Float64List(181 * 6);
  (Offset, double, double?, double, bool)? _key;
  int _count = 0;
  Offset endNormal = const Offset(0, -1);

  void prepare(
    Offset center,
    double radius,
    double sweep, {
    double? corner,
    bool closed = false,
  }) {
    final key = (center, radius, corner, sweep, closed);
    if (_key == key) return;
    _key = key;
    final circle = corner == null;
    final steps = circle
        ? math.max(16, (sweep * 28).ceil())
        : math.max(24, (sweep * 180).ceil());
    final taper = math.min(circle ? 0.45 : 0.07, sweep * 0.35);
    var k = 0;
    for (var i = 0; i <= steps; i++) {
      final t = sweep * (i / steps);
      final double x, y, nx, ny, angle;
      if (circle) {
        final theta = -math.pi * 0.5 + t;
        nx = math.cos(theta);
        ny = math.sin(theta);
        x = center.dx + radius * nx;
        y = center.dy + radius * ny;
        angle = t * 14.0;
      } else {
        final sample = cardStackSampleRoundedSquarePerimeter(
          center: center, half: radius, cornerRadius: corner, t: t,
        );
        x = sample.point.dx;
        y = sample.point.dy;
        nx = sample.normal.dx;
        ny = sample.normal.dy;
        angle = t * 12.0 * math.pi * 2.0;
      }
      final u = closed ? 1.0 : (math.min(t, sweep - t) / taper).clamp(0.0, 1.0);
      final envelope = u * u * (3.0 - 2.0 * u);
      _points[k++] = x;
      _points[k++] = y;
      _points[k++] = nx;
      _points[k++] = ny;
      _points[k++] = math.sin(angle) * envelope;
      _points[k++] = math.cos(angle) * envelope;
    }
    _count = k;
    endNormal = Offset(_points[k - 4], _points[k - 3]);
  }

  Offset trace(Path path, double phase, double amplitude) {
    path.reset();
    final sin = math.sin(phase) * amplitude;
    final cos = math.cos(phase) * amplitude;
    var x = 0.0, y = 0.0;
    for (var k = 0; k < _count; k += 6) {
      final shift = _points[k + 4] * cos - _points[k + 5] * sin;
      x = _points[k] + _points[k + 2] * shift;
      y = _points[k + 1] + _points[k + 3] * shift;
      if (k == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return Offset(x, y);
  }
}

class _CardStackCircularWavyPainter extends CustomPainter {
  _CardStackCircularWavyPainter({
    required this.progress,
    required this.cache,
    required this.wave,
    required this.isPlaying,
    required this.isDragging,
    required this.isLive,
    required this.neonAccent,
    required this.neonSoft,
    this.isMinx = false,
    this.shapeMorph = 0.0,
    this.innerSize = 0.0,
  }) : super(repaint: wave);

  final double progress;
  final _CardPaintCache cache;
  final Animation<double> wave;
  double get wavePhase => wave.value;
  final bool isPlaying;
  final bool isDragging;
  final bool isLive;
  final Color neonAccent;
  final Color neonSoft;
  final bool isMinx;
  final double shapeMorph;
  final double innerSize;

  final Paint _railPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  final Paint _auraPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  final Paint _wavePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  final Paint _dotPaint = Paint()
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;
  final Path _wavePath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final baseR = math.min(size.width, size.height) * 0.5 - (isMinx ? 5.2 : 5.5);

    if (isMinx) {
      _paintMinxConcentricContour(canvas, center, baseR);
      return;
    }

    _railPaint
      ..color = Colors.white.withAlpha(38)
      ..strokeWidth = 2.4;
    canvas.drawCircle(center, baseR, _railPaint);

    final sweepAngle = (progress.clamp(0.0, 1.0)) * math.pi * 2.0;
    if (sweepAngle <= 0.015) return;

    const startAngle = -math.pi * 0.5;
    final phase = isPlaying ? (wavePhase * math.pi * 2.0) : 0.0;
    final baseAmp = isDragging ? 1.9 : (isPlaying ? 2.5 : 1.4);
    cache.contour.prepare(center, baseR, sweepAngle);
    final endPoint = cache.contour.trace(_wavePath, phase, baseAmp);

    final rect = Rect.fromCircle(center: center, radius: baseR + 4.0);
    _auraPaint
      ..color = neonAccent.withAlpha(isDragging ? 92 : 60)
      ..strokeWidth = isDragging ? 7.0 : 5.4;
    canvas.drawPath(_wavePath, _auraPaint);

    final paint = cache.get(0, (rect, neonAccent, neonSoft), () => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0.0,
        endAngle: math.pi * 2.0,
        colors: [neonAccent, neonSoft, neonAccent],
        transform: const GradientRotation(startAngle),
      ).createShader(rect),
    );
    paint.strokeWidth = isDragging ? 3.2 : 2.6;
    canvas.drawPath(_wavePath, paint);

    if (!isLive && progress > 0.005) {
      final dotR = isDragging ? 4.4 : 3.2;
      _dotPaint.color = neonAccent.withAlpha(110);
      canvas.drawCircle(endPoint, dotR + 2.8, _dotPaint);
      _dotPaint.color = Colors.white;
      canvas.drawCircle(endPoint, dotR, _dotPaint);
    }
  }

  void _paintMinxConcentricContour(
    Canvas canvas,
    Offset center,
    double baseR,
  ) {
    final outerCornerR = cardStackConcentricRingRadius(
      ringHalf: baseR,
      innerSize: innerSize > 0 ? innerSize : baseR * 1.55,
      shapeMorph: shapeMorph,
    );
    final railRect = Rect.fromCenter(
      center: center,
      width: baseR * 2.0,
      height: baseR * 2.0,
    );
    final railRRect = RRect.fromRectAndRadius(
      railRect,
      Radius.circular(outerCornerR),
    );

    // Clean M3E tonal track hugging the morphing Play/Pause contour
    // (same visual language as MinxM3eWavyScrubber).
    _railPaint
      ..color = Color.lerp(Colors.white, neonAccent, 0.25)!
          .withAlpha(isDragging ? 72 : 54)
      ..strokeWidth = MinxM3eWavyStyle.inactiveTrackHeight;
    canvas.drawRRect(railRRect, _railPaint);

    final clampedProgress = progress.clamp(0.0, 1.0);
    if (clampedProgress <= 0.0024) return;

    final phase = isPlaying ? (wavePhase * math.pi * 2.0) : 0.0;
    // Keeps the M3E wavy contour visible even when paused (only phase pauses).
    final baseAmp = isDragging
        ? MinxM3eWavyStyle.waveAmplitude * MinxM3eWavyStyle.dragAmplitudeScale
        : MinxM3eWavyStyle.waveAmplitude * 0.72;
    cache.contour.prepare(
      center,
      baseR,
      clampedProgress,
      corner: outerCornerR,
      closed: isLive || clampedProgress >= 0.999,
    );
    final endPoint = cache.contour.trace(_wavePath, phase, baseAmp);
    final endNormal = cache.contour.endNormal;

    // Crisp solid M3E wave stroke (no neon blur/gradient clash).
    _wavePaint
      ..shader = null
      ..color = neonAccent
      ..strokeWidth = isDragging
          ? MinxM3eWavyStyle.dragStrokeWidth
          : MinxM3eWavyStyle.activeStrokeWidth;
    canvas.drawPath(_wavePath, _wavePaint);

    // Crisp M3E perpendicular pill bar handle at the progress junction.
    if (!isLive && clampedProgress > 0.005) {
      final barW = isDragging ? 3.4 : 3.6;
      final barH = isDragging ? 13.0 : 10.5;
      final normalAngle = math.atan2(endNormal.dy, endNormal.dx) + math.pi * 0.5;
      final barRect = Rect.fromCenter(
        center: Offset.zero,
        width: barW,
        height: barH,
      );
      canvas.save();
      canvas.translate(endPoint.dx, endPoint.dy);
      canvas.rotate(normalAngle);
      if (isDragging) {
        _dotPaint.color = neonAccent.withAlpha(46);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            barRect.inflate(2.4),
            const Radius.circular(999),
          ),
          _dotPaint,
        );
      }
      _dotPaint.color = neonAccent;
      canvas.drawRRect(
        RRect.fromRectAndRadius(barRect, const Radius.circular(999)),
        _dotPaint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _CardStackCircularWavyPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.wave != wave ||
      oldDelegate.isPlaying != isPlaying ||
      oldDelegate.isDragging != isDragging ||
      oldDelegate.isLive != isLive ||
      oldDelegate.neonAccent != neonAccent ||
      oldDelegate.neonSoft != neonSoft ||
      oldDelegate.isMinx != isMinx ||
      oldDelegate.shapeMorph != shapeMorph ||
      oldDelegate.innerSize != innerSize;
}

class _CardStackTransportRow extends StatelessWidget {
  const _CardStackTransportRow({
    required this.track,
    required this.playback,
    required this.controller,
    required this.accentColor,
    required this.isPlaying,
    required this.waveAnimation,
    required this.formatClock,
    required this.compact,
    this.reduceMotion = false,
    super.key,
  });

  final MediaTrack track;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final Color accentColor;
  final bool isPlaying;
  final bool reduceMotion;
  final Animation<double> waveAnimation;
  final String Function(Duration) formatClock;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final repeatActive = playback.repeatMode != PlaybackRepeatMode.off;

    if (isMinx) {
      final repeatBadge = switch (playback.repeatMode) {
        PlaybackRepeatMode.off => null,
        PlaybackRepeatMode.all => 'ALL',
        PlaybackRepeatMode.one => '1',
      };
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          MinxM3eTonalIconButton(
            size: compact ? 38 : 42,
            iconSize: compact ? 18 : 20,
            icon: Icons.shuffle_rounded,
            active: playback.isShuffled,
            accent: accentColor,
            semanticLabel: 'Toggle shuffle',
            forceDark: true,
            liquidGlass: true,
            onTap: controller.toggleShuffle,
          ),
          MinxM3eExpressiveSkipButton(
            width: compact ? 48 : 56,
            height: compact ? 42 : 48,
            iconSize: compact ? 23 : 26,
            icon: Icons.skip_previous_rounded,
            accent: accentColor,
            semanticLabel: 'Previous track',
            forceDark: true,
            liquidGlass: true,
            onTap: () {
              HapticFeedback.mediumImpact();
              unawaited(controller.skipPrevious());
            },
          ),
          _CardStackCircularWavyPlayButton(
            key: const Key('card_stack_wavy_scrubber'),
            track: track,
            playback: playback,
            controller: controller,
            accentColor: accentColor,
            isPlaying: isPlaying,
            reduceMotion: reduceMotion,
            waveAnimation: waveAnimation,
            formatClock: formatClock,
            compact: compact,
          ),
          MinxM3eExpressiveSkipButton(
            width: compact ? 48 : 56,
            height: compact ? 42 : 48,
            iconSize: compact ? 23 : 26,
            icon: Icons.skip_next_rounded,
            accent: accentColor,
            semanticLabel: 'Next track',
            forceDark: true,
            liquidGlass: true,
            onTap: () {
              HapticFeedback.mediumImpact();
              unawaited(controller.skipNext());
            },
          ),
          MinxM3eTonalIconButton(
            size: compact ? 38 : 42,
            iconSize: compact ? 18 : 20,
            icon: playback.repeatMode == PlaybackRepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            active: repeatActive,
            accent: accentColor,
            badge: repeatBadge,
            badgeIsOne: playback.repeatMode == PlaybackRepeatMode.one,
            semanticLabel: 'Cycle repeat mode',
            forceDark: true,
            liquidGlass: true,
            onTap: controller.cycleRepeatMode,
          ),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _TransportGlyphButton(
          glyph: VinylPlayerGlyph.shuffle,
          semanticLabel: 'Toggle shuffle',
          active: playback.isShuffled,
          accent: accentColor,
          size: compact ? 18 : 20,
          onTap: () {
            HapticFeedback.selectionClick();
            controller.toggleShuffle();
          },
        ),
        _TransportGlyphButton(
          glyph: VinylPlayerGlyph.skipPrevious,
          semanticLabel: 'Previous track',
          accent: accentColor,
          size: compact ? 22 : 24,
          onTap: () {
            HapticFeedback.mediumImpact();
            unawaited(controller.skipPrevious());
          },
        ),
        _CardStackCircularWavyPlayButton(
          key: const Key('card_stack_wavy_scrubber'),
          track: track,
          playback: playback,
          controller: controller,
          accentColor: accentColor,
          isPlaying: isPlaying,
          reduceMotion: reduceMotion,
          waveAnimation: waveAnimation,
          formatClock: formatClock,
          compact: compact,
        ),
        _TransportGlyphButton(
          glyph: VinylPlayerGlyph.skipNext,
          semanticLabel: 'Next track',
          accent: accentColor,
          size: compact ? 22 : 24,
          onTap: () {
            HapticFeedback.mediumImpact();
            unawaited(controller.skipNext());
          },
        ),
        _TransportGlyphButton(
          glyph: playback.repeatMode == PlaybackRepeatMode.one
              ? VinylPlayerGlyph.repeatOne
              : VinylPlayerGlyph.repeat,
          semanticLabel: 'Cycle repeat mode',
          active: repeatActive,
          accent: accentColor,
          size: compact ? 18 : 20,
          onTap: () {
            HapticFeedback.selectionClick();
            controller.cycleRepeatMode();
          },
        ),
      ],
    );
  }
}

class _TransportGlyphButton extends StatelessWidget {
  const _TransportGlyphButton({
    required this.glyph,
    required this.semanticLabel,
    required this.accent,
    required this.size,
    required this.onTap,
    this.active = false,
  });

  final VinylPlayerGlyph glyph;
  final String semanticLabel;
  final Color accent;
  final double size;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isMinxM3e) {
      final isSkip = glyph == VinylPlayerGlyph.skipPrevious ||
          glyph == VinylPlayerGlyph.skipNext;
      return RepaintBoundary(
        child: MinxM3eSpringTap(
          semanticLabel: semanticLabel,
          pressedScale: 0.90,
          onTap: onTap,
          child: AnimatedContainer(
            duration: MinxM3ePlayerMotion.fast,
            curve: MinxM3ePlayerMotion.emphasizedDecelerate,
            width: isSkip ? 54 : 40,
            height: isSkip ? 46 : 40,
            decoration: BoxDecoration(
              color: active
                  ? accent.withAlpha(46)
                  : Colors.white.withAlpha(isSkip ? 24 : 14),
              borderRadius: BorderRadius.circular(
                isSkip ? 999 : (active ? 14 : 20),
              ),
              border: Border.all(
                color: active
                    ? accent.withAlpha(140)
                    : Colors.white.withAlpha(isSkip ? 38 : 24),
                width: 0.8,
              ),
            ),
            child: Center(
              child: VinylPlayerSvgIcon(
                glyph,
                size: size,
                color: active ? accent : Colors.white.withAlpha(236),
                animateOnTap: false,
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: VinylPlayerSvgIcon(
            glyph,
            size: size,
            color: active ? accent : Colors.white.withAlpha(230),
            animateOnTap: false,
          ),
        ),
      ),
    );
  }
}

class _CardStackPalettePicker extends StatefulWidget {
  const _CardStackPalettePicker({
    required this.candidates,
    required this.selectedIndex,
    required this.compact,
    required this.onSelect,
    super.key,
  });

  final List<CoverAtmosphere> candidates;
  final int selectedIndex;
  final bool compact;
  final ValueChanged<int> onSelect;

  @override
  State<_CardStackPalettePicker> createState() =>
      _CardStackPalettePickerState();
}

class _CardStackPalettePickerState extends State<_CardStackPalettePicker> {
  bool _expanded = false;

  Color _swatchColor(CoverAtmosphere atm) {
    final hsl = HSLColor.fromColor(atm.glowColor);
    if (hsl.saturation < 0.08) {
      return HSLColor.fromAHSL(1.0, hsl.hue, 0.12, 0.72).toColor();
    }
    return HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      (0.60 + hsl.saturation * 0.28).clamp(0.62, 0.92),
      0.58,
    ).toColor();
  }

  Widget _buildGlassOrb(Color color, {required double size, bool ring = false}) {
    final lightSpot = Color.lerp(color, Colors.white, 0.56)!;
    final coreDark = Color.lerp(color, Colors.black, 0.24)!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.32, -0.36),
          radius: 0.95,
          colors: [lightSpot, color, coreDark],
          stops: const [0.0, 0.48, 1.0],
        ),
        border: Border.all(
          color: ring ? Colors.white.withAlpha(235) : Colors.black.withAlpha(110),
          width: ring ? 1.1 : 0.85,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(78),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      child: Align(
        alignment: const Alignment(-0.35, -0.38),
        child: Container(
          width: size * 0.28,
          height: size * 0.18,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            color: Colors.white.withAlpha(175),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final safeIdx = widget.selectedIndex.clamp(0, widget.candidates.length - 1);
    final activeColor = _swatchColor(widget.candidates[safeIdx]);
    final orbSize = widget.compact ? 18.0 : 21.0;
    final stackCount = math.min(widget.candidates.length, 4);

    // Order stacked peeks with active color in front on the left.
    final peekColors = <Color>[
      for (var i = 0; i < widget.candidates.length; i++)
        if (i != safeIdx) _swatchColor(widget.candidates[i]),
    ];

    return SkiftLiquidGlassSurface(
      borderRadius: BorderRadius.circular(999),
      forceDark: true,
      accentTint: activeColor,
      borderColor: Color.lerp(Colors.white, activeColor, 0.35)!
          .withAlpha(_expanded ? 112 : 76),
      compactShadow: true,
      extraShadows: [
        BoxShadow(
          color: activeColor.withAlpha(_expanded ? 58 : 34),
          blurRadius: 14,
        ),
      ],
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: _expanded ? (widget.compact ? 7 : 8.5) : 6,
          vertical: widget.compact ? 4.5 : 5.5,
        ),
        child: AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.centerLeft,
            child: _expanded
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < widget.candidates.length; i++) ...[
                        if (i > 0) SizedBox(width: widget.compact ? 6 : 7.5),
                        Semantics(
                          button: true,
                          selected: i == safeIdx,
                          label: 'Cover palette color ${i + 1}',
                          child: GestureDetector(
                            key: Key('card_stack_palette_swatch_$i'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              widget.onSelect(i);
                              setState(() => _expanded = false);
                            },
                            child: Builder(
                              builder: (context) {
                                final selected = i == safeIdx;
                                final swatch = _swatchColor(
                                  widget.candidates[i],
                                );
                                return AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  width: selected ? orbSize + 5 : orbSize,
                                  height: selected ? orbSize + 5 : orbSize,
                                  padding: EdgeInsets.all(selected ? 2.2 : 0.0),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: selected
                                          ? Colors.white.withAlpha(245)
                                          : Colors.transparent,
                                      width: selected ? 1.5 : 0.0,
                                    ),
                                    boxShadow: selected
                                        ? [
                                            BoxShadow(
                                              color: swatch.withAlpha(145),
                                              blurRadius: 9,
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: _buildGlassOrb(
                                    swatch,
                                    size: selected ? orbSize - 1 : orbSize,
                                    ring: false,
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                      SizedBox(width: widget.compact ? 4 : 6),
                      MinxM3eSpringTap(
                        semanticLabel: 'Collapse palette picker',
                        pressedScale: 0.88,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _expanded = false);
                        },
                        child: Container(
                          width: widget.compact ? 18 : 20,
                          height: widget.compact ? 18 : 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withAlpha(26),
                          ),
                          child: Icon(
                            Icons.chevron_left_rounded,
                            size: widget.compact ? 13 : 14,
                            color: Colors.white.withAlpha(220),
                          ),
                        ),
                      ),
                    ],
                  )
                : MinxM3eSpringTap(
                    key: const Key('card_stack_palette_toggle'),
                    semanticLabel: 'Open cover color palette picker',
                    pressedScale: 0.93,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _expanded = true);
                    },
                    child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: orbSize +
                                (stackCount - 1) * (orbSize * 0.44),
                            height: orbSize + 2,
                            child: Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.centerLeft,
                              children: [
                                for (var i = stackCount - 1; i >= 1; i--)
                                  Positioned(
                                    left: i * (orbSize * 0.44),
                                    child: _buildGlassOrb(
                                      peekColors[
                                          (i - 1) % peekColors.length],
                                      size: orbSize - 1.5,
                                    ),
                                  ),
                                Positioned(
                                  left: 0,
                                  child: _buildGlassOrb(
                                    activeColor,
                                    size: orbSize + 1,
                                    ring: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.unfold_more_rounded,
                            size: widget.compact ? 12.5 : 14,
                            color: Colors.white.withAlpha(195),
                          ),
                        ],
                      ),
                  ),
          ),
        ),
      );
  }
}

class _CardStackFeatureDock extends StatelessWidget {
  const _CardStackFeatureDock({
    required this.playback,
    required this.audioTelemetry,
    required this.fxActive,
    required this.hiResOrLossless,
    required this.accentColor,
    required this.compact,
    required this.onOpenQueue,
    required this.onOpenLyrics,
    required this.onOpenFx,
    required this.onOpenQuality,
    super.key,
  });

  final PlaybackState playback;
  final AudioEngineTelemetry audioTelemetry;
  final bool fxActive;
  final bool hiResOrLossless;
  final Color accentColor;
  final bool compact;
  final VoidCallback onOpenQueue;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenFx;
  final VoidCallback onOpenQuality;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final queueLen = playback.queue.length;
    if (isMinx) {
      final divider = Container(
        width: 0.65,
        height: compact ? 22 : 26,
        color: SkiftLiquidGlassTokens.innerDivider(isDark: true),
      );
      return SkiftLiquidGlassSurface(
        padding: const EdgeInsets.all(3.5),
        borderRadius: BorderRadius.circular(20),
        forceDark: true,
        compactShadow: true,
        child: Row(
          children: [
            Expanded(
              child: _DockItem(
                glyph: VinylPlayerGlyph.queue,
                label: 'Queue',
                badgeText: queueLen > 0 ? '$queueLen' : null,
                accentColor: accentColor,
                compact: compact,
                connectedPos: MinxM3eConnectedPos.first,
                onTap: onOpenQueue,
              ),
            ),
            divider,
            Expanded(
              child: _DockItem(
                glyph: VinylPlayerGlyph.lyrics,
                label: 'Lyrics',
                accentColor: accentColor,
                compact: compact,
                connectedPos: MinxM3eConnectedPos.middle,
                onTap: onOpenLyrics,
              ),
            ),
            divider,
            Expanded(
              child: _DockItem(
                glyph: VinylPlayerGlyph.soundFx,
                label: 'FX Lab',
                active: fxActive,
                accentColor: accentColor,
                compact: compact,
                connectedPos: MinxM3eConnectedPos.middle,
                onTap: onOpenFx,
              ),
            ),
            divider,
            Expanded(
              child: _DockItem(
                glyph: VinylPlayerGlyph.streams,
                label: 'Quality',
                active: hiResOrLossless,
                accentColor: accentColor,
                compact: compact,
                connectedPos: MinxM3eConnectedPos.last,
                onTap: onOpenQuality,
              ),
            ),
          ],
        ),
      );
    }

    return SkiftLiquidGlassSurface(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      borderRadius: BorderRadius.circular(18),
      forceDark: true,
      compactShadow: true,
      child: Row(
        children: [
          Expanded(
            child: _DockItem(
              glyph: VinylPlayerGlyph.queue,
              label: 'Queue',
              badgeText: queueLen > 0 ? '$queueLen' : null,
              accentColor: accentColor,
              compact: compact,
              onTap: onOpenQueue,
            ),
          ),
          Expanded(
            child: _DockItem(
              glyph: VinylPlayerGlyph.lyrics,
              label: 'Lyrics',
              accentColor: accentColor,
              compact: compact,
              onTap: onOpenLyrics,
            ),
          ),
          Expanded(
            child: _DockItem(
              glyph: VinylPlayerGlyph.soundFx,
              label: 'FX Lab',
              active: fxActive,
              accentColor: accentColor,
              compact: compact,
              onTap: onOpenFx,
            ),
          ),
          Expanded(
            child: _DockItem(
              glyph: VinylPlayerGlyph.streams,
              label: 'Quality',
              active: hiResOrLossless,
              accentColor: accentColor,
              compact: compact,
              onTap: onOpenQuality,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardStackVolumeSlider extends ConsumerStatefulWidget {
  const _CardStackVolumeSlider({
    required this.accentColor,
    required this.compact,
    super.key,
  });

  final Color accentColor;
  final bool compact;

  @override
  ConsumerState<_CardStackVolumeSlider> createState() =>
      _CardStackVolumeSliderState();
}

class _CardStackVolumeSliderState
    extends ConsumerState<_CardStackVolumeSlider> {
  double? _draggingVolume;
  double _volumeBeforeMute = 0.72;

  void _setVolume(double value) {
    final clamped = value.clamp(0.0, 1.0);
    unawaited(ref.read(audioControllerProvider.notifier).setPlayerVolume(clamped));
  }

  void _toggleMute(double currentVolume) {
    HapticFeedback.selectionClick();
    if (currentVolume > 0.02) {
      _volumeBeforeMute = currentVolume;
      _setVolume(0.0);
    } else {
      _setVolume(_volumeBeforeMute.clamp(0.15, 1.0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final volume = ref.watch(
      audioControllerProvider.select((s) => s.playerVolume),
    );
    final effective = (_draggingVolume ?? volume).clamp(0.0, 1.0);
    final isDragging = _draggingVolume != null;
    final fillColor = Color.lerp(
      Colors.white.withAlpha(220),
      widget.accentColor,
      isDragging ? 0.55 : 0.30,
    )!;
    final isMinx = context.tokens.isMinxM3e;
    final iconSize = widget.compact ? 16.0 : 18.0;

    return Row(
      children: [
        if (isMinx)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: MinxM3eTonalIconButton(
              key: const Key('card_stack_volume_mute_button'),
              size: widget.compact ? 26 : 30,
              iconSize: widget.compact ? 15 : 16.5,
              icon: effective <= 0.01
                  ? Icons.volume_off_rounded
                  : (effective < 0.45
                      ? Icons.volume_mute_rounded
                      : Icons.volume_down_rounded),
              active: effective <= 0.01,
              accent: widget.accentColor,
              semanticLabel:
                  effective <= 0.01 ? 'Unmute volume' : 'Mute volume',
              forceDark: true,
              liquidGlass: true,
              onTap: () => _toggleMute(effective),
            ),
          )
        else
          Semantics(
            button: true,
            label: effective <= 0.01 ? 'Unmute volume' : 'Mute volume',
            child: GestureDetector(
              key: const Key('card_stack_volume_mute_button'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _toggleMute(effective),
              child: Padding(
                padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                child: Icon(
                  effective <= 0.01
                      ? Icons.volume_off_rounded
                      : (effective < 0.45
                          ? Icons.volume_mute_rounded
                          : Icons.volume_down_rounded),
                  size: iconSize,
                  color: effective <= 0.01
                      ? widget.accentColor
                      : Colors.white.withAlpha(175),
                ),
              ),
            ),
          ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: isDragging ? 6.5 : 4.2,
              activeTrackColor: fillColor,
              inactiveTrackColor: Colors.white.withAlpha(42),
              thumbColor: Colors.white,
              overlayColor: widget.accentColor.withAlpha(28),
              trackShape: const RoundedRectSliderTrackShape(),
              thumbShape: _VerticalLineSliderThumbShape(
                width: isDragging ? 4.4 : 3.4,
                height: isDragging ? 19.0 : 15.0,
                glowColor: widget.accentColor.withAlpha(isDragging ? 120 : 64),
              ),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              key: const Key('card_stack_volume_input'),
              value: effective,
              onChanged: (v) {
                setState(() => _draggingVolume = v);
                _setVolume(v);
              },
              onChangeEnd: (_) {
                setState(() => _draggingVolume = null);
              },
            ),
          ),
        ),
        if (isMinx)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: MinxM3eTonalIconButton(
              size: widget.compact ? 26 : 30,
              iconSize: widget.compact ? 15 : 16.5,
              icon: Icons.volume_up_rounded,
              active: false,
              accent: widget.accentColor,
              semanticLabel: 'Increase volume',
              forceDark: true,
              liquidGlass: true,
              onTap: () => _setVolume(effective + 0.1),
            ),
          )
        else
          Semantics(
            button: true,
            label: 'Increase volume',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                _setVolume(effective + 0.1);
              },
              child: Padding(
                padding: const EdgeInsets.only(left: 8, top: 4, bottom: 4),
                child: Icon(
                  Icons.volume_up_rounded,
                  size: iconSize,
                  color: Colors.white.withAlpha(effective > 0.7 ? 235 : 175),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _VerticalLineSliderThumbShape extends SliderComponentShape {
  const _VerticalLineSliderThumbShape({
    required this.width,
    required this.height,
    required this.glowColor,
  });

  final double width;
  final double height;
  final Color glowColor;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      Size(width + 6.0, height + 4.0);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;

    // Soft accent glow behind the vertical bar
    final glowRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: width + 6.0, height: height + 4.0),
      Radius.circular((width + 6.0) * 0.5),
    );
    canvas.drawRRect(
      glowRect,
      Paint()
        ..color = glowColor
        ..isAntiAlias = true,
    );

    // Crisp rounded vertical indicator line
    final barRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: width, height: height),
      Radius.circular(width * 0.5),
    );
    canvas.drawRRect(
      barRect,
      Paint()
        ..color = sliderTheme.thumbColor ?? Colors.white
        ..isAntiAlias = true,
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.glyph,
    required this.label,
    required this.accentColor,
    required this.compact,
    required this.onTap,
    this.badgeText,
    this.active = false,
    this.connectedPos = MinxM3eConnectedPos.solo,
  });

  final VinylPlayerGlyph glyph;
  final String label;
  final String? badgeText;
  final Color accentColor;
  final bool compact;
  final bool active;
  final MinxM3eConnectedPos connectedPos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    if (isMinx) {
      final fg = active ? accentColor : Colors.white;
      return RepaintBoundary(
        child: MinxM3eSpringTap(
          semanticLabel: label,
          pressedScale: 0.93,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: MinxM3ePlayerMotion.morph,
            curve: MinxM3ePlayerMotion.emphasizedDecelerate,
            height: compact ? 42 : 48,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: SkiftLiquidGlassTokens.innerFill(
                isDark: true,
                active: active,
                accent: accentColor,
              ),
              borderRadius: minxM3eConnectedRadius(
                connectedPos,
                active: active,
                outerRadius: 16.5,
                innerRadius: 7,
              ),
              border: Border.all(
                color: SkiftLiquidGlassTokens.innerBorder(
                  isDark: true,
                  active: active,
                  accent: accentColor,
                ),
                width: 0.55,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      MinxM3ePlayerIcons.forVinylGlyph(glyph),
                      size: compact ? 16.5 : 18.5,
                      color: fg,
                      shadows: kSkiftLiquidGlassTextShadows,
                    ),
                    if (badgeText != null)
                      Positioned(
                        right: -13,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4.5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: accentColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badgeText!,
                            style: SkiftTheme.mono(
                              color: MinxM3ePlayerPalette.playIcon(
                                context,
                                fillColor: accentColor,
                                forceDark: true,
                              ),
                              size: 7.8,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(
                    color: active ? fg : Colors.white.withAlpha(224),
                    fontSize: compact ? 9.4 : 10.2,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    height: 1.05,
                    shadows: kSkiftLiquidGlassTextShadows,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final fg = active ? accentColor : Colors.white.withAlpha(220);
    return RepaintBoundary(
      child: MinxM3eSpringTap(
        semanticLabel: label,
        pressedScale: 0.90,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                SizedBox(
                  height: compact ? 20 : 22,
                  child: Center(
                    child: VinylPlayerSvgIcon(
                      glyph,
                      size: compact ? 17 : 19,
                      color: fg,
                    ),
                  ),
                ),
                if (badgeText != null)
                  Positioned(
                    right: -14,
                    top: -5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badgeText!,
                        style: SkiftTheme.mono(
                          color: Colors.white,
                          size: 8.2,
                          weight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(
                color: active ? accentColor : Colors.white.withAlpha(185),
                fontSize: compact ? 9.8 : 10.6,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardStackUpNextPill extends StatelessWidget {
  const _CardStackUpNextPill({
    required this.track,
    required this.upcomingTrack,
    required this.playback,
    required this.controller,
    required this.accentColor,
    required this.compact,
    required this.formatClock,
    required this.onOpenQueue,
    super.key,
  });

  final MediaTrack track;
  final MediaTrack? upcomingTrack;
  final PlaybackState playback;
  final SkiftAudioController controller;
  final Color accentColor;
  final bool compact;
  final String Function(Duration) formatClock;
  final VoidCallback onOpenQueue;

  @override
  Widget build(BuildContext context) {
    final displayTrack = upcomingTrack ?? track;
    final queueCount = playback.queue.length;
    final nextSlot =
        queueCount > 0 ? ((playback.queueIndex + 1) % queueCount) + 1 : 0;
    final eyebrowText = upcomingTrack != null
        ? (queueCount > 1 ? 'UP NEXT · $nextSlot / $queueCount' : 'UP NEXT')
        : (track.isLive ? 'LIVE BROADCAST' : 'QUEUE');
    final primaryTitle = displayTrack.artist.isNotEmpty
        ? '${context.musicTitle(displayTrack.title)} · ${context.musicArtist(displayTrack.artist)}'
        : context.musicTitle(displayTrack.title);
    final artSize = compact ? 32.0 : 36.0;

    return ValueListenableBuilder<Duration>(
      valueListenable: PlayerVisibility.positionOf(
        context,
        controller.positionListenable,
      ),
      builder: (context, livePos, _) {
        final totalMs = playback.duration.inMilliseconds;
        final progress = totalMs > 0
            ? (livePos.inMilliseconds / totalMs).clamp(0.0, 1.0)
            : 0.0;

        final isMinx = context.tokens.isMinxM3e;
        final cardRadius = isMinx ? 20.0 : 16.0;

        return SkiftLiquidGlassSurface(
          height: compact ? 50 : 56,
          borderRadius: BorderRadius.circular(cardRadius),
          forceDark: true,
          borderColor: Color.lerp(Colors.white, accentColor, 0.25)!
              .withAlpha(72),
          compactShadow: true,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 2.5,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ColoredBox(
                      color: Colors.white.withAlpha(14),
                      child: const SizedBox.expand(),
                    ),
                    FractionallySizedBox(
                      widthFactor: progress,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: accentColor,
                          boxShadow: [
                            BoxShadow(
                              color: accentColor.withAlpha(130),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onOpenQueue();
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 6, 8, 8),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: TrackArtwork(
                                imageUrl: displayTrack.artworkUrl,
                                localPath: displayTrack.localCoverPath,
                                seed: displayTrack.accentSeed,
                                size: artSize,
                                radius: 8,
                                isLive: displayTrack.isLive,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          eyebrowText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: SkiftTheme.mono(
                                            color: Colors.white.withAlpha(196),
                                            size: compact ? 7.8 : 8.4,
                                            weight: FontWeight.w700,
                                          ).copyWith(
                                            shadows:
                                                kSkiftLiquidGlassTextShadows,
                                          ),
                                        ),
                                      ),
                                      if (!track.isLive) ...[
                                        const SizedBox(width: 6),
                                        Text(
                                          formatClock(livePos),
                                          style: SkiftTheme.mono(
                                            color: Colors.white.withAlpha(165),
                                            size: 8.0,
                                            weight: FontWeight.w600,
                                          ).copyWith(
                                            shadows:
                                                kSkiftLiquidGlassTextShadows,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 1.5),
                                  Text(
                                    primaryTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.labelLarge?.copyWith(
                                      color: Colors.white,
                                      fontSize: compact ? 11.4 : 12.2,
                                      fontWeight: FontWeight.w600,
                                      height: 1.15,
                                      shadows: kSkiftLiquidGlassTextShadows,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 2),
                    child: isMinx
                        ? MinxM3eTonalIconButton(
                            size: compact ? 30 : 34,
                            iconSize: compact ? 16 : 18,
                            icon: upcomingTrack != null
                                ? Icons.skip_next_rounded
                                : Icons.queue_music_rounded,
                            active: true,
                            accent: accentColor,
                            semanticLabel: upcomingTrack != null
                                ? 'Skip to next track'
                                : 'Open queue',
                            forceDark: true,
                            glassSegment: true,
                            onTap: () {
                              if (upcomingTrack != null) {
                                controller.skipNext();
                              } else {
                                onOpenQueue();
                              }
                            },
                          )
                        : GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              if (upcomingTrack != null) {
                                controller.skipNext();
                              } else {
                                onOpenQueue();
                              }
                            },
                            child: Container(
                              width: compact ? 28 : 31,
                              height: compact ? 28 : 31,
                              decoration: BoxDecoration(
                                color: SkiftLiquidGlassTokens.innerFill(
                                  isDark: true,
                                  active: true,
                                  accent: accentColor,
                                ),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: SkiftLiquidGlassTokens.innerBorder(
                                    isDark: true,
                                    active: true,
                                    accent: accentColor,
                                  ),
                                  width: 0.6,
                                ),
                              ),
                              child: Center(
                                child: VinylPlayerSvgIcon(
                                  upcomingTrack != null
                                      ? VinylPlayerGlyph.skipNext
                                      : VinylPlayerGlyph.queue,
                                  size: compact ? 14 : 15.5,
                                  color: Color.lerp(
                                    accentColor,
                                    Colors.white,
                                    0.45,
                                  )!,
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CardStackCircleIconButton extends StatelessWidget {
  const _CardStackCircleIconButton({
    required this.semanticLabel,
    required this.icon,
    required this.accent,
    required this.compact,
    required this.onTap,
    this.active = false,
    super.key,
  });

  final String semanticLabel;
  final IconData icon;
  final Color accent;
  final bool compact;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isMinx = context.tokens.isMinxM3e;
    final size = compact ? 30.0 : 34.0;
    final dim = isMinx ? size + 2 : size;
    final radius = BorderRadius.circular(
      isMinx ? (active ? size * 0.34 : size * 0.46) : size / 2,
    );
    return MinxM3eSpringTap(
      semanticLabel: semanticLabel,
      pressedScale: 0.90,
      onTap: onTap,
      child: SkiftLiquidGlassSurface(
        width: dim,
        height: dim,
        borderRadius: radius,
        forceDark: true,
        accentTint: active ? accent : null,
        borderColor: active ? accent.withAlpha(156) : null,
        compactShadow: true,
        child: Icon(
          icon,
          size: compact ? 15.5 : 17.5,
          color: active ? accent : Colors.white,
          shadows: kSkiftLiquidGlassTextShadows,
        ),
      ),
    );
  }
}

class _CardStackLiveBars extends StatelessWidget {
  const _CardStackLiveBars({
    required this.animation,
    required this.isPlaying,
  });

  final Animation<double> animation;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(5, (i) {
            final base = switch (i) {
              0 => 0.42,
              1 => 0.78,
              2 => 1.00,
              3 => 0.68,
              _ => 0.46,
            };
            final wave = isPlaying
                ? 0.42 +
                    0.58 *
                        (0.5 +
                            0.5 *
                                math.sin(
                                  t * 2 * math.pi * 3.0 + i * 1.15,
                                ))
                : base;
            final h = (5.0 + 13.0 * base * wave).clamp(4.0, 18.0);
            return Container(
              width: 2.4,
              height: h,
              margin: EdgeInsets.only(right: i < 4 ? 2.2 : 0),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(235),
                borderRadius: BorderRadius.circular(99),
              ),
            );
          }),
        );
      },
    );
  }
}
