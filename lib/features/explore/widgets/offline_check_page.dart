import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/local/local_playlists_controller.dart';
import '../../../core/models/media_track.dart';
import '../../../core/theme/skift_theme.dart';
import '../../search/song_catalog.dart';
import '../../search/song_search.dart';
import '../offline_check.dart';
import 'library_artwork.dart';

enum _Group {
  review('Review'),
  missing('Missing'),
  ready('Ready');

  const _Group(this.label);
  final String label;
}

class OfflineCheckPage extends ConsumerStatefulWidget {
  const OfflineCheckPage({
    super.key,
    required this.title,
    required this.tracks,
    this.probe = canOpenOfflineFile,
  });

  final String title;
  final List<MediaTrack> tracks;
  final Future<bool> Function(String) probe;

  @override
  ConsumerState<OfflineCheckPage> createState() => _OfflineCheckPageState();
}

class _OfflineCheckPageState extends ConsumerState<OfflineCheckPage> {
  List<OfflineEntry>? _entries;
  final _choices = <int, MediaTrack>{};
  _Group _filter = _Group.review;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _busy = true;
      _error = null;
      _entries = null;
      _choices.clear();
    });
    try {
      final entries = await checkOfflinePlaylist(
        widget.tracks,
        ref.read(songIndexProvider),
        probe: widget.probe,
        cancelled: () => !mounted,
      );
      if (!mounted) return;
      _entries = entries;
      for (final (i, entry) in entries.indexed) {
        if (entry.direct case final track?) _choices[i] = track;
      }
      _filter = entries.any((e) => e.options.isNotEmpty)
          ? _Group.review
          : _choices.length < entries.length
              ? _Group.missing
              : _Group.ready;
    } catch (_) {
      _error = 'Couldn’t check your library. Try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final tracks = [
        for (var i = 0; i < widget.tracks.length; i++)
          if (_choices[i] case final track?) track,
      ];
      final rechecked = await checkOfflinePlaylist(
        tracks,
        SongIndex([]),
        probe: widget.probe,
        cancelled: () => !mounted,
      );
      if (!mounted) return;
      if (rechecked.any((e) => e.direct == null)) {
        _error = 'A file became unavailable. Refresh to check again.';
        return;
      }
      final copy =
          await ref.read(localPlaylistsProvider.notifier).createPlaylist(
                '${widget.title} · Offline',
                initialTracks: tracks,
                requirePersistence: true,
              );
      if (mounted) Navigator.of(context).pop(copy);
    } catch (_) {
      _error = 'Couldn’t save the copy. Check device storage and try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose(int index) async {
    final result = await showModalBottomSheet<MediaTrack>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.tokens.sheet,
      builder: (_) => _VersionPicker(
        entry: _entries![index],
        library: ref.read(songIndexProvider),
        selected: _choices[index],
        probe: widget.probe,
      ),
    );
    if (mounted && result != null) setState(() => _choices[index] = result);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final entries = _entries;
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.canvas,
        foregroundColor: c.ink,
        title: const Text('Offline check'),
        actions: [
          IconButton(
            tooltip: 'Refresh and reset choices',
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: entries == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          : _results(entries),
      bottomNavigationBar: entries == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error ??
                          (_choices.isEmpty
                              ? 'Choose local files to make an offline copy.'
                              : 'Only ready tracks are included. Your original stays intact.'),
                      textAlign: TextAlign.center,
                      style: context.text.bodySmall?.copyWith(
                        color: _error == null ? c.inkMuted : c.danger,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: collectionActionStyle(minHeight: 52),
                        onPressed: _choices.isEmpty || _busy ? null : _save,
                        icon: const Icon(Icons.playlist_add_rounded),
                        label: Text(
                          _busy
                              ? 'Checking files…'
                              : 'Save offline copy (${_choices.length})',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _results(List<OfflineEntry> entries) {
    final c = context.tokens;
    final groups = {for (final g in _Group.values) g: <int>[]};
    final strong = <int>[];
    for (final (i, entry) in entries.indexed) {
      final g = _choices.containsKey(i)
          ? _Group.ready
          : entry.options.isNotEmpty
              ? _Group.review
              : _Group.missing;
      groups[g]!.add(i);
      if (entry.strong && g == _Group.review) strong.add(i);
    }
    final visible = groups[_filter]!;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final green = dark ? const Color(0xff7de3b2) : const Color(0xff117451);
    final amber = dark ? const Color(0xffffc26d) : const Color(0xff975303);
    final colors = {
      _Group.ready: green,
      _Group.review: amber,
      _Group.missing: c.inkMuted,
    };
    final seconds = _choices.values.fold(0, (v, t) => v + t.durationSec);
    final duration = [
      if (seconds >= 3600) '${seconds ~/ 3600}h',
      if (seconds >= 60) '${seconds ~/ 60 % 60}m',
    ].join(' ');
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      itemCount: 1 + visible.length,
      itemBuilder: (context, row) {
        if (row > 0) return _track(visible[row - 1], colors[_filter]!);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(19),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(green.withAlpha(35), c.surface),
                    c.surface,
                  ],
                ),
                border: Border.all(color: green.withAlpha(44)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.offline_pin_rounded, size: 19, color: green),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: c.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${_choices.length} of ${entries.length} ready',
                    style: context.text.headlineMedium?.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [if (duration.isNotEmpty) duration, 'Local files checked']
                        .join('  ·  '),
                    style: context.text.bodyMedium?.copyWith(color: c.inkMuted),
                  ),
                  const SizedBox(height: 18),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Row(
                      children: [
                        for (final g in [
                          _Group.ready,
                          _Group.review,
                          _Group.missing,
                        ])
                          if (groups[g]!.isNotEmpty)
                            Expanded(
                              flex: groups[g]!.length,
                              child: Container(height: 8, color: colors[g]),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final g in _Group.values)
                  ChoiceChip(
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                    side:
                        BorderSide(color: _filter == g ? colors[g]! : c.border),
                    selectedColor: colors[g]!.withAlpha(35),
                    backgroundColor: c.surface,
                    labelStyle: context.text.labelMedium?.copyWith(
                      color: _filter == g ? colors[g] : c.ink,
                      fontWeight: FontWeight.w700,
                    ),
                    label: Text('${g.label}  ${groups[g]!.length}'),
                    selected: _filter == g,
                    onSelected: (_) => setState(() => _filter = g),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              visible.isEmpty
                  ? switch (_filter) {
                      _Group.review => 'No matches left to review.',
                      _Group.missing => 'No missing tracks.',
                      _Group.ready => 'No ready tracks yet.',
                    }
                  : switch (_filter) {
                      _Group.review =>
                        'Pick the right version for each song. Close matches share a title, artist and duration within 3 seconds.',
                      _Group.missing =>
                        'No readable match. Tap a song to find a replacement or rescan your folders in Library.',
                      _Group.ready =>
                        'These files opened on this device. Full playback hasn’t been tested.',
                    },
              style: context.text.bodyMedium?.copyWith(color: c.inkMuted),
            ),
            if (_filter == _Group.review && strong.length > 1)
              TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          for (final i in strong) {
                            _choices[i] = entries[i].options.single;
                          }
                        }),
                icon: const Icon(Icons.done_all_rounded),
                label: Text('Accept ${strong.length} close matches'),
              ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }

  Widget _track(int i, Color color) {
    final c = context.tokens;
    final entry = _entries![i];
    final selected = _choices[i];
    final chosen = selected != null && selected != entry.direct;
    final count = entry.options.length;
    final label = selected != null
        ? 'On device'
        : count == 0
            ? 'Find file'
            : count == 1
                ? '1 match'
                : '$count versions';
    final track = entry.original;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      horizontalTitleGap: 10,
      minLeadingWidth: 28,
      leading: Text(
        '${i + 1}'.padLeft(2, '0'),
        style: context.text.labelMedium?.copyWith(color: c.inkMuted),
      ),
      title: Text(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.text.titleMedium
            ?.copyWith(color: c.ink, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        [
          track.artist,
          if (track.durationSec > 0) track.formattedDuration,
          if (chosen) '→ ${selected.title}',
        ].join('  ·  '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.text.bodySmall?.copyWith(color: c.inkMuted),
      ),
      trailing: chosen
          ? IconButton(
              tooltip: 'Undo selection',
              icon: const Icon(Icons.undo_rounded),
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        if (entry.direct case final original?) {
                          _choices[i] = original;
                        } else {
                          _choices.remove(i);
                        }
                      }),
            )
          : Text(
              label,
              style: context.text.labelMedium
                  ?.copyWith(color: color, fontWeight: FontWeight.w700),
            ),
      onTap: _busy ? null : () => _choose(i),
    );
  }
}

