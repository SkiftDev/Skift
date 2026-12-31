import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/apple_x_settings.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import 'classic_settings_cards.dart';

/// Shared shortcuts for all settings styles.
class SettingsShortcuts extends ConsumerWidget {
  const SettingsShortcuts({
    super.key,
    required this.onOpenEffects,
    required this.onOpenCrate,
  });

  final VoidCallback onOpenEffects;
  final VoidCallback onOpenCrate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fx = ref.watch(audioFxProvider);
    final count =
        ref.watch(localLibraryProvider.select((s) => s.tracks.length));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;

    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 272 || scale > 1.3;
        final tiles = [
          _Shortcut(
            key: const Key('profile_stat_effect_tile'),
            label: 'Effect',
            value: fx.effectStatusLabel,
            hint: 'Open sound effects',
            asset: 'assets/icons/settings_effect.svg',
            accent: fx.masterBypass
                ? context.tokens.inkMuted
                : dark
                    ? const Color(0xFFC1A5FF)
                    : const Color(0xFF7040C2),
            motion: JiggMotion.elasticPop,
            stacked: stacked,
            onTap: onOpenEffects,
          ),
          _Shortcut(
            key: const Key('profile_stat_quality_tile'),
            label: 'Quality',
            value: fx.quality.shortLabel,
            hint: 'Cycle stream quality',
            asset: 'assets/icons/settings_quality.svg',
            accent: dark ? const Color(0xFFFFC670) : const Color(0xFFA45500),
            motion: JiggMotion.surgeUp,
            stacked: stacked,
            cycles: true,
            onTap: () => ref.read(audioFxProvider.notifier).cycleQuality(),
          ),
          _Shortcut(
            key: const Key('profile_stat_vault_tile'),
            label: 'Local',
            value: '$count ${count == 1 ? 'track' : 'tracks'}',
            hint: 'Open local library',
            asset: 'assets/icons/settings_local.svg',
            accent: dark ? const Color(0xFF69E2CA) : const Color(0xFF007668),
            motion: JiggMotion.liftTilt,
            stacked: stacked,
            onTap: onOpenCrate,
          ),
        ];
        if (stacked) {
          return Column(spacing: 8, children: tiles);
        }
        return Row(
          spacing: 8,
          children: [
            for (final tile in tiles) Expanded(child: tile),
          ],
        );
      },
    );
  }
}

class _Shortcut extends ConsumerStatefulWidget {
  const _Shortcut({
    super.key,
    required this.label,
    required this.value,
    required this.hint,
    required this.asset,
    required this.accent,
    required this.motion,
    required this.stacked,
    required this.onTap,
    this.cycles = false,
  });

  final String label;
  final String value;
  final String hint;
  final String asset;
  final Color accent;
  final JiggMotion motion;
  final bool stacked;
  final VoidCallback onTap;
  final bool cycles;

  @override
  ConsumerState<_Shortcut> createState() => _ShortcutState();
}

class _ShortcutState extends ConsumerState<_Shortcut> {
  final _controller = JiggIconController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _activate() {
    JiggFeedback.playTap(ref);
    _controller.jiggle();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (tokens.isClassic) {
      return ClassicShortcut(
        index: widget.cycles ? 1 : widget.label == 'Local' ? 2 : 0,
        label: widget.label,
        value: widget.value,
        hint: widget.hint,
        stacked: widget.stacked,
        onTap: _activate,
      );
    }
    final minx = tokens.isMinxM3e;
    final apple = tokens.isAppleX;
    final surface = apple
        ? AppleXSettings.surface(context)
        : minx
            ? MinxPalette.groupedSurface(context)
            : tokens.surface;
    final ink = minx ? MinxPalette.label(context) : tokens.ink;
    final muted = Color.alphaBlend(ink.withAlpha(170), surface);
    final accent = widget.accent;
    final radius = BorderRadius.circular(apple ? 15 : 18);
    final icon = apple
        ? AppleXSettingsIcon(widget.label)
        : Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withAlpha(34),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: JiggIcon(
              svgAsset: widget.asset,
              color: accent,
              size: 22,
              motion: widget.motion,
              controller: _controller,
            ),
          );
    final action = Icon(
      apple
          ? (widget.cycles
              ? CupertinoIcons.arrow_2_circlepath
              : CupertinoIcons.chevron_forward)
          : (widget.cycles ? Icons.sync_rounded : Icons.chevron_right_rounded),
      color: muted,
      size: apple
          ? 15
          : widget.cycles
              ? 16
              : 19,
    );
    final caption = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label.toUpperCase(),
          style: TextStyle(
            color: muted,
            fontSize: 10,
            height: 1.25,
            letterSpacing: .8,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          widget.value,
          maxLines: widget.stacked ? null : 1,
          overflow: widget.stacked ? null : TextOverflow.ellipsis,
          style: TextStyle(
            color: ink,
            fontSize: 14,
            height: 1.25,
            letterSpacing: -.2,
            fontWeight: apple ? FontWeight.w600 : FontWeight.w800,
          ),
        ),
      ],
    );

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: widget.label,
      value: widget.value,
      hint: widget.hint,
      onTap: _activate,
      child: Tooltip(
        message: '${widget.hint} · ${widget.value}',
        child: Material(
          color: surface,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: apple
                ? const BoxDecoration()
                : BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(color: accent.withAlpha(48)),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [accent.withAlpha(24), accent.withAlpha(3)],
                    ),
                  ),
            child: InkWell(
              onTap: _activate,
              enableFeedback: false,
              splashColor: accent.withAlpha(45),
              child: Padding(
                padding: const EdgeInsets.all(11),
                child: widget.stacked
                    ? Row(
                        spacing: 12,
                        children: [icon, Expanded(child: caption), action],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [icon, action],
                          ),
                          const SizedBox(height: 9),
                          caption,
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
