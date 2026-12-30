import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

/// Loudness normalization target mode.
enum ReplayGainMode {
  off(
    id: 'off',
    label: 'Off',
    description: 'Original track mastering dynamics (no loudness scaling).',
  ),
  track(
    id: 'track',
    label: 'Track',
    description: 'Balance every individual song to a consistent loudness.',
  ),
  album(
    id: 'album',
    label: 'Album',
    description:
        'Normalize by album loudness to preserve quiet-vs-loud track dynamics.',
  );

  const ReplayGainMode({
    required this.id,
    required this.label,
    required this.description,
  });

  final String id;
  final String label;
  final String description;

  static ReplayGainMode fromId(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final mode in ReplayGainMode.values) {
      if (mode.id == normalized || mode.name == normalized) {
        return mode;
      }
    }
    return ReplayGainMode.off;
  }
}

/// Parsed ReplayGain / EBU R128 / streaming loudness metadata for one track.
class ReplayGainInfo {
  const ReplayGainInfo({
    this.trackGainDb,
    this.trackPeak,
    this.albumGainDb,
    this.albumPeak,
    this.loudnessDb,
  });

  static const ReplayGainInfo empty = ReplayGainInfo();

  final double? trackGainDb;
  final double? trackPeak;
  final double? albumGainDb;
  final double? albumPeak;

  /// Streaming loudness offset relative to target (e.g. YouTube Music
  /// `playerConfig.audioConfig.loudnessDb`, where `+4.2` means 4.2 dB louder
  /// than target so neutralizing gain is `-4.2 dB`).
  final double? loudnessDb;

  bool get hasAnyData =>
      trackGainDb != null ||
      albumGainDb != null ||
      loudnessDb != null;

  ReplayGainInfo copyWith({
    double? trackGainDb,
    double? trackPeak,
    double? albumGainDb,
    double? albumPeak,
    double? loudnessDb,
  }) {
    return ReplayGainInfo(
      trackGainDb: trackGainDb ?? this.trackGainDb,
      trackPeak: trackPeak ?? this.trackPeak,
      albumGainDb: albumGainDb ?? this.albumGainDb,
      albumPeak: albumPeak ?? this.albumPeak,
      loudnessDb: loudnessDb ?? this.loudnessDb,
    );
  }
}

/// Pure ReplayGain / loudness math helpers (verified by isolated unit tests).
class ReplayGainMath {
  ReplayGainMath._();

  /// Parses ReplayGain dB strings such as `"-6.42 dB"`, `"+1.25 dB"`, `"-4.5"`.
  static double? parseGainDbText(String raw) {
    final match = RegExp(r'([+-]?\d+(?:\.\d+)?)').firstMatch(raw.trim());
    if (match == null) return null;
    final parsed = double.tryParse(match.group(1)!);
    if (parsed == null || !parsed.isFinite) return null;
    return parsed.clamp(-24.0, 24.0);
  }

  /// Parses ReplayGain peak values (`0.0 < peak <= 4.0`).
  static double? parsePeakText(String raw) {
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(raw.trim());
    if (match == null) return null;
    final parsed = double.tryParse(match.group(1)!);
    if (parsed == null || !parsed.isFinite || parsed <= 0.0 || parsed > 4.0) {
      return null;
    }
    return parsed;
  }

