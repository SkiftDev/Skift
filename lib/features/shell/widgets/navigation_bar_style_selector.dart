import 'dart:ui' show ImageFilter;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/navigation_bar_style.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/appearance_controls.dart';
import '../../../shared/widgets/tyfs_icons.dart';

class NavigationBarStyleSelector extends ConsumerWidget {
  const NavigationBarStyleSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    final minx = settings.uiStyle.isMinxM3e;
    if (settings.uiStyle.isAppleX || context.tokens.isAppleX) {
      return const AppearanceNote('AppleX uses a fixed navigation bar.');
    }
    final style = settings.navigationBarStyle;

    return Column(
      key: const Key('settings_navigation_style_selector'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppearanceSegments(
          choices: {for (final v in NavigationBarStyle.values) v: v.label},
          selected: style,
          optionKey: (v) => Key('nav_style_option_${v.id}'),
          onChanged: ctrl.setNavigationBarStyle,
        ),
        const SizedBox(height: 18),
        _DockPreview(settings: settings),
        const SizedBox(height: 20),
        if (style == NavigationBarStyle.classic) ...[
          AppearanceSegments(
            key: const Key('classic_nav_bar_surface_selector'),
            title: 'Bar surface',
            choices: {for (final v in ClassicNavBarSurface.values) v: v.label},
            selected: settings.classicNavBarSurface,
            optionKey: (v) => Key('classic_nav_surface_${v.id}'),
            onChanged: ctrl.setClassicNavBarSurface,
          ),
          const SizedBox(height: 20),
          AppearanceSegments(
            key: const Key('classic_nav_bar_tone_selector'),
            title: 'Dock color',
            choices: {for (final v in ClassicNavBarTone.values) v: v.label},
            selected: settings.classicNavBarTone,
            optionKey: (v) => Key('classic_nav_tone_${v.id}'),
            onChanged: ctrl.setClassicNavBarTone,
          ),
          if (Theme.of(context).brightness == Brightness.light)
            const AppearanceNote('Dock color applies in dark mode.'),
        ] else ...[
          const AppearanceHeading('Pill surface'),
          AppearanceGroup(
            key: const Key('floating_nav_pill_surface_selector'),
            children: [
              LayoutBuilder(
                builder: (context, bounds) {
                  final columns = bounds.maxWidth <
                          MediaQuery.textScalerOf(context).scale(14) * 20
                      ? 2
                      : 3;
                  return Wrap(
                    children: [
                      for (final surface in FloatingNavPillSurface.values)
                        SizedBox(
                          width: bounds.maxWidth / columns,
                          child: _SurfaceOption(
                            key: Key('nav_pill_surface_${surface.id}'),
                            surface: surface,
                            selected:
                                surface == settings.floatingNavPillSurface,
                            onTap: () =>
                                ctrl.setFloatingNavPillSurface(surface),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (minx)
            const AppearanceNote(
              'The pill accent follows your MinX-M3E palette.',
              key: Key('floating_nav_pill_accent_selector'),
            )
          else
            AppearanceSegments(
              key: const Key('floating_nav_pill_accent_selector'),
              title: 'Pill accent',
              choices: {
                for (final v in FloatingNavPillAccent.values) v: v.label,
              },
              selected: settings.floatingNavPillAccent,
              optionKey: (v) => Key('nav_pill_accent_${v.id}'),
              onChanged: ctrl.setFloatingNavPillAccent,
            ),
        ],
      ],
    );
  }
}

class _SurfaceOption extends StatelessWidget {
  const _SurfaceOption({
    required this.surface,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final FloatingNavPillSurface surface;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Column(
            children: [
              Container(
                height: 32,
                width: 70,
                clipBehavior: Clip.antiAlias,
                decoration:
                    BoxDecoration(borderRadius: BorderRadius.circular(10)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/illustrations/mood_city_pop.webp',
                      alignment: Alignment.bottomCenter,
                      fit: BoxFit.cover,
                    ),
                    Padding(
                      padding: const EdgeInsets.all(5),
                      child: _DockSurface(
                        surface: surface,
                        floating: true,
                        child: selected
                            ? const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 16,
                                shadows: [Shadow(blurRadius: 4)],
                              )
                            : const SizedBox(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                surface.label,
                textAlign: TextAlign.center,
                style: context.text.labelLarge?.copyWith(
                  color: selected ? colors.accent : colors.ink,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockPreview extends StatelessWidget {
  const _DockPreview({required this.settings});
  final AppSettingsState settings;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    final floating =
        settings.navigationBarStyle == NavigationBarStyle.floatingPill;
    final emerald = floating &&
        !settings.uiStyle.isMinxM3e &&
        settings.floatingNavPillAccent == FloatingNavPillAccent.emerald;
    final accent = emerald ? const Color(0xFF25E066) : colors.accent;
    final surface = floating
        ? settings.floatingNavPillSurface
        : settings.classicNavBarSurface.isLiquidGlass
            ? FloatingNavPillSurface.liquidGlass
            : FloatingNavPillSurface.plain;
    const items = [
      (TyfsIconGlyph.bentoHome, 'Home'),
      (TyfsIconGlyph.libraryStack, 'Library'),
      (TyfsIconGlyph.radioWave, 'Radio'),
      (TyfsIconGlyph.slidersDeck, 'Lab'),
    ];
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                'assets/illustrations/mood_late_night.webp',
                fit: BoxFit.cover,
                alignment: Alignment.bottomCenter,
              ),
            ),
            Positioned.fill(
              child: ColoredBox(color: colors.canvas.withValues(alpha: .54)),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                floating ? 12 : 0,
                80,
                floating ? 12 : 0,
                floating ? 12 : 0,
              ),
              child: _DockSurface(
                surface: surface,
                floating: floating,
                black: settings.classicNavBarTone.isAmoled,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  child: Row(
                    children: [
                      for (final (glyph, label) in items)
                        Expanded(
                          flex: floating && label == 'Home' ? 2 : 1,
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: floating
                                  ? Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: label == 'Home'
                                            ? accent
                                            : colors.ink.withValues(alpha: .09),
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                      child: Row(
                                        children: [
                                          TyfsIcon(
                                            glyph,
                                            animateOnTap: false,
                                            color: label == 'Home'
                                                ? (emerald
                                                    ? Colors.black
                                                    : colors.onAccent)
                                                : colors.ink,
                                          ),
                                          if (label == 'Home') ...[
                                            const SizedBox(width: 6),
                                            Text(
                                              label,
                                              style: context.text.labelLarge
                                                  ?.copyWith(
                                                color: emerald
                                                    ? Colors.black
                                                    : colors.onAccent,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        TyfsIcon(
                                          glyph,
                                          color: label == 'Home'
                                              ? accent
                                              : colors.ink,
                                          animateOnTap: false,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          label,
                                          style:
                                              context.text.labelSmall?.copyWith(
                                            color: label == 'Home'
                                                ? accent
                                                : colors.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DockSurface extends StatelessWidget {
  const _DockSurface({
    required this.surface,
    required this.floating,
    required this.child,
    this.black = false,
  });
  final FloatingNavPillSurface surface;
  final bool floating;
  final bool black;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = context.tokens;
    final fill = !floating && dark && black ? Colors.black : colors.surface;
    final tint =
        Color.lerp(Colors.white, colors.accent, surface.accentTintStrength)!;
    final radius = BorderRadius.circular(floating ? 40 : 0);
    final sigma = surface.miniBlurSigma;
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        enabled: surface.isGlass,
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: !surface.isGlass
                ? fill
                : !floating
                    ? fill.withValues(alpha: .8)
                    : tint.withAlpha(
                        dark ? surface.darkBodyAlpha : surface.lightBodyAlpha,
                      ),
            borderRadius: radius,
            border: Border.all(
              color: Colors.white.withAlpha(
                dark ? surface.darkBorderAlpha : surface.lightBorderAlpha,
              ),
              width: surface.borderWidth,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
