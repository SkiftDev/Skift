import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../onboarding/intro_artwork.dart';
import '../../onboarding/intro_headline.dart';
import 'auth_brand_artwork.dart';

/// Responsive presentation mode for [AuthMotionHeroStage].
enum AuthHeroLayout {
  /// Full-height vertical intro showcase for tablets and desktop split views.
  splitPane,

  /// Open, card-free swipeable intro showcase for mobile Sign In / tall screens.
  mobileBanner,

  /// Compact intro strip for short mobile Sign Up screens.
  mobileCompact,
}

class AuthIntroSlideData {
  const AuthIntroSlideData({
    required this.index,
    required this.lead,
    required this.highlight,
    required this.description,
  });

  final int index;
  final String lead;
  final String highlight;
  final String description;

  String get fullTitle => '$lead $highlight';
}

/// Latest intro content slides (excludes the onboarding-only "Pick your style"
/// UI selector slide).
final List<AuthIntroSlideData> kAuthIntroSlides = <AuthIntroSlideData>[
  for (int i = 0; i < kIntroContentSlides.length; i++)
    AuthIntroSlideData(
      index: i,
      lead: kIntroContentSlides[i].lead,
      highlight: kIntroContentSlides[i].highlight,
      description: kIntroContentSlides[i].description,
    ),
];

/// Card-free interactive introduction showcase for [AuthScreen] powered by
/// the latest [SkiftIntroScreen] content slides ([IntroHeadline] +
/// [IntroArtwork]), excluding the onboarding UI style picker slide.
class AuthMotionHeroStage extends StatefulWidget {
  const AuthMotionHeroStage({
    super.key,
    required this.palette,
    required this.layout,
    required this.ambient,
    required this.activeSlide,
    required this.reduceMotion,
    required this.onSlideChanged,
    this.isShortViewport = false,
    this.horizontalPadding = 22.0,
  });

  final AuthSurfacePalette palette;
  final AuthHeroLayout layout;
  final Animation<double> ambient;
  final int activeSlide;
  final bool reduceMotion;
  final ValueChanged<int> onSlideChanged;
  final bool isShortViewport;
  final double horizontalPadding;

  @override
  State<AuthMotionHeroStage> createState() => _AuthMotionHeroStageState();
}

class _AuthMotionHeroStageState extends State<AuthMotionHeroStage> {
  late PageController _pageController;
  late double _pageOffset;

  @override
  void initState() {
    super.initState();
    final initial = widget.activeSlide.clamp(0, kAuthIntroSlides.length - 1);
    _pageOffset = initial.toDouble();
    _pageController = PageController(initialPage: initial)
      ..addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant AuthMotionHeroStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layout != widget.layout) {
      _pageController.removeListener(_handleScroll);
      _pageController.dispose();
      final idx = widget.activeSlide.clamp(0, kAuthIntroSlides.length - 1);
      _pageOffset = idx.toDouble();
      _pageController = PageController(initialPage: idx)
        ..addListener(_handleScroll);
      return;
    }

