import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/player_appearance.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/aether_icons.dart';
import '../../../shared/widgets/chroma_icons.dart';
import '../../../shared/widgets/frosted_icons.dart';
import '../../../shared/widgets/groove_icons.dart';
import '../../../shared/widgets/jigg_icon.dart';
import '../../../shared/widgets/lumino_icons.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import '../../../shared/widgets/prism_icons.dart';
import '../../../shared/widgets/studio_icons.dart';

/// Bespoke Skift Vinyl Atelier SVG glyph identifiers used exclusively across
/// the full-screen Vinyl Deck music player.
///
/// Every icon is drawn on a unified `24x24` optical grid in a signature
/// machined-duotone style: crisp `1.55-1.75px` rounded-precision linework
/// paired with translucent glass-etched inner facets (`0.12-0.24` opacity)
/// so [ColorFilter.mode] (`BlendMode.srcIn`) preserves full tonal depth across
/// standard neon, minimal monochrome, and active/inactive states.
enum VinylPlayerGlyph {
  /// Miniature turntable platter + pivoted tonearm (Player Appearance picker).
  appearance,

  /// Sculpted vertical machined trio with center luminous capsule (Top More).
  moreVert,

  /// Sculpted horizontal machined trio with elongated center capsule (Sidebar More).
  moreHoriz,

  /// Active vinyl disc with dual sweeping orbital rotation arcs.
  spinActive,

  /// Locked vinyl disc with dashed stasis ring and precision diagonal lock bar.
  spinLocked,

  /// Couture sculpted acoustic heart (unfavorited glass-etched outline).
  heartOutline,

  /// Couture sculpted acoustic heart (favorited luminous jewel core).
  heartFilled,

  /// Aerodynamic twin concave rewind blades (solid lead + glass echo).
  rewind10,

  /// Aerodynamic twin concave forward blades (glass echo + solid lead).
  forward10,

  /// Sculpted optically-centered acoustic play prism (hero & sidebar).
  play,

  /// Sculpted dual monolith pause bars with subtle halo frames (hero & sidebar).
  pause,

  /// Intertwined double-ribbon shuffle weave with clean optical underpass gap.
  shuffle,

  /// Flagship hi-fi machined stop monolith + sculpted curved-back skip wedge.
  skipPrevious,

  /// Flagship hi-fi sculpted curved-back skip wedge + machined stop monolith.
  skipNext,

  /// Continuous stadium-track repeat loop with precision arrowheads.
  repeat,

  /// Continuous stadium-track repeat loop with centered etched `1` medallion.
  repeatOne,

  /// Editorial floating synced-lyrics card with active rhythmic beat dot.
  lyrics,

  /// Reference open-back audiophile headphones with suspended 3-bar EQ core.
  soundFx,

  /// Layered vinyl track stack with nested lower-right play prism.
  queue,

  /// Symmetrical 5-bar harmonic resonance pulse (context pill & telemetry).
  audioPulse,

  /// Precision hi-fi speaker cone with dual acoustic wave arcs (full volume).
  volume,

  /// Precision hi-fi speaker cone with single soft wave arc (low volume).
  volumeLow,

  /// Precision hi-fi speaker cone with etched cross-slash (muted).
  volumeMute,

  /// Precision machined hardware padlock (fixed 100% bit-perfect fader lock).
  lock,

  /// Precision DAC silicon processor chip with 8 IC pins and internal analog waveform.
  usbDac,

  /// Precision hi-res audio waveform over directional stream rail (Streams picker).
  streams,

  /// Machined hexagonal 1:1 Bit-Perfect verified pure-signal emblem.
  bitPerfect,
}