  /// Parses RFC 7845 Opus `R128_TRACK_GAIN` / `R128_ALBUM_GAIN` Q7.8 fixed-point
  /// integer tags and shifts from -23 LUFS (EBU R128) to -18 LUFS ReplayGain
  /// reference (`+5.0 dB`).
  static double? parseR128Q78GainDb(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) return null;
    final db = (parsed / 256.0) + 5.0;
    if (!db.isFinite) return null;
    return db.clamp(-24.0, 24.0);
  }

  /// Resolves the effective gain in dB (including [preampDb]) for [mode].
  /// Returns `null` when normalization is disabled or no loudness data exists.
  static double? resolveGainDb(
    ReplayGainInfo? info,
    ReplayGainMode mode, {
    double preampDb = 0.0,
  }) {
    if (mode == ReplayGainMode.off || info == null || !info.hasAnyData) {
      return null;
    }
    final safePreamp = preampDb.isFinite ? preampDb.clamp(-6.0, 6.0) : 0.0;
    final streamGainDb = info.loudnessDb != null && info.loudnessDb!.isFinite
        ? (-info.loudnessDb!).clamp(-15.0, 12.0)
        : null;

    final baseDb = switch (mode) {
      ReplayGainMode.off => null,
      ReplayGainMode.track =>
        info.trackGainDb ?? streamGainDb ?? info.albumGainDb,
      ReplayGainMode.album =>
        info.albumGainDb ?? info.trackGainDb ?? streamGainDb,
    };
    if (baseDb == null || !baseDb.isFinite) return null;
    return (baseDb + safePreamp).clamp(-18.0, 12.0);
  }

  /// Computes the linear amplitude multiplier `[0.15, 2.0]` to apply to playback.
  /// Returns `1.0` when disabled or when no loudness metadata is present.
  static double computeLinearMultiplier(
    ReplayGainInfo? info,
    ReplayGainMode mode, {
    double preampDb = 0.0,
    bool preventClipping = true,
  }) {
    final gainDb = resolveGainDb(info, mode, preampDb: preampDb);
    if (gainDb == null) return 1.0;

    var linear = math.pow(10.0, gainDb / 20.0).toDouble();
    if (!linear.isFinite) return 1.0;

    if (preventClipping && info != null) {
      final peak = mode == ReplayGainMode.album
          ? (info.albumPeak ?? info.trackPeak)
          : (info.trackPeak ?? info.albumPeak);
      if (peak != null && peak.isFinite && peak > 0.0) {
        final maxSafeLinear = 0.99 / peak;
        if (linear > maxSafeLinear) {
          linear = maxSafeLinear;
        }
      }
    }
    return linear.clamp(0.15, 2.0);
  }
}

/// Pure equal-power crossfade & Automix timing math (verified by unit tests).
class CrossfadeMath {
  CrossfadeMath._();

  /// Computes equal-power crossfade gains `(outgoing, incoming)` for normalized
  /// progress `t` in `[0.0, 1.0]`, maintaining constant perceived loudness
  /// (`out^2 + in^2 == 1`).
  static ({double outgoing, double incoming}) equalPowerGains(double progress) {
    final t = progress.isFinite ? progress.clamp(0.0, 1.0) : 1.0;
    final angle = t * (math.pi / 2.0);
    return (
      outgoing: math.cos(angle).clamp(0.0, 1.0),
      incoming: math.sin(angle).clamp(0.0, 1.0),
    );
  }

  /// Computes the effective overlap duration for a track transition.
  ///
  /// When [automixEnabled] is true, adds a smart 1.5 s outro overlap and uses
  /// at least a 3.5 s smooth DJ transition even if the user left the manual
  /// crossfade slider at 0.
  static Duration effectiveFadeDuration({
    required int crossfadeSeconds,
    required bool automixEnabled,
    required Duration trackDuration,
  }) {
    final safeSeconds = crossfadeSeconds.clamp(0, 12);
    if (safeSeconds <= 0 && !automixEnabled) return Duration.zero;
    if (trackDuration < const Duration(seconds: 12)) return Duration.zero;

    final rawMs = automixEnabled
        ? math.max(3500, (safeSeconds * 1000) + 1500)
        : safeSeconds * 1000;
    final maxAllowedMs = math.min(
      12000,
      (trackDuration.inMilliseconds * 0.25).floor(),
    );
    final clampedMs = math.min(rawMs, maxAllowedMs);
    if (clampedMs < 500) return Duration.zero;
    return Duration(milliseconds: clampedMs);
  }
}

/// Bounded header-only parser for ReplayGain / R128 tags embedded in local
/// audio files (MP3 ID3v2 TXXX, FLAC Vorbis Comments, OGG/Opus tags, MP4/M4A
/// iTunes freeform atoms).
class ReplayGainTagReader {
  ReplayGainTagReader._();

  static const int _maxHeaderBytes = 262144; // 256 KB cap

