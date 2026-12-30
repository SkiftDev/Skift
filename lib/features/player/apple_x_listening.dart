part of 'listening_screen.dart';

class _AppleListening extends ConsumerWidget {
  const _AppleListening({
    required this.title,
    required this.artist,
    required this.track,
    required this.playing,
    required this.buffering,
    required this.animate,
    required this.locked,
    required this.onLock,
    required this.onUnlock,
    required this.timeline,
    required this.seekStep,
  });

  final String title, artist;
  final MediaTrack? track;
  final bool playing, buffering, animate, locked;
  final VoidCallback onLock, onUnlock;
  final Widget? timeline;
  final int seekStep;

  static const _rim = Color(0x38ffffff);

  Widget _background(MusicStyle style, MediaTrack? cover) {
    if (style.backdrop == ListeningBackdrop.black) {
      return const SizedBox.shrink();
    }
    final sleeve = style.backdrop == ListeningBackdrop.sleeve;
    final image = cover == null
        ? null
        : FittedBox(
            fit: BoxFit.cover,
            child: _Cover(
              track: cover,
              size: sleeve ? 520 : 240,
              radius: 0,
              animate: sleeve && animate,
            ),
          );
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image == null)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-.5, -.6),
                    radius: 1.3,
                    colors: [
                      Color(0xff426074),
                      Color(0xff302844),
                      Color(0xff0e0c14),
                    ],
                  ),
                ),
              )
            else if (sleeve)
              image
            else
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
                child: image,
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x99000000),
                    Color(0x40000000),
                    Color(0xdd050508),
                  ],
                  stops: [
                    0,
                    .42,
                    1,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _art(MediaTrack cover, double side) {
    final radius = side * .085;
    return Center(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 32,
              offset: Offset(0, 14),
            ),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: _rim, width: .8),
        ),
        child:
            _Cover(track: cover, size: side, radius: radius, animate: animate),
      ),
    );
  }

  Widget _header(BuildContext context, bool live) {
    Widget circle(String tooltip, IconData icon, VoidCallback tap) =>
        IconButton(
          tooltip: tooltip,
          style: IconButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: Colors.white12,
            side: const BorderSide(color: _rim, width: .7),
            fixedSize: const Size.square(46),
          ),
          icon: Icon(icon, size: 21),
          onPressed: tap,
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (!locked)
          circle(
            'Close listening screen',
            CupertinoIcons.chevron_down,
            () => Navigator.pop(context),
          ),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                locked ? CupertinoIcons.lock_fill : CupertinoIcons.waveform,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  buffering
                      ? 'Buffering…'
                      : live
                          ? 'On Air'
                          : locked
                              ? 'Touch Lock'
                              : 'Listening',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!locked) circle('Lock controls', CupertinoIcons.lock_open, onLock),
      ],
    );
  }

  Widget _transport(WidgetRef ref, MusicStyle style, bool live) {
    final audio = ref.read(audioControllerProvider.notifier);
    final actions = [style.firstAction, style.secondAction];
    final seek = timeline != null &&
        !actions.any((a) => a == LockAction.rewind || a == LockAction.forward);
    Widget jump(int sign) => IconButton(
          tooltip: '${sign < 0 ? "Rewind" : "Forward"} $seekStep seconds',
          onPressed: () =>
              audio.seekByDelta(Duration(seconds: sign * seekStep)),
          icon: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                sign < 0 ? CupertinoIcons.gobackward : CupertinoIcons.goforward,
                size: 30,
                color: Colors.white70,
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '$seekStep',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );
    Widget side(int i) => actions[i] != LockAction.none
        ? LockActionButton(actions[i])
        : seek
            ? jump(i == 0 ? -1 : 1)
            : const SizedBox.square(dimension: 48);
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact = bounds.maxWidth < 258;
        final separate = !live &&
            (compact || (seek && actions.any((a) => a != LockAction.none)));
        final skipSize = compact ? 27.0 : 33.0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                if (!live && !separate) side(0),
                IconButton(
                  tooltip: 'Previous',
                  onPressed: audio.skipPrevious,
                  icon: Icon(
                    CupertinoIcons.backward_fill,
                    color: Colors.white,
                    size: skipSize,
                  ),
                ),
                IconButton.filled(
                  tooltip: playing ? 'Pause' : 'Play',
                  onPressed: audio.togglePlayPause,
                  style: IconButton.styleFrom(
                    fixedSize: const Size.square(64),
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                  ),
                  icon: Icon(
                    playing
                        ? CupertinoIcons.pause_fill
                        : CupertinoIcons.play_fill,
                    size: 32,
                  ),
                ),
                IconButton(
                  tooltip: 'Next',
                  onPressed: audio.skipNext,
                  icon: Icon(
                    CupertinoIcons.forward_fill,
                    color: Colors.white,
                    size: skipSize,
                  ),
                ),
                if (!live && !separate) side(1),
              ],
            ),
            if (separate && (seek || actions.any((a) => a != LockAction.none)))
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                children: [
                  LockActionButton(actions.first),
                  if (seek) ...[jump(-1), jump(1)],
                  LockActionButton(actions.last),
                ],
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(musicStyleProvider);
    final current = track;
    final cover = style.lockDetails == LockDetails.full ? current : null;
    final art = style.backdrop == ListeningBackdrop.sleeve ? null : cover;
    final live = current?.isLive ?? false;
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 27,
            letterSpacing: -.75,
            height: 1.12,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            color: Colors.white70,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (style.lyrics &&
            style.lockDetails != LockDetails.hidden &&
            current != null &&
            !live)
          _CurrentLine(current),
        if (timeline != null) ...[const SizedBox(height: 20), timeline!],
        if (locked) ...[
          const SizedBox(height: 18),
          _HoldToUnlock(onUnlock),
        ] else if (current != null) ...[
          const SizedBox(height: 12),
          _transport(ref, style, live),
        ],
      ],
    );
    final panel = style.glass
        ? DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(34),
              border: Border.all(color: _rim, width: .8),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0x38ffffff), Color(0x12ffffff)],
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(34),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 22, 12, 18),
                  child: info,
                ),
              ),
            ),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: info,
          );
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _background(style, cover),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, b) {
                final wide = b.maxWidth >= 560 && b.maxWidth > b.maxHeight;
                final short = b.maxHeight < 620;
                final pad = math.min(b.maxWidth * .05, 36.0);
                final clock = ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: wide
                        ? math.min(96, b.maxHeight * .18).toDouble()
                        : b.maxHeight * (short ? .10 : .15),
                  ),
                  child: const _Clock(apple: true),
                );
                final split = wide && (art != null || style.clock);
                Widget scroll(Widget child) => LayoutBuilder(
                      builder: (_, box) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: box.maxHeight),
                          child: Center(child: child),
                        ),
                      ),
                    );
                return Padding(
                  padding: EdgeInsets.fromLTRB(pad, 8, pad, wide ? 10 : 20),
                  child: Column(
                    children: [
                      _header(context, live),
                      Expanded(
                        child: split
                            ? Row(
                                children: [
                                  Expanded(
                                    child: LayoutBuilder(
                                      builder: (_, box) => art == null
                                          ? Center(child: clock)
                                          : Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                if (style.clock &&
                                                    b.maxHeight < 385)
                                                  clock,
                                                Flexible(
                                                  child: LayoutBuilder(
                                                    builder: (_, space) => _art(
                                                      art,
                                                      math.min(
                                                        space.maxHeight * .91,
                                                        space.maxWidth * .96,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                    ),
                                  ),
                                  SizedBox(width: pad),
                                  Expanded(
                                    child: scroll(
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (style.clock &&
                                              art != null &&
                                              b.maxHeight >= 385) ...[
                                            clock,
                                            const SizedBox(height: 12),
                                          ],
                                          panel,
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : scroll(
                                ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 480),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (style.clock) ...[
                                        SizedBox(height: short ? 4 : 12),
                                        clock,
                                      ],
                                      if (art != null) ...[
                                        SizedBox(height: short ? 8 : 24),
                                        _art(
                                          art,
                                          math.min(
                                            380.0,
                                            math.min(
                                              b.maxWidth * .76,
                                              math.min(
                                                b.maxHeight * .36,
                                                math.max(
                                                  54.0,
                                                  b.maxHeight -
                                                      (short ? 400 : 475),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                      SizedBox(height: short ? 10 : 28),
                                      panel,
                                    ],
                                  ),
                                ),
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

class _HoldToUnlock extends StatefulWidget {
  const _HoldToUnlock(this.unlock);
  final VoidCallback unlock;
  @override
  State<_HoldToUnlock> createState() => _HoldToUnlockState();
}

class _HoldToUnlockState extends State<_HoldToUnlock> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Hold to unlock',
        onLongPress: widget.unlock,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPressDown: (_) => setState(() => pressed = true),
          onLongPressCancel: () => setState(() => pressed = false),
          onLongPress: widget.unlock,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(40),
            child: ColoredBox(
              color: Colors.white12,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: pressed
                            ? const Duration(milliseconds: 500)
                            : Duration.zero,
                        widthFactor: pressed ? 1 : 0,
                        heightFactor: 1,
                        child: const ColoredBox(color: Colors.white30),
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16, horizontal: 22),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.lock_fill,
                          color: Colors.white,
                          size: 18,
                        ),
                        SizedBox(width: 9),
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
                ],
              ),
            ),
          ),
        ),
      );
}
