part of '../ytm_search_screen.dart';

class _SourceBar extends StatelessWidget {
  const _SourceBar({
    required this.selectedKey,
    required this.source,
    required this.offline,
    required this.onChanged,
  });

  final Key selectedKey;
  final SongSource source;
  final bool offline;
  final ValueChanged<SongSource> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor =
        isDark ? tokens.accent : SoundLabMinimalPalette.lightInk;
    final inactiveColor =
        isDark ? tokens.inkMuted : SoundLabMinimalPalette.lightMuted;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          for (final option in SongSource.values)
            if (!offline || !option.streaming)
              Semantics(
                key: source == option ? selectedKey : null,
                selected: source == option,
                button: true,
                child: InkWell(
                  key: Key('search_source_${option.name}'),
                  onTap: () => onChanged(option),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 2,
                          color: source == option
                              ? activeColor
                              : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Text(
                      option.label,
                      style: context.text.titleSmall?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: source == option ? activeColor : inactiveColor,
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// Avoid flashing a progress bar for cached data or a quick tab change.
class _AppleXSearchLoading extends StatefulWidget {
  const _AppleXSearchLoading({super.key});

  @override
  State<_AppleXSearchLoading> createState() => _AppleXSearchLoadingState();
}

class _AppleXSearchLoadingState extends State<_AppleXSearchLoading> {
  late final Timer _delay;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _delay = Timer(const Duration(milliseconds: 450), () {
      setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _delay.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: LinearProgressIndicator(
        minHeight: 2,
        backgroundColor: Colors.transparent,
        color: AppleXSearchSection.accentFor(
            Theme.of(context).brightness == Brightness.dark),
      ),
    );
  }
}

class _SongResults extends ConsumerWidget {
  const _SongResults({
    super.key,
    required this.query,
    required this.source,
    required this.offline,
    required this.activeTrack,
    required this.pages,
    required this.onLoad,
    required this.onCorrect,
    required this.onMore,
    this.onPlayed,
  });

  final String query;
  final SongSource source;
  final bool offline;
  final MediaTrack? activeTrack;
  final Map<SongSource, RemoteSongs> pages;
  final ValueChanged<RemoteSongs> onLoad;
  final ValueChanged<String> onCorrect;
  final void Function(MediaTrack, List<MediaTrack>) onMore;
  final VoidCallback? onPlayed;

  static final _liveTitle = RegExp(
    r'\b(live at|live from|live version|concert)\b|\(live\)|\[live\]',
    caseSensitive: false,
  );

  Future<void> _play(
    BuildContext context,
    WidgetRef ref,
    SongGroup group,
    SongHit hit,
    List<MediaTrack> queue,
  ) async {
    if (ref.read(appSettingsProvider).offlineMode && !hit.track.isLocal) return;
    HapticFeedback.lightImpact();
    final before = ref.read(audioControllerProvider);
    final audio = ref.read(audioControllerProvider.notifier);
    final playFuture = hit.source.streaming &&
            (source.streaming || group.versions.length > 1)
        ? audio.playStreamVersion(hit.track)
        : audio.playTrack(hit.track, queue: queue);
    if (onPlayed != null) {
      unawaited(playFuture);
      onPlayed!();
      return;
    }
    await playFuture;
    if (!context.mounted || group.versions.length < 2) return;
    final state = ref.read(audioControllerProvider);
    if (state.errorMessage == null ||
        state.isBuffering ||
        (before.manualPlaySeq != state.manualPlaySeq &&
            !hit.isPlaying(state.currentTrack))) {
      return;
    }
    // Never replace a recording silently. Let the listener choose the fallback.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Couldn’t play ${context.musicTitle(hit.track.title)} from ${hit.source.label}.'),
        action: SnackBarAction(
          label: 'Try another',
          onPressed: () {
            if (context.mounted) _chooseVersion(context, ref, group);
          },
        ),
      ),
    );
  }

  Future<void> _chooseVersion(
    BuildContext context,
    WidgetRef ref,
    SongGroup group,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final choice = await showModalBottomSheet<SongHit>(
      context: context,
      backgroundColor:
          isDark ? SkiftPalette.graphite : SoundLabMinimalPalette.lightCanvas,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Choose version', style: context.text.titleLarge),
              const SizedBox(height: 12),
              for (final hit in group.versions)
                ListTile(
                  key: Key('play_${hit.source.name}_${hit.track.id}'),
                  leading: Icon(
                    hit.track.isLocal
                        ? Icons.offline_pin_outlined
                        : Icons.play_circle_outline,
                  ),
                  title: Text(hit.source.label),
                  subtitle: Text(
                    [
                      context.musicArtist(hit.track.artist),
                      context.musicTitle(hit.track.title),
                      if (hit.track.album.isNotEmpty) hit.track.album,
                      if (hit.format.isNotEmpty)
                        hit.format
                      else if (hit.track.isLocal &&
                          hit.track.isLosslessAvailable)
                        'Lossless',
                      if (hit.track.durationSec > 0)
                        hit.track.formattedDuration,
                    ].join(' · '),
                  ),
                  trailing:
                      hit == group.primary ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.of(context).pop(hit),
                ),
              if (group.versions.any((hit) => hit.source == SongSource.youtube))
                const _SearchQualityMenu(),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    await _play(context, ref, group, choice, [choice.track]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final settings = ref.watch(
      appSettingsProvider.select(
        (s) => (
          source: s.preferredSoundSource,
          live: s.miscIncludeLiveTracks,
          short: s.miscSkipShortTracks,
          compact: s.miscCompactTrackRows,
          hide: s.miscHideDuplicateTracks,
        ),
      ),
    );
    final lossless =
        ref.watch(audioFxProvider.select((s) => s.quality.wantsLossless));
    final localOnly = offline ||
        source == SongSource.device ||
        source == SongSource.downloads;
    final lyrics = source == SongSource.lyrics;
    final catalogs = <List<SongHit>>[];
    final term = searchText(query);
    if (lyrics) {
      if (term.isEmpty) {
        return const _SearchMessage(
          'Enter a phrase to search cached lyrics from your library and listening history.',
        );
      }
      final cache = ref.watch(savedLyricsProvider);
      if (cache.isLoading) {
        if (tokens.isAppleX) return const _AppleXSearchLoading();
        return const Center(child: CircularProgressIndicator());
      }
      if (cache.hasError) {
        return const _SearchMessage('Couldn’t read saved lyrics.');
      }
      catalogs.add([
        for (final entry in cache.requireValue.entries)
          if (entry.value.contains(term)) entry.key,
      ]);
    } else if (!source.streaming) {
      catalogs.add(ref.watch(songIndexProvider).find(query, source));
    }
    final order = settings.source == PreferredSoundSource.soundCloud
        ? [SongSource.soundCloud, SongSource.youtube]
        : [SongSource.youtube, SongSource.soundCloud];
    final remote = [
      if (!offline)
        for (final service in order)
          if (source.includes(service) && pages.containsKey(service))
            pages[service]!,
    ];
    var primaryStreamingIndex = -1;
    for (final page in remote) {
      if (primaryStreamingIndex < 0) {
        primaryStreamingIndex = catalogs.length;
      }
      catalogs.add(
        page.hits.where((hit) {
          final t = hit.track;
          if (!settings.live && (t.isLive || _liveTitle.hasMatch(t.title))) {
            return false;
          }
          return !settings.short || t.durationSec <= 0 || t.durationSec >= 30;
        }).toList(),
      );
    }
    final groups = combineSongs(
      catalogs,
      hideDuplicates: settings.hide,
      preferLossless: lossless,
      primaryCatalogIndex: remote.length > 1 ? primaryStreamingIndex : -1,
      primaryLeadCount: remote.length > 1 ? 5 : 0,
    );
    final queue =
        localOnly ? [for (final group in groups) group.primary.track] : null;
    final loading = remote.any((p) => p.loading);
    final correction =
        remote.where((p) => p.correction != null).firstOrNull?.correction;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final notices = <Widget>[
      if (loading && tokens.isAppleX && groups.isEmpty)
        const _AppleXSearchLoading(),
      if (loading && !tokens.isAppleX)
        LinearProgressIndicator(
          minHeight: 2,
          color: isDark ? tokens.accent : SoundLabMinimalPalette.lightInk,
        ),
      if (correction != null && correction.toLowerCase() != query.toLowerCase())
        TextButton(
          onPressed: () => onCorrect(correction),
          child: Text('YT Music suggests “$correction”'),
        ),
      for (final page in remote)
        if (page.failed || (!page.loading && page.started && page.hits.isEmpty))
          Row(
            children: [
              Expanded(
                child: Text(
                  page.failed
                      ? '${page.source.label} unavailable'
                      : 'No results from ${page.source.label}',
                  style: context.text.bodySmall?.copyWith(
                    color: isDark
                        ? tokens.inkMuted
                        : SoundLabMinimalPalette.lightMuted,
                  ),
                ),
              ),
              TextButton(
                key: Key('retry_${page.source.name}'),
                onPressed: () => onLoad(page),
                child: const Text('Retry'),
              ),
            ],
          ),
    ];
    final more =
        remote.where((p) => p.hasMore && !p.loading && !p.failed).toList();
    if (groups.isEmpty && notices.isEmpty && more.isEmpty) {
      return _SearchMessage(
        lyrics
            ? 'No matches in saved lyrics.'
            : query.isEmpty
                ? 'No tracks here yet. Add files or download music from your library.'
                : 'No songs found for “$query”',
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollUpdateNotification &&
            (n.scrollDelta ?? 0) > 0 &&
            n.metrics.extentAfter < 420) {
          for (final page in more) {
            onLoad(page);
          }
        }
        return false;
      },
      child: ListView.builder(
        key: offline
            ? const Key('ytm_offline_local_results')
            : groups.isEmpty
                ? const Key('search_status')
                : const Key('ytm_results_songs'),
        physics: SkiftScrollPhysics.vertical,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        itemCount: groups.length + 3,
        itemBuilder: (context, index) {
          if (index == 0) return Column(children: notices);
          if (index == groups.length + 1) {
            return Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final page in more)
                  TextButton(
                    onPressed: () => onLoad(page),
                    child: Text('More from ${page.source.label}'),
                  ),
              ],
            );
          }
          if (index == groups.length + 2) {
            return const _KeyboardBottomSpacer(
              key: Key('ytm_keyboard_bottom_spacer'),
            );
          }
          final group = groups[index - 1];
          final hit = group.primary;
          final track = hit.track;
          final versions = group.versions.length;
          final selected = queue ?? [track];
          return _SongResultTile(
            track: track,
            offline: offline || localOnly,
            compact: settings.compact,
            sourceLabel: versions > 1
                ? '${hit.source.label} +${versions - 1}'
                : hit.source.label,
            isActive: group.versions.any((h) => h.isPlaying(activeTrack)),
            onTap: () => _play(context, ref, group, hit, selected),
            onMore: () => onMore(track, selected),
            onSources:
                versions > 1 ? () => _chooseVersion(context, ref, group) : null,
          );
        },
      ),
    );
  }
}

class _SearchMessage extends StatelessWidget {
  const _SearchMessage(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: isDark
                ? context.tokens.inkMuted
                : SoundLabMinimalPalette.lightMuted,
          ),
        ),
      ],
    );
  }
}

class _SearchQualityMenu extends ConsumerWidget {
  const _SearchQualityMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quality = ref.watch(audioFxProvider.select((s) => s.quality));
    return PopupMenuButton<StreamQuality>(
      initialValue: quality,
      onSelected: ref.read(audioFxProvider.notifier).setQuality,
      itemBuilder: (_) => [
        for (final preset in StreamQuality.values)
          CheckedPopupMenuItem(
            value: preset,
            checked: quality == preset,
            child: Text(preset.displayName),
          ),
      ],
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.tune),
        title: const Text('Default stream quality'),
        subtitle: Text(quality.displayName),
        trailing: const Icon(Icons.expand_more),
      ),
    );
  }
}
