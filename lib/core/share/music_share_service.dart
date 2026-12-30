import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/media_track.dart';

enum ImageSaveResult { gallery, photos, file, download, cancelled, failed }

enum ShareMusicOutcome {
  sharedNative,
  copiedToClipboard,
  failed,
}

class ShareMusicResult {
  const ShareMusicResult({
    required this.outcome,
    required this.shareText,
    required this.feedbackMessage,
    this.shareUrl = '',
  });

  final ShareMusicOutcome outcome;
  final String shareText;
  final String shareUrl;
  final String feedbackMessage;

  bool get isSuccess => outcome != ShareMusicOutcome.failed;
}

typedef NativeShareInvoker = Future<bool> Function({
  required String text,
  required String subject,
  required String title,
});

typedef ClipboardWriter = Future<void> Function(String text);

/// Cross-platform music sharing service.
///
/// Opens the native Android (`ACTION_SEND`) or iOS (`UIActivityViewController`)
/// share sheet via `com.skift.app/share`, and falls back cleanly to copying
/// the formatted share link to the clipboard on Desktop, Web, or headless tests.
class MusicShareService {
  const MusicShareService({
    NativeShareInvoker? nativeShareInvoker,
    ClipboardWriter? clipboardWriter,
  })  : _nativeShareInvoker = nativeShareInvoker,
        _clipboardWriter = clipboardWriter;

  static const MethodChannel _channel = MethodChannel('com.skift.app/share');

  final NativeShareInvoker? _nativeShareInvoker;
  final ClipboardWriter? _clipboardWriter;

  /// Builds a canonical shareable URL for [track], preferring YouTube Music
  /// watch URLs when a `videoId` is present.
  static String buildShareUrl(MediaTrack track) {
    final vid = track.videoId?.trim() ?? '';
    if (vid.isNotEmpty) {
      return 'https://music.youtube.com/watch?v=${Uri.encodeQueryComponent(vid)}';
    }
    if (track.directStreamUrl.startsWith('http://') ||
        track.directStreamUrl.startsWith('https://')) {
      return track.directStreamUrl;
    }
    return '';
  }

  static String buildShareSubject(MediaTrack track) {
    final title = track.title.trim();
    final artist = track.artist.trim();
    if (title.isEmpty) return artist.isEmpty ? 'Shared from Skift' : artist;
    if (artist.isEmpty) return title;
    return '$title — $artist';
  }

  static String buildShareMessage(MediaTrack track) {
    final title =
        track.title.trim().isEmpty ? 'Untitled Track' : track.title.trim();
    final artist = track.artist.trim();
    final url = buildShareUrl(track);
    final headline = artist.isNotEmpty
        ? 'Listen to "$title" by $artist'
        : 'Listen to "$title"';
    if (url.isNotEmpty) {
      return '$headline\n$url';
    }
    return '$headline on Skift';
  }

  Future<ShareMusicResult> copyLink(MediaTrack track) async {
    final url = buildShareUrl(track);
    if (url.isEmpty) {
      return const ShareMusicResult(
        outcome: ShareMusicOutcome.failed,
        shareText: '',
        feedbackMessage: 'No music link available.',
      );
    }
    try {
      await (_clipboardWriter ?? _defaultClipboardWrite)(url);
      return ShareMusicResult(
        outcome: ShareMusicOutcome.copiedToClipboard,
        shareText: url,
        shareUrl: url,
        feedbackMessage: 'Music link copied to clipboard.',
      );
    } catch (_) {
      return ShareMusicResult(
        outcome: ShareMusicOutcome.failed,
        shareText: url,
        shareUrl: url,
        feedbackMessage: 'Could not copy music link.',
      );
    }
  }

