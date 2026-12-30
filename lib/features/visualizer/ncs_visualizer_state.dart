import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kNcsVisualizerPrefsKey = 'skift_ncs_webgl_sdk_v3';

/// Horizontal placement inside the 16:9 landscape NCS visualizer stage.
enum NcsStageAlignment {
  left(id: 'left', label: 'Left'),
  center(id: 'center', label: 'Center'),
  right(id: 'right', label: 'Right');

  const NcsStageAlignment({required this.id, required this.label});

  final String id;
  final String label;

  static NcsStageAlignment fromId(String? raw, {NcsStageAlignment fallback = NcsStageAlignment.center}) {
    for (final a in NcsStageAlignment.values) {
      if (a.id == raw) return a;
    }
    return fallback;
  }
}

/// Backdrop layer rendered behind the Screen-blended WebGL2 NCS visualizer.
enum NcsBackgroundMode {
  black(id: 'black', label: 'Black'),
  albumCover(id: 'albumCover', label: 'Cover'),
  nebula(id: 'nebula', label: 'Nebula'),
  custom(id: 'custom', label: 'Custom');

  const NcsBackgroundMode({required this.id, required this.label});

  final String id;
  final String label;

  static NcsBackgroundMode fromId(String? raw) {
    for (final m in NcsBackgroundMode.values) {
      if (m.id == raw) return m;
    }
    return NcsBackgroundMode.albumCover;
  }
}

/// Logo overlay mode composited cleanly over the landscape visualizer stage.
enum NcsLogoMode {
  none(id: 'none', label: 'Off'),
  ncsNew(id: 'ncsNew', label: 'NCS New'),
  ncsOld(id: 'ncsOld', label: 'NCS Old'),
  custom(id: 'custom', label: 'My Logo');

  const NcsLogoMode({required this.id, required this.label});

  final String id;
  final String label;

  static NcsLogoMode fromId(String? raw) {
    for (final m in NcsLogoMode.values) {
      if (m.id == raw) return m;
    }
    return NcsLogoMode.ncsNew;
  }
}

/// Exact 9 genre color palettes from Skift Web's `ncs-visualizer.js` &
/// `api-docs.php` (`AetherNCSVisualizer.setGenre(key)`).
enum NcsGenrePalette {
  house(
    id: 'house',
    label: 'House',
    shortLabel: 'House',
    primary: Color(0xFFFFFFFF),
    isPrismatic: false,
  ),
  dubstep(
    id: 'dubstep',
    label: 'Dubstep',
    shortLabel: 'Dubstep',
    primary: Color(0xFF00E1FF),
    isPrismatic: false,
  ),
  drumstep(
    id: 'drumstep',
    label: 'Drumstep',
    shortLabel: 'Drumstep',
    primary: Color(0xFFFF0D1F),
    isPrismatic: false,
  ),
  colors(
    id: 'colors',
    label: 'Colors',
    shortLabel: 'Colors',
    primary: Color(0xFF4CFCF0),
    isPrismatic: true,
  ),
  aether(
    id: 'aether',
    label: 'Aether',
    shortLabel: 'Aether',
    primary: Color(0xFFAE52FF),
    isPrismatic: false,
  ),
  electro(
    id: 'electro',
    label: 'Electro',
    shortLabel: 'Electro',
    primary: Color(0xFFFAFF00),
    isPrismatic: false,
  ),
  glitchHop(
    id: 'glitchhop',
    label: 'Glitch Hop',
    shortLabel: 'Glitch',
    primary: Color(0xFF1FFF0A),
    isPrismatic: false,
  ),
  futureBass(
    id: 'futurebass',
    label: 'Future Bass',
    shortLabel: 'Future',
    primary: Color(0xFFFF14D1),
    isPrismatic: false,
  ),
  cloud9(
    id: 'cloud9',
    label: 'Cloud 9',
    shortLabel: 'Amber',
    primary: Color(0xFFFF8500),
    isPrismatic: false,
  );

  const NcsGenrePalette({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.primary,
    required this.isPrismatic,
  });

  final String id;
  final String label;
  final String shortLabel;
  final Color primary;
  final bool isPrismatic;

  static NcsGenrePalette fromId(String? raw) {
    for (final p in NcsGenrePalette.values) {
      if (p.id == raw) return p;
    }
    return NcsGenrePalette.aether;
  }
}

