import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/home_feed_cache_service.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/taste/user_taste_profiler.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/pulse/pulse_screen.dart';
import 'package:skift_app/shared/widgets/skift_offline_view.dart';
import 'package:skift_app/shared/widgets/skift_skeleton.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControlledYtMusicClient extends DirectYtMusicClient {
  _ControlledYtMusicClient({
    required this.onFetchHome,
  });

  final Future<List<MusicShelf>> Function({bool forceRefresh}) onFetchHome;
  int homeCalls = 0;

  @override
  Future<List<MusicShelf>> fetchHomeShelves({
    UserTasteProfile? profile,
    bool forceRefresh = false,
  }) {
    homeCalls++;
    return onFetchHome(forceRefresh: forceRefresh);
  }
}

class _SilentSoundCloudClient extends DirectSoundCloudClient {
  @override
  Future<List<MediaTrack>> fetchDiscoverTracks({
    String kind = 'trending',
    String genre = 'all-music',
    int limit = 16,
  }) async =>
      const <MediaTrack>[];
}

PulseFeedData _buildSampleYtmFeed({
  required String trackId,
  required String title,
  required String artist,
  String shelfTitle = 'Quick picks',
}) {
  return PulseFeedData(
    ytmShelves: <MusicShelf>[
      MusicShelf(
        title: shelfTitle,
        subtitle: 'YOUTUBE MUSIC',
        tracks: <MediaTrack>[
          MediaTrack(
            id: trackId,
            videoId: trackId,
            title: title,
            artist: artist,
            provider: TrackProvider.ytmusic,
            durationSec: 215,
            artworkUrl: '',
          ),
        ],
      ),
    ],
    soundCloudTrending: const <MediaTrack>[],
    serverVaultTracks: const <MediaTrack>[],
    isFromLiveServer: true,
    source: PreferredSoundSource.ytMusic,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('HomeFeedCacheService serialization & online-only gating', () {
    test('round-trips YT Music and SoundCloud feeds and rejects expired entries',
        () async {
      final ytmFeed = _buildSampleYtmFeed(
        trackId: 'yt_cached_01',
        title: 'Cached Midnight Drive',
        artist: 'Neon Pulse',
      );
      const scFeed = PulseFeedData(
        ytmShelves: <MusicShelf>[],
        soundCloudTrending: <MediaTrack>[
          MediaTrack(
            id: 'sc_999',
            scId: 999,
            title: 'Warehouse Dub',
            artist: 'Sub Bass Collective',
            provider: TrackProvider.soundcloud,
            durationSec: 240,
          ),
        ],
        soundCloudShelves: <MusicShelf>[
          MusicShelf(
            title: 'Top 50 Charts',
            subtitle: 'SOUNDCLOUD CHARTS',
            tracks: <MediaTrack>[
              MediaTrack(
                id: 'sc_999',
                scId: 999,
                title: 'Warehouse Dub',
                artist: 'Sub Bass Collective',
                provider: TrackProvider.soundcloud,
                durationSec: 240,
              ),
            ],
          ),
        ],
        serverVaultTracks: <MediaTrack>[],
        isFromLiveServer: true,
        source: PreferredSoundSource.soundCloud,
      );

      final service = HomeFeedCacheService(
        checkInternet: () async => true,
      );
      await service.save(ytmFeed);
      await service.save(scFeed);

      final loadedYtm = await service.load(PreferredSoundSource.ytMusic);
      final loadedSc = await service.load(PreferredSoundSource.soundCloud);

      expect(loadedYtm, isNotNull);
      expect(loadedYtm!.source, PreferredSoundSource.ytMusic);
      expect(loadedYtm.ytmShelves.first.tracks.first.title, 'Cached Midnight Drive');
      expect(loadedYtm.isFromLiveServer, isFalse);

      expect(loadedSc, isNotNull);
      expect(loadedSc!.source, PreferredSoundSource.soundCloud);
      expect(loadedSc.soundCloudTrending.first.title, 'Warehouse Dub');
      expect(loadedSc.soundCloudShelves.first.title, 'Top 50 Charts');

      // Expired cache entries are rejected cleanly
      final expiredJson = ytmFeed.toCacheJson(
        savedAtMs: DateTime.now()
            .subtract(const Duration(hours: 96))
            .millisecondsSinceEpoch,
      );
      expect(
        PulseFeedData.tryFromCacheJson(
          expiredJson,
          maxAgeMs: const Duration(hours: 72).inMilliseconds,
        ),
        isNull,
      );
    });

    test('preloadIfOnline hydrates cache ONLY when internet is reachable and Offline Mode is off',
        () async {
      final cached = _buildSampleYtmFeed(
        trackId: 'yt_fast_1',
        title: 'Instant Restart Track',
        artist: 'Cache Artist',
      );
      final onlineService = HomeFeedCacheService(
        checkInternet: () async => true,
      );
      await onlineService.save(cached);

      // 1. Online + Offline Mode OFF -> preloads immediately
      final onlinePreload = await onlineService.preloadIfOnline();
      expect(onlinePreload[PreferredSoundSource.ytMusic], isNotNull);
      expect(
        onlinePreload[PreferredSoundSource.ytMusic]!
            .ytmShelves
            .first
            .tracks
            .first
            .title,
        'Instant Restart Track',
      );

      // 2. Offline (no internet) -> refuses to preload cached online catalog
      final offlineService = HomeFeedCacheService(
        checkInternet: () async => false,
      );
      final offlinePreload = await offlineService.preloadIfOnline();
      expect(offlinePreload, isEmpty);

      // 3. Online + Offline Mode ON -> refuses to preload cached online catalog
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('skift_offline_mode_v1', true);
      final offlineModePreload = await onlineService.preloadIfOnline();
      expect(offlineModePreload, isEmpty);
    });
  });

  group('Home music catalog restart behavior', () {
    testWidgets(
      'restarting WITH internet renders cached Home catalog instantly on Frame 1, then silently revalidates in background',
      (tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // Seed persistent cache from previous app session
        final cacheService = HomeFeedCacheService(
          checkInternet: () async => true,
        );
        await cacheService.save(
          _buildSampleYtmFeed(
            trackId: 'yt_prev_session',
            title: 'Previously Cached Anthem',
            artist: 'Session One',
          ),
        );

        // Simulate `main()` startup preload with internet available
        final preloaded = await cacheService.preloadIfOnline();
        expect(preloaded[PreferredSoundSource.ytMusic], isNotNull);

        // Slow live network fetch held open by a Completer
        final liveCompleter = Completer<List<MusicShelf>>();
        final ytmSpy = _ControlledYtMusicClient(
          onFetchHome: ({bool forceRefresh = false}) => liveCompleter.future,
        );

        final container = ProviderContainer(
          overrides: [
            homeFeedCacheServiceProvider.overrideWithValue(cacheService),
            initialOnlineCachedHomeFeedProvider.overrideWithValue(preloaded),
            directYtMusicClientProvider.overrideWithValue(ytmSpy),
            directSoundCloudClientProvider
                .overrideWithValue(_SilentSoundCloudClient()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: PulseScreen()),
            ),
          ),
        );
        // Very first frame — live network has NOT completed yet!
        await tester.pump();

        expect(find.byType(PulseHomeSkeleton), findsNothing);
        expect(find.text('Previously Cached Anthem'), findsWidgets);
        expect(ytmSpy.homeCalls, 1);

        // Complete silent background revalidation with fresh catalog
        liveCompleter.complete(const <MusicShelf>[
          MusicShelf(
            title: 'Quick picks',
            subtitle: 'YOUTUBE MUSIC',
            tracks: <MediaTrack>[
              MediaTrack(
                id: 'yt_fresh_live',
                videoId: 'yt_fresh_live',
                title: 'Fresh Live Drop',
                artist: 'Session Two',
                provider: TrackProvider.ytmusic,
                durationSec: 198,
              ),
            ],
          ),
        ]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // UI smoothly updates in-place to the fresh live catalog & disk cache is updated
        expect(find.text('Fresh Live Drop'), findsWidgets);
        final persistedAfterRefresh =
            await cacheService.load(PreferredSoundSource.ytMusic);
        expect(
          persistedAfterRefresh?.ytmShelves.first.tracks.first.title,
          'Fresh Live Drop',
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'restarting WITHOUT internet never shows cached online catalog and displays Offline view instead',
      (tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // Seed persistent cache from previous online session
        final seedService = HomeFeedCacheService(
          checkInternet: () async => true,
        );
        await seedService.save(
          _buildSampleYtmFeed(
            trackId: 'yt_stale_offline',
            title: 'Should Stay Hidden Offline',
            artist: 'Online Only Artist',
          ),
        );

        // Now restart app with NO internet
        final offlineCacheService = HomeFeedCacheService(
          checkInternet: () async => false,
        );
        final preloaded = await offlineCacheService.preloadIfOnline();
        expect(preloaded, isEmpty);

        final ytmSpy = _ControlledYtMusicClient(
          onFetchHome: ({bool forceRefresh = false}) async =>
              const <MusicShelf>[],
        );

        final container = ProviderContainer(
          overrides: [
            homeFeedCacheServiceProvider.overrideWithValue(offlineCacheService),
            initialOnlineCachedHomeFeedProvider.overrideWithValue(preloaded),
            directYtMusicClientProvider.overrideWithValue(ytmSpy),
            directSoundCloudClientProvider
                .overrideWithValue(_SilentSoundCloudClient()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: PulseScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Should Stay Hidden Offline'), findsNothing);
        expect(find.byType(SkiftOfflineView), findsOneWidget);
        expect(find.text('OFFLINE MODE'), findsNothing);
        expect(find.byKey(const Key('skift_offline_svg_icon')), findsOneWidget);
        expect(ytmSpy.homeCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
