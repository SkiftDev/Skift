import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/card_stack_player_view.dart';
import 'package:skift_app/features/player/widgets/kinetic_word_lyrics.dart';
import 'package:skift_app/shared/widgets/minx_m3e_player_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCardStackAudioController extends SkiftAudioController {
  _FakeCardStackAudioController({
    required super.readConfig,
    required super.readFx,
    required super.ytMusicClient,
    required super.soundCloudClient,
  });

  final ValueNotifier<Duration> _posNotifier = ValueNotifier<Duration>(
    const Duration(seconds: 88),
  );
  int togglePlayPauseCalls = 0;
  int skipNextCalls = 0;
  int skipPreviousCalls = 0;

  @override
  ValueListenable<Duration> get positionListenable => _posNotifier;

  @override
  Future<void> togglePlayPause() async {
    togglePlayPauseCalls++;
  }

  @override
  Future<void> skipNext() async {
    skipNextCalls++;
  }

  @override
  Future<void> skipPrevious() async {
    skipPreviousCalls++;
  }

  @override
  void dispose() {
    _posNotifier.dispose();
    super.dispose();
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const track = MediaTrack(
    id: 'cs_01',
    title: 'Rainy Window',
    artist: 'Adele',
    album: '30',
    provider: TrackProvider.ytmusic,
    videoId: 'cs_01',
  );
  const nextTrack = MediaTrack(
    id: 'cs_02',
    title: 'Everyday Love',
    artist: 'Kygo',
    album: 'Golden Hour',
    provider: TrackProvider.ytmusic,
    videoId: 'cs_02',
  );
  const stream = ResolvedAudioStream(
    url: 'https://example.com/audio.m4a',
    mimeType: 'audio/mp4',
    source: 'ytmusic',
    codec: 'aac-lc',
    bitrateKbps: 130,
    sampleRateHz: 44100,
    bitDepth: 16,
  );

  test('buildKineticWordClusters groups syllable tokens without inserting mid-word spaces', () {
    const withEmbeddedSpaces = LyricLine(
      timestamp: Duration(seconds: 80),
      text: 'Outside it rains again',
      words: [
        LyricWord(start: Duration(seconds: 80), end: Duration(milliseconds: 80300), text: 'Out'),
        LyricWord(start: Duration(milliseconds: 80300), end: Duration(milliseconds: 80700), text: 'side '),
        LyricWord(start: Duration(milliseconds: 80700), end: Duration(seconds: 81), text: 'it '),
        LyricWord(start: Duration(seconds: 81), end: Duration(milliseconds: 81600), text: 'rains '),
        LyricWord(start: Duration(milliseconds: 81600), end: Duration(seconds: 82), text: 'a'),
        LyricWord(start: Duration(seconds: 82), end: Duration(milliseconds: 82600), text: 'gain'),
      ],
    );
    const withoutSpaces = LyricLine(
      timestamp: Duration(seconds: 80),
      text: 'Outside it rains again',
      words: [
        LyricWord(start: Duration(seconds: 80), end: Duration(milliseconds: 80300), text: 'Out'),
        LyricWord(start: Duration(milliseconds: 80300), end: Duration(milliseconds: 80700), text: 'side'),
        LyricWord(start: Duration(milliseconds: 80700), end: Duration(seconds: 81), text: 'it'),
        LyricWord(start: Duration(seconds: 81), end: Duration(milliseconds: 81600), text: 'rains'),
        LyricWord(start: Duration(milliseconds: 81600), end: Duration(seconds: 82), text: 'a'),
        LyricWord(start: Duration(seconds: 82), end: Duration(milliseconds: 82600), text: 'gain'),
      ],
    );

    final c1 = buildKineticWordClusters(
      withEmbeddedSpaces,
      fallbackLineEndMs: 84000,
    );
    final c2 = buildKineticWordClusters(
      withoutSpaces,
      fallbackLineEndMs: 84000,
    );
    expect(c1.map((c) => c.text).toList(), ['Outside', 'it', 'rains', 'again']);
    expect(c2.map((c) => c.text).toList(), ['Outside', 'it', 'rains', 'again']);
    expect(c1.first.syllables.length, 2);
    expect(c2.last.syllables.length, 2);
  });

  test('MusicPlayerAppearance.cardStack round-trips via fromId', () {
    expect(
      MusicPlayerAppearance.fromId('card_stack'),
      MusicPlayerAppearance.cardStack,
    );
    expect(MusicPlayerAppearance.cardStack.label, 'Card Stack');
  });

  testWidgets(
    'CardStackPlayerView renders cleanly across compact, standard, and landscape viewports and handles swipe/tap interactions',
    (tester) async {
      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
      });

      final fakeCtrl = _FakeCardStackAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(),
        ytMusicClient: DirectYtMusicClient(),
        soundCloudClient: DirectSoundCloudClient(),
      );
      addTearDown(fakeCtrl.dispose);

      for (final size in const [
        Size(1080, 1920), // 360x640 compact portrait
        Size(1170, 2532), // 390x844 standard portrait
        Size(2532, 1170), // 844x390 landscape
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 3.0;

        var favBursts = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              activeTrackLyricsProvider(track).overrideWith(
                (ref) async => const LyricsDocument(
                  found: true,
                  source: 'test',
                  plainLyrics:
                      "Before the storm\nOutside it rains again\nAnd I'm just here",
                  syncedLines: [
                    LyricLine(
                      timestamp: Duration(seconds: 70),
                      text: 'Before the storm',
                    ),
                    LyricLine(
                      timestamp: Duration(seconds: 80),
                      text: 'Outside it rains again',
                    ),
                    LyricLine(
                      timestamp: Duration(seconds: 94),
                      text: "And I'm just here",
                    ),
                  ],
                ),
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: CardStackPlayerView(
                  track: track,
                  playback: const PlaybackState(
                    currentTrack: track,
                    queue: [track, nextTrack],
                    relatedTracks: [
                      MediaTrack(
                        id: 'rel_1',
                        title: 'Prev 1',
                        artist: 'Artist 1',
                        album: 'Album 1',
                        provider: TrackProvider.ytmusic,
                        videoId: 'rel_1',
                      ),
                      MediaTrack(
                        id: 'rel_2',
                        title: 'Prev 2',
                        artist: 'Artist 2',
                        album: 'Album 2',
                        provider: TrackProvider.ytmusic,
                        videoId: 'rel_2',
                      ),
                      MediaTrack(
                        id: 'rel_3',
                        title: 'Next 2',
                        artist: 'Artist 3',
                        album: 'Album 3',
                        provider: TrackProvider.ytmusic,
                        videoId: 'rel_3',
                      ),
                    ],
                    queueIndex: 0,
                    isPlaying: true,
                    position: Duration(seconds: 88),
                    duration: Duration(seconds: 236),
                    activeStream: stream,
                  ),
                  controller: fakeCtrl,
                  fx: AudioFxState(),
                  atmosphere: CoverAtmosphere.fromSeedColor(
                    const Color(0xFFE03A46),
                  ),
                  adaptiveColorEnabled: true,
                  isFav: false,
                  isVideoStageActive: false,
                  showDoubleTapHeart: false,
                  onDismiss: () {},
                  onToggleFavorite: ({bool showBurst = false}) {
                    if (showBurst) favBursts++;
                  },
                  onOpenAppearancePicker: () {},
                  onOpenMore: () {},
                  onOpenLyrics: () {},
                  onOpenFx: () {},
                  onOpenQueue: () {},
                  onOpenArtist: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byKey(const Key('card_stack_player_root')), findsOneWidget);
        expect(
          find.byKey(const Key('card_stack_liquid_glass_backdrop')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('card_stack_artwork_deck')), findsOneWidget);
        expect(find.byKey(const Key('card_stack_flash_lyrics')), findsOneWidget);
        expect(find.byKey(const Key('card_stack_lyric_past')), findsOneWidget);
        expect(find.byKey(const Key('card_stack_lyric_future')), findsOneWidget);
        expect(find.byKey(const Key('card_stack_wavy_scrubber')), findsOneWidget);
        expect(find.byKey(const Key('card_stack_transport_row')), findsOneWidget);
        expect(find.byKey(const Key('card_stack_bottom_pill')), findsOneWidget);
        expect(find.text('Music'), findsNothing);
        expect(find.text('AAC-LC'), findsNothing);
        expect(find.textContaining('FLASHING LYRICS'), findsNothing);
        expect(tester.takeException(), isNull);

        if (size == const Size(1170, 2532)) {
          await tester.tap(
            find.byKey(const Key('card_stack_play_pause_button')),
          );
          await tester.pump();
          expect(fakeCtrl.togglePlayPauseCalls, 1);

          await tester.drag(
            find.byKey(const Key('card_stack_artwork_deck')),
            const Offset(-140, 0),
          );
          await tester.pump();
          expect(fakeCtrl.skipNextCalls, 1);

          await tester.tap(find.byKey(const Key('card_stack_favorite_button')));
          await tester.pump();
          expect(favBursts, 0);
        }
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  test(
    'cardStackConcentricRingRadius and perimeter sampler stay concentric across circle-to-squircle morph',
    () {
      const ringHalf = 38.8;
      const innerSize = 62.0;
      const center = Offset(44.0, 44.0);

      // Paused (shapeMorph = 0.0): exact circle.
      final pausedCornerR = cardStackConcentricRingRadius(
        ringHalf: ringHalf,
        innerSize: innerSize,
        shapeMorph: 0.0,
      );
      expect(pausedCornerR, closeTo(ringHalf, 1e-6));

      // Playing (shapeMorph = 1.0): outer straight edge matches inner squircle.
      final playingCornerR = cardStackConcentricRingRadius(
        ringHalf: ringHalf,
        innerSize: innerSize,
        shapeMorph: 1.0,
      );
      const innerStraight = innerSize - 2.0 * (innerSize * 0.30);
      final outerStraight = 2.0 * (ringHalf - playingCornerR);
      expect(outerStraight, closeTo(innerStraight, 1e-6));

      // Verify cardinal points, closure, and unit normals on the squircle contour.
      final p0 = cardStackSampleRoundedSquarePerimeter(
        center: center,
        half: ringHalf,
        cornerRadius: playingCornerR,
        t: 0.0,
      );
      final p25 = cardStackSampleRoundedSquarePerimeter(
        center: center,
        half: ringHalf,
        cornerRadius: playingCornerR,
        t: 0.25,
      );
      final p50 = cardStackSampleRoundedSquarePerimeter(
        center: center,
        half: ringHalf,
        cornerRadius: playingCornerR,
        t: 0.50,
      );
      final p75 = cardStackSampleRoundedSquarePerimeter(
        center: center,
        half: ringHalf,
        cornerRadius: playingCornerR,
        t: 0.75,
      );
      final p100 = cardStackSampleRoundedSquarePerimeter(
        center: center,
        half: ringHalf,
        cornerRadius: playingCornerR,
        t: 1.0,
      );

      expect(p0.point.dx, closeTo(center.dx, 1e-5));
      expect(p0.point.dy, closeTo(center.dy - ringHalf, 1e-5));
      expect(p25.point.dx, closeTo(center.dx + ringHalf, 1e-5));
      expect(p25.point.dy, closeTo(center.dy, 1e-5));
      expect(p50.point.dx, closeTo(center.dx, 1e-5));
      expect(p50.point.dy, closeTo(center.dy + ringHalf, 1e-5));
      expect(p75.point.dx, closeTo(center.dx - ringHalf, 1e-5));
      expect(p75.point.dy, closeTo(center.dy, 1e-5));
      expect((p100.point - p0.point).distance, closeTo(0.0, 1e-5));

      for (var i = 0; i <= 40; i++) {
        final s = cardStackSampleRoundedSquarePerimeter(
          center: center,
          half: ringHalf,
          cornerRadius: playingCornerR,
          t: i / 40.0,
        );
        expect(s.normal.distance, closeTo(1.0, 1e-5));
      }
    },
  );

  testWidgets(
    'CardStackPlayerView renders upgraded MinX-M3E buttons cleanly across sizes without overflow',
    (tester) async {
      const track = MediaTrack(
        id: 'm3e_stack_track',
        title: 'Expressive Stack',
        artist: 'MinX Artist',
        album: 'M3E Album',
        provider: TrackProvider.ytmusic,
        videoId: 'm3e_stack_track',
      );
      const nextTrack = MediaTrack(
        id: 'm3e_stack_next',
        title: 'Next Wave',
        artist: 'MinX Artist',
        album: 'M3E Album',
        provider: TrackProvider.ytmusic,
        videoId: 'm3e_stack_next',
      );
      final fakeCtrl = _FakeCardStackAudioController(
        readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
        readFx: () => AudioFxState(),
        ytMusicClient: DirectYtMusicClient(),
        soundCloudClient: DirectSoundCloudClient(),
      );
      addTearDown(fakeCtrl.dispose);

      for (final isPlaying in const [true, false]) {
        for (final size in const [
          Size(1080, 1920), // 360x640 compact portrait
          Size(1170, 2532), // 390x844 standard portrait
          Size(2532, 1170), // 844x390 landscape
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 3.0;

          var moreTapped = 0;
          var appearanceTapped = 0;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                activeTrackLyricsProvider(track).overrideWith(
                  (ref) async => const LyricsDocument(
                    found: false,
                    source: 'test',
                    plainLyrics: '',
                    syncedLines: [],
                  ),
                ),
              ],
              child: MaterialApp(
                theme: SkiftTheme.dark(
                  uiStyle: AppUiStyle.minxM3e,
                  minxM3eVariant: MinxM3eVariant.material3Expressive,
                ),
                home: Scaffold(
                  body: CardStackPlayerView(
                    track: track,
                    playback: PlaybackState(
                      currentTrack: track,
                      queue: const [track, nextTrack],
                      queueIndex: 0,
                      isPlaying: isPlaying,
                      repeatMode: PlaybackRepeatMode.all,
                      position: const Duration(seconds: 88),
                      duration: const Duration(seconds: 236),
                    ),
                    controller: fakeCtrl,
                    fx: AudioFxState(),
                    atmosphere: CoverAtmosphere.fromSeedColor(
                      const Color(0xFF7C4DFF),
                    ),
                    adaptiveColorEnabled: true,
                    isFav: isPlaying,
                    isVideoStageActive: false,
                    showDoubleTapHeart: false,
                    onDismiss: () {},
                    onToggleFavorite: ({bool showBurst = false}) {},
                    onOpenAppearancePicker: () => appearanceTapped++,
                    onOpenMore: () => moreTapped++,
                    onOpenLyrics: () {},
                    onOpenFx: () {},
                    onOpenQueue: () {},
                    onOpenArtist: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 260));

          expect(tester.takeException(), isNull);
          expect(find.byType(MinxM3eExpressivePlayButton), findsOneWidget);
          expect(find.byType(MinxM3eExpressiveSkipButton), findsNWidgets(2));
          expect(find.byType(MinxM3eConnectedPillDock), findsOneWidget);
          expect(find.byType(MinxM3eTonalIconButton), findsWidgets);

          if (isPlaying && size == const Size(1170, 2532)) {
            await tester.tap(
              find.byKey(const Key('card_stack_top_more_button')),
            );
            await tester.pump();
            expect(moreTapped, 1);

            await tester.tap(
              find.byKey(const Key('card_stack_appearance_button')),
            );
            await tester.pump();
            expect(appearanceTapped, 1);
          }
        }
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
