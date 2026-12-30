import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/launcher_icon.dart';
import '../../core/services/window_focus_service.dart';
import '../../shared/widgets/launcher_wordmark.dart';

const String kSkiftSplashAnimationAsset =
    'assets/animations/glide-default.json';

Future<LottieComposition?> preloadLauncherSplash() async {
  await LauncherIcons.startupIcon();
  const asset = kSkiftSplashAnimationAsset;
  try {
    return await AssetLottie(asset).load();
  } catch (error) {
    // The splash widget can still load the original animation directly.
    debugPrint('Unable to preload $asset: $error');
    return null;
  }
}

/// The destination stays in the same slot as the cold-start overlay lifts.
class SkiftSplashScreen extends StatefulWidget {
  const SkiftSplashScreen({
    required this.child,
    required this.onCompleted,
    this.reduceMotion = false,
    this.preloadedComposition,
    this.fallbackTimeout = const Duration(milliseconds: 5000),
    super.key,
  });

  final Widget child;
  final VoidCallback onCompleted;
  final bool reduceMotion;
  final LottieComposition? preloadedComposition;
  final Duration fallbackTimeout;

  @override
  State<SkiftSplashScreen> createState() => _SkiftSplashScreenState();
}

const _exitMs = 860;
const _splashPlaybackSpeed = 1.25;

