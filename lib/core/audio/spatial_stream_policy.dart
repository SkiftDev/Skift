/// Skift's spatial bitstream routing policy for external audio providers
/// and device decoder capability checks.
///
/// Kept independent from stereo DSP widening (`SkiftSoundLabDsp`): this module
/// governs whether genuine encoded immersive bitstreams (Dolby Atmos / E-AC-3
/// JOC, E-AC-3, Dolby AC-4, Sony 360RA) are requested from addons, accepted
/// during candidate ranking, and gated against Android decoder capabilities.
library;

/// User preference for requesting encoded spatial audio bitstreams from
/// compatible audio providers.
enum SpatialStreamMode {
  /// Explicitly decline immersive mixes and ask compatible addons for stereo.
  off(
    storageValue: 'off',
    shortLabel: 'OFF',
    displayName: 'Stereo Only',
    description:
        'Requests stereo mixes and explicitly opts out when an addon defaults to Atmos.',
  ),

  /// Request immersive bitstreams only when the device reports a compatible
  /// codec decoder or bitstream output capability.
  auto(
    storageValue: 'auto',
    shortLabel: 'AUTO',
    displayName: 'Auto (Device)',
    description:
        'Requests Dolby Atmos when this device reports an E-AC-3 / JOC or AC-4 decoder.',
  ),

  /// Always request immersive bitstreams, bypassing local decoder detection
  /// and Bit-Perfect USB gating (useful for HDMI / passthrough targets).
  force(
    storageValue: 'force',
    shortLabel: 'FORCE',
    displayName: 'Always Request',
    description:
        'Requests Dolby Atmos regardless of local decoder checks or USB DAC mode.',
  );

  const SpatialStreamMode({
    required this.storageValue,
    required this.shortLabel,
    required this.displayName,
    required this.description,
  });

  final String storageValue;
  final String shortLabel;
  final String displayName;
  final String description;

  /// True for modes that may request spatial streams from providers.
  bool get allowsSpatial => this != SpatialStreamMode.off;

  /// True when local decoder detection and Bit-Perfect gating are bypassed.
  bool get bypassesCapabilityGate => this == SpatialStreamMode.force;

  static SpatialStreamMode fromStorage(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final mode in SpatialStreamMode.values) {
      if (mode.storageValue == normalized || mode.name == normalized) {
        return mode;
      }
    }
    return SpatialStreamMode.auto;
  }
}

/// Snapshot of device-side encoded spatial decoder / bitstream capabilities.
class SpatialCodecSupport {
  const SpatialCodecSupport({
    this.eac3JocDecoder = false,
    this.eac3Decoder = false,
    this.ac4Decoder = false,
    this.eac3JocBitstream = false,
    this.ac4Bitstream = false,
    this.decoderNames = const [],
    this.probed = false,
  });

  /// Platform codec decoder for `audio/eac3-joc`.
  final bool eac3JocDecoder;

  /// Platform codec decoder for `audio/eac3` (plays JOC core with height drop).
  final bool eac3Decoder;

  /// Platform codec decoder for `audio/ac4`.
  final bool ac4Decoder;

  /// Hardware audio sink / HDMI bitstream support for E-AC-3 JOC.
  final bool eac3JocBitstream;

  /// Hardware audio sink / HDMI bitstream support for AC-4.
  final bool ac4Bitstream;

  /// Enumerated decoder names returned by Android `MediaCodecList`.
  final List<String> decoderNames;

  /// True once native capability probing has returned at least once.
  final bool probed;

  bool get canPlayDolbyAtmos =>
      eac3JocDecoder || eac3Decoder || eac3JocBitstream;

  bool get canPlayAc4 => ac4Decoder || ac4Bitstream;

  bool get hasAnySpatialPlayback => canPlayDolbyAtmos || canPlayAc4;

  String get summaryLabel {
    if (!probed) return 'Checking device decoders…';
    if (eac3JocDecoder || eac3JocBitstream) {
      return ac4Decoder || ac4Bitstream
          ? 'E-AC-3 JOC & AC-4 ready'
          : 'E-AC-3 JOC ready';
    }
    if (eac3Decoder) return 'E-AC-3 decoder ready (core fallback)';
    if (canPlayAc4) return 'AC-4 decoder ready';
    return 'No device Atmos decoder detected';
  }
}

