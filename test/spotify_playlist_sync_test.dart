import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/auth/auth_models.dart';
import 'package:skift_app/core/auth/auth_storage.dart';
import 'package:skift_app/core/auth/skift_auth_service.dart';
import 'package:skift_app/core/auth/oauth_config.dart';
import 'package:skift_app/core/auth/social_oauth_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/spotify/levyra_spotify_playlist_importer.dart';
import 'package:skift_app/core/spotify/spotify_playlist_sync_service.dart';
import 'package:skift_app/core/spotify/spotify_sync_controller.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/explore_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ScriptedHttpAdapter implements HttpClientAdapter {
  _ScriptedHttpAdapter(this.handler);

  final ({int status, Map<String, dynamic> body}) Function(
    RequestOptions options,
  ) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final result = handler(options);
    final bytes = utf8.encode(jsonEncode(result.body));
    return ResponseBody.fromBytes(
      bytes,
      result.status,
      headers: const {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Spotify OAuth scopes, token refresh & paginated playlist sync', () {
    test(
      'Spotify PKCE login requests playlist & library scopes and refreshes expired sessions on hydration',
      () async {
        final storage = InMemoryAuthStorage();
        Uri? launchedUri;
        var refreshCalls = 0;

        final dio = Dio()
          ..httpClientAdapter = _ScriptedHttpAdapter((req) {
            final url = req.uri.toString();
            if (url.contains('accounts.spotify.com/api/token')) {
              final body = req.data;
              final grantType =
                  body is Map ? body['grant_type']?.toString() : '';
              if (grantType == 'refresh_token') {
                refreshCalls++;
                return (
                  status: 200,
                  body: {
                    'access_token': 'sp_refreshed_token_2',
                    'refresh_token': 'sp_refresh_2',
                    'expires_in': 3600,
                  },
                );
              }
              return (
                status: 200,
                body: {
                  'access_token': 'sp_initial_token_1',
                  'refresh_token': 'sp_refresh_1',
                  'expires_in': 3600,
                },
              );
            }
            if (url.contains('api.spotify.com/v1/me')) {
              return (
                status: 200,
                body: {
                  'id': 'sp_user_42',
                  'display_name': 'Luna Beat',
                  'email': 'luna@spotify.test',
                  'images': [
                    {'url': 'https://i.scdn.co/image/avatar_luna'},
                  ],
                },
              );
            }
            return (status: 404, body: {'error': 'unexpected'});
          });

        final oauth = SocialOAuthService(
          config: const SkiftOAuthConfig(
            googleClientId: 'g',
            facebookAppId: 'f',
            spotifyClientId: 'sp_client_id_test',
          ),
          dio: dio,
          launcher: ({required url, required callbackUrlScheme}) async {
            launchedUri = Uri.parse(url);
            final state = launchedUri!.queryParameters['state']!;
            final redirect = launchedUri!.queryParameters['redirect_uri']!;
            return '$redirect?code=sp_code_ok&state=$state';
          },
        );

        final authService = SkiftAuthService(
          storage: storage,
          socialOAuth: oauth,
        );

        final session = await authService.signInWithSocial(
          AuthProviderType.spotify,
        );
        final scope = launchedUri?.queryParameters['scope'] ?? '';
        expect(scope, contains('playlist-read-private'));
        expect(scope, contains('playlist-read-collaborative'));
        expect(scope, contains('user-library-read'));
        expect(session.user.displayName, 'Luna Beat');
        expect(session.refreshToken, 'sp_refresh_1');

        // Persist an expired Spotify session and verify hydrateSession refreshes it
        final expired = AuthSession(
          user: session.user,
          accessToken: 'sp_expired_token',
          refreshToken: 'sp_refresh_1',
          signedInAt: session.signedInAt,
          expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        );
        await AuthVaultStore(storage).saveSession(expired);

        final hydrated = await authService.hydrateSession();
        expect(refreshCalls, 1);
        expect(hydrated, isNotNull);
        expect(hydrated!.accessToken, 'sp_refreshed_token_2');
        expect(hydrated.refreshToken, 'sp_refresh_2');
      },
    );

    test(
      'SpotifyPlaylistSyncService paginates all user playlists, fetches tracks, skips local items, and retries 401 after refresh',
      () async {
        var returned401Once = false;
        var refreshInvoked = false;

        final dio = Dio()
          ..httpClientAdapter = _ScriptedHttpAdapter((req) {
            final authHeader = req.headers['Authorization']?.toString() ?? '';
            if (!returned401Once && authHeader == 'Bearer stale_token') {
              returned401Once = true;
              return (
                status: 401,
                body: {
                  'error': {'status': 401, 'message': 'The access token expired'},
                },
              );
            }
            expect(authHeader, 'Bearer fresh_token');

            final url = req.uri.toString();
            if (url == 'https://api.spotify.com/v1/me/playlists?limit=50') {
              return (
                status: 200,
                body: {
                  'items': [
                    {
                      'id': 'pl_night',
                      'name': 'Late Night Drive',
                      'description': 'Synthwave &amp; chill',
                      'owner': {'display_name': 'Luna Beat'},
                      'public': false,
                      'collaborative': false,
                      'snapshot_id': 'snap_1',
                      'images': [
                        {'url': 'https://i.scdn.co/image/pl_night'},
                      ],
                      'tracks': {'total': 2},
                    },
                  ],
                  'next': 'https://api.spotify.com/v1/me/playlists?offset=50&limit=50',
                },
              );
            }
            if (url ==
                'https://api.spotify.com/v1/me/playlists?offset=50&limit=50') {
              return (
                status: 200,
                body: {
                  'items': [
                    {
                      'id': 'pl_gym',
                      'name': 'Studio Focus',
                      'description': '',
                      'owner': {'display_name': 'Luna Beat'},
                      'public': true,
                      'collaborative': true,
                      'snapshot_id': 'snap_2',
                      'images': <dynamic>[],
                      'tracks': {'total': 1},
                    },
                  ],
                  'next': null,
                },
              );
            }
            if (url.startsWith('https://api.spotify.com/v1/me/tracks')) {
              return (
                status: 200,
                body: {
                  'items': [
                    {
                      'track': {
                        'id': 'tr_liked_1',
                        'name': 'Starlight Pulse',
                        'type': 'track',
                        'duration_ms': 214000,
                        'preview_url': 'https://p.scdn.co/mp3-preview/starlight',
                        'artists': [
                          {'name': 'Nora Waves'},
                        ],
                        'album': {
                          'name': 'Midnight Tape',
                          'images': [
                            {'url': 'https://i.scdn.co/image/starlight'},
                          ],
                        },
                      },
                    },
                  ],
                  'next': null,
                },
              );
            }
            if (url.contains('/v1/playlists/pl_night/tracks')) {
              return (
                status: 200,
                body: {
                  'items': [
                    {
                      'is_local': true,
                      'track': {
                        'id': null,
                        'name': 'Local Rip.mp3',
                        'is_local': true,
                      },
                    },
                    {
                      'is_local': false,
                      'track': {
                        'id': 'tr_1',
                        'name': 'Neon Boulevard',
                        'type': 'track',
                        'duration_ms': 198000,
                        'preview_url': null,
                        'artists': [
                          {'name': 'Kavinsky'},
                          {'name': 'The Weeknd'},
                        ],
                        'album': {
                          'name': 'OutRun',
                          'images': [
                            {'url': 'https://i.scdn.co/image/neon'},
                          ],
                        },
                      },
                    },
                    {
                      'is_local': false,
                      'track': {
                        'id': 'ep_ignored',
                        'name': 'Podcast Episode',
                        'type': 'episode',
                        'duration_ms': 900000,
                      },
                    },
                  ],
                  'next': null,
                },
              );
            }
            if (url.contains('/v1/playlists/pl_gym/tracks')) {
              return (
                status: 200,
                body: {
                  'items': [
                    {
                      'is_local': false,
                      'track': {
                        'id': 'tr_2',
                        'name': 'Deep Focus 96k',
                        'type': 'track',
                        'duration_ms': 240000,
                        'artists': [
                          {'name': 'Skift Lab'},
                        ],
                        'album': {
                          'name': 'Calibration',
                          'images': [
                            {'url': 'https://i.scdn.co/image/focus'},
                          ],
                        },
                      },
                    },
                  ],
                  'next': null,
                },
              );
            }
            return (status: 404, body: {'error': 'unknown url $url'});
          });

        final service = SpotifyPlaylistSyncService(dio: dio);
        final playlists = await service.fetchAllUserPlaylists(
          accessToken: 'stale_token',
          onRefreshToken: () async {
            refreshInvoked = true;
            return 'fresh_token';
          },
        );

        expect(refreshInvoked, isTrue);
        expect(playlists.length, 3); // Liked Songs + Late Night Drive + Studio Focus
        expect(playlists[0].name, 'Spotify Liked Songs');
        expect(playlists[0].tracks.length, 1);
        expect(playlists[0].tracks.first.id, 'sp_tr_liked_1');

        expect(playlists[1].name, 'Late Night Drive');
        expect(playlists[1].description, 'Synthwave & chill');
        expect(playlists[1].tracks.length, 1); // local & episode skipped
        expect(playlists[1].tracks.first.artist, 'Kavinsky, The Weeknd');
        expect(playlists[1].tracks.first.durationSec, 198);

        expect(playlists[2].name, 'Studio Focus');
        expect(playlists[2].isCollaborative, isTrue);
        expect(playlists[2].tracks.length, 1);
        expect(playlists[2].imageUrl, 'https://i.scdn.co/image/focus');
      },
    );

    testWidgets(
      'Library Playlists tab connects Spotify, syncs playlists into UI, and opens full playlist detail page',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = InMemoryAuthStorage();
        final dio = Dio()
          ..httpClientAdapter = _ScriptedHttpAdapter((req) {
            final url = req.uri.toString();
            if (url.contains('accounts.spotify.com/api/token')) {
              return (
                status: 200,
                body: {
                  'access_token': 'sp_live_token',
                  'refresh_token': 'sp_live_refresh',
                  'expires_in': 3600,
                },
              );
            }
            if (url == 'https://api.spotify.com/v1/me') {
              return (
                status: 200,
                body: {
                  'id': 'sp_dj_1',
                  'display_name': 'DJ Skift',
                  'email': 'dj@larrbi.app',
                },
              );
            }
            if (url.startsWith('https://api.spotify.com/v1/me/playlists')) {
              return (
                status: 200,
                body: {
                  'items': [
                    {
                      'id': 'pl_chill',
                      'name': 'Midnight Velvet',
                      'description': 'Synced test playlist',
                      'owner': {'display_name': 'DJ Skift'},
                      'public': true,
                      'collaborative': false,
                      'images': <dynamic>[],
                      'tracks': {'total': 2},
                    },
                  ],
                  'next': null,
                },
              );
            }
            if (url.startsWith('https://api.spotify.com/v1/me/tracks')) {
              return (status: 200, body: {'items': <dynamic>[], 'next': null});
            }
            if (url.contains('/v1/playlists/pl_chill/tracks')) {
              return (
                status: 200,
                body: {
                  'items': [
                    {
                      'is_local': false,
                      'track': {
                        'id': 'track_a',
                        'name': 'Velvet Horizon',
                        'type': 'track',
                        'duration_ms': 205000,
                        'artists': [
                          {'name': 'Aria Sol'},
                        ],
                        'album': {'name': 'Velvet LP', 'images': <dynamic>[]},
                      },
                    },
                    {
                      'is_local': false,
                      'track': {
                        'id': 'track_b',
                        'name': 'Monochrome Echo',
                        'type': 'track',
                        'duration_ms': 184000,
                        'artists': [
                          {'name': 'Mono State'},
                        ],
                        'album': {'name': 'Obsidian', 'images': <dynamic>[]},
                      },
                    },
                  ],
                  'next': null,
                },
              );
            }
            return (status: 404, body: {'error': 'unhandled $url'});
          });

        final oauth = SocialOAuthService(
          config: const SkiftOAuthConfig(
            googleClientId: 'g',
            facebookAppId: 'f',
            spotifyClientId: 'sp_client',
          ),
          dio: dio,
          launcher: ({required url, required callbackUrlScheme}) async {
            final uri = Uri.parse(url);
            return '${uri.queryParameters['redirect_uri']}?code=ok&state=${uri.queryParameters['state']}';
          },
        );
        final authService = SkiftAuthService(
          storage: storage,
          socialOAuth: oauth,
        );
        final syncService = SpotifyPlaylistSyncService(dio: dio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(authService),
              authProvider.overrideWith(
                (ref) => AuthController(authService, autoHydrate: false),
              ),
              spotifySyncServiceProvider.overrideWithValue(syncService),
              spotifySyncProvider.overrideWith(
                (ref) => SpotifySyncController(
                  ref,
                  syncService,
                  autoHydrate: false,
                ),
              ),
              libraryTabProvider.overrideWith((ref) => LibraryTab.playlists),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(minimal: true),
              home: const Scaffold(body: ExploreScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('library_spotify_sync_card')), findsOneWidget);
        expect(find.byKey(const Key('library_connect_spotify_button')), findsOneWidget);

        // Tap Connect -> shows popup saying Spotify account linking is not yet available
        await tester.tap(find.byKey(const Key('library_connect_spotify_button')));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('spotify_linking_unavailable_dialog')),
          findsOneWidget,
        );
        expect(
          find.text('Spotify account linking is not yet available.'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('spotify_unavailable_import_link_button')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('spotify_unavailable_ok_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('spotify_linking_unavailable_dialog')),
          findsNothing,
        );

        // Verify programmatic sync & detail page navigation still work cleanly
        final cardElement = tester.element(
          find.byKey(const Key('library_spotify_sync_card')),
        );
        final rootContainer = ProviderScope.containerOf(cardElement);
        final syncFuture = rootContainer
            .read(spotifySyncProvider.notifier)
            .connectAndSyncSpotify();
        await tester.pumpAndSettle();
        expect(await syncFuture, isTrue);

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('library_sync_spotify_button')), findsOneWidget);
        expect(find.byKey(const Key('spotify_playlist_tile_pl_chill')), findsOneWidget);
        expect(find.text('Midnight Velvet'), findsOneWidget);

        // Tap trailing open chevron -> opens full SpotifyPlaylistDetailPage
        // rather than auto-playing the first track.
        expect(find.byKey(const Key('spotify_playlist_play_pl_chill')), findsNothing);
        expect(find.byKey(const Key('spotify_playlist_open_pl_chill')), findsOneWidget);
        await tester.tap(find.byKey(const Key('spotify_playlist_open_pl_chill')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('spotify_playlist_detail_pl_chill')), findsOneWidget);
        expect(find.text('Velvet Horizon'), findsOneWidget);
        expect(find.text('Monochrome Echo'), findsOneWidget);
        expect(find.byKey(const Key('spotify_playlist_play_all')), findsOneWidget);
        expect(find.byKey(const Key('spotify_playlist_shuffle')), findsOneWidget);
        final detailElement = tester.element(
          find.byKey(const Key('spotify_playlist_detail_pl_chill')),
        );
        final container = ProviderScope.containerOf(detailElement);
        expect(container.read(audioControllerProvider).currentTrack, isNull);

        // Return and verify tapping the tile body also opens the detail view
        await tester.tap(find.byKey(const Key('spotify_playlist_detail_back')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('spotify_playlist_tile_pl_chill')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('spotify_playlist_detail_pl_chill')), findsOneWidget);
        expect(container.read(audioControllerProvider).currentTrack, isNull);
      },
    );

    test(
      'LevyraSpotifyPlaylistImporter parses Embed __NEXT_DATA__ and paginates full playlist via Pathfinder GraphQL without OAuth login',
      () async {
        const playlistId = '37i9dQZF1DXcBWIGoYBM5M';
        final embedJson = jsonEncode({
          'props': {
            'pageProps': {
              'state': {
                'settings': {
                  'session': {'accessToken': 'anon_embed_token_99'},
                },
                'data': {
                  'entity': {
                    'name': 'Today Top Hits',
                    'subtitle': 'Spotify',
                    'coverArt': {
                      'sources': [
                        {'url': 'https://i.scdn.co/image/tth_cover'},
                      ],
                    },
                    'trackList': [
                      {
                        'uri': 'spotify:track:1111111111111111111111',
                        'title': 'Embed Track One',
                        'subtitle': 'Artist A',
                        'duration': 185000,
                      },
                    ],
                  },
                },
              },
            },
          },
        });
        final embedHtml =
            '<html><body><script id="__NEXT_DATA__" type="application/json">$embedJson</script></body></html>';

        final dio = Dio()
          ..httpClientAdapter = _ScriptedHttpAdapter((req) {
            final url = req.uri.toString();
            if (url == 'https://open.spotify.com/embed/playlist/$playlistId') {
              return (status: 200, body: <String, dynamic>{});
            }
            if (url == 'https://api-partner.spotify.com/pathfinder/v2/query') {
              expect(
                req.headers['Authorization'],
                'Bearer anon_embed_token_99',
              );
              expect(req.headers['app-platform'], 'WebPlayer');
              return (
                status: 200,
                body: {
                  'data': {
                    'playlistV2': {
                      'content': {
                        'totalCount': 2,
                        'items': [
                          {
                            'itemV2': {
                              'data': {
                                'uri': 'spotify:track:1111111111111111111111',
                                'name': 'Pathfinder Track One',
                                'trackDuration': {'totalMilliseconds': 192000},
                                'artists': {
                                  'items': [
                                    {
                                      'profile': {'name': 'Nova'},
                                    },
                                  ],
                                },
                                'albumOfTrack': {
                                  'name': 'Pulse LP',
                                  'coverArt': {
                                    'sources': [
                                      {
                                        'url':
                                            'https://i.scdn.co/image/pf_track_1',
                                      },
                                    ],
                                  },
                                },
                              },
                            },
                          },
                          {
                            'itemV2': {
                              'data': {
                                'uri': 'spotify:track:2222222222222222222222',
                                'name': 'Pathfinder Track Two',
                                'trackDuration': {'totalMilliseconds': 210000},
                                'artists': {
                                  'items': [
                                    {
                                      'profile': {'name': 'Echo'},
                                    },
                                    {
                                      'profile': {'name': 'Lina'},
                                    },
                                  ],
                                },
                                'albumOfTrack': {
                                  'name': 'Afterglow',
                                  'coverArt': {
                                    'sources': [
                                      {
                                        'url':
                                            'https://i.scdn.co/image/pf_track_2',
                                      },
                                    ],
                                  },
                                },
                              },
                            },
                          },
                        ],
                      },
                    },
                  },
                },
              );
            }
            return (status: 404, body: {'error': 'unexpected $url'});
          });

        // Override embed route to return raw HTML via custom adapter
        dio.httpClientAdapter = _RawHtmlOrJsonAdapter(
          htmlByUrl: {
            'https://open.spotify.com/embed/playlist/$playlistId': embedHtml,
          },
          jsonHandler: (req) {
            expect(req.headers['Authorization'], 'Bearer anon_embed_token_99');
            return (
              status: 200,
              body: {
                'data': {
                  'playlistV2': {
                    'content': {
                      'totalCount': 2,
                      'items': [
                        {
                          'itemV2': {
                            'data': {
                              'uri': 'spotify:track:1111111111111111111111',
                              'name': 'Pathfinder Track One',
                              'trackDuration': {'totalMilliseconds': 192000},
                              'artists': {
                                'items': [
                                  {
                                    'profile': {'name': 'Nova'},
                                  },
                                ],
                              },
                              'albumOfTrack': {
                                'name': 'Pulse LP',
                                'coverArt': {
                                  'sources': [
                                    {'url': 'https://i.scdn.co/image/pf_track_1'},
                                  ],
                                },
                              },
                            },
                          },
                        },
                        {
                          'itemV2': {
                            'data': {
                              'uri': 'spotify:track:2222222222222222222222',
                              'name': 'Pathfinder Track Two',
                              'trackDuration': {'totalMilliseconds': 210000},
                              'artists': {
                                'items': [
                                  {
                                    'profile': {'name': 'Echo'},
                                  },
                                  {
                                    'profile': {'name': 'Lina'},
                                  },
                                ],
                              },
                              'albumOfTrack': {
                                'name': 'Afterglow',
                                'coverArt': {
                                  'sources': [
                                    {'url': 'https://i.scdn.co/image/pf_track_2'},
                                  ],
                                },
                              },
                            },
                          },
                        },
                      ],
                    },
                  },
                },
              },
            );
          },
        );

        final importer = LevyraSpotifyPlaylistImporter(dio: dio);
        final links = LevyraSpotifyPlaylistImporter.extractAllPlaylistLinks(
          'https://open.spotify.com/intl-en/playlist/$playlistId?si=abc123',
        );
        expect(links.length, 1);
        expect(links.first.playlistId, playlistId);

        final imported = await importer.importPlaylist(
          'https://open.spotify.com/playlist/$playlistId?si=abc123',
        );
        expect(imported.id, playlistId);
        expect(imported.name, 'Today Top Hits');
        expect(imported.imageUrl, 'https://i.scdn.co/image/tth_cover');
        expect(imported.tracks.length, 2);
        expect(imported.tracks[0].id, 'sp_1111111111111111111111');
        expect(imported.tracks[0].title, 'Pathfinder Track One');
        expect(imported.tracks[1].artist, 'Echo, Lina');
        expect(imported.tracks[1].durationSec, 210);
      },
    );

    test(
      'LevyraSpotifyPlaylistImporter retries transient Pathfinder 429 on page 2 and imports all 145 tracks beyond embed 100',
      () async {
        const playlistId = '2YRe7HRKNRvXdJBp9nXFza';
        final embedTrackList = List<Map<String, dynamic>>.generate(
          100,
          (i) => {
            'title': 'Embed Song ${i + 1}',
            'subtitle': 'Artist ${i + 1}',
            'duration': 180000,
            'uri':
                'spotify:track:${(i + 1).toString().padLeft(22, '0')}',
          },
        );
        final embedJson = jsonEncode({
          'props': {
            'pageProps': {
              'state': {
                'settings': {
                  'session': {'accessToken': 'sp_embed_token_145'},
                },
                'data': {
                  'entity': {
                    'name': 'Big 145 Playlist',
                    'subtitle': 'Tester',
                    'coverArt': {
                      'sources': [
                        {'url': 'https://i.scdn.co/image/big145'},
                      ],
                    },
                    'trackList': embedTrackList,
                  },
                },
              },
            },
          },
        });
        final embedHtml =
            '<html><body><script id="__NEXT_DATA__" type="application/json">$embedJson</script></body></html>';

        var page2Attempts = 0;
        final dio = Dio();
        dio.httpClientAdapter = _RawHtmlOrJsonAdapter(
          htmlByUrl: {
            'https://open.spotify.com/embed/playlist/$playlistId': embedHtml,
          },
          jsonHandler: (options) {
            final reqBody =
                jsonDecode(options.data.toString()) as Map<String, dynamic>;
            final vars = reqBody['variables'] as Map<String, dynamic>;
            final offset = vars['offset'] as int;
            final limit = vars['limit'] as int;

            if (offset == 100 && page2Attempts == 0) {
              page2Attempts++;
              return (
                status: 429,
                body: <String, dynamic>{'error': 'rate_limited'},
              );
            }
            if (offset == 100) {
              page2Attempts++;
            }

            const total = 145;
            final count = (total - offset).clamp(0, limit);
            final items = List<Map<String, dynamic>>.generate(
              count,
              (i) {
                final idx = offset + i + 1;
                return {
                  'itemV2': {
                    'data': {
                      'uri':
                          'spotify:track:${idx.toString().padLeft(22, '0')}',
                      'name': 'Track $idx',
                      'trackDuration': {'totalMilliseconds': 195000},
                      'artists': {
                        'items': [
                          {
                            'profile': {'name': 'Artist $idx'},
                          },
                        ],
                      },
                      'albumOfTrack': {
                        'name': 'Album $idx',
                        'coverArt': {
                          'sources': [
                            {'url': 'https://i.scdn.co/image/t_$idx'},
                          ],
                        },
                      },
                    },
                  },
                };
              },
            );
            return (
              status: 200,
              body: <String, dynamic>{
                'data': {
                  'playlistV2': {
                    'content': {
                      'totalCount': total,
                      'items': items,
                    },
                  },
                },
              },
            );
          },
        );

        final importer = LevyraSpotifyPlaylistImporter(dio: dio);
        final imported = await importer.importPlaylist(
          'https://open.spotify.com/playlist/$playlistId',
        );
        expect(page2Attempts, 2);
        expect(imported.totalTracks, 145);
        expect(imported.tracks.length, 145);
        expect(imported.tracks.last.title, 'Track 145');
        expect(
          imported.sourceUrl,
          'https://open.spotify.com/playlist/$playlistId',
        );
      },
    );

    test(
      'SkiftAudioController resolves imported Spotify tracks (sp_ without videoId) via YT Music search and lossless fallback',
      () async {
        const spotifyTrack = MediaTrack(
          id: 'sp_perfect_liar_1',
          title: 'Perfect Liar',
          artist: 'Putri Ariani',
          album: 'Perfect Liar',
          provider: TrackProvider.ytmusic,
          durationSec: 184,
          artworkUrl: 'https://i.scdn.co/image/perfect_liar',
        );

        const ytStream = ResolvedAudioStream(
          url: 'https://rr1---sn.googlevideo.com/videoplayback?itag=251',
          mimeType: 'audio/webm',
          codec: 'OPUS',
          bitrateKbps: 160,
          source: 'ytmusic',
        );
        final fakeYt = _FakeSpotifyYtClient(
          searchHits: const [
            MediaTrack(
              id: 'yt_match_1',
              title: 'Perfect Liar',
              artist: 'Putri Ariani',
              provider: TrackProvider.ytmusic,
              videoId: 'dQw4w9WgXcQ',
              durationSec: 184,
            ),
          ],
          streamByVideoId: {'dQw4w9WgXcQ': ytStream},
        );
        final ctrl = SkiftAudioController(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(quality: StreamQuality.auto),
          ytMusicClient: fakeYt,
          soundCloudClient: DirectSoundCloudClient(),
          losslessClient: _FakeSpotifyLosslessClient(),
        );
        addTearDown(ctrl.dispose);

        expect(ctrl.canResolveTrackDirectly(spotifyTrack), isTrue);
        final res = await ctrl.resolveStreamCandidatesForTrack(
          spotifyTrack,
          quality: StreamQuality.auto,
        );
        expect(res.candidates, isNotEmpty);
        expect(res.candidates.first.url, ytStream.url);
        expect(fakeYt.searchQueries, contains('Perfect Liar Putri Ariani'));

        // When YT Music fails to yield a stream, fall back to HQ320 lossless client
        const hqFallback = ResolvedAudioStream(
          url: 'https://aac.saavncdn.com/perfect_liar_320.mp4',
          mimeType: 'audio/mp4',
          codec: 'AAC',
          bitrateKbps: 320,
          source: 'jiosaavn',
          providerLabel: 'JioSaavn 320k',
          providerId: 'jiosaavn',
        );
        final fallbackCtrl = SkiftAudioController(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(quality: StreamQuality.auto),
          ytMusicClient: _FakeSpotifyYtClient(
            searchHits: const [],
            streamByVideoId: const {},
          ),
          soundCloudClient: DirectSoundCloudClient(),
          losslessClient: _FakeSpotifyLosslessClient(hq320: hqFallback),
        );
        addTearDown(fallbackCtrl.dispose);

        final fbRes = await fallbackCtrl.resolveStreamCandidatesForTrack(
          spotifyTrack,
          quality: StreamQuality.auto,
        );
        expect(fbRes.candidates, isNotEmpty);
        expect(fbRes.candidates.first.url, hqFallback.url);
      },
    );
  });
}

