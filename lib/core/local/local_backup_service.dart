import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Integrity-checked local JSON backup snapshot for Skift's playlists,
/// liked tracks, local library folders/overrides, settings, and Sound Lab FX.
class LocalBackupSnapshot {
  const LocalBackupSnapshot({
    required this.schemaVersion,
    required this.exportedAtUtc,
    required this.entries,
    required this.sha256Digest,
  });

  static const int currentSchemaVersion = 1;
  static const String appSignature = 'skift_local_backup';

  final int schemaVersion;
  final DateTime exportedAtUtc;
  final Map<String, Object> entries;
  final String sha256Digest;

  int get entryCount => entries.length;
}

/// Summary returned after restoring a validated [LocalBackupSnapshot].
class LocalBackupRestoreResult {
  const LocalBackupRestoreResult({
    required this.restoredKeysCount,
    required this.exportedAtUtc,
    required this.schemaVersion,
  });

  final int restoredKeysCount;
  final DateTime exportedAtUtc;
  final int schemaVersion;
}

/// Exception thrown when a backup JSON payload is malformed, unsupported, or
/// fails SHA-256 integrity verification.
class LocalBackupFormatException implements Exception {
  const LocalBackupFormatException(this.message);
  final String message;

  @override
  String toString() => 'LocalBackupFormatException: $message';
}

/// Pure local JSON backup & restore service that works 100% offline without
/// requiring Supabase or Skift Web.
class LocalBackupService {
  LocalBackupService._();

  /// Exact SharedPreferences keys and prefixes included in a portable local
  /// backup (excludes auth tokens, device UIDs, and remote lease secrets).
  static const Set<String> _includedExactKeys = <String>{
    'skift_local_music_folders_v1',
    'skift_local_meta_overrides_v1',
    'skift_local_hidden_files_v1',
    'skift_settings_v1',
    'skift_fx_state_v1',
    'skift_liked_tracks_v1',
    'skift_user_playlists_v1',
    'skift_recent_tracks_v1',
    'skift_listening_stats_v1',
  };

  static const List<String> _includedPrefixes = <String>[
    'skift_settings_',
    'skift_liked_',
    'skift_playlists_',
    'skift_user_playlists_',
    'skift_fx_',
    'skift_local_music_folders',
    'skift_local_meta_overrides',
    'skift_local_hidden_files',
    'skift_lyrics_offset_',
  ];

  static const List<String> _excludedSubstrings = <String>[
    'token',
    'secret',
    'password',
    'session',
    'oauth',
    'lease',
    'auth',
    'access',
    'visitor_data',
    'device_uid',
    'music_tracks_v1',
    'music_meta_v1',
    'last_scan',
  ];

  /// Returns whether a SharedPreferences [key] belongs in a portable local backup.
  /// Captures all `skift_` preference, library, playlist, FX, and theme keys
  /// while strictly excluding auth tokens, remote lease secrets, and scan caches.
  static bool isBackupEligibleKey(String key) {
    final lower = key.toLowerCase();
    for (final blocked in _excludedSubstrings) {
      if (lower.contains(blocked)) return false;
    }
    if (key.startsWith('skift_')) return true;
    if (_includedExactKeys.contains(key)) return true;
    for (final prefix in _includedPrefixes) {
      if (key.startsWith(prefix)) return true;
    }
    return false;
  }

