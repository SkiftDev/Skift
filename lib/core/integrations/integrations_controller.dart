import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/skift_audio_controller.dart';
import '../models/media_track.dart';
import '../models/music_style.dart';
import 'discord_oauth_service.dart';
import 'discord_rpc_service.dart';
import 'discord_app_presence.dart';
import 'discord_web_auth_service.dart';
import 'home_widget_bridge.dart';
import 'scrobbler_service.dart';

const String _kLastFmEnabledKey = 'skift_lastfm_enabled_v1';
const String _kLastFmUsernameKey = 'skift_lastfm_username_v1';
const String _kLastFmCountKey = 'skift_lastfm_scrobble_count_v1';
const String _kListenBrainzEnabledKey = 'skift_lb_enabled_v1';
const String _kListenBrainzUsernameKey = 'skift_lb_username_v1';
const String _kListenBrainzCountKey = 'skift_lb_scrobble_count_v1';
const String _kPendingScrobblesKey = 'skift_pending_scrobbles_v1';
const String _kDiscordAppKey = 'skift_discord_app_v1';
const String _kDiscordEnabledKey = 'skift_discord_rpc_enabled_v1';
const String _kDiscordShowTimestampsKey = 'skift_discord_rpc_timestamps_v1';
const String _kDiscordShowWhenPausedKey = 'skift_discord_rpc_paused_v1';
const String _kDiscordUsernameKey = 'skift_discord_username_v1';
const String _kDiscordPresetKey = 'skift_discord_rpc_preset_v1';
const String _kDiscordCustomNameKey = 'skift_discord_rpc_custom_name_v1';
const String _kDiscordCustomIconKey = 'skift_discord_rpc_custom_icon_v1';

const String _kSecLastFmApiKey = 'skift_sec_lastfm_api_key';
const String _kSecLastFmApiSecret = 'skift_sec_lastfm_api_secret';
const String _kSecLastFmSessionKey = 'skift_sec_lastfm_session_key';
const String _kSecListenBrainzToken = 'skift_sec_lb_token';
const String _kSecDiscordToken = 'skift_sec_discord_token';
const String _kSecDiscordOAuthTokens = 'skift_sec_discord_oauth_tokens';

class IntegrationsState {
  const IntegrationsState({
    this.lastFmConnected = false,
    this.lastFmEnabled = true,
    this.lastFmUsername = '',
    this.lastFmScrobbleCount = 0,
    this.listenBrainzConnected = false,
    this.listenBrainzEnabled = true,
    this.listenBrainzUsername = '',
    this.listenBrainzScrobbleCount = 0,
    this.pendingScrobbleCount = 0,
    this.discordConfigured = false,
    this.discordEnabled = false,
    this.discordShowTimestamps = true,
    this.discordShowWhenPaused = false,
    this.discordStatus = DiscordRpcStatus.disconnected,
    this.discordUsername = '',
    this.discordError = '',
    this.discordPreset = DiscordPresencePreset.skift,
    this.discordCustomName = '',
    this.discordCustomIcon = '',
    this.homeWidgetPinSupported = false,
    this.activeHomeWidgetCount = 0,
    this.lastScrobbledLabel = '',
  });

  final bool lastFmConnected;
  final bool lastFmEnabled;
  final String lastFmUsername;
  final int lastFmScrobbleCount;

  final bool listenBrainzConnected;
  final bool listenBrainzEnabled;
  final String listenBrainzUsername;
  final int listenBrainzScrobbleCount;
  final int pendingScrobbleCount;

  final bool discordConfigured;
  final bool discordEnabled;
  final bool discordShowTimestamps;
  final bool discordShowWhenPaused;
  final DiscordRpcStatus discordStatus;
  final String discordUsername;
  final String discordError;
  final DiscordPresencePreset discordPreset;
  final String discordCustomName;
  final String discordCustomIcon;

  final bool homeWidgetPinSupported;
  final int activeHomeWidgetCount;
  final String lastScrobbledLabel;

  bool get isLastFmActive => lastFmConnected && lastFmEnabled;
  bool get isListenBrainzActive => listenBrainzConnected && listenBrainzEnabled;

  String get effectiveDiscordPresenceName {
    if (discordPreset == DiscordPresencePreset.custom) {
      final custom = discordCustomName.trim();
      return custom.isNotEmpty
          ? custom
          : DiscordPresencePayload.defaultApplicationName;
    }
    return discordPreset.presenceName;
  }

  String get effectiveDiscordSmallIconSource {
    if (discordPreset == DiscordPresencePreset.custom) {
      return discordCustomIcon.trim();
    }
    return discordPreset.iconUrl;
  }

