import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';

/// Crisp, cross-platform country flag icon that renders identically on Android,
/// iOS, Web, and Windows (avoiding Windows' regional-indicator "PH"/"US" emoji
/// text fallback).
///
/// - Empty [countryCode] renders a custom Worldwide globe vector icon.
/// - Curated & major global radio countries render instantaneously from pure
///   offline `flutter_svg`-compatible vector SVGs.
/// - Any other valid 2-letter ISO 3166-1 code loads and caches its flag PNG
///   from FlagCDN with a graceful offline code fallback.
class CountryFlagIcon extends StatelessWidget {
  const CountryFlagIcon({
    required this.countryCode,
    super.key,
    this.width = 21,
    this.height = 15,
    this.borderRadius = 3.5,
  });

  final String countryCode;
  final double width;
  final double height;
  final double borderRadius;

  static String normalizeCode(String raw) => raw.trim().toUpperCase();

  /// Returns the built-in vector SVG markup for [countryCode] (or the
  /// Worldwide globe when empty), or `null` if not bundled inline.
  static String? builtInSvgFor(String countryCode) {
    final code = normalizeCode(countryCode);
    if (code.isEmpty) return _kWorldwideGlobeSvg;
    return _kBuiltInFlagSvgs[code];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final code = normalizeCode(countryCode);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final svg = builtInSvgFor(code);

    Widget content;
    if (svg != null) {
      content = SvgPicture.string(
        svg,
        width: width,
        height: height,
        fit: BoxFit.cover,
      );
    } else if (_isIso2(code)) {
      content = CachedNetworkImage(
        imageUrl: 'https://flagcdn.com/w80/${code.toLowerCase()}.png',
        width: width,
        height: height,
        fit: BoxFit.cover,
        fadeInDuration: const Duration(milliseconds: 140),
        placeholder: (_, __) => _FallbackCodeBadge(
          code: code,
          width: width,
          height: height,
        ),
        errorWidget: (_, __, ___) => _FallbackCodeBadge(
          code: code,
          width: width,
          height: height,
        ),
      );
    } else {
      content = SvgPicture.string(
        _kWorldwideGlobeSvg,
        width: width,
        height: height,
        fit: BoxFit.cover,
      );
    }

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: isDark
              ? Colors.white.withAlpha(38)
              : tokens.border.withAlpha(210),
          width: 0.65,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          (borderRadius - 0.5).clamp(0.0, borderRadius),
        ),
        child: content,
      ),
    );
  }

  static bool _isIso2(String code) {
    if (code.length != 2) return false;
    final a = code.codeUnitAt(0);
    final b = code.codeUnitAt(1);
    return a >= 65 && a <= 90 && b >= 65 && b <= 90;
  }
}

class _FallbackCodeBadge extends StatelessWidget {
  const _FallbackCodeBadge({
    required this.code,
    required this.width,
    required this.height,
  });

  final String code;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: width,
      height: height,
      color: tokens.surfaceHigh,
      alignment: Alignment.center,
      child: Text(
        code,
        maxLines: 1,
        style: SkiftTheme.mono(
          color: tokens.accent,
          size: (height * 0.52).clamp(7.0, 10.0),
          weight: FontWeight.w800,
        ),
      ),
    );
  }
}

const String _kWorldwideGlobeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24" fill="none">
  <defs>
    <linearGradient id="ww-bg" x1="0" y1="0" x2="36" y2="24" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#28203B"/>
      <stop offset="100%" stop-color="#151221"/>
    </linearGradient>
  </defs>
  <rect width="36" height="24" fill="url(#ww-bg)"/>
  <circle cx="18" cy="12" r="8.2" stroke="#DDB7F9" stroke-width="1.35" fill="#B398E8" fill-opacity="0.16"/>
  <ellipse cx="18" cy="12" rx="4.2" ry="8.2" stroke="#E8D0FA" stroke-width="1.1"/>
  <path d="M9.8 12H26.2" stroke="#E8D0FA" stroke-width="1.1"/>
  <path d="M11.4 8.2H24.6M11.4 15.8H24.6" stroke="#8ECAE6" stroke-width="0.95" stroke-opacity="0.88"/>
