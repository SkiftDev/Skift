import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/player/widgets/vinyl_player_svg_icons.dart';
import 'tyfs_icons.dart';

/// Soft geometric streaming icon family ("Groove") modeled after the reference
/// Spotify redesign aesthetic:
/// - Plump, softly rounded solid-filled focal & transport icons (Home house
///   with arch cutout, Play triangle, Pause pills, Previous/Next bar+wedge).
/// - Airy, uniform 1.55px round-cap/round-join geometric linework for search,
///   overlapping library books, concentric discovery/radio disc, shuffle/repeat
///   curves, wide chevrons, and utility controls.
/// - Pure `currentColor` monochrome adaptability so every glyph inherits dark,
///   light, minimal, or emerald-pill foreground inks seamlessly.
class GrooveIcons {
  const GrooveIcons._();

  static String _wrap(String body) =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">$body</svg>';

  /// Builds a Groove SVG widget for a [TyfsIconGlyph].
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

  /// Builds a Groove SVG widget for a registered UI SVG asset path, or returns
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

  /// Builds a Groove SVG widget for a [VinylPlayerGlyph].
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

  /// Returns true if [assetPath] has a Groove icon variant.
  static bool supportsAsset(String assetPath) =>
      _kAssetBodies.containsKey(assetPath);

  /// Exposes raw Groove SVG markup for a [TyfsIconGlyph].
  static String markupForTyfsGlyph(TyfsIconGlyph glyph) =>
      _wrap(_kTyfsBodies[glyph]!);

  /// Exposes raw Groove SVG markup for a UI asset path, or null if unsupported.
  static String? markupForAsset(String assetPath) {
    final body = _kAssetBodies[assetPath];
    if (body == null) return null;
    return _wrap(body);
  }

  /// Exposes raw Groove SVG markup for a [VinylPlayerGlyph].
  static String markupForVinylGlyph(VinylPlayerGlyph glyph) =>
      _wrap(_kVinylBodies[glyph]!);

  // ---------------------------------------------------------------------------
  // Reference-matched Groove primitives
  // ---------------------------------------------------------------------------

  // Solid softly-rounded house silhouette with arch doorway cutout (reference Home pill)
  static const String _bodyHome = '''
<path fill-rule="evenodd" clip-rule="evenodd" d="M10.75 4.05C11.48 3.45 12.52 3.45 13.25 4.05L19.15 8.92C19.69 9.37 20.0 10.03 20.0 10.73V17.8C20.0 19.13 18.93 20.2 17.6 20.2H6.4C5.07 20.2 4.0 19.13 4.0 17.8V10.73C4.0 10.03 4.31 9.37 4.85 8.92L10.75 4.05ZM10.35 15.15C10.35 14.24 11.09 13.5 12.0 13.5C12.91 13.5 13.65 14.24 13.65 15.15V17.4C13.65 17.73 13.38 18.0 13.05 18.0H10.95C10.62 18.0 10.35 17.73 10.35 17.4V15.15Z" fill="currentColor"/>''';

  // Airy geometric search magnifier (reference circular Search dock button)
  static const String _bodySearch = '''
<circle cx="11.0" cy="11.0" r="6.8" stroke="currentColor" stroke-width="1.55"/>
<path d="M16.1 16.1L19.9 19.9" stroke="currentColor" stroke-width="1.65" stroke-linecap="round"/>''';

  // Overlapping vertical + leaning rounded library books (reference Library dock button)
  static const String _bodyLibraryStack = '''
<rect x="4.5" y="5.0" width="3.7" height="14.0" rx="1.45" stroke="currentColor" stroke-width="1.55"/>
<rect x="9.6" y="6.8" width="3.6" height="12.2" rx="1.4" stroke="currentColor" stroke-width="1.55"/>
<path d="M14.6 6.2L17.4 5.45C18.12 5.26 18.86 5.68 19.05 6.4L20.35 16.9C20.54 17.62 20.12 18.36 19.4 18.55L16.6 19.3C15.88 19.49 15.14 19.07 14.95 18.35L13.65 7.85C13.46 7.13 13.88 6.39 14.6 6.2Z" stroke="currentColor" stroke-width="1.55" stroke-linejoin="round"/>''';

