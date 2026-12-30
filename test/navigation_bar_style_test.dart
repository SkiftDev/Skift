import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/cloud/skift_cloud_sync_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/navigation_bar_style.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/shell/widgets/navigation_bar_style_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestNavAudioController extends SkiftAudioController {
  _TestNavAudioController(PlaybackState initial)
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        ) {
    state = initial;
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'NavigationBarStyle and FloatingNavPillAccent parse ids, persist via AppSettingsNotifier, and sync in cloud snapshot',
    () async {
      expect(
        NavigationBarStyle.fromId('classic'),
        NavigationBarStyle.classic,
      );
      expect(
        NavigationBarStyle.fromId('floating_pill'),
        NavigationBarStyle.floatingPill,
      );
      expect(
        NavigationBarStyle.fromId('unknown'),
        NavigationBarStyle.floatingPill,
      );
      expect(NavigationBarStyle.fromId(null), NavigationBarStyle.floatingPill);

      expect(
        FloatingNavPillAccent.fromId('emerald'),
        FloatingNavPillAccent.emerald,
      );
      expect(
        FloatingNavPillAccent.fromId('theme'),
        FloatingNavPillAccent.theme,
      );
      expect(
        FloatingNavPillAccent.fromId('invalid'),
        FloatingNavPillAccent.theme,
      );

      expect(
        FloatingNavPillSurface.fromId('plain'),
        FloatingNavPillSurface.plain,
      );
      expect(
        FloatingNavPillSurface.fromId('clear_glass'),
        FloatingNavPillSurface.clearGlass,
      );
      expect(
        FloatingNavPillSurface.fromId('mist_glass'),
        FloatingNavPillSurface.mistGlass,
      );
      expect(
        FloatingNavPillSurface.fromId('liquid_glass'),
        FloatingNavPillSurface.liquidGlass,
      );
      expect(
        FloatingNavPillSurface.fromId('frosted_glass'),
        FloatingNavPillSurface.frostedGlass,
      );
      expect(
        FloatingNavPillSurface.fromId('prism_glass'),
        FloatingNavPillSurface.prismGlass,
      );
      expect(
        FloatingNavPillSurface.fromId('invalid'),
        FloatingNavPillSurface.clearGlass,
      );
      expect(FloatingNavPillSurface.plain.isGlass, isFalse);
      for (final glass in const [
        FloatingNavPillSurface.clearGlass,
        FloatingNavPillSurface.mistGlass,
        FloatingNavPillSurface.liquidGlass,
        FloatingNavPillSurface.frostedGlass,
        FloatingNavPillSurface.prismGlass,
      ]) {
        expect(glass.isGlass, isTrue);
        expect(glass.blurSigma, greaterThan(0));
      }
      expect(
        FloatingNavPillSurface.clearGlass.blurSigma,
        lessThan(FloatingNavPillSurface.mistGlass.blurSigma),
      );
      expect(
        FloatingNavPillSurface.mistGlass.blurSigma,
        lessThan(FloatingNavPillSurface.liquidGlass.blurSigma),
      );
      expect(
        FloatingNavPillSurface.liquidGlass.blurSigma,
        lessThan(FloatingNavPillSurface.frostedGlass.blurSigma),
      );

      final ctrl = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ctrl.state.navigationBarStyle, NavigationBarStyle.floatingPill);
      expect(ctrl.state.floatingNavPillAccent, FloatingNavPillAccent.theme);
      expect(
        ctrl.state.floatingNavPillSurface,
        FloatingNavPillSurface.clearGlass,
      );

      await ctrl.setNavigationBarStyle(NavigationBarStyle.classic);
      await ctrl.setFloatingNavPillAccent(FloatingNavPillAccent.emerald);
      await ctrl.setFloatingNavPillSurface(FloatingNavPillSurface.plain);
      expect(ctrl.state.navigationBarStyle, NavigationBarStyle.classic);
      expect(ctrl.state.floatingNavPillAccent, FloatingNavPillAccent.emerald);
      expect(ctrl.state.floatingNavPillSurface, FloatingNavPillSurface.plain);

      final hydrated = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hydrated.state.navigationBarStyle, NavigationBarStyle.classic);
      expect(
        hydrated.state.floatingNavPillAccent,
        FloatingNavPillAccent.emerald,
      );
      expect(
        hydrated.state.floatingNavPillSurface,
        FloatingNavPillSurface.plain,
      );

      final syncService = SkiftCloudSyncService(
        config: SkiftAppConfig.initial(),
      );
      final snapshot = await syncService.readLocalSnapshot();
      final syncedSettings =
          snapshot.preferences['app_settings'] as Map<String, dynamic>?;
      expect(syncedSettings?['navigationBarStyle'], 'classic');
      expect(syncedSettings?['floatingNavPillAccent'], 'emerald');
      expect(syncedSettings?['floatingNavPillSurface'], 'plain');

      ctrl.dispose();
      hydrated.dispose();
    },
  );

  testWidgets(
    'NavigationBarStyleSelector switches style and reveals pill accent controls when Floating Pill is active',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: NavigationBarStyleSelector(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('floating_nav_pill_surface_selector')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('floating_nav_pill_accent_selector')),
        findsOneWidget,
      );

      for (final surface in FloatingNavPillSurface.values) {
        await tester.tap(find.byKey(Key('nav_pill_surface_${surface.id}')));
        await tester.pumpAndSettle();
        expect(
          container.read(appSettingsProvider).floatingNavPillSurface,
          surface,
        );
      }

      await tester.tap(find.byKey(const Key('nav_pill_surface_liquid_glass')));
      await tester.pumpAndSettle();
      expect(
        container.read(appSettingsProvider).floatingNavPillSurface,
        FloatingNavPillSurface.liquidGlass,
      );

      await tester.tap(find.byKey(const Key('nav_pill_accent_emerald')));
      await tester.pumpAndSettle();
      expect(
        container.read(appSettingsProvider).floatingNavPillAccent,
        FloatingNavPillAccent.emerald,
      );

      await tester.tap(find.byKey(const Key('nav_style_option_classic')));
      await tester.pumpAndSettle();
      expect(
        container.read(appSettingsProvider).navigationBarStyle,
        NavigationBarStyle.classic,
      );
      expect(
        find.byKey(const Key('floating_nav_pill_surface_selector')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('floating_nav_pill_accent_selector')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const Key('nav_style_option_floating_pill')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(appSettingsProvider).navigationBarStyle,
        NavigationBarStyle.floatingPill,
      );
    },
  );

  testWidgets(
    'MobileShell renders Floating Pill dock with expanded active capsule and circular inactive tabs, and animates cleanly on tab switch',
    (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith(
            (ref) async => const PulseFeedData.offline(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SkiftApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      // Default renders Floating Pill + Clear Glass + App Theme
      expect(find.byKey(const Key('classic_bottom_bar')), findsNothing);
      expect(find.byKey(const Key('floating_pill_bottom_bar')), findsOneWidget);
      expect(
        find.byKey(const Key('floating_pill_surface_clear_glass')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('floating_pill_liquid_glass_surface')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('floating_pill_plain_surface')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('floating_pill_bottom_bar')),
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('floating_pill_active_tab_0')), findsOneWidget);
      expect(find.byKey(const Key('floating_pill_circle_tab_1')), findsOneWidget);
      expect(find.byKey(const Key('floating_pill_circle_tab_2')), findsOneWidget);
      expect(find.byKey(const Key('floating_pill_circle_tab_3')), findsOneWidget);

      // Switch across glass variants and verify each renders with BackdropFilter
      for (final glass in const [
        FloatingNavPillSurface.mistGlass,
        FloatingNavPillSurface.liquidGlass,
        FloatingNavPillSurface.frostedGlass,
        FloatingNavPillSurface.prismGlass,
      ]) {
        await container
            .read(appSettingsProvider.notifier)
            .setFloatingNavPillSurface(glass);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('floating_pill_liquid_glass_surface')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('floating_pill_surface_${glass.id}')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('floating_pill_bottom_bar')),
            matching: find.byType(BackdropFilter),
          ),
          findsOneWidget,
        );
      }

      // Switch to Plain surface and verify solid dock renders cleanly
      await container
          .read(appSettingsProvider.notifier)
          .setFloatingNavPillSurface(FloatingNavPillSurface.plain);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('floating_pill_plain_surface')), findsOneWidget);
      expect(
        find.byKey(const Key('floating_pill_liquid_glass_surface')),
        findsNothing,
      );

      // Switch to Classic bar and back to Floating Pill
      await container
          .read(appSettingsProvider.notifier)
          .setNavigationBarStyle(NavigationBarStyle.classic);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('classic_bottom_bar')), findsOneWidget);
      expect(find.byKey(const Key('floating_pill_bottom_bar')), findsNothing);

      await container
          .read(appSettingsProvider.notifier)
          .setNavigationBarStyle(NavigationBarStyle.floatingPill);
      await tester.pumpAndSettle();

      final activeSize =
          tester.getSize(find.byKey(const Key('floating_pill_active_tab_0')));
      final circleSize =
          tester.getSize(find.byKey(const Key('floating_pill_circle_tab_1')));
      expect(activeSize.width, greaterThan(circleSize.width * 2.0));
      expect(circleSize.width, closeTo(circleSize.height, 0.5));
      expect(activeSize.height, closeTo(circleSize.height, 0.5));

      // Switch to Library tab and verify active pill transfers smoothly
      await tester.tap(find.byKey(const Key('nav_tab_1')));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('floating_pill_circle_tab_0')), findsOneWidget);
      expect(find.byKey(const Key('floating_pill_active_tab_1')), findsOneWidget);
      final libraryActiveSize =
          tester.getSize(find.byKey(const Key('floating_pill_active_tab_1')));
      final homeCircleSize =
          tester.getSize(find.byKey(const Key('floating_pill_circle_tab_0')));
      expect(libraryActiveSize.width, greaterThan(homeCircleSize.width * 2.0));
      expect(homeCircleSize.width, closeTo(homeCircleSize.height, 0.5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Navigation bar uses Material 3 indicator and switches to Material 3 icons only when MinX-M3E UI is enabled',
    (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          pulseFeedProvider.overrideWith(
            (ref) async => const PulseFeedData.offline(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SkiftApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      // Classic UI + Floating Pill: original icons kept (no M3 library/radio/tune icons)
      final floatingBar = find.byKey(const Key('floating_pill_bottom_bar'));
      expect(floatingBar, findsOneWidget);
      expect(
        find.descendant(
          of: floatingBar,
          matching: find.byIcon(Icons.library_music_rounded),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: floatingBar,
          matching: find.byIcon(Icons.podcasts_rounded),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: floatingBar,
          matching: find.byIcon(Icons.equalizer_rounded),
        ),
        findsNothing,
      );

      // Classic UI + Full-width bar: M3 indicator pill active, original icons kept
      await container
          .read(appSettingsProvider.notifier)
          .setNavigationBarStyle(NavigationBarStyle.classic);
      await tester.pumpAndSettle();

      final classicBar = find.byKey(const Key('classic_bottom_bar'));
      expect(classicBar, findsOneWidget);
      // In Liquid Glass mode (default), selected indicator pill background is transparent
      final glassIndicator = tester.widget<AnimatedContainer>(
        find.byKey(const Key('m3_nav_indicator_0')),
      );
      expect(
        (glassIndicator.decoration as BoxDecoration?)?.color,
        Colors.transparent,
      );
      // Switch to Plain mode: selected indicator pill background appears (Gray default -> AMOLED pure black)
      await container
          .read(appSettingsProvider.notifier)
          .setClassicNavBarSurface(ClassicNavBarSurface.plain);
      await tester.pumpAndSettle();
      final plainIndicator = tester.widget<AnimatedContainer>(
        find.byKey(const Key('m3_nav_indicator_0')),
      );
      expect(
        (plainIndicator.decoration as BoxDecoration?)?.color,
        isNot(Colors.transparent),
      );
      expect(
        tester.widget<Material>(classicBar).color,
        const Color(0xFF15161B),
      );
      await container
          .read(appSettingsProvider.notifier)
          .setClassicNavBarTone(ClassicNavBarTone.amoled);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Material>(classicBar).color,
        const Color(0xFF000000),
      );
      expect(
        tester.getSize(find.byKey(const Key('m3_nav_indicator_0'))).width,
        closeTo(64.0, 0.5),
      );
      expect(
        tester.getSize(find.byKey(const Key('m3_nav_indicator_1'))).width,
        closeTo(0.0, 0.5),
      );
      expect(
        find.descendant(
          of: classicBar,
          matching: find.byIcon(Icons.home_rounded),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: classicBar,
          matching: find.byIcon(Icons.library_music_rounded),
        ),
        findsNothing,
      );

      // Enable MinX-M3E UI (default MinimalX): uses MinimalX M3 outlined/rounded icons
      await container
          .read(appSettingsProvider.notifier)
          .setUiStyle(AppUiStyle.minxM3e);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: classicBar,
          matching: find.byIcon(Icons.home_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: classicBar,
          matching: find.byIcon(Icons.library_music_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: classicBar,
          matching: find.byIcon(Icons.sensors_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: classicBar,
          matching: find.byIcon(Icons.tune_outlined),
        ),
        findsOneWidget,
      );

      // Tap Library tab and verify M3 indicator & selected M3 icon transfer
      await tester.tap(find.byKey(const Key('nav_tab_1')));
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byKey(const Key('m3_nav_indicator_0'))).width,
        closeTo(0.0, 0.5),
      );
      expect(
        tester.getSize(find.byKey(const Key('m3_nav_indicator_1'))).width,
        closeTo(64.0, 0.5),
      );
      expect(
        find.descendant(
          of: classicBar,
          matching: find.byIcon(Icons.library_music_rounded),
        ),
        findsOneWidget,
      );

      // Enable Expressive Icons in MinimalX + Floating Pill: switches to consistent M3E icons
      await container
          .read(appSettingsProvider.notifier)
          .setMinxMinimalXExpressiveIcons(true);
      await container
          .read(appSettingsProvider.notifier)
          .setNavigationBarStyle(NavigationBarStyle.floatingPill);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: floatingBar,
          matching: find.byIcon(Icons.home_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: floatingBar,
          matching: find.byIcon(Icons.library_music_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: floatingBar,
          matching: find.byIcon(Icons.podcasts_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: floatingBar,
          matching: find.byIcon(Icons.equalizer_rounded),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Floating Pill mini-player drags smoothly into nav dock, back to original position, and undocks without stopping mid-drag',
    (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      const track = MediaTrack(
        id: 'ytm_drag_test',
        videoId: 'dragtest123',
        title: 'Midnight City',
        artist: 'M83',
        provider: TrackProvider.ytmusic,
        durationSec: 243,
      );

      final container = ProviderContainer(
        overrides: [
          onboardingCompletedProvider.overrideWith(
            (ref) => OnboardingNotifier(initialValue: true),
          ),
          audioControllerProvider.overrideWith(
            (ref) => _TestNavAudioController(
              const PlaybackState(
                currentTrack: track,
                queue: [track],
                queueIndex: 0,
                isPlaying: false,
                duration: Duration(seconds: 243),
              ),
            ),
          ),
          pulseFeedProvider.overrideWith(
            (ref) async => const PulseFeedData.offline(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SkiftApp(),
        ),
      );
      await tester.pumpAndSettle();

      final miniBarFinder = find.byKey(const Key('mini_player_bar'));
      final dockedMiniFinder =
          find.byKey(const Key('docked_center_mini_player'));
      expect(miniBarFinder, findsOneWidget);
      expect(dockedMiniFinder, findsNothing);

      final initialTopY = tester.getTopLeft(miniBarFinder).dy;

      // 1. Slow incremental drag DOWN toward nav menu and BACK UP to original
      // position in a single continuous gesture (must not unmount/stop mid-drag).
      final startCenter = tester.getCenter(miniBarFinder);
      final cancelGesture = await tester.startGesture(startCenter);
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await cancelGesture.moveBy(const Offset(0, 5));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final midDragDownY = tester.getTopLeft(miniBarFinder).dy;
      expect(midDragDownY, greaterThan(initialTopY + 20.0));

      for (var i = 0; i < 10; i++) {
        await cancelGesture.moveBy(const Offset(0, -5));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final returnedY = tester.getTopLeft(miniBarFinder).dy;
      expect(returnedY, closeTo(initialTopY, 2.0));

      await cancelGesture.up();
      await tester.pumpAndSettle();
      expect(miniBarFinder, findsOneWidget);
      expect(dockedMiniFinder, findsNothing);
      expect(tester.getTopLeft(miniBarFinder).dy, closeTo(initialTopY, 1.0));

      // 2. Slow incremental drag DOWN into the floating pill nav menu to dock.
      final dockGesture =
          await tester.startGesture(tester.getCenter(miniBarFinder));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await dockGesture.moveBy(const Offset(0, 5));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tester.getTopLeft(miniBarFinder).dy, greaterThan(initialTopY + 30.0));
      await dockGesture.up();
      await tester.pumpAndSettle();

      expect(miniBarFinder, findsNothing);
      expect(dockedMiniFinder, findsOneWidget);

      // 3. Slow incremental drag UP from docked nav and BACK DOWN to cancel.
      final dockedInitialY = tester.getTopLeft(dockedMiniFinder).dy;
      final cancelUndock =
          await tester.startGesture(tester.getCenter(dockedMiniFinder));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await cancelUndock.moveBy(const Offset(0, -5));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        tester.getTopLeft(dockedMiniFinder).dy,
        lessThan(dockedInitialY - 15.0),
      );
      for (var i = 0; i < 8; i++) {
        await cancelUndock.moveBy(const Offset(0, 5));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await cancelUndock.up();
      await tester.pumpAndSettle();
      expect(dockedMiniFinder, findsOneWidget);
      expect(miniBarFinder, findsNothing);
      expect(
        tester.getTopLeft(dockedMiniFinder).dy,
        closeTo(dockedInitialY, 1.0),
      );

      // 4. Slow incremental drag UP past threshold to undock back to original position.
      final undockGesture =
          await tester.startGesture(tester.getCenter(dockedMiniFinder));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await undockGesture.moveBy(const Offset(0, -5));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        tester.getTopLeft(dockedMiniFinder).dy,
        lessThan(dockedInitialY - 25.0),
      );
      await undockGesture.up();
      await tester.pumpAndSettle();

      expect(miniBarFinder, findsOneWidget);
      expect(dockedMiniFinder, findsNothing);
      expect(tester.getTopLeft(miniBarFinder).dy, closeTo(initialTopY, 1.0));
      expect(tester.takeException(), isNull);
    },
  );
}
