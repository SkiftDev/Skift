import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Supported audio file extensions matching Skift Web `local-vault.js`.
const Set<String> kSupportedLocalAudioExtensions = {
  'mp3',
  'wav',
  'ogg',
  'flac',
  'm4a',
  'aac',
  'opus',
  'webm',
};

/// Lossless extensions flagged with Hi-Res / Lossless indicator.
const Set<String> kLosslessAudioExtensions = {'flac', 'wav'};

bool isSupportedAudioPath(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0 || dot == path.length - 1) return false;
  final ext = path.substring(dot + 1).toLowerCase();
  return kSupportedLocalAudioExtensions.contains(ext);
}

bool isLosslessAudioPath(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0 || dot == path.length - 1) return false;
  final ext = path.substring(dot + 1).toLowerCase();
  return kLosslessAudioExtensions.contains(ext);
}

/// Canonical uppercase audio format badge for a local file path (e.g. `FLAC`,
/// `MP3`, `M4A`, `WAV`, `OPUS`, `OGG`, `AAC`, `WEBM`).
String localAudioFormatLabel(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0 || dot == path.length - 1) return 'AUDIO';
  final ext = path.substring(dot + 1).trim().toUpperCase();
  return ext.isEmpty ? 'AUDIO' : ext;
}

/// Returns true when sample rate (>48 kHz) or bit depth (>=24-bit) qualifies as
/// Hi-Res studio audio.
bool isHighResAudioSpec({
  required int sampleRateHz,
  required int bitDepth,
}) {
  return bitDepth >= 24 || sampleRateHz > 48000;
}

/// Formats an audio technical spec string such as `FLAC · 24-bit/96kHz` or
/// `FLAC · 16-bit/44.1kHz`, falling back cleanly to the container format.
String formatAudioSpecLabel({
  required String format,
  int sampleRateHz = 0,
  int bitDepth = 0,
}) {
  final cleanFmt = format.trim().isEmpty ? 'AUDIO' : format.trim().toUpperCase();
  if (sampleRateHz <= 0 && bitDepth <= 0) return cleanFmt;
  final parts = <String>[];
  if (bitDepth > 0) parts.add('$bitDepth-bit');
  if (sampleRateHz > 0) {
    final khz = sampleRateHz / 1000.0;
    final khzLabel = (sampleRateHz % 1000 == 0)
        ? '${khz.round()}kHz'
        : '${khz.toStringAsFixed(1)}kHz';
    parts.add(khzLabel);
  }
  return '$cleanFmt · ${parts.join('/')}';
}

/// Formats byte counts cleanly for storage readouts (`840 KB`, `14.2 MB`, `1.24 GB`).
String formatByteSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024.0;
  if (kb < 1024) {
    return kb >= 100 ? '${kb.round()} KB' : '${kb.toStringAsFixed(1)} KB';
  }
  final mb = kb / 1024.0;
  if (mb < 1024) {
    return mb >= 100 ? '${mb.round()} MB' : '${mb.toStringAsFixed(1)} MB';
  }
  final gb = mb / 1024.0;
  return '${gb.toStringAsFixed(gb >= 10 ? 1 : 2)} GB';
}

/// Formats aggregate duration in seconds into a concise library summary
/// (`42m`, `2h 15m`, `3m 20s`).
String formatTotalDuration(int totalSeconds) {
  if (totalSeconds <= 0) return '--';
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (hours > 0) {
    return minutes > 0 ? '${hours}h ${minutes}m' : '${hours}h';
  }
  if (minutes > 0) {
    return seconds > 0 && minutes < 10 ? '${minutes}m ${seconds}s' : '${minutes}m';
  }
  return '${seconds}s';
}

/// Returns the normalized parent directory of [filePath], handling both `/` and `\`.
String parentDirectoryPath(String filePath) {
  final trimmed = filePath.trim();
  if (trimmed.isEmpty) return '';
  final lastSlash = math.max(trimmed.lastIndexOf('/'), trimmed.lastIndexOf('\\'));
  if (lastSlash <= 0) return '';
  return trimmed.substring(0, lastSlash);
}

/// Returns the leaf folder display name from any absolute or relative path.
String folderDisplayName(String path) {
  final normalized = path.replaceAll('\\', '/');
  final parts = normalized.split('/').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return path.trim().isEmpty ? 'Root' : path;
  return parts.last;
}

/// Deterministic 64-bit FNV-1a hash encoded as 16 lowercase hex chars.
String stableVaultHash(String input) {
  var hash = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16);
  final mask = BigInt.parse('ffffffffffffffff', radix: 16);
  for (final byte in utf8.encode(input)) {
    hash = ((hash ^ BigInt.from(byte)) * prime) & mask;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

/// Validates image magic bytes and returns canonical extension (`jpg`/`png`/`webp`),
/// or `null` if the payload is not a valid raster cover image.
String? detectImageExtension(Uint8List bytes) {
  if (bytes.length < 12) return null;
  // JPEG: FF D8 FF
  if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
    return 'jpg';
  }
  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return 'png';
  }
  // WEBP: RIFF .... WEBP
  if (bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'webp';
  }
  return null;
}