  // Concentric geometric discovery / radio disc (reference 4th dock button)
  static const String _bodyRadioDisc = '''
<circle cx="12" cy="12" r="8.2" stroke="currentColor" stroke-width="1.55"/>
<path d="M8.3 9.7A4.6 4.6 0 0 1 15.7 9.7" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>
<path d="M8.3 14.3A4.6 4.6 0 0 0 15.7 14.3" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>
<circle cx="12" cy="12" r="1.55" fill="currentColor"/>''';

  // Clean 3-track studio sliders with solid circular thumbs
  static const String _bodySliders = '''
<path d="M4.2 6.8H13.0M17.2 6.8H19.8" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<circle cx="15.1" cy="6.8" r="2.0" fill="currentColor"/>
<path d="M4.2 12.0H7.0M11.2 12.0H19.8" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<circle cx="9.1" cy="12.0" r="2.0" fill="currentColor"/>
<path d="M4.2 17.2H12.4M16.6 17.2H19.8" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<circle cx="14.5" cy="17.2" r="2.0" fill="currentColor"/>''';

  // Plump softly-rounded solid play triangle (reference emerald Play button)
  static const String _bodyPlay = '''
<path d="M7.2 5.35C7.2 4.32 8.32 3.68 9.21 4.21L18.95 10.06C19.81 10.58 19.81 11.82 18.95 12.34L9.21 18.19C8.32 18.72 7.2 18.08 7.2 17.05V5.35Z" transform="translate(0 0.8)" fill="currentColor"/>''';

  // Softly-rounded solid pause pills
  static const String _bodyPause = '''
<rect x="5.9" y="4.8" width="4.4" height="14.4" rx="2.0" fill="currentColor"/>
<rect x="13.7" y="4.8" width="4.4" height="14.4" rx="2.0" fill="currentColor"/>''';

  // Solid compact wedge + sleek rounded bar (reference Next button)
  static const String _bodySkipNext = '''
<path d="M5.4 6.1C5.4 5.24 6.36 4.73 7.08 5.21L14.82 10.37C15.46 10.8 15.46 11.74 14.82 12.17L7.08 17.33C6.36 17.81 5.4 17.3 5.4 16.44V6.1Z" transform="translate(0 0.73)" fill="currentColor"/>
<rect x="16.4" y="5.4" width="2.3" height="13.2" rx="1.15" fill="currentColor"/>''';

  // Solid compact wedge + sleek rounded bar (reference Previous button)
  static const String _bodySkipPrevious = '''
<rect x="5.3" y="5.4" width="2.3" height="13.2" rx="1.15" fill="currentColor"/>
<path d="M18.6 6.1C18.6 5.24 17.64 4.73 16.92 5.21L9.18 10.37C8.54 10.8 8.54 11.74 9.18 12.17L16.92 17.33C17.64 17.81 18.6 17.3 18.6 16.44V6.1Z" transform="translate(0 0.73)" fill="currentColor"/>''';

  // Solid softly-rounded double rewind & forward wedges
  static const String _bodyRewind10 = '''
<path d="M11.6 6.8C11.6 6.12 10.82 5.73 10.28 6.15L4.45 10.65C3.98 11.01 3.98 11.71 4.45 12.07L10.28 16.57C10.82 16.99 11.6 16.6 11.6 15.92V6.8Z" transform="translate(0 0.64)" fill="currentColor"/>
<path d="M19.4 6.8C19.4 6.12 18.62 5.73 18.08 6.15L12.25 10.65C11.78 11.01 11.78 11.71 12.25 12.07L18.08 16.57C18.62 16.99 19.4 16.6 19.4 15.92V6.8Z" transform="translate(0 0.64)" fill="currentColor"/>''';

