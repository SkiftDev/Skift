import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import '../../features/player/widgets/vinyl_player_svg_icons.dart';
import 'lumino_icons.dart';
import 'tyfs_icons.dart';

/// Pure-body iridescent spectral neon ribbon & kinetic loop icon family ("Prism")
/// inspired by continuous multi-hue neon strokes, folded spectral ribbon fans,
/// orbital sparks, and luminous light-trail silhouettes. Zero icon boxes.
class PrismIcons {
  const PrismIcons._();

  static const String _darkDefs = '''
<defs>
  <linearGradient id="r1" x1="4%" y1="10%" x2="96%" y2="90%">
    <stop offset="0%" stop-color="#6A5BFF"/>
    <stop offset="28%" stop-color="#28E2FF"/>
    <stop offset="56%" stop-color="#9EFF47"/>
    <stop offset="78%" stop-color="#FFE64D"/>
    <stop offset="100%" stop-color="#FF6699"/>
  </linearGradient>
  <linearGradient id="r2" x1="94%" y1="8%" x2="6%" y2="92%">
    <stop offset="0%" stop-color="#FF6394"/>
    <stop offset="28%" stop-color="#FFB84D"/>
    <stop offset="55%" stop-color="#6DFF7C"/>
    <stop offset="78%" stop-color="#2AE4FF"/>
    <stop offset="100%" stop-color="#7A52FF"/>
  </linearGradient>
  <linearGradient id="r3" x1="12%" y1="92%" x2="88%" y2="8%">
    <stop offset="0%" stop-color="#7B4DFF"/>
    <stop offset="32%" stop-color="#38B6FF"/>
    <stop offset="64%" stop-color="#E4FF54"/>
    <stop offset="100%" stop-color="#FF78B4"/>
  </linearGradient>
  <linearGradient id="r4" x1="50%" y1="0%" x2="50%" y2="100%">
    <stop offset="0%" stop-color="#30E8FF"/>
    <stop offset="38%" stop-color="#A6FF4D"/>
    <stop offset="70%" stop-color="#FFD84D"/>
    <stop offset="100%" stop-color="#FF5C93"/>
  </linearGradient>
</defs>''';

  static const String _lightDefs = '''
<defs>
  <linearGradient id="r1" x1="4%" y1="10%" x2="96%" y2="90%">
    <stop offset="0%" stop-color="#533DF0"/>
    <stop offset="28%" stop-color="#08A6D6"/>
    <stop offset="56%" stop-color="#3FB818"/>
    <stop offset="78%" stop-color="#E89E0C"/>
    <stop offset="100%" stop-color="#E63976"/>
  </linearGradient>
  <linearGradient id="r2" x1="94%" y1="8%" x2="6%" y2="92%">
    <stop offset="0%" stop-color="#E63976"/>
    <stop offset="28%" stop-color="#E88412"/>
    <stop offset="55%" stop-color="#28B54A"/>
    <stop offset="78%" stop-color="#08A4D9"/>
    <stop offset="100%" stop-color="#6038EB"/>
  </linearGradient>
  <linearGradient id="r3" x1="12%" y1="92%" x2="88%" y2="8%">
    <stop offset="0%" stop-color="#6034E8"/>
    <stop offset="32%" stop-color="#148BE0"/>
    <stop offset="64%" stop-color="#87B80B"/>
    <stop offset="100%" stop-color="#DF3D82"/>
  </linearGradient>
  <linearGradient id="r4" x1="50%" y1="0%" x2="50%" y2="100%">
    <stop offset="0%" stop-color="#0BA5D6"/>
    <stop offset="38%" stop-color="#4AB818"/>
    <stop offset="70%" stop-color="#E0940A"/>
    <stop offset="100%" stop-color="#E03270"/>
  </linearGradient>
</defs>''';

  static String _wrap(String body, {required bool lightSurface}) {
    final defs = lightSurface ? _lightDefs : _darkDefs;
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">$defs$body</svg>';
  }

  /// Builds a Prism SVG widget for a [TyfsIconGlyph].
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

  /// Builds a Prism SVG widget for a registered UI SVG asset path, or returns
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

  /// Builds a Prism SVG widget for a [VinylPlayerGlyph].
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

  /// Returns true if [assetPath] has a Prism icon variant.
  static bool supportsAsset(String assetPath) =>
      _kAssetBodies.containsKey(assetPath);

  /// Exposes raw Prism SVG markup for a [TyfsIconGlyph].
  static String markupForTyfsGlyph(
    TyfsIconGlyph glyph, {
    bool lightSurface = false,
  }) =>
      _wrap(_kTyfsBodies[glyph]!, lightSurface: lightSurface);

  /// Exposes raw Prism SVG markup for a UI asset path, or null if unsupported.
  static String? markupForAsset(
    String assetPath, {
    bool lightSurface = false,
  }) {
    final body = _kAssetBodies[assetPath];
    if (body == null) return null;
    return _wrap(body, lightSurface: lightSurface);
  }

  /// Exposes raw Prism SVG markup for a [VinylPlayerGlyph].
  static String markupForVinylGlyph(
    VinylPlayerGlyph glyph, {
    bool lightSurface = false,
  }) =>
      _wrap(_kVinylBodies[glyph]!, lightSurface: lightSurface);

