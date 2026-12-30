import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:skift_app/core/auth/auth_models.dart';
import 'package:skift_app/core/auth/auth_storage.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/credits/skift_credits_service.dart';
import 'package:skift_app/core/downloads/music_download_controller.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/share/music_share_service.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/explore_screen.dart';
import 'package:skift_app/shared/widgets/track_download_share_actions.dart';

class _LoopbackFlacGatewayAdapter implements HttpClientAdapter {
  _LoopbackFlacGatewayAdapter({
    required this.corruptBytes,
    required this.validBytes,
  });

  final List<int> corruptBytes;
  final List<int> validBytes;
  int _balance = 5;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final rawData = options.data;
    final body = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : (rawData is String && rawData.isNotEmpty
            ? Map<String, dynamic>.from(jsonDecode(rawData) as Map)
            : const <String, dynamic>{});
    final streamUrl = (body['streamUrl'] ?? '').toString();
    if (streamUrl.endsWith('/corrupt.flac')) {
      return ResponseBody.fromBytes(
        Uint8List.fromList(corruptBytes),
        200,
        headers: {
          Headers.contentTypeHeader: ['audio/flac'],
          Headers.contentLengthHeader: [corruptBytes.length.toString()],
          'x-skift-credits-remaining': [_balance.toString()],
        },
      );
    }
    _balance -= 1;
    return ResponseBody.fromBytes(
      Uint8List.fromList(validBytes),
      200,
      headers: {
        Headers.contentTypeHeader: ['audio/flac'],
        Headers.contentLengthHeader: [validBytes.length.toString()],
        'x-skift-credits-remaining': [_balance.toString()],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeYtMusicClient extends DirectYtMusicClient {
  _FakeYtMusicClient({
    required this.primaryStream,
    this.allFormats = const [],
  });

  final ResolvedAudioStream? primaryStream;
  final List<ResolvedAudioStream> allFormats;

  @override
  Future<ResolvedAudioStream?> resolveAudioStream(
    String videoId, {
    StreamQuality quality = StreamQuality.auto,
    bool bypassCache = false,
  }) async {
    return primaryStream;
  }

  @override
  Future<List<ResolvedAudioStream>> resolveAllAudioFormats(
    String videoId, {
    bool bypassCache = false,
  }) async {
    return allFormats;
  }
}

class _NoopLosslessClient extends DirectLosslessProvidersClient {
  _NoopLosslessClient({this.discoveredStreams = const []});

  final List<ResolvedAudioStream> discoveredStreams;

  @override
  Future<ResolvedAudioStream?> resolveBestLosslessStream({
    required String title,
    required String artist,
    int durationSec = 0,
    bool preferHiRes = false,
    bool bypassCache = false,
    bool progressiveOnly = false,
  }) async {
    return null;
  }

  @override
  Future<ResolvedAudioStream?> resolveHq320Stream({
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
  }) async {
    return null;
  }

  @override
  Future<List<ResolvedAudioStream>> discoverAllProviderStreams({
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
  }) async {
    return discoveredStreams;
  }
}

class _RecordingDownloadController extends MusicDownloadController {
  _RecordingDownloadController({
    required super.ytMusicClient,
    required super.losslessClient,
    required super.readQuality,
  });

  ResolvedAudioStream? lastSelectedStream;
  bool lastReplaceExisting = false;

  @override
  Future<MusicDownloadResult> downloadTrack(
    MediaTrack track, {
    StreamQuality? qualityOverride,
    ResolvedAudioStream? selectedStream,
    bool replaceExisting = false,
  }) async {
    lastSelectedStream = selectedStream;
    lastReplaceExisting = replaceExisting;
    final stream = selectedStream!;
    final ext = MusicDownloadController.extensionForStream(stream);
    final record = DownloadedTrackRecord(
      trackId: track.id,
      videoId: track.videoId ?? '',
      title: track.title,
      artist: track.artist,
      filePath: '/tmp/${MusicDownloadController.buildSafeFilename(track, ext)}',
      formatLabel: stream.specSummary,
      providerLabel: stream.resolvedProviderLabel,
      sizeBytes: stream.contentLength > 0 ? stream.contentLength : 22 * 1024 * 1024,
      downloadedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      isLossless: stream.isLossless,
    );
    state = state.copyWith(
      downloads: {...state.downloads, track.id: record},
    );
    return MusicDownloadResult(
      success: true,
      message: 'Downloaded "${track.title}" (${record.compactSubtitle}).',
      record: record,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleYtmTrack = MediaTrack(
    id: 'ytm_4NRXx6U8ABQ',
    title: 'Blinding Lights',
    artist: 'The Weeknd',
    album: 'After Hours',
    provider: TrackProvider.ytmusic,
    videoId: '4NRXx6U8ABQ',
    durationSec: 200,
    artworkUrl: 'https://i.ytimg.com/vi/4NRXx6U8ABQ/maxresdefault.jpg',
  );

  const sampleRadioTrack = MediaTrack(
    id: 'radio_1',
    title: 'Nightwave FM',
    artist: 'Live Radio',
    provider: TrackProvider.radio,
    isLive: true,
    directStreamUrl: 'https://radio.example/stream.mp3',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('MusicDownloadController', () {
    test('buildSafeFilename sanitizes illegal characters and appends videoId', () {
      const messy = MediaTrack(
        id: 'ytm_abc123',
        title: 'Love/Hate: Part*2? "Live" <2026>',
        artist: 'Artist\\Name|Test',
        provider: TrackProvider.ytmusic,
        videoId: 'abc123XYZ99',
      );
      final name = MusicDownloadController.buildSafeFilename(messy, 'm4a');
      expect(name.contains('/'), isFalse);
      expect(name.contains('\\'), isFalse);
      expect(name.contains(':'), isFalse);
      expect(name.contains('*'), isFalse);
      expect(name.contains('?'), isFalse);
      expect(name.contains('"'), isFalse);
      expect(name.contains('<'), isFalse);
      expect(name.contains('>'), isFalse);
      expect(name.contains('|'), isFalse);
      expect(name, endsWith('[abc123XYZ99].m4a'));
    });

    test('downloads progressive audio atomically, skips HLS, and deletes cleanly',
        () async {
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = prevOverrides);

      final tempDir = await Directory.systemTemp.createTemp('skift_dl_test_');
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final fakeAudioBytes = List<int>.filled(16 * 1024, 0x41);

      server.listen((request) {
        if (request.uri.path == '/track.m4a') {
          request.response.statusCode = 200;
          request.response.headers.set('content-type', 'audio/mp4');
          request.response.headers
              .set('content-length', fakeAudioBytes.length.toString());
          request.response.add(fakeAudioBytes);
        } else {
          request.response.statusCode = 404;
        }
        request.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final hlsStream = ResolvedAudioStream(
        url: '$baseUrl/playlist.m3u8',
        mimeType: 'application/vnd.apple.mpegurl',
        codec: 'AAC',
        source: 'youtube',
        bitrateKbps: 128,
      );
      final progressiveStream = ResolvedAudioStream(
        url: '$baseUrl/track.m4a',
        mimeType: 'audio/mp4',
        codec: 'AAC',
        source: 'youtube',
        container: 'M4A',
        bitrateKbps: 128,
        sampleRateHz: 44100,
        contentLength: fakeAudioBytes.length,
        durationSec: 200,
      );

      final controller = MusicDownloadController(
        ytMusicClient: _FakeYtMusicClient(
          primaryStream: hlsStream,
          allFormats: [hlsStream, progressiveStream],
        ),
        losslessClient: _NoopLosslessClient(),
        readQuality: () => StreamQuality.opus,
        downloadsDirProvider: () async => tempDir,
      );

      addTearDown(() async {
        controller.dispose();
        await server.close(force: true);
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final res = await controller.downloadTrack(sampleYtmTrack);
      expect(res.success, isTrue);
      expect(res.record, isNotNull);
      expect(controller.state.isDownloaded(sampleYtmTrack), isTrue);

      final savedPath = controller.lookupValidDownloadedFilePath(sampleYtmTrack);
      expect(savedPath, isNotNull);
      final savedFile = File(savedPath!);
      expect(await savedFile.exists(), isTrue);
      expect(await savedFile.length(), fakeAudioBytes.length);
      expect(await File('$savedPath.part').exists(), isFalse);

      // Re-downloading returns already downloaded without failing.
      final second = await controller.downloadTrack(sampleYtmTrack);
      expect(second.success, isTrue);
      expect(second.record?.filePath, savedPath);

      // Deleting removes file on disk and clears state.
      final deleted = await controller.deleteDownload(sampleYtmTrack);
      expect(deleted, isTrue);
      expect(controller.state.isDownloaded(sampleYtmTrack), isFalse);
      expect(await savedFile.exists(), isFalse);
    });

    test(
      'inspectDownloadableStreams lists Qobuz/Kuwo FLAC, JioSaavn 320k, and YT formats in quality order while skipping HLS',
      () async {
        const kuwoHiRes = ResolvedAudioStream(
          id: 'flac:kuwo:101',
          url: 'https://kuwo.example/hires.flac',
          mimeType: 'audio/flac',
          codec: 'FLAC',
          source: 'flac_kuwo',
          providerId: 'kuwo',
          providerLabel: 'Kuwo Hi-Res',
          container: 'FLAC',
          bitrateKbps: 1633,
          sampleRateHz: 44100,
          bitDepth: 24,
          contentLength: 40 * 1024 * 1024,
          isLossless: true,
          isHiRes: true,
        );
        const qobuzFlac = ResolvedAudioStream(
          id: 'flac:arcod:202',
          url: 'https://api.arcod.xyz/v2/stream/play?id=202',
          mimeType: 'audio/flac',
          codec: 'FLAC',
          source: 'flac_arcod',
          providerId: 'arcod',
          providerLabel: 'Arcod (Qobuz)',
          container: 'FLAC',
          bitrateKbps: 927,
          sampleRateHz: 44100,
          bitDepth: 16,
          contentLength: 22 * 1024 * 1024,
          isLossless: true,
        );
        const jiosaavn320 = ResolvedAudioStream(
          id: 'hq:jiosaavn:303',
          url: 'https://jiosaavn.example/track320.m4a',
          mimeType: 'audio/mp4',
          codec: 'AAC-320',
          source: 'hq_jiosaavn',
          providerId: 'jiosaavn',
          providerLabel: 'JioSaavn 320k',
          container: 'M4A',
          bitrateKbps: 320,
          sampleRateHz: 44100,
          contentLength: 8 * 1024 * 1024,
        );
        const ytOpus = ResolvedAudioStream(
          id: 'yt:251',
          url: 'https://yt.example/251.webm',
          mimeType: 'audio/webm',
          codec: 'OPUS',
          source: 'youtube',
          container: 'WEBM',
          bitrateKbps: 160,
          sampleRateHz: 48000,
          contentLength: 4 * 1024 * 1024,
        );
        const ytHls = ResolvedAudioStream(
          id: 'yt:hls',
          url: 'https://yt.example/index.m3u8',
          mimeType: 'application/vnd.apple.mpegurl',
          codec: 'AAC',
          source: 'youtube',
          bitrateKbps: 128,
        );

        final controller = MusicDownloadController(
          ytMusicClient: _FakeYtMusicClient(
            primaryStream: ytOpus,
            allFormats: [ytHls, ytOpus],
          ),
          losslessClient: _NoopLosslessClient(
            discoveredStreams: [jiosaavn320, qobuzFlac, kuwoHiRes],
          ),
          readQuality: () => StreamQuality.auto,
        );
        addTearDown(controller.dispose);

        final options =
            await controller.inspectDownloadableStreams(sampleYtmTrack);
        expect(options.losslessChecked, isTrue);
        expect(options.hasLossless, isTrue);
        expect(options.hasHiRes, isTrue);
        expect(
          options.formats.map((f) => f.stableId).toList(),
          ['flac:kuwo:101', 'flac:arcod:202', 'hq:jiosaavn:303', 'yt:251'],
        );
      },
    );

    test(
      'downloads chosen Qobuz FLAC stream with header validation, rejects corrupt FLAC, and supports quality replacement',
      () async {
        final prevOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = prevOverrides);

        final tempDir =
            await Directory.systemTemp.createTemp('skift_flac_dl_test_');
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);

        final validFlacBytes = List<int>.filled(16 * 1024, 0x00)
          ..[0] = 0x66 // f
          ..[1] = 0x4C // L
          ..[2] = 0x61 // a
          ..[3] = 0x43; // C
        final corruptFlacBytes = List<int>.filled(16 * 1024, 0x58);
        final validM4aBytes = List<int>.filled(12 * 1024, 0x41);

        server.listen((request) {
          if (request.uri.path == '/qobuz.flac') {
            request.response.statusCode = 200;
            request.response.headers.set('content-type', 'audio/flac');
            request.response.headers
                .set('content-length', validFlacBytes.length.toString());
            request.response.add(validFlacBytes);
          } else if (request.uri.path == '/corrupt.flac') {
            request.response.statusCode = 200;
            request.response.headers.set('content-type', 'audio/flac');
            request.response.headers
                .set('content-length', corruptFlacBytes.length.toString());
            request.response.add(corruptFlacBytes);
          } else if (request.uri.path == '/yt.m4a') {
            request.response.statusCode = 200;
            request.response.headers.set('content-type', 'audio/mp4');
            request.response.headers
                .set('content-length', validM4aBytes.length.toString());
            request.response.add(validM4aBytes);
          } else {
            request.response.statusCode = 404;
          }
          request.response.close();
        });

        final baseUrl = 'http://127.0.0.1:${server.port}';
        final cloudSession = AuthSession(
          user: SkiftUser(
            id: 'user_flac_test_1',
            displayName: 'Alex Nova',
            email: 'alex@larrbi.app',
            provider: AuthProviderType.email,
            createdAt: DateTime.utc(2026, 1, 1),
            lastLoginAt: DateTime.utc(2026, 1, 2),
            syncMode: AccountSyncMode.cloudSynced,
            isVerified: true,
          ),
          accessToken: 'jwt_cloud_valid_token',
          signedInAt: DateTime.utc(2026, 1, 2),
        );
        final testCreditsDio = Dio()
          ..httpClientAdapter = _LoopbackFlacGatewayAdapter(
            corruptBytes: corruptFlacBytes,
            validBytes: validFlacBytes,
          );
        final creditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
          dio: testCreditsDio,
        );
        int? latestRemainingCredits;

        final ytM4a = ResolvedAudioStream(
          id: 'yt:140',
          url: '$baseUrl/yt.m4a',
          mimeType: 'audio/mp4',
          codec: 'AAC',
          source: 'youtube',
          container: 'M4A',
          bitrateKbps: 128,
          sampleRateHz: 44100,
          contentLength: validM4aBytes.length,
        );
        final corruptFlac = ResolvedAudioStream(
          id: 'flac:arcod:bad',
          url: '$baseUrl/corrupt.flac',
          mimeType: 'audio/flac',
          codec: 'FLAC',
          source: 'flac_arcod',
          providerId: 'arcod',
          providerLabel: 'Arcod (Qobuz)',
          container: 'FLAC',
          bitrateKbps: 927,
          sampleRateHz: 44100,
          bitDepth: 16,
          contentLength: corruptFlacBytes.length,
          isLossless: true,
        );
        final qobuzFlac = ResolvedAudioStream(
          id: 'flac:arcod:good',
          url: '$baseUrl/qobuz.flac',
          mimeType: 'audio/flac',
          codec: 'FLAC',
          source: 'flac_arcod',
          providerId: 'arcod',
          providerLabel: 'Arcod (Qobuz)',
          container: 'FLAC',
          bitrateKbps: 927,
          sampleRateHz: 44100,
          bitDepth: 16,
          contentLength: validFlacBytes.length,
          isLossless: true,
        );

        final controller = MusicDownloadController(
          ytMusicClient: _FakeYtMusicClient(
            primaryStream: ytM4a,
            allFormats: [ytM4a],
          ),
          losslessClient: _NoopLosslessClient(discoveredStreams: [qobuzFlac]),
          readQuality: () => StreamQuality.auto,
          readAuthSession: () => cloudSession,
          creditsService: creditsService,
          onServerCreditsUpdated: (remaining) =>
              latestRemainingCredits = remaining,
          downloadsDirProvider: () async => tempDir,
        );

        addTearDown(() async {
          controller.dispose();
          await server.close(force: true);
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        // 1. Corrupt FLAC payload without 'fLaC' header is rejected cleanly.
        final badRes = await controller.downloadTrack(
          sampleYtmTrack,
          selectedStream: corruptFlac,
        );
        expect(badRes.success, isFalse);
        expect(badRes.message, contains('invalid FLAC'));
        expect(controller.state.isDownloaded(sampleYtmTrack), isFalse);

        // 2. Download YouTube M4A first.
        final m4aRes = await controller.downloadTrack(
          sampleYtmTrack,
          selectedStream: ytM4a,
        );
        expect(m4aRes.success, isTrue);
        final oldPath = m4aRes.record!.filePath;
        expect(oldPath, endsWith('.m4a'));
        expect(File(oldPath).existsSync(), isTrue);

        // 3. Upgrade/replace with Arcod (Qobuz) FLAC; old .m4a is deleted cleanly.
        final flacRes = await controller.downloadTrack(
          sampleYtmTrack,
          selectedStream: qobuzFlac,
          replaceExisting: true,
        );
        expect(flacRes.success, isTrue);
        expect(flacRes.record?.isLossless, isTrue);
        expect(flacRes.record?.providerLabel, 'QB FLAC');
        expect(flacRes.record?.filePath, endsWith('.flac'));
        expect(File(flacRes.record!.filePath).existsSync(), isTrue);
        expect(File(oldPath).existsSync(), isFalse);
        expect(latestRemainingCredits, 4);
      },
    );
  });

  group('MusicShareService', () {
    test('builds canonical YouTube Music watch URL and formatted message', () {
      expect(
        MusicShareService.buildShareUrl(sampleYtmTrack),
        'https://music.youtube.com/watch?v=4NRXx6U8ABQ',
      );
      expect(
        MusicShareService.buildShareSubject(sampleYtmTrack),
        'Blinding Lights — The Weeknd',
      );
      expect(
        MusicShareService.buildShareMessage(sampleYtmTrack),
        'Listen to "Blinding Lights" by The Weeknd\n'
        'https://music.youtube.com/watch?v=4NRXx6U8ABQ',
      );
    });

    test('uses native share sheet when channel succeeds', () async {
      String? capturedText;
      String? capturedSubject;
      final service = MusicShareService(
        nativeShareInvoker: ({
          required String text,
          required String subject,
          required String title,
        }) async {
          capturedText = text;
          capturedSubject = subject;
          return true;
        },
      );

      final result = await service.shareTrack(sampleYtmTrack);
      expect(result.outcome, ShareMusicOutcome.sharedNative);
      expect(capturedSubject, 'Blinding Lights — The Weeknd');
      expect(capturedText, contains('https://music.youtube.com/watch?v=4NRXx6U8ABQ'));
    });

    test('falls back to clipboard when native share channel is unavailable',
        () async {
      String? copied;
      final service = MusicShareService(
        nativeShareInvoker: ({
          required String text,
          required String subject,
          required String title,
        }) async {
          throw MissingPluginException('No native share channel in test');
        },
        clipboardWriter: (text) async {
          copied = text;
        },
      );

      final result = await service.shareTrack(sampleYtmTrack);
      expect(result.outcome, ShareMusicOutcome.copiedToClipboard);
      expect(copied, contains('https://music.youtube.com/watch?v=4NRXx6U8ABQ'));
      expect(result.feedbackMessage, contains('copied to clipboard'));
    });
  });

  group('3-dot track option tiles (Download & Share)', () {
    testWidgets(
      'shows Download music and Share music for YT Music tracks, hides Download for live radio',
      (tester) async {
        String? sharedText;
        final fakeShare = MusicShareService(
          nativeShareInvoker: ({
            required String text,
            required String subject,
            required String title,
          }) async {
            sharedText = text;
            return true;
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              musicShareServiceProvider.overrideWithValue(fakeShare),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: Column(
                  children: [
                    TrackDownloadActionTile(track: sampleYtmTrack),
                    TrackShareActionTile(
                      track: sampleYtmTrack,
                      popSheetBeforeShare: false,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('track_option_download')), findsOneWidget);
        expect(find.text('Download music'), findsOneWidget);
        expect(find.byKey(const Key('track_option_share')), findsOneWidget);
        expect(find.text('Share music'), findsOneWidget);

        await tester.tap(find.byKey(const Key('track_option_share')));
        await tester.pump();
        expect(
          sharedText,
          contains('https://music.youtube.com/watch?v=4NRXx6U8ABQ'),
        );

        // Live radio track should NOT show Download music, but still shows Share music.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              musicShareServiceProvider.overrideWithValue(fakeShare),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: Column(
                  children: [
                    TrackDownloadActionTile(track: sampleRadioTrack),
                    TrackShareActionTile(
                      track: sampleRadioTrack,
                      popSheetBeforeShare: false,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('track_option_download')), findsNothing);
        expect(find.byKey(const Key('track_option_share')), findsOneWidget);
      },
    );

    testWidgets(
      'shows Downloaded state with Remove button and deletes file on tap',
      (tester) async {
        final tempDir = await tester.runAsync(
          () => Directory.systemTemp.createTemp('skift_dl_widget_'),
        );
        final fakeFile = File(
          '${tempDir!.path}${Platform.pathSeparator}The Weeknd - Blinding Lights [4NRXx6U8ABQ].m4a',
        );
        await tester.runAsync(
          () => fakeFile.writeAsBytes(List<int>.filled(12 * 1024, 0x42)),
        );

        final controller = MusicDownloadController(
          ytMusicClient: _FakeYtMusicClient(primaryStream: null),
          losslessClient: _NoopLosslessClient(),
          readQuality: () => StreamQuality.opus,
          downloadsDirProvider: () async => tempDir,
        );
        controller.state = MusicDownloadState(
          initialized: true,
          downloadsDirPath: tempDir.path,
          downloads: {
            sampleYtmTrack.id: DownloadedTrackRecord(
              trackId: sampleYtmTrack.id,
              videoId: sampleYtmTrack.videoId!,
              title: sampleYtmTrack.title,
              artist: sampleYtmTrack.artist,
              filePath: fakeFile.path,
              formatLabel: 'AAC · 128k',
              sizeBytes: 12 * 1024,
              downloadedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
            ),
          },
        );

        addTearDown(() async {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final cloudSession = AuthSession(
          user: SkiftUser(
            id: 'user_picker_flac',
            displayName: 'Alex Nova',
            email: 'alex@larrbi.app',
            provider: AuthProviderType.email,
            createdAt: DateTime.utc(2026, 1, 1),
            lastLoginAt: DateTime.utc(2026, 1, 2),
            syncMode: AccountSyncMode.cloudSynced,
            isVerified: true,
          ),
          accessToken: 'jwt_picker_valid_token',
          signedInAt: DateTime.utc(2026, 1, 2),
        );
        final authService = SkiftAuthService(storage: InMemoryAuthStorage());
        final creditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              musicDownloadProvider.overrideWith((_) => controller),
              authProvider.overrideWith(
                (_) => AuthController(
                  authService,
                  initialSession: cloudSession,
                  autoHydrate: false,
                ),
              ),
              creditsProvider.overrideWith(
                (_) => CreditsController(
                  service: creditsService,
                  readSession: () => cloudSession,
                  initialState: const CreditsState(balance: 3, isLoaded: true),
                  autoRefresh: false,
                ),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: TrackDownloadActionTile(track: sampleYtmTrack),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('track_option_downloaded')), findsOneWidget);
        expect(find.text('Downloaded'), findsOneWidget);
        expect(
          find.byKey(const Key('track_option_download_remove')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('track_option_download_remove')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();

        expect(find.byKey(const Key('track_option_download')), findsOneWidget);
        expect(fakeFile.existsSync(), isFalse);
      },
    );

    testWidgets(
      'ExploreScreen shows downloaded songs in dedicated Downloads tab and keeps Device tab separate',
      (tester) async {
        final tempDir = await tester.runAsync(
          () => Directory.systemTemp.createTemp('skift_dl_tab_'),
        );
        final fakeFile = File(
          '${tempDir!.path}${Platform.pathSeparator}The Weeknd - Blinding Lights [4NRXx6U8ABQ].m4a',
        );
        await tester.runAsync(
          () => fakeFile.writeAsBytes(List<int>.filled(12 * 1024, 0x43)),
        );

        final controller = MusicDownloadController(
          ytMusicClient: _FakeYtMusicClient(primaryStream: null),
          losslessClient: _NoopLosslessClient(),
          readQuality: () => StreamQuality.opus,
          downloadsDirProvider: () async => tempDir,
        );
        controller.state = MusicDownloadState(
          initialized: true,
          downloadsDirPath: tempDir.path,
          downloads: {
            sampleYtmTrack.id: DownloadedTrackRecord(
              trackId: sampleYtmTrack.id,
              videoId: sampleYtmTrack.videoId!,
              title: sampleYtmTrack.title,
              artist: sampleYtmTrack.artist,
              filePath: fakeFile.path,
              formatLabel: 'AAC · 128k',
              sizeBytes: 12 * 1024,
              downloadedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
            ),
          },
        );

        addTearDown(() async {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              musicDownloadProvider.overrideWith((_) => controller),
              libraryTabProvider.overrideWith((_) => LibraryTab.downloads),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: ExploreScreen()),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Downloads tab exists and displays the downloaded song.
        expect(find.byKey(const Key('library_tab_downloads')), findsOneWidget);
        expect(find.text('Downloads'), findsWidgets);
        expect(find.text('Blinding Lights'), findsOneWidget);

        // Switching to Device tab shows the empty local-folder card instead of downloaded YT Music songs.
        await tester.tap(find.byKey(const Key('library_tab_device')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byKey(const Key('local_library_empty_card')), findsOneWidget);
        expect(find.text('Blinding Lights'), findsNothing);
      },
    );

    testWidgets(
      'tapping Download music opens DownloadQualitySheet and downloads selected Qobuz FLAC option',
      (tester) async {
        const qobuzFlac = ResolvedAudioStream(
          id: 'flac:arcod:picker1',
          url: 'https://api.arcod.xyz/qobuz.flac',
          mimeType: 'audio/flac',
          codec: 'FLAC',
          source: 'flac_arcod',
          providerId: 'arcod',
          providerLabel: 'Arcod (Qobuz)',
          container: 'FLAC',
          bitrateKbps: 927,
          sampleRateHz: 44100,
          bitDepth: 16,
          contentLength: 22 * 1024 * 1024,
          isLossless: true,
        );
        const ytOpus = ResolvedAudioStream(
          id: 'yt:251',
          url: 'https://yt.example/yt.webm',
          mimeType: 'audio/webm',
          codec: 'OPUS',
          source: 'youtube',
          container: 'WEBM',
          bitrateKbps: 160,
          sampleRateHz: 48000,
          contentLength: 4 * 1024 * 1024,
        );

        final controller = _RecordingDownloadController(
          ytMusicClient: _FakeYtMusicClient(
            primaryStream: ytOpus,
            allFormats: [ytOpus],
          ),
          losslessClient: _NoopLosslessClient(discoveredStreams: [qobuzFlac]),
          readQuality: () => StreamQuality.auto,
        );

        final cloudSession = AuthSession(
          user: SkiftUser(
            id: 'user_picker_flac',
            displayName: 'Alex Nova',
            email: 'alex@larrbi.app',
            provider: AuthProviderType.email,
            createdAt: DateTime.utc(2026, 1, 1),
            lastLoginAt: DateTime.utc(2026, 1, 2),
            syncMode: AccountSyncMode.cloudSynced,
            isVerified: true,
          ),
          accessToken: 'jwt_picker_valid_token',
          signedInAt: DateTime.utc(2026, 1, 2),
        );
        final authService = SkiftAuthService(storage: InMemoryAuthStorage());
        final creditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              musicDownloadProvider.overrideWith((_) => controller),
              authProvider.overrideWith(
                (_) => AuthController(
                  authService,
                  initialSession: cloudSession,
                  autoHydrate: false,
                ),
              ),
              creditsProvider.overrideWith(
                (_) => CreditsController(
                  service: creditsService,
                  readSession: () => cloudSession,
                  initialState: const CreditsState(balance: 3, isLoaded: true),
                  autoRefresh: false,
                ),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: TrackDownloadActionTile(track: sampleYtmTrack),
              ),
            ),
          ),
        );
        await tester.pump();

        // Tap "Download music" -> opens DownloadQualitySheet
        await tester.tap(find.byKey(const Key('track_option_download')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('download_quality_sheet')), findsOneWidget);
        expect(find.text('Download Quality'), findsOneWidget);
        expect(
          find.byKey(const Key('download_quality_option_flac:arcod:picker1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('download_quality_option_yt:251')),
          findsOneWidget,
        );
        expect(find.textContaining('QB'), findsWidgets);
        expect(find.textContaining('Qobuz'), findsNothing);

        // Select Qobuz FLAC -> sheet closes and passes exact Qobuz stream to controller
        await tester.tap(
          find.byKey(const Key('download_quality_option_flac:arcod:picker1')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('download_quality_sheet')), findsNothing);
        expect(controller.lastSelectedStream?.stableId, 'flac:arcod:picker1');
        expect(controller.lastReplaceExisting, isFalse);
        expect(find.byKey(const Key('track_option_downloaded')), findsOneWidget);
        final rec = controller.state.recordFor(sampleYtmTrack);
        expect(rec, isNotNull);
        expect(rec!.isLossless, isTrue);
        expect(rec.providerLabel, 'QB FLAC');
        expect(rec.filePath, endsWith('.flac'));
      },
    );

    testWidgets(
      'DownloadQualitySheet shows unavailable FLAC notice when only YouTube formats match',
      (tester) async {
        const ytOpus = ResolvedAudioStream(
          id: 'yt:251',
          url: 'https://yt.example/251.webm',
          mimeType: 'audio/webm',
          codec: 'OPUS',
          source: 'youtube',
          container: 'WEBM',
          bitrateKbps: 160,
          sampleRateHz: 48000,
          contentLength: 4 * 1024 * 1024,
        );
        final controller = _RecordingDownloadController(
          ytMusicClient: _FakeYtMusicClient(
            primaryStream: ytOpus,
            allFormats: [ytOpus],
          ),
          losslessClient: _NoopLosslessClient(discoveredStreams: const []),
          readQuality: () => StreamQuality.auto,
        );

        final cloudSession = AuthSession(
          user: SkiftUser(
            id: 'user_picker_flac',
            displayName: 'Alex Nova',
            email: 'alex@larrbi.app',
            provider: AuthProviderType.email,
            createdAt: DateTime.utc(2026, 1, 1),
            lastLoginAt: DateTime.utc(2026, 1, 2),
            syncMode: AccountSyncMode.cloudSynced,
            isVerified: true,
          ),
          accessToken: 'jwt_picker_valid_token',
          signedInAt: DateTime.utc(2026, 1, 2),
        );
        final authService = SkiftAuthService(storage: InMemoryAuthStorage());
        final creditsService = SkiftCreditsService(
          config: SkiftAppConfig.initial(),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              musicDownloadProvider.overrideWith((_) => controller),
              authProvider.overrideWith(
                (_) => AuthController(
                  authService,
                  initialSession: cloudSession,
                  autoHydrate: false,
                ),
              ),
              creditsProvider.overrideWith(
                (_) => CreditsController(
                  service: creditsService,
                  readSession: () => cloudSession,
                  initialState: const CreditsState(balance: 3, isLoaded: true),
                  autoRefresh: false,
                ),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: TrackDownloadActionTile(track: sampleYtmTrack),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('track_option_download')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('download_quality_sheet')), findsOneWidget);
        expect(find.byKey(const Key('download_quality_no_flac')), findsOneWidget);
        expect(
          find.byKey(const Key('download_quality_option_yt:251')),
          findsOneWidget,
        );
      },
    );
  });
}
