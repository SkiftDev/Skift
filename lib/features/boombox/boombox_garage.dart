part of 'boombox_player.dart';

const _caption = TextStyle(
  fontFamily: 'Urbanist',
  fontWeight: FontWeight.w700,
  color: _cream,
  fontSize: 14,
);
const _hint = TextStyle(color: _muted, fontSize: 13, height: 1.4);

void _notice(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(text)));
}

Widget _colors(int selected, ValueChanged<int> change) => Wrap(
      children: [
        for (final (i, color) in tapeColors.indexed)
          Semantics(
            selected: i == selected,
            child: IconButton(
              tooltip: const [
                'Tangerine',
                'Ice',
                'Lime',
                'Pink',
                'Lilac',
                'Mint',
              ][i],
              style: IconButton.styleFrom(minimumSize: const Size.square(44)),
              onPressed: () => change(i),
              icon: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  border: Border.all(
                    color: i == selected ? _cream : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: i == selected
                    ? const Icon(Icons.check_rounded, color: _ink, size: 20)
                    : null,
              ),
            ),
          ),
      ],
    );

/// Opaque tinted panels avoid re-filtering live deck pixels on every frame.
class _Surface extends StatelessWidget {
  const _Surface({
    required this.child,
    required this.accent,
    this.padding = EdgeInsets.zero,
    super.key,
  });
  final Widget child;
  final Color accent;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(const Color(0xff22212c), accent, .07)!,
              const Color(0xff18171f),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withAlpha(24)),
        ),
        child: child,
      );
}

class _Garage extends StatelessWidget {
  const _Garage(
    this.collection,
    this.save, {
    required this.toggle,
    required this.preview,
  });
  final BoomBoxCollection collection;
  final VoidCallback save;
  final ValueChanged<bool>? toggle;
  final VoidCallback? preview;

  static const _finishSwatches = <List<Color>>[
    [Color(0xFFE7D6BA), Color(0xFFA79271)], // Champagne
    [Color(0xFFBAC8D4), Color(0xFF6B7F90)], // Steel
    [Color(0xFF544B5E), Color(0xFF211C28)], // Graphite
    [Color(0xFFD9929B), Color(0xFF8C414D)], // Rose
  ];

