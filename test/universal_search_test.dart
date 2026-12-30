import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/downloads/music_download_controller.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_lyrics_client.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/widgets/library_collection.dart';
import 'package:skift_app/features/search/song_catalog.dart';
import 'package:skift_app/features/search/song_search.dart';
import 'package:skift_app/features/search/ytm_search_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _device = MediaTrack(
  id: 'file',
  title: 'Night Flight',
  artist: 'Luna',
  album: 'Electric Sky',
  durationSec: 180,
  provider: TrackProvider.local,
  localFilePath: '/music/flight.flac',
  isLosslessAvailable: true,
);
const _download = DownloadedTrackRecord(
  trackId: 'yt',
  videoId: 'vid',
  title: 'Night Flight',
  artist: 'Luna',
  durationSec: 181,
  filePath: '/downloads/night.m4a',
  sizeBytes: 10000,
  downloadedAtEpochMs: 123,
  formatLabel: 'AAC',
);
const _youtube = MediaTrack(
  id: 'yt',
  videoId: 'vid',
  title: 'Night Flight',
  artist: 'Luna',
  durationSec: 181,
  provider: TrackProvider.ytmusic,
);
const _cloud = MediaTrack(
  id: 'sc',
  scId: 100,
  title: 'Night Flight',
  artist: 'Luna',
  durationSec: 182,
  provider: TrackProvider.soundcloud,
);

class _YouTube extends DirectYtMusicClient {
  final requests = <String>[];
  int suggestions = 0;
  final pending = Completer<YtmSearchPage<MediaTrack>>();

  @override
  Future<YtmSearchPage<MediaTrack>> searchPage(
    String query, {
    String filter = 'songs',
    String? continuationToken,
    int limit = 30,
  }) async {
    requests.add(continuationToken ?? query);
    if (query == 'wait') return pending.future;
    if (continuationToken != null) {
      return const YtmSearchPage(
        items: [
          _youtube,
          MediaTrack(
            id: 'next',
            title: 'Another song',
            artist: 'Luna',
            provider: TrackProvider.ytmusic,
          ),
        ],
      );
    }
    return const YtmSearchPage(items: [_youtube], continuationToken: 'next');
  }

  @override
  Future<YtmInstantSuggestions> fetchSearchSuggestions(String input) async {
    suggestions++;
    return const YtmInstantSuggestions.empty();
  }
}

class _Cloud extends DirectSoundCloudClient {
  final requests = <String>[];
  bool fail = false;

  @override
  Future<List<MediaTrack>> searchTracks(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async {
    requests.add(query);
    if (fail) throw StateError('Service unavailable');
    return [_cloud, _cloud.copyWith(title: 'ignored duplicate ID')];
  }
}

class _Audio extends SkiftAudioController {
  _Audio()
      : super(
          readConfig: SkiftAppConfig.initial,
          readFx: AudioFxState.new,
          ytMusicClient: _YouTube(),
          soundCloudClient: _Cloud(),
          autoHydrateLastPlayed: false,
        );

  MediaTrack? selected;
  MediaTrack? explicitStream;
  @override
  Future<void> playStreamVersion(MediaTrack track) async {
    explicitStream = track;
    await playTrack(track);
  }

