import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_lyrics_client.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/features/visualizer/ncs_visualizer_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kSampleBetterLyricsTtmlJson = r'''
{
  "ttml": "<tt xmlns=\"http://www.w3.org/ns/ttml\" xmlns:itunes=\"http://music.apple.com/lyric-ttml-internal\" xmlns:ttm=\"http://www.w3.org/ns/ttml#metadata\" itunes:timing=\"Word\"><body dur=\"3:20.000\"><div><p begin=\"27.395\" end=\"28.960\"><span begin=\"27.395\" end=\"27.549\">I</span> <span begin=\"27.549\" end=\"27.740\">been</span> <span begin=\"27.740\" end=\"28.077\">tryna</span> <span begin=\"28.077\" end=\"28.960\">call</span><span ttm:role=\"x-bg\"><span begin=\"28.100\" end=\"28.500\">(oh)</span></span></p><p begin=\"30.189\" end=\"32.529\"><span begin=\"30.189\" end=\"30.396\">I&apos;ve</span> <span begin=\"30.396\" end=\"30.642\">been</span> <span begin=\"30.642\" end=\"31.839\">long</span> <span begin=\"31.839\" end=\"31.996\">e</span><span begin=\"31.996\" end=\"32.529\">nough</span></p><p begin=\"32.873\" end=\"37.394\"><span begin=\"32.873\" end=\"33.346\">Maybe</span> <span begin=\"33.346\" end=\"33.691\">you</span> <span begin=\"33.691\" end=\"34.057\">show</span> <span begin=\"34.057\" end=\"35.382\">me</span></p><p begin=\"38.466\" end=\"40.259\"><span begin=\"38.466\" end=\"38.675\">I&apos;m</span> <span begin=\"38.675\" end=\"39.164\">through</span> <span begin=\"39.164\" end=\"39.307\">with</span><span begin=\"39.307\" end=\"40.259\">drawals</span></p></div></body></tt>"
}
''';

const String _kSampleLyricsPlusJson = '''
{
  "type": "Word",
  "metadata": {
    "title": "Blinding Lights",
    "artist": "The Weeknd",
    "totalDuration": 200000
  },
  "lyrics": [
    {"time": 27400, "duration": 1500, "text": "I been tryna call", "syllabus": [{"time": 27400, "duration": 200, "text": "I"}, {"time": 27600, "duration": 50, "text": " "}, {"time": 27650, "duration": 250, "text": "been"}, {"time": 27900, "duration": 50, "text": " "}, {"time": 27950, "duration": 950, "text": "call"}]},
    {"time": 30200, "duration": 2200, "text": "I've been on my own for long enough", "syllabus": [{"time": 30200, "duration": 400, "text": "I've "}, {"time": 30600, "duration": 1800, "text": "enough"}]},
    {"time": 32900, "duration": 4400, "text": "Maybe you can show me how to love", "syllabus": [{"time": 32900, "duration": 500, "text": "Maybe "}, {"time": 33400, "duration": 3900, "text": "love"}]},
    {"time": 38500, "duration": 1700, "text": "I'm going through withdrawals", "syllabus": [{"time": 38500, "duration": 400, "text": "I'm "}, {"time": 38900, "duration": 1300, "text": "withdrawals"}]}
  ]
}
''';

const String _kSampleLrclibJson = '''
{
  "id": 123,
  "trackName": "Blinding Lights",
  "artistName": "The Weeknd",
  "duration": 200,
  "syncedLyrics": "[00:27.40] I been tryna call\\n[00:30.20] I've been on my own for long enough\\n[00:32.90] Maybe you can show me how to love\\n[00:38.50] I'm going through withdrawals",
  "plainLyrics": "I been tryna call\\nI've been on my own for long enough\\nMaybe you can show me how to love\\nI'm going through withdrawals"
}
''';

class _StubLyricsAdapter implements HttpClientAdapter {
  _StubLyricsAdapter({
    required this.onRequest,
  });

