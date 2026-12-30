import 'lyrics_document.dart';

/// One searchable line in a specific cut. Saved IDs contain no lyric text.
class LyricCue {
  LyricCue._(
    this.id,
    this.text,
    this.translation,
    this.reading,
    this.startMs,
    this.endMs,
  );
  final String id;
  final String text;
  final String translation;
  final String reading;
  final int? startMs;
  final int? endMs;

  late final String _index = '$text\n$translation\n$reading'.toLowerCase();
  bool matches(String query) => _index.contains(query.trim().toLowerCase());

  static List<LyricCue> prepare(
    LyricsDocument doc, {
    int variant = 0,
    int? offsetMs,
    int durationMs = 0,
  }) {
    final cut = variant.clamp(0, doc.alternates.length);
    final lines =
        cut == 0 ? doc.syncedLines : doc.alternates[cut - 1].syncedLines;
    final offset = offsetMs ?? doc.offsetMs;
    final cues = <LyricCue>[];
    String reading(String text) {
      if (!LyricsDocument.hasNonLatinScript(text)) return '';
      final value = LyricsDocument.romanizeText(text);
      return value == text ? '' : value;
    }

    for (final (i, line) in lines.indexed) {
      if (line.isInstrumental || line.text.trim().isEmpty) continue;
      final ms = line.timestamp.inMilliseconds;
      final adjusted = ms + offset;
      final start = adjusted.clamp(0, 86400000);
      var next = i + 1;
      while (next < lines.length && lines[next].timestamp <= line.timestamp) {
        next++;
      }
      final boundary = next < lines.length
          ? lines[next].timestamp.inMilliseconds + offset
          : line.endTime != null
              ? line.endTime!.inMilliseconds + offset
              : durationMs;
      final end =
          durationMs > 0 && boundary > durationMs ? durationMs : boundary;
      final valid = (durationMs <= 0 || start < durationMs) &&
          (boundary > 0 || next == lines.length && line.endTime == null);
      cues.add(
        LyricCue._(
          's.$cut.$ms.$i',
          line.text.trim(),
          line.translation.trim(),
          line.romanized.isEmpty ? reading(line.text) : line.romanized,
          valid ? start : null,
          valid && end > start ? end : null,
        ),
      );
    }
    if (cues.isEmpty) {
      for (final (i, raw) in doc.plainLyrics.split('\n').indexed) {
        final line = raw.trim();
        if (line.isNotEmpty) {
          cues.add(LyricCue._('p.$i', line, '', reading(line), null, null));
        }
      }
    }
    return cues;
  }
}

class PracticeRange {
  const PracticeRange._(this.first, this.last, this.start, this.end);
  final int first;
  final int last;
  final Duration start;
  final Duration end;

  static PracticeRange? select(List<LyricCue> cues, int a, int b) {
    final first = a < b ? a : b;
    final last = a < b ? b : a;
    final start = cues[first].startMs;
    final end = cues[last].endMs;
    if (start == null || end == null || end - start < 600) return null;
    return PracticeRange._(
      first,
      last,
      Duration(milliseconds: start),
      Duration(milliseconds: end),
    );
  }
}
