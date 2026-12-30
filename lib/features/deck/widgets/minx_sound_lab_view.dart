import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../shared/widgets/skift_luxury_switch.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import 'sound_lab_minimal_widgets.dart';
import 'sound_tuning_screen.dart';

/// Descriptor for one DSP tool row rendered in [MinxSoundLabView], keeping
/// navigation coupled to [DeckScreen]'s real dedicated tool screens.
class MRSoundLabModuleItem {
  const MRSoundLabModuleItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.statusLabel,
    required this.icon,
    required this.accent,
    required this.isActive,
    required this.onTap,
    this.onToggle,
  });

  final String id;
  final String title;
  final String subtitle;
  final String statusLabel;
  final IconData icon;
  final Color accent;
  final bool isActive;
  final VoidCallback onTap;
  final ValueChanged<bool>? onToggle;
}

/// MinX-M3E **Sound Lab** view.
///
/// MinX-M3E-style monochrome Liquid Glass signal summary card with live EQ curve
/// above MinX-M3E iOS inset grouped DSP modules & preset pills. Tapping any
/// module opens the full real DSP editor from [DeckScreen].
class MinxSoundLabView extends ConsumerWidget {
  const MinxSoundLabView({
    required this.fx,
    required this.modules,
    required this.hPad,
    required this.physics,
    required this.onToggleBypass,
    required this.onOpenEqualizer,
    required this.onOpenEqPresets,
    required this.onResetAll,
    required this.onCycleQuality,
    required this.onApplyPreset,
    super.key,
  });

  final AudioFxState fx;
  final List<MRSoundLabModuleItem> modules;
  final double hPad;
  final ScrollPhysics physics;
  final VoidCallback onToggleBypass;
  final VoidCallback onOpenEqualizer;
  final VoidCallback onOpenEqPresets;
  final VoidCallback onResetAll;
  final VoidCallback onCycleQuality;
  final ValueChanged<EqPreset> onApplyPreset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final bottomInset = MinxPalette.bottomScrollClearance(context);
    final bypassed = fx.masterBypass;
    final accent = bypassed
        ? MinxPalette.secondaryLabel(context)
        : MinxPalette.signalGreen(context);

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
              m.id == 'reverb' ||
              m.id == 'delay' ||
              m.id == 'spatial' ||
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