class _FakeSpotifyYtClient extends DirectYtMusicClient {
  _FakeSpotifyYtClient({
    required this.searchHits,
    required this.streamByVideoId,
  });

  final List<MediaTrack> searchHits;
  final Map<String, ResolvedAudioStream> streamByVideoId;
  final List<String> searchQueries = <String>[];

  @override
  Future<List<MediaTrack>> search(
    String query, {
    String filter = 'songs',
    int limit = 20,
  }) async {
    searchQueries.add(query);
    return searchHits;
  }

  @override
  Future<ResolvedAudioStream?> resolveAudioStream(
    String videoId, {
    StreamQuality quality = StreamQuality.auto,
    bool bypassCache = false,
  }) async {
    return streamByVideoId[videoId];
  }
}

class _FakeSpotifyLosslessClient extends DirectLosslessProvidersClient {
  _FakeSpotifyLosslessClient({this.hq320});

  final ResolvedAudioStream? hq320;

  @override
  Future<ResolvedAudioStream?> resolveHq320Stream({
    required String title,
    required String artist,
    int durationSec = 0,
    bool bypassCache = false,
  }) async {
    return hq320;
  }

  @override
  Future<ResolvedAudioStream?> resolveBestLosslessStream({
    required String title,
    required String artist,
    int durationSec = 0,
    bool preferHiRes = false,
    bool bypassCache = false,
    bool progressiveOnly = false,
  }) async {
    return null;
  }
}

class _RawHtmlOrJsonAdapter implements HttpClientAdapter {
  _RawHtmlOrJsonAdapter({
    required this.htmlByUrl,
    required this.jsonHandler,
  });

  final Map<String, String> htmlByUrl;
  final ({int status, Map<String, dynamic> body}) Function(
    RequestOptions options,
  ) jsonHandler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final url = options.uri.toString();
    final html = htmlByUrl[url];
    if (html != null) {
      return ResponseBody.fromBytes(
        utf8.encode(html),
        200,
        headers: const {
          Headers.contentTypeHeader: ['text/html; charset=utf-8'],
        },
      );
    }
    final res = jsonHandler(options);
    return ResponseBody.fromBytes(
      utf8.encode(jsonEncode(res.body)),
      res.status,
      headers: const {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