class ParsedLocalFileMeta {
  const ParsedLocalFileMeta({
    required this.title,
    required this.artist,
    this.album = '',
  });

  final String title;
  final String artist;
  final String album;
}

final RegExp _audioExtTailRe =
    RegExp(r'\.(mp3|wav|ogg|flac|m4a|aac|webm|opus)$', caseSensitive: false);
final RegExp _leadingTrackNumRe = RegExp(r'^\s*\d{1,3}\s*[-._)]\s+');
final RegExp _noiseBracketRe = RegExp(
  r'[\(\[\{][^)\]\}]*?(?:lyrics?|lyric\s*video|official\s*(?:music\s*)?(?:video|audio|mv|visualizer|lyric)?|music\s*video|audio\s*only|hd|4k|hq|320\s*kbps|128\s*kbps|flac|mp3|wav|visualizer|live\s*performance|full\s*song|topic|vevo|remastered\s*\d*)[^)\]\}]*[\)\]\}]',
  caseSensitive: false,
);
final RegExp _trailingNoiseTagRe = RegExp(
  r'\s*[-|]\s*(?:official\s*(?:music\s*)?(?:video|audio|mv)|lyrics?|lyric\s*video|visualizer|audio)\s*$',
  caseSensitive: false,
);
final RegExp _featParenRe = RegExp(
  r'[\(\[\{]\s*(?:ft\.?|feat\.?|featuring)\s+[^)\]\}]*[\)\]\}]',
  caseSensitive: false,
);
final RegExp _featTailRe = RegExp(
  r'\s+(?:ft\.?|feat\.?|featuring)\s+.*$',
  caseSensitive: false,
);
final RegExp _multiSpaceRe = RegExp(r'\s{2,}');

/// Parses `"Artist - Song (Official Audio).mp3"` cleanly into title & artist,
/// mirroring Skift Web `local-vault.js::parseFileMeta`.
ParsedLocalFileMeta parseLocalFilename(String fileName) {
  var cleaned = fileName.trim();
  // Strip any directory prefix just in case
  final lastSlash = math.max(cleaned.lastIndexOf('/'), cleaned.lastIndexOf('\\'));
  if (lastSlash >= 0 && lastSlash < cleaned.length - 1) {
    cleaned = cleaned.substring(lastSlash + 1);
  }
  cleaned = cleaned.replaceFirst(_audioExtTailRe, '');
  cleaned = cleaned.replaceAll('_', ' ');
  cleaned = cleaned.replaceAll('—', ' - ').replaceAll('–', ' - ');
  cleaned = cleaned.replaceFirst(_leadingTrackNumRe, '');
  cleaned = cleaned.replaceAll(_noiseBracketRe, ' ');
  cleaned = cleaned.replaceFirst(_trailingNoiseTagRe, '');
  cleaned = cleaned.replaceAll(_multiSpaceRe, ' ').trim();

  if (cleaned.isEmpty) {
    return const ParsedLocalFileMeta(
      title: 'Untitled Track',
      artist: 'Unknown Artist',
    );
  }

  final sepIndex = cleaned.indexOf(' - ');
  if (sepIndex > 0 && sepIndex < cleaned.length - 3) {
    final left = cleaned.substring(0, sepIndex).trim();
    final right = cleaned.substring(sepIndex + 3).trim();
    if (left.isNotEmpty && right.isNotEmpty) {
      return ParsedLocalFileMeta(title: right, artist: left);
    }
  }

  return ParsedLocalFileMeta(title: cleaned, artist: 'Unknown Artist');
}

class EmbeddedAudioMeta {
  const EmbeddedAudioMeta({
    this.title = '',
    this.artist = '',
    this.album = '',
    this.genre = '',
    this.year = '',
    this.trackNumber = 0,
    this.durationSec = 0,
    this.sampleRateHz = 0,
    this.bitDepth = 0,
    this.channels = 0,
    this.coverBytes,
    this.coverExt,
  });

  final String title;
  final String artist;
  final String album;
  final String genre;
  final String year;
  final int trackNumber;
  final int durationSec;
  final int sampleRateHz;
  final int bitDepth;
  final int channels;
  final Uint8List? coverBytes;
  final String? coverExt;

  bool get hasCover => coverBytes != null && coverExt != null;
  bool get isHighRes =>
      isHighResAudioSpec(sampleRateHz: sampleRateHz, bitDepth: bitDepth);
}

