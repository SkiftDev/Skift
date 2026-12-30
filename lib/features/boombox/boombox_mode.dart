import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../core/providers/skift_providers.dart';
import 'boombox_deck.dart';
import 'boombox_player.dart';

const _night = Color(0xff100a19);
const _lime = Color(0xff96dc62);

/// A separate listening session. Leaving it restores the underlying player style.
class BoomBoxEntry extends StatelessWidget {
  const BoomBoxEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _night,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xff712136), Color(0xff291329), _night],
          ),
        ),
        child: InkWell(
          key: const Key('open_boombox_mode'),
          onTap: () => BoomBoxMode.open(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 14, 14),
            child: Row(
              children: [
                Flexible(
                  flex: 3,
                  child: Transform.rotate(
                    angle: -.095,
                    child: Image.asset(
                      boomBoxDeck,
                      cacheWidth: 300,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  flex: 7,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SKIFT  /  HI-FI',
                        style: TextStyle(
                          color: _lime,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.6,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'BoomBox Mode',
                        style: TextStyle(
                          color: Color(0xfffff3db),
                          fontFamily: 'Urbanist',
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          letterSpacing: -.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: _lime, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BoomBoxMode extends ConsumerStatefulWidget {
  const BoomBoxMode({super.key});

  // The full-height cut plays once, including on devices that saw the 4:5 cut.
  static const seenKey = 'skift_boombox_intro_seen_v2';
  static const intro = 'assets/boombox/intro.mp4';
  static int _openCount = 0;

  /// True while a [BoomBoxMode] route is mounted so global listeners such as
  /// auto-opening [NowPlayingSheet] do not interrupt BoomBox playback.
  static bool get isOpen => _openCount > 0;

  static Future<void> open(BuildContext context) async {
    if (ModalRoute.isCurrentOf(context) == false) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: '/boombox'),
        pageBuilder: (_, __, ___) => const BoomBoxMode(),
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  ConsumerState<BoomBoxMode> createState() => _BoomBoxModeState();
}

class _BoomBoxModeState extends ConsumerState<BoomBoxMode>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 740),
  );
  VideoPlayerController? _film;
  SharedPreferences? _prefs;
  Timer? _stall;
  Duration _position = Duration.zero;
  bool _started = false,
      _finished = false,
      _immersive = false,
      _inForeground = true;
  late final ProviderContainer _scope;
  String? _pausedTrack;
  Future<void>? _pausing;

  @override
  void initState() {
    super.initState();
    BoomBoxMode._openCount++;
    _scope = ProviderScope.containerOf(context, listen: false);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_start());
    });
  }

  Future<void> _start() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      if (_prefs!.getBool(BoomBoxMode.seenKey) == true) {
        _finish(completed: false, instant: true);
        return;
      }
      _immersive = !ref.read(appSettingsProvider).miscHideStatusBar;
      if (_immersive) {
        unawaited(
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
        );
      }
      final film = VideoPlayerController.asset(
        BoomBoxMode.intro,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      _film = film;
      await film.initialize().timeout(const Duration(seconds: 7));
      if (!mounted || _finished) return;
      final audio = ref.read(audioControllerProvider);
      if (audio.isPlaying && audio.currentTrack != null) {
        _pausedTrack = audio.currentTrack!.id;
        _pausing = ref.read(audioControllerProvider.notifier).pause();
        await _pausing!.timeout(const Duration(seconds: 3));
      }
      if (!mounted || _finished) return;
      setState(() => _started = true);
      film.addListener(_tick);
      _armTimeout();
      if (_inForeground) await film.play();
    } catch (_) {
      // An unsupported decoder must never prevent listening or mark a first view.
      if (mounted) _finish(completed: false);
    }
  }

  void _armTimeout() {
    _stall?.cancel();
    if (_inForeground) {
      _stall =
          Timer(const Duration(seconds: 6), () => _finish(completed: false));
    }
  }

  void _tick() {
    final value = _film!.value;
    if (_finished) return;
    if (value.isCompleted || value.hasError) {
      _finish(completed: value.isCompleted && !value.hasError);
    } else if (value.position > _position) {
      _position = value.position;
      _armTimeout();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
    if (!_started || _finished) return;
    if (_inForeground) {
      _armTimeout();
      unawaited(_film!.play());
    } else {
      _stall?.cancel();
      unawaited(_film!.pause());
    }
  }

  void _restore() {
    if (_immersive) {
      _immersive = false;
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    final id = _pausedTrack;
    _pausedTrack = null;
    if (id != null) unawaited(_resume(id));
  }

  Future<void> _resume(String id) async {
    try {
      await _pausing;
      final audio = _scope.read(audioControllerProvider);
      if (!audio.isPlaying && audio.currentTrack?.id == id) {
        await _scope.read(audioControllerProvider.notifier).play();
      }
    } catch (_) {
      // Playback may already have been torn down by the host.
    }
  }

  void _finish({required bool completed, bool instant = false}) {
    if (!mounted || _finished) return;
    _stall?.cancel();
    _film?.removeListener(_tick);
    if (completed) unawaited(_prefs!.setBool(BoomBoxMode.seenKey, true));
    if (!completed) _release();
    _restore();
    setState(() => _finished = true);
    if (instant ||
        ref.read(appSettingsProvider).reduceMotion ||
        MediaQuery.disableAnimationsOf(context)) {
      _reveal.value = 1;
      _release();
    } else {
      _reveal.forward().then((_) {
        if (mounted) setState(_release);
      });
    }
  }

  void _release() {
    final film = _film;
    _film = null;
    if (film != null) {
      film.removeListener(_tick);
      unawaited(film.dispose());
    }
  }

  @override
  void dispose() {
    if (BoomBoxMode._openCount > 0) BoomBoxMode._openCount--;
    WidgetsBinding.instance.removeObserver(this);
    _stall?.cancel();
    _release();
    _restore();
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = _reveal.drive(CurveTween(curve: Curves.easeInOutCubic));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Material(
        color: _night,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_started && _film != null) _Cinema(_film!),
            if (_finished)
              FadeTransition(
                opacity: fade,
                child: ScaleTransition(
                  scale: Tween(begin: 1.055, end: 1.0).animate(fade),
                  child: const BoomBoxPlayer(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The 9:20 render keeps every title and control inside its central 4:5 region.
class _Cinema extends StatelessWidget {
  const _Cinema(this.controller);
  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) {
          // Crop only the extra stage on shorter phones. In landscape, cap
          // the zoom at the safe area so the text and dial stay visible.
          final size = controller.value.size;
          final displayWidth = box.maxWidth.clamp(
            box.maxHeight * size.aspectRatio,
            box.maxHeight * .8,
          );
          return ClipRect(
            child: OverflowBox(
              minWidth: displayWidth,
              maxWidth: displayWidth,
              minHeight: displayWidth / size.aspectRatio,
              maxHeight: displayWidth / size.aspectRatio,
              child: VideoPlayer(controller),
            ),
          );
        },
      ),
    );
  }
}
