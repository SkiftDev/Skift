import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/player/widgets/vinyl_player_svg_icons.dart';
import 'tyfs_icons.dart';

/// Crisp monochrome streaming-studio icon family ("Studio"):
/// solid filled transport controls paired with clean 1.85px rounded-cap/join
/// outline glyphs that adapt automatically to any foreground color.
class StudioIcons {
  const StudioIcons._();

  static String _wrap(String body) =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">$body</svg>';

  /// Builds a Studio SVG widget for a [TyfsIconGlyph].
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

  /// Builds a Studio SVG widget for a registered UI SVG asset path, or returns
  /// `null` for brand/third-party assets that must keep their original artwork.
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

  /// Builds a Studio SVG widget for a [VinylPlayerGlyph].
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

  /// Returns true if [assetPath] has a Studio icon variant.
  static bool supportsAsset(String assetPath) =>
      _kAssetBodies.containsKey(assetPath);

  /// Exposes raw Studio SVG markup for a [TyfsIconGlyph].
  static String markupForTyfsGlyph(TyfsIconGlyph glyph) =>
      _wrap(_kTyfsBodies[glyph]!);

  /// Exposes raw Studio SVG markup for a UI asset path, or null if unsupported.
  static String? markupForAsset(String assetPath) {
    final body = _kAssetBodies[assetPath];
    if (body == null) return null;
    return _wrap(body);
  }

  /// Exposes raw Studio SVG markup for a [VinylPlayerGlyph].
  static String markupForVinylGlyph(VinylPlayerGlyph glyph) =>
      _wrap(_kVinylBodies[glyph]!);

  // ---------------------------------------------------------------------------
  // Canonical Studio primitives (solid transport + crisp 1.85px linework)
  // ---------------------------------------------------------------------------

  // Clean house outline (row 2 col 5)
  static const String _bodyHome = '''
<path d="M4.2 10.6L12 4.2L19.8 10.6V18.8C19.8 19.6 19.2 20.2 18.4 20.2H14.6V14.6H9.4V20.2H5.6C4.8 20.2 4.2 19.6 4.2 18.8V10.6Z" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Library 3-spine stack
  static const String _bodyLibraryStack = '''
<path d="M5 4.8V19.2M9.5 4.8V19.2M14.2 5.4L18.8 18.8" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Crisp globe outline (row 1 col 7)
  static const String _bodyGlobe = '''
<circle cx="12" cy="12" r="8.2" stroke="currentColor" stroke-width="1.85"/>
<ellipse cx="12" cy="12" rx="3.8" ry="8.2" stroke="currentColor" stroke-width="1.75"/>
<path d="M4.2 12H19.8" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"/>''';

  // Horizontal 3-bar sliders with open circle knobs (row 1 col 6)
  static const String _bodySliders = '''
<path d="M4 6.5H13.5M17.5 6.5H20" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<circle cx="15.5" cy="6.5" r="2" stroke="currentColor" stroke-width="1.85"/>
<path d="M4 12H7.5M11.5 12H20" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<circle cx="9.5" cy="12" r="2" stroke="currentColor" stroke-width="1.85"/>
<path d="M4 17.5H12.5M16.5 17.5H20" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<circle cx="14.5" cy="17.5" r="2" stroke="currentColor" stroke-width="1.85"/>''';

  // Clean search magnifier (row 2 col 3)
  static const String _bodySearch = '''
<circle cx="10.8" cy="10.8" r="6.4" stroke="currentColor" stroke-width="1.85"/>
<path d="M15.5 15.5L19.8 19.8" stroke="currentColor" stroke-width="1.95" stroke-linecap="round"/>''';

