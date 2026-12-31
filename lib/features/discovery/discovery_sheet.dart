import '../../shared/widgets/classic_heading.dart';
import '../../shared/widgets/classic_backdrop.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/music_style.dart';
import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/taste/discovery.dart';
import '../../core/taste/user_taste_profiler.dart';
import '../../core/theme/skift_theme.dart';

class DiscoverySheet extends ConsumerStatefulWidget {
  const DiscoverySheet({this.track, super.key});
  final MediaTrack? track;

  static Future<void> show(BuildContext context, [MediaTrack? track]) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: context.modalSheetColor,
        builder: (_) => DiscoverySheet(track: track),
      );

  @override
  ConsumerState<DiscoverySheet> createState() => _DiscoverySheetState();
}

class _DiscoverySheetState extends ConsumerState<DiscoverySheet> {
  double? slider;
  String? error;
  Future<void> update(Future<void> operation) async {
    try {
      await operation;
      if (mounted && error != null) setState(() => error = null);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Couldn’t save that change. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(discoveryProvider);
    final controller = ref.read(discoveryProvider.notifier);
    final track = widget.track;
    final tokens = context.tokens;
    final value = slider ?? d.balance.toDouble();
    final choice = d.feedback[track?.id]?.choice;
    final credits = track == null
        ? <String>[]
        : [...UserTasteProfiler.extractArtists(track.artist)];
    if (track != null && credits.isEmpty && track.artist.trim().isNotEmpty) {
      credits.add(track.artist);
    }
    final artist = credits.firstOrNull;
    final hidden = artist != null && d.hidden.containsKey(artistKey(artist));
    final tracking =
        ref.watch(appSettingsProvider.select((s) => s.miscShareListeningStats));
    final reasons = track == null
        ? const <String>[]
        : ref.watch(discoveryRankerProvider).explain(track).reasons;
    Widget option(String label, IconData icon, FeedbackChoice kind) {
      final selected = choice == kind;
      return ListTile(
        key: Key('discovery_${kind.name}'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(label),
        selected: selected,
        selectedColor: tokens.accent,
        trailing: selected ? const Icon(Icons.check_circle_rounded) : null,
        onTap: () => update(controller.rate(track!, kind)),
      );
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .83),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          children: [
            tokens.isClassic ? const ClassicHeading('Discovery controls', size: 25)
                : Text(
              'Discovery controls',
              style: context.text.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (error != null)
              Text(error!, style: TextStyle(color: tokens.coral)),
            if (track != null) ...[
              const SizedBox(height: 8),
              Text(
                '${context.musicTitle(track.title)} · ${context.musicArtist(track.artist)}',
                style:
                    context.text.titleMedium?.copyWith(color: tokens.inkMuted),
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Why am I hearing this?'),
                childrenPadding: const EdgeInsets.only(bottom: 14),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(reasons.join(' ')),
                  const SizedBox(height: 6),
                  Text(
                    'These are Skift’s ranking signals. The music service supplies the original selection. Search and manual queues keep their order.',
                    style: context.text.bodySmall
                        ?.copyWith(color: tokens.inkMuted),
                  ),
                ],
              ),
              option(
                'More like this',
                Icons.thumb_up_outlined,
                FeedbackChoice.more,
              ),
              option(
                'Less like this',
                Icons.thumb_down_outlined,
                FeedbackChoice.less,
              ),
              if (artist != null)
                ListTile(
                  key: const Key('discovery_hide'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_off_outlined),
                  title: Text(hidden ? 'Unhide artist' : 'Hide this artist'),
                  subtitle: Text(context.musicArtist(artist)),
                  onTap: () => update(controller.toggleArtist(artist)),
                ),
              option(
                'Exclude from taste profile',
                Icons.remove_circle_outline_rounded,
                FeedbackChoice.exclude,
              ),
              Text(
                'Choose one signal per song. Tap again to clear it. Excluding a song keeps it in your library and history.',
                style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
              ),
              const Divider(height: 32),
            ],
            const SizedBox(height: 12),
            Text(
              'Discovery balance',
              style: context.text.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Slider(
              key: const Key('discovery_balance'),
              value: value,
              min: 0,
              max: 100,
              divisions: 10,
              semanticFormatterCallback: (v) =>
                  '${v.round()} percent adventurous',
              onChanged: (v) => setState(() => slider = v),
              onChangeEnd: (v) {
                setState(() => slider = null);
                update(controller.setBalance(v.round()));
              },
            ),
            const Row(
              children: [
                Expanded(child: Text('Familiar')),
                Expanded(child: Text('Adventurous', textAlign: TextAlign.end)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Adjust the mix of familiar and new artists on Home and in autoplay.',
              style: context.text.bodySmall?.copyWith(color: tokens.inkMuted),
            ),
            SwitchListTile(
              key: const Key('discovery_private'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Private listening'),
              subtitle: const Text(
                'Pause history, stats, scrobbling and queue saves until you turn this off or restart. Streaming services still receive playback requests.',
              ),
              value: d.private,
              onChanged: controller.privateMode,
            ),
            if (d.private)
              Text(
                'Start a new queue or load a saved session after leaving private mode to resume queue saves.',
                style: context.text.bodySmall,
              ),
            SwitchListTile(
              key: const Key('discovery_adaptive'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Adaptive recommendations'),
              subtitle: Text(
                d.private || !tracking
                    ? 'Paused while listening history is off or private.'
                    : 'Use recent plays and time of day on Home and in autoplay. Frequently skipped or repeated songs move down.',
              ),
              value: d.adaptive,
              onChanged: (enabled) => update(controller.setAdaptive(enabled)),
            ),
            if (d.hidden.isNotEmpty || d.feedback.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Manage preferences'),
                children: [
                  for (final name in d.hidden.values)
                    ListTile(
                      title: Text(context.musicArtist(name)),
                      subtitle: const Text('Hidden artist'),
                      trailing: TextButton(
                        onPressed: () => update(controller.toggleArtist(name)),
                        child: const Text('Unhide'),
                      ),
                    ),
                  for (final e in d.feedback.entries)
                    ListTile(
                      title: Text(
                        context.musicTitle(e.value.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle:
                          Text('${context.musicArtist(e.value.artist)} · ${switch (e.value.choice) {
                        FeedbackChoice.more => 'More like this',
                        FeedbackChoice.less => 'Less like this',
                        FeedbackChoice.exclude => 'Excluded',
                      }}'),
                      trailing: IconButton(
                        tooltip: 'Clear preference',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => update(controller.resetTrack(e.key)),
                      ),
                    ),
                ],
              ),
          ],
        ).withClassicArt(context),
      ),
    );
  }
}
