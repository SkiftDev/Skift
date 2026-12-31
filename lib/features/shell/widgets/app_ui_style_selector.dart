import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/app_ui_style.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/appearance_controls.dart';
import '../../../shared/widgets/apple_x_settings.dart';

class AppUiStyleSelector extends ConsumerWidget {
  const AppUiStyleSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    final style = settings.uiStyle;
    final variant = settings.minxM3eVariant;
    final scheme = settings.minxM3eColorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.tokens;
    final surface = tokens.isAppleX
        ? AppleXSettings.surface(context)
        : (dark ? const Color(0xFF1A1A1E) : Colors.white);
    final ink = tokens.ink;
    final muted = tokens.isAppleX
        ? AppleXSettings.secondary(context)
        : tokens.inkMuted;

    final accent = _accentForStyle(
      style: style,
      variant: variant,
      scheme: scheme,
      dark: dark,
      tokens: tokens,
    );

    return Column(
      key: const Key('settings_app_ui_style_selector'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Visual 3-card UI Style gallery with live mini screen previews
        Row(
          key: const Key('ui_style_visual_gallery'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < AppUiStyle.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: _UiStylePreviewCard(
                  key: Key('ui_style_option_${AppUiStyle.values[i].id}'),
                  style: AppUiStyle.values[i],
                  selected: style == AppUiStyle.values[i],
                  dark: dark,
                  surface: surface,
                  ink: ink,
                  muted: muted,
                  accent: _accentForStyle(
                    style: AppUiStyle.values[i],
                    variant: variant,
                    scheme: scheme,
                    dark: dark,
                    tokens: tokens,
                  ),
                  minxVariant: variant,
                  minxScheme: scheme,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ctrl.setUiStyle(AppUiStyle.values[i]);
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),

        // 2. Active style detail banner + key highlights
        _ActiveStyleDetailCard(
          style: style,
          variant: variant,
          dark: dark,
          surface: surface,
          ink: ink,
          muted: muted,
          accent: accent,
        ),

        // 3. Classic / MinX-M3E sub-options
        if (style == AppUiStyle.classic) ...[
          const SizedBox(height: 16),
          AppearanceGroup(
            children: [
              AppearanceToggle(
                'Clean mode',
                settings.classicCleanMode,
                ctrl.setClassicCleanMode,
                key: const Key('classic_clean_mode_row'),
                switchKey: const Key('classic_clean_mode_toggle'),
                hint: 'Hide the "Made for you" heading and floating shapes.',
              ),
            ],
          ),
        ] else if (style.isMinxM3e) ...[
          const SizedBox(height: 16),
          AppearanceSegments(
            key: const Key('minx_m3e_variant_selector'),
            title: 'MinX-M3E style',
            choices: const {
              MinxM3eVariant.minimalX: 'MinimalX',
              MinxM3eVariant.material3Expressive: 'Expressive',
            },
            selected: variant,
            optionKey: (v) => Key('minx_variant_option_${v.id}'),
            onChanged: ctrl.setMinxM3eVariant,
          ),
          const SizedBox(height: 12),
          if (variant.isExpressive)
            AppearanceGroup(
              key: const Key('minx_m3e_expressive_palette_selector'),
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                  child: AppearanceSwatches(
                    choices: {
                      for (final v in MinxM3eColorScheme.values)
                        v: (
                          v.label,
                          Color(dark ? v.darkAccent : v.lightAccent),
                        ),
                    },
                    selected: scheme,
                    optionKey: (v) => Key('minx_expressive_scheme_${v.id}'),
                    onChanged: ctrl.setMinxM3eColorScheme,
                  ),
                ),
              ],
            )
          else
            AppearanceGroup(
              children: [
                AppearanceToggle(
                  'Material 3 Expressive icons',
                  settings.minxMinimalXExpressiveIcons,
                  ctrl.setMinxMinimalXExpressiveIcons,
                  key: const Key('minx_minimal_x_expressive_icons_row'),
                  switchKey:
                      const Key('minx_minimal_x_expressive_icons_toggle'),
                  hint: 'Use rounded icons with the MinimalX palette.',
                ),
              ],
            ),
        ],
      ],
    );
  }

  Color _accentForStyle({
    required AppUiStyle style,
    required MinxM3eVariant variant,
    required MinxM3eColorScheme scheme,
    required bool dark,
    required SkiftThemeTokens tokens,
  }) {
    return switch (style) {
      AppUiStyle.classic => dark
          ? SkiftPalette.sunsetPeach
          : SkiftPalette.sunsetPeachDark,
      AppUiStyle.minxM3e => variant.isExpressive
          ? Color(dark ? scheme.darkAccent : scheme.lightAccent)
          : (dark ? const Color(0xFFE5E5EA) : const Color(0xFF1C1C1E)),
      AppUiStyle.appleX => dark
          ? SkiftPalette.brandCream
          : const Color(0xFF7A5622),
    };
  }
}

