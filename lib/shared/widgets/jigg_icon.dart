import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';
import 'inline_svg_icons.dart';
import 'lumino_icons.dart';

/// Context-aware physical motion profiles inspired by Jiggicons (jiggicons.com).
enum JiggMotion {
  /// Spring-driven 110-degree mechanical turn with soft settle (Settings gear)
  spinSpring,

  /// Organic pendulum rock with lag settle (Moon, Sun, Timer)
  pendulumRock,

  /// Authentic double-thump cardiac pulse (Heart / Liked Music)
  heartbeat,

  /// Tactile squash-and-pop elastic bounce (Headphones, Radio, Quality)
  elasticPop,

  /// Upward folder lift with subtle tilt (Local Music Vault)
  liftTilt,

  /// Crisp upward bar surge + settle (Listening Stats)
  surgeUp,

  /// Full 360-degree snappy spring spin (Replay / Refresh)
  fullSpin,

  /// Playful chime wiggle + micro-pop (About, Sound, Motion)
  chimeWiggle,

  /// High-energy elastic jelly heart pop with squash-and-stretch, hop & wobble
  superHeartJigg,
}

/// Coordinates sound + haptic feedback for interactive Jiggicons while honoring
/// `AppSettingsState.soundsEnabled` and `AppSettingsState.hapticsEnabled`.
class JiggFeedback {
  const JiggFeedback._();

  static const MethodChannel _uiSoundChannel = MethodChannel(
    'com.skift.app/ui_sound',
  );

  @visibleForTesting
  static VoidCallback? onSoundPlayedForTest;

  @visibleForTesting
  static void Function(String cue)? onSoundCuePlayedForTest;

  static int _lastTapEmitMs = 0;

  @visibleForTesting
  static void resetDebounceForTest() {
    _lastTapEmitMs = 0;
  }

  static void playTap(WidgetRef ref, {bool forceSound = false}) {
    final settings = ref.read(appSettingsProvider);
    if (forceSound || settings.soundsEnabled) {
      _emitCue('tap');
    }
    if (settings.hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
  }

  /// Plays the tactile tap sound (and optional haptic) using a [BuildContext]
  /// when a widget is not a [ConsumerWidget] (e.g. [JiggTapRegion] or
  /// [JiggAnimatedChild]). Deduplicates within 60ms so parent tap handlers
  /// calling [playTap] never double-fire.
  static void playTapFromContext(
    BuildContext context, {
    bool emitHaptic = false,
  }) {
    try {
      final settings = ProviderScope.containerOf(context, listen: false)
          .read(appSettingsProvider);
      if (settings.soundsEnabled) {
        _emitCue('tap');
      }
      if (emitHaptic && settings.hapticsEnabled) {
        HapticFeedback.selectionClick();
      }
    } catch (_) {
      // Widget rendered outside a ProviderScope (isolated preview/test).
    }
  }

  static void playToggle(
    WidgetRef ref, {
    required bool enabled,
    bool isSoundsMasterToggle = false,
  }) {
    final settings = ref.read(appSettingsProvider);
    if (settings.soundsEnabled) {
      final cue = isSoundsMasterToggle && enabled
          ? 'enable'
          : (enabled ? 'tap' : 'toggle_off');
      _emitCue(cue, bypassDebounce: true);
    }
    if (settings.hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
  }

  static void _emitCue(String cue, {bool bypassDebounce = false}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!bypassDebounce && cue == 'tap' && (nowMs - _lastTapEmitMs) < 60) {
      return;
    }
    if (cue == 'tap' || bypassDebounce) {
      _lastTapEmitMs = nowMs;
    }
    onSoundPlayedForTest?.call();
    onSoundCuePlayedForTest?.call(cue);
    unawaited(_playNativeOrSystem(cue));
  }

  static Future<void> _playNativeOrSystem(String cue) async {
    try {
      await _uiSoundChannel.invokeMethod<Object?>(
        'play',
        <String, Object>{'cue': cue},
      );
    } on MissingPluginException {
      // Fallback for headless tests, desktop, or older debug APKs before rebuild
      await SystemSound.play(SystemSoundType.click).catchError((_) {});
    } catch (_) {
      await SystemSound.play(SystemSoundType.click).catchError((_) {});
    }
  }
}

/// Controller allowing a parent row or tile to trigger its nested [JiggIcon]'s
/// physical click motion directly on tap.
class JiggIconController extends ChangeNotifier {
  int _triggerCount = 0;

