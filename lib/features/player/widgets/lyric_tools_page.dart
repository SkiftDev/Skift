import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/skift_audio_controller.dart';
import '../../../core/models/lyric_cues.dart';
import '../../../core/models/lyrics_document.dart';
import '../../../core/models/media_track.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';

class LyricToolsPage extends ConsumerWidget {
  const LyricToolsPage({
    required this.track,
    this.document,
    this.variant = 0,
    this.offsetMs,
    super.key,
  });
  final MediaTrack track;
  final LyricsDocument? document;
  final int variant;
  final int? offsetMs;

  static Future<void> show(
    BuildContext context,
    MediaTrack track, {
    LyricsDocument? document,
    int variant = 0,
    int? offsetMs,
  }) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => LyricToolsPage(
            track: track,
            document: document,
            variant: variant,
            offsetMs: offsetMs,
          ),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = document == null
        ? ref.watch(activeTrackLyricsProvider(track))
        : AsyncData(document!);
    final playing =
        ref.watch(audioControllerProvider.select((s) => s.isPlaying));
    final current =
        ref.watch(audioControllerProvider.select((s) => s.currentTrack?.id));
    final offset = offsetMs ??
        ref.watch(lyricsOffsetMapProvider.select((m) => m[track.id]));
    final duration = ref.watch(
      audioControllerProvider.select((s) => s.duration.inMilliseconds),
    );
    final active = current == track.id;
    return Scaffold(
      backgroundColor: context.tokens.canvas,
      appBar: AppBar(
        title: const Text('Lyric tools'),
        actions: [
          if (active)
            IconButton(
              tooltip: playing ? 'Pause' : 'Play',
              onPressed:
                  ref.read(audioControllerProvider.notifier).togglePlayPause,
              icon: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: !active
            ? const Center(
                child:
                    Text('The song changed. Open lyrics for the current song.'),
              )
            : data.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => Center(
                  child: TextButton(
                    onPressed: () =>
                        ref.invalidate(activeTrackLyricsProvider(track)),
                    child: const Text('Couldn’t load lyrics. Retry'),
                  ),
                ),
                data: (doc) => _Reader(
                  key: ValueKey((track.id, doc, variant, offset, duration)),
                  track: track,
                  doc: doc,
                  variant: variant,
                  offset: offset,
                  duration: duration > 0 ? duration : track.durationSec * 1000,
                ),
              ),
      ),
    );
  }
}

class _Reader extends ConsumerStatefulWidget {
  const _Reader({
    required this.track,
    required this.doc,
    required this.variant,
    required this.offset,
    required this.duration,
    super.key,
  });
  final MediaTrack track;
  final LyricsDocument doc;
  final int variant;
  final int? offset;
  final int duration;