  // Clean heart outline (row 2 col 4)
  static const String _bodyHeart = '''
<path d="M12 19.6C12 19.6 4.4 14.8 4.4 9.2C4.4 6.6 6.4 4.8 8.8 4.8C10.3 4.8 11.4 5.5 12 6.6C12.6 5.5 13.7 4.8 15.2 4.8C17.6 4.8 19.6 6.6 19.6 9.2C19.6 14.8 12 19.6 12 19.6Z" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Solid filled heart
  static const String _bodyHeartFilled = '''
<path d="M12 20.0C12 20.0 4.0 14.9 4.0 9.1C4.0 6.3 6.2 4.3 8.8 4.3C10.3 4.3 11.4 5.1 12 6.3C12.6 5.1 13.7 4.3 15.2 4.3C17.8 4.3 20.0 6.3 20.0 9.1C20.0 14.9 12 20.0 12 20.0Z" fill="currentColor"/>''';

  // Solid filled play triangle (row 1 col 2)
  static const String _bodyPlay = '''
<path d="M6.8 4.8C6.8 4.1 7.6 3.7 8.2 4.1L19.2 11.3C19.7 11.6 19.7 12.4 19.2 12.7L8.2 19.9C7.6 20.3 6.8 19.9 6.8 19.2V4.8Z" fill="currentColor"/>''';

  // Solid filled pause bars
  static const String _bodyPause = '''
<rect x="6.0" y="4.5" width="4.4" height="15.0" rx="1.3" fill="currentColor"/>
<rect x="13.6" y="4.5" width="4.4" height="15.0" rx="1.3" fill="currentColor"/>''';

  // Solid filled skip next (row 1 col 3)
  static const String _bodySkipNext = '''
<path d="M5.2 5.4C5.2 4.7 6.0 4.3 6.6 4.7L15.4 11.3C15.9 11.7 15.9 12.3 15.4 12.7L6.6 19.3C6.0 19.7 5.2 19.3 5.2 18.6V5.4Z" fill="currentColor"/>
<rect x="16.4" y="4.6" width="2.8" height="14.8" rx="1.1" fill="currentColor"/>''';

  // Solid filled skip previous (row 1 col 1)
  static const String _bodySkipPrevious = '''
<rect x="4.8" y="4.6" width="2.8" height="14.8" rx="1.1" fill="currentColor"/>
<path d="M18.8 5.4C18.8 4.7 18.0 4.3 17.4 4.7L8.6 11.3C8.1 11.7 8.1 12.3 8.6 12.7L17.4 19.3C18.0 19.7 18.8 19.3 18.8 18.6V5.4Z" fill="currentColor"/>''';

  // Solid filled rewind & forward
  static const String _bodyRewind10 = '''
<path d="M11.6 6.2L4.2 12L11.6 17.8V6.2Z" fill="currentColor"/>
<path d="M19.4 6.2L12.0 12L19.4 17.8V6.2Z" fill="currentColor"/>''';

  static const String _bodyForward10 = '''
<path d="M4.6 6.2L12.0 12L4.6 17.8V6.2Z" fill="currentColor"/>
<path d="M12.4 6.2L19.8 12L12.4 17.8V6.2Z" fill="currentColor"/>''';

  // Clean queue lines with eighth note (row 2 col 1)
  static const String _bodyQueue = '''
<path d="M4.2 6.8H18.2M4.2 11.4H13.4M4.2 16.0H10.8" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<path d="M16.4 16.8V10.6L19.6 11.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="14.6" cy="17.2" r="2.0" stroke="currentColor" stroke-width="1.8"/>''';

