import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../ncs_visualizer_screen.dart';
import '../ncs_visualizer_state.dart';
import '../ncs_visualizer_widget.dart';

/// Minimalist FPS frame-rate gauge SVG icon replacing the bullet dot.
const String _kFpsBadgeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">
  <rect x="2.5" y="4.5" width="19" height="15" rx="3"/>
  <path d="M7 15a5 5 0 0 1 10 0"/>
  <path d="M12 15l2.6-3.2"/>
  <circle cx="12" cy="15" r="1.1" fill="currentColor" stroke="none"/>
</svg>
''';

/// Full-width edge-to-edge 16:9 landscape NCS WebGL2 visualizer stage matching
/// the exact dimensions of `NowPlayingVideoStage`.
///
/// Automatically hides the FPS & fullscreen overlay while audio is playing and
/// reveals them smoothly whenever the stage is touched or tapped.
class NowPlayingNcsStage extends ConsumerStatefulWidget {
  const NowPlayingNcsStage({
    required this.track,
    required this.maxWidth,
    required this.maxHeight,
    required this.onOpenSettings,
    super.key,
  });

  final MediaTrack track;
  final double maxWidth;
  final double maxHeight;
  final VoidCallback onOpenSettings;

  @override
  ConsumerState<NowPlayingNcsStage> createState() => _NowPlayingNcsStageState();
}

class _NowPlayingNcsStageState extends ConsumerState<NowPlayingNcsStage> {
  static const Duration _kAutoHideDelay = Duration(milliseconds: 2800);

  NcsWebGlTelemetry _telemetry = const NcsWebGlTelemetry();
  bool _overlayRevealed = false;
  Timer? _autoHideTimer;

  void _revealOverlay() {
    final isPlaying = ref.read(audioControllerProvider).isPlaying;
    if (!isPlaying) {
      _autoHideTimer?.cancel();
      if (!_overlayRevealed) {
        setState(() => _overlayRevealed = true);
      }
      return;
    }

    if (!_overlayRevealed) {
      setState(() => _overlayRevealed = true);
    }
    _scheduleAutoHide();
  }

  void _scheduleAutoHide() {
    _autoHideTimer?.cancel();
    _autoHideTimer = Timer(_kAutoHideDelay, () {
      if (!mounted) return;
      if (ref.read(audioControllerProvider).isPlaying) {
        setState(() => _overlayRevealed = false);
      }
    });
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(ncsVisualizerSettingsProvider);
    final isPlaying = ref.watch(
      audioControllerProvider.select((s) => s.isPlaying),
    );

    // Hide overlay cleanly whenever playback starts
    ref.listen<bool>(
      audioControllerProvider.select((s) => s.isPlaying),
      (prev, next) {
        if (next && prev != true) {
          _autoHideTimer?.cancel();
          if (_overlayRevealed && mounted) {
            setState(() => _overlayRevealed = false);
          }
        }
      },
    );

    final accent = settings.genre.isPrismatic
        ? const Color(0xFF4CFCF0)
        : settings.genre.primary;
    final fpsIconColor =
        _telemetry.audioFlowing ? const Color(0xFF1FFF0A) : accent;

    // Exact same full-width 16:9 edge-to-edge footprint as NowPlayingVideoStage
    const targetAspect = 16.0 / 9.0;
    final stageW = widget.maxWidth;
    final stageH = math.min(widget.maxHeight, stageW / targetAspect);

    final showOverlay = !isPlaying || _overlayRevealed;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _revealOverlay(),
      child: SizedBox(
        key: const Key('now_playing_ncs_landscape_stage'),
        width: stageW,
        height: stageH,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Live 60-120 FPS WebGL2 NCS visualizer (edge-to-edge full width)
              NcsVisualizerWidget(
                track: widget.track,
                eagerTouchCapture: true,
                onTapStage: _revealOverlay,
                onTelemetryChanged: (t) {
                  if (!mounted) return;
                  setState(() => _telemetry = t);
                },
              ),

              // Auto-hiding FPS SVG indicator + Fullscreen button
              Positioned(
                top: 8,
                right: 10,
                child: IgnorePointer(
                  ignoring: !showOverlay,
                  child: AnimatedOpacity(
                    key: const Key('now_playing_ncs_overlay_opacity'),
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    opacity: showOverlay ? 1.0 : 0.0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          key: const Key('now_playing_ncs_fps_badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(150),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withAlpha(32),
                              width: 0.7,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SvgPicture.string(
                                _kFpsBadgeSvg,
                                key: const Key('now_playing_ncs_fps_svg_icon'),
                                width: 12.5,
                                height: 12.5,
                                colorFilter: ColorFilter.mode(
                                  fpsIconColor,
                                  BlendMode.srcIn,
                                ),
                              ),
                              const SizedBox(width: 4.5),
                              Text(
                                '${(_telemetry.ready ? _telemetry.fps.round() : settings.fps)} FPS',
                                style: SkiftTheme.mono(
                                  color: Colors.white.withAlpha(225),
                                  size: 8.4,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        _StageCornerButton(
                          key: const Key('now_playing_ncs_fullscreen_btn'),
                          icon: Icons.fullscreen_rounded,
                          semanticLabel: 'Fullscreen NCS Visualizer',
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _scheduleAutoHide();
                            NcsVisualizerScreen.show(context);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StageCornerButton extends StatelessWidget {
  const _StageCornerButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(155),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withAlpha(38),
              width: 0.75,
            ),
          ),
          child: Icon(
            icon,
            size: 16,
            color: Colors.white.withAlpha(230),
          ),
        ),
      ),
    );
  }
}