  int get triggerCount => _triggerCount;

  void jiggle() {
    _triggerCount++;
    notifyListeners();
  }
}

/// Interactive duotone SVG icon inspired by Jiggicons:
/// - Plays context-aware spring motion on tap or via [controller.jiggle()]
/// - Automatically stays still when `AppSettingsState.reduceMotion` is enabled
/// - Emits tactile click sound when `AppSettingsState.soundsEnabled` is enabled
class JiggIcon extends ConsumerStatefulWidget {
  const JiggIcon({
    required this.svgAsset,
    required this.color,
    super.key,
    this.size = 20,
    this.motion = JiggMotion.elasticPop,
    this.controller,
    this.onTap,
    this.playSoundOnSelfTap = true,
    this.preserveColors = false,
    this.iconFamily,
    this.svgStringOverride,
  });

  final String svgAsset;
  final Color color;
  final double size;
  final JiggMotion motion;
  final JiggIconController? controller;
  final VoidCallback? onTap;
  final bool playSoundOnSelfTap;
  final bool preserveColors;
  final AppIconFamily? iconFamily;
  final String? svgStringOverride;

  @override
  ConsumerState<JiggIcon> createState() => _JiggIconState();
}

class _JiggIconState extends ConsumerState<JiggIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: _durationFor(widget.motion),
    );
    widget.controller?.addListener(_onExternalTrigger);
  }

  @override
  void didUpdateWidget(covariant JiggIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onExternalTrigger);
      widget.controller?.addListener(_onExternalTrigger);
    }
    if (oldWidget.motion != widget.motion) {
      _anim.duration = _durationFor(widget.motion);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onExternalTrigger);
    _anim.dispose();
    super.dispose();
  }

  Duration _durationFor(JiggMotion m) => jiggDurationFor(m);

  void _onExternalTrigger() {
    if (!mounted) return;
    final reduceMotion = ref.read(appSettingsProvider).reduceMotion;
    if (reduceMotion) return;
    _anim.forward(from: 0);
  }

  void _handleSelfTap() {
    if (widget.playSoundOnSelfTap) {
      JiggFeedback.playTap(ref);
    }
    if (!ref.read(appSettingsProvider).reduceMotion) {
      _anim.forward(from: 0);
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final resolvedFamily = widget.preserveColors
        ? AppIconFamily.classic
        : (widget.iconFamily ?? tokens.iconFamily);
    final svg = widget.svgStringOverride != null
        ? SvgPicture.string(
            widget.svgStringOverride!,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.contain,
            colorFilter: widget.preserveColors
                ? null
                : ColorFilter.mode(widget.color, BlendMode.srcIn),
          )
        : buildInlineOrAssetSvg(
            widget.svgAsset,
            size: widget.size,
            colorFilter: widget.preserveColors
                ? null
                : ColorFilter.mode(widget.color, BlendMode.srcIn),
            iconFamily: resolvedFamily,
            lightSurface:
                LuminoIcons.useLightSurfacePalette(context, widget.color),
            muted: LuminoIcons.isMutedColor(widget.color, tokens),
          );

    final animated = AnimatedBuilder(
      animation: _anim,
      child: svg,
      builder: (context, child) => applyJiggMotion(_anim.value, widget.motion, child!),
    );

    if (widget.onTap == null) return animated;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _handleSelfTap,
      child: animated,
    );
  }
}

