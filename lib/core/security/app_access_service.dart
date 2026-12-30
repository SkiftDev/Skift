import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_models.dart';
import '../config/app_config.dart';
import 'device_identity_service.dart';

/// Runtime enforcement state of the remote beta kill switch and offline lease.
enum AppAccessStatus {
  checking,
  allowed,
  blocked,
}

/// Machine-readable reason explaining why access is currently allowed or blocked.
enum AppAccessReason {
  ok,
  offlineLeaseValid,
  appDisabled,
  betaExpired,
  updateRequired,
  loginRequired,
  deviceBanned,
  offlineUnverified,
  leaseExpired,
  clockTampered,
}

/// Immutable snapshot consumed by the root [SkiftApp] gate and lock screen.
class AppAccessState {
  const AppAccessState({
    required this.status,
    required this.reason,
    this.title = '',
    this.message = '',
    this.actionUrl = '',
    this.minBuildNumber = 1,
    this.isRefreshing = false,
    this.lastVerifiedAtUtc,
    this.leaseExpiresAtUtc,
    this.deviceUid = '',
  });

  const AppAccessState.checking({this.deviceUid = ''})
      : status = AppAccessStatus.checking,
        reason = AppAccessReason.ok,
        title = '',
        message = '',
        actionUrl = '',
        minBuildNumber = 1,
        isRefreshing = true,
        lastVerifiedAtUtc = null,
        leaseExpiresAtUtc = null;

  const AppAccessState.allowed({
    this.reason = AppAccessReason.ok,
    this.isRefreshing = false,
    this.minBuildNumber = 1,
    this.lastVerifiedAtUtc,
    this.leaseExpiresAtUtc,
    this.deviceUid = '',
  })  : status = AppAccessStatus.allowed,
        title = '',
        message = '',
        actionUrl = '';

  const AppAccessState.blocked({
    required this.reason,
    required this.title,
    required this.message,
    this.actionUrl = '',
    this.minBuildNumber = 1,
    this.isRefreshing = false,
    this.lastVerifiedAtUtc,
    this.leaseExpiresAtUtc,
    this.deviceUid = '',
  }) : status = AppAccessStatus.blocked;

  final AppAccessStatus status;
  final AppAccessReason reason;
  final String title;
  final String message;
  final String actionUrl;
  final int minBuildNumber;
  final bool isRefreshing;
  final DateTime? lastVerifiedAtUtc;
  final DateTime? leaseExpiresAtUtc;
  final String deviceUid;

  bool get isAllowed => status == AppAccessStatus.allowed;
  bool get isBlocked => status == AppAccessStatus.blocked;
  bool get isChecking => status == AppAccessStatus.checking;

  AppAccessState copyWith({
    AppAccessStatus? status,
    AppAccessReason? reason,
    String? title,
    String? message,
    String? actionUrl,
    int? minBuildNumber,
    bool? isRefreshing,
    DateTime? lastVerifiedAtUtc,
    DateTime? leaseExpiresAtUtc,
    String? deviceUid,
  }) {
    return AppAccessState(
      status: status ?? this.status,
      reason: reason ?? this.reason,
      title: title ?? this.title,
      message: message ?? this.message,
      actionUrl: actionUrl ?? this.actionUrl,
      minBuildNumber: minBuildNumber ?? this.minBuildNumber,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      lastVerifiedAtUtc: lastVerifiedAtUtc ?? this.lastVerifiedAtUtc,
      leaseExpiresAtUtc: leaseExpiresAtUtc ?? this.leaseExpiresAtUtc,
      deviceUid: deviceUid ?? this.deviceUid,
    );
  }
}

/// Persisted lease + sticky-lock record saved on device so offline / airplane
/// mode cannot bypass a kill switch or stretch access beyond the 24-hour lease.
class AppAccessLeaseRecord {
  const AppAccessLeaseRecord({
    this.stickyLocked = false,
    this.lockReason = 'app_disabled',
    this.lockTitle = '',
    this.lockMessage = '',
    this.actionUrl = '',
    this.minBuildNumber = 1,
    this.lastVerifiedServerUtcMs = 0,
    this.lastVerifiedDeviceUtcMs = 0,
    this.leaseHours = 24,
    this.lastVerifiedBuildNumber = 0,
  });