/// Pure classifier that recognizes immersive / spatial audio tracks and
/// streams from addon metadata, codecs, MIME types, and `audioModes`.
final class SpatialFormatClassifier {
  const SpatialFormatClassifier._();

  static final RegExp _atmosRx = RegExp(
    r'\b(dolby[\s_-]*atmos|atmos|eac3[\s_-]?joc|ec[\s_-]?3[\s_-]?joc|joc)\b',
    caseSensitive: false,
  );
  static final RegExp _eac3Rx = RegExp(
    r'\b(e[\s_-]?ac[\s_-]?3|ec[\s_-]?3|ddp|dd\+|dolby[\s_-]*digital[\s_-]*plus)\b',
    caseSensitive: false,
  );
  static final RegExp _ac4Rx = RegExp(
    r'\b(ac[\s_-]?4|ac4|dolby[\s_-]*ac[\s_-]?4)\b',
    caseSensitive: false,
  );
  static final RegExp _sony360Rx = RegExp(
    r'\b(sony[\s_-]*360\w*|360[\s_-]*ra|360[\s_-]*reality)\b',
    caseSensitive: false,
  );
  static final RegExp _dolbyModeRx = RegExp(
    r'dolby|atmos|eac3|ec-?3|ac-?4|360ra|spatial',
    caseSensitive: false,
  );

  /// Classifies metadata into a compact spatial format tag (`'ATMOS'`,
  /// `'AC-4'`, `'EC-3'`, `'360RA'`), or `''` when the stream is standard stereo.
  static String classify({
    bool? explicitAtmos,
    List<String> audioModes = const [],
    String codec = '',
    String mimeType = '',
    String container = '',
    String format = '',
    String quality = '',
  }) {
    if (explicitAtmos == true) return 'ATMOS';

    final modesBlob = audioModes.join(' ');
    final specBlob = '$codec $mimeType $container $format $quality';
    final combined = '$modesBlob $specBlob';

    if (_atmosRx.hasMatch(combined)) return 'ATMOS';
    if (_ac4Rx.hasMatch(combined)) return 'AC-4';
    if (_eac3Rx.hasMatch(combined)) return 'EC-3';
    if (_sony360Rx.hasMatch(combined)) return '360RA';
    if (modesBlob.isNotEmpty && _dolbyModeRx.hasMatch(modesBlob)) {
      return 'ATMOS';
    }
    return '';
  }

  /// Returns `true` when the metadata identifies an immersive/spatial format.
  static bool isSpatial({
    bool? explicitAtmos,
    List<String> audioModes = const [],
    String codec = '',
    String mimeType = '',
    String container = '',
    String format = '',
    String quality = '',
  }) {
    return classify(
      explicitAtmos: explicitAtmos,
      audioModes: audioModes,
      codec: codec,
      mimeType: mimeType,
      container: container,
      format: format,
      quality: quality,
    ).isNotEmpty;
  }

  /// Infers an appropriate MIME type for a classified spatial format.
  static String defaultMimeFor(String spatialFormat) {
    return switch (spatialFormat.toUpperCase()) {
      'ATMOS' => 'audio/eac3-joc',
      'EC-3' => 'audio/eac3',
      'AC-4' => 'audio/ac4',
      _ => 'audio/eac3-joc',
    };
  }
}

/// Pure decision helper combining [SpatialStreamMode], [SpatialCodecSupport],
/// and direct USB Bit-Perfect state.
final class SpatialStreamPolicy {
  const SpatialStreamPolicy._();

  /// Returns whether providers should be asked for spatial/Atmos streams.
  static bool shouldRequestSpatial({
    required SpatialStreamMode mode,
    required SpatialCodecSupport support,
    bool directUsbActive = false,
  }) {
    if (!mode.allowsSpatial) return false;
    if (mode.bypassesCapabilityGate) return true;
    // In `auto` mode, keep direct USB DAC bit-perfect PCM untouched when active.
    if (directUsbActive) return false;
    return support.hasAnySpatialPlayback;
  }

  /// Explains why spatial requests are currently suppressed (for diagnostics).
  static String refusalReason({
    required SpatialStreamMode mode,
    required SpatialCodecSupport support,
    bool directUsbActive = false,
  }) {
    if (mode == SpatialStreamMode.off) {
      return 'Spatial streams disabled in settings';
    }
    if (mode.bypassesCapabilityGate) {
      return '';
    }
    if (directUsbActive) {
      return 'Paused while Bit-Perfect USB DAC output is active (switch to Force to override)';
    }
    if (!support.probed) {
      return 'Waiting for Android codec capability check';
    }
    if (!support.hasAnySpatialPlayback) {
      return 'No E-AC-3 / AC-4 decoder reported by this device';
    }
    return '';
  }