/// Pure Dart header parser extracting embedded text tags (`TIT2`, `TPE1`,
/// `TALB`, `TCON`, `TDRC`/`TYER`, `TRCK`, `TLEN`), FLAC `STREAMINFO` +
/// `VORBIS_COMMENT` + `PICTURE`, WAV `fmt `/`data`, and MP4/M4A `covr` atoms.
///
/// Operates strictly on bounded front header bytes so large lossless files
/// never consume excessive memory.
EmbeddedAudioMeta extractEmbeddedAudioMetadata(Uint8List bytes) {
  if (bytes.length < 16) return const EmbeddedAudioMeta();

  // 1. ID3v2 header (MP3 / AAC / WAV with ID3)
  if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
    return _parseId3v2(bytes);
  }

  // 2. FLAC header ("fLaC")
  if (bytes[0] == 0x66 &&
      bytes[1] == 0x4C &&
      bytes[2] == 0x61 &&
      bytes[3] == 0x43) {
    return _parseFlacMetadata(bytes);
  }

  // 3. WAV / RIFF header ("RIFF....WAVE")
  if (bytes.length >= 44 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x41 &&
      bytes[10] == 0x56 &&
      bytes[11] == 0x45) {
    return _parseWavHeader(bytes);
  }

  // 4. MP4 / M4A ("ftyp" at offset 4)
  if (bytes.length >= 12 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    return _parseMp4Covr(bytes);
  }

  return const EmbeddedAudioMeta();
}

int _readSyncSafeInt(Uint8List bytes, int off) {
  if (off + 4 > bytes.length) return 0;
  return ((bytes[off] & 0x7F) << 21) |
      ((bytes[off + 1] & 0x7F) << 14) |
      ((bytes[off + 2] & 0x7F) << 7) |
      (bytes[off + 3] & 0x7F);
}

int _readUint32BE(Uint8List bytes, int off) {
  if (off + 4 > bytes.length) return 0;
  return (bytes[off] << 24) |
      (bytes[off + 1] << 16) |
      (bytes[off + 2] << 8) |
      bytes[off + 3];
}

int _readUint24BE(Uint8List bytes, int off) {
  if (off + 3 > bytes.length) return 0;
  return (bytes[off] << 16) | (bytes[off + 1] << 8) | bytes[off + 2];
}

int _readUint32LE(Uint8List bytes, int off) {
  if (off + 4 > bytes.length) return 0;
  return bytes[off] |
      (bytes[off + 1] << 8) |
      (bytes[off + 2] << 16) |
      (bytes[off + 3] << 24);
}

int _readUint16LE(Uint8List bytes, int off) {
  if (off + 2 > bytes.length) return 0;
  return bytes[off] | (bytes[off + 1] << 8);
}

int _parseTrackNumberString(String raw) {
  final head = raw.split('/').first.trim();
  final parsed = int.tryParse(head);
  return (parsed != null && parsed > 0 && parsed < 10000) ? parsed : 0;
}

String _extractYearDigits(String raw) {
  final match = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(raw);
  return match?.group(1) ?? '';
}

String _cleanId3Genre(String raw) {
  final stripped = raw.replaceFirst(RegExp(r'^\(\d+\)\s*'), '').trim();
  return stripped.isEmpty ? raw.trim() : stripped;
}

/// Computes declared ID3v2 tag byte size (+10 header) if buffer starts with ID3,
/// allowing callers to read just enough header bytes from disk.
int? declaredId3v2Size(Uint8List firstTenBytes) {
  if (firstTenBytes.length < 10) return null;
  if (firstTenBytes[0] == 0x49 &&
      firstTenBytes[1] == 0x44 &&
      firstTenBytes[2] == 0x33) {
    return 10 + _readSyncSafeInt(firstTenBytes, 6);
  }
  return null;
}

int _findImageMagicOffset(Uint8List bytes, int start, int end) {
  final limit = math.min(end, bytes.length - 12);
  for (var i = math.max(0, start); i <= limit; i++) {
    // JPEG
    if (bytes[i] == 0xFF && bytes[i + 1] == 0xD8 && bytes[i + 2] == 0xFF) {
      return i;
    }
    // PNG
    if (bytes[i] == 0x89 &&
        bytes[i + 1] == 0x50 &&
        bytes[i + 2] == 0x4E &&
        bytes[i + 3] == 0x47) {
      return i;
    }
    // WEBP
    if (bytes[i] == 0x52 &&
        bytes[i + 1] == 0x49 &&
        bytes[i + 2] == 0x46 &&
        bytes[i + 3] == 0x46 &&
        bytes[i + 8] == 0x57 &&
        bytes[i + 9] == 0x45 &&
        bytes[i + 10] == 0x42 &&
        bytes[i + 11] == 0x50) {
      return i;
    }
  }
  return -1;
}

String _decodeId3TextFrame(Uint8List payload) {
  if (payload.isEmpty) return '';
  final encoding = payload[0];
  final body = payload.sublist(1);
  if (body.isEmpty) return '';

  String raw;
  if (encoding == 0) {
    // ISO-8859-1
    raw = latin1.decode(body, allowInvalid: true);
  } else if (encoding == 3) {
    // UTF-8
    raw = utf8.decode(body, allowMalformed: true);
  } else if (encoding == 1 || encoding == 2) {
    // UTF-16 with BOM (1) or UTF-16BE (2)
    var littleEndian = false;
    var start = 0;
    if (encoding == 1 && body.length >= 2) {
      if (body[0] == 0xFF && body[1] == 0xFE) {
        littleEndian = true;
        start = 2;
      } else if (body[0] == 0xFE && body[1] == 0xFF) {
        littleEndian = false;
        start = 2;
      }
    }
    final units = <int>[];
    for (var i = start; i + 1 < body.length; i += 2) {
      final codeUnit = littleEndian
          ? (body[i] | (body[i + 1] << 8))
          : ((body[i] << 8) | body[i + 1]);
      if (codeUnit == 0) break;
      units.add(codeUnit);
    }
    raw = String.fromCharCodes(units);
  } else {
    raw = utf8.decode(body, allowMalformed: true);
  }

  return raw.replaceAll('\u0000', '').trim();
}

