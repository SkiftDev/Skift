import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/integrations/discord_app_presence.dart';
import 'package:skift_app/core/integrations/discord_rpc_service.dart';
import 'package:skift_app/core/models/media_track.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = DiscordAppPresence.channel;
  late DiscordAppPresence service;
  late List<MethodCall> calls;
  late DiscordRpcStatus status;
  late String message;

  Map<String, dynamic> playback({bool playing = true}) =>
      DiscordPresencePayload.buildListeningPacket(
        track: const MediaTrack(
          id: '1',
          title: 'Test track',
          artist: 'Artist',
          album: 'Album',
          provider: TrackProvider.ytmusic,
          durationSec: 100,
        ),
        isPlaying: playing,
        showWhenPaused: false,
        showTimestamps: true,
        position: const Duration(seconds: 30),
        duration: const Duration(seconds: 100),
        nowUtc: DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true),
      );

  setUp(() {
    calls = [];
    status = DiscordRpcStatus.disconnected;
    message = '';
    service = DiscordAppPresence((s, error) {
      status = s;
      message = error;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('checks SDK availability without launching Discord', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return false;
    });
    expect(await DiscordAppPresence.isConfigured(), isFalse);
    expect(calls.single.method, 'isConfigured');
    expect(status, DiscordRpcStatus.disconnected);
  });

  test('opening Discord does not sign in or publish playback', () async {
    await DiscordAppPresence.openDiscord();
    await service.update(playback());
    expect(calls.single.method, 'openDiscord');
    expect(calls.single.arguments, isNull);
    expect(status, DiscordRpcStatus.disconnected);
  });

  test('only playback metadata reaches Discord, using SDK timestamp units',
      () async {
    expect(await service.prepare(), isTrue);
    expect(status, DiscordRpcStatus.ready);
    await service.update(playback());
    expect(status, DiscordRpcStatus.connected);
    expect(calls.first.arguments, isNull);
    expect(calls.last.arguments, {
      'details': 'Test track',
      'state': 'Artist',
      'start': 1699999970,
      'end': 1700000070,
    });
    await service.update(playback(playing: false));
    expect(status, DiscordRpcStatus.ready);
    await service.disconnect();
    await service.update(playback());
    expect(status, DiscordRpcStatus.disconnected);
    expect(
      calls.map((c) => c.method),
      ['prepare', 'update', 'clear', 'disconnect'],
    );
  });

  test('missing build configuration is reported before sharing', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      throw PlatformException(code: 'unconfigured', message: 'SDK missing');
    });
    expect(await service.prepare(), isFalse);
    await service.update(playback());
    expect(calls.single.method, 'prepare');
    expect(message, 'SDK missing');
    expect(status, DiscordRpcStatus.error);
  });

  test('a rejected update never reports a live presence', () async {
    await service.prepare();
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'rejected', message: 'Sign in to Discord.');
    });
    await service.update(playback());
    expect(status, DiscordRpcStatus.error);
    expect(message, 'Sign in to Discord.');
  });

  test('late SDK completion cannot revive a disconnected session', () async {
    final pending = Completer<void>();
    await service.prepare();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'update') await pending.future;
      return null;
    });
    final sending = service.update(playback());
    expect(status, DiscordRpcStatus.connecting);
    await service.disconnect();
    pending.complete();
    await sending;
    expect(status, DiscordRpcStatus.disconnected);
  });
}
