import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/player_appearance.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../core/video/skift_video_controller.dart';
import '../../../shared/widgets/appearance_controls.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../deck/widgets/sound_lab_minimal_widgets.dart';
import '../../boombox/boombox_mode.dart';
import 'appearance_border_geometry.dart';
import 'video_stage.dart';
import 'vinyl_disc_designs_painter.dart';
import 'vinyl_player_svg_icons.dart';

part 'player_appearance_settings.dart';

/// Compact selector for the Now Playing sheet.
class MusicPlayerAppearanceSelector extends ConsumerWidget {
  const MusicPlayerAppearanceSelector({
    this.onSelected,
    this.showInPlayerControls = false,
    super.key,
  });

  final ValueChanged<MusicPlayerAppearance>? onSelected;
  final bool showInPlayerControls;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selected = ref.watch(
      appSettingsProvider.select((s) => s.playerAppearance),
    );
    final adaptiveColor = ref.watch(
      appSettingsProvider.select((s) => s.effectivePlayerAdaptiveColor),
    );
    final classicShowNcsVisualizer = ref.watch(
      appSettingsProvider.select((s) => s.classicShowNcsVisualizer),
    );
    final classicPlayerStyle = ref.watch(
      appSettingsProvider.select((s) => s.classicPlayerStyle),
    );
    final vinylFullCover = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckFullCover),
    );
    final vinylAtmosphereFx = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckAtmosphereFx),
    );
    final vinylBgStyle = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckBackgroundStyle),
    );
    final vinylFlashingLyrics = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckFlashingLyrics),
    );
    final vinylReduceGlow = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckReduceGlow),
    );
    final vinylShowVisualizer = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckShowVisualizer),
    );
    final vinylSpeed = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckSpeed),
    );
    final vinylDiscDesign = ref.watch(
      appSettingsProvider.select((s) => s.vinylDeckDiscDesign),
    );
    final lumaShape = ref.watch(
      appSettingsProvider.select((s) => s.lumaAuraShape),
    );
    final lumaPolarity = ref.watch(
      appSettingsProvider.select((s) => s.lumaAuraPolarity),
    );
    final lumaVinylOnly = ref.watch(
      appSettingsProvider.select((s) => s.lumaVinylOnly),
    );
    final horizonFlashStyle = ref.watch(
      appSettingsProvider.select((s) => s.horizonFlashLyricsStyle),
    );
    final horizonCoverTransition = ref.watch(
      appSettingsProvider.select((s) => s.horizonCoverTransitionStyle),
    );
    final horizonShowCoverStamp = ref.watch(
      appSettingsProvider.select((s) => s.horizonShowCoverStamp),
    );
    final cardStackGlassStyle = ref.watch(
      appSettingsProvider.select((s) => s.cardStackGlassStyle),
    );
    final cardStackCoverAnim = ref.watch(
      appSettingsProvider.select((s) => s.cardStackCoverAnimation),
    );
    final cardStackShowPalettePicker = ref.watch(
      appSettingsProvider.select((s) => s.cardStackShowPalettePicker),
    );
    final cardStackShowSignalCapsule = ref.watch(
      appSettingsProvider.select((s) => s.cardStackShowSignalCapsule),
    );
    final minimalScheme = ref.watch(
      appSettingsProvider.select((s) => s.minimalColorScheme),
    );
    final isMinimal = tokens.isMinimal || minimalScheme;
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    const options = MusicPlayerAppearance.values;
    final ringColor = isDark
        ? (isMinimal ? tokens.ink : tokens.accent)
        : const Color(0xFF34312C);
    const lightSelectedBg = Color(0xFF34312C);
    const lightSelectedFg = Color(0xFFF8F6F3);
    const lightUnselectedBg = SoundLabMinimalPalette.lightCard;
    const lightUnselectedBorder = SoundLabMinimalPalette.lightHairline;
    const lightUnselectedFg = SoundLabMinimalPalette.lightMuted;

    Widget buildTile(MusicPlayerAppearance option) {
      return _AppearancePreviewTile(
        key: Key('player_appearance_option_${option.id}'),
        appearance: option,
        isSelected: option == selected,
        vinylFullCover: vinylFullCover,
        vinylReduceGlow: vinylReduceGlow,
        vinylBgStyle: vinylBgStyle,
        vinylDiscDesign: vinylDiscDesign,
        lumaDaylightSplit: lumaPolarity == LumaAuraPolarity.daylightSplit,
        previewAspectRatio: 0.72,
        ringColor: ringColor,
        animateBorder: !reduceMotion,
        onTap: () {
          JiggFeedback.playTap(ref);
          unawaited(
            ref.read(appSettingsProvider.notifier).setPlayerAppearance(option),
          );
          onSelected?.call(option);
        },
      );
    }

    Widget buildContent(double maxWidth) {
      final tileGap = maxWidth < 400 ? 6.0 : 8.0;
      const minTileWidth = 64.0;
      final fitWidth =
          (maxWidth - tileGap * (options.length - 1)) / options.length;
      final needsScroll = fitWidth < minTileWidth;
      final tileWidth = needsScroll ? minTileWidth : fitWidth;

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (needsScroll)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (var i = 0; i < options.length; i++) ...[
                    if (i > 0) SizedBox(width: tileGap),
                    SizedBox(width: tileWidth, child: buildTile(options[i])),
                  ],
                ],
              ),
            )
          else
            Row(
              children: [
                for (var i = 0; i < options.length; i++) ...[
                  if (i > 0) SizedBox(width: tileGap),
                  Expanded(child: buildTile(options[i])),
                ],
              ],
            ),
          const SizedBox(height: 12),
          const BoomBoxEntry(),
          if (selected == MusicPlayerAppearance.lumaAura) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('vinyl_deck_speed_selector'),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: showInPlayerControls
                    ? (isDark
                        ? tokens.surfaceHigh
                        : SoundLabMinimalPalette.lightCard)
                    : (isDark
                        ? Colors.white.withAlpha(10)
                        : SoundLabMinimalPalette.lightCard),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: showInPlayerControls
                      ? (isDark ? tokens.border : lightUnselectedBorder)
                      : (isDark
                          ? Colors.white.withAlpha(20)
                          : lightUnselectedBorder),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.speed_rounded,
                        size: 17,
                        color: ringColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Vinyl Spin Speed',
                          style: context.text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${vinylSpeed.caption} · ${vinylSpeed.rpmLabel}',
                        style: SkiftTheme.mono(
                          color: ringColor,
                          size: 11,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      for (var i = 0;
                          i < VinylDeckSpeed.values.length;
                          i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: _VinylSpeedPill(
                            key: Key(
                              'vinyl_deck_speed_${VinylDeckSpeed.values[i].id}',
                            ),
                            speed: VinylDeckSpeed.values[i],
                            isSelected: VinylDeckSpeed.values[i] == vinylSpeed,
                            ringColor: ringColor,
                            isDark: isDark,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setVinylDeckSpeed(
                                      VinylDeckSpeed.values[i],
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
          ],
          const SizedBox(height: 8),
          // Unified Adaptive Player Theme & Vinyl Deck toggles section
          Container(
            key: const Key('player_theme_toggles_section'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: showInPlayerControls
                  ? (isDark
                      ? tokens.surfaceHigh
                      : SoundLabMinimalPalette.lightCard)
                  : (isDark
                      ? Colors.white.withAlpha(10)
                      : SoundLabMinimalPalette.lightCard),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: showInPlayerControls
                    ? (isDark ? tokens.border : lightUnselectedBorder)
                    : (isDark
                        ? Colors.white.withAlpha(20)
                        : lightUnselectedBorder),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  key: const Key('appearance_adaptive_player_theme_toggle'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    unawaited(
                      ref
                          .read(appSettingsProvider.notifier)
                          .setPlayerAdaptiveColor(!adaptiveColor),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.5),
                    child: Row(
                      children: [
                        Icon(
                          adaptiveColor
                              ? Icons.palette_rounded
                              : Icons.palette_outlined,
                          size: 19,
                          color: adaptiveColor ? ringColor : tokens.inkMuted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Adaptive Player Theme',
                                style: context.text.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                (selected == MusicPlayerAppearance.classic &&
                                        classicPlayerStyle ==
                                            ClassicPlayerStyle.mixify)
                                    ? (adaptiveColor
                                        ? 'Calm cover-matched button colors'
                                        : 'Default crisp white controls')
                                    : (adaptiveColor
                                        ? 'Adapts glow & backdrop to track cover color'
                                        : 'Matches app UI theme'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: tokens.inkMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        SkiftLuxurySwitch(
                          value: adaptiveColor,
                          semanticsLabel: 'Adaptive Player Theme',
                          onChanged: (next) {
                            HapticFeedback.selectionClick();
                            unawaited(
                              ref
                                  .read(appSettingsProvider.notifier)
                                  .setPlayerAdaptiveColor(next),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                if (selected == MusicPlayerAppearance.classic &&
                    classicPlayerStyle == ClassicPlayerStyle.defaultStyle) ...[
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  GestureDetector(
                    key: const Key('classic_show_ncs_visualizer_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref
                            .read(appSettingsProvider.notifier)
                            .setClassicShowNcsVisualizer(
                              !classicShowNcsVisualizer,
                            ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.5),
                      child: Row(
                        children: [
                          Icon(
                            Icons.blur_circular_rounded,
                            size: 19,
                            color: classicShowNcsVisualizer
                                ? ringColor
                                : tokens.inkMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'NCS Visualizer',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  classicShowNcsVisualizer
                                      ? 'Show NCS Visualizer button in Classic (Default)'
                                      : 'NCS Visualizer button hidden in Classic (Default)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          SkiftLuxurySwitch(
                            value: classicShowNcsVisualizer,
                            semanticsLabel: 'NCS Visualizer',
                            onChanged: (next) {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setClassicShowNcsVisualizer(next),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (selected == MusicPlayerAppearance.classic &&
                    classicPlayerStyle == ClassicPlayerStyle.mixify) ...[
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                    const _MixifyMediaChoice(),
                ],
                if (selected == MusicPlayerAppearance.vinylDeck ||
                    selected == MusicPlayerAppearance.lumaAura) ...[
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  GestureDetector(
                    key: const Key('vinyl_deck_full_cover_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref
                            .read(appSettingsProvider.notifier)
                            .setVinylDeckFullCover(!vinylFullCover),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.5),
                      child: Row(
                        children: [
                          Icon(
                            Icons.album_rounded,
                            size: 19,
                            color: vinylFullCover ? ringColor : tokens.inkMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Full-Fit Vinyl Cover',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  vinylFullCover
                                      ? 'Cover artwork fills the entire vinyl disc'
                                      : 'Classic black vinyl with center art label',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          SkiftLuxurySwitch(
                            value: vinylFullCover,
                            semanticsLabel: 'Full-Fit Vinyl Cover',
                            onChanged: (next) {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setVinylDeckFullCover(next),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (selected == MusicPlayerAppearance.vinylDeck) ...[
                    Divider(
                      height: 1,
                      color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                    ),
                    Padding(
                      key: const Key('vinyl_deck_bg_style_selector'),
                      padding: const EdgeInsets.symmetric(vertical: 6.5),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Icon(
                                vinylBgStyle ==
                                        VinylDeckBackgroundStyle.frostedGlass
                                    ? Icons.blur_on_rounded
                                    : (vinylBgStyle ==
                                            VinylDeckBackgroundStyle.clearGlass
                                        ? Icons.water_drop_outlined
                                        : Icons.layers_rounded),
                                size: 18,
                                color: vinylBgStyle.isGlass
                                    ? ringColor
                                    : tokens.inkMuted,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  'Deck Background',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  vinylBgStyle.caption,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.right,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (var i = 0;
                                  i < VinylDeckBackgroundStyle.values.length;
                                  i++) ...[
                                if (i > 0) const SizedBox(width: 7),
                                Expanded(
                                  child: _VinylBgStyleChip(
                                    style: VinylDeckBackgroundStyle.values[i],
                                    selected: vinylBgStyle ==
                                        VinylDeckBackgroundStyle.values[i],
                                    ringColor: ringColor,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      unawaited(
                                        ref
                                            .read(appSettingsProvider.notifier)
                                            .setVinylDeckBackgroundStyle(
                                              VinylDeckBackgroundStyle
                                                  .values[i],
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
                    Divider(
                      height: 1,
                      color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                    ),
                    GestureDetector(
                      key: const Key('vinyl_deck_atmosphere_fx_toggle'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(
                          ref
                              .read(appSettingsProvider.notifier)
                              .setVinylDeckAtmosphereFx(!vinylAtmosphereFx),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.5),
                        child: Row(
                          children: [
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: 19,
                              color: vinylAtmosphereFx
                                  ? ringColor
                                  : tokens.inkMuted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Background Motion & Particles',
                                    style: context.text.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    vinylAtmosphereFx
                                        ? 'Drifting nostalgic gradients & vintage light wisps'
                                        : 'Static darkroom backdrop with particles off',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      color: tokens.inkMuted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            SkiftLuxurySwitch(
                              value: vinylAtmosphereFx,
                              semanticsLabel: 'Background Motion & Particles',
                              onChanged: (next) {
                                HapticFeedback.selectionClick();
                                unawaited(
                                  ref
                                      .read(appSettingsProvider.notifier)
                                      .setVinylDeckAtmosphereFx(next),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                    ),
                    GestureDetector(
                      key: const Key('vinyl_deck_flashing_lyrics_toggle'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(
                          ref
                              .read(appSettingsProvider.notifier)
                              .setVinylDeckFlashingLyrics(!vinylFlashingLyrics),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.5),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lyrics_rounded,
                              size: 19,
                              color: vinylFlashingLyrics
                                  ? ringColor
                                  : tokens.inkMuted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Curved Flashing Lyrics',
                                    style: context.text.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    vinylFlashingLyrics
                                        ? 'Synced lyrics glide along the spinning vinyl rim'
                                        : 'Curved flashing lyrics hidden on the vinyl rim',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      color: tokens.inkMuted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            SkiftLuxurySwitch(
                              value: vinylFlashingLyrics,
                              semanticsLabel: 'Curved Flashing Lyrics',
                              onChanged: (next) {
                                HapticFeedback.selectionClick();
                                unawaited(
                                  ref
                                      .read(appSettingsProvider.notifier)
                                      .setVinylDeckFlashingLyrics(next),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  GestureDetector(
                    key: const Key('vinyl_deck_reduce_glow_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref
                            .read(appSettingsProvider.notifier)
                            .setVinylDeckReduceGlow(!vinylReduceGlow),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.5),
                      child: Row(
                        children: [
                          Icon(
                            Icons.brightness_low_rounded,
                            size: 19,
                            color:
                                vinylReduceGlow ? ringColor : tokens.inkMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Reduce Glow',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  vinylReduceGlow
                                      ? 'Softened rim, stylus, backdrop & control glow'
                                      : 'Full neon rim, stylus flare & ambient studio glow',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          SkiftLuxurySwitch(
                            value: vinylReduceGlow,
                            semanticsLabel: 'Reduce Glow',
                            onChanged: (next) {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setVinylDeckReduceGlow(next),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (showInPlayerControls) ...[
                    Divider(
                      height: 1,
                      color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                    ),
                    GestureDetector(
                      key: const Key('vinyl_deck_show_visualizer_toggle'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(
                          ref
                              .read(appSettingsProvider.notifier)
                              .setVinylDeckShowVisualizer(!vinylShowVisualizer),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.5),
                        child: Row(
                          children: [
                            Icon(
                              Icons.graphic_eq_rounded,
                              size: 19,
                              color: vinylShowVisualizer
                                  ? ringColor
                                  : tokens.inkMuted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Show Visualizer',
                                    style: context.text.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    vinylShowVisualizer
                                        ? 'Waveform visualizer shown above scrubber'
                                        : 'Minimal scrubber without waveform visualizer',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      color: tokens.inkMuted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            SkiftLuxurySwitch(
                              value: vinylShowVisualizer,
                              semanticsLabel: 'Show Visualizer',
                              onChanged: (next) {
                                HapticFeedback.selectionClick();
                                unawaited(
                                  ref
                                      .read(appSettingsProvider.notifier)
                                      .setVinylDeckShowVisualizer(next),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
                if (selected == MusicPlayerAppearance.horizonNoir) ...[
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  GestureDetector(
                    key: const Key('horizon_flashing_lyrics_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref
                            .read(appSettingsProvider.notifier)
                            .setVinylDeckFlashingLyrics(!vinylFlashingLyrics),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.5),
                      child: Row(
                        children: [
                          Icon(
                            Icons.lyrics_rounded,
                            size: 19,
                            color: vinylFlashingLyrics
                                ? ringColor
                                : tokens.inkMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Flash Lyrics',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  vinylFlashingLyrics
                                      ? 'Synced editorial flash lyrics animate on the paper canvas'
                                      : 'Flash lyrics hidden — editorial track note shown instead',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          SkiftLuxurySwitch(
                            value: vinylFlashingLyrics,
                            semanticsLabel: 'Flash Lyrics',
                            onChanged: (next) {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setVinylDeckFlashingLyrics(next),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (vinylFlashingLyrics) ...[
                    Divider(
                      height: 1,
                      color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                    ),
                    Padding(
                      key: const Key('horizon_flash_lyrics_style_selector'),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.bolt_rounded,
                                size: 18,
                                color: ringColor,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Flash Lyrics Style',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                horizonFlashStyle.caption,
                                style: context.text.bodySmall?.copyWith(
                                  color: tokens.inkMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Row(
                            children: [
                              for (var i = 0;
                                  i < HorizonFlashLyricsStyle.values.length;
                                  i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                Expanded(
                                  child: GestureDetector(
                                    key: Key(
                                      'horizon_flash_style_${HorizonFlashLyricsStyle.values[i].id}',
                                    ),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      unawaited(
                                        ref
                                            .read(appSettingsProvider.notifier)
                                            .setHorizonFlashLyricsStyle(
                                              HorizonFlashLyricsStyle.values[i],
                                            ),
                                      );
                                    },
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6.5,
                                        horizontal: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: HorizonFlashLyricsStyle
                                                    .values[i] ==
                                                horizonFlashStyle
                                            ? (isDark
                                                ? ringColor.withAlpha(44)
                                                : lightSelectedBg)
                                            : (isDark
                                                ? Colors.white.withAlpha(8)
                                                : lightUnselectedBg),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: HorizonFlashLyricsStyle
                                                      .values[i] ==
                                                  horizonFlashStyle
                                              ? (isDark
                                                  ? ringColor.withAlpha(190)
                                                  : lightSelectedBg)
                                              : (isDark
                                                  ? Colors.white.withAlpha(18)
                                                  : lightUnselectedBorder),
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          HorizonFlashLyricsStyle
                                              .values[i].label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.text.bodySmall?.copyWith(
                                            color: HorizonFlashLyricsStyle
                                                        .values[i] ==
                                                    horizonFlashStyle
                                                ? (isDark
                                                    ? Colors.white
                                                    : lightSelectedFg)
                                                : (isDark
                                                    ? tokens.inkMuted
                                                    : lightUnselectedFg),
                                            fontWeight: HorizonFlashLyricsStyle
                                                        .values[i] ==
                                                    horizonFlashStyle
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  Padding(
                    key: const Key('horizon_cover_transition_selector'),
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.water_drop_rounded,
                              size: 18,
                              color: ringColor,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Cover Transition',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                horizonCoverTransition.caption,
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: tokens.inkMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            for (var i = 0;
                                i < HorizonCoverTransitionStyle.values.length;
                                i++) ...[
                              if (i > 0) const SizedBox(width: 6),
                              Expanded(
                                child: GestureDetector(
                                  key: Key(
                                    'horizon_cover_transition_${HorizonCoverTransitionStyle.values[i].id}',
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    unawaited(
                                      ref
                                          .read(appSettingsProvider.notifier)
                                          .setHorizonCoverTransitionStyle(
                                            HorizonCoverTransitionStyle
                                                .values[i],
                                          ),
                                    );
                                  },
                                  child: AnimatedContainer(
                                    duration:
                                        const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6.5,
                                      horizontal: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: HorizonCoverTransitionStyle
                                                  .values[i] ==
                                              horizonCoverTransition
                                          ? (isDark
                                              ? ringColor.withAlpha(44)
                                              : lightSelectedBg)
                                          : (isDark
                                              ? Colors.white.withAlpha(8)
                                              : lightUnselectedBg),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: HorizonCoverTransitionStyle
                                                    .values[i] ==
                                                horizonCoverTransition
                                            ? (isDark
                                                ? ringColor.withAlpha(190)
                                                : lightSelectedBg)
                                            : (isDark
                                                ? Colors.white.withAlpha(18)
                                                : lightUnselectedBorder),
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        HorizonCoverTransitionStyle
                                            .values[i].label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.bodySmall?.copyWith(
                                          color: HorizonCoverTransitionStyle
                                                      .values[i] ==
                                                  horizonCoverTransition
                                              ? (isDark
                                                  ? Colors.white
                                                  : lightSelectedFg)
                                              : (isDark
                                                  ? tokens.inkMuted
                                                  : lightUnselectedFg),
                                          fontWeight:
                                              HorizonCoverTransitionStyle
                                                          .values[i] ==
                                                      horizonCoverTransition
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  Padding(
                    key: const Key('horizon_cover_stamp_selector'),
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.label_outline_rounded,
                              size: 18,
                              color: ringColor,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Cover Quality Label',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                horizonShowCoverStamp
                                    ? 'HORIZON | codec visible'
                                    : 'Hidden on artwork',
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: tokens.inkMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            for (final opt in const [
                              (show: true, label: 'Show', id: 'show'),
                              (show: false, label: 'Hide', id: 'hide'),
                            ]) ...[
                              if (!opt.show) const SizedBox(width: 6),
                              Expanded(
                                child: GestureDetector(
                                  key: Key('horizon_cover_stamp_${opt.id}'),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    unawaited(
                                      ref
                                          .read(appSettingsProvider.notifier)
                                          .setHorizonShowCoverStamp(opt.show),
                                    );
                                  },
                                  child: AnimatedContainer(
                                    duration:
                                        const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6.5,
                                      horizontal: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: horizonShowCoverStamp == opt.show
                                          ? (isDark
                                              ? ringColor.withAlpha(44)
                                              : lightSelectedBg)
                                          : (isDark
                                              ? Colors.white.withAlpha(8)
                                              : lightUnselectedBg),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color:
                                            horizonShowCoverStamp == opt.show
                                                ? (isDark
                                                    ? ringColor.withAlpha(190)
                                                    : lightSelectedBg)
                                                : (isDark
                                                    ? Colors.white.withAlpha(18)
                                                    : lightUnselectedBorder),
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        opt.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.text.bodySmall?.copyWith(
                                          color:
                                              horizonShowCoverStamp == opt.show
                                                  ? (isDark
                                                      ? Colors.white
                                                      : lightSelectedFg)
                                                  : (isDark
                                                      ? tokens.inkMuted
                                                      : lightUnselectedFg),
                                          fontWeight:
                                              horizonShowCoverStamp == opt.show
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (selected == MusicPlayerAppearance.lumaAura) ...[
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  Padding(
                    key: const Key('luma_aura_shape_selector'),
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            LumaAuraShapeIcon(
                              shape: lumaShape,
                              size: 18,
                              color: ringColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Aura Silhouette',
                                style: context.text.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              lumaShape.caption,
                              style: context.text.bodySmall?.copyWith(
                                color: tokens.inkMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            for (var i = 0;
                                i < LumaAuraShape.values.length;
                                i++) ...[
                              if (i > 0) const SizedBox(width: 6),
                              Expanded(
                                child: GestureDetector(
                                  key: Key(
                                    'luma_aura_shape_${LumaAuraShape.values[i].id}',
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    unawaited(
                                      ref
                                          .read(appSettingsProvider.notifier)
                                          .setLumaAuraShape(
                                            LumaAuraShape.values[i],
                                          ),
                                    );
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          LumaAuraShape.values[i] == lumaShape
                                              ? (isDark
                                                  ? ringColor.withAlpha(44)
                                                  : lightSelectedBg)
                                              : (isDark
                                                  ? Colors.white.withAlpha(8)
                                                  : lightUnselectedBg),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color:
                                            LumaAuraShape.values[i] == lumaShape
                                                ? (isDark
                                                    ? ringColor
                                                    : lightSelectedBg)
                                                : (isDark
                                                    ? tokens.border
                                                    : lightUnselectedBorder),
                                        width: 1.0,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        LumaAuraShapeIcon(
                                          shape: LumaAuraShape.values[i],
                                          size: 12.5,
                                          color: LumaAuraShape.values[i] ==
                                                  lumaShape
                                              ? (isDark
                                                  ? ringColor
                                                  : lightSelectedFg)
                                              : (isDark
                                                  ? tokens.inkMuted
                                                  : lightUnselectedFg),
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            LumaAuraShape.values[i].label,
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.text.labelSmall
                                                ?.copyWith(
                                              fontWeight:
                                                  LumaAuraShape.values[i] ==
                                                          lumaShape
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                              color: LumaAuraShape.values[i] ==
                                                      lumaShape
                                                  ? (isDark
                                                      ? tokens.ink
                                                      : lightSelectedFg)
                                                  : (isDark
                                                      ? tokens.inkMuted
                                                      : lightUnselectedFg),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  GestureDetector(
                    key: const Key('luma_aura_polarity_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref
                            .read(appSettingsProvider.notifier)
                            .setLumaAuraPolarity(lumaPolarity.next),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.5),
                      child: Row(
                        children: [
                          Icon(
                            lumaPolarity == LumaAuraPolarity.daylightSplit
                                ? Icons.gradient_rounded
                                : Icons.contrast_rounded,
                            size: 19,
                            color:
                                lumaPolarity == LumaAuraPolarity.daylightSplit
                                    ? ringColor
                                    : tokens.inkMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Chroma Split Canvas',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  lumaPolarity == LumaAuraPolarity.daylightSplit
                                      ? 'Blurry cover-color glass top + obsidian dock'
                                      : 'Deep backlit aura across full canvas',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          SkiftLuxurySwitch(
                            value:
                                lumaPolarity == LumaAuraPolarity.daylightSplit,
                            semanticsLabel: 'Chroma Split Canvas',
                            onChanged: (next) {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setLumaAuraPolarity(
                                      next
                                          ? LumaAuraPolarity.daylightSplit
                                          : LumaAuraPolarity.obsidian,
                                    ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: tokens.border.withAlpha(isDark ? 70 : 120),
                  ),
                  GestureDetector(
                    key: const Key('luma_vinyl_only_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref
                            .read(appSettingsProvider.notifier)
                            .setLumaVinylOnly(!lumaVinylOnly),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.5),
                      child: Row(
                        children: [
                          VinylPlayerSvgIcon(
                            VinylPlayerGlyph.spinActive,
                            size: 18,
                            color: lumaVinylOnly ? ringColor : tokens.inkMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Vinyl Only Stage',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  lumaVinylOnly
                                      ? 'Frameless vinyl platter with no backdrop card'
                                      : 'Show backlit aura silhouette behind platter',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          SkiftLuxurySwitch(
                            value: lumaVinylOnly,
                            semanticsLabel: 'Vinyl Only Stage',
                            onChanged: (next) {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setLumaVinylOnly(next),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (selected == MusicPlayerAppearance.cardStack) ...[
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  Padding(
                    key: const Key('card_stack_glass_style_selector'),
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(
                              switch (cardStackGlassStyle) {
                                CardStackGlassStyle.frosted =>
                                  Icons.blur_on_rounded,
                                CardStackGlassStyle.clear =>
                                  Icons.water_drop_outlined,
                                CardStackGlassStyle.mesh =>
                                  Icons.gradient_rounded,
                              },
                              size: 18,
                              color: ringColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Liquid Glass',
                                style: context.text.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              cardStackGlassStyle.caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: tokens.inkMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            for (var i = 0;
                                i < CardStackGlassStyle.values.length;
                                i++) ...[
                              if (i > 0) const SizedBox(width: 7),
                              Expanded(
                                child: GestureDetector(
                                  key: Key(
                                    'card_stack_glass_${CardStackGlassStyle.values[i].id}',
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    unawaited(
                                      ref
                                          .read(appSettingsProvider.notifier)
                                          .setCardStackGlassStyle(
                                            CardStackGlassStyle.values[i],
                                          ),
                                    );
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: CardStackGlassStyle.values[i] ==
                                              cardStackGlassStyle
                                          ? (isDark
                                              ? ringColor.withAlpha(44)
                                              : lightSelectedBg)
                                          : (isDark
                                              ? Colors.white.withAlpha(8)
                                              : lightUnselectedBg),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: CardStackGlassStyle.values[i] ==
                                                cardStackGlassStyle
                                            ? (isDark
                                                ? ringColor.withAlpha(200)
                                                : lightSelectedBg)
                                            : (isDark
                                                ? Colors.white.withAlpha(22)
                                                : lightUnselectedBorder),
                                        width: CardStackGlassStyle.values[i] ==
                                                cardStackGlassStyle
                                            ? 1.2
                                            : 0.9,
                                      ),
                                    ),
                                    child: Text(
                                      CardStackGlassStyle.values[i].label,
                                      textAlign: TextAlign.center,
                                      style: context.text.labelMedium?.copyWith(
                                        fontWeight:
                                            CardStackGlassStyle.values[i] ==
                                                    cardStackGlassStyle
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                        color: CardStackGlassStyle.values[i] ==
                                                cardStackGlassStyle
                                            ? (isDark
                                                ? Colors.white
                                                : lightSelectedFg)
                                            : (isDark
                                                ? tokens.inkMuted
                                                : lightUnselectedFg),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  Padding(
                    key: const Key('card_stack_cover_animation_selector'),
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.motion_photos_on_rounded,
                              size: 18,
                              color: cardStackCoverAnim ==
                                      CardStackCoverAnimation.off
                                  ? tokens.inkMuted
                                  : ringColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Animated Cover',
                                style: context.text.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              cardStackCoverAnim.caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(
                                color: tokens.inkMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            for (var i = 0;
                                i < CardStackCoverAnimation.values.length;
                                i++) ...[
                              if (i > 0) const SizedBox(width: 6),
                              Expanded(
                                child: GestureDetector(
                                  key: Key(
                                    'card_stack_anim_${CardStackCoverAnimation.values[i].id}',
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    unawaited(
                                      ref
                                          .read(appSettingsProvider.notifier)
                                          .setCardStackCoverAnimation(
                                            CardStackCoverAnimation.values[i],
                                          ),
                                    );
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          CardStackCoverAnimation.values[i] ==
                                                  cardStackCoverAnim
                                              ? (isDark
                                                  ? ringColor.withAlpha(44)
                                                  : lightSelectedBg)
                                              : (isDark
                                                  ? Colors.white.withAlpha(8)
                                                  : lightUnselectedBg),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color:
                                            CardStackCoverAnimation.values[i] ==
                                                    cardStackCoverAnim
                                                ? (isDark
                                                    ? ringColor.withAlpha(200)
                                                    : lightSelectedBg)
                                                : (isDark
                                                    ? Colors.white.withAlpha(22)
                                                    : lightUnselectedBorder),
                                        width:
                                            CardStackCoverAnimation.values[i] ==
                                                    cardStackCoverAnim
                                                ? 1.2
                                                : 0.9,
                                      ),
                                    ),
                                    child: Text(
                                      CardStackCoverAnimation.values[i].label,
                                      textAlign: TextAlign.center,
                                      style: context.text.labelSmall?.copyWith(
                                        fontWeight:
                                            CardStackCoverAnimation.values[i] ==
                                                    cardStackCoverAnim
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                        color:
                                            CardStackCoverAnimation.values[i] ==
                                                    cardStackCoverAnim
                                                ? (isDark
                                                    ? Colors.white
                                                    : lightSelectedFg)
                                                : (isDark
                                                    ? tokens.inkMuted
                                                    : lightUnselectedFg),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  GestureDetector(
                    key: const Key('card_stack_palette_picker_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref
                            .read(appSettingsProvider.notifier)
                            .setCardStackShowPalettePicker(
                              !cardStackShowPalettePicker,
                            ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.5),
                      child: Row(
                        children: [
                          Icon(
                            Icons.palette_outlined,
                            size: 19,
                            color: cardStackShowPalettePicker
                                ? ringColor
                                : tokens.inkMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Color Palette Picker',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  cardStackShowPalettePicker
                                      ? 'Show cover color swatches above scrubber'
                                      : 'Color palette picker hidden in player',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          SkiftLuxurySwitch(
                            value: cardStackShowPalettePicker,
                            semanticsLabel: 'Color Palette Picker',
                            onChanged: (next) {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setCardStackShowPalettePicker(next),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white.withAlpha(18) : tokens.border,
                  ),
                  GestureDetector(
                    key: const Key('card_stack_signal_capsule_toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        ref
                            .read(appSettingsProvider.notifier)
                            .setCardStackShowSignalCapsule(
                              !cardStackShowSignalCapsule,
                            ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.5),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_outlined,
                            size: 19,
                            color: cardStackShowSignalCapsule
                                ? ringColor
                                : tokens.inkMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Bit-Perfect & Signal Path',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  cardStackShowSignalCapsule
                                      ? 'Show audiophile signal capsule in player'
                                      : 'Signal capsule hidden in player',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: tokens.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          SkiftLuxurySwitch(
                            value: cardStackShowSignalCapsule,
                            semanticsLabel: 'Bit-Perfect & Signal Path',
                            onChanged: (next) {
                              HapticFeedback.selectionClick();
                              unawaited(
                                ref
                                    .read(appSettingsProvider.notifier)
                                    .setCardStackShowSignalCapsule(next),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final content = buildContent(constraints.maxWidth);
        if (constraints.hasBoundedHeight) {
          return SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: content,
          );
        }
        return content;
      },
    );
  }
}

class _VinylSpeedPill extends StatelessWidget {
  const _VinylSpeedPill({
    required this.speed,
    required this.isSelected,
    required this.ringColor,
    required this.isDark,
    required this.onTap,
    super.key,
  });

  final VinylDeckSpeed speed;
  final bool isSelected;
  final Color ringColor;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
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
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? ringColor.withAlpha(44) : const Color(0xFF34312C))
                : (isDark
                    ? Colors.white.withAlpha(8)
                    : SoundLabMinimalPalette.lightCard),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? (isDark
                      ? ringColor.withAlpha(205)
                      : const Color(0xFF34312C))
                  : (isDark
                      ? Colors.white.withAlpha(22)
                      : SoundLabMinimalPalette.lightHairline),
              width: isSelected ? 1.2 : 0.85,
            ),
          ),
          child: Center(
            child: Text(
              speed.shortLabel,
              maxLines: 1,
              style: SkiftTheme.mono(
                color: isSelected
                    ? (isDark ? Colors.white : const Color(0xFFF8F6F3))
                    : (isDark
                        ? tokens.inkMuted
                        : SoundLabMinimalPalette.lightMuted),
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

/// Continuously animates a smooth sinusoidal wavy border around the selected
/// appearance card with zero per-frame widget rebuilds via [CustomPainter.repaint].
class _AnimatedWavyBorder extends StatefulWidget {
  const _AnimatedWavyBorder({
    required this.color,
    required this.strokeWidth,
    required this.cornerRadius,
    required this.amplitude,
    required this.wavelength,
    required this.glow,
    required this.animate,
    required this.child,
    super.key,
  });

  final Color color;
  final double strokeWidth;
  final double cornerRadius;
  final double amplitude;
  final double wavelength;
  final bool glow;
  final bool animate;
  final Widget child;

  @override
  State<_AnimatedWavyBorder> createState() => _AnimatedWavyBorderState();
}

class _AnimatedWavyBorderState extends State<_AnimatedWavyBorder>
    with SingleTickerProviderStateMixin {
  final _geometry = AppearanceBorderGeometry();
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedWavyBorder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate) {
      if (widget.animate) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: _SmoothWavyBorderPainter(
          geometry: _geometry,
          viewport: MediaQuery.maybeSizeOf(context),
          phase: _controller,
          color: widget.color,
          strokeWidth: widget.strokeWidth,
          cornerRadius: widget.cornerRadius,
          amplitude: widget.amplitude,
          wavelength: widget.wavelength,
          glow: widget.glow,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Traces a rounded-rectangle perimeter with a seamless, animated smooth sine wave.
class _SmoothWavyBorderPainter extends CustomPainter {
  _SmoothWavyBorderPainter({
    required this.geometry,
    required this.viewport,
    required this.phase,
    required this.color,
    required this.strokeWidth,
    required this.cornerRadius,
    required this.amplitude,
    required this.wavelength,
    required this.glow,
  }) : super(repaint: phase);

  final AppearanceBorderGeometry geometry;
  final Size? viewport;
  final Animation<double> phase;
  final Color color;
  final double strokeWidth;
  final double cornerRadius;
  final double amplitude;
  final double wavelength;
  final bool glow;

  late final _stroke = _paintFor(color, strokeWidth);
  late final _glow = _paintFor(
    color.withAlpha(46),
    strokeWidth + AppearanceBorderGeometry.glowExtraWidth,
  );

  static Paint _paintFor(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final path = geometry.pathFor(
      (
        size: size,
        viewport: viewport,
        radius: cornerRadius,
        amplitude: amplitude,
        strokeWidth: strokeWidth,
        wavelength: wavelength,
        glow: glow,
      ),
      phase.value,
    );
    if (glow) canvas.drawPath(path, _glow);
    canvas.drawPath(path, _stroke);
  }

  @override
  bool shouldRepaint(covariant _SmoothWavyBorderPainter oldDelegate) {
    return oldDelegate.viewport != viewport ||
        oldDelegate.geometry != geometry ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.cornerRadius != cornerRadius ||
        oldDelegate.amplitude != amplitude ||
        oldDelegate.wavelength != wavelength ||
        oldDelegate.glow != glow ||
        oldDelegate.phase != phase;
  }
}

class _AppearancePreviewTile extends StatelessWidget {
  const _AppearancePreviewTile({
    required this.appearance,
    required this.isSelected,
    required this.vinylFullCover,
    this.vinylReduceGlow = false,
    this.vinylBgStyle = VinylDeckBackgroundStyle.darkroom,
    this.vinylDiscDesign = VinylDiscDesign.obsidianMaster,
    this.lumaDaylightSplit = false,
    this.previewAspectRatio = 0.76,
    required this.ringColor,
    required this.animateBorder,
    required this.onTap,
    super.key,
  });

  final MusicPlayerAppearance appearance;
  final bool isSelected;
  final bool vinylFullCover;
  final bool vinylReduceGlow;
  final VinylDeckBackgroundStyle vinylBgStyle;
  final VinylDiscDesign vinylDiscDesign;
  final bool lumaDaylightSplit;
  final double previewAspectRatio;
  final Color ringColor;
  final bool animateBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final cardBody = RepaintBoundary(
      child: AnimatedContainer(
        duration: MinxM3ePlayerMotion.morph,
        curve: MinxM3ePlayerMotion.emphasizedDecelerate,
        padding: const EdgeInsets.fromLTRB(3.5, 5, 3.5, 6),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark
                  ? (tokens.isMinxM3e
                      ? MinxM3ePlayerPalette.sheetCardFill(
                          context,
                          elevated: true,
                        )
                      : tokens.surfaceHigh)
                  : SoundLabMinimalPalette.lightActivePill)
              : (isDark
                  ? (tokens.isMinxM3e
                      ? MinxM3ePlayerPalette.sheetCardFill(context)
                      : Colors.transparent)
                  : SoundLabMinimalPalette.lightCard),
          borderRadius: BorderRadius.circular(tokens.isMinxM3e ? 18 : 14),
          border: isSelected
              ? null
              : Border.all(
                  color: isDark
                      ? (tokens.isMinxM3e
                          ? MinxM3ePlayerPalette.border(context)
                          : tokens.border.withAlpha(120))
                      : SoundLabMinimalPalette.lightHairline,
                  width: tokens.isMinxM3e ? 0.8 : 1.0,
                ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: previewAspectRatio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(tokens.isMinxM3e ? 13 : 10),
                child: _MiniPlayerAppearancePreview(
                  appearance: appearance,
                  isDark: isDark,
                  vinylFullCover: vinylFullCover,
                  vinylReduceGlow: vinylReduceGlow,
                  vinylBgStyle: vinylBgStyle,
                  vinylDiscDesign: vinylDiscDesign,
                  lumaDaylightSplit: lumaDaylightSplit,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              appearance.shortLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelMedium?.copyWith(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                color: isSelected
                    ? (isDark ? tokens.ink : SoundLabMinimalPalette.lightInk)
                    : (isDark
                        ? tokens.inkMuted
                        : SoundLabMinimalPalette.lightMuted),
              ),
            ),
          ],
        ),
      ),
    );

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${appearance.label} music player appearance',
      child: MinxM3eSpringTap(
        pressedScale: 0.94,
        onTap: onTap,
        child: isSelected
            ? _AnimatedWavyBorder(
                key: Key('player_appearance_selected_border_${appearance.id}'),
                color: ringColor.withAlpha(isDark ? 235 : 210),
                strokeWidth: 1.8,
                cornerRadius: tokens.isMinxM3e ? 20 : 16,
                amplitude: 0.825,
                wavelength: 28.0,
                glow: isDark,
                animate: animateBorder,
                child: cardBody,
              )
            : cardBody,
      ),
    );
  }
}

/// Custom miniature UI frame illustrating each music player appearance.
/// Always uses each appearance's actual signature colors (unaffected by Minimal theme).
class _MiniPlayerAppearancePreview extends StatelessWidget {
  const _MiniPlayerAppearancePreview({
    required this.appearance,
    required this.isDark,
    required this.vinylFullCover,
    this.vinylReduceGlow = false,
    this.vinylBgStyle = VinylDeckBackgroundStyle.darkroom,
    this.vinylDiscDesign = VinylDiscDesign.obsidianMaster,
    this.lumaDaylightSplit = false,
  });

  final MusicPlayerAppearance appearance;
  final bool isDark;
  final bool vinylFullCover;
  final bool vinylReduceGlow;
  final VinylDeckBackgroundStyle vinylBgStyle;
  final VinylDiscDesign vinylDiscDesign;
  final bool lumaDaylightSplit;

  @override
  Widget build(BuildContext context) {
    return switch (appearance) {
      MusicPlayerAppearance.classic => _MiniClassicFrame(
          isDark: isDark,
        ),
      MusicPlayerAppearance.vinylDeck => _MiniVinylDeckFrame(
          fullCover: vinylFullCover,
          reduceGlow: vinylReduceGlow,
          bgStyle: vinylBgStyle,
          discDesign: vinylDiscDesign,
        ),
      MusicPlayerAppearance.immersiveGlass => const _MiniImmersiveFrame(),
      MusicPlayerAppearance.horizonNoir => const _MiniHorizonNoirFrame(),
      MusicPlayerAppearance.lumaAura => _MiniLumaAuraFrame(
          daylightSplit: lumaDaylightSplit,
          reduceGlow: vinylReduceGlow,
        ),
      MusicPlayerAppearance.cardStack => const _MiniCardStackFrame(),
      MusicPlayerAppearance.aurelia => const _MiniAureliaFrame(),
    };
  }
}

class _MiniAureliaFrame extends StatelessWidget {
  const _MiniAureliaFrame();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFC87D32),
            Color(0xFF7B281B),
            Color(0xFF1A0D0A),
          ],
          stops: [0.0, 0.56, 1.0],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white12,
                  border: Border.all(color: Colors.white24, width: 0.5),
                ),
              ),
              Container(
                width: 20,
                height: 2,
                decoration: BoxDecoration(
                  color: const Color(0xFFEBDDC3).withAlpha(200),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white12,
                  border: Border.all(color: Colors.white24, width: 0.5),
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 3.5,
                      width: 30,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8F6F2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 2.5),
                    Container(
                      height: 2,
                      width: 20,
                      decoration: BoxDecoration(
                        color: Colors.white60,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: const Color(0xFFEBDDC3).withAlpha(56),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFEBDDC3).withAlpha(140),
                    width: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Container(
            height: 2,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: 0.45,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFEBDDC3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white12,
                  border: Border.all(color: Colors.white24, width: 0.4),
                ),
              ),
              const SizedBox(width: 5),
              Container(
                width: 13,
                height: 13,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFF8F6F2),
                ),
              ),
              const SizedBox(width: 5),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white12,
                  border: Border.all(color: Colors.white24, width: 0.4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            height: 7,
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: Colors.white24, width: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniClassicFrame extends StatelessWidget {
  const _MiniClassicFrame({
    required this.isDark,
  });

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final scheme = context.tokens.colorScheme;
    final (accent, secondary) = switch (scheme) {
      AppColorScheme.sunsetPeach => (
          isDark ? SkiftPalette.sunsetPeach : SkiftPalette.sunsetPeachDark,
          SkiftPalette.sunsetPeachSecondary,
        ),
      AppColorScheme.emeraldGreen => (
          isDark ? SkiftPalette.emeraldGreen : SkiftPalette.emeraldGreenDark,
          SkiftPalette.emeraldGreenSecondary,
        ),
      AppColorScheme.orchidLilac => (
          isDark ? SkiftPalette.wordmarkLilac : SkiftPalette.orchidMagentaDark,
          SkiftPalette.electricViolet,
        ),
    };
    final bg = isDark ? const Color(0xFF131113) : const Color(0xFFF7F5F4);
    final surface = isDark ? const Color(0xFF211E20) : const Color(0xFFFFFFFF);
    final ink = isDark ? const Color(0xFFF5F3F2) : const Color(0xFF1C191A);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(
          color:
              isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18),
          width: 0.8,
        ),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 9,
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: ink.withAlpha(140),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Spacer(),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: accent.withAlpha(190),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Centered square cover art
            Expanded(
              child: AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        accent.withAlpha(220),
                        secondary.withAlpha(175),
                        surface,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),
            // Title bar + thin scrubber + play circle
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: 0.72,
                child: Container(
                  height: 3.2,
                  decoration: BoxDecoration(
                    color: ink.withAlpha(200),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Container(
              height: 2,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Miniature preview of the Vinyl Deck appearance: edge-cropped glossy vinyl
/// with pink rim glow, tonearm, right floating sidebar pill, and neon ring play button.
class _VinylBgStyleChip extends StatelessWidget {
  const _VinylBgStyleChip({
    required this.style,
    required this.selected,
    required this.ringColor,
    required this.onTap,
  });

  final VinylDeckBackgroundStyle style;
  final bool selected;
  final Color ringColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final icon = switch (style) {
      VinylDeckBackgroundStyle.darkroom => Icons.layers_rounded,
      VinylDeckBackgroundStyle.clearGlass => Icons.water_drop_outlined,
      VinylDeckBackgroundStyle.frostedGlass => Icons.blur_on_rounded,
    };

    return Semantics(
      button: true,
      selected: selected,
      label: '${style.label} deck background',
      child: GestureDetector(
        key: Key('vinyl_deck_bg_style_${style.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6.5),
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? Colors.white.withAlpha(24) : const Color(0xFF34312C))
                : (isDark ? Colors.transparent : SoundLabMinimalPalette.lightCard),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? (isDark ? ringColor : const Color(0xFF34312C))
                  : (isDark
                      ? tokens.border.withAlpha(150)
                      : SoundLabMinimalPalette.lightHairline),
              width: selected ? 1.25 : 0.9,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 12,
                color: selected
                    ? (isDark ? tokens.ink : const Color(0xFFF8F6F3))
                    : (isDark
                        ? tokens.inkMuted
                        : SoundLabMinimalPalette.lightMuted),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  style.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? (isDark ? tokens.ink : const Color(0xFFF8F6F3))
                        : (isDark
                            ? tokens.inkMuted
                            : SoundLabMinimalPalette.lightMuted),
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

class _MiniVinylDeckFrame extends StatelessWidget {
  const _MiniVinylDeckFrame({
    this.fullCover = false,
    this.reduceGlow = false,
    this.bgStyle = VinylDeckBackgroundStyle.darkroom,
    this.discDesign = VinylDiscDesign.obsidianMaster,
  });

  final bool fullCover;
  final bool reduceGlow;
  final VinylDeckBackgroundStyle bgStyle;
  final VinylDiscDesign discDesign;

  @override
  Widget build(BuildContext context) {
    final scheme = context.tokens.colorScheme;
    final neon = switch (scheme) {
      AppColorScheme.sunsetPeach => SkiftPalette.sunsetPeach,
      AppColorScheme.emeraldGreen => SkiftPalette.emeraldGreen,
      AppColorScheme.orchidLilac => SkiftPalette.wordmarkLilac,
    };
    final glowScale = reduceGlow ? 0.28 : 1.0;
    const darkCanvas = Color(0xFF0A090B);
    final dockFill = Color.lerp(const Color(0xCC121114), neon, 0.08)!;
    final playFill = Color.lerp(const Color(0xFF161418), neon, 0.14)!;
    final coverStart = Color.lerp(const Color(0xFF221D24), neon, 0.28)!;
    final coverMid = neon;
    final coverEnd = Color.lerp(const Color(0xFF141216), neon, 0.14)!;

    final isGlass = bgStyle.isGlass;
    final isFrosted = bgStyle == VinylDeckBackgroundStyle.frostedGlass;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isGlass ? const Color(0xFF141820) : darkCanvas,
        gradient: isGlass
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withAlpha(isFrosted ? 64 : 42),
                  Color.lerp(const Color(0xFF141920), neon, isFrosted ? 0.28 : 0.20)!
                      .withAlpha(isFrosted ? 205 : 175),
                  Colors.white.withAlpha(isFrosted ? 32 : 18),
                ],
                stops: const [0.0, 0.52, 1.0],
              )
            : null,
        border: Border.all(
          color: isGlass
              ? Colors.white.withAlpha(isFrosted ? 120 : 96)
              : neon.withAlpha(reduceGlow ? 42 : 70),
          width: isGlass ? 0.95 : 0.8,
        ),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Stack(
        children: [
          // Subtle right-bottom glow
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.55, 0.2),
                  radius: 0.9,
                  colors: [
                    neon.withAlpha((88 * glowScale).round()),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Edge-cropped vinyl disc with luxury inline edge ring & steel spindle
          Positioned(
            left: -32,
            top: -12,
            child: fullCover
                ? Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [coverStart, coverMid, coverEnd],
                      ),
                      border: Border.all(
                        color: neon.withAlpha(reduceGlow ? 120 : 210),
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: neon.withAlpha((110 * glowScale).round()),
                          blurRadius: reduceGlow ? 4 : 8,
                        ),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withAlpha(115),
                              width: 0.75,
                            ),
                          ),
                        ),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFDDE1EE),
                            border: Border.all(
                              color: Colors.black.withAlpha(190),
                              width: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : VinylDesignSwatchDisc(
                    design: discDesign,
                    accent: neon,
                    size: 90,
                  ),
          ),
          // Tonearm pivot + slanted silver rod
          Positioned(
            right: 5,
            top: 9,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF282932),
                border:
                    Border.all(color: Colors.white.withAlpha(120), width: 0.8),
              ),
            ),
          ),
          // Right-edge connected docked sidebar
          Positioned(
            right: -1,
            top: 32,
            child: Container(
              width: 11,
              height: 36,
              decoration: BoxDecoration(
                color: dockFill,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(8),
                ),
                border: Border.all(
                  color: neon.withAlpha(125),
                  width: 0.7,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Container(
                    width: 3.5,
                    height: 3.5,
                    decoration: const BoxDecoration(
                      color: Colors.white70,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: neon,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Container(
                    width: 3.5,
                    height: 3.5,
                    decoration: const BoxDecoration(
                      color: Colors.white70,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Lower metadata, scrubber & neon ring play circle
          Positioned(
            left: 7,
            right: 7,
            bottom: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 3.2,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(225),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  height: 2.2,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [neon, Colors.white.withAlpha(45)],
                      stops: const [0.55, 0.56],
                    ),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 5),
                Center(
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: playFill,
                      border: Border.all(color: neon, width: 1.2),
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Container(
                      width: 4.5,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(180),
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                    ),
                    Container(
                      width: 4.5,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(180),
                        shape: BoxShape.circle,
                      ),
                    ),
                    Container(
                      width: 5,
                      height: 3.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(180),
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniImmersiveFrame extends StatelessWidget {
  const _MiniImmersiveFrame();

  @override
  Widget build(BuildContext context) {
    final scheme = context.tokens.colorScheme;
    final (accent, secondary) = switch (scheme) {
      AppColorScheme.sunsetPeach => (
          SkiftPalette.sunsetPeach,
          SkiftPalette.sunsetPeachSecondary,
        ),
      AppColorScheme.emeraldGreen => (
          SkiftPalette.emeraldGreen,
          SkiftPalette.emeraldGreenSecondary,
        ),
      AppColorScheme.orchidLilac => (
          SkiftPalette.wordmarkLilac,
          SkiftPalette.electricViolet,
        ),
    };
    final midTint = Color.lerp(const Color(0xFF141216), accent, 0.22)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withAlpha(165),
            midTint,
            const Color(0xFF0B0A0C),
          ],
        ),
        border: Border.all(color: Colors.white.withAlpha(32), width: 0.8),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          children: [
            const SizedBox(height: 4),
            Expanded(
              child: AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withAlpha(195),
                        accent.withAlpha(220),
                        secondary.withAlpha(210),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(24),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: Colors.white.withAlpha(42),
                  width: 0.6,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 2.5,
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(200),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Miniature preview of the Horizon split-tone editorial appearance:
/// warm ivory paper upper-left with circular disc + flash lyric ink lines,
/// diagonal torn coastal cliff separating the deep obsidian right control rail
/// and lower feature dock + signature ivory bottom pill bar.
class _MiniCardStackFrame extends StatelessWidget {
  const _MiniCardStackFrame();

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF120B0E);
    const accent = Color(0xFFF25C68);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(
          color: accent.withAlpha(90),
          width: 0.85,
        ),
        borderRadius: BorderRadius.circular(11),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(10.2)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 30,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.translate(
                    offset: const Offset(-10, 1),
                    child: Transform.rotate(
                      angle: -0.18,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: accent.withAlpha(55),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: accent.withAlpha(110),
                            width: 0.6,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(10, 1),
                    child: Transform.rotate(
                      angle: 0.18,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: accent.withAlpha(55),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: accent.withAlpha(110),
                            width: 0.6,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 25,
                    height: 25,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFF8C42), accent],
                      ),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: Colors.white.withAlpha(185),
                        width: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 34,
              height: 3,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(190),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 5),
            Container(
              width: 42,
              height: 2.2,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withAlpha(65),
                border: Border.all(color: Colors.white.withAlpha(195), width: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniHorizonNoirFrame extends StatelessWidget {
  const _MiniHorizonNoirFrame();

  @override
  Widget build(BuildContext context) {
    const ivory = Color(0xFFF6EFEA);
    const obsidian = Color(0xFF151619);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: obsidian,
        border: Border.all(
          color: ivory.withAlpha(56),
          width: 0.8,
        ),
        borderRadius: BorderRadius.circular(11),
      ),
      child: const ClipRRect(
        borderRadius: BorderRadius.all(Radius.circular(10.2)),
        child: CustomPaint(
          painter: _MiniHorizonSplitPainter(),
          child: SizedBox.expand(),
        ),
      ),
    );
  }
}

class _MiniHorizonSplitPainter extends CustomPainter {
  const _MiniHorizonSplitPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const ivory = Color(0xFFF6EFEA);
    const obsidian = Color(0xFF151619);
    const ink = Color(0xFF18181B);
    const emerald = Color(0xFF4ADE80);

    // Base deep obsidian
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = obsidian,
    );

    // Upper-left warm ivory paper clearing the top status edge to the
    // top-right corner, flowing into a wide large-radius lower sweep
    final paperPath = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * 0.055)
      ..cubicTo(w * 0.86, h * 0.067, w * 0.74, h * 0.12, w * 0.70, h * 0.22)
      ..cubicTo(w * 0.67, h * 0.295, w * 0.655, h * 0.365, w * 0.63, h * 0.44)
      ..cubicTo(w * 0.585, h * 0.575, w * 0.34, h * 0.70, 0, h * 0.70)
      ..close();
    canvas.drawPath(paperPath, Paint()..color = ivory);

    // Subtle monochrome misty horizon strip across mid-left
    final mistRect = Rect.fromLTWH(0, h * 0.42, w * 0.60, h * 0.20);
    canvas.save();
    canvas.clipPath(paperPath);
    canvas.drawRect(
      mistRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ivory.withAlpha(0),
            ink.withAlpha(55),
            ink.withAlpha(140),
          ],
        ).createShader(mistRect),
    );
    // Tiny white wave crests
    final wavePaint = Paint()
      ..color = ivory.withAlpha(220)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(w * 0.06, h * 0.55),
      Offset(w * 0.46, h * 0.57),
      wavePaint,
    );
    canvas.drawLine(
      Offset(w * 0.10, h * 0.585),
      Offset(w * 0.36, h * 0.595),
      wavePaint..strokeWidth = 0.9,
    );
    canvas.restore();

    // Top-left circular vinyl disc medallion
    final discCenter = Offset(w * 0.22, h * 0.17);
    final discR = w * 0.115;
    canvas.drawCircle(
      discCenter,
      discR,
      Paint()..color = ink.withAlpha(24),
    );
    canvas.drawCircle(
      discCenter,
      discR,
      Paint()
        ..color = ink.withAlpha(210)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawCircle(
      discCenter,
      discR * 0.28,
      Paint()..color = ink,
    );

    // Track title & artist micro-bars next to disc
    final inkBarPaint = Paint()..color = ink.withAlpha(205);
    final mutedBarPaint = Paint()..color = ink.withAlpha(95);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.38, h * 0.135, w * 0.24, 2.2),
        const Radius.circular(2),
      ),
      inkBarPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.38, h * 0.18, w * 0.16, 1.6),
        const Radius.circular(2),
      ),
      mutedBarPaint,
    );

    // Kinetic Flash Lyrics editorial ink bars
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.10, h * 0.31, w * 0.38, 2.2),
        const Radius.circular(2),
      ),
      inkBarPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.10, h * 0.355, w * 0.30, 2.0),
        const Radius.circular(2),
      ),
      inkBarPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.10, h * 0.40, w * 0.21, 1.6),
        const Radius.circular(2),
      ),
      mutedBarPaint,
    );

    // Right vertical dark rail music control dots (strictly left-aligned)
    final dotPaint = Paint()..color = ivory.withAlpha(215);
    for (var i = 0; i < 6; i++) {
      final cy = h * (0.19 + i * 0.068);
      final cx = w * 0.80;
      canvas.drawCircle(
        Offset(cx, cy),
        i == 0 ? 2.1 : 1.4,
        i == 0 ? (Paint()..color = ivory) : dotPaint,
      );
    }

    // Lower-right editorial statement bars
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.56, h * 0.67, w * 0.32, 2.6),
        const Radius.circular(2),
      ),
      Paint()..color = ivory.withAlpha(235),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.48, h * 0.72, w * 0.40, 2.8),
        const Radius.circular(2),
      ),
      Paint()..color = ivory,
    );

    // Bottom feature icons row (with emerald Bit-Perfect dot!)
    for (var i = 0; i < 5; i++) {
      final cx = w * (0.16 + i * 0.17);
      final cy = h * 0.815;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, cy), width: 4.5, height: 4.5),
          const Radius.circular(1.3),
        ),
        Paint()..color = i == 0 ? emerald : ivory.withAlpha(210),
      );
    }

    // Redesigned dark-glass Up Next queue card with mini thumbnail & skip squircle
    final pillRect = Rect.fromLTWH(w * 0.10, h * 0.875, w * 0.80, h * 0.08);
    canvas.drawRRect(
      RRect.fromRectAndRadius(pillRect, const Radius.circular(3.5)),
      Paint()..color = ivory.withAlpha(26),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pillRect, const Radius.circular(3.5)),
      Paint()
        ..color = ivory.withAlpha(65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          pillRect.left + 2.2,
          pillRect.top + 1.6,
          pillRect.height - 3.2,
          pillRect.height - 3.2,
        ),
        const Radius.circular(1.6),
      ),
      Paint()..color = ivory.withAlpha(200),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          pillRect.right - pillRect.height + 1.4,
          pillRect.top + 1.6,
          pillRect.height - 3.2,
          pillRect.height - 3.2,
        ),
        const Radius.circular(1.8),
      ),
      Paint()..color = ivory.withAlpha(55),
    );
  }

  @override
  bool shouldRepaint(covariant _MiniHorizonSplitPainter oldDelegate) => false;
}

/// Miniature preview of the Luma Aura appearance: pure obsidian (or Daylight
/// Split mist top) backdrop, `#243100 -> #DBEF90` sculpted aura squircle with
/// translucent vinyl platter, optical needle, and dot-matrix scrubber capsule.
class _MiniLumaAuraFrame extends StatelessWidget {
  const _MiniLumaAuraFrame({
    this.daylightSplit = false,
    this.reduceGlow = false,
  });

  final bool daylightSplit;
  final bool reduceGlow;

  @override
  Widget build(BuildContext context) {
    const lumaLime = Color(0xFFDBEF90);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: daylightSplit
            ? const Color(0xFF1F2B14)
            : const Color(0xFF000000),
        border: Border.all(
          color: lumaLime.withAlpha(reduceGlow ? 54 : 118),
          width: 0.85,
        ),
        borderRadius: BorderRadius.circular(11),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(10.15)),
        child: CustomPaint(
          painter: _MiniLumaAuraPainter(
            daylightSplit: daylightSplit,
            reduceGlow: reduceGlow,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _MiniLumaAuraPainter extends CustomPainter {
  const _MiniLumaAuraPainter({
    required this.daylightSplit,
    required this.reduceGlow,
  });

  final bool daylightSplit;
  final bool reduceGlow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const obsidian = Color(0xFF000000);
    const moss = Color(0xFF243100);
    const lumaLime = Color(0xFFDBEF90);

    // Base fill
    if (daylightSplit) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF3E561C),
              Color(0xFF1F2E12),
              Color(0xFF0A0E07),
            ],
          ).createShader(Offset.zero & size),
      );
    } else {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = obsidian,
      );
    }

    if (!daylightSplit) {
      // Soft ambient olive glow behind aura
      canvas.drawCircle(
        Offset(w * 0.5, h * 0.36),
        w * 0.55,
        Paint()
          ..shader = RadialGradient(
            colors: [
              lumaLime.withAlpha(reduceGlow ? 42 : 95),
              moss.withAlpha(reduceGlow ? 60 : 120),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(w * 0.5, h * 0.36),
              radius: w * 0.55,
            ),
          ),
      );
    } else {
      // Pull-up obsidian lower console sheet (Slide 1 motif)
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(0, h * 0.58, w, h * 0.42),
          topLeft: const Radius.circular(10),
          topRight: const Radius.circular(10),
        ),
        Paint()..color = obsidian,
      );
    }

    // Center backlit Luma aura squircle
    final squircleSize = math.min(w * 0.62, h * 0.40);
    final sqRect = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.34),
      width: squircleSize,
      height: squircleSize,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(sqRect, Radius.circular(squircleSize * 0.24)),
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.0, 0.2),
          radius: 0.85,
          colors: [lumaLime, moss, Color(0xFF070A04)],
          stops: [0.0, 0.58, 1.0],
        ).createShader(sqRect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(sqRect, Radius.circular(squircleSize * 0.24)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..color = lumaLime.withAlpha(reduceGlow ? 72 : 165),
    );

    // Translucent spinning vinyl platter + luminous spindle hub
    final discR = squircleSize * 0.37;
    final discCenter = sqRect.center;
    canvas.drawCircle(
      discCenter,
      discR,
      Paint()..color = const Color(0xFF080B04).withAlpha(210),
    );
    canvas.drawCircle(
      discCenter,
      discR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = lumaLime.withAlpha(170),
    );
    canvas.drawCircle(
      discCenter,
      discR * 0.34,
      Paint()..color = lumaLime.withAlpha(220),
    );
    canvas.drawCircle(discCenter, discR * 0.12, Paint()..color = obsidian);

    // Minimalist optical needle line (Slide 8 motif)
    final needleStart = Offset(sqRect.right - 3, sqRect.top + 3);
    final needleEnd = Offset(discCenter.dx + discR * 0.45, discCenter.dy + 2);
    canvas.drawLine(
      needleStart,
      needleEnd,
      Paint()
        ..color = Colors.white.withAlpha(210)
        ..strokeWidth = 0.9,
    );
    canvas.drawCircle(needleEnd, 1.5, Paint()..color = lumaLime);

    // Track title bar
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.14, h * 0.64, w * 0.46, 2.8),
        const Radius.circular(2),
      ),
      Paint()..color = Colors.white.withAlpha(225),
    );

    // Slide 7 Dot-matrix scrubber capsule
    final scrubRect = Rect.fromLTWH(w * 0.12, h * 0.72, w * 0.76, h * 0.085);
    canvas.drawRRect(
      RRect.fromRectAndRadius(scrubRect, Radius.circular(scrubRect.height / 2)),
      Paint()..color = const Color(0xFF10140A),
    );
    for (var i = 0; i < 8; i++) {
      final dx = scrubRect.left + 6 + i * ((scrubRect.width - 12) / 7);
      canvas.drawCircle(
        Offset(dx, scrubRect.center.dy),
        1.1,
        Paint()..color = i <= 4 ? lumaLime : Colors.white.withAlpha(64),
      );
    }

    // Bottom hero play button dot + side glass dots
    final ctrlY = h * 0.89;
    canvas.drawCircle(
      Offset(w * 0.5, ctrlY),
      5.2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = lumaLime,
    );
    canvas.drawCircle(
      Offset(w * 0.5, ctrlY),
      2.0,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(w * 0.28, ctrlY),
      2.6,
      Paint()..color = Colors.white.withAlpha(110),
    );
    canvas.drawCircle(
      Offset(w * 0.72, ctrlY),
      2.6,
      Paint()..color = Colors.white.withAlpha(110),
    );
  }

  @override
  bool shouldRepaint(covariant _MiniLumaAuraPainter oldDelegate) =>
      oldDelegate.daylightSplit != daylightSplit ||
      oldDelegate.reduceGlow != reduceGlow;
}

/// Frosted bottom panel shown inside Now Playing for instant live switching
final ui.ImageFilter _kAppearanceLiquidGlassBlur =
    ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28);

/// Floating frosted-glass Music Player Appearance modal matching the Audio
/// Output & Vinyl Studio modal style, with a centered header and bottom Done bar.
class PlayerAppearancePanel extends ConsumerWidget {
  const PlayerAppearancePanel({
    required this.onClose,
    this.atmosphere,
    super.key,
  });

  final VoidCallback onClose;
  final CoverAtmosphere? atmosphere;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeAppearance = ref.watch(
      appSettingsProvider.select((s) => s.playerAppearance),
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = screenSize.height - safePad.top - safePad.bottom;
    final modalWidth = math.min(400.0, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      320.0,
      math.min(math.min(usableH * 0.84, 650.0), usableH - 40.0),
    );

    final fg = isDark ? Colors.white : SoundLabMinimalPalette.lightInk;
    final muted = isDark
        ? Colors.white.withAlpha(162)
        : SoundLabMinimalPalette.lightMuted;
    final hairline = isDark
        ? Colors.white.withAlpha(24)
        : SoundLabMinimalPalette.lightHairline;
    final softCardFill = isDark
        ? Colors.white.withAlpha(13)
        : SoundLabMinimalPalette.lightCard;

    final baseTheme = Theme.of(context);
    final glassTokens = tokens.copyWith(
      ink: fg,
      inkMuted: muted,
      surfaceHigh: softCardFill,
      border: hairline,
    );
    TextStyle? crispStyle(TextStyle? style, {bool isMuted = false}) {
      if (style == null) return null;
      return style.copyWith(color: isMuted ? muted : fg);
    }

    final glassTheme = baseTheme.copyWith(
      textTheme: baseTheme.textTheme.copyWith(
        titleMedium: crispStyle(baseTheme.textTheme.titleMedium),
        titleSmall: crispStyle(baseTheme.textTheme.titleSmall),
        bodyLarge: crispStyle(baseTheme.textTheme.bodyLarge),
        bodyMedium: crispStyle(baseTheme.textTheme.bodyMedium),
        bodySmall: crispStyle(baseTheme.textTheme.bodySmall, isMuted: true),
        labelLarge: crispStyle(baseTheme.textTheme.labelLarge),
        labelMedium: crispStyle(baseTheme.textTheme.labelMedium),
        labelSmall: crispStyle(baseTheme.textTheme.labelSmall, isMuted: true),
      ),
      extensions: [
        for (final ext in baseTheme.extensions.values)
          ext is SkiftThemeTokens ? glassTokens : ext,
      ],
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          key: const Key('now_playing_appearance_modal'),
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
              filter: _kAppearanceLiquidGlassBlur,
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
                            SoundLabMinimalPalette.lightCard.withAlpha(232),
                            SoundLabMinimalPalette.lightCanvas.withAlpha(238),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withAlpha(42)
                        : SoundLabMinimalPalette.lightHairline,
                    width: 0.75,
                  ),
                ),
                child: Theme(
                  data: glassTheme,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Clean optically centered header matching Audio Output & Vinyl Studio
                              SizedBox(
                                width: double.infinity,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Player Appearance',
                                      textAlign: TextAlign.center,
                                      style: glassTheme.textTheme.titleLarge
                                          ?.copyWith(
                                        color: fg,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 18.5,
                                        letterSpacing: -0.25,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      activeAppearance.subtitle,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: glassTheme.textTheme.bodySmall
                                          ?.copyWith(
                                        color: muted,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              const MusicPlayerAppearanceSelector(
                                showInPlayerControls: true,
                              ),
                            ],
                          ),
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
                          key: const Key('now_playing_modal_close_button'),
                          splashColor: fg.withAlpha(20),
                          highlightColor: fg.withAlpha(12),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onClose();
                          },
                          child: SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: Center(
                              child: Text(
                                'Done',
                                style: glassTheme.textTheme.titleMedium
                                    ?.copyWith(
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
      ),
    );
  }
}
