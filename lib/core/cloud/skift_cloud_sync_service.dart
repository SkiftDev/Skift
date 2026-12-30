import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/playback_session.dart';
import '../taste/discovery.dart';
import '../stats/listening_journal.dart';
import '../auth/auth_models.dart';
import '../config/app_config.dart';

/// Callback used to obtain a fresh, non-expired [AuthSession] before or after
/// a `401 Unauthorized` response from Supabase PostgREST.
typedef CloudSessionRefresher = Future<AuthSession?> Function({
  bool forceRefresh,
});

/// Structured snapshot synced with `public.user_sync_state` (and paired
/// `public.user_playlists`) in Supabase.
///
/// Mirrors the local `SharedPreferences` keys used across `skift_app` so
/// liked tracks, listening history, FX presets, AutoEQ calibration, saved radio
/// stations, custom streams, lyrics offsets, playlists, listening stats, recent
/// searches, and studio preferences stay in sync with `larrbi.app`.
class SkiftCloudSyncSnapshot {
  const SkiftCloudSyncSnapshot({
    this.likedTracks = const <dynamic>[],
    this.listeningHistory = const <dynamic>[],
    this.fxPresets = const <dynamic>[],
    this.activeAutoEq,
    this.radioSavedStations = const <dynamic>[],
    this.radioCustomStreams = const <dynamic>[],
    this.lyricsOffsets = const <String, dynamic>{},
    this.preferences = const <String, dynamic>{},
    this.playlists = const <dynamic>[],
    this.deviceSource = 'app',
    this.updatedAt,
  });

  final List<dynamic> likedTracks;
  final List<dynamic> listeningHistory;
  final List<dynamic> fxPresets;
  final Map<String, dynamic>? activeAutoEq;
  final List<dynamic> radioSavedStations;
  final List<dynamic> radioCustomStreams;
  final Map<String, dynamic> lyricsOffsets;
  final Map<String, dynamic> preferences;
  final List<dynamic> playlists;
  final String deviceSource;
  final DateTime? updatedAt;

  bool get isEmpty =>
      likedTracks.isEmpty &&
      listeningHistory.isEmpty &&
      fxPresets.isEmpty &&
      activeAutoEq == null &&
      radioSavedStations.isEmpty &&
      radioCustomStreams.isEmpty &&
      lyricsOffsets.isEmpty &&
      preferences.isEmpty &&
      playlists.isEmpty;

