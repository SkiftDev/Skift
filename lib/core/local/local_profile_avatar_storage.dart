import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:path_provider/path_provider.dart';

/// Allowed raster image extensions for local-only custom profile pictures.
const List<String> kLocalProfileAvatarExtensions = <String>[
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'bmp',
  'heic',
  'heif',
];

/// Device-local storage manager for user-selected profile pictures.
///
/// Copies picked images into `<appDocs>/profile_avatars/` and never uploads
/// them to any remote server or cloud sync backend.
class LocalProfileAvatarStorage {
  const LocalProfileAvatarStorage._();

  static const String _kFolderName = 'profile_avatars';
  static const String _kFilePrefix = 'profile_avatar_';

  /// Optional test hook overriding native file selection.
  @visibleForTesting
  static Future<String?> Function()? testPickerOverride;

  /// Opens the native image picker, copies the chosen image into app-private
  /// local storage, prunes previous managed copies, and returns the local path.
  static Future<String?> pickAndStore() async {
    final override = testPickerOverride;
    if (override != null) return override();
    if (kIsWeb) return null;

    try {
      const group = XTypeGroup(
        label: 'Profile Picture',
        extensions: kLocalProfileAvatarExtensions,
      );
      final picked = await openFile(acceptedTypeGroups: const [group]);
      if (picked == null) return null;

      final rawName = picked.name.trim().isNotEmpty
          ? picked.name.trim()
          : picked.path.split(RegExp(r'[/\\]')).last.trim();
      final extMatch = RegExp(r'\.([a-zA-Z0-9]+)$').firstMatch(rawName);
      final rawExt = (extMatch?.group(1) ?? 'png').toLowerCase();
      final ext = kLocalProfileAvatarExtensions.contains(rawExt)
          ? rawExt
          : 'png';

      final docsDir = await getApplicationDocumentsDirectory();
      final avatarDir = Directory(
        '${docsDir.path}${Platform.pathSeparator}$_kFolderName',
      );
      if (!avatarDir.existsSync()) {
        await avatarDir.create(recursive: true);
      }

      final ts = DateTime.now().millisecondsSinceEpoch;
      final destFile = File(
        '${avatarDir.path}${Platform.pathSeparator}$_kFilePrefix$ts.$ext',
      );

      final sink = destFile.openWrite();
      try {
        await sink.addStream(picked.openRead());
      } finally {
        await sink.close();
      }

      if (!destFile.existsSync() || destFile.lengthSync() <= 0) {
        try {
          if (destFile.existsSync()) destFile.deleteSync();
        } catch (_) {}
        return null;
      }

      _pruneOldCopies(avatarDir, keepPath: destFile.path);
      return destFile.path;
    } catch (_) {
      return null;
    }
  }

  /// Removes a previously stored local avatar file if it lives inside Skift's
  /// managed `profile_avatars` directory.
  static Future<void> deleteManagedFile(String? path) async {
    final cleaned = (path ?? '').trim();
    if (kIsWeb || cleaned.isEmpty) return;
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final managedPrefix =
          '${docsDir.path}${Platform.pathSeparator}$_kFolderName${Platform.pathSeparator}';
      if (!cleaned.startsWith(managedPrefix)) return;
      final file = File(cleaned);
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {}
  }

  static void _pruneOldCopies(Directory dir, {required String keepPath}) {
    try {
      for (final entity in dir.listSync()) {
        if (entity is File &&
            entity.path != keepPath &&
            entity.path.contains(_kFilePrefix)) {
          try {
            entity.deleteSync();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
