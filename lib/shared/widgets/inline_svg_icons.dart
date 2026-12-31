import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/skift_theme.dart';
import 'aether_icons.dart';
import 'chroma_icons.dart';
import 'frosted_icons.dart';
import 'groove_icons.dart';
import 'lumino_icons.dart';
import 'prism_icons.dart';
import 'studio_icons.dart';

/// Canonical asset path for the default Guest Listener SVG profile avatar.
const String kGuestProfileAvatarAsset = 'assets/icons/guest_profile_avatar.svg';

/// Canonical asset path for the standalone Skift orca SVG mark.
const String kSkiftLogoMarkAsset = 'assets/brand/skift_logo_mark.svg';

/// Keep the guest orca recognizable on both paper settings surfaces.
String skiftGuestAvatarPaperSvg({required bool isDark}) {
  final avatar = kInlineSvgIcons[kGuestProfileAvatarAsset]!;
  return isDark ? avatar : avatar.replaceAll('#FFE9C8', '#FFFFFF');
}

/// Crisp Material 3 (Material Symbols Rounded) settings gear SVG icon.
const String kMaterial3SettingsIconSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path d="M10.825 22q-.675 0-1.162-.45t-.588-1.1L8.85 18.8q-.325-.125-.612-.3t-.563-.375l-1.55.65q-.625.275-1.25.05t-.975-.8l-1.175-2.05q-.35-.575-.2-1.225t.675-1.075l1.325-1Q4.5 12.5 4.5 12.337v-.675q0-.162.025-.337l-1.325-1Q2.675 9.9 2.525 9.25t.2-1.225L3.9 5.975q.35-.575.975-.8t1.25.05l1.55.65q.275-.2.575-.375t.6-.3l.225-1.65q.1-.65.588-1.1T10.825 2h2.35q.675 0 1.163.45t.587 1.1l.225 1.65q.325.125.613.3t.562.375l1.55-.65q.625-.275 1.25-.05t.975.8l1.175 2.05q.35.575.2 1.225t-.675 1.075l-1.325 1q.025.175.025.338v.674q0 .163-.05.338l1.325 1q.525.425.675 1.075t-.2 1.225l-1.2 2.05q-.35.575-.975.8t-1.25-.05l-1.5-.65q-.275.2-.575.375t-.6.3l-.225 1.65q-.1.65-.587 1.1t-1.163.45h-2.35Zm1.225-6.5q1.45 0 2.475-1.025T15.55 12q0-1.45-1.025-2.475T12.05 8.5q-1.475 0-2.488 1.025T8.55 12q0 1.45 1.012 2.475T12.05 15.5Z" stroke="#000000" stroke-width="1.85" stroke-linejoin="round" fill="none"/>
</svg>''';

/// Canonical asset path for the upgraded Buy me a coffee SVG badge icon.
const String kBuyMeACoffeeIconAsset = 'assets/icons/jigg_buy_me_a_coffee.svg';

/// Canonical asset path for the official Buy me a coffee full logo SVG.
const String kBuyMeACoffeeFullLogoAsset = 'assets/icons/bmc-full-logo.svg';

/// Canonical asset paths for Philippine direct donation channels.
const String kGcashLogoAsset = 'assets/icons/gcash_logo.svg';
const String kGcashIconAsset = 'assets/icons/gcash_icon.svg';
const String kMayaLogoAsset = 'assets/icons/maya_logo.svg';
const String kMayaIconAsset = 'assets/icons/maya_icon.svg';
const String kBankTransferIconAsset = 'assets/icons/bank_transfer.svg';

/// Canonical asset paths for Cloud account badge & Account Settings quick actions.
const String kCloudStorageIconAsset = 'assets/icons/jigg_cloud_storage.svg';
const String kQrCodeIconAsset = 'assets/icons/jigg_qr_code.svg';
const String kCloudSyncIconAsset = 'assets/icons/jigg_cloud_sync.svg';
const String kSecurityShieldIconAsset = 'assets/icons/jigg_security_shield.svg';
const String kAccountSettingsIconAsset =
    'assets/icons/jigg_account_settings.svg';
const String kCreditsIconAsset = 'assets/icons/jigg_credits.svg';
const String kRedeemIconAsset = 'assets/icons/jigg_redeem.svg';
const String kClipboardPasteIconAsset = 'assets/icons/jigg_clipboard_paste.svg';
const String kAccessCodeIconAsset = 'assets/icons/jigg_access_code.svg';

/// Canonical asset paths for sculpted Skift play/resume & pause SVG icons.
const String kTyfsPlayIconAsset = 'assets/icons/tyfs_play.svg';
const String kTyfsPauseIconAsset = 'assets/icons/tyfs_pause.svg';

/// Canonical asset paths for sculpted Skift heart outline & filled SVG icons.
const String kTyfsHeartIconAsset = 'assets/icons/tyfs_heart.svg';
const String kTyfsHeartFilledIconAsset = 'assets/icons/tyfs_heart_filled.svg';

/// Canonical asset paths for full-color Integrations & Home Widget logos.
const String kIntegrationLastFmIconAsset =
    'assets/icons/integration_lastfm.svg';
const String kIntegrationListenBrainzIconAsset =
    'assets/icons/integration_listenbrainz.svg';
const String kIntegrationDiscordIconAsset =
    'assets/icons/integration_discord.svg';
const String kIntegrationHomeWidgetIconAsset =
    'assets/icons/integration_home_widget.svg';

/// Canonical asset paths for outline SVG icons in standalone Settings sections.
const String kSettingsPlayerAppearanceIconAsset =
    'assets/icons/settings_player_appearance.svg';
const String kSettingsNavigationMenuIconAsset =
    'assets/icons/settings_navigation_menu.svg';
const String kSettingsColorSchemeIconAsset =
    'assets/icons/settings_color_scheme.svg';
const String kSettingsAppFontIconAsset =
    'assets/icons/settings_app_font.svg';
const String kSettingsFontSizeIconAsset =
    'assets/icons/settings_font_size.svg';
const String kSettingsUiStyleIconAsset =
    'assets/icons/settings_ui_style.svg';
const String kSettingsSearchGenreCardsIconAsset =
    'assets/icons/settings_search_genre_cards.svg';
const String kSettingsLibraryMoodsIconAsset =
    'assets/icons/settings_library_moods.svg';
const String kSettingsUiIconsIconAsset =
    'assets/icons/settings_ui_icons.svg';
const String kSettingsAudioQualityIconAsset =
    'assets/icons/settings_audio_quality.svg';
const String kSettingsProviderExtensionsIconAsset =
    'assets/icons/settings_provider_extensions.svg';
const String kSettingsPlaybackIconAsset =
    'assets/icons/settings_playback.svg';
const String kSettingsSoundsMotionIconAsset =
    'assets/icons/settings_sounds_motion.svg';
const String kSettingsStorageIconAsset =
    'assets/icons/settings_storage.svg';
const String kSettingsMiscIconAsset =
    'assets/icons/settings_misc.svg';

/// Inline SVG markup mirror for custom icon assets added in `assets/icons/`.
///
/// Using [SvgPicture.string] when a path matches this registry guarantees every
/// custom SVG renders cleanly even across Hot Reload / Hot Restart without
/// waiting for a full APK asset-manifest rebuild, while keeping the canonical
/// `.svg` files in `assets/icons/` 1:1 in sync.
const Map<String, String> kInlineSvgIcons = <String, String>{
  'assets/icons/tyfs_play.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path d="M 7.84 6.16 C 8.52 9.58 8.52 14.42 7.84 17.84 C 7.47 19.69 8.90 19.59 10.69 19.01 C 14.49 17.76 17.76 15.61 20.65 13.26 C 22.16 12.04 22.16 11.96 20.65 10.74 C 17.76 8.39 14.49 6.24 10.69 4.99 C 8.90 4.41 7.47 4.31 7.84 6.16 Z" fill="#FFFFFF" fill-opacity="0.24"/>
  <path d="M 6.43 6.21 C 7.11 9.61 7.11 14.39 6.43 17.79 C 6.06 19.61 7.47 19.51 9.23 18.93 C 12.99 17.71 16.22 15.57 19.08 13.24 C 20.55 12.04 20.55 11.96 19.08 10.76 C 16.22 8.43 12.99 6.29 9.23 5.07 C 7.47 4.49 6.06 4.39 6.43 6.21 Z" fill="#FFFFFF"/>
</svg>''',
  'assets/icons/tyfs_pause.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <rect x="4.3" y="3.2" width="6.0" height="17.6" rx="3.0" fill="#FFFFFF" fill-opacity="0.18"/>
  <rect x="13.7" y="3.2" width="6.0" height="17.6" rx="3.0" fill="#FFFFFF" fill-opacity="0.18"/>
  <rect x="5.2" y="4.1" width="4.2" height="15.8" rx="2.1" fill="#FFFFFF"/>
  <rect x="14.6" y="4.1" width="4.2" height="15.8" rx="2.1" fill="#FFFFFF"/>
</svg>''',
  'assets/icons/tyfs_heart.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path d="M12 20.1c-.42 0-.82-.14-1.18-.4C7.25 17.1 3.55 13.82 3.55 9.35c0-2.82 2.18-4.95 4.88-4.95 1.54 0 2.92.76 3.57 1.98.65-1.22 2.03-1.98 3.57-1.98 2.7 0 4.88 2.13 4.88 4.95 0 4.47-3.7 7.75-7.27 10.35-.36.26-.76.4-1.18.4Z" fill="#FFFFFF" fill-opacity="0.14" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M6.45 9.1a2.35 2.35 0 0 1 2.25-2.15" stroke="#FFFFFF" stroke-width="1.35" stroke-linecap="round" stroke-opacity="0.58"/>
</svg>''',
  'assets/icons/tyfs_heart_filled.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path d="M12 21.15c-.5 0-.99-.16-1.42-.47C6.65 17.82 2.45 14.18 2.45 9.25c0-3.38 2.6-5.95 5.8-5.95 1.72 0 3.16.78 3.75 1.98.59-1.2 2.03-1.98 3.75-1.98 3.2 0 5.8 2.57 5.8 5.95 0 4.93-4.2 8.57-8.13 11.43-.43.31-.92.47-1.42.47Z" fill="#FFFFFF" fill-opacity="0.22"/>
  <path d="M12 20.1c-.42 0-.82-.14-1.18-.4C7.25 17.1 3.55 13.82 3.55 9.35c0-2.82 2.18-4.95 4.88-4.95 1.54 0 2.92.76 3.57 1.98.65-1.22 2.03-1.98 3.57-1.98 2.7 0 4.88 2.13 4.88 4.95 0 4.47-3.7 7.75-7.27 10.35-.36.26-.76.4-1.18.4Z" fill="#FFFFFF"/>
</svg>''',
  'assets/icons/nav_radio.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
  <rect x="3" y="9" width="18" height="11.5" rx="3" fill="#FFFFFF" fill-opacity="0.14"/>
  <path d="M6.5 9 16.5 4.2"/>
  <circle cx="8.5" cy="14.75" r="2.6" fill="#FFFFFF" fill-opacity="0.22"/>
  <path d="M14.5 13h3.5"/>
  <path d="M14.5 16.5h3.5"/>
</svg>''',
  'assets/icons/nav_library.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
  <path d="M4 19.5V5.5A1.5 1.5 0 0 1 5.5 4h2A1.5 1.5 0 0 1 9 5.5v14A1.5 1.5 0 0 1 7.5 21h-2A1.5 1.5 0 0 1 4 19.5Z" />
  <path d="M11 19.5V7.5A1.5 1.5 0 0 1 12.5 6h2A1.5 1.5 0 0 1 16 7.5v12a1.5 1.5 0 0 1-1.5 1.5h-2a1.5 1.5 0 0 1-1.5-1.5Z" />
  <path d="m18.2 6.8 2.4 12.4a1.2 1.2 0 0 1-.95 1.4l-.85.16a1.2 1.2 0 0 1-1.4-.95L15 7.4a1.2 1.2 0 0 1 .95-1.4l.85-.16a1.2 1.2 0 0 1 1.4.96Z" />
</svg>''',
  'assets/icons/cover_sync.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">
  <path d="M21 12a9 9 0 0 0-9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/>
  <path d="M3 3v5h5"/>
  <path d="M3 12a9 9 0 0 0 9 9 9.75 9.75 0 0 0 6.74-2.74L21 16"/>
  <path d="M16 16h5v5"/>
</svg>''',
  'assets/icons/local_tracks.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <path d="M9 17.5V6.4a1.2 1.2 0 0 1 .92-1.17l8.6-2.05A1.2 1.2 0 0 1 20 4.35V15.5"/>
  <path d="M9 10.2 20 7.6"/>
  <circle cx="6.5" cy="17.5" r="2.6" fill="#FFFFFF" fill-opacity="0.22"/>
  <circle cx="17.5" cy="15.5" r="2.6" fill="#FFFFFF" fill-opacity="0.22"/>
</svg>''',
  'assets/icons/local_albums.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="9" fill="#FFFFFF" fill-opacity="0.16"/>
  <path d="M7.2 9.4A5.5 5.5 0 0 1 11 6.6"/>
  <path d="M16.8 14.6A5.5 5.5 0 0 1 13 17.4"/>
  <circle cx="12" cy="12" r="2.8" fill="#FFFFFF" fill-opacity="0.28"/>
  <circle cx="12" cy="12" r="0.85" fill="#FFFFFF" stroke="none"/>
</svg>''',
  'assets/icons/local_artists.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="10" cy="8.2" r="3.6" fill="#FFFFFF" fill-opacity="0.22"/>
  <path d="M3.5 19.5c.6-3.4 3.2-5.4 6.5-5.4s5.9 2 6.5 5.4" fill="#FFFFFF" fill-opacity="0.14"/>
  <path d="M17.5 6.8a4.2 4.2 0 0 1 0 5.4"/>
  <path d="M20 4.8a7 7 0 0 1 0 9.4"/>
</svg>''',
  'assets/icons/local_folders.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <path d="M3.2 7.2A2.2 2.2 0 0 1 5.4 5h4.1a2 2 0 0 1 1.5.68l1.2 1.32h6.4a2.2 2.2 0 0 1 2.2 2.2v7.6a2.2 2.2 0 0 1-2.2 2.2H5.4a2.2 2.2 0 0 1-2.2-2.2V7.2Z" fill="#FFFFFF" fill-opacity="0.18"/>
  <path d="M3.2 10.2h17.6"/>
</svg>''',
  'assets/icons/lib_liked.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#855CF8" />
  <path d="M24 34.4C24 34.4 13.5 27.6 13.5 20.4C13.5 16.6 16.4 14 19.7 14C21.8 14 23.2 15.1 24 16.7C24.8 15.1 26.2 14 28.3 14C31.6 14 34.5 16.6 34.5 20.4C34.5 27.6 24 34.4 24 34.4Z" fill="#FFFFFF" />
</svg>''',
  'assets/icons/lib_downloads.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#10B981" />
  <path d="M24 14V28.5M24 28.5L18.5 23M24 28.5L29.5 23" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" />
  <path d="M15.5 31.5V33C15.5 34.1 16.4 35 17.5 35H30.5C31.6 35 32.5 34.1 32.5 33V31.5" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" />
</svg>''',
  'assets/icons/lib_device.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#1FA7CE" />
  <path d="M14 17.5C14 15.8 15.3 14.5 17 14.5H21.2L23.5 17H31C32.7 17 34 18.3 34 20V30.5C34 32.2 32.7 33.5 31 33.5H17C15.3 33.5 14 32.2 14 30.5V17.5Z" stroke="#FFFFFF" stroke-width="2.3" stroke-linejoin="round" />
  <path d="M24 21.5V29M24 29L21 26.2M24 29L27 26.2" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round" />
