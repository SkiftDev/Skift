import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import '../../features/player/widgets/vinyl_player_svg_icons.dart';
import 'lumino_icons.dart';
import 'tyfs_icons.dart';

/// Pure-body extruded 3D neo-pop icon family ("Chroma") styled with bold
/// isometric depth walls, jet-obsidian shadow planes, and vivid acid-lime,
/// electric-mint, hyper-magenta, hot-coral, tangerine, and cobalt-violet faces.
/// Every glyph renders the pure icon body only with zero background boxes.
class ChromaIcons {
  const ChromaIcons._();

  static const String _darkDefs = '''
<defs>
  <linearGradient id="m" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#F75CFF"/>
    <stop offset="100%" stop-color="#C92BFF"/>
  </linearGradient>
  <linearGradient id="g" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#B9FF4D"/>
    <stop offset="100%" stop-color="#7EE828"/>
  </linearGradient>
  <linearGradient id="t" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#87FFE4"/>
    <stop offset="100%" stop-color="#4AE0E8"/>
  </linearGradient>
  <linearGradient id="r" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#FF4785"/>
    <stop offset="100%" stop-color="#E61E5B"/>
  </linearGradient>
  <linearGradient id="o" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#FFA93A"/>
    <stop offset="100%" stop-color="#FF6328"/>
  </linearGradient>
  <linearGradient id="v" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#6B4BFF"/>
    <stop offset="100%" stop-color="#3E1FE0"/>
  </linearGradient>
</defs>''';

  static const String _lightDefs = '''
<defs>
  <linearGradient id="m" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#E239F5"/>
    <stop offset="100%" stop-color="#AD1CE8"/>
  </linearGradient>
  <linearGradient id="g" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#9BE82E"/>
    <stop offset="100%" stop-color="#67C918"/>
  </linearGradient>
  <linearGradient id="t" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#48E6C8"/>
    <stop offset="100%" stop-color="#22B8C9"/>
  </linearGradient>
  <linearGradient id="r" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#F22E70"/>
    <stop offset="100%" stop-color="#CC144E"/>
  </linearGradient>
  <linearGradient id="o" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#FA9020"/>
    <stop offset="100%" stop-color="#E84E17"/>
  </linearGradient>
  <linearGradient id="v" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#5A39F2"/>
    <stop offset="100%" stop-color="#3215C9"/>
  </linearGradient>
</defs>''';

  static String _wrap(String body, {required bool lightSurface}) {
    final defs = lightSurface ? _lightDefs : _darkDefs;
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">$defs$body</svg>';
  }

