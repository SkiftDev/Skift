import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/models/media_track.dart';
import '../../../core/network/resolved_video_stream.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../core/video/skift_video_controller.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../../shared/widgets/marquee_text.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../search/widgets/ytm_artist_channel_sheet.dart';

/// YouTube Music-style centered `Song | Video` segmented pill switch.
///
/// Renders a smooth sliding active capsule between Song (album artwork/vinyl)
/// and Video (16:9 music video) modes. Only displayed when `Video Mode` is
/// enabled in Settings.
class YtSongVideoTogglePill extends StatefulWidget {
  const YtSongVideoTogglePill({
    super.key,
    required this.mode,
    required this.isDark,
    required this.accent,
    required this.videoAvailable,
    required this.onSelectSong,
    required this.onSelectVideo,
    this.compact = false,
    this.transportColors,
  });

  final PlayerMediaMode mode;
  final bool isDark;
  final Color accent;
  final bool videoAvailable;
  final VoidCallback onSelectSong;
  final VoidCallback onSelectVideo;
  final bool compact;
  final MinxTransportColors? transportColors;

  @override
  State<YtSongVideoTogglePill> createState() => _YtSongVideoTogglePillState();
}

class _YtSongVideoTogglePillState extends State<YtSongVideoTogglePill>
    with TickerProviderStateMixin {
  late final AnimationController _posCtrl;
  late final AnimationController _squashCtrl;

  @override
  void initState() {
    super.initState();
    final isVideo = widget.mode == PlayerMediaMode.video;
    _posCtrl = AnimationController.unbounded(
      vsync: this,
      value: isVideo ? 1.0 : 0.0,
    );
    _squashCtrl = AnimationController(
      vsync: this,
      duration: ToggleSquashPhysics.squashDuration,
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant YtSongVideoTogglePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      final target = widget.mode == PlayerMediaMode.video ? 1.0 : 0.0;
      _posCtrl.animateWith(
        SpringSimulation(
          ToggleSquashPhysics.slideSpring,
          _posCtrl.value,
          target,
          0.0,
        ),
      );
      _squashCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _posCtrl.dispose();
    _squashCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.mode == PlayerMediaMode.video;
    final trackWidth = widget.compact ? 86.0 : 96.0;
    final trackHeight = widget.compact ? 32.0 : 34.0;
    const pad = 3.0;
    final baseThumbWidth = (trackWidth - pad * 2) / 2;
    final baseThumbHeight = trackHeight - pad * 2;
    final iconSize = widget.compact ? 16.5 : 18.0;

    final colors = widget.transportColors;
    final trackBg = colors?.fill(false) ??
        (widget.isDark ? Colors.white.withAlpha(22) : const Color(0xFFE2DFD8));
    final trackBorder = colors?.outline ??
        (widget.isDark ? Colors.white.withAlpha(26) : const Color(0xFFCEC9BF));
    final activeThumbBg = colors?.fill(true) ??
        (widget.isDark ? Colors.white.withAlpha(46) : const Color(0xFF34312C));
    final activeIcon = colors?.icon(true) ??
        (widget.isDark ? Colors.white : const Color(0xFFF8F6F3));
    final inactiveIcon = colors?.icon(false) ??
        (widget.isDark ? Colors.white.withAlpha(155) : const Color(0xFF5F5B54));

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_posCtrl, _squashCtrl]),
      builder: (context, child) {
        final rawT = _posCtrl.value;
        final u = _squashCtrl.value;
        final morph = ToggleSquashPhysics.thumbMorph(u);
        final impact = ToggleSquashPhysics.capsuleImpact(u);

        final thumbWidth = (baseThumbWidth +
                (morph >= 0 ? 10.0 * morph : 6.5 * morph))
            .clamp(baseThumbWidth * 0.80, trackWidth - pad * 1.2);
        final thumbHeight = (baseThumbHeight +
                (morph >= 0 ? -3.8 * morph : 2.4 * (-morph)))
            .clamp(baseThumbHeight * 0.78, trackHeight - 1.6);
        final innerW = trackWidth - pad * 2;
        final availableTravel = innerW - thumbWidth;
        final thumbLeft =
            (availableTravel * rawT).clamp(-pad * 0.4, innerW - thumbWidth + pad * 0.4);
        final thumbTop = (baseThumbHeight - thumbHeight) / 2;

        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(
            1.0 + impact * 0.05,
            1.0 - impact * 0.072,
            1.0,
          ),
          child: Container(
            width: trackWidth,
            height: trackHeight,
            padding: const EdgeInsets.all(pad),
            decoration: BoxDecoration(
              color: trackBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: trackBorder, width: 0.8),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: thumbLeft,
                  top: thumbTop,
                  width: thumbWidth,
                  height: thumbHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: activeThumbBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                child!,
              ],
            ),
          ),
        );
      },
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              selected: !isVideo,
              label: 'Song mode',
              child: GestureDetector(
                key: const Key('now_playing_mode_song_button'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onSelectSong();
                },
                child: Center(
                  child: Icon(
                    Icons.headphones_rounded,
                    size: iconSize,
                    color: !isVideo ? activeIcon : inactiveIcon,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Semantics(
              button: true,
              selected: isVideo,
              enabled: widget.videoAvailable,
              label: 'Video mode',
              child: GestureDetector(
                key: const Key('now_playing_mode_video_button'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.videoAvailable
                    ? () {
                        HapticFeedback.selectionClick();
                        widget.onSelectVideo();
                      }
                    : null,
                child: Center(
                  child: Opacity(
                    opacity: widget.videoAvailable ? 1.0 : 0.36,
                    child: Icon(
                      isVideo
                          ? Icons.smart_display_rounded
                          : Icons.smart_display_outlined,
                      size: iconSize,
                      color: isVideo ? activeIcon : inactiveIcon,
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

/// Paint the existing video texture into a small blur layer. The filtered
/// transform enlarges the result after rasterization, keeping the blur small.
class MixifyVideoBackdrop extends StatelessWidget {
  const MixifyVideoBackdrop({super.key, required this.child});

  final Widget child;
  static const maxPixels = 320.0;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final blur = ui.ImageFilter.blur(
      sigmaX: 15 / dpr,
      sigmaY: 15 / dpr,
      tileMode: ui.TileMode.clamp,
    );
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            if (size.isEmpty) return const SizedBox.shrink();
            final scale = math.max(1.0, size.longestSide * dpr / maxPixels);
            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Colors.black),
                  Align(
                    alignment: Alignment.topLeft,
                    child: Transform.scale(
                      scale: scale,
                      alignment: Alignment.topLeft,
                      // A filtered transform samples the small layer as a bitmap.
                      filterQuality: FilterQuality.low,
                      child: SizedBox(
                        width: size.width / scale,
                        height: size.height / scale,
                        child: ClipRect(
                          child: ImageFiltered(
                            imageFilter: blur,
                            // Include colors from both sides of the original
                            // frame and crop typical encoded letterbox bars.
                            child: ClipRect(
                              child: FractionallySizedBox(
                                heightFactor: 1.34,
                                child: child,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x44000000),
                          Color(0x65000000),
                          Color(0xA8000000),
                          Color(0xBE000000),
                        ],
                        stops: [0, 0.40, 0.62, 1],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Blend the cropped video into Mixify's backdrop, leaving controls unmasked.
class MixifyVideoFade extends StatelessWidget {
  const MixifyVideoFade({super.key, required this.child});

  final Widget child;
  static const fadeStart = 0.68;
  // Wide releases can still have an encoded bar near 94% after cropping.
  // Leave the title overlap fully clear even on a white-to-black frame.
  static const _fadeEnd = 0.90;
  static const _steps = 32;

  static Color _opacityAt(double x) {
    // Cubic smoothstep keeps the middle gradual over the shorter transition.
    final alpha = x * x * (3 - 2 * x);
    return Colors.black.withAlpha((alpha * 255).round());
  }

  static final _mask = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Colors.black,
      for (var i = _steps; i >= 0; i--) _opacityAt(i / _steps),
      Colors.transparent,
    ],
    stops: [
      0.0,
      for (var i = 0; i <= _steps; i++)
        fadeStart + (_fadeEnd - fadeStart) * (i / _steps),
      1.0,
    ],
  );

  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: _mask.createShader,
        // Keep the texture clear of the mask's fractional bottom pixel.
        // The final logical pixel is already transparent at this point.
        child: Padding(
          padding: const EdgeInsets.only(bottom: 1),
          child: child,
        ),
      );
}

/// Embedded 16:9 YouTube Music video stage rendered inside `NowPlayingSheet`
/// whenever Video mode is active.
class NowPlayingVideoStage extends ConsumerStatefulWidget {
  const NowPlayingVideoStage({
    super.key,
    required this.track,
    required this.maxWidth,
    required this.maxHeight,
    required this.accent,
    required this.isDark,
    required this.isPlaying,
    required this.isAudioBuffering,
    required this.duration,
    required this.positionListenable,
    required this.onTogglePlayPause,
    required this.onSkipNext,
    required this.onSkipPrevious,
    required this.onSeek,
    this.mixifyStyle = false,
  });

  final MediaTrack track;
  final double maxWidth;
  final double maxHeight;
  final Color accent;
  final bool isDark;
  final bool isPlaying;
  final bool isAudioBuffering;
  final Duration duration;
  final ValueListenable<Duration> positionListenable;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onSkipNext;
  final VoidCallback onSkipPrevious;
  final Future<void> Function(Duration target) onSeek;
  final bool mixifyStyle;

  @override
  ConsumerState<NowPlayingVideoStage> createState() =>
      _NowPlayingVideoStageState();
}

class _NowPlayingVideoStageState extends ConsumerState<NowPlayingVideoStage> {
  bool _controlsVisible = true;
  Timer? _hideControlsTimer;
  int? _seekFeedbackDeltaSec;
  Timer? _seekFeedbackTimer;

  @override
  void initState() {
    super.initState();
    _scheduleAutoHide();
  }

  @override
  void didUpdateWidget(covariant NowPlayingVideoStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      if (widget.isPlaying) {
        _scheduleAutoHide();
      } else {
        _hideControlsTimer?.cancel();
        if (!_controlsVisible) {
          setState(() => _controlsVisible = true);
        }
      }
    }
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    super.dispose();
  }

  void _scheduleAutoHide() {
    _hideControlsTimer?.cancel();
    if (!widget.isPlaying) return;
    _hideControlsTimer = Timer(const Duration(milliseconds: 3200), () {
      if (!mounted) return;
      setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) {
      _scheduleAutoHide();
    } else {
      _hideControlsTimer?.cancel();
    }
  }

  void _handleDoubleTapSeek(int deltaSec) {
    HapticFeedback.lightImpact();
    final cur = widget.positionListenable.value;
    final nextMs = (cur.inMilliseconds + deltaSec * 1000).clamp(
      0,
      widget.duration.inMilliseconds > 0
          ? widget.duration.inMilliseconds
          : (cur.inMilliseconds + 10000),
    );
    unawaited(widget.onSeek(Duration(milliseconds: nextMs)));

    _seekFeedbackTimer?.cancel();
    setState(() => _seekFeedbackDeltaSec = deltaSec);
    _seekFeedbackTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _seekFeedbackDeltaSec = null);
    });
  }

  static final ui.ImageFilter _kVideoQualityGlassBlur =
      ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28);

  String _qualityOptionSubtitle(
    VideoQualityPreference pref,
    VideoPlaybackState videoState,
  ) {
    if (pref == VideoQualityPreference.auto) {
      final active = videoState.activeStream;
      return active != null
          ? 'Recommended · Currently ${active.compactBadge}'
          : 'Adaptive quality for your connection';
    }
    final matched = videoState.bundle?.pickBestStream(preference: pref);
    if (matched != null) {
      final parts = <String>[
        if (matched.fps >= 50) '${matched.fps}fps',
        if (matched.codec.isNotEmpty) matched.codec.toUpperCase(),
        if (matched.isHls) 'HLS',
      ];
      if (parts.isNotEmpty) return parts.join(' · ');
    }
    return switch (pref) {
      VideoQualityPreference.p1080 => 'Full HD',
      VideoQualityPreference.p720 => 'HD',
      VideoQualityPreference.p480 => 'Standard',
      VideoQualityPreference.p360 => 'Data saver',
      VideoQualityPreference.auto => 'Recommended',
    };
  }

  Future<void> _openQualitySheet(
    BuildContext context,
    VideoPlaybackState videoState,
  ) async {
    _hideControlsTimer?.cancel();
    final options = videoState.availablePreferences;
    final activeSubtitle = videoState.qualityPreference ==
            VideoQualityPreference.auto
        ? (videoState.activeStream != null
            ? 'Auto · ${videoState.activeStream!.compactBadge}'
            : 'Auto (recommended)')
        : videoState.qualityPreference.label;

    final selected = await showGeneralDialog<VideoQualityPreference>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss Video Quality',
      barrierColor: Colors.black.withAlpha(22),
      transitionDuration: MinxM3ePlayerMotion.glassDuration,
      pageBuilder: (dialogContext, _, __) {
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        final baseTheme = Theme.of(dialogContext);
        final screenSize = MediaQuery.sizeOf(dialogContext);
        final safePad = MediaQuery.paddingOf(dialogContext);
        final usableH = screenSize.height - safePad.top - safePad.bottom;
        final modalWidth = math.min(400.0, screenSize.width - 36.0);
        final maxModalHeight = math.max(
          240.0,
          math.min(math.min(usableH * 0.84, 650.0), usableH - 40.0),
        );
        const modalRadius = BorderRadius.all(Radius.circular(16));

        final fg = isDark ? Colors.white : const Color(0xFF0E1015);
        final muted =
            isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863);
        final hairline =
            isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
        final softCardFill =
            isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(9);

        return SafeArea(
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
              child: Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: modalWidth,
                    maxHeight: maxModalHeight,
                  ),
                  child: RepaintBoundary(
                    child: Container(
                      key: const Key('video_quality_modal'),
                      width: modalWidth,
                      decoration: BoxDecoration(
                        borderRadius: modalRadius,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(isDark ? 96 : 26),
                            blurRadius: 34,
                            spreadRadius: -2,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: modalRadius,
                        child: BackdropFilter(
                          filter: _kVideoQualityGlassBlur,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: modalRadius,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: isDark
                                    ? [
                                        const Color(0xFF222832).withAlpha(132),
                                        const Color(0xFF151922).withAlpha(150),
                                      ]
                                    : [
                                        Colors.white.withAlpha(176),
                                        const Color(0xFFF5F6FA).withAlpha(192),
                                      ],
                              ),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withAlpha(42)
                                    : Colors.black.withAlpha(18),
                                width: 0.75,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: SingleChildScrollView(
                                    physics: const ClampingScrollPhysics(),
                                    padding: const EdgeInsets.fromLTRB(
                                      18,
                                      20,
                                      18,
                                      16,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          width: double.infinity,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                'Video Quality',
                                                textAlign: TextAlign.center,
                                                style: baseTheme
                                                    .textTheme.titleLarge
                                                    ?.copyWith(
                                                  color: fg,
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 18.5,
                                                  letterSpacing: -0.25,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                activeSubtitle,
                                                textAlign: TextAlign.center,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: baseTheme
                                                    .textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: muted,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        for (var i = 0;
                                            i < options.length;
                                            i++) ...[
                                          if (i > 0) const SizedBox(height: 8),
                                          Builder(
                                            builder: (_) {
                                              final pref = options[i];
                                              final isSelected =
                                                  videoState.qualityPreference ==
                                                      pref;
                                              return Material(
                                                type: MaterialType.transparency,
                                                child: InkWell(
                                                  key: Key(
                                                    'video_quality_option_${pref.name}',
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  splashColor: fg.withAlpha(18),
                                                  highlightColor:
                                                      fg.withAlpha(10),
                                                  onTap: () {
                                                    HapticFeedback
                                                        .selectionClick();
                                                    Navigator.of(dialogContext)
                                                        .pop(pref);
                                                  },
                                                  child: Ink(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 14,
                                                      vertical: 12,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: isSelected
                                                          ? widget.accent
                                                              .withAlpha(
                                                              isDark ? 36 : 26,
                                                            )
                                                          : softCardFill,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        12,
                                                      ),
                                                      border: Border.all(
                                                        color: isSelected
                                                            ? widget.accent
                                                                .withAlpha(
                                                                isDark
                                                                    ? 145
                                                                    : 165,
                                                              )
                                                            : hairline,
                                                        width: isSelected
                                                            ? 1.0
                                                            : 0.75,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        Expanded(
                                                          child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            mainAxisSize:
                                                                MainAxisSize
                                                                    .min,
                                                            children: [
                                                              Text(
                                                                pref ==
                                                                        VideoQualityPreference
                                                                            .auto
                                                                    ? 'Auto (recommended)'
                                                                    : pref.label,
                                                                style: baseTheme
                                                                    .textTheme
                                                                    .titleSmall
                                                                    ?.copyWith(
                                                                  color: fg,
                                                                  fontWeight:
                                                                      isSelected
                                                                          ? FontWeight
                                                                              .w700
                                                                          : FontWeight
                                                                              .w600,
                                                                  fontSize:
                                                                      14.0,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                height: 2,
                                                              ),
                                                              Text(
                                                                _qualityOptionSubtitle(
                                                                  pref,
                                                                  videoState,
                                                                ),
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: baseTheme
                                                                    .textTheme
                                                                    .bodySmall
                                                                    ?.copyWith(
                                                                  color: muted,
                                                                  fontSize:
                                                                      11.8,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                        if (isSelected)
                                                          Icon(
                                                            Icons.check_rounded,
                                                            size: 18,
                                                            color:
                                                                widget.accent,
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                Divider(
                                  height: 0.65,
                                  thickness: 0.65,
                                  color: hairline,
                                ),
                                Material(
                                  type: MaterialType.transparency,
                                  child: InkWell(
                                    key: const Key(
                                      'video_quality_modal_done_button',
                                    ),
                                    splashColor: fg.withAlpha(20),
                                    highlightColor: fg.withAlpha(12),
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      Navigator.of(dialogContext).pop();
                                    },
                                    child: SizedBox(
                                      width: double.infinity,
                                      height: 52,
                                      child: Center(
                                        child: Text(
                                          'Done',
                                          style: baseTheme.textTheme.titleMedium
                                              ?.copyWith(
                                            color: fg,
                                            fontSize: 16.5,
                                            fontWeight: FontWeight.w600,
                                            letterSpacing: -0.1,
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
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: MinxM3ePlayerMotion.glassDialogTransition,
    );
    if (selected != null && mounted) {
      unawaited(
        ref.read(videoModeProvider.notifier).setQualityPreference(selected),
      );
    }
    _scheduleAutoHide();
  }

  Future<void> _openFullscreen(BuildContext context) async {
    _hideControlsTimer?.cancel();
    HapticFeedback.selectionClick();
    await FullscreenVideoPlayerPage.show(
      context,
      track: widget.track,
      accent: widget.accent,
      duration: widget.duration,
      positionListenable: widget.positionListenable,
      onTogglePlayPause: widget.onTogglePlayPause,
      onSkipNext: widget.onSkipNext,
      onSkipPrevious: widget.onSkipPrevious,
      onSeek: widget.onSeek,
    );
    if (mounted) {
      _scheduleAutoHide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final videoState = ref.watch(videoModeProvider);
    final videoCtrl = ref.read(videoModeProvider.notifier);
    final vpController = videoCtrl.videoController;
    final nativeTexId = videoState.nativeTextureId;

    final isVideoInitialized = videoState.isReady &&
        (nativeTexId != null ||
            (vpController != null && vpController.value.isInitialized));
    final liveSize = nativeTexId != null
        ? Size(
            videoState.nativeVideoWidth.toDouble(),
            videoState.nativeVideoHeight.toDouble(),
          )
        : (isVideoInitialized && vpController != null
            ? vpController.value.size
            : Size.zero);
    final videoAspect = (liveSize.width > 0 && liveSize.height > 0)
        ? (liveSize.width / liveSize.height)
        : (videoState.aspectRatio > 0.1 ? videoState.aspectRatio : (16 / 9));

    final isMixify = widget.mixifyStyle;
    // In Mixify style, fill the full portrait hero height (BoxFit.cover) so
    // the video never drops into a landscape letterbox strip.
    // Otherwise size tightly to the actual video aspect ratio.
    final stageW = widget.maxWidth;
    final stageH = isMixify
        ? widget.maxHeight
        : math.min(widget.maxHeight, stageW / videoAspect);
    final topInset = isMixify ? MediaQuery.paddingOf(context).top : 0.0;
    final fadeBottom =
        isMixify ? stageH * (1 - MixifyVideoFade.fadeStart) : 0.0;
    final showSpinner = videoState.isResolving ||
        videoState.isBuffering ||
        (widget.isAudioBuffering && !isVideoInitialized);
    final hasError = videoState.errorMessage != null && !videoState.isResolving;

    final qualityBadgeText = videoState.qualityPreference ==
            VideoQualityPreference.auto
        ? (videoState.activeStream != null
            ? 'Auto · ${videoState.activeStream!.compactBadge}'
            : 'Auto')
        : videoState.qualityPreference.label;

    final videoSurface = isVideoInitialized
        ? FittedBox(
            fit: BoxFit.cover,
            alignment: Alignment.center,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: liveSize.width > 0 ? liveSize.width : stageW,
              height: liveSize.height > 0
                  ? liveSize.height
                  : (stageW / videoAspect),
              child: nativeTexId != null
                  ? Texture(textureId: nativeTexId)
                  : ref.read(videoSurfaceBuilderProvider)(vpController!),
            ),
          )
        : (isMixify
            ? const SizedBox.shrink()
            : Stack(
                fit: StackFit.expand,
                children: [
                  ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: Transform.scale(
                        scale: 1.08,
                        child: TrackArtwork(
                          imageUrl: widget.track.artworkUrl,
                          localPath: widget.track.localCoverPath,
                          seed: widget.track.accentSeed,
                          size: stageW,
                          radius: 0,
                          isLive: widget.track.isLive,
                        ),
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(150),
                    ),
                  ),
                ],
              ));

    return SizedBox(
      key: const Key('now_playing_video_stage'),
      width: stageW,
      height: stageH,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Mask the visible frame after BoxFit.cover has cropped the video.
            if (isMixify && isVideoInitialized)
              MixifyVideoFade(
                // A scope picture encoded in 16:9 can have black bars inside
                // the texture. Crop those before masking the visible bounds.
                child: (videoAspect - 16 / 9).abs() < 0.02
                    ? ClipRect(
                        child: Transform.scale(
                          scale: 1.35,
                          child: videoSurface,
                        ),
                      )
                    : videoSurface,
              )
            else
              videoSurface,

          // 2. Tap & Double-Tap Seek Gesture Layer (left -10s, right +10s)
          if (!hasError)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              bottom: fadeBottom,
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _toggleControls,
                      onDoubleTap: () => _handleDoubleTapSeek(-10),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _toggleControls,
                      onDoubleTap: () => _handleDoubleTapSeek(10),
                    ),
                  ),
                ],
              ),
            ),

          // 3. Double-Tap ±10s Visual Ripple Pill
          if (_seekFeedbackDeltaSec != null)
            Positioned(
              top: topInset,
              left: 0,
              right: 0,
              bottom: fadeBottom,
              child: Align(
                alignment: _seekFeedbackDeltaSec! < 0
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(165),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _seekFeedbackDeltaSec! < 0 ? '« 10s' : '10s »',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // 4. Error / Unavailable Overlay
          if (hasError)
            Positioned(
              top: topInset,
              left: 0,
              right: 0,
              bottom: fadeBottom,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.videocam_off_rounded,
                        color: Colors.white.withAlpha(220),
                        size: 28,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        videoState.errorMessage!,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withAlpha(230),
                          fontSize: 12.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _OverlayPillButton(
                            key: const Key('video_stage_retry_button'),
                            label: 'Retry',
                            background: widget.accent,
                            foreground: SkiftPalette.deepPlumInk,
                            onTap: () => videoCtrl.switchToVideo(
                              forceRefresh: true,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _OverlayPillButton(
                            key: const Key('video_stage_switch_song_button'),
                            label: 'Switch to Song',
                            background: Colors.white.withAlpha(32),
                            foreground: Colors.white,
                            onTap: () => videoCtrl.switchToSong(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // 5. Buffering / Loading Indicator
          if (showSpinner && !hasError)
            Positioned(
              top: topInset,
              left: 0,
              right: 0,
              bottom: fadeBottom,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        color: widget.accent,
                      ),
                    ),
                    if (videoState.isResolving) ...[
                      const SizedBox(height: 8),
                      Text(
                        videoState.isCounterpartVideo
                            ? 'Switching to official video…'
                            : 'Loading video…',
                        style: TextStyle(
                          color: Colors.white.withAlpha(220),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

          // 6. YT Music Minimal Overlay (quality selector & fullscreen; transport
          //    lives in the built-in music player controls below)
          if (!hasError)
            IgnorePointer(
              ignoring: !_controlsVisible,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _controlsVisible ? 1.0 : 0.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: isMixify
                        ? null
                        : LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withAlpha(90),
                              Colors.transparent,
                              Colors.black.withAlpha(115),
                            ],
                            stops: const [0.0, 0.5, 1.0],
                          ),
                  ),
                  child: Stack(
                    children: [
                      if (isMixify)
                        Positioned(
                          top: topInset,
                          left: MediaQuery.paddingOf(context).left + 12,
                          child: _MixifyVideoActions(
                            label: qualityBadgeText,
                            maxWidth: stageW - 24,
                            onQuality: () =>
                                _openQualitySheet(context, videoState),
                            onFullscreen: () => _openFullscreen(context),
                          ),
                        )
                      else ...[
                        Positioned(
                          top: 8,
                          right: 10,
                          child: Semantics(
                            button: true,
                            label: 'Video quality',
                            child: GestureDetector(
                              key: const Key('video_stage_quality_button'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () =>
                                  _openQualitySheet(context, videoState),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withAlpha(140),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Colors.white.withAlpha(36),
                                    width: 0.7,
                                  ),
                                ),
                                child: Text(
                                  qualityBadgeText,
                                  style: SkiftTheme.mono(
                                    color: Colors.white,
                                    size: 9.0,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 8,
                          bottom: 6,
                          child: Semantics(
                            button: true,
                            label: 'Enter fullscreen video',
                            child: GestureDetector(
                              key: const Key('video_stage_fullscreen_button'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _openFullscreen(context),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: Colors.black.withAlpha(135),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.fullscreen_rounded,
                                  color: Colors.white,
                                  size: 21,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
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

class _MixifyVideoActions extends StatelessWidget {
  const _MixifyVideoActions({
    required this.label,
    required this.maxWidth,
    required this.onQuality,
    required this.onFullscreen,
  });

  final String label;
  final double maxWidth;
  final VoidCallback onQuality;
  final VoidCallback onFullscreen;

  @override
  Widget build(BuildContext context) {
    // Leave room for the three Classic actions on the opposite side.
    final safeWidth = MediaQuery.sizeOf(context).width -
        MediaQuery.paddingOf(context).horizontal;
    final width = math.max(96.0, math.min(maxWidth, safeWidth - 148));
    final style = TextButton.styleFrom(
      backgroundColor: const Color(0x99000000),
      foregroundColor: Colors.white,
      iconColor: Colors.white,
      side: const BorderSide(color: Color(0x40FFFFFF), width: 0.8),
      shape: const StadiumBorder(),
      minimumSize: const Size.square(36),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: TextDirection.ltr,
        children: [
          Flexible(
            child: TextButton(
              key: const Key('video_stage_quality_button'),
              onPressed: onQuality,
              style: style,
              child: Semantics(
                label: 'Video quality, $label',
                excludeSemantics: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, right: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (width >= 192) ...[
                          const Icon(Icons.tune_rounded, size: 16),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                          ),
                        ),
                        const SizedBox(width: 3),
                        const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('video_stage_fullscreen_button'),
            tooltip: 'Enter fullscreen video',
            onPressed: onFullscreen,
            style: style,
            icon: const Icon(Icons.fullscreen_rounded, size: 23),
          ),
        ],
      ),
    );
  }
}

/// True landscape fullscreen video player sharing the live `VideoPlayerController`
/// (zero reload or buffering when entering/exiting fullscreen), mirroring the
/// YouTube Music app fullscreen experience.
class FullscreenVideoPlayerPage extends ConsumerStatefulWidget {
  const FullscreenVideoPlayerPage({
    super.key,
    required this.track,
    required this.accent,
    required this.duration,
    required this.positionListenable,
    required this.onTogglePlayPause,
    required this.onSkipNext,
    required this.onSkipPrevious,
    required this.onSeek,
  });

  final MediaTrack track;
  final Color accent;
  final Duration duration;
  final ValueListenable<Duration> positionListenable;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onSkipNext;
  final VoidCallback onSkipPrevious;
  final Future<void> Function(Duration target) onSeek;

  static Future<void> show(
    BuildContext context, {
    required MediaTrack track,
    required Color accent,
    required Duration duration,
    required ValueListenable<Duration> positionListenable,
    required VoidCallback onTogglePlayPause,
    required VoidCallback onSkipNext,
    required VoidCallback onSkipPrevious,
    required Future<void> Function(Duration target) onSeek,
  }) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => FullscreenVideoPlayerPage(
          track: track,
          accent: accent,
          duration: duration,
          positionListenable: positionListenable,
          onTogglePlayPause: onTogglePlayPause,
          onSkipNext: onSkipNext,
          onSkipPrevious: onSkipPrevious,
          onSeek: onSeek,
        ),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  ConsumerState<FullscreenVideoPlayerPage> createState() =>
      _FullscreenVideoPlayerPageState();
}

class _FullscreenVideoPlayerPageState
    extends ConsumerState<FullscreenVideoPlayerPage> {
  bool _controlsVisible = true;
  Timer? _hideTimer;
  int? _seekFeedbackDeltaSec;
  Timer? _seekFeedbackTimer;
  double? _dragValueMs;

  bool get _isMobilePlatform {
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid || Platform.isIOS;
    } catch (_) {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(videoModeProvider.notifier).setFullscreen(true);
    });
    if (_isMobilePlatform) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]),
      );
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
      );
    }
    _scheduleAutoHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    if (_isMobilePlatform) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]),
      );
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    super.dispose();
  }

  void _exitFullscreen() {
    ref.read(videoModeProvider.notifier).setFullscreen(false);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    if (!ref.read(audioControllerProvider).isPlaying) return;
    _hideTimer = Timer(const Duration(milliseconds: 3400), () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) {
      _scheduleAutoHide();
    } else {
      _hideTimer?.cancel();
    }
  }

  void _doubleTapSeek(int deltaSec) {
    HapticFeedback.lightImpact();
    final cur = widget.positionListenable.value;
    final dur = ref.read(audioControllerProvider).duration;
    final nextMs = (cur.inMilliseconds + deltaSec * 1000).clamp(
      0,
      dur.inMilliseconds > 0 ? dur.inMilliseconds : cur.inMilliseconds + 10000,
    );
    unawaited(widget.onSeek(Duration(milliseconds: nextMs)));

    _seekFeedbackTimer?.cancel();
    setState(() => _seekFeedbackDeltaSec = deltaSec);
    _seekFeedbackTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _seekFeedbackDeltaSec = null);
    });
  }

  String _fmt(Duration d) {
    final sec = d.inSeconds.clamp(0, 35999);
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final playback = ref.watch(audioControllerProvider);
    final videoState = ref.watch(videoModeProvider);
    final videoCtrl = ref.read(videoModeProvider.notifier);
    final vpController = videoCtrl.videoController;
    final nativeTexId = videoState.nativeTextureId;
    final track = playback.currentTrack ?? widget.track;

    final isVideoInitialized = videoState.isReady &&
        (nativeTexId != null ||
            (vpController != null && vpController.value.isInitialized));

    // Auto-exit fullscreen if user disables Video Mode or switches to Song
    ref.listen<bool>(
      videoModeProvider.select((s) => s.isVideoMode),
      (_, isVideo) {
        if (!isVideo && mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      },
    );

    return PopScope(
      onPopInvokedWithResult: (_, __) {
        ref.read(videoModeProvider.notifier).setFullscreen(false);
      },
      child: Scaffold(
        key: const Key('fullscreen_video_player_page'),
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Video canvas
            if (isVideoInitialized)
              Center(
                child: AspectRatio(
                  aspectRatio: videoState.aspectRatio,
                  child: nativeTexId != null
                      ? Texture(textureId: nativeTexId)
                      : ref.read(videoSurfaceBuilderProvider)(vpController!),
                ),
              )
            else
              Center(
                child: CircularProgressIndicator(color: widget.accent),
              ),

            // Tap + double-tap seek zones
            Positioned.fill(
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _toggleControls,
                      onDoubleTap: () => _doubleTapSeek(-10),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _toggleControls,
                      onDoubleTap: () => _doubleTapSeek(10),
                    ),
                  ),
                ],
              ),
            ),

            if (_seekFeedbackDeltaSec != null)
              Align(
                alignment: _seekFeedbackDeltaSec! < 0
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 42),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(175),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _seekFeedbackDeltaSec! < 0 ? '« 10s' : '10s »',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),

            // Fullscreen Controls HUD
            IgnorePointer(
              ignoring: !_controlsVisible,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _controlsVisible ? 1.0 : 0.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withAlpha(185),
                        Colors.black.withAlpha(45),
                        Colors.black.withAlpha(205),
                      ],
                    ),
                  ),
                  child: SafeArea(
                    child: Column(
                      children: [
                        // Top bar: Exit, Title/Artist, Song|Video pill
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                          child: Row(
                            children: [
                              JiggTapRegion(
                                child: IconButton(
                                  key: const Key('fullscreen_video_back_button'),
                                  icon: const JiggAnimatedChild(
                                    motion: JiggMotion.elasticPop,
                                    child: Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      color: Colors.white,
                                      size: 28,
                                    ),
                                  ),
                                  onPressed: _exitFullscreen,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    MarqueeText(
                                      context.musicTitle(track.title),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => unawaited(
                                        YtmArtistChannelSheet.showForTrack(
                                          context,
                                          track: track,
                                          openedFromPlayer: true,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              context.musicArtist(track.artist),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Colors.white
                                                    .withAlpha(180),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            size: 14,
                                            color:
                                                Colors.white.withAlpha(160),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              YtSongVideoTogglePill(
                                mode: videoState.mode,
                                isDark: true,
                                accent: widget.accent,
                                videoAvailable: true,
                                compact: true,
                                onSelectSong: () {
                                  unawaited(videoCtrl.switchToSong());
                                  _exitFullscreen();
                                },
                                onSelectVideo: () {},
                              ),
                            ],
                          ),
                        ),

                        const Spacer(),

                        // Center transport
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _VideoIconCircle(
                              semanticLabel: 'Previous track',
                              icon: Icons.skip_previous_rounded,
                              size: 46,
                              iconSize: 28,
                              onTap: () {
                                widget.onSkipPrevious();
                                _scheduleAutoHide();
                              },
                            ),
                            const SizedBox(width: 28),
                            _VideoIconCircle(
                              semanticLabel:
                                  playback.isPlaying ? 'Pause' : 'Play',
                              icon: playback.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 62,
                              iconSize: 38,
                              onTap: () {
                                widget.onTogglePlayPause();
                                _scheduleAutoHide();
                              },
                            ),
                            const SizedBox(width: 28),
                            _VideoIconCircle(
                              semanticLabel: 'Next track',
                              icon: Icons.skip_next_rounded,
                              size: 46,
                              iconSize: 28,
                              onTap: () {
                                widget.onSkipNext();
                                _scheduleAutoHide();
                              },
                            ),
                          ],
                        ),

                        const Spacer(),

                        // Bottom scrubber & exit fullscreen
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 12, 10),
                          child: ValueListenableBuilder<Duration>(
                            valueListenable: widget.positionListenable,
                            builder: (context, pos, _) {
                              final totalMs =
                                  playback.duration.inMilliseconds > 0
                                      ? playback.duration.inMilliseconds
                                      : widget.duration.inMilliseconds;
                              final maxMs =
                                  totalMs > 0 ? totalMs.toDouble() : 1.0;
                              final currentMs = (_dragValueMs ??
                                      pos.inMilliseconds.toDouble())
                                  .clamp(0.0, maxMs);
                              final displayPos =
                                  Duration(milliseconds: currentMs.round());
                              final displayDur =
                                  Duration(milliseconds: maxMs.round());

                              return Row(
                                children: [
                                  Text(
                                    _fmt(displayPos),
                                    style: SkiftTheme.mono(
                                      color: Colors.white,
                                      size: 11,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                  Expanded(
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 3,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 6,
                                        ),
                                        activeTrackColor: widget.accent,
                                        inactiveTrackColor:
                                            Colors.white.withAlpha(65),
                                        thumbColor: widget.accent,
                                        overlayShape:
                                            const RoundSliderOverlayShape(
                                          overlayRadius: 14,
                                        ),
                                      ),
                                      child: Slider(
                                        value: currentMs,
                                        min: 0,
                                        max: maxMs,
                                        onChangeStart: (v) {
                                          _hideTimer?.cancel();
                                          setState(() => _dragValueMs = v);
                                        },
                                        onChanged: (v) {
                                          setState(() => _dragValueMs = v);
                                        },
                                        onChangeEnd: (v) {
                                          setState(() => _dragValueMs = null);
                                          unawaited(
                                            widget.onSeek(
                                              Duration(milliseconds: v.round()),
                                            ),
                                          );
                                          _scheduleAutoHide();
                                        },
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _fmt(displayDur),
                                    style: SkiftTheme.mono(
                                      color: Colors.white.withAlpha(185),
                                      size: 11,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  JiggTapRegion(
                                    child: IconButton(
                                      key: const Key(
                                        'fullscreen_video_exit_button',
                                      ),
                                      tooltip: 'Exit fullscreen',
                                      icon: const JiggAnimatedChild(
                                        motion: JiggMotion.liftTilt,
                                        child: Icon(
                                          Icons.fullscreen_exit_rounded,
                                          color: Colors.white,
                                          size: 24,
                                        ),
                                      ),
                                      onPressed: _exitFullscreen,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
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

class _VideoIconCircle extends StatelessWidget {
  const _VideoIconCircle({
    required this.semanticLabel,
    required this.icon,
    required this.size,
    required this.iconSize,
    required this.onTap,
  });

  final String semanticLabel;
  final IconData icon;
  final double size;
  final double iconSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(140),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withAlpha(42),
              width: 0.9,
            ),
          ),
          child: Icon(icon, color: Colors.white, size: iconSize),
        ),
      ),
    );
  }
}

class _OverlayPillButton extends StatelessWidget {
  const _OverlayPillButton({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: foreground,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
