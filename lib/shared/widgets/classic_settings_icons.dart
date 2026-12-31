import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'inline_svg_icons.dart';

/// Uniform 1.8px rounded monoline outline SVG icon pack for Skift's Classic UI
/// Settings and all Settings sub-features.
///
/// Every icon renders cleanly in both dark mode (crisp soft white) and light
/// mode (deep high-contrast charcoal) via [ColorFilter.mode].
class ClassicSettingsIcons {
  const ClassicSettingsIcons._();

  static const String _head =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">';
  static const String _tail = '</svg>';

  // --- Row 1 of reference sheet ---
  static const String downloadCircle =
      '$_head<circle cx="12" cy="12" r="9"/><path d="M12 8v8"/><path d="M8.8 13.2 12 16.4l3.2-3.2"/>$_tail';
  static const String playCircle =
      '$_head<circle cx="12" cy="12" r="9"/><path d="M10.2 8.7 15.6 12l-5.4 3.3Z" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String videoCamera =
      '$_head<rect x="3" y="6.5" width="12.5" height="11" rx="2.5"/><path d="M15.5 10.3 20.5 7.5v9l-5-2.8"/>$_tail';
  static const String paintbrush =
      '$_head<path d="M19.8 4.2a1.7 1.7 0 0 1 0 2.4l-7.2 7.2a2.2 2.2 0 0 1-1.1.6l-1.9.4.4-1.9c.1-.4.3-.8.6-1.1l7.2-7.2a1.7 1.7 0 0 1 2 0Z"/><path d="M9.6 14.4c-1.8 0-3.1 1.1-3.4 2.7-.2 1.1-.8 1.9-2.2 2.2 1.8.9 4.5.9 6.2-.5 1.1-.9 1.6-2.2 1.2-3.4"/>$_tail';
  static const String speedometer =
      '$_head<path d="M4.6 17.6a9 9 0 1 1 14.8 0"/><path d="M12 13.5 16.2 9.3"/><circle cx="12" cy="13.5" r="1.4" fill="#FFFFFF" stroke="none"/><path d="M6.8 12h1.2M16 12h1.2M12 6.8V8"/>$_tail';
  static const String localMusicHome =
      '$_head<path d="M3.5 10.5 12 3.8l8.5 6.7"/><path d="M5.5 9.2V19a1.5 1.5 0 0 0 1.5 1.5h10A1.5 1.5 0 0 0 18.5 19V9.2"/><path d="M10.5 16.8v-4.6l4-1v4.4"/><circle cx="9.4" cy="16.8" r="1.2" fill="#FFFFFF" stroke="none"/><circle cx="13.4" cy="15.8" r="1.2" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String storageDrive =
      '$_head<path d="M4 13.5h16a1.5 1.5 0 0 1 1.5 1.5v2.5A1.5 1.5 0 0 1 20 19H4a1.5 1.5 0 0 1-1.5-1.5V15A1.5 1.5 0 0 1 4 13.5Z"/><path d="M3.3 14 5.7 6.5A2 2 0 0 1 7.6 5h8.8a2 2 0 0 1 1.9 1.5L20.7 14"/><circle cx="17" cy="16.25" r="0.9" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String archiveBox =
      '$_head<rect x="3" y="4.5" width="18" height="4.2" rx="1.2"/><path d="M4.8 8.7V18a1.8 1.8 0 0 0 1.8 1.8h10.8a1.8 1.8 0 0 0 1.8-1.8V8.7"/><path d="M9.8 12.8h4.4"/>$_tail';
  static const String moreCircle =
      '$_head<circle cx="12" cy="12" r="9"/><circle cx="8.2" cy="12" r="1.15" fill="#FFFFFF" stroke="none"/><circle cx="12" cy="12" r="1.15" fill="#FFFFFF" stroke="none"/><circle cx="15.8" cy="12" r="1.15" fill="#FFFFFF" stroke="none"/>$_tail';

