import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/player/widgets/vinyl_player_svg_icons.dart';
import 'tyfs_icons.dart';

/// Dedicated Account Settings glyphs rendered in the default monoline Aether
/// icon family so Account Settings matches daily Library, Radio, and Player UI.
enum AetherAccountGlyph {
  displayName,
  email,
  verified,
  unverified,
  password,
  devices,
  reauth,
  cloudPull,
  exportJson,
  clearLocal,
  signOut,
  signOutAll,
  resendMail,
  deleteBin,
  editPencil,
  arrowForward,
}

/// Default uniform 1.8px rounded monoline outline icon family for daily Skift
/// app usage across Navigation, Home, Library, Live Radio, Music Player, Sound
/// Lab, and Account screens.
///
/// Pure `currentColor` contours adapt cleanly to dark and light mode
/// surfaces without muddy fills or visual clutter.
class AetherIcons {
  const AetherIcons._();

  static String _wrap(String body) =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">$body</svg>';

  /// Builds a monoline SVG widget for a [TyfsIconGlyph].
  static Widget buildTyfsGlyph(
    TyfsIconGlyph glyph, {
    required double size,
    required Color color,
  }) {
    return SvgPicture.string(
      markupForTyfsGlyph(glyph),
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }

  /// Builds a monoline SVG widget for a registered UI SVG asset path, returning
  /// `null` for third-party / full-color brand emblems so they keep their
  /// original artwork.
  static Widget? buildAssetSvg(
    String assetPath, {
    Key? key,
    required double size,
    ColorFilter? colorFilter,
  }) {
    final markup = markupForAsset(assetPath);
    if (markup == null) return null;
    return SvgPicture.string(
      markup,
      key: key,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: colorFilter,
    );
  }

  /// Builds a monoline SVG widget for a [VinylPlayerGlyph].
  static Widget buildVinylGlyph(
    VinylPlayerGlyph glyph, {
    required double size,
    required Color color,
  }) {
    return SvgPicture.string(
      markupForVinylGlyph(glyph),
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }

  /// Builds a monoline SVG widget for an [AetherAccountGlyph].
  static Widget buildAccountGlyph(
    AetherAccountGlyph glyph, {
    Key? key,
    required double size,
    required Color color,
  }) {
    return SvgPicture.string(
      markupForAccountGlyph(glyph),
      key: key,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }

  /// Returns true if [assetPath] has a dedicated Aether variant.
  static bool supportsAsset(String assetPath) =>
      _kAssetBodies.containsKey(assetPath);

  /// Exposes raw SVG markup for a [TyfsIconGlyph].
  static String markupForTyfsGlyph(TyfsIconGlyph glyph) =>
      _wrap(_kTyfsBodies[glyph]!);

  /// Exposes raw SVG markup for a UI asset path, or null if unsupported.
  static String? markupForAsset(String assetPath) {
    final body = _kAssetBodies[assetPath];
    if (body == null) return null;
    return _wrap(body);
  }

  /// Exposes raw SVG markup for a [VinylPlayerGlyph].
  static String markupForVinylGlyph(VinylPlayerGlyph glyph) =>
      _wrap(_kVinylBodies[glyph]!);

  /// Exposes raw SVG markup for an [AetherAccountGlyph].
  static String markupForAccountGlyph(AetherAccountGlyph glyph) =>
      _wrap(_kAccountBodies[glyph]!);

  // ---------------------------------------------------------------------------
  // Core 1.8px rounded monoline daily-usage primitives
  // ---------------------------------------------------------------------------

  // Row 7 Col 1: Clean pitched-roof house with open doorway
  static const String _bodyHome = '''
<path d="M3.5 10.6L11.2 4.3C11.67 3.92 12.33 3.92 12.8 4.3L20.5 10.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M5.4 9.2V18.3C5.4 19.24 6.16 20.0 7.1 20.0H9.6V14.8C9.6 14.14 10.14 13.6 10.8 13.6H13.2C13.86 13.6 14.4 14.14 14.4 14.8V20.0H16.9C17.84 20.0 18.6 19.24 18.6 18.3V9.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 7 Col 2: Clean magnifying glass
  static const String _bodySearch = '''
<circle cx="10.8" cy="10.8" r="6.6" stroke="currentColor" stroke-width="1.8"/>
<path d="M15.8 15.8L20.0 20.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 3 Col 8: Clean retro radio with diagonal antenna, speaker grill & dial
  static const String _bodyRadio = '''
<rect x="3.2" y="8.2" width="17.6" height="11.2" rx="2.4" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M6.4 8.2L15.8 4.3" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M6.6 12.0H11.4M6.6 15.5H11.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<circle cx="16.0" cy="13.8" r="2.2" stroke="currentColor" stroke-width="1.8"/>''';

  // Row 4 Col 5: Three vertical audio faders with circular knobs
  static const String _bodySliders = '''
<path d="M6.5 4.2V9.4M6.5 13.4V19.8M12.0 4.2V13.8M12.0 17.8V19.8M17.5 4.2V6.8M17.5 10.8V19.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<circle cx="6.5" cy="11.4" r="2.0" stroke="currentColor" stroke-width="1.8"/>
<circle cx="12.0" cy="15.8" r="2.0" stroke="currentColor" stroke-width="1.8"/>
<circle cx="17.5" cy="8.8" r="2.0" stroke="currentColor" stroke-width="1.8"/>''';

  // Row 5 Col 5: Three-book/record library stack (two upright, one leaning)
  static const String _bodyLibraryStack = '''
<rect x="3.8" y="4.8" width="3.8" height="14.4" rx="1.1" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<rect x="9.4" y="4.8" width="3.8" height="14.4" rx="1.1" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M15.3 5.5L18.1 4.9C18.65 4.78 19.2 5.14 19.32 5.7L21.0 17.6C21.12 18.16 20.76 18.7 20.2 18.82L17.4 19.42C16.84 19.54 16.3 19.18 16.18 18.62L14.5 6.72C14.38 6.16 14.74 5.62 15.3 5.5Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>''';

  // Row 6 Col 1: Crisp monoline heart outline
  static const String _bodyHeart = '''
<path d="M12.0 19.6C12.0 19.6 4.4 14.8 3.6 10.2C2.9 6.6 5.5 4.4 8.3 4.4C10.0 4.4 11.3 5.3 12.0 6.6C12.7 5.3 14.0 4.4 15.7 4.4C18.5 4.4 21.1 6.6 20.4 10.2C19.6 14.8 12.0 19.6 12.0 19.6Z" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Solid active heart matching _bodyHeart silhouette
  static const String _bodyHeartFilled = '''
<path d="M12.0 19.8C12.0 19.8 4.2 14.9 3.4 10.2C2.7 6.5 5.4 4.2 8.3 4.2C10.0 4.2 11.3 5.15 12.0 6.5C12.7 5.15 14.0 4.2 15.7 4.2C18.6 4.2 21.3 6.5 20.6 10.2C19.8 14.9 12.0 19.8 12.0 19.8Z" fill="currentColor"/>''';

  // Row 2 Col 1: Clean monoline rounded play triangle
  static const String _bodyPlay = '''
<path d="M7.2 5.4C7.2 4.55 8.12 4.02 8.86 4.46L18.4 10.16C19.12 10.59 19.12 11.61 18.4 12.04L8.86 17.74C8.12 18.18 7.2 17.65 7.2 16.8V5.4Z" transform="translate(0 0.9)" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 2 Col 2: Twin clean vertical pause bars
  static const String _bodyPause = '''
<path d="M8.5 5.2V18.8M15.5 5.2V18.8" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>''';

  // Row 2 Col 5: Next track (filled triangle + crisp vertical bar)
  static const String _bodySkipNext = '''
<path d="M5.6 5.8C5.6 5.05 6.44 4.6 7.08 5.02L15.1 10.25C15.66 10.62 15.66 11.44 15.1 11.81L7.08 17.04C6.44 17.46 5.6 17.01 5.6 16.26V5.8Z" transform="translate(0 0.95)" fill="currentColor"/>
<path d="M18.2 5.4V18.6" stroke="currentColor" stroke-width="2.0" stroke-linecap="round"/>''';

  // Row 2 Col 4: Previous track (crisp vertical bar + filled triangle)
  static const String _bodySkipPrevious = '''
<path d="M5.8 5.4V18.6" stroke="currentColor" stroke-width="2.0" stroke-linecap="round"/>
<path d="M18.4 5.8C18.4 5.05 17.56 4.6 16.92 5.02L8.9 10.25C8.34 10.62 8.34 11.44 8.9 11.81L16.92 17.04C17.56 17.46 18.4 17.01 18.4 16.26V5.8Z" transform="translate(0 0.95)" fill="currentColor"/>''';

  // Row 2 Col 6: Outline double-chevron rewind
  static const String _bodyRewind10 = '''
<path d="M11.6 6.8L4.4 12.0L11.6 17.2V6.8Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M19.4 6.8L12.2 12.0L19.4 17.2V6.8Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>''';

  // Row 2 Col 7: Outline double-chevron fast-forward
  static const String _bodyForward10 = '''
<path d="M4.6 6.8L11.8 12.0L4.6 17.2V6.8Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M12.4 6.8L19.6 12.0L12.4 17.2V6.8Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>''';

  // Row 2 Col 8: Clean crossed shuffle arrows
  static const String _bodyShuffle = '''
<path d="M17.2 5.2L20.0 8.0L17.2 10.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M17.2 13.2L20.0 16.0L17.2 18.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M4.0 8.0H7.3C8.55 8.0 9.7 8.6 10.4 9.6L13.6 14.4C14.3 15.4 15.45 16.0 16.7 16.0H19.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M4.0 16.0H7.3C8.55 16.0 9.7 15.4 10.4 14.4L11.1 13.35" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M12.9 10.65L13.6 9.6C14.3 8.6 15.45 8.0 16.7 8.0H19.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 2 Col 9: Clean loop repeat arrows
  static const String _bodyRepeat = '''
<path d="M17.2 4.8L20.0 7.6L17.2 10.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M4.4 11.2V10.0C4.4 8.67 5.47 7.6 6.8 7.6H19.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M6.8 19.2L4.0 16.4L6.8 13.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M19.6 12.8V14.0C19.6 15.33 18.53 16.4 17.2 16.4H4.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 2 Col 10: Clean repeat-one arrows with crisp centered "1"
  static const String _bodyRepeatOne = '''
<path d="M17.2 4.8L20.0 7.6L17.2 10.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M4.4 11.2V10.0C4.4 8.67 5.47 7.6 6.8 7.6H19.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M6.8 19.2L4.0 16.4L6.8 13.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M19.6 12.8V14.0C19.6 15.33 18.53 16.4 17.2 16.4H4.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M11.1 10.8L12.1 10.1V13.9" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 4 Col 9: Clean Chromecast screen + corner wave arcs
  static const String _bodyCast = '''
<path d="M3.8 8.2V6.8C3.8 5.6 4.75 4.6 5.95 4.6H18.05C19.25 4.6 20.2 5.6 20.2 6.8V17.2C20.2 18.4 19.25 19.4 18.05 19.4H14.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M3.8 12.2A7.2 7.2 0 0 1 11.0 19.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M3.8 15.7A3.7 3.7 0 0 1 7.5 19.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<circle cx="4.3" cy="18.9" r="0.9" fill="currentColor"/>''';

  static const String _bodyMoreVertical = '''
<circle cx="12.0" cy="5.8" r="1.45" fill="currentColor"/>
<circle cx="12.0" cy="12.0" r="1.45" fill="currentColor"/>
<circle cx="12.0" cy="18.2" r="1.45" fill="currentColor"/>''';

  // Row 1 Col 10: Circle with 3 dots
  static const String _bodyMoreHorizontal = '''
<circle cx="12.0" cy="12.0" r="8.8" stroke="currentColor" stroke-width="1.8"/>
<circle cx="8.3" cy="12.0" r="1.15" fill="currentColor"/>
<circle cx="12.0" cy="12.0" r="1.15" fill="currentColor"/>
<circle cx="15.7" cy="12.0" r="1.15" fill="currentColor"/>''';

  // Row 10 Col 5: Clean sun with 8 rays
  static const String _bodySun = '''
<circle cx="12.0" cy="12.0" r="4.0" stroke="currentColor" stroke-width="1.8"/>
<path d="M12.0 3.2V5.3M12.0 18.7V20.8M3.2 12.0H5.3M18.7 12.0H20.8M5.8 5.8L7.3 7.3M16.7 16.7L18.2 18.2M18.2 5.8L16.7 7.3M7.3 16.7L5.8 18.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 10 Col 4: Clean crescent moon
  static const String _bodyMoon = '''
<path d="M19.2 14.8A7.6 7.6 0 0 1 9.2 4.8A7.8 7.8 0 1 0 19.2 14.8Z" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 5 Col 1: Playlist lines with musical eighth note
  static const String _bodyQueue = '''
<path d="M4.0 6.5H18.5M4.0 11.2H13.5M4.0 15.9H10.5" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M15.6 17.5V11.2L19.4 10.3" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="14.1" cy="17.6" r="1.7" stroke="currentColor" stroke-width="1.7"/>''';

  // Row 11 Col 3: Clean quote-bubble lyrics icon
  static const String _bodyLyrics = '''
<path d="M4.0 6.8C4.0 5.47 5.07 4.4 6.4 4.4H17.6C18.93 4.4 20.0 5.47 20.0 6.8V14.6C20.0 15.93 18.93 17.0 17.6 17.0H10.2L5.8 20.0V17.0H6.4C5.07 17.0 4.0 15.93 4.0 14.6V6.8Z" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M8.6 9.8H10.4V11.6C10.4 12.5 9.8 13.1 8.8 13.4M13.6 9.8H15.4V11.6C15.4 12.5 14.8 13.1 13.8 13.4" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="9.5" cy="9.6" r="0.95" fill="currentColor"/>
<circle cx="14.5" cy="9.6" r="0.95" fill="currentColor"/>''';

  // Row 5 Col 8: Folder with music note inside
  static const String _bodyFolderMusic = '''
<path d="M3.5 7.2A1.8 1.8 0 0 1 5.3 5.4H9.4L11.2 7.4H18.7A1.8 1.8 0 0 1 20.5 9.2V17.4A1.8 1.8 0 0 1 18.7 19.2H5.3A1.8 1.8 0 0 1 3.5 17.4V7.2Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M10.6 15.8V11.8L14.4 10.9V14.8" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="9.6" cy="15.8" r="1.05" fill="currentColor"/>
<circle cx="13.4" cy="14.9" r="1.05" fill="currentColor"/>''';

  // Clean offline Wi-Fi with diagonal slash
  static const String _bodyWifiOff = '''
<path d="M4.2 9.6A11.4 11.4 0 0 1 11.4 6.9M15.4 7.4A11.4 11.4 0 0 1 19.8 9.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M7.2 12.9A7.2 7.2 0 0 1 10.0 11.6M14.3 11.8A7.2 7.2 0 0 1 16.8 12.9" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<circle cx="12.0" cy="17.2" r="1.2" fill="currentColor"/>
<path d="M4.0 4.0L20.0 20.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 8 Col 9: Circular refresh sync arrows
  static const String _bodyReplay = '''
<path d="M19.2 10.2A7.5 7.5 0 0 0 6.4 6.8L4.8 8.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M4.8 4.8V8.4H8.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M4.8 13.8A7.5 7.5 0 0 0 17.6 17.2L19.2 15.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M19.2 19.2V15.6H15.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 3 Col 2: Clean beamed eighth notes
  static const String _bodyMusicNote = '''
<path d="M9.4 17.2V6.6L19.0 4.6V15.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="7.1" cy="17.2" r="2.3" stroke="currentColor" stroke-width="1.8"/>
<circle cx="16.7" cy="15.2" r="2.3" stroke="currentColor" stroke-width="1.8"/>''';

  // Row 1 Col 3: Clean circle with downward arrow
  static const String _bodyDownload = '''
<circle cx="12.0" cy="12.0" r="8.8" stroke="currentColor" stroke-width="1.8"/>
<path d="M12.0 8.0V15.8M8.8 12.8L12.0 16.0L15.2 12.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 1 Col 4: Clean share-up box
  static const String _bodyShare = '''
<path d="M12.0 14.5V4.2M8.4 7.6L12.0 4.0L15.6 7.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M5.2 11.4V17.4C5.2 18.6 6.15 19.6 7.35 19.6H16.65C17.85 19.6 18.8 18.6 18.8 17.4V11.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 12 Col 7: Clean circle with checkmark
  static const String _bodyCheckCircle = '''
<circle cx="12.0" cy="12.0" r="8.8" stroke="currentColor" stroke-width="1.8"/>
<path d="M8.4 12.1L10.8 14.5L15.7 9.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // ---------------------------------------------------------------------------
  // Utility & Player Controls
  // ---------------------------------------------------------------------------

  static const String _bodyAppearance = '''
<path d="M19.6 4.4A1.7 1.7 0 0 1 19.6 6.8L12.4 14.0A2.2 2.2 0 0 1 11.3 14.6L9.4 15.0L9.8 13.1C9.9 12.7 10.1 12.3 10.4 12.0L17.6 4.8A1.7 1.7 0 0 1 19.6 4.4Z" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M9.4 14.6C7.6 14.6 6.3 15.7 6.0 17.3C5.8 18.4 5.2 19.2 3.8 19.5C5.6 20.4 8.3 20.4 10.0 19.0C11.1 18.1 11.6 16.8 11.2 15.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 7 Col 10: 2x2 rounded grid
  static const String _bodyGenreCards = '''
<rect x="4.0" y="4.0" width="6.5" height="6.5" rx="1.6" stroke="currentColor" stroke-width="1.8"/>
<rect x="13.5" y="4.0" width="6.5" height="6.5" rx="1.6" stroke="currentColor" stroke-width="1.8"/>
<rect x="4.0" y="13.5" width="6.5" height="6.5" rx="1.6" stroke="currentColor" stroke-width="1.8"/>
<rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.6" stroke="currentColor" stroke-width="1.8"/>''';

  // Row 7 Col 8: Crisp monoline gear
  static const String _bodySettings = '''
<circle cx="12.0" cy="12.0" r="3.1" stroke="currentColor" stroke-width="1.8"/>
<path d="M19.4 15A1.6 1.6 0 0 0 19.7 16.8L19.8 16.9A1.8 1.8 0 0 1 17.2 19.5L17.1 19.4A1.6 1.6 0 0 0 15.3 19.1A1.6 1.6 0 0 0 14.3 20.6V20.8A1.8 1.8 0 0 1 10.7 20.8V20.7A1.6 1.6 0 0 0 9.7 19.2A1.6 1.6 0 0 0 7.9 19.5L7.8 19.6A1.8 1.8 0 1 1 5.2 17.0L5.3 16.9A1.6 1.6 0 0 0 5.6 15.1A1.6 1.6 0 0 0 4.1 14.1H3.8A1.8 1.8 0 0 1 3.8 10.5H3.9A1.6 1.6 0 0 0 5.4 9.5A1.6 1.6 0 0 0 5.1 7.7L5.0 7.6A1.8 1.8 0 1 1 7.6 5.0L7.7 5.1A1.6 1.6 0 0 0 9.5 5.4H9.6A1.6 1.6 0 0 0 10.5 3.9V3.8A1.8 1.8 0 0 1 14.1 3.8V3.9A1.6 1.6 0 0 0 15.1 5.4A1.6 1.6 0 0 0 16.9 5.1L17.0 5.0A1.8 1.8 0 1 1 19.6 7.6L19.5 7.7A1.6 1.6 0 0 0 19.2 9.5V9.6A1.6 1.6 0 0 0 20.7 10.5H20.9A1.8 1.8 0 0 1 20.9 14.1H20.8A1.6 1.6 0 0 0 19.4 15Z" stroke="currentColor" stroke-width="1.75" stroke-linejoin="round"/>''';

  // Row 4 Col 3: Speaker with two sound waves
  static const String _bodySound = '''
<path d="M4.0 9.5H7.5L12.0 5.5V18.5L7.5 14.5H4.0A1 1 0 0 1 3.0 13.5V10.5A1 1 0 0 1 4.0 9.5Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M15.6 9.1A4.2 4.2 0 0 1 15.6 14.9" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M18.4 6.8A7.4 7.4 0 0 1 18.4 17.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 4 Col 2: Speaker with one sound wave
  static const String _bodyVolumeLow = '''
<path d="M5.0 9.5H8.5L13.0 5.5V18.5L8.5 14.5H5.0A1 1 0 0 1 4.0 13.5V10.5A1 1 0 0 1 5.0 9.5Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M16.6 9.2A4.2 4.2 0 0 1 16.6 14.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 4 Col 1: Speaker muted with X
  static const String _bodyVolumeMute = '''
<path d="M4.0 9.5H7.5L12.0 5.5V18.5L7.5 14.5H4.0A1 1 0 0 1 3.0 13.5V10.5A1 1 0 0 1 4.0 9.5Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M16.0 9.6L20.4 14.4M20.4 9.6L16.0 14.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  static const String _bodyReduceMotion = '''
<circle cx="8.0" cy="12.0" r="3.2" stroke="currentColor" stroke-width="1.6"/>
<circle cx="14.5" cy="12.0" r="5.0" stroke="currentColor" stroke-width="1.8"/>''';

  // Row 10 Col 3: Clean stopwatch
  static const String _bodyTimer = '''
<circle cx="12.0" cy="13.5" r="7.2" stroke="currentColor" stroke-width="1.8"/>
<path d="M12.0 13.5V9.6M9.5 3.5H14.5M12.0 3.5V6.3M17.5 6.5L19.0 8.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Video camera outline
  static const String _bodyVideo = '''
<rect x="3.2" y="6.5" width="12.3" height="11.0" rx="2.4" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M15.5 10.3L20.6 7.5V16.5L15.5 13.7" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 4 Col 7: Studio speaker cabinet
  static const String _bodyAudioQuality = '''
<rect x="6.2" y="3.8" width="11.6" height="16.4" rx="2.2" stroke="currentColor" stroke-width="1.8"/>
<circle cx="12.0" cy="8.2" r="1.4" stroke="currentColor" stroke-width="1.7"/>
<circle cx="12.0" cy="14.6" r="2.8" stroke="currentColor" stroke-width="1.8"/>''';

  // Row 3 Col 10: Symmetrical audio waveform
  static const String _bodyAudioPulse = '''
<path d="M3.5 11.0V13.0M6.3 8.8V15.2M9.2 6.8V17.2M12.0 4.2V19.8M14.8 6.8V17.2M17.7 8.8V15.2M20.5 11.0V13.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 12 Col 6: Info circle
  static const String _bodyAbout = '''
<circle cx="12.0" cy="12.0" r="8.8" stroke="currentColor" stroke-width="1.8"/>
<path d="M12.0 11.2V16.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<circle cx="12.0" cy="8.1" r="1.05" fill="currentColor"/>''';

  // Clean key outline
  static const String _bodyKey = '''
<circle cx="8.2" cy="12.0" r="4.0" stroke="currentColor" stroke-width="1.8"/>
<path d="M12.2 12.0H20.0M16.6 12.0V15.2M19.4 12.0V14.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 7 Col 5: Clean user silhouette
  static const String _bodyAccount = '''
<circle cx="12.0" cy="8.2" r="3.6" stroke="currentColor" stroke-width="1.8"/>
<path d="M4.8 19.6C5.4 16.0 8.2 14.2 12.0 14.2C15.8 14.2 18.6 16.0 19.2 19.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 9 Col 1: Clean cloud outline
  static const String _bodyCloudStorage = '''
<path d="M7.2 18.0H16.8C19.0 18.0 20.6 16.5 20.6 14.4C20.6 12.5 19.3 11.0 17.5 10.8C17.0 7.7 14.4 5.6 11.3 5.6C8.1 5.6 5.6 7.9 5.3 11.0C4.0 11.6 3.4 12.8 3.4 14.3C3.4 16.4 5.0 18.0 7.2 18.0Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>''';

  // Row 9 Col 4: Cloud with check
  static const String _bodyCloudSync = '''
<path d="M7.2 18.0H16.8C19.0 18.0 20.6 16.5 20.6 14.4C20.6 12.5 19.3 11.0 17.5 10.8C17.0 7.7 14.4 5.6 11.3 5.6C8.1 5.6 5.6 7.9 5.3 11.0C4.0 11.6 3.4 12.8 3.4 14.3C3.4 16.4 5.0 18.0 7.2 18.0Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M9.4 13.0L11.2 14.8L14.8 11.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Clean QR matrix outline
  static const String _bodyQr = '''
<rect x="4.0" y="4.0" width="6.2" height="6.2" rx="1.4" stroke="currentColor" stroke-width="1.8"/>
<rect x="13.8" y="4.0" width="6.2" height="6.2" rx="1.4" stroke="currentColor" stroke-width="1.8"/>
<rect x="4.0" y="13.8" width="6.2" height="6.2" rx="1.4" stroke="currentColor" stroke-width="1.8"/>
<path d="M14.0 14.0H16.5V16.5H14.0Z" fill="currentColor"/>
<path d="M17.5 17.5H20.0V20.0H17.5Z" fill="currentColor"/>
<path d="M17.5 14.0H20.0M14.0 19.0H16.5" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 12 Col 5: Clean shield with check
  static const String _bodyShield = '''
<path d="M12.0 3.6L5.0 6.5V11.8C5.0 16.2 8.0 19.4 12.0 20.5C16.0 19.4 19.0 16.2 19.0 11.8V6.5L12.0 3.6Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M8.8 12.1L11.0 14.3L15.3 9.9" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyContrast = '''
<circle cx="12.0" cy="12.0" r="8.5" stroke="currentColor" stroke-width="1.8"/>
<path d="M12.0 3.5A8.5 8.5 0 0 1 12.0 20.5Z" fill="currentColor"/>''';

  // Row 9 Col 6: Clean phone outline
  static const String _bodyDevice = '''
<rect x="6.5" y="3.4" width="11.0" height="17.2" rx="2.4" stroke="currentColor" stroke-width="1.8"/>
<path d="M10.4 17.4H13.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 3 Col 5: Clean headphones outline
  static const String _bodyHeadphones = '''
<path d="M4.5 14.0V12.0A7.5 7.5 0 0 1 19.5 12.0V14.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<rect x="3.5" y="13.0" width="3.6" height="6.2" rx="1.6" stroke="currentColor" stroke-width="1.8"/>
<rect x="16.9" y="13.0" width="3.6" height="6.2" rx="1.6" stroke="currentColor" stroke-width="1.8"/>''';

  // Row 4 Col 4: Vertical equalizer bars
  static const String _bodyStats = '''
<path d="M5.0 18.5V13.0M9.5 18.5V8.5M14.5 18.5V5.5M19.0 18.5V11.0" stroke="currentColor" stroke-width="2.0" stroke-linecap="round"/>''';

  // Row 11 Col 7: Copy / clipboard outline
  static const String _bodyClipboard = '''
<rect x="5.4" y="5.6" width="13.2" height="14.6" rx="2.4" stroke="currentColor" stroke-width="1.8"/>
<rect x="8.8" y="3.5" width="6.4" height="3.6" rx="1.2" stroke="currentColor" stroke-width="1.8"/>
<path d="M8.8 11.4H15.2M8.8 15.0H13.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 12 Col 1: Clean padlock
  static const String _bodyLock = '''
<rect x="5.2" y="10.4" width="13.6" height="9.6" rx="2.6" stroke="currentColor" stroke-width="1.8"/>
<path d="M8.2 10.4V7.8A3.8 3.8 0 0 1 15.8 7.8V10.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // Row 3 Col 3: Clean vinyl disc
  static const String _bodyVinylDisc = '''
<circle cx="12.0" cy="12.0" r="8.8" stroke="currentColor" stroke-width="1.8"/>
<circle cx="12.0" cy="12.0" r="2.5" stroke="currentColor" stroke-width="1.8"/>
<path d="M7.6 8.6A5.8 5.8 0 0 1 11.6 6.2M16.4 15.4A5.8 5.8 0 0 1 12.4 17.8" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>''';

  static const String _bodyVinylLocked = '''
<circle cx="12.0" cy="12.0" r="8.4" stroke="currentColor" stroke-width="1.8" stroke-dasharray="4 3"/>
<path d="M5.4 5.4L18.6 18.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  // USB plug outline
  static const String _bodyUsbDac = '''
<rect x="7.2" y="8.5" width="9.6" height="8.0" rx="2.0" stroke="currentColor" stroke-width="1.8"/>
<path d="M9.0 8.5V4.8H15.0V8.5M12.0 16.5V20.5M10.8 11.5V13.5M13.2 11.5V13.5" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  static const String _bodyBitPerfect = '''
<path d="M12.0 3.6L19.0 7.6V16.4L12.0 20.4L5.0 16.4V7.6L12.0 3.6Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M8.8 12.1L11.0 14.3L15.4 9.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 11 Col 10: Image / cover art frame
  static const String _bodyCoverSync = '''
<rect x="3.6" y="4.6" width="16.8" height="14.8" rx="2.4" stroke="currentColor" stroke-width="1.8"/>
<circle cx="9.0" cy="9.6" r="1.4" stroke="currentColor" stroke-width="1.6"/>
<path d="M4.6 17.0L9.4 12.4L12.8 15.8L15.6 13.2L19.6 17.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // ---------------------------------------------------------------------------
  // FX Macro monoline symbols
  // ---------------------------------------------------------------------------

  static const String _bodyFxNormal = '''
<circle cx="12.0" cy="12.0" r="8.4" stroke="currentColor" stroke-width="1.8"/>
<path d="M7.4 12.0H9.6L11.0 8.6L13.0 15.4L14.4 12.0H16.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyFxSlowed = '''
<circle cx="12.0" cy="12.0" r="8.4" stroke="currentColor" stroke-width="1.8"/>
<path d="M12.0 7.6V12.2L15.2 14.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 6 Col 9: Lightning bolt
  static const String _bodyFxNightcore = '''
<path d="M13.2 3.5L6.0 13.2H11.5L10.8 20.5L18.0 10.8H12.5L13.2 3.5Z" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Row 7 Col 4: Spatial globe
  static const String _bodyFxSpatial = '''
<circle cx="12.0" cy="12.0" r="8.6" stroke="currentColor" stroke-width="1.8"/>
<ellipse cx="12.0" cy="12.0" rx="3.8" ry="8.6" stroke="currentColor" stroke-width="1.7"/>
<path d="M3.6 9.2H20.4M3.6 14.8H20.4" stroke="currentColor" stroke-width="1.7"/>''';

  static const String _bodyFxUnderwater = '''
<path d="M12.0 4.0C12.0 4.0 6.0 10.6 6.0 14.4A6.0 6.0 0 0 0 18.0 14.4C18.0 10.6 12.0 4.0 12.0 4.0Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>''';

  static const String _bodyFxBathroom = '''
<rect x="4.4" y="4.4" width="15.2" height="15.2" rx="3.2" stroke="currentColor" stroke-width="1.8"/>
<path d="M8.4 15.0A3.8 3.8 0 0 1 15.6 15.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<circle cx="12.0" cy="10.0" r="1.6" stroke="currentColor" stroke-width="1.7"/>''';

  // ---------------------------------------------------------------------------
  // Complete TyfsIconGlyph -> Monoline mapping
  // ---------------------------------------------------------------------------

  static const Map<TyfsIconGlyph, String> _kTyfsBodies =
      <TyfsIconGlyph, String>{
    TyfsIconGlyph.bentoHome: _bodyHome,
    TyfsIconGlyph.search: _bodySearch,
    TyfsIconGlyph.radioWave: _bodyRadio,
    TyfsIconGlyph.slidersDeck: _bodySliders,
    TyfsIconGlyph.help: '''
<circle cx="12.0" cy="12.0" r="8.8" stroke="currentColor" stroke-width="1.8"/>
<path d="M9.6 9.4C9.6 8.1 10.7 7.2 12.0 7.2C13.3 7.2 14.4 8.1 14.4 9.3C14.4 10.4 13.6 11.0 12.8 11.5C12.2 11.9 12.0 12.3 12.0 13.1" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<circle cx="12.0" cy="16.2" r="1.05" fill="currentColor"/>''',
    TyfsIconGlyph.chevronLeft: '''
<path d="M14.8 6.0L8.8 12.0L14.8 18.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronRight: '''
<path d="M9.2 6.0L15.2 12.0L9.2 18.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronDown: '''
<path d="M6.0 9.2L12.0 15.2L18.0 9.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.arrowUpRight: '''
<path d="M6.8 17.2L17.2 6.8M10.2 6.8H17.2V13.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''',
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
<path d="M12.0 4.6V19.4M4.6 12.0H19.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''',
    TyfsIconGlyph.queue: _bodyQueue,
    TyfsIconGlyph.lyrics: _bodyLyrics,
    TyfsIconGlyph.folderMusic: _bodyFolderMusic,
    TyfsIconGlyph.wifiOff: _bodyWifiOff,
    TyfsIconGlyph.refresh: _bodyReplay,
    TyfsIconGlyph.musicNote: _bodyMusicNote,
    // Row 1 Col 8: Clean trash bin
    TyfsIconGlyph.trash: '''
<path d="M4.8 6.8H19.2M9.2 4.2H14.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M6.8 6.8L7.6 18.2C7.7 19.2 8.5 19.9 9.5 19.9H14.5C15.5 19.9 16.3 19.2 16.4 18.2L17.2 6.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M10.2 10.6V16.0M13.8 10.6V16.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''',
    TyfsIconGlyph.repeat: _bodyRepeat,
    TyfsIconGlyph.repeatOne: _bodyRepeatOne,
    // Row 11 Col 7: Clean copy sheets
    TyfsIconGlyph.copy: '''
<rect x="8.8" y="8.4" width="11.0" height="11.4" rx="2.2" stroke="currentColor" stroke-width="1.8"/>
<path d="M6.4 15.6H5.8C4.7 15.6 3.8 14.7 3.8 13.6V5.8C3.8 4.7 4.7 3.8 5.8 3.8H13.4C14.5 3.8 15.4 4.7 15.4 5.8V6.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''',
    TyfsIconGlyph.close: '''
<path d="M6.2 6.2L17.8 17.8M17.8 6.2L6.2 17.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''',
    TyfsIconGlyph.libraryStack: _bodyLibraryStack,
    TyfsIconGlyph.download: _bodyDownload,
    TyfsIconGlyph.checkCircle: _bodyCheckCircle,
    TyfsIconGlyph.share: _bodyShare,
  };

  // ---------------------------------------------------------------------------
  // Complete UI SVG Asset -> Monoline mapping
  // ---------------------------------------------------------------------------

  static const Map<String, String> _kAssetBodies = <String, String>{
    'assets/icons/tyfs_play.svg': _bodyPlay,
    'assets/icons/tyfs_pause.svg': _bodyPause,
    'assets/icons/tyfs_heart.svg': _bodyHeart,
    'assets/icons/tyfs_heart_filled.svg': _bodyHeartFilled,
    'assets/icons/nav_radio.svg': _bodyRadio,
    'assets/icons/nav_library.svg': _bodyLibraryStack,
    'assets/icons/live_radio.svg': _bodyRadio,
    'assets/icons/cover_sync.svg': _bodyCoverSync,
    'assets/icons/local_tracks.svg': _bodyMusicNote,
    'assets/icons/local_albums.svg': _bodyVinylDisc,
    'assets/icons/local_artists.svg': _bodyAccount,
    'assets/icons/local_folders.svg': _bodyFolderMusic,
    'assets/icons/lib_liked.svg': _bodyHeart,
    'assets/icons/lib_downloads.svg': _bodyDownload,
    'assets/icons/lib_device.svg': _bodyFolderMusic,
    'assets/icons/lib_playlists.svg': _bodyQueue,
    'assets/icons/jigg_about.svg': _bodyAbout,
    'assets/icons/jigg_access_code.svg': _bodyKey,
    'assets/icons/jigg_account_settings.svg': _bodyAccount,
    'assets/icons/jigg_appearance.svg': _bodyAppearance,
    'assets/icons/jigg_genre_cards.svg': _bodyGenreCards,
    'assets/icons/jigg_clipboard_paste.svg': _bodyClipboard,
    'assets/icons/jigg_cloud_storage.svg': _bodyCloudStorage,
    'assets/icons/jigg_cloud_sync.svg': _bodyCloudSync,
    'assets/icons/jigg_contrast.svg': _bodyContrast,
    'assets/icons/jigg_device.svg': _bodyDevice,
    'assets/icons/jigg_headphones.svg': _bodyHeadphones,
    'assets/icons/jigg_heart.svg': _bodyHeart,
    'assets/icons/jigg_lab.svg': _bodySliders,
    'assets/icons/jigg_moon.svg': _bodyMoon,
    'assets/icons/jigg_motion.svg': _bodyReduceMotion,
    'assets/icons/jigg_offline.svg': _bodyWifiOff,
    'assets/icons/jigg_qr_code.svg': _bodyQr,
    'assets/icons/jigg_quality.svg': _bodyAudioQuality,
    'assets/icons/jigg_radio.svg': _bodyRadio,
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
    'assets/icons/fx/normal.svg': _bodyFxNormal,
    'assets/icons/fx/slowed_reverb.svg': _bodyFxSlowed,
    'assets/icons/fx/slowed_reverb_v2.svg': _bodyFxSlowed,
    'assets/icons/fx/nightcore.svg': _bodyFxNightcore,
    'assets/icons/fx/nightcore_v2.svg': _bodyFxNightcore,
    'assets/icons/fx/spatial_8d.svg': _bodyFxSpatial,
    'assets/icons/fx/spatial_8d_slowed.svg': _bodyFxSpatial,
    'assets/icons/fx/spatial_8d_nightcore.svg': _bodyFxSpatial,
    'assets/icons/fx/underwater.svg': _bodyFxUnderwater,
    'assets/icons/fx/party_bathroom.svg': _bodyFxBathroom,
  };

  // ---------------------------------------------------------------------------
  // Complete VinylPlayerGlyph -> Monoline mapping
  // ---------------------------------------------------------------------------

  static const Map<VinylPlayerGlyph, String> _kVinylBodies =
      <VinylPlayerGlyph, String>{
    VinylPlayerGlyph.appearance: _bodyAppearance,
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
    VinylPlayerGlyph.bitPerfect: _bodyBitPerfect,
  };

  // ---------------------------------------------------------------------------
  // Dedicated Account Settings monoline glyphs
  // ---------------------------------------------------------------------------

  static const Map<AetherAccountGlyph, String> _kAccountBodies =
      <AetherAccountGlyph, String>{
    AetherAccountGlyph.displayName: _bodyAccount,
    AetherAccountGlyph.email: '''
<rect x="3.5" y="5.8" width="17.0" height="12.4" rx="2.2" stroke="currentColor" stroke-width="1.8"/>
<path d="M4.8 7.4L12.0 12.8L19.2 7.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    AetherAccountGlyph.verified: _bodyCheckCircle,
    AetherAccountGlyph.unverified: '''
<rect x="3.5" y="5.8" width="17.0" height="12.4" rx="2.2" stroke="currentColor" stroke-width="1.8"/>
<path d="M4.8 7.4L12.0 12.8L19.2 7.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="19.0" cy="6.0" r="2.0" fill="currentColor"/>''',
    AetherAccountGlyph.password: _bodyLock,
    AetherAccountGlyph.devices: '''
<rect x="3.6" y="5.2" width="12.0" height="10.0" rx="2.0" stroke="currentColor" stroke-width="1.8"/>
<path d="M7.2 18.2H11.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<rect x="13.4" y="9.2" width="7.0" height="10.6" rx="1.8" stroke="currentColor" stroke-width="1.8"/>''',
    AetherAccountGlyph.reauth: _bodyShield,
    AetherAccountGlyph.cloudPull: '''
<path d="M7.5 17.5H6.2A3.7 3.7 0 0 1 5.8 10.1A5.5 5.5 0 0 1 16.5 8.8A3.8 3.8 0 0 1 17.8 16.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M12.0 12.0V19.0M9.4 16.5L12.0 19.1L14.6 16.5" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    AetherAccountGlyph.exportJson: _bodyShare,
    AetherAccountGlyph.clearLocal: '''
<path d="M5.4 19.0L10.3 14.1M13.5 5.0L18.9 10.4L13.1 16.2C11.9 17.4 9.95 17.4 8.75 16.2L7.7 15.15C6.5 13.95 6.5 12.0 7.7 10.8L13.5 5.0Z" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    AetherAccountGlyph.signOut: '''
<path d="M10.4 19.4H6.6C5.3 19.4 4.2 18.3 4.2 17.0V7.0C4.2 5.7 5.3 4.6 6.6 4.6H10.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M10.6 12.0H19.4M16.0 8.5L19.6 12.0L16.0 15.5" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''',
    AetherAccountGlyph.signOutAll: '''
<path d="M12.0 4.0V11.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M7.2 6.7A7.6 7.6 0 1 0 16.8 6.7" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''',
    AetherAccountGlyph.resendMail: '''
<path d="M4.0 11.4L19.8 4.4L15.2 19.6L11.6 13.4L4.0 11.4Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
<path d="M19.5 4.7L11.6 13.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''',
    AetherAccountGlyph.deleteBin: '''
<path d="M4.8 6.8H19.2M9.2 4.2H14.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<path d="M6.8 6.8L7.6 18.2C7.7 19.2 8.5 19.9 9.5 19.9H14.5C15.5 19.9 16.3 19.2 16.4 18.2L17.2 6.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M10.2 10.6V16.0M13.8 10.6V16.0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''',
    AetherAccountGlyph.editPencil: '''
<path d="M14.8 5.2L18.8 9.2L9.2 18.8H5.2V14.8L14.8 5.2Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>''',
    AetherAccountGlyph.arrowForward: '''
<path d="M5.2 12.0H18.8M13.6 6.8L18.8 12.0L13.6 17.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''',
  };
}
