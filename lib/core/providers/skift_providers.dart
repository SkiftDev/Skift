import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../features/visualizer/ncs_visualizer_state.dart';
import '../../shared/widgets/track_artwork.dart';
import '../audio/audio_engine_ffi.dart';
import '../audio/audio_output_service.dart';
import '../audio/autoeq_catalog_service.dart';
import '../audio/automix.dart';
import '../audio/crossfade_replaygain.dart';
import '../audio/flac_authenticity/flac_authenticity.dart';
import '../audio/skift_audio_controller.dart';
import '../audio/skift_audio_handler.dart';
import '../audio/skift_sound_lab_dsp.dart';
import '../audio/sound_lab_presets.dart';
import '../audio/sound_tuning.dart';
import '../audio/spatial_stream_policy.dart';
import '../audio/skift_eq_codec.dart';
import '../audio/system_equalizer_service.dart';
import '../audio/vinyl_outer_media_storage.dart';
import '../audio/vinyl_r2_video_catalog.dart';
import '../integrations/integrations_controller.dart';
import '../auth/auth_models.dart';
import '../auth/skift_auth_service.dart';
import '../auth/qr_auth_service.dart';
import '../cloud/skift_cloud_sync_service.dart';
import '../config/app_config.dart';
import '../downloads/music_download_controller.dart';
import '../downloads/wifi_transfer_controller.dart';
import '../local/local_library_controller.dart';
import '../local/local_profile_avatar_storage.dart';
import '../local/private_cover_vault.dart';
import '../permissions/app_startup_permissions_service.dart';
import '../security/app_access_controller.dart';
import '../security/app_access_service.dart';
import '../share/music_share_service.dart';
import '../support/buy_me_a_coffee_service.dart';
import '../models/audio_fx_state.dart';
import '../models/home_feed.dart';
import '../models/lyrics_document.dart';
import '../models/media_track.dart';
import '../models/music_style.dart';
import '../models/app_ui_style.dart';
import '../models/navigation_bar_style.dart';
import '../theme/ui_dpi_scale_scope.dart';
import '../models/player_appearance.dart';
import '../models/profile_avatars.dart';
import '../models/radio_station.dart';
import '../models/ytm_search_models.dart';
import '../network/direct_lossless_providers_client.dart';
import '../network/direct_lyrics_client.dart';
import '../network/direct_radio_client.dart';
import '../network/direct_soundcloud_client.dart';
import '../network/direct_ytmusic_client.dart';
import '../network/home_feed_cache_service.dart';
import '../network/skift_api_client.dart';
import '../spotify/levyra_spotify_playlist_importer.dart';
import '../spotify/multi_provider_playlist_importer.dart';
import '../spotify/spotify_playlist_models.dart';
import '../spotify/spotify_playlist_sync_service.dart';
import '../spotify/spotify_sync_controller.dart';
import '../spotify/spotify_web_session_service.dart';
import '../spotify/youtube_music_playlist_sync_service.dart';
import '../stats/listening_stats_service.dart';
import '../support/bug_report_service.dart';
import 'audio_provider_extensions_controller.dart';
import '../taste/user_taste_profiler.dart';
import '../taste/discovery.dart';
import '../stats/listening_journal.dart';
import '../theme/skift_theme.dart';
import '../video/skift_video_cache_proxy.dart';
import '../video/skift_video_controller.dart';

const String _kOnboardingSeenKey = 'skift_onboarding_seen_v1';
const String _kThemeModeKey = 'skift_theme_mode_v1';
const String _kHapticsEnabledKey = 'skift_haptics_enabled_v1';
const String _kGaplessPlaybackKey = 'skift_gapless_playback_v1';
const String _kCrossfadeSecondsKey = 'skift_crossfade_seconds_v1';
const String _kAutomixEnabledKey = 'skift_automix_enabled_v1';
const String _kAutomixStyleKey = 'skift_automix_style_v1';
const String _kReplayGainModeKey = 'skift_replaygain_mode_v1';
const String _kReplayGainPreampDbKey = 'skift_replaygain_preamp_db_v1';
const String _kSkiftEqSettingsKey = 'skift_eq_settings_v2';
const String _kSpatialAudioServiceKey = 'skift_spatial_audio_service_v1';
const String _kDeviceEqAssignmentsKey = 'skift_device_eq_assignments_v1';
const String _kReplayGainPreventClippingKey =
    'skift_replaygain_prevent_clipping_v1';
const String _kCellularDataSaverKey = 'skift_cellular_data_saver_v1';
const String _kAutoCacheCoversKey = 'skift_auto_cache_covers_v1';
const String _kMiscKeepScreenOnKey = 'skift_misc_keep_screen_on_v1';
const String _kMiscHideStatusBarKey = 'skift_misc_hide_status_bar_v1';
const String _kMiscHideHomeTrackIndicatorsKey =
    'skift_misc_hide_home_track_indicators_v1';
const String _kMiscShowAudioFormatBadgesKey =
    'skift_misc_show_audio_format_badges_v1';
const String _kMiscCompactTrackRowsKey = 'skift_misc_compact_track_rows_v1';
const String _kMiscAutoPlayNextKey = 'skift_misc_auto_play_next_v1';
const String _kMiscPauseOnHeadsetDisconnectKey =
    'skift_misc_pause_on_headset_disconnect_v1';
const String _kMiscSaveSearchHistoryKey = 'skift_misc_save_search_history_v1';
const String _kMiscAutoMatchLyricsKey = 'skift_misc_auto_match_lyrics_v1';
const String _kMiscIncludeLiveTracksKey = 'skift_misc_include_live_tracks_v1';
const String _kMiscHideDuplicateTracksKey =
    'skift_misc_hide_duplicate_tracks_v1';
const String _kMiscShareListeningStatsKey =
    'skift_misc_share_listening_stats_v1';
const String _kMiscShowCrashDiagnosticsKey =
    'skift_misc_show_crash_diagnostics_v1';
const String _kMiscAutoOpenPlayerKey = 'skift_misc_auto_open_player_v1';
const String _kMiscOpenOnLyricsTabKey = 'skift_misc_open_on_lyrics_tab_v1';
const String _kMiscPauseOnMuteKey = 'skift_misc_pause_on_mute_v1';
const String _kMiscAutoShuffleQueueKey = 'skift_misc_auto_shuffle_queue_v1';
const String _kMiscSkipShortTracksKey = 'skift_misc_skip_short_tracks_v1';
const String _kPlayerShowTotalDurationKey =
    'skift_player_show_total_duration_v1';
const String _kClassicShowNcsVisualizerKey =
    'skift_classic_show_ncs_visualizer_v1';
const String _kPlayerDoubleTapActionKey = 'skift_player_double_tap_action_v1';
const String _kPlayerSwipeArtworkToSkipKey =
    'skift_player_swipe_artwork_skip_v1';
const String _kMiniPlayerSwipeToSkipKey = 'skift_mini_player_swipe_skip_v1';
const String _kMiniPlayerShowProgressKey =
    'skift_mini_player_show_progress_v1';
const String _kSeekStepSecondsKey = 'skift_seek_step_seconds_v1';
const String _kSkipPreviousRestartSecondsKey =
    'skift_skip_previous_restart_sec_v1';
const String _kSmoothPlayPauseFadeKey = 'skift_smooth_play_pause_fade_v1';
const String _kSleepTimerFadeOutKey = 'skift_sleep_timer_fade_out_v1';
const String _kMaxVolumePercentKey = 'skift_max_volume_percent_v1';
const String _kLyricsFontScaleKey = 'skift_lyrics_font_scale_v1';
const String _kLyricsAlignmentKey = 'skift_lyrics_alignment_v1';
const String _kStartupTabIndexKey = 'skift_startup_tab_index_v1';
const String _kSoundsEnabledKey = 'skift_ui_sounds_enabled_v1';
const String _kBigSettingsCardsKey = 'skift_big_settings_cards_v1';
const String _kReduceMotionKey = 'skift_reduce_motion_v1';
const String kDisableSplashAnimationKey = 'skift_disable_splash_animation_v1';
const String _kSearchGenreShowcaseKey = 'skift_search_genre_showcase_v1';
const String _kLibraryShowMoodsGenresKey =
    'skift_library_show_moods_genres_v1';
const String _kOfflineModeKey = 'skift_offline_mode_v1';
const String _kCarDapModeKey = 'skift_car_dap_mode_v1';
const String _kVideoModeEnabledKey = 'skift_video_mode_enabled_v1';
const String _kPlayerAdaptiveColorKey = 'skift_player_adaptive_color_v1';
const String _kMixifyAdaptiveColorKey = 'skift_mixify_adaptive_color_v1';
const String _kHorizonAdaptiveColorKey = 'skift_horizon_adaptive_color_v1';
const String _kLumaAdaptiveColorKey = 'skift_luma_adaptive_color_v1';
const String _kCardStackAdaptiveColorKey =
    'skift_card_stack_adaptive_color_v1';
const String _kVinylAdaptiveColorKey = 'skift_vinyl_adaptive_color_v1';
const String _kPlayerAppearanceKey = 'skift_player_appearance_v1';
const String _kVinylDeckSpinKey = 'skift_vinyl_deck_spin_v1';
const String _kVinylDeckFullCoverKey = 'skift_vinyl_deck_full_cover_v1';
const String _kVinylDeckAtmosphereFxKey = 'skift_vinyl_deck_atmosphere_fx_v1';
const String _kVinylDeckLiquidGlassBgKey =
    'skift_vinyl_deck_liquid_glass_bg_v1';
const String _kVinylDeckBackgroundStyleKey =
    'skift_vinyl_deck_background_style_v1';
const String _kVinylDeckFlashingLyricsKey =
    'skift_vinyl_deck_flashing_lyrics_v1';
const String _kVinylDeckReduceGlowKey = 'skift_vinyl_deck_reduce_glow_v1';
const String _kVinylDeckShowVisualizerKey =
    'skift_vinyl_deck_show_visualizer_v1';
const String _kVinylDeckSidebarExpandedKey =
    'skift_vinyl_deck_sidebar_expanded_v1';
const String _kVinylDeckSpeedKey = 'skift_vinyl_deck_speed_v1';
const String _kVinylTonearmStyleKey = 'skift_vinyl_tonearm_style_v1';
const String _kVinylDeckDiscDesignKey = 'skift_vinyl_deck_disc_design_v1';
const String _kVinylDeckCustomMediaPathKey =
    'skift_vinyl_deck_custom_media_path_v1';
const String _kVinylDeckCustomMediaKindKey =
    'skift_vinyl_deck_custom_media_kind_v1';
const String _kVinylDeckCustomMediaNameKey =
    'skift_vinyl_deck_custom_media_name_v1';
const String _kVinylDeckCustomMediaOpacityKey =
    'skift_vinyl_deck_custom_media_opacity_v1';
const String _kVinylDeckCustomMediaSpinsKey =
    'skift_vinyl_deck_custom_media_spins_v1';
const String _kLumaAuraShapeKey = 'skift_luma_aura_shape_v1';
const String _kClassicPlayerStyleKey = 'skift_classic_player_style_v1';
const String _kLumaAuraPolarityKey = 'skift_luma_aura_polarity_v1';
const String _kLumaVinylOnlyKey = 'skift_luma_vinyl_only_v1';
const String _kHorizonFlashLyricsStyleKey =
    'skift_horizon_flash_lyrics_style_v1';
const String _kHorizonCoverTransitionStyleKey =
    'skift_horizon_cover_transition_style_v1';
const String _kHorizonShowCoverStampKey = 'skift_horizon_show_cover_stamp_v1';
const String _kCardStackGlassStyleKey = 'skift_card_stack_glass_style_v1';
const String _kCardStackCoverAnimationKey =
    'skift_card_stack_cover_animation_v1';
const String _kCardStackShowPalettePickerKey =
    'skift_card_stack_show_palette_picker_v1';
const String _kCardStackShowSignalCapsuleKey =
    'skift_card_stack_show_signal_capsule_v1';
const String _kMinimalColorSchemeKey = 'skift_minimal_color_scheme_v1';
const String _kMinimalToggleColorKey = 'skift_minimal_toggle_color_v1';
const String _kMinimalAudioOutputColorKey =
    'skift_minimal_audio_output_color_v1';
const String _kAppColorSchemeKey = 'skift_app_color_scheme_v1';
const String _kFixedUsbVolGuardKey = 'skift_fixed_usb_vol_guard_v1';
const String _kFixedUsbVolAutoPauseKey = 'skift_fixed_usb_vol_auto_pause_v1';
const String _kFixedUsbVolLockKey = 'skift_fixed_usb_vol_lock_v1';
const String _kAppFontFamilyKey = 'skift_app_font_family_v1';
const String _kAppleXFontSizeKey = 'skift_apple_x_font_size_v1';
const String _kAppleXPlayerKey = 'skift_apple_x_player_v1';
const String _kAppleXClassicStyleKey = 'skift_apple_x_classic_style_v1';
const String _kAppScreenSizeKey = 'skift_app_screen_size_v1';
const String _kAppIconFamilyKey = 'skift_app_icon_family_v1';
const String _kGuestAvatarUriKey = 'skift_guest_avatar_uri_v1';
const String _kLocalAvatarPathKey = 'skift_local_profile_avatar_v1';
const String _kAppUiStyleKey = 'skift_app_ui_style_v1';
const String _kMinxM3eVariantKey = 'skift_minx_m3e_variant_v1';
const String _kMinxM3eColorSchemeKey = 'skift_minx_m3e_color_scheme_v1';
const String _kMinxMinimalXExpressiveIconsKey =
    'skift_minx_minimal_x_expressive_icons_v1';
const String _kClassicCleanModeKey = 'skift_classic_clean_mode_v1';
const String _kNavigationBarStyleKey = 'skift_navigation_bar_style_v1';
const String _kClassicNavBarSurfaceKey = 'skift_classic_nav_bar_surface_v1';
const String _kClassicNavBarToneKey = 'skift_classic_nav_bar_tone_v1';
const String _kFloatingNavPillAccentKey = 'skift_floating_nav_pill_accent_v1';
const String _kFloatingNavPillSurfaceKey =
    'skift_floating_nav_pill_surface_v1';
const String _kPreferredSoundSourceKey = 'skift_preferred_sound_source_v1';
const String _kLyricsRomanizeKey = 'skift_lyrics_romanize_v1';
const String _kLyricsOffsetsKey = 'skift_lyrics_offsets_v1';
const String _kListeningHistoryKey = 'skift_listening_history_v1';
const String _kLikedTracksHistoryKey = 'skift_liked_tracks_v1';
const String _kSavedFxPresetsKey = 'skift_saved_fx_presets_v1';
const String _kActiveAutoEqKey = 'skift_active_autoeq_v1';
const String _kRadioSavedStationsKey = 'skift_radio_saved_stations_v1';
const String _kRadioRecentStationsKey = 'skift_radio_recent_stations_v1';
const String _kRadioCustomStreamsKey = 'skift_radio_custom_streams_v1';
const String _kRecentSearchesKey = 'skift_recent_searches_v1';
const String _kYtmVisitorDataKey = 'skift_ytm_visitor_data_v1';

/// Dedicated exception signaling that an online catalog cannot be reached.
class SkiftOfflineException implements Exception {
  const SkiftOfflineException([
    this.message = 'You appear to be offline. Check your internet connection.',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// Persisted first-time onboarding flag. Defaults to `false` so first-time
/// users see the TYFS-styled introduction screen before entering the shell.
final onboardingCompletedProvider =
    StateNotifierProvider<OnboardingNotifier, bool>((ref) {
  return OnboardingNotifier();
});

class OnboardingNotifier extends StateNotifier<bool> {
  OnboardingNotifier({bool initialValue = false}) : super(initialValue);

  Future<void> complete() async {
    state = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kOnboardingSeenKey, true);
    } catch (_) {
      // Safe fallback for sandboxed preview iframes or tests without storage.
    }
  }

  Future<void> reset() async {
    state = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kOnboardingSeenKey, false);
    } catch (_) {
      // Safe fallback.
    }
  }

  static Future<bool> loadSavedValue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_kOnboardingSeenKey) ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// Metadata for an exclusive feature or UI capability unlocked via an access code.
class ExclusiveFeatureSpec {
  const ExclusiveFeatureSpec({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.codes,
  });

  final String id;
  final String title;
  final String subtitle;
  final String badge;

  /// Normalized uppercase access codes that unlock this feature.
  final List<String> codes;
}

enum ExclusiveCodeStatus {
  redeemed,
  alreadyUnlocked,
  invalid,
}

class ExclusiveCodeRedeemResult {
  const ExclusiveCodeRedeemResult({
    required this.status,
    required this.message,
    this.feature,
  });

  final ExclusiveCodeStatus status;
  final String message;
  final ExclusiveFeatureSpec? feature;
}

const String _kExclusiveUnlocksKey = 'skift_exclusive_unlocks_v1';

/// Registry of exclusive features unlocked by access codes.
/// Currently includes `Replay Intro Tour` for development purposes and can be
/// extended with future exclusive UI / audio capabilities.
const List<ExclusiveFeatureSpec> kExclusiveFeatureCatalog = [
  ExclusiveFeatureSpec(
    id: 'replay_intro_tour',
    title: 'Replay Intro Tour',
    subtitle: 'Re-launch the onboarding introduction tour anytime (Dev tool)',
    badge: 'DEV',
    codes: ['SKIFT-DEV', 'INTRO-DEV'],
  ),
];

/// Persisted exclusive feature unlock state driven by user-entered access codes.
final exclusiveUnlockProvider =
    StateNotifierProvider<ExclusiveUnlockNotifier, Set<String>>((ref) {
  return ExclusiveUnlockNotifier();
});

class ExclusiveUnlockNotifier extends StateNotifier<Set<String>> {
  ExclusiveUnlockNotifier({Set<String>? initialUnlocked})
      : super(initialUnlocked ?? const <String>{}) {
    if (initialUnlocked == null) {
      unawaited(_hydrate());
    }
  }

  static String normalizeCode(String raw) {
    return raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  }

  bool isUnlocked(String featureId) => state.contains(featureId);

  List<ExclusiveFeatureSpec> get unlockedFeatures => kExclusiveFeatureCatalog
      .where((spec) => state.contains(spec.id))
      .toList(growable: false);

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_kExclusiveUnlocksKey);
      if (saved != null && mounted) {
        final validIds = kExclusiveFeatureCatalog.map((e) => e.id).toSet();
        state = saved.where(validIds.contains).toSet();
      }
    } catch (_) {
      // Safe fallback in headless tests without storage.
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kExclusiveUnlocksKey, state.toList());
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<ExclusiveCodeRedeemResult> redeemCode(String rawCode) async {
    final normalized = normalizeCode(rawCode);
    if (normalized.isEmpty) {
      return const ExclusiveCodeRedeemResult(
        status: ExclusiveCodeStatus.invalid,
        message: 'Enter an access code to continue.',
      );
    }

    ExclusiveFeatureSpec? matched;
    for (final spec in kExclusiveFeatureCatalog) {
      if (spec.codes.contains(normalized)) {
        matched = spec;
        break;
      }
    }

    if (matched == null) {
      return const ExclusiveCodeRedeemResult(
        status: ExclusiveCodeStatus.invalid,
        message: 'Invalid access code. Double-check the code and try again.',
      );
    }

    if (state.contains(matched.id)) {
      return ExclusiveCodeRedeemResult(
        status: ExclusiveCodeStatus.alreadyUnlocked,
        message: '${matched.title} is already unlocked on this device.',
        feature: matched,
      );
    }

    state = {...state, matched.id};
    await _persist();
    return ExclusiveCodeRedeemResult(
      status: ExclusiveCodeStatus.redeemed,
      message: 'Unlocked ${matched.title}!',
      feature: matched,
    );
  }

  Future<void> lockFeature(String featureId) async {
    if (!state.contains(featureId)) return;
    final next = {...state}..remove(featureId);
    state = next;
    await _persist();
  }

  Future<void> resetAll() async {
    if (state.isEmpty) return;
    state = const <String>{};
    await _persist();
  }
}

/// Active bottom navigation tab index shared across the shell & top-bar actions:
/// 0 = Home (Speed Dial / Pulse), 1 = Library (Explore), 2 = Live Tuner, 3 = Sound Lab (Deck).
final activeTabProvider = StateProvider<int>((ref) => 0);

/// Sub-tab inside the Library (Explore) screen.
enum LibraryTab {
  liked,
  downloads,
  ytmusic,
  soundcloud,
  device,
  radio,
  playlists,
}

/// Active sub-tab inside [ExploreScreen] so shortcuts (offline view, profile menu,
/// playlists) can jump straight to a specific Library section such as [LibraryTab.device].
final libraryTabProvider = StateProvider<LibraryTab>((ref) => LibraryTab.liked);

/// Monotonic request signal to auto-open a specific [LibraryTab] section
/// inside [ExploreScreen] / [MinxLibraryView], including on first mount or
/// when [libraryTabProvider] already holds that tab.
final libraryOpenRequestProvider =
    StateProvider<({int seq, LibraryTab tab})?>((ref) => null);

/// Theme switcher: TYFS Obsidian (Dark), Gallery Paper (Light), or System.
/// Controlled from Appearance & App Settings (persisted via SharedPreferences).
final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier(ref: ref);
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier({ThemeMode initialValue = ThemeMode.dark, Ref? ref})
      : _ref = ref,
        super(initialValue) {
    _hydrate();
  }

  final Ref? _ref;

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final saved = prefs.getString(_kThemeModeKey);
      if (saved == 'light') {
        state = ThemeMode.light;
      } else if (saved == 'system') {
        state = ThemeMode.system;
      } else if (saved == 'dark') {
        state = ThemeMode.dark;
      }
    } catch (_) {
      // Safe fallback in headless tests / sandboxes.
    }
  }

  Future<void> reloadFromStorage() => _hydrate();

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.system => 'system',
        ThemeMode.dark => 'dark',
      };
      await prefs.setString(_kThemeModeKey, raw);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {
      // Safe fallback.
    }
  }
}

/// Configurable action when double-tapping album artwork in Now Playing.
enum PlayerDoubleTapAction {
  favorite(
    id: 'favorite',
    label: 'Like Track',
    shortLabel: 'Like',
    description: 'Double-tap album cover to toggle Liked status',
  ),
  seek(
    id: 'seek',
    label: 'Seek ±Step',
    shortLabel: 'Seek',
    description:
        'Double-tap left or right side of artwork to jump back/forward',
  ),
  playPause(
    id: 'play_pause',
    label: 'Play / Pause',
    shortLabel: 'Play',
    description: 'Double-tap album cover to toggle playback',
  ),
  off(
    id: 'off',
    label: 'Disabled',
    shortLabel: 'Off',
    description:
        'Ignore double-taps on album artwork to prevent accidental triggers',
  );