/// Persisted settings for the Now Playing 16:9 landscape NCS WebGL2 visualizer.
class NcsVisualizerSettings {
  const NcsVisualizerSettings({
    this.enabled = false,
    this.genre = NcsGenrePalette.aether,
    this.glow = 42,
    this.particles = 78,
    this.pump = 92,
    this.fps = 60,
    this.demoMode = false,
    this.visualizerPosition = NcsStageAlignment.right,
    this.backgroundMode = NcsBackgroundMode.albumCover,
    this.customBackgroundPath = '',
    this.customBackgroundName = '',
    this.logoMode = NcsLogoMode.ncsNew,
    this.customLogoPath = '',
    this.customLogoName = '',
    this.logoPosition = NcsStageAlignment.left,
    this.logoScale = 1.0,
    this.mediaRevision = 0,
  });

  /// When true, replaces the music cover inside Now Playing with the 16:9
  /// landscape WebGL2 NCS visualizer stage.
  final bool enabled;
  final NcsGenrePalette genre;
  final int glow;
  final int particles;
  final int pump;
  final int fps;
  final bool demoMode;

  /// Horizontal position of the 3D sphere inside the 16:9 stage (left / center / right).
  final NcsStageAlignment visualizerPosition;

  /// Background mode behind the Screen-blended WebGL2 visualizer.
  final NcsBackgroundMode backgroundMode;
  final String customBackgroundPath;
  final String customBackgroundName;

  /// Logo overlay mode and uploaded local file path.
  final NcsLogoMode logoMode;
  final String customLogoPath;
  final String customLogoName;

  /// Horizontal placement of the logo overlay (left / center / right).
  final NcsStageAlignment logoPosition;

  /// Scale multiplier (`0.4 .. 1.6`) for the logo overlay.
  final double logoScale;

  /// Incremented whenever the user uploads a replacement background or logo file
  /// so the WebView reloads the updated image immediately.
  final int mediaRevision;

  bool get hasCustomBackground => customBackgroundPath.isNotEmpty;
  bool get hasCustomLogo => customLogoPath.isNotEmpty;

  static const List<int> supportedFpsTiers = <int>[30, 60, 120];

  static int normalizeFps(int raw) {
    if (raw >= 100) return 120;
    if (raw >= 45) return 60;
    return 30;
  }

