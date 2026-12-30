import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/taste/user_taste_profiler.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaTrack _ytTrack(
  String vid,
  String title,
  String artist, {
  int durationSec = 210,
}) {
  return MediaTrack(
    id: 'ytm_$vid',
    videoId: vid,
    title: title,
    artist: artist,
    provider: TrackProvider.ytmusic,
    durationSec: durationSec,
  );
}

class _StatefulRadioTestClient extends DirectYtMusicClient {
  int searchCalls = 0;
  int continuationCalls = 0;
  final List<String> tunedParamsSeen = [];

  @override
  Future<YtmRadioPage> fetchRadioSession({
    String videoId = '',
    String? playlistId,
    String? params,
    String? continuationToken,
    String? visitorData,
    bool forceRefresh = false,
  }) async {
    if ((continuationToken ?? '').isNotEmpty) {
      continuationCalls++;
      return YtmRadioPage(
        tracks: [
          _ytTrack('contTrack01', 'Continuation Hit 1', 'Artist C'),
          _ytTrack('contTrack02', 'Continuation Hit 2', 'Artist D'),
        ],
        continuationToken: 'TOK_PAGE_3',
        playlistId: playlistId ?? 'RDAMVM$videoId',
        visitorData: visitorData ?? 'VD_SESSION_1',
      );
    }
    if ((params ?? '').isNotEmpty && (playlistId ?? '').startsWith('RDAT')) {
      tunedParamsSeen.add('${playlistId!}|${params!}');
      return YtmRadioPage(
        tracks: [
          _ytTrack('discTrack01', 'Deep Discovery Cut', 'Fresh Artist'),
          _ytTrack('discTrack02', 'Hidden Gem', 'Indie Synth'),
        ],
        continuationToken: 'TOK_TUNED_2',
        playlistId: playlistId,
        visitorData: visitorData ?? 'VD_SESSION_1',
      );
    }
    return YtmRadioPage(
      tracks: [
        _ytTrack('radTrack001', 'Radio Track 1', 'Artist A'),
        _ytTrack('radTrack002', 'Radio Track 2', 'Artist B'),
        _ytTrack('radTrack003', 'Radio Track 3', 'Artist C'),
        _ytTrack('radTrack004', 'Radio Track 4', 'Artist D'),
      ],
      continuationToken: 'TOK_PAGE_2',
      playlistId: 'RDAMVM$videoId',
      relatedBrowseId: 'MPTRt_TEST',
      tunerChips: const [
        YtmRadioTunerChip(label: 'All', isSelected: true),
        YtmRadioTunerChip(
          label: 'Discover',
          playlistId: 'RDATdisc1234',
          params: 'ggU4DiscoverParams',
        ),
      ],
      visitorData: 'VD_SESSION_1',
    );
  }

  @override
  Future<List<MediaTrack>> fetchRelatedTabTracks(
    String relatedBrowseId, {
    String excludeVideoId = '',
    String? visitorData,
    int limit = 25,
  }) async {
    return [
      _ytTrack('relTrack001', 'You Might Also Like 1', 'Artist E'),
    ];
  }

