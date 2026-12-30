import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/features/boombox/boombox_collection.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/audio/skift_audio_controller.dart';
import 'package:skift_app/core/audio/playback_session.dart';

void main() {
  const local = MediaTrack(
    id: 'file_secret',
    title: 'Ferry',
    artist: 'Sun',
    durationSec: 1800,
    provider: TrackProvider.local,
    localFilePath: '/private/music/song.mp3',
  );
  const online = MediaTrack(
    id: 'ytm_01234567890',
    videoId: '01234567890',
    title: 'Sea',
    artist: 'Dawn',
    durationSec: 70,
    provider: TrackProvider.ytmusic,
    directStreamUrl: 'https://test.invalid/secret',
  );
  final tape =
      Mixtape(name: 'Tape ★', a: [local], b: [online], stamp: 2, color: 3);

  test('time limits are per side and Auto-Reverse runs each side once', () {
    expect(tape.problem, isNull);
    expect(tape.queue(false), [local, online]);
    expect(tape.queue(true), [online, local]);
    final manual =
        Mixtape(name: 'Manual', a: [local], b: [online], reverse: false);
    expect(manual.queue(true), [online]);
    expect(Mixtape(name: 'Over', a: [local, online], b: []).problem, isNotNull);
    expect(
      Mixtape(name: 'Full', minutes: 90, a: [local, online], b: []).problem,
      isNull,
    );
    expect(Mixtape(name: 'Repeat', a: [local], b: [local]).problem, isNotNull);
    expect(Mixtape.accepts(online.copyWith(durationSec: 0)), isFalse);
    expect(
      Mixtape.accepts(
        const MediaTrack(
          id: 'live',
          provider: TrackProvider.radio,
          title: 'Radio',
          artist: 'FM',
          isLive: true,
          durationSec: 30,
        ),
      ),
      isFalse,
    );
  });
  test('tapes and selected Garage build persist per account', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final collection = BoomBoxCollection(prefs, 'one');
    collection.tapes.add(tape);
    collection.slot = 1;
    collection.looks[1] =
        const DeckLook(rings: 5, grille: 1, door: 2, meter: 2);
    expect(await collection.save(), isTrue);
    final restored = BoomBoxCollection(prefs, 'one');
    expect(restored.slot, 1);
    expect(restored.look.toJson(), [0, 5, 1, 2, 2]);
    expect(restored.tapes.single.a.single.localFilePath, local.localFilePath);
    expect(restored.tapes.single.b.single.directStreamUrl, isEmpty);
    expect(restored.tapes.single.id, tape.id);
    expect(BoomBoxCollection(prefs, 'two').tapes, isEmpty);
  });
  test(
      'tape links contain no file paths or stream credentials and import as copies',
      () {
    final payload = utf8.decode(
      base64Url.decode(tape.link.substring(Mixtape.linkPrefix.length)),
    );
    expect(payload, isNot(contains('secret')));
    expect(payload, isNot(contains('private')));
    expect(
      () => Mixtape.importLink('skift://tape/v1/bad', []),
      throwsFormatException,
    );
    expect(() => Mixtape.importLink(tape.link, []), throwsFormatException);
    final imported = Mixtape.importLink(tape.link, [local]);
    expect(imported.id, isNot(tape.id));
    expect(imported.a.single, same(local));
    expect(imported.b.single.videoId, online.videoId);
    expect(imported.name, tape.name);
    expect(imported.stamp, 2);
  });
  test('fixed queue suppresses related music while keeping autoplay preference',
      () {
    final p = PlaybackState(
      currentTrack: online,
      queue: const [online],
      queueIndex: 0,
      relatedTracks: const [local],
      fixedQueueId: tape.id,
    );
    expect(p.copyWith(isPlaying: true).autoplayRelated, isTrue);
    expect(p.copyWith(isPlaying: true).canAutoplayRelated, isFalse);
    expect(p.copyWith(fixedQueueId: '').canAutoplayRelated, isTrue);
    final snapshot = PlaybackSession(
      queue: [online],
      index: 0,
      position: Duration.zero,
      original: [online],
      shuffled: false,
      repeat: PlaybackRepeatMode.off,
      sound: const {},
      fixedQueueId: tape.id,
    );
    expect(PlaybackSession.decode(snapshot.encode())!.fixedQueueId, tape.id);
  });
}
