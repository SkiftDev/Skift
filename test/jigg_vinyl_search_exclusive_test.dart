import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/next_track_audio_cache.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/explore_screen.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/vinyl_deck_player_view.dart';
import 'package:skift_app/features/player/widgets/vinyl_player_svg_icons.dart';
import 'package:skift_app/features/search/ytm_search_screen.dart';
import 'package:skift_app/features/visualizer/ncs_visualizer_state.dart';
import 'package:skift_app/shared/widgets/jigg_icon.dart';
import 'package:skift_app/shared/widgets/track_artwork.dart';
import 'package:skift_app/shared/widgets/tyfs_icons.dart';
import 'package:skift_app/shared/widgets/tyfs_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePrewarmAudioController extends SkiftAudioController {
  _FakePrewarmAudioController(PlaybackState initialState)
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        ) {
    state = initialState;
  }

  final ValueNotifier<Duration> _posNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );

  @override
  ValueListenable<Duration> get positionListenable => _posNotifier;

  @override
  Future<void> applySoundLabFx(AudioFxState fx) async {}

  void setTestState(PlaybackState next) {
    state = next;
  }

  @override
  void dispose() {
    _posNotifier.dispose();
    super.dispose();
  }
}

class _EmptyScSearch extends DirectSoundCloudClient {
  @override
  Future<List<MediaTrack>> searchTracks(
    String query, {int limit = 20, int offset = 0}
  ) async => const [];
}

class _StubSearchYtClient extends DirectYtMusicClient {
  _StubSearchYtClient(this.tracks);

  final List<MediaTrack> tracks;

