import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import '../../features/player/widgets/vinyl_player_svg_icons.dart';
import 'lumino_icons.dart';
import 'tyfs_icons.dart';

/// Pure black-and-white frosted glass SVG icon family ("Frosted"):
/// - Dual-layer glassmorphic depth inspired by overlapping translucent planes:
///   1. Solid monochrome back layer (`url(#b)`) providing silhouette & depth.
///   2. Semi-translucent frosted glass front plane (`url(#f)`) with a subtle
///      specular rim (`url(#e)`) so the back form diffuses cleanly through.
///   3. High-contrast pure black/white cutout glyphs (`url(#w)` / `url(#k)`).
/// - Zero RGB hues anywhere: strictly neutral black, white, and frosted greys,
///   adapting automatically between dark surfaces and light surfaces.
class FrostedIcons {
  const FrostedIcons._();

  static const String _darkDefs = '''
<defs>
  <linearGradient id="b" x1="16%" y1="8%" x2="84%" y2="92%">
    <stop offset="0%" stop-color="#8E8E8E"/>
    <stop offset="100%" stop-color="#4A4A4A"/>
  </linearGradient>
  <linearGradient id="f" x1="12%" y1="6%" x2="88%" y2="94%">
    <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.72"/>
    <stop offset="55%" stop-color="#E6E6E6" stop-opacity="0.44"/>
    <stop offset="100%" stop-color="#C8C8C8" stop-opacity="0.22"/>
  </linearGradient>
  <linearGradient id="e" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.74"/>
    <stop offset="100%" stop-color="#FFFFFF" stop-opacity="0.16"/>
  </linearGradient>
  <linearGradient id="w" x1="0%" y1="0%" x2="0%" y2="100%">
    <stop offset="0%" stop-color="#FFFFFF"/>
    <stop offset="100%" stop-color="#F2F2F2"/>
  </linearGradient>
  <linearGradient id="k" x1="12%" y1="8%" x2="88%" y2="92%">
    <stop offset="0%" stop-color="#FFFFFF"/>
    <stop offset="100%" stop-color="#D4D4D4"/>
  </linearGradient>
</defs>''';

  static const String _lightDefs = '''
<defs>
  <linearGradient id="b" x1="16%" y1="8%" x2="84%" y2="92%">
    <stop offset="0%" stop-color="#222222"/>
    <stop offset="100%" stop-color="#000000"/>
  </linearGradient>
  <linearGradient id="f" x1="12%" y1="6%" x2="88%" y2="94%">
    <stop offset="0%" stop-color="#DFDFDF" stop-opacity="0.82"/>
    <stop offset="55%" stop-color="#B8B8B8" stop-opacity="0.58"/>
    <stop offset="100%" stop-color="#8A8A8A" stop-opacity="0.42"/>
  </linearGradient>
  <linearGradient id="e" x1="0%" y1="0%" x2="100%" y2="100%">
    <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.85"/>
    <stop offset="100%" stop-color="#000000" stop-opacity="0.22"/>
  </linearGradient>
  <linearGradient id="w" x1="0%" y1="0%" x2="0%" y2="100%">
    <stop offset="0%" stop-color="#FFFFFF"/>
    <stop offset="100%" stop-color="#F4F4F4"/>
  </linearGradient>
  <linearGradient id="k" x1="12%" y1="8%" x2="88%" y2="92%">
    <stop offset="0%" stop-color="#1E1E1E"/>
    <stop offset="100%" stop-color="#000000"/>
  </linearGradient>
</defs>''';

  static String _wrap(String body, {required bool lightSurface}) {
    final defs = lightSurface ? _lightDefs : _darkDefs;
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">$defs$body</svg>';
  }

