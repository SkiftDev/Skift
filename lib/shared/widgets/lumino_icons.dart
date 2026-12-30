import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import '../../features/player/widgets/vinyl_player_svg_icons.dart';
import 'tyfs_icons.dart';

/// Pure-body sculptural 3D-gloss icon family ("Lumino") inspired by pearlescent
/// white-to-electric-violet organic forms with carved obsidian-plum cutouts and
/// crisp white specular highlights. Every glyph renders the icon body only with
/// zero background boxes or squircle containers.
class LuminoIcons {
  const LuminoIcons._();

  static const String _darkDefs = '''
<defs>
  <linearGradient id="p" x1="18%" y1="6%" x2="82%" y2="96%">
    <stop offset="0%" stop-color="#FFFFFF"/>
    <stop offset="24%" stop-color="#EEE2FF"/>
    <stop offset="60%" stop-color="#8F57FF"/>
    <stop offset="84%" stop-color="#702BF5"/>
    <stop offset="100%" stop-color="#DFAFFF"/>
  </linearGradient>
  <linearGradient id="f" x1="25%" y1="4%" x2="75%" y2="98%">
    <stop offset="0%" stop-color="#FBEBFF"/>
    <stop offset="28%" stop-color="#C97BFF"/>
    <stop offset="64%" stop-color="#8B2BFF"/>
    <stop offset="88%" stop-color="#5E12E8"/>
    <stop offset="100%" stop-color="#DBA2FF"/>
  </linearGradient>
  <linearGradient id="c" x1="18%" y1="6%" x2="84%" y2="94%">
    <stop offset="0%" stop-color="#FFFFFF"/>
    <stop offset="28%" stop-color="#DCF4FF"/>
    <stop offset="64%" stop-color="#58BFFF"/>
    <stop offset="90%" stop-color="#6B5CFF"/>
    <stop offset="100%" stop-color="#CBB8FF"/>
  </linearGradient>
  <linearGradient id="d" x1="15%" y1="4%" x2="85%" y2="96%">
    <stop offset="0%" stop-color="#FFFFFF"/>
    <stop offset="26%" stop-color="#F3DBFF"/>
    <stop offset="62%" stop-color="#BA6EFF"/>
    <stop offset="88%" stop-color="#7A2FF2"/>
    <stop offset="100%" stop-color="#ECC6FF"/>
  </linearGradient>
  <radialGradient id="s" cx="35%" cy="22%" r="60%">
    <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.88"/>
    <stop offset="100%" stop-color="#FFFFFF" stop-opacity="0"/>
  </radialGradient>
</defs>''';

  static const String _lightDefs = '''
<defs>
  <linearGradient id="p" x1="18%" y1="6%" x2="82%" y2="96%">
    <stop offset="0%" stop-color="#EFE3FF"/>
    <stop offset="24%" stop-color="#CDA8FF"/>
    <stop offset="62%" stop-color="#7B3CFF"/>
    <stop offset="86%" stop-color="#581DE0"/>
    <stop offset="100%" stop-color="#A86DFF"/>
  </linearGradient>
  <linearGradient id="f" x1="25%" y1="4%" x2="75%" y2="98%">
    <stop offset="0%" stop-color="#EBD0FF"/>
    <stop offset="30%" stop-color="#AA52FF"/>
    <stop offset="68%" stop-color="#721EE8"/>
    <stop offset="90%" stop-color="#4B0EC4"/>
    <stop offset="100%" stop-color="#9E57FF"/>
  </linearGradient>
  <linearGradient id="c" x1="18%" y1="6%" x2="84%" y2="94%">
    <stop offset="0%" stop-color="#DCF2FF"/>
    <stop offset="30%" stop-color="#7AD0FF"/>
    <stop offset="68%" stop-color="#3590F2"/>
    <stop offset="92%" stop-color="#543FD8"/>
    <stop offset="100%" stop-color="#8B75FF"/>
  </linearGradient>
  <linearGradient id="d" x1="15%" y1="4%" x2="85%" y2="96%">
    <stop offset="0%" stop-color="#F0DBFF"/>
    <stop offset="28%" stop-color="#CA88FF"/>
    <stop offset="66%" stop-color="#8E3FF2"/>
    <stop offset="90%" stop-color="#5E1DD4"/>
    <stop offset="100%" stop-color="#B575FF"/>
  </linearGradient>
  <radialGradient id="s" cx="35%" cy="22%" r="60%">
    <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.72"/>
    <stop offset="100%" stop-color="#FFFFFF" stop-opacity="0"/>
  </radialGradient>
</defs>''';

  static const String _darkEmeraldDefs = '''
<defs>
  <linearGradient id="p" x1="18%" y1="6%" x2="82%" y2="96%">
    <stop offset="0%" stop-color="#FFFFFF"/>
    <stop offset="24%" stop-color="#D9FFE8"/>
    <stop offset="60%" stop-color="#25E066"/>
    <stop offset="84%" stop-color="#159A43"/>
    <stop offset="100%" stop-color="#9DF8BE"/>
  </linearGradient>
  <linearGradient id="f" x1="25%" y1="4%" x2="75%" y2="98%">
    <stop offset="0%" stop-color="#E6FFF0"/>
    <stop offset="28%" stop-color="#5AF28F"/>
    <stop offset="64%" stop-color="#1DB954"/>
    <stop offset="88%" stop-color="#0E7C35"/>
    <stop offset="100%" stop-color="#95F7B8"/>
  </linearGradient>
  <linearGradient id="c" x1="18%" y1="6%" x2="84%" y2="94%">
    <stop offset="0%" stop-color="#FFFFFF"/>
    <stop offset="28%" stop-color="#D7FFF0"/>
    <stop offset="64%" stop-color="#34E89E"/>
    <stop offset="90%" stop-color="#1DB954"/>
    <stop offset="100%" stop-color="#A8F9D4"/>
  </linearGradient>
  <linearGradient id="d" x1="15%" y1="4%" x2="85%" y2="96%">
    <stop offset="0%" stop-color="#FFFFFF"/>
    <stop offset="26%" stop-color="#D6FFE6"/>
    <stop offset="62%" stop-color="#3EEB7A"/>
    <stop offset="88%" stop-color="#159A43"/>
    <stop offset="100%" stop-color="#AEFAC9"/>
  </linearGradient>
  <radialGradient id="s" cx="35%" cy="22%" r="60%">
    <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.88"/>
    <stop offset="100%" stop-color="#FFFFFF" stop-opacity="0"/>
  </radialGradient>
</defs>''';

  static const String _lightEmeraldDefs = '''
<defs>
  <linearGradient id="p" x1="18%" y1="6%" x2="82%" y2="96%">
    <stop offset="0%" stop-color="#DDFEE9"/>
    <stop offset="24%" stop-color="#7AF0A4"/>
    <stop offset="62%" stop-color="#1DB954"/>
    <stop offset="86%" stop-color="#117E37"/>
    <stop offset="100%" stop-color="#48D479"/>
  </linearGradient>
  <linearGradient id="f" x1="25%" y1="4%" x2="75%" y2="98%">
    <stop offset="0%" stop-color="#CEFDE0"/>
    <stop offset="30%" stop-color="#46DC7A"/>
    <stop offset="68%" stop-color="#159A43"/>
    <stop offset="90%" stop-color="#0B662B"/>
    <stop offset="100%" stop-color="#36C969"/>
  </linearGradient>
  <linearGradient id="c" x1="18%" y1="6%" x2="84%" y2="94%">
    <stop offset="0%" stop-color="#D6FFF2"/>
    <stop offset="30%" stop-color="#5AE8B2"/>
    <stop offset="68%" stop-color="#1AB474"/>
    <stop offset="92%" stop-color="#118042"/>
    <stop offset="100%" stop-color="#4AD492"/>
  </linearGradient>
  <linearGradient id="d" x1="15%" y1="4%" x2="85%" y2="96%">
    <stop offset="0%" stop-color="#D6FFE5"/>
    <stop offset="28%" stop-color="#69EA96"/>
    <stop offset="66%" stop-color="#1DB954"/>
    <stop offset="90%" stop-color="#0F7B35"/>
    <stop offset="100%" stop-color="#4AD77C"/>
  </linearGradient>
  <radialGradient id="s" cx="35%" cy="22%" r="60%">
    <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.72"/>
    <stop offset="100%" stop-color="#FFFFFF" stop-opacity="0"/>
  </radialGradient>
</defs>''';

