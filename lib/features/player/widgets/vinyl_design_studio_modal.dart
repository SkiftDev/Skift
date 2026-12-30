import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/vinyl_r2_video_catalog.dart';
import '../../../core/models/player_appearance.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/classic_settings_icons.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/track_download_share_actions.dart';
import 'vinyl_disc_designs_painter.dart';

const String _kFontFamily = 'Urbanist';
const Color _kChampagne = Color(0xFFEBDDC3);

/// Unified Vinyl Studio controls panel: Vinyl Spin Speed, Tonearm Design,
/// Vinyl Disc Design pressings, and Outer Vinyl Background media.
class VinylDesignStudioControls extends ConsumerWidget {
  const VinylDesignStudioControls({
    required this.accent,
    this.onLiquidGlass = true,
    super.key,
  });

  final Color accent;
  final bool onLiquidGlass;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    final cardBg =
        isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(9);
    final cardBorder =
        isDark ? Colors.white.withAlpha(26) : Colors.black.withAlpha(16);
    final pillBg =
        isDark ? Colors.white.withAlpha(15) : Colors.black.withAlpha(9);
    final pillBorder =
        isDark ? Colors.white.withAlpha(28) : Colors.black.withAlpha(16);
    const List<Shadow>? shadows = null;

    final cfg = ref.watch(
      appSettingsProvider.select(
        (s) => (
          speed: s.vinylDeckSpeed,
          tonearm: s.vinylTonearmStyle,
          design: s.vinylDeckDiscDesign,
          mediaPath: s.vinylDeckCustomMediaPath,
          mediaKind: s.vinylDeckCustomMediaKind,
          mediaName: s.vinylDeckCustomMediaName,
          mediaOpacity: s.vinylDeckCustomMediaOpacity,
          mediaSpins: s.vinylDeckCustomMediaSpins,
          hasMedia: s.hasVinylDeckCustomMedia,
          revision: s.vinylDeckCustomMediaRevision,
        ),
      ),
    );
    final settingsCtrl = ref.read(appSettingsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Turntable Hardware Card: Vinyl Spin Speed + Tonearm Design
        Container(
          key: const Key('vinyl_deck_speed_selector'),
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cardBorder, width: 0.65),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.speed_rounded,
                    size: 15,
                    color: isDark ? accent : fg,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Vinyl Spin Speed',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontFamily: _kFontFamily,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                  Text(
                    '${cfg.speed.caption} · ${cfg.speed.rpmLabel}',
                    style: SkiftTheme.mono(
                      color: isDark ? accent : fg,
                      size: 10.2,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < VinylDeckSpeed.values.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: _StudioSpeedPill(
                        key: Key(
                          'vinyl_deck_speed_${VinylDeckSpeed.values[i].id}',
                        ),
                        speed: VinylDeckSpeed.values[i],
                        isSelected: VinylDeckSpeed.values[i] == cfg.speed,
                        accent: accent,
                        fg: fg,
                        muted: muted,
                        pillBg: pillBg,
                        pillBorder: pillBorder,
                        isDark: isDark,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          unawaited(
                            settingsCtrl.setVinylDeckSpeed(
                              VinylDeckSpeed.values[i],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),

              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Divider(
                  height: 0.65,
                  thickness: 0.65,
                  color: hairline,
                ),
              ),

              Row(
                key: const Key('vinyl_tonearm_style_selector'),
                children: [
                  Icon(
                    Icons.precision_manufacturing_outlined,
                    size: 15,
                    color: isDark ? accent : fg,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Tonearm Design',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontFamily: _kFontFamily,
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                  Text(
                    cfg.tonearm.caption,
                    style: SkiftTheme.mono(
                      color: isDark ? accent : fg,
                      size: 10.2,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < VinylTonearmStyle.values.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: _StudioTonearmPill(
                        key: Key(
                          'vinyl_tonearm_style_${VinylTonearmStyle.values[i].id}',
                        ),
                        style: VinylTonearmStyle.values[i],
                        isSelected: VinylTonearmStyle.values[i] == cfg.tonearm,
                        accent: accent,
                        fg: fg,
                        muted: muted,
                        pillBg: pillBg,
                        pillBorder: pillBorder,
                        isDark: isDark,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          unawaited(
                            settingsCtrl.setVinylTonearmStyle(
                              VinylTonearmStyle.values[i],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Divider(
            height: 0.65,
            thickness: 0.65,
            color: hairline,
          ),
        ),

        // 2. Vinyl Disc Design Pressings (2x2 visual swatch grid)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Icon(
                Icons.album_rounded,
                size: 14.5,
                color: isDark ? accent : fg,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Vinyl Disc Design',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    fontFamily: _kFontFamily,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              Text(
                cfg.design.caption,
                style: context.text.labelSmall?.copyWith(
                  fontFamily: _kFontFamily,
                  color: isDark ? accent : fg,
                  fontSize: 11.0,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          key: const Key('vinyl_disc_design_selector'),
          builder: (context, constraints) {
            const spacing = 7.0;
            final tileW = (constraints.maxWidth - spacing) * 0.5;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final design in VinylDiscDesign.values)
                  SizedBox(
                    width: tileW,
                    child: _VinylDesignSwatchTile(
                      key: Key('vinyl_disc_design_${design.id}'),
                      design: design,
                      selected: cfg.design == design,
                      accent: accent,
                      cardBg: cardBg,
                      cardBorder: cardBorder,
                      fg: fg,
                      muted: muted,
                      isDark: isDark,
                      shadows: shadows,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(settingsCtrl.setVinylDeckDiscDesign(design));
                      },
                    ),
                  ),
              ],
            );
          },
        ),

        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Divider(
            height: 0.65,
            thickness: 0.65,
            color: hairline,
          ),
        ),

        // 3. Custom Outer Vinyl Image / Video (strictly outer ring, keeps center cover art!)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Icon(
                Icons.wallpaper_rounded,
                size: 14.5,
                color: isDark ? accent : fg,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Outer Vinyl Background',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    fontFamily: _kFontFamily,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              Text(
                cfg.hasMedia ? cfg.mediaKind.label : 'Outer ring only',
                style: context.text.labelSmall?.copyWith(
                  fontFamily: _kFontFamily,
                  color: cfg.hasMedia ? (isDark ? accent : fg) : muted,
                  fontSize: 10.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          key: const Key('vinyl_custom_outer_media_section'),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cardBorder, width: 0.65),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _MediaActionButton(
                      key: const Key('vinyl_custom_media_pick_image'),
                      icon: Icons.image_rounded,
                      label: cfg.mediaKind == VinylCustomMediaKind.image
                          ? 'Change Image'
                          : 'Add Image',
                      active: cfg.mediaKind == VinylCustomMediaKind.image,
                      accent: accent,
                      pillBg: pillBg,
                      pillBorder: pillBorder,
                      fg: fg,
                      isDark: isDark,
                      shadows: shadows,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(
                          settingsCtrl.pickVinylDeckCustomMedia(
                            allowImages: true,
                            allowVideos: false,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: _MediaActionButton(
                      key: const Key('vinyl_custom_media_pick_video'),
                      icon: Icons.movie_rounded,
                      label: cfg.mediaKind == VinylCustomMediaKind.video
                          ? 'Change Video'
                          : 'Add Video',
                      active: cfg.mediaKind == VinylCustomMediaKind.video,
                      accent: accent,
                      pillBg: pillBg,
                      pillBorder: pillBorder,
                      fg: fg,
                      isDark: isDark,
                      shadows: shadows,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(
                          settingsCtrl.pickVinylDeckCustomMedia(
                            allowImages: false,
                            allowVideos: true,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              _MediaActionButton(
                key: const Key('vinyl_custom_media_open_r2_library'),
                icon: Icons.cloud_download_rounded,
                label: 'Download from Cloud Library',
                active: false,
                accent: accent,
                pillBg: isDark
                    ? accent.withAlpha(28)
                    : accent.withAlpha(22),
                pillBorder: accent.withAlpha(isDark ? 118 : 98),
                fg: fg,
                isDark: isDark,
                shadows: shadows,
                onTap: () {
                  HapticFeedback.selectionClick();
                  unawaited(
                    VinylR2VideoLibrarySheet.show(
                      context,
                      accent: accent,
                    ),
                  );
                },
              ),

              if (cfg.hasMedia) ...[
                const SizedBox(height: 9),
                Container(
                  key: const Key('vinyl_custom_media_active_pill'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: accent.withAlpha(isDark ? 112 : 100),
                      width: 0.6,
                    ),
                  ),
                  child: Row(
                    children: [
                      _MediaThumbPreview(
                        path: cfg.mediaPath,
                        kind: cfg.mediaKind,
                        revision: cfg.revision,
                        accent: accent,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              cfg.mediaName.isNotEmpty
                                  ? cfg.mediaName
                                  : 'Custom ${cfg.mediaKind.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                fontFamily: _kFontFamily,
                                fontSize: 11.8,
                                fontWeight: FontWeight.w600,
                                color: fg,
                                shadows: shadows,
                              ),
                            ),
                            Text(
                              'Outer ring only, center cover preserved',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.labelSmall?.copyWith(
                                fontFamily: _kFontFamily,
                                fontSize: 10.0,
                                color: muted,
                                shadows: shadows,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        key: const Key('vinyl_custom_media_clear_button'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          unawaited(settingsCtrl.clearVinylDeckCustomMedia());
                        },
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? Colors.white.withAlpha(24)
                                : Colors.black.withAlpha(12),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                // Spin with platter vs Upright fixed toggle + Groove Blend slider
                Row(
                  children: [
                    GestureDetector(
                      key: const Key('vinyl_custom_media_spin_toggle'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(
                          settingsCtrl.setVinylDeckCustomMediaSpins(
                            !cfg.mediaSpins,
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: cfg.mediaSpins
                              ? accent.withAlpha(isDark ? 42 : 28)
                              : pillBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: cfg.mediaSpins
                                ? accent.withAlpha(140)
                                : pillBorder,
                            width: 0.6,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              cfg.mediaSpins
                                  ? Icons.rotate_right_rounded
                                  : Icons.lock_outline_rounded,
                              size: 13.5,
                              color: cfg.mediaSpins
                                  ? (isDark ? accent : fg)
                                  : muted,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              cfg.mediaSpins ? 'Spins' : 'Fixed',
                              style: context.text.labelSmall?.copyWith(
                                fontFamily: _kFontFamily,
                                fontSize: 10.6,
                                fontWeight: FontWeight.w600,
                                color: fg,
                                shadows: shadows,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3.2,
                          activeTrackColor: isDark ? accent : fg,
                          inactiveTrackColor: isDark
                              ? Colors.white.withAlpha(36)
                              : Colors.black.withAlpha(24),
                          thumbColor: Colors.white,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6.5,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                        ),
                        child: Slider(
                          key: const Key('vinyl_custom_media_opacity_slider'),
                          value: cfg.mediaOpacity.clamp(0.35, 1.0),
                          min: 0.35,
                          max: 1.0,
                          onChanged: (v) {
                            unawaited(
                              settingsCtrl.setVinylDeckCustomMediaOpacity(v),
                            );
                          },
                        ),
                      ),
                    ),
                    Text(
                      '${(cfg.mediaOpacity * 100).round()}%',
                      style: SkiftTheme.mono(
                        color: muted,
                        size: 9.6,
                        weight: FontWeight.w700,
                      ).copyWith(shadows: shadows),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Centered floating frosted-glass **Vinyl Studio** modal matching the Audio
/// Output modal style, containing Vinyl Spin Speed, Tonearm Design, Vinyl Disc
/// Design pressings, and Outer Vinyl Background controls with a bottom Done bar.
class VinylDesignStudioSheet extends ConsumerWidget {
  const VinylDesignStudioSheet({
    required this.accent,
    super.key,
  });

  final Color accent;

  static Future<void> show(BuildContext context, {required Color accent}) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss Vinyl Studio',
      barrierColor: Colors.black.withAlpha(22),
      transitionDuration: MinxM3ePlayerMotion.glassDuration,
      pageBuilder: (_, __, ___) {
        return SafeArea(
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              child: Material(
                type: MaterialType.transparency,
                child: VinylDesignStudioSheet(accent: accent),
              ),
            ),
          ),
        );
      },
      transitionBuilder: MinxM3ePlayerMotion.glassDialogTransition,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    final effectiveAccent = isDark ? _kChampagne : accent;

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = screenSize.height - safePad.top - safePad.bottom;
    final modalWidth = math.min(400.0, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      320.0,
      math.min(math.min(usableH * 0.84, 650.0), usableH - 40.0),
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          key: const Key('vinyl_design_studio_modal'),
          width: modalWidth,
          decoration: BoxDecoration(
            borderRadius: modalRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 96 : 26),
                blurRadius: 34,
                spreadRadius: -2,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: modalRadius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: modalRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? [
                            const Color(0xFF222832).withAlpha(132),
                            const Color(0xFF151922).withAlpha(150),
                          ]
                        : [
                            Colors.white.withAlpha(176),
                            const Color(0xFFF5F6FA).withAlpha(192),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(42)
                        : Colors.black.withAlpha(18),
                    width: 0.75,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        physics: SkiftScrollPhysics.sheet,
                        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Clean optically centered header matching Audio Output modal
                            SizedBox(
                              width: double.infinity,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Vinyl Studio',
                                    textAlign: TextAlign.center,
                                    style: context.text.titleLarge?.copyWith(
                                      fontFamily: _kFontFamily,
                                      color: fg,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 18.5,
                                      letterSpacing: -0.25,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Speed, tonearm, pressings & outer vinyl',
                                    textAlign: TextAlign.center,
                                    style: context.text.bodySmall?.copyWith(
                                      fontFamily: _kFontFamily,
                                      color: muted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            VinylDesignStudioControls(
                              accent: effectiveAccent,
                              onLiquidGlass: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Seamless edge-to-edge Done footer bar (matching Audio Output modal)
                    Divider(
                      height: 0.65,
                      thickness: 0.65,
                      color: hairline,
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: const Key('vinyl_design_studio_done_button'),
                        splashColor: fg.withAlpha(20),
                        highlightColor: fg.withAlpha(12),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).pop();
                        },
                        child: SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: Center(
                            child: Text(
                              'Done',
                              style: context.text.titleMedium?.copyWith(
                                fontFamily: _kFontFamily,
                                color: fg,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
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
          ),
        ),
      ),
    );
  }
}

class _StudioSpeedPill extends StatelessWidget {
  const _StudioSpeedPill({
    required this.speed,
    required this.isSelected,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.pillBg,
    required this.pillBorder,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final VinylDeckSpeed speed;
  final bool isSelected;
  final Color accent;
  final Color fg;
  final Color muted;
  final Color pillBg;
  final Color pillBorder;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${speed.caption} ${speed.rpmLabel}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 7.5),
          decoration: BoxDecoration(
            color: isSelected
                ? accent.withAlpha(isDark ? 42 : 28)
                : pillBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? accent.withAlpha(isDark ? 195 : 175)
                  : pillBorder,
              width: isSelected ? 1.15 : 0.75,
            ),
          ),
          child: Center(
            child: Text(
              speed.shortLabel,
              maxLines: 1,
              style: SkiftTheme.mono(
                color: isSelected ? fg : muted,
                size: 11,
                weight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioTonearmPill extends StatelessWidget {
  const _StudioTonearmPill({
    required this.style,
    required this.isSelected,
    required this.accent,
    required this.fg,
    required this.muted,
    required this.pillBg,
    required this.pillBorder,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final VinylTonearmStyle style;
  final bool isSelected;
  final Color accent;
  final Color fg;
  final Color muted;
  final Color pillBg;
  final Color pillBorder;
  final bool isDark;
  final VoidCallback onTap;

  List<Color> get _swatchColors => switch (style) {
        VinylTonearmStyle.brushedS => const [
            Color(0xFFE6EAF4),
            Color(0xFF7B808E),
          ],
        VinylTonearmStyle.carbonStraight => const [
            Color(0xFF2B2D33),
            Color(0xFFD6A84E),
          ],
        VinylTonearmStyle.champagneStudio => const [
            Color(0xFFF3D58D),
            Color(0xFF9C7228),
          ],
      };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${style.label} ${style.caption}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 7.5, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? accent.withAlpha(isDark ? 42 : 28)
                : pillBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? accent.withAlpha(isDark ? 195 : 175)
                  : pillBorder,
              width: isSelected ? 1.15 : 0.75,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: _swatchColors,
                  ),
                  border: Border.all(
                    color: Colors.white.withAlpha(90),
                    width: 0.7,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  style.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: _kFontFamily,
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected ? fg : muted,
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

class _VinylDesignSwatchTile extends StatelessWidget {
  const _VinylDesignSwatchTile({
    required this.design,
    required this.selected,
    required this.accent,
    required this.cardBg,
    required this.cardBorder,
    required this.fg,
    required this.muted,
    required this.isDark,
    required this.onTap,
    this.shadows,
    super.key,
  });

  final VinylDiscDesign design;
  final bool selected;
  final Color accent;
  final Color cardBg;
  final Color cardBorder;
  final Color fg;
  final Color muted;
  final bool isDark;
  final List<Shadow>? shadows;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 9.5, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? accent.withAlpha(46) : accent.withAlpha(28))
                : cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? accent.withAlpha(isDark ? 185 : 165)
                  : cardBorder,
              width: selected ? 0.95 : 0.55,
            ),
          ),
          child: Row(
            children: [
              VinylDesignSwatchDisc(
                design: design,
                accent: accent,
                size: 32,
              ),
              const SizedBox(width: 8.5),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      design.shortLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        fontFamily: _kFontFamily,
                        fontSize: 12.2,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: fg,
                        shadows: shadows,
                      ),
                    ),
                    Text(
                      design.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall?.copyWith(
                        fontFamily: _kFontFamily,
                        fontSize: 9.8,
                        color: selected ? (isDark ? accent : fg) : muted,
                        shadows: shadows,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: isDark ? accent : fg,
                  shadows: shadows,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MediaActionButton extends StatelessWidget {
  const _MediaActionButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.accent,
    required this.pillBg,
    required this.pillBorder,
    required this.fg,
    required this.isDark,
    required this.onTap,
    this.shadows,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color accent;
  final Color pillBg;
  final Color pillBorder;
  final Color fg;
  final bool isDark;
  final List<Shadow>? shadows;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8.5),
          decoration: BoxDecoration(
            color: active
                ? (isDark ? accent.withAlpha(42) : accent.withAlpha(26))
                : pillBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: active ? accent.withAlpha(150) : pillBorder,
              width: active ? 0.85 : 0.55,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15.5,
                color: active ? (isDark ? accent : fg) : fg,
                shadows: shadows,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontFamily: _kFontFamily,
                    fontSize: 11.6,
                    fontWeight: FontWeight.w600,
                    color: fg,
                    shadows: shadows,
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

class _MediaThumbPreview extends StatelessWidget {
  const _MediaThumbPreview({
    required this.path,
    required this.kind,
    required this.revision,
    required this.accent,
  });

  final String path;
  final VinylCustomMediaKind kind;
  final int revision;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    if (kind == VinylCustomMediaKind.image && !kIsWeb && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: Image.file(
            file,
            key: ValueKey<String>('vinyl_thumb_${path}_$revision'),
            width: 30,
            height: 30,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _fallbackIcon(),
          ),
        );
      }
    }
    return _fallbackIcon();
  }

  Widget _fallbackIcon() {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: accent.withAlpha(38),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(
        kind == VinylCustomMediaKind.video
            ? Icons.movie_rounded
            : Icons.image_rounded,
        size: 16,
        color: accent,
      ),
    );
  }
}

/// Centered floating Apple/iOS Liquid Glass browser for downloading outer-vinyl
/// video loops directly from Cloudflare R2 (`vinyl-videos.larrbi.app`).
class VinylR2VideoLibrarySheet extends ConsumerStatefulWidget {
  const VinylR2VideoLibrarySheet({
    required this.accent,
    super.key,
  });

  final Color accent;

  static Future<void> show(BuildContext context, {required Color accent}) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss Cloud Vinyl Video Library',
      barrierColor: Colors.black.withAlpha(22),
      transitionDuration: MinxM3ePlayerMotion.glassDuration,
      pageBuilder: (_, __, ___) {
        return SafeArea(
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              child: Material(
                type: MaterialType.transparency,
                child: VinylR2VideoLibrarySheet(accent: accent),
              ),
            ),
          ),
        );
      },
      transitionBuilder: MinxM3ePlayerMotion.glassDialogTransition,
    );
  }

  @override
  ConsumerState<VinylR2VideoLibrarySheet> createState() =>
      _VinylR2VideoLibrarySheetState();
}

class _VinylR2VideoLibrarySheetState
    extends ConsumerState<VinylR2VideoLibrarySheet> {
  final TextEditingController _directKeyController = TextEditingController();

  bool _loading = true;
  String? _errorMessage;
  List<VinylR2VideoItem> _remoteItems = const <VinylR2VideoItem>[];
  Map<String, File> _downloadedByName = const <String, File>{};
  List<VinylR2LocalVideo> _localVideos = const <VinylR2LocalVideo>[];
  String _selectedCategory = 'All';

  final Map<String, double> _downloadProgress = <String, double>{};
  final Map<String, CancelToken> _cancelTokens = <String, CancelToken>{};
  bool _directDownloading = false;
  double _directProgress = 0.0;
  String? _directFeedback;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshAll());
  }

  @override
  void dispose() {
    for (final token in _cancelTokens.values) {
      if (!token.isCancelled) token.cancel('Modal closed');
    }
    _cancelTokens.clear();
    _directKeyController.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    final service = ref.read(vinylR2VideoCatalogProvider);
    final results = await Future.wait<dynamic>([
      service.fetchCatalog(),
      service.listDownloadedFilesByName(),
      service.listDownloadedVideos(),
    ]);
    if (!mounted) return;
    final catalog = results[0] as VinylR2CatalogResult;
    final downloadedMap = results[1] as Map<String, File>;
    final locals = results[2] as List<VinylR2LocalVideo>;
    setState(() {
      _loading = false;
      _remoteItems = catalog.items;
      _errorMessage = catalog.errorMessage;
      _downloadedByName = downloadedMap;
      _localVideos = locals;
    });
  }

  Future<void> _refreshLocalOnly() async {
    final service = ref.read(vinylR2VideoCatalogProvider);
    final results = await Future.wait<dynamic>([
      service.listDownloadedFilesByName(),
      service.listDownloadedVideos(),
    ]);
    if (!mounted) return;
    setState(() {
      _downloadedByName = results[0] as Map<String, File>;
      _localVideos = results[1] as List<VinylR2LocalVideo>;
    });
  }

  Future<void> _downloadAndApply(VinylR2VideoItem item) async {
    final existing = _downloadedByName[item.safeLocalFileName];
    if (existing != null && existing.existsSync()) {
      await _applyLocalVideo(existing.path, item.title);
      return;
    }
    if (_downloadProgress.containsKey(item.key)) {
      // Tap while downloading cancels cleanly
      _cancelTokens[item.key]?.cancel('Cancelled by user');
      return;
    }

    final token = CancelToken();
    _cancelTokens[item.key] = token;
    setState(() {
      _downloadProgress[item.key] = 0.02;
      _directFeedback = null;
    });

    try {
      final service = ref.read(vinylR2VideoCatalogProvider);
      final file = await service.downloadVideo(
        item,
        cancelToken: token,
        onProgress: (p) {
          if (!mounted) return;
          setState(() => _downloadProgress[item.key] = p);
        },
      );
      if (!mounted) return;
      _cancelTokens.remove(item.key);
      setState(() => _downloadProgress.remove(item.key));
      await _refreshLocalOnly();
      await _applyLocalVideo(file.path, item.title);
    } on DioException catch (e) {
      if (!mounted) return;
      _cancelTokens.remove(item.key);
      setState(() {
        _downloadProgress.remove(item.key);
        if (!CancelToken.isCancel(e)) {
          _directFeedback = 'Download failed for ${item.title}.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      _cancelTokens.remove(item.key);
      setState(() {
        _downloadProgress.remove(item.key);
        _directFeedback = 'Download failed: $e';
      });
    }
  }

  Future<void> _handleDirectDownload() async {
    final raw = _directKeyController.text.trim();
    if (raw.isEmpty || _directDownloading) return;
    HapticFeedback.selectionClick();
    setState(() {
      _directDownloading = true;
      _directProgress = 0.05;
      _directFeedback = null;
    });

    try {
      final service = ref.read(vinylR2VideoCatalogProvider);
      final res = await service.downloadDirectKey(
        raw,
        onProgress: (p) {
          if (!mounted) return;
          setState(() => _directProgress = p);
        },
      );
      if (!mounted) return;
      _directKeyController.clear();
      setState(() {
        _directDownloading = false;
        _directProgress = 0.0;
        _directFeedback = 'Applied ${res.item.title} to outer vinyl ring';
      });
      await _refreshLocalOnly();
      await _applyLocalVideo(res.file.path, res.item.title);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _directDownloading = false;
        _directProgress = 0.0;
        _directFeedback = e is FormatException
            ? e.message
            : 'Could not download "$raw" from the video catalog';
      });
    }
  }

  Future<void> _applyLocalVideo(String filePath, String displayName) async {
    HapticFeedback.selectionClick();
    await ref.read(appSettingsProvider.notifier).setVinylDeckCustomMedia(
          path: filePath,
          kind: VinylCustomMediaKind.video,
          name: displayName,
        );
  }

  Future<void> _deleteCachedVideo(String filePath) async {
    HapticFeedback.selectionClick();
    final activePath = ref.read(appSettingsProvider).vinylDeckCustomMediaPath;
    if (activePath == filePath) {
      await ref.read(appSettingsProvider.notifier).clearVinylDeckCustomMedia();
    }
    await ref.read(vinylR2VideoCatalogProvider).deleteDownloadedVideo(filePath);
    await _refreshLocalOnly();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    final effectiveAccent = isDark ? _kChampagne : widget.accent;
    final cardBg =
        isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(9);
    final cardBorder =
        isDark ? Colors.white.withAlpha(26) : Colors.black.withAlpha(16);

    final activePath = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckCustomMediaPath),
    );

    final categories = <String>{'All'};
    for (final item in _remoteItems) {
      categories.add(item.category);
    }
    final categoryList = categories.toList();
    final effectiveCategory =
        categories.contains(_selectedCategory) ? _selectedCategory : 'All';
    final visibleRemote = effectiveCategory == 'All'
        ? _remoteItems
        : _remoteItems
            .where((item) => item.category == effectiveCategory)
            .toList();

    final remoteFileNames =
        _remoteItems.map((e) => e.safeLocalFileName).toSet();
    final offlineOnlyLocals = _localVideos
        .where((v) => !remoteFileNames.contains(v.fileName))
        .toList();

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = screenSize.height - safePad.top - safePad.bottom;
    final modalWidth = math.min(400.0, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      320.0,
      math.min(math.min(usableH * 0.84, 650.0), usableH - 40.0),
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          key: const Key('vinyl_r2_library_modal'),
          width: modalWidth,
          decoration: BoxDecoration(
            borderRadius: modalRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 96 : 26),
                blurRadius: 34,
                spreadRadius: -2,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: modalRadius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: modalRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? [
                            const Color(0xFF222832).withAlpha(132),
                            const Color(0xFF151922).withAlpha(150),
                          ]
                        : [
                            Colors.white.withAlpha(176),
                            const Color(0xFFF5F6FA).withAlpha(192),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(42)
                        : Colors.black.withAlpha(18),
                    width: 0.75,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Compact optically centered header with live counts
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                      child: SizedBox(
                        width: double.infinity,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 34),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Cloud Vinyl Library',
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.titleLarge?.copyWith(
                                      fontFamily: _kFontFamily,
                                      color: fg,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 17.5,
                                      letterSpacing: -0.25,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    !_loading && _remoteItems.isNotEmpty
                                        ? '${_remoteItems.length} video loops · ${_downloadedByName.length} saved'
                                        : 'Outer vinyl video loops',
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      fontFamily: _kFontFamily,
                                      color: muted,
                                      fontSize: 11.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(
                              right: 0,
                              child: MinxM3eSpringTap(
                                key: const Key('vinyl_r2_refresh_button'),
                                semanticLabel: 'Refresh cloud videos',
                                pressedScale: 0.90,
                                onTap: _loading
                                    ? null
                                    : () => unawaited(_refreshAll()),
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: cardBg,
                                    border: Border.all(
                                      color: hairline,
                                      width: 0.7,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.refresh_rounded,
                                    size: 15,
                                    color: muted,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Sleek compact category pills
                    if (categoryList.length > 2) ...[
                      SizedBox(
                        height: 28,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: categoryList.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 5),
                          itemBuilder: (context, idx) {
                            final cat = categoryList[idx];
                            final selected = cat == effectiveCategory;
                            return GestureDetector(
                              key: Key('vinyl_r2_cat_${cat.toLowerCase()}'),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _selectedCategory = cat);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10.5,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? effectiveAccent
                                          .withAlpha(isDark ? 44 : 30)
                                      : cardBg,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: selected
                                        ? effectiveAccent
                                            .withAlpha(isDark ? 185 : 165)
                                        : cardBorder,
                                    width: selected ? 0.95 : 0.65,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    cat,
                                    style: context.text.labelSmall?.copyWith(
                                      fontFamily: _kFontFamily,
                                      fontSize: 11.0,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: selected ? fg : muted,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Scrollable grouped inset video catalog
                    Flexible(
                      child: SingleChildScrollView(
                        physics: SkiftScrollPhysics.sheet,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_loading)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 26),
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.0,
                                          color: effectiveAccent,
                                        ),
                                      ),
                                      const SizedBox(height: 9),
                                      Text(
                                        'Loading cloud video catalog...',
                                        style: context.text.bodySmall?.copyWith(
                                          fontFamily: _kFontFamily,
                                          color: muted,
                                          fontSize: 11.6,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else ...[
                              if (_errorMessage != null && _remoteItems.isEmpty)
                                Container(
                                  key: const Key('vinyl_r2_status_banner'),
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(11),
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: cardBorder,
                                      width: 0.65,
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.cloud_off_rounded,
                                        size: 16,
                                        color: effectiveAccent,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _errorMessage!,
                                          style:
                                              context.text.bodySmall?.copyWith(
                                            fontFamily: _kFontFamily,
                                            fontSize: 11.2,
                                            color: muted,
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                              if (visibleRemote.isEmpty &&
                                  _errorMessage == null)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: cardBorder,
                                      width: 0.65,
                                    ),
                                  ),
                                  child: Text(
                                    'No videos listed yet. Upload .mp4 loops to R2 or download by filename below.',
                                    style: context.text.bodySmall?.copyWith(
                                      fontFamily: _kFontFamily,
                                      fontSize: 11.2,
                                      color: muted,
                                    ),
                                  ),
                                ),

                              if (visibleRemote.isNotEmpty)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: cardBg,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: cardBorder,
                                        width: 0.65,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (var i = 0;
                                            i < visibleRemote.length;
                                            i++) ...[
                                          _R2VideoRow(
                                            key: Key(
                                              'vinyl_r2_item_${visibleRemote[i].id}',
                                            ),
                                            title: visibleRemote[i].title,
                                            subtitle: visibleRemote[i]
                                                    .formattedSize
                                                    .isNotEmpty
                                                ? '${visibleRemote[i].category} · ${visibleRemote[i].formattedSize}'
                                                : visibleRemote[i].category,
                                            thumbnailUrl:
                                                visibleRemote[i].thumbnailUrl,
                                            progress: _downloadProgress[
                                                visibleRemote[i].key],
                                            isDownloaded:
                                                _downloadedByName.containsKey(
                                              visibleRemote[i]
                                                  .safeLocalFileName,
                                            ),
                                            isActive: _downloadedByName[
                                                        visibleRemote[i]
                                                            .safeLocalFileName]
                                                    ?.path ==
                                                activePath,
                                            accent: effectiveAccent,
                                            cardBorder: cardBorder,
                                            fg: fg,
                                            muted: muted,
                                            isDark: isDark,
                                            onPrimaryTap: () => unawaited(
                                              _downloadAndApply(
                                                visibleRemote[i],
                                              ),
                                            ),
                                            onDeleteTap:
                                                _downloadedByName.containsKey(
                                              visibleRemote[i]
                                                  .safeLocalFileName,
                                            )
                                                    ? () => unawaited(
                                                          _deleteCachedVideo(
                                                            _downloadedByName[
                                                                    visibleRemote[
                                                                            i]
                                                                        .safeLocalFileName]!
                                                                .path,
                                                          ),
                                                        )
                                                    : null,
                                          ),
                                          if (i < visibleRemote.length - 1)
                                            Divider(
                                              height: 0.6,
                                              thickness: 0.6,
                                              indent: 56,
                                              endIndent: 10,
                                              color: hairline,
                                            ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),

                              if (offlineOnlyLocals.isNotEmpty) ...[
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(4, 10, 4, 5),
                                  child: Text(
                                    'SAVED ON DEVICE',
                                    style: SkiftTheme.mono(
                                      color: muted,
                                      size: 9.2,
                                      weight: FontWeight.w700,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                ),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: cardBg,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: cardBorder,
                                        width: 0.65,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (var i = 0;
                                            i < offlineOnlyLocals.length;
                                            i++) ...[
                                          _R2VideoRow(
                                            key: Key(
                                              'vinyl_r2_local_${offlineOnlyLocals[i].fileName}',
                                            ),
                                            title:
                                                offlineOnlyLocals[i].displayName,
                                            subtitle:
                                                'Offline · ${offlineOnlyLocals[i].formattedSize}',
                                            thumbnailUrl: null,
                                            progress: null,
                                            isDownloaded: true,
                                            isActive: offlineOnlyLocals[i]
                                                    .filePath ==
                                                activePath,
                                            accent: effectiveAccent,
                                            cardBorder: cardBorder,
                                            fg: fg,
                                            muted: muted,
                                            isDark: isDark,
                                            onPrimaryTap: () => unawaited(
                                              _applyLocalVideo(
                                                offlineOnlyLocals[i].filePath,
                                                offlineOnlyLocals[i]
                                                    .displayName,
                                              ),
                                            ),
                                            onDeleteTap: () => unawaited(
                                              _deleteCachedVideo(
                                                offlineOnlyLocals[i].filePath,
                                              ),
                                            ),
                                          ),
                                          if (i < offlineOnlyLocals.length - 1)
                                            Divider(
                                              height: 0.6,
                                              thickness: 0.6,
                                              indent: 56,
                                              endIndent: 10,
                                              color: hairline,
                                            ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),

                    // Compact direct filename download bar
                    Divider(
                      height: 0.65,
                      thickness: 0.65,
                      color: hairline,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            constraints: const BoxConstraints(minHeight: 46),
                            padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: cardBorder, width: 0.75),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.link_rounded,
                                  size: 18,
                                  color: muted,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: TextField(
                                    key: const Key('vinyl_r2_direct_key_input'),
                                    controller: _directKeyController,
                                    enabled: !_directDownloading,
                                    style: context.text.bodyMedium?.copyWith(
                                      fontFamily: _kFontFamily,
                                      fontSize: 13.5,
                                      color: fg,
                                    ),
                                    decoration: InputDecoration(
                                      filled: false,
                                      fillColor: Colors.transparent,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      disabledBorder: InputBorder.none,
                                      hintText: 'Direct file (e.g. sakura.mp4)',
                                      hintStyle:
                                          context.text.bodyMedium?.copyWith(
                                        fontFamily: _kFontFamily,
                                        fontSize: 13.0,
                                        color: muted.withAlpha(160),
                                      ),
                                    ),
                                    onSubmitted: (_) =>
                                        unawaited(_handleDirectDownload()),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  key: const Key(
                                    'vinyl_r2_direct_download_btn',
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _directDownloading
                                      ? null
                                      : () =>
                                          unawaited(_handleDirectDownload()),
                                  child: SizedBox(
                                    width: 34,
                                    height: 34,
                                    child: Center(
                                      child: _directDownloading
                                          ? SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                value: _directProgress > 0
                                                    ? _directProgress
                                                    : null,
                                                strokeWidth: 2.0,
                                                color: fg,
                                              ),
                                            )
                                          : ClassicSettingsIcons.build(
                                              ClassicSettingsIcons
                                                  .downloadCircle,
                                              context: context,
                                              size: 21,
                                              color: fg,
                                            ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_directFeedback != null) ...[
                            const SizedBox(height: 5),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2),
                              child: Text(
                                _directFeedback!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.labelSmall?.copyWith(
                                  fontFamily: _kFontFamily,
                                  fontSize: 10.4,
                                  color: effectiveAccent,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Seamless edge-to-edge Done footer bar
                    Divider(
                      height: 0.65,
                      thickness: 0.65,
                      color: hairline,
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: const Key('vinyl_r2_done_button'),
                        splashColor: fg.withAlpha(20),
                        highlightColor: fg.withAlpha(12),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).pop();
                        },
                        child: SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: Center(
                            child: Text(
                              'Done',
                              style: context.text.titleMedium?.copyWith(
                                fontFamily: _kFontFamily,
                                color: fg,
                                fontSize: 16.0,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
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
          ),
        ),
      ),
    );
  }
}

class _R2VideoRow extends StatelessWidget {
  const _R2VideoRow({
    required this.title,
    required this.subtitle,
    required this.thumbnailUrl,
    required this.progress,
    required this.isDownloaded,
    required this.isActive,
    required this.accent,
    required this.cardBorder,
    required this.fg,
    required this.muted,
    required this.isDark,
    required this.onPrimaryTap,
    this.onDeleteTap,
    super.key,
  });

  final String title;
  final String subtitle;
  final String? thumbnailUrl;
  final double? progress;
  final bool isDownloaded;
  final bool isActive;
  final Color accent;
  final Color cardBorder;
  final Color fg;
  final Color muted;
  final bool isDark;
  final VoidCallback onPrimaryTap;
  final VoidCallback? onDeleteTap;

  @override
  Widget build(BuildContext context) {
    final isDownloading = progress != null;
    final activeColor =
        isDark ? const Color(0xFF7BE4A8) : const Color(0xFF15803D);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: isDownloading ? null : onPrimaryTap,
        splashColor: fg.withAlpha(16),
        highlightColor: fg.withAlpha(10),
        child: ColoredBox(
          color: isActive
              ? activeColor.withAlpha(isDark ? 20 : 14)
              : Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                // Compact vinyl loop thumbnail
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: isActive
                          ? activeColor.withAlpha(185)
                          : cardBorder,
                      width: isActive ? 1.2 : 0.65,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8.2),
                    child: thumbnailUrl != null && thumbnailUrl!.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: thumbnailUrl!,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => _iconBox(),
                            placeholder: (_, __) => _iconBox(),
                          )
                        : _iconBox(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          fontFamily: _kFontFamily,
                          fontSize: 12.6,
                          fontWeight: FontWeight.w600,
                          color: isActive ? activeColor : fg,
                        ),
                      ),
                      const SizedBox(height: 1.5),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelSmall?.copyWith(
                          fontFamily: _kFontFamily,
                          fontSize: 10.4,
                          color: muted,
                        ),
                      ),
                      if (isDownloading) ...[
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: progress!.clamp(0.05, 1.0),
                            minHeight: 2.5,
                            backgroundColor: isDark
                                ? Colors.white.withAlpha(20)
                                : Colors.black.withAlpha(14),
                            valueColor: AlwaysStoppedAnimation<Color>(accent),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (onDeleteTap != null && !isDownloading) ...[
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onDeleteTap,
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: Center(
                        child: Icon(
                          Icons.delete_outline_rounded,
                          size: 15.5,
                          color: muted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                if (isDownloading)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedDownloadingIcon(
                        progress: progress,
                        color: accent,
                        size: 20,
                        strokeWidth: 2.0,
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${(progress! * 100).round()}%',
                          textAlign: TextAlign.right,
                          style: SkiftTheme.mono(
                            color: fg,
                            size: 10.2,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (!isDownloaded && !isActive)
                  Semantics(
                    button: true,
                    label: 'Download',
                    child: Padding(
                      key: const Key('vinyl_r2_download_icon'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClassicSettingsIcons.build(
                            ClassicSettingsIcons.downloadCircle,
                            context: context,
                            size: 18,
                            color: fg,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Get',
                            style: TextStyle(
                              fontFamily: _kFontFamily,
                              fontSize: 12.0,
                              fontWeight: FontWeight.w600,
                              color: fg,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9.5,
                      vertical: 4.5,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? activeColor.withAlpha(isDark ? 34 : 24)
                          : (isDark
                              ? Colors.white.withAlpha(18)
                              : Colors.black.withAlpha(10)),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: isActive
                            ? activeColor.withAlpha(145)
                            : cardBorder,
                        width: 0.65,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isActive
                              ? Icons.check_rounded
                              : Icons.play_arrow_rounded,
                          size: 13.5,
                          color: isActive ? activeColor : fg,
                        ),
                        const SizedBox(width: 3.5),
                        Text(
                          isActive ? 'Active' : 'Apply',
                          style: context.text.labelSmall?.copyWith(
                            fontFamily: _kFontFamily,
                            fontSize: 10.8,
                            fontWeight: FontWeight.w600,
                            color: isActive ? activeColor : fg,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconBox() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withAlpha(isDark ? 44 : 32),
            accent.withAlpha(isDark ? 16 : 12),
          ],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.album_rounded,
          size: 17,
          color: isDark ? accent : fg.withAlpha(185),
        ),
      ),
    );
  }
}
