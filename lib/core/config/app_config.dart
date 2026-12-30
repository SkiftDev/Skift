import 'package:flutter/foundation.dart';

/// Build-time and runtime configuration for the Skift mobile app.
///
/// Pass overrides via `--dart-define`:
/// - `LARRBI_API_BASE_URL=https://your-larrbi-host.com`
/// - `LARRBI_API_KEY=<optional_api_key>`
/// - `LARRBI_BMC_URL=https://buymeacoffee.com/<your_handle>`
/// - `LARRBI_WEB_URL=https://larrbi.app`
/// - `LARRBI_SUPABASE_URL=https://<project-ref>.supabase.co`
/// - `LARRBI_SUPABASE_PUBLISHABLE_KEY=sb_publishable_...`
class SkiftAppConfig {
  const SkiftAppConfig({
    required this.apiBaseUrl,
    this.apiKey = '',
    this.deviceUid = '',
    this.buyMeACoffeeUrl = defaultBuyMeACoffeeUrl,
    this.webDomainUrl = defaultWebDomainUrl,
    this.authBridgeUrl = defaultAuthBridgeUrl,
    this.supabaseUrl = defaultSupabaseUrl,
    this.supabasePublishableKey = defaultSupabasePublishableKey,
  });

  /// Default Buy Me a Coffee creator page URL when `LARRBI_BMC_URL` is not
  /// supplied via `--dart-define`. Replace or pass `--dart-define=LARRBI_BMC_URL`
  /// to use another Buy Me a Coffee handle.
  static const String defaultBuyMeACoffeeUrl = 'https://buymeacoffee.com/skift';

  /// Primary public Skift web domain used for auth email redirects & links.
  static const String defaultWebDomainUrl = 'https://larrbi.app';

  /// Cloudflare Worker OAuth bridge (`auth.skiftmusic.cv`) used for Google &
  /// Facebook Login so `supabase.co` never appears in the user's browser.
  static const String defaultAuthBridgeUrl = 'https://auth.skiftmusic.cv';

  /// Current client build number matching `pubspec.yaml` (`version: 0.1.0+1`).
  /// Override at release build time via `--dart-define=LARRBI_BUILD_NUMBER=N`.
  static const int defaultAppBuildNumber = 1;

  static const int _envBuildNumber = int.fromEnvironment(
    'LARRBI_BUILD_NUMBER',
    defaultValue: defaultAppBuildNumber,
  );

  static int get appBuildNumber =>
      _envBuildNumber > 0 ? _envBuildNumber : defaultAppBuildNumber;

  /// Verified Supabase project URL and client-safe publishable key for Skift.
  /// Row Level Security protects all user tables; never embed a service_role
  /// or `sb_secret_` key in the client binary.
  static const String defaultSupabaseUrl =
      'https://kwqpefvsiyakkuirpvtn.supabase.co';
  static const String defaultSupabasePublishableKey =
      'sb_publishable_-cP8w4q1o7UGcdDJy7NhgQ_fb1pK8q8';

  static const String _envBaseUrl = String.fromEnvironment(
    'LARRBI_API_BASE_URL',
    defaultValue: '',
  );

  static const String _envApiKey = String.fromEnvironment(
    'LARRBI_API_KEY',
    defaultValue: '',
  );

  static const String _envBuyMeACoffeeUrl = String.fromEnvironment(
    'LARRBI_BMC_URL',
    defaultValue: '',
  );

  static const String _envWebDomainUrl = String.fromEnvironment(
    'LARRBI_WEB_URL',
    defaultValue: '',
  );

  static const String _envAuthBridgeUrl = String.fromEnvironment(
    'LARRBI_AUTH_BRIDGE_URL',
    defaultValue: defaultAuthBridgeUrl,
  );

  static const String _envSupabaseUrl = String.fromEnvironment(
    'LARRBI_SUPABASE_URL',
    defaultValue: '',
  );

  static const String _envSupabasePublishableKey = String.fromEnvironment(
    'LARRBI_SUPABASE_PUBLISHABLE_KEY',
    defaultValue: '',
  );

  final String apiBaseUrl;
  final String apiKey;
  final String deviceUid;
  final String buyMeACoffeeUrl;
  final String webDomainUrl;
  final String authBridgeUrl;
  final String supabaseUrl;
  final String supabasePublishableKey;

  bool get isSupabaseConfigured {
    final parsed = Uri.tryParse(supabaseUrl.trim());
    return parsed != null &&
        parsed.scheme == 'https' &&
        parsed.host.isNotEmpty &&
        supabasePublishableKey.trim().isNotEmpty;
  }

  bool get isAuthBridgeConfigured {
    final parsed = Uri.tryParse(authBridgeUrl.trim());
    return parsed != null &&
        (parsed.scheme == 'https' || parsed.scheme == 'http') &&
        parsed.host.isNotEmpty;
  }

