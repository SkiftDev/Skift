import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_models.dart';
import '../auth/auth_storage.dart';
import '../auth/social_oauth_service.dart';
import '../models/media_track.dart';
import '../providers/skift_providers.dart';
import 'levyra_spotify_playlist_importer.dart';
import 'multi_provider_playlist_importer.dart';
import 'spotify_playlist_models.dart';
import 'spotify_playlist_sync_service.dart';
import 'spotify_web_session_service.dart';
import 'youtube_music_playlist_sync_service.dart';

const String _kSpotifyPlaylistsCacheKey = 'skift_spotify_synced_playlists_v1';
const String _kGoogleYouTubeTokenKey = 'skift_google_youtube_token_v1';

/// Riverpod state controller managing Spotify playlist synchronization AND
/// zero-login playlist imports across Spotify, Tidal, YouTube Music, Deezer,
/// Apple Music, SoundCloud, Qobuz, and M3U/plain tracklists.
class SpotifySyncController extends StateNotifier<SpotifySyncState> {
  SpotifySyncController(
    this._ref,
    this._service, {
    LevyraSpotifyPlaylistImporter? linkImporter,
    MultiProviderPlaylistImporter? multiImporter,
    YouTubeMusicPlaylistSyncService? ytMusicService,
    SpotifyWebSessionService? webSessionService,
    AuthStorage? googleTokenStorage,
    bool autoHydrate = true,
  })  : _linkImporter = linkImporter ?? LevyraSpotifyPlaylistImporter(),
        _multiImporter = multiImporter ??
            MultiProviderPlaylistImporter(
              spotifyImporter: linkImporter,
            ),
        _ytMusicService = ytMusicService ?? YouTubeMusicPlaylistSyncService(),
        _webSessionService = webSessionService ?? SpotifyWebSessionService(),
        _googleTokenStorage = googleTokenStorage ?? SecureAuthStorage(),
        super(const SpotifySyncState()) {
    if (autoHydrate) {
      unawaited(hydrateCache());
    }
  }

  final Ref _ref;
  final SpotifyPlaylistSyncService _service;
  final LevyraSpotifyPlaylistImporter _linkImporter;
  final MultiProviderPlaylistImporter _multiImporter;
  final YouTubeMusicPlaylistSyncService _ytMusicService;
  final SpotifyWebSessionService _webSessionService;
  final AuthStorage _googleTokenStorage;

  static List<SpotifySyncedPlaylist> _sorted(
    List<SpotifySyncedPlaylist> items,
  ) {
    final pinned = <SpotifySyncedPlaylist>[];
    final rest = <SpotifySyncedPlaylist>[];
    for (final p in items) {
      if (p.isPinned) {
        pinned.add(p);
      } else {
        rest.add(p);
      }
    }
    return List<SpotifySyncedPlaylist>.unmodifiable(<SpotifySyncedPlaylist>[
      ...pinned,
      ...rest,
    ]);
  }