  /// Reads at most 256 KB from [filePath] and extracts ReplayGain metadata.
  static Future<ReplayGainInfo> readFromFile(String filePath) async {
    if (kIsWeb || filePath.trim().isEmpty) return ReplayGainInfo.empty;
    try {
      final file = File(filePath);
      if (!await file.exists()) return ReplayGainInfo.empty;
      final raf = await file.open();
      try {
        final len = await raf.length();
        final toRead = math.min(len, _maxHeaderBytes);
        if (toRead < 16) return ReplayGainInfo.empty;
        final bytes = await raf.read(toRead);
        return parseBytes(bytes);
      } finally {
        await raf.close();
      }
    } catch (_) {
      return ReplayGainInfo.empty;
    }
  }

  /// Pure byte-buffer parser supporting ID3v2, FLAC, OGG/Opus, and MP4/M4A.
  static ReplayGainInfo parseBytes(Uint8List bytes) {
    if (bytes.length < 16) return ReplayGainInfo.empty;

    // 1. ID3v2 header ("ID3")
    if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
      final info = _parseId3v2(bytes);
      if (info.hasAnyData) return info;
    }

    // 2. FLAC stream ("fLaC")
    if (bytes[0] == 0x66 &&
        bytes[1] == 0x4C &&
        bytes[2] == 0x61 &&
        bytes[3] == 0x43) {
      final info = _parseFlac(bytes);
      if (info.hasAnyData) return info;
    }

    // 3. OGG container ("OggS") -> Vorbis / Opus comments
    if (bytes[0] == 0x4F &&
        bytes[1] == 0x67 &&
        bytes[2] == 0x67 &&
        bytes[3] == 0x53) {
      final info = _parseOggComments(bytes);
      if (info.hasAnyData) return info;
    }

    // 4. MP4 / M4A container ("ftyp" at offset 4)
    if (bytes.length >= 12 &&
        bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      final info = _parseMp4Freeform(bytes);
      if (info.hasAnyData) return info;
    }