/// Shared physical spring duration matching Jiggicons (jiggicons.com).
Duration jiggDurationFor(JiggMotion m) {
  return switch (m) {
    JiggMotion.superHeartJigg => const Duration(milliseconds: 720),
    JiggMotion.heartbeat => const Duration(milliseconds: 520),
    JiggMotion.fullSpin => const Duration(milliseconds: 540),
    JiggMotion.spinSpring => const Duration(milliseconds: 480),
    JiggMotion.pendulumRock => const Duration(milliseconds: 500),
    JiggMotion.chimeWiggle => const Duration(milliseconds: 460),
    JiggMotion.liftTilt => const Duration(milliseconds: 420),
    JiggMotion.surgeUp => const Duration(milliseconds: 400),
    JiggMotion.elasticPop => const Duration(milliseconds: 380),
  };
}

/// Shared physical spring transform matching Jiggicons (jiggicons.com).
Widget applyJiggMotion(double t, JiggMotion motion, Widget child) {
  if (t <= 0.0 || t >= 1.0) return child;

  switch (motion) {
    case JiggMotion.spinSpring:
      final angle = Curves.easeOutBack.transform(t) * (math.pi * 0.62);
      final scale = 1.0 + 0.14 * math.sin(t * math.pi);
      return Transform.rotate(
        angle: angle * (1.0 - t * 0.25),
        child: Transform.scale(scale: scale, child: child),
      );

    case JiggMotion.pendulumRock:
      final damp = math.exp(-3.4 * t);
      final angle = math.sin(t * math.pi * 3.0) * 0.34 * damp;
      final scale = 1.0 + 0.12 * math.sin(t * math.pi);
      return Transform.rotate(
        angle: angle,
        child: Transform.scale(scale: scale, child: child),
      );

    case JiggMotion.heartbeat:
      double scale = 1.0;
      if (t < 0.22) {
        scale = 1.0 + 0.28 * (t / 0.22);
      } else if (t < 0.40) {
        scale = 1.28 - 0.32 * ((t - 0.22) / 0.18);
      } else if (t < 0.62) {
        scale = 0.96 + 0.24 * ((t - 0.40) / 0.22);
      } else {
        scale = 1.20 - 0.20 * Curves.easeOut.transform((t - 0.62) / 0.38);
      }
      return Transform.scale(scale: scale, child: child);

    case JiggMotion.elasticPop:
      final damp = math.exp(-4.2 * t);
      final scale = 1.0 + 0.26 * math.sin(t * math.pi * 2.2) * damp;
      return Transform.scale(scale: scale.clamp(0.84, 1.32), child: child);

    case JiggMotion.liftTilt:
      final lift = -4.2 * math.sin(t * math.pi);
      final tilt = -0.22 * math.sin(t * math.pi * 2.0) * (1.0 - t);
      final scale = 1.0 + 0.12 * math.sin(t * math.pi);
      return Transform.translate(
        offset: Offset(0, lift),
        child: Transform.rotate(
          angle: tilt,
          child: Transform.scale(scale: scale, child: child),
        ),
      );

    case JiggMotion.surgeUp:
      final dy = -4.5 * math.sin(t * math.pi) * (1.0 - 0.35 * t);
      final scale = 1.0 + 0.16 * math.sin(t * math.pi);
      return Transform.translate(
        offset: Offset(0, dy),
        child: Transform.scale(scale: scale, child: child),
      );

    case JiggMotion.fullSpin:
      final angle = Curves.easeOutBack.transform(t) * (math.pi * 2.0);
      return Transform.rotate(angle: angle, child: child);

    case JiggMotion.chimeWiggle:
      final damp = math.exp(-3.6 * t);
      final angle = math.sin(t * math.pi * 4.0) * 0.28 * damp;
      final scale = 1.0 + 0.15 * math.sin(t * math.pi);
      return Transform.rotate(
        angle: angle,
        child: Transform.scale(scale: scale, child: child),
      );

    case JiggMotion.superHeartJigg:
      return _applySuperHeartJiggTransform(t, child, intense: true);
  }
}

