import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/artwork_url_resolver.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/direct_lyrics_client.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/skift_api_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/kinetic_word_lyrics.dart';
import 'package:skift_app/features/player/widgets/player_appearance_selector.dart';
import 'package:skift_app/features/player/widgets/vinyl_deck_player_view.dart';
import 'package:skift_app/features/player/widgets/vinyl_player_svg_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestLyricsClient extends DirectLyricsClient {
  _TestLyricsClient() : super(ytMusicClient: DirectYtMusicClient(), enableDiskCache: false);
  int requests = 0;
  @override
  Future<LyricsDocument> fetchLyricsForTrack(
    MediaTrack track, {
    int? durationOverrideSec,
    bool forceRefresh = false,
    SkiftApiClient? optionalBackend,
  }) async {
    requests++;
    return const LyricsDocument.empty();
  }
}

class _FakeAppearanceAudioController extends SkiftAudioController {
  _FakeAppearanceAudioController({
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

  final ValueNotifier<Duration> _posNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );
  final List<Duration> seekCalls = <Duration>[];
  int togglePlayPauseCalls = 0;
  int skipPreviousCalls = 0;
  int skipNextCalls = 0;

  @override
  ValueListenable<Duration> get positionListenable => _posNotifier;

  @override
  Future<void> seek(Duration position) async {
    seekCalls.add(position);
    state = state.copyWith(position: position);
    _posNotifier.value = position;
  }

  // The platform player emits its initial idle state after construction.
  void startTestPlayback() => state = state.copyWith(isPlaying: true);

  @override
  Future<void> togglePlayPause() async {
    togglePlayPauseCalls++;
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  @override
  Future<void> skipPrevious() async {
    skipPreviousCalls++;
  }

  @override
  Future<void> skipNext() async {
    skipNextCalls++;
  }

  @override
  Future<void> applySoundLabFx(AudioFxState fx) async {}

  @override
  void dispose() {
    _posNotifier.dispose();
    super.dispose();
  }
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    // A player can release the native stream during teardown between tests.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.skift.app/audio_output_events'),
      (_) async => null,
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const sampleTrack = MediaTrack(
    id: 'kda_firestarter_01',
    title: 'FIRESTARTER',
    artist: 'K/DA, League of Legends',
    album: 'FIRESTARTER',
    provider: TrackProvider.local,
    localFilePath: '/music/firestarter.flac',
    durationSec: 201,
  );

  const hiResStream = ResolvedAudioStream(
    id: 'local_flac:firestarter',
    url: '/music/firestarter.flac',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'local_flac',
    providerId: 'local',
    bitrateKbps: 1965,
    sampleRateHz: 48000,
    bitDepth: 24,
    channels: 2,
    isLossless: true,
    isHiRes: true,
  );

  const sampleLyrics = LyricsDocument(
    found: true,
    source: 'test_lrc',
    plainLyrics: 'Crazy, out of order\nLight it up like a firestarter',
    syncedLines: [
      LyricLine(
        timestamp: Duration(seconds: 70),
        text: 'Crazy, out of order',
      ),
      LyricLine(
        timestamp: Duration(seconds: 90),
        text: 'Light it up like a firestarter burning bright across the night sky',
      ),
    ],
  );

  test(
    'MusicPlayerAppearance, vinylDeckSpinEnabled, vinylDeckFullCover & vinylDeckSpeed persist via SharedPreferences',
    () async {
      expect(
        MusicPlayerAppearance.fromId('vinyl_deck'),
        MusicPlayerAppearance.vinylDeck,
      );
      expect(
        MusicPlayerAppearance.fromId('immersive_glass'),
        MusicPlayerAppearance.immersiveGlass,
      );
      expect(
        MusicPlayerAppearance.fromId('unknown_id'),
        MusicPlayerAppearance.classic,
      );
      expect(VinylDeckSpeed.fromId('drift'), VinylDeckSpeed.drift);
      expect(VinylDeckSpeed.fromId('invalid'), VinylDeckSpeed.drift);
      expect(VinylDeckSpeed.drift.rpm, 6.0);
      expect(VinylDeckSpeed.slow.rpm, lessThan(VinylDeckSpeed.classic.rpm));

      final ctrl = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ctrl.state.playerAppearance, MusicPlayerAppearance.classic);
      expect(ctrl.state.vinylDeckSpinEnabled, isTrue);
      expect(ctrl.state.vinylDeckFullCover, isFalse);
      expect(ctrl.state.vinylDeckAtmosphereFx, isTrue);
      expect(ctrl.state.vinylDeckFlashingLyrics, isTrue);
      expect(ctrl.state.vinylDeckReduceGlow, isFalse);
      expect(ctrl.state.vinylDeckSpeed, VinylDeckSpeed.drift);

      await ctrl.setPlayerAppearance(MusicPlayerAppearance.vinylDeck);
      await ctrl.setVinylDeckSpinEnabled(false);
      await ctrl.setVinylDeckFullCover(true);
      await ctrl.setVinylDeckAtmosphereFx(false);
      await ctrl.setVinylDeckFlashingLyrics(false);
      await ctrl.setVinylDeckReduceGlow(true);
      await ctrl.setVinylDeckSpeed(VinylDeckSpeed.slow);

      final hydrated = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hydrated.state.playerAppearance, MusicPlayerAppearance.vinylDeck);
      expect(hydrated.state.vinylDeckSpinEnabled, isFalse);
      expect(hydrated.state.vinylDeckFullCover, isTrue);
      expect(hydrated.state.vinylDeckAtmosphereFx, isFalse);
      expect(hydrated.state.vinylDeckFlashingLyrics, isFalse);
      expect(hydrated.state.vinylDeckReduceGlow, isTrue);
      expect(hydrated.state.vinylDeckSpeed, VinylDeckSpeed.slow);
    },
  );

  testWidgets(
    'NowPlayingSheet switches live across Classic, Vinyl Deck, and Immersive with working sidebar controls',
    (tester) async {
      Future<void> pumpFrames([int ms = 380]) async {
        await tester.pump();
        await tester.pump(Duration(milliseconds: ms));
      }

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _FakeAppearanceAudioController fakeAudio;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioControllerProvider.overrideWith((ref) {
              fakeAudio = _FakeAppearanceAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: DirectYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: sampleTrack,
                  queue: [sampleTrack],
                  queueIndex: 0,
                  isPlaying: true,
                  position: Duration(seconds: 84),
                  duration: Duration(seconds: 201),
                  activeStream: hiResStream,
                ),
              );
              return fakeAudio;
            }),
            activeTrackLyricsProvider(sampleTrack).overrideWith(
              (ref) async => sampleLyrics,
            ),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await pumpFrames(160);

