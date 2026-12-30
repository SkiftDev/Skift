import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/local/local_library_controller.dart';
import 'package:skift_app/core/local/private_cover_vault.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/deck/widgets/studio_fx_controls.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/quality_picker_sheet.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/features/pulse/pulse_screen.dart';
import 'package:skift_app/features/search/ytm_search_screen.dart';
import 'package:material_ui/material_ui.dart';

Uint8List _validFlacBytes({
  required int sampleRateHz,
  required int channels,
  required int bitDepth,
  required int totalSamples,
}) {
  final bytes = Uint8List(64);
  bytes[0] = 0x66; // f
  bytes[1] = 0x4C; // L
  bytes[2] = 0x61; // a
  bytes[3] = 0x43; // C
  bytes[4] = 0x00; // STREAMINFO block (type 0)
  bytes[5] = 0x00;
  bytes[6] = 0x00;
  bytes[7] = 34;
  final chBits = (channels - 1) & 0x07;
  final bdBits = (bitDepth - 1) & 0x1F;
  bytes[18] = (sampleRateHz >> 12) & 0xFF;
  bytes[19] = (sampleRateHz >> 4) & 0xFF;
  bytes[20] =
      ((sampleRateHz & 0x0F) << 4) | (chBits << 1) | ((bdBits >> 4) & 0x01);
  bytes[21] = ((bdBits & 0x0F) << 4) | ((totalSamples >> 32) & 0x0F);
  bytes[22] = (totalSamples >> 24) & 0xFF;
  bytes[23] = (totalSamples >> 16) & 0xFF;
  bytes[24] = (totalSamples >> 8) & 0xFF;
  bytes[25] = totalSamples & 0xFF;
  return bytes;
}

class _CountingLosslessClient extends DirectLosslessProvidersClient {
  _CountingLosslessClient(this.streams);
  final List<ResolvedAudioStream> streams;
  int discoverCalls = 0;

  @override
  Future<List<ResolvedAudioStream>> discoverAllProviderStreams({
    void Function(ResolvedAudioStream stream)? onStreamFound,
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
  }) async {
    discoverCalls++;
    await Future<void>.microtask(() {});
    if (onStreamFound != null) streams.forEach(onStreamFound);
    return streams;
  }
}

class _CountingYtClient extends DirectYtMusicClient {
  _CountingYtClient(this.streams);
  final List<ResolvedAudioStream> streams;
  int searchCalls = 0;
  int suggestCalls = 0;
  int radioCalls = 0;
  int browseCalls = 0;

  @override
  Future<List<ResolvedAudioStream>> resolveAllAudioFormats(
    String videoId, {
    bool bypassCache = false,
  }) async {
    return streams;
  }

  @override
  Future<List<MediaTrack>> search(
    String query, {
    String filter = 'songs',
    int limit = 20,
  }) async {
    searchCalls++;
    return const [
      MediaTrack(
        id: 'ytm_online_1',
        videoId: 'dQw4w9WgXcQ',
        title: 'Online YT Result',
        artist: 'YT Artist',
        provider: TrackProvider.ytmusic,
      ),
    ];
  }

  @override
  Future<YtmInstantSuggestions> fetchSearchSuggestions(String query) async {
    suggestCalls++;
    return YtmInstantSuggestions(
      query: query,
      keywords: const ['Online Suggestion'],
      topSongs: const [],
      topArtists: const [],
      topAlbums: const [],
    );
  }

  @override
  Future<List<MediaTrack>> fetchRadioTracks(
    String videoId, {
    int limit = 25,
    bool forceRefresh = false,
  }) async {
    radioCalls++;
    final batchTag = radioCalls.toString().padLeft(3, '0');
    return List<MediaTrack>.generate(
      limit,
      (i) => MediaTrack(
        id: 'ytm_radio_${videoId}_${batchTag}_$i',
        videoId: 'rad${batchTag}_${i.toString().padLeft(4, '0')}',
        title: 'Radio Song $videoId #$i',
        artist: 'YT Artist $i',
        provider: TrackProvider.ytmusic,
      ),
    );
  }

