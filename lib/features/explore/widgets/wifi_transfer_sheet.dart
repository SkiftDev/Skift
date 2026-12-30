import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../shared/widgets/library_interactions.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/downloads/music_download_controller.dart';
import '../../../core/downloads/wifi_transfer_controller.dart';
import '../../../core/downloads/wifi_transfer_models.dart';
import '../../../core/downloads/wifi_transfer_service.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/classic_settings_icons.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import '../../../shared/widgets/qr_code_painter.dart';
import '../../../shared/widgets/track_artwork.dart';

// 1.8px monoline SVGs matching ClassicSettingsIcons stroke weight
const String _kClassicSearchSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="6.8"/><path d="m16.2 16.2 4 4"/></svg>';
const String _kClassicCloseSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m6 6 12 12M18 6 6 18"/></svg>';
const String _kClassicLockSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="4.8" y="10.5" width="14.4" height="9.5" rx="2.4"/><path d="M8.2 10.5V7.8a3.8 3.8 0 0 1 7.6 0v2.7"/></svg>';
const String _kClassicStopSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="6.5" y="6.5" width="11" height="11" rx="2.2"/></svg>';
const String _kClassicPaperPlaneSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M21 3 10 14"/><path d="M21 3 14.2 21 10 14 3 9.8 21 3Z"/></svg>';
const String _kClassicPaperPlaneDownSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3 21 14 10"/><path d="M3 21 9.8 3 14 10 21 14.2 3 21Z"/></svg>';
const String _kClassicQrScanSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4.5 8.5V6.5a2 2 0 0 1 2-2h2M15.5 4.5h2a2 2 0 0 1 2 2v2M19.5 15.5v2a2 2 0 0 1-2 2h-2M8.5 19.5h-2a2 2 0 0 1-2-2v-2M5.5 12h13"/></svg>';

/// Theme-adaptive minimalist studio & MinX-M3E palette for BiShare (Dark & Light).
class _BiSharePalette {
  const _BiSharePalette({
    required this.isDark,
    this.isMinxM3e = false,
    this.isExpressive = false,
    this.useExpressiveIcons = false,
    this.accent = const Color(0xFF92F0BF),
    this.onAccent = const Color(0xFF0B1712),
    required this.canvas,
    required this.cardFill,
    required this.inputFill,
    required this.toggleOnFill,
    required this.toggleOffFill,
    required this.tabTrackFill,
    required this.primaryBg,
    required this.primaryInk,
    required this.secondaryBg,
    required this.dockInactiveBg,
    required this.headerCircleBg,
    required this.ink,
    required this.inkSoft,
    required this.inkMuted,
    required this.inkDim,
    required this.border,
    required this.borderStrong,
    required this.borderSubtle,
    required this.divider,
    required this.meterTrack,
    required this.meterFillStart,
    required this.meterFillMid,
    required this.meterFillEnd,
    required this.meterStripe,
    required this.meterTip,
    required this.savedText,
    required this.dangerBg,
    required this.dangerInk,
    required this.dangerBorder,
  });

  final bool isDark;
  final bool isMinxM3e;
  final bool isExpressive;
  final bool useExpressiveIcons;
  final Color accent;
  final Color onAccent;
  final Color canvas;
  final Color cardFill;
  final Color inputFill;
  final Color toggleOnFill;
  final Color toggleOffFill;
  final Color tabTrackFill;
  final Color primaryBg;
  final Color primaryInk;
  final Color secondaryBg;
  final Color dockInactiveBg;
  final Color headerCircleBg;
  final Color ink;
  final Color inkSoft;
  final Color inkMuted;
  final Color inkDim;
  final Color border;
  final Color borderStrong;
  final Color borderSubtle;
  final Color divider;
  final Color meterTrack;
  final Color meterFillStart;
  final Color meterFillMid;
  final Color meterFillEnd;
  final Color meterStripe;
  final Color meterTip;
  final Color savedText;
  final Color dangerBg;
  final Color dangerInk;
  final Color dangerBorder;

  factory _BiSharePalette.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.tokens;

    if (tokens.isMinxM3e) {
      final expressive = MinxPalette.isExpressive(context);
      final useExpressiveIcons = MinxPalette.useExpressiveIcons(context);
      final s = tokens.minxM3eColorScheme;
      final solidCanvas = expressive
          ? Color(isDark ? s.darkCanvas : s.lightCanvas)
          : (isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7));
      final accent = expressive
          ? MinxPalette.expressivePrimary(context)
          : (isDark ? const Color(0xFF92F0BF) : const Color(0xFF1D9A61));
      final onAccent = expressive
          ? Color(isDark ? s.darkOnAccent : s.lightOnAccent)
          : (isDark ? const Color(0xFF0B1712) : Colors.white);
      return _BiSharePalette(
        isDark: isDark,
        isMinxM3e: true,
        isExpressive: expressive,
        useExpressiveIcons: useExpressiveIcons,
        accent: accent,
        onAccent: onAccent,
        canvas: solidCanvas,
        cardFill: MinxPalette.groupedSurface(context),
        inputFill: isDark
            ? (expressive
                ? Color(s.darkSurface)
                : const Color(0xFF1C1C1E))
            : (expressive
                ? Color(s.lightSurfaceHigh)
                : const Color(0xFFE9E9EE)),
        toggleOnFill: MinxPalette.elevatedFill(context),
        toggleOffFill: isDark
            ? Colors.white.withAlpha(8)
            : Colors.black.withAlpha(6),
        tabTrackFill: isDark
            ? Colors.black.withAlpha(expressive ? 76 : 110)
            : Colors.black.withAlpha(12),
        primaryBg: accent,
        primaryInk: onAccent,
        secondaryBg: MinxPalette.elevatedFill(context),
        dockInactiveBg: MinxPalette.elevatedFill(context),
        headerCircleBg: MinxPalette.glassFill(context),
        ink: MinxPalette.label(context),
        inkSoft: MinxPalette.label(context).withAlpha(215),
        inkMuted: MinxPalette.secondaryLabel(context),
        inkDim: MinxPalette.tertiaryLabel(context),
        border: MinxPalette.glassBorder(context),
        borderStrong: MinxPalette.glassBorder(context, active: expressive),
        borderSubtle: MinxPalette.separator(context).withAlpha(110),
        divider: MinxPalette.separator(context).withAlpha(130),
        meterTrack: MinxPalette.elevatedFill(context),
        meterFillStart: expressive
            ? accent.withAlpha(175)
            : (isDark ? const Color(0xFF7D8088) : const Color(0xFF6C6C70)),
        meterFillMid: expressive
            ? accent.withAlpha(220)
            : (isDark ? const Color(0xFFB8BBC2) : const Color(0xFF3A3A3C)),
        meterFillEnd: accent,
        meterStripe: Colors.white,
        meterTip: accent,
        savedText: MinxPalette.signalGreen(context),
        dangerBg: isDark ? const Color(0xFF2A1518) : const Color(0xFFFEF2F2),
        dangerInk: isDark
            ? MinxPalette.accentRedDark
            : MinxPalette.accentRedLight,
        dangerBorder: (isDark
                ? MinxPalette.accentRedDark
                : MinxPalette.accentRedLight)
            .withAlpha(115),
      );
    }

    if (isDark) {
      final lowGrayCard =
          Color.lerp(tokens.canvas, tokens.surface, 0.42) ?? tokens.surface;
      return _BiSharePalette(
        isDark: true,
        accent: Colors.white,
        onAccent: const Color(0xFF0E1014),
        canvas: tokens.canvas,
        cardFill: lowGrayCard,
        inputFill: Colors.white.withAlpha(8),
        toggleOnFill: Colors.white.withAlpha(11),
        toggleOffFill: Colors.white.withAlpha(4),
        tabTrackFill: Colors.black.withAlpha(68),
        primaryBg: Colors.white,
        primaryInk: const Color(0xFF0E1014),
        secondaryBg: const Color(0xFF262932),
        dockInactiveBg: const Color(0xFF1A1C22),
        headerCircleBg: Colors.white.withAlpha(18),
        ink: const Color(0xFFE6E8EC),
        inkSoft: Colors.white.withAlpha(205),
        inkMuted: Colors.white.withAlpha(150),
        inkDim: Colors.white.withAlpha(105),
        border: Colors.white.withAlpha(22),
        borderStrong: Colors.white.withAlpha(44),
        borderSubtle: Colors.white.withAlpha(14),
        divider: Colors.white.withAlpha(15),
        meterTrack: const Color(0xFF171920),
        meterFillStart: const Color(0xFF838894),
        meterFillMid: const Color(0xFFB8BDC7),
        meterFillEnd: const Color(0xFFD2D5DC),
        meterStripe: const Color(0xFFE8EBF0),
        meterTip: const Color(0xFFE6E8EC),
        savedText: const Color(0xFF86EFAC),
        dangerBg: const Color(0xFF241618),
        dangerInk: const Color(0xFFD99B9B),
        dangerBorder: const Color(0xFFD99B9B).withAlpha(110),
      );
    }

    final cleanLightCard =
        Color.lerp(tokens.canvas, tokens.surface, 0.85) ?? Colors.white;
    return _BiSharePalette(
      isDark: false,
      accent: const Color(0xFF14161B),
      onAccent: Colors.white,
      canvas: tokens.canvas,
      cardFill: cleanLightCard,
      inputFill: Colors.black.withAlpha(8),
      toggleOnFill: Colors.black.withAlpha(12),
      toggleOffFill: Colors.black.withAlpha(5),
      tabTrackFill: Colors.black.withAlpha(12),
      primaryBg: const Color(0xFF2B2E36),
      primaryInk: Colors.white,
      secondaryBg: const Color(0xFFE5E7EC),
      dockInactiveBg: const Color(0xFFEAECEF),
      headerCircleBg: Colors.black.withAlpha(10),
      ink: const Color(0xFF14161B),
      inkSoft: const Color(0xFF2E323C),
      inkMuted: const Color(0xFF636874),
      inkDim: const Color(0xFF8C919E),
      border: Colors.black.withAlpha(22),
      borderStrong: Colors.black.withAlpha(42),
      borderSubtle: Colors.black.withAlpha(12),
      divider: Colors.black.withAlpha(14),
      meterTrack: const Color(0xFFE3E5EB),
      meterFillStart: const Color(0xFF6D7280),
      meterFillMid: const Color(0xFF454954),
      meterFillEnd: const Color(0xFF2B2E36),
      meterStripe: const Color(0xFFFFFFFF),
      meterTip: const Color(0xFF1E2026),
      savedText: const Color(0xFF15803D),
      dangerBg: const Color(0xFFFEF2F2),
      dangerInk: const Color(0xFFB91C1C),
      dangerBorder: const Color(0xFFFCA5A5),
    );
  }
}

