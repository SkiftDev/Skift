import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skift_app/core/downloads/music_download_controller.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/models/media_track.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  SharedPreferences.setMockInitialValues({});
  test('Android folder grant survives restart and handles save and delete',
      () async {
    const channel = MethodChannel('com.skift.app/local_folder');
    const tree = 'content://test/tree/primary%3AMusic%2FMy%20Songs';
    const document = '$tree/document/song.m4a';
    final temp = await Directory.systemTemp.createTemp('skift_tree_');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final bytes = List<int>.filled(16384, 65);
    List<int>? saved;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'pickDownloadsDirectory':
          return tree;
        case 'saveDownload':
          expect(call.arguments['uri'], tree);
          saved = await File(call.arguments['source'] as String).readAsBytes();
          return document;
        case 'downloadExists':
          expect(call.arguments['uri'], document);
          return saved != null;
        case 'deleteDownload':
          expect(call.arguments['uri'], document);
          saved = null;
          return true;
        default:
          fail(call.method);
      }
    });
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await temp.delete(recursive: true);
    });
    const stream = ResolvedAudioStream(
      url: 'https://example.org/track.m4a',
      mimeType: 'audio/mp4',
      codec: 'AAC',
      source: 'youtube',
      container: 'M4A',
      bitrateKbps: 128,
      contentLength: 16384,
      durationSec: 200,
    );
    Future<MusicDownloadController> start() async {
      final controller = MusicDownloadController(
        ytMusicClient: DirectYtMusicClient(),
        losslessClient: DirectLosslessProvidersClient(),
        readQuality: () => StreamQuality.opus,
        downloadsDirProvider: () async => temp,
        dio: Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: ResponseBody.fromBytes(
                      bytes,
                      200,
                      headers: {
                        Headers.contentTypeHeader: ['audio/mp4'],
                        Headers.contentLengthHeader: [bytes.length.toString()],
                      },
                    ),
                  ),
                );
              },
            ),
          ),
      );
      addTearDown(controller.dispose);
      while (!controller.state.initialized) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      return controller;
    }

    final first = await start();
    final picked = await first.pickAndroidDownloadsDirectory();
    expect(await first.setCustomDownloadsDirectory(picked!), isTrue);
    final second = await start();
    expect(second.state.folderLabel, 'Internal storage / Music/My Songs');
    final result =
        await second.downloadTrack(sampleYtmTrack, selectedStream: stream);
    expect(result.success, isTrue, reason: result.message);
    expect(saved, bytes);
    expect(temp.listSync(), isEmpty);
    final restored = await start();
    expect(restored.lookupValidDownloadedFilePath(sampleYtmTrack), document);
    await restored.resetDownloadsDirectoryToDefault();
    expect(restored.state.usingCustomDownloadsDir, isFalse);
    expect(await restored.deleteDownload(sampleYtmTrack), isTrue);
    expect(saved, isNull);
  });
}