  @override
  Future<List<MediaTrack>> fetchBrowseTracks(
    String browseId, {
    String params = '',
    String fallbackQuery = '',
    String fallbackArtwork = '',
    String fallbackArtist = '',
    String fallbackAlbum = '',
    int limit = 100,
  }) async {
    browseCalls++;
    return const [];
  }
}

class _TestLocalLibraryController extends LocalLibraryController {
  _TestLocalLibraryController(this._seededTracks)
      : super(coverVault: PrivateCoverVault()) {
    super.state = LocalLibraryState(
      tracks: _seededTracks,
      folderPaths: const ['/storage/emulated/0/Music'],
      initialized: true,
    );
  }

  final List<MediaTrack> _seededTracks;

  @override
  set state(LocalLibraryState value) {
    // Prevent async SharedPreferences hydration from wiping seeded test tracks.
    if (value.tracks.isEmpty && _seededTracks.isNotEmpty) {
      return;
    }
    super.state = value;
  }
}

class _TestAudioController extends SkiftAudioController {
  _TestAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    super.losslessClient,
    super.readOfflineMode,
    PlaybackState? initialState,
  }) {
    if (initialState != null) {
      state = initialState;
    }
  }

  void setTestState(PlaybackState next) => state = next;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Offline Mode (Settings + Home YT Music local layout)', () {
    test('buildOfflineLocalFeed organizes local tracks into YT Music-style shelves', () {
      const localTracks = [
        MediaTrack(
          id: 'loc_1',
          title: 'Starboy Master',
          artist: 'The Weeknd',
          provider: TrackProvider.local,
          localFilePath: '/music/starboy.flac',
          isLosslessAvailable: true,
        ),
        MediaTrack(
          id: 'loc_2',
          title: 'After Hours',
          artist: 'The Weeknd',
          provider: TrackProvider.local,
          localFilePath: '/music/after_hours.mp3',
        ),
        MediaTrack(
          id: 'loc_3',
          title: 'Solo Track',
          artist: 'Daft Punk',
          provider: TrackProvider.local,
          localFilePath: '/music/solo.mp3',
        ),
      ];

      final feed = PulseScreen.buildOfflineLocalFeed(localTracks);
      expect(feed.isOffline, isFalse);
      expect(feed.ytmShelves.map((s) => s.title), contains('Quick picks'));
      expect(feed.ytmShelves.map((s) => s.title), contains('Lossless masters'));
      expect(
        feed.ytmShelves.map((s) => s.title),
        contains('More from The Weeknd'),
      );
      expect(feed.serverVaultTracks.length, 3);
    });

    testWidgets('Settings Offline Mode toggle shows all local music on Home like YT Music', (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final localTracks = List.generate(
        5,
        (i) => MediaTrack(
          id: 'local_home_$i',
          title: 'Device Track $i',
          artist: 'Local Star',
          provider: TrackProvider.local,
          localFilePath: '/music/track_$i.flac',
          isLosslessAvailable: i == 0,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          localLibraryProvider.overrideWith(
            (ref) => _TestLocalLibraryController(localTracks),
          ),
          // Online feed intentionally throws if accessed in Offline Mode
          pulseFeedProvider.overrideWith(
            (ref) => Future.error(Exception('Network disabled in offline test')),
          ),
        ],
      );
      addTearDown(container.dispose);

      // 1. Toggle Offline Mode on inside Settings (ProfileMenuSheet)
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const ProfileMenuSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggle = find.byKey(const Key('setting_offline_mode_toggle'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(container.read(appSettingsProvider).offlineMode, isTrue);

      // 2. Render Home (PulseScreen) -> renders Speed dial & local tracks offline!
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

      expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);
      expect(find.text('Quick picks'), findsOneWidget);
      expect(find.text('Device Track 0'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Offline Mode toggle sits under Audio & Library and Playback & Storage, not Sounds & Motion', (tester) async {
      tester.view.physicalSize = const Size(1179, 4200);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // 1. ProfileMenuSheet: Offline Mode is below AUDIO & LIBRARY (not SOUNDS & MOTION)
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const ProfileMenuSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggle = find.byKey(const Key('setting_offline_mode_toggle'));
      expect(toggle, findsOneWidget);

      final soundsMotionY = tester.getTopLeft(find.text('SOUNDS & MOTION')).dy;
      final audioLibraryY = tester.getTopLeft(find.text('AUDIO & LIBRARY')).dy;
      final offlineToggleY = tester.getTopLeft(toggle).dy;
      expect(audioLibraryY, greaterThan(soundsMotionY));
      expect(offlineToggleY, greaterThan(audioLibraryY));

      // 2. App Settings page: Storage, Offline & Backup section is below AUDIO, PLAYBACK & STORAGE
      final appSettingsBtn = find.byKey(const Key('profile_app_settings_item'));
      await tester.tap(appSettingsBtn);
      await tester.pumpAndSettle();

      final settingsList = find.descendant(
        of: find.byKey(const Key('app_settings_sheet')),
        matching: find.byType(ListView),
      );
      final storageBtn = find.byKey(const Key('settings_section_storage_btn'));
      await tester.dragUntilVisible(
        storageBtn,
        settingsList,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
      await tester.tap(storageBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_page_storage')), findsOneWidget);

      final sheetToggle =
          find.byKey(const Key('settings_sheet_offline_mode_toggle'));
      expect(sheetToggle, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Offline Mode blocks YT Music related searches and prevents YT Music from joining local library queue', () async {
      final ytClient = _CountingYtClient(const []);
      var offline = true;

      const localA = MediaTrack(
        id: 'local_a',
        title: 'Local Song A',
        artist: 'Local Artist',
        provider: TrackProvider.local,
        localFilePath: '/music/a.flac',
      );
      const localB = MediaTrack(
        id: 'local_b',
        title: 'Local Song B',
        artist: 'Local Artist',
        provider: TrackProvider.local,
        localFilePath: '/music/b.flac',
      );
      const ytTrack = MediaTrack(
        id: 'ytm_intruder',
        videoId: 'dQw4w9WgXcQ',
        title: 'YT Intruder',
        artist: 'YT Artist',
        provider: TrackProvider.ytmusic,
      );

      final ctrl = _TestAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(),
        ytMusicClient: ytClient,
        soundCloudClient: DirectSoundCloudClient(),
        readOfflineMode: () => offline,
        initialState: const PlaybackState(
          currentTrack: localA,
          queue: [localA, localB],
          queueIndex: 0,
        ),
      );
      addTearDown(ctrl.dispose);

      // 1. Related lookup for local track makes zero YT Music calls in Offline Mode
      final related = await ctrl.loadRelatedForTrack(localA);
      expect(related, isEmpty);
      expect(ytClient.searchCalls, 0);
      expect(ytClient.radioCalls, 0);
      expect(ctrl.state.relatedTracks, isEmpty);
      expect(await ctrl.playNextRelated(), isFalse);

      // 2. addToQueue rejects YT Music tracks in Offline Mode
      ctrl.addToQueue(ytTrack);
      expect(ctrl.state.queue.any((t) => !t.isLocal), isFalse);
      expect(ctrl.state.queue.length, 2);

      // 3. playRelatedTrack rejects YT Music tracks in Offline Mode
      await ctrl.playRelatedTrack(ytTrack);
      expect(ctrl.state.currentTrack?.id, localA.id);
      expect(ctrl.state.queue.any((t) => !t.isLocal), isFalse);

      // 4. playTrack with mixed queue strips YT Music tracks in Offline Mode
      await ctrl.playTrack(localA, queue: const [localA, ytTrack, localB]);
      expect(ctrl.state.queue.map((t) => t.id).toList(), ['local_a', 'local_b']);
      expect(ytClient.searchCalls, 0);
      expect(ytClient.radioCalls, 0);

      // 5. Toggling Offline Mode ON purges pre-existing YT Music related & upcoming queue items
      offline = false;
      ctrl.setTestState(
        ctrl.state.copyWith(
          currentTrack: localA,
          queue: const [localA, ytTrack, localB],
          queueIndex: 0,
          relatedTracks: const [ytTrack],
          relatedSeedTrackId: localA.id,
        ),
      );
      offline = true;
      ctrl.enforceOfflineMode();
      expect(ctrl.state.relatedTracks, isEmpty);
      expect(ctrl.state.queue.map((t) => t.id).toList(), ['local_a', 'local_b']);
      expect(
        SkiftAudioController.peekUpcomingTrack(
          const PlaybackState(
            currentTrack: localA,
            queue: [localA],
            queueIndex: 0,
            autoplayRelated: true,
            relatedTracks: [ytTrack],
          ),
          offlineMode: true,
        ),
        isNull,
      );
    });

    testWidgets('YtmSearchScreen disables YT Music internet search and searches local library in Offline Mode', (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final ytClient = _CountingYtClient(const []);
      const localTracks = [
        MediaTrack(
          id: 'loc_search_1',
          title: 'Midnight Drive',
          artist: 'Synthwave Local',
          provider: TrackProvider.local,
          localFilePath: '/music/midnight.flac',
        ),
        MediaTrack(
          id: 'loc_search_2',
          title: 'Morning Coffee',
          artist: 'Acoustic Local',
          provider: TrackProvider.local,
          localFilePath: '/music/coffee.mp3',
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          directYtMusicClientProvider.overrideWithValue(ytClient),
          localLibraryProvider.overrideWith(
            (ref) => _TestLocalLibraryController(localTracks),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(appSettingsProvider.notifier).setOfflineMode(true);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const YtmSearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ytm_search_offline_banner')), findsOneWidget);
      expect(find.text('Midnight Drive'), findsOneWidget);
      expect(find.text('Morning Coffee'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('ytm_search_input')),
        'Midnight',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Midnight Drive'), findsOneWidget);
      expect(find.text('Morning Coffee'), findsNothing);
      expect(ytClient.suggestCalls, 0);
      expect(ytClient.searchCalls, 0);
      expect(ytClient.browseCalls, 0);
      expect(tester.takeException(), isNull);
    });

    test('PrivateCoverVault skips YT Music and online cover search in Offline Mode', () async {
      final ytClient = _CountingYtClient(const []);
      final tempDir = await Directory.systemTemp.createTemp('skift_offline_cov_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      final vault = PrivateCoverVault(
        ytMusicClient: ytClient,
        vaultRootOverride: () async => tempDir,
        isOfflineMode: () => true,
      );

      const track = MediaTrack(
        id: 'loc_cov_1',
        title: 'Unknown Local Song',
        artist: 'Indie Artist',
        provider: TrackProvider.local,
        localFilePath: '',
      );

      final result = await vault.resolveAndCacheCover(track);
      expect(result, isNull);
      expect(ytClient.searchCalls, 0);
    });

    test('YT Music online playback populates full ~25+ track Up Next queue and continuously tops up near tail', () async {
      final ytClient = _CountingYtClient(const []);

      const seed = MediaTrack(
        id: 'ytm_seed_0',
        videoId: 'seed0000001',
        title: 'Seed Track',
        artist: 'Seed Artist',
        provider: TrackProvider.ytmusic,
      );

      final ctrl = _TestAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(),
        ytMusicClient: ytClient,
        soundCloudClient: DirectSoundCloudClient(),
        readOfflineMode: () => false,
        initialState: const PlaybackState(
          currentTrack: seed,
          queue: [seed],
          queueIndex: 0,
          autoplayRelated: true,
        ),
      );
      addTearDown(ctrl.dispose);

      // 1. Single searched YT Music song expands Up Next to full 26-track radio queue
      await ctrl.loadRelatedForTrack(seed);
      expect(ctrl.state.queue.length, 26);
      expect(ctrl.state.queue.first.id, seed.id);

      // 2. Advancing near the tail (<= 5 tracks left) continuously appends another 25 fresh tracks
      final nearEndIndex = ctrl.state.queue.length - 3;
      final nearEndTrack = ctrl.state.queue[nearEndIndex];
      ctrl.setTestState(
        ctrl.state.copyWith(
          currentTrack: nearEndTrack,
          queueIndex: nearEndIndex,
        ),
      );
      await ctrl.loadRelatedForTrack(nearEndTrack);
      expect(ctrl.state.queue.length, greaterThanOrEqualTo(45));
      expect(
        ctrl.state.queue.map((t) => t.id).toSet().length,
        ctrl.state.queue.length,
      );
    });

    testWidgets('YtmSearchScreen keeps active mini-player pinned at bottom when keyboard is open', (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      tester.view.viewInsets = FakeViewPadding.zero;
      addTearDown(tester.view.reset);

      const activeTrack = MediaTrack(
        id: 'local_playing_1',
        title: 'Currently Spinning',
        artist: 'Local Band',
        provider: TrackProvider.local,
        localFilePath: '/music/spinning.flac',
        durationSec: 180,
      );

      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith(
            (ref) => _TestAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: _CountingYtClient(const []),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(
                currentTrack: activeTrack,
                queue: [activeTrack],
                queueIndex: 0,
                isPlaying: true,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const YtmSearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final miniFinder = find.byKey(const Key('ytm_search_mini_player'));
      expect(miniFinder, findsOneWidget);
      final bottomWithoutKeyboard = tester.getRect(miniFinder).bottom;

      // Simulate on-screen keyboard opening (900 physical px = 300 logical px)
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pumpAndSettle();

      final bottomWithKeyboard = tester.getRect(miniFinder).bottom;
      expect(bottomWithKeyboard, closeTo(bottomWithoutKeyboard, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Turning off Offline Mode clears local library from Home and restores full YT Music catalogs', (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final localTracks = List.generate(
        4,
        (i) => MediaTrack(
          id: 'loc_toggle_$i',
          title: 'Local Only Track $i',
          artist: 'Device Artist',
          provider: TrackProvider.local,
          localFilePath: '/music/local_$i.flac',
        ),
      );
      const ytmCatalogTracks = [
        MediaTrack(
          id: 'ytm_home_1',
          videoId: 'YTMHOME0001',
          title: 'Blinding Lights YT',
          artist: 'The Weeknd',
          provider: TrackProvider.ytmusic,
          durationSec: 200,
        ),
        MediaTrack(
          id: 'ytm_home_2',
          videoId: 'YTMHOME0002',
          title: 'Save Your Tears YT',
          artist: 'The Weeknd',
          provider: TrackProvider.ytmusic,
          durationSec: 215,
        ),
      ];

      final onlineCompleter = Completer<PulseFeedData>();
      var onlineFeedFetches = 0;

      final container = ProviderContainer(
        overrides: [
          localLibraryProvider.overrideWith(
            (ref) => _TestLocalLibraryController(localTracks),
          ),
          pulseFeedProvider.overrideWith((ref) async {
            final offline = ref.watch(
              appSettingsProvider.select((s) => s.offlineMode),
            );
            if (offline) {
              return const PulseFeedData.offline();
            }
            onlineFeedFetches++;
            return onlineCompleter.future;
          }),
        ],
      );
      addTearDown(container.dispose);

      // Start with Offline Mode ON and record a local play into listening history
      await container.read(appSettingsProvider.notifier).setOfflineMode(true);
      await container
          .read(listeningTasteProvider.notifier)
          .recordPlay(localTracks.first);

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

      // In Offline Mode, Home shows local device tracks
      expect(find.text('Local Only Track 0'), findsWidgets);

      // Turn Offline Mode OFF -> Home must immediately show loading skeleton, NOT Local library
      await container.read(appSettingsProvider.notifier).setOfflineMode(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(onlineFeedFetches, greaterThanOrEqualTo(1));
      expect(find.byKey(const Key('pulse_home_skeleton')), findsOneWidget);
      expect(find.text('Local Only Track 0'), findsNothing);
      expect(find.text('Local library'), findsNothing);

      // Online YT Music catalog arrives -> Home renders full YT Music catalog with zero local tracks
      onlineCompleter.complete(
        const PulseFeedData(
          ytmShelves: [
            MusicShelf(
              title: "Today's biggest hits",
              subtitle: 'YOUTUBE MUSIC',
              tracks: ytmCatalogTracks,
            ),
          ],
          soundCloudTrending: [],
          serverVaultTracks: [],
          isFromLiveServer: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Blinding Lights YT'), findsWidgets);
      expect(find.text("Today's biggest hits"), findsOneWidget);
      expect(find.text('Local Only Track 0'), findsNothing);
      expect(find.text('On this device'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Direct numeric input for FX controls (instead of hard knobs)', () {
    testWidgets('StudioParamSliderControl accepts direct keyboard numeric input for Reverb', (tester) async {
      var reverbWet = 0.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (context, setState) => StudioParamSliderControl(
                  label: 'Reverb',
                  valueText: '${(reverbWet * 100).round()}%',
                  value: reverbWet,
                  min: 0,
                  max: 1,
                  defaultValue: 0,
                  step: 0.05,
                  accent: SkiftPalette.electricViolet,
                  onChanged: (v) => setState(() => reverbWet = v),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('fx_input_reverb')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('studio_param_input_dialog')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('studio_param_input_field')),
        '45',
      );
      await tester.tap(find.byKey(const Key('studio_param_input_apply')));
      await tester.pumpAndSettle();

      expect(reverbWet, closeTo(0.45, 0.001));
    });

    testWidgets('StudioRotaryKnob opens direct numeric input dialog on tap', (tester) async {
      var value = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(),
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (context, setState) => StudioRotaryKnob(
                  key: const Key('test_knob'),
                  label: 'Tempo',
                  valueText: '${value.toStringAsFixed(2)}x',
                  value: value,
                  min: 0.5,
                  max: 1.75,
                  defaultValue: 1.0,
                  accent: SkiftPalette.coralRed,
                  onChanged: (v) => setState(() => value = v),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('test_knob')));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('studio_param_input_dialog')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('studio_param_input_field')),
        '1.35',
      );
      await tester.tap(find.byKey(const Key('studio_param_input_apply')));
      await tester.pumpAndSettle();

      expect(value, closeTo(1.35, 0.001));
    });
  });

  group('Quality streams pre-loading & deduplication', () {
    testWidgets('deduplicates in-flight probes and opens QualityPickerSheet immediately from cache', (tester) async {
      const track = MediaTrack(
        id: 'ytm_preload_1',
        videoId: 'dQw4w9WgXcQ',
        title: 'Preloaded Track',
        artist: 'Artist',
        provider: TrackProvider.ytmusic,
        durationSec: 200,
      );
      const flacStream = ResolvedAudioStream(
        id: 'flac:arcod:99',
        url: 'https://arcod.xyz/flac/99',
        mimeType: 'audio/flac',
        codec: 'FLAC',
        source: 'flac_arcod',
        providerId: 'arcod',
        container: 'FLAC',
        bitrateKbps: 920,
        sampleRateHz: 44100,
        bitDepth: 16,
        isLossless: true,
      );
      const ytStream = ResolvedAudioStream(
        id: 'itag:251',
        url: 'https://rr1.googlevideo.com/251',
        mimeType: 'audio/webm',
        codec: 'OPUS',
        source: 'innertube',
        providerId: 'youtube',
        container: 'WEBM',
        bitrateKbps: 134,
        sampleRateHz: 48000,
      );

      final countingLossless = _CountingLosslessClient(const [flacStream]);
      final ytClient = _CountingYtClient(const [ytStream]);

      late _TestAudioController audioCtrl;
      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith((ref) {
            audioCtrl = _TestAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: ytClient,
              soundCloudClient: DirectSoundCloudClient(),
              losslessClient: countingLossless,
              initialState: const PlaybackState(
                currentTrack: track,
                activeStream: ytStream,
              ),
            );
            return audioCtrl;
          }),
        ],
      );
      addTearDown(container.dispose);

      // Force provider creation, then trigger two concurrent inspections -> deduplicated to 1 call!
      final ctrl = container.read(audioControllerProvider.notifier);
      final results = await Future.wait([
        ctrl.inspectStreamsForTrack(track),
        ctrl.inspectStreamsForTrack(track),
      ]);
      expect(countingLossless.discoverCalls, 1);
      expect(results.first.formats.length, 2);
      expect(ctrl.cachedQualityBundleFor(track.id), isNotNull);

      // Opening QualityPickerSheet renders immediately on frame 1 with zero loading!
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: QualityPickerSheet()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('2 verified'), findsOneWidget);
      expect(find.text('Probing providers…'), findsNothing);
      expect(
        find.byKey(Key('quality_stream_row_${flacStream.stableId}')),
        findsOneWidget,
      );
    });
  });

  group('Real FLAC binary detection & Apple Lossless badge below cover art', () {
    test('verifyLocalFlacStream accepts real fLaC header and rejects fake .flac files', () async {
      final tmpDir = await Directory.systemTemp.createTemp('skift_flac_test_');
      addTearDown(() => tmpDir.delete(recursive: true));

      final realFlac = File('${tmpDir.path}/real_hi_res.flac');
      await realFlac.writeAsBytes(
        _validFlacBytes(
          sampleRateHz: 96000,
          channels: 2,
          bitDepth: 24,
          totalSamples: 96000 * 180,
        ),
      );

      final fakeFlac = File('${tmpDir.path}/renamed_mp3.flac');
      await fakeFlac.writeAsBytes(List<int>.filled(64, 0xFF));

      final verified = await SkiftAudioController.verifyLocalFlacStream(
        trackId: 'local_real',
        filePath: realFlac.path,
      );
      expect(verified, isNotNull);
      expect(verified!.isLossless, isTrue);
      expect(verified.isHiRes, isTrue);
      expect(verified.bitDepth, 24);
      expect(verified.sampleRateHz, 96000);
      expect(verified.codec, 'FLAC');

      final rejected = await SkiftAudioController.verifyLocalFlacStream(
        trackId: 'local_fake',
        filePath: fakeFlac.path,
      );
      expect(rejected, isNull);
    });

    testWidgets('NowPlayingSheet shows Apple Lossless badge below cover art for verified FLAC and hides it for OPUS', (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      const track = MediaTrack(
        id: 'local_flac_ui',
        title: 'Audiophile Master',
        artist: 'Studio Band',
        provider: TrackProvider.local,
        localFilePath: '/music/master.flac',
        durationSec: 210,
      );
      const flacStream = ResolvedAudioStream(
        id: 'local_flac:local_flac_ui',
        url: '/music/master.flac',
        mimeType: 'audio/flac',
        codec: 'FLAC',
        source: 'local_flac',
        providerId: 'local',
        bitrateKbps: 1100,
        sampleRateHz: 44100,
        bitDepth: 16,
        isLossless: true,
        isHiRes: false,
      );
      const opusStream = ResolvedAudioStream(
        id: 'itag:251',
        url: 'https://example.com/opus',
        mimeType: 'audio/webm',
        codec: 'OPUS',
        source: 'innertube',
        providerId: 'youtube',
        bitrateKbps: 134,
        sampleRateHz: 48000,
      );

      late _TestAudioController audioCtrl;
      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith((ref) {
            audioCtrl = _TestAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(
                currentTrack: track,
                queue: [track],
                queueIndex: 0,
                activeStream: flacStream,
              ),
            );
            return audioCtrl;
          }),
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
      await tester.pumpAndSettle();

      final badgeFinder = find.byKey(const Key('now_playing_lossless_badge'));
      expect(badgeFinder, findsOneWidget);
      expect(find.text('Lossless'), findsOneWidget);

      // Badge sits cleanly above the track title (below cover photo)
      final badgeRect = tester.getRect(badgeFinder);
      final titleRect =
          tester.getRect(find.byKey(const Key('now_playing_track_title')));
      expect(badgeRect.bottom, lessThan(titleRect.top));

      // Switching to non-FLAC stream hides the Lossless badge cleanly
      audioCtrl.setTestState(
        audioCtrl.state.copyWith(activeStream: opusStream),
      );
      await tester.pumpAndSettle();
      expect(badgeFinder, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
