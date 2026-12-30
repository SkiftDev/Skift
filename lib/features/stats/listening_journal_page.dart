import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/stats/listening_journal.dart';
import '../../core/stats/listening_stats_service.dart';
import '../../core/taste/user_taste_profiler.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/track_artwork.dart';

import '../explore/widgets/library_artwork.dart';

const _moods = ['Calm', 'Happy', 'Focused', 'Energized', 'Nostalgic', 'Sad'];

class ListeningJournalPage extends ConsumerStatefulWidget {
  const ListeningJournalPage({super.key});

  static Future<void> show(BuildContext context) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const ListeningJournalPage()),
      );

  @override
  ConsumerState<ListeningJournalPage> createState() => _JournalState();
}

class _JournalState extends ConsumerState<ListeningJournalPage> {
  String query = '';
  String mood = '';
  bool savedOnly = false;
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> edit(JournalEntry entry) async {
    final store = ref.read(personalLibraryProvider.notifier);
    final result = await showModalBottomSheet<JournalEntry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.modalSheetColor,
      builder: (_) => _Editor(entry),
    );
    if (result == null ||
        !mounted ||
        store != ref.read(personalLibraryProvider.notifier)) {
      return;
    }
    try {
      await store.save(result);
    } catch (_) {
      if (mounted) message('Couldn’t update your journal. Please try again.');
    }
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> replay(ListeningPlayEvent play) async {
    final taste = ref.read(listeningTasteProvider);
    final downloaded = ref.read(musicDownloadProvider).downloads[play.trackId];
    final local = ref
        .read(localLibraryProvider)
        .tracks
        .where((t) => t.id == play.trackId)
        .firstOrNull;
    final match = [...taste.history, ...taste.likedTracks]
        .where((e) => e.trackId == play.trackId)
        .firstOrNull;
    final track = downloaded?.toMediaTrack() ??
        local ??
        (match ??
                ListeningHistoryEntry(
                  trackId: play.trackId,
                  title: play.title,
                  artist: play.artist,
                  provider: play.provider,
                  videoId: play.videoId,
                  artworkUrl: play.artworkUrl,
                  durationSec: play.durationSec,
                  playedAtMs: play.playedAtMs,
                ))
            .toMediaTrack();
    if (!track.isLocal && ref.read(appSettingsProvider).offlineMode) {
      message('This song isn’t available offline.');
      return;
    }
    if ((track.provider == TrackProvider.local &&
            track.localFilePath.isEmpty) ||
        (track.provider == TrackProvider.server &&
            match == null &&
            downloaded == null) ||
        (track.provider == TrackProvider.soundcloud &&
            track.scId == null &&
            track.directStreamUrl.isEmpty) ||
        (track.provider == TrackProvider.ytmusic &&
            (track.videoId ?? '').isEmpty)) {
      message('This play no longer has a playable source.');
      return;
    }
    try {
      await ref
          .read(audioControllerProvider.notifier)
          .playTrack(track, queue: [track]);
    } catch (_) {
      if (mounted) message('This song couldn’t be played.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final library = ref.watch(personalLibraryProvider);
    final stats = ref.watch(listeningStatsProvider);
    final paused = ref.watch(discoveryProvider.select((s) => s.private)) ||
        !ref.watch(
          appSettingsProvider.select((s) => s.miscShareListeningStats),
        );
    final list = library.timeline(
      stats.events,
      query: query,
      savedOnly: savedOnly,
      mood: mood,
    );
    final seconds = list.fold<int>(0, (n, e) => n + e.play.listenedSec);
    final today = DateUtils.dateOnly(DateTime.now());
    final dates = MaterialLocalizations.of(context);
    final busy = !library.loaded || !stats.hydrated;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(backgroundColor: tokens.canvas, scrolledUnderElevation: 0),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          itemCount: list.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CollectionHeading(
                    'Listening journal',
                    paused
                        ? 'Listening history is paused.'
                        : busy
                            ? 'Loading listening history…'
                            : list.isEmpty
                                ? 'Keep a memory with each song.'
                                : '${list.length} ${list.length == 1 ? 'play' : 'plays'} · ${ListeningStatsFormatter.formatDuration(seconds)} listened',
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: search,
                    onChanged: (text) => setState(() => query = text),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: tokens.ink.withAlpha(15),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: 'Song, artist, note or date',
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () => setState(() {
                                search.clear();
                                query = '';
                              }),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          side: BorderSide.none,
                          backgroundColor: tokens.ink.withAlpha(14),
                          selectedColor: libraryCream,
                          labelStyle: TextStyle(
                            color:
                                savedOnly ? SkiftPalette.lightInk : tokens.ink,
                          ),
                          checkmarkColor: SkiftPalette.lightInk,
                          label: const Text('With notes or mood'),
                          selected: savedOnly,
                          onSelected: (v) => setState(() => savedOnly = v),
                        ),
                        for (final name in _moods)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: ChoiceChip(
                              side: BorderSide.none,
                              backgroundColor: tokens.ink.withAlpha(14),
                              selectedColor: libraryCream,
                              labelStyle: TextStyle(
                                color: name == mood
                                    ? SkiftPalette.lightInk
                                    : tokens.ink,
                              ),
                              showCheckmark: false,
                              label: Text(name),
                              selected: name == mood,
                              onSelected: (v) =>
                                  setState(() => mood = v ? name : ''),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (busy)
                    const LinearProgressIndicator()
                  else if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: Text(
                          query.isNotEmpty || mood.isNotEmpty || savedOnly
                              ? 'No plays match these filters.'
                              : 'Play a song with listening history enabled to start your journal.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            }
            final entry = list[i - 1];
            final play = entry.play;
            final date = entry.date;
            final header =
                i == 1 || !DateUtils.isSameDay(date, list[i - 2].date);
            final time = TimeOfDay.fromDateTime(date).format(context);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (header)
                  Padding(
                    padding: const EdgeInsets.only(top: 22, bottom: 10),
                    child: Text(
                      DateUtils.isSameDay(today, date)
                          ? 'Today'
                          : dates.formatMediumDate(date) +
                              (date.year == today.year
                                  ? ''
                                  : ' · ${date.year}'),
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: Colors.transparent,
                    shape: Border(
                      bottom: BorderSide(
                        color: tokens.ink.withAlpha(28),
                        width: 0,
                      ),
                    ),
                    child: InkWell(
                      key: ValueKey(playKey(play)),
                      onTap: library.loaded ? () => edit(entry) : null,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 6, 0, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                TrackArtwork(
                                  imageUrl: play.artworkUrl,
                                  localPath: play.localCoverPath,
                                  seed: play.trackId.hashCode,
                                  size: 54,
                                  radius: 11,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        context.musicTitle(play.title),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            context.text.titleMedium?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        context.musicArtist(play.artist),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '$time  ·  ${ListeningStatsFormatter.formatDuration(play.listenedSec)}',
                                        style: context.text.bodySmall?.copyWith(
                                          color: tokens.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip:
                                      'Replay ${context.musicTitle(play.title)}',
                                  onPressed: () => replay(play),
                                  icon: Icon(
                                    Icons.play_circle_fill_rounded,
                                    size: 29,
                                    color: libraryAccent(context),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Icon(
                                  entry.saved
                                      ? Icons.edit_note_rounded
                                      : Icons.add_rounded,
                                  size: 18,
                                  color: entry.saved
                                      ? tokens.accent
                                      : tokens.inkMuted,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    entry.saved
                                        ? [entry.mood, entry.note]
                                            .where((s) => s.isNotEmpty)
                                            .join('  ·  ')
                                        : 'Add a mood or note',
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodyMedium?.copyWith(
                                      color: entry.saved
                                          ? tokens.ink
                                          : tokens.inkMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Editor extends StatefulWidget {
  const _Editor(this.entry);
  final JournalEntry entry;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late String mood = widget.entry.mood;
  late final note = TextEditingController(text: widget.entry.note);

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final play = widget.entry.play;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.musicTitle(play.title),
              style: context.text.titleLarge,
            ),
            Text(
              '${context.musicArtist(play.artist)} · ${ListeningStatsFormatter.providerDisplayName(play.provider)}',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final label in _moods)
                  ChoiceChip(
                    label: Text(label),
                    selected: mood == label,
                    onSelected: (v) => setState(() => mood = v ? label : ''),
                  ),
              ],
            ),
            TextField(
              controller: note,
              maxLength: 500,
              minLines: 2,
              maxLines: 5,
              decoration:
                  const InputDecoration(labelText: 'What do you remember?'),
            ),
            Text(
              'Notes and moods stay on this device until you remove them, reset listening stats or sign out.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                JournalEntry(play, mood: mood, note: note.text.trim()),
              ),
              child: const Text('Save entry'),
            ),
            if (widget.entry.saved)
              TextButton(
                onPressed: () => Navigator.pop(context, JournalEntry(play)),
                child: const Text('Remove note and mood'),
              ),
          ],
        ),
      ),
    );
  }
}
