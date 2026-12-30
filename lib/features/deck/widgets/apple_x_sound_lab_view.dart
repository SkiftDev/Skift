import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/audio_fx_state.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/skift_floating_more_modal.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../player/widgets/connect_device_sheet.dart';
import '../../shell/widgets/apple_x_dock.dart';
import 'eq_preset_sheet.dart';
import 'skift_eq_widgets.dart' show RotaryDialAngularTracker;
import 'sound_lab_minimal_widgets.dart';
import 'sound_tuning_screen.dart';
import 'studio_fx_controls.dart';
import 'studio_module_svg_icons.dart';

/// Descriptor for one DSP tool row rendered in [AppleXSoundLabView], staying
/// directly coupled to [DeckScreen]'s dedicated studio tool sections.
class AppleXSoundLabModuleItem {
  const AppleXSoundLabModuleItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.statusLabel,
    required this.glyph,
    required this.accent,
    required this.isActive,
    required this.onTap,
  });

  final String id;
  final String title;
  final String subtitle;
  final String statusLabel;
  final StudioModuleGlyph glyph;
  final Color accent;
  final bool isActive;
  final VoidCallback onTap;
}

/// 2026 AppleX **Sound Lab** view.
///
/// Full-bleed OLED black (dark) / crisp iOS light canvas with Liquid Glass
/// header controls, live monochrome 10-band EQ hero deck, instant preset pills,
/// studio quick-macro rotary controls, and categorized inset-grouped DSP tools
/// accented in plain white (dark) / deep ink (light) with zero cream ivory.
class AppleXSoundLabView extends StatelessWidget {
  const AppleXSoundLabView({
    super.key,
    required this.fx,
    required this.modules,
    required this.qualityBadge,
    required this.scrollController,
    required this.physics,
    required this.onToggleBypass,
    required this.onOpenQualityPicker,
    required this.onToggleAbSlot,
    required this.onCopyAbSlot,
    required this.onToggleLimiter,
    required this.onToggleMonoDownmix,
    required this.onToggleEqMode,
    required this.onSavePreset,
    required this.onOpenEqualizer,
    required this.onOpenFullscreenEq,
    required this.onOpenVibePresets,
    required this.onOpenEqPresets,
    required this.onApplyEqPreset,
    required this.onApplySavedPreset,
    required this.onDeleteSavedPreset,
    required this.onSetBassGainDb,
    required this.onSetTrebleGainDb,
    required this.onSetReverbWet,
    required this.onSetPitchSemitones,
    required this.onResetQuickControls,
    required this.onResetAll,
  });

  final AudioFxState fx;
  final List<AppleXSoundLabModuleItem> modules;
  final String qualityBadge;
  final ScrollController scrollController;
  final ScrollPhysics physics;
  final ValueChanged<bool> onToggleBypass;
  final VoidCallback onOpenQualityPicker;
  final VoidCallback onToggleAbSlot;
  final VoidCallback onCopyAbSlot;
  final VoidCallback onToggleLimiter;
  final VoidCallback onToggleMonoDownmix;
  final VoidCallback onToggleEqMode;
  final VoidCallback onSavePreset;
  final VoidCallback onOpenEqualizer;
  final VoidCallback onOpenFullscreenEq;
  final VoidCallback onOpenVibePresets;
  final VoidCallback onOpenEqPresets;
  final ValueChanged<EqPreset> onApplyEqPreset;
  final ValueChanged<CustomFxPreset> onApplySavedPreset;
  final ValueChanged<CustomFxPreset> onDeleteSavedPreset;
  final ValueChanged<double> onSetBassGainDb;
  final ValueChanged<double> onSetTrebleGainDb;
  final ValueChanged<double> onSetReverbWet;
  final ValueChanged<double> onSetPitchSemitones;
  final VoidCallback onResetQuickControls;
  final VoidCallback onResetAll;

  String _formatSignedDb(double db) {
    if (db.abs() < 0.05) return '0.0 dB';
    return '${db > 0 ? '+' : ''}${db.toStringAsFixed(1)} dB';
  }