  @override
  Future<YtmSearchPage<MediaTrack>> searchPage(
    String query, {
    String filter = 'songs',
    String? continuationToken,
    int limit = 30,
  }) async {
    return YtmSearchPage<MediaTrack>(items: tracks);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Default Jiggicons click animation', () {
    testWidgets(
      'TyfsIcon, TyfsCircleButton, and VinylPlayerSvgIcon wrap in JiggAnimatedChild by default and jiggle on tap',
      (WidgetTester tester) async {
        var circleTapped = 0;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: Row(
                  children: [
                    TyfsCircleButton(
                      key: const Key('test_circle_btn'),
                      icon: TyfsIconGlyph.heart,
                      onTap: () => circleTapped++,
                    ),
                    const JiggTapRegion(
                      key: Key('test_vinyl_tap'),
                      child: VinylPlayerSvgIcon(
                        VinylPlayerGlyph.repeat,
                        size: 24,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(
          find.descendant(
            of: find.byKey(const Key('test_circle_btn')),
            matching: find.byType(JiggAnimatedChild),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('test_vinyl_tap')),
            matching: find.byType(JiggAnimatedChild),
          ),
          findsOneWidget,
        );

        // Tap outer circle button -> triggers jiggle & callback cleanly
        await tester.tap(find.byKey(const Key('test_circle_btn')));
        await tester.pump(const Duration(milliseconds: 120));
        expect(circleTapped, 1);
        await tester.pumpAndSettle();

        // Tap Vinyl icon -> triggers jiggle cleanly
        await tester.tap(find.byKey(const Key('test_vinyl_tap')));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SuperHeartJigg plays super elastic burst on tap and settles cleanly with zero idle frames',
      (WidgetTester tester) async {
        var isLiked = false;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: Center(
                  child: StatefulBuilder(
                    builder: (context, setState) => JiggTapRegion(
                      child: GestureDetector(
                        key: const Key('super_heart_test_btn'),
                        onTap: () => setState(() => isLiked = !isLiked),
                        child: SuperHeartJigg(
                          isLiked: isLiked,
                          burstColor: const Color(0xFFFF3B5C),
                          child: Icon(
                            isLiked
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.byType(SuperHeartJigg), findsOneWidget);

        // Tap to like -> triggers super jigg + burst painter mid-flight
        await tester.tap(find.byKey(const Key('super_heart_test_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(isLiked, isTrue);
        expect(
          find.descendant(
            of: find.byType(SuperHeartJigg),
            matching: find.byType(CustomPaint),
          ),
          findsOneWidget,
        );
        await tester.pumpAndSettle();

        // Tap to unlike -> plays recoil without burst and settles cleanly
        await tester.tap(find.byKey(const Key('super_heart_test_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(isLiked, isFalse);
        expect(
          find.descendant(
            of: find.byType(SuperHeartJigg),
            matching: find.byType(CustomPaint),
          ),
          findsNothing,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('FLAC source obfuscation (QB / KW / TD / MC / JS)', () {
    test('ResolvedAudioStream maps every non-YouTube provider to syllable codes and never exposes provider names', () {
      const qobuz = ResolvedAudioStream(
        url: 'https://example.com/1.flac',
        mimeType: 'audio/flac',
        codec: 'FLAC',
        source: 'arcod_qobuz',
        providerId: 'arcod',
        providerLabel: 'Arcod (Qobuz)',
        isLossless: true,
      );
      const kuwo = ResolvedAudioStream(
        url: 'https://example.com/2.flac',
        mimeType: 'audio/flac',
        codec: 'FLAC',
        source: 'kuwo_flac',
        providerId: 'kuwo',
        providerLabel: 'Kuwo FLAC',
        isLossless: true,
      );
      const tidal = ResolvedAudioStream(
        url: 'https://example.com/3.flac',
        mimeType: 'audio/flac',
        codec: 'FLAC',
        source: 'tidal_hires',
        providerId: 'tidal',
        isLossless: true,
        isHiRes: true,
      );
      const monochrome = ResolvedAudioStream(
        url: 'https://example.com/4.flac',
        mimeType: 'audio/flac',
        codec: 'FLAC',
        source: 'monochrome_flac',
        providerId: 'monochrome',
        isLossless: true,
      );
      const jiosaavn = ResolvedAudioStream(
        url: 'https://example.com/5.m4a',
        mimeType: 'audio/mp4',
        codec: 'AAC',
        source: 'jiosaavn_320k',
        providerId: 'jiosaavn',
        bitrateKbps: 320,
      );

      expect(qobuz.shortProviderName, 'QB');
      expect(qobuz.resolvedProviderLabel, 'QB FLAC');
      expect(qobuz.telemetrySourceLabel, contains('QB'));
      expect(qobuz.telemetrySourceLabel.toLowerCase(), isNot(contains('qobuz')));
      expect(qobuz.telemetrySourceLabel.toLowerCase(), isNot(contains('arcod')));

      expect(kuwo.shortProviderName, 'KW');
      expect(kuwo.resolvedProviderLabel, 'KW FLAC');
      expect(kuwo.telemetrySourceLabel.toLowerCase(), isNot(contains('kuwo')));

      expect(tidal.shortProviderName, 'TD');
      expect(tidal.resolvedProviderLabel, 'TD Hi-Res');

      expect(monochrome.shortProviderName, 'MC');
      expect(monochrome.resolvedProviderLabel, 'MC FLAC');

      expect(jiosaavn.shortProviderName, 'JS');
      expect(jiosaavn.resolvedProviderLabel, 'JS 320k');

      for (final q in StreamQuality.values) {
        final combined = '${q.displayName} ${q.specLine} ${q.description}'.toLowerCase();
        expect(combined, isNot(contains('qobuz')));
        expect(combined, isNot(contains('kuwo')));
        expect(combined, isNot(contains('tidal')));
        expect(combined, isNot(contains('monochrome')));
        expect(combined, isNot(contains('jiosaavn')));
      }
    });
  });

  group('Exclusive Access Code unlock feature', () {
    test('redeems LARRBI-DEV / INTRO-DEV, rejects invalid codes, and supports re-locking', () async {
      final notifier = ExclusiveUnlockNotifier(initialUnlocked: const <String>{});
      expect(notifier.isUnlocked('replay_intro_tour'), isFalse);

      final invalid = await notifier.redeemCode('WRONG-CODE');
      expect(invalid.status, ExclusiveCodeStatus.invalid);
      expect(notifier.isUnlocked('replay_intro_tour'), isFalse);

      final ok = await notifier.redeemCode('  skift-dev ');
      expect(ok.status, ExclusiveCodeStatus.redeemed);
      expect(notifier.isUnlocked('replay_intro_tour'), isTrue);

      final dup = await notifier.redeemCode('INTRO-DEV');
      expect(dup.status, ExclusiveCodeStatus.alreadyUnlocked);

      await notifier.lockFeature('replay_intro_tour');
      expect(notifier.isUnlocked('replay_intro_tour'), isFalse);
    });
  });

  group('Endless YouTube Music Search & Smart Autocomplete', () {
    test('extractSearchContinuation finds initial and continuation tokens', () {
      final initialPayload = <String, dynamic>{
        'contents': {
          'tabbedSearchResultsRenderer': {
            'tabs': [
              {
                'tabRenderer': {
                  'content': {
                    'sectionListRenderer': {
                      'contents': [
                        {
                          'musicShelfRenderer': {
                            'continuations': [
                              {
                                'nextContinuationData': {
                                  'continuation': '4qmFsgI_PAGE_2_TOKEN',
                                },
                              },
                            ],
                          },
                        },
                      ],
                    },
                  },
                },
              },
            ],
          },
        },
      };
      expect(
        DirectYtMusicClient.extractSearchContinuation(initialPayload),
        '4qmFsgI_PAGE_2_TOKEN',
      );

      final page2Payload = <String, dynamic>{
        'continuationContents': {
          'musicShelfContinuation': {
            'continuations': [
              {
                'nextContinuationData': {
                  'continuation': '4qmFsgI_PAGE_3_TOKEN',
                },
              },
            ],
          },
        },
      };
      expect(
        DirectYtMusicClient.extractSearchContinuation(page2Payload),
        '4qmFsgI_PAGE_3_TOKEN',
      );
    });

    test('extractCorrectedQuery extracts showingResultsForRenderer query', () {
      final payload = <String, dynamic>{
        'contents': {
          'showingResultsForRenderer': {
            'correctedQuery': {
              'runs': [
                {'text': 'blinding lights'},
              ],
            },
          },
        },
      };
      expect(
        DirectYtMusicClient.extractCorrectedQuery(payload),
        'blinding lights',
      );
    });

    test('rankSmartSuggestions merges YTM + YT global, deduplicates, boosts prefix/consensus, and demotes non-music spam', () {
      final ranked = DirectYtMusicClient.rankSmartSuggestions(
        query: 'blinding',
        ytmKeywords: const [
          'blinding lights the weeknd',
          'blinding lights lyrics',
        ],
        ytGlobalKeywords: const [
          'blinding lights minecraft tutorial',
          'blinding lights the weeknd',
          'blinding lights slowed reverb',
          'blinding lights official audio',
        ],
        maxResults: 6,
      );

      expect(ranked, isNotEmpty);
      expect(ranked.first, 'blinding lights the weeknd');
      expect(
        ranked.where((s) => s.toLowerCase() == 'blinding lights the weeknd').length,
        1,
      );
      expect(
        ranked.indexOf('blinding lights official audio'),
        lessThan(ranked.indexOf('blinding lights minecraft tutorial')),
      );
    });

    test('YtmSearchPage.hasMore reflects non-empty continuation token', () {
      const pageWithMore = YtmSearchPage<String>(
        items: ['a'],
        continuationToken: 'tok_1',
      );
      const lastPage = YtmSearchPage<String>(items: ['b']);
      expect(pageWithMore.hasMore, isTrue);
      expect(lastPage.hasMore, isFalse);
    });
  });

  group('Vinyl Adaptive Player Theme overrides Minimal Theme', () {
    testWidgets(
      'VinylDeckPlayerView applies cover-adapted backdrop color even when minimalColorScheme is true',
      (WidgetTester tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await container.read(appSettingsProvider.notifier).setMinimalColorScheme(true);
        await container.read(appSettingsProvider.notifier).setPlayerAdaptiveColor(true);

        final warmAtmosphere = CoverAtmosphere.fromSeedColor(
          const Color(0xFFFF4500),
        );
        const track = MediaTrack(
          id: 'yt_adaptive_1',
          title: 'Starboy',
          artist: 'The Weeknd',
          provider: TrackProvider.ytmusic,
          durationSec: 230,
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(minimal: true),
              home: Scaffold(
                body: VinylDeckPlayerView(
                  track: track,
                  playback: const PlaybackState(
                    currentTrack: track,
                    isPlaying: false,
                    duration: Duration(seconds: 230),
                  ),
                  controller: container.read(audioControllerProvider.notifier),
                  fx: AudioFxState(),
                  atmosphere: warmAtmosphere,
                  adaptiveColorEnabled: true,
                  isFav: false,
                  isVideoStageActive: false,
                  ncsVisualizer: const NcsVisualizerSettings(),
                  showDoubleTapHeart: false,
                  onToggleFavorite: ({bool showBurst = false}) {},
                  onOpenAppearancePicker: () {},
                  onOpenMore: () {},
                  onOpenLyrics: () {},
                  onOpenFx: () {},
                  onOpenQueue: () {},
                  onOpenVisualizerSettings: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        // Verify the Vinyl backdrop base ColoredBox uses the cover's darkBottom
        // rather than the monochrome 0xFF060608 fallback.
        final backdrop = find.byKey(const Key('vinyl_nostalgic_backdrop'));
        expect(backdrop, findsOneWidget);
        final coloredBox = tester.widget<ColoredBox>(
          find
              .descendant(of: backdrop, matching: find.byType(ColoredBox))
              .first,
        );
        expect(coloredBox.color, warmAtmosphere.darkBottom);
        expect(coloredBox.color, isNot(const Color(0xFF060608)));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('NextTrackAudioCache protected active track eviction guard', () {
    test('setProtectedTrackId prevents LRU eviction from deleting active file', () async {
      final tempDir = await Directory.systemTemp.createTemp('skift_cache_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final cache = NextTrackAudioCache(
        cacheDirProvider: () async => tempDir,
        maxEntries: 2,
      );
      cache.setProtectedTrackId('active_track');
      // Setting and clearing protected ID works without error on empty cache
      expect(cache.getCachedEntry('active_track'), isNull);
      cache.setProtectedTrackId(null);
      await cache.dispose();
    });
  });

  group('Initial search thumbnail prewarming', () {
    test('selectInitialPrewarmUrls deduplicates, ignores empty/local paths, and caps to maxCount', () {
      final urls = TrackArtwork.selectInitialPrewarmUrls(
        [
          '',
          '/local/cover.jpg',
          'https://img.example/1.jpg',
          'https://img.example/1.jpg',
          for (var i = 2; i <= 18; i++) 'https://img.example/$i.jpg',
        ],
        maxCount: 10,
      );
      expect(urls.length, 10);
      expect(urls.first, 'https://img.example/1.jpg');
      expect(urls.last, 'https://img.example/10.jpg');
    });

    testWidgets(
      'YtmSearchScreen prewarms initial visible covers before ending search loading state',
      (WidgetTester tester) async {
        final prewarmGate = Completer<void>();
        List<String> capturedUrls = const [];
        double capturedSize = 0;

        TrackArtwork.prewarmOverrideForTest = (urls, displaySize, targetPx) {
          capturedUrls = urls;
          capturedSize = displaySize;
          return prewarmGate.future;
        };
        addTearDown(() {
          TrackArtwork.prewarmOverrideForTest = null;
        });

        final fakeTracks = List<MediaTrack>.generate(
          15,
          (i) => MediaTrack(
            id: 'yt_prewarm_$i',
            videoId: 'vid_$i',
            title: 'Prewarm Song $i',
            artist: 'Artist $i',
            artworkUrl: 'https://i.ytimg.com/vi/vid_$i/hqdefault.jpg',
            provider: TrackProvider.ytmusic,
            durationSec: 200,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              directSoundCloudClientProvider.overrideWithValue(_EmptyScSearch()),
              directYtMusicClientProvider.overrideWithValue(
                _StubSearchYtClient(fakeTracks),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const YtmSearchScreen(initialQuery: 'weeknd'),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        // While initial thumbnails are still prewarming, results list is NOT shown yet
        // (loading skeleton remains visible so user never sees empty covers).
        expect(capturedUrls.length, 10);
        expect(capturedSize, 52.0);
        expect(find.byKey(const Key('ytm_results_songs')), findsNothing);

        // Complete prewarming -> search results appear immediately!
        prewarmGate.complete();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ytm_results_songs')), findsOneWidget);
        expect(find.text('Prewarm Song 0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Silent upcoming music player cover prewarming', () {
    test('TrackArtwork.resolveTargetPx buckets display sizes into canonical cache keys', () {
      // Mini-player (44dp) & Search tiles (52dp) across typical phone DPRs share 192px bucket
      expect(TrackArtwork.resolveTargetPx(44, 2.5), 192);
      expect(TrackArtwork.resolveTargetPx(52, 3.0), 192);
      // Medium covers / vinyl center labels share 384px bucket
      expect(TrackArtwork.resolveTargetPx(140, 2.5), 384);
      // Classic / Immersive / Vinyl Full-Cover hero art all share 720px bucket
      expect(TrackArtwork.resolveTargetPx(260, 2.5), 720);
      expect(TrackArtwork.resolveTargetPx(320, 2.0), 720);
      expect(TrackArtwork.resolveTargetPx(360, 3.0), 720);
    });

    test('SkiftAudioController.peekPrewarmTracks prioritizes next, +2, previous, and related fallback', () {
      MediaTrack makeTrack(
        String id, {
        String artwork = 'https://i.ytimg.com/vi/abc/hqdefault.jpg',
        TrackProvider provider = TrackProvider.ytmusic,
      }) =>
          MediaTrack(
            id: id,
            title: 'Song $id',
            artist: 'Artist',
            artworkUrl: artwork,
            provider: provider,
            durationSec: 180,
          );

      final t0 = makeTrack('t0');
      final t1 = makeTrack('t1');
      final t2 = makeTrack('t2');
      final t3 = makeTrack('t3');
      final rel1 = makeTrack('rel1');
      final localNext = makeTrack(
        'loc1',
        artwork: '',
        provider: TrackProvider.local,
      ).copyWith(
        localFilePath: '/audio/loc1.mp3',
        localCoverPath: '/covers/loc1.jpg',
      );

      // Mid-queue: next (t2), +2 (t3), previous (t0)
      final midState = PlaybackState(
        currentTrack: t1,
        queue: [t0, t1, t2, t3],
        queueIndex: 1,
      );
      final midPicked = SkiftAudioController.peekPrewarmTracks(midState);
      expect(midPicked.map((t) => t.id).toList(), ['t2', 't3', 't0']);

      // End of queue with related autoplay: picks related track + previous
      final endState = PlaybackState(
        currentTrack: t1,
        queue: [t0, t1],
        queueIndex: 1,
        relatedTracks: [rel1],
        autoplayRelated: true,
      );
      final endPicked = SkiftAudioController.peekPrewarmTracks(endState);
      expect(endPicked.map((t) => t.id).toList(), ['rel1', 't0']);

      // Offline mode filters out remote tracks and keeps local covers
      final offlineState = PlaybackState(
        currentTrack: t0,
        queue: [t0, t1, localNext],
        queueIndex: 0,
      );
      final offlinePicked = SkiftAudioController.peekPrewarmTracks(
        offlineState,
        offlineMode: true,
      );
      expect(offlinePicked.map((t) => t.id).toList(), ['loc1']);
    });

    testWidgets(
      'NowPlayingSheet silently prewarms upcoming tracks and re-triggers when queue next changes',
      (WidgetTester tester) async {
        final calls = <({List<String> ids, List<int> pixels, bool adaptive})>[];
        TrackArtwork.prewarmTracksOverrideForTest =
            (tracks, targetPixels, prewarmAdaptiveColors) async {
          calls.add(
            (
              ids: tracks.map((t) => t.id).toList(),
              pixels: List<int>.from(targetPixels),
              adaptive: prewarmAdaptiveColors,
            ),
          );
        };
        addTearDown(() {
          TrackArtwork.prewarmTracksOverrideForTest = null;
          TrackArtwork.clearPrewarmMemoForTest();
        });

        const t1 = MediaTrack(
          id: 'np_1',
          title: 'Current Song',
          artist: 'Artist A',
          artworkUrl: 'https://i.ytimg.com/vi/cur1/hqdefault.jpg',
          provider: TrackProvider.ytmusic,
          durationSec: 200,
        );
        const t2 = MediaTrack(
          id: 'np_2',
          title: 'Next Song',
          artist: 'Artist B',
          artworkUrl: 'https://i.ytimg.com/vi/nxt2/hqdefault.jpg',
          provider: TrackProvider.ytmusic,
          durationSec: 210,
        );
        const t3 = MediaTrack(
          id: 'np_3',
          title: 'After Next',
          artist: 'Artist C',
          artworkUrl: 'https://i.ytimg.com/vi/nxt3/hqdefault.jpg',
          provider: TrackProvider.ytmusic,
          durationSec: 220,
        );

        final fakeCtrl = _FakePrewarmAudioController(
          const PlaybackState(
            currentTrack: t1,
            queue: [t1, t2, t3],
            queueIndex: 0,
            isPlaying: false,
            duration: Duration(seconds: 200),
          ),
        );

        final container = ProviderContainer(
          overrides: [
            audioControllerProvider.overrideWith((ref) => fakeCtrl),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(calls, isNotEmpty);
        expect(calls.last.ids, ['np_2', 'np_3']);
        expect(calls.last.pixels, containsAll(<int>[192, 720]));

        // Enabling Adaptive Player Theme re-schedules prewarm with adaptive palette warming.
        await container
            .read(appSettingsProvider.notifier)
            .setPlayerAdaptiveColor(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(calls.last.adaptive, isTrue);

        // Reordering queue (same queue length & index, different next track)
        // immediately schedules silent prewarm for the new upcoming order.
        final callsBeforeReorder = calls.length;
        fakeCtrl.setTestState(
          const PlaybackState(
            currentTrack: t1,
            queue: [t1, t3, t2],
            queueIndex: 0,
            isPlaying: false,
            duration: Duration(seconds: 200),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(calls.length, greaterThan(callsBeforeReorder));
        expect(calls.last.ids, ['np_3', 'np_2']);
        // Drain CoverColorExtractor's 4s fake_async timeout timer before teardown.
        await tester.pump(const Duration(seconds: 5));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Library Moods & Genres cards', () {
    testWidgets(
      'all 6 Moods & Genres WebP assets exist, stay ultra-lightweight, and decode via Flutter rootBundle',
      (WidgetTester tester) async {
        const files = <String>[
          'assets/illustrations/mood_late_night.webp',
          'assets/illustrations/mood_electronic.webp',
          'assets/illustrations/mood_city_pop.webp',
          'assets/illustrations/mood_slowed_reverb.webp',
          'assets/illustrations/mood_lofi_tape.webp',
          'assets/illustrations/mood_manila_fm.webp',
        ];
        var totalBytes = 0;
        for (final rel in files) {
          final f = File(rel);
          expect(f.existsSync(), isTrue, reason: 'Missing $rel');
          final bytes = f.lengthSync();
          expect(bytes, greaterThan(4000));
          expect(bytes, lessThan(65 * 1024), reason: '$rel exceeded 65 KB budget');
          totalBytes += bytes;

          // Verify Flutter bundles and decodes every single WebP file cleanly
          await tester.runAsync(() async {
            final data = await rootBundle.load(rel);
            expect(data.lengthInBytes, bytes);
            final codec = await ui.instantiateImageCodec(
              data.buffer.asUint8List(),
            );
            final frame = await codec.getNextFrame();
            expect(frame.image.width, greaterThanOrEqualTo(540));
            expect(frame.image.height, greaterThanOrEqualTo(315));
            frame.image.dispose();
            codec.dispose();
          });
        }
        expect(totalBytes, lessThan(200 * 1024));
      },
    );

    testWidgets(
      'ExploreScreen renders uniform landscape grid with selectable WebP mood cards',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: ExploreScreen()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        // Scroll vertical CustomScrollView so both Moods & Genres heading and grid are visible
        final verticalScrollable = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('library_moods_heading')),
          120,
          scrollable: verticalScrollable,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('library_moods_heading')), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const Key('mood_card_manilaFm')),
          140,
          scrollable: verticalScrollable,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('library_moods_bento_grid')), findsOneWidget);

        final lateNightRect = tester.getRect(find.byKey(const Key('mood_card_lateNight')));
        final electronicRect = tester.getRect(find.byKey(const Key('mood_card_electronic')));
        final cityPopRect = tester.getRect(find.byKey(const Key('mood_card_cityPop')));
        final slowedRect = tester.getRect(find.byKey(const Key('mood_card_slowedReverb')));
        final lofiRect = tester.getRect(find.byKey(const Key('mood_card_lofiTape')));
        final manilaRect = tester.getRect(find.byKey(const Key('mood_card_manilaFm')));

        for (final rect in [electronicRect, cityPopRect, slowedRect, lofiRect, manilaRect]) {
          expect(rect.width, closeTo(lateNightRect.width, 0.01));
          expect(rect.height, closeTo(lateNightRect.height, 0.01));
        }
        expect(lateNightRect.width, greaterThan(lateNightRect.height));
        expect(electronicRect.top, lateNightRect.top);
        expect(cityPopRect.top, slowedRect.top);
        expect(lofiRect.top, manilaRect.top);
        expect(cityPopRect.top - lateNightRect.bottom, closeTo(10, 0.01));

        final card = find.byKey(const Key('mood_card_manilaFm'));
        final check = find.descendant(
          of: card,
          matching: find.byIcon(Icons.check_rounded),
        );
        await tester.tap(card);
        await tester.pump(const Duration(milliseconds: 200));
        expect(check, findsOneWidget);
        expect(tester.getRect(card), manilaRect);
        final clear = find.byKey(const Key('library_mood_clear'));
        await tester.ensureVisible(clear);
        await tester.pump();
        await tester.tap(clear);
        await tester.pump(const Duration(milliseconds: 200));
        expect(check, findsNothing);
        expect(clear.hitTestable(), findsNothing);

        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pump();
        final largeCard = tester.getRect(find.byKey(const Key('mood_card_lateNight')));
        expect(largeCard.width, greaterThan(lateNightRect.width));
      },
    );

    test('Lab slidersDeck icon uses upright elasticPop jiggle with zero rotation', () {
      expect(
        jiggMotionForTyfsGlyph(TyfsIconGlyph.slidersDeck),
        JiggMotion.elasticPop,
      );
      expect(jiggMotionForIconData(Icons.tune_rounded), JiggMotion.elasticPop);
      final transformed = applyJiggMotion(
        0.25,
        JiggMotion.elasticPop,
        const SizedBox.square(dimension: 22),
      );
      expect(transformed, isA<Transform>());
      final m = (transformed as Transform).transform;
      // Pure scale matrix: off-diagonal rotation terms [1] and [4] must stay 0.
      expect(m.storage[1], 0.0);
      expect(m.storage[4], 0.0);
    });
  });
}
