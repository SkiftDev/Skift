import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../auth/auth_crypto.dart';
import '../auth/social_oauth_service.dart' show OAuthBrowserLauncher;

/// Discord application & Social SDK OAuth2 PKCE configuration.
///
/// Uses a public OAuth2 client with S256 PKCE (`openid sdk.social_layer_presence`)
/// so Skift never embeds a client secret and never requires `discord_partner_sdk.aar`.
class DiscordOAuthConfig {
  const DiscordOAuthConfig._();

  static const String _defaultApplicationId = '1587715210075045891';
  static const String _envApplicationId = String.fromEnvironment(
    'LARRBI_DISCORD_CLIENT_ID',
    defaultValue: '',
  );
  static const String _envRedirectScheme = String.fromEnvironment(
    'LARRBI_OAUTH_REDIRECT_SCHEME',
    defaultValue: 'skift',
  );
  static const int _envLoopbackPort = int.fromEnvironment(
    'LARRBI_OAUTH_LOOPBACK_PORT',
    defaultValue: 43823,
  );

  static const String authorizeUrl = 'https://discord.com/oauth2/authorize';
  static const String tokenUrl = 'https://discord.com/api/v10/oauth2/token';
  static const String userInfoUrl = 'https://discord.com/api/v10/users/@me';
  static const String scopes = 'openid sdk.social_layer_presence';
  static const String userAgent = 'Discord-Android/314013;RNA';

  static String get applicationId {
    final env = _envApplicationId.trim();
    return env.isNotEmpty ? env : _defaultApplicationId;
  }

  static String get redirectScheme {
    final env = _envRedirectScheme.trim();
    return env.isNotEmpty ? env : 'skift';
  }

  static int get desktopLoopbackPort =>
      _envLoopbackPort > 1024 ? _envLoopbackPort : 43823;

  static ({String redirectUri, String callbackUrlScheme}) redirectTarget({
    TargetPlatform? overridePlatform,
  }) {
    final platform = overridePlatform ?? defaultTargetPlatform;
    switch (platform) {
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        final base = 'http://127.0.0.1:$desktopLoopbackPort';
        return (redirectUri: '$base/auth/discord', callbackUrlScheme: base);
      case TargetPlatform.android:
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.fuchsia:
        final scheme = redirectScheme;
        return (
          redirectUri: '$scheme://auth/discord',
          callbackUrlScheme: scheme,
        );
    }
  }
}

/// Encrypted-storage token bundle returned by Discord OAuth2 PKCE.
class DiscordOAuthTokens {
  const DiscordOAuthTokens({
    required this.accessToken,
    this.refreshToken,
    this.expiresAtUtc,
    this.scope,
    this.tokenType = 'Bearer',
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAtUtc;
  final String? scope;
  final String tokenType;

  /// Refreshes 5 minutes before actual expiry so Gateway/REST calls don't race.
  bool isExpiringSoon({
    DateTime? nowUtc,
    Duration leeway = const Duration(minutes: 5),
  }) {
    final exp = expiresAtUtc;
    if (exp == null) return false;
    final now = (nowUtc ?? DateTime.now().toUtc());
    return !now.isBefore(exp.subtract(leeway));
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresAtUtc': expiresAtUtc?.toUtc().toIso8601String(),
        'scope': scope,
        'tokenType': tokenType,
      };

  String toJsonString() => jsonEncode(toJson());

  static DiscordOAuthTokens? tryFromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final access = (decoded['accessToken'] ?? '').toString().trim();
      if (access.isEmpty) return null;
      final refreshRaw = (decoded['refreshToken'] ?? '').toString().trim();
      final expRaw = (decoded['expiresAtUtc'] ?? '').toString().trim();
      final scopeRaw = (decoded['scope'] ?? '').toString().trim();
      final typeRaw = (decoded['tokenType'] ?? 'Bearer').toString().trim();
      return DiscordOAuthTokens(
        accessToken: access,
        refreshToken: refreshRaw.isNotEmpty ? refreshRaw : null,
        expiresAtUtc: expRaw.isNotEmpty ? DateTime.tryParse(expRaw)?.toUtc() : null,
        scope: scopeRaw.isNotEmpty ? scopeRaw : null,
        tokenType: typeRaw.isNotEmpty ? typeRaw : 'Bearer',
      );
    } catch (_) {
      return null;
    }
  }
}

