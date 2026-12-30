import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/pulse/pulse_screen.dart';
import 'package:skift_app/features/pulse/widgets/ytm_home_shelves.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubYtmHomeClient extends DirectYtMusicClient {
  _StubYtmHomeClient({
    required this.moodPages,
    required this.browseTracks,
  });

  final Map<String, YtmHomeFeedPage> moodPages;
  final Map<String, List<MediaTrack>> browseTracks;

  @override
  Future<YtmHomeFeedPage> fetchYtmHomePage({
    String? chipParams,
    String? continuationToken,
    String? visitorData,
    bool forceRefresh = false,
  }) async {
    if (chipParams != null && moodPages.containsKey(chipParams)) {
      return moodPages[chipParams]!;
    }
    return const YtmHomeFeedPage();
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
    return browseTracks[browseId] ?? const <MediaTrack>[];
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('DirectYtMusicClient.parseYtmHomeResponse (FEmusic_home)', () {
    test('parses mood chips, 4-row quick picks, playlists, albums, 16:9 videos, artists, and continuation', () {
      final payload = <String, dynamic>{
        'responseContext': {'visitorData': 'CgtTESTVISITOR123'},
        'contents': {
          'singleColumnBrowseResultsRenderer': {
            'tabs': [
              {
                'tabRenderer': {
                  'content': {
                    'sectionListRenderer': {
                      'header': {
                        'chipCloudRenderer': {
                          'chips': [
                            {
                              'chipCloudChipRenderer': {
                                'text': {
                                  'runs': [
                                    {'text': 'Energize'},
                                  ],
                                },
                                'navigationEndpoint': {
                                  'browseEndpoint': {
                                    'browseId': 'FEmusic_home',
                                    'params': 'params_energize',
                                  },
                                },
                              },
                            },
                            {
                              'chipCloudChipRenderer': {
                                'text': {
                                  'runs': [
                                    {'text': 'Relax'},
                                  ],
                                },
                                'navigationEndpoint': {
                                  'browseEndpoint': {
                                    'browseId': 'FEmusic_home',
                                    'params': 'params_relax',
                                  },
                                },
                              },
                            },
                          ],
                        },
                      },
                      'continuations': [
                        {
                          'nextContinuationData': {
                            'continuation': '4qmFsg_NEXT_HOME_PAGE',
                          },
                        },
                      ],
                      'contents': [
                        {
                          'musicCarouselShelfRenderer': {
                            'numItemsPerColumn': '4',
                            'header': {
                              'musicCarouselShelfBasicHeaderRenderer': {
                                'title': {
                                  'runs': [
                                    {'text': 'Quick picks'},
                                  ],
                                },
                                'strapline': {
                                  'runs': [
                                    {'text': 'Start radio from a song'},
                                  ],
                                },
                              },
                            },
                            'contents': [
                              {
                                'musicResponsiveListItemRenderer': {
                                  'playlistItemData': {
                                    'videoId': 'dQw4w9WgXcQ',
                                  },
                                  'thumbnail': {
                                    'musicThumbnailRenderer': {
                                      'thumbnail': {
                                        'thumbnails': [
                                          {
                                            'url':
                                                'https://lh3.googleusercontent.com/qp1=w544-h544',
                                            'width': 544,
                                            'height': 544,
                                          },
                                        ],
                                      },
                                    },
                                  },
                                  'flexColumns': [
                                    {
                                      'musicResponsiveListItemFlexColumnRenderer':
                                          {
                                        'text': {
                                          'runs': [
                                            {'text': 'Midnight Groove'},
                                          ],
                                        },
                                      },
                                    },
                                    {
                                      'musicResponsiveListItemFlexColumnRenderer':
                                          {
                                        'text': {
                                          'runs': [
                                            {'text': 'The Weeknd'},
                                            {'text': ' • '},
                                            {'text': 'After Hours'},
                                          ],
                                        },
                                      },
                                    },
                                  ],
                                },
                              },
                            ],
                          },
                        },
                        {
                          'musicCarouselShelfRenderer': {
                            'header': {
                              'musicCarouselShelfBasicHeaderRenderer': {
                                'title': {
                                  'runs': [
                                    {'text': 'Featured playlists for you'},
                                  ],
                                },
                              },
                            },
                            'contents': [
                              {
                                'musicTwoRowItemRenderer': {
                                  'title': {
                                    'runs': [
                                      {'text': 'Trending 20 Philippines'},
                                    ],
                                  },
                                  'subtitle': {
                                    'runs': [
                                      {'text': 'YouTube Music'},
                                    ],
                                  },
                                  'aspectRatio':
                                      'MUSIC_TWO_ROW_ITEM_THUMBNAIL_ASPECT_RATIO_SQUARE',
                                  'navigationEndpoint': {
                                    'browseEndpoint': {
                                      'browseId': 'VLOLAK5uy_trending_ph',
                                    },
                                  },
                                  'thumbnailRenderer': {
                                    'musicThumbnailRenderer': {
                                      'thumbnail': {
                                        'thumbnails': [
                                          {
                                            'url':
                                                'https://lh3.googleusercontent.com/pl1=w544-h544',
                                            'width': 544,
                                            'height': 544,
                                          },
                                        ],
                                      },
                                    },
                                  },
                                },
                              },
                              {
                                'musicTwoRowItemRenderer': {
                                  'title': {
                                    'runs': [
                                      {'text': 'Dawn FM'},
                                    ],
                                  },
                                  'subtitle': {
                                    'runs': [
                                      {'text': 'Album • The Weeknd'},
                                    ],
                                  },
                                  'navigationEndpoint': {
                                    'browseEndpoint': {
                                      'browseId': 'MPREb_dawnfm123',
                                    },
                                  },
                                },
                              },
                              {
                                'musicTwoRowItemRenderer': {
                                  'title': {
                                    'runs': [
                                      {'text': 'Live Session Video'},
                                    ],
                                  },
                                  'subtitle': {
                                    'runs': [
                                      {'text': 'Artist Live • 2M views'},
                                    ],
                                  },
                                  'aspectRatio':
                                      'MUSIC_TWO_ROW_ITEM_THUMBNAIL_ASPECT_RATIO_RECTANGLE_16_9',
                                  'navigationEndpoint': {
                                    'watchEndpoint': {
                                      'videoId': '9bZkp7q19f0',
                                    },
                                  },
                                },
                              },
                              {
                                'musicTwoRowItemRenderer': {
                                  'title': {
                                    'runs': [
                                      {'text': 'Daft Punk'},
                                    ],
                                  },
                                  'subtitle': {
                                    'runs': [
                                      {'text': '12M subscribers'},
                                    ],
                                  },
                                  'navigationEndpoint': {
                                    'browseEndpoint': {
                                      'browseId': 'UC_daftpunk123',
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
            ],
          },
        },
      };

      final page = DirectYtMusicClient.parseYtmHomeResponse(payload);
      expect(page.visitorData, 'CgtTESTVISITOR123');
      expect(page.continuationToken, '4qmFsg_NEXT_HOME_PAGE');
      expect(page.chips.map((c) => c.label).toList(), ['Energize', 'Relax']);
      expect(page.shelves.length, 2);

      // Shelf 0: Quick picks 4-row column layout
      final qp = page.shelves[0];
      expect(qp.title, 'Quick picks');
      expect(qp.layout, YtmShelfLayout.quickPicksColumns);
      expect(qp.tracks.length, 1);
      expect(qp.tracks.first.videoId, 'dQw4w9WgXcQ');

      // Shelf 1: Mixed playlist, album, 16:9 video, artist items
      final feat = page.shelves[1];
      expect(feat.layout, YtmShelfLayout.carousel);
      expect(feat.items.length, 4);
      expect(feat.items[0].kind, YtmHomeItemKind.playlist);
      expect(feat.items[0].browseId, 'VLOLAK5uy_trending_ph');
      expect(feat.items[1].kind, YtmHomeItemKind.album);
      expect(feat.items[1].browseId, 'MPREb_dawnfm123');
      expect(feat.items[2].kind, YtmHomeItemKind.video);
      expect(feat.items[2].isLandscape, isTrue);
      expect(feat.items[2].videoId, '9bZkp7q19f0');
      expect(feat.items[3].kind, YtmHomeItemKind.artist);
      expect(feat.items[3].browseId, 'UC_daftpunk123');
    });

    test('parses sectionListContinuation page 2 payload cleanly', () {
      final contPayload = <String, dynamic>{
        'continuationContents': {
          'sectionListContinuation': {
            'continuations': [
              {
                'nextContinuationData': {
                  'continuation': '4qmFsg_PAGE_3',
                },
              },
            ],
            'contents': [
              {
                'musicCarouselShelfRenderer': {
                  'header': {
                    'musicCarouselShelfBasicHeaderRenderer': {
                      'title': {
                        'runs': [
                          {'text': 'New releases'},
                        ],
                      },
                    },
                  },
                  'contents': [
                    {
                      'musicTwoRowItemRenderer': {
                        'title': {
                          'runs': [
                            {'text': 'Fresh Album'},
                          ],
                        },
                        'subtitle': {
                          'runs': [
                            {'text': 'Album • New Artist'},
                          ],
                        },
                        'navigationEndpoint': {
                          'browseEndpoint': {'browseId': 'MPREb_fresh1'},
                        },
                      },
                    },
                  ],
                },
              },
            ],
          },
        },
      };

      final page2 = DirectYtMusicClient.parseYtmHomeResponse(contPayload);
      expect(page2.continuationToken, '4qmFsg_PAGE_3');
      expect(page2.shelves.length, 1);
      expect(page2.shelves.first.title, 'New releases');
      expect(page2.shelves.first.items.first.kind, YtmHomeItemKind.album);
    });

    test('PulseFeedData cache JSON round-trips ytmHomeChips, rich items, and shelf layout', () {
      const feed = PulseFeedData(
        ytmHomeChips: [
          YtmHomeChip(label: 'Energize', params: 'p_energize'),
          YtmHomeChip(label: 'Focus', params: 'p_focus'),
        ],
        ytmShelves: [
          MusicShelf(
            title: 'Featured playlists for you',
            subtitle: '',
            tracks: [],
            items: [
              YtmHomeCardItem(
                id: 'VLPL_1',
                title: 'Trending 20',
                subtitle: 'YouTube Music',
                artworkUrl: 'https://lh3.googleusercontent.com/t20=w544-h544',
                kind: YtmHomeItemKind.playlist,
                browseId: 'VLPL_1',
              ),
            ],
          ),
        ],
        soundCloudTrending: [],
        serverVaultTracks: [],
        isFromLiveServer: true,
      );

      final cached = PulseFeedData.tryFromCacheJson(feed.toCacheJson());
      expect(cached, isNotNull);
      expect(cached!.ytmHomeChips.length, 2);
      expect(cached.ytmHomeChips.first.label, 'Energize');
      expect(cached.ytmShelves.length, 1);
      expect(cached.ytmShelves.first.items.first.browseId, 'VLPL_1');
      expect(cached.ytmShelves.first.items.first.kind, YtmHomeItemKind.playlist);
    });
  });

  group('PulseScreen upgraded YT Music Home UI', () {
    testWidgets(
      'displays live YTM mood chips, switches to mood chip shelves, and opens playlist collection sheet',
      (WidgetTester tester) async {
        const song1 = MediaTrack(
          id: 'ytm_song1',
          videoId: 'dQw4w9WgXcQ',
          title: 'Starboy',
          artist: 'The Weeknd',
          provider: TrackProvider.ytmusic,
          durationSec: 230,
        );
        const playlistTrack = MediaTrack(
          id: 'ytm_pl_track1',
          videoId: '9bZkp7q19f0',
          title: 'Trending Anthem',
          artist: 'Chart Artist',
          provider: TrackProvider.ytmusic,
          durationSec: 205,
        );

        const initialFeed = PulseFeedData(
          ytmHomeChips: [
            YtmHomeChip(label: 'Energize', params: 'p_energize'),
            YtmHomeChip(label: 'Relax', params: 'p_relax'),
          ],
          ytmShelves: [
            MusicShelf(
              title: 'Quick picks',
              subtitle: 'Start radio from a song',
              tracks: [song1],
              layout: YtmShelfLayout.quickPicksColumns,
            ),
            MusicShelf(
              title: 'Featured playlists for you',
              subtitle: '',
              tracks: [],
              items: [
                YtmHomeCardItem(
                  id: 'VLPL_trend',
                  title: 'Trending 20 Philippines',
                  subtitle: 'YouTube Music',
                  artworkUrl: '',
                  kind: YtmHomeItemKind.playlist,
                  browseId: 'VLPL_trend',
                ),
              ],
            ),
          ],
          soundCloudTrending: [],
          serverVaultTracks: [],
          isFromLiveServer: true,
          source: PreferredSoundSource.ytMusic,
        );

        final stubClient = _StubYtmHomeClient(
          moodPages: const {
            'p_energize': YtmHomeFeedPage(
              shelves: [
                MusicShelf(
                  title: 'Power boost',
                  subtitle: 'BOOSTING YOUR ENERGY',
                  tracks: [song1],
                  items: [
                    YtmHomeCardItem(
                      id: 'VLRD_power1',
                      title: 'Dance Pop Bangers',
                      subtitle: 'YouTube Music',
                      artworkUrl: '',
                      kind: YtmHomeItemKind.playlist,
                      browseId: 'VLRD_power1',
                    ),
                  ],
                ),
              ],
            ),
          },
          browseTracks: const {
            'VLPL_trend': [playlistTrack],
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              directYtMusicClientProvider.overrideWithValue(stubClient),
              pulseFeedProvider.overrideWith((ref) async => initialFeed),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: PulseScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Real YouTube Music mood chips appear in the top rail
        expect(find.byKey(const Key('ytm_chip_energize')), findsOneWidget);
        expect(find.byKey(const Key('ytm_chip_relax')), findsOneWidget);

        // 2. Tap Energize chip -> loads exact mood feed ("Power boost")
        await tester.tap(find.byKey(const Key('ytm_chip_energize')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ytm_mood_chip_results_header')), findsOneWidget);
        expect(find.text('Power boost'), findsOneWidget);
        expect(find.text('Dance Pop Bangers'), findsOneWidget);

        // 3. Tap All -> returns to main Home feed
        await tester.tap(find.byKey(const Key('ytm_mood_chip_clear_button')));
        await tester.pumpAndSettle();

        // 4. Scroll to Featured playlists for you and tap Trending 20 Philippines
        final verticalScroll = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        );
        await tester.scrollUntilVisible(
          find.text('Trending 20 Philippines'),
          200,
          scrollable: verticalScroll,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Trending 20 Philippines'));
        await tester.pumpAndSettle();

        // Collection sheet opens and shows tracks fetched via fetchBrowseTracks
        expect(find.text('Trending Anthem'), findsOneWidget);
        expect(find.text('Play all'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    test('DirectYtMusicClient.parseArtistChannelResponse extracts Show All songs endpoint and all discography shelves', () {
      final payload = <String, dynamic>{
        'header': {
          'musicImmersiveHeaderRenderer': {
            'title': {
              'runs': [
                {'text': 'The Weeknd'},
              ],
            },
            'description': {
              'runs': [
                {'text': 'Canadian singer-songwriter.'},
              ],
            },
            'subscriptionButton': {
              'subscribeButtonRenderer': {
                'subscriberCountText': {
                  'runs': [
                    {'text': '40.5M'},
                  ],
                },
              },
            },
            'thumbnail': {
              'musicThumbnailRenderer': {
                'thumbnail': {
                  'thumbnails': [
                    {'url': 'https://lh3.googleusercontent.com/weeknd_hero=w800'},
                  ],
                },
              },
            },
          },
        },
        'contents': {
          'singleColumnBrowseResultsRenderer': {
            'tabs': [
              {
                'tabRenderer': {
                  'content': {
                    'sectionListRenderer': {
                      'contents': [
                        {
                          'musicShelfRenderer': {
                            'title': {
                              'runs': [
                                {'text': 'Top songs'},
                              ],
                            },
                            'contents': List.generate(
                              5,
                              (i) => {
                                'musicResponsiveListItemRenderer': {
                                  'overlay': {
                                    'musicItemThumbnailOverlayRenderer': {
                                      'content': {
                                        'musicPlayButtonRenderer': {
                                          'playNavigationEndpoint': {
                                            'watchEndpoint': {
                                              'videoId': 'vid_song_0$i',
                                            },
                                          },
                                        },
                                      },
                                    },
                                  },
                                  'flexColumns': [
                                    {
                                      'musicResponsiveListItemFlexColumnRenderer': {
                                        'text': {
                                          'runs': [
                                            {'text': 'Hit Song ${i + 1}'},
                                          ],
                                        },
                                      },
                                    },
                                    {
                                      'musicResponsiveListItemFlexColumnRenderer': {
                                        'text': {
                                          'runs': [
                                            {'text': 'The Weeknd'},
                                          ],
                                        },
                                      },
                                    },
                                  ],
                                },
                              },
                            ),
                            'bottomEndpoint': {
                              'browseEndpoint': {
                                'browseId': 'VLOLAK5uy_all_songs',
                                'params': 'ggMCCAI%3D',
                              },
                            },
                          },
                        },
                        {
                          'musicCarouselShelfRenderer': {
                            'header': {
                              'musicCarouselShelfBasicHeaderRenderer': {
                                'title': {
                                  'runs': [
                                    {'text': 'Albums'},
                                  ],
                                },
                                'moreContentButton': {
                                  'buttonRenderer': {
                                    'navigationEndpoint': {
                                      'browseEndpoint': {
                                        'browseId': 'MPADUClYV6hHlupm_S_ObS1W-DYw',
                                        'params': 'ggMIegYIARoCAQI%3D',
                                      },
                                    },
                                  },
                                },
                              },
                            },
                            'contents': [
                              {
                                'musicTwoRowItemRenderer': {
                                  'title': {
                                    'runs': [
                                      {'text': 'After Hours'},
                                    ],
                                  },
                                  'subtitle': {
                                    'runs': [
                                      {'text': 'Album • 2020'},
                                    ],
                                  },
                                  'navigationEndpoint': {
                                    'browseEndpoint': {
                                      'browseId': 'MPREb_after_hours',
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
            ],
          },
        },
      };

      final parsed = DirectYtMusicClient.parseArtistChannelResponse(
        payload,
        browseId: 'UClYV6hHlupm_S_ObS1W-DYw',
      );
      expect(parsed.name, 'The Weeknd');
      expect(parsed.subscribersText, '40.5M');
      expect(parsed.topSongs.length, 5);
      expect(parsed.songsBrowseId, 'VLOLAK5uy_all_songs');
      expect(parsed.songsParams, 'ggMCCAI%3D');
      expect(parsed.hasMoreSongs, isTrue);
      expect(parsed.shelves.length, 1);
      expect(parsed.shelves.first.title, 'Albums');
      expect(parsed.shelves.first.albums.first.browseId, 'MPREb_after_hours');
      expect(
        parsed.shelves.first.moreBrowseId,
        'MPADUClYV6hHlupm_S_ObS1W-DYw',
      );
    });

    testWidgets(
      'PulseScreen renders album-only YTM shelves without IntegerDivisionByZeroException in Speed Dial',
      (WidgetTester tester) async {
        const albumOnlyFeed = PulseFeedData(
          ytmShelves: [
            MusicShelf(
              title: 'New releases',
              subtitle: '',
              tracks: [],
              items: [
                YtmHomeCardItem(
                  id: 'album_1',
                  title: 'About Life',
                  subtitle: 'EP • Artist',
                  artworkUrl: '',
                  kind: YtmHomeItemKind.album,
                  browseId: 'MPREb_about_life',
                ),
              ],
            ),
          ],
          soundCloudTrending: [],
          soundCloudShelves: [],
          serverVaultTracks: [],
          isFromLiveServer: true,
          ytmHomeChips: [
            YtmHomeChip(label: 'Energize', params: 'params_energize'),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              pulseFeedProvider.overrideWith((ref) async => albumOnlyFeed),
              directYtMusicClientProvider.overrideWithValue(
                _StubYtmHomeClient(moodPages: const {}, browseTracks: const {}),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(body: PulseScreen()),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('New releases'), findsOneWidget);
        expect(find.text('About Life'), findsOneWidget);
        expect(find.byKey(const Key('home_speed_dial_grid')), findsNothing);
      },
    );

    testWidgets(
      'Offline shelves (Quick picks, Lossless masters, More from artist) render localCoverPath artwork',
      (tester) async {
        final tmpDir = Directory.systemTemp.createTempSync('skift_cover_');
        addTearDown(() async {
          if (await tmpDir.exists()) {
            await tmpDir.delete(recursive: true);
          }
        });
        final coverFile = File('${tmpDir.path}/ghost_cover.png');
        // Minimal valid 1x1 PNG
        coverFile.writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
          ),
        );

        final localTracks = <MediaTrack>[
          MediaTrack(
            id: 'local_1',
            title: 'Ghost',
            artist: 'Justin Bieber',
            album: 'Justice',
            provider: TrackProvider.local,
            durationSec: 153,
            artworkUrl: '',
            localFilePath: '${tmpDir.path}/ghost.flac',
            localCoverPath: coverFile.path,
            isLosslessAvailable: true,
          ),
          MediaTrack(
            id: 'local_2',
            title: 'Peaches',
            artist: 'Justin Bieber',
            album: 'Justice',
            provider: TrackProvider.local,
            durationSec: 198,
            artworkUrl: '',
            localFilePath: '${tmpDir.path}/peaches.mp3',
            localCoverPath: coverFile.path,
          ),
        ];

        final offlineFeed = PulseScreen.buildOfflineLocalFeed(localTracks);
        expect(offlineFeed.ytmShelves.length, 3);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: ListView(
                  children: [
                    for (final shelf in offlineFeed.ytmShelves)
                      YtmHomeShelfSection(
                        shelf: shelf,
                        activeTrackId: null,
                        onPlayTrack: (_, __) {},
                        onOpenCollection: (_) {},
                        onTrackMore: (_, __) {},
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Quick picks'), findsOneWidget);
        expect(find.text('Lossless masters'), findsOneWidget);
        expect(find.text('More from Justin Bieber'), findsOneWidget);

        // Quick picks (2) + Lossless masters (1) + More from Justin Bieber (2) = 5 local FileImages
        final fileImages = tester
            .widgetList<Image>(find.byType(Image))
            .where((img) {
              final image = img.image;
              final source = image is ResizeImage ? image.imageProvider : image;
              return source is FileImage && source.file.path == coverFile.path;
            })
            .toList();
        expect(fileImages.length, 5);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
