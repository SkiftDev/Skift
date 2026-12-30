import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/spatial_stream_policy.dart';
import '../network/http_addon_client.dart';

const String _kHttpAddonsKey = 'skift_http_addons_v1';
const String _kBuiltInTogglesKey = 'skift_builtin_provider_toggles_v1';
const String _kPreferLosslessYtKey = 'skift_ext_prefer_lossless_yt_v1';
const String _kYtMusicEnabledKey = 'skift_ext_ytmusic_enabled_v1';
const String _kSpatialStreamModeKey = 'skift_spatial_stream_mode_v1';

/// Metadata for a provider already built into Skift by default.
class BuiltInProviderSpec {
  const BuiltInProviderSpec({
    required this.id,
    required this.name,
    required this.formatBadge,
    required this.role,
    required this.group,
    required this.accentArgb,
    this.toggleable = true,
  });

  final String id;
  final String name;
  final String formatBadge;
  final String role;
  final String group; // 'audio' or 'sync'
  final int accentArgb;
  final bool toggleable;
}

/// Real active default providers wired directly into Skift's codebase.
const List<BuiltInProviderSpec> kSkiftDefaultProviders = [
  BuiltInProviderSpec(
    id: 'ytmusic',
    name: 'YouTube Music',
    formatBadge: 'OPUS / AAC',
    role: 'Primary search, streaming & highest-quality fallback',
    group: 'audio',
    accentArgb: 0xFFFF5A52,
  ),
  BuiltInProviderSpec(
    id: 'tidal',
    name: 'Tidal',
    formatBadge: '24-BIT FLAC',
    role: 'Hi-Res & CD lossless DASH/MPD streams',
    group: 'audio',
    accentArgb: 0xFFEBDDC3,
  ),
  BuiltInProviderSpec(
    id: 'arcod',
    name: 'Qobuz (Arcod)',
    formatBadge: '24-BIT FLAC',
    role: 'Hi-Res & CD lossless FLAC streams',
    group: 'audio',
    accentArgb: 0xFF56B7FF,
  ),
  BuiltInProviderSpec(
    id: 'monochrome',
    name: 'Monochrome',
    formatBadge: 'FLAC',
    role: '16/24-bit lossless FLAC streams',
    group: 'audio',
    accentArgb: 0xFFD6DAE3,
  ),
  BuiltInProviderSpec(
    id: 'kuwo',
    name: 'Kuwo Music',
    formatBadge: 'FLAC',
    role: 'Lossless FLAC fallback provider',
    group: 'audio',
    accentArgb: 0xFFFFC14D,
  ),
  BuiltInProviderSpec(
    id: 'jiosaavn',
    name: 'JioSaavn',
    formatBadge: '320K AAC',
    role: 'Studio 320 kbps HQ AAC tier',
    group: 'audio',
    accentArgb: 0xFF2BC5B4,
  ),
  BuiltInProviderSpec(
    id: 'soundcloud',
    name: 'SoundCloud',
    formatBadge: 'STREAM',
    role: 'Direct streaming & discovery',
    group: 'sync',
    accentArgb: 0xFFFF7A2F,
    toggleable: false,
  ),
  BuiltInProviderSpec(
    id: 'spotify',
    name: 'Spotify',
    formatBadge: 'SYNC',
    role: 'Playlist import & metadata sync',
    group: 'sync',
    accentArgb: 0xFF1ED760,
    toggleable: false,
  ),
];

/// A user-added external HTTP JSON addon persisted locally.
class InstalledHttpAddon {
  const InstalledHttpAddon({
    required this.baseUrl,
    required this.manifest,
    required this.enabled,
    required this.addedAtIso,
    this.pickedQuality,
  });

  final String baseUrl;
  final AddonManifest manifest;
  final bool enabled;
  final String addedAtIso;
  final String? pickedQuality;

  String get id => manifest.id;
  String get displayName => manifest.displayName;
  String get providerId => 'addon:${manifest.id}';

