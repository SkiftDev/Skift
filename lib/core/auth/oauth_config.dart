import 'package:flutter/foundation.dart';

import 'auth_models.dart';

/// Platform-resolved OAuth callback pair (full redirect URI + callback scheme).
class OAuthRedirectTarget {
  const OAuthRedirectTarget({
    required this.redirectUri,
    required this.callbackUrlScheme,
  });

  final String redirectUri;
  final String callbackUrlScheme;
}

/// Centralized OAuth 2.0 configuration for Google, Facebook, and Spotify.
///
/// Provenance:
/// Default public Client IDs are verified from `.skift_web-reference-only/includes/online.config.php`.
/// Client secrets are intentionally NEVER hardcoded in the mobile client binary;
/// pass overrides at build time via `--dart-define`:
/// - `LARRBI_GOOGLE_CLIENT_ID`
/// - `LARRBI_GOOGLE_CLIENT_SECRET` (optional, only if using a Web-type Google OAuth client)
/// - `LARRBI_FACEBOOK_APP_ID`
/// - `LARRBI_FACEBOOK_APP_SECRET` (optional; client token flow is used when unset)
/// - `LARRBI_SPOTIFY_CLIENT_ID` (Spotify uses Authorization Code + PKCE; no secret needed)
/// - `LARRBI_OAUTH_REDIRECT_SCHEME` (default: `skift`)
/// - `LARRBI_OAUTH_LOOPBACK_PORT` (default: `43823` for Windows/macOS/Linux desktop)
class SkiftOAuthConfig {
  const SkiftOAuthConfig({
    required this.googleClientId,
    required this.facebookAppId,
    required this.spotifyClientId,
    this.googleClientSecret = '',
    this.facebookAppSecret = '',
    this.redirectScheme = 'skift',
    this.desktopLoopbackPort = 43823,
  });

  // Google/Facebook defaults verified from `.skift_web-reference-only/includes/online.config.php`;
  // Spotify Client ID updated per user configuration.
  static const String _defaultGoogleClientId =
      '532842077840-04u117kaikvjgmd9qe4cbpecne79628j.apps.googleusercontent.com';
  static const String _defaultFacebookAppId = '1378645880875743';
  static const String _defaultSpotifyClientId =
      'f97e12235d84440eba31d7256ba4b34f';

  static const String _envGoogleClientId = String.fromEnvironment(
    'LARRBI_GOOGLE_CLIENT_ID',
    defaultValue: '',
  );
  static const String _envGoogleClientSecret = String.fromEnvironment(
    'LARRBI_GOOGLE_CLIENT_SECRET',
    defaultValue: '',
  );
  static const String _envFacebookAppId = String.fromEnvironment(
    'LARRBI_FACEBOOK_APP_ID',
    defaultValue: '',
  );
  static const String _envFacebookAppSecret = String.fromEnvironment(
    'LARRBI_FACEBOOK_APP_SECRET',
    defaultValue: '',
  );
  static const String _envSpotifyClientId = String.fromEnvironment(
    'LARRBI_SPOTIFY_CLIENT_ID',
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

  final String googleClientId;
  final String googleClientSecret;
  final String facebookAppId;
  final String facebookAppSecret;
  final String spotifyClientId;
  final String redirectScheme;
  final int desktopLoopbackPort;

  static SkiftOAuthConfig fromEnvironment() {
    return SkiftOAuthConfig(
      googleClientId: _envGoogleClientId.trim().isNotEmpty
          ? _envGoogleClientId.trim()
          : _defaultGoogleClientId,
      googleClientSecret: _envGoogleClientSecret.trim(),
      facebookAppId: _envFacebookAppId.trim().isNotEmpty
          ? _envFacebookAppId.trim()
          : _defaultFacebookAppId,
      facebookAppSecret: _envFacebookAppSecret.trim(),
      spotifyClientId: _envSpotifyClientId.trim().isNotEmpty
          ? _envSpotifyClientId.trim()
          : _defaultSpotifyClientId,
      redirectScheme: _envRedirectScheme.trim().isNotEmpty
          ? _envRedirectScheme.trim()
          : 'skift',
      desktopLoopbackPort: _envLoopbackPort > 1024 ? _envLoopbackPort : 43823,
    );
  }

  String clientIdFor(AuthProviderType provider) => switch (provider) {
        AuthProviderType.google => googleClientId,
        AuthProviderType.facebook => facebookAppId,
        AuthProviderType.spotify => spotifyClientId,
        AuthProviderType.email => '',
      };

  bool isConfiguredFor(AuthProviderType provider) =>
      provider == AuthProviderType.email || clientIdFor(provider).isNotEmpty;

  /// Resolves the exact OAuth redirect URI & callback scheme for the current
  /// platform (`skift://auth/<provider>` on mobile, loopback `127.0.0.1` on
  /// desktop, `<origin>/auth.html` on web).
  OAuthRedirectTarget redirectTargetFor(
    AuthProviderType provider, {
    bool? overrideIsWeb,
    TargetPlatform? overridePlatform,
    Uri? overrideWebOrigin,
  }) {
    final isWeb = overrideIsWeb ?? kIsWeb;
    final platform = overridePlatform ?? defaultTargetPlatform;

    if (isWeb) {
      final originUri = overrideWebOrigin ?? Uri.base;
      final scheme = originUri.scheme.isNotEmpty ? originUri.scheme : 'https';
      final origin = originUri.hasAuthority
          ? '${originUri.scheme}://${originUri.authority}'
          : 'http://localhost';
      return OAuthRedirectTarget(
        redirectUri: '$origin/auth.html',
        callbackUrlScheme: scheme,
      );
    }

    switch (platform) {
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        final loopbackBase = 'http://127.0.0.1:$desktopLoopbackPort';
        return OAuthRedirectTarget(
          redirectUri: '$loopbackBase/auth/${provider.id}',
          callbackUrlScheme: loopbackBase,
        );
      case TargetPlatform.android:
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.fuchsia:
        return OAuthRedirectTarget(
          redirectUri: '$redirectScheme://auth/${provider.id}',
          callbackUrlScheme: redirectScheme,
        );
    }
  }
}
