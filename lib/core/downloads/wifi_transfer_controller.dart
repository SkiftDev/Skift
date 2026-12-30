import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../local/private_cover_vault.dart';
import '../network/direct_lyrics_client.dart';
import 'music_download_controller.dart';
import 'wifi_transfer_models.dart';
import 'wifi_transfer_service.dart';

/// Immutable UI & lifecycle state for Skift Direct Wi-Fi Downloads Transfer.
class WifiTransferState {
  const WifiTransferState({
    this.mode = WifiTransferMode.send,
    // Sender
    this.isSending = false,
    this.isStartingSender = false,
    this.senderSession,
    this.senderTelemetry = const WifiTransferSenderTelemetry(),
    this.senderError,
    this.sendTransferAll = true,
    this.sendSelectedTrackIds = const <String>{},
    this.includeCovers = true,
    this.includeLyrics = true,
    // Receiver discovery & manifest
    this.isDiscovering = false,
    this.discoveredPeers = const <WifiTransferPeer>[],
    this.isConnecting = false,
    this.connectedHost = '',
    this.connectedPort = 0,
    this.connectedPin = '',
    this.manifest,
    this.alreadyDownloadedIds = const <String>{},
    this.selectedTrackIds = const <String>{},
    this.overwriteExisting = false,
    this.receiverError,
    // Active / finished receive batch
    this.transferProgress,
  });

  final WifiTransferMode mode;

  final bool isSending;
  final bool isStartingSender;
  final WifiSenderSessionInfo? senderSession;
  final WifiTransferSenderTelemetry senderTelemetry;
  final String? senderError;
  final bool sendTransferAll;
  final Set<String> sendSelectedTrackIds;
  final bool includeCovers;
  final bool includeLyrics;

  final bool isDiscovering;
  final List<WifiTransferPeer> discoveredPeers;
  final bool isConnecting;
  final String connectedHost;
  final int connectedPort;
  final String connectedPin;
  final WifiTransferManifest? manifest;
  final Set<String> alreadyDownloadedIds;
  final Set<String> selectedTrackIds;
  final bool overwriteExisting;
  final String? receiverError;

  final WifiTransferProgressSnapshot? transferProgress;

  bool get isReceiving => transferProgress?.isRunning == true;
  bool get hasConnectedManifest => manifest != null;

  int get newTrackCount {
    final m = manifest;
    if (m == null) return 0;
    return m.tracks
        .where((t) => !alreadyDownloadedIds.contains(t.trackId))
        .length;
  }

  int get selectedTotalBytes {
    final m = manifest;
    if (m == null) return 0;
    return m.tracks
        .where((t) => selectedTrackIds.contains(t.trackId))
        .fold<int>(0, (sum, item) => sum + item.sizeBytes);
  }

  WifiTransferState copyWith({
    WifiTransferMode? mode,
    bool? isSending,
    bool? isStartingSender,
    WifiSenderSessionInfo? senderSession,
    bool clearSenderSession = false,
    WifiTransferSenderTelemetry? senderTelemetry,
    String? senderError,
    bool clearSenderError = false,
    bool? sendTransferAll,
    Set<String>? sendSelectedTrackIds,
    bool? includeCovers,
    bool? includeLyrics,
    bool? isDiscovering,
    List<WifiTransferPeer>? discoveredPeers,
    bool? isConnecting,
    String? connectedHost,
    int? connectedPort,
    String? connectedPin,
    WifiTransferManifest? manifest,
    bool clearManifest = false,
    Set<String>? alreadyDownloadedIds,
    Set<String>? selectedTrackIds,
    bool? overwriteExisting,
    String? receiverError,
    bool clearReceiverError = false,
    WifiTransferProgressSnapshot? transferProgress,
    bool clearTransferProgress = false,
  }) {
    return WifiTransferState(
      mode: mode ?? this.mode,
      isSending: isSending ?? this.isSending,
      isStartingSender: isStartingSender ?? this.isStartingSender,
      senderSession:
          clearSenderSession ? null : (senderSession ?? this.senderSession),
      senderTelemetry: senderTelemetry ?? this.senderTelemetry,
      senderError: clearSenderError ? null : (senderError ?? this.senderError),
      sendTransferAll: sendTransferAll ?? this.sendTransferAll,
      sendSelectedTrackIds: sendSelectedTrackIds ?? this.sendSelectedTrackIds,
      includeCovers: includeCovers ?? this.includeCovers,
      includeLyrics: includeLyrics ?? this.includeLyrics,
      isDiscovering: isDiscovering ?? this.isDiscovering,
      discoveredPeers: discoveredPeers ?? this.discoveredPeers,
      isConnecting: isConnecting ?? this.isConnecting,
      connectedHost: connectedHost ?? this.connectedHost,
      connectedPort: connectedPort ?? this.connectedPort,
      connectedPin: connectedPin ?? this.connectedPin,
      manifest: clearManifest ? null : (manifest ?? this.manifest),
      alreadyDownloadedIds: alreadyDownloadedIds ?? this.alreadyDownloadedIds,
      selectedTrackIds: selectedTrackIds ?? this.selectedTrackIds,
      overwriteExisting: overwriteExisting ?? this.overwriteExisting,
      receiverError:
          clearReceiverError ? null : (receiverError ?? this.receiverError),
      transferProgress: clearTransferProgress
          ? null
          : (transferProgress ?? this.transferProgress),
    );
  }
}