</svg>''',
  'assets/icons/lib_playlists.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#DDB7F9" />
  <path d="M14.5 17.5H28.5M14.5 23.5H25.5M14.5 29.5H21.5" stroke="#1A1520" stroke-width="2.5" stroke-linecap="round" />
  <path d="M29.5 28.8V19.5L35 18V27.2" stroke="#1A1520" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round" />
  <circle cx="27.5" cy="29.5" r="2.4" fill="#1A1520" />
  <circle cx="33" cy="27.8" r="2.4" fill="#1A1520" />
</svg>''',
  'assets/icons/jigg_about.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="9" fill="#FFFFFF" fill-opacity="0.2"/>
  <path d="M12 16v-4.2"/>
  <circle cx="12" cy="8.2" r="0.9" fill="#FFFFFF"/>
</svg>''',
  'assets/icons/jigg_device.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <rect x="5" y="3" width="14" height="18" rx="3" fill="#FFFFFF" fill-opacity="0.18"/>
  <path d="M10.5 17.5h3"/>
  <path d="M9 7.5h6"/>
</svg>''',
  'assets/icons/jigg_headphones.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M3 14v-2a9 9 0 0 1 18 0v2"/>
  <rect x="2.5" y="13.5" width="4.5" height="6.5" rx="2" fill="#FFFFFF" fill-opacity="0.22"/>
  <rect x="17" y="13.5" width="4.5" height="6.5" rx="2" fill="#FFFFFF" fill-opacity="0.22"/>
</svg>''',
  'assets/icons/jigg_heart.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M12 20.5S3.5 14.9 3.5 8.8A4.8 4.8 0 0 1 12 5.8a4.8 4.8 0 0 1 8.5 3c0 6.1-8.5 11.7-8.5 11.7Z" fill="#FFFFFF" fill-opacity="0.24"/>
</svg>''',
  'assets/icons/jigg_moon.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79Z" fill="#FFFFFF" fill-opacity="0.22"/>
  <path d="M18.5 4.5v2M17.5 5.5h2"/>
</svg>''',
  'assets/icons/jigg_motion.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M5.9 7.5a5 5 0 0 0 0 9" stroke-opacity="0.42"/>
  <path d="M10.2 6.7a5.5 5.5 0 0 0 0 10.6" stroke-opacity="0.72"/>
  <circle cx="15.5" cy="12" r="5.5" fill="#FFFFFF" fill-opacity="0.22"/>
  <circle cx="15.5" cy="12" r="1.9" fill="#FFFFFF" stroke="none"/>
</svg>''',
  'assets/icons/jigg_quality.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <rect x="3" y="4" width="18" height="16" rx="4" fill="#FFFFFF" fill-opacity="0.16"/>
  <path d="M7 15v-4M10.5 16V8M14 14v-2.5M17.5 15.5V9.5"/>
</svg>''',
  'assets/icons/jigg_radio.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="2.2" fill="#FFFFFF" fill-opacity="0.35"/>
  <path d="M8.5 8.5a5 5 0 0 0 0 7M15.5 8.5a5 5 0 0 1 0 7"/>
  <path d="M5.6 5.6a9 9 0 0 0 0 12.8M18.4 5.6a9 9 0 0 1 0 12.8" stroke-opacity="0.72"/>
</svg>''',
  'assets/icons/jigg_replay.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="8" fill="#FFFFFF" fill-opacity="0.14" stroke="none"/>
  <path d="M20 12a8 8 0 1 1-2.34-5.66L20 8.5"/>
  <path d="M20 4v4.5h-4.5"/>
</svg>''',
  'assets/icons/jigg_settings.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="3.2" fill="#FFFFFF" fill-opacity="0.22"/>
  <path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.85 1 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1Z"/>
</svg>''',
  'assets/icons/jigg_sound.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M11 5 6 9H3v6h3l5 4V5Z" fill="#FFFFFF" fill-opacity="0.24"/>
  <path d="M15.5 8.8a4.8 4.8 0 0 1 0 6.4"/>
  <path d="M18.6 6.2a8.5 8.5 0 0 1 0 11.6"/>
</svg>''',
  'assets/icons/jigg_stats.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <rect x="4" y="12" width="4" height="8" rx="1.5" fill="#FFFFFF" fill-opacity="0.22"/>
  <rect x="10" y="7" width="4" height="13" rx="1.5" fill="#FFFFFF" fill-opacity="0.32"/>
  <rect x="16" y="4" width="4" height="16" rx="1.5" fill="#FFFFFF" fill-opacity="0.22"/>
</svg>''',
  'assets/icons/jigg_sun.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="4.5" fill="#FFFFFF" fill-opacity="0.24"/>
  <path d="M12 2.5v2.2M12 19.3v2.2M4.93 4.93l1.56 1.56M17.51 17.51l1.56 1.56M2.5 12h2.2M19.3 12h2.2M4.93 19.07l1.56-1.56M17.51 6.49l1.56-1.56"/>
</svg>''',
  'assets/icons/jigg_timer.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="13" r="8" fill="#FFFFFF" fill-opacity="0.2"/>
  <path d="M12 9v4l2.5 2"/>
  <path d="M9.5 2.5h5M5.2 5.2l-1.7 1.7M18.8 5.2l1.7 1.7"/>
</svg>''',
  'assets/icons/jigg_appearance.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M12 3a9 9 0 0 0 0 18h1.5a2.5 2.5 0 0 0 2.5-2.5c0-.62-.23-1.18-.6-1.61-.35-.4-.55-.92-.55-1.46A1.93 1.93 0 0 1 16.78 13.5H18a3 3 0 0 0 3-3A7.5 7.5 0 0 0 12 3Z" fill="#FFFFFF" fill-opacity="0.18"/>
  <circle cx="8.2" cy="10.2" r="1.15" fill="#FFFFFF" stroke="none"/>
  <circle cx="11.8" cy="7.6" r="1.15" fill="#FFFFFF" stroke="none"/>
  <circle cx="15.8" cy="9.4" r="1.15" fill="#FFFFFF" stroke="none"/>
</svg>''',
  'assets/icons/jigg_genre_cards.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <rect x="3.4" y="3.8" width="7.8" height="10.2" rx="2.4" fill="#FFFFFF" fill-opacity="0.22"/>
  <rect x="12.8" y="3.8" width="7.8" height="6.2" rx="2.2" fill="#FFFFFF" fill-opacity="0.14"/>
  <rect x="3.4" y="15.6" width="7.8" height="4.6" rx="1.9" fill="#FFFFFF" fill-opacity="0.14"/>
  <rect x="12.8" y="11.6" width="7.8" height="8.6" rx="2.4" fill="#FFFFFF" fill-opacity="0.2"/>
  <path d="M6.2 9.4V7.3L8.8 6.8V8.8" stroke-width="1.35"/>
  <circle cx="5.7" cy="9.6" r="0.7" fill="#FFFFFF" stroke="none"/>
</svg>''',
  'assets/icons/jigg_contrast.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="8.5" fill="#FFFFFF" fill-opacity="0.16"/>
  <path d="M12 3.5a8.5 8.5 0 0 1 0 17V3.5Z" fill="#FFFFFF" fill-opacity="0.85" stroke="none"/>
  <circle cx="12" cy="12" r="8.5"/>
</svg>''',
  'assets/icons/jigg_offline.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M6.5 18h11a4 4 0 0 0 1.4-7.75A5.5 5.5 0 0 0 9.1 7.2" fill="#FFFFFF" fill-opacity="0.18"/>
  <path d="M6.2 10.6A3.8 3.8 0 0 0 6.5 18h9.8"/>
  <path d="M3.5 3.5 20.5 20.5"/>
</svg>''',
  'assets/icons/jigg_stream.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="2.4" fill="#FFFFFF" fill-opacity="0.9"/>
  <path d="M7.8 7.8a6 6 0 0 0 0 8.4M16.2 7.8a6 6 0 0 1 0 8.4"/>
  <path d="M4.8 4.8a10.2 10.2 0 0 0 0 14.4M19.2 4.8a10.2 10.2 0 0 1 0 14.4"/>
</svg>''',
  'assets/icons/jigg_video.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <rect x="2.5" y="4.5" width="19" height="15" rx="3.2" fill="#FFFFFF" fill-opacity="0.22"/>
  <polygon points="10 9.2 15.6 12 10 14.8 10 9.2" fill="#FFFFFF"/>
</svg>''',
  kCloudStorageIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <path d="M6.4 18.5h11a4.1 4.1 0 0 0 .85-8.11A5.85 5.85 0 0 0 6.85 8.9 3.85 3.85 0 0 0 6.4 18.5Z" fill="#FFFFFF" fill-opacity="0.22"/>
  <rect x="8.6" y="13.2" width="6.8" height="2.4" rx="1.2" fill="#FFFFFF" fill-opacity="0.34" stroke-width="1.4"/>
  <circle cx="10.4" cy="14.4" r="0.55" fill="#FFFFFF" stroke="none"/>
  <path d="M12.2 14.4h1.9" stroke-width="1.4"/>
</svg>''',
  kQrCodeIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <rect x="3.2" y="3.2" width="6.6" height="6.6" rx="1.5" fill="#FFFFFF" fill-opacity="0.22"/>
  <rect x="14.2" y="3.2" width="6.6" height="6.6" rx="1.5" fill="#FFFFFF" fill-opacity="0.22"/>
  <rect x="3.2" y="14.2" width="6.6" height="6.6" rx="1.5" fill="#FFFFFF" fill-opacity="0.22"/>
  <rect x="5.6" y="5.6" width="1.8" height="1.8" rx="0.4" fill="#FFFFFF" stroke="none"/>
  <rect x="16.6" y="5.6" width="1.8" height="1.8" rx="0.4" fill="#FFFFFF" stroke="none"/>
  <rect x="5.6" y="16.6" width="1.8" height="1.8" rx="0.4" fill="#FFFFFF" stroke="none"/>
  <path d="M14.2 14.2h2.2v2.2h-2.2z" fill="#FFFFFF" fill-opacity="0.32"/>
  <path d="M18.6 14.2h2.2v2.4"/>
  <path d="M14.2 19.2v1.6h3.2"/>
  <path d="M19.2 19.2h1.6v1.6"/>
</svg>''',
  kCloudSyncIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <path d="M6.4 17.8h10.8a4 4 0 0 0 .85-7.9A5.65 5.65 0 0 0 6.9 8.45 3.75 3.75 0 0 0 6.4 17.8Z" fill="#FFFFFF" fill-opacity="0.2"/>
  <path d="M9.7 13.4a2.6 2.6 0 0 1 4.2-1.2l.6.6"/>
  <path d="M14.5 10.9v1.9h-1.9"/>
  <path d="M14.3 14.6a2.6 2.6 0 0 1-4.2 1.2l-.6-.6"/>
  <path d="M9.5 17.1v-1.9h1.9"/>
</svg>''',
  kSecurityShieldIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <path d="M12 2.8 19.2 5.6v5.7c0 4.6-3.05 8.45-7.2 9.9-4.15-1.45-7.2-5.3-7.2-9.9V5.6L12 2.8Z" fill="#FFFFFF" fill-opacity="0.2"/>
  <rect x="9.1" y="10.8" width="5.8" height="4.4" rx="1.2" fill="#FFFFFF" fill-opacity="0.28" stroke-width="1.5"/>
  <path d="M10.4 10.8V9.5a1.6 1.6 0 0 1 3.2 0v1.3" stroke-width="1.5"/>
</svg>''',
  kAccountSettingsIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="9.6" cy="7.6" r="3.4" fill="#FFFFFF" fill-opacity="0.22"/>
  <path d="M3.8 19.2a5.8 5.8 0 0 1 8.8-4.95" />
  <circle cx="17" cy="16.5" r="2.2" fill="#FFFFFF" fill-opacity="0.24"/>
  <path d="M17 12.8v1.1M17 19.1v1.1M13.3 16.5h1.1M19.6 16.5h1.1M14.4 13.9l.8.8M18.8 18.3l.8.8M19.6 13.9l-.8.8M15.2 18.3l-.8.8" stroke-width="1.55"/>
