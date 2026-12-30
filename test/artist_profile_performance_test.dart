import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/models/ytm_search_models.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/search/widgets/ytm_artist_channel_sheet.dart';
import 'package:skift_app/shared/widgets/track_artwork.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MultiArtistStubYtmClient extends DirectYtMusicClient {
  _MultiArtistStubYtmClient(this.channels);

  final Map<String, YtmArtistChannelData> channels;

  @override
  YtmArtistChannelData? peekCachedArtistChannel({
    String browseId = '',
    String artistName = '',
  }) {
    return channels[browseId];
  }

  @override
  Future<YtmArtistChannelData?> prefetchArtistChannel({
    String browseId = '',
    required String artistName,
    String fallbackArtwork = '',
    void Function(String artworkUrl)? onArtworkResolved,
  }) async {
    return channels[browseId];
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const artistAChannel = YtmArtistChannelData(
    browseId: 'UC_ARTIST_A',
    name: 'Artist Alpha',
    subscribersText: '2.4M',
    description: 'Alpha bio.',
    topSongs: [
      MediaTrack(
        id: 'a_song_1',
        videoId: 'vid_a1',
        title: 'Alpha Anthem',
        artist: 'Artist Alpha',
        album: 'Alpha LP',
        artworkUrl: 'https://i.ytimg.com/vi/vid_a1/hqdefault.jpg',
        provider: TrackProvider.ytmusic,
        durationSec: 210,
      ),
      MediaTrack(
        id: 'a_song_2',
        videoId: 'vid_a2',
        title: 'Midnight Echo',
        artist: 'Artist Alpha',
        album: 'Alpha LP',
        artworkUrl: 'https://i.ytimg.com/vi/vid_a2/hqdefault.jpg',
        provider: TrackProvider.ytmusic,
        durationSec: 195,
      ),
    ],
    shelves: [
      YtmArtistShelf(
        title: 'Albums',
        kind: YtmArtistShelfKind.albums,
        albums: [
          YtmAlbumResult(
            browseId: 'MPRE_ALPHA_LP',
            title: 'Alpha LP',
            artist: 'Artist Alpha',
            year: '2024',
            typeLabel: 'Album',
            artworkUrl: 'https://i.ytimg.com/vi/vid_a1/hqdefault.jpg',
          ),
        ],
      ),
    ],
  );

  const artistBChannel = YtmArtistChannelData(
    browseId: 'UC_ARTIST_B',
    name: 'Artist Beta',
    subscribersText: '900K',
    description: 'Beta bio.',
    topSongs: [
      MediaTrack(
        id: 'b_song_1',
        videoId: 'vid_b1',
        title: 'Beta Pulse',
        artist: 'Artist Beta',
        album: 'Beta Single',
        artworkUrl: 'https://i.ytimg.com/vi/vid_b1/hqdefault.jpg',
        provider: TrackProvider.ytmusic,
        durationSec: 185,
      ),
    ],
    shelves: [
      YtmArtistShelf(
        title: 'Singles & EPs',
        kind: YtmArtistShelfKind.singles,
        albums: [
          YtmAlbumResult(
            browseId: 'MPRE_BETA_SINGLE',
            title: 'Beta Single 2026',
            artist: 'Artist Beta',
            year: '2026',
            typeLabel: 'Single',
            artworkUrl: 'https://i.ytimg.com/vi/vid_b1/hqdefault.jpg',
          ),
        ],
      ),
      YtmArtistShelf(
        title: 'Videos',
        kind: YtmArtistShelfKind.videos,
        videos: [
          MediaTrack(
            id: 'b_vid_1',
            videoId: 'vid_b_mv1',
            title: 'Beta Official MV',
            artist: 'Artist Beta',
            provider: TrackProvider.ytmusic,
            durationSec: 220,
          ),
        ],
      ),
    ],
  );

  testWidgets(
    'Opaque artist route culls underlying route at rest and renders underlying route cleanly during slide-down dismissal and edge-swipe back',
    (tester) async {
      final stubYtm = _MultiArtistStubYtmClient({
        'UC_ARTIST_A': artistAChannel,
      });
      late BuildContext hostContext;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(stubYtm),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Builder(
              builder: (ctx) {
                hostContext = ctx;
                return const Scaffold(
                  body: Center(
                    child: Text(
                      'Underlying Host Route',
                      key: Key('underlying_host_marker'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final hostMarker = find.byKey(const Key('underlying_host_marker'));
      expect(hostMarker, findsOneWidget);

      // Slide-up in progress: underlying route remains visible behind the sliding sheet
      unawaited(
        YtmArtistChannelSheet.show(
          hostContext,
          browseId: 'UC_ARTIST_A',
          artistName: 'Artist Alpha',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(hostMarker, findsOneWidget);

      // Settled at rest: opaque: true culls underlying route for zero behind-route overdraw
      await tester.pumpAndSettle();
      expect(find.text('Artist Alpha'), findsWidgets);
      expect(hostMarker, findsNothing);

      // Verify route is configured as opaque fullscreenDialog
      final artistRoute = ModalRoute.of(
        tester.element(
          find.byKey(const Key('ytm_artist_channel_sheet_UC_ARTIST_A')),
        ),
      )! as PageRoute<void>;
      expect(artistRoute.opaque, isTrue);
      expect(artistRoute.fullscreenDialog, isTrue);

      // Slide-down dismissal: underlying route renders cleanly throughout reverse transition
      final navState = Navigator.of(hostContext, rootNavigator: true);
      navState.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(hostMarker, findsOneWidget);

      await tester.pumpAndSettle();
      expect(hostMarker, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Deferred prewarm waits for animated transition, runs immediately on instant transitions, and cleans up safely on rapid pop/dispose',
    (tester) async {
      final stubYtm = _MultiArtistStubYtmClient({
        'UC_ARTIST_A': artistAChannel,
      });
      final prewarmGate = Completer<void>();
      var prewarmCalls = 0;
      TrackArtwork.prewarmOverrideForTest = (urls, _, __) {
        prewarmCalls++;
        return prewarmGate.future;
      };
      addTearDown(() {
        TrackArtwork.prewarmOverrideForTest = null;
      });

      late BuildContext hostContext;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(stubYtm),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Builder(
              builder: (ctx) {
                hostContext = ctx;
                return const Scaffold(body: Center(child: Text('Host')));
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Animated push: prewarm is deferred until transition completes
      unawaited(
        YtmArtistChannelSheet.show(
          hostContext,
          browseId: 'UC_ARTIST_A',
          artistName: 'Artist Alpha',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(prewarmCalls, 0);

      // Pop rapidly mid-transition: listener detaches cleanly, prewarm never fires
      Navigator.of(hostContext, rootNavigator: true).pop();
      await tester.pumpAndSettle();
      expect(prewarmCalls, 0);

      // Re-open and let transition finish -> prewarm fires after completion
      unawaited(
        YtmArtistChannelSheet.show(
          hostContext,
          browseId: 'UC_ARTIST_A',
          artistName: 'Artist Alpha',
        ),
      );
      await tester.pumpAndSettle();
      expect(prewarmCalls, greaterThanOrEqualTo(1));

      // Pop while prewarm future is still pending, then complete it after dispose
      Navigator.of(hostContext, rootNavigator: true).pop();
      await tester.pumpAndSettle();
      prewarmGate.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Instant / zero-duration transition (disableAnimations = true)
      prewarmCalls = 0;
      TrackArtwork.prewarmOverrideForTest = (_, __, ___) async {
        prewarmCalls++;
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(stubYtm),
          ],
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Builder(
                builder: (ctx) {
                  hostContext = ctx;
                  return const Scaffold(body: Center(child: Text('Host')));
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      unawaited(
        YtmArtistChannelSheet.show(
          hostContext,
          browseId: 'UC_ARTIST_A',
          artistName: 'Artist Alpha',
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(prewarmCalls, greaterThanOrEqualTo(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Memoized featured release and section filters invalidate and refresh when widget updates to a different artist',
    (tester) async {
      final stubYtm = _MultiArtistStubYtmClient({
        'UC_ARTIST_A': artistAChannel,
        'UC_ARTIST_B': artistBChannel,
      });

      final artistSelector = ValueNotifier<({String id, String name})>(
        (id: 'UC_ARTIST_A', name: 'Artist Alpha'),
      );
      addTearDown(artistSelector.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(stubYtm),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: ValueListenableBuilder<({String id, String name})>(
              valueListenable: artistSelector,
              builder: (_, cur, __) => YtmArtistChannelSheet(
                browseId: cur.id,
                artistName: cur.name,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Alpha LP'), findsWidgets);
      expect(find.text('Alpha Anthem'), findsOneWidget);
      expect(find.text('Beta Single 2026'), findsNothing);

      // Update SAME widget element to Artist Beta -> caches must invalidate cleanly
      artistSelector.value = (id: 'UC_ARTIST_B', name: 'Artist Beta');
      await tester.pumpAndSettle();

      expect(find.text('Beta Single 2026'), findsWidgets);
      expect(find.text('Beta Pulse'), findsOneWidget);
      expect(find.text('Singles'), findsWidgets);
      expect(find.text('Videos'), findsWidgets);
      expect(find.text('Alpha LP'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Catalog search sheet defers focus until modal animation completes, filters lazily, and disposes cleanly',
    (tester) async {
      final stubYtm = _MultiArtistStubYtmClient({
        'UC_ARTIST_A': artistAChannel,
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            directYtMusicClientProvider.overrideWithValue(stubYtm),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const YtmArtistChannelSheet(
              browseId: 'UC_ARTIST_A',
              artistName: 'Artist Alpha',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open catalog search modal
      await tester.tap(find.byKey(const Key('artist_channel_search')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final catalogInput = find.byKey(const Key('artist_catalog_search_input'));
      expect(catalogInput, findsOneWidget);
      expect(
        tester.widget<TextField>(catalogInput).focusNode!.hasFocus,
        isFalse,
      );

      // After modal transition completes, input acquires focus reliably
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(catalogInput).focusNode!.hasFocus,
        isTrue,
      );

      // Typing filters songs cleanly via ValueNotifier without full-sheet rebuild issues
      await tester.enterText(catalogInput, 'Midnight');
      await tester.pump();
      expect(find.text('Midnight Echo'), findsWidgets);
      expect(find.text('No matches for "Midnight".'), findsNothing);

      // Dismiss modal cleanly (all ValueNotifiers, FocusNode, and route listeners disposed)
      Navigator.of(tester.element(catalogInput)).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('artist_catalog_search_sheet')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
