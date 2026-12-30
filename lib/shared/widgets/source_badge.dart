import 'package:material_ui/material_ui.dart';

import '../../core/models/media_track.dart';
import '../../core/theme/skift_theme.dart';
import 'inline_svg_icons.dart';

class SourceBadge extends StatelessWidget {
  const SourceBadge({
    required this.provider,
    super.key,
    this.customLabel,
    this.compact = false,
    this.useIcon = false,
  });

  final TrackProvider provider;
  final String? customLabel;
  final bool compact;
  final bool useIcon;

  @override
  Widget build(BuildContext context) {
    if (customLabel == null && (useIcon || provider == TrackProvider.ytmusic)) {
      return _buildProviderIcon(context);
    }

    final tokens = context.tokens;
    final (Color rawTint, String label) = switch (provider) {
      TrackProvider.ytmusic => (
          SkiftPalette.neonMagenta,
          customLabel ?? 'YouTube Music',
        ),
      TrackProvider.soundcloud => (SkiftPalette.tangerine, customLabel ?? 'SC'),
      TrackProvider.radio => (SkiftPalette.coralRed, customLabel ?? 'LIVE'),
      TrackProvider.server => (SkiftPalette.electricViolet, customLabel ?? 'CRATE'),
      TrackProvider.local => (SkiftPalette.iceCyan, customLabel ?? 'LOCAL'),
    };
    final tint = tokens.remapLegacyAccent(rawTint);

    final isLight = Theme.of(context).brightness == Brightness.light;
    final fg = isLight
        ? (rawTint == SkiftPalette.neonMagenta
            ? tokens.accent
            : rawTint == SkiftPalette.sunnyYellow
                ? tokens.ink
                : tint)
        : tint;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5.5 : 7,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: tint.withAlpha(isLight ? 48 : 30),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: tint.withAlpha(115), width: 0.9),
      ),
      child: Text(
        label,
        style: SkiftTheme.mono(
          color: fg,
          size: compact ? 8.5 : 9.5,
          weight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _buildProviderIcon(BuildContext context) {
    final iconSize = compact ? 15.0 : 18.0;
    final (String assetPath, String semanticsLabel) = switch (provider) {
      TrackProvider.ytmusic => ('assets/icons/yt_music.svg', 'YouTube Music'),
      TrackProvider.soundcloud => ('assets/icons/soundcloud.svg', 'SoundCloud'),
      TrackProvider.radio => ('assets/icons/live_radio.svg', 'Live Radio'),
      TrackProvider.local => ('assets/icons/lib_device.svg', 'Device Files'),
      TrackProvider.server => ('assets/icons/jigg_vault.svg', 'Crate'),
    };

    final Widget iconWidget = provider == TrackProvider.server
        ? Container(
            width: iconSize,
            height: iconSize,
            decoration: const BoxDecoration(
              color: SkiftPalette.electricViolet,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: buildInlineOrAssetSvg(
              assetPath,
              size: iconSize * 0.68,
              colorFilter: const ColorFilter.mode(
                Colors.white,
                BlendMode.srcIn,
              ),
            ),
          )
        : buildInlineOrAssetSvg(
            assetPath,
            size: iconSize,
          );

    return Semantics(
      label: semanticsLabel,
      image: true,
      child: KeyedSubtree(
        key: Key('source_badge_icon_${provider.name}'),
        child: iconWidget,
      ),
    );
  }
}