      // Starts on Classic appearance
      expect(find.byKey(const Key('now_playing_fullscreen_root')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_deck_player_root')), findsNothing);

      // Open More -> Player Appearance -> select Vinyl Deck
      await tester.tap(find.byKey(const Key('now_playing_more_button')));
      await pumpFrames();
      expect(find.byKey(const Key('now_playing_more_appearance')), findsOneWidget);

      await tester.tap(find.byKey(const Key('now_playing_more_appearance')));
      await pumpFrames();
      expect(find.byKey(const Key('now_playing_appearance_modal')), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('player_appearance_option_vinyl_deck')),
      );
      await pumpFrames(200);

      // Close appearance modal
      await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
      await pumpFrames();

      // Verify Vinyl Deck root, sidebar, stream telemetry, lyrics preview, pill-free SVG nav, no Music/Video toggle
      expect(find.byKey(const Key('vinyl_deck_player_root')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_backdrop')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_film_overlay')), findsOneWidget);
      expect(find.byKey(const Key('now_playing_collapse_button')), findsNothing);
      expect(find.byKey(const Key('now_playing_song_video_toggle')), findsNothing);
      expect(find.byKey(const Key('vinyl_deck_label_cover_art')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_deck_full_cover_art')), findsNothing);
      expect(find.byKey(const Key('vinyl_deck_realism_overlay')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_sidebar_controls')), findsOneWidget);
      expect(
        tester.getTopRight(find.byKey(const Key('vinyl_sidebar_controls'))).dx,
        closeTo(390.0, 0.5),
      );
      expect(find.byKey(const Key('vinyl_deck_disc_touch_area')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_playing_from_pill')), findsOneWidget);
      expect(find.textContaining('Playing from'), findsNothing);
      expect(find.text('ON DECK'), findsOneWidget);
      expect(find.byKey(const Key('vinyl_lyrics_preview_row')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_bottom_dock')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('vinyl_bottom_dock')),
          matching: find.byType(SvgPicture),
        ),
        findsNWidgets(3),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('vinyl_bottom_dock')),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(
        find.text('FLAC · 24-bit / 48 kHz · Lossless'),
        findsOneWidget,
      );
      expect(find.text('Standard Audio'), findsOneWidget);
      // Vinyl Lossless/Hi-Res footer badge uses the Apple Lossless SVG logo
      expect(
        find.descendant(
          of: find.byKey(const Key('vinyl_hires_footer_badge')),
          matching: find.byType(SvgPicture),
        ),
        findsOneWidget,
      );
      // Sidebar uses a Liquid Glass BackdropFilter surface inside its edge contour
      expect(
        find.descendant(
          of: find.byKey(const Key('vinyl_sidebar_controls')),
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
      );
      // Every control on the Vinyl Deck uses bespoke custom SVGs (zero Material Icons)
      expect(
        find.descendant(
          of: find.byKey(const Key('vinyl_deck_player_root')),
          matching: find.byType(Icon),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('vinyl_deck_player_root')),
          matching: find.byType(VinylPlayerSvgIcon),
        ),
        findsAtLeastNWidgets(16),
      );

      // Toggle Full-Fit Vinyl Cover ON and change Vinyl Spin Speed from Appearance sheet
      // Verify Full-Fit Vinyl Cover lives inside the unified Adaptive Player Theme section
      await tester.tap(find.byKey(const Key('vinyl_player_appearance_button')));
      await pumpFrames();
      expect(find.byKey(const Key('player_theme_toggles_section')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('player_theme_toggles_section')),
          matching: find.byKey(
            const Key('appearance_adaptive_player_theme_toggle'),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('player_theme_toggles_section')),
          matching: find.byKey(const Key('vinyl_deck_full_cover_toggle')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('player_theme_toggles_section')),
          matching: find.byKey(const Key('vinyl_deck_atmosphere_fx_toggle')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('player_theme_toggles_section')),
          matching: find.byKey(const Key('vinyl_deck_flashing_lyrics_toggle')),
        ),
        findsOneWidget,
      );
      // Vinyl Spin Speed, Tonearm Design, Vinyl Disc Design & Outer Vinyl Background
      // are housed in Vinyl Studio rather than the Vinyl Player appearance sheet.
      expect(find.byKey(const Key('vinyl_deck_speed_selector')), findsNothing);
      expect(
        find.byKey(const Key('vinyl_tonearm_style_brushed_s')),
        findsNothing,
      );
      expect(find.byKey(const Key('vinyl_disc_design_selector')), findsNothing);
      expect(
        find.byKey(const Key('vinyl_custom_outer_media_section')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('vinyl_deck_full_cover_toggle')));
      await pumpFrames(160);
      await tester.tap(find.byKey(const Key('vinyl_deck_atmosphere_fx_toggle')));
      await pumpFrames(160);
      expect(
        find.text('Static darkroom backdrop with particles off'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('vinyl_deck_flashing_lyrics_toggle')));
      await pumpFrames(160);
      expect(
        find.text('Curved flashing lyrics hidden on the vinyl rim'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
      await pumpFrames();
      expect(find.byKey(const Key('vinyl_deck_full_cover_art')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_deck_label_cover_art')), findsNothing);
      expect(find.byKey(const Key('vinyl_deck_realism_overlay')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_lyrics_preview_row')), findsNothing);
      expect(find.byKey(const Key('vinyl_sonic_visualizer')), findsOneWidget);

      // Verify More menu groups Full-Fit Vinyl Cover directly below Adaptive Player Theme
      await tester.tap(find.byKey(const Key('now_playing_more_button')));
      await pumpFrames();
      final adaptiveY = tester
          .getTopLeft(
            find.byKey(const Key('now_playing_more_adaptive_color_toggle')),
          )
          .dy;
      final fullCoverY = tester
          .getTopLeft(
            find.byKey(const Key('now_playing_more_vinyl_full_cover_toggle')),
          )
          .dy;
      expect(fullCoverY, greaterThan(adaptiveY));
      expect(
        find.byKey(const Key('now_playing_more_vinyl_atmosphere_fx_toggle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('now_playing_more_vinyl_flashing_lyrics_toggle')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
      await pumpFrames();

      // Exercise sidebar controls: previous track, next track, play/pause, favorite, spin lock
      await tester.tap(find.byKey(const Key('vinyl_sidebar_prev_button')));
      await pumpFrames(80);
      expect(fakeAudio.skipPreviousCalls, 1);

      await tester.tap(find.byKey(const Key('vinyl_sidebar_next_button')));
      await pumpFrames(80);
      expect(fakeAudio.skipNextCalls, 1);

      // Advance position to trigger curved lyric transition cleanly
      await fakeAudio.seek(const Duration(seconds: 94));
      await pumpFrames(320);

      await tester.tap(find.byKey(const Key('vinyl_sidebar_play_pause_button')));
      await pumpFrames(120);
      expect(fakeAudio.togglePlayPauseCalls, 1);

      await tester.tap(find.byKey(const Key('vinyl_sidebar_spin_toggle')));
      await pumpFrames(80);

      await tester.tap(find.byKey(const Key('vinyl_sidebar_favorite_button')));
      await pumpFrames(80);

      // Switch to Immersive Glass via top-right appearance button
      await tester.tap(find.byKey(const Key('vinyl_player_appearance_button')));
      await pumpFrames();
      await tester.tap(
        find.byKey(const Key('player_appearance_option_immersive_glass')),
      );
      await pumpFrames(200);
      await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
      await pumpFrames();

      expect(find.byKey(const Key('immersive_glass_player_root')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Vinyl Deck renders cleanly on compact 360x660 screens without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 660);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'vinyl_deck',
        'skift_minimal_color_scheme_v1': true,
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioControllerProvider.overrideWith((ref) {
              return _FakeAppearanceAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: DirectYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: sampleTrack,
                  queue: [sampleTrack],
                  queueIndex: 0,
                  isPlaying: false,
                  position: Duration(seconds: 42),
                  duration: Duration(seconds: 201),
                  activeStream: hiResStream,
                ),
              );
            }),
            activeTrackLyricsProvider(sampleTrack).overrideWith(
              (ref) async => sampleLyrics,
            ),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      expect(find.byKey(const Key('vinyl_deck_player_root')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_backdrop')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_film_overlay')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MusicPlayerAppearanceSelector renders all 3 preview cards and switches selection cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(360, 660);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      MusicPlayerAppearance? selectedCallback;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: MusicPlayerAppearanceSelector(
                  onSelected: (next) => selectedCallback = next,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(
        find.byKey(const Key('player_appearance_option_classic')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('player_appearance_option_vinyl_deck')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('player_appearance_option_immersive_glass')),
        findsOneWidget,
      );

      // Classic starts selected with animated smooth wavy border and no bottom horizontal line
      expect(
        find.byKey(const Key('player_appearance_selected_border_classic')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('player_appearance_selected_border_vinyl_deck')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('player_appearance_selection_bar')),
        findsNothing,
      );
      // Advance wavy border animation frames cleanly
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      // Even under Minimal Color Theme, preview cards retain their actual colors
      final vinylBoxes = tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byKey(const Key('player_appearance_option_vinyl_deck')),
          matching: find.byType(DecoratedBox),
        ),
      );
      final hasAccentGlow = vinylBoxes.any((box) {
        final dec = box.decoration;
        if (dec is! BoxDecoration) return false;
        final borderColor = dec.border?.top.color;
        if (borderColor == SkiftPalette.sunsetPeach ||
            borderColor == SkiftPalette.sunsetPeach.withAlpha(70) ||
            borderColor == SkiftPalette.sunsetPeach.withAlpha(210)) {
          return true;
        }
        return false;
      });
      expect(hasAccentGlow, isTrue);

      final classicContainers = tester.widgetList<Container>(
        find.descendant(
          of: find.byKey(const Key('player_appearance_option_classic')),
          matching: find.byType(Container),
        ),
      );
      final hasClassicAccent = classicContainers.any((c) {
        final dec = c.decoration;
        return dec is BoxDecoration && dec.color == SkiftPalette.sunsetPeach;
      });
      expect(hasClassicAccent, isTrue);

      await tester.tap(
        find.byKey(const Key('player_appearance_option_vinyl_deck')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(selectedCallback, MusicPlayerAppearance.vinylDeck);
      expect(
        find.byKey(const Key('player_appearance_selected_border_vinyl_deck')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('player_appearance_selected_border_classic')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Vinyl curved flashing lyrics highlight full line after commas and word-sync progressively past commas',
    () {
      const lineWithComma = LyricLine(
        timestamp: Duration(seconds: 70),
        text: 'Crazy, out of order, burning bright',
      );
      final lineResult = resolveVinylCurvedLyricSegments(
        line: lineWithComma,
        activeIndex: 0,
        effectiveMs: 72000,
      );
      expect(lineResult.primary, 'Crazy, out of order, burning bright');
      expect(lineResult.trailing, isEmpty);

      const wordSyncedWithComma = LyricLine(
        timestamp: Duration(seconds: 70),
        text: 'Crazy, out of order',
        words: [
          LyricWord(
            start: Duration(milliseconds: 70000),
            end: Duration(milliseconds: 70600),
            text: 'Crazy,',
          ),
          LyricWord(
            start: Duration(milliseconds: 70800),
            end: Duration(milliseconds: 71200),
            text: 'out',
          ),
          LyricWord(
            start: Duration(milliseconds: 71200),
            end: Duration(milliseconds: 71500),
            text: 'of',
          ),
          LyricWord(
            start: Duration(milliseconds: 71500),
            end: Duration(milliseconds: 72000),
            text: 'order',
          ),
        ],
      );
      final midWord = resolveVinylCurvedLyricSegments(
        line: wordSyncedWithComma,
        activeIndex: 0,
        effectiveMs: 71000,
      );
      expect(midWord.primary, 'Crazy, out');
      expect(midWord.trailing, 'of order');

      final endWord = resolveVinylCurvedLyricSegments(
        line: wordSyncedWithComma,
        activeIndex: 0,
        effectiveMs: 71600,
      );
      expect(endWord.fullText, 'Crazy, out of order');
      expect(endWord.primary, 'Crazy, out of order');
      expect(endWord.trailing, isEmpty);

      // Syllable-synced line (BetterLyrics / Apple TTML format with trailing spaces at word boundaries)
      const syllableSyncedLine = LyricLine(
        timestamp: Duration(seconds: 10),
        text: "I've been enough, burning",
        words: [
          LyricWord(
            start: Duration(milliseconds: 10000),
            end: Duration(milliseconds: 10300),
            text: "I've ",
          ),
          LyricWord(
            start: Duration(milliseconds: 10300),
            end: Duration(milliseconds: 10600),
            text: 'been ',
          ),
          LyricWord(
            start: Duration(milliseconds: 10600),
            end: Duration(milliseconds: 10800),
            text: 'e',
          ),
          LyricWord(
            start: Duration(milliseconds: 10800),
            end: Duration(milliseconds: 11100),
            text: 'nough, ',
          ),
          LyricWord(
            start: Duration(milliseconds: 11100),
            end: Duration(milliseconds: 11400),
            text: 'burn',
          ),
          LyricWord(
            start: Duration(milliseconds: 11400),
            end: Duration(milliseconds: 11700),
            text: 'ing',
          ),
        ],
      );
      final midSyllable = resolveVinylCurvedLyricSegments(
        line: syllableSyncedLine,
        activeIndex: 0,
        effectiveMs: 10650,
      );
      expect(midSyllable.fullText, "I've been enough, burning");
      expect(midSyllable.activeRuneCount, "I've been e".runes.length);

      final secondMidSyllable = resolveVinylCurvedLyricSegments(
        line: syllableSyncedLine,
        activeIndex: 0,
        effectiveMs: 11200,
      );
      expect(secondMidSyllable.fullText, "I've been enough, burning");
      expect(
        secondMidSyllable.activeRuneCount,
        "I've been enough, burn".runes.length,
      );

      // Single word split into syllables (no spaces anywhere)
      const singleWordSyllables = LyricLine(
        timestamp: Duration(seconds: 20),
        text: 'Firestarter',
        words: [
          LyricWord(
            start: Duration(milliseconds: 20000),
            end: Duration(milliseconds: 20300),
            text: 'Fire',
          ),
          LyricWord(
            start: Duration(milliseconds: 20300),
            end: Duration(milliseconds: 20600),
            text: 'star',
          ),
          LyricWord(
            start: Duration(milliseconds: 20600),
            end: Duration(milliseconds: 20900),
            text: 'ter',
          ),
        ],
      );
      final midSingle = resolveVinylCurvedLyricSegments(
        line: singleWordSyllables,
        activeIndex: 0,
        effectiveMs: 20400,
      );
      expect(midSingle.fullText, 'Firestarter');
      expect(midSingle.activeRuneCount, 'Firestar'.runes.length);
    },
  );

  test(
    'ArtworkUrlResolver detects landscape and 4:3 letterboxed YouTube thumbnails accurately',
    () {
      expect(
        ArtworkUrlResolver.isYoutubeVideoThumb(
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg',
        ),
        isTrue,
      );
      expect(
        ArtworkUrlResolver.isLetterboxedYoutubeThumb(
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg',
        ),
        isFalse,
      );
      expect(
        ArtworkUrlResolver.isLetterboxedYoutubeThumb(
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/sddefault.jpg',
        ),
        isTrue,
      );
      expect(
        ArtworkUrlResolver.isLetterboxedYoutubeThumb(
          'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
        ),
        isTrue,
      );
      expect(
        ArtworkUrlResolver.isYoutubeVideoThumb(
          'https://lh3.googleusercontent.com/abc=w544-h544-l90-rj',
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'Every VinylPlayerGlyph custom SVG parses and renders cleanly without exceptions',
    (tester) async {
      for (final glyph in VinylPlayerGlyph.values) {
        final markup = VinylPlayerSvgIcon.markupFor(glyph);
        expect(markup, contains('<svg'));
        expect(markup, contains('viewBox="0 0 24 24"'));
        expect(markup, contains('</svg>'));
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.black,
            body: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final glyph in VinylPlayerGlyph.values)
                  VinylPlayerSvgIcon(
                    glyph,
                    size: 24,
                    color: Colors.white,
                    glowColor: const Color(0xFF9B7BFF).withAlpha(110),
                    glowBlur: 10,
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        find.byType(SvgPicture),
        findsNWidgets(VinylPlayerGlyph.values.length),
      );
    },
  );

  testWidgets(
    'Vinyl Deck disables curved flashing lyrics when track is instrumental, plain-text only, or has no lyrics',
    (tester) async {
      // Pure gate logic checks
      expect(hasDisplayableVinylLyrics(null), isFalse);
      expect(hasDisplayableVinylLyrics(const LyricsDocument.empty()), isFalse);
      expect(
        hasDisplayableVinylLyrics(const LyricsDocument.empty(instrumental: true)),
        isFalse,
      );
      expect(
        hasDisplayableVinylLyrics(
          const LyricsDocument(
            found: true,
            source: 'lrclib',
            syncedLines: [],
            plainLyrics: 'Unsynced plain text lyrics line one\nLine two',
          ),
        ),
        isFalse,
      );
      expect(
        hasDisplayableVinylLyrics(
          const LyricsDocument(
            found: true,
            source: 'lrclib',
            instrumental: true,
            syncedLines: [
              LyricLine(timestamp: Duration.zero, text: 'Ignored'),
            ],
            plainLyrics: 'Ignored',
          ),
        ),
        isFalse,
      );
      expect(
        hasDisplayableVinylLyrics(
          const LyricsDocument(
            found: true,
            source: 'lrclib',
            syncedLines: [
              LyricLine(
                timestamp: Duration.zero,
                text: '♪',
                isInstrumental: true,
              ),
            ],
            plainLyrics: '',
          ),
        ),
        isFalse,
      );
      expect(
        hasDisplayableVinylLyrics(sampleLyrics, isLive: true),
        isFalse,
      );
      expect(hasDisplayableVinylLyrics(sampleLyrics), isTrue);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'vinyl_deck',
      });

      Future<void> pumpVinylWithLyrics(LyricsDocument doc) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audioControllerProvider.overrideWith((ref) {
                return _FakeAppearanceAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: sampleTrack,
                    queue: [sampleTrack],
                    queueIndex: 0,
                    isPlaying: true,
                    position: Duration(seconds: 30),
                    duration: Duration(seconds: 201),
                    activeStream: hiResStream,
                  ),
                );
              }),
              activeTrackLyricsProvider(sampleTrack).overrideWith(
                (ref) async => doc,
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
      }

      // 1. Instrumental track -> curved flashing lyrics disabled
      await pumpVinylWithLyrics(const LyricsDocument.empty(instrumental: true));
      expect(find.byKey(const Key('vinyl_deck_player_root')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_backdrop')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_film_overlay')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_lyrics_preview_row')), findsNothing);
      expect(find.byKey(const Key('vinyl_neon_scrubber')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. Plain-text-only lyrics -> curved flashing lyrics disabled
      await pumpVinylWithLyrics(
        const LyricsDocument(
          found: true,
          source: 'lrclib',
          syncedLines: [],
          plainLyrics: 'Plain unsynced verse\nSecond line',
        ),
      );
      expect(find.byKey(const Key('vinyl_deck_player_root')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_backdrop')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_film_overlay')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_lyrics_preview_row')), findsNothing);
      expect(tester.takeException(), isNull);

      // 3. No lyrics found -> curved flashing lyrics disabled
      await pumpVinylWithLyrics(const LyricsDocument.empty());
      expect(find.byKey(const Key('vinyl_deck_player_root')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_backdrop')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_nostalgic_film_overlay')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_lyrics_preview_row')), findsNothing);
      expect(tester.takeException(), isNull);

      // 4. First synced line stays hidden during intro & idle 0:00, and only
      //    appears once playback reaches its timestamp.
      expect(
        resolveActiveVinylLyricLine(
          doc: sampleLyrics,
          position: Duration.zero,
          isPlaying: false,
        ),
        isNull,
      );
      expect(
        resolveActiveVinylLyricLine(
          doc: sampleLyrics,
          position: const Duration(seconds: 25),
          isPlaying: true,
        ),
        isNull,
      );
      final firstActive = resolveActiveVinylLyricLine(
        doc: sampleLyrics,
        position: const Duration(seconds: 70),
        isPlaying: true,
      );
      expect(firstActive, isNotNull);
      expect(firstActive!.index, 0);
      expect(firstActive.line.text, 'Crazy, out of order');

      // Even if a track's first lyric starts at 0:00, do not show while idle
      const zeroStartLyrics = LyricsDocument(
        found: true,
        source: 'test_lrc',
        plainLyrics: 'Opening line',
        syncedLines: [
          LyricLine(timestamp: Duration.zero, text: 'Opening line'),
        ],
      );
      expect(
        resolveActiveVinylLyricLine(
          doc: zeroStartLyrics,
          position: Duration.zero,
          isPlaying: false,
        ),
        isNull,
      );
      expect(
        resolveActiveVinylLyricLine(
          doc: zeroStartLyrics,
          position: Duration.zero,
          isPlaying: true,
        )?.line.text,
        'Opening line',
      );

      // 5. Nostalgic light loop is mathematically seamless at t=0.0 and t=1.0
      final startMote = evalSeamlessNostalgicMote(
        t: 0.0,
        baseX: 180,
        baseY: 240,
        driftX: 24,
        driftY: 16,
        phase: 1.7,
        harmonicX: 1,
        harmonicY: 2,
        twinkleHarmonic: 2,
      );
      final endMote = evalSeamlessNostalgicMote(
        t: 1.0,
        baseX: 180,
        baseY: 240,
        driftX: 24,
        driftY: 16,
        phase: 1.7,
        harmonicX: 1,
        harmonicY: 2,
        twinkleHarmonic: 2,
      );
      expect(endMote.x, closeTo(startMote.x, 1e-9));
      expect(endMote.y, closeTo(startMote.y, 1e-9));
      expect(endMote.opacity, closeTo(startMote.opacity, 1e-9));
    },
  );

  Future<(_FakeAppearanceAudioController, AppSettingsNotifier)> pumpPlayer(
    WidgetTester tester,
    MusicPlayerAppearance appearance, {
    LyricsDocument lyrics = sampleLyrics,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'skift_player_appearance_v1': appearance.id,
    });
    final settings = AppSettingsNotifier();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    late _FakeAppearanceAudioController audio;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appSettingsProvider.overrideWith((ref) => settings),
          audioControllerProvider.overrideWith((ref) {
            audio = _FakeAppearanceAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(
                currentTrack: sampleTrack,
                queue: [sampleTrack],
                queueIndex: 0,
                isPlaying: true,
                position: Duration(seconds: 84),
                duration: Duration(seconds: 201),
                activeStream: hiResStream,
              ),
            );
            return audio;
          }),
          activeTrackLyricsProvider(sampleTrack).overrideWith(
            (ref) async => lyrics,
          ),
        ],
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const NowPlayingSheet(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    audio.startTestPlayback();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    return (audio, settings);
  }

  testWidgets('Phase 8 lyrics family releases skipped tracks', (tester) async {
    final client = _TestLyricsClient();
    final container = ProviderContainer(
      overrides: [
        directLyricsClientProvider.overrideWithValue(client),
        audioControllerProvider.overrideWith(
          (ref) => _FakeAppearanceAudioController(
            readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
            readFx: () => ref.read(audioFxProvider),
            ytMusicClient: DirectYtMusicClient(),
            soundCloudClient: DirectSoundCloudClient(),
            initialState: const PlaybackState(currentTrack: sampleTrack),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final provider = activeTrackLyricsProvider(sampleTrack);
    final sub = container.listen(provider, (_, __) {});
    await tester.pump();
    expect(client.requests, 1);
    expect(container.exists(provider), isTrue);
    sub.close();
    await tester.pump(Duration.zero);
    expect(container.exists(provider), isFalse);
  });

  testWidgets('Phase 6 Card Stack gates paint and stops while paused',
      (tester) async {
    final (audio, settings) =
        await pumpPlayer(tester, MusicPlayerAppearance.cardStack);
    await settings.setCardStackGlassStyle(CardStackGlassStyle.mesh);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final mesh = find.byKey(const Key('card_stack_mesh_paint'));
    final meshPainter = tester.widget<CustomPaint>(mesh).painter!;
    final wave = find.byKey(const Key('card_stack_wave_paint'));
    final paint = tester.widget<CustomPaint>(wave).painter!;
    var frames = 0;
    void count() => frames++;
    paint.addListener(count);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 8333));
    }
    expect(frames, inInclusiveRange(14, 15));
    expect(tester.widget<CustomPaint>(mesh).painter, same(meshPainter));
    expect(tester.widget<CustomPaint>(wave).painter, same(paint));
    tester.view.physicalSize = const Size(420, 890);
    await tester.pump();
    expect(tester.takeException(), isNull);

    final context = tester.element(wave);
    showDialog<void>(context: context, builder: (_) => const AlertDialog());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final covered = frames;
    await tester.pump(const Duration(seconds: 2));
    expect(frames, covered);
    Navigator.of(context).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(frames, greaterThan(covered));
    await audio.togglePlayPause();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final paused = frames;
    await tester.pump(const Duration(seconds: 2));
    expect(frames, paused);
    paint.removeListener(count);
    tester.binding.debugAssertNoTransientCallbacks('Card Stack paused');
  });

  testWidgets('Phase 7 Aurelia shares cadence and retains lyric text',
      (tester) async {
    final (audio, _) = await pumpPlayer(tester, MusicPlayerAppearance.aurelia);
    await tester.pump(const Duration(milliseconds: 100));
    final sweep = find.byKey(const Key('aurelia_sweep'));
    final text = find.descendant(of: sweep, matching: find.byType(Text));
    final original = tester.widget<Text>(text);
    final progress = tester.widget<ValueListenableBuilder<double>>(sweep).valueListenable;
    final before = progress.value;
    final beacon = find.byKey(const Key('aurelia_cadence'));
    final painter = tester.widget<CustomPaint>(beacon).painter!;
    var repaints = 0;
    void count() => repaints++;
    painter.addListener(count);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(progress.value, greaterThan(before));
    expect(repaints, greaterThan(0));
    expect(tester.widget<Text>(text), same(original));
    expect(tester.widget<CustomPaint>(beacon).painter, same(painter));
    expect(find.byKey(const Key('aurelia_atmosphere')), findsOneWidget);
    await audio.togglePlayPause();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final paused = repaints;
    await tester.pump(const Duration(seconds: 2));
    expect(repaints, paused);
    tester.binding.debugAssertNoTransientCallbacks('Aurelia paused');
    await audio.seek(const Duration(seconds: 92));
    await tester.pump();
    expect(tester.widget<Text>(text).data, sampleLyrics.syncedLines.last.text);
    painter.removeListener(count);
  });

  testWidgets('Stack paints word progress without rebuilding the active line',
      (tester) async {
    const doc = LyricsDocument(
      found: true,
      source: 'test',
      plainLyrics: 'One two',
      syncedLines: [
        LyricLine(
          timestamp: Duration(seconds: 82),
          text: 'One two',
          words: [
            LyricWord(
              start: Duration(seconds: 82),
              end: Duration(seconds: 85),
              text: 'One ',
            ),
            LyricWord(
              start: Duration(seconds: 85),
              end: Duration(seconds: 87),
              text: 'two',
            ),
          ],
        ),
      ],
    );
    final (audio, _) = await pumpPlayer(
      tester,
      MusicPlayerAppearance.cardStack,
      lyrics: doc,
    );
    final lyrics = find.byKey(const Key('card_stack_lyric_word_sync'));
    await tester.pump(const Duration(milliseconds: 600));
    await audio.seek(const Duration(milliseconds: 84950));
    await tester.pump();
    final settled = tester.widget<KineticWordSyncParagraph>(lyrics);
    expect(settled.effectiveMs, lessThan(85000));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.widget<KineticWordSyncParagraph>(lyrics), same(settled));
    }
    expect(settled.effectiveMs, greaterThan(85000));
    expect(tester.takeException(), isNull);
  });

  for (final appearance in [
    MusicPlayerAppearance.aurelia,
    MusicPlayerAppearance.cardStack,
  ]) {
    testWidgets('${appearance.label} lyrics follow a seek on modal dismissal',
        (tester) async {
      const doc = LyricsDocument(
        found: true,
        source: 'test',
        plainLyrics: 'Before\nMiddle\nAfter',
        syncedLines: [
          LyricLine(timestamp: Duration(seconds: 82), text: 'Before'),
          LyricLine(timestamp: Duration(seconds: 87), text: 'Middle'),
          LyricLine(timestamp: Duration(seconds: 90), text: 'After'),
        ],
      );
      final (audio, _) = await pumpPlayer(tester, appearance, lyrics: doc);
      final preview = find.byKey(
        appearance == MusicPlayerAppearance.aurelia
            ? const Key('aurelia_lyrics_preview')
            : const Key('card_stack_flash_lyrics'),
      );
      Finder line(String text) => find.descendant(
            of: preview,
            matching: find.text(text, findRichText: true),
          );
      expect(line('Before'), findsWidgets);
      final context = tester.element(preview);
      showDialog<void>(context: context, builder: (_) => const AlertDialog());
      await tester.pump();
      await audio.seek(const Duration(seconds: 91));
      await tester.pump(const Duration(seconds: 2));
      expect(line('Before'), findsWidgets);
      expect(line('After'), findsNothing);
      Navigator.of(context).pop();
      await tester.pump();
      expect(line('After'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Vinyl Deck pauses idle motion but tracks scratches immediately',
      (tester) async {
    final (audio, _) =
        await pumpPlayer(tester, MusicPlayerAppearance.vinylDeck);
    final rotation = find.byKey(const Key('vinyl_deck_rotation'));
    double angle() {
      final matrix = tester.widget<Transform>(rotation).transform;
      return math.atan2(matrix.entry(1, 0), matrix.entry(0, 0));
    }

    await audio.togglePlayPause();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    final parked = angle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(angle(), parked);
    tester.binding.debugAssertNoTransientCallbacks('paused');

    final area = find.byKey(const Key('vinyl_deck_disc_touch_area'));
    final center = tester.getCenter(area);
    final gesture = await tester.startGesture(center + const Offset(32, 18));
    await gesture.moveBy(const Offset(-48, 0));
    await tester.pump(const Duration(milliseconds: 8));
    for (var i = 0; i < 4; i++) {
      final before = angle();
      await gesture.moveBy(const Offset(-6, 0));
      await tester.pump(const Duration(milliseconds: 8));
      expect(angle(), isNot(before));
    }
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(audio.seekCalls, isNotEmpty);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Vinyl Deck reuses prewarmed arc images and releases stale handles',
      (tester) async {
    final previous = ui.Image.onCreate;
    final images = <ui.Image>[];
    ui.Image.onCreate = (image) {
      previous?.call(image);
      if (StackTrace.current.toString().contains('_bakeArcTexture')) {
        images.add(image);
      }
    };
    addTearDown(() => ui.Image.onCreate = previous);
    final (audio, _) =
        await pumpPlayer(tester, MusicPlayerAppearance.vinylDeck);
    await tester.pump(const Duration(milliseconds: 650));
    List<ui.Image> alive() =>
        images.where((image) => !image.debugDisposed).toList();
    final prepared = alive();
    expect(prepared, hasLength(4));
    final count = images.length;
    await audio.seek(const Duration(seconds: 91));
    await tester.pump(const Duration(milliseconds: 40));
    expect(images, hasLength(count));
    await tester.pump(const Duration(milliseconds: 600));
    expect(alive(), orderedEquals(prepared.skip(2)));

    await audio.seek(const Duration(seconds: 83));
    await tester.pump(const Duration(milliseconds: 70));
    await tester.pump(const Duration(milliseconds: 600));
    final oldSize = alive();
    expect(oldSize, hasLength(4));
    tester.view.physicalSize = const Size(420, 890);
    await tester.pump();
    await tester.pump();
    expect(oldSize.every((image) => image.debugDisposed), isTrue);
    expect(alive(), hasLength(4));
    await audio.seek(const Duration(seconds: 91));
    await audio.seek(const Duration(seconds: 83));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(alive(), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Vinyl Deck resumes rotation from the audio delta after a dialog',
      (tester) async {
    final (audio, settings) =
        await pumpPlayer(tester, MusicPlayerAppearance.vinylDeck);
    final rotation = find.byKey(const Key('vinyl_deck_rotation'));
    double angle() {
      final matrix = tester.widget<Transform>(rotation).transform;
      return math.atan2(matrix.entry(1, 0), matrix.entry(0, 0));
    }

    final context = tester.element(rotation);
    showDialog<void>(context: context, builder: (_) => const AlertDialog());
    await tester.pump();
    final frozen = angle();
    await audio.seek(const Duration(seconds: 86));
    await tester.pump(const Duration(seconds: 7));
    expect(angle(), frozen);
    Navigator.of(context).pop();
    await tester.pump();
    final turns = 2 * settings.state.vinylDeckSpeed.revolutionsPerSecond;
    final expected = frozen + turns * 2 * math.pi;
    expect(math.sin(angle()), closeTo(math.sin(expected), 1e-6));
    expect(math.cos(angle()), closeTo(math.cos(expected), 1e-6));
    final resumed = angle();
    await tester.pump(const Duration(milliseconds: 16));
    expect(angle(), closeTo(resumed, 1e-6));
    final deck = tester.widget<VinylDeckPlayerView>(
      find.byType(VinylDeckPlayerView),
    );
    expect(deck.playback.isPlaying, isTrue);
    expect(deck.ncsVisualizer.enabled, isFalse);
    expect(deck.isVideoStageActive, isFalse);
    expect(TickerMode.valuesOf(tester.element(rotation)).enabled, isTrue);
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(angle(), isNot(resumed));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Vinyl Deck uses full-left vinyl / right-controls split layout in mobile landscape and scales cleanly on 320x568 portrait',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'vinyl_deck',
        'skift_minimal_color_scheme_v1': false,
      });

      final settingsCtrl = AppSettingsNotifier();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      expect(settingsCtrl.state.playerAppearance, MusicPlayerAppearance.vinylDeck);
      expect(settingsCtrl.state.minimalColorScheme, isFalse);

      Future<void> pumpAtSize(Size size) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appSettingsProvider.overrideWith((ref) => settingsCtrl),
              audioControllerProvider.overrideWith((ref) {
                return _FakeAppearanceAudioController(
                  readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                  readFx: () => ref.read(audioFxProvider),
                  ytMusicClient: DirectYtMusicClient(),
                  soundCloudClient: DirectSoundCloudClient(),
                  initialState: const PlaybackState(
                    currentTrack: sampleTrack,
                    queue: [sampleTrack],
                    queueIndex: 0,
                    isPlaying: true,
                    position: Duration(seconds: 84),
                    duration: Duration(seconds: 201),
                    activeStream: hiResStream,
                  ),
                );
              }),
              activeTrackLyricsProvider(sampleTrack).overrideWith(
                (ref) async => sampleLyrics,
              ),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(minimal: false),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
      }

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Mobile Landscape (844x390): full uncropped vinyl on left, turntable console + right-edge sidebar with ZERO doubled controls
      await pumpAtSize(const Size(844, 390));
      expect(find.byKey(const Key('vinyl_deck_player_root')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_deck_split_layout')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_sidebar_controls')), findsOneWidget);
      expect(
        find.byKey(const Key('vinyl_turntable_console_strip')),
        findsOneWidget,
      );
      // Zero duplicated bottom Prev / Play-Pause / Next in landscape
      expect(find.byKey(const Key('now_playing_prev_button')), findsNothing);
      expect(find.byKey(const Key('now_playing_play_pause')), findsNothing);
      expect(find.byKey(const Key('now_playing_next_button')), findsNothing);
      // Each sidebar control appears exactly once (no top-bar duplicates)
      expect(
        find.byKey(const Key('vinyl_sidebar_play_pause_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('vinyl_sidebar_spin_toggle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('vinyl_sidebar_favorite_button')),
        findsOneWidget,
      );
      final discRect = tester.getRect(
        find.byKey(const Key('vinyl_deck_disc_touch_area')),
      );
      final controlsRect = tester.getRect(
        find.byKey(const Key('vinyl_deck_split_layout')),
      );
      expect(discRect.left, greaterThanOrEqualTo(0.0));
      expect(discRect.center.dx, lessThan(422.0));
      expect(controlsRect.left, greaterThan(discRect.center.dx));
      expect(find.byKey(const Key('vinyl_bottom_dock')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. Compact Mobile Landscape (640x360): sidebar + console fit with zero overflow
      await pumpAtSize(const Size(640, 360));
      expect(find.byKey(const Key('vinyl_deck_split_layout')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_sidebar_controls')), findsOneWidget);
      expect(
        find.byKey(const Key('vinyl_turntable_console_strip')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('now_playing_play_pause')), findsNothing);
      expect(tester.takeException(), isNull);

      // 3. Tiny Mobile Portrait (320x568): portrait layout, zero overflow
      await pumpAtSize(const Size(320, 568));
      expect(find.byKey(const Key('vinyl_deck_split_layout')), findsNothing);
      expect(find.byKey(const Key('vinyl_sidebar_controls')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Vinyl Deck Reduce Glow setting toggles cleanly in selector and More menu and lowers glow intensity',
    (tester) async {
      expect(resolveVinylDeckGlowScale(reduceGlow: false), 1.0);
      expect(
        resolveVinylDeckGlowScale(reduceGlow: true),
        lessThan(0.5),
      );

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'vinyl_deck',
        'skift_minimal_color_scheme_v1': false,
      });

      final settingsCtrl = AppSettingsNotifier();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      expect(settingsCtrl.state.vinylDeckReduceGlow, isFalse);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appSettingsProvider.overrideWith((ref) => settingsCtrl),
            audioControllerProvider.overrideWith((ref) {
              return _FakeAppearanceAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: DirectYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: sampleTrack,
                  queue: [sampleTrack],
                  queueIndex: 0,
                  isPlaying: true,
                  position: Duration(seconds: 84),
                  duration: Duration(seconds: 201),
                  activeStream: hiResStream,
                ),
              );
            }),
            activeTrackLyricsProvider(sampleTrack).overrideWith(
              (ref) async => sampleLyrics,
            ),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: false),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      BoxShadow readConsoleGlowShadow() {
        final consoleContainer = tester.widget<Container>(
          find
              .descendant(
                of: find.byKey(const Key('vinyl_turntable_console_strip')),
                matching: find.byType(Container),
              )
              .first,
        );
        final decoration = consoleContainer.decoration! as BoxDecoration;
        return decoration.boxShadow!.first;
      }

      VinylPlayerSvgIcon readSidebarHeartIcon() {
        return tester.widget<VinylPlayerSvgIcon>(
          find.descendant(
            of: find.byKey(const Key('vinyl_sidebar_favorite_button')),
            matching: find.byType(VinylPlayerSvgIcon),
          ),
        );
      }

      final fullGlowShadow = readConsoleGlowShadow();
      final fullHeartGlow = readSidebarHeartIcon();

      // Open Appearance sheet and enable Reduce Glow
      await tester.tap(find.byKey(const Key('vinyl_player_appearance_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(
        find.byKey(const Key('vinyl_deck_reduce_glow_toggle')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('vinyl_deck_reduce_glow_toggle')),
      );
      await tester.tap(find.byKey(const Key('vinyl_deck_reduce_glow_toggle')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(settingsCtrl.state.vinylDeckReduceGlow, isTrue);

      final reducedGlowShadow = readConsoleGlowShadow();
      final reducedHeartGlow = readSidebarHeartIcon();
      expect(
        reducedGlowShadow.color.a,
        lessThan(fullGlowShadow.color.a),
      );
      expect(
        reducedGlowShadow.blurRadius,
        lessThan(fullGlowShadow.blurRadius),
      );
      expect(
        reducedHeartGlow.glowBlur,
        lessThan(fullHeartGlow.glowBlur),
      );

      // Close Appearance modal, open More sheet, and toggle Reduce Glow back off
      await tester.tap(find.byKey(const Key('now_playing_modal_close_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));

      await tester.tap(find.byKey(const Key('now_playing_more_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(
        find.byKey(const Key('now_playing_more_vinyl_reduce_glow_toggle')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('now_playing_more_vinyl_reduce_glow_toggle')),
      );
      await tester.tap(
        find.byKey(const Key('now_playing_more_vinyl_reduce_glow_toggle')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(settingsCtrl.state.vinylDeckReduceGlow, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Vinyl kinetic word-sync evaluator drives liquid sub-word sweep, spring lift, sustained shimmer & cooldown',
    () {
      const syllableLine = LyricLine(
        timestamp: Duration(milliseconds: 10000),
        text: 'Firestarter burns bright',
        words: [
          LyricWord(
            start: Duration(milliseconds: 10000),
            end: Duration(milliseconds: 10260),
            text: 'Fire',
          ),
          LyricWord(
            start: Duration(milliseconds: 10260),
            end: Duration(milliseconds: 10520),
            text: 'star',
          ),
          LyricWord(
            start: Duration(milliseconds: 10520),
            end: Duration(milliseconds: 10800),
            text: 'ter ',
          ),
          LyricWord(
            start: Duration(milliseconds: 10800),
            end: Duration(milliseconds: 11500),
            text: 'burns ',
          ),
          LyricWord(
            start: Duration(milliseconds: 11500),
            end: Duration(milliseconds: 11500), // zero-duration tag fallback
            text: 'bright',
          ),
        ],
      );

      final resolved = resolveVinylCurvedWordSpans(
        line: syllableLine,
        activeIndex: 0,
        nextLineStartMs: 13000,
      );
      expect(resolved.hasWordSync, isTrue);
      expect(resolved.fullText, 'Firestarter burns bright');
      expect(resolved.spans.length, 5);
      // Zero-duration final word gets inferred positive duration
      expect(resolved.spans.last.durationMs, greaterThanOrEqualTo(160));
      // Sustained word ("burns ", 700ms) is flagged as sustained
      final sustainedSpan = resolved.spans[3];
      expect(sustainedSpan.isSustained, isTrue);

      // 1. Far before start: upcoming receded state
      final upcoming = evalVinylWordGlyphKinetic(
        runeIndex: sustainedSpan.startRune,
        span: sustainedSpan,
        effectiveMs: sustainedSpan.startMs - 200,
        reduceMotion: false,
      );
      expect(upcoming.fill, 0.0);
      expect(upcoming.scale, lessThan(1.0));
      expect(upcoming.radialLiftPx, 0.0);

      // 2. Just before start (-30ms): subtle anticipation coil inward
      final anticipation = evalVinylWordGlyphKinetic(
        runeIndex: sustainedSpan.startRune,
        span: sustainedSpan,
        effectiveMs: sustainedSpan.startMs - 30,
        reduceMotion: false,
      );
      expect(anticipation.fill, 0.0);
      expect(anticipation.radialLiftPx, lessThan(0.0));

      // 3. Mid-word liquid sweep: leading rune is ahead of trailing rune
      final midTime = sustainedSpan.startMs + 220;
      final firstRuneMid = evalVinylWordGlyphKinetic(
        runeIndex: sustainedSpan.startRune,
        span: sustainedSpan,
        effectiveMs: midTime,
        reduceMotion: false,
      );
      final lastRuneMid = evalVinylWordGlyphKinetic(
        runeIndex: sustainedSpan.endRune - 1,
        span: sustainedSpan,
        effectiveMs: midTime,
        reduceMotion: false,
      );
      expect(firstRuneMid.fill, greaterThan(lastRuneMid.fill));
      expect(firstRuneMid.radialLiftPx, greaterThan(2.0));
      expect(firstRuneMid.scale, greaterThan(1.05));

      // 4. Held sustained note produces positive harmonic vocal shimmer
      final heldState = evalVinylWordGlyphKinetic(
        runeIndex: sustainedSpan.startRune,
        span: sustainedSpan,
        effectiveMs: sustainedSpan.startMs + 420,
        reduceMotion: false,
      );
      expect(heldState.shimmer, greaterThan(0.0));

      // 5. After word end: graceful cooldown settling above upcoming baseline
      final cooledNear = evalVinylWordGlyphKinetic(
        runeIndex: sustainedSpan.startRune,
        span: sustainedSpan,
        effectiveMs: sustainedSpan.endMs + 40,
        reduceMotion: false,
      );
      final cooledLater = evalVinylWordGlyphKinetic(
        runeIndex: sustainedSpan.startRune,
        span: sustainedSpan,
        effectiveMs: sustainedSpan.endMs + 600,
        reduceMotion: false,
      );
      expect(cooledNear.fill, 1.0);
      expect(cooledNear.hotness, greaterThan(cooledLater.hotness));
      expect(cooledLater.radialLiftPx, closeTo(0.75, 0.25));

      // 6. reduceMotion preserves liquid fill while neutralizing physical lift/tilt
      final reduced = evalVinylWordGlyphKinetic(
        runeIndex: sustainedSpan.startRune,
        span: sustainedSpan,
        effectiveMs: midTime,
        reduceMotion: true,
      );
      expect(reduced.fill, greaterThan(0.0));
      expect(reduced.radialLiftPx, 0.0);
      expect(reduced.scale, 1.0);
      expect(reduced.tiltRad, 0.0);

      // 7. Line-synced roving sheen lifts characters near the phrase wave
      final sheenPeak = evalVinylLineSyncGlyphKinetic(
        runeIndex: 5,
        totalRunes: 12,
        lineStartMs: 1000,
        lineEndMs: 3000,
        effectiveMs: 1900,
        reduceMotion: false,
      );
      expect(sheenPeak.fill, 1.0);
      expect(sheenPeak.radialLiftPx, greaterThan(0.6));
      expect(sheenPeak.scale, greaterThan(1.0));
    },
  );

  testWidgets(
    'Vinyl Deck renders word-synced kinetic curved lyrics across mid-word sweeps and line transitions cleanly',
    (tester) async {
      const wordSyncedDoc = LyricsDocument(
        found: true,
        source: 'betterlyrics',
        plainLyrics: 'Light it up like a firestarter\nBurning through the midnight sky',
        syncedLines: [
          LyricLine(
            timestamp: Duration(milliseconds: 10000),
            endTime: Duration(milliseconds: 12400),
            text: 'Light it up like a firestarter',
            words: [
              LyricWord(
                start: Duration(milliseconds: 10000),
                end: Duration(milliseconds: 10400),
                text: 'Light ',
              ),
              LyricWord(
                start: Duration(milliseconds: 10400),
                end: Duration(milliseconds: 10650),
                text: 'it ',
              ),
              LyricWord(
                start: Duration(milliseconds: 10650),
                end: Duration(milliseconds: 10950),
                text: 'up ',
              ),
              LyricWord(
                start: Duration(milliseconds: 10950),
                end: Duration(milliseconds: 11250),
                text: 'like ',
              ),
              LyricWord(
                start: Duration(milliseconds: 11250),
                end: Duration(milliseconds: 11400),
                text: 'a ',
              ),
              LyricWord(
                start: Duration(milliseconds: 11400),
                end: Duration(milliseconds: 12300),
                text: 'firestarter',
              ),
            ],
          ),
          LyricLine(
            timestamp: Duration(milliseconds: 12500),
            endTime: Duration(milliseconds: 15200),
            text: 'Burning through the midnight sky tonight forevermore',
            words: [
              LyricWord(
                start: Duration(milliseconds: 12500),
                end: Duration(milliseconds: 13000),
                text: 'Burning ',
              ),
              LyricWord(
                start: Duration(milliseconds: 13000),
                end: Duration(milliseconds: 13400),
                text: 'through ',
              ),
              LyricWord(
                start: Duration(milliseconds: 13400),
                end: Duration(milliseconds: 13650),
                text: 'the ',
              ),
              LyricWord(
                start: Duration(milliseconds: 13650),
                end: Duration(milliseconds: 14150),
                text: 'midnight ',
              ),
              LyricWord(
                start: Duration(milliseconds: 14150),
                end: Duration(milliseconds: 14550),
                text: 'sky ',
              ),
              LyricWord(
                start: Duration(milliseconds: 14550),
                end: Duration(milliseconds: 14900),
                text: 'tonight ',
              ),
              LyricWord(
                start: Duration(milliseconds: 14900),
                end: Duration(milliseconds: 15200),
                text: 'forevermore',
              ),
            ],
          ),
        ],
      );

      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'vinyl_deck',
        'skift_minimal_color_scheme_v1': false,
      });

      final settingsCtrl = AppSettingsNotifier();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );

      late _FakeAppearanceAudioController fakeAudio;

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appSettingsProvider.overrideWith((ref) => settingsCtrl),
            audioControllerProvider.overrideWith((ref) {
              fakeAudio = _FakeAppearanceAudioController(
                readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
                readFx: () => ref.read(audioFxProvider),
                ytMusicClient: DirectYtMusicClient(),
                soundCloudClient: DirectSoundCloudClient(),
                initialState: const PlaybackState(
                  currentTrack: sampleTrack,
                  queue: [sampleTrack],
                  queueIndex: 0,
                  isPlaying: true,
                  position: Duration(milliseconds: 10200),
                  duration: Duration(seconds: 201),
                  activeStream: hiResStream,
                ),
              );
              return fakeAudio;
            }),
            activeTrackLyricsProvider(sampleTrack).overrideWith(
              (ref) async => wordSyncedDoc,
            ),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: false),
            home: const NowPlayingSheet(),
          ),
        ),
      );

      // Step through mid-word liquid sweep, sustained final word, and 2-row line transition
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byKey(const Key('vinyl_lyrics_preview_row')), findsOneWidget);

      await fakeAudio.seek(const Duration(milliseconds: 11750));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump(const Duration(milliseconds: 40));

      // Transition into 2-row wrapped word-synced line
      await fakeAudio.seek(const Duration(milliseconds: 12620));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 120));

      // Verify with Reduce Glow enabled mid-sweep
      await settingsCtrl.setVinylDeckReduceGlow(true);
      await fakeAudio.seek(const Duration(milliseconds: 14320));
      await tester.pump(const Duration(milliseconds: 60));

      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Atelier Hardware Console pure helpers quantize fine volume to 1% steps',
    () {
      expect(snapVinylFineVolume(-0.2), 0.0);
      expect(snapVinylFineVolume(2.5), 1.0);
      expect(snapVinylFineVolume(1.02), 1.0);
      expect(snapVinylFineVolume(0.98), 0.98);
      expect(snapVinylFineVolume(1.654), 1.0);
      expect(snapVinylFineVolume(0.374), 0.37);
      expect(snapVinylFineVolume(0.036), 0.04);
    },
  );

  testWidgets(
    'Portrait Vinyl Deck replaces WAX and A-B Loop with Bit-Perfect & Mock DAC pills, fine volume fader, and Prev/Next sidebar',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'vinyl_deck',
        'skift_minimal_color_scheme_v1': false,
      });

      final settingsCtrl = AppSettingsNotifier();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );

      late _FakeAppearanceAudioController fakeAudio;
      final container = ProviderContainer(
        overrides: [
          appSettingsProvider.overrideWith((ref) => settingsCtrl),
          audioControllerProvider.overrideWith((ref) {
            fakeAudio = _FakeAppearanceAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(
                currentTrack: sampleTrack,
                queue: [sampleTrack],
                queueIndex: 0,
                isPlaying: true,
                position: Duration(seconds: 40),
                duration: Duration(seconds: 201),
                activeStream: hiResStream,
              ),
            );
            return fakeAudio;
          }),
          activeTrackLyricsProvider(sampleTrack).overrideWith(
            (ref) async => sampleLyrics,
          ),
        ],
      );
      addTearDown(container.dispose);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: false),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      // Duplicated bottom Prev / Play-Pause / Next are gone in portrait mode
      expect(find.byKey(const Key('now_playing_prev_button')), findsNothing);
      expect(find.byKey(const Key('now_playing_play_pause')), findsNothing);
      expect(find.byKey(const Key('now_playing_next_button')), findsNothing);

      // Sidebar controls use Previous & Next track (not +/-10s) + Play/Pause
      expect(find.byKey(const Key('vinyl_sidebar_controls')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_sidebar_prev_button')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_sidebar_next_button')), findsOneWidget);
      expect(find.byKey(const Key('vinyl_sidebar_rewind_button')), findsNothing);
      expect(find.byKey(const Key('vinyl_sidebar_forward_button')), findsNothing);
      expect(
        find.byKey(const Key('now_playing_shuffle_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('now_playing_repeat_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('vinyl_turntable_console_strip')),
        findsOneWidget,
      );

      // Sidebar Prev & Next skip tracks cleanly
      await tester.tap(find.byKey(const Key('vinyl_sidebar_prev_button')));
      await tester.pump();
      expect(fakeAudio.skipPreviousCalls, 1);
      await tester.tap(find.byKey(const Key('vinyl_sidebar_next_button')));
      await tester.pump();
      expect(fakeAudio.skipNextCalls, 1);

      // 1. WAX, A-B LOOP, Mock DAC, Bit-Perfect & Signal Path pills are removed from the turntable console
      expect(find.byKey(const Key('vinyl_console_wax_button')), findsNothing);
      expect(find.byKey(const Key('vinyl_console_ab_loop_button')), findsNothing);
      expect(find.byKey(const Key('vinyl_console_mock_dac_button')), findsNothing);
      expect(find.textContaining('WAX'), findsNothing);
      expect(find.textContaining('A-B LOOP'), findsNothing);
      expect(find.textContaining('MOCK DAC'), findsNothing);
      expect(
        find.byKey(const Key('vinyl_console_bit_perfect_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('vinyl_console_signal_path_button')),
        findsNothing,
      );

      // 2. Fine Volume Fader adjusts 0%..100% at 1% precision and Mute toggles cleanly
      expect(container.read(audioControllerProvider).playerVolume, 1.0);
      final faderCenter = tester.getCenter(
        find.byKey(const Key('vinyl_console_volume_fader')),
      );
      final faderRect = tester.getRect(
        find.byKey(const Key('vinyl_console_volume_fader')),
      );
      // Lower range: fine attenuation (~37% at 37% of the 0..100% track)
      await tester.tapAt(
        Offset(faderRect.left + faderRect.width * 0.37, faderCenter.dy),
      );
      await tester.pump();
      final fineVol = container.read(audioControllerProvider).playerVolume;
      expect(fineVol, inInclusiveRange(0.34, 0.40));

      // Upper range: 80% of the 0..100% track (capped at 100% max)
      await tester.tapAt(
        Offset(faderRect.left + faderRect.width * 0.80, faderCenter.dy),
      );
      await tester.pump();
      final highVol = container.read(audioControllerProvider).playerVolume;
      expect(highVol, inInclusiveRange(0.76, 0.84));

      // Tap mute pill -> mutes to 0%, tap again -> restores volume cleanly
      await tester.tap(find.byKey(const Key('vinyl_console_volume_mute_button')));
      await tester.pump();
      expect(container.read(audioControllerProvider).playerVolume, 0.0);
      expect(find.text('MUTE'), findsOneWidget);

      await tester.tap(find.byKey(const Key('vinyl_console_volume_mute_button')));
      await tester.pump();
      expect(
        container.read(audioControllerProvider).playerVolume,
        closeTo(highVol, 0.01),
      );

      // 3. Tapping the footer badge opens SignalPathSheet with the 1-click FX bypass toggle
      await tester.tap(find.byKey(const Key('vinyl_hires_footer_badge')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('signal_path_modal_sheet')), findsOneWidget);
      expect(
        find.byKey(const Key('signal_path_fx_bypass_toggle')),
        findsOneWidget,
      );
      expect(container.read(audioFxProvider).masterBypass, isFalse);
      await tester.ensureVisible(
        find.byKey(const Key('signal_path_fx_bypass_toggle')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('signal_path_fx_bypass_toggle')));
      await tester.pump();
      expect(container.read(audioFxProvider).masterBypass, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Vinyl Deck repeat button omits dot indicator and displays distinct ALL and 1 mode badges without overflow',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'skift_player_appearance_v1': 'vinyl_deck',
        'skift_minimal_color_scheme_v1': false,
      });

      final settingsCtrl = AppSettingsNotifier();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );

      final container = ProviderContainer(
        overrides: [
          appSettingsProvider.overrideWith((ref) => settingsCtrl),
          audioControllerProvider.overrideWith(
            (ref) => _FakeAppearanceAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(
                currentTrack: sampleTrack,
                queue: [sampleTrack],
                queueIndex: 0,
                isPlaying: true,
                position: Duration(seconds: 25),
                duration: Duration(seconds: 201),
                activeStream: hiResStream,
              ),
            ),
          ),
          activeTrackLyricsProvider(sampleTrack).overrideWith(
            (ref) async => sampleLyrics,
          ),
        ],
      );
      addTearDown(container.dispose);

      // Compact 320x568 viewport stresses narrow 36px repeat capsule width
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: false),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      final repeatBtn = find.byKey(const Key('now_playing_repeat_button'));
      expect(repeatBtn, findsOneWidget);

      bool hasSolidDotIndicatorInsideRepeat() {
        final containers = tester.widgetList<Container>(
          find.descendant(of: repeatBtn, matching: find.byType(Container)),
        );
        return containers.any((c) {
          final dec = c.decoration;
          return dec is BoxDecoration &&
              dec.shape == BoxShape.circle &&
              dec.color != null;
        });
      }

      // OFF state: no badge, no dot
      expect(find.byKey(const Key('vinyl_repeat_mode_badge')), findsNothing);
      expect(hasSolidDotIndicatorInsideRepeat(), isFalse);

      // Tap 1 -> Repeat ALL: crisp 'ALL' top-right badge, no background box, no dot, zero Material icons
      await tester.tap(repeatBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        container.read(audioControllerProvider).repeatMode,
        PlaybackRepeatMode.all,
      );
      expect(find.byKey(const Key('vinyl_repeat_mode_badge')), findsOneWidget);
      expect(
        find.descendant(of: repeatBtn, matching: find.text('ALL')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: repeatBtn, matching: find.byType(AnimatedContainer)),
        findsNothing,
      );
      expect(hasSolidDotIndicatorInsideRepeat(), isFalse);
      expect(
        find.descendant(
          of: find.byKey(const Key('vinyl_deck_player_root')),
          matching: find.byType(Icon),
        ),
        findsNothing,
      );

      // Tap 2 -> Repeat 1: prominent '1' badge, no dot
      await tester.tap(repeatBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        container.read(audioControllerProvider).repeatMode,
        PlaybackRepeatMode.one,
      );
      expect(find.byKey(const Key('vinyl_repeat_mode_badge')), findsOneWidget);
      expect(
        find.descendant(of: repeatBtn, matching: find.text('1')),
        findsOneWidget,
      );
      expect(hasSolidDotIndicatorInsideRepeat(), isFalse);

      // Tap 3 -> Repeat OFF: badge clears cleanly
      await tester.tap(repeatBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        container.read(audioControllerProvider).repeatMode,
        PlaybackRepeatMode.off,
      );
      expect(find.byKey(const Key('vinyl_repeat_mode_badge')), findsNothing);
      expect(hasSolidDotIndicatorInsideRepeat(), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Vinyl Deck Clear Liquid Glass background persists, toggles in selector, and renders standalone living canvas under Clear BackdropFilter',
    (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          audioControllerProvider.overrideWith(
            (ref) => _FakeAppearanceAudioController(
              readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
              readFx: () => ref.read(audioFxProvider),
              ytMusicClient: DirectYtMusicClient(),
              soundCloudClient: DirectSoundCloudClient(),
              initialState: const PlaybackState(
                currentTrack: sampleTrack,
                queue: [sampleTrack],
                queueIndex: 0,
                isPlaying: true,
                position: Duration(seconds: 12),
                duration: Duration(seconds: 201),
                activeStream: hiResStream,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Verify enum parsing, blur hierarchy, and default
      expect(
        VinylDeckBackgroundStyle.fromId('darkroom'),
        VinylDeckBackgroundStyle.darkroom,
      );
      expect(
        VinylDeckBackgroundStyle.fromId('clear_glass'),
        VinylDeckBackgroundStyle.clearGlass,
      );
      expect(
        VinylDeckBackgroundStyle.fromId('frosted_glass'),
        VinylDeckBackgroundStyle.frostedGlass,
      );
      expect(
        VinylDeckBackgroundStyle.frostedGlass.blurSigma,
        greaterThan(VinylDeckBackgroundStyle.clearGlass.blurSigma),
      );
      await container
          .read(appSettingsProvider.notifier)
          .setPlayerAppearance(MusicPlayerAppearance.vinylDeck);
      expect(
        container.read(appSettingsProvider).vinylDeckBackgroundStyle,
        VinylDeckBackgroundStyle.darkroom,
      );

      // Selector chips update state across Clear and Frosted
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: MusicPlayerAppearanceSelector(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final clearChip =
          find.byKey(const Key('vinyl_deck_bg_style_clear_glass'));
      final frostedChip =
          find.byKey(const Key('vinyl_deck_bg_style_frosted_glass'));
      expect(clearChip, findsOneWidget);
      expect(frostedChip, findsOneWidget);
      await tester.ensureVisible(clearChip);
      await tester.tap(clearChip);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        container.read(appSettingsProvider).vinylDeckBackgroundStyle,
        VinylDeckBackgroundStyle.clearGlass,
      );

      await tester.tap(frostedChip);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        container.read(appSettingsProvider).vinylDeckBackgroundStyle,
        VinylDeckBackgroundStyle.frostedGlass,
      );

      // Render NowPlayingSheet in Vinyl Deck mode with Frosted Liquid Glass ON
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const NowPlayingSheet(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(
        find.byKey(const Key('vinyl_clear_liquid_glass_canvas')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('vinyl_clear_liquid_glass_backdrop')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('vinyl_bg_style_frosted_glass')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('vinyl_clear_liquid_glass_blur')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('vinyl_nostalgic_backdrop')), findsNothing);
      expect(
        find.byKey(const Key('vinyl_nostalgic_film_overlay')),
        findsNothing,
      );

      // Switch to Clear Glass and verify Clear style renders
      await container
          .read(appSettingsProvider.notifier)
          .setVinylDeckBackgroundStyle(VinylDeckBackgroundStyle.clearGlass);
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        find.byKey(const Key('vinyl_bg_style_clear_glass')),
        findsOneWidget,
      );

      // Switch to Darkroom and verify classic darkroom backdrop returns
      await container
          .read(appSettingsProvider.notifier)
          .setVinylDeckBackgroundStyle(VinylDeckBackgroundStyle.darkroom);
      await tester.pump(const Duration(milliseconds: 120));

      expect(
        find.byKey(const Key('vinyl_clear_liquid_glass_canvas')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('vinyl_clear_liquid_glass_backdrop')),
        findsNothing,
      );
      expect(find.byKey(const Key('vinyl_nostalgic_backdrop')), findsOneWidget);
      expect(
        find.byKey(const Key('vinyl_nostalgic_film_overlay')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