  // --- Row 2 ---
  static const String pulseCircle =
      '$_head<circle cx="12" cy="12" r="9"/><path d="M6.8 12.4h2.3l1.4-3.4 2.4 6.2 1.5-2.8h2.8"/>$_tail';
  static const String globe =
      '$_head<circle cx="12" cy="12" r="9"/><ellipse cx="12" cy="12" rx="4" ry="9"/><path d="M3.5 9.2h17M3.5 14.8h17"/>$_tail';
  static const String users =
      '$_head<circle cx="9.2" cy="8.5" r="2.8"/><path d="M3.8 18.8c.4-2.8 2.6-4.5 5.4-4.5s5 1.7 5.4 4.5H3.8Z"/><circle cx="16.2" cy="9.2" r="2.2"/><path d="M15.4 14.6c2.2.3 4 1.7 4.6 4.2h-3.6"/>$_tail';
  static const String heart =
      '$_head<path d="M12 19.6s-7.4-4.6-8.4-9.2C2.8 7 5.3 4.6 8.2 4.6c1.7 0 3.1.9 3.8 2.2.7-1.3 2.1-2.2 3.8-2.2 2.9 0 5.4 2.4 4.6 5.8-1 4.6-8.4 9.2-8.4 9.2Z"/>$_tail';
  static const String sparkles =
      '$_head<path d="M10.2 4.2 11.7 9l4.8 1.5-4.8 1.5-1.5 4.8-1.5-4.8L3.9 10.5 8.7 9l1.5-4.8Z"/><path d="M17.5 13.8l.8 2.4 2.4.8-2.4.8-.8 2.4-.8-2.4-2.4-.8 2.4-.8.8-2.4Z"/>$_tail';
  static const String wifi =
      '$_head<path d="M3.8 9.4a12 12 0 0 1 16.4 0"/><path d="M6.8 12.8a7.8 7.8 0 0 1 10.4 0"/><path d="M9.8 16.1a3.6 3.6 0 0 1 4.4 0"/><circle cx="12" cy="19" r="1.1" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String signalBars =
      '$_head<path d="M5 18.5v-3M9.5 18.5v-6M14 18.5v-9.2M18.5 18.5v-12.5" stroke-width="2.2"/>$_tail';
  static const String dualSpeakers =
      '$_head<rect x="3.2" y="4.5" width="7.2" height="15" rx="1.6"/><circle cx="6.8" cy="8.5" r="1.1"/><circle cx="6.8" cy="14.5" r="2"/><rect x="13.6" y="4.5" width="7.2" height="15" rx="1.6"/><circle cx="17.2" cy="8.5" r="1.1"/><circle cx="17.2" cy="14.5" r="2"/>$_tail';
  static const String gear =
      '$_head<circle cx="12" cy="12" r="3.1"/><path d="M19.4 15a1.6 1.6 0 0 0 .3 1.8l.1.1a1.8 1.8 0 0 1-2.6 2.6l-.1-.1a1.6 1.6 0 0 0-1.8-.3 1.6 1.6 0 0 0-1 1.5v.2a1.8 1.8 0 0 1-3.6 0v-.1a1.6 1.6 0 0 0-1-1.5 1.6 1.6 0 0 0-1.8.3l-.1.1a1.8 1.8 0 1 1-2.6-2.6l.1-.1a1.6 1.6 0 0 0 .3-1.8 1.6 1.6 0 0 0-1.5-1H3.8a1.8 1.8 0 0 1 0-3.6h.1a1.6 1.6 0 0 0 1.5-1 1.6 1.6 0 0 0-.3-1.8l-.1-.1a1.8 1.8 0 1 1 2.6-2.6l.1.1a1.6 1.6 0 0 0 1.8.3h.1a1.6 1.6 0 0 0 .9-1.5V3.8a1.8 1.8 0 0 1 3.6 0v.1a1.6 1.6 0 0 0 1 1.5 1.6 1.6 0 0 0 1.8-.3l.1-.1a1.8 1.8 0 1 1 2.6 2.6l-.1.1a1.6 1.6 0 0 0-.3 1.8v.1a1.6 1.6 0 0 0 1.5.9h.2a1.8 1.8 0 0 1 0 3.6h-.1a1.6 1.6 0 0 0-1.5 1Z"/>$_tail';

  // --- Row 3 ---
  static const String stackedMusic =
      '$_head<rect x="4" y="9" width="16" height="11" rx="2.4"/><path d="M6.5 6.4h11"/><path d="M8.8 4h6.4"/><path d="M10.5 16.7v-4.2l4-.9v4"/><circle cx="9.4" cy="16.7" r="1.15" fill="#FFFFFF" stroke="none"/><circle cx="13.4" cy="15.8" r="1.15" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String menuLines =
      '$_head<path d="M4.5 7.5h15M4.5 12h15M4.5 16.5h15"/>$_tail';
  static const String grid2x2 =
      '$_head<rect x="4" y="4" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.6"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.6"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.6"/>$_tail';