  IntegrationsState copyWith({
    bool? lastFmConnected,
    bool? lastFmEnabled,
    String? lastFmUsername,
    int? lastFmScrobbleCount,
    bool? listenBrainzConnected,
    bool? listenBrainzEnabled,
    String? listenBrainzUsername,
    int? listenBrainzScrobbleCount,
    int? pendingScrobbleCount,
    bool? discordConfigured,
    bool? discordEnabled,
    bool? discordShowTimestamps,
    bool? discordShowWhenPaused,
    DiscordRpcStatus? discordStatus,
    String? discordUsername,
    String? discordError,
    DiscordPresencePreset? discordPreset,
    String? discordCustomName,
    String? discordCustomIcon,
    bool? homeWidgetPinSupported,
    int? activeHomeWidgetCount,
    String? lastScrobbledLabel,
  }) {
    return IntegrationsState(
      lastFmConnected: lastFmConnected ?? this.lastFmConnected,
      lastFmEnabled: lastFmEnabled ?? this.lastFmEnabled,
      lastFmUsername: lastFmUsername ?? this.lastFmUsername,
      lastFmScrobbleCount: lastFmScrobbleCount ?? this.lastFmScrobbleCount,
      listenBrainzConnected:
          listenBrainzConnected ?? this.listenBrainzConnected,
      listenBrainzEnabled: listenBrainzEnabled ?? this.listenBrainzEnabled,
      listenBrainzUsername: listenBrainzUsername ?? this.listenBrainzUsername,
      listenBrainzScrobbleCount:
          listenBrainzScrobbleCount ?? this.listenBrainzScrobbleCount,
      pendingScrobbleCount: pendingScrobbleCount ?? this.pendingScrobbleCount,
      discordConfigured: discordConfigured ?? this.discordConfigured,
      discordEnabled: discordEnabled ?? this.discordEnabled,
      discordShowTimestamps:
          discordShowTimestamps ?? this.discordShowTimestamps,
      discordShowWhenPaused:
          discordShowWhenPaused ?? this.discordShowWhenPaused,
      discordStatus: discordStatus ?? this.discordStatus,
      discordUsername: discordUsername ?? this.discordUsername,
      discordError: discordError ?? this.discordError,
      discordPreset: discordPreset ?? this.discordPreset,
      discordCustomName: discordCustomName ?? this.discordCustomName,
      discordCustomIcon: discordCustomIcon ?? this.discordCustomIcon,
      homeWidgetPinSupported:
          homeWidgetPinSupported ?? this.homeWidgetPinSupported,
      activeHomeWidgetCount:
          activeHomeWidgetCount ?? this.activeHomeWidgetCount,
      lastScrobbledLabel: lastScrobbledLabel ?? this.lastScrobbledLabel,
    );
  }
}

/// Manages Last.fm, ListenBrainz, Discord Rich Presence, and Android Home-Screen
/// Widget synchronization across the playback lifecycle.
class IntegrationsController extends StateNotifier<IntegrationsState> {
  IntegrationsController({
    ScrobblerService? scrobbler,
    HomeWidgetBridge? homeWidget,
    FlutterSecureStorage? secureStorage,
    DiscordOAuthService? discordOAuth,
  })  : _scrobbler = scrobbler ?? ScrobblerService(),
        _homeWidget = homeWidget ?? HomeWidgetBridge(),
        _secure = secureStorage ?? const FlutterSecureStorage(),
        _discordOAuth = discordOAuth ?? DiscordOAuthService(),
        super(const IntegrationsState()) {
    _appPresence = DiscordAppPresence((status, error) {
      if (!mounted) return;
      state = state.copyWith(discordStatus: status, discordError: error);
    });
    _discord = DiscordRpcService(
      onStatusChanged: (status, {username, error}) {
        if (!mounted) return;
        state = state.copyWith(
          discordStatus: status,
          discordUsername: username ?? state.discordUsername,
          discordError: error ?? (status == DiscordRpcStatus.connected ? '' : state.discordError),
        );
      },
    );
    unawaited(_hydrate());
  }

  final ScrobblerService _scrobbler;
  final HomeWidgetBridge _homeWidget;
  final DiscordOAuthService _discordOAuth;
  late final DiscordAppPresence _appPresence;
  bool _useDiscordApp = false;
  final FlutterSecureStorage _secure;
  late final DiscordRpcService _discord;

  bool get supportsDiscordOAuth => !kIsWeb;
  bool get usesDiscordOAuth => _discordOAuthTokens != null;
  bool get supportsDiscordApp =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get usesDiscordApp => _useDiscordApp;

  String _lastFmApiKey = '';
  String _lastFmApiSecret = '';
  String _lastFmSessionKey = '';
  String _listenBrainzToken = '';
  String _discordToken = '';
  DiscordOAuthTokens? _discordOAuthTokens;
  Future<DiscordOAuthRefreshOutcome>? _inFlightDiscordRefresh;
  String _lastDiscordArtworkUrl = '';
  String? _lastDiscordLargeImage;

  final List<PendingScrobble> _pendingQueue = <PendingScrobble>[];
  bool _isFlushingQueue = false;

  // Active track scrobble session tracker
  String _trackedPlayTrackId = '';
  int _trackedPlayStartedAtSec = 0;
  int _trackedPlayedSec = 0;
  bool _trackedAlreadyScrobbled = false;

  // Last pushed widget fingerprint so identical frames don't spam MethodChannel
  String _lastWidgetSignature = '';
  PlaybackState? _latestPlayback;