/// Riverpod controller coordinating Wi-Fi Sender hosting, LAN Receiver
/// auto-discovery, smart deduplication, and streaming transfers directly into
/// [MusicDownloadController] and [PrivateCoverVault].
class WifiTransferController extends StateNotifier<WifiTransferState> {
  WifiTransferController({
    required MusicDownloadController Function() readDownloadController,
    PrivateCoverVault? coverVault,
    DirectLyricsClient? lyricsClient,
    String? deviceName,
  })  : _readDownloadController = readDownloadController,
        _coverVault = coverVault,
        _lyricsClient = lyricsClient,
        _deviceName = deviceName,
        super(const WifiTransferState()) {
    _sender = WifiTransferSender(
      readRecords: _recordsToShare,
      coverVault: _coverVault,
      lyricsClient: _lyricsClient,
      readIncludeCovers: () => state.includeCovers,
      readIncludeLyrics: () => state.includeLyrics,
      onTelemetry: (telemetry) {
        if (!mounted) return;
        state = state.copyWith(senderTelemetry: telemetry);
      },
    );
    _receiver = WifiTransferReceiver(localDeviceName: _deviceName);
  }

  void setIncludeCovers(bool include) {
    if (state.isReceiving) return;
    state = state.copyWith(includeCovers: include);
  }

  void setIncludeLyrics(bool include) {
    if (state.isReceiving) return;
    state = state.copyWith(includeLyrics: include);
  }

  List<DownloadedTrackRecord> _recordsToShare() {
    final all = _readDownloadController().currentSnapshot.sortedRecords;
    if (state.sendTransferAll) return all;
    return all
        .where((r) => state.sendSelectedTrackIds.contains(r.trackId))
        .toList(growable: false);
  }

  void setSendTransferAll(bool transferAll) {
    if (state.isSending) return;
    if (transferAll) {
      state = state.copyWith(sendTransferAll: true, clearSenderError: true);
    } else {
      final existing = state.sendSelectedTrackIds;
      final seeded = existing.isNotEmpty
          ? existing
          : _readDownloadController()
              .currentSnapshot
              .sortedRecords
              .map((r) => r.trackId)
              .toSet();
      state = state.copyWith(
        sendTransferAll: false,
        sendSelectedTrackIds: seeded,
        clearSenderError: true,
      );
    }
  }

  void toggleSendTrackSelection(String trackId) {
    if (state.isSending) return;
    final next = state.sendTransferAll
        ? <String>{trackId}
        : Set<String>.from(state.sendSelectedTrackIds);
    if (!state.sendTransferAll) {
      if (!next.remove(trackId)) {
        next.add(trackId);
      }
    }
    state = state.copyWith(
      sendTransferAll: false,
      sendSelectedTrackIds: next,
      clearSenderError: true,
    );
  }

  void selectSendTrackIds(Iterable<String> ids) {
    if (state.isSending) return;
    state = state.copyWith(
      sendTransferAll: false,
      sendSelectedTrackIds: ids.toSet(),
      clearSenderError: true,
    );
  }

  void clearSendTrackSelection() {
    if (state.isSending) return;
    state = state.copyWith(
      sendTransferAll: false,
      sendSelectedTrackIds: const <String>{},
      clearSenderError: true,
    );
  }

  final MusicDownloadController Function() _readDownloadController;
  final PrivateCoverVault? _coverVault;
  final DirectLyricsClient? _lyricsClient;
  final String? _deviceName;

  late final WifiTransferSender _sender;
  late final WifiTransferReceiver _receiver;
  WifiTransferCancelToken? _activeCancelToken;

