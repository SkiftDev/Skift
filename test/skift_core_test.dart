import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/next_track_audio_cache.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/local/local_track_parser.dart';
import 'package:skift_app/core/local/private_cover_vault.dart';
import 'package:skift_app/core/models/artwork_url_resolver.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/radio_station.dart';
import 'package:skift_app/core/network/direct_lyrics_client.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/taste/user_taste_profiler.dart';

void main() {
  group('LyricsDocument.parseLrc', () {
    test('parses sorted millisecond timestamps and finds active line', () {
      const sample = '''
[00:12.50] Second line
[00:02.05] First line
[00:25.125] Third line
''';
      final lines = LyricsDocument.parseLrc(sample);
      expect(lines.length, 3);
      expect(lines[0].text, 'First line');
      expect(lines[0].timestamp, const Duration(seconds: 2, milliseconds: 50));
      expect(lines[1].text, 'Second line');
      expect(lines[2].timestamp, const Duration(seconds: 25, milliseconds: 125));

      final doc = LyricsDocument(
        found: true,
        source: 'lrclib',
        syncedLines: lines,
        plainLyrics: '',
      );
      expect(doc.activeIndexAt(const Duration(seconds: 1)), -1);
      expect(doc.activeIndexAt(const Duration(seconds: 3)), 0);
      expect(doc.activeIndexAt(const Duration(seconds: 14)), 1);
      expect(doc.activeIndexAt(const Duration(seconds: 30)), 2);
    });
  });

  group('MediaTrack DTO mapping', () {
    test('resolves YouTube Music stream URL with quality parameter', () {
      final track = MediaTrack.fromYtmJson(const {
        'id': 'ytm_dQw4w9WgXcQ',
        'videoId': 'dQw4w9WgXcQ',
        'title': 'Midnight Track',
        'artist': 'Kairo',
        'durationSec': 210,
      });

      final url = track.resolvePlaybackUrl(
        'http://10.0.2.2/Larrbi-App/Larrbi%20Web',
        quality: 'lossless',
      );
      expect(url, contains('api.php?action=yt_stream'));
      expect(url, contains('v=dQw4w9WgXcQ'));
      expect(url, contains('quality=lossless'));
    });

    test('prefers the direct station URL over a proxy for live playback', () {
      final station = RadioStation.fromJson(const {
        'uuid': 'abc-123-uuid',
        'name': 'Wish 107.5',
        'streamUrl': 'http://example.com/live.aac',
        'proxyUrl': 'api.php?action=radio_stream&uuid=abc-123-uuid',
        'country': 'Philippines',
        'countryCode': 'PH',
        'codec': 'AAC',
        'bitrate': 128,
        'tags': ['OPM', 'Pop'],
      });

      final media = station.toMediaTrack('https://larrbi.example');
      expect(media.isLive, isTrue);
      expect(
        media.directStreamUrl,
        'http://example.com/live.aac',
      );
    });
  });

  group('DirectYtMusicClient parsers', () {
    test('parses durations, InnerTube responsive items, and upgrades thumbnails', () {
      expect(DirectYtMusicClient.parseDurationText('3:45'), 225);
      expect(DirectYtMusicClient.parseDurationText('1:02:05'), 3725);
      expect(DirectYtMusicClient.parseDurationText('invalid'), 0);

      final item = <String, dynamic>{
        'playlistItemData': {'videoId': 'dQw4w9WgXcQ'},
        'thumbnail': {
          'musicThumbnailRenderer': {
            'thumbnail': {
              'thumbnails': [
                {
                  'url': 'https://lh3.googleusercontent.com/abc=w60-h60-l90-rj',
                  'width': 60,
                },
                {
                  'url': 'https://lh3.googleusercontent.com/abc=w120-h120-l90-rj',
                  'width': 120,
                },
              ],
            },
          },
        },
        'flexColumns': [
          {
            'musicResponsiveListItemFlexColumnRenderer': {
              'text': {
                'runs': [
                  {'text': 'Blinding Lights'},
                ],
              },
            },
          },
          {
            'musicResponsiveListItemFlexColumnRenderer': {
              'text': {
                'runs': [
                  {
                    'text': 'The Weeknd',
                    'navigationEndpoint': {
                      'browseEndpoint': {
                        'browseEndpointContextSupportedConfigs': {
                          'browseEndpointContextMusicConfig': {
                            'pageType': 'MUSIC_PAGE_TYPE_ARTIST',
                          },
                        },
                      },
                    },
                  },
                  {'text': ' • '},
                  {'text': '3:20'},
                ],
              },
            },
          },
        ],
      };

      final track = DirectYtMusicClient.parseResponsiveItem(item);
      expect(track, isNotNull);
      expect(track!.videoId, 'dQw4w9WgXcQ');
      expect(track.title, 'Blinding Lights');
      expect(track.artist, 'The Weeknd');
      expect(track.durationSec, 200);
      expect(track.artworkUrl, endsWith('=w1200-h1200-l95-rj'));
    });

    test('ArtworkUrlResolver upgrades low-res YouTube, Google, SoundCloud, iTunes, and Deezer covers', () {
      // YouTube video thumbnail with ?sqp= tiny downscaler -> maxresdefault -> sddefault -> hqdefault
      final ytCandidates = ArtworkUrlResolver.candidatesFor(
        'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg?sqp=-oaymwEjCPYBEIoBSFryq4qpAxUIARUAAAAAGAElAADIQj0AgKJDeAE=&rs=AOn4CLAbc',
      );
      expect(
        ytCandidates.take(3).toList(),
        const [
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg',
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/sddefault.jpg',
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
        ],
      );

      // Google CDN =s120 and yt3.ggpht.com
      expect(
        ArtworkUrlResolver.upgradePrimary(
          'https://yt3.ggpht.com/abc=s120-c-k-c0x00ffffff-no-rj',
        ),
        'https://yt3.ggpht.com/abc=w1200-h1200-l95-rj',
      );

      // SoundCloud 100x100 -large. and -t120x120.
      expect(
        ArtworkUrlResolver.upgradePrimary(
          'https://i1.sndcdn.com/artworks-xyz-t120x120.jpg',
        ),
        'https://i1.sndcdn.com/artworks-xyz-t500x500.jpg',
      );

      // iTunes 100x100bb -> 1000x1000bb
      expect(
        ArtworkUrlResolver.upgradePrimary(
          'https://is1-ssl.mzstatic.com/image/thumb/abc/100x100bb.jpg',
        ),
        'https://is1-ssl.mzstatic.com/image/thumb/abc/1000x1000bb.jpg',
      );

      // Deezer 250x250 -> 1000x1000
      expect(
        ArtworkUrlResolver.upgradePrimary(
          'https://cdn-images.dzcdn.net/images/cover/abc/250x250-000000-80-0-0.jpg',
        ),
        'https://cdn-images.dzcdn.net/images/cover/abc/1000x1000-000000-80-0-0.jpg',
      );
    });

    test('parses and sorts InnerTube audio formats highest bitrate first', () {
      final parsed = DirectYtMusicClient.parseInnerTubeAudioFormats(
        const [
          {
            'itag': 140,
            'url': 'https://rr1.googlevideo.com/videoplayback?expire=2000000000',
            'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
            'averageBitrate': 129000,
          },
          {
            'itag': 251,
            'url': 'https://rr1.googlevideo.com/videoplayback?expire=2000000000',
            'mimeType': 'audio/webm; codecs="opus"',
            'averageBitrate': 158000,
          },
          {
            'itag': 248,
            'url': 'https://rr1.googlevideo.com/videoplayback?expire=2000000000',
            'mimeType': 'video/webm; codecs="vp9"',
            'averageBitrate': 2500000,
          },
        ],
        source: 'innertube:visionos',
        ua: DirectYtMusicClient.visionOsUa,
      );

      expect(parsed.length, 2);
      expect(parsed.first.codec, 'OPUS');
      expect(parsed.first.itag, 251);
      expect(parsed.last.codec, 'AAC-LC');
      expect(parsed.last.itag, 140);
    });
  });

  group('DirectSoundCloudClient parsers and transcoding ranker', () {
    test('extracts client_id from hydration and JS bundle and upgrades artwork', () {
      const html =
          '{"hydratable":"apiClient","data":{"id":"AbCdEf1234567890GhIjKlMnOpQr"}}';
      expect(
        DirectSoundCloudClient.extractClientIdFromHydration(html),
        'AbCdEf1234567890GhIjKlMnOpQr',
      );

      const js = 'var cfg={client_id:"ZyXwVu9876543210TsRqPoNmLkJi"};';
      expect(
        DirectSoundCloudClient.extractClientIdFromJs(js),
        'ZyXwVu9876543210TsRqPoNmLkJi',
      );

      expect(
        DirectSoundCloudClient.upgradeArtworkUrl(
          'https://i1.sndcdn.com/artworks-abc-large.jpg',
        ),
        'https://i1.sndcdn.com/artworks-abc-t500x500.jpg',
      );
    });

    test('filters DRM/previews and prefers progressive over HLS', () {
      final ranked = DirectSoundCloudClient.rankTranscodings(
        const [
          {
            'url': 'https://api-v2.soundcloud.com/media/1/stream/ctr-encrypted-hls',
            'preset': 'aac_256k',
            'format': {'protocol': 'ctr-encrypted-hls', 'mime_type': 'audio/mp4'},
          },
          {
            'url': 'https://api-v2.soundcloud.com/media/1/preview/mp3',
            'preset': 'mp3_0_1',
            'snipped': true,
            'format': {'protocol': 'progressive', 'mime_type': 'audio/mpeg'},
          },
          {
            'url': 'https://api-v2.soundcloud.com/media/1/stream/hls',
            'preset': 'mp3_0_1',
            'format': {'protocol': 'hls', 'mime_type': 'audio/mpeg'},
          },
          {
            'url': 'https://api-v2.soundcloud.com/media/1/stream/progressive',
            'preset': 'mp3_0_1',
            'format': {'protocol': 'progressive', 'mime_type': 'audio/mpeg'},
          },
        ],
        preferHq: true,
      );

      expect(ranked.length, 2);
      expect(ranked.first['url'], endsWith('/progressive'));
      expect(ranked.last['url'], endsWith('/hls'));
    });

    test('maps SoundCloud API v2 track DTO into MediaTrack', () {
      final track = DirectSoundCloudClient.mapTrack(const {
        'id': 987654321,
        'title': 'Midnight Tape',
        'full_duration': 195400,
        'artwork_url': 'https://i1.sndcdn.com/artworks-xyz-large.jpg',
        'user': {'username': 'Luna Bay'},
      });

      expect(track, isNotNull);
      expect(track!.scId, 987654321);
      expect(track.title, 'Midnight Tape');
      expect(track.artist, 'Luna Bay');
      expect(track.durationSec, 195);
      expect(track.artworkUrl, contains('-t500x500.'));
    });

    test('demotes Opus-in-HLS below AAC/MP3 HLS for ExoPlayer/AVPlayer compatibility', () {
      final ranked = DirectSoundCloudClient.rankTranscodings(
        const [
          {
            'url': 'https://api-v2.soundcloud.com/media/1/stream/hls-opus',
            'preset': 'opus_0_0',
            'format': {'protocol': 'hls', 'mime_type': 'audio/ogg; codecs="opus"'},
          },
          {
            'url': 'https://api-v2.soundcloud.com/media/1/stream/hls-aac96',
            'preset': 'aac_96k',
            'format': {'protocol': 'hls', 'mime_type': 'audio/mp4; codecs="mp4a.40.2"'},
          },
          {
            'url': 'https://api-v2.soundcloud.com/media/1/stream/hls-aac160',
            'preset': 'aac_160k',
            'format': {'protocol': 'hls', 'mime_type': 'audio/mp4; codecs="mp4a.40.2"'},
          },
        ],
        preferHq: false,
      );

      expect(ranked.length, 3);
      expect(ranked[0]['preset'], 'aac_160k');
      expect(ranked[1]['preset'], 'aac_96k');
      expect(ranked[2]['preset'], 'opus_0_0');
    });

    test('falls back to 30s preview when full transcoding fails and sends User-Agent-only CDN headers', () async {
      final dio = Dio(BaseOptions(responseType: ResponseType.plain, validateStatus: (_) => true));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final uri = options.uri.toString();
            if (uri == 'https://soundcloud.com') {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: '{"hydratable":"apiClient","data":{"id":"TestClientId1234567890ABCD"}}',
                ),
              );
              return;
            }
            if (uri.contains('/tracks/42?')) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: jsonEncode({
                    'id': 42,
                    'track_authorization': 'auth_tok_123',
                    'media': {
                      'transcodings': [
                        {
                          'url': 'https://api-v2.soundcloud.com/media/sc:42/hq/stream/hls',
                          'preset': 'aac_256k',
                          'quality': 'hq',
                          'snipped': false,
                          'format': {'protocol': 'hls', 'mime_type': 'audio/mp4'},
                        },
                        {
                          'url': 'https://api-v2.soundcloud.com/media/sc:42/prev/preview/mp3',
                          'preset': 'mp3_1_0',
                          'quality': 'sq',
                          'snipped': true,
                          'format': {'protocol': 'progressive', 'mime_type': 'audio/mpeg'},
                        },
                      ],
                    },
                  }),
                ),
              );
              return;
            }
            if (uri.contains('/hq/stream/hls')) {
              handler.resolve(
                Response(requestOptions: options, statusCode: 403, data: '{}'),
              );
              return;
            }
            if (uri.contains('/prev/preview/mp3')) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: jsonEncode({
                    'url': 'https://cf-preview-media.sndcdn.com/preview/0/30/demo.128.mp3',
                  }),
                ),
              );
              return;
            }
            handler.resolve(Response(requestOptions: options, statusCode: 404, data: ''));
          },
        ),
      );

      final client = DirectSoundCloudClient(dio: dio);
      final streams = await client.resolveAudioStreams(42, preferHq: true);
      expect(streams, hasLength(1));
      expect(streams.first.isPreview, isTrue);
      expect(streams.first.source, 'soundcloud:progressive');
      expect(streams.first.headers.keys, equals(['User-Agent']));
      expect(streams.first.headers.containsKey('Origin'), isFalse);
      expect(streams.first.headers.containsKey('Referer'), isFalse);
    });

    test('buildRemoteAudioSource selects HlsAudioSource explicitly for SoundCloud HLS', () {
      final hlsSrc = SkiftAudioController.buildRemoteAudioSource(
        uri: Uri.parse('https://playback.media-streaming.soundcloud.cloud/abc/aac_160k/playlist?Policy=123'),
        headers: const {'User-Agent': DirectSoundCloudClient.userAgent},
        isHls: true,
        forWeb: false,
      );
      expect(hlsSrc, isA<HlsAudioSource>());

      final progSrc = SkiftAudioController.buildRemoteAudioSource(
        uri: Uri.parse('https://cf-preview-media.sndcdn.com/preview/0/30/demo.128.mp3'),
        headers: const {'User-Agent': DirectSoundCloudClient.userAgent},
        isHls: false,
        forWeb: false,
      );
      expect(progSrc, isA<ProgressiveAudioSource>());
    });
  });

  group('Local music parser and cover art matcher (web reference parity)', () {
    test('parses local filenames with clutter, dashes, and track numbers', () {
      final a = parseLocalFilename(
        '/storage/emulated/0/Music/01 - Justin Bieber - Ghost (Official Audio).mp3',
      );
      expect(a.artist, 'Justin Bieber');
      expect(a.title, 'Ghost');

      final b = parseLocalFilename(
        'Sasha_Alex_Sloan — Dancing_With_Your_Ghost [Lyric Video].flac',
      );
      expect(b.artist, 'Sasha Alex Sloan');
      expect(b.title, 'Dancing With Your Ghost');

      expect(isSupportedAudioPath('track.flac'), isTrue);
      expect(isSupportedAudioPath('track.opus'), isTrue);
      expect(isSupportedAudioPath('cover.jpg'), isFalse);
      expect(isLosslessAudioPath('master.flac'), isTrue);
      expect(isLosslessAudioPath('song.mp3'), isFalse);
    });

    test('extracts ID3v2.3 text tags and embedded JPEG APIC cover bytes', () {
      List<int> frame(String id, List<int> payload) {
        final len = payload.length;
        return [
          ...ascii.encode(id),
          (len >> 24) & 0xFF,
          (len >> 16) & 0xFF,
          (len >> 8) & 0xFF,
          len & 0xFF,
          0,
          0,
          ...payload,
        ];
      }

      // Minimal valid 80-byte JPEG payload starting with FF D8 FF E0
      final fakeJpeg = <int>[
        0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, ...ascii.encode('JFIF'), 0x00,
        ...List.filled(70, 0x42),
      ];
      final apicPayload = <int>[
        0x00, // ISO-8859-1
        ...ascii.encode('image/jpeg'),
        0x00,
        0x03, // front cover
        0x00, // empty description
        ...fakeJpeg,
      ];

      final body = <int>[
        ...frame('TIT2', [0x03, ...utf8.encode('Ghost')]),
        ...frame('TPE1', [0x03, ...utf8.encode('Justin Bieber')]),
        ...frame('TALB', [0x03, ...utf8.encode('Justice')]),
        ...frame('APIC', apicPayload),
      ];

      final size = body.length;
      final header = <int>[
        0x49, 0x44, 0x33, // ID3
        0x03, 0x00, 0x00, // v2.3.0
        (size >> 21) & 0x7F,
        (size >> 14) & 0x7F,
        (size >> 7) & 0x7F,
        size & 0x7F,
        ...body,
      ];

      final parsed = extractEmbeddedAudioMetadata(Uint8List.fromList(header));
      expect(parsed.title, 'Ghost');
      expect(parsed.artist, 'Justin Bieber');
      expect(parsed.album, 'Justice');
      expect(parsed.hasCover, isTrue);
      expect(parsed.coverExt, 'jpg');
      expect(detectImageExtension(parsed.coverBytes!), 'jpg');
    });

    test('scores and selects best iTunes & Deezer cover candidates accurately', () {
      final meta = cleanCoverQueryParts(
        'Justin Bieber - Ghost (Lyrics).mp3',
      );
      expect(meta.songCore, 'Ghost');
      expect(meta.artistCore, 'Justin Bieber');

      final itunesHit = pickBestItunesCover(meta, const {
        'results': [
          {
            'trackName': 'Peaches',
            'artistName': 'Justin Bieber',
            'collectionName': 'Justice',
            'artworkUrl100': 'https://is1-ssl.mzstatic.com/image/wrong/100x100bb.jpg',
          },
          {
            'trackName': 'Ghost',
            'artistName': 'Justin Bieber',
            'collectionName': 'Justice',
            'artworkUrl100': 'https://is1-ssl.mzstatic.com/image/right/100x100bb.jpg',
          },
        ],
      });
      expect(itunesHit, isNotNull);
      expect(itunesHit!.source, 'itunes');
      expect(
        itunesHit.url,
        'https://is1-ssl.mzstatic.com/image/right/1000x1000bb.jpg',
      );

      final deezerHit = pickBestDeezerCover(meta, const {
        'data': [
          {
            'title': 'Ghost',
            'artist': {'name': 'Justin Bieber'},
            'album': {
              'title': 'Justice',
              'record_type': 'album',
              'cover_big': 'https://cdn-images.dzcdn.net/images/cover/abc/500x500.jpg',
            },
          },
        ],
      });
      expect(deezerHit, isNotNull);
      expect(deezerHit!.source, 'deezer');
      expect(deezerHit.url, contains('500x500.jpg'));
    });

    test('PrivateCoverVault saves extracted covers privately with .nomedia guard', () async {
      final tempRoot = await Directory.systemTemp.createTemp('skift_vault_test_');
      try {
        final fakeJpeg = <int>[
          0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, ...ascii.encode('JFIF'), 0x00,
          ...List.filled(128, 0x55),
        ];
        final apicPayload = <int>[
          0x00, ...ascii.encode('image/jpeg'), 0x00, 0x03, 0x00, ...fakeJpeg,
        ];
        final apicLen = apicPayload.length;
        final body = <int>[
          ...ascii.encode('APIC'),
          (apicLen >> 24) & 0xFF,
          (apicLen >> 16) & 0xFF,
          (apicLen >> 8) & 0xFF,
          apicLen & 0xFF,
          0, 0,
          ...apicPayload,
        ];
        final sz = body.length;
        final mp3Bytes = <int>[
          0x49, 0x44, 0x33, 0x03, 0x00, 0x00,
          (sz >> 21) & 0x7F, (sz >> 14) & 0x7F, (sz >> 7) & 0x7F, sz & 0x7F,
          ...body,
        ];
        final mp3File = File('${tempRoot.path}${Platform.pathSeparator}sample.mp3');
        await mp3File.writeAsBytes(mp3Bytes);

        final vault = PrivateCoverVault(
          vaultRootOverride: () async => tempRoot,
        );
        final track = MediaTrack(
          id: 'local_sample',
          title: 'Ghost',
          artist: 'Justin Bieber',
          provider: TrackProvider.local,
          localFilePath: mp3File.path,
        );

        final res = await vault.resolveAndCacheCover(track);
        expect(res, isNotNull);
        expect(res!.source, 'embedded');
        expect(File(res.localPath).existsSync(), isTrue);
        expect(res.localPath, contains('private_cover_vault'));
        expect(
          File('${tempRoot.path}${Platform.pathSeparator}private_cover_vault${Platform.pathSeparator}.nomedia')
              .existsSync(),
          isTrue,
        );

        // Offline cache hit verification
        final cached = await vault.getCachedPrivateCoverPath(track);
        expect(cached, res.localPath);
      } finally {
        await tempRoot.delete(recursive: true);
      }
    });
  });

  group('DirectLyricsClient & LyricsDocument (Skift Web v9 parity)', () {
    test('parses [offset:] header, strips credits/banners, and applies sync offset sign convention', () {
      const raw = '''
[offset:500]
[00:00.80] Justin Bieber - Ghost
[00:01.00] 作词: Jon Bellion
[00:05.50] Youngblood thinks there's always tomorrow
[00:12.00] ♪
[00:18.50] I miss more than your touch
''';
      final lines = LyricsDocument.parseLrc(
        raw,
        artist: 'Justin Bieber',
        track: 'Ghost',
      );
      expect(lines.length, 3);
      expect(lines[0].text, "Youngblood thinks there's always tomorrow");
      // Standard LRC [offset:500] shifts timestamps 500ms earlier -> 5.00s
      expect(lines[0].timestamp, const Duration(seconds: 5));
      expect(lines[1].isInstrumental, isTrue);
      expect(lines[2].timestamp, const Duration(seconds: 18));

      final doc = LyricsDocument(
        found: true,
        source: 'lrclib',
        syncedLines: lines,
        plainLyrics: LyricsDocument.lrcToPlain(raw),
      );
      // Positive offset delays lyrics (+1000ms -> line at 5s activates at 6s)
      expect(
        doc.activeIndexAt(const Duration(milliseconds: 5400), overrideOffsetMs: 1000),
        -1,
      );
      expect(
        doc.activeIndexAt(const Duration(milliseconds: 6000), overrideOffsetMs: 1000),
        0,
      );
      // Negative offset advances lyrics (-1000ms -> line at 5s activates at 4s)
      expect(
        doc.activeIndexAt(const Duration(milliseconds: 4000), overrideOffsetMs: -1000),
        0,
      );
    });

    test('romanizes Hangul, Hiragana/Katakana, Cyrillic, and Greek offline', () {
      expect(LyricsDocument.hasNonLatinScript('사랑해'), isTrue);
      expect(LyricsDocument.romanizeText('사랑해'), 'saranghae');
      expect(LyricsDocument.romanizeText('サクラ'), 'sakura');
      expect(LyricsDocument.romanizeText('きっと'), 'kitto');
      expect(LyricsDocument.romanizeText('Привет'), 'Privet');
      expect(LyricsDocument.romanizeText('Hello world'), '');
    });

    test('parses BetterLyrics / LyricsPlus v2 word-sync payload and attaches words', () {
      const payload = '''
{
  "type": "Word",
  "metadata": {
    "title": "Ghost",
    "artists": ["Justin Bieber"],
    "totalDuration": 153000
  },
  "lyrics": [
    {
      "time": 5000,
      "duration": 3200,
      "syllabus": [
        {"time": 5000, "duration": 600, "text": "Youngblood "},
        {"time": 5600, "duration": 700, "text": "thinks "}
      ],
      "transliteration": {"text": ""}
    },
    {"time": 9000, "duration": 2500, "text": "Line two"},
    {"time": 14000, "duration": 2500, "text": "Line three"},
    {"time": 19000, "duration": 2500, "text": "Line four"}
  ]
}
''';
      final parsed = DirectLyricsClient.parseLyricsPlusPayload(
        payload,
        fallbackTrack: 'Ghost',
        fallbackArtist: 'Justin Bieber',
      );
      expect(parsed, isNotNull);
      expect(parsed!.provider, 'lyricsplus');
      expect(parsed.durationSec, closeTo(153.0, 0.1));
      expect(parsed.wordSync.length, 4);

      final doc = LyricsDocument.fromJson({
        'found': true,
        'source': parsed.provider,
        'syncedLyrics': parsed.syncedLyrics,
        'plainLyrics': parsed.plainLyrics,
        'wordSync': parsed.wordSync,
      });
      expect(doc.hasWordSync, isTrue);
      expect(doc.formattedSyncedBadge, 'BETTERLYRICS · WORD-SYNC');
      expect(doc.syncedLines.first.words.length, 2);
      expect(doc.syncedLines.first.words.first.text, 'Youngblood ');
    });

    test('cleans clutter tags and verifies normal + swapped song matches', () {
      expect(
        DirectLyricsClient.cleanSearchTerm(
          'Cup of Joe - Multo (Official Lyric Video) [HQ].mp3',
        ),
        'Cup of Joe - Multo',
      );
      expect(
        DirectLyricsClient.matchesRequestedSong(
          candArtistRaw: 'Cup of Joe',
          candTitleRaw: 'Multo',
          candDurSec: 238,
          reqArtistTokens: LyricsDocument.tokenizeForMatching('Multo'),
          reqTrackTokens: LyricsDocument.tokenizeForMatching('Cup of Joe'),
          reqAllTokens: LyricsDocument.tokenizeForMatching('Multo Cup of Joe'),
          reqDurationSec: 238,
        ),
        isTrue,
      );
      expect(
        DirectLyricsClient.matchesRequestedSong(
          candArtistRaw: 'Totally Different Artist',
          candTitleRaw: 'Unrelated Track',
          candDurSec: 200,
          reqArtistTokens: LyricsDocument.tokenizeForMatching('Cup of Joe'),
          reqTrackTokens: LyricsDocument.tokenizeForMatching('Multo'),
          reqAllTokens: LyricsDocument.tokenizeForMatching('Cup of Joe Multo'),
          reqDurationSec: 238,
        ),
        isFalse,
      );
    });

    test('binary-search activeIndexForLines and lossless cache JSON round-trip', () {
      const doc = LyricsDocument(
        found: true,
        source: 'lyricsplus',
        matchedArtist: 'Test Artist',
        matchedTrack: 'Test Track',
        matchedDurationSec: 180.0,
        offsetMs: -150,
        plainLyrics: 'Line one\nLine two',
        syncedLines: [
          LyricLine(
            timestamp: Duration(seconds: 5),
            text: 'Line one',
            romanized: 'lain wan',
            words: [
              LyricWord(
                start: Duration(seconds: 5),
                end: Duration(seconds: 6),
                text: 'Line ',
              ),
              LyricWord(
                start: Duration(seconds: 6),
                end: Duration(seconds: 7),
                text: 'one',
              ),
            ],
          ),
          LyricLine(timestamp: Duration(seconds: 10), text: 'Dup A'),
          LyricLine(timestamp: Duration(seconds: 10), text: 'Dup B'),
          LyricLine(timestamp: Duration(seconds: 20), text: 'Final line'),
        ],
        alternates: [
          LyricsAlternate(
            provider: 'lrclib',
            durationSec: 181.0,
            firstTimeSec: 5.2,
            syncedLines: [
              LyricLine(timestamp: Duration(seconds: 5, milliseconds: 200), text: 'Alt line'),
            ],
          ),
        ],
        providersChecked: ['lyricsplus', 'lrclib'],
      );

      expect(LyricsDocument.activeIndexForLines(doc.syncedLines, 4999), -1);
      expect(LyricsDocument.activeIndexForLines(doc.syncedLines, 5000), 0);
      expect(LyricsDocument.activeIndexForLines(doc.syncedLines, 10000), 2);
      expect(LyricsDocument.activeIndexForLines(doc.syncedLines, 99999), 3);

      final roundTripped = LyricsDocument.fromCacheJson(doc.toCacheJson());
      expect(roundTripped.found, isTrue);
      expect(roundTripped.source, 'lyricsplus');
      expect(roundTripped.offsetMs, -150);
      expect(roundTripped.syncedLines.length, 4);
      expect(roundTripped.syncedLines.first.words.length, 2);
      expect(roundTripped.syncedLines.first.romanized, 'lain wan');
      expect(roundTripped.alternates.length, 1);
      expect(roundTripped.alternates.first.provider, 'lrclib');
    });

    test('resolves fast via Tier 1 early-return, skips Tier 2, and deduplicates in-flight calls', () async {
      final requestedHosts = <String>[];
      var lrclibExactHits = 0;

      const sampleLrc = '''
[00:05.00] Walking through the neon rain
[00:10.00] Every echo calls your name
[00:16.00] Hold the rhythm in the night
[00:22.00] Everything is shining bright
''';

      final dio = Dio(
        BaseOptions(
          responseType: ResponseType.plain,
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      dio.httpClientAdapter = _FakeLyricsHttpAdapter((options) async {
        requestedHosts.add(options.uri.host);
        if (options.uri.host == 'lrclib.net' &&
            options.uri.path == '/api/get') {
          lrclibExactHits++;
          await Future<void>.delayed(const Duration(milliseconds: 15));
          return ResponseBody.fromString(
            jsonEncode({
              'artistName': 'Test Artist',
              'trackName': 'Neon Rain',
              'albumName': 'Night Drive',
              'duration': 180,
              'syncedLyrics': sampleLrc,
              'plainLyrics': '',
            }),
            200,
          );
        }
        if (options.uri.host == 'lrclib.net') {
          await Future<void>.delayed(const Duration(milliseconds: 25));
          return ResponseBody.fromString('[]', 200);
        }
        // Simulate slow/hung secondary word-sync mirrors
        await Future<void>.delayed(const Duration(seconds: 4));
        return ResponseBody.fromString('', 504);
      });

      final client = DirectLyricsClient(
        ytMusicClient: DirectYtMusicClient(),
        dio: dio,
        enableDiskCache: false,
      );
      const track = MediaTrack(
        id: 'ytm_fast_test',
        videoId: 'dQw4w9WgXcQ',
        title: 'Neon Rain',
        artist: 'Test Artist',
        provider: TrackProvider.ytmusic,
        durationSec: 180,
      );

      // Unified cache key ignores minor duration differences
      expect(
        DirectLyricsClient.cacheKeyFor(track),
        DirectLyricsClient.cacheKeyFor(track, durationOverrideSec: 182),
      );

      final sw = Stopwatch()..start();
      // Launch concurrent prefetch + activeTrackLyricsProvider calls
      final results = await Future.wait([
        client.fetchLyricsForTrack(track),
        client.fetchLyricsForTrack(track, durationOverrideSec: 182),
      ]);
      sw.stop();

      expect(results[0].found, isTrue);
      expect(results[1].found, isTrue);
      expect(results[0].source, 'lrclib');
      expect(results[0].syncedLines.length, 4);
      // Should complete well under 1.5s (15ms LRCLIB + 350ms word-sync grace), NOT 4s+!
      expect(sw.elapsedMilliseconds, lessThan(1500));
      // In-flight deduplication ensures LRCLIB exact was only hit once!
      expect(lrclibExactHits, 1);
      // Tier 2 providers (Kugou / NetEase / LrcCx) should NEVER be touched!
      expect(requestedHosts, isNot(contains('krcs.kugou.com')));
      expect(requestedHosts, isNot(contains('music.163.com')));
      expect(requestedHosts, isNot(contains('api.lrc.cx')));
      // L1 cache peek returns synchronously immediately after resolution
      expect(client.peekCached(track)?.found, isTrue);
    });
  });

  group('UserTasteProfiler & Personalized YT Music Home (web parity)', () {
    test('infers EDM genre, top artists, and YouTube videoId seeds from listening activity', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final profile = UserTasteProfiler.buildProfile(
        nowMs: now,
        history: [
          ListeningHistoryEntry(
            trackId: 'ytm_gCYcHz2k5x0',
            videoId: 'gCYcHz2k5x0',
            title: 'Animals (Official Radio Edit)',
            artist: 'Martin Garrix',
            playedAtMs: now - 1000,
          ),
          ListeningHistoryEntry(
            trackId: 'ytm_IcrbM1l_BoI',
            videoId: 'IcrbM1l_BoI',
            title: 'Wake Me Up',
            artist: 'Avicii',
            playedAtMs: now - 2000,
          ),
          ListeningHistoryEntry(
            trackId: 'ytm_60ItHLz5WEA',
            videoId: '60ItHLz5WEA',
            title: 'Faded (EDM Festival Mix)',
            artist: 'Alan Walker',
            playedAtMs: now - 3000,
          ),
        ],
        likedTracks: [
          ListeningHistoryEntry(
            trackId: 'ytm_gCYcHz2k5x0',
            videoId: 'gCYcHz2k5x0',
            title: 'Scared to Be Lonely',
            artist: 'Martin Garrix & Dua Lipa',
            playedAtMs: now - 500,
          ),
        ],
      );

      expect(profile.isPersonalized, isTrue);
      expect(profile.genres, contains('EDM'));
      expect(profile.genres.first, 'EDM');
      expect(profile.artists.first, 'Martin Garrix');
      expect(profile.seeds, contains('gCYcHz2k5x0'));
      expect(profile.sig, isNotEmpty);

      final edmProfile = DirectYtMusicClient.genreQueryProfile('EDM');
      expect(edmProfile.label, 'EDM');
      expect(edmProfile.songs.toLowerCase(), contains('martin garrix'));
    });

    test('parses RDAMVM playlistPanelVideoRenderer and filters nonstop DJ mixes', () {
      final track = DirectYtMusicClient.parsePlaylistPanelVideo(const {
        'videoId': 'gCYcHz2k5x0',
        'title': {
          'runs': [
            {'text': 'High On Life'},
          ],
        },
        'longBylineText': {
          'runs': [
            {
              'text': 'Martin Garrix',
              'navigationEndpoint': {
                'browseEndpoint': {
                  'browseEndpointContextSupportedConfigs': {
                    'browseEndpointContextMusicConfig': {
                      'pageType': 'MUSIC_PAGE_TYPE_ARTIST',
                    },
                  },
                },
              },
            },
            {'text': ' • '},
            {'text': '3:50'},
          ],
        },
        'lengthText': {
          'runs': [
            {'text': '3:50'},
          ],
        },
      });

      expect(track, isNotNull);
      expect(track!.videoId, 'gCYcHz2k5x0');
      expect(track.artist, 'Martin Garrix');
      expect(track.durationSec, 230);
      expect(DirectYtMusicClient.isCleanSingleTrack(track), isTrue);

      const longMix = MediaTrack(
        id: 'ytm_mix1',
        title: 'Best EDM 1 Hour Nonstop Megamix',
        artist: 'DJ Mix',
        provider: TrackProvider.ytmusic,
        durationSec: 3600,
      );
      expect(DirectYtMusicClient.isCleanSingleTrack(longMix), isFalse);
    });
  });

  group('DirectYtMusicClient standalone search & suggestions parsers', () {
    test('parses music/get_search_suggestions into keywords, closest song, artist, and album', () {
      final parsed = DirectYtMusicClient.parseSearchSuggestionsResponse(
        const {
          'contents': [
            {
              'searchSuggestionsSectionRenderer': {
                'contents': [
                  {
                    'searchSuggestionRenderer': {
                      'suggestion': {
                        'runs': [
                          {'text': 'the '},
                          {'text': 'weeknd', 'bold': true},
                        ],
                      },
                    },
                  },
                  {
                    'searchSuggestionRenderer': {
                      'suggestion': {
                        'runs': [
                          {'text': 'the weeknd blinding lights'},
                        ],
                      },
                    },
                  },
                  {
                    'musicResponsiveListItemRenderer': {
                      'navigationEndpoint': {
                        'browseEndpoint': {
                          'browseId': 'UC0WP5P-ufpRfjbNrmOWwLBQ',
                          'browseEndpointContextSupportedConfigs': {
                            'browseEndpointContextMusicConfig': {
                              'pageType': 'MUSIC_PAGE_TYPE_ARTIST',
                            },
                          },
                        },
                      },
                      'flexColumns': [
                        {
                          'musicResponsiveListItemFlexColumnRenderer': {
                            'text': {
                              'runs': [
                                {'text': 'The Weeknd'},
                              ],
                            },
                          },
                        },
                        {
                          'musicResponsiveListItemFlexColumnRenderer': {
                            'text': {
                              'runs': [
                                {'text': 'Artist · 115M monthly audience'},
                              ],
                            },
                          },
                        },
                      ],
                    },
                  },
                  {
                    'musicResponsiveListItemRenderer': {
                      'playlistItemData': {'videoId': '4NRXx6U8ABQ'},
                      'flexColumns': [
                        {
                          'musicResponsiveListItemFlexColumnRenderer': {
                            'text': {
                              'runs': [
                                {'text': 'Blinding Lights'},
                              ],
                            },
                          },
                        },
                        {
                          'musicResponsiveListItemFlexColumnRenderer': {
                            'text': {
                              'runs': [
                                {'text': 'Song'},
                                {'text': ' • '},
                                {'text': 'The Weeknd'},
                                {'text': ' • '},
                                {'text': '3:20'},
                              ],
                            },
                          },
                        },
                      ],
                    },
                  },
                  {
                    'musicResponsiveListItemRenderer': {
                      'navigationEndpoint': {
                        'browseEndpoint': {
                          'browseId': 'MPREb_afterhours',
                          'browseEndpointContextSupportedConfigs': {
                            'browseEndpointContextMusicConfig': {
                              'pageType': 'MUSIC_PAGE_TYPE_ALBUM',
                            },
                          },
                        },
                      },
                      'flexColumns': [
                        {
                          'musicResponsiveListItemFlexColumnRenderer': {
                            'text': {
                              'runs': [
                                {'text': 'After Hours'},
                              ],
                            },
                          },
                        },
                        {
                          'musicResponsiveListItemFlexColumnRenderer': {
                            'text': {
                              'runs': [
                                {'text': 'Album · The Weeknd · 2020'},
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
        query: 'the week',
      );

      expect(parsed.keywords, ['the weeknd', 'the weeknd blinding lights']);
      expect(parsed.topArtists.length, 1);
      expect(parsed.topArtists.first.name, 'The Weeknd');
      expect(parsed.topArtists.first.browseId, 'UC0WP5P-ufpRfjbNrmOWwLBQ');
      expect(parsed.topSongs.length, 1);
      expect(parsed.topSongs.first.title, 'Blinding Lights');
      expect(parsed.topSongs.first.videoId, '4NRXx6U8ABQ');
      expect(parsed.topAlbums.length, 1);
      expect(parsed.topAlbums.first.title, 'After Hours');
      expect(parsed.topAlbums.first.year, '2020');
    });

    test('parses album browse tracks and inherits album header cover when rows omit thumbnails', () {
      final tracks = DirectYtMusicClient.parseBrowseTracksResponse(
        const {
          'contents': {
            'musicShelfRenderer': {
              'contents': [
                {
                  'musicResponsiveListItemRenderer': {
                    'playlistItemData': {'videoId': '4NRXx6U8ABQ'},
                    'flexColumns': [
                      {
                        'musicResponsiveListItemFlexColumnRenderer': {
                          'text': {
                            'runs': [
                              {'text': 'Blinding Lights'},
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
        },
        fallbackArtwork: 'https://lh3.googleusercontent.com/album=w1200-h1200-l95-rj',
        fallbackArtist: 'The Weeknd',
        fallbackAlbum: 'After Hours',
      );

      expect(tracks.length, 1);
      expect(tracks.first.title, 'Blinding Lights');
      expect(tracks.first.artist, 'The Weeknd');
      expect(tracks.first.album, 'After Hours');
      expect(
        tracks.first.artworkUrl,
        'https://lh3.googleusercontent.com/album=w1200-h1200-l95-rj',
      );
    });
  });

  group('Next-track automatic audio caching & upcoming selector', () {
    test('peekUpcomingTrack respects repeat modes, end-of-queue, and live radio', () {
      const t1 = MediaTrack(
        id: 'ytm_1',
        videoId: 'vid00000001',
        title: 'Track 1',
        artist: 'Artist',
        provider: TrackProvider.ytmusic,
      );
      const t2 = MediaTrack(
        id: 'ytm_2',
        videoId: 'vid00000002',
        title: 'Track 2',
        artist: 'Artist',
        provider: TrackProvider.ytmusic,
      );
      const live = MediaTrack(
        id: 'radio_1',
        title: 'Live FM',
        artist: 'Radio',
        provider: TrackProvider.radio,
        isLive: true,
      );

      // Normal mid-queue -> picks t2
      expect(
        SkiftAudioController.peekUpcomingTrack(
          const PlaybackState(
            currentTrack: t1,
            queue: [t1, t2],
            queueIndex: 0,
            repeatMode: PlaybackRepeatMode.off,
          ),
        )?.id,
        'ytm_2',
      );

      // Repeat One -> null (current track loops in place)
      expect(
        SkiftAudioController.peekUpcomingTrack(
          const PlaybackState(
            currentTrack: t1,
            queue: [t1, t2],
            queueIndex: 0,
            repeatMode: PlaybackRepeatMode.one,
          ),
        ),
        isNull,
      );

      // End of queue with Repeat Off -> null
      expect(
        SkiftAudioController.peekUpcomingTrack(
          const PlaybackState(
            currentTrack: t2,
            queue: [t1, t2],
            queueIndex: 1,
            repeatMode: PlaybackRepeatMode.off,
          ),
        ),
        isNull,
      );

      // End of queue with Repeat All -> wraps to t1
      expect(
        SkiftAudioController.peekUpcomingTrack(
          const PlaybackState(
            currentTrack: t2,
            queue: [t1, t2],
            queueIndex: 1,
            repeatMode: PlaybackRepeatMode.all,
          ),
        )?.id,
        'ytm_1',
      );

      // Live stream next -> skipped
      expect(
        SkiftAudioController.peekUpcomingTrack(
          const PlaybackState(
            currentTrack: t1,
            queue: [t1, live],
            queueIndex: 0,
          ),
        ),
        isNull,
      );
    });

    test('NextTrackAudioCache downloads progressive audio atomically, skips HLS, and evicts LRU', () async {
      final tempDir =
          await Directory.systemTemp.createTemp('skift_audio_cache_test_');
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final audioPayload = Uint8List.fromList(List<int>.filled(16 * 1024, 0x42));
      server.listen((req) async {
        req.response.headers.set('content-type', 'audio/mp4');
        req.response.add(audioPayload);
        await req.response.close();
      });

      final cache = NextTrackAudioCache(
        cacheDirProvider: () async => tempDir,
        maxEntries: 2,
      );

      try {
        final baseUrl = 'http://127.0.0.1:${server.port}';

        // HLS playlists must not be downloaded as raw progressive files
        final hlsRes = await cache.cacheProgressiveStream(
          trackId: 'sc_hls',
          url: '$baseUrl/playlist.m3u8',
          headers: const {},
          mimeType: 'application/vnd.apple.mpegurl',
          sourceLabel: 'SC:hls',
        );
        expect(hlsRes, isNull);

        // Cache 2 progressive tracks -> both present on disk
        final e1 = await cache.cacheProgressiveStream(
          trackId: 'ytm_track_1',
          url: '$baseUrl/t1.m4a',
          headers: const {},
          mimeType: 'audio/mp4',
          sourceLabel: 'YTM',
          durationSec: 180,
        );
        final e2 = await cache.cacheProgressiveStream(
          trackId: 'ytm_track_2',
          url: '$baseUrl/t2.m4a',
          headers: const {},
          mimeType: 'audio/mp4',
          sourceLabel: 'YTM',
          durationSec: 210,
        );
        expect(e1, isNotNull);
        expect(e2, isNotNull);
        expect(File(e1!.filePath).existsSync(), isTrue);
        expect(cache.getCachedEntry('ytm_track_1')?.filePath, e1.filePath);

        // Caching a 3rd track evicts the oldest LRU entry (`ytm_track_2` since
        // `ytm_track_1` was just touched by getCachedEntry!)
        final e3 = await cache.cacheProgressiveStream(
          trackId: 'ytm_track_3',
          url: '$baseUrl/t3.m4a',
          headers: const {},
          mimeType: 'audio/mp4',
          sourceLabel: 'YTM',
        );
        expect(e3, isNotNull);
        expect(cache.getCachedEntry('ytm_track_2'), isNull);
        expect(File(e2!.filePath).existsSync(), isFalse);
        expect(cache.getCachedEntry('ytm_track_1'), isNotNull);
        expect(cache.getCachedEntry('ytm_track_3'), isNotNull);
      } finally {
        await cache.dispose();
        await server.close(force: true);
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });

  group('Related music & autoplay engine', () {
    test('pickNextRelatedTrack avoids current, live, and recently played tracks', () {
      const current = MediaTrack(
        id: 'ytm_seed',
        videoId: 'vidSeed0001',
        title: 'Blinding Lights',
        artist: 'The Weeknd',
        provider: TrackProvider.ytmusic,
      );
      const r1 = MediaTrack(
        id: 'ytm_r1',
        videoId: 'vidRel00001',
        title: 'Save Your Tears',
        artist: 'The Weeknd',
        provider: TrackProvider.ytmusic,
      );
      const r2 = MediaTrack(
        id: 'ytm_r2',
        videoId: 'vidRel00002',
        title: 'Starboy',
        artist: 'The Weeknd',
        provider: TrackProvider.ytmusic,
      );
      const live = MediaTrack(
        id: 'radio_live',
        title: 'Live Station',
        artist: 'FM',
        provider: TrackProvider.radio,
        isLive: true,
      );

      // Skips self + live -> picks r1
      expect(
        SkiftAudioController.pickNextRelatedTrack(
          currentTrack: current,
          relatedTracks: const [current, live, r1, r2],
        )?.id,
        'ytm_r1',
      );

      // Avoids recently played r1 -> picks r2
      expect(
        SkiftAudioController.pickNextRelatedTrack(
          currentTrack: current,
          relatedTracks: const [r1, r2],
          recentTrackIds: const {'ytm_r1'},
        )?.id,
        'ytm_r2',
      );

      // If all candidates were recently played -> falls back to first non-current
      expect(
        SkiftAudioController.pickNextRelatedTrack(
          currentTrack: current,
          relatedTracks: const [r1, r2],
          recentTrackIds: const {'ytm_r1', 'ytm_r2'},
        )?.id,
        'ytm_r1',
      );
    });

    test('peekUpcomingTrack selects next related track at end of queue when autoplay is ON', () {
      const t1 = MediaTrack(
        id: 'ytm_1',
        videoId: 'vid00000001',
        title: 'Seed Song',
        artist: 'Artist A',
        provider: TrackProvider.ytmusic,
      );
      const r1 = MediaTrack(
        id: 'ytm_r1',
        videoId: 'vidRel00001',
        title: 'Related Hit',
        artist: 'Artist B',
        provider: TrackProvider.ytmusic,
      );

      // End of single-track search queue with autoplay ON -> picks r1
      expect(
        SkiftAudioController.peekUpcomingTrack(
          const PlaybackState(
            currentTrack: t1,
            queue: [t1],
            queueIndex: 0,
            repeatMode: PlaybackRepeatMode.off,
            autoplayRelated: true,
            relatedTracks: [r1],
          ),
        )?.id,
        'ytm_r1',
      );

      // Autoplay OFF -> returns null
      expect(
        SkiftAudioController.peekUpcomingTrack(
          const PlaybackState(
            currentTrack: t1,
            queue: [t1],
            queueIndex: 0,
            repeatMode: PlaybackRepeatMode.off,
            autoplayRelated: false,
            relatedTracks: [r1],
          ),
        ),
        isNull,
      );
    });

    test('loadRelatedForTrack resolves YTM, SoundCloud, and Local tracks cleanly', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final fakeYtm = _StubRelatedYtmClient();
      final fakeSc = _StubRelatedSoundCloudClient();
      final controller = SkiftAudioController(
        readConfig: SkiftAppConfig.initial,
        readFx: AudioFxState.new,
        ytMusicClient: fakeYtm,
        soundCloudClient: fakeSc,
      );
      addTearDown(controller.dispose);

      // 1. YouTube Music track
      const ytmTrack = MediaTrack(
        id: 'ytm_vid00000001',
        videoId: 'vid00000001',
        title: 'Seed YTM',
        artist: 'Artist A',
        provider: TrackProvider.ytmusic,
      );
      controller.state = const PlaybackState(
        currentTrack: ytmTrack,
        queue: [ytmTrack],
        queueIndex: 0,
      );
      final ytmRelated = await controller.loadRelatedForTrack(ytmTrack);
      expect(ytmRelated.any((t) => t.id == ytmTrack.id), isFalse);
      expect(ytmRelated.take(2).map((t) => t.id), ['ytm_rel_1', 'ytm_rel_2']);
      expect(ytmRelated.length, 4);
      expect(controller.state.relatedTracks.length, 4);
      expect(controller.state.relatedSeedTrackId, ytmTrack.id);

      // 2. SoundCloud track
      const scTrack = MediaTrack(
        id: 'sc_100',
        scId: 100,
        title: 'Seed SC',
        artist: 'DJ SC',
        provider: TrackProvider.soundcloud,
      );
      controller.state = const PlaybackState(
        currentTrack: scTrack,
        queue: [scTrack],
        queueIndex: 0,
      );
      final scRelated = await controller.loadRelatedForTrack(scTrack);
      expect(scRelated.map((t) => t.id), ['sc_200']);

      // 3. Local track -> resolves via YTM search seed + radio
      const localTrack = MediaTrack(
        id: 'local_1',
        title: 'Midnight City',
        artist: 'M83',
        provider: TrackProvider.local,
        localFilePath: '/music/midnight.flac',
      );
      controller.state = const PlaybackState(
        currentTrack: localTrack,
        queue: [localTrack],
        queueIndex: 0,
      );
      final localRelated = await controller.loadRelatedForTrack(localTrack);
      expect(localRelated, isNotEmpty);
      expect(localRelated.any((t) => t.id == 'ytm_rel_1'), isTrue);

      // 4. Add related track to Up Next queue + toggle autoplay
      controller.addToQueue(localRelated.first);
      expect(controller.state.queue.length, 2);
      expect(controller.state.queue.last.id, localRelated.first.id);

      expect(controller.state.autoplayRelated, isTrue);
      controller.toggleAutoplayRelated();
      expect(controller.state.autoplayRelated, isFalse);
    });
  });
}

class _StubRelatedYtmClient extends DirectYtMusicClient {
  @override
  Future<List<MediaTrack>> fetchRadioTracks(
    String videoId, {
    int limit = 20,
    bool forceRefresh = false,
  }) async {
    return const [
      MediaTrack(
        id: 'ytm_vid00000001',
        videoId: 'vid00000001',
        title: 'Seed YTM',
        artist: 'Artist A',
        provider: TrackProvider.ytmusic,
      ),
      MediaTrack(
        id: 'ytm_rel_1',
        videoId: 'vidRel00001',
        title: 'Related One',
        artist: 'Artist B',
        provider: TrackProvider.ytmusic,
      ),
      MediaTrack(
        id: 'ytm_rel_2',
        videoId: 'vidRel00002',
        title: 'Related Two',
        artist: 'Artist C',
        provider: TrackProvider.ytmusic,
      ),
    ];
  }

  @override
  Future<List<MediaTrack>> search(
    String query, {
    String filter = 'songs',
    int limit = 20,
  }) async {
    return const [
      MediaTrack(
        id: 'ytm_seed_match',
        videoId: 'vidSeedLoc1',
        title: 'Midnight City',
        artist: 'M83',
        provider: TrackProvider.ytmusic,
      ),
      MediaTrack(
        id: 'ytm_rel_3',
        videoId: 'vidRel00003',
        title: 'Wait',
        artist: 'M83',
        provider: TrackProvider.ytmusic,
      ),
    ];
  }
}

class _StubRelatedSoundCloudClient extends DirectSoundCloudClient {
  @override
  Future<List<MediaTrack>> fetchRelatedTracks(
    int trackId, {
    int limit = 20,
    bool forceRefresh = false,
  }) async {
    return const [
      MediaTrack(
        id: 'sc_200',
        scId: 200,
        title: 'SC Related',
        artist: 'Producer X',
        provider: TrackProvider.soundcloud,
      ),
    ];
  }
}

class _FakeLyricsHttpAdapter implements HttpClientAdapter {
  _FakeLyricsHttpAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final res = _handler(options);
    if (cancelFuture == null) return res;
    return Future.any<ResponseBody>([
      res,
      cancelFuture.then<ResponseBody>(
        (_) => throw DioException.requestCancelled(
          requestOptions: options,
          reason: 'cancelled',
        ),
      ),
    ]);
  }

  @override
  void close({bool force = false}) {}
}
