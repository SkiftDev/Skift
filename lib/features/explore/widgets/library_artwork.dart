import '../../../shared/widgets/classic_heading.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/skift_providers.dart' show LibraryTab, appSettingsProvider;
import '../../../core/theme/skift_theme.dart';
import 'library_icon.dart';
import 'library_motion.dart';
import 'library_mark.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const libraryCream = Color(0xFFFFEAC7);

Color libraryAccent(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? libraryCream
        : const Color(0xFF674A24);

extension LibrarySection on LibraryTab {
  LibraryGlyph get glyph => switch (this) {
        LibraryTab.liked => LibraryGlyph.liked,
        LibraryTab.downloads => LibraryGlyph.downloads,
        LibraryTab.device => LibraryGlyph.device,
        LibraryTab.playlists => LibraryGlyph.playlists,
        LibraryTab.radio => LibraryGlyph.radio,
        LibraryTab.ytmusic => LibraryGlyph.ytmusic,
        LibraryTab.soundcloud => LibraryGlyph.soundcloud,
      };

  String get filterHint => switch (this) {
        LibraryTab.ytmusic || LibraryTab.soundcloud => 'Filter saved songs',
        _ => 'Search ${title.toLowerCase()}',
      };

  String get title => switch (this) {
        LibraryTab.liked => 'Liked Songs',
        LibraryTab.downloads => 'Downloads',
        LibraryTab.device => 'Device Files',
        LibraryTab.playlists => 'Playlists',
        LibraryTab.radio => 'Saved Radio',
        LibraryTab.ytmusic => 'YouTube Music',
        LibraryTab.soundcloud => 'SoundCloud',
      };
}

/// Only the label and symbol move. Counts and actions stay in their own rows.
class LibraryLabel extends StatelessWidget {
  const LibraryLabel(this.glyph, this.title, {super.key, this.heading = false});
  final LibraryGlyph glyph;
  final String title;
  final bool heading;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (heading && context.tokens.isClassic)
          LibraryMark(glyph, size: 31)
        else
          LibraryIcon(
            glyph,
            size: heading ? 26 : 28,
            color: heading ? Colors.white : null,
          ),
        SizedBox(width: heading ? 6 : 11),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: heading ? Colors.white : context.tokens.ink,
              fontFamily: 'Urbanist',
              fontSize: heading ? 22 : 17,
              shadows: heading
                  ? const [Shadow(color: Colors.black54, blurRadius: 7)]
                  : null,
              letterSpacing: heading ? -.27 : -.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class LibraryMenu extends StatelessWidget {
  const LibraryMenu({
    super.key,
    required this.counts,
    required this.onOpen,
    this.onPrepare,
    this.onPrepareEnd,
    required this.onSmart,
    required this.onJournal,
    required this.onSessions,
    this.minx = false,
  });
  final Map<LibraryTab, int> counts;
  final ValueChanged<LibraryTab> onOpen;
  final ValueChanged<LibraryTab>? onPrepare;
  final VoidCallback? onPrepareEnd;
  final VoidCallback onSmart;
  final VoidCallback onJournal;
  final VoidCallback onSessions;
  final bool minx;

  @override
  Widget build(BuildContext context) {
    final classic = !minx && context.tokens.isClassic;
    Widget category(LibraryTab section,
        {bool last = false, bool tile = false}) {
      final id = !minx
          ? 'library_tab_${section.name}'
          : switch (section) {
              LibraryTab.ytmusic => 'minx_lib_source_ytm',
              LibraryTab.soundcloud => 'minx_lib_source_sc',
              _ => 'minx_lib_cat_${section.name}',
            };
      final row = LibraryMenuRow(
        tile: tile,
        key: Key(id),
        section: section,
        glyph: section.glyph,
        title: section.title,
        count: counts[section],
        divider: !last,
        onTap: () => onOpen(section),
      );
      if (onPrepare == null) return row;
      return Listener(
        onPointerDown: (_) => onPrepare!(section),
        onPointerUp: (_) => onPrepareEnd?.call(),
        onPointerCancel: (_) => onPrepareEnd?.call(),
        onPointerMove: (event) {
          if (event.delta.distanceSquared > 4) onPrepareEnd?.call();
        },
        child: row,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 19),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _GroupLabel('Collections'),
          if (classic) const SizedBox(height: 5),
          if (classic) ...[
            LayoutBuilder(builder: (context, constraints) {
              final largeText = MediaQuery.textScalerOf(context).scale(19) > 21;
              final columns = largeText || constraints.maxWidth < 286
                  ? 1
                  : constraints.maxWidth >= 680
                      ? 4
                      : 2;
              final w = (constraints.maxWidth - 9 * (columns - 1)) / columns;
              return Wrap(spacing: 9, runSpacing: 9, children: [
                for (final tab in const [
                  LibraryTab.liked,
                  LibraryTab.downloads,
                  LibraryTab.device,
                  LibraryTab.playlists
                ])
                  SizedBox(width: w, child: category(tab, tile: true)),
              ]);
            }),
            const SizedBox(height: 16),
            const _GroupLabel('Listening'),
          ] else ...[
            category(LibraryTab.liked),
            category(LibraryTab.downloads),
            category(LibraryTab.device),
            category(LibraryTab.playlists),
          ],
          LibraryMenuRow(
            key: const Key('library_smart_playlists'),
            glyph: LibraryGlyph.smartPlaylists,
            title: 'Smart playlists',
            onTap: onSmart,
          ),
          LibraryMenuRow(
            key: const Key('library_journal'),
            glyph: LibraryGlyph.journal,
            title: 'Listening journal',
            onTap: onJournal,
          ),
          LibraryMenuRow(
            key: const Key('library_sessions'),
            glyph: LibraryGlyph.sessions,
            title: 'Listening sessions',
            onTap: onSessions,
          ),
          category(LibraryTab.radio, last: true),
          const SizedBox(height: 16),
          const _GroupLabel('Streaming Sources'),
          category(LibraryTab.ytmusic),
          category(LibraryTab.soundcloud, last: true),
        ],
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(1, 5, 0, 4),
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              color: context.tokens.inkMuted,
              fontSize: context.tokens.isClassic ? 14 : 13,
              fontWeight: context.tokens.isClassic ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      );
}

class LibraryMenuRow extends StatelessWidget {
  const LibraryMenuRow({
    super.key,
    required this.glyph,
    required this.title,
    required this.onTap,
    this.section,
    this.count,
    this.divider = true,
    this.tile = false,
  });
  final LibraryGlyph glyph;
  final LibraryTab? section;
  final String title;
  final int? count;
  final bool divider;
  final bool tile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (tokens.isClassic) return _ClassicLibraryEntry(row: this);
    final label = LibraryLabel(glyph, title);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 49),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: section == null
                          ? label
                          : LibrarySource(section: section!, child: label),
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      '$count',
                      style: TextStyle(
                        color: tokens.inkMuted,
                        fontSize: 14,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  const SizedBox(width: 9),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: tokens.inkMuted,
                  ),
                ],
              ),
            ),
            if (divider)
              Divider(
                height: 1,
                thickness: .5,
                indent: 39,
                color: tokens.ink.withAlpha(32),
              ),
          ],
        ),
      ),
    );
  }
}

