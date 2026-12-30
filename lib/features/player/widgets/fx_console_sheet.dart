import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/models/audio_fx_state.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/cover_color_extractor.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/inline_svg_icons.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../deck/widgets/sound_lab_minimal_widgets.dart';
import 'autoeq_calibration_card.dart';
import 'quality_picker_sheet.dart';
import 'spatial_audio_services_widgets.dart';

const String _kFontFamily = 'Urbanist';
const Color _kChampagne = Color(0xFFEBDDC3);
const Color _kEmerald = Color(0xFF4ADE80);

/// Shared cached GPU blur filter matching [PlayerAppearancePanel].
final ui.ImageFilter _kFxModalGlassBlur =
    ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28);

/// Clean frosted-glass ink & surface tokens matching [PlayerAppearancePanel]
/// (zero blurred text shadows for crisp typography and 60/120fps scrolling).
class _FxGlassInk {
  const _FxGlassInk({
    required this.isDark,
    required this.fg,
    required this.muted,
    required this.hairline,
    required this.cardBg,
    required this.cardBorder,
    required this.pillBg,
    required this.pillBorder,
  });

  factory _FxGlassInk.of(bool isDark) {
    return _FxGlassInk(
      isDark: isDark,
      fg: isDark ? Colors.white : const Color(0xFF0E1015),
      muted: isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863),
      hairline:
          isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18),
      cardBg: isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(9),
      cardBorder:
          isDark ? Colors.white.withAlpha(26) : Colors.black.withAlpha(16),
      pillBg: isDark ? Colors.white.withAlpha(15) : Colors.black.withAlpha(9),
      pillBorder:
          isDark ? Colors.white.withAlpha(28) : Colors.black.withAlpha(16),
    );
  }

  final bool isDark;
  final Color fg;
  final Color muted;
  final Color hairline;
  final Color cardBg;
  final Color cardBorder;
  final Color pillBg;
  final Color pillBorder;
}

/// Floating frosted-glass **Sound Presets & FX** modal matching
/// [PlayerAppearancePanel] in shell optics, dimensions, centered header,
/// soft inner cards, and seamless edge-to-edge Done footer bar.
///
/// Intentionally does not watch `audioFxProvider` at the shell root so tapping
/// presets, quality, AutoEQ, or spatial audio never rebuilds the `BackdropFilter`
/// or outer modal chrome.
class FxConsoleFloatingModal extends StatelessWidget {
  const FxConsoleFloatingModal({
    required this.onClose,
    this.track,
    this.atmosphere,
    this.accent,
    super.key,
  });

  final VoidCallback onClose;
  final MediaTrack? track;
  final CoverAtmosphere? atmosphere;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = _FxGlassInk.of(isDark);
    const modalRadius = BorderRadius.all(Radius.circular(16));

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = screenSize.height - safePad.top - safePad.bottom;
    final modalWidth = math.min(400.0, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      320.0,
      math.min(math.min(usableH * 0.84, 650.0), usableH - 40.0),
    );

