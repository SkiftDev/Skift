import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/audio/waveform.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';

String waveformCueKey(MediaTrack track) => sha256
    .convert(
      utf8.encode(
        jsonEncode([
          track.provider.name,
          track.id,
          track.cueStartMs,
          track.cueEndMs,
        ]),
      ),
    )
    .toString();

// Both views share a job. An artwork change, play/pause, or position tick
// must never restart a scan. A newly completed streaming cache can start one.
final waveformSourceProvider = Provider.autoDispose<WaveformSource?>((ref) {
  final info = ref.watch(
    audioControllerProvider.select(
      (s) => (
        id: s.currentTrack?.id,
        provider: s.currentTrack?.provider,
        path: s.currentTrack?.localFilePath,
        startMs: s.currentTrack?.cueStartMs,
        endMs: s.currentTrack?.cueEndMs,
        durationMs: s.duration.inMilliseconds,
        stream: s.activeStreamSource,
        live: s.currentTrack?.isLive,
        switching: s.isSwitchingQuality,
      ),
    ),
  );
  if (info.id == null ||
      info.live == true ||
      info.switching ||
      info.durationMs <= 0) {
    return null;
  }
  final path = ref.read(audioControllerProvider.notifier).waveformPath;
  if (path == null || path.isEmpty) return null;
  final start = info.startMs ?? 0;
  final end = info.endMs;
  final length = end == null || end <= start
      ? info.durationMs
      : info.durationMs.clamp(1, end - start);
  return (path: path, startMs: start, lengthMs: length);
});

final waveformProvider = FutureProvider.autoDispose<WaveformData?>((ref) async {
  final source = ref.watch(waveformSourceProvider);
  if (source == null) return null;
  final private = ref.watch(discoveryProvider.select((d) => d.private));
  final scan = WaveformScan();
  ref.onDispose(scan.cancel);
  // Coalesce short-lived loads while skipping through the queue.
  await Future<void>.delayed(const Duration(milliseconds: 300));
  return scan.load(source, persist: !private);
});

final waveformCuesProvider =
    Provider.autoDispose.family<Map<int, String>, String>(
  (ref, key) =>
      ref.watch(personalLibraryProvider.select((s) => s.cues[key])) ?? const {},
);
