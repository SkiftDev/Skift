import '../models/audio_fx_state.dart';
import '../models/media_track.dart';
import '../network/resolved_audio_stream.dart';

/// Active hardware/software output path reported by the native bit-perfect
/// native bit-perfect engine.
enum AudioOutputMode {
  standard(0),
  usbDirect(1),
  aaudioExclusive(2),
  androidMixer(3),
  directPcm(4);

  const AudioOutputMode(this.nativeValue);

  final int nativeValue;

  static AudioOutputMode fromNative(int raw) => switch (raw) {
        1 => AudioOutputMode.usbDirect,
        2 => AudioOutputMode.aaudioExclusive,
        3 => AudioOutputMode.androidMixer,
        4 => AudioOutputMode.directPcm,
        _ => AudioOutputMode.standard,
      };
}

/// Four explicit bit-perfect output driver modes.
enum BitPerfectDriverMode {
  off('OFF', 'Off'),
  usbDirect('USB_DIRECT', 'Direct USB'),
  dapExclusive('DAP_EXCLUSIVE', 'AAudio Exclusive'),
  usbAndroid('USB_ANDROID', 'Android 14 Mixer');

  const BitPerfectDriverMode(this.nativeName, this.label);

  final String nativeName;
  final String label;

  static BitPerfectDriverMode fromNative(String? raw) =>
      switch (raw?.trim().toUpperCase()) {
        'USB_DIRECT' => BitPerfectDriverMode.usbDirect,
        'DAP_EXCLUSIVE' => BitPerfectDriverMode.dapExclusive,
        'USB_ANDROID' => BitPerfectDriverMode.usbAndroid,
        _ => BitPerfectDriverMode.off,
      };
}

/// Immutable snapshot of bit-perfect audio engine telemetry synced from the
/// Android native bit-perfect engine (`BitPerfectOutput` + `DacVolume`).
class AudioEngineTelemetry {
  const AudioEngineTelemetry({
    this.outputMode = AudioOutputMode.standard,
    this.bitPerfectMode = BitPerfectDriverMode.off,
    this.driverLabel = 'Standard Audio',
    this.deviceName = 'Standard Audio',
    this.codecName = 'AAC-LC',
    this.sourceSampleRate = 44100,
    this.sourceBitDepth = 16,
    this.sourceChannels = 2,
    this.bitrateKbps = 130,
    this.outputSampleRate = 48000,
    this.outputBitDepth = 16,
    this.isBitPerfectActive = false,
    this.isDirectActive = false,
    this.openingUsb = false,
    this.bitPerfectEnabled = false,
    this.bitPerfectReady = false,
    this.isExact = true,
    this.isVerified = false,
    this.verificationTier,
    this.dsdMode = 'NONE',
    this.dsdBitRate = 0,
    this.systemEqActive = false,
    this.rootAudioEffectActive = false,
    this.systemSpatializerActive = false,
    this.preciseVolumeScale = 1.0,
    this.isDacLimited = false,
    this.oversamplingActive = false,
    this.oversamplingMode = 'off',
    this.resamplerFilter = 'linear_phase',
    this.ditherMode = 'shibata_ns',
    this.pcmToDsdActive = false,
    this.pcmToDsdMode = 'off',
    this.dsp64BitPrecision = true,
    this.dsdPreference = 'auto',
    this.dsdPcmCutoffHz = 48000,
    this.dsdPcmGainDb = 0,
    this.keepDacParked = false,
    this.hardwareReplayGainEnabled = true,
    this.hardwareReplayGainActive = false,
    this.hardwareReplayGainDb = 0.0,
    this.dacProfileKey,
    this.fallbackReason,
    this.convertForLimitedDac = false,
    this.usbAllowFixedVolume = false,
    this.isHardwareVolume = false,
    this.isSoftwareVolume = false,
    this.appliedGain = 1.0,
    this.hardwareVolumeSupported = false,
    this.hardwareVolumePercent = 100,
    this.hardwareVolumeDb,
    this.hardwareVolumeMinDb,
    this.hardwareVolumeMaxDb,
    this.underrunCount = 0,
    this.lostFrames = 0,
    this.framesDelivered = 0,
    this.activeUrbsInFlight = 0,
    this.feedbackHz = 0.0,
    this.feedbackPpmCurrent = 0.0,
    this.feedbackPpmJitter = 0.0,
    this.feedbackPpmHistory = const <double>[],
    this.effectiveRateHz = 0.0,
    this.lastTurnaroundUs = 0,
    this.maxTurnaroundUs = 0,
    this.shortUrbCount = 0,
    this.uacVersion = 0,
    this.clockVerified = false,
    this.feedbackLocked = false,
    this.payloadVerified = false,
    this.pacingMode,
    this.verificationBlocker,
    this.streamElapsedMs = 0,
    this.clockSourceId = 0,
    this.activeAltSetting = 0,
    this.nativeLibraryLoaded = false,
    this.decoderName,
    this.decoderOutputEncoding,
    this.decoderSampleRateHz = 0,
    this.decoderChannelCount = 0,
    this.audioTrackMatchesSource = true,
    this.actualOutputEncoding,
    this.actualOutputSampleRateHz = 0,
    this.actualOutputChannelCount = 0,
    this.outputExact = false,
    this.outputExactKnown = false,
    this.outputExactDetail,
    this.routeKind = 'PHONE',
    this.routeDeviceName,
    this.routeTransportLabel,
    this.systemMixerRateHz = 48000,
    this.directPlaybackSupported = false,
    this.usbCapability,
    this.bluetoothProfile,
    this.bluetoothCodec,
    this.bluetoothCodecMode,
    this.bluetoothCodecSampleRateHz,
    this.bluetoothCodecBitDepth,
    this.usbXray,
    this.forensicContainerBits = 0,
    this.forensicEffectiveBits = 0,
    this.forensicBitActivityMask = 0,
    this.forensicZeroPaddedBitDepth = false,
    this.forensicSamplePeakDbfs = -120.0,
    this.forensicTruePeakDbtp = -120.0,
    this.forensicIntersamplePeaks = 0,
    this.forensicShortTermLufs = -70.0,
    this.forensicDynamicRangeDb = 0.0,
    this.forensicWireFrames = 0,
    this.forensicWireBitDiffs = 0,
    this.forensicWireVerified = false,
    this.forensicWireCrc32 = '',
    this.forensicAnalyzedFrames = 0,
  });