class _VersionPicker extends StatefulWidget {
  const _VersionPicker({
    required this.entry,
    required this.library,
    required this.selected,
    required this.probe,
  });

  final OfflineEntry entry;
  final SongIndex library;
  final MediaTrack? selected;
  final Future<bool> Function(String) probe;

  @override
  State<_VersionPicker> createState() => _VersionPickerState();
}

class _VersionPickerState extends State<_VersionPicker> {
  String _query = '';
  bool _checking = false;
  String? _error;

  Future<void> _select(MediaTrack track) async {
    setState(() => _checking = true);
    final readable = await widget.probe(track.localFilePath);
    if (!mounted) return;
    if (readable) {
      Navigator.of(context).pop(track);
    } else {
      setState(() {
        _checking = false;
        _error = 'Couldn’t open this file. Try another version.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final original = widget.entry.original;
    final versions = _query.isEmpty
        ? <MediaTrack>{
            if (widget.selected case final track?) track,
            ...widget.entry.options,
          }.toList()
        : widget.library
            .find(_query, SongSource.all)
            .map((e) => e.track)
            .where((t) => t.isLocal && !t.isLive)
            .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: CustomScrollView(
          shrinkWrap: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverList.list(
              children: [
                Text(
                  'Choose a local file',
                  style: context.text.titleLarge
                      ?.copyWith(color: c.ink, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  '${original.title} · ${original.artist} · ${original.formattedDuration}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),
                TextField(
                  onChanged: (s) => setState(() {
                    _query = s.trim();
                    _error = null;
                  }),
                  decoration: const InputDecoration(
                    hintText: 'Search device and downloads',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: c.danger)),
                if (versions.isEmpty)
                  Text(
                    _query.isEmpty
                        ? 'Search by title or artist to choose a replacement.'
                        : 'No local results.',
                  ),
                const SizedBox(height: 12),
              ],
            ),
            SliverList.builder(
              itemCount: versions.length,
              itemBuilder: (context, i) {
                final t = versions[i];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      [
                        t.artist,
                        if (t.album.isNotEmpty) t.album,
                        t.formattedDuration,
                        if (t.isLosslessAvailable) 'Lossless',
                      ].join(' · '),
                      t.localFilePath,
                    ].join('\n'),
                    style: context.text.bodySmall?.copyWith(color: c.inkMuted),
                  ),
                  trailing: Icon(
                    widget.selected == t
                        ? Icons.check_circle_rounded
                        : Icons.add_circle_outline_rounded,
                    color: c.accent,
                  ),
                  onTap: _checking ? null : () => _select(t),
                );
              },
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
          ],
        ),
      ),
    );
  }
}
