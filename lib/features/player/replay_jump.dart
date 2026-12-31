import '../../core/models/lyrics_document.dart';

/// Two distinct consecutive lines repeated in separate sections are a
/// better chorus cue than one repeated word or a run of identical lines.
Duration? repeatedSection(
    List<LyricLine> lines, Duration duration, int offsetMs) {
  final first = <(String, String), Duration>{};
  Duration? earliest;
  for (var i = 0; i + 1 < lines.length; i++) {
    final line = lines[i];
    final next = lines[i + 1];
    if (line.isInstrumental || next.isInstrumental) continue;
    final start = line.timestamp + Duration(milliseconds: offsetMs);
    final gap = next.timestamp - line.timestamp;
    if (start.inSeconds < 6 ||
        start + gap >= duration ||
        gap <= Duration.zero ||
        gap.inSeconds > 12) continue;
    final a = line.text.trim().toLowerCase();
    final b = next.text.trim().toLowerCase();
    if (a.isEmpty || b.isEmpty || a == b) continue;
    final previous = first.putIfAbsent((a, b), () => start);
    if ((start - previous).inSeconds >= 20 &&
        (earliest == null || previous < earliest)) {
      earliest = previous;
    }
  }
  return earliest;
}