  @override
  ConsumerState<_Reader> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<_Reader> with WidgetsBindingObserver {
  late final cues = LyricCue.prepare(
    widget.doc,
    variant: widget.variant,
    offsetMs: widget.offset,
    durationMs: widget.duration,
  );
  late final SkiftAudioController audio;
  final search = TextEditingController();
  bool savedOnly = false;
  bool reading = false;
  bool seeking = false;
  int? anchor;
  PracticeRange? loop;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    audio = ref.read(audioControllerProvider.notifier);
    audio.positionListenable.addListener(tick);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && loop != null) stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    audio.positionListenable.removeListener(tick);
    search.dispose();
    super.dispose();
  }

  void stop() => setState(() {
        anchor = null;
        loop = null;
      });

  void tick() {
    final range = loop;
    if (seeking ||
        range == null ||
        audio.positionListenable.value < range.end) {
      return;
    }
    // Seek outside the position notification to avoid reentrant updates.
    scheduleMicrotask(() {
      if (mounted &&
          identical(loop, range) &&
          !seeking &&
          audio.currentTrackId == widget.track.id &&
          ref.read(audioControllerProvider).isPlaying &&
          ModalRoute.of(context)?.isCurrent == true) {
        unawaited(jump(range.start));
      }
    });
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> jump(Duration position) async {
    if (seeking || audio.currentTrackId != widget.track.id) return;
    seeking = true;
    try {
      await audio.seek(position);
    } catch (_) {
      if (mounted) {
        stop();
        message('Couldn’t seek on this track.');
      }
    } finally {
      seeking = false;
    }
  }

  void select(int i) {
    if (seeking) return;
    FocusScope.of(context).unfocus();
    if (anchor == null) {
      stop();
      unawaited(jump(Duration(milliseconds: cues[i].startMs!)));
      return;
    }
    final range = PracticeRange.select(cues, anchor!, i);
    if (range == null) {
      message('Choose a longer section with a known end time.');
      return;
    }
    setState(() {
      anchor = null;
      loop = range;
    });
    unawaited(jump(range.start));
  }

  Future<void> bookmark(LyricCue cue) async {
    try {
      await ref
          .read(personalLibraryProvider.notifier)
          .toggleMark(widget.track.id, cue.id);
    } catch (_) {
      if (mounted) message('Couldn’t update this bookmark.');
    }
  }

  String time(int ms) =>
      '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final library = ref.watch(personalLibraryProvider);
    final marks = library.marks[widget.track.id] ?? const <String>{};
    final timed = cues.any((c) => c.startMs != null);
    final indices = [
      for (final (i, cue) in cues.indexed)
        if ((!savedOnly || marks.contains(cue.id)) && cue.matches(search.text))
          i,
    ];
    final range = loop;
    final selecting = anchor != null;
    if (cues.isEmpty) {
      return const Center(child: Text('No lyrics available for this song.'));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Find a line in ${context.musicTitle(widget.track.title)}',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(search.clear),
                    ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              FilterChip(
                label: const Text('Bookmarks'),
                selected: savedOnly,
                onSelected: (v) => setState(() => savedOnly = v),
              ),
              if (cues.any((c) => c.reading.isNotEmpty)) ...[
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Romanization'),
                  selected: reading,
                  onSelected: (v) => setState(() => reading = v),
                ),
              ],
              const SizedBox(width: 12),
              Text(
                '${indices.length} ${indices.length == 1 ? 'line' : 'lines'}',
              ),
            ],
          ),
        ),
        if (timed && MediaQuery.viewInsetsOf(context).bottom == 0)
          Container(
            color: tokens.accent.withAlpha(22),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    selecting
                        ? 'Tap the last line, or the same line to repeat it.'
                        : range == null
                            ? 'Tap a line to seek. Use ↻ to loop a section.'
                            : 'Loop  ${time(range.start.inMilliseconds)} – ${time(range.end.inMilliseconds)}',
                    style: context.text.bodyMedium,
                  ),
                ),
                if (selecting || range != null)
                  TextButton(
                    onPressed: stop,
                    child: Text(selecting ? 'Cancel' : 'End loop'),
                  ),
              ],
            ),
          ),
        Expanded(
          child: indices.isEmpty
              ? Center(
                  child: Text(
                    savedOnly && search.text.isEmpty
                        ? 'Bookmark a line to find it here.'
                        : 'No matching lines.',
                  ),
                )
              : ListView.builder(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: indices.length,
                  itemBuilder: (context, index) {
                    final i = indices[index];
                    final cue = cues[i];
                    final saved = marks.contains(cue.id);
                    final selected = anchor == i ||
                        range != null && i >= range.first && i <= range.last;
                    final start = cue.startMs;
                    return Material(
                      color: selected
                          ? tokens.accent.withAlpha(30)
                          : Colors.transparent,
                      child: InkWell(
                        onTap: start == null ? null : () => select(i),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (start != null)
                                      Text(
                                        time(start),
                                        style: context.text.labelMedium
                                            ?.copyWith(color: tokens.inkMuted),
                                      ),
                                    Text(
                                      cue.text,
                                      style: context.text.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (reading && cue.reading.isNotEmpty)
                                      Text(cue.reading),
                                    if (cue.translation.isNotEmpty)
                                      Text(
                                        cue.translation,
                                        style: context.text.bodyMedium
                                            ?.copyWith(color: tokens.inkMuted),
                                      ),
                                  ],
                                ),
                              ),
                              if (start != null)
                                IconButton(
                                  tooltip: selecting
                                      ? 'Finish loop here'
                                      : 'Start loop here',
                                  icon: Icon(
                                    selecting
                                        ? Icons.check_rounded
                                        : Icons.repeat_rounded,
                                  ),
                                  onPressed: () {
                                    FocusScope.of(context).unfocus();
                                    if (selecting) {
                                      select(i);
                                    } else {
                                      setState(() {
                                        anchor = i;
                                        loop = null;
                                      });
                                    }
                                  },
                                ),
                              IconButton(
                                tooltip:
                                    saved ? 'Remove bookmark' : 'Bookmark line',
                                icon: Icon(
                                  saved
                                      ? Icons.bookmark_rounded
                                      : Icons.bookmark_border_rounded,
                                  color: saved ? tokens.accent : null,
                                ),
                                onPressed:
                                    library.loaded ? () => bookmark(cue) : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
