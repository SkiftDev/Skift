import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio/audio_engine_ffi.dart';
import '../../../core/audio/audio_pipeline_report.dart';
import '../../../core/audio/flac_authenticity/flac_authenticity.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/minx_m3e_player_kit.dart';
import 'quality_picker_sheet.dart';
import 'signal_path_audiophile_panels.dart';
import 'signal_path_flow.dart';
import 'vinyl_player_svg_icons.dart';

export 'signal_path_flow.dart'
    show
        calculateSignalNodeActivation,
        kSignalTransferActiveFraction,
        signalTransferProgress;

/// Active physical/wireless audio transport used for crisp iconography across
/// the Signal Path modal (fidelity pill, bus rail node, driver switcher, ledger).
enum SignalTransportKind {
  bluetooth,
  usb,
  wired,
  hdmi,
  speaker;

  static SignalTransportKind resolve({
    required AudioEngineTelemetry telemetry,
    required AudioFidelityProfile profile,
  }) {
    final routeUpper = telemetry.routeKind.trim().toUpperCase();
    if (telemetry.outputMode == AudioOutputMode.usbDirect ||
        telemetry.outputMode == AudioOutputMode.androidMixer ||
        routeUpper == 'USB') {
      return SignalTransportKind.usb;
    }
    if (telemetry.outputMode == AudioOutputMode.aaudioExclusive ||
        routeUpper == 'WIRED') {
      return SignalTransportKind.wired;
    }
    if (routeUpper == 'BLUETOOTH' ||
        profile == AudioFidelityProfile.bluetoothCodec ||
        profile == AudioFidelityProfile.bluetoothLossless) {
      return SignalTransportKind.bluetooth;
    }
    if (routeUpper == 'HDMI') {
      return SignalTransportKind.hdmi;
    }
    return SignalTransportKind.speaker;
  }
}

/// Adaptive iOS-grade audiophile color palette for each bit-perfect and device
/// audio output profile (inspired by Skift / Auris fidelity semantics).
class SignalPathFidelityColors {
  const SignalPathFidelityColors({
    required this.primary,
    required this.secondary,
    required this.glow,
    required this.pillFill,
    required this.pillBorder,
  });

  final Color primary;
  final Color secondary;
  final Color glow;
  final Color pillFill;
  final Color pillBorder;

  static SignalPathFidelityColors forProfile(
    AudioFidelityProfile profile, {
    required bool isDark,
  }) {
    final (Color primary, Color secondary, Color glow) = switch (profile) {
      AudioFidelityProfile.usbDirectVerified => isDark
          ? (
              const Color(0xFF6BE8A5),
              const Color(0xFF2DD4BF),
              const Color(0xFF4ADE80),
            )
          : (
              const Color(0xFF15803D),
              const Color(0xFF0D9488),
              const Color(0xFF16A34A),
            ),
      AudioFidelityProfile.usbDirectActive => isDark
          ? (
              const Color(0xFF38D9F5),
              const Color(0xFF0EA5E9),
              const Color(0xFF22D3EE),
            )
          : (
              const Color(0xFF0284C7),
              const Color(0xFF0369A1),
              const Color(0xFF0EA5E9),
            ),
      AudioFidelityProfile.aaudioExclusive => isDark
          ? (
              const Color(0xFF74C7FF),
              const Color(0xFF60A5FA),
              const Color(0xFF3B82F6),
            )
          : (
              const Color(0xFF1D4ED8),
              const Color(0xFF2563EB),
              const Color(0xFF3B82F6),
            ),
      AudioFidelityProfile.androidBitPerfectMixer => isDark
          ? (
              const Color(0xFF4FD1C5),
              const Color(0xFF14B8A6),
              const Color(0xFF2DD4BF),
            )
          : (
              const Color(0xFF0F766E),
              const Color(0xFF0D9488),
              const Color(0xFF14B8A6),
            ),
      AudioFidelityProfile.dacLimited => isDark
          ? (
              const Color(0xFFFFB86B),
              const Color(0xFFF59E0B),
              const Color(0xFFF59E0B),
            )
          : (
              const Color(0xFFB45309),
              const Color(0xFFD97706),
              const Color(0xFFF59E0B),
            ),
      AudioFidelityProfile.wiredHiRes => isDark
          ? (
              const Color(0xFF7DD3FC),
              const Color(0xFF38BDF8),
              const Color(0xFF38BDF8),
            )
          : (
              const Color(0xFF0369A1),
              const Color(0xFF0284C7),
              const Color(0xFF0EA5E9),
            ),
      AudioFidelityProfile.bluetoothLossless => isDark
          ? (
              const Color(0xFFC084FC),
              const Color(0xFFA855F7),
              const Color(0xFFA855F7),
            )
          : (
              const Color(0xFF7E22CE),
              const Color(0xFF9333EA),
              const Color(0xFFA855F7),
            ),
      AudioFidelityProfile.bluetoothCodec => isDark
          ? (
              const Color(0xFF9DB4FF),
              const Color(0xFF818CF8),
              const Color(0xFF6366F1),
            )
          : (
              const Color(0xFF4338CA),
              const Color(0xFF4F46E5),
              const Color(0xFF6366F1),
            ),
      AudioFidelityProfile.standardClean => isDark
          ? (
              const Color(0xFFE8EDF7),
              const Color(0xFFCBD5E1),
              const Color(0xFFFFFFFF),
            )
          : (
              const Color(0xFF1E293B),
              const Color(0xFF475569),
              const Color(0xFF64748B),
            ),
      AudioFidelityProfile.modified => isDark
          ? (
              const Color(0xFFFFB86B),
              const Color(0xFFFB923C),
              const Color(0xFFF59E0B),
            )
          : (
              const Color(0xFFC2410C),
              const Color(0xFFEA580C),
              const Color(0xFFF97316),
            ),
      AudioFidelityProfile.degraded => isDark
          ? (
              const Color(0xFFFF7A8B),
              const Color(0xFFF43F5E),
              const Color(0xFFFB7185),
            )
          : (
              const Color(0xFFDC2626),
              const Color(0xFFE11D48),
              const Color(0xFFEF4444),
            ),
    };

    return SignalPathFidelityColors(
      primary: primary,
      secondary: secondary,
      glow: glow,
      pillFill: primary.withAlpha(isDark ? 34 : 24),
      pillBorder: primary.withAlpha(isDark ? 112 : 96),
    );
  }

  static SignalPathFidelityColors forDriverMode(
    BitPerfectDriverMode mode, {
    required bool isDark,
  }) {
    return switch (mode) {
      BitPerfectDriverMode.usbDirect =>
        forProfile(AudioFidelityProfile.usbDirectVerified, isDark: isDark),
      BitPerfectDriverMode.dapExclusive =>
        forProfile(AudioFidelityProfile.aaudioExclusive, isDark: isDark),
      BitPerfectDriverMode.usbAndroid =>
        forProfile(AudioFidelityProfile.androidBitPerfectMixer, isDark: isDark),
      BitPerfectDriverMode.off =>
        forProfile(AudioFidelityProfile.standardClean, isDark: isDark),
    };
  }
}

/// Centered Liquid Glass floating **Signal Path Modal** matching the Audio
/// Output (`ConnectDeviceSheet`) dialog aesthetic, featuring an iOS-inspired
/// circular audio fidelity score gauge, per-output bit-perfect color palettes,
/// the live animated `SOURCE -> DSP / FX -> TRANSPORT -> HARDWARE ENDPOINT`
/// bus rail, bit-perfect driver controls, and 5-stage pipeline telemetry.
class SignalPathSheet extends ConsumerStatefulWidget {
  const SignalPathSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss Signal Path',
      barrierColor: Colors.black.withAlpha(22),
      transitionDuration: MinxM3ePlayerMotion.glassDuration,
      pageBuilder: (dialogContext, anim, secondaryAnim) {
        return const SafeArea(
          child: Align(
            alignment: Alignment.center,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              child: Material(
                type: MaterialType.transparency,
                child: SignalPathSheet(),
              ),
            ),
          ),
        );
      },
      transitionBuilder: MinxM3ePlayerMotion.glassDialogTransition,
    );
  }

  @override
  ConsumerState<SignalPathSheet> createState() => _SignalPathSheetState();
}

