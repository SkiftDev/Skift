import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/spotify/spotify_playlist_models.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/widgets/collection_hero.dart';
import 'package:skift_app/features/explore/widgets/collection_motion.dart';
import 'package:skift_app/features/explore/widgets/library_icon.dart';
import 'package:skift_app/features/explore/widgets/playlist_detail_page.dart';
import 'package:skift_app/features/explore/widgets/spotify_playlists_section.dart';
import 'package:skift_app/features/player/widgets/glued_cover_blur_backdrop.dart';

const _copy =
    'Saved on this device, ready to play offline. Featuring Midnight Echo, '
    'Solar Drift, Tangerine, Luna, Indigo Evening, Pacific Blue and The Comets.';

void main() {
  testWidgets(
      'Local and imported playlist routes share controls and keep their track lists',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    const track = MediaTrack(
      id: 'test',
      title: 'Solar Drift',
      artist: 'Vega',
      provider: TrackProvider.local,
      localFilePath: 'song.flac',
      durationSec: 190,
    );
    const local = PlaylistDetailPage(
      playlistId: 'mine',
      title: 'Evening',
      subtitle: '1 track',
      tracks: [track],
      isCustom: true,
      svgAsset: 'assets/icons/lib_playlists.svg',
      accent: Colors.purple,
    );
    const imported = SpotifyPlaylistDetailPage(
      playlist: SpotifySyncedPlaylist(
        id: 'synced',
        name: 'After hours',
        description: _copy,
        ownerName: 'Skift Sessions',
        tracks: [track],
      ),
    );
    for (final page in [local, imported]) {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: SkiftTheme.light(),
            home: page,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(CollectionHero), findsOneWidget);
      expect(find.byType(GluedCoverBlurBackdrop), findsOneWidget);
      expect(find.text('Play'), findsOneWidget);
      expect(find.text('Shuffle'), findsOneWidget);
      expect(find.text('Solar Drift'), findsOneWidget);
      if (page == imported) {
        expect(find.text('Skift Sessions'), findsOneWidget);
        await tester.tap(find.text('MORE'));
        await tester.pump();
        expect(find.text(_copy), findsOneWidget);
      } else {
        expect(find.text('Featuring Vega.'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Cover animates independently and descriptions expand in place',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    var plays = 0;
    var shuffles = 0;
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Widget page({bool reduced = false, bool system = false}) => MaterialApp(
          theme: SkiftTheme.dark(),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(390, 844),
              disableAnimations: system,
            ),
            child: Scaffold(
              body: CollectionFrame(
                actions: [
                  CollectionAction(
                    label: 'Transfer',
                    icon: Icons.wifi,
                    onPressed: () {},
                  ),
                ],
                child: CustomScrollView(
                  controller: scroll,
                  slivers: [
                    SliverToBoxAdapter(
                      child: CollectionHero(
                        title: 'Downloads',
                        subtitle: 'Skift Library',
                        metadata: '21 SONGS · 1 HR 18 MIN',
                        glyph: LibraryGlyph.downloads,
                        tracks: const [],
                        reduceMotion: reduced,
                        description: _copy,
                        playKey: const Key('play'),
                        shuffleKey: const Key('shuffle'),
                        onPlay: () => plays++,
                        onShuffle: () => shuffles++,
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 1000)),
                  ],
                ),
              ),
            ),
          ),
        );
    await tester.pumpWidget(page());
    final play = find.byKey(const Key('play'));
    final start = tester.getRect(play);
    final art = tester.element(find.byType(GluedCoverBlurBackdrop));
    final painter = tester
        .widget<CustomPaint>(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is CollectionLightsPainter,
          ),
        )
        .painter! as CollectionLightsPainter;
    final tail = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is CatTailPainter,
    );
    CatTailPainter tailPainter() =>
        tester.widget<CustomPaint>(tail).painter! as CatTailPainter;
    expect(tailPainter().clock, same(painter.clock));
    await tester.pump(const Duration(seconds: 11));
    expect(painter.clock.value, closeTo(11 / 21.25, .001));
    expect(tester.element(find.byType(GluedCoverBlurBackdrop)), same(art));
    expect(tester.getRect(play), start);
    await tester.tap(play);
    await tester.tap(find.byKey(const Key('shuffle')));
    expect([plays, shuffles], [1, 1]);
    await tester.tap(find.text('MORE'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(_copy), findsOneWidget);
    expect(tester.getRect(play), start);
    await tester.tap(find.text('LESS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('MORE'), findsOneWidget);
    scroll.jumpTo(650);
    await tester.pump();
    final paused = painter.clock.value;
    await tester.pump(const Duration(seconds: 1));
    expect(painter.clock.value, paused);
    scroll.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(painter.clock.value, greaterThan(paused));
    for (final system in [true, false]) {
      await tester.pumpWidget(page(reduced: !system, system: system));
      await tester.pumpAndSettle();
      expect(find.byType(CollectionMotion), findsNothing);
      expect(tailPainter().clock, isNull);
      expect(find.byType(GluedCoverBlurBackdrop), findsOneWidget);
    }
  });
}
