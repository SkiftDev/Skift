import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../../shared/widgets/pill_glide_indicator.dart';
import '../../../shared/widgets/tyfs_icons.dart';
import '../../deck/widgets/sound_lab_minimal_widgets.dart';
import '../ncs_visualizer_screen.dart';
import '../ncs_visualizer_state.dart';

/// Cached top-level backdrop filter per `docs/LIQUID_GLASS_BLUR_SKILL.md`.
final ui.ImageFilter _kNcsLiquidGlassBlur =
    ui.ImageFilter.blur(sigmaX: 27, sigmaY: 27);

/// Exact optical tokens from `docs/LIQUID_GLASS_BLUR_SKILL.md`.
class _NcsGlassInk {
  const _NcsGlassInk({
    required this.isDark,
    required this.fg,
    required this.muted,
    required this.platterBg,
    required this.platterBorder,
    required this.headerBtnBg,
    required this.headerBtnBorder,
    required this.pillBg,
    required this.pillBorder,
    required this.activePillBg,
    required this.activePillBorder,
    required this.divider,
    required this.shadows,
  });

  factory _NcsGlassInk.of(bool isDark) {
    return _NcsGlassInk(
      isDark: isDark,
      fg: isDark ? Colors.white : const Color(0xFF0B0C10),
      muted: isDark ? Colors.white.withAlpha(206) : const Color(0xFF3C3C43),
      platterBg: isDark
          ? const Color(0xFF0B0E16).withAlpha(20)
          : Colors.white.withAlpha(156),
      platterBorder:
          isDark ? Colors.white.withAlpha(40) : Colors.white.withAlpha(244),
      headerBtnBg:
          isDark ? Colors.white.withAlpha(26) : Colors.black.withAlpha(10),
      headerBtnBorder:
          isDark ? Colors.white.withAlpha(46) : Colors.black.withAlpha(14),
      pillBg: isDark ? Colors.white.withAlpha(18) : Colors.black.withAlpha(10),
      pillBorder:
          isDark ? Colors.white.withAlpha(38) : Colors.black.withAlpha(16),
      activePillBg:
          isDark ? Colors.white.withAlpha(44) : Colors.white.withAlpha(238),
      activePillBorder: isDark
          ? Colors.white.withAlpha(115)
          : const Color(0xFF0B0C10).withAlpha(48),
      divider: isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(16),
      shadows: isDark
          ? const [
              Shadow(
                color: Color(0x88000000),
                blurRadius: 7,
                offset: Offset(0, 0.8),
              ),
            ]
          : null,
    );
  }

  final bool isDark;
  final Color fg;
  final Color muted;
  final Color platterBg;
  final Color platterBorder;
  final Color headerBtnBg;
  final Color headerBtnBorder;
  final Color pillBg;
  final Color pillBorder;
  final Color activePillBg;
  final Color activePillBorder;
  final Color divider;
  final List<Shadow>? shadows;
}

/// Compact floating centered Liquid Glass modal opened by the visualizer button
/// inside `NowPlayingSheet`. Follows `docs/LIQUID_GLASS_BLUR_SKILL.md` optical
/// tokens with a ~30% tighter, cleaner layout.
class NcsVisualizerSettingsSheet extends ConsumerWidget {
  const NcsVisualizerSettingsSheet({
    required this.atmosphere,
    required this.accent,
    required this.onClose,
    super.key,
  });

  final CoverAtmosphere atmosphere;
  final Color accent;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = _NcsGlassInk.of(isDark);
    final settings = ref.watch(ncsVisualizerSettingsProvider);
    final ctrl = ref.read(ncsVisualizerSettingsProvider.notifier);

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = screenSize.height - safePad.top - safePad.bottom;
    final modalWidth = math.min(420.0, screenSize.width - 24.0);
    final maxModalHeight = math.max(
      320.0,
      math.min(
        math.min(usableH * 0.74, 590.0),
        usableH - 36.0,
      ),
    );
    const outerRadius = BorderRadius.all(Radius.circular(28));

