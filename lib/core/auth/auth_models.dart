import 'dart:convert';

/// Supported authentication providers in Skift Mobile.
enum AuthProviderType {
  email,
  google,
  facebook,
  spotify;

  String get id => name;

  String get displayName => switch (this) {
        AuthProviderType.email => 'Email',
        AuthProviderType.google => 'Google',
        AuthProviderType.facebook => 'Facebook',
        AuthProviderType.spotify => 'Spotify',
      };

  String get badgeLabel => switch (this) {
        AuthProviderType.email => 'CLOUD',
        AuthProviderType.google => 'GOOGLE',
        AuthProviderType.facebook => 'FACEBOOK',
        AuthProviderType.spotify => 'SPOTIFY',
      };

  static AuthProviderType fromId(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final value in AuthProviderType.values) {
      if (value.name == normalized) return value;
    }
    return AuthProviderType.email;
  }
}

/// Origin / sync status of the currently signed-in account.
enum AccountSyncMode {
  localVault,
  oauthDirect,
  cloudSynced;

  String get label => switch (this) {
        AccountSyncMode.localVault => 'LOCAL CRATE',
        AccountSyncMode.oauthDirect => 'OAUTH CONNECTED',
        AccountSyncMode.cloudSynced => 'CLOUD SYNCED',
      };

  static AccountSyncMode fromId(String? raw) {
    final normalized = (raw ?? '').trim();
    for (final value in AccountSyncMode.values) {
      if (value.name == normalized) return value;
    }
    return AccountSyncMode.localVault;
  }
}

/// Signed-in Skift user profile.
class SkiftUser {
  const SkiftUser({
    required this.id,
    required this.displayName,
    required this.email,
    required this.provider,
    required this.createdAt,
    required this.lastLoginAt,
    this.firstName = '',
    this.lastName = '',
    this.avatarUrl,
    this.providerUserId,
    this.isVerified = false,
    this.syncMode = AccountSyncMode.localVault,
  });

  final String id;
  final String displayName;
  final String firstName;
  final String lastName;
  final String email;
  final String? avatarUrl;
  final AuthProviderType provider;
  final String? providerUserId;
  final bool isVerified;
  final DateTime createdAt;
  final DateTime lastLoginAt;
  final AccountSyncMode syncMode;

  /// Two-character uppercase monogram derived from display name or email.
  String get initials {
    final cleaned = displayName.trim();
    if (cleaned.isNotEmpty) {
      final parts = cleaned
          .split(RegExp(r'\s+'))
          .where((p) => p.isNotEmpty)
          .toList();
      if (parts.length >= 2) {
        return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
      }
      if (parts.first.length >= 2) {
        return parts.first.substring(0, 2).toUpperCase();
      }
      return parts.first[0].toUpperCase();
    }
    final mail = email.trim();
    if (mail.isNotEmpty) {
      return mail[0].toUpperCase();
    }
    return 'LB';
  }

  SkiftUser copyWith({
    String? id,
    String? displayName,
    String? firstName,
    String? lastName,
    String? email,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    AuthProviderType? provider,
    String? providerUserId,
    bool? isVerified,
    DateTime? createdAt,
    DateTime? lastLoginAt,
    AccountSyncMode? syncMode,
  }) {
    return SkiftUser(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
      provider: provider ?? this.provider,
      providerUserId: providerUserId ?? this.providerUserId,
      isVerified: isVerified ?? this.isVerified,
      createdAt: createdAt ?? this.createdAt,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      syncMode: syncMode ?? this.syncMode,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'displayName': displayName,
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'avatarUrl': avatarUrl,
        'provider': provider.id,
        'providerUserId': providerUserId,
        'isVerified': isVerified,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'lastLoginAt': lastLoginAt.toUtc().toIso8601String(),
        'syncMode': syncMode.name,
      };

  static SkiftUser? tryFromJson(dynamic raw) {
    if (raw is! Map) return null;
    final id = (raw['id'] ?? '').toString().trim();
    final email = (raw['email'] ?? '').toString().trim();
    if (id.isEmpty || email.isEmpty) return null;
    final displayName = (raw['displayName'] ?? '').toString().trim();
    final avatarRaw = (raw['avatarUrl'] ?? '').toString().trim();
    final providerUserRaw = (raw['providerUserId'] ?? '').toString().trim();
    return SkiftUser(
      id: id,
      displayName: displayName.isNotEmpty ? displayName : email.split('@').first,
      firstName: (raw['firstName'] ?? '').toString().trim(),
      lastName: (raw['lastName'] ?? '').toString().trim(),
      email: email,
      avatarUrl: avatarRaw.isNotEmpty ? avatarRaw : null,
      provider: AuthProviderType.fromId(raw['provider']?.toString()),
      providerUserId: providerUserRaw.isNotEmpty ? providerUserRaw : null,
      isVerified: raw['isVerified'] == true,
      createdAt: DateTime.tryParse((raw['createdAt'] ?? '').toString()) ??
          DateTime.now().toUtc(),
      lastLoginAt: DateTime.tryParse((raw['lastLoginAt'] ?? '').toString()) ??
          DateTime.now().toUtc(),
      syncMode: AccountSyncMode.fromId(raw['syncMode']?.toString()),
    );
  }
}

/// Active authenticated session stored securely on-device.
class AuthSession {
  const AuthSession({
    required this.user,
    required this.accessToken,
    required this.signedInAt,
    this.refreshToken,
    this.idToken,
    this.expiresAt,
  });