  // Clean speech bubble outline (row 2 col 11)
  static const String _bodyLyrics = '''
<path d="M12 4.6C16.6 4.6 20.2 7.6 20.2 11.4C20.2 15.2 16.6 18.2 12 18.2C10.5 18.2 9.1 17.9 7.8 17.3L4.4 19.0L5.5 15.6C4.4 14.4 3.8 13.0 3.8 11.4C3.8 7.6 7.4 4.6 12 4.6Z" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Clean download downward arrow (row 1 col 4)
  static const String _bodyDownload = '''
<path d="M12 4.4V17.4M7.0 12.8L12 17.8L17.0 12.8" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  // iOS-style share box with upward arrow (row 1 col 5)
  static const String _bodyShare = '''
<path d="M12 4.2V14.6M8.2 8.0L12 4.2L15.8 8.0" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M7.6 11.2H6.4C5.3 11.2 4.6 12.0 4.6 13.0V18.0C4.6 19.0 5.3 19.8 6.4 19.8H17.6C18.7 19.8 19.4 19.0 19.4 18.0V13.0C19.4 12.0 18.7 11.2 17.6 11.2H16.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Spotify Connect-style monitor + speaker cabinet icon
  static const String _bodyCast = '''
<path d="M9.6 6.2H5.8C4.7 6.2 3.8 7.1 3.8 8.2V14.2C3.8 15.3 4.7 16.2 5.8 16.2H9.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M7.2 19.0H9.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<rect x="12.0" y="5.0" width="8.2" height="14.0" rx="2.1" stroke="currentColor" stroke-width="1.85"/>
<circle cx="16.1" cy="8.5" r="1.0" fill="currentColor"/>
<circle cx="16.1" cy="14.2" r="2.2" stroke="currentColor" stroke-width="1.85"/>''';

  // Clean repeat arrows (row 1 col 8)
  static const String _bodyRepeat = '''
<path d="M17.4 7.2H8.0C5.6 7.2 4.0 8.8 4.0 11.2M15.2 4.8L17.8 7.2L15.2 9.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M6.6 16.8H16.0C18.4 16.8 20.0 15.2 20.0 12.8M8.8 14.4L6.2 16.8L8.8 19.2" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyRepeatOne = '''
<path d="M17.4 7.2H8.0C5.6 7.2 4.0 8.8 4.0 11.2M15.2 4.8L17.8 7.2L15.2 9.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M6.6 16.8H16.0C18.4 16.8 20.0 15.2 20.0 12.8M8.8 14.4L6.2 16.8L8.8 19.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M11.3 10.4L12.3 9.7V14.3" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Clean shuffle cross arrows (row 2 col 8)
  static const String _bodyShuffle = '''
<path d="M4.2 7.6H7.6C9.2 7.6 10.3 8.8 12.0 11.8C13.7 14.8 14.8 16.4 16.4 16.4H19.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<path d="M4.2 16.4H7.6C9.2 16.4 10.3 15.2 12.0 12.2C13.7 9.2 14.8 7.6 16.4 7.6H19.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<path d="M17.2 5.4L19.6 7.6L17.2 9.8M17.2 14.2L19.6 16.4L17.2 18.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Clean speaker + sound arcs (row 2 col 9)
  static const String _bodySound = '''
<path d="M4.4 9.8H7.8L12.8 5.6V18.4L7.8 14.2H4.4V9.8Z" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/>
<path d="M16.0 9.4C17.2 10.8 17.2 13.2 16.0 14.6M18.4 7.4C20.4 9.8 20.4 14.2 18.4 16.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  static const String _bodyVolumeLow = '''
<path d="M4.8 9.8H8.2L13.2 5.6V18.4L8.2 14.2H4.8V9.8Z" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/>
<path d="M16.4 9.4C17.6 10.8 17.6 13.2 16.4 14.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  static const String _bodyVolumeMute = '''
<path d="M4.4 9.8H7.6L12.4 5.8V18.2L7.6 14.2H4.4V9.8Z" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/>
<path d="M16.2 9.6L19.8 14.4M19.8 9.6L16.2 14.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  // Beamed eighth notes with sparkle (row 2 col 7)
  static const String _bodyMusicNote = '''
<path d="M9.0 16.6V7.6L16.4 5.8V14.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="7.0" cy="17.2" r="2.1" stroke="currentColor" stroke-width="1.85"/>
<circle cx="14.4" cy="15.2" r="2.1" stroke="currentColor" stroke-width="1.85"/>
<path d="M18.6 4.0V7.2M17.0 5.6H20.2" stroke="currentColor" stroke-width="1.65" stroke-linecap="round"/>''';

  // Crisp image-plus / appearance (row 2 col 12)
  static const String _bodyAppearance = '''
<rect x="4.0" y="5.6" width="14.4" height="14.4" rx="2.4" stroke="currentColor" stroke-width="1.85"/>
<path d="M4.4 16.2L8.4 12.2L11.6 15.2L14.2 12.8L18.2 16.6" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M18.8 3.6V7.2M17.0 5.4H20.6" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"/>''';