</svg>''';

const Map<String, String> _kBuiltInFlagSvgs = <String, String>{
  // The Philippines — royal blue & scarlet red bands, white hoist triangle,
  // 8-rayed golden sun and 3 golden stars.
  'PH': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="12" fill="#0038A8"/>
  <rect y="12" width="36" height="12" fill="#CE1126"/>
  <polygon points="0,0 19.5,12 0,24" fill="#FFFFFF"/>
  <g stroke="#FCD116" stroke-width="1.2" stroke-linecap="round">
    <line x1="6.6" y1="7.8" x2="6.6" y2="16.2"/>
    <line x1="2.4" y1="12" x2="10.8" y2="12"/>
    <line x1="3.6" y1="9" x2="9.6" y2="15"/>
    <line x1="3.6" y1="15" x2="9.6" y2="9"/>
  </g>
  <circle cx="6.6" cy="12" r="2.35" fill="#FCD116"/>
  <polygon points="2.5,2.4 2.9,3.5 4.0,3.5 3.1,4.2 3.4,5.2 2.5,4.6 1.6,5.2 1.9,4.2 1.0,3.5 2.1,3.5" fill="#FCD116"/>
  <polygon points="2.5,18.8 2.9,19.9 4.0,19.9 3.1,20.6 3.4,21.6 2.5,21.0 1.6,21.6 1.9,20.6 1.0,19.9 2.1,19.9" fill="#FCD116"/>
  <polygon points="15.1,10.6 15.5,11.7 16.6,11.7 15.7,12.4 16.0,13.4 15.1,12.8 14.2,13.4 14.5,12.4 13.6,11.7 14.7,11.7" fill="#FCD116"/>
</svg>''',

  // United States
  'US': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#FFFFFF"/>
  <rect y="0" width="36" height="1.85" fill="#B22234"/>
  <rect y="3.7" width="36" height="1.85" fill="#B22234"/>
  <rect y="7.4" width="36" height="1.85" fill="#B22234"/>
  <rect y="11.1" width="36" height="1.85" fill="#B22234"/>
  <rect y="14.8" width="36" height="1.85" fill="#B22234"/>
  <rect y="18.5" width="36" height="1.85" fill="#B22234"/>
  <rect y="22.15" width="36" height="1.85" fill="#B22234"/>
  <rect width="15.6" height="12.95" fill="#3C3B6E"/>
  <g fill="#FFFFFF">
    <circle cx="2.2" cy="2.2" r="0.75"/><circle cx="5.4" cy="2.2" r="0.75"/><circle cx="8.6" cy="2.2" r="0.75"/><circle cx="11.8" cy="2.2" r="0.75"/><circle cx="14.0" cy="2.2" r="0.65"/>
    <circle cx="3.8" cy="4.4" r="0.75"/><circle cx="7.0" cy="4.4" r="0.75"/><circle cx="10.2" cy="4.4" r="0.75"/><circle cx="13.2" cy="4.4" r="0.75"/>
    <circle cx="2.2" cy="6.6" r="0.75"/><circle cx="5.4" cy="6.6" r="0.75"/><circle cx="8.6" cy="6.6" r="0.75"/><circle cx="11.8" cy="6.6" r="0.75"/><circle cx="14.0" cy="6.6" r="0.65"/>
    <circle cx="3.8" cy="8.8" r="0.75"/><circle cx="7.0" cy="8.8" r="0.75"/><circle cx="10.2" cy="8.8" r="0.75"/><circle cx="13.2" cy="8.8" r="0.75"/>
    <circle cx="2.2" cy="11.0" r="0.75"/><circle cx="5.4" cy="11.0" r="0.75"/><circle cx="8.6" cy="11.0" r="0.75"/><circle cx="11.8" cy="11.0" r="0.75"/><circle cx="14.0" cy="11.0" r="0.65"/>
  </g>