  InstalledHttpAddon copyWith({
    AddonManifest? manifest,
    bool? enabled,
    String? pickedQuality,
    bool clearPickedQuality = false,
  }) {
    return InstalledHttpAddon(
      baseUrl: baseUrl,
      manifest: manifest ?? this.manifest,
      enabled: enabled ?? this.enabled,
      addedAtIso: addedAtIso,
      pickedQuality:
          clearPickedQuality ? null : (pickedQuality ?? this.pickedQuality),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'baseUrl': baseUrl,
        'manifest': manifest.toJson(),
        'enabled': enabled,
        'addedAtIso': addedAtIso,
        if (pickedQuality != null) 'pickedQuality': pickedQuality,
      };

  static InstalledHttpAddon? fromJson(Map<String, dynamic> json) {
    final baseUrl =
        HttpAddonClient.normalizeBaseUrl((json['baseUrl'] ?? '').toString());
    final rawManifest = json['manifest'];
    if (baseUrl.isEmpty || rawManifest is! Map<String, dynamic>) return null;
    final manifest = AddonManifest.fromJson(rawManifest);
    if (manifest.id.isEmpty) return null;
    final pq = (json['pickedQuality'] ?? '').toString().trim();
    return InstalledHttpAddon(
      baseUrl: baseUrl,
      manifest: manifest,
      enabled: json['enabled'] != false,
      addedAtIso: (json['addedAtIso'] ?? '').toString(),
      pickedQuality: pq.isNotEmpty ? pq : null,
    );
  }
}

class AudioProviderExtensionsState {
  const AudioProviderExtensionsState({
    this.addons = const [],
    this.builtInEnabled = const {
      'ytmusic': true,
      'tidal': true,
      'arcod': true,
      'monochrome': true,
      'kuwo': true,
      'jiosaavn': true,
    },
    this.preferLosslessThenYtFallback = false,
    this.spatialStreamMode = SpatialStreamMode.auto,
    this.spatialCodecSupport = const SpatialCodecSupport(),
    this.isAddingAddon = false,
    this.errorMessage,
  });

  final List<InstalledHttpAddon> addons;
  final Map<String, bool> builtInEnabled;
  final bool preferLosslessThenYtFallback;
  final SpatialStreamMode spatialStreamMode;
  final SpatialCodecSupport spatialCodecSupport;
  final bool isAddingAddon;
  final String? errorMessage;

  bool isBuiltInEnabled(String id) => builtInEnabled[id] ?? true;

  bool get ytMusicFallbackEnabled => isBuiltInEnabled('ytmusic');

  int get enabledAddonCount => addons.where((a) => a.enabled).length;

  int get enabledBuiltInCount => kSkiftDefaultProviders
      .where((p) => !p.toggleable || isBuiltInEnabled(p.id))
      .length;

  /// Backwards-compatible count used by the Quality Picker shortcut pill.
  int get enabledCount => enabledAddonCount;