    return ColoredBox(
      color: MinxPalette.canvas(context),
      child: Column(
        children: [
          // 1. MinX-M3E large title header + glass controls
          MinxGlassHeader(
            key: const Key('minx_sound_lab_header'),
            title: 'Sound Lab',
            badge: MinxFidelityBadge(
              label: fx.quality.shortLabel,
              accent: MinxPalette.signalGreen(context),
              filled: true,
            ),
            padding: EdgeInsets.fromLTRB(hPad + 2, 12, hPad, 10),
            actions: [
              MinxGlassIconButton(
                key: const Key('minx_sound_lab_reset_btn'),
                icon: Icons.restart_alt_rounded,
                tooltip: 'Reset DSP',
                onTap: onResetAll,
              ),
              MinxGlassIconButton(
                key: const Key('minx_sound_lab_bypass_btn'),
                icon: bypassed
                    ? Icons.power_off_rounded
                    : Icons.power_settings_new_rounded,
                tooltip: bypassed ? 'Enable DSP' : 'Bypass DSP',
                active: !bypassed,
                accentColor: MinxPalette.signalGreen(context),
                onTap: onToggleBypass,
              ),
            ],
          ),

          // 2. Scrollable studio overview
          Expanded(
            child: ListView(
              physics: physics,
              padding: EdgeInsets.fromLTRB(hPad, 4, hPad, bottomInset),
              children: [
                // MinX-M3E monochrome Liquid Glass live EQ summary card
                MinxGlassSurface(
                  reduceMotion: reduceMotion,
                  strong: true,
                  borderRadius: MinxPalette.radiusCard + 2,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          MinxFidelityBadge(
                            label: bypassed ? 'BYPASS' : 'ENGINE LIVE',
                            accent: bypassed
                                ? MinxPalette.accentRedDark
                                : MinxPalette.signalGreen(context),
                            filled: true,
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: onCycleQuality,
                            child: MinxFidelityBadge(
                              label: fx.quality.shortLabel,
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: onOpenEqPresets,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: MinxPalette.elevatedFill(context),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: MinxPalette.glassBorder(context),
                                  width: 0.7,
                                ),
                              ),
                              child: Text(
                                fx.activeEqPresetLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: MinxPalette.label(context),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SoundLabEqLiveCurveCard(
                        bands: fx.activeGraphicGains,
                        preampDb: fx.preampDb,
                        presetLabel: fx.activeEqPresetLabel,
                        bypassed: bypassed,
                        accent: accent,
                        onTap: onOpenEqualizer,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _MRStudioQuickButton(
                              label: bypassed ? 'Resume DSP' : 'Bypass All',
                              icon: bypassed
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                              primary: !bypassed,
                              onTap: onToggleBypass,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MRStudioQuickButton(
                              label: 'Open EQ',
                              icon: Icons.equalizer_rounded,
                              primary: false,
                              onTap: onOpenEqualizer,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),
                MinxGroupedRow(
                  key: const Key('sound_tuning'),
                  icon: Icons.tune_rounded,
                  iconColor: MinxPalette.signalGreen(context),
                  title: 'Personalize your sound',
                  subtitle: 'Compare, tune and save a preset',
                  onTap: () => SoundTuningScreen.show(context),
                ),
                // Quick Preset strip
                const MinxSectionHeader(
                  title: 'EQ Presets',
                  uppercase: true,
                  padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
                ),
                if (fx.boomBoxBassPlus)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      key: const Key('minx_eq_boombox_bass_plus_lock'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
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
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                IgnorePointer(
                  ignoring: fx.boomBoxBassPlus,
                  child: Opacity(
                    opacity: fx.boomBoxBassPlus ? 0.38 : 1.0,
                    child: SizedBox(
                      height: 36,
                      child: ListView.separated(
                        primary: false,
                        scrollDirection: Axis.horizontal,
                        physics: SkiftScrollPhysics.horizontal,
                        itemCount: EqPreset.values.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) {
                          final preset = EqPreset.values[idx];
                          final active = !fx.isEqCustom &&
                              fx.activeSavedPresetId == null &&
                              fx.eqPreset == preset;
                          return MinxGlassPill(
                            label: preset.label,
                            selected: active,
                            onTap: () => onApplyPreset(preset),
                          );
                        },
                      ),
                    ),
                  ),
                ),

                // MinX-M3E inset grouped module sections
                if (eqModules.isNotEmpty) ...[
                  const MinxSectionHeader(
                    title: 'Equalization & Calibration',
                    uppercase: true,
                    padding: EdgeInsets.fromLTRB(4, 20, 4, 8),
                  ),
                  _buildModuleGroup(eqModules),
                ],
                if (spaceModules.isNotEmpty) ...[
                  const MinxSectionHeader(
                    title: 'Space & Modulation',
                    uppercase: true,
                    padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
                  ),
                  _buildModuleGroup(spaceModules),
                ],
                if (dynamicsModules.isNotEmpty) ...[
                  const MinxSectionHeader(
                    title: 'Dynamics & Character',
                    uppercase: true,
                    padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
                  ),
                  _buildModuleGroup(dynamicsModules),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModuleGroup(List<MRSoundLabModuleItem> items) {
    return MinxGroupedCard(
      dividerIndent: 58,
      children: [
        for (final m in items)
          MinxGroupedRow(
            key: Key('mr_dsp_${m.id}'),
            icon: m.icon,
            iconColor: m.isActive ? m.accent : const Color(0xFF48484A),
            title: m.title,
            subtitle: m.subtitle,
            badgeText: m.statusLabel,
            badgeColor: m.isActive ? m.accent : null,
            trailing: m.onToggle != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SkiftLuxurySwitch(
                        value: m.isActive,
                        onChanged: m.onToggle!,
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: Color(0xFF8E8E93),
                      ),
                    ],
                  )
                : null,
            onTap: m.onTap,
          ),
      ],
    );
  }
}

class _MRStudioQuickButton extends StatelessWidget {
  const _MRStudioQuickButton({
    required this.label,
    required this.icon,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = primary
        ? MinxPalette.monoPillBg(context)
        : MinxPalette.elevatedFill(context);
    final fg = primary
        ? MinxPalette.monoPillFg(context)
        : MinxPalette.label(context);

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