  /// Guards against an addon returning an Atmos stream after the app requested
  /// stereo (either global `off` or an explicit stereo row pick).
  static bool shouldRejectUnexpectedSpatial({
    required bool stereoOnly,
    required SpatialStreamMode mode,
    required bool responseIsSpatial,
  }) {
    if (!responseIsSpatial) return false;
    return stereoOnly || mode == SpatialStreamMode.off;
  }

  /// Checks whether a candidate stream's specific spatial format is playable
  /// under the active mode and device capabilities.
  static bool canAcceptSpatialFormat({
    required String spatialFormat,
    required SpatialStreamMode mode,
    required SpatialCodecSupport support,
  }) {
    if (spatialFormat.isEmpty) return true;
    if (!mode.allowsSpatial) return false;
    if (mode.bypassesCapabilityGate) return true;
    return switch (spatialFormat.toUpperCase()) {
      'AC-4' => support.canPlayAc4,
      'ATMOS' || 'EC-3' => support.canPlayDolbyAtmos,
      _ => support.hasAnySpatialPlayback,
    };
  }
}

/// Minimal descriptor of an addon-declared setting used by
/// [AddonSpatialNegotiator] without coupling policy to HTTP DTO classes.
class SpatialSettingDescriptor {
  const SpatialSettingDescriptor({
    required this.key,
    this.defaultValue,
    this.optionValues = const [],
  });

  final String key;
  final String? defaultValue;
  final List<String> optionValues;
}

/// Negotiates query parameters for external HTTP audio addons that support
/// Dolby Atmos / spatial streams.
///
/// Correctly handles both addon conventions:
/// - addons whose manifest defaults to off (explicitly requests `auto` / first
///   enabled option when spatial is allowed);
/// - addons whose manifest defaults to on (explicitly sends the manifest's off
///   value when stereo is requested).
final class AddonSpatialNegotiator {
  const AddonSpatialNegotiator._();

  static const List<String> _candidateKeys = [
    'atmos',
    'spatial',
    'immersive',
  ];

  static final RegExp _offValueRx = RegExp(
    r'^(0|false|off|no|none|never|stereo|disabled)$',
    caseSensitive: false,
  );

  static bool isOffValue(String? raw) {
    if (raw == null) return false;
    return _offValueRx.hasMatch(raw.trim());
  }

  /// Mutates [params] in place so the spatial query key matches the effective
  /// stereo vs. immersive request.
  static void applyToQueryParams({
    required Map<String, String> params,
    required List<SpatialSettingDescriptor> declaredSettings,
    required bool requestSpatial,
    required bool stereoOnly,
  }) {
    final allowSpatial = requestSpatial && !stereoOnly;
    final declared = declaredSettings.where(
      (s) => _candidateKeys.contains(s.key.trim().toLowerCase()),
    );

    if (declared.isEmpty) {
      if (allowSpatial) {
        params['atmos'] = 'auto';
      } else {
        // Omit undeclared hint when declining spatial so stereo addons keep
        // their standard stereo response.
        for (final k in _candidateKeys) {
          params.remove(k);
        }
      }
      return;
    }

    for (final setting in declared) {
      final key = setting.key;
      final options = setting.optionValues
          .map((o) => o.trim())
          .where((o) => o.isNotEmpty)
          .toList(growable: false);
      final current = params[key] ?? setting.defaultValue;

      if (!allowSpatial) {
        final explicitOff = options.firstWhere(
          isOffValue,
          orElse: () => isOffValue(current)
              ? current!
              : (setting.defaultValue?.toLowerCase() == 'true' ? 'false' : '0'),
        );
        params[key] = explicitOff;
      } else {
        if (current != null && current.isNotEmpty && !isOffValue(current)) {
          params[key] = current;
          continue;
        }
        final autoOpt = options.firstWhere(
          (o) => o.toLowerCase() == 'auto',
          orElse: () => options.firstWhere(
            (o) => !isOffValue(o),
            orElse: () =>
                current?.toLowerCase() == 'false' ? 'true' : 'auto',
          ),
        );
        params[key] = autoOpt;
      }
    }
  }
}
