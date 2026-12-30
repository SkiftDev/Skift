import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/artwork_url_resolver.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/car_dap_player_view.dart';
import 'package:skift_app/features/player/widgets/card_stack_player_view.dart';
import 'package:skift_app/features/player/widgets/horizon_noir_player_view.dart';
import 'package:skift_app/features/player/widgets/immersive_glass_player_view.dart';
import 'package:skift_app/features/player/widgets/luma_aura_player_view.dart';
import 'package:skift_app/features/player/widgets/vinyl_deck_player_view.dart';
import 'package:skift_app/features/search/widgets/ytm_artist_channel_sheet.dart';
import 'package:skift_app/features/visualizer/ncs_visualizer_state.dart';
import 'package:skift_app/shared/widgets/skift_floating_more_modal.dart';
import 'package:skift_app/shared/widgets/track_artwork.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAudioController extends SkiftAudioController {
  _FakeAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
    PlaybackState? initialState,
  }) {
    if (initialState != null) {
      state = initialState;
      _posNotifier.value = initialState.position;
    }
  }

  final ValueNotifier<Duration> _posNotifier =
      ValueNotifier<Duration>(Duration.zero);
  final List<MediaTrack> playedTracks = <MediaTrack>[];
  List<MediaTrack> get queued => state.queue;
  @override
  int addAllToQueue(List<MediaTrack> tracks) {
    state = state.copyWith(queue: [...state.queue, ...tracks]);
    return tracks.length;
  }
  int togglePlayPauseCalls = 0;

  @override
  ValueListenable<Duration> get positionListenable => _posNotifier;

  @override
  Future<void> playTrack(
    MediaTrack track, {
    List<MediaTrack>? queue,
    bool isManualPlay = false,
  }) async {
    playedTracks.add(track);
    state = state.copyWith(
      currentTrack: track,
      queue: queue ?? [track],
      isPlaying: true,
    );
  }

  @override
  Future<void> togglePlayPause() async {
    togglePlayPauseCalls++;
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  @override
  Future<void> applySoundLabFx(AudioFxState fx) async {}

  @override
  void dispose() {
    _posNotifier.dispose();
    super.dispose();
  }
}

class _FakeYtmClient extends DirectYtMusicClient {
  String? lastResolvedQuery;
  String? lastFetchedBrowseId;
  int resolveCalls = 0;
  int fetchChannelCalls = 0;

  static const YtmArtistChannelData adieChannel = YtmArtistChannelData(
    browseId: 'UC_ADIE_TEST',
    name: 'Adie',
    subscribersText: '1.8M',
    description: 'Filipino singer-songwriter behind Paraluman and Mahika.',
    topSongs: [
      MediaTrack(
        id: 'ytm_paraluman',
        title: 'Paraluman',
        artist: 'Adie',
        album: 'Saliw Padamdam',
        artistBrowseId: 'UC_ADIE_TEST',
        provider: TrackProvider.ytmusic,
        videoId: 'vid_par_01',
        durationSec: 234,
      ),
      MediaTrack(
        id: 'ytm_mahika',
        title: 'Mahika',
        artist: 'Adie, Janine Berdin',
        album: 'Mahika',
        artistBrowseId: 'UC_ADIE_TEST',
        provider: TrackProvider.ytmusic,
        videoId: 'vid_mah_02',
        durationSec: 201,
      ),
    ],
    shelves: [
      YtmArtistShelf(
        title: 'Albums',
        kind: YtmArtistShelfKind.albums,
        albums: [
          YtmAlbumResult(
            browseId: 'MPRE_SAL',
            title: 'Saliw Padamdam',
            artist: 'Adie',
            year: '2026',
            typeLabel: 'Album',
          ),
        ],
      ),
      YtmArtistShelf(
        title: 'Fans might also like',
        kind: YtmArtistShelfKind.artists,
        artists: [
          YtmArtistResult(
            browseId: 'UC_ARTHUR',
            name: 'Arthur Nery',
            subtitle: '2.1M subscribers',
          ),
        ],
      ),
    ],
  );

