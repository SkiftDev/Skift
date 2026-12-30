import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/lumino_icons.dart';
import 'package:skift_app/shared/widgets/tyfs_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Emerald Green AppColorScheme & Spotify-green brand banners', () {
    test('Default color scheme is Sunset Peach (#FF9A5C) with Purple & Emerald options', () {
      final defaultDark = SkiftTheme.dark().extension<SkiftThemeTokens>()!;
      final defaultLight = SkiftTheme.light().extension<SkiftThemeTokens>()!;

      expect(defaultDark.colorScheme, AppColorScheme.sunsetPeach);
      expect(defaultDark.accent, const Color(0xFFFF9A5C));
      expect(defaultLight.colorScheme, AppColorScheme.sunsetPeach);
      expect(defaultLight.accent, SkiftPalette.sunsetPeachDark);
      expect(AppColorScheme.fromId(null), AppColorScheme.sunsetPeach);
      expect(
        AppColorScheme.values,
        const [
          AppColorScheme.sunsetPeach,
          AppColorScheme.orchidLilac,
          AppColorScheme.emeraldGreen,
        ],
      );
    });

    test('Theme tokens, banner paths, legacy icon remap, and Lumino gradients match Emerald Green', () {
      final darkEmerald = SkiftTheme.dark(
        colorScheme: AppColorScheme.emeraldGreen,
      ).extension<SkiftThemeTokens>()!;
      final lightEmerald = SkiftTheme.light(
        colorScheme: AppColorScheme.emeraldGreen,
      ).extension<SkiftThemeTokens>()!;

      expect(darkEmerald.colorScheme, AppColorScheme.emeraldGreen);
      expect(darkEmerald.accent, const Color(0xFF25E066));
      expect(lightEmerald.accent, SkiftPalette.emeraldGreenDark);

      expect(
        darkEmerald.headerBannerAsset(Brightness.dark),
        'assets/brand/skift_header_white.svg',
      );
      expect(
        lightEmerald.headerBannerAsset(Brightness.light),
        'assets/brand/skift_header_black.svg',
      );

      // Hardcoded lilac/violet icon accents remap cleanly to Emerald Green
      expect(
        darkEmerald.remapLegacyAccent(SkiftPalette.wordmarkLilac),
        SkiftPalette.emeraldGreen,
      );
      expect(
        darkEmerald.remapLegacyAccent(SkiftPalette.electricViolet),
        SkiftPalette.emeraldGreenSecondary,
      );

      // Lumino 3D Gloss icons keep their original gradient palette untouched
      final luminoSvg = LuminoIcons.markupForTyfsGlyph(TyfsIconGlyph.play);
      expect(luminoSvg, contains('#8F57FF'));
    });

    test('AppSettingsNotifier persists AppColorScheme and disables Minimal Color on selection', () async {
      final notifier = AppSettingsNotifier();
      await notifier.setMinimalColorScheme(true);
      expect(notifier.state.minimalColorScheme, isTrue);

      await notifier.setColorScheme(AppColorScheme.emeraldGreen);
      expect(notifier.state.colorScheme, AppColorScheme.emeraldGreen);
      expect(notifier.state.minimalColorScheme, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('skift_app_color_scheme_v1'), 'emerald_green');
      expect(prefs.getBool('skift_minimal_color_scheme_v1'), isFalse);
    });

    testWidgets(
      'AppColorSchemeSelector switches app theme & Home header banner live to Emerald Green',
      (tester) async {
        const track = MediaTrack(
          id: 'ytm_emerald_1',
          videoId: 'emr12345678',
          title: 'Emerald Song',
          artist: 'Skift Artist',
          provider: TrackProvider.ytmusic,
          durationSec: 200,
        );

        final container = ProviderContainer(
          overrides: [
            onboardingCompletedProvider.overrideWith(
              (ref) => OnboardingNotifier(initialValue: true),
            ),
            pulseFeedProvider.overrideWith(
              (ref) async => const PulseFeedData(
                ytmShelves: [
                  MusicShelf(
                    title: 'Quick picks',
                    subtitle: 'YOUTUBE MUSIC',
                    tracks: [track],
                  ),
                ],
                soundCloudTrending: [],
                serverVaultTracks: [],
                isFromLiveServer: true,
                source: PreferredSoundSource.ytMusic,
              ),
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

        // Default dark mode uses white monoline header logo
        final initialLogo = tester.widget<SvgPicture>(
          find.byKey(const Key('home_skift_logo')),
        );
        expect(
          (initialLogo.bytesLoader as SvgAssetLoader).assetName,
          'assets/brand/skift_header_white.svg',
        );

        // Open Appearance via AppColorSchemeSelector in a standalone route or directly via state
        await container
            .read(appSettingsProvider.notifier)
            .setColorScheme(AppColorScheme.emeraldGreen);
        await tester.pumpAndSettle();

        final emeraldLogo = tester.widget<SvgPicture>(
          find.byKey(const Key('home_skift_logo')),
        );
        expect(
          (emeraldLogo.bytesLoader as SvgAssetLoader).assetName,
          'assets/brand/skift_header_white.svg',
        );

        // Switch to Light mode and verify the adaptive black monoline header logo is used
        container.read(themeModeProvider.notifier).state = ThemeMode.light;
        await tester.pumpAndSettle();

        final lightEmeraldLogo = tester.widget<SvgPicture>(
          find.byKey(const Key('home_skift_logo')),
        );
        expect(
          (lightEmeraldLogo.bytesLoader as SvgAssetLoader).assetName,
          'assets/brand/skift_header_black.svg',
        );

        // Verify AppColorSchemeSelector renders & toggles cleanly via tap
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: SkiftTheme.dark(
                colorScheme: AppColorScheme.emeraldGreen,
              ),
              home: const Scaffold(body: Center(child: AppColorSchemeSelector())),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('app_color_scheme_selector')), findsOneWidget);
        expect(
          find.byKey(const Key('color_scheme_option_sunset_peach')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('color_scheme_option_emerald_green')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('color_scheme_option_orchid_lilac')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(appSettingsProvider).colorScheme,
          AppColorScheme.orchidLilac,
        );
        await tester.tap(
          find.byKey(const Key('color_scheme_option_sunset_peach')),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(appSettingsProvider).colorScheme,
          AppColorScheme.sunsetPeach,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
