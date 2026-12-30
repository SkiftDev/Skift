import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/audio_fx_state.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/inline_svg_icons.dart';

/// Compact horizontal Audio Effects tabs rail for Home (`PulseScreen`).
/// Renders only the actual horizontal effect tabs with duotone SVG icons.
class EffectsTabBar extends ConsumerWidget {
  const EffectsTabBar({super.key});

  Color _readableAccent(Color accent, bool isDark) {
    if (isDark) return accent;
    final hsl = HSLColor.fromColor(accent);
    return hsl.withLightness((hsl.lightness * 0.62).clamp(0.22, 0.42)).toColor();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final activeMacro = ref.watch(
      audioFxProvider.select((s) => s.activeMacro),
    );
    final customMode = ref.watch(
      audioFxProvider.select((s) => s.customMode),
    );
    final haptics = ref.watch(
      appSettingsProvider.select((s) => s.hapticsEnabled),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      key: const Key('home_effects_tab_menu'),
      height: 32,
      child: ListView.separated(
        key: const Key('home_effects_tab_rail'),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        scrollDirection: Axis.horizontal,
        physics: SkiftScrollPhysics.horizontal,
        itemCount: VibeMacro.values.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          if (index == VibeMacro.values.length) {
            final active = customMode;
            final accent = tokens.accent;
            final readable = _readableAccent(accent, isDark);
            return Semantics(
              button: true,
              selected: active,
              label: 'Custom audio effect',
              child: GestureDetector(
                key: const Key('fx_tab_custom'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (haptics) HapticFeedback.selectionClick();
                  ref.read(audioFxProvider.notifier).selectCustomMode();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 190),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    gradient: active
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              accent.withAlpha(isDark ? 48 : 42),
                              accent.withAlpha(isDark ? 18 : 14),
                            ],
                          )
                        : null,
                    color: active ? null : tokens.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: active
                          ? readable.withAlpha(isDark ? 215 : 190)
                          : tokens.border.withAlpha(185),
                      width: active ? 1.25 : 0.9,
                    ),
                    boxShadow: active && isDark
                        ? [
                            BoxShadow(
                              color: accent.withAlpha(36),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 14,
                        color: active
                            ? readable
                            : (isDark
                                ? tokens.ink.withAlpha(215)
                                : tokens.ink.withAlpha(195)),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Custom',
                        style: context.text.titleSmall?.copyWith(
                          fontSize: 11.5,
                          height: 1.0,
                          fontWeight:
                              active ? FontWeight.w800 : FontWeight.w600,
                          color: active ? readable : tokens.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          final macro = VibeMacro.values[index];
          final active = !customMode && activeMacro == macro;
          final accent = macro.accentColor;
          final readable = _readableAccent(accent, isDark);

          return Semantics(
            button: true,
            selected: active,
            label: '${macro.label} audio effect',
            child: GestureDetector(
              key: Key('fx_tab_${macro.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (haptics) HapticFeedback.selectionClick();
                ref.read(audioFxProvider.notifier).selectMacro(macro);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  gradient: active
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            accent.withAlpha(isDark ? 48 : 42),
                            accent.withAlpha(isDark ? 18 : 14),
                          ],
                        )
                      : null,
                  color: active ? null : tokens.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: active
                        ? readable.withAlpha(isDark ? 215 : 190)
                        : tokens.border.withAlpha(185),
                    width: active ? 1.25 : 0.9,
                  ),
                  boxShadow: active && isDark
                      ? [
                          BoxShadow(
                            color: accent.withAlpha(36),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    buildInlineOrAssetSvg(
                      macro.svgAsset,
                      key: Key('fx_svg_${macro.id}'),
                      size: 14,
                      colorFilter: ColorFilter.mode(
                        active
                            ? readable
                            : (isDark
                                ? tokens.ink.withAlpha(215)
                                : tokens.ink.withAlpha(195)),
                        BlendMode.srcIn,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      macro.label,
                      style: context.text.titleSmall?.copyWith(
                        fontSize: 11.5,
                        height: 1.0,
                        fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                        color: active ? readable : tokens.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