  Future<void> hydrateCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kSpotifyPlaylistsCacheKey);
      final hasWebSession = await _webSessionService.hasStoredSession();
      if (!mounted) return;
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = SpotifySyncState.decodeCache(raw);
        state = decoded.copyWith(
          playlists: _sorted(decoded.playlists),
          isWebSessionConnected: hasWebSession,
        );
      } else {
        state = SpotifySyncState(
          isHydrated: true,
          isWebSessionConnected: hasWebSession,
        );
      }
    } catch (_) {
      if (mounted) {
        state = state.copyWith(isHydrated: true);
      }
    }
  }

  /// Reloads synced/imported playlists from `SharedPreferences` after a cloud
  /// pull or backup restore.
  Future<void> reloadFromStorage() => hydrateCache();

  Future<void> _persistCache(
    SpotifySyncState next, {
    bool notifyCloudSync = true,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (next.playlists.isEmpty) {
        await prefs.remove(_kSpotifyPlaylistsCacheKey);
      } else {
        await prefs.setString(_kSpotifyPlaylistsCacheKey, next.encodeCache());
      }
      if (notifyCloudSync) {
        try {
          _ref
              .read(authProvider.notifier)
              .scheduleAutoSync(playlistsChanged: true);
        } catch (_) {}
      }
    } catch (_) {
      // Ignore storage errors in ephemeral/headless environments.
    }
  }

  /// Spotify account login via in-app WebView (`sp_dc` cookie),
  /// followed immediately by syncing all Spotify playlists & Liked Songs.
  Future<bool> connectAndSyncSpotifyWebSession({
    bool includeLikedSongs = true,
  }) async {
    if (state.isSyncing) return false;
    state = state.copyWith(
      clearError: true,
      statusMessage: 'Opening Spotify sign-in...',
    );
    try {
      final spDc = await _webSessionService.signInWithWebView();
      if (!mounted) return false;
      if (spDc == null || spDc.isEmpty) {
        state = state.copyWith(clearStatus: true);
        return false;
      }
      state = state.copyWith(
        isWebSessionConnected: true,
        statusMessage: 'Connected to Spotify. Syncing library...',
      );
      return await syncSpotifyWebLibrary(
        includeLikedSongs: includeLikedSongs,
      );
    } on SpotifySyncException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isSyncing: false,
        errorMessage: e.message,
        clearStatus: true,
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isSyncing: false,
        errorMessage: 'Spotify sign-in failed: $e',
        clearStatus: true,
      );
      return false;
    }
  }

  /// Syncs every playlist & Liked Songs using the stored `sp_dc` web session.
  Future<bool> syncSpotifyWebLibrary({
    bool includeLikedSongs = true,
  }) async {
    if (state.isSyncing) return false;
    state = state.copyWith(
      isSyncing: true,
      syncedPlaylistCount: 0,
      totalPlaylistCount: 0,
      clearError: true,
      statusMessage: 'Connecting to Spotify...',
    );
    try {
      final playlists = await _webSessionService.fetchAllUserPlaylists(
        includeLikedSongs: includeLikedSongs,
        onProgress: (completed, total, currentName) {
          if (!mounted) return;
          state = state.copyWith(
            syncedPlaylistCount: completed,
            totalPlaylistCount: total,
            statusMessage: total > 0
                ? 'Syncing $completed/$total · $currentName'
                : 'Fetching your Spotify playlists...',
          );
        },
      );
      if (!mounted) return true;
      final preservedExternal = state.playlists
          .where((p) => p.source != PlaylistImportSource.spotify)
          .toList(growable: false);
      final combined = _sorted(<SpotifySyncedPlaylist>[
        ...playlists,
        ...preservedExternal,
      ]);
      final now = DateTime.now().toUtc();
      final totalTracks = playlists.fold<int>(
        0,
        (sum, p) => sum + p.effectiveTrackCount,
      );
      final nextState = SpotifySyncState(
        playlists: combined,
        isSyncing: false,
        isHydrated: true,
        isWebSessionConnected: true,
        syncedPlaylistCount: combined.length,
        totalPlaylistCount: combined.length,
        lastSyncedAt: now,
        syncedForUserId: 'spotify_web_session',
        statusMessage: playlists.isEmpty
            ? 'Connected to Spotify · No playlists found yet.'
            : 'Synced ${playlists.length} ${playlists.length == 1 ? 'playlist' : 'playlists'} ($totalTracks tracks)',
      );
      state = nextState;
      await _persistCache(nextState);
      return true;
    } on SpotifySyncException catch (e) {
      if (!mounted) return false;
      final expired = e.code == 'session_expired' ||
          e.code == 'not_signed_in' ||
          e.code == 'token_harvest_failed';
      state = state.copyWith(
        isSyncing: false,
        isWebSessionConnected: expired ? false : state.isWebSessionConnected,
        errorMessage: e.message,
        clearStatus: true,
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isSyncing: false,
        errorMessage: 'Spotify library sync failed: $e',
        clearStatus: true,
      );
      return false;
    }
  }

  /// Signs out of the Spotify web session only (cookies + WebStorage + `sp_dc`).
  Future<void> disconnectSpotifyWebSession() async {
    await _webSessionService.clearSession();
    if (!mounted) return;
    state = state.copyWith(
      isWebSessionConnected: false,
      statusMessage: 'Disconnected from Spotify.',
      clearError: true,
    );
  }

  /// Signs in with Spotify (if not already connected) and syncs all user
  /// playlists into Skift.
  Future<bool> connectAndSyncSpotify() async {
    final currentAuth = _ref.read(authProvider);
    final alreadySpotify =
        currentAuth.session?.user.provider == AuthProviderType.spotify;
    if (!alreadySpotify) {
      final ok = await _ref
          .read(authProvider.notifier)
          .signInWithProvider(AuthProviderType.spotify);
      if (!ok || !mounted) {
        final authErr = _ref.read(authProvider).errorMessage;
        if (authErr != null && authErr.isNotEmpty && mounted) {
          state = state.copyWith(errorMessage: authErr);
        }
        return false;
      }
    }
    return syncAllPlaylists();
  }

  /// Syncs every Spotify playlist belonging to the currently signed-in Spotify
  /// account into Skift and caches the result locally.
  Future<bool> syncAllPlaylists({bool includeLikedSongs = true}) async {
    if (state.isSyncing) return false;

    final authCtrl = _ref.read(authProvider.notifier);
    var session = _ref.read(authProvider).session;
    if (session == null || session.user.provider != AuthProviderType.spotify) {
      state = state.copyWith(
        errorMessage: 'Sign in with Spotify first to sync your playlists.',
        clearStatus: true,
      );
      return false;
    }

    if (session.refreshToken ==
            SpotifyWebSessionService.webSessionRefreshMarker ||
        (state.isWebSessionConnected &&
            _webSessionService.isSupportedPlatform)) {
      return syncSpotifyWebLibrary(includeLikedSongs: includeLikedSongs);
    }

    state = state.copyWith(
      isSyncing: true,
      syncedPlaylistCount: 0,
      totalPlaylistCount: 0,
      clearError: true,
      statusMessage: 'Connecting to Spotify...',
    );

    try {
      final refreshed = await authCtrl.ensureValidSpotifySession();
      if (refreshed != null) {
        session = refreshed;
      }
      if (!mounted) return false;

      final playlists = await _service.fetchAllUserPlaylists(
        accessToken: session.accessToken,
        includeLikedSongs: includeLikedSongs,
        onRefreshToken: () async {
          final nextSession =
              await authCtrl.ensureValidSpotifySession(forceRefresh: true);
          return nextSession?.accessToken;
        },
        onProgress: (completed, total, currentName) {
          if (!mounted) return;
          state = state.copyWith(
            syncedPlaylistCount: completed,
            totalPlaylistCount: total,
            statusMessage: total > 0
                ? 'Syncing $completed/$total · $currentName'
                : 'Fetching your Spotify playlists...',
          );
        },
      );

      if (!mounted) return true;
      final preservedExternal = state.playlists
          .where((p) => p.source != PlaylistImportSource.spotify)
          .toList(growable: false);
      final combined = _sorted(<SpotifySyncedPlaylist>[
        ...playlists,
        ...preservedExternal,
      ]);
      final now = DateTime.now().toUtc();
      final totalTracks = playlists.fold<int>(
        0,
        (sum, p) => sum + p.effectiveTrackCount,
      );
      final nextState = SpotifySyncState(
        playlists: combined,
        isSyncing: false,
        isHydrated: true,
        syncedPlaylistCount: combined.length,
        totalPlaylistCount: combined.length,
        lastSyncedAt: now,
        syncedForUserId: session.user.id,
        statusMessage: playlists.isEmpty
            ? 'Connected to Spotify · No playlists found yet.'
            : 'Synced ${playlists.length} ${playlists.length == 1 ? 'playlist' : 'playlists'} ($totalTracks tracks)',
      );
      state = nextState;
      await _persistCache(nextState);
      return true;
    } on SpotifySyncException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isSyncing: false,
        errorMessage: e.message,
        clearStatus: true,
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isSyncing: false,
        errorMessage: 'Spotify playlist sync failed: $e',
        clearStatus: true,
      );
      return false;
    }
  }

  /// Directly imports all YouTube Music / YouTube playlists from the user's
  /// signed-in Google account via YouTube Data API v3 (`youtube.readonly`).
  ///
  /// Requests a separate Google OAuth token without replacing the user's
  /// Skift Cloud session and caches it securely for future one-tap syncs.
  Future<int> syncYouTubeMusicPlaylists({bool forceReauth = false}) async {
    if (state.isSyncing) return 0;

    final authUser = _ref.read(authProvider).user;
    if (authUser == null || authUser.provider != AuthProviderType.google) {
      state = state.copyWith(
        errorMessage:
            'Sign in with Google first to import your YouTube Music playlists.',
        clearStatus: true,
      );
      return 0;
    }

    final socialOAuth = _ref.read(authServiceProvider).socialOAuth;
    final bridgeUrl = _ref.read(appConfigProvider).authBridgeUrl.trim();
    final userEmail = authUser.email.trim().toLowerCase();

    state = state.copyWith(
      isSyncing: true,
      syncedPlaylistCount: 0,
      totalPlaylistCount: 0,
      clearError: true,
      statusMessage: 'Connecting to YouTube Music...',
    );

    try {
      GoogleYouTubeToken? token;
      if (!forceReauth) {
        final stored = GoogleYouTubeToken.tryFromJsonString(
          await _googleTokenStorage.read(_kGoogleYouTubeTokenKey),
        );
        if (stored != null &&
            (stored.email == null ||
                userEmail.isEmpty ||
                stored.email!.toLowerCase() == userEmail)) {
          token = stored;
        }
      }

      if (token == null) {
        token = await socialOAuth.authorizeGoogleYouTubeReadOnly(
          loginHint: userEmail.isNotEmpty ? userEmail : null,
          bridgeBaseUrl: bridgeUrl.isNotEmpty ? bridgeUrl : null,
        );
        await _googleTokenStorage.write(
          _kGoogleYouTubeTokenKey,
          token.toJsonString(),
        );
      } else if (token.isExpired) {
        try {
          token = await socialOAuth.refreshGoogleYouTubeToken(
            token,
            bridgeBaseUrl: bridgeUrl.isNotEmpty ? bridgeUrl : null,
          );
          await _googleTokenStorage.write(
            _kGoogleYouTubeTokenKey,
            token.toJsonString(),
          );
        } catch (_) {
          token = await socialOAuth.authorizeGoogleYouTubeReadOnly(
            loginHint: userEmail.isNotEmpty ? userEmail : null,
            bridgeBaseUrl: bridgeUrl.isNotEmpty ? bridgeUrl : null,
          );
          await _googleTokenStorage.write(
            _kGoogleYouTubeTokenKey,
            token.toJsonString(),
          );
        }
      }

      if (!mounted) return 0;

      var activeToken = token;
      final fetched = await _ytMusicService.fetchUserPlaylists(
        accessToken: activeToken.accessToken,
        onRefreshToken: () async {
          try {
            final refreshed = await socialOAuth.refreshGoogleYouTubeToken(
              activeToken,
              bridgeBaseUrl: bridgeUrl.isNotEmpty ? bridgeUrl : null,
            );
            activeToken = refreshed;
            await _googleTokenStorage.write(
              _kGoogleYouTubeTokenKey,
              refreshed.toJsonString(),
            );
            return refreshed.accessToken;
          } catch (_) {
            return null;
          }
        },
        onProgress: (completed, total, currentName) {
          if (!mounted) return;
          state = state.copyWith(
            syncedPlaylistCount: completed,
            totalPlaylistCount: total,
            statusMessage: total > 0 && currentName.isNotEmpty
                ? 'Importing $completed/$total · $currentName'
                : 'Fetching your YouTube Music playlists...',
          );
        },
      );

      if (!mounted) return fetched.length;

      final existingById = <String, SpotifySyncedPlaylist>{
        for (final p in state.playlists) p.id: p,
      };
      final merged = List<SpotifySyncedPlaylist>.from(state.playlists);
      for (final incoming in fetched) {
        final existing = existingById[incoming.id];
        final toStore = existing != null
            ? incoming.copyWith(isPinned: existing.isPinned)
            : incoming;
        final idx = merged.indexWhere((p) => p.id == incoming.id);
        if (idx >= 0) {
          merged[idx] = toStore;
        } else {
          merged.add(toStore);
        }
      }

      final sorted = _sorted(merged);
      final totalTracks =
          fetched.fold<int>(0, (sum, p) => sum + p.effectiveTrackCount);
      final now = DateTime.now().toUtc();
      final nextState = state.copyWith(
        playlists: sorted,
        isSyncing: false,
        isHydrated: true,
        syncedPlaylistCount: sorted.length,
        totalPlaylistCount: sorted.length,
        lastSyncedAt: now,
        statusMessage: fetched.isEmpty
            ? 'No YouTube Music playlists found on this Google account.'
            : 'Imported ${fetched.length} YouTube Music ${fetched.length == 1 ? 'playlist' : 'playlists'} ($totalTracks tracks)',
      );
      state = nextState;
      await _persistCache(nextState);
      return fetched.length;
    } on SkiftAuthException catch (e) {
      if (!mounted) return 0;
      state = state.copyWith(
        isSyncing: false,
        errorMessage: e.message,
        clearStatus: true,
      );
      return 0;
    } on SpotifySyncException catch (e) {
      if (!mounted) return 0;
      if (e.statusCode == 401 || e.code == 'ytm_insufficient_scope') {
        await _googleTokenStorage.delete(_kGoogleYouTubeTokenKey);
      }
      state = state.copyWith(
        isSyncing: false,
        errorMessage: e.message,
        clearStatus: true,
      );
      return 0;
    } catch (e) {
      if (!mounted) return 0;
      state = state.copyWith(
        isSyncing: false,
        errorMessage: 'YouTube Music playlist import failed: $e',
        clearStatus: true,
      );
      return 0;
    }
  }

  /// Clears any cached Google YouTube read-only OAuth token (e.g. on sign-out).
  Future<void> clearGoogleYouTubeToken() async {
    await _googleTokenStorage.delete(_kGoogleYouTubeTokenKey);
  }

  /// Imports one or more playlists from pasted URLs / URIs across Spotify,
  /// Tidal, YouTube Music, Deezer, Apple Music, SoundCloud, and Qobuz — OR
  /// parses a pasted M3U/M3U8 or plain `Artist - Title` tracklist.
  ///
  /// Returns the number of playlists successfully imported/updated.
  Future<int> importPlaylistsByLink(
    String rawInput, {
    PlaylistImportSource? preferredSource,
    String? customTitle,
  }) async {
    if (state.isSyncing) return 0;

    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        errorMessage: preferredSource == PlaylistImportSource.tracklist
            ? 'Paste tracks like "Artist - Song Title" (one per line) or an #EXTM3U file.'
            : 'Paste a valid playlist link from Spotify, Tidal, YouTube Music, Deezer, Apple Music, SoundCloud, or Qobuz.',
        clearStatus: true,
      );
      return 0;
    }

    // Tracklist / M3U mode (explicitly chosen or auto-detected plain tracklist)
    final treatAsTracklist =
        preferredSource == PlaylistImportSource.tracklist ||
            (MultiProviderPlaylistImporter.extractAllLinks(trimmed).isEmpty &&
                MultiProviderPlaylistImporter.looksLikeTracklist(trimmed));
    if (treatAsTracklist) {
      try {
        final imported = _multiImporter.importTracklistText(
          trimmed,
          customTitle: customTitle,
        );
        final merged = List<SpotifySyncedPlaylist>.from(state.playlists);
        final existingIdx = merged.indexWhere((p) => p.id == imported.id);
        if (existingIdx >= 0) {
          merged[existingIdx] = imported;
        } else {
          merged.insert(0, imported);
        }
        final nextState = state.copyWith(
          playlists: _sorted(merged),
          isSyncing: false,
          isHydrated: true,
          syncedPlaylistCount: merged.length,
          totalPlaylistCount: merged.length,
          lastSyncedAt: DateTime.now().toUtc(),
          clearError: true,
          statusMessage:
              'Imported "${imported.name}" (${imported.effectiveTrackCount} tracks)',
        );
        state = nextState;
        await _persistCache(nextState);
        return 1;
      } on SpotifySyncException catch (e) {
        state = state.copyWith(
          errorMessage: e.message,
          clearStatus: true,
        );
        return 0;
      }
    }

    final links = MultiProviderPlaylistImporter.extractAllLinks(trimmed);
    if (links.isEmpty) {
      state = state.copyWith(
        errorMessage: preferredSource != null
            ? 'Paste a valid ${preferredSource.label} playlist link (e.g. ${preferredSource.hintUrl}).'
            : 'Paste a valid playlist link (Spotify, Tidal, YouTube Music, Deezer, Apple Music, SoundCloud, or Qobuz).',
        clearStatus: true,
      );
      return 0;
    }

    final firstSourceLabel = links.first.source.label;
    state = state.copyWith(
      isSyncing: true,
      syncedPlaylistCount: 0,
      totalPlaylistCount: links.length,
      clearError: true,
      statusMessage: links.length == 1
          ? 'Reading $firstSourceLabel playlist...'
          : 'Reading ${links.length} playlists...',
    );

    final merged = List<SpotifySyncedPlaylist>.from(state.playlists);
    var importedCount = 0;
    final importedSources = <PlaylistImportSource>{};
    String? lastError;

    for (var i = 0; i < links.length; i++) {
      final link = links[i];
      if (!mounted) return importedCount;
      state = state.copyWith(
        syncedPlaylistCount: i,
        totalPlaylistCount: links.length,
        statusMessage: links.length == 1
            ? 'Importing ${link.source.label} playlist...'
            : 'Importing ${link.source.label} (${i + 1}/${links.length})...',
      );

      try {
        final imported = link.source == PlaylistImportSource.spotify
            ? await _linkImporter.importPlaylist(link.canonicalUrl)
            : await _multiImporter.importDetectedLink(link);
        final existingIdx = merged.indexWhere((p) => p.id == imported.id);
        if (existingIdx >= 0) {
          merged[existingIdx] = imported;
        } else {
          merged.insert(0, imported);
        }
        importedSources.add(imported.source);
        importedCount++;
      } on SpotifySyncException catch (e) {
        lastError = e.message;
      } catch (e) {
        lastError = '${link.source.label} import failed: $e';
      }
    }

    if (!mounted) return importedCount;
    final now = DateTime.now().toUtc();
    final sourceWord = importedSources.length == 1
        ? '${importedSources.first.label} '
        : '';
    final nextState = state.copyWith(
      playlists: _sorted(merged),
      isSyncing: false,
      isHydrated: true,
      syncedPlaylistCount: merged.length,
      totalPlaylistCount: merged.length,
      lastSyncedAt: importedCount > 0 ? now : state.lastSyncedAt,
      errorMessage: importedCount == 0 ? lastError : null,
      clearError: importedCount > 0,
      statusMessage: importedCount > 0
          ? 'Imported $importedCount $sourceWord${importedCount == 1 ? 'playlist' : 'playlists'}'
          : null,
      clearStatus: importedCount == 0,
    );
    state = nextState;
    if (importedCount > 0) {
      await _persistCache(nextState);
    }
    return importedCount;
  }

  /// Re-imports a single link-based playlist (e.g. a Spotify playlist that
  /// previously only fetched partial tracks or gained new songs).
  Future<bool> refreshPlaylist(SpotifySyncedPlaylist playlist) async {
    if (state.isSyncing || playlist.isLikedSongsCollection) return false;
    final url = playlist.sourceUrl.trim().isNotEmpty
        ? playlist.sourceUrl.trim()
        : (playlist.source == PlaylistImportSource.spotify &&
                LevyraSpotifyPlaylistImporter.detectPlaylistLink(playlist.id) !=
                    null
            ? 'https://open.spotify.com/playlist/${playlist.id}'
            : '');
    if (url.isEmpty) return false;
    final count = await importPlaylistsByLink(
      url,
      preferredSource: playlist.source,
    );
    return count > 0;
  }

  /// Renames an imported playlist and persists the change locally.
  Future<void> renamePlaylist(String playlistId, String newName) async {
    await updatePlaylistDetails(playlistId, name: newName);
  }

  /// Updates an imported playlist's name and/or description locally.
  Future<void> updatePlaylistDetails(
    String playlistId, {
    String? name,
    String? description,
  }) async {
    var changed = false;
    final updated = state.playlists.map((p) {
      if (p.id != playlistId || p.isLikedSongsCollection) return p;
      final nextName = name != null && name.trim().isNotEmpty
          ? name.trim()
          : p.name;
      final nextDesc = description != null ? description.trim() : p.description;
      if (nextName == p.name && nextDesc == p.description) return p;
      changed = true;
      return p.copyWith(name: nextName, description: nextDesc);
    }).toList(growable: false);
    if (!changed) return;
    final nextState = state.copyWith(playlists: _sorted(updated));
    state = nextState;
    await _persistCache(nextState);
  }

  /// Toggles pinned status for an imported playlist (pinned items sort first).
  Future<void> togglePinPlaylist(String playlistId) async {
    var changed = false;
    final updated = state.playlists.map((p) {
      if (p.id != playlistId || p.isLikedSongsCollection) return p;
      changed = true;
      return p.copyWith(isPinned: !p.isPinned);
    }).toList(growable: false);
    if (!changed) return;
    final nextState = state.copyWith(playlists: _sorted(updated));
    state = nextState;
    await _persistCache(nextState);
  }

  /// Appends deduplicated tracks to an imported playlist.
  Future<int> addTracksToPlaylist(
    String playlistId,
    List<MediaTrack> tracks,
  ) async {
    if (tracks.isEmpty) return 0;
    var added = 0;
    final updated = state.playlists.map((p) {
      if (p.id != playlistId || p.isLikedSongsCollection) return p;
      final existingIds = p.tracks.map((t) => t.id).toSet();
      final additions = <MediaTrack>[];
      for (final t in tracks) {
        if (existingIds.add(t.id)) {
          additions.add(t);
        }
      }
      added = additions.length;
      if (added == 0) return p;
      final nextTracks = <MediaTrack>[...p.tracks, ...additions];
      return p.copyWith(tracks: nextTracks, totalTracks: nextTracks.length);
    }).toList(growable: false);
    if (added == 0) return 0;
    final nextState = state.copyWith(playlists: _sorted(updated));
    state = nextState;
    await _persistCache(nextState);
    return added;
  }

  /// Removes a single track from an imported playlist.
  Future<void> removeTrackFromPlaylist(
    String playlistId,
    String trackId,
  ) async {
    var changed = false;
    final updated = state.playlists.map((p) {
      if (p.id != playlistId || p.isLikedSongsCollection) return p;
      final nextTracks = p.tracks
          .where((t) => t.id != trackId)
          .toList(growable: false);
      if (nextTracks.length == p.tracks.length) return p;
      changed = true;
      return p.copyWith(tracks: nextTracks, totalTracks: nextTracks.length);
    }).toList(growable: false);
    if (!changed) return;
    final nextState = state.copyWith(playlists: _sorted(updated));
    state = nextState;
    await _persistCache(nextState);
  }

  /// Reorders tracks inside an imported playlist using `onReorderItem`
  /// semantics (`newIndex` is already adjusted for removing `oldIndex`).
  Future<void> reorderTracks(
    String playlistId,
    int oldIndex,
    int newIndex,
  ) async {
    var changed = false;
    final updated = state.playlists.map((p) {
      if (p.id != playlistId || p.isLikedSongsCollection) return p;
      final list = List<MediaTrack>.from(p.tracks);
      if (oldIndex < 0 || oldIndex >= list.length) return p;
      final target = newIndex.clamp(0, list.length - 1);
      if (target == oldIndex) return p;
      final moved = list.removeAt(oldIndex);
      list.insert(target, moved);
      changed = true;
      return p.copyWith(tracks: list, totalTracks: list.length);
    }).toList(growable: false);
    if (!changed) return;
    final nextState = state.copyWith(playlists: _sorted(updated));
    state = nextState;
    await _persistCache(nextState);
  }

  /// Removes a single imported or synced playlist from Library storage.
  Future<void> removePlaylist(String playlistId) async {
    final remaining = state.playlists
        .where((p) => p.id != playlistId)
        .toList(growable: false);
    if (remaining.length == state.playlists.length) return;
    final nextState = state.copyWith(
      playlists: List<SpotifySyncedPlaylist>.unmodifiable(remaining),
      syncedPlaylistCount: remaining.length,
      totalPlaylistCount: remaining.length,
      clearError: true,
    );
    state = nextState;
    await _persistCache(nextState);
  }

  /// Clears cached playlists (e.g. when the Spotify user signs out).
  /// When [onlySpotify] is true, playlists imported from other providers
  /// (Tidal, YouTube Music, Deezer, Apple Music, SoundCloud, Qobuz, M3U)
  /// remain intact.
  Future<void> clearSyncedPlaylists({
    bool notifyCloudSync = false,
    bool onlySpotify = false,
  }) async {
    final remaining = onlySpotify
        ? state.playlists
            .where((p) => p.source != PlaylistImportSource.spotify)
            .toList(growable: false)
        : const <SpotifySyncedPlaylist>[];
    final next = SpotifySyncState(
      playlists: List<SpotifySyncedPlaylist>.unmodifiable(remaining),
      isHydrated: true,
      syncedPlaylistCount: remaining.length,
      totalPlaylistCount: remaining.length,
    );
    state = next;
    await _persistCache(next, notifyCloudSync: notifyCloudSync);
  }
}