  static String _wrap(
    String body, {
    required bool lightSurface,
    bool emeraldPalette = false,
  }) {
    final defs = emeraldPalette
        ? (lightSurface ? _lightEmeraldDefs : _darkEmeraldDefs)
        : (lightSurface ? _lightDefs : _darkDefs);
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">$defs$body</svg>';
  }

  /// Determines whether an icon sits on a light surface (either Paper Light
  /// theme or a dark foreground color placed inside a bright pill/button).
  static bool useLightSurfacePalette(BuildContext context, Color requestedColor) {
    if (requestedColor.computeLuminance() < 0.22) return true;
    return Theme.of(context).brightness == Brightness.light;
  }

  /// Determines whether the caller requested a muted/inactive appearance.
  static bool isMutedColor(Color requestedColor, SkiftThemeTokens tokens) {
    if (requestedColor.a < 0.78) return true;
    return requestedColor.toARGB32() == tokens.inkMuted.toARGB32();
  }

  /// Builds a Lumino SVG widget for a [TyfsIconGlyph].
  static Widget buildTyfsGlyph(
    BuildContext context,
    TyfsIconGlyph glyph, {
    required double size,
    required Color requestedColor,
  }) {
    final tokens = context.tokens;
    final lightSurface = useLightSurfacePalette(context, requestedColor);
    final muted = isMutedColor(requestedColor, tokens);
    final svg = SvgPicture.string(
      markupForTyfsGlyph(glyph, lightSurface: lightSurface),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    return muted ? Opacity(opacity: 0.48, child: svg) : svg;
  }

  /// Builds a Lumino SVG widget for a registered UI SVG asset path, or returns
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

  /// Builds a Lumino SVG widget for a [VinylPlayerGlyph].
  static Widget buildVinylGlyph(
    BuildContext context,
    VinylPlayerGlyph glyph, {
    required double size,
    required Color requestedColor,
  }) {
    final tokens = context.tokens;
    final lightSurface = useLightSurfacePalette(context, requestedColor);
    final muted = isMutedColor(requestedColor, tokens);
    final svg = SvgPicture.string(
      markupForVinylGlyph(glyph, lightSurface: lightSurface),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    return muted ? Opacity(opacity: 0.48, child: svg) : svg;
  }

  /// Returns true if [assetPath] has a Lumino icon variant.
  static bool supportsAsset(String assetPath) =>
      _kAssetBodies.containsKey(assetPath);

  /// Exposes raw Lumino SVG markup for a [TyfsIconGlyph].
  static String markupForTyfsGlyph(
    TyfsIconGlyph glyph, {
    bool lightSurface = false,
    bool emeraldPalette = false,
  }) =>
      _wrap(
        _kTyfsBodies[glyph]!,
        lightSurface: lightSurface,
        emeraldPalette: emeraldPalette,
      );

  /// Exposes raw Lumino SVG markup for a UI asset path, or null if unsupported.
  static String? markupForAsset(
    String assetPath, {
    bool lightSurface = false,
    bool emeraldPalette = false,
  }) {
    final body = _kAssetBodies[assetPath];
    if (body == null) return null;
    return _wrap(
      body,
      lightSurface: lightSurface,
      emeraldPalette: emeraldPalette,
    );
  }

  /// Exposes raw Lumino SVG markup for a [VinylPlayerGlyph].
  static String markupForVinylGlyph(
    VinylPlayerGlyph glyph, {
    bool lightSurface = false,
    bool emeraldPalette = false,
  }) =>
      _wrap(
        _kVinylBodies[glyph]!,
        lightSurface: lightSurface,
        emeraldPalette: emeraldPalette,
      );

  // ---------------------------------------------------------------------------
  // Canonical sculptural pure-body primitives (zero background boxes/frames)
  // ---------------------------------------------------------------------------

  static const String _bodyBentoHome = '''
<rect x="2.6" y="2.6" width="8.3" height="8.3" rx="3.4" fill="url(#p)"/>
<rect x="13.1" y="2.6" width="8.3" height="8.3" rx="3.4" fill="url(#d)"/>
<rect x="2.6" y="13.1" width="8.3" height="8.3" rx="3.4" fill="url(#d)"/>
<rect x="13.1" y="13.1" width="8.3" height="8.3" rx="3.4" fill="url(#p)"/>
<circle cx="5.8" cy="5.5" r="1.2" fill="#FFFFFF" fill-opacity="0.72"/>
<circle cx="16.3" cy="5.5" r="1.2" fill="#FFFFFF" fill-opacity="0.72"/>''';

  static const String _bodyLibraryStack = '''
<rect x="3.2" y="3.8" width="4.4" height="16.4" rx="2.2" fill="url(#p)"/>
<rect x="9.4" y="2.8" width="4.4" height="17.4" rx="2.2" fill="url(#d)"/>
<path d="M16.1 4.4C17.2 4.1 18.4 4.8 18.7 5.9L21.0 17.3C21.2 18.4 20.5 19.5 19.4 19.8C18.3 20.0 17.2 19.3 16.9 18.2L14.6 6.8C14.4 5.7 15.0 4.6 16.1 4.4Z" fill="url(#f)"/>
<circle cx="5.4" cy="6.6" r="0.95" fill="#FFFFFF" fill-opacity="0.78"/>
<circle cx="11.6" cy="5.8" r="0.95" fill="#FFFFFF" fill-opacity="0.78"/>''';

  static const String _bodyRadioWave = '''
<path d="M12 4.0C14.2 5.9 15.2 8.2 14.3 10.6C16.2 11.4 17.5 13.4 17.2 15.7C16.8 18.6 14.6 20.6 11.8 20.6C8.8 20.6 6.6 18.4 6.6 15.4C6.6 13.3 7.8 11.5 9.2 10.1C10.5 8.7 11.4 6.7 12 4.0Z" fill="url(#f)"/>
<circle cx="12" cy="15.3" r="2.2" fill="#1B0F2E"/>
<circle cx="12" cy="15.3" r="0.9" fill="#FFFFFF"/>
<path d="M5.4 9.5C3.9 11.3 3.9 14.2 5.4 16.1" stroke="url(#p)" stroke-width="2.1" stroke-linecap="round"/>
<path d="M18.6 9.5C20.1 11.3 20.1 14.2 18.6 16.1" stroke="url(#p)" stroke-width="2.1" stroke-linecap="round"/>
<circle cx="12.2" cy="2.5" r="1.15" fill="url(#p)"/>''';

  static const String _bodySlidersDeck = '''
<rect x="4.0" y="3.0" width="3.2" height="18.0" rx="1.6" fill="url(#p)" fill-opacity="0.42"/>
<rect x="10.4" y="3.0" width="3.2" height="18.0" rx="1.6" fill="url(#p)" fill-opacity="0.42"/>
<rect x="16.8" y="3.0" width="3.2" height="18.0" rx="1.6" fill="url(#p)" fill-opacity="0.42"/>
<circle cx="5.6" cy="8.4" r="3.1" fill="url(#p)"/>
<circle cx="12.0" cy="15.2" r="3.1" fill="url(#f)"/>
<circle cx="18.4" cy="9.6" r="3.1" fill="url(#c)"/>
<circle cx="5.0" cy="7.5" r="0.95" fill="#FFFFFF" fill-opacity="0.85"/>
<circle cx="11.4" cy="14.3" r="0.95" fill="#FFFFFF" fill-opacity="0.85"/>
<circle cx="17.8" cy="8.7" r="0.95" fill="#FFFFFF" fill-opacity="0.85"/>''';

  static const String _bodySearch = '''
<circle cx="10.6" cy="10.6" r="7.2" fill="url(#p)"/>
<circle cx="10.6" cy="10.6" r="3.4" fill="#1B0F2E"/>
<path d="M15.8 15.8L20.6 20.6" stroke="url(#f)" stroke-width="3.4" stroke-linecap="round"/>
<ellipse cx="8.2" cy="7.4" rx="1.6" ry="0.95" transform="rotate(-32 8.2 7.4)" fill="#FFFFFF" fill-opacity="0.85"/>''';

  static const String _bodyHeartFilled = '''
<path d="M12 20.8C11.4 20.8 10.8 20.5 10.2 20.1C5.9 16.9 2.6 13.7 2.6 9.3C2.6 5.9 5.2 3.4 8.4 3.4C10.1 3.4 11.4 4.2 12 5.3C12.6 4.2 13.9 3.4 15.6 3.4C18.8 3.4 21.4 5.9 21.4 9.3C21.4 13.7 18.1 16.9 13.8 20.1C13.2 20.5 12.6 20.8 12 20.8Z" fill="url(#c)"/>
<ellipse cx="8.1" cy="7.8" rx="2.0" ry="1.2" transform="rotate(-28 8.1 7.8)" fill="#FFFFFF" fill-opacity="0.86"/>
<circle cx="16.4" cy="11.2" r="0.9" fill="#FFFFFF" fill-opacity="0.55"/>''';

  static const String _bodyHeartOutline = '''
<path d="M12 20.6C11.4 20.6 10.8 20.3 10.2 19.9C6.0 16.8 2.8 13.7 2.8 9.4C2.8 6.1 5.3 3.6 8.5 3.6C10.1 3.6 11.4 4.4 12 5.4C12.6 4.4 13.9 3.6 15.5 3.6C18.7 3.6 21.2 6.1 21.2 9.4C21.2 13.7 18.0 16.8 13.8 19.9C13.2 20.3 12.6 20.6 12 20.6Z" fill="url(#p)"/>
<path d="M12 16.6C9.1 14.3 6.8 12.1 6.8 9.6C6.8 8.2 7.8 7.2 9.1 7.2C10.1 7.2 11.1 7.8 12 9.0C12.9 7.8 13.9 7.2 14.9 7.2C16.2 7.2 17.2 8.2 17.2 9.6C17.2 12.1 14.9 14.3 12 16.6Z" fill="#1B0F2E"/>
<ellipse cx="7.9" cy="6.6" rx="1.6" ry="0.9" transform="rotate(-24 7.9 6.6)" fill="#FFFFFF" fill-opacity="0.8"/>''';

  static const String _bodyPlay = '''
<path d="M6.4 5.2C6.4 3.5 8.2 2.5 9.7 3.3L19.6 9.8C21.0 10.7 21.0 13.3 19.6 14.2L9.7 20.7C8.2 21.5 6.4 20.5 6.4 18.8V5.2Z" fill="url(#p)"/>
<ellipse cx="10.2" cy="8.2" rx="2.0" ry="1.1" transform="rotate(24 10.2 8.2)" fill="#FFFFFF" fill-opacity="0.82"/>''';

  static const String _bodyPause = '''
<rect x="4.6" y="3.4" width="5.8" height="17.2" rx="2.9" fill="url(#p)"/>
<rect x="13.6" y="3.4" width="5.8" height="17.2" rx="2.9" fill="url(#d)"/>
<ellipse cx="7.3" cy="6.8" rx="1.3" ry="1.8" fill="#FFFFFF" fill-opacity="0.78"/>
<ellipse cx="16.3" cy="6.8" rx="1.3" ry="1.8" fill="#FFFFFF" fill-opacity="0.78"/>''';

  static const String _bodySkipNext = '''
<path d="M4.0 5.9C4.0 4.4 5.6 3.5 6.9 4.3L14.5 9.9C15.6 10.7 15.6 13.3 14.5 14.1L6.9 19.7C5.6 20.5 4.0 19.6 4.0 18.1V5.9Z" fill="url(#p)"/>
<rect x="16.4" y="4.2" width="3.8" height="15.6" rx="1.9" fill="url(#f)"/>
<circle cx="7.3" cy="8.1" r="1.15" fill="#FFFFFF" fill-opacity="0.8"/>''';

  static const String _bodySkipPrevious = '''
<rect x="3.8" y="4.2" width="3.8" height="15.6" rx="1.9" fill="url(#f)"/>
<path d="M20.0 5.9C20.0 4.4 18.4 3.5 17.1 4.3L9.5 9.9C8.4 10.7 8.4 13.3 9.5 14.1L17.1 19.7C18.4 20.5 20.0 19.6 20.0 18.1V5.9Z" fill="url(#p)"/>
<circle cx="16.7" cy="8.1" r="1.15" fill="#FFFFFF" fill-opacity="0.8"/>''';

  static const String _bodyLyrics = '''
<path d="M12.3 3.6C17.4 3.6 21.4 7.0 21.4 11.5C21.4 16.0 17.4 19.4 12.3 19.4C10.5 19.4 8.8 18.9 7.3 18.2L3.3 19.8L4.9 16.1C3.6 14.8 2.9 13.2 2.9 11.5C2.9 7.0 7.1 3.6 12.3 3.6Z" fill="url(#p)"/>
<path d="M7.2 12.4C8.4 10.2 10.4 9.7 11.4 11.2C12.2 12.4 10.5 14.0 9.6 12.8C8.9 11.8 10.6 9.5 12.9 10.1C14.8 10.6 15.2 13.2 13.9 13.1C12.8 13.0 13.5 10.5 15.8 10.7C17.0 10.8 17.7 11.6 18.1 12.3" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
<ellipse cx="9.8" cy="6.6" rx="2.8" ry="1.1" fill="#FFFFFF" fill-opacity="0.65"/>''';

  static const String _bodyMoreVertical = '''
<circle cx="12" cy="5.4" r="2.35" fill="url(#p)"/>
<circle cx="12" cy="12.0" r="2.65" fill="url(#d)"/>
<circle cx="12" cy="18.6" r="2.35" fill="url(#p)"/>
<circle cx="11.4" cy="4.7" r="0.7" fill="#FFFFFF" fill-opacity="0.9"/>
<circle cx="11.3" cy="11.2" r="0.8" fill="#FFFFFF" fill-opacity="0.9"/>
<circle cx="11.4" cy="17.9" r="0.7" fill="#FFFFFF" fill-opacity="0.9"/>''';

  static const String _bodyMoreHorizontal = '''
<circle cx="5.4" cy="12" r="2.35" fill="url(#p)"/>
<circle cx="12.0" cy="12" r="2.65" fill="url(#d)"/>
<circle cx="18.6" cy="12" r="2.35" fill="url(#p)"/>
<circle cx="4.8" cy="11.3" r="0.7" fill="#FFFFFF" fill-opacity="0.9"/>
<circle cx="11.3" cy="11.2" r="0.8" fill="#FFFFFF" fill-opacity="0.9"/>
<circle cx="18.0" cy="11.3" r="0.7" fill="#FFFFFF" fill-opacity="0.9"/>''';

  static const String _bodyAppearanceFlower = '''
<path d="M12 2.4C13.6 2.4 14.8 3.9 14.9 5.4C16.4 4.6 18.3 5.1 19.1 6.5C19.9 7.9 19.4 9.7 18.1 10.7C19.6 11.3 20.5 12.9 20.1 14.5C19.7 16.1 18.1 17.1 16.5 16.8C16.7 18.4 15.6 19.9 14.0 20.3C12.7 20.6 11.3 20.0 10.6 18.9C9.8 20.2 8.1 20.8 6.6 20.1C5.2 19.4 4.5 17.8 4.9 16.3C3.4 16.3 2.1 15.0 2.1 13.4C2.1 11.9 3.1 10.6 4.5 10.2C3.5 9.0 3.6 7.1 4.7 5.9C5.9 4.8 7.8 4.7 9.1 5.6C9.3 3.9 10.4 2.4 12 2.4Z" fill="url(#p)"/>
<path d="M9.1 11.8C9.7 13.7 11.0 14.4 12.0 14.4C13.0 14.4 14.3 13.7 14.9 11.8" stroke="#1B0F2E" stroke-width="1.9" stroke-linecap="round"/>
<ellipse cx="9.6" cy="6.7" rx="2.3" ry="1.2" transform="rotate(-18 9.6 6.7)" fill="#FFFFFF" fill-opacity="0.72"/>''';

  static const String _bodyFlame = '''
<path d="M13.2 2.6C14.7 5.6 13.9 7.6 12.7 9.1C14.6 8.8 16.6 10.0 17.4 12.1C18.5 14.8 17.6 18.2 15.0 19.9C12.5 21.5 8.8 21.2 7.0 18.8C5.2 16.5 5.4 12.9 7.5 10.3C9.6 7.7 12.2 6.0 13.2 2.6Z" fill="url(#f)"/>
<path d="M12.3 12.8C13.6 14.1 14.2 15.8 13.4 17.2C12.7 18.4 10.9 18.6 10.0 17.5C9.2 16.5 9.6 14.9 10.8 13.8C11.4 13.3 11.9 13.0 12.3 12.8Z" fill="#FFFFFF" fill-opacity="0.34"/>
<circle cx="12.7" cy="1.8" r="1.0" fill="url(#p)"/>
<ellipse cx="14.5" cy="13.8" rx="0.8" ry="1.4" transform="rotate(14 14.5 13.8)" fill="#FFFFFF" fill-opacity="0.88"/>
<circle cx="8.9" cy="16.8" r="0.85" fill="#FFFFFF" fill-opacity="0.75"/>''';

  static const String _bodyDiamond = '''
<path d="M7.2 4.2H16.8L21.0 9.6L12.0 20.6L3.0 9.6L7.2 4.2Z" fill="url(#d)"/>
<path d="M7.2 4.2L12.0 9.6L16.8 4.2H7.2Z" fill="#FFFFFF" fill-opacity="0.62"/>
<path d="M3.0 9.6H21.0L12.0 20.6L3.0 9.6Z" fill="#5D1DE0" fill-opacity="0.16"/>
<path d="M7.8 9.6L12.0 20.6L16.2 9.6H7.8Z" fill="#FFFFFF" fill-opacity="0.22"/>
<circle cx="8.7" cy="6.6" r="0.9" fill="#FFFFFF" fill-opacity="0.9"/>''';

  static const String _bodyMoon = '''
<path d="M15.4 3.2C11.1 3.4 7.7 7.0 7.7 11.4C7.7 15.9 11.4 19.6 15.9 19.6C17.4 19.6 18.9 19.2 20.1 18.4C18.6 20.4 16.0 21.6 13.2 21.6C8.1 21.6 4.0 17.5 4.0 12.4C4.0 7.3 8.1 3.2 13.2 3.2C14.0 3.2 14.7 3.1 15.4 3.2Z" fill="url(#p)"/>
<circle cx="17.2" cy="7.2" r="1.4" fill="url(#c)"/>
<circle cx="14.2" cy="10.4" r="0.8" fill="#FFFFFF" fill-opacity="0.85"/>''';

  static const String _bodySun = '''
<circle cx="12" cy="12" r="5.6" fill="url(#p)"/>
<ellipse cx="10.4" cy="9.9" rx="1.6" ry="1.0" transform="rotate(-24 10.4 9.9)" fill="#FFFFFF" fill-opacity="0.85"/>
<circle cx="12" cy="3.2" r="1.5" fill="url(#d)"/>
<circle cx="12" cy="20.8" r="1.5" fill="url(#d)"/>
<circle cx="3.2" cy="12" r="1.5" fill="url(#d)"/>
<circle cx="20.8" cy="12" r="1.5" fill="url(#d)"/>
<circle cx="5.8" cy="5.8" r="1.35" fill="url(#p)"/>
<circle cx="18.2" cy="5.8" r="1.35" fill="url(#p)"/>
<circle cx="5.8" cy="18.2" r="1.35" fill="url(#p)"/>
<circle cx="18.2" cy="18.2" r="1.35" fill="url(#p)"/>''';

  static const String _bodyDownload = '''
<path d="M12 3.2C13.3 3.2 14.3 4.2 14.3 5.5V10.6H16.2C17.4 10.6 18.0 12.0 17.2 12.9L13.1 17.4C12.5 18.0 11.5 18.0 10.9 17.4L6.8 12.9C6.0 12.0 6.6 10.6 7.8 10.6H9.7V5.5C9.7 4.2 10.7 3.2 12 3.2Z" fill="url(#c)"/>
<rect x="4.0" y="17.8" width="16.0" height="3.2" rx="1.6" fill="url(#p)"/>
<circle cx="11.6" cy="6.2" r="0.95" fill="#FFFFFF" fill-opacity="0.85"/>''';

  static const String _bodyCheckCircle = '''
<circle cx="12" cy="12" r="9.2" fill="url(#c)"/>
<path d="M8.1 12.2L10.8 14.9L16.2 9.4" stroke="#FFFFFF" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>
<ellipse cx="8.6" cy="7.0" rx="2.2" ry="1.1" transform="rotate(-24 8.6 7.0)" fill="#FFFFFF" fill-opacity="0.65"/>''';

  static const String _bodyShare = '''
<path d="M15.8 6.4L8.2 11.2M8.2 12.8L15.8 17.6" stroke="url(#d)" stroke-width="2.6" stroke-linecap="round"/>
<circle cx="17.4" cy="5.6" r="3.1" fill="url(#p)"/>
<circle cx="6.4" cy="12.0" r="3.3" fill="url(#f)"/>
<circle cx="17.4" cy="18.4" r="3.1" fill="url(#c)"/>
<circle cx="16.6" cy="4.8" r="0.9" fill="#FFFFFF" fill-opacity="0.88"/>
<circle cx="5.6" cy="11.2" r="0.95" fill="#FFFFFF" fill-opacity="0.88"/>
<circle cx="16.6" cy="17.6" r="0.9" fill="#FFFFFF" fill-opacity="0.88"/>''';

  static const String _bodyFolderMusic = '''
<path d="M3.0 7.4C3.0 5.7 4.4 4.4 6.1 4.4H9.5C10.5 4.4 11.3 4.9 11.9 5.7L12.7 6.8H18.1C19.8 6.8 21.0 8.0 21.0 9.7V16.8C21.0 18.6 19.6 20.0 17.8 20.0H6.2C4.4 20.0 3.0 18.6 3.0 16.8V7.4Z" fill="url(#p)"/>
<circle cx="10.2" cy="14.7" r="1.8" fill="#1B0F2E"/>
<path d="M11.8 14.5V10.4L15.6 9.6V13.4" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="14.4" cy="13.8" r="1.45" fill="#FFFFFF"/>''';

  static const String _bodyMusicNote = '''
<path d="M10.4 15.6V6.0C10.4 5.1 11.0 4.3 11.9 4.1L18.2 2.8C19.3 2.6 20.3 3.4 20.3 4.5V13.8" stroke="url(#d)" stroke-width="2.9" stroke-linecap="round" stroke-linejoin="round"/>
<ellipse cx="7.9" cy="16.8" rx="3.7" ry="3.0" transform="rotate(-14 7.9 16.8)" fill="url(#p)"/>
<ellipse cx="17.6" cy="14.8" rx="3.4" ry="2.7" transform="rotate(-14 17.6 14.8)" fill="url(#f)"/>
<circle cx="7.0" cy="15.8" r="0.95" fill="#FFFFFF" fill-opacity="0.88"/>
<circle cx="16.8" cy="13.9" r="0.85" fill="#FFFFFF" fill-opacity="0.88"/>''';

  static const String _bodyQueue = '''
<rect x="3.2" y="4.2" width="17.6" height="3.8" rx="1.9" fill="url(#p)"/>
<rect x="3.2" y="10.1" width="12.6" height="3.8" rx="1.9" fill="url(#d)"/>
<rect x="3.2" y="16.0" width="9.8" height="3.8" rx="1.9" fill="url(#p)"/>
<path d="M15.8 13.4C15.8 12.6 16.7 12.1 17.4 12.5L20.9 14.9C21.5 15.3 21.5 16.2 20.9 16.6L17.4 19.0C16.7 19.4 15.8 18.9 15.8 18.1V13.4Z" fill="url(#f)"/>''';

  static const String _bodyShuffle = '''
<path d="M3.6 7.4C7.0 7.4 8.6 9.5 10.6 12.0C12.6 14.5 14.2 16.6 17.6 16.6" stroke="url(#p)" stroke-width="2.9" stroke-linecap="round"/>
<path d="M3.6 16.6C7.0 16.6 8.6 14.5 10.6 12.0C12.6 9.5 14.2 7.4 17.6 7.4" stroke="url(#f)" stroke-width="2.9" stroke-linecap="round"/>
<path d="M16.4 4.6L20.5 7.4L16.4 10.2V4.6Z" fill="url(#f)"/>
<path d="M16.4 13.8L20.5 16.6L16.4 19.4V13.8Z" fill="url(#p)"/>''';

  static const String _bodyRepeat = '''
<path d="M17.2 6.8H8.0C5.3 6.8 3.4 8.9 3.4 11.4C3.4 12.5 3.8 13.5 4.4 14.3" stroke="url(#p)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M6.8 17.2H16.0C18.7 17.2 20.6 15.1 20.6 12.6C20.6 11.5 20.2 10.5 19.6 9.7" stroke="url(#f)" stroke-width="2.8" stroke-linecap="round"/>
<path d="M15.8 4.0L20.0 6.8L15.8 9.6V4.0Z" fill="url(#p)"/>
<path d="M8.2 14.4L4.0 17.2L8.2 20.0V14.4Z" fill="url(#f)"/>''';

  static const String _bodyRepeatOne = '''
<path d="M17.2 6.8H8.0C5.3 6.8 3.4 8.9 3.4 11.4" stroke="url(#p)" stroke-width="2.7" stroke-linecap="round"/>
<path d="M6.8 17.2H16.0C18.7 17.2 20.6 15.1 20.6 12.6" stroke="url(#f)" stroke-width="2.7" stroke-linecap="round"/>
<path d="M15.8 4.2L19.8 6.8L15.8 9.4V4.2Z" fill="url(#p)"/>
<path d="M8.2 14.6L4.2 17.2L8.2 19.8V14.6Z" fill="url(#f)"/>
<circle cx="12" cy="12" r="3.8" fill="url(#d)"/>
<path d="M11.3 10.6L12.3 10.0V14.1" stroke="#1B0F2E" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyCast = '''
<rect x="3.2" y="4.2" width="17.6" height="13.2" rx="3.8" fill="url(#p)"/>
<rect x="6.4" y="7.2" width="11.2" height="6.8" rx="1.8" fill="#1B0F2E"/>
<circle cx="5.2" cy="19.0" r="1.7" fill="url(#f)"/>
<path d="M4.6 14.2C7.4 14.4 9.6 16.6 9.8 19.4" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round"/>
<path d="M4.6 11.0C9.2 11.3 12.7 14.8 13.0 19.4" stroke="url(#c)" stroke-width="1.9" stroke-linecap="round"/>''';

  static const String _bodySettings = '''
<path d="M10.2 2.8C10.5 2.0 13.5 2.0 13.8 2.8L14.5 4.9C15.1 5.1 15.7 5.5 16.2 5.9L18.4 5.3C19.2 5.1 20.7 7.6 20.1 8.3L18.6 10.0C18.7 10.6 18.8 11.3 18.8 12.0C18.8 12.7 18.7 13.4 18.6 14.0L20.1 15.7C20.7 16.4 19.2 18.9 18.4 18.7L16.2 18.1C15.7 18.5 15.1 18.9 14.5 19.1L13.8 21.2C13.5 22.0 10.5 22.0 10.2 21.2L9.5 19.1C8.9 18.9 8.3 18.5 7.8 18.1L5.6 18.7C4.8 18.9 3.3 16.4 3.9 15.7L5.4 14.0C5.3 13.4 5.2 12.7 5.2 12.0C5.2 11.3 5.3 10.6 5.4 10.0L3.9 8.3C3.3 7.6 4.8 5.1 5.6 5.3L7.8 5.9C8.3 5.5 8.9 5.1 9.5 4.9L10.2 2.8Z" fill="url(#p)"/>
<circle cx="12" cy="12" r="3.6" fill="#1B0F2E"/>
<circle cx="12" cy="12" r="1.4" fill="#FFFFFF" fill-opacity="0.88"/>''';

  static const String _bodySound = '''
<path d="M4.0 9.6C4.0 8.5 4.9 7.6 6.0 7.6H8.6L13.4 4.1C14.5 3.3 16.0 4.1 16.0 5.5V18.5C16.0 19.9 14.5 20.7 13.4 19.9L8.6 16.4H6.0C4.9 16.4 4.0 15.5 4.0 14.4V9.6Z" fill="url(#p)"/>
<path d="M18.6 8.8C20.2 10.5 20.2 13.5 18.6 15.2" stroke="url(#c)" stroke-width="2.4" stroke-linecap="round"/>
<circle cx="12.2" cy="8.2" r="1.15" fill="#FFFFFF" fill-opacity="0.82"/>''';

  static const String _bodyHeadphones = '''
<path d="M4.2 13.2C4.2 8.4 7.7 4.6 12.0 4.6C16.3 4.6 19.8 8.4 19.8 13.2" stroke="url(#p)" stroke-width="3.0" stroke-linecap="round"/>
<rect x="2.6" y="11.4" width="4.6" height="8.2" rx="2.3" fill="url(#f)"/>
<rect x="16.8" y="11.4" width="4.6" height="8.2" rx="2.3" fill="url(#f)"/>
<circle cx="4.8" cy="13.8" r="0.9" fill="#FFFFFF" fill-opacity="0.85"/>
<circle cx="19.0" cy="13.8" r="0.9" fill="#FFFFFF" fill-opacity="0.85"/>''';

  static const String _bodyCloud = '''
<path d="M7.2 18.6H17.2C19.7 18.6 21.6 16.7 21.6 14.3C21.6 12.1 20.0 10.3 17.8 10.0C17.1 6.9 14.4 4.8 11.2 4.8C7.7 4.8 4.9 7.4 4.6 10.8C3.2 11.5 2.4 12.9 2.4 14.5C2.4 16.8 4.4 18.6 7.2 18.6Z" fill="url(#c)"/>
<ellipse cx="10.2" cy="8.5" rx="2.6" ry="1.3" transform="rotate(-14 10.2 8.5)" fill="#FFFFFF" fill-opacity="0.78"/>''';

  static const String _bodyShield = '''
<path d="M12 2.6L19.6 5.6C20.2 5.8 20.6 6.4 20.6 7.1V11.8C20.6 16.4 17.1 19.8 12.5 21.3C12.2 21.4 11.8 21.4 11.5 21.3C6.9 19.8 3.4 16.4 3.4 11.8V7.1C3.4 6.4 3.8 5.8 4.4 5.6L12 2.6Z" fill="url(#p)"/>
<path d="M8.8 12.0L11.1 14.3L15.6 9.6" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
<ellipse cx="9.2" cy="6.8" rx="2.0" ry="0.95" transform="rotate(-18 9.2 6.8)" fill="#FFFFFF" fill-opacity="0.72"/>''';

  static const String _bodyStats = '''
<rect x="3.2" y="11.6" width="4.4" height="9.2" rx="2.2" fill="url(#p)"/>
<rect x="9.8" y="3.4" width="4.4" height="17.4" rx="2.2" fill="url(#f)"/>
<rect x="16.4" y="7.6" width="4.4" height="13.2" rx="2.2" fill="url(#c)"/>
<circle cx="5.4" cy="13.8" r="0.85" fill="#FFFFFF" fill-opacity="0.82"/>
<circle cx="12.0" cy="5.8" r="0.85" fill="#FFFFFF" fill-opacity="0.85"/>
<circle cx="18.6" cy="9.8" r="0.85" fill="#FFFFFF" fill-opacity="0.82"/>''';

  static const String _bodyTimer = '''
<rect x="9.2" y="2.4" width="5.6" height="2.4" rx="1.2" fill="url(#d)"/>
<circle cx="12" cy="13.4" r="7.8" fill="url(#p)"/>
<circle cx="12" cy="13.4" r="4.6" fill="#1B0F2E"/>
<path d="M12 10.4V13.4L14.4 14.6" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="8.8" cy="8.8" r="0.95" fill="#FFFFFF" fill-opacity="0.82"/>''';

  static const String _bodyReplay = '''
<path d="M18.6 12.2C18.6 15.9 15.6 18.8 12.0 18.8C8.4 18.8 5.4 15.9 5.4 12.2C5.4 8.5 8.4 5.6 12.0 5.6C13.9 5.6 15.6 6.4 16.8 7.6" stroke="url(#p)" stroke-width="3.0" stroke-linecap="round"/>
<path d="M17.2 3.8L19.2 8.7L14.1 8.8L17.2 3.8Z" fill="url(#f)"/>
<circle cx="12.0" cy="12.2" r="2.1" fill="url(#d)"/>''';

  static const String _bodyDevice = '''
<rect x="5.8" y="2.4" width="12.4" height="19.2" rx="3.8" fill="url(#p)"/>
<rect x="8.2" y="5.4" width="7.6" height="11.2" rx="1.8" fill="#1B0F2E"/>
<circle cx="12" cy="18.9" r="1.15" fill="#FFFFFF" fill-opacity="0.9"/>
<ellipse cx="9.6" cy="4.0" rx="1.6" ry="0.6" fill="#FFFFFF" fill-opacity="0.72"/>''';

  static const String _bodyVideo = '''
<rect x="2.6" y="4.6" width="18.8" height="14.8" rx="4.6" fill="url(#p)"/>
<path d="M10.0 9.0C10.0 8.2 10.9 7.7 11.6 8.1L16.2 11.1C16.8 11.5 16.8 12.5 16.2 12.9L11.6 15.9C10.9 16.3 10.0 15.8 10.0 15.0V9.0Z" fill="#1B0F2E"/>
<ellipse cx="7.4" cy="7.4" rx="2.2" ry="0.95" fill="#FFFFFF" fill-opacity="0.75"/>''';

  static const String _bodyWifiOff = '''
<path d="M4.2 9.4C8.4 5.6 15.6 5.6 19.8 9.4" stroke="url(#p)" stroke-width="2.6" stroke-linecap="round"/>
<path d="M7.2 13.0C9.8 10.6 14.2 10.6 16.8 13.0" stroke="url(#d)" stroke-width="2.5" stroke-linecap="round"/>
<circle cx="12" cy="17.2" r="2.2" fill="url(#p)"/>
<path d="M4.6 4.6L19.4 19.4" stroke="url(#f)" stroke-width="2.6" stroke-linecap="round"/>''';

  static const String _bodyLock = '''
<path d="M8.2 10.6V7.6C8.2 5.4 9.9 3.6 12.0 3.6C14.1 3.6 15.8 5.4 15.8 7.6V10.6" stroke="url(#d)" stroke-width="2.8" stroke-linecap="round"/>
<rect x="4.8" y="9.8" width="14.4" height="11.0" rx="3.8" fill="url(#p)"/>
<circle cx="12" cy="14.8" r="1.9" fill="#1B0F2E"/>
<rect x="11.2" y="15.4" width="1.6" height="2.8" rx="0.8" fill="#1B0F2E"/>''';

  static const String _bodyContrast = '''
<circle cx="12" cy="12" r="8.8" fill="url(#p)"/>
<path d="M12 3.2A8.8 8.8 0 0 1 12 20.8V3.2Z" fill="#1B0F2E" fill-opacity="0.68"/>
<ellipse cx="8.6" cy="7.6" rx="1.8" ry="1.0" transform="rotate(-28 8.6 7.6)" fill="#FFFFFF" fill-opacity="0.82"/>''';

  static const String _bodyAccount = '''
<circle cx="12" cy="7.8" r="4.4" fill="url(#p)"/>
<path d="M4.4 19.6C4.4 15.6 7.8 13.4 12.0 13.4C16.2 13.4 19.6 15.6 19.6 19.6C19.6 20.4 18.9 21.0 18.0 21.0H6.0C5.1 21.0 4.4 20.4 4.4 19.6Z" fill="url(#d)"/>
<ellipse cx="10.8" cy="6.2" rx="1.4" ry="0.85" transform="rotate(-22 10.8 6.2)" fill="#FFFFFF" fill-opacity="0.85"/>''';

  static const String _bodyQr = '''
<rect x="3.2" y="3.2" width="7.4" height="7.4" rx="2.4" fill="url(#p)"/>
<rect x="5.4" y="5.4" width="3.0" height="3.0" rx="0.9" fill="#1B0F2E"/>
<rect x="13.4" y="3.2" width="7.4" height="7.4" rx="2.4" fill="url(#d)"/>
<rect x="15.6" y="5.4" width="3.0" height="3.0" rx="0.9" fill="#1B0F2E"/>
<rect x="3.2" y="13.4" width="7.4" height="7.4" rx="2.4" fill="url(#c)"/>
<rect x="5.4" y="15.6" width="3.0" height="3.0" rx="0.9" fill="#1B0F2E"/>
<circle cx="15.2" cy="15.2" r="1.9" fill="url(#f)"/>
<circle cx="19.0" cy="19.0" r="1.9" fill="url(#p)"/>
<circle cx="19.0" cy="15.2" r="1.2" fill="#FFFFFF" fill-opacity="0.8"/>''';

  static const String _bodyKey = '''
<circle cx="8.2" cy="12" r="5.2" fill="url(#p)"/>
<circle cx="8.2" cy="12" r="2.0" fill="#1B0F2E"/>
<path d="M12.6 12H20.6M17.2 12V15.6M20.2 12V14.8" stroke="url(#f)" stroke-width="2.8" stroke-linecap="round"/>
<circle cx="6.8" cy="9.4" r="1.0" fill="#FFFFFF" fill-opacity="0.85"/>''';

  static const String _bodyClipboard = '''
<rect x="5.0" y="5.2" width="14.0" height="16.0" rx="3.8" fill="url(#p)"/>
<rect x="8.4" y="2.8" width="7.2" height="3.8" rx="1.9" fill="url(#f)"/>
<rect x="8.2" y="10.6" width="7.6" height="2.0" rx="1.0" fill="#FFFFFF" fill-opacity="0.9"/>
<rect x="8.2" y="14.4" width="5.4" height="2.0" rx="1.0" fill="#FFFFFF" fill-opacity="0.72"/>''';

  static const String _bodyVinylDisc = '''
<circle cx="12" cy="12" r="9.2" fill="url(#p)"/>
<circle cx="12" cy="12" r="4.0" fill="url(#f)"/>
<circle cx="12" cy="12" r="1.5" fill="#1B0F2E"/>
<path d="M6.4 8.2C7.4 6.6 9.1 5.6 11.0 5.3" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" stroke-opacity="0.8"/>''';

  static const String _bodyVinylLocked = '''
<circle cx="12" cy="12" r="8.8" fill="url(#p)" fill-opacity="0.78"/>
<circle cx="12" cy="12" r="3.4" fill="#1B0F2E"/>
<path d="M5.4 5.4L18.6 18.6" stroke="url(#f)" stroke-width="2.6" stroke-linecap="round"/>''';

  static const String _bodyRewind10 = '''
<path d="M12.4 6.4C12.4 5.2 11.1 4.5 10.1 5.2L4.2 10.4C3.3 11.2 3.3 12.8 4.2 13.6L10.1 18.8C11.1 19.5 12.4 18.8 12.4 17.6V6.4Z" fill="url(#p)"/>
<path d="M20.2 6.4C20.2 5.2 18.9 4.5 17.9 5.2L12.0 10.4C11.1 11.2 11.1 12.8 12.0 13.6L17.9 18.8C18.9 19.5 20.2 18.8 20.2 17.6V6.4Z" fill="url(#d)"/>''';

  static const String _bodyForward10 = '''
<path d="M3.8 6.4C3.8 5.2 5.1 4.5 6.1 5.2L12.0 10.4C12.9 11.2 12.9 12.8 12.0 13.6L6.1 18.8C5.1 19.5 3.8 18.8 3.8 17.6V6.4Z" fill="url(#d)"/>
<path d="M11.6 6.4C11.6 5.2 12.9 4.5 13.9 5.2L19.8 10.4C20.7 11.2 20.7 12.8 19.8 13.6L13.9 18.8C12.9 19.5 11.6 18.8 11.6 17.6V6.4Z" fill="url(#p)"/>''';

  static const String _bodyVolumeLow = '''
<path d="M4.2 9.6C4.2 8.5 5.1 7.6 6.2 7.6H8.8L13.6 4.2C14.7 3.4 16.2 4.2 16.2 5.6V18.4C16.2 19.8 14.7 20.6 13.6 19.8L8.8 16.4H6.2C5.1 16.4 4.2 15.5 4.2 14.4V9.6Z" fill="url(#p)"/>
<path d="M18.6 10.0C19.5 11.1 19.5 12.9 18.6 14.0" stroke="url(#c)" stroke-width="2.2" stroke-linecap="round"/>''';

  static const String _bodyVolumeMute = '''
<path d="M3.8 9.6C3.8 8.5 4.7 7.6 5.8 7.6H8.2L12.8 4.4C13.9 3.6 15.4 4.4 15.4 5.8V18.2C15.4 19.6 13.9 20.4 12.8 19.6L8.2 16.4H5.8C4.7 16.4 3.8 15.5 3.8 14.4V9.6Z" fill="url(#p)"/>
<path d="M17.4 9.6L21.0 14.4M21.0 9.6L17.4 14.4" stroke="url(#f)" stroke-width="2.4" stroke-linecap="round"/>''';

  static const String _bodyUsbDac = '''
<rect x="6.0" y="6.0" width="12.0" height="12.0" rx="3.4" fill="url(#p)"/>
<path d="M9.0 12.2H10.4L11.5 9.6L12.8 14.4L13.8 12.2H15.0" stroke="#1B0F2E" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M9.4 3.0V5.2M14.6 3.0V5.2M9.4 18.8V21.0M14.6 18.8V21.0M3.0 9.4H5.2M3.0 14.6H5.2M18.8 9.4H21.0M18.8 14.6H21.0" stroke="url(#d)" stroke-width="2.2" stroke-linecap="round"/>''';

  static const String _bodyAudioPulse = '''
<rect x="3.0" y="9.4" width="2.8" height="5.2" rx="1.4" fill="url(#p)"/>
<rect x="7.0" y="6.2" width="2.8" height="11.6" rx="1.4" fill="url(#d)"/>
<rect x="11.0" y="3.4" width="2.8" height="17.2" rx="1.4" fill="url(#f)"/>
<rect x="15.0" y="6.8" width="2.8" height="10.4" rx="1.4" fill="url(#c)"/>
<rect x="19.0" y="9.4" width="2.8" height="5.2" rx="1.4" fill="url(#p)"/>''';

  static const String _bodyCoverSync = '''
<circle cx="12" cy="12" r="8.6" fill="url(#p)"/>
<circle cx="12" cy="12" r="3.4" fill="#1B0F2E"/>
<path d="M15.4 6.2L19.0 5.6L18.4 9.2" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<ellipse cx="8.8" cy="7.4" rx="1.8" ry="0.95" transform="rotate(-24 8.8 7.4)" fill="#FFFFFF" fill-opacity="0.8"/>''';

  // ---------------------------------------------------------------------------
  // Complete TyfsIconGlyph -> Lumino pure-body mapping
  // ---------------------------------------------------------------------------

  static const Map<TyfsIconGlyph, String> _kTyfsBodies =
      <TyfsIconGlyph, String>{
    TyfsIconGlyph.bentoHome: _bodyBentoHome,
    TyfsIconGlyph.search: _bodySearch,
    TyfsIconGlyph.radioWave: _bodyRadioWave,
    TyfsIconGlyph.slidersDeck: _bodySlidersDeck,
    TyfsIconGlyph.help: '''
<circle cx="12" cy="12" r="9.0" fill="url(#p)"/>
<path d="M9.7 9.6C9.7 8.1 10.8 7.2 12.1 7.2C13.5 7.2 14.5 8.1 14.5 9.4C14.5 10.5 13.7 11.1 12.8 11.7C12.2 12.1 12.0 12.5 12.0 13.3" stroke="#1B0F2E" stroke-width="2.0" stroke-linecap="round"/>
<circle cx="12.0" cy="16.4" r="1.2" fill="#1B0F2E"/>
<ellipse cx="8.6" cy="7.0" rx="2.0" ry="1.0" transform="rotate(-24 8.6 7.0)" fill="#FFFFFF" fill-opacity="0.72"/>''',
    TyfsIconGlyph.chevronLeft: '''
<path d="M14.8 5.2L8.0 12.0L14.8 18.8" stroke="url(#p)" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronRight: '''
<path d="M9.2 5.2L16.0 12.0L9.2 18.8" stroke="url(#p)" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronDown: '''
<path d="M5.2 9.2L12.0 16.0L18.8 9.2" stroke="url(#p)" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.arrowUpRight: '''
<path d="M6.6 17.4L17.4 6.6M9.4 6.6H17.4V14.6" stroke="url(#p)" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>''',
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
<rect x="10.0" y="3.8" width="4.0" height="16.4" rx="2.0" fill="url(#p)"/>
<rect x="3.8" y="10.0" width="16.4" height="4.0" rx="2.0" fill="url(#d)"/>
<circle cx="12.0" cy="12.0" r="1.4" fill="#FFFFFF" fill-opacity="0.72"/>''',
    TyfsIconGlyph.queue: _bodyQueue,
    TyfsIconGlyph.lyrics: _bodyLyrics,
    TyfsIconGlyph.folderMusic: _bodyFolderMusic,
    TyfsIconGlyph.wifiOff: _bodyWifiOff,
    TyfsIconGlyph.refresh: _bodyReplay,
    TyfsIconGlyph.musicNote: _bodyMusicNote,
    TyfsIconGlyph.trash: '''
<rect x="4.6" y="5.2" width="14.8" height="3.2" rx="1.6" fill="url(#d)"/>
<rect x="9.0" y="2.8" width="6.0" height="2.4" rx="1.2" fill="url(#p)"/>
<path d="M6.4 9.2H17.6L16.7 19.0C16.6 20.1 15.6 21.0 14.5 21.0H9.5C8.4 21.0 7.4 20.1 7.3 19.0L6.4 9.2Z" fill="url(#p)"/>
<rect x="9.5" y="12.0" width="1.6" height="5.8" rx="0.8" fill="#1B0F2E"/>
<rect x="12.9" y="12.0" width="1.6" height="5.8" rx="0.8" fill="#1B0F2E"/>''',
    TyfsIconGlyph.repeat: _bodyRepeat,
    TyfsIconGlyph.repeatOne: _bodyRepeatOne,
    TyfsIconGlyph.copy: '''
<rect x="8.6" y="7.8" width="11.6" height="13.0" rx="3.4" fill="url(#p)"/>
<path d="M6.4 16.0H5.8C4.4 16.0 3.4 14.9 3.4 13.6V5.6C3.4 4.2 4.4 3.2 5.8 3.2H13.4C14.8 3.2 15.8 4.2 15.8 5.6V6.2" stroke="url(#d)" stroke-width="2.8" stroke-linecap="round"/>
<ellipse cx="12.2" cy="10.4" rx="2.0" ry="0.9" fill="#FFFFFF" fill-opacity="0.72"/>''',
    TyfsIconGlyph.close: '''
<path d="M6.0 6.0L18.0 18.0" stroke="url(#p)" stroke-width="3.6" stroke-linecap="round"/>
<path d="M18.0 6.0L6.0 18.0" stroke="url(#d)" stroke-width="3.6" stroke-linecap="round"/>
<circle cx="12.0" cy="12.0" r="1.4" fill="#FFFFFF" fill-opacity="0.72"/>''',
    TyfsIconGlyph.libraryStack: _bodyLibraryStack,
    TyfsIconGlyph.download: _bodyDownload,
    TyfsIconGlyph.checkCircle: _bodyCheckCircle,
    TyfsIconGlyph.share: _bodyShare,
  };

  // ---------------------------------------------------------------------------
  // Complete UI SVG Asset -> Lumino pure-body mapping
  // (Brand logos like Buy Me a Coffee, YouTube Music, SoundCloud, GCash, Maya,
  // Apple Lossless, and FX macro artwork are intentionally excluded.)
  // ---------------------------------------------------------------------------

  static const String _bodyGenreCards = '''
<rect x="3.4" y="3.6" width="7.8" height="10.2" rx="2.8" fill="url(#p)"/>
<rect x="12.8" y="3.6" width="7.8" height="6.0" rx="2.4" fill="url(#c)"/>
<rect x="3.4" y="15.4" width="7.8" height="5.0" rx="2.2" fill="url(#d)"/>
<rect x="12.8" y="11.2" width="7.8" height="9.2" rx="2.8" fill="url(#f)"/>
<ellipse cx="6.6" cy="6.4" rx="1.7" ry="0.9" fill="#FFFFFF" fill-opacity="0.72"/>
<ellipse cx="16.2" cy="13.8" rx="1.6" ry="0.85" fill="#FFFFFF" fill-opacity="0.65"/>''';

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
    'assets/icons/jigg_about.svg': _bodyAppearanceFlower,
    'assets/icons/jigg_access_code.svg': _bodyKey,
    'assets/icons/jigg_account_settings.svg': _bodyAccount,
    'assets/icons/jigg_appearance.svg': _bodyAppearanceFlower,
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
    'assets/icons/jigg_motion.svg': _bodyFlame,
    'assets/icons/jigg_offline.svg': _bodyWifiOff,
    'assets/icons/jigg_qr_code.svg': _bodyQr,
    'assets/icons/jigg_quality.svg': _bodyDiamond,
    'assets/icons/jigg_radio.svg': _bodyRadioWave,
    'assets/icons/jigg_replay.svg': _bodyReplay,
    'assets/icons/jigg_security_shield.svg': _bodyShield,
    'assets/icons/jigg_settings.svg': _bodySettings,
    'assets/icons/jigg_sound.svg': _bodySound,
    'assets/icons/jigg_stats.svg': _bodyStats,
    'assets/icons/jigg_stream.svg': _bodyFlame,
    'assets/icons/jigg_sun.svg': _bodySun,
    'assets/icons/jigg_timer.svg': _bodyTimer,
    'assets/icons/jigg_vault.svg': _bodyFolderMusic,
    'assets/icons/jigg_video.svg': _bodyVideo,
  };

  // ---------------------------------------------------------------------------
  // Complete VinylPlayerGlyph -> Lumino pure-body mapping
  // ---------------------------------------------------------------------------

  static const Map<VinylPlayerGlyph, String> _kVinylBodies =
      <VinylPlayerGlyph, String>{
    VinylPlayerGlyph.appearance: _bodyAppearanceFlower,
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
    VinylPlayerGlyph.streams: _bodyFlame,
    VinylPlayerGlyph.bitPerfect: _bodyDiamond,
  };
}
