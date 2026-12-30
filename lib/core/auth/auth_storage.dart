import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_models.dart';
import 'social_oauth_service.dart';

/// Persisted record for a locally registered email/password account.
class StoredLocalAccount {
  const StoredLocalAccount({
    required this.id,
    required this.displayName,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.saltHex,
    required this.passwordHash,
    required this.createdAt,
    required this.lastLoginAt,
    this.avatarUrl,
    this.iterations = 12000,
  });

  final String id;
  final String displayName;
  final String firstName;
  final String lastName;
  final String email;
  final String? avatarUrl;
  final String saltHex;
  final String passwordHash;
  final int iterations;
  final DateTime createdAt;
  final DateTime lastLoginAt;

  StoredLocalAccount copyWith({
    String? displayName,
    String? firstName,
    String? lastName,
    String? email,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    String? saltHex,
    String? passwordHash,
    int? iterations,
    DateTime? lastLoginAt,
  }) {
    return StoredLocalAccount(
      id: id,
      displayName: displayName ?? this.displayName,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
      saltHex: saltHex ?? this.saltHex,
      passwordHash: passwordHash ?? this.passwordHash,
      iterations: iterations ?? this.iterations,
      createdAt: createdAt,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'displayName': displayName,
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'avatarUrl': avatarUrl,
        'saltHex': saltHex,
        'passwordHash': passwordHash,
        'iterations': iterations,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'lastLoginAt': lastLoginAt.toUtc().toIso8601String(),
      };

  SkiftUser toUser({AccountSyncMode syncMode = AccountSyncMode.localVault}) {
    return SkiftUser(
      id: id,
      displayName: displayName,
      firstName: firstName,
      lastName: lastName,
      email: email,
      avatarUrl: avatarUrl,
      provider: AuthProviderType.email,
      isVerified: false,
      createdAt: createdAt,
      lastLoginAt: lastLoginAt,
      syncMode: syncMode,
    );
  }

  static StoredLocalAccount? tryFromJson(dynamic raw) {
    if (raw is! Map) return null;
    final id = (raw['id'] ?? '').toString().trim();
    final email = (raw['email'] ?? '').toString().trim().toLowerCase();
    final saltHex = (raw['saltHex'] ?? '').toString().trim();
    final passwordHash = (raw['passwordHash'] ?? '').toString().trim();
    if (id.isEmpty || email.isEmpty || saltHex.isEmpty || passwordHash.isEmpty) {
      return null;
    }
    final displayName = (raw['displayName'] ?? '').toString().trim();
    final avatarRaw = (raw['avatarUrl'] ?? '').toString().trim();
    final iterations = int.tryParse((raw['iterations'] ?? '').toString()) ?? 12000;
    return StoredLocalAccount(
      id: id,
      displayName: displayName.isNotEmpty ? displayName : email.split('@').first,
      firstName: (raw['firstName'] ?? '').toString().trim(),
      lastName: (raw['lastName'] ?? '').toString().trim(),
      email: email,
      avatarUrl: avatarRaw.isNotEmpty ? avatarRaw : null,
      saltHex: saltHex,
      passwordHash: passwordHash,
      iterations: iterations.clamp(1000, 200000),
      createdAt: DateTime.tryParse((raw['createdAt'] ?? '').toString()) ??
          DateTime.now().toUtc(),
      lastLoginAt: DateTime.tryParse((raw['lastLoginAt'] ?? '').toString()) ??
          DateTime.now().toUtc(),
    );
  }
}

/// Abstract key-value persistence layer for auth credentials and sessions.
abstract class AuthStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Production storage backed by [FlutterSecureStorage] with automatic
/// [SharedPreferences] fallback when native keychain/keystore is unavailable
/// (e.g., headless tests, restricted web iframes, or Linux desktop without secret-service).
class SecureAuthStorage implements AuthStorage {
  SecureAuthStorage({
    FlutterSecureStorage? secureStorage,
  }) : _secure = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _secure;
  final Map<String, String> _memoryFallback = <String, String>{};

  @override
  Future<String?> read(String key) async {
    try {
      final value = await _secure.read(key: key);
      if (value != null && value.isNotEmpty) {
        return value;
      }
    } catch (_) {
      // Fallback below.
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(key);
      if (value != null && value.isNotEmpty) {
        return value;
      }
    } catch (_) {
      // Fallback below.
    }
    return _memoryFallback[key];
  }

  @override
  Future<void> write(String key, String value) async {
    _memoryFallback[key] = value;
    var wroteSecure = false;
    try {
      await _secure.write(key: key, value: value);
      wroteSecure = true;
    } catch (_) {
      wroteSecure = false;
    }
    if (!wroteSecure) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(key, value);
      } catch (_) {
        // Memory fallback already updated.
      }
    }
  }

  @override
  Future<void> delete(String key) async {
    _memoryFallback.remove(key);
    try {
      await _secure.delete(key: key);
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (_) {}
  }
}

/// Deterministic in-memory storage for isolated unit and widget tests.
class InMemoryAuthStorage implements AuthStorage {
  final Map<String, String> _data = <String, String>{};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _data.remove(key);
  }
}

/// Typed helper around [AuthStorage] for sessions and local account vault.
class AuthVaultStore {
  AuthVaultStore(this._storage);

  static const String _kSessionKey = 'skift_auth_session_v1';
  static const String _kUsersKey = 'skift_auth_local_users_v1';
  static const String _kGoogleYouTubeTokenKey = 'skift_google_youtube_token_v1';

  final AuthStorage _storage;

  Future<AuthSession?> loadSession() async {
    final raw = await _storage.read(_kSessionKey);
    return AuthSession.tryFromJsonString(raw);
  }

  Future<void> saveSession(AuthSession session) async {
    await _storage.write(_kSessionKey, session.toJsonString());
  }

  // Direct OAuth has no Skift cloud profile. Keep the choice across sign-outs.
  String _avatarKey(SkiftUser user) =>
      'larrbi_avatar_v1_${user.provider.id}_${user.id}';

  Future<String?> loadPreset(SkiftUser user) => _storage.read(_avatarKey(user));

  Future<void> savePreset(SkiftUser user, String? uri) => uri == null
      ? _storage.delete(_avatarKey(user))
      : _storage.write(_avatarKey(user), uri);

  Future<void> clearSession() async {
    await _storage.delete(_kSessionKey);
  }

  Future<void> saveGoogleYouTubeToken(GoogleYouTubeToken token) async {
    await _storage.write(_kGoogleYouTubeTokenKey, token.toJsonString());
  }

  Future<Map<String, StoredLocalAccount>> loadLocalAccounts() async {
    final raw = await _storage.read(_kUsersKey);
    if (raw == null || raw.trim().isEmpty) {
      return <String, StoredLocalAccount>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, StoredLocalAccount>{};
      final accounts = <String, StoredLocalAccount>{};
      for (final entry in decoded.entries) {
        final account = StoredLocalAccount.tryFromJson(entry.value);
        if (account != null) {
          accounts[account.email.toLowerCase()] = account;
        }
      }
      return accounts;
    } catch (_) {
      return <String, StoredLocalAccount>{};
    }
  }

  Future<void> saveLocalAccounts(
    Map<String, StoredLocalAccount> accounts,
  ) async {
    final serialized = <String, dynamic>{
      for (final entry in accounts.entries)
        entry.key.toLowerCase(): entry.value.toJson(),
    };
    await _storage.write(_kUsersKey, jsonEncode(serialized));
  }
}