</svg>''',

  // United Kingdom
  'GB': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#012169"/>
  <path d="M0 0L36 24M36 0L0 24" stroke="#FFFFFF" stroke-width="4.4"/>
  <path d="M0 0L36 24M36 0L0 24" stroke="#C8102E" stroke-width="2.0"/>
  <path d="M18 0V24M0 12H36" stroke="#FFFFFF" stroke-width="6.8"/>
  <path d="M18 0V24M0 12H36" stroke="#C8102E" stroke-width="4.0"/>
</svg>''',

  // Japan
  'JP': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#FFFFFF"/>
  <circle cx="18" cy="12" r="6.8" fill="#BC002D"/>
</svg>''',

  // South Korea
  'KR': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#FFFFFF"/>
  <circle cx="18" cy="12" r="5.6" fill="#CD2E3A"/>
  <path d="M12.4 12A5.6 5.6 0 0 0 23.6 12A2.8 2.8 0 0 0 18 12A2.8 2.8 0 0 1 12.4 12Z" fill="#0047A0"/>
  <g stroke="#111111" stroke-width="1.25" stroke-linecap="square">
    <path d="M6.2 6.8L9.6 3.8M7.6 8.3L11.0 5.3M9.0 9.8L12.4 6.8"/>
    <path d="M26.4 3.8L29.8 6.8M25.0 5.3L28.4 8.3M23.6 6.8L27.0 9.8"/>
    <path d="M6.2 17.2L9.6 20.2M7.6 15.7L11.0 18.7M9.0 14.2L12.4 17.2"/>
    <path d="M26.4 20.2L29.8 17.2M25.0 18.7L28.4 15.7M23.6 17.2L27.0 14.2"/>
  </g>
</svg>''',

  // Germany
  'DE': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="8" fill="#121212"/>
  <rect y="8" width="36" height="8" fill="#DD0000"/>
  <rect y="16" width="36" height="8" fill="#FFCE00"/>
</svg>''',

  // France
  'FR': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="12" height="24" fill="#002395"/>
  <rect x="12" width="12" height="24" fill="#FFFFFF"/>
  <rect x="24" width="12" height="24" fill="#ED2939"/>
</svg>''',

  // Australia
  'AU': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#00008B"/>
  <path d="M0 0L18 12M18 0L0 12" stroke="#FFFFFF" stroke-width="2.4"/>
  <path d="M0 0L18 12M18 0L0 12" stroke="#FF0000" stroke-width="1.1"/>
  <path d="M9 0V12M0 6H18" stroke="#FFFFFF" stroke-width="3.6"/>
  <path d="M9 0V12M0 6H18" stroke="#FF0000" stroke-width="2.1"/>
  <g fill="#FFFFFF">
    <circle cx="9" cy="18" r="2.1"/>
    <circle cx="27" cy="5.2" r="1.25"/>
    <circle cx="23.2" cy="10.4" r="1.25"/>
    <circle cx="31.2" cy="9.2" r="1.25"/>
    <circle cx="27.2" cy="18.6" r="1.35"/>
    <circle cx="29.4" cy="13.8" r="0.85"/>
  </g>
</svg>''',

  // Canada
  'CA': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="9" height="24" fill="#D80621"/>
  <rect x="9" width="18" height="24" fill="#FFFFFF"/>
  <rect x="27" width="9" height="24" fill="#D80621"/>
  <path d="M18 4.4L19.4 8.2L22.2 7.2L21.0 10.6L23.8 11.4L21.8 13.6L22.5 15.2L19.0 14.8L18.7 19.4H17.3L17.0 14.8L13.5 15.2L14.2 13.6L12.2 11.4L15.0 10.6L13.8 7.2L16.6 8.2Z" fill="#D80621"/>
</svg>''',

  // Singapore
  'SG': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="12" fill="#EF3340"/>
  <rect y="12" width="36" height="12" fill="#FFFFFF"/>
  <circle cx="8.6" cy="6" r="4.1" fill="#FFFFFF"/>
  <circle cx="10.2" cy="6" r="3.4" fill="#EF3340"/>
  <g fill="#FFFFFF">
    <circle cx="12.4" cy="3.6" r="0.85"/>
    <circle cx="14.5" cy="5.2" r="0.85"/>
    <circle cx="13.7" cy="7.7" r="0.85"/>
    <circle cx="11.1" cy="7.7" r="0.85"/>
    <circle cx="10.3" cy="5.2" r="0.85"/>
  </g>
