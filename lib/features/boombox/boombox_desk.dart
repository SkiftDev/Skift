part of 'boombox_player.dart';

/// This widget only exists for the landscape Play tab. Power monitoring and
/// immersive system UI follow route visibility as well as the app lifecycle.
class _DeskView extends StatefulWidget {
  const _DeskView({
    required this.header,
    required this.deck,
    required this.track,
    required this.show,
    required this.glow,
    required this.reduce,
    required this.stayAwake,
    required this.clock12h,
    required this.haptics,
    required this.onToggleClock,
    required this.hideStatus,
  });
  final Widget header, deck;
  final MediaTrack? track;
  final LightShow show;
  final Color glow;
  final bool reduce, stayAwake, clock12h, haptics, hideStatus;
  final VoidCallback? onToggleClock;
  @override
  State<_DeskView> createState() => _DeskViewState();
}

class _DeskViewState extends State<_DeskView> with WidgetsBindingObserver {
  static const _window = MethodChannel('com.skift.app/window_focus');
  Timer? _timeout;
  bool _controls = true,
      _current = false,
      _foreground = true,
      _immersive = false,
      _watching = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _reveal();
  }

  void _reveal() {
    if (!_controls) setState(() => _controls = true);
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _controls = false);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current = ModalRoute.isCurrentOf(context) != false;
    _sync();
  }

  @override
  void didUpdateWidget(_DeskView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  Future<void> _power(bool active) async {
    try {
      await _window.invokeMethod<bool>('watchDeskPower', active);
    } on MissingPluginException {
      // Desktop previews have no phone power channel.
    } on PlatformException catch (error) {
      debugPrint('Desk power monitoring: $error');
    }
  }

  void _sync() {
    final active = _foreground && _current;
    if (active != _immersive) {
      _immersive = active;
      unawaited(
        SystemChrome.setEnabledSystemUIMode(
          active || widget.hideStatus
              ? SystemUiMode.immersiveSticky
              : SystemUiMode.edgeToEdge,
        ),
      );
    }
    final power = active && widget.stayAwake;
    if (_watching != power) {
      _watching = power;
      unawaited(_power(power));
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _current = false;
    _sync();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.track;
    final dark = widget.show == LightShow.blackout;
    final display = dark ? _lime : Color.lerp(widget.glow, _cream, .45)!;
    return Listener(
      key: const Key('boombox_desk'),
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => _reveal(),
      child: SafeArea(
        minimum: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: LayoutBuilder(
          builder: (context, box) {
            final bar = math.min(48.0, box.maxHeight * .19);
            return Column(
              children: [
                SizedBox(
                  height: bar,
                  child: Row(
                    children: [
                      Expanded(
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            if (!_controls && !dark)
                              Padding(
                                padding: const EdgeInsets.only(left: 14),
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        song?.title ?? 'Skift BoomBox',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: _caption.copyWith(
                                          fontSize: 18,
                                          shadows: kSkiftLiquidGlassTextShadows,
                                        ),
                                      ),
                                    ),
                                    if (song != null)
                                      Flexible(
                                        child: Text(
                                          '   /   ${song.artist}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: _hint.copyWith(
                                            color: const Color(0xEBFFFFFF),
                                            fontWeight: FontWeight.w600,
                                            shadows: const [
                                              Shadow(
                                                color: Color(0xCC000000),
                                                blurRadius: 4,
                                                offset: Offset(0, 1),
                                              ),
                                              Shadow(
                                                color: Color(0x88000000),
                                                blurRadius: 12,
                                                offset: Offset(0, 1.5),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            IgnorePointer(
                              ignoring: !_controls,
                              child: AnimatedOpacity(
                                key: const Key('boombox_desk_navigation'),
                                opacity: _controls ? 1 : 0,
                                duration: widget.reduce
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                child: widget.header,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: math.min(148.0, box.maxWidth * .24),
                        child: _DeskClock(
                          display,
                          use12Hour: widget.clock12h,
                          haptics: widget.haptics,
                          onToggle: widget.onToggleClock,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: widget.deck),
                SizedBox(
                  key: const Key('boombox_desk_lyrics'),
                  height: math.min(64.0, box.maxHeight * .195),
                  width: double.infinity,
                  child: BoomBoxLyrics(
                    key: ValueKey(song?.id),
                    track: song,
                    reduceMotion: widget.reduce,
                    desk: true,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DeskClock extends StatefulWidget {
  const _DeskClock(
    this.color, {
    required this.use12Hour,
    required this.haptics,
    required this.onToggle,
  });
  final Color color;
  final bool use12Hour, haptics;
  final VoidCallback? onToggle;
  @override
  State<_DeskClock> createState() => _DeskClockState();
}

class _DeskClockState extends State<_DeskClock> {
  Timer? _timer;
  DateTime _now = DateTime.now();
  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    _timer = Timer(
        Duration(milliseconds: 60000 - _now.second * 1000 - _now.millisecond),
        () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _format() {
    final minute = _now.minute.toString().padLeft(2, '0');
    if (!widget.use12Hour) {
      return '${_now.hour.toString().padLeft(2, '0')}:$minute';
    }
    final h12 = _now.hour % 12 == 0 ? 12 : _now.hour % 12;
    final period = _now.hour >= 12 ? 'PM' : 'AM';
    return '$h12:$minute $period';
  }

  void _tap() {
    final toggle = widget.onToggle;
    if (toggle == null) return;
    if (widget.haptics) HapticFeedback.selectionClick();
    toggle();
  }

  @override
  Widget build(BuildContext context) {
    final text = _format();
    return Semantics(
      button: widget.onToggle != null,
      label: widget.use12Hour
          ? '$text. Switch to 24-hour clock'
          : '$text. Switch to 12-hour clock',
      excludeSemantics: true,
      onTap: widget.onToggle == null ? null : _tap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggle == null ? null : _tap,
        child: Align(
          alignment: Alignment.centerRight,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              text,
              key: const Key('boombox_clock'),
              style: TextStyle(
                fontFamily: 'NDot',
                fontSize: 32,
                color: widget.color,
                letterSpacing: 1.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
