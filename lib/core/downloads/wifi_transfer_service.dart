import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../local/private_cover_vault.dart';
import '../models/media_track.dart';
import '../network/direct_lyrics_client.dart';
import 'music_download_controller.dart';
import 'wifi_transfer_models.dart';

/// Exception thrown when Wi-Fi transfer authentication or transport fails.
class WifiTransferException implements Exception {
  const WifiTransferException(this.message, {this.isAuthError = false});

  final String message;
  final bool isAuthError;

  @override
  String toString() => 'WifiTransferException: $message';
}

/// Lightweight cancellation token for an in-flight Wi-Fi transfer batch.
class WifiTransferCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final copy = List<void Function()>.from(_listeners);
    _listeners.clear();
    for (final fn in copy) {
      try {
        fn();
      } catch (_) {}
    }
  }
}

/// Active local Wi-Fi network information for a Sender session.
class WifiSenderSessionInfo {
  const WifiSenderSessionInfo({
    required this.sessionId,
    required this.deviceName,
    required this.primaryHost,
    required this.allHosts,
    required this.port,
    required this.pin,
    required this.trackCount,
    required this.totalBytes,
  });

  final String sessionId;
  final String deviceName;
  final String primaryHost;
  final List<String> allHosts;
  final int port;
  final String pin;
  final int trackCount;
  final int totalBytes;

  String get transferLink => WifiTransferLinkCodec.encodeLink(
        host: primaryHost,
        port: port,
        pin: pin,
        deviceName: deviceName,
      );
}

/// Discovers usable local Wi-Fi / Hotspot IPv4 addresses ranked by LAN priority.
Future<List<String>> discoverLocalWifiIpv4Addresses() async {
  if (kIsWeb) return const <String>[];
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false,
    );
    final scored = <({String ip, int score})>[];
    for (final iface in interfaces) {
      final name = iface.name.toLowerCase();
      for (final addr in iface.addresses) {
        final ip = addr.address.trim();
        if (ip.isEmpty || ip.startsWith('127.') || ip.startsWith('169.254.')) {
          continue;
        }
        var score = 0;
        if (name.contains('wlan') ||
            name.contains('wifi') ||
            name.contains('wi-fi') ||
            name == 'en0' ||
            name.contains('ap') ||
            name.contains('swlan')) {
          score += 50;
        }
        if (name.contains('tun') ||
            name.contains('tap') ||
            name.contains('vpn') ||
            name.contains('docker') ||
            name.contains('vethernet') ||
            name.contains('vmnet') ||
            name.contains('vbox')) {
          score -= 40;
        }
        if (ip.startsWith('192.168.')) {
          score += 30;
        } else if (ip.startsWith('10.')) {
          score += 20;
        } else if (_isPrivate172(ip)) {
          score += 15;
        }
        scored.add((ip: ip, score: score));
      }
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    final unique = <String>[];
    for (final item in scored) {
      if (!unique.contains(item.ip)) {
        unique.add(item.ip);
      }
    }
    return unique;
  } catch (_) {
    return const <String>[];
  }
}

bool _isPrivate172(String ip) {
  final parts = ip.split('.');
  if (parts.length != 4 || parts[0] != '172') return false;
  final second = int.tryParse(parts[1]) ?? -1;
  return second >= 16 && second <= 31;
}

List<InternetAddress> _subnetBroadcastTargets(List<String> localIps) {
  final targets = <String>{'255.255.255.255'};
  for (final ip in localIps) {
    final parts = ip.split('.');
    if (parts.length == 4) {
      targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
    }
  }
  final out = <InternetAddress>[];
  for (final raw in targets) {
    final addr = InternetAddress.tryParse(raw);
    if (addr != null) out.add(addr);
  }
  return out;
}

/// Generates a friendly default device name for LAN discovery.
String resolveDefaultTransferDeviceName() {
  if (kIsWeb) return 'Skift Web';
  try {
    final host = Platform.localHostname.trim();
    if (host.isNotEmpty && host.toLowerCase() != 'localhost') {
      final clean = host.replaceAll('.local', '').trim();
      if (clean.isNotEmpty) return clean;
    }
  } catch (_) {}
  if (Platform.isAndroid) return 'Android Device';
  if (Platform.isIOS) return 'iPhone / iPad';
  if (Platform.isWindows) return 'Windows PC';
  if (Platform.isMacOS) return 'Mac';
  return 'Skift Device';
}

/// Direct Wi-Fi HTTP file server + UDP LAN beacon broadcaster for sending
/// downloaded songs directly to another Skift device.
class WifiTransferSender {
  WifiTransferSender({
    required this.readRecords,
    this.coverVault,
    this.lyricsClient,
    this.readIncludeCovers,
    this.readIncludeLyrics,
    this.onTelemetry,
    this.corruptAudioForTest = false,
  });

  final List<DownloadedTrackRecord> Function() readRecords;
  final PrivateCoverVault? coverVault;
  final DirectLyricsClient? lyricsClient;
  final bool Function()? readIncludeCovers;
  final bool Function()? readIncludeLyrics;
  final void Function(WifiTransferSenderTelemetry telemetry)? onTelemetry;

  bool get _includeCovers => readIncludeCovers?.call() ?? true;
  bool get _includeLyrics => readIncludeLyrics?.call() ?? true;

  /// Visible for tests only: intentionally flips bytes while keeping the real
  /// SHA-256 header to prove receiver integrity checks reject corrupted files.
  @visibleForTesting
  final bool corruptAudioForTest;

  HttpServer? _server;
  RawDatagramSocket? _udpSocket;
  Timer? _beaconTimer;
  WifiSenderSessionInfo? _session;
  final Map<String, String> _sha256Cache = <String, String>{};
  WifiTransferSenderTelemetry _telemetry = const WifiTransferSenderTelemetry();

  bool get isRunning => _server != null && _session != null;
  WifiSenderSessionInfo? get session => _session;
  WifiTransferSenderTelemetry get telemetry => _telemetry;