  /// Captures all eligible local preferences into a signed JSON string.
  static Future<String> exportToJsonString({
    SharedPreferences? prefs,
    DateTime? nowUtc,
  }) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final entries = <String, Object>{};
    final keys = store.getKeys().toList()..sort();
    for (final key in keys) {
      if (!isBackupEligibleKey(key)) continue;
      final val = store.get(key);
      if (val is String || val is int || val is double || val is bool) {
        entries[key] = val!;
      } else if (val is List<String>) {
        entries[key] = List<String>.from(val);
      }
    }
    return encodeEntries(entries, nowUtc: nowUtc);
  }

  /// Encodes an arbitrary key/value map into a deterministic SHA-256-verified
  /// Skift backup JSON payload.
  static String encodeEntries(
    Map<String, Object> entries, {
    DateTime? nowUtc,
  }) {
    final sortedKeys = entries.keys.toList()..sort();
    final canonicalEntries = <String, Object>{};
    for (final k in sortedKeys) {
      canonicalEntries[k] = entries[k]!;
    }
    final canonicalJson = jsonEncode(canonicalEntries);
    final digest = sha256.convert(utf8.encode(canonicalJson)).toString();
    final timestamp = (nowUtc ?? DateTime.now().toUtc()).toIso8601String();

    final envelope = <String, dynamic>{
      'app': LocalBackupSnapshot.appSignature,
      'schemaVersion': LocalBackupSnapshot.currentSchemaVersion,
      'exportedAtUtc': timestamp,
      'sha256': digest,
      'entries': canonicalEntries,
    };
    return const JsonEncoder.withIndent('  ').convert(envelope);
  }

  /// Parses and validates a Skift backup JSON string, verifying signature,
  /// schema version, and SHA-256 integrity digest.
  static LocalBackupSnapshot parseAndValidate(String rawJson) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (e) {
      throw LocalBackupFormatException('Invalid JSON backup file: $e');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const LocalBackupFormatException('Backup root must be a JSON object.');
    }
    if (decoded['app'] != LocalBackupSnapshot.appSignature &&
        decoded['app'] != 'larrbi_local_backup') {
      throw const LocalBackupFormatException('Unrecognized backup signature.');
    }
    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int ||
        schemaVersion < 1 ||
        schemaVersion > LocalBackupSnapshot.currentSchemaVersion) {
      throw LocalBackupFormatException(
        'Unsupported backup schema version: $schemaVersion',
      );
    }
    final rawEntries = decoded['entries'];
    if (rawEntries is! Map) {
      throw const LocalBackupFormatException('Backup entries map is missing.');
    }

    final sortedKeys = rawEntries.keys.map((k) => k.toString()).toList()..sort();
    final normalizedEntries = <String, Object>{};
    for (final key in sortedKeys) {
      final val = rawEntries[key];
      if (val is String || val is int || val is double || val is bool) {
        normalizedEntries[key] = val as Object;
      } else if (val is List) {
        normalizedEntries[key] = val.map((e) => e.toString()).toList();
      }
    }

    final expectedDigest = decoded['sha256']?.toString() ?? '';
    final actualDigest =
        sha256.convert(utf8.encode(jsonEncode(normalizedEntries))).toString();
    if (expectedDigest.isEmpty || expectedDigest != actualDigest) {
      throw const LocalBackupFormatException(
        'Backup checksum mismatch — file may be corrupted or modified.',
      );
    }

    final exportedAt =
        DateTime.tryParse(decoded['exportedAtUtc']?.toString() ?? '')?.toUtc() ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

    return LocalBackupSnapshot(
      schemaVersion: schemaVersion,
      exportedAtUtc: exportedAt,
      entries: normalizedEntries,
      sha256Digest: actualDigest,
    );
  }

  /// Restores a validated backup JSON string into [SharedPreferences].
  /// Only backup-eligible keys are written (sensitive auth/lease keys are never overwritten).
  static Future<LocalBackupRestoreResult> restoreFromJsonString(
    String rawJson, {
    SharedPreferences? prefs,
  }) async {
    final snapshot = parseAndValidate(rawJson);
    final store = prefs ?? await SharedPreferences.getInstance();
    var restored = 0;

    for (final entry in snapshot.entries.entries) {
      // Map old preference names only after validating the original payload.
      final key = entry.key.replaceFirst(RegExp(r'^larrbi_'), 'skift_');
      if (!isBackupEligibleKey(key)) continue;
      final value = entry.value;
      if (value is String) {
        await store.setString(key, value);
        restored++;
      } else if (value is int) {
        await store.setInt(key, value);
        restored++;
      } else if (value is double) {
        await store.setDouble(key, value);
        restored++;
      } else if (value is bool) {
        await store.setBool(key, value);
        restored++;
      } else if (value is List<String>) {
        await store.setStringList(key, value);
        restored++;
      }
    }

    return LocalBackupRestoreResult(
      restoredKeysCount: restored,
      exportedAtUtc: snapshot.exportedAtUtc,
      schemaVersion: snapshot.schemaVersion,
    );
  }

  /// Writes the backup JSON to [destinationPath].
  static Future<File> exportToFile(
    String destinationPath, {
    SharedPreferences? prefs,
  }) async {
    final jsonText = await exportToJsonString(prefs: prefs);
    final file = File(destinationPath);
    await file.writeAsString(jsonText, flush: true);
    return file;
  }

  /// Reads and restores a backup JSON file from [sourcePath].
  static Future<LocalBackupRestoreResult> restoreFromFile(
    String sourcePath, {
    SharedPreferences? prefs,
  }) async {
    final file = File(sourcePath);
    if (!await file.exists()) {
      throw const LocalBackupFormatException('Backup file not found.');
    }
    final raw = await file.readAsString();
    return restoreFromJsonString(raw, prefs: prefs);
  }
}
