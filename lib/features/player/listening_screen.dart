import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio/playback_session.dart';
import '../../core/theme/skift_theme.dart';
import '../../core/models/media_track.dart';
import '../../core/models/music_style.dart';
import '../../core/providers/skift_providers.dart';
import '../../shared/widgets/track_artwork.dart';

part 'apple_x_listening.dart';

/// A touch guard inside Skift. Never draws over or dismisses the device lock.
class ListeningScreen extends ConsumerStatefulWidget {
  const ListeningScreen({super.key});

  static Future<void> show(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(
          builder: (_) => const ListeningScreen(),
          fullscreenDialog: true,
        ),
      );

  @override
  ConsumerState<ListeningScreen> createState() => _ListeningScreenState();
}

class _ListeningScreenState extends ConsumerState<ListeningScreen> {
  late bool locked = ref.read(musicStyleProvider).startLocked;
  static const mint = Color(0xffbeffd5);

  @override
  Widget build(BuildContext context) {
    final style = ref.watch(musicStyleProvider);
    final (track, playing, duration, buffering) = ref.watch(
      audioControllerProvider.select(
        (s) => (s.currentTrack, s.isPlaying, s.duration, s.isBuffering),
      ),
    );
    final audio = ref.read(audioControllerProvider.notifier);
    final seekStep =
        ref.watch(appSettingsProvider.select((s) => s.seekStepSeconds));
    final animate = style.motion &&
        playing &&
        !MediaQuery.disableAnimationsOf(context) &&
        !ref.watch(appSettingsProvider.select((s) => s.reduceMotion));
    final live = track?.isLive ?? false;
    final hidden = style.lockDetails == LockDetails.hidden;
    final showCover = style.lockDetails == LockDetails.full && track != null;
    final hasTrack = track != null;
    final apple = context.tokens.isAppleX;
    final accent = apple || style.backdrop == ListeningBackdrop.black
        ? Colors.white
        : mint;
    final title = track == null
        ? 'Nothing playing'
        : hidden
            ? 'Skift'
            : style.title(track.title);
    final subtitle = track == null
        ? 'Choose a song to start'
        : hidden
            ? 'Private playback'
            : style.artist(track.artist);
    final timeline = hasTrack && !live && duration.inSeconds > 0
        ? ValueListenableBuilder<Duration>(
            valueListenable: audio.positionListenable,
            builder: (context, position, _) {
              final ms =
                  position.inMilliseconds.clamp(0, duration.inMilliseconds);
              return Column(
                children: [
                  LinearProgressIndicator(
                    value: ms / duration.inMilliseconds,
                    backgroundColor: Colors.white24,
                    minHeight: 4,
                    color: accent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 8),
                  DefaultTextStyle.merge(
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_elapsed(ms ~/ 1000)),
                        Text(
                          style.remaining
                              ? '−${_elapsed((duration.inMilliseconds - ms) ~/ 1000)}'
                              : _elapsed(duration.inSeconds),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          )
        : null;
    if (apple) {
      return PopScope(
        canPop: !locked,
        child: _AppleListening(
          title: title,
          artist: subtitle,
          track: track,
          playing: playing,
          buffering: buffering,
          animate: animate,
          locked: locked,
          onLock: () => setState(() => locked = true),
          onUnlock: _unlock,
          timeline: timeline,
          seekStep: seekStep,
        ),
      );
    }
    Widget action(String label, IconData icon, VoidCallback onTap) =>
        IconButton(
          tooltip: label,
          onPressed: onTap,
          icon: Icon(icon, size: 34, color: Colors.white),
        );

    return PopScope(
      canPop: !locked,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (style.backdrop == ListeningBackdrop.sleeve && showCover)
              ExcludeSemantics(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: _Cover(
                      track: track, size: 480, radius: 0, animate: animate),
                ),
              ),
            if (style.backdrop != ListeningBackdrop.black)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: style.backdrop == ListeningBackdrop.sleeve
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xbd000000),
                            Color(0x92000000),
                            Colors.black,
                          ],
                        )
                      : const RadialGradient(
                          center: Alignment(0, -.35),
                          radius: 1.2,
                          colors: [
                            Color(0xff29443e),
                            Color(0xff111922),
                            Colors.black,
                          ],
                        ),
                ),
              ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Row(
                      children: [
                        if (!locked)
                          IconButton(
                            tooltip: 'Close listening screen',
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: Colors.white,
                            ),
                            onPressed: () => Navigator.pop(context),
                          )
                        else
                          const SizedBox(width: 48),
                        Expanded(
                          child: Center(
                            child: Text(
                              live
                                  ? 'ON AIR'
                                  : locked
                                      ? 'TOUCH LOCK'
                                      : 'NOW PLAYING',
                              style: TextStyle(
                                color: accent,
                                letterSpacing: 2.4,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        if (!locked)
                          IconButton(
                            tooltip: 'Lock controls',
                            icon: const Icon(
                              Icons.lock_open_rounded,
                              color: Colors.white,
                            ),
                            onPressed: () => setState(() => locked = true),
                          )
                        else
                          const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final size = math.min(
                          340.0,
                          math.min(
                              bounds.maxWidth * .65, bounds.maxHeight * .41),
                        );
                        return SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          child: ConstrainedBox(
                            constraints:
                                BoxConstraints(minHeight: bounds.maxHeight),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 460),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (style.clock) const _Clock(),
                                    if (showCover &&
                                        style.backdrop !=
                                            ListeningBackdrop.sleeve)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 20,
                                        ),
                                        child: _Cover(
                                          track: track,
                                          size: size,
                                          radius: 24,
                                          animate: animate,
                                        ),
                                      ),
                                    const SizedBox(height: 12),
                                    _Panel(
                                      glass: style.glass,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            title,
                                            textAlign: TextAlign.center,
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 27,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -.65,
                                              height: 1.12,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            subtitle,
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 17,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          if (style.lyrics &&
                                              !hidden &&
                                              track != null &&
                                              !live)
                                            _CurrentLine(track),
                                          const SizedBox(height: 24),
                                          if (timeline != null) timeline,
                                          if (hasTrack && !locked) ...[
                                            const SizedBox(height: 16),
                                            Wrap(
                                              alignment:
                                                  WrapAlignment.spaceEvenly,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                if (!live)
                                                  LockActionButton(
                                                    style.firstAction,
                                                  ),
                                                action(
                                                  'Previous',
                                                  Icons.skip_previous_rounded,
                                                  audio.skipPrevious,
                                                ),
                                                IconButton.filled(
                                                  tooltip: playing
                                                      ? 'Pause'
                                                      : 'Play',
                                                  onPressed:
                                                      audio.togglePlayPause,
                                                  style: IconButton.styleFrom(
                                                    backgroundColor: accent,
                                                    foregroundColor:
                                                        Colors.black,
                                                    fixedSize:
                                                        const Size.square(
                                                      70,
                                                    ),
                                                  ),
                                                  icon: Icon(
                                                    playing
                                                        ? Icons.pause_rounded
                                                        : Icons
                                                            .play_arrow_rounded,
                                                    size: 42,
                                                  ),
                                                ),
                                                action(
                                                  'Next',
                                                  Icons.skip_next_rounded,
                                                  audio.skipNext,
                                                ),
                                                if (!live)
                                                  LockActionButton(
                                                    style.secondAction,
                                                  ),
                                              ],
                                            ),
                                            if (!live &&
                                                duration.inSeconds > 0 &&
                                                ![
                                                  style.firstAction,
                                                  style.secondAction,
                                                ].any(
                                                  (a) =>
                                                      a == LockAction.forward ||
                                                      a == LockAction.rewind,
                                                ))
                                              Wrap(
                                                alignment: WrapAlignment.center,
                                                spacing: 22,
                                                children: [
                                                  for (final sign in [
                                                    -1,
                                                    1,
                                                  ])
                                                    TextButton.icon(
                                                      onPressed: () =>
                                                          audio.seekByDelta(
                                                        Duration(
                                                          seconds:
                                                              sign * seekStep,
                                                        ),
                                                      ),
                                                      style:
                                                          TextButton.styleFrom(
                                                        foregroundColor:
                                                            Colors.white70,
                                                      ),
                                                      icon: Icon(
                                                        sign < 0
                                                            ? Icons
                                                                .fast_rewind_rounded
                                                            : Icons
                                                                .fast_forward_rounded,
                                                      ),
                                                      label: Text(
                                                        '${seekStep}s',
                                                      ),
                                                    ),
                                                ],
                                              ),
                                          ],
                                          if (buffering)
                                            const Text(
                                              'Buffering…',
                                              style: TextStyle(
                                                color: Colors.white70,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (locked)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Semantics(
                        button: true,
                        label: 'Hold to unlock',
                        onLongPress: _unlock,
                        excludeSemantics: true,
                        child: GestureDetector(
                          onLongPress: _unlock,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(40),
                              color: Colors.white12,
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: 16,
                                horizontal: 24,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.lock_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      'Hold to unlock',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _unlock() => setState(() => locked = false);

  String _elapsed(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

class LockActionButton extends ConsumerWidget {
  const LockActionButton(this.action, {super.key, this.preview = false});
  final LockAction action;
  final bool preview;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (action == LockAction.none) return const SizedBox.shrink();
    final (id, shuffle, repeat) = ref.watch(
      audioControllerProvider
          .select((s) => (s.currentTrack?.id, s.isShuffled, s.repeatMode)),
    );
    final liked = action == LockAction.favorite &&
        ref.watch(favoriteTrackIdsProvider.select((ids) => ids.contains(id)));
    final (icon, active, label) = switch (action) {
      LockAction.favorite => (
          liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          liked,
          liked ? 'Remove favorite' : 'Add favorite'
        ),
      LockAction.shuffle => (
          Icons.shuffle_rounded,
          shuffle,
          shuffle ? 'Disable shuffle' : 'Enable shuffle'
        ),
      LockAction.repeat => (
          repeat == PlaybackRepeatMode.one
              ? Icons.repeat_one_rounded
              : Icons.repeat_rounded,
          repeat != PlaybackRepeatMode.off,
          'Repeat is ${repeat.name}'
        ),
      LockAction.rewind => (Icons.fast_rewind_rounded, false, 'Rewind'),
      _ => (Icons.fast_forward_rounded, false, 'Fast-forward'),
    };
    final glyph = Icon(
      icon,
      color: active
          ? _ListeningScreenState.mint
          : preview
              ? null
              : Colors.white70,
    );
    if (preview) return glyph;
    return IconButton(
      tooltip: label,
      icon: glyph,
      onPressed: () =>
          ref.read(audioControllerProvider.notifier).runLockAction(action),
    );
  }
}

class _CurrentLine extends ConsumerWidget {
  const _CurrentLine(this.track);
  final MediaTrack track;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = ref.watch(activeTrackLyricsProvider(track)).valueOrNull;
    if (doc == null || doc.syncedLines.isEmpty) return const SizedBox.shrink();
    final offset = ref.watch(
      lyricsOffsetMapProvider.select((m) => m[track.id] ?? doc.offsetMs),
    );
    return ValueListenableBuilder<Duration>(
      valueListenable:
          ref.read(audioControllerProvider.notifier).positionListenable,
      builder: (_, position, __) {
        final ms = position.inMilliseconds - offset;
        final index = doc.activeIndexAt(position, overrideOffsetMs: offset);
        final line = index < 0 ? null : doc.syncedLines[index];
        final silent = line == null ||
            line.isInstrumental ||
            (line.endTime != null && ms >= line.endTime!.inMilliseconds);
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            silent ? '\u266b' : line.text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _ListeningScreenState.mint,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.glass, required this.child});
  final bool glass;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!glass) return child;
    final radius = BorderRadius.circular(28);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: Colors.white24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x30ffffff), Color(0x10ffffff)],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _Cover extends StatefulWidget {
  const _Cover({
    required this.track,
    required this.size,
    required this.radius,
    required this.animate,
  });
  final bool animate;
  final MediaTrack track;
  final double size, radius;

  @override
  State<_Cover> createState() => _CoverState();
}

class _CoverState extends State<_Cover> with SingleTickerProviderStateMixin {
  late final controller =
      AnimationController(vsync: this, duration: const Duration(seconds: 12));
  @override
  void initState() {
    super.initState();
    if (widget.animate) controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_Cover old) {
    super.didUpdateWidget(old);
    if (widget.animate != old.animate) {
      if (widget.animate) {
        controller.repeat(reverse: true);
      } else {
        controller.reset();
      }
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track, size = widget.size, radius = widget.radius;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ScaleTransition(
        scale: Tween<double>(begin: 1, end: 1.07).animate(controller),
        child: SizedBox.square(
          dimension: size,
          child: TrackArtwork(
            imageUrl: track.artworkUrl,
            localPath: track.localCoverPath,
            seed: track.accentSeed,
            size: size,
            radius: radius,
            isLive: track.isLive,
            fallbackVideoId: track.videoId ?? '',
          ),
        ),
      ),
    );
  }
}

class _Clock extends StatefulWidget {
  const _Clock({this.apple = false});
  final bool apple;
  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    timer = Timer(Duration(seconds: 60 - DateTime.now().second), () {
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.apple) {
      final now = DateTime.now();
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              MaterialLocalizations.of(context).formatFullDate(now),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
            Text(
              TimeOfDay.fromDateTime(now).format(context),
              style: const TextStyle(
                fontSize: 84,
                height: 1.08,
                letterSpacing: -4,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        TimeOfDay.now().format(context),
        style: const TextStyle(
          fontSize: 58,
          fontWeight: FontWeight.w300,
          letterSpacing: -2,
          color: Colors.white,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
