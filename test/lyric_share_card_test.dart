import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/models/lyrics_document.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/share/music_share_service.dart';
import 'package:skift_app/core/theme/cover_color_extractor.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/player/widgets/lyric_share_card_sheet.dart';
import 'package:skift_app/features/player/widgets/lyrics_stage.dart';
import 'package:skift_app/features/player/widgets/mixify_lyrics_stage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const sampleTrack = MediaTrack(
    id: 'track_share_1',
    title: 'Safe and Sound',
    artist: 'Capital Cities',
    provider: TrackProvider.local,
  );

  final sampleDoc = LyricsDocument(
    found: true,
    source: 'lrclib',
    matchedTrack: 'Safe and Sound',
    matchedArtist: 'Capital Cities',
    plainLyrics: [
      'I could lift you up',
      'I could show you what you wanna see',
      'And take you where you wanna be',
      'You could be my luck',
      'Even if the sky is falling down',
    ].join('\n'),
    syncedLines: const [
      LyricLine(
        timestamp: Duration(seconds: 5),
        text: 'I could lift you up',
      ),
      LyricLine(
        timestamp: Duration(seconds: 10),
        text: 'I could show you what you wanna see',
      ),
      LyricLine(
        timestamp: Duration(seconds: 15),
        text: 'And take you where you wanna be',
      ),
      LyricLine(
        timestamp: Duration(seconds: 20),
        text: 'You could be my luck',
      ),
      LyricLine(
        timestamp: Duration(seconds: 25),
        text: 'Even if the sky is falling down',
      ),
    ],
  );

  tearDown(() {
    MusicShareService.saveImageOverrideForTest = null;
    MusicShareService.shareImageOverrideForTest = null;
  });

  testWidgets(
      'gallery channel distinguishes picker saves, cancellation and failure',
      (tester) async {
    const channel = MethodChannel('com.skift.app/share');
    final messenger = tester.binding.defaultBinaryMessenger;
    Object response = 'file';
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'saveImageToGallery');
      expect(call.arguments['album'], 'Skift');
      if (response is PlatformException) throw response;
      return response;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<ImageSaveResult> save() => MusicShareService.saveImageToGallery(
          bytes: Uint8List.fromList([137, 80, 78, 71]),
          fileName: 'lyrics.png',
        );
    expect(await save(), ImageSaveResult.file);
    response = 'cancelled';
    expect(await save(), ImageSaveResult.cancelled);
    response = true;
    expect(await save(), ImageSaveResult.gallery);
    response = PlatformException(code: 'SAVE_IMAGE_ERROR');
    expect(await save(), ImageSaveResult.failed);
  });

  group('LyricSelectionHelper', () {
    test(
        'allows up to 4 consecutive valid lines and shrinks/re-anchors cleanly',
        () {
      const valid = [0, 1, 3, 4, 5]; // index 2 is blank/instrumental

      // Anchor on 1 -> expand to 3 -> 4 -> 5 (4 consecutive valid lines)
      var sel = LyricSelectionHelper.toggleIndex(
        current: const [],
        tappedIndex: 1,
        validIndices: valid,
      );
      expect(sel, [1]);

      sel = LyricSelectionHelper.toggleIndex(
        current: sel,
        tappedIndex: 3,
        validIndices: valid,
      );
      expect(sel, [1, 3]);

      sel = LyricSelectionHelper.toggleIndex(
        current: sel,
        tappedIndex: 4,
        validIndices: valid,
      );
      expect(sel, [1, 3, 4]);

      sel = LyricSelectionHelper.toggleIndex(
        current: sel,
        tappedIndex: 5,
        validIndices: valid,
      );
      expect(sel, [1, 3, 4, 5]);

      // Tapping a 5th adjacent line (0) re-anchors cleanly rather than exceeding 4
      final reanchored = LyricSelectionHelper.toggleIndex(
        current: sel,
        tappedIndex: 0,
        validIndices: valid,
      );
      expect(reanchored, [0]);

      // Shrinking from start or end of range
      final shrunkEnd = LyricSelectionHelper.toggleIndex(
        current: sel,
        tappedIndex: 5,
        validIndices: valid,
      );
      expect(shrunkEnd, [1, 3, 4]);

      final shrunkStart = LyricSelectionHelper.toggleIndex(
        current: shrunkEnd,
        tappedIndex: 1,
        validIndices: valid,
      );
      expect(shrunkStart, [3, 4]);

      // Deselecting single line empties selection
      final cleared = LyricSelectionHelper.toggleIndex(
        current: const [3],
        tappedIndex: 3,
        validIndices: valid,
      );
      expect(cleared, isEmpty);
    });
  });

  group('Universal Lyrics selection & LyricShareCardSheet', () {
    testWidgets('long seeks land on the verse and selection pauses following',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final position = ValueNotifier(Duration.zero);
      addTearDown(position.dispose);
      final lines = List.generate(
        120,
        (i) => LyricLine(
          timestamp: Duration(seconds: i),
          text: i.isEven
              ? 'Verse $i'
              : 'A longer line that wraps onto another row $i',
        ),
      );
      final doc = LyricsDocument(
        found: true,
        source: 'test',
        plainLyrics: '',
        syncedLines: lines,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeTrackLyricsProvider(sampleTrack)
                .overrideWith((ref) async => doc),
          ],
          child: MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: LyricsStage(
                track: sampleTrack,
                position: Duration.zero,
                positionListenable: position,
                onSeek: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      position.value = const Duration(seconds: 90);
      await tester.pumpAndSettle();
      expect(find.text('Verse 90').hitTestable(), findsOneWidget);
      await tester.longPress(find.text('Verse 90'));
      await tester.pumpAndSettle();
      final list = tester.widget<ListView>(find.byType(ListView));
      final offset = list.controller!.offset;
      position.value = const Duration(seconds: 10);
      await tester.pumpAndSettle();
      expect(list.controller!.offset, offset);
      await tester.tap(find.byKey(const Key('lyrics_share_card_button')));
      await tester.pumpAndSettle();
      expect(find.text('Verse 10').hitTestable(), findsOneWidget);
    });

    testWidgets(
      'header Share button and long-press select up to 4 consecutive lines and open Create Card sheet',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              activeTrackLyricsProvider(sampleTrack)
                  .overrideWith((ref) async => sampleDoc),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: LyricsStage(
                    track: sampleTrack,
                    position: const Duration(seconds: 6),
                    onSeek: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Header Share button is visible right in the Universal Lyrics control bar.
        final shareHeaderBtn =
            find.byKey(const Key('lyrics_share_card_button'));
        expect(shareHeaderBtn, findsOneWidget);

        // Long-press line 0 to enter selection mode.
        await tester.longPress(find.text('I could lift you up'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('lyrics_share_selection_bar')),
          findsOneWidget,
        );
        expect(find.text('1/4 selected'), findsOneWidget);

        // Tap adjacent lines 1 and 2 to build a 3-line quote.
        await tester.tap(find.byKey(const Key('lyrics_selectable_line_1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('lyrics_selectable_line_2')));
        await tester.pumpAndSettle();
        expect(find.text('3/4 selected'), findsOneWidget);

        // Tap Create Card CTA -> opens LyricShareCardSheet preview.
        await tester.tap(find.byKey(const Key('lyrics_create_card_cta')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('lyric_share_card_sheet')), findsOneWidget);
        expect(find.text('3 lines · 1080×1080 PNG'), findsOneWidget);
        expect(find.text('Safe and Sound'), findsOneWidget);
        expect(find.text('Capital Cities'), findsOneWidget);
        expect(find.text('SKIFT'), findsNothing);
        // Full-text Skift SVG logo is hidden by default and toggled cleanly.
        expect(find.byKey(const Key('lyric_card_logo_wordmark')), findsNothing);
        await tester.tap(find.byKey(const Key('lyric_card_logo_toggle_row')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('lyric_card_logo_wordmark')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('lyric_card_logo_toggle_row')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('lyric_card_logo_wordmark')), findsNothing);

        // Switch theme pills & aspect ratio to 9:16 Story.
        await tester
            .tap(find.byKey(const Key('lyric_card_theme_frostedGlass')));
        await tester.pumpAndSettle();
        final lightThemeFinder =
            find.byKey(const Key('lyric_card_theme_lightMinimal'));
        await tester.ensureVisible(lightThemeFinder);
        await tester.pumpAndSettle();
        await tester.tap(lightThemeFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('lyric_card_aspect_story')));
        await tester.pumpAndSettle();
        expect(find.text('3 lines · 1080×1920 PNG'), findsOneWidget);
      },
    );

    testWidgets(
      'Save Image and Share render a razor-sharp 1080px PNG and call native bridges',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        Uint8List? savedBytes;
        String? savedAlbum;
        Uint8List? sharedBytes;
        String? sharedCaption;
        final saveDone = Completer<void>();
        final shareDone = Completer<void>();

        MusicShareService.saveImageOverrideForTest = ({
          required Uint8List bytes,
          required String fileName,
          required String album,
        }) async {
          savedBytes = bytes;
          savedAlbum = album;
          if (!saveDone.isCompleted) saveDone.complete();
          return true;
        };
        MusicShareService.shareImageOverrideForTest = ({
          required Uint8List bytes,
          required String fileName,
          required String caption,
          required String title,
        }) async {
          sharedBytes = bytes;
          sharedCaption = caption;
          if (!shareDone.isCompleted) shareDone.complete();
          return true;
        };

        await tester.pumpWidget(
          MaterialApp(
            theme: SkiftTheme.dark(),
            home: Scaffold(
              body: LyricShareCardSheet(
                track: sampleTrack,
                lines: const [
                  'I could lift you up',
                  'I know that we\'ll be safe and sound',
                ],
                initialAtmosphere: CoverAtmosphere.fromSeedColor(
                  const Color(0xFF14B8A6),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> pumpUntilDone(Completer<void> done) async {
          for (var i = 0; i < 40 && !done.isCompleted; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)),
            );
            await tester.pump();
          }
          expect(done.isCompleted, isTrue);
        }

        // Tap Save Image (1:1 Square -> 1080x1080 PNG)
        await tester.tap(find.byKey(const Key('lyric_card_save_button')));
        await tester.pump();
        await pumpUntilDone(saveDone);
        await tester.pump(const Duration(milliseconds: 200));

        expect(savedAlbum, 'Skift');
        expect(savedBytes, isNotNull);
        expect(
          savedBytes!.take(4).toList(),
          [0x89, 0x50, 0x4E, 0x47],
        ); // PNG magic
        final decodedSquare = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(savedBytes!);
          final frame = await codec.getNextFrame();
          final img = frame.image;
          final dims = (img.width, img.height);
          img.dispose();
          codec.dispose();
          return dims;
        });
        expect(decodedSquare!.$1, closeTo(1080, 4));
        expect(decodedSquare.$2, closeTo(1080, 4));
        expect(find.text('Saved to Pictures/Skift'), findsOneWidget);

        // Switch to 9:16 Story and tap Share
        await tester.tap(find.byKey(const Key('lyric_card_aspect_story')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        await tester.tap(find.byKey(const Key('lyric_card_share_button')));
        await tester.pump();
        await pumpUntilDone(shareDone);
        await tester.pump(const Duration(milliseconds: 200));

        expect(sharedBytes, isNotNull);
        expect(sharedBytes!.take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);
        expect(sharedCaption, contains('Safe and Sound'));
        expect(sharedCaption, contains('Capital Cities'));
        final decodedStory = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(sharedBytes!);
          final frame = await codec.getNextFrame();
          final img = frame.image;
          final dims = (img.width, img.height);
          img.dispose();
          codec.dispose();
          return dims;
        });
        expect(decodedStory!.$1, closeTo(1080, 4));
        expect(decodedStory.$2, closeTo(1920, 6));
      },
    );

    testWidgets(
      'MixifyAppleLyricsStage supports Share lyrics button, selection, and card preview',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final pos = ValueNotifier<Duration>(const Duration(seconds: 6));
        addTearDown(pos.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              activeTrackLyricsProvider(sampleTrack)
                  .overrideWith((ref) async => sampleDoc),
            ],
            child: MaterialApp(
              theme: SkiftTheme.dark(),
              home: Scaffold(
                body: MixifyAppleLyricsStage(
                  track: sampleTrack,
                  positionListenable: pos,
                  onSeek: (_) {},
                  onOpenMore: () {},
                  onOpenArtist: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final shareBtn = find.byKey(const Key('mixify_lyrics_share_button'));
        expect(shareBtn, findsOneWidget);

        await tester.tap(shareBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('mixify_lyrics_share_selection_bar')),
          findsOneWidget,
        );
        expect(find.text('1/4 selected'), findsOneWidget);

        // Select an adjacent line and open the Lyric Share Card sheet.
        await tester.tap(find.text('I could show you what you wanna see'));
        await tester.pumpAndSettle();
        expect(find.text('2/4 selected'), findsOneWidget);

        await tester.tap(find.byKey(const Key('mixify_lyrics_create_card_cta')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('lyric_share_card_sheet')), findsOneWidget);
        expect(find.text('2 lines · 1080×1080 PNG'), findsOneWidget);
      },
    );
  });
}
