import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/local/local_library_controller.dart';
import 'package:skift_app/core/local/private_cover_vault.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/taste/user_taste_profiler.dart';
import 'package:skift_app/features/pulse/pulse_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SeededLocalLibraryController extends LocalLibraryController {
  _SeededLocalLibraryController(this._seededTracks)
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
    if (value.tracks.isEmpty && _seededTracks.isNotEmpty) return;
    super.state = value;
  }
}

class _SeededAudioController extends SkiftAudioController {
  _SeededAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    super.readOfflineMode,
    super.onTrackStarted,
  });

  void seedState(PlaybackState next) {
    state = next;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Offline-to-Online Home isolation & playback desync guards', () {
    test('MediaTrack.isLocalOrigin flags reconstructed local history tracks', () {
      const realLocal = MediaTrack(
        id: 'local_1',
        title: 'Kalapastangan',
        artist: 'fitterkarma',
        provider: TrackProvider.local,
        localFilePath: '/music/kalapastangan.flac',
      );
      final historyGhost = ListeningHistoryEntry.fromTrack(realLocal).toMediaTrack();
      const onlineYtm = MediaTrack(
        id: 'ytm_1',
        videoId: 'abc12345678',
        title: 'International Love',
        artist: 'Pitbull',
        provider: TrackProvider.ytmusic,
      );

      expect(realLocal.isLocal, isTrue);
      expect(realLocal.isLocalOrigin, isTrue);
      // History now retains playable local paths. Older entries may lack one.
      expect(historyGhost.localFilePath, realLocal.localFilePath);
      expect(historyGhost.isLocal, isTrue);
      final legacy = historyGhost.copyWith(localFilePath: '');
      expect(legacy.isLocal, isFalse);
      expect(legacy.isLocalOrigin, isTrue);
      expect(historyGhost.isLocalOrigin, isTrue);
      expect(onlineYtm.isLocal, isFalse);
      expect(onlineYtm.isLocalOrigin, isFalse);
    });

    test('buildOfflineLocalFeed hydrates local history entries with real paths and covers', () {
      const fullLocal = MediaTrack(
        id: 'local_1',
        title: 'Kalapastangan',
        artist: 'fitterkarma',
        provider: TrackProvider.local,
        localFilePath: '/music/kalapastangan.flac',
        localCoverPath: '/cache/covers/kalapastangan.jpg',
      );
      final historyGhost = ListeningHistoryEntry.fromTrack(fullLocal).toMediaTrack();

      final offlineFeed = PulseScreen.buildOfflineLocalFeed(
        const [fullLocal],
        liveRecentTracks: [historyGhost],
      );

      expect(offlineFeed.listenAgainTracks, hasLength(1));
      expect(offlineFeed.listenAgainTracks.first.localFilePath, '/music/kalapastangan.flac');
      expect(offlineFeed.listenAgainTracks.first.localCoverPath, '/cache/covers/kalapastangan.jpg');
    });

    testWidgets(
      'Disabling Offline Mode hides local history ghost tracks from Speed dial and Listen again',
      (tester) async {
        const ytmTrack = MediaTrack(
          id: 'ytm_clean_1',
          videoId: 'vidClean0001',
          title: 'International Love',
          artist: 'Pitbull',
          provider: TrackProvider.ytmusic,
          durationSec: 227,
        );
        const realLocal = MediaTrack(
          id: 'local_kalapastangan',
          title: 'Kalapastangan',
          artist: 'fitterkarma',
          provider: TrackProvider.local,
          localFilePath: '/music/kalapastangan.flac',
          localCoverPath: '/cache/covers/kalapastangan.jpg',
          durationSec: 245,
        );
        final localHistoryGhost =
            ListeningHistoryEntry.fromTrack(realLocal).toMediaTrack();

        final container = ProviderContainer(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            localLibraryProvider.overrideWith(
              (ref) => _SeededLocalLibraryController(const [realLocal]),
            ),
            listeningTasteProvider.overrideWith((ref) {
              final notifier = ListeningTasteNotifier(ref);
              notifier.state = ListeningTasteState(
                history: [
                  ListeningHistoryEntry.fromTrack(realLocal),
                  ListeningHistoryEntry.fromTrack(ytmTrack),
                ],
                profile: const UserTasteProfile(),
              );
              return notifier;
            }),
            pulseFeedProvider.overrideWith((ref) async {
              return PulseFeedData(
                ytmShelves: [
                  MusicShelf(
                    title: 'Quick picks',
                    subtitle: 'YOUTUBE MUSIC',
                    tracks: [ytmTrack, localHistoryGhost, realLocal],
                  ),
                ],
                soundCloudTrending: const [],
                listenAgainTracks: [localHistoryGhost, realLocal, ytmTrack],
                serverVaultTracks: [localHistoryGhost],
                isFromLiveServer: true,
                source: PreferredSoundSource.ytMusic,
              );
            }),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const SkiftApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('home_speed_dial_grid')), findsOneWidget);
        expect(find.text('International Love'), findsWidgets);
        // Local music (both full and coverless history ghost) must NOT appear online.
        expect(find.text('Kalapastangan'), findsNothing);
        expect(find.text('LOCAL'), findsNothing);

        // Scroll down to bring Listen again into view and confirm local tracks stay hidden there too.
        await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -380));
        await tester.pumpAndSettle();
        expect(find.text('Listen again'), findsOneWidget);
        expect(find.text('Kalapastangan'), findsNothing);
        expect(find.text('LOCAL'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'playTrack preserves active online playback state when tapping an unplayable track',
      () async {
        const playingYtm = MediaTrack(
          id: 'ytm_active_1',
          videoId: 'vidActive001',
          title: 'International Love',
          artist: 'Pitbull',
          provider: TrackProvider.ytmusic,
          durationSec: 227,
        );
        final coverlessLocalGhost = ListeningHistoryEntry.fromTrack(
          const MediaTrack(
            id: 'local_ghost_1',
            title: 'Kalapastangan',
            artist: 'fitterkarma',
            provider: TrackProvider.local,
            localFilePath: '/music/kalapastangan.flac',
          ),
        ).toMediaTrack();
        const missingDiskLocal = MediaTrack(
          id: 'local_missing_1',
          title: 'Deleted Song',
          artist: 'Offline Artist',
          provider: TrackProvider.local,
          localFilePath: '/nonexistent_skift_test_dir/missing.flac',
        );
        const noSourceOnline = MediaTrack(
          id: 'broken_online_1',
          title: 'Broken Online Card',
          artist: 'Unknown',
          provider: TrackProvider.server,
        );

        final startedTracks = <String>[];
        final controller = _SeededAudioController(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
          readOfflineMode: () => false,
          onTrackStarted: (t, _) => startedTracks.add(t.id),
        );
        addTearDown(controller.dispose);

        // Drain initial idle stream emission from AudioPlayer before seeding active playback.
        await Future<void>.delayed(Duration.zero);
        controller.seedState(
          const PlaybackState(
            currentTrack: playingYtm,
            queue: [playingYtm],
            queueIndex: 0,
            isPlaying: true,
            position: Duration(seconds: 42),
            duration: Duration(seconds: 227),
          ),
        );

        for (final badTrack in [
          coverlessLocalGhost,
          missingDiskLocal,
          noSourceOnline,
        ]) {
          await controller.playTrack(badTrack);
          expect(controller.state.currentTrack?.id, playingYtm.id);
          expect(controller.state.isPlaying, isTrue);
          expect(controller.state.position, const Duration(seconds: 42));
          expect(controller.state.errorMessage, isNotNull);
        }

        // Unplayable tracks must never start playback or pollute recent history.
        expect(startedTracks, isEmpty);
      },
    );
  });
}