  // Clean bell outline (row 1 col 11)
  static const String _bodyBell = '''
<path d="M18.0 15.8V10.6C18.0 7.4 15.4 4.8 12.0 4.8C8.6 4.8 6.0 7.4 6.0 10.6V15.8L4.2 17.8H19.8L18.0 15.8Z" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M10.2 19.4C10.7 20.1 11.3 20.4 12.0 20.4C12.7 20.4 13.3 20.1 13.8 19.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  static const String _bodyMoreVertical = '''
<circle cx="12" cy="5.6" r="1.45" fill="currentColor"/>
<circle cx="12" cy="12.0" r="1.45" fill="currentColor"/>
<circle cx="12" cy="18.4" r="1.45" fill="currentColor"/>''';

  static const String _bodyMoreHorizontal = '''
<circle cx="5.6" cy="12" r="1.45" fill="currentColor"/>
<circle cx="12.0" cy="12" r="1.45" fill="currentColor"/>
<circle cx="18.4" cy="12" r="1.45" fill="currentColor"/>''';

  static const String _bodyFolderMusic = '''
<path d="M3.8 7.6C3.8 6.4 4.8 5.4 6.0 5.4H9.6L11.4 7.2H18.0C19.2 7.2 20.2 8.2 20.2 9.4V16.8C20.2 18.0 19.2 19.0 18.0 19.0H6.0C4.8 19.0 3.8 18.0 3.8 16.8V7.6Z" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/>
<path d="M10.6 15.2V11.0L14.8 10.2V14.2" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="9.4" cy="15.4" r="1.25" fill="currentColor"/>
<circle cx="13.6" cy="14.4" r="1.25" fill="currentColor"/>''';

  static const String _bodyHeadphones = '''
<path d="M4.8 13.6C4.8 9.2 8.0 5.6 12.0 5.6C16.0 5.6 19.2 9.2 19.2 13.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<rect x="4.0" y="12.6" width="3.4" height="6.2" rx="1.6" stroke="currentColor" stroke-width="1.85"/>
<rect x="16.6" y="12.6" width="3.4" height="6.2" rx="1.6" stroke="currentColor" stroke-width="1.85"/>''';

  static const String _bodySettings = '''
<circle cx="12" cy="12" r="3.0" stroke="currentColor" stroke-width="1.85"/>
<path d="M12 4.0L13.3 5.8L15.6 5.4L16.0 7.6L18.2 8.6L17.4 10.8L19.0 12.6L17.2 14.2L17.4 16.6L15.2 17.0L13.8 19.0L12.0 17.8L10.2 19.0L8.8 17.0L6.6 16.6L6.8 14.2L5.0 12.6L6.6 10.8L5.8 8.6L8.0 7.6L8.4 5.4L10.7 5.8L12 4.0Z" stroke="currentColor" stroke-width="1.75" stroke-linejoin="round"/>''';

  static const String _bodyDiamond = '''
<path d="M12 3.8C12.7 8.8 15.2 11.3 20.2 12.0C15.2 12.7 12.7 15.2 12 20.2C11.3 15.2 8.8 12.7 3.8 12.0C8.8 11.3 11.3 8.8 12 3.8Z" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/>''';

  static const String _bodyMoon = '''
<path d="M15.8 4.4C11.6 4.8 8.4 8.2 8.4 12.4C8.4 16.6 11.8 20.0 16.0 20.0C17.2 20.0 18.4 19.7 19.4 19.2C17.8 20.6 15.7 21.4 13.4 21.4C8.6 21.4 4.8 17.6 4.8 12.8C4.8 8.0 8.6 4.2 13.4 4.2C14.2 4.2 15.0 4.3 15.8 4.4Z" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/>''';

  static const String _bodySun = '''
<circle cx="12" cy="12" r="4.2" stroke="currentColor" stroke-width="1.85"/>
<path d="M12 3.4V5.4M12 18.6V20.6M3.4 12H5.4M18.6 12H20.6M5.9 5.9L7.3 7.3M16.7 16.7L18.1 18.1M18.1 5.9L16.7 7.3M7.3 16.7L5.9 18.1" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  static const String _bodyCloud = '''
<path d="M7.2 18.0H17.2C19.4 18.0 21.0 16.3 21.0 14.2C21.0 12.2 19.6 10.6 17.7 10.3C17.0 7.4 14.4 5.4 11.4 5.4C8.1 5.4 5.4 7.9 5.1 11.1C3.8 11.7 3.0 13.0 3.0 14.4C3.0 16.4 4.8 18.0 7.2 18.0Z" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/>''';

