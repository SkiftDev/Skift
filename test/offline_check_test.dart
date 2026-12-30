import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:skift_app/core/local/local_playlists_controller.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/offline_check.dart';
import 'package:skift_app/features/explore/widgets/offline_check_page.dart';
import 'package:skift_app/features/search/song_catalog.dart';
import 'package:skift_app/features/search/song_search.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaTrack _track(
  String id, {
  String title = 'Blue Hour',
  String artist = 'Nima',
  String path = '',
  int duration = 203,
  String? video,
}) =>
    MediaTrack(
      id: id,
      title: title,
      artist: artist,
      durationSec: duration,
      videoId: video,
      provider: path.isEmpty ? TrackProvider.ytmusic : TrackProvider.local,
      localFilePath: path,
    );

SongIndex _index(List<MediaTrack> files) => SongIndex([
      for (final file in files) SongHit(file, SongSource.device),
    ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('file checks reject absent and empty files', () async {
    final dir = await Directory.systemTemp.createTemp('offline_check');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test');
    expect(await canOpenOfflineFile(file.path), isFalse);
    await file.create();
    expect(await canOpenOfflineFile(file.path), isFalse);
    await file.writeAsBytes([1, 2, 3]);
    expect(await canOpenOfflineFile(file.path), isTrue);
  });

  test('Android document permission failures count as unavailable', () async {
    const channel = MethodChannel('com.skift.app/local_folder');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'downloadExists');
      if (call.arguments['uri'] == 'content://yes') return true;
      throw PlatformException(code: 'DOCUMENT_ERROR');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(await canOpenOfflineFile('content://yes'), isTrue);
    expect(await canOpenOfflineFile('content://denied'), isFalse);
  });

  test('checks each path once and respects download IDs, video IDs and repeats',
      () async {
    final download = _track('id', path: '/download', video: 'v');
    final seen = <String>[];
    final entries = await checkOfflinePlaylist(
      [_track('id'), _track('different', video: 'v'), _track('id')],
      SongIndex([SongHit(download, SongSource.downloads)]),
      probe: (path) async {
        seen.add(path);
        return true;
      },
    );
    expect(seen, ['/download']);
    expect(entries.map((e) => e.direct), [download, download, download]);
  });

  test(
      'suggestions never auto-select, reject timing conflicts, and deduplicate by path',
      () async {
    final match = _track('new', path: '/new', duration: 206);
    final entries = await checkOfflinePlaylist(
      [_track('old', path: '/old'), _track('untimed', duration: 0)],
      _index([
        match,
        match,
        _track('wrong', path: '/wrong', duration: 207),
        _track('stale', path: '/gone'),
        _track('other', path: '/other', artist: 'Other'),
      ]),
      probe: (p) async => p != '/gone' && p != '/old',
    );
    expect(entries.first.direct, isNull);
    expect(entries.first.options, [match]);
    expect(entries.first.strong, isTrue);
    expect(entries.last.options, hasLength(2));
    expect(entries.last.strong, isFalse);
  });

  test('filename-only suggestions require individual review', () async {
    final local = _track('new', path: '/new/01.flac');
    final entries = await checkOfflinePlaylist(
      [
        _track(
          'old',
          path: '/old/01.flac',
          artist: 'Unknown Artist',
          title: '01',
        ),
      ],
      _index([local]),
      probe: (p) async => p == local.localFilePath,
    );
    expect(entries.single.options, [local]);
    expect(entries.single.strong, isFalse);
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    Future<bool> Function(String) probe,
  ) async {
    final container = ProviderContainer(
      overrides: [
        songIndexProvider.overrideWithValue(
          _index(
            [
              _track('a', path: '/a'),
              _track('b', title: 'Sunrise', path: '/b'),
              _track('c', title: 'Nightfall', path: '/c'),
            ],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<LocalPlaylist>(
                MaterialPageRoute(
                  builder: (_) => OfflineCheckPage(
                    title: 'Trip',
                    probe: probe,
                    tracks: [
                      _track('a1'),
                      _track('file', path: '/original'),
                      _track('b1', title: 'Sunrise'),
                      _track('lost', title: 'Lost'),
                    ],
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets(
      'bulk review, undo and manual repair save a separate ordered copy',
      (tester) async {
    final container = await open(tester, (_) async => true);
    final controller = container.read(localPlaylistsProvider.notifier);
    await controller.createPlaylist('Original');
    expect(find.text('1 of 4 ready'), findsOneWidget);
    await tester.tap(find.text('Accept 2 close matches'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ready  3'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo selection').first);
    await tester.pumpAndSettle();
    expect(find.text('2 of 4 ready'), findsOneWidget);
    await tester.tap(find.text('Missing  1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lost'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Nightfall');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nightfall').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save offline copy (3)'));
    await tester.pumpAndSettle();
    await controller.reloadFromStorage();
    final saved = container.read(localPlaylistsProvider);
    expect(
      saved.map((p) => p.name),
      containsAll(['Original', 'Trip · Offline']),
    );
    expect(
      saved
          .singleWhere((p) => p.name == 'Trip · Offline')
          .tracks
          .map((t) => t.localFilePath),
      ['/original', '/b', '/c'],
    );
  });

  testWidgets('undo restores an existing file after a manual replacement', (
    tester,
  ) async {
    final container = await open(tester, (_) async => true);
    await tester.tap(find.text('Ready  1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blue Hour'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Nightfall');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nightfall').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo selection'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save offline copy (1)'));
    await tester.pumpAndSettle();
    final saved = container.read(localPlaylistsProvider).single;
    expect(saved.tracks.single.localFilePath, '/original');
  });

  testWidgets('file removed after scan blocks saving', (tester) async {
    var accessible = true;
    final container = await open(tester, (_) async => accessible);
    accessible = false;
    await tester.tap(find.text('Save offline copy (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('became unavailable'), findsOneWidget);
    expect(container.read(localPlaylistsProvider), isEmpty);
  });
}