  String get authCallbackUrl => '${_normalizeBaseUrl(webDomainUrl)}/auth/callback';

  String get passwordResetRedirectUrl =>
      '${_normalizeBaseUrl(webDomainUrl)}/reset-password';

  /// Resolves a sensible local XAMPP default per platform when
  /// `LARRBI_API_BASE_URL` is not explicitly supplied.
  static String defaultBaseUrlForCurrentPlatform() {
    if (_envBaseUrl.trim().isNotEmpty) {
      return _normalizeBaseUrl(_envBaseUrl);
    }
    if (kIsWeb) {
      return 'http://127.0.0.1/Larrbi-App/Larrbi%20Web';
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        // Android Emulator routes host localhost via 10.0.2.2.
        return 'http://10.0.2.2/Larrbi-App/Larrbi%20Web';
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        return 'http://127.0.0.1/Larrbi-App/Larrbi%20Web';
    }
  }

  static String resolveBuyMeACoffeeUrl() {
    final trimmed = _envBuyMeACoffeeUrl.trim();
    if (trimmed.isEmpty) return defaultBuyMeACoffeeUrl;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null ||
        !(parsed.scheme == 'https' || parsed.scheme == 'http') ||
        parsed.host.isEmpty) {
      return defaultBuyMeACoffeeUrl;
    }
    return trimmed;
  }

  static String resolveWebDomainUrl() {
    final trimmed = _envWebDomainUrl.trim();
    if (trimmed.isEmpty) return defaultWebDomainUrl;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null ||
        !(parsed.scheme == 'https' || parsed.scheme == 'http') ||
        parsed.host.isEmpty) {
      return defaultWebDomainUrl;
    }
    return _normalizeBaseUrl(trimmed);
  }

  static String resolveSupabaseUrl() {
    final trimmed = _envSupabaseUrl.trim();
    if (trimmed.isEmpty) return defaultSupabaseUrl;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || parsed.scheme != 'https' || parsed.host.isEmpty) {
      return defaultSupabaseUrl;
    }
    return _normalizeBaseUrl(trimmed);
  }

  static String resolveSupabasePublishableKey() {
    final trimmed = _envSupabasePublishableKey.trim();
    return trimmed.isNotEmpty ? trimmed : defaultSupabasePublishableKey;
  }

  static String resolveAuthBridgeUrl() {
    final trimmed = _envAuthBridgeUrl.trim();
    if (trimmed.isEmpty) return '';
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null ||
        !(parsed.scheme == 'https' || parsed.scheme == 'http') ||
        parsed.host.isEmpty) {
      return '';
    }
    return _normalizeBaseUrl(trimmed);
  }

  static SkiftAppConfig initial() {
    return SkiftAppConfig(
      apiBaseUrl: defaultBaseUrlForCurrentPlatform(),
      apiKey: _envApiKey,
      buyMeACoffeeUrl: resolveBuyMeACoffeeUrl(),
      webDomainUrl: resolveWebDomainUrl(),
      authBridgeUrl: resolveAuthBridgeUrl(),
      supabaseUrl: resolveSupabaseUrl(),
      supabasePublishableKey: resolveSupabasePublishableKey(),
    );
  }

  SkiftAppConfig copyWith({
    String? apiBaseUrl,
    String? apiKey,
    String? deviceUid,
    String? buyMeACoffeeUrl,
    String? webDomainUrl,
    String? authBridgeUrl,
    String? supabaseUrl,
    String? supabasePublishableKey,
  }) {
    return SkiftAppConfig(
      apiBaseUrl: apiBaseUrl != null
          ? _normalizeBaseUrl(apiBaseUrl)
          : this.apiBaseUrl,
      apiKey: apiKey ?? this.apiKey,
      deviceUid: deviceUid ?? this.deviceUid,
      buyMeACoffeeUrl: buyMeACoffeeUrl ?? this.buyMeACoffeeUrl,
      webDomainUrl: webDomainUrl != null
          ? _normalizeBaseUrl(webDomainUrl)
          : this.webDomainUrl,
      authBridgeUrl: authBridgeUrl != null
          ? (authBridgeUrl.trim().isEmpty
              ? ''
              : _normalizeBaseUrl(authBridgeUrl))
          : this.authBridgeUrl,
      supabaseUrl: supabaseUrl != null
          ? _normalizeBaseUrl(supabaseUrl)
          : this.supabaseUrl,
      supabasePublishableKey:
          supabasePublishableKey ?? this.supabasePublishableKey,
    );
  }

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'http://127.0.0.1/Larrbi-App/Larrbi%20Web';
    }
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }
}