class _ClassicLibraryEntry extends ConsumerStatefulWidget {
  const _ClassicLibraryEntry({required this.row});
  final LibraryMenuRow row;

  @override
  ConsumerState<_ClassicLibraryEntry> createState() =>
      _ClassicLibraryEntryState();
}

class _ClassicLibraryEntryState extends ConsumerState<_ClassicLibraryEntry> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final tokens = context.tokens;
    final still =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion)) ||
            MediaQuery.disableAnimationsOf(context);
    final tile = row.tile;
    final ink = tile ? const Color(0xff241c27) : tokens.ink;
    final delay = row.glyph.index * 28;
    final art = TweenAnimationBuilder<double>(
      duration: still ? Duration.zero : Duration(milliseconds: 560 + delay),
      tween: Tween(begin: still ? 1 : 0, end: 1),
      builder: (_, time, child) {
        final t = Interval(delay / (560 + delay), 1, curve: Curves.easeOutBack)
            .transform(time);
        return Transform.rotate(
          angle: (1 - t) * (row.glyph.index.isEven ? -.5 : .5),
          child: LibraryMark(row.glyph,
              size: tile ? 46 : 34, progress: t, onTint: tile),
        );
      },
    );
    final count = row.count;
    final title = Text(row.title,
        maxLines: tile ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontFamily: 'Urbanist',
            fontWeight: FontWeight.w800,
            fontSize: tile ? 19 : 17,
            letterSpacing: -.4,
            height: 1.14,
            color: ink));
    final label = tile
        ? title
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [art, const SizedBox(width: 12), Flexible(child: title)]);
    final source = row.section == null
        ? label
        : LibrarySource(section: row.section!, child: label);
    final countBadge = count == null
        ? const SizedBox.shrink()
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
                color: ink.withAlpha(19),
                borderRadius: BorderRadius.circular(18)),
            child: Text('$count',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontFamily: 'Urbanist',
                    color: ink.withAlpha(207),
                    fontSize: 13,
                    fontWeight: FontWeight.w700)));
    final shape = BorderRadius.circular(tile ? 23 : 17);
    return Padding(
      padding: EdgeInsets.only(bottom: tile ? 0 : 6),
      child: AnimatedScale(
        duration:
            still ? Duration.zero : Duration(milliseconds: _pressed ? 75 : 275),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        scale: _pressed && !still ? .968 : 1,
        child: Material(
          borderRadius: shape,
          color: tile ? row.glyph.swatch : tokens.surface,
          child: InkWell(
            borderRadius: shape,
            onTap: row.onTap,
            onHighlightChanged: (v) {
              if (mounted) setState(() => _pressed = v);
            },
            child: Padding(
              padding: tile
                  ? const EdgeInsets.fromLTRB(15, 11, 13, 14)
                  : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: tile
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [art, Flexible(child: countBadge)]),
                          const SizedBox(height: 10),
                          Row(children: [
                            Expanded(
                                child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: source)),
                            Icon(Icons.arrow_outward_rounded,
                                size: 17, color: ink.withAlpha(155))
                          ]),
                        ])
                  : Row(children: [
                      Expanded(
                          child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: source)),
                      if (count != null) ...[
                        const SizedBox(width: 4),
                        countBadge
                      ],
                      const SizedBox(width: 8),
                      Icon(Icons.arrow_outward_rounded,
                          size: 18, color: tokens.inkMuted),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

class CollectionHeading extends StatelessWidget {
  const CollectionHeading(this.title, this.subtitle, {super.key});
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          context.tokens.isClassic
              ? ClassicHeading(title, size: 26)
              : Text(
                  title,
                  style: TextStyle(
                    color: context.tokens.ink,
                    fontFamily: 'Urbanist',
                    fontSize: 23,
                    letterSpacing: -.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontSize: 13, color: context.tokens.inkMuted),
          ),
        ],
      );
}

const Color libraryButtonSurface = Color(0xF5FCF8FF);
const Color libraryButtonInk = Color(0xFF100D19);

ButtonStyle collectionActionStyle({
  double minHeight = 48,
  double fontSize = 16,
  EdgeInsetsGeometry padding =
      const EdgeInsets.symmetric(vertical: 10, horizontal: 22),
}) =>
    FilledButton.styleFrom(
      minimumSize: Size(0, minHeight),
      padding: padding,
      backgroundColor: libraryButtonSurface,
      foregroundColor: libraryButtonInk,
      disabledBackgroundColor: Colors.white24,
      disabledForegroundColor: Colors.white60,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      textStyle: TextStyle(
        fontFamily: 'Urbanist',
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
      ),
    );