  @override
  Future<YtmArtistResult?> resolveArtistByName(String artistName) async {
    resolveCalls++;
    lastResolvedQuery = artistName;
    final cached = peekCachedArtistByName(artistName);
    if (cached != null) return cached;
    return YtmArtistResult(
      browseId: 'UC_${artistName.toUpperCase()}',
      name: artistName,
      subtitle: '1.8M subscribers',
      artworkUrl: 'https://lh3.googleusercontent.com/${artistName.hashCode}=w544-h544-l90-rj',
    );
  }

  @override
  Future<YtmArtistChannelData?> fetchArtistChannel(
    String browseId, {
    String fallbackName = '',
    String fallbackArtwork = '',
  }) async {
    final existing = peekCachedArtistChannel(browseId: browseId);
    if (existing != null) return existing;
    fetchChannelCalls++;
    lastFetchedBrowseId = browseId;
    return adieChannel;
  }

  @override
  Future<YtmArtistChannelData?> prefetchArtistChannel({
    String browseId = '',
    required String artistName,
    String fallbackArtwork = '',
    void Function(String artworkUrl)? onArtworkResolved,
  }) async {
    final resolved = await resolveArtistByName(artistName);
    if (resolved != null && resolved.artworkUrl.isNotEmpty) {
      onArtworkResolved?.call(resolved.artworkUrl);
    }
    final cached = peekCachedArtistChannel(
      browseId: browseId,
      artistName: artistName,
    );
    if (cached != null) {
      if (cached.artworkUrl.isNotEmpty) {
        onArtworkResolved?.call(cached.artworkUrl);
      }
      return cached;
    }
    fetchChannelCalls++;
    lastResolvedQuery = artistName;
    lastFetchedBrowseId = browseId.isNotEmpty ? browseId : 'UC_ADIE_TEST';
    if (adieChannel.artworkUrl.isNotEmpty) {
      onArtworkResolved?.call(adieChannel.artworkUrl);
    }
    return adieChannel;
  }
}

