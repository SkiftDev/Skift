/// Individual word/syllable timing from BetterLyrics / LyricsPlus v2.
class LyricWord {
  const LyricWord({
    required this.start,
    required this.end,
    required this.text,
  });

  final Duration start;
  final Duration end;
  final String text;

  factory LyricWord.fromJson(Map<String, dynamic> json) {
    final sSec = (json['start'] is num) ? (json['start'] as num).toDouble() : 0.0;
    final eSec = (json['end'] is num) ? (json['end'] as num).toDouble() : sSec;
    return LyricWord(
      start: Duration(milliseconds: (sSec * 1000).round().clamp(0, 86400000)),
      end: Duration(milliseconds: (eSec * 1000).round().clamp(0, 86400000)),
      text: (json['text'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toCacheJson() => <String, dynamic>{
        's': start.inMilliseconds,
        'e': end.inMilliseconds,
        't': text,
      };

  factory LyricWord.fromCacheJson(Map<String, dynamic> json) {
    final sMs = (json['s'] is num) ? (json['s'] as num).round() : 0;
    final eMs = (json['e'] is num) ? (json['e'] as num).round() : sMs;
    return LyricWord(
      start: Duration(milliseconds: sMs.clamp(0, 86400000)),
      end: Duration(milliseconds: eMs.clamp(0, 86400000)),
      text: (json['t'] ?? '').toString(),
    );
  }
}

/// Timed lyric cue parsed from `.lrc` or BetterLyrics / LyricsPlus word-sync.
class LyricLine {
  const LyricLine({
    required this.timestamp,
    required this.text,
    this.endTime,
    this.words = const [],
    this.romanized = '',
    this.translation = '',
    this.isInstrumental = false,
  });

  final Duration timestamp;
  final Duration? endTime;
  final String text;
  final List<LyricWord> words;
  final String romanized;
  final String translation;
  final bool isInstrumental;

  bool get hasWords => words.isNotEmpty;

  LyricLine copyWith({
    Duration? timestamp,
    Duration? endTime,
    String? text,
    List<LyricWord>? words,
    String? romanized,
    String? translation,
    bool? isInstrumental,
  }) {
    return LyricLine(
      timestamp: timestamp ?? this.timestamp,
      endTime: endTime ?? this.endTime,
      text: text ?? this.text,
      words: words ?? this.words,
      romanized: romanized ?? this.romanized,
      translation: translation ?? this.translation,
      isInstrumental: isInstrumental ?? this.isInstrumental,
    );
  }

  Map<String, dynamic> toCacheJson() => <String, dynamic>{
        'ms': timestamp.inMilliseconds,
        if (endTime != null) 'end': endTime!.inMilliseconds,
        't': text,
        if (words.isNotEmpty)
          'w': words.map((w) => w.toCacheJson()).toList(growable: false),
        if (romanized.isNotEmpty) 'r': romanized,
        if (translation.isNotEmpty) 'tr': translation,
        if (isInstrumental) 'i': true,
      };

  factory LyricLine.fromCacheJson(Map<String, dynamic> json) {
    final rawWords = json['w'];
    final words = <LyricWord>[];
    if (rawWords is List) {
      for (final w in rawWords) {
        if (w is Map<String, dynamic>) {
          words.add(LyricWord.fromCacheJson(w));
        }
      }
    }
    return LyricLine(
      timestamp: Duration(
        milliseconds:
            ((json['ms'] is num) ? (json['ms'] as num).round() : 0)
                .clamp(0, 86400000),
      ),
      endTime: (json['end'] is num)
          ? Duration(milliseconds: (json['end'] as num).round().clamp(0, 86400000))
          : null,
      text: (json['t'] ?? '').toString(),
      words: words,
      romanized: (json['r'] ?? '').toString(),
      translation: (json['tr'] ?? '').toString(),
      isInstrumental: json['i'] == true,
    );
  }
}

/// Alternate synced `.lrc` cut (different duration/intro timing) from multi-provider search.
class LyricsAlternate {
  const LyricsAlternate({
    required this.provider,
    required this.durationSec,
    required this.syncedLines,
    this.firstTimeSec,
  });

  final String provider;
  final double durationSec;
  final List<LyricLine> syncedLines;
  final double? firstTimeSec;

  Map<String, dynamic> toCacheJson() => <String, dynamic>{
        'p': provider,
        'd': durationSec,
        if (firstTimeSec != null) 'f': firstTimeSec,
        'l': syncedLines.map((l) => l.toCacheJson()).toList(growable: false),
      };

  factory LyricsAlternate.fromCacheJson(Map<String, dynamic> json) {
    final rawLines = json['l'];
    final lines = <LyricLine>[];
    if (rawLines is List) {
      for (final l in rawLines) {
        if (l is Map<String, dynamic>) {
          lines.add(LyricLine.fromCacheJson(l));
        }
      }
    }
    return LyricsAlternate(
      provider: (json['p'] ?? 'lrc').toString(),
      durationSec: (json['d'] is num) ? (json['d'] as num).toDouble() : 0.0,
      firstTimeSec: (json['f'] is num) ? (json['f'] as num).toDouble() : null,
      syncedLines: lines,
    );
  }
}

class LyricsDocument {
  const LyricsDocument({
    required this.found,
    required this.source,
    required this.syncedLines,
    required this.plainLyrics,
    this.offsetMs = 0,
    this.attribution = '',
    this.instrumental = false,
    this.matchedArtist = '',
    this.matchedTrack = '',
    this.matchedDurationSec = 0.0,
    this.alternates = const [],
    this.providersChecked = const [],
  });

  const LyricsDocument.empty({
    this.instrumental = false,
    this.providersChecked = const [],
  })  : found = false,
        source = 'none',
        syncedLines = const [],
        plainLyrics = '',
        offsetMs = 0,
        attribution = '',
        matchedArtist = '',
        matchedTrack = '',
        matchedDurationSec = 0.0,
        alternates = const [];

  final bool found;
  final String source;
  final List<LyricLine> syncedLines;
  final String plainLyrics;
  final int offsetMs;
  final String attribution;
  final bool instrumental;
  final String matchedArtist;
  final String matchedTrack;
  final double matchedDurationSec;
  final List<LyricsAlternate> alternates;
  final List<String> providersChecked;

  bool get hasSynced =>
      syncedLines.any((line) => !line.isInstrumental && line.text.trim().isNotEmpty);

  bool get hasPlain => plainLyrics.trim().isNotEmpty;

  bool get hasWordSync => syncedLines.any((line) => line.hasWords);

  bool get hasNonLatinContent {
    if (syncedLines.isNotEmpty) {
      for (final line in syncedLines) {
        if (line.romanized.isNotEmpty || hasNonLatinScript(line.text)) {
          return true;
        }
      }
    }
    return hasNonLatinScript(plainLyrics);
  }

  /// Display-friendly badge mirroring Skift Web `formatSyncedBadge`.
  String get formattedSyncedBadge {
    final src = source.toLowerCase();
    if (src == 'betterlyrics') {
      return hasWordSync ? 'BETTERLYRICS · WORD-SYNC' : 'BETTERLYRICS · SYNCED';
    }
    if (src == 'lyricsplus') {
      return hasWordSync ? 'BETTERLYRICS · WORD-SYNC' : 'LYRICSPLUS · SYNCED';
    }
    if (src == 'lrclib' && hasWordSync) {
      return 'LRCLIB · WORD-SYNC';
    }
    if (src == 'local_lrc') return 'LOCAL .LRC · SYNCED';
    return '${source.toUpperCase()} · SYNCED';
  }

  /// Display-friendly badge mirroring Skift Web `formatPlainBadge`.
  String get formattedPlainBadge {
    final src = source.toLowerCase();
    if (src == 'ytmusic') return 'YOUTUBE MUSIC · LYRICS';
    if (src == 'lyricsovh') return 'LYRICS.OVH · TEXT';
    return '${source.toUpperCase()} · LYRICS';
  }

  /// Returns the active lyric index for [position] in O(log N) time.
  ///
  /// Matches Skift Web `lyrics-engine.js`:
  /// - Positive [overrideOffsetMs] delays lyrics (when lyrics appear too early);
  /// - Negative [overrideOffsetMs] advances lyrics (when lyrics appear late);
  /// - Includes +30ms render-frame lead compensation.
  int activeIndexAt(Duration position, {int? overrideOffsetMs}) {
    final effectiveOffset = overrideOffsetMs ?? offsetMs;
    final effectiveMs = position.inMilliseconds - effectiveOffset + 30;
    return activeIndexForLines(syncedLines, effectiveMs);
  }

  /// Binary-search lookup over sorted [lines] for a precomputed [effectiveMs].
  static int activeIndexForLines(List<LyricLine> lines, int effectiveMs) {
    if (lines.isEmpty) return -1;
    if (lines.first.timestamp.inMilliseconds > effectiveMs) return -1;
    var lo = 0;
    var hi = lines.length - 1;
    var active = 0;
    while (lo <= hi) {
      final mid = (lo + hi) >>> 1;
      if (lines[mid].timestamp.inMilliseconds <= effectiveMs) {
        active = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return active;
  }

  /// Compact lossless cache serialization (avoids re-parsing `.lrc` on disk hit).
  Map<String, dynamic> toCacheJson() => <String, dynamic>{
        'v': 2,
        'cachedAtMs': DateTime.now().millisecondsSinceEpoch,
        'found': found,
        'source': source,
        'syncedLines':
            syncedLines.map((l) => l.toCacheJson()).toList(growable: false),
        'plainLyrics': plainLyrics,
        if (offsetMs != 0) 'offsetMs': offsetMs,
        if (attribution.isNotEmpty) 'attribution': attribution,
        if (instrumental) 'instrumental': true,
        if (matchedArtist.isNotEmpty) 'matchedArtist': matchedArtist,
        if (matchedTrack.isNotEmpty) 'matchedTrack': matchedTrack,
        if (matchedDurationSec > 0) 'matchedDurationSec': matchedDurationSec,
        if (alternates.isNotEmpty)
          'alternates':
              alternates.map((a) => a.toCacheJson()).toList(growable: false),
        if (providersChecked.isNotEmpty) 'providersChecked': providersChecked,
      };

  factory LyricsDocument.fromCacheJson(Map<String, dynamic> json) {
    final rawLines = json['syncedLines'];
    final lines = <LyricLine>[];
    if (rawLines is List) {
      for (final l in rawLines) {
        if (l is Map<String, dynamic>) {
          lines.add(LyricLine.fromCacheJson(l));
        }
      }
    }
    final rawAlts = json['alternates'];
    final alts = <LyricsAlternate>[];
    if (rawAlts is List) {
      for (final a in rawAlts) {
        if (a is Map<String, dynamic>) {
          alts.add(LyricsAlternate.fromCacheJson(a));
        }
      }
    }
    final rawChecked = json['providersChecked'];
    final checked = <String>[];
    if (rawChecked is List) {
      for (final p in rawChecked) {
        final s = p.toString();
        if (s.isNotEmpty) checked.add(s);
      }
    }
    return LyricsDocument(
      found: json['found'] == true,
      source: (json['source'] ?? 'none').toString(),
      syncedLines: lines,
      plainLyrics: (json['plainLyrics'] ?? '').toString(),
      offsetMs: (json['offsetMs'] is num) ? (json['offsetMs'] as num).round() : 0,
      attribution: (json['attribution'] ?? '').toString(),
      instrumental: json['instrumental'] == true,
      matchedArtist: (json['matchedArtist'] ?? '').toString(),
      matchedTrack: (json['matchedTrack'] ?? '').toString(),
      matchedDurationSec: (json['matchedDurationSec'] is num)
          ? (json['matchedDurationSec'] as num).toDouble()
          : 0.0,
      alternates: alts,
      providersChecked: checked,
    );
  }

  LyricsDocument copyWith({
    bool? found,
    String? source,
    List<LyricLine>? syncedLines,
    String? plainLyrics,
    int? offsetMs,
    String? attribution,
    bool? instrumental,
    String? matchedArtist,
    String? matchedTrack,
    double? matchedDurationSec,
    List<LyricsAlternate>? alternates,
    List<String>? providersChecked,
  }) {
    return LyricsDocument(
      found: found ?? this.found,
      source: source ?? this.source,
      syncedLines: syncedLines ?? this.syncedLines,
      plainLyrics: plainLyrics ?? this.plainLyrics,
      offsetMs: offsetMs ?? this.offsetMs,
      attribution: attribution ?? this.attribution,
      instrumental: instrumental ?? this.instrumental,
      matchedArtist: matchedArtist ?? this.matchedArtist,
      matchedTrack: matchedTrack ?? this.matchedTrack,
      matchedDurationSec: matchedDurationSec ?? this.matchedDurationSec,
      alternates: alternates ?? this.alternates,
      providersChecked: providersChecked ?? this.providersChecked,
    );
  }

  factory LyricsDocument.fromJson(Map<String, dynamic> json) {
    final syncedRaw = (json['syncedLyrics'] ?? '').toString();
    final plainRaw = (json['plainLyrics'] ?? '').toString().trim();
    final artist = (json['matchedArtist'] ?? '').toString();
    final track = (json['matchedTrack'] ?? '').toString();
    var parsed = parseLrc(syncedRaw, artist: artist, track: track);

    // Attach optional BetterLyrics / LyricsPlus word-sync timing by timestamp proximity
    final wsRaw = json['wordSync'];
    if (wsRaw is List && wsRaw.isNotEmpty && parsed.isNotEmpty) {
      parsed = attachWordSync(parsed, wsRaw);
    }

    final derivedPlain =
        plainRaw.isNotEmpty ? plainRaw : lrcToPlain(syncedRaw);
    final found = json['found'] == true ||
        parsed.any((l) => !l.isInstrumental) ||
        derivedPlain.isNotEmpty;

    final alts = <LyricsAlternate>[];
    final rawAlts = json['alternates'];
    if (rawAlts is List) {
      for (final a in rawAlts) {
        if (a is! Map<String, dynamic>) continue;
        final altLrc = (a['syncedLyrics'] ?? '').toString();
        final altLines = parseLrc(altLrc, artist: artist, track: track);
        if (altLines.length < 4) continue;
        alts.add(
          LyricsAlternate(
            provider: (a['provider'] ?? 'lrc').toString(),
            durationSec:
                (a['duration'] is num) ? (a['duration'] as num).toDouble() : 0.0,
            firstTimeSec: (a['firstTime'] is num)
                ? (a['firstTime'] as num).toDouble()
                : null,
            syncedLines: altLines,
          ),
        );
      }
    }

    return LyricsDocument(
      found: found,
      source: (json['source'] ?? 'lrclib').toString(),
      syncedLines: parsed,
      plainLyrics: derivedPlain,
      offsetMs:
          (json['offsetMs'] is num) ? (json['offsetMs'] as num).round() : 0,
      attribution: (json['attribution'] ?? '').toString().trim(),
      instrumental: json['instrumental'] == true,
      matchedArtist: artist,
      matchedTrack: track,
      matchedDurationSec: (json['matchedDuration'] is num)
          ? (json['matchedDuration'] as num).toDouble()
          : 0.0,
      alternates: alts,
    );
  }

  /// Attaches BetterLyrics / LyricsPlus / LRCLIB word-level timing onto parsed
  /// LRC lines using timestamp proximity + text disambiguation so rapid lines
  /// never steal or duplicate each other's word arrays.
  static List<LyricLine> attachWordSync(
    List<LyricLine> lines,
    List<dynamic> wordSyncRaw,
  ) {
    final entries = <Map<String, dynamic>>[];
    for (final item in wordSyncRaw) {
      if (item is Map<String, dynamic>) entries.add(item);
    }
    if (entries.isEmpty) return lines;

    String normKey(String s) =>
        s.toLowerCase().replaceAll(_nonWordRe, '').trim();

    final entryNorms = entries
        .map((e) => normKey((e['text'] ?? '').toString()))
        .toList(growable: false);
    final used = List<bool>.filled(entries.length, false);

    return lines.map((line) {
      if (line.isInstrumental) return line;
      final lineSec = line.timestamp.inMilliseconds / 1000.0;
      final lineNorm = normKey(line.text);

      var bestIdx = -1;
      var bestCost = 0.45;
      for (var i = 0; i < entries.length; i++) {
        if (used[i]) continue;
        final entry = entries[i];
        final t =
            (entry['time'] is num) ? (entry['time'] as num).toDouble() : -99.0;
        final diff = (t - lineSec).abs();
        if (diff >= 0.45) continue;

        // Slightly penalize text mismatch when multiple entries sit inside the
        // 450ms window (e.g. rapid rap lines or overlapping chorus cues).
        final eNorm = entryNorms[i];
        final textMatches =
            lineNorm.isEmpty || eNorm.isEmpty || lineNorm == eNorm ||
            lineNorm.contains(eNorm) || eNorm.contains(lineNorm);
        final cost = diff + (textMatches ? 0.0 : 0.20);
        if (cost < bestCost) {
          bestCost = cost;
          bestIdx = i;
        }
      }
      if (bestIdx < 0) return line;
      used[bestIdx] = true;
      final best = entries[bestIdx];

      final rawWords = best['words'];
      final words = <LyricWord>[];
      if (rawWords is List) {
        for (final w in rawWords) {
          if (w is Map<String, dynamic>) {
            words.add(LyricWord.fromJson(w));
          }
        }
      }
      final endSec =
          (best['end'] is num) ? (best['end'] as num).toDouble() : null;
      final endDuration = endSec != null
          ? Duration(milliseconds: (endSec * 1000).round().clamp(0, 86400000))
          : null;

      // Normalize any word whose end <= start using the next word's start or line end.
      if (words.isNotEmpty) {
        for (var i = 0; i < words.length; i++) {
          final w = words[i];
          if (w.end <= w.start) {
            final nextStart = (i + 1 < words.length)
                ? words[i + 1].start
                : (endDuration ?? (w.start + const Duration(milliseconds: 220)));
            final fixedEnd = nextStart > w.start
                ? nextStart
                : (w.start + const Duration(milliseconds: 140));
            words[i] = LyricWord(start: w.start, end: fixedEnd, text: w.text);
          }
        }
      }

      // Preserve exact millisecond cue start from wordSync when it only differs
      // from the LRC tag by centisecond rounding (<= 25ms).
      final exactStartSec =
          (best['time'] is num) ? (best['time'] as num).toDouble() : null;
      final refinedTimestamp = (exactStartSec != null &&
              (exactStartSec - lineSec).abs() <= 0.025)
          ? Duration(
              milliseconds: (exactStartSec * 1000).round().clamp(0, 86400000),
            )
          : line.timestamp;

      return line.copyWith(
        timestamp: refinedTimestamp,
        words: words,
        endTime: endDuration,
        romanized: (best['roman'] ?? '').toString().trim(),
        translation: (best['trans'] ?? '').toString().trim(),
      );
    }).toList();
  }

  /// Pure `.lrc` parser ported from Skift Web (`lyrics_sanitize_and_analyze_lrc`
  /// + `lyrics-engine.js parseLrc`):
  /// - Supports `[mm:ss.xx]`, `[mm:ss.xxx]`, `[mm:ss:xxx]`, and multi-timestamp lines
  /// - Applies standard `[offset:±ms]` LRC header tag
  /// - Decodes HTML entities and strips credit/watermark/opening-banner lines
  /// - Preserves instrumental breaks (`♪`) after the first sung lyric
  static final RegExp _headerOffsetRe =
      RegExp(r'^\s*\[offset:\s*([+-]?\d+)\s*\]', caseSensitive: false);
  static final RegExp _tagRe = RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]');
  static final RegExp _lineSplitRe = RegExp(r'\r?\n');
  static final RegExp _multiSpaceRe = RegExp(r'\s{2,}');
  static final RegExp _anySpaceRe = RegExp(r'\s+');
  static final RegExp _lrcMetaRe = RegExp(
    r'^\s*\[(?:ar|ti|al|by|offset|re|ve|length):',
    caseSensitive: false,
  );
  static final RegExp _cjkSpreadRe =
      RegExp(r'([\u4E00-\u9FFF\u3040-\u309F\u30A0-\u30FF\uAC00-\uD7AF])');
  static final RegExp _nonWordRe = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
  static final RegExp _asciiLowerStartRe = RegExp(r'^[a-z]');

  static List<LyricLine> parseLrc(
    String raw, {
    String artist = '',
    String track = '',
  }) {
    if (raw.trim().isEmpty) return const [];
    final titleArtistTokens = tokenizeForMatching('$artist $track');

    var headerOffsetMs = 0;
    final rawEntries = <({int ms, String text})>[];

    for (final rawLine in raw.split(_lineSplitRe)) {
      final offMatch = _headerOffsetRe.firstMatch(rawLine);
      if (offMatch != null) {
        headerOffsetMs = int.tryParse(offMatch.group(1) ?? '0') ?? 0;
        continue;
      }
      final matches = _tagRe.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;

      final text = decodeHtmlEntities(rawLine.replaceAll(_tagRe, ''))
          .replaceAll(_multiSpaceRe, ' ')
          .trim();

      for (final match in matches) {
        final minutes = int.tryParse(match.group(1) ?? '0') ?? 0;
        final seconds = int.tryParse(match.group(2) ?? '0') ?? 0;
        final fracRaw = match.group(3) ?? '';
        final millis = switch (fracRaw.length) {
          0 => 0,
          1 => (int.tryParse(fracRaw) ?? 0) * 100,
          2 => (int.tryParse(fracRaw) ?? 0) * 10,
          _ => int.tryParse(fracRaw.substring(0, 3)) ?? 0,
        };
        final rawMs = (minutes * 60 + seconds) * 1000 + millis;
        final adjMs = (rawMs - headerOffsetMs).clamp(0, 86400000);
        if (isCreditOrBannerLine(text, adjMs / 1000.0, titleArtistTokens)) {
          continue;
        }
        rawEntries.add((ms: adjMs, text: text));
      }
    }

    if (rawEntries.isEmpty) return const [];
    rawEntries.sort((a, b) => a.ms.compareTo(b.ms));

    final result = <LyricLine>[];
    var seenFirstSung = false;
    var prevSig = '';

    for (final entry in rawEntries) {
      final txt = entry.text;
      final isInst =
          txt.isEmpty || txt == '♪' || txt == '//' || txt == '~' || txt == '…';
      if (!seenFirstSung && isInst) continue;

      final cleanTxt = isInst ? '♪' : txt;
      final sig = '${entry.ms ~/ 10}|${cleanTxt.toLowerCase()}';
      if (sig == prevSig) continue;
      prevSig = sig;

      if (!isInst) seenFirstSung = true;
      result.add(
        LyricLine(
          timestamp: Duration(milliseconds: entry.ms),
          text: cleanTxt,
          isInstrumental: isInst,
        ),
      );
    }

    return result;
  }

  /// Converts synced `.lrc` text to clean plain-text lyrics (mirrors `stripLrcToPlain`).
  static String lrcToPlain(String syncedLrc) {
    if (syncedLrc.trim().isEmpty) return '';
    final out = <String>[];
    var blankStreak = 0;

    for (final line in syncedLrc.split(_lineSplitRe)) {
      if (_lrcMetaRe.hasMatch(line)) continue;
      final text = decodeHtmlEntities(line.replaceAll(_tagRe, '')).trim();
      if (text.isEmpty || text == '♪' || text == '//' || text == '~') {
        if (out.isNotEmpty && blankStreak == 0) {
          out.add('');
          blankStreak = 1;
        }
        continue;
      }
      if (isCreditOrBannerLine(text, 99.0, const [])) continue;
      blankStreak = 0;
      out.add(text);
    }
    while (out.isNotEmpty && out.last.isEmpty) {
      out.removeLast();
    }
    return out.join('\n');
  }

  /// Cleans plain-text lyrics returned by Lyrics.ovh / YTM / LRCLIB.
  static String sanitizePlainLyrics(
    String raw, {
    String artist = '',
    String track = '',
  }) {
    if (raw.trim().isEmpty) return '';
    final text = decodeHtmlEntities(raw)
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final titleArtistTokens = tokenizeForMatching('$artist $track');
    final ovhHeaderRe = RegExp(
      r'^(?:Paroles de la chanson|Lyrics?\s+for)\s+.+$',
      caseSensitive: false,
    );
    final lines = text.split('\n');
    final out = <String>[];
    var blankStreak = 0;

    for (var i = 0; i < lines.length; i++) {
      final t = lines[i].trim();
      if (i == 0 && ovhHeaderRe.hasMatch(t)) continue;
      if (t.isEmpty) {
        if (out.isNotEmpty && blankStreak == 0) {
          out.add('');
          blankStreak = 1;
        }
        continue;
      }
      if (isCreditOrBannerLine(t, i < 2 ? 1.0 : 99.0, titleArtistTokens)) {
        continue;
      }
      blankStreak = 0;
      out.add(t);
    }
    while (out.isNotEmpty && out.last.isEmpty) {
      out.removeLast();
    }
    return out.join('\n');
  }

  static String decodeHtmlEntities(String input) {
    if (!input.contains('&')) return input;
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('\u00A0', ' ');
  }

  static final RegExp _creditPrefixRe = RegExp(
    r'^(?:作词|作詞|作曲|编曲|編曲|制作人|製作人|混音|母带|母帶|录音|錄音|和声|和聲|吉他|贝斯|鼓|弦乐|统筹|监制|出品|发行|词|詞|曲|演唱|原唱|翻唱|后期|文案|海报|美工|OP|SP|Written\s*by|Produced\s*by|Composed\s*by|Lyrics?\s*by|Arranged\s*by|Mixed\s*by|Mastered\s*by|Performed\s*by|Vocals?\s*by|Synced\s*by|LRC\s*by|Subtitles?\s*by|Edited\s*by|Uploaded\s*by)\s*[:：\-]',
    caseSensitive: false,
    unicode: true,
  );
  static final RegExp _watermarkRe = RegExp(
    r'(?:www\.|https?://|\.com\b|lrc(?:lib|cx)|qq\s*[:：]\s*\d{5,})',
    caseSensitive: false,
    unicode: true,
  );

  static bool isCreditOrBannerLine(
    String text,
    double timeSec,
    List<String> titleArtistTokens,
  ) {
    final trim = text.trim();
    if (trim.isEmpty) return false;
    if (_creditPrefixRe.hasMatch(trim)) return true;
    if (_watermarkRe.hasMatch(trim)) return true;

    // Strip opening "[00:00.60] Artist - Song Title" banner lines within first 4.5s
    if (timeSec <= 4.5 && titleArtistTokens.isNotEmpty) {
      if (trim.contains(' - ') ||
          trim.contains('—') ||
          trim.contains('–') ||
          trim.contains('《')) {
        final lineTokens = tokenizeForMatching(trim);
        if (lineTokens.isNotEmpty &&
            lineTokens.length <= titleArtistTokens.length + 2) {
          final targetSet = titleArtistTokens.toSet();
          final hits = lineTokens.where(targetSet.contains).length;
          if (hits / lineTokens.length >= 0.75) {
            return true;
          }
        }
      }
    }
    return false;
  }

  static const Map<String, String> _tradToSimp = {
    '農': '农', '軒': '轩', '愛': '爱', '戀': '恋', '夢': '梦',
    '風': '风', '雲': '云', '電': '电', '樂': '乐', '聲': '声',
    '聽': '听', '說': '说', '語': '语', '讓': '让', '時': '时',
    '間': '间', '開': '开', '關': '关', '點': '点', '後': '后',
    '裡': '里', '過': '过', '還': '还', '這': '这', '個': '个',
    '們': '们', '來': '来', '對': '对', '會': '会', '長': '长',
  };

  static const Set<String> _stopWords = {
    'the', 'a', 'an', 'and', 'or', 'of', 'feat', 'ft', 'featuring',
    'with', 'x', 'pt', 'part',
  };

  /// Cross-script tokenizer (Western + CJK + Hangul) ported from `lyrics_tokenize`.
  static List<String> tokenizeForMatching(String input) {
    var s = input.toLowerCase();
    final buf = StringBuffer();
    for (final rune in s.runes) {
      final ch = String.fromCharCode(rune);
      buf.write(_tradToSimp[ch] ?? ch);
    }
    s = buf.toString();
    s = s.replaceAllMapped(
      _cjkSpreadRe,
      (m) => ' ${m.group(1)} ',
    );
    s = s.replaceAll(_nonWordRe, ' ');
    final seen = <String>{};
    final out = <String>[];
    for (final w in s.trim().split(' ')) {
      if (w.isEmpty || _stopWords.contains(w)) continue;
      if (seen.add(w)) out.add(w);
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // Offline deterministic Romanization ported directly from `lyrics-engine.js`
  // (Hangul -> Revised Romanization, Japanese Kana -> Hepburn, Cyrillic, Greek)
  // ---------------------------------------------------------------------------

  static const List<String> _hangulLead = [
    'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp',
    's', 'ss', '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h',
  ];
  static const List<String> _hangulVowel = [
    'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae',
    'oe', 'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
  ];
  static const List<String> _hangulTail = [
    '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'l', 'l', 'l', 'l', 'l',
    'l', 'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't', 'k', 't', 'p', 't',
  ];

  static const Map<String, String> _kanaMap = {
    'きゃ': 'kya', 'きゅ': 'kyu', 'きょ': 'kyo', 'しゃ': 'sha', 'しゅ': 'shu',
    'しょ': 'sho', 'ちゃ': 'cha', 'ちゅ': 'chu', 'ちょ': 'cho', 'にゃ': 'nya',
    'にゅ': 'nyu', 'にょ': 'nyo', 'ひゃ': 'hya', 'ひゅ': 'hyu', 'ひょ': 'hyo',
    'みゃ': 'mya', 'みゅ': 'myu', 'みょ': 'myo', 'りゃ': 'rya', 'りゅ': 'ryu',
    'りょ': 'ryo', 'ぎゃ': 'gya', 'ぎゅ': 'gyu', 'ぎょ': 'gyo', 'じゃ': 'ja',
    'じゅ': 'ju', 'じょ': 'jo', 'びゃ': 'bya', 'びゅ': 'byu', 'びょ': 'byo',
    'ぴゃ': 'pya', 'ぴゅ': 'pyu', 'ぴょ': 'pyo',
    'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o',
    'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko',
    'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so',
    'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to',
    'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
    'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho',
    'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
    'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
    'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
    'わ': 'wa', 'を': 'wo', 'ん': 'n',
    'が': 'ga', 'ぎ': 'gi', 'ぐ': 'gu', 'げ': 'ge', 'ご': 'go',
    'ざ': 'za', 'じ': 'ji', 'ず': 'zu', 'ぜ': 'ze', 'ぞ': 'zo',
    'だ': 'da', 'ぢ': 'ji', 'づ': 'zu', 'で': 'de', 'ど': 'do',
    'ば': 'ba', 'び': 'bi', 'ぶ': 'bu', 'べ': 'be', 'ぼ': 'bo',
    'ぱ': 'pa', 'ぴ': 'pi', 'ぷ': 'pu', 'ぺ': 'pe', 'ぽ': 'po',
    'ぁ': 'a', 'ぃ': 'i', 'ぅ': 'u', 'ぇ': 'e', 'ぉ': 'o',
    'ゃ': 'ya', 'ゅ': 'yu', 'ょ': 'yo', 'ー': '-',
  };

  static const Map<String, String> _cyrMap = {
    'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'д': 'd', 'е': 'e', 'ё': 'yo',
    'ж': 'zh', 'з': 'z', 'и': 'i', 'й': 'y', 'к': 'k', 'л': 'l', 'м': 'm',
    'н': 'n', 'о': 'o', 'п': 'p', 'р': 'r', 'с': 's', 'т': 't', 'у': 'u',
    'ф': 'f', 'х': 'kh', 'ц': 'ts', 'ч': 'ch', 'ш': 'sh', 'щ': 'shch',
    'ъ': '', 'ы': 'y', 'ь': '', 'э': 'e', 'ю': 'yu', 'я': 'ya',
    'і': 'i', 'ї': 'yi', 'є': 'ye', 'ґ': 'g',
  };

  static const Map<String, String> _greekMap = {
    'α': 'a', 'β': 'v', 'γ': 'g', 'δ': 'd', 'ε': 'e', 'ζ': 'z', 'η': 'i',
    'θ': 'th', 'ι': 'i', 'κ': 'k', 'λ': 'l', 'μ': 'm', 'ν': 'n', 'ξ': 'x',
    'ο': 'o', 'π': 'p', 'ρ': 'r', 'σ': 's', 'ς': 's', 'τ': 't', 'υ': 'y',
    'φ': 'f', 'χ': 'ch', 'ψ': 'ps', 'ω': 'o', 'ά': 'a', 'έ': 'e', 'ή': 'i',
    'ί': 'i', 'ό': 'o', 'ύ': 'y', 'ώ': 'o',
  };

  static final RegExp _nonLatinRe =
      RegExp(r'[\uAC00-\uD7A3\u3040-\u30FF\u0400-\u04FF\u0370-\u03FF]');

  static bool hasNonLatinScript(String input) => _nonLatinRe.hasMatch(input);

  static String romanizeText(String input) {
    if (!hasNonLatinScript(input)) return '';
    // Normalize Katakana to Hiragana first
    final normBuf = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final cp = input.codeUnitAt(i);
      if (cp >= 0x30A1 && cp <= 0x30F6) {
        normBuf.writeCharCode(cp - 0x60);
      } else {
        normBuf.write(input[i]);
      }
    }
    final norm = normBuf.toString();
    final out = StringBuffer();

    for (var i = 0; i < norm.length; i++) {
      final ch = norm[i];
      final cp = norm.codeUnitAt(i);
      if (cp >= 0xAC00 && cp <= 0xD7A3) {
        final sIdx = cp - 0xAC00;
        final l = sIdx ~/ 588;
        final v = (sIdx % 588) ~/ 28;
        final t = sIdx % 28;
        out.write(_hangulLead[l]);
        out.write(_hangulVowel[v]);
        out.write(_hangulTail[t]);
        continue;
      }
      if (ch == 'っ' && i + 1 < norm.length) {
        final nextPair =
            i + 3 <= norm.length ? norm.substring(i + 1, i + 3) : '';
        final nxt = _kanaMap[nextPair] ?? _kanaMap[norm[i + 1]] ?? '';
        if (nxt.isNotEmpty && _asciiLowerStartRe.hasMatch(nxt)) {
          out.write(nxt[0]);
          continue;
        }
      }
      if (i + 2 <= norm.length) {
        final pair = norm.substring(i, i + 2);
        final mappedPair = _kanaMap[pair];
        if (mappedPair != null) {
          out.write(mappedPair);
          i++;
          continue;
        }
      }
      final mappedKana = _kanaMap[ch];
      if (mappedKana != null) {
        out.write(mappedKana);
        continue;
      }
      final low = ch.toLowerCase();
      final cyr = _cyrMap[low];
      if (cyr != null) {
        out.write(
          ch != low && cyr.isNotEmpty
              ? '${cyr[0].toUpperCase()}${cyr.substring(1)}'
              : cyr,
        );
        continue;
      }
      final grk = _greekMap[low];
      if (grk != null) {
        out.write(
          ch != low && grk.isNotEmpty
              ? '${grk[0].toUpperCase()}${grk.substring(1)}'
              : grk,
        );
        continue;
      }
      out.write(ch);
    }

    return out.toString().replaceAll(_anySpaceRe, ' ').trim();
  }
}