  AudioProviderExtensionsState copyWith({
    List<InstalledHttpAddon>? addons,
    Map<String, bool>? builtInEnabled,
    bool? preferLosslessThenYtFallback,
    SpatialStreamMode? spatialStreamMode,
    SpatialCodecSupport? spatialCodecSupport,
    bool? isAddingAddon,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AudioProviderExtensionsState(
      addons: addons ?? this.addons,
      builtInEnabled: builtInEnabled ?? this.builtInEnabled,
      preferLosslessThenYtFallback:
          preferLosslessThenYtFallback ?? this.preferLosslessThenYtFallback,
      spatialStreamMode: spatialStreamMode ?? this.spatialStreamMode,
      spatialCodecSupport: spatialCodecSupport ?? this.spatialCodecSupport,
      isAddingAddon: isAddingAddon ?? this.isAddingAddon,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AudioProviderExtensionsController
    extends StateNotifier<AudioProviderExtensionsState> {
  /// Synchronized global state read directly by `SkiftAudioController` and
  /// `DirectLosslessProvidersClient` during live stream probing & resolution.
  static bool preferLosslessThenYtFallbackFlag = false;
  static bool ytMusicEnabledFlag = true;
  static SpatialStreamMode spatialStreamModeFlag = SpatialStreamMode.auto;
  static SpatialCodecSupport spatialCodecSupportSnapshot =
      const SpatialCodecSupport();
  static bool directUsbActiveSnapshot = false;
  static Map<String, bool> _builtInEnabledFlags = <String, bool>{
    'ytmusic': true,
    'tidal': true,
    'arcod': true,
    'monochrome': true,
    'kuwo': true,
    'jiosaavn': true,
  };
  static List<InstalledHttpAddon> _enabledHttpAddons = const [];
  static int providerConfigRevision = 0;

  static bool isBuiltInProviderEnabled(String providerId) {
    if (providerId == 'ytmusic') return ytMusicEnabledFlag;
    return _builtInEnabledFlags[providerId] ?? true;
  }

  static List<InstalledHttpAddon> get enabledHttpAddons => _enabledHttpAddons;

  /// Effective policy evaluation for whether addons should be asked for
  /// Dolby Atmos / spatial bitstreams right now.
  static bool get shouldRequestSpatialStreams =>
      SpatialStreamPolicy.shouldRequestSpatial(
        mode: spatialStreamModeFlag,
        support: spatialCodecSupportSnapshot,
        directUsbActive: directUsbActiveSnapshot,
      );

  /// Updates the latest native Android spatial codec probe snapshot.
  static void syncSpatialCodecSupport(SpatialCodecSupport support) {
    spatialCodecSupportSnapshot = support;
  }

  /// Updates whether direct USB DAC bit-perfect output is currently active.
  static void syncDirectUsbActive(bool active) {
    directUsbActiveSnapshot = active;
  }

  /// For deterministic unit tests.
  static void setTestOverrides({
    bool? preferLosslessFirst,
    Map<String, bool>? builtInEnabled,
    List<InstalledHttpAddon>? enabledAddons,
    SpatialStreamMode? spatialMode,
    SpatialCodecSupport? spatialSupport,
    bool? directUsbActive,
  }) {
    if (preferLosslessFirst != null) {
      preferLosslessThenYtFallbackFlag = preferLosslessFirst;
    }
    if (builtInEnabled != null) {
      _builtInEnabledFlags = Map<String, bool>.from(builtInEnabled);
      ytMusicEnabledFlag = _builtInEnabledFlags['ytmusic'] ?? true;
    }
    if (enabledAddons != null) {
      _enabledHttpAddons = List<InstalledHttpAddon>.unmodifiable(enabledAddons);
    }
    if (spatialMode != null) {
      spatialStreamModeFlag = spatialMode;
    }
    if (spatialSupport != null) {
      spatialCodecSupportSnapshot = spatialSupport;
    }
    if (directUsbActive != null) {
      directUsbActiveSnapshot = directUsbActive;
    }
    providerConfigRevision++;
  }

  AudioProviderExtensionsController({HttpAddonClient? client})
      : _client = client ?? HttpAddonClient(),
        super(const AudioProviderExtensionsState()) {
    unawaited(_hydrate());
  }

  final HttpAddonClient _client;

  void _syncStaticFlags(AudioProviderExtensionsState next) {
    preferLosslessThenYtFallbackFlag = next.preferLosslessThenYtFallback;
    spatialStreamModeFlag = next.spatialStreamMode;
    if (next.spatialCodecSupport.probed) {
      spatialCodecSupportSnapshot = next.spatialCodecSupport;
    }
    _builtInEnabledFlags = Map<String, bool>.from(next.builtInEnabled);
    ytMusicEnabledFlag = next.isBuiltInEnabled('ytmusic');
    _enabledHttpAddons = List<InstalledHttpAddon>.unmodifiable(
      next.addons.where((a) => a.enabled),
    );
    providerConfigRevision++;
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final addons = <InstalledHttpAddon>[];
      final rawAddons = prefs.getString(_kHttpAddonsKey);
      if (rawAddons != null && rawAddons.isNotEmpty) {
        final decoded = jsonDecode(rawAddons);
        if (decoded is List) {
          for (final entry in decoded) {
            if (entry is Map<String, dynamic>) {
              final parsed = InstalledHttpAddon.fromJson(entry);
              if (parsed != null) addons.add(parsed);
            }
          }
        }
      }

      final toggles = Map<String, bool>.from(state.builtInEnabled);
      final rawToggles = prefs.getString(_kBuiltInTogglesKey);
      if (rawToggles != null && rawToggles.isNotEmpty) {
        final decoded = jsonDecode(rawToggles);
        if (decoded is Map<String, dynamic>) {
          decoded.forEach((k, v) {
            if (v is bool) toggles[k] = v;
          });
        }
      } else if (prefs.containsKey(_kYtMusicEnabledKey)) {
        toggles['ytmusic'] = prefs.getBool(_kYtMusicEnabledKey) ?? true;
      }

      final preferLossless = prefs.getBool(_kPreferLosslessYtKey) ?? false;
      final spatialMode = SpatialStreamMode.fromStorage(
        prefs.getString(_kSpatialStreamModeKey),
      );

      if (!mounted) return;
      final next = state.copyWith(
        addons: addons,
        builtInEnabled: toggles,
        preferLosslessThenYtFallback: preferLossless,
        spatialStreamMode: spatialMode,
      );
      _syncStaticFlags(next);
      state = next;
    } catch (_) {}
  }

  Future<void> _persistAddons(List<InstalledHttpAddon> addons) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kHttpAddonsKey,
        jsonEncode(addons.map((a) => a.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _persistBuiltInToggles(Map<String, bool> toggles) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kBuiltInTogglesKey, jsonEncode(toggles));
      await prefs.setBool(_kYtMusicEnabledKey, toggles['ytmusic'] ?? true);
    } catch (_) {}
  }

  /// Validates an external HTTP addon URL by fetching `GET /manifest.json`,
  /// then saves and enables it for live stream probing & playback.
  Future<String?> addAddonByUrl(String rawUrl) async {
    final normalized = HttpAddonClient.normalizeBaseUrl(rawUrl);
    if (!HttpAddonClient.isValidAddonUrl(normalized)) {
      return 'Enter a valid http:// or https:// addon URL.';
    }
    if (state.addons.any((a) => a.baseUrl == normalized)) {
      return 'That addon URL is already added.';
    }

    state = state.copyWith(isAddingAddon: true, clearError: true);
    try {
      final manifest = await _client.fetchManifest(normalized);
      if (!mounted) return null;
      if (state.addons.any((a) => a.id == manifest.id)) {
        state = state.copyWith(isAddingAddon: false);
        return 'An addon with id "${manifest.id}" is already added.';
      }
      final entry = InstalledHttpAddon(
        baseUrl: normalized,
        manifest: manifest,
        enabled: true,
        addedAtIso: DateTime.now().toUtc().toIso8601String(),
        pickedQuality: manifest.qualityOptions.isNotEmpty
            ? manifest.qualityOptions.first.value
            : null,
      );
      final nextAddons = [...state.addons, entry];
      final next = state.copyWith(
        addons: nextAddons,
        isAddingAddon: false,
        clearError: true,
      );
      _syncStaticFlags(next);
      state = next;
      await _persistAddons(nextAddons);
      return null;
    } catch (e) {
      if (!mounted) return null;
      final msg = _describeAddonError(e, normalized);
      state = state.copyWith(isAddingAddon: false, errorMessage: msg);
      return msg;
    }
  }

  static String _describeAddonError(Object e, String baseUrl) {
    if (e is FormatException) return e.message;
    if (e is DioException) {
      final code = e.response?.statusCode;
      if (code != null) {
        return 'Server returned HTTP $code for $baseUrl/manifest.json.';
      }
      return switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout =>
          'Timed out waiting for $baseUrl/manifest.json.',
        DioExceptionType.badCertificate =>
          'SSL/TLS certificate error connecting to $baseUrl.',
        DioExceptionType.connectionError =>
          'Network error reaching $baseUrl/manifest.json (${e.error ?? e.message ?? 'unreachable'}).',
        _ =>
          'Request failed for $baseUrl/manifest.json (${e.message ?? e.type.name}).',
      };
    }
    return 'Failed to load $baseUrl/manifest.json ($e).';
  }

  Future<void> toggleAddon(String baseUrl) async {
    final nextAddons = state.addons
        .map((a) => a.baseUrl == baseUrl ? a.copyWith(enabled: !a.enabled) : a)
        .toList();
    final next = state.copyWith(addons: nextAddons);
    _syncStaticFlags(next);
    state = next;
    await _persistAddons(nextAddons);
  }

  Future<void> setAddonQuality(String baseUrl, String qualityValue) async {
    final nextAddons = state.addons
        .map(
          (a) => a.baseUrl == baseUrl
              ? a.copyWith(pickedQuality: qualityValue)
              : a,
        )
        .toList();
    final next = state.copyWith(addons: nextAddons);
    _syncStaticFlags(next);
    state = next;
    await _persistAddons(nextAddons);
  }

  Future<String?> refreshAddonManifest(String baseUrl) async {
    try {
      final manifest = await _client.fetchManifest(baseUrl);
      if (!mounted) return null;
      final nextAddons = state.addons
          .map((a) => a.baseUrl == baseUrl ? a.copyWith(manifest: manifest) : a)
          .toList();
      final next = state.copyWith(addons: nextAddons);
      _syncStaticFlags(next);
      state = next;
      await _persistAddons(nextAddons);
      return null;
    } catch (e) {
      return _describeAddonError(e, baseUrl);
    }
  }

  Future<void> removeAddon(String baseUrl) async {
    final nextAddons =
        state.addons.where((a) => a.baseUrl != baseUrl).toList();
    final next = state.copyWith(addons: nextAddons);
    _syncStaticFlags(next);
    state = next;
    await _persistAddons(nextAddons);
  }

  Future<void> setBuiltInProviderEnabled(String providerId, bool enabled) async {
    final nextToggles = Map<String, bool>.from(state.builtInEnabled);
    nextToggles[providerId] = enabled;
    final next = state.copyWith(builtInEnabled: nextToggles);
    _syncStaticFlags(next);
    state = next;
    await _persistBuiltInToggles(nextToggles);
  }

  Future<void> setYtMusicFallbackEnabled(bool enabled) =>
      setBuiltInProviderEnabled('ytmusic', enabled);

  Future<void> setPreferLosslessThenYtFallback(bool enabled) async {
    final next = state.copyWith(preferLosslessThenYtFallback: enabled);
    _syncStaticFlags(next);
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kPreferLosslessYtKey, enabled);
    } catch (_) {}
  }

  /// Sets the Dolby Atmos / spatial bitstream routing mode (`off`, `auto`,
  /// `force`), persists it, and bumps [providerConfigRevision] so caches and
  /// upcoming preloaded tracks refresh immediately.
  Future<void> setSpatialStreamMode(SpatialStreamMode mode) async {
    if (state.spatialStreamMode == mode) return;
    final next = state.copyWith(spatialStreamMode: mode);
    _syncStaticFlags(next);
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kSpatialStreamModeKey, mode.storageValue);
    } catch (_) {}
  }

  /// Records a fresh native Android decoder probe result for policy gating
  /// and settings diagnostics.
  void updateSpatialCodecSupport(SpatialCodecSupport support) {
    spatialCodecSupportSnapshot = support;
    state = state.copyWith(spatialCodecSupport: support);
  }
}

final audioProviderExtensionsProvider = StateNotifierProvider<
    AudioProviderExtensionsController, AudioProviderExtensionsState>(
  (ref) => AudioProviderExtensionsController(),
);