  NcsVisualizerSettings copyWith({
    bool? enabled,
    NcsGenrePalette? genre,
    int? glow,
    int? particles,
    int? pump,
    int? fps,
    bool? demoMode,
    NcsStageAlignment? visualizerPosition,
    NcsBackgroundMode? backgroundMode,
    String? customBackgroundPath,
    String? customBackgroundName,
    NcsLogoMode? logoMode,
    String? customLogoPath,
    String? customLogoName,
    NcsStageAlignment? logoPosition,
    double? logoScale,
    int? mediaRevision,
  }) {
    return NcsVisualizerSettings(
      enabled: enabled ?? this.enabled,
      genre: genre ?? this.genre,
      glow: (glow ?? this.glow).clamp(0, 100),
      particles: (particles ?? this.particles).clamp(0, 100),
      pump: (pump ?? this.pump).clamp(0, 100),
      fps: normalizeFps(fps ?? this.fps),
      demoMode: demoMode ?? this.demoMode,
      visualizerPosition: visualizerPosition ?? this.visualizerPosition,
      backgroundMode: backgroundMode ?? this.backgroundMode,
      customBackgroundPath: customBackgroundPath ?? this.customBackgroundPath,
      customBackgroundName: customBackgroundName ?? this.customBackgroundName,
      logoMode: logoMode ?? this.logoMode,
      customLogoPath: customLogoPath ?? this.customLogoPath,
      customLogoName: customLogoName ?? this.customLogoName,
      logoPosition: logoPosition ?? this.logoPosition,
      logoScale: (logoScale ?? this.logoScale).clamp(0.4, 1.6),
      mediaRevision: mediaRevision ?? this.mediaRevision,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'genre': genre.id,
        'glow': glow,
        'particles': particles,
        'pump': pump,
        'fps': fps,
        'visualizerPosition': visualizerPosition.id,
        'backgroundMode': backgroundMode.id,
        'customBackgroundPath': customBackgroundPath,
        'customBackgroundName': customBackgroundName,
        'logoMode': logoMode.id,
        'customLogoPath': customLogoPath,
        'customLogoName': customLogoName,
        'logoPosition': logoPosition.id,
        'logoScale': logoScale,
      };

  factory NcsVisualizerSettings.fromJson(Map<String, dynamic> json) {
    return NcsVisualizerSettings(
      enabled: json['enabled'] == true,
      genre: NcsGenrePalette.fromId(json['genre'] as String?),
      glow: ((json['glow'] as num?)?.round() ?? 42).clamp(0, 100),
      particles: ((json['particles'] as num?)?.round() ?? 78).clamp(0, 100),
      pump: ((json['pump'] as num?)?.round() ?? 92).clamp(0, 100),
      fps: normalizeFps((json['fps'] as num?)?.round() ?? 60),
      visualizerPosition: NcsStageAlignment.fromId(
        json['visualizerPosition'] as String?,
        fallback: NcsStageAlignment.right,
      ),
      backgroundMode: NcsBackgroundMode.fromId(json['backgroundMode'] as String?),
      customBackgroundPath: (json['customBackgroundPath'] as String?) ?? '',
      customBackgroundName: (json['customBackgroundName'] as String?) ?? '',
      logoMode: NcsLogoMode.fromId(json['logoMode'] as String?),
      customLogoPath: (json['customLogoPath'] as String?) ?? '',
      customLogoName: (json['customLogoName'] as String?) ?? '',
      logoPosition: NcsStageAlignment.fromId(
        json['logoPosition'] as String?,
        fallback: NcsStageAlignment.left,
      ),
      logoScale: ((json['logoScale'] as num?)?.toDouble() ?? 1.0).clamp(0.4, 1.6),
    );
  }
}

class NcsVisualizerSettingsController
    extends StateNotifier<NcsVisualizerSettings> {
  NcsVisualizerSettingsController() : super(const NcsVisualizerSettings()) {
    unawaited(_hydrate());
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kNcsVisualizerPrefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        var parsed = NcsVisualizerSettings.fromJson(decoded);
        if (!kIsWeb) {
          if (parsed.customBackgroundPath.isNotEmpty &&
              !File(parsed.customBackgroundPath).existsSync()) {
            parsed = parsed.copyWith(
              customBackgroundPath: '',
              customBackgroundName: '',
              backgroundMode: parsed.backgroundMode == NcsBackgroundMode.custom
                  ? NcsBackgroundMode.albumCover
                  : parsed.backgroundMode,
            );
          }
          if (parsed.customLogoPath.isNotEmpty &&
              !File(parsed.customLogoPath).existsSync()) {
            parsed = parsed.copyWith(
              customLogoPath: '',
              customLogoName: '',
              logoMode: parsed.logoMode == NcsLogoMode.custom
                  ? NcsLogoMode.none
                  : parsed.logoMode,
            );
          }
        }
        state = parsed;
      }
    } catch (_) {
      // Safe fallback in headless widget tests.
    }
  }

  Future<void> _persist(NcsVisualizerSettings next) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kNcsVisualizerPrefsKey, jsonEncode(next.toJson()));
    } catch (_) {
      // Safe fallback.
    }
  }

  void setEnabled(bool enabled) {
    final next = state.copyWith(enabled: enabled);
    state = next;
    unawaited(_persist(next));
  }

  void setGenre(NcsGenrePalette genre) {
    final next = state.copyWith(enabled: true, genre: genre);
    state = next;
    unawaited(_persist(next));
  }

  void setGlow(double value) {
    final next = state.copyWith(glow: value.round());
    state = next;
    unawaited(_persist(next));
  }

  void setParticles(double value) {
    final next = state.copyWith(particles: value.round());
    state = next;
    unawaited(_persist(next));
  }

  void setPump(double value) {
    final next = state.copyWith(pump: value.round());
    state = next;
    unawaited(_persist(next));
  }

  void setFps(int fps) {
    final next = state.copyWith(fps: fps);
    state = next;
    unawaited(_persist(next));
  }

  void setDemoMode(bool enabled) {
    state = state.copyWith(enabled: true, demoMode: enabled);
  }

  void setVisualizerPosition(NcsStageAlignment pos) {
    final next = state.copyWith(enabled: true, visualizerPosition: pos);
    state = next;
    unawaited(_persist(next));
  }

  void setBackgroundMode(NcsBackgroundMode mode) {
    final next = state.copyWith(enabled: true, backgroundMode: mode);
    state = next;
    unawaited(_persist(next));
  }

  void setLogoMode(NcsLogoMode mode) {
    final next = state.copyWith(enabled: true, logoMode: mode);
    state = next;
    unawaited(_persist(next));
  }

  void setLogoPosition(NcsStageAlignment pos) {
    final next = state.copyWith(enabled: true, logoPosition: pos);
    state = next;
    unawaited(_persist(next));
  }

  void setLogoScale(double scale) {
    final next = state.copyWith(logoScale: scale);
    state = next;
    unawaited(_persist(next));
  }

  /// Picks a local background image, persists a clean local copy inside app
  /// documents storage, and activates `NcsBackgroundMode.custom`.
  Future<bool> pickCustomBackground() async {
    final picked = await _pickAndStoreImage(
      slotName: 'ncs_custom_bg',
      label: 'Background Image',
      extensions: const <String>['png', 'jpg', 'jpeg', 'webp'],
    );
    if (picked == null) return false;
    final next = state.copyWith(
      enabled: true,
      backgroundMode: NcsBackgroundMode.custom,
      customBackgroundPath: picked.path,
      customBackgroundName: picked.displayName,
      mediaRevision: state.mediaRevision + 1,
    );
    state = next;
    await _persist(next);
    return true;
  }

  void clearCustomBackground() {
    final next = state.copyWith(
      backgroundMode: NcsBackgroundMode.albumCover,
      customBackgroundPath: '',
      customBackgroundName: '',
      mediaRevision: state.mediaRevision + 1,
    );
    state = next;
    unawaited(_persist(next));
  }

  /// Picks a transparent PNG/SVG/JPG custom logo, persists a local copy, and
  /// activates `NcsLogoMode.custom`.
  Future<bool> pickCustomLogo() async {
    final picked = await _pickAndStoreImage(
      slotName: 'ncs_custom_logo',
      label: 'Custom Logo',
      extensions: const <String>['png', 'svg', 'webp', 'jpg', 'jpeg'],
    );
    if (picked == null) return false;
    final next = state.copyWith(
      enabled: true,
      logoMode: NcsLogoMode.custom,
      customLogoPath: picked.path,
      customLogoName: picked.displayName,
      mediaRevision: state.mediaRevision + 1,
    );
    state = next;
    await _persist(next);
    return true;
  }

  void clearCustomLogo() {
    final next = state.copyWith(
      logoMode: NcsLogoMode.none,
      customLogoPath: '',
      customLogoName: '',
      mediaRevision: state.mediaRevision + 1,
    );
    state = next;
    unawaited(_persist(next));
  }

  void resetDefaults() {
    final next = NcsVisualizerSettings(
      enabled: state.enabled,
      mediaRevision: state.mediaRevision + 1,
    );
    state = next;
    unawaited(_persist(next));
  }

  Future<({String path, String displayName})?> _pickAndStoreImage({
    required String slotName,
    required String label,
    required List<String> extensions,
  }) async {
    if (kIsWeb) return null;
    try {
      final file = await openFile(
        acceptedTypeGroups: <XTypeGroup>[
          XTypeGroup(label: label, extensions: extensions),
        ],
      );
      if (file == null) return null;

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;

      final rawName = file.name.trim();
      final extMatch = RegExp(r'\.([a-zA-Z0-9]+)$').firstMatch(rawName);
      final ext = (extMatch?.group(1) ?? 'png').toLowerCase();
      final cleanExt = extensions.contains(ext) ? ext : 'png';
      final displayName = rawName.isEmpty
          ? label
          : rawName.replaceFirst(RegExp(r'\.[^.]+$'), '');

      final docsDir = await getApplicationDocumentsDirectory();
      final mediaDir = Directory('${docsDir.path}${Platform.pathSeparator}ncs_media');
      if (!mediaDir.existsSync()) {
        await mediaDir.create(recursive: true);
      }
      final ts = DateTime.now().millisecondsSinceEpoch;
      final destFile = File(
        '${mediaDir.path}${Platform.pathSeparator}${slotName}_$ts.$cleanExt',
      );
      await destFile.writeAsBytes(bytes, flush: true);

      // Clean up previous copies for this slot so storage never accumulates
      try {
        for (final entry in mediaDir.listSync()) {
          if (entry is File &&
              entry.path != destFile.path &&
              entry.uri.pathSegments.last.startsWith('${slotName}_')) {
            entry.deleteSync();
          }
        }
      } catch (_) {
        // Non-fatal cleanup
      }

      return (path: destFile.path, displayName: displayName);
    } catch (_) {
      return null;
    }
  }
}

final ncsVisualizerSettingsProvider = StateNotifierProvider<
    NcsVisualizerSettingsController, NcsVisualizerSettings>((ref) {
  return NcsVisualizerSettingsController();
});
