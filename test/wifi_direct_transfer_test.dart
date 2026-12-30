import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:skift_app/core/downloads/music_download_controller.dart';
import 'package:skift_app/core/downloads/wifi_transfer_models.dart';
import 'package:skift_app/core/downloads/wifi_transfer_service.dart';
import 'package:skift_app/core/local/private_cover_vault.dart';
import 'package:skift_app/core/models/app_ui_style.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/network/direct_lossless_providers_client.dart';
import 'package:skift_app/core/network/direct_ytmusic_client.dart';
import 'package:skift_app/core/providers/skift_providers.dart';
import 'package:skift_app/core/theme/skift_theme.dart';
import 'package:skift_app/features/explore/widgets/wifi_transfer_sheet.dart';

Uint8List _makeValidFlacBytes(int size) {
  final out = Uint8List(size);
  // 'fLaC' magic header
  out[0] = 0x66;
  out[1] = 0x4C;
  out[2] = 0x61;
  out[3] = 0x43;
  for (var i = 4; i < size; i++) {
    out[i] = (i * 31 + 7) & 0xFF;
  }
  return out;
}

Uint8List _makeAudioBytes(int size) {
  final out = Uint8List(size);
  for (var i = 0; i < size; i++) {
    out[i] = (i * 17 + 13) & 0xFF;
  }
  return out;
}

Uint8List _makeValidPngBytes() {
  // Minimal valid PNG signature + padding (> 128 bytes for PrivateCoverVault check)
  final out = Uint8List(256);
  const sig = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  for (var i = 0; i < sig.length; i++) {
    out[i] = sig[i];
  }
  for (var i = sig.length; i < out.length; i++) {
    out[i] = (i * 13) & 0xFF;
  }
  return out;
}