    return ReplayGainInfo.empty;
  }

  static ReplayGainInfo _parseId3v2(Uint8List bytes) {
    if (bytes.length < 10) return ReplayGainInfo.empty;
    final major = bytes[3];
    if (major < 3 || major > 4) return ReplayGainInfo.empty;
    final tagSize = ((bytes[6] & 0x7F) << 21) |
        ((bytes[7] & 0x7F) << 14) |
        ((bytes[8] & 0x7F) << 7) |
        (bytes[9] & 0x7F);
    final limit = math.min(bytes.length, 10 + tagSize);
    final tags = <String, String>{};

    var offset = 10;
    while (offset + 10 <= limit) {
      if (bytes[offset] == 0) break;
      final frameId = latin1.decode(
        bytes.sublist(offset, offset + 4),
        allowInvalid: true,
      );
      final frameSize = major == 4
          ? (((bytes[offset + 4] & 0x7F) << 21) |
              ((bytes[offset + 5] & 0x7F) << 14) |
              ((bytes[offset + 6] & 0x7F) << 7) |
              (bytes[offset + 7] & 0x7F))
          : ((bytes[offset + 4] << 24) |
              (bytes[offset + 5] << 16) |
              (bytes[offset + 6] << 8) |
              bytes[offset + 7]);
      offset += 10;
      if (frameSize <= 0 || offset + frameSize > limit) break;

      if (frameId == 'TXXX' && frameSize >= 2) {
        final encoding = bytes[offset];
        final payload = bytes.sublist(offset + 1, offset + frameSize);
        final kv = _decodeId3Txxx(encoding, payload);
        if (kv != null) {
          tags[kv.$1.trim().toLowerCase()] = kv.$2.trim();
        }
      }
      offset += frameSize;
    }
    return _infoFromTagMap(tags);
  }

  static (String, String)? _decodeId3Txxx(int encoding, Uint8List payload) {
    if (payload.isEmpty) return null;
    if (encoding == 0 || encoding == 3) {
      final sep = payload.indexOf(0);
      if (sep <= 0 || sep + 1 >= payload.length) return null;
      final keyBytes = payload.sublist(0, sep);
      final valBytes = payload.sublist(sep + 1);
      final key = encoding == 3
          ? utf8.decode(keyBytes, allowMalformed: true)
          : latin1.decode(keyBytes, allowInvalid: true);
      final val = encoding == 3
          ? utf8.decode(valBytes, allowMalformed: true)
          : latin1.decode(valBytes, allowInvalid: true);
      return (key.replaceAll('\x00', ''), val.replaceAll('\x00', ''));
    }
    if (encoding == 1 || encoding == 2) {
      // UTF-16 (LE/BE) separated by 0x00 0x00 on 2-byte boundary
      var sep = -1;
      for (var i = 0; i + 1 < payload.length; i += 2) {
        if (payload[i] == 0 && payload[i + 1] == 0) {
          sep = i;
          break;
        }
      }
      if (sep <= 0 || sep + 2 >= payload.length) return null;
      final key = _decodeUtf16(payload.sublist(0, sep), bigEndian: encoding == 2);
      final val = _decodeUtf16(payload.sublist(sep + 2), bigEndian: encoding == 2);
      return (key, val);
    }
    return null;
  }

  static String _decodeUtf16(Uint8List bytes, {required bool bigEndian}) {
    if (bytes.length < 2) return '';
    var start = 0;
    var be = bigEndian;
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
      be = true;
      start = 2;
    } else if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
      be = false;
      start = 2;
    }
    final units = <int>[];
    for (var i = start; i + 1 < bytes.length; i += 2) {
      final unit = be
          ? ((bytes[i] << 8) | bytes[i + 1])
          : (bytes[i] | (bytes[i + 1] << 8));
      if (unit == 0) break;
      units.add(unit);
    }
    return String.fromCharCodes(units);
  }

  static ReplayGainInfo _parseFlac(Uint8List bytes) {
    var offset = 4;
    while (offset + 4 <= bytes.length) {
      final header = bytes[offset];
      final isLast = (header & 0x80) != 0;
      final blockType = header & 0x7F;
      final length =
          (bytes[offset + 1] << 16) | (bytes[offset + 2] << 8) | bytes[offset + 3];
      offset += 4;
      if (length < 0 || offset + length > bytes.length) break;
      if (blockType == 4) {
        return _parseVorbisCommentBlock(bytes, offset, offset + length);
      }
      offset += length;
      if (isLast) break;
    }
    return ReplayGainInfo.empty;
  }

  static ReplayGainInfo _parseOggComments(Uint8List bytes) {
    // Look for "OpusTags" or "\x03vorbis" marker inside header pages.
    final opusIdx = _indexOfAscii(bytes, 'OpusTags');
    if (opusIdx >= 0 && opusIdx + 8 < bytes.length) {
      return _parseVorbisCommentBlock(bytes, opusIdx + 8, bytes.length);
    }
    final vorbisIdx = _indexOfBytes(
      bytes,
      const <int>[0x03, 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73],
    );
    if (vorbisIdx >= 0 && vorbisIdx + 7 < bytes.length) {
      return _parseVorbisCommentBlock(bytes, vorbisIdx + 7, bytes.length);
    }
    return ReplayGainInfo.empty;
  }

  static ReplayGainInfo _parseVorbisCommentBlock(
    Uint8List bytes,
    int start,
    int end,
  ) {
    final bd = ByteData.sublistView(bytes);
    if (start + 4 > end) return ReplayGainInfo.empty;
    final vendorLen = bd.getUint32(start, Endian.little);
    var pos = start + 4 + vendorLen;
    if (pos < start || pos + 4 > end) return ReplayGainInfo.empty;
    final count = bd.getUint32(pos, Endian.little);
    pos += 4;
    final safeCount = math.min(count, 256);
    final tags = <String, String>{};
    for (var i = 0; i < safeCount; i++) {
      if (pos + 4 > end) break;
      final itemLen = bd.getUint32(pos, Endian.little);
      pos += 4;
      if (itemLen <= 0 || itemLen > 8192 || pos + itemLen > end) break;
      final text = utf8.decode(
        bytes.sublist(pos, pos + itemLen),
        allowMalformed: true,
      );
      pos += itemLen;
      final eq = text.indexOf('=');
      if (eq > 0 && eq + 1 < text.length) {
        tags[text.substring(0, eq).trim().toLowerCase()] =
            text.substring(eq + 1).trim();
      }
    }
    return _infoFromTagMap(tags);
  }

  static ReplayGainInfo _parseMp4Freeform(Uint8List bytes) {
    // Scan for "----" freeform atoms containing "name" + "data" sub-atoms.
    final tags = <String, String>{};
    final bd = ByteData.sublistView(bytes);
    var idx = 0;
    while (idx + 12 < bytes.length) {
      final found = _indexOfAscii(bytes, '----', start: idx);
      if (found < 4 || found + 4 >= bytes.length) break;
      final atomStart = found - 4;
      final atomSize = bd.getUint32(atomStart, Endian.big);
      if (atomSize < 24 || atomStart + atomSize > bytes.length) {
        idx = found + 4;
        continue;
      }
      String? keyName;
      String? valueText;
      var sub = atomStart + 8;
      final atomEnd = atomStart + atomSize;
      while (sub + 8 <= atomEnd) {
        final subSize = bd.getUint32(sub, Endian.big);
        if (subSize < 8 || sub + subSize > atomEnd) break;
        final type = latin1.decode(
          bytes.sublist(sub + 4, sub + 8),
          allowInvalid: true,
        );
        if (type == 'name' && subSize > 12) {
          keyName = utf8.decode(
            bytes.sublist(sub + 12, sub + subSize),
            allowMalformed: true,
          );
        } else if (type == 'data' && subSize > 16) {
          valueText = utf8.decode(
            bytes.sublist(sub + 16, sub + subSize),
            allowMalformed: true,
          );
        }
        sub += subSize;
      }
      if (keyName != null && valueText != null) {
        tags[keyName.trim().toLowerCase()] = valueText.trim();
      }
      idx = atomEnd;
    }
    return _infoFromTagMap(tags);
  }

  static ReplayGainInfo _infoFromTagMap(Map<String, String> tags) {
    if (tags.isEmpty) return ReplayGainInfo.empty;
    double? trackGain = _firstGain(tags, const [
      'replaygain_track_gain',
      'replaygain track gain',
    ]);
    double? albumGain = _firstGain(tags, const [
      'replaygain_album_gain',
      'replaygain album gain',
    ]);
    if (trackGain == null && tags.containsKey('r128_track_gain')) {
      trackGain = ReplayGainMath.parseR128Q78GainDb(tags['r128_track_gain']!);
    }
    if (albumGain == null && tags.containsKey('r128_album_gain')) {
      albumGain = ReplayGainMath.parseR128Q78GainDb(tags['r128_album_gain']!);
    }
    final trackPeak = _firstPeak(tags, const [
      'replaygain_track_peak',
      'replaygain track peak',
    ]);
    final albumPeak = _firstPeak(tags, const [
      'replaygain_album_peak',
      'replaygain album peak',
    ]);
    return ReplayGainInfo(
      trackGainDb: trackGain,
      trackPeak: trackPeak,
      albumGainDb: albumGain,
      albumPeak: albumPeak,
    );
  }

  static double? _firstGain(Map<String, String> tags, List<String> keys) {
    for (final k in keys) {
      final v = tags[k];
      if (v != null) {
        final parsed = ReplayGainMath.parseGainDbText(v);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static double? _firstPeak(Map<String, String> tags, List<String> keys) {
    for (final k in keys) {
      final v = tags[k];
      if (v != null) {
        final parsed = ReplayGainMath.parsePeakText(v);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static int _indexOfAscii(Uint8List bytes, String needle, {int start = 0}) {
    final codeUnits = needle.codeUnits;
    return _indexOfBytes(bytes, codeUnits, start: start);
  }

  static int _indexOfBytes(
    Uint8List bytes,
    List<int> pattern, {
    int start = 0,
  }) {
    final maxStart = bytes.length - pattern.length;
    for (var i = start; i <= maxStart; i++) {
      var match = true;
      for (var j = 0; j < pattern.length; j++) {
        if (bytes[i + j] != pattern[j]) {
          match = false;
          break;
        }
      }
      if (match) return i;
    }
    return -1;
  }
}