</svg>''',
  kCreditsIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" fill="none" role="img" aria-label="Skift Credits">
  <defs>
    <clipPath id="lc-face-clip">
      <circle cx="30.6" cy="30.2" r="24.0"/>
    </clipPath>
    <radialGradient id="lc-shadow" cx="33.5" cy="57.2" r="19.5" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#000000" stop-opacity="0.34"/>
      <stop offset="68%" stop-color="#000000" stop-opacity="0.12"/>
      <stop offset="100%" stop-color="#000000" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="lc-extrude-grad" x1="12" y1="14" x2="54" y2="54" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#F6CE69"/>
      <stop offset="30%" stop-color="#C97908"/>
      <stop offset="62%" stop-color="#7D4102"/>
      <stop offset="86%" stop-color="#B06206"/>
      <stop offset="100%" stop-color="#E7A62E"/>
    </linearGradient>
    <linearGradient id="lc-outer-face" x1="11" y1="9" x2="50" y2="51" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFF9D9"/>
      <stop offset="28%" stop-color="#FFD86B"/>
      <stop offset="64%" stop-color="#F3A216"/>
      <stop offset="100%" stop-color="#C36D04"/>
    </linearGradient>
    <linearGradient id="lc-rim-shine" x1="12" y1="10" x2="48" y2="49" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.92"/>
      <stop offset="38%" stop-color="#FFEBA0" stop-opacity="0.48"/>
      <stop offset="72%" stop-color="#9A4E02" stop-opacity="0.42"/>
      <stop offset="100%" stop-color="#FFE082" stop-opacity="0.65"/>
    </linearGradient>
    <radialGradient id="lc-inner-dish" cx="36" cy="36" r="22" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFCA4A"/>
      <stop offset="48%" stop-color="#E38B0C"/>
      <stop offset="85%" stop-color="#B85F04"/>
      <stop offset="100%" stop-color="#944702"/>
    </radialGradient>
    <linearGradient id="lc-emblem-body" x1="22" y1="18" x2="40" y2="42" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFDF2"/>
      <stop offset="35%" stop-color="#FFE794"/>
      <stop offset="75%" stop-color="#F7B124"/>
      <stop offset="100%" stop-color="#D47E06"/>
    </linearGradient>
    <linearGradient id="lc-emblem-facet" x1="23" y1="19" x2="36" y2="31" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.92"/>
      <stop offset="65%" stop-color="#FFF3BD" stop-opacity="0.45"/>
      <stop offset="100%" stop-color="#F5B324" stop-opacity="0"/>
    </linearGradient>
    <radialGradient id="lc-lilac-bounce" cx="37" cy="36" r="14" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#F2C6FF" stop-opacity="0.34"/>
      <stop offset="65%" stop-color="#E3B3FA" stop-opacity="0.1"/>
      <stop offset="100%" stop-color="#E3B3FA" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="lc-top-gloss" cx="20" cy="17" r="22" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.68"/>
      <stop offset="52%" stop-color="#FFF4C2" stop-opacity="0.2"/>
      <stop offset="100%" stop-color="#FFFFFF" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <ellipse cx="33.2" cy="57.2" rx="18.8" ry="3.8" fill="url(#lc-shadow)"/>
  <circle cx="33.4" cy="33.6" r="24.0" fill="url(#lc-extrude-grad)"/>
  <path d="M51.8 20.6A24.0 24.0 0 0 1 19.6 52.8" stroke="#FFE69A" stroke-opacity="0.34" stroke-width="1.3" stroke-linecap="round"/>
  <g clip-path="url(#lc-face-clip)">
    <circle cx="30.6" cy="30.2" r="24.0" fill="url(#lc-outer-face)"/>
    <path d="M9.5 23.0L38.0 3.0L46.5 9.2L15.8 31.4Z" fill="#FFFFFF" fill-opacity="0.22"/>
    <circle cx="20.0" cy="17.0" r="22.0" fill="url(#lc-top-gloss)"/>
  </g>
  <circle cx="30.6" cy="30.2" r="23.3" stroke="url(#lc-rim-shine)" stroke-width="1.4"/>
  <circle cx="30.6" cy="30.2" r="18.2" fill="url(#lc-inner-dish)"/>
  <circle cx="30.6" cy="30.2" r="18.2" fill="url(#lc-lilac-bounce)"/>
  <path d="M16.8 42.1A18.2 18.2 0 0 1 42.6 16.5" stroke="#7A3600" stroke-opacity="0.52" stroke-width="1.5" stroke-linecap="round"/>
  <path d="M43.8 18.1A18.2 18.2 0 0 1 18.4 43.4" stroke="#FFEBA4" stroke-opacity="0.62" stroke-width="1.35" stroke-linecap="round"/>
  <path d="M25.6 22.1C25.6 20.4 27.45 19.35 28.92 20.22L41.9 27.95C43.32 28.8 43.32 30.86 41.9 31.71L28.92 39.44C27.45 40.31 25.6 39.26 25.6 37.56V22.1Z" transform="translate(1.5 2.0)" fill="#6C3000" fill-opacity="0.46"/>
  <path d="M25.6 22.1C25.6 20.4 27.45 19.35 28.92 20.22L41.9 27.95C43.32 28.8 43.32 30.86 41.9 31.71L28.92 39.44C27.45 40.31 25.6 39.26 25.6 37.56V22.1Z" fill="url(#lc-emblem-body)" stroke="#FFF9D6" stroke-opacity="0.72" stroke-width="0.9" stroke-linejoin="round"/>
  <path d="M26.5 22.5C26.5 21.45 27.64 20.8 28.54 21.34L39.6 27.95L26.5 30.8V22.5Z" fill="url(#lc-emblem-facet)"/>
  <path d="M16.8 10.6L17.9 13.7L21.0 14.8L17.9 15.9L16.8 19.0L15.7 15.9L12.6 14.8L15.7 13.7L16.8 10.6Z" fill="#FFFFFF" fill-opacity="0.94"/>
</svg>''',
  kRedeemIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" fill="none" role="img" aria-label="Redeem Promo Code">
  <defs>
    <radialGradient id="lr-shadow" cx="32.5" cy="54.2" r="22" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#000000" stop-opacity="0.34"/>
      <stop offset="68%" stop-color="#000000" stop-opacity="0.1"/>
      <stop offset="100%" stop-color="#000000" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="lr-extrude" x1="8" y1="20" x2="56" y2="52" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#E59C18"/>
      <stop offset="42%" stop-color="#A65A04"/>
      <stop offset="78%" stop-color="#6B3401"/>
      <stop offset="100%" stop-color="#B86B08"/>
    </linearGradient>
    <linearGradient id="lr-ticket-face" x1="10" y1="14" x2="54" y2="48" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFF9D6"/>
      <stop offset="28%" stop-color="#FFD966"/>
      <stop offset="68%" stop-color="#F29F14"/>
      <stop offset="100%" stop-color="#C96F04"/>
    </linearGradient>
    <linearGradient id="lr-stub-face" x1="40" y1="15" x2="56" y2="46" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFE696"/>
      <stop offset="55%" stop-color="#E89310"/>
      <stop offset="100%" stop-color="#B56003"/>
    </linearGradient>
    <linearGradient id="lr-rim-shine" x1="10" y1="14" x2="54" y2="46" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.95"/>
      <stop offset="45%" stop-color="#FFEBA0" stop-opacity="0.45"/>
      <stop offset="100%" stop-color="#FFF2B8" stop-opacity="0.6"/>
    </linearGradient>
    <linearGradient id="lr-gem" x1="19" y1="21" x2="35" y2="40" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFF4FF"/>
      <stop offset="38%" stop-color="#EAB8FF"/>
      <stop offset="78%" stop-color="#BA6DF5"/>
      <stop offset="100%" stop-color="#7B35B8"/>
    </linearGradient>
    <linearGradient id="lr-gem-facet" x1="20" y1="21" x2="30" y2="30" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.92"/>
      <stop offset="100%" stop-color="#EAB8FF" stop-opacity="0"/>
    </linearGradient>
    <radialGradient id="lr-top-gloss" cx="20" cy="18" r="24" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.58"/>
      <stop offset="58%" stop-color="#FFF3C2" stop-opacity="0.14"/>
      <stop offset="100%" stop-color="#FFFFFF" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <ellipse cx="32.5" cy="54.2" rx="22.5" ry="3.8" fill="url(#lr-shadow)"/>
  <g transform="rotate(-7 32 32)">
    <path d="M9.5 18.0C9.5 15.2 11.7 13.0 14.5 13.0H49.5C52.3 13.0 54.5 15.2 54.5 18.0V24.6C51.6 25.0 49.4 27.5 49.4 30.5C49.4 33.5 51.6 36.0 54.5 36.4V43.0C54.5 45.8 52.3 48.0 49.5 48.0H14.5C11.7 48.0 9.5 45.8 9.5 43.0V36.4C12.4 36.0 14.6 33.5 14.6 30.5C14.6 27.5 12.4 25.0 9.5 24.6V18.0Z" transform="translate(1.8 3.6)" fill="url(#lr-extrude)"/>
    <path d="M9.5 18.0C9.5 15.2 11.7 13.0 14.5 13.0H49.5C52.3 13.0 54.5 15.2 54.5 18.0V24.6C51.6 25.0 49.4 27.5 49.4 30.5C49.4 33.5 51.6 36.0 54.5 36.4V43.0C54.5 45.8 52.3 48.0 49.5 48.0H14.5C11.7 48.0 9.5 45.8 9.5 43.0V36.4C12.4 36.0 14.6 33.5 14.6 30.5C14.6 27.5 12.4 25.0 9.5 24.6V18.0Z" fill="url(#lr-ticket-face)"/>
    <path d="M40.2 13.0H49.5C52.3 13.0 54.5 15.2 54.5 18.0V24.6C51.6 25.0 49.4 27.5 49.4 30.5C49.4 33.5 51.6 36.0 54.5 36.4V43.0C54.5 45.8 52.3 48.0 49.5 48.0H40.2V13.0Z" fill="url(#lr-stub-face)" fill-opacity="0.72"/>
    <path d="M12.0 16.5L36.5 13.0L44.5 13.0L16.5 44.5L9.5 42.5V36.4C12.4 36.0 14.6 33.5 14.6 30.5C14.6 27.5 12.4 25.0 9.5 24.6V18.0Z" fill="#FFFFFF" fill-opacity="0.16"/>
    <circle cx="20" cy="18" r="22" fill="url(#lr-top-gloss)"/>
    <path d="M9.5 18.0C9.5 15.2 11.7 13.0 14.5 13.0H49.5C52.3 13.0 54.5 15.2 54.5 18.0V24.6C51.6 25.0 49.4 27.5 49.4 30.5C49.4 33.5 51.6 36.0 54.5 36.4V43.0C54.5 45.8 52.3 48.0 49.5 48.0H14.5C11.7 48.0 9.5 45.8 9.5 43.0V36.4C12.4 36.0 14.6 33.5 14.6 30.5C14.6 27.5 12.4 25.0 9.5 24.6V18.0Z" stroke="url(#lr-rim-shine)" stroke-width="1.35" stroke-linejoin="round"/>
    <circle cx="40.2" cy="19.0" r="1.45" fill="#7D3D02" fill-opacity="0.46"/>
    <circle cx="40.2" cy="24.7" r="1.45" fill="#7D3D02" fill-opacity="0.46"/>
    <circle cx="40.2" cy="30.5" r="1.45" fill="#7D3D02" fill-opacity="0.46"/>
    <circle cx="40.2" cy="36.3" r="1.45" fill="#7D3D02" fill-opacity="0.46"/>
    <circle cx="40.2" cy="42.0" r="1.45" fill="#7D3D02" fill-opacity="0.46"/>
    <path d="M26.8 20.6L29.6 27.7L36.7 30.5L29.6 33.3L26.8 40.4L24.0 33.3L16.9 30.5L24.0 27.7L26.8 20.6Z" transform="translate(1.2 1.7)" fill="#6C3000" fill-opacity="0.44"/>
    <path d="M26.8 20.6L29.6 27.7L36.7 30.5L29.6 33.3L26.8 40.4L24.0 33.3L16.9 30.5L24.0 27.7L26.8 20.6Z" fill="url(#lr-gem)" stroke="#FFF7FF" stroke-opacity="0.78" stroke-width="0.9" stroke-linejoin="round"/>
    <path d="M26.8 21.4L29.1 27.8L26.8 30.5L24.5 27.8L26.8 21.4Z" fill="url(#lr-gem-facet)"/>
    <path d="M45.2 26.2H47.8M45.2 30.5H47.2M45.2 34.8H47.8" stroke="#FFF4C8" stroke-opacity="0.72" stroke-width="1.65" stroke-linecap="round"/>
  </g>
  <path d="M13.4 12.2L14.3 14.9L17.0 15.8L14.3 16.7L13.4 19.4L12.5 16.7L9.8 15.8L12.5 14.9L13.4 12.2Z" fill="#FFFFFF" fill-opacity="0.95"/>
</svg>''',
  kClipboardPasteIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <rect x="4.8" y="4.5" width="14.4" height="16.5" rx="2.4" fill="#FFFFFF" fill-opacity="0.14" stroke="none"/>
  <path d="M8.8 4.5H7.2A2.4 2.4 0 0 0 4.8 6.9v11.7A2.4 2.4 0 0 0 7.2 21h9.6a2.4 2.4 0 0 0 2.4-2.4V6.9a2.4 2.4 0 0 0-2.4-2.4h-1.6"/>
  <rect x="8.6" y="2.6" width="6.8" height="3.6" rx="1.4" fill="#FFFFFF" fill-opacity="0.28"/>
  <path d="M8.6 11.4h6.8" stroke-width="1.75"/>
  <path d="M8.6 15.2h4.4" stroke-width="1.75"/>
</svg>''',
  kAccessCodeIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <path d="M5 5.5h14a2.2 2.2 0 0 1 2.2 2.2v2.1a2.2 2.2 0 0 0 0 4.4v2.1a2.2 2.2 0 0 1-2.2 2.2H5a2.2 2.2 0 0 1-2.2-2.2v-2.1a2.2 2.2 0 0 0 0-4.4V7.7A2.2 2.2 0 0 1 5 5.5Z" fill="#FFFFFF" fill-opacity="0.2"/>
  <path d="M15.4 7.6v8.8" stroke-width="1.45" stroke-opacity="0.6" stroke-dasharray="1.6 2.2"/>
  <path d="M9.4 8.35 10.42 10.98 13.05 12 10.42 13.02 9.4 15.65 8.38 13.02 5.75 12 8.38 10.98 9.4 8.35Z" fill="#FFFFFF" fill-opacity="0.92" stroke="none"/>
  <path d="M17.5 10.4h1.4M17.5 13.6h1.4" stroke-width="1.55" stroke-opacity="0.85"/>
</svg>''',
  'assets/icons/yt_music.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#FF0000" />
  <circle cx="24" cy="24" r="13.5" stroke="#FFFFFF" stroke-width="2.2" />
  <path d="M 20.4 17.6 L 31.2 24 L 20.4 30.4 Z" fill="#FFFFFF" />
</svg>''',
  'assets/icons/soundcloud.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48" fill="none">
  <circle cx="24" cy="24" r="23" fill="#FF5500" />
  <rect x="10" y="25" width="2.5" height="6.5" rx="1.25" fill="#FFFFFF" />
  <rect x="14" y="22" width="2.5" height="9.5" rx="1.25" fill="#FFFFFF" />
  <rect x="18" y="19.5" width="2.5" height="12" rx="1.25" fill="#FFFFFF" />
  <rect x="22" y="21" width="2.5" height="10.5" rx="1.25" fill="#FFFFFF" />
  <path d="M 26 31.5 L 34.8 31.5 A 4.4 4.4 0 0 0 35.1 22.8 A 6.6 6.6 0 0 0 26 17.6 Z" fill="#FFFFFF" />