/// Audio quality filter tiers for both Send and Receive song lists.
enum _TransferQualityFilter {
  all('All'),
  flac('Lossless FLAC'),
  hiRes('Hi-Res'),
  hqCompressed('OPUS / AAC');

  const _TransferQualityFilter(this.label);
  final String label;
}

/// Active tab inside the Downloaded Songs folder.
enum _FolderTab {
  allSongs,
  selectedSongs,
  qrPairing,
}

/// Theme-adaptive BiShare Direct Wi-Fi Audio Transfer sheet.
class WifiTransferSheet extends ConsumerStatefulWidget {
  const WifiTransferSheet({
    this.initialMode,
    super.key,
  });

  final WifiTransferMode? initialMode;

  static Future<void> show(
    BuildContext context, {
    WifiTransferMode? initialMode,
  }) {
    HapticFeedback.selectionClick();
    return Navigator.of(context, rootNavigator: true).push<void>(
      LibraryInteractions.route(
        context,
        (_, __, ___) => WifiTransferSheet(initialMode: initialMode),
        fullscreenDialog: true,
      ) ?? PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 190),
        pageBuilder: (_, __, ___) =>
            WifiTransferSheet(initialMode: initialMode),
        transitionsBuilder: (_, anim, __, child) {
          final curved = CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutExpo,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.03),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  ConsumerState<WifiTransferSheet> createState() => _WifiTransferSheetState();
}

class _WifiTransferSheetState extends ConsumerState<WifiTransferSheet> {
  final TextEditingController _searchOrEndpointController =
      TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final FocusNode _pinFocusNode = FocusNode();