  final bool stickyLocked;
  final String lockReason;
  final String lockTitle;
  final String lockMessage;
  final String actionUrl;
  final int minBuildNumber;
  final int lastVerifiedServerUtcMs;
  final int lastVerifiedDeviceUtcMs;
  final int leaseHours;
  final int lastVerifiedBuildNumber;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'stickyLocked': stickyLocked,
        'lockReason': lockReason,
        'lockTitle': lockTitle,
        'lockMessage': lockMessage,
        'actionUrl': actionUrl,
        'minBuildNumber': minBuildNumber,
        'lastVerifiedServerUtcMs': lastVerifiedServerUtcMs,
        'lastVerifiedDeviceUtcMs': lastVerifiedDeviceUtcMs,
        'leaseHours': leaseHours,
        'lastVerifiedBuildNumber': lastVerifiedBuildNumber,
      };

  static AppAccessLeaseRecord? tryFromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return null;
    int readInt(String key, int fallback) {
      final v = json[key];
      if (v is int) return v;
      if (v is num) return v.round();
      if (v is String) return int.tryParse(v) ?? fallback;
      return fallback;
    }

    return AppAccessLeaseRecord(
      stickyLocked: json['stickyLocked'] == true,
      lockReason: (json['lockReason'] ?? 'app_disabled').toString(),
      lockTitle: (json['lockTitle'] ?? '').toString(),
      lockMessage: (json['lockMessage'] ?? '').toString(),
      actionUrl: (json['actionUrl'] ?? '').toString(),
      minBuildNumber: readInt('minBuildNumber', 1),
      lastVerifiedServerUtcMs: readInt('lastVerifiedServerUtcMs', 0),
      lastVerifiedDeviceUtcMs: readInt('lastVerifiedDeviceUtcMs', 0),
      leaseHours: readInt('leaseHours', 24).clamp(1, 168),
      lastVerifiedBuildNumber: readInt('lastVerifiedBuildNumber', 0),
    );
  }
}

/// Abstract key-value persistence layer for access leases and device UID.
abstract class AppAccessStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

