import 'dart:convert';

import 'music_download_controller.dart';

/// Shared constants for Skift Direct Wi-Fi Downloads Transfer.
class WifiTransferConstants {
  WifiTransferConstants._();

  static const int protocolVersion = 1;
  static const int discoveryPort = 45871;
  static const String discoveryMagic = 'skift_wifi_transfer_v1';
  static const String uriScheme = 'skift-transfer';
  static const int maxFileBytes = 350 * 1024 * 1024; // 350 MB per Hi-Res FLAC
  static const int maxCoverBytes = 4 * 1024 * 1024; // 4 MB cover safety cap
  static const Duration peerStaleTimeout = Duration(seconds: 7);
  static const Duration beaconInterval = Duration(milliseconds: 1200);
  static const Duration probeInterval = Duration(seconds: 2);
}

/// Active mode inside the Wi-Fi Transfer sheet.
enum WifiTransferMode {
  send,
  receive,
}

/// Per-track lifecycle during a Wi-Fi receive session.
enum WifiTransferItemStatus {
  pending,
  transferring,
  verifying,
  completed,
  skipped,
  failed,
  cancelled,
}

/// A nearby or manually entered Skift sender advertising downloaded songs.
class WifiTransferPeer {
  const WifiTransferPeer({
    required this.sessionId,
    required this.deviceName,
    required this.host,
    required this.port,
    required this.trackCount,
    required this.totalBytes,
    required this.lastSeenEpochMs,
    this.pin = '',
  });

  final String sessionId;
  final String deviceName;
  final String host;
  final int port;
  final int trackCount;
  final int totalBytes;
  final int lastSeenEpochMs;
  final String pin;

  String get endpointLabel => '$host:$port';

  String get formattedSize => formatTransferBytes(totalBytes);

  WifiTransferPeer copyWith({
    String? deviceName,
    String? host,
    int? port,
    int? trackCount,
    int? totalBytes,
    int? lastSeenEpochMs,
    String? pin,
  }) {
    return WifiTransferPeer(
      sessionId: sessionId,
      deviceName: deviceName ?? this.deviceName,
      host: host ?? this.host,
      port: port ?? this.port,
      trackCount: trackCount ?? this.trackCount,
      totalBytes: totalBytes ?? this.totalBytes,
      lastSeenEpochMs: lastSeenEpochMs ?? this.lastSeenEpochMs,
      pin: pin ?? this.pin,
    );
  }
}

/// Serializable track entry served in `/api/v1/manifest`.
class WifiTransferTrackItem {
  const WifiTransferTrackItem({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.fileName,
    required this.extension,
    required this.sizeBytes,
    required this.downloadedAtEpochMs,
    this.videoId = '',
    this.album = '',
    this.durationSec = 0,
    this.artworkUrl = '',
    this.formatLabel = '',
    this.providerLabel = 'YouTube Music',
    this.isLossless = false,
    this.accentSeed = 0,
    this.hasLocalCover = false,
    this.hasLyrics = false,
  });

  final String trackId;
  final String videoId;
  final String title;
  final String artist;
  final String album;
  final int durationSec;
  final String artworkUrl;
  final String formatLabel;
  final String providerLabel;
  final String fileName;
  final String extension;
  final int sizeBytes;
  final int downloadedAtEpochMs;
  final bool isLossless;
  final int accentSeed;
  final bool hasLocalCover;
  final bool hasLyrics;

  String get formattedSize => formatTransferBytes(sizeBytes);