  static String _generatePin() {
    final rng = Random.secure();
    final value = rng.nextInt(1000000);
    return value.toString().padLeft(6, '0');
  }

  static String _generateSessionId() {
    final rng = Random.secure();
    final bytes = List<int>.generate(8, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Starts the local HTTP streaming server and optional UDP LAN beacon.
  Future<WifiSenderSessionInfo> start({
    String? deviceName,
    int port = 0,
    InternetAddress? bindAddress,
    bool enableUdpDiscovery = true,
  }) async {
    await stop();
    if (kIsWeb) {
      throw const WifiTransferException(
        'Direct Wi-Fi transfer requires the native Android, iOS, or desktop app.',
      );
    }

    final cleanName = (deviceName ?? '').trim().isNotEmpty
        ? deviceName!.trim()
        : resolveDefaultTransferDeviceName();
    final pin = _generatePin();
    final sessionId = _generateSessionId();

    final server = await HttpServer.bind(
      bindAddress ?? InternetAddress.anyIPv4,
      port,
      shared: false,
    );
    _server = server;

    final hosts = await discoverLocalWifiIpv4Addresses();
    final primaryHost = bindAddress != null && !bindAddress.isLoopback
        ? bindAddress.address
        : (hosts.isNotEmpty ? hosts.first : InternetAddress.loopbackIPv4.address);

    final validItems = await _collectValidTrackItems();
    final totalBytes =
        validItems.fold<int>(0, (sum, item) => sum + item.sizeBytes);

    final info = WifiSenderSessionInfo(
      sessionId: sessionId,
      deviceName: cleanName,
      primaryHost: primaryHost,
      allHosts: hosts.isNotEmpty ? hosts : <String>[primaryHost],
      port: server.port,
      pin: pin,
      trackCount: validItems.length,
      totalBytes: totalBytes,
    );
    _session = info;
    _telemetry = const WifiTransferSenderTelemetry();
    _emitTelemetry();

    unawaited(_serveLoop(server));

    if (enableUdpDiscovery && primaryHost != InternetAddress.loopbackIPv4.address) {
      await _startUdpBeacon(info);
    }

    return info;
  }

  Future<void> _startUdpBeacon(WifiSenderSessionInfo info) async {
    try {
      RawDatagramSocket? sock;
      try {
        sock = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          WifiTransferConstants.discoveryPort,
          reuseAddress: true,
        );
      } catch (_) {
        sock = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          0,
          reuseAddress: true,
        );
      }
      sock.broadcastEnabled = true;
      _udpSocket = sock;

      final broadcastTargets = _subnetBroadcastTargets(info.allHosts);

      void sendBeaconTo(InternetAddress target, int targetPort) {
        final current = _session;
        if (current == null || _udpSocket == null) return;
        final payload = utf8.encode(
          jsonEncode(<String, dynamic>{
            'magic': WifiTransferConstants.discoveryMagic,
            'type': 'beacon',
            'version': WifiTransferConstants.protocolVersion,
            'sessionId': current.sessionId,
            'deviceName': current.deviceName,
            'host': current.primaryHost,
            'port': current.port,
            'trackCount': current.trackCount,
            'totalBytes': current.totalBytes,
          }),
        );
        try {
          _udpSocket!.send(payload, target, targetPort);
        } catch (_) {}
      }

      void broadcastAll() {
        for (final target in broadcastTargets) {
          sendBeaconTo(target, WifiTransferConstants.discoveryPort);
        }
      }

      sock.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dgram = sock?.receive();
        if (dgram == null) return;
        try {
          final decoded = jsonDecode(utf8.decode(dgram.data));
          if (decoded is Map<String, dynamic> &&
              decoded['magic'] == WifiTransferConstants.discoveryMagic &&
              decoded['type'] == 'probe') {
            sendBeaconTo(dgram.address, dgram.port);
          }
        } catch (_) {}
      });