Widget _applySuperHeartJiggTransform(
  double t,
  Widget child, {
  required bool intense,
}) {
  if (t <= 0.0 || t >= 1.0) return child;

  final power = intense ? 1.0 : 0.58;
  late final double scaleX;
  late final double scaleY;
  late final double angle;
  late final double dy;

  if (t < 0.12) {
    // Anticipation squash before launch
    final p = Curves.easeInOut.transform(t / 0.12);
    scaleX = 1.0 + 0.20 * power * p;
    scaleY = 1.0 - 0.24 * power * p;
    angle = -0.14 * power * p;
    dy = 1.8 * power * p;
  } else if (t < 0.34) {
    // Explosive vertical pop + elastic overshoot + playful tilt
    final p = Curves.easeOutBack.transform((t - 0.12) / 0.22);
    scaleX = (1.20 - 0.20 * (1.0 - power)) + 0.26 * power * p;
    scaleY = (1.0 - 0.24 * power) + 0.74 * power * p;
    angle = (-0.14 + 0.42 * p) * power;
    dy = (1.8 - 9.2 * p) * power;
  } else {
    // Damped rubbery jelly wobble with out-of-phase squash-and-stretch
    final u = (t - 0.34) / 0.66;
    final damp = math.exp(-4.6 * u) * (1.0 - u * u);
    final waveX = math.cos(u * math.pi * 3.5);
    final waveY = math.cos(u * math.pi * 3.5 - 0.9);
    // Secondary cardiac pulse around u = 0.28
    final secondPulse =
        math.exp(-math.pow((u - 0.28) / 0.13, 2)) * 0.18 * power;
    scaleX = (1.0 + (0.34 * waveX * damp + secondPulse) * power)
        .clamp(0.76, 1.54);
    scaleY = (1.0 + (0.38 * waveY * damp + secondPulse) * power)
        .clamp(0.74, 1.58);
    angle = 0.28 * math.cos(u * math.pi * 3.5) * damp * power;
    dy = -7.4 * math.exp(-5.4 * u) * math.cos(u * math.pi * 2.0) * power;
  }

  return Transform.translate(
    offset: Offset(0, dy),
    child: Transform.rotate(
      angle: angle,
      child: Transform.scale(
        scaleX: scaleX,
        scaleY: scaleY,
        child: child,
      ),
    ),
  );
}

/// Picks a context-aware Jiggicons physical motion profile for standard Material
/// [IconData] icons so every icon button animates naturally on click.
JiggMotion jiggMotionForIconData(IconData icon) {
  if (icon == Icons.favorite ||
      icon == Icons.favorite_rounded ||
      icon == Icons.favorite_border ||
      icon == Icons.favorite_border_rounded) {
    return JiggMotion.heartbeat;
  }
  if (icon == Icons.refresh ||
      icon == Icons.refresh_rounded ||
      icon == Icons.sync ||
      icon == Icons.sync_rounded ||
      icon == Icons.replay ||
      icon == Icons.replay_rounded ||
      icon == Icons.repeat ||
      icon == Icons.repeat_rounded ||
      icon == Icons.repeat_one_rounded) {
    return JiggMotion.fullSpin;
  }
  if (icon == Icons.settings ||
      icon == Icons.settings_rounded ||
      icon == Icons.palette_rounded ||
      icon == Icons.palette_outlined ||
      icon == Icons.shuffle ||
      icon == Icons.shuffle_rounded) {
    return JiggMotion.spinSpring;
  }
  if (icon == Icons.delete_outline_rounded ||
      icon == Icons.delete_rounded ||
      icon == Icons.notifications_rounded ||
      icon == Icons.volume_up_rounded ||
      icon == Icons.volume_off_rounded ||
      icon == Icons.info_outline_rounded) {
    return JiggMotion.chimeWiggle;
  }
  if (icon == Icons.download_rounded ||
      icon == Icons.share_rounded ||
      icon == Icons.folder_rounded ||
      icon == Icons.fullscreen_rounded ||
      icon == Icons.fullscreen_exit_rounded ||
      icon == Icons.open_in_new_rounded) {
    return JiggMotion.liftTilt;
  }
  if (icon == Icons.dark_mode_rounded ||
      icon == Icons.light_mode_rounded ||
      icon == Icons.timer_rounded ||
      icon == Icons.bedtime_rounded) {
    return JiggMotion.pendulumRock;
  }
  return JiggMotion.elasticPop;
}