  // --- Row 4 ---
  static const String vinylDisc =
      '$_head<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="2.6"/><path d="M7.8 8.4a6 6 0 0 1 4.2-2.2"/><path d="M16.2 15.6a6 6 0 0 1-4.2 2.2"/>$_tail';
  static const String albumDisc =
      '$_head<rect x="3.5" y="5" width="12.5" height="14" rx="2"/><path d="M16 7.5a4.5 4.5 0 0 1 0 9"/><path d="M8.3 14.8V10l3.7-.9v4.6"/><circle cx="7.4" cy="14.8" r="1.1" fill="#FFFFFF" stroke="none"/><circle cx="11.1" cy="13.9" r="1.1" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String lyricsQuote =
      '$_head<path d="M4 6.8A2.4 2.4 0 0 1 6.4 4.4h11.2A2.4 2.4 0 0 1 20 6.8v7.8A2.4 2.4 0 0 1 17.6 17h-7.4L5.8 20v-3h.6A2.4 2.4 0 0 1 4 14.6V6.8Z"/><path d="M8.6 9.8h1.8v1.8c0 .9-.6 1.5-1.6 1.8M13.6 9.8h1.8v1.8c0 .9-.6 1.5-1.6 1.8" stroke-width="1.65"/><circle cx="9.5" cy="9.6" r="0.95" fill="#FFFFFF" stroke="none"/><circle cx="14.5" cy="9.6" r="0.95" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String microphone =
      '$_head<rect x="9" y="3.5" width="6" height="10" rx="3"/><path d="M6.2 11a5.8 5.8 0 0 0 11.6 0"/><path d="M12 16.8V20.5M9 20.5h6"/>$_tail';
  static const String headphones =
      '$_head<path d="M4.5 14v-2a7.5 7.5 0 0 1 15 0v2"/><rect x="3.5" y="13" width="3.5" height="6" rx="1.6"/><rect x="17" y="13" width="3.5" height="6" rx="1.6"/>$_tail';
  static const String radio =
      '$_head<rect x="3.2" y="8" width="17.6" height="11.5" rx="2.2"/><path d="M6.5 8 15.5 4.2"/><circle cx="16" cy="13.8" r="2.2"/><path d="M6.5 12h4.8M6.5 15.5h4.8"/>$_tail';
  static const String broadcast =
      '$_head<circle cx="12" cy="11.5" r="2"/><path d="M8.5 15a5 5 0 0 1 0-7"/><path d="M15.5 8a5 5 0 0 1 0 7"/><path d="M5.6 17.8a9 9 0 0 1 0-12.6"/><path d="M18.4 5.2a9 9 0 0 1 0 12.6"/><path d="M12 13.5v6.5"/>$_tail';
  static const String musicFolder =
      '$_head<path d="M3.5 7.2A1.8 1.8 0 0 1 5.3 5.4h4l1.8 2h7.6a1.8 1.8 0 0 1 1.8 1.8v8.4a1.8 1.8 0 0 1-1.8 1.8H5.3a1.8 1.8 0 0 1-1.8-1.8V7.2Z"/><path d="M10.5 15.8v-4l3.8-.9v3.9"/><circle cx="9.6" cy="15.8" r="1.05" fill="#FFFFFF" stroke="none"/><circle cx="13.4" cy="14.9" r="1.05" fill="#FFFFFF" stroke="none"/>$_tail';

  // --- Row 5 ---
  static const String waveform =
      '$_head<path d="M4 11v2M7.2 8.5v7M10.4 5.5v13M13.6 7.5v9M16.8 9.2v5.6M20 11v2"/>$_tail';
  static const String eqBars =
      '$_head<path d="M5.5 18.5v-5M5.5 10.5v-1M10 18.5v-9M10 6.5v-1M14.5 18.5v-12M19 18.5v-6.5M19 9v-1" stroke-width="2.1"/>$_tail';
  static const String slidersHorizontal =
      '$_head<path d="M4 7h6M14 7h6M4 12h10M18 12h2M4 17h3M11 17h9"/><circle cx="12" cy="7" r="2"/><circle cx="16" cy="12" r="2"/><circle cx="9" cy="17" r="2"/>$_tail';
  static const String fadersVertical =
      '$_head<path d="M6.5 4.5v5M6.5 13.5v6M12 4.5v9.5M12 18v1.5M17.5 4.5v2.5M17.5 11v8.5"/><circle cx="6.5" cy="11.5" r="2"/><circle cx="12" cy="16" r="2"/><circle cx="17.5" cy="9" r="2"/>$_tail';
  static const String speakerWaves =
      '$_head<path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1Z"/><path d="M15.6 9.1a4.2 4.2 0 0 1 0 5.8"/><path d="M18.4 6.8a7.4 7.4 0 0 1 0 10.4"/>$_tail';
  static const String speakerMuted =
      '$_head<path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1Z"/><path d="m16 9.5 4.5 5M20.5 9.5 16 14.5"/>$_tail';

  // --- Row 6 ---
  static const String usbPlug =
      '$_head<rect x="7.2" y="8.5" width="9.6" height="8" rx="2"/><path d="M9 8.5V4.8h6v3.7"/><path d="M12 16.5V20.5M10.8 11.5v2M13.2 11.5v2"/>$_tail';
  static const String dacDongle =
      '$_head<rect x="3" y="7.5" width="18" height="9" rx="4.5"/><circle cx="16.2" cy="12" r="2.2"/><circle cx="7.4" cy="12" r="0.8" fill="#FFFFFF" stroke="none"/><circle cx="10.2" cy="12" r="0.8" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String lightning =
      '$_head<path d="M13.2 3.5 6 13.2h5.5L10.8 20.5 18 10.8h-5.5l.7-7.3Z"/>$_tail';
  static const String phone =
      '$_head<rect x="6.5" y="3.2" width="11" height="17.6" rx="2.4"/><path d="M10.4 17.5h3.2"/>$_tail';

