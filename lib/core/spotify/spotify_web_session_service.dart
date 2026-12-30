import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/media_track.dart';
import 'spotify_playlist_models.dart';
import 'spotify_playlist_sync_service.dart';

const String _kSpotifySpDcStorageKey = 'skift_spotify_sp_dc_v1';

/// Authenticated Spotify account profile resolved from an in-app `sp_dc` web
/// session + harvested web player bearer token.
class SpotifyWebProfile {
  const SpotifyWebProfile({
    required this.id,
    required this.displayName,
    this.email = '',
    this.avatarUrl,
    required this.accessToken,
    required this.expiresAtMs,
    required this.spDc,
  });

  final String id;
  final String displayName;
  final String email;
  final String? avatarUrl;
  final String accessToken;
  final int expiresAtMs;
  final String spDc;
}

class _SpotifyClientSession {
  const _SpotifyClientSession({
    required this.clientVersion,
    required this.deviceId,
  });

  final String clientVersion;
  final String deviceId;
}

class _SpotifyWebTokens {
  const _SpotifyWebTokens({
    required this.bearer,
    required this.expiresAtMs,
    this.clientId,
    this.clientToken,
  });

  final String bearer;
  final int expiresAtMs;
  final String? clientId;
  final String? clientToken;
}

/// Spotify account integration that authenticates using
/// the user's real Spotify web session (`sp_dc` cookie) captured from an
/// in-app WebView, harvests the web player bearer token via an offscreen
/// WebView, mints `Client-Token`, and fetches playlists & Liked Songs via
/// Spotify's Pathfinder GraphQL API.
class SpotifyWebSessionService {
  SpotifyWebSessionService({
    Dio? dio,
    FlutterSecureStorage? storage,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
              ),
            ),
        _storage = storage ?? const FlutterSecureStorage();

  static const MethodChannel _channel =
      MethodChannel('com.skift.app/spotify_web_auth');

  /// Sentinel stored in `AuthSession.refreshToken` so [SkiftAuthService]
  /// knows to refresh via the stored `sp_dc` web session rather than PKCE.
  static const String webSessionRefreshMarker = 'sp_dc_web_session';

  static const String _gqlEndpoint =
      'https://api-partner.spotify.com/pathfinder/v2/query';
  static const String _profileAttributesHash =
      '53bcb064f6cd18c23f752bc324a791194d20df612d8e1239c735144ab0399ced';
  static const String _libraryHash =
      '973e511ca44261fda7eebac8b653155e7caee3675abb4fb110cc1b8c78b091c3';
  static const String _playlistHash =
      '346811f856fb0b7e4f6c59f8ebea78dd081c6e2fb01b77c954b26259d5fc6763';
  static const String _likedHash =
      '087278b20b743578a6262c2b0b4bcd20d879c503cc359a2285baf083ef944240';
  static const String _likedCover =
      'https://misc.scdn.co/liked-songs/liked-songs-640.png';
  static const String _likedPlaylistId = 'spotify_liked_songs';
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36';

  static const int _maxPlaylists = 200;
  static const int _maxTracksPerPlaylist = 5000;

  final Dio _dio;
  final FlutterSecureStorage _storage;

  String? _cachedSpDc;
  _SpotifyWebTokens? _cachedTokens;
  _SpotifyClientSession? _cachedSession;
  String? _cachedClientToken;
  int _clientTokenExpiresAtMs = 0;

  bool get isSupportedPlatform => !kIsWeb && Platform.isAndroid;

  Future<String?> readStoredSpDc() async {
    if (_cachedSpDc != null && _cachedSpDc!.isNotEmpty) {
      return _cachedSpDc;
    }
    try {
      final raw = await _storage.read(key: _kSpotifySpDcStorageKey);
      final clean = (raw ?? '').trim();
      if (clean.isNotEmpty) {
        _cachedSpDc = clean;
        return clean;
      }
    } catch (_) {
      // Ignore secure storage errors in headless/unsupported test environments.
    }
    return null;
  }

  Future<bool> hasStoredSession() async {
    final token = await readStoredSpDc();
    return token != null && token.isNotEmpty;
  }