  final AudioOutputMode outputMode;
  final BitPerfectDriverMode bitPerfectMode;
  final String driverLabel;
  final String deviceName;
  final String codecName;
  final int sourceSampleRate;
  final int sourceBitDepth;
  final int sourceChannels;
  final int bitrateKbps;
  final int outputSampleRate;
  final int outputBitDepth;
  final bool isBitPerfectActive;
  final bool isDirectActive;
  final bool openingUsb;
  final bool bitPerfectEnabled;
  final bool bitPerfectReady;
  final bool isExact;
  final bool isVerified;
  final String? verificationTier;
  final String dsdMode;
  final int dsdBitRate;
  final bool systemEqActive;
  final bool rootAudioEffectActive;
  final bool systemSpatializerActive;
  final double preciseVolumeScale;
  final bool isDacLimited;
  final bool oversamplingActive;
  final String oversamplingMode;
  final String resamplerFilter;
  final String ditherMode;
  final bool pcmToDsdActive;
  final String pcmToDsdMode;
  final bool dsp64BitPrecision;
  final String dsdPreference;
  final int dsdPcmCutoffHz;
  final int dsdPcmGainDb;
  final bool keepDacParked;
  final bool hardwareReplayGainEnabled;
  final bool hardwareReplayGainActive;
  final double hardwareReplayGainDb;
  final String? dacProfileKey;
  final String? fallbackReason;
  final bool convertForLimitedDac;
  final bool usbAllowFixedVolume;
  final bool isHardwareVolume;
  final bool isSoftwareVolume;
  final double appliedGain;
  final bool hardwareVolumeSupported;
  final int hardwareVolumePercent;
  final double? hardwareVolumeDb;
  final double? hardwareVolumeMinDb;
  final double? hardwareVolumeMaxDb;
  final int underrunCount;
  final int lostFrames;
  final int framesDelivered;
  final int activeUrbsInFlight;
  final double feedbackHz;
  final double feedbackPpmCurrent;
  final double feedbackPpmJitter;
  final List<double> feedbackPpmHistory;
  final double effectiveRateHz;
  final int lastTurnaroundUs;
  final int maxTurnaroundUs;
  final int shortUrbCount;
  final int uacVersion;
  final bool clockVerified;
  final bool feedbackLocked;
  final bool payloadVerified;
  final String? pacingMode;
  final String? verificationBlocker;
  final int streamElapsedMs;
  final int clockSourceId;
  final int activeAltSetting;
  final bool nativeLibraryLoaded;
  final String? decoderName;
  final String? decoderOutputEncoding;
  final int decoderSampleRateHz;
  final int decoderChannelCount;
  final bool audioTrackMatchesSource;
  final String? actualOutputEncoding;
  final int actualOutputSampleRateHz;
  final int actualOutputChannelCount;
  final bool outputExact;
  final bool outputExactKnown;
  final String? outputExactDetail;
  final String routeKind;
  final String? routeDeviceName;
  final String? routeTransportLabel;
  final int systemMixerRateHz;
  final bool directPlaybackSupported;
  final String? usbCapability;
  final String? bluetoothProfile;
  final String? bluetoothCodec;
  final String? bluetoothCodecMode;
  final int? bluetoothCodecSampleRateHz;
  final int? bluetoothCodecBitDepth;
  final Map<String, Object?>? usbXray;
  final int forensicContainerBits;
  final int forensicEffectiveBits;
  final int forensicBitActivityMask;
  final bool forensicZeroPaddedBitDepth;
  final double forensicSamplePeakDbfs;
  final double forensicTruePeakDbtp;
  final int forensicIntersamplePeaks;
  final double forensicShortTermLufs;
  final double forensicDynamicRangeDb;
  final int forensicWireFrames;
  final int forensicWireBitDiffs;
  final bool forensicWireVerified;
  final String forensicWireCrc32;
  final int forensicAnalyzedFrames;

  bool get isDirectOutput => outputMode != AudioOutputMode.standard;

  /// True when an exclusive bit-perfect transport is active without writable
  /// DAC hardware volume or safe in-app Direct USB volume -> fader locks at 100% `FIXED`.
  bool get isFaderLockedFixed =>
      isDirectOutput &&
      (isBitPerfectActive || isDirectActive) &&
      !isHardwareVolume &&
      !isSoftwareVolume;

  /// True when Direct USB exposes writable volume control (either DAC Feature
  /// Unit hardware volume or safe in-app Direct USB software attenuation) ->
  /// fader and volume keys drive `DacVolume` directly.
  bool get usesHardwareVolumeFader =>
      isDirectOutput &&
      (isBitPerfectActive || isDirectActive) &&
      (isHardwareVolume || isSoftwareVolume);

  bool get isSourceLossless {
    final c = codecName.toUpperCase();
    return c.contains('FLAC') ||
        c.contains('ALAC') ||
        c.contains('WAV') ||
        c.contains('PCM') ||
        c.contains('DSD') ||
        c.contains('AIFF');
  }

  factory AudioEngineTelemetry.fromPlatformMap(Map<Object?, Object?> map) {
    int readInt(String key, int fallback) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      return fallback;
    }