class _UiStylePreviewCard extends StatelessWidget {
  const _UiStylePreviewCard({
    super.key,
    required this.style,
    required this.selected,
    required this.dark,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.minxVariant,
    required this.minxScheme,
    required this.onTap,
  });

  final AppUiStyle style;
  final bool selected;
  final bool dark;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color accent;
  final MinxM3eVariant minxVariant;
  final MinxM3eColorScheme minxScheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    final borderColor = selected
        ? accent
        : (dark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18));
    final cardFill = selected
        ? Color.alphaBlend(accent.withAlpha(dark ? 22 : 14), surface)
        : surface;
    final tag = switch (style) {
      AppUiStyle.classic => 'Original',
      AppUiStyle.minxM3e => 'Material 3',
      AppUiStyle.appleX => 'Liquid Glass',
    };

    return Semantics(
      selected: selected,
      button: true,
      label: '${style.label} UI style',
      child: Material(
        color: cardFill,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: borderColor,
            width: selected ? 1.8 : 0.85,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          splashColor: accent.withAlpha(24),
          highlightColor: accent.withAlpha(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Live miniature phone UI preview
                SizedBox(
                  height: 112,
                  width: double.infinity,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _StyleMiniScreen(
                      style: style,
                      dark: dark,
                      accent: accent,
                      minxVariant: minxVariant,
                      minxScheme: minxScheme,
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        style.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                          letterSpacing: -0.2,
                          color: ink,
                        ),
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 4),
                      Icon(
                        CupertinoIcons.checkmark_circle_fill,
                        size: 14,
                        color: accent,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  tag,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StyleMiniScreen extends StatelessWidget {
  const _StyleMiniScreen({
    required this.style,
    required this.dark,
    required this.accent,
    required this.minxVariant,
    required this.minxScheme,
  });

  final AppUiStyle style;
  final bool dark;
  final Color accent;
  final MinxM3eVariant minxVariant;
  final MinxM3eColorScheme minxScheme;

  @override
  Widget build(BuildContext context) {
    return switch (style) {
      AppUiStyle.classic => _buildClassicPreview(),
      AppUiStyle.minxM3e => _buildMinxPreview(),
      AppUiStyle.appleX => _buildAppleXPreview(),
    };
  }

  Widget _buildClassicPreview() {
    final bg = dark ? const Color(0xFF0E0D12) : const Color(0xFFF2F0EC);
    final tile = dark ? const Color(0xFF1D1B24) : const Color(0xFFE3E0D9);
    final bar = dark ? const Color(0xFF181620) : Colors.white;
    final ink = dark ? Colors.white : const Color(0xFF1C1A1F);

    return ColoredBox(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header bar
            Row(
              children: [
                Container(
                  width: 24,
                  height: 5,
                  decoration: BoxDecoration(
                    color: ink.withAlpha(210),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const Spacer(),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: accent, width: 1.2),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // 3x2 Speed Dial grid
            Expanded(
              child: GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 3.5,
                crossAxisSpacing: 3.5,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (var i = 0; i < 6; i++)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: i == 0 ? accent.withAlpha(190) : tile,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            // Mini player strip + bottom tabs
            Container(
              height: 11,
              decoration: BoxDecoration(
                color: bar,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: ink.withAlpha(dark ? 22 : 16),
                  width: 0.5,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: ink.withAlpha(110),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: i == 0 ? 12 : 5,
                    height: 4,
                    decoration: BoxDecoration(
                      color: i == 0 ? accent : ink.withAlpha(75),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMinxPreview() {
    final expressive = minxVariant.isExpressive;
    final bg = expressive
        ? Color(dark ? minxScheme.darkCanvas : minxScheme.lightCanvas)
        : (dark ? const Color(0xFF0A0A0C) : const Color(0xFFF3F3F6));
    final card = expressive
        ? Color(dark ? minxScheme.darkSurface : minxScheme.lightSurface)
        : (dark ? const Color(0xFF1A1A1E) : Colors.white);
    final pill = expressive
        ? Color(
            dark
                ? minxScheme.darkSecondaryContainer
                : minxScheme.lightSecondaryContainer,
          )
        : (dark ? const Color(0xFF2C2C32) : const Color(0xFFE6E6EC));
    final ink = dark ? Colors.white : const Color(0xFF16161A);

    return ColoredBox(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 26,
                  height: 6,
                  decoration: BoxDecoration(
                    color: ink.withAlpha(215),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const Spacer(),
                Container(
                  width: 14,
                  height: 6,
                  decoration: BoxDecoration(
                    color: accent.withAlpha(dark ? 185 : 210),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Grouped M3 card
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: ink.withAlpha(dark ? 22 : 14),
                    width: 0.6,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: i == 0 ? accent : pill,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: ink.withAlpha(i == 0 ? 175 : 80),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            // M3 pill navigation bar
            Container(
              height: 13,
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(999),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 16,
                    height: 7,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  for (var i = 0; i < 3; i++)
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ink.withAlpha(85),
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

  Widget _buildAppleXPreview() {
    final bg = dark ? Colors.black : const Color(0xFFF7F7F9);
    final card = dark ? const Color(0xFF1C1C1E) : Colors.white;
    final glass = dark
        ? const Color(0xFF2C2C30).withAlpha(220)
        : const Color(0xFFE6E6EC).withAlpha(235);
    final ink = dark ? Colors.white : const Color(0xFF121214);

    return ColoredBox(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 6,
                  decoration: BoxDecoration(
                    color: ink.withAlpha(225),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const Spacer(),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ink.withAlpha(dark ? 45 : 35),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            // Editorial hero card + horizontal shelf
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            accent.withAlpha(dark ? 195 : 175),
                            dark
                                ? const Color(0xFF2A2622)
                                : const Color(0xFFD5CFC7),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    flex: 4,
                    child: Column(
                      children: [
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: card,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: card,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            // Floating glass mini player
            Container(
              height: 10,
              decoration: BoxDecoration(
                color: glass,
                borderRadius: BorderRadius.circular(999),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Container(
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: ink.withAlpha(135),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 3.5),
            // Floating 5-tab liquid glass pill dock
            Container(
              height: 11,
              decoration: BoxDecoration(
                color: glass,
                borderRadius: BorderRadius.circular(999),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 5; i++)
                    Container(
                      width: 4.5,
                      height: 4.5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == 0 ? accent : ink.withAlpha(130),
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

class _ActiveStyleDetailCard extends StatelessWidget {
  const _ActiveStyleDetailCard({
    required this.style,
    required this.variant,
    required this.dark,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.accent,
  });

  final AppUiStyle style;
  final MinxM3eVariant variant;
  final bool dark;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final (description, highlights) = switch (style) {
      AppUiStyle.classic => (
          'Signature Skift studio layout with custom Color Palette, Navigation Menu, and UI Icons.',
          const ['Speed Dial', 'Custom Palette', 'Custom Icons'],
        ),
      AppUiStyle.minxM3e => (
          variant.isExpressive
              ? 'Material 3 Expressive grouped cards with custom color schemes and rounded icons.'
              : 'Monochrome obsidian & frosted glass grouped cards across every tab.',
          const ['M3 Grouped Cards', 'Frosted Glass', 'Expressive Modes'],
        ),
      AppUiStyle.appleX => (
          'Full-bleed editorial shelves, floating Liquid Glass dock, and dedicated 5-tab Search.',
          const ['Liquid Glass Dock', 'Editorial Feed', '5-Tab Search'],
        ),
    };

    return Container(
      key: const Key('ui_style_active_detail_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: dark
              ? Colors.white.withAlpha(22)
              : Colors.black.withAlpha(16),
          width: 0.75,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  style.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: ink,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withAlpha(dark ? 34 : 22),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'ACTIVE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            description,
            style: TextStyle(
              fontSize: 12.8,
              height: 1.35,
              color: muted,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final chip in highlights)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: dark
                        ? Colors.white.withAlpha(14)
                        : Colors.black.withAlpha(10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    chip,
                    style: TextStyle(
                      fontSize: 11.2,
                      fontWeight: FontWeight.w600,
                      color: ink.withAlpha(220),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