  String get qualityBadge {
    if (isLossless) return 'FLAC';
    if (formatLabel.isNotEmpty) {
      return formatLabel.split('·').first.trim();
    }
    return extension.toUpperCase();
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'trackId': trackId,
      'videoId': videoId,
      'title': title,
      'artist': artist,
      'album': album,
      'durationSec': durationSec,
      'artworkUrl': artworkUrl,
      'formatLabel': formatLabel,
      'providerLabel': providerLabel,
      'fileName': fileName,
      'extension': extension,
      'sizeBytes': sizeBytes,
      'downloadedAtEpochMs': downloadedAtEpochMs,
      'isLossless': isLossless,
      'accentSeed': accentSeed,
      'hasLocalCover': hasLocalCover,
      'hasLyrics': hasLyrics,
    };
  }

  factory WifiTransferTrackItem.fromJson(Map<String, dynamic> json) {
    final id = (json['trackId'] ?? '').toString().trim();
    final rawExt = (json['extension'] ?? 'm4a')
        .toString()
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
        .toLowerCase();
    return WifiTransferTrackItem(
      trackId: id,
      videoId: (json['videoId'] ?? '').toString().trim(),
      title: (json['title'] ?? 'Untitled').toString().trim(),
      artist: (json['artist'] ?? 'Unknown Artist').toString().trim(),
      album: (json['album'] ?? '').toString().trim(),
      durationSec: _parseInt(json['durationSec']),
      artworkUrl: (json['artworkUrl'] ?? '').toString().trim(),
      formatLabel: (json['formatLabel'] ?? '').toString().trim(),
      providerLabel: (json['providerLabel'] ?? 'YouTube Music').toString().trim(),
      fileName: (json['fileName'] ?? '').toString().trim(),
      extension: rawExt.isEmpty ? 'm4a' : rawExt,
      sizeBytes: _parseInt(json['sizeBytes']),
      downloadedAtEpochMs: _parseInt(json['downloadedAtEpochMs']),
      isLossless: json['isLossless'] == true,
      accentSeed: _parseInt(json['accentSeed']) != 0
          ? _parseInt(json['accentSeed'])
          : id.hashCode,
      hasLocalCover: json['hasLocalCover'] == true,
      hasLyrics: json['hasLyrics'] == true,
    );
  }

  factory WifiTransferTrackItem.fromRecord(
    DownloadedTrackRecord record, {
    required int verifiedSizeBytes,
    required bool hasLocalCover,
    bool hasLyrics = false,
  }) {
    final normalizedPath = record.filePath.replaceAll('\\', '/');
    final slashIdx = normalizedPath.lastIndexOf('/');
    final baseName = slashIdx >= 0 && slashIdx < normalizedPath.length - 1
        ? normalizedPath.substring(slashIdx + 1)
        : 'track.m4a';
    final dotIdx = baseName.lastIndexOf('.');
    final ext = dotIdx > 0 && dotIdx < baseName.length - 1
        ? baseName
            .substring(dotIdx + 1)
            .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
            .toLowerCase()
        : (record.isLossless ? 'flac' : 'm4a');

    return WifiTransferTrackItem(
      trackId: record.trackId,
      videoId: record.videoId,
      title: record.title,
      artist: record.artist,
      album: record.album,
      durationSec: record.durationSec,
      artworkUrl: record.artworkUrl,
      formatLabel: record.formatLabel,
      providerLabel: record.providerLabel,
      fileName: baseName,
      extension: ext.isEmpty ? 'm4a' : ext,
      sizeBytes: verifiedSizeBytes,
      downloadedAtEpochMs: record.downloadedAtEpochMs,
      isLossless: record.isLossless,
      accentSeed: record.accentSeed,
      hasLocalCover: hasLocalCover,
      hasLyrics: hasLyrics,
    );
  }

  DownloadedTrackRecord toDownloadedRecord({
    required String localFilePath,
    required int savedSizeBytes,
    String localCoverPath = '',
  }) {
    return DownloadedTrackRecord(
      trackId: trackId,
      videoId: videoId,
      title: title,
      artist: artist,
      album: album,
      durationSec: durationSec,
      artworkUrl: artworkUrl,
      localCoverPath: localCoverPath,
      filePath: localFilePath,
      formatLabel: formatLabel,
      providerLabel: providerLabel,
      sizeBytes: savedSizeBytes,
      downloadedAtEpochMs: downloadedAtEpochMs > 0
          ? downloadedAtEpochMs
          : DateTime.now().millisecondsSinceEpoch,
      isLossless: isLossless,
      accentSeed: accentSeed != 0 ? accentSeed : trackId.hashCode,
    );
  }

  static int _parseInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}

/// Complete manifest returned by a sender device over Wi-Fi.
class WifiTransferManifest {
  const WifiTransferManifest({
    required this.version,
    required this.sessionId,
    required this.deviceName,
    required this.tracks,
  });

  final int version;
  final String sessionId;
  final String deviceName;
  final List<WifiTransferTrackItem> tracks;