  /// Launches the native Android Spotify login WebView and stores the returned
  /// `sp_dc` cookie securely. Returns the cookie, or `null` if cancelled.
  Future<String?> signInWithWebView() async {
    if (!isSupportedPlatform) {
      throw const SpotifySyncException(
        'Spotify in-app WebView login is currently supported on Android.',
        code: 'unsupported_platform',
      );
    }
    final raw = await _channel.invokeMethod<String>('login');
    final spDc = (raw ?? '').trim();
    if (spDc.isEmpty) return null;

    _cachedSpDc = spDc;
    _cachedTokens = null;
    try {
      await _storage.write(key: _kSpotifySpDcStorageKey, value: spDc);
    } catch (_) {}
    return spDc;
  }

  /// Signs out from the Spotify web session only (cookies + WebStorage + stored
  /// `sp_dc`). Leaves all other sessions untouched.
  Future<void> clearSession() async {
    _cachedSpDc = null;
    _cachedTokens = null;
    _cachedClientToken = null;
    _clientTokenExpiresAtMs = 0;
    try {
      await _storage.delete(key: _kSpotifySpDcStorageKey);
    } catch (_) {}
    if (isSupportedPlatform) {
      try {
        await _channel.invokeMethod<bool>('clearSession');
      } catch (_) {}
    }
  }

  /// Refreshes the Spotify web player bearer token using the stored `sp_dc`
  /// cookie and returns the fresh token + expiry timestamp.
  Future<({String accessToken, int expiresAtMs})> refreshAccessToken({
    bool force = false,
  }) async {
    if (force) {
      _cachedTokens = null;
    }
    final tokens = await _ensureTokens();
    return (accessToken: tokens.bearer, expiresAtMs: tokens.expiresAtMs);
  }