    int? readNullableInt(String key) {
      final v = map[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      return null;
    }

    double? readNullableDouble(String key) {
      final v = map[key];
      if (v is num) return v.toDouble();
      return null;
    }

    bool readBool(String key, bool fallback) {
      final v = map[key];
      return v is bool ? v : fallback;
    }

    String readString(String key, String fallback) {
      final v = map[key];
      return v is String && v.isNotEmpty ? v : fallback;
    }

    final rawFallback = map['fallbackReason'];
    final fallbackReason =
        rawFallback is String && rawFallback.isNotEmpty ? rawFallback : null;

    final rawPpmHist = map['feedbackPpmHistory'];
    final ppmHistory = rawPpmHist is List
        ? List<double>.unmodifiable(
            rawPpmHist.whereType<num>().map((e) => e.toDouble()),
          )
        : const <double>[];

    Map<String, Object?>? parseUsbXray(Object? raw) {
      if (raw is! Map) return null;
      final out = <String, Object?>{};
      for (final entry in raw.entries) {
        final k = entry.key?.toString();
        if (k == null || k.isEmpty) continue;
        final v = entry.value;
        if (v is List) {
          out[k] = List<Object?>.unmodifiable(
            v.map((item) {
              if (item is Map) {
                return Map<String, Object?>.unmodifiable({
                  for (final e in item.entries)
                    if (e.key != null) e.key.toString(): e.value,
                });
              }
              return item;
            }),
          );
        } else {
          out[k] = v;
        }
      }
      return Map<String, Object?>.unmodifiable(out);
    }

    return AudioEngineTelemetry(
      outputMode: AudioOutputMode.fromNative(readInt('outputMode', 0)),
      bitPerfectMode: BitPerfectDriverMode.fromNative(
        map['bitPerfectMode'] as String?,
      ),
      driverLabel: readString('driverLabel', 'Standard Audio'),
      deviceName: readString('deviceName', 'Standard Audio'),
      codecName: readString('codecName', 'AAC-LC'),
      sourceSampleRate: readInt('sourceSampleRate', 44100),
      sourceBitDepth: readInt('sourceBitDepth', 16),
      sourceChannels: readInt('sourceChannels', 2),
      bitrateKbps: readInt('bitrateKbps', 130),
      outputSampleRate: readInt('outputSampleRate', 48000),
      outputBitDepth: readInt('outputBitDepth', 16),
      isBitPerfectActive: readBool('isBitPerfectActive', false),
      isDirectActive: readBool('isDirectActive', false),
      openingUsb: readBool('openingUsb', false),
      bitPerfectEnabled: readBool('bitPerfectEnabled', false),
      bitPerfectReady: readBool('bitPerfectReady', false),
      isExact: readBool('isExact', true),
      isVerified: readBool('isVerified', false),
      verificationTier: map['verificationTier'] as String?,
      dsdMode: readString('dsdMode', 'NONE'),
      dsdBitRate: readInt('dsdBitRate', 0),
      systemEqActive: readBool('systemEqActive', false),
      rootAudioEffectActive: readBool('rootAudioEffectActive', false),
      systemSpatializerActive: readBool('systemSpatializerActive', false),
      preciseVolumeScale: readNullableDouble('preciseVolumeScale') ?? 1.0,
      isDacLimited: readBool('isDacLimited', false),
      oversamplingActive: readBool('oversamplingActive', false),
      oversamplingMode: readString('oversamplingMode', 'off'),
      resamplerFilter: readString('resamplerFilter', 'linear_phase'),
      ditherMode: readString('ditherMode', 'shibata_ns'),
      pcmToDsdActive: readBool('pcmToDsdActive', false),
      pcmToDsdMode: readString('pcmToDsdMode', 'off'),
      dsp64BitPrecision: readBool('dsp64BitPrecision', true),
      dsdPreference: readString('dsdPreference', 'auto'),
      dsdPcmCutoffHz: readInt('dsdPcmCutoffHz', 48000),
      dsdPcmGainDb: readInt('dsdPcmGainDb', 0),
      keepDacParked: readBool('keepDacParked', false),
      hardwareReplayGainEnabled: readBool('hardwareReplayGainEnabled', true),
      hardwareReplayGainActive: readBool('hardwareReplayGainActive', false),
      hardwareReplayGainDb: readNullableDouble('hardwareReplayGainDb') ?? 0.0,
      dacProfileKey: map['dacProfileKey'] as String?,
      fallbackReason: fallbackReason,
      convertForLimitedDac: readBool('convertForLimitedDac', false),
      usbAllowFixedVolume: readBool('usbAllowFixedVolume', false),
      isHardwareVolume: readBool('isHardwareVolume', false),
      isSoftwareVolume: readBool('isSoftwareVolume', false),
      appliedGain: readNullableDouble('appliedGain') ?? 1.0,
      hardwareVolumeSupported: readBool('hardwareVolumeSupported', false),
      hardwareVolumePercent: readInt('hardwareVolumePercent', 100),
      hardwareVolumeDb: readNullableDouble('hardwareVolumeDb'),
      hardwareVolumeMinDb: readNullableDouble('hardwareVolumeMinDb'),
      hardwareVolumeMaxDb: readNullableDouble('hardwareVolumeMaxDb'),
      underrunCount: readInt('underrunCount', 0),
      lostFrames: readInt('lostFrames', 0),
      framesDelivered: readInt('framesDelivered', 0),
      activeUrbsInFlight: readInt('activeUrbsInFlight', 0),
      feedbackHz: readNullableDouble('feedbackHz') ?? 0.0,
      feedbackPpmCurrent: readNullableDouble('feedbackPpmCurrent') ?? 0.0,
      feedbackPpmJitter: readNullableDouble('feedbackPpmJitter') ?? 0.0,
      feedbackPpmHistory: ppmHistory,
      effectiveRateHz: readNullableDouble('effectiveRateHz') ?? 0.0,
      lastTurnaroundUs: readInt('lastTurnaroundUs', 0),
      maxTurnaroundUs: readInt('maxTurnaroundUs', 0),
      shortUrbCount: readInt('shortUrbCount', 0),
      uacVersion: readInt('uacVersion', 0),
      clockVerified: readBool('clockVerified', false),
      feedbackLocked: readBool('feedbackLocked', false),
      payloadVerified: readBool('payloadVerified', false),
      pacingMode: map['pacingMode'] as String?,
      verificationBlocker: map['verificationBlocker'] as String?,
      streamElapsedMs: readInt('streamElapsedMs', 0),
      clockSourceId: readInt('clockSourceId', 0),
      activeAltSetting: readInt('activeAltSetting', 0),
      nativeLibraryLoaded: readBool('nativeLibraryLoaded', false),
      decoderName: map['decoderName'] as String?,
      decoderOutputEncoding: map['decoderOutputEncoding'] as String?,
      decoderSampleRateHz: readInt('decoderSampleRateHz', 0),
      decoderChannelCount: readInt('decoderChannelCount', 0),
      audioTrackMatchesSource: readBool('audioTrackMatchesSource', false),
      actualOutputEncoding: map['actualOutputEncoding'] as String?,
      actualOutputSampleRateHz: readInt('actualOutputSampleRateHz', 0),
      actualOutputChannelCount: readInt('actualOutputChannelCount', 0),
      outputExact: readBool('outputExact', false),
      outputExactKnown: readBool('outputExactKnown', false),
      outputExactDetail: map['outputExactDetail'] as String?,
      routeKind: readString('routeKind', 'PHONE'),
      routeDeviceName: map['routeDeviceName'] as String?,
      routeTransportLabel: map['routeTransportLabel'] as String?,
      systemMixerRateHz: readInt('systemMixerRateHz', 48000),
      directPlaybackSupported: readBool('directPlaybackSupported', false),
      usbCapability: map['usbCapability'] as String?,
      bluetoothProfile: map['bluetoothProfile'] as String?,
      bluetoothCodec: map['bluetoothCodec'] as String?,
      bluetoothCodecMode: map['bluetoothCodecMode'] as String?,
      bluetoothCodecSampleRateHz: readNullableInt('bluetoothCodecSampleRateHz'),
      bluetoothCodecBitDepth: readNullableInt('bluetoothCodecBitDepth'),
      usbXray: parseUsbXray(map['usbXray']),
      forensicContainerBits: readInt('forensicContainerBits', 0),
      forensicEffectiveBits: readInt('forensicEffectiveBits', 0),
      forensicBitActivityMask: readInt('forensicBitActivityMask', 0),
      forensicZeroPaddedBitDepth: readBool('forensicZeroPaddedBitDepth', false),
      forensicSamplePeakDbfs:
          readNullableDouble('forensicSamplePeakDbfs') ?? -120.0,
      forensicTruePeakDbtp:
          readNullableDouble('forensicTruePeakDbtp') ?? -120.0,
      forensicIntersamplePeaks: readInt('forensicIntersamplePeaks', 0),
      forensicShortTermLufs:
          readNullableDouble('forensicShortTermLufs') ?? -70.0,
      forensicDynamicRangeDb:
          readNullableDouble('forensicDynamicRangeDb') ?? 0.0,
      forensicWireFrames: readInt('forensicWireFrames', 0),
      forensicWireBitDiffs: readInt('forensicWireBitDiffs', 0),
      forensicWireVerified: readBool('forensicWireVerified', false),
      forensicWireCrc32: (map['forensicWireCrc32'] as String?) ?? '',
      forensicAnalyzedFrames: readInt('forensicAnalyzedFrames', 0),
    );
  }

