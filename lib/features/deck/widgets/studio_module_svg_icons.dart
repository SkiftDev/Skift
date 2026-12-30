import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Bespoke 24×24 machined-duotone studio SVG icon identifiers for every
/// Sound Lab 500-series effect & tool module.
enum StudioModuleGlyph {
  tempoTape,
  pitchShifter,
  reverb,
  stereoDelay,
  stutterGate,
  saturationCrush,
  toneShaper,
  compressor,
  spatial8d,
  graphicEq,
  headphoneAutoEq,
  systemWideEq;

  /// Resolves the best matching [StudioModuleGlyph] from a module's [title]
  /// (and optional [slotCode]) so every [StudioModuleCard] automatically gets
  /// its dedicated studio SVG icon.
  static StudioModuleGlyph resolveForTitle(String title, {String? slotCode}) {
    final t = title.toLowerCase();
    if (t.contains('tempo') || t.contains('tape')) return tempoTape;
    if (t.contains('pitch')) return pitchShifter;
    if (t.contains('reverb')) return reverb;
    if (t.contains('delay')) return stereoDelay;
    if (t.contains('stutter') || t.contains('pan') || t.contains('gate')) {
      return stutterGate;
    }
    if (t.contains('saturation') ||
        t.contains('crush') ||
        t.contains('chorus') ||
        t.contains('drive')) {
      return saturationCrush;
    }
    if (t.contains('tone')) return toneShaper;
    if (t.contains('compress') || t.contains('dynamic')) return compressor;
    if (t.contains('spatial') || t.contains('binaural') || t.contains('8d')) {
      return spatial8d;
    }
    if (t.contains('system') || t.contains('other app') || t.contains('multi-app')) {
      return systemWideEq;
    }
    if (t.contains('autoeq') || t.contains('headphone')) return headphoneAutoEq;
    if (t.contains('eq') || t.contains('filter')) return graphicEq;
    return graphicEq;
  }
}

/// Renders a crisp machined-duotone studio SVG icon for Sound Lab rack modules.
class StudioModuleSvgIcon extends StatelessWidget {
  const StudioModuleSvgIcon(
    this.glyph, {
    required this.color,
    this.size = 15.5,
    super.key,
  });

  final StudioModuleGlyph glyph;
  final Color color;
  final double size;