  static const String _bodyForward10 = '''
<path d="M4.6 6.8C4.6 6.12 5.38 5.73 5.92 6.15L11.75 10.65C12.22 11.01 12.22 11.71 11.75 12.07L5.92 16.57C5.38 16.99 4.6 16.6 4.6 15.92V6.8Z" transform="translate(0 0.64)" fill="currentColor"/>
<path d="M12.4 6.8C12.4 6.12 13.18 5.73 13.72 6.15L19.55 10.65C20.02 11.01 20.02 11.71 19.55 12.07L13.72 16.57C13.18 16.99 12.4 16.6 12.4 15.92V6.8Z" transform="translate(0 0.64)" fill="currentColor"/>''';

  // Flowing intersecting S-curves (reference Shuffle icon on waveform card)
  static const String _bodyShuffle = '''
<path d="M4.2 7.8H7.3C9.1 7.8 10.3 9.0 12.0 12.0C13.7 15.0 14.9 16.2 16.7 16.2H19.4" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<path d="M4.2 16.2H7.3C9.1 16.2 10.3 15.0 12.0 12.0C13.7 9.0 14.9 7.8 16.7 7.8H19.4" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<path d="M17.4 5.8L19.6 7.8L17.4 9.8M17.4 14.2L19.6 16.2L17.4 18.2" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Sleek rounded capsule loop (reference Repeat icon on waveform card)
  static const String _bodyRepeat = '''
<path d="M17.3 7.4H8.2C5.85 7.4 4.2 9.05 4.2 11.4M15.3 5.2L17.6 7.4L15.3 9.6" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M6.7 16.6H15.8C18.15 16.6 19.8 14.95 19.8 12.6M8.7 14.4L6.4 16.6L8.7 18.8" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyRepeatOne = '''
<path d="M17.3 7.4H8.2C5.85 7.4 4.2 9.05 4.2 11.4M15.3 5.2L17.6 7.4L15.3 9.6" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M6.7 16.6H15.8C18.15 16.6 19.8 14.95 19.8 12.6M8.7 14.4L6.4 16.6L8.7 18.8" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M11.35 10.5L12.3 9.8V14.2" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Softly rounded heart outline & plump filled heart
  static const String _bodyHeart = '''
<path d="M12 19.5C12 19.5 4.5 14.7 4.5 9.35C4.5 6.75 6.48 4.9 8.88 4.9C10.34 4.9 11.44 5.62 12 6.68C12.56 5.62 13.66 4.9 15.12 4.9C17.52 4.9 19.5 6.75 19.5 9.35C19.5 14.7 12 19.5 12 19.5Z" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyHeartFilled = '''
<path d="M12 19.8C12 19.8 4.2 14.85 4.2 9.25C4.2 6.5 6.3 4.6 8.85 4.6C10.35 4.6 11.44 5.38 12 6.52C12.56 5.38 13.65 4.6 15.15 4.6C17.7 4.6 19.8 6.5 19.8 9.25C19.8 14.85 12 19.8 12 19.8Z" fill="currentColor"/>''';

  // Staggered reference menu lines + soft eighth note for Queue
  static const String _bodyQueue = '''
<path d="M4.4 6.8H18.4M4.4 11.4H13.6M4.4 16.0H10.6" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<path d="M16.5 16.6V10.6L19.6 11.7" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="14.8" cy="17.1" r="1.9" fill="currentColor"/>''';

  // Softly rounded speech bubble for Lyrics
  static const String _bodyLyrics = '''
<path d="M12 4.8C16.5 4.8 20.0 7.75 20.0 11.4C20.0 15.05 16.5 18.0 12 18.0C10.55 18.0 9.18 17.7 7.95 17.15L4.55 18.85L5.6 15.5C4.55 14.35 4.0 12.95 4.0 11.4C4.0 7.75 7.5 4.8 12 4.8Z" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M8.6 10.3H15.4M8.6 13.3H13.0" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>''';