  final Future<ResponseBody> Function(RequestOptions options) onRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return onRequest(options);
  }

  @override
  void close({bool force = false}) {}
}

class _TrackSwitchStubAudioController extends SkiftAudioController {
  _TrackSwitchStubAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
  });

  void setTrackForTest(MediaTrack track) {
    state = state.copyWith(currentTrack: track, isPlaying: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('BetterLyrics TTML parser & always-first word-sync priority', () {
    test(
      'parses BetterLyrics TTML word-sync preserving word spaces, joining split syllables, stripping x-bg, and decoding XML entities',
      () {
        final cand = DirectLyricsClient.parseBetterLyricsTtmlPayload(
          _kSampleBetterLyricsTtmlJson,
          fallbackTrack: 'Blinding Lights',
          fallbackArtist: 'The Weeknd',
        );

        expect(cand, isNotNull);
        expect(cand!.provider, 'betterlyrics');
        expect(cand.durationSec, closeTo(200.0, 0.1));
        expect(cand.wordSync.length, 4);

        final parsedLines = LyricsDocument.attachWordSync(
          LyricsDocument.parseLrc(cand.syncedLyrics),
          cand.wordSync,
        );
        expect(parsedLines.length, 4);
        expect(parsedLines.every((l) => l.hasWords), isTrue);

        // Background vocal "(oh)" must be stripped cleanly
        expect(parsedLines[0].text, 'I been tryna call');
        expect(parsedLines[0].words.map((w) => w.text).join(), 'I been tryna call');

        // XML entity &apos; decoded + split syllable "e" + "nough" joined without space
        expect(parsedLines[1].text, "I've been long enough");
        expect(
          parsedLines[1].words.map((w) => w.text).toList(),
          equals(<String>["I've ", 'been ', 'long ', 'e', 'nough']),
        );

        // Split syllable "with" + "drawals" joined without space
        expect(parsedLines[3].text, "I'm through withdrawals");

        final doc = LyricsDocument(
          found: true,
          source: cand.provider,
          syncedLines: parsedLines,
          plainLyrics: cand.plainLyrics,
        );
        expect(doc.hasWordSync, isTrue);
        expect(doc.formattedSyncedBadge, 'BETTERLYRICS · WORD-SYNC');
      },
    );

    test(
      'always prioritizes BetterLyrics word-sync over faster LRCLIB and LyricsPlus',
      () async {
        final dio = Dio(BaseOptions(responseType: ResponseType.plain));
        dio.httpClientAdapter = _StubLyricsAdapter(
          onRequest: (options) async {
            final uri = options.uri.toString();
            if (uri.contains('lyrics-api.boidu.dev')) {
              // Simulate BetterLyrics responding slower than LRCLIB (650ms > old 350ms cutoff)
              await Future<void>.delayed(const Duration(milliseconds: 520));
              return ResponseBody.fromString(
                _kSampleBetterLyricsTtmlJson,
                200,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            if (uri.contains('lrclib.net/api/get')) {
              await Future<void>.delayed(const Duration(milliseconds: 15));
              return ResponseBody.fromString(_kSampleLrclibJson, 200);
            }
            if (uri.contains('lrclib.net/api/search')) {
              await Future<void>.delayed(const Duration(milliseconds: 20));
              return ResponseBody.fromString('[$_kSampleLrclibJson]', 200);
            }
            if (uri.contains('lyricsplus.binimum.org')) {
              await Future<void>.delayed(const Duration(milliseconds: 60));
              return ResponseBody.fromString(_kSampleLyricsPlusJson, 200);
            }
            return ResponseBody.fromString('', 404);
          },
        );

        final client = DirectLyricsClient(
          ytMusicClient: DirectYtMusicClient(),
          dio: dio,
          enableDiskCache: false,
        );

        final doc = await client.fetchLyrics(
          artist: 'The Weeknd',
          title: 'Blinding Lights',
          durationSec: 200,
        );

        expect(doc.found, isTrue);
        expect(doc.source, 'betterlyrics');
        expect(doc.hasWordSync, isTrue);
        expect(doc.formattedSyncedBadge, 'BETTERLYRICS · WORD-SYNC');
      },
    );

    test(
      'falls back to LyricsPlus word-sync over line-only LRCLIB when BetterLyrics misses',
      () async {
        final dio = Dio(BaseOptions(responseType: ResponseType.plain));
        dio.httpClientAdapter = _StubLyricsAdapter(
          onRequest: (options) async {
            final uri = options.uri.toString();
            if (uri.contains('lyrics-api.boidu.dev')) {
              return ResponseBody.fromString('{"error":"not found"}', 404);
            }
            if (uri.contains('lrclib.net/api/get')) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
              return ResponseBody.fromString(_kSampleLrclibJson, 200);
            }
            if (uri.contains('lyricsplus.binimum.org')) {
              await Future<void>.delayed(const Duration(milliseconds: 450));
              return ResponseBody.fromString(_kSampleLyricsPlusJson, 200);
            }
            return ResponseBody.fromString('', 404);
          },
        );

        final client = DirectLyricsClient(
          ytMusicClient: DirectYtMusicClient(),
          dio: dio,
          enableDiskCache: false,
        );

        final doc = await client.fetchLyrics(
          artist: 'The Weeknd',
          title: 'Blinding Lights',
          durationSec: 200,
        );

        expect(doc.found, isTrue);
        expect(doc.source, 'lyricsplus');
        expect(doc.hasWordSync, isTrue);
        // Verify space-only syllabus token preserved spacing between words
        expect(
          doc.syncedLines.first.words.map((w) => w.text).join(),
          'I been call',
        );
      },
    );

    test(
      'parses LRCLIB lyricsfile YAML word-sync (with & without word end_ms) and cools down 401 BetterLyrics',
      () async {
        const sampleLrclibYaml = '''
version: '1.0'
metadata:
  title: International Love
  artist: Pitbull
  album: Global Warming (Deluxe Version)
  duration_ms: 228000
  instrumental: false
lines:
- text: Went from Mr. 305 (Dade County)
  start_ms: 1477
  end_ms: 3550
  words:
  - text: 'Went '
    start_ms: 1477
  - text: 'from '
    start_ms: 1679
  - text: 'Mr. '
    start_ms: 1847
  - text: '305 '
    start_ms: 1997
  - text: '(Dade '
    start_ms: 3063
  - text: County)
    start_ms: 3196
- text: To Mr. Worldwide (all around the world, ayy, ayy)
  start_ms: 4051
  end_ms: 6538
  words:
  - text: 'To '
    start_ms: 4051
  - text: 'Mr. '
    start_ms: 4300
  - text: 'Worldwide'
    start_ms: 4600
- text: And now we're international, so international
  start_ms: 7763
  end_ms: 12389
  words:
  - text: 'And '
    start_ms: 7763
  - text: 'now '
    start_ms: 8100
  - text: 'international'
    start_ms: 9200
- text: You can't catch me, boy
  start_ms: 16360
  end_ms: 18540
  words:
  - text: 'You '
    start_ms: 16360
  - text: "can't "
    start_ms: 16550
  - text: 'catch '
    start_ms: 16740
  - text: 'boy'
    start_ms: 17100
''';

        final parsed = DirectLyricsClient.parseLrclibLyricsfile(
          sampleLrclibYaml,
          artistName: 'Pitbull',
          trackName: 'International Love',
          durationSec: 228.0,
        );
        expect(parsed, isNotNull);
        expect(parsed!.wordSync.length, 4);

        var betterLyricsCalls = 0;
        final dio = Dio(
          BaseOptions(
            responseType: ResponseType.plain,
            validateStatus: (s) => s != null && s < 600,
          ),
        );
        dio.httpClientAdapter = _StubLyricsAdapter(
          onRequest: (options) async {
            final uri = options.uri.toString();
            if (uri.contains('lyrics-api.boidu.dev')) {
              betterLyricsCalls++;
              return ResponseBody.fromString('', 401);
            }
            if (uri.contains('lrclib.net/api/get')) {
              return ResponseBody.fromString(
                '''
                {
                  "id": 951774,
                  "trackName": "International Love",
                  "artistName": "Pitbull",
                  "duration": 228.0,
                  "hasWordSync": true,
                  "syncedLyrics": "[00:02.94] Line one",
                  "lyricsfile": ${const String.fromEnvironment('UNUSED', defaultValue: '')}${'"'}${sampleLrclibYaml.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', '\\n')}${'"'}
                }
                ''',
                200,
              );
            }
            return ResponseBody.fromString('', 404);
          },
        );

        final client = DirectLyricsClient(
          ytMusicClient: DirectYtMusicClient(),
          dio: dio,
          enableDiskCache: false,
        );

        final doc = await client.fetchLyrics(
          artist: 'Pitbull',
          title: 'International Love',
          durationSec: 227,
        );
        expect(doc.found, isTrue);
        expect(doc.source, 'lrclib');
        expect(doc.hasWordSync, isTrue);
        expect(doc.formattedSyncedBadge, 'LRCLIB · WORD-SYNC');
        expect(doc.syncedLines.first.timestamp.inMilliseconds, 1477);
        expect(doc.syncedLines.first.words.first.start.inMilliseconds, 1477);
        expect(doc.syncedLines.first.words.first.end.inMilliseconds, 1679);

        // Second lookup must skip 401-cooled-down BetterLyrics host completely.
        await client.fetchLyrics(
          artist: 'Pitbull',
          title: 'International Love',
          durationSec: 227,
        );
        expect(betterLyricsCalls, 1);
      },
    );

    test(
      'parses Apple Music string totalDuration ("3:47.280") and prefers exact-duration cut over mismatched word-sync cut',
      () async {
        const apple227Payload = '''
{
  "type": "Word",
  "metadata": {
    "source": "Apple",
    "title": "International Love (feat. Chris Brown)",
    "artist": "Pitbull",
    "totalDuration": "3:47.280"
  },
  "lyrics": [
    {"time": 1904, "duration": 1560, "text": "Went from Mr. 305", "syllabus": [{"time": 1904, "duration": 228, "text": "Went "}, {"time": 2132, "duration": 1332, "text": "305"}]},
    {"time": 4635, "duration": 1531, "text": "To Mr. Worldwide", "syllabus": [{"time": 4635, "duration": 274, "text": "To "}, {"time": 4909, "duration": 1257, "text": "Worldwide"}]},
    {"time": 7763, "duration": 4626, "text": "And now we're international", "syllabus": [{"time": 7763, "duration": 600, "text": "And "}, {"time": 8363, "duration": 4026, "text": "international"}]},
    {"time": 16360, "duration": 2180, "text": "You can't catch me boy", "syllabus": [{"time": 16360, "duration": 500, "text": "You "}, {"time": 16860, "duration": 1680, "text": "boy"}]}
  ]
}
''';
        final parsedApple = DirectLyricsClient.parseLyricsPlusPayload(
          apple227Payload,
          fallbackTrack: 'International Love',
          fallbackArtist: 'Pitbull',
          fallbackDurationSec: 248.0,
        );
        expect(parsedApple, isNotNull);
        expect(parsedApple!.durationSec, closeTo(227.28, 0.05));

        const lrclib248Json = '''
{
  "id": 15645300,
  "trackName": "International Love",
  "artistName": "Pitbull",
  "duration": 248.4,
  "syncedLyrics": "[00:13.14] Went from Mr. 305\\n[00:15.18] To Mr. Worldwide\\n[00:19.04] And now we're international\\n[00:26.74] You can't catch me boy",
  "plainLyrics": "Went from Mr. 305\\nTo Mr. Worldwide\\nAnd now we're international\\nYou can't catch me boy"
}
''';

        final dio = Dio(
          BaseOptions(
            responseType: ResponseType.plain,
            validateStatus: (s) => s != null && s < 600,
          ),
        );
        dio.httpClientAdapter = _StubLyricsAdapter(
          onRequest: (options) async {
            final uri = options.uri.toString();
            if (uri.contains('lyricsplus.binimum.org')) {
              return ResponseBody.fromString(apple227Payload, 200);
            }
            if (uri.contains('lrclib.net/api/get')) {
              return ResponseBody.fromString(lrclib248Json, 200);
            }
            return ResponseBody.fromString('', 404);
          },
        );

        final client = DirectLyricsClient(
          ytMusicClient: DirectYtMusicClient(),
          dio: dio,
          enableDiskCache: false,
        );

        // Playing 248s Official Video: must pick 248s synced cut (13.14s intro),
        // NOT the 227s Apple album cut (which would be 11 seconds early).
        final videoDoc = await client.fetchLyrics(
          artist: 'Pitbull',
          title: 'International Love',
          durationSec: 248,
        );
        expect(videoDoc.found, isTrue);
        expect(videoDoc.source, 'lrclib');
        expect(videoDoc.syncedLines.first.timestamp.inMilliseconds, 13140);

        // Playing 227s Album Audio: must pick 227s Apple word-sync cut!
        final albumDoc = await client.fetchLyrics(
          artist: 'Pitbull',
          title: 'International Love',
          durationSec: 227,
        );
        expect(albumDoc.found, isTrue);
        expect(albumDoc.source, 'lyricsplus');
        expect(albumDoc.hasWordSync, isTrue);
        expect(albumDoc.syncedLines.first.timestamp.inMilliseconds, 1904);
      },
    );

    test(
      'cacheKeyFor separates genuinely different audio cuts (>5s) while coalescing minor metadata variance',
      () {
        const track = MediaTrack(
          id: 'ytm_CdXesX6mYUE',
          videoId: 'CdXesX6mYUE',
          title: 'International Love',
          artist: 'Pitbull',
          provider: TrackProvider.ytmusic,
          durationSec: 248,
        );
        // Minor <=5s variance shares cache entry
        expect(
          DirectLyricsClient.cacheKeyFor(track, durationOverrideSec: 246),
          DirectLyricsClient.cacheKeyFor(track),
        );
        // Switching to 227s Lossless FLAC album cut gets its own cache key
        expect(
          DirectLyricsClient.cacheKeyFor(track, durationOverrideSec: 227),
          isNot(DirectLyricsClient.cacheKeyFor(track)),
        );
      },
    );

    test(
      'attachWordSync disambiguates rapid adjacent lines within 450ms without stealing words',
      () {
        final lines = LyricsDocument.parseLrc('''
[00:10.00] First fast line
[00:10.25] Second fast line
''');
        final attached = LyricsDocument.attachWordSync(lines, [
          {
            'time': 10.005,
            'end': 10.24,
            'text': 'First fast line',
            'words': [
              {'start': 10.005, 'end': 10.12, 'text': 'First '},
              {'start': 10.12, 'end': 10.24, 'text': 'line'},
            ],
          },
          {
            'time': 10.255,
            'end': 10.50,
            'text': 'Second fast line',
            'words': [
              {'start': 10.255, 'end': 10.38, 'text': 'Second '},
              {'start': 10.38, 'end': 10.50, 'text': 'line'},
            ],
          },
        ]);
        expect(attached[0].words.map((w) => w.text).join(), 'First line');
        expect(attached[1].words.map((w) => w.text).join(), 'Second line');
        expect(attached[0].timestamp.inMilliseconds, 10005);
        expect(attached[1].timestamp.inMilliseconds, 10255);
      },
    );

    test(
      'audioControllerProvider onTrackStarted does not throw circular self-read error',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final ctrl = container.read(audioControllerProvider.notifier);
        const sampleLocal = MediaTrack(
          id: 'local_test_1',
          title: 'International Love',
          artist: 'Pitbull',
          provider: TrackProvider.local,
          localFilePath: '/tmp/international_love.mp3',
          durationSec: 227,
        );

        expect(
          () => ctrl.onTrackStarted?.call(sampleLocal, null),
          returnsNormally,
        );
      },
    );
  });

  group('NcsVisualizerWidget automatic cover photo sync on track change', () {
    testWidgets(
      'pushes updated artworkUrl to native WebView when next online track plays (localCoverPath empty) and in fullscreen mode',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
        });

        final bgCalls = <Map<String, Object?>>[];
        final createdViewIds = <int>[];

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
          if (call.method == 'create') {
            final args = call.arguments as Map<Object?, Object?>;
            final viewId = args['id'] as int;
            createdViewIds.add(viewId);
            final viewChannel = MethodChannel(
              'com.skift.app/ncs_webgl_view_$viewId',
            );
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(viewChannel, (viewCall) async {
              if (viewCall.method == 'setBackground') {
                final map = (viewCall.arguments as Map<Object?, Object?>)
                    .map((k, v) => MapEntry(k.toString(), v));
                bgCalls.add(map);
              }
              return true;
            });
            return 0;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform_views, null);
          for (final id in createdViewIds) {
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(
              MethodChannel('com.skift.app/ncs_webgl_view_$id'),
              null,
            );
          }
        });

        const track1 = MediaTrack(
          id: 't1',
          title: 'Song One',
          artist: 'Artist A',
          provider: TrackProvider.ytmusic,
          artworkUrl: 'https://img.example.com/cover_1.jpg',
        );
        const track2 = MediaTrack(
          id: 't2',
          title: 'Song Two',
          artist: 'Artist B',
          provider: TrackProvider.ytmusic,
          artworkUrl: 'https://img.example.com/cover_2.jpg',
        );
        const track3 = MediaTrack(
          id: 't3',
          title: 'Song Three',
          artist: 'Artist C',
          provider: TrackProvider.ytmusic,
          artworkUrl: 'https://img.example.com/cover_3.jpg',
        );

        late _TrackSwitchStubAudioController audioCtrl;
        final trackNotifier = ValueNotifier<MediaTrack?>(track1);
        addTearDown(trackNotifier.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audioControllerProvider.overrideWith((ref) {
                audioCtrl = _TrackSwitchStubAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                );
                return audioCtrl;
              }),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: ValueListenableBuilder<MediaTrack?>(
                  valueListenable: trackNotifier,
                  builder: (_, currentTrack, __) {
                    return NcsVisualizerWidget(track: currentTrack);
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        // Initial cover synced
        expect(
          bgCalls.any((c) => c['source'] == 'https://img.example.com/cover_1.jpg'),
          isTrue,
        );

        // Advance to next online track via widget.track (Now Playing stage flow)
        trackNotifier.value = track2;
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          bgCalls.last['source'],
          'https://img.example.com/cover_2.jpg',
          reason:
              'didUpdateWidget must detect artworkUrl change even when localCoverPath is empty string',
        );

        // Switch to fullscreen flow (widget.track == null) and advance track in audioControllerProvider
        trackNotifier.value = null;
        await tester.pump(const Duration(milliseconds: 50));
        audioCtrl.setTrackForTest(track3);
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          bgCalls.last['source'],
          'https://img.example.com/cover_3.jpg',
          reason:
              'Fullscreen NcsVisualizerWidget must listen to audioControllerProvider track cover changes',
        );
      },
    );
  });
}