  /// Fetches the signed-in Spotify user's profile (`id`, `displayName`,
  /// `email`, `avatarUrl`) using the stored `sp_dc` session and harvested web
  /// player bearer token.
  Future<SpotifyWebProfile> fetchCurrentUserProfile({
    bool forceTokenRefresh = false,
  }) async {
    final spDc = await readStoredSpDc();
    if (spDc == null || spDc.isEmpty) {
      throw const SpotifySyncException(
        'Connect your Spotify account first.',
        code: 'not_signed_in',
      );
    }
    if (forceTokenRefresh) {
      _cachedTokens = null;
    }
    final tokens = await _ensureTokens();

    var spotifyId = '';
    var displayName = '';
    var email = '';
    String? avatarUrl;

    // 1. Primary: Spotify Web API `/v1/me` with harvested web player bearer.
    try {
      final meResponse = await _dio.get<String>(
        'https://api.spotify.com/v1/me',
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 10),
          headers: <String, dynamic>{
            'Authorization': 'Bearer ${tokens.bearer}',
            'Accept': 'application/json',
            'Origin': 'https://open.spotify.com',
            'Referer': 'https://open.spotify.com/',
            'User-Agent': _userAgent,
            if (tokens.clientToken != null && tokens.clientToken!.isNotEmpty)
              'Client-Token': tokens.clientToken!,
          },
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      if (meResponse.statusCode == 200 &&
          (meResponse.data ?? '').trim().isNotEmpty) {
        final decoded = jsonDecode(meResponse.data!);
        if (decoded is Map) {
          spotifyId = (decoded['id'] ?? '').toString().trim();
          displayName = (decoded['display_name'] ?? '').toString().trim();
          email = (decoded['email'] ?? '').toString().trim().toLowerCase();
          final images = decoded['images'];
          if (images is List && images.isNotEmpty) {
            for (final item in images) {
              if (item is Map) {
                final url = (item['url'] ?? '').toString().trim();
                if (url.isNotEmpty) {
                  avatarUrl = url;
                  break;
                }
              }
            }
          }
        }
      }
    } catch (_) {
      // Fall through to Pathfinder GraphQL profileAttributes.
    }

    // 2. Fallback: Pathfinder GraphQL `profileAttributes` for username/name/avatar.
    if (spotifyId.isEmpty || displayName.isEmpty || avatarUrl == null) {
      try {
        final headers = await _authHeaders();
        final root = await _gql(
          operation: 'profileAttributes',
          sha256Hash: _profileAttributesHash,
          variables: const <String, dynamic>{},
          headers: headers,
        );
        final data = root['data'];
        final me = data is Map ? data['me'] : null;
        final profile = me is Map ? me['profile'] : null;
        if (profile is Map) {
          if (spotifyId.isEmpty) {
            spotifyId = (profile['username'] ?? '').toString().trim();
          }
          if (displayName.isEmpty) {
            displayName = (profile['name'] ?? '').toString().trim();
          }
          if (avatarUrl == null) {
            final avatar = profile['avatar'];
            final sources = avatar is Map ? avatar['sources'] : null;
            if (sources is List) {
              for (final src in sources) {
                if (src is Map) {
                  final url = (src['url'] ?? '').toString().trim();
                  if (url.isNotEmpty) {
                    avatarUrl = url;
                    break;
                  }
                }
              }
            }
          }
        }
      } catch (_) {
        // Non-fatal; continue with best-effort account settings / fallback.
      }
    }

    // 3. Best-effort account email lookup via Spotify account settings cookie.
    if (email.isEmpty || spotifyId.isEmpty) {
      try {
        final acctRes = await _dio.get<String>(
          'https://www.spotify.com/api/account-settings/v1/profile',
          options: Options(
            responseType: ResponseType.plain,
            receiveTimeout: const Duration(seconds: 6),
            headers: <String, dynamic>{
              'Cookie': 'sp_dc=$spDc',
              'Accept': 'application/json',
              'User-Agent': _userAgent,
            },
            validateStatus: (status) => status != null && status < 500,
          ),
        );
        if (acctRes.statusCode == 200 &&
            (acctRes.data ?? '').trim().isNotEmpty) {
          final decoded = jsonDecode(acctRes.data!);
          if (decoded is Map) {
            final profile = decoded['profile'] is Map
                ? decoded['profile'] as Map
                : decoded;
            if (email.isEmpty) {
              email = (profile['email'] ?? '').toString().trim().toLowerCase();
            }
            if (spotifyId.isEmpty) {
              spotifyId = (profile['username'] ?? '').toString().trim();
            }
          }
        }
      } catch (_) {}
    }

    if (spotifyId.isEmpty) {
      final digest = sha256.convert(utf8.encode(spDc)).toString();
      spotifyId = digest.substring(0, 16);
    }
    if (displayName.isEmpty) {
      displayName =
          email.isNotEmpty ? email.split('@').first : 'Spotify Listener';
    }

    return SpotifyWebProfile(
      id: spotifyId,
      displayName: displayName,
      email: email,
      avatarUrl: avatarUrl,
      accessToken: tokens.bearer,
      expiresAtMs: tokens.expiresAtMs,
      spDc: spDc,
    );
  }