</svg>''',
  'assets/icons/jigg_vault.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M3 7.5A2.5 2.5 0 0 1 5.5 5H9l2 2.5h7.5A2.5 2.5 0 0 1 21 10v7.5A2.5 2.5 0 0 1 18.5 20h-13A2.5 2.5 0 0 1 3 17.5v-10Z" fill="#FFFFFF" fill-opacity="0.2"/>
  <path d="M10.5 15.5V11l4.5-1v4.5"/>
  <circle cx="9.2" cy="15.8" r="1.4" fill="#FFFFFF"/>
  <circle cx="13.7" cy="14.8" r="1.4" fill="#FFFFFF"/>
</svg>''',
  kBuyMeACoffeeIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" fill="none" role="img" aria-label="Buy me a coffee">
  <defs>
    <linearGradient id="bmc-tile-bg" x1="8" y1="4" x2="56" y2="60" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF"/>
      <stop offset="65%" stop-color="#FCFBF7"/>
      <stop offset="100%" stop-color="#F3EFE2"/>
    </linearGradient>
    <radialGradient id="bmc-glow" cx="32" cy="36" r="22" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFDD00" stop-opacity="0.22"/>
      <stop offset="100%" stop-color="#FFDD00" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="bmc-liquid" x1="160" y1="398" x2="455" y2="841" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFF066"/>
      <stop offset="46%" stop-color="#FFDD00"/>
      <stop offset="100%" stop-color="#F2B400"/>
    </linearGradient>
    <linearGradient id="bmc-cup-interior" x1="315" y1="310" x2="315" y2="860" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF"/>
      <stop offset="100%" stop-color="#FFFDF5"/>
    </linearGradient>
  </defs>
  <rect x="2" y="2" width="60" height="60" rx="16" fill="url(#bmc-tile-bg)" stroke="#0D0C22" stroke-opacity="0.12" stroke-width="1.5"/>
  <rect x="3.25" y="3.25" width="57.5" height="57.5" rx="14.75" stroke="#FFFFFF" stroke-opacity="0.85" stroke-width="1"/>
  <circle cx="32" cy="36" r="22" fill="url(#bmc-glow)"/>
  <path d="M27.4 8.2C26.5 6.9 27.6 5.6 28.4 4.7" stroke="#0D0C22" stroke-opacity="0.22" stroke-width="1.35" stroke-linecap="round"/>
  <path d="M35.4 8.2C34.5 6.9 35.6 5.6 36.4 4.7" stroke="#0D0C22" stroke-opacity="0.22" stroke-width="1.35" stroke-linecap="round"/>
  <g transform="translate(17.55 11.4) scale(0.0458)">
    <path d="M128 334L174 795C180 842 214 868 271 868H355C416 868 450 842 458 795L504 334Z" fill="url(#bmc-cup-interior)"/>
    <path d="M56 226C60 206 90 202 150 212C270 230 390 230 530 208C565 204 580 220 578 260C574 276 560 282 544 285C420 302 260 304 72 280C54 276 49 254 56 226Z" fill="#FFFFFF"/>
    <path d="M337.376 421.762C304.582 435.801 267.365 451.719 219.132 451.719C198.954 451.679 178.874 448.91 159.438 443.49L192.798 785.991C193.978 800.306 200.5 813.654 211.067 823.384C221.634 833.114 235.474 838.513 249.838 838.511C249.838 838.511 297.139 840.968 312.922 840.968C329.909 840.968 380.845 838.511 380.845 838.511C395.207 838.51 409.044 833.109 419.608 823.38C430.173 813.65 436.692 800.304 437.873 785.991L473.603 407.514C457.636 402.06 441.521 398.437 423.355 398.437C391.936 398.424 366.621 409.246 337.376 421.762Z" fill="url(#bmc-liquid)"/>
    <path d="M180 474C222 480 278 468 342 442C374 429 406 418 444 424" stroke="#FFFFFF" stroke-opacity="0.52" stroke-width="22" stroke-linecap="round"/>
    <path d="M214 514L236 762" stroke="#FFFFFF" stroke-opacity="0.3" stroke-width="24" stroke-linecap="round"/>
    <path d="M627.869 244.025L622.846 218.686C618.338 195.951 608.107 174.469 584.77 166.251C577.289 163.623 568.802 162.493 563.066 157.052C557.33 151.611 555.635 143.16 554.309 135.324C551.852 120.941 549.543 106.546 547.025 92.1872C544.851 79.8431 543.131 65.9761 537.469 54.6515C530.1 39.4456 514.808 30.553 499.602 24.6696C491.81 21.7609 483.858 19.3004 475.786 17.3C437.796 7.27737 397.852 3.59259 358.769 1.49226C311.858 -1.09629 264.822 -0.316398 218.022 3.82595C183.189 6.99487 146.501 10.8271 113.399 22.8763C101.301 27.2858 88.8338 32.5796 79.6341 41.9267C68.3464 53.4109 64.6616 71.1716 72.9033 85.4931C78.7621 95.6632 88.6864 102.848 99.2126 107.602C112.923 113.727 127.242 118.387 141.932 121.506C182.833 130.546 225.196 134.096 266.981 135.606C313.294 137.475 359.682 135.961 405.775 131.074C417.173 129.821 428.551 128.319 439.908 126.566C453.284 124.515 461.87 107.025 457.927 94.8402C453.21 80.273 440.535 74.623 426.201 76.8216C424.088 77.1532 421.988 77.4603 419.875 77.7674L418.352 77.9885C413.496 78.6026 408.641 79.1758 403.785 79.708C393.754 80.7889 383.699 81.6733 373.619 82.3611C351.043 83.9333 328.406 84.6579 305.782 84.6948C283.55 84.6948 261.307 84.0683 239.124 82.6067C229.003 81.9435 218.907 81.1 208.835 80.0765C204.254 79.5975 199.685 79.0939 195.115 78.5289L190.767 77.9762L189.822 77.8411L185.314 77.1901C176.102 75.8022 166.89 74.2054 157.776 72.2771C156.857 72.073 156.034 71.5613 155.444 70.8266C154.855 70.0919 154.533 69.1781 154.533 68.2361C154.533 67.294 154.855 66.3802 155.444 65.6455C156.034 64.9107 156.857 64.3991 157.776 64.1951H157.948C165.846 62.5123 173.805 61.0753 181.789 59.8225C184.45 59.4048 187.119 58.9954 189.797 58.5942H189.871C194.87 58.2626 199.893 57.3659 204.868 56.7763C248.148 52.2745 291.685 50.7397 335.174 52.1827C356.288 52.7968 377.39 54.0373 398.405 56.1745C402.925 56.6413 407.421 57.1326 411.916 57.6853C413.636 57.8941 415.367 58.1397 417.099 58.3485L420.588 58.8521C430.758 60.367 440.874 62.2053 450.938 64.367C465.849 67.6097 484.998 68.6659 491.63 85.0018C493.743 90.1851 494.701 95.9457 495.868 101.387L497.354 108.327C497.393 108.451 497.422 108.578 497.44 108.707C500.953 125.084 504.47 141.461 507.991 157.838C508.249 159.048 508.255 160.298 508.009 161.51C507.762 162.722 507.269 163.871 506.559 164.884C505.849 165.897 504.938 166.753 503.882 167.398C502.827 168.043 501.65 168.464 500.425 168.634H500.326L498.177 168.929L496.052 169.212C489.321 170.088 482.582 170.907 475.835 171.668C462.545 173.183 449.235 174.493 435.904 175.599C409.415 177.801 382.872 179.246 356.276 179.934C342.724 180.295 329.176 180.462 315.633 180.438C261.724 180.395 207.862 177.262 154.312 171.054C148.515 170.366 142.718 169.629 136.92 168.88C141.416 169.457 133.653 168.438 132.081 168.217C128.396 167.701 124.711 167.164 121.027 166.608C108.658 164.753 96.3631 162.468 84.019 160.466C69.0956 158.01 54.8232 159.238 41.3246 166.608C30.2443 172.671 21.2763 181.969 15.6171 193.261C9.7951 205.298 8.06326 218.403 5.45934 231.337C2.85542 244.271 -1.19786 258.187 0.337468 271.464C3.6415 300.12 23.6745 323.408 52.4895 328.616C79.5973 333.529 106.852 337.508 134.181 340.898C241.535 354.046 349.991 355.619 457.681 345.59C466.451 344.771 475.208 343.879 483.954 342.913C486.685 342.612 489.449 342.927 492.043 343.834C494.637 344.74 496.996 346.215 498.946 348.151C500.896 350.087 502.389 352.435 503.314 355.022C504.239 357.61 504.574 360.372 504.294 363.105L501.567 389.611C496.073 443.172 490.578 496.728 485.084 550.28C479.352 606.518 473.583 662.752 467.777 718.982C466.14 734.818 464.502 750.651 462.864 766.479C461.292 782.066 461.071 798.144 458.111 813.546C453.444 837.767 437.046 852.642 413.12 858.083C391.2 863.071 368.807 865.69 346.327 865.895C321.405 866.03 296.496 864.924 271.575 865.059C244.971 865.207 212.385 862.75 191.848 842.951C173.805 825.558 171.312 798.328 168.855 774.782C165.58 743.609 162.333 712.439 159.115 681.274L141.06 507.979L129.379 395.851C129.182 393.996 128.986 392.166 128.802 390.299C127.401 376.923 117.931 363.83 103.008 364.505C90.2341 365.07 75.716 375.928 77.2145 390.299L85.8737 473.428L103.782 645.385C108.883 694.228 113.972 743.081 119.049 791.941C120.032 801.3 120.953 810.684 121.985 820.043C127.598 871.188 166.657 898.751 215.026 906.513C243.276 911.058 272.213 911.991 300.881 912.458C337.631 913.048 374.749 914.46 410.897 907.803C464.461 897.977 504.65 862.21 510.386 806.729C512.024 790.713 513.661 774.692 515.299 758.667C520.744 705.672 526.181 652.672 531.61 599.669L549.371 426.483L557.514 347.113C557.92 343.178 559.582 339.477 562.254 336.559C564.927 333.642 568.467 331.662 572.352 330.912C587.668 327.928 602.309 322.83 613.204 311.174C630.547 292.615 633.998 268.418 627.869 244.025ZM571.639 273.393C566.137 278.625 557.846 281.057 549.653 282.273C457.779 295.907 364.567 302.81 271.685 299.764C205.212 297.491 139.438 290.109 73.6279 280.812C67.1795 279.903 60.1907 278.723 55.7567 273.97C47.4045 265.004 51.5069 246.948 53.6809 236.115C55.6707 226.191 59.4783 212.962 71.2819 211.55C89.7059 209.388 111.102 217.163 129.33 219.927C151.275 223.276 173.301 225.957 195.41 227.972C289.765 236.569 385.705 235.231 479.642 222.653C496.764 220.352 513.825 217.679 530.824 214.633C545.969 211.918 562.759 206.821 571.91 222.506C578.186 233.192 579.021 247.489 578.051 259.563C577.752 264.823 575.454 269.771 571.627 273.393H571.639Z" fill="#0D0C22"/>
  </g>
</svg>''',
  kSkiftLogoMarkAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 392 392" width="1024" height="1024"><path fill="#FFE9C8" d="M12 256 C26 193 78 153 94 129 C116 94 89 60 58 41 C34 26 105 5 175 74 C199 98 201 102 226 104 C325 111 373 177 380 230 C389 289 285 322 213 346 C171 360 141 391 110 392 L106 392 C143 382 181 343 205 300 C253 213 335 261 357 254 C396 245 356 125 227 116 C125 109 45 181 12 256ZM25 356 C24 329 77 282 111 271 C143 261 153 281 135 310 C121 334 92 381 111 385 L126 388 C91 399 47 384 25 356ZM183 224 C183 203 190 193 210 196 C231 199 277 213 277 222 C277 231 229 249 208 253 C189 256 183 245 183 224Z"/></svg>''',
  kGuestProfileAvatarAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" width="128" height="128" role="img" aria-label="Skift Guest Listener Orca">
  <circle cx="64" cy="64" r="64" fill="#000000"/>
  <g fill="#FFE9C8" transform="translate(64 64) scale(.289) translate(-1505 -338)">
    <path d="M1382 348 Q1371 329 1389 309 C1402 252 1461 222 1508 233 Q1516 235 1520 228 C1546 187 1599 163 1605 175 Q1607 179 1599 187 C1578 210 1568 246 1578 272 Q1618 323 1625 399 L1620 397 C1600 302 1556 242 1486 242 C1441 242 1409 271 1399 308 Q1376 326 1382 348Z"/>
    <path d="M1382 350 C1391 337 1416 362 1458 362 C1492 362 1508 351 1535 362 Q1555 369 1547 387 Q1538 403 1571 434 C1535 481 1402 427 1382 350Z"/>
    <path d="M1493 319 C1506 279 1570 296 1578 340 C1581 366 1556 371 1518 347 C1537 328 1516 307 1500 321 Q1496 326 1504 323 C1511 321 1510 335 1501 334 Q1487 332 1493 319Z"/>
    <path d="M1396 388 Q1403 400 1415 412 C1395 432 1345 457 1335 442 C1328 429 1373 388 1403 387Z"/>
    <path d="M1563 411 C1556 380 1628 411 1669 462 C1688 498 1575 460 1563 411Z"/>
  </g>
</svg>''',
  kIntegrationLastFmIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" role="img" aria-label="Last.fm">
  <path fill="#FFFFFF" d="M10.584 17.21l-.88-2.392s-1.43 1.594-3.573 1.594c-1.897 0-3.244-1.649-3.244-4.288 0-3.381 1.704-4.591 3.381-4.591 2.42 0 3.189 1.567 3.849 3.574l.88 2.749c.88 2.666 2.529 4.81 7.285 4.81 3.409 0 5.718-1.044 5.718-3.793 0-2.227-1.265-3.381-3.63-3.931l-1.758-.385c-1.21-.275-1.567-.77-1.567-1.595 0-.934.742-1.484 1.952-1.484 1.32 0 2.034.495 2.144 1.677l2.749-.33c-.22-2.474-1.924-3.492-4.729-3.492-2.474 0-4.893.935-4.893 3.932 0 1.87.907 3.051 3.189 3.601l1.87.44c1.402.33 1.869.907 1.869 1.704 0 1.017-.99 1.43-2.86 1.43-2.776 0-3.93-1.457-4.59-3.464l-.907-2.75c-1.155-3.573-2.997-4.893-6.653-4.893C2.144 5.333 0 7.89 0 12.233c0 4.18 2.144 6.434 5.993 6.434 3.106 0 4.591-1.457 4.591-1.457z"/>
</svg>''',
  kIntegrationListenBrainzIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" role="img" aria-label="ListenBrainz">
  <path fill="#FFFFFF" fill-rule="evenodd" d="M11.2 2.4 3.2 7v10l8 4.6V2.4Zm-1.8 6.8-2.6 1.4v2.8l2.6 1.4V9.2Z"/>
  <path fill="#FFFFFF" fill-opacity="0.62" fill-rule="evenodd" d="M12.8 2.4 20.8 7v10l-8 4.6V2.4Zm1.8 6.8 2.6 1.4v2.8l-2.6 1.4V9.2Z"/>
</svg>''',
  kIntegrationDiscordIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" role="img" aria-label="Discord">
  <path fill="#FFFFFF" d="M20.317 4.37a19.791 19.791 0 0 0-4.885-1.515.074.074 0 0 0-.079.037c-.21.375-.444.864-.608 1.25a18.27 18.27 0 0 0-5.487 0 12.64 12.64 0 0 0-.617-1.25.077.077 0 0 0-.079-.037A19.736 19.736 0 0 0 3.677 4.37a.07.07 0 0 0-.032.027C.533 9.046-.32 13.58.099 18.057a.082.082 0 0 0 .031.057 19.9 19.9 0 0 0 5.993 3.03.078.078 0 0 0 .084-.028c.462-.63.874-1.295 1.226-1.994a.076.076 0 0 0-.041-.106 13.107 13.107 0 0 1-1.872-.892.077.077 0 0 1-.008-.128 10.2 10.2 0 0 0 .372-.292.074.074 0 0 1 .077-.01c3.928 1.793 8.18 1.793 12.062 0a.074.074 0 0 1 .078.01c.12.098.246.198.373.292a.077.077 0 0 1-.006.127 12.299 12.299 0 0 1-1.873.892.077.077 0 0 0-.041.107c.36.698.772 1.362 1.225 1.993a.076.076 0 0 0 .084.028 19.839 19.839 0 0 0 6.002-3.03.077.077 0 0 0 .032-.054c.5-5.177-.838-9.674-3.549-13.66a.061.061 0 0 0-.031-.028zM8.02 15.33c-1.183 0-2.157-1.085-2.157-2.419 0-1.333.956-2.419 2.157-2.419 1.21 0 2.176 1.096 2.157 2.42 0 1.333-.956 2.418-2.157 2.418zm7.975 0c-1.183 0-2.157-1.085-2.157-2.419 0-1.333.955-2.419 2.157-2.419 1.21 0 2.176 1.096 2.157 2.42 0 1.333-.946 2.418-2.157 2.418z"/>
</svg>''',
  kIntegrationHomeWidgetIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Home-Screen Music Widget">
  <rect x="2.5" y="3" width="19" height="18" rx="4"/>
  <rect x="5.5" y="6" width="5.5" height="5.5" rx="1.3" fill="#FFFFFF" fill-opacity="0.28"/>
  <path d="M13.5 7.4h5M13.5 10.2h3.4"/>
  <path d="M5.5 14.3h13" stroke-opacity="0.38"/>
  <path d="M5.5 14.3h8"/>
  <path d="M8.5 16.9 6.7 18l1.8 1.1ZM11.2 16.7 13.4 18l-2.2 1.3ZM15.5 16.9l1.8 1.1-1.8 1.1Z" fill="#FFFFFF" stroke="none"/>
