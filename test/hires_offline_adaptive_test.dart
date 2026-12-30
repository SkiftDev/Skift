import 'dart:convert';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/standalone_boot.dart';
import 'package:skift_app/core/downloads/music_download_controller.dart';
import 'package:skift_app/core/local/cue_sheet_parser.dart';
import 'package:skift_app/core/local/local_backup_service.dart';
import 'package:skift_app/core/local/playlist_file_codec.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/adaptive_layout.dart';
import 'package:skift_app/features/visualizer/ncs_visualizer_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('CueSheetParser & CUE ClippingAudioSource', () {
    test('parses MM:SS:FF timestamps at 75 CD frames/sec', () {
      expect(CueSheetParser.parseTimestamp('00:00:00'), Duration.zero);
      expect(
        CueSheetParser.parseTimestamp('03:45:37'),
        Duration(milliseconds: (3 * 60 + 45) * 1000 + ((37 * 1000) / 75).round()),
      );
      expect(CueSheetParser.parseTimestamp('01:60:00'), isNull);
      expect(CueSheetParser.parseTimestamp('01:10:75'), isNull);
      expect(CueSheetParser.parseTimestamp('invalid'), isNull);
    });

    test('splits single-file FLAC album .cue sheet with pregap handling', () {
      const cue = '''
REM GENRE Electronic
REM DATE 2026
PERFORMER "Album Artist"
TITLE "Hi-Res Master"
FILE "Album.flac" WAVE
  TRACK 01 AUDIO
    TITLE "Opening"
    INDEX 01 00:00:00
  TRACK 02 AUDIO
    TITLE "Second Cut"
    PERFORMER "Guest Artist"
    INDEX 00 03:10:00
    INDEX 01 03:12:00
  TRACK 03 AUDIO
    TITLE "Finale"
    INDEX 01 07:00:00
''';
      final doc = CueSheetParser.parse(
        cue,
        baseDirectory: '/music/hires',
        cueFilePath: '/music/hires/Album.cue',
      );
      expect(doc.albumTitle, 'Hi-Res Master');
      expect(doc.albumPerformer, 'Album Artist');
      expect(doc.year, '2026');
      expect(doc.genre, 'Electronic');
      expect(doc.tracks.length, 3);

      expect(doc.tracks[0].start, Duration.zero);
      expect(doc.tracks[0].end, const Duration(minutes: 3, seconds: 10));
      expect(doc.tracks[0].resolvedAudioPath, '/music/hires/Album.flac');

      expect(doc.tracks[1].performer, 'Guest Artist');
      expect(doc.tracks[1].start, const Duration(minutes: 3, seconds: 12));
      expect(doc.tracks[1].end, const Duration(minutes: 7));

      expect(doc.tracks[2].start, const Duration(minutes: 7));
      expect(doc.tracks[2].end, isNull);

      final track = doc.tracks[1].toMediaTrack();
      expect(track.isCueTrack, isTrue);
      expect(track.cueStartMs, const Duration(minutes: 3, seconds: 12).inMilliseconds);
      expect(track.cueEndMs, const Duration(minutes: 7).inMilliseconds);
      expect(track.isLosslessAvailable, isTrue);

      final source = SkiftAudioController.buildLocalAudioSourceForTrack(
        track,
        track.localFilePath,
      );
      expect(source, isA<ClippingAudioSource>());
    });
  });

  group('PlaylistFileCodec (.m3u8 & .pls)', () {
    test('parses and round-trips M3U8 playlists', () {
      const m3u = '''
#EXTM3U
#EXTINF:215,Daft Punk - Digital Love
tracks/digital_love.flac
#EXTINF:-1,Chill Radio
https://stream.example.com/live.aac
''';
      final parsed = PlaylistFileCodec.parse(
        m3u,
        filePath: '/music/favorites.m3u8',
      );
      expect(parsed.name, 'favorites');
      expect(parsed.format, LocalPlaylistFileFormat.m3u8);
      expect(parsed.entries.length, 2);
      expect(parsed.entries[0].artist, 'Daft Punk');
      expect(parsed.entries[0].title, 'Digital Love');
      expect(parsed.entries[0].location, '/music/tracks/digital_love.flac');
      expect(parsed.entries[1].isRemoteUrl, isTrue);

      final tracks = PlaylistFileCodec.resolveEntriesToTracks(parsed.entries);
      expect(tracks.length, 2);
      final encoded = PlaylistFileCodec.encodeM3u8(tracks, playlistName: 'Favs');
      expect(encoded, contains('#EXTM3U'));
      expect(encoded, contains('#PLAYLIST:Favs'));
      expect(encoded, contains('/music/tracks/digital_love.flac'));
    });

    test('parses and round-trips PLS playlists with unordered keys', () {
      const pls = '''
[playlist]
File2=song_b.mp3
Title2=Artist B - Song B
Length2=180
File1=song_a.flac
Title1=Artist A - Song A
Length1=240
NumberOfEntries=2
Version=2
''';
      final parsed = PlaylistFileCodec.parse(pls, filePath: '/music/mix.pls');
      expect(parsed.format, LocalPlaylistFileFormat.pls);
      expect(parsed.entries.length, 2);
      expect(parsed.entries[0].title, 'Song A');
      expect(parsed.entries[1].title, 'Song B');

      final tracks = PlaylistFileCodec.resolveEntriesToTracks(parsed.entries);
      final encoded = PlaylistFileCodec.encodePls(tracks);
      expect(encoded, contains('[playlist]'));
      expect(encoded, contains('NumberOfEntries=2'));
      expect(encoded, contains('File1=/music/song_a.flac'));
    });
  });

  group('LocalBackupService (SHA-256 verified JSON)', () {
    test('excludes sensitive auth/lease keys and round-trips eligible keys', () async {
      expect(LocalBackupService.isBackupEligibleKey('skift_offline_mode_v1'), isTrue);
      expect(LocalBackupService.isBackupEligibleKey('skift_car_dap_mode_v1'), isTrue);
      expect(LocalBackupService.isBackupEligibleKey('skift_auth_token_v1'), isFalse);
      expect(LocalBackupService.isBackupEligibleKey('skift_access_lease_v1'), isFalse);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_offline_mode_v1': true,
        'skift_car_dap_mode_v1': true,
        'skift_local_music_folders_v1': <String>['/music/flac'],
        'skift_auth_session_secret': 'must_not_export',
      });
      final prefs = await SharedPreferences.getInstance();
      final exportedJson = await LocalBackupService.exportToJsonString(prefs: prefs);
      expect(exportedJson, isNot(contains('must_not_export')));

      // Wipe and restore into clean SharedPreferences
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final cleanPrefs = await SharedPreferences.getInstance();
      final result = await LocalBackupService.restoreFromJsonString(
        exportedJson,
        prefs: cleanPrefs,
      );
      expect(result.restoredKeysCount, 3);
      expect(cleanPrefs.getBool('skift_offline_mode_v1'), isTrue);
      expect(cleanPrefs.getBool('skift_car_dap_mode_v1'), isTrue);
      expect(cleanPrefs.getStringList('skift_local_music_folders_v1'), ['/music/flac']);
    });

    test('rejects tampered backup JSON on SHA-256 mismatch', () {
      final valid = LocalBackupService.encodeEntries(<String, Object>{
        'skift_offline_mode_v1': false,
      });
      final map = jsonDecode(valid) as Map<String, dynamic>;
      (map['entries'] as Map<String, dynamic>)['skift_offline_mode_v1'] = true;
      final tampered = jsonEncode(map);

      expect(
        () => LocalBackupService.parseAndValidate(tampered),
        throwsA(isA<LocalBackupFormatException>()),
      );
    });
  });

  group('StandaloneBootPlan', () {
    test('skips online preload and cloud reconcile when offlineMode is enabled', () {
      final plan = StandaloneBootPlan.resolve(
        offlineMode: true,
        hasStoredSession: true,
      );
      expect(plan.offlineMode, isTrue);
      expect(plan.shouldPreloadOnlineFeed, isFalse);
      expect(plan.shouldReconcileCloudInBackground, isFalse);
    });

    test('bounds online preload timeout and enables background cloud reconcile', () {
      final plan = StandaloneBootPlan.resolve(
        offlineMode: false,
        hasStoredSession: true,
      );
      expect(plan.shouldPreloadOnlineFeed, isTrue);
      expect(plan.shouldReconcileCloudInBackground, isTrue);
      expect(plan.feedPreloadTimeout.inMilliseconds, lessThanOrEqualTo(500));
    });
  });

  group('AdaptiveLayoutSpec', () {
    test('classifies phone portrait, tablet split, and Car/DAP ergonomics', () {
      final phone = AdaptiveLayoutSpec.resolve(const Size(390, 844));
      expect(phone.formFactor, AdaptiveFormFactor.phonePortrait);
      expect(phone.useNavigationRail, isFalse);
      expect(phone.useSplitNowPlaying, isFalse);

      final tablet = AdaptiveLayoutSpec.resolve(const Size(1024, 768));
      expect(tablet.formFactor, AdaptiveFormFactor.tabletSplit);
      expect(tablet.useNavigationRail, isTrue);
      expect(tablet.useSplitNowPlaying, isTrue);

      final car = AdaptiveLayoutSpec.resolve(
        const Size(800, 480),
        carDapMode: true,
      );
      expect(car.formFactor, AdaptiveFormFactor.carDap);
      expect(car.isCarDapMode, isTrue);
      expect(car.minTouchTarget, greaterThanOrEqualTo(64.0));
      expect(car.transportPlaySize, greaterThanOrEqualTo(88.0));
    });
  });

  group('NCS Visualizer Classic-only enforcement', () {
    test('disables NCS visualizer when switching away from Classic player', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(ncsVisualizerSettingsProvider.notifier).setEnabled(true);
      expect(container.read(ncsVisualizerSettingsProvider).enabled, isTrue);

      await container
          .read(appSettingsProvider.notifier)
          .setPlayerAppearance(MusicPlayerAppearance.vinylDeck);
      expect(container.read(ncsVisualizerSettingsProvider).enabled, isFalse);

      // Re-enable in Classic, then switch to Car/DAP mode -> must disable
      await container
          .read(appSettingsProvider.notifier)
          .setPlayerAppearance(MusicPlayerAppearance.classic);
      container.read(ncsVisualizerSettingsProvider.notifier).setEnabled(true);
      expect(container.read(ncsVisualizerSettingsProvider).enabled, isTrue);

      await container.read(appSettingsProvider.notifier).setCarDapMode(true);
      expect(container.read(ncsVisualizerSettingsProvider).enabled, isFalse);
    });
  });

  group('Third-party playlist batch download quality presets', () {
    final sampleYtmFormats = <ResolvedAudioStream>[
      const ResolvedAudioStream(
        url: 'https://yt.example/itag249.webm',
        mimeType: 'audio/webm; codecs="opus"',
        codec: 'OPUS',
        bitrateKbps: 48,
        source: 'ytm:249',
      ),
      const ResolvedAudioStream(
        url: 'https://yt.example/itag250.webm',
        mimeType: 'audio/webm; codecs="opus"',
        codec: 'OPUS',
        bitrateKbps: 70,
        source: 'ytm:250',
      ),
      const ResolvedAudioStream(
        url: 'https://yt.example/itag140.m4a',
        mimeType: 'audio/mp4; codecs="mp4a.40.2"',
        codec: 'AAC',
        bitrateKbps: 128,
        source: 'ytm:140',
      ),
      const ResolvedAudioStream(
        url: 'https://yt.example/itag251.webm',
        mimeType: 'audio/webm; codecs="opus"',
        codec: 'OPUS',
        bitrateKbps: 160,
        source: 'ytm:251',
      ),
    ];

    test('ytmHighest selects highest bitrate YouTube Music audio stream', () {
      final chosen = MusicDownloadController.pickYtmBatchStream(
        sampleYtmFormats,
        BatchDownloadQualityPreset.ytmHighest,
      );
      expect(chosen, isNotNull);
      expect(chosen!.bitrateKbps, 160);
      expect(chosen.codec, 'OPUS');
    });

    test('dataSaverMediumOpus selects medium ~68k OPUS instead of lowest 48k', () {
      final chosen = MusicDownloadController.pickYtmBatchStream(
        sampleYtmFormats,
        BatchDownloadQualityPreset.dataSaverMediumOpus,
      );
      expect(chosen, isNotNull);
      expect(chosen!.bitrateKbps, 70);
      expect(chosen.codec, 'OPUS');
    });
  });
}
