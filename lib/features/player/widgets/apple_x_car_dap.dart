part of 'car_dap_player_view.dart';

class _AppleXCarDap extends StatelessWidget {
  const _AppleXCarDap({required this.player});
  final CarDapPlayerView player;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xff171419);
    final base = dark ? const Color(0xff080709) : const Color(0xfffffaf6);
    final track = player.track;
    final state = player.playback;
    final controller = player.controller;
    final stream = state.activeStream;
    final quality = stream == null
        ? 'Signal Path'
        : [
            stream.compactBadge,
            if (stream.bitDepth > 0) '${stream.bitDepth}-bit',
            if (stream.sampleRateHz > 0) stream.sampleRateKhzLabel,
          ].join('  ·  ');
    final glass = BoxDecoration(
      color: dark ? Colors.white.withAlpha(24) : Colors.white.withAlpha(120),
      borderRadius: BorderRadius.circular(50),
      border: Border.all(color: ink.withAlpha(28)),
    );

    Widget button(
      String label,
      IconData icon,
      VoidCallback? action, {
      double size = 48,
      double glyph = 22,
      bool? selected,
      bool filled = false,
      Key? key,
    }) {
      return IconButton(
        key: key,
        tooltip: label,
        isSelected: selected,
        style: IconButton.styleFrom(
          fixedSize: Size.square(size),
          padding: EdgeInsets.zero,
          foregroundColor:
              filled ? base : ink.withAlpha(selected == false ? 165 : 255),
          backgroundColor: filled
              ? ink
              : selected == true
                  ? ink.withAlpha(38)
                  : Colors.transparent,
        ),
        onPressed: action == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                action();
              },
        icon: Icon(icon, size: glyph),
      );
    }

    return Material(
      key: const Key('car_dap_player_view'),
      color: base,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 58, sigmaY: 58),
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: TrackArtwork(
                        imageUrl: track.artworkUrl,
                        localPath: track.localCoverPath,
                        seed: track.accentSeed,
                        size: 240,
                        radius: 0,
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          base.withAlpha(dark ? 115 : 155),
                          base.withAlpha(dark ? 168 : 185),
                          base.withAlpha(240),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, bounds) {
                final w = bounds.maxWidth, h = bounds.maxHeight;
                final split = w >= 540 && w > h;
                final pad = math.min(48.0, w * .06);
                final width =
                    math.min(split ? (w - 3 * pad) * .55 : w - 2 * pad, 540.0);
                final compact = split ? h < 410 : h < 650;
                final playSize = compact ? 68.0 : 88.0;
                final skipSize = compact ? 56.0 : 68.0;
                final room = width >= playSize + 2 * skipSize + 96;
                final header = Row(
                  children: [
                    DecoratedBox(
                      decoration: glass,
                      child: button(
                        'Minimize',
                        CupertinoIcons.chevron_down,
                        player.onDismiss,
                      ),
                    ),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(CupertinoIcons.car_fill, color: ink, size: 21),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Car / DAP',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: ink,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    DecoratedBox(
                      decoration: glass,
                      child: button(
                        'Exit Car / DAP',
                        CupertinoIcons.arrow_down_right_arrow_up_left,
                        player.onExitCarDapMode,
                        key: const Key('car_dap_exit_button'),
                      ),
                    ),
                  ],
                );
                final metadata = Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MarqueeText(
                            context.musicTitle(track.title),
                            style: TextStyle(
                              color: ink,
                              fontSize: compact ? 25 : 32,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1,
                            ),
                          ),
                          const SizedBox(height: 4),
                          GestureDetector(
                            key: const Key('now_playing_track_artist'),
                            behavior: HitTestBehavior.opaque,
                            onTap: player.onOpenArtist,
                            child: Text(
                              [
                                context.musicArtist(track.artist),
                                if (track.album.isNotEmpty) track.album,
                              ].join('  ·  '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: ink.withAlpha(192),
                                fontSize: compact ? 17 : 20,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    DecoratedBox(
                      decoration: glass,
                      child: button(
                        player.isFav ? 'Remove favorite' : 'Favorite',
                        player.isFav
                            ? CupertinoIcons.star_fill
                            : CupertinoIcons.star,
                        player.onToggleFavorite,
                      ),
                    ),
                  ],
                );
                final transport = Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (room)
                      button(
                        'Shuffle',
                        CupertinoIcons.shuffle,
                        controller.toggleShuffle,
                        selected: state.isShuffled,
                      ),
                    button(
                      'Previous',
                      CupertinoIcons.backward_fill,
                      controller.skipPrevious,
                      size: skipSize,
                      glyph: compact ? 34 : 40,
                    ),
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        button(
                          state.isPlaying ? 'Pause' : 'Play',
                          state.isPlaying
                              ? CupertinoIcons.pause_fill
                              : CupertinoIcons.play_fill,
                          controller.togglePlayPause,
                          size: playSize,
                          glyph: compact ? 33 : 42,
                          filled: true,
                        ),
                        if (state.isBuffering)
                          IgnorePointer(
                            child: SizedBox.square(
                              dimension: playSize - 6,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: base,
                              ),
                            ),
                          ),
                      ],
                    ),
                    button(
                      'Next',
                      CupertinoIcons.forward_fill,
                      controller.skipNext,
                      size: skipSize,
                      glyph: compact ? 34 : 40,
                    ),
                    if (room)
                      button(
                        'Repeat: ${state.repeatMode.name}',
                        state.repeatMode == PlaybackRepeatMode.one
                            ? CupertinoIcons.repeat_1
                            : CupertinoIcons.repeat,
                        controller.cycleRepeatMode,
                        selected: state.repeatMode != PlaybackRepeatMode.off,
                      ),
                  ],
                );
                final dock = DecoratedBox(
                  decoration: glass,
                  child: Row(
                    children: [
                      button(
                          'Lyrics', CupertinoIcons.text_quote, player.onLyrics),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(24),
                          onTap: () => SignalPathSheet.show(context),
                          child: SizedBox(
                            height: 48,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  CupertinoIcons.waveform,
                                  size: 19,
                                  color: ink,
                                ),
                                const SizedBox(width: 7),
                                Flexible(
                                  child: Text(
                                    quality,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      button(
                        'Up Next',
                        CupertinoIcons.music_note_list,
                        player.onQueue,
                      ),
                    ],
                  ),
                );
                final controls = SizedBox(
                  width: width,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      metadata,
                      SizedBox(height: compact ? 0 : 12),
                      _AppleXTimeline(player: player, ink: ink),
                      SizedBox(height: compact ? 2 : 16),
                      transport,
                      SizedBox(height: compact ? 10 : 28),
                      dock,
                    ],
                  ),
                );
                Widget cover(double side) => Center(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(side * .06),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(dark ? 115 : 55),
                              offset: const Offset(0, 15),
                              blurRadius: 32,
                            ),
                          ],
                        ),
                        child: TrackArtwork(
                          imageUrl: track.artworkUrl,
                          localPath: track.localCoverPath,
                          seed: track.accentSeed,
                          size: side,
                          radius: side * .06,
                          isLive: track.isLive,
                        ),
                      ),
                    );
                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: pad,
                    vertical: compact ? 4 : 14,
                  ),
                  child: Column(
                    children: [
                      header,
                      Expanded(
                        child: split
                            ? Row(
                                children: [
                                  Expanded(
                                    child: LayoutBuilder(
                                      builder: (_, b) => cover(
                                        math.min(
                                          b.maxWidth,
                                          b.maxHeight * .88,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: pad),
                                  FittedBox(
                                      fit: BoxFit.scaleDown, child: controls),
                                ],
                              )
                            : Column(
                                children: [
                                  Expanded(
                                    child: LayoutBuilder(
                                      builder: (_, b) => cover(
                                        math.min(width, b.maxHeight * .85),
                                      ),
                                    ),
                                  ),
                                  Flexible(flex: 0, child: controls),
                                ],
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AppleXTimeline extends ConsumerStatefulWidget {
  const _AppleXTimeline({required this.player, required this.ink});
  final CarDapPlayerView player;
  final Color ink;
  @override
  ConsumerState<_AppleXTimeline> createState() => _AppleXTimelineState();
}

class _AppleXTimelineState extends ConsumerState<_AppleXTimeline> {
  double? drag;
  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    final total = p.playback.duration;
    final live = p.track.isLive;
    final canSeek = !live && total.inMilliseconds > 0;
    final showTotal =
        ref.watch(appSettingsProvider.select((s) => s.playerShowTotalDuration));
    final ink = widget.ink;
    final style = TextStyle(
      color: ink.withAlpha(190),
      fontWeight: FontWeight.w600,
      fontSize: 14,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return ValueListenableBuilder<Duration>(
      valueListenable: PlayerVisibility.positionOf(
        context,
        p.controller.positionListenable,
      ),
      builder: (context, pos, _) {
        final value = drag ??
            (canSeek
                ? (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
                : 0.0);
        final elapsed = canSeek
            ? Duration(milliseconds: (total.inMilliseconds * value).round())
            : pos;
        return Column(
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: drag == null ? 6 : 10,
                trackShape: const RoundedRectSliderTrackShape(),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 0),
                overlayShape: SliderComponentShape.noOverlay,
                activeTrackColor: ink,
                inactiveTrackColor: ink.withAlpha(60),
              ),
              child: Slider(
                value: value,
                padding: const EdgeInsets.symmetric(vertical: 17),
                onChanged: canSeek ? (v) => setState(() => drag = v) : null,
                onChangeEnd: canSeek
                    ? (v) {
                        setState(() => drag = null);
                        p.controller.seek(
                          Duration(
                            milliseconds: (total.inMilliseconds * v).round(),
                          ),
                        );
                      }
                    : null,
              ),
            ),
            Row(
              children: [
                Text(p._formatDuration(elapsed), style: style),
                const Spacer(),
                GestureDetector(
                  key: const Key('car_dap_duration_toggle'),
                  behavior: HitTestBehavior.opaque,
                  onTap: live
                      ? null
                      : () => ref
                          .read(appSettingsProvider.notifier)
                          .togglePlayerShowTotalDuration(),
                  child: Text(
                    live
                        ? 'LIVE'
                        : showTotal
                            ? p._formatDuration(total)
                            : '−${p._formatDuration(total - elapsed)}',
                    style: style,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