JiggMotion jiggMotionForVinylGlyph(VinylPlayerGlyph glyph) {
  return switch (glyph) {
    VinylPlayerGlyph.heartOutline ||
    VinylPlayerGlyph.heartFilled =>
      JiggMotion.superHeartJigg,
    VinylPlayerGlyph.repeat ||
    VinylPlayerGlyph.repeatOne ||
    VinylPlayerGlyph.spinActive =>
      JiggMotion.fullSpin,
    VinylPlayerGlyph.shuffle ||
    VinylPlayerGlyph.spinLocked =>
      JiggMotion.spinSpring,
    VinylPlayerGlyph.appearance => JiggMotion.elasticPop,
    VinylPlayerGlyph.lyrics ||
    VinylPlayerGlyph.soundFx ||
    VinylPlayerGlyph.volume ||
    VinylPlayerGlyph.volumeLow ||
    VinylPlayerGlyph.volumeMute ||
    VinylPlayerGlyph.audioPulse =>
      JiggMotion.chimeWiggle,
    VinylPlayerGlyph.queue ||
    VinylPlayerGlyph.streams ||
    VinylPlayerGlyph.usbDac ||
    VinylPlayerGlyph.bitPerfect =>
      JiggMotion.surgeUp,
    VinylPlayerGlyph.lock => JiggMotion.pendulumRock,
    _ => JiggMotion.elasticPop,
  };
}

/// Renders one of Skift's bespoke Vinyl Atelier SVG icons with optional
/// luminous glow halo so active controls feel etched into the dark deck.
class VinylPlayerSvgIcon extends StatelessWidget {
  const VinylPlayerSvgIcon(
    this.glyph, {
    required this.size,
    required this.color,
    this.glowColor,
    this.glowBlur = 0,
    this.animateOnTap = true,
    this.motion,
    super.key,
  });

  final VinylPlayerGlyph glyph;
  final double size;
  final Color color;
  final Color? glowColor;
  final double glowBlur;
  final bool animateOnTap;
  final JiggMotion? motion;

  /// Exposes the raw SVG markup for a [glyph] so unit tests can verify every
  /// icon is valid, self-contained vector geometry.
  static String markupFor(VinylPlayerGlyph glyph) => _kVinylSvgMarkup[glyph]!;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final iconFamily = tokens.iconFamily;
    // In MinX-M3E UI, use native Material 3 Expressive rounded icons across
    // all music players for visual harmony and zero-SVG-parse GPU rendering.
    final Widget svg = tokens.isMinxM3e
        ? Icon(
            MinxM3ePlayerIcons.forVinylGlyph(glyph),
            size: size * 1.06,
            color: color,
          )
        : glyph == VinylPlayerGlyph.appearance
            ? Icon(
                Icons.style_rounded,
                size: size,
                color: color,
              )
            : switch (iconFamily) {
      AppIconFamily.lumino => LuminoIcons.buildVinylGlyph(
          context,
          glyph,
          size: size,
          requestedColor: color,
        ),
      AppIconFamily.chroma => ChromaIcons.buildVinylGlyph(
          context,
          glyph,
          size: size,
          requestedColor: color,
        ),
      AppIconFamily.prism => PrismIcons.buildVinylGlyph(
          context,
          glyph,
          size: size,
          requestedColor: color,
        ),
      AppIconFamily.studio => StudioIcons.buildVinylGlyph(
          glyph,
          size: size,
          color: color,
        ),
      AppIconFamily.groove => GrooveIcons.buildVinylGlyph(
          glyph,
          size: size,
          color: color,
        ),
      AppIconFamily.aether => AetherIcons.buildVinylGlyph(
          glyph,
          size: size,
          color: color,
        ),
      AppIconFamily.frosted => FrostedIcons.buildVinylGlyph(
          context,
          glyph,
          size: size,
          requestedColor: color,
        ),
      AppIconFamily.classic => SvgPicture.string(
          _kVinylSvgMarkup[glyph]!,
          width: size,
          height: size,
          fit: BoxFit.contain,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        ),
    };