MusicDownloadController _createTestDownloadController(
  Directory downloadsDir, {
  PrivateCoverVault? coverVault,
}) {
  return MusicDownloadController(
    ytMusicClient: DirectYtMusicClient(),
    losslessClient: DirectLosslessProvidersClient(),
    readQuality: () => StreamQuality.lossless,
    coverVault: coverVault,
    downloadsDirProvider: () async => downloadsDir,
    minValidBytes: 1024,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('WifiTransferLinkCodec', () {
    test('encodes and parses skift-transfer URIs and manual IP:Port inputs', () {
      final link = WifiTransferLinkCodec.encodeLink(
        host: '192.168.1.42',
        port: 54321,
        pin: '482-910',
        deviceName: 'Pixel 9 Pro',
      );
      expect(link, startsWith('skift-transfer://192.168.1.42:54321?'));

      final parsed = WifiTransferLinkCodec.parseInput(link);
      expect(parsed, isNotNull);
      expect(parsed!.host, '192.168.1.42');
      expect(parsed.port, 54321);
      expect(parsed.pin, '482910');
      expect(parsed.deviceName, 'Pixel 9 Pro');

      final manual = WifiTransferLinkCodec.parseInput('10.0.0.15:48000');
      expect(manual, isNotNull);
      expect(manual!.host, '10.0.0.15');
      expect(manual.port, 48000);
      expect(manual.pin, isEmpty);

      expect(WifiTransferLinkCodec.parseInput('not-an-address'), isNull);
      expect(WifiTransferLinkCodec.formatPinDisplay('123456'), '123-456');
      expect(WifiTransferLinkCodec.constantTimeEquals('123456', '123456'), isTrue);
      expect(WifiTransferLinkCodec.constantTimeEquals('123456', '123457'), isFalse);
    });
  });

  group('Direct Wi-Fi Downloads Transfer end-to-end', () {
    late Directory tempRoot;
    late Directory senderDir;
    late Directory receiverDir;
    late Directory receiverVaultDir;
    HttpOverrides? previousHttpOverrides;

    setUp(() async {
      previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      tempRoot = await Directory.systemTemp.createTemp('skift_wifi_tx_test_');
      senderDir = await Directory('${tempRoot.path}/sender_dl').create();
      receiverDir = await Directory('${tempRoot.path}/receiver_dl').create();
      receiverVaultDir =
          await Directory('${tempRoot.path}/receiver_vault').create();
    });

    tearDown(() async {
      HttpOverrides.global = previousHttpOverrides;
      try {
        if (await tempRoot.exists()) {
          await tempRoot.delete(recursive: true);
        }
      } catch (_) {}
    });

    test('transfers FLAC + M4A + offline cover directly into receiver Downloads with zero re-import and deduplicates repeat runs', () async {
      final flacBytes = _makeValidFlacBytes(24 * 1024);
      final m4aBytes = _makeAudioBytes(16 * 1024);
      final pngBytes = _makeValidPngBytes();

      final senderFlac = File('${senderDir.path}/Daft Punk - Digital Love [vid_flac].flac');
      final senderFlacLrc = File('${senderDir.path}/Daft Punk - Digital Love [vid_flac].lrc');
      final senderM4a = File('${senderDir.path}/Nujabes - Feather [vid_m4a].m4a');
      final senderCover = File('${senderDir.path}/cover_flac.png');
      const sampleLrc = '[00:05.00]Last night I had a dream about you\n[00:09.50]In this dream I am dancing right beside you\n';
      await senderFlac.writeAsBytes(flacBytes, flush: true);
      await senderFlacLrc.writeAsString(sampleLrc, flush: true);
      await senderM4a.writeAsBytes(m4aBytes, flush: true);
      await senderCover.writeAsBytes(pngBytes, flush: true);

      final senderRecords = <DownloadedTrackRecord>[
        DownloadedTrackRecord(
          trackId: 'ytm_vid_flac',
          videoId: 'vid_flac',
          title: 'Digital Love',
          artist: 'Daft Punk',
          album: 'Discovery',
          durationSec: 301,
          filePath: senderFlac.path,
          localCoverPath: senderCover.path,
          formatLabel: 'FLAC · 16-bit / 44.1 kHz',
          providerLabel: 'Tidal Lossless',
          sizeBytes: flacBytes.length,
          downloadedAtEpochMs: 1700000000000,
          isLossless: true,
          accentSeed: 42,
        ),
        DownloadedTrackRecord(
          trackId: 'ytm_vid_m4a',
          videoId: 'vid_m4a',
          title: 'Feather',
          artist: 'Nujabes',
          album: 'Modal Soul',
          durationSec: 175,
          filePath: senderM4a.path,
          formatLabel: 'AAC 256k',
          providerLabel: 'YouTube Music',
          sizeBytes: m4aBytes.length,
          downloadedAtEpochMs: 1700000005000,
          isLossless: false,
          accentSeed: 99,
        ),
      ];

      final sender = WifiTransferSender(readRecords: () => senderRecords);
      final session = await sender.start(
        deviceName: 'Sender Phone',
        bindAddress: InternetAddress.loopbackIPv4,
        enableUdpDiscovery: false,
      );

      final receiverVault = PrivateCoverVault(
        vaultRootOverride: () async => receiverVaultDir,
        isOfflineMode: () => true,
      );
      final receiverDownloads = _createTestDownloadController(
        receiverDir,
        coverVault: receiverVault,
      );
      // Wait for initial hydration
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final receiver = WifiTransferReceiver(localDeviceName: 'Receiver Phone');

      try {
        // 1. Wrong PIN must be rejected with 401 auth error.
        final wrongPin = session.pin == '000000' ? '111111' : '000000';
        await expectLater(
          receiver.fetchManifest(
            host: InternetAddress.loopbackIPv4.address,
            port: session.port,
            pin: wrongPin,
          ),
          throwsA(
            isA<WifiTransferException>().having((e) => e.isAuthError, 'isAuthError', isTrue),
          ),
        );

        // 2. Valid PIN fetches complete manifest.
        final manifest = await receiver.fetchManifest(
          host: InternetAddress.loopbackIPv4.address,
          port: session.port,
          pin: session.pin,
        );
        expect(manifest.deviceName, 'Sender Phone');
        expect(manifest.tracks, hasLength(2));
        expect(manifest.tracks.first.hasLocalCover, isTrue);
        expect(manifest.tracks.first.hasLyrics, isTrue);

        // 3. Direct Wi-Fi transfer into receiver's Downloads + CoverVault.
        final result = await receiver.transferTracks(
          host: InternetAddress.loopbackIPv4.address,
          port: session.port,
          pin: session.pin,
          tracks: manifest.tracks,
          downloadController: receiverDownloads,
          coverVault: receiverVault,
        );

        expect(result.isRunning, isFalse);
        expect(result.completedTracks, 2);
        expect(result.skippedTracks, 0);
        expect(result.failedTracks, 0);

        // Verify zero-reimport registration in MusicDownloadController!
        final importedFlac = receiverDownloads.state.downloads['ytm_vid_flac'];
        final importedM4a = receiverDownloads.state.downloads['ytm_vid_m4a'];
        expect(importedFlac, isNotNull);
        expect(importedM4a, isNotNull);
        expect(importedFlac!.isLossless, isTrue);
        expect(importedFlac.providerLabel, 'Tidal Lossless');
        expect(importedFlac.album, 'Discovery');
        expect(File(importedFlac.filePath).readAsBytesSync(), equals(flacBytes));
        expect(File(importedM4a!.filePath).readAsBytesSync(), equals(m4aBytes));

        // Verify offline cover art landed in receiver's PrivateCoverVault!
        expect(importedFlac.localCoverPath, isNotEmpty);
        expect(File(importedFlac.localCoverPath).existsSync(), isTrue);
        expect(File(importedFlac.localCoverPath).readAsBytesSync(), equals(pngBytes));

        // Verify synced .lrc sidecar lyrics landed right next to the audio file!
        final rxLrcPath =
            '${importedFlac.filePath.substring(0, importedFlac.filePath.lastIndexOf('.'))}.lrc';
        expect(File(rxLrcPath).existsSync(), isTrue);
        expect(File(rxLrcPath).readAsStringSync(), equals(sampleLrc));

        // Verify sender telemetry saw the connected receiver and served both tracks.
        expect(sender.telemetry.connectedReceiverName, 'Receiver Phone');
        expect(sender.telemetry.tracksServed, 2);

        // 4. Smart deduplication: running transfer again skips both already-present tracks.
        final secondRun = await receiver.transferTracks(
          host: InternetAddress.loopbackIPv4.address,
          port: session.port,
          pin: session.pin,
          tracks: manifest.tracks,
          downloadController: receiverDownloads,
          coverVault: receiverVault,
          overwriteExisting: false,
        );
        expect(secondRun.completedTracks, 0);
        expect(secondRun.skippedTracks, 2);
        expect(secondRun.failedTracks, 0);
      } finally {
        await sender.stop();
        receiverDownloads.dispose();
      }
    });

    test('rejects corrupted audio stream via SHA-256 verification and cleans up .part file', () async {
      final goodBytes = _makeAudioBytes(12 * 1024);
      final senderFile = File('${senderDir.path}/Test - Track [vid_bad].m4a');
      await senderFile.writeAsBytes(goodBytes, flush: true);

      final sender = WifiTransferSender(
        readRecords: () => <DownloadedTrackRecord>[
          DownloadedTrackRecord(
            trackId: 'ytm_vid_bad',
            videoId: 'vid_bad',
            title: 'Corrupt Test',
            artist: 'Test Artist',
            filePath: senderFile.path,
            sizeBytes: goodBytes.length,
            downloadedAtEpochMs: 1700000000000,
          ),
        ],
        corruptAudioForTest: true,
      );
      final session = await sender.start(
        bindAddress: InternetAddress.loopbackIPv4,
        enableUdpDiscovery: false,
      );
      final receiverDownloads = _createTestDownloadController(receiverDir);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final receiver = WifiTransferReceiver(localDeviceName: 'Receiver');

      try {
        final manifest = await receiver.fetchManifest(
          host: InternetAddress.loopbackIPv4.address,
          port: session.port,
          pin: session.pin,
        );
        final res = await receiver.transferTracks(
          host: InternetAddress.loopbackIPv4.address,
          port: session.port,
          pin: session.pin,
          tracks: manifest.tracks,
          downloadController: receiverDownloads,
          maxRetriesPerTrack: 0,
        );

        expect(res.completedTracks, 0);
        expect(res.failedTracks, 1);
        expect(res.itemErrors['ytm_vid_bad'], contains('SHA-256'));
        expect(receiverDownloads.state.downloads.containsKey('ytm_vid_bad'), isFalse);
        final leftovers = receiverDir.listSync();
        expect(leftovers, isEmpty);
      } finally {
        await sender.stop();
        receiverDownloads.dispose();
      }
    });
  });

  testWidgets('WifiTransferSheet renders Send & Receive modes cleanly', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(),
          home: const WifiTransferSheet(initialMode: WifiTransferMode.send),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('BiShare'), findsOneWidget);
    expect(find.text('All songs'), findsOneWidget);
    expect(find.byKey(const Key('wifi_folder_tab_all')), findsOneWidget);
    expect(find.byKey(const Key('wifi_folder_tab_selected')), findsOneWidget);
    expect(find.byKey(const Key('wifi_transfer_start_send_btn')), findsOneWidget);
    expect(find.byKey(const Key('wifi_toggle_include_covers')), findsOneWidget);
    expect(find.byKey(const Key('wifi_toggle_include_lyrics')), findsOneWidget);

    // Cover Art & Lyrics are checked by default and toggle cleanly
    expect(container.read(wifiTransferProvider).includeCovers, isTrue);
    expect(container.read(wifiTransferProvider).includeLyrics, isTrue);

    await tester.tap(find.byKey(const Key('wifi_toggle_include_covers')));
    await tester.pump();
    expect(container.read(wifiTransferProvider).includeCovers, isFalse);

    await tester.tap(find.byKey(const Key('wifi_toggle_include_lyrics')));
    await tester.pump();
    expect(container.read(wifiTransferProvider).includeLyrics, isFalse);

    // Switch between All Songs and Selected tabs + quality filters
    await tester.tap(find.byKey(const Key('wifi_folder_tab_selected')));
    await tester.pump();
    expect(container.read(wifiTransferProvider).sendTransferAll, isFalse);

    await tester.tap(find.byKey(const Key('wifi_transfer_filter_toggle_btn')));
    await tester.pump();
    expect(find.byKey(const Key('wifi_quality_filter_all')), findsOneWidget);
    expect(find.byKey(const Key('wifi_quality_filter_flac')), findsOneWidget);
    expect(find.byKey(const Key('wifi_quality_filter_hiRes')), findsOneWidget);
    expect(find.byKey(const Key('wifi_quality_filter_hqCompressed')), findsOneWidget);
    await tester.tap(find.byKey(const Key('wifi_quality_filter_flac')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('wifi_folder_tab_all')));
    await tester.pump();
    expect(container.read(wifiTransferProvider).sendTransferAll, isTrue);

    // Refresh button refreshes current mode without switching to Receive
    await tester.tap(find.byKey(const Key('wifi_transfer_refresh_btn')));
    await tester.pump();
    expect(container.read(wifiTransferProvider).mode, WifiTransferMode.send);

    await tester.tap(find.byKey(const Key('wifi_transfer_tab_receive')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Nearby Devices'), findsOneWidget);
    expect(find.byKey(const Key('wifi_transfer_endpoint_input')), findsOneWidget);
    expect(find.byKey(const Key('wifi_transfer_pin_input')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('wifi_transfer_pin_input')),
      '482910',
    );
    await tester.pump();
    expect(find.text('482-910'), findsOneWidget);

    // Direct inline QR scanner opens with zero pop-up modal and closes cleanly
    await tester.tap(find.byKey(const Key('wifi_transfer_scan_btn')));
    await tester.pump();
    expect(find.byKey(const Key('wifi_transfer_inline_scanner')), findsOneWidget);
    expect(find.text('Scan BiShare QR'), findsOneWidget);

    await tester.tap(find.byKey(const Key('wifi_transfer_close_scanner_btn')));
    await tester.pump();
    expect(find.byKey(const Key('wifi_transfer_inline_scanner')), findsNothing);
    expect(find.text('Nearby Devices'), findsOneWidget);

    // Stop discovery cleanly before test exits
    await container.read(wifiTransferProvider.notifier).stopDiscovery();
  });

  testWidgets('WifiTransferSheet renders cleanly with Reduce Motion enabled', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'skift_reduce_motion_v1': true,
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.light(),
          home: const WifiTransferSheet(initialMode: WifiTransferMode.send),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('BiShare'), findsOneWidget);
    expect(find.text('All songs'), findsOneWidget);

    await tester.tap(find.byKey(const Key('wifi_transfer_tab_receive')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Nearby Devices'), findsOneWidget);
    await container.read(wifiTransferProvider.notifier).stopDiscovery();
  });

  testWidgets('WifiTransferSheet adapts cleanly to MinX-M3E MinimalX and Expressive UI', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: SkiftTheme.dark(
            uiStyle: AppUiStyle.minxM3e,
            minxM3eVariant: MinxM3eVariant.material3Expressive,
            minxM3eColorScheme: MinxM3eColorScheme.sage,
          ),
          home: const WifiTransferSheet(initialMode: WifiTransferMode.send),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const Key('wifi_transfer_minx_card')), findsOneWidget);
    expect(find.byKey(const Key('wifi_transfer_minx_dock_capsule')), findsOneWidget);
    expect(find.text('BiShare'), findsOneWidget);
    expect(find.text('All songs'), findsOneWidget);
    expect(find.text('QR code'), findsOneWidget);

    await tester.tap(find.byKey(const Key('wifi_transfer_tab_receive')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Nearby Devices'), findsOneWidget);
    await container.read(wifiTransferProvider.notifier).stopDiscovery();
  });
}
