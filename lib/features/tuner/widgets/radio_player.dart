import 'package:material_ui/material_ui.dart';

import '../../../core/models/radio_station.dart';
import '../../../shared/widgets/animated_playing_bars.dart';

import '../../../core/theme/skift_theme.dart';
import 'classic_radio_art.dart';

const radioPeach = Color(0xFFFF9A5C);

Color radioAccent(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? radioPeach
        : const Color(0xFFAA430D);

/// Shared by the Classic and MinX directories. A station can be featured
/// before first playback, so selecting it and saving it use the same target.
class RadioPlayer extends StatelessWidget {
  const RadioPlayer({
    required this.station,
    required this.isCurrent,
    required this.isPlaying,
    required this.isBuffering,
    required this.isSaved,
    required this.onPlay,
    required this.onSave,
    required this.onShuffle,
    required this.reduceMotion,
    super.key,
  });

  final RadioStation station;
  final bool isCurrent;
  final bool isPlaying;
  final bool isBuffering;
  final bool isSaved;
  final VoidCallback onPlay;
  final VoidCallback onSave;
  final VoidCallback? onShuffle;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    // Avoid repeating the city in the heading and the location line.
    final city = station.city.trim();
    final suffix = ' $city';
    final name = city.isNotEmpty &&
            station.name.toLowerCase().endsWith(suffix.toLowerCase())
        ? station.name
            .substring(0, station.name.length - suffix.length)
            .trimRight()
        : station.name;
    final status = isBuffering
        ? 'TUNING IN'
        : isPlaying
            ? 'ON AIR'
            : isCurrent
                ? 'PAUSED'
                : 'FEATURED STATION';
    final action = isBuffering
        ? 'Tuning'
        : isPlaying
            ? 'Pause'
            : isCurrent
                ? 'Resume'
                : 'Tune in';
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 220);
    final classic = context.tokens.isClassic;
    const cream = Color(0xFFFFC59D);

    return LayoutBuilder(
      key: const Key('radio_hero_stage'),
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 520;
        final inset = wide ? 26.0 : 18.0;
        return ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: ColoredBox(
            color: const Color(0xFF211827),
            child: Stack(
              children: [
                if (classic) ...[
                  const Positioned.fill(
                    child: ColoredBox(color: Color(0xff453069)),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: constraints.maxWidth < 350 ||
                            MediaQuery.textScalerOf(context).scale(14) > 15
                        ? 54
                        : 0,
                    width: constraints.maxWidth * .42,
                    child: ClassicRadioArt(
                      key: ValueKey((station.stableKey, isPlaying)),
                      reduceMotion: reduceMotion,
                    ),
                  ),
                ] else ...[
                  Positioned.fill(
                    child: Image.asset(
                      'assets/illustrations/radio_sunset.webp',
                      fit: BoxFit.cover,
                      alignment: const Alignment(0.86, -0.55),
                      excludeFromSemantics: true,
                    ),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xD91A1121),
                            Color(0xA31A1121),
                            Color(0x001A1121),
                          ],
                          stops: [0, 0.42, 0.79],
                        ),
                      ),
                    ),
                  ),
                ],
                Padding(
                  padding: EdgeInsets.all(inset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (isPlaying && !isBuffering && !reduceMotion)
                            const AnimatedPlayingBars(
                              color: cream,
                              width: 17,
                              height: 14,
                            )
                          else
                            const Icon(
                              Icons.sensors_rounded,
                              size: 19,
                              color: cream,
                            ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              status,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: cream,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      FractionallySizedBox(
                        widthFactor: classic
                            ? .53
                            : wide
                                ? .58
                                : .70,
                        child: AnimatedSwitcher(
                          duration: duration,
                          switchInCurve: Curves.easeOut,
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [
                              ...previous,
                              if (current != null) current,
                            ],
                          ),
                          child: Column(
                            key: ValueKey(station.stableKey),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: wide
                                      ? 32
                                      : classic
                                          ? 27
                                          : 24,
                                  height: 1.08,
                                  letterSpacing: -0.65,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                classic
                                    ? station.locationLabel
                                    : station.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFEEE4E9),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: wide ? 26 : 18),
                      Row(
                        children: [
                          Flexible(child: _playButton(context, action)),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: onSave,
                            tooltip:
                                isSaved ? 'Unsave station' : 'Save station',
                            style: classic ? _classicStyle : _buttonStyle,
                            icon: AnimatedSwitcher(
                              duration: duration,
                              child: Icon(
                                isSaved
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                key: ValueKey(isSaved),
                                color: isSaved
                                    ? (classic
                                        ? const Color(0xffff9bb5)
                                        : radioPeach)
                                    : Colors.white,
                              ),
                            ),
                          ),
                          if (onShuffle != null) ...[
                            const SizedBox(width: 4),
                            IconButton.filled(
                              key: const Key('radio_surprise_button'),
                              onPressed: onShuffle,
                              tooltip: 'Surprise me',
                              style: classic ? _classicStyle : _buttonStyle,
                              icon: const Icon(Icons.shuffle_rounded),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _playButton(BuildContext context, String action) {
    const ink = Color(0xFF25151A);
    return Semantics(
      key: const Key('radio_hero_play_button'),
      button: true,
      child: Container(
        decoration: BoxDecoration(
          color: radioPeach,
          borderRadius: BorderRadius.circular(40),
        ),
        child: TextButton.icon(
          onPressed: isBuffering ? null : onPlay,
          style: TextButton.styleFrom(
            foregroundColor: ink,
            disabledForegroundColor: ink,
            minimumSize: const Size(90, 46),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: context.tokens.isClassic
                ? const EdgeInsets.fromLTRB(10, 0, 14, 0)
                : const EdgeInsets.fromLTRB(13, 0, 18, 0),
            shape: const StadiumBorder(),
          ),
          icon: isBuffering && !reduceMotion
              ? const SizedBox.square(
                  dimension: 19,
                  child: CircularProgressIndicator(strokeWidth: 2, color: ink),
                )
              : Icon(
                  isBuffering
                      ? Icons.hourglass_top_rounded
                      : isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                  size: 25,
                ),
          label: Text(
            action,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  static final _classicStyle = IconButton.styleFrom(
    backgroundColor: const Color(0xff614883),
    foregroundColor: Colors.white,
    minimumSize: const Size.square(44),
    iconSize: 21,
  );
  static final _buttonStyle = IconButton.styleFrom(
    backgroundColor: const Color(0xAD332937),
    foregroundColor: Colors.white,
    side: const BorderSide(color: Color(0x44FFFFFF)),
    minimumSize: const Size.square(44),
    iconSize: 21,
  );
}
