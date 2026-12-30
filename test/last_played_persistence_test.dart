import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/shell/mobile_shell.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ytmTrack = MediaTrack(
    id: 'ytm_4NRXx6U8ABQ',
    title: 'Blinding Lights',
    artist: 'The Weeknd',
    album: 'After Hours',
    provider: TrackProvider.ytmusic,
    videoId: '4NRXx6U8ABQ',
    durationSec: 200,
    artworkUrl: 'https://i.ytimg.com/vi/4NRXx6U8ABQ/maxresdefault.jpg',
    isLosslessAvailable: true,
    accentSeed: 99,
  );

  const liveRadioTrack = MediaTrack(
    id: 'radio_nightwave',
    title: 'Nightwave FM',
    artist: 'Tokyo Live',
    provider: TrackProvider.radio,
    isLive: true,
    directStreamUrl: 'https://radio.example/live.mp3',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Last played music persistence across app restart', () {
    test('MediaTrack toJson / tryFromJson preserves all metadata fields', () {
      final encoded = ytmTrack.toJson();
      final decoded = MediaTrack.tryFromJson(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.id, ytmTrack.id);
      expect(decoded.title, ytmTrack.title);
      expect(decoded.artist, ytmTrack.artist);
      expect(decoded.album, ytmTrack.album);
      expect(decoded.provider, TrackProvider.ytmusic);
      expect(decoded.videoId, ytmTrack.videoId);
      expect(decoded.durationSec, ytmTrack.durationSec);
      expect(decoded.artworkUrl, ytmTrack.artworkUrl);
      expect(decoded.isLosslessAvailable, isTrue);
      expect(decoded.accentSeed, 99);
    });

    test(
      'restores last played YT Music track at 0:00 paused after simulated restart and ignores live radio',
      () async {
        // Pre-seed SharedPreferences as if a previous app session played ytmTrack.
        SharedPreferences.setMockInitialValues(<String, Object>{
          SkiftAudioController.prefLastPlayedTrackKey:
              jsonEncode(ytmTrack.toJson()),
        });

        final loaded = await SkiftAudioController.loadSavedLastPlayedTrack();
        expect(loaded, isNotNull);
        expect(loaded!.id, ytmTrack.id);
        expect(loaded.videoId, ytmTrack.videoId);

        // Simulate cold restart with pre-loaded track (as done in main.dart).
        final restoredCtrl = SkiftAudioController(
          readConfig: () => SkiftAppConfig.initial(),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
          initialLastPlayedTrack: loaded,
          autoHydrateLastPlayed: false,
        );
        addTearDown(restoredCtrl.dispose);

        expect(restoredCtrl.state.currentTrack?.id, ytmTrack.id);
        expect(restoredCtrl.state.currentTrack?.title, 'Blinding Lights');
        expect(restoredCtrl.state.isPlaying, isFalse);
        expect(restoredCtrl.state.isBuffering, isFalse);
        expect(restoredCtrl.state.position, Duration.zero);
        expect(restoredCtrl.positionListenable.value, Duration.zero);
        expect(restoredCtrl.state.duration, const Duration(seconds: 200));
        expect(restoredCtrl.state.queue.length, 1);

        // Seeking while restored & idle keeps position cleanly at 0:00.
        await restoredCtrl.seek(const Duration(seconds: 85));
        expect(restoredCtrl.state.position, Duration.zero);
        expect(restoredCtrl.positionListenable.value, Duration.zero);

        // Live radio tracks are not restorable music tracks.
        final radioCtrl = SkiftAudioController(
          readConfig: () => SkiftAppConfig.initial(),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
          initialLastPlayedTrack: liveRadioTrack,
          autoHydrateLastPlayed: false,
        );
        addTearDown(radioCtrl.dispose);
        expect(radioCtrl.state.currentTrack, isNull);
      },
    );

    test(
      'async hydration restores saved track when initialLastPlayedTrack is omitted',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          SkiftAudioController.prefLastPlayedTrackKey:
              jsonEncode(ytmTrack.toJson()),
        });

        final ctrl = SkiftAudioController(
          readConfig: () => SkiftAppConfig.initial(),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        );
        addTearDown(ctrl.dispose);

        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(ctrl.state.currentTrack?.id, ytmTrack.id);
        expect(ctrl.state.position, Duration.zero);
        expect(ctrl.state.isPlaying, isFalse);
      },
    );

    test(
      'skips restoring local track whose file was deleted before restart',
      () async {
        const deletedLocal = MediaTrack(
          id: 'local_missing_999',
          title: 'Deleted Song',
          artist: 'Local Artist',
          provider: TrackProvider.local,
          localFilePath: 'C:/nonexistent_skift_path_999/deleted.mp3',
        );
        SharedPreferences.setMockInitialValues(<String, Object>{
          SkiftAudioController.prefLastPlayedTrackKey:
              jsonEncode(deletedLocal.toJson()),
        });

        final loaded = await SkiftAudioController.loadSavedLastPlayedTrack();
        expect(loaded, isNull);
      },
    );

    testWidgets(
      'MobileShell displays restored last played track in bottom mini-player at 0:00 paused',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              initialLastPlayedTrackProvider.overrideWithValue(ytmTrack),
              pulseFeedProvider.overrideWith(
                (_) async => const PulseFeedData(
                  ytmShelves: [
                    MusicShelf(
                      title: 'Quick picks',
                      subtitle: '',
                      tracks: [ytmTrack],
                    ),
                  ],
                  soundCloudTrending: [],
                  serverVaultTracks: [],
                  isFromLiveServer: false,
                ),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const MobileShell(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Bottom mini-player shows restored song title & artist and play button.
        expect(find.text('Blinding Lights'), findsWidgets);
        expect(find.text('The Weeknd'), findsWidgets);
        expect(find.bySemanticsLabel('Play'), findsOneWidget);
        expect(find.bySemanticsLabel('Pause'), findsNothing);
        // Allow the restored track's artwork warm-up timeout to complete.
        await tester.pump(const Duration(seconds: 7));
      },
    );
  });
}
