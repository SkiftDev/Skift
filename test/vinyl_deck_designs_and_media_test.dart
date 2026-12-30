import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/vinyl_r2_video_catalog.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/player_appearance.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/player_appearance_selector.dart';
import 'package:skift_app/features/player/widgets/vinyl_deck_player_view.dart';
import 'package:skift_app/features/player/widgets/vinyl_design_studio_modal.dart';
import 'package:skift_app/features/player/widgets/vinyl_disc_designs_painter.dart';
import 'package:skift_app/features/visualizer/ncs_visualizer_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Minimal valid 1x1 red PNG (67 bytes) for testing real Image.file decoding.
final Uint8List _kSamplePngBytes = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, // 1x1
  0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53, 0xDE,
  0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41, 0x54, // IDAT
  0x08, 0xD7, 0x63, 0xF8, 0xCF, 0xC0, 0x00, 0x00, 0x03, 0x01, 0x01, 0x00,
  0x18, 0xDD, 0x8D, 0xB0,
  0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, // IEND
  0xAE, 0x42, 0x60, 0x82,
]);

class _FakeVinylDeckAudioController extends SkiftAudioController {
  _FakeVinylDeckAudioController(PlaybackState initialState)
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        ) {
    state = initialState;
    _pos.value = initialState.position;
  }

  final ValueNotifier<Duration> _pos = ValueNotifier<Duration>(Duration.zero);

  @override
  ValueListenable<Duration> get positionListenable => _pos;

  @override
  Future<void> togglePlayPause() async {
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  @override
  Future<void> seek(Duration position) async {
    state = state.copyWith(position: position);
    _pos.value = position;
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }
}

class _MockR2HttpAdapter implements HttpClientAdapter {
  _MockR2HttpAdapter(this.routes);