  void setMode(WifiTransferMode mode) {
    if (state.mode == mode) return;
    state = state.copyWith(
      mode: mode,
      clearSenderError: true,
      clearReceiverError: true,
    );
    if (mode == WifiTransferMode.receive && !state.isDiscovering) {
      unawaited(startDiscovery());
    } else if (mode == WifiTransferMode.send && state.isDiscovering) {
      unawaited(stopDiscovery());
    }
  }

  /// Starts hosting all locally downloaded songs over local Wi-Fi.
  Future<void> startSender({bool enableUdpDiscovery = true}) async {
    if (state.isStartingSender || state.isSending) return;
    if (kIsWeb) {
      state = state.copyWith(
        senderError:
            'Direct Wi-Fi transfer is available on Android, iOS, and Desktop builds.',
      );
      return;
    }

    final records = _recordsToShare();
    if (records.isEmpty) {
      state = state.copyWith(
        senderError: state.sendTransferAll
            ? 'You have no downloaded songs on this device yet. Download songs first or switch to Receive.'
            : 'Select at least one downloaded song to transfer, or switch to All Songs.',
      );
      return;
    }

    state = state.copyWith(
      isStartingSender: true,
      clearSenderError: true,
    );

    try {
      final session = await _sender.start(
        deviceName: _deviceName,
        enableUdpDiscovery: enableUdpDiscovery,
      );
      if (!mounted) {
        await _sender.stop();
        return;
      }
      if (session.trackCount == 0) {
        await _sender.stop();
        state = state.copyWith(
          isStartingSender: false,
          isSending: false,
          clearSenderSession: true,
          senderError: 'No valid downloaded audio files were found on disk.',
        );
        return;
      }
      state = state.copyWith(
        isStartingSender: false,
        isSending: true,
        senderSession: session,
        senderTelemetry: const WifiTransferSenderTelemetry(),
        clearSenderError: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isStartingSender: false,
        isSending: false,
        clearSenderSession: true,
        senderError: e is WifiTransferException
            ? e.message
            : 'Could not start Wi-Fi transfer server: $e',
      );
    }
  }

  Future<void> stopSender() async {
    await _sender.stop();
    if (!mounted) return;
    state = state.copyWith(
      isSending: false,
      isStartingSender: false,
      clearSenderSession: true,
      senderTelemetry: const WifiTransferSenderTelemetry(),
    );
  }

  Future<void> startDiscovery() async {
    if (kIsWeb || state.isDiscovering) return;
    state = state.copyWith(isDiscovering: true);
    await _receiver.startDiscovery((peers) {
      if (!mounted) return;
      state = state.copyWith(discoveredPeers: peers);
    });
  }

  Future<void> stopDiscovery() async {
    await _receiver.stopDiscovery();
    if (!mounted) return;
    state = state.copyWith(
      isDiscovering: false,
      discoveredPeers: const <WifiTransferPeer>[],
    );
  }

  /// Connects to a sender using `host`, `port`, and 6-digit `pin`, inspects its
  /// manifest, and pre-selects every song not yet downloaded on this device.
  Future<bool> connectToSender({
    required String host,
    required int port,
    required String pin,
  }) async {
    if (state.isConnecting || state.isReceiving) return false;
    final cleanHost = host.trim();
    final cleanPin = WifiTransferLinkCodec.normalizePin(pin);
    if (cleanHost.isEmpty || port < 1 || port > 65535) {
      state = state.copyWith(
        receiverError: 'Enter a valid Wi-Fi address (for example 192.168.1.42:54321).',
      );
      return false;
    }
    if (cleanPin.length != 6) {
      state = state.copyWith(
        receiverError: 'Enter the 6-digit pairing PIN from the sender device.',
      );
      return false;
    }

    state = state.copyWith(
      isConnecting: true,
      clearReceiverError: true,
      clearTransferProgress: true,
    );

    try {
      final manifest = await _receiver.fetchManifest(
        host: cleanHost,
        port: port,
        pin: cleanPin,
      );
      if (!mounted) return false;
      final dlCtrl = _readDownloadController();
      final alreadyIds = <String>{};
      final selectedIds = <String>{};
      for (final item in manifest.tracks) {
        final exists = WifiTransferReceiver.isAlreadyDownloadedLocally(
          item,
          dlCtrl.currentSnapshot,
          minValidBytes: dlCtrl.minValidFileBytes,
        );
        if (exists) {
          alreadyIds.add(item.trackId);
        } else {
          selectedIds.add(item.trackId);
        }
      }
      state = state.copyWith(
        isConnecting: false,
        connectedHost: cleanHost,
        connectedPort: port,
        connectedPin: cleanPin,
        manifest: manifest,
        alreadyDownloadedIds: alreadyIds,
        selectedTrackIds: selectedIds,
        clearReceiverError: true,
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isConnecting: false,
        receiverError:
            e is WifiTransferException ? e.message : 'Connection failed: $e',
      );
      return false;
    }
  }