  SkiftCloudSyncSnapshot copyWith({
    List<dynamic>? likedTracks,
    List<dynamic>? listeningHistory,
    List<dynamic>? fxPresets,
    Map<String, dynamic>? activeAutoEq,
    bool clearActiveAutoEq = false,
    List<dynamic>? radioSavedStations,
    List<dynamic>? radioCustomStreams,
    Map<String, dynamic>? lyricsOffsets,
    Map<String, dynamic>? preferences,
    List<dynamic>? playlists,
    String? deviceSource,
    DateTime? updatedAt,
  }) {
    return SkiftCloudSyncSnapshot(
      likedTracks: likedTracks ?? this.likedTracks,
      listeningHistory: listeningHistory ?? this.listeningHistory,
      fxPresets: fxPresets ?? this.fxPresets,
      activeAutoEq:
          clearActiveAutoEq ? null : (activeAutoEq ?? this.activeAutoEq),
      radioSavedStations: radioSavedStations ?? this.radioSavedStations,
      radioCustomStreams: radioCustomStreams ?? this.radioCustomStreams,
      lyricsOffsets: lyricsOffsets ?? this.lyricsOffsets,
      preferences: preferences ?? this.preferences,
      playlists: playlists ?? this.playlists,
      deviceSource: deviceSource ?? this.deviceSource,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Exact column payload for `public.user_sync_state`.
  Map<String, dynamic> toRow(String userId) => <String, dynamic>{
        'user_id': userId,
        'liked_tracks': likedTracks,
        'listening_history': listeningHistory,
        'fx_presets': fxPresets,
        'active_autoeq': activeAutoEq,
        'radio_saved_stations': radioSavedStations,
        'radio_custom_streams': radioCustomStreams,
        'lyrics_offsets': lyricsOffsets,
        'preferences': preferences,
        'device_source': deviceSource,
      };

  /// Complete JSON payload for `public.cloud_backups.backup_json` including
  /// playlists (matches `user_get_account_overview()` in `schema.sql`).
  Map<String, dynamic> toBackupMap(String userId) => <String, dynamic>{
        ...toRow(userId),
        'playlists': playlists,
      };

  static SkiftCloudSyncSnapshot fromRow(
    Map<String, dynamic> row, {
    List<dynamic>? playlistsOverride,
  }) {
    return SkiftCloudSyncSnapshot(
      likedTracks: _asList(row['liked_tracks']),
      listeningHistory: _asList(row['listening_history']),
      fxPresets: _asList(row['fx_presets']),
      activeAutoEq: _asNullableMap(row['active_autoeq']),
      radioSavedStations: _asList(row['radio_saved_stations']),
      radioCustomStreams: _asList(row['radio_custom_streams']),
      lyricsOffsets: _asMap(row['lyrics_offsets']),
      preferences: _asMap(row['preferences']),
      playlists: playlistsOverride ?? _asList(row['playlists']),
      deviceSource: (row['device_source'] ?? 'web').toString(),
      updatedAt: DateTime.tryParse((row['updated_at'] ?? '').toString()),
    );
  }

  static List<dynamic> _asList(dynamic value) =>
      value is List ? List<dynamic>.from(value) : const <dynamic>[];

  static Map<String, dynamic> _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : const <String, dynamic>{};

  static Map<String, dynamic>? _asNullableMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : null;
}

/// Sync status returned after pulling or pushing cloud library state.
class CloudSyncResult {
  const CloudSyncResult({
    required this.synced,
    required this.direction,
    this.updatedAt,
    this.errorMessage,
  });

  final bool synced;
  final String direction; // 'pulled', 'pushed', 'merged', 'skipped', 'error'
  final DateTime? updatedAt;
  final String? errorMessage;

  bool get modifiedLocal =>
      direction == 'pulled' || direction == 'merged' || direction == 'reset';
}

/// Summary metadata for a named snapshot in `public.cloud_backups`.
class CloudBackupSummary {
  const CloudBackupSummary({
    required this.id,
    required this.label,
    required this.checksumSha256,
    required this.createdAt,
    required this.updatedAt,
    this.likedCount = 0,
    this.historyCount = 0,
    this.presetsCount = 0,
    this.radioCount = 0,
    this.playlistsCount = 0,
  });

  final String id;
  final String label;
  final String checksumSha256;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int likedCount;
  final int historyCount;
  final int presetsCount;
  final int radioCount;
  final int playlistsCount;

  static CloudBackupSummary fromRow(Map<String, dynamic> row) {
    final backupRaw = row['backup_json'];
    final backupMap = backupRaw is Map
        ? Map<String, dynamic>.from(backupRaw)
        : const <String, dynamic>{};
    int listLen(String key) =>
        backupMap[key] is List ? (backupMap[key] as List).length : 0;

    final now = DateTime.now().toUtc();
    return CloudBackupSummary(
      id: (row['id'] ?? '').toString(),
      label: (row['label'] ?? 'Cloud Snapshot').toString(),
      checksumSha256: (row['checksum_sha256'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((row['created_at'] ?? '').toString()) ?? now,
      updatedAt:
          DateTime.tryParse((row['updated_at'] ?? '').toString()) ?? now,
      likedCount: listLen('liked_tracks'),
      historyCount: listLen('listening_history'),
      presetsCount: listLen('fx_presets'),
      radioCount: listLen('radio_saved_stations'),
      playlistsCount: listLen('playlists'),
    );
  }
}

/// Bidirectional cloud sync client talking to Supabase PostgREST
/// (`/rest/v1/user_sync_state`, `/rest/v1/user_playlists`,
/// `/rest/v1/cloud_backups`) using `apikey` + authenticated user JWT.
class SkiftCloudSyncService {
  SkiftCloudSyncService({
    required SkiftAppConfig config,
    Dio? dio,
  })  : _config = config,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
                headers: const <String, dynamic>{
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
              ),
            );

  static const String _kLikedTracksKey = 'skift_liked_tracks_v1';
  static const String _kListeningHistoryKey = 'skift_listening_history_v1';
  static const String _kSavedFxPresetsKey = 'skift_saved_fx_presets_v1';
  static const String _kActiveAutoEqKey = 'skift_active_autoeq_v1';
  static const String _kRadioSavedStationsKey = 'skift_radio_saved_stations_v1';
  static const String _kRadioRecentStationsKey =
      'skift_radio_recent_stations_v1';
  static const String _kRadioCustomStreamsKey = 'skift_radio_custom_streams_v1';
  static const String _kLyricsOffsetsKey = 'skift_lyrics_offsets_v1';
  static const String _kLyricsRomanizeKey = 'skift_lyrics_romanize_v1';
  static const String _kRecentSearchesKey = 'skift_recent_searches_v1';
  static const String _kListeningStatsKey = 'skift_listening_stats_v1';
  static const String _kStreamQualityKey = 'skift_stream_quality_v1';
  static const String _kThemeModeKey = 'skift_theme_mode_v1';
  static const String _kSpotifyPlaylistsCacheKey =
      'skift_spotify_synced_playlists_v1';

  // User preference keys synced inside `user_sync_state.preferences['app_settings']`.
  // Offline mode is intentionally excluded so syncing cannot lock another device offline.
  static const Map<String, String> _kSyncedBoolSettingKeys = <String, String>{
    'hapticsEnabled': 'skift_haptics_enabled_v1',
    'soundsEnabled': 'skift_ui_sounds_enabled_v1',
    'reduceMotion': 'skift_reduce_motion_v1',
    'videoModeEnabled': 'skift_video_mode_enabled_v1',
    'playerAdaptiveColor': 'skift_player_adaptive_color_v1',
    'mixifyAdaptiveColor': 'skift_mixify_adaptive_color_v1',
    'horizonAdaptiveColor': 'skift_horizon_adaptive_color_v1',
    'lumaAdaptiveColor': 'skift_luma_adaptive_color_v1',
    'vinylAdaptiveColor': 'skift_vinyl_adaptive_color_v1',
    'vinylDeckSpinEnabled': 'skift_vinyl_deck_spin_v1',
    'vinylDeckFullCover': 'skift_vinyl_deck_full_cover_v1',
    'vinylDeckAtmosphereFx': 'skift_vinyl_deck_atmosphere_fx_v1',
    'vinylDeckLiquidGlassBg': 'skift_vinyl_deck_liquid_glass_bg_v1',
    'vinylDeckFlashingLyrics': 'skift_vinyl_deck_flashing_lyrics_v1',
    'vinylDeckReduceGlow': 'skift_vinyl_deck_reduce_glow_v1',
    'minimalColorScheme': 'skift_minimal_color_scheme_v1',
    'fixedUsbVolGuardEnabled': 'skift_fixed_usb_vol_guard_v1',
    'fixedUsbVolAutoPause': 'skift_fixed_usb_vol_auto_pause_v1',
    'fixedUsbVolLock': 'skift_fixed_usb_vol_lock_v1',
    'gaplessPlayback': 'skift_gapless_playback_v1',
    'cellularDataSaver': 'skift_cellular_data_saver_v1',
    'autoCacheCovers': 'skift_auto_cache_covers_v1',
    'horizonShowCoverStamp': 'skift_horizon_show_cover_stamp_v1',
  };

  static const Map<String, String> _kSyncedStringSettingKeys = <String, String>{
    'playerAppearance': 'skift_player_appearance_v1',
    'spatialAudioService': 'skift_spatial_audio_service_v1',
    'vinylDeckSpeed': 'skift_vinyl_deck_speed_v1',
    'vinylDeckBackgroundStyle': 'skift_vinyl_deck_background_style_v1',
    'lumaAuraShape': 'skift_luma_aura_shape_v1',
    'lumaAuraPolarity': 'skift_luma_aura_polarity_v1',
    'horizonFlashLyricsStyle': 'skift_horizon_flash_lyrics_style_v1',
    'horizonCoverTransitionStyle': 'skift_horizon_cover_transition_style_v1',
    'preferredSoundSource': 'skift_preferred_sound_source_v1',
    'colorScheme': 'skift_app_color_scheme_v1',
    'minimalToggleColor': 'skift_minimal_toggle_color_v1',
    'minimalAudioOutputColor': 'skift_minimal_audio_output_color_v1',
    'fontFamily': 'skift_app_font_family_v1',
    'screenSize': 'skift_app_screen_size_v1',
    'iconFamily': 'skift_app_icon_family_v1',
    'uiStyle': 'skift_app_ui_style_v1',
    'minxM3eVariant': 'skift_minx_m3e_variant_v1',
    'minxM3eColorScheme': 'skift_minx_m3e_color_scheme_v1',
    'navigationBarStyle': 'skift_navigation_bar_style_v1',
    'floatingNavPillAccent': 'skift_floating_nav_pill_accent_v1',
    'floatingNavPillSurface': 'skift_floating_nav_pill_surface_v1',
  };

  static const String _kCloudSyncLastUpdatedKey =
      'skift_cloud_sync_updated_at_v1';
  static const String _kCloudSyncDirtyKey = 'skift_cloud_sync_dirty_v1';
  static const String _kCloudSyncPlaylistsDirtyKey =
      'skift_cloud_sync_playlists_dirty_v1';
  static const String _kCloudSyncLocalModifiedAtKey =
      'skift_cloud_sync_local_modified_at_v1';
  static const String _kLocalDataOwnerUserIdKey =
      'skift_local_data_owner_user_id_v1';
  static const String _kLastPlayedTrackKey = 'skift_last_played_track_v1';

  final SkiftAppConfig _config;
  final Dio _dio;

  bool canSyncSession(AuthSession? session) {
    if (!_config.isSupabaseConfigured || session == null) return false;
    if (session.user.syncMode != AccountSyncMode.cloudSynced) return false;
    final token = session.accessToken.trim();
    return token.isNotEmpty && !token.startsWith('skift_local_');
  }

  Map<String, dynamic> _headers(String accessToken, {String? prefer}) =>
      <String, dynamic>{
        'apikey': _config.supabasePublishableKey,
        'Authorization': 'Bearer ${accessToken.trim()}',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (prefer != null) 'Prefer': prefer,
      };

  /// Marks local library state as having unpushed changes so the next
  /// auto-sync, app resume, or session reconcile pushes rather than overwriting.
  Future<void> markLocalDirty({bool playlistsChanged = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kCloudSyncDirtyKey, true);
      await prefs.setString(
        _kCloudSyncLocalModifiedAtKey,
        DateTime.now().toUtc().toIso8601String(),
      );
      if (playlistsChanged) {
        await prefs.setBool(_kCloudSyncPlaylistsDirtyKey, true);
      }
    } catch (_) {
      // Safe fallback in headless/ephemeral test environments.
    }
  }

  /// Returns `true` when local library mutations have not yet been pushed.
  Future<bool> hasPendingLocalChanges() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_kCloudSyncDirtyKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _hasPendingPlaylistChanges() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_kCloudSyncPlaylistsDirtyKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _markSynced(DateTime? serverUpdatedAt) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ts = (serverUpdatedAt ?? DateTime.now().toUtc()).toIso8601String();
      await prefs.setString(_kCloudSyncLastUpdatedKey, ts);
      await prefs.setBool(_kCloudSyncDirtyKey, false);
      await prefs.setBool(_kCloudSyncPlaylistsDirtyKey, false);
    } catch (_) {}
  }