  void _openMoreMenu(BuildContext context) {
    HapticFeedback.selectionClick();
    final copyLabel =
        fx.isSlotB ? 'Copy Slot B → Slot A' : 'Copy Slot A → Slot B';
    final isParametric = fx.eqMode == EqMode.parametric;
    showSkiftFloatingMoreModal<void>(
      context,
      barrierLabel: 'Sound Lab options',
      builder: (sheetCtx) => SkiftFloatingMoreModal(
        maxWidth: 290,
        children: [
          SkiftFloatingMoreItem(
            icon: Icons.compare_arrows_rounded,
            label: copyLabel,
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onCopyAbSlot();
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.import_export_rounded,
            label: 'Import / Export EQ',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              EqPresetSheet.show(context);
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.speaker_group_outlined,
            label: 'Audio Output Device',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              ConnectDeviceSheet.show(context);
            },
          ),
          const SkiftFloatingMoreDivider(),
          SkiftFloatingMoreItem(
            icon: Icons.tune_rounded,
            label: isParametric
                ? 'Switch to Graphic EQ'
                : 'Switch to Parametric EQ',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onToggleEqMode();
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.shield_outlined,
            label: fx.limiterEnabled ? 'Limiter · On' : 'Limiter · Off',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onToggleLimiter();
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.surround_sound_outlined,
            label: fx.monoDownmix ? 'Mono Check · On' : 'Mono Check · Off',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onToggleMonoDownmix();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? Colors.black : Colors.white;
    final surface = dark ? const Color(0xFF1C1C1E) : const Color(0xFFF5F5F7);
    final elevated = dark ? const Color(0xFF28282B) : const Color(0xFFEBEBF0);
    final ink = dark ? Colors.white : const Color(0xFF0E1217);
    final muted = dark ? const Color(0xFF9A9AA2) : const Color(0xFF63636A);
    final divider =
        dark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    // Plain white primary accent inside Lab (no classic cream ivory).
    final accent = dark ? Colors.white : const Color(0xFF0E1217);
    final onAccent = dark ? Colors.black : Colors.white;
    final activeGreen = SoundLabMinimalPalette.switchAccent(context);
    final tokens = context.tokens;
    final safe = MediaQuery.paddingOf(context);

    final bypassed = fx.masterBypass;
    final activeCount = fx.activeModuleCount;
    final hasMacroChanges = fx.bassGainDb.abs() >= 0.05 ||
        fx.trebleGainDb.abs() >= 0.05 ||
        fx.reverbWet >= 0.01 ||
        fx.pitchSemitones.abs() >= 0.05;

    final eqModules = modules
        .where(
          (m) =>
              m.id == 'eq' ||
              m.id == 'system_eq' ||
              m.id == 'autoeq' ||
              m.id == 'tone',
        )
        .toList(growable: false);
    final spaceModules = modules
        .where(
          (m) =>
              m.id == 'spatial' ||
              m.id == 'reverb' ||
              m.id == 'delay' ||
              m.id == 'stutter',
        )
        .toList(growable: false);
    final dynamicsModules = modules
        .where(
          (m) =>
              m.id == 'compressor' ||
              m.id == 'drive' ||
              m.id == 'tempo' ||
              m.id == 'pitch',
        )
        .toList(growable: false);

    final vibeValue = fx.customMode
        ? (fx.activeMacro == VibeMacro.original
            ? 'Custom'
            : 'Custom · ${fx.activeMacro.label}')
        : fx.activeMacro.label;
    final vibeActive = fx.customMode || fx.activeMacro != VibeMacro.original;
    final eqActive = fx.isEqCustom ||
        fx.activeSavedPresetId != null ||
        fx.eqPreset != EqPreset.flat;

    return ColoredBox(
      key: const Key('apple_x_sound_lab_view'),
      color: bg,
      child: ListView(
        key: const Key('sound_lab_root'),
        controller: scrollController,
        primary: false,
        physics: physics,
        padding: EdgeInsets.fromLTRB(
          16,
          safe.top + 12,
          16,
          safe.bottom + 196,
        ),
        children: [
          // 1. Editorial AppleX Header + Glass Pills
          Row(
            key: const Key('apple_x_lab_header'),
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Sound Lab',
                      key: const Key('apple_x_lab_title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 33,
                        height: 1.05,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.9,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      bypassed
                          ? 'Bypassed · Direct output'
                          : (activeCount > 0
                              ? '$activeCount active · ${fx.activeEqPresetLabel}'
                              : 'Studio DSP · ${fx.activeEqPresetLabel}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _AppleXHeaderPill(
                key: const Key('lab_quality_cycle_button'),
                label: qualityBadge,
                dark: dark,
                ink: activeGreen,
                onTap: onOpenQualityPicker,
              ),
              const SizedBox(width: 7),
              _AppleXHeaderPill(
                key: const Key('lab_ab_compare_button'),
                label: fx.isSlotB ? 'B' : 'A',
                highlighted: fx.isSlotB,
                dark: dark,
                ink: ink,
                accent: activeGreen,
                onAccent: Colors.black,
                tooltip: fx.isSlotB ? 'Active Slot B' : 'Active Slot A',
                onTap: onToggleAbSlot,
              ),
              const SizedBox(width: 7),
              Semantics(
                button: true,
                label: 'Sound Lab options',
                child: GestureDetector(
                  key: const Key('apple_x_lab_more_btn'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openMoreMenu(context),
                  child: AppleXGlassCapsule(
                    borderRadius: BorderRadius.circular(999),
                    dark: dark,
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Center(
                        child: Icon(
                          CupertinoIcons.ellipsis,
                          size: 20,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 2. Hero Signal Deck (Engine Power + Live EQ Curve + Quick Actions)
          Container(
            key: const Key('apple_x_lab_hero_card'),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: dark
                    ? Colors.white.withAlpha(bypassed ? 18 : 30)
                    : Colors.black.withAlpha(14),
                width: 0.75,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: bypassed
                            ? elevated
                            : activeGreen.withAlpha(dark ? 34 : 24),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: bypassed
                              ? divider
                              : activeGreen.withAlpha(dark ? 96 : 64),
                          width: 0.6,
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
                              color: bypassed ? muted : activeGreen,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            bypassed ? 'BYPASSED' : 'ENGINE LIVE',
                            style: SkiftTheme.mono(
                              color: bypassed ? muted : activeGreen,
                              size: 10.2,
                              weight: FontWeight.w700,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        bypassed
                            ? 'Audio plays unprocessed'
                            : 'Slot ${fx.isSlotB ? 'B' : 'A'} · ${fx.quality.shortLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.2,
                          fontWeight: FontWeight.w500,
                          color: muted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SkiftLuxurySwitch(
                      key: const Key('lab_master_bypass_button'),
                      value: !bypassed,
                      activeColor: activeGreen,
                      semanticsLabel: 'Sound Lab Engine',
                      onChanged: (enabled) => onToggleBypass(!enabled),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                SoundLabEqLiveCurveCard(
                  bands: fx.activeGraphicGains,
                  preampDb: fx.preampDb,
                  presetLabel: fx.activeEqPresetLabel,
                  bypassed: bypassed,
                  accent: activeGreen,
                  onTap: onOpenEqualizer,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _AppleXActionPill(
                        label: 'Open Equalizer',
                        icon: Icons.equalizer_rounded,
                        bg: accent,
                        fg: onAccent,
                        onTap: onOpenEqualizer,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _AppleXActionPill(
                        key: const Key('lab_save_preset_button'),
                        label: 'Save Preset',
                        icon: CupertinoIcons.bookmark,
                        bg: elevated,
                        fg: ink,
                        onTap: onSavePreset,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: 'Full-screen equalizer',
                      child: GestureDetector(
                        key: const Key('apple_x_lab_fullscreen_eq_btn'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onOpenFullscreenEq();
                        },
                        child: Container(
                          width: 42,
                          height: 40,
                          decoration: BoxDecoration(
                            color: elevated,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.fullscreen_rounded,
                            size: 20,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 3. Quick EQ & Saved Presets Strip
          if (fx.boomBoxBassPlus) ...[
            Container(
              key: const Key('apple_x_eq_boombox_bass_plus_lock'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xffff8249).withAlpha(28),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xffff8249).withAlpha(130),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.lock_rounded,
                    size: 16,
                    color: Color(0xffff8249),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'EQ, Bass & Treble are disabled while Bass+ is active in BoomBox Mode.',
                      style: TextStyle(color: ink, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          IgnorePointer(
            ignoring: fx.boomBoxBassPlus,
            child: Opacity(
              opacity: fx.boomBoxBassPlus ? 0.38 : 1.0,
              child: SizedBox(
                key: const Key('apple_x_lab_preset_strip'),
                height: 36,
                child: ListView(
                  primary: false,
                  scrollDirection: Axis.horizontal,
                  physics: SkiftScrollPhysics.horizontal,
                  children: [
                    for (final saved in fx.savedPresets) ...[
                      _AppleXPresetChip(
                        label: saved.name,
                        saved: true,
                        selected: !fx.isEqCustom &&
                            fx.activeSavedPresetId == saved.id,
                        dark: dark,
                        surface: surface,
                        ink: ink,
                        accent: accent,
                        onAccent: onAccent,
                        onTap: () => onApplySavedPreset(saved),
                        onLongPress: () => onDeleteSavedPreset(saved),
                      ),
                      const SizedBox(width: 8),
                    ],
                    for (final preset in EqPreset.values) ...[
                      _AppleXPresetChip(
                        label: preset.label,
                        selected: !fx.isEqCustom &&
                            fx.activeSavedPresetId == null &&
                            fx.eqPreset == preset,
                        dark: dark,
                        surface: surface,
                        ink: ink,
                        accent: accent,
                        onAccent: onAccent,
                        onTap: () => onApplyEqPreset(preset),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // 4. Quick Tone & Space Controls Deck
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'QUICK CONTROLS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.45,
                      color: muted,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (hasMacroChanges)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onResetQuickControls();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: Text(
                      'Hold & turn · 2× tap reset',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: muted.withAlpha(185),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            key: const Key('lab_vst_knob_deck'),
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: divider, width: 0.7),
            ),
            child: Row(
              children: [
                Expanded(
                  child: IgnorePointer(
                    ignoring: fx.boomBoxBassPlus,
                    child: Opacity(
                      opacity: fx.boomBoxBassPlus ? 0.38 : 1.0,
                      child: _AppleXSmoothRotaryKnob(
                        key: const Key('vst_knob_bass'),
                        label: 'Bass',
                        valueText: _formatSignedDb(fx.bassGainDb),
                        value: fx.bassGainDb,
                        min: 0.0,
                        max: 15.0,
                        defaultValue: 0.0,
                        bipolar: false,
                        accent: activeGreen,
                        onChanged: onSetBassGainDb,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: IgnorePointer(
                    ignoring: fx.boomBoxBassPlus,
                    child: Opacity(
                      opacity: fx.boomBoxBassPlus ? 0.38 : 1.0,
                      child: _AppleXSmoothRotaryKnob(
                        key: const Key('vst_knob_treble'),
                        label: 'Treble',
                        valueText: _formatSignedDb(fx.trebleGainDb),
                        value: fx.trebleGainDb,
                        min: 0.0,
                        max: 15.0,
                        defaultValue: 0.0,
                        bipolar: false,
                        accent: tokens.accent,
                        onChanged: onSetTrebleGainDb,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _AppleXSmoothRotaryKnob(
                    key: const Key('vst_knob_reverb'),
                    label: 'Reverb',
                    valueText: '${(fx.reverbWet * 100).round()}%',
                    value: fx.reverbWet,
                    min: 0,
                    max: 1,
                    defaultValue: 0,
                    accent: SkiftPalette.electricViolet,
                    onChanged: onSetReverbWet,
                  ),
                ),
                Expanded(
                  child: _AppleXSmoothRotaryKnob(
                    key: const Key('vst_knob_pitch'),
                    label: 'Pitch',
                    valueText:
                        '${fx.pitchSemitones >= 0 ? '+' : ''}${fx.pitchSemitones.toStringAsFixed(1)}st',
                    value: fx.pitchSemitones,
                    min: -12,
                    max: 12,
                    defaultValue: 0,
                    bipolar: true,
                    accent: SkiftPalette.iceCyan,
                    onChanged: (v) =>
                        onSetPitchSemitones((v * 2).round() / 2.0),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 5. Personalize & Presets Inset Group
          _AppleXSectionHeading(label: 'TUNING & PRESETS', muted: muted),
          _AppleXLabGroup(
            surface: surface,
            divider: divider,
            children: [
              _AppleXLabRow(
                key: const Key('sound_tuning'),
                leading: _AppleXIconTile(
                  icon: Icons.hearing_rounded,
                  tint: ink,
                ),
                title: 'Personalize your sound',
                subtitle: 'Compare, tune and save a preset',
                ink: ink,
                muted: muted,
                onTap: () => SoundTuningScreen.show(context),
              ),
              _AppleXLabRow(
                key: const Key('lab_vibe_preset_row'),
                leading: _AppleXIconTile(
                  icon: Icons.graphic_eq_rounded,
                  tint: vibeActive ? activeGreen : ink,
                ),
                title: 'Sound Effects Preset',
                trailingValue: vibeValue,
                highlightValue: vibeActive,
                ink: ink,
                muted: muted,
                accent: activeGreen,
                onTap: onOpenVibePresets,
              ),
              _AppleXLabRow(
                key: const Key('lab_eq_preset_row'),
                leading: _AppleXIconTile(
                  icon: Icons.equalizer_rounded,
                  tint: eqActive ? activeGreen : ink,
                ),
                title: 'Equalizer Preset',
                trailingValue: fx.activeEqPresetLabel,
                highlightValue: eqActive,
                ink: ink,
                muted: muted,
                accent: activeGreen,
                onTap: onOpenEqPresets,
              ),
            ],
          ),

          // 6. Categorized DSP Tool Groups
          if (eqModules.isNotEmpty) ...[
            const SizedBox(height: 20),
            _AppleXSectionHeading(
              label: 'EQUALIZATION & CALIBRATION',
              muted: muted,
              trailing: _activeCountLabel(eqModules, bypassed),
              accent: activeGreen,
            ),
            _buildModuleGroup(
              items: eqModules,
              surface: surface,
              divider: divider,
              ink: ink,
              muted: muted,
            ),
          ],
          if (spaceModules.isNotEmpty) ...[
            const SizedBox(height: 20),
            _AppleXSectionHeading(
              label: 'SPACE & MOTION',
              muted: muted,
              trailing: _activeCountLabel(spaceModules, bypassed),
              accent: activeGreen,
            ),
            _buildModuleGroup(
              items: spaceModules,
              surface: surface,
              divider: divider,
              ink: ink,
              muted: muted,
            ),
          ],
          if (dynamicsModules.isNotEmpty) ...[
            const SizedBox(height: 20),
            _AppleXSectionHeading(
              label: 'DYNAMICS & CHARACTER',
              muted: muted,
              trailing: _activeCountLabel(dynamicsModules, bypassed),
              accent: activeGreen,
            ),
            _buildModuleGroup(
              items: dynamicsModules,
              surface: surface,
              divider: divider,
              ink: ink,
              muted: muted,
            ),
          ],

          // 7. Reset All Effects
          const SizedBox(height: 20),
          Material(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('lab_reset_all_fx_button'),
              onTap: () {
                HapticFeedback.mediumImpact();
                onResetAll();
              },
              splashFactory: NoSplash.splashFactory,
              highlightColor: ink.withAlpha(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.restart_alt_rounded, size: 18, color: ink),
                    const SizedBox(width: 8),
                    Text(
                      'Reset all effects',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String? _activeCountLabel(
    List<AppleXSoundLabModuleItem> items,
    bool bypassed,
  ) {
    if (bypassed) return null;
    final count = items.where((m) => m.isActive).length;
    return count > 0 ? '$count active' : null;
  }

  Widget _buildModuleGroup({
    required List<AppleXSoundLabModuleItem> items,
    required Color surface,
    required Color divider,
    required Color ink,
    required Color muted,
  }) {
    return _AppleXLabGroup(
      surface: surface,
      divider: divider,
      children: [
        for (final item in items)
          _AppleXLabRow(
            key: Key('sound_lab_tool_${item.id}'),
            leading: SizedBox(
              width: 28,
              height: 28,
              child: Center(
                child: StudioModuleSvgIcon(
                  item.glyph,
                  size: 20,
                  color: item.isActive ? item.accent : ink,
                ),
              ),
            ),
            title: item.title,
            subtitle: item.subtitle,
            trailingValue: item.statusLabel,
            highlightValue: item.isActive,
            ink: ink,
            muted: muted,
            accent: item.accent,
            onTap: item.onTap,
          ),
      ],
    );
  }
}

class _AppleXSectionHeading extends StatelessWidget {
  const _AppleXSectionHeading({
    required this.label,
    required this.muted,
    this.trailing,
    this.accent,
  });

  final String label;
  final Color muted;
  final String? trailing;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.45,
                color: muted,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Text(
              trailing!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.8,
                fontWeight: FontWeight.w600,
                color: accent ?? muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AppleXLabGroup extends StatelessWidget {
  const _AppleXLabGroup({
    required this.surface,
    required this.divider,
    required this.children,
  });

  final Color surface;
  final Color divider;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 0.5,
                thickness: 0.5,
                indent: 54,
                color: divider,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _AppleXIconTile extends StatelessWidget {
  const _AppleXIconTile({
    required this.icon,
    required this.tint,
  });

  final IconData icon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 28,
      child: Center(
        child: Icon(
          icon,
          size: 21,
          color: tint,
        ),
      ),
    );
  }
}

class _AppleXLabRow extends StatelessWidget {
  const _AppleXLabRow({
    super.key,
    required this.leading,
    required this.title,
    required this.ink,
    required this.muted,
    required this.onTap,
    this.subtitle,
    this.trailingValue,
    this.highlightValue = false,
    this.accent,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final String? trailingValue;
  final bool highlightValue;
  final Color ink;
  final Color muted;
  final Color? accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      splashFactory: NoSplash.splashFactory,
      highlightColor: ink.withAlpha(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.8,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                      color: ink,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.6,
                        color: muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailingValue != null && trailingValue!.isNotEmpty) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 112),
                child: Text(
                  trailingValue!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 13.2,
                    fontWeight:
                        highlightValue ? FontWeight.w700 : FontWeight.w500,
                    color: highlightValue ? (accent ?? ink) : muted,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            Icon(
              CupertinoIcons.chevron_forward,
              size: 15,
              color: muted.withAlpha(155),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppleXHeaderPill extends StatelessWidget {
  const _AppleXHeaderPill({
    super.key,
    required this.label,
    required this.dark,
    required this.ink,
    required this.onTap,
    this.highlighted = false,
    this.accent,
    this.onAccent,
    this.tooltip,
  });

  final String label;
  final bool dark;
  final Color ink;
  final bool highlighted;
  final Color? accent;
  final Color? onAccent;
  final String? tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final child = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: highlighted
          ? Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: accent ?? ink,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.6,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                  color: onAccent ?? (dark ? Colors.black : Colors.white),
                ),
              ),
            )
          : AppleXGlassCapsule(
              borderRadius: BorderRadius.circular(999),
              dark: dark,
              child: SizedBox(
                height: 38,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12.4,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.15,
                        color: ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
    return Semantics(
      button: true,
      label: tooltip ?? label,
      child: child,
    );
  }
}

class _AppleXActionPill extends StatelessWidget {
  const _AppleXActionPill({
    super.key,
    required this.label,
    required this.icon,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: fg),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.15,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppleXPresetChip extends StatelessWidget {
  const _AppleXPresetChip({
    required this.label,
    required this.selected,
    required this.dark,
    required this.surface,
    required this.ink,
    required this.accent,
    required this.onAccent,
    required this.onTap,
    this.saved = false,
    this.onLongPress,
  });

  final String label;
  final bool selected;
  final bool dark;
  final Color surface;
  final Color ink;
  final Color accent;
  final Color onAccent;
  final bool saved;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? accent : surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? Colors.transparent
                : (dark
                    ? Colors.white.withAlpha(24)
                    : Colors.black.withAlpha(16)),
            width: 0.7,
          ),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (saved) ...[
              Icon(
                CupertinoIcons.bookmark_fill,
                size: 12,
                color: selected ? onAccent : ink.withAlpha(175),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: -0.1,
                color: selected ? onAccent : ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Smooth precision rotary dial designed for the AppleX Sound Lab Quick Controls
/// deck: seamless 270° luminous arc, satin-bevel floating cap, animated reset
/// glide, and the same hold-to-focus [RotaryDialAngularTracker] circular
/// tracking used by Equalizer's Bass & Treble knobs so tuning never backfires.
class _AppleXSmoothRotaryKnob extends StatefulWidget {
  const _AppleXSmoothRotaryKnob({
    super.key,
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.accent,
    required this.onChanged,
    this.bipolar = false,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final Color accent;
  final ValueChanged<double> onChanged;
  final bool bipolar;

  @override
  State<_AppleXSmoothRotaryKnob> createState() =>
      _AppleXSmoothRotaryKnobState();
}

class _AppleXSmoothRotaryKnobState extends State<_AppleXSmoothRotaryKnob> {
  static const Duration _holdFocusDelay = Duration(milliseconds: 140);
  static const double _dialSize = 58.0;

  final GlobalKey _dialKey = GlobalKey();
  late final RotaryDialAngularTracker _tracker = RotaryDialAngularTracker(
    initialNormalized: _toNormalized(widget.value),
  );

  double _activeVal = 0.0;
  double _lastEmittedVal = 0.0;
  bool _isDragging = false;
  StudioScrollLockController? _heldScrollLock;

  double get _span => widget.max - widget.min;

  double _toNormalized(double v) {
    if (_span <= 0.0) return 0.0;
    return ((v - widget.min) / _span).clamp(0.0, 1.0);
  }

  double _fromNormalized(double norm) =>
      (widget.min + norm.clamp(0.0, 1.0) * _span).clamp(widget.min, widget.max);

  (Offset, double)? _dialGeometry() {
    final box = _dialKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final center = box.localToGlobal(box.size.center(Offset.zero));
    final radius = math.min(box.size.width, box.size.height) * 0.5;
    return (center, radius);
  }

  void _acquireScrollLock() {
    if (_heldScrollLock != null) return;
    final lock = StudioScrollLockScope.maybeOf(context);
    if (lock != null) {
      lock.acquire();
      _heldScrollLock = lock;
    }
  }

  void _releaseScrollLock() {
    _heldScrollLock?.release();
    _heldScrollLock = null;
  }

  double _quantizeForAudio(double v) {
    if (_span <= 1.5) return (v * 100).round() / 100.0;
    return (v * 10).round() / 10.0;
  }

  void _startHold(Offset globalPosition) {
    _acquireScrollLock();
    _activeVal = widget.value;
    _lastEmittedVal = _quantizeForAudio(_activeVal);
    final geom = _dialGeometry();
    if (geom != null) {
      _tracker.begin(
        initialNormalized: _toNormalized(_activeVal),
        center: geom.$1,
        position: globalPosition,
        radius: geom.$2,
      );
    }
    HapticFeedback.selectionClick();
    setState(() => _isDragging = true);
  }

  void _updateHold(Offset globalPosition) {
    if (!_isDragging) return;
    final geom = _dialGeometry();
    if (geom == null) return;
    final nextNorm = _tracker.update(
      center: geom.$1,
      position: globalPosition,
      radius: geom.$2,
    );
    if (nextNorm == null) return;

    final next = _fromNormalized(nextNorm);
    if (next == _activeVal) return;

    // Keep smooth sub-step needle tracking while emitting clean audio steps.
    setState(() => _activeVal = next);
    final stepped = _quantizeForAudio(next);
    if (stepped == _lastEmittedVal) return;
    if (stepped == widget.min || stepped == widget.max) {
      HapticFeedback.selectionClick();
    }
    _lastEmittedVal = stepped;
    widget.onChanged(stepped);
  }

  void _endDrag() {
    _tracker.end();
    _releaseScrollLock();
    if (_isDragging) {
      setState(() => _isDragging = false);
    }
  }

  @override
  void dispose() {
    _releaseScrollLock();
    super.dispose();
  }

  void _openNumericInput(Color readable) {
    HapticFeedback.selectionClick();
    showStudioParamInputDialog(
      context: context,
      label: widget.label,
      valueText: widget.valueText,
      value: widget.value,
      min: widget.min,
      max: widget.max,
      defaultValue: widget.defaultValue,
      accent: readable,
      onChanged: widget.onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? Colors.white : const Color(0xFF0E1217);
    final muted = isDark ? const Color(0xFF9A9AA2) : const Color(0xFF63636A);
    final liveVal = _isDragging ? _activeVal : widget.value;
    final targetNorm = _toNormalized(liveVal);
    final defaultNorm = _toNormalized(widget.defaultValue);
    final active = (liveVal - widget.defaultValue).abs() > _span.abs() * 0.008;
    final readable = isDark
        ? widget.accent
        : HSLColor.fromColor(widget.accent)
            .withLightness(
              (HSLColor.fromColor(widget.accent).lightness * 0.58)
                  .clamp(0.24, 0.44),
            )
            .toColor();

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        // Hold-to-focus (140 ms) locks page scrolling and tracks circular arcs
        // around the dial center, matching Equalizer's Bass & Treble knobs.
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            duration: _holdFocusDelay,
            debugOwner: this,
          ),
          (lp) {
            lp.onLongPressStart = (d) => _startHold(d.globalPosition);
            lp.onLongPressMoveUpdate = (d) => _updateHold(d.globalPosition);
            lp.onLongPressEnd = (_) => _endDrag();
            lp.onLongPressCancel = _endDrag;
          },
        ),
        DoubleTapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
          () => DoubleTapGestureRecognizer(debugOwner: this),
          (instance) {
            instance.onDoubleTap = () {
              HapticFeedback.mediumImpact();
              widget.onChanged(widget.defaultValue);
            };
          },
        ),
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: AnimatedScale(
              scale: _isDragging ? 1.07 : 1.0,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: targetNorm),
                duration: _isDragging
                    ? Duration.zero
                    : const Duration(milliseconds: 170),
                curve: Curves.easeOutCubic,
                builder: (context, smoothNorm, _) {
                  return SizedBox(
                    key: _dialKey,
                    width: _dialSize,
                    height: _dialSize,
                    child: CustomPaint(
                      painter: _AppleXSmoothKnobPainter(
                        norm: smoothNorm,
                        defaultNorm: defaultNorm,
                        bipolar: widget.bipolar,
                        accent: readable,
                        active: active || _isDragging,
                        focused: _isDragging,
                        isDark: isDark,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openNumericInput(readable),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                    color: (active || _isDragging) ? ink : muted,
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _isDragging
                        ? readable.withAlpha(isDark ? 46 : 34)
                        : (active
                            ? readable.withAlpha(isDark ? 26 : 18)
                            : (isDark
                                ? Colors.white.withAlpha(12)
                                : Colors.black.withAlpha(10))),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    widget.valueText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkiftTheme.mono(
                      color: (active || _isDragging) ? readable : muted,
                      size: 10.2,
                      weight: FontWeight.w700,
                    ),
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

class _AppleXSmoothKnobPainter extends CustomPainter {
  const _AppleXSmoothKnobPainter({
    required this.norm,
    required this.defaultNorm,
    required this.bipolar,
    required this.accent,
    required this.active,
    required this.focused,
    required this.isDark,
  });

  final double norm;
  final double defaultNorm;
  final bool bipolar;
  final Color accent;
  final bool active;
  final bool focused;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final arcR = size.width * 0.43;
    final capR = size.width * 0.315;
    const startAngle = math.pi * 0.75; // 135°
    const sweepTotal = math.pi * 1.50; // 270°
    final valueAngle = startAngle + sweepTotal * norm;
    final originAngle =
        bipolar ? startAngle + sweepTotal * defaultNorm : startAngle;

    // 1. Soft focus halo while scrubbing
    if (focused) {
      canvas.drawCircle(
        center,
        arcR + 3.0,
        Paint()
          ..color = accent.withAlpha(isDark ? 36 : 26)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0),
      );
    }

    // 2. Smooth 270° recessed track arc
    final arcRect = Rect.fromCircle(center: center, radius: arcR);
    canvas.drawArc(
      arcRect,
      startAngle,
      sweepTotal,
      false,
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(22)
            : Colors.black.withAlpha(20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.8
        ..strokeCap = StrokeCap.round,
    );

    // 3. Subtle 12 o'clock center pip for bipolar controls (Pitch)
    if (bipolar) {
      final zeroAngle = startAngle + sweepTotal * defaultNorm;
      canvas.drawCircle(
        Offset(
          center.dx + math.cos(zeroAngle) * (arcR + 4.2),
          center.dy + math.sin(zeroAngle) * (arcR + 4.2),
        ),
        1.4,
        Paint()
          ..color = isDark
              ? Colors.white.withAlpha(active ? 110 : 65)
              : Colors.black.withAlpha(active ? 95 : 55),
      );
    }

    // 4. Silky glowing active value arc
    final sweep = valueAngle - originAngle;
    if (sweep.abs() > 0.012) {
      // Soft ambient glow beneath the active arc
      canvas.drawArc(
        arcRect,
        originAngle,
        sweep,
        false,
        Paint()
          ..color = accent.withAlpha(isDark ? (focused ? 120 : 75) : 50)
          ..style = PaintingStyle.stroke
          ..strokeWidth = focused ? 7.2 : 5.8
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.8),
      );
      // Crisp primary arc
      canvas.drawArc(
        arcRect,
        originAngle,
        sweep,
        false,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.8
          ..strokeCap = StrokeCap.round,
      );
    }

    // 5. Floating satin-bevel center dial cap with soft depth shadow
    canvas.drawCircle(
      center + const Offset(0, 2.2),
      capR,
      Paint()
        ..color = Colors.black.withAlpha(isDark ? 150 : 34)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0),
    );

    final capRect = Rect.fromCircle(center: center, radius: capR);
    canvas.drawCircle(
      center,
      capR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [Color(0xFF343439), Color(0xFF1F1F23)]
              : const [Color(0xFFFFFFFF), Color(0xFFEBEBF0)],
        ).createShader(capRect),
    );

    // Subtle specular top-left bevel catchlight
    canvas.drawCircle(
      center,
      capR - 0.5,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (focused
                ? accent.withAlpha(isDark ? 185 : 150)
                : (isDark
                    ? Colors.white.withAlpha(64)
                    : Colors.white.withAlpha(235))),
            Colors.transparent,
            isDark
                ? Colors.white.withAlpha(18)
                : Colors.black.withAlpha(18),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(capRect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = focused ? 1.25 : 0.9,
    );

    // 6. Smooth pill-shaped radial pointer inside the satin cap
    final pInner = capR * 0.34;
    final pOuter = capR * 0.76;
    final pStart = Offset(
      center.dx + math.cos(valueAngle) * pInner,
      center.dy + math.sin(valueAngle) * pInner,
    );
    final pEnd = Offset(
      center.dx + math.cos(valueAngle) * pOuter,
      center.dy + math.sin(valueAngle) * pOuter,
    );
    if (active) {
      canvas.drawLine(
        pStart,
        pEnd,
        Paint()
          ..color = accent.withAlpha(isDark ? 115 : 65)
          ..strokeWidth = 4.2
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
      );
    }
    canvas.drawLine(
      pStart,
      pEnd,
      Paint()
        ..color = active
            ? accent
            : (isDark
                ? Colors.white.withAlpha(185)
                : const Color(0xFF3A3A40))
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _AppleXSmoothKnobPainter old) {
    return old.norm != norm ||
        old.defaultNorm != defaultNorm ||
        old.bipolar != bipolar ||
        old.accent != accent ||
        old.active != active ||
        old.focused != focused ||
        old.isDark != isDark;
  }
}