class _PagesClient extends DirectYtMusicClient {
  static const track = MediaTrack(
    provider: TrackProvider.ytmusic, artist: 'Artist', title: 'Preview',
    id: 'preview', videoId: 'preview',
  );
  final tokens = <String>[];
  @override
  Future<ArtistSongsPage> fetchArtistSongsPage(
    String browseId, {
    String params = '',
    String continuation = '',
    String fallbackArtist = '',
    String fallbackArtwork = '',
  }) async {
    tokens.add(continuation);
    return (
      tracks: [
        track,
        MediaTrack(
          provider: TrackProvider.ytmusic,
          artist: 'Artist',
          id: 'page$continuation',
          title: continuation.isEmpty ? 'Page one' : 'Page two',
        ),
      ],
      continuations: <String>['second'],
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

  Future<(_PagesClient, _FakeAudioController)> pumpProfile(WidgetTester tester) async {
    late _FakeAudioController audio;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = _PagesClient();
    client.seedArtistChannelForTest(
      const YtmArtistChannelData(
        browseId: 'UC_artist',
        name: 'Artist',
        topSongs: [_PagesClient.track],
        songsBrowseId: 'VL_songs',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          directYtMusicClientProvider.overrideWithValue(client),
          audioControllerProvider.overrideWith(
            (ref) => audio = _FakeAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: client,
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(),
            ),
          ),
        ],
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const YtmArtistChannelSheet(browseId: 'UC_artist', artistName: 'Artist'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(client.tokens, isEmpty);
    return (client, audio);
  }

  testWidgets('Phase 8 Play All appends pages without restarting', (tester) async {
    final (client, audio) = await pumpProfile(tester);
    await tester.tap(find.byKey(const Key('artist_channel_play_all')));
    await tester.pump();
    await tester.pump();
    expect(audio.playedTracks, [_PagesClient.track]);
    expect(audio.queued.map((t) => t.title), ['Preview', 'Page one', 'Page two']);
    expect(client.tokens, ['', 'second']);
  });

  testWidgets('Phase 8 profile preview expands on demand and search follows pages',
      (tester) async {
    final (client, _) = await pumpProfile(tester);
    final show = find.byKey(const Key('artist_channel_show_all_songs'));
    await tester.ensureVisible(show);
    await tester.tap(show);
    await tester.pump();
    await tester.pump();
    expect(client.tokens, ['']);
    await tester.tap(find.byKey(const Key('artist_channel_search')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final search = find.byKey(const Key('artist_catalog_search_sheet'));
    Finder inside(String title) => find.descendant(of: search, matching: find.text(title));
    expect(inside('Preview'), findsOneWidget);
    expect(inside('Page one'), findsOneWidget);
    await tester.tap(inside('Load more songs'));
    await tester.pump();
    await tester.pump();
    expect(inside('Page two'), findsOneWidget);
    expect(inside('Load more songs'), findsNothing);
    expect(client.tokens, ['', 'second']);
  });

  test('Phase 8 artist pages are lazy, shared and bounded', () async {
    final dio = Dio();
    final requests = <String>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final body = jsonDecode(options.data as String) as Map;
          final token = body['continuation'] as String? ?? '';
          requests.add(token);
          final payload = {
            if (token.isEmpty) 'continuationCommand': {'token': 'second'},
            'musicResponsiveListItemRenderer': {
              'playlistItemData': {
                'videoId': token.isEmpty ? 'first000001' : 'second00002',
              },
              'flexColumns': [
                for (final text in ['Title', 'Artist'])
                  {
                    'musicResponsiveListItemFlexColumnRenderer': {
                      'text': {
                        'runs': [
                          {'text': text},
                        ],
                      },
                    },
                  },
              ],
            },
          };
          handler.resolve(
            Response<String>(
              requestOptions: options, statusCode: 200, data: jsonEncode(payload),
            ),
          );
        },
      ),
    );
    final client = DirectYtMusicClient(
      dio: dio, loadPersistedVisitorData: () async => 'visitor-data-test-123456',
    );
    const channel = YtmArtistChannelData(
      name: 'Artist', browseId: 'UC_artist', songsBrowseId: 'VL_songs',
    );
    client.seedArtistChannelForTest(channel);
    expect(await client.prefetchArtistChannel(artistName: 'Artist'), same(channel));
    await Future<void>.delayed(Duration.zero);
    expect(requests, isEmpty);
    final first = client.fetchArtistSongsPage('VL_songs');
    expect(client.fetchArtistSongsPage('VL_songs'), same(first));
    final page = await first;
    expect(requests, ['']);
    expect(page.tracks.single.videoId, 'first000001');
    expect(page.continuations, ['second']);
    final next = client.fetchArtistSongsPage('VL_songs', continuation: 'second');
    expect(client.fetchArtistSongsPage('VL_songs', continuation: 'second'), same(next));
    expect((await next).tracks.single.videoId, 'second00002');
    await client.fetchArtistSongsPage('VL_songs');
    expect(requests, ['', 'second']);
    for (var i = 0; i < 32; i++) {
      client.seedArtistChannelForTest(
        YtmArtistChannelData(name: 'Name $i', browseId: 'UC_$i'),
      );
    }
    expect(client.peekCachedArtistChannel(browseId: 'UC_artist'), isNull);
    expect(client.peekCachedArtistChannel(browseId: 'UC_31'), isNotNull);
  });

  test('splitArtistCredits splits collaborators while preserving ", The"', () {
    expect(splitArtistCredits('Adie'), ['Adie']);
    expect(
      splitArtistCredits('Adie, Janine Berdin'),
      ['Adie', 'Janine Berdin'],
    );
    expect(
      splitArtistCredits('Arthur Nery feat. Adie & Kiyo'),
      ['Arthur Nery', 'Adie', 'Kiyo'],
    );
    expect(
      splitArtistCredits('Tyler, The Creator'),
      ['Tyler, The Creator'],
    );
    expect(splitArtistCredits('Unknown Artist'), isEmpty);
  });

  test('ArtworkUrlResolver prefers compact CDN sizes for small thumbnails', () {
    const raw =
        'https://lh3.googleusercontent.com/cover123=w1200-h1200-l95-rj';
    expect(
      ArtworkUrlResolver.candidatesFor(raw, maxTargetPx: 192).first,
      'https://lh3.googleusercontent.com/cover123=w256-h256-l90-rj',
    );
    expect(
      ArtworkUrlResolver.candidatesFor(raw, maxTargetPx: 384).first,
      'https://lh3.googleusercontent.com/cover123=w544-h544-l90-rj',
    );
    expect(
      ArtworkUrlResolver.candidatesFor(raw).first,
      'https://lh3.googleusercontent.com/cover123=w1200-h1200-l95-rj',
    );
  });

  test('parseResponsiveItem captures artistBrowseId from artist run', () {
    final track = DirectYtMusicClient.parseResponsiveItem(<String, dynamic>{
      'playlistItemData': <String, dynamic>{'videoId': 'dQw4w9WgXcQ'},
      'flexColumns': <dynamic>[
        <String, dynamic>{
          'musicResponsiveListItemFlexColumnRenderer': <String, dynamic>{
            'text': <String, dynamic>{
              'runs': <dynamic>[
                <String, dynamic>{'text': 'Paraluman'},
              ],
            },
          },
        },
        <String, dynamic>{
          'musicResponsiveListItemFlexColumnRenderer': <String, dynamic>{
            'text': <String, dynamic>{
              'runs': <dynamic>[
                <String, dynamic>{
                  'text': 'Adie',
                  'navigationEndpoint': <String, dynamic>{
                    'browseEndpoint': <String, dynamic>{
                      'browseId': 'UC_ADIE_TEST',
                      'browseEndpointContextSupportedConfigs': <String, dynamic>{
                        'browseEndpointContextMusicConfig': <String, dynamic>{
                          'pageType': 'MUSIC_PAGE_TYPE_ARTIST',
                        },
                      },
                    },
                  },
                },
                <String, dynamic>{'text': ' • '},
                <String, dynamic>{'text': '3:54'},
              ],
            },
          },
        },
      ],
    });

    expect(track, isNotNull);
    expect(track!.artist, 'Adie');
    expect(track.artistBrowseId, 'UC_ADIE_TEST');
  });

  testWidgets(
    'Tapping artist in NowPlayingSheet opens reference-inspired Artist View with Play, Shuffle, Star, Recent Album, Top songs & About',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeYtm = _FakeYtmClient();
      const activeTrack = MediaTrack(
        id: 'ytm_paraluman',
        title: 'Paraluman',
        artist: 'Adie',
        album: 'Saliw Padamdam',
        artistBrowseId: 'UC_ADIE_TEST',
        provider: TrackProvider.ytmusic,
        videoId: 'vid_par_01',
        durationSec: 234,
      );

      late _FakeAudioController fakeAudio;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(fakeYtm),
            audioControllerProvider.overrideWith((ref) {
              fakeAudio = _FakeAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: fakeYtm,
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: activeTrack,
                  queue: [activeTrack],
                  queueIndex: 0,
                  isPlaying: true,
                  duration: Duration(seconds: 234),
                ),
              );
              return fakeAudio;
            }),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      final artistTap = find.byKey(const Key('now_playing_track_artist'));
      expect(artistTap, findsOneWidget);

      await tester.tap(artistTap);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      final sheetFinder =
          find.byKey(const Key('ytm_artist_channel_sheet_UC_ADIE_TEST'));
      expect(sheetFinder, findsOneWidget);
      expect(
        find.byKey(const Key('artist_liquid_glass_backdrop')),
        findsOneWidget,
      );
      final sheetRect = tester.getRect(sheetFinder);
      expect(sheetRect.top, 0.0);
      expect(sheetRect.height, 844.0);
      expect(fakeYtm.lastFetchedBrowseId, 'UC_ADIE_TEST');

      // Hero chrome & transport buttons
      final backBtn = find.byKey(const Key('artist_channel_back_button'));
      expect(backBtn, findsOneWidget);
      expect(tester.getTopLeft(backBtn).dy, greaterThanOrEqualTo(18.0));
      expect(find.byKey(const Key('artist_channel_search')), findsOneWidget);
      expect(find.byKey(const Key('artist_channel_queue_next')), findsOneWidget);
      expect(find.byKey(const Key('artist_channel_more')), findsOneWidget);
      expect(find.byKey(const Key('artist_channel_shuffle')), findsOneWidget);
      expect(find.byKey(const Key('artist_channel_play_all')), findsOneWidget);
      expect(find.byKey(const Key('artist_channel_hero_radio')), findsOneWidget);

      // Reference Recent Album showcase card + Top songs + docked mini-player
      expect(find.byKey(const Key('artist_featured_release_card')), findsOneWidget);
      expect(find.text('Saliw Padamdam'), findsWidgets);
      expect(find.text('Recent Album'), findsOneWidget);
      expect(find.text('Top songs'), findsWidgets);
      expect(find.text('Mahika'), findsOneWidget);
      expect(find.byKey(const Key('artist_channel_mini_player')), findsOneWidget);

      // Header utility 1: Search catalog sheet
      await tester.tap(find.byKey(const Key('artist_channel_search')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('artist_catalog_search_sheet')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('artist_catalog_search_input')),
        'Mahika',
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Mahika'), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Header utility 2: Queue artist up next without interrupting playback
      await tester.tap(find.byKey(const Key('artist_channel_queue_next')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        fakeAudio.state.queue.any((t) => t.id == 'ytm_mahika'),
        isTrue,
      );

      // Header utility 3: Artist tools & options floating modal (includes Star artist)
      await tester.tap(find.byKey(const Key('artist_channel_more')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(SkiftFloatingMoreModal), findsOneWidget);
      expect(find.byKey(const Key('artist_actions_sheet')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('artist_actions_sheet')),
          matching: find.byType(SkiftFloatingMoreItem),
        ),
        findsNWidgets(5),
      );
      expect(
        find.descendant(
          of: find.byType(SkiftFloatingMoreItem),
          matching: find.byType(SvgPicture),
        ),
        findsNWidgets(5),
      );
      expect(find.text('Star artist'), findsOneWidget);
      expect(find.text('Add top tracks to queue'), findsOneWidget);
      expect(find.text('Download top 5 songs'), findsOneWidget);
      await tester.tap(find.text('Star artist'));
      await tester.pumpAndSettle();

      // Hero Artist Radio transport button starts mix/playback cleanly
      await tester.tap(find.byKey(const Key('artist_channel_hero_radio')));
      await tester.pump(const Duration(milliseconds: 100));

      // Shuffle triggers playback
      await tester.tap(find.byKey(const Key('artist_channel_shuffle')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(fakeAudio.playedTracks, isNotEmpty);

      // Scrolling down past the hero remains glitch- and exception-free
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -320));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull);

      // Back button returns cleanly to NowPlayingSheet
      await tester.tap(find.byKey(const Key('artist_channel_back_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.byKey(const Key('ytm_artist_channel_sheet_UC_ADIE_TEST')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Multi-artist track opens Artist Picker sheet and launches chosen artist',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeYtm = _FakeYtmClient();
      const collabTrack = MediaTrack(
        id: 'ytm_mahika',
        title: 'Mahika',
        artist: 'Adie, Janine Berdin',
        provider: TrackProvider.ytmusic,
        videoId: 'vid_mah_02',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(fakeYtm),
            audioControllerProvider.overrideWith((ref) {
              return _FakeAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: fakeYtm,
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: collabTrack,
                  queue: [collabTrack],
                  queueIndex: 0,
                  isPlaying: true,
                ),
              );
            }),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      await tester.tap(find.byKey(const Key('now_playing_track_artist')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        find.byKey(const Key('artist_credits_picker_sheet')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('artist_picker_avatar_0')), findsOneWidget);
      expect(find.byKey(const Key('artist_picker_avatar_1')), findsOneWidget);
      expect(find.text('Janine Berdin'), findsOneWidget);

      await tester.tap(find.text('Janine Berdin'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 5));
      }

      expect(fakeYtm.lastResolvedQuery, 'Janine Berdin');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'All specialized player appearance views fire onOpenArtist when artist is tapped',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeYtm = _FakeYtmClient();
      const track = MediaTrack(
        id: 't1',
        title: 'Paraluman',
        artist: 'Adie',
        album: 'Saliw Padamdam',
        provider: TrackProvider.ytmusic,
        videoId: 'vid_par_01',
      );

      for (final appearance in [
        MusicPlayerAppearance.cardStack,
        MusicPlayerAppearance.lumaAura,
        MusicPlayerAppearance.horizonNoir,
        MusicPlayerAppearance.immersiveGlass,
        MusicPlayerAppearance.vinylDeck,
      ]) {
        var artistTapped = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              directYtMusicClientProvider.overrideWithValue(fakeYtm),
              audioControllerProvider.overrideWith((ref) {
                return _FakeAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: fakeYtm,
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: track,
                    queue: [track],
                    queueIndex: 0,
                    isPlaying: false,
                  ),
                );
              }),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    final ctrl = _FakeAudioController(
                      readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                      readFx: () => AudioFxState(),
                      ytMusicClient: fakeYtm,
                      soundCloudClient: DirectSoundCloudClient(),
                    );
                    const pb = PlaybackState(currentTrack: track, queue: [track]);
                    switch (appearance) {
                      case MusicPlayerAppearance.cardStack:
                        return CardStackPlayerView(
                          track: track,
                          playback: pb,
                          controller: ctrl,
                          fx: AudioFxState(),
                          atmosphere: CoverAtmosphere.defaultObsidian,
                          adaptiveColorEnabled: true,
                          isFav: false,
                          isVideoStageActive: false,
                          showDoubleTapHeart: false,
                          onDismiss: () {},
                          onToggleFavorite: ({bool showBurst = false}) {},
                          onOpenAppearancePicker: () {},
                          onOpenMore: () {},
                          onOpenLyrics: () {},
                          onOpenFx: () {},
                          onOpenQueue: () {},
                          onOpenArtist: () => artistTapped++,
                        );
                      case MusicPlayerAppearance.lumaAura:
                        return LumaAuraPlayerView(
                          track: track,
                          playback: pb,
                          controller: ctrl,
                          fx: AudioFxState(),
                          atmosphere: CoverAtmosphere.defaultObsidian,
                          adaptiveColorEnabled: true,
                          isFav: false,
                          isVideoStageActive: false,
                          ncsVisualizer: const NcsVisualizerSettings(),
                          showDoubleTapHeart: false,
                          onDismiss: () {},
                          onToggleFavorite: ({bool showBurst = false}) {},
                          onOpenAppearancePicker: () {},
                          onOpenMore: () {},
                          onOpenLyrics: () {},
                          onOpenFx: () {},
                          onOpenQueue: () {},
                          onOpenVisualizerSettings: () {},
                          onOpenArtist: () => artistTapped++,
                        );
                      case MusicPlayerAppearance.horizonNoir:
                        return HorizonNoirPlayerView(
                          track: track,
                          playback: pb,
                          controller: ctrl,
                          fx: AudioFxState(),
                          atmosphere: CoverAtmosphere.defaultObsidian,
                          adaptiveColorEnabled: true,
                          isFav: false,
                          isVideoStageActive: false,
                          showDoubleTapHeart: false,
                          onDismiss: () {},
                          onToggleFavorite: ({bool showBurst = false}) {},
                          onOpenAppearancePicker: () {},
                          onOpenMore: () {},
                          onOpenLyrics: () {},
                          onOpenFx: () {},
                          onOpenQueue: () {},
                          onOpenArtist: () => artistTapped++,
                        );
                      case MusicPlayerAppearance.immersiveGlass:
                        return ImmersiveGlassPlayerView(
                          track: track,
                          playback: pb,
                          controller: ctrl,
                          fx: AudioFxState(),
                          atmosphere: CoverAtmosphere.defaultObsidian,
                          accent: Colors.purpleAccent,
                          isFav: false,
                          isVideoStageActive: false,
                          videoModeEnabled: false,
                          canPlayVideo: false,
                          ncsVisualizer: const NcsVisualizerSettings(),
                          showDoubleTapHeart: false,
                          onDismiss: () {},
                          onToggleFavorite: ({bool showBurst = false}) {},
                          onOpenAppearancePicker: () {},
                          onOpenMore: () {},
                          onOpenLyrics: () {},
                          onOpenFx: () {},
                          onOpenQueue: () {},
                          onOpenVisualizerSettings: () {},
                          onSelectSong: () {},
                          onSelectVideo: () {},
                          onOpenArtist: () => artistTapped++,
                        );
                      case MusicPlayerAppearance.vinylDeck:
                      case MusicPlayerAppearance.classic:
                      case MusicPlayerAppearance.aurelia:
                        return VinylDeckPlayerView(
                          track: track,
                          playback: pb,
                          controller: ctrl,
                          fx: AudioFxState(),
                          atmosphere: CoverAtmosphere.defaultObsidian,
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
                          onOpenArtist: () => artistTapped++,
                        );
                    }
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));

        await tester.tap(find.byKey(const Key('now_playing_track_artist')).first);
        await tester.pump();
        expect(
          artistTapped,
          1,
          reason: '${appearance.name} artist tap should trigger onOpenArtist',
        );
      }

