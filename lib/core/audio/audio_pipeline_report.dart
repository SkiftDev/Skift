/*
 * Includes a Dart adaptation of ReChord AudioFidelity, derived from Auris by OreoMuncher45.
 * Copyright (C) 2026 BitChord Project and Auris contributors.
 * Upstream AudioFidelity.kt is licensed under GPL-3.0-or-later.
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
import '../models/audio_fx_state.dart';
import '../models/media_track.dart';
import '../network/resolved_audio_stream.dart';
import 'audio_engine_telemetry.dart';
import 'flac_authenticity/flac_authenticity_models.dart';

/// Key-value row rendered inside Skift's hardware signal-path cards.
class PipelineSpecEntry {
  const PipelineSpecEntry(
    this.label,
    this.value, {
    this.highlight = PipelineHighlight.neutral,
  });

  final String label;
  final String value;
  final PipelineHighlight highlight;
}

enum PipelineHighlight { neutral, positive, warning }

/// Exact Skift `AudioFidelity.Verification` tri-state.
enum AudioFidelityVerification { verified, unverified, modified }

/// Exact Skift `VerificationTier` for exclusive / direct transports.
enum AudioVerificationTier {
  verified,
  directUnverified,
  platformRequested,
  exclusiveRequested,
  directRequested;

  static AudioVerificationTier? fromNative(String? raw) =>
      switch (raw?.trim().toUpperCase()) {
        'VERIFIED' => AudioVerificationTier.verified,
        'DIRECT_UNVERIFIED' => AudioVerificationTier.directUnverified,
        'PLATFORM_REQUESTED' => AudioVerificationTier.platformRequested,
        'EXCLUSIVE_REQUESTED' => AudioVerificationTier.exclusiveRequested,
        'DIRECT_REQUESTED' => AudioVerificationTier.directRequested,
        _ => null,
      };
}

/// Semantic output-path fidelity profile used to assign distinct audiophile
/// colors for different bit-perfect and device audio outputs.
enum AudioFidelityProfile {
  /// Verified integer-exact / raw DSD Direct USB DAC (`dev.usbdac` v0.2.6).
  usbDirectVerified,

  /// Direct USB path active while syncing or awaiting hardware frame advance.
  usbDirectActive,

  /// AAudio / Oboe Exclusive mixer-free wired or DAP output (platform-managed).
  aaudioExclusive,

  /// Android 14+ AudioMixerAttributes bit-perfect USB mixer route.
  androidBitPerfectMixer,

  /// Direct/exclusive DAC active with Kaiser-sinc + TPDF format conversion.
  dacLimited,

  /// Wired, Direct PCM, or HDMI Hi-Res PCM preserved path.
  wiredHiRes,

  /// Lossless Bluetooth (aptX Lossless).
  bluetoothLossless,

  /// Wireless Bluetooth codec (LDAC, LHDC, aptX, AAC, SBC).
  bluetoothCodec,

  /// Unmodified Standard OS output with clean PCM preservation.
  standardClean,

  /// DSP-modified, resampled, or precision-narrowed playback path.
  modified,

  /// Severely degraded or muted path.
  degraded,
}

/// Individual score deduction explaining what altered fidelity in the signal path.
class FidelityDeduction {
  const FidelityDeduction({
    required this.label,
    required this.points,
  });

  final String label;
  final int points;
}

/// 4-axis breakdown of the 0–100 signal-path fidelity score for UI gauges,
/// summing to the exact Skift `AudioFidelity.Assessment.score`.
class PipelineFidelityBreakdown {
  const PipelineFidelityBreakdown({
    required this.sourceScore,
    required this.resamplerScore,
    required this.dspScore,
    required this.transportScore,
    this.stabilityPenalty = 0,
    this.maxCap = 100,
  });

  final int sourceScore;
  final int resamplerScore;
  final int dspScore;
  final int transportScore;
  final int stabilityPenalty;
  final int maxCap;

  int get total =>
      (sourceScore + resamplerScore + dspScore + transportScore - stabilityPenalty)
          .clamp(0, maxCap);
}

/// Layer 2 (Domain Model & Pure Evaluator): transforms raw Layer 1 Android
/// probe + bit-perfect telemetry + Flutter playback/FX state into an immutable
/// 5-stage pipeline inspection report using Skift exact `AudioFidelity`
/// and `AudioPipelineDialog.bitExactVerdict` scoring and verification logic.
class AudioPipelineReport {
  const AudioPipelineReport({
    required this.sourceEntries,
    required this.decoderEntries,
    required this.resamplerEntries,
    required this.dspEntries,
    required this.outputEntries,
    required this.bitExactVerdict,
    required this.isBitExactPositive,
    required this.directStatusText,
    required this.activeFxTags,
    required this.isLossless,
    required this.codec,
    required this.sourceRateHz,
    required this.sourceBits,
    required this.sourceChannels,
    required this.sourceBitrateKbps,
    required this.outRateHz,
    required this.isPassthrough,
    this.fidelityScore = 0,
    this.fidelityTier = 'UNKNOWN',
    this.fidelitySummary = '',
    this.fidelityTip,
    this.fidelityProfile = AudioFidelityProfile.standardClean,
    this.fidelityGrade = 'Original Quality',
    this.fidelityOutputLabel = 'Standard Output',
    this.fidelityVerification = AudioFidelityVerification.unverified,
    this.bitPerfectVerified = false,
    this.fidelityDeductions = const <FidelityDeduction>[],
    this.fidelityBreakdown = const PipelineFidelityBreakdown(
      sourceScore: 0,
      resamplerScore: 0,
      dspScore: 0,
      transportScore: 0,
    ),
    this.usbCapabilityNote,
  });

  // Exact Skift AudioFidelity deduction constants.
  static const int bluetoothCodecPoints = 12;
  static const int narrowEncodingPoints = 12;
  static const int resamplePoints = 8;
  static const int lostFramesPoints = 8;
  static const int dsdConversionPoints = 6;
  static const int softwareVolumePoints = 4;
  static const int loudnessPoints = 4;
  static const int equalizerPoints = 8;
  static const int spatialPoints = 8;
  static const int extraDspStagePoints = 8;
  static const int silentIntroGraceMs = 1500;

  // Exact Skift grades and output labels.
  static const String gradeBitPerfect = 'Bit-Perfect';
  static const String gradeDirect = 'Direct Output';
  static const String gradeOriginal = 'Original Quality';
  static const String gradeChecking = 'Checking Output';

  static const String labelDirectUsb = 'Direct USB';
  static const String labelNativeDsd = 'Native DSD';
  static const String labelUsbDop = 'USB DoP';
  static const String labelAndroidUsb = 'Android 14+ USB';
  static const String labelAAudioExclusive = 'AAudio Exclusive';
  static const String labelDirectPcm = 'Direct PCM';
  static const String labelUsbAudio = 'USB Audio';
  static const String labelWiredHiRes = 'Wired Hi-Res';
  static const String labelHdmiHiRes = 'HDMI Hi-Res';
  static const String labelBluetooth = 'Bluetooth';
  static const String labelConverted = 'Converted';
  static const String labelStandard = 'Standard Output';

  final List<PipelineSpecEntry> sourceEntries;
  final List<PipelineSpecEntry> decoderEntries;
  final List<PipelineSpecEntry> resamplerEntries;
  final List<PipelineSpecEntry> dspEntries;
  final List<PipelineSpecEntry> outputEntries;
  final String bitExactVerdict;
  final bool isBitExactPositive;
  final String directStatusText;
  final List<String> activeFxTags;
  final bool isLossless;
  final String codec;
  final int sourceRateHz;
  final int sourceBits;
  final int sourceChannels;
  final int sourceBitrateKbps;
  final int outRateHz;
  final bool isPassthrough;
  final int fidelityScore;
  final String fidelityTier;
  final String fidelitySummary;
  final String? fidelityTip;
  final AudioFidelityProfile fidelityProfile;
  final String fidelityGrade;
  final String fidelityOutputLabel;
  final AudioFidelityVerification fidelityVerification;
  final bool bitPerfectVerified;
  final List<FidelityDeduction> fidelityDeductions;
  final PipelineFidelityBreakdown fidelityBreakdown;
  final String? usbCapabilityNote;

  /// Exact Skift `LosslessOutput.isBitExactBluetoothCodec` check:
  /// only aptX Lossless carries PCM bit-exact over A2DP.
  static bool isBitExactBluetoothCodec(String? name) {
    if (name == null || name.isEmpty) return false;
    final upper = name.toUpperCase();
    return upper.contains('APTX') && upper.contains('LOSSLESS');
  }

  /// Exact Skift `UsbdacTelemetry.dsdRateShortLabel` mapping.
  static String dsdRateShortLabel(int? dsdBitRate) => switch (dsdBitRate) {
        2822400 || 3072000 => 'DSD64',
        5644800 || 6144000 => 'DSD128',
        11289600 || 12288000 => 'DSD256',
        22579200 || 24576000 => 'DSD512',
        45158400 || 49152000 => 'DSD1024',
        _ => 'DSD',
      };

  static AudioPipelineReport evaluate({
    required AudioEngineTelemetry telemetry,
    required AudioFxState fx,
    required double playerVolume,
    ResolvedAudioStream? activeStream,
    MediaTrack? track,
    FlacAuthenticityResult? flacVerdict,
  }) {
    final isLossless =
        activeStream != null ? activeStream.isLossless : telemetry.isSourceLossless;
    final codec = activeStream != null
        ? (activeStream.isLossless
            ? (activeStream.codec.isNotEmpty
                ? activeStream.codec.toUpperCase()
                : 'FLAC')
            : (activeStream.codec.isNotEmpty
                ? activeStream.codec.toUpperCase()
                : activeStream.resolvedContainer.toUpperCase()))
        : telemetry.codecName.toUpperCase();
    final container = activeStream?.resolvedContainer.toUpperCase() ?? '';
    final formatLabel =
        container.isNotEmpty && container != codec ? '$codec ($container)' : codec;

    final isExclusiveActive = !telemetry.openingUsb &&
        (telemetry.isDirectActive ||
            (telemetry.isDirectOutput && telemetry.isBitPerfectActive));

    final normalizedDsdMode = telemetry.dsdMode.trim().toUpperCase();
    final pcmToDsdActive = isExclusiveActive && telemetry.pcmToDsdActive;
    final outputDsdMode = isExclusiveActive &&
            (normalizedDsdMode == 'NATIVE_DSD' || normalizedDsdMode == 'DOP')
        ? normalizedDsdMode
        : null;
    final outputDsdActive = outputDsdMode != null;
    final rawDsdMode = pcmToDsdActive ? null : outputDsdMode;
    final rawDsdActive = rawDsdMode != null;
    final isDsd = !pcmToDsdActive &&
        (rawDsdActive ||
            telemetry.dsdBitRate > 0 ||
            codec.contains('DSD') ||
            (activeStream?.mimeType.toLowerCase().startsWith('audio/dsd') ??
                false) ||
            (activeStream?.mimeType.toLowerCase() == 'audio/x-skift-dsd'));
    final effectiveDsdBitRate = telemetry.dsdBitRate > 0
        ? telemetry.dsdBitRate
        : (isDsd && activeStream != null && activeStream.sampleRateHz >= 2822400
            ? activeStream.sampleRateHz
            : 0);

    final sourceRateHz = isExclusiveActive && telemetry.sourceSampleRate > 0
        ? telemetry.sourceSampleRate
        : (activeStream != null && activeStream.sampleRateHz > 0
            ? activeStream.sampleRateHz
            : (telemetry.decoderSampleRateHz > 0
                ? telemetry.decoderSampleRateHz
                : telemetry.sourceSampleRate));
    final sourceBits = rawDsdActive
        ? 1
        : (isExclusiveActive && telemetry.sourceBitDepth > 0
            ? telemetry.sourceBitDepth
            : (activeStream != null && activeStream.bitDepth > 0
                ? activeStream.bitDepth
                : telemetry.sourceBitDepth));
    final sourceChannels = activeStream != null && activeStream.channels > 0
        ? activeStream.channels
        : (telemetry.decoderChannelCount > 0
            ? telemetry.decoderChannelCount
            : telemetry.sourceChannels);
    final sourceBitrateKbps = activeStream != null && activeStream.bitrateKbps > 0
        ? activeStream.bitrateKbps
        : telemetry.bitrateKbps;

    final sourceProviderName = _formatSourceName(activeStream, track);
    final pcmDataRateKbps = rawDsdActive && effectiveDsdBitRate > 0
        ? ((effectiveDsdBitRate * sourceChannels) / 1000).round()
        : (sourceRateHz > 0 && sourceChannels > 0
            ? ((sourceRateHz * (isLossless ? sourceBits : 16) * sourceChannels) /
                    1000)
                .round()
            : 0);
    final channelsLabel = switch (sourceChannels) {
      1 => 'Mono',
      2 => 'Stereo',
      _ => '$sourceChannels (Surround)',
    };

    // 1. Source / Track Info
    final sourceEntries = <PipelineSpecEntry>[
      PipelineSpecEntry('Source', sourceProviderName),
      PipelineSpecEntry('Format', formatLabel),
      PipelineSpecEntry(
        'Bit Depth',
        rawDsdActive ? '1-bit (DSD)' : (isLossless ? '$sourceBits-bit' : '—'),
      ),
      PipelineSpecEntry(
        'Sample Rate',
        rawDsdActive && effectiveDsdBitRate > 0
            ? '${dsdRateShortLabel(effectiveDsdBitRate)} (${formatSampleRateKhz(effectiveDsdBitRate)})'
            : formatSampleRateKhz(sourceRateHz),
      ),
      PipelineSpecEntry(
        'Bitrate',
        sourceBitrateKbps > 0 ? '$sourceBitrateKbps kbps' : '—',
      ),
      PipelineSpecEntry(
        'PCM Data Rate',
        pcmDataRateKbps > 0 ? '$pcmDataRateKbps kbps' : '—',
      ),
      PipelineSpecEntry('Channels', channelsLabel),
    ];

    // 2. Decoder
    final rawDecoderName = telemetry.decoderName;
    final decoderName = rawDsdMode == 'NATIVE_DSD'
        ? 'Native DSD passthrough'
        : (rawDsdMode == 'DOP'
            ? 'DoP (DSD over PCM)'
            : (isDsd
                ? 'DSD to PCM (FIR decimator)'
                : (rawDecoderName != null &&
                        rawDecoderName.isNotEmpty &&
                        _isDecoderCompatibleWithSource(
                          decoderName: rawDecoderName,
                          codec: codec,
                          isLossless: isLossless,
                        )
                    ? rawDecoderName
                    : 'Media3 AudioDecoder')));
    final decoderOutFormat = rawDsdActive
        ? '${dsdRateShortLabel(effectiveDsdBitRate)} / ${formatSampleRateKhz(effectiveDsdBitRate > 0 ? effectiveDsdBitRate : sourceRateHz)}'
        : (telemetry.decoderOutputEncoding?.isNotEmpty == true
            ? telemetry.decoderOutputEncoding!
            : (isLossless && sourceBits >= 24 ? 'PCM$sourceBits' : 'PCM16'));
    final decoderEntries = <PipelineSpecEntry>[
      PipelineSpecEntry('Decoder', decoderName),
      PipelineSpecEntry('Output Format', decoderOutFormat),
    ];

    // 3. Resampler.
    final comparableAudioTrackRate =
        !isExclusiveActive && telemetry.audioTrackMatchesSource
            ? telemetry.actualOutputSampleRateHz
            : 0;
    final effectiveOutputExactKnown = !isExclusiveActive &&
        telemetry.audioTrackMatchesSource &&
        telemetry.outputExactKnown;
    final effectiveOutputExact = !isExclusiveActive &&
        telemetry.audioTrackMatchesSource &&
        telemetry.outputExact;
    final effectiveOutputExactDetail =
        effectiveOutputExactKnown ? telemetry.outputExactDetail : null;

    final outRateHz = (rawDsdActive || pcmToDsdActive)
        ? (effectiveDsdBitRate > 0 ? effectiveDsdBitRate : telemetry.outputSampleRate)
        : (isExclusiveActive
            ? telemetry.outputSampleRate
            : (comparableAudioTrackRate > 0
                ? comparableAudioTrackRate
                : (telemetry.audioTrackMatchesSource &&
                        telemetry.outputSampleRate > 0
                    ? telemetry.outputSampleRate
                    : 0)));
    final isPassthrough = rawDsdActive ||
        (!pcmToDsdActive &&
            sourceRateHz > 0 &&
            outRateHz > 0 &&
            sourceRateHz == outRateHz);
    final isBitDepthTruncated = (rawDsdActive || pcmToDsdActive)
        ? false
        : (isExclusiveActive
            ? (sourceBits > 0 &&
                telemetry.outputBitDepth > 0 &&
                telemetry.outputBitDepth < sourceBits)
            : (effectiveOutputExactKnown && !effectiveOutputExact));
    final displayInRate = rawDsdActive && effectiveDsdBitRate > 0
        ? formatSampleRateKhz(effectiveDsdBitRate)
        : formatSampleRateKhz(sourceRateHz);
    final displayOutRate = pcmToDsdActive && effectiveDsdBitRate > 0
        ? '${dsdRateShortLabel(effectiveDsdBitRate)} (${formatSampleRateKhz(effectiveDsdBitRate)})'
        : (outRateHz > 0 ? formatSampleRateKhz(outRateHz) : '—');
    final ioRate = '$displayInRate → $displayOutRate';
    final resamplerType = telemetry.pcmToDsdActive
        ? '5th-Order SDM (PCM → DSD)'
        : (rawDsdActive
            ? 'None'
            : (isDsd
                ? 'FIR decimation (${telemetry.dsdPcmCutoffHz ~/ 1000} kHz LPF)'
                : (telemetry.oversamplingActive || telemetry.isDacLimited
                    ? '${_formatFilterLabel(telemetry.resamplerFilter)} + ${_formatDitherLabel(telemetry.ditherMode)}'
                    : (outRateHz <= 0
                        ? '—'
                        : (isPassthrough ? 'None' : 'Resampler')))));
    final resamplerCutoff = !rawDsdActive && isDsd
        ? '${telemetry.dsdPcmCutoffHz ~/ 1000} kHz${telemetry.dsdPcmGainDb > 0 ? ' · +${telemetry.dsdPcmGainDb} dB SACD' : ''}'
        : (telemetry.resamplerFilter == 'apodizing'
            ? '90.8% Nyquist (Apodizing)'
            : (telemetry.oversamplingActive || telemetry.isDacLimited
                ? '96% Nyquist'
                : '—'));
    final resamplerQuality = telemetry.pcmToDsdActive
        ? 'Modulated (${dsdRateShortLabel(effectiveDsdBitRate)})'
        : (rawDsdActive
            ? 'Passthrough (${dsdRateShortLabel(effectiveDsdBitRate)})'
            : (outRateHz <= 0
                ? '—'
                : (telemetry.oversamplingActive
                    ? 'Oversampled (${telemetry.oversamplingMode.toUpperCase()})'
                    : (isPassthrough
                        ? (isBitDepthTruncated
                            ? 'Rate Passthrough ($sourceBits→${telemetry.outputBitDepth}-bit)'
                            : 'Passthrough')
                        : 'Resampled'))));

    final resamplerEntries = <PipelineSpecEntry>[
      PipelineSpecEntry('I/O Rate', ioRate),
      PipelineSpecEntry('Type', resamplerType),
      if (telemetry.isDacLimited ||
          telemetry.oversamplingActive ||
          (!rawDsdActive && isDsd))
        PipelineSpecEntry('Cutoff', resamplerCutoff),
      PipelineSpecEntry(
        'Quality',
        resamplerQuality,
        highlight: isPassthrough && !isBitDepthTruncated
            ? PipelineHighlight.positive
            : PipelineHighlight.warning,
      ),
    ];

    // 4. DSP & System/External FX & Bit-Exact Verdict
    final activeFxTags = _collectActiveFxTags(
      fx,
      playerVolume,
      systemEqActive: !isExclusiveActive && telemetry.systemEqActive,
      rootAudioEffectActive:
          !isExclusiveActive && telemetry.rootAudioEffectActive,
      preciseVolumeScale: isExclusiveActive ? 1.0 : telemetry.preciseVolumeScale,
    );
    final dspBypassed = isExclusiveActive || telemetry.openingUsb || fx.masterBypass;
    final eqActive = !dspBypassed &&
        (fx.eqBands.any((g) => g.abs() > 0.1) || fx.activeAutoEq != null);
    final spatialActive = (!dspBypassed &&
            (fx.spatialAudioService != SpatialAudioService.off ||
                fx.spatial8d ||
                (fx.stereoWidth - 1.0).abs() > 0.02 ||
                fx.crossfeedLevel > 0.01)) ||
        (!isExclusiveActive &&
            !telemetry.openingUsb &&
            telemetry.systemSpatializerActive);
    final preciseVolumeActive = !isExclusiveActive &&
        !telemetry.openingUsb &&
        (telemetry.preciseVolumeScale - 1.0).abs() > 0.002;
    final ispHeadroomActive = !dspBypassed && fx.autoIspHeadroom;
    final loudnessActive = (!dspBypassed &&
            (fx.compMix > 0.01 ||
                (playerVolume - 1.0).abs() > 0.01 ||
                fx.autoIspHeadroom)) ||
        preciseVolumeActive;
    final speedPitchActive = !dspBypassed &&
        ((fx.speed - 1.0).abs() > 0.01 || (fx.pitch - 1.0).abs() > 0.01);
    final reverbActive = !dspBypassed && fx.reverbWet > 0.01;
    final delayActive = !dspBypassed && fx.delayMix > 0.01;
    final toneActive = !dspBypassed &&
        (fx.bassGainDb.abs() > 0.1 || fx.trebleGainDb.abs() > 0.1);
    final systemEqActive =
        !isExclusiveActive && !telemetry.openingUsb && telemetry.systemEqActive;
    final rootAudioEffectActive = !isExclusiveActive &&
        !telemetry.openingUsb &&
        telemetry.rootAudioEffectActive;
    final channelChanged = !isExclusiveActive &&
        !telemetry.openingUsb &&
        telemetry.audioTrackMatchesSource &&
        telemetry.actualOutputChannelCount > 0 &&
        sourceChannels > 0 &&
        telemetry.actualOutputChannelCount != sourceChannels;

    final effectiveTier = _resolveVerificationTier(
      telemetry: telemetry,
      isExclusiveActive: isExclusiveActive,
    );

    final routeUpper = (isExclusiveActive || telemetry.openingUsb) &&
            (telemetry.outputMode == AudioOutputMode.usbDirect ||
                telemetry.outputMode == AudioOutputMode.androidMixer)
        ? 'USB'
        : (isExclusiveActive &&
                (telemetry.outputMode == AudioOutputMode.aaudioExclusive ||
                    telemetry.outputMode == AudioOutputMode.directPcm)
            ? 'WIRED'
            : telemetry.routeKind.trim().toUpperCase());
    final isBluetooth = routeUpper == 'BLUETOOTH';

    final verdict = _computeBitExactVerdict(
      telemetry: telemetry,
      effectiveTier: effectiveTier,
      isExclusiveActive: isExclusiveActive,
      isDsd: isDsd,
      pcmToDsdActive: pcmToDsdActive,
      rawDsdMode: rawDsdMode,
      effectiveDsdBitRate: effectiveDsdBitRate,
      sourceRateHz: sourceRateHz,
      sourceBits: sourceBits,
      outRateHz: outRateHz,
      outputExactKnown: effectiveOutputExactKnown,
      outputExact: effectiveOutputExact,
      outputExactDetail: effectiveOutputExactDetail,
      channelChanged: channelChanged,
      loudnessActive: loudnessActive,
      ispHeadroomActive: ispHeadroomActive,
      preciseVolumeActive: preciseVolumeActive,
      eqActive: eqActive,
      spatialActive: spatialActive,
      systemEqActive: systemEqActive,
      rootAudioEffectActive: rootAudioEffectActive,
      extraDspActive: speedPitchActive || reverbActive || delayActive || toneActive,
      isBluetooth: isBluetooth,
    );

    // The normal Android chain uses double arithmetic with every effect active.
    // Dither is a property of the final conversion, not of the filter stages.
    final dspPcmFormat = (isExclusiveActive || telemetry.openingUsb || fx.masterBypass)
        ? 'Bypassed'
        : (telemetry.outputBitDepth == 16
            ? (telemetry.ditherMode == 'tpdf'
                ? '64-bit Double (TPDF)'
                : '64-bit Double (shaped TPDF)')
            : '64-bit Double');
    final eqText = (isExclusiveActive || telemetry.openingUsb)
        ? 'Bypassed'
        : (systemEqActive
            ? 'System EQ Active'
            : (fx.masterBypass
                ? 'Bypassed'
                : (fx.activeAutoEq != null
                    ? 'AutoEQ'
                    : (eqActive ? '10-Band Active' : 'Flat'))));
    final spatialText = dspBypassed
        ? 'Bypassed'
        : (fx.spatialAudioService != SpatialAudioService.off
            ? fx.spatialAudioService.displayName
            : (fx.spatial8d
                ? '8D Active'
                : (fx.crossfeedLevel > 0.01
                    ? 'BS2B ${_formatBs2bPresetLabel(fx.crossfeedPreset)} (${(fx.crossfeedLevel * 100).round()}%)'
                    : '${(fx.stereoWidth * 100).round()}%')));
    final effectiveGainScale = playerVolume * telemetry.preciseVolumeScale;
    final loudnessText = (isExclusiveActive || telemetry.openingUsb)
        ? 'Bypassed'
        : (effectiveGainScale > 1.005
            ? 'Maximizer ${(effectiveGainScale * 100).round()}%'
            : (effectiveGainScale < 0.995
                ? (preciseVolumeActive
                    ? 'Precise Vol ${(effectiveGainScale * 100).round()}%'
                    : 'SW Gain ${(effectiveGainScale * 100).round()}%')
                : (ispHeadroomActive ? 'ISP Headroom (-3.0 dB)' : 'Unity')));
    final outputApi = switch (telemetry.outputMode) {
      AudioOutputMode.usbDirect => 'Direct USB',
      AudioOutputMode.aaudioExclusive => 'AAudio exclusive',
      AudioOutputMode.androidMixer => 'Android 14+ USB',
      AudioOutputMode.directPcm => 'Direct Hi-Res PCM',
      AudioOutputMode.standard => 'AudioTrack',
    };

    final dspEntries = <PipelineSpecEntry>[
      PipelineSpecEntry('PCM Format', dspPcmFormat),
      PipelineSpecEntry(
        'Sample Rate',
        outRateHz > 0 ? formatSampleRateKhz(outRateHz) : formatSampleRateKhz(sourceRateHz),
      ),
      PipelineSpecEntry('Gain / Loudness', loudnessText),
      PipelineSpecEntry('EQ', eqText),
      PipelineSpecEntry('Stereo / Spatial', spatialText),
      if (rootAudioEffectActive)
        const PipelineSpecEntry(
          'Root DSP',
          'Active (liblarrbi_fx)',
          highlight: PipelineHighlight.warning,
        ),
      PipelineSpecEntry('Output API', outputApi),
      PipelineSpecEntry(
        'Bit-Exact',
        verdict.text,
        highlight: verdict.positive
            ? PipelineHighlight.positive
            : PipelineHighlight.warning,
      ),
    ];

    // 5. Output Device
    final resolvedDeviceName = (isExclusiveActive || telemetry.openingUsb)
        ? telemetry.deviceName
        : (telemetry.routeDeviceName?.isNotEmpty == true
            ? telemetry.routeDeviceName!
            : telemetry.deviceName);
    final transportLabel = (isExclusiveActive || telemetry.openingUsb)
        ? (telemetry.driverLabel.isNotEmpty
            ? telemetry.driverLabel
            : outputApi)
        : (telemetry.routeTransportLabel?.isNotEmpty == true
            ? telemetry.routeTransportLabel!
            : 'System Output');
    final directText = _directStatusText(
      activeDriver: (isExclusiveActive || telemetry.openingUsb) ? transportLabel : null,
      directPlaybackSupported: telemetry.directPlaybackSupported,
    );
    final outputEncodingLabel = outputDsdActive
        ? (outputDsdMode == 'NATIVE_DSD' ? 'Native DSD' : 'DoP')
        : ((isExclusiveActive || telemetry.openingUsb)
            ? 'PCM${telemetry.outputBitDepth}'
            : (telemetry.audioTrackMatchesSource &&
                    telemetry.actualOutputEncoding?.isNotEmpty == true
                ? telemetry.actualOutputEncoding!
                : 'PCM${telemetry.outputBitDepth}'));
    final outputFormatLabel = outputDsdActive
        ? '$outputEncodingLabel / ${dsdRateShortLabel(effectiveDsdBitRate)}'
        : '$outputEncodingLabel / ${outRateHz > 0 ? formatSampleRateKhz(outRateHz) : '—'}';
    final systemLine = (isExclusiveActive || telemetry.openingUsb)
        ? (telemetry.isDacLimited
            ? 'Bypassed (DAC max)'
            : 'Bypassed (bit-perfect)')
        : 'AudioFlinger Mixer ${formatSampleRateKhz(telemetry.systemMixerRateHz)}';

    final btCodecDisplay = () {
      final name = telemetry.bluetoothCodec?.trim();
      if (name == null || name.isEmpty) return 'System Managed';
      final mode = telemetry.bluetoothCodecMode?.trim();
      if (mode != null && mode.isNotEmpty) return '$name ($mode)';
      return name;
    }();

    final outputEntries = <PipelineSpecEntry>[
      PipelineSpecEntry('Device', resolvedDeviceName),
      PipelineSpecEntry('Route', routeUpper),
      PipelineSpecEntry('Transport', transportLabel),
      PipelineSpecEntry(
        'Direct',
        directText,
        highlight: (isExclusiveActive || telemetry.openingUsb)
            ? PipelineHighlight.positive
            : PipelineHighlight.neutral,
      ),
      PipelineSpecEntry(
        (isExclusiveActive || telemetry.openingUsb) ? 'Output' : 'AudioTrack',
        outputFormatLabel,
      ),
      PipelineSpecEntry('System', systemLine),
      if ((isExclusiveActive || telemetry.openingUsb) &&
          telemetry.outputMode == AudioOutputMode.usbDirect) ...[
        PipelineSpecEntry(
          'USB Volume',
          telemetry.isHardwareVolume
              ? 'DAC hardware (${telemetry.hardwareVolumePercent}%)'
              : (telemetry.isSoftwareVolume
                  ? (telemetry.appliedGain <= 0.0
                      ? 'Software (Muted)'
                      : 'Software (${telemetry.hardwareVolumePercent}%)')
                  : 'Fixed (100%)'),
          highlight: telemetry.isSoftwareVolume && telemetry.appliedGain < 0.999
              ? PipelineHighlight.warning
              : PipelineHighlight.positive,
        ),
        if (telemetry.hardwareReplayGainActive)
          PipelineSpecEntry(
            'HW ReplayGain',
            '${telemetry.hardwareReplayGainDb >= 0 ? '+' : ''}${telemetry.hardwareReplayGainDb.toStringAsFixed(1)} dB · UAC Hardware (Bit-Exact)',
            highlight: PipelineHighlight.positive,
          ),
        if (telemetry.uacVersion > 0)
          PipelineSpecEntry('USB Protocol', 'UAC ${telemetry.uacVersion}.0'),
        if (telemetry.pacingMode != null && telemetry.pacingMode!.isNotEmpty)
          PipelineSpecEntry(
            'Clock & Pacing',
            '${telemetry.clockSourceId > 0 ? 'Clock #${telemetry.clockSourceId}${telemetry.clockVerified ? ' (verified)' : ''} · ' : ''}${telemetry.pacingMode}',
            highlight: telemetry.clockVerified &&
                    (telemetry.feedbackLocked ||
                        !telemetry.pacingMode!.contains('syncing'))
                ? PipelineHighlight.positive
                : PipelineHighlight.neutral,
          ),
        if (telemetry.feedbackHz > 0)
          PipelineSpecEntry(
            'Feedback Rate',
            '${telemetry.feedbackHz.toStringAsFixed(1)} Hz'
                '${telemetry.feedbackPpmHistory.isNotEmpty ? ' (${telemetry.feedbackPpmCurrent >= 0 ? '+' : ''}${telemetry.feedbackPpmCurrent.toStringAsFixed(1)} ppm · ±${telemetry.feedbackPpmJitter.toStringAsFixed(1)})' : ''}',
            highlight: telemetry.feedbackLocked
                ? PipelineHighlight.positive
                : PipelineHighlight.neutral,
          ),
        if (telemetry.forensicWireFrames > 0)
          PipelineSpecEntry(
            'Wire Proof',
            telemetry.forensicWireVerified
                ? 'CRC32 0x${telemetry.forensicWireCrc32} · 0 bit diffs'
                : '${telemetry.forensicWireBitDiffs} bit diffs detected',
            highlight: telemetry.forensicWireVerified
                ? PipelineHighlight.positive
                : PipelineHighlight.warning,
          ),
        PipelineSpecEntry(
          'Bus Proof',
          _formatUsbBusProof(telemetry),
          highlight: effectiveTier == AudioVerificationTier.verified &&
                  telemetry.lostFrames == 0 &&
                  !telemetry.openingUsb
              ? PipelineHighlight.positive
              : (telemetry.lostFrames > 0
                  ? PipelineHighlight.warning
                  : PipelineHighlight.neutral),
        ),
      ],
      if (telemetry.usbCapability != null && telemetry.usbCapability!.isNotEmpty)
        PipelineSpecEntry('USB Capability', telemetry.usbCapability!),
      if (isBluetooth) ...[
        if (telemetry.bluetoothProfile != null)
          PipelineSpecEntry('Bluetooth', telemetry.bluetoothProfile!),
        PipelineSpecEntry('Codec', btCodecDisplay),
        if (telemetry.bluetoothCodecSampleRateHz != null &&
            telemetry.bluetoothCodecSampleRateHz! > 0)
          PipelineSpecEntry(
            'BT Rate',
            formatSampleRateKhz(telemetry.bluetoothCodecSampleRateHz!),
          ),
        if (telemetry.bluetoothCodecBitDepth != null &&
            telemetry.bluetoothCodecBitDepth! > 0)
          PipelineSpecEntry(
            'BT Depth',
            '${telemetry.bluetoothCodecBitDepth}-bit',
          ),
      ],
      if (telemetry.fallbackReason != null &&
          telemetry.fallbackReason!.isNotEmpty)
        PipelineSpecEntry(
          'Fallback',
          _humanizeFallback(telemetry.fallbackReason!),
          highlight: PipelineHighlight.warning,
        ),
    ];

    final fidelity = _assessAudioFidelity(
      telemetry: telemetry,
      effectiveTier: effectiveTier,
      routeUpper: routeUpper,
      isExclusiveActive: isExclusiveActive,
      isDsd: isDsd,
      pcmToDsdActive: pcmToDsdActive,
      rawDsdMode: rawDsdMode,
      effectiveDsdBitRate: effectiveDsdBitRate,
      sourceRateHz: sourceRateHz,
      sourceBits: sourceBits,
      outRateHz: outRateHz,
      outputExactKnown: effectiveOutputExactKnown,
      outputExact: effectiveOutputExact,
      dspBypassed: dspBypassed,
      loudnessActive: loudnessActive,
      ispHeadroomActive: ispHeadroomActive,
      preciseVolumeActive: preciseVolumeActive,
      eqActive: eqActive,
      spatialActive: spatialActive,
      systemEqActive: systemEqActive,
      rootAudioEffectActive: rootAudioEffectActive,
      speedPitchActive: speedPitchActive,
      reverbActive: reverbActive,
      delayActive: delayActive,
      toneActive: toneActive,
      isBluetooth: isBluetooth,
      codec: codec,
      isLossless: isLossless,
      isPassthrough: isPassthrough,
      flacVerdict: flacVerdict,
    );

    return AudioPipelineReport(
      sourceEntries: sourceEntries,
      decoderEntries: decoderEntries,
      resamplerEntries: resamplerEntries,
      dspEntries: dspEntries,
      outputEntries: outputEntries,
      bitExactVerdict: verdict.text,
      isBitExactPositive: verdict.positive,
      directStatusText: directText,
      activeFxTags: activeFxTags,
      isLossless: isLossless,
      codec: codec,
      sourceRateHz: sourceRateHz,
      sourceBits: sourceBits,
      sourceChannels: sourceChannels,
      sourceBitrateKbps: sourceBitrateKbps,
      outRateHz: outRateHz > 0 ? outRateHz : sourceRateHz,
      isPassthrough: isPassthrough,
      fidelityScore: fidelity.score,
      fidelityTier: fidelity.tier,
      fidelitySummary: fidelity.verificationDetail,
      fidelityTip: fidelity.tip,
      fidelityProfile: fidelity.profile,
      fidelityGrade: fidelity.grade,
      fidelityOutputLabel: fidelity.outputLabel,
      fidelityVerification: fidelity.verification,
      bitPerfectVerified: fidelity.bitPerfectVerified,
      fidelityDeductions: fidelity.deductions,
      fidelityBreakdown: fidelity.breakdown,
      usbCapabilityNote: telemetry.usbCapability != null
          ? 'Reported by Android for the connected USB device; may differ from active playback format.'
          : null,
    );
  }

  static AudioVerificationTier? _resolveVerificationTier({
    required AudioEngineTelemetry telemetry,
    required bool isExclusiveActive,
  }) {
    if (telemetry.openingUsb) {
      return switch (telemetry.outputMode) {
        AudioOutputMode.aaudioExclusive =>
          AudioVerificationTier.exclusiveRequested,
        AudioOutputMode.androidMixer => AudioVerificationTier.platformRequested,
        AudioOutputMode.directPcm => AudioVerificationTier.directRequested,
        _ => AudioVerificationTier.directUnverified,
      };
    }
    if (!isExclusiveActive) return null;
    final explicit = AudioVerificationTier.fromNative(telemetry.verificationTier);
    if (explicit != null) return explicit;
    return switch (telemetry.outputMode) {
      AudioOutputMode.usbDirect => telemetry.isVerified &&
              telemetry.verificationBlocker == null &&
              telemetry.lostFrames == 0
          ? AudioVerificationTier.verified
          : AudioVerificationTier.directUnverified,
      AudioOutputMode.aaudioExclusive =>
        AudioVerificationTier.exclusiveRequested,
      AudioOutputMode.androidMixer => AudioVerificationTier.platformRequested,
      AudioOutputMode.directPcm => AudioVerificationTier.directRequested,
      AudioOutputMode.standard => null,
    };
  }

  static bool _isDecoderCompatibleWithSource({
    required String decoderName,
    required String codec,
    required bool isLossless,
  }) {
    final dec = decoderName.toLowerCase();
    final src = codec.toLowerCase();
    const lossyTags = ['aac', 'mp3', 'opus', 'vorbis', 'eac3', 'ac3'];
    const losslessTags = ['flac', 'alac', 'dsd'];
    if (isLossless) {
      return !lossyTags.any(dec.contains);
    }
    if (lossyTags.any(src.contains)) {
      return !losslessTags.any(dec.contains);
    }
    return true;
  }

  static String _formatSourceName(
    ResolvedAudioStream? stream,
    MediaTrack? track,
  ) {
    if (stream != null && stream.source.isNotEmpty) {
      final key = stream.source.toLowerCase();
      if (key == 'ytmusic') return 'YouTube Music';
      if (key == 'soundcloud') return 'SoundCloud';
      if (key.contains('tidal')) return 'Tidal Lossless';
      if (key.contains('qobuz') || key.contains('arcod')) return 'Qobuz Lossless';
      if (key.contains('kuwo')) return 'Kuwo Lossless';
      if (key.contains('jiosaavn')) return 'JioSaavn';
      if (key.contains('monochrome') || key.contains('lossless')) {
        return 'Lossless Stream';
      }
      if (key == 'local') return 'Local Device';
      if (key == 'radio') return 'Live Radio';
      if (stream.providerLabel.isNotEmpty) return stream.providerLabel;
      return stream.source;
    }
    if (track != null) {
      return switch (track.provider) {
        TrackProvider.ytmusic => 'YouTube Music',
        TrackProvider.soundcloud => 'SoundCloud',
        TrackProvider.local => 'Local Device',
        TrackProvider.radio => 'Live Radio',
        TrackProvider.server => 'Skift Server',
      };
    }
    return '—';
  }

  static List<String> _collectActiveFxTags(
    AudioFxState fx,
    double playerVolume, {
    bool systemEqActive = false,
    bool rootAudioEffectActive = false,
    double preciseVolumeScale = 1.0,
  }) {
    final active = <String>[];
    if (!fx.masterBypass) {
      if ((fx.speed - 1.0).abs() > 0.01) {
        active.add('${fx.speed.toStringAsFixed(2)}x SPEED');
      }
      if ((fx.pitch - 1.0).abs() > 0.01) {
        active.add('${fx.pitch.toStringAsFixed(2)}x PITCH');
      }
      if (fx.eqBands.any((g) => g.abs() > 0.1)) active.add('10-BAND EQ');
      if (fx.activeAutoEq != null) active.add('AUTOEQ');
      if (fx.spatialAudioService != SpatialAudioService.off) {
        active.add(fx.spatialAudioService.shortLabel);
      }
      if (fx.spatial8d || (fx.stereoWidth - 1.0).abs() > 0.02) {
        active.add('SPATIAL');
      }
      if (fx.crossfeedLevel > 0.01) {
        active.add('BS2B ${_formatBs2bPresetLabel(fx.crossfeedPreset).toUpperCase()}');
      }
      if (fx.autoIspHeadroom) active.add('ISP HEADROOM -3 dB');
      if (fx.reverbWet > 0.01) active.add('REVERB');
      if (fx.delayMix > 0.01) active.add('DELAY');
      if (fx.bassGainDb.abs() > 0.1 || fx.trebleGainDb.abs() > 0.1) {
        active.add('TONE');
      }
      if (fx.compMix > 0.01) active.add('COMP');
    }
    if (systemEqActive) active.add('SYSTEM EQ');
    if (rootAudioEffectActive) active.add('ROOT DSP');
    final combinedGain = playerVolume * preciseVolumeScale;
    if (combinedGain > 1.005) {
      active.add('MAXIMIZER ${(combinedGain * 100).round()}%');
    } else if (combinedGain < 0.995) {
      active.add(
        (preciseVolumeScale - 1.0).abs() > 0.002
            ? 'PRECISE VOL ${(combinedGain * 100).round()}%'
            : 'SW GAIN ${(combinedGain * 100).round()}%',
      );
    }
    return active;
  }

  static String _directStatusText({
    required String? activeDriver,
    required bool directPlaybackSupported,
  }) {
    if (activeDriver != null) {
      return 'Active ($activeDriver, bypasses mixer)';
    }
    if (directPlaybackSupported) {
      return 'Supported (Framework Mixed)';
    }
    return 'Not Supported (Mixed Path)';
  }

  /// Port of ReChord `AudioPipelineDialog.bitExactVerdict`.
  static ({String text, bool positive}) _computeBitExactVerdict({
    required AudioEngineTelemetry telemetry,
    required AudioVerificationTier? effectiveTier,
    required bool isExclusiveActive,
    required bool isDsd,
    required bool pcmToDsdActive,
    required String? rawDsdMode,
    required int effectiveDsdBitRate,
    required int sourceRateHz,
    required int sourceBits,
    required int outRateHz,
    required bool outputExactKnown,
    required bool outputExact,
    required String? outputExactDetail,
    required bool channelChanged,
    required bool loudnessActive,
    required bool ispHeadroomActive,
    required bool preciseVolumeActive,
    required bool eqActive,
    required bool spatialActive,
    required bool systemEqActive,
    required bool rootAudioEffectActive,
    required bool extraDspActive,
    required bool isBluetooth,
  }) {
    final rawDsdActive = rawDsdMode != null;
    if (telemetry.openingUsb && !isExclusiveActive) {
      final openingName = switch (telemetry.outputMode) {
        AudioOutputMode.androidMixer => labelAndroidUsb,
        AudioOutputMode.aaudioExclusive => labelAAudioExclusive,
        AudioOutputMode.directPcm => labelDirectPcm,
        _ => labelDirectUsb,
      };
      return (text: '$openingName — matching output', positive: false);
    }
    if (isDsd && !rawDsdActive) {
      return (text: 'No — DSD converted to PCM', positive: false);
    }
    if (pcmToDsdActive) {
      return (
        text:
            'No — PCM modulated to ${dsdRateShortLabel(effectiveDsdBitRate)} (5th-Order SDM)',
        positive: false,
      );
    }
    if (isExclusiveActive && telemetry.isDacLimited) {
      return (
        text:
            "No — $sourceBits-bit / ${formatSampleRateKhz(sourceRateHz)} converted to ${telemetry.deviceName}'s max",
        positive: false,
      );
    }
    if (!rawDsdActive &&
        !pcmToDsdActive &&
        sourceRateHz > 0 &&
        outRateHz > 0 &&
        sourceRateHz != outRateHz) {
      return (
        text:
            'No — sample rate converted ${formatSampleRateKhz(sourceRateHz)} → ${formatSampleRateKhz(outRateHz)}',
        positive: false,
      );
    }
    if (isExclusiveActive &&
        telemetry.isSoftwareVolume &&
        telemetry.appliedGain <= 0.0) {
      return (text: 'No — USB software volume muted', positive: false);
    }
    if (isExclusiveActive &&
        ((telemetry.isSoftwareVolume && telemetry.appliedGain < 1.0) ||
            telemetry.verificationBlocker == 'SOFTWARE_GAIN')) {
      return (text: 'No — USB software volume', positive: false);
    }
    if (isExclusiveActive &&
        (telemetry.verificationBlocker == 'LOST_FRAMES' ||
            telemetry.lostFrames > 0)) {
      final count = telemetry.lostFrames < 1 ? 1 : telemetry.lostFrames;
      return (text: 'No — $count frames lost on USB', positive: false);
    }
    if (isExclusiveActive &&
        telemetry.forensicWireFrames > 0 &&
        telemetry.forensicWireBitDiffs > 0) {
      return (
        text:
            'No — ${telemetry.forensicWireBitDiffs} wire bit diffs detected',
        positive: false,
      );
    }
    if (isExclusiveActive && !telemetry.isExact) {
      return (text: 'No — transport altered decoded PCM', positive: false);
    }
    if (isExclusiveActive && effectiveTier != null) {
      return switch (effectiveTier) {
        AudioVerificationTier.verified => rawDsdMode == 'NATIVE_DSD'
            ? (
                text:
                    'Yes — Native ${dsdRateShortLabel(effectiveDsdBitRate)} to ${telemetry.deviceName}',
                positive: true,
              )
            : (rawDsdMode == 'DOP'
                ? (
                    text:
                        'Yes — DoP ${dsdRateShortLabel(effectiveDsdBitRate)} to ${telemetry.deviceName}',
                    positive: true,
                  )
                : (
                    text: 'Yes — exact audio to ${telemetry.deviceName}',
                    positive: true,
                  )),
        AudioVerificationTier.platformRequested => (
            text: 'Requested — Android 14+ bit-perfect',
            positive: false,
          ),
        AudioVerificationTier.directRequested => (
            text: 'Requested — direct PCM path',
            positive: false,
          ),
        AudioVerificationTier.exclusiveRequested => (
            text: 'Requested — exclusive path',
            positive: false,
          ),
        AudioVerificationTier.directUnverified => (
            text: _describeUsbVerdictBlocker(telemetry),
            positive: false,
          ),
      };
    }
    if (channelChanged) {
      return (text: 'No — channel count changed', positive: false);
    }
    if (loudnessActive) {
      return (
        text: preciseVolumeActive
            ? 'No — precise volume attenuation'
            : (ispHeadroomActive
                ? 'No — ISP headroom (-3 dB)'
                : 'No — loudness normalization'),
        positive: false,
      );
    }
    if (eqActive) {
      return (text: 'No — equalizer', positive: false);
    }
    if (systemEqActive) {
      return (text: 'No — system equalizer', positive: false);
    }
    if (rootAudioEffectActive) {
      return (text: 'No — root audio effect', positive: false);
    }
    if (spatialActive) {
      return (text: 'No — spatial audio', positive: false);
    }
    if (extraDspActive) {
      return (text: 'No — DSP effect active', positive: false);
    }
    if (isBluetooth && !isBitExactBluetoothCodec(telemetry.bluetoothCodec)) {
      final codec = telemetry.bluetoothCodec?.trim();
      final suffix = codec != null && codec.isNotEmpty ? ' ($codec)' : '';
      return (
        text: 'No — lossy Bluetooth$suffix re-encode',
        positive: false,
      );
    }
    if (outputExactKnown && outputExact) {
      final detail = outputExactDetail;
      return (
        text: detail != null && detail.isNotEmpty ? 'Yes ($detail)' : 'Yes',
        positive: true,
      );
    }
    final detail = outputExactDetail;
    return (
      text:
          'No — ${detail != null && detail.isNotEmpty ? detail : 'converted downstream'}',
      positive: false,
    );
  }

  /// Port of ReChord `AudioFidelity.assess`.
  static ({
    int score,
    String tier,
    String grade,
    String outputLabel,
    String verificationDetail,
    String? tip,
    AudioFidelityVerification verification,
    bool bitPerfectVerified,
    AudioFidelityProfile profile,
    List<FidelityDeduction> deductions,
    PipelineFidelityBreakdown breakdown,
  }) _assessAudioFidelity({
    required AudioEngineTelemetry telemetry,
    required AudioVerificationTier? effectiveTier,
    required String routeUpper,
    required bool isExclusiveActive,
    required bool isDsd,
    required bool pcmToDsdActive,
    required String? rawDsdMode,
    required int effectiveDsdBitRate,
    required int sourceRateHz,
    required int sourceBits,
    required int outRateHz,
    required bool outputExactKnown,
    required bool outputExact,
    required bool dspBypassed,
    required bool loudnessActive,
    required bool ispHeadroomActive,
    required bool preciseVolumeActive,
    required bool eqActive,
    required bool spatialActive,
    required bool systemEqActive,
    required bool rootAudioEffectActive,
    required bool speedPitchActive,
    required bool reverbActive,
    required bool delayActive,
    required bool toneActive,
    required bool isBluetooth,
    required String codec,
    required bool isLossless,
    required bool isPassthrough,
    FlacAuthenticityResult? flacVerdict,
  }) {
    // Hold ALL exclusive drivers (Direct USB, Android 14+ USB, AAudio Exclusive,
    // Direct PCM) at Checking Output until hardware frames advance on a verified route.
    if (telemetry.openingUsb && !isExclusiveActive) {
      final (openingLabel, openingTier, openingProfile, openingTip) =
          switch (telemetry.outputMode) {
        AudioOutputMode.androidMixer => (
            labelAndroidUsb,
            'REQUESTED',
            AudioFidelityProfile.androidBitPerfectMixer,
            'Confirming Android 14+ USB bit-perfect route and live frames — keep playback running a moment.',
          ),
        AudioOutputMode.aaudioExclusive => (
            labelAAudioExclusive,
            'REQUESTED',
            AudioFidelityProfile.aaudioExclusive,
            'Confirming AAudio exclusive route and live frames — keep playback running a moment.',
          ),
        AudioOutputMode.directPcm => (
            labelDirectPcm,
            'REQUESTED',
            AudioFidelityProfile.wiredHiRes,
            'Confirming Direct Hi-Res PCM route and live frames — keep playback running a moment.',
          ),
        _ => (
            labelDirectUsb,
            'DIRECT USB',
            AudioFidelityProfile.usbDirectActive,
            'Locking USB DAC clock and confirming live frames — keep playback running a moment.',
          ),
      };
      return (
        score: 100,
        tier: openingTier,
        grade: gradeChecking,
        outputLabel: openingLabel,
        verificationDetail: 'Matching DAC output…',
        tip: openingTip,
        verification: AudioFidelityVerification.unverified,
        bitPerfectVerified: false,
        profile: openingProfile,
        deductions: const <FidelityDeduction>[],
        breakdown: const PipelineFidelityBreakdown(
          sourceScore: 35,
          resamplerScore: 25,
          dspScore: 20,
          transportScore: 20,
        ),
      );
    }

    final rawDsdActive = rawDsdMode != null;
    final isBitExactBt =
        isBluetooth && isBitExactBluetoothCodec(telemetry.bluetoothCodec);
    final wireBitDiffDetected = isExclusiveActive &&
        telemetry.forensicWireFrames > 0 &&
        telemetry.forensicWireBitDiffs > 0;
    final deductions = <FidelityDeduction>[];

    var srcDeduction = 0;
    var rateDeduction = 0;
    var dspDeduction = 0;
    var pathDeduction = 0;

    final verifiedPath = isExclusiveActive &&
        telemetry.isExact &&
        !telemetry.isDacLimited &&
        !wireBitDiffDetected;

    final softwareMuted = isExclusiveActive &&
        !rawDsdActive &&
        telemetry.isSoftwareVolume &&
        telemetry.appliedGain <= 0.0;
    final softwareAttenuated = !softwareMuted &&
        !rawDsdActive &&
        ((isExclusiveActive &&
                telemetry.isSoftwareVolume &&
                telemetry.appliedGain < 1.0) ||
            telemetry.verificationBlocker == 'SOFTWARE_GAIN');

    if (softwareMuted) {
      deductions.add(
        const FidelityDeduction(label: 'USB software volume muted', points: 100),
      );
      srcDeduction += 35;
      rateDeduction += 25;
      dspDeduction += 20;
      pathDeduction += 20;
    } else if (softwareAttenuated) {
      deductions.add(
        const FidelityDeduction(
          label: 'USB software volume',
          points: softwareVolumePoints,
        ),
      );
      dspDeduction += softwareVolumePoints;
    }

    final lostFrames = telemetry.lostFrames;
    if (isExclusiveActive &&
        (telemetry.verificationBlocker == 'LOST_FRAMES' || lostFrames > 0)) {
      final count = lostFrames < 1 ? 1 : lostFrames;
      deductions.add(
        FidelityDeduction(
          label: 'USB frames lost ($count)',
          points: lostFramesPoints,
        ),
      );
      pathDeduction += lostFramesPoints;
    }

    if (isExclusiveActive) {
      if (!verifiedPath) {
        final alteredLabel = wireBitDiffDetected
            ? 'Decoded-to-wire PCM mismatch (${telemetry.forensicWireBitDiffs} diffs)'
            : (telemetry.pcmToDsdActive
                ? 'Real-time PCM → ${dsdRateShortLabel(effectiveDsdBitRate)} (5th-Order SDM)'
                : (telemetry.oversamplingActive
                    ? 'Oversampled (${_formatFilterLabel(telemetry.resamplerFilter)})'
                    : (telemetry.isDacLimited
                        ? 'DAC required format conversion'
                        : 'Transport reports altered PCM samples')));
        deductions.add(
          FidelityDeduction(
            label: alteredLabel,
            points: narrowEncodingPoints,
          ),
        );
        rateDeduction += narrowEncodingPoints;
      }
      if (!rawDsdActive &&
          !pcmToDsdActive &&
          sourceBits > 0 &&
          telemetry.outputBitDepth > 0 &&
          telemetry.outputBitDepth < sourceBits &&
          !telemetry.isDacLimited) {
        deductions.add(
          const FidelityDeduction(
            label: 'DAC output precision is narrower than decoded PCM',
            points: narrowEncodingPoints,
          ),
        );
        srcDeduction += narrowEncodingPoints;
      }
    } else {
      if (outputExactKnown && !outputExact) {
        deductions.add(
          const FidelityDeduction(
            label: 'Output cannot preserve decoded PCM precision',
            points: narrowEncodingPoints,
          ),
        );
        srcDeduction += narrowEncodingPoints;
      }
      // aptX Lossless carries bit-exact PCM over A2DP; only lossy Bluetooth codecs
      // re-encode PCM (fixes the shared Skift AudioFidelity vs bitExactVerdict bug).
      if (isBluetooth && !isBitExactBt) {
        deductions.add(
          const FidelityDeduction(
            label: 'Bluetooth re-encodes PCM',
            points: bluetoothCodecPoints,
          ),
        );
        pathDeduction += bluetoothCodecPoints;
      }
    }

    // Only decimated DSD->PCM counts as conversion; Native DSD and DoP carry raw DSD intact.
    if (isDsd && !rawDsdActive) {
      deductions.add(
        const FidelityDeduction(
          label: 'DSD converted to PCM',
          points: dsdConversionPoints,
        ),
      );
      srcDeduction += dsdConversionPoints;
    }

    // PCM->DSD SDM is 1-bit sigma-delta modulation (already deducted above), not PCM resampling.
    if (!rawDsdActive &&
        !pcmToDsdActive &&
        sourceRateHz > 0 &&
        outRateHz > 0 &&
        sourceRateHz != outRateHz) {
      deductions.add(
        FidelityDeduction(
          label:
              'Resampled ${formatSampleRateKhz(sourceRateHz)} → ${formatSampleRateKhz(outRateHz)}',
          points: resamplePoints,
        ),
      );
      rateDeduction += resamplePoints;
    }

    final runningEffects = <({String label, int points})>[];
    if (!isExclusiveActive) {
      if (loudnessActive) {
        runningEffects.add(
          (
            label: preciseVolumeActive
                ? 'Precise volume attenuation'
                : (ispHeadroomActive
                    ? 'ISP headroom (-3 dB)'
                    : 'Loudness normalization'),
            points: loudnessPoints,
          ),
        );
      }
      if (!dspBypassed) {
        if (eqActive) {
          runningEffects.add((label: 'Equalizer', points: equalizerPoints));
        }
        if (spatialActive) {
          runningEffects.add((label: 'Spatial audio', points: spatialPoints));
        }
        if (speedPitchActive) {
          runningEffects.add(
            (
              label: 'Playback speed / pitch',
              points: extraDspStagePoints,
            ),
          );
        }
        if (reverbActive) {
          runningEffects.add((label: 'Reverb', points: extraDspStagePoints));
        }
        if (delayActive) {
          runningEffects.add((label: 'Delay', points: extraDspStagePoints));
        }
        if (toneActive) {
          runningEffects.add((label: 'Tone control', points: extraDspStagePoints));
        }
      }
      if (systemEqActive) {
        runningEffects.add(
          (
            label: 'System equalizer',
            points: equalizerPoints,
          ),
        );
      }
      if (dspBypassed && telemetry.systemSpatializerActive) {
        runningEffects.add(
          (
            label: 'Spatial audio',
            points: spatialPoints,
          ),
        );
      }
      if (rootAudioEffectActive) {
        runningEffects.add(
          (
            label: 'Root Audio FX',
            points: extraDspStagePoints,
          ),
        );
      }
    }
    for (final effect in runningEffects) {
      deductions.add(
        FidelityDeduction(label: effect.label, points: effect.points),
      );
      dspDeduction += effect.points;
    }

    final totalDeductions = deductions.fold<int>(0, (sum, d) => sum + d.points);
    final score = (100 - totalDeductions).clamp(0, 100);

    final knownFormat = rawDsdActive
        ? (effectiveDsdBitRate > 0 || sourceRateHz > 0)
        : (sourceRateHz > 0 &&
            outRateHz > 0 &&
            sourceBits > 0 &&
            telemetry.outputBitDepth > 0);

    final verified = verifiedPath &&
        effectiveTier == AudioVerificationTier.verified &&
        knownFormat &&
        deductions.isEmpty &&
        (dspBypassed || runningEffects.isEmpty);

    final verification = deductions.isNotEmpty
        ? AudioFidelityVerification.modified
        : (verified
            ? AudioFidelityVerification.verified
            : AudioFidelityVerification.unverified);

    final silentIntroChecking =
        effectiveTier == AudioVerificationTier.directUnverified &&
            deductions.isEmpty &&
            (telemetry.verificationBlocker == 'NO_STREAM' ||
                (telemetry.verificationBlocker == 'PAYLOAD_UNVERIFIED' &&
                    telemetry.streamElapsedMs < silentIntroGraceMs));

    final pcmPreserved = deductions.isEmpty &&
        (verified ||
            effectiveTier == AudioVerificationTier.platformRequested ||
            effectiveTier == AudioVerificationTier.directRequested ||
            effectiveTier == AudioVerificationTier.exclusiveRequested ||
            (outputExactKnown && outputExact)) &&
        (rawDsdActive ||
            sourceRateHz <= 0 ||
            outRateHz <= 0 ||
            sourceRateHz == outRateHz);

    final detail = switch (verification) {
      AudioFidelityVerification.modified => 'Audio adjusted in playback path',
      AudioFidelityVerification.verified => rawDsdMode == 'NATIVE_DSD'
          ? 'Native ${dsdRateShortLabel(effectiveDsdBitRate)} sent to DAC'
          : (rawDsdMode == 'DOP'
              ? 'DoP ${dsdRateShortLabel(effectiveDsdBitRate)} sent to DAC'
              : 'Exact audio sent to DAC'),
      AudioFidelityVerification.unverified => silentIntroChecking
          ? 'Matching DAC output…'
          : (effectiveTier == AudioVerificationTier.directUnverified
              ? _describeUsbDetailBlocker(telemetry)
              : switch (effectiveTier) {
                  AudioVerificationTier.platformRequested =>
                    'Android bit-perfect requested',
                  AudioVerificationTier.exclusiveRequested =>
                    'Exclusive mixer-free path',
                  AudioVerificationTier.directRequested => 'Direct path to DAC',
                  _ => isExclusiveActive && !knownFormat
                      ? 'Matching DAC output…'
                      : (pcmPreserved
                          ? 'Handled by Android'
                          : 'Matching DAC output…'),
                }),
    };

    final btOnlyModification = deductions.length == 1 && isBluetooth;
    final usbMinorDeductionOnly = isExclusiveActive &&
        !telemetry.isDacLimited &&
        !softwareMuted &&
        deductions.isNotEmpty &&
        deductions.every(
          (d) =>
              d.label.startsWith('USB frames lost') ||
              d.label == 'USB software volume',
        );

    final directUsbPill = rawDsdMode == 'NATIVE_DSD'
        ? labelNativeDsd
        : (rawDsdMode == 'DOP' ? labelUsbDop : labelDirectUsb);

    final String outputLabel;
    if (btOnlyModification) {
      outputLabel = labelBluetooth;
    } else if (isExclusiveActive &&
        telemetry.isDacLimited &&
        deductions.isNotEmpty) {
      outputLabel = labelConverted;
    } else if (usbMinorDeductionOnly &&
        effectiveTier == AudioVerificationTier.platformRequested) {
      outputLabel = labelAndroidUsb;
    } else if (usbMinorDeductionOnly &&
        (effectiveTier == AudioVerificationTier.directUnverified ||
            effectiveTier == AudioVerificationTier.verified)) {
      outputLabel = directUsbPill;
    } else if (deductions.isNotEmpty) {
      outputLabel = 'Modified';
    } else if (verified ||
        effectiveTier == AudioVerificationTier.directUnverified) {
      outputLabel = directUsbPill;
    } else if (effectiveTier == AudioVerificationTier.platformRequested) {
      outputLabel = labelAndroidUsb;
    } else if (effectiveTier == AudioVerificationTier.exclusiveRequested) {
      outputLabel = labelAAudioExclusive;
    } else if (effectiveTier == AudioVerificationTier.directRequested) {
      outputLabel = labelDirectPcm;
    } else if (isBitExactBt) {
      outputLabel = labelBluetooth;
    } else if (routeUpper == 'USB') {
      outputLabel = isExclusiveActive ? directUsbPill : labelUsbAudio;
    } else if (pcmPreserved && routeUpper == 'WIRED') {
      outputLabel = labelWiredHiRes;
    } else if (pcmPreserved && routeUpper == 'HDMI') {
      outputLabel = labelHdmiHiRes;
    } else {
      outputLabel = labelStandard;
    }

    final String grade;
    if (verified) {
      grade = gradeBitPerfect;
    } else if (silentIntroChecking) {
      grade = gradeChecking;
    } else if (effectiveTier == AudioVerificationTier.directUnverified &&
        deductions.isEmpty) {
      grade = gradeDirect;
    } else if (pcmPreserved) {
      grade = gradeOriginal;
    } else if (score == 100) {
      grade = gradeChecking;
    } else {
      grade = _gradeOf(score);
    }

    final tier = switch (verification) {
      AudioFidelityVerification.verified => 'VERIFIED 1:1',
      AudioFidelityVerification.unverified => isExclusiveActive
          ? (effectiveTier == AudioVerificationTier.directUnverified
              ? 'DIRECT USB'
              : 'REQUESTED')
          : 'UNVERIFIED',
      AudioFidelityVerification.modified =>
        score >= 72 ? 'MODIFIED' : 'ALTERED',
    };

    final axisSrc = (35 - srcDeduction).clamp(0, 35);
    final axisRate = (25 - rateDeduction).clamp(0, 25);
    final axisDsp = (20 - dspDeduction).clamp(0, 20);
    final axisPath = (20 - pathDeduction).clamp(0, 20);
    final overflowPenalty =
        ((axisSrc + axisRate + axisDsp + axisPath) - score).clamp(0, 100);
    final breakdown = PipelineFidelityBreakdown(
      sourceScore: axisSrc,
      resamplerScore: axisRate,
      dspScore: axisDsp,
      transportScore: axisPath,
      stabilityPenalty: overflowPenalty,
      maxCap: 100,
    );

    final profile = _classifyFidelityProfile(
      telemetry: telemetry,
      effectiveTier: effectiveTier,
      routeUpper: routeUpper,
      score: score,
      isExclusiveActive: isExclusiveActive,
      isBluetooth: isBluetooth,
      verified: verified,
      pcmPreserved: pcmPreserved,
      hasDeductions: deductions.isNotEmpty,
      softwareMuted: softwareMuted,
    );

    deductions.sort((a, b) => b.points.compareTo(a.points));

    final tip = _buildFidelityTip(
      telemetry: telemetry,
      effectiveTier: effectiveTier,
      codec: codec,
      score: score,
      outRateHz: outRateHz,
      isLossless: isLossless,
      isPassthrough: isPassthrough,
      isExclusiveActive: isExclusiveActive,
      isBluetooth: isBluetooth,
      verified: verified,
      hasActiveDsp: runningEffects.isNotEmpty,
      flacVerdict: flacVerdict,
    );

    return (
      score: score,
      tier: tier,
      grade: grade,
      outputLabel: outputLabel,
      verificationDetail: detail,
      tip: tip,
      verification: verification,
      bitPerfectVerified: verified,
      profile: profile,
      deductions: List<FidelityDeduction>.unmodifiable(deductions),
      breakdown: breakdown,
    );
  }

  static String _gradeOf(int score) {
    if (score >= 90) return 'Reference';
    if (score >= 72) return 'High fidelity';
    if (score >= 55) return 'Mixed path';
    if (score >= 35) return 'Processed';
    return 'Heavily processed';
  }

  static AudioFidelityProfile _classifyFidelityProfile({
    required AudioEngineTelemetry telemetry,
    required AudioVerificationTier? effectiveTier,
    required String routeUpper,
    required int score,
    required bool isExclusiveActive,
    required bool isBluetooth,
    required bool verified,
    required bool pcmPreserved,
    required bool hasDeductions,
    required bool softwareMuted,
  }) {
    if (softwareMuted || score < 35) {
      return AudioFidelityProfile.degraded;
    }
    if (isExclusiveActive) {
      if (telemetry.isDacLimited) {
        return AudioFidelityProfile.dacLimited;
      }
      if (verified) {
        return AudioFidelityProfile.usbDirectVerified;
      }
      return switch (effectiveTier) {
        // The transport can be verified while the player alters PCM.
        AudioVerificationTier.verified => hasDeductions
            ? AudioFidelityProfile.usbDirectActive
            : AudioFidelityProfile.usbDirectVerified,
        AudioVerificationTier.directUnverified =>
          AudioFidelityProfile.usbDirectActive,
        AudioVerificationTier.exclusiveRequested =>
          AudioFidelityProfile.aaudioExclusive,
        AudioVerificationTier.platformRequested =>
          AudioFidelityProfile.androidBitPerfectMixer,
        AudioVerificationTier.directRequested => AudioFidelityProfile.wiredHiRes,
        null => AudioFidelityProfile.usbDirectActive,
      };
    }
    if (isBluetooth) {
      return isBitExactBluetoothCodec(telemetry.bluetoothCodec)
          ? AudioFidelityProfile.bluetoothLossless
          : AudioFidelityProfile.bluetoothCodec;
    }
    if (hasDeductions) {
      return AudioFidelityProfile.modified;
    }
    if (pcmPreserved &&
        (routeUpper == 'WIRED' || routeUpper == 'HDMI' || routeUpper == 'USB')) {
      return AudioFidelityProfile.wiredHiRes;
    }
    return AudioFidelityProfile.standardClean;
  }

  static String? _buildFidelityTip({
    required AudioEngineTelemetry telemetry,
    required AudioVerificationTier? effectiveTier,
    required String codec,
    required int score,
    required int outRateHz,
    required bool isLossless,
    required bool isPassthrough,
    required bool isExclusiveActive,
    required bool isBluetooth,
    required bool verified,
    required bool hasActiveDsp,
    FlacAuthenticityResult? flacVerdict,
  }) {
    if (flacVerdict != null &&
        (flacVerdict.status == FlacAuthenticityStatus.lossyTranscode ||
            flacVerdict.status == FlacAuthenticityStatus.corrupted ||
            flacVerdict.status == FlacAuthenticityStatus.upsampledHires ||
            flacVerdict.status == FlacAuthenticityStatus.fakeBitDepth)) {
      return 'Spectral scan flagged this FLAC file — try an authentic lossless master for full source integrity.';
    }

    if (verified && score >= 100) return null;

    if (isExclusiveActive &&
        telemetry.outputMode == AudioOutputMode.usbDirect) {
      if (telemetry.isSoftwareVolume && telemetry.appliedGain <= 0.0) {
        return 'USB software volume is muted. Raise app volume to restore audio output.';
      }
      if (telemetry.isSoftwareVolume && telemetry.appliedGain < 1.0) {
        return 'Using safe in-app USB volume (−4 pts). Set volume to 100% only if your DAC/amp has its own knob.';
      }
      if (telemetry.lostFrames > 0) {
        return 'USB audio frames dropped on the bus. Check your USB-C cable or close heavy background apps.';
      }
      if (telemetry.isDacLimited) {
        return 'Track exceeds your DAC\'s hardware limit — converted cleanly to its highest supported format.';
      }
      return switch (telemetry.verificationBlocker) {
        'WIRE_BIT_DIFF' =>
          'Wire integrity check detected altered PCM bits before USB transfer. Check DAC format settings.',
        'FEEDBACK_UNLOCKED' ||
        'NO_STREAM' ||
        'PAYLOAD_UNVERIFIED' =>
          'Locking USB DAC clock and verifying live PCM packets — keep playback running a moment.',
        'UNSYNCHRONIZED_ASYNC' =>
          'Your DAC isn\'t reporting async feedback, so Direct USB is running host-paced at native sample rate.',
        'CLOCK_UNVERIFIED' =>
          'USB clock rate was requested but not confirmed by read-back on this DAC.',
        _ => null,
      };
    }

    if (isExclusiveActive &&
        effectiveTier == AudioVerificationTier.platformRequested) {
      return 'Android 14+ USB Mixer is platform-managed and cannot be bus-verified. Use Direct USB for verified 1:1 playback.';
    }

    if (isExclusiveActive &&
        effectiveTier == AudioVerificationTier.exclusiveRequested) {
      return 'AAudio Exclusive requests a mixer-free wired path, though Android cannot bus-verify the downstream HAL.';
    }

    if (isExclusiveActive &&
        effectiveTier == AudioVerificationTier.directRequested) {
      return 'Direct Hi-Res PCM requests a mixer-free AudioTrack path; Android cannot bus-verify the downstream HAL.';
    }

    final fallback = telemetry.fallbackReason;
    if (fallback != null && fallback.isNotEmpty) {
      switch (fallback) {
        case 'permission_denied':
          return 'Grant USB audio permission when prompted so Skift can drive your DAC directly.';
        case 'format':
        case 'unsupported':
          return 'Your DAC rejected this sample rate — enable Limited DAC Format Fit below.';
        case 'no_usb':
          return 'Connect a USB-C DAC to unlock verified Direct USB bit-perfect playback.';
        case 'no_wired_output':
          return 'Plug in wired headphones or a DAC to use AAudio Exclusive mode.';
      }
    }

    if (isBluetooth) {
      final bt = telemetry.bluetoothCodec?.trim() ?? '';
      if (isBitExactBluetoothCodec(bt)) {
        return 'aptX Lossless carries bit-exact wireless audio, though Bluetooth cannot be bus-verified like Direct USB.';
      }
      final label = bt.isNotEmpty ? bt : 'Bluetooth';
      return '$label re-encodes audio wirelessly. Connect a USB-C DAC with Direct USB for verified bit-perfect playback.';
    }

    if (hasActiveDsp) {
      return 'DSP, System EQ, or software volume is modifying samples. Enable a Bit-Perfect driver or bypass FX for unaltered PCM.';
    }

    if (!isPassthrough && outRateHz > 0) {
      return 'Sample rate is being converted to ${formatSampleRateKhz(outRateHz)}. Use Direct USB to match native rate.';
    }

    if (!isLossless) {
      return 'Output path is clean; switch to a lossless FLAC stream if you want an uncompressed source ($codec).';
    }

    return null;
  }

  static String _describeUsbDetailBlocker(AudioEngineTelemetry telemetry) {
    return switch (telemetry.verificationBlocker) {
      'WIRE_BIT_DIFF' => 'Wire PCM mismatch (${telemetry.forensicWireBitDiffs} diffs)',
      'FEEDBACK_UNLOCKED' => 'Direct USB · Syncing clock',
      'CLOCK_UNVERIFIED' => 'Direct USB · Rate requested',
      'UNSYNCHRONIZED_ASYNC' => 'Direct USB · Host-paced',
      'PAYLOAD_UNVERIFIED' => 'Direct USB · Awaiting signal',
      'NO_STREAM' => 'Matching DAC output…',
      'LOST_FRAMES' => 'USB frames lost (${telemetry.lostFrames})',
      'SOFTWARE_GAIN' => 'USB software volume',
      'FORMAT_CHANGED' => 'DAC required format conversion',
      _ => 'Direct USB · Direct path',
    };
  }

  static String _describeUsbVerdictBlocker(AudioEngineTelemetry telemetry) {
    return switch (telemetry.verificationBlocker) {
      'WIRE_BIT_DIFF' => 'No — ${telemetry.forensicWireBitDiffs} wire bit diffs detected',
      'FEEDBACK_UNLOCKED' => 'Direct USB — syncing clock',
      'CLOCK_UNVERIFIED' => 'Direct USB — rate requested',
      'UNSYNCHRONIZED_ASYNC' => 'Direct USB — host-paced',
      'NO_STREAM' || 'PAYLOAD_UNVERIFIED' => 'Direct USB — matching output',
      _ => 'Direct USB — direct path',
    };
  }

  static String _formatUsbBusProof(AudioEngineTelemetry telemetry) {
    if (!telemetry.openingUsb &&
        telemetry.isVerified &&
        telemetry.verificationBlocker == null &&
        telemetry.lostFrames == 0) {
      final urbs = telemetry.activeUrbsInFlight;
      return urbs > 0
          ? 'Verified ($urbs URBs · 0 lost)'
          : 'Verified (0 lost frames)';
    }
    return _describeUsbDetailBlocker(telemetry);
  }

  static String _formatFilterLabel(String wire) => switch (wire) {
        'minimum_phase' => 'Min-Phase FIR',
        'apodizing' => 'Apodizing FIR',
        _ => 'Linear-Phase Kaiser',
      };

  static String _formatDitherLabel(String wire) => switch (wire) {
        'tpdf' => 'Flat TPDF',
        _ => 'Shibata NS',
      };

  static String _formatBs2bPresetLabel(String preset) => switch (preset) {
        'cmoy' => 'Chu Moy',
        'jmeier' => 'Jan Meier',
        _ => 'Bauer',
      };

  static String _humanizeFallback(String reason) => switch (reason) {
        'no_usb' => 'No USB DAC attached',
        'permission_denied' => 'USB permission not granted',
        'no_wired_output' => 'No wired headphones/DAC detected',
        'exclusive_unavailable' => 'AAudio exclusive refused by device',
        'exclusive_device_mismatch' => 'AAudio routed to wrong device',
        'volume_unavailable' =>
          'DAC has no hardware volume (using safe app volume)',
        'transfer_failed' || 'USB audio transfer failed' =>
          'USB isochronous transfer interrupted',
        'USB disconnected' => 'USB DAC disconnected',
        'USB feedback stopped or invalid' => 'USB clock feedback lost',
        'unsupported' => 'DAC rejected format/sample rate',
        'format' => 'Unsupported format (enable Limited DAC Fit)',
        'android_version' => 'Requires newer Android version',
        _ => reason,
      };
}
