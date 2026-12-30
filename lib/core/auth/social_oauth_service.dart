import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import 'auth_crypto.dart';
import 'auth_models.dart';
import 'oauth_config.dart';

/// Launches a system OAuth browser / Custom Tab / ASWebAuthenticationSession
/// and resolves with the final callback URL.
typedef OAuthBrowserLauncher = Future<String> Function({
  required String url,
  required String callbackUrlScheme,
});

/// Google OAuth 2.0 read-only scope for reading a user's YouTube & YouTube
/// Music playlists via YouTube Data API v3.
const String kGoogleYouTubeReadOnlyScope =
    'https://www.googleapis.com/auth/youtube.readonly';

/// Separate Google OAuth token bundle used solely for YouTube Data API v3
/// playlist import so the user's Supabase Cloud session stays untouched.
class GoogleYouTubeToken {
  const GoogleYouTubeToken({
    required this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.email,
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  final String? email;

  bool get isExpired {
    final exp = expiresAt;
    if (exp == null) return false;
    return DateTime.now()
        .toUtc()
        .isAfter(exp.subtract(const Duration(seconds: 60)));
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresAt': expiresAt?.toUtc().toIso8601String(),
        'email': email,
      };

  String toJsonString() => jsonEncode(toJson());

  static GoogleYouTubeToken? tryFromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final token = (decoded['accessToken'] ?? '').toString().trim();
      if (token.isEmpty) return null;
      final refreshRaw = (decoded['refreshToken'] ?? '').toString().trim();
      final emailRaw = (decoded['email'] ?? '').toString().trim();
      final expRaw = (decoded['expiresAt'] ?? '').toString().trim();
      return GoogleYouTubeToken(
        accessToken: token,
        refreshToken: refreshRaw.isNotEmpty ? refreshRaw : null,
        expiresAt: expRaw.isNotEmpty ? DateTime.tryParse(expRaw) : null,
        email: emailRaw.isNotEmpty ? emailRaw : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Real OAuth 2.0 authenticator for Google, Facebook, and Spotify.
///
/// Uses PKCE (RFC 7636 S256) and per-request CSRF `state` verification.
class SocialOAuthService {
  SocialOAuthService({
    SkiftOAuthConfig? config,
    Dio? dio,
    OAuthBrowserLauncher? launcher,
  })  : config = config ?? SkiftOAuthConfig.fromEnvironment(),
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
                headers: const <String, dynamic>{'Accept': 'application/json'},
              ),
            ),
        _launcher = launcher ?? _defaultLauncher;

  final SkiftOAuthConfig config;
  final Dio _dio;
  final OAuthBrowserLauncher _launcher;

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

  /// Launches OAuth through the custom Skift auth bridge (`auth.skiftmusic.cv`)
  /// so `supabase.co` never appears in the browser, validates the returned
  /// anti-CSRF `state`, and returns the one-time Supabase `token_hash`.
  Future<
      ({
        String tokenHash,
        String verifyType,
        String? displayName,
        String? avatarUrl,
        GoogleYouTubeToken? youtubeToken,
      })> launchAuthBridgeOAuth({
    required AuthProviderType provider,
    required String bridgeBaseUrl,
  }) async {
    final cleanBase = bridgeBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final target = config.redirectTargetFor(provider);
    final state = AuthCrypto.randomBase64Url(24);
    final startUri = Uri.parse('$cleanBase/auth/${provider.id}/start').replace(
      queryParameters: <String, String>{
        'redirect_to': target.redirectUri,
        'state': state,
      },
    );

    final callbackUrl = await _launchOAuth(
      provider: provider,
      authUri: startUri,
      callbackUrlScheme: target.callbackUrlScheme,
    );

    final params = _extractCallbackParams(callbackUrl);
    _assertCallbackSuccess(
      provider: provider,
      params: params,
      expectedState: state,
    );

    final linkRequired = (params['link_required'] ?? '').trim() == '1';
    final linkToken = (params['link_token'] ?? '').trim();
    if (linkRequired && linkToken.isNotEmpty) {
      final email = (params['email'] ?? '').trim().toLowerCase();
      final emailMissing =
          (params['email_missing'] ?? '').trim() == '1' || email.isEmpty;
      final displayName = (params['fb_name'] ?? '').trim();
      final avatarUrl = (params['fb_avatar'] ?? '').trim();
      throw FacebookAccountLinkRequiredException(
        PendingFacebookLink(
          linkToken: linkToken,
          email: email,
          displayName: displayName.isNotEmpty ? displayName : 'Facebook User',
          avatarUrl: avatarUrl.isNotEmpty ? avatarUrl : null,
          emailMissing: emailMissing,
        ),
      );
    }

    final tokenHash = (params['token_hash'] ?? '').trim();
    if (tokenHash.isEmpty) {
      throw SkiftAuthException(
        '${provider.displayName} sign-in did not return a verification token.',
        code: '${provider.id}_missing_token_hash',
      );
    }

    final verifyType = (params['verify_type'] ?? '').trim();
    final displayName =
        (params['user_name'] ?? params['fb_name'] ?? '').trim();
    final avatarUrl =
        (params['user_avatar'] ?? params['fb_avatar'] ?? '').trim();

    GoogleYouTubeToken? youtubeToken;
    final ytAccessToken = (params['yt_access_token'] ?? '').trim();
    if (ytAccessToken.isNotEmpty) {
      final ytRefresh = (params['yt_refresh_token'] ?? '').trim();
      final ytExpiresIn = int.tryParse((params['yt_expires_in'] ?? '').trim());
      final ytEmail = (params['yt_email'] ?? '').trim();
      final now = DateTime.now().toUtc();
      youtubeToken = GoogleYouTubeToken(
        accessToken: ytAccessToken,
        refreshToken: ytRefresh.isNotEmpty ? ytRefresh : null,
        expiresAt: ytExpiresIn != null
            ? now.add(Duration(seconds: ytExpiresIn))
            : null,
        email: ytEmail.isNotEmpty ? ytEmail : null,
      );
    }

    return (
      tokenHash: tokenHash,
      verifyType: verifyType.isNotEmpty ? verifyType : 'magiclink',
      displayName: displayName.isNotEmpty ? displayName : null,
      avatarUrl: avatarUrl.isNotEmpty ? avatarUrl : null,
      youtubeToken: youtubeToken,
    );
  }

  /// Launches a Supabase OAuth 2.0 PKCE flow in the system browser and returns
  /// the PKCE authorization `code` + `codeVerifier` for server-side token
  /// exchange via `SkiftSupabaseAuthClient.exchangePkceCode`.
  Future<({String code, String codeVerifier})> launchSupabasePkceOAuth({
    required AuthProviderType provider,
    required Uri Function({
      required String redirectTo,
      required String codeChallenge,
    }) buildAuthorizeUri,
  }) async {
    final target = config.redirectTargetFor(provider);
    final pkce = AuthCrypto.generatePkcePair();
    final authUri = buildAuthorizeUri(
      redirectTo: target.redirectUri,
      codeChallenge: pkce.challenge,
    );

    final callbackUrl = await _launchOAuth(
      provider: provider,
      authUri: authUri,
      callbackUrlScheme: target.callbackUrlScheme,
    );

    final params = _extractCallbackParams(callbackUrl);
    final err = (params['error'] ?? '').trim();
    if (err.isNotEmpty) {
      final desc = (params['error_description'] ?? '').trim();
      final isCancelled = err == 'access_denied' || err == 'user_cancelled';
      throw SkiftAuthException(
        isCancelled
            ? '${provider.displayName} sign-in was cancelled.'
            : '${provider.displayName} error: ${desc.isNotEmpty ? desc : err}',
        code: err,
        isCancelled: isCancelled,
      );
    }

    final code = (params['code'] ?? '').trim();
    if (code.isEmpty) {
      throw SkiftAuthException(
        '${provider.displayName} sign-in did not return an authorization code.',
        code: '${provider.id}_missing_code',
      );
    }

    return (code: code, codeVerifier: pkce.verifier);
  }

  Future<AuthSession> authenticate(AuthProviderType provider) {
    return switch (provider) {
      AuthProviderType.google => signInWithGoogle(),
      AuthProviderType.facebook => signInWithFacebook(),
      AuthProviderType.spotify => signInWithSpotify(),
      AuthProviderType.email => throw const SkiftAuthException(
          'Email sign-in does not use OAuth.',
          code: 'invalid_provider',
        ),
    };
  }

  /// Google OAuth 2.0 Authorization Code + PKCE S256 + OpenID Connect UserInfo.
  Future<AuthSession> signInWithGoogle() async {
    final clientId = config.googleClientId.trim();
    if (clientId.isEmpty) {
      throw const SkiftAuthException(
        'Google Client ID is not configured.',
        code: 'google_not_configured',
      );
    }

    final target = config.redirectTargetFor(AuthProviderType.google);
    final pkce = AuthCrypto.generatePkcePair();
    final state = AuthCrypto.randomBase64Url(24);

    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId,
      'redirect_uri': target.redirectUri,
      'response_type': 'code',
      'scope': 'openid email profile',
      'state': state,
      'code_challenge': pkce.challenge,
      'code_challenge_method': 'S256',
      'prompt': 'select_account',
    });

    final callbackUrl = await _launchOAuth(
      provider: AuthProviderType.google,
      authUri: authUri,
      callbackUrlScheme: target.callbackUrlScheme,
    );

    final params = _extractCallbackParams(callbackUrl);
    _assertCallbackSuccess(
      provider: AuthProviderType.google,
      params: params,
      expectedState: state,
    );

    final code = (params['code'] ?? '').trim();
    if (code.isEmpty) {
      throw const SkiftAuthException(
        'Google did not return an authorization code.',
        code: 'google_missing_code',
      );
    }

    final tokenPayload = <String, dynamic>{
      'code': code,
      'client_id': clientId,
      'redirect_uri': target.redirectUri,
      'grant_type': 'authorization_code',
      'code_verifier': pkce.verifier,
      if (config.googleClientSecret.isNotEmpty)
        'client_secret': config.googleClientSecret,
    };

    final tokenJson = await _postFormJson(
      'https://oauth2.googleapis.com/token',
      tokenPayload,
      provider: AuthProviderType.google,
      redirectUriForHint: target.redirectUri,
    );

    final accessToken = (tokenJson['access_token'] ?? '').toString().trim();
    if (accessToken.isEmpty) {
      throw const SkiftAuthException(
        'Google token exchange succeeded without an access token.',
        code: 'google_missing_token',
      );
    }
    final refreshToken = (tokenJson['refresh_token'] ?? '').toString().trim();
    final idToken = (tokenJson['id_token'] ?? '').toString().trim();
    final expiresIn = int.tryParse((tokenJson['expires_in'] ?? '').toString());

    final profile = await _getBearerJson(
      'https://www.googleapis.com/oauth2/v3/userinfo',
      accessToken: accessToken,
      provider: AuthProviderType.google,
    );

    final email = (profile['email'] ?? '').toString().trim().toLowerCase();
    final sub = (profile['sub'] ?? '').toString().trim();
    if (email.isEmpty && sub.isEmpty) {
      throw const SkiftAuthException(
        'Google profile response did not contain an email or user ID.',
        code: 'google_profile_incomplete',
      );
    }

    final givenName = (profile['given_name'] ?? '').toString().trim();
    final familyName = (profile['family_name'] ?? '').toString().trim();
    final fullName = (profile['name'] ?? '').toString().trim();
    final picture = (profile['picture'] ?? '').toString().trim();
    final now = DateTime.now().toUtc();

    final resolvedName = fullName.isNotEmpty
        ? fullName
        : [givenName, familyName].where((s) => s.isNotEmpty).join(' ');

    final user = SkiftUser(
      id: 'google_${sub.isNotEmpty ? sub : email.hashCode}',
      displayName: resolvedName.isNotEmpty
          ? resolvedName
          : (email.isNotEmpty ? email.split('@').first : 'Google Listener'),
      firstName: givenName,
      lastName: familyName,
      email: email.isNotEmpty ? email : 'google_$sub@users.larrbi.local',
      avatarUrl: picture.isNotEmpty ? picture : null,
      provider: AuthProviderType.google,
      providerUserId: sub.isNotEmpty ? sub : null,
      isVerified: profile['email_verified'] == true,
      createdAt: now,
      lastLoginAt: now,
      syncMode: AccountSyncMode.oauthDirect,
    );

    return AuthSession(
      user: user,
      accessToken: accessToken,
      refreshToken: refreshToken.isNotEmpty ? refreshToken : null,
      idToken: idToken.isNotEmpty ? idToken : null,
      signedInAt: now,
      expiresAt: expiresIn != null ? now.add(Duration(seconds: expiresIn)) : null,
    );
  }