      // Also verify CarDapPlayerView on wide car/DAP viewport
      await tester.binding.setSurfaceSize(const Size(844, 390));
      var carTapped = 0;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: CarDapPlayerView(
                track: track,
                playback: const PlaybackState(currentTrack: track),
                controller: _FakeAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => AudioFxState(),
                  ytMusicClient: fakeYtm,
                  soundCloudClient: DirectSoundCloudClient(),
                ),
                isFav: false,
                onToggleFavorite: () {},
                onDismiss: () {},
                onExitCarDapMode: () {},
                onOpenArtist: () => carTapped++,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const Key('now_playing_track_artist')));
      await tester.pump();
      expect(carTapped, 1);
    },
  );

  testWidgets(
    'Prefetched artist profile hydrates synchronously without skeleton on open',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final ytm = DirectYtMusicClient();
      const cachedChannel = YtmArtistChannelData(
        browseId: 'UC_PREFETCHED_01',
        name: 'Axel Johansson',
        subscribersText: '160K',
        description: 'Swedish producer.',
        topSongs: [
          MediaTrack(
            id: 'ytm_river',
            title: 'The River',
            artist: 'Axel Johansson',
            provider: TrackProvider.ytmusic,
            videoId: 'vid_river',
          ),
        ],
      );

      final fakeClient = _CachingYtmClient(cachedChannel);
      await fakeClient.prefetchArtistChannel(artistName: 'Axel Johansson');
      expect(fakeClient.networkFetches, 1);
      expect(
        fakeClient.peekCachedArtistChannel(artistName: 'Axel Johansson'),
        isNotNull,
      );
      expect(ytm.peekCachedArtistChannel(artistName: 'Axel Johansson'), isNull);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            directYtMusicClientProvider.overrideWithValue(fakeClient),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const YtmArtistChannelSheet(
              browseId: '',
              artistName: 'Axel Johansson',
            ),
          ),
        ),
      );
      // Pump a single frame — content must already be rendered with 0 extra fetches.
      await tester.pump();
      expect(find.text('Axel Johansson'), findsWidgets);
      expect(find.text('The River'), findsOneWidget);
      expect(fakeClient.networkFetches, 1);
    },
  );

  testWidgets(
    'Silently prewarms multi-artist photos before picker is opened',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() {
        TrackArtwork.prewarmOverrideForTest = null;
        TrackArtwork.clearPrewarmMemoForTest();
        tester.binding.setSurfaceSize(null);
      });

      final warmedUrls = <String>{};
      final warmedPixels = <int>{};
      TrackArtwork.prewarmOverrideForTest = (urls, _, targetPx) async {
        warmedUrls.addAll(urls);
        warmedPixels.add(targetPx);
      };

      final fakeYtm = _FakeYtmClient();
      const collabTrack = MediaTrack(
        id: 'ytm_mahika_prewarm',
        title: 'Mahika',
        artist: 'Adie, Janine Berdin',
        provider: TrackProvider.ytmusic,
        videoId: 'vid_mah_02',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(fakeYtm),
            audioControllerProvider.overrideWith((ref) {
              return _FakeAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: fakeYtm,
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: collabTrack,
                  queue: [collabTrack],
                  queueIndex: 0,
                  isPlaying: false,
                ),
              );
            }),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // Keep portrait work out of the player opening transition.
      expect(fakeYtm.resolveCalls, 0);
      await tester.pump(const Duration(milliseconds: 400));

      // Warm only picker thumbnails while the artist page is closed.
      expect(fakeYtm.resolveCalls, greaterThanOrEqualTo(2));
      expect(
        warmedUrls,
        containsAll(<String>[
          'https://lh3.googleusercontent.com/${'Adie'.hashCode}=w544-h544-l90-rj',
          'https://lh3.googleusercontent.com/${'Janine Berdin'.hashCode}=w544-h544-l90-rj',
        ]),
      );
      expect(warmedPixels, unorderedEquals([192]));
      expect(tester.takeException(), isNull);
    },
  );
}