  /// Builds a Frosted monochrome glass SVG widget for a [TyfsIconGlyph].
  static Widget buildTyfsGlyph(
    BuildContext context,
    TyfsIconGlyph glyph, {
    required double size,
    required Color requestedColor,
  }) {
    final tokens = context.tokens;
    final lightSurface =
        LuminoIcons.useLightSurfacePalette(context, requestedColor);
    final muted = LuminoIcons.isMutedColor(requestedColor, tokens);
    final svg = SvgPicture.string(
      markupForTyfsGlyph(glyph, lightSurface: lightSurface),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    return muted ? Opacity(opacity: 0.48, child: svg) : svg;
  }

  /// Builds a Frosted monochrome glass SVG widget for a registered UI SVG asset
  /// path, returning `null` for third-party brand emblems so they keep their
  /// original artwork.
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

  /// Builds a Frosted monochrome glass SVG widget for a [VinylPlayerGlyph].
  static Widget buildVinylGlyph(
    BuildContext context,
    VinylPlayerGlyph glyph, {
    required double size,
    required Color requestedColor,
  }) {
    final tokens = context.tokens;
    final lightSurface =
        LuminoIcons.useLightSurfacePalette(context, requestedColor);
    final muted = LuminoIcons.isMutedColor(requestedColor, tokens);
    final svg = SvgPicture.string(
      markupForVinylGlyph(glyph, lightSurface: lightSurface),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    return muted ? Opacity(opacity: 0.48, child: svg) : svg;
  }

  /// Returns true if [assetPath] has a Frosted glass icon variant.
  static bool supportsAsset(String assetPath) =>
      _kAssetBodies.containsKey(assetPath);

  /// Exposes raw Frosted SVG markup for a [TyfsIconGlyph].
  static String markupForTyfsGlyph(
    TyfsIconGlyph glyph, {
    bool lightSurface = false,
  }) =>
      _wrap(_kTyfsBodies[glyph]!, lightSurface: lightSurface);

  /// Exposes raw Frosted SVG markup for a UI asset path, or null if unsupported.
  static String? markupForAsset(
    String assetPath, {
    bool lightSurface = false,
  }) {
    final body = _kAssetBodies[assetPath];
    if (body == null) return null;
    return _wrap(body, lightSurface: lightSurface);
  }

  /// Exposes raw Frosted SVG markup for a [VinylPlayerGlyph].
  static String markupForVinylGlyph(
    VinylPlayerGlyph glyph, {
    bool lightSurface = false,
  }) =>
      _wrap(_kVinylBodies[glyph]!, lightSurface: lightSurface);

  // ---------------------------------------------------------------------------
  // Two-layer B&W Frosted Glass geometry primitives
  // ---------------------------------------------------------------------------

  // Layered Home: solid back roof/silhouette + frosted front house with crisp arch doorway
  static const String _bodyHome = '''
<path d="M12.6 3.1C13.3 2.55 14.3 2.55 15.0 3.1L20.1 7.3C20.6 7.7 20.9 8.3 20.9 9.0V16.0C20.9 17.2 19.9 18.2 18.7 18.2H9.2L12.6 3.1Z" fill="url(#b)"/>
<path d="M9.75 4.4C10.5 3.8 11.5 3.8 12.25 4.4L18.1 9.25C18.65 9.7 19.0 10.35 19.0 11.05V18.0C19.0 19.35 17.9 20.4 16.55 20.4H5.45C4.1 20.4 3.0 19.35 3.0 18.0V11.05C3.0 10.35 3.35 9.7 3.9 9.25L9.75 4.4Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<path d="M9.3 15.4C9.3 14.4 10.1 13.6 11.0 13.6C11.9 13.6 12.7 14.4 12.7 15.4V18.2C12.7 18.55 12.4 18.8 12.05 18.8H9.95C9.6 18.8 9.3 18.55 9.3 18.2V15.4Z" fill="url(#w)"/>''';

  // Search: solid back handle + overlapping frosted glass lens ring
  static const String _bodySearch = '''
<path d="M14.8 14.8L19.8 19.8" stroke="url(#b)" stroke-width="3.2" stroke-linecap="round"/>
<circle cx="10.4" cy="10.4" r="7.0" fill="url(#f)" stroke="url(#e)" stroke-width="0.7"/>
<circle cx="10.4" cy="10.4" r="3.1" stroke="url(#w)" stroke-width="1.35" stroke-opacity="0.9"/>''';

  // Library Stack: solid back spines + overlapping frosted angled sleeve
  static const String _bodyLibraryStack = '''
<rect x="4.0" y="4.5" width="4.2" height="15.0" rx="1.6" fill="url(#b)"/>
<rect x="9.6" y="6.2" width="4.0" height="13.3" rx="1.5" fill="url(#b)"/>
<path d="M14.8 5.2L17.9 4.4C18.7 4.2 19.5 4.7 19.7 5.5L21.0 17.5C21.2 18.3 20.7 19.1 19.9 19.3L16.8 20.1C16.0 20.3 15.2 19.8 15.0 19.0L13.7 7.0C13.5 6.2 14.0 5.4 14.8 5.2Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<rect x="10.6" y="9.5" width="8.5" height="9.5" rx="2.3" fill="url(#f)" stroke="url(#e)" stroke-width="0.55"/>''';

  // Radio / Pie Disc (modeled on reference overlapping pie discs)
  static const String _bodyRadioDisc = '''
<circle cx="9.6" cy="12.0" r="6.6" fill="url(#b)"/>
<path d="M14.5 5.2C10.9 5.2 8.0 8.2 8.0 12.0C8.0 15.8 10.9 18.8 14.5 18.8C16.6 18.8 18.5 17.7 19.6 16.0L15.0 12.0L19.6 8.0C18.5 6.3 16.6 5.2 14.5 5.2Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<path d="M20.8 9.2C21.6 10.9 21.6 13.1 20.8 14.8L17.0 12.0L20.8 9.2Z" fill="url(#b)"/>''';

  // Equalizer Sliders (directly modeled on reference bottom-right 3-track sliders)
  static const String _bodySliders = '''
<rect x="5.2" y="3.5" width="2.4" height="17.0" rx="1.2" fill="url(#b)"/>
<rect x="10.8" y="3.5" width="2.4" height="17.0" rx="1.2" fill="url(#b)"/>
<rect x="16.4" y="3.5" width="2.4" height="17.0" rx="1.2" fill="url(#b)"/>
<circle cx="6.4" cy="15.0" r="2.7" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="12.0" cy="8.4" r="2.7" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="17.6" cy="14.0" r="2.7" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>''';

  // Play (modeled on reference overlapping wedge triangles & circles)
  static const String _bodyPlay = '''
<path d="M4.2 6.0C4.2 4.85 5.25 4.2 6.2 4.75L7.6 5.55V18.45L6.2 19.25C5.25 19.8 4.2 19.15 4.2 18.0V6.0Z" fill="url(#b)"/>
<path d="M7.6 5.4C7.6 4.1 9.05 3.35 10.15 4.05L19.8 10.65C20.75 11.3 20.75 12.7 19.8 13.35L10.15 19.95C9.05 20.65 7.6 19.9 7.6 18.6V5.4Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>''';

  // Pause: solid back shadow bar + twin frosted glass bars
  static const String _bodyPause = '''
<rect x="6.5" y="4.2" width="4.4" height="14.4" rx="2.0" fill="url(#b)"/>
<rect x="14.5" y="4.2" width="4.4" height="14.4" rx="2.0" fill="url(#b)"/>
<rect x="5.0" y="5.0" width="4.6" height="15.0" rx="2.1" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<rect x="13.2" y="5.0" width="4.6" height="15.0" rx="2.1" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>''';

  // Heart Outline
  static const String _bodyHeart = '''
<path d="M12.8 6.4C14.1 4.6 16.9 4.5 18.6 6.2C20.4 8.0 20.3 11.2 17.5 14.1L12.6 18.9L11.6 18.0" fill="url(#b)"/>
<path d="M11.6 19.3C11.6 19.3 4.0 14.2 4.0 9.0C4.0 6.3 6.2 4.4 8.7 4.4C10.2 4.4 11.2 5.2 11.8 6.2C12.4 5.2 13.4 4.4 14.9 4.4C17.4 4.4 19.6 6.3 19.6 9.0C19.6 14.2 12.0 19.3 12.0 19.3H11.6Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.7"/>''';

  // Heart Filled: dual-layered frosted heart with specular glow cutout
  static const String _bodyHeartFilled = '''
<path d="M13.2 5.8C15.0 4.0 18.1 4.2 19.8 6.1C21.5 8.1 21.1 11.6 17.9 14.7L13.0 19.4L11.5 18.2Z" fill="url(#b)"/>
<path d="M11.4 19.8C11.4 19.8 3.6 14.4 3.6 8.9C3.6 6.0 5.9 4.0 8.5 4.0C10.1 4.0 11.2 4.8 11.8 5.9C12.4 4.8 13.5 4.0 15.1 4.0C17.7 4.0 20.0 6.0 20.0 8.9C20.0 14.4 12.2 19.8 12.2 19.8H11.4Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M11.8 10.0L9.2 12.2C10.2 13.6 11.8 15.0 11.8 15.0C11.8 15.0 13.4 13.6 14.4 12.2L11.8 10.0Z" fill="url(#w)" fill-opacity="0.88"/>''';

  // Skip Next / Previous
  static const String _bodySkipNext = '''
<rect x="16.4" y="5.0" width="2.8" height="14.0" rx="1.4" fill="url(#b)"/>
<path d="M4.8 5.8C4.8 4.75 6.0 4.1 6.9 4.7L15.4 10.9C16.15 11.45 16.15 12.55 15.4 13.1L6.9 19.3C6.0 19.9 4.8 19.25 4.8 18.2V5.8Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>''';

  static const String _bodySkipPrevious = '''
<rect x="4.8" y="5.0" width="2.8" height="14.0" rx="1.4" fill="url(#b)"/>
<path d="M19.2 5.8C19.2 4.75 18.0 4.1 17.1 4.7L8.6 10.9C7.85 11.45 7.85 12.55 8.6 13.1L17.1 19.3C18.0 19.9 19.2 19.25 19.2 18.2V5.8Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>''';

  static const String _bodyRewind10 = '''
<path d="M12.2 5.8C12.2 4.8 11.0 4.2 10.1 4.8L3.8 10.6C3.0 11.35 3.0 12.65 3.8 13.4L10.1 19.2C11.0 19.8 12.2 19.2 12.2 18.2V5.8Z" fill="url(#b)"/>
<path d="M19.8 5.8C19.8 4.8 18.6 4.2 17.7 4.8L11.4 10.6C10.6 11.35 10.6 12.65 11.4 13.4L17.7 19.2C18.6 19.8 19.8 19.2 19.8 18.2V5.8Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>''';

  static const String _bodyForward10 = '''
<path d="M11.8 5.8C11.8 4.8 13.0 4.2 13.9 4.8L20.2 10.6C21.0 11.35 21.0 12.65 20.2 13.4L13.9 19.2C13.0 19.8 11.8 19.2 11.8 18.2V5.8Z" fill="url(#b)"/>
<path d="M4.2 5.8C4.2 4.8 5.4 4.2 6.3 4.8L12.6 10.6C13.4 11.35 13.4 12.65 12.6 13.4L6.3 19.2C5.4 19.8 4.2 19.2 4.2 18.2V5.8Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>''';

  // Cast
  static const String _bodyCast = '''
<rect x="4.5" y="4.5" width="16.0" height="12.5" rx="3.0" fill="url(#b)"/>
<path d="M3.2 8.2C3.2 6.7 4.4 5.5 5.9 5.5H17.8C19.3 5.5 20.5 6.7 20.5 8.2V16.8C20.5 18.3 19.3 19.5 17.8 19.5H11.5C11.5 14.5 7.8 10.8 3.2 10.8V8.2Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<path d="M3.5 15.2A4.2 4.2 0 0 1 7.7 19.4M3.5 12.2A7.2 7.2 0 0 1 10.7 19.4" stroke="url(#w)" stroke-width="1.5" stroke-linecap="round"/>
<circle cx="4.2" cy="18.7" r="1.3" fill="url(#w)"/>''';

  // More Vertical & Horizontal (modeled on reference squircle card + 3 dots)
  static const String _bodyMoreVertical = '''
<rect x="7.8" y="2.8" width="10.4" height="14.2" rx="3.2" transform="rotate(8 13 9.9)" fill="url(#b)"/>
<rect x="6.5" y="4.5" width="11.0" height="15.4" rx="3.6" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<circle cx="12.0" cy="8.4" r="1.2" fill="url(#w)"/>
<circle cx="12.0" cy="12.2" r="1.2" fill="url(#w)"/>
<circle cx="12.0" cy="16.0" r="1.2" fill="url(#w)"/>''';

  static const String _bodyMoreHorizontal = '''
<rect x="6.2" y="4.4" width="14.0" height="10.6" rx="3.4" transform="rotate(10 13.2 9.7)" fill="url(#b)"/>
<rect x="3.5" y="6.8" width="15.4" height="11.2" rx="3.8" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<circle cx="7.6" cy="12.4" r="1.2" fill="url(#w)"/>
<circle cx="11.2" cy="12.4" r="1.2" fill="url(#w)"/>
<circle cx="14.8" cy="12.4" r="1.2" fill="url(#w)"/>''';

  // Shuffle
  static const String _bodyShuffle = '''
<path d="M4.0 7.2H7.8C9.0 7.2 10.1 7.8 10.8 8.8L13.8 15.2C14.5 16.2 15.6 16.8 16.8 16.8H19.8" stroke="url(#b)" stroke-width="2.4" stroke-linecap="round"/>
<path d="M17.2 14.2L20.0 16.8L17.2 19.4" stroke="url(#b)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M4.0 16.8H7.8C9.0 16.8 10.1 16.2 10.8 15.2L13.8 8.8C14.5 7.8 15.6 7.2 16.8 7.2H19.8" stroke="url(#k)" stroke-width="2.4" stroke-linecap="round"/>
<path d="M17.2 4.6L20.0 7.2L17.2 9.8" stroke="url(#k)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Sun & Moon
  static const String _bodySun = '''
<circle cx="12" cy="12" r="7.8" fill="url(#b)" fill-opacity="0.35"/>
<circle cx="12" cy="12" r="5.0" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M12 2.8V4.6M12 19.4V21.2M2.8 12H4.6M19.4 12H21.2M5.5 5.5L6.8 6.8M17.2 17.2L18.5 18.5M18.5 5.5L17.2 6.8M6.8 17.2L5.5 18.5" stroke="url(#k)" stroke-width="1.8" stroke-linecap="round"/>''';

  static const String _bodyMoon = '''
<circle cx="13.5" cy="11.0" r="6.8" fill="url(#b)"/>
<path d="M19.4 14.6A7.6 7.6 0 0 1 9.4 4.6A7.8 7.8 0 1 0 19.4 14.6Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>''';

  // Queue & Lyrics (modeled on reference overlapping bubble/card + white bars)
  static const String _bodyQueue = '''
<rect x="6.5" y="4.2" width="14.2" height="11.2" rx="3.2" fill="url(#b)"/>
<rect x="3.5" y="7.6" width="14.8" height="12.2" rx="3.5" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M6.8 11.4H15.0M6.8 14.2H15.0M6.8 17.0H12.2" stroke="url(#w)" stroke-width="1.5" stroke-linecap="round"/>''';

  static const String _bodyLyrics = '''
<path d="M11.6 3.8C16.2 3.8 19.8 6.8 19.8 10.6C19.8 14.4 16.2 17.2 11.6 17.2C10.5 17.2 9.4 17.0 8.5 16.6L5.0 18.4L6.0 15.2C4.5 13.9 3.6 12.3 3.6 10.6C3.6 6.8 7.2 3.8 11.6 3.8Z" fill="url(#b)"/>
<path d="M13.5 7.4C17.4 7.4 20.6 9.8 20.6 12.8C20.6 14.2 19.9 15.5 18.7 16.5L19.6 19.4L16.4 17.8C15.5 18.1 14.5 18.2 13.5 18.2C9.6 18.2 6.4 15.8 6.4 12.8C6.4 9.8 9.6 7.4 13.5 7.4Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<path d="M9.8 11.4H17.2M9.8 13.8H14.8" stroke="url(#w)" stroke-width="1.45" stroke-linecap="round"/>''';

  // Folder Music (modeled directly on reference folder+play)
  static const String _bodyFolderMusic = '''
<path d="M3.8 6.2C3.8 4.85 4.85 3.8 6.2 3.8H9.8L11.6 5.6H17.8C19.15 5.6 20.2 6.65 20.2 8.0V17.6H3.8V6.2Z" fill="url(#b)"/>
<path d="M4.6 8.2C4.6 7.1 5.5 6.2 6.6 6.2H20.0C20.9 6.2 21.55 7.05 21.3 7.9L19.6 18.2C19.45 19.0 18.75 19.6 17.9 19.6H4.9C4.1 19.6 3.55 18.85 3.7 18.05L4.6 8.2Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M10.9 10.6C10.9 10.05 11.5 9.75 11.95 10.05L15.4 12.35C15.8 12.62 15.8 13.2 15.4 13.47L11.95 15.77C11.5 16.07 10.9 15.75 10.9 15.2V10.6Z" fill="url(#w)"/>''';

  // Check Circle (modeled directly on reference layered rounded check card)
  static const String _bodyCheckCircle = '''
<rect x="4.0" y="3.5" width="11.8" height="14.5" rx="3.4" fill="url(#b)"/>
<rect x="8.2" y="6.0" width="11.8" height="14.5" rx="3.4" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M11.2 13.3L13.1 15.2L17.0 11.2" stroke="url(#w)" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Copy (two overlapping frosted cards)
  static const String _bodyCopy = '''
<rect x="4.0" y="3.6" width="11.5" height="13.5" rx="3.2" fill="url(#b)"/>
<rect x="8.5" y="6.8" width="11.5" height="13.5" rx="3.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M11.6 11.8H17.0M11.6 14.8H15.2" stroke="url(#w)" stroke-width="1.45" stroke-linecap="round"/>''';

  // Download
  static const String _bodyDownload = '''
<rect x="4.0" y="13.6" width="16.0" height="6.2" rx="2.8" fill="url(#b)"/>
<circle cx="12.0" cy="10.0" r="6.4" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M12.0 6.8V12.8M9.5 10.4L12.0 13.0L14.5 10.4" stroke="url(#w)" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Share
  static const String _bodyShare = '''
<path d="M15.2 6.8L8.4 10.8M15.2 17.2L8.4 13.2" stroke="url(#b)" stroke-width="2.2" stroke-linecap="round"/>
<circle cx="16.8" cy="6.2" r="2.9" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<circle cx="6.6" cy="12.0" r="3.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<circle cx="16.8" cy="17.8" r="2.9" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>''';

  // Repeat & Repeat One
  static const String _bodyRepeat = '''
<path d="M16.8 6.4H8.2C5.8 6.4 4.0 8.2 4.0 10.6V11.8" stroke="url(#b)" stroke-width="2.3" stroke-linecap="round"/>
<path d="M14.8 4.0L17.8 6.4L14.8 8.8" stroke="url(#b)" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M7.2 17.6H15.8C18.2 17.6 20.0 15.8 20.0 13.4V12.2" stroke="url(#k)" stroke-width="2.3" stroke-linecap="round"/>
<path d="M9.2 15.2L6.2 17.6L9.2 20.0" stroke="url(#k)" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyRepeatOne = '''
$_bodyRepeat
<circle cx="12.0" cy="12.0" r="4.0" fill="url(#f)" stroke="url(#e)" stroke-width="0.55"/>
<path d="M12.0 10.1V13.9M11.2 10.8L12.0 10.1" stroke="url(#w)" stroke-width="1.35" stroke-linecap="round"/>''';

  // Music Note
  static const String _bodyMusicNote = '''
<path d="M12.8 4.2L19.0 3.2V6.6L12.8 7.6V16.0H10.5V5.0C10.5 4.55 11.4 4.35 12.8 4.2Z" fill="url(#b)"/>
<circle cx="9.2" cy="16.5" r="4.1" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="9.2" cy="16.5" r="1.4" fill="url(#w)"/>''';

  // Wifi Off
  static const String _bodyWifiOff = '''
<path d="M4.2 9.4A11.4 11.4 0 0 1 19.8 9.4" stroke="url(#b)" stroke-width="2.4" stroke-linecap="round"/>
<path d="M7.2 13.2A7.0 7.0 0 0 1 16.8 13.2" stroke="url(#f)" stroke-width="2.3" stroke-linecap="round"/>
<circle cx="12.0" cy="17.2" r="2.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.55"/>
<path d="M5.2 4.8L18.8 19.2" stroke="url(#k)" stroke-width="2.1" stroke-linecap="round"/>''';

  // Refresh / Replay
  static const String _bodyReplay = '''
<circle cx="12.0" cy="12.0" r="7.4" stroke="url(#b)" stroke-width="2.6"/>
<path d="M12.0 4.6A7.4 7.4 0 0 1 19.4 12.0A7.4 7.4 0 0 1 12.0 19.4" stroke="url(#f)" stroke-width="3.0" stroke-linecap="round"/>
<path d="M12.5 2.6L16.2 5.2L12.5 7.8Z" fill="url(#w)"/>''';

  // Appearance Brush (modeled directly on reference bottom-second brush icon)
  static const String _bodyAppearanceBrush = '''
<path d="M10.4 12.5H13.6L14.2 19.2C14.3 20.5 13.3 21.5 12.0 21.5C10.7 21.5 9.7 20.5 9.8 19.2L10.4 12.5Z" fill="url(#b)"/>
<circle cx="12.0" cy="19.2" r="0.9" fill="url(#w)"/>
<path d="M7.0 4.2H17.0V11.2C17.0 12.2 16.2 13.0 15.2 13.0H8.8C7.8 13.0 7.0 12.2 7.0 11.2V4.2Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M9.6 4.2V6.8M12.2 4.2V7.8M14.6 4.2V6.4" stroke="url(#w)" stroke-width="1.2" stroke-linecap="round"/>''';

  // Audio Quality / Ribbon Star Badge (modeled directly on reference top-second ribbon badge)
  static const String _bodyQualityBadge = '''
<path d="M8.6 13.0L8.2 20.8L12.0 18.4L15.8 20.8L15.4 13.0Z" fill="url(#b)"/>
<circle cx="12.0" cy="9.8" r="6.4" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M12.0 6.2L13.0 8.4L15.4 8.7L13.6 10.3L14.1 12.7L12.0 11.5L9.9 12.7L10.4 10.3L8.6 8.7L11.0 8.4Z" fill="url(#w)"/>''';

  // Cloud (two layered monochrome cloud shapes)
  static const String _bodyCloud = '''
<circle cx="14.5" cy="10.2" r="4.8" fill="url(#b)"/>
<path d="M6.8 18.0H17.6C19.5 18.0 21.0 16.5 21.0 14.6C21.0 12.8 19.6 11.4 17.8 11.2C17.2 8.4 14.8 6.4 11.9 6.4C8.6 6.4 6.0 9.0 5.9 12.2C4.2 12.6 3.0 14.1 3.0 15.8C3.0 17.0 4.6 18.0 6.8 18.0Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>''';

  // Shield
  static const String _bodyShield = '''
<path d="M13.6 3.4L20.0 6.0V12.0C20.0 16.2 17.2 19.6 13.6 21.0V3.4Z" fill="url(#b)"/>
<path d="M12.0 3.0L4.8 5.8V11.6C4.8 16.0 7.9 19.6 12.0 21.0C16.1 19.6 19.2 16.0 19.2 11.6V5.8L12.0 3.0Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M9.6 12.2L11.2 13.8L14.8 10.0" stroke="url(#w)" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Settings Gear / Puzzle Gear
  static const String _bodySettings = '''
<circle cx="12.0" cy="12.0" r="8.0" stroke="url(#b)" stroke-width="2.6" stroke-dasharray="3.2 2.4"/>
<circle cx="12.0" cy="12.0" r="6.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="12.0" cy="12.0" r="2.3" fill="url(#w)"/>''';

  // Headphones
  static const String _bodyHeadphones = '''
<path d="M5.4 13.5V11.8A6.6 6.6 0 0 1 18.6 11.8V13.5" stroke="url(#b)" stroke-width="2.4" stroke-linecap="round"/>
<rect x="3.5" y="12.0" width="4.5" height="7.2" rx="2.1" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<rect x="16.0" y="12.0" width="4.5" height="7.2" rx="2.1" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>''';

  // Account Person
  static const String _bodyAccount = '''
<circle cx="14.2" cy="8.2" r="3.6" fill="url(#b)"/>
<circle cx="11.2" cy="7.8" r="3.8" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M4.2 19.6C4.7 15.6 7.8 13.6 12.0 13.6C16.2 13.6 19.3 15.6 19.8 19.6H4.2Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>''';

  // Sound / Volume
  static const String _bodySound = '''
<path d="M4.0 9.6C4.0 8.6 4.8 7.8 5.8 7.8H8.4L13.4 4.5C14.4 3.8 15.8 4.5 15.8 5.8V18.2C15.8 19.5 14.4 20.2 13.4 19.5L8.4 16.2H5.8C4.8 16.2 4.0 15.4 4.0 14.4V9.6Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M18.2 8.8A4.8 4.8 0 0 1 18.2 15.2M20.4 6.4A8.2 8.2 0 0 1 20.4 17.6" stroke="url(#b)" stroke-width="2.0" stroke-linecap="round"/>''';

  static const String _bodyVolumeLow = '''
<path d="M4.4 9.6C4.4 8.6 5.2 7.8 6.2 7.8H8.8L13.6 4.6C14.6 3.9 16.0 4.6 16.0 5.9V18.1C16.0 19.4 14.6 20.1 13.6 19.4L8.8 16.2H6.2C5.2 16.2 4.4 15.4 4.4 14.4V9.6Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M18.6 9.6A4.2 4.2 0 0 1 18.6 14.4" stroke="url(#b)" stroke-width="2.1" stroke-linecap="round"/>''';

  static const String _bodyVolumeMute = '''
<path d="M4.0 9.6C4.0 8.6 4.8 7.8 5.8 7.8H8.2L13.0 4.6C14.0 3.9 15.4 4.6 15.4 5.9V18.1C15.4 19.4 14.0 20.1 13.0 19.4L8.2 16.2H5.8C4.8 16.2 4.0 15.4 4.0 14.4V9.6Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M17.4 9.4L21.0 14.6M21.0 9.4L17.4 14.6" stroke="url(#k)" stroke-width="2.2" stroke-linecap="round"/>''';

  // Timer & Video
  static const String _bodyTimer = '''
<circle cx="13.5" cy="12.5" r="7.2" fill="url(#b)"/>
<circle cx="11.2" cy="12.8" r="7.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M11.2 9.4V13.0L13.8 14.4" stroke="url(#w)" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyVideo = '''
<rect x="6.0" y="4.5" width="14.5" height="12.5" rx="3.2" fill="url(#b)"/>
<rect x="3.5" y="6.8" width="15.0" height="12.8" rx="3.4" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M9.4 10.6C9.4 10.05 10.0 9.75 10.45 10.05L13.6 12.15C14.0 12.42 14.0 13.0 13.6 13.27L10.45 15.37C10.0 15.67 9.4 15.35 9.4 14.8V10.6Z" fill="url(#w)"/>''';

  // Stats, Pulse, Vinyl, Lock, USB DAC, Device, Key, QR, Contrast, Genre Cards
  static const String _bodyAudioPulse = '''
<rect x="3.4" y="9.2" width="2.5" height="5.6" rx="1.25" fill="url(#b)"/>
<rect x="7.4" y="6.2" width="2.5" height="11.6" rx="1.25" fill="url(#f)" stroke="url(#e)" stroke-width="0.45"/>
<rect x="11.2" y="3.8" width="2.6" height="16.4" rx="1.3" fill="url(#b)"/>
<rect x="15.0" y="6.8" width="2.5" height="10.4" rx="1.25" fill="url(#f)" stroke="url(#e)" stroke-width="0.45"/>
<rect x="18.8" y="9.2" width="2.5" height="5.6" rx="1.25" fill="url(#b)"/>''';

  static const String _bodyVinylDisc = '''
<circle cx="14.0" cy="11.2" r="6.8" fill="url(#b)"/>
<circle cx="10.8" cy="12.4" r="7.4" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="10.8" cy="12.4" r="2.2" fill="url(#w)"/>''';

  static const String _bodyVinylLocked = '''
<circle cx="12.0" cy="12.0" r="7.6" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M5.5 5.5L18.5 18.5" stroke="url(#k)" stroke-width="2.1" stroke-linecap="round"/>''';

  static const String _bodyLock = '''
<path d="M8.0 10.2V7.8A4.0 4.0 0 0 1 16.0 7.8V10.2" stroke="url(#b)" stroke-width="2.4" stroke-linecap="round"/>
<rect x="5.2" y="10.0" width="13.6" height="10.4" rx="3.4" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="12.0" cy="15.2" r="1.4" fill="url(#w)"/>''';

  static const String _bodyUsbDac = '''
<rect x="8.2" y="4.8" width="11.2" height="11.2" rx="3.0" fill="url(#b)"/>
<rect x="5.0" y="7.5" width="11.4" height="11.4" rx="3.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M8.0 13.2H9.6L10.6 11.0L11.8 15.2L12.8 13.2H14.0" stroke="url(#w)" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyCoverSync = '''
<circle cx="12.0" cy="12.0" r="7.8" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="12.0" cy="12.0" r="2.6" fill="url(#b)"/>
<path d="M16.0 5.8L19.0 5.4L18.4 8.4" stroke="url(#k)" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyKey = '''
<circle cx="8.2" cy="12.0" r="4.8" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="8.2" cy="12.0" r="1.6" fill="url(#w)"/>
<path d="M13.0 12.0H20.4M17.2 12.0V15.4M20.2 12.0V14.6" stroke="url(#b)" stroke-width="2.3" stroke-linecap="round"/>''';

  static const String _bodyClipboard = '''
<rect x="5.2" y="5.4" width="13.6" height="15.0" rx="3.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<rect x="8.6" y="3.4" width="6.8" height="3.6" rx="1.6" fill="url(#b)"/>
<path d="M8.8 11.4H15.2M8.8 14.6H13.0" stroke="url(#w)" stroke-width="1.5" stroke-linecap="round"/>''';

  static const String _bodyContrast = '''
<circle cx="12.0" cy="12.0" r="8.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M12.0 3.8A8.2 8.2 0 0 1 12.0 20.2Z" fill="url(#b)"/>''';

  static const String _bodyDevice = '''
<rect x="6.5" y="3.5" width="11.0" height="17.0" rx="2.8" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<rect x="9.0" y="6.2" width="6.0" height="9.2" rx="1.2" fill="url(#b)"/>
<circle cx="12.0" cy="17.8" r="1.0" fill="url(#w)"/>''';

  static const String _bodyQr = '''
<rect x="4.0" y="4.0" width="6.8" height="6.8" rx="1.8" fill="url(#b)"/>
<rect x="13.2" y="4.0" width="6.8" height="6.8" rx="1.8" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<rect x="4.0" y="13.2" width="6.8" height="6.8" rx="1.8" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<rect x="13.8" y="13.8" width="5.8" height="5.8" rx="1.6" fill="url(#b)"/>''';

  static const String _bodyStats = '''
<rect x="4.4" y="11.4" width="3.8" height="8.6" rx="1.6" fill="url(#b)"/>
<rect x="10.1" y="5.0" width="3.8" height="15.0" rx="1.6" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<rect x="15.8" y="8.4" width="3.8" height="11.6" rx="1.6" fill="url(#b)"/>''';

  static const String _bodyGenreCards = '''
<rect x="3.8" y="3.8" width="7.6" height="10.2" rx="2.6" fill="url(#b)"/>
<rect x="12.6" y="3.8" width="7.6" height="6.0" rx="2.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.55"/>
<rect x="3.8" y="15.2" width="7.6" height="5.0" rx="2.0" fill="url(#f)" stroke="url(#e)" stroke-width="0.55"/>
<rect x="12.6" y="11.2" width="7.6" height="9.0" rx="2.6" fill="url(#b)"/>''';

  static const String _bodyReduceMotion = '''
<path d="M5.5 14.5C7.2 8.2 12.2 6.0 17.5 7.4" stroke="url(#b)" stroke-width="2.4" stroke-linecap="round"/>
<circle cx="15.8" cy="11.6" r="5.0" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="15.8" cy="11.6" r="1.7" fill="url(#w)"/>''';

  static const String _bodyNavigationMenu = '''
<rect x="4.5" y="4.2" width="15.0" height="10.8" rx="3.0" fill="url(#b)"/>
<rect x="4.0" y="13.2" width="16.0" height="5.8" rx="2.9" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="8.4" cy="16.1" r="1.0" fill="url(#w)"/>
<circle cx="12.0" cy="16.1" r="1.0" fill="url(#w)"/>
<circle cx="15.6" cy="16.1" r="1.0" fill="url(#w)"/>''';

  static const String _bodyAppFont = '''
<rect x="5.2" y="4.6" width="10.4" height="13.0" rx="3.0" fill="url(#b)"/>
<rect x="8.8" y="6.8" width="11.0" height="13.2" rx="3.2" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M11.6 16.4L14.2 9.8L16.8 16.4M12.4 14.4H16.0" stroke="url(#w)" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyUiIcons = '''
<rect x="4.2" y="4.2" width="7.0" height="7.0" rx="2.1" fill="url(#b)"/>
<circle cx="16.4" cy="7.7" r="3.6" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<path d="M7.7 13.0L11.2 16.5L7.7 20.0L4.2 16.5Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.6"/>
<rect x="13.0" y="13.0" width="7.0" height="7.0" rx="2.1" fill="url(#b)"/>''';

  static const String _bodyStorageDrives = '''
<rect x="4.2" y="4.5" width="15.6" height="6.6" rx="2.4" fill="url(#b)"/>
<rect x="4.2" y="12.6" width="15.6" height="6.8" rx="2.4" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<circle cx="7.8" cy="16.0" r="1.1" fill="url(#w)"/>''';

  // ---------------------------------------------------------------------------
  // Complete TyfsIconGlyph -> Frosted mapping
  // ---------------------------------------------------------------------------

  static const Map<TyfsIconGlyph, String> _kTyfsBodies =
      <TyfsIconGlyph, String>{
    TyfsIconGlyph.bentoHome: _bodyHome,
    TyfsIconGlyph.search: _bodySearch,
    TyfsIconGlyph.radioWave: _bodyRadioDisc,
    TyfsIconGlyph.slidersDeck: _bodySliders,
    TyfsIconGlyph.help: '''
<circle cx="12.0" cy="12.0" r="8.4" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M9.7 9.5C9.7 8.2 10.7 7.3 12.0 7.3C13.3 7.3 14.3 8.2 14.3 9.4C14.3 10.4 13.5 11.0 12.7 11.5C12.2 11.9 12.0 12.3 12.0 13.1" stroke="url(#w)" stroke-width="1.65" stroke-linecap="round"/>
<circle cx="12.0" cy="16.0" r="1.1" fill="url(#w)"/>''',
    TyfsIconGlyph.chevronLeft: '''
<path d="M14.8 5.6L8.4 12.0L14.8 18.4" stroke="url(#k)" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronRight: '''
<path d="M9.2 5.6L15.6 12.0L9.2 18.4" stroke="url(#k)" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronDown: '''
<path d="M5.6 9.2L12.0 15.6L18.4 9.2" stroke="url(#k)" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.arrowUpRight: '''
<path d="M6.8 17.2L17.2 6.8M9.8 6.8H17.2V14.2" stroke="url(#k)" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.heart: _bodyHeart,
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
<rect x="10.4" y="4.2" width="3.2" height="15.6" rx="1.6" fill="url(#b)"/>
<rect x="4.2" y="10.4" width="15.6" height="3.2" rx="1.6" fill="url(#f)" stroke="url(#e)" stroke-width="0.55"/>''',
    TyfsIconGlyph.queue: _bodyQueue,
    TyfsIconGlyph.lyrics: _bodyLyrics,
    TyfsIconGlyph.folderMusic: _bodyFolderMusic,
    TyfsIconGlyph.wifiOff: _bodyWifiOff,
    TyfsIconGlyph.refresh: _bodyReplay,
    TyfsIconGlyph.musicNote: _bodyMusicNote,
    TyfsIconGlyph.trash: '''
<rect x="5.4" y="5.8" width="13.2" height="2.6" rx="1.3" fill="url(#b)"/>
<path d="M7.0 8.8H17.0L16.2 18.8C16.1 19.8 15.2 20.5 14.2 20.5H9.8C8.8 20.5 7.9 19.8 7.8 18.8L7.0 8.8Z" fill="url(#f)" stroke="url(#e)" stroke-width="0.65"/>
<path d="M10.4 11.8V17.0M13.6 11.8V17.0" stroke="url(#w)" stroke-width="1.45" stroke-linecap="round"/>''',
    TyfsIconGlyph.repeat: _bodyRepeat,
    TyfsIconGlyph.repeatOne: _bodyRepeatOne,
    TyfsIconGlyph.copy: _bodyCopy,
    TyfsIconGlyph.close: '''
<path d="M6.2 6.2L17.8 17.8" stroke="url(#b)" stroke-width="2.5" stroke-linecap="round"/>
<path d="M17.8 6.2L6.2 17.8" stroke="url(#k)" stroke-width="2.5" stroke-linecap="round"/>''',
    TyfsIconGlyph.libraryStack: _bodyLibraryStack,
    TyfsIconGlyph.download: _bodyDownload,
    TyfsIconGlyph.checkCircle: _bodyCheckCircle,
    TyfsIconGlyph.share: _bodyShare,
  };

  // ---------------------------------------------------------------------------
  // Complete UI SVG Asset -> Frosted mapping
  // (Brand logos like Buy Me a Coffee, YouTube Music, SoundCloud, GCash, Maya,
  // Apple Lossless, and FX macro artwork are intentionally excluded.)
  // ---------------------------------------------------------------------------

  static const Map<String, String> _kAssetBodies = <String, String>{
    'assets/icons/tyfs_play.svg': _bodyPlay,
    'assets/icons/tyfs_pause.svg': _bodyPause,
    'assets/icons/tyfs_heart.svg': _bodyHeart,
    'assets/icons/tyfs_heart_filled.svg': _bodyHeartFilled,
    'assets/icons/nav_radio.svg': _bodyRadioDisc,
    'assets/icons/nav_library.svg': _bodyLibraryStack,
    'assets/icons/live_radio.svg': _bodyRadioDisc,
    'assets/icons/cover_sync.svg': _bodyCoverSync,
    'assets/icons/local_tracks.svg': _bodyMusicNote,
    'assets/icons/local_albums.svg': _bodyVinylDisc,
    'assets/icons/local_artists.svg': _bodyAccount,
    'assets/icons/local_folders.svg': _bodyFolderMusic,
    'assets/icons/lib_liked.svg': _bodyHeartFilled,
    'assets/icons/lib_downloads.svg': _bodyDownload,
    'assets/icons/lib_device.svg': _bodyFolderMusic,
    'assets/icons/lib_playlists.svg': _bodyQueue,
    'assets/icons/jigg_about.svg': _bodyQualityBadge,
    'assets/icons/jigg_access_code.svg': _bodyKey,
    'assets/icons/jigg_account_settings.svg': _bodyAccount,
    'assets/icons/jigg_appearance.svg': _bodyAppearanceBrush,
    'assets/icons/jigg_genre_cards.svg': _bodyGenreCards,
    'assets/icons/jigg_clipboard_paste.svg': _bodyClipboard,
    'assets/icons/jigg_cloud_storage.svg': _bodyCloud,
    'assets/icons/jigg_cloud_sync.svg': _bodyCloud,
    'assets/icons/jigg_contrast.svg': _bodyContrast,
    'assets/icons/jigg_device.svg': _bodyDevice,
    'assets/icons/jigg_headphones.svg': _bodyHeadphones,
    'assets/icons/jigg_heart.svg': _bodyHeartFilled,
    'assets/icons/jigg_lab.svg': _bodySliders,
    'assets/icons/jigg_moon.svg': _bodyMoon,
    'assets/icons/jigg_motion.svg': _bodyReduceMotion,
    'assets/icons/jigg_offline.svg': _bodyWifiOff,
    'assets/icons/jigg_qr_code.svg': _bodyQr,
    'assets/icons/jigg_quality.svg': _bodyQualityBadge,
    'assets/icons/jigg_radio.svg': _bodyRadioDisc,
    'assets/icons/jigg_replay.svg': _bodyReplay,
    'assets/icons/jigg_security_shield.svg': _bodyShield,
    'assets/icons/jigg_settings.svg': _bodySettings,
    'assets/icons/jigg_sound.svg': _bodySound,
    'assets/icons/jigg_stats.svg': _bodyStats,
    'assets/icons/jigg_stream.svg': _bodyAudioPulse,
    'assets/icons/jigg_sun.svg': _bodySun,
    'assets/icons/jigg_timer.svg': _bodyTimer,
    'assets/icons/jigg_vault.svg': _bodyFolderMusic,
    'assets/icons/jigg_video.svg': _bodyVideo,
    'assets/icons/settings_player_appearance.svg': _bodyAppearanceBrush,
    'assets/icons/settings_navigation_menu.svg': _bodyNavigationMenu,
    'assets/icons/settings_color_scheme.svg': _bodyContrast,
    'assets/icons/settings_app_font.svg': _bodyAppFont,
    'assets/icons/settings_ui_icons.svg': _bodyUiIcons,
    'assets/icons/settings_audio_quality.svg': _bodyAudioPulse,
    'assets/icons/settings_playback.svg': _bodyRepeat,
    'assets/icons/settings_sounds_motion.svg': _bodySound,
    'assets/icons/settings_storage.svg': _bodyStorageDrives,
  };

  // ---------------------------------------------------------------------------
  // Complete VinylPlayerGlyph -> Frosted mapping
  // ---------------------------------------------------------------------------

  static const Map<VinylPlayerGlyph, String> _kVinylBodies =
      <VinylPlayerGlyph, String>{
    VinylPlayerGlyph.appearance: _bodyAppearanceBrush,
    VinylPlayerGlyph.moreVert: _bodyMoreVertical,
    VinylPlayerGlyph.moreHoriz: _bodyMoreHorizontal,
    VinylPlayerGlyph.spinActive: _bodyVinylDisc,
    VinylPlayerGlyph.spinLocked: _bodyVinylLocked,
    VinylPlayerGlyph.heartOutline: _bodyHeart,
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
    VinylPlayerGlyph.soundFx: _bodySliders,
    VinylPlayerGlyph.queue: _bodyQueue,
    VinylPlayerGlyph.audioPulse: _bodyAudioPulse,
    VinylPlayerGlyph.volume: _bodySound,
    VinylPlayerGlyph.volumeLow: _bodyVolumeLow,
    VinylPlayerGlyph.volumeMute: _bodyVolumeMute,
    VinylPlayerGlyph.lock: _bodyLock,
    VinylPlayerGlyph.usbDac: _bodyUsbDac,
    VinylPlayerGlyph.streams: _bodyAudioPulse,
    VinylPlayerGlyph.bitPerfect: _bodyQualityBadge,
  };
}