    return Center(
      child: Container(
        key: const Key('now_playing_visualizer_settings_sheet'),
        width: modalWidth,
        constraints: BoxConstraints(maxHeight: maxModalHeight),
        decoration: BoxDecoration(
            borderRadius: outerRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 76 : 24),
                blurRadius: 36,
                spreadRadius: -2,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: outerRadius,
              child: BackdropFilter(
                filter: _kNcsLiquidGlassBlur,
                child: Stack(
                  children: [
                    // 1. Balanced translucent glass body (uniform contrast)
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: outerRadius,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            stops: const [0.0, 0.45, 1.0],
                            colors: isDark
                                ? [
                                    const Color(0xFF232733).withAlpha(128),
                                    const Color(0xFF1A1E29).withAlpha(142),
                                    const Color(0xFF10131C).withAlpha(158),
                                  ]
                                : [
                                    Colors.white.withAlpha(218),
                                    const Color(0xFFF6F7FC).withAlpha(204),
                                    Colors.white.withAlpha(224),
                                  ],
                          ),
                          border: Border.all(
                            color: Colors.white.withAlpha(isDark ? 64 : 216),
                            width: 0.65,
                          ),
                        ),
                      ),
                    ),
                    // 2. Subtle diagonal wet-glass specular sweep
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: outerRadius,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              stops: const [0.0, 0.18, 0.86, 1.0],
                              colors: [
                                Colors.white.withAlpha(isDark ? 20 : 96),
                                Colors.white.withAlpha(isDark ? 5 : 28),
                                Colors.transparent,
                                Colors.white.withAlpha(isDark ? 4 : 26),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 3. Tight top & bottom meniscus rim glint
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: outerRadius,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0.0, 0.05, 0.96, 1.0],
                              colors: [
                                Colors.white.withAlpha(isDark ? 18 : 88),
                                Colors.transparent,
                                Colors.transparent,
                                Colors.white.withAlpha(isDark ? 4 : 24),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 4. Compact Modal Content
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header row: Title + Enable Switch + Fullscreen + Close
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 13, 12, 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'NCS Visualizer',
                                      style: TextStyle(
                                        color: ink.fg,
                                        fontSize: 16.0,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.35,
                                        shadows: ink.shadows,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      settings.enabled
                                          ? '16:9 stage active'
                                          : 'Replace cover with 16:9 stage',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: ink.muted,
                                        fontSize: 11.0,
                                        shadows: ink.shadows,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Transform.scale(
                                scale: 0.90,
                                child: SkiftLuxurySwitch(
                                  key: const Key('ncs_settings_enable_switch'),
                                  value: settings.enabled,
                                  activeColor:
                                      SoundLabMinimalPalette.activeGreen,
                                  onChanged: (v) {
                                    HapticFeedback.selectionClick();
                                    ctrl.setEnabled(v);
                                  },
                                ),
                              ),
                              const SizedBox(width: 6),
                              _SheetCircleAction(
                                key:
                                    const Key('ncs_settings_fullscreen_button'),
                                tooltip: 'Fullscreen Visualizer',
                                ink: ink,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  if (!settings.enabled) ctrl.setEnabled(true);
                                  onClose();
                                  NcsVisualizerScreen.show(context);
                                },
                                child: TyfsIcon(
                                  TyfsIconGlyph.arrowUpRight,
                                  size: 14.5,
                                  color: ink.fg,
                                  animateOnTap: false,
                                ),
                              ),
                              const SizedBox(width: 6),
                              _SheetCircleAction(
                                key: const Key('ncs_settings_close_button'),
                                tooltip: 'Close',
                                ink: ink,
                                onTap: onClose,
                                child: TyfsIcon(
                                  TyfsIconGlyph.close,
                                  size: 14,
                                  color: ink.fg,
                                  animateOnTap: false,
                                ),
                              ),
                            ],
                          ),
                        ),

                        Container(height: 0.5, color: ink.divider),

                        // Compact Scrollable Settings Body
                        Flexible(
                          child: ListView(
                            shrinkWrap: true,
                            physics: SkiftScrollPhysics.sheet,
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                            children: [
                              // 1. Visualizer Position (Left / Center / Right)
                              _SectionCard(
                                ink: ink,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _SectionHeader(
                                      title: 'VISUALIZER POSITION',
                                      trailing:
                                          settings.visualizerPosition.label,
                                      ink: ink,
                                    ),
                                    const SizedBox(height: 6),
                                    _ThreeWayPositionRow(
                                      keyPrefix: 'ncs_pos',
                                      selected: settings.visualizerPosition,
                                      ink: ink,
                                      onSelected: (pos) {
                                        HapticFeedback.selectionClick();
                                        ctrl.setVisualizerPosition(pos);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6.5),

                              // 2. Background Mode & Custom Background Image Upload
                              _SectionCard(
                                ink: ink,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _SectionHeader(
                                      title: 'BACKGROUND',
                                      trailing: settings.backgroundMode ==
                                                  NcsBackgroundMode.custom &&
                                              settings.customBackgroundName
                                                  .isNotEmpty
                                          ? settings.customBackgroundName
                                          : settings.backgroundMode.label,
                                      ink: ink,
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        color: ink.pillBg,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: ink.pillBorder,
                                          width: 0.55,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          for (final mode
                                              in NcsBackgroundMode.values)
                                            Expanded(
                                              child: _SegmentButton(
                                                key: Key('ncs_bg_${mode.id}'),
                                                label: mode.label,
                                                selected:
                                                    settings.backgroundMode ==
                                                        mode,
                                                ink: ink,
                                                onTap: () {
                                                  HapticFeedback
                                                      .selectionClick();
                                                  if (mode ==
                                                          NcsBackgroundMode
                                                              .custom &&
                                                      !settings
                                                          .hasCustomBackground) {
                                                    ctrl.pickCustomBackground();
                                                  } else {
                                                    ctrl.setBackgroundMode(
                                                      mode,
                                                    );
                                                  }
                                                },
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _UploadActionButton(
                                            key: const Key(
                                              'ncs_upload_bg_button',
                                            ),
                                            icon: Icons.wallpaper_rounded,
                                            label: settings.hasCustomBackground
                                                ? 'Change (${settings.customBackgroundName})'
                                                : 'Upload Background',
                                            ink: ink,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              ctrl.pickCustomBackground();
                                            },
                                          ),
                                        ),
                                        if (settings.hasCustomBackground) ...[
                                          const SizedBox(width: 6),
                                          _SmallDangerBtn(
                                            key: const Key(
                                              'ncs_clear_bg_button',
                                            ),
                                            onTap: () {
                                              HapticFeedback.lightImpact();
                                              ctrl.clearCustomBackground();
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6.5),

                              // 3. Logo Upload & Logo Position (Left / Center / Right)
                              _SectionCard(
                                ink: ink,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _SectionHeader(
                                      title: 'LOGO OVERLAY',
                                      trailing: settings.logoMode ==
                                                  NcsLogoMode.custom &&
                                              settings.customLogoName.isNotEmpty
                                          ? settings.customLogoName
                                          : settings.logoMode.label,
                                      ink: ink,
                                    ),
                                    const SizedBox(height: 7),
                                    SizedBox(
                                      height: 31,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        itemCount: NcsLogoMode.values.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(width: 4.5),
                                        itemBuilder: (_, idx) {
                                          final mode = NcsLogoMode.values[idx];
                                          return _SegmentButton(
                                            key: Key('ncs_logo_${mode.id}'),
                                            label: mode.label,
                                            selected: settings.logoMode == mode,
                                            ink: ink,
                                            unboundedWidth: true,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              if (mode == NcsLogoMode.custom &&
                                                  !settings.hasCustomLogo) {
                                                ctrl.pickCustomLogo();
                                              } else {
                                                ctrl.setLogoMode(mode);
                                              }
                                            },
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _UploadActionButton(
                                            key: const Key(
                                              'ncs_upload_logo_button',
                                            ),
                                            icon: Icons
                                                .add_photo_alternate_rounded,
                                            label: settings.hasCustomLogo
                                                ? 'Change (${settings.customLogoName})'
                                                : 'Upload Logo (PNG / SVG)',
                                            ink: ink,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              ctrl.pickCustomLogo();
                                            },
                                          ),
                                        ),
                                        if (settings.hasCustomLogo) ...[
                                          const SizedBox(width: 6),
                                          _SmallDangerBtn(
                                            key: const Key(
                                              'ncs_clear_logo_button',
                                            ),
                                            onTap: () {
                                              HapticFeedback.lightImpact();
                                              ctrl.clearCustomLogo();
                                            },
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 7),
                                    Text(
                                      'LOGO POSITION',
                                      style: SkiftTheme.mono(
                                        color: ink.muted,
                                        size: 7.8,
                                        weight: FontWeight.w700,
                                        letterSpacing: 0.55,
                                      ).copyWith(shadows: ink.shadows),
                                    ),
                                    const SizedBox(height: 4),
                                    _ThreeWayPositionRow(
                                      keyPrefix: 'ncs_logo_pos',
                                      selected: settings.logoPosition,
                                      ink: ink,
                                      onSelected: (pos) {
                                        HapticFeedback.selectionClick();
                                        ctrl.setLogoPosition(pos);
                                      },
                                    ),
                                    if (settings.logoMode !=
                                        NcsLogoMode.none) ...[
                                      const SizedBox(height: 5),
                                      _CompactSlider(
                                        key: const Key('ncs_logo_scale_slider'),
                                        label: 'LOGO SIZE',
                                        value: settings.logoScale * 100.0,
                                        min: 40.0,
                                        max: 160.0,
                                        ink: ink,
                                        onChanged: (v) =>
                                            ctrl.setLogoScale(v / 100.0),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6.5),

                              // 4. Genre Color Palette & Live Motion Sliders
                              _SectionCard(
                                ink: ink,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _SectionHeader(
                                      title: 'COLOR & REACTIVITY',
                                      trailing: settings.genre.label,
                                      ink: ink,
                                    ),
                                    const SizedBox(height: 7),
                                    SizedBox(
                                      height: 29,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        itemCount:
                                            NcsGenrePalette.values.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(width: 4.5),
                                        itemBuilder: (_, idx) {
                                          final g = NcsGenrePalette.values[idx];
                                          final sel = settings.genre == g;
                                          return GestureDetector(
                                            key: Key('ncs_sheet_genre_${g.id}'),
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              ctrl.setGenre(g);
                                            },
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 150,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 4.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: sel
                                                    ? ink.activePillBg
                                                    : ink.pillBg,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                border: Border.all(
                                                  color: sel
                                                      ? ink.activePillBorder
                                                      : ink.pillBorder,
                                                  width: sel ? 0.85 : 0.55,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Container(
                                                    width: 6.5,
                                                    height: 6.5,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: g.isPrismatic
                                                          ? null
                                                          : g.primary,
                                                      gradient: g.isPrismatic
                                                          ? const SweepGradient(
                                                              colors: <Color>[
                                                                Color(
                                                                  0xFF3EFCF0,
                                                                ),
                                                                Color(
                                                                  0xFF2A83FF,
                                                                ),
                                                                Color(
                                                                  0xFFFF26D4,
                                                                ),
                                                                Color(
                                                                  0xFFFFF618,
                                                                ),
                                                                Color(
                                                                  0xFF3EFCF0,
                                                                ),
                                                              ],
                                                            )
                                                          : null,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4.5),
                                                  Text(
                                                    g.shortLabel,
                                                    style: TextStyle(
                                                      color: sel
                                                          ? ink.fg
                                                          : ink.muted,
                                                      fontSize: 10.6,
                                                      fontWeight: sel
                                                          ? FontWeight.w700
                                                          : FontWeight.w500,
                                                      shadows: ink.shadows,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _CompactSlider(
                                      key: const Key('ncs_sheet_slider_glow'),
                                      label: 'GLOW',
                                      value: settings.glow.toDouble(),
                                      min: 0,
                                      max: 100,
                                      ink: ink,
                                      onChanged: ctrl.setGlow,
                                    ),
                                    _CompactSlider(
                                      key: const Key(
                                        'ncs_sheet_slider_particles',
                                      ),
                                      label: 'PARTICLES',
                                      value: settings.particles.toDouble(),
                                      min: 0,
                                      max: 100,
                                      ink: ink,
                                      onChanged: ctrl.setParticles,
                                    ),
                                    _CompactSlider(
                                      key: const Key('ncs_sheet_slider_pump'),
                                      label: 'BASS PUMP',
                                      value: settings.pump.toDouble(),
                                      min: 0,
                                      max: 100,
                                      ink: ink,
                                      onChanged: ctrl.setPump,
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 5,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        for (final tier in NcsVisualizerSettings
                                            .supportedFpsTiers)
                                          _SmallPillBtn(
                                            key: Key('ncs_sheet_fps_$tier'),
                                            label: '$tier FPS',
                                            selected: settings.fps == tier,
                                            ink: ink,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              ctrl.setFps(tier);
                                            },
                                          ),
                                        _SmallPillBtn(
                                          key: const Key('ncs_sheet_demo_btn'),
                                          label: settings.demoMode
                                              ? 'DEMO ON'
                                              : 'DEMO',
                                          selected: settings.demoMode,
                                          ink: ink,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            ctrl.setDemoMode(
                                              !settings.demoMode,
                                            );
                                          },
                                        ),
                                        _SmallPillBtn(
                                          key: const Key('ncs_sheet_reset_btn'),
                                          label: 'RESET',
                                          selected: false,
                                          ink: ink,
                                          onTap: () {
                                            HapticFeedback.lightImpact();
                                            ctrl.resetDefaults();
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ),
    );
  }
}

class _SheetCircleAction extends StatelessWidget {
  const _SheetCircleAction({
    required this.tooltip,
    required this.ink,
    required this.onTap,
    required this.child,
    super.key,
  });

  final String tooltip;
  final _NcsGlassInk ink;
  final VoidCallback onTap;
  final Widget child;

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
            width: 31,
            height: 31,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ink.headerBtnBg,
              border: Border.all(color: ink.headerBtnBorder, width: 0.6),
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.ink,
    required this.child,
  });

  final _NcsGlassInk ink;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9.5, 11, 10.5),
      decoration: BoxDecoration(
        color: ink.platterBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ink.platterBorder, width: 0.55),
      ),
      child: child,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.trailing,
    required this.ink,
  });

  final String title;
  final String trailing;
  final _NcsGlassInk ink;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: SkiftTheme.mono(
            color: ink.muted,
            size: 8.8,
            weight: FontWeight.w800,
            letterSpacing: 0.65,
          ).copyWith(shadows: ink.shadows),
        ),
        const Spacer(),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2),
            decoration: BoxDecoration(
              color: ink.pillBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: ink.pillBorder, width: 0.55),
            ),
            child: Text(
              trailing,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: ink.fg.withAlpha(232),
                fontSize: 10.0,
                fontWeight: FontWeight.w600,
                shadows: ink.shadows,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ThreeWayPositionRow extends StatelessWidget {
  const _ThreeWayPositionRow({
    required this.keyPrefix,
    required this.selected,
    required this.ink,
    required this.onSelected,
  });

  final String keyPrefix;
  final NcsStageAlignment selected;
  final _NcsGlassInk ink;
  final ValueChanged<NcsStageAlignment> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: ink.pillBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: ink.pillBorder, width: 0.55),
      ),
      child: PillGlideTrack(
        count: NcsStageAlignment.values.length,
        selectedIndex: NcsStageAlignment.values.indexOf(selected),
        pillDecoration: BoxDecoration(
          color: ink.activePillBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          children: [
            for (final pos in NcsStageAlignment.values)
              Expanded(
                child: _SegmentButton(
                  key: Key('${keyPrefix}_${pos.id}'),
                  label: pos.label,
                  icon: switch (pos) {
                    NcsStageAlignment.left =>
                      Icons.align_horizontal_left_rounded,
                    NcsStageAlignment.center =>
                      Icons.align_horizontal_center_rounded,
                    NcsStageAlignment.right =>
                      Icons.align_horizontal_right_rounded,
                  },
                  selected: selected == pos,
                  ink: ink,
                  showActiveFill: false,
                  onTap: () => onSelected(pos),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.ink,
    required this.onTap,
    this.icon,
    this.unboundedWidth = false,
    this.showActiveFill = true,
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final _NcsGlassInk ink;
  final VoidCallback onTap;
  final bool unboundedWidth;
  final bool showActiveFill;

  @override
  Widget build(BuildContext context) {
    final textWidget = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: selected ? ink.fg : ink.muted,
        fontSize: 10.8,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        shadows: ink.shadows,
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(
          vertical: 6.2,
          horizontal: unboundedWidth ? 11 : 5.5,
        ),
        decoration: BoxDecoration(
          color: selected && showActiveFill
              ? ink.activePillBg
              : (unboundedWidth ? ink.pillBg : Colors.transparent),
          borderRadius: BorderRadius.circular(999),
          border: unboundedWidth
              ? Border.all(
                  color: selected ? ink.activePillBorder : ink.pillBorder,
                  width: 0.6,
                )
              : null,
        ),
        child: Row(
          mainAxisSize: unboundedWidth ? MainAxisSize.min : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 11.5,
                color: selected ? ink.fg : ink.muted,
              ),
              const SizedBox(width: 3),
            ],
            if (unboundedWidth) textWidget else Flexible(child: textWidget),
          ],
        ),
      ),
    );
  }
}

class _UploadActionButton extends StatelessWidget {
  const _UploadActionButton({
    required this.icon,
    required this.label,
    required this.ink,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final _NcsGlassInk ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: ink.pillBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: ink.pillBorder, width: 0.6),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: ink.fg),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink.fg,
                  fontSize: 11.0,
                  fontWeight: FontWeight.w600,
                  shadows: ink.shadows,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallDangerBtn extends StatelessWidget {
  const _SmallDangerBtn({
    required this.onTap,
    super.key,
  });

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 27,
        height: 27,
        decoration: BoxDecoration(
          color: const Color(0xFFFF3B5C).withAlpha(28),
          shape: BoxShape.circle,
          border: Border.all(
            color: const Color(0xFFFF3B5C).withAlpha(110),
            width: 0.7,
          ),
        ),
        child: const Center(
          child: TyfsIcon(
            TyfsIconGlyph.trash,
            size: 13,
            color: Color(0xFFFF5C78),
            animateOnTap: false,
          ),
        ),
      ),
    );
  }
}

class _CompactSlider extends StatelessWidget {
  const _CompactSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.ink,
    required this.onChanged,
    super.key,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final _NcsGlassInk ink;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 29,
      child: Row(
        children: [
          SizedBox(
            width: 68,
            child: Text(
              label,
              style: SkiftTheme.mono(
                color: ink.muted,
                size: 8.4,
                weight: FontWeight.w700,
              ).copyWith(shadows: ink.shadows),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                activeTrackColor: ink.fg,
                inactiveTrackColor: ink.fg.withAlpha(42),
                thumbColor: Colors.white,
                overlayColor: ink.fg.withAlpha(24),
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 5.4),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
              ),
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              '${value.round()}%',
              textAlign: TextAlign.right,
              style: SkiftTheme.mono(
                color: ink.fg,
                size: 8.8,
                weight: FontWeight.w700,
              ).copyWith(shadows: ink.shadows),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallPillBtn extends StatelessWidget {
  const _SmallPillBtn({
    required this.label,
    required this.selected,
    required this.ink,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final _NcsGlassInk ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? (ink.isDark ? Colors.white : const Color(0xFF0B0C10))
              : ink.pillBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? Colors.transparent : ink.pillBorder,
            width: 0.6,
          ),
        ),
        child: Text(
          label,
          style: SkiftTheme.mono(
            color: selected
                ? (ink.isDark ? const Color(0xFF0B0C10) : Colors.white)
                : ink.fg.withAlpha(224),
            size: 8.2,
            weight: FontWeight.w800,
          ).copyWith(shadows: selected ? null : ink.shadows),
        ),
      ),
    );
  }
}
