import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/local/local_library_controller.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/explore_screen.dart';
import 'package:skift_app/features/explore/widgets/apple_x_empty_collection.dart';
import 'package:skift_app/features/explore/widgets/collection_hero.dart';
import 'package:skift_app/features/shell/widgets/apple_x_dock.dart';

class _Folders extends LocalLibraryController {
  _Folders({required super.coverVault});

  int picks = 0;

  @override
  Future<void> pickAndAddFolder() async {
    picks++;
    state = state.copyWith(folderPaths: ['music'], isScanning: true);
  }

  void finishScan(List<MediaTrack> tracks) {
    state = state.copyWith(isScanning: false, tracks: tracks);
  }
}

void main() {
  testWidgets(
      'AppleX Library offers a next step and clears its dock tint on back',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'skift_app_ui_style_v1': 'apple_x',
    });
    late _Folders folders;
    Color? tint;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localLibraryProvider.overrideWith(
            (ref) => folders =
                _Folders(coverVault: ref.read(privateCoverVaultProvider)),
          ),
        ],
        child: MaterialApp(
          theme: SkiftTheme.light(uiStyle: AppUiStyle.appleX),
          home: Scaffold(
            body: AppleXShellHostScope(
              onLibraryTintChanged: (color) => tint = color,
              child: const ExploreScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.byKey(const Key('apple_x_library_recently_added')),
      findsNothing,
    );
    final colors = <Color>{};
    for (final entry in {
      'liked': 'Find Songs',
      'downloads': 'Find Music',
      'playlists': 'New Playlist',
      'radio': 'Open Radio',
      'ytmusic': 'Search YouTube Music',
      'soundcloud': 'Search SoundCloud',
      'device': 'Add Music Folder',
    }.entries) {
      await tester.tap(find.byKey(Key('apple_x_lib_row_${entry.key}')));
      await tester.pump();
      expect(find.byType(AppleXEmptyCollection), findsOneWidget);
      expect(find.text(entry.value), findsOneWidget);
      expect(find.byType(CollectionHero), findsNothing);
      expect(find.byType(AppleXFloatingOverlayDock), findsNothing);
      colors.add(tint!);
      if (entry.key == 'downloads') {
        expect(find.text('Transfer via Wi-Fi'), findsOneWidget);
      }
      if (entry.key == 'device') {
        await tester.tap(find.text('Add Music Folder'));
        await tester.pump();
        expect(folders.picks, 1);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        folders.finishScan([]);
        await tester.pump();
        expect(find.text('Rescan Folders'), findsOneWidget);
        folders.finishScan(const [
          MediaTrack(
            id: '1',
            title: 'First song',
            artist: 'Artist',
            provider: TrackProvider.local,
            localFilePath: 'music/first.mp3',
          ),
        ]);
        await tester.pump();
        expect(find.byType(AppleXTrackRow), findsOneWidget);
        await tester.tap(find.byTooltip('Add Music Folder'));
        await tester.pump();
        expect(folders.picks, 2);
      }
      await tester.tap(find.byKey(const Key('apple_x_library_section_back')));
      await tester.pump();
      expect(tint, isNull);
    }
    expect(colors.length, greaterThan(1));
    await tester.pumpWidget(const SizedBox());
  });
}