  Future<ShareMusicResult> shareTrack(MediaTrack track) async {
    final shareUrl = buildShareUrl(track);
    final shareText = buildShareMessage(track);
    final subject = buildShareSubject(track);

    final invoker = _nativeShareInvoker ?? _defaultNativeShare;
    if (!kIsWeb) {
      try {
        final ok = await invoker(
          text: shareText,
          subject: subject,
          title: 'Share music',
        );
        if (ok) {
          return ShareMusicResult(
            outcome: ShareMusicOutcome.sharedNative,
            shareText: shareText,
            shareUrl: shareUrl,
            feedbackMessage: 'Opened share sheet for "${track.title}".',
          );
        }
      } on MissingPluginException {
        // Expected on Desktop/Web/tests without native share channel; fall back to clipboard.
      } on PlatformException {
        // Fall back to clipboard so the user can still paste and share immediately.
      } catch (_) {
        // Fall back to clipboard.
      }
    }

    try {
      final writer = _clipboardWriter ?? _defaultClipboardWrite;
      await writer(shareText);
      return ShareMusicResult(
        outcome: ShareMusicOutcome.copiedToClipboard,
        shareText: shareText,
        shareUrl: shareUrl,
        feedbackMessage: shareUrl.isNotEmpty
            ? 'Music link copied to clipboard.'
            : 'Track details copied to clipboard.',
      );
    } catch (_) {
      return ShareMusicResult(
        outcome: ShareMusicOutcome.failed,
        shareText: shareText,
        shareUrl: shareUrl,
        feedbackMessage: 'Could not share track right now.',
      );
    }
  }

  static Future<bool> _defaultNativeShare({
    required String text,
    required String subject,
    required String title,
  }) async {
    final result = await _channel.invokeMethod<bool>(
      'shareText',
      <String, dynamic>{
        'text': text,
        'subject': subject,
        'title': title,
      },
    );
    return result == true;
  }

  static Future<void> _defaultClipboardWrite(String text) {
    return Clipboard.setData(ClipboardData(text: text));
  }

  /// Optional test overrides for image gallery save and native image share.
  @visibleForTesting
  static Future<bool> Function({
    required Uint8List bytes,
    required String fileName,
    required String album,
  })? saveImageOverrideForTest;

  @visibleForTesting
  static Future<bool> Function({
    required Uint8List bytes,
    required String fileName,
    required String caption,
    required String title,
  })? shareImageOverrideForTest;

  /// Report the actual destination, including Android's Save As fallback.
  static Future<ImageSaveResult> saveImageToGallery({
    required Uint8List bytes,
    required String fileName,
    String album = 'Skift',
  }) async {
    if (bytes.isEmpty) return ImageSaveResult.failed;
    final testOverride = saveImageOverrideForTest;
    if (testOverride != null) {
      return await testOverride(bytes: bytes, fileName: fileName, album: album)
          ? ImageSaveResult.gallery
          : ImageSaveResult.failed;
    }
    try {
      if (kIsWeb ||
          (defaultTargetPlatform != TargetPlatform.android &&
              defaultTargetPlatform != TargetPlatform.iOS)) {
        final image =
            XFile.fromData(bytes, name: fileName, mimeType: 'image/png');
        if (kIsWeb) {
          await image.saveTo(fileName);
          return ImageSaveResult.download;
        }
        final destination = await getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const [
            XTypeGroup(label: 'PNG', extensions: ['png']),
          ],
        );
        if (destination == null) return ImageSaveResult.cancelled;
        await image.saveTo(destination.path);
        return ImageSaveResult.file;
      }
      final outcome = await _channel.invokeMethod<Object>(
        'saveImageToGallery',
        <String, dynamic>{
          'bytes': bytes,
          'fileName': fileName,
          'album': album,
        },
      );
      return switch (outcome) {
        true => ImageSaveResult.gallery,
        'photos' => ImageSaveResult.photos,
        'file' => ImageSaveResult.file,
        'cancelled' => ImageSaveResult.cancelled,
        _ => ImageSaveResult.failed,
      };
    } on Exception catch (error) {
      debugPrint('Lyric image export failed: $error');
      return ImageSaveResult.failed;
    }
  }

  /// Writes the PNG lyric card to `cacheDir`, exposes it via `FileProvider`,
  /// and launches Android's native `Intent.ACTION_SEND` (`image/png`) chooser.
  static Future<bool> shareImage({
    required Uint8List bytes,
    required String fileName,
    String caption = '',
    String title = 'Share lyric card',
  }) async {
    if (bytes.isEmpty) return false;
    final testOverride = shareImageOverrideForTest;
    if (testOverride != null) {
      return testOverride(
        bytes: bytes,
        fileName: fileName,
        caption: caption,
        title: title,
      );
    }
    if (kIsWeb) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'shareImage',
        <String, dynamic>{
          'bytes': bytes,
          'fileName': fileName,
          'caption': caption,
          'title': title,
        },
      );
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
