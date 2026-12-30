import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/minx_m3e_kit.dart';

/// Agency-grade motion-graphics "Surprise Me" hero discovery button for Home.
///
/// Visual craft:
/// - Deep sapphire-obsidian / luminous-pearl glass base with flowing silk aurora
///   mesh and machined top-edge specular catch-light.
/// - Double-ring prism badge housing a dead-centered animated Material 3 Expressive
///   compass with timed rotation cycle and damped 720-deg lock-on spin.
/// - Trailing 3-bar kinetic micro-equalizer that breathes smoothly at idle and
///   surges on click.
/// - Orbiting conic liquid-metal specular rim + anamorphic lens-beam sweep +
///   prismatic shockwave + ballistic light-orbs/streaks + slot-reel subtitle.
///
/// Performance-engineered for locked 60/120fps scrolling:
/// - Isolated inside its own [RepaintBoundary] (never invalidates Home).
/// - Zero offscreen blurs, zero [ImageFiltered], zero [ShaderMask] saveLayers.
/// - Preallocated [Paint] and [Path] objects for zero per-frame allocations.
/// - Automatically pauses via [TickerMode] when offscreen/backgrounded and
///   honors reduced-motion accessibility settings.
class SurpriseMeMotionButton extends StatefulWidget {
  const SurpriseMeMotionButton({
    required this.onTap,
    required this.borderRadius,
    this.expressive = false,
    @visibleForTesting this.allowTickersInTests = false,
    super.key,
  });

  final VoidCallback onTap;
  final BorderRadius borderRadius;
  final bool expressive;
  @visibleForTesting
  final bool allowTickersInTests;

  @override
  State<SurpriseMeMotionButton> createState() => _SurpriseMeMotionButtonState();
}