EmbeddedAudioMeta _parseId3v2(Uint8List bytes) {
  final versionMajor = bytes[3];
  final flags = bytes[5];
  final tagSize = _readSyncSafeInt(bytes, 6);
  final tagEnd = math.min(bytes.length, 10 + tagSize);

  var offset = 10;
  // Skip extended header if present (bit 6)
  if ((flags & 0x40) != 0 && offset + 4 <= tagEnd) {
    final extSize = versionMajor == 4
        ? _readSyncSafeInt(bytes, offset)
        : _readUint32BE(bytes, offset);
    offset += math.max(4, extSize);
  }

  var title = '';
  var artist = '';
  var album = '';
  var genre = '';
  var year = '';
  var trackNumber = 0;
  var durationSec = 0;
  Uint8List? coverBytes;
  String? coverExt;

  final isV22 = versionMajor == 2;
  final headerLen = isV22 ? 6 : 10;

  var guard = 0;
  while (offset + headerLen <= tagEnd && guard < 256) {
    guard++;
    if (bytes[offset] == 0) break; // Padding

    final frameId = isV22
        ? String.fromCharCodes(bytes.sublist(offset, offset + 3))
        : String.fromCharCodes(bytes.sublist(offset, offset + 4));
    final frameSize = isV22
        ? _readUint24BE(bytes, offset + 3)
        : (versionMajor == 4
            ? _readSyncSafeInt(bytes, offset + 4)
            : _readUint32BE(bytes, offset + 4));

    if (frameSize <= 0) break;
    final dataStart = offset + headerLen;
    final dataEnd = math.min(tagEnd, dataStart + frameSize);
    if (dataStart >= tagEnd) break;

    if (frameId == 'TIT2' || frameId == 'TT2') {
      if (title.isEmpty) {
        title = _decodeId3TextFrame(bytes.sublist(dataStart, dataEnd));
      }
    } else if (frameId == 'TPE1' || frameId == 'TP1') {
      if (artist.isEmpty) {
        artist = _decodeId3TextFrame(bytes.sublist(dataStart, dataEnd));
      }
    } else if (frameId == 'TALB' || frameId == 'TAL') {
      if (album.isEmpty) {
        album = _decodeId3TextFrame(bytes.sublist(dataStart, dataEnd));
      }
    } else if (frameId == 'TCON' || frameId == 'TCO') {
      if (genre.isEmpty) {
        genre = _cleanId3Genre(
          _decodeId3TextFrame(bytes.sublist(dataStart, dataEnd)),
        );
      }
    } else if (frameId == 'TDRC' || frameId == 'TYER' || frameId == 'TYE') {
      if (year.isEmpty) {
        year = _extractYearDigits(
          _decodeId3TextFrame(bytes.sublist(dataStart, dataEnd)),
        );
      }
    } else if (frameId == 'TRCK' || frameId == 'TRK') {
      if (trackNumber == 0) {
        trackNumber = _parseTrackNumberString(
          _decodeId3TextFrame(bytes.sublist(dataStart, dataEnd)),
        );
      }
    } else if (frameId == 'TLEN' || frameId == 'TLE') {
      if (durationSec == 0) {
        final ms = int.tryParse(
          _decodeId3TextFrame(bytes.sublist(dataStart, dataEnd)),
        );
        if (ms != null && ms >= 1000) {
          durationSec = (ms / 1000).round();
        }
      }
    } else if ((frameId == 'APIC' || frameId == 'PIC') && coverBytes == null) {
      final magicOff = _findImageMagicOffset(bytes, dataStart, dataEnd);
      if (magicOff >= dataStart && dataEnd - magicOff >= 64) {
        final slice = Uint8List.sublistView(bytes, magicOff, dataEnd);
        final ext = detectImageExtension(slice);
        if (ext != null) {
          coverBytes = Uint8List.fromList(slice);
          coverExt = ext;
        }
      }
    }

    offset = dataStart + frameSize;
  }

  return EmbeddedAudioMeta(
    title: title,
    artist: artist,
    album: album,
    genre: genre,
    year: year,
    trackNumber: trackNumber,
    durationSec: durationSec,
    coverBytes: coverBytes,
    coverExt: coverExt,
  );
}