  void disconnectReceiver() {
    cancelTransfer();
    state = state.copyWith(
      connectedHost: '',
      connectedPort: 0,
      connectedPin: '',
      clearManifest: true,
      alreadyDownloadedIds: const <String>{},
      selectedTrackIds: const <String>{},
      clearReceiverError: true,
      clearTransferProgress: true,
    );
  }

  void toggleTrackSelection(String trackId) {
    if (state.isReceiving) return;
    final next = Set<String>.from(state.selectedTrackIds);
    if (!next.remove(trackId)) {
      next.add(trackId);
    }
    state = state.copyWith(selectedTrackIds: next);
  }

  void selectAllNewTracks() {
    final m = state.manifest;
    if (m == null || state.isReceiving) return;
    final next = m.tracks
        .where((t) => !state.alreadyDownloadedIds.contains(t.trackId))
        .map((t) => t.trackId)
        .toSet();
    state = state.copyWith(selectedTrackIds: next);
  }

  void selectAllTracks() {
    final m = state.manifest;
    if (m == null || state.isReceiving) return;
    final next = m.tracks.map((t) => t.trackId).toSet();
    state = state.copyWith(selectedTrackIds: next);
  }

  void clearTrackSelection() {
    if (state.isReceiving) return;
    state = state.copyWith(selectedTrackIds: const <String>{});
  }

  void setOverwriteExisting(bool overwrite) {
    if (state.isReceiving) return;
    state = state.copyWith(overwriteExisting: overwrite);
  }

  /// Starts transferring all selected tracks directly into local Downloads.
  Future<WifiTransferProgressSnapshot?> startReceivingSelectedTracks() async {
    final m = state.manifest;
    if (m == null || state.isReceiving) return null;

    final chosen = m.tracks
        .where((t) => state.selectedTrackIds.contains(t.trackId))
        .toList(growable: false);
    if (chosen.isEmpty) {
      state = state.copyWith(
        receiverError: 'Select at least one song to transfer.',
      );
      return null;
    }

    final token = WifiTransferCancelToken();
    _activeCancelToken = token;
    state = state.copyWith(clearReceiverError: true);

    try {
      final dlCtrl = _readDownloadController();
      final result = await _receiver.transferTracks(
        host: state.connectedHost,
        port: state.connectedPort,
        pin: state.connectedPin,
        tracks: chosen,
        downloadController: dlCtrl,
        coverVault: _coverVault,
        lyricsClient: _lyricsClient,
        includeCovers: state.includeCovers,
        includeLyrics: state.includeLyrics,
        overwriteExisting: state.overwriteExisting,
        cancelToken: token,
        onProgress: (snap) {
          if (!mounted) return;
          state = state.copyWith(transferProgress: snap);
        },
      );
      if (!mounted) return result;
      // Re-evaluate already-downloaded IDs so a follow-up retry only picks up
      // remaining or failed items.
      final updatedAlready = <String>{};
      final updatedSelected = <String>{};
      for (final item in m.tracks) {
        final present = WifiTransferReceiver.isAlreadyDownloadedLocally(
          item,
          dlCtrl.currentSnapshot,
          minValidBytes: dlCtrl.minValidFileBytes,
        );
        if (present) {
          updatedAlready.add(item.trackId);
        } else if (state.selectedTrackIds.contains(item.trackId)) {
          updatedSelected.add(item.trackId);
        }
      }
      state = state.copyWith(
        transferProgress: result,
        alreadyDownloadedIds: updatedAlready,
        selectedTrackIds: updatedSelected,
      );
      return result;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        receiverError:
            e is WifiTransferException ? e.message : 'Transfer failed: $e',
      );
      return null;
    } finally {
      if (identical(_activeCancelToken, token)) {
        _activeCancelToken = null;
      }
    }
  }

  void cancelTransfer() {
    _activeCancelToken?.cancel();
  }

  @override
  void dispose() {
    _activeCancelToken?.cancel();
    unawaited(_sender.stop());
    unawaited(_receiver.stopDiscovery());
    super.dispose();
  }
}