  @override
  Future<List<MediaTrack>> search(
    String query, {
    String filter = 'songs',
    int limit = 20,
  }) async {
    searchCalls++;
    return [_ytTrack('searchSpam1', 'Search Spam Cover', 'Random Cover')];
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('DirectYtMusicClient.parseRadioResponse (1:1 YTM parity)', () {
    test(
      'keeps only primaryRenderer from playlistPanelVideoWrapperRenderer, parses tuner chips, continuation, automix, and MPTRt_',
      () {
        final payload = <String, dynamic>{
          'responseContext': {'visitorData': 'CgtVISITOR_RADIO_1'},
          'contents': {
            'singleColumnMusicWatchNextResultsRenderer': {
              'tabbedRenderer': {
                'watchNextTabbedResultsRenderer': {
                  'tabs': [
                    {
                      'tabRenderer': {
                        'title': 'Up next',
                        'content': {
                          'musicQueueRenderer': {
                            'subHeaderChipCloud': {
                              'chipCloudRenderer': {
                                'chips': [
                                  {
                                    'chipCloudChipRenderer': {
                                      'text': {
                                        'runs': [
                                          {'text': 'All'},
                                        ],
                                      },
                                      'isSelected': true,
                                    },
                                  },
                                  {
                                    'chipCloudChipRenderer': {
                                      'text': {
                                        'runs': [
                                          {'text': 'Discover'},
                                        ],
                                      },
                                      'isSelected': false,
                                      'navigationEndpoint': {
                                        'queueUpdateCommand': {
                                          'fetchContentsCommand': {
                                            'watchEndpoint': {
                                              'playlistId': 'RDATdisc001',
                                              'params': 'ggU4DiscParam',
                                            },
                                          },
                                        },
                                      },
                                    },
                                  },
                                ],
                              },
                            },
                            'content': {
                              'playlistPanelRenderer': {
                                'playlistId': 'RDAMVMseed0000001',
                                'continuations': [
                                  {
                                    'nextRadioContinuationData': {
                                      'continuation': 'NEXT_RADIO_TOK_99',
                                    },
                                  },
                                ],
                                'contents': [
                                  {
                                    'playlistPanelVideoWrapperRenderer': {
                                      'primaryRenderer': {
                                        'playlistPanelVideoRenderer': {
                                          'videoId': 'songPrim001',
                                          'title': {
                                            'runs': [
                                              {'text': 'Save Your Tears'},
                                            ],
                                          },
                                          'shortBylineText': {
                                            'runs': [
                                              {'text': 'The Weeknd'},
                                            ],
                                          },
                                          'lengthText': {
                                            'runs': [
                                              {'text': '3:35'},
                                            ],
                                          },
                                        },
                                      },
                                      'counterpart': [
                                        {
                                          'counterpartRenderer': {
                                            'playlistPanelVideoRenderer': {
                                              'videoId': 'vidCounter1',
                                              'title': {
                                                'runs': [
                                                  {
                                                    'text':
                                                        'Save Your Tears (Official Video)',
                                                  },
                                                ],
                                              },
                                              'shortBylineText': {
                                                'runs': [
                                                  {'text': 'The Weeknd'},
                                                ],
                                              },
                                            },
                                          },
                                        },
                                      ],
                                    },
                                  },
                                  {
                                    'playlistPanelVideoRenderer': {
                                      'videoId': 'directSong2',
                                      'title': {
                                        'runs': [
                                          {'text': 'Starboy'},
                                        ],
                                      },
                                      'shortBylineText': {
                                        'runs': [
                                          {'text': 'The Weeknd'},
                                        ],
                                      },
                                      'lengthText': {
                                        'runs': [
                                          {'text': '3:50'},
                                        ],
                                      },
                                    },
                                  },
                                  {
                                    'automixPreviewVideoRenderer': {
                                      'content': {
                                        'automixPlaylistVideoRenderer': {
                                          'navigationEndpoint': {
                                            'watchPlaylistEndpoint': {
                                              'playlistId': 'RDAMPLmix123',
                                              'params': 'OAE%3D',
                                            },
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
                      },
                    },
                    {
                      'tabRenderer': {
                        'title': 'Related',
                        'endpoint': {
                          'browseEndpoint': {'browseId': 'MPTRt_ABC123'},
                        },
                      },
                    },
                  ],
                },
              },
            },
          },
        };

        final page = DirectYtMusicClient.parseRadioResponse(
          payload,
          seedVideoId: 'seed0000001',
        );

        expect(page.tracks.map((t) => t.videoId).toList(), [
          'songPrim001',
          'directSong2',
        ]);
        expect(page.tracks.any((t) => t.videoId == 'vidCounter1'), isFalse);
        expect(page.continuationToken, 'NEXT_RADIO_TOK_99');
        expect(page.playlistId, 'RDAMVMseed0000001');
        expect(page.relatedBrowseId, 'MPTRt_ABC123');
        expect(page.automixPlaylistId, 'RDAMPLmix123');
        expect(page.automixParams, 'OAE%3D');
        expect(page.visitorData, 'CgtVISITOR_RADIO_1');
        expect(page.tunerChips.length, 2);
        expect(page.tunerChips[1].label, 'Discover');
        expect(page.tunerChips[1].playlistId, 'RDATdisc001');
        expect(page.tunerChips[1].params, 'ggU4DiscParam');
      },
    );

    test(
      'parseRelatedTabResponse prioritizes "You might also like" and excludes "Other performances"',
      () {
        final relJson = <String, dynamic>{
          'contents': {
            'sectionListRenderer': {
              'contents': [
                {
                  'musicCarouselShelfRenderer': {
                    'header': {
                      'musicCarouselShelfBasicHeaderRenderer': {
                        'title': {
                          'runs': [
                            {'text': 'Other performances'},
                          ],
                        },
                      },
                    },
                    'contents': [
                      {
                        'musicResponsiveListItemRenderer': {
                          'playlistItemData': {'videoId': 'liveCover01'},
                          'flexColumns': [
                            {
                              'musicResponsiveListItemFlexColumnRenderer': {
                                'text': {
                                  'runs': [
                                    {'text': 'Blinding Lights (Live Cover)'},
                                  ],
                                },
                              },
                            },
                            {
                              'musicResponsiveListItemFlexColumnRenderer': {
                                'text': {
                                  'runs': [
                                    {'text': 'Cover Band'},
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
                            {'text': 'You might also like'},
                          ],
                        },
                      },
                    },
                    'contents': [
                      {
                        'musicResponsiveListItemRenderer': {
                          'playlistItemData': {'videoId': 'neuralRec01'},
                          'flexColumns': [
                            {
                              'musicResponsiveListItemFlexColumnRenderer': {
                                'text': {
                                  'runs': [
                                    {'text': 'Take My Breath'},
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
                    ],
                  },
                },
              ],
            },
          },
        };

        final tracks = DirectYtMusicClient.parseRelatedTabResponse(relJson);
        expect(tracks.map((t) => t.videoId).toList(), ['neuralRec01']);
      },
    );
  });

  group('Search suggestions parser (playlists + history + exact order)', () {
    test('separates playlists from songs and preserves keyword order', () {
      final parsed = DirectYtMusicClient.parseSearchSuggestionsResponse(
        const {
          'contents': [
            {
              'searchSuggestionsSectionRenderer': {
                'contents': [
                  {
                    'historySuggestionRenderer': {
                      'suggestion': {
                        'runs': [
                          {'text': 'the weeknd after hours'},
                        ],
                      },
                    },
                  },
                  {
                    'searchSuggestionRenderer': {
                      'suggestion': {
                        'runs': [
                          {'text': 'the weeknd'},
                        ],
                      },
                    },
                  },
                  {
                    'searchSuggestionRenderer': {
                      'suggestion': {
                        'runs': [
                          {'text': 'the weeknd concert playlist'},
                        ],
                      },
                    },
                  },
                ],
              },
            },
            {
              'searchSuggestionsSectionRenderer': {
                'contents': [
                  {
                    'musicResponsiveListItemRenderer': {
                      'navigationEndpoint': {
                        'browseEndpoint': {
                          'browseId': 'VLPL12345',
                          'browseEndpointContextSupportedConfigs': {
                            'browseEndpointContextMusicConfig': {
                              'pageType': 'MUSIC_PAGE_TYPE_PLAYLIST',
                            },
                          },
                        },
                      },
                      'flexColumns': [
                        {
                          'musicResponsiveListItemFlexColumnRenderer': {
                            'text': {
                              'runs': [
                                {'text': 'WEEKND 2026 tour setlist'},
                              ],
                            },
                          },
                        },
                        {
                          'musicResponsiveListItemFlexColumnRenderer': {
                            'text': {
                              'runs': [
                                {'text': 'Playlist • Olivia • 1.1M views'},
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
          ],
        },
        query: 'the weekn',
      );

      expect(parsed.keywords, [
        'the weeknd after hours',
        'the weeknd',
        'the weeknd concert playlist',
      ]);
      expect(parsed.topPlaylists.length, 1);
      expect(parsed.topPlaylists.first.browseId, 'VLPL12345');
      expect(parsed.topSongs, isEmpty);
    });
  });

  group('Behavioral UserTasteProfiler & Multi-Seed Neural Home Ranking', () {
    test(
      'suppresses repeatedly skipped tracks, preserves liked seeds, and picks artist-diverse seeds',
      () {
        final now = DateTime.now().millisecondsSinceEpoch;
        final profile = UserTasteProfiler.buildProfile(
          nowMs: now,
          history: [
            ListeningHistoryEntry(
              trackId: 'ytm_skipTrack01',
              videoId: 'skipTrack01',
              title: 'Skipped Song',
              artist: 'Random Artist',
              playedAtMs: now - 1000,
              playCount: 2,
              completedCount: 0,
              skipCount: 2,
            ),
            ListeningHistoryEntry(
              trackId: 'ytm_garrixOne01',
              videoId: 'garrixOne01',
              title: 'Animals',
              artist: 'Martin Garrix',
              playedAtMs: now - 2000,
              playCount: 6,
              completedCount: 6,
            ),
            ListeningHistoryEntry(
              trackId: 'ytm_garrixTwo02',
              videoId: 'garrixTwo02',
              title: 'High On Life',
              artist: 'Martin Garrix',
              playedAtMs: now - 3000,
              playCount: 5,
              completedCount: 5,
            ),
            ListeningHistoryEntry(
              trackId: 'ytm_kygoSeed001',
              videoId: 'kygoSeed001',
              title: 'Firestone',
              artist: 'Kygo',
              playedAtMs: now - 4000,
              playCount: 4,
              completedCount: 4,
            ),
          ],
          likedTracks: [
            ListeningHistoryEntry(
              trackId: 'ytm_likedSeed01',
              videoId: 'likedSeed01',
              title: 'Blinding Lights',
              artist: 'The Weeknd',
              playedAtMs: now - 5000,
            ),
          ],
        );

        expect(profile.suppressedVideoIds, contains('skipTrack01'));
        expect(profile.seeds, isNot(contains('skipTrack01')));
        expect(profile.seeds, contains('likedSeed01'));
        expect(profile.seeds, contains('garrixOne01'));
        expect(profile.seeds, contains('kygoSeed001'));
        // Artist diversity places distinct primary artists ahead of a 2nd track by Martin Garrix
        final idxGarrix1 = profile.seeds.indexOf('garrixOne01');
        final idxKygo = profile.seeds.indexOf('kygoSeed001');
        final idxGarrix2 = profile.seeds.indexOf('garrixTwo02');
        expect(idxGarrix1, lessThan(idxGarrix2));
        expect(idxKygo, lessThan(idxGarrix2));
      },
    );

    test(
      'rankMultiSeedRecommendations lifts multi-seed consensus tracks, filters suppressed tracks, and enforces artist diversity',
      () {
        final consensus = _ytTrack('consensus01', 'Consensus Anthem', 'Avicii');
        final singleTop = _ytTrack('singleTop01', 'Single Seed #1', 'Kygo');
        final sameArtist1 = _ytTrack('sameArt0001', 'Track A1', 'Martin Garrix');
        final sameArtist2 = _ytTrack('sameArt0002', 'Track A2', 'Martin Garrix');
        final sameArtist3 = _ytTrack('sameArt0003', 'Track A3', 'Martin Garrix');
        final suppressed = _ytTrack('suppressed1', 'Annoying Song', 'Bad Artist');

        const profile = UserTasteProfile(
          suppressedVideoIds: {'suppressed1'},
          artistAffinity: {'martin garrix': 5.0},
        );

        final ranked = DirectYtMusicClient.rankMultiSeedRecommendations(
          seedRadios: [
            (
              seed: const WeightedTasteSeed(videoId: 'seedA000001', weight: 3.5),
              radioTracks: [
                suppressed,
                sameArtist1,
                sameArtist2,
                sameArtist3,
                consensus,
              ],
            ),
            (
              seed: const WeightedTasteSeed(videoId: 'seedB000002', weight: 3.2),
              radioTracks: [
                singleTop,
                consensus,
              ],
            ),
            (
              seed: const WeightedTasteSeed(videoId: 'seedC000003', weight: 3.0),
              radioTracks: [
                consensus,
              ],
            ),
          ],
          profile: profile,
          maxResults: 6,
          maxPerArtist: 2,
        );

        expect(ranked.any((t) => t.videoId == 'suppressed1'), isFalse);
        expect(ranked.first.videoId, 'consensus01');
        final garrixCount = ranked
            .where((t) => t.artist.toLowerCase() == 'martin garrix')
            .length;
        expect(garrixCount, lessThanOrEqualTo(2));
      },
    );
  });

  group('SkiftAudioController stateful YTM radio & tuner chips', () {
    test(
      'uses active radio continuation instead of generic text search and supports tuneYtMusicRadio',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final fakeClient = _StatefulRadioTestClient();
        final controller = SkiftAudioController(
          readConfig: SkiftAppConfig.initial,
          readFx: AudioFxState.new,
          ytMusicClient: fakeClient,
          soundCloudClient: DirectSoundCloudClient(),
          autoHydrateLastPlayed: false,
          audioPlayer: AudioPlayer(),
        );
        addTearDown(controller.dispose);

        final seed = _ytTrack('seedMain001', 'Blinding Lights', 'The Weeknd');
        controller.state = controller.state.copyWith(
          currentTrack: seed,
          queue: [seed],
          queueIndex: 0,
        );

        final related = await controller.loadRelatedForTrack(seed);
        // 4 from page 1 + 2 from continuation hop + 1 from MPTRt_ related tab
        expect(related.length, 7);
        expect(fakeClient.continuationCalls, greaterThanOrEqualTo(1));
        expect(fakeClient.searchCalls, 0);
        expect(controller.state.radioTunerChips.length, 2);

        // Tune to "Discover" chip
        final discoverChip = controller.state.radioTunerChips[1];
        await controller.tuneYtMusicRadio(discoverChip);
        expect(fakeClient.tunedParamsSeen, ['RDATdisc1234|ggU4DiscoverParams']);
        expect(controller.state.activeRadioTunerLabel, 'Discover');
        expect(
          controller.state.queue.map((t) => t.videoId).toList(),
          ['seedMain001', 'discTrack01', 'discTrack02'],
        );
      },
    );
  });
}