</svg>''',

  // Indonesia
  'ID': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="12" fill="#CE1126"/>
  <rect y="12" width="36" height="12" fill="#FFFFFF"/>
</svg>''',

  // Brazil
  'BR': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#009C3B"/>
  <polygon points="18,2.5 32.5,12 18,21.5 3.5,12" fill="#FFDF00"/>
  <circle cx="18" cy="12" r="5.5" fill="#002776"/>
  <path d="M12.8 10.6C16.2 9.7 20.4 10.7 23.4 13.0" stroke="#FFFFFF" stroke-width="1.35" fill="none"/>
</svg>''',

  // India
  'IN': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="8" fill="#FF9933"/>
  <rect y="8" width="36" height="8" fill="#FFFFFF"/>
  <rect y="16" width="36" height="8" fill="#138808"/>
  <circle cx="18" cy="12" r="2.8" stroke="#000080" stroke-width="0.95" fill="none"/>
  <circle cx="18" cy="12" r="0.8" fill="#000080"/>
</svg>''',

  // Italy
  'IT': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="12" height="24" fill="#009246"/>
  <rect x="12" width="12" height="24" fill="#FFFFFF"/>
  <rect x="24" width="12" height="24" fill="#CE2B37"/>
</svg>''',

  // Spain
  'ES': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="6" fill="#AA151B"/>
  <rect y="6" width="36" height="12" fill="#F1BF00"/>
  <rect y="18" width="36" height="6" fill="#AA151B"/>
  <rect x="8.5" y="9" width="4.4" height="5.8" rx="1.6" fill="#AA151B"/>
  <rect x="9.6" y="10.2" width="2.2" height="2.4" fill="#F1BF00"/>
</svg>''',

  // Netherlands
  'NL': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="8" fill="#AE1C28"/>
  <rect y="8" width="36" height="8" fill="#FFFFFF"/>
  <rect y="16" width="36" height="8" fill="#21468B"/>
</svg>''',

  // Belgium
  'BE': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="12" height="24" fill="#111111"/>
  <rect x="12" width="12" height="24" fill="#FDDA24"/>
  <rect x="24" width="12" height="24" fill="#EF3340"/>
</svg>''',

  // Switzerland
  'CH': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#D52B1E"/>
  <rect x="15.5" y="5" width="5" height="14" fill="#FFFFFF"/>
  <rect x="11" y="9.5" width="14" height="5" fill="#FFFFFF"/>
</svg>''',

  // Austria
  'AT': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="8" fill="#ED2939"/>
  <rect y="8" width="36" height="8" fill="#FFFFFF"/>
  <rect y="16" width="36" height="8" fill="#ED2939"/>
</svg>''',

  // Sweden
  'SE': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#006AA7"/>
  <rect x="10.5" width="4.5" height="24" fill="#FECC00"/>
  <rect y="9.75" width="36" height="4.5" fill="#FECC00"/>
</svg>''',

  // Norway
  'NO': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#BA0C2F"/>
  <rect x="9.5" width="6.2" height="24" fill="#FFFFFF"/>
  <rect y="8.9" width="36" height="6.2" fill="#FFFFFF"/>
  <rect x="11.1" width="3.0" height="24" fill="#00205B"/>
  <rect y="10.5" width="36" height="3.0" fill="#00205B"/>
</svg>''',

  // Finland
  'FI': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#FFFFFF"/>
  <rect x="10.5" width="5.2" height="24" fill="#003580"/>
  <rect y="9.4" width="36" height="5.2" fill="#003580"/>
