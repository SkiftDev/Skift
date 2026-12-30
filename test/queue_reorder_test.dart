import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestQueueAudioController extends SkiftAudioController {
  _TestQueueAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    PlaybackState? initialState,
  }) {
    if (initialState != null) {
      state = initialState;
    }
  }

  final ValueNotifier<Duration> _posNotifier = ValueNotifier<Duration>(
    const Duration(seconds: 20),
  );

  @override
  ValueListenable<Duration> get positionListenable => _posNotifier;

  @override
  Future<void> applySoundLabFx(AudioFxState fx) async {}

  @override
  void dispose() {
    _posNotifier.dispose();
    super.dispose();
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const trackA = MediaTrack(
    id: 'q_track_a',
    title: 'Alpha Drift',
    artist: 'Artist A',
    album: 'Queue Album',
    provider: TrackProvider.local,
    localFilePath: '/music/a.flac',
    durationSec: 210,
  );
  const trackB = MediaTrack(
    id: 'q_track_b',
    title: 'Beta Pulse',
    artist: 'Artist B',
    album: 'Queue Album',
    provider: TrackProvider.local,
    localFilePath: '/music/b.flac',
    durationSec: 195,
  );
  const trackC = MediaTrack(
    id: 'q_track_c',
    title: 'Gamma Horizon',
    artist: 'Artist C',
    album: 'Queue Album',
    provider: TrackProvider.local,
    localFilePath: '/music/c.flac',
    durationSec: 240,
  );
  const trackD = MediaTrack(
    id: 'q_track_d',
    title: 'Delta Echo',
    artist: 'Artist D',
    album: 'Queue Album',
    provider: TrackProvider.local,
    localFilePath: '/music/d.flac',
    durationSec: 225,
  );

  _TestQueueAudioController createController({int currentIndex = 1}) {
    const initialQueue = [trackA, trackB, trackC, trackD];
    return _TestQueueAudioController(
      readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
      readFx: AudioFxState.new,
      ytMusicClient: DirectYtMusicClient(),
      soundCloudClient: DirectSoundCloudClient(),
      initialState: PlaybackState(
        currentTrack: initialQueue[currentIndex],
        queue: initialQueue,
        queueIndex: currentIndex,
        isPlaying: false,
        position: const Duration(seconds: 20),
        duration: const Duration(seconds: 210),
      ),
    );
  }

  test(
    'SkiftAudioController.reorderQueue updates queue order and preserves current track index',
    () {
      final ctrl = createController(currentIndex: 1); // Playing trackB
      addTearDown(ctrl.dispose);

      // Move upcoming trackD (3) ahead of trackC (2) -> [A, B, D, C], current still B @ 1
      ctrl.reorderQueue(3, 2);
      expect(
        ctrl.state.queue.map((t) => t.id).toList(),
        ['q_track_a', 'q_track_b', 'q_track_d', 'q_track_c'],
      );
      expect(ctrl.state.queueIndex, 1);
      expect(ctrl.state.queue[ctrl.state.queueIndex].id, 'q_track_b');

      // Move trackC (3) before current trackB (to index 0) -> [C, A, B, D], current B shifts to 2
      ctrl.reorderQueue(3, 0);
      expect(
        ctrl.state.queue.map((t) => t.id).toList(),
        ['q_track_c', 'q_track_a', 'q_track_b', 'q_track_d'],
      );
      expect(ctrl.state.queueIndex, 2);
      expect(ctrl.state.queue[ctrl.state.queueIndex].id, 'q_track_b');

      // Move trackC (0) after current trackB (to index 3) -> [A, B, D, C], current B shifts to 1
      ctrl.reorderQueue(0, 3);
      expect(
        ctrl.state.queue.map((t) => t.id).toList(),
        ['q_track_a', 'q_track_b', 'q_track_d', 'q_track_c'],
      );
      expect(ctrl.state.queueIndex, 1);
      expect(ctrl.state.queue[ctrl.state.queueIndex].id, 'q_track_b');

      // Move currently playing trackB (1) to index 3 -> [A, D, C, B], current B follows to 3
      ctrl.reorderQueue(1, 3);
      expect(
        ctrl.state.queue.map((t) => t.id).toList(),
        ['q_track_a', 'q_track_d', 'q_track_c', 'q_track_b'],
      );
      expect(ctrl.state.queueIndex, 3);
      expect(ctrl.state.queue[ctrl.state.queueIndex].id, 'q_track_b');
    },
  );

  test('YouTube radio keeps the actual queued pick ahead of new suggestions', () {
    final ctrl = createController();
    addTearDown(ctrl.dispose);
    MediaTrack song(String id) => MediaTrack(
      id: id,
      title: id,
      artist: 'Artist',
      provider: TrackProvider.ytmusic,
      durationSec: 180,
    );
    final seed = song('seed');
    final first = song('first');
    final second = song('second');
    ctrl.state = PlaybackState(
      currentTrack: seed,
      queue: [seed],
      queueIndex: 0,
      autoplayRelated: false,
      relatedSeedTrackId: seed.id,
      relatedTracks: [first, second],
    );
    ctrl.setAutoplayRelated(true);
    expect(ctrl.state.queue[1], first);
    ctrl.state = ctrl.state.copyWith(relatedTracks: [second]);
    expect(ctrl.upcomingRecommendation, first);
    ctrl.playNext(trackC);
    expect(ctrl.upcomingRecommendation, isNull);
  });

  testWidgets('Related previews autoplay and follows queue changes', (tester) async {
    final ctrl = createController(currentIndex: 3);
    ctrl.state = ctrl.state.copyWith(
      relatedSeedTrackId: trackD.id,
      relatedTracks: const [trackD, trackB, trackC],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [audioControllerProvider.overrideWith((ref) => ctrl)],
        child: MaterialApp(theme: SkiftTheme.dark(), home: const NowPlayingSheet()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    await tester.tap(find.byKey(const Key('now_playing_queue_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 380));

    expect(find.text('Related'), findsOneWidget);
    expect(find.text('Plays next'), findsOneWidget);
    expect(tester.getTopLeft(find.text(trackB.title)).dy,
        lessThan(tester.getTopLeft(find.text(trackC.title)).dy));
    expect(find.byIcon(Icons.drag_handle_rounded), findsNothing);

    ctrl.state = ctrl.state.copyWith(autoplayRelated: false);
    await tester.pump();
    expect(find.text('Autoplay is off'), findsOneWidget);
    ctrl.state = ctrl.state.copyWith(
      autoplayRelated: true,
      queue: const [trackD, trackA],
      queueIndex: 0,
    );
    await tester.pump();
    expect(find.text('Queued tracks play first'), findsOneWidget);
    expect(find.text('Plays next'), findsNothing);
    ctrl.state = ctrl.state.copyWith(repeatMode: PlaybackRepeatMode.one);
    await tester.pump();
    expect(find.text('Repeating this track'), findsOneWidget);
  });

  for (final appearance in MusicPlayerAppearance.values) {
    testWidgets(
      'Up Next queue exposes drag handle icons and supports drag-to-reorder in ${appearance.label} theme',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues(<String, Object>{
          'skift_player_appearance_v1': appearance.id,
        });
        final settingsCtrl = await tester.runAsync(() async {
          final ctrl = AppSettingsNotifier();
          await Future<void>.delayed(const Duration(milliseconds: 25));
          return ctrl;
        });
        expect(settingsCtrl, isNotNull);

        late _TestQueueAudioController fakeAudio;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appSettingsProvider.overrideWith((ref) => settingsCtrl!),
              audioControllerProvider.overrideWith((ref) {
                fakeAudio = createController(currentIndex: 0);
                return fakeAudio;
              }),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));

        // Open the Up Next queue drawer from this appearance's queue button
        final queueBtn = appearance.label == 'Stack' || appearance.label == 'Aurelia'
            ? find.text('Queue')
            : find.byKey(const Key('now_playing_queue_button'));
        expect(queueBtn, findsOneWidget);
        await tester.tap(queueBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 380));

        expect(find.byKey(const Key('now_playing_queue_modal')), findsOneWidget);

        // Every Up Next row shows a visible drag handle icon
        for (var i = 0; i < 4; i++) {
          expect(
            find.byKey(Key('now_playing_queue_drag_handle_$i')),
            findsOneWidget,
          );
        }
        expect(find.byIcon(Icons.drag_handle_rounded), findsNWidgets(4));

        // Drag the 4th track (Delta Echo, index 3) up to index 1 via its drag icon
        final handle3 = find.byKey(const Key('now_playing_queue_drag_handle_3'));
        final handle1 = find.byKey(const Key('now_playing_queue_drag_handle_1'));
        final start = tester.getCenter(handle3);
        final dest = Offset(start.dx, tester.getTopLeft(handle1).dy - 4);

        final gesture = await tester.startGesture(start);
        await tester.pump(const Duration(milliseconds: 24));
        const steps = 8;
        for (var s = 1; s <= steps; s++) {
          final dy = start.dy + (dest.dy - start.dy) * (s / steps);
          await gesture.moveTo(Offset(start.dx, dy));
          await tester.pump(const Duration(milliseconds: 30));
        }
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 320));

        expect(
          fakeAudio.state.queue.map((t) => t.id).toList(),
          ['q_track_a', 'q_track_d', 'q_track_b', 'q_track_c'],
        );
        expect(fakeAudio.state.queueIndex, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  test(
    'parseTwoRowItem and resolveMissingQueueDurations fill missing Up Next track durations',
    () async {
      // 1. parseTwoRowItem extracts duration from subtitle or accessibility label
      final fromSubtitle = DirectYtMusicClient.parseTwoRowItem(<String, dynamic>{
        'title': {
          'runs': [
            {'text': 'Nightcall'},
          ],
        },
        'subtitle': {
          'runs': [
            {'text': 'Kavinsky'},
            {'text': ' • '},
            {'text': '4:18'},
          ],
        },
        'navigationEndpoint': {
          'watchEndpoint': {'videoId': 'MV_3Dpw-BRY'},
        },
      });
      expect(fromSubtitle?.durationSec, 258);
      expect(fromSubtitle?.formattedDuration, '4:18');

      final fromA11y = DirectYtMusicClient.parseTwoRowItem(<String, dynamic>{
        'title': {
          'runs': [
            {'text': 'Midnight City'},
          ],
        },
        'subtitle': {
          'runs': [
            {'text': 'M83'},
          ],
        },
        'thumbnailOverlay': {
          'musicItemThumbnailOverlayRenderer': {
            'content': {
              'musicPlayButtonRenderer': {
                'accessibilityPlayData': {
                  'accessibilityData': {
                    'label': 'Play Midnight City - M83 - 4 minutes, 3 seconds',
                  },
                },
              },
            },
          },
        },
        'navigationEndpoint': {
          'watchEndpoint': {'videoId': 'dX3k_QDnzHE'},
        },
      });
      expect(fromA11y?.durationSec, 243);

      // 2. resolveMissingQueueDurations backfills queued tracks with durationSec == 0
      final fakeClient = _FakeDurationYtmClient(
        const {'aBcDeFgHiJ1': 215, 'kLmNoPqRsT2': 194},
      );
      const q = <MediaTrack>[
        MediaTrack(
          id: 'ytm_aBcDeFgHiJ1',
          videoId: 'aBcDeFgHiJ1',
          title: 'Track One',
          artist: 'Artist One',
          provider: TrackProvider.ytmusic,
          durationSec: 0,
        ),
        MediaTrack(
          id: 'ytm_kLmNoPqRsT2',
          videoId: 'kLmNoPqRsT2',
          title: 'Track Two',
          artist: 'Artist Two',
          provider: TrackProvider.ytmusic,
          durationSec: 0,
        ),
      ];
      final ctrl = _TestQueueAudioController(
        readConfig: SkiftAppConfig.initial,
        readFx: () => AudioFxState(),
        ytMusicClient: fakeClient,
        soundCloudClient: DirectSoundCloudClient(),
        initialState: PlaybackState(
          currentTrack: q.first,
          queue: q,
          queueIndex: 0,
        ),
      );
      addTearDown(ctrl.dispose);

      expect(ctrl.state.queue[0].formattedDuration, '--:--');
      expect(ctrl.state.queue[1].formattedDuration, '--:--');

      await ctrl.resolveMissingQueueDurations();

      expect(fakeClient.requestedBatches, 1);
      expect(ctrl.state.queue[0].durationSec, 215);
      expect(ctrl.state.queue[0].formattedDuration, '3:35');
      expect(ctrl.state.queue[1].durationSec, 194);
      expect(ctrl.state.queue[1].formattedDuration, '3:14');
      expect(ctrl.state.currentTrack?.durationSec, 215);
    },
  );
}

class _FakeDurationYtmClient extends DirectYtMusicClient {
  _FakeDurationYtmClient(this._durations);

  final Map<String, int> _durations;
  int requestedBatches = 0;

  @override
  Future<Map<String, int>> fetchMissingDurations(
    Iterable<String> videoIds,
  ) async {
    requestedBatches++;
    final out = <String, int>{};
    for (final id in videoIds) {
      final d = _durations[id];
      if (d != null && d > 0) out[id] = d;
    }
    return out;
  }
}
