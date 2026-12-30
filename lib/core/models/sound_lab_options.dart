import 'dart:math' as math;

/// Skift EQ equ5 DSP options stored with each library preset, assignment and draft.
class SoundLabOptions {
  const SoundLabOptions({
    this.dspBorderGain = true,
    this.dvcEnabled = true,
    this.noDvcHeadroomDb = -6.0,
    this.scaledLimiterThreshold = false,
    this.graphicCustom = false,
    this.graphicStartHz = 31.0,
    this.graphicEndHz = 16000.0,
    this.constantPower = false,
    this.ditherEnabled = true,
    this.roomSize = 1.0,
    this.reverbWidth = 1.0,
  });

  /// Skift EQ `dsp_border_gain` (`[ctx+0x154] & 1`): volume-dependent max gain
  /// taper (Bass 22.5 -> 15.0 dB above -8 dB; Treble/EQ 15.0 -> 12.5 dB above -3 dB).
  final bool dspBorderGain;

  /// Direct Volume Control: when enabled, `noDvcHeadroomDb` is bypassed.
  final bool dvcEnabled;

  /// No-DVC headroom reduction in dB (`[-24.0, 0.0]`), applied to Pre-EQ Gain and `vol_mb`.
  final double noDvcHeadroomDb;

  /// Scale Peak Limiter threshold by `1 / max(g_master, 0.001)`.
  final bool scaledLimiterThreshold;

  final bool graphicCustom;
  final double graphicStartHz;
  final double graphicEndHz;
  final bool constantPower;
  final bool ditherEnabled;
  final double roomSize;
  final double reverbWidth;

  /// Alias for Skift EQ "Smooth Equalizer/Tone Gains" (`dsp_border_gain`).
  bool get smoothGains => dspBorderGain;

  SoundLabOptions copyWith({
    bool? dspBorderGain,
    bool? smoothGains,
    bool? dvcEnabled,
    double? noDvcHeadroomDb,
    bool? scaledLimiterThreshold,
    bool? graphicCustom,
    double? graphicStartHz,
    double? graphicEndHz,
    bool? constantPower,
    bool? ditherEnabled,
    double? roomSize,
    double? reverbWidth,
  }) =>
      SoundLabOptions(
        dspBorderGain: dspBorderGain ?? smoothGains ?? this.dspBorderGain,
        dvcEnabled: dvcEnabled ?? this.dvcEnabled,
        noDvcHeadroomDb:
            (noDvcHeadroomDb ?? this.noDvcHeadroomDb).clamp(-24.0, 0.0),
        scaledLimiterThreshold:
            scaledLimiterThreshold ?? this.scaledLimiterThreshold,
        graphicCustom: graphicCustom ?? this.graphicCustom,
        graphicStartHz: graphicStartHz ?? this.graphicStartHz,
        graphicEndHz: graphicEndHz ?? this.graphicEndHz,
        constantPower: constantPower ?? this.constantPower,
        ditherEnabled: ditherEnabled ?? this.ditherEnabled,
        roomSize: roomSize ?? this.roomSize,
        reverbWidth: reverbWidth ?? this.reverbWidth,
      );

  Map<String, dynamic> toJson() => {
        'dspBorderGain': dspBorderGain,
        'smoothGains': dspBorderGain,
        'dvcEnabled': dvcEnabled,
        'noDvcHeadroomDb': noDvcHeadroomDb,
        'scaledLimiterThreshold': scaledLimiterThreshold,
        'graphicCustom': graphicCustom,
        'graphicStartHz': graphicStartHz,
        'graphicEndHz': graphicEndHz,
        'constantPower': constantPower,
        'ditherEnabled': ditherEnabled,
        'roomSize': roomSize,
        'reverbWidth': reverbWidth,
      };

  factory SoundLabOptions.fromJson(Object? raw) {
    if (raw is! Map) return const SoundLabOptions();
    final start = ((raw['graphicStartHz'] as num?)?.toDouble() ?? 31.0)
        .clamp(15.0, 23999.0);
    final rawBorder = raw['dspBorderGain'] ?? raw['smoothGains'];
    final rawDvc = raw['dvcEnabled'];
    return SoundLabOptions(
      dspBorderGain: rawBorder == null ? true : rawBorder == true,
      dvcEnabled: rawDvc == null ? true : rawDvc == true,
      noDvcHeadroomDb:
          ((raw['noDvcHeadroomDb'] as num?)?.toDouble() ?? -6.0).clamp(-24.0, 0.0),
      scaledLimiterThreshold: raw['scaledLimiterThreshold'] == true,
      graphicCustom: raw['graphicCustom'] == true,
      graphicStartHz: start,
      graphicEndHz: ((raw['graphicEndHz'] as num?)?.toDouble() ?? 16000.0)
          .clamp(start + 1, 24000.0),
      constantPower: raw['constantPower'] == true,
      ditherEnabled: raw['ditherEnabled'] != false,
      roomSize: ((raw['roomSize'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 1.75),
      reverbWidth:
          ((raw['reverbWidth'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 2.0),
    );
  }

  List<double> centers(List<double> standard) {
    if (!graphicCustom || standard.length < 2) return standard;
    return List.generate(
      standard.length,
      (i) =>
          graphicStartHz *
          math.pow(graphicEndHz / graphicStartHz, i / (standard.length - 1)),
      growable: false,
    );
  }
}