  bool fail = false;
  @override
  Future<void> playTrack(
    MediaTrack track, {
    List<MediaTrack>? queue,
    bool isManualPlay = true,
  }) async {
    selected = track;
    if (fail) state = state.copyWith(errorMessage: 'Failed to play');
  }
}

void main() {
  late _Cloud sc;
  late _YouTube yt;
  late _Audio audio;
  late ProviderContainer container;
  late SongHit local;
  late SongHit download;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sc = _Cloud();
    yt = _YouTube();
    local = SongHit(_device, SongSource.device);
    download = SongHit(_download.toMediaTrack(), SongSource.downloads);
    container = ProviderContainer(
      overrides: [
        directYtMusicClientProvider.overrideWithValue(yt),
        directSoundCloudClientProvider.overrideWithValue(sc),
        audioControllerProvider.overrideWith((ref) => audio = _Audio()),
        songIndexProvider.overrideWithValue(SongIndex([download, local])),
        directLyricsClientProvider.overrideWithValue(
          DirectLyricsClient(ytMusicClient: yt, enableDiskCache: false),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> open(WidgetTester tester, String query) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: YtmSearchScreen(initialQuery: query),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> filter(WidgetTester tester, String name) async {
    final finder = find.byKey(Key('search_source_$name'));
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('Universal search', () {
    for (final tab in [LibraryTab.ytmusic, LibraryTab.soundcloud]) {
      testWidgets('Library provider search uses only ${tab.name}', (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(body: SourceSearchButton(tab)),
            ),
          ),
        );
        await tester.tap(find.byType(SourceSearchButton));
        await tester.pumpAndSettle();
        final youtube = tab == LibraryTab.ytmusic;
        final source = youtube ? SongSource.youtube : SongSource.soundCloud;
        final filter = find.byKey(Key('search_source_${source.name}'));
        expect(filter.hitTestable(), findsOneWidget);
        await tester.enterText(find.byKey(const Key('ytm_search_input')), 'night');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(yt.requests, youtube ? ['night'] : isEmpty);
        expect(sc.requests, youtube ? isEmpty : ['night']);
      });
    }

    test(
        'album and multiword typos match, distinct edits and CUE tracks stay separate',
        () {
      final index = SongIndex([local, download]);
      expect(index.find('fligth luna', SongSource.device), [local]);
      expect(index.find('electric sky', SongSource.all), [local]);
      expect(index.find('night', SongSource.downloads), [download]);
      final groups = combineSongs(
        [
          [
            download,
            local,
            SongHit(_device.copyWith(durationSec: 182), SongSource.device),
          ],
          [SongHit(_youtube, SongSource.youtube)],
          [SongHit(_cloud.copyWith(durationSec: 240), SongSource.soundCloud)],
          for (final start in [0, 100000])
            [
              SongHit(
                MediaTrack(
                  id: 'cue$start',
                  title: 'Part $start',
                  artist: 'Luna',
                  provider: TrackProvider.local,
                  localFilePath: '/album.flac',
                  cueStartMs: start,
                ),
                SongSource.device,
              ),
            ],
        ],
        hideDuplicates: true,
        preferLossless: true,
      );
      expect(groups, hasLength(4));
      expect(groups.first.primary, local);
      expect(groups.first.versions, hasLength(3));
    });

    testWidgets(
        'merges four copies, plays the chosen one and preserves filters',
        (tester) async {
      await open(tester, 'night');
      await tester.pumpAndSettle();
      expect(yt.requests, ['night']);
      expect(sc.requests, ['night']);
      expect(find.text('Night Flight'), findsOneWidget);
      expect(find.textContaining('Downloads +3'), findsOneWidget);
      await tester.tap(find.byTooltip('Choose version'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('play_soundCloud_sc')));
      await tester.pumpAndSettle();
      expect(audio.selected, same(_cloud));
      expect(audio.explicitStream, same(_cloud));
      await filter(tester, 'device');
      await tester.tap(find.text('Night Flight'));
      await tester.pumpAndSettle();
      expect(audio.selected, same(_device));
      await filter(tester, 'downloads');
      await tester.tap(find.text('Night Flight'));
      expect(audio.selected?.localFilePath, _download.filePath);
      await filter(tester, 'youtube');
      await tester.tap(find.text('Night Flight'));
      expect(audio.explicitStream, same(_youtube));
      await tester.tap(find.text('More from YT Music'));
      await tester.pumpAndSettle();
      expect(find.text('Another song'), findsOneWidget);
      expect(find.text('Night Flight'), findsOneWidget);
      expect(yt.requests, ['night', 'next']);
      expect(sc.requests, ['night']);
    });

    testWidgets(
        'keeps matches during a failure, retries just that provider and offers fallback',
        (tester) async {
      sc.fail = true;
      await open(tester, 'night');
      await tester.pumpAndSettle();
      expect(find.text('Night Flight'), findsOneWidget);
      sc.fail = false;
      await tester.tap(find.byKey(const Key('retry_soundCloud')));
      await tester.pumpAndSettle();
      expect(sc.requests, ['night', 'night']);
      expect(yt.requests, ['night']);
      audio.fail = true;
      await tester.tap(find.text('Night Flight'));
      await tester.pumpAndSettle();
      expect(find.text('Try another'), findsOneWidget);
      await tester.tap(find.text('Try another'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('play_soundCloud_sc')), findsOneWidget);
    });

    testWidgets(
        'shows the fast provider and ignores late results from a superseded query',
        (tester) async {
      await open(tester, 'wait');
      expect(find.text('Night Flight'), findsOneWidget);
      expect(find.textContaining('SoundCloud ·'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('ytm_search_input')),
        'night',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      yt.pending
          .complete(YtmSearchPage(items: [_youtube.copyWith(title: 'Stale')]));
      await tester.pumpAndSettle();
      expect(find.text('Stale'), findsNothing);
      expect(find.textContaining('Downloads +3'), findsOneWidget);
    });

    testWidgets(
        'going offline discards pending results and does not resubmit private queries',
        (tester) async {
      await open(tester, 'wait');
      await container.read(appSettingsProvider.notifier).setOfflineMode(true);
      await tester.pump();
      yt.pending.complete(const YtmSearchPage(items: [_youtube]));
      await tester.enterText(
        find.byKey(const Key('ytm_search_input')),
        'flight',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Downloads +1'), findsOneWidget);
      await container.read(appSettingsProvider.notifier).setOfflineMode(false);
      await tester.pumpAndSettle();
      expect(yt.requests, ['wait']);
      expect(sc.requests, ['wait']);
      expect(yt.suggestions, 0);
    });

    testWidgets(
        'offline searches include downloads, cached lyrics and no network requests',
        (tester) async {
      await container.read(appSettingsProvider.notifier).setOfflineMode(true);
      const doc = LyricsDocument(
        found: true,
        source: 'local',
        syncedLines: [],
        plainLyrics: 'The night turns blue',
      );
      await container.read(directLyricsClientProvider).importTransferredLyrics(
        _device,
        {'docJson': doc.toCacheJson()},
      );
      await open(tester, 'night');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search_source_youtube')), findsNothing);
      expect(find.textContaining('Downloads +1'), findsOneWidget);
      await filter(tester, 'lyrics');
      await tester.enterText(
        find.byKey(const Key('ytm_search_input')),
        'turns blue',
      );
      await tester.pumpAndSettle();
      expect(find.text('Night Flight'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('ytm_search_input')),
        'no match',
      );
      await tester.pumpAndSettle();
      expect(find.text('Night Flight'), findsNothing);
      expect(yt.suggestions, 0);
      expect(yt.requests, isEmpty);
      expect(sc.requests, isEmpty);
    });
  });
}
