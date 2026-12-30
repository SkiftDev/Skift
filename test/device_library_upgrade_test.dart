import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/local/local_library_controller.dart';
import 'package:skift_app/core/local/local_library_models.dart';
import 'package:skift_app/core/local/local_track_parser.dart';
import 'package:skift_app/core/local/private_cover_vault.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/explore_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _buildMinimalPngBytes() {
  // Valid 8-byte PNG signature + >128 bytes payload so magic & min size checks pass.
  final out = BytesBuilder();
  out.add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  out.add(List<int>.filled(200, 0x2A));
  return out.toBytes();
}

Uint8List _buildMinimalJpegBytes() {
  final out = BytesBuilder();
  out.add(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
  out.add(List<int>.filled(120, 0x55));
  out.add(const [0xFF, 0xD9]);
  return out.toBytes();
}

Uint8List _le32(int v) => Uint8List.fromList([
      v & 0xFF,
      (v >> 8) & 0xFF,
      (v >> 16) & 0xFF,
      (v >> 24) & 0xFF,
    ]);

Uint8List _le16(int v) => Uint8List.fromList([v & 0xFF, (v >> 8) & 0xFF]);

Uint8List _be24(int v) => Uint8List.fromList([
      (v >> 16) & 0xFF,
      (v >> 8) & 0xFF,
      v & 0xFF,
    ]);

Uint8List _be32(int v) => Uint8List.fromList([
      (v >> 24) & 0xFF,
      (v >> 16) & 0xFF,
      (v >> 8) & 0xFF,
      v & 0xFF,
    ]);

/// Synthesizes a valid FLAC header with STREAMINFO (24-bit / 96kHz / stereo / 185s),
/// VORBIS_COMMENT tags, and embedded JPEG PICTURE metadata block.
Uint8List _buildSyntheticFlac({
  int sampleRateHz = 96000,
  int channels = 2,
  int bitDepth = 24,
  int durationSec = 185,
  Map<String, String> comments = const {
    'TITLE': 'Nightcall',
    'ARTIST': 'Kavinsky',
    'ALBUM': 'OutRun',
    'GENRE': 'Synthwave',
    'DATE': '2013',
    'TRACKNUMBER': '4',
  },
  bool includePicture = true,
}) {
  final b = BytesBuilder();
  b.add(ascii.encode('fLaC'));

  // Block 0: STREAMINFO (34 bytes)
  final streamInfo = Uint8List(34);
  final totalSamples = sampleRateHz * durationSec;
  final chMinus1 = (channels - 1) & 0x07;
  final bpsMinus1 = (bitDepth - 1) & 0x1F;
  streamInfo[10] = (sampleRateHz >> 12) & 0xFF;
  streamInfo[11] = (sampleRateHz >> 4) & 0xFF;
  streamInfo[12] = ((sampleRateHz & 0x0F) << 4) |
      (chMinus1 << 1) |
      ((bpsMinus1 >> 4) & 0x01);
  streamInfo[13] = ((bpsMinus1 & 0x0F) << 4) | ((totalSamples >> 32) & 0x0F);
  streamInfo[14] = (totalSamples >> 24) & 0xFF;
  streamInfo[15] = (totalSamples >> 16) & 0xFF;
  streamInfo[16] = (totalSamples >> 8) & 0xFF;
  streamInfo[17] = totalSamples & 0xFF;

  b.addByte(0x00); // not last, type 0
  b.add(_be24(streamInfo.length));
  b.add(streamInfo);

  // Block 4: VORBIS_COMMENT
  final vc = BytesBuilder();
  final vendor = utf8.encode('skift-test');
  vc.add(_le32(vendor.length));
  vc.add(vendor);
  vc.add(_le32(comments.length));
  for (final e in comments.entries) {
    final kv = utf8.encode('${e.key}=${e.value}');
    vc.add(_le32(kv.length));
    vc.add(kv);
  }
  final vcBytes = vc.toBytes();
  b.addByte(includePicture ? 0x04 : 0x84);
  b.add(_be24(vcBytes.length));
  b.add(vcBytes);

  // Block 6: PICTURE
  if (includePicture) {
    final pic = BytesBuilder();
    pic.add(List<int>.filled(32, 0)); // minimal picture header prefix
    pic.add(_buildMinimalJpegBytes());
    final picBytes = pic.toBytes();
    b.addByte(0x86); // last, type 6
    b.add(_be24(picBytes.length));
    b.add(picBytes);
  }

  return b.toBytes();
}

/// Synthesizes a valid RIFF/WAVE header (24-bit, 48kHz, stereo, 10s data chunk).
Uint8List _buildSyntheticWav({
  int sampleRateHz = 48000,
  int channels = 2,
  int bitDepth = 24,
  int durationSec = 10,
}) {
  final byteRate = sampleRateHz * channels * (bitDepth ~/ 8);
  final blockAlign = channels * (bitDepth ~/ 8);
  final dataSize = byteRate * durationSec;
  final b = BytesBuilder();
  b.add(ascii.encode('RIFF'));
  b.add(_le32(36 + dataSize));
  b.add(ascii.encode('WAVE'));
  b.add(ascii.encode('fmt '));
  b.add(_le32(16));
  b.add(_le16(1)); // PCM
  b.add(_le16(channels));
  b.add(_le32(sampleRateHz));
  b.add(_le32(byteRate));
  b.add(_le16(blockAlign));
  b.add(_le16(bitDepth));
  b.add(ascii.encode('data'));
  b.add(_le32(dataSize));
  b.add(List<int>.filled(64, 0));
  return b.toBytes();
}

/// Synthesizes an ID3v2.3 tag with extended metadata frames.
Uint8List _buildSyntheticId3v23() {
  Uint8List textFrame(String id, String text) {
    final payload = Uint8List.fromList([3, ...utf8.encode(text)]);
    final fb = BytesBuilder();
    fb.add(ascii.encode(id));
    fb.add(_be32(payload.length));
    fb.add(const [0, 0]);
    fb.add(payload);
    return fb.toBytes();
  }

  final body = BytesBuilder()
    ..add(textFrame('TIT2', 'Resonance'))
    ..add(textFrame('TPE1', 'HOME'))
    ..add(textFrame('TALB', 'Odyssey'))
    ..add(textFrame('TCON', '(17)Synthwave'))
    ..add(textFrame('TDRC', '2014-07-01'))
    ..add(textFrame('TRCK', '3/12'))
    ..add(textFrame('TLEN', '213000'));
  final bodyBytes = body.toBytes();
  final size = bodyBytes.length;

  // Sync-safe 28-bit size
  final ss = Uint8List.fromList([
    (size >> 21) & 0x7F,
    (size >> 14) & 0x7F,
    (size >> 7) & 0x7F,
    size & 0x7F,
  ]);

  final out = BytesBuilder()
    ..add(ascii.encode('ID3'))
    ..add(const [3, 0, 0])
    ..add(ss)
    ..add(bodyBytes);
  return out.toBytes();
}

class _SeededLocalLibraryController extends LocalLibraryController {
  _SeededLocalLibraryController(LocalLibraryState initial)
      : super(
          coverVault: PrivateCoverVault(
            ytMusicClient: DirectYtMusicClient(),
          ),
        ) {
    super.state = initial;
  }

  bool refetchCoverCalled = false;
  String? lastRefetchedTrackId;
  bool syncCoversBatchCalled = false;

  @override
  set state(LocalLibraryState value) {
    // Prevent SharedPreferences empty hydration from clearing test-seeded state.
    if (value.tracks.isEmpty &&
        value.folderPaths.isEmpty &&
        super.state.tracks.isNotEmpty) {
      return;
    }
    super.state = value;
  }

  @override
  Future<bool> refetchTrackCover(String trackId) async {
    refetchCoverCalled = true;
    lastRefetchedTrackId = trackId;
    return true;
  }

  @override
  Future<void> syncCoversForTrackIds(
    Iterable<String> trackIds, {
    bool forceRefresh = false,
  }) async {
    syncCoversBatchCalled = true;
  }
}

class _FakeAudioController extends SkiftAudioController {
  _FakeAudioController()
      : super(
          readConfig: () =>
              const SkiftAppConfig(apiBaseUrl: 'https://larrbi.app'),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        );

  final List<MediaTrack> playedTracks = [];
  List<MediaTrack> lastQueue = const [];

  @override
  Future<void> playTrack(
    MediaTrack track, {
    List<MediaTrack>? queue,
    bool isManualPlay = true,
  }) async {
    playedTracks.add(track);
    final q = queue ?? [track];
    lastQueue = q;
    final idx = q.indexWhere((t) => t.id == track.id);
    state = state.copyWith(
      currentTrack: track,
      queue: q,
      queueIndex: idx >= 0 ? idx : 0,
      isPlaying: isManualPlay,
    );
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Enhanced local audio header parser & utilities', () {
    test(
        'parses FLAC STREAMINFO (24-bit/96kHz), Vorbis comments & embedded picture',
        () {
      final bytes = _buildSyntheticFlac();
      final meta = extractEmbeddedAudioMetadata(bytes);

      expect(meta.title, 'Nightcall');
      expect(meta.artist, 'Kavinsky');
      expect(meta.album, 'OutRun');
      expect(meta.genre, 'Synthwave');
      expect(meta.year, '2013');
      expect(meta.trackNumber, 4);
      expect(meta.sampleRateHz, 96000);
      expect(meta.bitDepth, 24);
      expect(meta.channels, 2);
      expect(meta.durationSec, 185);
      expect(meta.isHighRes, isTrue);
      expect(meta.hasCover, isTrue);
      expect(meta.coverExt, 'jpg');
    });

    test('parses WAV RIFF/fmt/data audio specs and duration', () {
      final wavBytes = _buildSyntheticWav(
        sampleRateHz: 48000,
        channels: 2,
        bitDepth: 24,
        durationSec: 12,
      );
      final meta = extractEmbeddedAudioMetadata(wavBytes);

      expect(meta.sampleRateHz, 48000);
      expect(meta.bitDepth, 24);
      expect(meta.channels, 2);
      expect(meta.durationSec, 12);
      expect(meta.isHighRes, isTrue);
    });

    test('parses extended ID3v2.3 frames (genre, year, track number, length)',
        () {
      final id3Bytes = _buildSyntheticId3v23();
      final meta = extractEmbeddedAudioMetadata(id3Bytes);

      expect(meta.title, 'Resonance');
      expect(meta.artist, 'HOME');
      expect(meta.album, 'Odyssey');
      expect(meta.genre, 'Synthwave');
      expect(meta.year, '2014');
      expect(meta.trackNumber, 3);
      expect(meta.durationSec, 213);
    });

    test('formats byte sizes, durations, audio specs, and paths cleanly', () {
      expect(formatByteSize(0), '0 B');
      expect(formatByteSize(850 * 1024), '850 KB');
      expect(formatByteSize(14 * 1024 * 1024), '14.0 MB');
      expect(formatByteSize(1500 * 1024 * 1024), '1.46 GB');
      expect(formatTotalDuration(45), '45s');
      expect(formatTotalDuration(210), '3m 30s');
      expect(formatTotalDuration(3725), '1h 2m');
      expect(
        formatAudioSpecLabel(format: 'FLAC', sampleRateHz: 96000, bitDepth: 24),
        'FLAC · 24-bit/96kHz',
      );
      expect(
        formatAudioSpecLabel(format: 'FLAC', sampleRateHz: 44100, bitDepth: 16),
        'FLAC · 16-bit/44.1kHz',
      );
      expect(localAudioFormatLabel('/Music/album/song.opus'), 'OPUS');
      expect(
        parentDirectoryPath(r'C:\Music\Synth\track.flac'),
        r'C:\Music\Synth',
      );
      expect(folderDisplayName(r'C:\Music\Synth'), 'Synth');
    });
  });

  group('LocalLibraryOrganizer stats, filtering, sorting & grouping', () {
    const tFlacHiRes = MediaTrack(
      id: 'local_1',
      title: 'Nightcall',
      artist: 'Kavinsky',
      album: 'OutRun',
      durationSec: 258,
      provider: TrackProvider.local,
      localFilePath: '/Music/Synthwave/Kavinsky - Nightcall.flac',
      localCoverPath: '/vault/cover1.jpg',
      isLosslessAvailable: true,
      accentSeed: 1,
    );
    const tMp3 = MediaTrack(
      id: 'local_2',
      title: 'Resonance',
      artist: 'HOME',
      album: 'Odyssey',
      durationSec: 213,
      provider: TrackProvider.local,
      localFilePath: '/Music/Chill/HOME - Resonance.mp3',
      accentSeed: 2,
    );
    const tLoose = MediaTrack(
      id: 'local_3',
      title: 'After Dark',
      artist: 'Mr.Kitty',
      album: '',
      durationSec: 259,
      provider: TrackProvider.local,
      localFilePath: '/Downloads/Mr.Kitty - After Dark.opus',
      accentSeed: 3,
    );

    final metaById = <String, LocalTrackMeta>{
      'local_1': const LocalTrackMeta(
        trackId: 'local_1',
        filePath: '/Music/Synthwave/Kavinsky - Nightcall.flac',
        parentFolder: '/Music/Synthwave',
        rootFolder: '/Music',
        format: 'FLAC',
        sizeBytes: 42 * 1024 * 1024,
        modifiedEpochMs: 1700000000000,
        sampleRateHz: 96000,
        bitDepth: 24,
        channels: 2,
        genre: 'Synthwave',
        year: '2013',
        trackNumber: 1,
      ),
      'local_2': const LocalTrackMeta(
        trackId: 'local_2',
        filePath: '/Music/Chill/HOME - Resonance.mp3',
        parentFolder: '/Music/Chill',
        rootFolder: '/Music',
        format: 'MP3',
        sizeBytes: 8 * 1024 * 1024,
        modifiedEpochMs: 1710000000000,
        genre: 'Chillwave',
      ),
      'local_3': const LocalTrackMeta(
        trackId: 'local_3',
        filePath: '/Downloads/Mr.Kitty - After Dark.opus',
        parentFolder: '/Downloads',
        rootFolder: '/Downloads',
        format: 'OPUS',
        sizeBytes: 5 * 1024 * 1024,
        modifiedEpochMs: 1720000000000,
      ),
    };

    const allTracks = [tFlacHiRes, tMp3, tLoose];
    const roots = ['/Music', '/Downloads'];

    test('computes accurate aggregate stats and format counts', () {
      final stats = LocalLibraryOrganizer.computeStats(
        tracks: allTracks,
        metaById: metaById,
        linkedFolders: roots,
      );
      expect(stats.totalTracks, 3);
      expect(stats.uniqueArtists, 3);
      expect(stats.uniqueAlbums, 2);
      expect(stats.uniqueFolders, 3);
      expect(stats.losslessCount, 1);
      expect(stats.highResCount, 1);
      expect(stats.coversCount, 1);
      expect(stats.missingCoversCount, 2);
      expect(stats.totalBytes, 55 * 1024 * 1024);
      expect(stats.totalDurationSec, 258 + 213 + 259);
    });

    test(
        'filters by quickFilter, format, folder scope, and query, and sorts properly',
        () {
      final lossless = LocalLibraryOrganizer.filterAndSortTracks(
        tracks: allTracks,
        metaById: metaById,
        quickFilter: LocalQuickFilter.lossless,
      );
      expect(lossless.map((t) => t.id), ['local_1']);

      final missingArt = LocalLibraryOrganizer.filterAndSortTracks(
        tracks: allTracks,
        metaById: metaById,
        quickFilter: LocalQuickFilter.missingArt,
      );
      expect(missingArt.map((t) => t.id), ['local_3', 'local_2']);

      final byFolder = LocalLibraryOrganizer.filterAndSortTracks(
        tracks: allTracks,
        metaById: metaById,
        folderScopePath: '/Music',
      );
      expect(byFolder.length, 2);

      final byGenreSearch = LocalLibraryOrganizer.filterAndSortTracks(
        tracks: allTracks,
        metaById: metaById,
        query: 'chillwave',
      );
      expect(byGenreSearch.map((t) => t.id), ['local_2']);

      final bySizeDesc = LocalLibraryOrganizer.filterAndSortTracks(
        tracks: allTracks,
        metaById: metaById,
        sortOption: LocalSortOption.fileSize,
        sortAscending: false,
      );
      expect(bySizeDesc.map((t) => t.id), ['local_1', 'local_2', 'local_3']);

      final byRecent = LocalLibraryOrganizer.filterAndSortTracks(
        tracks: allTracks,
        metaById: metaById,
        quickFilter: LocalQuickFilter.recent,
      );
      expect(byRecent.map((t) => t.id), ['local_3', 'local_2', 'local_1']);
    });

    test('groups into Albums, Artists, and Folders with clean breadcrumbs', () {
      final albums = LocalLibraryOrganizer.groupByAlbums(
        tracks: allTracks,
        metaById: metaById,
        linkedFolders: roots,
      );
      expect(albums.length, 3);
      // Singles & Loose Tracks always placed last
      expect(albums.last.title, LocalLibraryOrganizer.untitledAlbumLabel);

      final artists = LocalLibraryOrganizer.groupByArtists(
        tracks: allTracks,
        metaById: metaById,
        linkedFolders: roots,
      );
      expect(artists.length, 3);

      final folders = LocalLibraryOrganizer.groupByFolders(
        tracks: allTracks,
        metaById: metaById,
        linkedFolders: roots,
      );
      expect(folders.length, 3);
      expect(
        folders.any((f) => f.relativeLabel == 'Music / Synthwave'),
        isTrue,
      );
    });
  });

  group('LocalLibraryController filesystem & queue actions', () {
    test(
        'scans real temp folder, edits/resets tags, sets custom cover, hides/restores, and deletes',
        () async {
      final tempRoot =
          await Directory.systemTemp.createTemp('skift_local_test_');
      final vaultDir =
          await Directory.systemTemp.createTemp('skift_vault_test_');
      addTearDown(() async {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
        if (vaultDir.existsSync()) vaultDir.deleteSync(recursive: true);
      });

      final flacFile =
          File('${tempRoot.path}${Platform.pathSeparator}01 - Nightcall.flac');
      await flacFile.writeAsBytes(_buildSyntheticFlac());
      final customCover =
          File('${tempRoot.path}${Platform.pathSeparator}custom_art.png');
      await customCover.writeAsBytes(_buildMinimalPngBytes());

      final vault = PrivateCoverVault(
        vaultRootOverride: () async => vaultDir,
        isOfflineMode: () => true,
      );
      final ctrl = LocalLibraryController(
        coverVault: vault,
        readAutoCacheCovers: () => false,
      );
      addTearDown(ctrl.dispose);

      await ctrl.addFolderPath(tempRoot.path);
      expect(ctrl.state.tracks.length, 1);
      final scanned = ctrl.state.tracks.first;
      expect(scanned.title, 'Nightcall');
      expect(scanned.artist, 'Kavinsky');
      expect(scanned.album, 'OutRun');
      expect(scanned.durationSec, 185);
      final meta = ctrl.state.metaFor(scanned);
      expect(meta.isHighRes, isTrue);
      expect(meta.sampleRateHz, 96000);
      expect(meta.bitDepth, 24);
      expect(meta.sizeBytes, greaterThan(0));

      // Edit metadata and confirm it persists across rescan
      await ctrl.updateTrackMetadata(
        scanned.id,
        title: 'Nightcall (Remastered)',
        artist: 'Kavinsky',
        album: 'OutRun Deluxe',
        genre: 'Outrun',
        year: '2014',
      );
      expect(ctrl.state.tracks.first.title, 'Nightcall (Remastered)');
      expect(
        ctrl.state.metaFor(ctrl.state.tracks.first).hasCustomMetadata,
        isTrue,
      );

      await ctrl.rescanAllFolders();
      expect(ctrl.state.tracks.first.title, 'Nightcall (Remastered)');
      expect(ctrl.state.tracks.first.album, 'OutRun Deluxe');

      // Reset metadata back to original FLAC Vorbis comments
      await ctrl.resetTrackMetadata(scanned.id);
      expect(ctrl.state.tracks.first.title, 'Nightcall');
      expect(ctrl.state.tracks.first.album, 'OutRun');

      // Assign custom local cover image into Private Cover Vault
      final coverSaved = await ctrl.setCustomCoverFromPath(
        scanned.id,
        customCover.path,
      );
      expect(coverSaved, isTrue);
      expect(ctrl.state.tracks.first.localCoverPath, isNotEmpty);
      expect(ctrl.state.metaFor(ctrl.state.tracks.first).coverSource, 'custom');

      // Hide non-destructively (file stays on disk) & restore
      await ctrl.hideTrackFromLibrary(ctrl.state.tracks.first);
      expect(ctrl.state.tracks, isEmpty);
      expect(await flacFile.exists(), isTrue);

      await ctrl.restoreAllHiddenTracks();
      expect(ctrl.state.tracks.length, 1);

      // Permanent file deletion removes both disk file and track entry
      final del = await ctrl.deleteTrackFileFromDevice(ctrl.state.tracks.first);
      expect(del.deleted, isTrue);
      expect(await flacFile.exists(), isFalse);
      expect(ctrl.state.tracks, isEmpty);
    });

    test(
        'SkiftAudioController.playNext and addAllToQueue manage queue accurately',
        () async {
      final audio = _FakeAudioController();
      addTearDown(audio.dispose);

      const a = MediaTrack(
        id: 't1',
        title: 'Track 1',
        artist: 'A',
        provider: TrackProvider.local,
        localFilePath: '/a.mp3',
      );
      const b = MediaTrack(
        id: 't2',
        title: 'Track 2',
        artist: 'B',
        provider: TrackProvider.local,
        localFilePath: '/b.mp3',
      );
      const c = MediaTrack(
        id: 't3',
        title: 'Track 3',
        artist: 'C',
        provider: TrackProvider.local,
        localFilePath: '/c.mp3',
      );
      const d = MediaTrack(
        id: 't4',
        title: 'Track 4',
        artist: 'D',
        provider: TrackProvider.local,
        localFilePath: '/d.mp3',
      );

      await audio.playTrack(a, queue: [a, b]);
      audio.playNext(c);
      expect(audio.state.queue.map((t) => t.id), ['t1', 't3', 't2']);

      final added = audio.addAllToQueue([a, c, d]);
      expect(added, 1);
      expect(audio.state.queue.map((t) => t.id), ['t1', 't3', 't2', 't4']);
    });
  });

  group('ExploreScreen upgraded Device Files UI/UX widget tests', () {
    const trackFlac = MediaTrack(
      id: 'local_ui_flac',
      title: 'Midnight City',
      artist: 'M83',
      album: 'Hurry Up, We Are Dreaming',
      durationSec: 243,
      provider: TrackProvider.local,
      localFilePath: '/Music/Electronic/M83 - Midnight City.flac',
      isLosslessAvailable: true,
      accentSeed: 11,
    );
    const trackMp3 = MediaTrack(
      id: 'local_ui_mp3',
      title: 'Sunset Drive',
      artist: 'FM-84',
      album: 'Atlas',
      durationSec: 210,
      provider: TrackProvider.local,
      localFilePath: '/Music/Synth/FM-84 - Sunset Drive.mp3',
      accentSeed: 22,
    );

    final seededMeta = <String, LocalTrackMeta>{
      'local_ui_flac': const LocalTrackMeta(
        trackId: 'local_ui_flac',
        filePath: '/Music/Electronic/M83 - Midnight City.flac',
        parentFolder: '/Music/Electronic',
        rootFolder: '/Music',
        format: 'FLAC',
        sizeBytes: 38 * 1024 * 1024,
        modifiedEpochMs: 1715000000000,
        sampleRateHz: 96000,
        bitDepth: 24,
        channels: 2,
        genre: 'Electronic',
        year: '2011',
        trackNumber: 2,
      ),
      'local_ui_mp3': const LocalTrackMeta(
        trackId: 'local_ui_mp3',
        filePath: '/Music/Synth/FM-84 - Sunset Drive.mp3',
        parentFolder: '/Music/Synth',
        rootFolder: '/Music',
        format: 'MP3',
        sizeBytes: 7 * 1024 * 1024,
        modifiedEpochMs: 1718000000000,
        genre: 'Synthwave',
        year: '2016',
      ),
    };

    Future<void> pumpDeviceLibrary(
      WidgetTester tester, {
      required _SeededLocalLibraryController libCtrl,
      required _FakeAudioController audioCtrl,
      ThemeMode themeMode = ThemeMode.dark,
      Size physicalSize = const Size(1080, 2400),
      double dpr = 3.0,
    }) async {
      tester.view.physicalSize = physicalSize;
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localLibraryProvider.overrideWith((_) => libCtrl),
            audioControllerProvider.overrideWith((_) => audioCtrl),
            libraryTabProvider.overrideWith((_) => LibraryTab.device),
          ],
          child: MaterialApp(
            theme: SkiftTheme.light(),
            darkTheme: SkiftTheme.dark(),
            themeMode: themeMode,
            home: const Scaffold(body: ExploreScreen()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final deviceRow = find.byKey(const Key('library_tab_device'));
      if (deviceRow.evaluate().isNotEmpty) {
        await tester.tap(deviceRow);
        await tester.pumpAndSettle();
      }
    }

    testWidgets('Play and Shuffle follow the songs shown in Device Files',
        (tester) async {
      final audio = _FakeAudioController();
      await pumpDeviceLibrary(
        tester,
        libCtrl: _SeededLocalLibraryController(
          LocalLibraryState(
            folderPaths: const ['/Music'],
            tracks: const [trackFlac, trackMp3],
            trackMetaById: seededMeta,
            initialized: true,
          ),
        ),
        audioCtrl: audio,
      );
      final input = find.byKey(const Key('local_filter_search_field'));
      final play = find.byKey(const Key('library_section_play_all_btn'));
      final shuffle = find.byKey(const Key('library_section_shuffle_btn'));
      await tester.enterText(input, 'sunset');
      await tester.pumpAndSettle();
      expect(find.text('1 of 2 songs'), findsOneWidget);
      for (final button in [play, shuffle]) {
        await tester.tap(button);
        await tester.pump();
        expect(audio.playedTracks.last.id, trackMp3.id);
        expect(audio.state.queue.map((t) => t.id), [trackMp3.id]);
      }
      await tester.enterText(input, 'absent');
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(play).onPressed, isNull);
      expect(tester.widget<TextButton>(shuffle).onPressed, isNull);
    });

    testWidgets(
      'renders Vault Overview, format filters, browse modes (Albums/Artists/Folders), grid view, and multi-select without overflow on 360px screen',
      (tester) async {
        final libCtrl = _SeededLocalLibraryController(
          LocalLibraryState(
            folderPaths: const ['/Music'],
            tracks: const [trackFlac, trackMp3],
            trackMetaById: seededMeta,
            initialized: true,
          ),
        );
        final audioCtrl = _FakeAudioController();

        await pumpDeviceLibrary(
          tester,
          libCtrl: libCtrl,
          audioCtrl: audioCtrl,
          physicalSize: const Size(1080, 2400), // 360dp wide at 3.0 DPR
          dpr: 3.0,
        );

        // Vault button sits right next to Hi-Res Tools in header (no refresh button or inline tools card)
        expect(find.byKey(const Key('local_vault_button')), findsOneWidget);
        expect(
          find.byKey(const Key('classic_lib_device_tools_header_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('local_rescan_icon_button')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('classic_lib_device_tools_row')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('local_vault_overview_card')),
          findsNothing,
        );
        expect(find.byKey(const Key('local_browse_mode_bar')), findsOneWidget);
        // Verify all 4 browse mode tabs render custom SVG icons
        for (final mode in LocalBrowseMode.values) {
          expect(
            find.descendant(
              of: find.byKey(Key('local_mode_icon_${mode.name}')),
              matching: find.byType(SvgPicture),
            ),
            findsOneWidget,
          );
        }
        // Verify the search icon is vertically centered inside the search field
        final searchBoxRect = tester.getRect(
          find.byKey(const Key('local_search_bar_container')),
        );
        final searchIconRect = tester.getRect(
          find.byKey(const Key('local_search_bar_icon')),
        );
        expect(
          (searchIconRect.center.dy - searchBoxRect.center.dy).abs(),
          lessThanOrEqualTo(1.0),
        );
        expect(find.text('Midnight City'), findsOneWidget);
        expect(find.text('Sunset Drive'), findsOneWidget);

        // Tap Audio Vault button -> opens sheet with format spectrum & FLAC filter pill
        await tester.tap(find.byKey(const Key('local_vault_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('local_vault_manager_sheet')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('local_vault_overview_card')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('local_format_pill_FLAC')), findsOneWidget);
        expect(find.byKey(const Key('local_format_pill_MP3')), findsOneWidget);

        // Tap FLAC format pill -> filters list to FLAC track only and closes sheet
        await tester.tap(find.byKey(const Key('local_format_pill_FLAC')));
        await tester.pumpAndSettle();
        expect(find.text('Midnight City'), findsOneWidget);
        expect(find.text('Sunset Drive'), findsNothing);
        expect(
          find.byKey(const Key('local_clear_format_chip')),
          findsOneWidget,
        );

        // Tap removable FLAC × chip to clear format filter
        await tester.tap(find.byKey(const Key('local_clear_format_chip')));
        await tester.pumpAndSettle();
        expect(find.text('Sunset Drive'), findsOneWidget);

        // Toggle Grid layout
        await tester.tap(find.byKey(const Key('local_layout_toggle_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('local_track_grid_card_local_ui_flac')),
          findsOneWidget,
        );

        // Toggle back to List layout & test Multi-Select batch queue
        await tester.tap(find.byKey(const Key('local_layout_toggle_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('local_multiselect_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('local_selection_action_bar')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('local_select_all_button')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('local_batch_queue')));
        await tester.pumpAndSettle();
        expect(audioCtrl.state.queue.length, 2);

        // Switch browse modes: Albums -> Artists -> Folders -> open Folder detail
        await tester.tap(find.byKey(const Key('local_mode_albums')));
        await tester.pumpAndSettle();
        expect(find.text('Hurry Up, We Are Dreaming'), findsOneWidget);
        expect(find.text('Atlas'), findsOneWidget);

        await tester.tap(find.byKey(const Key('local_mode_artists')));
        await tester.pumpAndSettle();
        expect(find.text('M83'), findsOneWidget);
        expect(find.text('FM-84'), findsOneWidget);

        await tester.tap(find.byKey(const Key('local_mode_folders')));
        await tester.pumpAndSettle();
        final electronicFolder = find.byKey(
          const Key('local_folder_card_Electronic_0'),
        );
        expect(electronicFolder, findsOneWidget);
        expect(
          find.byKey(const Key('local_folder_card_Synth_1')),
          findsOneWidget,
        );

        // Open Electronic folder detail page
        await tester.tap(electronicFolder);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('local_collection_detail_folder')),
          findsOneWidget,
        );
        expect(find.text('Midnight City'), findsOneWidget);
        await tester.tap(find.byKey(const Key('local_collection_play_all')));
        await tester.pump();
        expect(audioCtrl.playedTracks.last.id, 'local_ui_flac');
      },
    );

    testWidgets(
      'opens LocalTrackActionSheet, edits tags live, inspects file details, and opens Vault Manager in light theme',
      (tester) async {
        final libCtrl = _SeededLocalLibraryController(
          LocalLibraryState(
            folderPaths: const ['/Music'],
            tracks: const [trackFlac, trackMp3],
            trackMetaById: seededMeta,
            initialized: true,
          ),
        );
        final audioCtrl = _FakeAudioController();

        await pumpDeviceLibrary(
          tester,
          libCtrl: libCtrl,
          audioCtrl: audioCtrl,
          themeMode: ThemeMode.light,
        );

        // Open 3-dot LocalTrackActionSheet on FLAC track
        await tester.tap(
          find.byKey(const Key('library_track_more_local_ui_flac')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('local_track_action_sheet_local_ui_flac')),
          findsOneWidget,
        );
        expect(
          find.text('FLAC · 24-bit/96kHz · 38.0 MB · 4:03'),
          findsOneWidget,
        );

        // Open Tag Editor and edit title live
        await tester.tap(find.byKey(const Key('local_sheet_edit_tags')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('local_tag_editor_sheet')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('local_tag_title_field')),
          'Midnight City (Live)',
        );
        await tester.tap(find.byKey(const Key('local_tag_save_button')));
        await tester.pumpAndSettle();
        expect(find.text('Midnight City (Live)'), findsOneWidget);

        // Open File Inspector sheet
        await tester.tap(
          find.byKey(const Key('library_track_more_local_ui_flac')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('local_sheet_file_details')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('local_file_details_sheet')),
          findsOneWidget,
        );
        expect(find.text('Hi-Res Studio Lossless'), findsOneWidget);
        expect(
          find.text('/Music/Electronic/M83 - Midnight City.flac'),
          findsOneWidget,
        );
        Navigator.of(
          tester.element(find.byKey(const Key('local_file_details_sheet'))),
        ).pop();
        await tester.pumpAndSettle();

        // Open Audio Vault sheet via header Vault button
        await tester.tap(find.byKey(const Key('local_vault_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('local_vault_manager_sheet')),
          findsOneWidget,
        );
        expect(find.text('Audio Crate'), findsOneWidget);
      },
    );
  });
}