EmbeddedAudioMeta _parseFlacMetadata(Uint8List bytes) {
  var title = '';
  var artist = '';
  var album = '';
  var genre = '';
  var year = '';
  var trackNumber = 0;
  var durationSec = 0;
  var sampleRateHz = 0;
  var bitDepth = 0;
  var channels = 0;
  Uint8List? coverBytes;
  String? coverExt;

  var offset = 4;
  var guard = 0;
  while (offset + 4 <= bytes.length && guard < 64) {
    guard++;
    final header = bytes[offset];
    final isLast = (header & 0x80) != 0;
    final blockType = header & 0x7F;
    final blockLen = _readUint24BE(bytes, offset + 1);
    final dataStart = offset + 4;
    final dataEnd = math.min(bytes.length, dataStart + blockLen);

    if (blockType == 0 && dataEnd - dataStart >= 18) {
      // FLAC STREAMINFO: 20-bit sampleRate, 3-bit (ch-1), 5-bit (bps-1), 36-bit samples
      final b10 = bytes[dataStart + 10];
      final b11 = bytes[dataStart + 11];
      final b12 = bytes[dataStart + 12];
      final b13 = bytes[dataStart + 13];
      sampleRateHz = (b10 << 12) | (b11 << 4) | ((b12 >> 4) & 0x0F);
      channels = ((b12 >> 1) & 0x07) + 1;
      bitDepth = (((b12 & 0x01) << 4) | ((b13 >> 4) & 0x0F)) + 1;
      final totalSamplesHi = b13 & 0x0F;
      final totalSamplesLo = _readUint32BE(bytes, dataStart + 14);
      final totalSamples = (totalSamplesHi * 0x100000000) + totalSamplesLo;
      if (sampleRateHz > 0 && totalSamples > 0) {
        durationSec = (totalSamples / sampleRateHz).round();
      }
    } else if (blockType == 4 && dataEnd - dataStart >= 8) {
      // FLAC VORBIS_COMMENT (little-endian length-prefixed UTF-8 strings)
      var pos = dataStart;
      final vendorLen = _readUint32LE(bytes, pos);
      pos += 4;
      if (vendorLen >= 0 && pos + vendorLen + 4 <= dataEnd) {
        pos += vendorLen;
        final commentCount = math.min(128, _readUint32LE(bytes, pos));
        pos += 4;
        for (var i = 0; i < commentCount && pos + 4 <= dataEnd; i++) {
          final cLen = _readUint32LE(bytes, pos);
          pos += 4;
          if (cLen <= 0 || pos + cLen > dataEnd) break;
          final entry = utf8
              .decode(bytes.sublist(pos, pos + cLen), allowMalformed: true)
              .trim();
          pos += cLen;
          final eq = entry.indexOf('=');
          if (eq <= 0 || eq >= entry.length - 1) continue;
          final key = entry.substring(0, eq).trim().toUpperCase();
          final val = entry.substring(eq + 1).trim();
          if (val.isEmpty) continue;
          if (key == 'TITLE' && title.isEmpty) {
            title = val;
          } else if ((key == 'ARTIST' || key == 'ALBUMARTIST') &&
              artist.isEmpty) {
            artist = val;
          } else if (key == 'ALBUM' && album.isEmpty) {
            album = val;
          } else if (key == 'GENRE' && genre.isEmpty) {
            genre = val;
          } else if ((key == 'DATE' || key == 'YEAR') && year.isEmpty) {
            year = _extractYearDigits(val);
          } else if ((key == 'TRACKNUMBER' || key == 'TRACK') &&
              trackNumber == 0) {
            trackNumber = _parseTrackNumberString(val);
          }
        }
      }
    } else if (blockType == 6 &&
        coverBytes == null &&
        dataEnd - dataStart >= 32) {
      final magicOff = _findImageMagicOffset(bytes, dataStart, dataEnd);
      if (magicOff >= dataStart && dataEnd - magicOff >= 64) {
        final slice = Uint8List.sublistView(bytes, magicOff, dataEnd);
        final ext = detectImageExtension(slice);
        if (ext != null) {
          coverBytes = Uint8List.fromList(slice);
          coverExt = ext;
        }
      }
    }

    offset = dataStart + blockLen;
    if (isLast || blockLen == 0) break;
  }

  return EmbeddedAudioMeta(
    title: title,
    artist: artist,
    album: album,
    genre: genre,
    year: year,
    trackNumber: trackNumber,
    durationSec: durationSec,
    sampleRateHz: sampleRateHz,
    bitDepth: bitDepth,
    channels: channels,
    coverBytes: coverBytes,
    coverExt: coverExt,
  );
}

