import 'dart:async';
import 'dart:io';

/// Fast, real-internet reachability check for native platforms (Android/iOS/Desktop).
///
/// Opens a minimal TCP SYN-ACK connection to reliable public endpoints in
/// parallel and closes immediately on connect (no TLS handshake or payload).
/// Returns `true` as soon as the first endpoint connects (~20–70 ms on active
/// Wi-Fi/cellular) and fails fast (< 20 ms) when airplane mode / offline.
Future<bool> probeInternetReachability({
  Duration timeout = const Duration(milliseconds: 1400),
}) async {
  const targets = <(String, int)>[
    ('music.youtube.com', 443),
    ('connectivitycheck.gstatic.com', 80),
    ('1.1.1.1', 443),
  ];

  final completer = Completer<bool>();
  var remaining = targets.length;

  Future<void> tryTarget(String host, int port) async {
    Socket? socket;
    try {
      socket = await Socket.connect(host, port, timeout: timeout);
      if (!completer.isCompleted) {
        completer.complete(true);
      }
    } catch (_) {
      // Fall through to decrement remaining counter.
    } finally {
      try {
        socket?.destroy();
      } catch (_) {}
      remaining -= 1;
      if (remaining == 0 && !completer.isCompleted) {
        completer.complete(false);
      }
    }
  }

  for (final (host, port) in targets) {
    unawaited(tryTarget(host, port));
  }

  return completer.future.timeout(timeout, onTimeout: () => false);
}