</svg>''',

  // Denmark
  'DK': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#C60C30"/>
  <rect x="10.5" width="4.2" height="24" fill="#FFFFFF"/>
  <rect y="9.9" width="36" height="4.2" fill="#FFFFFF"/>
</svg>''',

  // Poland
  'PL': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="12" fill="#FFFFFF"/>
  <rect y="12" width="36" height="12" fill="#DC143C"/>
</svg>''',

  // Russia
  'RU': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="8" fill="#FFFFFF"/>
  <rect y="8" width="36" height="8" fill="#0039A6"/>
  <rect y="16" width="36" height="8" fill="#D52B1E"/>
</svg>''',

  // Ukraine
  'UA': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="12" fill="#0057B7"/>
  <rect y="12" width="36" height="12" fill="#FFD700"/>
</svg>''',

  // Ireland
  'IE': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="12" height="24" fill="#169B62"/>
  <rect x="12" width="12" height="24" fill="#FFFFFF"/>
  <rect x="24" width="12" height="24" fill="#FF883E"/>
</svg>''',

  // Portugal
  'PT': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="14.4" height="24" fill="#006600"/>
  <rect x="14.4" width="21.6" height="24" fill="#FF0000"/>
  <circle cx="14.4" cy="12" r="4.6" fill="#FFCC00"/>
  <rect x="12.5" y="9.8" width="3.8" height="4.6" rx="1.4" fill="#FF0000"/>
</svg>''',

  // Greece
  'GR': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#0D5EAF"/>
  <rect y="2.67" width="36" height="2.67" fill="#FFFFFF"/>
  <rect y="8.0" width="36" height="2.67" fill="#FFFFFF"/>
  <rect y="13.33" width="36" height="2.67" fill="#FFFFFF"/>
  <rect y="18.67" width="36" height="2.67" fill="#FFFFFF"/>
  <rect width="13.3" height="13.33" fill="#0D5EAF"/>
  <rect x="5.3" width="2.7" height="13.33" fill="#FFFFFF"/>
  <rect y="5.33" width="13.3" height="2.67" fill="#FFFFFF"/>
</svg>''',

  // Turkey
  'TR': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#E30A17"/>
  <circle cx="14.2" cy="12" r="5.6" fill="#FFFFFF"/>
  <circle cx="15.8" cy="12" r="4.4" fill="#E30A17"/>
  <polygon points="21.4,9.6 22.1,11.3 23.9,11.3 22.5,12.4 23.0,14.1 21.4,13.1 19.9,14.1 20.4,12.4 19.0,11.3 20.8,11.3" fill="#FFFFFF"/>
</svg>''',

  // Czechia
  'CZ': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="12" fill="#FFFFFF"/>
  <rect y="12" width="36" height="12" fill="#D7141A"/>
  <polygon points="0,0 18,12 0,24" fill="#11457E"/>
</svg>''',

  // Hungary
  'HU': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="8" fill="#CE2939"/>
  <rect y="8" width="36" height="8" fill="#FFFFFF"/>
  <rect y="16" width="36" height="8" fill="#477050"/>
</svg>''',

  // Romania
  'RO': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="12" height="24" fill="#002B7F"/>
  <rect x="12" width="12" height="24" fill="#FCD116"/>
  <rect x="24" width="12" height="24" fill="#CE1126"/>
</svg>''',

  // Mexico
  'MX': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="12" height="24" fill="#006847"/>
  <rect x="12" width="12" height="24" fill="#FFFFFF"/>
  <rect x="24" width="12" height="24" fill="#CE1126"/>
  <circle cx="18" cy="12" r="2.7" fill="#8C5A2B"/>
