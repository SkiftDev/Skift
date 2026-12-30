import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

typedef WaveformSource = ({String path, int startMs, int lengthMs});
typedef WaveformColumn = ({double level, double bass, double treble});

/// Four bytes per time bin. Keep transients visible when zoomed out, while
/// retaining the contrast of the RMS envelope in heavily limited recordings.
class WaveformData {
  WaveformData(this.bytes) : assert(bytes.isNotEmpty && bytes.length % 4 == 0);
  final Uint8List bytes;
  int get count => bytes.length ~/ 4;

  WaveformColumn column(double start, double end) {
    final first = (start * count).floor().clamp(0, count - 1);
    final last = (end * count).ceil().clamp(first + 1, count);
    var peak = 0, energy = 0, bass = 0, treble = 0;
    for (var i = first * 4; i < last * 4; i += 4) {
      peak = math.max(peak, bytes[i]);
      final power = bytes[i + 1] * bytes[i + 1];
      energy += power;
      bass += bytes[i + 2] * power;
      treble += bytes[i + 3] * power;
    }
    final rms = math.sqrt(energy / (last - first)) / 255;
    return (
      level: math.sqrt(.18 * peak / 255 + .82 * rms),
      bass: energy > 0 ? bass / energy / 255 : 0.0,
      treble: energy > 0 ? treble / energy / 255 : 0.0,
    );
  }
}

class WaveformScan {
  WaveformScan({this.directory = getTemporaryDirectory});
  final Future<Directory> Function() directory;
  static const channel = MethodChannel('com.skift.app/waveform');
  static int _sequence = 0;
  final _job = ++_sequence;
  bool _cancelled = false;
  bool _running = false;

  void cancel() {
    _cancelled = true;
    if (_running) {
      unawaited(
        channel.invokeMethod<void>('cancel', {'job': _job}).catchError((_) {}),
      );
    }
  }

  Future<File?> _file(WaveformSource source) async {
    try {
      final path = source.path;
      String? revision;
      if (path.startsWith('content://')) {
        revision = await channel
            .invokeMethod<String>('revision', {'job': _job, 'path': path});
      } else {
        final stat = await File(path).stat();
        if (stat.type != FileSystemEntityType.file) return null;
        revision = '${stat.size}-${stat.modified.microsecondsSinceEpoch}';
      }
      if (revision == null || revision.isEmpty) return null;
      final key = sha256.convert(
        utf8.encode(
          jsonEncode([
            path,
            revision,
            source.startMs,
            source.lengthMs,
          ]),
        ),
      );
      final dir = Directory('${(await directory()).path}/waveforms-v1');
      await dir.create(recursive: true);
      return File('${dir.path}/$key.bins');
    } on Exception {
      return null;
    }
  }

  Future<WaveformData?> load(
    WaveformSource source, {
    required bool persist,
  }) async {
    if (_cancelled ||
        source.lengthMs < 1 ||
        source.lengthMs > 7200000 ||
        source.startMs < 0 ||
        source.path.isEmpty) {
      return null;
    }
    final bins = (source.lengthMs ~/ 40).clamp(1, 8192);
    final file = persist ? await _file(source) : null;
    if (file != null) {
      try {
        if (await file.length() == bins * 4) {
          final data = await file.readAsBytes();
          if (data.length == bins * 4) return WaveformData(data);
        }
      } on FileSystemException {
        // Cache miss or eviction.
      }
    }
    if (_cancelled) return null;
    _running = true;
    try {
      final bytes = await channel.invokeMethod<Uint8List>('analyze', {
        'job': _job,
        'path': source.path,
        'startMs': source.startMs,
        'lengthMs': source.lengthMs,
        'bins': bins,
      }).timeout(
        const Duration(seconds: 65),
        onTimeout: () {
          cancel();
          return null;
        },
      );
      if (_cancelled || bytes == null || bytes.length != bins * 4) return null;
      if (file != null) await _save(file, bytes);
      return WaveformData(bytes);
    } on Exception {
      return null;
    } finally {
      _running = false;
    }
  }

  // 128 overviews at most, about 4 MiB at full resolution. Never persist PCM.
  Future<void> _save(File file, Uint8List data) async {
    final temp = File('${file.path}.$_job.tmp');
    try {
      await temp.writeAsBytes(data);
      await temp.rename(file.path);
      final entries = <(DateTime, File)>[];
      await for (final item in file.parent.list(followLinks: false)) {
        if (item is File && item.path.endsWith('.bins')) {
          entries.add((await item.lastModified(), item));
        }
      }
      if (entries.length <= 128) return;
      entries.sort((a, b) => b.$1.compareTo(a.$1));
      for (final entry in entries.skip(128)) {
        await entry.$2.delete();
      }
    } on FileSystemException {
      try {
        if (await temp.exists()) await temp.delete();
      } on FileSystemException {
        // OS-managed cache may have been removed.
      }
    }
  }
}