  int get totalBytes =>
      tracks.fold<int>(0, (sum, item) => sum + item.sizeBytes);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': version,
        'sessionId': sessionId,
        'deviceName': deviceName,
        'tracks': tracks.map((t) => t.toJson()).toList(growable: false),
      };

  factory WifiTransferManifest.fromJson(Map<String, dynamic> json) {
    final rawTracks = json['tracks'];
    final parsedTracks = <WifiTransferTrackItem>[];
    if (rawTracks is List) {
      for (final entry in rawTracks) {
        if (entry is Map<String, dynamic>) {
          final item = WifiTransferTrackItem.fromJson(entry);
          if (item.trackId.isNotEmpty) {
            parsedTracks.add(item);
          }
        }
      }
    }
    return WifiTransferManifest(
      version: json['version'] is int ? json['version'] as int : 1,
      sessionId: (json['sessionId'] ?? '').toString().trim(),
      deviceName: (json['deviceName'] ?? 'Skift Device').toString().trim(),
      tracks: parsedTracks,
    );
  }
}

/// Live progress snapshot emitted during a receive transfer batch.
class WifiTransferProgressSnapshot {
  const WifiTransferProgressSnapshot({
    required this.totalTracks,
    required this.completedTracks,
    required this.skippedTracks,
    required this.failedTracks,
    required this.totalBytes,
    required this.transferredBytes,
    this.currentTrackId = '',
    this.currentTrackTitle = '',
    this.currentTrackArtist = '',
    this.currentTrackProgress = 0.0,
    this.bytesPerSecond = 0.0,
    this.speedHistoryMbps = const <double>[],
    this.activeTrackCount = 0,
    this.itemStatuses = const <String, WifiTransferItemStatus>{},
    this.itemErrors = const <String, String>{},
    this.isRunning = false,
    this.isCancelled = false,
  });

  final int totalTracks;
  final int completedTracks;
  final int skippedTracks;
  final int failedTracks;
  final int totalBytes;
  final int transferredBytes;
  final String currentTrackId;
  final String currentTrackTitle;
  final String currentTrackArtist;
  final double currentTrackProgress;
  final double bytesPerSecond;
  final List<double> speedHistoryMbps;
  final int activeTrackCount;
  final Map<String, WifiTransferItemStatus> itemStatuses;
  final Map<String, String> itemErrors;
  final bool isRunning;
  final bool isCancelled;

  int get processedTracks => completedTracks + skippedTracks + failedTracks;

  double get overallFraction {
    if (totalBytes > 0) {
      return (transferredBytes / totalBytes).clamp(0.0, 1.0);
    }
    if (totalTracks > 0) {
      return (processedTracks / totalTracks).clamp(0.0, 1.0);
    }
    return 0.0;
  }

  int? get estimatedRemainingSeconds {
    if (!isRunning || bytesPerSecond <= 1024) return null;
    final remaining = totalBytes - transferredBytes;
    if (remaining <= 0) return 0;
    return (remaining / bytesPerSecond).ceil();
  }

  String get formattedSpeed {
    if (bytesPerSecond <= 0) return '';
    final mbps = bytesPerSecond / (1024 * 1024);
    if (mbps >= 1.0) return '${mbps.toStringAsFixed(1)} MB/s';
    final kbps = bytesPerSecond / 1024;
    return '${kbps.toStringAsFixed(0)} KB/s';
  }

  String get formattedEta {
    final sec = estimatedRemainingSeconds;
    if (sec == null) return '';
    if (sec < 60) return '~${sec}s left';
    final m = sec ~/ 60;
    final s = sec % 60;
    return '~${m}m ${s}s left';
  }
}

/// Live telemetry reported on the Sender screen while serving files.
class WifiTransferSenderTelemetry {
  const WifiTransferSenderTelemetry({
    this.connectedReceiverName = '',
    this.currentTrackTitle = '',
    this.tracksServed = 0,
    this.bytesSent = 0,
    this.bytesPerSecond = 0.0,
    this.lastActivityEpochMs = 0,
  });

  final String connectedReceiverName;
  final String currentTrackTitle;
  final int tracksServed;
  final int bytesSent;
  final double bytesPerSecond;
  final int lastActivityEpochMs;

  bool get hasConnectedReceiver => connectedReceiverName.isNotEmpty;

  String get formattedSpeed {
    if (bytesPerSecond <= 0) return '';
    final mbps = bytesPerSecond / (1024 * 1024);
    if (mbps >= 1.0) return '${mbps.toStringAsFixed(1)} MB/s';
    return '${(bytesPerSecond / 1024).toStringAsFixed(0)} KB/s';
  }