  // Minimalist download arrow + soft tray
  static const String _bodyDownload = '''
<path d="M12 4.4V15.4M7.8 11.4L12 15.6L16.2 11.4" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M5.4 18.8H18.6" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  // Clean share arrow + rounded tray
  static const String _bodyShare = '''
<path d="M12 4.4V14.2M8.4 8.0L12 4.4L15.6 8.0" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M7.6 11.4H6.5C5.4 11.4 4.6 12.2 4.6 13.3V17.7C4.6 18.8 5.4 19.6 6.5 19.6H17.5C18.6 19.6 19.4 18.8 19.4 17.7V13.3C19.4 12.2 18.6 11.4 17.5 11.4H16.4" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Spotify Connect-style monitor + speaker cabinet icon
  static const String _bodyCast = '''
<path d="M9.6 6.2H5.8C4.7 6.2 3.8 7.1 3.8 8.2V14.2C3.8 15.3 4.7 16.2 5.8 16.2H9.6" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M7.2 19.0H9.6" stroke="currentColor" stroke-width="1.65" stroke-linecap="round"/>
<rect x="12.0" y="5.0" width="8.2" height="14.0" rx="2.1" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.65"/>
<circle cx="16.1" cy="8.5" r="0.95" fill="currentColor"/>
<circle cx="16.1" cy="14.2" r="2.2" stroke="currentColor" stroke-width="1.65"/>''';

  // Crisp speaker cone + sound waves
  static const String _bodySound = '''
<path d="M4.5 9.9H7.9L12.7 5.8V18.2L7.9 14.1H4.5C4.1 14.1 3.8 13.8 3.8 13.4V10.6C3.8 10.2 4.1 9.9 4.5 9.9Z" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.55" stroke-linejoin="round"/>
<path d="M16.0 9.4C17.2 10.8 17.2 13.2 16.0 14.6M18.4 7.3C20.4 9.7 20.4 14.3 18.4 16.7" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  static const String _bodyVolumeLow = '''
<path d="M4.8 9.9H8.2L13.0 5.8V18.2L8.2 14.1H4.8C4.4 14.1 4.1 13.8 4.1 13.4V10.6C4.1 10.2 4.4 9.9 4.8 9.9Z" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.55" stroke-linejoin="round"/>
<path d="M16.3 9.4C17.5 10.8 17.5 13.2 16.3 14.6" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  static const String _bodyVolumeMute = '''
<path d="M4.5 9.9H7.7L12.3 5.9V18.1L7.7 14.1H4.5C4.1 14.1 3.8 13.8 3.8 13.4V10.6C3.8 10.2 4.1 9.9 4.5 9.9Z" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.55" stroke-linejoin="round"/>
<path d="M16.1 9.7L19.7 14.3M19.7 9.7L16.1 14.3" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  // Smooth beamed music notes with solid circular heads
  static const String _bodyMusicNote = '''
<path d="M9.0 16.6V7.5L17.4 5.4V14.6" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M9.0 10.3L17.4 8.2" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>
<circle cx="7.0" cy="17.2" r="2.1" fill="currentColor"/>
<circle cx="15.4" cy="15.2" r="2.1" fill="currentColor"/>''';

  // Rounded appearance frame + crisp sparkle
  static const String _bodyAppearance = '''
<rect x="4.0" y="5.6" width="14.2" height="14.2" rx="3.0" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55"/>
<path d="M4.6 16.1L8.4 12.3L11.4 15.1L14.0 12.8L17.8 16.4" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M18.8 3.8V7.2M17.1 5.5H20.5" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  // Clean minimal bell / info
  static const String _bodyBell = '''
<path d="M17.8 15.6V10.6C17.8 7.45 15.3 5.0 12.0 5.0C8.7 5.0 6.2 7.45 6.2 10.6V15.6L4.4 17.6H19.6L17.8 15.6Z" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M10.3 19.3C10.75 19.95 11.35 20.25 12.0 20.25C12.65 20.25 13.25 19.95 13.7 19.3" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  // Reference top-right Now Playing 3-dot overflow
  static const String _bodyMoreVertical = '''
<circle cx="12" cy="5.8" r="1.35" fill="currentColor"/>
<circle cx="12" cy="12.0" r="1.35" fill="currentColor"/>
<circle cx="12" cy="18.2" r="1.35" fill="currentColor"/>''';

  static const String _bodyMoreHorizontal = '''
<circle cx="5.8" cy="12" r="1.35" fill="currentColor"/>
<circle cx="12.0" cy="12" r="1.35" fill="currentColor"/>
<circle cx="18.2" cy="12" r="1.35" fill="currentColor"/>''';

  // Softly rounded folder + music note
  static const String _bodyFolderMusic = '''
<path d="M3.8 7.7C3.8 6.5 4.8 5.5 6.0 5.5H9.4L11.2 7.3H18.0C19.2 7.3 20.2 8.3 20.2 9.5V16.7C20.2 17.9 19.2 18.9 18.0 18.9H6.0C4.8 18.9 3.8 17.9 3.8 16.7V7.7Z" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55" stroke-linejoin="round"/>
<path d="M10.8 15.1V11.0L14.9 10.2V14.2" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="9.6" cy="15.4" r="1.25" fill="currentColor"/>
<circle cx="13.7" cy="14.4" r="1.25" fill="currentColor"/>''';

  static const String _bodyHeadphones = '''
<path d="M4.9 13.5C4.9 9.2 8.05 5.8 12.0 5.8C15.95 5.8 19.1 9.2 19.1 13.5" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<rect x="4.1" y="12.6" width="3.3" height="6.1" rx="1.65" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.55"/>
<rect x="16.6" y="12.6" width="3.3" height="6.1" rx="1.65" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.55"/>''';