  final Map<String, ({int status, List<int> body, String contentType})> routes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final full = options.uri.toString();
    final pathWithQuery = options.uri.hasQuery
        ? '${options.uri.path}?${options.uri.query}'
        : options.uri.path;
    final match = routes[full] ?? routes[pathWithQuery] ?? routes[options.uri.path];
    if (match == null) {
      return ResponseBody.fromString('Not Found', 404);
    }
    return ResponseBody.fromBytes(
      match.body,
      match.status,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[match.contentType],
        Headers.contentLengthHeader: <String>['${match.body.length}'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('VinylDiscDesign & custom outer media classification', () {
    test('defines 8 curated pressings including Pure White & live Neon Grooves with safe fallback for removed ids', () {
      expect(VinylDiscDesign.values.length, 8);
      expect(
        VinylDiscDesign.values,
        containsAll(<VinylDiscDesign>[
          VinylDiscDesign.obsidianMaster,
          VinylDiscDesign.pearlWhite,
          VinylDiscDesign.liquidNebula,
          VinylDiscDesign.gold24k,
          VinylDiscDesign.aestheticDream,
          VinylDiscDesign.astrophileCosmos,
          VinylDiscDesign.animeSakura,
          VinylDiscDesign.neonGrooves,
        ]),
      );

      final ids = VinylDiscDesign.values.map((d) => d.id).toSet();
      expect(ids.length, 8);

      for (final design in VinylDiscDesign.values) {
        expect(design.label.isNotEmpty, isTrue);
        expect(design.shortLabel.isNotEmpty, isTrue);
        expect(design.caption.isNotEmpty, isTrue);
        expect(design.category.isNotEmpty, isTrue);
        expect(VinylDiscDesign.fromId(design.id), design);
      }

      expect(VinylDiscDesign.neonGrooves.label, 'Neon');
      expect(VinylDiscDesign.neonGrooves.shortLabel, 'Neon');

      expect(
        VinylDiscDesign.fromId('prism_crystal'),
        VinylDiscDesign.obsidianMaster,
      );
      expect(
        VinylDiscDesign.fromId('non_existent_id'),
        VinylDiscDesign.obsidianMaster,
      );
      expect(VinylDiscDesign.fromId(null), VinylDiscDesign.obsidianMaster);
    });

    test('Anime vinyl design exists as lightweight WebP asset (<100KB) and loads via rootBundle', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      expect(VinylDiscDesign.animeSakura.hasArtworkAsset, isTrue);
      final path = VinylDiscDesign.animeSakura.artworkAssetPath!;
      expect(path.endsWith('.webp'), isTrue);
      final data = await rootBundle.load(path);
      expect(data.lengthInBytes, greaterThan(1024));
      expect(data.lengthInBytes, lessThan(100 * 1024));

      // The remaining 7 procedural/live designs stay asset-free (0 KB bloat)
      for (final design in const <VinylDiscDesign>[
        VinylDiscDesign.obsidianMaster,
        VinylDiscDesign.pearlWhite,
        VinylDiscDesign.liquidNebula,
        VinylDiscDesign.gold24k,
        VinylDiscDesign.aestheticDream,
        VinylDiscDesign.astrophileCosmos,
        VinylDiscDesign.neonGrooves,
      ]) {
        expect(design.hasArtworkAsset, isFalse);
      }
    });

    test('classifyVinylCustomMediaKind recognizes image/video extensions accurately', () {
      for (final ext in kVinylCustomImageExtensions) {
        expect(
          classifyVinylCustomMediaKind('/storage/emulated/0/art.$ext'),
          VinylCustomMediaKind.image,
        );
        expect(
          classifyVinylCustomMediaKind('C:\\Media\\COVER.${ext.toUpperCase()}'),
          VinylCustomMediaKind.image,
        );
      }
      for (final ext in kVinylCustomVideoExtensions) {
        expect(
          classifyVinylCustomMediaKind('/storage/emulated/0/loop.$ext'),
          VinylCustomMediaKind.video,
        );
        expect(
          classifyVinylCustomMediaKind('C:\\Media\\CLIP.${ext.toUpperCase()}'),
          VinylCustomMediaKind.video,
        );
      }

      expect(classifyVinylCustomMediaKind(''), VinylCustomMediaKind.none);
      expect(classifyVinylCustomMediaKind('   '), VinylCustomMediaKind.none);
      expect(
        classifyVinylCustomMediaKind('/tmp/document.pdf'),
        VinylCustomMediaKind.none,
      );
      expect(
        classifyVinylCustomMediaKind('/tmp/no_extension'),
        VinylCustomMediaKind.none,
      );
    });
  });

  group('VinylOuterRingClipper annulus geometry', () {
    test('strictly includes outer vinyl ring and excludes center label + outside disc', () {
      const size = Size(400, 400);
      const center = Offset(200, 200);
      const innerR = 105.0; // center label boundary
      const outerR = 198.0; // outer disc rim

      final path = VinylOuterRingClipper.buildAnnulusPath(
        size,
        outerRadius: outerR,
        innerRadius: innerR,
      );

      // Center & inside center album label MUST NOT be included
      expect(path.contains(center), isFalse);
      for (final r in const <double>[25, 65, 99]) {
        expect(path.contains(Offset(center.dx + r, center.dy)), isFalse);
        expect(path.contains(Offset(center.dx - r, center.dy)), isFalse);
        expect(path.contains(Offset(center.dx, center.dy + r)), isFalse);
        expect(path.contains(Offset(center.dx, center.dy - r)), isFalse);
      }

      // Outer vinyl groove ring MUST be included
      for (final r in const <double>[115, 150, 190]) {
        expect(path.contains(Offset(center.dx + r, center.dy)), isTrue);
        expect(path.contains(Offset(center.dx - r, center.dy)), isTrue);
        expect(path.contains(Offset(center.dx, center.dy + r)), isTrue);
        expect(path.contains(Offset(center.dx, center.dy - r)), isTrue);
      }

      // Outside the vinyl disc MUST NOT be included
      for (final r in const <double>[202, 240]) {
        expect(path.contains(Offset(center.dx + r, center.dy)), isFalse);
        expect(path.contains(Offset(center.dx, center.dy + r)), isFalse);
      }
    });

    test('returns empty path safely when outerRadius <= innerRadius', () {
      final path = VinylOuterRingClipper.buildAnnulusPath(
        const Size(200, 200),
        outerRadius: 50,
        innerRadius: 60,
      );
      expect(path.contains(const Offset(100, 100)), isFalse);
      expect(path.contains(const Offset(155, 100)), isFalse);
    });
  });

  group('AppSettingsController vinyl design & outer media persistence', () {
    test('persists disc design, custom outer media, spin mode, opacity clamping, and clears cleanly', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Let initial async SharedPreferences load complete.
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final ctrl = container.read(appSettingsProvider.notifier);
      expect(
        container.read(appSettingsProvider).vinylDeckDiscDesign,
        VinylDiscDesign.obsidianMaster,
      );
      expect(
        container.read(appSettingsProvider).hasVinylDeckCustomMedia,
        isFalse,
      );

      // Enable Full Cover first; switching pressing must turn Full Cover off
      // so the chosen outer vinyl design is immediately revealed.
      await ctrl.setVinylDeckFullCover(true);
      expect(container.read(appSettingsProvider).vinylDeckFullCover, isTrue);

      await ctrl.setVinylDeckDiscDesign(VinylDiscDesign.animeSakura);
      expect(
        container.read(appSettingsProvider).vinylDeckDiscDesign,
        VinylDiscDesign.animeSakura,
      );
      expect(container.read(appSettingsProvider).vinylDeckFullCover, isFalse);

      // Configure custom outer media + opacity bounds + Fixed spin mode.
      await ctrl.setVinylDeckFullCover(true);
      await ctrl.setVinylDeckCustomMedia(
        path: 'C:/tmp/outer_ring_bg.png',
        kind: VinylCustomMediaKind.image,
        name: 'outer_ring_bg',
      );
      await ctrl.setVinylDeckCustomMediaOpacity(0.10); // clamps to 0.35
      expect(
        container.read(appSettingsProvider).vinylDeckCustomMediaOpacity,
        closeTo(0.35, 1e-6),
      );
      await ctrl.setVinylDeckCustomMediaOpacity(1.45); // clamps to 1.0
      expect(
        container.read(appSettingsProvider).vinylDeckCustomMediaOpacity,
        closeTo(1.0, 1e-6),
      );
      await ctrl.setVinylDeckCustomMediaOpacity(0.72);
      await ctrl.setVinylDeckCustomMediaSpins(false);

      final current = container.read(appSettingsProvider);
      expect(current.hasVinylDeckCustomMedia, isTrue);
      expect(current.vinylDeckFullCover, isFalse);
      expect(current.vinylDeckCustomMediaKind, VinylCustomMediaKind.image);
      expect(current.vinylDeckCustomMediaName, 'outer_ring_bg');
      expect(current.vinylDeckCustomMediaOpacity, closeTo(0.72, 1e-6));
      expect(current.vinylDeckCustomMediaSpins, isFalse);

      // Hydrate a fresh ProviderContainer from SharedPreferences.
      final rehydrated = ProviderContainer();
      addTearDown(rehydrated.dispose);
      rehydrated.read(appSettingsProvider);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final restored = rehydrated.read(appSettingsProvider);
      expect(restored.vinylDeckDiscDesign, VinylDiscDesign.animeSakura);
      expect(restored.hasVinylDeckCustomMedia, isTrue);
      expect(restored.vinylDeckCustomMediaPath, 'C:/tmp/outer_ring_bg.png');
      expect(restored.vinylDeckCustomMediaKind, VinylCustomMediaKind.image);
      expect(restored.vinylDeckCustomMediaName, 'outer_ring_bg');
      expect(restored.vinylDeckCustomMediaOpacity, closeTo(0.72, 1e-6));
      expect(restored.vinylDeckCustomMediaSpins, isFalse);

      // Clear custom outer media and confirm persistence.
      await rehydrated
          .read(appSettingsProvider.notifier)
          .clearVinylDeckCustomMedia();
      final afterClear = rehydrated.read(appSettingsProvider);
      expect(afterClear.hasVinylDeckCustomMedia, isFalse);
      expect(afterClear.vinylDeckCustomMediaKind, VinylCustomMediaKind.none);
      expect(afterClear.vinylDeckCustomMediaPath, isEmpty);
    });
  });

