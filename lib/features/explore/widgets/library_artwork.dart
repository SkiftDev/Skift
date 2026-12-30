import 'package:material_ui/material_ui.dart';

import '../../../core/providers/skift_providers.dart' show LibraryTab;
import '../../../core/theme/skift_theme.dart';
import 'library_icon.dart';
import 'library_motion.dart';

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
    required this.onSmart,
    required this.onJournal,
    required this.onSessions,
    this.minx = false,
  });
  final Map<LibraryTab, int> counts;
  final ValueChanged<LibraryTab> onOpen;
  final VoidCallback onSmart;
  final VoidCallback onJournal;
  final VoidCallback onSessions;
  final bool minx;

  @override
  Widget build(BuildContext context) {
    Widget category(LibraryTab section, {bool last = false}) {
      final id = !minx
          ? 'library_tab_${section.name}'
          : switch (section) {
              LibraryTab.ytmusic => 'minx_lib_source_ytm',
              LibraryTab.soundcloud => 'minx_lib_source_sc',
              _ => 'minx_lib_cat_${section.name}',
            };
      return LibraryMenuRow(
        key: Key(id),
        section: section,
        glyph: section.glyph,
        title: section.title,
        count: counts[section],
        divider: !last,
        onTap: () => onOpen(section),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 19),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _GroupLabel('Collections'),
          category(LibraryTab.liked),
          category(LibraryTab.downloads),
          category(LibraryTab.device),
          category(LibraryTab.playlists),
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
              fontSize: 13,
              fontWeight: FontWeight.w600,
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
  });
  final LibraryGlyph glyph;
  final LibraryTab? section;
  final String title;
  final int? count;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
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

class CollectionHeading extends StatelessWidget {
  const CollectionHeading(this.title, this.subtitle, {super.key});
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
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