  static String svgMarkupFor(StudioModuleGlyph glyph) {
    return switch (glyph) {
      // 01: Tempo & Tape — vintage cassette / reel-to-reel deck with twin spools
      StudioModuleGlyph.tempoTape => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="2.5" y="5" width="19" height="14" rx="3"
        fill="currentColor" fill-opacity="0.15" stroke="currentColor" stroke-width="1.65"/>
  <circle cx="8" cy="11.6" r="2.6" fill="currentColor" fill-opacity="0.22" stroke="currentColor" stroke-width="1.5"/>
  <circle cx="16" cy="11.6" r="2.6" fill="currentColor" fill-opacity="0.22" stroke="currentColor" stroke-width="1.5"/>
  <circle cx="8" cy="11.6" r="0.85" fill="currentColor"/>
  <circle cx="16" cy="11.6" r="0.85" fill="currentColor"/>
  <path d="M8 14.2H16" stroke="currentColor" stroke-width="1.45" stroke-linecap="round"/>
  <path d="M6.5 19L8 16.5H16L17.5 19" stroke="currentColor" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''',

      // 02: Pitch Shifter — harmonic sine wave with up/down pitch-shift chevrons
      StudioModuleGlyph.pitchShifter => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3 13C4.8 9 7.2 9 9 13C10.8 17 13.2 17 15 13"
        stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
  <path d="M3 13C4.8 9 7.2 9 9 13C10.8 17 13.2 17 15 13V18.5H3V13Z"
        fill="currentColor" fill-opacity="0.14"/>
  <path d="M18.2 5V19" stroke="currentColor" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M15.6 7.6L18.2 5L20.8 7.6" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M15.6 16.4L18.2 19L20.8 16.4" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''',

      // 03: Convolution Reverb — acoustic chamber with concentric decaying reflections
      StudioModuleGlyph.reverb => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="7" cy="12" r="2.6" fill="currentColor" fill-opacity="0.28" stroke="currentColor" stroke-width="1.6"/>
  <path d="M11.6 8.3C13.3 9.3 14.3 10.6 14.3 12C14.3 13.4 13.3 14.7 11.6 15.7"
        stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>
  <path d="M14.7 5.8C17.2 7.4 18.6 9.6 18.6 12C18.6 14.4 17.2 16.6 14.7 18.2"
        stroke="currentColor" stroke-opacity="0.72" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M17.8 3.8C20.7 5.9 22 8.8 22 12C22 15.2 20.7 18.1 17.8 20.2"
        stroke="currentColor" stroke-opacity="0.42" stroke-width="1.55" stroke-linecap="round"/>
  <path d="M3 7.5V16.5" stroke="currentColor" stroke-opacity="0.5" stroke-width="1.5" stroke-linecap="round"/>
</svg>
''',

      // 04: Stereo Delay — cascading echo taps with ping-pong bounce arc
      StudioModuleGlyph.stereoDelay => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="3.5" y="7" width="3.6" height="12" rx="1.6"
        fill="currentColor" fill-opacity="0.26" stroke="currentColor" stroke-width="1.6"/>
  <rect x="10.2" y="10" width="3.6" height="9" rx="1.6"
        fill="currentColor" fill-opacity="0.18" stroke="currentColor" stroke-opacity="0.82" stroke-width="1.55"/>
  <rect x="16.9" y="13" width="3.6" height="6" rx="1.6"
        fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-opacity="0.58" stroke-width="1.5"/>
  <path d="M5.5 5.4C8.2 3.2 11.8 4.4 12.2 8.1" stroke="currentColor" stroke-width="1.45" stroke-linecap="round"/>
  <path d="M12.5 8.1C14.8 6.4 17.8 7.5 18.6 11.1" stroke="currentColor" stroke-opacity="0.7" stroke-width="1.4" stroke-linecap="round"/>
</svg>
''',

      // 05: Stutter Gate & Auto-Pan — rhythmic gated pulse slices
      StudioModuleGlyph.stutterGate => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3 16.5H6V7.5H9.5V16.5H12.5V9.5H16V16.5H18.8V6.5H21"
        stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="6" y="7.5" width="3.5" height="9" fill="currentColor" fill-opacity="0.18"/>
  <rect x="12.5" y="9.5" width="3.5" height="7" fill="currentColor" fill-opacity="0.18"/>
  <path d="M4.5 19.8H19.5" stroke="currentColor" stroke-opacity="0.45" stroke-width="1.4" stroke-linecap="round"/>
  <circle cx="8" cy="19.8" r="1.2" fill="currentColor"/>
  <circle cx="16" cy="19.8" r="1.2" fill="currentColor"/>
</svg>
''',

      // 06: Saturation, Crush & Chorus — warm harmonic wave-shaper & drive flame
      StudioModuleGlyph.saturationCrush => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="3" y="4" width="18" height="16" rx="3.2"
        fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.6"/>
  <path d="M5.5 16.5C7.6 16.5 8.6 14.8 9.8 12C11 9.2 12 7.5 14.2 7.5H18.5"
        stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
  <path d="M5.5 12H18.5" stroke="currentColor" stroke-opacity="0.28" stroke-width="1.2" stroke-dasharray="2 2.4"/>
  <circle cx="16.5" cy="15.2" r="1.4" fill="currentColor"/>
</svg>
''',

      // 07: Tone Shaper — smooth low/high tilt EQ curve in studio monitor frame
      StudioModuleGlyph.toneShaper => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3 16.5C6.5 16.5 8.2 13.8 11.5 11.2C14.8 8.6 17.2 7.5 21 7.5"
        stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/>
  <path d="M3 16.5C6.5 16.5 8.2 13.8 11.5 11.2C14.8 8.6 17.2 7.5 21 7.5V18.5H3V16.5Z"
        fill="currentColor" fill-opacity="0.18"/>
  <circle cx="7.2" cy="15.1" r="2" fill="currentColor"/>
  <circle cx="16.8" cy="8.3" r="2" fill="currentColor"/>
</svg>
''',

      // 08: Dynamics Compressor — transfer knee curve + gain reduction indicator
      StudioModuleGlyph.compressor => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="3.5" y="3.5" width="17" height="17" rx="3"
        fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.6"/>
  <path d="M6.2 17.8L12.6 11.4C13.7 10.3 15.1 9.6 16.7 9.4L18.2 9.2"
        stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="12.6" cy="11.4" r="1.7" fill="currentColor"/>
  <path d="M8.5 6.8V10.4M8.5 10.4L6.9 8.8M8.5 10.4L10.1 8.8"
        stroke="currentColor" stroke-opacity="0.78" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''',

      // 09: Spatial & Binaural 8D — 3D orbital binaural sphere with dual rings
      StudioModuleGlyph.spatial8d => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="12" cy="12" r="8.5" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.55"/>
  <ellipse cx="12" cy="12" rx="8.5" ry="3.6" stroke="currentColor" stroke-width="1.45"/>
  <ellipse cx="12" cy="12" rx="3.8" ry="8.5" stroke="currentColor" stroke-opacity="0.55" stroke-width="1.35"/>
  <circle cx="12" cy="12" r="2.1" fill="currentColor"/>
  <circle cx="18.8" cy="10.2" r="1.4" fill="currentColor"/>
</svg>
''',

      // 10: 10-Band Graphic EQ & Filter — precision 3-channel fader sliders
      StudioModuleGlyph.graphicEq => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M6 4.5V19.5M12 4.5V19.5M18 4.5V19.5"
        stroke="currentColor" stroke-opacity="0.45" stroke-width="1.6" stroke-linecap="round"/>
  <rect x="4" y="7" width="4" height="3.2" rx="1.2" fill="currentColor"/>
  <rect x="10" y="13.5" width="4" height="3.2" rx="1.2" fill="currentColor"/>
  <rect x="16" y="8.8" width="4" height="3.2" rx="1.2" fill="currentColor"/>
</svg>
''',

      // 11: Headphone AutoEQ — reference studio headphones + calibration pulse
      StudioModuleGlyph.headphoneAutoEq => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.5 13.5V11.8C4.5 7.66 7.86 4.3 12 4.3C16.14 4.3 19.5 7.66 19.5 11.8V13.5"
        stroke="currentColor" stroke-width="1.75" stroke-linecap="round"/>
  <rect x="3.2" y="12.5" width="3.8" height="6.8" rx="1.7"
        fill="currentColor" fill-opacity="0.22" stroke="currentColor" stroke-width="1.55"/>
  <rect x="17" y="12.5" width="3.8" height="6.8" rx="1.7"
        fill="currentColor" fill-opacity="0.22" stroke="currentColor" stroke-width="1.55"/>
  <path d="M9.2 15.8L10.7 13.4L12.1 17.2L13.5 14.5L14.8 15.8"
        stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''',

      // 12: System-Wide Multi-App Equalizer — stacked app layers + live EQ wave
      StudioModuleGlyph.systemWideEq => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="3" y="4" width="18" height="12.5" rx="3"
        fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.6"/>
  <path d="M7 10.5V12.5M10.3 8.2V12.5M13.7 9.4V12.5M17 7.4V12.5"
        stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
  <path d="M6.5 19.5H17.5" stroke="currentColor" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M9.5 16.5V19.5M14.5 16.5V19.5" stroke="currentColor" stroke-opacity="0.65" stroke-width="1.45" stroke-linecap="round"/>
</svg>
''',
    };
  }

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      svgMarkupFor(glyph),
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}
