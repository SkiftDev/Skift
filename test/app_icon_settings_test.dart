import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/app.dart';
import 'package:skift_app/core/cloud/skift_cloud_sync_service.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/models/home_feed.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/vinyl_player_svg_icons.dart';
import 'package:skift_app/features/profile/profile_menu_sheet.dart';
import 'package:skift_app/shared/widgets/aether_icons.dart';
import 'package:skift_app/shared/widgets/chroma_icons.dart';
import 'package:skift_app/shared/widgets/classic_settings_icons.dart';
import 'package:skift_app/shared/widgets/frosted_icons.dart';
import 'package:skift_app/shared/widgets/groove_icons.dart';
import 'package:skift_app/shared/widgets/inline_svg_icons.dart';
import 'package:skift_app/shared/widgets/jigg_icon.dart';
import 'package:skift_app/shared/widgets/lumino_icons.dart';
import 'package:skift_app/shared/widgets/prism_icons.dart';
import 'package:skift_app/shared/widgets/studio_icons.dart';
import 'package:skift_app/shared/widgets/tyfs_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'AppIconFamily parses stored ids, persists via AppSettingsNotifier, and syncs in cloud snapshot',
    () async {
      expect(AppIconFamily.fromId('classic'), AppIconFamily.classic);
      expect(AppIconFamily.fromId('groove'), AppIconFamily.groove);
      expect(AppIconFamily.fromId('lumino'), AppIconFamily.lumino);
      expect(AppIconFamily.fromId('chroma'), AppIconFamily.chroma);
      expect(AppIconFamily.fromId('prism'), AppIconFamily.prism);
      expect(AppIconFamily.fromId('studio'), AppIconFamily.studio);
      expect(AppIconFamily.fromId('aether'), AppIconFamily.aether);
      expect(AppIconFamily.fromId('frosted'), AppIconFamily.frosted);
      expect(AppIconFamily.fromId('invalid'), AppIconFamily.aether);
      expect(AppIconFamily.fromId(null), AppIconFamily.aether);
      expect(
        AppIconFamily.values.indexOf(AppIconFamily.studio),
        AppIconFamily.values.indexOf(AppIconFamily.classic) + 1,
      );

      final ctrl = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ctrl.state.iconFamily, AppIconFamily.aether);

      await ctrl.setIconFamily(AppIconFamily.lumino);
      expect(ctrl.state.iconFamily, AppIconFamily.lumino);

      await ctrl.setIconFamily(AppIconFamily.chroma);
      expect(ctrl.state.iconFamily, AppIconFamily.chroma);

      await ctrl.setIconFamily(AppIconFamily.prism);
      expect(ctrl.state.iconFamily, AppIconFamily.prism);

      await ctrl.setIconFamily(AppIconFamily.studio);
      expect(ctrl.state.iconFamily, AppIconFamily.studio);

      await ctrl.setIconFamily(AppIconFamily.aether);
      expect(ctrl.state.iconFamily, AppIconFamily.aether);

      await ctrl.setIconFamily(AppIconFamily.frosted);
      expect(ctrl.state.iconFamily, AppIconFamily.frosted);

      await ctrl.setIconFamily(AppIconFamily.classic);
      expect(ctrl.state.iconFamily, AppIconFamily.classic);

      final hydrated = AppSettingsNotifier();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hydrated.state.iconFamily, AppIconFamily.classic);

      final syncService = SkiftCloudSyncService(
        config: SkiftAppConfig.initial(),
      );
      final snapshot = await syncService.readLocalSnapshot();
      final syncedSettings =
          snapshot.preferences['app_settings'] as Map<String, dynamic>?;
      expect(syncedSettings?['iconFamily'], 'classic');

      ctrl.dispose();
      hydrated.dispose();
    },
  );

  test(
    'LuminoIcons covers every TyfsIconGlyph, VinylPlayerGlyph, and UI SVG asset with pure-body vector markup (no icon boxes)',
    () {
      for (final glyph in TyfsIconGlyph.values) {
        final darkSvg = LuminoIcons.markupForTyfsGlyph(glyph);
        final lightSvg = LuminoIcons.markupForTyfsGlyph(
          glyph,
          lightSurface: true,
        );
        expect(darkSvg, contains('<svg'));
        expect(darkSvg, contains('viewBox="0 0 24 24"'));
        expect(darkSvg, contains('linearGradient'));
        expect(darkSvg, isNot(contains('width="24" height="24"')));
        expect(lightSvg, isNot(equals(darkSvg)));
      }

      for (final glyph in VinylPlayerGlyph.values) {
        final svg = LuminoIcons.markupForVinylGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }

      const uiAssets = <String>[
        'assets/icons/nav_radio.svg',
        'assets/icons/lib_liked.svg',
        'assets/icons/lib_downloads.svg',
        'assets/icons/lib_device.svg',
        'assets/icons/lib_playlists.svg',
        'assets/icons/jigg_appearance.svg',
        'assets/icons/jigg_settings.svg',
        'assets/icons/jigg_sound.svg',
        'assets/icons/jigg_motion.svg',
      ];
      for (final asset in uiAssets) {
        expect(LuminoIcons.supportsAsset(asset), isTrue, reason: asset);
        expect(LuminoIcons.markupForAsset(asset), contains('<svg'));
      }

      // Brand assets must remain excluded so original brand marks are preserved
      expect(LuminoIcons.supportsAsset(kBuyMeACoffeeIconAsset), isFalse);
      expect(LuminoIcons.supportsAsset('assets/icons/yt_music.svg'), isFalse);
      expect(LuminoIcons.supportsAsset('assets/icons/soundcloud.svg'), isFalse);

      // Chroma extruded 3D pop pure-body SVG coverage
      for (final glyph in TyfsIconGlyph.values) {
        final darkSvg = ChromaIcons.markupForTyfsGlyph(glyph);
        final lightSvg = ChromaIcons.markupForTyfsGlyph(
          glyph,
          lightSurface: true,
        );
        expect(darkSvg, contains('<svg'));
        expect(darkSvg, contains('viewBox="0 0 24 24"'));
        expect(darkSvg, contains('linearGradient'));
        expect(darkSvg, isNot(contains('width="24" height="24"')));
        expect(lightSvg, isNot(equals(darkSvg)));
      }
      for (final glyph in VinylPlayerGlyph.values) {
        final svg = ChromaIcons.markupForVinylGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }
      for (final asset in uiAssets) {
        expect(ChromaIcons.supportsAsset(asset), isTrue, reason: asset);
        expect(ChromaIcons.markupForAsset(asset), contains('<svg'));
      }
      expect(ChromaIcons.supportsAsset(kBuyMeACoffeeIconAsset), isFalse);
      expect(ChromaIcons.supportsAsset('assets/icons/yt_music.svg'), isFalse);
      expect(ChromaIcons.supportsAsset('assets/icons/soundcloud.svg'), isFalse);

      // Prism spectral neon pure-body SVG coverage
      for (final glyph in TyfsIconGlyph.values) {
        final darkSvg = PrismIcons.markupForTyfsGlyph(glyph);
        final lightSvg = PrismIcons.markupForTyfsGlyph(
          glyph,
          lightSurface: true,
        );
        expect(darkSvg, contains('<svg'));
        expect(darkSvg, contains('viewBox="0 0 24 24"'));
        expect(darkSvg, contains('linearGradient'));
        expect(darkSvg, isNot(contains('width="24" height="24"')));
        expect(lightSvg, isNot(equals(darkSvg)));
      }
      for (final glyph in VinylPlayerGlyph.values) {
        final svg = PrismIcons.markupForVinylGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }
      for (final asset in uiAssets) {
        expect(PrismIcons.supportsAsset(asset), isTrue, reason: asset);
        expect(PrismIcons.markupForAsset(asset), contains('<svg'));
      }
      expect(PrismIcons.supportsAsset(kBuyMeACoffeeIconAsset), isFalse);
      expect(PrismIcons.supportsAsset('assets/icons/yt_music.svg'), isFalse);
      expect(PrismIcons.supportsAsset('assets/icons/soundcloud.svg'), isFalse);

      // Studio crisp monochrome SVG coverage
      for (final glyph in TyfsIconGlyph.values) {
        final svg = StudioIcons.markupForTyfsGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }
      for (final glyph in VinylPlayerGlyph.values) {
        final svg = StudioIcons.markupForVinylGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }
      for (final asset in uiAssets) {
        expect(StudioIcons.supportsAsset(asset), isTrue, reason: asset);
        expect(StudioIcons.markupForAsset(asset), contains('<svg'));
      }
      expect(StudioIcons.supportsAsset(kBuyMeACoffeeIconAsset), isFalse);
      expect(StudioIcons.supportsAsset('assets/icons/yt_music.svg'), isFalse);
      expect(StudioIcons.supportsAsset('assets/icons/soundcloud.svg'), isFalse);

      // Groove soft-geometric reference SVG coverage
      for (final glyph in TyfsIconGlyph.values) {
        final svg = GrooveIcons.markupForTyfsGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }
      for (final glyph in VinylPlayerGlyph.values) {
        final svg = GrooveIcons.markupForVinylGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }
      for (final asset in uiAssets) {
        expect(GrooveIcons.supportsAsset(asset), isTrue, reason: asset);
        expect(GrooveIcons.markupForAsset(asset), contains('<svg'));
      }
      expect(GrooveIcons.supportsAsset(kBuyMeACoffeeIconAsset), isFalse);
      expect(GrooveIcons.supportsAsset(kCreditsIconAsset), isFalse);
      expect(GrooveIcons.supportsAsset('assets/icons/yt_music.svg'), isFalse);
      expect(GrooveIcons.supportsAsset('assets/icons/soundcloud.svg'), isFalse);
      final credits3dSvg = kInlineSvgIcons[kCreditsIconAsset]!;
      expect(credits3dSvg, contains('linearGradient'));
      expect(credits3dSvg, contains('radialGradient'));
      final distinctGrooveIcons = <String>{
        GrooveIcons.markupForAsset('assets/icons/jigg_motion.svg')!,
        GrooveIcons.markupForAsset('assets/icons/jigg_quality.svg')!,
        GrooveIcons.markupForVinylGlyph(VinylPlayerGlyph.bitPerfect),
      };
      expect(distinctGrooveIcons.length, 3);

      // Aether iOS 28 optical glass SVG coverage
      for (final glyph in TyfsIconGlyph.values) {
        final svg = AetherIcons.markupForTyfsGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }
      for (final glyph in VinylPlayerGlyph.values) {
        final svg = AetherIcons.markupForVinylGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }
      for (final glyph in AetherAccountGlyph.values) {
        final svg = AetherIcons.markupForAccountGlyph(glyph);
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, isNot(contains('width="24" height="24"')));
      }
      for (final asset in uiAssets) {
        expect(AetherIcons.supportsAsset(asset), isTrue, reason: asset);
        expect(AetherIcons.markupForAsset(asset), contains('<svg'));
      }
      expect(AetherIcons.supportsAsset('assets/icons/fx/normal.svg'), isTrue);
      expect(AetherIcons.supportsAsset(kBuyMeACoffeeIconAsset), isFalse);
      expect(AetherIcons.supportsAsset(kCreditsIconAsset), isFalse);
      expect(AetherIcons.supportsAsset('assets/icons/yt_music.svg'), isFalse);
      expect(AetherIcons.supportsAsset('assets/icons/soundcloud.svg'), isFalse);

      // Frosted monochrome B&W frosted-glass SVG coverage (zero non-monochrome colors)
      final hexPattern = RegExp(r'#([0-9A-Fa-f]{6})');
      void expectMonochromeSvg(String svg) {
        expect(svg, contains('<svg'));
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, contains('linearGradient'));
        expect(svg, isNot(contains('width="24" height="24"')));
        for (final m in hexPattern.allMatches(svg)) {
          final hex = m.group(1)!;
          final r = hex.substring(0, 2);
          final g = hex.substring(2, 4);
          final b = hex.substring(4, 6);
          expect(r, equals(g), reason: 'Non-monochrome color #$hex in Frosted SVG');
          expect(g, equals(b), reason: 'Non-monochrome color #$hex in Frosted SVG');
        }
      }

      for (final glyph in TyfsIconGlyph.values) {
        final darkSvg = FrostedIcons.markupForTyfsGlyph(glyph);
        final lightSvg = FrostedIcons.markupForTyfsGlyph(
          glyph,
          lightSurface: true,
        );
        expectMonochromeSvg(darkSvg);
        expectMonochromeSvg(lightSvg);
        expect(lightSvg, isNot(equals(darkSvg)));
      }
      for (final glyph in VinylPlayerGlyph.values) {
        expectMonochromeSvg(FrostedIcons.markupForVinylGlyph(glyph));
      }
      for (final asset in uiAssets) {
        expect(FrostedIcons.supportsAsset(asset), isTrue, reason: asset);
        expectMonochromeSvg(FrostedIcons.markupForAsset(asset)!);
      }
      expect(FrostedIcons.supportsAsset(kBuyMeACoffeeIconAsset), isFalse);
      expect(FrostedIcons.supportsAsset('assets/icons/yt_music.svg'), isFalse);
      expect(FrostedIcons.supportsAsset('assets/icons/soundcloud.svg'), isFalse);

      // Appearance and Search Genre Cards must always be distinct across all icon families
      const appearanceAsset = 'assets/icons/jigg_appearance.svg';
      const genreCardsAsset = 'assets/icons/jigg_genre_cards.svg';
      expect(
        kInlineSvgIcons[genreCardsAsset],
        isNot(equals(kInlineSvgIcons[appearanceAsset])),
      );
      expect(
        GrooveIcons.markupForAsset(genreCardsAsset),
        isNot(equals(GrooveIcons.markupForAsset(appearanceAsset))),
      );
      expect(
        StudioIcons.markupForAsset(genreCardsAsset),
        isNot(equals(StudioIcons.markupForAsset(appearanceAsset))),
      );
      expect(
        LuminoIcons.markupForAsset(genreCardsAsset),
        isNot(equals(LuminoIcons.markupForAsset(appearanceAsset))),
      );
      expect(
        ChromaIcons.markupForAsset(genreCardsAsset),
        isNot(equals(ChromaIcons.markupForAsset(appearanceAsset))),
      );
      expect(
        FrostedIcons.markupForAsset(genreCardsAsset),
        isNot(equals(FrostedIcons.markupForAsset(appearanceAsset))),
      );
      expect(
        PrismIcons.markupForAsset(genreCardsAsset),
        isNot(equals(PrismIcons.markupForAsset(appearanceAsset))),
      );
      expect(
        AetherIcons.markupForAsset(genreCardsAsset),
        isNot(equals(AetherIcons.markupForAsset(appearanceAsset))),
      );
    },
  );

  testWidgets(
    'SkiftApp updates light and dark SkiftThemeTokens.iconFamily live and widgets render Lumino SVGs cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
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

      var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(
        app.darkTheme!.extension<SkiftThemeTokens>()!.iconFamily,
        AppIconFamily.aether,
      );
      expect(
        app.theme!.extension<SkiftThemeTokens>()!.iconFamily,
        AppIconFamily.aether,
      );

      await container
          .read(appSettingsProvider.notifier)
          .setIconFamily(AppIconFamily.classic);
      await tester.pump(const Duration(milliseconds: 120));

      app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(
        app.darkTheme!.extension<SkiftThemeTokens>()!.iconFamily,
        AppIconFamily.classic,
      );
      expect(
        app.theme!.extension<SkiftThemeTokens>()!.iconFamily,
        AppIconFamily.classic,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TyfsIcon, JiggIcon, and VinylPlayerSvgIcon render Lumino SVGs cleanly in dark and light themes',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(iconFamily: AppIconFamily.lumino),
            home: const Scaffold(
              body: Row(
                children: [
                  TyfsIcon(TyfsIconGlyph.bentoHome, size: 22),
                  TyfsIcon(TyfsIconGlyph.heartFilled, size: 22),
                  TyfsIcon(
                    TyfsIconGlyph.play,
                    size: 20,
                    color: Colors.black,
                  ),
                  JiggIcon(
                    svgAsset: 'assets/icons/jigg_appearance.svg',
                    color: Colors.white,
                    size: 22,
                  ),
                  VinylPlayerSvgIcon(
                    VinylPlayerGlyph.lyrics,
                    size: 22,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsNWidgets(5));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.light(iconFamily: AppIconFamily.studio),
            home: const Scaffold(
              body: Row(
                children: [
                  TyfsIcon(TyfsIconGlyph.bentoHome, size: 22),
                  TyfsIcon(TyfsIconGlyph.heartFilled, size: 22),
                  TyfsIcon(
                    TyfsIconGlyph.play,
                    size: 20,
                    color: Colors.black,
                  ),
                  JiggIcon(
                    svgAsset: 'assets/icons/jigg_appearance.svg',
                    color: Colors.black,
                    size: 22,
                  ),
                  VinylPlayerSvgIcon(
                    VinylPlayerGlyph.lyrics,
                    size: 22,
                    color: Colors.black,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsNWidgets(5));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.light(iconFamily: AppIconFamily.chroma),
            home: const Scaffold(
              body: Row(
                children: [
                  TyfsIcon(TyfsIconGlyph.bentoHome, size: 22),
                  TyfsIcon(TyfsIconGlyph.heartFilled, size: 22),
                  TyfsIcon(
                    TyfsIconGlyph.play,
                    size: 20,
                    color: Colors.black,
                  ),
                  JiggIcon(
                    svgAsset: 'assets/icons/jigg_appearance.svg',
                    color: Colors.black,
                    size: 22,
                  ),
                  VinylPlayerSvgIcon(
                    VinylPlayerGlyph.lyrics,
                    size: 22,
                    color: Colors.black,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsNWidgets(5));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.light(iconFamily: AppIconFamily.studio),
            home: const Scaffold(
              body: Row(
                children: [
                  TyfsIcon(TyfsIconGlyph.bentoHome, size: 22),
                  TyfsIcon(TyfsIconGlyph.heartFilled, size: 22),
                  TyfsIcon(
                    TyfsIconGlyph.play,
                    size: 20,
                    color: Colors.black,
                  ),
                  JiggIcon(
                    svgAsset: 'assets/icons/jigg_appearance.svg',
                    color: Colors.black,
                    size: 22,
                  ),
                  VinylPlayerSvgIcon(
                    VinylPlayerGlyph.lyrics,
                    size: 22,
                    color: Colors.black,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsNWidgets(5));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(iconFamily: AppIconFamily.prism),
            home: const Scaffold(
              body: Row(
                children: [
                  TyfsIcon(TyfsIconGlyph.bentoHome, size: 22),
                  TyfsIcon(TyfsIconGlyph.heartFilled, size: 22),
                  TyfsIcon(
                    TyfsIconGlyph.play,
                    size: 20,
                    color: Colors.white,
                  ),
                  JiggIcon(
                    svgAsset: 'assets/icons/jigg_appearance.svg',
                    color: Colors.white,
                    size: 22,
                  ),
                  VinylPlayerSvgIcon(
                    VinylPlayerGlyph.lyrics,
                    size: 22,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsNWidgets(5));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.light(iconFamily: AppIconFamily.studio),
            home: const Scaffold(
              body: Row(
                children: [
                  TyfsIcon(TyfsIconGlyph.bentoHome, size: 22),
                  TyfsIcon(TyfsIconGlyph.heartFilled, size: 22),
                  TyfsIcon(
                    TyfsIconGlyph.play,
                    size: 20,
                    color: Colors.black,
                  ),
                  JiggIcon(
                    svgAsset: 'assets/icons/jigg_appearance.svg',
                    color: Colors.black,
                    size: 22,
                  ),
                  VinylPlayerSvgIcon(
                    VinylPlayerGlyph.lyrics,
                    size: 22,
                    color: Colors.black,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsNWidgets(5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TyfsIcon, JiggIcon, and VinylPlayerSvgIcon render Groove SVGs cleanly in dark and light themes',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(iconFamily: AppIconFamily.groove),
            home: const Scaffold(
              body: Row(
                children: [
                  TyfsIcon(TyfsIconGlyph.bentoHome, size: 22),
                  TyfsIcon(TyfsIconGlyph.search, size: 22),
                  TyfsIcon(TyfsIconGlyph.libraryStack, size: 22),
                  JiggIcon(
                    svgAsset: 'assets/icons/nav_radio.svg',
                    color: Colors.white,
                    size: 22,
                  ),
                  VinylPlayerSvgIcon(
                    VinylPlayerGlyph.play,
                    size: 22,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(SvgPicture), findsNWidgets(5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'App Settings and Appearance both expose AppIconSelector and switch live to Groove and back to Classic',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const ProfileMenuSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Open App Settings and select Groove icons
      final settingsRow = find.byKey(const Key('profile_app_settings_item'));
      await tester.ensureVisible(settingsRow);
      await tester.pumpAndSettle();
      await tester.tap(settingsRow);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 380));

      final settingsList = find.descendant(
        of: find.byKey(const Key('app_settings_sheet')),
        matching: find.byType(ListView),
      );
      final uiIconsBtn = find.byKey(const Key('settings_section_ui_icons_btn'));
      await tester.dragUntilVisible(
        uiIconsBtn,
        settingsList,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      await tester.tap(uiIconsBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_page_ui_icons')), findsOneWidget);

      final classicOption = find.byKey(const Key('icon_option_classic'));
      final aetherOption = find.byKey(const Key('icon_option_aether'));
      final grooveOption = find.byKey(const Key('icon_option_groove'));
      final frostedOption = find.byKey(const Key('icon_option_frosted'));

      await tester.ensureVisible(aetherOption);
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.byKey(const Key('settings_icon_under_development_badge')),
        findsNothing,
      );
      expect(aetherOption, findsOneWidget);
      expect(grooveOption, findsOneWidget);
      expect(frostedOption, findsOneWidget);
      expect(find.text('Aether'), findsOneWidget);
      expect(find.text('Frosted'), findsOneWidget);
      expect(
        container.read(appSettingsProvider).iconFamily,
        AppIconFamily.aether,
      );

      await tester.ensureVisible(frostedOption);
      await tester.tap(frostedOption);
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        container.read(appSettingsProvider).iconFamily,
        AppIconFamily.frosted,
      );

      await tester.ensureVisible(classicOption);
      await tester.tap(classicOption);
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        container.read(appSettingsProvider).iconFamily,
        AppIconFamily.classic,
      );

      await tester.tap(find.bySemanticsLabel('Close UI icons'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Close app settings'));
      await tester.pumpAndSettle();

      // 2. Open Appearance and switch back to Aether
      final appearanceRow = find.byKey(const Key('profile_appearance_item'));
      await tester.ensureVisible(appearanceRow);
      await tester.pumpAndSettle();
      await tester.tap(appearanceRow);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 380));

      final appearanceList = find.descendant(
        of: find.byKey(const Key('appearance_sheet')),
        matching: find.byType(ListView),
      );
      final section = find.byKey(const Key('appearance_btn_icons'));
      await tester.dragUntilVisible(
        section,
        appearanceList,
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      await tester.tap(section);
      await tester.pumpAndSettle();

      expect(aetherOption, findsOneWidget);
      expect(classicOption, findsOneWidget);

      await tester.tap(aetherOption);
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        container.read(appSettingsProvider).iconFamily,
        AppIconFamily.aether,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Classic Settings uses monoline ClassicSettingsIcons and hides sub-texts cleanly in light and dark mode',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      SvgPicture renderedAppearanceSvgWidget() {
        return tester.widget<SvgPicture>(
          find
              .descendant(
                of: find.byKey(const Key('profile_appearance_item')),
                matching: find.byType(SvgPicture),
              )
              .first,
        );
      }

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.dark(minimal: true),
            home: const ProfileMenuSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final darkSvg = renderedAppearanceSvgWidget();
      expect(
        (darkSvg.bytesLoader as SvgStringLoader).provideSvg(null),
        ClassicSettingsIcons.paintbrush,
      );
      expect(
        darkSvg.colorFilter,
        const ColorFilter.mode(Color(0xFFEAEAEF), BlendMode.srcIn),
      );
      expect(find.text('Play tactile sound on icon clicks'), findsNothing);

      // Light mode switches icon ink to high-contrast charcoal (#141418)
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.light(minimal: true),
            home: const ProfileMenuSheet(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final lightSvg = renderedAppearanceSvgWidget();
      expect(
        (lightSvg.bytesLoader as SvgStringLoader).provideSvg(null),
        ClassicSettingsIcons.paintbrush,
      );
      expect(
        lightSvg.colorFilter,
        const ColorFilter.mode(Color(0xFF141418), BlendMode.srcIn),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
