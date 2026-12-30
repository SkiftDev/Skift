import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Library-only artwork. Other screens retain the user's selected icon family.
enum LibraryGlyph {
  liked(
    '<path d="M14 24C11 21.8 2.6 15.6 2.6 9.5A6.1 6.1 0 0 1 14 6.5a6.1 6.1 0 0 1 11.4 3C25.4 15.6 17 21.8 14 24Z"/>',
  ),
  downloads(
    '<circle cx="14" cy="14" r="11.1"/><path d="M14 7.8V20m-5-5 5 5 5-5"/>',
  ),
  device(
    '<path d="M2.4 8a3 3 0 0 1 3-3H10c2 0 2 2.6 4 2.6h8.6a3 3 0 0 1 3 3v9.6a3 3 0 0 1-3 3H5.4a3 3 0 0 1-3-3ZM2.5 11h23"/>',
  ),
  playlists('<path d="M3 5.8h12M3 11.8h12M3 17.8h7"/>'
      '<path fill="black" stroke="none" d="M17.5 9.6q0-1.2 1.2-1.5l6.1-1.4q1-.2 1 .9v2.5q0 1-.9 1.2l-5.3 1.2v8.1c0 5-8 5.6-8 1.1 0-2.2 1.7-3 3.8-3.5l2.1-.5Z"/>'),
  smartPlaylists('<path d="M3 6h11M3 12h8M3 18h6"/>'
      '<path d="M18 10Q19 16 25 17Q19 18 18 24Q17 18 11 17Q17 16 18 10Z"/>'
      '<path d="M22 3v5m-2.5-2.5h5"/>'),
  journal('<rect x="5" y="3" width="18" height="22" rx="3"/>'
      '<path d="M3 9h4M3 14h4M3 19h4M16.5 16.5V9l3 1"/>'
      '<ellipse cx="14" cy="17" rx="3.4" ry="2.8" fill="black" stroke="none"/>'),
  sessions('<circle cx="14" cy="14" r="11.2"/>'
      '<path d="M7 12v4m3.5-7v10M14 6.5v15M17.5 10v8M21 12v4"/>'),
  radio('<circle cx="14" cy="12" r="2.6" fill="black" stroke="none"/>'
      '<path d="M9 7a7 7 0 0 0 0 10M19 7a7 7 0 0 1 0 10M6.1 4a11.2 11.2 0 0 0 0 16M21.9 4a11.2 11.2 0 0 1 0 16M14 13v11m-3.6 0h7.2"/>'),
  ytmusic(
      '<circle cx="14" cy="14" r="11.2"/><circle cx="14" cy="14" r="7.6" opacity=".55" stroke-width="1.4"/>'
      '<path fill="black" stroke="none" d="M11.6 10.2q0-.9.8-.45l6 3.8q.7.45 0 .9l-6 3.8q-.8.45-.8-.45Z"/>'),
  soundcloud(
    '<path d="M2 16v2m3-5v7m3-9v10m3-12v12m3-13a6.7 6.7 0 0 1 8.1 5 4 4 0 1 1 0 8H14Z"/>',
  ),
  recent(
    '<path d="M3.5 5.2v5.7h5.7M3.7 10.5a10.7 10.7 0 1 1 .6 8M14 8v6l4.4 2.7"/>',
  );

  const LibraryGlyph(this.paths);
  final String paths;

  static LibraryGlyph forAsset(String asset) => switch (asset) {
        'assets/icons/lib_liked.svg' => liked,
        'assets/icons/lib_downloads.svg' => downloads,
        'assets/icons/lib_device.svg' => device,
        'assets/icons/live_radio.svg' => radio,
        'assets/icons/yt_music.svg' => ytmusic,
        'assets/icons/soundcloud.svg' => soundcloud,
        _ => playlists,
      };
}

class LibraryIcon extends StatelessWidget {
  const LibraryIcon(this.glyph, {super.key, this.size = 36, this.color});
  final LibraryGlyph glyph;
  final double size;
  final Color? color;

  static Color ink(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Colors.white
          : Colors.black;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: SvgPicture.string(
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 28 28" '
          'fill="none" stroke="black" stroke-width="2" '
          'stroke-linejoin="round" stroke-linecap="round">${glyph.paths}</svg>',
          width: size * 0.78,
          height: size * 0.78,
          colorFilter: ColorFilter.mode(color ?? ink(context), BlendMode.srcIn),
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}
