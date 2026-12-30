import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/taste/user_taste_profiler.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/explore_screen.dart';
import 'package:skift_app/shared/widgets/source_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubListeningTasteNotifier extends ListeningTasteNotifier {
  _StubListeningTasteNotifier(super.ref, ListeningTasteState initial) {
    state = initial;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Library Liked Songs displays provider icons instead of YTM/SC text labels',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const ytmTrack = MediaTrack(
        id: 'ytm:abc12345678',
        title: 'Midnight Drive',
        artist: 'Synth Artist',
        provider: TrackProvider.ytmusic,
        videoId: 'abc12345678',
        durationSec: 205,
      );
      const scTrack = MediaTrack(
        id: 'sc:987654321',
        title: 'Cloud Nine Edit',
        artist: 'Bedroom Producer',
        provider: TrackProvider.soundcloud,
        scId: 987654321,
        durationSec: 170,
      );

      final initialTaste = ListeningTasteState(
        likedTracks: [
          ListeningHistoryEntry.fromTrack(ytmTrack),
          ListeningHistoryEntry.fromTrack(scTrack),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryTabProvider.overrideWith((_) => LibraryTab.liked),
            favoriteTrackIdsProvider.overrideWith(
              (_) => {ytmTrack.id, scTrack.id},
            ),
            listeningTasteProvider.overrideWith(
              (ref) => _StubListeningTasteNotifier(ref, initialTaste),
            ),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: const Scaffold(body: ExploreScreen()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Drill from Classic Library Hub into Liked Songs standalone section
      await tester.tap(find.byKey(const Key('library_tab_liked')));
      await tester.pumpAndSettle();

      expect(find.text('Midnight Drive'), findsOneWidget);
      expect(find.text('Cloud Nine Edit'), findsOneWidget);
      expect(find.text('YTM'), findsNothing);
      expect(find.text('SC'), findsNothing);
      expect(
        find.byKey(const Key('source_badge_icon_ytmusic')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('source_badge_icon_soundcloud')),
        findsOneWidget,
      );

      // Opening track options from Liked Songs also renders the provider icon.
      await tester.tap(find.byKey(const Key('library_track_more_ytm:abc12345678')));
      await tester.pumpAndSettle();

      expect(find.text('YTM'), findsNothing);
      expect(
        find.byKey(const Key('source_badge_icon_ytmusic')),
        findsNWidgets(2),
      );
    },
  );

  testWidgets(
    'SourceBadge always renders YouTube Music icon instead of YTM text even when useIcon is false',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SkiftTheme.dark(),
          home: const Scaffold(
            body: Row(
              children: [
                SourceBadge(provider: TrackProvider.ytmusic),
                SourceBadge(provider: TrackProvider.soundcloud),
              ],
            ),
          ),
        ),
      );

      expect(find.text('YTM'), findsNothing);
      expect(
        find.byKey(const Key('source_badge_icon_ytmusic')),
        findsOneWidget,
      );
      expect(find.text('SC'), findsOneWidget);
    },
  );

  test(
    'ListeningHistoryEntry preserves scId/localFilePath and infers legacy IDs',
    () {
      const scTrack = MediaTrack(
        id: 'sc:987654321',
        title: 'Cloud Nine Edit',
        artist: 'Bedroom Producer',
        album: 'Late Tape',
        provider: TrackProvider.soundcloud,
        scId: 987654321,
        durationSec: 170,
      );
      const localTrack = MediaTrack(
        id: 'local:song1',
        title: 'Offline FLAC',
        artist: 'Local Artist',
        provider: TrackProvider.local,
        localFilePath: '/storage/emulated/0/Music/test.flac',
        durationSec: 215,
        isLosslessAvailable: true,
      );

      final scRoundTrip =
          ListeningHistoryEntry.fromJson(ListeningHistoryEntry.fromTrack(scTrack).toJson())
              .toMediaTrack();
      expect(scRoundTrip.scId, 987654321);
      expect(scRoundTrip.album, 'Late Tape');

      final localRoundTrip =
          ListeningHistoryEntry.fromJson(ListeningHistoryEntry.fromTrack(localTrack).toJson())
              .toMediaTrack();
      expect(localRoundTrip.localFilePath, '/storage/emulated/0/Music/test.flac');
      expect(localRoundTrip.isLocal, isTrue);
      expect(localRoundTrip.isLosslessAvailable, isTrue);

      // Legacy persisted JSON without explicit scId/videoId still recovers them.
      final legacySc = ListeningHistoryEntry.fromJson({
        'trackId': 'sc:555123',
        'title': 'Old SC Like',
        'artist': 'Artist',
        'provider': 'soundcloud',
      }).toMediaTrack();
      expect(legacySc.scId, 555123);

      final legacyYt = ListeningHistoryEntry.fromJson({
        'trackId': 'yt_dQw4w9WgXcQ',
        'title': 'Old YT Like',
        'artist': 'Artist',
        'provider': 'ytmusic',
      }).toMediaTrack();
      expect(legacyYt.videoId, 'dQw4w9WgXcQ');
    },
  );
}