      broadcastAll();
      _beaconTimer = Timer.periodic(
        WifiTransferConstants.beaconInterval,
        (_) => broadcastAll(),
      );
    } catch (_) {
      // UDP broadcast may be unavailable on restricted networks; HTTP + PIN/QR
      // still works seamlessly.
    }
  }

  Future<void> _serveLoop(HttpServer server) async {
    await for (final request in server) {
      unawaited(_handleRequest(request));
    }
  }

  bool _isAuthorized(HttpRequest request) {
    final activePin = _session?.pin ?? '';
    if (activePin.isEmpty) return false;
    final provided =
        WifiTransferLinkCodec.normalizePin(request.headers.value('x-skift-pin') ?? '');
    if (provided.isEmpty) return false;
    return WifiTransferLinkCodec.constantTimeEquals(provided, activePin);
  }

  void _recordReceiverHeader(HttpRequest request) {
    final receiver = (request.headers.value('x-skift-device') ?? '').trim();
    if (receiver.isEmpty) return;
    if (_telemetry.connectedReceiverName != receiver) {
      _telemetry = _telemetry.copyWith(
        connectedReceiverName: receiver,
        lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
      );
      _emitTelemetry();
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    response.headers.set('Cache-Control', 'no-store');
    try {
      if (request.method != 'GET') {
        response.statusCode = HttpStatus.methodNotAllowed;
        response.write(jsonEncode(<String, dynamic>{'error': 'Method not allowed'}));
        await response.close();
        return;
      }

      if (!_isAuthorized(request)) {
        response.statusCode = HttpStatus.unauthorized;
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(<String, dynamic>{'error': 'Invalid pairing PIN'}));
        await response.close();
        return;
      }

      _recordReceiverHeader(request);

      final segments = request.uri.pathSegments;
      // /api/v1/ping
      if (segments.length == 3 &&
          segments[0] == 'api' &&
          segments[1] == 'v1' &&
          segments[2] == 'ping') {
        final items = await _collectValidTrackItems();
        final totalBytes =
            items.fold<int>(0, (sum, item) => sum + item.sizeBytes);
        response.statusCode = HttpStatus.ok;
        response.headers.contentType = ContentType.json;
        response.write(
          jsonEncode(<String, dynamic>{
            'ok': true,
            'version': WifiTransferConstants.protocolVersion,
            'sessionId': _session?.sessionId ?? '',
            'deviceName': _session?.deviceName ?? '',
            'trackCount': items.length,
            'totalBytes': totalBytes,
          }),
        );
        await response.close();
        return;
      }

      // /api/v1/manifest
      if (segments.length == 3 &&
          segments[0] == 'api' &&
          segments[1] == 'v1' &&
          segments[2] == 'manifest') {
        final items = await _collectValidTrackItems();
        final manifest = WifiTransferManifest(
          version: WifiTransferConstants.protocolVersion,
          sessionId: _session?.sessionId ?? '',
          deviceName: _session?.deviceName ?? '',
          tracks: items,
        );
        response.statusCode = HttpStatus.ok;
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(manifest.toJson()));
        await response.close();
        return;
      }

      // /api/v1/tracks/<encodedTrackId>/audio|cover
      if (segments.length == 5 &&
          segments[0] == 'api' &&
          segments[1] == 'v1' &&
          segments[2] == 'tracks') {
        final trackId = Uri.decodeComponent(segments[3]);
        final assetKind = segments[4];
        final record = _findRecordById(trackId);
        if (record == null) {
          response.statusCode = HttpStatus.notFound;
          response.write(jsonEncode(<String, dynamic>{'error': 'Track not found'}));
          await response.close();
          return;
        }
        if (assetKind == 'audio') {
          await _streamAudioFile(record, response);
          return;
        }
        if (assetKind == 'cover') {
          await _streamCoverFile(record, response);
          return;
        }
        if (assetKind == 'lyrics') {
          await _streamLyricsPayload(record, response);
          return;
        }
      }

      response.statusCode = HttpStatus.notFound;
      response.write(jsonEncode(<String, dynamic>{'error': 'Not found'}));
      await response.close();
    } catch (_) {
      try {
        response.statusCode = HttpStatus.internalServerError;
        await response.close();
      } catch (_) {}
    }
  }

  DownloadedTrackRecord? _findRecordById(String trackId) {
    for (final rec in readRecords()) {
      if (rec.trackId == trackId) return rec;
    }
    return null;
  }

  Future<String?> _resolveCoverPath(DownloadedTrackRecord record) async {
    if (record.localCoverPath.isNotEmpty) {
      final f = File(record.localCoverPath);
      if (await f.exists()) return f.path;
    }
    if (coverVault != null) {
      final cached =
          await coverVault!.getCachedPrivateCoverPath(record.toMediaTrack());
      if (cached != null && await File(cached).exists()) return cached;
    }
    return null;
  }

  Future<Map<String, dynamic>?> _resolveLyricsPayload(
    DownloadedTrackRecord record,
  ) async {
    if (!_includeLyrics) return null;
    if (lyricsClient != null) {
      return lyricsClient!.exportOfflineLyricsForTransfer(
        record.toMediaTrack(),
      );
    }
    // Standalone fallback: sidecar .lrc file next to the audio file.
    final dotIdx = record.filePath.lastIndexOf('.');
    if (dotIdx > 0) {
      final sidecar = File('${record.filePath.substring(0, dotIdx)}.lrc');
      try {
        if (await sidecar.exists()) {
          final raw = await sidecar.readAsString();
          if (raw.trim().isNotEmpty && raw.length <= 512 * 1024) {
            return <String, dynamic>{'lrcText': raw};
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Future<List<WifiTransferTrackItem>> _collectValidTrackItems() async {
    final records = readRecords();
    final items = <WifiTransferTrackItem>[];
    for (final rec in records) {
      if (rec.trackId.isEmpty || rec.filePath.isEmpty) continue;
      final file = File(rec.filePath);
      if (!await file.exists()) continue;
      final len = await file.length();
      if (len <= 0 || len > WifiTransferConstants.maxFileBytes) continue;
      final coverPath = _includeCovers ? await _resolveCoverPath(rec) : null;
      final lyricsPayload =
          _includeLyrics ? await _resolveLyricsPayload(rec) : null;
      items.add(
        WifiTransferTrackItem.fromRecord(
          rec,
          verifiedSizeBytes: len,
          hasLocalCover: coverPath != null,
          hasLyrics: lyricsPayload != null,
        ),
      );
    }
    return items;
  }

  Future<String> _computeSha256Hex(File file) async {
    final stat = await file.stat();
    final cacheKey =
        '${file.path}|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
    final cached = _sha256Cache[cacheKey];
    if (cached != null) return cached;
    final digest = await sha256.bind(file.openRead()).first;
    final hex = digest.toString();
    _sha256Cache[cacheKey] = hex;
    return hex;
  }

  Future<void> _streamAudioFile(
    DownloadedTrackRecord record,
    HttpResponse response,
  ) async {
    final file = File(record.filePath);
    if (!await file.exists()) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }

    final length = await file.length();
    final digestHex = await _computeSha256Hex(file);
    final normalized = record.filePath.replaceAll('\\', '/');
    final fileName = normalized.contains('/')
        ? normalized.substring(normalized.lastIndexOf('/') + 1)
        : normalized;

    response.statusCode = HttpStatus.ok;
    response.headers.set(HttpHeaders.contentTypeHeader, 'application/octet-stream');
    response.headers.set(HttpHeaders.contentLengthHeader, length.toString());
    response.headers.set('X-Skift-Sha256', digestHex);
    response.headers.set('X-Skift-Filename', Uri.encodeComponent(fileName));

    _telemetry = _telemetry.copyWith(
      currentTrackTitle: record.title,
      lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
    _emitTelemetry();

    final sw = Stopwatch()..start();
    var sentForFile = 0;
    var lastEmitMs = 0;

    await for (final chunk in file.openRead()) {
      if (corruptAudioForTest && sentForFile == 0 && chunk.isNotEmpty) {
        final mutated = Uint8List.fromList(chunk);
        mutated[0] = mutated[0] ^ 0xFF;
        response.add(mutated);
      } else {
        response.add(chunk);
      }
      sentForFile += chunk.length;
      final nowMs = sw.elapsedMilliseconds;
      if (nowMs - lastEmitMs >= 150) {
        lastEmitMs = nowMs;
        final secs = nowMs / 1000.0;
        final speed = secs > 0 ? sentForFile / secs : 0.0;
        _telemetry = _telemetry.copyWith(
          bytesSent: _telemetry.bytesSent + chunk.length,
          bytesPerSecond: speed,
          lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
        );
        _emitTelemetry();
      } else {
        _telemetry = _telemetry.copyWith(
          bytesSent: _telemetry.bytesSent + chunk.length,
        );
      }
    }

    await response.flush();
    await response.close();

    _telemetry = _telemetry.copyWith(
      tracksServed: _telemetry.tracksServed + 1,
      lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
    _emitTelemetry();
  }

  Future<void> _streamCoverFile(
    DownloadedTrackRecord record,
    HttpResponse response,
  ) async {
    if (!_includeCovers) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    final coverPath = await _resolveCoverPath(record);
    if (coverPath == null) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    final file = File(coverPath);
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > WifiTransferConstants.maxCoverBytes) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    response.statusCode = HttpStatus.ok;
    response.headers.set(HttpHeaders.contentTypeHeader, 'application/octet-stream');
    response.headers.set(HttpHeaders.contentLengthHeader, bytes.length.toString());
    response.add(bytes);
    await response.close();
  }

  Future<void> _streamLyricsPayload(
    DownloadedTrackRecord record,
    HttpResponse response,
  ) async {
    final payload = await _resolveLyricsPayload(record);
    if (payload == null) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    final encoded = utf8.encode(jsonEncode(payload));
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.json;
    response.headers.set(
      HttpHeaders.contentLengthHeader,
      encoded.length.toString(),
    );
    response.add(encoded);
    await response.close();
  }

  void _emitTelemetry() {
    onTelemetry?.call(_telemetry);
  }

  /// Stops the HTTP server, cancels UDP broadcasting, and releases all sockets.
  Future<void> stop() async {
    _beaconTimer?.cancel();
    _beaconTimer = null;
    try {
      _udpSocket?.close();
    } catch (_) {}
    _udpSocket = null;
    final srv = _server;
    _server = null;
    _session = null;
    _sha256Cache.clear();
    if (srv != null) {
      try {
        await srv.close(force: true);
      } catch (_) {}
    }
  }
}

/// Direct Wi-Fi LAN discovery listener and streaming receiver client that writes
/// incoming songs straight into `SkiftDownloads`, verifies SHA-256 + FLAC
/// headers, saves offline artwork to `PrivateCoverVault`, and registers every
/// track directly into `MusicDownloadController`.
class WifiTransferReceiver {
  WifiTransferReceiver({
    this.localDeviceName,
  });

  final String? localDeviceName;

  RawDatagramSocket? _udpSocket;
  Timer? _probeTimer;
  Timer? _pruneTimer;
  final Map<String, WifiTransferPeer> _peers = <String, WifiTransferPeer>{};
  void Function(List<WifiTransferPeer> peers)? _onPeersChanged;

  String get _resolvedDeviceName =>
      (localDeviceName ?? '').trim().isNotEmpty
          ? localDeviceName!.trim()
          : resolveDefaultTransferDeviceName();

  /// Starts listening for nearby Skift senders on the local Wi-Fi network.
  Future<void> startDiscovery(
    void Function(List<WifiTransferPeer> peers) onPeersChanged,
  ) async {
    await stopDiscovery();
    if (kIsWeb) return;
    _onPeersChanged = onPeersChanged;

    try {
      RawDatagramSocket? sock;
      try {
        sock = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          WifiTransferConstants.discoveryPort,
          reuseAddress: true,
        );
      } catch (_) {
        sock = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          0,
          reuseAddress: true,
        );
      }
      sock.broadcastEnabled = true;
      _udpSocket = sock;

      final localIps = await discoverLocalWifiIpv4Addresses();
      final broadcastTargets = _subnetBroadcastTargets(localIps);

      sock.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dgram = sock?.receive();
        if (dgram == null) return;
        _handleDatagram(dgram, localIps);
      });

      void sendProbes() {
        if (_udpSocket == null) return;
        final payload = utf8.encode(
          jsonEncode(<String, dynamic>{
            'magic': WifiTransferConstants.discoveryMagic,
            'type': 'probe',
            'version': WifiTransferConstants.protocolVersion,
          }),
        );
        for (final target in broadcastTargets) {
          try {
            _udpSocket!.send(payload, target, WifiTransferConstants.discoveryPort);
          } catch (_) {}
        }
      }

      sendProbes();
      _probeTimer = Timer.periodic(
        WifiTransferConstants.probeInterval,
        (_) => sendProbes(),
      );
      _pruneTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _pruneStalePeers(),
      );
    } catch (_) {
      // Discovery is best-effort; manual IP:Port + PIN always works.
    }
  }

  void _handleDatagram(Datagram dgram, List<String> localIps) {
    try {
      final decoded = jsonDecode(utf8.decode(dgram.data));
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['magic'] != WifiTransferConstants.discoveryMagic ||
          decoded['type'] != 'beacon') {
        return;
      }
      final sessionId = (decoded['sessionId'] ?? '').toString().trim();
      final advertisedHost = (decoded['host'] ?? '').toString().trim();
      final host = advertisedHost.isNotEmpty
          ? advertisedHost
          : dgram.address.address;
      final port = decoded['port'] is int ? decoded['port'] as int : 0;
      if (sessionId.isEmpty || host.isEmpty || port < 1 || port > 65535) {
        return;
      }
      // Ignore our own device if it somehow echoes broadcast packets.
      if (localIps.contains(host)) return;

      final peer = WifiTransferPeer(
        sessionId: sessionId,
        deviceName: (decoded['deviceName'] ?? 'Skift Device').toString().trim(),
        host: host,
        port: port,
        trackCount: decoded['trackCount'] is int ? decoded['trackCount'] as int : 0,
        totalBytes: decoded['totalBytes'] is int ? decoded['totalBytes'] as int : 0,
        lastSeenEpochMs: DateTime.now().millisecondsSinceEpoch,
      );
      _peers[sessionId] = peer;
      _emitPeers();
    } catch (_) {}
  }

  void _pruneStalePeers() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final maxAge = WifiTransferConstants.peerStaleTimeout.inMilliseconds;
    var removed = false;
    _peers.removeWhere((_, peer) {
      final stale = (now - peer.lastSeenEpochMs) > maxAge;
      if (stale) removed = true;
      return stale;
    });
    if (removed) _emitPeers();
  }

  void _emitPeers() {
    final sorted = _peers.values.toList(growable: false)
      ..sort((a, b) => a.deviceName.compareTo(b.deviceName));
    _onPeersChanged?.call(sorted);
  }

  Future<void> stopDiscovery() async {
    _probeTimer?.cancel();
    _probeTimer = null;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    try {
      _udpSocket?.close();
    } catch (_) {}
    _udpSocket = null;
    _peers.clear();
    _onPeersChanged = null;
  }

  /// Connects to a sender over Wi-Fi, verifies the 6-digit PIN, and fetches the
  /// full manifest of downloadable tracks.
  Future<WifiTransferManifest> fetchManifest({
    required String host,
    required int port,
    required String pin,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final cleanPin = WifiTransferLinkCodec.normalizePin(pin);
    if (cleanPin.length != 6) {
      throw const WifiTransferException(
        'Enter the 6-digit pairing PIN shown on the sender device.',
        isAuthError: true,
      );
    }

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final uri = Uri(
        scheme: 'http',
        host: host.trim(),
        port: port,
        path: '/api/v1/manifest',
      );
      final req = await client.getUrl(uri).timeout(timeout);
      req.headers.set('X-Skift-Pin', cleanPin);
      req.headers.set('X-Skift-Device', _resolvedDeviceName);
      final res = await req.close().timeout(timeout);
      final body = await utf8.decodeStream(res).timeout(timeout);

      if (res.statusCode == HttpStatus.unauthorized) {
        throw const WifiTransferException(
          'Incorrect 6-digit PIN — check the code on the sender device.',
          isAuthError: true,
        );
      }
      if (res.statusCode != HttpStatus.ok) {
        throw WifiTransferException(
          'Sender returned HTTP ${res.statusCode}.',
        );
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const WifiTransferException('Invalid manifest received from sender.');
      }
      return WifiTransferManifest.fromJson(decoded);
    } on WifiTransferException {
      rethrow;
    } on TimeoutException {
      throw const WifiTransferException(
        'Connection timed out. Make sure both devices are on the same Wi-Fi or Mobile Hotspot.',
      );
    } on SocketException catch (e) {
      throw WifiTransferException(
        'Could not reach sender (${e.message}). Check Wi-Fi connection and IP:Port.',
      );
    } catch (e) {
      throw WifiTransferException('Failed to connect: $e');
    } finally {
      client.close(force: true);
    }
  }

  /// Checks whether [item] is already downloaded and valid on disk locally.
  static bool isAlreadyDownloadedLocally(
    WifiTransferTrackItem item,
    MusicDownloadState state, {
    int minValidBytes = 8 * 1024,
  }) {
    final probe = MediaTrack(
      id: item.trackId,
      title: item.title,
      artist: item.artist,
      provider: TrackProvider.local,
      videoId: item.videoId.isNotEmpty ? item.videoId : null,
    );
    final existing = state.recordFor(probe);
    if (existing == null || existing.filePath.isEmpty) return false;
    final file = File(existing.filePath);
    if (!file.existsSync()) return false;
    try {
      return file.lengthSync() >= minValidBytes;
    } catch (_) {
      return false;
    }
  }

  /// Streams all selected tracks directly from the sender into the receiver's
  /// `SkiftDownloads` folder using bounded parallel Wi-Fi pipelining, verifies
  /// SHA-256 + FLAC headers, imports offline artwork into `PrivateCoverVault`,
  /// and registers every track directly in `MusicDownloadController`.
  Future<WifiTransferProgressSnapshot> transferTracks({
    required String host,
    required int port,
    required String pin,
    required List<WifiTransferTrackItem> tracks,
    required MusicDownloadController downloadController,
    PrivateCoverVault? coverVault,
    DirectLyricsClient? lyricsClient,
    bool includeCovers = true,
    bool includeLyrics = true,
    bool overwriteExisting = false,
    WifiTransferCancelToken? cancelToken,
    void Function(WifiTransferProgressSnapshot snapshot)? onProgress,
    int maxRetriesPerTrack = 1,
    int concurrency = 2,
  }) async {
    final token = cancelToken ?? WifiTransferCancelToken();
    final cleanPin = WifiTransferLinkCodec.normalizePin(pin);
    final downloadsDir = await downloadController.ensureDownloadsDirectory();
    if (downloadsDir == null) {
      throw const WifiTransferException(
        'Downloads folder is not writable on this device.',
      );
    }

    final workerCount = tracks.isEmpty
        ? 1
        : concurrency.clamp(1, min(3, tracks.length)).toInt();
    final statuses = <String, WifiTransferItemStatus>{
      for (final item in tracks) item.trackId: WifiTransferItemStatus.pending,
    };
    final errors = <String, String>{};
    final inFlightBytes = <String, int>{};
    final reservedPaths = <String>{};
    final totalBytes =
        tracks.fold<int>(0, (sum, item) => sum + item.sizeBytes);

    var completedCount = 0;
    var skippedCount = 0;
    var failedCount = 0;
    var baseTransferredBytes = 0;
    var emaSpeedBps = 0.0;
    final speedHistory = <double>[];
    var latestTrackId = '';
    var latestTrackTitle = '';
    var latestTrackArtist = '';
    var latestTrackProgress = 0.0;

    final batchSw = Stopwatch()..start();
    var lastSpeedSampleMs = 0;
    var lastSpeedSampleBytes = 0;
    var lastEmitMs = -1000;

    int totalCurrentBytes() {
      var activeSum = 0;
      for (final v in inFlightBytes.values) {
        activeSum += v;
      }
      return (baseTransferredBytes + activeSum).clamp(0, totalBytes);
    }

    void updateCombinedSpeed({bool forceSample = false}) {
      final nowMs = batchSw.elapsedMilliseconds;
      final deltaMs = nowMs - lastSpeedSampleMs;
      if (!forceSample && deltaMs < 180) return;
      final curBytes = totalCurrentBytes();
      final deltaBytes = max(0, curBytes - lastSpeedSampleBytes);
      if (deltaMs > 0 && deltaBytes > 0) {
        final instantBps = deltaBytes * 1000.0 / deltaMs;
        emaSpeedBps = emaSpeedBps <= 0
            ? instantBps
            : (emaSpeedBps * 0.68 + instantBps * 0.32);
        speedHistory.add(emaSpeedBps / (1024 * 1024));
        if (speedHistory.length > 24) {
          speedHistory.removeAt(0);
        }
      }
      lastSpeedSampleMs = nowMs;
      lastSpeedSampleBytes = curBytes;
    }

    WifiTransferProgressSnapshot buildSnapshot({bool isRunning = true}) {
      return WifiTransferProgressSnapshot(
        totalTracks: tracks.length,
        completedTracks: completedCount,
        skippedTracks: skippedCount,
        failedTracks: failedCount,
        totalBytes: totalBytes,
        transferredBytes: totalCurrentBytes(),
        currentTrackId: latestTrackId,
        currentTrackTitle: latestTrackTitle,
        currentTrackArtist: latestTrackArtist,
        currentTrackProgress: latestTrackProgress.clamp(0.0, 1.0),
        bytesPerSecond: emaSpeedBps,
        speedHistoryMbps: List<double>.unmodifiable(speedHistory),
        activeTrackCount: inFlightBytes.length,
        itemStatuses: Map<String, WifiTransferItemStatus>.unmodifiable(statuses),
        itemErrors: Map<String, String>.unmodifiable(errors),
        isRunning: isRunning,
        isCancelled: token.isCancelled,
      );
    }

    void emitProgress({bool force = false, bool isRunning = true}) {
      final nowMs = batchSw.elapsedMilliseconds;
      if (!force && nowMs - lastEmitMs < 85) return;
      lastEmitMs = nowMs;
      onProgress?.call(buildSnapshot(isRunning: isRunning));
    }

    emitProgress(force: true, isRunning: true);

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..idleTimeout = const Duration(seconds: 20)
      ..maxConnectionsPerHost = workerCount + 2;

    void abortClient() {
      client.close(force: true);
    }

    token.addListener(abortClient);

    var nextIndex = 0;

    Future<void> runWorker() async {
      while (true) {
        if (nextIndex >= tracks.length) return;
        final item = tracks[nextIndex++];

        if (token.isCancelled) {
          statuses[item.trackId] = WifiTransferItemStatus.cancelled;
          continue;
        }

        final alreadyPresent = isAlreadyDownloadedLocally(
          item,
          downloadController.currentSnapshot,
          minValidBytes: downloadController.minValidFileBytes,
        );
        if (alreadyPresent && !overwriteExisting) {
          statuses[item.trackId] = WifiTransferItemStatus.skipped;
          skippedCount += 1;
          baseTransferredBytes += item.sizeBytes;
          emitProgress(force: true, isRunning: true);
          continue;
        }

        var succeeded = false;
        String? lastFailure;

        for (var attempt = 0; attempt <= maxRetriesPerTrack; attempt++) {
          if (token.isCancelled) break;
          statuses[item.trackId] = WifiTransferItemStatus.transferring;
          inFlightBytes[item.trackId] = 0;
          latestTrackId = item.trackId;
          latestTrackTitle = item.title;
          latestTrackArtist = item.artist;
          latestTrackProgress = 0.0;
          emitProgress(force: true, isRunning: true);

          final targetFile = _resolveTargetFile(
            downloadsDir,
            item,
            downloadController.currentSnapshot,
            overwriteExisting: overwriteExisting,
            reservedPaths: reservedPaths,
          );
          reservedPaths.add(targetFile.path);
          final partFile = File('${targetFile.path}.skift_part');

          try {
            final savedBytes = await _downloadAndVerifyTrack(
              client: client,
              host: host,
              port: port,
              pin: cleanPin,
              item: item,
              partFile: partFile,
              minValidBytes: downloadController.minValidFileBytes,
              cancelToken: token,
              onChunk: (received, expectedTotal, instantBps) {
                inFlightBytes[item.trackId] = received;
                latestTrackId = item.trackId;
                latestTrackTitle = item.title;
                latestTrackArtist = item.artist;
                latestTrackProgress = expectedTotal > 0
                    ? (received / expectedTotal).clamp(0.0, 1.0)
                    : 0.0;
                updateCombinedSpeed();
                emitProgress(isRunning: true);
              },
            );

            if (token.isCancelled) {
              await _deleteQuietly(partFile);
              reservedPaths.remove(targetFile.path);
              break;
            }

            inFlightBytes[item.trackId] = savedBytes;
            statuses[item.trackId] = WifiTransferItemStatus.verifying;
            latestTrackId = item.trackId;
            latestTrackTitle = item.title;
            latestTrackArtist = item.artist;
            latestTrackProgress = 1.0;
            updateCombinedSpeed(forceSample: true);
            emitProgress(force: true, isRunning: true);

            // Atomic commit into downloads directory.
            if (await targetFile.exists()) {
              await targetFile.delete();
            }
            await partFile.rename(targetFile.path);

            // Transfer offline cover art into PrivateCoverVault (when enabled).
            var localCoverPath = '';
            if (includeCovers &&
                item.hasLocalCover &&
                coverVault != null &&
                !token.isCancelled) {
              localCoverPath = await _fetchAndSaveCover(
                client: client,
                host: host,
                port: port,
                pin: cleanPin,
                item: item,
                localFilePath: targetFile.path,
                coverVault: coverVault,
              );
            }

            // Transfer synced/sidecar lyrics (when enabled).
            if (includeLyrics && item.hasLyrics && !token.isCancelled) {
              await _fetchAndSaveLyrics(
                client: client,
                host: host,
                port: port,
                pin: cleanPin,
                item: item,
                localFilePath: targetFile.path,
                lyricsClient: lyricsClient,
              );
            }

            final record = item.toDownloadedRecord(
              localFilePath: targetFile.path,
              savedSizeBytes: savedBytes,
              localCoverPath: localCoverPath,
            );
            await downloadController.importTransferredDownload(record);

            inFlightBytes.remove(item.trackId);
            statuses[item.trackId] = WifiTransferItemStatus.completed;
            completedCount += 1;
            baseTransferredBytes += item.sizeBytes;
            succeeded = true;
            updateCombinedSpeed(forceSample: true);
            emitProgress(force: true, isRunning: true);
            break;
          } catch (e) {
            inFlightBytes.remove(item.trackId);
            reservedPaths.remove(targetFile.path);
            await _deleteQuietly(partFile);
            if (token.isCancelled) break;
            lastFailure = e is WifiTransferException ? e.message : e.toString();
            if (attempt < maxRetriesPerTrack) {
              await Future<void>.delayed(const Duration(milliseconds: 350));
            }
          }
        }

        if (!succeeded) {
          inFlightBytes.remove(item.trackId);
          if (token.isCancelled) {
            statuses[item.trackId] = WifiTransferItemStatus.cancelled;
          } else {
            statuses[item.trackId] = WifiTransferItemStatus.failed;
            errors[item.trackId] = lastFailure ?? 'Transfer failed.';
            failedCount += 1;
            baseTransferredBytes += item.sizeBytes;
            emitProgress(force: true, isRunning: true);
          }
        }
      }
    }

    try {
      await Future.wait(
        List<Future<void>>.generate(workerCount, (_) => runWorker()),
      );
    } finally {
      token.removeListener(abortClient);
      client.close(force: true);
    }

    final finalSnapshot = buildSnapshot(isRunning: false);
    onProgress?.call(finalSnapshot);
    return finalSnapshot;
  }

  Future<int> _downloadAndVerifyTrack({
    required HttpClient client,
    required String host,
    required int port,
    required String pin,
    required WifiTransferTrackItem item,
    required File partFile,
    required int minValidBytes,
    required WifiTransferCancelToken cancelToken,
    required void Function(int received, int expectedTotal, double instantBps)
        onChunk,
  }) async {
    final uri = Uri(
      scheme: 'http',
      host: host.trim(),
      port: port,
      path: '/api/v1/tracks/${Uri.encodeComponent(item.trackId)}/audio',
    );
    final req = await client.getUrl(uri).timeout(const Duration(seconds: 15));
    req.headers.set('X-Skift-Pin', pin);
    req.headers.set('X-Skift-Device', _resolvedDeviceName);
    final res = await req.close().timeout(const Duration(seconds: 20));

    if (res.statusCode == HttpStatus.unauthorized) {
      await res.drain<void>();
      throw const WifiTransferException(
        'Pairing PIN rejected by sender.',
        isAuthError: true,
      );
    }
    if (res.statusCode != HttpStatus.ok) {
      await res.drain<void>();
      throw WifiTransferException('Sender returned HTTP ${res.statusCode}.');
    }

    final contentLength = res.contentLength > 0 ? res.contentLength : item.sizeBytes;
    if (contentLength > WifiTransferConstants.maxFileBytes) {
      await res.drain<void>();
      throw const WifiTransferException('Audio file exceeds maximum transfer size.');
    }
    final expectedSha256 =
        (res.headers.value('x-skift-sha256') ?? '').trim().toLowerCase();

    await _deleteQuietly(partFile);
    final sink = partFile.openWrite();
    final digestCapture = _SingleDigestSink();
    final shaSink = sha256.startChunkedConversion(digestCapture);

    var received = 0;
    final sw = Stopwatch()..start();
    var lastEmitMs = 0;
    var lastEmitBytes = 0;
    final headerBytes = <int>[];

    try {
      await for (final chunk in res) {
        if (cancelToken.isCancelled) {
          throw const WifiTransferException('Transfer cancelled.');
        }
        received += chunk.length;
        if (received > WifiTransferConstants.maxFileBytes) {
          throw const WifiTransferException('Audio stream exceeded safety cap.');
        }
        if (headerBytes.length < 4) {
          final need = 4 - headerBytes.length;
          headerBytes.addAll(chunk.take(need));
        }
        sink.add(chunk);
        shaSink.add(chunk);

        final nowMs = sw.elapsedMilliseconds;
        if (nowMs - lastEmitMs >= 100) {
          final deltaMs = nowMs - lastEmitMs;
          final deltaBytes = received - lastEmitBytes;
          final instantBps =
              deltaMs > 0 ? (deltaBytes * 1000.0 / deltaMs) : 0.0;
          lastEmitMs = nowMs;
          lastEmitBytes = received;
          onChunk(received, contentLength, instantBps);
        }
      }

      await sink.flush();
      await sink.close();
      shaSink.close();
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      rethrow;
    }

    if (received < minValidBytes) {
      throw WifiTransferException(
        'Received incomplete audio ($received bytes).',
      );
    }
    if (res.contentLength > 0 && received != res.contentLength) {
      throw WifiTransferException(
        'Byte count mismatch ($received of ${res.contentLength} bytes).',
      );
    }
    if (expectedSha256.isNotEmpty) {
      final actual = digestCapture.digest?.toString().toLowerCase() ?? '';
      if (actual != expectedSha256) {
        throw const WifiTransferException(
          'SHA-256 integrity check failed — audio file was corrupted in transit.',
        );
      }
    }
    if (item.isLossless && item.extension == 'flac') {
      if (!MusicDownloadController.isValidFlacHeaderBytes(headerBytes)) {
        throw const WifiTransferException(
          'Invalid FLAC header detected after transfer.',
        );
      }
    }
    return received;
  }

  Future<String> _fetchAndSaveCover({
    required HttpClient client,
    required String host,
    required int port,
    required String pin,
    required WifiTransferTrackItem item,
    required String localFilePath,
    required PrivateCoverVault coverVault,
  }) async {
    try {
      final uri = Uri(
        scheme: 'http',
        host: host.trim(),
        port: port,
        path: '/api/v1/tracks/${Uri.encodeComponent(item.trackId)}/cover',
      );
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 6));
      req.headers.set('X-Skift-Pin', pin);
      req.headers.set('X-Skift-Device', _resolvedDeviceName);
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != HttpStatus.ok) {
        await res.drain<void>();
        return '';
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res) {
        if (builder.length + chunk.length > WifiTransferConstants.maxCoverBytes) {
          return '';
        }
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.length < 128) return '';
      final track = MediaTrack(
        id: item.trackId,
        title: item.title,
        artist: item.artist,
        album: item.album,
        provider: TrackProvider.local,
        videoId: item.videoId.isNotEmpty ? item.videoId : null,
        localFilePath: localFilePath,
      );
      final stored = await coverVault.saveTransferredCoverBytes(track, bytes);
      return stored?.localPath ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _fetchAndSaveLyrics({
    required HttpClient client,
    required String host,
    required int port,
    required String pin,
    required WifiTransferTrackItem item,
    required String localFilePath,
    DirectLyricsClient? lyricsClient,
  }) async {
    try {
      final uri = Uri(
        scheme: 'http',
        host: host.trim(),
        port: port,
        path: '/api/v1/tracks/${Uri.encodeComponent(item.trackId)}/lyrics',
      );
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 6));
      req.headers.set('X-Skift-Pin', pin);
      req.headers.set('X-Skift-Device', _resolvedDeviceName);
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != HttpStatus.ok) {
        await res.drain<void>();
        return;
      }
      final body = await utf8.decodeStream(res).timeout(const Duration(seconds: 8));
      if (body.length > 768 * 1024) return;
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return;

      final track = MediaTrack(
        id: item.trackId,
        title: item.title,
        artist: item.artist,
        album: item.album,
        provider: TrackProvider.local,
        videoId: item.videoId.isNotEmpty ? item.videoId : null,
        durationSec: item.durationSec,
        localFilePath: localFilePath,
      );

      if (lyricsClient != null) {
        await lyricsClient.importTransferredLyrics(track, decoded);
        return;
      }

      // Standalone fallback when lyricsClient is not provided: write sidecar .lrc
      final rawLrc = (decoded['lrcText'] ?? '').toString();
      if (rawLrc.trim().isNotEmpty && rawLrc.length <= 512 * 1024) {
        final dotIdx = localFilePath.lastIndexOf('.');
        if (dotIdx > 0) {
          final lrcFile = File('${localFilePath.substring(0, dotIdx)}.lrc');
          await lrcFile.writeAsString(rawLrc, flush: true);
        }
      }
    } catch (_) {}
  }

  File _resolveTargetFile(
    Directory downloadsDir,
    WifiTransferTrackItem item,
    MusicDownloadState currentState, {
    required bool overwriteExisting,
    Set<String> reservedPaths = const <String>{},
  }) {
    if (overwriteExisting) {
      final existing = currentState.recordFor(
        MediaTrack(
          id: item.trackId,
          title: item.title,
          artist: item.artist,
          provider: TrackProvider.local,
          videoId: item.videoId.isNotEmpty ? item.videoId : null,
        ),
      );
      if (existing != null &&
          existing.filePath.isNotEmpty &&
          !reservedPaths.contains(existing.filePath)) {
        return File(existing.filePath);
      }
    }

    final mediaTrack = MediaTrack(
      id: item.trackId,
      title: item.title,
      artist: item.artist,
      provider: TrackProvider.local,
      videoId: item.videoId.isNotEmpty ? item.videoId : null,
    );
    final safeName =
        MusicDownloadController.buildSafeFilename(mediaTrack, item.extension);
    final primary = File('${downloadsDir.path}${Platform.pathSeparator}$safeName');
    if (!primary.existsSync() && !reservedPaths.contains(primary.path)) {
      return primary;
    }

    final dotIdx = safeName.lastIndexOf('.');
    final stem = dotIdx > 0 ? safeName.substring(0, dotIdx) : safeName;
    final ext = dotIdx > 0 ? safeName.substring(dotIdx) : '';
    for (var i = 2; i <= 99; i++) {
      final candidate =
          File('${downloadsDir.path}${Platform.pathSeparator}$stem ($i)$ext');
      if (!candidate.existsSync() && !reservedPaths.contains(candidate.path)) {
        return candidate;
      }
    }
    final ts = DateTime.now().microsecondsSinceEpoch;
    return File('${downloadsDir.path}${Platform.pathSeparator}$stem-$ts$ext');
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}

class _SingleDigestSink implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) {
    digest = data;
  }

  @override
  void close() {}
}
