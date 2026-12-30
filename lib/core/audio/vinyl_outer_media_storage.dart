import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import '../models/player_appearance.dart';

/// Result of importing a user-selected image or video for the Vinyl Deck outer
/// record ring.
class PickedVinylOuterMedia {
  const PickedVinylOuterMedia({
    required this.path,
    required this.kind,
    required this.displayName,
  });

  final String path;
  final VinylCustomMediaKind kind;
  final String displayName;
}

/// Persistent local media manager for custom outer-vinyl images & videos.
///
/// Copies picked files into `<appDocs>/vinyl_outer_media/` using streaming I/O
/// so large HD videos never spike RAM, and prunes superseded copies cleanly.
class VinylOuterMediaStorage {
  const VinylOuterMediaStorage._();

  static const String _kFolderName = 'vinyl_outer_media';
  static const String _kFilePrefix = 'vinyl_outer_';

  /// Opens the native file picker filtered to images, videos, or both, copies
  /// the selected file into app-private storage, and returns its metadata.
  static Future<PickedVinylOuterMedia?> pickAndStore({
    bool allowImages = true,
    bool allowVideos = true,
  }) async {
    if (kIsWeb || (!allowImages && !allowVideos)) return null;
    try {
      final groups = <XTypeGroup>[
        if (allowImages && allowVideos)
          const XTypeGroup(
            label: 'Vinyl Background (Image or Video)',
            extensions: <String>[
              ...kVinylCustomImageExtensions,
              ...kVinylCustomVideoExtensions,
            ],
          ),
        if (allowImages)
          const XTypeGroup(
            label: 'Images',
            extensions: kVinylCustomImageExtensions,
          ),
        if (allowVideos)
          const XTypeGroup(
            label: 'Videos',
            extensions: kVinylCustomVideoExtensions,
          ),
      ];

      final picked = await openFile(acceptedTypeGroups: groups);
      if (picked == null) return null;

      final rawName = picked.name.trim().isNotEmpty
          ? picked.name.trim()
          : picked.path.split(RegExp(r'[/\\]')).last.trim();
      final kind = classifyVinylCustomMediaKind(
        rawName.isNotEmpty ? rawName : picked.path,
      );
      if (kind == VinylCustomMediaKind.none) return null;
      if (kind == VinylCustomMediaKind.image && !allowImages) return null;
      if (kind == VinylCustomMediaKind.video && !allowVideos) return null;

      final extMatch = RegExp(r'\.([a-zA-Z0-9]+)$').firstMatch(rawName);
      final ext = (extMatch?.group(1) ??
              (kind == VinylCustomMediaKind.video ? 'mp4' : 'png'))
          .toLowerCase();
      final displayName = rawName.isEmpty
          ? (kind == VinylCustomMediaKind.video
              ? 'Custom Video'
              : 'Custom Image')
          : rawName.replaceFirst(RegExp(r'\.[^.]+$'), '');

      final docsDir = await getApplicationDocumentsDirectory();
      final mediaDir = Directory(
        '${docsDir.path}${Platform.pathSeparator}$_kFolderName',
      );
      if (!mediaDir.existsSync()) {
        await mediaDir.create(recursive: true);
      }

      final ts = DateTime.now().millisecondsSinceEpoch;
      final destFile = File(
        '${mediaDir.path}${Platform.pathSeparator}$_kFilePrefix$ts.$ext',
      );

      // Stream copy so multi-megabyte videos don't exhaust memory.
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

      // Clean up older copies in our managed directory.
      _pruneOldCopies(mediaDir, keepPath: destFile.path);

      return PickedVinylOuterMedia(
        path: destFile.path,
        kind: kind,
        displayName: displayName,
      );
    } catch (_) {
      return null;
    }
  }

  /// Removes a previously stored one-off picked outer-vinyl media file if it
  /// lives inside our app-managed folder (never deletes cached R2 library downloads).
  static Future<void> deleteStoredMedia(String? filePath) async {
    if (kIsWeb || filePath == null || filePath.trim().isEmpty) return;
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final managedPrefix =
          '${docsDir.path}${Platform.pathSeparator}$_kFolderName';
      if (!filePath.startsWith(managedPrefix)) return;
      final file = File(filePath);
      final name = file.uri.pathSegments.isNotEmpty
          ? file.uri.pathSegments.last
          : '';
      if (!name.startsWith(_kFilePrefix)) return;
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {
      // Non-fatal cleanup
    }
  }

  static void _pruneOldCopies(Directory mediaDir, {required String keepPath}) {
    try {
      for (final entry in mediaDir.listSync()) {
        if (entry is File &&
            entry.path != keepPath &&
            entry.uri.pathSegments.last.startsWith(_kFilePrefix)) {
          entry.deleteSync();
        }
      }
    } catch (_) {
      // Non-fatal cleanup
    }
  }
}