/// Inherited trigger shared by [JiggTapRegion] so tapping anywhere inside a
/// button's full hitbox (including padding) jiggles nested [JiggAnimatedChild]
/// icons cleanly without interfering with gesture arenas.
class JiggTapScope extends InheritedWidget {
  const JiggTapScope({
    required this.controller,
    required super.child,
    super.key,
  });

  final JiggIconController controller;

  static JiggIconController? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<JiggTapScope>()?.controller;
  }

  @override
  bool updateShouldNotify(covariant JiggTapScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Passive tap-region wrapper that triggers a Jiggicons spring animation on any
/// descendant [JiggAnimatedChild] (including [TyfsIcon], [VinylPlayerSvgIcon],
/// and wrapped Material [Icon]s) whenever the user clicks/taps the button.
///
/// Uses a non-competing [Listener] with a 18px tap-slop guard so scrolling or
/// dragging never triggers accidental jiggles and parent gesture detectors
/// (`GestureDetector`, `InkWell`, `IconButton`) remain completely untouched.
class JiggTapRegion extends StatefulWidget {
  const JiggTapRegion({
    required this.child,
    super.key,
    this.enabled = true,
    this.controller,
  });

  final Widget child;
  final bool enabled;
  final JiggIconController? controller;

  @override
  State<JiggTapRegion> createState() => _JiggTapRegionState();
}

class _JiggTapRegionState extends State<JiggTapRegion> {
  JiggIconController? _ownedController;
  Offset? _downPosition;
  int? _activePointer;

  JiggIconController get _effectiveController =>
      widget.controller ?? (_ownedController ??= JiggIconController());

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return JiggTapScope(
      controller: _effectiveController,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _activePointer = event.pointer;
          _downPosition = event.position;
        },
        onPointerUp: (event) {
          if (_activePointer == event.pointer && _downPosition != null) {
            final moved = (event.position - _downPosition!).distance;
            if (moved <= 18.0) {
              JiggFeedback.playTapFromContext(context);
              _effectiveController.jiggle();
            }
          }
          _activePointer = null;
          _downPosition = null;
        },
        onPointerCancel: (_) {
          _activePointer = null;
          _downPosition = null;
        },
        child: widget.child,
      ),
    );
  }
}

/// Lightweight Jiggicons motion wrapper for any icon widget (`TyfsIcon`,
/// `VinylPlayerSvgIcon`, `Icon`, `SvgPicture`, etc.).
///
/// Automatically animates when either:
/// - An enclosing [JiggTapRegion] receives a click/tap, OR
/// - The icon itself receives a direct click/tap (when not inside a
///   [JiggTapRegion]).
/// Respects `AppSettingsState.reduceMotion` and uses zero frames while idle.
class JiggAnimatedChild extends StatefulWidget {
  const JiggAnimatedChild({
    required this.child,
    super.key,
    this.motion = JiggMotion.elasticPop,
    this.controller,
    this.enabled = true,
  });

  final Widget child;
  final JiggMotion motion;
  final JiggIconController? controller;
  final bool enabled;

  @override
  State<JiggAnimatedChild> createState() => _JiggAnimatedChildState();
}

