import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../models/media_track.dart';

enum DiscordRpcStatus {
  disconnected,
  connecting,
  ready,
  connected,
  error,
}

/// Presets for the "Listening to `<Name>`" label and corner badge icon on
/// Discord Rich Presence cards.
enum DiscordPresencePreset {
  skift(
    id: 'skift',
    label: 'Skift',
    presenceName: 'Skift',
    iconUrl: '',
  ),
  spotify(
    id: 'spotify',
    label: 'Spotify',
    presenceName: 'Spotify',
    iconUrl: 'https://www.google.com/s2/favicons?domain=open.spotify.com&sz=128',
  ),
  spotifyPremium(
    id: 'spotify_premium',
    label: 'Spotify Premium',
    presenceName: 'Spotify Premium',
    iconUrl: 'https://www.google.com/s2/favicons?domain=open.spotify.com&sz=128',
  ),
  appleMusic(
    id: 'apple_music',
    label: 'Apple Music',
    presenceName: 'Apple Music',
    iconUrl: 'https://www.google.com/s2/favicons?domain=music.apple.com&sz=128',
  ),
  youtubeMusic(
    id: 'youtube_music',
    label: 'YouTube Music',
    presenceName: 'YouTube Music',
    iconUrl: 'https://www.google.com/s2/favicons?domain=music.youtube.com&sz=128',
  ),
  tidal(
    id: 'tidal',
    label: 'TIDAL',
    presenceName: 'TIDAL',
    iconUrl: 'https://www.google.com/s2/favicons?domain=tidal.com&sz=128',
  ),
  custom(
    id: 'custom',
    label: 'Custom',
    presenceName: 'Skift',
    iconUrl: '',
  );

  const DiscordPresencePreset({
    required this.id,
    required this.label,
    required this.presenceName,
    required this.iconUrl,
  });

  final String id;
  final String label;
  final String presenceName;
  final String iconUrl;

  static DiscordPresencePreset fromId(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final value in values) {
      if (value.id == clean) return value;
    }
    return DiscordPresencePreset.skift;
  }
}

/// Tri-state outcome returned when refreshing an OAuth2 Bearer token after
/// Gateway close code `4004` or expiry.
sealed class DiscordOAuthRefreshOutcome {
  const DiscordOAuthRefreshOutcome();
}

class DiscordOAuthRefreshed extends DiscordOAuthRefreshOutcome {
  const DiscordOAuthRefreshed(this.accessToken);
  final String accessToken;
}

class DiscordOAuthRevoked extends DiscordOAuthRefreshOutcome {
  const DiscordOAuthRevoked();
}

class DiscordOAuthTransientFailure extends DiscordOAuthRefreshOutcome {
  const DiscordOAuthTransientFailure();
}

/// Pure Discord Gateway OP 3 Presence payload builder (verified by unit tests).
class DiscordPresencePayload {
  DiscordPresencePayload._();

  static const String defaultApplicationName = 'Skift';