  /// Reads the current local `SharedPreferences` library/studio snapshot.
  Future<SkiftCloudSyncSnapshot> readLocalSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    final preferences = _readLocalPreferences(prefs);
    final playlists = _readLocalPlaylists(prefs);
    return SkiftCloudSyncSnapshot(
      likedTracks: _decodeList(prefs.getString(_kLikedTracksKey)),
      listeningHistory: _decodeList(prefs.getString(_kListeningHistoryKey)),
      fxPresets: _decodeList(prefs.getString(_kSavedFxPresetsKey)),
      activeAutoEq: _decodeNullableMap(prefs.getString(_kActiveAutoEqKey)),
      radioSavedStations: _decodeList(prefs.getString(_kRadioSavedStationsKey)),
      radioCustomStreams: _decodeList(prefs.getString(_kRadioCustomStreamsKey)),
      lyricsOffsets: _decodeMap(prefs.getString(_kLyricsOffsetsKey)),
      preferences: preferences,
      playlists: playlists,
      updatedAt: DateTime.tryParse(
        prefs.getString(_kCloudSyncLastUpdatedKey) ?? '',
      ),
    );
  }

  Map<String, dynamic> _readLocalPreferences(SharedPreferences prefs) {
    final out = <String, dynamic>{};

    final recentSearches = prefs.getStringList(_kRecentSearchesKey);
    if (recentSearches != null && recentSearches.isNotEmpty) {
      out['recent_searches'] = List<String>.from(recentSearches.take(12));
    }

    final radioRecent = _decodeList(prefs.getString(_kRadioRecentStationsKey));
    if (radioRecent.isNotEmpty) {
      out['radio_recent_stations'] = radioRecent;
    }

    final listeningStats =
        _decodeNullableMap(prefs.getString(_kListeningStatsKey));
    if (listeningStats != null && listeningStats.isNotEmpty) {
      out['listening_stats'] = listeningStats;
    }

    final streamQuality = prefs.getString(_kStreamQualityKey);
    if (streamQuality != null && streamQuality.trim().isNotEmpty) {
      out['stream_quality'] = streamQuality.trim();
    }

    if (prefs.containsKey(_kLyricsRomanizeKey)) {
      out['lyrics_romanize'] = prefs.getBool(_kLyricsRomanizeKey) ?? false;
    }

    final themeMode = prefs.getString(_kThemeModeKey);
    if (themeMode != null && themeMode.trim().isNotEmpty) {
      out['theme_mode'] = themeMode.trim();
    }

    final appSettings = <String, dynamic>{};
    for (final entry in _kSyncedBoolSettingKeys.entries) {
      if (prefs.containsKey(entry.value)) {
        appSettings[entry.key] = prefs.getBool(entry.value);
      }
    }
    for (final entry in _kSyncedStringSettingKeys.entries) {
      final raw = prefs.getString(entry.value);
      if (raw != null && raw.trim().isNotEmpty) {
        appSettings[entry.key] = raw.trim();
      }
    }
    if (appSettings.isNotEmpty) {
      out['app_settings'] = appSettings;
    }

    return out;
  }

  List<dynamic> _readLocalPlaylists(SharedPreferences prefs) {
    final raw = prefs.getString(_kSpotifyPlaylistsCacheKey);
    if (raw == null || raw.trim().isEmpty) return const <dynamic>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['playlists'] is List) {
        return List<dynamic>.from(decoded['playlists'] as List);
      }
      if (decoded is List) {
        return List<dynamic>.from(decoded);
      }
    } catch (_) {}
    return const <dynamic>[];
  }

  /// Writes a pulled or merged cloud snapshot back into local `SharedPreferences`.
  ///
  /// When [overwriteEmpty] is `true` (explicit pull or backup restore), empty
  /// remote collections overwrite local collections so unlikes/deletions sync
  /// cleanly across devices.
  Future<void> applyCloudSnapshotLocally(
    SkiftCloudSyncSnapshot snapshot, {
    bool overwriteEmpty = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    if (overwriteEmpty || snapshot.likedTracks.isNotEmpty) {
      await prefs.setString(_kLikedTracksKey, jsonEncode(snapshot.likedTracks));
    }
    if (overwriteEmpty || snapshot.listeningHistory.isNotEmpty) {
      await prefs.setString(
        _kListeningHistoryKey,
        jsonEncode(snapshot.listeningHistory),
      );
    }
    if (overwriteEmpty || snapshot.fxPresets.isNotEmpty) {
      await prefs.setString(_kSavedFxPresetsKey, jsonEncode(snapshot.fxPresets));
    }
    if (snapshot.activeAutoEq != null) {
      await prefs.setString(
        _kActiveAutoEqKey,
        jsonEncode(snapshot.activeAutoEq),
      );
    } else if (overwriteEmpty) {
      await prefs.remove(_kActiveAutoEqKey);
    }
    if (overwriteEmpty || snapshot.radioSavedStations.isNotEmpty) {
      await prefs.setString(
        _kRadioSavedStationsKey,
        jsonEncode(snapshot.radioSavedStations),
      );
    }
    if (overwriteEmpty || snapshot.radioCustomStreams.isNotEmpty) {
      await prefs.setString(
        _kRadioCustomStreamsKey,
        jsonEncode(snapshot.radioCustomStreams),
      );
    }
    if (overwriteEmpty || snapshot.lyricsOffsets.isNotEmpty) {
      await prefs.setString(
        _kLyricsOffsetsKey,
        jsonEncode(snapshot.lyricsOffsets),
      );
    }

    await _applyPreferencesLocally(
      prefs,
      snapshot.preferences,
      overwriteEmpty: overwriteEmpty,
    );

    if (snapshot.playlists.isNotEmpty) {
      final existingRaw = prefs.getString(_kSpotifyPlaylistsCacheKey);
      Map<String, dynamic> existingMeta = <String, dynamic>{};
      if (existingRaw != null && existingRaw.trim().isNotEmpty) {
        try {
          final parsed = jsonDecode(existingRaw);
          if (parsed is Map) {
            existingMeta = Map<String, dynamic>.from(parsed);
          }
        } catch (_) {}
      }
      await prefs.setString(
        _kSpotifyPlaylistsCacheKey,
        jsonEncode(<String, dynamic>{
          'syncedForUserId': existingMeta['syncedForUserId'],
          'lastSyncedAt':
              (snapshot.updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
          'playlists': snapshot.playlists,
        }),
      );
    } else if (overwriteEmpty && snapshot.preferences['has_synced_playlists'] == true) {
      await prefs.remove(_kSpotifyPlaylistsCacheKey);
    }

    final ts = (snapshot.updatedAt ?? DateTime.now().toUtc()).toIso8601String();
    await prefs.setString(_kCloudSyncLastUpdatedKey, ts);
  }

  Future<void> _applyPreferencesLocally(
    SharedPreferences prefs,
    Map<String, dynamic> preferences, {
    required bool overwriteEmpty,
  }) async {
    if (preferences.isEmpty && !overwriteEmpty) return;

    final recentSearches = preferences['recent_searches'];
    if (recentSearches is List) {
      final list = recentSearches
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .take(12)
          .toList();
      if (list.isNotEmpty || overwriteEmpty) {
        await prefs.setStringList(_kRecentSearchesKey, list);
      }
    }

    final radioRecent = preferences['radio_recent_stations'];
    if (radioRecent is List && (radioRecent.isNotEmpty || overwriteEmpty)) {
      await prefs.setString(_kRadioRecentStationsKey, jsonEncode(radioRecent));
    }

    final listeningStats = preferences['listening_stats'];
    if (listeningStats is Map && listeningStats.isNotEmpty) {
      await prefs.setString(_kListeningStatsKey, jsonEncode(listeningStats));
    }

    final streamQuality = preferences['stream_quality'];
    if (streamQuality is String && streamQuality.trim().isNotEmpty) {
      await prefs.setString(_kStreamQualityKey, streamQuality.trim());
    }

    final lyricsRomanize = preferences['lyrics_romanize'];
    if (lyricsRomanize is bool) {
      await prefs.setBool(_kLyricsRomanizeKey, lyricsRomanize);
    }

    final themeMode = preferences['theme_mode'];
    if (themeMode is String && themeMode.trim().isNotEmpty) {
      await prefs.setString(_kThemeModeKey, themeMode.trim());
    }

    final appSettings = preferences['app_settings'];
    if (appSettings is Map) {
      for (final entry in _kSyncedBoolSettingKeys.entries) {
        final v = appSettings[entry.key];
        if (v is bool) {
          await prefs.setBool(entry.value, v);
        }
      }
      for (final entry in _kSyncedStringSettingKeys.entries) {
        final v = appSettings[entry.key];
        if (v is String && v.trim().isNotEmpty) {
          await prefs.setString(entry.value, v.trim());
        }
      }
    }
  }

  /// Non-destructively merges a dirty [local] snapshot with a newer [remote]
  /// cloud snapshot so edits from both devices (or pre-login likes) are kept.
  static SkiftCloudSyncSnapshot mergeSnapshots(
    SkiftCloudSyncSnapshot local,
    SkiftCloudSyncSnapshot remote,
  ) {
    final mergedLiked = _mergeTrackEntries(
      local.likedTracks,
      remote.likedTracks,
      maxItems: 500,
    );
    final mergedHistory = _mergeTrackEntries(
      local.listeningHistory,
      remote.listeningHistory,
      maxItems: 120,
      sortByPlayedAtDesc: true,
    );
    final mergedPresets = _mergeKeyedMaps(
      local.fxPresets,
      remote.fxPresets,
      keySelector: (m) =>
          (m['id'] ?? m['name'] ?? '').toString().trim().toLowerCase(),
      maxItems: 32,
    );
    final mergedRadioSaved = _mergeKeyedMaps(
      local.radioSavedStations,
      remote.radioSavedStations,
      keySelector: _radioStationKey,
      maxItems: 200,
    );
    final mergedRadioCustom = _mergeKeyedMaps(
      local.radioCustomStreams,
      remote.radioCustomStreams,
      keySelector: _radioStationKey,
      maxItems: 100,
    );
    final mergedOffsets = <String, dynamic>{
      ...remote.lyricsOffsets,
      ...local.lyricsOffsets,
    };
    final mergedPrefs = _mergePreferences(local.preferences, remote.preferences);
    final mergedPlaylists = _mergeKeyedMaps(
      local.playlists,
      remote.playlists,
      keySelector: (m) => (m['id'] ?? '').toString().trim(),
      maxItems: 100,
    );

    return SkiftCloudSyncSnapshot(
      likedTracks: mergedLiked,
      listeningHistory: mergedHistory,
      fxPresets: mergedPresets,
      activeAutoEq: local.activeAutoEq ?? remote.activeAutoEq,
      radioSavedStations: mergedRadioSaved,
      radioCustomStreams: mergedRadioCustom,
      lyricsOffsets: mergedOffsets,
      preferences: mergedPrefs,
      playlists: mergedPlaylists,
      deviceSource: 'app',
      updatedAt: DateTime.now().toUtc(),
    );
  }

  static String _trackKey(Map<String, dynamic> m) {
    final id = (m['trackId'] ?? m['id'] ?? m['videoId'] ?? '').toString().trim();
    if (id.isNotEmpty) return id;
    final title = (m['title'] ?? '').toString().trim().toLowerCase();
    final artist = (m['artist'] ?? '').toString().trim().toLowerCase();
    return '$title::$artist';
  }

  static String _radioStationKey(Map<String, dynamic> m) {
    final uuid = (m['uuid'] ?? m['stationuuid'] ?? '').toString().trim();
    if (uuid.isNotEmpty) return uuid;
    return (m['streamUrl'] ?? m['url_resolved'] ?? m['url'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
  }

  static List<dynamic> _mergeTrackEntries(
    List<dynamic> local,
    List<dynamic> remote, {
    required int maxItems,
    bool sortByPlayedAtDesc = false,
  }) {
    final byKey = <String, Map<String, dynamic>>{};
    final order = <String>[];

    void addAll(List<dynamic> list) {
      for (final item in list) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final key = _trackKey(map);
        if (key.isEmpty || key == '::') continue;
        if (!byKey.containsKey(key)) {
          byKey[key] = map;
          order.add(key);
        } else if (sortByPlayedAtDesc) {
          final existingTs = _numField(byKey[key]!, 'playedAtMs');
          final incomingTs = _numField(map, 'playedAtMs');
          if (incomingTs > existingTs) {
            byKey[key] = map;
          }
        }
      }
    }

    addAll(local);
    addAll(remote);

    final out = order.map((k) => byKey[k]!).toList();
    if (sortByPlayedAtDesc) {
      out.sort((a, b) => _numField(b, 'playedAtMs').compareTo(_numField(a, 'playedAtMs')));
    }
    return out.take(maxItems).toList();
  }

  static List<dynamic> _mergeKeyedMaps(
    List<dynamic> local,
    List<dynamic> remote, {
    required String Function(Map<String, dynamic>) keySelector,
    required int maxItems,
  }) {
    final seen = <String>{};
    final out = <dynamic>[];
    for (final list in [local, remote]) {
      for (final item in list) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final key = keySelector(map);
        if (key.isEmpty) continue;
        if (seen.add(key)) {
          out.add(map);
          if (out.length >= maxItems) return out;
        }
      }
    }
    return out;
  }

  static Map<String, dynamic> _mergePreferences(
    Map<String, dynamic> local,
    Map<String, dynamic> remote,
  ) {
    final out = <String, dynamic>{
      ...remote,
      ...local,
    };

    // Union recent searches (local newest first)
    final mergedSearches = <String>[];
    final seenSearches = <String>{};
    for (final raw in [local['recent_searches'], remote['recent_searches']]) {
      if (raw is List) {
        for (final item in raw) {
          final s = item.toString().trim();
          if (s.isNotEmpty && seenSearches.add(s.toLowerCase())) {
            mergedSearches.add(s);
          }
        }
      }
    }
    if (mergedSearches.isNotEmpty) {
      out['recent_searches'] = mergedSearches.take(12).toList();
    }

    // Union recent radio stations
    final localRadioRecent = local['radio_recent_stations'] is List
        ? List<dynamic>.from(local['radio_recent_stations'] as List)
        : const <dynamic>[];
    final remoteRadioRecent = remote['radio_recent_stations'] is List
        ? List<dynamic>.from(remote['radio_recent_stations'] as List)
        : const <dynamic>[];
    if (localRadioRecent.isNotEmpty || remoteRadioRecent.isNotEmpty) {
      out['radio_recent_stations'] = _mergeKeyedMaps(
        localRadioRecent,
        remoteRadioRecent,
        keySelector: _radioStationKey,
        maxItems: 30,
      );
    }

    // Keep the richer listening_stats record (higher total listened seconds/plays)
    final localStats = local['listening_stats'];
    final remoteStats = remote['listening_stats'];
    if (localStats is Map && remoteStats is Map) {
      final lSec = _numField(Map<String, dynamic>.from(localStats), 'totalSeconds');
      final rSec = _numField(Map<String, dynamic>.from(remoteStats), 'totalSeconds');
      final lPlays = _numField(Map<String, dynamic>.from(localStats), 'totalPlays');
      final rPlays = _numField(Map<String, dynamic>.from(remoteStats), 'totalPlays');
      out['listening_stats'] =
          (rSec > lSec || (rSec == lSec && rPlays > lPlays))
              ? Map<String, dynamic>.from(remoteStats)
              : Map<String, dynamic>.from(localStats);
    }

    // Merge nested app_settings map
    final localAppSettings = local['app_settings'];
    final remoteAppSettings = remote['app_settings'];
    if (localAppSettings is Map && remoteAppSettings is Map) {
      out['app_settings'] = <String, dynamic>{
        ...Map<String, dynamic>.from(remoteAppSettings),
        ...Map<String, dynamic>.from(localAppSettings),
      };
    }

    return out;
  }

  static int _numField(Map<String, dynamic> map, String key) {
    final v = map[key];
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  bool _isExpiringSoon(AuthSession session) {
    final exp = session.expiresAt;
    if (exp == null) return false;
    return DateTime.now()
        .toUtc()
        .add(const Duration(seconds: 60))
        .isAfter(exp);
  }

  bool _isAuthFailure(DioException e) {
    final code = e.response?.statusCode ?? 0;
    if (code == 401) return true;
    if (code == 403) {
      final text = (e.response?.data ?? '').toString().toLowerCase();
      if (text.contains('jwt') || text.contains('expired') || text.contains('token')) {
        return true;
      }
    }
    return false;
  }

  Future<T> _runWithValidSession<T>(
    AuthSession initialSession,
    CloudSessionRefresher? refreshSession,
    Future<T> Function(AuthSession activeSession) action,
  ) async {
    var active = initialSession;
    if (refreshSession != null && (active.isExpired || _isExpiringSoon(active))) {
      final refreshed = await refreshSession(forceRefresh: false);
      if (refreshed != null && canSyncSession(refreshed)) {
        active = refreshed;
      }
    }
    try {
      return await action(active);
    } on DioException catch (e) {
      if (refreshSession != null && _isAuthFailure(e)) {
        final refreshed = await refreshSession(forceRefresh: true);
        if (refreshed != null && canSyncSession(refreshed)) {
          return action(refreshed);
        }
      }
      rethrow;
    }
  }

  /// Fetches the user's cloud row from `public.user_sync_state`.
  Future<SkiftCloudSyncSnapshot?> fetchCloudSnapshot(
    AuthSession session, {
    CloudSessionRefresher? refreshSession,
    bool includePlaylists = true,
  }) async {
    if (!canSyncSession(session)) return null;
    return _runWithValidSession(session, refreshSession, (active) async {
      final response = await _dio.get<dynamic>(
        '${_config.supabaseUrl}/rest/v1/user_sync_state',
        queryParameters: <String, dynamic>{
          'user_id': 'eq.${active.user.id}',
          'select': '*',
          'limit': 1,
        },
        options: Options(headers: _headers(active.accessToken)),
      );

      SkiftCloudSyncSnapshot? snapshot;
      final data = response.data;
      if (data is List && data.isNotEmpty && data.first is Map) {
        snapshot = SkiftCloudSyncSnapshot.fromRow(
          Map<String, dynamic>.from(data.first as Map),
        );
      }

      List<dynamic> cloudPlaylists = const <dynamic>[];
      if (includePlaylists) {
        try {
          cloudPlaylists = await _fetchCloudPlaylistsRaw(active);
        } catch (_) {
          // Best-effort: never fail primary user_sync_state pull if playlists table is unavailable.
        }
      }

      if (snapshot == null && cloudPlaylists.isEmpty) {
        return null;
      }
      if (snapshot == null) {
        return SkiftCloudSyncSnapshot(
          playlists: cloudPlaylists,
          updatedAt: DateTime.now().toUtc(),
        );
      }
      return cloudPlaylists.isNotEmpty
          ? snapshot.copyWith(playlists: cloudPlaylists)
          : snapshot;
    });
  }

  Future<List<dynamic>> _fetchCloudPlaylistsRaw(AuthSession session) async {
    final response = await _dio.get<dynamic>(
      '${_config.supabaseUrl}/rest/v1/user_playlists',
      queryParameters: <String, dynamic>{
        'user_id': 'eq.${session.user.id}',
        'select': 'id,name,description,cover_url,tracks,created_at,updated_at',
        'order': 'updated_at.desc',
      },
      options: Options(headers: _headers(session.accessToken)),
    );
    final data = response.data;
    if (data is! List) return const <dynamic>[];
    final out = <Map<String, dynamic>>[];
    for (final raw in data) {
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      final id = (row['id'] ?? '').toString().trim();
      final name = (row['name'] ?? '').toString().trim();
      if (id.isEmpty || name.isEmpty) continue;
      final tracks = row['tracks'] is List
          ? List<dynamic>.from(row['tracks'] as List)
          : const <dynamic>[];
      out.add(<String, dynamic>{
        'id': id,
        'name': name,
        'description': (row['description'] ?? '').toString(),
        'imageUrl': (row['cover_url'] ?? '').toString(),
        'cover_url': row['cover_url'],
        'totalTracks': tracks.length,
        'tracks': tracks,
      });
    }
    return out;
  }

  /// Upserts a snapshot into `public.user_sync_state` (and syncs any user
  /// playlists into `public.user_playlists`) for the signed-in user.
  Future<SkiftCloudSyncSnapshot> pushSnapshot(
    AuthSession session,
    SkiftCloudSyncSnapshot snapshot, {
    CloudSessionRefresher? refreshSession,
    bool syncPlaylists = false,
  }) async {
    return _runWithValidSession(session, refreshSession, (active) async {
      final response = await _dio.post<dynamic>(
        '${_config.supabaseUrl}/rest/v1/user_sync_state',
        queryParameters: const <String, dynamic>{
          'on_conflict': 'user_id',
        },
        data: snapshot.toRow(active.user.id),
        options: Options(
          headers: _headers(
            active.accessToken,
            prefer: 'resolution=merge-duplicates,return=representation',
          ),
        ),
      );

      if (syncPlaylists || snapshot.playlists.isNotEmpty) {
        try {
          await _pushCloudPlaylistsRaw(
            active,
            snapshot.playlists,
            pruneRemoved: syncPlaylists,
          );
        } catch (_) {
          // Non-fatal so user_sync_state save still succeeds if playlists endpoint is mocked/unavailable.
        }
      }

      final data = response.data;
      if (data is List && data.isNotEmpty && data.first is Map) {
        return SkiftCloudSyncSnapshot.fromRow(
          Map<String, dynamic>.from(data.first as Map),
          playlistsOverride: snapshot.playlists,
        );
      }
      return snapshot;
    });
  }

  Future<void> _pushCloudPlaylistsRaw(
    AuthSession session,
    List<dynamic> playlists, {
    required bool pruneRemoved,
  }) async {
    final rows = <Map<String, dynamic>>[];
    final localIds = <String>{};
    for (final raw in playlists) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final id = (map['id'] ?? '').toString().trim();
      final name = (map['name'] ?? '').toString().trim();
      if (id.isEmpty || name.isEmpty) continue;
      localIds.add(id);
      final cover = (map['imageUrl'] ?? map['cover_url'] ?? '').toString().trim();
      rows.add(<String, dynamic>{
        'id': id,
        'user_id': session.user.id,
        'name': name.length > 120 ? name.substring(0, 120) : name,
        'description': (map['description'] ?? '').toString(),
        'cover_url': cover.isEmpty ? null : cover,
        'tracks': map['tracks'] is List ? map['tracks'] : const <dynamic>[],
      });
    }

    if (rows.isNotEmpty) {
      await _dio.post<dynamic>(
        '${_config.supabaseUrl}/rest/v1/user_playlists',
        queryParameters: const <String, dynamic>{
          'on_conflict': 'user_id,id',
        },
        data: rows,
        options: Options(
          headers: _headers(
            session.accessToken,
            prefer: 'resolution=merge-duplicates,return=minimal',
          ),
        ),
      );
    }

    if (pruneRemoved) {
      final existing = await _fetchCloudPlaylistsRaw(session);
      for (final item in existing) {
        if (item is! Map) continue;
        final remoteId = (item['id'] ?? '').toString().trim();
        if (remoteId.isNotEmpty && !localIds.contains(remoteId)) {
          await _dio.delete<dynamic>(
            '${_config.supabaseUrl}/rest/v1/user_playlists',
            queryParameters: <String, dynamic>{
              'user_id': 'eq.${session.user.id}',
              'id': 'eq.$remoteId',
            },
            options: Options(headers: _headers(session.accessToken)),
          );
        }
      }
    }
  }

  /// Smart bidirectional sync on sign-in / app launch / resume:
  /// - If cloud is empty and local has data, pushes local -> cloud.
  /// - If local is empty and cloud has data, pulls cloud -> local.
  /// - If local has unpushed changes AND cloud also has data, merges both and
  ///   pushes the merged union so neither device loses liked tracks or settings.
  /// - If local is clean and cloud is newer, pulls cloud -> local.
  Future<CloudSyncResult> reconcileOnSessionStart(
    AuthSession session, {
    CloudSessionRefresher? refreshSession,
  }) async {
    if (!canSyncSession(session)) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    try {
      final clearedForeignOwner =
          await prepareLocalStorageForUser(session.user.id);
      final local = await readLocalSnapshot();
      final isDirty = await hasPendingLocalChanges();
      final playlistsDirty = await _hasPendingPlaylistChanges();
      final remote = await fetchCloudSnapshot(
        session,
        refreshSession: refreshSession,
      );

      if (remote == null || remote.isEmpty) {
        if (local.isEmpty) {
          return CloudSyncResult(
            synced: true,
            direction: clearedForeignOwner ? 'reset' : 'skipped',
          );
        }
        final saved = await pushSnapshot(
          session,
          local,
          refreshSession: refreshSession,
          syncPlaylists: playlistsDirty || local.playlists.isNotEmpty,
        );
        await _markSynced(saved.updatedAt);
        return CloudSyncResult(
          synced: true,
          direction: 'pushed',
          updatedAt: saved.updatedAt,
        );
      }

      if (local.isEmpty) {
        await applyCloudSnapshotLocally(remote, overwriteEmpty: true);
        await _markSynced(remote.updatedAt);
        return CloudSyncResult(
          synced: true,
          direction: 'pulled',
          updatedAt: remote.updatedAt,
        );
      }

      final remoteTime = remote.updatedAt;
      final localTime = local.updatedAt;

      if (isDirty || localTime == null) {
        final remoteHasOtherData =
            remoteTime != null && (localTime == null || remoteTime.isAfter(localTime));
        if (remoteHasOtherData) {
          final merged = mergeSnapshots(local, remote);
          await applyCloudSnapshotLocally(merged, overwriteEmpty: false);
          final saved = await pushSnapshot(
            session,
            merged,
            refreshSession: refreshSession,
            syncPlaylists: playlistsDirty || merged.playlists.isNotEmpty,
          );
          await _markSynced(saved.updatedAt);
          return CloudSyncResult(
            synced: true,
            direction: 'merged',
            updatedAt: saved.updatedAt,
          );
        }
        final saved = await pushSnapshot(
          session,
          local,
          refreshSession: refreshSession,
          syncPlaylists: playlistsDirty || local.playlists.isNotEmpty,
        );
        await _markSynced(saved.updatedAt);
        return CloudSyncResult(
          synced: true,
          direction: 'pushed',
          updatedAt: saved.updatedAt,
        );
      }

      if (remoteTime != null && remoteTime.isAfter(localTime)) {
        await applyCloudSnapshotLocally(remote, overwriteEmpty: true);
        await _markSynced(remoteTime);
        return CloudSyncResult(
          synced: true,
          direction: 'pulled',
          updatedAt: remoteTime,
        );
      }

      if (remoteTime == null || localTime.isAfter(remoteTime)) {
        final saved = await pushSnapshot(
          session,
          local,
          refreshSession: refreshSession,
          syncPlaylists: playlistsDirty || local.playlists.isNotEmpty,
        );
        await _markSynced(saved.updatedAt);
        return CloudSyncResult(
          synced: true,
          direction: 'pushed',
          updatedAt: saved.updatedAt,
        );
      }

      return CloudSyncResult(
        synced: true,
        direction: 'skipped',
        updatedAt: remoteTime,
      );
    } catch (e) {
      return CloudSyncResult(
        synced: false,
        direction: 'error',
        errorMessage: _formatError(e),
      );
    }
  }

  /// Pushes current local library & studio state to Supabase immediately.
  Future<CloudSyncResult> pushLocalNow(
    AuthSession session, {
    CloudSessionRefresher? refreshSession,
  }) async {
    if (!canSyncSession(session)) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    try {
      final local = await readLocalSnapshot();
      final playlistsDirty = await _hasPendingPlaylistChanges();
      final saved = await pushSnapshot(
        session,
        local,
        refreshSession: refreshSession,
        syncPlaylists: playlistsDirty || local.playlists.isNotEmpty,
      );
      await _markSynced(saved.updatedAt);
      return CloudSyncResult(
        synced: true,
        direction: 'pushed',
        updatedAt: saved.updatedAt,
      );
    } catch (e) {
      return CloudSyncResult(
        synced: false,
        direction: 'error',
        errorMessage: _formatError(e),
      );
    }
  }

  /// Explicitly fetches the latest cloud snapshot (and playlists) and applies it locally.
  Future<CloudSyncResult> pullCloudNow(
    AuthSession session, {
    CloudSessionRefresher? refreshSession,
  }) async {
    if (!canSyncSession(session)) {
      return const CloudSyncResult(synced: false, direction: 'skipped');
    }
    try {
      final remote = await fetchCloudSnapshot(
        session,
        refreshSession: refreshSession,
      );
      if (remote == null || remote.isEmpty) {
        return const CloudSyncResult(synced: true, direction: 'skipped');
      }
      await applyCloudSnapshotLocally(remote, overwriteEmpty: true);
      await _markSynced(remote.updatedAt);
      return CloudSyncResult(
        synced: true,
        direction: 'pulled',
        updatedAt: remote.updatedAt,
      );
    } catch (e) {
      return CloudSyncResult(
        synced: false,
        direction: 'error',
        errorMessage: _formatError(e),
      );
    }
  }

  /// Lists named cloud snapshots stored in `public.cloud_backups`.
  Future<List<CloudBackupSummary>> listCloudBackups(
    AuthSession session, {
    CloudSessionRefresher? refreshSession,
  }) async {
    if (!canSyncSession(session)) return const <CloudBackupSummary>[];
    return _runWithValidSession(session, refreshSession, (active) async {
      final response = await _dio.get<dynamic>(
        '${_config.supabaseUrl}/rest/v1/cloud_backups',
        queryParameters: <String, dynamic>{
          'user_id': 'eq.${active.user.id}',
          'select': 'id,label,backup_json,checksum_sha256,created_at,updated_at',
          'order': 'updated_at.desc',
          'limit': 12,
        },
        options: Options(headers: _headers(active.accessToken)),
      );
      final data = response.data;
      if (data is! List) return const <CloudBackupSummary>[];
      return data
          .whereType<Map<dynamic, dynamic>>()
          .map((row) => CloudBackupSummary.fromRow(Map<String, dynamic>.from(row)))
          .toList();
    });
  }

  /// Creates a named snapshot of the current local library in `public.cloud_backups`.
  Future<CloudBackupSummary> createCloudBackup(
    AuthSession session, {
    required String label,
    CloudSessionRefresher? refreshSession,
  }) async {
    if (!canSyncSession(session)) {
      throw const SkiftAuthException(
        'Cloud backups require a signed-in Skift Cloud account.',
        code: 'cloud_sync_unavailable',
      );
    }
    final local = await readLocalSnapshot();
    final cleanedLabel =
        label.trim().isEmpty ? 'Cloud Snapshot' : label.trim();

    return _runWithValidSession(session, refreshSession, (active) async {
      final backupMap = local.toBackupMap(active.user.id);
      final encoded = jsonEncode(backupMap);
      final checksum = sha256.convert(utf8.encode(encoded)).toString();

      final response = await _dio.post<dynamic>(
        '${_config.supabaseUrl}/rest/v1/cloud_backups',
        data: <String, dynamic>{
          'user_id': active.user.id,
          'label': cleanedLabel,
          'backup_json': backupMap,
          'checksum_sha256': checksum,
        },
        options: Options(
          headers: _headers(
            active.accessToken,
            prefer: 'return=representation',
          ),
        ),
      );
      final data = response.data;
      if (data is List && data.isNotEmpty && data.first is Map) {
        return CloudBackupSummary.fromRow(
          Map<String, dynamic>.from(data.first as Map),
        );
      }
      final now = DateTime.now().toUtc();
      return CloudBackupSummary(
        id: checksum.substring(0, 12),
        label: cleanedLabel,
        checksumSha256: checksum,
        createdAt: now,
        updatedAt: now,
        likedCount: local.likedTracks.length,
        historyCount: local.listeningHistory.length,
        presetsCount: local.fxPresets.length,
        radioCount: local.radioSavedStations.length,
        playlistsCount: local.playlists.length,
      );
    });
  }

  /// Restores a named snapshot from `public.cloud_backups` to local storage
  /// and pushes it as the active live cloud state so other devices match too.
  Future<SkiftCloudSyncSnapshot> restoreCloudBackup(
    AuthSession session,
    String backupId, {
    CloudSessionRefresher? refreshSession,
  }) async {
    if (!canSyncSession(session)) {
      throw const SkiftAuthException(
        'Cloud backups require a signed-in Skift Cloud account.',
        code: 'cloud_sync_unavailable',
      );
    }
    return _runWithValidSession(session, refreshSession, (active) async {
      final response = await _dio.get<dynamic>(
        '${_config.supabaseUrl}/rest/v1/cloud_backups',
        queryParameters: <String, dynamic>{
          'id': 'eq.$backupId',
          'user_id': 'eq.${active.user.id}',
          'select': 'backup_json,updated_at',
          'limit': 1,
        },
        options: Options(headers: _headers(active.accessToken)),
      );
      final data = response.data;
      if (data is! List || data.isEmpty || data.first is! Map) {
        throw const SkiftAuthException(
          'Cloud backup snapshot not found.',
          code: 'backup_not_found',
        );
      }
      final row = Map<String, dynamic>.from(data.first as Map);
      final backupJson = row['backup_json'];
      if (backupJson is! Map) {
        throw const SkiftAuthException(
          'Cloud backup data is empty or corrupted.',
          code: 'backup_invalid',
        );
      }
      final snapshot = SkiftCloudSyncSnapshot.fromRow(
        Map<String, dynamic>.from(backupJson),
      );
      await applyCloudSnapshotLocally(snapshot, overwriteEmpty: true);
      await markLocalDirty(playlistsChanged: snapshot.playlists.isNotEmpty);
      return snapshot;
    });
  }

  /// Deletes a named snapshot from `public.cloud_backups`.
  Future<void> deleteCloudBackup(
    AuthSession session,
    String backupId, {
    CloudSessionRefresher? refreshSession,
  }) async {
    if (!canSyncSession(session)) return;
    await _runWithValidSession(session, refreshSession, (active) async {
      await _dio.delete<dynamic>(
        '${_config.supabaseUrl}/rest/v1/cloud_backups',
        queryParameters: <String, dynamic>{
          'id': 'eq.$backupId',
          'user_id': 'eq.${active.user.id}',
        },
        options: Options(headers: _headers(active.accessToken)),
      );
    });
  }

  /// Returns the user ID that currently owns local synced library/settings data
  /// on this device, or `null` when the device is in a clean/guest state.
  Future<String?> readLocalDataOwnerUserId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kLocalDataOwnerUserIdKey)?.trim() ?? '';
      return raw.isEmpty ? null : raw;
    } catch (_) {
      return null;
    }
  }

  /// Ensures local storage belongs to [userId]. If another account previously
  /// owned the local data on this device, wipes all user-owned local keys first
  /// so the new account never inherits or uploads the previous account's data.
  /// Returns `true` when foreign account data was cleared.
  Future<bool> prepareLocalStorageForUser(String userId) async {
    final cleaned = userId.trim();
    if (cleaned.isEmpty) return false;
    final previousOwner = await readLocalDataOwnerUserId();
    var cleared = false;
    if (previousOwner != null && previousOwner != cleaned) {
      await clearAllLocalUserData();
      cleared = true;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLocalDataOwnerUserIdKey, cleaned);
    } catch (_) {}
    return cleared;
  }

  /// Wipes all user-owned local library, listening stats, search history,
  /// playback state, synced settings, and cloud-sync metadata from
  /// `SharedPreferences` so signing out or switching accounts starts clean.
  Future<void> clearAllLocalUserData() async {
    final prefs = await SharedPreferences.getInstance();
    await SessionStore.clearAll(prefs);
    await DiscoveryController.clearAll(prefs);
    await PersonalLibraryController.clearAll(prefs);
    const libraryKeys = <String>[
      _kLikedTracksKey,
      _kListeningHistoryKey,
      _kSavedFxPresetsKey,
      _kActiveAutoEqKey,
      _kRadioSavedStationsKey,
      _kRadioRecentStationsKey,
      _kRadioCustomStreamsKey,
      _kLyricsOffsetsKey,
      _kLyricsRomanizeKey,
      _kRecentSearchesKey,
      _kListeningStatsKey,
      _kStreamQualityKey,
      _kThemeModeKey,
      _kSpotifyPlaylistsCacheKey,
      _kLastPlayedTrackKey,
    ];
    for (final key in libraryKeys) {
      await prefs.remove(key);
    }
    for (final key in _kSyncedBoolSettingKeys.values) {
      await prefs.remove(key);
    }
    for (final key in _kSyncedStringSettingKeys.values) {
      await prefs.remove(key);
    }
    await prefs.remove(_kLocalDataOwnerUserIdKey);
    await clearLocalSyncMetadata();
  }

  /// Resets local cloud-sync timestamp metadata without deleting user music.
  Future<void> clearLocalSyncMetadata() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kCloudSyncLastUpdatedKey);
    await prefs.remove(_kCloudSyncDirtyKey);
    await prefs.remove(_kCloudSyncPlaylistsDirtyKey);
    await prefs.remove(_kCloudSyncLocalModifiedAtKey);
  }

  static String _formatError(Object error) {
    if (error is SkiftAuthException) {
      return error.message;
    }
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.connectionError) {
        return 'Cannot reach Skift Cloud right now. Check your internet connection.';
      }
      final status = error.response?.statusCode ?? 0;
      final data = error.response?.data;
      if (data is Map) {
        final msg = (data['message'] ?? data['error_description'] ?? data['msg'] ?? '')
            .toString()
            .trim();
        if (status == 401) {
          return 'Your session expired. Sign in again to sync with Skift Cloud.';
        }
        if (msg.isNotEmpty) return msg;
      }
      if (status == 401) {
        return 'Your session expired. Sign in again to sync with Skift Cloud.';
      }
      if (status == 403) {
        return 'Cloud sync permission denied. Please sign in again.';
      }
      if (status >= 500) {
        return 'Skift Cloud is temporarily unavailable (HTTP $status).';
      }
      return error.message ?? 'Could not reach Skift Cloud right now.';
    }
    return error.toString();
  }

  static List<dynamic> _decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <dynamic>[];
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? List<dynamic>.from(decoded) : const <dynamic>[];
    } catch (_) {
      return const <dynamic>[];
    }
  }

  static Map<String, dynamic> _decodeMap(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : const <String, dynamic>{};
    } catch (_) {
      return const <String, dynamic>{};
    }
  }

  static Map<String, dynamic>? _decodeNullableMap(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }
}
