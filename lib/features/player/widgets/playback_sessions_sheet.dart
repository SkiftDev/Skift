import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/audio/skift_audio_controller.dart';
import '../../../core/audio/playback_session.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import '../../../shared/widgets/track_artwork.dart';

import '../../explore/widgets/library_artwork.dart';

class PlaybackSessionsSheet extends ConsumerStatefulWidget {
  const PlaybackSessionsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: context.modalSheetColor,
      builder: (_) => const PlaybackSessionsSheet(),
    );
  }

  @override
  ConsumerState<PlaybackSessionsSheet> createState() => _SessionsState();
}

class _SessionsState extends ConsumerState<PlaybackSessionsSheet> {
  PlaybackSessions get _sessions =>
      ref.read(audioControllerProvider.notifier).sessions;
  bool _busy = true;
  String? _error;
  final _items = <String, PlaybackSession?>{};

  @override
  void initState() {
    super.initState();
    _run(() async {
      await _sessions.ready;
      if (mounted) await _sessions.flush(reportFailure: true);
    });
  }

  Future<void> _run(Future<void> Function() operation) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
    } on ArgumentError catch (error) {
      _error = error.message.toString();
    } on StateError catch (error) {
      _error = error.message;
    } catch (_) {
      _error = 'Couldn’t update sessions. Please try again.';
    }
    if (!mounted) return;
    _items.clear();
    for (final id in _sessions.names.keys) {
      _items[id] = _sessions.read(id);
    }
    setState(() => _busy = false);
  }

  Future<void> _edit({String? id}) async {
    var name = id == null ? '' : _sessions.names[id] ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(id == null ? 'Save session' : 'Rename session'),
        content: TextFormField(
          key: const Key('session_name'),
          initialValue: name,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Session name',
            hintText: 'Evening drive',
          ),
          onChanged: (value) => name = value,
          onFieldSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_session_name'),
            onPressed: () => Navigator.pop(context, name),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    await _run(
      () =>
          id == null ? _sessions.saveAs(result) : _sessions.rename(id, result),
    );
  }

  Future<void> _delete(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete session?'),
        content: Text(
          'Remove “${_sessions.names[id]}” from this device? Your music files will stay in your library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _run(() => _sessions.delete(id));
  }

  String _time(Duration value) {
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '${value.inMinutes}:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
    ref.listen(authProvider.select((s) => s.user?.id), (_, next) {
      if (mounted) Navigator.of(context).maybePop();
    });
    final entries = _sessions.names.entries.toList();
    final active = entries.indexWhere((item) => item.key == _sessions.active);
    if (active > 0) entries.insert(0, entries.removeAt(active));
    return SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .78),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 24),
          shrinkWrap: true,
          children: [
            const CollectionHeading(
              'Listening sessions',
              'Saved queues reopen paused at the last position.',
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              key: const Key('save_playback_session'),
              style: collectionActionStyle(),
              onPressed: _busy || !_sessions.canSave ? null : () => _edit(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Save as new session'),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_error!, style: TextStyle(color: tokens.coral)),
              ),
            if (!_busy && !_sessions.canSave)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _sessions.savesPaused
                      ? 'Queue saves are paused for private listening. Leave private mode and start a new queue or load a session to resume saving.'
                      : 'Play a song to start a new session.',
                ),
              ),
            for (final entry in entries) ...[
              const SizedBox(height: 12),
              _row(entry.key, entry.value, offline),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(String id, String name, bool offline) {
    final tokens = context.tokens;
    final item = _items[id];
    final accent = libraryAccent(context);
    final selected = id == _sessions.active && _sessions.canSave;
    final isNamed = id != SessionStore.automatic;
    final track = item?.current;
    return Material(
      color: Colors.transparent,
      shape: Border(
        bottom: BorderSide(
          color: tokens.ink.withAlpha(28),
          width: 0,
        ),
      ),
      child: ListTile(
        key: Key('session_$id'),
        contentPadding: EdgeInsets.zero,
        onTap: _busy || selected || item == null
            ? null
            : () async {
                await _run(() => _sessions.switchTo(id));
                if (mounted && _error == null) Navigator.of(context).pop();
              },
        leading: track == null
            ? const Icon(Icons.music_off_outlined)
            : TrackArtwork(
                imageUrl: offline ? '' : track.artworkUrl,
                localPath: track.localCoverPath,
                seed: track.accentSeed,
                size: 42,
                radius: 6,
              ),
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700, color: tokens.ink),
        ),
        subtitle: item == null
            ? const Text('Session unavailable')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.musicTitle(item.current.title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    [
                      if (selected) 'Active',
                      '${item.index + 1} of ${item.queue.length}',
                      _time(item.position),
                      if (item.shuffled) 'Shuffle',
                      if (item.repeat != PlaybackRepeatMode.off)
                        'Repeat ${item.repeat.name}',
                    ].join(' · '),
                    style: context.text.bodySmall?.copyWith(
                      color: selected ? accent : tokens.inkMuted,
                    ),
                  ),
                ],
              ),
        trailing: isNamed
            ? PopupMenuButton<String>(
                tooltip: 'Manage $name',
                enabled: !_busy,
                onSelected: (action) =>
                    action == 'rename' ? _edit(id: id) : _delete(id),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              )
            : null,
      ),
    );
  }
}
