import 'package:material_ui/material_ui.dart';

import '../../../core/models/radio_station.dart';
import '../../../shared/widgets/animated_playing_bars.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../deck/widgets/sound_lab_minimal_widgets.dart';
import 'radio_player.dart';

class RadioStationRow extends StatelessWidget {
  const RadioStationRow({
    required this.station,
    required this.isActive,
    required this.isPlaying,
    required this.isSaved,
    required this.onTap,
    required this.onToggleSave,
    this.onDelete,
    this.isBuffering = false,
    super.key,
  });

  final RadioStation station;
  final bool isActive;
  final bool isPlaying;
  final bool isSaved;
  final bool isBuffering;
  final VoidCallback? onTap;
  final VoidCallback onToggleSave;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final muted = SoundLabMinimalPalette.subtleText(context);
    final accent = radioAccent(context);
    final ink = SoundLabMinimalPalette.primaryText(context);
    final place = station.city.isNotEmpty
        ? station.city
        : station.state.isNotEmpty
            ? station.state
            : station.locationLabel;
    final detail = [
      if (isBuffering) 'Tuning in' else if (isPlaying) 'On air',
      place,
      if (station.techSpec != 'LIVE') station.techSpec,
    ].join('  ·  ');
    return Material(
      borderRadius: BorderRadius.circular(16),
      color: isActive ? accent.withAlpha(22) : Colors.transparent,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isBuffering ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              const SizedBox(width: 6),
              Stack(
                alignment: Alignment.center,
                children: [
                  if (station.favicon.isNotEmpty)
                    TrackArtwork(
                      imageUrl: station.favicon,
                      seed: station.name.hashCode,
                      size: 48,
                      radius: 13,
                      isLive: true,
                    )
                  else
                    _StationMonogram(station: station),
                  if (isActive)
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.black.withAlpha(145),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      alignment: Alignment.center,
                      child: isBuffering
                          ? const Icon(
                              Icons.hourglass_top_rounded,
                              color: Colors.white,
                              size: 19,
                            )
                          : isPlaying
                              ? const AnimatedPlayingBars(
                                  color: radioPeach,
                                  width: 19,
                                  height: 17,
                                )
                              : const Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.white,
                                ),
                    ),
                ],
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      station.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.25,
                        color: isActive ? accent : ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: isSaved ? 'Unsave station' : 'Save station',
                onPressed: onToggleSave,
                icon: Icon(
                  isSaved
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: isSaved ? accent : muted,
                  size: 21,
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Delete stream',
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: muted,
                    size: 21,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StationMonogram extends StatelessWidget {
  const _StationMonogram({required this.station});
  final RadioStation station;

  static const _colors = [
    Color(0xFF9D3824),
    Color(0xFF5B4197),
    Color(0xFF145F64),
    Color(0xFF97395E),
    Color(0xFF234D8B),
    Color(0xFF98531D),
  ];

  @override
  Widget build(BuildContext context) {
    final words =
        station.name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty);
    final initials =
        words.take(2).map((s) => s.characters.first).join().toUpperCase();
    final color = _colors[station.stableKey.hashCode % _colors.length];
    return ExcludeSemantics(
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(color, Colors.white, .2)!,
              color,
              Color.lerp(color, Colors.black, .35)!,
            ],
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            initials.isEmpty ? 'FM' : initials,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              letterSpacing: -.5,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