  AudioEngineTelemetry copyWith({
    AudioOutputMode? outputMode,
    BitPerfectDriverMode? bitPerfectMode,
    String? driverLabel,
    String? deviceName,
    String? codecName,
    int? sourceSampleRate,
    int? sourceBitDepth,
    int? sourceChannels,
    int? bitrateKbps,
    int? outputSampleRate,
    int? outputBitDepth,
    bool? isBitPerfectActive,
    bool? isDirectActive,
    bool? openingUsb,
    bool? bitPerfectEnabled,
    bool? bitPerfectReady,
    bool? isExact,
    bool? isVerified,
    String? verificationTier,
    String? dsdMode,
    int? dsdBitRate,
    bool? systemEqActive,
    bool? rootAudioEffectActive,
    bool? systemSpatializerActive,
    double? preciseVolumeScale,
    bool? isDacLimited,
    bool? oversamplingActive,
    String? oversamplingMode,
    String? resamplerFilter,
    String? ditherMode,
    bool? pcmToDsdActive,
    String? pcmToDsdMode,
    bool? dsp64BitPrecision,
    String? dsdPreference,
    int? dsdPcmCutoffHz,
    int? dsdPcmGainDb,
    bool? keepDacParked,
    bool? hardwareReplayGainEnabled,
    bool? hardwareReplayGainActive,
    double? hardwareReplayGainDb,
    String? dacProfileKey,
    String? fallbackReason,
    bool clearFallbackReason = false,
    bool? convertForLimitedDac,
    bool? usbAllowFixedVolume,
    bool? isHardwareVolume,
    bool? isSoftwareVolume,
    double? appliedGain,
    bool? hardwareVolumeSupported,
    int? hardwareVolumePercent,
    double? hardwareVolumeDb,
    double? hardwareVolumeMinDb,
    double? hardwareVolumeMaxDb,
    int? underrunCount,
    int? lostFrames,
    int? framesDelivered,
    int? activeUrbsInFlight,
    double? feedbackHz,
    double? feedbackPpmCurrent,
    double? feedbackPpmJitter,
    List<double>? feedbackPpmHistory,
    double? effectiveRateHz,
    int? lastTurnaroundUs,
    int? maxTurnaroundUs,
    int? shortUrbCount,
    int? uacVersion,
    bool? clockVerified,
    bool? feedbackLocked,
    bool? payloadVerified,
    String? pacingMode,
    String? verificationBlocker,
    bool clearVerificationBlocker = false,
    int? streamElapsedMs,
    int? clockSourceId,
    int? activeAltSetting,
    bool? nativeLibraryLoaded,
    String? decoderName,
    String? decoderOutputEncoding,
    int? decoderSampleRateHz,
    int? decoderChannelCount,
    bool? audioTrackMatchesSource,
    String? actualOutputEncoding,
    int? actualOutputSampleRateHz,
    int? actualOutputChannelCount,
    bool? outputExact,
    bool? outputExactKnown,
    String? outputExactDetail,
    String? routeKind,
    String? routeDeviceName,
    String? routeTransportLabel,
    int? systemMixerRateHz,
    bool? directPlaybackSupported,
    String? usbCapability,
    String? bluetoothProfile,
    String? bluetoothCodec,
    String? bluetoothCodecMode,
    int? bluetoothCodecSampleRateHz,
    int? bluetoothCodecBitDepth,
    Map<String, Object?>? usbXray,
    int? forensicContainerBits,
    int? forensicEffectiveBits,
    int? forensicBitActivityMask,
    bool? forensicZeroPaddedBitDepth,
    double? forensicSamplePeakDbfs,
    double? forensicTruePeakDbtp,
    int? forensicIntersamplePeaks,
    double? forensicShortTermLufs,
    double? forensicDynamicRangeDb,
    int? forensicWireFrames,
    int? forensicWireBitDiffs,
    bool? forensicWireVerified,
    String? forensicWireCrc32,
    int? forensicAnalyzedFrames,
  }) {
    return AudioEngineTelemetry(
      outputMode: outputMode ?? this.outputMode,
      bitPerfectMode: bitPerfectMode ?? this.bitPerfectMode,
      driverLabel: driverLabel ?? this.driverLabel,
      deviceName: deviceName ?? this.deviceName,
      codecName: codecName ?? this.codecName,
      sourceSampleRate: sourceSampleRate ?? this.sourceSampleRate,
      sourceBitDepth: sourceBitDepth ?? this.sourceBitDepth,
      sourceChannels: sourceChannels ?? this.sourceChannels,
      bitrateKbps: bitrateKbps ?? this.bitrateKbps,
      outputSampleRate: outputSampleRate ?? this.outputSampleRate,
      outputBitDepth: outputBitDepth ?? this.outputBitDepth,
      isBitPerfectActive: isBitPerfectActive ?? this.isBitPerfectActive,
      isDirectActive: isDirectActive ?? this.isDirectActive,
      openingUsb: openingUsb ?? this.openingUsb,
      bitPerfectEnabled: bitPerfectEnabled ?? this.bitPerfectEnabled,
      bitPerfectReady: bitPerfectReady ?? this.bitPerfectReady,
      isExact: isExact ?? this.isExact,
      isVerified: isVerified ?? this.isVerified,
      verificationTier: verificationTier ?? this.verificationTier,
      dsdMode: dsdMode ?? this.dsdMode,
      dsdBitRate: dsdBitRate ?? this.dsdBitRate,
      systemEqActive: systemEqActive ?? this.systemEqActive,
      rootAudioEffectActive:
          rootAudioEffectActive ?? this.rootAudioEffectActive,
      systemSpatializerActive:
          systemSpatializerActive ?? this.systemSpatializerActive,
      preciseVolumeScale: preciseVolumeScale ?? this.preciseVolumeScale,
      isDacLimited: isDacLimited ?? this.isDacLimited,
      oversamplingActive: oversamplingActive ?? this.oversamplingActive,
      oversamplingMode: oversamplingMode ?? this.oversamplingMode,
      resamplerFilter: resamplerFilter ?? this.resamplerFilter,
      ditherMode: ditherMode ?? this.ditherMode,
      pcmToDsdActive: pcmToDsdActive ?? this.pcmToDsdActive,
      pcmToDsdMode: pcmToDsdMode ?? this.pcmToDsdMode,
      dsp64BitPrecision: dsp64BitPrecision ?? this.dsp64BitPrecision,
      dsdPreference: dsdPreference ?? this.dsdPreference,
      dsdPcmCutoffHz: dsdPcmCutoffHz ?? this.dsdPcmCutoffHz,
      dsdPcmGainDb: dsdPcmGainDb ?? this.dsdPcmGainDb,
      keepDacParked: keepDacParked ?? this.keepDacParked,
      hardwareReplayGainEnabled:
          hardwareReplayGainEnabled ?? this.hardwareReplayGainEnabled,
      hardwareReplayGainActive:
          hardwareReplayGainActive ?? this.hardwareReplayGainActive,
      hardwareReplayGainDb: hardwareReplayGainDb ?? this.hardwareReplayGainDb,
      dacProfileKey: dacProfileKey ?? this.dacProfileKey,
      fallbackReason:
          clearFallbackReason ? null : (fallbackReason ?? this.fallbackReason),
      convertForLimitedDac: convertForLimitedDac ?? this.convertForLimitedDac,
      usbAllowFixedVolume: usbAllowFixedVolume ?? this.usbAllowFixedVolume,
      isHardwareVolume: isHardwareVolume ?? this.isHardwareVolume,
      isSoftwareVolume: isSoftwareVolume ?? this.isSoftwareVolume,
      appliedGain: appliedGain ?? this.appliedGain,
      hardwareVolumeSupported:
          hardwareVolumeSupported ?? this.hardwareVolumeSupported,
      hardwareVolumePercent:
          hardwareVolumePercent ?? this.hardwareVolumePercent,
      hardwareVolumeDb: hardwareVolumeDb ?? this.hardwareVolumeDb,
      hardwareVolumeMinDb: hardwareVolumeMinDb ?? this.hardwareVolumeMinDb,
      hardwareVolumeMaxDb: hardwareVolumeMaxDb ?? this.hardwareVolumeMaxDb,
      underrunCount: underrunCount ?? this.underrunCount,
      lostFrames: lostFrames ?? this.lostFrames,
      framesDelivered: framesDelivered ?? this.framesDelivered,
      activeUrbsInFlight: activeUrbsInFlight ?? this.activeUrbsInFlight,
      feedbackHz: feedbackHz ?? this.feedbackHz,
      feedbackPpmCurrent: feedbackPpmCurrent ?? this.feedbackPpmCurrent,
      feedbackPpmJitter: feedbackPpmJitter ?? this.feedbackPpmJitter,
      feedbackPpmHistory: feedbackPpmHistory ?? this.feedbackPpmHistory,
      effectiveRateHz: effectiveRateHz ?? this.effectiveRateHz,
      lastTurnaroundUs: lastTurnaroundUs ?? this.lastTurnaroundUs,
      maxTurnaroundUs: maxTurnaroundUs ?? this.maxTurnaroundUs,
      shortUrbCount: shortUrbCount ?? this.shortUrbCount,
      uacVersion: uacVersion ?? this.uacVersion,
      clockVerified: clockVerified ?? this.clockVerified,
      feedbackLocked: feedbackLocked ?? this.feedbackLocked,
      payloadVerified: payloadVerified ?? this.payloadVerified,
      pacingMode: pacingMode ?? this.pacingMode,
      verificationBlocker: clearVerificationBlocker
          ? null
          : (verificationBlocker ?? this.verificationBlocker),
      streamElapsedMs: streamElapsedMs ?? this.streamElapsedMs,
      clockSourceId: clockSourceId ?? this.clockSourceId,
      activeAltSetting: activeAltSetting ?? this.activeAltSetting,
      nativeLibraryLoaded: nativeLibraryLoaded ?? this.nativeLibraryLoaded,
      decoderName: decoderName ?? this.decoderName,
      decoderOutputEncoding:
          decoderOutputEncoding ?? this.decoderOutputEncoding,
      decoderSampleRateHz: decoderSampleRateHz ?? this.decoderSampleRateHz,
      decoderChannelCount: decoderChannelCount ?? this.decoderChannelCount,
      audioTrackMatchesSource:
          audioTrackMatchesSource ?? this.audioTrackMatchesSource,
      actualOutputEncoding: actualOutputEncoding ?? this.actualOutputEncoding,
      actualOutputSampleRateHz:
          actualOutputSampleRateHz ?? this.actualOutputSampleRateHz,
      actualOutputChannelCount:
          actualOutputChannelCount ?? this.actualOutputChannelCount,
      outputExact: outputExact ?? this.outputExact,
      outputExactKnown: outputExactKnown ?? this.outputExactKnown,
      outputExactDetail: outputExactDetail ?? this.outputExactDetail,
      routeKind: routeKind ?? this.routeKind,
      routeDeviceName: routeDeviceName ?? this.routeDeviceName,
      routeTransportLabel: routeTransportLabel ?? this.routeTransportLabel,
      systemMixerRateHz: systemMixerRateHz ?? this.systemMixerRateHz,
      directPlaybackSupported:
          directPlaybackSupported ?? this.directPlaybackSupported,
      usbCapability: usbCapability ?? this.usbCapability,
      bluetoothProfile: bluetoothProfile ?? this.bluetoothProfile,
      bluetoothCodec: bluetoothCodec ?? this.bluetoothCodec,
      bluetoothCodecMode: bluetoothCodecMode ?? this.bluetoothCodecMode,
      bluetoothCodecSampleRateHz:
          bluetoothCodecSampleRateHz ?? this.bluetoothCodecSampleRateHz,
      bluetoothCodecBitDepth:
          bluetoothCodecBitDepth ?? this.bluetoothCodecBitDepth,
      usbXray: usbXray ?? this.usbXray,
      forensicContainerBits:
          forensicContainerBits ?? this.forensicContainerBits,
      forensicEffectiveBits:
          forensicEffectiveBits ?? this.forensicEffectiveBits,
      forensicBitActivityMask:
          forensicBitActivityMask ?? this.forensicBitActivityMask,
      forensicZeroPaddedBitDepth:
          forensicZeroPaddedBitDepth ?? this.forensicZeroPaddedBitDepth,
      forensicSamplePeakDbfs:
          forensicSamplePeakDbfs ?? this.forensicSamplePeakDbfs,
      forensicTruePeakDbtp: forensicTruePeakDbtp ?? this.forensicTruePeakDbtp,
      forensicIntersamplePeaks:
          forensicIntersamplePeaks ?? this.forensicIntersamplePeaks,
      forensicShortTermLufs:
          forensicShortTermLufs ?? this.forensicShortTermLufs,
      forensicDynamicRangeDb:
          forensicDynamicRangeDb ?? this.forensicDynamicRangeDb,
      forensicWireFrames: forensicWireFrames ?? this.forensicWireFrames,
      forensicWireBitDiffs: forensicWireBitDiffs ?? this.forensicWireBitDiffs,
      forensicWireVerified: forensicWireVerified ?? this.forensicWireVerified,
      forensicWireCrc32: forensicWireCrc32 ?? this.forensicWireCrc32,
      forensicAnalyzedFrames:
          forensicAnalyzedFrames ?? this.forensicAnalyzedFrames,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AudioEngineTelemetry &&
          outputMode == other.outputMode &&
          bitPerfectMode == other.bitPerfectMode &&
          driverLabel == other.driverLabel &&
          deviceName == other.deviceName &&
          codecName == other.codecName &&
          sourceSampleRate == other.sourceSampleRate &&
          sourceBitDepth == other.sourceBitDepth &&
          sourceChannels == other.sourceChannels &&
          bitrateKbps == other.bitrateKbps &&
          outputSampleRate == other.outputSampleRate &&
          outputBitDepth == other.outputBitDepth &&
          isBitPerfectActive == other.isBitPerfectActive &&
          isDirectActive == other.isDirectActive &&
          openingUsb == other.openingUsb &&
          bitPerfectEnabled == other.bitPerfectEnabled &&
          bitPerfectReady == other.bitPerfectReady &&
          isExact == other.isExact &&
          isVerified == other.isVerified &&
          verificationTier == other.verificationTier &&
          dsdMode == other.dsdMode &&
          dsdBitRate == other.dsdBitRate &&
          systemEqActive == other.systemEqActive &&
          rootAudioEffectActive == other.rootAudioEffectActive &&
          systemSpatializerActive == other.systemSpatializerActive &&
          (preciseVolumeScale - other.preciseVolumeScale).abs() < 0.002 &&
          isDacLimited == other.isDacLimited &&
          fallbackReason == other.fallbackReason &&
          convertForLimitedDac == other.convertForLimitedDac &&
          usbAllowFixedVolume == other.usbAllowFixedVolume &&
          isHardwareVolume == other.isHardwareVolume &&
          isSoftwareVolume == other.isSoftwareVolume &&
          (appliedGain - other.appliedGain).abs() < 0.002 &&
          hardwareVolumeSupported == other.hardwareVolumeSupported &&
          hardwareVolumePercent == other.hardwareVolumePercent &&
          hardwareVolumeDb == other.hardwareVolumeDb &&
          underrunCount == other.underrunCount &&
          lostFrames == other.lostFrames &&
          framesDelivered == other.framesDelivered &&
          activeUrbsInFlight == other.activeUrbsInFlight &&
          (feedbackHz - other.feedbackHz).abs() < 0.05 &&
          shortUrbCount == other.shortUrbCount &&
          uacVersion == other.uacVersion &&
          clockVerified == other.clockVerified &&
          feedbackLocked == other.feedbackLocked &&
          payloadVerified == other.payloadVerified &&
          pacingMode == other.pacingMode &&
          verificationBlocker == other.verificationBlocker &&
          streamElapsedMs == other.streamElapsedMs &&
          clockSourceId == other.clockSourceId &&
          activeAltSetting == other.activeAltSetting &&
          nativeLibraryLoaded == other.nativeLibraryLoaded &&
          decoderName == other.decoderName &&
          decoderOutputEncoding == other.decoderOutputEncoding &&
          decoderSampleRateHz == other.decoderSampleRateHz &&
          decoderChannelCount == other.decoderChannelCount &&
          audioTrackMatchesSource == other.audioTrackMatchesSource &&
          actualOutputEncoding == other.actualOutputEncoding &&
          actualOutputSampleRateHz == other.actualOutputSampleRateHz &&
          actualOutputChannelCount == other.actualOutputChannelCount &&
          outputExact == other.outputExact &&
          outputExactKnown == other.outputExactKnown &&
          outputExactDetail == other.outputExactDetail &&
          routeKind == other.routeKind &&
          routeDeviceName == other.routeDeviceName &&
          routeTransportLabel == other.routeTransportLabel &&
          systemMixerRateHz == other.systemMixerRateHz &&
          directPlaybackSupported == other.directPlaybackSupported &&
          usbCapability == other.usbCapability &&
          bluetoothProfile == other.bluetoothProfile &&
          bluetoothCodec == other.bluetoothCodec &&
          bluetoothCodecMode == other.bluetoothCodecMode &&
          bluetoothCodecSampleRateHz == other.bluetoothCodecSampleRateHz &&
          bluetoothCodecBitDepth == other.bluetoothCodecBitDepth &&
          oversamplingActive == other.oversamplingActive &&
          oversamplingMode == other.oversamplingMode &&
          resamplerFilter == other.resamplerFilter &&
          ditherMode == other.ditherMode &&
          pcmToDsdActive == other.pcmToDsdActive &&
          pcmToDsdMode == other.pcmToDsdMode &&
          dsp64BitPrecision == other.dsp64BitPrecision &&
          dsdPreference == other.dsdPreference &&
          dsdPcmCutoffHz == other.dsdPcmCutoffHz &&
          dsdPcmGainDb == other.dsdPcmGainDb &&
          keepDacParked == other.keepDacParked &&
          hardwareReplayGainEnabled == other.hardwareReplayGainEnabled &&
          hardwareReplayGainActive == other.hardwareReplayGainActive &&
          (hardwareReplayGainDb - other.hardwareReplayGainDb).abs() < 0.05 &&
          dacProfileKey == other.dacProfileKey &&
          (feedbackPpmCurrent - other.feedbackPpmCurrent).abs() < 0.05 &&
          feedbackPpmHistory.length == other.feedbackPpmHistory.length &&
          forensicContainerBits == other.forensicContainerBits &&
          forensicEffectiveBits == other.forensicEffectiveBits &&
          forensicBitActivityMask == other.forensicBitActivityMask &&
          forensicZeroPaddedBitDepth == other.forensicZeroPaddedBitDepth &&
          (forensicTruePeakDbtp - other.forensicTruePeakDbtp).abs() < 0.05 &&
          forensicIntersamplePeaks == other.forensicIntersamplePeaks &&
          (forensicShortTermLufs - other.forensicShortTermLufs).abs() < 0.1 &&
          (forensicDynamicRangeDb - other.forensicDynamicRangeDb).abs() < 0.1 &&
          forensicWireFrames == other.forensicWireFrames &&
          forensicWireBitDiffs == other.forensicWireBitDiffs &&
          forensicWireVerified == other.forensicWireVerified &&
          forensicWireCrc32 == other.forensicWireCrc32 &&
          (usbXray == null) == (other.usbXray == null);

  @override
  int get hashCode => Object.hashAll(<Object?>[
        outputMode,
        bitPerfectMode,
        driverLabel,
        deviceName,
        codecName,
        sourceSampleRate,
        sourceBitDepth,
        sourceChannels,
        bitrateKbps,
        outputSampleRate,
        outputBitDepth,
        isBitPerfectActive,
        isDirectActive,
        openingUsb,
        bitPerfectEnabled,
        bitPerfectReady,
        isExact,
        isVerified,
        verificationTier,
        dsdMode,
        dsdBitRate,
        systemEqActive,
        rootAudioEffectActive,
        systemSpatializerActive,
        (preciseVolumeScale * 1000).round(),
        isDacLimited,
        fallbackReason,
        convertForLimitedDac,
        usbAllowFixedVolume,
        isHardwareVolume,
        isSoftwareVolume,
        (appliedGain * 1000).round(),
        hardwareVolumeSupported,
        hardwareVolumePercent,
        hardwareVolumeDb,
        underrunCount,
        lostFrames,
        framesDelivered,
        activeUrbsInFlight,
        feedbackHz.round(),
        shortUrbCount,
        uacVersion,
        clockVerified,
        feedbackLocked,
        payloadVerified,
        pacingMode,
        verificationBlocker,
        streamElapsedMs,
        clockSourceId,
        activeAltSetting,
        nativeLibraryLoaded,
        decoderName,
        decoderOutputEncoding,
        decoderSampleRateHz,
        decoderChannelCount,
        audioTrackMatchesSource,
        actualOutputEncoding,
        actualOutputSampleRateHz,
        actualOutputChannelCount,
        outputExact,
        outputExactKnown,
        outputExactDetail,
        routeKind,
        routeDeviceName,
        routeTransportLabel,
        systemMixerRateHz,
        directPlaybackSupported,
        usbCapability,
        bluetoothProfile,
        bluetoothCodec,
        bluetoothCodecMode,
        bluetoothCodecSampleRateHz,
        bluetoothCodecBitDepth,
        oversamplingActive,
        oversamplingMode,
        resamplerFilter,
        ditherMode,
        pcmToDsdActive,
        pcmToDsdMode,
        dsp64BitPrecision,
        dsdPreference,
        dsdPcmCutoffHz,
        dsdPcmGainDb,
        keepDacParked,
        hardwareReplayGainEnabled,
        hardwareReplayGainActive,
        hardwareReplayGainDb.round(),
        dacProfileKey,
        feedbackPpmHistory.length,
        forensicContainerBits,
        forensicEffectiveBits,
        forensicBitActivityMask,
        forensicZeroPaddedBitDepth,
        forensicTruePeakDbtp.round(),
        forensicIntersamplePeaks,
        forensicShortTermLufs.round(),
        forensicWireFrames,
        forensicWireBitDiffs,
        forensicWireCrc32,
      ]);
}

/// Formats sample rates concisely: `44100` -> `44.1 kHz`, `192000` -> `192 kHz`.
String formatSampleRateKhz(int sampleRateHz) {
  if (sampleRateHz <= 0) return '44.1 kHz';
  final khz = sampleRateHz / 1000.0;
  if ((khz - khz.roundToDouble()).abs() < 0.001) {
    return '${khz.round()} kHz';
  }
  return '${khz.toStringAsFixed(1)} kHz';
}

/// Formats the mid-screen dynamic audio spec row bound to [AudioEngineTelemetry]:
/// - Lossless: e.g. `FLAC · 24-bit / 192 kHz · Lossless`
/// - Lossy:    e.g. `AAC-LC · 44.1 kHz · 130 kbps · Stereo`
String formatDynamicAudioSpecRow(
  AudioEngineTelemetry telemetry, {
  ResolvedAudioStream? activeStream,
  MediaTrack? track,
  StreamQuality? quality,
}) {
  final isLossless =
      activeStream != null ? activeStream.isLossless : telemetry.isSourceLossless;
  final codec = () {
    if (activeStream != null) {
      if (activeStream.isLossless) return 'FLAC';
      if (activeStream.codec.isNotEmpty) return activeStream.codec.toUpperCase();
      if (activeStream.resolvedContainer.isNotEmpty) {
        return activeStream.resolvedContainer.toUpperCase();
      }
    }
    if (telemetry.codecName.isNotEmpty) return telemetry.codecName.toUpperCase();
    return isLossless ? 'FLAC' : 'AAC-LC';
  }();

  final sampleRate = activeStream != null && activeStream.sampleRateHz > 0
      ? activeStream.sampleRateHz
      : telemetry.sourceSampleRate;
  final bitDepth = activeStream != null && activeStream.bitDepth > 0
      ? activeStream.bitDepth
      : (telemetry.sourceBitDepth > 0 ? telemetry.sourceBitDepth : 16);
  final bitrate = activeStream != null && activeStream.bitrateKbps > 0
      ? activeStream.bitrateKbps
      : telemetry.bitrateKbps;
  final channels = activeStream != null && activeStream.channels > 0
      ? activeStream.channels
      : telemetry.sourceChannels;

  if (isLossless) {
    final srLabel = formatSampleRateKhz(sampleRate);
    return '$codec · $bitDepth-bit / $srLabel · Lossless';
  }

  final parts = <String>[codec];
  if (sampleRate > 0) {
    parts.add(formatSampleRateKhz(sampleRate));
  }
  if (bitrate > 0) {
    parts.add('$bitrate kbps');
  } else if (track != null && quality != null && activeStream == null) {
    parts.add(quality.displayName);
  }
  parts.add(channels == 1 ? 'Mono' : 'Stereo');
  return parts.join(' · ');
}

/// Formats the bottom-center output path indicator dynamically from
/// [AudioEngineTelemetry].
String formatOutputPathLabel(AudioEngineTelemetry telemetry) {
  final cleanName = telemetry.deviceName.trim();
  switch (telemetry.outputMode) {
    case AudioOutputMode.usbDirect:
      if (cleanName.isEmpty || cleanName == 'Standard Audio') {
        return 'USB Direct · UAC';
      }
      return 'USB Direct · $cleanName';
    case AudioOutputMode.aaudioExclusive:
      if (cleanName.isEmpty || cleanName == 'Standard Audio') {
        return 'AAudio Exclusive';
      }
      return 'AAudio Exclusive · $cleanName';
    case AudioOutputMode.androidMixer:
      if (cleanName.isEmpty || cleanName == 'Standard Audio') {
        return 'Bit-Perfect Mixer';
      }
      return 'Bit-Perfect Mixer · $cleanName';
    case AudioOutputMode.directPcm:
      if (cleanName.isEmpty || cleanName == 'Standard Audio') {
        return 'Direct PCM';
      }
      return 'Direct PCM · $cleanName';
    case AudioOutputMode.standard:
      return 'Standard Audio';
  }
}
