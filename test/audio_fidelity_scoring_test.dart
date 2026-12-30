import 'package:flutter_test/flutter_test.dart';
import 'package:skift_app/core/audio/audio_engine_telemetry.dart';
import 'package:skift_app/core/audio/audio_pipeline_report.dart';
import 'package:skift_app/core/models/audio_fx_state.dart';
import 'package:skift_app/core/network/resolved_audio_stream.dart';

void main() {
  final flatFx = AudioFxState();

  const flac24_96 = ResolvedAudioStream(
    url: 'https://example.invalid/master.flac',
    mimeType: 'audio/flac',
    codec: 'FLAC',
    source: 'qobuz',
    providerId: 'qobuz',
    container: 'FLAC',
    bitrateKbps: 3100,
    sampleRateHz: 96000,
    bitDepth: 24,
    channels: 2,
    isLossless: true,
    isHiRes: true,
  );

  const aac128 = ResolvedAudioStream(
    url: 'https://example.invalid/stream.m4a',
    mimeType: 'audio/mp4',
    codec: 'AAC-LC',
    source: 'ytmusic',
    providerId: 'ytmusic',
    container: 'M4A',
    bitrateKbps: 128,
    sampleRateHz: 44100,
    bitDepth: 16,
    channels: 2,
    isLossless: false,
    isHiRes: false,
  );

  group('Skift AudioFidelity exact parity', () {
    test('Direct USB passing all checks scores 100 / Bit-Perfect / VERIFIED', () {
      const tel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        bitPerfectMode: BitPerfectDriverMode.usbDirect,
        driverLabel: 'Direct USB',
        deviceName: 'Cayin RU7',
        codecName: 'FLAC',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        outputSampleRate: 96000,
        outputBitDepth: 24,
        isBitPerfectActive: true,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: true,
        verificationTier: 'VERIFIED',
        uacVersion: 2,
        clockVerified: true,
        feedbackLocked: true,
        payloadVerified: true,
        pacingMode: 'Explicit (locked)',
      );

      final report = AudioPipelineReport.evaluate(
        telemetry: tel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );

      expect(report.fidelityScore, 100);
      expect(report.fidelityGrade, 'Bit-Perfect');
      expect(report.fidelityOutputLabel, 'Direct USB');
      expect(report.fidelityVerification, AudioFidelityVerification.verified);
      expect(report.bitPerfectVerified, isTrue);
      expect(report.fidelitySummary, 'Exact audio sent to DAC');
      expect(report.bitExactVerdict, 'Yes — exact audio to Cayin RU7');
      expect(report.isBitExactPositive, isTrue);
      expect(report.fidelityDeductions, isEmpty);
      expect(report.fidelityBreakdown.total, 100);
    });

    test('Source codec/bitrate never affects Skift fidelity score', () {
      const tel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        deviceName: 'Cayin RU7',
        codecName: 'AAC-LC',
        sourceSampleRate: 44100,
        sourceBitDepth: 16,
        outputSampleRate: 44100,
        outputBitDepth: 16,
        isBitPerfectActive: true,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: true,
        verificationTier: 'VERIFIED',
      );

      final report = AudioPipelineReport.evaluate(
        telemetry: tel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: aac128,
      );

      expect(report.fidelityScore, 100);
      expect(report.fidelityGrade, 'Bit-Perfect');
      expect(report.bitPerfectVerified, isTrue);
    });

    test('AAudio Exclusive stays honest: 100 / Original Quality / UNVERIFIED (EXCLUSIVE_REQUESTED)', () {
      const tel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.aaudioExclusive,
        bitPerfectMode: BitPerfectDriverMode.dapExclusive,
        driverLabel: 'AAudio exclusive',
        deviceName: 'LG Quad DAC',
        codecName: 'FLAC',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        outputSampleRate: 96000,
        outputBitDepth: 24,
        isBitPerfectActive: true,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: false,
        verificationTier: 'EXCLUSIVE_REQUESTED',
      );

      final report = AudioPipelineReport.evaluate(
        telemetry: tel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );

      expect(report.fidelityScore, 100);
      expect(report.fidelityGrade, 'Original Quality');
      expect(report.fidelityOutputLabel, 'AAudio Exclusive');
      expect(report.fidelityVerification, AudioFidelityVerification.unverified);
      expect(report.bitPerfectVerified, isFalse);
      expect(report.fidelitySummary, 'Exclusive mixer-free path');
      expect(report.bitExactVerdict, 'Requested — exclusive path');
      expect(report.isBitExactPositive, isFalse);
    });

    test('Android 14+ USB Mixer reports 100 / Original Quality / PLATFORM_REQUESTED', () {
      const tel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.androidMixer,
        bitPerfectMode: BitPerfectDriverMode.usbAndroid,
        driverLabel: 'Android bit-perfect mixer',
        deviceName: 'FiiO KA13',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        outputSampleRate: 96000,
        outputBitDepth: 24,
        isBitPerfectActive: true,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: false,
        verificationTier: 'PLATFORM_REQUESTED',
      );

      final report = AudioPipelineReport.evaluate(
        telemetry: tel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );

      expect(report.fidelityScore, 100);
      expect(report.fidelityGrade, 'Original Quality');
      expect(report.fidelityOutputLabel, 'Android 14+ USB');
      expect(report.bitPerfectVerified, isFalse);
      expect(report.fidelitySummary, 'Android bit-perfect requested');
      expect(report.bitExactVerdict, 'Requested — Android 14+ bit-perfect');
      expect(report.isBitExactPositive, isFalse);
    });

    test('Direct USB silent-intro grace shows Checking Output (<1500ms) then Direct Output', () {
      const checkingTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        deviceName: 'Cayin RU7',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        outputSampleRate: 96000,
        outputBitDepth: 24,
        isBitPerfectActive: true,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: false,
        verificationTier: 'DIRECT_UNVERIFIED',
        verificationBlocker: 'PAYLOAD_UNVERIFIED',
        streamElapsedMs: 600,
      );

      final checking = AudioPipelineReport.evaluate(
        telemetry: checkingTel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );
      expect(checking.fidelityScore, 100);
      expect(checking.fidelityGrade, 'Checking Output');
      expect(checking.fidelitySummary, 'Matching DAC output…');
      expect(checking.bitExactVerdict, 'Direct USB — matching output');
      expect(checking.bitPerfectVerified, isFalse);

      final afterGrace = AudioPipelineReport.evaluate(
        telemetry: checkingTel.copyWith(streamElapsedMs: 2500),
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );
      expect(afterGrace.fidelityScore, 100);
      expect(afterGrace.fidelityGrade, 'Direct Output');
      expect(afterGrace.fidelitySummary, 'Direct USB · Awaiting signal');
      expect(afterGrace.bitPerfectVerified, isFalse);
    });

    test('Direct USB software volume deducts -4 (or -100 when muted) and lost frames deducts -8', () {
      const swVolTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        deviceName: 'Apple USB-C Dongle',
        sourceSampleRate: 44100,
        sourceBitDepth: 16,
        outputSampleRate: 44100,
        outputBitDepth: 16,
        isBitPerfectActive: false,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: false,
        verificationTier: 'DIRECT_UNVERIFIED',
        isSoftwareVolume: true,
        appliedGain: 0.5,
      );

      final swVolReport = AudioPipelineReport.evaluate(
        telemetry: swVolTel,
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(swVolReport.fidelityScore, 96);
      expect(swVolReport.fidelityGrade, 'Reference');
      expect(swVolReport.fidelityOutputLabel, 'Direct USB');
      expect(swVolReport.bitExactVerdict, 'No — USB software volume');
      expect(swVolReport.fidelityDeductions.length, 1);
      expect(swVolReport.fidelityDeductions.single.label, 'USB software volume');
      expect(swVolReport.fidelityDeductions.single.points, 4);
      expect(swVolReport.fidelityBreakdown.total, 96);
      expect(
        swVolReport.outputEntries.any(
          (e) => e.label == 'USB Volume' && e.value.startsWith('Software ('),
        ),
        isTrue,
      );

      final mutedReport = AudioPipelineReport.evaluate(
        telemetry: swVolTel.copyWith(appliedGain: 0.0),
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(mutedReport.fidelityScore, 0);
      expect(mutedReport.bitExactVerdict, 'No — USB software volume muted');

      final lostFramesReport = AudioPipelineReport.evaluate(
        telemetry: swVolTel.copyWith(
          isSoftwareVolume: false,
          appliedGain: 1.0,
          lostFrames: 3,
          verificationBlocker: 'LOST_FRAMES',
        ),
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(lostFramesReport.fidelityScore, 92);
      expect(lostFramesReport.fidelityOutputLabel, 'Direct USB');
      expect(lostFramesReport.bitExactVerdict, 'No — 3 frames lost on USB');
    });

    test('DAC-limited format conversion deducts -12 (conversion) + -8 (resample) = 80', () {
      const tel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        deviceName: '48k DAC',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        outputSampleRate: 48000,
        outputBitDepth: 24,
        isBitPerfectActive: false,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: false,
        isVerified: false,
        isDacLimited: true,
        verificationTier: 'DIRECT_UNVERIFIED',
      );

      final report = AudioPipelineReport.evaluate(
        telemetry: tel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );

      expect(report.fidelityScore, 80);
      expect(report.fidelityGrade, 'High fidelity');
      expect(report.fidelityOutputLabel, 'Converted');
      expect(report.bitExactVerdict, "No — 24-bit / 96 kHz converted to 48k DAC's max");
    });

    test('Lossy Bluetooth deducts -12 (88); aptX Lossless scores 100 / Original Quality / unverified', () {
      const ldacTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.standard,
        routeKind: 'BLUETOOTH',
        bluetoothProfile: 'A2DP',
        bluetoothCodec: 'LDAC',
        bluetoothCodecMode: 'High Quality (990 kbps nominal)',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        actualOutputSampleRateHz: 96000,
        outputSampleRate: 96000,
        outputBitDepth: 32,
        outputExact: true,
        outputExactKnown: true,
        outputExactDetail: '24-bit PCM → 32-bit float',
      );

      final ldacReport = AudioPipelineReport.evaluate(
        telemetry: ldacTel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );
      expect(ldacReport.fidelityScore, 88);
      expect(ldacReport.fidelityOutputLabel, 'Bluetooth');
      expect(ldacReport.bitExactVerdict, 'No — lossy Bluetooth (LDAC) re-encode');
      expect(ldacReport.isBitExactPositive, isFalse);

      final aptxLosslessReport = AudioPipelineReport.evaluate(
        telemetry: ldacTel.copyWith(
          bluetoothCodec: 'aptX Lossless',
          bluetoothCodecMode: '',
        ),
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );
      expect(aptxLosslessReport.fidelityScore, 100);
      expect(aptxLosslessReport.fidelityGrade, 'Original Quality');
      expect(aptxLosslessReport.fidelityOutputLabel, 'Bluetooth');
      expect(aptxLosslessReport.fidelityVerification, AudioFidelityVerification.unverified);
      expect(aptxLosslessReport.bitPerfectVerified, isFalse);
      expect(aptxLosslessReport.fidelityDeductions, isEmpty);
      expect(aptxLosslessReport.bitExactVerdict, 'Yes (24-bit PCM → 32-bit float)');
      expect(aptxLosslessReport.isBitExactPositive, isTrue);
    });

    test('Standard AudioTrack exactness & DSP deductions match Skift', () {
      const exactTrack = AudioEngineTelemetry(
        outputMode: AudioOutputMode.standard,
        routeKind: 'WIRED',
        sourceSampleRate: 44100,
        sourceBitDepth: 16,
        actualOutputSampleRateHz: 44100,
        outputSampleRate: 44100,
        outputBitDepth: 16,
        outputExact: true,
        outputExactKnown: true,
        outputExactDetail: '16-bit PCM → 16-bit PCM',
      );

      final clean = AudioPipelineReport.evaluate(
        telemetry: exactTrack,
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(clean.fidelityScore, 100);
      expect(clean.fidelityGrade, 'Original Quality');
      expect(clean.fidelityOutputLabel, 'Wired Hi-Res');
      expect(clean.fidelitySummary, 'Handled by Android');
      expect(clean.bitExactVerdict, 'Yes (16-bit PCM → 16-bit PCM)');
      expect(clean.isBitExactPositive, isTrue);

      final withEqAndLoudness = AudioPipelineReport.evaluate(
        telemetry: exactTrack,
        fx: AudioFxState(
          eqBands: <double>[3.0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        ),
        playerVolume: 0.8,
      );
      // Loudness (-4) + Equalizer (-8) = 88
      expect(withEqAndLoudness.fidelityScore, 88);
      expect(withEqAndLoudness.bitExactVerdict, 'No — loudness normalization');

      final narrowed = AudioPipelineReport.evaluate(
        telemetry: exactTrack.copyWith(
          sourceSampleRate: 96000,
          sourceBitDepth: 24,
          actualOutputSampleRateHz: 96000,
          outputSampleRate: 96000,
          outputBitDepth: 16,
          outputExact: false,
          outputExactKnown: true,
          outputExactDetail: '24-bit PCM → 16-bit PCM; precision reduced',
        ),
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );
      expect(narrowed.fidelityScore, 88);
      expect(
        narrowed.bitExactVerdict,
        'No — 24-bit PCM → 16-bit PCM; precision reduced',
      );
      expect(narrowed.isBitExactPositive, isFalse);
    });

    test('Direct Hi-Res PCM reports 100 / Original Quality / DIRECT_REQUESTED', () {
      const directPcmTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.directPcm,
        driverLabel: 'Direct Hi-Res PCM',
        deviceName: 'HiBy DAP',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        outputSampleRate: 96000,
        outputBitDepth: 24,
        isBitPerfectActive: true,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: false,
        verificationTier: 'DIRECT_REQUESTED',
      );

      final report = AudioPipelineReport.evaluate(
        telemetry: directPcmTel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );

      expect(report.fidelityScore, 100);
      expect(report.fidelityGrade, 'Original Quality');
      expect(report.fidelityOutputLabel, 'Direct PCM');
      expect(report.fidelitySummary, 'Direct path to DAC');
      expect(report.bitExactVerdict, 'Requested — direct PCM path');
      expect(report.bitPerfectVerified, isFalse);
    });

    test('openingUsb holds Direct USB at Checking Output until first frame advances', () {
      const openingTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        driverLabel: 'Direct USB',
        deviceName: 'Cayin RU7',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        outputSampleRate: 96000,
        outputBitDepth: 24,
        isDirectActive: false,
        openingUsb: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: false,
        verificationTier: 'DIRECT_UNVERIFIED',
      );

      final report = AudioPipelineReport.evaluate(
        telemetry: openingTel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );

      expect(report.fidelityScore, 100);
      expect(report.fidelityGrade, 'Checking Output');
      expect(report.fidelityOutputLabel, 'Direct USB');
      expect(report.fidelitySummary, 'Matching DAC output…');
      expect(report.bitExactVerdict, 'Direct USB — matching output');
      expect(report.bitPerfectVerified, isFalse);
      expect(report.isBitExactPositive, isFalse);
    });

    test('Stale AudioTrack snapshot (audioTrackMatchesSource=false) is ignored on track switch', () {
      const staleTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.standard,
        routeKind: 'WIRED',
        sourceSampleRate: 44100,
        sourceBitDepth: 16,
        audioTrackMatchesSource: false,
        actualOutputSampleRateHz: 192000,
        outputSampleRate: 192000,
        outputBitDepth: 16,
        outputExact: false,
        outputExactKnown: true,
        outputExactDetail: '24-bit PCM → 16-bit PCM; precision reduced',
      );

      final report = AudioPipelineReport.evaluate(
        telemetry: staleTel,
        fx: flatFx,
        playerVolume: 1.0,
      );

      // Must NOT inherit stale -12 (narrowed) or -8 (resampled 44.1->192k) penalties from previous FLAC!
      expect(report.fidelityScore, 100);
      expect(report.fidelityDeductions, isEmpty);
      expect(report.fidelityGrade, 'Checking Output');
      expect(report.fidelitySummary, 'Matching DAC output…');
    });

    test('System Equalizer, Root Audio FX, and Precise Volume deductions match Skift', () {
      const baseTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.standard,
        routeKind: 'WIRED',
        sourceSampleRate: 44100,
        sourceBitDepth: 16,
        audioTrackMatchesSource: true,
        actualOutputSampleRateHz: 44100,
        outputSampleRate: 44100,
        outputBitDepth: 16,
        outputExact: true,
        outputExactKnown: true,
        outputExactDetail: '16-bit PCM → 16-bit PCM',
      );

      final sysEq = AudioPipelineReport.evaluate(
        telemetry: baseTel.copyWith(systemEqActive: true),
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(sysEq.fidelityScore, 92);
      expect(sysEq.bitExactVerdict, 'No — system equalizer');
      expect(sysEq.isBitExactPositive, isFalse);

      final rootFx = AudioPipelineReport.evaluate(
        telemetry: baseTel.copyWith(rootAudioEffectActive: true),
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(rootFx.fidelityScore, 92);
      expect(rootFx.bitExactVerdict, 'No — root audio effect');
      expect(rootFx.isBitExactPositive, isFalse);

      final preciseVol = AudioPipelineReport.evaluate(
        telemetry: baseTel.copyWith(preciseVolumeScale: 0.85),
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(preciseVol.fidelityScore, 96);
      expect(preciseVol.bitExactVerdict, 'No — precise volume attenuation');
      expect(preciseVol.isBitExactPositive, isFalse);

      final sysSpatial = AudioPipelineReport.evaluate(
        telemetry: baseTel.copyWith(systemSpatializerActive: true),
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(sysSpatial.fidelityScore, 92);
      expect(sysSpatial.bitExactVerdict, 'No — spatial audio');
      expect(sysSpatial.isBitExactPositive, isFalse);
    });

    test('Native DSD and USB DoP score 100 / Bit-Perfect when verified; decimated DSD deducts -6', () {
      const nativeDsdTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        driverLabel: 'Direct USB',
        deviceName: 'Cayin RU7',
        codecName: 'DSD128',
        sourceSampleRate: 705600,
        sourceBitDepth: 1,
        outputSampleRate: 705600,
        outputBitDepth: 1,
        isBitPerfectActive: true,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: true,
        verificationTier: 'VERIFIED',
        dsdMode: 'NATIVE_DSD',
        dsdBitRate: 5644800,
      );

      final nativeReport = AudioPipelineReport.evaluate(
        telemetry: nativeDsdTel,
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(nativeReport.fidelityScore, 100);
      expect(nativeReport.fidelityGrade, 'Bit-Perfect');
      expect(nativeReport.fidelityOutputLabel, 'Native DSD');
      expect(nativeReport.fidelitySummary, 'Native DSD128 sent to DAC');
      expect(nativeReport.bitExactVerdict, 'Yes — Native DSD128 to Cayin RU7');
      expect(nativeReport.bitPerfectVerified, isTrue);
      expect(nativeReport.isBitExactPositive, isTrue);
      expect(nativeReport.fidelityDeductions, isEmpty);

      final dopReport = AudioPipelineReport.evaluate(
        telemetry: nativeDsdTel.copyWith(
          codecName: 'DSD64',
          dsdMode: 'DOP',
          dsdBitRate: 2822400,
        ),
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(dopReport.fidelityScore, 100);
      expect(dopReport.fidelityGrade, 'Bit-Perfect');
      expect(dopReport.fidelityOutputLabel, 'USB DoP');
      expect(dopReport.fidelitySummary, 'DoP DSD64 sent to DAC');
      expect(dopReport.bitExactVerdict, 'Yes — DoP DSD64 to Cayin RU7');
      expect(dopReport.bitPerfectVerified, isTrue);

      const decimatedDsdTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.standard,
        routeKind: 'WIRED',
        codecName: 'DSD64',
        sourceSampleRate: 176400,
        sourceBitDepth: 24,
        audioTrackMatchesSource: true,
        actualOutputSampleRateHz: 176400,
        outputSampleRate: 176400,
        outputBitDepth: 32,
        outputExact: true,
        outputExactKnown: true,
        outputExactDetail: '24-bit PCM → 32-bit float',
        dsdMode: 'NONE',
        dsdBitRate: 2822400,
      );
      final decimatedReport = AudioPipelineReport.evaluate(
        telemetry: decimatedDsdTel,
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(decimatedReport.fidelityScore, 94);
      expect(decimatedReport.bitExactVerdict, 'No — DSD converted to PCM');
      expect(decimatedReport.isBitExactPositive, isFalse);
    });

    test('Hardware ReplayGain stays 100 / Bit-Perfect and surfaces wire proof & clock drift', () {
      final parsed = AudioEngineTelemetry.fromPlatformMap(<String, Object?>{
        'outputMode': 1,
        'bitPerfectMode': 'USB_DIRECT',
        'driverLabel': 'Direct USB',
        'deviceName': 'Cayin RU7',
        'codecName': 'FLAC',
        'sourceSampleRate': 96000,
        'sourceBitDepth': 24,
        'outputSampleRate': 96000,
        'outputBitDepth': 24,
        'isBitPerfectActive': true,
        'isDirectActive': true,
        'bitPerfectEnabled': true,
        'isExact': true,
        'isVerified': true,
        'verificationTier': 'VERIFIED',
        'isHardwareVolume': true,
        'hardwareVolumeSupported': true,
        'hardwareVolumePercent': 60,
        'hardwareReplayGainEnabled': true,
        'hardwareReplayGainActive': true,
        'hardwareReplayGainDb': -6.4,
        'keepDacParked': true,
        'feedbackHz': 96000.288,
        'feedbackLocked': true,
        'feedbackPpmCurrent': 3.0,
        'feedbackPpmJitter': 0.4,
        'feedbackPpmHistory': <double>[2.8, 3.2, 3.0],
        'forensicContainerBits': 24,
        'forensicEffectiveBits': 24,
        'forensicBitActivityMask': 0xFFFFFF,
        'forensicZeroPaddedBitDepth': false,
        'forensicTruePeakDbtp': -0.8,
        'forensicIntersamplePeaks': 0,
        'forensicShortTermLufs': -14.2,
        'forensicDynamicRangeDb': 13.4,
        'forensicWireFrames': 48000,
        'forensicWireBitDiffs': 0,
        'forensicWireVerified': true,
        'forensicWireCrc32': 'A1B2C3D4',
        'forensicAnalyzedFrames': 48000,
        'usbXray': <String, Object?>{
          'vendorIdHex': '0x20B1',
          'productIdHex': '0x3008',
          'uacVersion': 'UAC 2.0',
          'linkSpeed': 'HIGH',
        },
      });

      expect(parsed.hardwareReplayGainActive, isTrue);
      expect(parsed.hardwareReplayGainDb, closeTo(-6.4, 0.01));
      expect(parsed.keepDacParked, isTrue);
      expect(parsed.feedbackPpmHistory, hasLength(3));
      expect(parsed.forensicWireVerified, isTrue);
      expect(parsed.forensicWireCrc32, 'A1B2C3D4');
      expect(parsed.usbXray?['uacVersion'], 'UAC 2.0');

      final report = AudioPipelineReport.evaluate(
        telemetry: parsed,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );
      expect(report.fidelityScore, 100);
      expect(report.fidelityGrade, 'Bit-Perfect');
      expect(report.bitPerfectVerified, isTrue);
      expect(
        report.outputEntries.any(
          (e) => e.label == 'HW ReplayGain' && e.value.contains('-6.4 dB'),
        ),
        isTrue,
      );
      expect(
        report.outputEntries.any(
          (e) => e.label == 'Wire Proof' && e.value.contains('A1B2C3D4'),
        ),
        isTrue,
      );
      expect(
        report.outputEntries.any(
          (e) => e.label == 'Feedback Rate' && e.value.contains('+3.0 ppm'),
        ),
        isTrue,
      );
    });

    test('User-requested Oversampling and PCM->DSD SDM are scored honestly (never fake Bit-Perfect)', () {
      const osTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        deviceName: 'Cayin RU6 R-2R',
        sourceSampleRate: 44100,
        sourceBitDepth: 16,
        outputSampleRate: 176400,
        outputBitDepth: 24,
        isBitPerfectActive: false,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: false,
        isVerified: false,
        verificationTier: 'DIRECT_UNVERIFIED',
        oversamplingActive: true,
        oversamplingMode: '4x',
        resamplerFilter: 'minimum_phase',
        ditherMode: 'shibata_ns',
      );
      final osReport = AudioPipelineReport.evaluate(
        telemetry: osTel,
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(osReport.bitPerfectVerified, isFalse);
      expect(osReport.fidelityScore, 80); // -12 oversampling + -8 resample
      expect(
        osReport.fidelityDeductions
            .any((d) => d.label.contains('Oversampled (Min-Phase FIR)')),
        isTrue,
      );

      const sdmTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        deviceName: 'Cayin RU7',
        codecName: 'FLAC',
        sourceSampleRate: 44100,
        sourceBitDepth: 16,
        outputSampleRate: 352800,
        outputBitDepth: 1,
        isBitPerfectActive: false,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: false,
        isVerified: false,
        verificationTier: 'DIRECT_UNVERIFIED',
        dsdMode: 'NATIVE_DSD',
        dsdBitRate: 2822400,
        pcmToDsdActive: true,
        pcmToDsdMode: 'dsd64',
      );
      final sdmReport = AudioPipelineReport.evaluate(
        telemetry: sdmTel,
        fx: flatFx,
        playerVolume: 1.0,
      );
      expect(sdmReport.bitPerfectVerified, isFalse);
      expect(sdmReport.sourceBits, 16);
      expect(sdmReport.sourceRateHz, 44100);
      expect(
        sdmReport.sourceEntries.any(
          (e) => e.label == 'Bit Depth' && e.value == '16-bit',
        ),
        isTrue,
      );
      expect(
        sdmReport.outputEntries.any(
          (e) => e.label == 'Output' && e.value == 'Native DSD / DSD64',
        ),
        isTrue,
      );
      expect(
        sdmReport.bitExactVerdict,
        'No — PCM modulated to DSD64 (5th-Order SDM)',
      );
      // Only -12 for 5th-Order SDM; must NOT double-deduct -8 as PCM resampling (44.1 -> 2822.4 kHz).
      expect(sdmReport.fidelityScore, 88);
      expect(sdmReport.fidelityDeductions.length, 1);
      expect(
        sdmReport.fidelityDeductions
            .any((d) => d.label.contains('5th-Order SDM')),
        isTrue,
      );
      expect(
        sdmReport.fidelityDeductions
            .any((d) => d.label.startsWith('Resampled')),
        isFalse,
      );
      expect(
        sdmReport.fidelityDeductions
            .any((d) => d.label == 'DSD converted to PCM'),
        isFalse,
      );
      expect(
        sdmReport.fidelityDeductions
            .any((d) => d.label.contains('narrower than decoded PCM')),
        isFalse,
      );

      // Auto ISP-Safe Headroom (-3 dB) & BS2B Crossfeed are accounted honestly on normal path
      const stdTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.standard,
        routeKind: 'WIRED',
        sourceSampleRate: 44100,
        sourceBitDepth: 16,
        audioTrackMatchesSource: true,
        actualOutputSampleRateHz: 44100,
        outputSampleRate: 44100,
        outputBitDepth: 16,
        outputExact: true,
        outputExactKnown: true,
        outputExactDetail: '16-bit PCM → 16-bit PCM',
        dsp64BitPrecision: true,
      );
      final ispAndBs2b = AudioPipelineReport.evaluate(
        telemetry: stdTel,
        fx: AudioFxState(
          limiterEnabled: false,
          autoIspHeadroom: true,
          crossfeedLevel: 0.65,
          crossfeedPreset: 'jmeier',
        ),
        playerVolume: 1.0,
      );
      // -4 ISP headroom + -8 BS2B spatial = 88
      expect(ispAndBs2b.fidelityScore, 88);
      expect(
        ispAndBs2b.dspEntries.any(
          (e) => e.label == 'PCM Format' && e.value.startsWith('64-bit Double'),
        ),
        isTrue,
      );
      expect(
        ispAndBs2b.dspEntries.any(
          (e) => e.label == 'Stereo / Spatial' && e.value.contains('Jan Meier'),
        ),
        isTrue,
      );
      expect(
        ispAndBs2b.fidelityDeductions.any((d) => d.label == 'ISP headroom (-3 dB)'),
        isTrue,
      );
    });

    test('Wire bit-diff proof revokes Bit-Perfect and non-USB opening stays at Checking Output', () {
      const wireDiffTel = AudioEngineTelemetry(
        outputMode: AudioOutputMode.usbDirect,
        driverLabel: 'Direct USB',
        deviceName: 'Cayin RU7',
        codecName: 'FLAC',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        outputSampleRate: 96000,
        outputBitDepth: 24,
        isBitPerfectActive: true,
        isDirectActive: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: true,
        verificationTier: 'VERIFIED',
        forensicWireFrames: 48000,
        forensicWireBitDiffs: 3,
        forensicWireVerified: false,
      );
      final wireDiffReport = AudioPipelineReport.evaluate(
        telemetry: wireDiffTel,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );
      expect(wireDiffReport.bitPerfectVerified, isFalse);
      expect(wireDiffReport.fidelityScore, 88);
      expect(wireDiffReport.bitExactVerdict, 'No — 3 wire bit diffs detected');
      expect(wireDiffReport.isBitExactPositive, isFalse);
      expect(
        wireDiffReport.fidelityDeductions
            .any((d) => d.label == 'Decoded-to-wire PCM mismatch (3 diffs)'),
        isTrue,
      );

      const openingDirectPcm = AudioEngineTelemetry(
        outputMode: AudioOutputMode.directPcm,
        driverLabel: 'Direct Hi-Res PCM',
        deviceName: 'LG Quad DAC',
        sourceSampleRate: 96000,
        sourceBitDepth: 24,
        outputSampleRate: 96000,
        outputBitDepth: 24,
        isDirectActive: false,
        openingUsb: true,
        bitPerfectEnabled: true,
        isExact: true,
        isVerified: false,
        verificationTier: 'DIRECT_REQUESTED',
      );
      final openingReport = AudioPipelineReport.evaluate(
        telemetry: openingDirectPcm,
        fx: flatFx,
        playerVolume: 1.0,
        activeStream: flac24_96,
      );
      expect(openingReport.fidelityGrade, 'Checking Output');
      expect(openingReport.fidelityOutputLabel, 'Direct PCM');
      expect(openingReport.bitExactVerdict, 'Direct PCM — matching output');
      expect(openingReport.bitPerfectVerified, isFalse);
    });
  });
}