    final Widget content;
    if (glowColor == null || glowBlur <= 0) {
      content = svg;
    } else {
      content = SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size * 0.68,
              height: size * 0.68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: glowColor!,
                    blurRadius: glowBlur,
                    spreadRadius: 0.5,
                  ),
                ],
              ),
            ),
            svg,
          ],
        ),
      );
    }

    if (!animateOnTap) return content;
    return JiggAnimatedChild(
      motion: motion ?? jiggMotionForVinylGlyph(glyph),
      child: content,
    );
  }
}

const Map<VinylPlayerGlyph, String> _kVinylSvgMarkup = <VinylPlayerGlyph, String>{
  VinylPlayerGlyph.appearance: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="#FFFFFF">
  <path d="M2.53 19.65l1.34.56v-9.03l-2.43 5.86c-.41 1.02.08 2.19 1.09 2.61zm19.5-3.7L17.07 3.98c-.31-.75-1.04-1.21-1.81-1.23-.26 0-.53.04-.79.15L7.1 5.95c-.75.31-1.21 1.03-1.23 1.8-.01.27.04.54.15.8l4.96 11.97c.31.76 1.05 1.22 1.83 1.23.26 0 .52-.05.77-.15l7.36-3.05c1.02-.42 1.51-1.59 1.09-2.6zM7.88 8.75c-.55 0-1-.45-1-1s.45-1 1-1 1 .45 1 1-.45 1-1 1zm-2 11c0 1.1.9 2 2 2h1.45l-3.45-8.34v6.34z"/>
</svg>''',

  VinylPlayerGlyph.moreVert: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12 6.2v11.6" stroke="#FFFFFF" stroke-width="1.05" stroke-linecap="round" stroke-opacity="0.22"/>
  <circle cx="12" cy="5.5" r="1.55" fill="#FFFFFF" fill-opacity="0.88"/>
  <rect x="10.1" y="9.75" width="3.8" height="4.5" rx="1.9" fill="#FFFFFF" fill-opacity="0.22" stroke="#FFFFFF" stroke-width="1.45"/>
  <circle cx="12" cy="12" r="0.82" fill="#FFFFFF"/>
  <circle cx="12" cy="18.5" r="1.55" fill="#FFFFFF" fill-opacity="0.88"/>
</svg>''',

  VinylPlayerGlyph.moreHoriz: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M6.2 12h11.6" stroke="#FFFFFF" stroke-width="1.05" stroke-linecap="round" stroke-opacity="0.22"/>
  <circle cx="5.5" cy="12" r="1.55" fill="#FFFFFF" fill-opacity="0.88"/>
  <rect x="9.6" y="10.2" width="4.8" height="3.6" rx="1.8" fill="#FFFFFF" fill-opacity="0.22" stroke="#FFFFFF" stroke-width="1.45"/>
  <circle cx="12" cy="12" r="0.8" fill="#FFFFFF"/>
  <circle cx="18.5" cy="12" r="1.55" fill="#FFFFFF" fill-opacity="0.88"/>
</svg>''',

  VinylPlayerGlyph.spinActive: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="12" cy="12" r="4.35" fill="#FFFFFF" fill-opacity="0.14" stroke="#FFFFFF" stroke-width="1.2" stroke-opacity="0.46"/>
  <circle cx="12" cy="12" r="1.45" fill="#FFFFFF"/>
  <path d="M5.45 9.35A7.25 7.25 0 0 1 17.55 7.35" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round"/>
  <path d="M17.8 4.55l.25 3.15-3.15-.25" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M18.55 14.65A7.25 7.25 0 0 1 6.45 16.65" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round"/>
  <path d="M6.2 19.45l-.25-3.15 3.15.25" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''',

  VinylPlayerGlyph.spinLocked: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="12" cy="12" r="7.1" fill="#FFFFFF" fill-opacity="0.08" stroke="#FFFFFF" stroke-width="1.45" stroke-opacity="0.48" stroke-dasharray="3.8 2.8"/>
  <circle cx="12" cy="12" r="2.75" stroke="#FFFFFF" stroke-width="1.35" stroke-opacity="0.62"/>
  <circle cx="12" cy="12" r="1.05" fill="#FFFFFF" fill-opacity="0.72"/>
  <path d="M5.1 5.1 18.9 18.9" stroke="#FFFFFF" stroke-width="1.75" stroke-linecap="round"/>
</svg>''',

  VinylPlayerGlyph.heartOutline: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12 20.15c-.45 0-.88-.15-1.26-.43C7.2 17.1 3.4 13.75 3.4 9.25c0-2.95 2.28-5.2 5.05-5.2 1.56 0 2.95.74 3.55 1.92.6-1.18 1.99-1.92 3.55-1.92 2.77 0 5.05 2.25 5.05 5.2 0 4.5-3.8 7.85-7.34 10.47-.38.28-.81.43-1.26.43Z" fill="#FFFFFF" fill-opacity="0.15" stroke="#FFFFFF" stroke-width="1.65" stroke-linejoin="round"/>
  <path d="M6.45 8.85a2.35 2.35 0 0 1 2.25-2.15" stroke="#FFFFFF" stroke-width="1.3" stroke-linecap="round" stroke-opacity="0.58"/>
</svg>''',

  VinylPlayerGlyph.heartFilled: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12 20.6c-.52 0-1.02-.17-1.46-.49C6.8 17.35 2.85 13.85 2.85 9.15c0-3.25 2.52-5.7 5.58-5.7 1.68 0 3.04.76 3.57 1.88.53-1.12 1.89-1.88 3.57-1.88 3.06 0 5.58 2.45 5.58 5.7 0 4.7-3.95 8.2-7.69 10.96-.44.32-.94.49-1.46.49Z" fill="#FFFFFF" fill-opacity="0.22"/>
  <path d="M12 19.85c-.42 0-.82-.14-1.18-.4C7.42 16.92 3.75 13.7 3.75 9.3c0-2.78 2.15-4.9 4.78-4.9 1.52 0 2.86.74 3.47 1.92.61-1.18 1.95-1.92 3.47-1.92 2.63 0 4.78 2.12 4.78 4.9 0 4.4-3.67 7.62-7.07 10.15-.36.26-.76.4-1.18.4Z" fill="#FFFFFF" fill-opacity="0.96"/>
</svg>''',

  VinylPlayerGlyph.rewind10: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M19.55 7.45c0-.66-.76-1.03-1.28-.62l-5.25 4.38a1.02 1.02 0 0 0 0 1.58l5.25 4.38c.52.41 1.28.04 1.28-.62V7.45Z" fill="#FFFFFF" fill-opacity="0.22" stroke="#FFFFFF" stroke-width="1.45" stroke-opacity="0.82" stroke-linejoin="round"/>
  <path d="M11.65 6.7c0-.7-.8-1.1-1.36-.66L4.25 11.15a1.1 1.1 0 0 0 0 1.7l6.04 5.11c.56.44 1.36.04 1.36-.66V6.7Z" fill="#FFFFFF" fill-opacity="0.95" stroke="#FFFFFF" stroke-width="1.2" stroke-linejoin="round"/>
</svg>''',

  VinylPlayerGlyph.forward10: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.45 7.45c0-.66.76-1.03 1.28-.62l5.25 4.38a1.02 1.02 0 0 1 0 1.58l-5.25 4.38c-.52.41-1.28.04-1.28-.62V7.45Z" fill="#FFFFFF" fill-opacity="0.22" stroke="#FFFFFF" stroke-width="1.45" stroke-opacity="0.82" stroke-linejoin="round"/>
  <path d="M12.35 6.7c0-.7.8-1.1 1.36-.66l6.04 5.11a1.1 1.1 0 0 1 0 1.7l-6.04 5.11c-.56.44-1.36.04-1.36-.66V6.7Z" fill="#FFFFFF" fill-opacity="0.95" stroke="#FFFFFF" stroke-width="1.2" stroke-linejoin="round"/>
</svg>''',

  VinylPlayerGlyph.play: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M7.15 5.4c0-1.15 1.26-1.85 2.24-1.24l9.95 6.32c.92.58.92 1.92 0 2.5l-9.95 6.32c-.98.61-2.24-.09-2.24-1.24V5.4Z" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.15" stroke-opacity="0.42" stroke-linejoin="round"/>
  <path d="M8.15 6.35c0-.85.94-1.36 1.66-.9l8.25 5.38c.66.43.66 1.41 0 1.84l-8.25 5.38c-.72.46-1.66-.05-1.66-.9V6.35Z" fill="#FFFFFF" fill-opacity="0.98"/>
</svg>''',

  VinylPlayerGlyph.pause: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="5.85" y="4.5" width="4.6" height="15" rx="2.3" fill="#FFFFFF" fill-opacity="0.18"/>
  <rect x="13.55" y="4.5" width="4.6" height="15" rx="2.3" fill="#FFFFFF" fill-opacity="0.18"/>
  <rect x="6.5" y="5.15" width="3.3" height="13.7" rx="1.65" fill="#FFFFFF" fill-opacity="0.98"/>
  <rect x="14.2" y="5.15" width="3.3" height="13.7" rx="1.65" fill="#FFFFFF" fill-opacity="0.98"/>
</svg>''',

  VinylPlayerGlyph.shuffle: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3.5 17.5h2.55c1.62 0 2.82-.74 3.78-2.08l.45-.66" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-opacity="0.72"/>
  <path d="M13.72 9.84l.45-.66c.96-1.34 2.16-2.08 3.78-2.08h2.2" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-opacity="0.72"/>
  <path d="M3.5 7.1h2.55c1.7 0 2.92.8 3.92 2.26l3.86 5.64c1.0 1.46 2.22 2.26 3.92 2.26h2.4" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M17.65 4.7 20.5 7.1l-2.85 2.4" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M17.65 14.85 20.5 17.25l-2.85 2.4" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''',

  VinylPlayerGlyph.skipPrevious: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="4.05" y="4.9" width="3.45" height="14.2" rx="1.72" fill="#FFFFFF" fill-opacity="0.18"/>
  <rect x="4.55" y="5.5" width="2.45" height="13" rx="1.22" fill="#FFFFFF" fill-opacity="0.98"/>
  <path d="M19.8 7.6v8.8" stroke="#FFFFFF" stroke-width="1.15" stroke-linecap="round" stroke-opacity="0.32"/>
  <path d="M18.95 6.35c0-.88-1.0-1.38-1.7-.85l-7.45 5.32a1.45 1.45 0 0 0 0 2.36l7.45 5.32c.7.53 1.7.03 1.7-.85V6.35Z" fill="#FFFFFF" fill-opacity="0.95" stroke="#FFFFFF" stroke-width="1.2" stroke-linejoin="round"/>
</svg>''',

  VinylPlayerGlyph.skipNext: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.2 7.6v8.8" stroke="#FFFFFF" stroke-width="1.15" stroke-linecap="round" stroke-opacity="0.32"/>
  <path d="M5.05 6.35c0-.88 1.0-1.38 1.7-.85l7.45 5.32a1.45 1.45 0 0 1 0 2.36l-7.45 5.32c-.7.53-1.7.03-1.7-.85V6.35Z" fill="#FFFFFF" fill-opacity="0.95" stroke="#FFFFFF" stroke-width="1.2" stroke-linejoin="round"/>
  <rect x="16.5" y="4.9" width="3.45" height="14.2" rx="1.72" fill="#FFFFFF" fill-opacity="0.18"/>
  <rect x="17" y="5.5" width="2.45" height="13" rx="1.22" fill="#FFFFFF" fill-opacity="0.98"/>
</svg>''',

  VinylPlayerGlyph.repeat: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="6.9" y="8.9" width="10.2" height="6.2" rx="3.1" fill="#FFFFFF" fill-opacity="0.10"/>
  <path d="M4.15 11.45V9.7a3.6 3.6 0 0 1 3.6-3.6h11.65" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M16.95 3.8 19.7 6.1l-2.75 2.3" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M19.85 12.55v1.75a3.6 3.6 0 0 1-3.6 3.6H4.6" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-opacity="0.82"/>
  <path d="M7.05 20.2 4.3 17.9l2.75-2.3" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.82"/>
</svg>''',

  VinylPlayerGlyph.repeatOne: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.15 11.45V9.7a3.6 3.6 0 0 1 3.6-3.6h11.65" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M16.95 3.8 19.7 6.1l-2.75 2.3" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M19.85 12.55v1.75a3.6 3.6 0 0 1-3.6 3.6H4.6" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-opacity="0.82"/>
  <path d="M7.05 20.2 4.3 17.9l2.75-2.3" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.82"/>
  <circle cx="12" cy="12" r="3.45" fill="#FFFFFF" fill-opacity="0.22" stroke="#FFFFFF" stroke-width="1.15" stroke-opacity="0.65"/>
  <path d="M11.35 10.65 12.25 9.95v4.1" stroke="#FFFFFF" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M11.35 14.05h1.75" stroke="#FFFFFF" stroke-width="1.35" stroke-linecap="round"/>
</svg>''',

  VinylPlayerGlyph.lyrics: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M5.2 4.1h13.6A2.6 2.6 0 0 1 21.4 6.7v8.2a2.6 2.6 0 0 1-2.6 2.6h-7.35l-3.45 2.75a.65.65 0 0 1-1.05-.51V17.5H5.2a2.6 2.6 0 0 1-2.6-2.6V6.7a2.6 2.6 0 0 1 2.6-2.6Z" fill="#FFFFFF" fill-opacity="0.11" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M7.25 8.85h9.5" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M7.25 12.25h5.85" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round" stroke-opacity="0.62"/>
  <circle cx="16.15" cy="12.25" r="2.25" fill="#FFFFFF" fill-opacity="0.20"/>
  <circle cx="16.15" cy="12.25" r="1.2" fill="#FFFFFF"/>
</svg>''',

  VinylPlayerGlyph.soundFx: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.2 13.6v-1.5a7.8 7.8 0 0 1 15.6 0v1.5" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M6.7 11.45a5.3 5.3 0 0 1 10.6 0" stroke="#FFFFFF" stroke-width="1.1" stroke-linecap="round" stroke-opacity="0.38"/>
  <rect x="3.1" y="12.7" width="4.2" height="7.4" rx="2.1" fill="#FFFFFF" fill-opacity="0.18" stroke="#FFFFFF" stroke-width="1.55"/>
  <rect x="16.7" y="12.7" width="4.2" height="7.4" rx="2.1" fill="#FFFFFF" fill-opacity="0.18" stroke="#FFFFFF" stroke-width="1.55"/>
  <path d="M5.2 14.95v2.9M18.8 14.95v2.9" stroke="#FFFFFF" stroke-width="1.15" stroke-linecap="round" stroke-opacity="0.45"/>
  <path d="M10.1 15.4v2.3M12 13.9v5.3M13.9 15.4v2.3" stroke="#FFFFFF" stroke-width="1.45" stroke-linecap="round" stroke-opacity="0.88"/>
</svg>''',

  VinylPlayerGlyph.queue: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="4.65" cy="6.6" r="1.25" fill="#FFFFFF" fill-opacity="0.96"/>
  <path d="M7.95 6.6h11.65" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M3.8 11.7h13.1" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" stroke-opacity="0.78"/>
  <path d="M3.8 16.8h7.3" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" stroke-opacity="0.56"/>
  <path d="M14.7 13.95c0-.58.65-.93 1.14-.61l4.15 2.74a.72.72 0 0 1 0 1.22l-4.15 2.74c-.49.32-1.14-.03-1.14-.61v-5.48Z" fill="#FFFFFF" fill-opacity="0.24" stroke="#FFFFFF" stroke-width="1.45" stroke-linejoin="round"/>
</svg>''',

  VinylPlayerGlyph.audioPulse: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.2 10.2v3.6" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-opacity="0.55"/>
  <path d="M8.1 6.4v11.2" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-opacity="0.86"/>
  <path d="M12 4.2v15.6" stroke="#FFFFFF" stroke-width="2.15" stroke-linecap="round"/>
  <path d="M15.9 7.6v8.8" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-opacity="0.86"/>
  <path d="M19.8 9.6v4.8" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-opacity="0.55"/>
</svg>''',

  VinylPlayerGlyph.volume: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.2 9.4h3.1l4.4-3.7a.75.75 0 0 1 1.23.58v11.44a.75.75 0 0 1-1.23.58L7.3 14.6H4.2a1.2 1.2 0 0 1-1.2-1.2v-2.8a1.2 1.2 0 0 1 1.2-1.2Z" fill="#FFFFFF" fill-opacity="0.22" stroke="#FFFFFF" stroke-width="1.55" stroke-linejoin="round"/>
  <path d="M15.9 9.1a4.2 4.2 0 0 1 0 5.8" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round"/>
  <path d="M18.4 6.6a7.7 7.7 0 0 1 0 10.8" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round" stroke-opacity="0.68"/>
</svg>''',

  VinylPlayerGlyph.volumeLow: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.6 9.4h3.1l4.4-3.7a.75.75 0 0 1 1.23.58v11.44a.75.75 0 0 1-1.23.58l-4.4-3.7H4.6a1.2 1.2 0 0 1-1.2-1.2v-2.8a1.2 1.2 0 0 1 1.2-1.2Z" fill="#FFFFFF" fill-opacity="0.22" stroke="#FFFFFF" stroke-width="1.55" stroke-linejoin="round"/>
  <path d="M16.3 9.1a4.2 4.2 0 0 1 0 5.8" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round"/>
</svg>''',

  VinylPlayerGlyph.volumeMute: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.2 9.4h3.1l4.4-3.7a.75.75 0 0 1 1.23.58v11.44a.75.75 0 0 1-1.23.58L7.3 14.6H4.2a1.2 1.2 0 0 1-1.2-1.2v-2.8a1.2 1.2 0 0 1 1.2-1.2Z" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.55" stroke-linejoin="round"/>
  <path d="m16.2 9.4 4.8 5.2M21.0 9.4l-4.8 5.2" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
</svg>''',

  VinylPlayerGlyph.lock: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="5.2" y="10.4" width="13.6" height="9.4" rx="2.4" fill="#FFFFFF" fill-opacity="0.18" stroke="#FFFFFF" stroke-width="1.55"/>
  <path d="M8.3 10.4V7.9a3.7 3.7 0 0 1 7.4 0v2.5" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round"/>
  <circle cx="12" cy="14.7" r="1.35" fill="#FFFFFF"/>
  <path d="M12 16.05v1.35" stroke="#FFFFFF" stroke-width="1.45" stroke-linecap="round"/>
</svg>''',

  VinylPlayerGlyph.usbDac: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M9.6 3.5v2.7M14.4 3.5v2.7M9.6 17.8v2.7M14.4 17.8v2.7M3.5 9.6h2.7M3.5 14.4h2.7M17.8 9.6h2.7M17.8 14.4h2.7" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" stroke-opacity="0.72"/>
  <rect x="6.2" y="6.2" width="11.6" height="11.6" rx="2.8" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.55"/>
  <path d="M8.6 12h1.35l1.15-2.85 1.8 5.7 1.15-2.85h1.35" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''',

  VinylPlayerGlyph.streams: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3.2 8.4h4.0l2.1-3.6 2.9 7.2 2.2-3.6h6.4" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="3.2" y="14.6" width="10.2" height="3.2" rx="1.6" fill="#FFFFFF" fill-opacity="0.16"/>
  <path d="M3.2 16.2h10.2" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-opacity="0.84"/>
  <path d="M16.2 13.4 20.0 16.2 16.2 19.0" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''',

  VinylPlayerGlyph.bitPerfect: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12 2.8 20.2 7.5v9L12 21.2 3.8 16.5v-9L12 2.8Z" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.6" stroke-linejoin="round"/>
  <path d="m8.2 12.2 2.6 2.6 5.2-5.4" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''',
};

/// Bespoke machined-duotone SVG icons for Luma Aura silhouettes (`Lotus`, `Wave`,
/// `Prism`, and `Auto`) on a unified `24x24` optical grid.
class LumaAuraShapeIcon extends StatelessWidget {
  const LumaAuraShapeIcon({
    required this.shape,
    this.size = 14,
    this.color = Colors.white,
    super.key,
  });

  final LumaAuraShape shape;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final svg = switch (shape) {
      LumaAuraShape.lotus => _kLumaLotusSvg,
      LumaAuraShape.wave => _kLumaWaveSvg,
      LumaAuraShape.prism => _kLumaPrismSvg,
      LumaAuraShape.auto => _kLumaAutoShapeSvg,
    };
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

const String _kLumaLotusSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12 3.4C9.5 6.8 8.7 10.6 10.1 14.4L12 17.8L13.9 14.4C15.3 10.6 14.5 6.8 12 3.4Z" fill="#FFFFFF" fill-opacity="0.22" stroke="#FFFFFF" stroke-width="1.6" stroke-linejoin="round"/>
  <path d="M10.8 17.8C6.6 17.8 3.6 14.9 3.6 10.1C6.5 10.4 8.9 12.1 10.4 14.8" fill="#FFFFFF" fill-opacity="0.12" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M13.2 17.8C17.4 17.8 20.4 14.9 20.4 10.1C17.5 10.4 15.1 12.1 13.6 14.8" fill="#FFFFFF" fill-opacity="0.12" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M6.8 20.2C8.6 19.3 10.3 19.0 12 19.0C13.7 19.0 15.4 19.3 17.2 20.2" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" stroke-opacity="0.82"/>
</svg>''';

const String _kLumaWaveSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3.0 14.6C5.6 14.6 6.8 8.2 11.4 6.2C14.1 5.0 16.6 6.4 16.0 8.8C15.6 10.4 13.8 10.7 13.0 9.6C11.9 11.4 12.9 14.0 15.6 14.2C18.0 14.4 19.6 13.0 21.0 11.6V17.4C18.2 18.8 15.2 19.2 12.0 19.2C7.8 19.2 5.0 17.6 3.0 14.6Z" fill="#FFFFFF" fill-opacity="0.18" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M4.2 18.8C7.0 20.2 10.0 20.6 13.0 20.2C16.2 19.8 18.8 18.6 20.8 16.8" stroke="#FFFFFF" stroke-width="1.45" stroke-linecap="round" stroke-opacity="0.78"/>
</svg>''';

const String _kLumaPrismSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12 2.8L20.4 12.2L12 21.2L3.6 12.2L12 2.8Z" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.6" stroke-linejoin="round"/>
  <path d="M12 2.8L15.4 12.2L12 21.2L8.6 12.2L12 2.8Z" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.35" stroke-linejoin="round"/>
  <path d="M3.6 12.2H20.4" stroke="#FFFFFF" stroke-width="1.35" stroke-opacity="0.8"/>
</svg>''';

const String _kLumaAutoShapeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M6.4 7.4A7.6 7.6 0 0 1 18.4 8.2" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round"/>
  <path d="M17.6 16.6A7.6 7.6 0 0 1 5.6 15.8" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round"/>
  <path d="M16.2 5.4L19.0 8.4L15.6 9.6" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M7.8 18.6L5.0 15.6L8.4 14.4" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M12 8.4L15.2 12L12 15.6L8.8 12L12 8.4Z" fill="#FFFFFF" fill-opacity="0.28" stroke="#FFFFFF" stroke-width="1.4" stroke-linejoin="round"/>
</svg>''';