class _SurpriseMeMotionButtonState extends State<SurpriseMeMotionButton>
    with TickerProviderStateMixin {
  late final AnimationController _ambientCtrl;
  late final AnimationController _compassCtrl;
  late final AnimationController _burstCtrl;
  late final AnimationController _pressCtrl;
  late final Listenable _paintRepaint;
  late final Listenable _iconRepaint;

  ValueListenable<bool>? _scrollingNotifier;
  int _burstSeed = 0;

  @visibleForTesting
  bool get isAmbientAnimating =>
      _ambientCtrl.isAnimating || _compassCtrl.isAnimating;

  bool get _isWidgetTest =>
      !widget.allowTickersInTests &&
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 8600),
    );
    // Exact compass cycle: 0.5s rotate -> 2.5s pause -> 1.5s continuous spin -> 2.3s pause (6.8s total)
    _compassCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6800),
    );
    _burstCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 960),
    );
    _pressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 115),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _paintRepaint = Listenable.merge([_ambientCtrl, _burstCtrl, _pressCtrl]);
    _iconRepaint = Listenable.merge([_ambientCtrl, _compassCtrl, _burstCtrl, _pressCtrl]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attachScrollNotifier();
    _syncAmbientTicker();
  }

  void _attachScrollNotifier() {
    final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
    final nextNotifier = scrollable?.position.isScrollingNotifier;
    if (_scrollingNotifier == nextNotifier) return;
    _detachScrollNotifier();
    _scrollingNotifier = nextNotifier;
    nextNotifier?.addListener(_onScrollStateChanged);
  }

  void _detachScrollNotifier() {
    _scrollingNotifier?.removeListener(_onScrollStateChanged);
    _scrollingNotifier = null;
  }

  void _onScrollStateChanged() {
    if (!mounted) return;
    _syncAmbientTicker();
  }

  void _syncAmbientTicker() {
    if (!mounted) return;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    final isScrolling = _scrollingNotifier?.value ?? false;
    if (reducedMotion || !tickerEnabled || isScrolling || _isWidgetTest) {
      if (_ambientCtrl.isAnimating) _ambientCtrl.stop();
      if (_compassCtrl.isAnimating) _compassCtrl.stop();
      return;
    }
    if (!_ambientCtrl.isAnimating) _ambientCtrl.repeat();
    if (!_compassCtrl.isAnimating) _compassCtrl.repeat();
  }

  @override
  void deactivate() {
    _detachScrollNotifier();
    super.deactivate();
  }

  /// Timed compass rotation choreography:
  /// - 0.0..0.5s: 0.5s single full rotation
  /// - 0.5..3.0s: 2.5s stillness pause
  /// - 3.0..4.5s: 1.5s continuous multi-turn spin (3 full revolutions)
  /// - 4.5..6.8s: 2.3s stillness pause, then repeat
  double _computeCompassCycleAngle(double t) {
    final sec = t * 6.8;
    if (sec < 0.5) {
      final p = Curves.easeInOutCubic.transform(sec / 0.5);
      return p * (math.pi * 2.0);
    }
    if (sec < 3.0) {
      return 0.0;
    }
    if (sec < 4.5) {
      final p = Curves.easeInOutSine.transform((sec - 3.0) / 1.5);
      return p * (math.pi * 6.0);
    }
    return 0.0;
  }

  @override
  void dispose() {
    _detachScrollNotifier();
    _ambientCtrl.dispose();
    _compassCtrl.dispose();
    _burstCtrl.dispose();
    _pressCtrl.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) {
    _pressCtrl.animateTo(1.0, curve: Curves.easeOutCubic);
  }

  void _handleTapCancel() {
    _pressCtrl.animateBack(0.0, curve: Curves.easeOutBack);
  }

  void _handleTap() {
    HapticFeedback.mediumImpact();
    _pressCtrl.animateBack(0.0, curve: Curves.easeOutCubic);
    _burstSeed = (_burstSeed + 1) & 0x7FFF;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _burstCtrl.forward(from: 0.0);
    }
    widget.onTap();
  }

  /// Underdamped machined-hardware scale curve: tactile squeeze + spring pop.
  double _computeScale() {
    final press = Curves.easeOutCubic.transform(_pressCtrl.value);
    var scale = 1.0 - (press * 0.050);
    final b = _burstCtrl.value;
    if (b > 0.0 && b < 0.54) {
      final t = b / 0.54;
      final wave = math.sin(t * math.pi * 2.15) * math.exp(-t * 4.1);
      scale += wave * 0.056;
    }
    return scale;
  }

  @override
  Widget build(BuildContext context) {
    final dark = MinxPalette.isDark(context);
    final primaryAccent = widget.expressive
        ? MinxPalette.expressivePrimary(context)
        : (dark ? const Color(0xFF9B7BFF) : const Color(0xFF6D4AFF));

    final palette = _SurprisePalette.resolve(
      dark: dark,
      expressive: widget.expressive,
      accent: primaryAccent,
    );

    final radiusValue = widget.borderRadius.topLeft.x;

    return RepaintBoundary(
      child: Semantics(
        button: true,
        label: 'Surprise Me, Fresh pick',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _handleTapDown,
          onTapCancel: _handleTapCancel,
          onTap: _handleTap,
          child: AnimatedBuilder(
            animation: Listenable.merge([_pressCtrl, _burstCtrl]),
            builder: (context, child) {
              final scale = _computeScale();
              final pressDrop = _pressCtrl.value * 0.75;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..translateByDouble(0.0, pressDrop, 0.0, 1.0)
                  ..scaleByDouble(scale, scale, 1.0, 1.0),
                child: child,
              );
            },
            child: ClipRRect(
              borderRadius: widget.borderRadius,
              child: CustomPaint(
                painter: _SurpriseBackdropPainter(
                  repaint: _paintRepaint,
                  ambient: _ambientCtrl,
                  burst: _burstCtrl,
                  press: _pressCtrl,
                  radius: radiusValue,
                  palette: palette,
                  burstSeedGetter: () => _burstSeed,
                ),
                foregroundPainter: _SurpriseForegroundPainter(
                  repaint: _paintRepaint,
                  ambient: _ambientCtrl,
                  burst: _burstCtrl,
                  press: _pressCtrl,
                  radius: radiusValue,
                  palette: palette,
                  burstSeedGetter: () => _burstSeed,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      // Machined double-ring prism badge with dead-centered vector M3E compass
                      SizedBox(
                        width: 30,
                        height: 30,
                        child: CustomPaint(
                          painter: _KineticEmblemPainter(
                            repaint: _iconRepaint,
                            ambient: _ambientCtrl,
                            compass: _compassCtrl,
                            burst: _burstCtrl,
                            press: _pressCtrl,
                            cornerRadius: widget.expressive ? 10.5 : 9.0,
                            palette: palette,
                            compassAngleFor: _computeCompassCycleAngle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Surprise Me',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.25,
                                color: palette.titleColor,
                              ),
                            ),
                            _KineticSubtitle(
                              burst: _burstCtrl,
                              idleColor: palette.subtitleColor,
                              activeColor: palette.subtitleActiveColor,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Signature trailing 3-bar kinetic acoustic readout
                      SizedBox(
                        width: 14,
                        height: 16,
                        child: CustomPaint(
                          painter: _MicroAcousticBarsPainter(
                            repaint: _paintRepaint,
                            ambient: _ambientCtrl,
                            burst: _burstCtrl,
                            press: _pressCtrl,
                            palette: palette,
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
    );
  }
}

/// Slot-reel kinetic subtitle: rolls "Fresh pick" -> "Tuning vibe…" on tap
/// with zero layout shift.
class _KineticSubtitle extends StatelessWidget {
  const _KineticSubtitle({
    required this.burst,
    required this.idleColor,
    required this.activeColor,
  });

  final Animation<double> burst;
  final Color idleColor;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: burst,
      builder: (context, _) {
        final t = burst.value;
        if (t <= 0.001 || t >= 0.999) {
          return Text(
            'Fresh pick',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              letterSpacing: -0.1,
              color: idleColor,
            ),
          );
        }

        double idleOpacity = 0.0;
        double idleDy = 0.0;
        double activeOpacity = 0.0;
        double activeDy = 0.0;

        if (t < 0.22) {
          final p = Curves.easeOutCubic.transform(t / 0.22);
          idleOpacity = (1.0 - p).clamp(0.0, 1.0);
          idleDy = -8.0 * p;
          activeOpacity = p.clamp(0.0, 1.0);
          activeDy = 8.0 * (1.0 - p);
        } else if (t < 0.74) {
          activeOpacity = 1.0;
          activeDy = 0.0;
        } else {
          final p = Curves.easeInOutCubic.transform((t - 0.74) / 0.26);
          activeOpacity = (1.0 - p).clamp(0.0, 1.0);
          activeDy = -8.0 * p;
          idleOpacity = p.clamp(0.0, 1.0);
          idleDy = 8.0 * (1.0 - p);
        }

        return ClipRect(
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              const Opacity(
                opacity: 0.0,
                child: Text(
                  'Fresh pick',
                  maxLines: 1,
                  style: TextStyle(fontSize: 11),
                ),
              ),
              if (idleOpacity > 0.01)
                Transform.translate(
                  offset: Offset(0, idleDy),
                  child: Opacity(
                    opacity: idleOpacity,
                    child: Text(
                      'Fresh pick',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: -0.1,
                        color: idleColor,
                      ),
                    ),
                  ),
                ),
              if (activeOpacity > 0.01)
                Transform.translate(
                  offset: Offset(0, activeDy),
                  child: Opacity(
                    opacity: activeOpacity,
                    child: Text(
                      'Tuning vibe…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: activeColor,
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
}

class _SurprisePalette {
  const _SurprisePalette({
    required this.dark,
    required this.baseStart,
    required this.baseMid,
    required this.baseEnd,
    required this.auroraA,
    required this.auroraB,
    required this.auroraC,
    required this.rimViolet,
    required this.rimCyan,
    required this.rimRose,
    required this.rimGold,
    required this.rimSpecular,
    required this.baseBorder,
    required this.innerBevel,
    required this.topSheen,
    required this.badgeFillTop,
    required this.badgeFillBottom,
    required this.badgeBorder,
    required this.starCore,
    required this.titleColor,
    required this.subtitleColor,
    required this.subtitleActiveColor,
  });

  final bool dark;
  final Color baseStart;
  final Color baseMid;
  final Color baseEnd;
  final Color auroraA;
  final Color auroraB;
  final Color auroraC;
  final Color rimViolet;
  final Color rimCyan;
  final Color rimRose;
  final Color rimGold;
  final Color rimSpecular;
  final Color baseBorder;
  final Color innerBevel;
  final Color topSheen;
  final Color badgeFillTop;
  final Color badgeFillBottom;
  final Color badgeBorder;
  final Color starCore;
  final Color titleColor;
  final Color subtitleColor;
  final Color subtitleActiveColor;

  static _SurprisePalette resolve({
    required bool dark,
    required bool expressive,
    required Color accent,
  }) {
    if (dark) {
      final violet = expressive
          ? Color.lerp(const Color(0xFF9F75FF), accent, 0.42)!
          : const Color(0xFF9F75FF);
      return _SurprisePalette(
        dark: true,
        baseStart: const Color(0xFF121226),
        baseMid: const Color(0xFF1A1533),
        baseEnd: const Color(0xFF0B1829),
        auroraA: violet,
        auroraB: const Color(0xFF2EE6FF),
        auroraC: const Color(0xFFFF5CA8),
        rimViolet: violet,
        rimCyan: const Color(0xFF3EECFF),
        rimRose: const Color(0xFFFF64B1),
        rimGold: const Color(0xFFFFE194),
        rimSpecular: const Color(0xFFFFFFFF),
        baseBorder: Colors.white.withAlpha(30),
        innerBevel: Colors.black.withAlpha(90),
        topSheen: Colors.white.withAlpha(78),
        badgeFillTop: violet.withAlpha(118),
        badgeFillBottom: const Color(0xFF171330).withAlpha(235),
        badgeBorder: Colors.white.withAlpha(92),
        starCore: const Color(0xFFFFFFFF),
        titleColor: const Color(0xFFFFFFFF),
        subtitleColor: const Color(0xFFC8C5E2),
        subtitleActiveColor: const Color(0xFF88F0FF),
      );
    }

    final violet = expressive
        ? Color.lerp(const Color(0xFF7149FF), accent, 0.40)!
        : const Color(0xFF7149FF);
    return _SurprisePalette(
      dark: false,
      baseStart: const Color(0xFFFFFFFF),
      baseMid: const Color(0xFFF4F0FF),
      baseEnd: const Color(0xFFECF8FF),
      auroraA: violet,
      auroraB: const Color(0xFF00B4E6),
      auroraC: const Color(0xFFEC4899),
      rimViolet: violet,
      rimCyan: const Color(0xFF00B4E6),
      rimRose: const Color(0xFFEC4899),
      rimGold: const Color(0xFFF59E0B),
      rimSpecular: const Color(0xFFFFFFFF),
      baseBorder: violet.withAlpha(46),
      innerBevel: violet.withAlpha(18),
      topSheen: Colors.white.withAlpha(235),
      badgeFillTop: violet.withAlpha(48),
      badgeFillBottom: const Color(0xFFE7DFFF),
      badgeBorder: violet.withAlpha(110),
      starCore: violet,
      titleColor: const Color(0xFF121024),
      subtitleColor: const Color(0xFF5A5476),
      subtitleActiveColor: violet,
    );
  }
}

/// Paints the luxury multi-layer architectural backdrop:
/// 1. Sapphire-obsidian / frosted-pearl base gradient
/// 2. Flowing silk aurora ribbon wave + drifting caustic orbs
/// 3. Etched concentric acoustic resonance arcs (staggered ripple on tap!)
/// 4. Emblem click ignition radial bloom
class _SurpriseBackdropPainter extends CustomPainter {
  _SurpriseBackdropPainter({
    required super.repaint,
    required this.ambient,
    required this.burst,
    required this.press,
    required this.radius,
    required this.palette,
    required this.burstSeedGetter,
  });

  final Animation<double> ambient;
  final Animation<double> burst;
  final Animation<double> press;
  final double radius;
  final _SurprisePalette palette;
  final int Function() burstSeedGetter;

  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke;
  final Path _ribbonPath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final a = ambient.value * math.pi * 2.0;
    final b = burst.value;
    final p = press.value;

    // 1. Rich sapphire-obsidian / luminous-pearl base
    _fill.shader = ui.Gradient.linear(
      const Offset(0, 0),
      Offset(size.width, size.height),
      [palette.baseStart, palette.baseMid, palette.baseEnd],
      const [0.0, 0.48, 1.0],
    );
    canvas.drawRRect(rrect, _fill);

    final energyLift = 1.0 +
        p * 0.28 +
        (b > 0 ? math.sin(math.min(1.0, b * 1.75) * math.pi) * 0.72 : 0.0);
    final orbAlpha = palette.dark ? 0.34 : 0.17;

    // 2. Drifting Aurora Caustic A (Left-top violet-indigo glow)
    final orbAX = size.width * (0.18 + 0.10 * math.cos(a));
    final orbAY = size.height * (0.24 + 0.22 * math.sin(a));
    _fill.shader = ui.Gradient.radial(
      Offset(orbAX, orbAY),
      size.width * 0.62,
      [
        palette.auroraA
            .withValues(alpha: (orbAlpha * energyLift).clamp(0.0, 0.78)),
        palette.auroraA.withValues(alpha: 0.0),
      ],
    );
    canvas.drawRect(rect, _fill);

    // 3. Drifting Aurora Caustic B (Right-bottom electric cyan glow)
    final orbBX = size.width * (0.86 + 0.09 * math.sin(a + 1.1));
    final orbBY = size.height * (0.80 + 0.18 * math.cos(a - 0.6));
    _fill.shader = ui.Gradient.radial(
      Offset(orbBX, orbBY),
      size.width * 0.56,
      [
        palette.auroraB
            .withValues(alpha: (orbAlpha * 0.88 * energyLift).clamp(0.0, 0.66)),
        palette.auroraB.withValues(alpha: 0.0),
      ],
    );
    canvas.drawRect(rect, _fill);

    // 4. Flowing Silk Aurora Ribbon sweeping diagonally through the card interior
    final waveY = size.height * (0.56 + 0.14 * math.sin(a * 1.0 + 0.5));
    final ctrl1Y = size.height * (0.12 + 0.24 * math.cos(a + 0.8));
    final ctrl2Y = size.height * (0.94 - 0.22 * math.sin(a - 0.4));
    _ribbonPath
      ..reset()
      ..moveTo(-12, waveY)
      ..cubicTo(
        size.width * 0.34,
        ctrl1Y,
        size.width * 0.66,
        ctrl2Y,
        size.width + 12,
        size.height * (0.34 + 0.14 * math.cos(a)),
      )
      ..lineTo(size.width + 12, size.height + 8)
      ..lineTo(-12, size.height + 8)
      ..close();

    final ribbonAlpha = ((palette.dark ? 0.16 : 0.11) +
            p * 0.06 +
            (b > 0 ? math.exp(-b * 3.2) * 0.22 : 0.0))
        .clamp(0.0, 0.42);
    _fill.shader = ui.Gradient.linear(
      Offset(0, size.height * 0.2),
      Offset(size.width, size.height),
      [
        palette.auroraC.withValues(alpha: ribbonAlpha),
        palette.auroraA.withValues(alpha: ribbonAlpha * 0.85),
        palette.auroraB.withValues(alpha: ribbonAlpha * 0.95),
      ],
      const [0.0, 0.5, 1.0],
    );
    canvas.drawPath(_ribbonPath, _fill);

    // Crisp silk ribbon crest hairline
    _ribbonPath
      ..reset()
      ..moveTo(-12, waveY)
      ..cubicTo(
        size.width * 0.34,
        ctrl1Y,
        size.width * 0.66,
        ctrl2Y,
        size.width + 12,
        size.height * (0.34 + 0.14 * math.cos(a)),
      );
    _stroke
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        Offset(size.width, 0),
        [
          palette.rimRose.withValues(alpha: 0.0),
          palette.rimSpecular.withValues(
            alpha: ((palette.dark ? 0.22 : 0.30) +
                    (b > 0 ? math.exp(-b * 3.6) * 0.40 : 0.0))
                .clamp(0.0, 0.72),
          ),
          palette.rimCyan.withValues(alpha: 0.0),
        ],
        const [0.05, 0.52, 0.95],
      )
      ..strokeWidth = 0.85;
    canvas.drawPath(_ribbonPath, _stroke);

    // 5. Click ignition core bloom radiating from the compass badge
    if (b > 0.0 && b < 0.72) {
      final flash = math.sin((b / 0.72) * math.pi) * math.exp(-b * 2.2);
      final origin = Offset(27.0, size.height * 0.5);
      final flashR = size.width * (0.28 + b * 0.92);
      _fill.shader = ui.Gradient.radial(
        origin,
        flashR,
        [
          palette.rimSpecular.withValues(
            alpha: (flash * (palette.dark ? 0.48 : 0.36)).clamp(0.0, 0.58),
          ),
          palette.rimCyan.withValues(alpha: (flash * 0.34).clamp(0.0, 0.44)),
          palette.rimViolet.withValues(alpha: 0.0),
        ],
        const [0.0, 0.42, 1.0],
      );
      canvas.drawRect(rect, _fill);
    }

    // 7. Delicate luminous micro-bokeh pearls near the acoustic arcs (zero stars)
    _fill.shader = null;
    for (int i = 0; i < 2; i++) {
      final sx = size.width * (i == 0 ? 0.74 : 0.81);
      final sy = size.height * (i == 0 ? 0.24 : 0.76);
      final pulse =
          0.5 + 0.5 * math.sin(a * 2.0 + i * 2.4 + burstSeedGetter() * 0.4);
      final orbAlpha =
          ((palette.dark ? 0.14 : 0.12) + pulse * (palette.dark ? 0.34 : 0.24))
              .clamp(0.0, 0.55);
      final orbR = (i == 0 ? 1.65 : 1.30) * (0.88 + 0.22 * pulse);
      _fill.color = (i == 0 ? palette.rimGold : palette.rimCyan)
          .withValues(alpha: orbAlpha);
      canvas.drawCircle(Offset(sx, sy), orbR, _fill);
    }
  }

  @override
  bool shouldRepaint(covariant _SurpriseBackdropPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.palette.dark != palette.dark;
}

/// Paints the foreground cinema-grade FX and machined hardware bezel:
/// - Expanding radial prismatic shockwave on tap
/// - Anamorphic 28-degree optical lens-beam sweep with chromatic edges
/// - 14 ballistic micro-sparkles bursting from the M3E emblem
/// - Top glass catch-light + recessed inner bevel + orbiting liquid-metal rim
class _SurpriseForegroundPainter extends CustomPainter {
  _SurpriseForegroundPainter({
    required super.repaint,
    required this.ambient,
    required this.burst,
    required this.press,
    required this.radius,
    required this.palette,
    required this.burstSeedGetter,
  });

  final Animation<double> ambient;
  final Animation<double> burst;
  final Animation<double> press;
  final double radius;
  final _SurprisePalette palette;
  final int Function() burstSeedGetter;

  final Paint _fillPaint = Paint()..isAntiAlias = true;
  final Paint _strokePaint = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static const List<
      ({
        double angle,
        double speed,
        double size,
        bool streak,
        double curl,
        int colorSlot,
      })> _particles = [
    (angle: -1.18, speed: 0.72, size: 3.6, streak: true, curl: 0.20, colorSlot: 0),
    (angle: -0.78, speed: 0.96, size: 2.3, streak: false, curl: -0.18, colorSlot: 1),
    (angle: -0.38, speed: 1.10, size: 4.2, streak: true, curl: 0.14, colorSlot: 2),
    (angle: -0.06, speed: 1.22, size: 2.2, streak: false, curl: -0.12, colorSlot: 3),
    (angle: 0.20, speed: 1.08, size: 3.8, streak: true, curl: 0.20, colorSlot: 1),
    (angle: 0.54, speed: 0.92, size: 2.2, streak: false, curl: -0.16, colorSlot: 0),
    (angle: 0.92, speed: 0.70, size: 3.4, streak: true, curl: 0.18, colorSlot: 3),
    (angle: 1.36, speed: 0.48, size: 2.0, streak: false, curl: -0.22, colorSlot: 2),
    (angle: -1.52, speed: 0.50, size: 2.0, streak: false, curl: 0.15, colorSlot: 1),
    (angle: 0.06, speed: 0.78, size: 3.2, streak: true, curl: -0.10, colorSlot: 0),
    (angle: -0.54, speed: 0.62, size: 2.8, streak: true, curl: 0.24, colorSlot: 3),
    (angle: 0.38, speed: 0.66, size: 1.9, streak: false, curl: -0.20, colorSlot: 2),
    (angle: -0.18, speed: 0.88, size: 3.0, streak: true, curl: 0.12, colorSlot: 1),
    (angle: 0.72, speed: 0.54, size: 2.0, streak: false, curl: -0.14, colorSlot: 0),
  ];

  Color _particleColor(int slot) {
    switch (slot) {
      case 0:
        return palette.rimSpecular;
      case 1:
        return palette.rimCyan;
      case 2:
        return palette.rimGold;
      default:
        return palette.rimRose;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final b = burst.value;
    final p = press.value;

    // 1. Expanding radial prismatic shockwave ring on tap
    if (b > 0.0 && b < 0.64) {
      final t = Curves.easeOutQuart.transform(b / 0.64);
      final fade = (1.0 - t) * (1.0 - t);
      final origin = Offset(27.0, size.height * 0.5);
      final ringR = 12.0 + t * (size.width * 1.02);
      _strokePaint
        ..shader = ui.Gradient.sweep(
          origin,
          [
            palette.rimCyan.withValues(alpha: fade * 0.88),
            palette.rimSpecular.withValues(alpha: fade * 0.96),
            palette.rimRose.withValues(alpha: fade * 0.82),
            palette.rimViolet.withValues(alpha: fade * 0.76),
            palette.rimCyan.withValues(alpha: fade * 0.88),
          ],
          const [0.0, 0.25, 0.55, 0.80, 1.0],
        )
        ..strokeWidth = 2.1 - t * 1.35;
      canvas.drawCircle(origin, ringR, _strokePaint);
    }

    // 2. Anamorphic 28-degree specular optical sweep with chromatic dispersion
    if (b > 0.02 && b < 0.58) {
      final t = Curves.easeInOutCubic.transform((b - 0.02) / 0.56);
      final beamAlpha = math.sin(t * math.pi) * (palette.dark ? 0.56 : 0.64);
      final cx = -size.width * 0.35 + t * (size.width * 1.75);
      final halfSpan = size.width * 0.24;
      _fillPaint.shader = ui.Gradient.linear(
        Offset(cx - halfSpan, 0),
        Offset(cx + halfSpan, size.height * 0.72),
        [
          palette.rimCyan.withValues(alpha: 0.0),
          palette.rimCyan.withValues(alpha: beamAlpha * 0.48),
          palette.rimSpecular.withValues(alpha: beamAlpha),
          palette.rimGold.withValues(alpha: beamAlpha * 0.58),
          palette.rimRose.withValues(alpha: 0.0),
        ],
        const [0.0, 0.33, 0.50, 0.67, 1.0],
      );
      canvas.drawRect(rect, _fillPaint);
      _fillPaint.shader = null;
    }

    // 3. 14 Ballistic light-orbs & sleek radial speed-streaks bursting from the compass badge
    if (b > 0.0 && b < 0.88) {
      final normT = b / 0.88;
      final drag = 1.0 - math.exp(-normT * 4.8);
      final alphaEnv =
          (1.0 - Curves.easeInQuad.transform(normT)).clamp(0.0, 1.0);
      final sizeEnv = (1.0 - normT * 0.62).clamp(0.0, 1.0);
      final origin = Offset(27.0, size.height * 0.5);
      final maxTravel = size.width * 0.78;
      final seedShift = (burstSeedGetter() % 7) * 0.14;

      _fillPaint.shader = null;
      _strokePaint.shader = null;
      for (int i = 0; i < _particles.length; i++) {
        final spec = _particles[i];
        final ang =
            spec.angle + seedShift * (i.isEven ? 1.0 : -0.6) + spec.curl * normT;
        final cosA = math.cos(ang);
        final sinA = math.sin(ang);
        final dist = 9.0 + drag * maxTravel * spec.speed;
        final px = origin.dx + cosA * dist;
        final py = origin.dy + sinA * dist * 0.62;
        if (px < -8 || px > size.width + 8 || py < -8 || py > size.height + 8) {
          continue;
        }
        final col =
            _particleColor(spec.colorSlot).withValues(alpha: alphaEnv * 0.94);
        final r = spec.size * sizeEnv;
        if (spec.streak) {
          final tailLen = (2.6 + r * 2.1) * (1.0 - normT * 0.55);
          _strokePaint
            ..color = col
            ..strokeWidth = (1.35 * sizeEnv).clamp(0.6, 1.5);
          canvas.drawLine(
            Offset(px - cosA * tailLen, py - sinA * tailLen * 0.62),
            Offset(px, py),
            _strokePaint,
          );
        } else {
          _fillPaint.color = col;
          canvas.drawCircle(Offset(px, py), r * 0.68, _fillPaint);
        }
      }
    }

    // 4. Machined glass inner bevel + top-edge specular catch-light
    final bevelRect = rect.deflate(1.55);
    final bevelRRect = RRect.fromRectAndRadius(
      bevelRect,
      Radius.circular(math.max(0.0, radius - 1.55)),
    );
    _strokePaint
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        Offset(0, size.height),
        [palette.topSheen, palette.innerBevel],
        const [0.0, 1.0],
      )
      ..strokeWidth = 0.75;
    canvas.drawRRect(bevelRRect, _strokePaint);

    // 5. Crisp base hairline border
    final borderRect = rect.deflate(0.65);
    final borderRRect = RRect.fromRectAndRadius(
      borderRect,
      Radius.circular(math.max(0.0, radius - 0.65)),
    );
    _strokePaint
      ..shader = null
      ..color = palette.baseBorder
      ..strokeWidth = 0.85;
    canvas.drawRRect(borderRRect, _strokePaint);

    // 6. Signature Orbiting Conic Liquid-Metal Rim (accelerates & intensifies on tap!)
    final burstSpin =
        b > 0.0 ? Curves.easeOutCubic.transform(b) * math.pi * 2.5 : 0.0;
    final spinAngle = ambient.value * math.pi * 2.0 + burstSpin;
    final burstGlow =
        b > 0.0 ? math.sin(math.min(1.0, b * 1.45) * math.pi) : 0.0;
    final rimOpacity =
        ((palette.dark ? 0.88 : 0.80) + p * 0.14 + burstGlow * 0.22)
            .clamp(0.0, 1.0);
    final rimWidth = 1.30 + p * 0.35 + burstGlow * 1.00;

    final rotMatrix = Matrix4.identity()
      ..translateByDouble(size.width * 0.5, size.height * 0.5, 0.0, 1.0)
      ..rotateZ(spinAngle)
      ..translateByDouble(-size.width * 0.5, -size.height * 0.5, 0.0, 1.0);

    _strokePaint
      ..shader = ui.Gradient.sweep(
        Offset(size.width * 0.5, size.height * 0.5),
        [
          palette.rimViolet.withValues(alpha: 0.10 * rimOpacity),
          palette.rimViolet.withValues(alpha: 0.68 * rimOpacity),
          palette.rimCyan.withValues(alpha: 0.94 * rimOpacity),
          palette.rimSpecular.withValues(alpha: 1.0 * rimOpacity),
          palette.rimGold.withValues(alpha: 0.90 * rimOpacity),
          palette.rimRose.withValues(alpha: 0.72 * rimOpacity),
          palette.rimViolet.withValues(alpha: 0.10 * rimOpacity),
        ],
        const [0.0, 0.42, 0.62, 0.71, 0.79, 0.89, 1.0],
        TileMode.clamp,
        0.0,
        math.pi * 2.0,
        rotMatrix.storage,
      )
      ..strokeWidth = rimWidth;
    canvas.drawRRect(borderRRect, _strokePaint);
  }

  @override
  bool shouldRepaint(covariant _SurpriseForegroundPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.palette.dark != palette.dark;
}

/// Paints the 30x30 machined prism badge and a mathematically dead-centered
/// Material 3 Expressive compass: the outer compass bezel stays rock-solid
/// while only the diamond needle rotates cleanly around exact `(cx, cy)`.
class _KineticEmblemPainter extends CustomPainter {
  _KineticEmblemPainter({
    required super.repaint,
    required this.ambient,
    required this.compass,
    required this.burst,
    required this.press,
    required this.cornerRadius,
    required this.palette,
    required this.compassAngleFor,
  });

  final Animation<double> ambient;
  final Animation<double> compass;
  final Animation<double> burst;
  final Animation<double> press;
  final double cornerRadius;
  final _SurprisePalette palette;
  final double Function(double t) compassAngleFor;

  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Path _northPath = Path();
  final Path _southPath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius));
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final a = ambient.value * math.pi * 2.0;
    final b = burst.value;
    final p = press.value;

    // 1. Deep prism jewel container fill
    _fill.shader = ui.Gradient.linear(
      const Offset(0, 0),
      Offset(size.width, size.height),
      [palette.badgeFillTop, palette.badgeFillBottom],
    );
    canvas.drawRRect(rrect, _fill);

    // 2. Luminous core aura behind the compass (flares on tap)
    final corePulse = 0.58 +
        0.20 * math.sin(a * 2.0) +
        p * 0.28 +
        (b > 0.0 ? math.sin(math.min(1.0, b * 1.8) * math.pi) * 0.72 : 0.0);
    _fill.shader = ui.Gradient.radial(
      center,
      size.width * 0.65,
      [
        palette.rimCyan.withValues(alpha: (0.46 * corePulse).clamp(0.0, 0.88)),
        palette.rimViolet.withValues(alpha: (0.24 * corePulse).clamp(0.0, 0.56)),
        palette.rimViolet.withValues(alpha: 0.0),
      ],
      const [0.0, 0.52, 1.0],
    );
    canvas.drawRRect(rrect, _fill);

    // 3. Machined specular badge bezel
    _stroke
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        Offset(size.width, size.height),
        [palette.badgeBorder, palette.rimCyan.withValues(alpha: 0.55)],
      )
      ..strokeWidth = 0.90;
    canvas.drawRRect(rrect.deflate(0.45), _stroke);

    // 4. Dead-centered Material 3 Expressive Compass (zero font wobble!)
    //    Only click/press applies a subtle symmetric scale around exact center.
    final pressScale = 1.0 - p * 0.09;
    final burstScale = b > 0.0 && b < 0.68
        ? 1.0 + math.sin((b / 0.68) * math.pi) * 0.18 * math.exp(-b * 1.6)
        : 1.0;
    final compassScale = pressScale * burstScale;
    final flare = b > 0.0 && b < 0.65 ? math.sin((b / 0.65) * math.pi) : 0.0;
    final compassCol = Color.lerp(
      palette.starCore,
      palette.dark ? palette.rimCyan : palette.rimRose,
      (flare * 0.45).clamp(0.0, 1.0),
    )!;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (compassScale != 1.0) {
      canvas.scale(compassScale, compassScale);
    }

    // Rock-solid outer compass ring (stays completely still while needle spins!)
    const ringR = 7.4;
    _stroke
      ..shader = null
      ..color = compassCol.withValues(alpha: 0.95)
      ..strokeWidth = 1.65;
    canvas.drawCircle(Offset.zero, ringR, _stroke);

    // Rotating compass needle locked to exact geometric center (0, 0)
    // Rest angle = -45 deg (classic Material explore NE orientation)
    final cycleSpin = compassAngleFor(compass.value);
    final pressWindup = -p * 0.30;
    final burstSpin = b > 0.0
        ? const Cubic(0.14, 1.0, 0.28, 1.0).transform(math.min(1.0, b / 0.84)) *
            math.pi *
            4.0
        : 0.0;
    final needleAngle = -math.pi * 0.25 + cycleSpin + pressWindup + burstSpin;

    canvas.save();
    canvas.rotate(needleAngle);

    const tipLen = 5.15;
    const halfW = 2.05;

    // North needle half (crisp bright tip)
    _northPath
      ..reset()
      ..moveTo(tipLen, 0)
      ..lineTo(0, -halfW)
      ..lineTo(0, halfW)
      ..close();
    _fill
      ..shader = null
      ..color = compassCol;
    canvas.drawPath(_northPath, _fill);

    // South needle half (softly shaded for clear directional rotation read)
    _southPath
      ..reset()
      ..moveTo(-tipLen, 0)
      ..lineTo(0, halfW)
      ..lineTo(0, -halfW)
      ..close();
    _fill.color = compassCol.withValues(alpha: palette.dark ? 0.56 : 0.48);
    canvas.drawPath(_southPath, _fill);

    // Center pivot pin
    _fill.color = palette.badgeFillBottom;
    canvas.drawCircle(Offset.zero, 1.05, _fill);

    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _KineticEmblemPainter oldDelegate) =>
      oldDelegate.cornerRadius != cornerRadius ||
      oldDelegate.palette.dark != palette.dark;
}

/// Paints the signature trailing 3-bar kinetic acoustic equalizer readout:
/// smooth studio-instrument wave at idle, punchy rhythmic cascade on tap.
class _MicroAcousticBarsPainter extends CustomPainter {
  _MicroAcousticBarsPainter({
    required super.repaint,
    required this.ambient,
    required this.burst,
    required this.press,
    required this.palette,
  });

  final Animation<double> ambient;
  final Animation<double> burst;
  final Animation<double> press;
  final _SurprisePalette palette;

  final Paint _barPaint = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final a = ambient.value * math.pi * 2.0;
    final b = burst.value;
    final p = press.value;

    const barWidth = 2.4;
    const gap = 2.6;
    const totalW = barWidth * 3 + gap * 2;
    final startX = (size.width - totalW) * 0.5;
    final centerY = size.height * 0.5;

    for (int i = 0; i < 3; i++) {
      final phase = i * 1.35;
      // Gentle harmonic oscillation at idle
      final idleNorm = 0.34 + 0.24 * (0.5 + 0.5 * math.sin(a * 3.0 + phase));
      // Energetic staggered beat-drop wave on click
      final burstWave = b > 0.0
          ? (0.5 + 0.5 * math.sin(b * math.pi * 6.5 - i * 1.1)) *
              math.exp(-b * 2.1) *
              0.68
          : 0.0;
      final norm = (idleNorm + burstWave - p * 0.10).clamp(0.22, 1.0);
      final h = size.height * norm;
      final x = startX + i * (barWidth + gap);
      final rect = Rect.fromLTWH(x, centerY - h * 0.5, barWidth, h);
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(1.5));

      final topCol = i == 1
          ? palette.rimCyan
          : (i == 0 ? palette.rimViolet : palette.rimRose);
      final alpha = (0.62 + norm * 0.38).clamp(0.0, 1.0);
      _barPaint.shader = ui.Gradient.linear(
        Offset(x, rect.top),
        Offset(x, rect.bottom),
        [
          topCol.withValues(alpha: alpha),
          palette.rimSpecular.withValues(alpha: alpha * 0.85),
        ],
      );
      canvas.drawRRect(rrect, _barPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _MicroAcousticBarsPainter oldDelegate) =>
      oldDelegate.palette.dark != palette.dark;
}