  /// Requests a Google OAuth 2.0 access token with `youtube.readonly` scope so
  /// Skift can import the signed-in user's YouTube Music playlists directly
  /// via YouTube Data API v3 without replacing their Skift Cloud session.
  Future<GoogleYouTubeToken> authorizeGoogleYouTubeReadOnly({
    String? loginHint,
    String? bridgeBaseUrl,
  }) async {
    final target = config.redirectTargetFor(AuthProviderType.google);
    final state = AuthCrypto.randomBase64Url(24);
    final cleanHint = (loginHint ?? '').trim();
    final cleanBridge = (bridgeBaseUrl ?? '').trim().replaceAll(RegExp(r'/+$'), '');

    if (cleanBridge.isNotEmpty) {
      final startUri =
          Uri.parse('$cleanBridge/auth/google/youtube/start').replace(
        queryParameters: <String, String>{
          'redirect_to': target.redirectUri,
          'state': state,
          if (cleanHint.isNotEmpty) 'login_hint': cleanHint,
        },
      );

      final callbackUrl = await _launchOAuth(
        provider: AuthProviderType.google,
        authUri: startUri,
        callbackUrlScheme: target.callbackUrlScheme,
      );

      final params = _extractCallbackParams(callbackUrl);
      _assertCallbackSuccess(
        provider: AuthProviderType.google,
        params: params,
        expectedState: state,
      );

      final accessToken = (params['yt_access_token'] ?? '').trim();
      if (accessToken.isEmpty) {
        throw const SkiftAuthException(
          'Google YouTube bridge did not return an access token.',
          code: 'google_missing_token',
        );
      }
      final refreshToken = (params['yt_refresh_token'] ?? '').trim();
      final expiresIn = int.tryParse((params['yt_expires_in'] ?? '').trim());
      final email = (params['yt_email'] ?? '').trim();
      final now = DateTime.now().toUtc();

      return GoogleYouTubeToken(
        accessToken: accessToken,
        refreshToken: refreshToken.isNotEmpty ? refreshToken : null,
        expiresAt:
            expiresIn != null ? now.add(Duration(seconds: expiresIn)) : null,
        email: email.isNotEmpty ? email : (cleanHint.isNotEmpty ? cleanHint : null),
      );
    }

    final clientId = config.googleClientId.trim();
    if (clientId.isEmpty) {
      throw const SkiftAuthException(
        'Google Client ID is not configured.',
        code: 'google_not_configured',
      );
    }

    final pkce = AuthCrypto.generatePkcePair();

    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId,
      'redirect_uri': target.redirectUri,
      'response_type': 'code',
      'scope': 'openid email profile $kGoogleYouTubeReadOnlyScope',
      'access_type': 'offline',
      'include_granted_scopes': 'true',
      'prompt': 'consent',
      if (cleanHint.isNotEmpty) 'login_hint': cleanHint,
      'state': state,
      'code_challenge': pkce.challenge,
      'code_challenge_method': 'S256',
    });

    final callbackUrl = await _launchOAuth(
      provider: AuthProviderType.google,
      authUri: authUri,
      callbackUrlScheme: target.callbackUrlScheme,
    );

    final params = _extractCallbackParams(callbackUrl);
    _assertCallbackSuccess(
      provider: AuthProviderType.google,
      params: params,
      expectedState: state,
    );

    final code = (params['code'] ?? '').trim();
    if (code.isEmpty) {
      throw const SkiftAuthException(
        'Google did not return an authorization code.',
        code: 'google_missing_code',
      );
    }

    final tokenJson = await _postFormJson(
      'https://oauth2.googleapis.com/token',
      <String, dynamic>{
        'code': code,
        'client_id': clientId,
        'redirect_uri': target.redirectUri,
        'grant_type': 'authorization_code',
        'code_verifier': pkce.verifier,
        if (config.googleClientSecret.isNotEmpty)
          'client_secret': config.googleClientSecret,
      },
      provider: AuthProviderType.google,
      redirectUriForHint: target.redirectUri,
    );

    final accessToken = (tokenJson['access_token'] ?? '').toString().trim();
    if (accessToken.isEmpty) {
      throw const SkiftAuthException(
        'Google did not return an access token for YouTube Music.',
        code: 'google_missing_token',
      );
    }
    final refreshToken = (tokenJson['refresh_token'] ?? '').toString().trim();
    final expiresIn = int.tryParse((tokenJson['expires_in'] ?? '').toString());
    final now = DateTime.now().toUtc();

    return GoogleYouTubeToken(
      accessToken: accessToken,
      refreshToken: refreshToken.isNotEmpty ? refreshToken : null,
      expiresAt:
          expiresIn != null ? now.add(Duration(seconds: expiresIn)) : null,
      email: cleanHint.isNotEmpty ? cleanHint : null,
    );
  }

  /// Refreshes a persisted [GoogleYouTubeToken] using its refresh token.
  Future<GoogleYouTubeToken> refreshGoogleYouTubeToken(
    GoogleYouTubeToken current, {
    String? bridgeBaseUrl,
  }) async {
    final refreshToken = (current.refreshToken ?? '').trim();
    if (refreshToken.isEmpty) {
      throw const SkiftAuthException(
        'Google YouTube access expired. Please reconnect YouTube Music.',
        code: 'google_missing_refresh_token',
      );
    }

    final cleanBridge = (bridgeBaseUrl ?? '').trim().replaceAll(RegExp(r'/+$'), '');
    if (cleanBridge.isNotEmpty) {
      try {
        final response = await _dio.post<dynamic>(
          '$cleanBridge/auth/google/youtube/refresh',
          data: <String, dynamic>{'refresh_token': refreshToken},
          options: Options(
            headers: const <String, dynamic>{
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
          ),
        );
        final tokenJson = response.data is Map
            ? Map<String, dynamic>.from(response.data as Map)
            : const <String, dynamic>{};
        final accessToken = (tokenJson['access_token'] ?? '').toString().trim();
        if (accessToken.isEmpty) {
          throw const SkiftAuthException(
            'Google token refresh did not return an access token.',
            code: 'google_refresh_missing_token',
          );
        }
        final nextRefresh = (tokenJson['refresh_token'] ?? '').toString().trim();
        final expiresIn =
            int.tryParse((tokenJson['expires_in'] ?? '').toString());
        final now = DateTime.now().toUtc();
        return GoogleYouTubeToken(
          accessToken: accessToken,
          refreshToken: nextRefresh.isNotEmpty ? nextRefresh : refreshToken,
          expiresAt:
              expiresIn != null ? now.add(Duration(seconds: expiresIn)) : null,
          email: current.email,
        );
      } on DioException catch (e) {
        final msg = e.response?.data is Map
            ? ((e.response!.data as Map)['error_description'] ??
                    (e.response!.data as Map)['error'] ??
                    '')
                .toString()
                .trim()
            : '';
        throw SkiftAuthException(
          msg.isNotEmpty
              ? msg
              : 'Google YouTube access expired. Please reconnect YouTube Music.',
          code: 'google_refresh_failed',
        );
      }
    }

    final clientId = config.googleClientId.trim();
    if (clientId.isEmpty) {
      throw const SkiftAuthException(
        'Google YouTube access expired. Please reconnect YouTube Music.',
        code: 'google_missing_refresh_token',
      );
    }

    final tokenJson = await _postFormJson(
      'https://oauth2.googleapis.com/token',
      <String, dynamic>{
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
        'client_id': clientId,
        if (config.googleClientSecret.isNotEmpty)
          'client_secret': config.googleClientSecret,
      },
      provider: AuthProviderType.google,
      redirectUriForHint:
          config.redirectTargetFor(AuthProviderType.google).redirectUri,
    );

    final accessToken = (tokenJson['access_token'] ?? '').toString().trim();
    if (accessToken.isEmpty) {
      throw const SkiftAuthException(
        'Google token refresh did not return an access token.',
        code: 'google_refresh_missing_token',
      );
    }
    final nextRefresh = (tokenJson['refresh_token'] ?? '').toString().trim();
    final expiresIn = int.tryParse((tokenJson['expires_in'] ?? '').toString());
    final now = DateTime.now().toUtc();

    return GoogleYouTubeToken(
      accessToken: accessToken,
      refreshToken: nextRefresh.isNotEmpty ? nextRefresh : refreshToken,
      expiresAt:
          expiresIn != null ? now.add(Duration(seconds: expiresIn)) : null,
      email: current.email,
    );
  }

  /// Facebook OAuth 2.0 Dialog + Graph API `/me` profile retrieval.
  ///
  /// Uses Authorization Code exchange when `LARRBI_FACEBOOK_APP_SECRET` is set
  /// via `--dart-define`, or Facebook's client token response flow otherwise so
  /// no app secret ever ships inside the mobile client binary.
  Future<AuthSession> signInWithFacebook() async {
    final appId = config.facebookAppId.trim();
    if (appId.isEmpty) {
      throw const SkiftAuthException(
        'Facebook App ID is not configured.',
        code: 'facebook_not_configured',
      );
    }

    final target = config.redirectTargetFor(AuthProviderType.facebook);
    final state = AuthCrypto.randomBase64Url(24);
    final useCodeFlow = config.facebookAppSecret.isNotEmpty;

    final authUri = Uri.https('www.facebook.com', '/v19.0/dialog/oauth', {
      'client_id': appId,
      'redirect_uri': target.redirectUri,
      'response_type': useCodeFlow ? 'code' : 'token',
      'scope': 'email,public_profile',
      'state': state,
    });

    final callbackUrl = await _launchOAuth(
      provider: AuthProviderType.facebook,
      authUri: authUri,
      callbackUrlScheme: target.callbackUrlScheme,
    );

    final params = _extractCallbackParams(callbackUrl);
    _assertCallbackSuccess(
      provider: AuthProviderType.facebook,
      params: params,
      expectedState: state,
    );

    String accessToken;
    int? expiresIn;

    if (useCodeFlow) {
      final code = (params['code'] ?? '').trim();
      if (code.isEmpty) {
        throw const SkiftAuthException(
          'Facebook did not return an authorization code.',
          code: 'facebook_missing_code',
        );
      }
      final tokenUri =
          Uri.https('graph.facebook.com', '/v19.0/oauth/access_token', {
        'client_id': appId,
        'client_secret': config.facebookAppSecret,
        'redirect_uri': target.redirectUri,
        'code': code,
      });
      final tokenJson = await _getJson(
        tokenUri.toString(),
        provider: AuthProviderType.facebook,
      );
      accessToken = (tokenJson['access_token'] ?? '').toString().trim();
      expiresIn = int.tryParse((tokenJson['expires_in'] ?? '').toString());
    } else {
      accessToken = (params['access_token'] ?? '').trim();
      expiresIn = int.tryParse((params['expires_in'] ?? '').trim());
    }

    if (accessToken.isEmpty) {
      throw const SkiftAuthException(
        'Facebook did not return an access token.',
        code: 'facebook_missing_token',
      );
    }

    final profileUri = Uri.https('graph.facebook.com', '/v19.0/me', {
      'fields': 'id,name,first_name,last_name,email,picture.type(large)',
      'access_token': accessToken,
    });
    final profile = await _getJson(
      profileUri.toString(),
      provider: AuthProviderType.facebook,
    );

    final fbId = (profile['id'] ?? '').toString().trim();
    if (fbId.isEmpty) {
      throw const SkiftAuthException(
        'Could not load Facebook profile details.',
        code: 'facebook_profile_incomplete',
      );
    }

    final firstName = (profile['first_name'] ?? '').toString().trim();
    final lastName = (profile['last_name'] ?? '').toString().trim();
    final fullName = (profile['name'] ?? '').toString().trim();
    final rawEmail = (profile['email'] ?? '').toString().trim().toLowerCase();
    final email =
        rawEmail.isNotEmpty ? rawEmail : 'fb_$fbId@facebook.larrbi.local';

    String? pictureUrl;
    final rawPicture = profile['picture'];
    if (rawPicture is Map && rawPicture['data'] is Map) {
      final url = (rawPicture['data']['url'] ?? '').toString().trim();
      if (url.isNotEmpty) pictureUrl = url;
    }

    final now = DateTime.now().toUtc();
    final resolvedName = fullName.isNotEmpty
        ? fullName
        : [firstName, lastName].where((s) => s.isNotEmpty).join(' ');

    final user = SkiftUser(
      id: 'facebook_$fbId',
      displayName: resolvedName.isNotEmpty ? resolvedName : 'Facebook Listener',
      firstName: firstName,
      lastName: lastName,
      email: email,
      avatarUrl: pictureUrl,
      provider: AuthProviderType.facebook,
      providerUserId: fbId,
      isVerified: rawEmail.isNotEmpty,
      createdAt: now,
      lastLoginAt: now,
      syncMode: AccountSyncMode.oauthDirect,
    );

    return AuthSession(
      user: user,
      accessToken: accessToken,
      signedInAt: now,
      expiresAt: expiresIn != null ? now.add(Duration(seconds: expiresIn)) : null,
    );
  }

  /// Spotify OAuth 2.0 Authorization Code with PKCE S256 + `/v1/me` profile.
  ///
  /// Requires only `spotifyClientId` (no client secret required by Spotify PKCE).
  Future<AuthSession> signInWithSpotify() async {
    final clientId = config.spotifyClientId.trim();
    if (clientId.isEmpty) {
      throw const SkiftAuthException(
        'Spotify Client ID is not configured.',
        code: 'spotify_not_configured',
      );
    }

    final target = config.redirectTargetFor(AuthProviderType.spotify);
    final pkce = AuthCrypto.generatePkcePair();
    final state = AuthCrypto.randomBase64Url(24);

    final authUri = Uri.https('accounts.spotify.com', '/authorize', {
      'client_id': clientId,
      'response_type': 'code',
      'redirect_uri': target.redirectUri,
      'scope':
          'user-read-email user-read-private playlist-read-private playlist-read-collaborative user-library-read',
      'state': state,
      'code_challenge_method': 'S256',
      'code_challenge': pkce.challenge,
      'show_dialog': 'true',
    });

    final callbackUrl = await _launchOAuth(
      provider: AuthProviderType.spotify,
      authUri: authUri,
      callbackUrlScheme: target.callbackUrlScheme,
    );

    final params = _extractCallbackParams(callbackUrl);
    _assertCallbackSuccess(
      provider: AuthProviderType.spotify,
      params: params,
      expectedState: state,
    );

    final code = (params['code'] ?? '').trim();
    if (code.isEmpty) {
      throw const SkiftAuthException(
        'Spotify did not return an authorization code.',
        code: 'spotify_missing_code',
      );
    }

    final tokenJson = await _postFormJson(
      'https://accounts.spotify.com/api/token',
      <String, dynamic>{
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': target.redirectUri,
        'client_id': clientId,
        'code_verifier': pkce.verifier,
      },
      provider: AuthProviderType.spotify,
      redirectUriForHint: target.redirectUri,
    );

    final accessToken = (tokenJson['access_token'] ?? '').toString().trim();
    if (accessToken.isEmpty) {
      throw const SkiftAuthException(
        'Spotify token exchange succeeded without an access token.',
        code: 'spotify_missing_token',
      );
    }
    final refreshToken = (tokenJson['refresh_token'] ?? '').toString().trim();
    final idToken = (tokenJson['id_token'] ?? '').toString().trim();
    final expiresIn = int.tryParse((tokenJson['expires_in'] ?? '').toString());

    final profile = await _getBearerJson(
      'https://api.spotify.com/v1/me',
      accessToken: accessToken,
      provider: AuthProviderType.spotify,
    );

    final spotifyId = (profile['id'] ?? '').toString().trim();
    final displayName = (profile['display_name'] ?? '').toString().trim();
    final rawEmail = (profile['email'] ?? '').toString().trim().toLowerCase();
    if (spotifyId.isEmpty && rawEmail.isEmpty) {
      throw const SkiftAuthException(
        'Could not load Spotify profile details.',
        code: 'spotify_profile_incomplete',
      );
    }

    String? avatarUrl;
    final rawImages = profile['images'];
    if (rawImages is List && rawImages.isNotEmpty) {
      final first = rawImages.first;
      if (first is Map) {
        final url = (first['url'] ?? '').toString().trim();
        if (url.isNotEmpty) avatarUrl = url;
      }
    }

    final now = DateTime.now().toUtc();
    final nameParts = displayName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();

    final user = SkiftUser(
      id: 'spotify_${spotifyId.isNotEmpty ? spotifyId : rawEmail.hashCode}',
      displayName: displayName.isNotEmpty
          ? displayName
          : (rawEmail.isNotEmpty ? rawEmail.split('@').first : 'Spotify Listener'),
      firstName: nameParts.isNotEmpty ? nameParts.first : '',
      lastName: nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '',
      email: rawEmail.isNotEmpty
          ? rawEmail
          : 'spotify_$spotifyId@spotify.larrbi.local',
      avatarUrl: avatarUrl,
      provider: AuthProviderType.spotify,
      providerUserId: spotifyId.isNotEmpty ? spotifyId : null,
      isVerified: rawEmail.isNotEmpty,
      createdAt: now,
      lastLoginAt: now,
      syncMode: AccountSyncMode.oauthDirect,
    );

    return AuthSession(
      user: user,
      accessToken: accessToken,
      refreshToken: refreshToken.isNotEmpty ? refreshToken : null,
      idToken: idToken.isNotEmpty ? idToken : null,
      signedInAt: now,
      expiresAt: expiresIn != null ? now.add(Duration(seconds: expiresIn)) : null,
    );
  }


  /// Refreshes an expired Spotify PKCE session using its stored `refresh_token`
  /// (`POST https://accounts.spotify.com/api/token`, no client secret required).
  Future<AuthSession> refreshSpotifySession(AuthSession current) async {
    final refreshToken = (current.refreshToken ?? '').trim();
    final clientId = config.spotifyClientId.trim();
    if (refreshToken.isEmpty || clientId.isEmpty) {
      throw const SkiftAuthException(
        'Spotify refresh token is unavailable. Please sign in with Spotify again.',
        code: 'spotify_missing_refresh_token',
      );
    }

    final tokenJson = await _postFormJson(
      'https://accounts.spotify.com/api/token',
      <String, dynamic>{
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
        'client_id': clientId,
      },
      provider: AuthProviderType.spotify,
      redirectUriForHint:
          config.redirectTargetFor(AuthProviderType.spotify).redirectUri,
    );

    final accessToken = (tokenJson['access_token'] ?? '').toString().trim();
    if (accessToken.isEmpty) {
      throw const SkiftAuthException(
        'Spotify token refresh did not return a new access token.',
        code: 'spotify_refresh_missing_token',
      );
    }
    final nextRefresh = (tokenJson['refresh_token'] ?? '').toString().trim();
    final expiresIn = int.tryParse((tokenJson['expires_in'] ?? '').toString());
    final now = DateTime.now().toUtc();

    return AuthSession(
      user: current.user,
      accessToken: accessToken,
      refreshToken: nextRefresh.isNotEmpty ? nextRefresh : refreshToken,
      signedInAt: current.signedInAt,
      expiresAt:
          expiresIn != null ? now.add(Duration(seconds: expiresIn)) : null,
    );
  }

  Future<String> _launchOAuth({
    required AuthProviderType provider,
    required Uri authUri,
    required String callbackUrlScheme,
  }) async {
    try {
      final result = await _launcher(
        url: authUri.toString(),
        callbackUrlScheme: callbackUrlScheme,
      );
      if (result.trim().isEmpty) {
        throw SkiftAuthException(
          '${provider.displayName} sign-in returned an empty callback.',
          code: 'empty_callback',
        );
      }
      return result;
    } on PlatformException catch (e) {
      final code = e.code.toUpperCase();
      final msg = (e.message ?? '').toLowerCase();
      if (code == 'CANCELED' ||
          code == 'CANCELLED' ||
          msg.contains('cancel') ||
          msg.contains('closed')) {
        throw SkiftAuthException(
          '${provider.displayName} sign-in was cancelled.',
          code: 'cancelled',
          isCancelled: true,
        );
      }
      throw SkiftAuthException(
        '${provider.displayName} sign-in failed: ${e.message ?? e.code}',
        code: 'oauth_launch_failed',
      );
    } on MissingPluginException {
      throw SkiftAuthException(
        '${provider.displayName} OAuth browser bridge is unavailable in this runtime.',
        code: 'plugin_unavailable',
      );
    } catch (e) {
      if (e is SkiftAuthException) rethrow;
      final lower = e.toString().toLowerCase();
      if (lower.contains('cancel')) {
        throw SkiftAuthException(
          '${provider.displayName} sign-in was cancelled.',
          code: 'cancelled',
          isCancelled: true,
        );
      }
      throw SkiftAuthException(
        'Could not launch ${provider.displayName} sign-in: $e',
        code: 'oauth_launch_error',
      );
    }
  }

  Map<String, String> _extractCallbackParams(String callbackUrl) {
    final uri = Uri.tryParse(callbackUrl);
    if (uri == null) {
      throw const SkiftAuthException(
        'Received a malformed OAuth callback URL.',
        code: 'malformed_callback',
      );
    }
    final merged = <String, String>{};
    if (uri.fragment.isNotEmpty) {
      merged.addAll(Uri.splitQueryString(uri.fragment));
    }
    merged.addAll(uri.queryParameters);
    return merged;
  }

  void _assertCallbackSuccess({
    required AuthProviderType provider,
    required Map<String, String> params,
    required String expectedState,
  }) {
    final err = (params['error'] ?? '').trim();
    if (err.isNotEmpty) {
      final desc = (params['error_description'] ?? '').trim();
      final isCancelled = err == 'access_denied' || err == 'user_cancelled';
      throw SkiftAuthException(
        isCancelled
            ? '${provider.displayName} sign-in was cancelled.'
            : '${provider.displayName} error: ${desc.isNotEmpty ? desc : err}',
        code: err,
        isCancelled: isCancelled,
      );
    }

    final returnedState = (params['state'] ?? '').trim();
    if (returnedState.isEmpty ||
        !AuthCrypto.constantTimeEquals(expectedState, returnedState)) {
      throw SkiftAuthException(
        '${provider.displayName} OAuth security check failed (state mismatch). Please try again.',
        code: 'state_mismatch',
      );
    }
  }

  Future<Map<String, dynamic>> _postFormJson(
    String url,
    Map<String, dynamic> fields, {
    required AuthProviderType provider,
    required String redirectUriForHint,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        url,
        data: fields,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
        ),
      );
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      throw SkiftAuthException(
        'Unexpected token response from ${provider.displayName}.',
        code: 'invalid_token_response',
      );
    } on DioException catch (e) {
      final detail = _extractOAuthDioError(e);
      if (detail.toLowerCase().contains('client_secret') ||
          detail.toLowerCase().contains('redirect_uri')) {
        throw SkiftAuthException(
          '${provider.displayName} rejected token exchange ($detail). Register "$redirectUriForHint" in your ${provider.displayName} app console.',
          code: 'oauth_config_mismatch',
        );
      }
      throw SkiftAuthException(
        '${provider.displayName} token exchange failed: $detail',
        code: 'token_exchange_failed',
      );
    }
  }

  Future<Map<String, dynamic>> _getBearerJson(
    String url, {
    required String accessToken,
    required AuthProviderType provider,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        url,
        options: Options(
          headers: <String, dynamic>{
            'Authorization': 'Bearer $accessToken',
          },
        ),
      );
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      throw SkiftAuthException(
        'Unexpected profile response from ${provider.displayName}.',
        code: 'invalid_profile_response',
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final detail = _extractOAuthDioError(e);
      if (provider == AuthProviderType.spotify && status == 403) {
        final hint = detail.isNotEmpty ? ' ($detail)' : '';
        throw SkiftAuthException(
          'Spotify blocked profile access (403)$hint. Add your Spotify account email under Settings → User Management in developer.spotify.com/dashboard.',
          code: 'spotify_user_not_allowlisted',
        );
      }
      throw SkiftAuthException(
        'Could not load ${provider.displayName} profile: $detail',
        code: 'profile_fetch_failed',
      );
    }
  }

  Future<Map<String, dynamic>> _getJson(
    String url, {
    required AuthProviderType provider,
  }) async {
    try {
      final response = await _dio.get<dynamic>(url);
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      throw SkiftAuthException(
        'Unexpected response from ${provider.displayName}.',
        code: 'invalid_response',
      );
    } on DioException catch (e) {
      throw SkiftAuthException(
        '${provider.displayName} request failed: ${_extractOAuthDioError(e)}',
        code: 'request_failed',
      );
    }
  }

  String _extractOAuthDioError(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final errObj = data['error'];
      if (errObj is Map && errObj['message'] != null) {
        return errObj['message'].toString();
      }
      final desc = data['error_description'] ?? data['message'] ?? data['error'];
      if (desc != null && desc.toString().trim().isNotEmpty) {
        return desc.toString().trim();
      }
    } else if (data is String) {
      final text = data.trim();
      if (text.isNotEmpty) {
        return text.length > 180 ? '${text.substring(0, 180)}…' : text;
      }
    }
    final status = e.response?.statusCode;
    if (status != null) {
      return 'HTTP $status';
    }
    return e.message ?? 'Network error';
  }
}
