import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/player_appearance.dart';
import '../../core/providers/skift_providers.dart';
import 'ncs_visualizer_widget.dart';

/// Pure YouTube-style 16:9 landscape full-screen NCS Visualizer stage.
///
/// Automatically rotates into immersive landscape on mobile, hides all
/// playback/settings controls, and reveals only a single Exit Fullscreen
/// button when the user taps the screen (auto-hiding after 2.8 seconds).
class NcsVisualizerScreen extends ConsumerStatefulWidget {
  const NcsVisualizerScreen({
    this.autoFromLandscape = false,
    super.key,
  });

  /// Whether a full-screen [NcsVisualizerScreen] route is currently open.
  static bool isOpen = false;

  /// When true, opened automatically by rotating the device to landscape:
  /// does not lock orientation so rotating back to portrait auto-exits.
  final bool autoFromLandscape;

  static Future<void> show(
    BuildContext context, {
    bool autoFromLandscape = false,
  }) {
    if (isOpen) return Future<void>.value();
    try {
      final settings =
          ProviderScope.containerOf(context, listen: false).read(appSettingsProvider);
      if (settings.carDapMode ||
          settings.playerAppearance != MusicPlayerAppearance.classic ||
          settings.classicPlayerStyle != ClassicPlayerStyle.defaultStyle) {
        return Future<void>.value();
      }
    } catch (_) {
      return Future<void>.value();
    }
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        opaque: true,
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => NcsVisualizerScreen(
          autoFromLandscape: autoFromLandscape,
        ),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: child,
          );
        },
      ),
    );
  }

  @override
  ConsumerState<NcsVisualizerScreen> createState() =>
      _NcsVisualizerScreenState();
}

