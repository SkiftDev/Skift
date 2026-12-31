import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../core/theme/ui_dpi_scale_scope.dart';
import '../../../shared/widgets/appearance_controls.dart';
import '../../../shared/widgets/tyfs_icons.dart';

class ThemeModeSelector extends ConsumerWidget {
  const ThemeModeSelector({this.compact = false, super.key});
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppearanceSegments(
          key: const Key('settings_theme_switcher'),
          selected: mode,
          choices: const {
            ThemeMode.dark: 'Dark',
            ThemeMode.light: 'Light',
            ThemeMode.system: 'System',
          },
          optionKey: (v) => Key('theme_option_${v.name}'),
          onChanged: ref.read(themeModeProvider.notifier).setThemeMode,
        ),
        if (!compact) ...[
          const SizedBox(height: 18),
          const AppearanceSample(tracks: 3),
          if (mode == ThemeMode.system)
            const AppearanceNote(
              'Follows your device’s light and dark settings.',
            ),
        ],
      ],
    );
  }
}

class AppFontSelector extends ConsumerWidget {
  const AppFontSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final font = ref.watch(appSettingsProvider.select((s) => s.fontFamily));
    final colors = context.tokens;
    return Column(
      key: const Key('settings_font_selector'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppearanceSample(font: font, showProgress: true),
        const SizedBox(height: 18),
        AppearanceGroup(
          children: [
            for (final face in AppFontFamily.values)
              AppearanceChoice(
                key: Key('font_option_${face.id}'),
                selected: font == face,
                onTap: () =>
                    ref.read(appSettingsProvider.notifier).setFontFamily(face),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      face.label,
                      style: face.textStyle(
                        color: colors.ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Aa Bb Cc  0123456789',
                      style:
                          face.textStyle(color: colors.inkMuted, fontSize: 14),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class AppleXFontSizeSelector extends ConsumerWidget {
  const AppleXFontSizeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = ref.watch(appSettingsProvider.select((s) => s.appleXFontSize));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppearanceSegments(
          key: const Key('apple_x_font_size_selector'),
          choices: {for (final v in AppleXFontSize.values) v: v.label},
          selected: size,
          optionKey: (v) => Key('font_size_option_${v.percent}'),
          onChanged: ref.read(appSettingsProvider.notifier).setAppleXFontSize,
        ),
        const SizedBox(height: 18),
        const AppearanceSample(tracks: 3),
        const AppearanceNote(
          'Adjusts text size relative to your device’s text size. Artwork and controls keep their size.',
        ),
      ],
    );
  }
}

class ScreenSizeSelector extends ConsumerWidget {
  const ScreenSizeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (context.tokens.isAppleX) {
      return const AppearanceNote('AppleX sets the screen size automatically.');
    }
    final size = ref.watch(appSettingsProvider.select((s) => s.screenSize));
    return Column(
      key: const Key('settings_screen_size_selector'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppearanceSegments(
          choices: {for (final v in AppScreenSize.values) v: v.label},
          selected: size,
          optionKey: (v) => Key('screen_size_option_${v.id}'),
          onChanged: ref.read(appSettingsProvider.notifier).setScreenSize,
        ),
        const SizedBox(height: 18),
        const AppearanceSample(tracks: 3),
        const AppearanceNote(
          'Adjusts text, artwork and controls throughout Skift. The default size is 100%.',
        ),
      ],
    );
  }
}

class AppIconSelector extends ConsumerWidget {
  const AppIconSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (context.tokens.isAppleX) {
      return const AppearanceNote('AppleX sets the icons automatically.');
    }
    final selected = ref.watch(appSettingsProvider.select((s) => s.iconFamily));
    final minx =
        ref.watch(appSettingsProvider.select((s) => s.uiStyle.isMinxM3e));
    final colors = context.tokens;
    return Column(
      key: const Key('settings_icon_selector'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (minx)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text(
              'MinX-M3E manages icons in UI Style.',
              key: Key('ui_icons_minx_disabled_notice'),
            ),
          ),
        IgnorePointer(
          ignoring: minx,
          child: Opacity(
            opacity: minx ? .5 : 1,
            child: AppearanceGroup(
              children: [
                for (final family in AppIconFamily.values)
                  AppearanceChoice(
                    key: Key('icon_option_${family.id}'),
                    selected: family == selected,
                    onTap: () => ref
                        .read(appSettingsProvider.notifier)
                        .setIconFamily(family),
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final name = Text(
                          family.label,
                          style:
                              context.text.titleSmall?.copyWith(fontSize: 15),
                        );
                        final icons = Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final glyph in const [
                              TyfsIconGlyph.bentoHome,
                              TyfsIconGlyph.heartFilled,
                              TyfsIconGlyph.radioWave,
                              TyfsIconGlyph.lyrics,
                            ])
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 5,
                                ),
                                child: TyfsIcon(
                                  glyph,
                                  size: 22,
                                  color: colors.ink,
                                  animateOnTap: false,
                                  iconFamily: family,
                                ),
                              ),
                          ],
                        );
                        if (bounds.maxWidth <
                            144 + MediaQuery.textScalerOf(context).scale(86)) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              name,
                              const SizedBox(height: 6),
                              FittedBox(fit: BoxFit.scaleDown, child: icons),
                            ],
                          );
                        }
                        return Row(children: [Expanded(child: name), icons]);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class AppColorSchemeSelector extends ConsumerWidget {
  const AppColorSchemeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (context.tokens.isAppleX) {
      return const AppearanceNote('AppleX sets the colors automatically.');
    }
    final scheme = ref.watch(appSettingsProvider.select((s) => s.colorScheme));
    final minimal =
        ref.watch(appSettingsProvider.select((s) => s.minimalColorScheme));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AppearanceGroup(
      key: const Key('app_color_scheme_selector'),
      children: [
        for (final option in AppColorScheme.values)
          AppearanceChoice(
            key: Key('color_scheme_option_${option.id}'),
            selected: !minimal && option == scheme,
            onTap: () =>
                ref.read(appSettingsProvider.notifier).setColorScheme(option),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dark ? option.swatchDark : option.swatchLight,
                  ),
                  child: const SizedBox.square(dimension: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    option.label,
                    style: context.text.titleSmall?.copyWith(fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class MinimalFeatureColorsSelector extends ConsumerWidget {
  const MinimalFeatureColorsSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (context.tokens.isAppleX) {
      return const AppearanceNote('AppleX sets the colors automatically.');
    }
    final toggles =
        ref.watch(appSettingsProvider.select((s) => s.minimalToggleColor));
    final output =
        ref.watch(appSettingsProvider.select((s) => s.minimalAudioOutputColor));
    final ctrl = ref.read(appSettingsProvider.notifier);
    final choices = {
      for (final color in MinimalFeatureColor.values)
        color: (color.label, color.resolve(Theme.of(context).brightness)),
    };
    Widget row(
      String id,
      String name,
      MinimalFeatureColor value,
      ValueChanged<MinimalFeatureColor> change,
    ) {
      return Padding(
        key: Key('${id}_row'),
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '$name · ${value.label}',
                style: context.text.titleSmall,
              ),
            ),
            const SizedBox(height: 6),
            AppearanceSwatches(
              choices: choices,
              selected: value,
              onChanged: change,
              optionKey: (v) => Key('${id}_${v.id}'),
              showLabels: false,
            ),
          ],
        ),
      );
    }

    return Column(
      key: const Key('minimal_feature_colors_selector'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Control colors', style: context.text.titleMedium),
            ),
            if (toggles != MinimalFeatureColor.defaultToggle ||
                output != MinimalFeatureColor.defaultAudioOutput)
              TextButton(
                key: const Key('minimal_feature_colors_reset'),
                onPressed: () {
                  ctrl.setMinimalToggleColor(MinimalFeatureColor.defaultToggle);
                  ctrl.setMinimalAudioOutputColor(MinimalFeatureColor.defaultAudioOutput);
                },
                child: const Text('Reset'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        AppearanceGroup(
          children: [
            row(
              'minimal_toggle_color',
              'Toggles',
              toggles,
              ctrl.setMinimalToggleColor,
            ),
            row(
              'minimal_audio_output_color',
              'Audio Output',
              output,
              ctrl.setMinimalAudioOutputColor,
            ),
          ],
        ),
      ],
    );
  }
}