  // --- Row 7 ---
  static const String cloudDownload =
      '$_head<path d="M7.5 17.5H6.2a3.7 3.7 0 0 1-.4-7.4A5.5 5.5 0 0 1 16.5 8.8a3.8 3.8 0 0 1 1.3 7.4"/><path d="M12 12v7"/><path d="m9.4 16.5 2.6 2.6 2.6-2.6"/>$_tail';
  static const String syncArrows =
      '$_head<path d="M19.2 10.2a7.5 7.5 0 0 0-12.8-3.4L4.8 8.4"/><path d="M4.8 4.8v3.6h3.6"/><path d="M4.8 13.8a7.5 7.5 0 0 0 12.8 3.4l1.6-1.6"/><path d="M19.2 19.2v-3.6h-3.6"/>$_tail';

  // --- Row 8 ---
  static const String moon =
      '$_head<path d="M19.4 14.8A7.6 7.6 0 0 1 9.2 4.6a7.8 7.8 0 1 0 10.2 10.2Z"/>$_tail';
  static const String sun =
      '$_head<circle cx="12" cy="12" r="4"/><path d="M12 3.2v2.1M12 18.7v2.1M3.2 12h2.1M18.7 12h2.1M5.8 5.8l1.5 1.5M16.7 16.7l1.5 1.5M18.2 5.8l-1.5 1.5M7.3 16.7l-1.5 1.5"/>$_tail';
  static const String contrast =
      '$_head<circle cx="12" cy="12" r="8.5"/><path d="M12 3.5a8.5 8.5 0 0 1 0 17Z" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String palette =
      '$_head<path d="M12 3.5a8.5 8.5 0 0 0 0 17h1.4a2.2 2.2 0 0 0 1.6-3.7 1.8 1.8 0 0 1 1.3-3.1H18a3.2 3.2 0 0 0 2.5-5.2A8.5 8.5 0 0 0 12 3.5Z"/><circle cx="7.8" cy="10.2" r="1" fill="#FFFFFF" stroke="none"/><circle cx="10.8" cy="7.5" r="1" fill="#FFFFFF" stroke="none"/><circle cx="15" cy="8.2" r="1" fill="#FFFFFF" stroke="none"/><circle cx="7.6" cy="14" r="1" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String layers =
      '$_head<path d="m12 4.2 8 4.3-8 4.3-8-4.3 8-4.3Z"/><path d="m4 12.6 8 4.3 8-4.3"/><path d="m4 16.3 8 4.3 8-4.3"/>$_tail';
  static const String imageFrame =
      '$_head<rect x="3.5" y="4.5" width="17" height="15" rx="2.4"/><circle cx="9" cy="9.5" r="1.4"/><path d="m4.5 17 4.8-4.6 3.5 3.4 2.8-2.6 4 3.8"/>$_tail';
  static const String typographyAa =
      '$_head<path d="M4.2 17.5 8.2 6.8l4 10.7M5.5 14.2h5.4"/><path d="M15.4 13.6c.4-.9 1.3-1.4 2.4-1.4 1.5 0 2.4.8 2.4 2.3v3"/><path d="M20.2 15.2c-.8-.3-1.7-.4-2.5-.4-1.4 0-2.4.6-2.4 1.5 0 .9.8 1.4 2 1.4 1.3 0 2.3-.7 2.9-1.6"/>$_tail';
  static const String textSize =
      '$_head<path d="M3.5 6.5h10M8.5 6.5v11"/><path d="M14 11.5h6.5M17.25 11.5v6"/>$_tail';
  static const String searchCards =
      '$_head<circle cx="10.5" cy="10.5" r="6"/><path d="m15.2 15.2 4.8 4.8"/><path d="M7.8 9.2h5.4M7.8 11.8h3.4"/>$_tail';
  static const String mosaicCards =
      '$_head<rect x="3.5" y="4" width="7.2" height="10" rx="1.8"/><rect x="13.3" y="4" width="7.2" height="6" rx="1.8"/><rect x="3.5" y="16.4" width="7.2" height="3.6" rx="1.5"/><rect x="13.3" y="12.4" width="7.2" height="7.6" rx="1.8"/>$_tail';
  static const String eye =
      '$_head<path d="M2.8 12s3.5-6 9.2-6 9.2 6 9.2 6-3.5 6-9.2 6-9.2-6-9.2-6Z"/><circle cx="12" cy="12" r="2.6"/>$_tail';
  static const String eyeOff =
      '$_head<path d="M3.5 3.5 20.5 20.5"/><path d="M10.4 6.2A9.8 9.8 0 0 1 12 6c5.7 0 9.2 6 9.2 6a16.8 16.8 0 0 1-3.3 3.9"/><path d="M14.1 14.1a2.6 2.6 0 0 1-3.7-3.7"/><path d="M6.4 8.2A16.5 16.5 0 0 0 2.8 12s3.5 6 9.2 6c1.1 0 2.2-.2 3.2-.6"/>$_tail';
  static const String magicWand =
      '$_head<path d="m4.5 19.5 10.8-10.8"/><path d="m12.8 6.2 5 5"/><path d="M17.5 3.5v2.4M16.3 4.7h2.4M19.8 8.8v2M18.8 9.8h2M9.5 3.8v2M8.5 4.8h2"/>$_tail';