  static const String _bodySettings = '''
<circle cx="12" cy="12" r="2.9" stroke="currentColor" stroke-width="1.55"/>
<path d="M12 4.2L13.25 5.9L15.45 5.55L15.9 7.7L18.0 8.65L17.25 10.75L18.8 12.5L17.1 14.05L17.3 16.35L15.15 16.8L13.8 18.75L12.0 17.6L10.2 18.75L8.85 16.8L6.7 16.35L6.9 14.05L5.2 12.5L6.75 10.75L6.0 8.65L8.1 7.7L8.55 5.55L10.75 5.9L12 4.2Z" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"/>''';

  // Soft geometric motion-trail sphere for Reduce Motions
  static const String _bodyReduceMotion = '''
<path d="M5.4 7.8A5.2 5.2 0 0 0 5.4 16.2" stroke="currentColor" stroke-opacity="0.38" stroke-width="1.55" stroke-linecap="round"/>
<path d="M9.6 6.8A5.8 5.8 0 0 0 9.6 17.2" stroke="currentColor" stroke-opacity="0.68" stroke-width="1.55" stroke-linecap="round"/>
<circle cx="15.3" cy="12" r="5.1" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.55"/>
<circle cx="15.3" cy="12" r="1.75" fill="currentColor"/>''';

  // Rounded Hi-Res waveform badge for Audio Quality
  static const String _bodyAudioQuality = '''
<rect x="3.5" y="4.7" width="17.0" height="14.6" rx="4.2" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55"/>
<path d="M7.5 14.8V10.6M10.5 15.8V8.2M13.5 14.1V10.1M16.5 15.4V9.0" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>''';

  // Precision soft-rounded hexagon seal for Bit-Perfect playback
  static const String _bodyBitPerfect = '''
<path d="M10.9 3.45C11.58 3.06 12.42 3.06 13.1 3.45L18.7 6.68C19.38 7.07 19.8 7.8 19.8 8.59V15.41C19.8 16.2 19.38 16.93 18.7 17.32L13.1 20.55C12.42 20.94 11.58 20.94 10.9 20.55L5.3 17.32C4.62 16.93 4.2 16.2 4.2 15.41V8.59C4.2 7.8 4.62 7.07 5.3 6.68L10.9 3.45Z" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.55" stroke-linejoin="round"/>
<circle cx="12.0" cy="6.6" r="0.85" fill="currentColor"/>
<path d="M8.5 12.3L10.8 14.6L15.6 9.7" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyMoon = '''
<path d="M15.7 4.6C11.65 5.0 8.5 8.35 8.5 12.45C8.5 16.55 11.85 19.9 15.95 19.9C17.1 19.9 18.25 19.6 19.2 19.1C17.65 20.45 15.6 21.2 13.35 21.2C8.65 21.2 4.9 17.45 4.9 12.75C4.9 8.05 8.65 4.3 13.35 4.3C14.15 4.3 14.95 4.4 15.7 4.6Z" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55" stroke-linejoin="round"/>''';