    final baseTheme = Theme.of(context);
    final glassTokens = tokens.copyWith(
      ink: ink.fg,
      inkMuted: ink.muted,
      surfaceHigh: ink.cardBg,
      border: ink.hairline,
    );
    TextStyle? crispStyle(TextStyle? style, {bool isMuted = false}) {
      if (style == null) return null;
      return style.copyWith(color: isMuted ? ink.muted : ink.fg);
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

    final subtitleText = track != null
        ? '${context.musicTitle(track!.title)} · ${context.musicArtist(track!.artist)}'
        : 'DSP macros, AutoEQ & spatial stage';

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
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
              filter: _kFxModalGlassBlur,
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
                child: Theme(
                  data: glassTheme,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: RepaintBoundary(
                          child: SingleChildScrollView(
                            key: const Key('fx_console_panel_list'),
                            physics: const ClampingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Clean optically centered header matching Player Appearance
                                SizedBox(
                                  width: double.infinity,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 34,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'Sound Presets & FX',
                                              textAlign: TextAlign.center,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: glassTheme
                                                  .textTheme.titleLarge
                                                  ?.copyWith(
                                                color: ink.fg,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 18.5,
                                                letterSpacing: -0.25,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              subtitleText,
                                              textAlign: TextAlign.center,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: glassTheme
                                                  .textTheme.bodySmall
                                                  ?.copyWith(
                                                color: ink.muted,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Positioned(
                                        right: 0,
                                        child: _FxHeaderResetButton(
                                          ink: ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                FxConsolePanel(
                                  atmosphere: atmosphere,
                                  accent: accent,
                                  onLiquidGlass: true,
                                  scrollable: false,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // Seamless edge-to-edge Done footer bar matching Player Appearance
                      Divider(
                        height: 0.65,
                        thickness: 0.65,
                        color: ink.hairline,
                      ),
                      Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          key: const Key('now_playing_modal_close_button'),
                          splashColor: ink.fg.withAlpha(20),
                          highlightColor: ink.fg.withAlpha(12),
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
                                style:
                                    glassTheme.textTheme.titleMedium?.copyWith(
                                  color: ink.fg,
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

class _FxHeaderResetButton extends ConsumerWidget {
  const _FxHeaderResetButton({required this.ink});

  final _FxGlassInk ink;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canReset = ref.watch(
      audioFxProvider.select(
        (fx) =>
            fx.masterBypass ||
            fx.customMode ||
            fx.activeMacro != VibeMacro.original ||
            fx.spatialAudioService != SpatialAudioService.off ||
            fx.isEqActive,
      ),
    );
    if (!canReset) return const SizedBox.shrink();

    return Tooltip(
      message: 'Reset all FX',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('fx_console_header_reset_button'),
          customBorder: const CircleBorder(),
          splashColor: ink.fg.withAlpha(20),
          onTap: () {
            HapticFeedback.lightImpact();
            ref.read(audioFxProvider.notifier).resetAllFx();
          },
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ink.pillBg,
              border: Border.all(color: ink.pillBorder, width: 0.65),
            ),
            child: Center(
              child: Icon(
                Icons.restart_alt_rounded,
                size: 16,
                color: ink.fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sound Presets & FX Console with granular Riverpod `.select(...)` sections,
/// live DSP signal status strip, 2-column Studio Patch Macros, Stream Quality
/// selector, Headphone AutoEQ calibration, and Spatial Audio Services.
class FxConsolePanel extends StatelessWidget {
  const FxConsolePanel({
    this.atmosphere,
    this.accent,
    this.onLiquidGlass = false,
    this.scrollable = true,
    this.padding,
    super.key,
  });

  final CoverAtmosphere? atmosphere;
  final Color? accent;
  final bool onLiquidGlass;
  final bool scrollable;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isMinx = tokens.isMinxM3e;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final ink = _FxGlassInk.of(isDark);
    final effectiveAccent = accent ??
        (isMinx
            ? (MinxPalette.isExpressive(context)
                ? MinxPalette.expressivePrimary(context)
                : (isDark ? _kChampagne : tokens.accent))
            : (isDark ? _kChampagne : tokens.accent));

    final cardBg = onLiquidGlass
        ? ink.cardBg
        : (isMinx
            ? MinxM3ePlayerPalette.sheetCardFill(context)
            : (isDark ? Colors.white.withAlpha(16) : tokens.surface));
    final cardBorder = onLiquidGlass
        ? ink.cardBorder
        : (isMinx
            ? MinxM3ePlayerPalette.border(context)
            : (isDark
                ? Colors.white.withAlpha(28)
                : SoundLabMinimalPalette.hairline(context)));

    final sections = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 0. Compact Active DSP Signal Strip
        _SignalStatusSection(
          ink: ink,
          cardBg: cardBg,
          borderColor: cardBorder,
          accent: effectiveAccent,
          showInlineReset: !onLiquidGlass,
        ),

        const SizedBox(height: 12),

        // 1. Studio Patch Macros Grid (2-Column Soft Frosted Tiles)
        _StudioMacrosSection(
          ink: ink,
          cardBg: cardBg,
          cardBorder: cardBorder,
          accent: effectiveAccent,
        ),

        const SizedBox(height: 12),

        // 2. Independent Equalizer Presets Strip (never alters Sound Effects)
        _EqualizerPresetsSection(
          ink: ink,
          accent: effectiveAccent,
        ),

        const SizedBox(height: 12),

        // 3. Stream Quality Card
        _StreamQualitySection(
          ink: ink,
          cardBg: cardBg,
          cardBorder: cardBorder,
          accent: effectiveAccent,
        ),

        const SizedBox(height: 12),

        // 3. AutoEQ Calibration (6,290+ Offline Headphone & IEM Index)
        AutoEqCalibrationCard(
          key: const Key('fx_console_autoeq_card'),
          cardBg: cardBg,
          isDark: isDark,
          fg: ink.fg,
          muted: ink.muted,
          hairline: cardBorder,
        ),

        const SizedBox(height: 12),

        // 4. Spatial Audio Services Card
        _SpatialAudioSection(
          ink: ink,
          cardBg: cardBg,
          cardBorder: cardBorder,
          accent: effectiveAccent,
        ),
      ],
    );

    if (!scrollable) {
      return padding != null
          ? Padding(padding: padding!, child: sections)
          : sections;
    }

    return SingleChildScrollView(
      key: const Key('fx_console_panel_list'),
      physics: SkiftScrollPhysics.sheet,
      padding: padding ?? const EdgeInsets.only(top: 4, bottom: 24),
      child: sections,
    );
  }
}

class _SignalStatusSection extends ConsumerWidget {
  const _SignalStatusSection({
    required this.ink,
    required this.cardBg,
    required this.borderColor,
    required this.accent,
    required this.showInlineReset,
  });

  final _FxGlassInk ink;
  final Color cardBg;
  final Color borderColor;
  final Color accent;
  final bool showInlineReset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(
      audioFxProvider.select(
        (fx) => (
          masterBypass: fx.masterBypass,
          customMode: fx.customMode,
          activeMacro: fx.activeMacro,
          quality: fx.quality,
          spatialAudioService: fx.spatialAudioService,
          isAutoEqActive: fx.isAutoEqActive,
          isEqActive: fx.isEqActive,
          eqPresetLabel: fx.activeEqPresetLabel,
          hasNonFlatEq: fx.isEqCustom ||
              fx.activeSavedPresetId != null ||
              fx.eqPreset != EqPreset.flat,
        ),
      ),
    );
    final fxCtrl = ref.read(audioFxProvider.notifier);
    final canReset = showInlineReset &&
        (status.masterBypass ||
            status.customMode ||
            status.activeMacro != VibeMacro.original ||
            status.spatialAudioService != SpatialAudioService.off ||
            status.isEqActive);

    final isDark = ink.isDark;
    final active = !status.masterBypass;
    final statusColor = active ? _kEmerald : SkiftPalette.coralRed;
    final spatialTag = status.spatialAudioService.isActive
        ? status.spatialAudioService.shortLabel
        : 'Stereo';
    final eqTag = status.hasNonFlatEq ? ' · ${status.eqPresetLabel}' : '';
    final chainText = status.masterBypass
        ? 'Direct passthrough · All DSP bypassed'
        : '${status.customMode ? 'Custom' : status.activeMacro.label}$eqTag · ${status.quality.shortLabel} · $spatialTag'
            '${status.isAutoEqActive ? ' · AutoEQ' : ''}';

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? statusColor.withAlpha(active ? 84 : 120)
                : borderColor,
            width: 0.65,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: statusColor.withAlpha(isDark ? 32 : 22),
                border: Border.all(
                  color: statusColor.withAlpha(isDark ? 88 : 68),
                  width: 0.6,
                ),
              ),
              child: Center(
                child: Icon(
                  active ? Icons.equalizer_rounded : Icons.power_off_rounded,
                  size: 16,
                  color: isDark ? statusColor : ink.fg,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    active ? 'DSP Engine Active' : 'DSP Bypassed',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      fontFamily: _kFontFamily,
                      color: active ? ink.fg : SkiftPalette.coralRed,
                      fontSize: 13.0,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  Text(
                    chainText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      fontFamily: _kFontFamily,
                      fontSize: 11.0,
                      fontWeight: FontWeight.w500,
                      color: ink.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (canReset) ...[
              const SizedBox(width: 6),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.lightImpact();
                  fxCtrl.resetAllFx();
                },
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ink.pillBg,
                    border: Border.all(color: ink.pillBorder, width: 0.6),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.restart_alt_rounded,
                      size: 15,
                      color: ink.fg,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.mediumImpact();
                fxCtrl.toggleMasterBypass();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: active
                      ? (isDark ? Colors.white.withAlpha(235) : ink.fg)
                      : SkiftPalette.coralRed.withAlpha(isDark ? 42 : 26),
                  borderRadius: BorderRadius.circular(999),
                  border: active
                      ? null
                      : Border.all(
                          color: SkiftPalette.coralRed.withAlpha(140),
                          width: 0.65,
                        ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.power_settings_new_rounded,
                      size: 13,
                      color: active
                          ? (isDark ? const Color(0xFF0D0E14) : Colors.white)
                          : SkiftPalette.coralRed,
                    ),
                    const SizedBox(width: 3.5),
                    Text(
                      active ? 'ON' : 'OFF',
                      style: SkiftTheme.mono(
                        color: active
                            ? (isDark ? const Color(0xFF0D0E14) : Colors.white)
                            : SkiftPalette.coralRed,
                        size: 8.6,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudioMacrosSection extends ConsumerWidget {
  const _StudioMacrosSection({
    required this.ink,
    required this.cardBg,
    required this.cardBorder,
    required this.accent,
  });

  final _FxGlassInk ink;
  final Color cardBg;
  final Color cardBorder;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final macroState = ref.watch(
      audioFxProvider.select(
        (fx) => (
          masterBypass: fx.masterBypass,
          customMode: fx.customMode,
          activeMacro: fx.activeMacro,
          isEqActive: fx.isEqActive,
        ),
      ),
    );
    final fxCtrl = ref.read(audioFxProvider.notifier);

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _FxSectionHeader(
            title: 'STUDIO PATCH MACROS',
            trailingText: macroState.masterBypass
                ? 'Bypassed'
                : (macroState.customMode
                    ? 'Custom'
                    : macroState.activeMacro.label),
            accent: accent,
            ink: ink,
            isAlert: macroState.masterBypass,
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 7.0;
              final cardWidth = (constraints.maxWidth - spacing) / 2;
              return Wrap(
                key: const Key('fx_console_presets_grid'),
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final macro in VibeMacro.values)
                    SizedBox(
                      width: cardWidth,
                      child: _SoundPresetCard(
                        key: Key('fx_console_preset_${macro.id}'),
                        macro: macro,
                        selected: !macroState.customMode &&
                            macroState.activeMacro == macro,
                        ink: ink,
                        cardBg: cardBg,
                        cardBorder: cardBorder,
                        accent: accent,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          fxCtrl.selectMacro(macro);
                        },
                      ),
                    ),
                  SizedBox(
                    width: constraints.maxWidth,
                    child: _CustomPresetCard(
                      key: const Key('fx_console_preset_custom'),
                      activeMacro: macroState.activeMacro,
                      isEqActive: macroState.isEqActive,
                      selected: macroState.customMode,
                      ink: ink,
                      cardBg: cardBg,
                      cardBorder: cardBorder,
                      accent: accent,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        fxCtrl.selectCustomMode();
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _EqualizerPresetsSection extends ConsumerWidget {
  const _EqualizerPresetsSection({
    required this.ink,
    required this.accent,
  });

  final _FxGlassInk ink;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eqState = ref.watch(
      audioFxProvider.select(
        (fx) => (
          eqMode: fx.eqMode,
          eqPreset: fx.eqPreset,
          isEqCustom: fx.isEqCustom,
          boomBoxBassPlus: fx.boomBoxBassPlus,
          activeSavedPresetId: fx.activeSavedPresetId,
          activeEqPresetLabel: fx.activeEqPresetLabel,
          eqPreviewGains10: fx.eqPreviewGains10,
          savedPresets: fx.savedPresets,
        ),
      ),
    );
    final fxCtrl = ref.read(audioFxProvider.notifier);
    final restBuiltIns = EqPreset.values
        .where((p) => p != EqPreset.flat)
        .toList(growable: false);
    final cards = <Widget>[
      if (eqState.isEqCustom)
        SoundLabEqPresetCard.custom(
          key: const Key('fx_console_eq_preset_custom'),
          gains: eqState.eqPreviewGains10,
          selected: true,
          accent: accent,
          onTap: () {},
        ),
      SoundLabEqPresetCard(
        key: const Key('fx_console_eq_preset_flat'),
        preset: EqPreset.flat,
        selected: !eqState.isEqCustom &&
            eqState.activeSavedPresetId == null &&
            eqState.eqMode == EqMode.graphic &&
            eqState.eqPreset == EqPreset.flat,
        accent: accent,
        onTap: () => fxCtrl.applyEqPreset(EqPreset.flat),
      ),
      for (final saved in eqState.savedPresets)
        SoundLabEqPresetCard.saved(
          key: Key('fx_console_eq_saved_${saved.id}'),
          preset: saved,
          selected:
              !eqState.isEqCustom && eqState.activeSavedPresetId == saved.id,
          accent: accent,
          onTap: () => fxCtrl.applyCustomPreset(saved),
        ),
      for (final preset in restBuiltIns)
        SoundLabEqPresetCard(
          key: Key('fx_console_eq_preset_${preset.id}'),
          preset: preset,
          selected: !eqState.isEqCustom &&
              eqState.activeSavedPresetId == null &&
              eqState.eqMode == EqMode.graphic &&
              eqState.eqPreset == preset,
          accent: accent,
          onTap: () => fxCtrl.applyEqPreset(preset),
        ),
    ];

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _FxSectionHeader(
            title: 'EQUALIZER PRESETS',
            trailingText: eqState.boomBoxBassPlus
                ? 'Locked by BoomBox Bass+'
                : eqState.activeEqPresetLabel,
            accent: accent,
            ink: ink,
          ),
          const SizedBox(height: 6),
          IgnorePointer(
            ignoring: eqState.boomBoxBassPlus,
            child: Opacity(
              opacity: eqState.boomBoxBassPlus ? 0.38 : 1.0,
              child: SizedBox(
                height: 36,
                child: ListView.separated(
                  key: const Key('fx_console_eq_presets_strip'),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: cards.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, index) => cards[index],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StreamQualitySection extends ConsumerWidget {
  const _StreamQualitySection({
    required this.ink,
    required this.cardBg,
    required this.cardBorder,
    required this.accent,
  });

  final _FxGlassInk ink;
  final Color cardBg;
  final Color cardBorder;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quality = ref.watch(audioFxProvider.select((fx) => fx.quality));
    final fxCtrl = ref.read(audioFxProvider.notifier);

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _FxSectionHeader(
            title: 'STREAM QUALITY',
            trailingText: quality.shortLabel,
            accent: accent,
            ink: ink,
          ),
          const SizedBox(height: 6),
          _GlassSectionCard(
            cardBg: cardBg,
            borderColor: cardBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  quality.specLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontFamily: _kFontFamily,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w500,
                    color: ink.muted,
                  ),
                ),
                const SizedBox(height: 8),
                SoundLabCapsuleSegment<StreamQuality>(
                  items: StreamQuality.values,
                  selected: quality,
                  labelOf: (q) => q.shortLabel,
                  onSelected: fxCtrl.setQuality,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SpatialAudioSection extends ConsumerWidget {
  const _SpatialAudioSection({
    required this.ink,
    required this.cardBg,
    required this.cardBorder,
    required this.accent,
  });

  final _FxGlassInk ink;
  final Color cardBg;
  final Color cardBorder;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(
      audioFxProvider.select((fx) => fx.spatialAudioService),
    );
    final fxCtrl = ref.read(audioFxProvider.notifier);
    final isDark = ink.isDark;

    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'SPATIAL AUDIO SERVICES',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(
                      fontFamily: _kFontFamily,
                      color: ink.muted,
                      fontSize: 11.0,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.45,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  key: const Key('fx_console_open_audio_services_sheet'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    QualityPickerSheet.show(context);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        service.isActive ? '${service.shortLabel} · All' : 'All',
                        style: context.text.labelSmall?.copyWith(
                          fontFamily: _kFontFamily,
                          color: isDark ? accent : ink.fg,
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 1),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 14,
                        color: isDark ? accent : ink.fg,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          _GlassSectionCard(
            key: const Key('fx_console_audio_services_card'),
            cardBg: cardBg,
            borderColor: cardBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Shapes stage before EQ · independent of streaming bitrate.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    fontFamily: _kFontFamily,
                    fontSize: 11.0,
                    color: ink.muted,
                  ),
                ),
                const SizedBox(height: 8),
                CompactAudioServicesStrip(
                  selectedService: service,
                  onSelectService: fxCtrl.setSpatialAudioService,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassSectionCard extends StatelessWidget {
  const _GlassSectionCard({
    required this.cardBg,
    required this.borderColor,
    required this.child,
    super.key,
  });

  final Color cardBg;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 0.65),
      ),
      child: child,
    );
  }
}

class _FxSectionHeader extends StatelessWidget {
  const _FxSectionHeader({
    required this.title,
    required this.trailingText,
    required this.accent,
    required this.ink,
    this.isAlert = false,
  });

  final String title;
  final String trailingText;
  final Color accent;
  final _FxGlassInk ink;
  final bool isAlert;

  @override
  Widget build(BuildContext context) {
    final trailingColor = isAlert
        ? SkiftPalette.coralRed
        : (ink.isDark ? accent : ink.fg);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall?.copyWith(
                fontFamily: _kFontFamily,
                color: ink.muted,
                fontSize: 11.0,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.45,
              ),
            ),
          ),
          if (trailingText.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              trailingText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(
                fontFamily: _kFontFamily,
                color: trailingColor,
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SoundPresetCard extends StatelessWidget {
  const _SoundPresetCard({
    required this.macro,
    required this.selected,
    required this.ink,
    required this.cardBg,
    required this.cardBorder,
    required this.accent,
    required this.onTap,
    super.key,
  });

  final VibeMacro macro;
  final bool selected;
  final _FxGlassInk ink;
  final Color cardBg;
  final Color cardBorder;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = ink.isDark;
    final iconTileBg = selected
        ? (isDark ? Colors.white.withAlpha(235) : ink.fg)
        : ink.pillBg;
    final iconFg = selected
        ? (isDark ? const Color(0xFF0D0E14) : Colors.white)
        : ink.fg;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? accent.withAlpha(38) : accent.withAlpha(24))
                : cardBg,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected
                  ? accent.withAlpha(isDark ? 175 : 155)
                  : cardBorder,
              width: selected ? 0.95 : 0.65,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: iconTileBg,
                    borderRadius: BorderRadius.circular(9),
                    border: selected
                        ? null
                        : Border.all(color: ink.pillBorder, width: 0.55),
                  ),
                  child: Center(
                    child: buildInlineOrAssetSvg(
                      macro.svgAsset,
                      key: Key('fx_console_svg_${macro.id}'),
                      size: 15,
                      colorFilter: ColorFilter.mode(iconFg, BlendMode.srcIn),
                    ),
                  ),
                ),
                const SizedBox(width: 8.5),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        macro.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          fontFamily: _kFontFamily,
                          fontSize: 12.2,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: ink.fg,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        macro.shortBadge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelSmall?.copyWith(
                          fontFamily: _kFontFamily,
                          color: selected
                              ? (isDark ? accent : ink.fg)
                              : ink.muted,
                          fontSize: 9.8,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 5),
                  Icon(
                    Icons.check_rounded,
                    size: 16.5,
                    color: isDark ? accent : ink.fg,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomPresetCard extends StatelessWidget {
  const _CustomPresetCard({
    required this.activeMacro,
    required this.isEqActive,
    required this.selected,
    required this.ink,
    required this.cardBg,
    required this.cardBorder,
    required this.accent,
    required this.onTap,
    super.key,
  });

  final VibeMacro activeMacro;
  final bool isEqActive;
  final bool selected;
  final _FxGlassInk ink;
  final Color cardBg;
  final Color cardBorder;
  final Color accent;
  final VoidCallback onTap;

  String _subtitle() {
    if (!selected) {
      return 'PRESETS + EQ & FX';
    }
    final hasBaseMacro = activeMacro != VibeMacro.original;
    if (hasBaseMacro && isEqActive) {
      return '${activeMacro.label.toUpperCase()} + EQ';
    }
    if (hasBaseMacro) {
      return '${activeMacro.label.toUpperCase()} · CUSTOM';
    }
    if (isEqActive) {
      return 'CUSTOM EQ CURVE';
    }
    return 'CUSTOM FX MIX';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ink.isDark;
    final iconTileBg = selected
        ? (isDark ? Colors.white.withAlpha(235) : ink.fg)
        : ink.pillBg;
    final iconFg = selected
        ? (isDark ? const Color(0xFF0D0E14) : Colors.white)
        : ink.fg;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? accent.withAlpha(38) : accent.withAlpha(24))
                : cardBg,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected
                  ? accent.withAlpha(isDark ? 175 : 155)
                  : cardBorder,
              width: selected ? 0.95 : 0.65,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10.5, vertical: 8.5),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: iconTileBg,
                    borderRadius: BorderRadius.circular(9),
                    border: selected
                        ? null
                        : Border.all(color: ink.pillBorder, width: 0.55),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.tune_rounded,
                      size: 15.5,
                      color: iconFg,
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
                        'Custom',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          fontFamily: _kFontFamily,
                          fontSize: 12.4,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: ink.fg,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _subtitle(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SkiftTheme.mono(
                          color: selected
                              ? (isDark ? accent : ink.fg)
                              : ink.muted,
                          size: 8.4,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  selected ? 'ACTIVE' : 'CONFIGURE',
                  style: SkiftTheme.mono(
                    color: selected ? (isDark ? accent : ink.fg) : ink.muted,
                    size: 8.4,
                    weight: FontWeight.w800,
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 5),
                  Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: isDark ? accent : ink.fg,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
