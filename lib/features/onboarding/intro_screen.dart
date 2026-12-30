import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/app_ui_style.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/jigg_icon.dart';
import 'intro_artwork.dart';
import 'intro_headline.dart';
import 'intro_style_picker.dart';

const _cream = SkiftPalette.brandCream;
const _muted = Color(0xFFC4BCB2);
const _slides = [
  ...kIntroContentSlides,
  (
    lead: 'Pick your',
    highlight: 'style.',
    description: 'Choose an app UI. You can change it later in Settings.'
  ),
];

class SkiftIntroScreen extends ConsumerStatefulWidget {
  const SkiftIntroScreen({super.key, this.initialPage = 0, this.onFinished});
  final int initialPage;
  final VoidCallback? onFinished;

  @override
  ConsumerState<SkiftIntroScreen> createState() => _SkiftIntroScreenState();
}

class _SkiftIntroScreenState extends ConsumerState<SkiftIntroScreen>
    with SingleTickerProviderStateMixin {
  int get _stylePage => _slides.length - 1;
  late int _index = widget.initialPage.clamp(0, _stylePage);
  late final _pages = PageController(initialPage: _index);
  late final _clock =
      AnimationController(vsync: this, duration: IntroArtwork.period);
  bool _leaving = false;
  AppUiStyle? _selection;

  @override
  void dispose() {
    _pages.dispose();
    _clock.dispose();
    super.dispose();
  }

  void _setMotion(bool still) {
    if (still) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  void _replay() {
    _clock.value = .16;
    _clock.repeat();
  }

  void _goTo(int target, bool still) {
    if (_leaving || !_pages.hasClients) return;
    JiggFeedback.playTap(ref);
    if (still) {
      _pages.jumpToPage(target);
    } else {
      _pages.animateToPage(target,
          duration: const Duration(milliseconds: 540),
          curve: Curves.easeInOutCubic);
    }
  }

  Future<void> _finish() async {
    final style = _selection;
    if (_leaving || style == null || _index != _stylePage) return;
    _leaving = true;
    JiggFeedback.playTap(ref);
    try {
      final settings = ref.read(appSettingsProvider.notifier);
      if (style.isMinxM3e) {
        await settings.setMinxM3eVariant(MinxM3eVariant.material3Expressive);
        if (!mounted) return;
      }
      await settings.setUiStyle(style);
      if (!mounted) return;
      if (widget.onFinished != null) {
        widget.onFinished!();
      } else {
        await ref.read(onboardingCompletedProvider.notifier).complete();
      }
    } finally {
      _leaving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final still = ref.watch(appSettingsProvider.select((s) => s.reduceMotion)) ||
        MediaQuery.disableAnimationsOf(context);
    final last = _index == _stylePage;
    final needsChoice = last && _selection == null;
    _setMotion(still || last);
    final back = _index == 0
        ? const SizedBox(height: 54)
        : Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton.outlined(
                tooltip: 'Back',
                key: const Key('intro_back_button'),
                style: IconButton.styleFrom(
                    foregroundColor: _cream,
                    side: const BorderSide(color: Color(0xFF534B42)),
                    minimumSize: const Size.square(54)),
                onPressed: () => _goTo(_index - 1, still),
                icon: const Icon(Icons.arrow_back_rounded)));
    return PopScope(
        canPop: _index == 0,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && _index > 0) _goTo(_index - 1, still);
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: const Color(0xFF171717),
            body: SafeArea(
                child: Center(
                    child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: LayoutBuilder(builder: (context, bounds) {
                final compact = bounds.maxHeight < 620;
                final landscape = bounds.maxWidth > bounds.maxHeight * 1.18;
                final inset = bounds.maxWidth < 360 ? 18.0 : 26.0;
                return Column(children: [
                  Padding(
                      padding: EdgeInsets.fromLTRB(
                          inset, compact ? 0 : 12, inset - 10, 0),
                      child: Row(children: [
                        SvgPicture.asset(SkiftThemeTokens.headerLogoWhiteAsset,
                            key: const Key('intro_skift_logo'),
                            semanticsLabel: 'Skift',
                            height: compact ? 24 : 30),
                        const Spacer(),
                        if (!last)
                          TextButton(
                              key: const Key('intro_skip_button'),
                              onPressed: () => _goTo(_stylePage, true),
                              style: TextButton.styleFrom(
                                  foregroundColor: _muted,
                                  minimumSize: const Size(56, 48)),
                              child: const Text('Skip',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600)))
                        else
                          const SizedBox(height: 48),
                      ])),
                  Expanded(
                      child: PageView.builder(
                    controller: _pages,
                    physics: SkiftScrollPhysics.page,
                    itemCount: _slides.length,
                    onPageChanged: (i) {
                      if (!still) _clock.value = 0;
                      setState(() => _index = i);
                    },
                    itemBuilder: (context, i) {
                      final slide = _slides[i];
                      final compactSlide = compact ||
                          (i == _stylePage && bounds.maxHeight < 740);
                      final heading = Padding(
                        padding: EdgeInsets.symmetric(horizontal: inset),
                        child: SizedBox(
                            height: compactSlide ? 96 : 148,
                            width: double.infinity,
                            child: IntroHeadline(
                                lead: slide.lead,
                                highlight: slide.highlight,
                                index: i,
                                animate: !still && i == _index)),
                      );
                      final text = Padding(
                          padding: EdgeInsets.symmetric(horizontal: inset),
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 330),
                              child: Text(slide.description,
                                  textAlign: TextAlign.center,
                                  style: SkiftTheme.display(
                                      color: _muted,
                                      size: compactSlide ? 14 : 16,
                                      weight: FontWeight.w500,
                                      height: 1.45,
                                      letterSpacing: .02))));
                      if (i == _stylePage) {
                        return IntroStylePicker(
                          heading: heading,
                          description: text,
                          inset: inset,
                          compact: compactSlide,
                          landscape: landscape,
                          selection: _selection,
                          onSelected: (style) {
                            if (_leaving || _selection == style) return;
                            JiggFeedback.playTap(ref);
                            setState(() => _selection = style);
                          },
                        );
                      }
                      final art = RepaintBoundary(
                          child: GestureDetector(
                              excludeFromSemantics: true,
                              onTap: still ? null : _replay,
                              behavior: HitTestBehavior.opaque,
                              child: CustomPaint(
                                  key: Key('intro_artwork_$i'),
                                  size: Size.infinite,
                                  painter: IntroArtwork(
                                      index: i, clock: _clock, still: still))));
                      if (landscape) {
                        return Row(children: [
                          Expanded(child: art),
                          Expanded(
                              child: SingleChildScrollView(
                                  child: Column(children: [
                            heading,
                            const SizedBox(height: 12),
                            text
                          ])))
                        ]);
                      }
                      return LayoutBuilder(builder: (context, area) {
                        return SingleChildScrollView(
                            physics: const ClampingScrollPhysics(),
                            child: ConstrainedBox(
                                constraints:
                                    BoxConstraints(minHeight: area.maxHeight),
                                child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      heading,
                                      SizedBox(
                                          height: math.min(area.maxWidth * .735,
                                              area.maxHeight * .53),
                                          width: area.maxWidth,
                                          child: art),
                                      SizedBox(height: compact ? 5 : 14),
                                      text,
                                    ])));
                      });
                    },
                  )),
                  Semantics(
                      label: 'Page ${_index + 1} of ${_slides.length}',
                      child: SizedBox(
                          height: compact ? 30 : 62,
                          width: 30 + 17.0 * (_slides.length - 1),
                          child: CustomPaint(
                              painter: _Progress(_pages, _index, still)))),
                  Padding(
                      padding: EdgeInsets.fromLTRB(
                          inset, 0, inset, compact ? 8 : 24),
                      child: Row(children: [
                        if (still)
                          back
                        else
                          AnimatedSize(
                            duration: const Duration(milliseconds: 320),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.centerLeft,
                            child: back,
                          ),
                        Expanded(
                            child: FilledButton(
                          key: const Key('intro_next_button'),
                          style: FilledButton.styleFrom(
                              backgroundColor: _cream,
                              foregroundColor: Colors.black,
                              disabledBackgroundColor: const Color(0xFF383633),
                              disabledForegroundColor: _muted,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              minimumSize: Size(0, compact ? 52 : 60),
                              shape: const StadiumBorder()),
                          onPressed: needsChoice
                              ? null
                              : last
                                  ? _finish
                                  : () => _goTo(_index + 1, still),
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                    child: Text(
                                        last ? 'Start listening' : 'Next step',
                                        textAlign: TextAlign.center,
                                        style: SkiftTheme.display(
                                            color: needsChoice
                                                ? _muted
                                                : Colors.black,
                                            size: 17,
                                            weight: FontWeight.w700,
                                            height: 1.18,
                                            letterSpacing: -.2))),
                                const SizedBox(width: 10),
                                Icon(
                                    last
                                        ? Icons.play_arrow_rounded
                                        : Icons.arrow_forward_rounded,
                                    size: 23),
                              ]),
                        )),
                      ])),
                ]);
              }),
            ))),
          ),
        ));
  }
}

class _Progress extends CustomPainter {
  _Progress(this.pages, this.index, this.still) : super(repaint: pages);
  final PageController pages;
  final int index;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    final position = still || !pages.hasClients
        ? index.toDouble()
        : pages.page ?? index.toDouble();
    double x = 0;
    for (int i = 0; i < _slides.length; i++) {
      final active = 1 - (position - i).abs().clamp(0.0, 1.0);
      final w = 7 + 23 * active;
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height / 2 - 3.5, w, 7),
              const Radius.circular(4)),
          Paint()
            ..color = Color.lerp(const Color(0xFF47433E), _cream, active)!);
      x += w + 10;
    }
  }

  @override
  bool shouldRepaint(_Progress old) =>
      old.index != index || old.still != still || old.pages != pages;
}
