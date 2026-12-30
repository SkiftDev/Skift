import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';

/// Smooth sweeping shimmer wrapper matching Skift Obsidian Dark & Paper Light
/// themes (modeled after Skift Web `skeleton-loader.js`).
class SkiftShimmer extends StatefulWidget {
  const SkiftShimmer({
    required this.child,
    super.key,
    this.duration = const Duration(milliseconds: 1450),
  });

  final Widget child;
  final Duration duration;

  @override
  State<SkiftShimmer> createState() => _SkiftShimmerState();
}

class _SkiftShimmerState extends State<SkiftShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor =
        isDark ? const Color(0xFF1A1820) : const Color(0xFFECE7F2);
    final highlightColor =
        isDark ? const Color(0xFF282430) : const Color(0xFFF7F5F9);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final rawT = Curves.easeInOutSine.transform(_controller.value);
          final slide = (rawT * 2.8) - 1.4;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              return LinearGradient(
                begin: Alignment(-1.05 + slide, -0.22),
                end: Alignment(0.65 + slide, 0.22),
                colors: [
                  baseColor.withAlpha(0),
                  highlightColor.withAlpha(isDark ? 72 : 110),
                  highlightColor.withAlpha(isDark ? 165 : 215),
                  highlightColor.withAlpha(isDark ? 72 : 110),
                  baseColor.withAlpha(0),
                ],
                stops: const [0.08, 0.32, 0.50, 0.68, 0.92],
              ).createShader(bounds);
            },
            child: child,
          );
        },
      ),
    );
  }
}

/// Basic rounded skeleton placeholder block.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.radius = 12,
    this.circle = false,
  });

  final double? width;
  final double? height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final fill = isDark ? const Color(0xFF1A1820) : const Color(0xFFECE7F2);
    final border = isDark ? const Color(0xFF2A2732) : const Color(0xFFDCD4E4);

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: fill,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
        border: Border.all(color: border.withAlpha(110), width: 0.7),
      ),
    );
  }
}

/// Full-layout skeleton for the Home (`PulseScreen`) feed while online music
/// shelves load: mirrors the 3x3 Speed Dial grid, Editorial Shelf horizontal
/// album cards, and Quick-List rows.
class PulseHomeSkeleton extends StatelessWidget {
  const PulseHomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SkiftShimmer(
      key: const Key('pulse_home_skeleton'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 170),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 3x3 Speed Dial tile grid skeleton
            GridView.builder(
              shrinkWrap: true,
              primary: false,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.0,
              ),
              itemCount: 9,
              itemBuilder: (_, __) => const SkeletonBox(radius: 15),
            ),
            const SizedBox(height: 12),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SkeletonBox(width: 18, height: 7, radius: 999),
                SizedBox(width: 8),
                SkeletonBox(width: 7, height: 7, radius: 999),
                SizedBox(width: 8),
                SkeletonBox(width: 7, height: 7, radius: 999),
              ],
            ),
            const SizedBox(height: 28),

            // 4. Horizontal Editorial Shelf skeleton
            const Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 118, height: 10, radius: 5),
                      SizedBox(height: 7),
                      SkeletonBox(width: 184, height: 18, radius: 7),
                    ],
                  ),
                ),
                SkeletonBox(width: 64, height: 28, radius: 999),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 208,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                primary: false,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 3,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, __) => const SizedBox(
                  width: 148,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 148, height: 148, radius: 18),
                      SizedBox(height: 10),
                      SkeletonBox(width: 124, height: 13, radius: 6),
                      SizedBox(height: 6),
                      SkeletonBox(width: 86, height: 11, radius: 5),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // 5. Quick-List rows skeleton
            const SkeletonBox(width: 132, height: 10, radius: 5),
            const SizedBox(height: 8),
            const SkeletonBox(width: 164, height: 18, radius: 7),
            const SizedBox(height: 12),
            const _TrackRowSkeletonCard(),
            const SizedBox(height: 8),
            const _TrackRowSkeletonCard(),
            const SizedBox(height: 8),
            const _TrackRowSkeletonCard(),
          ],
        ),
      ),
    );
  }
}

