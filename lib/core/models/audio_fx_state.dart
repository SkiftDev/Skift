import 'dart:math' as math;
import 'dart:ui' show Color;

import '../audio/skift_eq_codec.dart';
import 'sound_lab_options.dart';
export 'sound_lab_options.dart';
import '../audio/spatial_stream_policy.dart';

/// Multi-provider streaming quality presets mirrored from Skift Web
/// (`ytmusic-bridge.js` -> `QUALITY_PRESETS` & `audio_providers.php`).
///
/// - `hires` & `lossless` resolve genuine FLAC streams off YouTube via
///   Monochrome, Tidal, Arcod (Qobuz), and Kuwo FLAC.
/// - `hq320` resolves 320 kbps studio AAC via JioSaavn.
/// - `auto`, `opus` (`high`), `medium`, and `low` stream directly from
///   YouTube Music's Opus / AAC formats.
enum StreamQuality {
  auto(
    apiValue: 'auto',
    shortLabel: 'AUTO',
    displayName: 'Auto (Balanced)',
    specLine: '~128–160k Opus/AAC · YouTube',
    description:
        'Balanced YouTube Music Opus/AAC quality (~128–160 kbps) for fast startup and low data usage.',
  ),
  hires(
    apiValue: 'hires',
    shortLabel: 'HI-RES',
    displayName: 'Hi-Res Lossless (FLAC)',
    specLine: '24-bit · 48–192kHz FLAC',
    description:
        'Streams Hi-Res or CD Lossless FLAC via TD, MC, QB & KW; falls back if unavailable.',
  ),
  lossless(
    apiValue: 'lossless',
    shortLabel: 'FLAC',
    displayName: 'Lossless (FLAC)',
    specLine: '16-bit · 44.1–48kHz FLAC',
    description:
        'Streams genuine lossless FLAC via MC, TD, QB & KW; upgrades to 320k/YT if unavailable.',
  ),
  hq320(
    apiValue: 'hq320',
    shortLabel: '320K',
    displayName: '320 kbps HQ (JS)',
    specLine: '320k AAC · JS',
    description:
        'Switches off YouTube to verified 320 kbps studio AAC via JS; falls back to YouTube High if unmatched.',
  ),
  opus(
    apiValue: 'high',
    shortLabel: 'HIGH',
    displayName: 'High (Opus / AAC)',
    specLine: '~128–256k Opus/AAC · YouTube',
    description:
        'Best YouTube Music lossy audio (Opus 48 kHz / AAC) with fast startup.',
  ),
  medium(
    apiValue: 'medium',
    shortLabel: 'MED',
    displayName: 'Medium',
    specLine: '~64–77k Opus · YouTube',
    description:
        'Balanced clarity and lower bandwidth for mobile or slower connections.',
  ),
  low(
    apiValue: 'low',
    shortLabel: 'LOW',
    displayName: 'Data Saver (Low)',
    specLine: '~32–55k Opus/AAC · YouTube',
    description: 'Minimum data consumption for constrained networks.',
  );

  const StreamQuality({
    required this.apiValue,
    required this.shortLabel,
    required this.displayName,
    required this.specLine,
    required this.description,
  });

  final String apiValue;
  final String shortLabel;
  final String displayName;
  final String specLine;
  final String description;

  bool get wantsLossless =>
      this == StreamQuality.lossless || this == StreamQuality.hires;

  bool get wantsNonYoutubeProvider =>
      wantsLossless || this == StreamQuality.hq320;

  static StreamQuality fromApiValue(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final q in StreamQuality.values) {
      if (q.apiValue == normalized || q.name == normalized) {
        return q;
      }
    }
    return StreamQuality.auto;
  }
}

/// Pre-EQ Spatial Audio & Acoustic Mastering Services.
///
/// Shapes the acoustic stage **before** the equaliser and operates
/// independently of streaming fidelity (YouTube Opus/AAC, 320k HQ, or FLAC).
enum SpatialAudioService {
  off(
    id: 'off',
    displayName: 'Off',
    shortLabel: 'OFF',
    subtitle: 'Standard stereo',
    recommendedFor: '',
    accentColor: Color(0xFF9EA5B4),
    isCoreReference: true,
    usesDeviceSpatializer: false,
  ),
  dolbyAtmos(
    id: 'dolby_atmos',
    displayName: 'Dolby Atmos',
    shortLabel: 'ATMOS',
    subtitle: 'Hardware Atmos passthrough · 7.1.4 Binaural HRIR',
    recommendedFor: 'Films, live recordings, big pop production',
    accentColor: Color(0xFF7B8BFF),
    isCoreReference: true,
    usesDeviceSpatializer: true,
  ),
  dolbyResonance(
    id: 'dolby_resonance',
    displayName: 'Dolby Resonance',
    shortLabel: 'RESONANCE',
    subtitle: 'Image-source 3D acoustic room, 7.1.4 height & 8-line FDN reverb',
    recommendedFor:
        'When you want more than Atmos — films, live sets, big productions',
    accentColor: Color(0xFFE6C267),
    isCoreReference: true,
    usesDeviceSpatializer: true,
  ),
  diracLive(
    id: 'dirac_live',
    displayName: 'DIRAC LIVE',
    shortLabel: 'DIRAC',
    subtitle: 'Partitioned FFT FIR room & phase correction, zero bass hype',
    recommendedFor: 'Podcasts, acoustic, critical listening',
    accentColor: Color(0xFFE3784C),
    isCoreReference: true,
    usesDeviceSpatializer: false,
  ),
  dtsX(
    id: 'dts_x',
    displayName: 'dts:X',
    shortLabel: 'DTS:X',
    subtitle: '7.1 BRIR surround virtualization with LR4 LFE bass & sparkle',
    recommendedFor: 'EDM, hip-hop, action scenes',
    accentColor: Color(0xFF39D2B4),
    isCoreReference: true,
    usesDeviceSpatializer: false,
  ),
  meridian(
    id: 'meridian',
    displayName: 'MERIDIAN',
    shortLabel: 'MERIDIAN',
    subtitle: 'Minimum-phase apodizing FIR (zero pre-ringing) + warm nearfield',
    recommendedFor: 'Jazz, vocals, late-night listening',
    accentColor: Color(0xFFE07AA8),
    isCoreReference: true,
    usesDeviceSpatializer: false,
  ),
  thx(
    id: 'thx',
    displayName: 'THX',
    shortLabel: 'THX',
    subtitle: '64-bit cinema reference linearity & coherence dialog clarity',
    recommendedFor: 'Movies, orchestral, dialogue clarity',
    accentColor: Color(0xFF6DD47E),
    isCoreReference: true,
    usesDeviceSpatializer: false,
  ),
  sony360Ra(
    id: 'sony_360ra',
    displayName: '360 Reality Audio',
    shortLabel: '360RA',
    subtitle: 'Spherical 360° object stage with airy overhead immersion',
    recommendedFor: 'Pop, live concerts, spatial mixes',
    accentColor: Color(0xFFA77BFF),
    isCoreReference: false,
    usesDeviceSpatializer: false,
  ),
  appleSpatial(
    id: 'apple_spatial',
    displayName: 'Spatial Audio HRTF',
    shortLabel: 'HRTF',
    subtitle: 'Front-stage binaural HRTF with crisp acoustic localization',
    recommendedFor: 'Acoustic, studio masters, headphones',
    accentColor: Color(0xFF5AC8FA),
    isCoreReference: false,
    usesDeviceSpatializer: false,
  ),
  auro3d(
    id: 'auro_3d',
    displayName: 'Auro-3D',
    shortLabel: 'AURO-3D',
    subtitle: 'Three-layer vertical acoustic height — ear, height & ceiling',
    recommendedFor: 'Classical, symphonic, ambient halls',
    accentColor: Color(0xFFFFA94D),
    isCoreReference: false,
    usesDeviceSpatializer: false,
  ),
  imaxEnhanced(
    id: 'imax_enhanced',
    displayName: 'IMAX ENHANCED',
    shortLabel: 'IMAX',
    subtitle: 'Theatrical dynamic scale with deep LFE punch and wide headroom',
    recommendedFor: 'Soundtracks, epic scores, blockbuster action',
    accentColor: Color(0xFF3B9EFF),
    isCoreReference: false,
    usesDeviceSpatializer: false,
  ),
  wavesNx(
    id: 'waves_nx',
    displayName: 'WAVES Nx',
    shortLabel: 'WAVES NX',
    subtitle: 'Virtual studio control-room speakers modeled for headphones',
    recommendedFor: 'Mixing reference, studio vocals, rock & indie',
    accentColor: Color(0xFF4CC9F0),
    isCoreReference: false,
    usesDeviceSpatializer: false,
  ),
  bbeSonic(
    id: 'bbe_sonic',
    displayName: 'BBE Sonic Maximizer',
    shortLabel: 'BBE',
    subtitle: 'Phase-aligned harmonic clarity with tight contoured bass',
    recommendedFor: 'Rock, metal, funk, vintage & compressed tracks',
    accentColor: Color(0xFFFF5E7E),
    isCoreReference: false,
    usesDeviceSpatializer: false,
  );

  const SpatialAudioService({
    required this.id,
    required this.displayName,
    required this.shortLabel,
    required this.subtitle,
    required this.recommendedFor,
    required this.accentColor,
    required this.isCoreReference,
    required this.usesDeviceSpatializer,
  });

  final String id;
  final String displayName;
  final String shortLabel;
  final String subtitle;
  final String recommendedFor;
  final Color accentColor;
  final bool isCoreReference;
  final bool usesDeviceSpatializer;

  bool get isActive => this != SpatialAudioService.off;

  static List<SpatialAudioService> get coreReferenceServices =>
      values.where((s) => s.isCoreReference).toList(growable: false);

  static List<SpatialAudioService> get extendedServices =>
      values.where((s) => !s.isCoreReference).toList(growable: false);

  static SpatialAudioService fromId(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final s in SpatialAudioService.values) {
      if (s.id == normalized || s.name.toLowerCase() == normalized) {
        return s;
      }
    }
    return SpatialAudioService.off;
  }
}

/// Real device spatial audio / hardware OEM DSP capability snapshot reported
/// by Android `AudioManager.spatializer` and `AudioEffect.queryEffects()`.
class AudioServiceCapabilities {
  const AudioServiceCapabilities({
    this.spatializerSupported = false,
    this.spatializerEnabled = false,
    this.spatializerAvailable = false,
    this.headTrackerAvailable = false,
    this.deviceDolbyAtmosDetected = false,
    this.deviceDtsDetected = false,
    this.deviceDiracDetected = false,
    this.hardwareVendorLabel = '',
    this.eac3JocSupported = false,
    this.ac4Supported = false,
    this.dtsBitstreamSupported = false,
    this.eac3JocDecoderSupported = false,
    this.eac3DecoderSupported = false,
    this.ac4DecoderSupported = false,
    this.spatialDecoderNames = const [],
    this.probed = false,
    this.nativeSpatialEngineLoaded = false,
  });

  final bool spatializerSupported;
  final bool spatializerEnabled;
  final bool spatializerAvailable;
  final bool headTrackerAvailable;
  final bool deviceDolbyAtmosDetected;
  final bool deviceDtsDetected;
  final bool deviceDiracDetected;
  final String hardwareVendorLabel;
  final bool eac3JocSupported;
  final bool ac4Supported;
  final bool dtsBitstreamSupported;
  final bool eac3JocDecoderSupported;
  final bool eac3DecoderSupported;
  final bool ac4DecoderSupported;
  final List<String> spatialDecoderNames;
  final bool probed;
  final bool nativeSpatialEngineLoaded;

  bool get hasHardwareAtmosBitstream => eac3JocSupported || ac4Supported;

