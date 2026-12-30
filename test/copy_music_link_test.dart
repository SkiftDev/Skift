import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/share/music_share_service.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/shared/widgets/track_download_share_actions.dart';

void main() {
  const sampleYtmTrack = MediaTrack(
    id: 'ytm_4NRXx6U8ABQ',
    title: 'Blinding Lights',
    artist: 'The Weeknd',
    album: 'After Hours',
    provider: TrackProvider.ytmusic,
    videoId: '4NRXx6U8ABQ',
    durationSec: 200,
    artworkUrl: 'https://i.ytimg.com/vi/4NRXx6U8ABQ/maxresdefault.jpg',
  );

  const sampleRadioTrack = MediaTrack(
    id: 'radio_1',
    title: 'Nightwave FM',
    artist: 'Live Radio',
    provider: TrackProvider.radio,
    isLive: true,
    directStreamUrl: 'https://radio.example/stream.mp3',
  );
  test('copies direct links and leaves the clipboard alone without a URL',
      () async {
    final writes = <String>[];
    final service = MusicShareService(
      clipboardWriter: (text) async => writes.add(text),
    );
    await service.copyLink(sampleRadioTrack);
    const local = MediaTrack(
      id: 'local',
      title: 'Demo',
      artist: 'Artist',
      provider: TrackProvider.local,
    );
    expect((await service.copyLink(local)).isSuccess, isFalse);
    expect(writes, [sampleRadioTrack.directStreamUrl]);
  });

  test('reports clipboard failure', () async {
    final service = MusicShareService(
      clipboardWriter: (_) async => throw StateError('Unavailable'),
    );
    expect((await service.copyLink(sampleYtmTrack)).isSuccess, isFalse);
  });

  testWidgets('Copy link writes only the URL and keeps Share separate',
      (tester) async {
    String? copiedLink;
    String? sharedText;
    final service = MusicShareService(
      clipboardWriter: (text) async => copiedLink = text,
      nativeShareInvoker: (
          {required String text,
          required String title,
          required String subject}) async {
        sharedText = text;
        return true;
      },
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [musicShareServiceProvider.overrideWithValue(service)],
      child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const Scaffold(
            body: TrackShareActionTile(
                track: sampleYtmTrack, popSheetBeforeShare: false),
          )),
    ));
    await tester.tap(find.byTooltip('Copy link'));
    await tester.pump();
    expect(copiedLink, 'https://music.youtube.com/watch?v=4NRXx6U8ABQ');
    expect(sharedText, isNull);

    await tester.tap(find.byKey(const Key('track_option_share')));
    await tester.pump();
    expect(sharedText, MusicShareService.buildShareMessage(sampleYtmTrack));
  });
}
