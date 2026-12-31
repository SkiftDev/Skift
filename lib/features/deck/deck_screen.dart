import 'dart:math' as math;
import '../../shared/widgets/classic_backdrop.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/skift_eq_codec.dart';
import '../../core/audio/system_equalizer_service.dart';
import '../../core/models/audio_fx_state.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../shared/widgets/classic_heading.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/skift_luxury_switch.dart';
import '../../shared/widgets/pill_glide_indicator.dart';
import '../player/widgets/autoeq_calibration_card.dart';
import '../player/widgets/quality_picker_sheet.dart';
import '../player/widgets/spatial_audio_services_widgets.dart';
import 'widgets/apple_x_sound_lab_view.dart';
import 'widgets/eq_preset_sheet.dart';
import 'widgets/classic_lab_style.dart';
import 'widgets/fullscreen_eq.dart';
import 'widgets/minx_sound_lab_view.dart';
import 'widgets/skift_eq_widgets.dart';
import 'widgets/sound_lab_controls.dart';
import '../../core/audio/sound_lab_telemetry.dart';
import 'widgets/sound_lab_minimal_widgets.dart';
import 'widgets/sound_tuning_screen.dart';
import 'widgets/studio_dsp_scopes.dart';
import 'widgets/studio_fx_controls.dart';
import 'widgets/studio_module_svg_icons.dart';

part 'widgets/classic_sound_lab.dart';
part 'widgets/classic_tool_panel.dart';

/// Dedicated full-section tools inside Sound Lab.
/// Each tool opens into its own focused main section with a circular back
/// button rather than being joined in a folded/unfolded rack stack.
enum _SoundLabSection {
  equalizer(
    id: 'eq',
    title: 'Equalizer',
    subtitle: '5–31 band Graphic, Parametric PEQ & Limiter',
    description:
        'Graphic (5–32 bands) & Parametric EQ with L/R split, Preamp, Limiter & Auto-Assign.',
    glyph: StudioModuleGlyph.graphicEq,
  ),
  systemEq(
    id: 'system_eq',
    title: 'System-Wide EQ',
    subtitle: 'Free multi-app EQ for Spotify, YouTube & all apps',
    description:
        'Applies your 31-band & Parametric EQ across external Android apps with zero paywall.',
    glyph: StudioModuleGlyph.systemWideEq,
  ),
  tempo(
    id: 'tempo',
    title: 'Tempo & Tape',
    subtitle: 'Playback speed, varispeed & vinyl texture',
    description: 'Adjusts playback tempo, analog tape wobble, and vinyl warmth.',
    glyph: StudioModuleGlyph.tempoTape,
  ),
  pitch(
    id: 'pitch',
    title: 'Pitch Shifter',
    subtitle: 'Real-time semitone transposition',
    description: 'Shifts musical key smoothly in half-step increments.',
    glyph: StudioModuleGlyph.pitchShifter,
  ),
  reverb(
    id: 'reverb',
    title: 'Convolution Reverb',
    subtitle: 'Acoustic rooms, halls & plates',
    description: 'Places your mix inside realistic acoustic spaces and halls.',
    glyph: StudioModuleGlyph.reverb,
  ),
  delay(
    id: 'delay',
    title: 'Stereo Delay',
    subtitle: 'Ping-pong & timed echo repeats',
    description: 'Adds rhythmic stereo echoes with feedback and tone shaping.',
    glyph: StudioModuleGlyph.stereoDelay,
  ),
  stutter(
    id: 'stutter',
    title: 'Stutter & Auto-Pan',
    subtitle: 'Rhythmic gate & stereo motion',
    description: 'Modulates volume and stereo position with synced LFO shapes.',
    glyph: StudioModuleGlyph.stutterGate,
  ),
  drive(
    id: 'drive',
    title: 'Drive & Chorus',
    subtitle: 'Saturation, bitcrush & stereo chorus',
    description: 'Adds analog harmonic grit, lo-fi crushing, and lush chorus.',
    glyph: StudioModuleGlyph.saturationCrush,
  ),
  tone(
    id: 'tone',
    title: 'Tone Shaper',
    subtitle: 'Low & high analog shelf sculpting',
    description: 'Sculpts bass weight and treble air with musical shelf curves.',
    glyph: StudioModuleGlyph.toneShaper,
  ),
  compressor(
    id: 'compressor',
    title: 'Dynamics Compressor',
    subtitle: 'Punch, glue & broadcast limiting',
    description: 'Controls dynamic range and adds cohesive studio loudness.',
    glyph: StudioModuleGlyph.compressor,
  ),
  spatial(
    id: 'spatial',
    title: 'Spatial & StereoX',
    subtitle: 'StereoX expander, smart mono, crossfeed & 8D',
    description:
        'Expands soundstage with bass-safe mono crossover, BS2B headphone crossfeed, smart mono routing, and 8D orbit.',
    glyph: StudioModuleGlyph.spatial8d,
  ),
  autoeq(
    id: 'autoeq',
    title: 'Headphone AutoEQ',
    subtitle: 'Harman target headphone calibration',
    description: 'Compensates headphone response curves for neutral accuracy.',
    glyph: StudioModuleGlyph.headphoneAutoEq,
  );

  const _SoundLabSection({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.glyph,
  });

  final String id;
  final String title;
  final String subtitle;
  final String description;
  final StudioModuleGlyph glyph;
}

enum _EqViewMode {
  faders('Faders'),
  curve('Curve');

  const _EqViewMode(this.label);
  final String label;
}

/// Minimalist obsidian **Sound Lab** with dedicated main sections for every
/// audio DSP tool, pill-slot vertical Equalizer faders, curve + XY filter mode,
/// quick rotary macro strip, A/B compare, and custom preset management.
class DeckScreen extends ConsumerStatefulWidget {
  const DeckScreen({super.key, this.dockHeight});

  final ValueListenable<double>? dockHeight;

  @override
  ConsumerState<DeckScreen> createState() => _DeckScreenState();
}

class _DeckScreenState extends ConsumerState<DeckScreen> {
  final ScrollController _hubScrollController = ScrollController();
  final ScrollController _sectionScrollController = ScrollController();
  final ScrollController _eqPresetStripController = ScrollController();
  final StudioScrollLockController _scrollLockController =
      StudioScrollLockController();

  _SoundLabSection? _activeSection;
  static final _builtInPresets = EqPreset.values
      .where((preset) => preset != EqPreset.flat)
      .toList(growable: false);
  _EqViewMode _eqViewMode = _EqViewMode.faders;
  bool _fullscreenEq = false;

