part of 'boombox_player.dart';

class _Editor extends StatefulWidget {
  const _Editor(this.old, this.songs);
  final Mixtape? old;
  final List<MediaTrack> songs;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _name = TextEditingController(text: widget.old?.name);
  late final _a = [...?widget.old?.a], _b = [...?widget.old?.b];
  late int _color = widget.old?.color ?? 0,
      _stamp = widget.old?.stamp ?? 0,
      _minutes = widget.old?.minutes ?? 60;
  late bool _reverse = widget.old?.reverse ?? true;
  late bool _sideB = _a.isEmpty && _b.isNotEmpty;
  List<MediaTrack> get _side => _sideB ? _b : _a;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Mixtape get _draft => Mixtape(
        id: widget.old?.id,
        name: _name.text.trim(),
        a: _a,
        b: _b,
        color: _color,
        stamp: _stamp,
        minutes: _minutes,
        reverse: _reverse,
      );

  void _change(VoidCallback change) => setState(() {
        _error = null;
        change();
      });

  Widget _options(
    List<String> values,
    int selected,
    ValueChanged<int> change, {
    List<IconData>? icons,
  }) {
    final ink = SkiftGlassFeatureModal.primaryInk(context);
    return SizedBox(
      width: double.infinity,
      child: CupertinoSlidingSegmentedControl<int>(
        groupValue: selected,
        backgroundColor: SkiftGlassFeatureModal.cardFill(context),
        thumbColor: ink.withAlpha(38),
        onValueChanged: (i) {
          if (i != null) _change(() => change(i));
        },
        children: {
          for (final (i, label) in values.indexed)
            i: SizedBox(
              height: 34,
              child: Center(
                child: icons == null
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child:
                            Text(label, style: _caption.copyWith(color: ink)),
                      )
                    : Icon(icons[i],
                        semanticLabel: label, color: ink, size: 18),
              ),
            ),
        },
      ),
    );
  }

  Future<void> _add() async {
    FocusScope.of(context).unfocus();
    final ids = {
      for (final t in [..._a, ..._b]) t.id,
    };
    final remaining = _minutes * 30 - Mixtape.seconds(_side);
    final picked = await showSkiftGlassFeatureModal<List<MediaTrack>>(
      context,
      barrierLabel: 'Cancel selection',
      builder: (_) => _Picker(
        widget.songs.where((t) => !ids.contains(t.id)).toList(),
        remaining,
      ),
    );
    if (picked != null && mounted) _change(() => _side.addAll(picked));
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final used = Mixtape.seconds(_side);
    final caption =
        _caption.copyWith(color: SkiftGlassFeatureModal.primaryInk(context));
    final hint =
        _hint.copyWith(color: SkiftGlassFeatureModal.mutedInk(context));
    return SkiftGlassFeatureModal(
      key: const Key('boombox_editor_modal'),
      maxHeight: 690,
      title: widget.old == null ? 'New mixtape' : 'Edit mixtape',
      doneLabel: 'Save tape',
      headerTrailing: IconButton(
        tooltip: 'Cancel',
        onPressed: () => Navigator.pop(context),
        icon: Icon(CupertinoIcons.xmark, color: caption.color, size: 17),
      ),
      onDone: () {
        if (draft.problem != null) {
          setState(() => _error = draft.problem);
          return;
        }
        Navigator.pop(context, draft);
      },
      children: [
        Center(
          child: SizedBox(
            width: 156,
            child: _TapeArt(draft, sideB: _sideB),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          style: caption,
          maxLength: 36,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => _change(() {}),
          decoration: InputDecoration(
            labelText: 'Tape name',
            labelStyle: hint,
            counterText: '',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        Center(child: _colors(_color, (i) => _change(() => _color = i))),
        const SizedBox(height: 6),
        _options(
          const ['Star', 'Heart', 'Lightning', 'Flower'],
          _stamp,
          (i) => _stamp = i,
          icons: _stampIcons,
        ),
        const SizedBox(height: 6),
        _options(
          [for (final m in tapeLengths) 'C$m'],
          tapeLengths.indexOf(_minutes),
          (i) => _minutes = tapeLengths[i],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Auto-Reverse', style: caption),
          subtitle: Text(
            'Play the other side once when this side ends.',
            style: hint,
          ),
          value: _reverse,
          activeThumbColor: _ink,
          activeTrackColor: _lime,
          inactiveThumbColor: Colors.white.withAlpha(235),
          inactiveTrackColor: Colors.black.withAlpha(115),
          trackOutlineColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? _lime
                : Colors.white.withAlpha(110),
          ),
          onChanged: (v) => _change(() => _reverse = v),
        ),
        Divider(color: SkiftGlassFeatureModal.hairline(context)),
        _options(
          ['Side A  ·  ${_a.length}', 'Side B  ·  ${_b.length}'],
          _sideB ? 1 : 0,
          (i) => _sideB = i == 1,
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: (used / draft.capacity).clamp(0, 1),
          backgroundColor: SkiftGlassFeatureModal.hairline(context),
          color: used > draft.capacity ? _orange : _lime,
        ),
        const SizedBox(height: 6),
        Text(
          '${_runtime(used)} of ${_minutes ~/ 2} min  ·  Other side ${_runtime(Mixtape.seconds(_sideB ? _a : _b))}',
          style: hint,
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _add,
            style: _primary,
            icon: const Icon(Icons.add),
            label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Add songs to Side ${_sideB ? 'B' : 'A'}')),
          ),
        ),
        for (final (i, t) in _side.indexed)
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}. ${t.title}',
                      style: caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${t.artist}  ·  ${_runtime(t.durationSec)}',
                      style: hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Move up',
                onPressed: i == 0
                    ? null
                    : () => _change(
                          () => _side.insert(i - 1, _side.removeAt(i)),
                        ),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
              IconButton(
                tooltip: 'Move to Side ${_sideB ? 'A' : 'B'}',
                icon: const Icon(Icons.swap_horiz_rounded),
                onPressed: () => _change(
                  () => (_sideB ? _a : _b).add(_side.removeAt(i)),
                ),
              ),
              IconButton(
                tooltip: 'Remove song',
                onPressed: () => _change(() => _side.removeAt(i)),
                icon: const Icon(Icons.remove_circle_outline_rounded),
              ),
            ],
          ),
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Text(_error!,
                style: hint.copyWith(color: context.tokens.danger)),
          ),
      ],
    );
  }
}

