import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/now_playing_sheet.dart';
import 'package:skift_app/features/player/widgets/glued_cover_blur_backdrop.dart';
import 'package:skift_app/features/player/widgets/mixify_controls_section.dart';
import 'package:skift_app/features/player/widgets/mixify_track_fade.dart';
import 'package:skift_app/features/player/widgets/player_appearance_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAudio extends SkiftAudioController {
  _TestAudio()
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        );

  void sample(int ms) {
    state = state.copyWith(
      duration: const Duration(minutes: 3),
      position: Duration(milliseconds: ms),
      isPlaying: true,
    );
  }

  void changeVolume(double value) {
    state = state.copyWith(playerVolume: value);
  }

  void setTrack(MediaTrack track) {
    state = PlaybackState(currentTrack: track, queue: [track], queueIndex: 0);
  }
}

void main() {
  group('CoverAtmosphere HCT / SchemeTonalSpot palette & WCAG contrast', () {
    test(
        'extracts vibrant accent and deep scrim while rejecting raw white edge pixels',
        () {
      // 80% pure white border + 20% burnt orange artwork center.
      final rgba = Uint8List(100 * 4);
      for (var i = 0; i < 100; i++) {
        if (i < 80) {
          rgba[i * 4] = 252;
          rgba[i * 4 + 1] = 252;
          rgba[i * 4 + 2] = 252;
          rgba[i * 4 + 3] = 255;
        } else {
          rgba[i * 4] = 232;
          rgba[i * 4 + 1] = 106;
          rgba[i * 4 + 2] = 28;
          rgba[i * 4 + 3] = 255;
        }
      }
      final atmo = CoverAtmosphere.fromRgbaBytes(rgba);
      final pal = atmo.toButtonPalette();

      expect(atmo.isDefault, isFalse);
      // Deep atmospheric scrim must stay dark, never pale white/grey.
      expect(atmo.darkBottom.computeLuminance(), lessThan(0.025));
      expect(pal.scrimBottom.computeLuminance(), lessThan(0.02));
      // Accent preserves the warm orange hue, never washed-out grey.
      final accentHsl = HSLColor.fromColor(pal.accent);
      expect(accentHsl.saturation, greaterThan(0.35));
      expect(accentHsl.hue, inInclusiveRange(10.0, 55.0));
    });

    test(
        'enforces >= 4.5:1 WCAG contrast for text, metadata, and accents across all hues including tan & yellow-green',
        () {
      for (final seed in const [
        Color(0xFFFF1A1A), // neon red
        Color(0xFFFF7A1A), // vivid orange
        Color(0xFFD8B894), // warm tan / sand
        Color(0xFFFFD800), // vivid yellow
        Color(0xFFCCFF00), // bright chartreuse yellow-green
        Color(0xFF18FF3C), // neon green
        Color(0xFF00D4FF), // electric cyan
        Color(0xFF2045C8), // deep royal blue
        Color(0xFF7A7A7A), // monochrome grey
      ]) {
        final atmo = CoverAtmosphere.fromSeedColor(seed);
        final pal = atmo.toButtonPalette();

        // Worst-case lower backdrop: contrast-clamped rich scrim (alpha 234) over pure white.
        final richBase = Color.lerp(atmo.darkBottom, const Color(0xFF0A0A0F), 0.30)!;
        final worstCaseBg = Color.alphaBlend(richBase.withAlpha(234), Colors.white);

        expect(
          CoverAtmosphere.wcagContrastRatio(pal.primaryText, worstCaseBg),
          greaterThanOrEqualTo(7.0),
          reason: 'primaryText contrast for $seed',
        );
        expect(
          CoverAtmosphere.wcagContrastRatio(pal.secondaryText, worstCaseBg),
          greaterThanOrEqualTo(4.5),
          reason: 'secondaryText contrast for $seed',
        );
        expect(
          CoverAtmosphere.wcagContrastRatio(pal.accent, worstCaseBg),
          greaterThanOrEqualTo(4.5),
          reason: 'accent contrast for $seed',
        );
        expect(
          CoverAtmosphere.wcagContrastRatio(pal.ink, worstCaseBg),
          greaterThanOrEqualTo(5.0),
          reason: 'ink contrast for $seed',
        );
        expect(
          CoverAtmosphere.wcagContrastRatio(pal.mutedInk, worstCaseBg),
          greaterThanOrEqualTo(4.5),
          reason: 'mutedInk contrast for $seed',
        );
        expect(
          CoverAtmosphere.wcagContrastRatio(pal.onAccent, pal.accent),
          greaterThanOrEqualTo(7.0),
          reason: 'onAccent contrast for $seed',
        );
      }

      // Monochrome covers stay neutral without artificial hue cast.
      final mono = CoverAtmosphere.fromSeedColor(const Color(0xFF7A7A7A));
      expect(HSLColor.fromColor(mono.calmButtonAccent).saturation, lessThan(0.10));
    });
  });

  group('Mixify Adaptive Player Theme toggle', () {
    test('persists independently from Classic Default adaptive color', () async {
      SharedPreferences.setMockInitialValues({
        'skift_player_appearance_v1': 'classic',
        'skift_classic_player_style_v1': 'mixify',
      });
      final settings = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(settings.state.mixifyAdaptiveColor, isFalse);
      expect(settings.state.effectivePlayerAdaptiveColor, isFalse);
      expect(settings.state.playerAdaptiveColor, isFalse);

      await settings.setPlayerAdaptiveColor(true);
      expect(settings.state.mixifyAdaptiveColor, isTrue);
      expect(settings.state.effectivePlayerAdaptiveColor, isTrue);
      expect(settings.state.playerAdaptiveColor, isFalse);

      // Re-hydrating restores Mixify adaptive toggle without enabling Default.
      final rehydrated = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(rehydrated.state.mixifyAdaptiveColor, isTrue);
      expect(rehydrated.state.effectivePlayerAdaptiveColor, isTrue);
      expect(rehydrated.state.playerAdaptiveColor, isFalse);
    });

    testWidgets(
      'shows Adaptive Player Theme toggle in Appearance selector for Classic Mixify',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'skift_player_appearance_v1': 'classic',
          'skift_classic_player_style_v1': 'mixify',
        });
        final settings = AppSettingsNotifier();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appSettingsProvider.overrideWith((ref) => settings),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: MusicPlayerAppearanceSelector(),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final toggle = find.byKey(
          const Key('appearance_adaptive_player_theme_toggle'),
        );
        expect(toggle, findsOneWidget);
        expect(find.text('Default crisp white controls'), findsOneWidget);

        await tester.tap(toggle);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(settings.state.mixifyAdaptiveColor, isTrue);
        expect(find.text('Calm cover-matched button colors'), findsOneWidget);
      },
    );

    testWidgets(
      'MixifyControlsSection adapts button colors to calm cover palette when enabled',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final audio = _TestAudio();
        final position = ValueNotifier<Duration>(const Duration(seconds: 30));
        addTearDown(position.dispose);

        const track = MediaTrack(
          id: 'calm_1',
          title: 'Calm Track',
          artist: 'Artist',
          provider: TrackProvider.local,
        );
        final atmosphere = CoverAtmosphere.fromSeedColor(
          const Color(0xFF00B8FF),
        );
        const playback = PlaybackState(
          currentTrack: track,
          queue: [track],
          queueIndex: 0,
          isPlaying: true,
          isShuffled: true,
          duration: Duration(minutes: 3),
        );

        Widget buildControls({required bool adaptive}) {
          return ProviderScope(
            overrides: [
              audioControllerProvider.overrideWith((ref) => audio),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: MixifyControlsSection(
                  track: track,
                  playback: playback,
                  controller: audio,
                  fx: AudioFxState(),
                  positionListenable: position,
                  isFav: true,
                  accent: const Color(0xFFDDB7F9),
                  showFormatBadges: false,
                  adaptiveThemeEnabled: adaptive,
                  atmosphere: atmosphere,
                  onToggleFavorite: () {},
                  onOpenArtist: () {},
                  onOpenLyrics: () {},
                  onOpenFx: () {},
                  onOpenQueue: () {},
                ),
              ),
            ),
          );
        }

        // OFF: crisp white Play/Pause icon and default accent Shuffle icon.
        await tester.pumpWidget(buildControls(adaptive: false));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 560));

        final playIconOff = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const Key('now_playing_play_pause_button')),
            matching: find.byType(Icon),
          ),
        );
        final shuffleIconOff = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const Key('now_playing_shuffle_button')),
            matching: find.byType(Icon),
          ),
        );
        expect(playIconOff.color, Colors.white);
        expect(shuffleIconOff.color, const Color(0xFFDDB7F9));

        // ON: calm cover-adapted Play/Pause & active Shuffle/Heart colors.
        await tester.pumpWidget(buildControls(adaptive: true));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 560));

        final playIconOn = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const Key('now_playing_play_pause_button')),
            matching: find.byType(Icon),
          ),
        );
        final shuffleIconOn = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const Key('now_playing_shuffle_button')),
            matching: find.byType(Icon),
          ),
        );
        final repeatIconOn = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const Key('now_playing_repeat_button')),
            matching: find.byType(Icon),
          ),
        );
        final queueIconOn = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const Key('now_playing_queue_button')),
            matching: find.byType(Icon),
          ),
        );
        expect(playIconOn.color, atmosphere.calmButtonInk);
        expect(shuffleIconOn.color, atmosphere.calmButtonAccent);
        expect(playIconOn.color, isNot(Colors.white));
        // Even inactive controls (repeat off, queue) adapt fully to the cover hue.
        expect(
          repeatIconOn.color!.toARGB32() & 0x00FFFFFF,
          atmosphere.calmButtonMutedInk.toARGB32() & 0x00FFFFFF,
        );
        expect(
          queueIconOn.color!.toARGB32() & 0x00FFFFFF,
          atmosphere.calmButtonMutedInk.toARGB32() & 0x00FFFFFF,
        );
      },
    );

    testWidgets(
      'Mixify isolates the wave, clocks, volume and drag from the artwork',
      (tester) async {
        GoogleFonts.config.allowRuntimeFetching = false;
        SharedPreferences.setMockInitialValues({
          'skift_player_appearance_v1': 'classic',
          'skift_classic_player_style_v1': 'mixify',
        });
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const track = MediaTrack(
          id: 'wave',
          title: 'Sample',
          artist: 'Artist',
          provider: TrackProvider.local,
        );
        CoverColorExtractor.debugSeedCache(track, CoverAtmosphere.defaultObsidian);
        final audio = _TestAudio()..setTrack(track);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audioControllerProvider.overrideWith((ref) => audio),
              appSettingsProvider.overrideWith((ref) => AppSettingsNotifier()),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        // Let the audio backend publish its initial zero before sampling.
        audio.sample(30100);
        await tester.pump();
        final scrubber = find.byKey(const Key('mixify_progress_scrubber'));
        final wave = find.descendant(
          of: scrubber,
          matching: find.byType(CustomPaint),
        );
        expect(
          find.descendant(of: scrubber, matching: find.byType(RepaintBoundary)),
          findsOneWidget,
        );
        final paint = tester.widget<CustomPaint>(wave);
        final elapsed = tester.widget<Text>(find.text('0:30'));
        final remaining = tester.widget<Text>(find.text('-2:29'));
        final controls = tester.widget<MixifyControlsSection>(
          find.byType(MixifyControlsSection),
        );
        final filters = find.descendant(
          of: find.byType(GluedCoverBlurBackdrop),
          matching: find.byType(ImageFiltered),
        );
        expect(filters, findsNWidgets(3));
        final layers = tester.widgetList<ImageFiltered>(filters).toList();
        for (int ms = 30116; ms < 31000; ms += 16) {
          audio.sample(ms);
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.widget<CustomPaint>(wave), same(paint));
        expect(tester.widget<Text>(find.text('0:30')), same(elapsed));
        expect(tester.widget<Text>(find.text('-2:29')), same(remaining));

        audio.sample(31001);
        await tester.pump();
        expect(find.text('0:31'), findsOneWidget);
        expect(find.text('-2:28'), findsOneWidget);
        audio.changeVolume(0.42);
        await tester.pump();
        final volumeFill = find.descendant(
          of: find.byKey(const Key('mixify_volume_slider')),
          matching: find.byType(FractionallySizedBox),
        );
        expect(tester.widget<FractionallySizedBox>(volumeFill).widthFactor, 0.42);
        final restingY = tester.getTopLeft(scrubber).dy;
        final drag = await tester.startGesture(const Offset(150, 200));
        await drag.moveBy(const Offset(0, 40));
        await tester.pump();
        await drag.moveBy(const Offset(0, 32));
        await tester.pump();
        expect(tester.getTopLeft(scrubber).dy, greaterThan(restingY));
        expect(tester.widget(find.byType(MixifyControlsSection)), same(controls));
        await drag.cancel();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.tap(find.byKey(const Key('now_playing_duration_toggle')));
        await tester.pump();
        expect(find.text('3:00'), findsOneWidget);
        audio.sample(8200);
        await tester.pump();
        expect(find.text('0:08'), findsOneWidget);
        expect(find.text('3:00'), findsOneWidget);
        expect(tester.widgetList<ImageFiltered>(filters), orderedEquals(layers));
        final panel = find.byType(MixifyControlsSection);
        final before = tester.widget<MixifyControlsSection>(panel);
        before.onOpenQueue();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(PlayerQueueDrawer), findsOneWidget);
        expect(tester.widget(panel), same(before));
        tester.widget<PlayerQueueDrawer>(find.byType(PlayerQueueDrawer)).onClose();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.widget(panel), same(before));
        before.onOpenLyrics();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(filters, findsOneWidget);
        tester.widget<MixifyControlsSection>(panel).onOpenLyrics();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.widgetList<ImageFiltered>(filters), orderedEquals(layers));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Classic Mixify controls, text, and backdrop scrim interpolate frame-by-frame via shared morphProgress',
      (tester) async {
        GoogleFonts.config.allowRuntimeFetching = false;
        SharedPreferences.setMockInitialValues({
          'skift_player_appearance_v1': 'classic',
          'skift_classic_player_style_v1': 'mixify',
          'skift_mixify_adaptive_color_v1': true,
        });
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const trackA = MediaTrack(
          id: 'seq_a',
          title: 'Track A',
          artist: 'Artist A',
          artworkUrl: 'https://example.test/cover_a.jpg',
          provider: TrackProvider.local,
        );
        const trackB = MediaTrack(
          id: 'seq_b',
          title: 'Track B',
          artist: 'Artist B',
          artworkUrl: 'https://example.test/cover_b.jpg',
          provider: TrackProvider.local,
        );
        final atmoA = CoverAtmosphere.fromSeedColor(const Color(0xFFFF1A1A));
        final atmoB = CoverAtmosphere.fromSeedColor(const Color(0xFF00B8FF));
        final palA = atmoA.toButtonPalette();
        final palB = atmoB.toButtonPalette();
        CoverColorExtractor.debugSeedCache(trackA, atmoA);
        CoverColorExtractor.debugSeedCache(trackB, atmoB);

        final audio = _TestAudio()..setTrack(trackA);
        final settings = AppSettingsNotifier();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appSettingsProvider.overrideWith((ref) => settings),
              audioControllerProvider.overrideWith((ref) => audio),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const NowPlayingSheet(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        Color playIconColor() => tester
            .widget<Icon>(
              find.descendant(
                of: find.byKey(const Key('now_playing_play_pause_button')),
                matching: find.byType(Icon),
              ),
            )
            .color!;

        // Initial mount: controls immediately match Track A.
        expect(playIconColor(), palA.ink);

        // Skip to Track B: shader and controls share the exact same morphProgress.
        audio.setTrack(trackB);
        await tester.pump();

        final backdropFade = tester.widget<MixifyTrackFade>(
          find.byKey(const Key('classic_mixify_backdrop')),
        );
        final controls = tester.widget<MixifyControlsSection>(
          find.byType(MixifyControlsSection),
        );
        expect(backdropFade.progressNotifier, isNotNull);
        expect(controls.morphProgress, same(backdropFade.progressNotifier));
        expect(backdropFade.inkColor, palB.accent);

        // At t = 0.0: controls start cleanly at oldPalette (Track A).
        expect(backdropFade.progressNotifier!.value, 0.0);
        expect(playIconColor(), palA.ink);

        // Mid-morph (~475ms): play button color equals Color.lerp(palA.ink, palB.ink, morphProgress).
        await tester.pump(const Duration(milliseconds: 475));
        final midT = backdropFade.progressNotifier!.value;
        expect(midT, inExclusiveRange(0.2, 0.8));
        expect(playIconColor(), Color.lerp(palA.ink, palB.ink, midT));

        // End of morph (~950ms+): morphProgress reaches 1.0 and controls land on newPalette (Track B).
        await tester.pump(const Duration(milliseconds: 520));
        expect(backdropFade.progressNotifier!.value, 1.0);
        expect(playIconColor(), palB.ink);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