  static const String _bodySun = '''
<circle cx="12" cy="12" r="4.1" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.55"/>
<path d="M12 3.6V5.5M12 18.5V20.4M3.6 12H5.5M18.5 12H20.4M6.05 6.05L7.4 7.4M16.6 16.6L17.95 17.95M17.95 6.05L16.6 7.4M7.4 16.6L6.05 17.95" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  static const String _bodyCloud = '''
<path d="M7.2 17.9H17.2C19.3 17.9 20.9 16.25 20.9 14.2C20.9 12.25 19.55 10.65 17.65 10.35C16.95 7.5 14.4 5.5 11.45 5.5C8.2 5.5 5.55 7.95 5.2 11.1C3.9 11.7 3.1 13.0 3.1 14.4C3.1 16.35 4.9 17.9 7.2 17.9Z" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55" stroke-linejoin="round"/>''';

  static const String _bodyShield = '''
<path d="M12 3.6L19.0 6.35V11.6C19.0 15.7 15.9 19.0 12 20.4C8.1 19.0 5.0 15.7 5.0 11.6V6.35L12 3.6Z" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55" stroke-linejoin="round"/>
<path d="M9.1 11.8L11.15 13.85L15.1 9.7" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  // Vertical waveform/stats bars matching the reference floating waveform card
  static const String _bodyStats = '''
<path d="M5.5 18.2V12.8M9.8 18.2V8.2M14.2 18.2V5.6M18.5 18.2V10.4" stroke="currentColor" stroke-width="1.75" stroke-linecap="round"/>''';

  static const String _bodyTimer = '''
<path d="M9.7 3.8H14.3" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<circle cx="12" cy="13.2" r="7.1" fill="currentColor" fill-opacity="0.1" stroke="currentColor" stroke-width="1.55"/>
<path d="M12 9.5V13.2L14.7 14.8" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyReplay = '''
<path d="M18.3 12.2C18.3 15.65 15.5 18.5 12.0 18.5C8.5 18.5 5.7 15.65 5.7 12.2C5.7 8.75 8.5 5.9 12.0 5.9C13.95 5.9 15.7 6.8 16.9 8.15" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<path d="M17.1 4.7V8.6H13.2" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyDevice = '''
<rect x="6.5" y="3.6" width="11.0" height="16.8" rx="2.8" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55"/>
<path d="M10.2 17.3H13.8" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  static const String _bodyVideo = '''
<rect x="3.6" y="5.5" width="16.8" height="13.0" rx="3.2" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55"/>
<path d="M10.2 9.15C10.2 8.7 10.7 8.42 11.1 8.65L15.3 11.2C15.68 11.43 15.68 11.97 15.3 12.2L11.1 14.75C10.7 14.98 10.2 14.7 10.2 14.25V9.15Z" transform="translate(0 0.3)" fill="currentColor"/>''';

  static const String _bodyWifiOff = '''
<path d="M4.6 9.5C8.6 5.9 15.4 5.9 19.4 9.5M7.6 12.8C10.0 10.65 14.0 10.65 16.4 12.8" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<circle cx="12" cy="16.6" r="1.35" fill="currentColor"/>
<path d="M4.9 4.9L19.1 19.1" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  static const String _bodyLock = '''
<path d="M8.7 10.7V7.9C8.7 6.0 10.2 4.5 12.0 4.5C13.8 4.5 15.3 6.0 15.3 7.9V10.7" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<rect x="5.5" y="10.7" width="13.0" height="9.2" rx="2.6" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55"/>
<circle cx="12" cy="15.2" r="1.3" fill="currentColor"/>''';

  static const String _bodyContrast = '''
<circle cx="12" cy="12" r="8.1" stroke="currentColor" stroke-width="1.55"/>
<path d="M12 3.9A8.1 8.1 0 0 1 12 20.1V3.9Z" fill="currentColor"/>''';

  static const String _bodyAccount = '''
<circle cx="12" cy="8.1" r="3.5" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.55"/>
<path d="M5.3 19.3C5.9 15.8 8.65 14.1 12.0 14.1C15.35 14.1 18.1 15.8 18.7 19.3" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  static const String _bodyQr = '''
<rect x="4.1" y="4.1" width="6.2" height="6.2" rx="1.6" stroke="currentColor" stroke-width="1.55"/>
<rect x="13.7" y="4.1" width="6.2" height="6.2" rx="1.6" stroke="currentColor" stroke-width="1.55"/>
<rect x="4.1" y="13.7" width="6.2" height="6.2" rx="1.6" stroke="currentColor" stroke-width="1.55"/>
<rect x="14.2" y="14.2" width="2.4" height="2.4" rx="0.6" fill="currentColor"/>
<rect x="17.6" y="17.6" width="2.4" height="2.4" rx="0.6" fill="currentColor"/>''';