  HomeWidgetBridge get homeWidget => _homeWidget;

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _lastFmApiKey = (await _safeSecureRead(_kSecLastFmApiKey)) ?? '';
      _lastFmApiSecret = (await _safeSecureRead(_kSecLastFmApiSecret)) ?? '';
      _lastFmSessionKey = (await _safeSecureRead(_kSecLastFmSessionKey)) ?? '';
      _listenBrainzToken = (await _safeSecureRead(_kSecListenBrainzToken)) ?? '';
      _discordOAuthTokens = DiscordOAuthTokens.tryFromJsonString(
        await _safeSecureRead(_kSecDiscordOAuthTokens),
      );
      _useDiscordApp = _discordOAuthTokens == null &&
          supportsDiscordApp &&
          (prefs.getBool(_kDiscordAppKey) ?? false);
      if (_discordOAuthTokens == null && !_useDiscordApp) {
        _discordToken = (await _safeSecureRead(_kSecDiscordToken)) ?? '';
      }

      final rawQueue = prefs.getString(_kPendingScrobblesKey);
      _pendingQueue.clear();
      if (rawQueue != null && rawQueue.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawQueue);
          if (decoded is List) {
            for (final item in decoded.whereType<Map<dynamic, dynamic>>()) {
              final parsed = PendingScrobble.tryFromJson(
                item.map((k, v) => MapEntry(k.toString(), v)),
              );
              if (parsed != null) _pendingQueue.add(parsed);
            }
          }
        } catch (_) {}
      }

      final pinSupported = await _homeWidget.isPinSupported();
      final widgetCount = await _homeWidget.getActiveWidgetCount();
      if (!mounted) return;

      final lastFmConnected = _lastFmApiKey.isNotEmpty &&
          _lastFmApiSecret.isNotEmpty &&
          _lastFmSessionKey.isNotEmpty;
      final lbConnected = _listenBrainzToken.isNotEmpty;
      final discordConfigured =
          _discordOAuthTokens != null || _useDiscordApp || _discordToken.isNotEmpty;
      final discordEnabled =
          discordConfigured && (prefs.getBool(_kDiscordEnabledKey) ?? false);
      final savedDiscordUsername = prefs.getString(_kDiscordUsernameKey) ?? '';

      state = state.copyWith(
        lastFmConnected: lastFmConnected,
        lastFmEnabled: prefs.getBool(_kLastFmEnabledKey) ?? true,
        lastFmUsername: prefs.getString(_kLastFmUsernameKey) ?? '',
        lastFmScrobbleCount: prefs.getInt(_kLastFmCountKey) ?? 0,
        listenBrainzConnected: lbConnected,
        listenBrainzEnabled: prefs.getBool(_kListenBrainzEnabledKey) ?? true,
        listenBrainzUsername: prefs.getString(_kListenBrainzUsernameKey) ?? '',
        listenBrainzScrobbleCount: prefs.getInt(_kListenBrainzCountKey) ?? 0,
        pendingScrobbleCount: _pendingQueue.length,
        discordConfigured: discordConfigured,
        discordEnabled: discordEnabled,
        discordUsername: savedDiscordUsername,
        discordShowTimestamps:
            prefs.getBool(_kDiscordShowTimestampsKey) ?? true,
        discordShowWhenPaused:
            prefs.getBool(_kDiscordShowWhenPausedKey) ?? false,
        discordPreset: DiscordPresencePreset.fromId(
          prefs.getString(_kDiscordPresetKey),
        ),
        discordCustomName: prefs.getString(_kDiscordCustomNameKey) ?? '',
        discordCustomIcon: prefs.getString(_kDiscordCustomIconKey) ?? '',
        homeWidgetPinSupported: pinSupported,
        activeHomeWidgetCount: widgetCount,
      );

      if (discordEnabled && _discordOAuthTokens != null) {
        unawaited(_connectDiscordOAuthGateway());
      } else if (discordEnabled && _useDiscordApp) {
        unawaited(enableDiscordApp());
      } else if (discordEnabled && _discordToken.isNotEmpty) {
        unawaited(_discord.connect(_discordToken));
      }
      if (_pendingQueue.isNotEmpty &&
          (state.isLastFmActive || state.isListenBrainzActive)) {
        unawaited(flushPendingScrobbles());
      }
    } catch (_) {}
  }

  Future<String?> _safeSecureRead(String key) async {
    try {
      return await _secure.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _safeSecureWrite(String key, String value) async {
    try {
      if (value.isEmpty) {
        await _secure.delete(key: key);
      } else {
        await _secure.write(key: key, value: value);
      }
    } catch (_) {}
  }

  Future<void> _persistQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = _pendingQueue.length > 100
          ? _pendingQueue.sublist(_pendingQueue.length - 100)
          : _pendingQueue;
      await prefs.setString(
        _kPendingScrobblesKey,
        jsonEncode(trimmed.map((e) => e.toJson()).toList(growable: false)),
      );
    } catch (_) {}
  }

  // ---- Last.fm ----

  Future<LastFmAuthResult> connectLastFm({
    required String apiKey,
    required String apiSecret,
    required String username,
    required String password,
  }) async {
    final res = await _scrobbler.authenticateLastFm(
      apiKey: apiKey,
      apiSecret: apiSecret,
      username: username,
      password: password,
    );
    if (!res.ok) return res;

    _lastFmApiKey = apiKey.trim();
    _lastFmApiSecret = apiSecret.trim();
    _lastFmSessionKey = res.sessionKey;
    await _safeSecureWrite(_kSecLastFmApiKey, _lastFmApiKey);
    await _safeSecureWrite(_kSecLastFmApiSecret, _lastFmApiSecret);
    await _safeSecureWrite(_kSecLastFmSessionKey, _lastFmSessionKey);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kLastFmEnabledKey, true);
      await prefs.setString(_kLastFmUsernameKey, res.username);
    } catch (_) {}

    if (mounted) {
      state = state.copyWith(
        lastFmConnected: true,
        lastFmEnabled: true,
        lastFmUsername: res.username,
      );
    }
    return res;
  }

  Future<void> setLastFmEnabled(bool enabled) async {
    state = state.copyWith(lastFmEnabled: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kLastFmEnabledKey, enabled);
    } catch (_) {}
  }

  Future<void> disconnectLastFm() async {
    _lastFmApiKey = '';
    _lastFmApiSecret = '';
    _lastFmSessionKey = '';
    await _safeSecureWrite(_kSecLastFmApiKey, '');
    await _safeSecureWrite(_kSecLastFmApiSecret, '');
    await _safeSecureWrite(_kSecLastFmSessionKey, '');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kLastFmUsernameKey);
    } catch (_) {}
    if (mounted) {
      state = state.copyWith(
        lastFmConnected: false,
        lastFmUsername: '',
      );
    }
  }

  // ---- ListenBrainz ----

  Future<ListenBrainzValidateResult> connectListenBrainz(String token) async {
    final res = await _scrobbler.validateListenBrainzToken(token);
    if (!res.ok) return res;

    _listenBrainzToken = token.trim();
    await _safeSecureWrite(_kSecListenBrainzToken, _listenBrainzToken);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kListenBrainzEnabledKey, true);
      await prefs.setString(_kListenBrainzUsernameKey, res.username);
    } catch (_) {}
    if (mounted) {
      state = state.copyWith(
        listenBrainzConnected: true,
        listenBrainzEnabled: true,
        listenBrainzUsername: res.username,
      );
    }
    return res;
  }

  Future<void> setListenBrainzEnabled(bool enabled) async {
    state = state.copyWith(listenBrainzEnabled: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kListenBrainzEnabledKey, enabled);
    } catch (_) {}
  }

  Future<void> disconnectListenBrainz() async {
    _listenBrainzToken = '';
    await _safeSecureWrite(_kSecListenBrainzToken, '');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kListenBrainzUsernameKey);
    } catch (_) {}
    if (mounted) {
      state = state.copyWith(
        listenBrainzConnected: false,
        listenBrainzUsername: '',
      );
    }
  }

  // ---- Discord Rich Presence ----

  /// Signs in with Discord Social SDK OAuth2 PKCE (`openid sdk.social_layer_presence`)
  /// using the system browser — no `discord_partner_sdk.aar` required.
  Future<bool> signInWithDiscordOAuth() async {
    if (!supportsDiscordOAuth) return false;
    state = state.copyWith(
      discordStatus: DiscordRpcStatus.connecting,
      discordError: '',
    );
    try {
      final result = await _discordOAuth.signIn();
      if (!mounted) return false;

      if (_useDiscordApp) {
        await _appPresence.disconnect();
        _useDiscordApp = false;
      }
      _discordToken = '';
      await _safeSecureWrite(_kSecDiscordToken, '');

      _discordOAuthTokens = result.tokens;
      await _safeSecureWrite(_kSecDiscordOAuthTokens, result.tokens.toJsonString());

      final displayName = result.user?.displayName.trim() ?? '';
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_kDiscordAppKey);
        await prefs.setBool(_kDiscordEnabledKey, true);
        if (displayName.isNotEmpty) {
          await prefs.setString(_kDiscordUsernameKey, displayName);
        }
      } catch (_) {}

      if (!mounted) return false;
      state = state.copyWith(
        discordConfigured: true,
        discordEnabled: true,
        discordUsername: displayName.isNotEmpty ? displayName : state.discordUsername,
        discordError: '',
      );

      await _connectDiscordOAuthGateway();
      _pushDiscordFromLatest(force: true);
      return true;
    } on DiscordOAuthException catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        discordStatus: state.discordConfigured
            ? state.discordStatus
            : DiscordRpcStatus.disconnected,
        discordError: e.isCancelled ? '' : e.message,
      );
      return false;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        discordStatus: DiscordRpcStatus.error,
        discordError: 'Discord sign-in failed: $e',
      );
      return false;
    }
  }

  Future<void> _connectDiscordOAuthGateway() async {
    final current = _discordOAuthTokens;
    if (current == null) return;
    final token = await _ensureFreshDiscordOAuthToken();
    if (!mounted || token == null || token.isEmpty) return;
    await _discord.connect(
      token,
      useOAuthBearer: true,
      applicationId: _discordOAuth.clientId,
      tokenProvider: () async => (await _ensureFreshDiscordOAuthToken()) ?? '',
      onRefreshToken: _refreshDiscordOAuthToken,
    );
  }

  Future<String?> _ensureFreshDiscordOAuthToken() async {
    final current = _discordOAuthTokens;
    if (current == null) return null;
    if (!current.isExpiringSoon()) return current.accessToken;
    final outcome = await _refreshDiscordOAuthToken(current.accessToken);
    if (outcome is DiscordOAuthRefreshed) return outcome.accessToken;
    return current.accessToken;
  }

  Future<DiscordOAuthRefreshOutcome> _refreshDiscordOAuthToken(
    String failedToken,
  ) {
    final current = _discordOAuthTokens;
    if (current != null &&
        current.accessToken.isNotEmpty &&
        current.accessToken != failedToken &&
        !current.isExpiringSoon()) {
      return Future<DiscordOAuthRefreshOutcome>.value(
        DiscordOAuthRefreshed(current.accessToken),
      );
    }
    final existing = _inFlightDiscordRefresh;
    if (existing != null) return existing;

    final future = _performDiscordOAuthRefresh();
    _inFlightDiscordRefresh = future;
    future.whenComplete(() {
      if (identical(_inFlightDiscordRefresh, future)) {
        _inFlightDiscordRefresh = null;
      }
    });
    return future;
  }

  Future<DiscordOAuthRefreshOutcome> _performDiscordOAuthRefresh() async {
    final current = _discordOAuthTokens;
    final refreshToken = current?.refreshToken?.trim() ?? '';
    if (refreshToken.isEmpty) {
      return const DiscordOAuthRevoked();
    }
    try {
      final fresh = await _discordOAuth.refreshAccessToken(refreshToken);
      final merged = DiscordOAuthTokens(
        accessToken: fresh.accessToken,
        refreshToken: fresh.refreshToken ?? refreshToken,
        expiresAtUtc: fresh.expiresAtUtc,
        scope: fresh.scope ?? current?.scope,
        tokenType: fresh.tokenType,
      );
      _discordOAuthTokens = merged;
      await _safeSecureWrite(_kSecDiscordOAuthTokens, merged.toJsonString());
      return DiscordOAuthRefreshed(merged.accessToken);
    } on DiscordOAuthException catch (e) {
      if (e.isInvalidGrant) {
        return const DiscordOAuthRevoked();
      }
      return const DiscordOAuthTransientFailure();
    } catch (_) {
      return const DiscordOAuthTransientFailure();
    }
  }

  Future<void> enableDiscordApp() async {
    if (!supportsDiscordApp || !await _appPresence.prepare() || !mounted) return;
    _useDiscordApp = true;
    state = state.copyWith(
      discordConfigured: true,
      discordEnabled: true,
      discordUsername: '',
      discordError: '',
    );
    _pushDiscordFromLatest(force: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kDiscordAppKey, true);
      await prefs.setBool(_kDiscordEnabledKey, true);
    } catch (_) {}
  }

  Future<void> connectDiscord(String token) async {
    final trimmed =
        DiscordWebAuthService.sanitizeCapturedToken(token) ?? token.trim();
    if (trimmed.isEmpty) return;
    _discordOAuthTokens = null;
    await _safeSecureWrite(_kSecDiscordOAuthTokens, '');
    _discordToken = trimmed;
    await _safeSecureWrite(_kSecDiscordToken, trimmed);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kDiscordAppKey);
      await prefs.setBool(_kDiscordEnabledKey, true);
    } catch (_) {}
    state = state.copyWith(
      discordConfigured: true,
      discordEnabled: true,
      discordError: '',
    );
    await _discord.connect(trimmed);
    _pushDiscordFromLatest(force: true);
  }

  Future<void> setDiscordEnabled(bool enabled) async {
    if (_useDiscordApp && enabled) {
      await enableDiscordApp();
      return;
    }
    state = state.copyWith(discordEnabled: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kDiscordEnabledKey, enabled);
    } catch (_) {}
    if (_useDiscordApp) {
      await _appPresence.disconnect();
    } else if (enabled && _discordOAuthTokens != null) {
      await _connectDiscordOAuthGateway();
      _pushDiscordFromLatest(force: true);
    } else if (enabled && _discordToken.isNotEmpty) {
      await _discord.connect(_discordToken);
      _pushDiscordFromLatest(force: true);
    } else {
      await _discord.disconnect();
    }
  }

  Future<void> setDiscordShowTimestamps(bool enabled) async {
    state = state.copyWith(discordShowTimestamps: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kDiscordShowTimestampsKey, enabled);
    } catch (_) {}
    _pushDiscordFromLatest(force: true);
  }

  Future<void> setDiscordShowWhenPaused(bool enabled) async {
    state = state.copyWith(discordShowWhenPaused: enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kDiscordShowWhenPausedKey, enabled);
    } catch (_) {}
    _pushDiscordFromLatest(force: true);
  }

  Future<void> setDiscordPreset(DiscordPresencePreset preset) async {
    state = state.copyWith(discordPreset: preset);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kDiscordPresetKey, preset.id);
    } catch (_) {}
    _pushDiscordFromLatest(force: true);
  }

  Future<void> setDiscordCustomPresence({
    String? name,
    String? icon,
  }) async {
    final nextName = name != null ? name.trim() : state.discordCustomName;
    final nextIcon = icon != null ? icon.trim() : state.discordCustomIcon;
    state = state.copyWith(
      discordPreset: DiscordPresencePreset.custom,
      discordCustomName: nextName,
      discordCustomIcon: nextIcon,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kDiscordPresetKey, DiscordPresencePreset.custom.id);
      await prefs.setString(_kDiscordCustomNameKey, nextName);
      await prefs.setString(_kDiscordCustomIconKey, nextIcon);
    } catch (_) {}
    _pushDiscordFromLatest(force: true);
  }

  Future<void> disconnectDiscord() async {
    _discordToken = '';
    _discordOAuthTokens = null;
    _lastDiscordArtworkUrl = '';
    _lastDiscordLargeImage = null;
    await _safeSecureWrite(_kSecDiscordToken, '');
    await _safeSecureWrite(_kSecDiscordOAuthTokens, '');
    if (_useDiscordApp) {
      await _appPresence.disconnect();
      _useDiscordApp = false;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kDiscordAppKey);
      await prefs.remove(_kDiscordUsernameKey);
      await prefs.setBool(_kDiscordEnabledKey, false);
    } catch (_) {}
    await _discord.disconnect();
    if (mounted) {
      state = state.copyWith(
        discordConfigured: false,
        discordEnabled: false,
        discordUsername: '',
        discordError: '',
      );
    }
  }

  // ---- Home-Screen Widget ----

  Future<bool> requestPinHomeWidget() async {
    final ok = await _homeWidget.requestPinWidget();
    await refreshWidgetStatus();
    return ok;
  }

  Future<void> refreshWidgetStatus() async {
    final pinSupported = await _homeWidget.isPinSupported();
    final count = await _homeWidget.getActiveWidgetCount();
    if (!mounted) return;
    state = state.copyWith(
      homeWidgetPinSupported: pinSupported,
      activeHomeWidgetCount: count,
    );
  }

  // ---- Playback Lifecycle Hooks ----

  void onTrackStarted(MediaTrack track) {
    if (track.isLive) {
      _trackedPlayTrackId = '';
      _trackedPlayedSec = 0;
      _trackedAlreadyScrobbled = true;
      return;
    }

    _trackedPlayTrackId = track.id;
    _trackedPlayStartedAtSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    _trackedPlayedSec = 0;
    _trackedAlreadyScrobbled = false;

    if (state.isLastFmActive) {
      unawaited(
        _scrobbler.updateLastFmNowPlaying(
          apiKey: _lastFmApiKey,
          apiSecret: _lastFmApiSecret,
          sessionKey: _lastFmSessionKey,
          artist: track.artist,
          track: track.title,
          album: track.album,
          durationSec: track.durationSec,
        ),
      );
    }
    if (state.isListenBrainzActive) {
      unawaited(
        _scrobbler.updateListenBrainzNowPlaying(
          userToken: _listenBrainzToken,
          artist: track.artist,
          track: track.title,
          album: track.album,
          durationSec: track.durationSec,
        ),
      );
    }
    if (_pendingQueue.isNotEmpty) {
      unawaited(flushPendingScrobbles());
    }
  }

  void onListeningSecondsElapsed(
    MediaTrack track,
    int deltaSec, {
    required int liveDurationSec,
  }) {
    if (track.isLive || deltaSec <= 0) return;
    if (!state.isLastFmActive && !state.isListenBrainzActive) return;

    if (_trackedPlayTrackId != track.id) {
      _trackedPlayTrackId = track.id;
      _trackedPlayStartedAtSec =
          DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      _trackedPlayedSec = 0;
      _trackedAlreadyScrobbled = false;
    }
    if (_trackedAlreadyScrobbled) return;

    _trackedPlayedSec += deltaSec;
    final durSec = liveDurationSec > 0 ? liveDurationSec : track.durationSec;
    if (!ScrobbleThreshold.isEligible(
      durationSec: durSec,
      playedSec: _trackedPlayedSec,
    )) {
      return;
    }

    _trackedAlreadyScrobbled = true;
    final item = PendingScrobble(
      artist: track.artist.trim().isNotEmpty ? track.artist.trim() : 'Unknown Artist',
      track: track.title.trim().isNotEmpty ? track.title.trim() : 'Unknown Track',
      album: track.album.trim(),
      durationSec: durSec,
      timestampSec: _trackedPlayStartedAtSec > 0
          ? _trackedPlayStartedAtSec
          : DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000,
      targetLastFm: state.isLastFmActive,
      targetListenBrainz: state.isListenBrainzActive,
    );
    unawaited(_deliverOrQueueScrobble(item));
  }

  Future<void> _deliverOrQueueScrobble(PendingScrobble item) async {
    var needLastFm = item.targetLastFm && state.isLastFmActive;
    var needLb = item.targetListenBrainz && state.isListenBrainzActive;
    var anySuccess = false;

    if (needLastFm) {
      final ok = await _scrobbler.submitLastFmScrobble(
        apiKey: _lastFmApiKey,
        apiSecret: _lastFmApiSecret,
        sessionKey: _lastFmSessionKey,
        scrobble: item,
      );
      if (ok) {
        needLastFm = false;
        anySuccess = true;
        final nextCount = state.lastFmScrobbleCount + 1;
        if (mounted) state = state.copyWith(lastFmScrobbleCount: nextCount);
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt(_kLastFmCountKey, nextCount);
        } catch (_) {}
      }
    }

    if (needLb) {
      final ok = await _scrobbler.submitListenBrainzScrobble(
        userToken: _listenBrainzToken,
        scrobble: item,
      );
      if (ok) {
        needLb = false;
        anySuccess = true;
        final nextCount = state.listenBrainzScrobbleCount + 1;
        if (mounted) {
          state = state.copyWith(listenBrainzScrobbleCount: nextCount);
        }
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt(_kListenBrainzCountKey, nextCount);
        } catch (_) {}
      }
    }

    if (anySuccess && mounted) {
      state = state.copyWith(
        lastScrobbledLabel: '${item.artist} – ${item.track}',
      );
    }

    if (needLastFm || needLb) {
      _pendingQueue.add(
        item.copyWith(
          targetLastFm: needLastFm,
          targetListenBrainz: needLb,
        ),
      );
      if (_pendingQueue.length > 100) {
        _pendingQueue.removeRange(0, _pendingQueue.length - 100);
      }
      if (mounted) {
        state = state.copyWith(pendingScrobbleCount: _pendingQueue.length);
      }
      await _persistQueue();
    }
  }

  Future<int> flushPendingScrobbles() async {
    if (_isFlushingQueue || _pendingQueue.isEmpty) return 0;
    _isFlushingQueue = true;
    var flushed = 0;
    try {
      final remaining = <PendingScrobble>[];
      for (final item in List<PendingScrobble>.of(_pendingQueue)) {
        var needLastFm = item.targetLastFm && state.isLastFmActive;
        var needLb = item.targetListenBrainz && state.isListenBrainzActive;
        if (needLastFm) {
          final ok = await _scrobbler.submitLastFmScrobble(
            apiKey: _lastFmApiKey,
            apiSecret: _lastFmApiSecret,
            sessionKey: _lastFmSessionKey,
            scrobble: item,
          );
          if (ok) {
            needLastFm = false;
            flushed++;
            final nextCount = state.lastFmScrobbleCount + 1;
            if (mounted) state = state.copyWith(lastFmScrobbleCount: nextCount);
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setInt(_kLastFmCountKey, nextCount);
            } catch (_) {}
          }
        }
        if (needLb) {
          final ok = await _scrobbler.submitListenBrainzScrobble(
            userToken: _listenBrainzToken,
            scrobble: item,
          );
          if (ok) {
            needLb = false;
            flushed++;
            final nextCount = state.listenBrainzScrobbleCount + 1;
            if (mounted) {
              state = state.copyWith(listenBrainzScrobbleCount: nextCount);
            }
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setInt(_kListenBrainzCountKey, nextCount);
            } catch (_) {}
          }
        }
        if (needLastFm || needLb) {
          remaining.add(
            item.copyWith(
              targetLastFm: needLastFm,
              targetListenBrainz: needLb,
            ),
          );
        }
      }
      _pendingQueue
        ..clear()
        ..addAll(remaining);
      if (mounted) {
        state = state.copyWith(pendingScrobbleCount: _pendingQueue.length);
      }
      await _persistQueue();
    } finally {
      _isFlushingQueue = false;
    }
    return flushed;
  }

  MusicStyle _widgetStyle = const MusicStyle();

  void updateWidgetStyle(MusicStyle next) {
    if (_widgetStyle.labelSignature == next.labelSignature) return;
    _widgetStyle = next;
    final playback = _latestPlayback;
    if (playback != null) onPlaybackStateChanged(playback);
  }

  /// Syncs Android Home-Screen Widget + Discord Rich Presence whenever playback
  /// track or play/pause status changes.
  void onPlaybackStateChanged(PlaybackState playback) {
    final prev = _latestPlayback;
    _latestPlayback = playback;

    final track = playback.currentTrack;
    final title = _widgetStyle.title(track?.title.trim() ?? '');
    final artist = _widgetStyle.artist(track?.artist.trim() ?? '');
    final artworkUrl = track?.artworkUrl.trim() ?? '';
    final localArtworkPath = track?.localCoverPath.trim() ?? '';
    final sourceLabel = playback.activeStream?.compactBadge ??
        (track?.isLocal == true ? 'LOCAL' : (track?.isLive == true ? 'LIVE' : ''));

    final sig = '$title|$artist|$artworkUrl|$localArtworkPath|${playback.isPlaying}|$sourceLabel';
    if (sig != _lastWidgetSignature) {
      _lastWidgetSignature = sig;
      unawaited(
        _homeWidget.updateWidget(
          title: title,
          artist: artist,
          artworkUrl: artworkUrl,
          localArtworkPath: localArtworkPath,
          isPlaying: playback.isPlaying,
          sourceLabel: sourceLabel,
        ),
      );
    }

    final trackOrPlayChanged = prev?.currentTrack?.id != track?.id ||
        prev?.isPlaying != playback.isPlaying ||
        (prev != null &&
            (prev.position - playback.position).inSeconds.abs() >= 8);
    if (trackOrPlayChanged) {
      _pushDiscordFromLatest(force: prev?.currentTrack?.id != track?.id);
    }
  }

  final Map<String, String> _discordSmallAssetCache = <String, String>{};
  final Set<String> _discordSmallAssetPending = <String>{};

  String? _resolveSmallImageSync(String source) {
    final clean = source.trim();
    if (clean.isEmpty) return null;
    if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
      return clean;
    }
    final cached = _discordSmallAssetCache[clean];
    if (cached != null) return cached;
    if (_discordOAuthTokens != null && _discordSmallAssetPending.add(clean)) {
      unawaited(_resolveDiscordSmallIconAndPush(clean));
    }
    return null;
  }

  void _pushDiscordFromLatest({bool force = false}) {
    if (!state.discordEnabled) return;
    final playback = _latestPlayback;
    final presenceName = state.effectiveDiscordPresenceName;
    final smallImage = _resolveSmallImageSync(
      state.effectiveDiscordSmallIconSource,
    );
    if (_useDiscordApp) {
      final packet = DiscordPresencePayload.buildListeningPacket(
        track: playback?.currentTrack,
        isPlaying: playback?.isPlaying ?? false,
        position: playback?.position ?? Duration.zero,
        duration: playback?.duration ?? Duration.zero,
        showTimestamps: state.discordShowTimestamps,
        showWhenPaused: state.discordShowWhenPaused,
        applicationName: presenceName,
        smallImage: smallImage,
        smallText: presenceName,
      );
      unawaited(_appPresence.update(packet));
      return;
    }

    final artworkUrl = playback?.currentTrack?.artworkUrl.trim() ?? '';
    String? largeImage;
    if (_discordOAuthTokens != null && artworkUrl.isNotEmpty) {
      if (artworkUrl == _lastDiscordArtworkUrl) {
        largeImage = _lastDiscordLargeImage;
      } else {
        _lastDiscordArtworkUrl = artworkUrl;
        _lastDiscordLargeImage = null;
        unawaited(_resolveDiscordArtworkAndPush(artworkUrl));
      }
    }

    _discord.updatePresence(
      track: playback?.currentTrack,
      isPlaying: playback?.isPlaying ?? false,
      position: playback?.position ?? Duration.zero,
      duration: playback?.duration ?? Duration.zero,
      showTimestamps: state.discordShowTimestamps,
      showWhenPaused: state.discordShowWhenPaused,
      applicationName: presenceName,
      largeImage: largeImage,
      smallImage: smallImage,
      smallText: presenceName,
      force: force,
    );
  }

  Future<void> _resolveDiscordSmallIconAndPush(String imageUrl) async {
    try {
      final token = await _ensureFreshDiscordOAuthToken();
      if (!mounted || token == null || token.isEmpty) return;
      final asset = await _discordOAuth.resolveExternalAsset(
        accessToken: token,
        imageUrl: imageUrl,
      );
      if (!mounted || asset == null || asset.isEmpty) return;
      _discordSmallAssetCache[imageUrl] = asset;
      if (state.discordEnabled &&
          state.effectiveDiscordSmallIconSource == imageUrl) {
        _pushDiscordFromLatest(force: true);
      }
    } finally {
      _discordSmallAssetPending.remove(imageUrl);
    }
  }

  Future<void> _resolveDiscordArtworkAndPush(String artworkUrl) async {
    final token = await _ensureFreshDiscordOAuthToken();
    if (!mounted || token == null || token.isEmpty) return;
    final asset = await _discordOAuth.resolveExternalAsset(
      accessToken: token,
      imageUrl: artworkUrl,
    );
    if (!mounted || asset == null || artworkUrl != _lastDiscordArtworkUrl) return;
    _lastDiscordLargeImage = asset;
    if (state.discordEnabled && !_useDiscordApp) {
      final playback = _latestPlayback;
      final presenceName = state.effectiveDiscordPresenceName;
      final smallImage = _resolveSmallImageSync(
        state.effectiveDiscordSmallIconSource,
      );
      _discord.updatePresence(
        track: playback?.currentTrack,
        isPlaying: playback?.isPlaying ?? false,
        position: playback?.position ?? Duration.zero,
        duration: playback?.duration ?? Duration.zero,
        showTimestamps: state.discordShowTimestamps,
        showWhenPaused: state.discordShowWhenPaused,
        applicationName: presenceName,
        largeImage: asset,
        smallImage: smallImage,
        smallText: presenceName,
        force: true,
      );
    }
  }

  @override
  void dispose() {
    _homeWidget.detach();
    if (_useDiscordApp) unawaited(_appPresence.disconnect());
    unawaited(_discord.disconnect());
    super.dispose();
  }
}