  /// Builds a Chroma SVG widget for a [TyfsIconGlyph].
  static Widget buildTyfsGlyph(
    BuildContext context,
    TyfsIconGlyph glyph, {
    required double size,
    required Color requestedColor,
  }) {
    final tokens = context.tokens;
    final lightSurface = LuminoIcons.useLightSurfacePalette(
      context,
      requestedColor,
    );
    final muted = LuminoIcons.isMutedColor(requestedColor, tokens);
    final svg = SvgPicture.string(
      markupForTyfsGlyph(glyph, lightSurface: lightSurface),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    return muted ? Opacity(opacity: 0.48, child: svg) : svg;
  }

  /// Builds a Chroma SVG widget for a registered UI SVG asset path, or returns
  /// `null` for brand/third-party assets that must keep their original artwork.
  static Widget? buildAssetSvg(
    String assetPath, {
    Key? key,
    required double size,
    required bool lightSurface,
    bool muted = false,
  }) {
    final markup = markupForAsset(assetPath, lightSurface: lightSurface);
    if (markup == null) return null;
    final svg = SvgPicture.string(
      markup,
      key: key,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    return muted ? Opacity(opacity: 0.48, child: svg) : svg;
  }

  /// Builds a Chroma SVG widget for a [VinylPlayerGlyph].
  static Widget buildVinylGlyph(
    BuildContext context,
    VinylPlayerGlyph glyph, {
    required double size,
    required Color requestedColor,
  }) {
    final tokens = context.tokens;
    final lightSurface = LuminoIcons.useLightSurfacePalette(
      context,
      requestedColor,
    );
    final muted = LuminoIcons.isMutedColor(requestedColor, tokens);
    final svg = SvgPicture.string(
      markupForVinylGlyph(glyph, lightSurface: lightSurface),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    return muted ? Opacity(opacity: 0.48, child: svg) : svg;
  }

  /// Returns true if [assetPath] has a Chroma icon variant.
  static bool supportsAsset(String assetPath) =>
      _kAssetBodies.containsKey(assetPath);

  /// Exposes raw Chroma SVG markup for a [TyfsIconGlyph].
  static String markupForTyfsGlyph(
    TyfsIconGlyph glyph, {
    bool lightSurface = false,
  }) =>
      _wrap(_kTyfsBodies[glyph]!, lightSurface: lightSurface);

  /// Exposes raw Chroma SVG markup for a UI asset path, or null if unsupported.
  static String? markupForAsset(
    String assetPath, {
    bool lightSurface = false,
  }) {
    final body = _kAssetBodies[assetPath];
    if (body == null) return null;
    return _wrap(body, lightSurface: lightSurface);
  }

  /// Exposes raw Chroma SVG markup for a [VinylPlayerGlyph].
  static String markupForVinylGlyph(
    VinylPlayerGlyph glyph, {
    bool lightSurface = false,
  }) =>
      _wrap(_kVinylBodies[glyph]!, lightSurface: lightSurface);

  // ---------------------------------------------------------------------------
  // Canonical extruded 3D pop-graphic primitives (zero icon boxes/tiles)
  // ---------------------------------------------------------------------------

  // Isometric stacked cube / bento cluster echoing the reference shipping cube
  static const String _bodyBentoHome = '''
<path d="M12.0 3.0L20.4 7.3L12.0 11.6L3.6 7.3L12.0 3.0Z" fill="url(#t)"/>
<path d="M3.6 7.3L12.0 11.6V21.0L3.6 16.7V7.3Z" fill="url(#g)"/>
<path d="M20.4 7.3L12.0 11.6V21.0L20.4 16.7V7.3Z" fill="#0A0714"/>
<path d="M12.0 11.6L20.4 7.3V11.2L12.0 15.5V11.6Z" fill="url(#v)"/>
<path d="M8.6 4.7L15.4 8.2L13.1 9.4L6.3 5.9L8.6 4.7Z" fill="#FFFFFF"/>
<path d="M15.0 13.0L18.0 11.5V14.4L15.0 15.9V13.0Z" fill="url(#m)"/>''';

  // Extruded dual-ticket / stacked shelf echoing the reference stacked coupons
  static const String _bodyLibraryStack = '''
<path d="M3.4 14.0L15.4 10.6L19.8 16.8L7.8 20.4L3.4 14.0Z" fill="#0A0714"/>
<path d="M4.2 12.6L16.2 9.2L20.6 15.4L8.6 19.0L4.2 12.6Z" fill="url(#t)"/>
<path d="M3.2 8.2L15.8 4.4L20.2 11.0L7.6 14.8L3.2 8.2Z" fill="#0A0714"/>
<path d="M4.0 6.8L16.6 3.0L21.0 9.6L8.4 13.4L4.0 6.8Z" fill="url(#m)"/>
<path d="M9.6 5.1L12.5 9.6" stroke="#0A0714" stroke-width="1.3" stroke-dasharray="1.4 1.6" stroke-linecap="round"/>
<circle cx="15.2" cy="7.1" r="1.45" fill="#FFFFFF"/>''';

  // Extruded starburst broadcast badge echoing the reference red scalloped badge
  static const String _bodyRadioWave = '''
<path d="M10.4 3.4L13.4 5.4L16.8 4.4L17.4 7.8L20.4 9.6L18.4 12.6L19.4 16.0L16.0 16.6L14.2 19.6L11.2 17.6L7.8 18.6L7.2 15.2L4.2 13.4L6.2 10.4L5.2 7.0L8.6 6.4L10.4 3.4Z" fill="url(#v)"/>
<path d="M11.6 2.8L14.4 4.8L17.8 3.8L18.4 7.2L21.2 9.0L19.2 12.0L20.2 15.4L16.8 16.0L15.0 18.8L12.0 16.8L8.6 17.8L8.0 14.4L5.2 12.6L7.2 9.6L6.2 6.2L9.6 5.6L11.6 2.8Z" fill="url(#r)"/>
<circle cx="13.2" cy="10.8" r="2.1" fill="#FFFFFF"/>
<path d="M9.8 8.4C8.8 9.8 8.8 11.8 9.8 13.2M16.6 8.4C17.6 9.8 17.6 11.8 16.6 13.2" stroke="#0A0714" stroke-width="1.65" stroke-linecap="round"/>''';

  // Extruded isometric console sliders
  static const String _bodySlidersDeck = '''
<rect x="3.2" y="4.2" width="3.8" height="17.2" rx="1.9" fill="#0A0714"/>
<rect x="4.0" y="3.0" width="3.6" height="17.0" rx="1.8" fill="url(#v)"/>
<rect x="9.6" y="4.2" width="3.8" height="17.2" rx="1.9" fill="#0A0714"/>
<rect x="10.4" y="3.0" width="3.6" height="17.0" rx="1.8" fill="url(#v)"/>
<rect x="16.0" y="4.2" width="3.8" height="17.2" rx="1.9" fill="#0A0714"/>
<rect x="16.8" y="3.0" width="3.6" height="17.0" rx="1.8" fill="url(#v)"/>
<rect x="2.6" y="6.8" width="6.2" height="4.2" rx="1.8" fill="#0A0714"/>
<rect x="3.2" y="5.8" width="6.0" height="4.0" rx="1.7" fill="url(#g)"/>
<rect x="9.0" y="13.6" width="6.2" height="4.2" rx="1.8" fill="#0A0714"/>
<rect x="9.6" y="12.6" width="6.0" height="4.0" rx="1.7" fill="url(#m)"/>
<rect x="15.4" y="8.4" width="6.2" height="4.2" rx="1.8" fill="#0A0714"/>
<rect x="16.0" y="7.4" width="6.0" height="4.0" rx="1.7" fill="url(#t)"/>''';

  // Extruded tilted lens coin magnifier
  static const String _bodySearch = '''
<path d="M14.4 15.8L19.6 21.0" stroke="#0A0714" stroke-width="4.4" stroke-linecap="round"/>
<path d="M15.2 15.0L20.4 20.2" stroke="url(#o)" stroke-width="3.6" stroke-linecap="round"/>
<circle cx="9.6" cy="11.2" r="7.2" fill="#0A0714"/>
<circle cx="10.8" cy="10.0" r="7.2" fill="url(#t)"/>
<circle cx="10.8" cy="10.0" r="4.0" fill="#0A0714"/>
<circle cx="10.8" cy="10.0" r="2.6" fill="#FFFFFF"/>
<circle cx="9.6" cy="8.8" r="0.9" fill="url(#v)"/>''';

  // Extruded hot-coral pop heart with indigo-black side depth
  static const String _bodyHeartFilled = '''
<path d="M10.8 20.8C6.6 17.6 3.0 14.4 3.0 9.8C3.0 6.4 5.6 4.0 8.8 4.0C10.5 4.0 11.7 4.9 12.2 6.0C12.7 4.9 13.9 4.0 15.6 4.0C18.8 4.0 21.0 6.4 21.0 9.8C21.0 14.4 17.4 17.6 13.2 20.8H10.8Z" fill="#0A0714"/>
<path d="M12.0 19.6C7.8 16.4 4.2 13.2 4.2 8.8C4.2 5.6 6.7 3.2 9.8 3.2C11.4 3.2 12.5 4.0 13.0 5.1C13.5 4.0 14.6 3.2 16.2 3.2C19.3 3.2 21.8 5.6 21.8 8.8C21.8 13.2 18.2 16.4 14.0 19.6H12.0Z" fill="url(#r)"/>
<path d="M7.6 6.2C8.4 5.5 9.6 5.4 10.4 5.8" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round"/>
<path d="M4.2 9.4C4.2 12.6 7.0 15.4 10.6 18.2L9.4 19.2C5.8 16.3 3.2 13.4 3.2 9.8L4.2 9.4Z" fill="url(#o)"/>''';

  static const String _bodyHeartOutline = '''
<path d="M10.8 20.6C6.7 17.5 3.2 14.3 3.2 9.8C3.2 6.5 5.8 4.1 8.9 4.1C10.5 4.1 11.7 5.0 12.2 6.0C12.7 5.0 13.9 4.1 15.5 4.1C18.6 4.1 21.0 6.5 21.0 9.8C21.0 14.3 17.5 17.5 13.4 20.6H10.8Z" fill="url(#v)"/>
<path d="M12.0 19.4C7.9 16.3 4.4 13.1 4.4 8.8C4.4 5.6 6.9 3.2 10.0 3.2C11.5 3.2 12.6 4.0 13.0 5.0C13.4 4.0 14.5 3.2 16.0 3.2C19.1 3.2 21.6 5.6 21.6 8.8C21.6 13.1 18.1 16.3 14.0 19.4H12.0Z" fill="url(#m)"/>
<path d="M13.0 15.6C10.4 13.5 8.2 11.5 8.2 9.2C8.2 7.8 9.2 6.9 10.4 6.9C11.4 6.9 12.3 7.5 13.0 8.5C13.7 7.5 14.6 6.9 15.6 6.9C16.8 6.9 17.8 7.8 17.8 9.2C17.8 11.5 15.6 13.5 13.0 15.6Z" fill="#0A0714"/>''';

  // Extruded neon-lime & cobalt play prism
  static const String _bodyPlay = '''
<path d="M5.2 6.2C5.2 4.6 6.9 3.6 8.3 4.4L18.4 10.6C19.7 11.4 19.7 13.8 18.4 14.6L8.3 20.8C6.9 21.6 5.2 20.6 5.2 19.0V6.2Z" fill="#0A0714"/>
<path d="M5.6 18.4L7.2 20.2L17.8 13.8L16.4 12.2L5.6 18.4Z" fill="url(#v)"/>
<path d="M6.8 4.8C6.8 3.3 8.5 2.4 9.8 3.2L19.6 9.3C20.9 10.1 20.9 12.5 19.6 13.3L9.8 19.4C8.5 20.2 6.8 19.3 6.8 17.8V4.8Z" fill="url(#g)"/>
<path d="M9.6 7.4L14.4 10.4" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round"/>''';

  // Extruded dual neo-pop pause monoliths
  static const String _bodyPause = '''
<rect x="3.6" y="4.8" width="5.8" height="16.4" rx="2.0" fill="#0A0714"/>
<rect x="13.0" y="4.8" width="5.8" height="16.4" rx="2.0" fill="#0A0714"/>
<rect x="4.8" y="3.2" width="5.8" height="16.4" rx="2.0" fill="url(#t)"/>
<rect x="14.2" y="3.2" width="5.8" height="16.4" rx="2.0" fill="url(#m)"/>
<rect x="6.4" y="5.2" width="1.6" height="6.2" rx="0.8" fill="#FFFFFF"/>
<rect x="15.8" y="5.2" width="1.6" height="6.2" rx="0.8" fill="#FFFFFF"/>''';

  static const String _bodySkipNext = '''
<path d="M3.2 6.8C3.2 5.4 4.8 4.6 6.0 5.3L13.4 10.6C14.4 11.4 14.4 13.6 13.4 14.4L6.0 19.7C4.8 20.4 3.2 19.6 3.2 18.2V6.8Z" fill="#0A0714"/>
<path d="M4.6 5.4C4.6 4.0 6.2 3.2 7.4 3.9L14.8 9.2C15.8 10.0 15.8 12.2 14.8 13.0L7.4 18.3C6.2 19.0 4.6 18.2 4.6 16.8V5.4Z" fill="url(#t)"/>
<rect x="15.8" y="5.2" width="4.0" height="15.4" rx="1.6" fill="#0A0714"/>
<rect x="17.0" y="3.8" width="4.0" height="15.4" rx="1.6" fill="url(#o)"/>''';

  static const String _bodySkipPrevious = '''
<rect x="3.0" y="5.2" width="4.0" height="15.4" rx="1.6" fill="#0A0714"/>
<rect x="4.2" y="3.8" width="4.0" height="15.4" rx="1.6" fill="url(#o)"/>
<path d="M19.8 6.8C19.8 5.4 18.2 4.6 17.0 5.3L9.6 10.6C8.6 11.4 8.6 13.6 9.6 14.4L17.0 19.7C18.2 20.4 19.8 19.6 19.8 18.2V6.8Z" fill="#0A0714"/>
<path d="M21.0 5.4C21.0 4.0 19.4 3.2 18.2 3.9L10.8 9.2C9.8 10.0 9.8 12.2 10.8 13.0L18.2 18.3C19.4 19.0 21.0 18.2 21.0 16.8V5.4Z" fill="url(#t)"/>''';

  // Dual overlapping magenta & cyan speech bubbles echoing the reference Review icon!
  static const String _bodyLyrics = '''
<path d="M14.4 10.4C18.0 10.4 20.8 12.6 20.8 15.4C20.8 16.6 20.3 17.6 19.4 18.5L20.4 20.8L17.4 19.8C16.5 20.1 15.5 20.3 14.4 20.3C10.8 20.3 8.0 18.1 8.0 15.4C8.0 12.6 10.8 10.4 14.4 10.4Z" fill="#0A0714"/>
<path d="M15.2 9.4C18.6 9.4 21.4 11.5 21.4 14.2C21.4 15.4 20.9 16.4 20.1 17.2L21.0 19.5L18.1 18.6C17.2 18.9 16.2 19.0 15.2 19.0C11.8 19.0 9.0 16.9 9.0 14.2C9.0 11.5 11.8 9.4 15.2 9.4Z" fill="url(#t)"/>
<path d="M10.0 4.4C14.4 4.4 17.8 7.1 17.8 10.5C17.8 13.9 14.4 16.6 10.0 16.6C8.6 16.6 7.3 16.3 6.2 15.8L3.0 17.2L4.2 14.1C3.1 13.1 2.4 11.9 2.4 10.5C2.4 7.1 5.8 4.4 10.0 4.4Z" fill="#0A0714"/>
<path d="M11.0 3.4C15.4 3.4 18.8 6.1 18.8 9.5C18.8 12.9 15.4 15.6 11.0 15.6C9.6 15.6 8.3 15.3 7.2 14.8L4.0 16.2L5.2 13.1C4.1 12.1 3.4 10.9 3.4 9.5C3.4 6.1 6.8 3.4 11.0 3.4Z" fill="url(#m)"/>
<circle cx="8.0" cy="9.5" r="1.15" fill="#0A0714"/>
<circle cx="11.1" cy="9.5" r="1.15" fill="#0A0714"/>
<circle cx="14.2" cy="9.5" r="1.15" fill="#0A0714"/>''';

  static const String _bodyMoreVertical = '''
<circle cx="11.2" cy="6.2" r="2.4" fill="#0A0714"/>
<circle cx="12.4" cy="5.2" r="2.4" fill="url(#m)"/>
<circle cx="11.2" cy="12.8" r="2.6" fill="#0A0714"/>
<circle cx="12.4" cy="11.8" r="2.6" fill="url(#t)"/>
<circle cx="11.2" cy="19.4" r="2.4" fill="#0A0714"/>
<circle cx="12.4" cy="18.4" r="2.4" fill="url(#g)"/>''';

  static const String _bodyMoreHorizontal = '''
<circle cx="4.8" cy="12.8" r="2.4" fill="#0A0714"/>
<circle cx="5.8" cy="11.6" r="2.4" fill="url(#m)"/>
<circle cx="11.2" cy="12.8" r="2.6" fill="#0A0714"/>
<circle cx="12.2" cy="11.6" r="2.6" fill="url(#t)"/>
<circle cx="17.6" cy="12.8" r="2.4" fill="#0A0714"/>
<circle cx="18.6" cy="11.6" r="2.4" fill="url(#g)"/>''';

  // Extruded dual color tags echoing the reference Price Tag icon
  static const String _bodyAppearance = '''
<path d="M3.4 13.4L8.6 5.4L14.4 6.2L15.0 13.6L9.4 20.6L3.4 13.4Z" fill="#0A0714"/>
<path d="M4.2 12.4L9.2 4.6L14.8 5.4L15.4 12.6L10.0 19.4L4.2 12.4Z" fill="url(#v)"/>
<path d="M10.4 7.0L16.2 6.0L21.0 15.0L14.0 19.6L9.4 11.4L10.4 7.0Z" fill="#0A0714"/>
<path d="M11.4 6.2L17.0 5.4L21.6 14.0L14.8 18.4L10.4 10.4L11.4 6.2Z" fill="url(#t)"/>
<circle cx="14.4" cy="9.0" r="1.35" fill="#0A0714"/>
<path d="M13.6 13.8L17.8 11.8" stroke="#0A0714" stroke-width="1.6" stroke-linecap="round"/>''';

  // Extruded neon-lime profile coin echoing the reference Login Required icon!
  static const String _bodyAccount = '''
<circle cx="10.8" cy="13.2" r="8.4" fill="#0A0714"/>
<circle cx="11.4" cy="12.6" r="8.4" fill="url(#v)"/>
<circle cx="12.6" cy="11.2" r="8.4" fill="url(#g)"/>
<circle cx="12.6" cy="9.0" r="2.5" fill="#FFFFFF"/>
<path d="M8.4 15.8C8.8 13.4 10.6 12.2 12.6 12.2C14.6 12.2 16.4 13.4 16.8 15.8" stroke="#0A0714" stroke-width="2.1" stroke-linecap="round"/>''';

  // Extruded warning/energy wedge echoing the reference Network Error wedge
  static const String _bodyOffline = '''
<path d="M2.6 10.4C6.6 6.2 14.4 5.4 19.4 8.6L11.6 20.6L2.6 10.4Z" fill="#0A0714"/>
<path d="M3.2 10.2L11.6 19.8L10.4 20.6L2.2 11.0L3.2 10.2Z" fill="url(#v)"/>
<path d="M3.8 8.8C7.8 4.8 15.4 4.2 20.4 7.4L12.8 19.2L3.8 8.8Z" fill="url(#r)"/>
<path d="M4.2 8.6C5.6 7.4 7.0 6.6 8.4 6.2L10.0 9.6L6.8 11.8L4.2 8.6Z" fill="url(#o)"/>
<rect x="11.4" y="7.6" width="2.2" height="5.4" rx="1.1" fill="#FFFFFF"/>
<circle cx="12.5" cy="15.2" r="1.25" fill="#FFFFFF"/>''';

  // Extruded traffic/studio cone echoing the reference Maintenance cone
  static const String _bodyMotion = '''
<ellipse cx="12.0" cy="18.6" rx="8.2" ry="3.2" fill="url(#v)"/>
<ellipse cx="12.0" cy="18.0" rx="6.8" ry="2.2" fill="#0A0714"/>
<path d="M11.0 3.2H13.4L17.6 17.6H6.8L11.0 3.2Z" fill="url(#o)"/>
<path d="M9.6 8.0H14.8L15.6 10.6H8.8L9.6 8.0Z" fill="#FFFFFF"/>
<path d="M8.0 13.0H16.4L17.0 15.4H7.4L8.0 13.0Z" fill="url(#m)"/>''';

  // Extruded faceted crystal / quality star
  static const String _bodyDiamond = '''
<path d="M6.4 5.4H16.0L20.4 10.8L11.2 21.2L2.4 10.8L6.4 5.4Z" fill="#0A0714"/>
<path d="M7.6 3.8H17.2L21.4 9.2L12.4 19.8L3.4 9.2L7.6 3.8Z" fill="url(#t)"/>
<path d="M7.6 3.8L12.4 9.2L17.2 3.8H7.6Z" fill="#FFFFFF"/>
<path d="M12.4 9.2H21.4L12.4 19.8V9.2Z" fill="url(#v)"/>
<path d="M7.8 9.2L12.4 19.8L17.0 9.2H7.8Z" fill="url(#m)" fill-opacity="0.72"/>''';

  // Extruded coin badge echoing the reference 19+ rimmed disc
  static const String _bodyStats = '''
<rect x="2.6" y="12.6" width="4.6" height="8.6" rx="1.6" fill="#0A0714"/>
<rect x="3.6" y="11.2" width="4.6" height="8.6" rx="1.6" fill="url(#g)"/>
<rect x="9.0" y="4.6" width="4.6" height="16.6" rx="1.6" fill="#0A0714"/>
<rect x="10.0" y="3.2" width="4.6" height="16.6" rx="1.6" fill="url(#m)"/>
<rect x="15.4" y="8.6" width="4.6" height="12.6" rx="1.6" fill="#0A0714"/>
<rect x="16.4" y="7.2" width="4.6" height="12.6" rx="1.6" fill="url(#t)"/>''';

  static const String _bodyMoon = '''
<path d="M14.2 4.2C10.0 4.5 6.8 8.0 6.8 12.2C6.8 16.5 10.3 20.0 14.6 20.0C16.2 20.0 17.6 19.6 18.8 18.8C17.2 20.7 14.8 21.8 12.0 21.8C7.0 21.8 3.0 17.8 3.0 12.8C3.0 7.8 7.0 3.8 12.0 3.8C12.8 3.8 13.5 3.9 14.2 4.2Z" fill="#0A0714"/>
<path d="M15.6 3.0C11.4 3.3 8.2 6.8 8.2 11.0C8.2 15.3 11.7 18.8 16.0 18.8C17.6 18.8 19.0 18.4 20.2 17.6C18.6 19.5 16.2 20.6 13.4 20.6C8.4 20.6 4.4 16.6 4.4 11.6C4.4 6.6 8.4 2.6 13.4 2.6C14.2 2.6 14.9 2.7 15.6 3.0Z" fill="url(#m)"/>
<circle cx="17.8" cy="6.6" r="1.6" fill="url(#g)"/>''';

  static const String _bodySun = '''
<circle cx="11.0" cy="13.0" r="5.6" fill="#0A0714"/>
<circle cx="12.2" cy="11.8" r="5.6" fill="url(#o)"/>
<circle cx="12.2" cy="11.8" r="2.6" fill="#FFFFFF"/>
<rect x="11.0" y="2.2" width="2.4" height="3.0" rx="1.2" fill="url(#g)"/>
<rect x="11.0" y="18.6" width="2.4" height="3.0" rx="1.2" fill="url(#g)"/>
<rect x="2.4" y="10.6" width="3.0" height="2.4" rx="1.2" fill="url(#t)"/>
<rect x="18.8" y="10.6" width="3.0" height="2.4" rx="1.2" fill="url(#t)"/>
<circle cx="5.6" cy="5.6" r="1.4" fill="url(#m)"/>
<circle cx="18.6" cy="5.6" r="1.4" fill="url(#m)"/>
<circle cx="5.6" cy="18.4" r="1.4" fill="url(#m)"/>
<circle cx="18.6" cy="18.4" r="1.4" fill="url(#m)"/>''';

  static const String _bodyDownload = '''
<path d="M11.0 4.2H14.6V10.6H17.4L12.0 16.8L6.6 10.6H9.4V4.2H11.0Z" fill="#0A0714"/>
<path d="M11.6 3.0H14.8V9.6H17.8L13.2 15.6L8.6 9.6H11.6V3.0Z" fill="url(#t)"/>
<rect x="3.2" y="18.0" width="16.4" height="3.4" rx="1.4" fill="#0A0714"/>
<rect x="4.4" y="16.8" width="16.4" height="3.2" rx="1.4" fill="url(#g)"/>''';

  static const String _bodyCheckCircle = '''
<circle cx="11.0" cy="13.0" r="8.8" fill="#0A0714"/>
<circle cx="12.4" cy="11.6" r="8.8" fill="url(#g)"/>
<path d="M8.6 11.8L11.2 14.4L16.6 8.8" stroke="#0A0714" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyShare = '''
<path d="M16.4 6.6L7.6 12.0L16.4 17.6" stroke="#0A0714" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M17.2 5.8L8.2 11.2L17.2 16.8" stroke="url(#v)" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="17.6" cy="5.4" r="3.1" fill="url(#t)"/>
<circle cx="6.8" cy="11.8" r="3.3" fill="url(#m)"/>
<circle cx="17.6" cy="18.2" r="3.1" fill="url(#g)"/>''';

  static const String _bodyFolderMusic = '''
<path d="M2.6 8.4C2.6 6.8 3.9 5.6 5.5 5.6H9.2L11.4 7.6H18.0C19.5 7.6 20.6 8.8 20.6 10.3V18.0C20.6 19.6 19.3 20.8 17.8 20.8H5.4C3.8 20.8 2.6 19.6 2.6 18.0V8.4Z" fill="#0A0714"/>
<path d="M3.8 7.0C3.8 5.4 5.1 4.2 6.7 4.2H10.4L12.6 6.2H19.0C20.5 6.2 21.6 7.4 21.6 8.9V16.6C21.6 18.2 20.3 19.4 18.8 19.4H6.6C5.0 19.4 3.8 18.2 3.8 16.6V7.0Z" fill="url(#g)"/>
<path d="M10.4 14.4V10.0L15.4 9.0V13.2" stroke="#0A0714" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="9.4" cy="14.8" r="1.7" fill="#0A0714"/>
<circle cx="14.4" cy="13.8" r="1.6" fill="#FFFFFF"/>''';

  static const String _bodyMusicNote = '''
<path d="M9.6 16.4V6.8L18.8 4.6V14.4" stroke="#0A0714" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M10.6 15.4V5.6L19.8 3.4V13.2" stroke="url(#v)" stroke-width="3.0" stroke-linecap="round" stroke-linejoin="round"/>
<ellipse cx="7.4" cy="17.8" rx="3.6" ry="2.8" fill="#0A0714"/>
<ellipse cx="8.4" cy="16.8" rx="3.6" ry="2.8" fill="url(#m)"/>
<ellipse cx="16.8" cy="15.4" rx="3.4" ry="2.6" fill="#0A0714"/>
<ellipse cx="17.8" cy="14.4" rx="3.4" ry="2.6" fill="url(#t)"/>''';

  static const String _bodyQueue = '''
<rect x="2.6" y="5.2" width="17.2" height="3.6" rx="1.6" fill="#0A0714"/>
<rect x="3.6" y="4.0" width="17.2" height="3.6" rx="1.6" fill="url(#t)"/>
<rect x="2.6" y="11.0" width="12.2" height="3.6" rx="1.6" fill="#0A0714"/>
<rect x="3.6" y="9.8" width="12.2" height="3.6" rx="1.6" fill="url(#m)"/>
<rect x="2.6" y="16.8" width="9.6" height="3.6" rx="1.6" fill="#0A0714"/>
<rect x="3.6" y="15.6" width="9.6" height="3.6" rx="1.6" fill="url(#g)"/>
<path d="M15.8 13.0L21.2 16.2L15.8 19.4V13.0Z" fill="url(#o)"/>''';

  static const String _bodyShuffle = '''
<path d="M3.2 8.2C6.8 8.2 8.6 10.4 10.6 12.8C12.6 15.2 14.4 17.4 17.8 17.4" stroke="#0A0714" stroke-width="3.6" stroke-linecap="round"/>
<path d="M3.8 7.2C7.4 7.2 9.2 9.4 11.2 11.8C13.2 14.2 15.0 16.4 18.4 16.4" stroke="url(#t)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M3.8 16.4C7.4 16.4 9.2 14.2 11.2 11.8C13.2 9.4 15.0 7.2 18.4 7.2" stroke="url(#m)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M16.8 4.4L21.0 7.2L16.8 10.0V4.4Z" fill="url(#m)"/>
<path d="M16.8 13.6L21.0 16.4L16.8 19.2V13.6Z" fill="url(#t)"/>''';

  static const String _bodyRepeat = '''
<path d="M17.2 7.2H8.0C5.4 7.2 3.4 9.2 3.4 11.6C3.4 12.7 3.8 13.7 4.4 14.5" stroke="url(#t)" stroke-width="2.9" stroke-linecap="round"/>
<path d="M6.8 17.0H16.0C18.6 17.0 20.6 15.0 20.6 12.6C20.6 11.5 20.2 10.5 19.6 9.7" stroke="url(#g)" stroke-width="2.9" stroke-linecap="round"/>
<path d="M15.8 4.2L20.2 7.2L15.8 10.2V4.2Z" fill="url(#o)"/>
<path d="M8.2 14.0L3.8 17.0L8.2 20.0V14.0Z" fill="url(#m)"/>''';

  static const String _bodyRepeatOne = '''
<path d="M17.2 7.2H8.0C5.4 7.2 3.4 9.2 3.4 11.6" stroke="url(#t)" stroke-width="2.7" stroke-linecap="round"/>
<path d="M6.8 17.0H16.0C18.6 17.0 20.6 15.0 20.6 12.6" stroke="url(#g)" stroke-width="2.7" stroke-linecap="round"/>
<path d="M15.8 4.4L20.0 7.2L15.8 10.0V4.4Z" fill="url(#o)"/>
<path d="M8.2 14.2L4.0 17.0L8.2 19.8V14.2Z" fill="url(#m)"/>
<circle cx="11.4" cy="12.6" r="3.9" fill="#0A0714"/>
<circle cx="12.2" cy="11.8" r="3.9" fill="url(#r)"/>
<path d="M11.6 10.3L12.6 9.8V13.8" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyCast = '''
<rect x="2.6" y="5.2" width="17.8" height="13.2" rx="3.0" fill="#0A0714"/>
<rect x="3.8" y="3.8" width="17.8" height="13.2" rx="3.0" fill="url(#v)"/>
<rect x="6.4" y="6.2" width="12.4" height="7.6" rx="1.4" fill="url(#t)"/>
<circle cx="5.4" cy="18.8" r="1.8" fill="url(#g)"/>
<path d="M4.8 14.2C7.4 14.4 9.6 16.6 9.8 19.2" stroke="url(#o)" stroke-width="2.0" stroke-linecap="round"/>
<path d="M4.8 11.0C9.2 11.3 12.6 14.7 12.8 19.2" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round"/>''';

  static const String _bodySettings = '''
<path d="M9.6 3.8C9.9 3.0 12.7 3.0 13.0 3.8L13.7 5.8C14.3 6.0 14.9 6.3 15.4 6.7L17.5 6.1C18.3 5.9 19.7 8.3 19.1 9.0L17.7 10.6C17.8 11.2 17.9 11.9 17.9 12.5C17.9 13.1 17.8 13.8 17.7 14.4L19.1 16.0C19.7 16.7 18.3 19.1 17.5 18.9L15.4 18.3C14.9 18.7 14.3 19.0 13.7 19.2L13.0 21.2C12.7 22.0 9.9 22.0 9.6 21.2L8.9 19.2C8.3 19.0 7.7 18.7 7.2 18.3L5.1 18.9C4.3 19.1 2.9 16.7 3.5 16.0L4.9 14.4C4.8 13.8 4.7 13.1 4.7 12.5C4.7 11.9 4.8 11.2 4.9 10.6L3.5 9.0C2.9 8.3 4.3 5.9 5.1 6.1L7.2 6.7C7.7 6.3 8.3 6.0 8.9 5.8L9.6 3.8Z" fill="#0A0714"/>
<path d="M10.8 2.6C11.1 1.8 13.9 1.8 14.2 2.6L14.9 4.6C15.5 4.8 16.1 5.1 16.6 5.5L18.7 4.9C19.5 4.7 20.9 7.1 20.3 7.8L18.9 9.4C19.0 10.0 19.1 10.7 19.1 11.3C19.1 11.9 19.0 12.6 18.9 13.2L20.3 14.8C20.9 15.5 19.5 17.9 18.7 17.7L16.6 17.1C16.1 17.5 15.5 17.8 14.9 18.0L14.2 20.0C13.9 20.8 11.1 20.8 10.8 20.0L10.1 18.0C9.5 17.8 8.9 17.5 8.4 17.1L6.3 17.7C5.5 17.9 4.1 15.5 4.7 14.8L6.1 13.2C6.0 12.6 5.9 11.9 5.9 11.3C5.9 10.7 6.0 10.0 6.1 9.4L4.7 7.8C4.1 7.1 5.5 4.7 6.3 4.9L8.4 5.5C8.9 5.1 9.5 4.8 10.1 4.6L10.8 2.6Z" fill="url(#v)"/>
<circle cx="12.5" cy="11.3" r="3.6" fill="#0A0714"/>
<circle cx="12.5" cy="11.3" r="2.0" fill="url(#g)"/>''';

  static const String _bodySound = '''
<path d="M3.2 10.4H7.6L13.2 5.4V19.6L7.6 15.6H3.2V10.4Z" fill="#0A0714"/>
<path d="M4.4 9.0H8.8L14.6 4.0V18.4L8.8 14.2H4.4V9.0Z" fill="url(#m)"/>
<path d="M18.2 7.8C20.2 9.8 20.2 13.4 18.2 15.4" stroke="url(#t)" stroke-width="2.6" stroke-linecap="round"/>
<path d="M16.4 9.8C17.4 10.8 17.4 12.4 16.4 13.4" stroke="url(#g)" stroke-width="2.2" stroke-linecap="round"/>''';

  static const String _bodyHeadphones = '''
<path d="M4.0 13.6C4.0 8.6 7.6 4.6 12.0 4.6C16.4 4.6 20.0 8.6 20.0 13.6" stroke="url(#v)" stroke-width="3.2" stroke-linecap="round"/>
<rect x="2.2" y="12.0" width="4.8" height="8.2" rx="2.0" fill="#0A0714"/>
<rect x="3.2" y="11.0" width="4.8" height="8.0" rx="2.0" fill="url(#t)"/>
<rect x="16.0" y="12.0" width="4.8" height="8.2" rx="2.0" fill="#0A0714"/>
<rect x="17.0" y="11.0" width="4.8" height="8.0" rx="2.0" fill="url(#m)"/>''';

  static const String _bodyCloud = '''
<path d="M6.4 19.6H16.4C18.9 19.6 20.8 17.7 20.8 15.3C20.8 13.1 19.2 11.3 17.0 11.0C16.3 7.9 13.6 5.8 10.4 5.8C6.9 5.8 4.1 8.4 3.8 11.8C2.4 12.5 1.8 13.9 1.8 15.5C1.8 17.8 3.6 19.6 6.4 19.6Z" fill="#0A0714"/>
<path d="M7.6 18.2H17.6C20.0 18.2 21.8 16.4 21.8 14.0C21.8 11.8 20.2 10.0 18.0 9.7C17.3 6.7 14.6 4.6 11.4 4.6C8.0 4.6 5.2 7.2 4.9 10.6C3.5 11.3 2.8 12.7 2.8 14.3C2.8 16.5 4.8 18.2 7.6 18.2Z" fill="url(#t)"/>
<path d="M8.6 13.6H15.8" stroke="#FFFFFF" stroke-width="2.0" stroke-linecap="round"/>''';

  static const String _bodyShield = '''
<path d="M11.0 3.6L18.8 6.6V12.2C18.8 16.8 15.4 20.2 11.0 21.6C6.6 20.2 3.2 16.8 3.2 12.2V6.6L11.0 3.6Z" fill="#0A0714"/>
<path d="M12.4 2.4L20.2 5.4V11.0C20.2 15.6 16.8 19.0 12.4 20.4C8.0 19.0 4.6 15.6 4.6 11.0V5.4L12.4 2.4Z" fill="url(#v)"/>
<path d="M12.4 2.4L20.2 5.4V11.0C20.2 15.6 16.8 19.0 12.4 20.4V2.4Z" fill="url(#m)" fill-opacity="0.65"/>
<path d="M9.0 11.2L11.4 13.6L16.0 8.8" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyTimer = '''
<rect x="8.8" y="2.2" width="6.4" height="2.6" rx="1.2" fill="url(#o)"/>
<circle cx="11.0" cy="14.2" r="7.8" fill="#0A0714"/>
<circle cx="12.4" cy="13.0" r="7.8" fill="url(#r)"/>
<circle cx="12.4" cy="13.0" r="5.2" fill="#FFFFFF"/>
<path d="M12.4 9.8V13.0L14.8 14.4" stroke="#0A0714" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyReplay = '''
<path d="M18.6 12.4C18.6 16.0 15.6 19.0 12.0 19.0C8.4 19.0 5.4 16.0 5.4 12.4C5.4 8.8 8.4 5.8 12.0 5.8C13.9 5.8 15.6 6.6 16.8 7.8" stroke="url(#g)" stroke-width="3.2" stroke-linecap="round"/>
<path d="M17.2 3.8L19.4 8.8L14.2 9.0L17.2 3.8Z" fill="url(#o)"/>
<circle cx="12.0" cy="12.4" r="2.2" fill="url(#m)"/>''';

  static const String _bodyDevice = '''
<rect x="4.8" y="3.6" width="12.4" height="18.6" rx="3.0" fill="#0A0714"/>
<rect x="6.2" y="2.2" width="12.4" height="18.6" rx="3.0" fill="url(#v)"/>
<rect x="8.4" y="4.8" width="8.0" height="11.4" rx="1.4" fill="url(#t)"/>
<circle cx="12.4" cy="18.4" r="1.2" fill="url(#g)"/>''';

  static const String _bodyVideo = '''
<rect x="2.2" y="5.8" width="18.4" height="14.2" rx="3.4" fill="#0A0714"/>
<rect x="3.4" y="4.4" width="18.4" height="14.2" rx="3.4" fill="url(#r)"/>
<path d="M10.4 8.4L16.4 11.5L10.4 14.6V8.4Z" fill="#FFFFFF"/>
<rect x="5.4" y="6.2" width="3.2" height="1.6" rx="0.8" fill="url(#g)"/>''';

  static const String _bodyLock = '''
<path d="M8.4 10.6V7.6C8.4 5.4 10.1 3.6 12.2 3.6C14.3 3.6 16.0 5.4 16.0 7.6V10.6" stroke="url(#t)" stroke-width="2.9" stroke-linecap="round"/>
<rect x="4.0" y="11.0" width="14.4" height="10.4" rx="2.8" fill="#0A0714"/>
<rect x="5.2" y="9.6" width="14.4" height="10.4" rx="2.8" fill="url(#o)"/>
<circle cx="12.4" cy="14.2" r="1.8" fill="#0A0714"/>
<rect x="11.6" y="14.8" width="1.6" height="2.8" rx="0.8" fill="#0A0714"/>''';

  static const String _bodyContrast = '''
<circle cx="11.0" cy="13.0" r="8.6" fill="#0A0714"/>
<circle cx="12.4" cy="11.6" r="8.6" fill="url(#t)"/>
<path d="M12.4 3.0A8.6 8.6 0 0 1 12.4 20.2V3.0Z" fill="url(#m)"/>
<circle cx="12.4" cy="11.6" r="2.6" fill="#0A0714"/>''';

  static const String _bodyQr = '''
<rect x="2.6" y="4.0" width="7.2" height="7.2" rx="1.6" fill="#0A0714"/>
<rect x="3.6" y="3.0" width="7.2" height="7.2" rx="1.6" fill="url(#g)"/>
<rect x="5.6" y="5.0" width="3.2" height="3.2" rx="0.6" fill="#0A0714"/>
<rect x="13.0" y="4.0" width="7.2" height="7.2" rx="1.6" fill="#0A0714"/>
<rect x="14.0" y="3.0" width="7.2" height="7.2" rx="1.6" fill="url(#m)"/>
<rect x="16.0" y="5.0" width="3.2" height="3.2" rx="0.6" fill="#0A0714"/>
<rect x="2.6" y="14.0" width="7.2" height="7.2" rx="1.6" fill="#0A0714"/>
<rect x="3.6" y="13.0" width="7.2" height="7.2" rx="1.6" fill="url(#t)"/>
<rect x="5.6" y="15.0" width="3.2" height="3.2" rx="0.6" fill="#0A0714"/>
<rect x="14.0" y="13.0" width="3.2" height="3.2" rx="0.8" fill="url(#o)"/>
<rect x="18.0" y="17.0" width="3.2" height="3.2" rx="0.8" fill="url(#r)"/>
<rect x="18.0" y="13.0" width="3.0" height="3.0" rx="0.8" fill="#FFFFFF"/>''';

  static const String _bodyKey = '''
<circle cx="7.6" cy="13.0" r="5.0" fill="#0A0714"/>
<circle cx="8.6" cy="11.8" r="5.0" fill="url(#o)"/>
<circle cx="8.6" cy="11.8" r="2.0" fill="#0A0714"/>
<path d="M13.2 11.8H21.0M17.4 11.8V15.8M20.4 11.8V14.8" stroke="url(#g)" stroke-width="2.9" stroke-linecap="round"/>''';

  static const String _bodyClipboard = '''
<rect x="4.0" y="6.2" width="14.2" height="15.2" rx="2.8" fill="#0A0714"/>
<rect x="5.2" y="5.0" width="14.2" height="15.2" rx="2.8" fill="url(#t)"/>
<rect x="8.6" y="2.6" width="7.4" height="3.8" rx="1.5" fill="url(#m)"/>
<rect x="8.2" y="10.4" width="8.0" height="2.0" rx="1.0" fill="#0A0714"/>
<rect x="8.2" y="14.0" width="5.6" height="2.0" rx="1.0" fill="#FFFFFF"/>''';

  static const String _bodyVinylDisc = '''
<circle cx="11.0" cy="13.0" r="8.8" fill="#0A0714"/>
<circle cx="12.2" cy="11.8" r="8.8" fill="url(#v)"/>
<circle cx="12.2" cy="11.8" r="6.2" fill="#0A0714"/>
<circle cx="12.2" cy="11.8" r="4.0" fill="url(#r)"/>
<circle cx="12.2" cy="11.8" r="1.4" fill="#FFFFFF"/>''';

  static const String _bodyVinylLocked = '''
<circle cx="11.0" cy="13.0" r="8.4" fill="#0A0714"/>
<circle cx="12.2" cy="11.8" r="8.4" fill="url(#v)"/>
<circle cx="12.2" cy="11.8" r="3.4" fill="#0A0714"/>
<path d="M5.4 5.4L18.8 18.8" stroke="url(#o)" stroke-width="2.8" stroke-linecap="round"/>''';

  static const String _bodyRewind10 = '''
<path d="M12.2 6.6L4.0 12.2L12.2 17.8V6.6Z" fill="url(#t)"/>
<path d="M20.2 6.6L12.0 12.2L20.2 17.8V6.6Z" fill="url(#m)"/>''';

  static const String _bodyForward10 = '''
<path d="M3.8 6.6L12.0 12.2L3.8 17.8V6.6Z" fill="url(#m)"/>
<path d="M11.8 6.6L20.0 12.2L11.8 17.8V6.6Z" fill="url(#t)"/>''';

  static const String _bodyVolumeLow = '''
<path d="M3.6 10.4H7.8L13.4 5.6V19.4L7.8 15.6H3.6V10.4Z" fill="#0A0714"/>
<path d="M4.8 9.0H9.0L14.6 4.2V18.0L9.0 14.2H4.8V9.0Z" fill="url(#t)"/>
<path d="M18.2 9.6C19.4 10.8 19.4 12.8 18.2 14.0" stroke="url(#g)" stroke-width="2.4" stroke-linecap="round"/>''';

  static const String _bodyVolumeMute = '''
<path d="M3.2 10.4H7.4L12.6 5.8V19.2L7.4 15.6H3.2V10.4Z" fill="#0A0714"/>
<path d="M4.4 9.0H8.6L13.8 4.4V17.8L8.6 14.2H4.4V9.0Z" fill="url(#v)"/>
<path d="M17.0 9.4L21.0 14.4M21.0 9.4L17.0 14.4" stroke="url(#r)" stroke-width="2.6" stroke-linecap="round"/>''';

  static const String _bodyUsbDac = '''
<rect x="5.0" y="6.8" width="12.2" height="12.2" rx="2.6" fill="#0A0714"/>
<rect x="6.2" y="5.6" width="12.2" height="12.2" rx="2.6" fill="url(#g)"/>
<path d="M9.0 11.8H10.6L11.6 9.2L13.0 14.2L14.0 11.8H15.4" stroke="#0A0714" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M9.6 2.8V4.8M14.8 2.8V4.8M9.6 18.8V21.0M14.8 18.8V21.0M2.8 9.4H4.8M2.8 14.6H4.8M19.2 9.4H21.2M19.2 14.6H21.2" stroke="url(#m)" stroke-width="2.3" stroke-linecap="round"/>''';

  static const String _bodyAudioPulse = '''
<rect x="3.0" y="9.4" width="2.8" height="5.4" rx="1.2" fill="url(#t)"/>
<rect x="7.0" y="6.2" width="2.8" height="11.8" rx="1.2" fill="url(#g)"/>
<rect x="11.0" y="3.4" width="2.8" height="17.4" rx="1.2" fill="url(#m)"/>
<rect x="15.0" y="6.8" width="2.8" height="10.6" rx="1.2" fill="url(#o)"/>
<rect x="19.0" y="9.4" width="2.8" height="5.4" rx="1.2" fill="url(#r)"/>''';

  static const String _bodyCoverSync = '''
<circle cx="11.0" cy="13.0" r="8.2" fill="#0A0714"/>
<circle cx="12.2" cy="11.8" r="8.2" fill="url(#t)"/>
<circle cx="12.2" cy="11.8" r="3.4" fill="#0A0714"/>
<path d="M15.8 6.0L19.4 5.4L18.8 9.0" stroke="url(#m)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyStream = '''
<path d="M4.0 16.4L11.6 3.6L19.8 16.4L11.6 21.0L4.0 16.4Z" fill="#0A0714"/>
<path d="M5.2 15.2L12.6 2.8L20.4 15.2L12.6 19.6L5.2 15.2Z" fill="url(#o)"/>
<path d="M12.6 2.8L20.4 15.2L12.6 19.6V2.8Z" fill="url(#r)"/>
<circle cx="12.6" cy="12.4" r="2.2" fill="#FFFFFF"/>''';

  // ---------------------------------------------------------------------------
  // Complete TyfsIconGlyph -> Chroma pure-body mapping
  // ---------------------------------------------------------------------------

  static const Map<TyfsIconGlyph, String> _kTyfsBodies =
      <TyfsIconGlyph, String>{
    TyfsIconGlyph.bentoHome: _bodyBentoHome,
    TyfsIconGlyph.search: _bodySearch,
    TyfsIconGlyph.radioWave: _bodyRadioWave,
    TyfsIconGlyph.slidersDeck: _bodySlidersDeck,
    TyfsIconGlyph.help: '''
<circle cx="11.0" cy="13.0" r="8.6" fill="#0A0714"/>
<circle cx="12.4" cy="11.6" r="8.6" fill="url(#o)"/>
<path d="M10.1 9.4C10.1 8.0 11.1 7.1 12.5 7.1C13.9 7.1 14.9 8.0 14.9 9.2C14.9 10.3 14.0 10.9 13.1 11.4C12.6 11.8 12.4 12.2 12.4 13.0" stroke="#0A0714" stroke-width="2.2" stroke-linecap="round"/>
<circle cx="12.4" cy="16.0" r="1.25" fill="#FFFFFF"/>''',
    TyfsIconGlyph.chevronLeft: '''
<path d="M14.2 6.0L7.4 12.8L14.2 19.6" stroke="#0A0714" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M15.4 4.8L8.6 11.6L15.4 18.4" stroke="url(#t)" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronRight: '''
<path d="M8.6 6.0L15.4 12.8L8.6 19.6" stroke="#0A0714" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M9.8 4.8L16.6 11.6L9.8 18.4" stroke="url(#t)" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronDown: '''
<path d="M5.0 9.8L11.8 16.6L18.6 9.8" stroke="#0A0714" stroke-width="4.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M6.0 8.6L12.6 15.2L19.2 8.6" stroke="url(#g)" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.arrowUpRight: '''
<path d="M6.0 18.2L16.8 7.4M9.0 7.4H16.8V15.2" stroke="#0A0714" stroke-width="3.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M7.0 17.0L17.8 6.2M10.0 6.2H17.8V14.0" stroke="url(#g)" stroke-width="3.0" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.heart: _bodyHeartOutline,
    TyfsIconGlyph.heartFilled: _bodyHeartFilled,
    TyfsIconGlyph.play: _bodyPlay,
    TyfsIconGlyph.pause: _bodyPause,
    TyfsIconGlyph.skipNext: _bodySkipNext,
    TyfsIconGlyph.skipPrevious: _bodySkipPrevious,
    TyfsIconGlyph.cast: _bodyCast,
    TyfsIconGlyph.moreVertical: _bodyMoreVertical,
    TyfsIconGlyph.shuffle: _bodyShuffle,
    TyfsIconGlyph.sun: _bodySun,
    TyfsIconGlyph.moon: _bodyMoon,
    TyfsIconGlyph.plus: '''
<rect x="9.2" y="4.8" width="4.2" height="16.0" rx="1.6" fill="#0A0714"/>
<rect x="3.2" y="10.8" width="16.0" height="4.2" rx="1.6" fill="#0A0714"/>
<rect x="10.2" y="3.6" width="4.2" height="16.0" rx="1.6" fill="url(#g)"/>
<rect x="4.2" y="9.6" width="16.0" height="4.2" rx="1.6" fill="url(#t)"/>''',
    TyfsIconGlyph.queue: _bodyQueue,
    TyfsIconGlyph.lyrics: _bodyLyrics,
    TyfsIconGlyph.folderMusic: _bodyFolderMusic,
    TyfsIconGlyph.wifiOff: _bodyOffline,
    TyfsIconGlyph.refresh: _bodyReplay,
    TyfsIconGlyph.musicNote: _bodyMusicNote,
    TyfsIconGlyph.trash: '''
<rect x="4.0" y="6.0" width="14.6" height="3.2" rx="1.4" fill="#0A0714"/>
<rect x="5.0" y="4.8" width="14.6" height="3.2" rx="1.4" fill="url(#o)"/>
<rect x="9.2" y="2.4" width="6.2" height="2.4" rx="1.0" fill="url(#g)"/>
<path d="M5.8 9.8H17.2L16.3 19.6C16.2 20.6 15.3 21.4 14.3 21.4H8.7C7.7 21.4 6.8 20.6 6.7 19.6L5.8 9.8Z" fill="#0A0714"/>
<path d="M6.8 8.8H18.0L17.1 18.6C17.0 19.6 16.1 20.4 15.1 20.4H9.7C8.7 20.4 7.8 19.6 7.7 18.6L6.8 8.8Z" fill="url(#r)"/>
<rect x="9.8" y="11.6" width="1.6" height="5.8" rx="0.8" fill="#FFFFFF"/>
<rect x="13.4" y="11.6" width="1.6" height="5.8" rx="0.8" fill="#FFFFFF"/>''',
    TyfsIconGlyph.repeat: _bodyRepeat,
    TyfsIconGlyph.repeatOne: _bodyRepeatOne,
    TyfsIconGlyph.copy: '''
<rect x="3.2" y="3.4" width="11.6" height="13.0" rx="2.6" fill="url(#v)"/>
<rect x="7.8" y="8.4" width="11.6" height="13.0" rx="2.6" fill="#0A0714"/>
<rect x="9.0" y="7.2" width="11.6" height="13.0" rx="2.6" fill="url(#t)"/>
<rect x="11.6" y="10.4" width="6.4" height="1.8" rx="0.9" fill="#0A0714"/>
<rect x="11.6" y="13.8" width="4.6" height="1.8" rx="0.9" fill="#FFFFFF"/>''',
    TyfsIconGlyph.close: '''
<path d="M5.4 6.8L17.4 18.8M17.4 6.8L5.4 18.8" stroke="#0A0714" stroke-width="4.2" stroke-linecap="round"/>
<path d="M6.4 5.6L18.4 17.6" stroke="url(#r)" stroke-width="3.4" stroke-linecap="round"/>
<path d="M18.4 5.6L6.4 17.6" stroke="url(#o)" stroke-width="3.4" stroke-linecap="round"/>''',
    TyfsIconGlyph.libraryStack: _bodyLibraryStack,
    TyfsIconGlyph.download: _bodyDownload,
    TyfsIconGlyph.checkCircle: _bodyCheckCircle,
    TyfsIconGlyph.share: _bodyShare,
  };

  // ---------------------------------------------------------------------------
  // Complete UI SVG Asset -> Chroma pure-body mapping
  // ---------------------------------------------------------------------------

  static const String _bodyGenreCards = '''
<rect x="2.8" y="4.2" width="7.6" height="10.0" rx="2.2" fill="#0A0714"/>
<rect x="3.6" y="3.4" width="7.6" height="10.0" rx="2.2" fill="url(#v)"/>
<rect x="12.2" y="4.2" width="7.6" height="6.0" rx="2.0" fill="#0A0714"/>
<rect x="13.0" y="3.4" width="7.6" height="6.0" rx="2.0" fill="url(#o)"/>
<rect x="2.8" y="15.8" width="7.6" height="4.8" rx="1.8" fill="#0A0714"/>
<rect x="3.6" y="15.0" width="7.6" height="4.8" rx="1.8" fill="url(#g)"/>
<rect x="12.2" y="11.8" width="7.6" height="8.8" rx="2.2" fill="#0A0714"/>
<rect x="13.0" y="11.0" width="7.6" height="8.8" rx="2.2" fill="url(#t)"/>''';

  static const Map<String, String> _kAssetBodies = <String, String>{
    'assets/icons/tyfs_play.svg': _bodyPlay,
    'assets/icons/tyfs_pause.svg': _bodyPause,
    'assets/icons/nav_radio.svg': _bodyRadioWave,
    'assets/icons/nav_library.svg': _bodyLibraryStack,
    'assets/icons/cover_sync.svg': _bodyCoverSync,
    'assets/icons/lib_liked.svg': _bodyHeartFilled,
    'assets/icons/lib_downloads.svg': _bodyDownload,
    'assets/icons/lib_device.svg': _bodyFolderMusic,
    'assets/icons/lib_playlists.svg': _bodyQueue,
    'assets/icons/jigg_about.svg': _bodyLyrics,
    'assets/icons/jigg_access_code.svg': _bodyKey,
    'assets/icons/jigg_account_settings.svg': _bodyAccount,
    'assets/icons/jigg_appearance.svg': _bodyAppearance,
    'assets/icons/jigg_genre_cards.svg': _bodyGenreCards,
    'assets/icons/jigg_clipboard_paste.svg': _bodyClipboard,
    'assets/icons/jigg_cloud_storage.svg': _bodyCloud,
    'assets/icons/jigg_cloud_sync.svg': _bodyCloud,
    'assets/icons/jigg_contrast.svg': _bodyContrast,
    'assets/icons/jigg_device.svg': _bodyDevice,
    'assets/icons/jigg_headphones.svg': _bodyHeadphones,
    'assets/icons/jigg_heart.svg': _bodyHeartFilled,
    'assets/icons/jigg_lab.svg': _bodySlidersDeck,
    'assets/icons/jigg_moon.svg': _bodyMoon,
    'assets/icons/jigg_motion.svg': _bodyMotion,
    'assets/icons/jigg_offline.svg': _bodyOffline,
    'assets/icons/jigg_qr_code.svg': _bodyQr,
    'assets/icons/jigg_quality.svg': _bodyDiamond,
    'assets/icons/jigg_radio.svg': _bodyRadioWave,
    'assets/icons/jigg_replay.svg': _bodyReplay,
    'assets/icons/jigg_security_shield.svg': _bodyShield,
    'assets/icons/jigg_settings.svg': _bodySettings,
    'assets/icons/jigg_sound.svg': _bodySound,
    'assets/icons/jigg_stats.svg': _bodyStats,
    'assets/icons/jigg_stream.svg': _bodyStream,
    'assets/icons/jigg_sun.svg': _bodySun,
    'assets/icons/jigg_timer.svg': _bodyTimer,
    'assets/icons/jigg_vault.svg': _bodyFolderMusic,
    'assets/icons/jigg_video.svg': _bodyVideo,
  };

  // ---------------------------------------------------------------------------
  // Complete VinylPlayerGlyph -> Chroma pure-body mapping
  // ---------------------------------------------------------------------------

  static const Map<VinylPlayerGlyph, String> _kVinylBodies =
      <VinylPlayerGlyph, String>{
    VinylPlayerGlyph.appearance: _bodyAppearance,
    VinylPlayerGlyph.moreVert: _bodyMoreVertical,
    VinylPlayerGlyph.moreHoriz: _bodyMoreHorizontal,
    VinylPlayerGlyph.spinActive: _bodyVinylDisc,
    VinylPlayerGlyph.spinLocked: _bodyVinylLocked,
    VinylPlayerGlyph.heartOutline: _bodyHeartOutline,
    VinylPlayerGlyph.heartFilled: _bodyHeartFilled,
    VinylPlayerGlyph.rewind10: _bodyRewind10,
    VinylPlayerGlyph.forward10: _bodyForward10,
    VinylPlayerGlyph.play: _bodyPlay,
    VinylPlayerGlyph.pause: _bodyPause,
    VinylPlayerGlyph.shuffle: _bodyShuffle,
    VinylPlayerGlyph.skipPrevious: _bodySkipPrevious,
    VinylPlayerGlyph.skipNext: _bodySkipNext,
    VinylPlayerGlyph.repeat: _bodyRepeat,
    VinylPlayerGlyph.repeatOne: _bodyRepeatOne,
    VinylPlayerGlyph.lyrics: _bodyLyrics,
    VinylPlayerGlyph.soundFx: _bodyHeadphones,
    VinylPlayerGlyph.queue: _bodyQueue,
    VinylPlayerGlyph.audioPulse: _bodyAudioPulse,
    VinylPlayerGlyph.volume: _bodySound,
    VinylPlayerGlyph.volumeLow: _bodyVolumeLow,
    VinylPlayerGlyph.volumeMute: _bodyVolumeMute,
    VinylPlayerGlyph.lock: _bodyLock,
    VinylPlayerGlyph.usbDac: _bodyUsbDac,
    VinylPlayerGlyph.streams: _bodyStream,
    VinylPlayerGlyph.bitPerfect: _bodyDiamond,
  };
}
