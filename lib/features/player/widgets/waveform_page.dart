import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/music_style.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_theme.dart';
import 'waveform_scrubber.dart';
import 'waveform_state.dart';

class WaveformPage extends ConsumerWidget {
  const WaveformPage({super.key});

  static Future<void> show(BuildContext context) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const WaveformPage()),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final song =
        ref.watch(audioControllerProvider.select((s) => s.currentTrack));
    final duration =
        ref.watch(audioControllerProvider.select((s) => s.duration));
    final c = context.tokens;
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.canvas,
        foregroundColor: c.ink,
        title: const Text('Waveform & cues'),
      ),
      body: SafeArea(
        child: song == null || song.isLive || duration.inMilliseconds <= 0
            ? const Center(child: Text('Choose a song with a known duration.'))
            : _Editor(
                key: ValueKey(
                  (song.provider, song.id, song.cueStartMs, song.cueEndMs),
                ),
                cueKey: waveformCueKey(song),
                title: context.musicTitle(song.title),
                artist: context.musicArtist(song.artist),
                total: duration.inMilliseconds,
              ),
      ),
    );
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({
    super.key,
    required this.cueKey,
    required this.title,
    required this.artist,
    required this.total,
  });
  final String cueKey, title, artist;
  final int total;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  WaveformViewport view = const WaveformViewport();
  bool saving = false;

  void changeView(WaveformViewport next) => setState(() => view = next);

  void seek(int ms) {
    final target = ms.clamp(0, widget.total);
    final fraction = target / widget.total;
    if (fraction < view.start || fraction > view.end) {
      changeView(view.focus(view.zoom, fraction));
    }
    unawaited(
      ref
          .read(audioControllerProvider.notifier)
          .seek(Duration(milliseconds: target)),
    );
  }

  Future<void> edit(int ms, {String? existing}) async {
    if (saving) return;
    var label = existing ?? '';
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cue at ${waveformClock(ms, precise: true)}'),
        content: TextFormField(
          initialValue: label,
          maxLength: 48,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Label (optional)'),
          onChanged: (s) => label = s,
          onFieldSubmitted: (_) => Navigator.pop(ctx, 'save'),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              child: Text('Delete', style: TextStyle(color: ctx.tokens.danger)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    setState(() => saving = true);
    try {
      await ref.read(personalLibraryProvider.notifier).setCue(
            widget.cueKey,
            ms,
            action == 'delete' ? null : label,
          );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t save the cue.')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final controller = ref.read(audioControllerProvider.notifier);
    final playing =
        ref.watch(audioControllerProvider.select((s) => s.isPlaying));
    final overview = ref.watch(waveformProvider);
    final wave = overview.asData?.value;
    final cues = ref.watch(waveformCuesProvider(widget.cueKey));
    final times = cues.keys.where((ms) => ms <= widget.total).toList()..sort();
    final loaded = ref.watch(personalLibraryProvider.select((s) => s.loaded));
    final total = widget.total;
    final secondary = context.text.bodySmall?.copyWith(color: c.inkMuted);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
      itemCount: times.length + 1,
      itemBuilder: (context, index) {
        if (index > 0) {
          final ms = times[index - 1];
          final label = cues[ms]!;
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Text(
              waveformClock(ms, precise: true),
              style: context.text.labelMedium?.copyWith(
                color: c.accent,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            title: Text(
              label.isEmpty ? 'Cue $index' : label,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => seek(ms),
            trailing: IconButton(
              tooltip: 'Edit cue',
              onPressed: saving ? null : () => edit(ms, existing: label),
              icon: const Icon(Icons.more_horiz_rounded),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800, color: c.ink),
            ),
            const SizedBox(height: 4),
            Text(
              widget.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodyMedium?.copyWith(color: c.inkMuted),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: c.border),
              ),
              child: ValueListenableBuilder<Duration>(
                valueListenable: controller.positionListenable,
                builder: (context, position, _) {
                  final fraction =
                      (position.inMilliseconds / total).clamp(0.0, 1.0);
                  final timeStyle = context.text.labelSmall?.copyWith(
                    color: c.inkMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  );
                  return Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Zoom out',
                            onPressed: view.zoom <= 1
                                ? null
                                : () => changeView(
                                      view.focus(view.zoom / 2, view.at(.5)),
                                    ),
                            icon: const Icon(Icons.remove_rounded),
                          ),
                          TextButton(
                            onPressed: () =>
                                changeView(const WaveformViewport()),
                            child: Text(
                              '${view.zoom.toStringAsFixed(view.zoom % 1 == 0 ? 0 : 1)}×',
                            ),
                          ),
                          IconButton(
                            tooltip: 'Zoom in',
                            onPressed: view.zoom >= 16
                                ? null
                                : () => changeView(
                                      view.focus(view.zoom * 2, fraction),
                                    ),
                            icon: const Icon(Icons.add_rounded),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Center on playhead',
                            onPressed: () =>
                                changeView(view.focus(view.zoom, fraction)),
                            icon: const Icon(Icons.my_location_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      WaveformScrubber(
                        data: wave,
                        cues: cues,
                        progress: fraction,
                        duration: Duration(milliseconds: total),
                        viewport: view,
                        onViewChanged: changeView,
                        height: 128,
                        onSeekFraction: (f) => seek((f * total).round()),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            waveformClock((view.start * total).round()),
                            style: timeStyle,
                          ),
                          Text(
                            waveformClock((view.end * total).round()),
                            style: timeStyle,
                          ),
                        ],
                      ),
                      if (view.zoom > 1)
                        Slider(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          semanticFormatterCallback: (v) =>
                              waveformClock((v * total).round()),
                          value: view.start,
                          max: 1 - 1 / view.zoom,
                          onChanged: (v) =>
                              changeView(view.focus(view.zoom, v, anchor: 0)),
                        ),
                      const SizedBox(height: 12),
                      if (wave != null)
                        Wrap(
                          spacing: 16,
                          runSpacing: 6,
                          children: [
                            for (final (name, color) in [
                              ('Bass', waveformBass(dark)),
                              ('Mids', waveformMiddle(dark)),
                              ('Highs', waveformTreble(dark)),
                            ])
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.circle, color: color, size: 8),
                                  const SizedBox(width: 6),
                                  Text(name, style: secondary),
                                ],
                              ),
                          ],
                        )
                      else if (overview.isLoading)
                        const LinearProgressIndicator()
                      else
                        Text(
                          'Waveform unavailable. Seeking and cues still work.',
                          textAlign: TextAlign.center,
                          style: secondary,
                        ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                'Pinch to zoom · Drag to seek · Tap the zoom level to reset',
                textAlign: TextAlign.center,
                style: secondary,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Back 5 seconds',
                  onPressed: () => seek(
                    controller.positionListenable.value.inMilliseconds - 5000,
                  ),
                  icon: const Icon(Icons.replay_5_rounded),
                ),
                const SizedBox(width: 16),
                IconButton.filled(
                  tooltip: playing ? 'Pause' : 'Play',
                  iconSize: 34,
                  onPressed: controller.togglePlayPause,
                  icon: Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                ),
                const SizedBox(width: 16),
                IconButton(
                  tooltip: 'Forward 5 seconds',
                  onPressed: () => seek(
                    controller.positionListenable.value.inMilliseconds + 5000,
                  ),
                  icon: const Icon(Icons.forward_5_rounded),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              children: [
                Text(
                  'Saved cues',
                  style: context.text.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                ValueListenableBuilder<Duration>(
                  valueListenable: controller.positionListenable,
                  builder: (context, position, _) {
                    final ms = position.inMilliseconds.clamp(0, total);
                    return TextButton.icon(
                      key: const Key('waveform_add_cue'),
                      onPressed: !loaded || saving
                          ? null
                          : () => edit(ms, existing: cues[ms]),
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: Text('Add at ${waveformClock(ms, precise: true)}'),
                    );
                  },
                ),
              ],
            ),
            if (times.isEmpty)
              Text('Save a moment to jump back to it later.', style: secondary),
          ],
        );
      },
    );
  }
}