  static const String _bodyShield = '''
<path d="M12 3.4L19.2 6.2V11.6C19.2 15.8 16.0 19.2 12 20.6C8.0 19.2 4.8 15.8 4.8 11.6V6.2L12 3.4Z" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/>
<path d="M9.0 11.8L11.1 13.9L15.2 9.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyStats = '''
<path d="M5.4 18.6V13.0M12.0 18.6V5.4M18.6 18.6V9.2" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"/>''';

  static const String _bodyTimer = '''
<path d="M9.6 3.6H14.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<circle cx="12" cy="13.2" r="7.2" stroke="currentColor" stroke-width="1.85"/>
<path d="M12 9.4V13.2L14.8 14.8" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyReplay = '''
<path d="M18.4 12.2C18.4 15.7 15.5 18.6 12.0 18.6C8.5 18.6 5.6 15.7 5.6 12.2C5.6 8.7 8.5 5.8 12.0 5.8C14.0 5.8 15.8 6.7 17.0 8.1" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<path d="M17.2 4.6V8.6H13.2" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyDevice = '''
<rect x="6.4" y="3.4" width="11.2" height="17.2" rx="2.6" stroke="currentColor" stroke-width="1.85"/>
<path d="M10.2 17.4H13.8" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  static const String _bodyVideo = '''
<rect x="3.4" y="5.4" width="17.2" height="13.2" rx="3.0" stroke="currentColor" stroke-width="1.85"/>
<path d="M10.2 9.0L15.4 12.0L10.2 15.0V9.0Z" fill="currentColor"/>''';

  static const String _bodyWifiOff = '''
<path d="M4.6 9.4C8.6 5.8 15.4 5.8 19.4 9.4M7.6 12.8C10.0 10.6 14.0 10.6 16.4 12.8" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<circle cx="12" cy="16.6" r="1.4" fill="currentColor"/>
<path d="M4.8 4.8L19.2 19.2" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  static const String _bodyLock = '''
<path d="M8.6 10.6V7.8C8.6 5.8 10.1 4.2 12.0 4.2C13.9 4.2 15.4 5.8 15.4 7.8V10.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<rect x="5.4" y="10.6" width="13.2" height="9.4" rx="2.4" stroke="currentColor" stroke-width="1.85"/>
<circle cx="12" cy="15.2" r="1.35" fill="currentColor"/>''';

  static const String _bodyContrast = '''
<circle cx="12" cy="12" r="8.2" stroke="currentColor" stroke-width="1.85"/>
<path d="M12 3.8A8.2 8.2 0 0 1 12 20.2V3.8Z" fill="currentColor"/>''';

  static const String _bodyAccount = '''
<circle cx="12" cy="8.0" r="3.6" stroke="currentColor" stroke-width="1.85"/>
<path d="M5.2 19.4C5.8 15.8 8.6 14.0 12.0 14.0C15.4 14.0 18.2 15.8 18.8 19.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  static const String _bodyQr = '''
<rect x="4.0" y="4.0" width="6.4" height="6.4" rx="1.4" stroke="currentColor" stroke-width="1.85"/>
<rect x="13.6" y="4.0" width="6.4" height="6.4" rx="1.4" stroke="currentColor" stroke-width="1.85"/>
<rect x="4.0" y="13.6" width="6.4" height="6.4" rx="1.4" stroke="currentColor" stroke-width="1.85"/>
<path d="M14.2 14.2H16.6V16.6H14.2Z" fill="currentColor"/>
<path d="M17.8 17.8H20.0V20.0H17.8Z" fill="currentColor"/>''';

  static const String _bodyKey = '''
<circle cx="8.4" cy="12" r="4.0" stroke="currentColor" stroke-width="1.85"/>
<path d="M12.4 12H20.0M17.0 12V15.2M19.8 12V14.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  static const String _bodyClipboard = '''
<rect x="5.4" y="5.6" width="13.2" height="14.8" rx="2.4" stroke="currentColor" stroke-width="1.85"/>
<rect x="8.8" y="3.6" width="6.4" height="3.2" rx="1.2" stroke="currentColor" stroke-width="1.75"/>
<path d="M8.6 11.4H15.4M8.6 15.0H13.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  static const String _bodyVinylDisc = '''
<circle cx="12" cy="12" r="8.2" stroke="currentColor" stroke-width="1.85"/>
<circle cx="12" cy="12" r="2.6" stroke="currentColor" stroke-width="1.85"/>''';

  static const String _bodyVinylLocked = '''
<circle cx="12" cy="12" r="8.0" stroke="currentColor" stroke-width="1.85" stroke-dasharray="4 3"/>
<path d="M5.4 5.4L18.6 18.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''';