  /// Fetches all user playlists (plus Liked Songs) from Spotify's Pathfinder
  /// GraphQL API using the captured `sp_dc` web session.
  Future<List<SpotifySyncedPlaylist>> fetchAllUserPlaylists({
    SpotifySyncProgressCallback? onProgress,
    bool includeLikedSongs = true,
  }) async {
    final headers = await _authHeaders();

    final playlistHeaders = <_RawSpotifyPlaylist>[];
    var offset = 0;
    var guard = 0;
    while (playlistHeaders.length < _maxPlaylists && guard < 20) {
      guard++;
      final root = await _gql(
        operation: 'libraryV3',
        sha256Hash: _libraryHash,
        variables: <String, dynamic>{
          'filters': const <String>['Playlists'],
          'order': null,
          'textFilter': '',
          'features': const <String>[
            'LIKED_SONGS',
            'YOUR_EPISODES_V2',
            'PRERELEASES',
            'EVENTS',
          ],
          'limit': 50,
          'offset': offset,
          'flatten': true,
          'expandedFolders': const <String>[],
          'folderUri': null,
          'includeFoldersWhenFlattening': false,
        },
        headers: headers,
      );
      final page = _parsePlaylistPage(root);
      playlistHeaders.addAll(page.items);
      offset += page.rawCount;
      if (page.rawCount == 0 || offset >= page.total) break;
    }

    final results = <SpotifySyncedPlaylist>[];
    final total = playlistHeaders.length;

    if (includeLikedSongs) {
      onProgress?.call(0, total, 'Liked Songs');
      try {
        final liked = await _fetchTracks(
          headers: headers,
          playlistId: _likedPlaylistId,
          isLiked: true,
        );
        if (liked.isNotEmpty) {
          results.add(
            SpotifySyncedPlaylist(
              id: _likedPlaylistId,
              name: 'Spotify Liked Songs',
              description: 'Synced from your Spotify account',
              imageUrl: _likedCover,
              ownerName: 'Spotify',
              totalTracks: liked.length,
              isLikedSongsCollection: true,
              source: PlaylistImportSource.spotify,
              tracks: List<MediaTrack>.unmodifiable(liked),
            ),
          );
        }
      } on SpotifySyncException {
        // Keep syncing remaining playlists even if Liked Songs fails.
      }
    }

    for (var i = 0; i < playlistHeaders.length; i++) {
      final header = playlistHeaders[i];
      onProgress?.call(i, total, header.name);
      final tracks = await _fetchTracks(
        headers: headers,
        playlistId: header.id,
        isLiked: false,
      );
      results.add(
        SpotifySyncedPlaylist(
          id: header.id,
          name: header.name,
          imageUrl: header.imageUrl,
          ownerName: header.owner,
          totalTracks: tracks.length,
          source: PlaylistImportSource.spotify,
          sourceUrl: 'https://open.spotify.com/playlist/${header.id}',
          tracks: List<MediaTrack>.unmodifiable(tracks),
        ),
      );
    }

    onProgress?.call(total, total, 'Done');
    return results;
  }

  Future<List<MediaTrack>> _fetchTracks({
    required Map<String, String> headers,
    required String playlistId,
    required bool isLiked,
  }) async {
    final tracks = <MediaTrack>[];
    var offset = 0;
    var guard = 0;
    while (tracks.length < _maxTracksPerPlaylist && guard < 60) {
      guard++;
      final root = isLiked
          ? await _gql(
              operation: 'fetchLibraryTracks',
              sha256Hash: _likedHash,
              variables: <String, dynamic>{
                'offset': offset,
                'limit': 100,
              },
              headers: headers,
            )
          : await _gql(
              operation: 'fetchPlaylist',
              sha256Hash: _playlistHash,
              variables: <String, dynamic>{
                'uri': 'spotify:playlist:$playlistId',
                'offset': offset,
                'limit': 100,
                'enableWatchFeedEntrypoint': false,
              },
              headers: headers,
            );
      final page = isLiked ? _parseLikedPage(root) : _parseTrackPage(root);
      tracks.addAll(page.items);
      offset += page.rawCount;
      if (page.rawCount == 0 || offset >= page.total) break;
    }
    return tracks;
  }

  Future<Map<String, String>> _authHeaders() async {
    final tokens = await _ensureTokens();
    return <String, String>{
      'Authorization': 'Bearer ${tokens.bearer}',
      'Accept': 'application/json',
      'app-platform': 'WebPlayer',
      'Origin': 'https://open.spotify.com',
      'Referer': 'https://open.spotify.com/',
      'User-Agent': _userAgent,
      if (tokens.clientToken != null && tokens.clientToken!.isNotEmpty)
        'Client-Token': tokens.clientToken!,
    };
  }

  Future<_SpotifyWebTokens> _ensureTokens() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final cached = _cachedTokens;
    if (cached != null && now < cached.expiresAtMs - 30000) {
      return cached;
    }

    final spDc = await readStoredSpDc();
    if (spDc == null || spDc.isEmpty) {
      throw const SpotifySyncException(
        'Connect your Spotify account first.',
        code: 'not_signed_in',
      );
    }

    if (!isSupportedPlatform) {
      throw const SpotifySyncException(
        'Spotify web token harvesting is currently supported on Android.',
        code: 'unsupported_platform',
      );
    }