  /// Builds a Discord Gateway OP 3 `Presence Update` JSON packet displaying
  /// "Listening to Skift" with track title, artist, album, and optional live
  /// progress timestamps.
  static Map<String, dynamic> buildListeningPacket({
    required MediaTrack? track,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
    required bool showTimestamps,
    required bool showWhenPaused,
    String? applicationId,
    String? applicationName,
    String? largeImage,
    String? smallImage,
    String? smallText,
    DateTime? nowUtc,
  }) {
    if (track == null || (!isPlaying && !showWhenPaused)) {
      return <String, dynamic>{
        'op': 3,
        'd': <String, dynamic>{
          'since': null,
          'activities': const <Map<String, dynamic>>[],
          'status': 'online',
          'afk': false,
        },
      };
    }

    final nowMs = (nowUtc ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    final cleanTitle = track.title.trim().isNotEmpty
        ? track.title.trim()
        : 'Unknown Track';
    final cleanArtist = track.artist.trim().isNotEmpty
        ? track.artist.trim()
        : 'Unknown Artist';
    final stateText = isPlaying ? cleanArtist : '$cleanArtist · Paused';
    final cleanAppId = applicationId?.trim() ?? '';
    final rawAppName = applicationName?.trim() ?? '';
    final cleanAppName =
        rawAppName.isNotEmpty ? rawAppName : defaultApplicationName;
    final cleanLargeImage = largeImage?.trim() ?? '';
    final cleanSmallImage = smallImage?.trim() ?? '';
    final cleanSmallText = smallText?.trim() ?? '';
    final cleanAlbum = track.album.trim();

    final assets = <String, String>{
      if (cleanLargeImage.isNotEmpty) 'large_image': cleanLargeImage,
      if (cleanLargeImage.isNotEmpty && cleanAlbum.isNotEmpty)
        'large_text':
            cleanAlbum.length > 128 ? cleanAlbum.substring(0, 128) : cleanAlbum,
      if (cleanSmallImage.isNotEmpty) 'small_image': cleanSmallImage,
      if (cleanSmallImage.isNotEmpty && cleanSmallText.isNotEmpty)
        'small_text': cleanSmallText.length > 128
            ? cleanSmallText.substring(0, 128)
            : cleanSmallText,
    };

    final activity = <String, dynamic>{
      'name': cleanAppName.length > 128
          ? cleanAppName.substring(0, 128)
          : cleanAppName,
      'type': 2, // Listening
      'details': cleanTitle.length > 128 ? cleanTitle.substring(0, 128) : cleanTitle,
      'state': stateText.length > 128 ? stateText.substring(0, 128) : stateText,
      if (cleanAppId.isNotEmpty) 'application_id': cleanAppId,
      if (assets.isNotEmpty) 'assets': assets,
    };

    if (showTimestamps && isPlaying && !track.isLive && duration.inSeconds > 0) {
      final posMs = position.inMilliseconds.clamp(0, duration.inMilliseconds);
      final startMs = nowMs - posMs;
      final endMs = startMs + duration.inMilliseconds;
      activity['timestamps'] = <String, int>{
        'start': startMs,
        'end': endMs,
      };
    } else if (showTimestamps && isPlaying && track.isLive) {
      activity['timestamps'] = <String, int>{
        'start': nowMs,
      };
    }

    return <String, dynamic>{
      'op': 3,
      'd': <String, dynamic>{
        'since': null,
        'activities': <Map<String, dynamic>>[activity],
        'status': 'online',
        'afk': false,
      },
    };
  }
}

/// Native Dart WebSocket client for Discord Gateway Rich Presence
/// (`wss://gateway.discord.gg/?v=10&encoding=json`).
class DiscordRpcService {
  DiscordRpcService({
    this.onStatusChanged,
    String? gatewayUrl,
  }) : _gatewayUrl = gatewayUrl ?? defaultGatewayUrl;

  static const String defaultGatewayUrl =
      'wss://gateway.discord.gg/?v=10&encoding=json';
  static const int _maxOAuthRefreshAttempts = 3;

  final String _gatewayUrl;

  final void Function(
    DiscordRpcStatus status, {
    String? username,
    String? error,
  })? onStatusChanged;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  String _token = '';
  bool _useOAuthBearer = false;
  String _applicationId = '';
  Future<String> Function()? _tokenProvider;
  Future<DiscordOAuthRefreshOutcome> Function(String failedToken)? _onRefreshToken;
  int _oauthRefreshAttempts = 0;
  int? _lastSeq;
  bool _manualClose = false;
  bool _isReady = false;
  int _reconnectAttempt = 0;
  Map<String, dynamic>? _pendingPresence;
  DateTime? _lastPresenceSentAt;

  DiscordRpcStatus _status = DiscordRpcStatus.disconnected;
  DiscordRpcStatus get status => _status;

  void _emit(DiscordRpcStatus next, {String? username, String? error}) {
    _status = next;
    onStatusChanged?.call(next, username: username, error: error);
  }

  Future<void> connect(
    String token, {
    bool useOAuthBearer = false,
    String? applicationId,
    Future<String> Function()? tokenProvider,
    Future<DiscordOAuthRefreshOutcome> Function(String failedToken)?
        onRefreshToken,
  }) async {
    final trimmed = token.trim();
    if (kIsWeb || trimmed.isEmpty) {
      await disconnect();
      return;
    }
    _token = trimmed;
    _useOAuthBearer = useOAuthBearer;
    _applicationId = applicationId?.trim() ?? '';
    _tokenProvider = tokenProvider;
    _onRefreshToken = onRefreshToken;
    _oauthRefreshAttempts = 0;
    _manualClose = false;
    _reconnectAttempt = 0;
    await _openSocket();
  }