class _SkiftSplashScreenState extends State<SkiftSplashScreen>
    with TickerProviderStateMixin {
  final _logo = GlobalKey();
  final _homeFrame = SnapshotController();
  late final _playback = AnimationController(vsync: this)
    ..addListener(_onPlayback);
  late final _exit = AnimationController(vsync: this);
  Timer? _fallback;
  bool _showDestination = false;
  bool _leaving = false;
  bool _done = false;
  Rect? _target;

  @override
  void initState() {
    super.initState();
    if (!widget.reduceMotion) {
      unawaited(AppWindowFocus.setSplashMotionActive(true));
    }
    // Present frame zero before starting the ticker.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fallback = Timer(widget.fallbackTimeout, _finish);
      final composition = widget.preloadedComposition;
      if (composition != null) _play(composition);
    });
  }

  void _play(LottieComposition composition) {
    if (!mounted || _done || _playback.duration != null) return;
    final baseDuration = composition.duration > Duration.zero
        ? composition.duration
        : const Duration(milliseconds: 2500);
    _playback.duration = Duration(
      microseconds:
          (baseDuration.inMicroseconds / _splashPlaybackSpeed).round(),
    );
    if (widget.reduceMotion) {
      _playback.value = 1;
    } else {
      _playback.forward();
    }
  }

  @override
  void didUpdateWidget(SkiftSplashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Saved accessibility settings can finish loading after frame zero.
    if (widget.reduceMotion && !oldWidget.reduceMotion && !_done) {
      if (_leaving) {
        scheduleMicrotask(_finish);
      } else if (_playback.isAnimating) {
        _playback.value = 1;
      }
    }
  }

  void _onPlayback() {
    // Use the final frames of Glide
    // to lay out and paint the actual destination behind the black layer.
    if (!_showDestination && _playback.value >= 0.89) {
      setState(() => _showDestination = true);
    }
    // Take the snapshot only after Home has had time to lay out the
    // selected tab. A hidden Home must never cover another destination.
    if (!widget.reduceMotion &&
        !_homeFrame.allowSnapshotting &&
        _playback.value >= .96 &&
        _measureHeader() != null) {
      _homeFrame.allowSnapshotting = true;
    }
    if (!_playback.isCompleted || _leaving) return;
    _leaving = true;
    _fallback?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _done) return;
      _target = widget.reduceMotion ? null : _measureHeader();
      _exit.duration = Duration(milliseconds: _target == null ? 280 : _exitMs);
      _exit.forward().then((_) => _finish());
    });
  }

  Rect? _measureHeader() {
    final header = _logo.currentContext;
    if (header == null || !TickerMode.getValuesNotifier(header).value.enabled) {
      return null;
    }
    // Measure inside the app's DPI transform, including safe areas and rails.
    final logo = header.findRenderObject() as RenderBox;
    final origin = logo.localToGlobal(
      Offset.zero,
      ancestor: context.findRenderObject(),
    );
    return origin & logo.size;
  }

  void _finish() {
    if (!mounted || _done) return;
    _fallback?.cancel();
    _homeFrame.allowSnapshotting = false;
    _playback.stop();
    _exit.stop();
    setState(() {
      _done = true;
      _showDestination = true;
    });
    unawaited(AppWindowFocus.setSplashMotionActive(false));
    widget.onCompleted();
  }

  @override
  void dispose() {
    _fallback?.cancel();
    if (!_done) unawaited(AppWindowFocus.setSplashMotionActive(false));
    _homeFrame.dispose();
    _playback.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _done,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_showDestination)
            _SplashScope(
              logo: _logo,
              frame: _homeFrame,
              motion: _done || widget.reduceMotion ? null : _exit,
              child: RepaintBoundary(child: widget.child),
            ),
          if (!_done)
            BlockSemantics(
              key: const Key('skift_cold_start_splash'),
              child: AbsorbPointer(child: _buildOverlay(context)),
            ),
        ],
      ),
    );
  }

  Widget _buildOverlay(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final composition = widget.preloadedComposition;
    final width = math.min(size.width * .80, math.min(size.height, 350.0));
    final lottie = composition != null
        ? SplashArtwork(
            composition: composition, controller: _playback, width: width)
        : Lottie.asset(
            kSkiftSplashAnimationAsset,
            controller: _playback,
            width: width,
            fit: BoxFit.contain,
            frameRate: FrameRate.max,
            repeat: false,
            addRepaintBoundary: false,
            onLoaded: _play,
            errorBuilder: (context, error, stackTrace) {
              scheduleMicrotask(_finish);
              return const SizedBox.shrink();
            },
          );

    // Glide places the 320-wide wordmark at (80, 126) on a 480 × 360 canvas.
    final icon = LauncherIcons.active.value;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final inkWidth = width * 320 / 480;
    const inkOffset = Offset.zero;
    final header = icon.wordmark(
      context,
      width: inkWidth,
      key: const Key('splash_flying_wordmark'),
    );

    return AnimatedBuilder(
      animation: _exit,
      child: RepaintBoundary(child: lottie),
      builder: (context, child) {
        final target = _target;
        final t = _exit.value;
        final fade = target == null
            ? Curves.easeInOut.transform(t)
            : _interval(100, 580, t, Curves.easeInOut);
        final flight = target == null
            ? 0.0
            : _interval(0, 700, t, const Cubic(0.6, 0, 0.2, 1));
        final blend =
            target == null ? fade : _interval(285, 405, t, Curves.easeInOut);
        // Overlap like-colored strokes so the wordmark stays bright as the
        // stationary Lottie hands off to its vector header.
        final overlap = dark && target != null ? blend * (1 - blend) : 0.0;
        final delta = target == null
            ? Offset.zero
            : target.center - size.center(Offset.zero) - inkOffset;
        // A continuous arc through the reference's 22% x / 72% y waypoint.
        final x = flight * flight * (0.4 + 0.6 * flight);
        final y = flight * (1.69 - 0.69 * flight);
        final scale = target == null
            ? 1.0
            : 1 + (target.width / inkWidth - 1) * flight * (0.8 + 0.2 * flight);
        final background =
            ColoredBox(color: Colors.black.withValues(alpha: 1 - fade));
        return Stack(
          fit: StackFit.expand,
          children: [
            if (fade < 0.5)
              AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light.copyWith(
                  statusBarColor: Colors.transparent,
                  systemNavigationBarColor: Colors.transparent,
                ),
                child: background,
              )
            else
              background,
            Center(
              child: Transform.translate(
                offset: Offset(delta.dx * x, delta.dy * y) + inkOffset,
                child: Transform.scale(
                  scale: scale,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.translate(
                        offset: -inkOffset,
                        child:
                            Opacity(opacity: 1 - blend + overlap, child: child),
                      ),
                      if (_showDestination && !widget.reduceMotion)
                        Opacity(
                          opacity: target == null ? 0 : blend + overlap,
                          child: header,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The preloaded splash only needs paint updates. Keep one drawable alive
/// across the Home mount and drive it directly from the display ticker.
class SplashArtwork extends StatefulWidget {
  const SplashArtwork(
      {super.key,
      required this.composition,
      required this.controller,
      required this.width});
  final LottieComposition composition;
  final Animation<double> controller;
  final double width;

  @override
  State<SplashArtwork> createState() => _SplashArtworkState();
}

class _SplashArtworkState extends State<SplashArtwork> {
  late _ArtworkPainter painter;
  @override
  void initState() {
    super.initState();
    painter = _ArtworkPainter(widget.composition, widget.controller);
  }

  @override
  void didUpdateWidget(SplashArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.composition != widget.composition ||
        oldWidget.controller != widget.controller) {
      painter = _ArtworkPainter(widget.composition, widget.controller);
    }
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(
            widget.width, widget.width / painter.drawable.size.aspectRatio),
        painter: painter,
      );
}

class _ArtworkPainter extends CustomPainter {
  _ArtworkPainter(LottieComposition composition, this.animation)
      : drawable = LottieDrawable(composition, frameRate: FrameRate.max),
        super(repaint: animation);

  final LottieDrawable drawable;
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    drawable.setProgress(animation.value);
    drawable.draw(canvas, Offset.zero & size, fit: BoxFit.contain);
  }

  @override
  bool shouldRepaint(_ArtworkPainter oldDelegate) =>
      oldDelegate.drawable != drawable;
}

double _interval(
  int start,
  int end,
  double t, [
  Curve curve = const Cubic(0.22, 1, 0.36, 1),
]) {
  return Interval(start / _exitMs, end / _exitMs, curve: curve).transform(t);
}

class _SplashScope extends InheritedWidget {
  const _SplashScope({
    required this.logo,
    required this.frame,
    required this.motion,
    required super.child,
  });

  final GlobalKey logo;
  final SnapshotController frame;
  final Animation<double>? motion;

  static _SplashScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SplashScope>();

  @override
  bool updateShouldNotify(_SplashScope oldWidget) =>
      logo != oldWidget.logo || motion != oldWidget.motion;
}

/// Only the visible Home tab participates, even if Home is kept alive in
/// the shell's IndexedStack while launching into a different tab.
class SplashHomeLogo extends StatelessWidget {
  const SplashHomeLogo({super.key, required this.logoKey});
  final Key logoKey;

  @override
  Widget build(BuildContext context) {
    final scope = _SplashScope.of(context);
    return Opacity(
      key: scope?.logo,
      opacity: scope?.motion == null ? 1 : 0,
      child: ValueListenableBuilder<LauncherIcon>(
        valueListenable: LauncherIcons.active,
        builder: (context, icon, _) => icon.wordmark(context, key: logoKey),
      ),
    );
  }
}

/// Cache the whole shell, including the navigation backdrop, for the
/// logo flight. Access checks and onboarding remain live outside this layer.
class SplashHomeFrame extends StatelessWidget {
  const SplashHomeFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = _SplashScope.of(context);
    if (scope == null) return child;
    return SnapshotWidget(
      controller: scope.frame,
      mode: SnapshotMode.permissive,
      autoresize: true,
      child: child,
    );
  }
}

/// The overlay fades the rail and feed together. Pause their animation
/// tickers until the live shell takes over from the snapshot.
class SplashReveal extends StatelessWidget {
  const SplashReveal({super.key, required this.child}) : _feed = false;
  const SplashReveal.feed({super.key, required this.child}) : _feed = true;

  final Widget child;
  final bool _feed;

  @override
  Widget build(BuildContext context) {
    final content = TickerMode(
      enabled: _SplashScope.of(context)?.motion == null,
      child: RepaintBoundary(child: child),
    );
    return _feed ? Expanded(child: content) : content;
  }
}
