part of 'boombox_player.dart';

class _PicksBanner extends StatelessWidget {
  const _PicksBanner({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xff222d24),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          key: const Key('boombox_tape_picks'),
          onTap: onTap,
          leading: const Icon(CupertinoIcons.sparkles, color: _lime, size: 26),
          title: const Text('BoomBox Picks', style: _caption),
          subtitle: const Text('${BoomBoxRadio.size} tracks for your next mix',
              style: _hint),
          trailing: const Icon(CupertinoIcons.chevron_forward,
              color: _lime, size: 17),
        ),
      );
}

final _radioPicks = FutureProvider.autoDispose.family<List<MediaTrack>, int>(
  (ref, revision) async {
    if (ref.watch(appSettingsProvider.select((s) => s.offlineMode))) {
      return BoomBoxRadio.mix(const []);
    }
    return BoomBoxRadio.load(
      ref.watch(directYtMusicClientProvider),
      refresh: revision > 0,
    );
  },
);

class _Picks extends ConsumerStatefulWidget {
  const _Picks({
    required this.onPlay,
    required this.onBack,
    required this.onMore,
    required this.reduceMotion,
  });

  final ValueChanged<List<MediaTrack>> onPlay;
  final VoidCallback onBack, onMore;
  final bool reduceMotion;

  @override
  ConsumerState<_Picks> createState() => _PicksState();
}

class _PicksState extends ConsumerState<_Picks> {
  int _revision = 0;
  bool _savedOnly = false;
  List<MediaTrack>? _lastMix;

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
    final radio = ref.watch(_radioPicks(_revision));
    final songs = radio.valueOrNull ?? _lastMix;
    final playback = watchCollectionPlayback(ref);
    final current = playback.track;
    final saved = songs == null
        ? const <String, MediaTrack>{}
        : ref.watch(_savedPicks(songs));
    final filtering = offline || (_savedOnly && saved.isNotEmpty);
    final visible = [
      for (final song in songs ?? const <MediaTrack>[])
        if (!filtering || saved.containsKey(song.id)) song,
    ];
    final queue = [for (final song in visible) saved[song.id] ?? song];
    // A saved song may have no embedded picture. Keep the matching radio
    // artwork for display without changing which file goes into the queue.
    MediaTrack displayTrack(int index) {
      final track = queue[index];
      if (offline) return track.copyWith(artworkUrl: '');
      if (track.effectiveArtwork.isNotEmpty) return track;
      return track.copyWith(artworkUrl: visible[index].artworkUrl);
    }

    final currentIndex = current == null
        ? -1
        : visible.indexWhere((song) =>
            song.id == current.id ||
            saved[song.id]?.id == current.id ||
            (current.videoId != null && current.videoId == song.videoId));
    final cover = current != null && current.effectiveArtwork.trim().isNotEmpty
        ? current
        : currentIndex >= 0
            ? displayTrack(currentIndex)
            : offline
                ? collectionCover(
                    queue.where((t) => t.localCoverPath.isNotEmpty).toList())
                : collectionCover(visible);
    final minutes =
        queue.fold<int>(0, (total, t) => total + t.durationSec) ~/ 60;
    final duration = minutes >= 60
        ? '${minutes ~/ 60} hr ${minutes % 60} min'
        : '$minutes min';
    final meta =
        '${queue.length} ${queue.length == 1 ? 'track' : 'tracks'} · $duration';
    final apple = context.tokens.isAppleX;
    final audio = ref.read(audioControllerProvider.notifier);

    void play(int index, {bool shuffle = false}) {
      if (ref.read(appSettingsProvider).hapticsEnabled) {
        HapticFeedback.selectionClick();
      }
      final mix = [...queue.skip(index), ...queue.take(index)];
      if (shuffle) mix.shuffle();
      widget.onPlay(mix);
    }

    return ColoredBox(
      color: context.tokens.canvas,
      child: CollectionFrame(
        coverTrack: cover,
        backKey: const Key('boombox_back_play'),
        backLabel: 'Back to player',
        onBack: widget.onBack,
        showFloatingDock: false,
        actions: [
          if (!offline && saved.isNotEmpty)
            CollectionAction(
              label: filtering ? 'All tracks' : 'Saved (${saved.length})',
              icon: Icons.offline_pin_rounded,
              active: filtering,
              onPressed: () => setState(() => _savedOnly = !filtering),
            ),
          if (!offline)
            CollectionAction(
              label: 'Refresh recommendations',
              icon: Icons.refresh_rounded,
              busy: radio.isLoading,
              onPressed: () => setState(() {
                _lastMix = songs;
                _revision++;
              }),
            ),
          CollectionAction(
            key: const Key('boombox_more'),
            label: 'More',
            icon: apple ? Icons.more_vert_rounded : Icons.more_horiz_rounded,
            onPressed: widget.onMore,
          ),
        ],
        child: CustomScrollView(
          key: ValueKey(filtering),
          physics: SkiftScrollPhysics.vertical,
          slivers: [
            SliverToBoxAdapter(
              child: CollectionHero(
                title: 'BoomBox Picks',
                subtitle:
                    filtering ? 'Saved on this device' : 'YouTube Music Radio',
                metadata: songs == null
                    ? 'Loading mix…'
                    : apple
                        ? meta
                        : meta.toUpperCase(),
                cover: cover,
                tracks: visible,
                reduceMotion: widget.reduceMotion,
                bottomFadeColor: context.tokens.canvas,
                playKey: const Key('boombox_picks_play'),
                shuffleKey: const Key('boombox_picks_shuffle'),
                onPlay: queue.isEmpty ? null : () => play(0),
                onShuffle: queue.isEmpty ? null : () => play(0, shuffle: true),
                secondaryActionLabel: 'Add playlist to queue',
                onSecondaryAction: queue.isEmpty
                    ? null
                    : () {
                        final added = audio.addAllToQueue(queue);
                        _notice(context, 'Added $added tracks to queue');
                      },
              ),
            ),
            if (songs == null)
              const SliverToBoxAdapter(
                  child: Center(child: CircularProgressIndicator()))
            else if (queue.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                      'Go online to play this mix or save songs for offline listening.',
                      textAlign: TextAlign.center),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(apple ? 0 : 16, 0, apple ? 0 : 16,
                    MediaQuery.paddingOf(context).bottom + 28),
                sliver: SliverList.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final song = visible[index];
                    return PlaylistSongRow(
                      key: ValueKey(song.id),
                      track: displayTrack(index),
                      index: index,
                      isActive: index == currentIndex,
                      isPlaying: playback.isPlaying,
                      isDownloaded: saved.containsKey(song.id),
                      onTap: () => play(index),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// Matching a large library should not run again when playback changes.
final _savedPicks =
    Provider.autoDispose.family<Map<String, MediaTrack>, List<MediaTrack>>(
  (ref, songs) {
    final files = ref.watch(localLibraryProvider.select((s) => s.tracks));
    final downloads =
        ref.watch(musicDownloadProvider.select((s) => s.downloads));
    return BoomBoxRadio.savedCopies(
      songs,
      files.followedBy(downloads.values.map((d) => d.toMediaTrack())),
    );
  },
);