EmbeddedAudioMeta _parseWavHeader(Uint8List bytes) {
  var sampleRateHz = 0;
  var bitDepth = 0;
  var channels = 0;
  var byteRate = 0;
  var dataChunkSize = 0;

  var offset = 12;
  var guard = 0;
  while (offset + 8 <= bytes.length && guard < 32) {
    guard++;
    final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
    final chunkSize = _readUint32LE(bytes, offset + 4);
    final dataStart = offset + 8;

    if (chunkId == 'fmt ' && chunkSize >= 16 && dataStart + 16 <= bytes.length) {
      channels = _readUint16LE(bytes, dataStart + 2);
      sampleRateHz = _readUint32LE(bytes, dataStart + 4);
      byteRate = _readUint32LE(bytes, dataStart + 8);
      bitDepth = _readUint16LE(bytes, dataStart + 14);
    } else if (chunkId == 'data') {
      dataChunkSize = chunkSize;
      break;
    }

    if (chunkSize == 0 && chunkId != 'LIST') break;
    final next = dataStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    if (next <= offset) break;
    offset = next;
  }

  final durationSec =
      (byteRate > 0 && dataChunkSize > 0) ? (dataChunkSize / byteRate).round() : 0;

  return EmbeddedAudioMeta(
    durationSec: durationSec,
    sampleRateHz: sampleRateHz,
    bitDepth: bitDepth,
    channels: channels,
  );
}

EmbeddedAudioMeta _parseMp4Covr(Uint8List bytes) {
  // Scan bounded header for 'covr' atom -> nested 'data' atom -> image magic.
  final limit = bytes.length - 24;
  for (var i = 0; i < limit; i++) {
    if (bytes[i] == 0x63 &&
        bytes[i + 1] == 0x6F &&
        bytes[i + 2] == 0x76 &&
        bytes[i + 3] == 0x72) {
      final atomSize = i >= 4 ? _readUint32BE(bytes, i - 4) : 0;
      final end = atomSize > 16
          ? math.min(bytes.length, (i - 4) + atomSize)
          : math.min(bytes.length, i + 512 * 1024);
      final magicOff = _findImageMagicOffset(bytes, i + 4, end);
      if (magicOff >= i + 4 && end - magicOff >= 64) {
        final slice = Uint8List.sublistView(bytes, magicOff, end);
        final ext = detectImageExtension(slice);
        if (ext != null) {
          return EmbeddedAudioMeta(
            coverBytes: Uint8List.fromList(slice),
            coverExt: ext,
          );
        }
      }
    }
  }
  return const EmbeddedAudioMeta();
}

// ============================================================================
// Cover Art Query Cleaning, Tokenization & Candidate Scoring
// Faithful Dart port of `.skift_web-reference-only/includes/cover_art.php`
// ============================================================================

class CoverQueryParts {
  const CoverQueryParts({
    required this.song,
    required this.songCore,
    required this.artist,
    required this.artistCore,
    required this.query,
    required this.fallbackQuery,
    required this.hasSplit,
    required this.normKey,
  });

  final String song;
  final String songCore;
  final String artist;
  final String artistCore;
  final String query;
  final String fallbackQuery;
  final bool hasSplit;
  final String normKey;
}

class CoverCandidateHit {
  const CoverCandidateHit({
    required this.url,
    required this.source,
    required this.matchedTitle,
    required this.matchedArtist,
    required this.score,
  });

  final String url;
  final String source;
  final String matchedTitle;
  final String matchedArtist;
  final double score;
}

const Set<String> _blockedGenericArtists = {
  '',
  'unknown',
  'unknown artist',
  'various',
  'various artists',
  'local audio',
  'local',
  'skift vault',
  'youtube music',
  'independent artist',
};

CoverQueryParts cleanCoverQueryParts(String rawTitle, [String rawArtist = '']) {
  var title = rawTitle.trim();
  var artist = rawArtist.trim();
  if (_blockedGenericArtists.contains(artist.toLowerCase())) {
    artist = '';
  }

  title = title.replaceFirst(_audioExtTailRe, '');
  title = title.replaceAll('_', ' ');
  title = title.replaceAll('—', ' - ').replaceAll('–', ' - ');
  title = title.replaceFirst(_leadingTrackNumRe, '');
  final cleanTitle = title
      .replaceAll(_noiseBracketRe, ' ')
      .replaceFirst(_trailingNoiseTagRe, '')
      .replaceAll(_multiSpaceRe, ' ')
      .trim();

  var hasSplit = false;
  String song;

  final sepIdx = cleanTitle.indexOf(' - ');
  if (artist.isEmpty && sepIdx > 0 && sepIdx < cleanTitle.length - 3) {
    artist = cleanTitle.substring(0, sepIdx).trim();
    song = cleanTitle.substring(sepIdx + 3).trim();
    hasSplit = true;
  } else {
    song = cleanTitle;
    if (artist.isNotEmpty && sepIdx > 0 && sepIdx < cleanTitle.length - 3) {
      final left = cleanTitle.substring(0, sepIdx).trim();
      final right = cleanTitle.substring(sepIdx + 3).trim();
      final leftNorm = left.toLowerCase();
      final artNorm = artist.toLowerCase();
      if (leftNorm == artNorm ||
          leftNorm.contains(artNorm) ||
          artNorm.contains(leftNorm)) {
        song = right;
        hasSplit = true;
      }
    }
  }

  var songCore = song
      .replaceAll(_featParenRe, ' ')
      .replaceFirst(_featTailRe, '')
      .replaceAll(_multiSpaceRe, ' ')
      .trim();
  if (songCore.isEmpty) songCore = song;

  var artistCore = artist
      .replaceFirst(
        RegExp(
          r'\s*(?:,|&|/|x|×|ft\.?|feat\.?|featuring)\s+.*$',
          caseSensitive: false,
        ),
        '',
      )
      .trim();
  if (artistCore.isEmpty) artistCore = artist;

  final query = artist.isNotEmpty ? '$song $artist'.trim() : song;
  final fallbackQuery = artistCore.isNotEmpty
      ? '$songCore $artistCore'.trim()
      : songCore;

  final normKey = '${songCore.toLowerCase()}|${artistCore.toLowerCase()}';

  return CoverQueryParts(
    song: song,
    songCore: songCore,
    artist: artist,
    artistCore: artistCore,
    query: query,
    fallbackQuery: fallbackQuery,
    hasSplit: hasSplit,
    normKey: normKey,
  );
}