  @override
  Widget build(BuildContext context) {
    final look = collection.look;
    final activeAccent = collection.lightShow == LightShow.rgb
        ? const Color(0xFF00D9FF)
        : tapeColors[look.rings];

    void update(DeckLook next) {
      collection.looks[collection.slot] = next;
      save();
    }

    Widget section(
      String title,
      IconData icon,
      List<Widget> children, {
      Widget? trailing,
    }) =>
        _Surface(
          accent: activeAccent,
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, size: 20, color: activeAccent),
                  const SizedBox(width: 9),
                  Expanded(
                      child:
                          Text(title, style: _caption.copyWith(fontSize: 17))),
                  if (trailing != null) trailing,
                ],
              ),
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        );

    Widget selector(
      String label,
      List<String> labels,
      int current,
      ValueChanged<int> change,
    ) =>
        Padding(
          padding: const EdgeInsets.only(top: 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style:
                      _caption.copyWith(fontSize: 13, color: Colors.white70)),
              const SizedBox(height: 7),
              _SegmentedControl(
                values: labels,
                selected: current,
                accent: activeAccent,
                onChanged: change,
              ),
            ],
          ),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          section('Light Show', Icons.wb_iridescent_outlined, [
            LayoutBuilder(
              builder: (_, bounds) {
                final columns = bounds.maxWidth < 270 ? 2 : 3;
                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final mode in LightShow.values)
                      SizedBox(
                        width: (bounds.maxWidth - 6 * (columns - 1)) / columns,
                        child: _LightShowTile(
                          mode: mode,
                          selected: collection.lightShow == mode,
                          ringColor: tapeColors[look.rings],
                          onTap: () {
                            collection.lightShow = mode;
                            save();
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
            const Divider(height: 26, color: Colors.white12),
            SwitchListTile(
              key: const Key('boombox_explosion_switch'),
              contentPadding: EdgeInsets.zero,
              activeTrackColor: _lime,
              activeThumbColor: _ink,
              title: const Text('Bass Explosion', style: _caption),
              subtitle: Text(
                toggle == null
                    ? 'Reduce Motion is on'
                    : 'Move the deck with the beat',
                style: _hint,
              ),
              value: collection.bassExplosion && toggle != null,
              onChanged: toggle,
            ),
            if (preview != null)
              Row(
                children: [
                  Expanded(
                    child: _SegmentedControl(
                      values: const ['Soft', 'Full'],
                      selected: collection.softImpact ? 0 : 1,
                      accent: _lime,
                      onChanged: (i) {
                        collection.softImpact = i == 0;
                        save();
                      },
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('boombox_explosion_preview'),
                    style: TextButton.styleFrom(foregroundColor: _lime),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('Preview'),
                    onPressed: preview,
                  ),
                ],
              ),
          ]),
          const SizedBox(height: 12),
          section(
            'My builds',
            Icons.tune_rounded,
            [
              Row(
                children: [
                  for (final (i, label) in DeckLook.finishes.indexed)
                    Expanded(
                      child: _FinishTile(
                        label: label,
                        colors: _finishSwatches[i],
                        selected: look.finish == i,
                        onTap: () => update(look.copyWith(finish: i)),
                      ),
                    ),
                ],
              ),
              const Divider(height: 24, color: Colors.white12),
              Text('Speaker rings & dial',
                  style:
                      _caption.copyWith(fontSize: 13, color: Colors.white70)),
              const SizedBox(height: 4),
              _colors(look.rings, (i) => update(look.copyWith(rings: i))),
              selector(
                'Speaker grille',
                DeckLook.grilles,
                look.grille,
                (i) => update(look.copyWith(grille: i)),
              ),
              selector(
                'Cassette door',
                DeckLook.doors,
                look.door,
                (i) => update(look.copyWith(door: i)),
              ),
              selector(
                'Default meter',
                DeckLook.meters,
                look.meter,
                (i) => update(look.copyWith(meter: i)),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.restore_rounded, size: 18),
                label: const Text('Restore classic look'),
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                onPressed: () => update(const DeckLook()),
              ),
            ],
            trailing: SizedBox(
              width: 120,
              child: _SegmentedControl(
                values: const ['01', '02', '03'],
                selected: collection.slot,
                accent: activeAccent,
                compact: true,
                onChanged: (i) {
                  collection.slot = i;
                  save();
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          _Surface(
            accent: _blue,
            child: SwitchListTile(
              key: const Key('boombox_desk_charging'),
              activeTrackColor: _lime,
              activeThumbColor: _ink,
              title: const Text('Desk Mode', style: _caption),
              subtitle: const Text('Stay awake while charging in landscape',
                  style: _hint),
              value: collection.awakeCharging,
              onChanged: (v) {
                collection.awakeCharging = v;
                save();
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LightShowTile extends StatelessWidget {
  const _LightShowTile({
    required this.mode,
    required this.selected,
    required this.ringColor,
    required this.onTap,
  });

  final LightShow mode;
  final bool selected;
  final Color ringColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final swatch = switch (mode) {
      LightShow.rgb => Container(
          width: 18,
          height: 18,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(
              colors: [
                Color(0xFFFF1E56),
                Color(0xFFFF8A00),
                Color(0xFFE6FF2E),
                Color(0xFF00F5A0),
                Color(0xFF00D9FF),
                Color(0xFF6A4DFF),
                Color(0xFFFF2EE6),
                Color(0xFFFF1E56),
              ],
            ),
          ),
          child: Center(
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF14121C),
              ),
            ),
          ),
        ),
      LightShow.neon => Container(
          width: 18,
          height: 18,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [Color(0xFFFF42C0), Color(0xFF56D6FC)],
            ),
          ),
        ),
      LightShow.spectrum => Container(
          width: 18,
          height: 18,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: [Color(0xFFFF8249), Color(0xFF96DC62), Color(0xFF56D6FC)],
            ),
          ),
        ),
      LightShow.album => Icon(
          Icons.palette_rounded,
          size: 18,
          color: selected ? _lime : _cream.withValues(alpha: .82),
        ),
      LightShow.blackout => Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black,
            border: Border.all(color: Colors.white38, width: 1.4),
          ),
        ),
      LightShow.bass => Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ringColor,
            boxShadow: [
              BoxShadow(
                color: ringColor.withValues(alpha: .6),
                blurRadius: 8,
              ),
            ],
          ),
        ),
    };

    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 63,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: selected ? _lime.withAlpha(25) : Colors.white.withAlpha(10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected ? _lime.withAlpha(188) : Colors.transparent),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              swatch,
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  mode.label,
                  style: _caption.copyWith(
                      fontSize: 12, color: selected ? _lime : Colors.white70),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FinishTile extends StatelessWidget {
  const _FinishTile({
    required this.label,
    required this.colors,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final List<Color> colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(
            children: [
              Container(
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [colors.last, colors.first, colors.last],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: selected ? _cream : Colors.white12, width: 1.5),
                ),
                child: Center(
                  child: selected
                      ? const Icon(Icons.check_circle_rounded,
                          color: _ink, size: 19)
                      : null,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: _caption.copyWith(
                      fontSize: 11.5,
                      color: selected ? _cream : Colors.white60),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentedControl extends StatelessWidget {
  const _SegmentedControl({
    required this.values,
    required this.selected,
    required this.accent,
    required this.onChanged,
    this.compact = false,
  });

  final List<String> values;
  final int selected;
  final Color accent;
  final ValueChanged<int> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: compact ? 34 : 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(64),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected
                        ? accent.withAlpha(46)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    values[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Urbanist',
                      fontSize: compact ? 13 : 13.5,
                      fontWeight:
                          i == selected ? FontWeight.w800 : FontWeight.w600,
                      color:
                          i == selected ? accent : Colors.white.withAlpha(170),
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