  Future<void> _openFullscreenEq() async {
    if (_fullscreenEq) return;
    _fullscreenEq = true;
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => FullscreenEq(
            onSave: _openSavePresetDialog,
            onPresets: () => _openEqPresetPicker(
              ref.read(audioFxProvider),
              ref.read(audioFxProvider.notifier),
            ),
          ),
        ),
      );
    } finally {
      _fullscreenEq = false;
      if (mounted) setState(() {});
    }
  }

  static const _quickSemitones = <double>[-5, -3, -2, -1, 0, 1, 2, 3, 5];

  @override
  void dispose() {
    _hubScrollController.dispose();
    _sectionScrollController.dispose();
    _eqPresetStripController.dispose();
    _scrollLockController.dispose();
    super.dispose();
  }

  void _openSection(_SoundLabSection section) {
    HapticFeedback.selectionClick();
    setState(() => _activeSection = section);
    if (_sectionScrollController.hasClients) {
      _sectionScrollController.jumpTo(0);
    }
  }

  void _closeSection() {
    if (_activeSection == null) return;
    HapticFeedback.selectionClick();
    if(_activeSection==_SoundLabSection.autoeq) {
      ref.read(audioFxProvider.notifier).cancelAutoEqPreview();
    }
    setState(() => _activeSection = null);
  }

  String _formatHz(double hz) {
    if (hz >= 1000) return '${(hz / 1000).toStringAsFixed(1)} kHz';
    return '${hz.round()} Hz';
  }

  String _formatPan(double pan) {
    if (pan.abs() < 0.03) return 'Center';
    final pct = (pan.abs() * 100).round();
    return pan < 0 ? '$pct% L' : '$pct% R';
  }

  String _formatSignedDb(double db) {
    if (db.abs() < 0.05) return '0.0 dB';
    return '${db > 0 ? '+' : ''}${db.toStringAsFixed(1)} dB';
  }

  String _formatTonePercent(double db) {
    final pct = ((db / 15.0) * 100.0).round().clamp(-100, 100);
    if (pct == 0) return '0%';
    return '${pct > 0 ? '+' : ''}$pct%';
  }

  bool _isSectionActive(
    _SoundLabSection section,
    AudioFxState fx,
    SystemEqualizerState sysEq,
  ) {
    if (section == _SoundLabSection.systemEq) return sysEq.enabled;
    if (fx.masterBypass) return false;
    return switch (section) {
      _SoundLabSection.equalizer => fx.isEqActive,
      _SoundLabSection.systemEq => sysEq.enabled,
      _SoundLabSection.tempo => fx.isTempoActive,
      _SoundLabSection.pitch => fx.isPitchActive,
      _SoundLabSection.reverb => fx.isReverbActive,
      _SoundLabSection.delay => fx.isDelayActive,
      _SoundLabSection.stutter => fx.isStutterActive,
      _SoundLabSection.drive => fx.isDriveActive,
      _SoundLabSection.tone => fx.isToneActive,
      _SoundLabSection.compressor => fx.isCompActive,
      _SoundLabSection.spatial => fx.isSpatialActive,
      _SoundLabSection.autoeq => fx.activeAutoEq != null,
    };
  }

  String _sectionStatus(
    _SoundLabSection section,
    AudioFxState fx,
    SystemEqualizerState sysEq,
  ) {
    return switch (section) {
      _SoundLabSection.equalizer => fx.eqMode == EqMode.parametric
          ? ((fx.isEqCustom || fx.activeSavedPreset != null)
              ? 'PEQ · ${fx.activeEqPresetLabel}'
              : 'PEQ · ${fx.parametricBands.where((b) => b.enabled).length}B')
          : (fx.filterType != SweepFilterType.off
              ? '${fx.graphicBandCount}B · ${fx.filterType.label}'
              : '${fx.graphicBandCount}B · ${fx.activeEqPresetLabel}'),
      _SoundLabSection.systemEq => sysEq.enabled
          ? (sysEq.mode == SystemEqEngineMode.globalMix
              ? 'Global Mix'
              : (sysEq.attachedCount > 0
                  ? '${sysEq.attachedCount} active'
                  : 'Ready'))
          : 'Off',
      _SoundLabSection.tempo =>
        '${fx.speed.toStringAsFixed(2)}x${fx.tapeVarispeed ? ' · Tape' : ''}',
      _SoundLabSection.pitch =>
        fx.pitchSemitones.abs() < 0.05
            ? '0 st'
            : '${fx.pitchSemitones > 0 ? '+' : ''}${fx.pitchSemitones.toStringAsFixed(1)} st',
      _SoundLabSection.reverb =>
        fx.reverbWet <= 0.01
            ? 'Off'
            : '${(fx.reverbWet * 100).round()}% · ${fx.reverbSpace.label}',
      _SoundLabSection.delay =>
        fx.delayMix <= 0.01
            ? 'Off'
            : '${(fx.delayMix * 100).round()}% · ${fx.delayTimeMs.round()}ms',
      _SoundLabSection.stutter =>
        !fx.isStutterActive
            ? 'Off'
            : 'G ${(fx.stutterDepth * 100).round()}% · P ${(fx.autoPanDepth * 100).round()}%',
      _SoundLabSection.drive =>
        !fx.isDriveActive
            ? 'Off'
            : 'Drv ${(fx.overdrive * 100).round()}%',
      _SoundLabSection.tone =>
        !fx.isToneActive
            ? 'Flat'
            : 'B ${_formatTonePercent(fx.bassGainDb)} · T ${_formatTonePercent(fx.trebleGainDb)}',
      _SoundLabSection.compressor =>
        !fx.isCompActive
            ? 'Off'
            : '${fx.compRatio.toStringAsFixed(1)}:1 · ${(fx.compMix * 100).round()}%',
      _SoundLabSection.spatial => fx.spatialAudioService.isActive
          ? fx.spatialAudioService.displayName
          : (fx.spatial8d
              ? '8D On'
              : (fx.monoDownmix
                  ? 'Mono · ${fx.monoMode == MonoMixMode.sum ? 'Center' : fx.monoMode == MonoMixMode.left ? 'L→Both' : 'R→Both'}'
                  : (fx.stereoExpander > 0.01
                      ? 'StereoX ${(fx.stereoExpander * 100).round()}%'
                      : (fx.crossfeedLevel > 0.01
                          ? 'Crossfeed ${(fx.crossfeedLevel * 100).round()}%'
                              : (fx.monoBassHz >= 50
                                  ? 'Mono Bass ${fx.monoBassHz.round()}Hz'
                                  : (fx.isSpatialActive
                                      ? '${_formatPan(fx.stereoPan)} · ${(fx.stereoWidth * 100).round()}%'
                                      : 'Off')))))),
      _SoundLabSection.autoeq => fx.activeAutoEq?.model ?? 'Off',
    };
  }

  Future<void> _openSavePresetDialog() async {
    final activeName = ref.read(audioFxProvider).activeSavedPreset?.name;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _SaveCustomPresetDialog(initialName: activeName),
    );
    if (!mounted) return;
    if (name != null && name.trim().isNotEmpty) {
      await ref.read(audioFxProvider.notifier).saveCustomPreset(name);
    }
  }

  Future<void> _confirmDeleteSavedPreset(CustomFxPreset preset) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF14161A) : ctx.tokens.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete Preset?',
          style: ctx.text.titleMedium?.copyWith(
            color: fg,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'Remove "${preset.name}" from your saved presets?',
          style: ctx.text.bodySmall?.copyWith(color: muted, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: TextStyle(color: muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(
                color: SkiftPalette.coralRed,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed == true) {
      await ref.read(audioFxProvider.notifier).deleteCustomPreset(preset.id);
    }
  }

  Future<void> _openEqPresetPicker(AudioFxState fx, AudioFxNotifier fxCtrl) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final accent = SoundLabMinimalPalette.switchAccent(context);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark
          ? SkiftPalette.graphite
          : SoundLabMinimalPalette.lightCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Consumer(
          builder: (ctx, modalRef, _) {
            final liveFx = modalRef.watch(audioFxProvider);
            final hairline = SoundLabMinimalPalette.hairline(ctx);
            final entries = <Widget>[];

            if (liveFx.isEqCustom) {
              entries.add(
                Padding(
                  key: const Key('eq_preset_option_custom'),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: [
                      Icon(Icons.tune_rounded, size: 18, color: accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Custom',
                              style: ctx.text.bodyLarge?.copyWith(
                                color: fg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'Unsaved EQ edits',
                              style: ctx.text.bodySmall?.copyWith(
                                color: muted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(ctx).pop();
                          _openSavePresetDialog();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withAlpha(28),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: accent.withAlpha(110),
                              width: 0.75,
                            ),
                          ),
                          child: Text(
                            'Save',
                            style: ctx.text.labelSmall?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(Icons.check_rounded, size: 20, color: accent),
                    ],
                  ),
                ),
              );
              entries.add(Divider(height: 1, color: hairline));
            }

            if (liveFx.savedPresets.isNotEmpty) {
              entries.add(
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Text(
                    'SAVED PRESETS',
                    style: SkiftTheme.mono(
                      color: muted,
                      size: 9.8,
                      weight: FontWeight.w700,
                      letterSpacing: 0.85,
                    ),
                  ),
                ),
              );
              for (var i = 0; i < liveFx.savedPresets.length; i++) {
                final saved = liveFx.savedPresets[i];
                final selected =
                    !liveFx.isEqCustom && liveFx.activeSavedPresetId == saved.id;
                entries.add(
                  GestureDetector(
                    key: Key('eq_preset_option_saved_${saved.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      fxCtrl.applyCustomPreset(saved);
                      Navigator.of(ctx).pop();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.bookmark_rounded,
                            size: 17,
                            color: selected ? accent : muted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              saved.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ctx.text.bodyLarge?.copyWith(
                                color: selected ? fg : muted,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          Text(
                            saved.eqMode == EqMode.parametric
                                ? 'PEQ'
                                : '${saved.graphicBandCount}B',
                            style: SkiftTheme.mono(
                              color: muted,
                              size: 10.0,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              fxCtrl.deleteCustomPreset(saved.id);
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: muted.withAlpha(180),
                              ),
                            ),
                          ),
                          if (selected) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.check_rounded, size: 20, color: accent),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
                entries.add(Divider(height: 1, color: hairline));
              }
              entries.add(
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Text(
                    'BUILT-IN PRESETS',
                    style: SkiftTheme.mono(
                      color: muted,
                      size: 9.8,
                      weight: FontWeight.w700,
                      letterSpacing: 0.85,
                    ),
                  ),
                ),
              );
            }

            for (var i = 0; i < EqPreset.values.length; i++) {
              final preset = EqPreset.values[i];
              final selected = !liveFx.isEqCustom &&
                  liveFx.activeSavedPresetId == null &&
                  liveFx.eqMode == EqMode.graphic &&
                  liveFx.eqPreset == preset;
              entries.add(
                GestureDetector(
                  key: Key('eq_preset_option_${preset.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    fxCtrl.applyEqPreset(preset);
                    Navigator.of(ctx).pop();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            preset.label,
                            style: ctx.text.bodyLarge?.copyWith(
                              color: selected ? fg : muted,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (selected)
                          Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: accent,
                          ),
                      ],
                    ),
                  ),
                ),
              );
              if (i < EqPreset.values.length - 1) {
                entries.add(Divider(height: 1, color: hairline));
              }
            }

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Equalizer Preset',
                      style: ctx.text.titleLarge?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: entries,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openVibePresetPicker(
    AudioFxState fx,
    AudioFxNotifier fxCtrl,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final accent = SoundLabMinimalPalette.switchAccent(context);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark
          ? SkiftPalette.graphite
          : SoundLabMinimalPalette.lightCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vibe Presets',
                  style: ctx.text.titleLarge?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: VibeMacro.values.length + 1,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      color: SoundLabMinimalPalette.hairline(ctx),
                    ),
                    itemBuilder: (_, index) {
                      if (index == VibeMacro.values.length) {
                        final selected = fx.customMode;
                        final customSubtitle = fx.activeMacro !=
                                VibeMacro.original
                            ? '${fx.activeMacro.label} with custom FX (independent of EQ)'
                            : 'Custom tempo, reverb & creative FX (independent of EQ)';
                        return GestureDetector(
                          key: const Key('lab_vibe_preset_custom'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            fxCtrl.selectCustomMode();
                            Navigator.of(ctx).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Custom',
                                        style: ctx.text.bodyLarge?.copyWith(
                                          color: selected ? fg : muted,
                                          fontWeight: selected
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                        ),
                                      ),
                                      const SizedBox(height: 1.5),
                                      Text(
                                        customSubtitle,
                                        style: ctx.text.bodySmall?.copyWith(
                                          color: muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    Icons.check_rounded,
                                    size: 20,
                                    color: accent,
                                  ),
                              ],
                            ),
                          ),
                        );
                      }
                      final macro = VibeMacro.values[index];
                      final selected =
                          !fx.customMode && fx.activeMacro == macro;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          fxCtrl.selectMacro(macro);
                          Navigator.of(ctx).pop();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      macro.label,
                                      style: ctx.text.bodyLarge?.copyWith(
                                        color: selected ? fg : muted,
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                    const SizedBox(height: 1.5),
                                    Text(
                                      macro.tagline,
                                      style: ctx.text.bodySmall?.copyWith(
                                        color: muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (selected)
                                Icon(
                                  Icons.check_rounded,
                                  size: 20,
                                  color: accent,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AudioFxState>(audioFxProvider, (prev, next) {
      final switchedToCustom = next.isEqCustom && !(prev?.isEqCustom ?? false);
      final switchedToSaved = next.activeSavedPresetId != null &&
          next.activeSavedPresetId != prev?.activeSavedPresetId;
      if ((switchedToCustom || switchedToSaved) &&
          _eqPresetStripController.hasClients &&
          _eqPresetStripController.offset > 0) {
        _eqPresetStripController.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
    // During locked EQ gestures only the fader and graph observe changes.
    // The lock listener below commits the full layout at release.
    ref.listen(audioFxProvider, (_,next) {
      if (_fullscreenEq) return;
      if (_activeSection!=_SoundLabSection.equalizer || !_scrollLockController.isLocked) {
        setState(() {});
      }
    });
    final fx = ref.read(audioFxProvider);
    final fxCtrl = ref.read(audioFxProvider.notifier);
    final sysEq = ref.watch(systemEqualizerProvider);
    final qualityBadge = fx.quality.shortLabel;
    final qualityAccent = context.tokens.onClassicControl;

    final reduceMotion = MediaQuery.disableAnimationsOf(context) || ref.watch(appSettingsProvider.select((s) => s.reduceMotion));
    final uiStyle = ref.watch(
      appSettingsProvider.select((s) => s.uiStyle),
    );
    final bgColor = context.tokens.isClassic ? context.tokens.canvas : SoundLabMinimalPalette.canvas(context);

    return SoundLabSession(enabled:_activeSection==_SoundLabSection.equalizer,
      child:PopScope(
      canPop: _activeSection == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _activeSection != null) {
          _closeSection();
        }
      },
      child: ColoredBox(
        color: bgColor,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 680;
            final hPad = wide ? 28.0 : 18.0;

            return StudioScrollLockScope(
              controller: _scrollLockController,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _scrollLockController.locked,
                    builder: (context, scrollLocked, _) {
                      final fx=ref.read(audioFxProvider);
                      final physics = scrollLocked
                          ? const NeverScrollableScrollPhysics()
                          : StudioLockableScrollPhysics(
                              controller: _scrollLockController,
                              parent: SkiftScrollPhysics.vertical,
                            );

                      return AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          return FadeTransition(
                            opacity: animation,
                            child: child,
                          );
                        },
                        child: _activeSection == null
                            ? (uiStyle.isAppleX
                                ? _buildAppleXHubView(
                                    context: context,
                                    fx: fx,
                                    fxCtrl: fxCtrl,
                                    sysEq: sysEq,
                                    qualityBadge: qualityBadge,
                                    physics: physics,
                                  )
                                : uiStyle.isMinxM3e
                                    ? _buildMinxM3eHubView(
                                        context: context,
                                        fx: fx,
                                        fxCtrl: fxCtrl,
                                        sysEq: sysEq,
                                        hPad: hPad,
                                        physics: physics,
                                      )
                                    : _buildHubView(
                                        context: context,
                                        fx: fx,
                                        fxCtrl: fxCtrl,
                                        sysEq: sysEq,
                                        qualityBadge: qualityBadge,
                                        qualityAccent: qualityAccent,
                                        reduceMotion: reduceMotion,
                                        hPad: hPad,
                                        physics: physics,
                                      ))
                            : _buildDedicatedToolSection(
                                context: context,
                                    sys: sysEq,
                                    still: reduceMotion,
                                section: _activeSection!,
                                fx: fx,
                                fxCtrl: fxCtrl,
                                hPad: hPad,
                                physics: physics,
                              ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),);
  }

  // ===========================================================================
  // 1. SOUND LAB HUB (AppleX, MinX-M3E & Minimalist Obsidian Main Views)
  // ===========================================================================

  Widget _buildAppleXHubView({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required SystemEqualizerState sysEq,
    required String qualityBadge,
    required ScrollPhysics physics,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final modules = <AppleXSoundLabModuleItem>[
      for (final s in _SoundLabSection.values)
        AppleXSoundLabModuleItem(
          id: s.id,
          title: s.title,
          subtitle: s.subtitle,
          statusLabel: _sectionStatus(s, fx, sysEq),
          glyph: s.glyph,
          accent: isDark
              ? switch (s) {
                  _SoundLabSection.equalizer => const Color(0xFF30D158),
                  _SoundLabSection.systemEq => const Color(0xFF0A84FF),
                  _SoundLabSection.tempo => const Color(0xFFFF9F0A),
                  _SoundLabSection.pitch => const Color(0xFFFF375F),
                  _SoundLabSection.reverb => const Color(0xFF64D2FF),
                  _SoundLabSection.delay => const Color(0xFF5E5CE6),
                  _SoundLabSection.stutter => const Color(0xFFBF5AF2),
                  _SoundLabSection.drive => const Color(0xFFFF453A),
                  _SoundLabSection.tone => const Color(0xFFFFD60A),
                  _SoundLabSection.compressor => const Color(0xFF30D158),
                  _SoundLabSection.spatial => const Color(0xFF64D2FF),
                  _SoundLabSection.autoeq => const Color(0xFF0A84FF),
                }
              : switch (s) {
                  _SoundLabSection.equalizer => const Color(0xFF237A50),
                  _SoundLabSection.systemEq => const Color(0xFF2466A6),
                  _SoundLabSection.tempo => const Color(0xFFB56B14),
                  _SoundLabSection.pitch => const Color(0xFFB83553),
                  _SoundLabSection.reverb => const Color(0xFF286996),
                  _SoundLabSection.delay => const Color(0xFF4D4BB5),
                  _SoundLabSection.stutter => const Color(0xFF7D43A6),
                  _SoundLabSection.drive => const Color(0xFFB83D35),
                  _SoundLabSection.tone => const Color(0xFFA67B14),
                  _SoundLabSection.compressor => const Color(0xFF237A50),
                  _SoundLabSection.spatial => const Color(0xFF286996),
                  _SoundLabSection.autoeq => const Color(0xFF2466A6),
                },
          isActive: _isSectionActive(s, fx, sysEq),
          onTap: () => _openSection(s),
        ),
    ];

    return AppleXSoundLabView(
      key: const Key('apple_x_sound_lab_hub'),
      fx: fx,
      modules: modules,
      qualityBadge: qualityBadge,
      scrollController: _hubScrollController,
      physics: physics,
      onToggleBypass: (bypassed) => fxCtrl.toggleMasterBypass(bypassed),
      onOpenQualityPicker: () => QualityPickerSheet.show(context),
      onToggleAbSlot: fxCtrl.toggleAbSlot,
      onCopyAbSlot: fxCtrl.copyAbSlot,
      onToggleLimiter: () => fxCtrl.setLimiterEnabled(!fx.limiterEnabled),
      onToggleMonoDownmix: () => fxCtrl.setMonoDownmix(!fx.monoDownmix),
      onToggleEqMode: () => fxCtrl.setEqMode(
        fx.eqMode == EqMode.parametric ? EqMode.graphic : EqMode.parametric,
      ),
      onSavePreset: _openSavePresetDialog,
      onOpenEqualizer: () => _openSection(_SoundLabSection.equalizer),
      onOpenFullscreenEq: _openFullscreenEq,
      onOpenVibePresets: () => _openVibePresetPicker(fx, fxCtrl),
      onOpenEqPresets: () => _openEqPresetPicker(fx, fxCtrl),
      onApplyEqPreset: (preset) => fxCtrl.applyEqPreset(preset),
      onApplySavedPreset: (preset) => fxCtrl.applyCustomPreset(preset),
      onDeleteSavedPreset: _confirmDeleteSavedPreset,
      onSetBassGainDb: fxCtrl.setBassGainDb,
      onSetTrebleGainDb: fxCtrl.setTrebleGainDb,
      onSetReverbWet: fxCtrl.setReverbWet,
      onSetPitchSemitones: fxCtrl.setPitchSemitones,
      onResetQuickControls: () {
        fxCtrl.setBassGainDb(0.0);
        fxCtrl.setTrebleGainDb(0.0);
        fxCtrl.setReverbWet(0.0);
        fxCtrl.setPitchSemitones(0.0);
      },
      onResetAll: () => fxCtrl.resetAllFx(),
    );
  }

  Widget _buildMinxM3eHubView({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required SystemEqualizerState sysEq,
    required double hPad,
    required ScrollPhysics physics,
  }) {
    final modules = <MRSoundLabModuleItem>[
      for (final s in _SoundLabSection.values)
        MRSoundLabModuleItem(
          id: s.id,
          title: s.title,
          subtitle: s.subtitle,
          statusLabel: _sectionStatus(s, fx, sysEq),
          icon: switch (s) {
            _SoundLabSection.equalizer => Icons.equalizer_rounded,
            _SoundLabSection.systemEq => Icons.graphic_eq_rounded,
            _SoundLabSection.tempo => Icons.speed_rounded,
            _SoundLabSection.pitch => Icons.music_note_rounded,
            _SoundLabSection.reverb => Icons.blur_on_rounded,
            _SoundLabSection.delay => Icons.repeat_rounded,
            _SoundLabSection.stutter => Icons.waves_rounded,
            _SoundLabSection.drive => Icons.local_fire_department_rounded,
            _SoundLabSection.tone => Icons.tune_rounded,
            _SoundLabSection.compressor => Icons.compress_rounded,
            _SoundLabSection.spatial => Icons.surround_sound_rounded,
            _SoundLabSection.autoeq => Icons.headphones_rounded,
          },
          accent: Theme.of(context).brightness == Brightness.dark
              ? switch (s) {
                  _SoundLabSection.equalizer => const Color(0xFF30D158),
                  _SoundLabSection.systemEq => const Color(0xFF0A84FF),
                  _SoundLabSection.tempo => const Color(0xFFFF9F0A),
                  _SoundLabSection.pitch => const Color(0xFFFF375F),
                  _SoundLabSection.reverb => const Color(0xFF64D2FF),
                  _SoundLabSection.delay => const Color(0xFF5E5CE6),
                  _SoundLabSection.stutter => const Color(0xFFBF5AF2),
                  _SoundLabSection.drive => const Color(0xFFFF453A),
                  _SoundLabSection.tone => const Color(0xFFFFD60A),
                  _SoundLabSection.compressor => const Color(0xFF30D158),
                  _SoundLabSection.spatial => const Color(0xFF64D2FF),
                  _SoundLabSection.autoeq => const Color(0xFF0A84FF),
                }
              : switch (s) {
                  _SoundLabSection.equalizer => const Color(0xFF237A50),
                  _SoundLabSection.systemEq => const Color(0xFF2466A6),
                  _SoundLabSection.tempo => const Color(0xFFB56B14),
                  _SoundLabSection.pitch => const Color(0xFFB83553),
                  _SoundLabSection.reverb => const Color(0xFF286996),
                  _SoundLabSection.delay => const Color(0xFF4D4BB5),
                  _SoundLabSection.stutter => const Color(0xFF7D43A6),
                  _SoundLabSection.drive => const Color(0xFFB83D35),
                  _SoundLabSection.tone => const Color(0xFFA67B14),
                  _SoundLabSection.compressor => const Color(0xFF237A50),
                  _SoundLabSection.spatial => const Color(0xFF286996),
                  _SoundLabSection.autoeq => const Color(0xFF2466A6),
                },
          isActive: _isSectionActive(s, fx, sysEq),
          onTap: () => _openSection(s),
        ),
    ];

    return MinxSoundLabView(
      key: const Key('minx_sound_lab_view'),
      fx: fx,
      modules: modules,
      hPad: hPad,
      physics: physics,
      onToggleBypass: () => fxCtrl.toggleMasterBypass(),
      onOpenEqualizer: () => _openSection(_SoundLabSection.equalizer),
      onOpenEqPresets: () => _openEqPresetPicker(fx, fxCtrl),
      onResetAll: () => fxCtrl.resetAllFx(),
      onCycleQuality: () => fxCtrl.cycleQuality(),
      onApplyPreset: (preset) => fxCtrl.applyEqPreset(preset),
    );
  }

  Widget _buildHubView({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required SystemEqualizerState sysEq,
    required String qualityBadge,
    required Color qualityAccent,
    required bool reduceMotion,
    required double hPad,
    required ScrollPhysics physics,
  }) {
    final tokens = context.tokens;
    final fg = tokens.ink;
    final savedAccent = tokens.onClassicControl;
    return ListView(
      key: const Key('sound_lab_root'),
      controller: _hubScrollController,
      primary: false,
      padding: EdgeInsets.fromLTRB(
        hPad,
        10,
        hPad,
        MediaQuery.paddingOf(context).bottom + 196,
      ),
      physics: physics,
      children: [
        Row(
          children: [
            const Expanded(child: ClassicHeading('Sound Lab')),
            _MinimalPillChip(
              key: const Key('lab_quality_cycle_button'),
              label: qualityBadge,
              svgMarkup: _MinimalPillChip.qualitySvg,
              accent: qualityAccent,
              highlighted: true,
              onTap: () => QualityPickerSheet.show(context),
            ),
            const SizedBox(width: 6),
            _MinimalPillChip(
              key: const Key('lab_save_preset_button'),
              label: 'Save',
              svgMarkup: _MinimalPillChip.saveSvg,
              accent: fg,
              highlighted: false,
              onTap: _openSavePresetDialog,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _LabConsole(
          fx: fx,
          ctrl: fxCtrl,
          still: reduceMotion,
          openVibes: () => _openVibePresetPicker(fx, fxCtrl),
          openEq: () => _openEqPresetPicker(fx, fxCtrl),
        ),
        if (fx.savedPresets.isNotEmpty) ...[
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: fx.savedPresets.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final preset = fx.savedPresets[index];
                return _MinimalPillChip(
                  label: preset.name,
                  accent: savedAccent,
                  highlighted:
                      !fx.isEqCustom && fx.activeSavedPresetId == preset.id,
                  onTap: () => fxCtrl.applyCustomPreset(preset),
                  onLongPress: () => _confirmDeleteSavedPreset(preset),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            const Expanded(child: _LabTitle('Quick controls')),
            TextButton.icon(
              key: const Key('sound_tuning'),
              onPressed: () => SoundTuningScreen.show(context),
              icon: const Icon(Icons.hearing_rounded, size: 17),
              label: const Text('Personalize'),
              style: TextButton.styleFrom(
                foregroundColor: tokens.onClassicControl,
                backgroundColor: tokens.classicControl,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _LabDials(
          fx: fx,
          ctrl: fxCtrl,
          still: reduceMotion,
          formatDb: _formatSignedDb,
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(child: _LabTitle('Audio tools')),
            Text(
              fx.masterBypass ? 'Bypassed' : '${fx.activeModuleCount} active',
              style: context.text.bodySmall?.copyWith(
                color: tokens.inkMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _LabTools(
          still: reduceMotion,
          active: (s) => _isSectionActive(s, fx, sysEq),
          status: (s) => _sectionStatus(s, fx, sysEq),
          open: _openSection,
        ),
        const SizedBox(height: 14),
        // Centered Reset all effects action
        Center(
          child: GestureDetector(
            key: const Key('lab_reset_all_fx_button'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.mediumImpact();
              fxCtrl.resetAllFx();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Text(
                'Reset all effects',
                style: context.text.bodyMedium?.copyWith(
                  color: fg,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ],
    ).withClassicArt(context);
  }

  // ===========================================================================
  // 2. DEDICATED MAIN SECTION FOR EACH TOOL
  // ===========================================================================

  Widget _buildDedicatedToolSection({
    required BuildContext context,
    required SystemEqualizerState sys,
    required bool still,
    required _SoundLabSection section,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required double hPad,
    required ScrollPhysics physics,
  }) {
    final classic = context.tokens.isClassic;
    final fg = classic
        ? context.tokens.ink
        : SoundLabMinimalPalette.primaryText(context);
    final muted = classic
        ? context.tokens.inkMuted
        : SoundLabMinimalPalette.subtleText(context);
    final hairline = classic
        ? context.tokens.border.withAlpha(110)
        : SoundLabMinimalPalette.hairline(context);
    final activeGreen = classic
        ? (Theme.of(context).brightness == Brightness.dark
              ? section.tint
              : Color.lerp(section.tint, Colors.black, .55)!)
        : SoundLabMinimalPalette.switchAccent(context);
    final topPad = context.tokens.isAppleX
        ? MediaQuery.paddingOf(context).top + 12
        : 12.0;

    final dock = section == _SoundLabSection.equalizer ? widget.dockHeight : null;
    final list = ListView(
      key: Key('sound_lab_section_${section.id}'),
      controller: _sectionScrollController,
      primary: false,
      padding: EdgeInsets.fromLTRB(
        hPad,
        topPad,
        hPad,
        dock == null ? MediaQuery.paddingOf(context).bottom + 196 : 16,
      ),
      physics: physics,
      children: [
        if (classic) ...[
          Row(
            children: [
              SoundLabBackButton(
                key: const Key('sound_lab_section_back_button'),
                onTap: _closeSection,
              ),
              const SizedBox(width: 10),
              Expanded(child: ClassicHeading(section.title, size: 28)),
              if (section == _SoundLabSection.equalizer)
                IconButton(
                  key: const Key('eq_fullscreen_button'),
                  tooltip: 'Full screen',
                  onPressed: _openFullscreenEq,
                  icon: const Icon(Icons.fullscreen_rounded),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (section != _SoundLabSection.systemEq)
            Builder(
              builder: (context) {
                final (label, switchKey, active, onToggle) = switch (section) {
                  _SoundLabSection.equalizer => (
                      fx.masterBypass
                          ? 'Master bypass on'
                          : fx.eqEnabled
                              ? 'EQ bands on'
                              : 'EQ bands off',
                      const Key('eq_power_switch'),
                      !fx.masterBypass && fx.eqEnabled,
                      (bool enabled) {
                        if (enabled && fx.masterBypass) {
                          fxCtrl.toggleMasterBypass(false);
                        }
                        fxCtrl.setEqEnabled(enabled);
                      },
                    ),
                  _SoundLabSection.tone => (
                      fx.masterBypass
                          ? 'Tone bypassed (master)'
                          : fx.toneEnabled
                              ? 'Tone enabled'
                              : 'Tone bypassed',
                      const Key('tone_power_switch'),
                      !fx.masterBypass && fx.toneEnabled,
                      (bool enabled) {
                        if (enabled && fx.masterBypass) {
                          fxCtrl.toggleMasterBypass(false);
                        }
                        fxCtrl.setToneEnabled(enabled);
                      },
                    ),
                  _SoundLabSection.autoeq => (
                      fx.masterBypass
                          ? 'AutoEQ bypassed (master)'
                          : fx.autoEqEnabled
                              ? 'AutoEQ enabled'
                              : 'AutoEQ bypassed',
                      const Key('autoeq_power_switch'),
                      !fx.masterBypass && fx.autoEqEnabled,
                      (bool enabled) {
                        if (enabled && fx.masterBypass) {
                          fxCtrl.toggleMasterBypass(false);
                        }
                        fxCtrl.setAutoEqEnabled(enabled);
                      },
                    ),
                  _ => (
                      fx.masterBypass
                          ? 'Sound Lab FX bypassed (master)'
                          : fx.soundLabFxEnabled
                              ? 'Sound Lab FX on'
                              : 'Sound Lab FX off',
                      const Key('sound_lab_fx_power_switch'),
                      !fx.masterBypass && fx.soundLabFxEnabled,
                      (bool enabled) => fxCtrl.setSoundLabFxEnabled(enabled),
                    ),
                };
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: context.text.labelLarge?.copyWith(color: muted),
                      ),
                    ),
                    SkiftLuxurySwitch(
                      key: switchKey,
                      value: active,
                      activeColor: context.tokens.classicControl,
                      semanticsLabel: section == _SoundLabSection.equalizer
                          ? 'EQ bands'
                          : section == _SoundLabSection.tone
                              ? 'Tone'
                              : section == _SoundLabSection.autoeq
                                  ? 'AutoEQ'
                                  : 'Sound Lab FX',
                      compact: true,
                      onChanged: onToggle,
                    ),
                  ],
                );
              },
            ),
          const SizedBox(height: 10),
          if (section != _SoundLabSection.equalizer) ...[
            _ToolPanel(
              section: section,
              fx: fx,
              ctrl: fxCtrl,
              sys: sys,
              still: still,
            ),
            const SizedBox(height: 14),
          ],
        ] else ...[
          // Top Studio Nav Bar: circular glass back button + (in Equalizer)
          // inline live status badge & master power switch
          Row(
            children: [
              SoundLabBackButton(
                key: const Key('sound_lab_section_back_button'),
                onTap: _closeSection,
              ),
              if (section == _SoundLabSection.equalizer) ...[
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: SoundLabMinimalPalette.capsuleFill(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: (!fx.masterBypass && fx.eqEnabled)
                          ? activeGreen.withAlpha(90)
                          : hairline,
                      width: 0.75,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        (fx.masterBypass || !fx.eqEnabled)
                            ? Icons.power_settings_new_rounded
                            : Icons.graphic_eq_rounded,
                        size: 13,
                        color: (fx.masterBypass || !fx.eqEnabled)
                            ? muted
                            : activeGreen,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        fx.masterBypass
                            ? 'BYPASSED'
                            : fx.eqEnabled
                                ? 'BANDS ON'
                                : 'BANDS OFF',
                        style: SkiftTheme.mono(
                          color: (fx.masterBypass || !fx.eqEnabled)
                              ? muted
                              : fg,
                          size: 9.8,
                          weight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                SkiftLuxurySwitch(
                  key: const Key('eq_power_switch'),
                  value: !fx.masterBypass && fx.eqEnabled,
                  semanticsLabel: 'EQ bands',
                  onChanged: (enabled) {
                    if (enabled && fx.masterBypass) {
                      fxCtrl.toggleMasterBypass(false);
                    }
                    fxCtrl.setEqEnabled(enabled);
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: Text(
                  section.title,
                  style: context.text.headlineLarge?.copyWith(
                    color: fg,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
              ),
              if (section == _SoundLabSection.equalizer)
                TextButton.icon(
                  key: const Key('eq_fullscreen_button'),
                  onPressed: _openFullscreenEq,
                  icon: const Icon(Icons.fullscreen_rounded, size: 22),
                  label: const Text('Full screen'),
                  style: TextButton.styleFrom(
                    foregroundColor: fg,
                    backgroundColor: SoundLabMinimalPalette.capsuleFill(
                      context,
                    ),
                  ),
                ),
            ],
          ),
          if (section == _SoundLabSection.equalizer) ...[
            const SizedBox(height: 3),
            Text(
              fx.eqMode == EqMode.parametric
                  ? 'Parametric EQ (Up to 32 Bands · L/R Split) · True Preamp & Limiter'
                  : '${fx.graphicBandCount}-Band ISO Graphic EQ · True Preamp & Limiter',
              style: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 12.4,
                letterSpacing: -0.1,
              ),
            ),
          ],
          const SizedBox(height: 14),
        ],
        // Keep the list indices stable when editing a band re-enables EQ.
        if (section == _SoundLabSection.equalizer)
          !fx.masterBypass && !fx.eqEnabled
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Only the EQ bands are off. Tone, AutoEQ, preamp and limiter keep their settings.',
                    key: const Key('eq_bypass_explanation'),
                    style: context.text.bodySmall?.copyWith(color: muted),
                  ),
                )
              : const SizedBox.shrink(),
        // Tool-specific full section body
        ...switch (section) {
          _SoundLabSection.equalizer => _buildEqualizerSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.systemEq => [
            SystemWideEqSectionBody(accent: activeGreen),
          ],
          _SoundLabSection.tempo => _buildTempoSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.pitch => _buildPitchSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.reverb => _buildReverbSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.delay => _buildDelaySectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.stutter => _buildStutterSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.drive => _buildDriveSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.tone => _buildToneSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.compressor => _buildCompressorSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.spatial => _buildSpatialSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
          _SoundLabSection.autoeq => _buildAutoEqSectionBody(
            context: context,
            fx: fx,
            fxCtrl: fxCtrl,
            fg: fg,
            muted: muted,
            hairline: hairline,
            activeGreen: activeGreen,
          ),
        },
      ],
    );
    final content = dock == null
        ? list
        : ValueListenableBuilder<double>(
            valueListenable: dock,
            child: list,
            builder: (context, height, child) => Padding(
              padding: EdgeInsets.only(bottom: height),
              child: child,
            ),
          );
    return classic
        ? ClassicLabStyle(
            accent: activeGreen,
            still: still,
            child: content.withClassicArt(context),
          )
        : content;
  }

  // ---------------------------------------------------------------------------
  // EQUALIZER SECTION (Skift Signature Mastering Cockpit)
  // ---------------------------------------------------------------------------

  List<Widget> _buildEqualizerSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final limiterActive = fx.limiterEnabled;
    final preampDb=fx.preampDb;
    final preampBadge=fx.autoPreamp?'AUTO · DSP':'MANUAL · ${_formatSignedDb(preampDb)}';

    // Keep the faders and tone controls together. Defer limiter and
    // device controls until they approach the screen. Keep the Bass+ lock
    // around every group, including those mounted during a later scroll.
    Widget group(List<Widget> children, {Key? key}) => IgnorePointer(
          key: key,
          ignoring: fx.boomBoxBassPlus,
          child: Opacity(
            opacity: fx.boomBoxBassPlus ? 0.38 : 1.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        );

    return [
      if (fx.boomBoxBassPlus) ...[
        Container(
          key: const Key('eq_boombox_bass_plus_lock'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xffff8249).withAlpha(isDark ? 34 : 24),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xffff8249).withAlpha(140),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.lock_rounded,
                size: 18,
                color: Color(0xffff8249),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'EQ, Bass & Treble are disabled while Bass+ is enabled in BoomBox Mode. Turn off Bass+ in BoomBox Mode to use your own settings.',
                  style: context.text.bodySmall?.copyWith(
                    color: fg,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      group([
            // 1. Live Exact Biquad Frequency Response + Real-Time 48-Band FFT Spectrum Card
            SkiftCompositeResponseCard(
              key: const Key('eq_live_response_card'),
              fx: fx,
              accent: activeGreen,
              onTap: () {
                if (fx.eqMode == EqMode.graphic) {
                  setState(
                    () => _eqViewMode = _eqViewMode == _EqViewMode.faders
                        ? _EqViewMode.curve
                        : _EqViewMode.faders,
                  );
                }
              },
            ),
            const SizedBox(height: 12),

            // 2. Skift EQ Engine Switcher: Graphic (5/10/15/31) vs Parametric (PEQ up to 64)
            SoundLabCapsuleSegment<EqMode>(
              key: const Key('eq_engine_mode_selector'),
              items: EqMode.values,
              selected: fx.eqMode,
              labelOf: (m) => m == EqMode.graphic
                  ? 'Graphic (${fx.graphicBandCount}B)'
                  : 'Parametric (PEQ)',
              onSelected: fxCtrl.setEqMode,
            ),
            if (fx.eqMode == EqMode.graphic) ...[
              const SizedBox(height: 10),
              Row(
                key: const Key('eq_band_count_selector'),
                children: [
                  Text(
                    'BANDS',
                    style: SkiftTheme.mono(
                      color: muted,
                      size: 9.8,
                      weight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        const counts = GraphicEqLayouts.supportedCounts;
                        final rawIdx = counts.indexOf(fx.graphicBandCount);
                        final activeIdx = rawIdx >= 0 ? rawIdx : 1;
                        final reduceMotion =
                            MediaQuery.disableAnimationsOf(context);
                        return Container(
                          height: 32,
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            color: SoundLabMinimalPalette.capsuleFill(context),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: hairline, width: 0.8),
                          ),
                          child: PillGlideTrack(
                            count: counts.length,
                            selectedIndex: activeIdx,
                            gap: 2.0,
                            reduceMotion: reduceMotion,
                            pillDecoration: BoxDecoration(
                              color: rawIdx >= 0
                                  ? activeGreen.withAlpha(isDark ? 36 : 26)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              border: rawIdx >= 0
                                  ? Border.all(
                                      color: activeGreen.withAlpha(150),
                                      width: 0.8,
                                    )
                                  : null,
                            ),
                            child: Row(
                              children: [
                                for (var i = 0; i < counts.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 2),
                                  Expanded(
                                    child: GestureDetector(
                                      key: Key('eq_band_count_${counts[i]}'),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        fxCtrl.setGraphicBandCount(counts[i]);
                                      },
                                      child: Center(
                                        child: AnimatedDefaultTextStyle(
                                          duration: reduceMotion
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 160,
                                                ),
                                          curve: Curves.easeOutCubic,
                                          style: SkiftTheme.mono(
                                            color: fx.graphicBandCount ==
                                                    counts[i]
                                                ? fg
                                                : muted,
                                            size: 10.6,
                                            weight: FontWeight.w700,
                                          ),
                                          child: Text('${counts[i]}B'),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),

            // 3. Quick 1-Tap Preset Strip + All Presets + EQ JSON / APO Import-Export
            Row(
              children: [
                Expanded(
                  child: Text(
                    'PRESETS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkiftTheme.mono(
                      color: muted,
                      size: 10.0,
                      weight: FontWeight.w700,
                      letterSpacing: 0.85,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  flex: 3,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      key: const Key('eq_import_export_button'),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        EqPresetSheet.show(context);
                      },
                      style: TextButton.styleFrom(
                        backgroundColor: activeGreen.withAlpha(isDark ? 34 : 20),
                        foregroundColor: fg,
                        side: BorderSide(color: activeGreen.withAlpha(95)),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4.5,
                        ),
                        textStyle: context.text.labelSmall?.copyWith(
                          fontSize: 11.0,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      icon: Icon(
                        Icons.import_export_rounded,
                        size: 14.5,
                        color: activeGreen,
                      ),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Import & Export'),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  key: const Key('eq_preset_row'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _openEqPresetPicker(fx, fxCtrl);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'All (${EqPreset.values.length + fx.savedPresets.length})',
                        maxLines: 1,
                        style: context.text.bodySmall?.copyWith(
                          color: activeGreen,
                          fontSize: 11.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 1),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 15,
                        color: activeGreen,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: Builder(
                builder: (_) {
                  final customCount = fx.isEqCustom ? 1 : 0;
                  final builtInStart = customCount + 1 + fx.savedPresets.length;
                  Widget buildCard(BuildContext context, int index) {
                    if (index < customCount) {
                      return SoundLabEqPresetCard.custom(
                        key: const Key('eq_quick_preset_custom'),
                        gains: fx.eqPreviewGains10,
                        selected: true,
                        accent: activeGreen,
                        onTap: () {},
                      );
                    }
                    if (index == customCount) {
                      return SoundLabEqPresetCard(
                        key: const Key('eq_quick_preset_flat'),
                        preset: EqPreset.flat,
                        selected: !fx.isEqCustom &&
                            fx.activeSavedPresetId == null &&
                            fx.eqMode == EqMode.graphic &&
                            fx.eqPreset == EqPreset.flat,
                        accent: activeGreen,
                        onTap: () => fxCtrl.applyEqPreset(EqPreset.flat),
                      );
                    }
                    if (index < builtInStart) {
                      final saved = fx.savedPresets[index - customCount - 1];
                      return SoundLabEqPresetCard.saved(
                        key: Key('eq_quick_saved_${saved.id}'),
                        preset: saved,
                        selected: !fx.isEqCustom &&
                            fx.activeSavedPresetId == saved.id,
                        accent: activeGreen,
                        onTap: () => fxCtrl.applyCustomPreset(saved),
                        onLongPress: () => _confirmDeleteSavedPreset(saved),
                      );
                    }
                    final preset = _builtInPresets[index - builtInStart];
                    return SoundLabEqPresetCard(
                      key: Key('eq_quick_preset_${preset.id}'),
                      preset: preset,
                      selected: !fx.isEqCustom &&
                          fx.activeSavedPresetId == null &&
                          fx.eqMode == EqMode.graphic &&
                          fx.eqPreset == preset,
                      accent: activeGreen,
                      onTap: () => fxCtrl.applyEqPreset(preset),
                    );
                  }

                  return ListView.separated(
                    key: const Key('eq_presets_horizontal_list'),
                    controller: _eqPresetStripController,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: builtInStart + _builtInPresets.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: buildCard,
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            // 4. Parametric PEQ Editor OR Graphic Faders/Curve Cockpit
            if (fx.eqMode == EqMode.parametric)
              SkiftParametricEqEditor(
                fx: fx,
                fxCtrl: fxCtrl,
                accent: activeGreen,
                onSavePreset: _openSavePresetDialog,
              )
            else ...[
              SoundLabCapsuleSegment<_EqViewMode>(
                key: const Key('eq_mode_capsule_selector'),
                items: _EqViewMode.values,
                selected: _eqViewMode,
                labelOf: (m) => m.label,
                onSelected: (mode) => setState(() => _eqViewMode = mode),
              ),
              const SizedBox(height: 14),
              if (_eqViewMode == _EqViewMode.faders)
                (fx.graphicBandCount == 10 && !fx.lab.graphicCustom
                    ? SoundLabMinimalEqFaderBank(
                        key: const Key('fx_minimal_eq_faders'),
                        bands: fx.eqBands,
                        preampDb: preampDb,
                        autoPreamp: fx.autoPreamp,
                        accent: activeGreen,
                        onBandChanged: fxCtrl.setEqBand,
                        onPreampChanged: fxCtrl.setPreampDb,
                        onResetBands: fxCtrl.resetEq,
                        onSavePreset: _openSavePresetDialog,
                      )
                    : SkiftMultiBandFaderDeck(
                        centers:fx.graphicCenters,
                        bandCount: fx.graphicBandCount,
                        gains: fx.activeGraphicGains,
                        preampDb: preampDb,
                        autoPreamp: fx.autoPreamp,
                        accent: activeGreen,
                        onBandChanged: fxCtrl.setGraphicBand,
                        onPreampChanged: fxCtrl.setPreampDb,
                        onResetBands: fxCtrl.resetEq,
                        onSavePreset: _openSavePresetDialog,
                      ))
              else
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                  decoration: BoxDecoration(
                    color: SoundLabMinimalPalette.cardSurface(context),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: hairline, width: 0.8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NativeGraphicEditor(
                        key:const Key('fx_10band_eq_canvas'),fx:fx,ctrl:fxCtrl,accent:activeGreen,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'SWEEP FILTER',
                        style: SkiftTheme.mono(
                          color: muted,
                          size: 10.2,
                          weight: FontWeight.w700,
                          letterSpacing: 0.9,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SoundLabCapsuleSegment<SweepFilterType>(
                        items: SweepFilterType.values,
                        selected: fx.filterType,
                        labelOf: (f) => f.label,
                        onSelected: fxCtrl.setFilterType,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: 5,
                            child: StudioFilterXyPad(
                              key: const Key('fx_filter_xy_pad'),
                              filterType: fx.filterType,
                              cutoffNorm: fx.filterCutoffNorm,
                              resonanceQ: fx.filterResonanceQ,
                              cutoffLabel: fx.formattedFilterCutoff,
                              accent: SkiftPalette.coralRed,
                              onChanged: (cut, q) {
                                if (fx.filterType == SweepFilterType.off) {
                                  fxCtrl.setFilterType(SweepFilterType.lowpass);
                                }
                                fxCtrl.setFilterCutoffNorm(cut);
                                fxCtrl.setFilterResonanceQ(q);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 4,
                            child: Row(
                              children: [
                                Expanded(
                                  child: StudioRotaryKnob(
                                    label: 'Cutoff',
                                    valueText: fx.formattedFilterCutoff,
                                    value: fx.filterCutoffNorm,
                                    min: 0,
                                    max: 1,
                                    defaultValue: 1.0,
                                    size: 46,
                                    accent: SkiftPalette.coralRed,
                                    onChanged: fxCtrl.setFilterCutoffNorm,
                                  ),
                                ),
                                Expanded(
                                  child: StudioRotaryKnob(
                                    label: 'Res Q',
                                    valueText:
                                        fx.filterResonanceQ.toStringAsFixed(1),
                                    value: fx.filterResonanceQ,
                                    min: 0.5,
                                    max: 18.0,
                                    defaultValue: 1.0,
                                    size: 46,
                                    accent: SkiftPalette.coralRed,
                                    onChanged: fxCtrl.setFilterResonanceQ,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Divider(height: 1, color: hairline),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              key: const Key('fx_flat_eq_button'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                fxCtrl.resetEqAndFilterModule();
                              },
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 9),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withAlpha(8)
                                      : SoundLabMinimalPalette.lightWell,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Center(
                                  child: Text(
                                    'Reset EQ & Filter',
                                    style: context.text.bodySmall?.copyWith(
                                      color: fg,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                _openSavePresetDialog();
                              },
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 9),
                                decoration: BoxDecoration(
                                  color:
                                      activeGreen.withAlpha(isDark ? 26 : 22),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: activeGreen.withAlpha(90),
                                    width: 0.7,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    'Save preset',
                                    style: context.text.bodySmall?.copyWith(
                                      color: fg,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 14),

            // 4B. Integrated Bass & Treble Rotary Tone Deck (with Equ / Limit / Tone quick pills)
            EqualizerToneKnobDeck(
              fx: fx,
              fxCtrl: fxCtrl,
              accent: activeGreen,
            ),
            const SizedBox(height: 14),

      ], key: const Key('fx_module_eq'),),
      group([
            // 5. Real DSP Auto-Preamp + Dedicated Zero-Coloring Brickwall Limiter
            Row(
              children: [
                Expanded(
                  child: SoundLabMiniControlTile(
                    key: const Key('eq_auto_preamp_toggle'),
                    icon: Icon(
                      Icons.auto_fix_high_rounded,
                      size: 19,
                      color: fx.autoPreamp ? activeGreen : muted,
                    ),
                    title: 'Auto Preamp',
                    statusBadge: preampBadge,
                    value: fx.autoPreamp,
                    onChanged: fxCtrl.setAutoPreamp,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SoundLabMiniControlTile(
                    key: const Key('eq_limiter_toggle'),
                    icon: SoundLabLimiterSvgIcon(
                      size: 20,
                      color: limiterActive ? activeGreen : muted,
                    ),
                    title: 'True-Peak Limiter',
                    statusBadge: limiterActive
                        ? 'CEIL ${fx.limiterThresholdDb.toStringAsFixed(1)} dB'
                        : 'OFF',
                    value: limiterActive,
                    onChanged: fxCtrl.setLimiterEnabled,
                  ),
                ),
              ],
            ),
            if (!fx.autoPreamp) ...[
              const SizedBox(height: 10),
              StudioPrecisionFader(
                key: const Key('eq_manual_preamp_fader'),
                label: 'Preamp Gain',
                valueText: _formatSignedDb(fx.preampDb),
                value: fx.preampDb,
                min: -24.0,
                max: 24.0,
                defaultValue: 0.0,
                bipolar: true,
                compact: true,
                accent: SkiftPalette.sunnyYellow,
                onChanged: fxCtrl.setPreampDb,
              ),
            ],
            if (limiterActive) ...[
              const SizedBox(height: 10),
              StudioPrecisionFader(
                key: const Key('eq_limiter_threshold_fader'),
                label: 'Limiter Ceiling',
                valueText: '${fx.limiterThresholdDb.toStringAsFixed(1)} dBFS',
                value: fx.limiterThresholdDb,
                min: -12.0,
                max: 0.0,
                defaultValue: 0.0,
                compact: true,
                accent: activeGreen,
                onChanged: fxCtrl.setLimiterThresholdDb,
              ),
            ],
            const SizedBox(height: 14),

      ]),
      group([
            // 6. Per-Device Output Auto-Assign (Bluetooth / Wired / USB / Speaker)
            LabControls(fx:fx,ctrl:fxCtrl,accent:activeGreen),
            const SizedBox(height:12),
            SkiftDeviceAutoAssignCard(accent: activeGreen),
            const SizedBox(height: 18),
            Center(
              key: const Key('eq_powered_by_banner'),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      'Powered by',
                      style: SkiftTheme.mono(
                        color: muted.withAlpha(185),
                        size: 10.5,
                        weight: FontWeight.w500,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Image.asset(
                        'assets/brand/poweramp_eq_banner.png',
                        height: 14.5,
                        fit: BoxFit.contain,
                        color: fg.withAlpha(215),
                        colorBlendMode: BlendMode.srcIn,
                        filterQuality: FilterQuality.medium,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ]),
    ];
  }

  // ---------------------------------------------------------------------------
  // TEMPO & TAPE SECTION
  // ---------------------------------------------------------------------------

  List<Widget> _buildTempoSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    return [
      KeyedSubtree(
        key: const Key('fx_module_tempo'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoundLabToggleRow(
              key: const Key('fx_tape_mode_toggle'),
              icon: StudioModuleSvgIcon(
                StudioModuleGlyph.tempoTape,
                size: 22,
                color: fg,
              ),
              title: 'Tape Varispeed Mode',
              subtitle: 'Links pitch naturally to playback speed like real tape.',
              value: fx.tapeVarispeed,
              onChanged: fxCtrl.setTapeVarispeed,
            ),
            const SizedBox(height: 14),
            StudioTapeTransportStrip(
              speed: fx.speed,
              tapeVarispeed: fx.tapeVarispeed,
              wobble: fx.tapeWobble,
              crackle: fx.vinylCrackle,
              accent: activeGreen,
              onSpeedSelected: fxCtrl.setSpeed,
            ),
            const SizedBox(height: 14),
            StudioPrecisionFader(
              key: const Key('fx_slider_speed'),
              label: 'Playback Speed',
              valueText: '${fx.speed.toStringAsFixed(2)}x',
              value: fx.speed,
              min: 0.25,
              max: 2.50,
              defaultValue: 1.0,
              bipolar: true,
              accent: activeGreen,
              onChanged: fxCtrl.setSpeed,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              decoration: BoxDecoration(
                color: context.tokens.isClassic ? context.tokens.surface : SoundLabMinimalPalette.capsuleFill(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline, width: 0.7),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Tape Wobble',
                      valueText: '${(fx.tapeWobble * 100).round()}%',
                      value: fx.tapeWobble,
                      min: 0,
                      max: 1,
                      defaultValue: 0,
                      size: 52,
                      accent: SkiftPalette.sunnyYellow,
                      onChanged: fxCtrl.setTapeWobble,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Vinyl Crackle',
                      valueText: '${(fx.vinylCrackle * 100).round()}%',
                      value: fx.vinylCrackle,
                      min: 0,
                      max: 1,
                      defaultValue: 0,
                      size: 52,
                      accent: SkiftPalette.sunnyYellow,
                      onChanged: fxCtrl.setVinylCrackle,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: hairline),
            _buildCenteredResetAction(
              context: context,
              label: 'Reset Tempo & Tape',
              fg: fg,
              onTap: fxCtrl.resetTempoModule,
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // PITCH SHIFTER SECTION
  // ---------------------------------------------------------------------------

  List<Widget> _buildPitchSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    return [
      KeyedSubtree(
        key: const Key('fx_module_pitch'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _SoundLabSection.pitch.description,
              style: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 13.5,
                height: 1.38,
              ),
            ),
            const SizedBox(height: 20),
            StudioPrecisionFader(
              key: const Key('fx_slider_pitch'),
              label: 'Pitch Shift',
              valueText:
                  '${fx.pitchSemitones >= 0 ? '+' : ''}${fx.pitchSemitones.toStringAsFixed(1)} st · ${fx.pitch.toStringAsFixed(2)}x',
              value: fx.pitchSemitones,
              min: -12,
              max: 12,
              defaultValue: 0,
              bipolar: true,
              accent: activeGreen,
              onChanged: (v) =>
                  fxCtrl.setPitchSemitones((v * 2).round() / 2.0),
            ),
            const SizedBox(height: 18),
            Text(
              'SEMITONE PRESETS',
              style: context.text.labelSmall?.copyWith(
                color: muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final matchedIdx = _quickSemitones.indexWhere(
                  (st) => (fx.pitchSemitones - st).abs() < 0.25,
                );
                var nearestIdx = 4; // 0 st
                var bestDist = double.infinity;
                for (var i = 0; i < _quickSemitones.length; i++) {
                  final d = (fx.pitchSemitones - _quickSemitones[i]).abs();
                  if (d < bestDist) {
                    bestDist = d;
                    nearestIdx = i;
                  }
                }
                final reduceMotion = MediaQuery.disableAnimationsOf(context);
                return Container(
                  height: 38,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    color: context.tokens.isClassic ? context.tokens.surface : SoundLabMinimalPalette.capsuleFill(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: hairline, width: 0.7),
                  ),
                  child: PillGlideTrack(
                    count: _quickSemitones.length,
                    selectedIndex: matchedIdx >= 0 ? matchedIdx : nearestIdx,
                    gap: 2.0,
                    reduceMotion: reduceMotion,
                    pillDecoration: BoxDecoration(
                      color: matchedIdx >= 0
                          ? SoundLabMinimalPalette.capsuleActiveFill(context)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                      border: matchedIdx >= 0
                          ? Border.all(
                              color: activeGreen.withAlpha(180),
                              width: 1.0,
                            )
                          : null,
                    ),
                    child: Row(
                      children: [
                        for (var i = 0; i < _quickSemitones.length; i++) ...[
                          if (i > 0) const SizedBox(width: 2),
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                fxCtrl.setPitchSemitones(_quickSemitones[i]);
                              },
                              child: Center(
                                child: AnimatedDefaultTextStyle(
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 160),
                                  curve: Curves.easeOutCubic,
                                  style: SkiftTheme.mono(
                                    color: matchedIdx == i ? fg : muted,
                                    size: 11,
                                    weight: FontWeight.w700,
                                  ),
                                  child: Text(
                                    _quickSemitones[i] == 0
                                        ? '0'
                                        : '${_quickSemitones[i] > 0 ? '+' : ''}${_quickSemitones[i].toInt()}',
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            Divider(height: 1, color: hairline),
            _buildCenteredResetAction(
              context: context,
              label: 'Reset Pitch',
              fg: fg,
              onTap: fxCtrl.resetPitchModule,
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // CONVOLUTION REVERB SECTION
  // ---------------------------------------------------------------------------

  List<Widget> _buildReverbSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    return [
      KeyedSubtree(
        key: const Key('fx_module_reverb'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _SoundLabSection.reverb.description,
              style: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 13.5,
                height: 1.38,
              ),
            ),
            const SizedBox(height: 18),
            SoundLabCapsuleSegment<ReverbSpaceType>(
              items: ReverbSpaceType.values,
              selected: fx.reverbSpace,
              labelOf: (s) => s.label,
              onSelected: fxCtrl.setReverbSpace,
            ),
            const SizedBox(height: 14),
            StudioPrecisionFader(label:'Room size',valueText:'${fx.lab.roomSize.toStringAsFixed(2)}×',
              min:0.5,max:1.75,value:fx.lab.roomSize,defaultValue:1,accent:SkiftPalette.electricViolet,
              onChanged:(v)=>fxCtrl.setLabOptions(fx.lab.copyWith(roomSize:v)),),
            StudioPrecisionFader(label:'Reverb width',valueText:'${(fx.lab.reverbWidth*100).round()}%',
              min:0,max:2,value:fx.lab.reverbWidth,defaultValue:1,accent:SkiftPalette.electricViolet,
              onChanged:(v)=>fxCtrl.setLabOptions(fx.lab.copyWith(reverbWidth:v)),),
            StudioReverbIrScope(
              space: fx.reverbSpace,
              wet: fx.reverbWet,
              decaySec: fx.reverbDecay,
              preDelayMs: fx.reverbPreDelayMs,
              hfDampingHz: fx.reverbHfDampingHz,
              accent: context.tokens.isClassic && Theme.of(context).brightness == Brightness.light
                  ? activeGreen
                  : SkiftPalette.electricViolet,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              decoration: BoxDecoration(
                color: context.tokens.isClassic ? context.tokens.surface : SoundLabMinimalPalette.capsuleFill(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline, width: 0.7),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Wet Mix',
                      valueText: '${(fx.reverbWet * 100).round()}%',
                      value: fx.reverbWet,
                      min: 0,
                      max: 1,
                      defaultValue: 0,
                      size: 50,
                      accent: SkiftPalette.electricViolet,
                      onChanged: fxCtrl.setReverbWet,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Decay',
                      valueText: '${fx.reverbDecay.toStringAsFixed(1)}s',
                      value: fx.reverbDecay,
                      min: 0.3,
                      max: 8.0,
                      defaultValue: 2.8,
                      size: 50,
                      accent: SkiftPalette.electricViolet,
                      onChanged: fxCtrl.setReverbDecay,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Pre-Delay',
                      valueText: '${fx.reverbPreDelayMs.round()}ms',
                      value: fx.reverbPreDelayMs,
                      min: 0,
                      max: 200,
                      defaultValue: 20,
                      size: 50,
                      accent: SkiftPalette.electricViolet,
                      onChanged: fxCtrl.setReverbPreDelayMs,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'HF Damp',
                      valueText: _formatHz(fx.reverbHfDampingHz),
                      value: fx.reverbHfDampingHz,
                      min: 800,
                      max: 16000,
                      defaultValue: 8000,
                      size: 50,
                      accent: SkiftPalette.electricViolet,
                      onChanged: fxCtrl.setReverbHfDampingHz,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: hairline),
            _buildCenteredResetAction(
              context: context,
              label: 'Reset Reverb',
              fg: fg,
              onTap: fxCtrl.resetReverbModule,
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // STEREO DELAY SECTION
  // ---------------------------------------------------------------------------

  List<Widget> _buildDelaySectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    return [
      KeyedSubtree(
        key: const Key('fx_module_delay'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoundLabToggleRow(
              icon: StudioModuleSvgIcon(
                StudioModuleGlyph.stereoDelay,
                size: 22,
                color: fg,
              ),
              title: 'Ping-Pong Stereo',
              subtitle: 'Alternates echo repeats across left and right channels.',
              value: fx.delayPingPong,
              onChanged: fxCtrl.setDelayPingPong,
            ),
            const SizedBox(height: 14),
            StudioDelayTapScope(
              pingPong: fx.delayPingPong,
              mix: fx.delayMix,
              timeMs: fx.delayTimeMs,
              feedback: fx.delayFeedback,
              toneHz: fx.delayToneHz,
              accent: context.tokens.isClassic && Theme.of(context).brightness == Brightness.light
                  ? activeGreen
                  : SkiftPalette.tangerine,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              decoration: BoxDecoration(
                color: context.tokens.isClassic ? context.tokens.surface : SoundLabMinimalPalette.capsuleFill(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline, width: 0.7),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Mix',
                      valueText: '${(fx.delayMix * 100).round()}%',
                      value: fx.delayMix,
                      min: 0,
                      max: 1,
                      defaultValue: 0,
                      size: 50,
                      accent: SkiftPalette.tangerine,
                      onChanged: fxCtrl.setDelayMix,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Time',
                      valueText: '${fx.delayTimeMs.round()}ms',
                      value: fx.delayTimeMs,
                      min: 20,
                      max: 1000,
                      defaultValue: 320,
                      size: 50,
                      accent: SkiftPalette.tangerine,
                      onChanged: fxCtrl.setDelayTimeMs,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Feedback',
                      valueText: '${(fx.delayFeedback * 100).round()}%',
                      value: fx.delayFeedback,
                      min: 0,
                      max: 0.90,
                      defaultValue: 0.42,
                      size: 50,
                      accent: SkiftPalette.tangerine,
                      onChanged: fxCtrl.setDelayFeedback,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Echo Tone',
                      valueText: _formatHz(fx.delayToneHz),
                      value: fx.delayToneHz,
                      min: 400,
                      max: 14000,
                      defaultValue: 4500,
                      size: 50,
                      accent: SkiftPalette.tangerine,
                      onChanged: fxCtrl.setDelayToneHz,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: hairline),
            _buildCenteredResetAction(
              context: context,
              label: 'Reset Stereo Delay',
              fg: fg,
              onTap: fxCtrl.resetDelayModule,
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // STUTTER & AUTO-PAN SECTION
  // ---------------------------------------------------------------------------

  List<Widget> _buildStutterSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    return [
      KeyedSubtree(
        key: const Key('fx_module_stutter'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _SoundLabSection.stutter.description,
              style: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 13.5,
                height: 1.38,
              ),
            ),
            const SizedBox(height: 18),
            SoundLabCapsuleSegment<StutterShape>(
              items: StutterShape.values,
              selected: fx.stutterShape,
              labelOf: (s) => s.label,
              onSelected: fxCtrl.setStutterShape,
            ),
            const SizedBox(height: 14),
            StudioLfoGateScope(
              shape: fx.stutterShape,
              stutterDepth: fx.stutterDepth,
              stutterRateHz: fx.stutterRateHz,
              panDepth: fx.autoPanDepth,
              panRateHz: fx.autoPanRateHz,
              accent: context.tokens.isClassic && Theme.of(context).brightness == Brightness.light
                  ? activeGreen
                  : SkiftPalette.neonMagenta,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              decoration: BoxDecoration(
                color: context.tokens.isClassic ? context.tokens.surface : SoundLabMinimalPalette.capsuleFill(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline, width: 0.7),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Gate Depth',
                      valueText: '${(fx.stutterDepth * 100).round()}%',
                      value: fx.stutterDepth,
                      min: 0,
                      max: 1,
                      defaultValue: 0,
                      size: 50,
                      accent: SkiftPalette.neonMagenta,
                      onChanged: fxCtrl.setStutterDepth,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Gate Rate',
                      valueText: '${fx.stutterRateHz.toStringAsFixed(1)}Hz',
                      value: fx.stutterRateHz,
                      min: 0.5,
                      max: 24.0,
                      defaultValue: 8.0,
                      size: 50,
                      accent: SkiftPalette.neonMagenta,
                      onChanged: fxCtrl.setStutterRateHz,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Pan Depth',
                      valueText: '${(fx.autoPanDepth * 100).round()}%',
                      value: fx.autoPanDepth,
                      min: 0,
                      max: 1,
                      defaultValue: 0,
                      size: 50,
                      accent: SkiftPalette.iceCyan,
                      onChanged: fxCtrl.setAutoPanDepth,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Pan Rate',
                      valueText: '${fx.autoPanRateHz.toStringAsFixed(1)}Hz',
                      value: fx.autoPanRateHz,
                      min: 0.1,
                      max: 10.0,
                      defaultValue: 1.5,
                      size: 50,
                      accent: SkiftPalette.iceCyan,
                      onChanged: fxCtrl.setAutoPanRateHz,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: hairline),
            _buildCenteredResetAction(
              context: context,
              label: 'Reset Stutter & Auto-Pan',
              fg: fg,
              onTap: fxCtrl.resetStutterModule,
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // DRIVE & CHORUS SECTION
  // ---------------------------------------------------------------------------

  List<Widget> _buildDriveSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    return [
      KeyedSubtree(
        key: const Key('fx_module_drive'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _SoundLabSection.drive.description,
              style: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 13.5,
                height: 1.38,
              ),
            ),
            const SizedBox(height: 18),
            StudioWaveshaperScope(
              overdrive: fx.overdrive,
              bitcrusher: fx.bitcrusher,
              chorusMix: fx.chorusMix,
              chorusRateHz: fx.chorusRateHz,
              accent: context.tokens.isClassic && Theme.of(context).brightness == Brightness.light
                  ? activeGreen
                  : SkiftPalette.sunnyYellow,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              decoration: BoxDecoration(
                color: context.tokens.isClassic ? context.tokens.surface : SoundLabMinimalPalette.capsuleFill(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline, width: 0.7),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Overdrive',
                      valueText: '${(fx.overdrive * 100).round()}%',
                      value: fx.overdrive,
                      min: 0,
                      max: 1,
                      defaultValue: 0,
                      size: 50,
                      accent: SkiftPalette.sunnyYellow,
                      onChanged: fxCtrl.setOverdrive,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Bitcrush',
                      valueText: '${(fx.bitcrusher * 100).round()}%',
                      value: fx.bitcrusher,
                      min: 0,
                      max: 1,
                      defaultValue: 0,
                      size: 50,
                      accent: SkiftPalette.tangerine,
                      onChanged: fxCtrl.setBitcrusher,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Chorus Mix',
                      valueText: '${(fx.chorusMix * 100).round()}%',
                      value: fx.chorusMix,
                      min: 0,
                      max: 1,
                      defaultValue: 0,
                      size: 50,
                      accent: SkiftPalette.electricViolet,
                      onChanged: fxCtrl.setChorusMix,
                    ),
                  ),
                  Expanded(
                    child: StudioRotaryKnob(
                      label: 'Chorus Hz',
                      valueText: '${fx.chorusRateHz.toStringAsFixed(1)}Hz',
                      value: fx.chorusRateHz,
                      min: 0.1,
                      max: 8.0,
                      defaultValue: 1.2,
                      size: 50,
                      accent: SkiftPalette.electricViolet,
                      onChanged: fxCtrl.setChorusRateHz,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: hairline),
            _buildCenteredResetAction(
              context: context,
              label: 'Reset Drive & Chorus',
              fg: fg,
              onTap: fxCtrl.resetDriveModule,
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // TONE SHAPER SECTION
  // ---------------------------------------------------------------------------

  List<Widget> _buildToneSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      if (fx.boomBoxBassPlus) ...[
        Container(
          key: const Key('tone_boombox_bass_plus_lock'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xffff8249).withAlpha(isDark ? 34 : 24),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xffff8249).withAlpha(140),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.lock_rounded,
                size: 18,
                color: Color(0xffff8249),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bass & Treble are disabled while Bass+ is enabled in BoomBox Mode. Turn off Bass+ in BoomBox Mode to use your own settings.',
                  style: context.text.bodySmall?.copyWith(
                    color: fg,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      IgnorePointer(
        ignoring: fx.boomBoxBassPlus,
        child: Opacity(
          opacity: fx.boomBoxBassPlus ? 0.38 : 1.0,
          child: KeyedSubtree(
            key: const Key('fx_module_tone'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoundLabToggleRow(
              key: const Key('fx_tone_enabled_toggle'),
              icon: StudioModuleSvgIcon(
                StudioModuleGlyph.toneShaper,
                size: 22,
                color: fx.toneEnabled ? activeGreen : fg,
              ),
              title: 'Tone Shaper Power',
              subtitle: 'Independent Bass & Treble shelf bypass.',
              value: fx.toneEnabled,
              onChanged: fxCtrl.setToneEnabled,
            ),
            const SizedBox(height: 14),
            StudioToneShelfScope(
              bassGainDb: fx.bassGainDb,
              bassFreqHz: fx.bassFreqHz,
              trebleGainDb: fx.trebleGainDb,
              trebleFreqHz: fx.trebleFreqHz,
              bassAccent: SkiftPalette.coralRed,
              trebleAccent: activeGreen,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              decoration: BoxDecoration(
                color: context.tokens.isClassic ? context.tokens.surface : SoundLabMinimalPalette.capsuleFill(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline, width: 0.7),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Bass Gain',
                          valueText: _formatSignedDb(fx.bassGainDb),
                          value: fx.bassGainDb,
                          min: 0.0,
                          max: 15.0,
                          defaultValue: 0.0,
                          bipolar: false,
                          size: 50,
                          accent: SkiftPalette.coralRed,
                          onChanged: fxCtrl.setBassGainDb,
                        ),
                      ),
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Bass Freq',
                          valueText: '${fx.bassFreqHz.round()}Hz',
                          value: fx.bassFreqHz,
                          min: 20,
                          max: 250,
                          defaultValue: 90,
                          size: 50,
                          accent: SkiftPalette.coralRed,
                          onChanged: fxCtrl.setBassFreqHz,
                        ),
                      ),
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Bass Q',
                          valueText: fx.bassQ.toStringAsFixed(2),
                          value: fx.bassQ,
                          min: 0.1,
                          max: 2.0,
                          defaultValue: 0.80,
                          size: 50,
                          accent: SkiftPalette.coralRed,
                          onChanged: fxCtrl.setBassQ,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Treble Gain',
                          valueText: _formatSignedDb(fx.trebleGainDb),
                          value: fx.trebleGainDb,
                          min: 0.0,
                          max: 15.0,
                          defaultValue: 0.0,
                          bipolar: false,
                          size: 50,
                          accent: activeGreen,
                          onChanged: fxCtrl.setTrebleGainDb,
                        ),
                      ),
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Treble Freq',
                          valueText: _formatHz(fx.trebleFreqHz),
                          value: fx.trebleFreqHz,
                          min: 5000,
                          max: 15000,
                          defaultValue: 10000,
                          size: 50,
                          accent: activeGreen,
                          onChanged: fxCtrl.setTrebleFreqHz,
                        ),
                      ),
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Treble Q',
                          valueText: fx.trebleQ.toStringAsFixed(2),
                          value: fx.trebleQ,
                          min: 0.1,
                          max: 2.0,
                          defaultValue: 0.60,
                          size: 50,
                          accent: activeGreen,
                          onChanged: fxCtrl.setTrebleQ,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: hairline),
            _buildCenteredResetAction(
              context: context,
              label: 'Reset Tone Shaper',
              fg: fg,
              onTap: fxCtrl.resetToneModule,
            ),
          ],
        ),
      ),
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // DYNAMICS COMPRESSOR SECTION
  // ---------------------------------------------------------------------------

  List<Widget> _buildCompressorSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    return [
      KeyedSubtree(
        key: const Key('fx_module_comp'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _SoundLabSection.compressor.description,
              style: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 13.5,
                height: 1.38,
              ),
            ),
            const SizedBox(height: 16),
            StudioSegmentedSelector<CompressorPreset>(
              items: CompressorPreset.values,
              selected: fx.compPreset,
              labelOf: (p) => p.label,
              accent: activeGreen,
              onSelected: fxCtrl.applyCompressorPreset,
            ),
            const SizedBox(height: 14),
            StudioCompTransferBridge(
              thresholdDb: fx.compThresholdDb,
              ratio: fx.compRatio,
              makeupDb: fx.compMakeupDb,
              mix: fx.compMix,
              grDb: fx.estimatedGainReductionDb,
              accent: activeGreen,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              decoration: BoxDecoration(
                color: context.tokens.isClassic ? context.tokens.surface : SoundLabMinimalPalette.capsuleFill(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline, width: 0.7),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Parallel Mix',
                          valueText: '${(fx.compMix * 100).round()}%',
                          value: fx.compMix,
                          min: 0,
                          max: 1,
                          defaultValue: 0,
                          size: 50,
                          accent: activeGreen,
                          onChanged: fxCtrl.setCompMix,
                        ),
                      ),
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Threshold',
                          valueText: '${fx.compThresholdDb.round()} dB',
                          value: fx.compThresholdDb,
                          min: -45,
                          max: 0,
                          defaultValue: -18,
                          size: 50,
                          accent: activeGreen,
                          onChanged: fxCtrl.setCompThresholdDb,
                        ),
                      ),
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Ratio',
                          valueText: '${fx.compRatio.toStringAsFixed(1)}:1',
                          value: fx.compRatio,
                          min: 1.5,
                          max: 20.0,
                          defaultValue: 4.0,
                          size: 50,
                          accent: activeGreen,
                          onChanged: fxCtrl.setCompRatio,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Makeup',
                          valueText: '+${fx.compMakeupDb.toStringAsFixed(1)}dB',
                          value: fx.compMakeupDb,
                          min: 0,
                          max: 15,
                          defaultValue: 0,
                          size: 50,
                          accent: SkiftPalette.sunnyYellow,
                          onChanged: fxCtrl.setCompMakeupDb,
                        ),
                      ),
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Attack',
                          valueText: '${fx.compAttackMs.round()}ms',
                          value: fx.compAttackMs,
                          min: 1,
                          max: 100,
                          defaultValue: 10,
                          size: 50,
                          accent: activeGreen,
                          onChanged: fxCtrl.setCompAttackMs,
                        ),
                      ),
                      Expanded(
                        child: StudioRotaryKnob(
                          label: 'Release',
                          valueText: '${fx.compReleaseMs.round()}ms',
                          value: fx.compReleaseMs,
                          min: 30,
                          max: 600,
                          defaultValue: 180,
                          size: 50,
                          accent: activeGreen,
                          onChanged: fxCtrl.setCompReleaseMs,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: hairline),
            _buildCenteredResetAction(
              context: context,
              label: 'Reset Compressor',
              fg: fg,
              onTap: fxCtrl.resetCompModule,
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // SPATIAL, STEREOX PRO & SMART MONO SECTION
  // ---------------------------------------------------------------------------

  bool _isSpatialStagePresetActive(AudioFxState fx, String presetId) {
    return switch (presetId) {
      'neutral' => !fx.isSpatialActive,
      'wide_stereox' => !fx.monoDownmix &&
          !fx.spatial8d &&
          (fx.stereoWidth - 1.38).abs() < 0.03 &&
          (fx.stereoExpander - 0.58).abs() < 0.03 &&
          (fx.monoBassHz - 120.0).abs() < 5.0 &&
          (fx.centerFocusDb - 1.0).abs() < 0.2,
      'concert_stage' => !fx.monoDownmix &&
          !fx.spatial8d &&
          (fx.stereoWidth - 1.65).abs() < 0.03 &&
          (fx.stereoExpander - 0.85).abs() < 0.03 &&
          (fx.monoBassHz - 140.0).abs() < 5.0,
      'studio_crossfeed' => !fx.monoDownmix &&
          !fx.spatial8d &&
          (fx.crossfeedLevel - 0.55).abs() < 0.03 &&
          (fx.monoBassHz - 90.0).abs() < 5.0,
      'club_mono' =>
        fx.monoDownmix && fx.monoMode == MonoMixMode.sum && !fx.spatial8d,
      _ => false,
    };
  }

  List<Widget> _buildSpatialSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final capsuleFill = context.tokens.isClassic ? context.tokens.surface : SoundLabMinimalPalette.capsuleFill(context);
    final effectiveRadarWidth = fx.monoDownmix
        ? 0.0
        : (fx.stereoWidth + fx.stereoExpander * 0.95).clamp(0.0, 2.0);
    final monoBassLabel = fx.monoBassHz < 55
        ? (fx.stereoExpander > 0.01 && !fx.monoDownmix ? 'Auto 115 Hz' : 'Off')
        : '${fx.monoBassHz.round()} Hz';
    const stagePresets = <(String, String)>[
      ('neutral', 'Neutral'),
      ('wide_stereox', 'Wide StereoX'),
      ('concert_stage', 'Concert Stage'),
      ('studio_crossfeed', 'BS2B Crossfeed'),
      ('club_mono', 'Club Mono'),
    ];

    return [
      KeyedSubtree(
        key: const Key('fx_module_spatial'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'AUDIO SERVICES (PRE-EQ)',
                  style: context.text.labelSmall?.copyWith(
                    color: muted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.05,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  key: const Key('deck_open_audio_services_sheet'),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    QualityPickerSheet.show(context);
                  },
                  child: Text(
                    'All engines',
                    style: context.text.labelSmall?.copyWith(
                      color: fg,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            CompactAudioServicesStrip(
              selectedService: fx.spatialAudioService,
              onSelectService: fxCtrl.setSpatialAudioService,
            ),
            const SizedBox(height: 16),
            Text(
              'SOUNDSTAGE PRESETS',
              style: context.text.labelSmall?.copyWith(
                color: muted,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.05,
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final activeIdx = stagePresets.indexWhere(
                  (entry) => _isSpatialStagePresetActive(fx, entry.$1),
                );
                final reduceMotion = MediaQuery.disableAnimationsOf(context);
                return Container(
                  height: 38,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: capsuleFill,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: hairline, width: 0.7),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: ScrollablePillGlideTrack(
                      selectedIndex: activeIdx,
                      gap: 4.0,
                      reduceMotion: reduceMotion,
                      pillDecoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : Colors.black.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: fg.withValues(alpha: 0.42),
                          width: 0.85,
                        ),
                      ),
                      items: [
                        for (var i = 0; i < stagePresets.length; i++)
                          GestureDetector(
                            key: Key('fx_spatial_preset_${stagePresets[i].$1}'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              fxCtrl.applySpatialStagePreset(
                                stagePresets[i].$1,
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 7,
                              ),
                              child: Center(
                                child: AnimatedDefaultTextStyle(
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 160),
                                  curve: Curves.easeOutCubic,
                                  style: (context.text.labelMedium ??
                                          const TextStyle())
                                      .copyWith(
                                    color: activeIdx == i ? fg : muted,
                                    fontSize: 12,
                                    fontWeight: activeIdx == i
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                  ),
                                  child: Text(stagePresets[i].$2),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: capsuleFill,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline, width: 0.65),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'STEREOX PRO EXPANDER',
                        style: context.text.labelSmall?.copyWith(
                          color: muted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const Spacer(),
                      if (fx.monoDownmix)
                        Text(
                          'Paused by Mono',
                          style: context.text.labelSmall?.copyWith(
                            color: muted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 108,
                        child: StudioSpatial8dRadar(
                          height: 118,
                          enabled8d: fx.spatial8d && !fx.masterBypass && !MediaQuery.disableAnimationsOf(context) && !ref.read(appSettingsProvider).reduceMotion,
                          orbitHz: fx.orbit8dSpeedHz,
                          pan: fx.stereoPan,
                          stereoWidth: effectiveRadarWidth,
                          accent: SkiftPalette.iceCyan,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 160),
                          opacity: fx.monoDownmix ? 0.45 : 1.0,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StudioPrecisionFader(
                                key: const Key('fx_stereox_expander_fader'),
                                label: 'StereoX Depth',
                                valueText:
                                    '${(fx.stereoExpander * 100).round()}%',
                                value: fx.stereoExpander,
                                min: 0,
                                max: 1.0,
                                defaultValue: 0.0,
                                compact: true,
                                accent: SkiftPalette.iceCyan,
                                onChanged: fxCtrl.setStereoExpander,
                              ),
                              StudioPrecisionFader(
                                key: const Key('fx_stereo_width_fader'),
                                label: 'Stereo Width',
                                valueText: '${(fx.stereoWidth * 100).round()}%',
                                value: fx.stereoWidth,
                                min: 0,
                                max: 2.0,
                                defaultValue: 1.0,
                                bipolar: true,
                                compact: true,
                                accent: SkiftPalette.iceCyan,
                                onChanged: fxCtrl.setStereoWidth,
                              ),
                              StudioPrecisionFader(
                                key: const Key('fx_center_focus_fader'),
                                label: 'Center Vocal Focus',
                                valueText: _formatSignedDb(fx.centerFocusDb),
                                value: fx.centerFocusDb,
                                min: -6.0,
                                max: 6.0,
                                defaultValue: 0.0,
                                bipolar: true,
                                compact: true,
                                accent: SkiftPalette.iceCyan,
                                onChanged: fxCtrl.setCenterFocusDb,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Divider(height: 1, color: hairline),
                  const SizedBox(height: 10),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: fx.monoDownmix ? 0.45 : 1.0,
                    child: Column(
                      children: [
                        Row(children: [
                          const Expanded(child: Text('Mono bass · 120 Hz')),
                          Switch.adaptive(
                            key: const Key('lab_mono_120'),
                            value: fx.monoBassHz == 120,
                            onChanged: (v) => fxCtrl.setMonoBassHz(v ? 120 : 0),
                          ),
                        ],),
                        StudioPrecisionFader(
                          key: const Key('fx_mono_bass_fader'),
                          label: 'Mono Bass Crossover',
                          valueText: monoBassLabel,
                          value: fx.monoBassHz < 55 ? 50.0 : fx.monoBassHz,
                          min: 50,
                          max: 300,
                          defaultValue: 50,
                          compact: true,
                          accent: SkiftPalette.iceCyan,
                          onChanged: fxCtrl.setMonoBassHz,
                        ),
                        StudioPrecisionFader(
                          key: const Key('fx_crossfeed_fader'),
                          label: 'BS2B Headphone Crossfeed',
                          valueText: '${(fx.crossfeedLevel * 100).round()}%',
                          value: fx.crossfeedLevel,
                          min: 0,
                          max: 1.0,
                          defaultValue: 0.0,
                          compact: true,
                          accent: SkiftPalette.iceCyan,
                          onChanged: fxCtrl.setCrossfeedLevel,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SoundLabToggleRow(
              key: const Key('fx_mono_downmix_toggle'),
              icon: Icon(Icons.join_inner_rounded, size: 21, color: fg),
              title: 'Smart Mono',
              subtitle:
                  'Sums L+R or mirrors a single channel for one-earbud listening.',
              value: fx.monoDownmix,
              onChanged: fxCtrl.setMonoDownmix,
            ),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 180),
              crossFadeState: fx.monoDownmix
                  ? CrossFadeState.showFirst
                  : CrossFadeState.showSecond,
              firstChild: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoundLabCapsuleSegment<MonoMixMode>(
                  key: const Key('fx_mono_mode_segment'),
                  items: MonoMixMode.values,
                  selected: fx.monoMode,
                  labelOf: (m) => m.label,
                  onSelected: fxCtrl.setMonoMode,
                ),
              ),
              secondChild: const SizedBox.shrink(),
            ),
            Divider(height: 1, color: hairline),
            SoundLabToggleRow(
              key: const Key('fx_swap_channels_toggle'),
              icon: Icon(Icons.swap_horiz_rounded, size: 21, color: fg),
              title: 'Swap L / R Channels',
              subtitle: 'Reverses stereo Left and Right output channels.',
              value: fx.swapChannels,
              onChanged: fxCtrl.setSwapChannels,
            ),
            Divider(height: 1, color: hairline),
            SoundLabToggleRow(
              key: const Key('fx_8d_toggle'),
              icon: StudioModuleSvgIcon(
                StudioModuleGlyph.spatial8d,
                size: 22,
                color: fg,
              ),
              title: '8D Binaural Orbit',
              subtitle:
                  'Smart music-reactive 360° HRTF orbit & room halo.',
              value: fx.spatial8d,
              onChanged: fxCtrl.toggleSpatial8d,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: capsuleFill,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hairline, width: 0.65),
              ),
              child: Column(
                children: [
                  SoundLabCapsuleSegment<bool>(
                    key:const Key('lab_pan_law'),items:const [false,true],selected:fx.lab.constantPower,
                    labelOf:(v)=>v?'Constant power':'Linear balance',
                    onSelected:(v)=>fxCtrl.setLabOptions(fx.lab.copyWith(constantPower:v)),
                  ),
                  StudioPrecisionFader(
                    label: 'Stereo Pan',
                    valueText: _formatPan(fx.stereoPan),
                    value: fx.stereoPan,
                    min: -1,
                    max: 1,
                    defaultValue: 0,
                    bipolar: true,
                    compact: true,
                    accent: SkiftPalette.iceCyan,
                    onChanged: fxCtrl.setStereoPan,
                  ),
                  StudioPrecisionFader(
                    label: '8D Orbit Speed',
                    valueText: '${fx.orbit8dSpeedHz.toStringAsFixed(2)} Hz',
                    value: fx.orbit8dSpeedHz,
                    min: 0.05,
                    max: 1.50,
                    defaultValue: 0.14,
                    compact: true,
                    accent: SkiftPalette.iceCyan,
                    onChanged: fxCtrl.setOrbit8dSpeedHz,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: hairline),
            _buildCenteredResetAction(
              context: context,
              label: 'Reset Spatial & StereoX',
              fg: fg,
              onTap: fxCtrl.resetSpatialModule,
            ),
          ],
        ),
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // HEADPHONE AUTOEQ SECTION
  // ---------------------------------------------------------------------------

  List<Widget> _buildAutoEqSectionBody({
    required BuildContext context,
    required AudioFxState fx,
    required AudioFxNotifier fxCtrl,
    required Color fg,
    required Color muted,
    required Color hairline,
    required Color activeGreen,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = context.tokens.isClassic ? context.tokens.surface : isDark
        ? const Color(0xFF0E1014)
        : SoundLabMinimalPalette.lightCard;

    return [
      KeyedSubtree(
        key: const Key('fx_module_autoeq'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _SoundLabSection.autoeq.description,
              style: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 13.5,
                height: 1.38,
              ),
            ),
            const SizedBox(height: 16),
            AutoEqCalibrationCard(
              key: const Key('sound_lab_autoeq_card'),
              cardBg: cardBg,
              isDark: isDark,
              fg: fg,
              muted: muted,
              hairline: hairline,
              resultsMaxHeight: 340,
            ),
            if (fx.activeAutoEq != null) ...[
              const SizedBox(height: 12),
              _buildCenteredResetAction(
                context: context,
                label: 'Clear AutoEQ Calibration',
                fg: fg,
                onTap: () => fxCtrl.selectAutoEq(null),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _buildCenteredResetAction({
    required BuildContext context,
    required String label,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          child: Text(
            label,
            style: context.text.bodyMedium?.copyWith(
              color: fg,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _MinimalPillChip extends StatelessWidget {
  const _MinimalPillChip({
    required this.label,
    required this.accent,
    required this.highlighted,
    required this.onTap,
    this.svgMarkup,
    this.onLongPress,
    super.key,
  });

  /// iOS-style machined-duotone Hi-Res audio waveform badge SVG.
  static const String qualitySvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="2.8" y="4.5" width="18.4" height="15" rx="4.2" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.65"/>
  <path d="M7.2 13.8V10.2M10.4 15.6V8.4M13.6 14.4V9.6M16.8 13.0V11.0" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"/>
</svg>
''';

  /// iOS-style machined-duotone rounded preset bookmark-plus SVG.
  static const String saveSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M6.2 4.8C6.2 3.8 7.0 3.0 8.0 3.0H16.0C17.0 3.0 17.8 3.8 17.8 4.8V20.2L12.0 16.4L6.2 20.2V4.8Z" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.65" stroke-linejoin="round"/>
  <path d="M12 7.5V12.3M9.6 9.9H14.4" stroke="currentColor" stroke-width="1.65" stroke-linecap="round"/>
</svg>
''';

  final String label;
  final String? svgMarkup;
  final Color accent;
  final bool highlighted;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final fg = SoundLabMinimalPalette.primaryText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    final itemColor = highlighted ? accent : fg;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      onLongPress: onLongPress,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: svgMarkup != null ? 10 : 9,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: highlighted
              ? accent.withAlpha(26)
              : SoundLabMinimalPalette.capsuleFill(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted ? accent.withAlpha(135) : hairline,
            width: 0.75,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (svgMarkup != null) ...[
              SvgPicture.string(
                svgMarkup!,
                width: 13,
                height: 13,
                colorFilter: ColorFilter.mode(itemColor, BlendMode.srcIn),
              ),
              const SizedBox(width: 4.5),
            ],
            Text(
              label,
              maxLines: 1,
              style: context.text.labelMedium?.copyWith(
                color: itemColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaveCustomPresetDialog extends StatefulWidget {
  const _SaveCustomPresetDialog({this.initialName});

  final String? initialName;

  @override
  State<_SaveCustomPresetDialog> createState() =>
      _SaveCustomPresetDialogState();
}

class _SaveCustomPresetDialogState extends State<_SaveCustomPresetDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AlertDialog(
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: tokens.border),
      ),
      title: Text(
        'Save Custom Preset',
        style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: context.text.bodyMedium,
        decoration: const InputDecoration(
          hintText: 'e.g. Late Night Vinyl',
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: TextStyle(color: tokens.inkMuted),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: tokens.accent,
            foregroundColor: tokens.onAccent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