    if (oldWidget.activeSlide != widget.activeSlide &&
        _pageController.hasClients) {
      final currentRounded = (_pageController.page ?? _pageOffset).round();
      if (currentRounded != widget.activeSlide) {
        if (widget.reduceMotion) {
          _pageController.jumpToPage(widget.activeSlide);
          setState(() => _pageOffset = widget.activeSlide.toDouble());
        } else {
          _pageController.animateToPage(
            widget.activeSlide,
            duration: const Duration(milliseconds: 520),
            curve: Curves.easeOutCubic,
          );
        }
      }
    }
  }

  void _handleScroll() {
    if (!_pageController.hasClients) return;
    final p = _pageController.page;
    if (p != null && (p - _pageOffset).abs() > 0.0005) {
      setState(() => _pageOffset = p);
    }
  }

  void _goToSlide(int index) {
    final target = index.clamp(0, kAuthIntroSlides.length - 1);
    widget.onSlideChanged(target);
    if (!_pageController.hasClients) return;
    if (widget.reduceMotion) {
      _pageController.jumpToPage(target);
      setState(() => _pageOffset = target.toDouble());
    } else {
      _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _pageController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return switch (widget.layout) {
      AuthHeroLayout.splitPane => _buildSplitPane(context),
      AuthHeroLayout.mobileBanner => _buildMobileBanner(context),
      AuthHeroLayout.mobileCompact => _buildMobileCompact(context),
    };
  }

  Widget _buildSplitPane(BuildContext context) {
    final palette = widget.palette;
    final currentIdx = widget.activeSlide.clamp(0, kAuthIntroSlides.length - 1);

    return LayoutBuilder(
      key: const Key('auth_motion_hero_stage'),
      builder: (context, heroBox) {
        final isShort = heroBox.maxHeight < 440;
        return Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                physics: SkiftScrollPhysics.page,
                itemCount: kAuthIntroSlides.length,
                onPageChanged: widget.onSlideChanged,
                itemBuilder: (ctx, idx) {
                  final slide = kAuthIntroSlides[idx];
                  return _SplitIntroSlide(
                    slide: slide,
                    clock: widget.ambient,
                    palette: palette,
                    reduceMotion: widget.reduceMotion,
                    active: idx == currentIdx,
                  );
                },
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                28,
                isShort ? 2 : 6,
                28,
                isShort ? 10 : 24,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (int i = 0; i < kAuthIntroSlides.length; i++) ...[
                    _IntroSlideIndicator(
                      key: Key('auth_hero_chapter_$i'),
                      active: i == currentIdx,
                      palette: palette,
                      reduceMotion: widget.reduceMotion,
                      onTap: () => _goToSlide(i),
                    ),
                    if (i < kAuthIntroSlides.length - 1)
                      const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMobileBanner(BuildContext context) {
    final palette = widget.palette;
    final currentIdx = widget.activeSlide.clamp(0, kAuthIntroSlides.length - 1);
    final stageHeight = widget.isShortViewport ? 130.0 : 168.0;

    return SizedBox(
      key: const Key('auth_motion_hero_stage'),
      height: stageHeight,
      width: double.infinity,
      child: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              physics: SkiftScrollPhysics.page,
              itemCount: kAuthIntroSlides.length,
              onPageChanged: widget.onSlideChanged,
              itemBuilder: (ctx, idx) {
                final slide = kAuthIntroSlides[idx];
                return _MobileIntroSlide(
                  slide: slide,
                  clock: widget.ambient,
                  palette: palette,
                  reduceMotion: widget.reduceMotion,
                  active: idx == currentIdx,
                  shortViewport: widget.isShortViewport,
                  horizontalPadding: widget.horizontalPadding,
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: widget.isShortViewport ? 4 : 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < kAuthIntroSlides.length; i++) ...[
                  _IntroSlideIndicator(
                    key: Key('auth_hero_chapter_$i'),
                    active: i == currentIdx,
                    palette: palette,
                    reduceMotion: widget.reduceMotion,
                    onTap: () => _goToSlide(i),
                  ),
                  if (i < kAuthIntroSlides.length - 1)
                    const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileCompact(BuildContext context) {
    final palette = widget.palette;
    final currentIdx = widget.activeSlide.clamp(0, kAuthIntroSlides.length - 1);
    final slide = kAuthIntroSlides[currentIdx];
    final accent = introHeadlineAccent(slide.index);

    return GestureDetector(
      key: const Key('auth_hero_chapter_cycle'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _goToSlide((currentIdx + 1) % kAuthIntroSlides.length),
      child: SizedBox(
        key: const Key('auth_motion_hero_stage'),
        height: 58,
        width: double.infinity,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: widget.horizontalPadding,
            vertical: 4,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 58,
                height: 46,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      key: Key('auth_intro_artwork_${slide.index}'),
                      size: Size.infinite,
                      painter: IntroArtwork(
                        index: slide.index,
                        clock: widget.ambient,
                        still: widget.reduceMotion,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      label: slide.fullTitle,
                      excludeSemantics: true,
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              slide.lead,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SkiftTheme.editorial(
                                color: palette.inkPrimary,
                                size: 15,
                                weight: FontWeight.w600,
                                height: 1.1,
                                letterSpacing: -0.35,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: accent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(5, 1, 6, 2),
                              child: Text(
                                slide.highlight,
                                maxLines: 1,
                                style: SkiftTheme.editorial(
                                  color: const Color(0xFF171717),
                                  size: 13.5,
                                  weight: FontWeight.w600,
                                  height: 1.05,
                                  letterSpacing: -0.25,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      slide.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkiftTheme.display(
                        color: palette.inkSecondary,
                        size: 11,
                        weight: FontWeight.w500,
                        height: 1.25,
                        letterSpacing: 0.02,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < kAuthIntroSlides.length; i++) ...[
                    AnimatedContainer(
                      duration: widget.reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      width: i == currentIdx ? 14 : 5,
                      height: 4,
                      decoration: BoxDecoration(
                        color: i == currentIdx
                            ? palette.accent
                            : palette.borderStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    if (i < kAuthIntroSlides.length - 1)
                      const SizedBox(width: 4),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SplitIntroSlide extends StatelessWidget {
  const _SplitIntroSlide({
    required this.slide,
    required this.clock,
    required this.palette,
    required this.reduceMotion,
    required this.active,
  });

  final AuthIntroSlideData slide;
  final Animation<double> clock;
  final AuthSurfacePalette palette;
  final bool reduceMotion;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, area) {
        final compact = area.maxHeight < 460;
        final veryShort = area.maxHeight < 300;
        final inset = area.maxWidth < 360 ? 16.0 : 28.0;

        final heading = Padding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: SizedBox(
            height: veryShort ? 74 : (compact ? 94 : 136),
            width: double.infinity,
            child: IntroHeadline(
              lead: slide.lead,
              highlight: slide.highlight,
              index: slide.index,
              animate: !reduceMotion && active,
              leadColor: palette.inkPrimary,
            ),
          ),
        );

        final description = Padding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 330),
            child: Text(
              slide.description,
              textAlign: TextAlign.center,
              maxLines: veryShort ? 2 : 3,
              overflow: TextOverflow.ellipsis,
              style: SkiftTheme.display(
                color: palette.inkSecondary,
                size: compact ? 13.5 : 15.5,
                weight: FontWeight.w500,
                height: 1.45,
                letterSpacing: .02,
              ),
            ),
          ),
        );

        final artwork = RepaintBoundary(
          child: CustomPaint(
            key: Key('auth_intro_artwork_${slide.index}'),
            size: Size.infinite,
            painter: IntroArtwork(
              index: slide.index,
              clock: clock,
              still: reduceMotion,
            ),
          ),
        );

        if (veryShort) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                Expanded(child: artwork),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      heading,
                      const SizedBox(height: 6),
                      description,
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        final artHeight = math.min(
          area.maxWidth * 0.68,
          math.max(96.0, area.maxHeight * (compact ? 0.44 : 0.48)),
        );

        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: area.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                heading,
                SizedBox(
                  height: artHeight,
                  width: area.maxWidth,
                  child: artwork,
                ),
                SizedBox(height: compact ? 6 : 14),
                description,
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MobileIntroSlide extends StatelessWidget {
  const _MobileIntroSlide({
    required this.slide,
    required this.clock,
    required this.palette,
    required this.reduceMotion,
    required this.active,
    required this.shortViewport,
    required this.horizontalPadding,
  });

  final AuthIntroSlideData slide;
  final Animation<double> clock;
  final AuthSurfacePalette palette;
  final bool reduceMotion;
  final bool active;
  final bool shortViewport;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final artWidth = shortViewport ? 116.0 : 148.0;
    final artHeight = shortViewport ? 88.0 : 112.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        shortViewport ? 2 : 6,
        horizontalPadding,
        shortViewport ? 2 : 4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: artWidth,
            height: artHeight,
            child: Padding(
              padding: EdgeInsets.only(bottom: shortViewport ? 8 : 12),
              child: RepaintBoundary(
                child: CustomPaint(
                  key: Key('auth_intro_artwork_${slide.index}'),
                  size: Size.infinite,
                  painter: IntroArtwork(
                    index: slide.index,
                    clock: clock,
                    still: reduceMotion,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: shortViewport ? 10 : 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: shortViewport ? 52 : 68,
                  width: double.infinity,
                  child: IntroHeadline(
                    lead: slide.lead,
                    highlight: slide.highlight,
                    index: slide.index,
                    animate: !reduceMotion && active,
                    leadColor: palette.inkPrimary,
                    alignment: Alignment.centerLeft,
                    leftAlignHighlight: true,
                  ),
                ),
                SizedBox(height: shortViewport ? 4 : 6),
                Text(
                  slide.description,
                  maxLines: shortViewport ? 2 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: SkiftTheme.display(
                    color: palette.inkSecondary,
                    size: shortViewport ? 11.5 : 12.5,
                    weight: FontWeight.w500,
                    height: 1.38,
                    letterSpacing: 0.02,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IntroSlideIndicator extends StatelessWidget {
  const _IntroSlideIndicator({
    super.key,
    required this.active,
    required this.palette,
    required this.reduceMotion,
    required this.onTap,
  });

  final bool active;
  final AuthSurfacePalette palette;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          width: active ? 26 : 7,
          height: 6,
          decoration: BoxDecoration(
            color: active ? palette.accent : palette.borderStrong,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    );
  }
}