/// Keystore-backed storage with `SharedPreferences` fallback for headless tests
/// or platforms where secure storage is unavailable.
class SecureAppAccessStorage implements AppAccessStorage {
  SecureAppAccessStorage({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _secureStorage;

  @override
  Future<String?> read(String key) async {
    try {
      final secure = await _secureStorage.read(key: key);
      if (secure != null && secure.isNotEmpty) return secure;
    } catch (_) {
      // Fallback to SharedPreferences on unsupported platforms / tests.
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _secureStorage.write(key: key, value: value);
    } catch (_) {
      // Ignore keystore write failures in headless environments.
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (_) {}
  }
}

/// Remote beta kill-switch and 24-hour offline lease verifier backed by
/// Supabase `public.check_app_access(p_platform, p_build_number, p_device_uid)`.
///
/// Works identically for **local / guest mode** (no account required, using the
/// Supabase publishable `apikey`) and authenticated sessions.
class AppAccessService {
  AppAccessService({
    required SkiftAppConfig config,
    Dio? dio,
    AppAccessStorage? storage,
    HardwareDeviceIdentitySource? hardwareIdentitySource,
    DateTime Function()? nowUtc,
    int? buildNumber,
    String? platformName,
  })  : _config = config,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 7),
                receiveTimeout: const Duration(seconds: 9),
                headers: const <String, dynamic>{
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
              ),
            ),
        _storage = storage ?? SecureAppAccessStorage(),
        _hardwareIdentitySource = hardwareIdentitySource ??
            const MethodChannelHardwareDeviceIdentitySource(),
        _nowUtc = nowUtc ?? (() => DateTime.now().toUtc()),
        _buildNumber = buildNumber ?? SkiftAppConfig.appBuildNumber,
        _platformName = platformName ?? _detectPlatformName();

  static const String storageLeaseKey = 'skift_access_lease_v1';
  static const String storageDeviceUidKey = 'skift_access_device_uid_v1';
  static const String storageDeviceLinkedKey = 'skift_device_identity_linked_v1';
  static const Duration defaultLeaseDuration = Duration(hours: 24);
  static const Duration maxAllowedClockRollback = Duration(minutes: 5);

  final SkiftAppConfig _config;
  final Dio _dio;
  final AppAccessStorage _storage;
  final HardwareDeviceIdentitySource _hardwareIdentitySource;
  final DateTime Function() _nowUtc;
  final int _buildNumber;
  final String _platformName;

  String? _cachedDeviceUid;
  Future<String>? _pendingDeviceUidFuture;

  static String _detectPlatformName() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'fuchsia',
    };
  }

  /// Returns a hardware/OS-anchored persistent device UID that survives
  /// clearing app data and app reinstalls (Android Widevine DRM + SSAID,
  /// iOS Keychain, Windows MachineGuid).
  ///
  /// When upgrading from an older random `lrb_<hex>` UID or recovering after
  /// clearing app data, automatically calls `public.link_device_identity` so
  /// server-side device credits and free credit code redemptions stay linked
  /// to the same physical device.
  Future<String> getOrCreateDeviceUid() {
    final cached = _cachedDeviceUid;
    if (cached != null && cached.isNotEmpty) {
      return Future<String>.value(cached);
    }
    final inFlight = _pendingDeviceUidFuture;
    if (inFlight != null) {
      return inFlight;
    }
    final future = _resolveDeviceUid().whenComplete(() {
      _pendingDeviceUidFuture = null;
    });
    _pendingDeviceUidFuture = future;
    return future;
  }

  Future<String> _resolveDeviceUid() async {
    final existing = (await _storage.read(storageDeviceUidKey) ?? '').trim();
    final hardware = await _hardwareIdentitySource.readHardwareIdentity();

    if (hardware != null && hardware.isValid) {
      var resolvedUid = hardware.canonicalDeviceUid.trim();
      final legacyUid =
          (existing.isNotEmpty && existing != resolvedUid) ? existing : null;
      final linkedMarker =
          (await _storage.read(storageDeviceLinkedKey) ?? '').trim();

      final shouldSyncLink = _config.isSupabaseConfigured &&
          (legacyUid != null ||
              existing.isEmpty ||
              linkedMarker != resolvedUid);

      if (shouldSyncLink) {
        final serverResolved = await _syncDeviceIdentityLink(
          canonicalDeviceUid: resolvedUid,
          legacyDeviceUid: legacyUid,
          anchors: hardware.anchors,
        );
        if (serverResolved != null &&
            serverResolved.length >= 6 &&
            serverResolved.length <= 128) {
          resolvedUid = serverResolved;
          await _storage.write(storageDeviceLinkedKey, resolvedUid);
        }
      }

      if (existing != resolvedUid) {
        await _storage.write(storageDeviceUidKey, resolvedUid);
      }
      _cachedDeviceUid = resolvedUid;
      return resolvedUid;
    }

    if (existing.isNotEmpty) {
      _cachedDeviceUid = existing;
      return existing;
    }
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final generated = 'lrb_$hex';
    await _storage.write(storageDeviceUidKey, generated);
    _cachedDeviceUid = generated;
    return generated;
  }

  Future<String?> _syncDeviceIdentityLink({
    required String canonicalDeviceUid,
    required String? legacyDeviceUid,
    required List<String> anchors,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        '${_config.supabaseUrl}/rest/v1/rpc/link_device_identity',
        data: <String, dynamic>{
          'p_canonical_device_uid': canonicalDeviceUid,
          if (legacyDeviceUid != null && legacyDeviceUid.length >= 6)
            'p_legacy_device_uid': legacyDeviceUid,
          'p_anchors': anchors,
        },
        options: Options(
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          headers: <String, dynamic>{
            'apikey': _config.supabasePublishableKey,
            'Authorization': 'Bearer ${_config.supabasePublishableKey}',
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        return null;
      }
      final data = response.data;
      Map<String, dynamic>? map;
      if (data is Map<String, dynamic>) {
        map = data;
      } else if (data is Map) {
        map = Map<String, dynamic>.from(data);
      } else if (data is String && data.trim().isNotEmpty) {
        final decoded = jsonDecode(data);
        if (decoded is Map) {
          map = Map<String, dynamic>.from(decoded);
        }
      }
      if (map == null || map['ok'] != true) {
        return null;
      }
      final resolved = (map['resolved_device_uid'] ?? '').toString().trim();
      return resolved.isNotEmpty ? resolved : canonicalDeviceUid;
    } catch (_) {
      return null;
    }
  }

  Future<AppAccessLeaseRecord?> loadCachedLease() async {
    final raw = await _storage.read(storageLeaseKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppAccessLeaseRecord.tryFromJson(decoded);
      }
      if (decoded is Map) {
        return AppAccessLeaseRecord.tryFromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    return null;
  }

  Future<void> _saveLease(AppAccessLeaseRecord record) async {
    await _storage.write(storageLeaseKey, jsonEncode(record.toJson()));
  }

  /// Evaluates the locally cached lease/sticky-lock synchronously from storage
  /// (used both for fast startup and as fallback when Supabase is unreachable).
  AppAccessState evaluateOfflineFallback(
    AppAccessLeaseRecord? cached, {
    required String deviceUid,
  }) {
    if (cached == null) {
      return AppAccessState.blocked(
        reason: AppAccessReason.offlineUnverified,
        title: 'Verification Required',
        message:
            'Connect to the internet to verify Skift beta access before using the app.',
        deviceUid: deviceUid,
      );
    }

    final lastVerifiedAt = cached.lastVerifiedDeviceUtcMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(
            cached.lastVerifiedDeviceUtcMs,
            isUtc: true,
          )
        : null;

    // Sticky lock ALWAYS wins offline — user cannot bypass a kill switch by
    // enabling Airplane Mode after the app received a lock signal.
    if (cached.stickyLocked) {
      final parsedReason = parseReason(cached.lockReason);
      return AppAccessState.blocked(
        reason: parsedReason,
        title: cached.lockTitle.isNotEmpty
            ? cached.lockTitle
            : defaultTitleFor(parsedReason),
        message: cached.lockMessage.isNotEmpty
            ? cached.lockMessage
            : defaultMessageFor(parsedReason),
        actionUrl: cached.actionUrl,
        minBuildNumber: cached.minBuildNumber,
        lastVerifiedAtUtc: lastVerifiedAt,
        deviceUid: deviceUid,
      );
    }

    if (cached.lastVerifiedDeviceUtcMs <= 0) {
      return AppAccessState.blocked(
        reason: AppAccessReason.offlineUnverified,
        title: 'Verification Required',
        message:
            'Connect to the internet to verify Skift beta access before using the app.',
        deviceUid: deviceUid,
      );
    }

    // Re-check cached minBuildNumber locally too.
    if (_buildNumber < cached.minBuildNumber) {
      return AppAccessState.blocked(
        reason: AppAccessReason.updateRequired,
        title: 'Update Required',
        message:
            'This beta build is no longer supported. Please install the latest version of Skift.',
        actionUrl: cached.actionUrl,
        minBuildNumber: cached.minBuildNumber,
        lastVerifiedAtUtc: lastVerifiedAt,
        deviceUid: deviceUid,
      );
    }

    final nowMs = _nowUtc().millisecondsSinceEpoch;
    final elapsedMs = nowMs - cached.lastVerifiedDeviceUtcMs;

    // Anti-clock-rollback guard: if user sets device date backwards past the
    // last verified timestamp (-5 min drift tolerance), invalidate the lease.
    if (elapsedMs < -maxAllowedClockRollback.inMilliseconds) {
      return AppAccessState.blocked(
        reason: AppAccessReason.clockTampered,
        title: 'Clock Verification Failed',
        message:
            'Your device clock appears out of sync. Enable automatic date & time and reconnect to verify access.',
        lastVerifiedAtUtc: lastVerifiedAt,
        deviceUid: deviceUid,
      );
    }

    final leaseDuration = Duration(hours: cached.leaseHours.clamp(1, 168));
    final expiresAt = DateTime.fromMillisecondsSinceEpoch(
      cached.lastVerifiedDeviceUtcMs + leaseDuration.inMilliseconds,
      isUtc: true,
    );

    if (elapsedMs > leaseDuration.inMilliseconds) {
      return AppAccessState.blocked(
        reason: AppAccessReason.leaseExpired,
        title: 'Connection Required',
        message:
            'Your offline beta lease (${cached.leaseHours}h) has expired. Reconnect to the internet to continue using Skift.',
        lastVerifiedAtUtc: lastVerifiedAt,
        leaseExpiresAtUtc: expiresAt,
        deviceUid: deviceUid,
      );
    }

    return AppAccessState.allowed(
      reason: AppAccessReason.offlineLeaseValid,
      minBuildNumber: cached.minBuildNumber,
      lastVerifiedAtUtc: lastVerifiedAt,
      leaseExpiresAtUtc: expiresAt,
      deviceUid: deviceUid,
    );
  }

  /// Instant zero-network startup check called in `main.dart` before `runApp()`:
  /// - Reads only the cached local lease (0 ms network) so Frame 1 renders
  ///   immediately.
  /// - If the device is sticky-locked, returns `blocked` immediately.
  /// - If a valid local lease exists, returns `allowed` immediately while
  ///   [AppAccessController] refreshes live in the background right after Frame 1.
  /// - If no lease exists yet (fresh install), returns `checking` so Frame 1
  ///   draws immediately while [AppAccessController] completes live verification.
  Future<AppAccessState> evaluateStartupAccess({
    AuthSession? session,
  }) async {
    final cached = await loadCachedLease();
    if (cached != null) {
      final offline = evaluateOfflineFallback(cached, deviceUid: '');
      if (offline.isBlocked && cached.stickyLocked) {
        return offline;
      }
      if (!offline.isBlocked) {
        return offline;
      }
    }
    return const AppAccessState.checking();
  }

  /// Queries Supabase `check_app_access` (works in guest/local mode with the
  /// publishable `apikey` and with user JWT when signed in), updates the
  /// sticky lock / 24h lease, and falls back to [evaluateOfflineFallback] if
  /// offline or unreachable.
  Future<AppAccessState> verifyAccess({
    AuthSession? session,
  }) async {
    final deviceUid = await getOrCreateDeviceUid();
    final cached = await loadCachedLease();

    if (!_config.isSupabaseConfigured) {
      return evaluateOfflineFallback(cached, deviceUid: deviceUid);
    }

    final userJwt = _extractCloudJwt(session);
    try {
      final payload = await _callCheckAccessRpc(
        deviceUid: deviceUid,
        accessToken: userJwt,
      );
      if (payload != null) {
        return await _applyRemotePayload(
          payload,
          deviceUid: deviceUid,
          previousCached: cached,
        );
      }
    } catch (_) {
      // Network/timeout/5xx error -> fall through to offline lease evaluation.
    }

    return evaluateOfflineFallback(cached, deviceUid: deviceUid);
  }

  String? _extractCloudJwt(AuthSession? session) {
    if (session == null) return null;
    if (session.user.syncMode != AccountSyncMode.cloudSynced) return null;
    final token = session.accessToken.trim();
    if (token.isEmpty || token.startsWith('skift_local_')) return null;
    return token;
  }

  Future<Map<String, dynamic>?> _callCheckAccessRpc({
    required String deviceUid,
    String? accessToken,
  }) async {
    final url = '${_config.supabaseUrl}/rest/v1/rpc/check_app_access';
    final body = <String, dynamic>{
      'p_platform': _platformName,
      'p_build_number': _buildNumber,
      'p_device_uid': deviceUid,
    };

    Future<Response<dynamic>> postWith(String? token) {
      final headers = <String, dynamic>{
        'apikey': _config.supabasePublishableKey,
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Cache-Control': 'no-cache, no-store',
        'Pragma': 'no-cache',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };
      return _dio.post<dynamic>(
        url,
        data: body,
        options: Options(
          headers: headers,
          validateStatus: (status) => status != null && status < 500,
        ),
      );
    }

    var response = await postWith(accessToken);
    // If an expired/invalid user JWT caused 401/403, retry once anonymously
    // so guest-accessible beta installs do not falsely fail on a stale token.
    if ((response.statusCode == 401 || response.statusCode == 403) &&
        accessToken != null &&
        accessToken.isNotEmpty) {
      response = await postWith(null);
    }

    if (response.statusCode != 200) {
      return null;
    }

    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<AppAccessState> _applyRemotePayload(
    Map<String, dynamic> payload, {
    required String deviceUid,
    AppAccessLeaseRecord? previousCached,
  }) async {
    final allowed = payload['allowed'] == true;
    final rawReason = (payload['reason'] ?? (allowed ? 'ok' : 'app_disabled'))
        .toString()
        .trim();
    final reason = parseReason(rawReason);
    final title = (payload['title'] ?? '').toString().trim();
    final message = (payload['message'] ?? '').toString().trim();
    final actionUrl = (payload['action_url'] ?? '').toString().trim();
    final minBuild = _asInt(payload['min_build_number'], fallback: 1);
    final leaseHours = _asInt(
      payload['lease_hours'],
      fallback: defaultLeaseDuration.inHours,
    ).clamp(1, 168);
    final nowUtc = _nowUtc();
    final nowMs = nowUtc.millisecondsSinceEpoch;
    final serverTime =
        DateTime.tryParse((payload['server_time'] ?? '').toString())?.toUtc();
    final serverMs = serverTime?.millisecondsSinceEpoch ?? nowMs;

    if (allowed) {
      final nextRecord = AppAccessLeaseRecord(
        stickyLocked: false,
        lockReason: rawReason,
        minBuildNumber: minBuild,
        lastVerifiedServerUtcMs: serverMs,
        lastVerifiedDeviceUtcMs: nowMs,
        leaseHours: leaseHours,
        lastVerifiedBuildNumber: _buildNumber,
      );
      await _saveLease(nextRecord);
      return AppAccessState.allowed(
        reason: AppAccessReason.ok,
        minBuildNumber: minBuild,
        lastVerifiedAtUtc: nowUtc,
        leaseExpiresAtUtc: nowUtc.add(Duration(hours: leaseHours)),
        deviceUid: deviceUid,
      );
    }

    // Blocked by remote server -> persist STICKY LOCK so going offline cannot
    // re-open the app until the server explicitly allows access again.
    final resolvedTitle =
        title.isNotEmpty ? title : defaultTitleFor(reason);
    final resolvedMessage =
        message.isNotEmpty ? message : defaultMessageFor(reason);
    final lockedRecord = AppAccessLeaseRecord(
      stickyLocked: true,
      lockReason: rawReason,
      lockTitle: resolvedTitle,
      lockMessage: resolvedMessage,
      actionUrl: actionUrl,
      minBuildNumber: minBuild,
      lastVerifiedServerUtcMs: serverMs,
      lastVerifiedDeviceUtcMs: previousCached?.lastVerifiedDeviceUtcMs ?? 0,
      leaseHours: leaseHours,
      lastVerifiedBuildNumber: _buildNumber,
    );
    await _saveLease(lockedRecord);

    return AppAccessState.blocked(
      reason: reason,
      title: resolvedTitle,
      message: resolvedMessage,
      actionUrl: actionUrl,
      minBuildNumber: minBuild,
      lastVerifiedAtUtc: nowUtc,
      deviceUid: deviceUid,
    );
  }

  static int _asInt(Object? value, {required int fallback}) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  static AppAccessReason parseReason(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'ok' => AppAccessReason.ok,
      'offline_lease_valid' => AppAccessReason.offlineLeaseValid,
      'beta_expired' => AppAccessReason.betaExpired,
      'update_required' => AppAccessReason.updateRequired,
      'login_required' => AppAccessReason.loginRequired,
      'device_banned' => AppAccessReason.deviceBanned,
      'offline_unverified' => AppAccessReason.offlineUnverified,
      'lease_expired' => AppAccessReason.leaseExpired,
      'clock_tampered' => AppAccessReason.clockTampered,
      _ => AppAccessReason.appDisabled,
    };
  }

  static String defaultTitleFor(AppAccessReason reason) {
    return switch (reason) {
      AppAccessReason.appDisabled => 'Skift Beta is Closed',
      AppAccessReason.betaExpired => 'Beta Period Ended',
      AppAccessReason.updateRequired => 'Update Required',
      AppAccessReason.loginRequired => 'Sign In Required',
      AppAccessReason.deviceBanned => 'Access Restricted',
      AppAccessReason.offlineUnverified => 'Verification Required',
      AppAccessReason.leaseExpired => 'Connection Required',
      AppAccessReason.clockTampered => 'Clock Verification Failed',
      _ => 'Access Unavailable',
    };
  }

  static String defaultMessageFor(AppAccessReason reason) {
    return switch (reason) {
      AppAccessReason.appDisabled =>
        'Public beta access is currently paused. Thank you for testing Skift.',
      AppAccessReason.betaExpired =>
        'This beta testing period has ended. Thank you for trying Skift.',
      AppAccessReason.updateRequired =>
        'This beta build is no longer supported. Please install the latest version of Skift.',
      AppAccessReason.loginRequired =>
        'Guest and local mode are currently disabled. Sign in with an authorized account to continue.',
      AppAccessReason.deviceBanned =>
        'This device has been restricted from accessing Skift.',
      AppAccessReason.offlineUnverified =>
        'Connect to the internet to verify Skift beta access before using the app.',
      AppAccessReason.leaseExpired =>
        'Your offline beta lease has expired. Reconnect to the internet to verify access.',
      AppAccessReason.clockTampered =>
        'Your device clock appears out of sync. Enable automatic date & time and reconnect.',
      _ => 'Access is currently unavailable.',
    };
  }
}