  SpatialCodecSupport toSpatialCodecSupport() => SpatialCodecSupport(
        eac3JocDecoder: eac3JocDecoderSupported,
        eac3Decoder: eac3DecoderSupported,
        ac4Decoder: ac4DecoderSupported,
        eac3JocBitstream: eac3JocSupported,
        ac4Bitstream: ac4Supported,
        decoderNames: spatialDecoderNames,
        probed: probed,
      );

  bool get hasNativeAtmosOrSpatializer =>
      deviceDolbyAtmosDetected ||
      hasHardwareAtmosBitstream ||
      eac3JocDecoderSupported ||
      eac3DecoderSupported ||
      ac4DecoderSupported ||
      (spatializerSupported && spatializerAvailable);

  factory AudioServiceCapabilities.fromMap(Map<Object?, Object?>? map) {
    if (map == null) return const AudioServiceCapabilities();
    final rawDecoders = map['spatialDecoderNames'];
    final decoders = rawDecoders is List
        ? rawDecoders
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];
    return AudioServiceCapabilities(
      spatializerSupported: map['spatializerSupported'] == true,
      spatializerEnabled: map['spatializerEnabled'] == true,
      spatializerAvailable: map['spatializerAvailable'] == true,
      headTrackerAvailable: map['headTrackerAvailable'] == true,
      deviceDolbyAtmosDetected: map['deviceDolbyAtmosDetected'] == true,
      deviceDtsDetected: map['deviceDtsDetected'] == true,
      deviceDiracDetected: map['deviceDiracDetected'] == true,
      hardwareVendorLabel: (map['hardwareVendorLabel'] ?? '').toString(),
      eac3JocSupported: map['eac3JocSupported'] == true,
      ac4Supported: map['ac4Supported'] == true,
      dtsBitstreamSupported: map['dtsBitstreamSupported'] == true,
      eac3JocDecoderSupported: map['eac3JocDecoderSupported'] == true,
      eac3DecoderSupported: map['eac3DecoderSupported'] == true,
      ac4DecoderSupported: map['ac4DecoderSupported'] == true,
      spatialDecoderNames: decoders,
      probed: true,
      nativeSpatialEngineLoaded: map['nativeSpatialEngineLoaded'] == true,
    );
  }
}

/// Smart Mono downmix routing mode (beats Skift EQ single L+R sum toggle by
/// also letting users mirror Left or Right to both ears for single-bud /
/// asymmetric podcast & vintage stereo recordings).
enum MonoMixMode {
  sum('sum', 'L + R Center'),
  left('left', 'Left → Both'),
  right('right', 'Right → Both');

  const MonoMixMode(this.id, this.label);
  final String id;
  final String label;

  static MonoMixMode fromId(String? raw) {
    return switch (raw) {
      'left' => MonoMixMode.left,
      'right' => MonoMixMode.right,
      _ => MonoMixMode.sum,
    };
  }
}

/// Convolution reverb impulse presets mirrored from `studio.php`.
enum ReverbSpaceType {
  room('room', 'Studio Room', 1.4),
  hall('hall', 'Concert Hall', 2.8),
  cathedral('cathedral', 'Cathedral', 5.2),
  plate('plate', 'Bright Plate', 2.1),
  reverse('reverse', 'Reverse Space', 3.4);

  const ReverbSpaceType(this.id, this.label, this.defaultDecaySec);
  final String id;
  final String label;
  final double defaultDecaySec;
}

/// Stutter Gate rhythmic LFO waveform shapes mirrored from `studio.php`.
enum StutterShape {
  square('square', '1/16 Stutter Gate'),
  saw('saw', 'Pluck Shaper Gate'),
  sine('sine', 'Syncopated Groove');

  const StutterShape(this.id, this.label);
  final String id;
  final String label;
}

/// Dynamics Compressor presets mirrored from `studio.php`.
enum CompressorPreset {
  gentle(
    id: 'gentle',
    label: 'Gentle Glue',
    mix: 0.35,
    thresholdDb: -16,
    ratio: 2.5,
    makeupDb: 1.5,
    attackMs: 20,
    releaseMs: 220,
  ),
  master(
    id: 'master',
    label: 'Master Bus',
    mix: 0.55,
    thresholdDb: -18,
    ratio: 4.0,
    makeupDb: 2.5,
    attackMs: 10,
    releaseMs: 180,
  ),
  punch(
    id: 'punch',
    label: 'Punchy Club',
    mix: 0.72,
    thresholdDb: -24,
    ratio: 6.0,
    makeupDb: 4.5,
    attackMs: 5,
    releaseMs: 120,
  ),
  broadcast(
    id: 'broadcast',
    label: 'Broadcast Limiter',
    mix: 0.85,
    thresholdDb: -30,
    ratio: 12.0,
    makeupDb: 6.0,
    attackMs: 2,
    releaseMs: 90,
  );

  const CompressorPreset({
    required this.id,
    required this.label,
    required this.mix,
    required this.thresholdDb,
    required this.ratio,
    required this.makeupDb,
    required this.attackMs,
    required this.releaseMs,
  });

  final String id;
  final String label;
  final double mix;
  final double thresholdDb;
  final double ratio;
  final double makeupDb;
  final double attackMs;
  final double releaseMs;
}

/// Equalizer engine mode — Graphic (5/10/15/31 ISO bands) or full Parametric (PEQ).
enum EqMode {
  graphic('graphic', 'Graphic'),
  parametric('parametric', 'Parametric');

  const EqMode(this.id, this.label);
  final String id;
  final String label;

  static EqMode fromId(String? raw) {
    return raw?.toLowerCase() == 'parametric'
        ? EqMode.parametric
        : EqMode.graphic;
  }
}

/// Biquad filter topology for Parametric EQ bands.
enum ParametricFilterType {
  peaking('peaking', 'PK', 'Peaking', 3, true),
  lowShelf('low_shelf', 'LSC', 'Low Shelf', 4, true),
  highShelf('high_shelf', 'HSC', 'High Shelf', 5, true),
  lowPass('low_pass', 'LPQ', 'Low Pass', 6, false),
  highPass('high_pass', 'HPQ', 'High Pass', 7, false),
  bandPass('band_pass', 'BP', 'Band Pass', 8, false),
  bandPassApo('band_pass_apo', 'BPA', 'BP (APO)', 10, true),
  notch('notch', 'NO', 'Notch', 9, false);

  const ParametricFilterType(
    this.id,
    this.apoCode,
    this.label,
    this.wireTypeId,
    this.usesGain,
  );

  final String id;
  final String apoCode;
  final String label;
  final int wireTypeId;
  final bool usesGain;

  static ParametricFilterType fromId(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    for (final v in ParametricFilterType.values) {
      if (v.id == s || v.apoCode.toLowerCase() == s) return v;
    }
    return ParametricFilterType.peaking;
  }

  static ParametricFilterType fromAutoEqCode(String? raw) {
    final s = (raw ?? '').trim().toUpperCase();
    return switch (s) {
      'LSC' || 'LS' || 'LOW_SHELF' => ParametricFilterType.lowShelf,
      'HSC' || 'HS' || 'HIGH_SHELF' => ParametricFilterType.highShelf,
      'LP' || 'LPQ' || 'LOW_PASS' => ParametricFilterType.lowPass,
      'HP' || 'HPQ' || 'HIGH_PASS' => ParametricFilterType.highPass,
      'NO' || 'NOTCH' => ParametricFilterType.notch,
      'BPA' || 'BP_APO' || 'BAND_PASS_APO' => ParametricFilterType.bandPassApo,
      'BP' || 'BAND_PASS' => ParametricFilterType.bandPass,
      _ => ParametricFilterType.peaking,
    };
  }

  static ParametricFilterType fromWireId(Object? raw) {
    if (raw is num) {
      return switch (raw.toInt()) {
        4 => ParametricFilterType.lowShelf,
        5 => ParametricFilterType.highShelf,
        6 => ParametricFilterType.lowPass,
        7 => ParametricFilterType.highPass,
        8 => ParametricFilterType.bandPass,
        9 => ParametricFilterType.notch,
        10 => ParametricFilterType.bandPassApo,
        _ => ParametricFilterType.peaking,
      };
    }
    return fromId(raw?.toString());
  }
}

/// Independent channel routing per Parametric EQ band (Skift EQ L/R EQ feature).
enum EqChannel {
  stereo('stereo', 'L+R', 0),
  left('left', 'L', 1),
  right('right', 'R', 2);

  const EqChannel(this.id, this.shortLabel, this.wireChannelId);
  final String id;
  final String shortLabel;
  final int wireChannelId;

  static EqChannel fromId(String? raw) {
    return switch ((raw ?? '').trim().toLowerCase()) {
      'left' || 'l' => EqChannel.left,
      'right' || 'r' => EqChannel.right,
      _ => EqChannel.stereo,
    };
  }

  static EqChannel fromWireId(Object? raw) {
    if (raw is num) {
      return switch (raw.toInt()) {
        1 => EqChannel.left,
        2 => EqChannel.right,
        _ => EqChannel.stereo,
      };
    }
    return fromId(raw?.toString());
  }
}

/// Single parametric EQ biquad filter band with independent freq, gain, Q,
/// filter topology, enable switch, and Stereo / Left / Right channel routing.
class ParametricEqBand {
  const ParametricEqBand({
    required this.id,
    this.type = ParametricFilterType.peaking,
    required this.freqHz,
    this.gainDb = 0.0,
    this.q = 1.5,
    this.channel = EqChannel.stereo,
    this.enabled = true,
  });

  final String id;
  final ParametricFilterType type;
  final double freqHz;
  final double gainDb;
  final double q;
  final EqChannel channel;
  final bool enabled;

  bool get isAudiblyActive {
    if (!enabled) return false;
    if (!type.usesGain) return true;
    return gainDb.abs() >= 0.05;
  }

  ParametricEqBand copyWith({
    String? id,
    ParametricFilterType? type,
    double? freqHz,
    double? gainDb,
    double? q,
    EqChannel? channel,
    bool? enabled,
  }) {
    return ParametricEqBand(
      id: id ?? this.id,
      type: type ?? this.type,
      freqHz: (freqHz ?? this.freqHz).clamp(20.0, 24000.0),
      gainDb: (gainDb ?? this.gainDb).clamp(-36.0, 36.0),
      q: (q ?? this.q).clamp(0.1, 30.0),
      channel: channel ?? this.channel,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type.id,
        'freqHz': freqHz,
        'gainDb': gainDb,
        'q': q,
        'channel': channel.id,
        'enabled': enabled,
      };

  factory ParametricEqBand.fromJson(Map<String, dynamic> json) {
    final freq = ((json['freqHz'] ?? json['freq'] ?? 1000.0) as num).toDouble();
    final gain = ((json['gainDb'] ?? json['gain'] ?? 0.0) as num).toDouble();
    final qVal = ((json['q'] ?? 1.5) as num).toDouble();
    return ParametricEqBand(
      id: (json['id'] ?? 'peq_${freq.round()}').toString(),
      type: ParametricFilterType.fromId(json['type']?.toString()),
      freqHz: freq.clamp(20.0, 24000.0),
      gainDb: gain.clamp(-36.0, 36.0),
      q: qVal.clamp(0.1, 30.0),
      channel: EqChannel.fromId(json['channel']?.toString()),
      enabled: json['enabled'] != false,
    );
  }

  static const List<ParametricEqBand> defaultBands = <ParametricEqBand>[
    ParametricEqBand(
      id: 'peq_1',
      type: ParametricFilterType.lowShelf,
      freqHz: 80.0,
      gainDb: 0.0,
      q: 0.71,
    ),
    ParametricEqBand(
      id: 'peq_2',
      type: ParametricFilterType.peaking,
      freqHz: 250.0,
      gainDb: 0.0,
      q: 1.2,
    ),
    ParametricEqBand(
      id: 'peq_3',
      type: ParametricFilterType.peaking,
      freqHz: 1000.0,
      gainDb: 0.0,
      q: 1.41,
    ),
    ParametricEqBand(
      id: 'peq_4',
      type: ParametricFilterType.peaking,
      freqHz: 3500.0,
      gainDb: 0.0,
      q: 1.41,
    ),
    ParametricEqBand(
      id: 'peq_5',
      type: ParametricFilterType.highShelf,
      freqHz: 10000.0,
      gainDb: 0.0,
      q: 0.71,
    ),
  ];
}

/// Output device assignment rule (Skift Sound Lab's per-device auto-assign).
/// Automatically switches EQ, Tone, Preamp, Limiter, and AutoEQ when a specific
/// Bluetooth device, Wired headset, USB DAC, or Phone Speaker becomes active.
class DeviceEqAssignment {
  const DeviceEqAssignment({
    required this.deviceKey,
    required this.deviceLabel,
    required this.deviceKind,
    required this.presetName,
    required this.eqMode,
    required this.graphicBandCount,
    required this.graphicBands,
    required this.parametricBands,
    this.lab = const SoundLabOptions(),
    this.presetSource,
    required this.preampDb,
    required this.autoPreamp,
    required this.limiterEnabled,
    required this.limiterThresholdDb,
    required this.bassGainDb,
    required this.bassFreqHz,
    required this.bassQ,
    required this.trebleGainDb,
    required this.trebleFreqHz,
    required this.trebleQ,
    this.autoEq,
    this.eqEnabled = true,
    this.toneEnabled = true,
    this.autoEqEnabled = true,
    this.stereoWidth,
  });