</svg>''',

  // Argentina
  'AR': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="8" fill="#74ACDF"/>
  <rect y="8" width="36" height="8" fill="#FFFFFF"/>
  <rect y="16" width="36" height="8" fill="#74ACDF"/>
  <circle cx="18" cy="12" r="2.4" fill="#F6B40E"/>
</svg>''',

  // Colombia
  'CO': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="12" fill="#FCD116"/>
  <rect y="12" width="36" height="6" fill="#003893"/>
  <rect y="18" width="36" height="6" fill="#CE1126"/>
</svg>''',

  // Chile
  'CL': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="12" fill="#FFFFFF"/>
  <rect y="12" width="36" height="12" fill="#D52B1E"/>
  <rect width="12" height="12" fill="#0039A6"/>
  <polygon points="6,3.2 6.8,5.4 9.1,5.4 7.2,6.8 7.9,9.0 6,7.6 4.1,9.0 4.8,6.8 2.9,5.4 5.2,5.4" fill="#FFFFFF"/>
</svg>''',

  // Peru
  'PE': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="12" height="24" fill="#D91023"/>
  <rect x="12" width="12" height="24" fill="#FFFFFF"/>
  <rect x="24" width="12" height="24" fill="#D91023"/>
</svg>''',

  // Thailand
  'TH': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="4" fill="#A51931"/>
  <rect y="4" width="36" height="4" fill="#FFFFFF"/>
  <rect y="8" width="36" height="8" fill="#2D2A4A"/>
  <rect y="16" width="36" height="4" fill="#FFFFFF"/>
  <rect y="20" width="36" height="4" fill="#A51931"/>
</svg>''',

  // Vietnam
  'VN': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#DA251D"/>
  <polygon points="18,5.2 19.6,10.0 24.6,10.0 20.6,13.0 22.1,17.8 18,14.9 13.9,17.8 15.4,13.0 11.4,10.0 16.4,10.0" fill="#FFFF00"/>
</svg>''',

  // Malaysia
  'MY': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#FFFFFF"/>
  <rect y="0" width="36" height="2.4" fill="#CC0001"/>
  <rect y="4.8" width="36" height="2.4" fill="#CC0001"/>
  <rect y="9.6" width="36" height="2.4" fill="#CC0001"/>
  <rect y="14.4" width="36" height="2.4" fill="#CC0001"/>
  <rect y="19.2" width="36" height="2.4" fill="#CC0001"/>
  <rect width="17" height="13.2" fill="#010066"/>
  <circle cx="7.4" cy="6.6" r="4.0" fill="#FFCC00"/>
  <circle cx="8.9" cy="6.6" r="3.3" fill="#010066"/>
  <circle cx="12.6" cy="6.6" r="1.9" fill="#FFCC00"/>
</svg>''',

  // Taiwan
  'TW': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#FE0000"/>
  <rect width="18" height="12" fill="#000095"/>
  <circle cx="9" cy="6" r="3.4" fill="#FFFFFF"/>
</svg>''',

  // China
  'CN': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#DE2910"/>
  <polygon points="6.6,3.4 7.6,6.3 10.6,6.3 8.2,8.1 9.1,11.0 6.6,9.2 4.1,11.0 5.0,8.1 2.6,6.3 5.6,6.3" fill="#FFDE00"/>
  <g fill="#FFDE00">
    <circle cx="12.6" cy="3.4" r="0.9"/>
    <circle cx="14.4" cy="5.6" r="0.9"/>
    <circle cx="14.4" cy="8.4" r="0.9"/>
    <circle cx="12.6" cy="10.6" r="0.9"/>
  </g>
</svg>''',

  // Hong Kong
  'HK': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#DE2910"/>
  <g fill="#FFFFFF">
    <circle cx="18" cy="7.5" r="2.3"/>
    <circle cx="22.3" cy="10.6" r="2.3"/>
    <circle cx="20.6" cy="15.6" r="2.3"/>
    <circle cx="15.4" cy="15.6" r="2.3"/>
    <circle cx="13.7" cy="10.6" r="2.3"/>
  </g>
  <circle cx="18" cy="12" r="1.4" fill="#DE2910"/>