</svg>''',
  'assets/icons/apple_lossless.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 22" width="32" height="22" fill="none">
  <path d="M2.02 11.09 L2.50 9.89 L2.99 8.73 L3.47 7.61 L3.97 6.58 L4.46 5.64 L4.95 4.83 L5.44 4.16 L5.91 3.65 L6.34 3.33 L6.71 3.17 L7.01 3.16 L7.27 3.26 L7.58 3.47 L7.93 3.84 L8.32 4.37 L8.74 5.06 L9.16 5.88 L9.60 6.83 L10.05 7.87 L10.50 8.99 L10.97 10.16 L11.44 11.36 L11.91 12.55 L12.40 13.73 L12.89 14.86 L13.39 15.93 L13.90 16.90 L14.42 17.77 L14.96 18.52 L15.52 19.14 L16.12 19.60 L16.76 19.89 L17.44 19.96 L18.09 19.79 L18.66 19.42 L18.09 18.65 L17.72 18.82 L17.42 18.84 L17.15 18.76 L16.85 18.55 L16.49 18.20 L16.11 17.68 L15.70 17.00 L15.27 16.19 L14.83 15.25 L14.39 14.21 L13.93 13.10 L13.47 11.93 L13.00 10.74 L12.52 9.54 L12.04 8.36 L11.55 7.22 L11.05 6.15 L10.54 5.17 L10.02 4.29 L9.48 3.53 L8.93 2.91 L8.33 2.43 L7.69 2.12 L7.01 2.04 L6.36 2.19 L5.78 2.54 L5.27 3.05 L4.79 3.69 L4.33 4.46 L3.87 5.34 L3.42 6.32 L2.97 7.39 L2.51 8.53 L2.05 9.71 L1.58 10.91 Z" fill="#FFFFFF"/>
  <path d="M20.24 17.23 L20.30 17.11 L20.37 16.99 L20.43 16.86 L20.49 16.74 L20.55 16.61 L19.97 16.30 L19.90 16.42 L19.83 16.54 L19.76 16.66 L19.70 16.77 L19.63 16.88 Z" fill="#FFFFFF"/>
  <path d="M21.93 13.38 L22.10 12.93 L22.28 12.47 L22.46 12.01 L22.64 11.55 L22.82 11.09 L22.38 10.91 L22.19 11.37 L22.01 11.83 L21.82 12.29 L21.64 12.74 L21.45 13.18 Z" fill="#FFFFFF"/>
  <path d="M5.57 11.09 L6.13 9.71 L6.68 8.38 L7.25 7.13 L7.82 5.99 L8.39 5.01 L7.77 4.65 L7.25 5.71 L6.73 6.89 L6.20 8.18 L5.67 9.53 L5.13 10.91 Z" fill="#FFFFFF"/>
  <path d="M9.91 3.31 L10.29 3.17 L10.59 3.17 L10.87 3.28 L11.20 3.53 L11.58 3.95 L11.99 4.55 L12.42 5.31 L12.87 6.21 L13.33 7.23 L13.80 8.35 L14.27 9.54 L14.76 10.77 L15.25 12.01 L15.75 13.25 L16.26 14.44 L16.77 15.58 L17.30 16.62 L17.83 17.56 L18.39 18.36 L18.96 19.03 L19.57 19.54 L20.24 19.87 L20.94 19.96 L21.61 19.80 L22.21 19.42 L21.64 18.65 L21.25 18.82 L20.95 18.84 L20.67 18.74 L20.35 18.51 L19.97 18.11 L19.57 17.54 L19.14 16.80 L18.69 15.92 L18.23 14.91 L17.77 13.80 L17.29 12.62 L16.81 11.40 L16.32 10.15 L15.82 8.91 L15.31 7.71 L14.80 6.57 L14.27 5.51 L13.74 4.56 L13.19 3.73 L12.62 3.05 L12.01 2.51 L11.36 2.16 L10.65 2.04 L9.97 2.17 L9.37 2.52 Z" fill="#FFFFFF"/>
  <path d="M23.79 17.23 L24.30 16.18 L24.81 15.02 L25.33 13.76 L25.85 12.44 L26.37 11.09 L25.93 10.91 L25.39 12.26 L24.84 13.56 L24.29 14.79 L23.73 15.90 L23.18 16.88 Z" fill="#FFFFFF"/>
  <path d="M9.12 11.09 L9.32 10.59 L9.52 10.10 L9.71 9.62 L9.91 9.13 L10.11 8.66 L9.64 8.46 L9.45 8.94 L9.26 9.43 L9.06 9.92 L8.87 10.42 L8.68 10.91 Z" fill="#FFFFFF"/>
  <path d="M11.60 5.58 L11.67 5.46 L11.74 5.34 L11.80 5.23 L11.87 5.12 L11.94 5.01 L11.32 4.65 L11.26 4.77 L11.20 4.89 L11.13 5.01 L11.07 5.14 L11.01 5.26 Z" fill="#FFFFFF"/>
  <path d="M13.46 3.31 L13.84 3.17 L14.13 3.17 L14.41 3.28 L14.73 3.52 L15.10 3.92 L15.51 4.50 L15.94 5.24 L16.38 6.12 L16.83 7.12 L17.29 8.21 L17.76 9.38 L18.24 10.59 L18.72 11.82 L19.21 13.05 L19.71 14.24 L20.22 15.37 L20.74 16.42 L21.27 17.37 L21.81 18.19 L22.37 18.89 L22.97 19.43 L23.61 19.81 L24.30 19.96 L24.98 19.87 L25.59 19.55 L26.13 19.06 L26.62 18.43 L27.10 17.67 L27.57 16.78 L28.03 15.78 L28.50 14.69 L28.97 13.53 L29.44 12.32 L29.92 11.09 L29.48 10.91 L28.99 12.14 L28.49 13.33 L27.99 14.47 L27.48 15.52 L26.98 16.47 L26.47 17.28 L25.98 17.94 L25.50 18.43 L25.07 18.72 L24.71 18.84 L24.42 18.82 L24.14 18.69 L23.81 18.43 L23.43 17.99 L23.02 17.39 L22.59 16.62 L22.15 15.72 L21.70 14.71 L21.23 13.60 L20.76 12.42 L20.28 11.21 L19.80 9.97 L19.30 8.75 L18.80 7.57 L18.29 6.45 L17.77 5.42 L17.24 4.49 L16.70 3.68 L16.13 3.01 L15.53 2.49 L14.88 2.15 L14.19 2.04 L13.51 2.17 L12.92 2.52 Z" fill="#FFFFFF"/>
</svg>''',
  'assets/icons/fx/normal.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <rect x="3" y="5.5" width="18" height="13" rx="6.5" fill="#FFFFFF" fill-opacity="0.18"/>
  <g stroke="#FFFFFF" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">
    <path d="M5 10.2V13.8"/>
    <path d="M8.5 7.4V16.6"/>
    <path d="M12 4.6V19.4"/>
    <path d="M15.5 7.6V16.4"/>
    <path d="M19 10.2V13.8"/>
  </g>
</svg>''',
  'assets/icons/fx/slowed_reverb.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path fill="#FFFFFF" fill-opacity="0.22" d="M20.2 15.1A8.8 8.8 0 0 1 5.9 18.1A8.8 8.8 0 0 1 8.9 3.8A0.65 0.65 0 0 1 9.75 4.65A7.35 7.35 0 0 0 19.35 14.25A0.65 0.65 0 0 1 20.2 15.1Z"/>
  <path stroke="#FFFFFF" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" d="M20.2 15.1A8.8 8.8 0 0 1 5.9 18.1A8.8 8.8 0 0 1 8.9 3.8A0.65 0.65 0 0 1 9.75 4.65A7.35 7.35 0 0 0 19.35 14.25A0.65 0.65 0 0 1 20.2 15.1Z"/>
  <path stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" d="M15.2 5.4C16.8 5.9 18.1 7.2 18.6 8.8"/>
</svg>''',
  'assets/icons/fx/slowed_reverb_v2.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path fill="#FFFFFF" fill-opacity="0.22" d="M19.5 15.4A8.4 8.4 0 0 1 5.8 18.1A8.4 8.4 0 0 1 8.6 4.4A0.65 0.65 0 0 1 9.45 5.25A6.9 6.9 0 0 0 18.75 14.55A0.65 0.65 0 0 1 19.5 15.4Z"/>
  <path stroke="#FFFFFF" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" d="M19.5 15.4A8.4 8.4 0 0 1 5.8 18.1A8.4 8.4 0 0 1 8.6 4.4A0.65 0.65 0 0 1 9.45 5.25A6.9 6.9 0 0 0 18.75 14.55A0.65 0.65 0 0 1 19.5 15.4Z"/>
  <path fill="#FFFFFF" fill-opacity="0.3" stroke="#FFFFFF" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round" d="M17.5 3.2L18.35 5.65L20.8 6.5L18.35 7.35L17.5 9.8L16.65 7.35L14.2 6.5L16.65 5.65Z"/>
  <circle cx="13.5" cy="3.8" r="0.9" fill="#FFFFFF"/>
</svg>''',
  'assets/icons/fx/nightcore.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path fill="#FFFFFF" fill-opacity="0.22" d="M13.6 4.99A0.8 0.8 0 0 0 12.18 4.44L6.57 11.37A1 1 0 0 0 7.35 13H9.9A0.8 0.8 0 0 1 10.7 13.85L10.4 19.01A0.8 0.8 0 0 0 11.82 19.56L17.43 12.63A1 1 0 0 0 16.65 11H14.1A0.8 0.8 0 0 1 13.3 10.15Z"/>
  <path stroke="#FFFFFF" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" d="M13.6 4.99A0.8 0.8 0 0 0 12.18 4.44L6.57 11.37A1 1 0 0 0 7.35 13H9.9A0.8 0.8 0 0 1 10.7 13.85L10.4 19.01A0.8 0.8 0 0 0 11.82 19.56L17.43 12.63A1 1 0 0 0 16.65 11H14.1A0.8 0.8 0 0 1 13.3 10.15Z"/>
</svg>''',
  'assets/icons/fx/nightcore_v2.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path fill="#FFFFFF" fill-opacity="0.22" d="M12.2 4.1A0.75 0.75 0 0 0 10.85 3.6L5.2 10.9A0.95 0.95 0 0 0 5.95 12.45H8.6A0.75 0.75 0 0 1 9.35 13.25L9.05 19.35A0.75 0.75 0 0 0 10.4 19.85L16.1 12.45A0.95 0.95 0 0 0 15.35 10.9H12.7A0.75 0.75 0 0 1 11.95 10.1Z"/>
  <path stroke="#FFFFFF" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" d="M12.2 4.1A0.75 0.75 0 0 0 10.85 3.6L5.2 10.9A0.95 0.95 0 0 0 5.95 12.45H8.6A0.75 0.75 0 0 1 9.35 13.25L9.05 19.35A0.75 0.75 0 0 0 10.4 19.85L16.1 12.45A0.95 0.95 0 0 0 15.35 10.9H12.7A0.75 0.75 0 0 1 11.95 10.1Z"/>
  <g stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round">
    <path d="M17.2 5.2L19.6 7.4L17.2 9.6"/>
    <path d="M17.2 14.4L19.6 16.6L17.2 18.8"/>
  </g>
</svg>''',
  'assets/icons/fx/spatial_8d.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <circle cx="12" cy="12" r="4.25" fill="#FFFFFF" fill-opacity="0.22"/>
  <circle cx="12" cy="12" r="4.25" stroke="#FFFFFF" stroke-width="1.65"/>
  <g stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round">
    <ellipse cx="12" cy="12" rx="9.8" ry="4.1" transform="rotate(-26 12 12)"/>
    <path d="M12 3.25V5.25"/>
    <path d="M12 18.75V20.75"/>
  </g>
</svg>''',
  'assets/icons/fx/spatial_8d_slowed.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <ellipse cx="12" cy="12.4" rx="9.8" ry="4.0" transform="rotate(-24 12 12.4)" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round"/>
  <path fill="#FFFFFF" fill-opacity="0.24" d="M15.9 13.7A5.1 5.1 0 0 1 7.8 15.2A5.1 5.1 0 0 1 9.8 7.0A0.45 0.45 0 0 1 10.4 7.6A4.1 4.1 0 0 0 15.4 13.1A0.45 0.45 0 0 1 15.9 13.7Z"/>
  <path stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" d="M15.9 13.7A5.1 5.1 0 0 1 7.8 15.2A5.1 5.1 0 0 1 9.8 7.0A0.45 0.45 0 0 1 10.4 7.6A4.1 4.1 0 0 0 15.4 13.1A0.45 0.45 0 0 1 15.9 13.7Z"/>
  <circle cx="19.1" cy="8.2" r="1.15" fill="#FFFFFF"/>
</svg>''',
  'assets/icons/fx/spatial_8d_nightcore.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <ellipse cx="12" cy="12" rx="9.8" ry="4.0" transform="rotate(-24 12 12)" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round"/>
  <path fill="#FFFFFF" fill-opacity="0.24" d="M13.2 5.4L8.5 11.7H11.5L10.8 18.6L15.5 12.3H12.5Z"/>
  <path stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" d="M13.2 5.4L8.5 11.7H11.5L10.8 18.6L15.5 12.3H12.5Z"/>
  <circle cx="19.3" cy="8.0" r="1.15" fill="#FFFFFF"/>
</svg>''',
  'assets/icons/fx/underwater.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path fill="#FFFFFF" fill-opacity="0.22" d="M2.5 10.2C5 7.7 7.5 7.7 10 10.2S15 12.7 17.5 10.2C19.2 8.5 20.5 8.5 21.5 9.8V15.8C20.5 14.5 19.2 14.5 17.5 16.2C15 18.7 12.5 18.7 10 16.2S5 13.7 2.5 16.2Z"/>
  <g stroke="#FFFFFF" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
    <path d="M2.5 10.2C5 7.7 7.5 7.7 10 10.2S15 12.7 17.5 10.2C19.2 8.5 20.5 8.5 21.5 9.8"/>
    <path d="M2.5 16C5 13.5 7.5 13.5 10 16S15 18.5 17.5 16C19.2 14.3 20.5 14.3 21.5 15.6"/>
  </g>
  <circle cx="8.2" cy="5.8" r="1.2" fill="#FFFFFF" fill-opacity="0.3" stroke="#FFFFFF" stroke-width="1.35"/>
  <circle cx="14.8" cy="4.9" r="0.95" fill="#FFFFFF"/>