List<String> tokenizeForCoverMatch(String input) {
  final lower = input.toLowerCase();
  final matches = RegExp(r'[\p{L}\p{N}]+', unicode: true).allMatches(lower);
  final seen = <String>{};
  final tokens = <String>[];
  for (final m in matches) {
    final t = m.group(0)!;
    if (t.length == 1 && !RegExp(r'[0-9]').hasMatch(t)) continue;
    if (seen.add(t)) tokens.add(t);
  }
  return tokens;
}

double scoreCoverPair({
  required String expectedSong,
  required String expectedArtist,
  required String candTitle,
  required String candArtist,
  String candAlbum = '',
  bool isSingle = false,
  bool isCompilation = false,
}) {
  var candTitleCore = candTitle
      .replaceFirst(_featTailRe, '')
      .replaceAll(_featParenRe, '')
      .replaceAll(_multiSpaceRe, ' ')
      .trim();
  if (candTitleCore.isEmpty) candTitleCore = candTitle;

  final songTokens = tokenizeForCoverMatch(expectedSong);
  final artTokens = tokenizeForCoverMatch(expectedArtist);
  final candSongT = tokenizeForCoverMatch(candTitleCore);
  final candArtT = tokenizeForCoverMatch(candArtist);

  var score = 0.0;
  var songHitRatio = 0.0;
  var artHitRatio = 0.0;

  if (songTokens.isNotEmpty && candSongT.isNotEmpty) {
    final candSongSet = candSongT.toSet();
    final hits = songTokens.where(candSongSet.contains).length;
    songHitRatio = hits / songTokens.length;
    score += songHitRatio * 55.0;
    if (songHitRatio <= 0.0) {
      score -= 45.0;
    } else if (candTitleCore.toLowerCase() == expectedSong.trim().toLowerCase()) {
      score += 14.0;
    } else {
      final extraRatio =
          (candSongT.length - hits).clamp(0, 12) / math.max(1, candSongT.length);
      score -= extraRatio * 8.0;
    }
  }

  if (artTokens.isNotEmpty && candArtT.isNotEmpty) {
    final candArtSet = candArtT.toSet();
    final hits = artTokens.where(candArtSet.contains).length;
    artHitRatio = hits / artTokens.length;
    score += artHitRatio * 35.0;
    if (artHitRatio <= 0.0) {
      score -= 28.0;
    } else if (candArtist.trim().toLowerCase() ==
        expectedArtist.trim().toLowerCase()) {
      score += 8.0;
    }
  } else if (artTokens.isEmpty && songHitRatio >= 0.75) {
    score += 10.0;
  }

  if (isCompilation) score -= 9.0;
  if (isSingle && songHitRatio >= 0.7) score += 2.0;

  final albumLower = candAlbum.toLowerCase();
  if (albumLower.contains('karaoke') ||
      albumLower.contains('tribute') ||
      albumLower.contains('8-bit')) {
    score -= 22.0;
  }

  return score;
}

double scoreCoverCandidate({
  required CoverQueryParts meta,
  required String candTitle,
  required String candArtist,
  String candAlbum = '',
  bool isSingle = false,
  bool isCompilation = false,
}) {
  final primary = scoreCoverPair(
    expectedSong: meta.songCore,
    expectedArtist: meta.artistCore,
    candTitle: candTitle,
    candArtist: candArtist,
    candAlbum: candAlbum,
    isSingle: isSingle,
    isCompilation: isCompilation,
  );

  // If title came from "A - B" filename split, also check reversed ("Song - Artist")
  if (meta.hasSplit && meta.artistCore.isNotEmpty) {
    final swapped = scoreCoverPair(
      expectedSong: meta.artistCore,
      expectedArtist: meta.songCore,
      candTitle: candTitle,
      candArtist: candArtist,
      candAlbum: candAlbum,
      isSingle: isSingle,
      isCompilation: isCompilation,
    );
    return math.max(primary, swapped - 2.0);
  }
  return primary;
}