class _JiggAnimatedChildState extends State<JiggAnimatedChild>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  JiggIconController? _boundController;
  Offset? _downPosition;
  int? _activePointer;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: jiggDurationFor(widget.motion),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant JiggAnimatedChild oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motion != widget.motion) {
      _anim.duration = jiggDurationFor(widget.motion);
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.enabled != widget.enabled) {
      _syncController();
    }
  }

  void _syncController() {
    final target = widget.enabled
        ? (widget.controller ?? JiggTapScope.maybeOf(context))
        : null;
    if (identical(_boundController, target)) return;
    _boundController?.removeListener(_trigger);
    _boundController = target;
    _boundController?.addListener(_trigger);
  }

  bool _isReduceMotionEnabled() {
    try {
      return ProviderScope.containerOf(context, listen: false)
          .read(appSettingsProvider)
          .reduceMotion;
    } catch (_) {
      return false;
    }
  }

  void _trigger() {
    if (!mounted || !widget.enabled) return;
    if (_isReduceMotionEnabled()) return;
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _boundController?.removeListener(_trigger);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    final animated = AnimatedBuilder(
      animation: _anim,
      child: widget.child,
      builder: (context, child) => applyJiggMotion(_anim.value, widget.motion, child!),
    );

    // If an enclosing JiggTapRegion already owns tap triggering, let it drive
    // this icon so tapping padding around the icon works without double-firing.
    if (_boundController != null) return animated;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _activePointer = event.pointer;
        _downPosition = event.position;
      },
      onPointerUp: (event) {
        if (_activePointer == event.pointer && _downPosition != null) {
          final moved = (event.position - _downPosition!).distance;
          if (moved <= 18.0) {
            JiggFeedback.playTapFromContext(context);
            _trigger();
          }
        }
        _activePointer = null;
        _downPosition = null;
      },
      onPointerCancel: (_) {
        _activePointer = null;
        _downPosition = null;
      },
      child: animated,
    );
  }
}

/// Super-juicy elastic heart jigg animation for music player favorite buttons:
/// - Plays anticipation squash -> explosive upward pop -> damped jelly
///   squash-and-stretch wobble + secondary cardiac pulse on every tap
/// - Emits a luminous shockwave ring and 8 radial sparkle particles when liking
/// - Triggers seamlessly from an enclosing [JiggTapRegion], direct tap, or
///   external `isLiked` transition (e.g. double-tap artwork), without double-firing
/// - Zero frames when idle and honors `AppSettingsState.reduceMotion`
class SuperHeartJigg extends StatefulWidget {
  const SuperHeartJigg({
    required this.isLiked,
    required this.burstColor,
    required this.child,
    this.burstRadius = 24.0,
    this.controller,
    this.enabled = true,
    super.key,
  });

  final bool isLiked;
  final Color burstColor;
  final Widget child;
  final double burstRadius;
  final JiggIconController? controller;
  final bool enabled;

  @override
  State<SuperHeartJigg> createState() => _SuperHeartJiggState();
}