  Future<void> _openSocket() async {
    _cleanupSocketOnly();
    if (_manualClose || _token.isEmpty) return;

    _emit(DiscordRpcStatus.connecting);
    try {
      final ws = await WebSocket.connect(_gatewayUrl).timeout(
        const Duration(seconds: 10),
      );
      if (_manualClose) {
        await ws.close();
        return;
      }
      _socket = ws;
      _sub = ws.listen(
        _handleMessage,
        onError: (_) {
          _scheduleReconnect('Gateway connection interrupted.');
        },
        onDone: () {
          final closeCode = ws.closeCode;
          if (closeCode == 4004) {
            unawaited(_handleAuthClose());
            return;
          }
          if (!_manualClose) {
            _scheduleReconnect('Gateway disconnected (code $closeCode).');
          }
        },
        cancelOnError: true,
      );
    } catch (e) {
      _scheduleReconnect('Unable to reach Discord Gateway.');
    }
  }

  Future<void> _handleAuthClose() async {
    if (_manualClose) return;
    if (_useOAuthBearer &&
        _onRefreshToken != null &&
        _oauthRefreshAttempts < _maxOAuthRefreshAttempts) {
      _cleanupSocketOnly();
      _oauthRefreshAttempts += 1;
      DiscordOAuthRefreshOutcome outcome;
      try {
        outcome = await _onRefreshToken!.call(_token);
      } catch (_) {
        outcome = const DiscordOAuthTransientFailure();
      }
      if (_manualClose) return;
      switch (outcome) {
        case DiscordOAuthRefreshed(:final accessToken):
          final fresh = accessToken.trim();
          if (fresh.isNotEmpty) {
            _token = fresh;
            if (_oauthRefreshAttempts == 1) {
              await _openSocket();
            } else {
              _scheduleReconnect('Refreshing Discord session...');
            }
            return;
          }
        case DiscordOAuthTransientFailure():
          _scheduleReconnect('Unable to refresh Discord session.');
          return;
        case DiscordOAuthRevoked():
          break;
      }
    }

    _manualClose = true;
    _cleanupSocketOnly();
    _emit(
      DiscordRpcStatus.error,
      error: _useOAuthBearer
          ? 'Discord session expired. Sign in again.'
          : 'Discord rejected the token (4004 Authentication failed).',
    );
  }

  void _handleMessage(dynamic raw) {
    if (raw is! String) return;
    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      msg = decoded;
    } catch (_) {
      return;
    }

    final seq = (msg['s'] as num?)?.toInt();
    if (seq != null) _lastSeq = seq;
    final op = (msg['op'] as num?)?.toInt() ?? -1;

    switch (op) {
      case 10: // Hello
        final intervalMs =
            ((msg['d'] as Map?)?['heartbeat_interval'] as num?)?.toInt() ??
                41250;
        _startHeartbeat(intervalMs.clamp(5000, 120000));
        unawaited(_sendIdentify());
        break;
      case 1: // Heartbeat request
        _sendHeartbeat();
        break;
      case 7: // Reconnect
      case 9: // Invalid Session
        _scheduleReconnect('Discord requested reconnect.');
        break;
      case 0: // Dispatch
        final eventName = (msg['t'] ?? '').toString();
        if (eventName == 'READY') {
          _isReady = true;
          _reconnectAttempt = 0;
          _oauthRefreshAttempts = 0;
          final user = (msg['d'] as Map?)?['user'];
          final name = user is Map
              ? ((user['global_name'] ?? user['username'] ?? '')
                  .toString()
                  .trim())
              : '';
          _emit(
            DiscordRpcStatus.connected,
            username: name.isNotEmpty ? name : 'Discord Connected',
          );
          if (_pendingPresence != null) {
            _sendRaw(_pendingPresence!);
          }
        }
        break;
      default:
        break;
    }
  }