  /// Stable key: `bt:<normalized_name_or_addr>`, `wired`, `usb`, `speaker`.
  final String deviceKey;
  final String deviceLabel;
  /// Only guided soundstage assignments override the creative width control.
  final double? stereoWidth;
  final String deviceKind;
  final String presetName;
  final EqMode eqMode;
  final int graphicBandCount;
  final List<double> graphicBands;
  final List<ParametricEqBand> parametricBands;
  final SoundLabOptions lab;
  final String? presetSource;
  final double preampDb;
  final bool autoPreamp;
  final bool limiterEnabled;
  final double limiterThresholdDb;
  final double bassGainDb;
  final double bassFreqHz;
  final double bassQ;
  final double trebleGainDb;
  final double trebleFreqHz;
  final double trebleQ;
  final AutoEqEntry? autoEq;
  final bool eqEnabled;
  final bool toneEnabled;
  final bool autoEqEnabled;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'deviceKey': deviceKey,
        'eqEnabled': eqEnabled,
        'toneEnabled': toneEnabled,
        'autoEqEnabled': autoEqEnabled,
        'deviceLabel': deviceLabel,
        if (stereoWidth != null) 'stereoWidth': stereoWidth,
        'deviceKind': deviceKind,
        'presetName': presetName,
        'eqMode': eqMode.id,
        'graphicBandCount': graphicBandCount,
        'graphicBands': graphicBands,
        'parametricBands':
            parametricBands.map((b) => b.toJson()).toList(growable: false),
        'lab': lab.toJson(),
        if (presetSource != null) 'presetSource': presetSource,
        'preampDb': preampDb,
        'autoPreamp': autoPreamp,
        'limiterEnabled': limiterEnabled,
        'limiterThresholdDb': limiterThresholdDb,
        'bassGainDb': bassGainDb,
        'bassFreqHz': bassFreqHz,
        'bassQ': bassQ,
        'trebleGainDb': trebleGainDb,
        'trebleFreqHz': trebleFreqHz,
        'trebleQ': trebleQ,
        if (autoEq != null) 'autoEq': autoEq!.toJson(),
      };