  const PlayerDoubleTapAction({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.description,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String description;

  static PlayerDoubleTapAction fromId(String? raw) {
    for (final v in PlayerDoubleTapAction.values) {
      if (v.id == raw) return v;
    }
    return PlayerDoubleTapAction.favorite;
  }
}

/// Horizontal text alignment for synced and plain lyrics in [LyricsStage].
enum LyricsTextAlignment {
  left(
    id: 'left',
    label: 'Left',
    textAlign: TextAlign.left,
    alignment: Alignment.centerLeft,
    crossAxisAlignment: CrossAxisAlignment.start,
  ),
  center(
    id: 'center',
    label: 'Center',
    textAlign: TextAlign.center,
    alignment: Alignment.center,
    crossAxisAlignment: CrossAxisAlignment.center,
  ),
  right(
    id: 'right',
    label: 'Right',
    textAlign: TextAlign.right,
    alignment: Alignment.centerRight,
    crossAxisAlignment: CrossAxisAlignment.end,
  );

  const LyricsTextAlignment({
    required this.id,
    required this.label,
    required this.textAlign,
    required this.alignment,
    required this.crossAxisAlignment,
  });

  final String id;
  final String label;
  final TextAlign textAlign;
  final Alignment alignment;
  final CrossAxisAlignment crossAxisAlignment;

  static LyricsTextAlignment fromId(String? raw) {
    for (final v in LyricsTextAlignment.values) {
      if (v.id == raw) return v;
    }
    return LyricsTextAlignment.left;
  }
}

/// General user preferences managed inside App Settings & Profile Menu.
class AppSettingsState {
  AppSettingsState({
    this.hapticsEnabled = true,
    this.soundsEnabled = false,
    this.bigSettingsCards = false,
    this.reduceMotion = false,
    this.disableSplashAnimation = false,
    this.searchGenreShowcaseEnabled = true,
    this.libraryShowMoodsGenres = true,
    this.offlineMode = false,
    this.carDapMode = false,
    this.videoModeEnabled = true,
    this.playerAdaptiveColor = false,
    this.mixifyAdaptiveColor = false,
    this.horizonAdaptiveColor = true,
    this.lumaAdaptiveColor = true,
    this.cardStackAdaptiveColor = true,
    this.vinylAdaptiveColor = true,
    MusicPlayerAppearance playerAppearance = MusicPlayerAppearance.classic,
    this.appleXPlayerAppearance = MusicPlayerAppearance.classic,
    this.appleXClassicStyle = ClassicPlayerStyle.mixify,
    this.vinylDeckSpinEnabled = true,
    this.vinylDeckFullCover = false,
    this.vinylDeckAtmosphereFx = false,
    this.vinylDeckBackgroundStyle = VinylDeckBackgroundStyle.frostedGlass,
    this.vinylDeckFlashingLyrics = true,
    this.vinylDeckReduceGlow = true,
    this.vinylDeckShowVisualizer = false,
    this.vinylDeckSidebarExpanded = true,
    this.vinylDeckSpeed = VinylDeckSpeed.drift,
    this.vinylTonearmStyle = VinylTonearmStyle.brushedS,
    this.vinylDeckDiscDesign = VinylDiscDesign.obsidianMaster,
    this.vinylDeckCustomMediaPath = '',
    this.vinylDeckCustomMediaKind = VinylCustomMediaKind.none,
    this.vinylDeckCustomMediaName = '',
    this.vinylDeckCustomMediaOpacity = 0.86,
    this.vinylDeckCustomMediaSpins = true,
    this.vinylDeckCustomMediaRevision = 0,
    this.lumaAuraShape = LumaAuraShape.lotus,
    ClassicPlayerStyle classicPlayerStyle = ClassicPlayerStyle.defaultStyle,
    this.lumaAuraPolarity = LumaAuraPolarity.obsidian,
    this.lumaVinylOnly = false,
    this.horizonFlashLyricsStyle = HorizonFlashLyricsStyle.editorial,
    this.horizonCoverTransitionStyle = HorizonCoverTransitionStyle.liquidGlass,
    this.horizonShowCoverStamp = true,
    this.cardStackGlassStyle = CardStackGlassStyle.frosted,
    this.cardStackCoverAnimation = CardStackCoverAnimation.breathe,
    this.cardStackShowPalettePicker = true,
    this.cardStackShowSignalCapsule = true,
    bool minimalColorScheme = true,
    MinimalFeatureColor minimalToggleColor = MinimalFeatureColor.defaultToggle,
    MinimalFeatureColor minimalAudioOutputColor = MinimalFeatureColor.defaultAudioOutput,
    AppColorScheme colorScheme = AppColorScheme.sunsetPeach,
    this.fixedUsbVolGuardEnabled = true,
    this.fixedUsbVolAutoPause = true,
    this.fixedUsbVolLock = false,
    this.fontFamily = AppFontFamily.urbanist,
    this.appleXFontSize = AppleXFontSize.normal,
    AppScreenSize screenSize = AppScreenSize.normal100,
    AppIconFamily iconFamily = AppIconFamily.aether,
    this.guestAvatarUri,
    this.localAvatarPath,
    this.uiStyle = AppUiStyle.classic,
    this.minxM3eVariant = MinxM3eVariant.minimalX,
    this.minxM3eColorScheme = MinxM3eColorScheme.iris,
    this.minxMinimalXExpressiveIcons = false,
    this.classicCleanMode = false,
    NavigationBarStyle navigationBarStyle = NavigationBarStyle.floatingPill,
    ClassicNavBarSurface classicNavBarSurface = ClassicNavBarSurface.liquidGlass,
    ClassicNavBarTone classicNavBarTone = ClassicNavBarTone.gray,
    FloatingNavPillAccent floatingNavPillAccent = FloatingNavPillAccent.theme,
    FloatingNavPillSurface floatingNavPillSurface = FloatingNavPillSurface.clearGlass,
    this.preferredSoundSource = PreferredSoundSource.ytMusic,
    this.gaplessPlayback = true,
    this.crossfadeSeconds = 0,
    this.automixEnabled = false,
    this.automixStyle = AutomixStyle.adaptive,
    this.replayGainMode = ReplayGainMode.off,
    this.replayGainPreampDb = 0.0,
    this.replayGainPreventClipping = true,
    this.cellularDataSaver = false,
    this.autoCacheCovers = true,
    this.miscKeepScreenOn = false,
    this.miscHideStatusBar = false,
    this.miscHideHomeTrackIndicators = false,
    this.miscShowAudioFormatBadges = true,
    this.miscCompactTrackRows = false,
    this.miscAutoPlayNext = true,
    this.miscPauseOnHeadsetDisconnect = true,
    this.miscSaveSearchHistory = true,
    this.miscAutoMatchLyrics = true,
    this.miscIncludeLiveTracks = true,
    this.miscHideDuplicateTracks = false,
    this.miscShareListeningStats = true,
    this.miscShowCrashDiagnostics = false,
    this.miscAutoOpenPlayer = false,
    this.miscOpenOnLyricsTab = false,
    this.miscPauseOnMute = false,
    this.miscAutoShuffleQueue = false,
    this.miscSkipShortTracks = false,
    this.playerShowTotalDuration = false,
    this.classicShowNcsVisualizer = false,
    this.playerDoubleTapAction = PlayerDoubleTapAction.favorite,
    this.playerSwipeArtworkToSkip = true,
    this.miniPlayerSwipeToSkip = true,
    this.miniPlayerShowProgress = true,
    this.seekStepSeconds = 15,
    this.skipPreviousRestartSeconds = 3,
    this.smoothPlayPauseFade = false,
    this.sleepTimerFadeOut = true,
    this.maxVolumePercent = 100,
    this.lyricsFontScale = 1.0,
    this.lyricsAlignment = LyricsTextAlignment.left,
    this.startupTabIndex = 0,
    this.hiddenYtRegions = const <String>{},
    this.hiddenYtKeywords = const <String>[],
  }) : _playerAppearance = playerAppearance,
       _classicPlayerStyle = classicPlayerStyle,
       _minimalColorScheme = minimalColorScheme,
       _minimalToggleColor = minimalToggleColor,
       _minimalAudioOutputColor = minimalAudioOutputColor,
       _colorScheme = colorScheme,
       _screenSize = screenSize,
       _iconFamily = iconFamily,
       _navigationBarStyle = navigationBarStyle,
       _classicNavBarSurface = classicNavBarSurface,
       _classicNavBarTone = classicNavBarTone,
       _floatingNavPillAccent = floatingNavPillAccent,
       _floatingNavPillSurface = floatingNavPillSurface;

  // Keep saved choices intact while AppleX supplies its own appearance.
  // copyWith uses the stored values so switching styles restores them.

  final bool hapticsEnabled;
  final bool soundsEnabled;
  final bool bigSettingsCards;
  final bool reduceMotion;
  final bool disableSplashAnimation;
  final bool searchGenreShowcaseEnabled;
  final bool libraryShowMoodsGenres;
  final bool offlineMode;
  final bool carDapMode;
  final bool videoModeEnabled;
  final bool playerAdaptiveColor;
  final bool mixifyAdaptiveColor;
  final bool horizonAdaptiveColor;
  final bool lumaAdaptiveColor;
  final bool cardStackAdaptiveColor;
  final bool vinylAdaptiveColor;
  final MusicPlayerAppearance _playerAppearance;
  final MusicPlayerAppearance appleXPlayerAppearance;
  final ClassicPlayerStyle appleXClassicStyle;
  MusicPlayerAppearance get playerAppearance =>
      uiStyle.isAppleX ? appleXPlayerAppearance : _playerAppearance;

  /// Resolves whether Adaptive Player Theme is active for [appearance].
  /// Vinyl Deck, Horizon, Luma, and Card Stack enable adaptive cover theming
  /// by default while Classic Default and Classic Mixify default to off.
  bool adaptiveColorFor(MusicPlayerAppearance appearance) =>
      switch (appearance) {
        MusicPlayerAppearance.vinylDeck => vinylAdaptiveColor,
        MusicPlayerAppearance.horizonNoir => horizonAdaptiveColor,
        MusicPlayerAppearance.lumaAura => lumaAdaptiveColor,
        MusicPlayerAppearance.cardStack => cardStackAdaptiveColor,
        MusicPlayerAppearance.classic =>
          classicPlayerStyle == ClassicPlayerStyle.mixify
              ? mixifyAdaptiveColor
              : playerAdaptiveColor,
        _ => playerAdaptiveColor,
      };

  /// Effective Adaptive Player Theme flag for the active [playerAppearance].
  bool get effectivePlayerAdaptiveColor => adaptiveColorFor(playerAppearance);
  final bool vinylDeckSpinEnabled;
  final bool vinylDeckFullCover;
  final bool vinylDeckAtmosphereFx;
  final VinylDeckBackgroundStyle vinylDeckBackgroundStyle;
  bool get vinylDeckLiquidGlassBg => vinylDeckBackgroundStyle.isGlass;
  final bool vinylDeckFlashingLyrics;
  final bool vinylDeckReduceGlow;
  final bool vinylDeckShowVisualizer;
  final bool vinylDeckSidebarExpanded;
  final VinylDeckSpeed vinylDeckSpeed;
  final VinylTonearmStyle vinylTonearmStyle;
  final VinylDiscDesign vinylDeckDiscDesign;
  final String vinylDeckCustomMediaPath;
  final VinylCustomMediaKind vinylDeckCustomMediaKind;
  final String vinylDeckCustomMediaName;
  final double vinylDeckCustomMediaOpacity;
  final bool vinylDeckCustomMediaSpins;
  final int vinylDeckCustomMediaRevision;
  bool get hasVinylDeckCustomMedia =>
      vinylDeckCustomMediaKind != VinylCustomMediaKind.none &&
      vinylDeckCustomMediaPath.trim().isNotEmpty;
  final LumaAuraShape lumaAuraShape;
  final ClassicPlayerStyle _classicPlayerStyle;
  ClassicPlayerStyle get classicPlayerStyle =>
      uiStyle.isAppleX ? appleXClassicStyle : _classicPlayerStyle;
  final LumaAuraPolarity lumaAuraPolarity;
  final bool lumaVinylOnly;
  final HorizonFlashLyricsStyle horizonFlashLyricsStyle;
  final HorizonCoverTransitionStyle horizonCoverTransitionStyle;
  final bool horizonShowCoverStamp;
  final CardStackGlassStyle cardStackGlassStyle;
  final CardStackCoverAnimation cardStackCoverAnimation;
  final bool cardStackShowPalettePicker;
  final bool cardStackShowSignalCapsule;
  final bool _minimalColorScheme;
  bool get minimalColorScheme => uiStyle.isAppleX || _minimalColorScheme;
  final MinimalFeatureColor _minimalToggleColor;
  MinimalFeatureColor get minimalToggleColor =>
      uiStyle.isAppleX ? MinimalFeatureColor.emeraldGreen : _minimalToggleColor;
  final MinimalFeatureColor _minimalAudioOutputColor;
  MinimalFeatureColor get minimalAudioOutputColor =>
      uiStyle.isAppleX ? MinimalFeatureColor.emeraldGreen : _minimalAudioOutputColor;
  final AppColorScheme _colorScheme;
  AppColorScheme get colorScheme =>
      uiStyle.isAppleX ? AppColorScheme.sunsetPeach : _colorScheme;
  final bool fixedUsbVolGuardEnabled;
  final bool fixedUsbVolAutoPause;
  final bool fixedUsbVolLock;
  final AppFontFamily fontFamily;
  final AppleXFontSize appleXFontSize;
  final AppScreenSize _screenSize;
  AppScreenSize get screenSize =>
      uiStyle.isAppleX ? AppScreenSize.normal100 : _screenSize;
  final AppIconFamily _iconFamily;
  AppIconFamily get iconFamily =>
      uiStyle.isAppleX ? AppIconFamily.aether : _iconFamily;
  final String? guestAvatarUri;
  final String? localAvatarPath;

  /// Resolves the active profile avatar URI for either a signed-in [user] or
  /// a guest session, prioritizing a device-local custom picture when set.
  String? effectiveAvatarUrlFor(SkiftUser? user) {
    final local = (localAvatarPath ?? '').trim();
    if (local.isNotEmpty) {
      return SkiftProfileAvatars.localFileUriForPath(local);
    }
    return user != null ? user.avatarUrl : guestAvatarUri;
  }
  final AppUiStyle uiStyle;
  final MinxM3eVariant minxM3eVariant;
  final MinxM3eColorScheme minxM3eColorScheme;
  final bool minxMinimalXExpressiveIcons;
  final bool classicCleanMode;
  final NavigationBarStyle _navigationBarStyle;
  NavigationBarStyle get navigationBarStyle =>
      uiStyle.isAppleX ? NavigationBarStyle.floatingPill : _navigationBarStyle;
  final ClassicNavBarSurface _classicNavBarSurface;
  ClassicNavBarSurface get classicNavBarSurface =>
      uiStyle.isAppleX ? ClassicNavBarSurface.liquidGlass : _classicNavBarSurface;
  final ClassicNavBarTone _classicNavBarTone;
  ClassicNavBarTone get classicNavBarTone =>
      uiStyle.isAppleX ? ClassicNavBarTone.gray : _classicNavBarTone;
  final FloatingNavPillAccent _floatingNavPillAccent;
  FloatingNavPillAccent get floatingNavPillAccent =>
      uiStyle.isAppleX ? FloatingNavPillAccent.theme : _floatingNavPillAccent;
  final FloatingNavPillSurface _floatingNavPillSurface;
  FloatingNavPillSurface get floatingNavPillSurface =>
      uiStyle.isAppleX ? FloatingNavPillSurface.clearGlass : _floatingNavPillSurface;
  final PreferredSoundSource preferredSoundSource;
  final bool gaplessPlayback;
  final int crossfadeSeconds;
  final bool automixEnabled;
  final AutomixStyle automixStyle;
  final ReplayGainMode replayGainMode;
  final double replayGainPreampDb;
  final bool replayGainPreventClipping;
  final bool cellularDataSaver;
  final bool autoCacheCovers;
  final bool miscKeepScreenOn;
  final bool miscHideStatusBar;
  final bool miscHideHomeTrackIndicators;
  final bool miscShowAudioFormatBadges;
  final bool miscCompactTrackRows;
  final bool miscAutoPlayNext;
  final bool miscPauseOnHeadsetDisconnect;
  final bool miscSaveSearchHistory;
  final bool miscAutoMatchLyrics;
  final bool miscIncludeLiveTracks;
  final bool miscHideDuplicateTracks;
  final bool miscShareListeningStats;
  final bool miscShowCrashDiagnostics;
  final bool miscAutoOpenPlayer;
  final bool miscOpenOnLyricsTab;
  final bool miscPauseOnMute;
  final bool miscAutoShuffleQueue;
  final bool miscSkipShortTracks;
  final bool playerShowTotalDuration;
  final bool classicShowNcsVisualizer;
  final PlayerDoubleTapAction playerDoubleTapAction;
  final bool playerSwipeArtworkToSkip;
  final bool miniPlayerSwipeToSkip;
  final bool miniPlayerShowProgress;
  final int seekStepSeconds;
  final int skipPreviousRestartSeconds;
  final bool smoothPlayPauseFade;
  final bool sleepTimerFadeOut;
  final int maxVolumePercent;
  final double lyricsFontScale;
  final LyricsTextAlignment lyricsAlignment;
  final int startupTabIndex;
  final Set<String> hiddenYtRegions;
  final List<String> hiddenYtKeywords;

  int get hiddenYtFilterCount =>
      hiddenYtRegions.length + hiddenYtKeywords.length;

  int get miscEnabledCount => [
        miscKeepScreenOn,
        miscHideStatusBar,
        miscHideHomeTrackIndicators,
        miscShowAudioFormatBadges,
        miscCompactTrackRows,
        miscAutoPlayNext,
        miscPauseOnHeadsetDisconnect,
        miscSaveSearchHistory,
        miscAutoMatchLyrics,
        miscIncludeLiveTracks,
        miscHideDuplicateTracks,
        miscShareListeningStats,
        miscShowCrashDiagnostics,
        miscAutoOpenPlayer,
        miscOpenOnLyricsTab,
        miscPauseOnMute,
        miscAutoShuffleQueue,
        miscSkipShortTracks,
      ].where((v) => v).length;

  AppSettingsState copyWith({
    bool? hapticsEnabled,
    bool? soundsEnabled,
    bool? bigSettingsCards,
    bool? reduceMotion,
    bool? disableSplashAnimation,
    bool? searchGenreShowcaseEnabled,
    bool? libraryShowMoodsGenres,
    bool? offlineMode,
    bool? carDapMode,
    bool? videoModeEnabled,
    bool? playerAdaptiveColor,
    bool? mixifyAdaptiveColor,
    bool? horizonAdaptiveColor,
    bool? lumaAdaptiveColor,
    bool? cardStackAdaptiveColor,
    bool? vinylAdaptiveColor,
    MusicPlayerAppearance? playerAppearance,
    MusicPlayerAppearance? appleXPlayerAppearance,
    ClassicPlayerStyle? appleXClassicStyle,
    bool? vinylDeckSpinEnabled,
    bool? vinylDeckFullCover,
    bool? vinylDeckAtmosphereFx,
    VinylDeckBackgroundStyle? vinylDeckBackgroundStyle,
    bool? vinylDeckFlashingLyrics,
    bool? vinylDeckReduceGlow,
    bool? vinylDeckShowVisualizer,
    bool? vinylDeckSidebarExpanded,
    VinylDeckSpeed? vinylDeckSpeed,
    VinylTonearmStyle? vinylTonearmStyle,
    VinylDiscDesign? vinylDeckDiscDesign,
    String? vinylDeckCustomMediaPath,
    VinylCustomMediaKind? vinylDeckCustomMediaKind,
    String? vinylDeckCustomMediaName,
    double? vinylDeckCustomMediaOpacity,
    bool? vinylDeckCustomMediaSpins,
    int? vinylDeckCustomMediaRevision,
    LumaAuraShape? lumaAuraShape,
    ClassicPlayerStyle? classicPlayerStyle,
    LumaAuraPolarity? lumaAuraPolarity,
    bool? lumaVinylOnly,
    HorizonFlashLyricsStyle? horizonFlashLyricsStyle,
    HorizonCoverTransitionStyle? horizonCoverTransitionStyle,
    bool? horizonShowCoverStamp,
    CardStackGlassStyle? cardStackGlassStyle,
    CardStackCoverAnimation? cardStackCoverAnimation,
    bool? cardStackShowPalettePicker,
    bool? cardStackShowSignalCapsule,
    bool? minimalColorScheme,
    MinimalFeatureColor? minimalToggleColor,
    MinimalFeatureColor? minimalAudioOutputColor,
    AppColorScheme? colorScheme,
    bool? fixedUsbVolGuardEnabled,
    bool? fixedUsbVolAutoPause,
    bool? fixedUsbVolLock,
    AppFontFamily? fontFamily,
    AppleXFontSize? appleXFontSize,
    AppScreenSize? screenSize,
    AppIconFamily? iconFamily,
    String? guestAvatarUri,
    bool clearGuestAvatarUri = false,
    String? localAvatarPath,
    bool clearLocalAvatarPath = false,
    AppUiStyle? uiStyle,
    MinxM3eVariant? minxM3eVariant,
    MinxM3eColorScheme? minxM3eColorScheme,
    bool? minxMinimalXExpressiveIcons,
    bool? classicCleanMode,
    NavigationBarStyle? navigationBarStyle,
    ClassicNavBarSurface? classicNavBarSurface,
    ClassicNavBarTone? classicNavBarTone,
    FloatingNavPillAccent? floatingNavPillAccent,
    FloatingNavPillSurface? floatingNavPillSurface,
    PreferredSoundSource? preferredSoundSource,
    bool? gaplessPlayback,
    int? crossfadeSeconds,
    bool? automixEnabled,
    AutomixStyle? automixStyle,
    ReplayGainMode? replayGainMode,
    double? replayGainPreampDb,
    bool? replayGainPreventClipping,
    bool? cellularDataSaver,
    bool? autoCacheCovers,
    bool? miscKeepScreenOn,
    bool? miscHideStatusBar,
    bool? miscHideHomeTrackIndicators,
    bool? miscShowAudioFormatBadges,
    bool? miscCompactTrackRows,
    bool? miscAutoPlayNext,
    bool? miscPauseOnHeadsetDisconnect,
    bool? miscSaveSearchHistory,
    bool? miscAutoMatchLyrics,
    bool? miscIncludeLiveTracks,
    bool? miscHideDuplicateTracks,
    bool? miscShareListeningStats,
    bool? miscShowCrashDiagnostics,
    bool? miscAutoOpenPlayer,
    bool? miscOpenOnLyricsTab,
    bool? miscPauseOnMute,
    bool? miscAutoShuffleQueue,
    bool? miscSkipShortTracks,
    bool? playerShowTotalDuration,
    bool? classicShowNcsVisualizer,
    PlayerDoubleTapAction? playerDoubleTapAction,
    bool? playerSwipeArtworkToSkip,
    bool? miniPlayerSwipeToSkip,
    bool? miniPlayerShowProgress,
    int? seekStepSeconds,
    int? skipPreviousRestartSeconds,
    bool? smoothPlayPauseFade,
    bool? sleepTimerFadeOut,
    int? maxVolumePercent,
    double? lyricsFontScale,
    LyricsTextAlignment? lyricsAlignment,
    int? startupTabIndex,
    Set<String>? hiddenYtRegions,
    List<String>? hiddenYtKeywords,
  }) {
    return AppSettingsState(
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      soundsEnabled: soundsEnabled ?? this.soundsEnabled,
      bigSettingsCards: bigSettingsCards ?? this.bigSettingsCards,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      disableSplashAnimation:
          disableSplashAnimation ?? this.disableSplashAnimation,
      searchGenreShowcaseEnabled:
          searchGenreShowcaseEnabled ?? this.searchGenreShowcaseEnabled,
      libraryShowMoodsGenres:
          libraryShowMoodsGenres ?? this.libraryShowMoodsGenres,
      offlineMode: offlineMode ?? this.offlineMode,
      carDapMode: carDapMode ?? this.carDapMode,
      videoModeEnabled: videoModeEnabled ?? this.videoModeEnabled,
      playerAdaptiveColor: playerAdaptiveColor ?? this.playerAdaptiveColor,
      mixifyAdaptiveColor: mixifyAdaptiveColor ?? this.mixifyAdaptiveColor,
      horizonAdaptiveColor: horizonAdaptiveColor ?? this.horizonAdaptiveColor,
      lumaAdaptiveColor: lumaAdaptiveColor ?? this.lumaAdaptiveColor,
      cardStackAdaptiveColor:
          cardStackAdaptiveColor ?? this.cardStackAdaptiveColor,
      vinylAdaptiveColor: vinylAdaptiveColor ?? this.vinylAdaptiveColor,
      playerAppearance: playerAppearance ?? _playerAppearance,
      appleXPlayerAppearance: appleXPlayerAppearance ?? this.appleXPlayerAppearance,
      appleXClassicStyle: appleXClassicStyle ?? this.appleXClassicStyle,
      vinylDeckSpinEnabled: vinylDeckSpinEnabled ?? this.vinylDeckSpinEnabled,
      vinylDeckFullCover: vinylDeckFullCover ?? this.vinylDeckFullCover,
      vinylDeckAtmosphereFx:
          vinylDeckAtmosphereFx ?? this.vinylDeckAtmosphereFx,
      vinylDeckBackgroundStyle:
          vinylDeckBackgroundStyle ?? this.vinylDeckBackgroundStyle,
      vinylDeckFlashingLyrics:
          vinylDeckFlashingLyrics ?? this.vinylDeckFlashingLyrics,
      vinylDeckReduceGlow: vinylDeckReduceGlow ?? this.vinylDeckReduceGlow,
      vinylDeckShowVisualizer:
          vinylDeckShowVisualizer ?? this.vinylDeckShowVisualizer,
      vinylDeckSidebarExpanded:
          vinylDeckSidebarExpanded ?? this.vinylDeckSidebarExpanded,
      vinylDeckSpeed: vinylDeckSpeed ?? this.vinylDeckSpeed,
      vinylTonearmStyle: vinylTonearmStyle ?? this.vinylTonearmStyle,
      vinylDeckDiscDesign: vinylDeckDiscDesign ?? this.vinylDeckDiscDesign,
      vinylDeckCustomMediaPath:
          vinylDeckCustomMediaPath ?? this.vinylDeckCustomMediaPath,
      vinylDeckCustomMediaKind:
          vinylDeckCustomMediaKind ?? this.vinylDeckCustomMediaKind,
      vinylDeckCustomMediaName:
          vinylDeckCustomMediaName ?? this.vinylDeckCustomMediaName,
      vinylDeckCustomMediaOpacity:
          vinylDeckCustomMediaOpacity ?? this.vinylDeckCustomMediaOpacity,
      vinylDeckCustomMediaSpins:
          vinylDeckCustomMediaSpins ?? this.vinylDeckCustomMediaSpins,
      vinylDeckCustomMediaRevision:
          vinylDeckCustomMediaRevision ?? this.vinylDeckCustomMediaRevision,
      lumaAuraShape: lumaAuraShape ?? this.lumaAuraShape,
      classicPlayerStyle: classicPlayerStyle ?? _classicPlayerStyle,
      lumaAuraPolarity: lumaAuraPolarity ?? this.lumaAuraPolarity,
      lumaVinylOnly: lumaVinylOnly ?? this.lumaVinylOnly,
      horizonFlashLyricsStyle:
          horizonFlashLyricsStyle ?? this.horizonFlashLyricsStyle,
      horizonCoverTransitionStyle:
          horizonCoverTransitionStyle ?? this.horizonCoverTransitionStyle,
      horizonShowCoverStamp:
          horizonShowCoverStamp ?? this.horizonShowCoverStamp,
      cardStackGlassStyle: cardStackGlassStyle ?? this.cardStackGlassStyle,
      cardStackCoverAnimation:
          cardStackCoverAnimation ?? this.cardStackCoverAnimation,
      cardStackShowPalettePicker:
          cardStackShowPalettePicker ?? this.cardStackShowPalettePicker,
      cardStackShowSignalCapsule:
          cardStackShowSignalCapsule ?? this.cardStackShowSignalCapsule,
      minimalColorScheme: minimalColorScheme ?? _minimalColorScheme,
      minimalToggleColor: minimalToggleColor ?? _minimalToggleColor,
      minimalAudioOutputColor:
          minimalAudioOutputColor ?? _minimalAudioOutputColor,
      colorScheme: colorScheme ?? _colorScheme,
      fixedUsbVolGuardEnabled:
          fixedUsbVolGuardEnabled ?? this.fixedUsbVolGuardEnabled,
      fixedUsbVolAutoPause: fixedUsbVolAutoPause ?? this.fixedUsbVolAutoPause,
      fixedUsbVolLock: fixedUsbVolLock ?? this.fixedUsbVolLock,
      fontFamily: fontFamily ?? this.fontFamily,
      appleXFontSize: appleXFontSize ?? this.appleXFontSize,
      iconFamily: iconFamily ?? _iconFamily,
      guestAvatarUri:
          clearGuestAvatarUri ? null : (guestAvatarUri ?? this.guestAvatarUri),
      localAvatarPath:
          clearLocalAvatarPath ? null : (localAvatarPath ?? this.localAvatarPath),
      screenSize: screenSize ?? _screenSize,
      uiStyle: uiStyle ?? this.uiStyle,
      minxM3eVariant: minxM3eVariant ?? this.minxM3eVariant,
      minxM3eColorScheme: minxM3eColorScheme ?? this.minxM3eColorScheme,
      minxMinimalXExpressiveIcons:
          minxMinimalXExpressiveIcons ?? this.minxMinimalXExpressiveIcons,
      classicCleanMode: classicCleanMode ?? this.classicCleanMode,
      navigationBarStyle: navigationBarStyle ?? _navigationBarStyle,
      classicNavBarSurface: classicNavBarSurface ?? _classicNavBarSurface,
      classicNavBarTone: classicNavBarTone ?? _classicNavBarTone,
      floatingNavPillAccent:
          floatingNavPillAccent ?? _floatingNavPillAccent,
      floatingNavPillSurface:
          floatingNavPillSurface ?? _floatingNavPillSurface,
      preferredSoundSource: preferredSoundSource ?? this.preferredSoundSource,
      gaplessPlayback: gaplessPlayback ?? this.gaplessPlayback,
      crossfadeSeconds: crossfadeSeconds ?? this.crossfadeSeconds,
      automixEnabled: automixEnabled ?? this.automixEnabled,
      automixStyle: automixStyle ?? this.automixStyle,
      replayGainMode: replayGainMode ?? this.replayGainMode,
      replayGainPreampDb: replayGainPreampDb ?? this.replayGainPreampDb,
      replayGainPreventClipping:
          replayGainPreventClipping ?? this.replayGainPreventClipping,
      cellularDataSaver: cellularDataSaver ?? this.cellularDataSaver,
      autoCacheCovers: autoCacheCovers ?? this.autoCacheCovers,
      miscKeepScreenOn: miscKeepScreenOn ?? this.miscKeepScreenOn,
      miscHideStatusBar: miscHideStatusBar ?? this.miscHideStatusBar,
      miscHideHomeTrackIndicators:
          miscHideHomeTrackIndicators ?? this.miscHideHomeTrackIndicators,
      miscShowAudioFormatBadges:
          miscShowAudioFormatBadges ?? this.miscShowAudioFormatBadges,
      miscCompactTrackRows: miscCompactTrackRows ?? this.miscCompactTrackRows,
      miscAutoPlayNext: miscAutoPlayNext ?? this.miscAutoPlayNext,
      miscPauseOnHeadsetDisconnect:
          miscPauseOnHeadsetDisconnect ?? this.miscPauseOnHeadsetDisconnect,
      miscSaveSearchHistory:
          miscSaveSearchHistory ?? this.miscSaveSearchHistory,
      miscAutoMatchLyrics: miscAutoMatchLyrics ?? this.miscAutoMatchLyrics,
      miscIncludeLiveTracks:
          miscIncludeLiveTracks ?? this.miscIncludeLiveTracks,
      miscHideDuplicateTracks:
          miscHideDuplicateTracks ?? this.miscHideDuplicateTracks,
      miscShareListeningStats:
          miscShareListeningStats ?? this.miscShareListeningStats,
      miscShowCrashDiagnostics:
          miscShowCrashDiagnostics ?? this.miscShowCrashDiagnostics,
      miscAutoOpenPlayer: miscAutoOpenPlayer ?? this.miscAutoOpenPlayer,
      miscOpenOnLyricsTab: miscOpenOnLyricsTab ?? this.miscOpenOnLyricsTab,
      miscPauseOnMute: miscPauseOnMute ?? this.miscPauseOnMute,
      miscAutoShuffleQueue: miscAutoShuffleQueue ?? this.miscAutoShuffleQueue,
      miscSkipShortTracks: miscSkipShortTracks ?? this.miscSkipShortTracks,
      playerShowTotalDuration:
          playerShowTotalDuration ?? this.playerShowTotalDuration,
      classicShowNcsVisualizer:
          classicShowNcsVisualizer ?? this.classicShowNcsVisualizer,
      playerDoubleTapAction:
          playerDoubleTapAction ?? this.playerDoubleTapAction,
      playerSwipeArtworkToSkip:
          playerSwipeArtworkToSkip ?? this.playerSwipeArtworkToSkip,
      miniPlayerSwipeToSkip:
          miniPlayerSwipeToSkip ?? this.miniPlayerSwipeToSkip,
      miniPlayerShowProgress:
          miniPlayerShowProgress ?? this.miniPlayerShowProgress,
      seekStepSeconds: seekStepSeconds ?? this.seekStepSeconds,
      skipPreviousRestartSeconds:
          skipPreviousRestartSeconds ?? this.skipPreviousRestartSeconds,
      smoothPlayPauseFade: smoothPlayPauseFade ?? this.smoothPlayPauseFade,
      sleepTimerFadeOut: sleepTimerFadeOut ?? this.sleepTimerFadeOut,
      maxVolumePercent: maxVolumePercent ?? this.maxVolumePercent,
      lyricsFontScale: lyricsFontScale ?? this.lyricsFontScale,
      lyricsAlignment: lyricsAlignment ?? this.lyricsAlignment,
      startupTabIndex: startupTabIndex ?? this.startupTabIndex,
      hiddenYtRegions: hiddenYtRegions != null
          ? Set<String>.unmodifiable(hiddenYtRegions)
          : this.hiddenYtRegions,
      hiddenYtKeywords: hiddenYtKeywords != null
          ? List<String>.unmodifiable(hiddenYtKeywords)
          : this.hiddenYtKeywords,
    );
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettingsState>((ref) {
  return AppSettingsNotifier(ref: ref);
});

/// Coordinates the one-time first-open runtime permission prompt (notifications
/// + local audio/storage) when the app starts on mobile platforms.
final startupPermissionsServiceProvider =
    Provider<AppStartupPermissionsService>((ref) {
  return AppStartupPermissionsService();
});

class AppSettingsNotifier extends StateNotifier<AppSettingsState> {
  AppSettingsNotifier({Ref? ref})
      : _ref = ref,
        super(AppSettingsState()) {
    _hydrate();
  }

  final Ref? _ref;

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      state = state.copyWith(
        hapticsEnabled: prefs.getBool(_kHapticsEnabledKey) ?? true,
        soundsEnabled: prefs.getBool(_kSoundsEnabledKey) ?? false,
        bigSettingsCards: prefs.getBool(_kBigSettingsCardsKey) ?? false,
        reduceMotion: prefs.getBool(_kReduceMotionKey) ?? false,
        disableSplashAnimation:
            prefs.getBool(kDisableSplashAnimationKey) ?? false,
        searchGenreShowcaseEnabled:
            prefs.getBool(_kSearchGenreShowcaseKey) ?? true,
        libraryShowMoodsGenres:
            prefs.getBool(_kLibraryShowMoodsGenresKey) ?? true,
        offlineMode: prefs.getBool(_kOfflineModeKey) ?? false,
        carDapMode: prefs.getBool(_kCarDapModeKey) ?? false,
        videoModeEnabled: prefs.getBool(_kVideoModeEnabledKey) ?? true,
        playerAdaptiveColor: prefs.getBool(_kPlayerAdaptiveColorKey) ?? false,
        mixifyAdaptiveColor: prefs.getBool(_kMixifyAdaptiveColorKey) ?? false,
        horizonAdaptiveColor: prefs.getBool(_kHorizonAdaptiveColorKey) ?? true,
        lumaAdaptiveColor: prefs.getBool(_kLumaAdaptiveColorKey) ?? true,
        cardStackAdaptiveColor:
            prefs.getBool(_kCardStackAdaptiveColorKey) ?? true,
        vinylAdaptiveColor: prefs.getBool(_kVinylAdaptiveColorKey) ?? true,
        playerAppearance: MusicPlayerAppearance.fromId(
          prefs.getString(_kPlayerAppearanceKey),
        ),
        appleXPlayerAppearance: MusicPlayerAppearance.fromId(
          prefs.getString(_kAppleXPlayerKey),
        ),
        appleXClassicStyle: ClassicPlayerStyle.fromId(
          prefs.getString(_kAppleXClassicStyleKey) ?? ClassicPlayerStyle.mixify.id,
        ),
        vinylDeckSpinEnabled: prefs.getBool(_kVinylDeckSpinKey) ?? true,
        vinylDeckFullCover: prefs.getBool(_kVinylDeckFullCoverKey) ?? false,
        vinylDeckAtmosphereFx:
            prefs.getBool(_kVinylDeckAtmosphereFxKey) ?? false,
        vinylDeckBackgroundStyle: prefs.containsKey(
          _kVinylDeckBackgroundStyleKey,
        )
            ? VinylDeckBackgroundStyle.fromId(
                prefs.getString(_kVinylDeckBackgroundStyleKey),
              )
            : ((prefs.getBool(_kVinylDeckLiquidGlassBgKey) ?? false)
                ? VinylDeckBackgroundStyle.clearGlass
                : VinylDeckBackgroundStyle.frostedGlass),
        vinylDeckFlashingLyrics:
            prefs.getBool(_kVinylDeckFlashingLyricsKey) ?? true,
        vinylDeckReduceGlow: prefs.getBool(_kVinylDeckReduceGlowKey) ?? true,
        vinylDeckShowVisualizer:
            prefs.getBool(_kVinylDeckShowVisualizerKey) ?? false,
        vinylDeckSidebarExpanded:
            prefs.getBool(_kVinylDeckSidebarExpandedKey) ?? true,
        vinylDeckSpeed: VinylDeckSpeed.fromId(
          prefs.getString(_kVinylDeckSpeedKey),
        ),
        vinylTonearmStyle: VinylTonearmStyle.fromId(
          prefs.getString(_kVinylTonearmStyleKey),
        ),
        vinylDeckDiscDesign: VinylDiscDesign.fromId(
          prefs.getString(_kVinylDeckDiscDesignKey),
        ),
        vinylDeckCustomMediaPath:
            prefs.getString(_kVinylDeckCustomMediaPathKey) ?? '',
        vinylDeckCustomMediaKind: VinylCustomMediaKind.fromId(
          prefs.getString(_kVinylDeckCustomMediaKindKey),
        ),
        vinylDeckCustomMediaName:
            prefs.getString(_kVinylDeckCustomMediaNameKey) ?? '',
        vinylDeckCustomMediaOpacity:
            (prefs.getDouble(_kVinylDeckCustomMediaOpacityKey) ?? 0.86)
                .clamp(0.35, 1.0),
        vinylDeckCustomMediaSpins:
            prefs.getBool(_kVinylDeckCustomMediaSpinsKey) ?? true,
        lumaAuraShape: LumaAuraShape.fromId(
          prefs.getString(_kLumaAuraShapeKey),
        ),
        classicPlayerStyle: ClassicPlayerStyle.fromId(
          prefs.getString(_kClassicPlayerStyleKey),
        ),
        lumaAuraPolarity: LumaAuraPolarity.fromId(
          prefs.getString(_kLumaAuraPolarityKey),
        ),
        lumaVinylOnly: prefs.getBool(_kLumaVinylOnlyKey) ?? false,
        horizonFlashLyricsStyle: HorizonFlashLyricsStyle.fromId(
          prefs.getString(_kHorizonFlashLyricsStyleKey),
        ),
        horizonCoverTransitionStyle: HorizonCoverTransitionStyle.fromId(
          prefs.getString(_kHorizonCoverTransitionStyleKey),
        ),
        horizonShowCoverStamp:
            prefs.getBool(_kHorizonShowCoverStampKey) ?? true,
        cardStackGlassStyle: CardStackGlassStyle.fromId(
          prefs.getString(_kCardStackGlassStyleKey),
        ),
        cardStackCoverAnimation: CardStackCoverAnimation.fromId(
          prefs.getString(_kCardStackCoverAnimationKey),
        ),
        cardStackShowPalettePicker:
            prefs.getBool(_kCardStackShowPalettePickerKey) ?? true,
        cardStackShowSignalCapsule:
            prefs.getBool(_kCardStackShowSignalCapsuleKey) ?? true,
        minimalColorScheme: prefs.getBool(_kMinimalColorSchemeKey) ?? true,
        minimalToggleColor: MinimalFeatureColor.fromId(
          prefs.getString(_kMinimalToggleColorKey) ?? MinimalFeatureColor.defaultToggle.id,
        ),
        minimalAudioOutputColor: MinimalFeatureColor.fromId(
          prefs.getString(_kMinimalAudioOutputColorKey) ?? MinimalFeatureColor.defaultAudioOutput.id,
        ),
        colorScheme: AppColorScheme.fromId(
          prefs.getString(_kAppColorSchemeKey),
        ),
        fixedUsbVolGuardEnabled: prefs.getBool(_kFixedUsbVolGuardKey) ?? true,
        fixedUsbVolAutoPause: prefs.getBool(_kFixedUsbVolAutoPauseKey) ?? true,
        fixedUsbVolLock: prefs.getBool(_kFixedUsbVolLockKey) ?? false,
        fontFamily: AppFontFamily.fromId(
          prefs.getString(_kAppFontFamilyKey),
        ),
        appleXFontSize: AppleXFontSize.fromPercent(
          prefs.getInt(_kAppleXFontSizeKey),
        ),
        iconFamily: AppIconFamily.fromId(
          prefs.getString(_kAppIconFamilyKey),
        ),
        guestAvatarUri: () {
          final raw = (prefs.getString(_kGuestAvatarUriKey) ?? '').trim();
          return raw.isNotEmpty ? raw : null;
        }(),
        localAvatarPath: () {
          final raw = (prefs.getString(_kLocalAvatarPathKey) ?? '').trim();
          return raw.isNotEmpty ? raw : null;
        }(),
        uiStyle: AppUiStyle.fromId(
          prefs.getString(_kAppUiStyleKey),
        ),
        minxM3eVariant: MinxM3eVariant.fromId(
          prefs.getString(_kMinxM3eVariantKey),
        ),
        minxM3eColorScheme: MinxM3eColorScheme.fromId(
          prefs.getString(_kMinxM3eColorSchemeKey),
        ),
        minxMinimalXExpressiveIcons:
            prefs.getBool(_kMinxMinimalXExpressiveIconsKey) ?? false,
        classicCleanMode: prefs.getBool(_kClassicCleanModeKey) ?? false,
        navigationBarStyle: NavigationBarStyle.fromId(
          prefs.getString(_kNavigationBarStyleKey),
        ),
        screenSize: AppScreenSize.fromId(
          prefs.getString(_kAppScreenSizeKey),
        ),
        classicNavBarSurface: ClassicNavBarSurface.fromId(
          prefs.getString(_kClassicNavBarSurfaceKey),
        ),
        classicNavBarTone: ClassicNavBarTone.fromId(
          prefs.getString(_kClassicNavBarToneKey),
        ),
        floatingNavPillAccent: FloatingNavPillAccent.fromId(
          prefs.getString(_kFloatingNavPillAccentKey),
        ),
        floatingNavPillSurface: FloatingNavPillSurface.fromId(
          prefs.getString(_kFloatingNavPillSurfaceKey),
        ),
        preferredSoundSource: PreferredSoundSource.fromStorageKey(
          prefs.getString(_kPreferredSoundSourceKey),
        ),
        gaplessPlayback: prefs.getBool(_kGaplessPlaybackKey) ?? true,
        crossfadeSeconds:
            (prefs.getInt(_kCrossfadeSecondsKey) ?? 0).clamp(0, 12),
        automixEnabled: prefs.getBool(_kAutomixEnabledKey) ?? false,
        automixStyle: AutomixStyle.parse(prefs.getString(_kAutomixStyleKey)),
        replayGainMode: ReplayGainMode.fromId(
          prefs.getString(_kReplayGainModeKey),
        ),
        replayGainPreampDb:
            (prefs.getDouble(_kReplayGainPreampDbKey) ?? 0.0).clamp(-6.0, 6.0),
        replayGainPreventClipping:
            prefs.getBool(_kReplayGainPreventClippingKey) ?? true,
        cellularDataSaver: prefs.getBool(_kCellularDataSaverKey) ?? false,
        autoCacheCovers: prefs.getBool(_kAutoCacheCoversKey) ?? true,
        miscKeepScreenOn: prefs.getBool(_kMiscKeepScreenOnKey) ?? false,
        miscHideStatusBar: prefs.getBool(_kMiscHideStatusBarKey) ?? false,
        miscHideHomeTrackIndicators:
            prefs.getBool(_kMiscHideHomeTrackIndicatorsKey) ?? false,
        miscShowAudioFormatBadges:
            prefs.getBool(_kMiscShowAudioFormatBadgesKey) ?? true,
        miscCompactTrackRows: prefs.getBool(_kMiscCompactTrackRowsKey) ?? false,
        miscAutoPlayNext: prefs.getBool(_kMiscAutoPlayNextKey) ?? true,
        miscPauseOnHeadsetDisconnect:
            prefs.getBool(_kMiscPauseOnHeadsetDisconnectKey) ?? true,
        miscSaveSearchHistory:
            prefs.getBool(_kMiscSaveSearchHistoryKey) ?? true,
        miscAutoMatchLyrics: prefs.getBool(_kMiscAutoMatchLyricsKey) ?? true,
        miscIncludeLiveTracks:
            prefs.getBool(_kMiscIncludeLiveTracksKey) ?? true,
        miscHideDuplicateTracks:
            prefs.getBool(_kMiscHideDuplicateTracksKey) ?? false,
        miscShareListeningStats:
            prefs.getBool(_kMiscShareListeningStatsKey) ?? true,
        miscShowCrashDiagnostics:
            prefs.getBool(_kMiscShowCrashDiagnosticsKey) ?? false,
        miscAutoOpenPlayer: prefs.getBool(_kMiscAutoOpenPlayerKey) ?? false,
        miscOpenOnLyricsTab: prefs.getBool(_kMiscOpenOnLyricsTabKey) ?? false,
        miscPauseOnMute: prefs.getBool(_kMiscPauseOnMuteKey) ?? false,
        miscAutoShuffleQueue: prefs.getBool(_kMiscAutoShuffleQueueKey) ?? false,
        miscSkipShortTracks: prefs.getBool(_kMiscSkipShortTracksKey) ?? false,
        playerShowTotalDuration:
            prefs.getBool(_kPlayerShowTotalDurationKey) ?? false,
        classicShowNcsVisualizer:
            prefs.getBool(_kClassicShowNcsVisualizerKey) ?? false,
        playerDoubleTapAction: PlayerDoubleTapAction.fromId(
          prefs.getString(_kPlayerDoubleTapActionKey),
        ),
        playerSwipeArtworkToSkip:
            prefs.getBool(_kPlayerSwipeArtworkToSkipKey) ?? true,
        miniPlayerSwipeToSkip:
            prefs.getBool(_kMiniPlayerSwipeToSkipKey) ?? true,
        miniPlayerShowProgress:
            prefs.getBool(_kMiniPlayerShowProgressKey) ?? true,
        seekStepSeconds:
            (prefs.getInt(_kSeekStepSecondsKey) ?? 15).clamp(5, 60),
        skipPreviousRestartSeconds:
            (prefs.getInt(_kSkipPreviousRestartSecondsKey) ?? 3).clamp(0, 30),
        smoothPlayPauseFade: prefs.getBool(_kSmoothPlayPauseFadeKey) ?? false,
        sleepTimerFadeOut: prefs.getBool(_kSleepTimerFadeOutKey) ?? true,
        maxVolumePercent:
            (prefs.getInt(_kMaxVolumePercentKey) ?? 100).clamp(50, 100),
        lyricsFontScale:
            (prefs.getDouble(_kLyricsFontScaleKey) ?? 1.0).clamp(0.8, 1.45),
        lyricsAlignment: LyricsTextAlignment.fromId(
          prefs.getString(_kLyricsAlignmentKey),
        ),
        startupTabIndex: (prefs.getInt(_kStartupTabIndexKey) ?? 0).clamp(0, 3),
        hiddenYtRegions:
            (prefs.getStringList(_kHiddenYtRegionsKey) ?? const <String>[])
                .map((e) => e.trim().toLowerCase())
                .where((e) => e.isNotEmpty)
                .toSet(),
        hiddenYtKeywords:
            (prefs.getStringList(_kHiddenYtKeywordsKey) ?? const <String>[])
                .map((e) => e.trim().toLowerCase())
                .where((e) => e.isNotEmpty)
                .toList(growable: false),
      );
    } catch (_) {
      // Safe fallback in tests.
    }
  }

  Future<void> reloadFromStorage() => _hydrate();

  Future<void> setHapticsEnabled(bool enabled) async {
    state = state.copyWith(hapticsEnabled: enabled);
    await _saveBool(_kHapticsEnabledKey, enabled);
  }

  Future<void> setSoundsEnabled(bool enabled) async {
    state = state.copyWith(soundsEnabled: enabled);
    await _saveBool(_kSoundsEnabledKey, enabled);
  }

  Future<void> setBigSettingsCards(bool enabled) async {
    state = state.copyWith(bigSettingsCards: enabled);
    await _saveBool(_kBigSettingsCardsKey, enabled);
  }

  static Future<bool> loadDisableSplashAnimation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(kDisableSplashAnimationKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setReduceMotion(bool enabled) async {
    state = state.copyWith(reduceMotion: enabled);
    await _saveBool(_kReduceMotionKey, enabled);
  }

  Future<void> setDisableSplashAnimation(bool enabled) async {
    state = state.copyWith(disableSplashAnimation: enabled);
    await _saveBool(kDisableSplashAnimationKey, enabled);
  }

  Future<void> setSearchGenreShowcaseEnabled(bool enabled) async {
    state = state.copyWith(searchGenreShowcaseEnabled: enabled);
    await _saveBool(_kSearchGenreShowcaseKey, enabled);
  }

  Future<void> setLibraryShowMoodsGenres(bool enabled) async {
    state = state.copyWith(libraryShowMoodsGenres: enabled);
    await _saveBool(_kLibraryShowMoodsGenresKey, enabled);
  }

  Future<void> setOfflineMode(bool enabled) async {
    state = state.copyWith(offlineMode: enabled);
    await _saveBool(_kOfflineModeKey, enabled);
  }

  Future<void> setCarDapMode(bool enabled) async {
    state = state.copyWith(carDapMode: enabled);
    if (enabled) {
      try {
        _ref?.read(ncsVisualizerSettingsProvider.notifier).setEnabled(false);
      } catch (_) {}
    }
    await _saveBool(_kCarDapModeKey, enabled);
  }

  Future<void> setVideoModeEnabled(bool enabled) async {
    state = state.copyWith(videoModeEnabled: enabled);
    await _saveBool(_kVideoModeEnabledKey, enabled);
  }

  Future<void> setPlayerAdaptiveColor(
    bool enabled, {
    MusicPlayerAppearance? appearance,
  }) async {
    final target = appearance ?? state.playerAppearance;
    if (target == MusicPlayerAppearance.vinylDeck) {
      state = state.copyWith(vinylAdaptiveColor: enabled);
      await _saveBool(_kVinylAdaptiveColorKey, enabled);
      return;
    }
    if (target == MusicPlayerAppearance.horizonNoir) {
      state = state.copyWith(horizonAdaptiveColor: enabled);
      await _saveBool(_kHorizonAdaptiveColorKey, enabled);
      return;
    }
    if (target == MusicPlayerAppearance.lumaAura) {
      state = state.copyWith(lumaAdaptiveColor: enabled);
      await _saveBool(_kLumaAdaptiveColorKey, enabled);
      return;
    }
    if (target == MusicPlayerAppearance.cardStack) {
      state = state.copyWith(cardStackAdaptiveColor: enabled);
      await _saveBool(_kCardStackAdaptiveColorKey, enabled);
      return;
    }
    if (target == MusicPlayerAppearance.classic &&
        state.classicPlayerStyle == ClassicPlayerStyle.mixify) {
      state = state.copyWith(mixifyAdaptiveColor: enabled);
      await _saveBool(_kMixifyAdaptiveColorKey, enabled);
      return;
    }
    state = state.copyWith(playerAdaptiveColor: enabled);
    await _saveBool(_kPlayerAdaptiveColorKey, enabled);
  }

  Future<void> setPlayerAppearance(MusicPlayerAppearance appearance) async {
    if (state.playerAppearance == appearance) return;
    final appleX = state.uiStyle.isAppleX;
    state = appleX
        ? state.copyWith(appleXPlayerAppearance: appearance)
        : state.copyWith(playerAppearance: appearance);
    if (appearance != MusicPlayerAppearance.classic) {
      try {
        _ref?.read(ncsVisualizerSettingsProvider.notifier).setEnabled(false);
      } catch (_) {}
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        appleX ? _kAppleXPlayerKey : _kPlayerAppearanceKey,
        appearance.id,
      );
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setVinylDeckSpinEnabled(bool enabled) async {
    if (state.vinylDeckSpinEnabled == enabled) return;
    state = state.copyWith(vinylDeckSpinEnabled: enabled);
    await _saveBool(_kVinylDeckSpinKey, enabled);
  }

  Future<void> setVinylDeckFullCover(bool enabled) async {
    if (state.vinylDeckFullCover == enabled) return;
    state = state.copyWith(vinylDeckFullCover: enabled);
    await _saveBool(_kVinylDeckFullCoverKey, enabled);
  }

  Future<void> setVinylDeckAtmosphereFx(bool enabled) async {
    if (state.vinylDeckAtmosphereFx == enabled) return;
    state = state.copyWith(vinylDeckAtmosphereFx: enabled);
    await _saveBool(_kVinylDeckAtmosphereFxKey, enabled);
  }

  Future<void> setVinylDeckBackgroundStyle(
    VinylDeckBackgroundStyle style,
  ) async {
    if (state.vinylDeckBackgroundStyle == style) return;
    state = state.copyWith(vinylDeckBackgroundStyle: style);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kVinylDeckBackgroundStyleKey, style.id);
      await prefs.setBool(_kVinylDeckLiquidGlassBgKey, style.isGlass);
    } catch (_) {}
  }

  Future<void> setVinylDeckLiquidGlassBg(bool enabled) async {
    await setVinylDeckBackgroundStyle(
      enabled
          ? VinylDeckBackgroundStyle.clearGlass
          : VinylDeckBackgroundStyle.darkroom,
    );
  }

  Future<void> setVinylDeckFlashingLyrics(bool enabled) async {
    if (state.vinylDeckFlashingLyrics == enabled) return;
    state = state.copyWith(vinylDeckFlashingLyrics: enabled);
    await _saveBool(_kVinylDeckFlashingLyricsKey, enabled);
  }

  Future<void> setVinylDeckReduceGlow(bool enabled) async {
    if (state.vinylDeckReduceGlow == enabled) return;
    state = state.copyWith(vinylDeckReduceGlow: enabled);
    await _saveBool(_kVinylDeckReduceGlowKey, enabled);
  }

  Future<void> setVinylDeckShowVisualizer(bool enabled) async {
    if (state.vinylDeckShowVisualizer == enabled) return;
    state = state.copyWith(vinylDeckShowVisualizer: enabled);
    await _saveBool(_kVinylDeckShowVisualizerKey, enabled);
  }

  Future<void> setVinylDeckSidebarExpanded(bool enabled) async {
    if (state.vinylDeckSidebarExpanded == enabled) return;
    state = state.copyWith(vinylDeckSidebarExpanded: enabled);
    await _saveBool(_kVinylDeckSidebarExpandedKey, enabled);
  }

  Future<void> setVinylDeckSpeed(VinylDeckSpeed speed) async {
    if (state.vinylDeckSpeed == speed) return;
    state = state.copyWith(vinylDeckSpeed: speed);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kVinylDeckSpeedKey, speed.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setVinylTonearmStyle(VinylTonearmStyle style) async {
    if (state.vinylTonearmStyle == style) return;
    state = state.copyWith(vinylTonearmStyle: style);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kVinylTonearmStyleKey, style.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setVinylDeckDiscDesign(VinylDiscDesign design) async {
    final needsDisableFullCover = state.vinylDeckFullCover;
    if (state.vinylDeckDiscDesign == design && !needsDisableFullCover) return;
    state = state.copyWith(
      vinylDeckDiscDesign: design,
      vinylDeckFullCover: false,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kVinylDeckDiscDesignKey, design.id);
      if (needsDisableFullCover) {
        await prefs.setBool(_kVinylDeckFullCoverKey, false);
      }
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setVinylDeckCustomMedia({
    required String path,
    required VinylCustomMediaKind kind,
    required String name,
  }) async {
    final cleanPath = path.trim();
    if (cleanPath.isEmpty || kind == VinylCustomMediaKind.none) {
      await clearVinylDeckCustomMedia();
      return;
    }
    final cleanName = name.trim().isEmpty ? kind.label : name.trim();
    final needsDisableFullCover = state.vinylDeckFullCover;
    state = state.copyWith(
      vinylDeckCustomMediaPath: cleanPath,
      vinylDeckCustomMediaKind: kind,
      vinylDeckCustomMediaName: cleanName,
      vinylDeckCustomMediaRevision: state.vinylDeckCustomMediaRevision + 1,
      vinylDeckFullCover: false,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kVinylDeckCustomMediaPathKey, cleanPath);
      await prefs.setString(_kVinylDeckCustomMediaKindKey, kind.id);
      await prefs.setString(_kVinylDeckCustomMediaNameKey, cleanName);
      if (needsDisableFullCover) {
        await prefs.setBool(_kVinylDeckFullCoverKey, false);
      }
    } catch (_) {}
  }

  Future<bool> pickVinylDeckCustomMedia({
    bool allowImages = true,
    bool allowVideos = true,
  }) async {
    final picked = await VinylOuterMediaStorage.pickAndStore(
      allowImages: allowImages,
      allowVideos: allowVideos,
    );
    if (picked == null) return false;
    await setVinylDeckCustomMedia(
      path: picked.path,
      kind: picked.kind,
      name: picked.displayName,
    );
    return true;
  }

  Future<void> clearVinylDeckCustomMedia() async {
    final oldPath = state.vinylDeckCustomMediaPath;
    if (!state.hasVinylDeckCustomMedia && oldPath.isEmpty) return;
    state = state.copyWith(
      vinylDeckCustomMediaPath: '',
      vinylDeckCustomMediaKind: VinylCustomMediaKind.none,
      vinylDeckCustomMediaName: '',
      vinylDeckCustomMediaRevision: state.vinylDeckCustomMediaRevision + 1,
    );
    unawaited(VinylOuterMediaStorage.deleteStoredMedia(oldPath));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kVinylDeckCustomMediaPathKey);
      await prefs.setString(
        _kVinylDeckCustomMediaKindKey,
        VinylCustomMediaKind.none.id,
      );
      await prefs.remove(_kVinylDeckCustomMediaNameKey);
    } catch (_) {}
  }

  Future<void> setVinylDeckCustomMediaOpacity(double opacity) async {
    final clamped = opacity.clamp(0.35, 1.0);
    if ((state.vinylDeckCustomMediaOpacity - clamped).abs() < 0.005) return;
    state = state.copyWith(vinylDeckCustomMediaOpacity: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_kVinylDeckCustomMediaOpacityKey, clamped);
    } catch (_) {}
  }

  Future<void> setVinylDeckCustomMediaSpins(bool spins) async {
    if (state.vinylDeckCustomMediaSpins == spins) return;
    state = state.copyWith(vinylDeckCustomMediaSpins: spins);
    await _saveBool(_kVinylDeckCustomMediaSpinsKey, spins);
  }

  Future<void> setCardStackGlassStyle(CardStackGlassStyle style) async {
    if (state.cardStackGlassStyle == style) return;
    state = state.copyWith(cardStackGlassStyle: style);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCardStackGlassStyleKey, style.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setCardStackCoverAnimation(
    CardStackCoverAnimation animation,
  ) async {
    if (state.cardStackCoverAnimation == animation) return;
    state = state.copyWith(cardStackCoverAnimation: animation);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCardStackCoverAnimationKey, animation.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setCardStackShowPalettePicker(bool enabled) async {
    if (state.cardStackShowPalettePicker == enabled) return;
    state = state.copyWith(cardStackShowPalettePicker: enabled);
    await _saveBool(_kCardStackShowPalettePickerKey, enabled);
  }

  Future<void> setCardStackShowSignalCapsule(bool enabled) async {
    if (state.cardStackShowSignalCapsule == enabled) return;
    state = state.copyWith(cardStackShowSignalCapsule: enabled);
    await _saveBool(_kCardStackShowSignalCapsuleKey, enabled);
  }

  Future<void> setLumaAuraShape(LumaAuraShape shape) async {
    if (state.lumaAuraShape == shape) return;
    state = state.copyWith(lumaAuraShape: shape);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLumaAuraShapeKey, shape.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setLumaAuraPolarity(LumaAuraPolarity polarity) async {
    if (state.lumaAuraPolarity == polarity) return;
    state = state.copyWith(lumaAuraPolarity: polarity);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLumaAuraPolarityKey, polarity.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setClassicPlayerStyle(ClassicPlayerStyle style) async {
    if (state.classicPlayerStyle == style) return;
    final appleX = state.uiStyle.isAppleX;
    state = appleX
        ? state.copyWith(appleXClassicStyle: style)
        : state.copyWith(classicPlayerStyle: style);
    if (style != ClassicPlayerStyle.defaultStyle) {
      try {
        _ref?.read(ncsVisualizerSettingsProvider.notifier).setEnabled(false);
      } catch (_) {}
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        appleX ? _kAppleXClassicStyleKey : _kClassicPlayerStyleKey,
        style.id,
      );
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setLumaVinylOnly(bool enabled) async {
    if (state.lumaVinylOnly == enabled) return;
    state = state.copyWith(lumaVinylOnly: enabled);
    await _saveBool(_kLumaVinylOnlyKey, enabled);
  }

  Future<void> setHorizonFlashLyricsStyle(
    HorizonFlashLyricsStyle style,
  ) async {
    if (state.horizonFlashLyricsStyle == style) return;
    state = state.copyWith(horizonFlashLyricsStyle: style);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kHorizonFlashLyricsStyleKey, style.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setHorizonCoverTransitionStyle(
    HorizonCoverTransitionStyle style,
  ) async {
    if (state.horizonCoverTransitionStyle == style) return;
    state = state.copyWith(horizonCoverTransitionStyle: style);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kHorizonCoverTransitionStyleKey, style.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setHorizonShowCoverStamp(bool visible) async {
    if (state.horizonShowCoverStamp == visible) return;
    state = state.copyWith(horizonShowCoverStamp: visible);
    await _saveBool(_kHorizonShowCoverStampKey, visible);
  }

  Future<void> setMinimalColorScheme(bool enabled) async {
    if (state.uiStyle.isAppleX) return;
    state = state.copyWith(minimalColorScheme: enabled);
    await _saveBool(_kMinimalColorSchemeKey, enabled);
  }

  Future<void> setMinimalToggleColor(MinimalFeatureColor color) async {
    if (state.uiStyle.isAppleX) return;
    if (state.minimalToggleColor == color) return;
    state = state.copyWith(minimalToggleColor: color);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kMinimalToggleColorKey, color.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setMinimalAudioOutputColor(MinimalFeatureColor color) async {
    if (state.uiStyle.isAppleX) return;
    if (state.minimalAudioOutputColor == color) return;
    state = state.copyWith(minimalAudioOutputColor: color);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kMinimalAudioOutputColorKey, color.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setColorScheme(AppColorScheme scheme) async {
    if (state.uiStyle.isAppleX) return;
    final disableMinimal = state.minimalColorScheme;
    if (state.colorScheme == scheme && !disableMinimal) return;
    state = state.copyWith(
      colorScheme: scheme,
      minimalColorScheme: false,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAppColorSchemeKey, scheme.id);
      if (disableMinimal) {
        await prefs.setBool(_kMinimalColorSchemeKey, false);
      }
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setFixedUsbVolGuardEnabled(bool enabled) async {
    state = state.copyWith(fixedUsbVolGuardEnabled: enabled);
    await _saveBool(_kFixedUsbVolGuardKey, enabled);
  }

  Future<void> setFixedUsbVolAutoPause(bool enabled) async {
    state = state.copyWith(fixedUsbVolAutoPause: enabled);
    await _saveBool(_kFixedUsbVolAutoPauseKey, enabled);
  }

  Future<void> setFixedUsbVolLock(bool enabled) async {
    state = state.copyWith(fixedUsbVolLock: enabled);
    await _saveBool(_kFixedUsbVolLockKey, enabled);
  }

  Future<void> setFontFamily(AppFontFamily fontFamily) async {
    if (state.fontFamily == fontFamily) return;
    state = state.copyWith(fontFamily: fontFamily);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAppFontFamilyKey, fontFamily.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setAppleXFontSize(AppleXFontSize size) async {
    if (state.appleXFontSize == size) return;
    state = state.copyWith(appleXFontSize: size);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kAppleXFontSizeKey, size.percent);
    } catch (_) {}
  }

  Future<void> setNavigationBarStyle(NavigationBarStyle style) async {
    if (state.uiStyle.isAppleX) return;
    if (state.navigationBarStyle == style) return;
    state = state.copyWith(navigationBarStyle: style);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kNavigationBarStyleKey, style.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setScreenSize(AppScreenSize size) async {
    if (state.uiStyle.isAppleX) return;
    if (state.screenSize == size) return;
    state = state.copyWith(screenSize: size);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAppScreenSizeKey, size.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setClassicNavBarSurface(ClassicNavBarSurface surface) async {
    if (state.uiStyle.isAppleX) return;
    if (state.classicNavBarSurface == surface) return;
    state = state.copyWith(classicNavBarSurface: surface);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kClassicNavBarSurfaceKey, surface.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setClassicNavBarTone(ClassicNavBarTone tone) async {
    if (state.uiStyle.isAppleX) return;
    if (state.classicNavBarTone == tone) return;
    state = state.copyWith(classicNavBarTone: tone);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kClassicNavBarToneKey, tone.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setFloatingNavPillAccent(FloatingNavPillAccent accent) async {
    if (state.uiStyle.isAppleX) return;
    if (state.floatingNavPillAccent == accent) return;
    state = state.copyWith(floatingNavPillAccent: accent);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kFloatingNavPillAccentKey, accent.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setFloatingNavPillSurface(FloatingNavPillSurface surface) async {
    if (state.uiStyle.isAppleX) return;
    if (state.floatingNavPillSurface == surface) return;
    state = state.copyWith(floatingNavPillSurface: surface);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kFloatingNavPillSurfaceKey, surface.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setUiStyle(AppUiStyle style) async {
    final changed = state.uiStyle != style;
    if (changed) state = state.copyWith(uiStyle: style);
    try {
      final prefs = await SharedPreferences.getInstance();
      // A first-time choice of Classic matches the in-memory default.
      if (!changed && prefs.containsKey(_kAppUiStyleKey)) return;
      await prefs.setString(_kAppUiStyleKey, style.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setMinxM3eVariant(MinxM3eVariant variant) async {
    if (state.minxM3eVariant == variant) return;
    state = state.copyWith(minxM3eVariant: variant);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kMinxM3eVariantKey, variant.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setMinxM3eColorScheme(MinxM3eColorScheme scheme) async {
    if (state.minxM3eColorScheme == scheme) return;
    state = state.copyWith(minxM3eColorScheme: scheme);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kMinxM3eColorSchemeKey, scheme.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setMinxMinimalXExpressiveIcons(bool enabled) async {
    if (state.minxMinimalXExpressiveIcons == enabled) return;
    state = state.copyWith(minxMinimalXExpressiveIcons: enabled);
    await _saveBool(_kMinxMinimalXExpressiveIconsKey, enabled);
  }

  Future<void> setClassicCleanMode(bool enabled) async {
    if (state.classicCleanMode == enabled) return;
    state = state.copyWith(classicCleanMode: enabled);
    await _saveBool(_kClassicCleanModeKey, enabled);
  }

  Future<void> setIconFamily(AppIconFamily iconFamily) async {
    if (state.uiStyle.isAppleX) return;
    if (state.iconFamily == iconFamily) return;
    state = state.copyWith(iconFamily: iconFamily);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAppIconFamilyKey, iconFamily.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<bool> setLocalAvatarPath(String? filePath) async {
    final cleaned = (filePath ?? '').trim();
    final nextValue = cleaned.isEmpty ? null : cleaned;
    final previous = state.localAvatarPath;
    if (previous == nextValue) return true;
    state = state.copyWith(
      localAvatarPath: nextValue,
      clearLocalAvatarPath: nextValue == null,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      if (nextValue == null) {
        await prefs.remove(_kLocalAvatarPathKey);
      } else {
        await prefs.setString(_kLocalAvatarPathKey, nextValue);
      }
      if (previous != null && previous != nextValue) {
        unawaited(LocalProfileAvatarStorage.deleteManagedFile(previous));
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<bool> setGuestAvatarUri(String? avatarUri) async {
    final cleaned = (avatarUri ?? '').trim();
    final nextValue = cleaned.isEmpty ? null : cleaned;
    if (state.guestAvatarUri == nextValue) return true;
    state = state.copyWith(
      guestAvatarUri: nextValue,
      clearGuestAvatarUri: nextValue == null,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      if (nextValue == null) {
        await prefs.remove(_kGuestAvatarUriKey);
      } else {
        await prefs.setString(_kGuestAvatarUriKey, nextValue);
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<void> setPreferredSoundSource(PreferredSoundSource source) async {
    if (state.preferredSoundSource == source) return;
    state = state.copyWith(preferredSoundSource: source);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kPreferredSoundSourceKey, source.storageKey);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setGaplessPlayback(bool enabled) async {
    state = state.copyWith(gaplessPlayback: enabled);
    await _saveBool(_kGaplessPlaybackKey, enabled);
  }

  Future<void> setCrossfadeSeconds(int seconds) async {
    final clamped = seconds.clamp(0, 12);
    if (state.crossfadeSeconds == clamped) return;
    state = state.copyWith(crossfadeSeconds: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kCrossfadeSecondsKey, clamped);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setAutomixEnabled(bool enabled) async {
    if (state.automixEnabled == enabled) return;
    state = state.copyWith(automixEnabled: enabled);
    await _saveBool(_kAutomixEnabledKey, enabled);
  }

  Future<void> setAutomixStyle(AutomixStyle style) async {
    if (state.automixStyle == style) return;
    state = state.copyWith(automixStyle: style);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAutomixStyleKey, style.name);
    } catch (_) {}
  }

  Future<void> setReplayGainMode(ReplayGainMode mode) async {
    if (state.replayGainMode == mode) return;
    state = state.copyWith(replayGainMode: mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kReplayGainModeKey, mode.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setReplayGainPreampDb(double db) async {
    final clamped = (db.clamp(-6.0, 6.0) * 2.0).round() / 2.0;
    if ((state.replayGainPreampDb - clamped).abs() < 0.05) return;
    state = state.copyWith(replayGainPreampDb: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_kReplayGainPreampDbKey, clamped);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setReplayGainPreventClipping(bool enabled) async {
    if (state.replayGainPreventClipping == enabled) return;
    state = state.copyWith(replayGainPreventClipping: enabled);
    await _saveBool(_kReplayGainPreventClippingKey, enabled);
  }

  Future<void> setCellularDataSaver(bool enabled) async {
    state = state.copyWith(cellularDataSaver: enabled);
    await _saveBool(_kCellularDataSaverKey, enabled);
  }

  Future<void> setAutoCacheCovers(bool enabled) async {
    state = state.copyWith(autoCacheCovers: enabled);
    await _saveBool(_kAutoCacheCoversKey, enabled);
  }

  static const String _kHiddenYtRegionsKey = 'skift_hidden_yt_regions_v1';
  static const String _kHiddenYtKeywordsKey = 'skift_hidden_yt_keywords_v1';

  Future<void> toggleHiddenYtRegion(String regionId) async {
    final id = regionId.trim().toLowerCase();
    if (id.isEmpty) return;
    final next = Set<String>.from(state.hiddenYtRegions);
    if (!next.add(id)) {
      next.remove(id);
    }
    state = state.copyWith(hiddenYtRegions: next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kHiddenYtRegionsKey, next.toList()..sort());
    } catch (_) {}
  }

  Future<void> addHiddenYtKeyword(String rawKeyword) async {
    final kw = rawKeyword.trim().toLowerCase();
    if (kw.isEmpty || state.hiddenYtKeywords.contains(kw)) return;
    final next = <String>[...state.hiddenYtKeywords, kw];
    state = state.copyWith(hiddenYtKeywords: next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kHiddenYtKeywordsKey, next);
    } catch (_) {}
  }

  Future<void> removeHiddenYtKeyword(String rawKeyword) async {
    final kw = rawKeyword.trim().toLowerCase();
    final next =
        state.hiddenYtKeywords.where((e) => e != kw).toList(growable: false);
    if (next.length == state.hiddenYtKeywords.length) return;
    state = state.copyWith(hiddenYtKeywords: next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kHiddenYtKeywordsKey, next);
    } catch (_) {}
  }

  Future<void> clearHiddenYtFilters() async {
    state = state.copyWith(
      hiddenYtRegions: const <String>{},
      hiddenYtKeywords: const <String>[],
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kHiddenYtRegionsKey);
      await prefs.remove(_kHiddenYtKeywordsKey);
    } catch (_) {}
  }

  Future<void> setMiscKeepScreenOn(bool enabled) async {
    state = state.copyWith(miscKeepScreenOn: enabled);
    await _saveBool(_kMiscKeepScreenOnKey, enabled);
  }

  Future<void> setMiscHideStatusBar(bool enabled) async {
    state = state.copyWith(miscHideStatusBar: enabled);
    await _saveBool(_kMiscHideStatusBarKey, enabled);
  }

  Future<void> setMiscHideHomeTrackIndicators(bool enabled) async {
    state = state.copyWith(miscHideHomeTrackIndicators: enabled);
    await _saveBool(_kMiscHideHomeTrackIndicatorsKey, enabled);
  }

  Future<void> setMiscShowAudioFormatBadges(bool enabled) async {
    state = state.copyWith(miscShowAudioFormatBadges: enabled);
    await _saveBool(_kMiscShowAudioFormatBadgesKey, enabled);
  }

  Future<void> setMiscCompactTrackRows(bool enabled) async {
    state = state.copyWith(miscCompactTrackRows: enabled);
    await _saveBool(_kMiscCompactTrackRowsKey, enabled);
  }

  Future<void> setMiscAutoPlayNext(bool enabled) async {
    state = state.copyWith(miscAutoPlayNext: enabled);
    await _saveBool(_kMiscAutoPlayNextKey, enabled);
  }

  Future<void> setMiscPauseOnHeadsetDisconnect(bool enabled) async {
    state = state.copyWith(miscPauseOnHeadsetDisconnect: enabled);
    await _saveBool(_kMiscPauseOnHeadsetDisconnectKey, enabled);
  }

  Future<void> setMiscSaveSearchHistory(bool enabled) async {
    state = state.copyWith(miscSaveSearchHistory: enabled);
    await _saveBool(_kMiscSaveSearchHistoryKey, enabled);
  }

  Future<void> setMiscAutoMatchLyrics(bool enabled) async {
    state = state.copyWith(miscAutoMatchLyrics: enabled);
    await _saveBool(_kMiscAutoMatchLyricsKey, enabled);
  }

  Future<void> setMiscIncludeLiveTracks(bool enabled) async {
    state = state.copyWith(miscIncludeLiveTracks: enabled);
    await _saveBool(_kMiscIncludeLiveTracksKey, enabled);
  }

  Future<void> setMiscHideDuplicateTracks(bool enabled) async {
    state = state.copyWith(miscHideDuplicateTracks: enabled);
    await _saveBool(_kMiscHideDuplicateTracksKey, enabled);
  }

  Future<void> setMiscShareListeningStats(bool enabled) async {
    state = state.copyWith(miscShareListeningStats: enabled);
    await _saveBool(_kMiscShareListeningStatsKey, enabled);
  }

  Future<void> setMiscShowCrashDiagnostics(bool enabled) async {
    state = state.copyWith(miscShowCrashDiagnostics: enabled);
    await _saveBool(_kMiscShowCrashDiagnosticsKey, enabled);
  }

  Future<void> setMiscAutoOpenPlayer(bool enabled) async {
    state = state.copyWith(miscAutoOpenPlayer: enabled);
    await _saveBool(_kMiscAutoOpenPlayerKey, enabled);
  }

  Future<void> setMiscOpenOnLyricsTab(bool enabled) async {
    state = state.copyWith(miscOpenOnLyricsTab: enabled);
    await _saveBool(_kMiscOpenOnLyricsTabKey, enabled);
  }

  Future<void> setMiscPauseOnMute(bool enabled) async {
    state = state.copyWith(miscPauseOnMute: enabled);
    await _saveBool(_kMiscPauseOnMuteKey, enabled);
  }

  Future<void> setMiscAutoShuffleQueue(bool enabled) async {
    state = state.copyWith(miscAutoShuffleQueue: enabled);
    await _saveBool(_kMiscAutoShuffleQueueKey, enabled);
  }

  Future<void> setMiscSkipShortTracks(bool enabled) async {
    state = state.copyWith(miscSkipShortTracks: enabled);
    await _saveBool(_kMiscSkipShortTracksKey, enabled);
  }

  Future<void> setPlayerShowTotalDuration(bool enabled) async {
    state = state.copyWith(playerShowTotalDuration: enabled);
    await _saveBool(_kPlayerShowTotalDurationKey, enabled);
  }

  Future<void> togglePlayerShowTotalDuration() =>
      setPlayerShowTotalDuration(!state.playerShowTotalDuration);

  Future<void> setClassicShowNcsVisualizer(bool enabled) async {
    state = state.copyWith(classicShowNcsVisualizer: enabled);
    if (!enabled) {
      try {
        _ref?.read(ncsVisualizerSettingsProvider.notifier).setEnabled(false);
      } catch (_) {}
    }
    await _saveBool(_kClassicShowNcsVisualizerKey, enabled);
  }

  Future<void> setPlayerDoubleTapAction(PlayerDoubleTapAction action) async {
    state = state.copyWith(playerDoubleTapAction: action);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kPlayerDoubleTapActionKey, action.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setPlayerSwipeArtworkToSkip(bool enabled) async {
    state = state.copyWith(playerSwipeArtworkToSkip: enabled);
    await _saveBool(_kPlayerSwipeArtworkToSkipKey, enabled);
  }

  Future<void> setMiniPlayerSwipeToSkip(bool enabled) async {
    state = state.copyWith(miniPlayerSwipeToSkip: enabled);
    await _saveBool(_kMiniPlayerSwipeToSkipKey, enabled);
  }

  Future<void> setMiniPlayerShowProgress(bool enabled) async {
    state = state.copyWith(miniPlayerShowProgress: enabled);
    await _saveBool(_kMiniPlayerShowProgressKey, enabled);
  }

  Future<void> setSeekStepSeconds(int seconds) async {
    final clamped = seconds.clamp(5, 60);
    state = state.copyWith(seekStepSeconds: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kSeekStepSecondsKey, clamped);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setSkipPreviousRestartSeconds(int seconds) async {
    final clamped = seconds.clamp(0, 30);
    state = state.copyWith(skipPreviousRestartSeconds: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kSkipPreviousRestartSecondsKey, clamped);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setSmoothPlayPauseFade(bool enabled) async {
    state = state.copyWith(smoothPlayPauseFade: enabled);
    await _saveBool(_kSmoothPlayPauseFadeKey, enabled);
  }

  Future<void> setSleepTimerFadeOut(bool enabled) async {
    state = state.copyWith(sleepTimerFadeOut: enabled);
    await _saveBool(_kSleepTimerFadeOutKey, enabled);
  }

  Future<void> setMaxVolumePercent(int percent) async {
    final clamped = percent.clamp(50, 100);
    state = state.copyWith(maxVolumePercent: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kMaxVolumePercentKey, clamped);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
    final ref = _ref;
    if (ref != null) {
      unawaited(
        ref.read(audioControllerProvider.notifier).refreshEffectiveVolume(),
      );
    }
  }

  Future<void> setLyricsFontScale(double scale) async {
    final clamped = ((scale.clamp(0.8, 1.45)) * 100).round() / 100.0;
    state = state.copyWith(lyricsFontScale: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_kLyricsFontScaleKey, clamped);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setLyricsAlignment(LyricsTextAlignment alignment) async {
    state = state.copyWith(lyricsAlignment: alignment);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLyricsAlignmentKey, alignment.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> setStartupTabIndex(int tabIndex) async {
    final clamped = tabIndex.clamp(0, 3);
    state = state.copyWith(startupTabIndex: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kStartupTabIndexKey, clamped);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  /// Resets playback, player, gesture, lyrics, and miscellaneous preferences
  /// back to factory defaults while keeping account/library data intact.
  Future<void> resetPreferencesToDefaults() async {
    await _ref?.read(musicStyleProvider.notifier).save(const MusicStyle());
    state = AppSettingsState(
      hiddenYtRegions: state.hiddenYtRegions,
      hiddenYtKeywords: state.hiddenYtKeywords,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      const keysToClear = <String>[
        _kHapticsEnabledKey,
        _kSoundsEnabledKey,
        _kBigSettingsCardsKey,
        _kReduceMotionKey,
        kDisableSplashAnimationKey,
        _kSearchGenreShowcaseKey,
        _kLibraryShowMoodsGenresKey,
        _kCarDapModeKey,
        _kVideoModeEnabledKey,
        _kGaplessPlaybackKey,
        _kCrossfadeSecondsKey,
        _kAutomixEnabledKey,
        _kAutomixStyleKey,
        _kReplayGainModeKey,
        _kReplayGainPreampDbKey,
        _kReplayGainPreventClippingKey,
        _kCellularDataSaverKey,
        _kAutoCacheCoversKey,
        _kMiscKeepScreenOnKey,
        _kMiscHideStatusBarKey,
        _kMiscHideHomeTrackIndicatorsKey,
        _kMiscShowAudioFormatBadgesKey,
        _kMiscCompactTrackRowsKey,
        _kMiscAutoPlayNextKey,
        _kMiscPauseOnHeadsetDisconnectKey,
        _kMiscSaveSearchHistoryKey,
        _kMiscAutoMatchLyricsKey,
        _kMiscIncludeLiveTracksKey,
        _kMiscHideDuplicateTracksKey,
        _kMiscShareListeningStatsKey,
        _kMiscShowCrashDiagnosticsKey,
        _kMiscAutoOpenPlayerKey,
        _kMiscOpenOnLyricsTabKey,
        _kMiscPauseOnMuteKey,
        _kMiscAutoShuffleQueueKey,
        _kMiscSkipShortTracksKey,
        _kPlayerShowTotalDurationKey,
        _kClassicShowNcsVisualizerKey,
        _kPlayerDoubleTapActionKey,
        _kPlayerSwipeArtworkToSkipKey,
        _kMiniPlayerSwipeToSkipKey,
        _kMiniPlayerShowProgressKey,
        _kSeekStepSecondsKey,
        _kSkipPreviousRestartSecondsKey,
        _kSmoothPlayPauseFadeKey,
        _kSleepTimerFadeOutKey,
        _kMaxVolumePercentKey,
        _kLyricsFontScaleKey,
        _kLyricsAlignmentKey,
        _kStartupTabIndexKey,
        _kAppScreenSizeKey,
        _kAppleXFontSizeKey,
        _kAppleXPlayerKey,
        _kAppleXClassicStyleKey,
      ];
      for (final key in keysToClear) {
        await prefs.remove(key);
      }
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
    final ref = _ref;
    if (ref != null) {
      unawaited(
        ref.read(audioControllerProvider.notifier).refreshEffectiveVolume(),
      );
    }
  }

  Future<void> _saveBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
      if (key != _kOfflineModeKey) {
        _scheduleLibraryCloudSync(_ref);
      }
    } catch (_) {}
  }
}

/// Active Sleep Timer countdown (pauses audio playback when it reaches zero).
class SleepTimerState {
  const SleepTimerState({this.remaining});

  final Duration? remaining;

  bool get isActive => remaining != null && remaining! > Duration.zero;

  String get formattedRemaining {
    final rem = remaining;
    if (rem == null || rem <= Duration.zero) return 'Off';
    final mins = rem.inMinutes;
    final secs = rem.inSeconds.remainder(60);
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }
}

final sleepTimerProvider =
    StateNotifierProvider<SleepTimerNotifier, SleepTimerState>((ref) {
  return SleepTimerNotifier(ref);
});

class SleepTimerNotifier extends StateNotifier<SleepTimerState> {
  SleepTimerNotifier(this._ref) : super(const SleepTimerState());

  final Ref _ref;
  Timer? _ticker;
  int _fadeWindowSeconds = 15;

  void start(Duration duration) {
    _ticker?.cancel();
    if (duration <= Duration.zero) {
      state = const SleepTimerState();
      unawaited(
        _ref.read(audioControllerProvider.notifier).setSleepFadeMultiplier(1.0),
      );
      return;
    }
    _fadeWindowSeconds = duration.inSeconds.clamp(1, 15);
    unawaited(
      _ref.read(audioControllerProvider.notifier).setSleepFadeMultiplier(1.0),
    );
    state = SleepTimerState(remaining: duration);
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        _ticker = null;
        return;
      }
      final current = state.remaining;
      final fadeEnabled = _ref.read(appSettingsProvider).sleepTimerFadeOut;
      final audioCtrl = _ref.read(audioControllerProvider.notifier);
      if (current == null || current.inSeconds <= 1) {
        timer.cancel();
        _ticker = null;
        state = const SleepTimerState();
        unawaited(() async {
          if (fadeEnabled) {
            await audioCtrl.setSleepFadeMultiplier(0.0);
          }
          await audioCtrl.pause();
          await audioCtrl.setSleepFadeMultiplier(1.0);
        }());
      } else {
        final nextSec = current.inSeconds - 1;
        state = SleepTimerState(
          remaining: Duration(seconds: nextSec),
        );
        if (fadeEnabled && nextSec <= _fadeWindowSeconds) {
          final factor = (nextSec / _fadeWindowSeconds).clamp(0.05, 1.0);
          unawaited(audioCtrl.setSleepFadeMultiplier(factor));
        } else {
          unawaited(audioCtrl.setSleepFadeMultiplier(1.0));
        }
      }
    });
  }

  void cancel() {
    _ticker?.cancel();
    _ticker = null;
    state = const SleepTimerState();
    unawaited(
      _ref.read(audioControllerProvider.notifier).setSleepFadeMultiplier(1.0),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}

/// Runtime app configuration (API Base URL, API key, Device UID).
final appConfigProvider =
    StateNotifierProvider<AppConfigNotifier, SkiftAppConfig>((ref) {
  return AppConfigNotifier();
});

class AppConfigNotifier extends StateNotifier<SkiftAppConfig> {
  AppConfigNotifier() : super(SkiftAppConfig.initial());

  void setApiBaseUrl(String url) {
    state = state.copyWith(apiBaseUrl: url);
  }

  void setApiKey(String key) {
    state = state.copyWith(apiKey: key.trim());
  }

  void setDeviceUid(String uid) {
    state = state.copyWith(deviceUid: uid.trim());
  }
}

final apiClientProvider = Provider<SkiftApiClient>((ref) {
  final config = ref.watch(appConfigProvider);
  return SkiftApiClient(config);
});

/// Direct on-device YouTube Music InnerTube client (no PHP backend needed),
/// persisting signed `visitorData` across sessions so YouTube Music's anonymous
/// `FEmusic_home` and `RDAMVM` recommendations stay consistent.
final directYtMusicClientProvider = Provider<DirectYtMusicClient>((ref) {
  return DirectYtMusicClient(
    loadPersistedVisitorData: () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        return prefs.getString(_kYtmVisitorDataKey);
      } catch (_) {
        return null;
      }
    },
    savePersistedVisitorData: (visitorData) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_kYtmVisitorDataKey, visitorData);
      } catch (_) {}
    },
  );
});

/// Direct on-device SoundCloud API v2 client (auto client_id scraper, no backend needed).
final directSoundCloudClientProvider = Provider<DirectSoundCloudClient>((ref) {
  return DirectSoundCloudClient();
});

/// Direct on-device multi-provider lossless & 320k HQ audio client
/// (Monochrome FLAC, Tidal Hi-Res/FLAC, Arcod Qobuz FLAC, Kuwo FLAC, JioSaavn 320k).
final directLosslessProvidersClientProvider =
    Provider<DirectLosslessProvidersClient>((ref) {
  return DirectLosslessProvidersClient();
});

/// Direct on-device multi-provider lyrics engine (LRCLIB, BetterLyrics/LyricsPlus,
/// Kugou, NetEase, LrcCx, YouTube Music native MPLYt_, Lyrics.ovh, local .lrc).
final directLyricsClientProvider = Provider<DirectLyricsClient>((ref) {
  return DirectLyricsClient(
    ytMusicClient: ref.read(directYtMusicClientProvider),
    isOfflineMode: () => ref.read(appSettingsProvider).offlineMode,
  );
});

/// Private cover art vault for local music tracks (iTunes / Deezer / YTM + embedded ID3/FLAC/MP4).
final privateCoverVaultProvider = Provider<PrivateCoverVault>((ref) {
  return PrivateCoverVault(
    ytMusicClient: ref.read(directYtMusicClientProvider),
    isOfflineMode: () => ref.read(appSettingsProvider).offlineMode,
  );
});

/// Local Music Library controller (folder picker, recursive audio scan, private cover sync).
final localLibraryProvider =
    StateNotifierProvider<LocalLibraryController, LocalLibraryState>((ref) {
  return LocalLibraryController(
    coverVault: ref.read(privateCoverVaultProvider),
    readAutoCacheCovers: () => ref.read(appSettingsProvider).autoCacheCovers,
    onTrackCoverResolved: (trackId, coverPath) {
      ref
          .read(audioControllerProvider.notifier)
          .updateTrackArtwork(trackId, coverPath);
    },
  );
});

/// Background FLAC Audio Authenticity & Integrity Analyzer controller.
final flacAuthenticityProvider =
    StateNotifierProvider<FlacAuthenticityController, FlacAuthenticityState>(
        (ref) {
  return FlacAuthenticityController();
});

/// Native share sheet + clipboard fallback service for sharing tracks.
final musicShareServiceProvider = Provider<MusicShareService>((ref) {
  return const MusicShareService();
});

/// Buy Me a Coffee support launcher, clipboard copy & share service.
final buyMeACoffeeServiceProvider = Provider<BuyMeACoffeeService>((ref) {
  final config = ref.watch(appConfigProvider);
  return BuyMeACoffeeService(baseUrl: config.buyMeACoffeeUrl);
});

/// Permanent YouTube Music & Lossless FLAC on-device downloads manager.
final musicDownloadProvider =
    StateNotifierProvider<MusicDownloadController, MusicDownloadState>((ref) {
  return MusicDownloadController(
    ytMusicClient: ref.read(directYtMusicClientProvider),
    losslessClient: ref.read(directLosslessProvidersClientProvider),
    readQuality: () => ref.read(audioFxProvider).quality,
    coverVault: ref.read(privateCoverVaultProvider),
  );
});

/// Direct peer-to-peer Wi-Fi downloaded songs transfer manager (Send / Receive).
final wifiTransferProvider =
    StateNotifierProvider<WifiTransferController, WifiTransferState>((ref) {
  return WifiTransferController(
    readDownloadController: () => ref.read(musicDownloadProvider.notifier),
    coverVault: ref.read(privateCoverVaultProvider),
    lyricsClient: ref.read(directLyricsClientProvider),
  );
});

/// Offline-first 6,290-model AutoEQ headphone & IEM calibration service.
final autoEqCatalogServiceProvider = Provider<AutoEqCatalogService>((ref) {
  return AutoEqCatalogService();
});

/// Audio FX / DSP / Quality state.
/// Probes native Android Spatializer, Media3 hardware bitstream AudioCapabilities
/// (E-AC-3 JOC, AC-4, DTS), & OEM Dolby Atmos / DTS / Dirac hardware.
/// `autoDispose` guarantees fresh capability probes whenever sheets re-open or
/// headphones / OS Spatializer settings change.
final audioServiceCapabilitiesProvider =
    FutureProvider.autoDispose<AudioServiceCapabilities>((ref) async {
  final caps = await SkiftSoundLabDsp().getAudioServiceCapabilities();
  AudioProviderExtensionsController.syncSpatialCodecSupport(
    caps.toSpatialCodecSupport(),
  );
  return caps;
});

final audioFxProvider =
    StateNotifierProvider<AudioFxNotifier, AudioFxState>((ref) {
  return AudioFxNotifier(ref);
});

class AudioFxNotifier extends StateNotifier<AudioFxState> {
  AudioFxNotifier(this._ref) : super(AudioFxState()) {
    _attachDeviceAutoAssignListener();
    presetsReady = _hydratePresets();
  }

  late final Future<void> presetsReady;

  Map<String, dynamic> captureSessionSound() => {
        'speed': state.speed,
        'pitch': state.pitch,
        'tape': state.tapeVarispeed,
        'macro': state.activeMacro.name,
        'custom': state.customMode,
        'bypass': state.masterBypass,
        'eq': _capture('session', 'Session', 'session', null, state.stereoWidth)
            .toJson(),
        'eqPreset': state.eqPreset.name,
        'eqCustom': state.isEqCustom,
      };

  void restoreSessionSound(Map<String, dynamic> snapshot) {
    if (snapshot.isEmpty) return;
    final macro =
        VibeMacro.values.where((m) => m.name == snapshot['macro']).firstOrNull;
    if (macro != null) selectMacro(macro);
    final eq = snapshot['eq'];
    var restored = state;
    if (eq is Map<String, dynamic>) {
      try {
        final assignment = DeviceEqAssignment.fromJson(eq);
        if (assignment.graphicBands.length == assignment.graphicBandCount) {
          restored = _withAssignment(assignment);
        }
      } catch (_) {
        // Older or damaged EQ data must not prevent queue restoration.
      }
    }
    final speed = snapshot['speed'];
    final pitch = snapshot['pitch'];
    state = restored.copyWith(
      eqPreset: EqPreset.values
          .where((p) => p.name == snapshot['eqPreset'])
          .firstOrNull,
      isEqCustom: snapshot['eqCustom'] == true,
      speed: speed is num ? speed.toDouble().clamp(0.25, 2.5) : null,
      pitch: pitch is num ? pitch.toDouble().clamp(0.5, 2.0) : null,
      tapeVarispeed: snapshot['tape'] == true,
      customMode: snapshot['custom'] == true,
      masterBypass: snapshot['bypass'] == true,
    );
    _syncToPlayer();
  }

  final Ref _ref;
  AudioFxState? _alternateSlotSnapshot;
  AudioFxState? _lastCustomSnapshot;
  String? _lastAutoAssignedDeviceKey;
  Timer? _persistEqDebounce;

  /// Canonical storage key for per-output-device preset auto-assignment
  /// (Bluetooth device name/address, Wired, USB DAC, or Phone Speaker).
  static String deviceKeyForOutput(AudioOutputDevice device) {
    if (device.presetKey != null) return device.presetKey!;
    return switch (device.kind) {
      AudioOutputDeviceKind.bluetooth =>
        'bt:${(device.address.isNotEmpty ? device.address : device.name).trim().toLowerCase()}',
      AudioOutputDeviceKind.wired => 'wired',
      AudioOutputDeviceKind.usb => 'usb',
      AudioOutputDeviceKind.speaker => 'speaker',
      AudioOutputDeviceKind.hdmi => 'hdmi',
      AudioOutputDeviceKind.other =>
        'other:${device.name.trim().toLowerCase()}',
    };
  }

  DeviceEqAssignment? _global;
  String? _signature;
  bool _dirty = false;
  bool get hasManualEdits => _dirty;
  AutoEqEntry? _preview;
  AutoEqEntry? get autoEqPreview => _preview;
  static const _draftKey = 'sound_lab_draft_v3';

  void _attachDeviceAutoAssignListener() {
    if (SoundLabPresets.native) {
      SoundLabPresets.listen(_selected, onReattach: () => _preview = null);
      return;
    }
    try {
      _ref.listen<AudioOutputState>(audioOutputProvider, (prev, next) {
        if (!mounted) return;
        final active = next.activeDevice;
        final key = deviceKeyForOutput(active);
        if (_dirty || _preview != null || key == _lastAutoAssignedDeviceKey) {
          return;
        }
        _lastAutoAssignedDeviceKey = key;
        applyDeviceAssignmentIfMatched(active);
      });
    } catch (_) {
      // Safe fallback in isolated ProviderContainer tests.
    }
  }

  Future<void> _hydratePresets() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedQuality = prefs.getString('skift_stream_quality_v1');
      final hydratedQuality = savedQuality != null && savedQuality.isNotEmpty
          ? StreamQuality.fromApiValue(savedQuality)
          : null;
      final savedSpatialSvc = prefs.getString(_kSpatialAudioServiceKey);
      final hydratedSpatialSvc =
          savedSpatialSvc != null && savedSpatialSvc.isNotEmpty
              ? SpatialAudioService.fromId(savedSpatialSvc)
              : null;

      List<CustomFxPreset>? parsedPresets;
      final raw = prefs.getString(_kSavedFxPresetsKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw);
        if (list is List) {
          final parsed = list
              .whereType<Map<String, dynamic>>()
              .map(CustomFxPreset.fromJson)
              .where((p) => p.name.isNotEmpty)
              .toList();
          if (parsed.isNotEmpty) {
            parsedPresets = parsed;
          }
        }
      }

      AutoEqEntry? hydratedAutoEq;
      final rawAutoEq = prefs.getString(_kActiveAutoEqKey);
      if (rawAutoEq != null && rawAutoEq.isNotEmpty) {
        final decoded = jsonDecode(rawAutoEq);
        if (decoded is Map<String, dynamic>) {
          final entry = AutoEqEntry.fromJson(decoded);
          if (entry.model.isNotEmpty) {
            hydratedAutoEq = entry;
          }
        }
      }

      Map<String, DeviceEqAssignment>? hydratedAssignments;
      final rawAssignments = prefs.getString(_kDeviceEqAssignmentsKey);
      if (rawAssignments != null && rawAssignments.isNotEmpty) {
        final decoded = jsonDecode(rawAssignments);
        if (decoded is Map<String, dynamic>) {
          final out = <String, DeviceEqAssignment>{};
          decoded.forEach((k, v) {
            if (v is Map<String, dynamic>) {
              final parsed = DeviceEqAssignment.fromJson(v);
              if (k == 'global') {
                _global = parsed;
              } else if (parsed.deviceKey.isNotEmpty) {
                out[k] = parsed;
              }
            }
          });
          if (out.isNotEmpty) hydratedAssignments = out;
        }
      }

      Map<String, dynamic>? peqPrefs;
      final rawPeq = prefs.getString(_kSkiftEqSettingsKey);
      if (rawPeq != null && rawPeq.isNotEmpty) {
        final decoded = jsonDecode(rawPeq);
        if (decoded is Map<String, dynamic>) {
          peqPrefs = decoded;
        }
      }

      if (!mounted) return;
      if (hydratedQuality != null ||
          hydratedSpatialSvc != null ||
          parsedPresets != null ||
          hydratedAutoEq != null ||
          hydratedAssignments != null ||
          _global != null ||
          peqPrefs != null) {
        final nextCount = peqPrefs != null &&
                GraphicEqLayouts.validCount(
                  (peqPrefs['graphicBandCount'] as num?)?.toInt() ?? 10,
                )
            ? (peqPrefs['graphicBandCount'] as num?)?.toInt() ?? 10
            : state.graphicBandCount;
        final nextGraphicBands =
            peqPrefs != null && peqPrefs['graphicBands'] is List
                ? (peqPrefs['graphicBands'] as List)
                    .map((e) => (e as num).toDouble().clamp(-15.0, 15.0))
                    .toList()
                : null;
        final sourceHz = peqPrefs?['graphicSourceHz'];
        final sourceDb = peqPrefs?['graphicSourceDb'];
        final source = sourceHz is List && sourceDb is List &&
                GraphicEqLayouts.validCount(sourceHz.length) &&
                sourceHz.length == sourceDb.length &&
                sourceHz.every((v) => v is num && v.isFinite && v > 0) &&
                sourceDb.every((v) => v is num && v.isFinite && v.abs() <= 15)
            ? (
                centers: List<double>.unmodifiable(sourceHz.map((v) => (v as num).toDouble())),
                gains: List<double>.unmodifiable(sourceDb.map((v) => (v as num).toDouble())),
              )
            : null;
        final nextPeqBands =
            peqPrefs != null && peqPrefs['parametricBands'] is List
                ? (peqPrefs['parametricBands'] as List)
                    .whereType<Map<String, dynamic>>()
                    .map(ParametricEqBand.fromJson)
                    .toList()
                : null;
        final nextEq10 = nextGraphicBands != null
            ? (nextGraphicBands.length == 10
                ? nextGraphicBands
                : GraphicEqLayouts.resampleCurve(
                    sourceFreqs: GraphicEqLayouts.freqsForCount(nextCount),
                    sourceGains: nextGraphicBands,
                    targetFreqs: GraphicEqLayouts.freqs10,
                  ))
            : null;

        final nextEqMode = peqPrefs != null
            ? EqMode.fromId(peqPrefs['eqMode']?.toString())
            : state.eqMode;
        final savedPresetsList = parsedPresets ?? state.savedPresets;
        EqPreset? nextEqPreset;
        bool? nextIsEqCustom;
        String? nextActiveSavedId;
        if (peqPrefs != null) {
          final rawPresetId = peqPrefs['eqPresetId']?.toString();
          if (rawPresetId != null && rawPresetId.isNotEmpty) {
            nextEqPreset = EqPreset.values.firstWhere(
              (p) => p.id == rawPresetId,
              orElse: () => EqPreset.flat,
            );
          }
          final rawSavedId = peqPrefs['activeSavedPresetId']?.toString();
          if (rawSavedId != null &&
              rawSavedId.isNotEmpty &&
              savedPresetsList.any((p) => p.id == rawSavedId)) {
            nextActiveSavedId = rawSavedId;
          }
          if (peqPrefs.containsKey('isEqCustom')) {
            nextIsEqCustom = peqPrefs['isEqCustom'] == true;
            if (nextIsEqCustom) {
              nextActiveSavedId = null;
            } else if (rawSavedId != null &&
                rawSavedId.isNotEmpty &&
                nextActiveSavedId == null) {
              // Saved preset was deleted externally — fall back to Custom if non-flat.
              final nonFlatGraphic = (nextGraphicBands ?? const <double>[])
                  .any((g) => g.abs() >= 0.05);
              final nonFlatPeq = (nextPeqBands ?? const <ParametricEqBand>[])
                  .any((b) => b.isAudiblyActive);
              nextIsEqCustom =
                  nextEqMode == EqMode.parametric ? nonFlatPeq : nonFlatGraphic;
            }
          } else {
            // Legacy persisted state without isEqCustom flag: infer cleanly so
            // non-flat customized curves don't falsely highlight Flat.
            final nonFlatGraphic = (nextGraphicBands ?? const <double>[])
                .any((g) => g.abs() >= 0.05);
            final nonFlatPeq = (nextPeqBands ?? const <ParametricEqBand>[])
                .any((b) => b.isAudiblyActive);
            final nonZeroPreamp =
                (((peqPrefs['preampDb'] as num?)?.toDouble() ?? 0.0).abs() >=
                    0.05);
            nextIsEqCustom = nextEqMode == EqMode.parametric
                ? (nonFlatPeq || nonZeroPreamp)
                : (nonFlatGraphic || nonZeroPreamp);
          }
        }

        final equ5Schema =
            (peqPrefs?['equ5SchemaVersion'] as num?)?.toInt() ?? 0;
        var hydratedLab = SoundLabOptions.fromJson(peqPrefs?['lab']);
        var hydratedBassFreq = (peqPrefs?['bassFreqHz'] as num?)?.toDouble();
        var hydratedTrebleFreq =
            (peqPrefs?['trebleFreqHz'] as num?)?.toDouble();
        var hydratedBassQ = peqPrefs != null
            ? ((peqPrefs['bassQ'] as num?)?.toDouble() ?? 0.8).clamp(0.1, 2.0)
            : null;
        var hydratedTrebleQ = peqPrefs != null
            ? ((peqPrefs['trebleQ'] as num?)?.toDouble() ?? 0.6).clamp(0.1, 2.0)
            : null;
        var migratedEqu5 = false;
        if (peqPrefs != null && equ5Schema < 3) {
          migratedEqu5 = true;
          if (equ5Schema < 2) {
            if (hydratedBassFreq == 95.0 &&
                (hydratedBassQ == null ||
                    (hydratedBassQ - 0.71).abs() < 0.02 ||
                    (hydratedBassQ - 1.15).abs() < 0.02)) {
              hydratedBassFreq = 90.0;
              hydratedBassQ = 0.8;
            }
            if (hydratedTrebleFreq == 6500.0 &&
                (hydratedTrebleQ == null ||
                    (hydratedTrebleQ - 0.71).abs() < 0.02 ||
                    (hydratedTrebleQ - 1.40).abs() < 0.02)) {
              hydratedTrebleFreq = 10000.0;
              hydratedTrebleQ = 0.6;
            }
          }
          // Migrate legacy Skift default (dvcEnabled=false) to Skift EQ default (dvcEnabled=true).
          if (!hydratedLab.dvcEnabled) {
            hydratedLab = hydratedLab.copyWith(dvcEnabled: true);
          }
        }

        state = state.copyWith(
          quality: hydratedQuality ?? state.quality,
          savedPresets: savedPresetsList,
          selectedAutoEq: hydratedAutoEq ?? state.selectedAutoEq,
          autoEqEnabled: peqPrefs?['autoEqEnabled'] != false,
          soundLabFxEnabled: peqPrefs?['soundLabFxEnabled'] != false,
          lab: hydratedLab,
          presetSource: peqPrefs?['presetSource'] as String?,
          bassGainDb: (peqPrefs?['bassGainDb'] as num?)?.toDouble(),
          trebleGainDb: (peqPrefs?['trebleGainDb'] as num?)?.toDouble(),
          bassFreqHz: hydratedBassFreq,
          trebleFreqHz: hydratedTrebleFreq,
          deviceAssignments: hydratedAssignments ?? state.deviceAssignments,
          eqEnabled: peqPrefs != null ? (peqPrefs['eqEnabled'] != false) : null,
          boomBoxBassPlus: peqPrefs != null
              ? (peqPrefs['boomBoxBassPlus'] == true)
              : null,
          boomBoxBassPlusLevel: peqPrefs != null
              ? BoomBoxBassPlusLevel.fromId(
                  peqPrefs['boomBoxBassPlusLevel'] as String?,
                )
              : null,
          boomBoxBassDb: peqPrefs != null
              ? ((peqPrefs['boomBoxBassDb'] as num?)?.toDouble() ?? 0.0)
                  .clamp(0.0, 15.0)
              : null,
          toneEnabled:
              peqPrefs != null ? (peqPrefs['toneEnabled'] != false) : null,
          eqMode: peqPrefs != null ? nextEqMode : null,
          eqPreset: nextEqPreset,
          isEqCustom: nextIsEqCustom,
          activeSavedPresetId: nextActiveSavedId,
          clearActiveSavedPreset: peqPrefs != null && nextActiveSavedId == null,
          graphicBandCount: nextCount,
          eqBands: nextEq10,
          graphicBands: nextGraphicBands,
          graphicSource: source,
          parametricBands: nextPeqBands,
          preampDb: peqPrefs != null
              ? ((peqPrefs['preampDb'] as num?)?.toDouble() ?? 0.0)
                  .clamp(-24.0, 24.0)
              : null,
          autoPreamp:
              peqPrefs != null ? (peqPrefs['autoPreamp'] == true) : null,
          limiterEnabled:
              peqPrefs != null ? (peqPrefs['limiterEnabled'] != false) : null,
          limiterThresholdDb: peqPrefs != null
              ? ((peqPrefs['limiterThresholdDb'] as num?)?.toDouble() ?? 0.0)
                  .clamp(-24.0, 0.0)
              : null,
          bassQ: hydratedBassQ,
          trebleQ: hydratedTrebleQ,
          monoDownmix:
              peqPrefs != null ? (peqPrefs['monoDownmix'] == true) : null,
          swapChannels:
              peqPrefs != null ? (peqPrefs['swapChannels'] == true) : null,
          monoMode: peqPrefs != null
              ? MonoMixMode.fromId(peqPrefs['monoMode'] as String?)
              : null,
          monoBassHz: peqPrefs != null
              ? ((peqPrefs['monoBassHz'] as num?)?.toDouble() ?? 0.0)
                  .clamp(0.0, 300.0)
              : null,
          stereoWidth: peqPrefs != null
              ? ((peqPrefs['stereoWidth'] as num?)?.toDouble() ?? 1.0)
                  .clamp(0.0, 2.0)
              : null,
          stereoExpander: peqPrefs != null
              ? ((peqPrefs['stereoExpander'] as num?)?.toDouble() ?? 0.0)
                  .clamp(0.0, 1.0)
              : null,
          centerFocusDb: peqPrefs != null
              ? ((peqPrefs['centerFocusDb'] as num?)?.toDouble() ?? 0.0)
                  .clamp(-6.0, 6.0)
              : null,
          crossfeedLevel: peqPrefs != null
              ? ((peqPrefs['crossfeedLevel'] as num?)?.toDouble() ?? 0.0)
                  .clamp(0.0, 1.0)
              : null,
          crossfeedPreset:
              peqPrefs != null && peqPrefs['crossfeedPreset'] is String
                  ? peqPrefs['crossfeedPreset'] as String
                  : null,
          autoIspHeadroom:
              peqPrefs != null ? peqPrefs['autoIspHeadroom'] == true : null,
          spatialAudioService: hydratedSpatialSvc ??
              (peqPrefs != null && peqPrefs['spatialAudioService'] is String
                  ? SpatialAudioService.fromId(
                      peqPrefs['spatialAudioService'] as String?,
                    )
                  : null),
        );
        if (state.deviceAssignments.isNotEmpty && _global == null) {
          _global = _capture('global', 'Default', 'global');
          unawaited(_persistDeviceAssignments(state.deviceAssignments));
        }
        final draft = prefs.getString(_draftKey);
        if (draft != null && _global != null) {
          state = _withAssignment(
            DeviceEqAssignment.fromJson(
              jsonDecode(draft) as Map<String, dynamic>,
            ),
          );
          _dirty = true;
        }
        _signature = _fingerprint();
        if (_dirty) unawaited(SoundLabPresets.send('edit', _payload(state)));
        if (migratedEqu5) {
          unawaited(_persistSkiftEqSettings());
        }
        if (hydratedAutoEq != null ||
            hydratedSpatialSvc != null ||
            peqPrefs != null) {
          _syncToPlayer();
        }
      }
      await _publishRules();
    } catch (_) {
      // Safe fallback in headless tests.
    }
  }

  Future<void> reloadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final savedQuality = prefs.getString('skift_stream_quality_v1');
      final hydratedQuality = savedQuality != null && savedQuality.isNotEmpty
          ? StreamQuality.fromApiValue(savedQuality)
          : AudioFxState().quality;

      var parsedPresets = const <CustomFxPreset>[];
      final raw = prefs.getString(_kSavedFxPresetsKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw);
        if (list is List) {
          parsedPresets = list
              .whereType<Map<String, dynamic>>()
              .map(CustomFxPreset.fromJson)
              .where((p) => p.name.isNotEmpty)
              .toList();
        }
      }

      AutoEqEntry? hydratedAutoEq;
      final rawAutoEq = prefs.getString(_kActiveAutoEqKey);
      if (rawAutoEq != null && rawAutoEq.isNotEmpty) {
        final decoded = jsonDecode(rawAutoEq);
        if (decoded is Map<String, dynamic>) {
          final entry = AutoEqEntry.fromJson(decoded);
          if (entry.model.isNotEmpty) {
            hydratedAutoEq = entry;
          }
        }
      }

      final savedSpatialSvc = prefs.getString(_kSpatialAudioServiceKey);
      final hydratedSpatialSvc =
          savedSpatialSvc != null && savedSpatialSvc.isNotEmpty
              ? SpatialAudioService.fromId(savedSpatialSvc)
              : SpatialAudioService.off;

      state = state.copyWith(
        quality: hydratedQuality,
        spatialAudioService: hydratedSpatialSvc,
        savedPresets: parsedPresets,
        selectedAutoEq: hydratedAutoEq,
        clearAutoEq: hydratedAutoEq == null,
      );
      _syncToPlayer();
    } catch (_) {}
  }

  Future<void> _persistActiveAutoEq(AutoEqEntry? entry) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (entry == null) {
        await prefs.remove(_kActiveAutoEqKey);
      } else {
        await prefs.setString(_kActiveAutoEqKey, jsonEncode(entry.toJson()));
      }
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> _persistQuality(StreamQuality quality) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('skift_stream_quality_v1', quality.apiValue);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> _persistPresets(
    List<CustomFxPreset> presets, {
    bool reportFailure = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(
        _kSavedFxPresetsKey,
        jsonEncode(presets.map((p) => p.toJson()).toList()),
      );
      if (!saved) throw StateError('Could not save preset.');
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {
      if (reportFailure) rethrow;
    }
  }

  Future<void> _persistSkiftEqSettings() async {
    _persistEqDebounce?.cancel();
    _persistEqDebounce = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _kSkiftEqSettingsKey,
          jsonEncode(<String, dynamic>{
            'equ5SchemaVersion': 3,
            'autoEqEnabled': state.autoEqEnabled,
            'soundLabFxEnabled': state.soundLabFxEnabled,
            'lab': state.lab.toJson(),
            'presetSource': state.presetSource,
            'bassGainDb': state.bassGainDb,
            'trebleGainDb': state.trebleGainDb,
            'bassFreqHz': state.bassFreqHz,
            'trebleFreqHz': state.trebleFreqHz,
            'eqEnabled': state.eqEnabled,
            'boomBoxBassPlus': state.boomBoxBassPlus,
            'boomBoxBassPlusLevel': state.boomBoxBassPlusLevel.id,
            'boomBoxBassDb': state.boomBoxBassDb,
            'toneEnabled': state.toneEnabled,
            'eqMode': state.eqMode.id,
            'eqPresetId': state.eqPreset.id,
            'isEqCustom': state.isEqCustom,
            'activeSavedPresetId': state.activeSavedPresetId,
            'graphicBandCount': state.graphicBandCount,
            'graphicBands': state.activeGraphicGains,
            if (state.graphicSource case final source?) ...{
              'graphicSourceHz': source.centers,
              'graphicSourceDb': source.gains,
            },
            'parametricBands': state.parametricBands
                .map((b) => b.toJson())
                .toList(growable: false),
            'preampDb': state.preampDb,
            'autoPreamp': state.autoPreamp,
            'limiterEnabled': state.limiterEnabled,
            'limiterThresholdDb': state.limiterThresholdDb,
            'bassQ': state.bassQ,
            'trebleQ': state.trebleQ,
            'monoDownmix': state.monoDownmix,
            'swapChannels': state.swapChannels,
            'monoMode': state.monoMode.id,
            'monoBassHz': state.monoBassHz,
            'stereoWidth': state.stereoWidth,
            'stereoExpander': state.stereoExpander,
            'centerFocusDb': state.centerFocusDb,
            'crossfeedLevel': state.crossfeedLevel,
            'crossfeedPreset': state.crossfeedPreset,
            'autoIspHeadroom': state.autoIspHeadroom,
            'spatialAudioService': state.spatialAudioService.id,
          }),
        );
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    SoundLabPresets.listen(null);
    _draftTimer?.cancel();
    _persistEqDebounce?.cancel();
    super.dispose();
  }

  Future<void> _persistDeviceAssignments(
    Map<String, DeviceEqAssignment> assignments,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = assignments.map((k, v) => MapEntry(k, v.toJson()));
      if (_global != null) encoded['global'] = _global!.toJson();
      await prefs.setString(_kDeviceEqAssignmentsKey, jsonEncode(encoded));
    } catch (_) {}
  }

  void toggleMasterBypass([bool? force]) {
    final next = force ?? !state.masterBypass;
    state = state.copyWith(masterBypass: next);
    _syncToPlayer();
  }

  /// Enables or disables Sound Lab creative FX independently of EQ, AutoEQ,
  /// Tone shelves, and clipping protection (Auto-Preamp / True-Peak Limiter).
  void setSoundLabFxEnabled(bool enabled) {
    if (state.soundLabFxEnabled == enabled && !state.masterBypass) return;
    state = state.copyWith(
      soundLabFxEnabled: enabled,
      masterBypass: enabled && state.masterBypass ? false : state.masterBypass,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  /// Swaps between live DAW mix Slot A and Slot B while keeping global stream
  /// quality, saved user presets, and headphone AutoEQ synced across both slots.
  void toggleAbSlot() {
    final nextSlotB = !state.isSlotB;
    final outgoing = state;
    final incoming = _alternateSlotSnapshot ??
        AudioFxState(
          isSlotB: nextSlotB,
          quality: state.quality,
          selectedAutoEq: state.selectedAutoEq,
          savedPresets: state.savedPresets,
        );
    _alternateSlotSnapshot = outgoing;
    state = incoming.copyWith(
      isSlotB: nextSlotB,
      quality: outgoing.quality,
      selectedAutoEq: outgoing.selectedAutoEq,
      clearAutoEq: outgoing.selectedAutoEq == null,
      savedPresets: outgoing.savedPresets,
    );
    _syncToPlayer();
  }

  /// Copies the active slot's complete DSP chain into the alternate A/B slot
  /// for fine-grain mastering comparisons.
  void copyAbSlot() {
    _alternateSlotSnapshot = state.copyWith(isSlotB: !state.isSlotB);
  }

  void setCustomMode(bool enabled) {
    state = state.copyWith(customMode: enabled);
    if (enabled) {
      _lastCustomSnapshot = state;
    }
    _syncToPlayer();
  }

  /// Activates the Custom FX & EQ slot at the bottom of Sound Presets & FX.
  /// If the user previously built a custom mix before trying another preset,
  /// restores that custom snapshot while keeping global quality/AutoEQ intact.
  void selectCustomMode() {
    if (state.customMode) return;
    final snap = _lastCustomSnapshot;
    if (snap != null) {
      state = snap.copyWith(
        customMode: true,
        masterBypass: false,
        isSlotB: state.isSlotB,
        quality: state.quality,
        // Preserve active EQ / Tone / Preamp / Limiter / AutoEQ independently
        eqEnabled: state.eqEnabled,
        eqMode: state.eqMode,
        graphicBandCount: state.graphicBandCount,
        eqPreset: state.eqPreset,
        isEqCustom: state.isEqCustom,
        activeSavedPresetId: state.activeSavedPresetId,
        clearActiveSavedPreset: state.activeSavedPresetId == null,
        eqBands: state.eqBands,
        graphicBands: state.graphicBands,
        parametricBands: state.parametricBands,
        lab: state.lab,
        presetSource: state.presetSource,
        clearPresetSource: state.presetSource == null,
        preampDb: state.preampDb,
        autoPreamp: state.autoPreamp,
        limiterEnabled: state.limiterEnabled,
        limiterThresholdDb: state.limiterThresholdDb,
        toneEnabled: state.toneEnabled,
        bassGainDb: state.bassGainDb,
        bassFreqHz: state.bassFreqHz,
        bassQ: state.bassQ,
        trebleGainDb: state.trebleGainDb,
        trebleFreqHz: state.trebleFreqHz,
        trebleQ: state.trebleQ,
        autoEqEnabled: state.autoEqEnabled,
        selectedAutoEq: state.selectedAutoEq,
        clearAutoEq: state.selectedAutoEq == null,
        monoDownmix: state.monoDownmix,
        swapChannels: state.swapChannels,
        monoMode: state.monoMode,
        monoBassHz: state.monoBassHz,
        stereoExpander: state.stereoExpander,
        centerFocusDb: state.centerFocusDb,
        crossfeedLevel: state.crossfeedLevel,
        crossfeedPreset: state.crossfeedPreset,
        autoIspHeadroom: state.autoIspHeadroom,
        savedPresets: state.savedPresets,
        deviceAssignments: state.deviceAssignments,
      );
    } else {
      state = state.copyWith(
        customMode: true,
        masterBypass: false,
      );
      _lastCustomSnapshot = state;
    }
    _syncToPlayer();
  }

  void resetAllFx() {
    _lastCustomSnapshot = null;
    state = AudioFxState(
      isSlotB: state.isSlotB,
      quality: state.quality,
      selectedAutoEq: state.selectedAutoEq,
      savedPresets: state.savedPresets,
      deviceAssignments: state.deviceAssignments,
    );
    unawaited(_persistAudioServices(SpatialAudioService.off));
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void resetTempoModule() {
    state = state.copyWith(
      customMode: true,
      speed: 1.0,
      tapeVarispeed: false,
      tapeWobble: 0.0,
      vinylCrackle: 0.0,
    );
    _syncToPlayer();
  }

  void resetPitchModule() {
    state = state.copyWith(
      customMode: true,
      pitch: 1.0,
    );
    _syncToPlayer();
  }

  void resetReverbModule() {
    state = state.copyWith(
      customMode: true,
      reverbSpace: ReverbSpaceType.hall,
      reverbWet: 0.0,
      reverbDecay: 2.8,
      reverbPreDelayMs: 20.0,
      reverbHfDampingHz: 8000.0,
    );
    _syncToPlayer();
  }

  void resetDelayModule() {
    state = state.copyWith(
      customMode: true,
      delayPingPong: true,
      delayMix: 0.0,
      delayTimeMs: 320.0,
      delayFeedback: 0.42,
      delayToneHz: 4500.0,
    );
    _syncToPlayer();
  }

  void resetStutterModule() {
    state = state.copyWith(
      customMode: true,
      stutterShape: StutterShape.square,
      stutterDepth: 0.0,
      stutterRateHz: 8.0,
      autoPanDepth: 0.0,
      autoPanRateHz: 1.5,
    );
    _syncToPlayer();
  }

  void resetDriveModule() {
    state = state.copyWith(
      customMode: true,
      overdrive: 0.0,
      bitcrusher: 0.0,
      chorusMix: 0.0,
      chorusRateHz: 1.2,
    );
    _syncToPlayer();
  }

  void resetToneModule() {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      loudnessContour: false,
      toneEnabled: true,
      bassGainDb: 0.0,
      bassFreqHz: 90.0,
      bassQ: 0.8,
      trebleGainDb: 0.0,
      trebleFreqHz: 10000.0,
      trebleQ: 0.6,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void resetCompModule() {
    state = state.copyWith(
      customMode: true,
      compPreset: CompressorPreset.master,
      compMix: 0.0,
      compThresholdDb: -18.0,
      compRatio: 4.0,
      compMakeupDb: 0.0,
      compAttackMs: 10.0,
      compReleaseMs: 180.0,
    );
    _syncToPlayer();
  }

  void resetSpatialModule() {
    state = state.copyWith(
      customMode: true,
      spatialAudioService: SpatialAudioService.off,
      spatial8d: false,
      stereoPan: 0.0,
      stereoWidth: 1.0,
      orbit8dSpeedHz: 0.14,
      monoDownmix: false,
      swapChannels: false,
      monoMode: MonoMixMode.sum,
      monoBassHz: 0.0,
      stereoExpander: 0.0,
      centerFocusDb: 0.0,
      crossfeedLevel: 0.0,
      crossfeedPreset: 'default',
    );
    unawaited(_persistAudioServices(SpatialAudioService.off));
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void resetEqAndFilterModule() {
    final preserveMacroLowpass =
        !state.customMode && state.activeMacro.lowpassFilter;
    state = state.copyWith(
      eqEnabled: true,
      eqPreset: EqPreset.flat,
      isEqCustom: false,
      clearActiveSavedPreset: true,
      eqBands: List<double>.filled(10, 0.0),
      graphicBands: List<double>.filled(state.graphicBandCount, 0.0),
      parametricBands: ParametricEqBand.defaultBands,
      preampDb: 0.0,
      filterType: preserveMacroLowpass ? state.filterType : SweepFilterType.off,
      filterCutoffNorm: preserveMacroLowpass ? state.filterCutoffNorm : 1.0,
      filterResonanceQ: preserveMacroLowpass ? state.filterResonanceQ : 1.0,
      lowpassFilter: preserveMacroLowpass ? state.lowpassFilter : false,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void selectMacro(VibeMacro macro) {
    if (state.customMode) {
      _lastCustomSnapshot = state;
    }
    final reverbSpace = switch (macro) {
      VibeMacro.slowedReverbV2 => ReverbSpaceType.cathedral,
      VibeMacro.spatial8dSlowedReverb => ReverbSpaceType.cathedral,
      VibeMacro.underwater => ReverbSpaceType.cathedral,
      VibeMacro.partyBathroom => ReverbSpaceType.room,
      VibeMacro.nightcore ||
      VibeMacro.nightcoreV2 ||
      VibeMacro.spatial8dNightcore =>
        ReverbSpaceType.plate,
      _ => ReverbSpaceType.hall,
    };
    final reverbDecay = switch (macro) {
      VibeMacro.spatial8d => 2.6,
      VibeMacro.spatial8dSlowedReverb => 4.0,
      VibeMacro.spatial8dNightcore => 1.9,
      _ => reverbSpace.defaultDecaySec,
    };
    final reverbPreDelayMs = switch (macro) {
      VibeMacro.spatial8d => 36.0,
      VibeMacro.spatial8dSlowedReverb => 40.0,
      VibeMacro.spatial8dNightcore => 28.0,
      _ => 20.0,
    };
    final reverbHfDampingHz = switch (macro) {
      VibeMacro.spatial8d => 9800.0,
      VibeMacro.spatial8dSlowedReverb => 7600.0,
      VibeMacro.spatial8dNightcore => 10500.0,
      _ => 8000.0,
    };
    final orbit8dSpeedHz = switch (macro) {
      VibeMacro.spatial8d => 0.14,
      VibeMacro.spatial8dSlowedReverb => 0.115,
      VibeMacro.spatial8dNightcore => 0.175,
      _ => 0.14,
    };
    final stereoWidth = switch (macro) {
      VibeMacro.spatial8d => 1.12,
      VibeMacro.spatial8dSlowedReverb => 1.15,
      VibeMacro.spatial8dNightcore => 1.12,
      _ => 1.0,
    };
    final filterType =
        macro.lowpassFilter ? SweepFilterType.lowpass : SweepFilterType.off;
    final cutoffNorm = switch (macro) {
      VibeMacro.underwater => 0.42,
      VibeMacro.partyBathroom => 0.56,
      _ => 1.0,
    };
    // Reset non-macro creative FX (Delay, Overdrive, Stutter, Comp) so
    // switching macros stays clean, while preserving the user's EQ, Tone
    // (Bass/Treble), Preamp, Limiter, AutoEQ, and stereo-EQ stage so selecting
    // a sound effects preset never alters or wipes EQ presets.
    state = AudioFxState(
      activeMacro: macro,
      customMode: false,
      masterBypass: false,
      isSlotB: state.isSlotB,
      speed: macro.speed,
      pitch: macro.pitch,
      tapeVarispeed: macro == VibeMacro.slowedReverb ||
          macro == VibeMacro.slowedReverbV2 ||
          macro == VibeMacro.spatial8dSlowedReverb,
      reverbSpace: reverbSpace,
      reverbWet: macro.reverbWet,
      reverbDecay: reverbDecay,
      reverbPreDelayMs: reverbPreDelayMs,
      reverbHfDampingHz: reverbHfDampingHz,
      spatialAudioService: state.spatialAudioService,
      spatial8d: macro.enableSpatial8d,
      stereoWidth: stereoWidth,
      orbit8dSpeedHz: orbit8dSpeedHz,
      // Preserve Skift EQ Graphic/Parametric EQ, Tone, Preamp, Limiter & Stereo EQ
      eqEnabled: state.eqEnabled,
      toneEnabled: state.toneEnabled,
      autoEqEnabled: state.autoEqEnabled,
      eqMode: state.eqMode,
      graphicBandCount: state.graphicBandCount,
      eqPreset: state.eqPreset,
      isEqCustom: state.isEqCustom,
      activeSavedPresetId: state.activeSavedPresetId,
      eqBands: state.eqBands,
      graphicBands: state.graphicBands,
      parametricBands: state.parametricBands,
      lab: state.lab,
      presetSource: state.presetSource,
      preampDb: state.preampDb,
      autoPreamp: state.autoPreamp,
      limiterEnabled: state.limiterEnabled,
      limiterThresholdDb: state.limiterThresholdDb,
      bassGainDb: state.bassGainDb,
      bassFreqHz: state.bassFreqHz,
      bassQ: state.bassQ,
      trebleGainDb: state.trebleGainDb,
      trebleFreqHz: state.trebleFreqHz,
      trebleQ: state.trebleQ,
      monoDownmix: state.monoDownmix,
      swapChannels: state.swapChannels,
      monoMode: state.monoMode,
      monoBassHz: state.monoBassHz,
      stereoExpander: state.stereoExpander,
      centerFocusDb: state.centerFocusDb,
      crossfeedLevel: state.crossfeedLevel,
      crossfeedPreset: state.crossfeedPreset,
      autoIspHeadroom: state.autoIspHeadroom,
      filterType: filterType,
      filterCutoffNorm: cutoffNorm,
      lowpassFilter: macro.lowpassFilter,
      quality: state.quality,
      selectedAutoEq: state.selectedAutoEq,
      savedPresets: state.savedPresets,
      deviceAssignments: state.deviceAssignments,
    );
    _syncToPlayer();
  }

  // --- Tempo & Tape ---
  void setSpeed(double value) {
    final clamped = value.clamp(0.25, 2.50);
    state = state.copyWith(
      customMode: true,
      speed: clamped,
      pitch: state.tapeVarispeed ? clamped.clamp(0.5, 2.0) : state.pitch,
    );
    _syncToPlayer();
  }

  void setTapeVarispeed(bool enabled) {
    state = state.copyWith(
      customMode: true,
      tapeVarispeed: enabled,
      pitch: enabled ? state.speed.clamp(0.5, 2.0) : state.pitch,
    );
    _syncToPlayer();
  }

  void setTapeWobble(double value) {
    state = state.copyWith(customMode: true, tapeWobble: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  void setVinylCrackle(double value) {
    state =
        state.copyWith(customMode: true, vinylCrackle: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  // --- Pitch Shifter ---
  void setPitch(double value) {
    state = state.copyWith(customMode: true, pitch: value.clamp(0.5, 2.0));
    _syncToPlayer();
  }

  void setPitchSemitones(double semitones) {
    final st = semitones.clamp(-12.0, 12.0);
    final ratio = math.pow(2.0, st / 12.0).toDouble().clamp(0.5, 2.0);
    state = state.copyWith(customMode: true, pitch: ratio);
    _syncToPlayer();
  }

  // --- Convolution Reverb ---
  void setReverbSpace(ReverbSpaceType space) {
    state = state.copyWith(
      customMode: true,
      reverbSpace: space,
      reverbDecay: space.defaultDecaySec,
    );
    _syncToPlayer();
  }

  void setReverbWet(double value) {
    state = state.copyWith(customMode: true, reverbWet: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  void setReverbDecay(double seconds) {
    state =
        state.copyWith(customMode: true, reverbDecay: seconds.clamp(0.3, 8.0));
    _syncToPlayer();
  }

  void setReverbPreDelayMs(double ms) {
    state = state.copyWith(
      customMode: true,
      reverbPreDelayMs: ms.clamp(0.0, 200.0),
    );
    _syncToPlayer();
  }

  void setReverbHfDampingHz(double hz) {
    state = state.copyWith(
      customMode: true,
      reverbHfDampingHz: hz.clamp(800.0, 16000.0),
    );
    _syncToPlayer();
  }

  // --- Stereo Delay ---
  void setDelayPingPong(bool enabled) {
    state = state.copyWith(customMode: true, delayPingPong: enabled);
    _syncToPlayer();
  }

  void setDelayMix(double value) {
    state = state.copyWith(customMode: true, delayMix: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  void setDelayTimeMs(double ms) {
    state =
        state.copyWith(customMode: true, delayTimeMs: ms.clamp(20.0, 1000.0));
    _syncToPlayer();
  }

  void setDelayFeedback(double value) {
    state =
        state.copyWith(customMode: true, delayFeedback: value.clamp(0.0, 0.90));
    _syncToPlayer();
  }

  void setDelayToneHz(double hz) {
    state = state.copyWith(
      customMode: true,
      delayToneHz: hz.clamp(400.0, 14000.0),
    );
    _syncToPlayer();
  }

  // --- Stutter Gate & Auto-Pan ---
  void setStutterShape(StutterShape shape) {
    state = state.copyWith(customMode: true, stutterShape: shape);
    _syncToPlayer();
  }

  void setStutterDepth(double value) {
    state =
        state.copyWith(customMode: true, stutterDepth: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  void setStutterRateHz(double hz) {
    state =
        state.copyWith(customMode: true, stutterRateHz: hz.clamp(0.5, 24.0));
    _syncToPlayer();
  }

  void setAutoPanDepth(double value) {
    state =
        state.copyWith(customMode: true, autoPanDepth: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  void setAutoPanRateHz(double hz) {
    state =
        state.copyWith(customMode: true, autoPanRateHz: hz.clamp(0.1, 10.0));
    _syncToPlayer();
  }

  // --- Saturation, Bitcrusher & Chorus ---
  void setOverdrive(double value) {
    state = state.copyWith(customMode: true, overdrive: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  void setBitcrusher(double value) {
    state = state.copyWith(customMode: true, bitcrusher: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  void setChorusMix(double value) {
    state = state.copyWith(customMode: true, chorusMix: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  void setChorusRateHz(double hz) {
    state = state.copyWith(customMode: true, chorusRateHz: hz.clamp(0.1, 8.0));
    _syncToPlayer();
  }

  // --- Tone Shaper (with Q-Factor & Skift EQ Enable Switch) ---
  void setLoudnessContour(bool enabled) {
    state = state.copyWith(loudnessContour: enabled);
    _syncToPlayer();
  }

  /// BoomBox-exclusive Bass+ sound feature. While enabled, Sound Lab EQ and
  /// Tone (Bass & Treble) edits are locked and the Bass+ acoustic profile is
  /// applied at the DSP bridge.
  void setBoomBoxBassPlus(bool enabled) {
    if (state.boomBoxBassPlus == enabled) return;
    state = state.copyWith(boomBoxBassPlus: enabled);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  /// Selects the BoomBox Bass+ level (Low, Medium, High, X-High, Max).
  void setBoomBoxBassPlusLevel(BoomBoxBassPlusLevel level) {
    if (state.boomBoxBassPlusLevel == level) return;
    state = state.copyWith(boomBoxBassPlusLevel: level);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  /// Isolated BoomBox bass dial offset (0..15 dB). Overlays at the DSP bridge
  /// without mutating global Sound Lab tone, EQ, or saved presets.
  void setBoomBoxBassDb(double db) {
    if (state.boomBoxBassPlus) return;
    final clamped = db.clamp(0.0, 15.0);
    if ((state.boomBoxBassDb - clamped).abs() < 0.001) return;
    state = state.copyWith(boomBoxBassDb: clamped);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setToneEnabled(bool enabled) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      toneEnabled: enabled,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setBassGainDb(double db) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      bassGainDb: db.clamp(0.0, 15.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setBassFreqHz(double hz) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      bassFreqHz: hz.clamp(20.0, 250.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setBassQ(double q) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      bassQ: q.clamp(0.1, 2.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setTrebleGainDb(double db) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      trebleGainDb: db.clamp(0.0, 15.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setTrebleFreqHz(double hz) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      trebleFreqHz: hz.clamp(5000.0, 15000.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setTrebleQ(double q) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      trebleQ: q.clamp(0.1, 2.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  // --- Dynamics Compressor ---
  void applyCompressorPreset(CompressorPreset preset) {
    state = state.copyWith(
      customMode: true,
      compPreset: preset,
      compMix: preset.mix,
      compThresholdDb: preset.thresholdDb,
      compRatio: preset.ratio,
      compMakeupDb: preset.makeupDb,
      compAttackMs: preset.attackMs,
      compReleaseMs: preset.releaseMs,
    );
    _syncToPlayer();
  }

  void setCompMix(double value) {
    state = state.copyWith(customMode: true, compMix: value.clamp(0.0, 1.0));
    _syncToPlayer();
  }

  void setCompThresholdDb(double db) {
    state = state.copyWith(
      customMode: true,
      compThresholdDb: db.clamp(-45.0, 0.0),
    );
    _syncToPlayer();
  }

  void setCompRatio(double ratio) {
    state = state.copyWith(customMode: true, compRatio: ratio.clamp(1.5, 20.0));
    _syncToPlayer();
  }

  void setCompMakeupDb(double db) {
    state = state.copyWith(customMode: true, compMakeupDb: db.clamp(0.0, 15.0));
    _syncToPlayer();
  }

  void setCompAttackMs(double ms) {
    state =
        state.copyWith(customMode: true, compAttackMs: ms.clamp(1.0, 100.0));
    _syncToPlayer();
  }

  void setCompReleaseMs(double ms) {
    state = state.copyWith(
      customMode: true,
      compReleaseMs: ms.clamp(30.0, 600.0),
    );
    _syncToPlayer();
  }

  // --- Spatial & Binaural 8D ---
  void toggleSpatial8d(bool enabled) {
    state = state.copyWith(customMode: true, spatial8d: enabled);
    _syncToPlayer();
  }

  void setStereoPan(double pan) {
    state = state.copyWith(customMode: true, stereoPan: pan.clamp(-1.0, 1.0));
    _syncToPlayer();
  }

  void setStereoWidth(double width) {
    state =
        state.copyWith(customMode: true, stereoWidth: width.clamp(0.0, 2.0));
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setOrbit8dSpeedHz(double hz) {
    state =
        state.copyWith(customMode: true, orbit8dSpeedHz: hz.clamp(0.05, 1.50));
    _syncToPlayer();
  }

  void setMonoDownmix(bool enabled) {
    state = state.copyWith(customMode: true, monoDownmix: enabled);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setSwapChannels(bool enabled) {
    state = state.copyWith(customMode: true, swapChannels: enabled);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setMonoMode(MonoMixMode mode) {
    state = state.copyWith(customMode: true, monoMode: mode);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setMonoBassHz(double hz) {
    final safe = hz < 55.0 ? 0.0 : hz.clamp(60.0, 300.0);
    state = state.copyWith(customMode: true, monoBassHz: safe);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setStereoExpander(double amount) {
    state = state.copyWith(
      customMode: true,
      stereoExpander: amount.clamp(0.0, 1.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setCenterFocusDb(double db) {
    state = state.copyWith(
      customMode: true,
      centerFocusDb: db.clamp(-6.0, 6.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setCrossfeedLevel(double level) {
    state = state.copyWith(
      customMode: true,
      crossfeedLevel: level.clamp(0.0, 1.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setCrossfeedPreset(String preset) {
    final normalized = switch (preset.trim().toLowerCase()) {
      'cmoy' => 'cmoy',
      'jmeier' => 'jmeier',
      _ => 'default',
    };
    state = state.copyWith(
      customMode: true,
      crossfeedPreset: normalized,
      crossfeedLevel:
          state.crossfeedLevel <= 0.01 ? 0.65 : state.crossfeedLevel,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setAutoIspHeadroom(bool enabled) {
    state = state.copyWith(
      customMode: true,
      autoIspHeadroom: enabled,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  /// Selects a pre-EQ Spatial Audio Service (Dolby Atmos, Dolby Resonance,
  /// Dirac Live, DTS:X, Meridian, THX, Sony 360RA, Apple Spatial HRTF,
  /// Auro-3D, IMAX Enhanced, Waves Nx, BBE Sonic Maximizer, or Off).
  void setSpatialAudioService(SpatialAudioService service) {
    if (state.spatialAudioService == service) return;
    state = state.copyWith(
      spatialAudioService: service,
      masterBypass:
          service != SpatialAudioService.off ? false : state.masterBypass,
    );
    unawaited(_persistAudioServices(service));
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  Future<void> _persistAudioServices(
    SpatialAudioService service,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSpatialAudioServiceKey, service.id);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  /// One-tap studio soundstage & StereoX presets.
  void applySpatialStagePreset(String presetId) {
    switch (presetId) {
      case 'wide_stereox':
        state = state.copyWith(
          customMode: true,
          monoDownmix: false,
          spatial8d: false,
          stereoWidth: 1.38,
          stereoExpander: 0.58,
          monoBassHz: 120.0,
          centerFocusDb: 1.0,
          crossfeedLevel: 0.0,
        );
      case 'concert_stage':
        state = state.copyWith(
          customMode: true,
          monoDownmix: false,
          spatial8d: false,
          stereoWidth: 1.65,
          stereoExpander: 0.85,
          monoBassHz: 140.0,
          centerFocusDb: 1.5,
          crossfeedLevel: 0.15,
        );
      case 'studio_crossfeed':
        state = state.copyWith(
          customMode: true,
          monoDownmix: false,
          spatial8d: false,
          stereoWidth: 1.05,
          stereoExpander: 0.15,
          monoBassHz: 90.0,
          centerFocusDb: 0.0,
          crossfeedLevel: 0.55,
        );
      case 'club_mono':
        state = state.copyWith(
          customMode: true,
          monoDownmix: true,
          monoMode: MonoMixMode.sum,
          spatial8d: false,
          stereoExpander: 0.0,
          crossfeedLevel: 0.0,
        );
      default:
        resetSpatialModule();
        return;
    }
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  // --- Skift EQ-Grade Graphic (5/10/15/31) + Parametric (64) EQ, Preamp, Limiter & Filter ---
  void setEqEnabled(bool enabled) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(eqEnabled: enabled);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setEqMode(EqMode mode) {
    if (state.boomBoxBassPlus) return;
    if (state.eqMode == mode) return;
    if (mode == EqMode.parametric) {
      final hasPeqActivity =
          state.parametricBands.any((b) => b.isAudiblyActive) ||
              state.preampDb.abs() >= 0.05;
      state = state.copyWith(
        eqMode: mode,
        isEqCustom: hasPeqActivity,
        clearActiveSavedPreset: true,
      );
    } else {
      final hasGraphicActivity =
          state.activeGraphicGains.any((g) => g.abs() >= 0.05) ||
              state.preampDb.abs() >= 0.05;
      final staysOnBuiltIn = !state.isEqCustom &&
          state.activeSavedPresetId == null &&
          (!hasGraphicActivity
              ? state.eqPreset == EqPreset.flat
              : _graphicMatchesPreset(state.eqBands, state.eqPreset));
      state = state.copyWith(
        eqMode: mode,
        eqPreset: (!hasGraphicActivity && !staysOnBuiltIn)
            ? EqPreset.flat
            : state.eqPreset,
        isEqCustom: hasGraphicActivity && !staysOnBuiltIn,
        clearActiveSavedPreset: true,
      );
    }
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  bool _graphicMatchesPreset(List<double> bands10, EqPreset preset) {
    if (bands10.length != preset.gains.length) return false;
    for (var i = 0; i < bands10.length; i++) {
      if ((bands10[i] - preset.gains[i]).abs() > 0.08) return false;
    }
    return true;
  }

  void setLabOptions(SoundLabOptions options) {
    state = state.copyWith(lab: options);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setGraphicBandCount(int bandCount, {bool custom = false}) {
    if (state.boomBoxBassPlus) return;
    if (!GraphicEqLayouts.validCount(bandCount)) return;
    if (state.graphicBandCount == bandCount &&
        state.lab.graphicCustom == custom) return;
    final lab = state.lab.copyWith(graphicCustom: custom);
    final centers = lab.centers(GraphicEqLayouts.freqsForCount(bandCount));
    final source = state.graphicSource ??
        (centers: state.graphicCenters, gains: state.activeGraphicGains);
    final resampled = listEquals(source.centers, centers)
        ? source.gains
        : GraphicEqLayouts.resampleCurve(
            sourceFreqs: source.centers,
            sourceGains: source.gains,
            targetFreqs: centers,
          );
    final eq10 = bandCount == 10
        ? resampled
        : GraphicEqLayouts.resampleCurve(
            sourceFreqs: centers,
            sourceGains: resampled,
            targetFreqs: GraphicEqLayouts.freqs10,
          );
    state = state.copyWith(
      eqMode: EqMode.graphic,
      lab: lab,
      graphicBandCount: bandCount,
      graphicSource: source,
      graphicBands: resampled,
      eqBands: eq10,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void applyEqPreset(EqPreset preset) {
    if (state.boomBoxBassPlus) return;
    final targetFreqs = state.graphicCenters;
    final resampled = state.graphicBandCount == 10
        ? List<double>.from(preset.gains)
        : GraphicEqLayouts.resampleCurve(
            sourceFreqs: GraphicEqLayouts.freqs10,
            sourceGains: preset.gains,
            targetFreqs: targetFreqs,
          );
    final defaults = AudioFxState();
    state = state.copyWith(
      eqEnabled: true,
      eqMode: EqMode.graphic,
      eqPreset: preset,
      isEqCustom: false,
      clearActiveSavedPreset: true,
      eqBands: List<double>.from(preset.gains),
      graphicBands: resampled,
      toneEnabled: preset.toneEnabled ?? defaults.toneEnabled,
      bassGainDb: preset.bassGainDb ?? defaults.bassGainDb,
      trebleGainDb: preset.trebleGainDb ?? defaults.trebleGainDb,
      bassFreqHz: preset.bassFreqHz ?? defaults.bassFreqHz,
      bassQ: preset.bassQ ?? defaults.bassQ,
      trebleFreqHz: preset.trebleFreqHz ?? defaults.trebleFreqHz,
      trebleQ: preset.trebleQ ?? defaults.trebleQ,
      preampDb: preset.preampDb ?? defaults.preampDb,
      autoPreamp: preset.autoPreamp ?? defaults.autoPreamp,
      limiterEnabled: preset.limiterEnabled ?? defaults.limiterEnabled,
      limiterThresholdDb: preset.limiterThresholdDb ?? defaults.limiterThresholdDb,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setEqBand(int index, double gainDb) {
    if (state.boomBoxBassPlus) return;
    if (index < 0 || index >= 10) return;
    final next = List<double>.from(state.eqBands);
    next[index] = gainDb.clamp(-15.0, 15.0);
    final nextGraphic = state.graphicBandCount == 10
        ? next
        : GraphicEqLayouts.resampleCurve(
            sourceFreqs: GraphicEqLayouts.freqs10,
            sourceGains: next,
            targetFreqs: state.graphicCenters,
          );
    state = state.copyWith(
      eqEnabled: true,
      isEqCustom: true,
      clearActiveSavedPreset: true,
      eqBands: next,
      graphicBands: nextGraphic,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setGraphicBand(int index, double gainDb) {
    if (state.boomBoxBassPlus) return;
    final count = state.graphicBandCount;
    if (index < 0 || index >= count) return;
    if (count == 10) {
      setEqBand(index, gainDb);
      return;
    }
    final next = List<double>.from(state.activeGraphicGains);
    next[index] = gainDb.clamp(-15.0, 15.0);
    final eq10 = GraphicEqLayouts.resampleCurve(
      sourceFreqs: state.graphicCenters,
      sourceGains: next,
      targetFreqs: GraphicEqLayouts.freqs10,
    );
    state = state.copyWith(
      eqEnabled: true,
      isEqCustom: true,
      clearActiveSavedPreset: true,
      graphicBands: next,
      eqBands: eq10,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void addParametricBand({
    ParametricFilterType type = ParametricFilterType.peaking,
    double freqHz = 1000.0,
    double gainDb = 0.0,
    double q = 1.5,
    EqChannel channel = EqChannel.stereo,
  }) {
    if (state.boomBoxBassPlus) return;
    if (state.parametricBands.length >= 64) return;
    final id = 'peq_${DateTime.now().microsecondsSinceEpoch}';
    final next = [
      ...state.parametricBands,
      ParametricEqBand(
        id: id,
        type: type,
        freqHz: freqHz.clamp(20.0, 24000.0),
        gainDb: gainDb.clamp(-15.0, 15.0),
        q: q.clamp(0.1, 12.0),
        channel: channel,
      ),
    ];
    state = state.copyWith(
      eqEnabled: true,
      eqMode: EqMode.parametric,
      isEqCustom: true,
      clearActiveSavedPreset: true,
      parametricBands: next,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void updateParametricBand(String id, ParametricEqBand updated) {
    if (state.boomBoxBassPlus) return;
    final next = state.parametricBands
        .map((b) => b.id == id ? updated : b)
        .toList(growable: false);
    state = state.copyWith(
      eqEnabled: true,
      isEqCustom: true,
      clearActiveSavedPreset: true,
      parametricBands: next,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void toggleParametricBand(String id) {
    if (state.boomBoxBassPlus) return;
    final next = state.parametricBands
        .map((b) => b.id == id ? b.copyWith(enabled: !b.enabled) : b)
        .toList(growable: false);
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      parametricBands: next,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void removeParametricBand(String id) {
    if (state.boomBoxBassPlus) return;
    if (state.parametricBands.length <= 1) return;
    final next =
        state.parametricBands.where((b) => b.id != id).toList(growable: false);
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      parametricBands: next,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void resetParametricBands() {
    state = state.copyWith(
      isEqCustom: false,
      clearActiveSavedPreset: true,
      parametricBands: ParametricEqBand.defaultBands,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  /// Converts the active Graphic EQ curve (5/10/15/31 bands) into editable
  /// Parametric EQ bands so users can fine-tune exact frequency & Q.
  void convertGraphicToParametric() {
    final freqs = state.graphicCenters;
    final gains = state.activeGraphicGains;
    final q = GraphicEqLayouts.qForCount(state.graphicBandCount);
    final converted = <ParametricEqBand>[];
    for (var i = 0; i < math.min(freqs.length, gains.length); i++) {
      if (gains[i].abs() >= 0.1 || freqs.length <= 10) {
        converted.add(
          ParametricEqBand(
            id: 'conv_${i}_${freqs[i].round()}',
            type: ParametricFilterType.peaking,
            freqHz: freqs[i],
            gainDb: gains[i],
            q: q,
          ),
        );
      }
    }
    state = state.copyWith(
      eqEnabled: true,
      eqMode: EqMode.parametric,
      isEqCustom: true,
      clearActiveSavedPreset: true,
      parametricBands: converted.isNotEmpty
          ? converted.take(64).toList(growable: false)
          : ParametricEqBand.defaultBands,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setPreampDb(double db) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      autoPreamp: false,
      preampDb: db.clamp(-24.0, 24.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setAutoPreamp(bool enabled) {
    if (state.boomBoxBassPlus) return;
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      autoPreamp: enabled,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setLimiterEnabled(bool enabled) {
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      limiterEnabled: enabled,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setLimiterThresholdDb(double db) {
    state = state.copyWith(
      isEqCustom: true,
      clearActiveSavedPreset: true,
      limiterEnabled: true,
      limiterThresholdDb: db.clamp(-24.0, 0.0),
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  /// Exports Skift's entire Equalizer configuration (active EQ/Tone/Bass/
  /// Treble/Preamp/Limiter/Lab/Stereo/AutoEQ + all saved presets + device rules).
  String exportFullEqualizerJson() => SkiftEqCodec.exportFullEqualizerJson(
        state,
        globalAssignment: _global,
      );

  /// Restores an entire Equalizer settings backup exported by
  /// [exportFullEqualizerJson].
  Future<void> importFullEqualizerSettings(
    SkiftEqualizerBackup backup, {
    bool replacePresets = false,
  }) async {
    final mergedPresets = <CustomFxPreset>[];
    if (replacePresets) {
      mergedPresets.addAll(backup.savedPresets);
    } else {
      final seenIds = <String>{};
      final seenNames = <String>{};
      for (final p in backup.savedPresets) {
        final keyName = p.name.trim().toLowerCase();
        if (keyName.isEmpty) continue;
        if (seenIds.add(p.id) && seenNames.add(keyName)) {
          mergedPresets.add(p);
        }
      }
      for (final p in state.savedPresets) {
        final keyName = p.name.trim().toLowerCase();
        if (seenIds.add(p.id) && seenNames.add(keyName)) {
          mergedPresets.add(p);
        }
      }
    }
    final cappedPresets = mergedPresets.take(64).toList();
    final c = backup.current;
    final count = GraphicEqLayouts.validCount(c.graphicBandCount)
        ? c.graphicBandCount
        : 10;
    final graphicBands =
        (c.graphicBands != null && c.graphicBands!.length == count)
            ? List<double>.from(c.graphicBands!)
            : (count == 10
                ? List<double>.from(c.eqBands)
                : GraphicEqLayouts.resampleCurve(
                    sourceFreqs: GraphicEqLayouts.freqs10,
                    sourceGains: c.eqBands,
                    targetFreqs:
                        c.lab.centers(GraphicEqLayouts.freqsForCount(count)),
                  ));
    final eq10 = count == 10
        ? List<double>.from(graphicBands)
        : GraphicEqLayouts.resampleCurve(
            sourceFreqs: c.lab.centers(GraphicEqLayouts.freqsForCount(count)),
            sourceGains: graphicBands,
            targetFreqs: GraphicEqLayouts.freqs10,
          );
    final matchedSaved = cappedPresets
        .where(
            (p) => p.id == c.id || p.name.toLowerCase() == c.name.toLowerCase())
        .firstOrNull;
    final nextAssignments = <String, DeviceEqAssignment>{
      ...state.deviceAssignments,
      ...backup.deviceAssignments,
    };
    if (backup.globalAssignment != null) {
      _global = backup.globalAssignment;
    }

    final preserveMacroLowpass =
        !state.customMode && state.activeMacro.lowpassFilter;
    state = state.copyWith(
      masterBypass: false,
      eqEnabled: c.eqEnabled,
      toneEnabled: c.toneEnabled,
      autoEqEnabled: c.autoEqEnabled,
      selectedAutoEq: c.autoEq,
      clearAutoEq: c.autoEq == null,
      eqMode: c.eqMode,
      isEqCustom: matchedSaved == null,
      activeSavedPresetId: matchedSaved?.id,
      clearActiveSavedPreset: matchedSaved == null,
      graphicBandCount: count,
      graphicBands: graphicBands,
      eqBands: eq10,
      parametricBands: c.parametricBands.isNotEmpty
          ? List<ParametricEqBand>.from(c.parametricBands)
          : state.parametricBands,
      lab: c.lab,
      presetSource: c.presetSource,
      clearPresetSource: c.presetSource == null,
      preampDb: c.preampDb,
      autoPreamp: c.autoPreamp,
      limiterEnabled: c.limiterEnabled,
      limiterThresholdDb: c.limiterThresholdDb,
      bassGainDb: c.bassGainDb,
      bassFreqHz: c.bassFreqHz,
      bassQ: c.bassQ,
      trebleGainDb: c.trebleGainDb,
      trebleFreqHz: c.trebleFreqHz,
      trebleQ: c.trebleQ,
      stereoPan: c.stereoPan,
      stereoWidth: state.spatial8d ? state.stereoWidth : c.stereoWidth,
      monoDownmix: c.monoDownmix,
      swapChannels: c.swapChannels,
      monoMode: c.monoMode,
      monoBassHz: c.monoBassHz,
      stereoExpander: c.stereoExpander,
      centerFocusDb: c.centerFocusDb,
      crossfeedLevel: c.crossfeedLevel,
      crossfeedPreset: c.crossfeedPreset,
      autoIspHeadroom: c.autoIspHeadroom,
      filterType: preserveMacroLowpass ? state.filterType : c.filterType,
      filterCutoffNorm:
          preserveMacroLowpass ? state.filterCutoffNorm : c.filterCutoffNorm,
      filterResonanceQ:
          preserveMacroLowpass ? state.filterResonanceQ : c.filterResonanceQ,
      lowpassFilter: preserveMacroLowpass
          ? state.lowpassFilter
          : c.filterType == SweepFilterType.lowpass,
      savedPresets: cappedPresets,
      deviceAssignments: nextAssignments,
    );

    await _persistPresets(cappedPresets);
    await _persistDeviceAssignments(nextAssignments);
    await _persistActiveAutoEq(c.autoEq);
    unawaited(_persistSkiftEqSettings());
    await _publishRules();
    _syncToPlayer();
  }

  /// Imports all presets from a multi-preset Skift EQ `.json` file into saved
  /// presets and activates the first one.
  Future<void> importMultiplePresets(
    List<ImportedEqPreset> presets,
  ) async {
    if (presets.isEmpty) return;
    for (var i = presets.length - 1; i >= 0; i--) {
      await applyImportedPreset(presets[i], alsoSavePreset: true);
    }
  }

  /// Applies an imported **Skift Sound Lab `.json`** or **EqualizerAPO `.txt`**
  /// preset directly into the live DSP engine and optionally saves it to presets.
  Future<void> applyImportedPreset(
    ImportedEqPreset imported, {
    bool alsoSavePreset = true,
  }) async {
    final nextToneEnabled = imported.toneEnabled ??
        ((imported.bassGainDb != null || imported.trebleGainDb != null)
            ? true
            : state.toneEnabled);
    final nextLab = imported.lab ??
        (imported.requiresParametricRouting
            ? state.lab
            : state.lab.copyWith(graphicCustom: false));
    if (imported.requiresParametricRouting) {
      state = state.copyWith(
        masterBypass: false,
        eqEnabled: imported.eqEnabled ?? true,
        eqMode: EqMode.parametric,
        isEqCustom: true,
        clearActiveSavedPreset: true,
        parametricBands: imported.parametricBands,
        lab: nextLab,
        presetSource: imported.source,
        clearPresetSource: imported.source == null,
        preampDb: imported.preampDb,
        autoPreamp: imported.autoPreamp ?? false,
        limiterEnabled: imported.limiterEnabled ?? state.limiterEnabled,
        limiterThresholdDb:
            imported.limiterThresholdDb ?? state.limiterThresholdDb,
        toneEnabled: nextToneEnabled,
        bassGainDb: imported.bassGainDb ?? state.bassGainDb,
        bassFreqHz: imported.bassFreqHz ?? state.bassFreqHz,
        bassQ: imported.bassQ ?? state.bassQ,
        trebleGainDb: imported.trebleGainDb ?? state.trebleGainDb,
        trebleFreqHz: imported.trebleFreqHz ?? state.trebleFreqHz,
        trebleQ: imported.trebleQ ?? state.trebleQ,
        autoEqEnabled: imported.autoEqEnabled ?? state.autoEqEnabled,
        selectedAutoEq: imported.autoEq ?? state.selectedAutoEq,
        stereoPan: imported.stereoPan ?? state.stereoPan,
        stereoWidth: state.spatial8d
            ? state.stereoWidth
            : (imported.stereoWidth ?? state.stereoWidth),
        monoDownmix: imported.monoDownmix ?? state.monoDownmix,
        swapChannels: imported.swapChannels ?? state.swapChannels,
        monoMode: imported.monoMode ?? state.monoMode,
        monoBassHz: imported.monoBassHz ?? state.monoBassHz,
        stereoExpander: imported.stereoExpander ?? state.stereoExpander,
        centerFocusDb: imported.centerFocusDb ?? state.centerFocusDb,
        crossfeedLevel: imported.crossfeedLevel ?? state.crossfeedLevel,
        crossfeedPreset: imported.crossfeedPreset ?? state.crossfeedPreset,
        autoIspHeadroom: imported.autoIspHeadroom ?? state.autoIspHeadroom,
      );
    } else {
      final count = GraphicEqLayouts.validCount(imported.graphicBandCount)
          ? imported.graphicBandCount
          : 10;
      final freqs = nextLab.centers(GraphicEqLayouts.freqsForCount(count));
      final bands = imported.graphicBands.length == count
          ? imported.graphicBands
          : List<double>.filled(count, 0.0);
      final eq10 = count == 10
          ? bands
          : GraphicEqLayouts.resampleCurve(
              sourceFreqs: freqs,
              sourceGains: bands,
              targetFreqs: GraphicEqLayouts.freqs10,
            );
      state = state.copyWith(
        masterBypass: false,
        eqEnabled: imported.eqEnabled ?? true,
        eqMode: EqMode.graphic,
        isEqCustom: true,
        clearActiveSavedPreset: true,
        lab: nextLab,
        graphicBandCount: count,
        graphicBands: bands,
        eqBands: eq10,
        presetSource: imported.source,
        clearPresetSource: imported.source == null,
        preampDb: imported.preampDb,
        autoPreamp: imported.autoPreamp ?? false,
        limiterEnabled: imported.limiterEnabled ?? state.limiterEnabled,
        limiterThresholdDb:
            imported.limiterThresholdDb ?? state.limiterThresholdDb,
        toneEnabled: nextToneEnabled,
        bassGainDb: imported.bassGainDb ?? state.bassGainDb,
        bassFreqHz: imported.bassFreqHz ?? state.bassFreqHz,
        bassQ: imported.bassQ ?? state.bassQ,
        trebleGainDb: imported.trebleGainDb ?? state.trebleGainDb,
        trebleFreqHz: imported.trebleFreqHz ?? state.trebleFreqHz,
        trebleQ: imported.trebleQ ?? state.trebleQ,
        autoEqEnabled: imported.autoEqEnabled ?? state.autoEqEnabled,
        selectedAutoEq: imported.autoEq ?? state.selectedAutoEq,
        stereoPan: imported.stereoPan ?? state.stereoPan,
        stereoWidth: state.spatial8d
            ? state.stereoWidth
            : (imported.stereoWidth ?? state.stereoWidth),
        monoDownmix: imported.monoDownmix ?? state.monoDownmix,
        swapChannels: imported.swapChannels ?? state.swapChannels,
        monoMode: imported.monoMode ?? state.monoMode,
        monoBassHz: imported.monoBassHz ?? state.monoBassHz,
        stereoExpander: imported.stereoExpander ?? state.stereoExpander,
        centerFocusDb: imported.centerFocusDb ?? state.centerFocusDb,
        crossfeedLevel: imported.crossfeedLevel ?? state.crossfeedLevel,
        crossfeedPreset: imported.crossfeedPreset ?? state.crossfeedPreset,
        autoIspHeadroom: imported.autoIspHeadroom ?? state.autoIspHeadroom,
      );
    }
    if (imported.autoEq != null) {
      unawaited(_persistActiveAutoEq(imported.autoEq));
    }
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
    if (alsoSavePreset) {
      await saveCustomPreset(imported.name);
    }
  }

  DeviceEqAssignment _capture(
    String key,
    String label,
    String kind, [
    String? name,
    double? stereoWidth,
  ]) =>
      DeviceEqAssignment(
        deviceKey: key,
        deviceLabel: label,
        deviceKind: kind,
        stereoWidth: stereoWidth,
        presetName: name ?? state.activeEqPresetLabel,
        toneEnabled: state.toneEnabled,
        eqEnabled: state.eqEnabled,
        autoEqEnabled: state.autoEqEnabled,
        eqMode: state.eqMode,
        graphicBandCount: state.graphicBandCount,
        graphicBands: List<double>.from(state.activeGraphicGains),
        parametricBands: List<ParametricEqBand>.from(state.parametricBands),
        lab: state.lab,
        presetSource: state.presetSource,
        preampDb: state.preampDb,
        autoPreamp: state.autoPreamp,
        limiterEnabled: state.limiterEnabled,
        limiterThresholdDb: state.limiterThresholdDb,
        bassGainDb: state.bassGainDb,
        bassFreqHz: state.bassFreqHz,
        bassQ: state.bassQ,
        trebleGainDb: state.trebleGainDb,
        trebleFreqHz: state.trebleFreqHz,
        trebleQ: state.trebleQ,
        autoEq: state.selectedAutoEq,
      );

  String _fingerprint() => jsonEncode(
        _capture('draft', '', '', '',
                _global?.stereoWidth == null ? null : state.stereoWidth)
            .toJson(),
      );
  Map<String, dynamic> _payload(AudioFxState fx, {bool width = false}) {
    final data = SkiftSoundLabDsp.serializeParams(fx, isLiveTrack: false);
    // Regular EQ rules leave the creative stereo control independent.
    if (!width) data.remove('stereoWidth');
    return data;
  }

  Map<String, dynamic> _rulePayload(DeviceEqAssignment assignment) =>
      _payload(_withAssignment(assignment),
          width: assignment.stereoWidth != null);

  Future<void> _publishRules({bool resume = false}) async {
    if (!mounted) return;
    final rules = <String, dynamic>{
      if (_global != null) 'global': _rulePayload(_global!),
      for (final item in state.deviceAssignments.entries)
        item.key: _rulePayload(item.value),
    };
    await SoundLabPresets.send('replace', {'rules': rules, 'resume': resume});
  }

  Future<void> assignCurrentEqToDevice(
    AudioOutputDevice device, {
    String? presetName,
  }) =>
      _saveRule(
        _capture(
          deviceKeyForOutput(device),
          device.name,
          device.kind.name,
          presetName,
        ),
      );

  Future<void> assignCurrentEqToSong(String id, {String? presetName}) {
    if (id.trim().isEmpty) throw ArgumentError.value(id);
    return _saveRule(_capture('song:$id', id, 'song', presetName));
  }

  Future<void> assignCurrentEqToOutputType(
    AudioOutputDeviceKind kind, {
    String? presetName,
  }) =>
      _saveRule(_capture(kind.name, kind.name, kind.name, presetName));

  Future<void> saveGlobalDefault({String? presetName}) =>
      _saveRule(_capture('global', 'Default', 'global', presetName));

  Future<void> _saveRule(DeviceEqAssignment a) async {
    _global ??= _capture('global', 'Default', 'global');
    if (a.deviceKey == 'global') {
      _global = a;
    } else {
      state = state.copyWith(
        deviceAssignments: {...state.deviceAssignments, a.deviceKey: a},
      );
    }
    _clearDraft();
    await _publishRules(resume: true);
    if (mounted) await _persistDeviceAssignments(state.deviceAssignments);
  }

  Future<void> removeDeviceAssignment(String deviceKey) async {
    if (!state.deviceAssignments.containsKey(deviceKey)) return;
    final updated =
        Map<String, DeviceEqAssignment>.from(state.deviceAssignments)
          ..remove(deviceKey);
    state = state.copyWith(deviceAssignments: updated);
    await _publishRules();
    await _persistDeviceAssignments(updated);
  }

  Timer? _draftTimer;
  void _clearDraft() {
    _preview = null;
    _dirty = false;
    _signature = _fingerprint();
    _draftTimer?.cancel();
    unawaited(
      SharedPreferences.getInstance().then((prefs) => prefs.remove(_draftKey)),
    );
  }

  Future<void> resumeAutoAssignment() async {
    _clearDraft();
    await SoundLabPresets.send('resume');
  }

  void _selected(String? key) {
    if (!mounted || _dirty || _preview != null || key == null) return;
    final assignment = key == 'global' ? _global : state.deviceAssignments[key];
    if (assignment == null) return;
    state = _withAssignment(assignment);
    _signature = _fingerprint();
  }

  bool applyDeviceAssignmentIfMatched(AudioOutputDevice device) {
    final assignment = state.deviceAssignments[deviceKeyForOutput(device)] ??
        state.deviceAssignments[device.kind.name] ??
        _global;
    if (assignment == null || _dirty || _preview != null) return false;
    _selected(assignment.deviceKey);
    _syncToPlayer();
    return true;
  }

  AudioFxState _withAssignment(DeviceEqAssignment assignment) {
    final count = assignment.graphicBandCount;
    final eq10 = count == 10
        ? List<double>.from(assignment.graphicBands)
        : GraphicEqLayouts.resampleCurve(
            sourceFreqs:
                assignment.lab.centers(GraphicEqLayouts.freqsForCount(count)),
            sourceGains: assignment.graphicBands,
            targetFreqs: GraphicEqLayouts.freqs10,
          );
    CustomFxPreset? matchedSaved;
    for (final p in state.savedPresets) {
      if (p.name.toLowerCase() == assignment.presetName.toLowerCase()) {
        matchedSaved = p;
        break;
      }
    }
    final isFlatAssignment = assignment.eqMode == EqMode.graphic &&
        assignment.graphicBands.every((g) => g.abs() < 0.05) &&
        assignment.preampDb.abs() < 0.05;
    return state.copyWith(
      stereoWidth: assignment.stereoWidth,
      eqEnabled: assignment.eqEnabled,
      toneEnabled: assignment.toneEnabled,
      autoEqEnabled: assignment.autoEqEnabled,
      eqMode: assignment.eqMode,
      eqPreset: isFlatAssignment ? EqPreset.flat : state.eqPreset,
      isEqCustom: matchedSaved == null && !isFlatAssignment,
      activeSavedPresetId: matchedSaved?.id,
      clearActiveSavedPreset: matchedSaved == null,
      graphicBandCount: count,
      graphicBands: List<double>.from(assignment.graphicBands),
      eqBands: eq10,
      parametricBands: List<ParametricEqBand>.from(assignment.parametricBands),
      lab: assignment.lab,
      presetSource: assignment.presetSource,
      clearPresetSource: assignment.presetSource == null,
      preampDb: assignment.preampDb,
      autoPreamp: assignment.autoPreamp,
      limiterEnabled: assignment.limiterEnabled,
      limiterThresholdDb: assignment.limiterThresholdDb,
      bassGainDb: assignment.bassGainDb,
      bassFreqHz: assignment.bassFreqHz,
      bassQ: assignment.bassQ,
      trebleGainDb: assignment.trebleGainDb,
      trebleFreqHz: assignment.trebleFreqHz,
      trebleQ: assignment.trebleQ,
      selectedAutoEq: assignment.autoEq,
      clearAutoEq: assignment.autoEq == null,
    );
  }

  void resetEq() {
    if (state.boomBoxBassPlus) return;
    applyEqPreset(EqPreset.flat);
    state = state.copyWith(
      preampDb: 0.0,
      autoPreamp: false,
      parametricBands: ParametricEqBand.defaultBands,
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void setFilterType(SweepFilterType type) {
    state = state.copyWith(
      customMode: true,
      filterType: type,
      lowpassFilter: type == SweepFilterType.lowpass,
    );
    _syncToPlayer();
  }

  void setFilterCutoffNorm(double norm) {
    state = state.copyWith(
      customMode: true,
      filterCutoffNorm: norm.clamp(0.0, 1.0),
    );
    _syncToPlayer();
  }

  void setFilterResonanceQ(double q) {
    state =
        state.copyWith(customMode: true, filterResonanceQ: q.clamp(0.5, 18.0));
    _syncToPlayer();
  }

  // --- Custom User Presets ---
  Future<void> saveCustomPreset(
    String rawName, {
    bool reportFailure = false,
    DeviceEqAssignment? beforeTuning,
    DeviceEqAssignment? previousDeviceRule,
  }) async {
    final name = rawName.trim();
    if (name.isEmpty) return;
    final lowerName = name.toLowerCase();
    CustomFxPreset? existing;
    for (final p in state.savedPresets) {
      if (p.name.toLowerCase() == lowerName) {
        existing = p;
        break;
      }
    }
    final presetId =
        existing?.id ?? 'fx_${DateTime.now().millisecondsSinceEpoch}';
    final preservedSource = state.presetSource != null &&
            SkiftEqCodec.parseAny(state.presetSource!)
                .where((p) => p.matches(state))
                .isNotEmpty
        ? state.presetSource
        : null;
    final preset = CustomFxPreset(
      beforeTuning: beforeTuning,
      previousDeviceRule: previousDeviceRule,
      id: presetId,
      name: name,
      speed: state.speed,
      pitch: state.pitch,
      tapeVarispeed: state.tapeVarispeed,
      tapeWobble: state.tapeWobble,
      vinylCrackle: state.vinylCrackle,
      reverbSpace: state.reverbSpace,
      reverbWet: state.reverbWet,
      reverbDecay: state.reverbDecay,
      reverbPreDelayMs: state.reverbPreDelayMs,
      reverbHfDampingHz: state.reverbHfDampingHz,
      delayPingPong: state.delayPingPong,
      delayMix: state.delayMix,
      delayTimeMs: state.delayTimeMs,
      delayFeedback: state.delayFeedback,
      delayToneHz: state.delayToneHz,
      stutterShape: state.stutterShape,
      stutterDepth: state.stutterDepth,
      stutterRateHz: state.stutterRateHz,
      autoPanDepth: state.autoPanDepth,
      autoPanRateHz: state.autoPanRateHz,
      bassGainDb: state.bassGainDb,
      bassFreqHz: state.bassFreqHz,
      trebleGainDb: state.trebleGainDb,
      trebleFreqHz: state.trebleFreqHz,
      spatial8d: state.spatial8d,
      stereoPan: state.stereoPan,
      orbit8dSpeedHz: state.orbit8dSpeedHz,
      eqEnabled: state.eqEnabled,
      toneEnabled: state.toneEnabled,
      autoEqEnabled: state.autoEqEnabled,
      autoEq: state.selectedAutoEq,
      eqBands: List<double>.from(state.eqBands),
      filterType: state.filterType,
      filterCutoffNorm: state.filterCutoffNorm,
      overdrive: state.overdrive,
      bitcrusher: state.bitcrusher,
      chorusMix: state.chorusMix,
      chorusRateHz: state.chorusRateHz,
      compPreset: state.compPreset,
      compMix: state.compMix,
      compThresholdDb: state.compThresholdDb,
      compRatio: state.compRatio,
      compMakeupDb: state.compMakeupDb,
      compAttackMs: state.compAttackMs,
      compReleaseMs: state.compReleaseMs,
      stereoWidth: state.stereoWidth,
      filterResonanceQ: state.filterResonanceQ,
      eqMode: state.eqMode,
      graphicBandCount: state.graphicBandCount,
      graphicBands: List<double>.from(state.activeGraphicGains),
      parametricBands: List<ParametricEqBand>.from(state.parametricBands),
      lab: state.lab,
      presetSource: preservedSource,
      preampDb: state.preampDb,
      autoPreamp: state.autoPreamp,
      limiterEnabled: state.limiterEnabled,
      limiterThresholdDb: state.limiterThresholdDb,
      bassQ: state.bassQ,
      trebleQ: state.trebleQ,
      monoDownmix: state.monoDownmix,
      swapChannels: state.swapChannels,
      monoMode: state.monoMode,
      monoBassHz: state.monoBassHz,
      stereoExpander: state.stereoExpander,
      centerFocusDb: state.centerFocusDb,
      crossfeedLevel: state.crossfeedLevel,
      crossfeedPreset: state.crossfeedPreset,
      autoIspHeadroom: state.autoIspHeadroom,
    );
    final remaining = state.savedPresets
        .where((p) => p.id != preset.id)
        .toList(growable: false);
    final updated = [preset, ...remaining].take(64).toList();
    state = state.copyWith(
      savedPresets: updated,
      isEqCustom: false,
      activeSavedPresetId: preset.id,
      presetSource: preservedSource,
      clearPresetSource: preservedSource == null,
    );
    await _persistPresets(updated, reportFailure: reportFailure);
    unawaited(_persistSkiftEqSettings());
  }

  bool _tuning = false;

  Future<bool> previewTuning(AudioFxState candidate) async {
    if (!mounted || _preview != null || state.masterBypass) return false;
    _tuning = true;
    return SoundLabPresets.tryPreview(_payload(candidate, width: true));
  }

  void cancelTuning() {
    if (!_tuning) return;
    _tuning = false;
    unawaited(SoundLabPresets.send('cancelPreview'));
  }

  Future<void> saveTuning(
    AudioFxState tuned,
    String rawName, {
    AudioOutputDevice? device,
    TuningDspContext dsp = const TuningDspContext(),
  }) async {
    final name = rawName.trim();
    if (name.isEmpty) throw ArgumentError('Enter a preset name.');
    if (state.savedPresets
        .any((p) => p.name.toLowerCase() == name.toLowerCase())) {
      throw ArgumentError('That name is already in use.');
    }
    if (state.savedPresets.length >= 64) {
      throw StateError('Remove a preset first. Your 64 preset slots are full.');
    }
    if (device != null &&
        deviceKeyForOutput(_ref.read(audioOutputProvider).activeDevice) !=
            deviceKeyForOutput(device)) {
      throw StateError('The output changed. Start tuning again.');
    }
    final original = state;
    final widthChanged = tuned.stereoWidth != original.stereoWidth;
    final defaultRule = _global ?? _capture('global', 'Default', 'global');
    final proposed = original.copyWith(
      eqEnabled: tuned.eqEnabled,
      eqMode: tuned.eqMode,
      graphicBandCount: tuned.graphicBandCount,
      graphicBands: tuned.activeGraphicGains,
      eqBands: tuned.eqBands,
      parametricBands: tuned.parametricBands,
      stereoWidth: tuned.stereoWidth,
      preampDb: tuned.preampDb,
      autoPreamp: false,
      clearPresetSource: true,
      clearActiveSavedPreset: true,
      isEqCustom: true,
    );
    if (TuningCurve.measure(proposed, dsp: dsp).risk) {
      throw StateError('Reduce your EQ boosts before saving this sound.');
    }
    final key = device == null ? '' : deviceKeyForOutput(device);
    final before = _capture(key, '', 'tuning', null, original.stereoWidth);
    state = proposed;
    try {
      await saveCustomPreset(
        name,
        reportFailure: true,
        beforeTuning: before,
        previousDeviceRule: original.deviceAssignments[key],
      );
    } catch (_) {
      if (mounted) state = original;
      rethrow;
    }
    if (!mounted) return;
    if (device != null) {
      _global = widthChanged && defaultRule.stereoWidth == null
          ? DeviceEqAssignment.fromJson(
              {...defaultRule.toJson(), 'stereoWidth': original.stereoWidth})
          : defaultRule;
      _tuning = false;
      await _saveRule(
        _capture(
          deviceKeyForOutput(device),
          device.name,
          device.kind.name,
          name,
          widthChanged ? state.stereoWidth : null,
        ),
      );
    } else {
      cancelTuning();
    }
    if (mounted) _syncToPlayer();
  }

  Future<void> resetTuning() async {
    cancelTuning();
    final preset = state.activeSavedPreset;
    final before = preset?.beforeTuning;
    final device = _ref.read(audioOutputProvider).activeDevice;
    final key = deviceKeyForOutput(device);
    final rules = Map.of(state.deviceAssignments);
    final matched = preset != null && rules[key]?.presetName == preset.name;
    if (matched) {
      final previous = preset.previousDeviceRule;
      if (previous != null && previous.deviceKey == key) {
        rules[key] = previous;
      } else {
        rules.remove(key);
      }
    }

    // Restore only controls the assistant edits. Keep tone, headphone
    // correction and other effects changed outside the assistant.
    final base = before == null ? null : _withAssignment(before);
    final count = base?.graphicBandCount ?? state.graphicBandCount;
    var next = state.copyWith(
      deviceAssignments: rules,
      eqEnabled: base?.eqEnabled ?? state.eqEnabled,
      eqPreset: base?.eqPreset ?? EqPreset.flat,
      eqMode: base?.eqMode ?? EqMode.graphic,
      graphicBandCount: count,
      graphicBands: base?.activeGraphicGains ?? List<double>.filled(count, 0),
      eqBands: base?.eqBands ?? List<double>.filled(10, 0),
      parametricBands: base?.parametricBands ?? ParametricEqBand.defaultBands,
      stereoWidth: state.spatial8d ? state.stereoWidth : base?.stereoWidth ?? 1,
      preampDb: base?.preampDb ?? 0,
      autoPreamp: base?.autoPreamp ?? true,
      limiterEnabled: base == null ? true : state.limiterEnabled,
      isEqCustom: base?.isEqCustom ?? false,
      activeSavedPresetId: base?.activeSavedPresetId,
      clearActiveSavedPreset: base?.activeSavedPresetId == null,
      presetSource: base?.presetSource,
      clearPresetSource: base?.presetSource == null,
    );
    if (TuningCurve.measure(next).risk) {
      next = TuningReference(next).compensate(next).fx.copyWith(
            limiterEnabled: true,
          );
    }
    state = next;
    final fallback = rules[key] ?? rules[device.kind.name] ?? _global;
    final resume = matched &&
        fallback != null &&
        jsonEncode(_payload(_withAssignment(fallback), width: true)) ==
            jsonEncode(_payload(next, width: true));
    if (resume) _clearDraft();
    _syncToPlayer();
    await _persistSkiftEqSettings();
    if (matched) {
      await _publishRules(resume: resume);
      await _persistDeviceAssignments(rules);
    }
  }

  void applyCustomPreset(CustomFxPreset preset) {
    if (state.boomBoxBassPlus) return;
    final count = GraphicEqLayouts.validCount(preset.graphicBandCount)
        ? preset.graphicBandCount
        : 10;
    final restoredGraphic =
        (preset.graphicBands != null && preset.graphicBands!.length == count)
            ? List<double>.from(preset.graphicBands!)
            : (count == 10
                ? List<double>.from(preset.eqBands)
                : GraphicEqLayouts.resampleCurve(
                    sourceFreqs: GraphicEqLayouts.freqs10,
                    sourceGains: preset.eqBands,
                    targetFreqs: preset.lab.centers(
                      GraphicEqLayouts.freqsForCount(count),
                    ),
                  ));
    final restoredEq10 = count == 10
        ? List<double>.from(restoredGraphic)
        : GraphicEqLayouts.resampleCurve(
            sourceFreqs: preset.lab.centers(
              GraphicEqLayouts.freqsForCount(count),
            ),
            sourceGains: restoredGraphic,
            targetFreqs: GraphicEqLayouts.freqs10,
          );
    // Apply only EQ, Tone (Bass/Treble), Preamp, Limiter, Stereo-EQ, and AutoEQ
    // settings so selecting a saved EQ preset never alters or deselects the
    // active Sound Effects preset (tempo, pitch, reverb, 8D, delay, etc.).
    state = state.copyWith(
      masterBypass: false,
      isEqCustom: false,
      activeSavedPresetId: preset.id,
      bassGainDb: preset.bassGainDb,
      bassFreqHz: preset.bassFreqHz,
      bassQ: preset.bassQ,
      trebleGainDb: preset.trebleGainDb,
      trebleFreqHz: preset.trebleFreqHz,
      trebleQ: preset.trebleQ,
      stereoPan: preset.stereoPan,
      stereoWidth: state.spatial8d ? state.stereoWidth : preset.stereoWidth,
      monoDownmix: preset.monoDownmix,
      swapChannels: preset.swapChannels,
      monoMode: preset.monoMode,
      monoBassHz: preset.monoBassHz,
      stereoExpander: preset.stereoExpander,
      centerFocusDb: preset.centerFocusDb,
      crossfeedLevel: preset.crossfeedLevel,
      crossfeedPreset: preset.crossfeedPreset,
      autoIspHeadroom: preset.autoIspHeadroom,
      eqBands: restoredEq10,
      eqEnabled: preset.eqEnabled,
      toneEnabled: preset.toneEnabled,
      autoEqEnabled: preset.autoEqEnabled,
      selectedAutoEq: preset.autoEq,
      clearAutoEq: preset.autoEq == null,
      eqMode: preset.eqMode,
      graphicBandCount: count,
      graphicBands: restoredGraphic,
      parametricBands: preset.parametricBands.isNotEmpty
          ? List<ParametricEqBand>.from(preset.parametricBands)
          : state.parametricBands,
      lab: preset.lab,
      presetSource: preset.presetSource,
      clearPresetSource: preset.presetSource == null,
      preampDb: preset.preampDb,
      autoPreamp: preset.autoPreamp,
      limiterEnabled: preset.limiterEnabled,
      limiterThresholdDb: preset.limiterThresholdDb,
    );
    unawaited(_persistActiveAutoEq(preset.autoEq));
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  Future<void> deleteCustomPreset(String id) async {
    final updated = state.savedPresets.where((p) => p.id != id).toList();
    final wasActive = state.activeSavedPresetId == id;
    if (wasActive) {
      final nonFlat = state.isEqActive;
      state = state.copyWith(
        savedPresets: updated,
        eqPreset: nonFlat ? state.eqPreset : EqPreset.flat,
        isEqCustom: nonFlat,
        clearActiveSavedPreset: true,
      );
      unawaited(_persistSkiftEqSettings());
    } else {
      state = state.copyWith(savedPresets: updated);
    }
    await _persistPresets(updated);
  }

  // --- Quality & AutoEQ ---
  void setQuality(StreamQuality quality) {
    if (state.quality == quality) return;
    state = state.copyWith(quality: quality);
    unawaited(_persistQuality(quality));
    unawaited(
      _ref
          .read(audioControllerProvider.notifier)
          .onQualityPresetChanged(quality),
    );
  }

  void cycleQuality() {
    const values = StreamQuality.values;
    final nextIdx = (values.indexOf(state.quality) + 1) % values.length;
    setQuality(values[nextIdx]);
  }

  void previewAutoEq(AutoEqEntry entry) {
    _preview = entry;
    final audition = state.copyWith(selectedAutoEq: entry, autoEqEnabled: true);
    unawaited(SoundLabPresets.send('preview', _payload(audition)));
    if (!SoundLabPresets.native) {
      unawaited(
        _ref.read(audioControllerProvider.notifier).applySoundLabFx(audition),
      );
    }
  }

  void cancelAutoEqPreview() {
    if (_preview == null) return;
    _preview = null;
    unawaited(SoundLabPresets.send('cancelPreview'));
    _syncToPlayer();
  }

  void applyAutoEqPreview() {
    if (_preview != null) selectAutoEq(_preview);
  }

  void selectAutoEq(AutoEqEntry? entry) {
    final auditioning = _preview != null;
    _preview = null;
    state = state.copyWith(
      selectedAutoEq: entry,
      clearAutoEq: entry == null,
      autoEqEnabled: true,
    );
    unawaited(_persistActiveAutoEq(entry));
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
    if (auditioning) unawaited(SoundLabPresets.send('cancelPreview'));
  }

  void setAutoEqEnabled(bool enabled) {
    state = state.copyWith(autoEqEnabled: enabled);
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  /// Explicit replacement. Keep the profile available but bypass its slot
  /// after moving its filters and offset into the user EQ.
  void cloneAutoEqToUserBands() {
    final entry = state.selectedAutoEq;
    if (entry == null) return;
    final filters = entry.filters.isNotEmpty
        ? entry.filters
        : [
            for (var i = 0; i < entry.bands.length && i < 10; i++)
              AutoEqParametricFilter(
                type: 'PK',
                freq: GraphicEqLayouts.freqs10[i],
                gain: entry.bands[i],
                q: 0.9,
              ),
          ];
    if (filters.length > 64) throw ArgumentError('AutoEQ exceeds 64 filters');
    state = state.copyWith(
      eqEnabled: true,
      eqMode: EqMode.parametric,
      autoEqEnabled: false,
      autoPreamp: false,
      preampDb: entry.preamp,
      isEqCustom: true,
      clearActiveSavedPreset: true,
      parametricBands: [
        for (final (i, f) in filters.indexed)
          ParametricEqBand(
            id: 'clone_$i',
            type: ParametricFilterType.fromAutoEqCode(f.type),
            freqHz: f.freq,
            gainDb: f.gain,
            q: f.q,
            channel: f.channel,
            enabled: f.enabled,
          ),
      ],
    );
    unawaited(_persistSkiftEqSettings());
    _syncToPlayer();
  }

  void _syncToPlayer() {
    if (_global != null) {
      final next = _fingerprint();
      if (_signature != null && _signature != next) {
        _dirty = true;
        _preview = null;
        unawaited(SoundLabPresets.send('stageEdit', _payload(state)));
        _draftTimer?.cancel();
        _draftTimer = Timer(const Duration(milliseconds: 250), () async {
          final prefs = await SharedPreferences.getInstance();
          if (mounted && _dirty) {
            await prefs.setString(_draftKey, _fingerprint());
          }
        });
      }
      _signature = next;
    }
    unawaited(
      _ref.read(audioControllerProvider.notifier).applySoundLabFx(state),
    );
    try {
      final sysEq = _ref.read(systemEqualizerProvider);
      if (sysEq.enabled) {
        unawaited(
          _ref.read(systemEqualizerProvider.notifier).syncFromFx(state),
        );
      }
    } catch (_) {
      // Safe fallback in headless tests.
    }
  }
}

/// Optional singleton `audio_service` handler initialized in `main.dart` for
/// native Android/iOS notification shade & lock-screen media controls.
/// Defaults to `null` in widget tests and unsupported desktop/web targets.
final audioHandlerProvider = Provider<SkiftAudioHandler?>((ref) => null);

/// Optional initial music track for embedded and preview hosts.
final initialLastPlayedTrackProvider = Provider<MediaTrack?>((ref) => null);

/// Native C++ UAC 2.0 Bit-Perfect Audio Engine FFI telemetry & control provider.
final StateNotifierProvider<AudioEngineController, AudioEngineTelemetry>
    audioEngineProvider =
    StateNotifierProvider<AudioEngineController, AudioEngineTelemetry>((ref) {
  bool? lastEffectiveBitPerfect;
  late final AudioEngineController controller;

  void syncEffectiveBitPerfect(AudioEngineTelemetry t) {
    final effective =
        t.bitPerfectEnabled && (t.isDirectOutput || t.bitPerfectReady);
    if (lastEffectiveBitPerfect == effective) return;
    lastEffectiveBitPerfect = effective;
    unawaited(
      ref
          .read(audioControllerProvider.notifier)
          .onBitPerfectModeChanged(effective),
    );
  }

  controller = AudioEngineController(
    onBitPerfectChanged: (_) {
      syncEffectiveBitPerfect(controller.currentTelemetry);
    },
  );
  controller.addListener(syncEffectiveBitPerfect, fireImmediately: false);

  // Sync live active stream metadata into C++ telemetry whenever playback changes.
  void syncNow() {
    final playback = ref.read(audioControllerProvider);
    final fx = ref.read(audioFxProvider);
    controller.syncSourceFromPlayback(
      activeStream: playback.activeStream,
      track: playback.currentTrack,
      quality: fx.quality,
    );
  }

  // Automatic Bit-Perfect: engage whenever all Sound Lab FX are idle or bypassed;
  // yield automatically whenever any Sound Lab effect is active.
  void syncAutoBitPerfect(AudioFxState fx) {
    final wantsBitPerfect = fx.masterBypass || fx.activeModuleCount == 0;
    if (controller.currentTelemetry.bitPerfectEnabled != wantsBitPerfect) {
      controller.setBitPerfectEnabled(wantsBitPerfect);
    }
  }

  bool? lastDirectUsbActive;
  final removeDirectUsbListener = controller.addListener((t) {
    final active = t.outputMode == AudioOutputMode.usbDirect ||
        (t.bitPerfectMode == BitPerfectDriverMode.usbDirect &&
            (t.isDirectActive || t.bitPerfectReady));
    if (active != lastDirectUsbActive) {
      lastDirectUsbActive = active;
      AudioProviderExtensionsController.syncDirectUsbActive(active);
    }
  });
  ref.onDispose(removeDirectUsbListener);

  ref.listen(
    audioControllerProvider.select((s) => (s.activeStream, s.currentTrack?.id)),
    (_, __) => syncNow(),
  );
  ref.listen(
    audioFxProvider.select((fx) => fx.quality),
    (_, __) => syncNow(),
  );
  ref.listen(
    audioFxProvider
        .select((fx) => fx.masterBypass || fx.activeModuleCount == 0),
    (_, __) => syncAutoBitPerfect(ref.read(audioFxProvider)),
  );
  // Defer initial sync one microtask so `audioControllerProvider` finishes init cleanly.
  Future<void>.microtask(() {
    if (controller.mounted) {
      syncNow();
      syncAutoBitPerfect(ref.read(audioFxProvider));
    }
  });

  return controller;
});

/// Manages Last.fm, ListenBrainz, Discord Rich Presence, and Home-Screen Widget.
final integrationsProvider =
    StateNotifierProvider<IntegrationsController, IntegrationsState>((ref) {
  return IntegrationsController();
});

/// Core audio player provider shared across Mini-Player, Now Playing, and tabs.
final StateNotifierProvider<SkiftAudioController, PlaybackState>
    audioControllerProvider =
    StateNotifierProvider<SkiftAudioController, PlaybackState>((ref) {
  Timer? prefetchTimer;
  var disposed = false;
  var lastArtistWarmSig = '';
  ref.onDispose(() {
    disposed = true;
    prefetchTimer?.cancel();
  });

  void warmArtistPortraitsSilently(
    MediaTrack? track, {
    MediaTrack? nextTrack,
    bool warmNext = true,
  }) {
    if (disposed || track == null || track.isLive) return;
    final settings = ref.read(appSettingsProvider);
    if (settings.offlineMode) return;

    final nextId = (warmNext && nextTrack != null && !nextTrack.isLive)
        ? nextTrack.id
        : '';
    final sig =
        '${track.id}|${track.artist}|${track.artistBrowseId}|$nextId|${settings.preferredSoundSource.name}';
    if (sig == lastArtistWarmSig) return;
    lastArtistWarmSig = sig;

    final ytm = ref.read(directYtMusicClientProvider);
    void warmPortraitUrl(String artUrl, List<int> pixels) {
      if (disposed) return;
      final clean = artUrl.trim();
      if (clean.isEmpty) return;
      unawaited(
        TrackArtwork.prewarmUrlsSilent([clean], targetPixels: pixels),
      );
    }

    final credits = splitArtistCredits(track.artist);
    if (credits.isNotEmpty) {
      if (settings.preferredSoundSource == PreferredSoundSource.soundCloud) {
        unawaited(
          ref
              .read(directSoundCloudClientProvider)
              .searchTracks(credits.first, limit: 30)
              .catchError((_) => const <MediaTrack>[]),
        );
        for (var i = 0; i < credits.length && i < 4; i++) {
          final name = credits[i];
          final cachedMeta = ytm.peekCachedArtistByName(name);
          if (cachedMeta != null) {
            warmPortraitUrl(cachedMeta.artworkUrl, const [192]);
            continue;
          }
          unawaited(
            ytm.resolveArtistByName(name).then((meta) {
              if (!disposed && meta != null) {
                warmPortraitUrl(meta.artworkUrl, const [192]);
              }
              return meta;
            }).catchError((_) => null),
          );
        }
      } else {
        for (var i = 0; i < credits.length && i < 4; i++) {
          unawaited(
            ytm
                .prefetchArtistChannel(
                  browseId: i == 0 ? track.artistBrowseId : '',
                  artistName: credits[i],
                  fallbackArtwork: i == 0 ? track.effectiveArtwork : '',
                  onArtworkResolved: (artUrl) =>
                      warmPortraitUrl(artUrl, const [192]),
                )
                .catchError((_) => null),
          );
        }
      }
    }

    if (warmNext &&
        nextTrack != null &&
        !nextTrack.isLive &&
        nextTrack.id != track.id) {
      final nextCredits = splitArtistCredits(nextTrack.artist);
      if (settings.preferredSoundSource == PreferredSoundSource.soundCloud) {
        for (var i = 0; i < nextCredits.length && i < 2; i++) {
          final name = nextCredits[i];
          if (ytm.peekCachedArtistByName(name) != null) continue;
          unawaited(
            ytm.resolveArtistByName(name).then((meta) {
              if (!disposed && meta != null) {
                warmPortraitUrl(meta.artworkUrl, const [192]);
              }
              return meta;
            }).catchError((_) => null),
          );
        }
      } else {
        for (var i = 0; i < nextCredits.length && i < 3; i++) {
          unawaited(
            ytm
                .prefetchArtistChannel(
                  browseId: i == 0 ? nextTrack.artistBrowseId : '',
                  artistName: nextCredits[i],
                  fallbackArtwork: i == 0 ? nextTrack.effectiveArtwork : '',
                  onArtworkResolved: (artUrl) =>
                      warmPortraitUrl(artUrl, const [192]),
                )
                .catchError((_) => null),
          );
        }
      }
    }
  }

  late final SkiftAudioController controller;
  // Keep the current play private through its final progress/outcome callbacks.
  String? privateTrack;
  bool isPrivate(String id) =>
      ref.read(discoveryProvider).private || privateTrack == id;
  final studio = ref.read(audioFxProvider.notifier);
  controller = SkiftAudioController(
    onFavorite: (track) => ref
        .read(listeningTasteProvider.notifier)
        .toggleLikedTrack(
            track, !ref.read(favoriteTrackIdsProvider).contains(track.id)),
    readConfig: () => ref.read(appConfigProvider),
    readFx: () => ref.read(audioFxProvider),
    ytMusicClient: ref.read(directYtMusicClientProvider),
    soundCloudClient: ref.read(directSoundCloudClientProvider),
    apiClient: ref.read(apiClientProvider),
    losslessClient: ref.read(directLosslessProvidersClientProvider),
    radioClient: ref.read(directRadioClientProvider),
    audioHandler: ref.read(audioHandlerProvider),
    musicStyle: ref.read(musicStyleProvider),
    initialLastPlayedTrack: ref.read(initialLastPlayedTrackProvider),
    autoHydrateLastPlayed: false,
    captureSessionSound: studio.captureSessionSound,
    restoreSessionSound: studio.restoreSessionSound,
    sessionSoundReady: studio.presetsReady,
    rankRelated: (tracks) => ref.read(discoveryRankerProvider).rank(tracks),
    readOfflineMode: () => ref.read(appSettingsProvider).offlineMode,
    readGaplessPlayback: () => ref.read(appSettingsProvider).gaplessPlayback,
    readCellularDataSaver: () =>
        ref.read(appSettingsProvider).cellularDataSaver,
    readCrossfadeSeconds: () => ref.read(appSettingsProvider).crossfadeSeconds,
    readAutomixEnabled: () => ref.read(appSettingsProvider).automixEnabled,
    readAutomixStyle: () => ref.read(appSettingsProvider).automixStyle,
    readReplayGainMode: () => ref.read(appSettingsProvider).replayGainMode,
    readReplayGainPreampDb: () =>
        ref.read(appSettingsProvider).replayGainPreampDb,
    readReplayGainPreventClipping: () =>
        ref.read(appSettingsProvider).replayGainPreventClipping,
    onReplayGainOffsetDbChanged: (gainDb) {
      ref.read(audioEngineProvider.notifier).setReplayGainOffsetDb(gainDb);
    },
    readPauseOnHeadsetDisconnect: () =>
        ref.read(appSettingsProvider).miscPauseOnHeadsetDisconnect,
    readIsDirectUsbActive: () {
      final t = ref.read(audioEngineProvider);
      return t.outputMode == AudioOutputMode.usbDirect ||
          (t.bitPerfectMode == BitPerfectDriverMode.usbDirect &&
              (t.isDirectActive || t.bitPerfectReady));
    },
    readPauseOnMute: () => ref.read(appSettingsProvider).miscPauseOnMute,
    readAutoShuffleQueue: () =>
        ref.read(appSettingsProvider).miscAutoShuffleQueue,
    readSeekStepSeconds: () => ref.read(appSettingsProvider).seekStepSeconds,
    readSkipPreviousRestartSeconds: () =>
        ref.read(appSettingsProvider).skipPreviousRestartSeconds,
    readSmoothPlayPauseFade: () =>
        ref.read(appSettingsProvider).smoothPlayPauseFade,
    readMaxVolumePercent: () => ref.read(appSettingsProvider).maxVolumePercent,
    lookupDownloadedFilePath: (track) =>
        ref.read(musicDownloadProvider.notifier).lookupValidDownloadedFilePath(
              track,
            ),
    onTrackDurationResolved: (trackId, durationSec) {
      unawaited(
        ref
            .read(listeningTasteProvider.notifier)
            .updateTrackDuration(trackId, durationSec),
      );
    },
    onTrackStarted: (track, nextTrack) {
      privateTrack = ref.read(discoveryProvider).private ? track.id : null;
      if (privateTrack != null) return;
      final settings = ref.read(appSettingsProvider);
      if (settings.miscShowCrashDiagnostics) {
        debugPrint(
          '[SkiftDiag] Track started: "${track.title}" by ${track.artist} (provider=${track.provider.name}, live=${track.isLive})',
        );
      }
      ref.read(integrationsProvider.notifier).onTrackStarted(track);
      if (settings.miscShareListeningStats &&
          !track.isLive &&
          track.provider != TrackProvider.radio) {
        unawaited(
          ref.read(listeningStatsProvider.notifier).recordPlayStart(track),
        );
        unawaited(
          ref.read(listeningTasteProvider.notifier).recordPlay(track),
        );
      }
      final lyricsClient = ref.read(directLyricsClientProvider);
      if (!track.isLive) {
        if (settings.miscAutoMatchLyrics) {
          final durSec = controller.currentDurationSec;
          final liveDurSec =
              (controller.currentTrackId == track.id && durSec > 10)
                  ? durSec
                  : null;
          unawaited(
            lyricsClient
                .fetchLyricsForTrack(track, durationOverrideSec: liveDurSec)
                .catchError((_) => const LyricsDocument.empty()),
          );
        }
        if (!settings.offlineMode) {
          warmArtistPortraitsSilently(track, warmNext: false);
        }
      }
      prefetchTimer?.cancel();
      if (nextTrack != null && !nextTrack.isLive && nextTrack.id != track.id) {
        prefetchTimer = Timer(const Duration(milliseconds: 1800), () {
          if (ref.read(appSettingsProvider).miscAutoMatchLyrics) {
            unawaited(
              lyricsClient.fetchLyricsForTrack(nextTrack).catchError(
                    (_) => const LyricsDocument.empty(),
                  ),
            );
          }
          if (!settings.offlineMode) {
            warmArtistPortraitsSilently(
              track,
              nextTrack: nextTrack,
              warmNext: true,
            );
          }
        });
      }
    },
    onListeningSecondsElapsed: (track, deltaSec, {forcePersist = false}) {
      if (isPrivate(track.id)) return;
      ref.read(integrationsProvider.notifier).onListeningSecondsElapsed(
            track,
            deltaSec,
            liveDurationSec: controller.currentDurationSec,
          );
      if (ref.read(appSettingsProvider).miscShareListeningStats &&
          !track.isLive &&
          track.provider != TrackProvider.radio) {
        unawaited(
          ref.read(listeningStatsProvider.notifier).recordListeningSeconds(
                track,
                deltaSec,
                forcePersist: forcePersist,
              ),
        );
      }
    },
    onTrackPlaybackEnded: (track, listenedSec, durationSec) {
      if (isPrivate(track.id)) return;
      if (ref.read(appSettingsProvider).miscShowCrashDiagnostics) {
        debugPrint(
          '[SkiftDiag] Track ended: "${track.title}" listened=${listenedSec}s/${durationSec}s',
        );
      }
      if (!track.isLive &&
          ref.read(appSettingsProvider).miscShareListeningStats) {
        unawaited(
          ref
              .read(listeningTasteProvider.notifier)
              .recordPlaybackOutcome(track, listenedSec, durationSec),
        );
      }
    },
  );

  ref.listen<String?>(
    authProvider.select((s) => s.isHydrated ? (s.user?.id ?? '') : null),
    (_, owner) {
      if (owner != null) unawaited(controller.sessions.attach(owner));
    },
    fireImmediately: true,
  );
  ref.listen(audioFxProvider, (_, __) => controller.sessions.soundChanged());
  ref.listen(
    discoveryProvider,
    (previous, next) {
      if (previous?.private != next.private) {
        if (next.private) privateTrack = controller.currentTrackId;
        controller.sessions.setPrivate(next.private);
      }
      if (previous != null &&
          (previous.balance != next.balance ||
              previous.adaptive != next.adaptive ||
              previous.private != next.private ||
              previous.feedback != next.feedback ||
              previous.hidden != next.hidden)) {
        scheduleMicrotask(() {
          if (controller.mounted) controller.refreshRecommendations();
        });
      }
    },
    fireImmediately: true,
  );

  bool? lastInternalPlaying;
  final removePlayingListener = controller.addListener(
    (playback) {
      if (lastInternalPlaying == playback.isPlaying) return;
      lastInternalPlaying = playback.isPlaying;
      try {
        unawaited(
          ref
              .read(systemEqualizerProvider.notifier)
              .setInternalPlaybackActive(playback.isPlaying),
        );
      } catch (_) {}
    },
    fireImmediately: false,
  );
  ref.onDispose(removePlayingListener);

  final integrationsCtrl = ref.read(integrationsProvider.notifier);
  integrationsCtrl.homeWidget.attachActionHandler((action) {
    switch (action) {
      case 'playPause':
        unawaited(controller.togglePlayPause());
        break;
      case 'next':
        unawaited(controller.skipNext());
        break;
      case 'previous':
        unawaited(controller.skipPrevious());
        break;
    }
  });
  ref.listen(
      favoriteTrackIdsProvider, (_, ids) => controller.updateFavorites(ids),
      fireImmediately: true);
  ref.listen(musicStyleProvider, (previous, next) {
    controller.updateMusicStyle(next);
    integrationsCtrl.updateWidgetStyle(next);
  });
  integrationsCtrl.updateWidgetStyle(ref.read(musicStyleProvider));
  final removeIntegrationsListener = controller.addListener((playback) {
    integrationsCtrl.onPlaybackStateChanged(playback);
    final active = playback.currentTrack;
    if (active != null) {
      warmArtistPortraitsSilently(
        active,
        nextTrack: SkiftAudioController.peekUpcomingTrack(playback),
        warmNext: true,
      );
    }
  });
  ref.onDispose(removeIntegrationsListener);

  ref.listen<bool>(
    appSettingsProvider.select((s) => s.offlineMode),
    (_, isOffline) {
      if (isOffline) {
        controller.enforceOfflineMode();
      }
    },
  );

  ref.listen<bool>(
    appSettingsProvider.select((s) => s.gaplessPlayback),
    (_, enabled) {
      controller.onGaplessPlaybackChanged(enabled);
    },
  );

  ref.listen<int>(
    appSettingsProvider.select((s) => s.crossfadeSeconds),
    (_, __) {
      controller.onCrossfadeSettingsChanged();
    },
  );

  ref.listen<bool>(
    appSettingsProvider.select((s) => s.automixEnabled),
    (_, __) {
      controller.onCrossfadeSettingsChanged();
    },
  );

  ref.listen<AutomixStyle>(
    appSettingsProvider.select((s) => s.automixStyle),
    (_, __) => controller.onCrossfadeSettingsChanged(),
  );

  ref.listen<ReplayGainMode>(
    appSettingsProvider.select((s) => s.replayGainMode),
    (_, __) {
      unawaited(controller.onReplayGainSettingsChanged());
    },
  );

  ref.listen<double>(
    appSettingsProvider.select((s) => s.replayGainPreampDb),
    (_, __) {
      unawaited(controller.onReplayGainSettingsChanged());
    },
  );

  ref.listen<bool>(
    appSettingsProvider.select((s) => s.replayGainPreventClipping),
    (_, __) {
      unawaited(controller.onReplayGainSettingsChanged());
    },
  );

  ref.listen<bool>(
    appSettingsProvider.select((s) => s.cellularDataSaver),
    (_, enabled) {
      unawaited(controller.onCellularDataSaverChanged(enabled));
    },
  );

  ref.listen<bool>(
    appSettingsProvider.select((s) => s.miscAutoPlayNext),
    (_, enabled) {
      controller.setAutoplayRelated(enabled);
    },
  );

  ref.listen<SpatialStreamMode>(
    audioProviderExtensionsProvider.select((s) => s.spatialStreamMode),
    (_, mode) {
      unawaited(controller.onSpatialStreamModeChanged(mode));
    },
  );

  return controller;
});

/// Optional override hook for injecting a stub [VideoControllerFactory] in tests.
final videoControllerFactoryProvider =
    Provider<VideoControllerFactory?>((ref) => null);

/// Local loopback disk-caching HTTP proxy shared by [videoModeProvider]
/// (overridable in headless unit/widget tests).
final videoCacheProxyProvider = Provider<SkiftVideoCacheProxy?>((ref) {
  final proxy = SkiftVideoCacheProxy();
  ref.onDispose(() {
    unawaited(proxy.dispose());
  });
  return proxy;
});

/// Surface renderer for [VideoPlayerController] (overridable in headless widget tests).
final videoSurfaceBuilderProvider =
    Provider<Widget Function(VideoPlayerController)>((ref) {
  return (controller) => VideoPlayer(controller);
});

/// YT Music-style Video Mode controller synced to `audioControllerProvider` and
/// gated by `appSettingsProvider.videoModeEnabled`.
final videoModeProvider =
    StateNotifierProvider<SkiftVideoController, VideoPlaybackState>((ref) {
  final audioCtrl = ref.read(audioControllerProvider.notifier);

  final videoCtrl = SkiftVideoController(
    ytMusicClient: ref.read(directYtMusicClientProvider),
    readCurrentTrack: () => ref.read(audioControllerProvider).currentTrack,
    readUpcomingTrack: () => SkiftAudioController.peekUpcomingTrack(
      ref.read(audioControllerProvider),
      offlineMode: ref.read(appSettingsProvider).offlineMode,
    ),
    readAudioIsPlaying: () => ref.read(audioControllerProvider).isPlaying,
    readAudioPosition: () => audioCtrl.positionListenable.value,
    readPlaybackSpeed: () {
      final fx = ref.read(audioFxProvider);
      return fx.masterBypass ? 1.0 : fx.speed;
    },
    readVideoModeEnabled: () {
      final s = ref.read(appSettingsProvider);
      return s.videoModeEnabled &&
          !s.carDapMode &&
          s.playerAppearance == MusicPlayerAppearance.classic;
    },
    readOfflineMode: () => ref.read(appSettingsProvider).offlineMode,
    readCellularDataSaver: () =>
        ref.read(appSettingsProvider).cellularDataSaver,
    switchCounterpartAudio: audioCtrl.switchCounterpartVideoAudio,
    cacheProxy: ref.read(videoCacheProxyProvider),
    controllerFactory: ref.read(videoControllerFactoryProvider),
  );

  void onSeek(Duration target) {
    unawaited(videoCtrl.onAudioSeek(target));
  }

  audioCtrl.addSeekListener(onSeek);
  ref.onDispose(() {
    audioCtrl.removeSeekListener(onSeek);
  });

  ref.listen<bool>(
    appSettingsProvider.select(
      (s) =>
          s.videoModeEnabled &&
          !s.carDapMode &&
          s.playerAppearance == MusicPlayerAppearance.classic,
    ),
    (_, enabled) {
      videoCtrl.onVideoModeSettingChanged(enabled);
    },
  );

  ref.listen<bool>(
    appSettingsProvider.select((s) => s.offlineMode),
    (_, isOffline) {
      videoCtrl.onOfflineModeChanged(isOffline);
    },
  );

  ref.listen<bool>(
    appSettingsProvider.select((s) => s.cellularDataSaver),
    (_, dataSaver) {
      videoCtrl.onCellularDataSaverChanged(dataSaver);
    },
  );

  ref.listen<MediaTrack?>(
    audioControllerProvider.select((s) => s.currentTrack),
    (_, track) {
      videoCtrl.onTrackChanged(track);
    },
  );

  ref.listen<String?>(
    audioControllerProvider.select((s) {
      final upcoming = SkiftAudioController.peekUpcomingTrack(s);
      return upcoming?.id;
    }),
    (_, __) {
      videoCtrl.onQueueOrUpcomingChanged();
    },
  );

  ref.listen<bool>(
    audioControllerProvider.select((s) => s.isPlaying),
    (_, isPlaying) {
      videoCtrl.onAudioPlayingChanged(isPlaying);
    },
  );

  ref.listen<double>(
    audioFxProvider.select((fx) => fx.masterBypass ? 1.0 : fx.speed),
    (_, speed) {
      videoCtrl.onPlaybackSpeedChanged(speed);
    },
  );

  return videoCtrl;
});

/// Persisted listening history, liked tracks, and inferred [UserTasteProfile]
/// mirroring Skift Web `buildUserTasteProfile()` (`ytmusic-bridge.js`).
class ListeningTasteState {
  const ListeningTasteState({
    this.history = const [],
    this.likedTracks = const [],
    this.profile = const UserTasteProfile(),
  });

  final List<ListeningHistoryEntry> history;
  final List<ListeningHistoryEntry> likedTracks;
  final UserTasteProfile profile;

  /// Deduplicated recently-played & liked tracks for Listen Again / Speed Dial.
  List<MediaTrack> get recentTracks {
    final seen = <String>{};
    final out = <MediaTrack>[];
    for (final h in history) {
      if (h.trackId.isNotEmpty && seen.add(h.trackId)) {
        out.add(h.toMediaTrack());
        if (out.length >= 10) break;
      }
    }
    for (final l in likedTracks) {
      if (l.trackId.isNotEmpty && seen.add(l.trackId)) {
        out.add(l.toMediaTrack());
        if (out.length >= 12) break;
      }
    }
    return out;
  }
}

final personalLibraryProvider =
    StateNotifierProvider<PersonalLibraryController, PersonalLibrary>((ref) {
  final owner = ref.watch(authProvider.select((s) => s.user?.id ?? ''));
  return PersonalLibraryController(owner);
});

final discoveryProvider =
    StateNotifierProvider<DiscoveryController, Discovery>((ref) {
  final owner = ref.watch(authProvider.select((s) => s.user?.id ?? ''));
  return DiscoveryController(owner);
});

final discoveryRankerProvider = Provider<DiscoveryRanker>((ref) {
  final discovery = ref.watch(discoveryProvider);
  final enabled = discovery.adaptive &&
      !discovery.private &&
      ref.watch(appSettingsProvider.select((s) => s.miscShareListeningStats));
  final taste = ref.watch(listeningTasteProvider);
  if (!enabled) return DiscoveryRanker(discovery, taste.profile);
  // Re-rank between plays and at hour boundaries, never on position ticks.
  ref.watch(
    listeningStatsProvider.select(
      (s) => (s.hydrated, s.events.length, s.events.firstOrNull?.playedAtMs),
    ),
  );
  final now = DateTime.now();
  final next = DateTime(now.year, now.month, now.day, now.hour + 1);
  final timer = Timer(next.difference(now), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return DiscoveryRanker(
    discovery,
    taste.profile,
    events: ref.read(listeningStatsProvider).events,
    history: taste.history,
    now: now,
  );
});

final listeningTasteProvider =
    StateNotifierProvider<ListeningTasteNotifier, ListeningTasteState>((ref) {
  return ListeningTasteNotifier(ref);
});

/// Real persisted listening statistics (time listened, streaks, 7-day activity
/// rhythm, top artists/tracks, peak hour, source & genre mix).
final listeningStatsProvider =
    StateNotifierProvider<ListeningStatsNotifier, ListeningStatsState>((ref) {
  return ListeningStatsNotifier(
    onPersisted: () => _scheduleLibraryCloudSync(ref),
  );
});

/// Active timeframe filter shared between the Library Listening Stats Bento
/// sheet and the detailed Listening Stats breakdown sheet.
final listeningStatsRangeProvider =
    StateProvider<ListeningStatsRange>((ref) => ListeningStatsRange.week7d);

class ListeningTasteNotifier extends StateNotifier<ListeningTasteState> {
  ListeningTasteNotifier(this._ref) : super(const ListeningTasteState()) {
    _ref.listen(discoveryProvider, (before, after) {
      if (before?.feedback != after.feedback ||
          before?.hidden != after.hidden ||
          before?.private != after.private) {
        _rebuild(history: state.history, liked: state.likedTracks);
      }
    });
    _hydrate();
  }

  final Ref _ref;

  static const int _maxLikedTracks = 500;
  static const int _maxHistoryEntries = 120;

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final history = UserTasteProfiler.decodeEntries(
        prefs.getString(_kListeningHistoryKey),
      );
      final liked = UserTasteProfiler.decodeEntries(
        prefs.getString(_kLikedTracksHistoryKey),
      );
      if (history.isEmpty && liked.isEmpty) return;
      _rebuild(history: history, liked: liked);
      _syncFavoriteIds(liked);
    } catch (_) {
      // Safe fallback in headless tests / sandboxes.
    }
  }

  /// Re-reads persisted liked tracks & listening history from `SharedPreferences`
  /// (e.g. after pulling from Skift Cloud or restoring a cloud backup).
  Future<void> reloadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final history = UserTasteProfiler.decodeEntries(
        prefs.getString(_kListeningHistoryKey),
      );
      final liked = UserTasteProfiler.decodeEntries(
        prefs.getString(_kLikedTracksHistoryKey),
      );
      _rebuild(history: history, liked: liked);
      _syncFavoriteIds(liked, replaceTrackIds: true);
    } catch (_) {}
  }

  void _syncFavoriteIds(
    List<ListeningHistoryEntry> liked, {
    bool replaceTrackIds = false,
  }) {
    try {
      final likedIds =
          liked.map((e) => e.trackId).where((id) => id.isNotEmpty).toSet();
      final savedRadioIds = _ref
          .read(radioVaultProvider)
          .saved
          .map((s) => s.toMediaTrack().id)
          .where((id) => id.isNotEmpty)
          .toSet();
      final current = _ref.read(favoriteTrackIdsProvider);
      final next = replaceTrackIds
          ? <String>{...likedIds, ...savedRadioIds}
          : <String>{...current, ...likedIds, ...savedRadioIds};
      _ref.read(favoriteTrackIdsProvider.notifier).state = next;
    } catch (_) {}
  }

  Future<void> recordPlay(MediaTrack track) async {
    if (track.isLive || track.title.trim().isEmpty) return;
    ListeningHistoryEntry? existing;
    for (final e in state.history) {
      if (e.trackId == track.id) {
        existing = e;
        break;
      }
    }
    final base = ListeningHistoryEntry.fromTrack(track);
    final entry = existing == null
        ? base
        : base.copyWith(
            playCount: existing.playCount + 1,
            completedCount: existing.completedCount,
            skipCount: existing.skipCount,
            totalListenSec: existing.totalListenSec,
          );
    final nextHistory = <ListeningHistoryEntry>[
      entry,
      ...state.history.where((e) => e.trackId != track.id),
    ].take(_maxHistoryEntries).toList();
    _rebuild(history: nextHistory, liked: state.likedTracks);
    await _persist(history: nextHistory);
  }

  /// Records whether a finished/switched track was completed or skipped early,
  /// feeding real YouTube Music-style positive/negative engagement signals into
  /// [UserTasteProfiler].
  Future<void> recordPlaybackOutcome(
    MediaTrack track,
    int listenedSec,
    int durationSec,
  ) async {
    if (track.isLive || track.title.trim().isEmpty || listenedSec < 2) return;
    final idx = state.history.indexWhere((e) => e.trackId == track.id);
    if (idx < 0) return;

    final existing = state.history[idx];
    final effectiveDur = durationSec > 0 ? durationSec : existing.durationSec;
    final isCompleted = listenedSec >= 45 ||
        (effectiveDur > 0 && listenedSec >= effectiveDur * 0.60);
    final isEarlySkip = !isCompleted &&
        effectiveDur >= 30 &&
        listenedSec < 20 &&
        (listenedSec / effectiveDur) < 0.22;

    if (!isCompleted && !isEarlySkip && listenedSec < 5) return;

    final updated = existing.copyWith(
      completedCount: existing.completedCount + (isCompleted ? 1 : 0),
      skipCount: existing.skipCount + (isEarlySkip ? 1 : 0),
      totalListenSec: existing.totalListenSec + listenedSec,
    );
    final nextHistory = List<ListeningHistoryEntry>.from(state.history);
    nextHistory[idx] = updated;
    _rebuild(history: nextHistory, liked: state.likedTracks);
    await _persist(history: nextHistory);
  }

  Future<void> toggleLikedTrack(MediaTrack track, bool isNowLiked) async {
    if (track.isLive || track.title.trim().isEmpty) return;
    final nextLiked = <ListeningHistoryEntry>[
      if (isNowLiked) ListeningHistoryEntry.fromTrack(track),
      ...state.likedTracks.where((e) => e.trackId != track.id),
    ].take(_maxLikedTracks).toList();
    _rebuild(history: state.history, liked: nextLiked);
    try {
      final favs = Set<String>.from(_ref.read(favoriteTrackIdsProvider));
      if (isNowLiked) {
        favs.add(track.id);
      } else {
        favs.remove(track.id);
      }
      _ref.read(favoriteTrackIdsProvider.notifier).state = favs;
    } catch (_) {}
    await _persist(liked: nextLiked);
  }

  /// Backfills a newly resolved stream duration (in seconds) onto persisted
  /// liked/history entries whose `durationSec` was previously `0` (`--:--`).
  Future<void> updateTrackDuration(String trackId, int durationSec) async {
    if (trackId.isEmpty || durationSec <= 0) return;
    var historyChanged = false;
    var likedChanged = false;

    final nextHistory = state.history.map((e) {
      if (e.trackId == trackId && e.durationSec <= 0) {
        historyChanged = true;
        return e.copyWith(durationSec: durationSec);
      }
      return e;
    }).toList(growable: false);

    final nextLiked = state.likedTracks.map((e) {
      if (e.trackId == trackId && e.durationSec <= 0) {
        likedChanged = true;
        return e.copyWith(durationSec: durationSec);
      }
      return e;
    }).toList(growable: false);

    if (!historyChanged && !likedChanged) return;
    _rebuild(history: nextHistory, liked: nextLiked);
    await _persist(
      history: historyChanged ? nextHistory : null,
      liked: likedChanged ? nextLiked : null,
    );
  }

  void _rebuild({
    required List<ListeningHistoryEntry> history,
    required List<ListeningHistoryEntry> liked,
  }) {
    List<MediaTrack> localTracks = const <MediaTrack>[];
    MediaTrack? currentTrack;
    try {
      localTracks = _ref.read(localLibraryProvider).tracks;
    } catch (_) {}
    try {
      currentTrack = _ref.read(audioControllerProvider).currentTrack;
    } catch (_) {}
    final discovery = _ref.read(discoveryProvider);
    bool include(ListeningHistoryEntry e) =>
        discovery.learns(e.trackId, e.artist);
    final profile = UserTasteProfiler.buildProfile(
      history: history.where(include).toList(),
      likedTracks: liked.where(include).toList(),
      currentTrack: currentTrack != null &&
              !discovery.private &&
              history.any((e) => e.trackId == currentTrack!.id && include(e))
          ? currentTrack
          : null,
      localLibraryTracks:
          localTracks.where((t) => discovery.learns(t.id, t.artist)).toList(),
    );
    state = ListeningTasteState(
      history: history,
      likedTracks: liked,
      profile: profile,
    );
  }

  Future<void> _persist({
    List<ListeningHistoryEntry>? history,
    List<ListeningHistoryEntry>? liked,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (history != null) {
        await prefs.setString(
          _kListeningHistoryKey,
          UserTasteProfiler.encodeEntries(history),
        );
      }
      if (liked != null) {
        await prefs.setString(
          _kLikedTracksHistoryKey,
          UserTasteProfiler.encodeEntries(liked),
        );
      }
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }
}

/// Favorite track IDs (starts empty — hydrated automatically from persisted
/// liked songs and saved radio stations).
final favoriteTrackIdsProvider =
    StateProvider<Set<String>>((ref) => <String>{});

/// Persisted recent search queries for the standalone YT Music Search screen.
final recentSearchesProvider =
    StateNotifierProvider<RecentSearchesNotifier, List<String>>((ref) {
  return RecentSearchesNotifier(ref: ref);
});

class RecentSearchesNotifier extends StateNotifier<List<String>> {
  RecentSearchesNotifier({Ref? ref})
      : _ref = ref,
        super(const []) {
    _hydrate();
  }

  final Ref? _ref;
  static const int _maxEntries = 12;

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final saved = prefs.getStringList(_kRecentSearchesKey);
      if (saved != null && saved.isNotEmpty) {
        state = saved.take(_maxEntries).toList();
      }
    } catch (_) {
      // Safe fallback in isolated widget tests.
    }
  }

  Future<void> reloadFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final saved = prefs.getStringList(_kRecentSearchesKey);
      state = saved == null ? const [] : saved.take(_maxEntries).toList();
    } catch (_) {}
  }

  Future<void> addQuery(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    final next = <String>[
      clean,
      ...state.where((q) => q.toLowerCase() != clean.toLowerCase()),
    ].take(_maxEntries).toList();
    state = next;
    await _persist(next);
  }

  Future<void> removeQuery(String query) async {
    final next =
        state.where((q) => q.toLowerCase() != query.toLowerCase()).toList();
    state = next;
    await _persist(next);
  }

  Future<void> clearAll() async {
    state = const [];
    await _persist(const []);
  }

  Future<void> _persist(List<String> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kRecentSearchesKey, items);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }
}

/// Home feed ("Pulse" / YT Music Home): fetches personalized taste-driven
/// shelves (`RDAMVM` neural radio + genre & top-artist mixes matching Skift
/// Web `handle_ytm_home`) when the user has listening preferences, or falls
/// back to YouTube Music Home (`FEmusic_home`) + SoundCloud trending.
/// Returns a clean offline state when unreachable — zero demo fallback.
///
/// NOTE: Intentionally uses `ref.read(listeningTasteProvider)` instead of
/// `ref.watch` so playing a new track updates Speed Dial live in-place without
/// invalidating the whole feed or flashing skeleton loaders. Explicit
/// pull-to-refresh (`ref.invalidate(pulseFeedProvider)`) picks up the latest
/// taste profile cleanly.
/// Curated genre definition for Home's rectangular Suggested Genres rail.
class HomeGenreSpec {
  const HomeGenreSpec({
    required this.id,
    required this.label,
    required this.ytmQuery,
    required this.scGenreSlug,
    required this.keywords,
  });

  final String id;
  final String label;
  final String ytmQuery;
  final String scGenreSlug;
  final List<String> keywords;

  static const List<HomeGenreSpec> ytMusicGenres = <HomeGenreSpec>[
    HomeGenreSpec(
      id: 'pop',
      label: 'Pop',
      ytmQuery: 'top pop hits 2026',
      scGenreSlug: 'pop',
      keywords: ['pop', 'hits', 'dance'],
    ),
    HomeGenreSpec(
      id: 'hiphop',
      label: 'Hip-Hop',
      ytmQuery: 'hip hop rap hits',
      scGenreSlug: 'hiphoprap',
      keywords: ['hip', 'hop', 'rap', 'trap'],
    ),
    HomeGenreSpec(
      id: 'rnb',
      label: 'R&B',
      ytmQuery: 'modern r&b soul hits',
      scGenreSlug: 'rbsoul',
      keywords: ['r&b', 'rnb', 'soul'],
    ),
    HomeGenreSpec(
      id: 'electronic',
      label: 'Electronic',
      ytmQuery: 'electronic edm dance hits',
      scGenreSlug: 'electronic',
      keywords: ['electronic', 'edm', 'house', 'synth', 'club'],
    ),
    HomeGenreSpec(
      id: 'indie',
      label: 'Indie',
      ytmQuery: 'indie alternative chill songs',
      scGenreSlug: 'indie',
      keywords: ['indie', 'alt', 'dream'],
    ),
    HomeGenreSpec(
      id: 'lofi',
      label: 'Lo-Fi',
      ytmQuery: 'lofi chill beats study',
      scGenreSlug: 'ambient',
      keywords: ['lofi', 'lo-fi', 'chill', 'beats'],
    ),
    HomeGenreSpec(
      id: 'rock',
      label: 'Rock',
      ytmQuery: 'modern rock alternative hits',
      scGenreSlug: 'alternativerock',
      keywords: ['rock', 'punk', 'metal', 'guitar'],
    ),
    HomeGenreSpec(
      id: 'chill',
      label: 'Chill',
      ytmQuery: 'late night chill aesthetic songs',
      scGenreSlug: 'ambient',
      keywords: ['chill', 'night', 'ambient', 'calm'],
    ),
    HomeGenreSpec(
      id: 'kpop',
      label: 'K-Pop',
      ytmQuery: 'kpop top songs 2026',
      scGenreSlug: 'pop',
      keywords: ['kpop', 'k-pop', 'korean'],
    ),
    HomeGenreSpec(
      id: 'jazz',
      label: 'Jazz',
      ytmQuery: 'modern jazz soul instrumental',
      scGenreSlug: 'jazzblues',
      keywords: ['jazz', 'blues', 'sax'],
    ),
  ];

  static const List<HomeGenreSpec> soundCloudGenres = <HomeGenreSpec>[
    HomeGenreSpec(
      id: 'edm',
      label: 'EDM',
      ytmQuery: 'edm festival dance hits',
      scGenreSlug: 'danceedm',
      keywords: ['edm', 'festival', 'dance', 'rave', 'dubstep'],
    ),
    HomeGenreSpec(
      id: 'electronic',
      label: 'Electronic',
      ytmQuery: 'electronic',
      scGenreSlug: 'electronic',
      keywords: ['electronic', 'edm', 'synth', 'future bass'],
    ),
    HomeGenreSpec(
      id: 'house',
      label: 'House',
      ytmQuery: 'house music',
      scGenreSlug: 'house',
      keywords: ['house', 'deep house', 'tech'],
    ),
    HomeGenreSpec(
      id: 'hiphop',
      label: 'Hip-Hop & Rap',
      ytmQuery: 'underground hip hop',
      scGenreSlug: 'hiphoprap',
      keywords: ['hip', 'hop', 'rap'],
    ),
    HomeGenreSpec(
      id: 'trap',
      label: 'Trap & Phonk',
      ytmQuery: 'trap beats',
      scGenreSlug: 'trap',
      keywords: ['trap', 'phonk', '808'],
    ),
    HomeGenreSpec(
      id: 'rnb',
      label: 'R&B & Soul',
      ytmQuery: 'r&b soul',
      scGenreSlug: 'rbsoul',
      keywords: ['r&b', 'rnb', 'soul'],
    ),
    HomeGenreSpec(
      id: 'dnb',
      label: 'Drum & Bass',
      ytmQuery: 'drum and bass',
      scGenreSlug: 'drumbass',
      keywords: ['dnb', 'drum', 'bass', 'jungle'],
    ),
    HomeGenreSpec(
      id: 'indie',
      label: 'Indie',
      ytmQuery: 'indie underground',
      scGenreSlug: 'indie',
      keywords: ['indie', 'bedroom'],
    ),
    HomeGenreSpec(
      id: 'ambient',
      label: 'Ambient & Lo-Fi',
      ytmQuery: 'ambient lofi',
      scGenreSlug: 'ambient',
      keywords: ['ambient', 'lofi', 'chill'],
    ),
    HomeGenreSpec(
      id: 'pop',
      label: 'Pop Remixes',
      ytmQuery: 'soundcloud pop remixes',
      scGenreSlug: 'pop',
      keywords: ['pop', 'remix'],
    ),
    HomeGenreSpec(
      id: 'techno',
      label: 'Techno',
      ytmQuery: 'melodic techno',
      scGenreSlug: 'techno',
      keywords: ['techno', 'melodic', 'club'],
    ),
    HomeGenreSpec(
      id: 'altrock',
      label: 'Alt Rock',
      ytmQuery: 'alternative rock',
      scGenreSlug: 'alternativerock',
      keywords: ['rock', 'alt', 'shoegaze'],
    ),
  ];

  static List<HomeGenreSpec> forSource(PreferredSoundSource source) =>
      source == PreferredSoundSource.soundCloud
          ? soundCloudGenres
          : ytMusicGenres;

  static HomeGenreSpec? findById(PreferredSoundSource source, String? id) {
    if (id == null) return null;
    for (final g in forSource(source)) {
      if (g.id == id) return g;
    }
    return null;
  }
}

/// Active genre filter on Home (`null` = `All`).
final homeSelectedGenreProvider = StateProvider<String?>((ref) => null);

/// Active real YouTube Music `FEmusic_home` mood/activity chip (`Energize`,
/// `Relax`, `Workout`, `Commute`, `Focus`, etc.), or `null` for the main feed.
final ytmSelectedHomeChipProvider = StateProvider<YtmHomeChip?>((ref) => null);

/// Live YouTube Music `FEmusic_home` feed for an active mood/activity chip.
final ytmMoodChipFeedProvider =
    FutureProvider.autoDispose.family<YtmHomeFeedPage, String>(
  (ref, chipParams) async {
    final offlineMode = ref.watch(
      appSettingsProvider.select((s) => s.offlineMode),
    );
    if (offlineMode || chipParams.trim().isEmpty) {
      return const YtmHomeFeedPage();
    }
    final ytm = ref.read(directYtMusicClientProvider);
    return ytm
        .fetchYtmHomePage(chipParams: chipParams)
        .catchError((_) => const YtmHomeFeedPage());
  },
);

/// Live genre-filtered catalog tracks fetched from the active Sound Source
/// whenever the user selects a genre in Home's Suggested Genres bar.
final homeGenreTracksProvider =
    FutureProvider.autoDispose<List<MediaTrack>>((ref) async {
  final genreId = ref.watch(homeSelectedGenreProvider);
  if (genreId == null) return const [];

  final offlineMode = ref.watch(
    appSettingsProvider.select((s) => s.offlineMode),
  );
  if (offlineMode) return const [];

  final source = ref.watch(
    appSettingsProvider.select((s) => s.preferredSoundSource),
  );
  final spec = HomeGenreSpec.findById(source, genreId);
  if (spec == null) return const [];

  try {
    if (source == PreferredSoundSource.soundCloud) {
      final sc = ref.read(directSoundCloudClientProvider);
      final chartTracks = await sc
          .fetchDiscoverTracks(
            kind: 'trending',
            genre: spec.scGenreSlug,
            limit: 18,
          )
          .catchError((_) => const <MediaTrack>[]);
      if (chartTracks.isNotEmpty) return chartTracks;
      return await sc
          .searchTracks('${spec.label} remix', limit: 18)
          .catchError((_) => const <MediaTrack>[]);
    }

    final ytm = ref.read(directYtMusicClientProvider);
    return await ytm
        .search(spec.ytmQuery, limit: 18)
        .catchError((_) => const <MediaTrack>[]);
  } catch (_) {
    return const [];
  }
});

/// Persistent per-source Home catalog cache + real-internet reachability gate.
final homeFeedCacheServiceProvider = Provider<HomeFeedCacheService>((ref) {
  return HomeFeedCacheService();
});

/// Only background refreshes wait. A user without a cache needs the live
/// request to start as soon as Home mounts.
final startupRevealProvider = Provider<Future<void>?>((ref) => null);

/// Pre-verified cached Home feed hydrated in `main()` before `runApp()`
/// (populated *only* when Offline Mode is off AND live internet is confirmed).
final initialOnlineCachedHomeFeedProvider =
    Provider<Map<PreferredSoundSource, PulseFeedData>>((ref) {
  return const <PreferredSoundSource, PulseFeedData>{};
});

/// Silently revalidated live Home feeds that update cached cold-start feeds
/// in place without flashing a loading skeleton.
final homeFeedLiveOverlayProvider =
    StateProvider<Map<PreferredSoundSource, PulseFeedData>>((ref) {
  return const <PreferredSoundSource, PulseFeedData>{};
});

/// One-shot flag set during explicit pull-to-refresh / retry so
/// [pulseFeedProvider] bypasses cached data and performs a live network fetch.
/// Monotonic refresh epoch incremented by pull-to-refresh or offline "Try again"
/// so [pulseFeedProvider] deterministically bypasses cached data and re-fetches
/// live without mutating any provider state during provider initialization.
final homeFeedRefreshEpochProvider = StateProvider<int>((ref) => 0);

/// Backwards-compatible flag kept for any callers requesting a live fetch.
final homeFeedForceRefreshFlagProvider = StateProvider<bool>((ref) => false);

const List<
        ({String kind, String genre, String title, String subtitle, int limit})>
    _kSoundCloudHomeShelfDefs =
    <({String kind, String genre, String title, String subtitle, int limit})>[
  (
    kind: 'top',
    genre: 'all-music',
    title: 'Top 50 Charts',
    subtitle: 'SOUNDCLOUD CHARTS',
    limit: 14,
  ),
  (
    kind: 'trending',
    genre: 'danceedm',
    title: 'EDM & Festival Anthems',
    subtitle: 'SOUNDCLOUD EDM PLAYLIST',
    limit: 12,
  ),
  (
    kind: 'trending',
    genre: 'electronic',
    title: 'Electronic & Future Bass',
    subtitle: 'SOUNDCLOUD ELECTRONIC',
    limit: 12,
  ),
  (
    kind: 'trending',
    genre: 'house',
    title: 'House & Club Sessions',
    subtitle: 'SOUNDCLOUD HOUSE',
    limit: 12,
  ),
  (
    kind: 'trending',
    genre: 'hiphoprap',
    title: 'Hip-Hop & Underground',
    subtitle: 'SOUNDCLOUD RAP',
    limit: 12,
  ),
  (
    kind: 'trending',
    genre: 'trap',
    title: 'Trap & Phonk Cuts',
    subtitle: 'SOUNDCLOUD TRAP',
    limit: 12,
  ),
  (
    kind: 'trending',
    genre: 'rbsoul',
    title: 'Late Night R&B & Soul',
    subtitle: 'SOUNDCLOUD SOUL',
    limit: 12,
  ),
  (
    kind: 'trending',
    genre: 'drumbass',
    title: 'Drum & Bass / Liquid',
    subtitle: 'SOUNDCLOUD DNB',
    limit: 12,
  ),
  (
    kind: 'trending',
    genre: 'indie',
    title: 'Indie & Bedroom Pop',
    subtitle: 'SOUNDCLOUD INDIE',
    limit: 12,
  ),
  (
    kind: 'trending',
    genre: 'ambient',
    title: 'Ambient & Lo-Fi Chill',
    subtitle: 'SOUNDCLOUD CHILL',
    limit: 12,
  ),
  (
    kind: 'trending',
    genre: 'pop',
    title: 'Pop Remixes & Flips',
    subtitle: 'SOUNDCLOUD POP',
    limit: 12,
  ),
];

Future<PulseFeedData> _fetchLivePulseFeed({
  required PreferredSoundSource source,
  required ListeningTasteState tasteState,
  required DirectYtMusicClient ytm,
  required DirectSoundCloudClient sc,
  bool forceRefresh = false,
}) async {
  final profile = tasteState.profile;
  try {
    if (source == PreferredSoundSource.soundCloud) {
      if (forceRefresh) {
        sc.clearDiscoverCache();
      }
      final scResults = await Future.wait<List<MediaTrack>>([
        sc
            .fetchDiscoverTracks(
              kind: 'trending',
              genre: 'all-music',
              limit: 16,
            )
            .catchError((_) => const <MediaTrack>[]),
        for (final def in _kSoundCloudHomeShelfDefs)
          sc
              .fetchDiscoverTracks(
                kind: def.kind,
                genre: def.genre,
                limit: def.limit,
              )
              .catchError((_) => const <MediaTrack>[]),
      ]);

      final trending = scResults[0];
      final scShelves = <MusicShelf>[];
      for (var i = 0; i < _kSoundCloudHomeShelfDefs.length; i++) {
        final tracks = scResults[i + 1];
        if (tracks.isEmpty) continue;
        final def = _kSoundCloudHomeShelfDefs[i];
        scShelves.add(
          MusicShelf(
            title: def.title,
            subtitle: def.subtitle,
            tracks: tracks,
          ),
        );
      }

      if (trending.isEmpty && scShelves.isEmpty) {
        return const PulseFeedData.offline(
          source: PreferredSoundSource.soundCloud,
          message: kIsWeb
              ? 'SoundCloud catalog is unavailable in this browser preview. Run on Android/iOS or switch to Local Library.'
              : 'Unable to reach SoundCloud right now. Check your connection or switch Sound Source in Account & Menu.',
        );
      }

      return PulseFeedData(
        ytmShelves: const [],
        soundCloudTrending:
            trending.isNotEmpty ? trending : scShelves.first.tracks,
        soundCloudShelves: scShelves,
        serverVaultTracks: const [],
        isFromLiveServer: true,
        personalized: profile.isPersonalized,
        tasteSummary: profile.displaySummary,
        listenAgainTracks: tasteState.recentTracks
            .where(
              (t) => !t.isLocalOrigin && t.provider == TrackProvider.soundcloud,
            )
            .toList(growable: false),
        source: PreferredSoundSource.soundCloud,
      );
    }

    final ytmShelves = await ytm
        .fetchHomeShelves(profile: profile, forceRefresh: forceRefresh)
        .catchError((_) => const <MusicShelf>[]);
    final meta = ytm.lastHomePageMeta;

    if (ytmShelves.isEmpty) {
      return const PulseFeedData.offline(
        source: PreferredSoundSource.ytMusic,
        message: kIsWeb
            ? 'Online catalogs are unavailable in this browser preview. Run on Android/iOS or open your Local Music Library.'
            : 'No internet connection detected. Connect to stream online music or play from your Local Music Library.',
      );
    }

    return PulseFeedData(
      ytmShelves: ytmShelves,
      soundCloudTrending: const [],
      soundCloudShelves: const [],
      serverVaultTracks: const [],
      isFromLiveServer: true,
      personalized: profile.isPersonalized,
      tasteSummary: profile.displaySummary,
      listenAgainTracks: tasteState.recentTracks
          .where(
            (t) => !t.isLocalOrigin && t.provider != TrackProvider.soundcloud,
          )
          .toList(growable: false),
      ytmHomeChips: meta.chips,
      ytmContinuationToken: meta.continuationToken,
      ytmVisitorData: meta.visitorData,
      source: PreferredSoundSource.ytMusic,
    );
  } catch (_) {
    return PulseFeedData.offline(source: source);
  }
}

final pulseFeedProvider = FutureProvider<PulseFeedData>((ref) async {
  final offlineMode = ref.watch(
    appSettingsProvider.select((s) => s.offlineMode),
  );
  final source = ref.watch(
    appSettingsProvider.select((s) => s.preferredSoundSource),
  );
  if (offlineMode) {
    return PulseFeedData.offline(
      source: source,
      message:
          'Offline Mode is on. Online catalogs and search are disabled — browse your Local Music Library.',
    );
  }

  var disposed = false;
  ref.onDispose(() => disposed = true);

  final cacheService = ref.read(homeFeedCacheServiceProvider);
  final tasteState = ref.read(listeningTasteProvider);
  final ytm = ref.read(directYtMusicClientProvider);
  final sc = ref.read(directSoundCloudClientProvider);
  final refreshEpoch = ref.watch(homeFeedRefreshEpochProvider);
  final forceRefresh =
      refreshEpoch > 0 || ref.read(homeFeedForceRefreshFlagProvider);

  void triggerSilentRevalidation() {
    final reveal = ref.read(startupRevealProvider);
    unawaited(() async {
      if (reveal != null) await reveal;
      if (disposed) return;
      final fresh = await _fetchLivePulseFeed(
        source: source,
        tasteState: tasteState,
        ytm: ytm,
        sc: sc,
        forceRefresh: true,
      );
      if (fresh.isOffline || fresh.isEmpty) return;
      await cacheService.save(fresh);
      if (disposed) return;
      final current = ref.read(homeFeedLiveOverlayProvider);
      ref.read(homeFeedLiveOverlayProvider.notifier).state =
          <PreferredSoundSource, PulseFeedData>{
        ...current,
        source: fresh,
      };
    }());
  }

  if (!forceRefresh) {
    // 1. Instant path: `main()` already verified live internet & hydrated cache.
    final preloaded = ref.read(initialOnlineCachedHomeFeedProvider)[source];
    if (preloaded != null && !preloaded.isEmpty && !preloaded.isOffline) {
      triggerSilentRevalidation();
      return preloaded;
    }

    // 2. Disk cache path (e.g., source switch or reload without main preload):
    //    only serve cached online catalog when live internet is confirmed.
    final diskCached = await cacheService.load(source);
    if (diskCached != null && !diskCached.isEmpty && !diskCached.isOffline) {
      final online = await cacheService.hasInternet();
      if (!online) {
        return PulseFeedData.offline(
          source: source,
          message: kIsWeb
              ? 'Online catalogs are unavailable in this browser preview. Run on Android/iOS or open your Local Music Library.'
              : 'No internet connection detected. Connect to stream online music or play from your Local Music Library.',
        );
      }
      triggerSilentRevalidation();
      return diskCached;
    }
  }

  // 3. Cold live fetch (first launch with empty cache, or explicit pull-to-refresh).
  final live = await _fetchLivePulseFeed(
    source: source,
    tasteState: tasteState,
    ytm: ytm,
    sc: sc,
    forceRefresh: forceRefresh,
  );
  if (!live.isOffline && !live.isEmpty) {
    await cacheService.save(live);
  }
  return live;
});

/// Direct on-device Radio Browser directory & playlist-unwrapper client.
final directRadioClientProvider = Provider<DirectRadioClient>((ref) {
  return DirectRadioClient();
});

/// Selected Radio country, category, and search filters for the Live Radio tab.
final radioCountryProvider = StateProvider<String>((ref) => 'PH');
final radioCategoryProvider = StateProvider<String>((ref) => 'top');
final radioSearchQueryProvider = StateProvider<String>((ref) => '');

final radioStationsProvider = FutureProvider<List<RadioStation>>((ref) async {
  final offlineMode = ref.watch(
    appSettingsProvider.select((s) => s.offlineMode),
  );
  if (offlineMode) {
    throw const SkiftOfflineException(
      'Offline Mode is on. Online Live Radio search and directory are disabled.',
    );
  }
  final country = ref.watch(radioCountryProvider);
  final category = ref.watch(radioCategoryProvider);
  final search = ref.watch(radioSearchQueryProvider);
  final client = ref.watch(directRadioClientProvider);

  try {
    return await client.fetchStations(
      category: category,
      country: country,
      searchQuery: search,
      limit: 48,
    );
  } catch (_) {
    throw const SkiftOfflineException(
      'Unable to reach Live Radio directory. Check your internet connection or play your Saved / Custom streams.',
    );
  }
});

final radioCountriesProvider =
    FutureProvider<List<RadioCountryEntry>>((ref) async {
  final offlineMode = ref.watch(
    appSettingsProvider.select((s) => s.offlineMode),
  );
  if (offlineMode) {
    return RadioCountryEntry.curated;
  }
  final client = ref.watch(directRadioClientProvider);
  try {
    return await client.fetchCountries(limit: 64);
  } catch (_) {
    return RadioCountryEntry.curated;
  }
});

/// Persisted Saved Stations, Recently Tuned history, and user Custom Streams
/// mirroring `radio-player.js` (`skift_ds_radio_favs_v1`, `recent`, `custom`).
class RadioVaultState {
  RadioVaultState({
    this.saved = const [],
    this.recent = const [],
    this.custom = const [],
    this.activeStation,
  });

  final List<RadioStation> saved;
  final List<RadioStation> recent;
  final List<RadioStation> custom;
  final RadioStation? activeStation;

  bool isSaved(RadioStation st) =>
      saved.any((x) => x.stableKey == st.stableKey);

  RadioVaultState copyWith({
    List<RadioStation>? saved,
    List<RadioStation>? recent,
    List<RadioStation>? custom,
    RadioStation? activeStation,
  }) {
    return RadioVaultState(
      saved: saved ?? this.saved,
      recent: recent ?? this.recent,
      custom: custom ?? this.custom,
      activeStation: activeStation ?? this.activeStation,
    );
  }
}

final radioVaultProvider =
    StateNotifierProvider<RadioVaultNotifier, RadioVaultState>((ref) {
  return RadioVaultNotifier(ref: ref);
});

class RadioVaultNotifier extends StateNotifier<RadioVaultState> {
  RadioVaultNotifier({Ref? ref})
      : _ref = ref,
        super(RadioVaultState()) {
    _hydrate();
  }

  final Ref? _ref;

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      List<RadioStation> decodeList(String key) {
        final raw = prefs.getString(key);
        if (raw == null || raw.isEmpty) return const [];
        final decoded = jsonDecode(raw);
        if (decoded is! List) return const [];
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(RadioStation.fromJson)
            .where((s) => s.streamUrl.isNotEmpty)
            .toList();
      }

      final saved = decodeList(_kRadioSavedStationsKey);
      state = state.copyWith(
        saved: saved,
        recent: decodeList(_kRadioRecentStationsKey),
        custom: decodeList(_kRadioCustomStreamsKey),
      );
      _mirrorSavedRadioIds(saved);
    } catch (_) {
      // Safe fallback in headless tests.
    }
  }

  Future<void> reloadFromStorage() => _hydrate();

  void _mirrorSavedRadioIds(List<RadioStation> saved) {
    final ref = _ref;
    if (ref == null || saved.isEmpty) return;
    try {
      final next = Set<String>.from(ref.read(favoriteTrackIdsProvider));
      for (final st in saved) {
        final id = st.toMediaTrack().id;
        if (id.isNotEmpty) next.add(id);
      }
      ref.read(favoriteTrackIdsProvider.notifier).state = next;
    } catch (_) {}
  }

  Future<void> _saveList(String key, List<RadioStation> list) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        key,
        jsonEncode(list.map((s) => s.toJson()).toList()),
      );
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  void setActiveStation(RadioStation station) {
    final key = station.stableKey;
    final nextRecent = [
      station,
      ...state.recent.where((s) => s.stableKey != key),
    ].take(30).toList();
    state = state.copyWith(activeStation: station, recent: nextRecent);
    unawaited(_saveList(_kRadioRecentStationsKey, nextRecent));
  }

  Future<void> toggleSaved(RadioStation station) async {
    final key = station.stableKey;
    final exists = state.saved.any((s) => s.stableKey == key);
    final nextSaved = exists
        ? state.saved.where((s) => s.stableKey != key).toList()
        : [station, ...state.saved];
    state = state.copyWith(saved: nextSaved);
    await _saveList(_kRadioSavedStationsKey, nextSaved);
  }

  Future<RadioStation> addCustomStream({
    required String name,
    required String streamUrl,
    String country = '',
  }) async {
    final cleanName = name.trim();
    final cleanUrl = streamUrl.trim();
    final cleanCountry = country.trim();
    final station = RadioStation(
      uuid: 'custom_${DateTime.now().millisecondsSinceEpoch}',
      name: cleanName.isEmpty ? 'Custom Radio' : cleanName,
      streamUrl: cleanUrl,
      country: cleanCountry.isEmpty ? 'Custom Stream' : cleanCountry,
      codec: 'STREAM',
      isCustom: true,
    );
    final nextCustom = [
      station,
      ...state.custom.where((s) => s.streamUrl != cleanUrl),
    ];
    state = state.copyWith(custom: nextCustom);
    await _saveList(_kRadioCustomStreamsKey, nextCustom);
    return station;
  }

  Future<void> removeCustomStream(String stableKey) async {
    final nextCustom =
        state.custom.where((s) => s.stableKey != stableKey).toList();
    state = state.copyWith(custom: nextCustom);
    await _saveList(_kRadioCustomStreamsKey, nextCustom);
  }
}

/// Persisted romanization toggle (Hangul / Japanese Kana / Cyrillic / Greek).
final lyricsRomanizeProvider =
    StateNotifierProvider<LyricsRomanizeNotifier, bool>((ref) {
  return LyricsRomanizeNotifier(ref: ref);
});

class LyricsRomanizeNotifier extends StateNotifier<bool> {
  LyricsRomanizeNotifier({Ref? ref})
      : _ref = ref,
        super(false) {
    _hydrate();
  }

  final Ref? _ref;

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      state = prefs.getBool(_kLyricsRomanizeKey) ?? false;
    } catch (_) {}
  }

  Future<void> reloadFromStorage() => _hydrate();

  Future<void> toggle() => setEnabled(!state);

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kLyricsRomanizeKey, enabled);
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }
}

/// Persisted per-track manual lyric sync offsets in milliseconds.
/// Positive delays lyrics (if they appear early); negative advances them.
final lyricsOffsetMapProvider =
    StateNotifierProvider<LyricsOffsetNotifier, Map<String, int>>((ref) {
  return LyricsOffsetNotifier(ref: ref);
});

class LyricsOffsetNotifier extends StateNotifier<Map<String, int>> {
  LyricsOffsetNotifier({Ref? ref})
      : _ref = ref,
        super(const {}) {
    _hydrate();
  }

  final Ref? _ref;

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final raw = prefs.getString(_kLyricsOffsetsKey);
      if (raw == null || raw.isEmpty) {
        state = const {};
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final next = <String, int>{};
        decoded.forEach((k, v) {
          if (v is num) next[k] = v.round().clamp(-240000, 240000);
        });
        state = next;
      }
    } catch (_) {}
  }

  Future<void> reloadFromStorage() => _hydrate();

  int offsetFor(String trackKey) => state[trackKey] ?? 0;

  Future<void> setOffset(String trackKey, int offsetMs) async {
    final clamped = offsetMs.clamp(-240000, 240000);
    final next = Map<String, int>.from(state);
    if (clamped == 0) {
      next.remove(trackKey);
    } else {
      next[trackKey] = clamped;
    }
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLyricsOffsetsKey, jsonEncode(next));
      _scheduleLibraryCloudSync(_ref);
    } catch (_) {}
  }

  Future<void> nudge(String trackKey, int deltaMs) {
    return setOffset(trackKey, offsetFor(trackKey) + deltaMs);
  }
}

/// Synced & plain lyrics provider for the active track using the direct
/// on-device multi-provider engine (zero PHP backend needed, with optional
/// Skift Web fallback if configured).
final activeTrackLyricsProvider = FutureProvider.autoDispose
    .family<LyricsDocument, MediaTrack>((ref, track) async {
  if (track.isLive) return const LyricsDocument.empty();

  final direct = ref.read(directLyricsClientProvider);
  final api = ref.read(apiClientProvider);
  // Sample the active stream once. A skipped track must not subscribe to
  // subsequent playback changes or restart its request during disposal.
  final playback = ref.read(audioControllerProvider);
  final liveDurSec =
      playback.currentTrack?.id == track.id && playback.duration.inSeconds > 10
          ? playback.duration.inSeconds
          : null;

  try {
    return await direct.fetchLyricsForTrack(
      track,
      durationOverrideSec: liveDurSec,
      optionalBackend: api,
    );
  } catch (_) {
    return const LyricsDocument.empty();
  }
});

/// Shared in-app Spotify WebView session & Pathfinder GraphQL client so login
/// on [AuthScreen] and playlist sync in Library reuse the same `sp_dc` token.
final spotifyWebSessionServiceProvider =
    Provider<SpotifyWebSessionService>((ref) {
  return SpotifyWebSessionService();
});

/// Singleton authentication service (Supabase Cloud Auth + Google,
/// Facebook, and Spotify login). Override in tests with local vault storage.
final authServiceProvider = Provider<SkiftAuthService>((ref) {
  return SkiftAuthService.cloud(
    config: ref.read(appConfigProvider),
    spotifyWebSession: ref.read(spotifyWebSessionServiceProvider),
  );
});

/// Singleton Supabase cloud library & FX sync client (`public.user_sync_state`).
final cloudSyncServiceProvider = Provider<SkiftCloudSyncService>((ref) {
  return SkiftCloudSyncService(config: ref.read(appConfigProvider));
});

/// Singleton cross-device QR login service (`api-qr-auth.php` + session bridge).
final qrAuthServiceProvider = Provider<QrAuthService>((ref) {
  return QrAuthService(config: ref.read(appConfigProvider));
});

/// Marks local library state dirty and schedules a debounced cloud push when
/// a cloud-synced account is signed in.
void _scheduleLibraryCloudSync(
  Ref? ref, {
  bool immediate = false,
  bool playlistsChanged = false,
}) {
  if (ref == null) return;
  try {
    ref.read(authProvider.notifier).scheduleAutoSync(
          immediate: immediate,
          playlistsChanged: playlistsChanged,
        );
  } catch (_) {
    // Safe fallback when providers run in isolated unit-test containers.
  }
}

/// Reloads every user-library, studio, and preference notifier from
/// `SharedPreferences` after a cloud pull, sign-in reconcile, or backup restore.
Future<void> reloadAllCloudSyncedProviders(Ref ref) async {
  Future<void> safeRun(Future<void> Function() fn) async {
    try {
      await fn();
    } catch (_) {}
  }

  await Future.wait(<Future<void>>[
    safeRun(() => ref.read(radioVaultProvider.notifier).reloadFromStorage()),
    safeRun(
      () => ref.read(listeningTasteProvider.notifier).reloadFromStorage(),
    ),
    safeRun(() => ref.read(audioFxProvider.notifier).reloadFromStorage()),
    safeRun(
      () => ref.read(lyricsOffsetMapProvider.notifier).reloadFromStorage(),
    ),
    safeRun(
      () => ref.read(lyricsRomanizeProvider.notifier).reloadFromStorage(),
    ),
    safeRun(
      () => ref.read(recentSearchesProvider.notifier).reloadFromStorage(),
    ),
    safeRun(
      () => ref.read(listeningStatsProvider.notifier).reloadFromStorage(),
    ),
    safeRun(() => ref.read(spotifySyncProvider.notifier).reloadFromStorage()),
    safeRun(() => ref.read(themeModeProvider.notifier).reloadFromStorage()),
    safeRun(() => ref.read(appSettingsProvider.notifier).reloadFromStorage()),
  ]);
}

/// Global reactive authentication state hydrated from encrypted on-device storage.
final bugReportServiceProvider = Provider<BugReportService>((ref) {
  return BugReportService(config: ref.watch(appConfigProvider));
});

final authProvider = StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(
    ref.read(authServiceProvider),
    cloudSync: ref.read(cloudSyncServiceProvider),
    onCloudStatePulled: () => reloadAllCloudSyncedProviders(ref),
  );
});

/// Remote beta kill-switch enforcement is disabled by default for instant
/// cold-start launch; widget tests can still opt in explicitly via overrides.
final appAccessGateEnabledProvider = Provider<bool>((ref) => false);

/// Optional startup snapshot hydrated in `main.dart` before the first frame so
/// locked installs render the lock screen immediately without flashing content.
final initialAppAccessStateProvider = Provider<AppAccessState?>((ref) => null);

/// Singleton Supabase remote beta kill-switch & 24h offline lease verifier.
final appAccessServiceProvider = Provider<AppAccessService>((ref) {
  return AppAccessService(config: ref.watch(appConfigProvider));
});

/// Global remote access controller applied to BOTH logged-in and local/guest
/// installs, re-checking on startup, resume, auth changes, and every 10 minutes.
final appAccessProvider =
    StateNotifierProvider<AppAccessController, AppAccessState>((ref) {
  final enabled = ref.watch(appAccessGateEnabledProvider);
  final controller = AppAccessController(
    service: ref.read(appAccessServiceProvider),
    readSession: () => ref.read(authProvider).session,
    enabled: enabled,
    initialState: ref.read(initialAppAccessStateProvider),
    onAccessBlocked: () {
      try {
        unawaited(ref.read(audioControllerProvider.notifier).stop());
      } catch (_) {}
    },
  );
  ref.listen<AuthState>(authProvider, (prev, next) {
    final prevToken = prev?.session?.accessToken;
    final nextToken = next.session?.accessToken;
    if (prevToken != nextToken) {
      unawaited(controller.onAuthSessionChanged());
    }
  });
  return controller;
});

/// Singleton Spotify Web API v1 playlist synchronization client.
final spotifySyncServiceProvider = Provider<SpotifyPlaylistSyncService>((ref) {
  return SpotifyPlaylistSyncService();
});

/// Singleton YouTube Data API v3 playlist importer for Google-authenticated users.
final youtubeMusicSyncServiceProvider =
    Provider<YouTubeMusicPlaylistSyncService>((ref) {
  return YouTubeMusicPlaylistSyncService();
});

/// Zero-login Levyra-style Spotify Embed + Pathfinder GraphQL playlist importer.
final levyraSpotifyImporterProvider =
    Provider<LevyraSpotifyPlaylistImporter>((ref) {
  return LevyraSpotifyPlaylistImporter();
});

/// Unified zero-login multi-provider playlist importer (Tidal, YouTube Music,
/// Deezer, Apple Music, SoundCloud, Qobuz, Spotify, and M3U/plain tracklists).
final multiProviderPlaylistImporterProvider =
    Provider<MultiProviderPlaylistImporter>((ref) {
  return MultiProviderPlaylistImporter(
    spotifyImporter: ref.read(levyraSpotifyImporterProvider),
    ytMusicClient: ref.read(directYtMusicClientProvider),
    soundCloudClient: ref.read(directSoundCloudClientProvider),
  );
});

/// Global reactive external playlist sync & import state.
///
/// Automatically syncs all Spotify playlists whenever a user signs in with
/// Spotify and clears Spotify-only playlists when that user signs out while
/// keeping playlists imported from Tidal and other providers intact.
final spotifySyncProvider =
    StateNotifierProvider<SpotifySyncController, SpotifySyncState>((ref) {
  final controller = SpotifySyncController(
    ref,
    ref.read(spotifySyncServiceProvider),
    linkImporter: ref.read(levyraSpotifyImporterProvider),
    multiImporter: ref.read(multiProviderPlaylistImporterProvider),
    ytMusicService: ref.read(youtubeMusicSyncServiceProvider),
    webSessionService: ref.read(spotifyWebSessionServiceProvider),
  );
  ref.listen<AuthState>(authProvider, (prev, next) {
    final prevSession = prev?.session;
    final nextSession = next.session;
    final nextIsSpotify =
        nextSession?.user.provider == AuthProviderType.spotify;
    final prevWasSpotify =
        prevSession?.user.provider == AuthProviderType.spotify;
    final prevWasGoogle = prevSession?.user.provider == AuthProviderType.google;

    if (nextIsSpotify &&
        nextSession != null &&
        prevSession?.accessToken != nextSession.accessToken) {
      unawaited(controller.syncAllPlaylists());
    } else if (prevWasSpotify && nextSession == null) {
      unawaited(controller.disconnectSpotifyWebSession());
      unawaited(controller.clearSyncedPlaylists(onlySpotify: true));
    } else if (prevWasGoogle && nextSession == null) {
      unawaited(controller.clearGoogleYouTubeToken());
    }
  });
  return controller;
});

const String _kFollowedArtistsKey = 'skift_followed_artists_v1';

/// Persisted set of starred / followed artist keys (`browseId` or normalized name).
final followedArtistsProvider =
    StateNotifierProvider<FollowedArtistsNotifier, Set<String>>((ref) {
  return FollowedArtistsNotifier();
});

class FollowedArtistsNotifier extends StateNotifier<Set<String>> {
  FollowedArtistsNotifier() : super(const <String>{}) {
    unawaited(_hydrate());
  }

  static String keyFor({String browseId = '', required String artistName}) {
    final bid = browseId.trim();
    if (bid.isNotEmpty) return 'id:$bid';
    return 'name:${artistName.trim().toLowerCase()}';
  }

  bool isFollowed({String browseId = '', required String artistName}) {
    final idKey = browseId.trim().isNotEmpty ? 'id:${browseId.trim()}' : '';
    final nameKey = 'name:${artistName.trim().toLowerCase()}';
    return (idKey.isNotEmpty && state.contains(idKey)) ||
        state.contains(nameKey);
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_kFollowedArtistsKey);
      if (saved != null && saved.isNotEmpty) {
        state = saved.toSet();
      }
    } catch (_) {}
  }

  Future<bool> toggle({
    String browseId = '',
    required String artistName,
  }) async {
    final primaryKey = keyFor(browseId: browseId, artistName: artistName);
    final nameKey = 'name:${artistName.trim().toLowerCase()}';
    final currentlyFollowed =
        isFollowed(browseId: browseId, artistName: artistName);
    final next = Set<String>.from(state);
    if (currentlyFollowed) {
      next.remove(primaryKey);
      next.remove(nameKey);
    } else {
      next.add(primaryKey);
    }
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kFollowedArtistsKey, next.toList());
    } catch (_) {}
    return !currentlyFollowed;
  }
}

/// Direct Cloudflare R2 catalog & downloader for Skift's `vinyl-videos`
/// bucket (`https://vinyl-videos.larrbi.app`).
final vinylR2VideoCatalogProvider = Provider<VinylR2VideoCatalogService>(
  (ref) => VinylR2VideoCatalogService(),
);