  // --- Row 9 ---
  static const String shieldCheck =
      '$_head<path d="M12 3.5 5 6.4v5.3c0 4.6 3 7.8 7 8.9 4-1.1 7-4.3 7-8.9V6.4L12 3.5Z"/><path d="m8.8 12.1 2.2 2.2 4.3-4.5"/>$_tail';

  // --- Row 10 ---
  static const String clock =
      '$_head<circle cx="12" cy="12" r="8.8"/><path d="M12 7.5v4.7l3.2 1.8"/>$_tail';
  static const String historyClock =
      '$_head<path d="M4.3 11.2a7.8 7.8 0 1 1 2.2 6.4"/><path d="M4.3 6.5v4.7H9"/><path d="M12 8.2v4.1l2.8 1.6"/>$_tail';
  static const String moonSleep =
      '$_head<path d="M17.8 15.8A6.8 6.8 0 0 1 8.4 6.6a7 7 0 1 0 9.4 9.2Z"/><path d="M14.2 5.2h3.4l-3.4 3.6h3.4"/><path d="M18.4 9.8h2.4l-2.4 2.5h2.4"/>$_tail';
  static const String stopwatch =
      '$_head<circle cx="12" cy="13.5" r="7.2"/><path d="M12 13.5V9.8"/><path d="M9.5 3.5h5M12 3.5v2.8M17.5 6.5l1.4 1.4"/>$_tail';
  static const String infinity =
      '$_head<path d="M18.2 8.5a3.5 3.5 0 0 1 0 7c-2.6 0-4.6-3.5-6.2-3.5s-3.6 3.5-6.2 3.5a3.5 3.5 0 0 1 0-7c2.6 0 4.6 3.5 6.2 3.5s3.6-3.5 6.2-3.5Z"/>$_tail';
  static const String repeat =
      '$_head<path d="M17.2 4.8 20 7.6l-2.8 2.8"/><path d="M4.5 11.2V9.8a2.2 2.2 0 0 1 2.2-2.2H20"/><path d="M6.8 19.2 4 16.4l2.8-2.8"/><path d="M19.5 12.8v1.4a2.2 2.2 0 0 1-2.2 2.2H4"/>$_tail';
  static const String shuffle =
      '$_head<path d="M17 5.2 20 8l-3 2.8"/><path d="M17 13.2 20 16l-3 2.8"/><path d="M4 8h3.4a3 3 0 0 1 2.4 1.2l4.4 5.6a3 3 0 0 0 2.4 1.2H20"/><path d="M4 16h3.4a3 3 0 0 0 2.4-1.2l1.2-1.5"/><path d="M13.1 10.6l1.1-1.4A3 3 0 0 1 16.6 8H20"/>$_tail';

  // --- Row 11 ---
  static const String infoCircle =
      '$_head<circle cx="12" cy="12" r="9"/><path d="M12 11.2v5"/><circle cx="12" cy="8.2" r="1" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String chatBubble =
      '$_head<path d="M4.2 12a7.8 7.8 0 1 1 2.5 5.7L3.8 19l1.2-3.2A7.7 7.7 0 0 1 4.2 12Z"/><circle cx="9.2" cy="12" r="0.95" fill="#FFFFFF" stroke="none"/><circle cx="12" cy="12" r="0.95" fill="#FFFFFF" stroke="none"/><circle cx="14.8" cy="12" r="0.95" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String chainLink =
      '$_head<path d="M10.2 13.8a3.8 3.8 0 0 0 5.4 0l2.8-2.8a3.8 3.8 0 0 0-5.4-5.4l-1.5 1.5"/><path d="M13.8 10.2a3.8 3.8 0 0 0-5.4 0l-2.8 2.8a3.8 3.8 0 0 0 5.4 5.4l1.5-1.5"/>$_tail';
  static const String bug =
      '$_head<rect x="8" y="8" width="8" height="10.5" rx="4"/><path d="M9.5 8V6.8a2.5 2.5 0 0 1 5 0V8"/><path d="M8 11H4.5M8 15H5M16 11h3.5M16 15h3M9 5.5 7 3.8M15 5.5 17 3.8M12 8v10.5"/>$_tail';
  static const String handHeart =
      '$_head<path d="M13.5 11.2s-3.3-2.1-3.8-4.2c-.3-1.5.8-2.6 2.1-2.6.8 0 1.4.4 1.7 1 .3-.6.9-1 1.7-1 1.3 0 2.4 1.1 2.1 2.6-.5 2.1-3.8 4.2-3.8 4.2Z"/><path d="M3.5 15.8h4.2l2.4 1.4h4.4a1.4 1.4 0 0 1 0 2.8H9.2l-5.7-1.6v-2.6Z"/>$_tail';