</svg>''',
  'assets/icons/fx/party_bathroom.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none">
  <path fill="#FFFFFF" fill-opacity="0.22" d="M3.75 20.5V4.85A1.6 1.6 0 0 1 5.35 3.25H11.9A1.6 1.6 0 0 1 13.5 4.85V20.5Z"/>
  <path stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" d="M3.75 20.5V4.85A1.6 1.6 0 0 1 5.35 3.25H11.9A1.6 1.6 0 0 1 13.5 4.85V20.5"/>
  <circle cx="10.75" cy="12.25" r="1.05" fill="#FFFFFF"/>
  <path stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" d="M2.5 20.5H14.75"/>
  <path stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" d="M16.6 9.1A4.1 4.1 0 0 1 16.6 14.9"/>
  <path stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round" d="M19.4 6.6A7.6 7.6 0 0 1 19.4 17.4"/>
</svg>''',
  kGcashIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" fill="none" role="img" aria-label="GCash">
  <defs>
    <linearGradient id="gcash-bg" x1="6" y1="4" x2="58" y2="60" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF"/>
      <stop offset="100%" stop-color="#F0F7FF"/>
    </linearGradient>
  </defs>
  <rect x="1.5" y="1.5" width="61" height="61" rx="16" fill="url(#gcash-bg)" stroke="#007CFF" stroke-opacity="0.22" stroke-width="1.5"/>
  <g transform="translate(9.2 12.8) scale(0.091)">
    <path fill="#007cff" d="M 148.8 12.6 C 173.9 4.4 200.6 1.0 227.0 2.7 C 265.7 4.8 303.5 18.5 335.0 41.0 C 338.4 43.5 342.1 45.8 345.0 49.0 C 350.0 54.7 352.0 62.8 350.2 70.2 C 348.4 78.2 342.1 85.0 334.3 87.4 C 326.7 89.8 318.0 88.2 311.9 83.1 C 288.4 65.0 259.8 53.6 230.3 50.8 C 219.5 49.6 208.5 49.6 197.7 50.8 C 166.6 53.9 136.5 66.4 112.3 86.3 C 85.0 108.6 65.1 140.0 57.3 174.4 C 50.1 205.6 52.3 239.0 63.9 268.9 C 76.1 300.7 98.8 328.2 127.4 346.6 C 148.8 360.3 173.5 368.8 198.7 371.2 C 208.5 372.4 218.5 372.4 228.2 371.3 C 258.7 368.7 288.2 357.0 312.4 338.3 C 318.5 333.5 327.2 332.1 334.6 334.6 C 344.8 338.1 352.1 349.0 350.8 359.8 C 350.2 366.1 346.9 372.1 341.9 375.9 C 322.7 390.9 300.9 402.4 277.7 409.8 C 247.8 419.4 215.6 421.9 184.5 417.6 C 150.0 412.8 116.8 399.0 89.0 378.0 C 62.0 357.8 40.0 330.9 25.5 300.4 C 11.3 270.5 4.4 237.1 5.6 204.0 C 6.7 163.3 20.2 123.1 44.0 90.0 C 69.6 54.0 106.7 26.3 148.8 12.6 Z"/>
    <path fill="#6fbaf7" d="M 441.4 69.4 C 451.8 66.3 464.0 71.2 469.0 81.0 C 493.0 127.9 503.5 181.5 499.2 234.0 C 496.2 271.4 485.9 308.3 468.6 341.6 C 462.3 353.5 445.4 357.3 434.5 349.5 C 424.4 343.0 421.1 328.5 427.1 318.0 C 460.5 252.4 460.8 171.1 427.8 105.3 C 424.8 99.9 423.2 93.5 424.7 87.4 C 426.4 78.9 433.1 71.7 441.4 69.4 Z"/>
    <path fill="#002cb8" d="M 145.6 97.5 C 188.0 71.9 245.3 72.6 286.5 100.5 C 296.7 108.0 298.8 124.0 290.9 133.9 C 283.8 143.6 269.1 146.5 259.0 140.0 C 243.0 129.8 223.6 125.4 204.8 127.6 C 186.0 129.6 168.0 138.3 154.8 151.8 C 141.6 164.9 133.0 182.5 130.9 201.0 C 129.0 216.0 131.5 231.5 137.7 245.3 C 145.9 263.5 160.8 278.6 179.0 287.0 C 197.6 295.8 219.4 297.2 239.0 291.1 C 265.2 283.1 286.9 261.4 294.4 235.1 C 275.6 235.2 256.8 235.1 238.0 235.1 C 229.0 235.1 220.3 229.5 216.6 221.4 C 212.0 212.1 214.4 200.0 222.2 193.2 C 226.2 189.6 231.5 187.2 236.9 187.0 C 265.3 186.8 293.6 186.9 322.0 186.9 C 331.3 186.6 340.3 192.4 344.0 200.9 C 347.2 207.5 346.2 215.0 345.8 222.1 C 343.3 252.9 329.4 282.6 307.4 304.4 C 286.3 325.6 257.8 339.3 228.0 342.3 C 198.7 345.5 168.4 338.4 143.5 322.5 C 118.4 306.6 98.8 281.9 89.2 253.7 C 79.4 225.2 79.9 193.3 90.1 165.0 C 100.1 137.0 120.1 112.8 145.6 97.5 Z"/>
    <path fill="#6fbaf7" d="M 376.4 110.6 C 386.7 107.9 398.4 113.2 403.2 122.7 C 429.2 177.7 429.2 244.3 403.2 299.3 C 399.9 305.8 393.3 310.6 386.0 311.8 C 377.5 313.3 368.4 309.7 363.1 302.9 C 357.6 295.8 356.6 285.6 360.6 277.6 C 380.0 235.5 379.7 185.0 360.1 143.0 C 354.2 130.1 362.6 113.6 376.4 110.6 Z"/>
  </g>