  static const String _bodyKey = '''
<circle cx="8.4" cy="12" r="3.9" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55"/>
<path d="M12.3 12H19.9M16.9 12V15.1M19.7 12V14.3" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  static const String _bodyClipboard = '''
<rect x="5.5" y="5.7" width="13.0" height="14.6" rx="2.6" fill="currentColor" fill-opacity="0.1" stroke="currentColor" stroke-width="1.55"/>
<rect x="8.8" y="3.8" width="6.4" height="3.1" rx="1.3" stroke="currentColor" stroke-width="1.5"/>
<path d="M8.7 11.4H15.3M8.7 14.9H13.2" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  static const String _bodyVinylDisc = '''
<circle cx="12" cy="12" r="8.1" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55"/>
<circle cx="12" cy="12" r="2.5" stroke="currentColor" stroke-width="1.55"/>
<circle cx="12" cy="12" r="0.8" fill="currentColor"/>''';

  static const String _bodyVinylLocked = '''
<circle cx="12" cy="12" r="8.0" stroke="currentColor" stroke-width="1.55" stroke-dasharray="4 3"/>
<path d="M5.5 5.5L18.5 18.5" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  static const String _bodyUsbDac = '''
<rect x="6.5" y="6.5" width="11.0" height="11.0" rx="2.4" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55"/>
<path d="M9.2 12H10.6L11.6 9.6L12.8 14.4L13.8 12H15.0" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M9.6 3.5V5.6M14.4 3.5V5.6M9.6 18.4V20.5M14.4 18.4V20.5M3.5 9.6H5.6M3.5 14.4H5.6M18.4 9.6H20.5M18.4 14.4H20.5" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''';

  // Vertical waveform bars modeled directly on the reference player scrubber
  static const String _bodyAudioPulse = '''
<path d="M4.2 10.2V13.8M8.1 7.2V16.8M12.0 4.6V19.4M15.9 7.6V16.4M19.8 10.2V13.8" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>''';

  static const String _bodyCoverSync = '''
<circle cx="12" cy="12" r="7.8" stroke="currentColor" stroke-width="1.55" stroke-dasharray="34 7"/>
<circle cx="12" cy="12" r="2.5" stroke="currentColor" stroke-width="1.55"/>
<path d="M16.1 5.9L19.0 5.5L18.4 8.4" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  static const String _bodyGenreCards = '''
<rect x="3.8" y="3.8" width="7.4" height="9.8" rx="2.3" fill="currentColor"/>
<rect x="12.8" y="3.8" width="7.4" height="6.0" rx="2.0" stroke="currentColor" stroke-width="1.55"/>
<rect x="3.8" y="15.2" width="7.4" height="5.0" rx="1.9" stroke="currentColor" stroke-width="1.55"/>
<rect x="12.8" y="11.4" width="7.4" height="8.8" rx="2.3" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.55"/>''';

  static const String _bodyCheckCircle = '''
<circle cx="12" cy="12" r="8.1" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.55"/>
<path d="M8.5 12.2L10.85 14.55L15.7 9.65" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>''';

  // ---------------------------------------------------------------------------
  // Complete TyfsIconGlyph -> Groove mapping
  // ---------------------------------------------------------------------------