class _NcsVisualizerScreenState extends ConsumerState<NcsVisualizerScreen> {
  static bool get _isMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  bool _showFullscreenButton = false;
  bool _keepStatusHidden = false;
  bool _autoPoppingForPortrait = false;
  Timer? _autoHideTimer;
  DateTime _lastToggleAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    NcsVisualizerScreen.isOpen = true;
    _keepStatusHidden = ref.read(appSettingsProvider).miscHideStatusBar;
    if (_isMobilePlatform) {
      if (!widget.autoFromLandscape) {
        unawaited(
          SystemChrome.setPreferredOrientations(const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]),
        );
      }
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
      );
    }
  }

  @override
  void dispose() {
    NcsVisualizerScreen.isOpen = false;
    _autoHideTimer?.cancel();
    if (_isMobilePlatform) {
      if (!widget.autoFromLandscape) {
        unawaited(
          SystemChrome.setPreferredOrientations(const [
            DeviceOrientation.portraitUp,
            DeviceOrientation.portraitDown,
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]),
        );
      }
      unawaited(
        SystemChrome.setEnabledSystemUIMode(
          _keepStatusHidden
              ? SystemUiMode.immersiveSticky
              : SystemUiMode.edgeToEdge,
        ),
      );
    }
    super.dispose();
  }

  void _scheduleAutoHide() {
    _autoHideTimer?.cancel();
    if (!ref.read(audioControllerProvider).isPlaying) return;
    _autoHideTimer = Timer(const Duration(milliseconds: 2800), () {
      if (mounted &&
          _showFullscreenButton &&
          ref.read(audioControllerProvider).isPlaying) {
        setState(() => _showFullscreenButton = false);
      }
    });
  }

  void _toggleFullscreenButton() {
    // Deduplicate when both PlatformView onTapStage and outer GestureDetector fire
    final now = DateTime.now();
    if (now.difference(_lastToggleAt).inMilliseconds < 180) return;
    _lastToggleAt = now;
    if (!mounted) return;
    final next = !_showFullscreenButton;
    setState(() => _showFullscreenButton = next);
    if (next) {
      _scheduleAutoHide();
    } else {
      _autoHideTimer?.cancel();
    }
  }

  void _togglePlayPause() {
    HapticFeedback.lightImpact();
    final audioCtrl = ref.read(audioControllerProvider.notifier);
    final wasPlaying = ref.read(audioControllerProvider).isPlaying;
    unawaited(audioCtrl.togglePlayPause());
    if (wasPlaying) {
      // Pausing: keep overlay visible until user resumes or taps to hide
      _autoHideTimer?.cancel();
    } else {
      // Resuming: auto-hide cleanly after 2.8s
      _autoHideTimer?.cancel();
      _autoHideTimer = Timer(const Duration(milliseconds: 2800), () {
        if (mounted && _showFullscreenButton) {
          setState(() => _showFullscreenButton = false);
        }
      });
    }
  }

  void _skipPrevious() {
    HapticFeedback.selectionClick();
    unawaited(ref.read(audioControllerProvider.notifier).skipPrevious());
    _scheduleAutoHide();
  }

  void _skipNext() {
    HapticFeedback.selectionClick();
    unawaited(ref.read(audioControllerProvider.notifier).skipNext());
    _scheduleAutoHide();
  }

  void _exitFullscreen() {
    HapticFeedback.selectionClick();
    _autoHideTimer?.cancel();
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.autoFromLandscape && !_autoPoppingForPortrait) {
      final sz = MediaQuery.sizeOf(context);
      if (sz.height > sz.width) {
        _autoPoppingForPortrait = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        });
      }
    }

    final playback = ref.watch(
      audioControllerProvider.select(
        (s) => (
          track: s.currentTrack,
          isPlaying: s.isPlaying,
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('ncs_visualizer_screen'),
        backgroundColor: Colors.black,
        body: GestureDetector(
          key: const Key('ncs_fullscreen_tap_surface'),
          behavior: HitTestBehavior.opaque,
          onTap: _toggleFullscreenButton,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Clean 16:9 YouTube-style landscape NCS Visualizer canvas
              Center(
                child: AspectRatio(
                  key: const Key('ncs_fullscreen_aspect_stage'),
                  aspectRatio: 16.0 / 9.0,
                  child: NcsVisualizerWidget(
                    track: playback.track,
                    eagerTouchCapture: true,
                    onTapStage: _toggleFullscreenButton,
                  ),
                ),
              ),

              // 2. Tap-only center Previous / Pause-Resume / Next transport row
              Center(
                child: IgnorePointer(
                  ignoring: !_showFullscreenButton,
                  child: AnimatedOpacity(
                    key: const Key('ncs_fullscreen_play_pause_opacity'),
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    opacity: _showFullscreenButton ? 1.0 : 0.0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _FullscreenTransportCircle(
                          key: const Key('ncs_visualizer_fullscreen_prev'),
                          size: 48,
                          iconSize: 28,
                          icon: Icons.skip_previous_rounded,
                          tooltip: 'Previous track',
                          onTap: _skipPrevious,
                        ),
                        const SizedBox(width: 32),
                        _FullscreenTransportCircle(
                          key: const Key(
                            'ncs_visualizer_fullscreen_play_pause',
                          ),
                          size: 60,
                          iconSize: 34,
                          icon: playback.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          tooltip: playback.isPlaying ? 'Pause' : 'Resume',
                          onTap: _togglePlayPause,
                        ),
                        const SizedBox(width: 32),
                        _FullscreenTransportCircle(
                          key: const Key('ncs_visualizer_fullscreen_next'),
                          size: 48,
                          iconSize: 28,
                          icon: Icons.skip_next_rounded,
                          tooltip: 'Next track',
                          onTap: _skipNext,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. Tap-only Exit Fullscreen button (bottom-right)
              Positioned(
                right: 16,
                bottom: 14,
                child: SafeArea(
                  top: false,
                  left: false,
                  child: IgnorePointer(
                    ignoring: !_showFullscreenButton,
                    child: AnimatedOpacity(
                      key: const Key('ncs_fullscreen_exit_opacity'),
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      opacity: _showFullscreenButton ? 1.0 : 0.0,
                      child: Tooltip(
                        message: 'Exit fullscreen',
                        child: Semantics(
                          button: true,
                          label: 'Exit fullscreen',
                          child: GestureDetector(
                            key: const Key(
                              'ncs_visualizer_exit_fullscreen_button',
                            ),
                            behavior: HitTestBehavior.opaque,
                            onTap: _exitFullscreen,
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.black.withAlpha(156),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withAlpha(46),
                                  width: 0.85,
                                ),
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.fullscreen_exit_rounded,
                                  size: 22,
                                  color: Colors.white,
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
            ],
          ),
        ),
      ),
    );
  }
}

class _FullscreenTransportCircle extends StatelessWidget {
  const _FullscreenTransportCircle({
    required this.size,
    required this.iconSize,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    super.key,
  });

  final double size;
  final double iconSize;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Colors.black.withAlpha(156),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withAlpha(56),
                width: 0.9,
              ),
            ),
            child: Center(
              child: Icon(
                icon,
                size: iconSize,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
