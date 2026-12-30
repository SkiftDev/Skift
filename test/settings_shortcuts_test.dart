import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/widgets/minx_library_view.dart';
import 'package:skift_app/features/profile/widgets/settings_shortcuts.dart';
import 'package:skift_app/shared/widgets/apple_x_settings.dart';
import 'package:skift_app/shared/widgets/jigg_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final style in AppUiStyle.values) {
    testWidgets(
        'Settings shortcuts respond to taps and large text in ${style.name}',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      var effects = 0;
      var crate = 0;
      Future<void> render(double scale) async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(uiStyle: style),
              home: Scaffold(
                body: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: SizedBox(
                    width: 288,
                    child: SettingsShortcuts(
                      onOpenEffects: () => effects++,
                      onOpenCrate: () => crate++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await render(1);
      final effect = find.byKey(const Key('profile_stat_effect_tile'));
      final quality = find.byKey(const Key('profile_stat_quality_tile'));
      final library = find.byKey(const Key('profile_stat_vault_tile'));
      expect(tester.getTopLeft(effect).dy, tester.getTopLeft(library).dy);
      if (style.isAppleX) {
        expect(
          tester
              .widgetList<AppleXSettingsIcon>(find.byType(AppleXSettingsIcon))
              .map((icon) => icon.feature),
          ['Effect', 'Quality', 'Local'],
        );
      } else {
        expect(
            tester
                .widgetList<JiggIcon>(find.byType(JiggIcon))
                .map((i) => i.svgAsset)
                .toSet(),
            {
              'assets/icons/settings_effect.svg',
              'assets/icons/settings_quality.svg',
              'assets/icons/settings_local.svg',
            });
      }
      expect(find.text('LOCAL'), findsOneWidget);
      expect(find.text('CRATE'), findsNothing);
      final before = container.read(audioFxProvider).quality;
      await tester.tap(effect);
      await tester.tap(quality);
      await tester.tap(library);
      await tester.pumpAndSettle();
      expect(effects, 1);
      expect(crate, 1);
      final after = container.read(audioFxProvider).quality;
      expect(after, isNot(before));
      expect(find.text(after.shortLabel), findsOneWidget);
      await render(2);
      expect(
        tester.getTopLeft(library).dy,
        greaterThan(tester.getBottomLeft(effect).dy),
      );
      expect(
        tester.getSemantics(quality).getSemanticsData().hint,
        'Cycle stream quality',
      );
    });
  }

  testWidgets(
      'Local shortcut request auto-opens Local Library on mount and repeat tap',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    // Simulate Settings -> Local tap before MinxLibraryView is mounted.
    container.read(libraryTabProvider.notifier).state = LibraryTab.device;
    container.read(libraryOpenRequestProvider.notifier).state = (
      seq: 1,
      tab: LibraryTab.device,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.minxM3e),
          home: Scaffold(
            body: MinxLibraryView(
              combinedTracks: const [],
              activeTab: LibraryTab.device,
              likedSongs: const [],
              downloadedTracks: const [],
              deviceFiles: const [],
              savedYtm: const [],
              savedSoundCloud: const [],
              savedRadio: const [],
              playlists: const [],
              currentTrackId: null,
              isPlaying: false,
              onSelectTab: (_) {},
              onPlayTrack: (_, __) {},
              onShuffleTracks: (_) {},
              onOpenTrackOptions: (_, __) {},
              onOpenLocalImport: () {},
              onOpenTools: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('minx_library_section_device')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('minx_library_header')), findsNothing);
    expect(container.read(libraryOpenRequestProvider), isNull);

    // Navigate back to the hub, then trigger Settings -> Local again while
    // libraryTabProvider is still LibraryTab.device.
    await tester.tap(find.byKey(const Key('minx_lib_section_back_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('minx_library_header')), findsOneWidget);

    container.read(libraryOpenRequestProvider.notifier).state = (
      seq: 2,
      tab: LibraryTab.device,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('minx_library_section_device')),
      findsOneWidget,
    );
  });
}