class _Picker extends StatefulWidget {
  const _Picker(this.songs, this.remaining);
  final List<MediaTrack> songs;
  final int remaining;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final _chosen = <MediaTrack>{};
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final left = widget.remaining - Mixtape.seconds(_chosen);
    final tracks = _query.isEmpty
        ? widget.songs
        : widget.songs
            .where(
              (t) => '${t.title} ${t.artist}'.toLowerCase().contains(_query),
            )
            .toList();
    final ink = SkiftGlassFeatureModal.primaryInk(context);
    final muted = SkiftGlassFeatureModal.mutedInk(context);
    return SkiftGlassFeatureModal(
      key: const Key('boombox_picker_modal'),
      title: 'Add songs',
      subtitle: '${_runtime(math.max(0, left))} left',
      headerTrailing: IconButton(
        tooltip: 'Cancel selection',
        onPressed: () => Navigator.pop(context),
        icon: Icon(CupertinoIcons.xmark, color: ink, size: 17),
      ),
      doneLabel: 'Add (${_chosen.length})',
      doneEnabled: _chosen.isNotEmpty,
      onDone: () => Navigator.pop(context, _chosen.toList()),
      children: [
        TextField(
          style: _caption.copyWith(color: ink),
          decoration: InputDecoration(
            hintText: 'Search songs or artists',
            hintStyle: _hint.copyWith(color: muted),
            prefixIcon: Icon(CupertinoIcons.search, color: muted),
          ),
          onChanged: (q) => setState(() => _query = q.trim().toLowerCase()),
        ),
        const SizedBox(height: 12),
        if (tracks.isEmpty)
          Text(
            widget.songs.isEmpty
                ? 'No more songs available. Play or queue a song with a known duration, then try again.'
                : 'No matches',
            textAlign: TextAlign.center,
            style: _hint.copyWith(color: muted),
          ),
      ],
      listSliver: SliverList.builder(
        itemCount: tracks.length,
        itemBuilder: (context, i) {
          final t = tracks[i];
          final selected = _chosen.contains(t);
          final fits = selected || left >= t.durationSec;
          return CheckboxListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
            activeColor: _lime,
            checkColor: _ink,
            title: Text(t.title,
                style: _caption.copyWith(color: ink),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            subtitle: Text(
              '${_runtime(t.durationSec)} · ${fits ? t.artist : 'Too long for this side'}',
              style: _hint.copyWith(color: muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            value: selected,
            onChanged: !fits
                ? null
                : (_) => setState(() {
                      if (selected) {
                        _chosen.remove(t);
                      } else {
                        _chosen.add(t);
                      }
                    }),
          );
        },
      ),
    );
  }
}
