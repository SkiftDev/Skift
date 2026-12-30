import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/spotify/multi_provider_playlist_importer.dart';
import 'package:skift_app/core/spotify/spotify_playlist_models.dart';
import 'package:skift_app/core/spotify/spotify_playlist_sync_service.dart';
import 'package:skift_app/core/spotify/spotify_sync_controller.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/widgets/spotify_playlists_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubHttpAdapter implements HttpClientAdapter {
  _StubHttpAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(dynamic data, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    status,
    headers: const {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

ResponseBody _htmlResponse(String html, {int status = 200}) {
  return ResponseBody.fromString(
    html,
    status,
    headers: const {
      Headers.contentTypeHeader: ['text/html; charset=utf-8'],
    },
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'MultiProviderPlaylistImporter detects links across Spotify, Tidal, YouTube Music, Deezer, Apple Music, SoundCloud, and Qobuz',
    () {
      const mixed = '''
        https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M
        https://tidal.com/browse/playlist/1a2b3c4d-5e6f-4789-abcd-1234567890ef
        https://listen.tidal.com/album/251380836
        https://music.youtube.com/playlist?list=PLFgquLnL59alCl_2TQvOiD5Vgm1hCaGSI
        https://www.deezer.com/en/playlist/908622995
        https://music.apple.com/us/playlist/todays-hits/pl.f4d106fed2bd41149aaacabb233eb5eb
        https://soundcloud.com/skift/sets/late-night-tape
        https://open.qobuz.com/playlist/2184992
      ''';

      final links = MultiProviderPlaylistImporter.extractAllLinks(mixed);
      expect(links.length, 8);
      expect(links[0].source, PlaylistImportSource.spotify);
      expect(links[1].source, PlaylistImportSource.tidal);
      expect(links[1].playlistId, '1a2b3c4d-5e6f-4789-abcd-1234567890ef');
      expect(links[1].isAlbum, isFalse);
      expect(links[2].source, PlaylistImportSource.tidal);
      expect(links[2].playlistId, '251380836');
      expect(links[2].isAlbum, isTrue);
      expect(links[3].source, PlaylistImportSource.youtubeMusic);
      expect(links[3].playlistId, 'PLFgquLnL59alCl_2TQvOiD5Vgm1hCaGSI');
      expect(links[4].source, PlaylistImportSource.deezer);
      expect(links[4].playlistId, '908622995');
      expect(links[5].source, PlaylistImportSource.appleMusic);
      expect(links[5].playlistId, 'pl.f4d106fed2bd41149aaacabb233eb5eb');
      expect(links[6].source, PlaylistImportSource.soundcloud);
      expect(links[6].playlistId, 'skift/late-night-tape');
      expect(links[7].source, PlaylistImportSource.qobuz);
      expect(links[7].playlistId, '2184992');
    },
  );

  test(
    'MultiProviderPlaylistImporter imports Tidal playlist via API with pagination and falls back to HTML JSON-LD',
    () async {
      const tidalUuid = '1a2b3c4d-5e6f-4789-abcd-1234567890ef';
      final dio = Dio();
      dio.httpClientAdapter = _StubHttpAdapter((options) {
        final uri = options.uri.toString();
        if (uri.contains('auth.odskyler.workers.dev/token')) {
          return _jsonResponse({
            'access_token': 'tidal_test_catalog_token_1234567890',
            'expires_in': 3600,
          });
        }
        if (uri.endsWith('/v1/playlists/$tidalUuid?countryCode=US')) {
          return _jsonResponse({
            'uuid': tidalUuid,
            'title': 'Tidal Hi-Res Acoustics',
            'description': 'Studio master acoustic cuts',
            'creator': {'name': 'TIDAL Masters'},
            'squareImage': 'aaaa-bbbb-cccc-dddd',
            'numberOfTracks': 2,
          });
        }
        if (uri.contains('/v1/playlists/$tidalUuid/items')) {
          return _jsonResponse({
            'totalNumberOfItems': 2,
            'items': [
              {
                'item': {
                  'id': 99001,
                  'title': 'Nuvole Bianche',
                  'duration': 357,
                  'artists': [
                    {'name': 'Ludovico Einaudi'},
                  ],
                  'album': {
                    'title': 'Una Mattina',
                    'cover': '1111-2222-3333-4444',
                  },
                },
              },
              {
                'item': {
                  'id': 99002,
                  'title': 'Experience',
                  'version': 'Live',
                  'duration': 315,
                  'artists': [
                    {'name': 'Ludovico Einaudi'},
                    {'name': 'Daniel Hope'},
                  ],
                  'album': {
                    'title': 'In a Time Lapse',
                    'cover': '5555-6666-7777-8888',
                  },
                },
              },
            ],
          });
        }
        return _jsonResponse({'error': 'not found'}, status: 404);
      });

      final importer = MultiProviderPlaylistImporter(dio: dio);
      final detected = MultiProviderPlaylistImporter.detectLink(
        'https://tidal.com/browse/playlist/$tidalUuid',
      )!;
      final playlist = await importer.importDetectedLink(detected);

      expect(playlist.source, PlaylistImportSource.tidal);
      expect(playlist.id, 'tidal_$tidalUuid');
      expect(playlist.name, 'Tidal Hi-Res Acoustics');
      expect(playlist.ownerName, 'TIDAL Masters');
      expect(
        playlist.imageUrl,
        'https://resources.tidal.com/images/aaaa/bbbb/cccc/dddd/640x640.jpg',
      );
      expect(playlist.tracks.length, 2);
      expect(playlist.tracks[0].title, 'Nuvole Bianche');
      expect(playlist.tracks[0].isLosslessAvailable, isTrue);
      expect(playlist.tracks[1].title, 'Experience (Live)');
      expect(playlist.tracks[1].artist, 'Ludovico Einaudi, Daniel Hope');

      // Also verify HTML JSON-LD fallback parser directly
      const htmlFallback = '''
        <html><head>
          <meta property="og:image" content="https://resources.tidal.com/images/cover.jpg" />
          <script type="application/ld+json">
          {
            "@type": "MusicPlaylist",
            "name": "Tidal Fallback Mix",
            "author": {"name": "Curator"},
            "track": [
              {
                "@type": "MusicRecording",
                "name": "Midnight City",
                "byArtist": {"name": "M83"},
                "duration": "PT4M3S"
              }
            ]
          }
          </script>
        </head><body></body></html>
      ''';
      final htmlPl = MultiProviderPlaylistImporter.parseTidalHtml(
        htmlFallback,
        playlistId: 'fallback-1',
        sourceUrl: 'https://tidal.com/browse/playlist/fallback-1',
      );
      expect(htmlPl, isNotNull);
      expect(htmlPl!.name, 'Tidal Fallback Mix');
      expect(htmlPl.tracks.single.title, 'Midnight City');
      expect(htmlPl.tracks.single.artist, 'M83');
      expect(htmlPl.tracks.single.durationSec, 243);
    },
  );

  test(
    'MultiProviderPlaylistImporter imports Deezer paginated API, Apple Music SSR HTML, SoundCloud payload, Qobuz HTML, and M3U/Tracklist',
    () async {
      // 1. Deezer paginated API
      final dio = Dio();
      dio.httpClientAdapter = _StubHttpAdapter((options) {
        final uri = options.uri.toString();
        if (uri == 'https://api.deezer.com/playlist/908622995') {
          return _jsonResponse({
            'id': 908622995,
            'title': 'Deezer Synthwave',
            'creator': {'name': 'Deezer Editor'},
            'picture_big': 'https://cdn.deezer.com/pl.jpg',
            'nb_tracks': 2,
            'tracks': {
              'data': [
                {
                  'id': 501,
                  'title': 'Nightcall',
                  'duration': 258,
                  'artist': {'name': 'Kavinsky'},
                  'album': {
                    'title': 'OutRun',
                    'cover_big': 'https://cdn.deezer.com/outrun.jpg',
                  },
                },
              ],
              'next': 'https://api.deezer.com/playlist/908622995/tracks?index=1',
            },
          });
        }
        if (uri == 'https://api.deezer.com/playlist/908622995/tracks?index=1') {
          return _jsonResponse({
            'data': [
              {
                'id': 502,
                'title': 'Resonance',
                'duration': 212,
                'artist': {'name': 'HOME'},
                'album': {'title': 'Odyssey'},
              },
            ],
          });
        }
        if (uri.contains('music.apple.com')) {
          return _htmlResponse('''
            <html><head>
              <meta property="og:title" content="Apple Chill Mix on Apple Music" />
              <script id="serialized-server-data" type="application/json">
              {
                "data": [
                  {
                    "title": "Apple Chill Mix",
                    "curatorName": "Apple Music Electronic",
                    "artwork": {"url": "https://is1-ssl.mzstatic.com/art/{w}x{h}bb.jpg"},
                    "items": [
                      {
                        "id": "1440857781",
                        "itemKind": "trackLockup",
                        "title": "Instant Crush",
                        "artistName": "Daft Punk",
                        "albumName": "Random Access Memories",
                        "duration": 337000,
                        "artwork": {"url": "https://is1-ssl.mzstatic.com/ram/{w}x{h}bb.jpg"}
                      }
                    ]
                  }
                ]
              }
              </script>
            </head></html>
          ''');
        }
        return _jsonResponse({'error': 'not found'}, status: 404);
      });

      final importer = MultiProviderPlaylistImporter(dio: dio);

      final dzLink = MultiProviderPlaylistImporter.detectLink(
        'https://www.deezer.com/playlist/908622995',
      )!;
      final dzPl = await importer.importDetectedLink(dzLink);
      expect(dzPl.source, PlaylistImportSource.deezer);
      expect(dzPl.name, 'Deezer Synthwave');
      expect(dzPl.tracks.length, 2);
      expect(dzPl.tracks[0].title, 'Nightcall');
      expect(dzPl.tracks[1].title, 'Resonance');

      // 2. Apple Music SSR HTML
      final amLink = MultiProviderPlaylistImporter.detectLink(
        'https://music.apple.com/us/playlist/chill/pl.test123',
      )!;
      final amPl = await importer.importDetectedLink(amLink);
      expect(amPl.source, PlaylistImportSource.appleMusic);
      expect(amPl.name, 'Apple Chill Mix');
      expect(amPl.tracks.single.title, 'Instant Crush');
      expect(amPl.tracks.single.artist, 'Daft Punk');
      expect(amPl.tracks.single.durationSec, 337);
      expect(
        amPl.tracks.single.artworkUrl,
        'https://is1-ssl.mzstatic.com/ram/600x600bb.jpg',
      );

      // 3. SoundCloud playlist payload
      final scPl = MultiProviderPlaylistImporter.parseSoundCloudPlaylistPayload(
        {
          'id': 777123,
          'title': 'SoundCloud Late Tape',
          'user': {'username': 'DJ Aura'},
          'artwork_url': 'https://i1.sndcdn.com/artworks-000-large.jpg',
          'track_count': 1,
          'tracks': [
            {
              'id': 888001,
              'title': 'Velvet Rain',
              'duration': 184000,
              'user': {'username': 'LoFi Kid'},
              'artwork_url': 'https://i1.sndcdn.com/track-large.jpg',
            },
          ],
        },
      );
      expect(scPl.source, PlaylistImportSource.soundcloud);
      expect(scPl.tracks.single.provider, TrackProvider.soundcloud);
      expect(scPl.tracks.single.scId, 888001);
      expect(scPl.tracks.single.artworkUrl, contains('-t500x500.'));

      // 4. Qobuz HTML JSON-LD
      const qobuzHtml = '''
        <html><head>
          <script type="application/ld+json">
          {
            "@type": "MusicPlaylist",
            "name": "Qobuz Audiophile Reference",
            "track": [
              {
                "@type": "MusicRecording",
                "name": "Hotel California",
                "byArtist": {"name": "Eagles"},
                "duration": "PT6M30S"
              }
            ]
          }
          </script>
        </head></html>
      ''';
      final qbPl = MultiProviderPlaylistImporter.parseQobuzHtml(
        qobuzHtml,
        playlistId: '2184992',
        sourceUrl: 'https://open.qobuz.com/playlist/2184992',
      )!;
      expect(qbPl.source, PlaylistImportSource.qobuz);
      expect(qbPl.tracks.single.title, 'Hotel California');
      expect(qbPl.tracks.single.durationSec, 390);
      expect(qbPl.tracks.single.isLosslessAvailable, isTrue);

      // 5. Offline M3U & plain text tracklist
      const m3uText = '''
#EXTM3U
#PLAYLIST:Roadtrip Lossless
#EXTINF:200,The Weeknd - Blinding Lights
/music/blinding_lights.flac
#EXTINF:245,Daft Punk - Get Lucky
/music/get_lucky.flac
''';
      final m3uPl = importer.importTracklistText(m3uText);
      expect(m3uPl.source, PlaylistImportSource.tracklist);
      expect(m3uPl.name, 'Roadtrip Lossless');
      expect(m3uPl.tracks.length, 2);
      expect(m3uPl.tracks[0].artist, 'The Weeknd');
      expect(m3uPl.tracks[0].title, 'Blinding Lights');
      expect(m3uPl.tracks[0].durationSec, 200);
      expect(m3uPl.tracks[1].artist, 'Daft Punk');
      expect(m3uPl.tracks[1].title, 'Get Lucky');
    },
  );

  test(
    'SpotifySyncedPlaylist persists source metadata and Spotify sign-out preserves non-Spotify playlists',
    () async {
      const tidalPl = SpotifySyncedPlaylist(
        id: 'tidal_abc',
        name: 'Tidal Jazz',
        source: PlaylistImportSource.tidal,
        sourceUrl: 'https://tidal.com/browse/playlist/abc',
        tracks: [
          MediaTrack(
            id: 'td_1',
            title: 'So What',
            artist: 'Miles Davis',
            provider: TrackProvider.ytmusic,
            durationSec: 562,
          ),
        ],
      );
      final roundTripped = SpotifySyncedPlaylist.tryFromJson(tidalPl.toJson())!;
      expect(roundTripped.source, PlaylistImportSource.tidal);
      expect(roundTripped.sourceUrl, 'https://tidal.com/browse/playlist/abc');
      expect(roundTripped.subtitle, 'Tidal · 1 track');

      // Legacy JSON without `source` defaults safely to Spotify
      final legacy = SpotifySyncedPlaylist.tryFromJson({
        'id': 'sp_old',
        'name': 'Legacy Mix',
        'tracks': const <Map<String, dynamic>>[],
      })!;
      expect(legacy.source, PlaylistImportSource.spotify);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ctrl = container.read(spotifySyncProvider.notifier);

      final imported = await ctrl.importPlaylistsByLink(
        'Miles Davis - So What\nJohn Coltrane - Blue Train',
        preferredSource: PlaylistImportSource.tracklist,
        customTitle: 'Jazz Classics',
      );
      expect(imported, 1);
      expect(container.read(spotifySyncProvider).playlists.length, 1);

      // Spotify-only sign-out clear keeps non-Spotify playlists intact
      await ctrl.clearSyncedPlaylists(onlySpotify: true);
      expect(container.read(spotifySyncProvider).playlists.length, 1);
      expect(
        container.read(spotifySyncProvider).playlists.first.name,
        'Jazz Classics',
      );

      // Explicit remove deletes the playlist
      final id = container.read(spotifySyncProvider).playlists.first.id;
      await ctrl.removePlaylist(id);
      expect(container.read(spotifySyncProvider).playlists, isEmpty);
    },
  );

  testWidgets(
    'Library SpotifySyncBannerCard offers additional "Not on Spotify? Import from Tidal & more" option and imports playlists end-to-end',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const tidalUuid = '1a2b3c4d-5e6f-4789-abcd-1234567890ef';
      final dio = Dio();
      dio.httpClientAdapter = _StubHttpAdapter((options) {
        final uri = options.uri.toString();
        if (uri.contains('auth.odskyler.workers.dev/token')) {
          return _jsonResponse({
            'access_token': 'tidal_widget_test_token_1234567890',
            'expires_in': 3600,
          });
        }
        if (uri.endsWith('/v1/playlists/$tidalUuid?countryCode=US')) {
          return _jsonResponse({
            'uuid': tidalUuid,
            'title': 'Tidal Audiophile Gems',
            'creator': {'name': 'HiFi Curator'},
            'numberOfTracks': 1,
          });
        }
        if (uri.contains('/v1/playlists/$tidalUuid/items')) {
          return _jsonResponse({
            'totalNumberOfItems': 1,
            'items': [
              {
                'item': {
                  'id': 4401,
                  'title': 'Dreams',
                  'duration': 257,
                  'artists': [
                    {'name': 'Fleetwood Mac'},
                  ],
                  'album': {'title': 'Rumours'},
                },
              },
            ],
          });
        }
        return _jsonResponse({'error': 'not found'}, status: 404);
      });

      final multiImporter = MultiProviderPlaylistImporter(dio: dio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            spotifySyncProvider.overrideWith(
              (ref) => SpotifySyncController(
                ref,
                SpotifyPlaylistSyncService(),
                multiImporter: multiImporter,
                autoHydrate: false,
              ),
            ),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final syncState = ref.watch(spotifySyncProvider);
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const SpotifySyncBannerCard(),
                      const SizedBox(height: 12),
                      for (final pl in syncState.playlists)
                        SpotifyPlaylistTile(
                          playlist: pl,
                          onOpen: () => SpotifyPlaylistDetailPage.open(
                            context,
                            pl,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Primary Spotify buttons remain intact alongside the new additional option
      expect(find.byKey(const Key('library_spotify_sync_card')), findsOneWidget);
      expect(
        find.byKey(const Key('library_connect_spotify_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('library_import_spotify_link_button')),
        findsOneWidget,
      );
      final otherBtn =
          find.byKey(const Key('library_import_other_providers_button'));
      expect(otherBtn, findsOneWidget);
      expect(find.textContaining('Not on Spotify?'), findsOneWidget);

      // Open the additional multi-provider import dialog
      await tester.tap(otherBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));

      expect(find.byKey(const Key('multi_provider_import_dialog')), findsOneWidget);
      expect(find.byKey(const Key('import_provider_chip_tidal')), findsOneWidget);
      expect(
        find.byKey(const Key('import_provider_chip_youtube_music')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('import_provider_chip_deezer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('import_provider_chip_apple_music')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('import_provider_chip_soundcloud')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('import_provider_chip_qobuz')), findsOneWidget);
      expect(
        find.byKey(const Key('import_provider_chip_tracklist')),
        findsOneWidget,
      );

      // Paste a Tidal playlist link and verify live provider auto-detection
      await tester.enterText(
        find.byKey(const Key('other_provider_import_field')),
        'https://tidal.com/browse/playlist/$tidalUuid',
      );
      await tester.pump();
      expect(find.text('Detected: Tidal'), findsOneWidget);

      // Submit import
      await tester.tap(find.byKey(const Key('other_provider_import_submit')));
      await tester.pumpAndSettle();

      // Dialog closes and imported Tidal playlist tile appears in Library
      expect(
        find.byKey(const Key('multi_provider_import_dialog')),
        findsNothing,
      );
      final tidalTile =
          find.byKey(const Key('spotify_playlist_tile_tidal_$tidalUuid'));
      expect(tidalTile, findsOneWidget);
      expect(find.text('Tidal Audiophile Gems'), findsOneWidget);
      expect(find.textContaining('Tidal · HiFi Curator'), findsOneWidget);

      // Tap tile -> detail page shows TIDAL PLAYLIST header & imported track
      await tester.tap(tidalTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.text('TIDAL PLAYLIST'), findsOneWidget);
      expect(find.text('Dreams'), findsOneWidget);
      expect(find.textContaining('Fleetwood Mac'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  group('YouTube Music 100+ track continuations & duration fallback', () {
    Map<String, dynamic> ytmRow(int idx) {
      final vid = 'vid${idx.toString().padLeft(8, '0')}';
      return {
        'musicResponsiveListItemRenderer': {
          'playlistItemData': {'videoId': vid},
          'flexColumns': [
            {
              'musicResponsiveListItemFlexColumnRenderer': {
                'text': {
                  'runs': [
                    {'text': 'Track $idx'},
                  ],
                },
              },
            },
            {
              'musicResponsiveListItemFlexColumnRenderer': {
                'text': {
                  'runs': [
                    {
                      'text': 'Artist $idx',
                      'navigationEndpoint': {
                        'browseEndpoint': {
                          'browseId': 'UCartist$idx',
                          'browseEndpointContextSupportedConfigs': {
                            'browseEndpointContextMusicConfig': {
                              'pageType': 'MUSIC_PAGE_TYPE_ARTIST',
                            },
                          },
                        },
                      },
                    },
                  ],
                },
              },
            },
          ],
          'overlay': {
            'musicItemThumbnailOverlayRenderer': {
              'content': {
                'musicPlayButtonRenderer': {
                  'accessibilityPlayData': {
                    'accessibilityData': {
                      'label':
                          'Play Track $idx - Artist $idx - 3 minutes, 55 seconds',
                    },
                  },
                },
              },
            },
          },
        },
      };
    }

    test('parseAccessibilityDuration parses English durations accurately', () {
      expect(
        DirectYtMusicClient.parseAccessibilityDuration(
          'Play 5000 Miles - Ashley Wallbridge - 3 minutes, 55 seconds',
        ),
        235,
      );
      expect(
        DirectYtMusicClient.parseAccessibilityDuration(
          'Play Take My Hand - Jerome - 3 minutes',
        ),
        180,
      );
      expect(
        DirectYtMusicClient.parseAccessibilityDuration(
          'Play Intro - DJ - 45 seconds',
        ),
        45,
      );
      expect(
        DirectYtMusicClient.parseAccessibilityDuration(
          'Play Live Set - Armin - 1 hour, 2 minutes, 10 seconds',
        ),
        3730,
      );
      expect(
        DirectYtMusicClient.parseAccessibilityDuration(
          'Play 4 Minutes - Madonna - 3 minutes, 10 seconds',
        ),
        190,
      );
    });

    test(
      'fetchPlaylistImportBundle & fetchBrowseTracks import >100 tracks with durations when nextContinuationData is empty',
      () async {
        final dio = Dio()
          ..httpClientAdapter = _StubHttpAdapter((options) {
            if (options.uri.path.endsWith('/visitor_id') ||
                options.uri.host == 'music.youtube.com' &&
                    !options.uri.path.contains('/youtubei/v1/browse')) {
              return _htmlResponse('"VISITOR_DATA":"Cgttest"');
            }
            final body = options.data is String
                ? jsonDecode(options.data as String) as Map<String, dynamic>
                : const <String, dynamic>{};
            final cont = (body['continuation'] ?? '').toString();
            if (cont == 'EMPTY_NEXT_CONT') {
              return _jsonResponse({'continuationContents': <String, dynamic>{}});
            }
            if (cont == 'REAL_CMD_PAGE_2') {
              return _jsonResponse({
                'onResponseReceivedActions': [
                  {
                    'appendContinuationItemsAction': {
                      'continuationItems': [
                        for (var i = 100; i < 148; i++) ytmRow(i),
                      ],
                    },
                  },
                ],
              });
            }
            return _jsonResponse({
              'header': {
                'musicResponsiveHeaderRenderer': {
                  'title': {
                    'runs': [
                      {'text': 'SUNSET BOULEVARD'},
                    ],
                  },
                },
              },
              'contents': {
                'twoColumnBrowseResultsRenderer': {
                  'secondaryContents': {
                    'sectionListRenderer': {
                      'continuations': [
                        {
                          'nextContinuationData': {
                            'continuation': 'EMPTY_NEXT_CONT',
                          },
                        },
                      ],
                      'contents': [
                        {
                          'musicPlaylistShelfRenderer': {
                            'contents': [
                              for (var i = 0; i < 100; i++) ytmRow(i),
                              {
                                'continuationItemRenderer': {
                                  'continuationEndpoint': {
                                    'continuationCommand': {
                                      'token': 'REAL_CMD_PAGE_2',
                                    },
                                  },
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
            });
          });

        final client = DirectYtMusicClient(dio: dio);
        final bundle = await client.fetchPlaylistImportBundle(
          'PLtest148',
          limit: 5000,
        );
        expect(bundle, isNotNull);
        expect(bundle!.tracks.length, 148);
        expect(bundle.tracks.first.durationSec, 235);
        expect(bundle.tracks.last.durationSec, 235);

        final browseTracks = await client.fetchBrowseTracks('VLPLtest148');
        expect(browseTracks.length, 148);
        expect(browseTracks.every((t) => t.durationSec == 235), isTrue);
      },
    );
  });
}