  // --- Row 12 ---
  static const String chevronRight =
      '$_head<path d="m9.2 6.2 5.8 5.8-5.8 5.8"/>$_tail';
  static const String filterFunnel =
      '$_head<path d="M4.2 5.2h15.6l-6 7.1v5.8l-3.6 1.7v-7.5l-6-7.1Z"/>$_tail';

  // --- Player More Menu monoline icons (from reference sheet) ---
  static const String person =
      '$_head<circle cx="12" cy="8.2" r="3.4"/><path d="M5.2 19.2c.6-3.4 3.3-5.4 6.8-5.4s6.2 2 6.8 5.4"/>$_tail';
  static const String speakerBox =
      '$_head<rect x="6" y="3.8" width="12" height="16.4" rx="2.4"/><circle cx="12" cy="8.4" r="1.4"/><circle cx="12" cy="14.8" r="2.6"/>$_tail';
  static const String castOutput =
      '$_head<path d="M3.5 8.5V6.8A2 2 0 0 1 5.5 4.8h13a2 2 0 0 1 2 2v10.4a2 2 0 0 1-2 2h-3.8"/><path d="M3.5 16.5a2.8 2.8 0 0 1 2.8 2.8"/><path d="M3.5 13a6.3 6.3 0 0 1 6.3 6.3"/><circle cx="4.2" cy="18.6" r="0.9" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String checkCircle =
      '$_head<circle cx="12" cy="12" r="9"/><path d="m8.6 12.2 2.3 2.3 4.6-4.8"/>$_tail';
  static const String verifiedSeal =
      '$_head<path d="M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76Z"/><path d="m9 12 2 2 4-4"/>$_tail';
  static const String downloadSeal =
      '$_head<path d="M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76Z"/><path d="M12 8.2v7.6"/><path d="M9 13 12 16l3-3"/>$_tail';
  static const String shareUpload =
      '$_head<path d="M12 15.2V4.5"/><path d="m8.5 8 3.5-3.5L15.5 8"/><path d="M5 12.5v5.3A2 2 0 0 0 7 19.8h10a2 2 0 0 0 2-2v-5.3"/>$_tail';
  static const String biShare =
      '$_head<path d="M6.2 17.6a8.2 8.2 0 1 1 11.6 0"/><path d="M8.6 15.2a4.8 4.8 0 1 1 6.8 0"/><path d="M12 20.2v-8.4"/><path d="m9.4 14.4 2.6-2.6 2.6 2.6"/>$_tail';
  static const String checkMark =
      '$_head<path d="m5 12.5 4.5 4.5L19 7.5"/>$_tail';
  static const String playTriangle =
      '$_head<path d="M7.2 5.4 18.6 12 7.2 18.6Z"/>$_tail';
  static const String playNextList =
      '$_head<path d="M10.5 7h9M10.5 12h9M4.5 17h15"/><path d="M4.5 6.4 8 8.7 4.5 11Z" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String addToQueueList =
      '$_head<path d="M4.5 7h15M4.5 12h15M10.5 17h9"/><path d="M4.5 14.7 8 17 4.5 19.3Z" fill="#FFFFFF" stroke="none"/>$_tail';
  static const String pin =
      '$_head<path d="M9 4.5h6l-1.2 4.8 2.4 2.4v1.8H7.8v-1.8l2.4-2.4L9 4.5Z"/><path d="M12 13.5v6.5"/>$_tail';
  static const String pencil =
      '$_head<path d="m16.8 4.4 2.8 2.8-11 11-3.8 1 1-3.8 11-11Z"/>$_tail';
  static const String sortArrows =
      '$_head<path d="M8.5 4.8v14.4M5.3 8l3.2-3.2L11.7 8"/><path d="M15.5 19.2V4.8M12.3 16l3.2 3.2 3.2-3.2"/>$_tail';
  static const String trash =
      '$_head<path d="M4.5 7h15M9.2 7V5a1.2 1.2 0 0 1 1.2-1.2h3.2A1.2 1.2 0 0 1 14.8 5v2"/><path d="M6.4 7l.8 11.4A1.8 1.8 0 0 0 9 20h6a1.8 1.8 0 0 0 1.8-1.6L17.6 7"/><path d="M10.2 11v5.2M13.8 11v5.2"/>$_tail';
  static const String copySheets =
      '$_head<rect x="9" y="8.5" width="10.5" height="11" rx="2"/><path d="M6.5 15.5H6a1.8 1.8 0 0 1-1.8-1.8V6.3A1.8 1.8 0 0 1 6 4.5h7.4a1.8 1.8 0 0 1 1.8 1.8v.5"/>$_tail';
  static const String removeCircle =
      '$_head<circle cx="12" cy="12" r="9"/><path d="m9 9 6 6M15 9l-6 6"/>$_tail';
  static const String star =
      '$_head<path d="m12 3.8 2.45 5 5.55.8-4 3.9.95 5.5L12 16.4 7.05 19l.95-5.5-4-3.9 5.55-.8L12 3.8Z"/>$_tail';
  static const String starFilled =
      '$_head<path d="m12 3.8 2.45 5 5.55.8-4 3.9.95 5.5L12 16.4 7.05 19l.95-5.5-4-3.9 5.55-.8L12 3.8Z" fill="#FFFFFF"/>$_tail';

