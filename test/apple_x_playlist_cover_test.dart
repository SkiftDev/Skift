import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/config/app_config.dart';
import 'package:skift_app/core/local/local_playlists_controller.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_soundcloud_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/spotify/spotify_playlist_models.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/widgets/collection_hero.dart';
import 'package:skift_app/features/explore/widgets/playlist_detail_page.dart';
import 'package:skift_app/features/explore/widgets/spotify_playlists_section.dart';
import 'package:skift_app/features/player/widgets/glued_cover_blur_backdrop.dart';
import 'package:skift_app/features/shell/widgets/apple_x_dock.dart';

class _Audio extends SkiftAudioController {
  _Audio()
      : super(
          readConfig: () => const SkiftAppConfig(apiBaseUrl: ''),
          readFx: () => AudioFxState(),
          ytMusicClient: DirectYtMusicClient(),
          soundCloudClient: DirectSoundCloudClient(),
        );

  @override
  Future<void> playTrack(
    MediaTrack track, {
    List<MediaTrack>? queue,
    bool isManualPlay = true,
  }) async {
    state = PlaybackState(
      currentTrack: track,
      queue: queue ?? [track],
      queueIndex: queue?.indexOf(track) ?? 0,
      isPlaying: true,
    );
  }
}

void main() {
  final tracks = List.generate(
    12,
    (i) => MediaTrack(
      id: 'song-$i',
      title: 'Song $i',
      artist: 'Artist',
      provider: TrackProvider.local,
      localFilePath: 'song-$i.flac',
      localCoverPath: 'cover-$i.jpg',
    ),
  );

  test('Missing artwork uses stored artwork or the playlist fallback', () {
    final missing = tracks[1].copyWith(localCoverPath: '');
    expect(collectionCover(tracks, current: missing), same(tracks[1]));
    expect(
      collectionCover([tracks.first, missing], current: missing),
      same(tracks.first),
    );
    expect(collectionCover([missing], current: missing), isNull);
  });

  testWidgets('An empty AppleX playlist can save the current song',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'skift_app_ui_style_v1': 'apple_x',
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final audio = _Audio();
    final container = ProviderContainer(
      overrides: [audioControllerProvider.overrideWith((ref) => audio)],
    );
    addTearDown(container.dispose);
    final playlist = await container
        .read(localPlaylistsProvider.notifier)
        .createPlaylist('Drive');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
          home: PlaylistDetailPage(
            playlistId: playlist.id,
            title: playlist.name,
            subtitle: '',
            tracks: const [],
            isCustom: true,
            svgAsset: 'assets/icons/lib_playlists.svg',
            accent: Colors.blue,
          ),
        ),
      ),
    );
    expect(find.text('Find Songs'), findsOneWidget);
    await audio.playTrack(tracks.first);
    await tester.pump();
    await tester.tap(find.text('Add Current Song'));
    await tester.pump();
    expect(
      container.read(localPlaylistsProvider).single.tracks,
      [tracks.first],
    );
    expect(find.byType(AppleXTrackRow), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final imported in [false, true]) {
    testWidgets(
        'Open ${imported ? "imported" : "local"} playlist follows playback without resetting scroll',
        (tester) async {
      SharedPreferences.setMockInitialValues(
        {'skift_app_ui_style_v1': 'apple_x'},
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final audio = _Audio();
      CoverColorExtractor.debugSeedCache(
        tracks[0],
        CoverAtmosphere.fromSeedColor(Colors.blue),
      );
      CoverColorExtractor.debugSeedCache(
        tracks[1],
        CoverAtmosphere.fromSeedColor(Colors.red),
      );
      final page = imported
          ? SpotifyPlaylistDetailPage(
              playlist: SpotifySyncedPlaylist(
                id: 'import',
                name: 'Mix',
                tracks: tracks,
              ),
            )
          : PlaylistDetailPage(
              playlistId: 'local',
              title: 'Mix',
              subtitle: 'Artist',
              tracks: tracks,
              isCustom: true,
              svgAsset: 'assets/icons/lib_playlists.svg',
              accent: Colors.blue,
            );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [audioControllerProvider.overrideWith((ref) => audio)],
          child: MaterialApp(
            theme: SkiftTheme.dark(uiStyle: AppUiStyle.appleX),
            home: page,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      void checkCover(String path) {
        expect(
          tester
              .widget<CollectionFrame>(find.byType(CollectionFrame))
              .coverTrack
              ?.effectiveArtwork,
          path,
        );
        expect(
          tester
              .widget<GluedCoverBlurBackdrop>(
                find.byType(GluedCoverBlurBackdrop),
              )
              .track
              ?.effectiveArtwork,
          path,
        );
      }

      checkCover('cover-0.jpg');
      Color glassFill(Type bar) {
        final glass = find.descendant(
          of: find.byType(bar),
          matching: find.byType(AppleXGlassCapsule),
        );
        final filter = tester.widget<BackdropFilter>(
          find
              .descendant(of: glass, matching: find.byType(BackdropFilter))
              .first,
        );
        return (filter.child! as ColoredBox).color;
      }

      final blue = glassFill(AppleXBottomNavBar);
      expect(blue.b, greaterThan(blue.r));
      final list = find.byType(CustomScrollView).first;
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      position.jumpTo(130);
      await tester.pump();
      await tester.tap(find.byType(AppleXTrackRow).at(1));
      await tester.pump();
      checkCover('cover-1.jpg');
      await tester.pump();
      final red = glassFill(AppleXBottomNavBar);
      expect(red.r, greaterThan(red.b));
      expect(red.a, lessThan(1));
      final mini = glassFill(AppleXMiniPlayer);
      expect(mini.r, greaterThan(mini.b));
      expect(position.pixels, 130);
      expect(
        tester
            .widget<AppleXMiniPlayer>(find.byType(AppleXMiniPlayer))
            .localCoverPath,
        'cover-1.jpg',
      );

      await audio.playTrack(tracks[1].copyWith(localCoverPath: 'updated.jpg'));
      await tester.pump();
      checkCover('updated.jpg');
      expect(
        tester
            .widget<AppleXMiniPlayer>(find.byType(AppleXMiniPlayer))
            .localCoverPath,
        'updated.jpg',
      );

      await audio.playTrack(tracks[4]);
      await tester.pump();
      checkCover('cover-4.jpg');
      await audio.playTrack(
        const MediaTrack(
          id: 'other',
          title: 'Outside',
          artist: 'Other',
          provider: TrackProvider.local,
          localCoverPath: 'outside.jpg',
        ),
      );
      await tester.pump();
      checkCover('cover-0.jpg');
      expect(
        tester
            .state<ScrollableState>(
              find
                  .descendant(of: list, matching: find.byType(Scrollable))
                  .first,
            )
            .position,
        same(position),
      );
      expect(position.pixels, 130);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