</svg>''',
  kMayaIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" fill="none" role="img" aria-label="Maya">
  <defs>
    <linearGradient id="maya-bg" x1="8" y1="4" x2="56" y2="60" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#132A38"/>
      <stop offset="100%" stop-color="#0A1822"/>
    </linearGradient>
  </defs>
  <rect x="1.5" y="1.5" width="61" height="61" rx="16" fill="url(#maya-bg)" stroke="#75EEA5" stroke-opacity="0.34" stroke-width="1.5"/>
  <g transform="translate(10.5 18.0) scale(0.92)">
    <path d="M33.225 0.246094C29.8429 0.245183 26.5947 1.56799 24.1754 3.93151L25.4869 6.42342L24.9492 6.85623C23.8127 4.88731 22.184 3.24764 20.2227 2.09801C18.2614 0.948375 16.035 0.328271 13.7618 0.298547C6.62705 0.298547 0.8563 6.54147 0.8563 13.8598V29.5983C0.850744 29.7324 0.873076 29.8662 0.921861 29.9912C0.970646 30.1162 1.04485 30.2298 1.13976 30.3247C1.23466 30.4196 1.3482 30.4938 1.47324 30.5426C1.59828 30.5914 1.7321 30.6137 1.86621 30.6081H7.03366C7.15988 30.6099 7.28517 30.5863 7.40213 30.5389C7.51909 30.4914 7.62531 30.4209 7.71457 30.3316C7.80382 30.2424 7.87428 30.1361 7.92177 30.0192C7.96926 29.9022 7.99282 29.7769 7.99106 29.6507V13.6893C7.99106 10.0564 10.1944 7.13166 13.9454 7.13166C17.4472 7.13166 19.9523 9.75472 19.9523 13.6238V26.7391C19.9433 26.8691 19.9611 26.9996 20.0043 27.1226C20.0476 27.2455 20.1155 27.3584 20.2039 27.4542C20.2923 27.5499 20.3994 27.6266 20.5185 27.6796C20.6376 27.7325 20.7662 27.7606 20.8966 27.7621H25.7886C25.9189 27.7606 26.0476 27.7325 26.1667 27.6796C26.2858 27.6266 26.3929 27.5499 26.4813 27.4542C26.5697 27.3584 26.6376 27.2455 26.6809 27.1226C26.7242 26.9996 26.7418 26.8691 26.7329 26.7391V13.6238C26.6748 12.7862 26.791 11.9456 27.0742 11.1553C27.3574 10.3649 27.8014 9.6418 28.3783 9.03172C28.9551 8.42163 29.6521 7.9378 30.4254 7.61075C31.1987 7.28371 32.0314 7.12058 32.8709 7.13166C36.6088 7.13166 38.6941 10.1088 38.6941 13.6893V29.6245C38.7043 29.8842 38.8157 30.1297 39.0043 30.3086C39.193 30.4874 39.444 30.5855 39.704 30.5819H44.819C44.9536 30.5895 45.0883 30.5686 45.2143 30.5205C45.3403 30.4725 45.4546 30.3983 45.55 30.303C45.6453 30.2077 45.7194 30.0933 45.7675 29.9673C45.8156 29.8413 45.8365 29.7066 45.8289 29.572V13.8336C45.8289 6.489 40.3073 0.246094 33.225 0.246094Z" fill="#75EEA5"/>
  </g>
</svg>''',
  kBankTransferIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64" fill="none" role="img" aria-label="Bank Transfer">
  <defs>
    <linearGradient id="bank-bg" x1="6" y1="4" x2="58" y2="60" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#7B5CFF"/>
      <stop offset="52%" stop-color="#5B3BE8"/>
      <stop offset="100%" stop-color="#3B23B5"/>
    </linearGradient>
    <linearGradient id="bank-roof" x1="32" y1="12" x2="32" y2="27" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF"/>
      <stop offset="100%" stop-color="#E7E0FF"/>
    </linearGradient>
    <linearGradient id="bank-pillar" x1="0" y1="27" x2="0" y2="45" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFFFFF"/>
      <stop offset="100%" stop-color="#D7CEFF"/>
    </linearGradient>
    <linearGradient id="bank-coin" x1="42" y1="39" x2="56" y2="55" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#FFE66D"/>
      <stop offset="100%" stop-color="#F5B700"/>
    </linearGradient>
  </defs>
  <rect x="1.5" y="1.5" width="61" height="61" rx="16" fill="url(#bank-bg)" stroke="#FFFFFF" stroke-opacity="0.22" stroke-width="1.5"/>
  <rect x="3" y="3" width="58" height="58" rx="14.5" stroke="#FFFFFF" stroke-opacity="0.14" stroke-width="1"/>
  <circle cx="32" cy="24" r="18" fill="#FFFFFF" fill-opacity="0.09"/>
  <path d="M31.05 12.45C31.63 12.11 32.37 12.11 32.95 12.45L50.15 22.35C51.02 22.85 50.67 24.2 49.66 24.2H14.34C13.33 24.2 12.98 22.85 13.85 22.35L31.05 12.45Z" fill="url(#bank-roof)"/>
  <circle cx="32" cy="19.1" r="2.1" fill="#5B3BE8" fill-opacity="0.72"/>
  <rect x="13.5" y="25.4" width="37" height="3.2" rx="1.4" fill="#FFFFFF" fill-opacity="0.92"/>
  <rect x="17.2" y="29.8" width="5.2" height="15.2" rx="1.4" fill="url(#bank-pillar)"/>
  <rect x="29.4" y="29.8" width="5.2" height="15.2" rx="1.4" fill="url(#bank-pillar)"/>
  <rect x="41.6" y="29.8" width="5.2" height="15.2" rx="1.4" fill="url(#bank-pillar)"/>
  <path d="M19.8 31.6V43.2M32 31.6V43.2M44.2 31.6V43.2" stroke="#5B3BE8" stroke-opacity="0.22" stroke-width="1.2" stroke-linecap="round"/>
  <rect x="13.5" y="46.2" width="37" height="3.1" rx="1.35" fill="#FFFFFF" fill-opacity="0.9"/>
  <rect x="11" y="50.2" width="42" height="3.5" rx="1.75" fill="#FFFFFF"/>
  <circle cx="49" cy="47.5" r="8.2" fill="url(#bank-coin)" stroke="#3B23B5" stroke-width="1.8"/>
  <path d="M46.5 45.8H51.4M51.4 45.8L49.7 44.1M51.4 45.8L49.7 47.5M51.5 49.4H46.6M46.6 49.4L48.3 47.7M46.6 49.4L48.3 51.1" stroke="#1E1450" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''',
  kGcashLogoAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1792 422" fill="none">
<path fill="#007cff" stroke="#007cff" stroke-width="0.09375" opacity="1.00" d=" M 148.8 12.6 C 173.9 4.4 200.6 1.0 227.0 2.7 C 265.7 4.8 303.5 18.5 335.0 41.0 C 338.4 43.5 342.1 45.8 345.0 49.0 C 350.0 54.7 352.0 62.8 350.2 70.2 C 348.4 78.2 342.1 85.0 334.3 87.4 C 326.7 89.8 318.0 88.2 311.9 83.1 C 288.4 65.0 259.8 53.6 230.3 50.8 C 219.5 49.6 208.5 49.6 197.7 50.8 C 166.6 53.9 136.5 66.4 112.3 86.3 C 85.0 108.6 65.1 140.0 57.3 174.4 C 50.1 205.6 52.3 239.0 63.9 268.9 C 76.1 300.7 98.8 328.2 127.4 346.6 C 148.8 360.3 173.5 368.8 198.7 371.2 C 208.5 372.4 218.5 372.4 228.2 371.3 C 258.7 368.7 288.2 357.0 312.4 338.3 C 318.5 333.5 327.2 332.1 334.6 334.6 C 344.8 338.1 352.1 349.0 350.8 359.8 C 350.2 366.1 346.9 372.1 341.9 375.9 C 322.7 390.9 300.9 402.4 277.7 409.8 C 247.8 419.4 215.6 421.9 184.5 417.6 C 150.0 412.8 116.8 399.0 89.0 378.0 C 62.0 357.8 40.0 330.9 25.5 300.4 C 11.3 270.5 4.4 237.1 5.6 204.0 C 6.7 163.3 20.2 123.1 44.0 90.0 C 69.6 54.0 106.7 26.3 148.8 12.6 Z" />
<path fill="#6fbaf7" stroke="#6fbaf7" stroke-width="0.09375" opacity="1.00" d=" M 441.4 69.4 C 451.8 66.3 464.0 71.2 469.0 81.0 C 493.0 127.9 503.5 181.5 499.2 234.0 C 496.2 271.4 485.9 308.3 468.6 341.6 C 462.3 353.5 445.4 357.3 434.5 349.5 C 424.4 343.0 421.1 328.5 427.1 318.0 C 460.5 252.4 460.8 171.1 427.8 105.3 C 424.8 99.9 423.2 93.5 424.7 87.4 C 426.4 78.9 433.1 71.7 441.4 69.4 Z" />
<path fill="#002cb8" stroke="#002cb8" stroke-width="0.09375" opacity="1.00" d=" M 1601.8 75.8 C 1602.9 71.4 1607.3 68.1 1612.0 68.3 C 1621.0 68.3 1630.0 68.2 1639.0 68.3 C 1644.2 68.1 1649.0 72.7 1649.0 77.9 C 1649.2 104.3 1648.9 130.7 1649.1 157.0 C 1662.2 145.2 1679.2 138.4 1696.6 136.7 C 1716.3 134.7 1737.1 138.1 1753.8 149.2 C 1774.7 162.8 1786.2 187.5 1788.1 211.8 C 1788.7 235.2 1788.3 258.6 1788.4 282.0 C 1788.3 299.0 1788.6 316.1 1788.2 333.1 C 1786.9 337.4 1782.5 340.2 1778.1 340.0 C 1769.4 340.0 1760.6 340.1 1751.9 340.0 C 1747.2 340.2 1742.8 336.7 1741.8 332.2 C 1741.9 301.8 1741.8 271.4 1741.8 241.0 C 1741.8 234.9 1742.0 228.8 1741.4 222.7 C 1740.2 207.8 1734.6 192.0 1722.0 182.9 C 1711.8 175.3 1698.2 173.6 1685.9 175.7 C 1676.3 177.4 1667.3 182.5 1661.1 190.1 C 1652.5 200.7 1649.2 214.6 1649.1 228.0 C 1649.0 262.0 1649.1 296.1 1649.0 330.1 C 1649.1 335.1 1644.9 339.6 1639.9 339.9 C 1632.9 340.2 1626.0 339.9 1619.0 340.0 C 1615.7 340.0 1612.5 340.2 1609.3 339.7 C 1605.6 338.9 1602.6 335.8 1601.8 332.2 C 1601.8 246.7 1601.8 161.3 1601.8 75.8 Z" />
<path fill="#002cb8" stroke="#002cb8" stroke-width="0.09375" opacity="1.00" d=" M 145.6 97.5 C 188.0 71.9 245.3 72.6 286.5 100.5 C 296.7 108.0 298.8 124.0 290.9 133.9 C 283.8 143.6 269.1 146.5 259.0 140.0 C 243.0 129.8 223.6 125.4 204.8 127.6 C 186.0 129.6 168.0 138.3 154.8 151.8 C 141.6 164.9 133.0 182.5 130.9 201.0 C 129.0 216.0 131.5 231.5 137.7 245.3 C 145.9 263.5 160.8 278.6 179.0 287.0 C 197.6 295.8 219.4 297.2 239.0 291.1 C 265.2 283.1 286.9 261.4 294.4 235.1 C 275.6 235.2 256.8 235.1 238.0 235.1 C 229.0 235.1 220.3 229.5 216.6 221.4 C 212.0 212.1 214.4 200.0 222.2 193.2 C 226.2 189.6 231.5 187.2 236.9 187.0 C 265.3 186.8 293.6 186.9 322.0 186.9 C 331.3 186.6 340.3 192.4 344.0 200.9 C 347.2 207.5 346.2 215.0 345.8 222.1 C 343.3 252.9 329.4 282.6 307.4 304.4 C 286.3 325.6 257.8 339.3 228.0 342.3 C 198.7 345.5 168.4 338.4 143.5 322.5 C 118.4 306.6 98.8 281.9 89.2 253.7 C 79.4 225.2 79.9 193.3 90.1 165.0 C 100.1 137.0 120.1 112.8 145.6 97.5 Z" />
<path fill="#002cb8" stroke="#002cb8" stroke-width="0.09375" opacity="1.00" d=" M 722.8 80.5 C 743.4 78.2 764.6 79.9 784.2 86.7 C 807.6 94.8 828.8 109.5 843.6 129.4 C 846.8 133.1 848.3 138.6 846.1 143.2 C 843.5 149.2 836.6 151.1 831.5 154.5 C 825.7 157.4 820.1 163.0 813.0 161.3 C 807.5 160.6 804.8 155.3 801.4 151.5 C 788.3 137.0 769.5 128.2 750.1 126.2 C 734.7 124.7 718.8 126.4 704.4 132.4 C 687.5 139.5 673.4 152.6 664.6 168.6 C 655.9 184.5 653.1 203.1 654.8 221.0 C 656.0 235.2 660.8 249.2 669.1 260.9 C 680.5 277.0 697.5 289.1 716.7 294.2 C 730.3 297.6 744.8 298.8 758.6 295.3 C 776.1 291.1 792.8 282.4 805.2 269.1 C 814.0 259.7 820.0 247.7 822.5 235.1 C 822.6 234.6 822.8 233.5 822.9 233.0 C 798.5 233.1 774.1 233.0 749.8 233.1 C 744.5 232.1 739.9 227.5 739.6 222.0 C 739.3 217.0 739.6 212.0 739.5 207.0 C 739.5 203.4 739.1 199.4 741.2 196.2 C 743.6 192.1 748.3 189.9 752.9 190.2 C 786.3 190.2 819.7 190.2 853.1 190.2 C 862.0 189.9 869.9 198.1 869.2 207.0 C 868.8 219.6 869.1 232.5 866.0 244.8 C 862.3 260.5 856.0 275.6 847.0 289.0 C 839.5 300.3 829.4 309.6 818.3 317.3 C 803.8 327.2 787.6 334.5 770.6 338.7 C 747.8 344.5 723.6 343.1 701.0 337.0 C 669.9 328.5 642.8 307.4 625.9 280.1 C 607.7 250.9 603.2 214.5 610.2 181.2 C 617.0 148.4 638.1 119.4 665.8 100.8 C 682.7 89.5 702.5 82.7 722.8 80.5 Z" />
<path fill="#002cb8" stroke="#002cb8" stroke-width="0.09375" opacity="1.00" d=" M 1014.3 80.2 C 1032.5 78.5 1051.2 79.8 1068.7 85.3 C 1095.3 93.5 1119.6 110.6 1135.0 134.0 C 1138.0 138.4 1136.6 145.2 1131.9 147.9 C 1125.3 151.9 1118.4 155.7 1111.7 159.7 C 1108.7 161.4 1105.6 163.6 1102.0 163.1 C 1098.6 163.0 1095.9 160.6 1094.1 157.9 C 1083.5 142.1 1066.2 131.4 1047.8 127.5 C 1032.8 124.5 1017.0 125.2 1002.3 129.3 C 986.0 133.9 971.5 144.0 961.4 157.4 C 951.7 169.9 946.2 185.3 944.9 201.0 C 943.2 218.9 945.8 237.6 954.4 253.6 C 962.7 269.1 976.0 281.9 992.1 288.9 C 1007.1 295.5 1023.9 297.2 1040.0 295.6 C 1059.5 293.5 1078.4 284.1 1090.8 268.8 C 1093.2 265.9 1094.8 262.2 1098.0 260.1 C 1101.2 258.1 1105.5 258.4 1108.7 260.4 C 1116.3 264.8 1124.0 269.1 1131.6 273.5 C 1135.5 275.6 1137.5 280.6 1136.3 284.9 C 1135.1 288.2 1132.7 290.9 1130.7 293.7 C 1107.4 324.7 1068.6 342.8 1030.0 342.3 C 999.9 342.8 969.2 333.5 945.7 314.3 C 932.0 303.2 920.4 289.5 912.1 273.9 C 903.4 257.6 898.7 239.4 897.6 220.9 C 896.3 201.0 898.7 180.6 905.8 161.8 C 916.2 134.6 936.5 111.3 961.7 96.7 C 977.7 87.4 995.9 82.0 1014.3 80.2 Z" />
<path fill="#6fbaf7" stroke="#6fbaf7" stroke-width="0.09375" opacity="1.00" d=" M 376.4 110.6 C 386.7 107.9 398.4 113.2 403.2 122.7 C 429.2 177.7 429.2 244.3 403.2 299.3 C 399.9 305.8 393.3 310.6 386.0 311.8 C 377.5 313.3 368.4 309.7 363.1 302.9 C 357.6 295.8 356.6 285.6 360.6 277.6 C 380.0 235.5 379.7 185.0 360.1 143.0 C 354.2 130.1 362.6 113.6 376.4 110.6 Z" />
<path fill="#002cb8" stroke="#002cb8" stroke-width="0.09375" opacity="1.00" d=" M 1235.6 134.8 C 1254.5 131.0 1274.9 132.1 1292.3 140.8 C 1305.3 147.2 1316.3 158.3 1321.0 172.2 C 1321.6 163.2 1320.9 154.1 1321.3 145.0 C 1321.4 140.1 1326.1 136.0 1331.0 136.0 C 1340.4 135.9 1349.7 135.9 1359.1 136.0 C 1364.4 135.9 1369.1 140.6 1368.9 146.0 C 1368.9 205.3 1368.9 264.6 1368.9 324.0 C 1368.9 326.6 1369.0 329.3 1368.7 332.0 C 1368.0 336.6 1363.6 340.0 1359.0 340.0 C 1351.3 340.1 1343.7 339.9 1336.0 340.0 C 1333.4 340.0 1330.8 340.2 1328.4 339.6 C 1324.5 338.5 1321.5 335.0 1321.3 331.0 C 1321.0 324.9 1321.4 318.8 1321.1 312.8 C 1315.9 317.4 1311.1 322.4 1305.4 326.4 C 1291.2 337.0 1273.7 343.2 1256.0 343.2 C 1236.5 343.4 1217.0 337.3 1201.3 325.7 C 1186.0 314.6 1174.5 298.7 1167.7 281.2 C 1159.5 260.3 1157.8 237.2 1161.5 215.2 C 1165.0 194.7 1174.3 174.9 1189.0 160.0 C 1201.6 147.2 1218.1 138.4 1235.6 134.8 M 1255.4 175.5 C 1241.1 177.6 1228.0 185.9 1219.9 197.9 C 1205.1 219.4 1204.5 249.3 1217.0 272.0 C 1223.8 284.8 1235.6 295.3 1249.8 299.1 C 1267.9 304.3 1288.6 299.3 1302.2 286.2 C 1314.1 275.2 1320.2 259.0 1321.0 243.0 C 1322.2 224.5 1317.2 204.6 1303.8 191.2 C 1291.5 178.4 1272.8 172.7 1255.4 175.5 Z" />
<path fill="#002cb8" stroke="#002cb8" stroke-width="0.09375" opacity="1.00" d=" M 1472.3 133.3 C 1493.3 131.4 1515.5 134.1 1533.6 145.5 C 1549.8 155.5 1560.5 173.2 1562.8 192.0 C 1563.4 197.5 1558.6 202.9 1553.1 202.7 C 1544.4 202.8 1535.6 202.7 1527.0 202.8 C 1524.0 202.9 1520.8 202.5 1518.6 200.4 C 1515.5 197.9 1515.3 193.7 1513.7 190.3 C 1510.7 183.3 1504.3 178.2 1497.1 175.9 C 1489.5 173.5 1481.4 173.4 1473.6 174.4 C 1467.2 175.3 1460.6 177.3 1456.2 182.3 C 1451.4 187.6 1451.2 196.6 1455.9 202.0 C 1460.8 207.7 1468.1 210.5 1475.0 213.0 C 1494.7 219.6 1515.5 223.1 1534.1 232.8 C 1544.9 238.4 1554.9 246.6 1560.4 257.6 C 1569.1 274.9 1567.6 296.7 1556.6 312.6 C 1547.3 326.4 1532.2 335.1 1516.4 339.4 C 1497.1 344.6 1476.3 344.5 1457.1 339.1 C 1442.4 334.9 1428.5 327.1 1418.2 315.8 C 1410.1 307.0 1404.3 295.9 1402.4 284.0 C 1401.4 278.4 1406.3 272.8 1412.0 272.8 C 1421.7 272.7 1431.4 272.8 1441.0 272.8 C 1445.6 272.6 1449.9 275.7 1451.1 280.1 C 1452.6 285.2 1455.6 289.9 1459.7 293.3 C 1468.0 300.3 1479.3 302.8 1490.0 302.1 C 1498.3 301.7 1507.0 300.0 1513.5 294.5 C 1519.1 289.8 1521.2 281.0 1517.2 274.7 C 1513.7 269.4 1507.5 266.6 1501.7 264.2 C 1484.9 257.9 1467.1 255.0 1450.3 248.7 C 1438.0 244.2 1425.8 238.0 1417.0 228.0 C 1404.2 213.6 1401.5 191.9 1408.2 174.2 C 1413.8 159.6 1426.1 148.5 1440.0 142.0 C 1450.1 137.1 1461.2 134.4 1472.3 133.3 Z" />
</svg>''',
  kMayaLogoAsset: '''
<svg width="148" height="43" viewBox="0 0 148 43" fill="none" xmlns="http://www.w3.org/2000/svg">
<g clip-path="url(#clip0_471_16720)">
<path d="M33.225 0.246094C29.8429 0.245183 26.5947 1.56799 24.1754 3.93151L25.4869 6.42342L24.9492 6.85623C23.8127 4.88731 22.184 3.24764 20.2227 2.09801C18.2614 0.948375 16.035 0.328271 13.7618 0.298547C6.62705 0.298547 0.8563 6.54147 0.8563 13.8598V29.5983C0.850744 29.7324 0.873076 29.8662 0.921861 29.9912C0.970646 30.1162 1.04485 30.2298 1.13976 30.3247C1.23466 30.4196 1.3482 30.4938 1.47324 30.5426C1.59828 30.5914 1.7321 30.6137 1.86621 30.6081H7.03366C7.15988 30.6099 7.28517 30.5863 7.40213 30.5389C7.51909 30.4914 7.62531 30.4209 7.71457 30.3316C7.80382 30.2424 7.87428 30.1361 7.92177 30.0192C7.96926 29.9022 7.99282 29.7769 7.99106 29.6507V13.6893C7.99106 10.0564 10.1944 7.13166 13.9454 7.13166C17.4472 7.13166 19.9523 9.75472 19.9523 13.6238V26.7391C19.9433 26.8691 19.9611 26.9996 20.0043 27.1226C20.0476 27.2455 20.1155 27.3584 20.2039 27.4542C20.2923 27.5499 20.3994 27.6266 20.5185 27.6796C20.6376 27.7325 20.7662 27.7606 20.8966 27.7621H25.7886C25.9189 27.7606 26.0476 27.7325 26.1667 27.6796C26.2858 27.6266 26.3929 27.5499 26.4813 27.4542C26.5697 27.3584 26.6376 27.2455 26.6809 27.1226C26.7242 26.9996 26.7418 26.8691 26.7329 26.7391V13.6238C26.6748 12.7862 26.791 11.9456 27.0742 11.1553C27.3574 10.3649 27.8014 9.6418 28.3783 9.03172C28.9551 8.42163 29.6521 7.9378 30.4254 7.61075C31.1987 7.28371 32.0314 7.12058 32.8709 7.13166C36.6088 7.13166 38.6941 10.1088 38.6941 13.6893V29.6245C38.7043 29.8842 38.8157 30.1297 39.0043 30.3086C39.193 30.4874 39.444 30.5855 39.704 30.5819H44.819C44.9536 30.5895 45.0883 30.5686 45.2143 30.5205C45.3403 30.4725 45.4546 30.3983 45.55 30.303C45.6453 30.2077 45.7194 30.0933 45.7675 29.9673C45.8156 29.8413 45.8365 29.7066 45.8289 29.572V13.8336C45.8289 6.489 40.3073 0.246094 33.225 0.246094Z" fill="#75EEA5"/>
<path d="M79.5607 0.83599H74.8654C74.7349 0.826886 74.6039 0.845008 74.4808 0.889203C74.3576 0.933398 74.245 1.00271 74.15 1.09273C74.0551 1.18275 73.9799 1.29151 73.9292 1.41213C73.8785 1.53275 73.8534 1.66258 73.8555 1.79341V2.43606L75.5212 5.05914L75.0622 5.50505C73.6872 3.8842 71.9806 2.57716 70.0574 1.67215C68.1343 0.767138 66.0394 0.285208 63.9141 0.258911C59.9523 0.446798 56.2141 2.14989 53.4725 5.01607C50.7309 7.88225 49.1955 11.6923 49.1837 15.6586C49.1719 19.6249 50.6846 23.444 53.4091 26.3264C56.1337 29.2089 59.8616 30.9341 63.8223 31.1456C65.9576 31.1227 68.0633 30.6426 69.9976 29.7377C71.9319 28.8327 73.6498 27.524 75.0359 25.8994L75.4294 26.2142L73.7637 28.9422V29.5455C73.7619 29.6786 73.7869 29.8107 73.837 29.934C73.8871 30.0574 73.9614 30.1694 74.0556 30.2635C74.1497 30.3577 74.2617 30.432 74.3851 30.4821C74.5084 30.5322 74.6405 30.5572 74.7736 30.5554H79.5607C79.6953 30.563 79.83 30.5421 79.956 30.494C80.082 30.446 80.1964 30.3718 80.2917 30.2765C80.387 30.1812 80.4612 30.0668 80.5092 29.9408C80.5573 29.8148 80.5782 29.6801 80.5706 29.5455V1.79341C80.5769 1.66145 80.5547 1.52969 80.5055 1.40711C80.4562 1.28452 80.3811 1.174 80.2852 1.0831C80.1893 0.992211 80.075 0.923085 79.95 0.880438C79.8249 0.83779 79.6921 0.822627 79.5607 0.83599ZM63.8223 24.5092C61.4883 24.5092 59.2499 23.582 57.5995 21.9316C55.9491 20.2812 55.0219 18.0428 55.0219 15.7088C55.0219 13.3748 55.9491 11.1364 57.5995 9.48599C59.2499 7.83559 61.4883 6.90841 63.8223 6.90841C66.1563 6.90841 68.3947 7.83559 70.0451 9.48599C71.6955 11.1364 72.6227 13.3748 72.6227 15.7088C72.6227 18.0428 71.6955 20.2812 70.0451 21.9316C68.3947 23.582 66.1563 24.5092 63.8223 24.5092Z" fill="#75EEA5"/>
<path d="M146.66 0.83599H141.965C141.835 0.826886 141.704 0.845008 141.58 0.889203C141.457 0.933398 141.345 1.00271 141.25 1.09273C141.155 1.18275 141.08 1.29151 141.029 1.41213C140.978 1.53275 140.953 1.66258 140.955 1.79341V2.43606L142.621 5.05914L142.162 5.50505C140.787 3.8842 139.08 2.57716 137.157 1.67215C135.234 0.767138 133.139 0.285208 131.014 0.258911C126.913 0.258911 122.98 1.88805 120.08 4.78793C117.18 7.6878 115.551 11.6209 115.551 15.7219C115.551 19.823 117.18 23.756 120.08 26.6559C122.98 29.5558 126.913 31.1849 131.014 31.1849C133.149 31.162 135.255 30.6819 137.189 29.777C139.123 28.8721 140.841 27.5633 142.227 25.9388L142.621 26.2536L140.955 28.9816V29.5848C140.953 29.718 140.978 29.8501 141.028 29.9734C141.079 30.0967 141.153 30.2087 141.247 30.3029C141.341 30.397 141.453 30.4713 141.577 30.5215C141.7 30.5716 141.832 30.5965 141.965 30.5947H146.66C146.795 30.6023 146.93 30.5814 147.056 30.5334C147.182 30.4853 147.296 30.4112 147.391 30.3158C147.487 30.2205 147.561 30.1061 147.609 29.9801C147.657 29.8542 147.678 29.7195 147.67 29.5848V1.79341C147.677 1.66145 147.654 1.52969 147.605 1.40711C147.556 1.28452 147.481 1.174 147.385 1.0831C147.289 0.992211 147.175 0.923085 147.05 0.880438C146.925 0.83779 146.792 0.822627 146.66 0.83599ZM131.014 24.5092C128.68 24.5092 126.441 23.582 124.791 21.9316C123.141 20.2812 122.213 18.0428 122.213 15.7088C122.213 13.3748 123.141 11.1364 124.791 9.48599C126.441 7.83559 128.68 6.90841 131.014 6.90841C133.348 6.90841 135.586 7.83559 137.237 9.48599C138.887 11.1364 139.814 13.3748 139.814 15.7088C139.814 18.0428 138.887 20.2812 137.237 21.9316C135.586 23.582 133.348 24.5092 131.014 24.5092Z" fill="#75EEA5"/>
<path d="M111.692 0.836614H106.879C106.105 0.836614 105.686 1.25631 105.686 1.66289V16.1816C105.754 17.1966 105.606 18.2146 105.252 19.1684C104.898 20.1222 104.346 20.9901 103.632 21.715C102.918 22.44 102.059 23.0054 101.111 23.3741C100.163 23.7428 99.1471 23.9064 98.1311 23.8541C93.908 23.8541 91.18 20.7064 91.18 16.1816V1.66289C91.18 1.25631 90.5242 0.836614 90.1046 0.836614H84.8584C84.6453 0.854468 84.4453 0.947259 84.294 1.09852C84.1428 1.24977 84.05 1.44972 84.0321 1.66289V16.0898C83.99 19.8609 85.4425 23.4954 88.0722 26.1987C90.7018 28.9021 94.2947 30.4545 98.0655 30.5167C101.669 30.52 105.149 29.2044 107.85 26.8181L108.125 27.0673L105.987 29.9789V31.1462C105.987 34.1234 101.515 35.789 98.9049 35.789H97.2393C97.1056 35.7802 96.9714 35.798 96.8447 35.8415C96.7179 35.885 96.6011 35.9533 96.501 36.0424C96.4009 36.1315 96.3195 36.2397 96.2616 36.3605C96.2037 36.4814 96.1705 36.6126 96.1638 36.7465V41.4942C96.1872 41.7609 96.3115 42.0085 96.5114 42.1865C96.7113 42.3645 96.9718 42.4593 97.2393 42.4516H98.9049C106.879 42.4516 112.702 37.8088 112.702 29.0609V1.66289C112.667 1.42429 112.544 1.20747 112.357 1.05471C112.17 0.901952 111.933 0.824202 111.692 0.836614Z" fill="#75EEA5"/>
</g>
<defs>
<clipPath id="clip0_471_16720">
<rect width="146.879" height="42.2314" fill="white" transform="translate(0.804688 0.246094)"/>
</clipPath>
</defs>
</svg>''',
  kSettingsPlayerAppearanceIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Music Player Appearance">
  <rect x="3" y="3" width="18" height="18" rx="4.5"/>
  <circle cx="10.5" cy="12" r="4"/>
  <circle cx="10.5" cy="12" r="1.1"/>
  <path d="M17.2 7.5v5l-2 2"/>