/// Reusable vertical list skeleton for Explore search, Radio stations, and
/// Local Library scanning.
class TrackListSkeleton extends StatelessWidget {
  const TrackListSkeleton({
    super.key,
    this.itemCount = 6,
    this.artworkSize = 50,
    this.radius = 18,
  });

  final int itemCount;
  final double artworkSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return SkiftShimmer(
      key: const Key('track_list_skeleton'),
      child: Column(
        children: List.generate(
          itemCount,
          (i) => Padding(
            padding: EdgeInsets.only(bottom: i == itemCount - 1 ? 0 : 8),
            child: _TrackRowSkeletonCard(
              artworkSize: artworkSize,
              radius: radius,
              titleWidthFactor: i.isEven ? 0.68 : 0.56,
              subtitleWidthFactor: i.isEven ? 0.44 : 0.36,
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackRowSkeletonCard extends StatelessWidget {
  const _TrackRowSkeletonCard({
    this.artworkSize = 50,
    this.radius = 18,
    this.titleWidthFactor = 0.65,
    this.subtitleWidthFactor = 0.42,
  });

  final double artworkSize;
  final double radius;
  final double titleWidthFactor;
  final double subtitleWidthFactor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: tokens.border.withAlpha(150)),
      ),
      child: Row(
        children: [
          SkeletonBox(width: artworkSize, height: artworkSize, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (_, c) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(
                    width: c.maxWidth * titleWidthFactor,
                    height: 13,
                    radius: 6,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const SkeletonBox(width: 30, height: 14, radius: 5),
                      const SizedBox(width: 8),
                      SkeletonBox(
                        width: (c.maxWidth * subtitleWidthFactor)
                            .clamp(40.0, c.maxWidth - 42),
                        height: 11,
                        radius: 5,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          const SkeletonBox(width: 34, height: 12, radius: 6),
        ],
      ),
    );
  }
}

/// Overlapping, velvet-smooth skeleton-to-content handoff for box widgets.
///
/// While [isLoading] is true, displays [skeleton]. When [isLoading] flips to
/// false, the skeleton dissolves cleanly underneath while [child] materializes
/// with an exponential ease-out fade, subtle upward micro-glide, and focus
/// scale settle (with zero vertical layout jump).
class SkiftSkeletonHandoff extends StatelessWidget {
  const SkiftSkeletonHandoff({
    required this.isLoading,
    required this.skeleton,
    required this.child,
    this.duration = const Duration(milliseconds: 440),
    this.slideOffsetY = 12.0,
    this.reduceMotion = false,
    this.alignment = Alignment.topCenter,
    super.key,
  });

  final bool isLoading;
  final Widget skeleton;
  final Widget child;
  final Duration duration;
  final double slideOffsetY;
  final bool reduceMotion;
  final AlignmentGeometry alignment;

  static const Curve _handoffInCurve = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Curve _handoffOutCurve = Cubic(0.32, 0.0, 0.67, 0.0);
  static const ValueKey<String> _kSkeletonKey =
      ValueKey<String>('skift_handoff_skeleton');
  static const ValueKey<String> _kContentKey =
      ValueKey<String>('skift_handoff_content');

  @override
  Widget build(BuildContext context) {
    final effectiveDuration =
        reduceMotion ? const Duration(milliseconds: 140) : duration;
    return AnimatedSwitcher(
      duration: effectiveDuration,
      reverseDuration: Duration(
        milliseconds: (effectiveDuration.inMilliseconds * 0.72).round(),
      ),
      switchInCurve: _handoffInCurve,
      switchOutCurve: _handoffOutCurve,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: alignment,
          children: <Widget>[
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        );
      },
      transitionBuilder: (w, animation) {
        if (reduceMotion) {
          return FadeTransition(opacity: animation, child: w);
        }
        final isSkeletonChild = w.key == _kSkeletonKey;
        if (isSkeletonChild) {
          final outFade = CurvedAnimation(
            parent: animation,
            curve: const Interval(0.22, 1.0, curve: Curves.easeOutCubic),
          );
          return FadeTransition(
            opacity: outFade,
            child: AnimatedBuilder(
              animation: animation,
              child: w,
              builder: (context, child) {
                final scale = 0.99 + (0.01 * animation.value);
                return Transform.scale(
                  scale: scale,
                  alignment: Alignment.topCenter,
                  child: child,
                );
              },
            ),
          );
        }

        final inCurve = CurvedAnimation(
          parent: animation,
          curve: _handoffInCurve,
        );
        final inFade = CurvedAnimation(
          parent: animation,
          curve: const Interval(0.06, 1.0, curve: _handoffInCurve),
        );
        return FadeTransition(
          opacity: inFade,
          child: AnimatedBuilder(
            animation: inCurve,
            child: w,
            builder: (context, child) {
              final t = inCurve.value;
              final dy = slideOffsetY * (1.0 - t);
              final scale = 0.985 + (0.015 * t);
              return Transform.translate(
                offset: Offset(0, dy),
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
              );
            },
          ),
        );
      },
      child: isLoading
          ? KeyedSubtree(key: _kSkeletonKey, child: skeleton)
          : KeyedSubtree(key: _kContentKey, child: child),
    );
  }
}

/// Smooth mount-time reveal for box content replacing a loading skeleton.
class SkeletonReveal extends StatefulWidget {
  const SkeletonReveal({
    required this.child,
    this.duration = const Duration(milliseconds: 440),
    this.slideOffsetY = 10.0,
    this.staggerIndex = 0,
    this.reduceMotion = false,
    super.key,
  });

  final Widget child;
  final Duration duration;
  final double slideOffsetY;
  final int staggerIndex;
  final bool reduceMotion;

  @override
  State<SkeletonReveal> createState() => _SkeletonRevealState();
}

class _SkeletonRevealState extends State<SkeletonReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.reduceMotion
          ? const Duration(milliseconds: 120)
          : widget.duration,
    );
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
    );
    final delayMs = widget.reduceMotion
        ? 0
        : (widget.staggerIndex.clamp(0, 6) * 38);
    if (delayMs == 0) {
      _ctrl.forward();
    } else {
      Future<void>.delayed(Duration(milliseconds: delayMs), () {
        if (mounted) _ctrl.forward();
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reduceMotion) {
      return FadeTransition(opacity: _curved, child: widget.child);
    }
    return AnimatedBuilder(
      animation: _curved,
      child: widget.child,
      builder: (context, child) {
        final t = _curved.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, widget.slideOffsetY * (1.0 - t)),
            child: Transform.scale(
              scale: 0.986 + (0.014 * t),
              alignment: Alignment.topCenter,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Smooth mount-time handoff reveal for lazy slivers (`SliverList`,
/// `SliverGrid`, `SliverPadding`) replacing a loading skeleton inside a
/// `CustomScrollView` without breaking virtualization.
class SliverSkeletonReveal extends StatefulWidget {
  const SliverSkeletonReveal({
    required this.sliver,
    this.duration = const Duration(milliseconds: 440),
    this.reduceMotion = false,
    super.key,
  });

  final Widget sliver;
  final Duration duration;
  final bool reduceMotion;

  @override
  State<SliverSkeletonReveal> createState() => _SliverSkeletonRevealState();
}

class _SliverSkeletonRevealState extends State<SliverSkeletonReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: widget.reduceMotion
          ? const Duration(milliseconds: 120)
          : widget.duration,
    );
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
    );
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SliverFadeTransition(
      opacity: _curved,
      sliver: widget.sliver,
    );
  }
}