  WifiTransferSenderTelemetry copyWith({
    String? connectedReceiverName,
    String? currentTrackTitle,
    int? tracksServed,
    int? bytesSent,
    double? bytesPerSecond,
    int? lastActivityEpochMs,
  }) {
    return WifiTransferSenderTelemetry(
      connectedReceiverName:
          connectedReceiverName ?? this.connectedReceiverName,
      currentTrackTitle: currentTrackTitle ?? this.currentTrackTitle,
      tracksServed: tracksServed ?? this.tracksServed,
      bytesSent: bytesSent ?? this.bytesSent,
      bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
      lastActivityEpochMs: lastActivityEpochMs ?? this.lastActivityEpochMs,
    );
  }
}

/// Parsed connection details from a QR code, transfer link, or manual IP:Port.
class ParsedWifiTransferTarget {
  const ParsedWifiTransferTarget({
    required this.host,
    required this.port,
    this.pin = '',
    this.deviceName = '',
  });

  final String host;
  final int port;
  final String pin;
  final String deviceName;
}

/// Pure helpers for building/parsing Wi-Fi transfer QR links and formatting PINs.
class WifiTransferLinkCodec {
  WifiTransferLinkCodec._();

  /// Encodes a compact, scannable transfer URI:
  /// `skift-transfer://192.168.1.42:54321?pin=482910&name=Pixel%209`
  static String encodeLink({
    required String host,
    required int port,
    required String pin,
    String deviceName = '',
  }) {
    final cleanPin = normalizePin(pin);
    final query = <String, String>{
      if (cleanPin.isNotEmpty) 'pin': cleanPin,
      if (deviceName.trim().isNotEmpty) 'name': deviceName.trim(),
    };
    return Uri(
      scheme: WifiTransferConstants.uriScheme,
      host: host.trim(),
      port: port,
      queryParameters: query.isEmpty ? null : query,
    ).toString();
  }

  /// Parses either a `skift-transfer://ip:port?pin=XXXXXX` URI, an `http://`
  /// URL, or a manual `ip:port` string. Returns `null` if invalid.
  static ParsedWifiTransferTarget? parseInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.contains('://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null || uri.host.isEmpty || !uri.hasPort) return null;
      if (uri.port < 1 || uri.port > 65535) return null;
      return ParsedWifiTransferTarget(
        host: uri.host.trim(),
        port: uri.port,
        pin: normalizePin(uri.queryParameters['pin'] ?? ''),
        deviceName: (uri.queryParameters['name'] ?? '').trim(),
      );
    }

    // Manual `192.168.1.42:54321` format.
    final lastColon = trimmed.lastIndexOf(':');
    if (lastColon <= 0 || lastColon == trimmed.length - 1) return null;
    final host = trimmed.substring(0, lastColon).trim();
    final port = int.tryParse(trimmed.substring(lastColon + 1).trim());
    if (host.isEmpty || port == null || port < 1 || port > 65535) return null;
    return ParsedWifiTransferTarget(host: host, port: port);
  }

  /// Strips non-digits and clamps a pairing PIN to 6 digits.
  static String normalizePin(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > 6) return digits.substring(0, 6);
    return digits;
  }

  /// Formats a 6-digit PIN as `123-456` for effortless reading across phones.
  static String formatPinDisplay(String raw) {
    final digits = normalizePin(raw);
    if (digits.length <= 3) return digits;
    return '${digits.substring(0, 3)}-${digits.substring(3)}';
  }

  /// Constant-time string comparison for 6-digit pairing PIN verification.
  static bool constantTimeEquals(String a, String b) {
    final ab = utf8.encode(a);
    final bb = utf8.encode(b);
    if (ab.length != bb.length) return false;
    var diff = 0;
    for (var i = 0; i < ab.length; i++) {
      diff |= ab[i] ^ bb[i];
    }
    return diff == 0;
  }
}

/// Human-readable byte size helper shared across sender & receiver UI.
String formatTransferBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const kb = 1024.0;
  const mb = 1024.0 * 1024.0;
  const gb = 1024.0 * 1024.0 * 1024.0;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
  if (bytes >= mb * 10) return '${(bytes / mb).toStringAsFixed(0)} MB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  if (bytes >= kb) return '${(bytes / kb).toStringAsFixed(0)} KB';
  return '$bytes B';
}