class _SignalPathSheetState extends ConsumerState<SignalPathSheet>
    with SingleTickerProviderStateMixin {
  late final SignalPathFlow _flow;
  double? _draggingDirectVolume;

  @override
  void initState() {
    super.initState();
    _flow = SignalPathFlow(this);
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(162) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(18);
    final softCardFill =
        isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(9);
    final amber =
        isDark ? const Color(0xFFFFB86B) : const Color(0xFFB45309);
    final coral =
        isDark ? const Color(0xFFFF7A8B) : const Color(0xFFDC2626);

    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );
    _flow.setEnabled(
      !reduceMotion &&
          TickerMode.valuesOf(context).enabled &&
          (ModalRoute.isCurrentOf(context) ?? true),
    );

    final telemetry = ref.watch(audioEngineProvider);
    final engineCtrl = ref.read(audioEngineProvider.notifier);
    final usbVolLock = ref.watch(
      appSettingsProvider.select((s) => s.fixedUsbVolLock),
    );
    final playback = ref.watch(
      audioControllerProvider.select(
        (s) => (
          activeStream: s.activeStream,
          track: s.currentTrack,
          playerVolume: s.playerVolume,
        ),
      ),
    );
    final fx = ref.watch(audioFxProvider);
    final flacAuthState = ref.watch(flacAuthenticityProvider);
    final currentLocalPath = playback.track?.localFilePath ?? '';
    final isLocalFlac = currentLocalPath.toLowerCase().endsWith('.flac');
    final flacVerdict =
        isLocalFlac ? flacAuthState.resultFor(currentLocalPath) : null;
    final flacAnalyzing =
        isLocalFlac && flacAuthState.isAnalyzing(currentLocalPath);

    final stream = playback.activeStream;
    final report = AudioPipelineReport.evaluate(
      telemetry: telemetry,
      fx: fx,
      playerVolume: playback.playerVolume,
      activeStream: stream,
      track: playback.track,
      flacVerdict: flacVerdict,
    );

    final fidelityColors = SignalPathFidelityColors.forProfile(
      report.fidelityProfile,
      isDark: isDark,
    );
    final pathAccent = fidelityColors.primary;
    final transportKind = SignalTransportKind.resolve(
      telemetry: telemetry,
      profile: report.fidelityProfile,
    );

    final codec = report.codec;
    final sourceRate = report.sourceRateHz;
    final sourceBits = report.sourceBits;
    final sourceChannels = report.sourceChannels;
    final sourceBitrate = report.sourceBitrateKbps;
    final isLossless = report.isLossless;

    final isBitPerfect = telemetry.isBitPerfectActive;
    final isFxBypassed = fx.masterBypass;
    final isDspBypassed = isFxBypassed || telemetry.bitPerfectEnabled;
    final isDirect = telemetry.isDirectOutput;

    final usbSoftwareAttenuated = isDirect &&
        telemetry.isSoftwareVolume &&
        telemetry.appliedGain < 0.999;

    final fxTags = report.activeFxTags;
    final dspHeadline = isFxBypassed
        ? 'All Effects Bypassed'
        : isDspBypassed
            ? (telemetry.isDacLimited
                ? 'Bypassed (DAC Format Fit)'
                : (usbSoftwareAttenuated
                    ? 'Bypassed (USB SW Vol)'
                    : 'Bypassed (Auto Bit-Perfect)'))
            : (fxTags.isEmpty ? 'Unity DSP (Sound Lab Idle)' : 'Sound Lab Active');
    final dspDetail = 'Bit-Exact: ${report.bitExactVerdict}';

    final transportHeadline = switch (telemetry.outputMode) {
      AudioOutputMode.usbDirect => 'Direct USB (libusbdac UAC 1.0–3.0)',
      AudioOutputMode.aaudioExclusive => 'AAudio Exclusive (Oboe)',
      AudioOutputMode.androidMixer => 'Android 14 Bit-Perfect Mixer',
      AudioOutputMode.directPcm => 'Direct Hi-Res PCM (AudioTrack)',
      AudioOutputMode.standard => 'Android AudioTrack (Standard)',
    };

    final transportStatusLabel = switch (telemetry.outputMode) {
      AudioOutputMode.usbDirect => 'USB DIRECT',
      AudioOutputMode.aaudioExclusive => 'AAUDIO EXCL',
      AudioOutputMode.androidMixer => 'BP MIXER',
      AudioOutputMode.directPcm => 'DIRECT PCM',
      AudioOutputMode.standard => 'OS MIXER',
    };

    final transportDetail = switch (telemetry.outputMode) {
      AudioOutputMode.usbDirect =>
        'Userspace Rust libusbdac transport (UAC 1.0/2.0/3.0, explicit & implicit feedback, ALSA DAC quirks) bypassing Android AudioFlinger.',
      AudioOutputMode.aaudioExclusive =>
        'Requested AAudio exclusive mixer-free stream via Oboe (platform-managed, unverified below HAL).',
      AudioOutputMode.androidMixer =>
        'Android 14 AudioMixerAttributes bit-perfect USB route (unverified by public SDK).',
      AudioOutputMode.directPcm =>
        'Direct AudioTrack Hi-Res PCM path for DAPs and wired DACs (platform-managed, bypasses deep-buffer mixer).',
      AudioOutputMode.standard =>
        'Routed through Android AudioFlinger mixer. Choose Direct USB, AAudio Exclusive, or Android 14 Mixer below.',
    };

    final isDsdOutput = isDirect &&
        (telemetry.dsdMode.toUpperCase() == 'NATIVE_DSD' ||
            telemetry.dsdMode.toUpperCase() == 'DOP') &&
        telemetry.dsdBitRate > 0;
    final endpointHeadline = isDsdOutput
        ? '${AudioPipelineReport.dsdRateShortLabel(telemetry.dsdBitRate)} (${formatSampleRateKhz(telemetry.dsdBitRate)}) · ${telemetry.dsdMode.toUpperCase() == 'NATIVE_DSD' ? 'Native DSD' : 'DoP'}'
        : (isDirect
            ? '${formatSampleRateKhz(telemetry.outputSampleRate)} / ${telemetry.outputBitDepth}-bit PCM'
            : '${formatSampleRateKhz(report.outRateHz)} / ${telemetry.outputBitDepth}-bit System');

    final hwDbText = telemetry.hardwareVolumeDb != null
        ? ' · ${telemetry.hardwareVolumeDb!.toStringAsFixed(1)} dB'
        : '';
    final volumeModeLabel = telemetry.isFaderLockedFixed
        ? 'Fixed 100% Unity'
        : (telemetry.isHardwareVolume
            ? 'DAC Hardware Vol (${telemetry.hardwareVolumePercent}%$hwDbText)'
            : (telemetry.isSoftwareVolume
                ? 'Direct App Vol (${telemetry.hardwareVolumePercent}%)'
                : 'Software Gain (${(playback.playerVolume * 100).round()}%)'));

    final headerStatusText = isBitPerfect
        ? 'BIT-PERFECT 1:1'
        : (telemetry.isDacLimited
            ? 'DAC LIMITED'
            : (isDirect ? 'DIRECT USB' : 'STANDARD'));

    final sourceLineColor = isBitPerfect || isDirect
        ? pathAccent
        : (isLossless ? fg.withAlpha(165) : fg.withAlpha(80));
    final dspLineColor = isDspBypassed
        ? pathAccent
        : (fxTags.isNotEmpty ? amber : fg.withAlpha(80));
    final transportLineColor = isBitPerfect || isDirect
        ? pathAccent
        : (report.fidelityProfile == AudioFidelityProfile.bluetoothCodec ||
                report.fidelityProfile ==
                    AudioFidelityProfile.bluetoothLossless ||
                report.fidelityProfile == AudioFidelityProfile.wiredHiRes
            ? pathAccent
            : fg.withAlpha(75));

    final clockHex =
        '0x${telemetry.clockSourceId.toRadixString(16).padLeft(2, '0').toUpperCase()}';

    final screenSize = MediaQuery.sizeOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final usableH = math.max(
      280.0,
      screenSize.height - safePad.top - safePad.bottom,
    );
    final modalWidth = math.min(400.0, screenSize.width - 36.0);
    final maxModalHeight = math.max(
      320.0,
      math.min(math.min(usableH * 0.86, 680.0), usableH - 36.0),
    );
    const modalRadius = BorderRadius.all(Radius.circular(16));

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: modalWidth,
        maxHeight: maxModalHeight,
      ),
      child: RepaintBoundary(
        child: Container(
          key: const Key('signal_path_modal_sheet'),
          width: modalWidth,
          decoration: BoxDecoration(
            borderRadius: modalRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 96 : 26),
                blurRadius: 34,
                spreadRadius: -2,
                offset: const Offset(0, 14),
              ),
              if (isDark && (isBitPerfect || isDirect))
                BoxShadow(
                  color: fidelityColors.glow.withAlpha(24),
                  blurRadius: 28,
                  spreadRadius: -6,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: modalRadius,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: modalRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? [
                            const Color(0xFF222832).withAlpha(138),
                            const Color(0xFF151922).withAlpha(156),
                          ]
                        : [
                            Colors.white.withAlpha(182),
                            const Color(0xFFF5F6FA).withAlpha(196),
                          ],
                  ),
                  border: Border.all(
                    color: isDark
                        ? (isBitPerfect || isDirect
                            ? pathAccent.withAlpha(64)
                            : Colors.white.withAlpha(42))
                        : Colors.black.withAlpha(18),
                    width: 0.75,
                  ),
                ),
                child: Stack(
                  children: [
                    // Subtle top atmospheric radial glow tinted by active output fidelity color
                    Positioned(
                      top: -54,
                      left: -24,
                      right: -24,
                      height: 170,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment.topCenter,
                              radius: 1.0,
                              colors: [
                                fidelityColors.glow
                                    .withAlpha(isDark ? 34 : 22),
                                fidelityColors.glow.withAlpha(0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Clean optically centered iOS header (zero boxed pills)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 17, 16, 12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 74,
                                    ),
                                    child: Text(
                                      'Signal Path',
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.titleLarge?.copyWith(
                                        color: fg,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 18.5,
                                        letterSpacing: -0.25,
                                      ),
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: MinxM3eSpringTap(
                                      key: const Key(
                                        'signal_path_open_quality_button',
                                      ),
                                      semanticLabel:
                                          'Open Streams Quality Picker',
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        Navigator.of(context).pop();
                                        QualityPickerSheet.show(context);
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 4,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            VinylPlayerSvgIcon(
                                              VinylPlayerGlyph.streams,
                                              size: 13.5,
                                              color: muted,
                                            ),
                                            const SizedBox(width: 4.5),
                                            Text(
                                              'Streams',
                                              style: context.text.bodySmall
                                                  ?.copyWith(
                                                color: muted,
                                                fontSize: 12.2,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SignalTransportIcon(
                                    key: Key(
                                      'signal_path_header_transport_${transportKind.name}',
                                    ),
                                    kind: transportKind,
                                    size: 12.5,
                                    color: isBitPerfect ||
                                            isDirect ||
                                            transportKind ==
                                                SignalTransportKind.bluetooth
                                        ? pathAccent
                                        : muted,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    headerStatusText,
                                    style: SkiftTheme.mono(
                                      color: isBitPerfect || isDirect
                                          ? pathAccent
                                          : muted,
                                      size: 9.8,
                                      weight: FontWeight.w700,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  Text(
                                    '  ·  ',
                                    style: context.text.bodySmall?.copyWith(
                                      color: muted.withAlpha(140),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                  Flexible(
                                    child: Text(
                                      isBitPerfect
                                          ? '1:1 PCM Chain'
                                          : formatOutputPathLabel(telemetry),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.bodySmall?.copyWith(
                                        color: muted,
                                        fontSize: 11.8,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Divider(
                          height: 0.65,
                          thickness: 0.65,
                          color: hairline,
                        ),
                        Flexible(
                          child: ClipRect(
                            child: ListView(
                              physics: const SkiftSmoothScrollPhysics(),
                              padding:
                                  const EdgeInsets.fromLTRB(14, 13, 14, 16),
                              children: [
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                // HERO: iOS-like Audio Fidelity Score Card
                                _IosAudioFidelityHeroCard(
                                  key: const Key('signal_path_fidelity_score'),
                                  report: report,
                                  colors: fidelityColors,
                                  transportKind: transportKind,
                                  isDark: isDark,
                                  reduceMotion: reduceMotion,
                                ),
                                const SizedBox(height: 12),

                                // STEP 01: SOURCE
                                _SignalBusStepRow(
                                  stepKey: const Key('signal_path_step_01'),
                                  iconKey:
                                      const Key('signal_path_step_icon_01'),
                                  cardKey: const Key('signal_path_card_01'),
                                  stageIndex: 0,
                                  stageKind: _SignalStageKind.source,
                                  stageTitle: 'SOURCE',
                                  statusLabel: flacVerdict != null
                                      ? switch (flacVerdict.status) {
                                          FlacAuthenticityStatus.authentic =>
                                            'VERIFIED FLAC',
                                          FlacAuthenticityStatus
                                                .lossyTranscode =>
                                            'TRANSCODE',
                                          FlacAuthenticityStatus
                                                .upsampledHires =>
                                            'UPSAMPLED',
                                          FlacAuthenticityStatus.fakeBitDepth =>
                                            'FAKE 24-BIT',
                                          FlacAuthenticityStatus.corrupted =>
                                            'CORRUPTED',
                                          FlacAuthenticityStatus.inconclusive =>
                                            'LOSSLESS',
                                        }
                                      : (isLossless ? 'LOSSLESS' : 'LOSSY'),
                                  statusAccent: flacVerdict != null
                                      ? switch (flacVerdict.status) {
                                          FlacAuthenticityStatus.authentic =>
                                            pathAccent,
                                          FlacAuthenticityStatus
                                                .lossyTranscode ||
                                          FlacAuthenticityStatus.corrupted =>
                                            coral,
                                          FlacAuthenticityStatus
                                                .upsampledHires ||
                                          FlacAuthenticityStatus.fakeBitDepth =>
                                            amber,
                                          FlacAuthenticityStatus.inconclusive =>
                                            fg.withAlpha(200),
                                        }
                                      : (isLossless
                                          ? (isBitPerfect || isDirect
                                              ? pathAccent
                                              : fg)
                                          : muted),
                                  statusActive: isLossless,
                                  isFirst: true,
                                  isLast: false,
                                  topLineColor: Colors.transparent,
                                  bottomLineColor: sourceLineColor,
                                  nodeColor: isBitPerfect || isDirect
                                      ? pathAccent
                                      : (isLossless
                                          ? fg.withAlpha(215)
                                          : fg.withAlpha(135)),
                                  flow: _flow,
                                  animate: !reduceMotion,
                                  isDark: isDark,
                                  headline: isLossless
                                      ? '$codec $sourceBits-bit / ${formatSampleRateKhz(sourceRate)}'
                                      : '$codec ${formatSampleRateKhz(sourceRate)}',
                                  detail:
                                      '${sourceChannels == 1 ? 'Mono (1 ch)' : 'Stereo (2 ch)'} | '
                                      '$sourceBits-bit integer PCM decode target'
                                      '${!isLossless && sourceBitrate > 0 ? ' | $sourceBitrate kbps' : ''}'
                                      '${flacVerdict != null ? ' | Cutoff: ${flacVerdict.formattedCutoff} (${(flacVerdict.confidence * 100).round()}%)' : ''}',
                                  tags: <String>[
                                    codec,
                                    '$sourceBits-BIT',
                                    formatSampleRateKhz(sourceRate)
                                        .toUpperCase(),
                                    sourceChannels == 1 ? 'MONO' : 'STEREO',
                                    if (flacVerdict?.effectiveBitDepth !=
                                            null &&
                                        flacVerdict!.effectiveBitDepth! <
                                            flacVerdict.containerBitDepth)
                                      'EFF ${flacVerdict.effectiveBitDepth}-BIT',
                                  ],
                                  footer: isLocalFlac
                                      ? Align(
                                          alignment: Alignment.centerLeft,
                                          child: Padding(
                                            padding:
                                                const EdgeInsets.only(top: 6),
                                            child: GestureDetector(
                                              key: const Key(
                                                'signal_path_verify_flac_btn',
                                              ),
                                              behavior: HitTestBehavior.opaque,
                                              onTap: flacAnalyzing
                                                  ? null
                                                  : () {
                                                      HapticFeedback
                                                          .selectionClick();
                                                      ref
                                                          .read(
                                                            flacAuthenticityProvider
                                                                .notifier,
                                                          )
                                                          .analyzeFile(
                                                            currentLocalPath,
                                                            mode:
                                                                FlacIntegrityMode
                                                                    .fast,
                                                            forceRefresh:
                                                                flacVerdict !=
                                                                    null,
                                                          );
                                                    },
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: softCardFill,
                                                  borderRadius:
                                                      BorderRadius.circular(7),
                                                  border: Border.all(
                                                    color: hairline,
                                                  ),
                                                ),
                                                child: Text(
                                                  flacAnalyzing
                                                      ? 'SCANNING FLAC…'
                                                      : (flacVerdict == null
                                                          ? 'VERIFY FLAC AUTHENTICITY'
                                                          : 'RE-SCAN FLAC'),
                                                  style: SkiftTheme.mono(
                                                    color: fg.withAlpha(220),
                                                    size: 8.6,
                                                    weight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        )
                                      : null,
                                ),

                                // STEP 02: DSP / FX
                                _SignalBusStepRow(
                                  stepKey: const Key('signal_path_step_02'),
                                  iconKey:
                                      const Key('signal_path_step_icon_02'),
                                  cardKey: const Key('signal_path_card_02'),
                                  stageIndex: 1,
                                  stageKind: _SignalStageKind.dsp,
                                  stageTitle: 'DSP / FX',
                                  statusLabel: isDspBypassed
                                      ? 'BYPASSED'
                                      : (fxTags.isEmpty ? 'IDLE' : 'ACTIVE FX'),
                                  statusAccent: isDspBypassed
                                      ? pathAccent
                                      : (fxTags.isEmpty ? muted : amber),
                                  statusActive:
                                      isDspBypassed || fxTags.isNotEmpty,
                                  headerAction: Semantics(
                                    button: true,
                                    toggled: !isFxBypassed,
                                    label: isFxBypassed
                                        ? 'Enable all effects'
                                        : 'Bypass all effects',
                                    child: GestureDetector(
                                      key: const Key(
                                        'signal_path_fx_bypass_toggle',
                                      ),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        ref
                                            .read(audioFxProvider.notifier)
                                            .toggleMasterBypass();
                                      },
                                      child: AnimatedContainer(
                                        duration: reduceMotion
                                            ? Duration.zero
                                            : const Duration(milliseconds: 180),
                                        width: 24,
                                        height: 24,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(8),
                                          color: isFxBypassed
                                              ? fg.withAlpha(isDark ? 16 : 12)
                                              : (fxTags.isNotEmpty
                                                  ? amber.withAlpha(
                                                      isDark ? 42 : 30,
                                                    )
                                                  : pathAccent.withAlpha(
                                                      isDark ? 34 : 24,
                                                    )),
                                          border: Border.all(
                                            color: isFxBypassed
                                                ? hairline
                                                : (fxTags.isNotEmpty
                                                    ? amber.withAlpha(
                                                        isDark ? 150 : 128,
                                                      )
                                                    : pathAccent.withAlpha(
                                                        isDark ? 128 : 108,
                                                      )),
                                            width: 0.85,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.power_settings_new_rounded,
                                          size: 13.5,
                                          color: isFxBypassed
                                              ? muted
                                              : (fxTags.isNotEmpty
                                                  ? amber
                                                  : pathAccent),
                                        ),
                                      ),
                                    ),
                                  ),
                                  isFirst: false,
                                  isLast: false,
                                  topLineColor: sourceLineColor,
                                  bottomLineColor: dspLineColor,
                                  nodeColor: isDspBypassed
                                      ? pathAccent
                                      : (fxTags.isNotEmpty
                                          ? amber
                                          : fg.withAlpha(135)),
                                  flow: _flow,
                                  animate: !reduceMotion,
                                  isDark: isDark,
                                  headline: dspHeadline,
                                  detail: dspDetail,
                                  tags: isDspBypassed
                                      ? <String>[
                                          'ZERO-FLOAT',
                                          'EQ OFF',
                                          'SPATIAL OFF',
                                          if (isDirect &&
                                              telemetry.isSoftwareVolume &&
                                              telemetry.appliedGain <= 0.0)
                                            'USB SW VOL MUTED'
                                          else if (usbSoftwareAttenuated)
                                            'USB SW VOL ${telemetry.hardwareVolumePercent}%'
                                          else
                                            'SW VOL UNITY',
                                        ]
                                      : fxTags,
                                ),

                                // STEP 03: TRANSPORT
                                _SignalBusStepRow(
                                  stepKey: const Key('signal_path_step_03'),
                                  iconKey:
                                      const Key('signal_path_step_icon_03'),
                                  cardKey: const Key('signal_path_card_03'),
                                  stageIndex: 2,
                                  stageKind: _SignalStageKind.transport,
                                  transportKind: transportKind,
                                  stageTitle: 'TRANSPORT',
                                  statusLabel: transportStatusLabel,
                                  statusAccent: isDirect ||
                                          transportKind ==
                                              SignalTransportKind.bluetooth
                                      ? pathAccent
                                      : muted,
                                  statusActive: isDirect ||
                                      transportKind ==
                                          SignalTransportKind.bluetooth,
                                  isFirst: false,
                                  isLast: false,
                                  topLineColor: dspLineColor,
                                  bottomLineColor: transportLineColor,
                                  nodeColor: isDirect ||
                                          transportKind ==
                                              SignalTransportKind.bluetooth
                                      ? pathAccent
                                      : transportLineColor,
                                  flow: _flow,
                                  animate: !reduceMotion,
                                  isDark: isDark,
                                  headline: transportHeadline,
                                  detail: transportDetail,
                                  tags: isDirect
                                      ? <String>[
                                          if (telemetry.uacVersion > 0)
                                            'UAC ${telemetry.uacVersion}.0',
                                          if (telemetry.isVerified) 'VERIFIED',
                                          if (!telemetry.isVerified &&
                                              telemetry.outputMode ==
                                                  AudioOutputMode.usbDirect &&
                                              telemetry.verificationBlocker !=
                                                  null)
                                            switch (
                                                telemetry.verificationBlocker) {
                                              'FEEDBACK_UNLOCKED' =>
                                                'SYNCING CLOCK',
                                              'UNSYNCHRONIZED_ASYNC' =>
                                                'HOST-PACED',
                                              'PAYLOAD_UNVERIFIED' ||
                                              'NO_STREAM' =>
                                                'CHECKING SIGNAL',
                                              'LOST_FRAMES' =>
                                                '${telemetry.lostFrames} LOST',
                                              'SOFTWARE_GAIN' =>
                                                'APP VOL ${telemetry.hardwareVolumePercent}%',
                                              _ => 'UNVERIFIED',
                                            },
                                          if (!telemetry.isVerified &&
                                              telemetry.outputMode ==
                                                  AudioOutputMode.androidMixer)
                                            'UNVERIFIED',
                                          if (telemetry.isExact &&
                                              !telemetry.isDacLimited &&
                                              !usbSoftwareAttenuated)
                                            'EXACT 1:1',
                                          if (telemetry.isDacLimited)
                                            'KAISER-SINC + TPDF',
                                          if (telemetry.clockSourceId > 0)
                                            'CLOCK $clockHex',
                                          if (telemetry.feedbackLocked &&
                                              telemetry.feedbackHz > 0)
                                            'FB ${(telemetry.feedbackHz / 1000.0).toStringAsFixed(2)} KHZ',
                                          if (telemetry.activeAltSetting > 0)
                                            'ALT ${telemetry.activeAltSetting}',
                                          if (telemetry.activeUrbsInFlight > 0)
                                            '${telemetry.activeUrbsInFlight} URBS',
                                        ]
                                      : <String>[
                                          if (transportKind ==
                                              SignalTransportKind.bluetooth)
                                            telemetry.bluetoothCodec
                                                        ?.isNotEmpty ==
                                                    true
                                                ? 'BLUETOOTH · ${telemetry.bluetoothCodec!.toUpperCase()}'
                                                : 'BLUETOOTH WIRELESS',
                                          'AUDIOFLINGER',
                                          'SYSTEM MIXER',
                                          if (telemetry.fallbackReason != null)
                                            'FALLBACK: ${telemetry.fallbackReason!.toUpperCase()}',
                                        ],
                                ),

                                // STEP 04: HARDWARE ENDPOINT
                                _SignalBusStepRow(
                                  stepKey: const Key('signal_path_step_04'),
                                  iconKey:
                                      const Key('signal_path_step_icon_04'),
                                  cardKey: const Key('signal_path_card_04'),
                                  stageIndex: 3,
                                  stageKind: _SignalStageKind.endpoint,
                                  transportKind: transportKind,
                                  stageTitle: 'HARDWARE ENDPOINT',
                                  statusLabel: isBitPerfect
                                      ? 'BIT-PERFECT'
                                      : (isDirect ? 'DIRECT' : 'SYSTEM'),
                                  statusAccent: (isBitPerfect || isDirect)
                                      ? pathAccent
                                      : muted,
                                  statusActive: isBitPerfect || isDirect,
                                  isFirst: false,
                                  isLast: true,
                                  topLineColor: transportLineColor,
                                  bottomLineColor: Colors.transparent,
                                  nodeColor: (isBitPerfect || isDirect)
                                      ? pathAccent
                                      : transportLineColor,
                                  flow: _flow,
                                  animate: !reduceMotion,
                                  isDark: isDark,
                                  headline: endpointHeadline,
                                  detail:
                                      '${telemetry.deviceName} · $volumeModeLabel',
                                  footer: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const SizedBox(height: 9),
                                      Divider(
                                        height: 0.65,
                                        thickness: 0.65,
                                        color: hairline,
                                      ),
                                      const SizedBox(height: 8),
                                      IntrinsicHeight(
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: _MetricCell(
                                                label: 'OUTPUT RATE',
                                                value: formatSampleRateKhz(
                                                  telemetry.outputSampleRate,
                                                ),
                                                isDark: isDark,
                                              ),
                                            ),
                                            VerticalDivider(
                                              width: 14,
                                              thickness: 0.65,
                                              color: hairline,
                                            ),
                                            Expanded(
                                              child: _MetricCell(
                                                label: 'BIT DEPTH',
                                                value:
                                                    '${telemetry.outputBitDepth}-bit',
                                                isDark: isDark,
                                              ),
                                            ),
                                            VerticalDivider(
                                              width: 14,
                                              thickness: 0.65,
                                              color: hairline,
                                            ),
                                            Expanded(
                                              child: _MetricCell(
                                                label: telemetry.lostFrames > 0
                                                    ? 'LOST FRAMES'
                                                    : 'UNDERRUNS',
                                                value: telemetry.lostFrames > 0
                                                    ? '${telemetry.lostFrames}'
                                                    : '${telemetry.underrunCount}',
                                                highlightError:
                                                    telemetry.lostFrames > 0 ||
                                                        telemetry.underrunCount >
                                                            0,
                                                isDark: isDark,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isDirect &&
                                          (telemetry.isHardwareVolume ||
                                              telemetry.isSoftwareVolume)) ...[
                                        const SizedBox(height: 8),
                                        Divider(
                                          height: 0.65,
                                          thickness: 0.65,
                                          color: hairline,
                                        ),
                                        const SizedBox(height: 7),
                                        Builder(
                                          builder: (context) {
                                            final volPct =
                                                (_draggingDirectVolume ??
                                                        telemetry
                                                            .hardwareVolumePercent
                                                            .toDouble())
                                                    .clamp(0.0, 100.0);
                                            final volInt = volPct.round();
                                            final isUnity = volInt >= 100;
                                            return Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        telemetry.isHardwareVolume
                                                            ? 'DAC Hardware Volume'
                                                            : 'Direct USB Volume',
                                                        style: context
                                                            .text.bodySmall
                                                            ?.copyWith(
                                                          color: muted,
                                                          fontSize: 11.2,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                      ),
                                                    ),
                                                    Text(
                                                      telemetry.isSoftwareVolume &&
                                                              isUnity
                                                          ? '100% · Bit-Exact'
                                                          : '$volInt%',
                                                      key: const Key(
                                                        'signal_path_direct_volume_text',
                                                      ),
                                                      style: SkiftTheme.mono(
                                                        color: pathAccent,
                                                        size: 9.8,
                                                        weight: FontWeight.w700,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 2),
                                                SliderTheme(
                                                  data: SliderTheme.of(context)
                                                      .copyWith(
                                                    trackHeight: 3.4,
                                                    activeTrackColor:
                                                        pathAccent,
                                                    inactiveTrackColor: isDark
                                                        ? Colors.white
                                                            .withAlpha(26)
                                                        : Colors.black
                                                            .withAlpha(20),
                                                    thumbColor: isDark
                                                        ? Colors.white
                                                        : pathAccent,
                                                    overlayColor: pathAccent
                                                        .withAlpha(32),
                                                    thumbShape:
                                                        const RoundSliderThumbShape(
                                                      enabledThumbRadius: 6.5,
                                                    ),
                                                    overlayShape:
                                                        const RoundSliderOverlayShape(
                                                      overlayRadius: 13,
                                                    ),
                                                    trackShape:
                                                        const RoundedRectSliderTrackShape(),
                                                  ),
                                                  child: Slider(
                                                    key: const Key(
                                                      'signal_path_direct_volume_slider',
                                                    ),
                                                    value: volPct,
                                                    min: 0,
                                                    max: 100,
                                                    onChanged: (next) {
                                                      setState(
                                                        () =>
                                                            _draggingDirectVolume =
                                                                next,
                                                      );
                                                      engineCtrl
                                                          .setHardwareVolume(
                                                        next.round(),
                                                      );
                                                    },
                                                    onChangeEnd: (next) {
                                                      engineCtrl
                                                          .setHardwareVolume(
                                                        next.round(),
                                                      );
                                                      setState(
                                                        () =>
                                                            _draggingDirectVolume =
                                                                null,
                                                      );
                                                    },
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        ),
                                      ],
                                      if (isDirect &&
                                          telemetry.isFaderLockedFixed) ...[
                                        const SizedBox(height: 8),
                                        Divider(
                                          height: 0.65,
                                          thickness: 0.65,
                                          color: hairline,
                                        ),
                                        const SizedBox(height: 7),
                                        GestureDetector(
                                          key: const Key(
                                            'signal_path_unlock_fixed_vol_btn',
                                          ),
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            engineCtrl
                                                .setUsbAllowFixedVolume(false);
                                          },
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Fixed 100% Volume Active',
                                                  style: context.text.bodySmall
                                                      ?.copyWith(
                                                    color: muted,
                                                    fontSize: 11.2,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                'Use App Volume',
                                                style: context.text.bodySmall
                                                    ?.copyWith(
                                                  color: pathAccent,
                                                  fontSize: 11.2,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      if (isDirect &&
                                          telemetry
                                              .hardwareVolumeSupported) ...[
                                        const SizedBox(height: 8),
                                        Divider(
                                          height: 0.65,
                                          thickness: 0.65,
                                          color: hairline,
                                        ),
                                        const SizedBox(height: 7),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'DAC Volume Stage',
                                                style: context.text.bodySmall
                                                    ?.copyWith(
                                                  color: muted,
                                                  fontSize: 11.4,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                            GestureDetector(
                                              key: const Key(
                                                'signal_path_hw_volume_mode_toggle',
                                              ),
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                if (telemetry
                                                    .isHardwareVolume) {
                                                  _enableFixedUsbVolumeWithProtection(
                                                    context: context,
                                                    ref: ref,
                                                    onEnable: () => engineCtrl
                                                        .setHardwareVolumeBypass(
                                                      true,
                                                    ),
                                                  );
                                                } else {
                                                  engineCtrl
                                                      .setHardwareVolumeBypass(
                                                    false,
                                                  );
                                                }
                                              },
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 2,
                                                ),
                                                child: Text(
                                                  telemetry.isHardwareVolume
                                                      ? 'UAC 2.0 HW VOL'
                                                      : 'FIXED 100%',
                                                  style: SkiftTheme.mono(
                                                    color: telemetry
                                                            .isHardwareVolume
                                                        ? pathAccent
                                                        : fg.withAlpha(225),
                                                    size: 9.2,
                                                    weight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),

                                // BIT-PERFECT DRIVER CONTROLS (Clean iOS segmented bar + hairline rows)
                                Container(
                                  key: const Key(
                                    'signal_path_bitperfect_controls',
                                  ),
                                  padding:
                                      const EdgeInsets.fromLTRB(13, 12, 13, 10),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    color: softCardFill,
                                    border: Border.all(
                                      color: hairline,
                                      width: 0.75,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'BIT-PERFECT DRIVER',
                                              style: SkiftTheme.mono(
                                                color: muted,
                                                size: 9.0,
                                                weight: FontWeight.w700,
                                                letterSpacing: 0.9,
                                              ),
                                            ),
                                          ),
                                          _StatusBadge(
                                            label: 'AUTO',
                                            accent: pathAccent,
                                            active:
                                                telemetry.bitPerfectEnabled,
                                            isDark: isDark,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 9),
                                      // Unified iOS Segmented Control
                                      Container(
                                        padding: const EdgeInsets.all(3),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? Colors.black.withAlpha(56)
                                              : Colors.black.withAlpha(12),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Row(
                                          children: [
                                            for (final mode in const [
                                              BitPerfectDriverMode.usbDirect,
                                              BitPerfectDriverMode.dapExclusive,
                                              BitPerfectDriverMode.usbAndroid,
                                            ])
                                              Expanded(
                                                child: Builder(
                                                  builder: (context) {
                                                    final selected = telemetry
                                                            .bitPerfectMode ==
                                                        mode;
                                                    final modePalette =
                                                        SignalPathFidelityColors
                                                            .forDriverMode(
                                                      mode,
                                                      isDark: isDark,
                                                    );
                                                    final segIcon = switch (
                                                        mode) {
                                                      BitPerfectDriverMode
                                                            .dapExclusive =>
                                                        SignalTransportKind
                                                            .wired,
                                                      _ => SignalTransportKind
                                                          .usb,
                                                    };
                                                    final shortLabel = switch (
                                                        mode) {
                                                      BitPerfectDriverMode
                                                            .usbDirect =>
                                                        'Direct USB',
                                                      BitPerfectDriverMode
                                                            .dapExclusive =>
                                                        'AAudio',
                                                      BitPerfectDriverMode
                                                            .usbAndroid =>
                                                        'Android 14',
                                                      BitPerfectDriverMode
                                                            .off =>
                                                        'Off',
                                                    };
                                                    return GestureDetector(
                                                      key: Key(
                                                        'signal_path_mode_${mode.nativeName.toLowerCase()}',
                                                      ),
                                                      behavior: HitTestBehavior
                                                          .opaque,
                                                      onTap: () {
                                                        HapticFeedback
                                                            .selectionClick();
                                                        if (!selected) {
                                                          engineCtrl
                                                              .setBitPerfectMode(
                                                            mode,
                                                          );
                                                        }
                                                      },
                                                      child: AnimatedContainer(
                                                        duration: reduceMotion
                                                            ? Duration.zero
                                                            : const Duration(
                                                                milliseconds:
                                                                    180,
                                                              ),
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 4,
                                                          vertical: 7,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: selected
                                                              ? modePalette
                                                                  .pillFill
                                                              : Colors
                                                                  .transparent,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                            7.5,
                                                          ),
                                                          border: selected
                                                              ? Border.all(
                                                                  color: modePalette
                                                                      .pillBorder,
                                                                  width: 0.75,
                                                                )
                                                              : null,
                                                        ),
                                                        child: Row(
                                                          mainAxisAlignment:
                                                              MainAxisAlignment
                                                                  .center,
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            SignalTransportIcon(
                                                              kind: segIcon,
                                                              size: 12,
                                                              color: selected
                                                                  ? modePalette
                                                                      .primary
                                                                  : muted,
                                                            ),
                                                            const SizedBox(
                                                              width: 4.5,
                                                            ),
                                                            Flexible(
                                                              child: Text(
                                                                shortLabel,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: context
                                                                    .text
                                                                    .labelMedium
                                                                    ?.copyWith(
                                                                  color: selected
                                                                      ? modePalette
                                                                          .primary
                                                                      : fg.withAlpha(
                                                                          188,
                                                                        ),
                                                                  fontSize:
                                                                      11.2,
                                                                  fontWeight: selected
                                                                      ? FontWeight
                                                                          .w600
                                                                      : FontWeight
                                                                          .w500,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Divider(
                                        height: 0.65,
                                        thickness: 0.65,
                                        color: hairline,
                                      ),
                                      // Tactile iOS icon-button option rows for clear visual hierarchy
                                      _DriverOptionIconRow(
                                        toggleKey: const Key(
                                          'signal_path_convert_limited_dac_toggle',
                                        ),
                                        title: 'Limited DAC Format Fit',
                                        subtitle: telemetry.convertForLimitedDac
                                            ? 'Active · Fits unsupported track rates to DAC max'
                                            : 'Fit unsupported sample rates to DAC max',
                                        svg: _kOptionDacFitSvg,
                                        active: telemetry.convertForLimitedDac,
                                        accent: amber,
                                        isDark: isDark,
                                        reduceMotion: reduceMotion,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          engineCtrl.setConvertForLimitedDac(
                                            !telemetry.convertForLimitedDac,
                                          );
                                        },
                                      ),
                                      Divider(
                                        height: 0.65,
                                        thickness: 0.65,
                                        color: hairline,
                                      ),
                                      _DriverOptionIconRow(
                                        toggleKey: const Key(
                                          'signal_path_allow_fixed_usb_vol_toggle',
                                        ),
                                        title: 'Fixed 100% USB Volume',
                                        subtitle: telemetry.usbAllowFixedVolume
                                            ? 'Active · Full 0 dBFS for external amp knobs'
                                            : (usbVolLock
                                                ? 'Locked off in Settings → Audio Quality'
                                                : 'Safe in-app USB volume active instead'),
                                        svg: usbVolLock &&
                                                !telemetry.usbAllowFixedVolume
                                            ? _kOptionLockSvg
                                            : _kOptionFixedVolSvg,
                                        active: telemetry.usbAllowFixedVolume ||
                                            usbVolLock,
                                        accent: telemetry.usbAllowFixedVolume
                                            ? pathAccent
                                            : coral,
                                        isDark: isDark,
                                        reduceMotion: reduceMotion,
                                        isLast: true,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          if (!telemetry.usbAllowFixedVolume) {
                                            _enableFixedUsbVolumeWithProtection(
                                              context: context,
                                              ref: ref,
                                              onEnable: () => engineCtrl
                                                  .setUsbAllowFixedVolume(true),
                                            );
                                          } else {
                                            engineCtrl
                                                .setUsbAllowFixedVolume(false);
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),

                                // LIVE AUDIO FORENSICS (24-Bit Activity, True-Peak/ISP, LUFS/DR, Wire CRC32)
                                SignalPathLiveForensicsCard(
                                  telemetry: telemetry,
                                  accent: pathAccent,
                                  isDark: isDark,
                                ),
                                if (telemetry.forensicAnalyzedFrames > 0 ||
                                    telemetry.forensicWireFrames > 0)
                                  const SizedBox(height: 12),

                                // USB X-RAY & ASYNC CLOCK DRIFT SPARKLINE
                                SignalPathUsbXrayCard(
                                  telemetry: telemetry,
                                  accent: pathAccent,
                                  isDark: isDark,
                                ),
                                if (telemetry.outputMode ==
                                        AudioOutputMode.usbDirect &&
                                    (telemetry.usbXray != null ||
                                        telemetry.feedbackPpmHistory.isNotEmpty))
                                  const SizedBox(height: 12),

                                // AUDIOPHILE PRO ENGINE & PER-DAC PROFILE DRAWER
                                SignalPathAudiophileEngineCard(
                                  telemetry: telemetry,
                                  controller: engineCtrl,
                                  fx: fx,
                                  fxController: ref.read(
                                    audioFxProvider.notifier,
                                  ),
                                  accent: pathAccent,
                                  isDark: isDark,
                                ),
                                const SizedBox(height: 12),

                                // 5-STAGE PIPELINE TELEMETRY LEDGER
                                _PipelineTelemetryLedger(
                                  key: const Key('signal_path_pipeline_ledger'),
                                  report: report,
                                  colors: fidelityColors,
                                  transportKind: transportKind,
                                  isDark: isDark,
                                ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        Divider(
                          height: 0.65,
                          thickness: 0.65,
                          color: hairline,
                        ),
                        // Full-width bottom Done bar matching Audio Output modal
                        Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            key: const Key('signal_path_done_button'),
                            splashColor: fg.withAlpha(20),
                            highlightColor: fg.withAlpha(12),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              Navigator.of(context).pop();
                            },
                            child: SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: Center(
                                child: Text(
                                  'Done',
                                  style: context.text.titleMedium?.copyWith(
                                    color: fg,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -0.1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Guards any activation of Fixed 100% USB Volume behind the user's protection
/// settings (`fixedUsbVolLock`, `fixedUsbVolGuardEnabled`, `fixedUsbVolAutoPause`)
/// so button-controlled / knobless speakers never get blasted unexpectedly at
/// full 0 dBFS output.
Future<void> _enableFixedUsbVolumeWithProtection({
  required BuildContext context,
  required WidgetRef ref,
  required VoidCallback onEnable,
}) async {
  final settings = ref.read(appSettingsProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);

  if (settings.fixedUsbVolLock) {
    HapticFeedback.heavyImpact();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text(
          'Fixed USB Vol is locked OFF. Unlock it in Settings → Audio Quality.',
        ),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 3),
      ),
    );
    return;
  }

  if (settings.fixedUsbVolGuardEnabled) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          key: const Key('fixed_usb_vol_warning_dialog'),
          backgroundColor: const Color(0xFF14161D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(
              color: Color(0x88FFB454),
              width: 1.0,
            ),
          ),
          icon: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFFF5C72).withAlpha(32),
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFFFF5C72).withAlpha(120),
              ),
            ),
            child: const Icon(
              Icons.volume_up_rounded,
              color: Color(0xFFFF7A8B),
              size: 26,
            ),
          ),
          title: const Text(
            'Enable Fixed 100% USB Vol?',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
          content: Text(
            settings.fixedUsbVolAutoPause
                ? 'This bypasses phone volume control and sends a full-scale (0 dBFS) signal to your DAC or speaker. Speakers without a physical knob can play painfully loud.\n\nPlayback will pause automatically so you can lower your speaker first.'
                : 'This bypasses phone volume control and sends a full-scale (0 dBFS) signal to your DAC or speaker. Lower your speaker volume before pressing play.',
            style: TextStyle(
              color: Colors.white.withAlpha(204),
              fontSize: 13.5,
              height: 1.42,
            ),
          ),
          actions: [
            TextButton(
              key: const Key('fixed_usb_vol_cancel'),
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(
                'Cancel',
                style: TextStyle(color: Colors.white.withAlpha(190)),
              ),
            ),
            FilledButton(
              key: const Key('fixed_usb_vol_confirm_enable'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF5C72),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text(
                'Enable',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
  }

  final audioState = ref.read(audioControllerProvider);
  final didAutoPause = settings.fixedUsbVolAutoPause && audioState.isPlaying;
  if (didAutoPause) {
    await ref.read(audioControllerProvider.notifier).pause();
  }

  onEnable();

  messenger?.showSnackBar(
    SnackBar(
      content: Text(
        didAutoPause
            ? 'Fixed 100% enabled — playback paused. Lower speaker volume first.'
            : 'Fixed 100% USB output enabled. Adjust volume on your speaker/DAC.',
      ),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
    ),
  );
}

enum _SignalStageKind { source, dsp, transport, endpoint }

/// One step on the continuous left-side vertical hardware signal-bus rail:
/// The stage icon node and its horizontal branch tap are centered vertically
/// against the card on the right, lighting up cleanly as the downward signal
/// pulse hits each icon.
class _SignalBusStepRow extends StatelessWidget {
  const _SignalBusStepRow({
    required this.stepKey,
    required this.iconKey,
    required this.cardKey,
    required this.stageIndex,
    required this.stageKind,
    this.transportKind,
    required this.stageTitle,
    required this.statusLabel,
    required this.statusAccent,
    required this.statusActive,
    required this.isFirst,
    required this.isLast,
    required this.topLineColor,
    required this.bottomLineColor,
    required this.nodeColor,
    required this.flow,
    required this.animate,
    required this.isDark,
    required this.headline,
    required this.detail,
    this.tags = const <String>[],
    this.headerAction,
    this.footer,
  });

  static const double _kBottomGap = 8.0;

  final Key stepKey;
  final Key iconKey;
  final Key cardKey;
  final int stageIndex;
  final _SignalStageKind stageKind;
  final SignalTransportKind? transportKind;
  final String stageTitle;
  final String statusLabel;
  final Color statusAccent;
  final bool statusActive;
  final bool isFirst;
  final bool isLast;
  final Color topLineColor;
  final Color bottomLineColor;
  final Color nodeColor;
  final SignalPathFlow flow;
  final bool animate;
  final bool isDark;
  final String headline;
  final String detail;
  final List<String> tags;
  final Widget? headerAction;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final double bottomGap = isLast ? 0.0 : _kBottomGap;
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(156) : const Color(0xFF565863);
    final softFill =
        isDark ? Colors.white.withAlpha(12) : Colors.black.withAlpha(8);
    final hairline =
        isDark ? Colors.white.withAlpha(22) : Colors.black.withAlpha(18);
    final nodeBaseFill =
        isDark ? const Color(0xFF171B24) : const Color(0xFFF3F4F8);
    final Color baseIconColor =
        statusActive ? nodeColor : fg.withAlpha(168);
    final Color baseBorderColor =
        nodeColor.withAlpha(statusActive ? 175 : 78);

    return RepaintBoundary(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left continuous vertical bus rail with icon node centered vertically on the card
            SizedBox(
              width: 38,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _CenteredLeftBusRailPainter(
                      stageIndex: stageIndex,
                      isFirst: isFirst,
                      isLast: isLast,
                      bottomGap: bottomGap,
                      topLineColor: topLineColor,
                      bottomLineColor: bottomLineColor,
                      branchColor: nodeColor,
                      active: statusActive,
                      flowAnimation: flow.rail(stageIndex),
                      animate: animate,
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.only(bottom: bottomGap),
                  child: Center(
                    child: ValueListenableBuilder<double>(
                      valueListenable: flow.hit(stageIndex),
                      builder: (context, hit, child) {
                        final Color litBorder = Color.lerp(
                              baseBorderColor,
                              fg,
                              0.42 * hit,
                            ) ??
                            baseBorderColor;
                        final Color litFill = Color.lerp(
                              nodeBaseFill,
                              nodeColor.withAlpha(isDark ? 68 : 44),
                              hit,
                            ) ??
                            nodeBaseFill;
                        final Color litIcon = Color.lerp(
                              baseIconColor,
                              isDark ? Colors.white : nodeColor,
                              0.80 * hit,
                            ) ??
                            baseIconColor;
                        final int shadowAlpha = ((statusActive ? 48 : 12) +
                                (175 * hit).round())
                            .clamp(0, 255);

                        return Container(
                          key: stepKey,
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: litFill,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: hit > 0.02
                                  ? Color.lerp(
                                        nodeColor.withAlpha(220),
                                        litBorder,
                                        hit,
                                      ) ??
                                      litBorder
                                  : baseBorderColor,
                              width: 0.9 + 0.55 * hit,
                            ),
                            boxShadow: (statusActive || hit > 0.02)
                                ? [
                                    BoxShadow(
                                      color: nodeColor.withAlpha(shadowAlpha),
                                      blurRadius: (statusActive ? 6.0 : 2.0) +
                                          12.0 * hit,
                                      spreadRadius: 1.2 * hit,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Transform.scale(
                            scale: 1.0 + 0.11 * hit,
                            child: stageKind == _SignalStageKind.transport &&
                                    transportKind != null
                                ? SignalTransportIcon(
                                    key: iconKey,
                                    kind: transportKind!,
                                    size: 15.0,
                                    color: litIcon,
                                  )
                                : _SignalStageIcon(
                                    key: iconKey,
                                    kind: stageKind,
                                    size: 15.0,
                                    color: litIcon,
                                  ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Translucent Liquid Glass stage card:
          // Only SOURCE (isFirst) and HARDWARE ENDPOINT (isLast) loop an
          // adaptive neon border animation synced to the signal path transfer.
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomGap),
              child: Builder(
                builder: (context) {
                  final Widget card = Container(
                    key: cardKey,
                    padding: const EdgeInsets.fromLTRB(12, 9, 12, 9.5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: softFill,
                      border: Border.all(
                        color: statusActive
                            ? statusAccent.withAlpha(isDark ? 72 : 66)
                            : hairline,
                        width: 0.85,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                stageTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SkiftTheme.mono(
                                  color: muted,
                                  size: 9.2,
                                  weight: FontWeight.w700,
                                  letterSpacing: 0.75,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _StatusBadge(
                              label: statusLabel,
                              accent: statusAccent,
                              active: statusActive,
                              isDark: isDark,
                            ),
                            if (headerAction != null) ...[
                              const SizedBox(width: 6),
                              headerAction!,
                            ],
                          ],
                        ),
                        const SizedBox(height: 3.5),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (stageKind == _SignalStageKind.transport &&
                                transportKind != null) ...[
                              SignalTransportIcon(
                                key: Key(
                                  'signal_path_step_transport_icon_${transportKind!.name}',
                                ),
                                kind: transportKind!,
                                size: 14.5,
                                color: statusActive ? statusAccent : muted,
                              ),
                              const SizedBox(width: 6.5),
                            ],
                            Expanded(
                              child: Text(
                                headline,
                                style: context.text.titleSmall?.copyWith(
                                  color: fg,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.2,
                                  letterSpacing: -0.15,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2.5),
                        Text(
                          detail,
                          style: context.text.bodySmall?.copyWith(
                            color: muted,
                            fontSize: 11.0,
                            height: 1.32,
                          ),
                        ),
                        if (tags.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            tags.join(' · '),
                            style: SkiftTheme.mono(
                              color: fg.withAlpha(isDark ? 156 : 168),
                              size: 8.6,
                              weight: FontWeight.w600,
                              letterSpacing: 0.35,
                            ),
                          ),
                        ],
                        if (footer != null) footer!,
                      ],
                    ),
                  );

                  if (!animate || (!isFirst && !isLast)) {
                    return card;
                  }

                  return CustomPaint(
                    foregroundPainter: _AdaptiveNeonCardBorderPainter(
                      isSource: isFirst,
                      neonColor: statusActive ? statusAccent : nodeColor,
                      active: statusActive,
                      flowAnimation: flow.border(source: isFirst),
                    ),
                    child: RepaintBoundary(child: card),
                  );
                },
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}

class _AdaptiveNeonCardBorderPainter extends CustomPainter {
  _AdaptiveNeonCardBorderPainter({
    required this.isSource,
    required this.neonColor,
    required this.active,
    required this.flowAnimation,
  }) : super(repaint: flowAnimation);

  final bool isSource;
  final Color neonColor;
  final bool active;
  final ValueListenable<double> flowAnimation;

  Size? _cachedSize;
  List<ui.PathMetric>? _cachedHalfMetrics;

  List<ui.PathMetric> _halfMetricsForSize(Size size) {
    if (_cachedSize == size && _cachedHalfMetrics != null) {
      return _cachedHalfMetrics!;
    }
    const double inset = 0.6;
    final double w = size.width;
    final double h = size.height;
    final double cy = h * 0.5;
    final double r = math.min(
      12.4,
      math.min((w - inset * 2) * 0.4, (h - inset * 2) * 0.4),
    );

    final Path topHalf = Path()
      ..moveTo(inset, cy)
      ..lineTo(inset, inset + r)
      ..arcToPoint(
        Offset(inset + r, inset),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..lineTo(w - inset - r, inset)
      ..arcToPoint(
        Offset(w - inset, inset + r),
        radius: Radius.circular(r),
        clockwise: true,
      )
      ..lineTo(w - inset, cy);

    final Path bottomHalf = Path()
      ..moveTo(inset, cy)
      ..lineTo(inset, h - inset - r)
      ..arcToPoint(
        Offset(inset + r, h - inset),
        radius: Radius.circular(r),
        clockwise: false,
      )
      ..lineTo(w - inset - r, h - inset)
      ..arcToPoint(
        Offset(w - inset, h - inset - r),
        radius: Radius.circular(r),
        clockwise: false,
      )
      ..lineTo(w - inset, cy);

    final List<ui.PathMetric> list = <ui.PathMetric>[];
    for (final Path half in [topHalf, bottomHalf]) {
      final Iterator<ui.PathMetric> it = half.computeMetrics().iterator;
      if (it.moveNext() && it.current.length > 1.0) {
        list.add(it.current);
      }
    }
    _cachedSize = size;
    _cachedHalfMetrics = list;
    return list;
  }

  Path _extractClamped(
    ui.PathMetric metric,
    double start,
    double end,
  ) {
    final double total = metric.length;
    if (total <= 0) return Path();
    final double s = start.clamp(0.0, total);
    final double e = end.clamp(0.0, total);
    if (e <= s + 0.25) return Path();
    return metric.extractPath(s, e);
  }

  void _paintDirectionalComet(
    Canvas canvas,
    ui.PathMetric metric, {
    required double headDist,
    required double totalLen,
    required bool reverse,
    required double transferBoost,
  }) {
    const List<double> sliceWeights = [0.28, 0.28, 0.24, 0.20];
    const List<double> sliceAlphas = [0.16, 0.38, 0.72, 1.0];

    final double baseBoost = (active ? 0.36 : 0.20) + 0.64 * transferBoost;
    final int bloomAlpha = (155 * baseBoost).round().clamp(0, 255);
    final double dir = reverse ? 1.0 : -1.0;

    if (bloomAlpha > 6) {
      final double a = headDist;
      final double b = headDist + dir * totalLen;
      final Path fullComet =
          _extractClamped(metric, math.min(a, b), math.max(a, b));
      if (!fullComet.getBounds().isEmpty) {
        canvas.drawPath(
          fullComet,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.4 + 2.0 * transferBoost
            ..strokeCap = StrokeCap.round
            ..color = neonColor.withAlpha((bloomAlpha * 0.45).round()),
        );
      }
    }

    double cursor = headDist + dir * totalLen;
    for (int i = 0; i < sliceWeights.length; i++) {
      final double segLen = totalLen * sliceWeights[i];
      final double next = cursor - dir * segLen;
      final Path seg =
          _extractClamped(metric, math.min(cursor, next), math.max(cursor, next));
      cursor = next;

      final double a = sliceAlphas[i] * baseBoost;
      final int coreAlpha = (255 * a).round().clamp(0, 255);
      if (coreAlpha <= 4) continue;

      final Color segColor = i >= 2
          ? (Color.lerp(neonColor, Colors.white, 0.28 + 0.52 * transferBoost) ??
              neonColor)
          : neonColor;
      canvas.drawPath(
        seg,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 + 0.65 * transferBoost
          ..strokeCap = StrokeCap.round
          ..color = segColor.withAlpha(coreAlpha),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 8 || size.height <= 8) return;
    final double? transferT = signalTransferProgress(flowAnimation.value);
    if (transferT == null) return;

    const double inset = 0.6;
    final double cy = size.height * 0.5;

    // Exact handoff sync with the horizontal tap at (inset, cy):
    // - SOURCE: sweeps right->left during 0.00..0.25 (branch leaves 0.25..0.29)
    // - ENDPOINT: launches from (inset, cy) during 0.75..1.00 (branch arrives 0.71..0.75)
    final double transferBoost;
    if (isSource) {
      if (transferT > signalSourceEnd) return;
      transferBoost = transferT <= 0.30
          ? math.sin((transferT / 0.30).clamp(0.0, 1.0) * math.pi)
          : 0.0;
    } else {
      if (transferT < signalEndpointStart) return;
      transferBoost = transferT >= 0.75
          ? math.sin(((transferT - 0.75) / 0.25).clamp(0.0, 1.0) * math.pi)
          : 0.0;
    }

    for (final ui.PathMetric metric in _halfMetricsForSize(size)) {
      final double len = metric.length;

      final double cometLen = len * (0.36 + 0.16 * transferBoost);
      if (isSource) {
        if (transferT <= 0.25) {
          final double headDist = (1.0 - transferT / 0.25) * len;
          _paintDirectionalComet(
            canvas,
            metric,
            headDist: headDist,
            totalLen: cometLen,
            reverse: true,
            transferBoost: transferBoost,
          );
        } else {
          final double drain = ((transferT - 0.25) / 0.22).clamp(0.0, 1.0);
          _paintDirectionalComet(
            canvas,
            metric,
            headDist: -drain * len,
            totalLen: cometLen,
            reverse: true,
            transferBoost: transferBoost,
          );
        }
      } else if (transferT >= 0.75) {
        final double p = ((transferT - 0.75) / 0.25).clamp(0.0, 1.0);
        final double headDist = p * (len + cometLen);
        _paintDirectionalComet(
          canvas,
          metric,
          headDist: headDist,
          totalLen: cometLen,
          reverse: false,
          transferBoost: transferBoost,
        );
      }
    }

    // Seamless 1px bridge connecting the left horizontal branch into the card border at (0, cy)
    final double bridgeBoost = isSource
        ? (transferT >= 0.22 && transferT <= 0.29 ? 1.0 : transferBoost)
        : (transferT >= signalEndpointStart && transferT <= 0.79
            ? 1.0
            : transferBoost);
    if (bridgeBoost > 0.02) {
      final int bridgeAlpha =
          ((active ? 155 : 85) + (100 * bridgeBoost).round()).clamp(0, 255);
      canvas.drawLine(
        Offset(0.0, cy),
        Offset(inset + 1.0, cy),
        Paint()
          ..color = Color.lerp(neonColor, Colors.white, 0.5 * bridgeBoost)!
              .withAlpha(bridgeAlpha)
          ..strokeWidth = 1.4 + 0.4 * bridgeBoost
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AdaptiveNeonCardBorderPainter oldDelegate) =>
      oldDelegate.isSource != isSource ||
      oldDelegate.neonColor != neonColor ||
      oldDelegate.active != active ||
      oldDelegate.flowAnimation != flowAnimation;
}

/// Crisp bespoke SVG icon representing the active audio transport
/// (Bluetooth wireless, USB-C DAC, Wired Hi-Res, HDMI, or Built-in Speaker).
class SignalTransportIcon extends StatelessWidget {
  const SignalTransportIcon({
    super.key,
    required this.kind,
    required this.size,
    required this.color,
  });

  final SignalTransportKind kind;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final svg = switch (kind) {
      SignalTransportKind.bluetooth => _kTransportBluetoothSvg,
      SignalTransportKind.usb => _kTransportUsbSvg,
      SignalTransportKind.wired => _kTransportWiredSvg,
      SignalTransportKind.hdmi => _kTransportHdmiSvg,
      SignalTransportKind.speaker => _kStageEndpointSvg,
    };
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

const String _kTransportBluetoothSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M6.8 7.8L15.4 15.6L11.2 19.8V4.2L15.4 8.4L6.8 16.2" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M18.2 9.2C19.5 10.7 19.5 13.3 18.2 14.8" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" stroke-opacity="0.78"/>
</svg>''';

const String _kTransportUsbSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="6.2" y="7.0" width="11.6" height="10.4" rx="2.6" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.65"/>
  <path d="M9.1 7.0V4.7C9.1 4.0 9.6 3.5 10.3 3.5H13.7C14.4 3.5 14.9 4.0 14.9 4.7V7.0" stroke="#FFFFFF" stroke-width="1.65" stroke-linejoin="round"/>
  <path d="M9.0 12.2C9.8 10.4 10.6 10.4 11.4 12.2C12.2 14.0 13.0 14.0 13.8 12.2C14.3 11.0 14.8 11.0 15.2 12.2" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M12.0 17.4V20.5" stroke="#FFFFFF" stroke-width="1.75" stroke-linecap="round"/>
</svg>''';

const String _kTransportWiredSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.6 13.0V11.4C4.6 7.3 7.9 4.0 12.0 4.0C16.1 4.0 19.4 7.3 19.4 11.4V13.0" stroke="#FFFFFF" stroke-width="1.75" stroke-linecap="round"/>
  <rect x="3.8" y="12.0" width="4.0" height="6.6" rx="2.0" fill="#FFFFFF" fill-opacity="0.2" stroke="#FFFFFF" stroke-width="1.65"/>
  <rect x="16.2" y="12.0" width="4.0" height="6.6" rx="2.0" fill="#FFFFFF" fill-opacity="0.2" stroke="#FFFFFF" stroke-width="1.65"/>
</svg>''';

const String _kTransportHdmiSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="3.4" y="4.8" width="17.2" height="11.0" rx="2.4" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.65"/>
  <path d="M7.2 19.0H16.8" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round"/>
</svg>''';

class _SignalStageIcon extends StatelessWidget {
  const _SignalStageIcon({
    required this.kind,
    required this.size,
    required this.color,
    super.key,
  });

  final _SignalStageKind kind;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final svg = switch (kind) {
      _SignalStageKind.source => _kStageSourceSvg,
      _SignalStageKind.dsp => _kStageDspSvg,
      _SignalStageKind.transport => _kStageTransportSvg,
      _SignalStageKind.endpoint => _kStageEndpointSvg,
    };
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

const String _kStageSourceSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M6.2 3.2h7.6l4.4 4.4v12.2a1.6 1.6 0 0 1-1.6 1.6H6.2a1.6 1.6 0 0 1-1.6-1.6V4.8a1.6 1.6 0 0 1 1.6-1.6Z" fill="#FFFFFF" fill-opacity="0.14" stroke="#FFFFFF" stroke-width="1.65" stroke-linejoin="round"/>
  <path d="M13.6 3.4v4.4h4.4" stroke="#FFFFFF" stroke-width="1.45" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.82"/>
  <path d="M7.6 14.2h1.6l1.2-2.6 1.8 5.0 1.4-2.4h2.8" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''';

const String _kStageDspSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M5.8 4.2v15.6M12 4.2v15.6M18.2 4.2v15.6" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" stroke-opacity="0.48"/>
  <rect x="3.9" y="7.0" width="3.8" height="3.2" rx="1.4" fill="#FFFFFF" fill-opacity="0.28" stroke="#FFFFFF" stroke-width="1.55"/>
  <rect x="10.1" y="13.6" width="3.8" height="3.2" rx="1.4" fill="#FFFFFF" fill-opacity="0.28" stroke="#FFFFFF" stroke-width="1.55"/>
  <rect x="16.3" y="8.6" width="3.8" height="3.2" rx="1.4" fill="#FFFFFF" fill-opacity="0.28" stroke="#FFFFFF" stroke-width="1.55"/>
</svg>''';

const String _kStageTransportSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M9.5 3.3v2.6M14.5 3.3v2.6M9.5 18.1v2.6M14.5 18.1v2.6M3.3 9.5h2.6M3.3 14.5h2.6M18.1 9.5h2.6M18.1 14.5h2.6" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" stroke-opacity="0.72"/>
  <rect x="6.2" y="6.2" width="11.6" height="11.6" rx="2.6" fill="#FFFFFF" fill-opacity="0.16" stroke="#FFFFFF" stroke-width="1.6"/>
  <rect x="9.6" y="9.6" width="4.8" height="4.8" rx="1.0" fill="#FFFFFF" fill-opacity="0.34" stroke="#FFFFFF" stroke-width="1.35"/>
</svg>''';

const String _kStageEndpointSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.2 9.4h3.5l4.9-4.0c.65-.52 1.6-.06 1.6.78v11.64c0 .84-.95 1.3-1.6.78l-4.9-4.0H4.2a1.2 1.2 0 0 1-1.2-1.2v-2.8a1.2 1.2 0 0 1 1.2-1.2Z" fill="#FFFFFF" fill-opacity="0.22" stroke="#FFFFFF" stroke-width="1.6" stroke-linejoin="round"/>
  <path d="M17.2 8.8a4.6 4.6 0 0 1 0 6.4" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M19.8 6.4a8.0 8.0 0 0 1 0 11.2" stroke="#FFFFFF" stroke-width="1.55" stroke-linecap="round" stroke-opacity="0.72"/>
</svg>''';

/// Paints the continuous left-side vertical signal trace vertically aligned to
/// the exact center of the adjacent card (`(size.height - bottomGap) * 0.5`),
/// with a cohesive downward signal pulse travelling from stage to stage so
/// each stage icon lights up the instant the pulse hits it (zero dots).
class _CenteredLeftBusRailPainter extends CustomPainter {
  _CenteredLeftBusRailPainter({
    required this.stageIndex,
    required this.isFirst,
    required this.isLast,
    required this.bottomGap,
    required this.topLineColor,
    required this.bottomLineColor,
    required this.branchColor,
    required this.active,
    required this.flowAnimation,
    required this.animate,
  }) : super(repaint: animate ? flowAnimation : null);

  final int stageIndex;
  final bool isFirst;
  final bool isLast;
  final double bottomGap;
  final Color topLineColor;
  final Color bottomLineColor;
  final Color branchColor;
  final bool active;
  final ValueListenable<double> flowAnimation;
  final bool animate;

  double? _segmentProgress({
    required double? transferT,
    required double startT,
    required double spanT,
  }) {
    if (transferT == null) return null;
    final double delta = transferT - startT;
    if (delta < 0.0 || delta > spanT + signalTailSpan) return null;
    return (delta / spanT).clamp(0.0, 1.25);
  }

  void _paintFlowingSegment(
    Canvas canvas, {
    required double cx,
    required double startY,
    required double endY,
    required Color color,
    required double? t,
    required bool drawChevron,
  }) {
    final double segLen = endY - startY;
    if (segLen <= 1.0) return;

    // 1. Base continuous trace
    canvas.drawLine(
      Offset(cx, startY),
      Offset(cx, endY),
      Paint()
        ..color = color.withAlpha(active ? 82 : 42)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.butt,
    );

    if (t == null) return;

    // 2. Luminous downward pulse travelling through this half-segment
    final double beamLen = math.max(16.0, segLen * 0.62);
    final double headY = startY + t * (segLen + beamLen * 0.45);
    final double tailY = headY - beamLen;
    final double top = tailY.clamp(startY, endY);
    final double bottom = headY.clamp(startY, endY);

    if (bottom > top + 0.5) {
      final Rect rect = Rect.fromLTRB(cx - 3.0, top, cx + 3.0, bottom);
      final double edgeFade =
          (1.0 - ((t - 1.0).clamp(0.0, 0.25) / 0.25)).clamp(0.0, 1.0);
      final int coreAlpha =
          ((active ? 250 : 165) * edgeFade).round().clamp(0, 255);
      final int haloAlpha =
          ((active ? 98 : 44) * edgeFade).round().clamp(0, 255);

      if (haloAlpha > 4) {
        canvas.drawLine(
          Offset(cx, top),
          Offset(cx, bottom),
          Paint()
            ..strokeWidth = 4.5
            ..strokeCap = StrokeCap.round
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withAlpha(0),
                color.withAlpha(haloAlpha),
                color.withAlpha(0),
              ],
              stops: const [0.0, 0.7, 1.0],
            ).createShader(rect),
        );
      }

      canvas.drawLine(
        Offset(cx, top),
        Offset(cx, bottom),
        Paint()
          ..strokeWidth = 1.9
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withAlpha(0),
              color.withAlpha(coreAlpha),
              Colors.white.withAlpha((coreAlpha * 0.92).round()),
            ],
            stops: const [0.0, 0.72, 1.0],
          ).createShader(rect),
      );
    }

    // 3. Subtle gliding downward chevron showing direction of PCM flow
    if (drawChevron && segLen > 18.0 && t <= 1.0) {
      final double y = startY + 5.0 + t * (segLen - 10.0);
      final double fade = math.sin(t.clamp(0.0, 1.0) * math.pi).clamp(0.0, 1.0);
      final int chevAlpha = ((active ? 235 : 135) * fade).round().clamp(0, 255);
      if (chevAlpha > 8) {
        final path = Path()
          ..moveTo(cx - 3.5, y - 3.0)
          ..lineTo(cx, y + 0.5)
          ..lineTo(cx + 3.5, y - 3.0);
        canvas.drawPath(
          path,
          Paint()
            ..color = color.withAlpha(chevAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.35
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width * 0.5;
    final double cardHeight = math.max(28.0, size.height - bottomGap);
    final double nodeCenterY = cardHeight * 0.5;
    const double nodeHalfH = 14.0;
    const double nodeHalfW = 14.0;

    final double rawT = flowAnimation.value;
    final double? transferT = animate ? signalTransferProgress(rawT) : null;
    final hitT = signalStageHitTime(stageIndex);
    final double hit = calculateSignalNodeActivation(
      flowProgress: rawT,
      stageIndex: stageIndex,
      animate: animate,
    );

    // 1. Incoming vertical segment: pulse hits this node's top edge at hitT
    if (!isFirst) {
      final double? tIn = _segmentProgress(
        transferT: transferT,
        startT: hitT - signalIncomingSpan,
        spanT: signalIncomingSpan,
      );
      _paintFlowingSegment(
        canvas,
        cx: cx,
        startY: 0.0,
        endY: math.max(0.0, nodeCenterY - nodeHalfH),
        color: topLineColor,
        t: tIn,
        drawChevron: false,
      );
    }

    // 2. Centered horizontal branch tap:
    //    - Stage 0 (Source): sweeps RIGHT -> LEFT out of Source box into Source icon
    //    - Stages 1..3: sweeps LEFT -> RIGHT from icon into card (terminating in Hardware Endpoint)
    final double branchStart = cx + nodeHalfW;
    final double branchEnd = size.width;
    canvas.drawLine(
      Offset(branchStart, nodeCenterY),
      Offset(branchEnd, nodeCenterY),
      Paint()
        ..color = branchColor.withAlpha(active ? 150 : 80)
        ..strokeWidth = 1.3,
    );
    if (animate && transferT != null) {
      final double? branchSweep = isFirst
          ? _segmentProgress(transferT: transferT, startT: 0.25, spanT: 0.04)
          : _segmentProgress(transferT: transferT, startT: hitT, spanT: 0.04);
      if (branchSweep != null && branchSweep <= 1.15) {
        final double p = branchSweep.clamp(0.0, 1.0);
        final double fade = math.sin(p * math.pi).clamp(0.0, 1.0);
        final double xFrom = isFirst ? branchEnd : branchStart;
        final double xTo = isFirst ? branchStart : branchEnd;
        final double xHead = xFrom + (xTo - xFrom) * p;
        final double xTail = xFrom + (xTo - xFrom) * (p - 0.55).clamp(0.0, 1.0);
        final double leftX = math.min(xHead, xTail);
        final double rightX = math.max(xHead, xTail);
        if (rightX - leftX > 0.5) {
          final Rect bRect =
              Rect.fromLTRB(leftX, nodeCenterY - 2, rightX, nodeCenterY + 2);
          canvas.drawLine(
            Offset(leftX, nodeCenterY),
            Offset(rightX, nodeCenterY),
            Paint()
              ..strokeWidth = 1.9
              ..strokeCap = StrokeCap.round
              ..shader = LinearGradient(
                begin: isFirst ? Alignment.centerRight : Alignment.centerLeft,
                end: isFirst ? Alignment.centerLeft : Alignment.centerRight,
                colors: [
                  branchColor.withAlpha(0),
                  Colors.white.withAlpha(((active ? 240 : 175) * (0.4 + 0.6 * fade)).round()),
                ],
              ).createShader(bRect),
          );
        }
      } else if (hit > 0.02) {
        canvas.drawLine(
          Offset(branchStart, nodeCenterY),
          Offset(branchEnd, nodeCenterY),
          Paint()
            ..color = Colors.white.withAlpha(((active ? 190 : 120) * hit).round())
            ..strokeWidth = 1.5,
        );
      }
    }

    // 3. Outgoing vertical segment: pulse departs this node's bottom edge at hitT
    if (!isLast) {
      final double? tOut = _segmentProgress(
        transferT: transferT,
        startT: hitT,
        spanT: signalOutgoingSpan,
      );
      _paintFlowingSegment(
        canvas,
        cx: cx,
        startY: math.min(size.height, nodeCenterY + nodeHalfH),
        endY: size.height,
        color: bottomLineColor,
        t: tOut,
        drawChevron: true,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CenteredLeftBusRailPainter oldDelegate) =>
      oldDelegate.stageIndex != stageIndex ||
      oldDelegate.isFirst != isFirst ||
      oldDelegate.isLast != isLast ||
      oldDelegate.bottomGap != bottomGap ||
      oldDelegate.topLineColor != topLineColor ||
      oldDelegate.bottomLineColor != bottomLineColor ||
      oldDelegate.branchColor != branchColor ||
      oldDelegate.active != active ||
      oldDelegate.animate != animate ||
      oldDelegate.flowAnimation != flowAnimation;
}

class _DriverOptionIconRow extends StatelessWidget {
  const _DriverOptionIconRow({
    required this.toggleKey,
    required this.title,
    required this.subtitle,
    required this.svg,
    required this.active,
    required this.accent,
    required this.isDark,
    required this.reduceMotion,
    required this.onTap,
    this.isLast = false,
  });

  final Key toggleKey;
  final String title;
  final String subtitle;
  final String svg;
  final bool active;
  final Color accent;
  final bool isDark;
  final bool reduceMotion;
  final VoidCallback onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(142) : const Color(0xFF565863);
    final idleFill =
        isDark ? Colors.white.withAlpha(12) : Colors.black.withAlpha(9);
    final idleBorder =
        isDark ? Colors.white.withAlpha(26) : Colors.black.withAlpha(20);

    return Padding(
      padding: EdgeInsets.only(top: 8.5, bottom: isLast ? 2.0 : 8.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: fg.withAlpha(232),
                    fontSize: 12.4,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 1.5),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: active ? accent.withAlpha(isDark ? 215 : 225) : muted,
                    fontSize: 10.4,
                    height: 1.22,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          MinxM3eSpringTap(
            key: toggleKey,
            semanticLabel: '$title, ${active ? 'enabled' : 'disabled'}',
            onTap: onTap,
            child: AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? accent.withAlpha(isDark ? 42 : 28)
                    : idleFill,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: active
                      ? accent.withAlpha(isDark ? 156 : 136)
                      : idleBorder,
                  width: active ? 1.0 : 0.75,
                ),
                boxShadow: active && isDark
                    ? [
                        BoxShadow(
                          color: accent.withAlpha(44),
                          blurRadius: 10,
                          spreadRadius: -2,
                        ),
                      ]
                    : null,
              ),
              child: SvgPicture.string(
                svg,
                width: 16.5,
                height: 16.5,
                fit: BoxFit.contain,
                colorFilter: ColorFilter.mode(
                  active ? accent : muted,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const String _kOptionDacFitSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3.5 12h2.2l2.1-5.2 2.9 10.4 2.7-7.4 1.9 4.2 1.6-2h3.6" stroke="#FFFFFF" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M16.8 5.2h3.4v3.4M7.2 18.8H3.8v-3.4" stroke="#FFFFFF" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" stroke-opacity="0.72"/>
</svg>''';

const String _kOptionFixedVolSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4.2 9.4h3.4l4.8-3.9c.65-.52 1.6-.06 1.6.78v11.44c0 .84-.95 1.3-1.6.78l-4.8-3.9H4.2a1.2 1.2 0 0 1-1.2-1.2v-2.8a1.2 1.2 0 0 1 1.2-1.2Z" fill="#FFFFFF" fill-opacity="0.2" stroke="#FFFFFF" stroke-width="1.65" stroke-linejoin="round"/>
  <path d="M17.0 8.5a4.8 4.8 0 0 1 0 7.0M19.6 6.0a8.4 8.4 0 0 1 0 12.0" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
</svg>''';

const String _kOptionLockSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="5.2" y="10.4" width="13.6" height="9.6" rx="2.4" fill="#FFFFFF" fill-opacity="0.18" stroke="#FFFFFF" stroke-width="1.65"/>
  <path d="M8.4 10.4V7.8a3.6 3.6 0 0 1 7.2 0v2.6" stroke="#FFFFFF" stroke-width="1.65" stroke-linecap="round"/>
  <path d="M12 14.2v2.4" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round"/>
</svg>''';

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.accent,
    required this.active,
    this.isDark = true,
  });

  final String label;
  final Color accent;
  final bool active;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final muted =
        isDark ? Colors.white.withAlpha(156) : const Color(0xFF565863);
    return Text(
      label,
      style: SkiftTheme.mono(
        color: active ? accent : muted,
        size: 8.8,
        weight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.label,
    required this.value,
    this.highlightError = false,
    this.isDark = true,
  });

  final String label;
  final String value;
  final bool highlightError;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(122) : const Color(0xFF565863);
    final errorInk =
        isDark ? const Color(0xFFFF7A8B) : const Color(0xFFDC2626);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: SkiftTheme.mono(
            color: muted,
            size: 7.8,
            weight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2.5),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: SkiftTheme.mono(
            color: highlightError ? errorInk : fg,
            size: 11.2,
            weight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// Impressive iOS-inspired Audio Fidelity Score hero instrument card modeled
/// after Skift / Auris: animated 270° graduated arc gauge with ambient bloom,
/// multi-color output route pill with transport icon, 4-axis mini meters, and
/// honest deductions.
class _IosAudioFidelityHeroCard extends StatelessWidget {
  const _IosAudioFidelityHeroCard({
    super.key,
    required this.report,
    required this.colors,
    required this.transportKind,
    required this.isDark,
    required this.reduceMotion,
  });

  final AudioPipelineReport report;
  final SignalPathFidelityColors colors;
  final SignalTransportKind transportKind;
  final bool isDark;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(154) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(22) : Colors.black.withAlpha(18);
    final amber =
        isDark ? const Color(0xFFFFB86B) : const Color(0xFFB45309);
    final breakdown = report.fidelityBreakdown;
    final topDeductions = report.fidelityDeductions.take(3).toList();

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  colors.glow.withAlpha(22),
                  Colors.white.withAlpha(10),
                ]
              : [
                  colors.glow.withAlpha(18),
                  Colors.black.withAlpha(7),
                ],
        ),
        border: Border.all(
          color: colors.primary.withAlpha(isDark ? 68 : 54),
          width: 0.85,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Animated 270° iOS circular fidelity arc gauge
              TweenAnimationBuilder<double>(
                tween: Tween<double>(
                  begin: reduceMotion ? report.fidelityScore.toDouble() : 0.0,
                  end: report.fidelityScore.toDouble(),
                ),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 680),
                curve: Curves.easeOutCubic,
                builder: (context, animatedScore, _) {
                  return SizedBox(
                    width: 84,
                    height: 84,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(84, 84),
                          painter: _IosFidelityGaugePainter(
                            progress: (animatedScore / 100.0).clamp(0.0, 1.0),
                            primary: colors.primary,
                            secondary: colors.secondary,
                            glow: colors.glow,
                            isDark: isDark,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              animatedScore.round().toString(),
                              key: const Key('signal_path_fidelity_number'),
                              style: context.text.headlineMedium?.copyWith(
                                color: colors.primary,
                                fontSize: 26,
                                height: 1.0,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.8,
                                fontFeatures: const [
                                  ui.FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '/ 100',
                              style: SkiftTheme.mono(
                                color: muted.withAlpha(isDark ? 140 : 180),
                                size: 8.8,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          'FIDELITY SCORE',
                          style: SkiftTheme.mono(
                            color: muted,
                            size: 9.0,
                            weight: FontWeight.w700,
                            letterSpacing: 1.25,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      report.fidelityGrade,
                      key: const Key('signal_path_fidelity_grade'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium?.copyWith(
                        color: fg,
                        fontSize: 17.5,
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          key: const Key('signal_path_fidelity_output_pill'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.pillFill,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: colors.pillBorder,
                              width: 0.75,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SignalTransportIcon(
                                key: Key(
                                  'signal_path_hero_transport_${transportKind.name}',
                                ),
                                kind: transportKind,
                                size: 12.5,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                report.fidelityOutputLabel,
                                style: context.text.labelMedium?.copyWith(
                                  color: colors.primary,
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          report.fidelityTier,
                          style: SkiftTheme.mono(
                            color: muted,
                            size: 8.4,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 4-axis iOS mini fidelity meters
          Row(
            children: [
              Expanded(
                child: _FidelityAxisMeter(
                  label: 'SRC',
                  value: breakdown.sourceScore,
                  max: 35,
                  accent: colors.primary,
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _FidelityAxisMeter(
                  label: 'RATE',
                  value: breakdown.resamplerScore,
                  max: 25,
                  accent: colors.primary,
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _FidelityAxisMeter(
                  label: 'DSP',
                  value: breakdown.dspScore,
                  max: 20,
                  accent: colors.primary,
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _FidelityAxisMeter(
                  label: 'PATH',
                  value: breakdown.transportScore,
                  max: 20,
                  accent: colors.primary,
                  isDark: isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 0.65, thickness: 0.65, color: hairline),
          const SizedBox(height: 8),
          if (topDeductions.isEmpty)
            Text(
              report.fidelitySummary.isNotEmpty
                  ? report.fidelitySummary
                  : 'No PCM conversion detected',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(
                color: fg.withAlpha(isDark ? 186 : 196),
                fontSize: 11.4,
                height: 1.32,
              ),
            )
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < topDeductions.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == topDeductions.length - 1 ? 0 : 4.5,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            topDeductions[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: fg.withAlpha(isDark ? 180 : 190),
                              fontSize: 11.2,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '−${topDeductions[i].points}',
                          style: SkiftTheme.mono(
                            color: amber,
                            size: 10.6,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          if (report.fidelityTip != null &&
              report.fidelityTip!.isNotEmpty) ...[
            const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 2.2,
                    decoration: BoxDecoration(
                      color: colors.primary.withAlpha(isDark ? 165 : 150),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      report.fidelityTip!,
                      key: const Key('signal_path_fidelity_tip'),
                      style: context.text.bodySmall?.copyWith(
                        color: muted,
                        fontSize: 10.9,
                        height: 1.32,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FidelityAxisMeter extends StatelessWidget {
  const _FidelityAxisMeter({
    required this.label,
    required this.value,
    required this.max,
    required this.accent,
    required this.isDark,
  });

  final String label;
  final int value;
  final int max;
  final Color accent;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final ratio = max > 0 ? (value / max).clamp(0.0, 1.0) : 0.0;
    final muted =
        isDark ? Colors.white.withAlpha(134) : const Color(0xFF565863);
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final barColor = ratio >= 0.85
        ? accent
        : (ratio >= 0.55
            ? (isDark ? const Color(0xFFFFB86B) : const Color(0xFFB45309))
            : (isDark ? const Color(0xFFFF7A8B) : const Color(0xFFDC2626)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkiftTheme.mono(
                  color: muted,
                  size: 7.8,
                  weight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Text(
              '$value/$max',
              style: SkiftTheme.mono(
                color: fg.withAlpha(isDark ? 204 : 210),
                size: 8.0,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 3.6,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: isDark
                      ? Colors.white.withAlpha(22)
                      : Colors.black.withAlpha(18),
                ),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: ratio,
                  child: ColoredBox(color: barColor),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Custom 270° iOS instrument arc gauge painter: graduated inner precision
/// micro-ticks, translucent base track, ambient radial bloom, multi-stop sweep
/// gradient arc, and crisp specular tip pip.
class _IosFidelityGaugePainter extends CustomPainter {
  const _IosFidelityGaugePainter({
    required this.progress,
    required this.primary,
    required this.secondary,
    required this.glow,
    required this.isDark,
  });

  final double progress;
  final Color primary;
  final Color secondary;
  final Color glow;
  final bool isDark;

  static const double _startDeg = 135.0;
  static const double _sweepDeg = 270.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 5.6;
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final arcRect = Rect.fromCircle(center: center, radius: radius);
    const startRad = _startDeg * math.pi / 180.0;
    const totalSweepRad = _sweepDeg * math.pi / 180.0;

    // 1. Precision inner iOS dial ticks
    const tickCount = 21;
    final tickInnerR = radius - 8.0;
    final tickOuterR = radius - 5.2;
    for (var i = 0; i < tickCount; i++) {
      final frac = i / (tickCount - 1);
      final angle = startRad + frac * totalSweepRad;
      final lit = frac <= progress + 0.01 && progress > 0.01;
      final isMajor = i % 5 == 0;
      final paint = Paint()
        ..color = lit
            ? primary.withAlpha(isMajor ? 150 : 95)
            : (isDark
                ? Colors.white.withAlpha(isMajor ? 40 : 22)
                : Colors.black.withAlpha(isMajor ? 34 : 18))
        ..strokeWidth = isMajor ? 1.2 : 0.85
        ..strokeCap = StrokeCap.round;
      final p0 = Offset(
        center.dx + math.cos(angle) * (isMajor ? tickInnerR - 1.2 : tickInnerR),
        center.dy + math.sin(angle) * (isMajor ? tickInnerR - 1.2 : tickInnerR),
      );
      final p1 = Offset(
        center.dx + math.cos(angle) * tickOuterR,
        center.dy + math.sin(angle) * tickOuterR,
      );
      canvas.drawLine(p0, p1, paint);
    }

    // 2. Background track arc
    final trackPaint = Paint()
      ..color = isDark
          ? Colors.white.withAlpha(28)
          : Colors.black.withAlpha(22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, startRad, totalSweepRad, false, trackPaint);

    final activeSweep = totalSweepRad * progress.clamp(0.0, 1.0);
    if (activeSweep <= 0.001) return;

    // 3. Soft ambient bloom halo
    final glowPaint = Paint()
      ..color = glow.withAlpha(isDark ? 48 : 34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 2.35
      ..strokeCap = StrokeCap.round
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 5.5);
    canvas.drawArc(arcRect, startRad, activeSweep, false, glowPaint);

    // 4. Luminous multi-stop sweep gradient arc
    final gradientShader = ui.Gradient.sweep(
      center,
      [
        secondary,
        primary,
        Color.lerp(primary, Colors.white, isDark ? 0.35 : 0.12) ?? primary,
      ],
      const [0.0, 0.55, 1.0],
      TileMode.clamp,
      0.0,
      totalSweepRad,
      Matrix4.rotationZ(startRad).storage,
    );
    final arcPaint = Paint()
      ..shader = gradientShader
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, startRad, activeSweep, false, arcPaint);

    // 5. Crisp specular tip highlight on canvas
    final tipAngle = startRad + activeSweep;
    final tip = Offset(
      center.dx + math.cos(tipAngle) * radius,
      center.dy + math.sin(tipAngle) * radius,
    );
    canvas.drawCircle(
      tip,
      strokeWidth * 0.42,
      Paint()..color = isDark ? Colors.white.withAlpha(235) : primary,
    );
  }

  @override
  bool shouldRepaint(covariant _IosFidelityGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.glow != glow ||
      oldDelegate.isDark != isDark;
}

/// Layer 3 presentation of the 5-stage [AudioPipelineReport] (Track Info,
/// Decoder, Resampler, DSP & Bit-Exact Verdict, Output Device) rendered in
/// Skift-inspired frosted glass ledger styling.
class _PipelineTelemetryLedger extends StatelessWidget {
  const _PipelineTelemetryLedger({
    super.key,
    required this.report,
    required this.colors,
    required this.transportKind,
    required this.isDark,
  });

  final AudioPipelineReport report;
  final SignalPathFidelityColors colors;
  final SignalTransportKind transportKind;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final muted =
        isDark ? Colors.white.withAlpha(148) : const Color(0xFF565863);
    final softFill =
        isDark ? Colors.white.withAlpha(12) : Colors.black.withAlpha(8);
    final hairline =
        isDark ? Colors.white.withAlpha(22) : Colors.black.withAlpha(18);
    final amber =
        isDark ? const Color(0xFFFFB86B) : const Color(0xFFB45309);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: softFill,
        border: Border.all(
          color: hairline,
          width: 0.75,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'PIPELINE TELEMETRY',
                  style: SkiftTheme.mono(
                    color: muted,
                    size: 9.4,
                    weight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              _StatusBadge(
                label: report.isBitExactPositive ? 'BIT-EXACT' : 'ALTERED',
                accent: report.isBitExactPositive ? colors.primary : amber,
                active: true,
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 8),
          _LedgerGroup(
            title: 'TRACK INFO',
            entries: report.sourceEntries,
            positiveAccent: colors.primary,
            isDark: isDark,
          ),
          _LedgerGroup(
            title: 'DECODER',
            entries: report.decoderEntries,
            positiveAccent: colors.primary,
            isDark: isDark,
          ),
          _LedgerGroup(
            title: 'RESAMPLER',
            entries: report.resamplerEntries,
            positiveAccent: colors.primary,
            isDark: isDark,
          ),
          _LedgerGroup(
            title: 'DSP & VERDICT',
            entries: report.dspEntries,
            positiveAccent: colors.primary,
            isDark: isDark,
          ),
          _LedgerGroup(
            title: 'OUTPUT DEVICE',
            entries: report.outputEntries,
            positiveAccent: colors.primary,
            transportKind: transportKind,
            isDark: isDark,
            note: report.usbCapabilityNote,
            isLast: true,
          ),
        ],
      ),
    );
  }
}

class _LedgerGroup extends StatelessWidget {
  const _LedgerGroup({
    required this.title,
    required this.entries,
    required this.positiveAccent,
    required this.isDark,
    this.transportKind,
    this.note,
    this.isLast = false,
  });

  final String title;
  final List<PipelineSpecEntry> entries;
  final Color positiveAccent;
  final bool isDark;
  final SignalTransportKind? transportKind;
  final String? note;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? Colors.white : const Color(0xFF0E1015);
    final muted =
        isDark ? Colors.white.withAlpha(132) : const Color(0xFF565863);
    final hairline =
        isDark ? Colors.white.withAlpha(18) : Colors.black.withAlpha(15);
    final amber =
        isDark ? const Color(0xFFFFB86B) : const Color(0xFFB45309);

    return Container(
      padding: EdgeInsets.only(top: 7.5, bottom: isLast ? 0 : 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: hairline, width: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: SkiftTheme.mono(
              color: muted.withAlpha(isDark ? 128 : 175),
              size: 8.4,
              weight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 5),
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 3.5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(
                      entry.label,
                      style: SkiftTheme.mono(
                        color: muted,
                        size: 9.2,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: transportKind != null && entry.label == 'Route'
                        ? Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              SignalTransportIcon(
                                kind: transportKind!,
                                size: 12.0,
                                color: positiveAccent,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  entry.value,
                                  textAlign: TextAlign.right,
                                  style: SkiftTheme.mono(
                                    color: switch (entry.highlight) {
                                      PipelineHighlight.positive =>
                                        positiveAccent,
                                      PipelineHighlight.warning => amber,
                                      PipelineHighlight.neutral =>
                                        fg.withAlpha(226),
                                    },
                                    size: 9.4,
                                    weight: entry.highlight ==
                                            PipelineHighlight.neutral
                                        ? FontWeight.w600
                                        : FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Text(
                            entry.value,
                            textAlign: TextAlign.right,
                            style: SkiftTheme.mono(
                              color: switch (entry.highlight) {
                                PipelineHighlight.positive => positiveAccent,
                                PipelineHighlight.warning => amber,
                                PipelineHighlight.neutral => fg.withAlpha(226),
                              },
                              size: 9.4,
                              weight:
                                  entry.highlight == PipelineHighlight.neutral
                                      ? FontWeight.w600
                                      : FontWeight.w700,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          if (note != null) ...[
            const SizedBox(height: 3),
            Text(
              note!,
              style: context.text.bodySmall?.copyWith(
                color: muted.withAlpha(isDark ? 125 : 165),
                fontSize: 9.2,
                height: 1.25,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