</svg>''',

  // New Zealand
  'NZ': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#00247D"/>
  <path d="M0 0L18 12M18 0L0 12" stroke="#FFFFFF" stroke-width="2.4"/>
  <path d="M0 0L18 12M18 0L0 12" stroke="#CC142B" stroke-width="1.1"/>
  <path d="M9 0V12M0 6H18" stroke="#FFFFFF" stroke-width="3.6"/>
  <path d="M9 0V12M0 6H18" stroke="#CC142B" stroke-width="2.1"/>
  <g fill="#CC142B" stroke="#FFFFFF" stroke-width="0.6">
    <circle cx="27" cy="5.4" r="1.45"/>
    <circle cx="23.4" cy="10.6" r="1.45"/>
    <circle cx="30.8" cy="9.6" r="1.35"/>
    <circle cx="27.2" cy="18.4" r="1.6"/>
  </g>
</svg>''',

  // South Africa
  'ZA': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="12" fill="#E03C31"/>
  <rect y="12" width="36" height="12" fill="#001489"/>
  <path d="M0 0L16 12L0 24M16 12H36" stroke="#FFFFFF" stroke-width="6.8" fill="none"/>
  <path d="M0 0L16 12L0 24M16 12H36" stroke="#007749" stroke-width="4.4" fill="none"/>
  <polygon points="0,3.2 11.4,12 0,20.8" fill="#FFB81C"/>
  <polygon points="0,5.2 8.8,12 0,18.8" fill="#111111"/>
</svg>''',

  // United Arab Emirates
  'AE': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect x="9" width="27" height="8" fill="#00732F"/>
  <rect x="9" y="8" width="27" height="8" fill="#FFFFFF"/>
  <rect x="9" y="16" width="27" height="8" fill="#111111"/>
  <rect width="9" height="24" fill="#FF0000"/>
</svg>''',

  // Saudi Arabia
  'SA': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#006C35"/>
  <rect x="9" y="8.2" width="18" height="2.4" rx="1.2" fill="#FFFFFF"/>
  <rect x="10.5" y="14.2" width="15" height="1.6" rx="0.8" fill="#FFFFFF"/>
</svg>''',

  // Israel
  'IL': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#FFFFFF"/>
  <rect y="2.4" width="36" height="2.8" fill="#0038B8"/>
  <rect y="18.8" width="36" height="2.8" fill="#0038B8"/>
  <polygon points="18,7.4 22.1,14.5 13.9,14.5" stroke="#0038B8" stroke-width="1.2" fill="none"/>
  <polygon points="18,16.6 22.1,9.5 13.9,9.5" stroke="#0038B8" stroke-width="1.2" fill="none"/>
</svg>''',

  // Nigeria
  'NG': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="12" height="24" fill="#008751"/>
  <rect x="12" width="12" height="24" fill="#FFFFFF"/>
  <rect x="24" width="12" height="24" fill="#008751"/>
</svg>''',

  // Egypt
  'EG': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="8" fill="#CE1126"/>
  <rect y="8" width="36" height="8" fill="#FFFFFF"/>
  <rect y="16" width="36" height="8" fill="#111111"/>
  <rect x="16.4" y="9.8" width="3.2" height="4.4" rx="1.2" fill="#C09300"/>
</svg>''',

  // Pakistan
  'PK': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="9" height="24" fill="#FFFFFF"/>
  <rect x="9" width="27" height="24" fill="#01411C"/>
  <circle cx="22.4" cy="12" r="5.2" fill="#FFFFFF"/>
  <circle cx="24.2" cy="10.8" r="4.4" fill="#01411C"/>
  <circle cx="25.6" cy="9.2" r="1.2" fill="#FFFFFF"/>
</svg>''',

  // Bangladesh
  'BD': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 24">
  <rect width="36" height="24" fill="#006A4E"/>
  <circle cx="16.2" cy="12" r="6.2" fill="#F42A41"/>
</svg>''',
};