class _CachingYtmClient extends DirectYtMusicClient {
  _CachingYtmClient(this.channel);

  final YtmArtistChannelData channel;
  int networkFetches = 0;

  @override
  Future<YtmArtistResult?> resolveArtistByName(String artistName) async {
    return YtmArtistResult(
      browseId: channel.browseId,
      name: channel.name,
      subtitle: '${channel.subscribersText} subscribers',
    );
  }

  @override
  Future<YtmArtistChannelData?> fetchArtistChannel(
    String browseId, {
    String fallbackName = '',
    String fallbackArtwork = '',
  }) async {
    networkFetches++;
    return super.fetchArtistChannel(
      browseId,
      fallbackName: fallbackName,
      fallbackArtwork: fallbackArtwork,
    );
  }

  @override
  Future<YtmArtistChannelData?> prefetchArtistChannel({
    String browseId = '',
    required String artistName,
    String fallbackArtwork = '',
    void Function(String artworkUrl)? onArtworkResolved,
  }) async {
    final existing = peekCachedArtistChannel(
      browseId: browseId,
      artistName: artistName,
    );
    if (existing != null) {
      if (existing.artworkUrl.isNotEmpty) {
        onArtworkResolved?.call(existing.artworkUrl);
      }
      return existing;
    }
    networkFetches++;
    seedArtistChannelForTest(channel, artistName: artistName);
    if (channel.artworkUrl.isNotEmpty) {
      onArtworkResolved?.call(channel.artworkUrl);
    }
    return channel;
  }
}