CoverCandidateHit? pickBestItunesCover(
  CoverQueryParts meta,
  Map<String, dynamic> decoded,
) {
  final results = decoded['results'];
  if (results is! List || results.isEmpty) return null;

  CoverCandidateHit? best;
  var bestScore = -999.0;
  final minAccept =
      (meta.artistCore.isNotEmpty || meta.artist.isNotEmpty) ? 38.0 : 28.0;

  for (final raw in results) {
    if (raw is! Map<String, dynamic>) continue;
    final artUrl =
        (raw['artworkUrl100'] ?? raw['artworkUrl60'] ?? '').toString().trim();
    if (artUrl.isEmpty) continue;

    final candTitle =
        (raw['trackName'] ?? raw['collectionName'] ?? '').toString().trim();
    final candArtist = (raw['artistName'] ?? '').toString().trim();
    final candAlbum = (raw['collectionName'] ?? '').toString().trim();
    final isSingle = candAlbum.toLowerCase().endsWith('- single');
    final isCompilation =
        (raw['collectionType'] ?? '').toString().toLowerCase() == 'compilation';

    final score = scoreCoverCandidate(
      meta: meta,
      candTitle: candTitle,
      candArtist: candArtist,
      candAlbum: candAlbum,
      isSingle: isSingle,
      isCompilation: isCompilation,
    );
    if (score > bestScore) {
      bestScore = score;
      final hiRes = artUrl.replaceFirst(
        RegExp(r'/\d+x\d+bb\.(jpg|png|webp)$', caseSensitive: false),
        '/1000x1000bb.jpg',
      );
      best = CoverCandidateHit(
        url: hiRes,
        source: 'itunes',
        matchedTitle: candTitle,
        matchedArtist: candArtist,
        score: double.parse(score.toStringAsFixed(1)),
      );
    }
  }

  if (best != null && best.score >= minAccept) return best;
  return null;
}

CoverCandidateHit? pickBestDeezerCover(
  CoverQueryParts meta,
  Map<String, dynamic> decoded,
) {
  final data = decoded['data'];
  if (data is! List || data.isEmpty) return null;

  CoverCandidateHit? best;
  var bestScore = -999.0;
  final minAccept =
      (meta.artistCore.isNotEmpty || meta.artist.isNotEmpty) ? 38.0 : 28.0;

  for (final raw in data) {
    if (raw is! Map<String, dynamic>) continue;
    final album = raw['album'];
    final artist = raw['artist'];
    if (album is! Map<String, dynamic>) continue;
    final artUrl =
        (album['cover_xl'] ?? album['cover_big'] ?? album['cover_medium'] ?? '')
            .toString()
            .trim();
    if (artUrl.isEmpty) continue;

    final candTitle = (raw['title'] ?? '').toString().trim();
    final candArtist =
        artist is Map<String, dynamic> ? (artist['name'] ?? '').toString().trim() : '';
    final candAlbum = (album['title'] ?? '').toString().trim();
    final recordType = (album['record_type'] ?? '').toString().toLowerCase();

    final score = scoreCoverCandidate(
      meta: meta,
      candTitle: candTitle,
      candArtist: candArtist,
      candAlbum: candAlbum,
      isSingle: recordType == 'single',
      isCompilation: recordType == 'compile',
    );
    if (score > bestScore) {
      bestScore = score;
      best = CoverCandidateHit(
        url: artUrl,
        source: 'deezer',
        matchedTitle: candTitle,
        matchedArtist: candArtist,
        score: double.parse(score.toStringAsFixed(1)),
      );
    }
  }

  if (best != null && best.score >= minAccept) return best;
  return null;
}

CoverCandidateHit? pickBestDeezerAlbumCover(
  CoverQueryParts meta,
  Map<String, dynamic> decoded,
) {
  final data = decoded['data'];
  if (data is! List || data.isEmpty) return null;

  CoverCandidateHit? best;
  var bestScore = -999.0;
  final minAccept =
      (meta.artistCore.isNotEmpty || meta.artist.isNotEmpty) ? 38.0 : 28.0;

  for (final raw in data) {
    if (raw is! Map<String, dynamic>) continue;
    final artUrl =
        (raw['cover_xl'] ?? raw['cover_big'] ?? raw['cover_medium'] ?? '')
            .toString()
            .trim();
    if (artUrl.isEmpty) continue;

    final candTitle = (raw['title'] ?? '').toString().trim();
    final artist = raw['artist'];
    final candArtist =
        artist is Map<String, dynamic> ? (artist['name'] ?? '').toString().trim() : '';
    final recordType = (raw['record_type'] ?? '').toString().toLowerCase();

    final score = scoreCoverCandidate(
      meta: meta,
      candTitle: candTitle,
      candArtist: candArtist,
      candAlbum: candTitle,
      isSingle: recordType == 'single',
      isCompilation: recordType == 'compile',
    );
    if (score > bestScore) {
      bestScore = score;
      best = CoverCandidateHit(
        url: artUrl,
        source: 'deezer-album',
        matchedTitle: candTitle,
        matchedArtist: candArtist,
        score: double.parse(score.toStringAsFixed(1)),
      );
    }
  }

  if (best != null && best.score >= minAccept) return best;
  return null;
}