  static const String _bodyUsbDac = '''
<rect x="6.4" y="6.4" width="11.2" height="11.2" rx="2.2" stroke="currentColor" stroke-width="1.85"/>
<path d="M9.2 12H10.6L11.6 9.6L12.8 14.4L13.8 12H15.0" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M9.6 3.4V5.6M14.4 3.4V5.6M9.6 18.4V20.6M14.4 18.4V20.6M3.4 9.6H5.6M3.4 14.4H5.6M18.4 9.6H20.6M18.4 14.4H20.6" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>''';

  static const String _bodyAudioPulse = '''
<path d="M4.2 10.0V14.0M8.1 7.2V16.8M12.0 4.6V19.4M15.9 7.6V16.4M19.8 10.0V14.0" stroke="currentColor" stroke-width="1.95" stroke-linecap="round"/>''';

  static const String _bodyCoverSync = '''
<circle cx="12" cy="12" r="7.8" stroke="currentColor" stroke-width="1.85" stroke-dasharray="34 7"/>
<circle cx="12" cy="12" r="2.6" stroke="currentColor" stroke-width="1.8"/>
<path d="M16.0 5.8L19.0 5.4L18.4 8.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyCheckCircle = '''
<circle cx="12" cy="12" r="8.2" stroke="currentColor" stroke-width="1.85"/>
<path d="M8.4 12.2L10.8 14.6L15.8 9.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>''';

  // ---------------------------------------------------------------------------
  // Complete TyfsIconGlyph -> Studio mapping
  // ---------------------------------------------------------------------------

  static const String _bodyGenreCards = '''
<rect x="3.8" y="3.8" width="7.4" height="9.8" rx="2.1" stroke="currentColor" stroke-width="1.8"/>
<rect x="12.8" y="3.8" width="7.4" height="5.8" rx="1.9" stroke="currentColor" stroke-width="1.8"/>
<rect x="3.8" y="15.2" width="7.4" height="5.0" rx="1.8" stroke="currentColor" stroke-width="1.8"/>
<rect x="12.8" y="11.2" width="7.4" height="9.0" rx="2.1" stroke="currentColor" stroke-width="1.8"/>
<circle cx="7.5" cy="8.7" r="1.2" fill="currentColor"/>''';