  // ---------------------------------------------------------------------------
  // Canonical iridescent spectral ribbon & kinetic loop primitives (zero boxes)
  // ---------------------------------------------------------------------------

  // Continuous 4-petal spectral knot echoing the reference clover-loop icons
  static const String _bodyBentoHome = '''
<path d="M12 12C12 7.4 10.6 3.6 7.8 3.6C5.2 3.6 3.6 5.4 3.6 7.8C3.6 10.6 7.4 12 12 12Z" stroke="url(#r1)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M12 12C16.6 12 20.4 10.6 20.4 7.8C20.4 5.2 18.6 3.6 16.2 3.6C13.4 3.6 12 7.4 12 12Z" stroke="url(#r2)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M12 12C12 16.6 13.4 20.4 16.2 20.4C18.8 20.4 20.4 18.6 20.4 16.2C20.4 13.4 16.6 12 12 12Z" stroke="url(#r3)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M12 12C7.4 12 3.6 13.4 3.6 16.2C3.6 18.8 5.4 20.4 7.8 20.4C10.6 20.4 12 16.6 12 12Z" stroke="url(#r4)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="12" cy="12" r="1.45" fill="url(#r1)"/>''';

  // Rising diagonal spectral ribbon bars echoing the reference ascending strokes
  static const String _bodyLibraryStack = '''
<path d="M4.2 19.2L7.4 13.2" stroke="url(#r3)" stroke-width="2.7" stroke-linecap="round"/>
<path d="M8.6 19.2L12.6 9.8" stroke="url(#r1)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M13.2 19.2L17.8 6.4" stroke="url(#r2)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M17.8 19.2L20.4 11.4" stroke="url(#r4)" stroke-width="2.6" stroke-linecap="round"/>
<circle cx="18.6" cy="4.4" r="1.1" fill="url(#r1)"/>''';

  // Orbital spectral burst ring echoing row 1 of the reference
  static const String _bodyRadioWave = '''
<circle cx="12" cy="12" r="5.6" stroke="url(#r1)" stroke-width="2.3" stroke-dasharray="18 4"/>
<path d="M9.4 12C9.4 10.6 10.6 9.4 12 9.4C13.4 9.4 14.6 10.6 14.6 12C14.6 13.4 13.4 14.6 12 14.6" stroke="url(#r2)" stroke-width="2.1" stroke-linecap="round"/>
<circle cx="12" cy="3.2" r="1.35" fill="url(#r1)"/>
<circle cx="19.6" cy="7.6" r="1.25" fill="url(#r2)"/>
<circle cx="19.6" cy="16.4" r="1.25" fill="url(#r3)"/>
<circle cx="12" cy="20.8" r="1.35" fill="url(#r4)"/>
<circle cx="4.4" cy="16.4" r="1.25" fill="url(#r1)"/>
<circle cx="4.4" cy="7.6" r="1.25" fill="url(#r2)"/>''';

  // Kinetic spectral waveform equalizer echoing row 6 center of the reference
  static const String _bodySlidersDeck = '''
<path d="M3.2 12.6C4.4 9.2 5.6 9.2 6.8 14.6C8.0 19.4 9.2 5.0 10.6 5.0C12.0 5.0 12.8 19.2 14.2 19.2C15.6 19.2 16.4 8.2 17.8 8.2C19.0 8.2 19.8 13.2 21.0 12.0" stroke="url(#r1)" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="10.6" cy="4.8" r="1.3" fill="url(#r4)"/>
<circle cx="14.2" cy="19.4" r="1.3" fill="url(#r2)"/>''';

  // Interlocking spectral lens swirl
  static const String _bodySearch = '''
<circle cx="10.4" cy="10.4" r="6.4" stroke="url(#r1)" stroke-width="2.4"/>
<path d="M7.6 10.4C7.6 8.8 8.8 7.6 10.4 7.6" stroke="url(#r2)" stroke-width="1.9" stroke-linecap="round"/>
<path d="M15.2 15.2L20.4 20.4" stroke="url(#r3)" stroke-width="2.8" stroke-linecap="round"/>
<circle cx="18.6" cy="5.6" r="1.15" fill="url(#r4)"/>''';

  // Continuous neon heart ribbon echoing row 5 right of the reference
  static const String _bodyHeartFilled = '''
<path d="M12 19.6C7.8 16.5 4.0 13.4 4.0 9.1C4.0 6.2 6.3 4.2 9.0 4.2C10.5 4.2 11.4 4.9 12.0 6.1C12.6 4.9 13.5 4.2 15.0 4.2C17.7 4.2 20.0 6.2 20.0 9.1C20.0 13.4 16.2 16.5 12 19.6Z" fill="url(#r1)" fill-opacity="0.26" stroke="url(#r1)" stroke-width="2.4" stroke-linejoin="round"/>
<path d="M8.4 9.2C8.4 7.8 9.6 7.4 12.0 9.6C14.4 7.4 15.6 7.8 15.6 9.2C15.6 11.2 13.8 12.8 12.0 14.2C10.2 12.8 8.4 11.2 8.4 9.2Z" fill="url(#r2)"/>''';