    final harvested = await _channel.invokeMapMethod<String, dynamic>(
      'harvestToken',
      <String, dynamic>{'spDc': spDc},
    );
    final bearer = (harvested?['accessToken'] ?? '').toString().trim();
    if (bearer.isEmpty) {
      throw const SpotifySyncException(
        'Spotify session expired or could not mint a web token. Please sign in again.',
        code: 'token_harvest_failed',
      );
    }
    final expiresAtMs = (harvested?['expiresAtMs'] as num?)?.toInt() ??
        (now + 3600 * 1000);
    final clientIdRaw = (harvested?['clientId'] ?? '').toString().trim();
    final clientId = clientIdRaw.isNotEmpty ? clientIdRaw : null;

    String? clientToken;
    if (clientId != null) {
      clientToken = await _mintClientToken(clientId);
    }

    final next = _SpotifyWebTokens(
      bearer: bearer,
      expiresAtMs: expiresAtMs,
      clientId: clientId,
      clientToken: clientToken,
    );
    _cachedTokens = next;
    return next;
  }

  Future<String?> _mintClientToken(String clientId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_cachedClientToken != null && now < _clientTokenExpiresAtMs - 30000) {
      return _cachedClientToken;
    }

    final session = await _fetchClientSession();
    if (session == null) return null;

    final payload = jsonEncode(<String, dynamic>{
      'client_data': <String, dynamic>{
        'client_version': session.clientVersion,
        'client_id': clientId,
        'js_sdk_data': <String, dynamic>{
          'device_brand': 'unknown',
          'device_model': 'unknown',
          'os': 'android',
          'os_version': '',
          'device_id': session.deviceId,
          'device_type': 'smartphone',
        },
      },
    });

    try {
      // Bare "application/json" (no charset) is required by clienttoken.
      final response = await _dio.post<String>(
        'https://clienttoken.spotify.com/v1/clienttoken',
        data: utf8.encode(payload),
        options: Options(
          responseType: ResponseType.plain,
          headers: const <String, dynamic>{
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'User-Agent': _userAgent,
          },
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final root = jsonDecode(response.data!);
      if (root is! Map) return null;
      if (root['response_type'] != 'RESPONSE_GRANTED_TOKEN_RESPONSE') {
        return null;
      }
      final granted = root['granted_token'];
      if (granted is! Map) return null;
      final token = (granted['token'] ?? '').toString().trim();
      if (token.isEmpty) return null;
      final ttlSec =
          int.tryParse((granted['expires_after_seconds'] ?? '').toString()) ??
              3600;
      _cachedClientToken = token;
      _clientTokenExpiresAtMs = now + ttlSec * 1000;
      return token;
    } catch (_) {
      return null;
    }
  }

  Future<_SpotifyClientSession?> _fetchClientSession() async {
    if (_cachedSession != null) return _cachedSession;
    try {
      final response = await _dio.get<String>(
        'https://open.spotify.com',
        options: Options(
          responseType: ResponseType.plain,
          headers: const <String, dynamic>{'User-Agent': _userAgent},
        ),
      );
      final html = response.data ?? '';
      if (html.isEmpty) return null;

      final match = RegExp(
        r'<script id="appServerConfig" type="text/plain">([^<]+)</script>',
      ).firstMatch(html);
      if (match == null) return null;

      final decodedJson = utf8.decode(base64Decode(match.group(1)!));
      final config = jsonDecode(decodedJson);
      if (config is! Map) return null;
      final clientVersion = (config['clientVersion'] ?? '').toString().trim();
      if (clientVersion.isEmpty) return null;

      String? spT;
      final setCookies = response.headers.map['set-cookie'] ?? const <String>[];
      for (final header in setCookies) {
        final m = RegExp(r'sp_t=([^;]+)').firstMatch(header);
        if (m != null) {
          spT = m.group(1);
          break;
        }
      }

      final session = _SpotifyClientSession(
        clientVersion: clientVersion,
        deviceId: spT ?? _randomDeviceId(),
      );
      _cachedSession = session;
      return session;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _gql({
    required String operation,
    required String sha256Hash,
    required Map<String, dynamic> variables,
    required Map<String, String> headers,
  }) async {
    final body = jsonEncode(<String, dynamic>{
      'variables': variables,
      'operationName': operation,
      'extensions': <String, dynamic>{
        'persistedQuery': <String, dynamic>{
          'version': 1,
          'sha256Hash': sha256Hash,
        },
      },
    });

    final response = await _dio.post<String>(
      _gqlEndpoint,
      data: body,
      options: Options(
        responseType: ResponseType.plain,
        headers: <String, dynamic>{
          ...headers,
          'Content-Type': 'application/json; charset=utf-8',
        },
        validateStatus: (status) => status != null && status < 600,
      ),
    );
    final status = response.statusCode ?? 0;
    if (status == 401 || status == 403) {
      _cachedTokens = null;
      throw SpotifySyncException(
        'Spotify session expired ($status). Please reconnect your Spotify account.',
        code: 'session_expired',
        statusCode: status,
      );
    }
    if (status < 200 || status >= 300 || response.data == null) {
      throw SpotifySyncException(
        'Spotify $operation failed ($status).',
        code: 'gql_error',
        statusCode: status,
      );
    }
    final decoded = jsonDecode(response.data!);
    if (decoded is! Map) {
      throw SpotifySyncException(
        'Spotify $operation returned invalid JSON.',
        code: 'invalid_json',
      );
    }
    final root = Map<String, dynamic>.from(decoded);
    final errors = root['errors'];
    if (errors is List && errors.isNotEmpty && errors.first is Map) {
      final msg = (errors.first['message'] ?? '').toString().trim();
      if (msg.isNotEmpty) {
        throw SpotifySyncException(msg, code: 'gql_error');
      }
    }
    return root;
  }

  static _ParsedPage<_RawSpotifyPlaylist> _parsePlaylistPage(
    Map<String, dynamic> root,
  ) {
    final library = _asMap(_asMap(root['data'])?['me'])?['libraryV3'];
    final libMap = _asMap(library);
    if (libMap == null) {
      return const _ParsedPage<_RawSpotifyPlaylist>(
        items: <_RawSpotifyPlaylist>[],
        total: 0,
        rawCount: 0,
      );
    }
    final rawItems = _asList(libMap['items']);
    final items = <_RawSpotifyPlaylist>[];
    for (final entry in rawItems) {
      final wrapper = _asMap(_asMap(entry)?['item']);
      if (wrapper == null) continue;
      final typeName = (wrapper['__typename'] ?? '').toString();
      if (!typeName.toLowerCase().contains('playlist')) continue;
      final data = _asMap(wrapper['data']);
      if (data == null || data['__typename'] != 'Playlist') continue;
      final uri = (wrapper['_uri'] ?? '').toString();
      final name = (data['name'] ?? '').toString().trim();
      if (uri.isEmpty || name.isEmpty) continue;
      final id = uri.split(':').last;
      final owner = _asMap(_asMap(data['ownerV2'])?['data'])?['name']?.toString() ?? '';
      final imageUrl = _largestSource(_asMap(data['images'])) ?? '';
      items.add(
        _RawSpotifyPlaylist(
          id: id,
          name: name,
          owner: owner.trim(),
          imageUrl: imageUrl,
        ),
      );
    }
    final total = (libMap['totalCount'] as num?)?.toInt() ?? rawItems.length;
    return _ParsedPage<_RawSpotifyPlaylist>(
      items: items,
      total: total,
      rawCount: rawItems.length,
    );
  }

  static _ParsedPage<MediaTrack> _parseTrackPage(Map<String, dynamic> root) {
    final content = _asMap(
      _asMap(_asMap(root['data'])?['playlistV2'])?['content'],
    );
    if (content == null) {
      return const _ParsedPage<MediaTrack>(
        items: <MediaTrack>[],
        total: 0,
        rawCount: 0,
      );
    }
    final rawItems = _asList(content['items']);
    final items = <MediaTrack>[];
    for (final entry in rawItems) {
      final data = _asMap(_asMap(_asMap(entry)?['itemV2'])?['data']);
      if (data == null) continue;
      final track = _mapSpotifyTrack(data, fallbackUri: data['uri']?.toString());
      if (track != null) items.add(track);
    }
    final total = (content['totalCount'] as num?)?.toInt() ?? rawItems.length;
    return _ParsedPage<MediaTrack>(
      items: items,
      total: total,
      rawCount: rawItems.length,
    );
  }

  static _ParsedPage<MediaTrack> _parseLikedPage(Map<String, dynamic> root) {
    final tracks = _asMap(
      _asMap(_asMap(_asMap(root['data'])?['me'])?['library'])?['tracks'],
    );
    if (tracks == null) {
      return const _ParsedPage<MediaTrack>(
        items: <MediaTrack>[],
        total: 0,
        rawCount: 0,
      );
    }
    final rawItems = _asList(tracks['items']);
    final items = <MediaTrack>[];
    for (final entry in rawItems) {
      final wrapper = _asMap(_asMap(entry)?['track']);
      final data = _asMap(wrapper?['data']);
      if (data == null) continue;
      final track = _mapSpotifyTrack(
        data,
        fallbackUri: wrapper?['_uri']?.toString() ?? data['uri']?.toString(),
      );
      if (track != null) items.add(track);
    }
    final total = (tracks['totalCount'] as num?)?.toInt() ?? rawItems.length;
    return _ParsedPage<MediaTrack>(
      items: items,
      total: total,
      rawCount: rawItems.length,
    );
  }

  static MediaTrack? _mapSpotifyTrack(
    Map<String, dynamic> data, {
    String? fallbackUri,
  }) {
    final title = (data['name'] ?? '').toString().trim();
    if (title.isEmpty) return null;
    final uri = (fallbackUri ?? data['uri'] ?? data['_uri'] ?? '').toString();
    if (uri.isEmpty) return null;
    final spotifyId = uri.split(':').last;

    final artistItems = _asList(_asMap(data['artists'])?['items']);
    final artists = artistItems
        .map((a) => _asMap(_asMap(a)?['profile'])?['name']?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty)
        .join(', ');

    final albumMap = _asMap(data['albumOfTrack']);
    final albumName = (albumMap?['name'] ?? '').toString().trim();
    final durationMs = (_asMap(data['trackDuration'])?['totalMilliseconds'] as num?)
            ?.toInt() ??
        (_asMap(data['duration'])?['totalMilliseconds'] as num?)?.toInt() ??
        0;
    final sources = _asList(_asMap(albumMap?['coverArt'])?['sources']);
    final artworkUrl = sources
        .map((s) => (_asMap(s)?['url'] ?? '').toString().trim())
        .where((u) => u.isNotEmpty)
        .lastOrNull ??
        '';

    final stableId = spotifyId.isNotEmpty
        ? 'sp_$spotifyId'
        : 'sp_${(title + artists).hashCode.abs()}';

    return MediaTrack(
      id: stableId,
      title: title,
      artist: artists.isEmpty ? 'Unknown Artist' : artists,
      album: albumName,
      provider: TrackProvider.ytmusic,
      durationSec: durationMs > 0 ? (durationMs / 1000).round() : 0,
      artworkUrl: artworkUrl,
      accentSeed: stableId.hashCode.abs(),
    );
  }

  static String? _largestSource(Map<String, dynamic>? images) {
    final items = _asList(images?['items']);
    if (items.isEmpty) return null;
    final sources = _asList(_asMap(items.first)?['sources']);
    String? bestUrl;
    var bestWidth = -1;
    for (final source in sources) {
      final map = _asMap(source);
      if (map == null) continue;
      final url = (map['url'] ?? '').toString().trim();
      if (url.isEmpty) continue;
      final width = (map['width'] as num?)?.toInt() ?? 0;
      if (width >= bestWidth) {
        bestWidth = width;
        bestUrl = url;
      }
    }
    return bestUrl;
  }

  static Map<String, dynamic>? _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : null;

  static List<dynamic> _asList(dynamic value) =>
      value is List ? value : const <dynamic>[];

  static String _randomDeviceId() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

class _RawSpotifyPlaylist {
  const _RawSpotifyPlaylist({
    required this.id,
    required this.name,
    required this.owner,
    required this.imageUrl,
  });

  final String id;
  final String name;
  final String owner;
  final String imageUrl;
}

class _ParsedPage<T> {
  const _ParsedPage({
    required this.items,
    required this.total,
    required this.rawCount,
  });

  final List<T> items;
  final int total;
  final int rawCount;
}