class _SuperHeartJiggState extends State<SuperHeartJigg>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  JiggIconController? _boundController;
  Offset? _downPosition;
  int? _activePointer;
  bool _showBurst = false;
  bool _pendingTapSync = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: jiggDurationFor(JiggMotion.superHeartJigg),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant SuperHeartJigg oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.enabled != widget.enabled) {
      _syncController();
    }
    if (oldWidget.isLiked != widget.isLiked) {
      if (_pendingTapSync) {
        _pendingTapSync = false;
        // Sync burst polarity with the actual post-tap liked state without
        // restarting the animation already in flight.
        _showBurst = widget.isLiked;
      } else if (widget.isLiked) {
        _play(showBurst: true);
      }
    }
  }

  void _syncController() {
    final target = widget.enabled
        ? (widget.controller ?? JiggTapScope.maybeOf(context))
        : null;
    if (identical(_boundController, target)) return;
    _boundController?.removeListener(_onTapTrigger);
    _boundController = target;
    _boundController?.addListener(_onTapTrigger);
  }

  bool _isReduceMotionEnabled() {
    try {
      return ProviderScope.containerOf(context, listen: false)
          .read(appSettingsProvider)
          .reduceMotion;
    } catch (_) {
      return false;
    }
  }

  void _onTapTrigger() {
    _pendingTapSync = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingTapSync = false;
    });
    // Tap fires right before parent toggles `isLiked`, so predict `!isLiked`.
    _play(showBurst: !widget.isLiked);
  }

  void _play({required bool showBurst}) {
    if (!mounted || !widget.enabled) return;
    if (_isReduceMotionEnabled()) return;
    _showBurst = showBurst;
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _boundController?.removeListener(_onTapTrigger);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    final animated = AnimatedBuilder(
      animation: _anim,
      child: widget.child,
      builder: (context, child) {
        final t = _anim.value;
        if (t <= 0.0 || t >= 1.0) return child!;
        final transformed = _applySuperHeartJiggTransform(
          t,
          child!,
          intense: _showBurst,
        );
        if (!_showBurst) return transformed;
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _SuperHeartBurstPainter(
                    progress: t,
                    color: widget.burstColor,
                    radius: widget.burstRadius,
                  ),
                ),
              ),
            ),
            transformed,
          ],
        );
      },
    );

    if (_boundController != null) return animated;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _activePointer = event.pointer;
        _downPosition = event.position;
      },
      onPointerUp: (event) {
        if (_activePointer == event.pointer && _downPosition != null) {
          final moved = (event.position - _downPosition!).distance;
          if (moved <= 18.0) {
            JiggFeedback.playTapFromContext(context);
            _onTapTrigger();
          }
        }
        _activePointer = null;
        _downPosition = null;
      },
      onPointerCancel: (_) {
        _activePointer = null;
        _downPosition = null;
      },
      child: animated,
    );
  }
}

class _SuperHeartBurstPainter extends CustomPainter {
  const _SuperHeartBurstPainter({
    required this.progress,
    required this.color,
    required this.radius,
  });

  final double progress;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.06 || progress >= 0.92) return;
    final center = Offset(size.width * 0.5, size.height * 0.5);

    // 1. Expanding luminous shockwave ring
    final ringT = ((progress - 0.08) / 0.48).clamp(0.0, 1.0);
    if (ringT > 0.0 && ringT < 1.0) {
      final eased = Curves.easeOutCubic.transform(ringT);
      final ringR = radius * (0.28 + 0.88 * eased);
      final ringAlpha = ((1.0 - eased) * 185).round().clamp(0, 255);
      final ringStroke = (2.4 * (1.0 - eased * 0.72)).clamp(0.5, 2.4);
      final ringPaint = Paint()
        ..color = color.withAlpha(ringAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringStroke
        ..isAntiAlias = true;
      canvas.drawCircle(center, ringR, ringPaint);
    }

    // 2. 8 radial micro-sparkle particles bursting outward
    final sparkT = ((progress - 0.10) / 0.68).clamp(0.0, 1.0);
    if (sparkT <= 0.0 || sparkT >= 1.0) return;
    final sparkEase = Curves.easeOutQuart.transform(sparkT);
    final fade = (1.0 - Curves.easeInCubic.transform(sparkT)).clamp(0.0, 1.0);
    final glintColor = Color.lerp(color, Colors.white, 0.52) ?? Colors.white;

    const particleCount = 8;
    for (var i = 0; i < particleCount; i++) {
      final isMajor = i.isEven;
      final baseAngle = (i * (math.pi * 2.0 / particleCount)) - math.pi * 0.5;
      final angle = baseAngle + (isMajor ? 0.0 : 0.14);
      final dist =
          radius * (isMajor ? 0.42 + 0.86 * sparkEase : 0.34 + 0.66 * sparkEase);
      final dotR = (isMajor ? 2.5 : 1.7) * (1.0 - sparkEase * 0.65);
      if (dotR <= 0.2) continue;

      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist,
      );
      final paint = Paint()
        ..color = (isMajor ? color : glintColor)
            .withAlpha((fade * (isMajor ? 235 : 210)).round().clamp(0, 255))
        ..isAntiAlias = true;
      canvas.drawCircle(pos, dotR, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SuperHeartBurstPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.radius != radius;
  }
}