  void _startHeartbeat(int intervalMs) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      _sendHeartbeat();
    });
  }

  void _sendHeartbeat() {
    _sendRaw(<String, dynamic>{'op': 1, 'd': _lastSeq});
  }

  Future<void> _sendIdentify() async {
    var activeToken = _token;
    if (_useOAuthBearer && _tokenProvider != null) {
      try {
        final fresh = (await _tokenProvider!.call()).trim();
        if (fresh.isNotEmpty) {
          activeToken = fresh;
          _token = fresh;
        }
      } catch (_) {}
    }
    if (_manualClose || _socket == null || activeToken.isEmpty) return;

    if (_useOAuthBearer) {
      final bearer = activeToken.startsWith('Bearer ')
          ? activeToken
          : 'Bearer $activeToken';
      _sendRaw(<String, dynamic>{
        'op': 2,
        'd': <String, dynamic>{
          'token': bearer,
          'intents': 0,
          'compress': false,
          'properties': <String, String>{
            'os': Platform.isAndroid ? 'Android' : 'Windows',
            'browser': Platform.isAndroid ? 'Discord Android' : 'Skift',
            'device': _applicationId.isNotEmpty ? _applicationId : 'Skift',
          },
        },
      });
      return;
    }

    _sendRaw(<String, dynamic>{
      'op': 2,
      'd': <String, dynamic>{
        'token': activeToken,
        'capabilities': 0,
        'properties': <String, String>{
          'os': Platform.isAndroid ? 'Android' : 'Windows',
          'browser': 'Skift',
          'device': 'Skift',
        },
        'presence': <String, dynamic>{
          'status': 'online',
          'since': 0,
          'activities': const <Map<String, dynamic>>[],
          'afk': false,
        },
      },
    });
  }

  /// Pushes a live Listening presence update (throttled safely to avoid
  /// Discord Gateway rate limits).
  void updatePresence({
    required MediaTrack? track,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
    required bool showTimestamps,
    required bool showWhenPaused,
    String? applicationName,
    String? largeImage,
    String? smallImage,
    String? smallText,
    bool force = false,
  }) {
    final packet = DiscordPresencePayload.buildListeningPacket(
      track: track,
      isPlaying: isPlaying,
      position: position,
      duration: duration,
      showTimestamps: showTimestamps,
      showWhenPaused: showWhenPaused,
      applicationId: _useOAuthBearer ? _applicationId : null,
      applicationName: applicationName,
      largeImage: largeImage,
      smallImage: smallImage,
      smallText: smallText,
    );
    _pendingPresence = packet;
    if (!_isReady || _socket == null) return;

    final now = DateTime.now();
    if (!force &&
        _lastPresenceSentAt != null &&
        now.difference(_lastPresenceSentAt!) < const Duration(seconds: 4)) {
      return;
    }
    _lastPresenceSentAt = now;
    _sendRaw(packet);
  }

  void _sendRaw(Map<String, dynamic> payload) {
    final ws = _socket;
    if (ws == null || ws.readyState != WebSocket.open) return;
    try {
      ws.add(jsonEncode(payload));
    } catch (_) {}
  }

  void _scheduleReconnect(String reason) {
    _cleanupSocketOnly();
    if (_manualClose || _token.isEmpty) return;
    _reconnectAttempt++;
    final backoffSec = (_reconnectAttempt * 5).clamp(5, 45);
    _emit(DiscordRpcStatus.error, error: reason);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: backoffSec), () {
      if (!_manualClose) {
        unawaited(_openSocket());
      }
    });
  }

  void _cleanupSocketOnly() {
    _isReady = false;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _sub?.cancel();
    _sub = null;
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  Future<void> disconnect() async {
    _manualClose = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_isReady && _socket != null) {
      _sendRaw(
        DiscordPresencePayload.buildListeningPacket(
          track: null,
          isPlaying: false,
          position: Duration.zero,
          duration: Duration.zero,
          showTimestamps: false,
          showWhenPaused: false,
        ),
      );
    }
    _cleanupSocketOnly();
    _pendingPresence = null;
    _token = '';
    _useOAuthBearer = false;
    _applicationId = '';
    _tokenProvider = null;
    _onRefreshToken = null;
    _oauthRefreshAttempts = 0;
    _emit(DiscordRpcStatus.disconnected);
  }
}
