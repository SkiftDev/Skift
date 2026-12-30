part of 'boombox_player.dart';

String _runtime(int sec) =>
    '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

ButtonStyle get _primary => FilledButton.styleFrom(
      backgroundColor: _lime,
      foregroundColor: _ink,
      textStyle: _caption,
      minimumSize: const Size(0, 46),
    );

const _stampIcons = [
  CupertinoIcons.star_fill,
  CupertinoIcons.heart_fill,
  CupertinoIcons.bolt_fill,
  Icons.local_florist_rounded,
];

class _TapeArt extends StatelessWidget {
  const _TapeArt(this.tape, {this.sideB = false});
  final Mixtape tape;
  final bool sideB;

  @override
  Widget build(BuildContext context) {
    final color = tapeColors[tape.color];
    return AspectRatio(
      aspectRatio: 1.68,
      child: FittedBox(
        child: MediaQuery.withNoTextScaling(
          child: Container(
            width: 286,
            height: 170,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withAlpha(195), width: 2),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(color, _ink, .32)!,
                  Color.lerp(color, _ink, .75)!,
                  Color.lerp(color, _ink, .52)!,
                ],
              ),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(9, 7, 10, 9),
                  decoration: BoxDecoration(
                    color: _cream,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            color: _ink,
                            child: Text(sideB ? 'B' : 'A', style: _caption),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tape.name.isEmpty ? 'Untitled' : tape.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _caption.copyWith(
                                fontStyle: FontStyle.italic,
                                color: _ink,
                                fontSize: 18,
                              ),
                            ),
                          ),
                          Transform.rotate(
                            angle: -.18,
                            child: Icon(_stampIcons[tape.stamp],
                                size: 21, color: _ink),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Container(height: 4, color: _ink),
                      Container(height: 8, color: color),
                      Container(
                        height: 46,
                        color: _ink,
                        padding: const EdgeInsets.symmetric(horizontal: 19),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (int i = 0; i < 3; i++)
                              if (i == 1)
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'SKIFT  //  C${tape.minutes}',
                                      style: _caption.copyWith(
                                        fontSize: 11,
                                        letterSpacing: 1.1,
                                        color: color,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white30,
                                      width: 2,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.settings_rounded,
                                    color: _cream,
                                    size: 28,
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Icon(
                      Icons.add_circle,
                      color: Colors.black54,
                      size: 13,
                    ),
                    Container(
                      width: 156,
                      height: 23,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        border: Border.all(color: Colors.white30),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Icon(Icons.circle, size: 10, color: _ink),
                          Icon(Icons.circle, size: 7, color: _ink),
                          SizedBox(width: 16),
                          Icon(Icons.circle, size: 7, color: _ink),
                          Icon(Icons.circle, size: 10, color: _ink),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.add_circle,
                      color: Colors.black54,
                      size: 13,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

List<MediaTrack> _sources(WidgetRef ref) {
  final p = ref.read(audioControllerProvider);
  final taste = ref.read(listeningTasteProvider);
  final ids = <String>{};
  final library = ref.read(localLibraryProvider).tracks;
  return [
    if (p.currentTrack != null) p.currentTrack!,
    ...p.queue,
    ...library,
    for (final entry in [...taste.likedTracks, ...taste.history])
      entry.toMediaTrack(),
  ].where((t) => Mixtape.accepts(t) && ids.add(t.id)).toList();
}

class _Tapes extends ConsumerWidget {
  const _Tapes(this.collection, this.save, this.play, this.openPicks);
  final VoidCallback openPicks;
  final BoomBoxCollection collection;
  final VoidCallback save;
  final void Function(Mixtape, bool) play;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, {
    Mixtape? old,
  }) async {
    final songs = _sources(ref);
    final result = await showSkiftGlassFeatureModal<Mixtape>(
      context,
      barrierLabel: 'Dismiss tape editor',
      builder: (_) => _Editor(old, songs),
    );
    if (result == null || !context.mounted) return;
    collection.tapes.removeWhere((t) => t.id == result.id);
    collection.tapes.insert(0, result);
    save();
  }

  Future<void> _paste(BuildContext context, WidgetRef ref) async {
    try {
      final text = await Clipboard.getData(Clipboard.kTextPlain);
      if (!context.mounted) return;
      final tape = Mixtape.importLink(text?.text?.trim() ?? '', _sources(ref));
      await _edit(context, ref, old: tape);
    } on FormatException catch (e) {
      if (context.mounted) _notice(context, e.message);
    } catch (_) {
      if (context.mounted) _notice(context, 'Could not read your clipboard.');
    }
  }

  Future<void> _remove(BuildContext context, Mixtape tape) async {
    final remove = await showSkiftGlassFeatureModal<bool>(
      context,
      barrierLabel: 'Cancel deletion',
      builder: (dialog) => SkiftGlassFeatureModal(
        title: 'Delete tape?',
        subtitle: 'Your songs will stay in your library.',
        doneLabel: 'Cancel',
        children: [
          _MenuGroup([
            AppleXSettingsRow(
              title: 'Delete “${tape.name}”',
              leading: Icon(CupertinoIcons.trash, color: dialog.tokens.danger),
              destructive: true,
              trailing: const SizedBox.shrink(),
              onTap: () => Navigator.pop(dialog, true),
            ),
          ]),
        ],
      ),
    );
    if (remove == true && context.mounted) {
      collection.tapes.remove(tape);
      save();
    }
  }

  Future<void> _copy(BuildContext context, Mixtape tape) async {
    try {
      await Clipboard.setData(ClipboardData(text: tape.link));
      if (context.mounted) {
        _notice(
          context,
          'Link copied. In BoomBox, choose Tapes → Paste link. Local songs must be on both devices.',
        );
      }
    } catch (_) {
      if (context.mounted) _notice(context, 'Could not copy this tape.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tapes = collection.tapes;
    final loaded =
        ref.watch(audioControllerProvider.select((s) => s.fixedQueueId));
    void load(Mixtape t) => play(t, t.a.isEmpty);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: _primary,
                      onPressed: () => _edit(context, ref),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const FittedBox(
                          fit: BoxFit.scaleDown, child: Text('New tape')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _cream,
                        minimumSize: const Size(0, 46),
                        side: const BorderSide(color: Colors.white24),
                      ),
                      onPressed: () => _paste(context, ref),
                      icon: const Icon(Icons.link_rounded, size: 19),
                      label: const FittedBox(
                          fit: BoxFit.scaleDown, child: Text('Paste link')),
                    ),
                  ),
                ],
              ),
            ),
            if (tapes.isNotEmpty)
              DragTarget<Mixtape>(
                onAcceptWithDetails: (d) => load(d.data),
                builder: (_, items, __) => Container(
                  key: const Key('boombox_slot'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    color: items.isEmpty ? Colors.black38 : _lime.withAlpha(32),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: items.isEmpty ? Colors.white12 : _lime),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.move_to_inbox_outlined,
                        size: 20,
                        color: items.isEmpty ? _muted : _lime,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          items.isEmpty
                              ? 'Hold and drag a tape here to play'
                              : 'Release to load tape',
                          style: _hint.copyWith(
                              color: items.isEmpty ? _cream : _lime),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(top: 12, bottom: 28),
                itemCount: tapes.length + 1,
                itemBuilder: (context, i) {
                  if (i == tapes.length) {
                    return Column(
                      children: [
                        if (tapes.isEmpty) ...[
                          const SizedBox(height: 25),
                          SizedBox(
                            width: 222,
                            height: 153,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                for (final back in [true, false])
                                  Transform.translate(
                                    offset: back
                                        ? const Offset(12, -10)
                                        : const Offset(-10, 10),
                                    child: Transform.rotate(
                                      angle: back ? .11 : -.075,
                                      child: SizedBox(
                                        width: 182,
                                        child: _TapeArt(
                                          Mixtape(
                                            name: back
                                                ? 'Side B'
                                                : 'My first mix',
                                            a: const [],
                                            b: const [],
                                            color: back ? 4 : 1,
                                          ),
                                          sideB: back,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Make your first mixtape',
                            textAlign: TextAlign.center,
                            style: _caption.copyWith(fontSize: 21),
                          ),
                          const Padding(
                            padding: EdgeInsets.fromLTRB(22, 8, 22, 24),
                            child: Text(
                              'Choose songs for each side, pick a color and add a label.',
                              textAlign: TextAlign.center,
                              style: _hint,
                            ),
                          ),
                        ],
                        _PicksBanner(onTap: openPicks),
                      ],
                    );
                  }
                  final t = tapes[i];
                  final count = t.a.length + t.b.length;
                  final color = tapeColors[t.color];
                  final selected = t.id == loaded;
                  final art = _TapeArt(t, sideB: t.a.isEmpty);
                  return Padding(
                    key: ValueKey(t.id),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _Surface(
                      accent: color,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Flexible(
                                flex: 4,
                                child: LongPressDraggable<Mixtape>(
                                  data: t,
                                  feedback: Material(
                                    type: MaterialType.transparency,
                                    child: Transform.rotate(
                                        angle: -.11,
                                        child:
                                            SizedBox(width: 148, child: art)),
                                  ),
                                  childWhenDragging:
                                      Opacity(opacity: .3, child: art),
                                  child: Semantics(
                                    button: true,
                                    label: 'Play ${t.name}',
                                    child: GestureDetector(
                                        onTap: () => load(t), child: art),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                flex: 6,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      selected
                                          ? 'LOADED'
                                          : 'C${t.minutes}   /   $count ${count == 1 ? 'TRACK' : 'TRACKS'}',
                                      style: _caption.copyWith(
                                          fontSize: 10,
                                          letterSpacing: 1.1,
                                          color: color),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      t.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: _caption.copyWith(fontSize: 18),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      t.a.isEmpty || t.b.isEmpty
                                          ? 'Single side'
                                          : t.reverse
                                              ? 'Auto-Reverse'
                                              : 'Manual flip',
                                      style: _hint,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              for (final b in [false, true])
                                if ((b ? t.b : t.a).isNotEmpty)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 2),
                                      child: TextButton.icon(
                                        onPressed: () => play(t, b),
                                        icon: const Icon(
                                            Icons.play_arrow_rounded,
                                            size: 19),
                                        label: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'Side ${b ? 'B' : 'A'}   ${_runtime(Mixtape.seconds(b ? t.b : t.a))}',
                                          ),
                                        ),
                                        style: TextButton.styleFrom(
                                          foregroundColor: color,
                                          backgroundColor: color.withAlpha(22),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6),
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(11)),
                                        ),
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              IconButton(
                                tooltip: 'Edit tape',
                                onPressed: () => _edit(context, ref, old: t),
                                icon: const Icon(Icons.edit_outlined, size: 20),
                              ),
                              IconButton(
                                tooltip: 'Copy tape link',
                                onPressed: () => _copy(context, t),
                                icon: const Icon(Icons.link_rounded, size: 21),
                              ),
                              IconButton(
                                tooltip: 'Delete tape',
                                onPressed: () => _remove(context, t),
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 20, color: _muted),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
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