  static const Map<TyfsIconGlyph, String> _kTyfsBodies =
      <TyfsIconGlyph, String>{
    TyfsIconGlyph.bentoHome: _bodyHome,
    TyfsIconGlyph.search: _bodySearch,
    TyfsIconGlyph.radioWave: _bodyGlobe,
    TyfsIconGlyph.slidersDeck: _bodySliders,
    TyfsIconGlyph.help: '''
<circle cx="12" cy="12" r="8.2" stroke="currentColor" stroke-width="1.85"/>
<path d="M9.8 9.6C9.8 8.3 10.8 7.4 12.1 7.4C13.4 7.4 14.4 8.3 14.4 9.5C14.4 10.5 13.6 11.1 12.8 11.6C12.2 12.0 12.0 12.4 12.0 13.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
<circle cx="12.0" cy="16.2" r="1.05" fill="currentColor"/>''',
    TyfsIconGlyph.chevronLeft: '''
<path d="M14.8 5.6L8.4 12.0L14.8 18.4" stroke="currentColor" stroke-width="1.95" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronRight: '''
<path d="M9.2 5.6L15.6 12.0L9.2 18.4" stroke="currentColor" stroke-width="1.95" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronDown: '''
<path d="M5.6 9.2L12.0 15.6L18.4 9.2" stroke="currentColor" stroke-width="1.95" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.arrowUpRight: '''
<path d="M6.8 17.2L17.2 6.8M9.8 6.8H17.2V14.2" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>''',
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
<path d="M12 4.8V19.2M4.8 12H19.2" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''',
    TyfsIconGlyph.queue: _bodyQueue,
    TyfsIconGlyph.lyrics: _bodyLyrics,
    TyfsIconGlyph.folderMusic: _bodyFolderMusic,
    TyfsIconGlyph.wifiOff: _bodyWifiOff,
    TyfsIconGlyph.refresh: _bodyReplay,
    TyfsIconGlyph.musicNote: _bodyMusicNote,
    TyfsIconGlyph.trash: '''
<path d="M5.0 6.8H19.0M9.4 4.2H14.6" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
<path d="M7.0 7.0L7.8 18.4C7.9 19.3 8.6 20.0 9.6 20.0H14.4C15.4 20.0 16.1 19.3 16.2 18.4L17.0 7.0" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M10.4 10.8V16.2M13.6 10.8V16.2" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"/>''',
    TyfsIconGlyph.repeat: _bodyRepeat,
    TyfsIconGlyph.repeatOne: _bodyRepeatOne,
    TyfsIconGlyph.copy: '''
<rect x="8.8" y="8.2" width="11.0" height="11.8" rx="2.2" stroke="currentColor" stroke-width="1.85"/>
<path d="M6.4 15.8H5.8C4.7 15.8 4.0 15.0 4.0 14.0V5.8C4.0 4.8 4.7 4.0 5.8 4.0H13.4C14.4 4.0 15.2 4.8 15.2 5.8V6.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>''',
    TyfsIconGlyph.close: '''
<path d="M6.4 6.4L17.6 17.6M17.6 6.4L6.4 17.6" stroke="currentColor" stroke-width="1.95" stroke-linecap="round"/>''',
    TyfsIconGlyph.libraryStack: _bodyLibraryStack,
    TyfsIconGlyph.download: _bodyDownload,
    TyfsIconGlyph.checkCircle: _bodyCheckCircle,
    TyfsIconGlyph.share: _bodyShare,
  };

  // ---------------------------------------------------------------------------
  // Complete UI SVG Asset -> Studio mapping
  // ---------------------------------------------------------------------------

  static const Map<String, String> _kAssetBodies = <String, String>{
    'assets/icons/tyfs_play.svg': _bodyPlay,
    'assets/icons/tyfs_pause.svg': _bodyPause,
    'assets/icons/nav_radio.svg': _bodyGlobe,
    'assets/icons/nav_library.svg': _bodyLibraryStack,
    'assets/icons/cover_sync.svg': _bodyCoverSync,
    'assets/icons/lib_liked.svg': _bodyHeartFilled,
    'assets/icons/lib_downloads.svg': _bodyDownload,
    'assets/icons/lib_device.svg': _bodyFolderMusic,
    'assets/icons/lib_playlists.svg': _bodyQueue,
    'assets/icons/jigg_about.svg': _bodyBell,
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
    'assets/icons/jigg_lab.svg': _bodySliders,
    'assets/icons/jigg_moon.svg': _bodyMoon,
    'assets/icons/jigg_motion.svg': _bodyDiamond,
    'assets/icons/jigg_offline.svg': _bodyWifiOff,
    'assets/icons/jigg_qr_code.svg': _bodyQr,
    'assets/icons/jigg_quality.svg': _bodyDiamond,
    'assets/icons/jigg_radio.svg': _bodyGlobe,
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
  };

  // ---------------------------------------------------------------------------
  // Complete VinylPlayerGlyph -> Studio mapping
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
    VinylPlayerGlyph.bitPerfect: _bodyDiamond,
  };
}