  factory DeviceEqAssignment.fromJson(Map<String, dynamic> json) {
    final gCount = ((json['graphicBandCount'] as num?)?.toInt() ?? 10);
    final rawBands = (json['graphicBands'] as List?)
            ?.map((e) => (e as num).toDouble().clamp(-15.0, 15.0))
            .toList() ??
        List<double>.filled(gCount, 0.0);
    final rawPeq = (json['parametricBands'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .map(ParametricEqBand.fromJson)
            .toList() ??
        ParametricEqBand.defaultBands;
    final rawAuto = json['autoEq'];
    return DeviceEqAssignment(
      stereoWidth: (json['stereoWidth'] as num?)?.toDouble().clamp(0.0, 2.0),
      eqEnabled: json['eqEnabled'] != false,
      toneEnabled: json['toneEnabled'] != false,
      autoEqEnabled: json['autoEqEnabled'] != false,
      deviceKey: (json['deviceKey'] ?? '').toString(),
      deviceLabel: (json['deviceLabel'] ?? 'Output Device').toString(),
      deviceKind: (json['deviceKind'] ?? 'other').toString(),
      presetName: (json['presetName'] ?? 'Custom EQ').toString(),
      eqMode: EqMode.fromId(json['eqMode']?.toString()),
      graphicBandCount: GraphicEqLayouts.validCount(gCount) ? gCount : 10,
      graphicBands: rawBands,
      parametricBands: rawPeq,
      lab: SoundLabOptions.fromJson(json['lab']),
      presetSource: json['presetSource'] as String?,
      preampDb:
          ((json['preampDb'] as num?)?.toDouble() ?? 0.0).clamp(-24.0, 24.0),
      autoPreamp: json['autoPreamp'] == true,
      limiterEnabled: json['limiterEnabled'] != false,
      limiterThresholdDb:
          ((json['limiterThresholdDb'] as num?)?.toDouble() ?? 0.0)
              .clamp(-24.0, 0.0),
      bassGainDb:
          ((json['bassGainDb'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 15.0),
      bassFreqHz:
          ((json['bassFreqHz'] as num?)?.toDouble() ?? 90.0).clamp(20.0, 250.0),
      bassQ: ((json['bassQ'] as num?)?.toDouble() ?? 0.8).clamp(0.1, 2.0),
      trebleGainDb: ((json['trebleGainDb'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 15.0),
      trebleFreqHz: ((json['trebleFreqHz'] as num?)?.toDouble() ?? 10000.0)
          .clamp(5000.0, 15000.0),
      trebleQ: ((json['trebleQ'] as num?)?.toDouble() ?? 0.6).clamp(0.1, 2.0),
      autoEq: rawAuto is Map<String, dynamic>
          ? AutoEqEntry.fromJson(rawAuto)
          : null,
    );
  }
}

/// Intensity tiers for the BoomBox-exclusive Bass+ acoustic profile.
enum BoomBoxBassPlusLevel {
  low(
    id: 'low',
    label: 'Low',
    bassPercent: 50,
    treblePercent: 55,
    bassGainDb: 7.5,
    trebleGainDb: 8.25,
    color: Color(0xFF38D6FF),
  ),
  medium(
    id: 'medium',
    label: 'Medium',
    bassPercent: 60,
    treblePercent: 60,
    bassGainDb: 9.0,
    trebleGainDb: 9.0,
    color: Color(0xFF34E89E),
  ),
  high(
    id: 'high',
    label: 'High',
    bassPercent: 70,
    treblePercent: 65,
    bassGainDb: 10.5,
    trebleGainDb: 9.75,
    color: Color(0xFFFFC13B),
  ),
  xHigh(
    id: 'x_high',
    label: 'X-High',
    bassPercent: 80,
    treblePercent: 75,
    bassGainDb: 12.0,
    trebleGainDb: 11.2,
    color: Color(0xFFFF7A26),
  ),
  max(
    id: 'max',
    label: 'Max',
    bassPercent: 90,
    treblePercent: 75,
    bassGainDb: 13.5,
    trebleGainDb: 11.2,
    color: Color(0xFFFF3366),
  );

  const BoomBoxBassPlusLevel({
    required this.id,
    required this.label,
    required this.bassPercent,
    required this.treblePercent,
    required this.bassGainDb,
    required this.trebleGainDb,
    required this.color,
  });

  final String id;
  final String label;
  final int bassPercent;
  final int treblePercent;
  final double bassGainDb;
  final double trebleGainDb;
  final Color color;

  static BoomBoxBassPlusLevel fromId(String? raw) {
    if (raw == null || raw.isEmpty) return BoomBoxBassPlusLevel.high;
    for (final level in BoomBoxBassPlusLevel.values) {
      if (level.id == raw || level.name == raw) return level;
    }
    return BoomBoxBassPlusLevel.high;
  }
}

/// BoomBox-exclusive Bass+ acoustic profile (10-band graphic EQ + tone stage).
/// Applied directly at the DSP bridge while [AudioFxState.boomBoxBassPlus] is
/// enabled, locking Sound Lab EQ without overwriting the user's saved preset.
abstract final class BoomBoxBassPlusProfile {
  static const List<double> gains10 = [
    -2.9,
    4.3,
    7.8,
    4.2,
    -2.0,
    3.7,
    7.6,
    3.6,
    -1.3,
    3.3,
  ];
  static const bool toneEnabled = true;
  static const double bassGainDb = 12.0;
  static const double trebleGainDb = 11.2;
  static const double bassFreqHz = 90.0;
  static const double bassQ = 0.8;
  static const double trebleFreqHz = 10000.0;
  static const double trebleQ = 0.6;
  static const double preampDb = 0.0;
  static const bool autoPreamp = false;
  static const bool limiterEnabled = true;
  static const double limiterThresholdDb = 0.0;
}

/// Studio & Skift EQ-calibrated Graphic EQ presets (22 presets, auto-resampled
/// to 5, 10, 12, 15, 24, or 31 bands cleanly).
enum EqPreset {
  flat(
    'flat',
    'Flat',
    [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    bassGainDb: 0.0,
    trebleGainDb: 0.0,
  ),
  signature(
    'signature',
    'Skift Signature',
    // The tone filters run in parallel with the bands. Put the kick at
    // 62 Hz, leave room for vocals and lift the air above the presence range.
    [2.4, 3.9, 2.3, -0.8, -0.4, 0.7, 1.9, 1.4, 2.1, 1.3],
    toneEnabled: true,
    bassGainDb: 3.1,
    bassFreqHz: 96.0,
    bassQ: 0.72,
    trebleGainDb: 2.6,
    trebleFreqHz: 8500.0,
    trebleQ: 0.55,
    preampDb: 0.0,
    autoPreamp: true,
    limiterEnabled: true,
    limiterThresholdDb: -0.8,
  ),
  bass(
    'bass',
    'Sub-Bass Boost',
    [6.0, 4.8, 2.0, -0.5, -0.5, 0.0, 0.8, 1.5, 2.0, 1.8],
  ),
  bassTreble(
    'bass_treble',
    'Bass & Treble',
    [6.0, 5.0, 2.5, 0.0, -1.5, -1.0, 1.0, 3.5, 5.0, 5.5],
  ),
  bassExtreme(
    'bass_extreme',
    'Bass Extreme',
    [9.0, 8.0, 5.0, 2.0, 0.0, -0.5, 0.0, 1.0, 1.5, 1.5],
  ),
  softBass(
    'soft_bass',
    'Soft Bass',
    [4.0, 3.5, 2.0, 0.5, 0.0, 0.0, -0.5, -0.5, 0.0, 0.0],
  ),
  vocal(
    'vocal',
    'Vocal Presence',
    [-1.5, -1.0, 0, 1.5, 3.5, 4.5, 3.0, 1.5, 0.5, 0],
  ),
  electronic(
    'electronic',
    'Electronic / Club',
    [5.0, 4.0, 1.5, 0, -1.5, 0.5, 2.5, 3.5, 4.0, 3.0],
  ),
  dance('dance', 'Dance', [6.0, 4.5, 2.0, 0.0, -1.0, 1.0, 3.0, 4.0, 3.5, 2.0]),
  techno(
    'techno',
    'Techno',
    [5.5, 4.0, 1.0, -1.5, -2.0, 0.5, 2.5, 4.5, 5.0, 4.0],
  ),
  rock(
    'rock',
    'Rock Punch',
    [4.0, 3.0, 1.0, -1.0, -1.5, 1.0, 3.0, 4.0, 3.5, 2.5],
  ),
  metal('metal', 'Metal', [5.0, 3.5, 0.5, -2.5, -3.0, 0.5, 3.5, 5.0, 4.5, 3.0]),
  pop('pop', 'Pop', [-1.0, 1.5, 3.5, 4.0, 2.5, 0.0, -1.0, 1.5, 2.5, 3.0]),
  classical(
    'classical',
    'Classical',
    [3.5, 2.5, 1.0, 0.0, -0.5, 0.0, 1.5, 2.5, 3.5, 4.0],
  ),
  jazz('jazz', 'Jazz', [3.0, 2.0, 1.0, 2.0, -1.0, -1.0, 0.5, 2.0, 3.0, 3.5]),
  acoustic(
    'acoustic',
    'Acoustic',
    [2.5, 2.0, 1.0, 0.5, 1.5, 2.0, 2.5, 3.0, 2.5, 1.5],
  ),
  treble(
    'treble',
    'Treble Boost',
    [-1.0, -0.5, 0.0, 0.0, 0.5, 1.5, 3.5, 5.5, 6.5, 7.0],
  ),
  loudness(
    'loudness',
    'Loudness',
    [5.5, 4.0, 1.5, -0.5, -1.5, -1.0, 0.5, 2.5, 4.5, 5.0],
  ),
  phoneSpeaker(
    'phone_speaker',
    'Phone Speaker',
    [-4.0, -1.5, 2.5, 3.0, 1.5, 1.0, 2.5, 3.5, 2.0, 0.5],
  ),
  carAudio(
    'car_audio',
    'Car Audio',
    [4.5, 3.0, -1.5, -2.0, 0.5, 1.5, 2.0, 3.0, 3.5, 2.5],
  ),
  lateNight(
    'late_night',
    'Late Night',
    [2.5, 2.0, 0.5, 0.0, 1.0, 1.5, 1.0, 0.5, 1.5, 2.0],
  ),
  radio(
    'radio',
    'Vintage Radio',
    [-10.0, -8.0, -3.0, 2.5, 4.5, 4.0, 1.5, -4.0, -8.0, -10.0],
  );

  const EqPreset(
    this.id,
    this.label,
    this.gains, {
    this.toneEnabled,
    this.bassGainDb,
    this.trebleGainDb,
    this.bassFreqHz,
    this.bassQ,
    this.trebleFreqHz,
    this.trebleQ,
    this.preampDb,
    this.autoPreamp,
    this.limiterEnabled,
    this.limiterThresholdDb,
  });
  final String id;
  final String label;
  final List<double> gains;
  final bool? toneEnabled;
  final double? bassGainDb;
  final double? trebleGainDb;
  final double? bassFreqHz;
  final double? bassQ;
  final double? trebleFreqHz;
  final double? trebleQ;
  final double? preampDb;
  final bool? autoPreamp;
  final bool? limiterEnabled;
  final double? limiterThresholdDb;

  static const List<String> bandLabels = [
    '32',
    '64',
    '125',
    '250',
    '500',
    '1k',
    '2k',
    '4k',
    '8k',
    '16k',
  ];
}

/// Resonant Sweep Filter modes mirrored from `studio.php`.
enum SweepFilterType {
  off('off', 'Bypass'),
  lowpass('lowpass', 'Low-Pass'),
  highpass('highpass', 'High-Pass'),
  bandpass('bandpass', 'Band-Pass'),
  notch('notch', 'Notch');

  const SweepFilterType(this.id, this.label);
  final String id;
  final String label;
}

/// Tactile Vibe FX macros mirrored from Skift Web Studio (`studio.php` &
/// `assets/js/app.js` `MACRO_PRESETS`).
///
/// `speed` and `pitch` apply through `just_audio` ExoPlayer PlaybackParameters,
/// while all 11 Sound Lab DSP modules (Tape Wobble/Vinyl Crackle, Convolution-
/// Style Reverb with pause-tail drain, Stereo/Ping-Pong Delay, Stutter Gate &
/// Auto-Pan, Overdrive/Bitcrusher/Chorus, Tone Shaper, Dynamics Compressor,
/// Spatial & Binaural 8D, 10-Band Graphic EQ, Resonant Sweep Filter, and
/// Headphone AutoEQ) run natively in real time via `SkiftDspEngine`.
enum VibeMacro {
  original(
    id: 'original',
    label: 'Normal',
    tagline: '1.00x studio master',
    shortBadge: '1.00x',
    svgAsset: 'assets/icons/fx/normal.svg',
    accentColor: Color(0xFFDDB7F9),
    speed: 1.0,
    pitch: 1.0,
    reverbWet: 0.0,
    enableSpatial8d: false,
    lowpassFilter: false,
  ),
  slowedReverb(
    id: 'slowed_reverb',
    label: 'Slowed + Reverb',
    tagline: '0.86x varispeed · hall',
    shortBadge: '0.86x · Hall',
    svgAsset: 'assets/icons/fx/slowed_reverb.svg',
    accentColor: Color(0xFFB398E8),
    speed: 0.86,
    pitch: 0.86,
    reverbWet: 0.34,
    enableSpatial8d: false,
    lowpassFilter: false,
  ),
  slowedReverbV2(
    id: 'slowed_reverb_v2',
    label: 'Slowed + Reverb V2',
    tagline: '0.80x deep · cathedral',
    shortBadge: '0.80x · V2',
    svgAsset: 'assets/icons/fx/slowed_reverb_v2.svg',
    accentColor: Color(0xFFEBD7F7),
    speed: 0.80,
    pitch: 0.80,
    reverbWet: 0.44,
    enableSpatial8d: false,
    lowpassFilter: false,
  ),
  nightcore(
    id: 'nightcore',
    label: 'Nightcore',
    tagline: '1.20x tempo · +3.0 st',
    shortBadge: '1.20x · +3st',
    svgAsset: 'assets/icons/fx/nightcore.svg',
    accentColor: Color(0xFFE9A1C9),
    speed: 1.20,
    pitch: 1.19,
    reverbWet: 0.06,
    enableSpatial8d: false,
    lowpassFilter: false,
  ),
  nightcoreV2(
    id: 'nightcore_v2',
    label: 'Nightcore V2',
    tagline: '1.30x tempo · +4.5 st',
    shortBadge: '1.30x · V2',
    svgAsset: 'assets/icons/fx/nightcore_v2.svg',
    accentColor: Color(0xFFEB9B7A),
    speed: 1.30,
    pitch: 1.30,
    reverbWet: 0.08,
    enableSpatial8d: false,
    lowpassFilter: false,
  ),
  spatial8d(
    id: 'spatial_8d',
    label: '8D Audio',
    tagline: '360° binaural orbit · hall',
    shortBadge: '360° Orbit',
    svgAsset: 'assets/icons/fx/spatial_8d.svg',
    accentColor: Color(0xFF8ECAE6),
    speed: 1.0,
    pitch: 1.0,
    reverbWet: 0.22,
    enableSpatial8d: true,
    lowpassFilter: false,
  ),
  spatial8dSlowedReverb(
    id: 'spatial_8d_slowed',
    label: '8D + Slowed Reverb',
    tagline: '0.86x slowed · cathedral 8D',
    shortBadge: '0.86x · 8D',
    svgAsset: 'assets/icons/fx/spatial_8d_slowed.svg',
    accentColor: Color(0xFFA5A6E8),
    speed: 0.86,
    pitch: 0.86,
    reverbWet: 0.36,
    enableSpatial8d: true,
    lowpassFilter: false,
  ),
  spatial8dNightcore(
    id: 'spatial_8d_nightcore',
    label: '8D Nightcore',
    tagline: '1.20x hyper · plate 8D',
    shortBadge: '1.20x · 8D',
    svgAsset: 'assets/icons/fx/spatial_8d_nightcore.svg',
    accentColor: Color(0xFFE57A96),
    speed: 1.20,
    pitch: 1.19,
    reverbWet: 0.18,
    enableSpatial8d: true,
    lowpassFilter: false,
  ),
  underwater(
    id: 'underwater',
    label: 'Underwater',
    tagline: '0.88x submerged low-pass',
    shortBadge: 'Low-Pass',
    svgAsset: 'assets/icons/fx/underwater.svg',
    accentColor: Color(0xFF7FB5D5),
    speed: 0.88,
    pitch: 0.89,
    reverbWet: 0.54,
    enableSpatial8d: false,
    lowpassFilter: true,
  ),
  partyBathroom(
    id: 'party_bathroom',
    label: 'Party Bathroom',
    tagline: '0.98x muffled tiled room',
    shortBadge: 'Tiled Room',
    svgAsset: 'assets/icons/fx/party_bathroom.svg',
    accentColor: Color(0xFFF0D48A),
    speed: 0.98,
    pitch: 0.97,
    reverbWet: 0.40,
    enableSpatial8d: false,
    lowpassFilter: true,
  );

  const VibeMacro({
    required this.id,
    required this.label,
    required this.tagline,
    required this.shortBadge,
    required this.svgAsset,
    required this.accentColor,
    required this.speed,
    required this.pitch,
    required this.reverbWet,
    required this.enableSpatial8d,
    required this.lowpassFilter,
  });

  final String id;
  final String label;
  final String tagline;
  final String shortBadge;
  final String svgAsset;
  final Color accentColor;
  final double speed;
  final double pitch;
  final double reverbWet;
  final bool enableSpatial8d;
  final bool lowpassFilter;
}

class AutoEqParametricFilter {
  const AutoEqParametricFilter({
    required this.type,
    required this.freq,
    required this.gain,
    required this.q,
    this.channel = EqChannel.stereo,
    this.enabled = true,
  });

  final String type;
  final double freq;
  final double gain;
  final double q;
  final EqChannel channel;
  final bool enabled;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'freq': freq,
        'gain': gain,
        'q': q,
        'channel': channel.id,
        'enabled': enabled,
      };

  static AutoEqParametricFilter? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final freq = (raw['freq'] as num?)?.toDouble();
    final gain = (raw['gain'] as num?)?.toDouble();
    if (freq == null || gain == null) return null;
    return AutoEqParametricFilter(
      type: (raw['type'] ?? 'PK').toString().toUpperCase(),
      channel: EqChannel.fromId(raw['channel']?.toString()),
      enabled: raw['enabled'] != false,
      freq: freq.clamp(20.0, 24000.0),
      gain: gain.clamp(-36.0, 36.0),
      q: ((raw['q'] as num?)?.toDouble() ?? 0.71).clamp(0.1, 30.0),
    );
  }
}

class AutoEqEntry {
  const AutoEqEntry({
    required this.model,
    required this.source,
    required this.path,
    this.target = '',
    this.by = '',
    this.preamp = 0.0,
    this.filters = const <AutoEqParametricFilter>[],
    this.bands = const <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  });

  final String model;
  final String source;
  final String path;
  final String target;
  final String by;
  final double preamp;
  final List<AutoEqParametricFilter> filters;

  /// 10-band Harman target compensation curve matching [EqPreset.bandLabels]
  /// (`32, 64, 125, 250, 500, 1k, 2k, 4k, 8k, 16k` Hz, in dB).
  final List<double> bands;

  String get displayAttribution {
    if (by.isNotEmpty) return by;
    if (target.isNotEmpty) return '$source · $target';
    return source;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'model': model,
        'source': source,
        'path': path,
        'target': target,
        'by': by,
        'preamp': preamp,
        'filters': filters.map((f) => f.toJson()).toList(growable: false),
        'bands': bands,
      };

  factory AutoEqEntry.fromJson(Map<String, dynamic> json) {
    final model = (json['model'] ?? json['name'] ?? '').toString().trim();
    final rawBands = (json['bands'] as List?)
        ?.map((e) => (e as num).toDouble().clamp(-12.0, 12.0))
        .toList();
    final parsedFilters = <AutoEqParametricFilter>[];
    if (json['filters'] is List) {
      for (final item in json['filters'] as List) {
        final f = AutoEqParametricFilter.tryFromJson(item);
        if (f != null) parsedFilters.add(f);
      }
    }
    List<double> resolvedBands;
    if (rawBands != null && rawBands.length == 10) {
      resolvedBands = rawBands;
    } else {
      final matched = defaultProfiles.where(
        (p) => p.model.toLowerCase() == model.toLowerCase(),
      );
      resolvedBands = matched.isNotEmpty
          ? matched.first.bands
          : const <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    }
    return AutoEqEntry(
      model: model,
      source: (json['source'] ?? 'AutoEQ').toString().trim(),
      path: (json['path'] ?? '').toString().trim(),
      target: (json['target'] ?? '').toString().trim(),
      by: (json['by'] ?? '').toString().trim(),
      preamp: ((json['preamp'] as num?)?.toDouble() ?? 0.0).clamp(-24.0, 12.0),
      filters: parsedFilters,
      bands: resolvedBands,
    );
  }

  AutoEqEntry copyWith({
    String? model,
    String? source,
    String? path,
    String? target,
    String? by,
    double? preamp,
    List<AutoEqParametricFilter>? filters,
    List<double>? bands,
  }) {
    return AutoEqEntry(
      model: model ?? this.model,
      source: source ?? this.source,
      path: path ?? this.path,
      target: target ?? this.target,
      by: by ?? this.by,
      preamp: preamp ?? this.preamp,
      filters: filters ?? this.filters,
      bands: bands ?? this.bands,
    );
  }

  static const List<AutoEqEntry> defaultProfiles = [
    AutoEqEntry(
      model: 'Sony WH-1000XM5',
      source: 'oratory1990',
      path: 'results/oratory1990/over-ear/Sony WH-1000XM5',
      bands: <double>[-1.5, -3.5, -4.0, -2.0, 0.5, 1.0, 2.0, 3.0, 2.0, 1.5],
    ),
    AutoEqEntry(
      model: 'Apple AirPods Pro 2',
      source: 'crinacle',
      path: 'results/crinacle/711 in-ear/Apple AirPods Pro 2',
      bands: <double>[1.5, 0.5, -1.0, -0.5, 0.5, 0.5, 1.5, 1.0, -0.5, 2.0],
    ),
    AutoEqEntry(
      model: 'Moondrop Chu II',
      source: 'crinacle',
      path: 'results/crinacle/711 in-ear/Moondrop Chu II',
      bands: <double>[1.5, 1.0, 0.0, -0.5, 0.5, 0.0, -0.5, -1.5, -2.0, 1.5],
    ),
    AutoEqEntry(
      model: 'Sennheiser HD 600',
      source: 'oratory1990',
      path: 'results/oratory1990/over-ear/Sennheiser HD 600',
      bands: <double>[5.0, 3.5, 1.5, -0.5, -0.5, -0.5, 0.0, 1.5, 1.0, 1.5],
    ),
  ];
}

/// User-saved Studio FX Rack preset snapshot.
class CustomFxPreset {
  const CustomFxPreset({
    this.beforeTuning,
    this.previousDeviceRule,
    required this.id,
    required this.name,
    required this.speed,
    required this.pitch,
    required this.tapeVarispeed,
    required this.reverbSpace,
    required this.reverbWet,
    required this.reverbDecay,
    required this.delayMix,
    required this.bassGainDb,
    required this.trebleGainDb,
    required this.spatial8d,
    required this.eqBands,
    required this.filterType,
    required this.filterCutoffNorm,
    this.tapeWobble = 0.0,
    this.vinylCrackle = 0.0,
    this.reverbPreDelayMs = 20.0,
    this.reverbHfDampingHz = 8000.0,
    this.delayPingPong = true,
    this.delayTimeMs = 320.0,
    this.delayFeedback = 0.42,
    this.delayToneHz = 4500.0,
    this.stutterShape = StutterShape.square,
    this.stutterDepth = 0.0,
    this.stutterRateHz = 8.0,
    this.autoPanDepth = 0.0,
    this.autoPanRateHz = 1.5,
    this.overdrive = 0.0,
    this.bitcrusher = 0.0,
    this.chorusMix = 0.0,
    this.chorusRateHz = 1.2,
    this.bassFreqHz = 90.0,
    this.trebleFreqHz = 10000.0,
    this.compPreset = CompressorPreset.master,
    this.compMix = 0.0,
    this.compThresholdDb = -18.0,
    this.compRatio = 4.0,
    this.compMakeupDb = 0.0,
    this.compAttackMs = 10.0,
    this.compReleaseMs = 180.0,
    this.stereoPan = 0.0,
    this.stereoWidth = 1.0,
    this.orbit8dSpeedHz = 0.14,
    this.filterResonanceQ = 1.0,
    this.eqEnabled = true,
    this.toneEnabled = true,
    this.autoEqEnabled = true,
    this.autoEq,
    this.eqMode = EqMode.graphic,
    this.graphicBandCount = 10,
    this.graphicBands,
    this.parametricBands = const <ParametricEqBand>[],
    this.lab = const SoundLabOptions(),
    this.presetSource,
    this.preampDb = 0.0,
    this.autoPreamp = false,
    this.limiterEnabled = true,
    this.limiterThresholdDb = 0.0,
    this.bassQ = 0.8,
    this.trebleQ = 0.6,
    this.monoDownmix = false,
    this.swapChannels = false,
    this.monoMode = MonoMixMode.sum,
    this.monoBassHz = 0.0,
    this.stereoExpander = 0.0,
    this.centerFocusDb = 0.0,
    this.crossfeedLevel = 0.0,
    this.crossfeedPreset = 'default',
    this.autoIspHeadroom = false,
  });

  final DeviceEqAssignment? beforeTuning;
  final DeviceEqAssignment? previousDeviceRule;
  final String id;
  final String name;
  final double speed;
  final double pitch;
  final bool tapeVarispeed;
  final double tapeWobble;
  final double vinylCrackle;
  final ReverbSpaceType reverbSpace;
  final double reverbWet;
  final double reverbDecay;
  final double reverbPreDelayMs;
  final double reverbHfDampingHz;
  final bool delayPingPong;
  final double delayMix;
  final double delayTimeMs;
  final double delayFeedback;
  final double delayToneHz;
  final StutterShape stutterShape;
  final double stutterDepth;
  final double stutterRateHz;
  final double autoPanDepth;
  final double autoPanRateHz;
  final double bassGainDb;
  final double bassFreqHz;
  final double bassQ;
  final double trebleGainDb;
  final double trebleFreqHz;
  final double trebleQ;
  final bool spatial8d;
  final double stereoPan;
  final double orbit8dSpeedHz;
  final bool eqEnabled;
  final bool toneEnabled;
  final bool autoEqEnabled;
  final AutoEqEntry? autoEq;
  final List<double> eqBands;
  final EqMode eqMode;
  final int graphicBandCount;
  final List<double>? graphicBands;
  final List<ParametricEqBand> parametricBands;
  final SoundLabOptions lab;
  final String? presetSource;
  final double preampDb;
  final bool autoPreamp;
  final bool limiterEnabled;
  final double limiterThresholdDb;
  final bool monoDownmix;
  final bool swapChannels;
  final MonoMixMode monoMode;
  final double monoBassHz;
  final double stereoExpander;
  final double centerFocusDb;
  final double crossfeedLevel;
  final String crossfeedPreset;
  final bool autoIspHeadroom;
  final SweepFilterType filterType;
  final double filterCutoffNorm;
  final double overdrive;
  final double bitcrusher;
  final double chorusMix;
  final double chorusRateHz;
  final CompressorPreset compPreset;
  final double compMix;
  final double compThresholdDb;
  final double compRatio;
  final double compMakeupDb;
  final double compAttackMs;
  final double compReleaseMs;
  final double stereoWidth;
  final double filterResonanceQ;

  /// 10-point EQ gain preview curve for mini-spline cards in the Presets strip.
  List<double> get eqPreviewGains10 {
    if (eqMode != EqMode.parametric || parametricBands.isEmpty) {
      return eqBands;
    }
    const freqs = GraphicEqLayouts.freqs10;
    final out = List<double>.filled(freqs.length, 0.0);
    for (final band in parametricBands) {
      if (!band.isAudiblyActive) continue;
      final coeffs = EqResponseMath.computeBiquadCoeffs(
        type: band.type,
        centerFreqHz: band.freqHz,
        gainDb: band.gainDb,
        q: band.q,
      );
      for (var i = 0; i < freqs.length; i++) {
        out[i] +=
            coeffs.magnitudeDbAt(freqs[i], EqResponseMath.defaultSampleRate);
      }
    }
    return out;
  }

  Map<String, dynamic> toJson() => {
        if (beforeTuning != null) 'beforeTuning': beforeTuning!.toJson(),
        if (previousDeviceRule != null)
          'previousDeviceRule': previousDeviceRule!.toJson(),
        'id': id,
        'name': name,
        'speed': speed,
        'pitch': pitch,
        'tapeVarispeed': tapeVarispeed,
        'tapeWobble': tapeWobble,
        'vinylCrackle': vinylCrackle,
        'reverbSpace': reverbSpace.id,
        'reverbWet': reverbWet,
        'reverbDecay': reverbDecay,
        'reverbPreDelayMs': reverbPreDelayMs,
        'reverbHfDampingHz': reverbHfDampingHz,
        'delayPingPong': delayPingPong,
        'delayMix': delayMix,
        'delayTimeMs': delayTimeMs,
        'delayFeedback': delayFeedback,
        'delayToneHz': delayToneHz,
        'stutterShape': stutterShape.id,
        'stutterDepth': stutterDepth,
        'stutterRateHz': stutterRateHz,
        'autoPanDepth': autoPanDepth,
        'autoPanRateHz': autoPanRateHz,
        'bassGainDb': bassGainDb,
        'bassFreqHz': bassFreqHz,
        'bassQ': bassQ,
        'trebleGainDb': trebleGainDb,
        'trebleFreqHz': trebleFreqHz,
        'trebleQ': trebleQ,
        'spatial8d': spatial8d,
        'stereoPan': stereoPan,
        'orbit8dSpeedHz': orbit8dSpeedHz,
        'eqEnabled': eqEnabled,
        'toneEnabled': toneEnabled,
        'autoEqEnabled': autoEqEnabled,
        if (autoEq != null) 'autoEq': autoEq!.toJson(),
        'eqBands': eqBands,
        'eqMode': eqMode.id,
        'graphicBandCount': graphicBandCount,
        if (graphicBands != null) 'graphicBands': graphicBands,
        'parametricBands':
            parametricBands.map((b) => b.toJson()).toList(growable: false),
        'lab': lab.toJson(),
        if (presetSource != null) 'presetSource': presetSource,
        'preampDb': preampDb,
        'autoPreamp': autoPreamp,
        'limiterEnabled': limiterEnabled,
        'limiterThresholdDb': limiterThresholdDb,
        'monoDownmix': monoDownmix,
        'swapChannels': swapChannels,
        'monoMode': monoMode.id,
        'monoBassHz': monoBassHz,
        'stereoExpander': stereoExpander,
        'centerFocusDb': centerFocusDb,
        'crossfeedLevel': crossfeedLevel,
        'crossfeedPreset': crossfeedPreset,
        'autoIspHeadroom': autoIspHeadroom,
        'filterType': filterType.id,
        'filterCutoffNorm': filterCutoffNorm,
        'overdrive': overdrive,
        'bitcrusher': bitcrusher,
        'chorusMix': chorusMix,
        'chorusRateHz': chorusRateHz,
        'compPreset': compPreset.id,
        'compMix': compMix,
        'compThresholdDb': compThresholdDb,
        'compRatio': compRatio,
        'compMakeupDb': compMakeupDb,
        'compAttackMs': compAttackMs,
        'compReleaseMs': compReleaseMs,
        'stereoWidth': stereoWidth,
        'filterResonanceQ': filterResonanceQ,
      };

  factory CustomFxPreset.fromJson(Map<String, dynamic> json) {
    final rawBands = (json['eqBands'] as List?)
            ?.map((e) => (e as num).toDouble().clamp(-15.0, 15.0))
            .toList() ??
        List<double>.filled(10, 0.0);
    final paddedBands = List<double>.generate(
      10,
      (i) => i < rawBands.length ? rawBands[i] : 0.0,
    );
    final spaceId = (json['reverbSpace'] ?? 'hall').toString();
    final filterId = (json['filterType'] ?? 'off').toString();
    final stutterId = (json['stutterShape'] ?? 'square').toString();
    final compId = (json['compPreset'] ?? 'master').toString();
    return CustomFxPreset(
      beforeTuning: json['beforeTuning'] is Map<String, dynamic>
          ? DeviceEqAssignment.fromJson(json['beforeTuning'] as Map<String, dynamic>)
          : null,
      previousDeviceRule: json['previousDeviceRule'] is Map<String, dynamic>
          ? DeviceEqAssignment.fromJson(json['previousDeviceRule'] as Map<String, dynamic>)
          : null,
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Custom Preset').toString(),
      speed: ((json['speed'] as num?)?.toDouble() ?? 1.0).clamp(0.25, 2.5),
      pitch: ((json['pitch'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0),
      tapeVarispeed: json['tapeVarispeed'] == true,
      tapeWobble:
          ((json['tapeWobble'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      vinylCrackle:
          ((json['vinylCrackle'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      reverbSpace: ReverbSpaceType.values.firstWhere(
        (e) => e.id == spaceId,
        orElse: () => ReverbSpaceType.hall,
      ),
      reverbWet:
          ((json['reverbWet'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      reverbDecay:
          ((json['reverbDecay'] as num?)?.toDouble() ?? 2.8).clamp(0.3, 8.0),
      reverbPreDelayMs: ((json['reverbPreDelayMs'] as num?)?.toDouble() ?? 20.0)
          .clamp(0.0, 200.0),
      reverbHfDampingHz:
          ((json['reverbHfDampingHz'] as num?)?.toDouble() ?? 8000.0)
              .clamp(800.0, 16000.0),
      delayPingPong: json['delayPingPong'] != false,
      delayMix: ((json['delayMix'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      delayTimeMs: ((json['delayTimeMs'] as num?)?.toDouble() ?? 320.0)
          .clamp(20.0, 1000.0),
      delayFeedback:
          ((json['delayFeedback'] as num?)?.toDouble() ?? 0.42).clamp(0.0, 0.9),
      delayToneHz: ((json['delayToneHz'] as num?)?.toDouble() ?? 4500.0)
          .clamp(400.0, 14000.0),
      stutterShape: StutterShape.values.firstWhere(
        (e) => e.id == stutterId,
        orElse: () => StutterShape.square,
      ),
      stutterDepth:
          ((json['stutterDepth'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      stutterRateHz:
          ((json['stutterRateHz'] as num?)?.toDouble() ?? 8.0).clamp(0.5, 24.0),
      autoPanDepth:
          ((json['autoPanDepth'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      autoPanRateHz:
          ((json['autoPanRateHz'] as num?)?.toDouble() ?? 1.5).clamp(0.1, 10.0),
      bassGainDb:
          ((json['bassGainDb'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 15.0),
      bassFreqHz:
          ((json['bassFreqHz'] as num?)?.toDouble() ?? 90.0).clamp(20.0, 250.0),
      trebleGainDb: ((json['trebleGainDb'] as num?)?.toDouble() ?? 0.0)
          .clamp(0.0, 15.0),
      trebleFreqHz: ((json['trebleFreqHz'] as num?)?.toDouble() ?? 10000.0)
          .clamp(5000.0, 15000.0),
      spatial8d: json['spatial8d'] == true,
      stereoPan:
          ((json['stereoPan'] as num?)?.toDouble() ?? 0.0).clamp(-1.0, 1.0),
      orbit8dSpeedHz: ((json['orbit8dSpeedHz'] as num?)?.toDouble() ?? 0.14)
          .clamp(0.05, 1.50),
      eqBands: paddedBands,
      filterType: SweepFilterType.values.firstWhere(
        (e) => e.id == filterId,
        orElse: () => SweepFilterType.off,
      ),
      filterCutoffNorm: ((json['filterCutoffNorm'] as num?)?.toDouble() ?? 1.0)
          .clamp(0.0, 1.0),
      overdrive:
          ((json['overdrive'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      bitcrusher:
          ((json['bitcrusher'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      chorusMix:
          ((json['chorusMix'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      chorusRateHz:
          ((json['chorusRateHz'] as num?)?.toDouble() ?? 1.2).clamp(0.1, 8.0),
      compPreset: CompressorPreset.values.firstWhere(
        (e) => e.id == compId,
        orElse: () => CompressorPreset.master,
      ),
      compMix: ((json['compMix'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      compThresholdDb: ((json['compThresholdDb'] as num?)?.toDouble() ?? -18.0)
          .clamp(-45.0, 0.0),
      compRatio:
          ((json['compRatio'] as num?)?.toDouble() ?? 4.0).clamp(1.5, 20.0),
      compMakeupDb:
          ((json['compMakeupDb'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 15.0),
      compAttackMs: ((json['compAttackMs'] as num?)?.toDouble() ?? 10.0)
          .clamp(1.0, 100.0),
      compReleaseMs: ((json['compReleaseMs'] as num?)?.toDouble() ?? 180.0)
          .clamp(30.0, 600.0),
      stereoWidth:
          ((json['stereoWidth'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 2.0),
      filterResonanceQ: ((json['filterResonanceQ'] as num?)?.toDouble() ?? 1.0)
          .clamp(0.5, 18.0),
      eqEnabled: json['eqEnabled'] != false,
      toneEnabled: json['toneEnabled'] != false,
      autoEqEnabled: json['autoEqEnabled'] != false,
      autoEq: json['autoEq'] is Map<String, dynamic>
          ? AutoEqEntry.fromJson(json['autoEq'] as Map<String, dynamic>)
          : null,
      eqMode: EqMode.fromId(json['eqMode']?.toString()),
      graphicBandCount: GraphicEqLayouts.validCount(
        (json['graphicBandCount'] as num?)?.toInt() ?? 10,
      )
          ? (json['graphicBandCount'] as num?)?.toInt() ?? 10
          : 10,
      graphicBands: (json['graphicBands'] as List?)
          ?.map((e) => (e as num).toDouble().clamp(-15.0, 15.0))
          .toList(),
      parametricBands: (json['parametricBands'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .map(ParametricEqBand.fromJson)
              .toList() ??
          const <ParametricEqBand>[],
      lab: SoundLabOptions.fromJson(json['lab']),
      presetSource: json['presetSource'] as String?,
      preampDb:
          ((json['preampDb'] as num?)?.toDouble() ?? 0.0).clamp(-24.0, 24.0),
      autoPreamp: json['autoPreamp'] == true,
      limiterEnabled: json['limiterEnabled'] != false,
      limiterThresholdDb:
          ((json['limiterThresholdDb'] as num?)?.toDouble() ?? 0.0)
              .clamp(-24.0, 0.0),
      bassQ: ((json['bassQ'] as num?)?.toDouble() ?? 0.8).clamp(0.1, 2.0),
      trebleQ: ((json['trebleQ'] as num?)?.toDouble() ?? 0.6).clamp(0.1, 2.0),
      monoDownmix: json['monoDownmix'] == true,
      swapChannels: json['swapChannels'] == true,
      monoMode: MonoMixMode.fromId(json['monoMode'] as String?),
      monoBassHz:
          ((json['monoBassHz'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 300.0),
      stereoExpander:
          ((json['stereoExpander'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      centerFocusDb:
          ((json['centerFocusDb'] as num?)?.toDouble() ?? 0.0).clamp(-6.0, 6.0),
      crossfeedLevel:
          ((json['crossfeedLevel'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      crossfeedPreset: _sanitizeCrossfeedPreset(
        json['crossfeedPreset'] as String?,
      ),
      autoIspHeadroom: json['autoIspHeadroom'] == true,
    );
  }
}

String _sanitizeCrossfeedPreset(String? raw) {
  return switch (raw?.trim().toLowerCase()) {
    'cmoy' => 'cmoy',
    'jmeier' => 'jmeier',
    _ => 'default',
  };
}

class AudioFxState {
  AudioFxState({
    this.activeMacro = VibeMacro.original,
    this.masterBypass = false,
    this.soundLabFxEnabled = true,
    this.customMode = false,
    this.isSlotB = false,
    // Tempo & Tape
    this.speed = 1.0,
    this.tapeVarispeed = false,
    this.tapeWobble = 0.0,
    this.vinylCrackle = 0.0,
    // Pitch Shifter
    this.pitch = 1.0,
    // Convolution Reverb
    this.reverbSpace = ReverbSpaceType.hall,
    this.reverbWet = 0.0,
    this.reverbDecay = 2.8,
    this.reverbPreDelayMs = 20.0,
    this.reverbHfDampingHz = 8000.0,
    // Stereo Delay
    this.delayPingPong = true,
    this.delayMix = 0.0,
    this.delayTimeMs = 320.0,
    this.delayFeedback = 0.42,
    this.delayToneHz = 4500.0,
    // Stutter Gate & Auto-Pan
    this.stutterShape = StutterShape.square,
    this.stutterDepth = 0.0,
    this.stutterRateHz = 8.0,
    this.autoPanDepth = 0.0,
    this.autoPanRateHz = 1.5,
    // Saturation, Bitcrusher & Chorus
    this.overdrive = 0.0,
    this.bitcrusher = 0.0,
    this.chorusMix = 0.0,
    this.chorusRateHz = 1.2,
    // Tone Shaper (Skift EQ Stage 1 parallel LP Bass & HP Treble)
    this.toneEnabled = true,
    this.loudnessContour = false,
    this.boomBoxBassPlus = false,
    this.boomBoxBassPlusLevel = BoomBoxBassPlusLevel.high,
    this.boomBoxBassDb = 0.0,
    this.bassGainDb = 0.0,
    this.bassFreqHz = 90.0,
    this.bassQ = 0.8,
    this.trebleGainDb = 0.0,
    this.trebleFreqHz = 10000.0,
    this.trebleQ = 0.6,
    // Dynamics Compressor
    this.compPreset = CompressorPreset.master,
    this.compMix = 0.0,
    this.compThresholdDb = -18.0,
    this.compRatio = 4.0,
    this.compMakeupDb = 0.0,
    this.compAttackMs = 10.0,
    this.compReleaseMs = 180.0,
    // Spatial, StereoX Pro Expander, Smart Mono, BS2B Crossfeed & Audio Services
    this.spatialAudioService = SpatialAudioService.off,
    this.spatial8d = false,
    this.stereoPan = 0.0,
    this.stereoWidth = 1.0,
    this.orbit8dSpeedHz = 0.14,
    this.monoDownmix = false,
    this.swapChannels = false,
    this.monoMode = MonoMixMode.sum,
    this.monoBassHz = 0.0,
    this.stereoExpander = 0.0,
    this.centerFocusDb = 0.0,
    this.crossfeedLevel = 0.0,
    this.crossfeedPreset = 'default',
    this.autoIspHeadroom = false,
    // Graphic (5/10/15/31) + Parametric (up to 64) EQ, Preamp & Limiter
    this.eqEnabled = true,
    this.autoEq,
    this.eqMode = EqMode.graphic,
    this.graphicBandCount = 10,
    this.eqPreset = EqPreset.flat,
    this.isEqCustom = false,
    this.activeSavedPresetId,
    List<double>? eqBands,
    List<double>? graphicBands,
    this.graphicSource,
    List<ParametricEqBand>? parametricBands,
    this.lab = const SoundLabOptions(),
    this.presetSource,
    this.preampDb = 0.0,
    this.autoPreamp = false,
    this.limiterEnabled = true,
    this.limiterThresholdDb = 0.0,
    this.filterType = SweepFilterType.off,
    this.filterCutoffNorm = 1.0,
    this.filterResonanceQ = 1.0,
    this.lowpassFilter = false,
    // Stream Quality, AutoEQ, Saved Presets & Per-Device Auto-Assign
    this.quality = StreamQuality.auto,
    this.selectedAutoEq,
    this.autoEqEnabled = true,
    this.savedPresets = const [],
    this.deviceAssignments = const <String, DeviceEqAssignment>{},
  })  : eqBands = List<double>.unmodifiable(
          eqBands ??
              const <double>[
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
                0.0,
              ],
        ),
        graphicBands = List<double>.unmodifiable(
          graphicBands ??
              (graphicBandCount == 10
                  ? (eqBands ??
                      const <double>[
                        0.0,
                        0.0,
                        0.0,
                        0.0,
                        0.0,
                        0.0,
                        0.0,
                        0.0,
                        0.0,
                        0.0,
                      ])
                  : GraphicEqLayouts.resampleCurve(
                      sourceFreqs: GraphicEqLayouts.freqs10,
                      sourceGains: eqBands ??
                          const <double>[
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                          ],
                      targetFreqs:
                          GraphicEqLayouts.freqsForCount(graphicBandCount),
                    )),
        ),
        parametricBands = List<ParametricEqBand>.unmodifiable(
          parametricBands ?? ParametricEqBand.defaultBands,
        );

  String get effectStatusLabel {
    if (masterBypass) return 'Bypassed';
    if (customMode) return 'Custom';
    return activeMacro.label;
  }

  final VibeMacro activeMacro;
  final bool masterBypass;
  final bool soundLabFxEnabled;
  final bool customMode;
  final bool isSlotB;

  // Tempo & Tape
  final double speed;
  final bool tapeVarispeed;
  final double tapeWobble;
  final double vinylCrackle;

  // Pitch Shifter
  final double pitch;

  // Convolution Reverb
  final ReverbSpaceType reverbSpace;
  final double reverbWet;
  final double reverbDecay;
  final double reverbPreDelayMs;
  final double reverbHfDampingHz;

  // Stereo Delay
  final bool delayPingPong;
  final double delayMix;
  final double delayTimeMs;
  final double delayFeedback;
  final double delayToneHz;

  // Stutter Gate & Auto-Pan
  final StutterShape stutterShape;
  final double stutterDepth;
  final double stutterRateHz;
  final double autoPanDepth;
  final double autoPanRateHz;

  // Saturation, Bitcrusher & Chorus
  final double overdrive;
  final double bitcrusher;
  final double chorusMix;
  final double chorusRateHz;

  // Tone Shaper
  final bool toneEnabled;
  final bool loudnessContour;
  final bool boomBoxBassPlus;
  final BoomBoxBassPlusLevel boomBoxBassPlusLevel;
  final double boomBoxBassDb;
  final double bassGainDb;
  final double bassFreqHz;
  final double bassQ;
  final double trebleGainDb;
  final double trebleFreqHz;
  final double trebleQ;

  // Dynamics Compressor
  final CompressorPreset compPreset;
  final double compMix;
  final double compThresholdDb;
  final double compRatio;
  final double compMakeupDb;
  final double compAttackMs;
  final double compReleaseMs;

  // Spatial, StereoX Pro Expander, Smart Mono, BS2B Crossfeed & Audio Services
  /// Active pre-EQ Spatial Audio engine (Dolby Atmos, Dolby Resonance, Dirac
  /// Live, DTS:X, Meridian, THX, Sony 360RA, Apple Spatial HRTF, Auro-3D,
  /// IMAX Enhanced, Waves Nx, BBE Sonic Maximizer, or Off).
  final SpatialAudioService spatialAudioService;
  final bool spatial8d;
  final double stereoPan;
  final double stereoWidth;
  final double orbit8dSpeedHz;
  final bool monoDownmix;
  final bool swapChannels;
  final MonoMixMode monoMode;

  /// Bass-safe mono crossover frequency (`0` = off, `60..300 Hz` locks sub-bass
  /// dead center while expanding upper harmonics).
  final double monoBassHz;

  /// Psychoacoustic StereoX Pro soundstage expansion (`0.0..1.0`).
  final double stereoExpander;

  /// Mid-channel vocal/center focus trim (`-6.0..+6.0 dB`).
  final double centerFocusDb;

  /// BS2B audiophile headphone crossfeed (`0.0..1.0`, reduces hard-panned ear fatigue).
  final double crossfeedLevel;

  /// BS2B crossfeed topology preset (`default` Bauer, `cmoy` Chu Moy, `jmeier` Jan Meier).
  final String crossfeedPreset;

  /// Transparent -3.0 dB intersample-peak (ISP) safe headroom before output stage.
  final bool autoIspHeadroom;

  // Graphic / Parametric EQ, Preamp, Limiter & Sweep Filter
  final bool eqEnabled;
  final EqMode eqMode;
  final int graphicBandCount;
  final EqPreset eqPreset;

  /// True whenever the user has modified EQ bands/preamp away from any built-in
  /// or saved preset. Drives the on-demand "Custom" tab in the Presets strip.
  final bool isEqCustom;

  /// ID of the currently active [CustomFxPreset] in [savedPresets], or null when
  /// using a built-in [EqPreset] or unsaved [isEqCustom] edits.
  final String? activeSavedPresetId;
  final AutoEqEntry? autoEq;
  final List<double> eqBands;
  final List<double> graphicBands;

  /// Preserve the last edited curve while displaying alternate band layouts.
  final ({List<double> centers, List<double> gains})? graphicSource;
  final List<ParametricEqBand> parametricBands;
  final SoundLabOptions lab;
  final String? presetSource;
  final double preampDb;
  final bool autoPreamp;
  final bool limiterEnabled;
  final double limiterThresholdDb;
  final SweepFilterType filterType;
  final double filterCutoffNorm;
  final double filterResonanceQ;
  final bool lowpassFilter;

  // Quality, AutoEQ, Saved Presets & Per-Device Auto-Assign
  final StreamQuality quality;
  final AutoEqEntry? selectedAutoEq;
  final bool autoEqEnabled;
  AutoEqEntry? get activeAutoEq => autoEqEnabled ? selectedAutoEq : null;
  final List<CustomFxPreset> savedPresets;
  final Map<String, DeviceEqAssignment> deviceAssignments;

  /// Active graphic band gains for the selected [graphicBandCount] (5/10/15/31).
  List<double> get graphicCenters =>
      lab.centers(GraphicEqLayouts.freqsForCount(graphicBandCount));

  List<double> get activeGraphicGains =>
      graphicBandCount == 10 ? eqBands : graphicBands;

  /// Currently selected saved preset from [savedPresets], if any and unmodified.
  CustomFxPreset? get activeSavedPreset {
    if (isEqCustom || activeSavedPresetId == null) return null;
    for (final p in savedPresets) {
      if (p.id == activeSavedPresetId) return p;
    }
    return null;
  }

  /// Display label for the currently active EQ preset ("Custom", saved preset
  /// name, or built-in preset label).
  String get activeEqPresetLabel {
    if (boomBoxBassPlus) return 'Bass+ (BoomBox)';
    if (isEqCustom) return 'Custom';
    final saved = activeSavedPreset;
    if (saved != null) return saved.name;
    if (eqMode == EqMode.parametric) return 'Flat';
    return eqPreset.label;
  }

  /// 10-point EQ gain preview curve for the on-demand "Custom" preset card.
  List<double> get eqPreviewGains10 {
    if (eqMode != EqMode.parametric) return eqBands;
    const freqs = GraphicEqLayouts.freqs10;
    final out = List<double>.filled(freqs.length, 0.0);
    for (final band in parametricBands) {
      if (!band.isAudiblyActive) continue;
      final coeffs = EqResponseMath.computeBiquadCoeffs(
        type: band.type,
        centerFreqHz: band.freqHz,
        gainDb: band.gainDb,
        q: band.q,
      );
      for (var i = 0; i < freqs.length; i++) {
        out[i] +=
            coeffs.magnitudeDbAt(freqs[i], EqResponseMath.defaultSampleRate);
      }
    }
    return out;
  }

  /// True when any enabled Parametric EQ band targets Left or Right independently.
  bool get hasChannelSplitEq =>
      (activeAutoEq?.filters
              .any((f) => f.enabled && f.channel != EqChannel.stereo) ??
          false) ||
      eqEnabled &&
          eqMode == EqMode.parametric &&
          parametricBands.any(
            (b) => b.isAudiblyActive && b.channel != EqChannel.stereo,
          );

  /// Real-time effective preamp gain (dB) sent to the native DSP engine:
  /// uses exact biquad response peak compensation when [autoPreamp] is enabled,
  /// otherwise the user's manual [preampDb] (`-24..+24 dB`).
  double get effectivePreampDb {
    if (!autoPreamp) return preampDb.clamp(-24.0, 24.0);
    return EqResponseMath.computeAutoPreampDb(this);
  }

  /// Real-time pitch offset expressed in musical semitones (`-12.0` to `+12.0 st`).
  double get pitchSemitones {
    if (pitch <= 0) return 0.0;
    return (12.0 * (math.log(pitch) / math.ln2)).clamp(-12.0, 12.0);
  }

  /// Logarithmic sweep filter cutoff frequency (`20 Hz` – `20,000 Hz`).
  double get filterCutoffHz =>
      20.0 * math.pow(1000.0, filterCutoffNorm.clamp(0.0, 1.0)).toDouble();

  /// Formatted sweep filter cutoff label (`420 Hz` or `8.4 kHz`).
  String get formattedFilterCutoff {
    final hz = filterCutoffHz;
    if (hz >= 1000) {
      return '${(hz / 1000).toStringAsFixed(1)} kHz';
    }
    return '${hz.round()} Hz';
  }

  /// Estimated gain reduction (dB) for the Dynamics Compressor GR LED meter.
  double get estimatedGainReductionDb {
    if (masterBypass || !soundLabFxEnabled || compMix <= 0.01) return 0.0;
    final overThreshold = (-compThresholdDb - 6.0).clamp(0.0, 39.0);
    final ratioFactor = (1.0 - (1.0 / compRatio.clamp(1.0, 20.0)));
    return (overThreshold * ratioFactor * compMix * 0.45).clamp(0.0, 18.0);
  }

  // Per-module active LED indicators (matching `studio.php` module status LEDs)
  bool get isTempoActive =>
      !masterBypass &&
      soundLabFxEnabled &&
      ((speed - 1.0).abs() > 0.005 ||
          tapeVarispeed ||
          tapeWobble > 0.01 ||
          vinylCrackle > 0.01);

  bool get isPitchActive =>
      !masterBypass && soundLabFxEnabled && pitchSemitones.abs() > 0.08;

  bool get isReverbActive =>
      !masterBypass && soundLabFxEnabled && reverbWet > 0.01;

  bool get isDelayActive =>
      !masterBypass && soundLabFxEnabled && delayMix > 0.01;

  bool get isStutterActive =>
      !masterBypass &&
      soundLabFxEnabled &&
      (stutterDepth > 0.01 || autoPanDepth > 0.01);

  bool get isDriveActive =>
      !masterBypass &&
      soundLabFxEnabled &&
      (overdrive > 0.01 || bitcrusher > 0.01 || chorusMix > 0.01);

  bool get isToneActive =>
      !masterBypass &&
      (boomBoxBassPlus ||
          loudnessContour ||
          boomBoxBassDb > 0.01 ||
          (toneEnabled &&
              (bassGainDb.abs() > 0.1 || trebleGainDb.abs() > 0.1)));

  bool get isCompActive =>
      !masterBypass && soundLabFxEnabled && compMix > 0.01;

  bool get isAudioServiceActive =>
      !masterBypass &&
      soundLabFxEnabled &&
      spatialAudioService != SpatialAudioService.off;

  bool get isSpatialActive =>
      !masterBypass &&
      soundLabFxEnabled &&
      (spatialAudioService != SpatialAudioService.off ||
          spatial8d ||
          stereoPan.abs() > 0.02 ||
          (stereoWidth - 1.0).abs() > 0.02 ||
          monoDownmix ||
          swapChannels ||
          monoBassHz >= 50.0 ||
          stereoExpander > 0.01 ||
          centerFocusDb.abs() > 0.05 ||
          crossfeedLevel > 0.01);

  bool get isEqActive {
    if (masterBypass) return false;
    if (boomBoxBassPlus) return true;
    final hasGraphic = eqEnabled &&
        eqMode == EqMode.graphic &&
        activeGraphicGains.any((b) => b.abs() > 0.1);
    final hasParametric = eqEnabled &&
        eqMode == EqMode.parametric &&
        parametricBands.any((b) => b.isAudiblyActive);
    final hasPreamp = !autoPreamp && preampDb.abs() > 0.1;
    return hasGraphic ||
        hasParametric ||
        hasPreamp ||
        autoIspHeadroom ||
        filterType != SweepFilterType.off;
  }

  bool get isAutoEqActive => !masterBypass && activeAutoEq != null;

  int get activeModuleCount {
    var count = 0;
    if (isTempoActive) count++;
    if (isPitchActive) count++;
    if (isReverbActive) count++;
    if (isDelayActive) count++;
    if (isStutterActive) count++;
    if (isDriveActive) count++;
    if (isToneActive) count++;
    if (isCompActive) count++;
    if (isSpatialActive) count++;
    if (isEqActive) count++;
    if (isAutoEqActive) count++;
    return count;
  }

  AudioFxState copyWith({
    VibeMacro? activeMacro,
    bool? masterBypass,
    bool? soundLabFxEnabled,
    bool? customMode,
    bool? isSlotB,
    double? speed,
    bool? tapeVarispeed,
    double? tapeWobble,
    double? vinylCrackle,
    double? pitch,
    ReverbSpaceType? reverbSpace,
    double? reverbWet,
    double? reverbDecay,
    double? reverbPreDelayMs,
    double? reverbHfDampingHz,
    bool? delayPingPong,
    double? delayMix,
    double? delayTimeMs,
    double? delayFeedback,
    double? delayToneHz,
    StutterShape? stutterShape,
    double? stutterDepth,
    double? stutterRateHz,
    double? autoPanDepth,
    double? autoPanRateHz,
    double? overdrive,
    double? bitcrusher,
    double? chorusMix,
    double? chorusRateHz,
    bool? toneEnabled,
    bool? loudnessContour,
    bool? boomBoxBassPlus,
    BoomBoxBassPlusLevel? boomBoxBassPlusLevel,
    double? boomBoxBassDb,
    double? bassGainDb,
    double? bassFreqHz,
    double? bassQ,
    double? trebleGainDb,
    double? trebleFreqHz,
    double? trebleQ,
    CompressorPreset? compPreset,
    double? compMix,
    double? compThresholdDb,
    double? compRatio,
    double? compMakeupDb,
    double? compAttackMs,
    double? compReleaseMs,
    SpatialAudioService? spatialAudioService,
    bool? spatial8d,
    double? stereoPan,
    double? stereoWidth,
    double? orbit8dSpeedHz,
    bool? monoDownmix,
    bool? swapChannels,
    MonoMixMode? monoMode,
    double? monoBassHz,
    double? stereoExpander,
    double? centerFocusDb,
    double? crossfeedLevel,
    String? crossfeedPreset,
    bool? autoIspHeadroom,
    bool? eqEnabled,
    EqMode? eqMode,
    int? graphicBandCount,
    EqPreset? eqPreset,
    bool? isEqCustom,
    String? activeSavedPresetId,
    bool clearActiveSavedPreset = false,
    List<double>? eqBands,
    List<double>? graphicBands,
    ({List<double> centers, List<double> gains})? graphicSource,
    List<ParametricEqBand>? parametricBands,
    SoundLabOptions? lab,
    String? presetSource,
    bool clearPresetSource = false,
    double? preampDb,
    bool? autoPreamp,
    bool? limiterEnabled,
    double? limiterThresholdDb,
    SweepFilterType? filterType,
    double? filterCutoffNorm,
    double? filterResonanceQ,
    bool? lowpassFilter,
    StreamQuality? quality,
    AutoEqEntry? selectedAutoEq,
    bool clearAutoEq = false,
    bool? autoEqEnabled,
    List<CustomFxPreset>? savedPresets,
    Map<String, DeviceEqAssignment>? deviceAssignments,
  }) {
    final nextGraphicCount = graphicBandCount ?? this.graphicBandCount;
    final nextEqBands = eqBands ?? this.eqBands;
    final nextGraphicBands = graphicBands ??
        (nextGraphicCount == this.graphicBandCount
            ? (nextGraphicCount == 10 ? nextEqBands : this.graphicBands)
            : GraphicEqLayouts.resampleCurve(
                sourceFreqs:
                    GraphicEqLayouts.freqsForCount(this.graphicBandCount),
                sourceGains: activeGraphicGains,
                targetFreqs: GraphicEqLayouts.freqsForCount(nextGraphicCount),
              ));
    return AudioFxState(
      activeMacro: activeMacro ?? this.activeMacro,
      masterBypass: masterBypass ?? this.masterBypass,
      soundLabFxEnabled: soundLabFxEnabled ?? this.soundLabFxEnabled,
      customMode: customMode ?? this.customMode,
      isSlotB: isSlotB ?? this.isSlotB,
      speed: speed ?? this.speed,
      tapeVarispeed: tapeVarispeed ?? this.tapeVarispeed,
      tapeWobble: tapeWobble ?? this.tapeWobble,
      vinylCrackle: vinylCrackle ?? this.vinylCrackle,
      pitch: pitch ?? this.pitch,
      reverbSpace: reverbSpace ?? this.reverbSpace,
      reverbWet: reverbWet ?? this.reverbWet,
      reverbDecay: reverbDecay ?? this.reverbDecay,
      reverbPreDelayMs: reverbPreDelayMs ?? this.reverbPreDelayMs,
      reverbHfDampingHz: reverbHfDampingHz ?? this.reverbHfDampingHz,
      delayPingPong: delayPingPong ?? this.delayPingPong,
      delayMix: delayMix ?? this.delayMix,
      delayTimeMs: delayTimeMs ?? this.delayTimeMs,
      delayFeedback: delayFeedback ?? this.delayFeedback,
      delayToneHz: delayToneHz ?? this.delayToneHz,
      stutterShape: stutterShape ?? this.stutterShape,
      stutterDepth: stutterDepth ?? this.stutterDepth,
      stutterRateHz: stutterRateHz ?? this.stutterRateHz,
      autoPanDepth: autoPanDepth ?? this.autoPanDepth,
      autoPanRateHz: autoPanRateHz ?? this.autoPanRateHz,
      overdrive: overdrive ?? this.overdrive,
      bitcrusher: bitcrusher ?? this.bitcrusher,
      chorusMix: chorusMix ?? this.chorusMix,
      chorusRateHz: chorusRateHz ?? this.chorusRateHz,
      toneEnabled: toneEnabled ?? this.toneEnabled,
      loudnessContour: loudnessContour ?? this.loudnessContour,
      boomBoxBassPlus: boomBoxBassPlus ?? this.boomBoxBassPlus,
      boomBoxBassPlusLevel: boomBoxBassPlusLevel ?? this.boomBoxBassPlusLevel,
      boomBoxBassDb: boomBoxBassDb ?? this.boomBoxBassDb,
      bassGainDb: bassGainDb ?? this.bassGainDb,
      bassFreqHz: bassFreqHz ?? this.bassFreqHz,
      bassQ: bassQ ?? this.bassQ,
      trebleGainDb: trebleGainDb ?? this.trebleGainDb,
      trebleFreqHz: trebleFreqHz ?? this.trebleFreqHz,
      trebleQ: trebleQ ?? this.trebleQ,
      compPreset: compPreset ?? this.compPreset,
      compMix: compMix ?? this.compMix,
      compThresholdDb: compThresholdDb ?? this.compThresholdDb,
      compRatio: compRatio ?? this.compRatio,
      compMakeupDb: compMakeupDb ?? this.compMakeupDb,
      compAttackMs: compAttackMs ?? this.compAttackMs,
      compReleaseMs: compReleaseMs ?? this.compReleaseMs,
      spatialAudioService: spatialAudioService ?? this.spatialAudioService,
      spatial8d: spatial8d ?? this.spatial8d,
      stereoPan: stereoPan ?? this.stereoPan,
      stereoWidth: stereoWidth ?? this.stereoWidth,
      orbit8dSpeedHz: orbit8dSpeedHz ?? this.orbit8dSpeedHz,
      monoDownmix: monoDownmix ?? this.monoDownmix,
      swapChannels: swapChannels ?? this.swapChannels,
      monoMode: monoMode ?? this.monoMode,
      monoBassHz: monoBassHz ?? this.monoBassHz,
      stereoExpander: stereoExpander ?? this.stereoExpander,
      centerFocusDb: centerFocusDb ?? this.centerFocusDb,
      crossfeedLevel: crossfeedLevel ?? this.crossfeedLevel,
      crossfeedPreset: crossfeedPreset != null
          ? _sanitizeCrossfeedPreset(crossfeedPreset)
          : this.crossfeedPreset,
      autoIspHeadroom: autoIspHeadroom ?? this.autoIspHeadroom,
      eqEnabled: eqEnabled ?? this.eqEnabled,
      eqMode: eqMode ?? this.eqMode,
      graphicBandCount: nextGraphicCount,
      eqPreset: eqPreset ?? this.eqPreset,
      isEqCustom: isEqCustom ?? this.isEqCustom,
      activeSavedPresetId: clearActiveSavedPreset
          ? null
          : (activeSavedPresetId ?? this.activeSavedPresetId),
      eqBands: nextEqBands,
      graphicBands: nextGraphicBands,
      graphicSource: graphicSource ??
          (graphicBands == null && eqBands == null && graphicBandCount == null
              ? this.graphicSource
              : null),
      parametricBands: parametricBands ?? this.parametricBands,
      lab: lab ?? this.lab,
      presetSource:
          clearPresetSource ? null : presetSource ?? this.presetSource,
      preampDb: preampDb ?? this.preampDb,
      autoPreamp: autoPreamp ?? this.autoPreamp,
      limiterEnabled: limiterEnabled ?? this.limiterEnabled,
      limiterThresholdDb: limiterThresholdDb ?? this.limiterThresholdDb,
      filterType: filterType ?? this.filterType,
      filterCutoffNorm: filterCutoffNorm ?? this.filterCutoffNorm,
      filterResonanceQ: filterResonanceQ ?? this.filterResonanceQ,
      lowpassFilter: lowpassFilter ?? this.lowpassFilter,
      quality: quality ?? this.quality,
      autoEqEnabled: autoEqEnabled ?? this.autoEqEnabled,
      selectedAutoEq:
          clearAutoEq ? null : (selectedAutoEq ?? this.selectedAutoEq),
      savedPresets: savedPresets ?? this.savedPresets,
      deviceAssignments: deviceAssignments ?? this.deviceAssignments,
    );
  }
}
