import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/lyrics_document.dart';
import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';

final _marker = RegExp(
  r'^(?:[\[(]?\s*(?:intro|instrumental|outro|music|interlude)(?:\s*[:.-]?\s*\d+)?\s*[\])]?|[♪♫♬🎵🎶\s]+)$',
  caseSensitive: false,
);
const _phosphor = Color(0xff96dc62);

/// Only the meter window listens to playback position while showing lyrics.
class BoomBoxLyrics extends ConsumerWidget {
  const BoomBoxLyrics({
    required this.track,
    required this.reduceMotion,
    this.desk = false,
    super.key,
  });

  final MediaTrack? track;
  final bool reduceMotion, desk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final song = track;
    if (song == null) return const _Screen(current: 'Choose a track');
    if (song.isLive) return const _Screen(current: 'Live radio');
    final result = ref.watch(activeTrackLyricsProvider(song));
    final doc = result.valueOrNull;
    if (doc == null || !doc.hasSynced || doc.instrumental) {
      return const _Screen();
    }
    final romanize = ref.watch(lyricsRomanizeProvider);
    String lineText(String text, [String alternate = '']) {
      if (romanize) {
        final latin =
            alternate.isEmpty ? LyricsDocument.romanizeText(text) : alternate;
        if (latin.isNotEmpty) return latin.trim();
      }
      return text.trim();
    }

    final offset = ref.watch(
      lyricsOffsetMapProvider.select((m) => m[song.id] ?? doc.offsetMs),
    );
    final lines = doc.syncedLines;
    final rows = [
      for (final line in lines)
        line.isInstrumental || _marker.hasMatch(line.text.trim())
            ? ''
            : lineText(line.text, line.romanized),
    ];
    return ValueListenableBuilder<Duration>(
      valueListenable:
          ref.read(audioControllerProvider.notifier).positionListenable,
      builder: (_, position, __) {
        final index = doc.activeIndexAt(position, overrideOffsetMs: offset);
        final line = index < 0 ? null : lines[index];
        final ms = position.inMilliseconds - offset + 30;
        final start = line?.timestamp.inMilliseconds ?? 0;
        final next = index + 1 < lines.length
            ? lines[index + 1].timestamp.inMilliseconds
            : null;
        final wordEnd = line?.words.lastOrNull?.end.inMilliseconds;
        final end = line?.endTime?.inMilliseconds ??
            (wordEnd != null && wordEnd > start ? wordEnd : next);
        final rest =
            line == null || rows[index].isEmpty || (end != null && ms >= end);
        final scrollEnd = end ??
            (song.durationSec > 0 ? song.durationSec * 1000 : start + 7000);
        return _Screen(
          current: rest ? '' : rows[index],
          desk: desk,
          reduce: reduceMotion,
          fraction: !rest && scrollEnd > start
              ? ((ms - start) / (scrollEnd - start)).clamp(0.0, 1.0)
              : null,
        );
      },
    );
  }
}

/// Draw the glyph on a real dot grid even when the font lacks music symbols.
class _Note extends CustomPainter {
  const _Note();
  static const dots = [
    '000111111',
    '000111111',
    '000100001',
    '000100001',
    '000100001',
    '000100001',
    '000101111',
    '011101111',
    '111100110',
    '111100000',
    '011000000',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.height / dots.length;
    final paint = Paint()..color = _phosphor;
    for (int y = 0; y < dots.length; y++) {
      for (int x = 0; x < dots[y].length; x++) {
        if (dots[y][x] == '1') {
          canvas.drawCircle(
            Offset((x + 1.5) * step, (y + .5) * step),
            step * .39,
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Note oldDelegate) => false;
}

class _Screen extends StatelessWidget {
  const _Screen({
    this.current = '',
    this.reduce = true,
    this.desk = false,
    this.fraction,
  });

  final String current;
  final bool reduce, desk;
  final double? fraction;

  @override
  Widget build(BuildContext context) {
    final text = current.replaceAll(RegExp(r'[\r\n\u2028\u2029]+'), ' ');
    final line = Text(
      text,
      key: const Key('boombox_lyric_line'),
      maxLines: 1,
      softWrap: false,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontFamily: 'NDot',
        fontFamilyFallback: ['Urbanist'],
        fontWeight: FontWeight.normal,
        height: 1.12,
        fontSize: desk ? 26 : 21,
        color: _phosphor,
        shadows: const [Shadow(color: Color(0x45ccff28), blurRadius: 7)],
      ),
    );
    // Keep dense timed cues legible. Use the playback position so the window
    // stops on pause and follows seeks, with holds at both ends of the line.
    final scroll = !reduce && fraction != null;
    final travel = (((fraction ?? 0) - .12) / .76).clamp(0.0, 1.0);
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xff544044)),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff1b1b23), Color(0xff090a0e), Color(0xff101117)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Column(
            children: [
              Expanded(
                child: ClipRect(
                  child: text.isEmpty
                      ? const Center(
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: CustomPaint(
                              key: Key('boombox_lyric_note'),
                              painter: _Note(),
                            ),
                          ),
                        )
                      : scroll
                          ? TweenAnimationBuilder<double>(
                              key: ValueKey(text),
                              tween: Tween(end: travel),
                              duration: const Duration(milliseconds: 100),
                              builder: (_, t, child) => LayoutBuilder(
                                builder: (context, box) {
                                  return OverflowBox(
                                    alignment:
                                        AlignmentDirectional(t * 2 - 1, 0),
                                    minWidth: box.maxWidth,
                                    maxWidth: double.infinity,
                                    child: child,
                                  );
                                },
                              ),
                              child: line,
                            )
                          : Center(
                              child:
                                  FittedBox(fit: BoxFit.scaleDown, child: line),
                            ),
                ),
              ),
              SizedBox(
                height: 2,
                width: double.infinity,
                child: CustomPaint(painter: _CueRail(fraction)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CueRail extends CustomPainter {
  const _CueRail(this.fraction);
  final double? fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint();
    final stride = size.width / 64;
    final lit = ((fraction ?? 0) * 64).round();
    for (int i = 0; i < 64; i++) {
      brush.color = i < lit ? _phosphor : const Color(0xff39393e);
      canvas.drawRect(
        Rect.fromLTWH(stride * i, 0, stride - 1, size.height),
        brush,
      );
    }
  }

  @override
  bool shouldRepaint(_CueRail oldDelegate) => fraction != oldDelegate.fraction;
}