class DiscordUserInfo {
  const DiscordUserInfo({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
  });

  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;
}

class DiscordOAuthException implements Exception {
  const DiscordOAuthException(
    this.message, {
    this.isInvalidGrant = false,
    this.isCancelled = false,
  });

  final String message;
  final bool isInvalidGrant;
  final bool isCancelled;

  @override
  String toString() => message;
}

/// Pure-Dart Discord Social SDK OAuth2 PKCE client.
class DiscordOAuthService {
  DiscordOAuthService({
    String? clientId,
    String? redirectUri,
    String? callbackUrlScheme,
    String? authorizeUrl,
    String? tokenUrl,
    String? userInfoUrl,
    Dio? dio,
    OAuthBrowserLauncher? launcher,
  })  : clientId = clientId ?? DiscordOAuthConfig.applicationId,
        redirectUri = redirectUri ?? DiscordOAuthConfig.redirectTarget().redirectUri,
        callbackUrlScheme = callbackUrlScheme ??
            DiscordOAuthConfig.redirectTarget().callbackUrlScheme,
        authorizeUrl = authorizeUrl ?? DiscordOAuthConfig.authorizeUrl,
        tokenUrl = tokenUrl ?? DiscordOAuthConfig.tokenUrl,
        userInfoUrl = userInfoUrl ?? DiscordOAuthConfig.userInfoUrl,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
                headers: const <String, dynamic>{
                  'Accept': 'application/json',
                  'User-Agent': DiscordOAuthConfig.userAgent,
                },
                validateStatus: (_) => true,
              ),
            ),
        _launcher = launcher ?? _defaultLauncher;

  final String clientId;
  final String redirectUri;
  final String callbackUrlScheme;
  final String authorizeUrl;
  final String tokenUrl;
  final String userInfoUrl;
  final Dio _dio;
  final OAuthBrowserLauncher _launcher;

  final Map<String, String> _externalAssetCache = <String, String>{};
  static const int _maxAssetCacheEntries = 64;
  static const int _maxAssetImageLength = 313;

  static Future<String> _defaultLauncher({
    required String url,
    required String callbackUrlScheme,
  }) {
    return FlutterWebAuth2.authenticate(
      url: url,
      callbackUrlScheme: callbackUrlScheme,
      options: const FlutterWebAuth2Options(
        preferEphemeral: false,
        useWebview: false,
      ),
    );
  }

  /// Builds the Discord OAuth2 S256 PKCE authorization URI.
  Uri buildAuthorizeUri({
    required String codeChallenge,
    required String state,
  }) {
    return Uri.parse(authorizeUrl).replace(
      queryParameters: <String, String>{
        'client_id': clientId,
        'response_type': 'code',
        'redirect_uri': redirectUri,
        'scope': DiscordOAuthConfig.scopes,
        'state': state,
        'code_challenge_method': 'S256',
        'code_challenge': codeChallenge,
        'prompt': 'consent',
      },
    );
  }

  /// Runs the full interactive system-browser OAuth2 PKCE login flow.
  Future<({DiscordOAuthTokens tokens, DiscordUserInfo? user})> signIn() async {
    final pkce = AuthCrypto.generatePkcePair();
    final state = AuthCrypto.randomBase64Url(24);
    final authUri = buildAuthorizeUri(
      codeChallenge: pkce.challenge,
      state: state,
    );

    final String callbackRaw;
    try {
      callbackRaw = await _launcher(
        url: authUri.toString(),
        callbackUrlScheme: callbackUrlScheme,
      );
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final msg = (e.message ?? '').toLowerCase();
      if (code.contains('cancel') || msg.contains('cancel')) {
        throw const DiscordOAuthException(
          'Discord sign-in was cancelled.',
          isCancelled: true,
        );
      }
      throw DiscordOAuthException(
        e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : 'Unable to open browser for Discord sign-in.',
      );
    }

    final callbackUri = Uri.tryParse(callbackRaw);
    if (callbackUri == null) {
      throw const DiscordOAuthException(
        'Discord returned an invalid callback URL.',
      );
    }

    final params = callbackUri.queryParameters;
    final returnedState = (params['state'] ?? '').trim();
    if (!_constantTimeEquals(state, returnedState)) {
      throw const DiscordOAuthException(
        'Discord sign-in state mismatch. Please try again.',
      );
    }

    final error = (params['error'] ?? '').trim();
    if (error.isNotEmpty) {
      final desc = (params['error_description'] ?? '').trim();
      if (error == 'access_denied') {
        throw const DiscordOAuthException(
          'Discord authorization was declined.',
          isCancelled: true,
        );
      }
      throw DiscordOAuthException(
        desc.isNotEmpty ? 'Discord sign-in failed: $desc' : 'Discord sign-in failed ($error).',
      );
    }

    final code = (params['code'] ?? '').trim();
    if (code.isEmpty) {
      throw const DiscordOAuthException(
        'Discord did not return an authorization code.',
      );
    }

    final tokens = await exchangeCode(
      code: code,
      codeVerifier: pkce.verifier,
    );

    DiscordUserInfo? user;
    try {
      user = await fetchUserInfo(tokens.accessToken);
    } catch (_) {
      // Gateway READY also supplies the user name; don't block login if /users/@me hiccups.
    }

    return (tokens: tokens, user: user);
  }

  /// Exchanges a one-time OAuth2 authorization code + PKCE verifier for tokens.
  Future<DiscordOAuthTokens> exchangeCode({
    required String code,
    required String codeVerifier,
  }) {
    return _postTokenForm(<String, String>{
      'client_id': clientId,
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'code_verifier': codeVerifier,
    });
  }

  /// Exchanges a rotating refresh token for a fresh access/refresh token pair.
  Future<DiscordOAuthTokens> refreshAccessToken(String refreshToken) {
    return _postTokenForm(<String, String>{
      'client_id': clientId,
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
    });
  }

  Future<DiscordOAuthTokens> _postTokenForm(Map<String, String> form) async {
    final Response<dynamic> res;
    try {
      res = await _dio.post<dynamic>(
        tokenUrl,
        data: form,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: const <String, dynamic>{
            'Accept': 'application/json',
            'User-Agent': DiscordOAuthConfig.userAgent,
          },
        ),
      );
    } on DioException catch (e) {
      throw DiscordOAuthException(
        'Unable to reach Discord OAuth (${e.message ?? e.type.name}).',
      );
    }

    final status = res.statusCode ?? 0;
    final body = _asMap(res.data);

    if (status < 200 || status >= 300) {
      final errCode = (body?['error'] ?? '').toString().trim();
      final errDesc = (body?['error_description'] ?? body?['message'] ?? '')
          .toString()
          .trim();
      final isInvalidGrant =
          status == 401 || (status == 400 && errCode == 'invalid_grant');
      final detail = [errCode, errDesc].where((s) => s.isNotEmpty).join(': ');
      throw DiscordOAuthException(
        detail.isNotEmpty
            ? 'Discord OAuth error (HTTP $status: $detail)'
            : 'Discord OAuth error (HTTP $status)',
        isInvalidGrant: isInvalidGrant,
      );
    }

    final accessToken = (body?['access_token'] ?? '').toString().trim();
    if (accessToken.isEmpty) {
      throw const DiscordOAuthException(
        'Discord OAuth response did not include an access token.',
      );
    }

    final refreshToken = (body?['refresh_token'] ?? '').toString().trim();
    final expiresInSec = (body?['expires_in'] as num?)?.toInt() ?? 0;
    final scope = (body?['scope'] ?? '').toString().trim();
    final tokenType = (body?['token_type'] ?? 'Bearer').toString().trim();

    return DiscordOAuthTokens(
      accessToken: accessToken,
      refreshToken: refreshToken.isNotEmpty ? refreshToken : null,
      expiresAtUtc: expiresInSec > 0
          ? DateTime.now().toUtc().add(Duration(seconds: expiresInSec))
          : null,
      scope: scope.isNotEmpty ? scope : null,
      tokenType: tokenType.isNotEmpty ? tokenType : 'Bearer',
    );
  }

  /// Fetches the signed-in Discord profile via `GET /api/v10/users/@me`.
  Future<DiscordUserInfo> fetchUserInfo(String accessToken) async {
    final Response<dynamic> res;
    try {
      res = await _dio.get<dynamic>(
        userInfoUrl,
        options: Options(
          headers: <String, dynamic>{
            'Authorization': 'Bearer $accessToken',
            'Accept': 'application/json',
            'User-Agent': DiscordOAuthConfig.userAgent,
          },
        ),
      );
    } on DioException catch (e) {
      throw DiscordOAuthException(
        'Unable to fetch Discord profile (${e.message ?? e.type.name}).',
      );
    }

    final status = res.statusCode ?? 0;
    final body = _asMap(res.data);
    if (status < 200 || status >= 300 || body == null) {
      throw DiscordOAuthException(
        'Discord refused user profile lookup (HTTP $status).',
        isInvalidGrant: status == 401,
      );
    }

    final id = (body['id'] ?? '').toString().trim();
    final username = (body['username'] ?? '').toString().trim();
    final globalName = (body['global_name'] ?? '').toString().trim();
    final avatarHash = (body['avatar'] ?? '').toString().trim();
    if (id.isEmpty || username.isEmpty) {
      throw const DiscordOAuthException('Discord profile response was incomplete.');
    }

    return DiscordUserInfo(
      id: id,
      username: username,
      displayName: globalName.isNotEmpty ? globalName : username,
      avatarUrl: avatarHash.isNotEmpty
          ? 'https://cdn.discordapp.com/avatars/$id/$avatarHash.png'
          : null,
    );
  }

  /// Proxies an external album art HTTPS URL through Discord's `/external-assets`
  /// endpoint and returns an `mp:...` asset string suitable for `assets.large_image`.
  Future<String?> resolveExternalAsset({
    required String accessToken,
    required String imageUrl,
  }) async {
    final cleaned = imageUrl.trim();
    if (!cleaned.startsWith('https://') && !cleaned.startsWith('http://')) {
      return null;
    }
    final cached = _externalAssetCache[cleaned];
    if (cached != null) return cached;

    try {
      final res = await _dio.post<dynamic>(
        'https://discord.com/api/v10/applications/$clientId/external-assets',
        data: <String, dynamic>{
          'urls': <String>[cleaned],
        },
        options: Options(
          contentType: Headers.jsonContentType,
          headers: <String, dynamic>{
            'Authorization': 'Bearer $accessToken',
            'Accept': 'application/json',
            'User-Agent': DiscordOAuthConfig.userAgent,
          },
        ),
      );
      if ((res.statusCode ?? 0) < 200 || (res.statusCode ?? 0) >= 300) {
        return null;
      }
      final list = res.data is String ? jsonDecode(res.data as String) : res.data;
      if (list is! List || list.isEmpty) return null;
      final first = list.first;
      if (first is! Map) return null;
      final normalized = normalizeExternalAssetPath(
        (first['external_asset_path'] ?? '').toString(),
      );
      if (normalized != null) {
        if (_externalAssetCache.length >= _maxAssetCacheEntries) {
          _externalAssetCache.remove(_externalAssetCache.keys.first);
        }
        _externalAssetCache[cleaned] = normalized;
      }
      return normalized;
    } catch (_) {
      return null;
    }
  }

  static String? normalizeExternalAssetPath(String? rawPath) {
    final cleaned = rawPath?.trim() ?? '';
    if (cleaned.isEmpty) return null;
    if (cleaned.startsWith('http://') || cleaned.startsWith('https://')) {
      return null;
    }
    final normalized = cleaned.startsWith('mp:') ? cleaned : 'mp:$cleaned';
    return normalized.length <= _maxAssetImageLength ? normalized : null;
  }

  static Map<String, dynamic>? _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) {
      return data.map((k, v) => MapEntry(k.toString(), v));
    }
    if (data is String && data.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {}
    }
    return null;
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