  /// High-contrast monoline ink color guaranteed legible in both light & dark mode.
  static Color iconColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFEAEAEF) : const Color(0xFF141418);
  }

  /// Subtle trailing chevron color matching the reference settings list.
  static Color chevronColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? Colors.white.withAlpha(90) : Colors.black.withAlpha(95);
  }

  /// Subtle muted value text color for right-aligned setting values.
  static Color valueTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? Colors.white.withAlpha(160) : Colors.black.withAlpha(156);
  }

  /// Builds a crisp tinted monoline SVG widget from [svgMarkup].
  static Widget build(
    String svgMarkup, {
    required BuildContext context,
    double size = 20,
    Color? color,
  }) {
    return SvgPicture.string(
      svgMarkup,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(
        color ?? iconColor(context),
        BlendMode.srcIn,
      ),
    );
  }

  /// Resolves the matching monoline SVG from our reference pack for any
  /// Classic UI settings row asset path, title, or Material [fallbackIcon].
  static String resolveSvg({
    String? svgAsset,
    String? title,
    IconData? fallbackIcon,
  }) {
    final lowerTitle = (title ?? '').toLowerCase();

    // Exact icon overrides for theme mode selector rows
    if (fallbackIcon == Icons.light_mode_rounded) return sun;
    if (fallbackIcon == Icons.dark_mode_rounded) return moon;
    if (fallbackIcon == Icons.contrast_rounded) return contrast;

    // Title-specific disambiguation where multiple rows share one legacy asset
    if (lowerTitle == 'personalization') return fadersVertical;
    if (lowerTitle == 'screen size') return phone;
    if (lowerTitle.contains('ui style')) return layers;
    if (lowerTitle.contains('font size')) return textSize;
    if (lowerTitle.contains('search genre')) return searchCards;
    if (lowerTitle.contains('moods & genres')) return mosaicCards;
    if (lowerTitle.contains('player, gestures') ||
        lowerTitle.contains('gestures & lyrics')) {
      return slidersHorizontal;
    }
    if (lowerTitle.contains('download location') ||
        lowerTitle.contains('downloads')) {
      return downloadCircle;
    }
    if (lowerTitle.contains('backup')) return archiveBox;
    if (lowerTitle.contains('reset')) return syncArrows;
    if (lowerTitle.contains('car / dap') || lowerTitle.contains('dap')) {
      return speedometer;
    }
    if (lowerTitle.contains('video mode')) return videoCamera;
    if (lowerTitle.contains('auto-open player')) return playCircle;
    if (lowerTitle.contains('lyrics')) return lyricsQuote;
    if (lowerTitle.contains('autoplay')) return repeat;
    if (lowerTitle.contains('shuffle')) return shuffle;
    if (lowerTitle.contains('muted')) return speakerMuted;
    if (lowerTitle.contains('disconnect')) return headphones;
    if (lowerTitle.contains('gapless')) return infinity;
    if (lowerTitle.contains('automix')) return fadersVertical;
    if (lowerTitle.contains('clipping') || lowerTitle.contains('protection')) {
      return shieldCheck;
    }
    if (lowerTitle.contains('usb')) return usbPlug;
    if (lowerTitle.contains('dac') || lowerTitle.contains('bit-perfect')) {
      return dacDongle;
    }
    if (lowerTitle.contains('sleep timer') || lowerTitle.contains('fade-out')) {
      return moonSleep;
    }
    if (lowerTitle.contains('smooth play')) return waveform;
    if (lowerTitle.contains('total duration')) return clock;
    if (lowerTitle.contains('visualizer')) return eqBars;
    if (lowerTitle.contains('swipe cover') ||
        lowerTitle.contains('private covers')) {
      return imageFrame;
    }
    if (lowerTitle.contains('mini-player swipe')) return albumDisc;
    if (lowerTitle.contains('progress bar')) return slidersHorizontal;
    if (lowerTitle.contains('haptic')) return lightning;
    if (lowerTitle.contains('data saver') || lowerTitle.contains('cellular')) {
      return signalBars;
    }
    if (lowerTitle.contains('keep screen awake')) return sun;
    if (lowerTitle.contains('hide status bar') ||
        lowerTitle.contains('hide home')) {
      return eyeOff;
    }
    if (lowerTitle.contains('format & bitrate')) return sparkles;
    if (lowerTitle.contains('compact track')) return menuLines;
    if (lowerTitle.contains('search history')) return historyClock;
    if (lowerTitle.contains('live performances')) return radio;
    if (lowerTitle.contains('duplicate')) return filterFunnel;
    if (lowerTitle.contains('short audio')) return stopwatch;
    if (lowerTitle.contains('listening stats')) return speedometer;
    if (lowerTitle.contains('diagnostics')) return bug;
    if (lowerTitle.contains('wi-fi') || lowerTitle.contains('wifi')) return wifi;
    if (lowerTitle.contains('local music') || lowerTitle.contains('crate')) {
      return localMusicHome;
    }

    // Asset-path mapping for all primary Settings & sub-page rows
    switch (svgAsset) {
      case 'assets/icons/jigg_appearance.svg':
        return paintbrush;
      case 'assets/icons/jigg_settings.svg':
        return gear;
      case 'assets/icons/jigg_region_filter.svg':
        return globe;
      case 'assets/icons/jigg_sound.svg':
        return speakerWaves;
      case 'assets/icons/jigg_motion.svg':
        return shuffle;
      case 'assets/icons/jigg_genre_cards.svg':
        return stackedMusic;
      case 'assets/icons/jigg_stream.svg':
        return dualSpeakers;
      case 'assets/icons/jigg_quality.svg':
        return signalBars;
      case 'assets/icons/jigg_offline.svg':
        return cloudDownload;
      case 'assets/icons/jigg_video.svg':
        return videoCamera;
      case 'assets/icons/jigg_timer.svg':
        return moonSleep;
      case 'assets/icons/jigg_heart.svg':
        return heart;
      case kBuyMeACoffeeIconAsset:
        return handHeart;
      case 'assets/icons/jigg_about.svg':
        return infoCircle;
      case 'assets/icons/jigg_contrast.svg':
        return contrast;
      case 'assets/icons/jigg_moon.svg':
        return moon;
      case 'assets/icons/jigg_sun.svg':
        return sun;
      case 'assets/icons/jigg_security_shield.svg':
        return shieldCheck;
      case 'assets/icons/jigg_vault.svg':
        return musicFolder;
      case 'assets/icons/jigg_device.svg':
        return phone;
      case kSettingsPlayerAppearanceIconAsset:
        return vinylDisc;
      case kSettingsNavigationMenuIconAsset:
        return grid2x2;
      case kSettingsColorSchemeIconAsset:
        return palette;
      case kSettingsAppFontIconAsset:
        return typographyAa;
      case kSettingsFontSizeIconAsset:
        return textSize;
      case kSettingsUiStyleIconAsset:
        return layers;
      case kSettingsSearchGenreCardsIconAsset:
        return searchCards;
      case kSettingsLibraryMoodsIconAsset:
        return mosaicCards;
      case kSettingsUiIconsIconAsset:
        return magicWand;
      case kSettingsAudioQualityIconAsset:
        return dualSpeakers;
      case kSettingsProviderExtensionsIconAsset:
        return chainLink;
      case kSettingsPlaybackIconAsset:
        return playCircle;
      case kSettingsSoundsMotionIconAsset:
        return waveform;
      case kSettingsStorageIconAsset:
        return storageDrive;
      case kSettingsMiscIconAsset:
        return moreCircle;
      case kIntegrationLastFmIconAsset:
        return kInlineSvgIcons[kIntegrationLastFmIconAsset] ?? broadcast;
      case kIntegrationListenBrainzIconAsset:
        return kInlineSvgIcons[kIntegrationListenBrainzIconAsset] ??
            pulseCircle;
      case kIntegrationDiscordIconAsset:
        return kInlineSvgIcons[kIntegrationDiscordIconAsset] ?? chatBubble;
      case kIntegrationHomeWidgetIconAsset:
        return kInlineSvgIcons[kIntegrationHomeWidgetIconAsset] ?? phone;
    }

    // Fallback keyword match for any remaining sub-feature titles
    if (lowerTitle.contains('sound')) return speakerWaves;
    if (lowerTitle.contains('motion')) return shuffle;
    if (lowerTitle.contains('offline')) return cloudDownload;
    if (lowerTitle.contains('genre')) return stackedMusic;
    if (lowerTitle.contains('storage')) return storageDrive;
    if (lowerTitle.contains('theme')) return contrast;
    if (lowerTitle.contains('palette') || lowerTitle.contains('color')) {
      return palette;
    }
    if (lowerTitle.contains('font')) return typographyAa;
    if (lowerTitle.contains('icon')) return magicWand;
    if (lowerTitle.contains('about')) return infoCircle;
    if (lowerTitle.contains('credits')) return users;

    return moreCircle;
  }
}