  static const String _bodyHeartOutline = '''
<path d="M12 19.4C7.8 16.4 4.0 13.3 4.0 9.2C4.0 6.4 6.2 4.4 8.9 4.4C10.4 4.4 11.4 5.2 12.0 6.4C12.6 5.2 13.6 4.4 15.1 4.4C17.8 4.4 20.0 6.4 20.0 9.2C20.0 13.3 16.2 16.4 12 19.4Z" stroke="url(#r1)" stroke-width="2.35" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="8.4" cy="7.6" r="1.0" fill="url(#r4)"/>''';

  // Folded spectral light-cone / play ribbon echoing row 3 right of the reference
  static const String _bodyPlay = '''
<path d="M6.4 5.0L19.6 12.0L6.4 19.0V5.0Z" fill="url(#r1)" fill-opacity="0.24" stroke="url(#r1)" stroke-width="2.4" stroke-linejoin="round"/>
<path d="M6.4 12.0H19.6" stroke="url(#r2)" stroke-width="2.0" stroke-linecap="round"/>
<path d="M9.6 8.2L15.6 12.0L9.6 15.8" stroke="url(#r3)" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyPause = '''
<path d="M7.2 4.4V19.6" stroke="url(#r1)" stroke-width="3.6" stroke-linecap="round"/>
<path d="M16.8 4.4V19.6" stroke="url(#r2)" stroke-width="3.6" stroke-linecap="round"/>
<circle cx="7.2" cy="4.4" r="1.0" fill="#FFFFFF" fill-opacity="0.8"/>
<circle cx="16.8" cy="19.6" r="1.0" fill="#FFFFFF" fill-opacity="0.8"/>''';

  static const String _bodySkipNext = '''
<path d="M4.8 5.6L14.2 12.0L4.8 18.4V5.6Z" fill="url(#r1)" fill-opacity="0.24" stroke="url(#r1)" stroke-width="2.3" stroke-linejoin="round"/>
<path d="M18.4 5.0V19.0" stroke="url(#r2)" stroke-width="3.0" stroke-linecap="round"/>''';

  static const String _bodySkipPrevious = '''
<path d="M5.6 5.0V19.0" stroke="url(#r2)" stroke-width="3.0" stroke-linecap="round"/>
<path d="M19.2 5.6L9.8 12.0L19.2 18.4V5.6Z" fill="url(#r1)" fill-opacity="0.24" stroke="url(#r1)" stroke-width="2.3" stroke-linejoin="round"/>''';

  // Continuous double-ribbon loop bubble echoing row 4 of the reference
  static const String _bodyLyrics = '''
<path d="M4.4 14.8C3.2 12.0 4.4 7.8 8.0 6.2C11.4 4.8 15.0 6.8 13.8 10.6C12.8 13.8 8.6 13.8 9.2 10.4C9.8 6.8 14.8 5.0 18.2 7.2C21.2 9.2 21.0 14.2 17.6 16.4C14.8 18.2 11.2 17.4 8.6 16.6L4.2 18.8L4.4 14.8Z" stroke="url(#r1)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="16.8" cy="11.2" r="1.25" fill="url(#r4)"/>''';

  static const String _bodyMoreVertical = '''
<circle cx="12" cy="5.2" r="2.2" stroke="url(#r1)" stroke-width="2.1"/>
<circle cx="12" cy="12.0" r="2.3" fill="url(#r2)"/>
<circle cx="12" cy="18.8" r="2.2" stroke="url(#r3)" stroke-width="2.1"/>''';

  static const String _bodyMoreHorizontal = '''
<circle cx="5.2" cy="12" r="2.2" stroke="url(#r1)" stroke-width="2.1"/>
<circle cx="12.0" cy="12" r="2.3" fill="url(#r2)"/>
<circle cx="18.8" cy="12" r="2.2" stroke="url(#r3)" stroke-width="2.1"/>''';

  // Continuous 6-petal iridescent flower loop echoing row 4 col 2 of the reference
  static const String _bodyAppearance = '''
<circle cx="12.0" cy="7.2" r="3.4" stroke="url(#r1)" stroke-width="1.9"/>
<circle cx="16.2" cy="9.6" r="3.4" stroke="url(#r2)" stroke-width="1.9"/>
<circle cx="16.2" cy="14.4" r="3.4" stroke="url(#r3)" stroke-width="1.9"/>
<circle cx="12.0" cy="16.8" r="3.4" stroke="url(#r4)" stroke-width="1.9"/>
<circle cx="7.8" cy="14.4" r="3.4" stroke="url(#r1)" stroke-width="1.9"/>
<circle cx="7.8" cy="9.6" r="3.4" stroke="url(#r2)" stroke-width="1.9"/>''';

  // Glowing 4-point spectral prism star echoing row 7 col 5 of the reference
  static const String _bodyDiamond = '''
<path d="M12.0 2.6C12.8 8.2 15.8 11.2 21.4 12.0C15.8 12.8 12.8 15.8 12.0 21.4C11.2 15.8 8.2 12.8 2.6 12.0C8.2 11.2 11.2 8.2 12.0 2.6Z" fill="url(#r1)" fill-opacity="0.22" stroke="url(#r1)" stroke-width="2.1" stroke-linejoin="round"/>
<circle cx="18.4" cy="5.6" r="1.2" fill="url(#r4)"/>
<circle cx="5.6" cy="18.4" r="1.0" fill="url(#r2)"/>''';

  // Kinetic ribbon slash / zigzag echoing row 5 col 1 of the reference
  static const String _bodyMotion = '''
<path d="M11.6 3.2L15.8 8.2L9.4 12.4L16.4 15.6L9.0 20.8" stroke="url(#r1)" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="8.2" cy="5.4" r="1.25" fill="url(#r2)"/>
<circle cx="17.6" cy="19.0" r="1.25" fill="url(#r4)"/>''';

  // Iridescent ribbon swirl moon
  static const String _bodyMoon = '''
<path d="M15.4 3.4C11.2 3.8 8.0 7.3 8.0 11.6C8.0 16.0 11.6 19.6 16.0 19.6C17.4 19.6 18.8 19.2 19.9 18.5C18.3 20.3 15.9 21.4 13.2 21.4C8.2 21.4 4.2 17.4 4.2 12.4C4.2 7.4 8.2 3.4 13.2 3.4C14.0 3.4 14.7 3.3 15.4 3.4Z" fill="url(#r3)" fill-opacity="0.22" stroke="url(#r3)" stroke-width="2.2" stroke-linejoin="round"/>
<circle cx="17.8" cy="6.8" r="1.35" fill="url(#r1)"/>''';

  // Radial spectral sun fan echoing row 1 col 6 of the reference
  static const String _bodySun = '''
<circle cx="12" cy="12" r="4.4" stroke="url(#r1)" stroke-width="2.3"/>
<path d="M12 2.8V5.2M12 18.8V21.2M2.8 12H5.2M18.8 12H21.2M5.5 5.5L7.2 7.2M16.8 16.8L18.5 18.5M18.5 5.5L16.8 7.2M7.2 16.8L5.5 18.5" stroke="url(#r2)" stroke-width="2.2" stroke-linecap="round"/>''';

  static const String _bodyDownload = '''
<path d="M12.0 3.8V15.4M7.4 11.0L12.0 15.6L16.6 11.0" stroke="url(#r1)" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M4.6 17.6C4.6 19.0 5.8 20.0 7.2 20.0H16.8C18.2 20.0 19.4 19.0 19.4 17.6" stroke="url(#r2)" stroke-width="2.4" stroke-linecap="round"/>''';

  static const String _bodyCheckCircle = '''
<circle cx="12" cy="12" r="8.6" stroke="url(#r1)" stroke-width="2.3"/>
<path d="M8.2 12.2L10.8 14.8L16.2 9.2" stroke="url(#r2)" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Kinetic radiating branch arrows echoing row 9 col 1 of the reference
  static const String _bodyShare = '''
<path d="M16.8 6.2L7.2 12.0L16.8 17.8" stroke="url(#r1)" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="17.6" cy="5.8" r="2.6" fill="url(#r2)"/>
<circle cx="6.4" cy="12.0" r="2.7" stroke="url(#r1)" stroke-width="2.2"/>
<circle cx="17.6" cy="18.2" r="2.6" fill="url(#r3)"/>''';

  static const String _bodyFolderMusic = '''
<path d="M3.6 7.4C3.6 5.9 4.8 4.8 6.2 4.8H9.6L11.6 6.8H17.8C19.2 6.8 20.4 7.9 20.4 9.4V16.8C20.4 18.2 19.2 19.4 17.8 19.4H6.2C4.8 19.4 3.6 18.2 3.6 16.8V7.4Z" stroke="url(#r1)" stroke-width="2.2" stroke-linejoin="round"/>
<path d="M10.4 15.2V10.8L14.8 9.8V14.0" stroke="url(#r2)" stroke-width="2.0" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="9.2" cy="15.4" r="1.4" fill="url(#r3)"/>
<circle cx="13.6" cy="14.4" r="1.4" fill="url(#r4)"/>''';

  static const String _bodyMusicNote = '''
<path d="M9.6 16.4V6.0L19.0 3.8V14.0" stroke="url(#r1)" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>
<ellipse cx="7.4" cy="16.8" rx="3.0" ry="2.3" stroke="url(#r2)" stroke-width="2.2"/>
<ellipse cx="16.8" cy="14.6" rx="2.9" ry="2.2" fill="url(#r3)"/>''';

  static const String _bodyQueue = '''
<path d="M4.0 6.2H20.0" stroke="url(#r1)" stroke-width="2.6" stroke-linecap="round"/>
<path d="M4.0 11.8H14.2" stroke="url(#r2)" stroke-width="2.6" stroke-linecap="round"/>
<path d="M4.0 17.4H11.6" stroke="url(#r3)" stroke-width="2.6" stroke-linecap="round"/>
<path d="M16.2 12.8L20.6 15.6L16.2 18.4V12.8Z" fill="url(#r4)"/>''';

  // Intertwined continuous spectral crossover echoing row 3 col 3 of the reference
  static const String _bodyShuffle = '''
<path d="M4.0 7.4C7.6 7.4 9.6 10.2 12.0 12.0C14.4 13.8 16.4 16.6 19.6 16.6" stroke="url(#r1)" stroke-width="2.4" stroke-linecap="round"/>
<path d="M4.0 16.6C7.6 16.6 9.6 13.8 12.0 12.0C14.4 10.2 16.4 7.4 19.6 7.4" stroke="url(#r2)" stroke-width="2.4" stroke-linecap="round"/>
<path d="M17.0 4.8L20.2 7.4L17.0 10.0" stroke="url(#r2)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M17.0 14.0L20.2 16.6L17.0 19.2" stroke="url(#r1)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyRepeat = '''
<path d="M18.2 7.0H8.0C5.4 7.0 3.6 9.0 3.6 11.4C3.6 12.6 4.0 13.6 4.8 14.4" stroke="url(#r1)" stroke-width="2.4" stroke-linecap="round"/>
<path d="M5.8 17.0H16.0C18.6 17.0 20.4 15.0 20.4 12.6C20.4 11.4 20.0 10.4 19.2 9.6" stroke="url(#r2)" stroke-width="2.4" stroke-linecap="round"/>
<path d="M16.0 4.4L19.4 7.0L16.0 9.6" stroke="url(#r1)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M8.0 14.4L4.6 17.0L8.0 19.6" stroke="url(#r2)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyRepeatOne = '''
<path d="M18.2 7.0H8.0C5.4 7.0 3.6 9.0 3.6 11.4" stroke="url(#r1)" stroke-width="2.3" stroke-linecap="round"/>
<path d="M5.8 17.0H16.0C18.6 17.0 20.4 15.0 20.4 12.6" stroke="url(#r2)" stroke-width="2.3" stroke-linecap="round"/>
<path d="M16.0 4.6L19.2 7.0L16.0 9.4" stroke="url(#r1)" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M8.0 14.6L4.8 17.0L8.0 19.4" stroke="url(#r2)" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M11.3 10.4L12.4 9.6V14.4" stroke="url(#r4)" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyCast = '''
<path d="M4.2 8.2V6.6C4.2 5.4 5.2 4.4 6.4 4.4H17.6C18.8 4.4 19.8 5.4 19.8 6.6V16.6C19.8 17.8 18.8 18.8 17.6 18.8H14.8" stroke="url(#r1)" stroke-width="2.3" stroke-linecap="round"/>
<circle cx="5.2" cy="18.8" r="1.5" fill="url(#r4)"/>
<path d="M4.6 14.6C7.2 14.8 9.2 16.8 9.4 19.4" stroke="url(#r2)" stroke-width="2.2" stroke-linecap="round"/>
<path d="M4.6 11.0C9.2 11.3 12.7 14.8 13.0 19.4" stroke="url(#r3)" stroke-width="2.2" stroke-linecap="round"/>''';

  // Orbital cog-flower echoing row 1 col 2 & row 2 col 5 of the reference
  static const String _bodySettings = '''
<circle cx="12" cy="12" r="3.4" stroke="url(#r2)" stroke-width="2.2"/>
<path d="M12 3.2L13.6 5.4L16.4 4.8L16.8 7.6L19.4 8.8L18.4 11.6L19.8 14.2L17.2 15.6L16.8 18.4L14.0 18.2L12.0 20.6L10.0 18.2L7.2 18.4L6.8 15.6L4.2 14.2L5.6 11.6L4.6 8.8L7.2 7.6L7.6 4.8L10.4 5.4L12 3.2Z" stroke="url(#r1)" stroke-width="2.0" stroke-linejoin="round"/>''';

  static const String _bodySound = '''
<path d="M4.4 9.6H8.2L14.0 4.8V19.2L8.2 14.4H4.4V9.6Z" fill="url(#r1)" fill-opacity="0.22" stroke="url(#r1)" stroke-width="2.2" stroke-linejoin="round"/>
<path d="M17.2 9.0C18.6 10.6 18.6 13.4 17.2 15.0" stroke="url(#r2)" stroke-width="2.2" stroke-linecap="round"/>
<path d="M19.6 6.8C21.8 9.6 21.8 14.4 19.6 17.2" stroke="url(#r4)" stroke-width="2.1" stroke-linecap="round"/>''';

  static const String _bodyHeadphones = '''
<path d="M4.4 13.6C4.4 8.8 7.8 4.8 12.0 4.8C16.2 4.8 19.6 8.8 19.6 13.6" stroke="url(#r1)" stroke-width="2.5" stroke-linecap="round"/>
<rect x="3.2" y="12.0" width="4.0" height="7.4" rx="2.0" fill="url(#r2)" fill-opacity="0.26" stroke="url(#r2)" stroke-width="2.0"/>
<rect x="16.8" y="12.0" width="4.0" height="7.4" rx="2.0" fill="url(#r3)" fill-opacity="0.26" stroke="url(#r3)" stroke-width="2.0"/>''';

  static const String _bodyCloud = '''
<path d="M7.0 18.2H17.2C19.4 18.2 21.2 16.4 21.2 14.2C21.2 12.2 19.8 10.5 17.8 10.2C17.1 7.2 14.5 5.2 11.4 5.2C8.0 5.2 5.3 7.7 5.0 11.0C3.6 11.6 2.8 12.9 2.8 14.5C2.8 16.6 4.6 18.2 7.0 18.2Z" fill="url(#r1)" fill-opacity="0.18" stroke="url(#r1)" stroke-width="2.2" stroke-linejoin="round"/>''';

  static const String _bodyShield = '''
<path d="M12.0 2.8L19.6 5.8V11.6C19.6 16.0 16.2 19.4 12.0 21.0C7.8 19.4 4.4 16.0 4.4 11.6V5.8L12.0 2.8Z" fill="url(#r1)" fill-opacity="0.18" stroke="url(#r1)" stroke-width="2.2" stroke-linejoin="round"/>
<path d="M8.8 11.8L11.0 14.0L15.4 9.4" stroke="url(#r4)" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Kinetic spectral mountain/chart wave echoing row 4 right & row 8 col 1 of the reference
  static const String _bodyStats = '''
<path d="M3.6 18.6L8.2 11.8L12.0 15.8L16.4 7.8L20.4 18.6" stroke="url(#r1)" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="8.2" cy="7.8" r="1.45" fill="url(#r2)"/>
<circle cx="16.4" cy="4.8" r="1.45" fill="url(#r4)"/>''';

  static const String _bodyTimer = '''
<path d="M9.4 3.0H14.6" stroke="url(#r2)" stroke-width="2.4" stroke-linecap="round"/>
<circle cx="12" cy="13.4" r="7.4" stroke="url(#r1)" stroke-width="2.3"/>
<path d="M12 9.4V13.4L15.0 15.0" stroke="url(#r4)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyReplay = '''
<path d="M18.6 12.4C18.6 16.0 15.6 19.0 12.0 19.0C8.4 19.0 5.4 16.0 5.4 12.4C5.4 8.8 8.4 5.8 12.0 5.8C14.0 5.8 15.8 6.6 17.0 8.0" stroke="url(#r1)" stroke-width="2.4" stroke-linecap="round"/>
<path d="M16.8 4.4L17.8 8.6L13.6 8.6" stroke="url(#r2)" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="12.0" cy="12.4" r="1.5" fill="url(#r4)"/>''';

  static const String _bodyDevice = '''
<rect x="6.0" y="2.8" width="12.0" height="18.4" rx="3.4" stroke="url(#r1)" stroke-width="2.2"/>
<path d="M9.6 17.8H14.4" stroke="url(#r2)" stroke-width="2.2" stroke-linecap="round"/>
<circle cx="12.0" cy="6.2" r="1.1" fill="url(#r4)"/>''';

  static const String _bodyVideo = '''
<rect x="3.0" y="5.0" width="18.0" height="14.0" rx="4.0" stroke="url(#r1)" stroke-width="2.2"/>
<path d="M10.2 9.0L15.6 12.0L10.2 15.0V9.0Z" fill="url(#r2)"/>''';

  static const String _bodyOffline = '''
<path d="M4.2 9.2C8.4 5.6 15.6 5.6 19.8 9.2" stroke="url(#r1)" stroke-width="2.3" stroke-linecap="round"/>
<path d="M7.4 12.8C9.8 10.6 14.2 10.6 16.6 12.8" stroke="url(#r2)" stroke-width="2.3" stroke-linecap="round"/>
<circle cx="12.0" cy="16.8" r="1.8" fill="url(#r4)"/>
<path d="M4.8 4.8L19.2 19.2" stroke="url(#r3)" stroke-width="2.4" stroke-linecap="round"/>''';

  static const String _bodyLock = '''
<path d="M8.4 10.6V7.6C8.4 5.5 10.0 3.8 12.0 3.8C14.0 3.8 15.6 5.5 15.6 7.6V10.6" stroke="url(#r2)" stroke-width="2.3" stroke-linecap="round"/>
<rect x="5.2" y="10.2" width="13.6" height="10.2" rx="3.2" fill="url(#r1)" fill-opacity="0.18" stroke="url(#r1)" stroke-width="2.2"/>
<circle cx="12.0" cy="15.0" r="1.5" fill="url(#r4)"/>''';

  static const String _bodyContrast = '''
<circle cx="12" cy="12" r="8.4" stroke="url(#r1)" stroke-width="2.3"/>
<path d="M12 3.6A8.4 8.4 0 0 1 12 20.4V3.6Z" fill="url(#r2)" fill-opacity="0.48"/>''';

  static const String _bodyAccount = '''
<circle cx="12.0" cy="7.8" r="3.8" stroke="url(#r1)" stroke-width="2.3"/>
<path d="M4.8 19.8C5.4 15.8 8.4 13.8 12.0 13.8C15.6 13.8 18.6 15.8 19.2 19.8" stroke="url(#r2)" stroke-width="2.4" stroke-linecap="round"/>''';

  // Connected diagonal spectral squares echoing row 7 col 1 of the reference
  static const String _bodyQr = '''
<rect x="3.6" y="3.6" width="6.8" height="6.8" rx="1.8" stroke="url(#r1)" stroke-width="2.0"/>
<rect x="13.6" y="3.6" width="6.8" height="6.8" rx="1.8" stroke="url(#r2)" stroke-width="2.0"/>
<rect x="3.6" y="13.6" width="6.8" height="6.8" rx="1.8" stroke="url(#r3)" stroke-width="2.0"/>
<circle cx="7.0" cy="7.0" r="1.2" fill="url(#r1)"/>
<circle cx="17.0" cy="7.0" r="1.2" fill="url(#r2)"/>
<circle cx="7.0" cy="17.0" r="1.2" fill="url(#r3)"/>
<circle cx="15.2" cy="15.2" r="1.4" fill="url(#r4)"/>
<circle cx="18.8" cy="18.8" r="1.4" fill="url(#r1)"/>''';

  static const String _bodyKey = '''
<circle cx="8.2" cy="12.0" r="4.4" stroke="url(#r1)" stroke-width="2.3"/>
<path d="M12.6 12.0H20.4M17.2 12.0V15.4M20.0 12.0V14.6" stroke="url(#r2)" stroke-width="2.4" stroke-linecap="round"/>
<circle cx="8.2" cy="12.0" r="1.3" fill="url(#r4)"/>''';

  static const String _bodyClipboard = '''
<rect x="5.2" y="5.4" width="13.6" height="15.4" rx="3.2" stroke="url(#r1)" stroke-width="2.2"/>
<rect x="8.6" y="3.0" width="6.8" height="3.6" rx="1.6" fill="url(#r2)"/>
<path d="M8.6 11.4H15.4M8.6 15.2H13.4" stroke="url(#r3)" stroke-width="2.1" stroke-linecap="round"/>''';

  // Swirled rainbow vinyl spiral echoing row 1 col 3 of the reference
  static const String _bodyVinylDisc = '''
<circle cx="12" cy="12" r="8.6" stroke="url(#r1)" stroke-width="2.3" stroke-dasharray="36 8"/>
<circle cx="12" cy="12" r="4.6" stroke="url(#r2)" stroke-width="2.0"/>
<circle cx="12" cy="12" r="1.6" fill="url(#r4)"/>''';

  static const String _bodyVinylLocked = '''
<circle cx="12" cy="12" r="8.2" stroke="url(#r1)" stroke-width="2.1" stroke-dasharray="5 4"/>
<circle cx="12" cy="12" r="2.8" stroke="url(#r2)" stroke-width="2.0"/>
<path d="M5.4 5.4L18.6 18.6" stroke="url(#r3)" stroke-width="2.4" stroke-linecap="round"/>''';

  static const String _bodyRewind10 = '''
<path d="M12.0 6.6L4.4 12.0L12.0 17.4V6.6Z" stroke="url(#r1)" stroke-width="2.2" stroke-linejoin="round"/>
<path d="M19.8 6.6L12.2 12.0L19.8 17.4V6.6Z" fill="url(#r2)" fill-opacity="0.28" stroke="url(#r2)" stroke-width="2.2" stroke-linejoin="round"/>''';

  static const String _bodyForward10 = '''
<path d="M4.2 6.6L11.8 12.0L4.2 17.4V6.6Z" fill="url(#r2)" fill-opacity="0.28" stroke="url(#r2)" stroke-width="2.2" stroke-linejoin="round"/>
<path d="M12.0 6.6L19.6 12.0L12.0 17.4V6.6Z" stroke="url(#r1)" stroke-width="2.2" stroke-linejoin="round"/>''';

  static const String _bodyVolumeLow = '''
<path d="M4.6 9.6H8.4L14.2 4.8V19.2L8.4 14.4H4.6V9.6Z" stroke="url(#r1)" stroke-width="2.2" stroke-linejoin="round"/>
<path d="M17.6 9.6C18.8 10.9 18.8 13.1 17.6 14.4" stroke="url(#r2)" stroke-width="2.2" stroke-linecap="round"/>''';

  static const String _bodyVolumeMute = '''
<path d="M4.2 9.6H7.8L13.2 5.0V19.0L7.8 14.4H4.2V9.6Z" stroke="url(#r1)" stroke-width="2.2" stroke-linejoin="round"/>
<path d="M16.8 9.4L20.8 14.6M20.8 9.4L16.8 14.6" stroke="url(#r2)" stroke-width="2.4" stroke-linecap="round"/>''';

  static const String _bodyUsbDac = '''
<rect x="6.2" y="6.2" width="11.6" height="11.6" rx="2.8" stroke="url(#r1)" stroke-width="2.1"/>
<path d="M9.0 12.0H10.5L11.6 9.4L12.8 14.6L13.8 12.0H15.0" stroke="url(#r4)" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M9.4 3.0V5.2M14.6 3.0V5.2M9.4 18.8V21.0M14.6 18.8V21.0M3.0 9.4H5.2M3.0 14.6H5.2M18.8 9.4H21.0M18.8 14.6H21.0" stroke="url(#r2)" stroke-width="2.0" stroke-linecap="round"/>''';

  // Folded rainbow fan echoing row 2 col 1 & row 6 col 2 of the reference
  static const String _bodyStream = '''
<path d="M6.4 18.6L11.2 4.6" stroke="url(#r1)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M9.2 18.6L14.6 6.8" stroke="url(#r2)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M12.2 18.6L17.4 10.0" stroke="url(#r3)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M15.4 18.6L19.4 13.6" stroke="url(#r4)" stroke-width="2.8" stroke-linecap="round"/>''';

  static const String _bodyCoverSync = '''
<circle cx="12" cy="12" r="8.2" stroke="url(#r1)" stroke-width="2.2" stroke-dasharray="32 8"/>
<circle cx="12" cy="12" r="3.2" stroke="url(#r2)" stroke-width="2.0"/>
<path d="M15.8 5.8L19.2 5.4L18.6 8.8" stroke="url(#r4)" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>''';

  // ---------------------------------------------------------------------------
  // Complete TyfsIconGlyph -> Prism pure-body mapping
  // ---------------------------------------------------------------------------

  static const Map<TyfsIconGlyph, String> _kTyfsBodies =
      <TyfsIconGlyph, String>{
    TyfsIconGlyph.bentoHome: _bodyBentoHome,
    TyfsIconGlyph.search: _bodySearch,
    TyfsIconGlyph.radioWave: _bodyRadioWave,
    TyfsIconGlyph.slidersDeck: _bodySlidersDeck,
    TyfsIconGlyph.help: '''
<circle cx="12" cy="12" r="8.6" stroke="url(#r1)" stroke-width="2.2"/>
<path d="M9.8 9.6C9.8 8.2 10.9 7.2 12.2 7.2C13.6 7.2 14.6 8.2 14.6 9.4C14.6 10.5 13.7 11.1 12.8 11.6C12.2 12.0 12.0 12.4 12.0 13.2" stroke="url(#r2)" stroke-width="2.1" stroke-linecap="round"/>
<circle cx="12.0" cy="16.4" r="1.25" fill="url(#r4)"/>''',
    TyfsIconGlyph.chevronLeft: '''
<path d="M15.0 5.0L8.0 12.0L15.0 19.0" stroke="url(#r1)" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronRight: '''
<path d="M9.0 5.0L16.0 12.0L9.0 19.0" stroke="url(#r1)" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronDown: '''
<path d="M5.0 9.0L12.0 16.0L19.0 9.0" stroke="url(#r1)" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.arrowUpRight: '''
<path d="M6.4 17.6L17.6 6.4M9.6 6.4H17.6V14.4" stroke="url(#r1)" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>''',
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
<path d="M12.0 4.6V19.4" stroke="url(#r1)" stroke-width="2.9" stroke-linecap="round"/>
<path d="M4.6 12.0H19.4" stroke="url(#r2)" stroke-width="2.9" stroke-linecap="round"/>''',
    TyfsIconGlyph.queue: _bodyQueue,
    TyfsIconGlyph.lyrics: _bodyLyrics,
    TyfsIconGlyph.folderMusic: _bodyFolderMusic,
    TyfsIconGlyph.wifiOff: _bodyOffline,
    TyfsIconGlyph.refresh: _bodyReplay,
    TyfsIconGlyph.musicNote: _bodyMusicNote,
    TyfsIconGlyph.trash: '''
<path d="M4.8 6.4H19.2M9.2 3.8H14.8" stroke="url(#r2)" stroke-width="2.3" stroke-linecap="round"/>
<path d="M6.8 6.8L7.6 18.6C7.7 19.6 8.5 20.4 9.6 20.4H14.4C15.5 20.4 16.3 19.6 16.4 18.6L17.2 6.8" stroke="url(#r1)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M10.2 10.6V16.6M13.8 10.6V16.6" stroke="url(#r4)" stroke-width="2.0" stroke-linecap="round"/>''',
    TyfsIconGlyph.repeat: _bodyRepeat,
    TyfsIconGlyph.repeatOne: _bodyRepeatOne,
    TyfsIconGlyph.copy: '''
<rect x="8.6" y="8.0" width="11.4" height="12.4" rx="2.8" stroke="url(#r1)" stroke-width="2.2"/>
<path d="M6.2 16.0H5.6C4.4 16.0 3.6 15.1 3.6 14.0V5.8C3.6 4.6 4.4 3.6 5.6 3.6H13.4C14.6 3.6 15.6 4.6 15.6 5.8V6.2" stroke="url(#r2)" stroke-width="2.2" stroke-linecap="round"/>''',
    // Intersecting spectral spark cross echoing row 3 col 1 of the reference
    TyfsIconGlyph.close: '''
<path d="M6.2 6.2L17.8 17.8" stroke="url(#r1)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M17.8 6.2L6.2 17.8" stroke="url(#r2)" stroke-width="2.8" stroke-linecap="round"/>
<circle cx="12.0" cy="4.4" r="1.05" fill="url(#r4)"/>''',
    TyfsIconGlyph.libraryStack: _bodyLibraryStack,
    TyfsIconGlyph.download: _bodyDownload,
    TyfsIconGlyph.checkCircle: _bodyCheckCircle,
    TyfsIconGlyph.share: _bodyShare,
  };

  // ---------------------------------------------------------------------------
  // Complete UI SVG Asset -> Prism pure-body mapping
  // ---------------------------------------------------------------------------

  static const String _bodyGenreCards = '''
<rect x="3.6" y="3.8" width="7.6" height="10.0" rx="2.4" stroke="url(#r1)" stroke-width="2.1"/>
<rect x="12.8" y="3.8" width="7.6" height="6.0" rx="2.1" stroke="url(#r2)" stroke-width="2.1"/>
<rect x="3.6" y="15.4" width="7.6" height="4.8" rx="1.9" stroke="url(#r3)" stroke-width="2.1"/>
<rect x="12.8" y="11.4" width="7.6" height="8.8" rx="2.4" stroke="url(#r4)" stroke-width="2.1"/>''';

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
    'assets/icons/jigg_about.svg': _bodyDiamond,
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
  // Complete VinylPlayerGlyph -> Prism pure-body mapping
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
    VinylPlayerGlyph.audioPulse: _bodySlidersDeck,
    VinylPlayerGlyph.volume: _bodySound,
    VinylPlayerGlyph.volumeLow: _bodyVolumeLow,
    VinylPlayerGlyph.volumeMute: _bodyVolumeMute,
    VinylPlayerGlyph.lock: _bodyLock,
    VinylPlayerGlyph.usbDac: _bodyUsbDac,
    VinylPlayerGlyph.streams: _bodyStream,
    VinylPlayerGlyph.bitPerfect: _bodyDiamond,
  };
}
