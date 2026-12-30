part of 'boombox_player.dart';

/// One translucent group inside the shared Audio Output glass sheet.
class _MenuGroup extends StatelessWidget {
  const _MenuGroup(this.rows);

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Material(
        color: SkiftGlassFeatureModal.cardFill(context),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i != 0)
                Divider(
                  height: .65,
                  thickness: .65,
                  indent: 54,
                  color: SkiftGlassFeatureModal.hairline(context),
                ),
              row,
            ],
          ],
        ),
      );
}

class _BoomBoxMenu extends StatelessWidget {
  const _BoomBoxMenu({
    required this.page,
    required this.collection,
    required this.activeTape,
    required this.explode,
    required this.haptics,
  });

  final int page;
  final BoomBoxCollection? collection;
  final Mixtape? activeTape;
  final bool explode, haptics;

  @override
  Widget build(BuildContext context) {
    final count = collection?.tapes.length ?? 0;
    final finish = DeckLook.finishes[collection?.look.finish ?? 0];

    Widget destination(int target, String key, String label, String detail) {
      final available = target == 0 || target == 3 || collection != null;
      final selected = page == target;
      return Semantics(
        selected: selected,
        enabled: available,
        child: AppleXSettingsRow(
          key: Key('boombox_more_$key'),
          title: label,
          subtitle: available ? detail : 'Collection unavailable',
          horizontalPadding: 12,
          trailing: selected
              ? Icon(CupertinoIcons.check_mark,
                  size: 19, color: context.tokens.accent)
              : null,
          onTap: !available
              ? null
              : () {
                  if (haptics) HapticFeedback.selectionClick();
                  Navigator.of(context).pop(target);
                },
        ),
      );
    }

    return SkiftGlassFeatureModal(
      key: const Key('boombox_more_modal'),
      title: 'More',
      children: [
        _MenuGroup([
          if (page != 0) destination(0, 'play', 'Play', 'Return to the deck'),
          destination(3, 'picks', 'BoomBox Picks',
              '${BoomBoxRadio.size} tracks · YouTube Music'),
          destination(
              1,
              'tapes',
              'Tapes',
              activeTape != null
                  ? '${activeTape!.name} loaded'
                  : count == 0
                      ? 'Create a mixtape'
                      : '$count ${count == 1 ? 'mixtape' : 'mixtapes'}'),
          destination(2, 'garage', 'Garage',
              explode ? '$finish · Bass FX on' : '$finish · Lighting & finish'),
        ]),
      ],
    );
  }
}

class _BassPlusLevels extends ConsumerWidget {
  const _BassPlusLevels();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (enabled, current) = ref.watch(audioFxProvider.select(
      (fx) => (fx.boomBoxBassPlus, fx.boomBoxBassPlusLevel),
    ));
    final ink = SkiftGlassFeatureModal.primaryInk(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SkiftGlassFeatureModal(
      key: const Key('boombox_bass_plus_modal'),
      title: 'Bass+ Level',
      subtitle: enabled ? 'Bass+ is on' : 'Applies when you turn on Bass+',
      children: [
        _MenuGroup([
          for (final level in BoomBoxBassPlusLevel.values)
            Semantics(
              selected: level == current,
              child: AppleXSettingsRow(
                key: Key('boombox_bass_plus_level_${level.id}'),
                horizontalPadding: 12,
                title: level.label,
                subtitle:
                    '${level.bassPercent}% bass · ${level.treblePercent}% treble',
                leading: SizedBox.square(
                  dimension: 30,
                  child: Center(
                    child: CustomPaint(
                      size: const Size(23, 20),
                      painter: _BassPlusIcon(
                        active: current == level,
                        core: dark
                            ? level.color
                            : Color.lerp(level.color, Colors.black, .36)!,
                        glow: level.color,
                        badgeColor: ink,
                        intensity: level.index /
                            (BoomBoxBassPlusLevel.values.length - 1),
                      ),
                    ),
                  ),
                ),
                trailing: Icon(
                  current == level
                      ? CupertinoIcons.check_mark_circled_solid
                      : CupertinoIcons.circle,
                  size: 20,
                  color: current == level ? ink : ink.withAlpha(75),
                ),
                onTap: () {
                  if (ref.read(appSettingsProvider).hapticsEnabled) {
                    HapticFeedback.selectionClick();
                  }
                  ref
                      .read(audioFxProvider.notifier)
                      .setBoomBoxBassPlusLevel(level);
                },
              ),
            ),
        ]),
        const SizedBox(height: 12),
        Center(
          child: Text(
            'Default · ${BoomBoxBassPlusLevel.xHigh.label}',
            style: context.text.bodySmall?.copyWith(
              color: SkiftGlassFeatureModal.mutedInk(context),
            ),
          ),
        ),
      ],
    );
  }
}

class _BoomBoxQueue extends ConsumerWidget {
  const _BoomBoxQueue({required this.canShuffle});
  final bool canShuffle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (track, artwork, isShuffled, empty) = ref.watch(
      audioControllerProvider.select((p) => (
            p.currentTrack,
            p.currentTrack?.effectiveArtwork ?? '',
            p.isShuffled,
            p.queue.isEmpty,
          )),
    );
    final audio = ref.read(audioControllerProvider.notifier);
    final cover = track == null || artwork.isEmpty
        ? null
        : ref.watch(_coverAtmosphere((track, artwork))).valueOrNull;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = cover?.toButtonPalette();
    final accent = (dark ? palette?.accent : palette?.accentLight) ??
        context.tokens.accent;

    void haptic() {
      if (ref.read(appSettingsProvider).hapticsEnabled) {
        HapticFeedback.selectionClick();
      }
    }

    void close() {
      if (ModalRoute.isCurrentOf(context) != true) return;
      haptic();
      Navigator.pop(context);
    }

    return Material(
      type: MaterialType.transparency,
      child: PlayerQueueDrawer(
        key: const Key('boombox_queue_modal'),
        atmosphere: cover ?? CoverAtmosphere.defaultObsidian,
        accent: accent,
        elevatedBg: palette == null
            ? context.tokens.surfaceHigh
            : accent.withAlpha(dark ? 64 : 44),
        isShuffled: isShuffled,
        headerAction: empty
            ? IconButton(
                tooltip: 'Find music',
                icon: const Icon(CupertinoIcons.search, size: 21),
                onPressed: () => Navigator.pop(context, true),
              )
            : null,
        onToggleShuffle: !canShuffle
            ? null
            : () {
                haptic();
                audio.toggleShuffle();
              },
        onClose: close,
        onReorderQueue: audio.reorderQueue,
        onSelectQueueTrack: (song) {
          final playback = ref.read(audioControllerProvider);
          final index = playback.queue.indexWhere((t) => identical(t, song));
          if (index >= 0 && index != playback.queueIndex) {
            unawaited(audio.skipToQueueItem(index));
          }
          close();
        },
      ),
    );
  }
}