  bool _copiedLink = false;
  bool _copiedPin = false;
  bool _isScanningQr = false;
  bool _isRefreshing = false;
  bool _showMinxQualityFilter = false;
  double _refreshTurns = 0.0;
  String? _scanFeedback;
  _FolderTab _sendTab = _FolderTab.allSongs;
  _FolderTab _receiveTab = _FolderTab.allSongs;
  _TransferQualityFilter _qualityFilter = _TransferQualityFilter.all;
  String _sendSearchQuery = '';
  String _receiveSearchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = ref.read(wifiTransferProvider.notifier);
      final dlState = ref.read(musicDownloadProvider);
      final targetMode = widget.initialMode ??
          (dlState.downloads.isEmpty
              ? WifiTransferMode.receive
              : WifiTransferMode.send);
      ctrl.setMode(targetMode);
      if (targetMode == WifiTransferMode.receive) {
        unawaited(ctrl.startDiscovery());
      }
    });
  }

  @override
  void dispose() {
    _searchOrEndpointController.dispose();
    _pinController.dispose();
    _pinFocusNode.dispose();
    super.dispose();
  }

  Future<void> _copyText(String text, {required bool isPin}) async {
    await Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    if (!mounted) return;
    setState(() {
      if (isPin) {
        _copiedPin = true;
      } else {
        _copiedLink = true;
      }
    });
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        if (isPin) {
          _copiedPin = false;
        } else {
          _copiedLink = false;
        }
      });
    });
  }

  Future<void> _pasteTransferLink() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = clip?.text?.trim() ?? '';
    if (raw.isEmpty || !mounted) return;
    final parsed = WifiTransferLinkCodec.parseInput(raw);
    if (parsed != null) {
      _searchOrEndpointController.text = '${parsed.host}:${parsed.port}';
      if (parsed.pin.isNotEmpty) {
        _pinController.text = WifiTransferLinkCodec.formatPinDisplay(parsed.pin);
      }
      HapticFeedback.mediumImpact();
      setState(() {});
      if (parsed.pin.length == 6) {
        await _connectManual();
      } else {
        _pinFocusNode.requestFocus();
      }
    } else {
      _searchOrEndpointController.text = raw;
      setState(() {});
    }
  }

  Future<void> _connectManual() async {
    FocusScope.of(context).unfocus();
    final rawEndpoint = _searchOrEndpointController.text.trim();
    final parsed = WifiTransferLinkCodec.parseInput(rawEndpoint);
    if (parsed == null) {
      await ref.read(wifiTransferProvider.notifier).connectToSender(
            host: '',
            port: 0,
            pin: _pinController.text,
          );
      return;
    }
    final pin = parsed.pin.isNotEmpty ? parsed.pin : _pinController.text;
    await ref.read(wifiTransferProvider.notifier).connectToSender(
          host: parsed.host,
          port: parsed.port,
          pin: pin,
        );
  }

  void _selectDiscoveredPeer(WifiTransferPeer peer) {
    HapticFeedback.mediumImpact();
    _searchOrEndpointController.text = peer.endpointLabel;
    setState(() {});
    _pinFocusNode.requestFocus();
  }

  void _switchMode(WifiTransferMode target) {
    final current = ref.read(wifiTransferProvider);
    if (current.isReceiving || current.mode == target) return;
    HapticFeedback.selectionClick();
    _searchOrEndpointController.clear();
    setState(() {
      _isScanningQr = false;
      _scanFeedback = null;
      _sendSearchQuery = '';
      _receiveSearchQuery = '';
      _qualityFilter = _TransferQualityFilter.all;
    });
    ref.read(wifiTransferProvider.notifier).setMode(target);
  }

  Future<void> _handleScannedQrPayload(String rawValue) async {
    final parsed = WifiTransferLinkCodec.parseInput(rawValue);
    if (parsed == null) {
      if (!mounted) return;
      setState(() => _scanFeedback = 'Not a BiShare QR — point at sender QR');
      return;
    }

    HapticFeedback.heavyImpact();
    _searchOrEndpointController.text = '${parsed.host}:${parsed.port}';
    if (parsed.pin.isNotEmpty) {
      _pinController.text = WifiTransferLinkCodec.formatPinDisplay(parsed.pin);
    }
    if (!mounted) return;
    setState(() {
      _isScanningQr = false;
      _scanFeedback = null;
    });

    if (parsed.pin.length == 6) {
      await ref.read(wifiTransferProvider.notifier).connectToSender(
            host: parsed.host,
            port: parsed.port,
            pin: parsed.pin,
          );
    } else {
      _pinFocusNode.requestFocus();
    }
  }

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;
    final transfer = ref.read(wifiTransferProvider);
    if (transfer.isReceiving ||
        transfer.isStartingSender ||
        transfer.isConnecting) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _isRefreshing = true;
      _refreshTurns += 1.0;
      _scanFeedback = null;
    });

    try {
      final ctrl = ref.read(wifiTransferProvider.notifier);
      if (transfer.mode == WifiTransferMode.send) {
        if (transfer.isSending) {
          await ctrl.stopSender();
          await ctrl.startSender();
        } else {
          await ref
              .read(musicDownloadProvider.notifier)
              .ensureDownloadsDirectory();
        }
      } else {
        if (transfer.hasConnectedManifest) {
          await ctrl.connectToSender(
            host: transfer.connectedHost,
            port: transfer.connectedPort,
            pin: transfer.connectedPin,
          );
        } else {
          await ctrl.stopDiscovery();
          await ctrl.startDiscovery();
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  String _compactQrPayload(WifiSenderSessionInfo session) {
    final shortName = session.deviceName.length > 22
        ? session.deviceName.substring(0, 22).trim()
        : session.deviceName;
    return WifiTransferLinkCodec.encodeLink(
      host: session.primaryHost,
      port: session.port,
      pin: session.pin,
      deviceName: shortName,
    );
  }

  static bool _matchesQuality({
    required _TransferQualityFilter filter,
    required bool isLossless,
    required String formatLabel,
    required String filePathOrExt,
  }) {
    final fmt = formatLabel.toLowerCase();
    final ext = filePathOrExt.toLowerCase();
    final lossless = isLossless ||
        ext.endsWith('.flac') ||
        ext == 'flac' ||
        fmt.contains('flac') ||
        fmt.contains('lossless');
    final hiRes = fmt.contains('24-bit') ||
        fmt.contains('24bit') ||
        fmt.contains('96 khz') ||
        fmt.contains('192 khz') ||
        fmt.contains('hi-res') ||
        fmt.contains('hires');

    return switch (filter) {
      _TransferQualityFilter.all => true,
      _TransferQualityFilter.flac => lossless,
      _TransferQualityFilter.hiRes => hiRes,
      _TransferQualityFilter.hqCompressed => !lossless,
    };
  }

  static String _qualityTag({
    required bool isLossless,
    required String formatLabel,
    required String fallbackExt,
  }) {
    final fmt = formatLabel.toLowerCase();
    if (fmt.contains('24-bit') ||
        fmt.contains('96 khz') ||
        fmt.contains('192 khz') ||
        fmt.contains('hi-res')) {
      return 'HI-RES';
    }
    if (isLossless || fmt.contains('flac')) return 'FLAC';
    if (fmt.contains('opus')) return 'OPUS';
    if (fmt.contains('aac') || fmt.contains('m4a')) return 'AAC';
    if (fmt.contains('mp3')) return 'MP3';
    return fallbackExt.toUpperCase();
  }

  static String _plural(int count, String singular, String plural) =>
      count == 1 ? '$count $singular' : '$count $plural';

  static String _extFromPath(String path) {
    final dot = path.lastIndexOf('.');
    if (dot > 0 && dot < path.length - 1) {
      return path.substring(dot + 1).toUpperCase();
    }
    return 'M4A';
  }

  @override
  Widget build(BuildContext context) {
    final p = _BiSharePalette.of(context);
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    final transfer = ref.watch(wifiTransferProvider);
    final downloadState = ref.watch(musicDownloadProvider);
    final isSend = transfer.mode == WifiTransferMode.send;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.canvas,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(
                context: context,
                p: p,
                reduceMotion: reduceMotion,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                child: _buildSearchPill(
                  context: context,
                  p: p,
                  transfer: transfer,
                  reduceMotion: reduceMotion,
                ),
              ),

              // Downloaded Songs / Receive Folder aligned to 16px margins
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _FullWidthFolder(
                    p: p,
                    child: isSend
                        ? _buildSendFolderContent(
                            context: context,
                            p: p,
                            transfer: transfer,
                            downloadState: downloadState,
                            reduceMotion: reduceMotion,
                          )
                        : _buildReceiveFolderContent(
                            context: context,
                            p: p,
                            transfer: transfer,
                            reduceMotion: reduceMotion,
                          ),
                  ),
                ),
              ),

              // Lower compact action & percentage meter deck
              Divider(height: 1, color: p.divider),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if ((isSend && transfer.senderError != null) ||
                        (!isSend && transfer.receiverError != null)) ...[
                      _ErrorBanner(
                        p: p,
                        message: isSend
                            ? transfer.senderError!
                            : transfer.receiverError!,
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (isSend || transfer.hasConnectedManifest) ...[
                      _buildIncludeExtrasRow(
                        context: context,
                        p: p,
                        transfer: transfer,
                        reduceMotion: reduceMotion,
                      ),
                      const SizedBox(height: 10),
                    ],
                    _buildPrimaryActionStrip(
                      context: context,
                      p: p,
                      transfer: transfer,
                      downloadState: downloadState,
                      reduceMotion: reduceMotion,
                    ),
                    if (transfer.isSending || transfer.isReceiving) ...[
                      const SizedBox(height: 8),
                      _buildPercentageMeterCard(
                        context: context,
                        p: p,
                        transfer: transfer,
                        downloadState: downloadState,
                        reduceMotion: reduceMotion,
                      ),
                    ],
                  ],
                ),
              ),

              // Bottom 3-circle Skift Classic dock
              _buildBottomCircleDock(
                context: context,
                p: p,
                transfer: transfer,
                downloadState: downloadState,
                reduceMotion: reduceMotion,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TOP HEADER
  // ---------------------------------------------------------------------------

  Widget _buildHeader({
    required BuildContext context,
    required _BiSharePalette p,
    required bool reduceMotion,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          ClassicSettingsIcons.build(
            ClassicSettingsIcons.biShare,
            context: context,
            size: 26,
            color: p.accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'BiShare',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Urbanist',
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: p.ink,
                letterSpacing: -0.4,
              ),
            ),
          ),
          _SpringTap(
            key: const Key('wifi_transfer_refresh_btn'),
            reduceMotion: reduceMotion,
            onTap: _handleRefresh,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: AnimatedRotation(
                turns: reduceMotion ? 0.0 : _refreshTurns,
                duration: const Duration(milliseconds: 480),
                curve: Curves.easeOutCubic,
                child: ClassicSettingsIcons.build(
                  ClassicSettingsIcons.syncArrows,
                  context: context,
                  size: 21,
                  color: p.ink,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _SpringTap(
            key: const Key('wifi_transfer_close_btn'),
            reduceMotion: reduceMotion,
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).pop();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
              child: ClassicSettingsIcons.build(
                _kClassicCloseSvg,
                context: context,
                size: 21,
                color: p.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SEAMLESS SEARCH / ENDPOINT PILL
  // ---------------------------------------------------------------------------

  Widget _buildSearchPill({
    required BuildContext context,
    required _BiSharePalette p,
    required WifiTransferState transfer,
    required bool reduceMotion,
  }) {
    final isSend = transfer.mode == WifiTransferMode.send;
    final hasManifest = transfer.hasConnectedManifest;
    final isEndpointMode = !isSend && !hasManifest;

    final hint = isSend
        ? 'Search downloads'
        : (hasManifest
            ? 'Filter ${_plural(transfer.manifest!.tracks.length, 'song', 'songs')}...'
            : 'Sender IP:Port or paste link...');

    final actionSvg = isEndpointMode
        ? ClassicSettingsIcons.copySheets
        : (_searchOrEndpointController.text.isNotEmpty
            ? _kClassicCloseSvg
            : ClassicSettingsIcons.slidersHorizontal);

    return Container(
      width: double.infinity,
      height: 46,
      padding: const EdgeInsets.fromLTRB(14, 3, 10, 3),
      decoration: BoxDecoration(
        color: p.inputFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: p.borderSubtle,
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          if (!isEndpointMode) ...[
            ClassicSettingsIcons.build(
              _kClassicSearchSvg,
              context: context,
              size: 17,
              color: p.inkSoft,
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: TextField(
              key: isEndpointMode
                  ? const Key('wifi_transfer_endpoint_input')
                  : const Key('wifi_transfer_search_input'),
              controller: _searchOrEndpointController,
              keyboardType:
                  isEndpointMode ? TextInputType.url : TextInputType.text,
              textInputAction:
                  isEndpointMode ? TextInputAction.next : TextInputAction.search,
              onChanged: (val) {
                if (isSend) {
                  setState(() => _sendSearchQuery = val);
                } else if (hasManifest) {
                  setState(() => _receiveSearchQuery = val);
                }
              },
              style: TextStyle(
                fontFamily: 'Urbanist',
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: p.ink,
              ),
              cursorColor: p.ink,
              decoration: InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                isCollapsed: true,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                hintText: hint,
                hintStyle: TextStyle(
                  fontFamily: 'Urbanist',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                  color: p.inkMuted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _SpringTap(
            key: isEndpointMode
                ? const Key('wifi_transfer_paste_link_btn')
                : const Key('wifi_transfer_filter_toggle_btn'),
            reduceMotion: reduceMotion,
            onTap: () {
              if (isEndpointMode) {
                _pasteTransferLink();
              } else if (_searchOrEndpointController.text.isNotEmpty) {
                HapticFeedback.selectionClick();
                _searchOrEndpointController.clear();
                setState(() {
                  _sendSearchQuery = '';
                  _receiveSearchQuery = '';
                });
              } else if (isSend &&
                  transfer.isSending &&
                  transfer.senderSession != null) {
                _copyText(transfer.senderSession!.transferLink, isPin: false);
              } else {
                HapticFeedback.selectionClick();
                setState(() => _showMinxQualityFilter = !_showMinxQualityFilter);
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: ClassicSettingsIcons.build(
                actionSvg,
                context: context,
                size: 19,
                color: (_showMinxQualityFilter ||
                        _qualityFilter != _TransferQualityFilter.all)
                    ? p.accent
                    : p.inkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SEND FOLDER CONTENT
  // ---------------------------------------------------------------------------

  Widget _buildSendFolderContent({
    required BuildContext context,
    required _BiSharePalette p,
    required WifiTransferState transfer,
    required MusicDownloadState downloadState,
    required bool reduceMotion,
  }) {
    final ctrl = ref.read(wifiTransferProvider.notifier);
    final allRecords = downloadState.sortedRecords;
    final losslessCount = allRecords
        .where(
          (r) => _matchesQuality(
            filter: _TransferQualityFilter.flac,
            isLossless: r.isLossless,
            formatLabel: r.formatLabel,
            filePathOrExt: r.filePath,
          ),
        )
        .length;
    final hiResCount = allRecords
        .where(
          (r) => _matchesQuality(
            filter: _TransferQualityFilter.hiRes,
            isLossless: r.isLossless,
            formatLabel: r.formatLabel,
            filePathOrExt: r.filePath,
          ),
        )
        .length;
    final compressedCount = allRecords.length - losslessCount;
    final session = transfer.senderSession;

    final effectiveTab =
        (!transfer.isSending && _sendTab == _FolderTab.qrPairing)
            ? (transfer.sendTransferAll
                ? _FolderTab.allSongs
                : _FolderTab.selectedSongs)
            : _sendTab;

    final q = _sendSearchQuery.trim().toLowerCase();
    final filtered = allRecords.where((r) {
      if (!_matchesQuality(
        filter: _qualityFilter,
        isLossless: r.isLossless,
        formatLabel: r.formatLabel,
        filePathOrExt: r.filePath,
      )) {
        return false;
      }
      if (q.isNotEmpty &&
          !r.title.toLowerCase().contains(q) &&
          !r.artist.toLowerCase().contains(q) &&
          !r.album.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList(growable: false);

    final selectedCount = transfer.sendTransferAll
        ? allRecords.length
        : allRecords
            .where((r) => transfer.sendSelectedTrackIds.contains(r.trackId))
            .length;

    Widget buildMinxUnderlineTab({
      required Key key,
      required String label,
      String? countText,
      required bool selected,
      bool accentCount = false,
      required VoidCallback onTap,
    }) {
      return GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(right: 22),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 15,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? p.ink : p.inkMuted,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (countText != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          countText,
                          style: TextStyle(
                            fontFamily: 'Urbanist',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: accentCount ? p.accent : p.inkMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                AnimatedContainer(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: selected ? p.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            buildMinxUnderlineTab(
              key: const Key('wifi_folder_tab_all'),
              label: 'All songs',
              countText: '${allRecords.length}',
              selected: effectiveTab == _FolderTab.allSongs,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _sendTab = _FolderTab.allSongs);
                if (!transfer.isSending) {
                  ctrl.setSendTransferAll(true);
                }
              },
            ),
            buildMinxUnderlineTab(
              key: const Key('wifi_folder_tab_selected'),
              label: 'Selected',
              countText: '$selectedCount',
              accentCount: selectedCount > 0,
              selected: effectiveTab == _FolderTab.selectedSongs,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _sendTab = _FolderTab.selectedSongs);
                if (!transfer.isSending) {
                  ctrl.setSendTransferAll(false);
                }
              },
            ),
            if (transfer.isSending && session != null)
              buildMinxUnderlineTab(
                key: const Key('wifi_folder_tab_qr'),
                label: 'QR & PIN',
                selected: effectiveTab == _FolderTab.qrPairing,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _sendTab = _FolderTab.qrPairing);
                },
              ),
            const Spacer(),
            _SpringTap(
              reduceMotion: reduceMotion,
              onTap: () {
                HapticFeedback.selectionClick();
                if (!transfer.isSending &&
                    !transfer.sendTransferAll &&
                    filtered.isNotEmpty) {
                  final filteredIds = filtered.map((e) => e.trackId).toSet();
                  final allFilteredSelected = filteredIds.every(
                    transfer.sendSelectedTrackIds.contains,
                  );
                  if (allFilteredSelected) {
                    final remaining =
                        Set<String>.from(transfer.sendSelectedTrackIds)
                          ..removeAll(filteredIds);
                    ctrl.selectSendTrackIds(remaining);
                  } else {
                    ctrl.selectSendTrackIds(
                      <String>{
                        ...transfer.sendSelectedTrackIds,
                        ...filteredIds,
                      },
                    );
                  }
                } else {
                  setState(
                    () => _showMinxQualityFilter = !_showMinxQualityFilter,
                  );
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
                child: Icon(
                  Icons.sort_rounded,
                  size: 21,
                  color: p.inkSoft,
                ),
              ),
            ),
          ],
        ),
        Divider(height: 1, color: p.divider),
        if (effectiveTab != _FolderTab.qrPairing &&
            (_showMinxQualityFilter ||
                _qualityFilter != _TransferQualityFilter.all)) ...[
          const SizedBox(height: 10),
          _QualityFilterBar(
            p: p,
            active: _qualityFilter,
            counts: <_TransferQualityFilter, int>{
              _TransferQualityFilter.all: allRecords.length,
              _TransferQualityFilter.flac: losslessCount,
              _TransferQualityFilter.hiRes: hiResCount,
              _TransferQualityFilter.hqCompressed: compressedCount,
            },
            onSelected: (f) {
              HapticFeedback.selectionClick();
              setState(() => _qualityFilter = f);
            },
          ),
        ],
        const SizedBox(height: 10),

        Expanded(
          child: (effectiveTab == _FolderTab.qrPairing &&
                  transfer.isSending &&
                  session != null)
              ? _buildLiveQrPairingBody(
                  context: context,
                  p: p,
                  session: session,
                  reduceMotion: reduceMotion,
                )
              : _buildSendSongList(
                  context: context,
                  p: p,
                  transfer: transfer,
                  allRecords: allRecords,
                  filtered: filtered,
                  isSelectionTab: effectiveTab == _FolderTab.selectedSongs,
                ),
        ),
      ],
    );
  }

  Widget _buildSendSongList({
    required BuildContext context,
    required _BiSharePalette p,
    required WifiTransferState transfer,
    required List<DownloadedTrackRecord> allRecords,
    required List<DownloadedTrackRecord> filtered,
    required bool isSelectionTab,
  }) {
    final ctrl = ref.read(wifiTransferProvider.notifier);

    if (filtered.isEmpty) {
      return SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
          child: Text(
            allRecords.isEmpty
                ? 'No downloaded songs on this device yet.\nTap Receive below to pull songs over Wi-Fi.'
                : 'No songs match the current filter.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Urbanist',
              fontSize: 13.5,
              color: p.inkMuted,
              height: 1.45,
            ),
          ),
        ),
      );
    }

    return ScrollConfiguration(
      behavior: const SkiftScrollBehavior(),
      child: ListView.separated(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 12),
        itemCount: filtered.length,
        separatorBuilder: (_, __) => const SizedBox(height: 14),
        itemBuilder: (context, idx) {
          final rec = filtered[idx];
          final isPicked = transfer.sendTransferAll ||
              transfer.sendSelectedTrackIds.contains(rec.trackId);
          final ext = _extFromPath(rec.filePath);
          final tag = _qualityTag(
            isLossless: rec.isLossless,
            formatLabel: rec.formatLabel,
            fallbackExt: ext,
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: transfer.isSending
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    setState(() => _sendTab = _FolderTab.selectedSongs);
                    ctrl.toggleSendTrackSelection(rec.trackId);
                  },
            child: Row(
              children: [
                TrackArtwork(
                  imageUrl: rec.artworkUrl,
                  localPath: rec.localCoverPath,
                  seed: rec.trackId.hashCode,
                  size: 54,
                  radius: 11,
                  fallbackVideoId: rec.videoId,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.musicTitle(rec.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: isPicked ? p.accent : p.ink,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.musicArtist(rec.artist),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: p.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$tag · ${formatTransferBytes(rec.sizeBytes)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: p.inkDim,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isPicked ? p.accent : Colors.transparent,
                    border: Border.all(
                      color: isPicked ? p.accent : p.inkDim,
                      width: 1.6,
                    ),
                  ),
                  child: isPicked
                      ? Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: p.onAccent,
                        )
                      : null,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildLiveQrPairingBody({
    required BuildContext context,
    required _BiSharePalette p,
    required WifiSenderSessionInfo session,
    required bool reduceMotion,
  }) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        children: [
          _SpringTap(
            key: const Key('wifi_transfer_pin_display'),
            reduceMotion: reduceMotion,
            onTap: () => _copyText(session.pin, isPin: true),
            child: Column(
              children: [
                Text(
                  _copiedPin ? 'PIN COPIED TO CLIPBOARD' : '6-DIGIT PAIRING PIN',
                  style: TextStyle(
                    fontFamily: 'Urbanist',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.3,
                    color: p.inkMuted,
                  ),
                ),
                const SizedBox(height: 8),
                _PinTileRow(p: p, pin: session.pin),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: p.border, width: 0.8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(p.isDark ? 90 : 24),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: SkiftQrCodeView(
              key: const Key('wifi_transfer_qr_view'),
              data: _compactQrPayload(session),
              size: 152,
              showCenterBadge: true,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ClassicSettingsIcons.build(
                ClassicSettingsIcons.wifi,
                context: context,
                size: 16,
                color: p.inkMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${session.primaryHost}:${session.port}',
                  style: TextStyle(
                    fontFamily: 'Urbanist',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              _SpringTap(
                key: const Key('wifi_transfer_copy_link_btn'),
                reduceMotion: reduceMotion,
                onTap: () => _copyText(session.transferLink, isPin: false),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: p.toggleOnFill,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.borderStrong, width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClassicSettingsIcons.build(
                        _copiedLink
                            ? ClassicSettingsIcons.checkMark
                            : ClassicSettingsIcons.chainLink,
                        context: context,
                        size: 13,
                        color: p.ink,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _copiedLink ? 'Copied' : 'Copy Link',
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // RECEIVE FOLDER CONTENT
  // ---------------------------------------------------------------------------

  Widget _buildReceiveFolderContent({
    required BuildContext context,
    required _BiSharePalette p,
    required WifiTransferState transfer,
    required bool reduceMotion,
  }) {
    final manifest = transfer.manifest;
    final ctrl = ref.read(wifiTransferProvider.notifier);

    if (manifest == null) {
      if (_isScanningQr) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Scan BiShare QR',
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                      letterSpacing: -0.25,
                    ),
                  ),
                ),
                _SpringTap(
                  key: const Key('wifi_transfer_close_scanner_btn'),
                  reduceMotion: reduceMotion,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _isScanningQr = false;
                      _scanFeedback = null;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.toggleOnFill,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.borderStrong, width: 0.8),
                    ),
                    child: Text(
                      'Done',
                      style: TextStyle(
                        fontFamily: 'Urbanist',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _InlineDirectQrScanner(
                key: const Key('wifi_transfer_inline_scanner'),
                p: p,
                feedbackMessage: _scanFeedback,
                onQrDetected: _handleScannedQrPayload,
              ),
            ),
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Nearby Devices',
                  style: TextStyle(
                    fontFamily: 'Urbanist',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                    letterSpacing: -0.25,
                  ),
                ),
              ),
              if (transfer.isDiscovering)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: p.inkSoft,
                  ),
                )
              else
                ClassicSettingsIcons.build(
                  ClassicSettingsIcons.wifi,
                  context: context,
                  size: 20,
                  color: p.inkSoft,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (transfer.discoveredPeers.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 14,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: p.toggleOnFill,
                              border: Border.all(color: p.border),
                            ),
                            child: Center(
                              child: ClassicSettingsIcons.build(
                                ClassicSettingsIcons.wifi,
                                context: context,
                                size: 22,
                                color: p.ink,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Scanning local Wi-Fi...',
                            style: TextStyle(
                              fontFamily: 'Urbanist',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: p.ink,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Start BiShare on the sender device to appear automatically, scan its QR code, or enter its IP:Port and 6-digit PIN.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Urbanist',
                              fontSize: 12.5,
                              color: p.inkMuted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (var i = 0; i < transfer.discoveredPeers.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _SpringTap(
                            key: Key(
                              'wifi_peer_${transfer.discoveredPeers[i].sessionId}',
                            ),
                            reduceMotion: reduceMotion,
                            onTap: () => _selectDiscoveredPeer(
                              transfer.discoveredPeers[i],
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color: _searchOrEndpointController.text.trim() ==
                                        transfer.discoveredPeers[i].endpointLabel
                                    ? p.secondaryBg
                                    : p.toggleOffFill,
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color: _searchOrEndpointController.text
                                              .trim() ==
                                          transfer
                                              .discoveredPeers[i].endpointLabel
                                      ? p.borderStrong
                                      : p.border,
                                  width: 0.9,
                                ),
                              ),
                              child: Row(
                                children: [
                                  ClassicSettingsIcons.build(
                                    ClassicSettingsIcons.phone,
                                    context: context,
                                    size: 18,
                                    color: p.ink,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      transfer.discoveredPeers[i].deviceName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Urbanist',
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: p.ink,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${_plural(transfer.discoveredPeers[i].trackCount, 'song', 'songs')} · ${transfer.discoveredPeers[i].formattedSize}',
                                    style: TextStyle(
                                      fontFamily: 'Urbanist',
                                      fontSize: 12,
                                      color: p.inkMuted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  const SizedBox(height: 12),

                  // Seamless 6-digit PIN field
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: p.inputFill,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: p.border, width: 0.85),
                    ),
                    child: Row(
                      children: [
                        ClassicSettingsIcons.build(
                          _kClassicLockSvg,
                          context: context,
                          size: 17,
                          color: p.inkMuted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            key: const Key('wifi_transfer_pin_input'),
                            controller: _pinController,
                            focusNode: _pinFocusNode,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            maxLength: 7,
                            onSubmitted: (_) => _connectManual(),
                            style: TextStyle(
                              fontFamily: 'Urbanist',
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 3.0,
                              color: p.ink,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                            cursorColor: p.ink,
                            onChanged: (raw) {
                              final formatted =
                                  WifiTransferLinkCodec.formatPinDisplay(raw);
                              if (formatted != raw) {
                                _pinController.value = TextEditingValue(
                                  text: formatted,
                                  selection: TextSelection.collapsed(
                                    offset: formatted.length,
                                  ),
                                );
                              }
                            },
                            decoration: InputDecoration(
                              filled: false,
                              fillColor: Colors.transparent,
                              counterText: '',
                              isCollapsed: true,
                              contentPadding: EdgeInsets.zero,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              hintText: '6-Digit PIN (123-456)',
                              hintStyle: TextStyle(
                                fontFamily: 'Urbanist',
                                fontSize: 13.5,
                                fontWeight: FontWeight.w400,
                                letterSpacing: 0.2,
                                color: p.inkMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    // Connected Sender Manifest
    final progress = transfer.transferProgress;
    final isRunning = progress?.isRunning == true;
    final losslessCount = manifest.tracks
        .where(
          (t) => _matchesQuality(
            filter: _TransferQualityFilter.flac,
            isLossless: t.isLossless,
            formatLabel: t.formatLabel,
            filePathOrExt: t.extension,
          ),
        )
        .length;
    final hiResCount = manifest.tracks
        .where(
          (t) => _matchesQuality(
            filter: _TransferQualityFilter.hiRes,
            isLossless: t.isLossless,
            formatLabel: t.formatLabel,
            filePathOrExt: t.extension,
          ),
        )
        .length;
    final compressedCount = manifest.tracks.length - losslessCount;

    final q = _receiveSearchQuery.trim().toLowerCase();
    final visible = manifest.tracks.where((t) {
      if (_receiveTab == _FolderTab.selectedSongs &&
          !transfer.selectedTrackIds.contains(t.trackId)) {
        return false;
      }
      if (!_matchesQuality(
        filter: _qualityFilter,
        isLossless: t.isLossless,
        formatLabel: t.formatLabel,
        filePathOrExt: t.extension,
      )) {
        return false;
      }
      if (q.isNotEmpty &&
          !t.title.toLowerCase().contains(q) &&
          !t.artist.toLowerCase().contains(q) &&
          !t.album.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList(growable: false);

    final selectedCount = transfer.selectedTrackIds.length;
    final alreadyCount = transfer.alreadyDownloadedIds.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                manifest.deviceName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Urbanist',
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ),
            if (!isRunning && alreadyCount > 0)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _MiniGlassPill(
                  p: p,
                  label: transfer.overwriteExisting ? 'Overwrite' : 'Skip dupes',
                  active: transfer.overwriteExisting,
                  onTap: () =>
                      ctrl.setOverwriteExisting(!transfer.overwriteExisting),
                ),
              ),
            if (!isRunning)
              _SpringTap(
                key: const Key('wifi_transfer_disconnect_btn'),
                reduceMotion: reduceMotion,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ctrl.disconnectReceiver();
                },
                child: Text(
                  'Disconnect',
                  style: TextStyle(
                    fontFamily: 'Urbanist',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.inkMuted,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        _FolderTabSelectorBar(
          p: p,
          tabs: [
            _FolderTabSpec(
              key: const Key('wifi_receive_tab_all'),
              label: 'All Songs (${manifest.tracks.length})',
              selected: _receiveTab == _FolderTab.allSongs,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _receiveTab = _FolderTab.allSongs);
                if (!isRunning) ctrl.selectAllTracks();
              },
            ),
            _FolderTabSpec(
              key: const Key('wifi_receive_tab_selected'),
              label: 'Selected ($selectedCount)',
              selected: _receiveTab == _FolderTab.selectedSongs,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _receiveTab = _FolderTab.selectedSongs);
              },
            ),
          ],
        ),
        const SizedBox(height: 8),

        _QualityFilterBar(
          p: p,
          active: _qualityFilter,
          counts: <_TransferQualityFilter, int>{
            _TransferQualityFilter.all: manifest.tracks.length,
            _TransferQualityFilter.flac: losslessCount,
            _TransferQualityFilter.hiRes: hiResCount,
            _TransferQualityFilter.hqCompressed: compressedCount,
          },
          onSelected: (f) {
            HapticFeedback.selectionClick();
            setState(() => _qualityFilter = f);
          },
        ),
        const SizedBox(height: 8),

        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    'No songs match the current filter.',
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: 13.5,
                      color: p.inkMuted,
                    ),
                  ),
                )
              : ScrollConfiguration(
                  behavior: const SkiftScrollBehavior(),
                  child: ListView.separated(
                    physics: const BouncingScrollPhysics(),
                    itemCount: visible.length,
                    separatorBuilder: (_, __) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Divider(height: 0.6, color: p.divider),
                    ),
                    itemBuilder: (context, idx) {
                      final item = visible[idx];
                      final isSelected =
                          transfer.selectedTrackIds.contains(item.trackId);
                      final isLocal =
                          transfer.alreadyDownloadedIds.contains(item.trackId);
                      final status = progress?.itemStatuses[item.trackId];
                      final tag = _qualityTag(
                        isLossless: item.isLossless,
                        formatLabel: item.formatLabel,
                        fallbackExt: item.extension,
                      );
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: isRunning
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                ctrl.toggleTrackSelection(item.trackId);
                              },
                        child: Row(
                          children: [
                            _RowStatusDot(
                              p: p,
                              isSelected: isSelected,
                              isLocal: isLocal,
                              status: status,
                            ),
                            const SizedBox(width: 9),
                            SizedBox(
                              width: 24,
                              child: Text(
                                '${idx + 1}',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontFamily: 'Urbanist',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected ? p.inkMuted : p.inkDim,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.musicTitle(item.title),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Urbanist',
                                      fontSize: 14,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: isSelected ? p.ink : p.inkMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      _QualityMicroBadge(
                                        p: p,
                                        label: tag,
                                        highlight: item.isLossless,
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          context.musicArtist(item.artist),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Urbanist',
                                            fontSize: 11.5,
                                            color: p.inkMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              status == WifiTransferItemStatus.completed
                                  ? 'Saved'
                                  : (isLocal && !transfer.overwriteExisting
                                      ? 'On device'
                                      : item.formattedSize),
                              style: TextStyle(
                                fontFamily: 'Urbanist',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: status ==
                                        WifiTransferItemStatus.completed
                                    ? p.savedText
                                    : p.inkSoft,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // COVER ART & LYRICS SELECTOR ROW (Checked by Default)
  // ---------------------------------------------------------------------------

  Widget _buildIncludeExtrasRow({
    required BuildContext context,
    required _BiSharePalette p,
    required WifiTransferState transfer,
    required bool reduceMotion,
  }) {
    final ctrl = ref.read(wifiTransferProvider.notifier);
    final locked = transfer.isReceiving;

    Widget buildToggle({
      required Key key,
      required String label,
      required String svgIcon,
      required bool checked,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: _SpringTap(
          key: key,
          reduceMotion: reduceMotion,
          onTap: locked ? null : onTap,
          child: AnimatedContainer(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 160),
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: checked ? p.toggleOnFill : p.toggleOffFill,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: checked ? p.borderStrong : p.borderSubtle,
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 150),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: checked ? p.primaryBg : Colors.transparent,
                    border: Border.all(
                      color: checked ? p.primaryBg : p.inkDim,
                      width: 1.25,
                    ),
                  ),
                  child: checked
                      ? Center(
                          child: ClassicSettingsIcons.build(
                            ClassicSettingsIcons.checkMark,
                            context: context,
                            size: 10.5,
                            color: p.primaryInk,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 7),
                ClassicSettingsIcons.build(
                  svgIcon,
                  context: context,
                  size: 14.5,
                  color: checked ? p.ink : p.inkMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: 12,
                      fontWeight: checked ? FontWeight.w700 : FontWeight.w500,
                      color: checked ? p.ink : p.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        buildToggle(
          key: const Key('wifi_toggle_include_covers'),
          label: 'Cover Art',
          svgIcon: ClassicSettingsIcons.imageFrame,
          checked: transfer.includeCovers,
          onTap: () {
            HapticFeedback.selectionClick();
            ctrl.setIncludeCovers(!transfer.includeCovers);
          },
        ),
        const SizedBox(width: 8),
        buildToggle(
          key: const Key('wifi_toggle_include_lyrics'),
          label: 'Lyrics',
          svgIcon: ClassicSettingsIcons.lyricsQuote,
          checked: transfer.includeLyrics,
          onTap: () {
            HapticFeedback.selectionClick();
            ctrl.setIncludeLyrics(!transfer.includeLyrics);
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // PRIMARY ACTION STRIP
  // ---------------------------------------------------------------------------

  Widget _buildPrimaryActionStrip({
    required BuildContext context,
    required _BiSharePalette p,
    required WifiTransferState transfer,
    required MusicDownloadState downloadState,
    required bool reduceMotion,
  }) {
    final isSend = transfer.mode == WifiTransferMode.send;
    final ctrl = ref.read(wifiTransferProvider.notifier);

    if (isSend) {
      if (!transfer.isSending) {
        final all = downloadState.sortedRecords;
        final shareList = transfer.sendTransferAll
            ? all
            : all
                .where((r) => transfer.sendSelectedTrackIds.contains(r.trackId))
                .toList(growable: false);
        final label = transfer.isStartingSender
            ? 'Starting Wi-Fi Server...'
            : (shareList.isEmpty
                ? 'Select Songs to Transfer'
                : (transfer.sendTransferAll
                    ? 'Transfer All'
                    : 'Transfer Selected'));

        return _PrimaryPillButton(
          key: const Key('wifi_transfer_start_send_btn'),
          p: p,
          label: label,
          svgIcon: _kClassicPaperPlaneSvg,
          expressiveIcon: Icons.send_rounded,
          iconColor: p.isExpressive
              ? p.primaryInk
              : (p.isDark
                  ? const Color(0xFF4F8A63)
                  : const Color(0xFFA3C9A8)),
          primary: true,
          disabled: transfer.isStartingSender || shareList.isEmpty,
          reduceMotion: reduceMotion,
          onTap: () {
            HapticFeedback.mediumImpact();
            setState(() => _sendTab = _FolderTab.qrPairing);
            ctrl.startSender();
          },
        );
      }
      return _PrimaryPillButton(
        key: const Key('wifi_transfer_stop_send_btn'),
        p: p,
        label: 'Stop Wi-Fi Sharing',
        svgIcon: _kClassicStopSvg,
        expressiveIcon: Icons.stop_rounded,
        iconColor: p.isDark
            ? const Color(0xFFE5A4A4)
            : const Color(0xFFB85454),
        primary: false,
        reduceMotion: reduceMotion,
        onTap: () {
          HapticFeedback.selectionClick();
          setState(
            () => _sendTab = transfer.sendTransferAll
                ? _FolderTab.allSongs
                : _FolderTab.selectedSongs,
          );
          ctrl.stopSender();
        },
      );
    }

    final manifest = transfer.manifest;
    if (manifest == null) {
      return _PrimaryPillButton(
        key: const Key('wifi_transfer_connect_btn'),
        p: p,
        label: transfer.isConnecting
            ? 'Connecting over Wi-Fi...'
            : 'Connect & View Songs',
        svgIcon: ClassicSettingsIcons.chainLink,
        expressiveIcon: Icons.link_rounded,
        iconColor: p.isExpressive
            ? p.primaryInk
            : (p.isDark
                ? const Color(0xFFB37D36)
                : const Color(0xFFE8C595)),
        primary: true,
        disabled: transfer.isConnecting,
        reduceMotion: reduceMotion,
        onTap: _connectManual,
      );
    }

    if (transfer.isReceiving) {
      return _PrimaryPillButton(
        key: const Key('wifi_transfer_cancel_btn'),
        p: p,
        label: 'Cancel Transfer',
        svgIcon: _kClassicStopSvg,
        expressiveIcon: Icons.stop_rounded,
        iconColor: p.isDark
            ? const Color(0xFFE5A4A4)
            : const Color(0xFFB85454),
        primary: false,
        reduceMotion: reduceMotion,
        onTap: () {
          HapticFeedback.selectionClick();
          ctrl.cancelTransfer();
        },
      );
    }

    final selectedCount = transfer.selectedTrackIds.length;
    return _PrimaryPillButton(
      key: const Key('wifi_transfer_receive_all_btn'),
      p: p,
      label: selectedCount == 0
          ? 'All Songs Already Synced'
          : 'Transfer ${_plural(selectedCount, 'Song', 'Songs')}',
      svgIcon: _kClassicPaperPlaneDownSvg,
      expressiveIcon: Icons.download_rounded,
      iconColor: p.isExpressive
          ? p.primaryInk
          : (p.isDark
              ? const Color(0xFF4A82B5)
              : const Color(0xFF9DC5E8)),
      primary: true,
      disabled: selectedCount == 0,
      reduceMotion: reduceMotion,
      onTap: () {
        HapticFeedback.mediumImpact();
        ctrl.startReceivingSelectedTracks();
      },
    );
  }

  // ---------------------------------------------------------------------------
  // PERCENTAGE METER CARD
  // ---------------------------------------------------------------------------

  Widget _buildPercentageMeterCard({
    required BuildContext context,
    required _BiSharePalette p,
    required WifiTransferState transfer,
    required MusicDownloadState downloadState,
    required bool reduceMotion,
  }) {
    final isSend = transfer.mode == WifiTransferMode.send;
    final progress = transfer.transferProgress;
    final allRecords = downloadState.sortedRecords;
    final totalLocalBytes = allRecords.fold<int>(0, (s, r) => s + r.sizeBytes);

    late String leftLabel;
    late String rightSummary;
    late double fraction;
    var isLiveBadge = false;
    var isActiveTransfer = false;
    var isCompleted = false;
    var etaTag = '';

    if (!isSend && progress != null) {
      isActiveTransfer = progress.isRunning;
      isCompleted = !progress.isRunning && !progress.isCancelled;
      leftLabel = progress.isRunning
          ? (progress.formattedSpeed.isNotEmpty
              ? 'Syncing · ${progress.formattedSpeed}'
              : 'Syncing...')
          : (progress.isCancelled ? 'Cancelled' : 'Synced to Downloads');
      rightSummary =
          '${formatTransferBytes(progress.transferredBytes)} / ${formatTransferBytes(progress.totalBytes)}';
      fraction = progress.overallFraction;
      if (progress.isRunning && progress.formattedEta.isNotEmpty) {
        etaTag = progress.formattedEta;
      }
    } else if (!isSend && transfer.manifest != null) {
      final total = transfer.manifest!.totalBytes;
      final selected = transfer.selectedTotalBytes;
      leftLabel = 'Selected Queue';
      rightSummary =
          '${formatTransferBytes(selected)} / ${formatTransferBytes(total)}';
      fraction = total > 0 ? (selected / total).clamp(0.0, 1.0) : 0.0;
    } else if (isSend && transfer.isSending && transfer.senderSession != null) {
      final session = transfer.senderSession!;
      final sent = transfer.senderTelemetry.bytesSent;
      isActiveTransfer = true;
      leftLabel = transfer.senderTelemetry.formattedSpeed.isNotEmpty
          ? 'Sending · ${transfer.senderTelemetry.formattedSpeed}'
          : 'Broadcasting on Wi-Fi';
      rightSummary =
          '${formatTransferBytes(sent)} / ${formatTransferBytes(session.totalBytes)}';
      fraction = session.totalBytes > 0
          ? (sent / session.totalBytes).clamp(0.10, 1.0)
          : 0.14;
      isLiveBadge = sent == 0;
    } else {
      final activeRecords = transfer.sendTransferAll
          ? allRecords
          : allRecords
              .where((r) => transfer.sendSelectedTrackIds.contains(r.trackId))
              .toList(growable: false);
      final activeBytes = activeRecords.fold<int>(0, (s, r) => s + r.sizeBytes);
      leftLabel =
          transfer.sendTransferAll ? 'All Downloads' : 'Selected to Send';
      rightSummary =
          '${_plural(activeRecords.length, 'song', 'songs')} · ${formatTransferBytes(activeBytes)}';
      fraction = totalLocalBytes > 0
          ? (activeBytes / totalLocalBytes).clamp(0.0, 1.0)
          : 0.0;
    }

    return Container(
      key: const Key('wifi_transfer_progress_card'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 11),
      decoration: BoxDecoration(
        color: p.cardFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border, width: 0.8),
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: fraction.clamp(0.0, 1.0)),
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        builder: (context, animFraction, _) {
          final pct = (animFraction * 100).round();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      leftLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Urbanist',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                  if (etaTag.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: p.toggleOnFill,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        etaTag,
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: p.inkSoft,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Text(
                    rightSummary,
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: p.inkMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: RepaintBoundary(
                      child: _PrecisionMeterBar(
                        p: p,
                        fraction: animFraction,
                        animateStripes: isActiveTransfer && !reduceMotion,
                        accentTip: isActiveTransfer || isCompleted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (isLiveBadge)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: p.toggleOnFill,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.borderStrong, width: 0.8),
                      ),
                      child: Text(
                        'LIVE',
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                          letterSpacing: 0.8,
                        ),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: p.toggleOnFill,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: p.border, width: 0.75),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '$pct',
                            style: TextStyle(
                              fontFamily: 'Urbanist',
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: p.ink,
                              letterSpacing: -0.4,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 1.5),
                          Text(
                            '%',
                            style: TextStyle(
                              fontFamily: 'Urbanist',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: p.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // BOTTOM 3-CIRCLE SKIFT CLASSIC DOCK
  // ---------------------------------------------------------------------------

  Widget _buildBottomCircleDock({
    required BuildContext context,
    required _BiSharePalette p,
    required WifiTransferState transfer,
    required MusicDownloadState downloadState,
    required bool reduceMotion,
  }) {
    final isSend = transfer.mode == WifiTransferMode.send;

    final isQrActive = isSend
        ? (transfer.isSending && _sendTab == _FolderTab.qrPairing)
        : _isScanningQr;
    Widget buildFlatNavItem({
      required Key key,
      required IconData minxIcon,
      required String classicSvg,
      required Color classicIconColor,
      required String label,
      required bool active,
      required VoidCallback onTap,
    }) {
      final labelColor = active ? p.accent : p.inkMuted;
      final iconColor = active
          ? (p.isMinxM3e ? p.accent : classicIconColor)
          : p.inkMuted;
      return Expanded(
        child: _SpringTap(
          key: key,
          reduceMotion: reduceMotion,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                p.isMinxM3e
                    ? Icon(minxIcon, size: 22, color: iconColor)
                    : ClassicSettingsIcons.build(
                        classicSvg,
                        context: context,
                        size: 21,
                        color: iconColor,
                      ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Urbanist',
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: labelColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      key: const Key('wifi_transfer_minx_dock_capsule'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: [
          buildFlatNavItem(
            key: const Key('wifi_transfer_tab_send'),
            minxIcon: Icons.file_upload_outlined,
            classicSvg: _kClassicPaperPlaneSvg,
            classicIconColor: p.isDark
                ? const Color(0xFFA3C9A8)
                : const Color(0xFF4F8A63),
            label: 'Send',
            active: isSend,
            onTap: () => _switchMode(WifiTransferMode.send),
          ),
          buildFlatNavItem(
            key: const Key('wifi_transfer_tab_receive'),
            minxIcon: Icons.file_download_outlined,
            classicSvg: _kClassicPaperPlaneDownSvg,
            classicIconColor: p.isDark
                ? const Color(0xFF9DC5E8)
                : const Color(0xFF4A82B5),
            label: 'Receive',
            active: !isSend,
            onTap: () => _switchMode(WifiTransferMode.receive),
          ),
          buildFlatNavItem(
            key: isSend
                ? const Key('wifi_transfer_qr_dock_btn')
                : const Key('wifi_transfer_scan_btn'),
            minxIcon: isSend
                ? Icons.qr_code_2_rounded
                : Icons.qr_code_scanner_rounded,
            classicSvg: isSend
                ? ClassicSettingsIcons.grid2x2
                : _kClassicQrScanSvg,
            classicIconColor: p.isDark
                ? const Color(0xFFC3B1E1)
                : const Color(0xFF755BA8),
            label: isSend ? 'QR code' : 'Scan',
            active: isQrActive,
            onTap: () {
              HapticFeedback.selectionClick();
              if (isSend) {
                if (!transfer.isSending &&
                    downloadState.downloads.isNotEmpty) {
                  setState(() => _sendTab = _FolderTab.qrPairing);
                  ref.read(wifiTransferProvider.notifier).startSender();
                } else if (transfer.isSending) {
                  setState(
                    () => _sendTab = _sendTab == _FolderTab.qrPairing
                        ? _FolderTab.allSongs
                        : _FolderTab.qrPairing,
                  );
                }
              } else {
                if (transfer.hasConnectedManifest && !transfer.isReceiving) {
                  ref
                      .read(wifiTransferProvider.notifier)
                      .disconnectReceiver();
                }
                if (!transfer.isReceiving) {
                  setState(() {
                    _isScanningQr = !_isScanningQr;
                    _scanFeedback = null;
                  });
                }
              }
            },
          ),
        ],
      ),
    );
  }
}

class _FullWidthFolder extends StatelessWidget {
  const _FullWidthFolder({
    required this.p,
    required this.child,
  });

  final _BiSharePalette p;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        key: const Key('wifi_transfer_minx_card'),
        width: double.infinity,
        child: child,
      ),
    );
  }
}

// =============================================================================
// FOLDER TAB SELECTOR BAR & QUALITY FILTER CHIPS
// =============================================================================

class _FolderTabSpec {
  const _FolderTabSpec({
    required this.label,
    required this.selected,
    required this.onTap,
    this.key,
  });

  final Key? key;
  final String label;
  final bool selected;
  final VoidCallback onTap;
}

class _FolderTabSelectorBar extends StatelessWidget {
  const _FolderTabSelectorBar({
    required this.p,
    required this.tabs,
  });

  final _BiSharePalette p;
  final List<_FolderTabSpec> tabs;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: p.tabTrackFill,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: p.border, width: 0.8),
      ),
      child: Row(
        children: [
          for (final tab in tabs)
            Expanded(
              child: GestureDetector(
                key: tab.key,
                behavior: HitTestBehavior.opaque,
                onTap: tab.onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    vertical: 6,
                    horizontal: 6,
                  ),
                  decoration: BoxDecoration(
                    color: tab.selected ? p.secondaryBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(9.5),
                    border: tab.selected
                        ? Border.all(color: p.borderStrong, width: 0.8)
                        : null,
                  ),
                  child: Text(
                    tab.label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: tab.selected ? p.ink : p.inkMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QualityFilterBar extends StatelessWidget {
  const _QualityFilterBar({
    required this.p,
    required this.active,
    required this.counts,
    required this.onSelected,
  });

  final _BiSharePalette p;
  final _TransferQualityFilter active;
  final Map<_TransferQualityFilter, int> counts;
  final ValueChanged<_TransferQualityFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _TransferQualityFilter.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, idx) {
          final filter = _TransferQualityFilter.values[idx];
          final count = counts[filter] ?? 0;
          final isSelected = active == filter;
          return GestureDetector(
            key: Key('wifi_quality_filter_${filter.name}'),
            onTap: () => onSelected(filter),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isSelected ? p.secondaryBg : p.toggleOffFill,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isSelected ? p.borderStrong : p.border,
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    filter.label,
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? p.ink : p.inkSoft,
                    ),
                  ),
                  if (count > 0 || filter == _TransferQualityFilter.all) ...[
                    const SizedBox(width: 5),
                    Text(
                      '$count',
                      style: TextStyle(
                        fontFamily: 'Urbanist',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? p.inkSoft
                            : p.inkMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _QualityMicroBadge extends StatelessWidget {
  const _QualityMicroBadge({
    required this.p,
    required this.label,
    required this.highlight,
  });

  final _BiSharePalette p;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: highlight ? p.secondaryBg : p.toggleOffFill,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: highlight ? p.borderStrong : p.border,
          width: 0.7,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Urbanist',
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: highlight ? p.ink : p.inkMuted,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

// =============================================================================
// PRECISION ANIMATED PERCENTAGE METER BAR
// =============================================================================

class _PrecisionMeterBar extends StatefulWidget {
  const _PrecisionMeterBar({
    required this.p,
    required this.fraction,
    this.animateStripes = false,
    this.accentTip = false,
  });

  final _BiSharePalette p;
  final double fraction;
  final bool animateStripes;
  final bool accentTip;

  @override
  State<_PrecisionMeterBar> createState() => _PrecisionMeterBarState();
}

class _PrecisionMeterBarState extends State<_PrecisionMeterBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _stripeController;

  @override
  void initState() {
    super.initState();
    _stripeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.animateStripes) {
      _stripeController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _PrecisionMeterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animateStripes && !_stripeController.isAnimating) {
      _stripeController.repeat();
    } else if (!widget.animateStripes && _stripeController.isAnimating) {
      _stripeController.stop();
    }
  }

  @override
  void dispose() {
    _stripeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 22,
      child: AnimatedBuilder(
        animation: _stripeController,
        builder: (context, _) {
          return CustomPaint(
            painter: _PrecisionMeterPainter(
              p: widget.p,
              fraction: widget.fraction.clamp(0.0, 1.0),
              stripePhase: widget.animateStripes ? _stripeController.value : 0.0,
              accentTip: widget.accentTip,
            ),
          );
        },
      ),
    );
  }
}

class _PrecisionMeterPainter extends CustomPainter {
  const _PrecisionMeterPainter({
    required this.p,
    required this.fraction,
    required this.stripePhase,
    required this.accentTip,
  });

  final _BiSharePalette p;
  final double fraction;
  final double stripePhase;
  final bool accentTip;

  @override
  void paint(Canvas canvas, Size size) {
    const trackH = 12.0;
    final top = (size.height - trackH) / 2;
    final trackRect = Rect.fromLTWH(0, top, size.width, trackH);
    final trackRRect =
        RRect.fromRectAndRadius(trackRect, const Radius.circular(999));

    canvas.drawRRect(trackRRect, Paint()..color = p.meterTrack);
    canvas.drawRRect(
      trackRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..color = p.border,
    );

    final tickPaint = Paint()
      ..color = p.borderStrong
      ..strokeWidth = 1.0;
    for (final ratio in const <double>[0.25, 0.5, 0.75]) {
      final tx = size.width * ratio;
      canvas.drawLine(
        Offset(tx, top + 2.5),
        Offset(tx, top + trackH - 2.5),
        tickPaint,
      );
    }

    if (fraction <= 0.004) return;

    final fillWidth = math.max(trackH, size.width * fraction);
    final fillRect = Rect.fromLTWH(0, top, fillWidth, trackH);
    final fillRRect =
        RRect.fromRectAndRadius(fillRect, const Radius.circular(999));

    canvas.save();
    canvas.clipRRect(fillRRect);

    final basePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [p.meterFillStart, p.meterFillMid, p.meterFillEnd],
      ).createShader(fillRect);
    canvas.drawRect(fillRect, basePaint);

    final stripePaint = Paint()
      ..color = p.meterStripe.withAlpha(p.isDark ? 110 : 58)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;

    const spacing = 9.0;
    final offset = stripePhase * spacing;
    for (double x = -trackH - spacing;
        x < fillWidth + trackH + spacing;
        x += spacing) {
      final sx = x + offset;
      canvas.drawLine(
        Offset(sx, top + trackH + 3),
        Offset(sx + trackH * 0.72, top - 3),
        stripePaint,
      );
    }

    canvas.drawLine(
      Offset(2, top + 1.2),
      Offset(fillWidth - 2, top + 1.2),
      Paint()
        ..color = Colors.white.withAlpha(p.isDark ? 88 : 60)
        ..strokeWidth = 1.0,
    );
    canvas.restore();

    final markerX = fillWidth.clamp(8.0, size.width - 2.0);
    final markerRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(markerX, size.height / 2),
        width: 3.4,
        height: 18,
      ),
      const Radius.circular(99),
    );
    canvas.drawRRect(
      markerRect,
      Paint()
        ..color = p.meterTip.withAlpha(p.isDark ? 115 : 55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawRRect(markerRect, Paint()..color = p.meterTip);
  }

  @override
  bool shouldRepaint(covariant _PrecisionMeterPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.stripePhase != stripePhase ||
      oldDelegate.accentTip != accentTip ||
      oldDelegate.p.isDark != p.isDark;
}

// =============================================================================
// THEME-ADAPTIVE MICRO-WIDGETS
// =============================================================================

class _PinTileRow extends StatelessWidget {
  const _PinTileRow({
    required this.p,
    required this.pin,
  });

  final _BiSharePalette p;
  final String pin;

  @override
  Widget build(BuildContext context) {
    final digits = WifiTransferLinkCodec.normalizePin(pin).padRight(6, '0');
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 6; i++) ...[
          if (i == 3)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Text(
                '–',
                style: TextStyle(
                  fontFamily: 'Urbanist',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: p.inkMuted,
                ),
              ),
            )
          else if (i > 0)
            const SizedBox(width: 5),
          Container(
            width: 38,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.toggleOnFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.borderStrong, width: 0.9),
            ),
            child: Text(
              digits[i],
              style: TextStyle(
                fontFamily: 'Urbanist',
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: p.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PrimaryPillButton extends StatelessWidget {
  const _PrimaryPillButton({
    required this.p,
    required this.label,
    required this.svgIcon,
    required this.primary,
    required this.reduceMotion,
    required this.onTap,
    this.expressiveIcon,
    this.iconColor,
    this.disabled = false,
    super.key,
  });

  final _BiSharePalette p;
  final String label;
  final String svgIcon;
  final bool primary;
  final bool reduceMotion;
  final VoidCallback onTap;
  final IconData? expressiveIcon;
  final Color? iconColor;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? p.primaryInk : p.ink;
    final resolvedIconColor = p.isMinxM3e && primary ? fg : (iconColor ?? fg);
    return _SpringTap(
      reduceMotion: reduceMotion,
      onTap: disabled ? null : onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: disabled ? 0.42 : 1.0,
        child: Container(
          height: 50,
          decoration: BoxDecoration(
            color: primary ? p.primaryBg : p.secondaryBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: primary ? p.primaryBg : p.borderStrong,
              width: 0.9,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              p.useExpressiveIcons && expressiveIcon != null
                  ? Icon(
                      expressiveIcon,
                      size: 18,
                      color: resolvedIconColor,
                    )
                  : ClassicSettingsIcons.build(
                      svgIcon,
                      context: context,
                      size: 17,
                      color: resolvedIconColor,
                    ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Urbanist',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniGlassPill extends StatelessWidget {
  const _MiniGlassPill({
    required this.p,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final _BiSharePalette p;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
        decoration: BoxDecoration(
          color: active ? p.primaryBg : p.toggleOnFill,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? p.primaryBg : p.border,
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Urbanist',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? p.primaryInk : p.ink,
          ),
        ),
      ),
    );
  }
}

class _RowStatusDot extends StatelessWidget {
  const _RowStatusDot({
    required this.p,
    required this.isSelected,
    required this.isLocal,
    required this.status,
  });

  final _BiSharePalette p;
  final bool isSelected;
  final bool isLocal;
  final WifiTransferItemStatus? status;

  @override
  Widget build(BuildContext context) {
    if (status == WifiTransferItemStatus.transferring ||
        status == WifiTransferItemStatus.verifying) {
      return SizedBox(
        width: 17,
        height: 17,
        child: CircularProgressIndicator(
          strokeWidth: 1.8,
          color: p.ink,
        ),
      );
    }
    if (status == WifiTransferItemStatus.completed) {
      return ClassicSettingsIcons.build(
        ClassicSettingsIcons.checkCircle,
        context: context,
        size: 18,
        color: p.savedText,
      );
    }
    if (status == WifiTransferItemStatus.failed) {
      return ClassicSettingsIcons.build(
        ClassicSettingsIcons.removeCircle,
        context: context,
        size: 18,
        color: p.dangerInk,
      );
    }
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isSelected ? p.primaryBg : Colors.transparent,
        border: Border.all(
          color: isSelected
              ? p.primaryBg
              : (isLocal ? p.inkDim : p.inkMuted),
          width: 1.3,
        ),
      ),
      child: isSelected
          ? Center(
              child: ClassicSettingsIcons.build(
                ClassicSettingsIcons.checkMark,
                context: context,
                size: 12,
                color: p.primaryInk,
              ),
            )
          : null,
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.p,
    required this.message,
  });

  final _BiSharePalette p;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: p.dangerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.dangerBorder),
      ),
      child: Row(
        children: [
          ClassicSettingsIcons.build(
            ClassicSettingsIcons.infoCircle,
            context: context,
            size: 17,
            color: p.dangerInk,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontFamily: 'Urbanist',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: p.dangerInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpringTap extends StatefulWidget {
  const _SpringTap({
    required this.child,
    required this.onTap,
    this.reduceMotion = false,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool reduceMotion;

  @override
  State<_SpringTap> createState() => _SpringTapState();
}

class _SpringTapState extends State<_SpringTap> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onTap == null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: disabled ? null : (_) => setState(() => _down = true),
      onTapUp: disabled ? null : (_) => setState(() => _down = false),
      onTapCancel: disabled ? null : () => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: (_down && !widget.reduceMotion) ? 0.95 : 1.0,
        duration: widget.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

// =============================================================================
// INLINE DIRECT CAMERA QR SCANNER (Zero Popups, Auto-Connect on Detect)
// =============================================================================

class _InlineDirectQrScanner extends StatefulWidget {
  const _InlineDirectQrScanner({
    required this.p,
    required this.onQrDetected,
    this.feedbackMessage,
    super.key,
  });

  final _BiSharePalette p;
  final Future<void> Function(String rawValue) onQrDetected;
  final String? feedbackMessage;

  @override
  State<_InlineDirectQrScanner> createState() => _InlineDirectQrScannerState();
}

class _InlineDirectQrScannerState extends State<_InlineDirectQrScanner> {
  MobileScannerController? _controller;
  bool _torchOn = false;
  bool _handlingDetection = false;

  bool get _cameraSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  @override
  void initState() {
    super.initState();
    if (_cameraSupported) {
      _controller = MobileScannerController(
        formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
        detectionSpeed: DetectionSpeed.noDuplicates,
        autoZoom: true,
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handlingDetection) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim() ?? '';
      if (raw.isEmpty) continue;
      _handlingDetection = true;
      try {
        await widget.onQrDetected(raw);
      } finally {
        if (mounted) {
          _handlingDetection = false;
        }
      }
      return;
    }
  }

  Future<void> _toggleTorch() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    try {
      await ctrl.toggleTorch();
      HapticFeedback.selectionClick();
      if (mounted) {
        setState(() => _torchOn = !_torchOn);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    if (!_cameraSupported || _controller == null) {
      return Container(
        decoration: BoxDecoration(
          color: p.inputFill,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.border, width: 0.9),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClassicSettingsIcons.build(
                  _kClassicQrScanSvg,
                  context: context,
                  size: 30,
                  color: p.inkSoft,
                ),
                const SizedBox(height: 10),
                Text(
                  'Direct camera QR scan runs on Android & iOS devices.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Urbanist',
                    fontSize: 12.5,
                    color: p.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            fit: BoxFit.cover,
            tapToFocus: true,
            onDetect: _onDetect,
            errorBuilder: (context, error) {
              return Container(
                color: p.cardFill,
                padding: const EdgeInsets.all(18),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClassicSettingsIcons.build(
                        ClassicSettingsIcons.infoCircle,
                        context: context,
                        size: 26,
                        color: p.dangerInk,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        error.errorCode ==
                                MobileScannerErrorCode.permissionDenied
                            ? 'Camera permission denied — allow Camera in device settings to scan QR codes.'
                            : 'Camera unavailable (${error.errorDetails?.message ?? error.errorCode.name}).',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Urbanist',
                          fontSize: 12.5,
                          color: p.inkSoft,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _QrReticlePainter(),
              ),
            ),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: GestureDetector(
              onTap: _toggleTorch,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _torchOn
                      ? const Color(0xFFD2D5DC)
                      : Colors.black.withAlpha(140),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withAlpha(80),
                    width: 0.9,
                  ),
                ),
                child: Center(
                  child: ClassicSettingsIcons.build(
                    ClassicSettingsIcons.lightning,
                    context: context,
                    size: 17,
                    color: _torchOn ? const Color(0xFF121317) : Colors.white,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(158),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withAlpha(42),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  widget.feedbackMessage ?? 'Point camera at sender BiShare QR',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Urbanist',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: widget.feedbackMessage != null
                        ? const Color(0xFFD99B9B)
                        : Colors.white.withAlpha(235),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QrReticlePainter extends CustomPainter {
  const _QrReticlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final boxSide = math.min(size.width, size.height) * 0.62;
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: boxSide,
      height: boxSide,
    );

    final veil = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(18)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(veil, Paint()..color = Colors.black.withAlpha(96));

    final cornerLen = boxSide * 0.19;
    const radius = 14.0;
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.top + cornerLen)
        ..lineTo(rect.left, rect.top + radius)
        ..quadraticBezierTo(rect.left, rect.top, rect.left + radius, rect.top)
        ..lineTo(rect.left + cornerLen, rect.top),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - cornerLen, rect.top)
        ..lineTo(rect.right - radius, rect.top)
        ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + radius)
        ..lineTo(rect.right, rect.top + cornerLen),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.right, rect.bottom - cornerLen)
        ..lineTo(rect.right, rect.bottom - radius)
        ..quadraticBezierTo(
          rect.right,
          rect.bottom,
          rect.right - radius,
          rect.bottom,
        )
        ..lineTo(rect.right - cornerLen, rect.bottom),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.left + cornerLen, rect.bottom)
        ..lineTo(rect.left + radius, rect.bottom)
        ..quadraticBezierTo(
          rect.left,
          rect.bottom,
          rect.left,
          rect.bottom - radius,
        )
        ..lineTo(rect.left, rect.bottom - cornerLen),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