  group('VinylDeckPlayerView 4 designs, Vinyl Studio modal, and custom outer ring UI', () {
    const sampleTrack = MediaTrack(
      id: 'vinyl_upgrade_track_01',
      title: 'Midnight Analog Pressing',
      artist: 'Skift Collector Series',
      album: '180g Audiophile Masters',
      provider: TrackProvider.local,
      localFilePath: '/music/midnight.flac',
      durationSec: 252,
    );

    Widget buildDeckHarness({
      required ProviderContainer container,
      required SkiftAudioController audioCtrl,
    }) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: Scaffold(
            body: VinylDeckPlayerView(
              track: sampleTrack,
              playback: audioCtrl.state,
              controller: audioCtrl,
              fx: AudioFxState(),
              atmosphere: CoverAtmosphere.defaultObsidian,
              adaptiveColorEnabled: false,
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
            ),
          ),
        ),
      );
    }

    testWidgets(
      'Vinyl Studio modal switches all 4 pressings live and renders custom outer image strictly on outer ring without covering center label',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final tempDir = Directory.systemTemp.createTempSync('vinyl_outer_test_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        final pngFile = File('${tempDir.path}${Platform.pathSeparator}nebula.png')
          ..writeAsBytesSync(_kSamplePngBytes);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        final audioCtrl = _FakeVinylDeckAudioController(
          const PlaybackState(
            currentTrack: sampleTrack,
            isPlaying: false,
            position: Duration(seconds: 48),
            duration: Duration(minutes: 4, seconds: 12),
          ),
        );
        addTearDown(audioCtrl.dispose);

        await tester.pumpWidget(
          buildDeckHarness(container: container, audioCtrl: audioCtrl),
        );
        await tester.pump(const Duration(milliseconds: 220));

        expect(
          find.byKey(const Key('vinyl_deck_design_obsidian_master')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_deck_label_cover_art')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_outer_custom_media_ring')),
          findsNothing,
        );

        // Open 1-tap floating Vinyl Studio modal
        await tester.tap(find.byKey(const Key('vinyl_design_studio_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 320));
        expect(
          find.byKey(const Key('vinyl_design_studio_modal')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_design_studio_close_button')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('vinyl_design_studio_done_button')),
          findsOneWidget,
        );

        // Verify Vinyl Spin Speed & Tonearm Design live inside Vinyl Studio
        expect(
          find.byKey(const Key('vinyl_deck_speed_selector')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_tonearm_style_selector')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('vinyl_deck_speed_slow')));
        await tester.pump(const Duration(milliseconds: 90));
        expect(
          container.read(appSettingsProvider).vinylDeckSpeed,
          VinylDeckSpeed.slow,
        );
        await tester.tap(
          find.byKey(const Key('vinyl_tonearm_style_carbon_straight')),
        );
        await tester.pump(const Duration(milliseconds: 90));
        expect(
          container.read(appSettingsProvider).vinylTonearmStyle,
          VinylTonearmStyle.carbonStraight,
        );

        // Switch through all curated vinyl pressings (including Pure White & live Neon Grooves)
        for (final design in const <VinylDiscDesign>[
          VinylDiscDesign.pearlWhite,
          VinylDiscDesign.liquidNebula,
          VinylDiscDesign.gold24k,
          VinylDiscDesign.aestheticDream,
          VinylDiscDesign.astrophileCosmos,
          VinylDiscDesign.animeSakura,
          VinylDiscDesign.neonGrooves,
        ]) {
          final tile = find.byKey(Key('vinyl_disc_design_${design.id}'));
          await tester.ensureVisible(tile);
          await tester.tap(tile);
          await tester.pump(const Duration(milliseconds: 90));
          expect(
            container.read(appSettingsProvider).vinylDeckDiscDesign,
            design,
          );
          expect(
            find.byKey(Key('vinyl_deck_design_${design.id}')),
            findsOneWidget,
          );
          if (design.hasArtworkAsset) {
            expect(
              find.byKey(Key('vinyl_design_artwork_ring_${design.id}')),
              findsOneWidget,
            );
          }
          expect(
            find.byKey(const Key('vinyl_neon_grooves_live_trails')),
            design == VinylDiscDesign.neonGrooves ? findsOneWidget : findsNothing,
          );
          expect(
            find.byKey(const Key('vinyl_deck_label_cover_art')),
            findsOneWidget,
          );
        }

        // Apply custom outer vinyl background image (simulating picked file)
        await container
            .read(appSettingsProvider.notifier)
            .setVinylDeckCustomMedia(
              path: pngFile.path,
              kind: VinylCustomMediaKind.image,
              name: 'nebula',
            );
        await tester.pump(const Duration(milliseconds: 150));

        // Verify outer ring clip exists AND center album artwork label stays preserved
        final ringFinder = find.byKey(const Key('vinyl_outer_custom_media_ring'));
        expect(ringFinder, findsOneWidget);
        expect(
          find.byKey(const Key('vinyl_deck_label_cover_art')),
          findsOneWidget,
        );

        final clipPath = tester.widget<ClipPath>(ringFinder);
        expect(clipPath.clipper, isA<VinylOuterRingClipper>());
        final ringClipper = clipPath.clipper! as VinylOuterRingClipper;
        expect(ringClipper.outerRadius, greaterThan(ringClipper.innerRadius));
        expect(ringClipper.innerRadius, greaterThan(0));

        // Confirm active media pill + Spin/Fixed toggle + Opacity slider + Clear work inside modal
        expect(
          find.byKey(const Key('vinyl_custom_media_active_pill')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_custom_media_spin_toggle')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_custom_media_opacity_slider')),
          findsOneWidget,
        );

        // Toggle from Spins -> Fixed
        final spinToggle =
            find.byKey(const Key('vinyl_custom_media_spin_toggle'));
        await tester.ensureVisible(spinToggle);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(spinToggle);
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          container.read(appSettingsProvider).vinylDeckCustomMediaSpins,
          isFalse,
        );
        expect(ringFinder, findsOneWidget);
        expect(
          find.byKey(const Key('vinyl_deck_label_cover_art')),
          findsOneWidget,
        );

        // Clear custom outer media -> outer ring disappears cleanly
        final clearBtn =
            find.byKey(const Key('vinyl_custom_media_clear_button'));
        await tester.ensureVisible(clearBtn);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(clearBtn);
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          container.read(appSettingsProvider).hasVinylDeckCustomMedia,
          isFalse,
        );
        expect(ringFinder, findsNothing);

        // Close modal cleanly via bottom Done bar
        await tester.tap(
          find.byKey(const Key('vinyl_design_studio_done_button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 320));
        expect(
          find.byKey(const Key('vinyl_design_studio_modal')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'VinylDeckPlayerView renders cleanly with zero overflow in compact portrait (360x640) and split landscape (844x390)',
      (WidgetTester tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await container
            .read(appSettingsProvider.notifier)
            .setVinylDeckDiscDesign(VinylDiscDesign.gold24k);

        final audioCtrl = _FakeVinylDeckAudioController(
          const PlaybackState(
            currentTrack: sampleTrack,
            isPlaying: false,
            position: Duration(seconds: 25),
            duration: Duration(minutes: 4, seconds: 12),
          ),
        );
        addTearDown(audioCtrl.dispose);

        // Compact portrait
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          buildDeckHarness(container: container, audioCtrl: audioCtrl),
        );
        await tester.pump(const Duration(milliseconds: 220));
        expect(
          find.byKey(const Key('vinyl_deck_design_gold_24k')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_design_studio_button')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Split landscape
        tester.view.physicalSize = const Size(844, 390);
        await tester.pumpWidget(
          buildDeckHarness(container: container, audioCtrl: audioCtrl),
        );
        await tester.pump(const Duration(milliseconds: 220));
        expect(
          find.byKey(const Key('vinyl_deck_design_gold_24k')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_design_studio_button')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'VinylDeckPlayerView avoids top-icon/tonearm/sidebar overlaps and disc clipping across large phones, tablets, and desktop sizes',
      (WidgetTester tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final audioCtrl = _FakeVinylDeckAudioController(
          const PlaybackState(
            currentTrack: sampleTrack,
            isPlaying: true,
            position: Duration(seconds: 79),
            duration: Duration(minutes: 3, seconds: 21),
          ),
        );
        addTearDown(audioCtrl.dispose);

        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);

        // 1. Large portrait phones with status-bar/navigation insets
        for (final cfg in const [
          (size: Size(412, 915), top: 44.0, bottom: 24.0),
          (size: Size(430, 932), top: 59.0, bottom: 34.0),
          (size: Size(480, 1060), top: 48.0, bottom: 24.0),
        ]) {
          tester.view.physicalSize = cfg.size;
          tester.view.padding = FakeViewPadding(
            top: cfg.top,
            bottom: cfg.bottom,
          );
          await tester.pumpWidget(
            buildDeckHarness(container: container, audioCtrl: audioCtrl),
          );
          await tester.pump(const Duration(milliseconds: 220));
          expect(tester.takeException(), isNull);

          final moreRect = tester.getRect(
            find.byKey(const Key('now_playing_more_button')),
          );
          final designRect = tester.getRect(
            find.byKey(const Key('vinyl_design_studio_button')),
          );
          final discRect = tester.getRect(
            find.byKey(const Key('vinyl_deck_disc_touch_area')),
          );
          final sidebarRect = tester.getRect(
            find.byKey(const Key('vinyl_sidebar_controls')),
          );
          final scrubberRect = tester.getRect(
            find.byKey(const Key('vinyl_neon_scrubber')),
          );
          final tonearmRect = tester.getRect(
            find.byKey(const Key('vinyl_deck_tonearm_layer')),
          );

          // Disc rim at the bottom of the top-right utility bar must not overlap
          // the Vinyl Design Studio icon.
          final discR = discRect.width * 0.5;
          final armScale = resolveVinylTonearmScale(discR);
          final armPad = 76.0 * math.max(1.0, armScale);
          final pivotY = tonearmRect.top + armPad;
          final counterweightTop = pivotY - 52.0 * armScale;
          expect(counterweightTop, greaterThanOrEqualTo(moreRect.bottom));
          final dyAtIcons = designRect.bottom - discRect.center.dy;
          if (dyAtIcons.abs() < discR) {
            final discRightAtIcons =
                discRect.center.dx +
                math.sqrt(discR * discR - dyAtIcons * dyAtIcons);
            expect(discRightAtIcons, lessThanOrEqualTo(designRect.left));
          }

          // Sidebar stays strictly below top utility bar and above scrubber row.
          expect(sidebarRect.top, greaterThan(moreRect.bottom));
          expect(sidebarRect.bottom, lessThanOrEqualTo(scrubberRect.top));
        }

        // 2. Portrait tablet & large landscape desktop split layouts
        for (final size in const [
          Size(768, 1024),
          Size(1280, 800),
          Size(1440, 900),
        ]) {
          tester.view.physicalSize = size;
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
          await tester.pumpWidget(
            buildDeckHarness(container: container, audioCtrl: audioCtrl),
          );
          await tester.pump(const Duration(milliseconds: 220));
          expect(tester.takeException(), isNull);

          expect(
            find.byKey(const Key('vinyl_deck_split_layout')),
            findsOneWidget,
          );
          final discRect = tester.getRect(
            find.byKey(const Key('vinyl_deck_disc_touch_area')),
          );
          final consoleStripRect = tester.getRect(
            find.byKey(const Key('vinyl_turntable_console_strip')),
          );
          final splitRect = tester.getRect(
            find.byKey(const Key('vinyl_deck_split_layout')),
          );

          // Full uncropped vinyl disc on the left, zero negative clipping.
          expect(discRect.left, greaterThanOrEqualTo(0.0));
          expect(discRect.right, lessThanOrEqualTo(splitRect.left));
          // Console content stays ergonomically bounded even on wide desktops.
          expect(consoleStripRect.width, lessThanOrEqualTo(520.0));
        }
      },
    );

    testWidgets(
      'MusicPlayerAppearanceSelector exposes 4 vinyl designs and custom outer media controls with zero overflow on narrow 360px screen',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer();
        addTearDown(container.dispose);
        await container
            .read(appSettingsProvider.notifier)
            .setPlayerAppearance(MusicPlayerAppearance.vinylDeck);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: SizedBox(
                    width: 308,
                    child: Padding(
                      padding: EdgeInsets.all(10),
                      child: MusicPlayerAppearanceSelector(
                        showInPlayerControls: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 220));

        // Vinyl Player appearance omits speed, tonearm, disc design & outer background
        expect(find.byKey(const Key('vinyl_deck_speed_selector')), findsNothing);
        expect(
          find.byKey(const Key('vinyl_tonearm_style_selector')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('vinyl_disc_design_selector')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('vinyl_custom_outer_media_section')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);

        // VinylDesignStudioSheet houses all 4 controls cleanly on 360px with Done bar
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: const Scaffold(
                body: Center(
                  child: VinylDesignStudioSheet(
                    accent: Color(0xFFEBDDC3),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 220));

        expect(
          find.byKey(const Key('vinyl_design_studio_close_button')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('vinyl_design_studio_done_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_deck_speed_selector')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_tonearm_style_selector')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_disc_design_selector')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_custom_outer_media_section')),
          findsOneWidget,
        );
        for (final design in VinylDiscDesign.values) {
          expect(
            find.byKey(Key('vinyl_disc_design_${design.id}')),
            findsOneWidget,
          );
        }
        expect(
          find.byKey(const Key('vinyl_custom_media_pick_image')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_custom_media_pick_video')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vinyl_custom_media_open_r2_library')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Cloudflare R2 vinyl-videos catalog & streaming downloader', () {
    test('parses manifest JSON, Worker objects JSON, and S3 XML while rejecting traversal & non-video keys', () {
      // 1. Static manifest.json
      const manifestJson = '''
      {
        "bucket": "vinyl-videos",
        "videos": [
          {
            "id": "sakura_01",
            "title": "Tokyo Sakura Drift",
            "category": "Anime",
            "key": "anime/sakura_drift.mp4",
            "sizeBytes": 4200000
          },
          {
            "key": "../escape.mp4"
          },
          {
            "key": "notes.txt"
          }
        ]
      }
      ''';
      final fromManifest = VinylR2VideoCatalogService.parseCatalogResponse(
        manifestJson,
      );
      expect(fromManifest.length, 1);
      expect(fromManifest.first.title, 'Tokyo Sakura Drift');
      expect(fromManifest.first.category, 'Anime');
      expect(
        fromManifest.first.downloadUrl,
        'https://vinyl-videos.larrbi.app/anime/sakura_drift.mp4',
      );
      expect(fromManifest.first.formattedSize, '4.0 MB');

      // 2. Worker R2 list response (`objects` array)
      const workerJson = '''
      {
        "ok": true,
        "objects": [
          { "key": "cyberpunk/neon_pcb_4k.mp4", "size": 3145728 },
          { "key": "astrophile/carina_nebula.webm", "size": 2097152 }
        ]
      }
      ''';
      final fromWorker = VinylR2VideoCatalogService.parseCatalogResponse(
        workerJson,
      );
      expect(fromWorker.length, 2);
      expect(fromWorker[0].title, 'Neon PCB 4K');
      expect(fromWorker[0].category, 'Cyberpunk');
      expect(fromWorker[1].category, 'Astrophile');

      // 3. S3 XML ListBucketResult
      const s3Xml = '''
      <ListBucketResult>
        <Contents>
          <Key>gamer/rgb_hex_overclock.mp4</Key>
          <Size>1572864</Size>
        </Contents>
        <Contents>
          <Key>README.md</Key>
          <Size>512</Size>
        </Contents>
      </ListBucketResult>
      ''';
      final fromXml = VinylR2VideoCatalogService.parseCatalogResponse(s3Xml);
      expect(fromXml.length, 1);
      expect(fromXml.first.category, 'Gamer');
      expect(
        fromXml.first.downloadUrl,
        'https://vinyl-videos.larrbi.app/gamer/rgb_hex_overclock.mp4',
      );
    });

    test('downloads video from R2 with progress, caches locally, supports direct key download, and deletes cleanly', () async {
      final tempDir = Directory.systemTemp.createTempSync('vinyl_r2_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final fakeMp4Bytes = Uint8List.fromList(List<int>.generate(4096, (i) => i % 251));
      final manifestPayload = utf8.encode(
        jsonEncode(<String, Object>{
          'videos': <Map<String, Object>>[
            <String, Object>{
              'id': 'sakura_loop',
              'key': 'anime/sakura_rain.mp4',
              'title': 'Sakura Rain Loop',
              'category': 'Anime',
              'sizeBytes': fakeMp4Bytes.length,
            },
          ],
        }),
      );

      final dio = Dio()
        ..httpClientAdapter = _MockR2HttpAdapter(
          <String, ({int status, List<int> body, String contentType})>{
            '/manifest.json': (
              status: 200,
              body: manifestPayload,
              contentType: 'application/json',
            ),
            '/anime/sakura_rain.mp4': (
              status: 200,
              body: fakeMp4Bytes,
              contentType: 'video/mp4',
            ),
            '/astrophile/deep_cosmos.mp4': (
              status: 200,
              body: fakeMp4Bytes,
              contentType: 'video/mp4',
            ),
          },
        );

      final service = VinylR2VideoCatalogService(
        dio: dio,
        storageDirProvider: () async => tempDir,
      );

      final catalog = await service.fetchCatalog();
      expect(catalog.hasError, isFalse);
      expect(catalog.items.length, 1);

      final progressSteps = <double>[];
      final savedFile = await service.downloadVideo(
        catalog.items.first,
        onProgress: progressSteps.add,
      );
      expect(savedFile.existsSync(), isTrue);
      expect(savedFile.lengthSync(), fakeMp4Bytes.length);
      expect(progressSteps, isNotEmpty);
      expect(progressSteps.last, 1.0);
      expect(File('${savedFile.path}.part').existsSync(), isFalse);

      // Direct key download works even without manifest entry
      final direct = await service.downloadDirectKey('astrophile/deep_cosmos.mp4');
      expect(direct.item.category, 'Astrophile');
      expect(direct.file.existsSync(), isTrue);

      final locals = await service.listDownloadedVideos();
      expect(locals.length, 2);

      // Delete one cached video cleanly
      final deleted = await service.deleteDownloadedVideo(savedFile.path);
      expect(deleted, isTrue);
      expect(savedFile.existsSync(), isFalse);
      expect((await service.listDownloadedVideos()).length, 1);
    });

    testWidgets(
      'Cloud R2 Library modal lists videos, filters categories, downloads, and applies video to outer vinyl ring',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final tempDir = Directory.systemTemp.createTempSync('vinyl_r2_ui_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final fakeMp4Bytes = Uint8List.fromList(List<int>.filled(2048, 0x2A));
        final manifestPayload = utf8.encode(
          jsonEncode(<String, Object>{
            'videos': <Map<String, Object>>[
              <String, Object>{
                'id': 'anime_sakura_v1',
                'key': 'anime/sakura_drift.mp4',
                'title': 'Sakura Drift',
                'category': 'Anime',
                'sizeBytes': fakeMp4Bytes.length,
              },
              <String, Object>{
                'id': 'cyber_grid_v1',
                'key': 'cyberpunk/neon_grid.mp4',
                'title': 'Neon Grid',
                'category': 'Cyberpunk',
                'sizeBytes': fakeMp4Bytes.length,
              },
            ],
          }),
        );

        final dio = Dio()
          ..httpClientAdapter = _MockR2HttpAdapter(
            <String, ({int status, List<int> body, String contentType})>{
              '/manifest.json': (
                status: 200,
                body: manifestPayload,
                contentType: 'application/json',
              ),
              '/anime/sakura_drift.mp4': (
                status: 200,
                body: fakeMp4Bytes,
                contentType: 'video/mp4',
              ),
            },
          );

        final r2Service = VinylR2VideoCatalogService(
          dio: dio,
          storageDirProvider: () async => tempDir,
        );

        final container = ProviderContainer(
          overrides: [
            vinylR2VideoCatalogProvider.overrideWithValue(r2Service),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Center(
                    child: ElevatedButton(
                      key: const Key('open_studio_btn'),
                      onPressed: () =>
                          VinylDesignStudioSheet.show(ctx, accent: Colors.pink),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        // Open Vinyl Studio -> tap Cloud Library button
        await tester.tap(find.byKey(const Key('open_studio_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final r2Btn = find.byKey(
          const Key('vinyl_custom_media_open_r2_library'),
        );
        await tester.ensureVisible(r2Btn);
        await tester.tap(r2Btn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 320));

        expect(find.byKey(const Key('vinyl_r2_library_modal')), findsOneWidget);
        expect(find.byKey(const Key('vinyl_r2_close_button')), findsNothing);
        expect(find.byKey(const Key('vinyl_r2_done_button')), findsOneWidget);
        expect(find.byKey(const Key('vinyl_r2_item_anime_sakura_v1')), findsOneWidget);
        expect(find.byKey(const Key('vinyl_r2_item_cyber_grid_v1')), findsOneWidget);

        // Filter to Anime category only
        await tester.tap(find.byKey(const Key('vinyl_r2_cat_anime')));
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const Key('vinyl_r2_item_anime_sakura_v1')), findsOneWidget);
        expect(find.byKey(const Key('vinyl_r2_item_cyber_grid_v1')), findsNothing);

        // Download & auto-apply Sakura Drift
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('vinyl_r2_item_anime_sakura_v1')),
            matching: find.byKey(const Key('vinyl_r2_download_icon')),
          ),
        );
        for (var i = 0; i < 12; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 40));
          if (container.read(appSettingsProvider).hasVinylDeckCustomMedia) {
            break;
          }
        }

        final settings = container.read(appSettingsProvider);
        expect(settings.hasVinylDeckCustomMedia, isTrue);
        expect(settings.vinylDeckCustomMediaKind, VinylCustomMediaKind.video);
        expect(settings.vinylDeckCustomMediaName, 'Sakura Drift');
        expect(File(settings.vinylDeckCustomMediaPath).existsSync(), isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