  final SkiftUser user;
  final String accessToken;
  final String? refreshToken;
  final String? idToken;
  final DateTime signedInAt;
  final DateTime? expiresAt;

  bool get isExpired =>
      expiresAt != null && DateTime.now().toUtc().isAfter(expiresAt!);

  AuthSession copyWith({
    SkiftUser? user,
    String? accessToken,
    String? refreshToken,
    String? idToken,
    DateTime? signedInAt,
    DateTime? expiresAt,
  }) {
    return AuthSession(
      user: user ?? this.user,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      idToken: idToken ?? this.idToken,
      signedInAt: signedInAt ?? this.signedInAt,
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'user': user.toJson(),
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'signedInAt': signedInAt.toUtc().toIso8601String(),
        'expiresAt': expiresAt?.toUtc().toIso8601String(),
      };

  String toJsonString() => jsonEncode(toJson());

  static AuthSession? tryFromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final user = SkiftUser.tryFromJson(decoded['user']);
      final token = (decoded['accessToken'] ?? '').toString().trim();
      if (user == null || token.isEmpty) return null;
      final refreshRaw = (decoded['refreshToken'] ?? '').toString().trim();
      return AuthSession(
        user: user,
        accessToken: token,
        refreshToken: refreshRaw.isNotEmpty ? refreshRaw : null,
        signedInAt:
            DateTime.tryParse((decoded['signedInAt'] ?? '').toString()) ??
                DateTime.now().toUtc(),
        expiresAt: decoded['expiresAt'] != null
            ? DateTime.tryParse(decoded['expiresAt'].toString())
            : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Pending Facebook account-linking challenge returned when the Facebook
/// account's email already belongs to an existing Skift account that hasn't
/// been linked to Facebook yet.
class PendingFacebookLink {
  const PendingFacebookLink({
    required this.linkToken,
    required this.email,
    required this.displayName,
    this.avatarUrl,
    this.emailMissing = false,
  });

  final String linkToken;
  final String email;
  final String displayName;
  final String? avatarUrl;
  final bool emailMissing;
}

/// Reactive authentication state exposed to the UI via Riverpod.
class AuthState {
  const AuthState({
    this.session,
    this.isHydrated = false,
    this.isLoading = false,
    this.activeProviderLoading,
    this.pendingFacebookLink,
    this.errorMessage,
    this.infoMessage,
  });

  final AuthSession? session;
  final bool isHydrated;
  final bool isLoading;
  final AuthProviderType? activeProviderLoading;
  final PendingFacebookLink? pendingFacebookLink;
  final String? errorMessage;
  final String? infoMessage;

  bool get isAuthenticated => session != null;
  SkiftUser? get user => session?.user;

  AuthState copyWith({
    AuthSession? session,
    bool clearSession = false,
    bool? isHydrated,
    bool? isLoading,
    AuthProviderType? activeProviderLoading,
    bool clearActiveProviderLoading = false,
    PendingFacebookLink? pendingFacebookLink,
    bool clearPendingFacebookLink = false,
    String? errorMessage,
    bool clearError = false,
    String? infoMessage,
    bool clearInfo = false,
  }) {
    return AuthState(
      session: clearSession ? null : (session ?? this.session),
      isHydrated: isHydrated ?? this.isHydrated,
      isLoading: isLoading ?? this.isLoading,
      activeProviderLoading: clearActiveProviderLoading
          ? null
          : (activeProviderLoading ?? this.activeProviderLoading),
      pendingFacebookLink: clearPendingFacebookLink
          ? null
          : (pendingFacebookLink ?? this.pendingFacebookLink),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
    );
  }
}

/// Structured exception thrown by authentication & OAuth operations.
class SkiftAuthException implements Exception {
  const SkiftAuthException(
    this.message, {
    this.code = 'auth_error',
    this.isCancelled = false,
  });

  final String message;
  final String code;
  final bool isCancelled;

  @override
  String toString() => 'SkiftAuthException($code): $message';
}

/// Thrown when Facebook OAuth detects an existing Skift account with the same
/// email and requires the user to confirm their Skift password to link it.
class FacebookAccountLinkRequiredException extends SkiftAuthException {
  const FacebookAccountLinkRequiredException(this.pendingLink)
      : super(
          'An account with this email already exists. Confirm your Skift password to connect Facebook.',
          code: 'facebook_link_required',
        );

  final PendingFacebookLink pendingLink;
}
