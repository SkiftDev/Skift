import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/taste/discovery.dart';
import '../../core/taste/smart_playlists.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/track_artwork.dart';
import '../explore/widgets/library_artwork.dart';
import 'discovery_sheet.dart';

final smartPlaylistsProvider = Provider.autoDispose<SmartPlaylists>((ref) {
  final taste = ref.watch(listeningTasteProvider);
  final device = ref.watch(localLibraryProvider.select((s) => s.tracks));
  final records =
      ref.watch(musicDownloadProvider.select((s) => s.downloads)).values;
  final timer = Timer(const Duration(minutes: 5), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return SmartPlaylists(
    now: DateTime.now(),
    likes: taste.likedTracks,
    history: taste.history,
    stats: ref.watch(listeningStatsProvider),
    profile: taste.profile,
    local: [...device, for (final record in records) record.toMediaTrack()],
    downloadedAt: {
      for (final record in records) record.trackId: record.downloadedAtEpochMs,
    },
    settings: ref.watch(discoveryProvider),
    offline: ref.watch(appSettingsProvider.select((s) => s.offlineMode)),
  );
});

const _icons = {
  SmartRule.forgotten: Icons.favorite_border_rounded,
  SmartRule.repeat: Icons.repeat_rounded,
  SmartRule.lossless: Icons.graphic_eq_rounded,
  SmartRule.night: Icons.nightlight_round,
  SmartRule.fresh: Icons.auto_awesome_rounded,
  SmartRule.offline: Icons.offline_pin_outlined,
  SmartRule.deep: Icons.album_outlined,
};

class SmartPlaylistsPage extends ConsumerWidget {
  const SmartPlaylistsPage({super.key});

  static Future<void> show(BuildContext context) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const SmartPlaylistsPage()),
      );

  static Future<void> edit(
    BuildContext context,
    WidgetRef ref, [
    SmartList? existing,
  ]) async {
    final result = await showModalBottomSheet<SmartList>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.modalSheetColor,
      builder: (_) => _Editor(existing: existing),
    );
    if (!context.mounted || result == null) return;
    try {
      await ref.read(discoveryProvider.notifier).saveList(result);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t save playlist.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(smartPlaylistsProvider);
    final settings = ref.watch(discoveryProvider);
    final tokens = context.tokens;
    final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
    Widget row(SmartList list) {
      final tracks = data.resolve(list);
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: Colors.transparent,
          shape: Border(
            bottom: BorderSide(
              color: tokens.ink.withAlpha(28),
              width: 0,
            ),
          ),
          child: ListTile(
            key: Key('smart_${list.id}'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 2),
            leading: Icon(_icons[list.rule], color: tokens.ink, size: 22),
            title: Text(
              list.name,
              style: context.text.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              _summary(context, list),
              style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${tracks.length}',
                  style: TextStyle(color: tokens.inkMuted, fontSize: 14),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: tokens.inkMuted,
                  size: 19,
                ),
              ],
            ),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => _Tracks(list: list)),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            tooltip: 'Discovery controls',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => DiscoverySheet.show(context),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          children: [
            CollectionHeading(
              'Smart playlists',
              offline
                  ? 'Showing songs available on this device.'
                  : 'Updated from your listening history.',
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('smart_create'),
              onPressed: () => edit(context, ref),
              style: tokens.useClassicPeach
                  ? FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      backgroundColor: tokens.classicControl,
                      foregroundColor: tokens.onClassicControl,
                    )
                  : collectionActionStyle(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create smart playlist'),
            ),
            if (settings.private)
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: const Text('Private listening is on'),
                onTap: () => DiscoverySheet.show(context),
              ),
            if (settings.lists.isNotEmpty) ...[
              _heading(context, 'Your rules'),
              for (final list in settings.lists) row(list),
            ],
            _heading(context, 'Made for you'),
            for (final rule in SmartRule.values)
              row(SmartList(rule.name, rule.title, rule)),
          ],
        ),
      ),
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(3, 22, 0, 12),
        child: Text(
          text,
          style: context.text.titleSmall?.copyWith(
            color: context.tokens.inkMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

String _summary(BuildContext context, SmartList list) => [
      list.rule.description,
      if (list.artist.isNotEmpty) context.musicArtist(list.artist),
      if (list.offlineOnly) 'On device',
    ].join(' · ');

class _Tracks extends ConsumerWidget {
  const _Tracks({required this.list});
  final SmartList list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = ref
        .watch(discoveryProvider)
        .lists
        .where((e) => e.id == list.id)
        .firstOrNull;
    final active = custom ?? list;
    final tracks = ref.watch(smartPlaylistsProvider).resolve(active);
    final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
    final tokens = context.tokens;
    final playing =
        ref.watch(audioControllerProvider.select((p) => p.currentTrack?.id));
    void play(MediaTrack t) {
      unawaited(
        ref.read(audioControllerProvider.notifier).playTrack(t, queue: tracks),
      );
    }

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        scrolledUnderElevation: 0,
        actions: [
          if (custom != null) ...[
            IconButton(
              tooltip: 'Edit rules',
              onPressed: () => SmartPlaylistsPage.edit(context, ref, custom),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Delete playlist',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final yes = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Delete playlist?'),
                    content: const Text(
                      'This removes the rule. Your music stays in your library.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (yes != true || !context.mounted) return;
                try {
                  await ref
                      .read(discoveryProvider.notifier)
                      .deleteList(custom.id);
                  if (context.mounted) Navigator.pop(context);
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Couldn’t delete playlist.'),
                      ),
                    );
                  }
                }
              },
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: tracks.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CollectionHeading(
                    active.name,
                    _summary(context, active),
                  ),
                  const SizedBox(height: 16),
                  if (tracks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Text(
                        offline
                            ? 'No matching songs available offline.'
                            : 'No matches yet. Songs will appear here as they meet the rule.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    FilledButton.icon(
                      icon: const Icon(Icons.play_arrow_rounded),
                      style: collectionActionStyle(),
                      label: Text('Play all · ${tracks.length}'),
                      onPressed: () => play(tracks.first),
                    ),
                  const SizedBox(height: 14),
                ],
              );
            }
            final t = tracks[i - 1];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: TrackArtwork(
                imageUrl: offline ? '' : t.artworkUrl,
                localPath: t.localCoverPath,
                seed: t.accentSeed,
                size: 46,
                radius: 10,
              ),
              title: Text(
                context.musicTitle(t.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                context.musicArtist(t.artist),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              selected: t.id == playing,
              selectedColor: tokens.accent,
              onTap: () => play(t),
              trailing: IconButton(
                tooltip: 'Discovery controls',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => DiscoverySheet.show(context, t),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({this.existing});
  final SmartList? existing;
  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  late SmartRule rule = widget.existing?.rule ?? SmartRule.fresh;
  late bool offline = widget.existing?.offlineOnly ?? false;
  late String artist = widget.existing?.artist ?? '';
  late String name = widget.existing?.name ?? '';
  final form = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    final list = SmartList(
      widget.existing?.id ?? '',
      name.trim(),
      rule,
      artist: artist.trim(),
      offlineOnly: offline,
    );
    final count = ref.watch(smartPlaylistsProvider).resolve(list).length;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'New smart playlist' : 'Edit rules',
                style: context.text.headlineSmall,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('smart_name'),
                initialValue: name,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Playlist name'),
                onChanged: (v) => name = v,
                validator: (v) {
                  final input = v?.trim().toLowerCase() ?? '';
                  if (input.isEmpty) return 'Enter a name.';
                  if (ref.read(discoveryProvider).lists.any(
                        (e) => e.id != list.id && e.name.toLowerCase() == input,
                      )) {
                    return 'Name already in use.';
                  }
                  return null;
                },
              ),
              DropdownButtonFormField<SmartRule>(
                initialValue: rule,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Rule'),
                items: [
                  for (final r in SmartRule.values)
                    DropdownMenuItem(value: r, child: Text(r.title)),
                ],
                onChanged: (v) => setState(() => rule = v ?? rule),
              ),
              const SizedBox(height: 8),
              Text(rule.description),
              const SizedBox(height: 14),
              TextFormField(
                initialValue: artist,
                decoration: const InputDecoration(
                  labelText: 'Artist contains (optional)',
                ),
                onChanged: (v) => setState(() => artist = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available offline only'),
                value: offline,
                onChanged: (v) => setState(() => offline = v),
              ),
              FilledButton(
                key: const Key('smart_save'),
                onPressed: () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(
                      context,
                      SmartList(
                        widget.existing?.id ??
                            DateTime.now().microsecondsSinceEpoch.toString(),
                        name.trim(),
                        rule,
                        artist: artist.trim(),
                        offlineOnly: offline,
                      ),
                    );
                  }
                },
                child: Text('Save playlist · $count matches'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