</svg>''',
  kSettingsNavigationMenuIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Navigation Menu">
  <rect x="3.5" y="4" width="17" height="16" rx="4"/>
  <rect x="6" y="13.5" width="12" height="4" rx="2"/>
  <path d="M9.2 15.5h.01M12 15.5h.01M14.8 15.5h.01"/>
</svg>''',
  kSettingsColorSchemeIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Color Scheme">
  <circle cx="12" cy="8.5" r="4"/>
  <circle cx="8.5" cy="14.5" r="4"/>
  <circle cx="15.5" cy="14.5" r="4"/>
</svg>''',
  kSettingsAppFontIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="App Font">
  <path d="M4 17.5L8.1 6.5H9.6L13.7 17.5"/>
  <path d="M5.4 14H12.3"/>
  <path d="M15.6 11.4C15.6 10.1 16.6 9.3 18 9.3C19.3 9.3 20.2 10.2 20.2 11.7V17.5"/>
  <path d="M20.2 13.7C19.6 13.1 18.7 12.8 17.8 12.8C16.3 12.8 15.3 13.8 15.3 15.2C15.3 16.6 16.2 17.5 17.6 17.5C18.7 17.5 19.6 16.9 20.2 16"/>
</svg>''',
  kSettingsFontSizeIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Font Size">
  <path d="M3.5 6.5h10M8.5 6.5v11"/>
  <path d="M14 11.5h6.5M17.25 11.5v6"/>
</svg>''',
  kSettingsUiStyleIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="UI Style">
  <path d="m12 4.2 8 4.3-8 4.3-8-4.3 8-4.3Z"/>
  <path d="m4 12.6 8 4.3 8-4.3"/>
  <path d="m4 16.3 8 4.3 8-4.3"/>
</svg>''',
  kSettingsSearchGenreCardsIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Search Genre Cards">
  <circle cx="10.5" cy="10.5" r="6"/>
  <path d="m15.2 15.2 4.8 4.8"/>
  <path d="M7.8 9.2h5.4M7.8 11.8h3.4"/>
</svg>''',
  kSettingsLibraryMoodsIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Moods & Genres in Library">
  <rect x="3.5" y="4" width="7.2" height="10" rx="1.8"/>
  <rect x="13.3" y="4" width="7.2" height="6" rx="1.8"/>
  <rect x="3.5" y="16.4" width="7.2" height="3.6" rx="1.5"/>
  <rect x="13.3" y="12.4" width="7.2" height="7.6" rx="1.8"/>
</svg>''',
  kSettingsUiIconsIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="UI Icons">
  <rect x="4" y="4" width="6.5" height="6.5" rx="1.8"/>
  <circle cx="16.75" cy="7.25" r="3.25"/>
  <path d="M7.25 13.5L10.5 16.75L7.25 20L4 16.75Z"/>
  <rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.8"/>
</svg>''',
  kSettingsAudioQualityIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Audio & Stream Quality">
  <path d="M4 10.5V13.5M8 7.5V16.5M12 4.5V19.5M16 7.5V16.5M20 10.5V13.5"/>
</svg>''',
  kSettingsProviderExtensionsIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Provider Extensions">
  <path d="M6 7.5H8.7a2.1 2.1 0 1 1 3.6 0H15a1.5 1.5 0 0 1 1.5 1.5v2.7a2.1 2.1 0 1 1 0 3.6V18a1.5 1.5 0 0 1-1.5 1.5h-2.7a2.1 2.1 0 1 0-3.6 0H6A1.5 1.5 0 0 1 4.5 18v-2.7a2.1 2.1 0 1 0 0-3.6V9A1.5 1.5 0 0 1 6 7.5Z"/>
</svg>''',
  kSettingsPlaybackIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Playback & Transitions">
  <path d="M3.5 8H7.5L14.5 16H20.5"/>
  <path d="M3.5 16H7.5L14.5 8H20.5"/>
  <path d="M17.5 5L20.5 8L17.5 11"/>
  <path d="M17.5 13L20.5 16L17.5 19"/>
</svg>''',
  kSettingsSoundsMotionIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Sounds & Motion">
  <path d="M4.5 9.8H7.6L12 6V18L7.6 14.2H4.5A1.2 1.2 0 0 1 3.3 13V11A1.2 1.2 0 0 1 4.5 9.8Z"/>
  <path d="M15.4 8.8A4.8 4.8 0 0 1 15.4 15.2"/>
  <path d="M18.2 6.2A8.4 8.4 0 0 1 18.2 17.8"/>
</svg>''',
  kSettingsStorageIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Storage & Offline">
  <rect x="3.5" y="4.5" width="17" height="6.5" rx="2"/>
  <rect x="3.5" y="13" width="17" height="6.5" rx="2"/>
  <circle cx="7.2" cy="7.75" r="0.8"/>
  <circle cx="7.2" cy="16.25" r="0.8"/>
</svg>''',
  kSettingsMiscIconAsset: '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" role="img" aria-label="Miscellaneous">
  <rect x="4" y="4" width="6.5" height="6.5" rx="2"/>
  <rect x="13.5" y="4" width="6.5" height="6.5" rx="2"/>
  <rect x="4" y="13.5" width="6.5" height="6.5" rx="2"/>
  <circle cx="16.75" cy="16.75" r="3.25"/>
</svg>''',
};

/// Renders an SVG from [kInlineSvgIcons] when registered, falling back to
/// [SvgPicture.asset] for existing bundled assets such as brand/effect icons.
/// When [iconFamily] is omitted, resolves the active `AppIconFamily` from
/// `context.tokens.iconFamily` so every UI icon across the app adapts live.
Widget buildInlineOrAssetSvg(
  String assetPath, {
  Key? key,
  required double size,
  ColorFilter? colorFilter,
  AppIconFamily? iconFamily,
  bool? lightSurface,
  bool muted = false,
}) {
  return _InlineOrAssetSvgWidget(
    key: key,
    assetPath: assetPath,
    size: size,
    colorFilter: colorFilter,
    iconFamily: iconFamily,
    lightSurface: lightSurface,
    muted: muted,
  );
}

class _InlineOrAssetSvgWidget extends StatelessWidget {
  const _InlineOrAssetSvgWidget({
    super.key,
    required this.assetPath,
    required this.size,
    this.colorFilter,
    this.iconFamily,
    this.lightSurface,
    this.muted = false,
  });

  final String assetPath;
  final double size;
  final ColorFilter? colorFilter;
  final AppIconFamily? iconFamily;
  final bool? lightSurface;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    // Preserve full 3D multi-gradient shading for signature Skift Credits &
    // Redeem 3D emblems across all icon families and theme accents.
    if (assetPath == kCreditsIconAsset || assetPath == kRedeemIconAsset) {
      final artwork = SvgPicture.string(
        kInlineSvgIcons[assetPath]!,
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
      return muted ? Opacity(opacity: 0.52, child: artwork) : artwork;
    }

    final tokens = context.tokens;
    final resolvedFamily = iconFamily ?? tokens.iconFamily;
    final resolvedLightSurface =
        lightSurface ?? (Theme.of(context).brightness == Brightness.light);

    switch (resolvedFamily) {
      case AppIconFamily.lumino:
        final lumino = LuminoIcons.buildAssetSvg(
          assetPath,
          size: size,
          lightSurface: resolvedLightSurface,
          muted: muted,
        );
        if (lumino != null) return lumino;
      case AppIconFamily.chroma:
        final chroma = ChromaIcons.buildAssetSvg(
          assetPath,
          size: size,
          lightSurface: resolvedLightSurface,
          muted: muted,
        );
        if (chroma != null) return chroma;
      case AppIconFamily.prism:
        final prism = PrismIcons.buildAssetSvg(
          assetPath,
          size: size,
          lightSurface: resolvedLightSurface,
          muted: muted,
        );
        if (prism != null) return prism;
      case AppIconFamily.studio:
        final studio = StudioIcons.buildAssetSvg(
          assetPath,
          size: size,
          colorFilter:
              colorFilter ?? ColorFilter.mode(tokens.ink, BlendMode.srcIn),
        );
        if (studio != null) return studio;
      case AppIconFamily.groove:
        final groove = GrooveIcons.buildAssetSvg(
          assetPath,
          size: size,
          colorFilter:
              colorFilter ?? ColorFilter.mode(tokens.ink, BlendMode.srcIn),
        );
        if (groove != null) return groove;
      case AppIconFamily.aether:
        final aether = AetherIcons.buildAssetSvg(
          assetPath,
          size: size,
          colorFilter:
              colorFilter ?? ColorFilter.mode(tokens.ink, BlendMode.srcIn),
        );
        if (aether != null) return aether;
      case AppIconFamily.frosted:
        final frosted = FrostedIcons.buildAssetSvg(
          assetPath,
          size: size,
          lightSurface: resolvedLightSurface,
          muted: muted,
        );
        if (frosted != null) return frosted;
      case AppIconFamily.classic:
        break;
    }

    final inline = kInlineSvgIcons[assetPath];
    if (inline != null) {
      return SvgPicture.string(
        inline,
        width: size,
        height: size,
        colorFilter: colorFilter,
      );
    }
    return SvgPicture.asset(
      assetPath,
      width: size,
      height: size,
      colorFilter: colorFilter,
    );
  }
}

/// Renders a wide/rectangular brand SVG constrained by [height] from
/// [kInlineSvgIcons] when registered, falling back to [SvgPicture.asset].
Widget buildInlineOrAssetSvgHeight(
  String assetPath, {
  Key? key,
  required double height,
  BoxFit fit = BoxFit.contain,
  String? semanticsLabel,
}) {
  final inline = kInlineSvgIcons[assetPath];
  if (inline != null) {
    return SvgPicture.string(
      inline,
      key: key,
      height: height,
      fit: fit,
      semanticsLabel: semanticsLabel,
    );
  }
  return SvgPicture.asset(
    assetPath,
    key: key,
    height: height,
    fit: fit,
    semanticsLabel: semanticsLabel,
  );
}