  static const Map<TyfsIconGlyph, String> _kTyfsBodies =
      <TyfsIconGlyph, String>{
    TyfsIconGlyph.bentoHome: _bodyHome,
    TyfsIconGlyph.search: _bodySearch,
    TyfsIconGlyph.radioWave: _bodyRadioDisc,
    TyfsIconGlyph.slidersDeck: _bodySliders,
    TyfsIconGlyph.help: '''
<circle cx="12" cy="12" r="8.1" stroke="currentColor" stroke-width="1.55"/>
<path d="M9.8 9.6C9.8 8.35 10.8 7.5 12.05 7.5C13.3 7.5 14.3 8.35 14.3 9.5C14.3 10.45 13.55 11.05 12.8 11.55C12.2 11.95 12.0 12.35 12.0 13.15" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<circle cx="12.0" cy="16.1" r="1.0" fill="currentColor"/>''',
    TyfsIconGlyph.chevronLeft: '''
<path d="M14.7 5.8L8.5 12.0L14.7 18.2" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronRight: '''
<path d="M9.3 5.8L15.5 12.0L9.3 18.2" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.chevronDown: '''
<path d="M5.8 9.3L12.0 15.5L18.2 9.3" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>''',
    TyfsIconGlyph.arrowUpRight: '''
<path d="M6.9 17.1L17.1 6.9M9.9 6.9H17.1V14.1" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>''',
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
<path d="M12 5.0V19.0M5.0 12H19.0" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''',
    TyfsIconGlyph.queue: _bodyQueue,
    TyfsIconGlyph.lyrics: _bodyLyrics,
    TyfsIconGlyph.folderMusic: _bodyFolderMusic,
    TyfsIconGlyph.wifiOff: _bodyWifiOff,
    TyfsIconGlyph.refresh: _bodyReplay,
    TyfsIconGlyph.musicNote: _bodyMusicNote,
    TyfsIconGlyph.trash: '''
<path d="M5.2 6.8H18.8M9.5 4.4H14.5" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>
<path d="M7.1 7.0L7.85 18.2C7.95 19.15 8.65 19.85 9.6 19.85H14.4C15.35 19.85 16.05 19.15 16.15 18.2L16.9 7.0" fill="currentColor" fill-opacity="0.1" stroke="currentColor" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M10.4 10.8V16.0M13.6 10.8V16.0" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/>''',
    TyfsIconGlyph.repeat: _bodyRepeat,
    TyfsIconGlyph.repeatOne: _bodyRepeatOne,
    TyfsIconGlyph.copy: '''
<rect x="8.8" y="8.2" width="11.0" height="11.6" rx="2.4" fill="currentColor" fill-opacity="0.1" stroke="currentColor" stroke-width="1.55"/>
<path d="M6.4 15.8H5.8C4.75 15.8 4.0 15.05 4.0 14.0V5.8C4.0 4.75 4.75 4.0 5.8 4.0H13.4C14.45 4.0 15.2 4.75 15.2 5.8V6.4" stroke="currentColor" stroke-width="1.55" stroke-linecap="round"/>''',
    TyfsIconGlyph.close: '''
<path d="M6.5 6.5L17.5 17.5M17.5 6.5L6.5 17.5" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>''',
    TyfsIconGlyph.libraryStack: _bodyLibraryStack,
    TyfsIconGlyph.download: _bodyDownload,
    TyfsIconGlyph.checkCircle: _bodyCheckCircle,
    TyfsIconGlyph.share: _bodyShare,
  };

  // ---------------------------------------------------------------------------
  // Complete UI SVG Asset -> Groove mapping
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
    'assets/icons/jigg_motion.svg': _bodyReduceMotion,
    'assets/icons/jigg_offline.svg': _bodyWifiOff,
    'assets/icons/jigg_qr_code.svg': _bodyQr,
    'assets/icons/jigg_quality.svg': _bodyAudioQuality,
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
  };

  // ---------------------------------------------------------------------------
  // Complete VinylPlayerGlyph -> Groove mapping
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
}
