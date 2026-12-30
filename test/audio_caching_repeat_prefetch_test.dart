import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/next_track_audio_cache.dart';
import 'package:skift_app/core/models/media_track.dart';

void main() {
  group('NextTrackAudioCache persistent disk cache & concurrent slots', () {
    test('persists index.json across dispose and re-hydrates offline without re-fetching', () async {
      final tempDir =
          await Directory.systemTemp.createTemp('skift_persist_cache_');
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var hitCount = 0;
      final payload = Uint8List.fromList(List<int>.filled(24 * 1024, 0x5A));
      server.listen((req) async {
        hitCount++;
        req.response.headers.set('content-type', 'audio/flac');
        req.response.add(payload);
        await req.response.close();
      });

      try {
        final baseUrl = 'http://127.0.0.1:${server.port}';
        final cache1 = NextTrackAudioCache(
          cacheDirProvider: () async => tempDir,
          maxEntries: 5,
        );
        final first = await cache1.cacheProgressiveStream(
          trackId: 'ytm_repeat_1__q_lossless',
          url: '$baseUrl/song.flac',
          headers: const {},
          mimeType: 'audio/flac',
          sourceLabel: 'TIDAL FLAC',
          durationSec: 212,
          slot: 'current',
        );
        expect(first, isNotNull);
        expect(hitCount, 1);
        await cache1.dispose();

        // Shut down the server completely to simulate disconnected internet.
        await server.close(force: true);

        // Fresh cache instance hydrates from disk index.json -> plays offline!
        final cache2 = NextTrackAudioCache(
          cacheDirProvider: () async => tempDir,
          maxEntries: 5,
        );
        await cache2.ensureHydrated();
        final restored = cache2.getCachedEntry('ytm_repeat_1__q_lossless');
        expect(restored, isNotNull);
        expect(File(restored!.filePath).existsSync(), isTrue);
        expect(restored.sizeBytes, payload.length);
        expect(
          cache2.getAnyCachedEntryForPrefix('ytm_repeat_1__')?.filePath,
          restored.filePath,
        );
        await cache2.dispose();
      } finally {
        try {
          await server.close(force: true);
        } catch (_) {}
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('concurrent current & next slots do not cancel each other and same trackId deduplicates', () async {
      final tempDir =
          await Directory.systemTemp.createTemp('skift_concurrent_cache_');
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final hitsByPath = <String, int>{};
      final releaseGate = Completer<void>();
      final payload = Uint8List.fromList(List<int>.filled(16 * 1024, 0x33));

      server.listen((req) async {
        final path = req.uri.path;
        hitsByPath[path] = (hitsByPath[path] ?? 0) + 1;
        await releaseGate.future;
        req.response.headers.set('content-type', 'audio/mp4');
        req.response.add(payload);
        await req.response.close();
      });

      final cache = NextTrackAudioCache(
        cacheDirProvider: () async => tempDir,
        maxEntries: 4,
      );

      try {
        final baseUrl = 'http://127.0.0.1:${server.port}';

        // Start caching current track AND next track concurrently + a duplicate next call.
        final fCurrent = cache.cacheProgressiveStream(
          trackId: 'track_A__q_auto',
          url: '$baseUrl/a.m4a',
          headers: const {},
          mimeType: 'audio/mp4',
          sourceLabel: 'YTM',
          slot: 'current',
        );
        final fNext1 = cache.cacheProgressiveStream(
          trackId: 'track_B__q_auto',
          url: '$baseUrl/b.m4a',
          headers: const {},
          mimeType: 'audio/mp4',
          sourceLabel: 'YTM',
          slot: 'next',
        );
        final fNextDup = cache.cacheProgressiveStream(
          trackId: 'track_B__q_auto',
          url: '$baseUrl/b.m4a',
          headers: const {},
          mimeType: 'audio/mp4',
          sourceLabel: 'YTM',
          slot: 'next',
        );

        await Future<void>.delayed(const Duration(milliseconds: 60));
        releaseGate.complete();

        final results = await Future.wait([fCurrent, fNext1, fNextDup]);
        expect(results[0], isNotNull);
        expect(results[1], isNotNull);
        expect(results[2], isNotNull);
        expect(results[1]!.filePath, results[2]!.filePath);
        // Each URL fetched strictly ONCE despite concurrent slots and duplicate request!
        expect(hitsByPath['/a.m4a'], 1);
        expect(hitsByPath['/b.m4a'], 1);
      } finally {
        if (!releaseGate.isCompleted) releaseGate.complete();
        await cache.dispose();
        await server.close(force: true);
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('setProtectedTrackIds protects both active and standby cached tracks from LRU eviction', () async {
      final tempDir =
          await Directory.systemTemp.createTemp('skift_protected_cache_');
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final payload = Uint8List.fromList(List<int>.filled(12 * 1024, 0x22));
      server.listen((req) async {
        req.response.headers.set('content-type', 'audio/mp4');
        req.response.add(payload);
        await req.response.close();
      });

      final cache = NextTrackAudioCache(
        cacheDirProvider: () async => tempDir,
        maxEntries: 2,
      );

      try {
        final baseUrl = 'http://127.0.0.1:${server.port}';
        await cache.cacheProgressiveStream(
          trackId: 'k1',
          url: '$baseUrl/1.m4a',
          headers: const {},
          mimeType: 'audio/mp4',
          sourceLabel: 'YTM',
        );
        await cache.cacheProgressiveStream(
          trackId: 'k2',
          url: '$baseUrl/2.m4a',
          headers: const {},
          mimeType: 'audio/mp4',
          sourceLabel: 'YTM',
        );
        cache.setProtectedTrackIds(const ['k1', 'k2']);

        // Adding k3 must not delete either protected file (k1 or k2).
        await cache.cacheProgressiveStream(
          trackId: 'k3',
          url: '$baseUrl/3.m4a',
          headers: const {},
          mimeType: 'audio/mp4',
          sourceLabel: 'YTM',
        );
        expect(cache.getCachedEntry('k1'), isNotNull);
        expect(cache.getCachedEntry('k2'), isNotNull);
        expect(cache.getCachedEntry('k3'), isNotNull);
      } finally {
        await cache.dispose();
        await server.close(force: true);
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });

    test('resolvePlayerLoopMode defers LoopMode.one on remote cacheable stream until local swap', () {
      const track = MediaTrack(
        id: 'ytm_loop_test',
        videoId: 'abc12345678',
        title: 'Test Track',
        artist: 'Artist',
        provider: TrackProvider.ytmusic,
      );

      expect(
        SkiftAudioController.resolvePlayerLoopMode(
          repeatMode: PlaybackRepeatMode.one,
          currentTrack: track,
          queueLength: 1,
          preferLocalSwapOnRepeat: true,
        ),
        LoopMode.off,
      );
      expect(
        SkiftAudioController.resolvePlayerLoopMode(
          repeatMode: PlaybackRepeatMode.one,
          currentTrack: track,
          queueLength: 1,
          preferLocalSwapOnRepeat: false,
        ),
        LoopMode.one,
      );
    });
  });
}
