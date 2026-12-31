import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoSlidingSegmentedControl;
import 'package:flutter/foundation.dart' show SynchronousFuture, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/audio/skift_audio_controller.dart';
import '../../core/models/audio_fx_state.dart';
import '../../core/models/media_track.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/cover_color_extractor.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/apple_x_settings.dart';
import '../../shared/widgets/minx_m3e_player_kit.dart' show MinxM3ePlayerMotion;
import '../../shared/widgets/skift_floating_more_modal.dart';
import '../../shared/widgets/skift_liquid_glass_surface.dart';
import '../../shared/widgets/track_artwork.dart';
import '../explore/widgets/collection_hero.dart';
import '../explore/widgets/playlist_detail_page.dart' show PlaylistSongRow;
import '../player/now_playing_sheet.dart' show PlayerQueueDrawer;
import '../search/ytm_search_screen.dart';
import 'boombox_deck.dart';
import 'boombox_lyrics.dart';
import 'boombox_collection.dart';
import 'boombox_radio.dart';

part 'boombox_glass.dart';
part 'boombox_modals.dart';
part 'boombox_tapes.dart';
part 'boombox_picks.dart';
part 'boombox_editor.dart';
part 'boombox_garage.dart';
part 'boombox_desk.dart';

final _coverAtmosphere = FutureProvider.autoDispose
    .family<CoverAtmosphere?, (MediaTrack, String)>((ref, input) async {
  final cover = await CoverColorExtractor.resolve(input.$1);
  return cover.isDefault ? null : cover;
});

const _ink = Color(0xff100a19);
const _cream = Color(0xfffff1d8);
const _muted = Color(0xffc4adbb);
const _lime = Color(0xff96dc62);
const _orange = Color(0xffff8249);
const _blue = Color(0xff56d6fc);

void _choose(BuildContext context) =>
    YtmSearchScreen.open(context, returnOnPlay: true);

Future<void> _showQueue(BuildContext context, WidgetRef ref, {
  required bool canShuffle,
  required bool reduceMotion,
}) async {
  if (ref.read(appSettingsProvider).hapticsEnabled) {
    HapticFeedback.selectionClick();
  }
  final duration = reduceMotion ? Duration.zero : MinxM3ePlayerMotion.drawer;
  final findMusic = await Navigator.of(context).push<bool>(
    PageRouteBuilder<bool>(
      opaque: false,
      fullscreenDialog: true,
      transitionDuration: duration,
      reverseTransitionDuration: duration,
      pageBuilder: (_, __, ___) => _BoomBoxQueue(canShuffle: canShuffle),
      transitionsBuilder: (_, animation, __, child) => SlideTransition(
        position: animation
            .drive(CurveTween(curve: MinxM3ePlayerMotion.emphasizedDecelerate))
            .drive(Tween(begin: const Offset(0, 1), end: Offset.zero)),
        child: child,
      ),
    ),
  );
  if (context.mounted && findMusic == true) _choose(context);
}

class BoomBoxPlayer extends ConsumerWidget {
  const BoomBoxPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(authProvider.select((s) => s.user?.id ?? ''));
    return ScaffoldMessenger(
      child: Scaffold(
        backgroundColor: _ink,
        body: _DeckSurface(child: _Player(owner, key: ValueKey(owner))),
      ),
    );
  }
}

// Queue and glass dialogs are transparent routes. Keep their backdrop at
// native resolution without replaying cabinet shaders for every scroll tick.
class _DeckSurface extends ConsumerStatefulWidget {
  const _DeckSurface({required this.child});
  final Widget child;

  @override
  ConsumerState<_DeckSurface> createState() => _DeckSurfaceState();
}

class _DeckSurfaceState extends ConsumerState<_DeckSurface> {
  final _frame = SnapshotController();

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final covered = ModalRoute.isCurrentOf(context) == false;
    _frame.allowSnapshotting = covered && !kIsWeb;
    if (covered) {
      ref.listen(
        audioControllerProvider.select((p) => p.currentTrack?.id),
        (_, __) => _frame.clear(),
      );
    }
    return SnapshotWidget(
      controller: _frame,
      mode: SnapshotMode.permissive,
      autoresize: true,
      child: TickerMode(enabled: !covered, child: widget.child),
    );
  }
}

class _PowerOff extends StatelessWidget {
  const _PowerOff(this.count);
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Padding(
          key: const Key('boombox_power_off'),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 2; i++)
                    Icon(
                      i < count ? Icons.battery_full : Icons.battery_0_bar,
                      color: i < count ? _lime : _orange,
                      size: 26,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Power off · $count/2 batteries', style: _caption),
              const SizedBox(height: 6),
              Text(
                count == 0
                    ? 'Tap both empty slots on the back to put the batteries in.'
                    : 'Tap the empty slot on the back to put the battery in.',
                style: _hint,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
}

class _Player extends ConsumerStatefulWidget {
  const _Player(this.owner, {super.key});
  final String owner;
  @override
  ConsumerState<_Player> createState() => _PlayerState();
}

class _PlayerState extends ConsumerState<_Player>
    with SingleTickerProviderStateMixin {
  late final BassExplosion _burst;
  SkiftAudioController? _unpoweredAudio;
  int _page = 0;
  BoomBoxCollection? _collection;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _burst = BassExplosion(vsync: this);
    unawaited(_load());
  }

  @override
  void dispose() {
    _unpoweredAudio?.setBoomBoxPower(true);
    _burst.dispose();
    super.dispose();
  }

  void _syncPower(BoomBoxBatteries batteries) {
    if (batteries.powered) {
      _unpoweredAudio?.setBoomBoxPower(true);
      _unpoweredAudio = null;
    } else {
      _burst.silence();
      _unpoweredAudio = ref.read(audioControllerProvider.notifier);
      _unpoweredAudio!.setBoomBoxPower(false);
    }
  }

  void _toggleBattery(int slot) {
    final collection = _collection!;
    collection.batteries = collection.batteries.toggle(slot);
    _syncPower(collection.batteries);
    unawaited(_save());
  }

  void _toggleExplosion(bool enabled) {
    _burst.silence();
    _collection!.bassExplosion = enabled;
    unawaited(_save());
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final collection = BoomBoxCollection(prefs, widget.owner);
      _syncPower(collection.batteries);
      setState(() => _collection = collection);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _save() async {
    setState(() {});
    try {
      if (await _collection!.save()) return;
    } catch (_) {}
    if (mounted) {
      _notice(
        context,
        'Changes are only available for this session. Could not save to this device.',
      );
    }
  }

  void _loadTape(Mixtape tape, bool sideB) {
    if (_unpoweredAudio != null) return;
    if ((sideB ? tape.b : tape.a).isEmpty) return;
    if (ref.read(appSettingsProvider).hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }
    setState(() => _page = 0);
    unawaited(
      ref
          .read(audioControllerProvider.notifier)
          .playFixedQueue(tape.id, tape.queue(sideB)),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Position ticks only rebuild the timeline, never the stage or mixer.
    ref.watch(
      audioControllerProvider.select(
        (p) => (
          p.currentTrack,
          p.currentTrack?.effectiveArtwork,
          p.isPlaying,
          p.isBuffering,
          p.duration,
          p.queueIndex,
          p.queue.length,
          p.fixedQueueId,
          p.playerVolume,
          p.repeatMode,
          p.isShuffled,
          p.errorMessage
        ),
      ),
    );
    final p = ref.read(audioControllerProvider);
    final audio = ref.read(audioControllerProvider.notifier);
    final track = p.currentTrack;
    final collection = _collection;
    final batteries = collection?.batteries ?? const BoomBoxBatteries();
    final powered = batteries.powered;
    final look = collection?.look ?? const DeckLook();
    final show = collection?.lightShow ?? LightShow.bass;
    final desk = powered && _page == 0 &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final blackout = show == LightShow.blackout;
    final cover = track != null && powered && !blackout && _page != 3
        ? ref.watch(_coverAtmosphere((track, track.effectiveArtwork))).valueOrNull
        : null;
    final albumColor = cover?.toButtonPalette().accent;
    final glow = switch (show) {
      LightShow.rgb => const Color(0xFF00D9FF),
      LightShow.album => albumColor ?? tapeColors[look.rings],
      LightShow.neon => const Color(0xffff42c0),
      LightShow.spectrum => _blue,
      _ => tapeColors[look.rings],
    };
    final loaded =
        collection?.tapes.where((t) => t.id == p.fixedQueueId).firstOrNull;
    final sideB = loaded?.b.any((t) => t.id == track?.id) ?? false;
    final active = sideB || (loaded?.a.any((t) => t.id == track?.id) ?? false)
        ? loaded
        : null;
    final canFlip =
        active != null && active.a.isNotEmpty && active.b.isNotEmpty;
    void flip() => _loadTape(active!, !sideB);
    final reduce =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion)) ||
            MediaQuery.disableAnimationsOf(context);
    final live = track?.isLive == true;
    final ready = track != null;
    final playing = powered && p.isPlaying && !p.isBuffering;
    void toggle() => ready ? audio.togglePlayPause() : _choose(context);
    void openQueue() => _showQueue(
          context,
          ref,
          canShuffle: active == null && !live,
          reduceMotion: reduce,
        );
    final haptics =
        ref.watch(appSettingsProvider.select((s) => s.hapticsEnabled));
    Future<void> openMore() async {
      if (haptics) HapticFeedback.selectionClick();
      final selected = await showSkiftGlassFeatureModal<int>(
        context,
        barrierLabel: 'Dismiss BoomBox menu',
        builder: (_) => _BoomBoxMenu(
          page: _page,
          collection: collection,
          activeTape: active,
          explode: collection?.bassExplosion == true && !reduce,
          haptics: haptics,
        ),
      );
      if (selected != null && mounted && selected != _page) {
        setState(() => _page = selected);
      }
    }

    if (_page == 3) {
      void backToDeck() => setState(() => _page = 0);
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) backToDeck();
        },
        child: _Picks(
          reduceMotion: reduce,
          onBack: backToDeck,
          onMore: openMore,
          onPlay: (tracks) {
            if (!mounted || _unpoweredAudio != null) return;
            backToDeck();
            unawaited(audio.playFixedQueue('boombox-picks', tracks));
          },
        ),
      );
    }

    Widget glassHeaderAction({
      Key? key,
      required String tooltip,
      required IconData icon,
      required double iconSize,
      required VoidCallback onPressed,
    }) =>
        IconButton(
          key: key,
          tooltip: tooltip,
          onPressed: onPressed,
          padding: const EdgeInsets.all(4),
          icon: SkiftLiquidGlassSurface(
            width: 38,
            height: 38,
            borderRadius: BorderRadius.circular(19),
            forceDark: true,
            showShadow: false,
            blurBackground: false,
            child: Icon(icon, color: _cream, size: iconSize),
          ),
        );

    final header = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
      children: [
        if (_page == 0)
          const Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: 10),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'BoomBox Mode',
                    style: TextStyle(
                      color: _cream,
                      fontFamily: 'Urbanist',
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.5,
                      shadows: kSkiftLiquidGlassTextShadows,
                    ),
                  ),
                ),
              ),
            ),
          )
        else ...[
          glassHeaderAction(
            key: const Key('boombox_back_play'),
            tooltip: 'Back to player',
            onPressed: () {
              if (haptics) HapticFeedback.selectionClick();
              setState(() => _page = 0);
            },
            icon: Icons.arrow_back_rounded,
            iconSize: 22,
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  switch (_page) {
                    1 => 'Tapes',
                    2 => 'Garage',
                    _ => '',
                  },
                  style: const TextStyle(
                    color: _cream,
                    fontFamily: 'Urbanist',
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                    shadows: kSkiftLiquidGlassTextShadows,
                  ),
                ),
              ),
            ),
          ),
        ],
        if (_page == 0 && powered)
          glassHeaderAction(
            tooltip: 'Find music',
            onPressed: () => _choose(context),
            icon: Icons.search_rounded,
            iconSize: 21,
          ),
        if (!powered && _page == 0) const SizedBox(width: 48),
        if (powered)
          glassHeaderAction(
            key: const Key('boombox_more'),
            tooltip: 'More',
            onPressed: openMore,
            icon: Icons.more_vert_rounded,
            iconSize: 21,
          ),
        if (_page != 0)
          glassHeaderAction(
            tooltip: 'Exit BoomBox Mode',
            onPressed: () => Navigator.of(context).pop(),
            icon: Icons.close_rounded,
            iconSize: 21,
          ),
      ],
      ),
    );
    final actions = <DeckAction>[
      (
        label: 'Previous',
        icon: Icons.skip_previous_rounded,
        color: _orange,
        tap: powered && ready && !live ? audio.skipPrevious : null,
        busy: false
      ),
      (
        label: ready ? (p.isPlaying ? 'Pause' : 'Play') : 'Choose music',
        icon: p.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
        color: _lime,
        tap: powered ? toggle : null,
        busy: p.isBuffering && !p.isPlaying
      ),
      (
        label: 'Next',
        icon: Icons.skip_next_rounded,
        color: _blue,
        tap: powered && ready && !live ? audio.skipNext : null,
        busy: false
      ),
    ];
    final direct = ref.watch(
      audioEngineProvider.select(
        (s) => s.bitPerfectEnabled && (s.isDirectOutput || s.bitPerfectReady),
      ),
    );
    final fx = ref.watch(audioFxProvider);
    final studio = ref.read(audioFxProvider.notifier);
    final locked = live || direct || fx.masterBypass;
    final tape = fx.overdrive > .005;
    final duration = p.duration.inMilliseconds > 0
        ? p.duration
        : Duration(seconds: track?.durationSec ?? 0);
    final seekable = ready && !live && duration > Duration.zero;
    final explode = collection?.bassExplosion == true && !reduce && _page != 1;
    final deck = RepaintBoundary(
      child: BoomBoxDeck(
        batteries: batteries,
        toggleBattery: collection == null ? null : _toggleBattery,
        explosion: explode ? _burst : null,
        desk: desk,
        lightShow: show,
        albumColor: albumColor,
        softImpact: collection?.softImpact ?? false,
        look: look,
        tape: active,
        sideB: sideB,
        flip: canFlip ? flip : null,
        position: audio.positionListenable,
        duration: duration,
        seek: seekable ? audio.seek : null,
        trackId: track?.id,
        lyrics: BoomBoxLyrics(
          key: ValueKey(track?.id),
          track: track,
          reduceMotion: reduce,
        ),
        running: playing,
        reduceMotion: reduce,
        volume: p.playerVolume,
        setVolume: direct ? null : audio.setPlayerVolume,
        title: active?.name ?? track?.title ?? 'NO TAPE',
        actions: actions,
        haptics: haptics,
        switches: [
          (
            label: 'LOUDNESS',
            active: fx.loudnessContour,
            tap: locked
                ? null
                : () => studio.setLoudnessContour(!fx.loudnessContour)
          ),
          (
            label: '3D SPATIAL',
            active: fx.spatial8d,
            tap: locked || fx.monoDownmix
                ? null
                : () => studio.toggleSpatial8d(!fx.spatial8d)
          ),
          (
            label: 'TAPE SATURATION',
            active: tape,
            tap: locked ? null : () => studio.setOverdrive(tape ? 0 : .16)
          ),
          (
            label: 'EQ BYPASS',
            active: !fx.boomBoxBassPlus && !fx.eqEnabled,
            tap: locked || fx.boomBoxBassPlus
                ? null
                : () => studio.setEqEnabled(!fx.eqEnabled)
          ),
        ],
      ),
    );
    final panel = _page == 2 && collection != null
        ? _Garage(
            collection,
            _save,
            toggle: reduce ? null : _toggleExplosion,
            preview: explode
                ? () => _burst.fire(1, soft: collection.softImpact)
                : null,
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (active != null)
                Row(
                  children: [
                    Icon(
                      Icons.album_rounded,
                      size: 18,
                      color: tapeColors[active.color],
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${active.name}  /  Side ${sideB ? 'B' : 'A'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _cream,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (canFlip)
                      TextButton.icon(
                        onPressed: flip,
                        icon: const Icon(Icons.flip_rounded, size: 17),
                        label: const Text('Flip'),
                        style: TextButton.styleFrom(foregroundColor: _lime),
                      ),
                  ],
                ),
              _TrackLine(track),
              if (p.errorMessage?.isNotEmpty == true)
                Text(
                  p.errorMessage!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _orange, fontSize: 12),
                ),
              _Timeline(
                key: ValueKey(track?.id),
                audio: audio,
                live: live,
                duration: duration,
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Shuffle',
                    icon: const Icon(Icons.shuffle_rounded),
                    color: p.isShuffled ? _lime : _muted,
                    onPressed: ready && !live && active == null
                        ? audio.toggleShuffle
                        : null,
                  ),
                  _BassPlusButton(
                    enabled: fx.boomBoxBassPlus,
                    level: fx.boomBoxBassPlusLevel,
                    disabled: locked,
                    reduce: reduce,
                    onTap: locked
                        ? null
                        : () {
                            if (haptics) HapticFeedback.selectionClick();
                            studio.setBoomBoxBassPlus(!fx.boomBoxBassPlus);
                          },
                    onOpenLevels: locked
                        ? null
                        : () async {
                            if (haptics) HapticFeedback.selectionClick();
                            await showSkiftGlassFeatureModal<void>(
                              context,
                              barrierLabel: 'Dismiss Bass+ levels',
                              builder: (_) => const _BassPlusLevels(),
                            );
                          },
                  ),
                  IconButton(
                    tooltip: 'Repeat',
                    icon: Icon(
                      p.repeatMode == PlaybackRepeatMode.one
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded,
                    ),
                    color:
                        p.repeatMode != PlaybackRepeatMode.off ? _lime : _muted,
                    onPressed: ready && !live ? audio.cycleRepeatMode : null,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _Mixer(live: live, accentTint: albumColor),
              const SizedBox(height: 6),
              if (collection != null)
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: _BassExplosionButton(
                          enabled: explode,
                          disabled: reduce,
                          accent: glow,
                          reduce: reduce,
                          onTap: reduce
                              ? null
                              : () {
                                  if (haptics) HapticFeedback.selectionClick();
                                  _toggleExplosion(!explode);
                                },
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: TextButton.icon(
                          key: const Key('boombox_queue'),
                          icon: const Icon(Icons.queue_music_rounded, size: 22),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Queue  ·  ${p.queue.length}'),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: _cream,
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: openQueue,
                        ),
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  height: 48,
                  child: TextButton.icon(
                    key: const Key('boombox_queue'),
                    icon: const Icon(Icons.queue_music_rounded, size: 22),
                    label: Text('Queue  ·  ${p.queue.length}'),
                    style: TextButton.styleFrom(
                      foregroundColor: _cream,
                      minimumSize: const Size(110, 48),
                    ),
                    onPressed: openQueue,
                  ),
                ),
              if (seekable)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                    canFlip
                        ? 'Turn a reel to seek. Double-tap the tape to flip it.'
                        : 'Turn a reel to seek. Hold previous or next to wind.',
                    textAlign: TextAlign.center,
                    style: _hint,
                  ),
                ),
            ],
          );
    // Keep the battery slots under the same fingertips as the mixer powers off.
    final controls = _page == 2
        ? (powered ? panel : _PowerOff(batteries.count))
        : IndexedStack(
            alignment: Alignment.center,
            index: powered ? 0 : 1,
            children: [panel, if (!powered) _PowerOff(batteries.count)],
          );
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _page != 0) setState(() => _page = 0);
      },
      child: Theme(
      data: Theme.of(context).copyWith(
        iconTheme: const IconThemeData(color: _cream),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: _cream,
            disabledForegroundColor: _muted.withAlpha(90),
          ),
        ),
      ),
      child: AnimatedContainer(
        key: const Key('boombox_player'),
        duration:
            reduce ? Duration.zero : const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        decoration: blackout || !powered
            ? const BoxDecoration(color: Colors.black)
            : BoxDecoration(
                gradient: RadialGradient(
                  center: desk ? Alignment.center : const Alignment(-.36, -.5),
                  radius: .92,
                  colors: cover != null
                      ? [
                          Color.lerp(
                            cover.darkTop,
                            cover.glowColor,
                            desk ? .22 : .42,
                          )!,
                          desk ? cover.darkBottom : cover.darkMid,
                          desk ? const Color(0xff050408) : cover.darkBottom,
                        ]
                      : show == LightShow.bass && !desk
                          ? const [Color(0xff9c2839), Color(0xff4a132d), _ink]
                          : [
                              Color.lerp(_ink, glow, desk ? .16 : .40)!,
                              Color.lerp(_ink, glow, .10)!,
                              const Color(0xff060509),
                            ],
                  stops: const [0, .50, 1],
                ),
              ),
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (powered && !blackout && track != null &&
                  track.effectiveArtwork.trim().isNotEmpty)
                _BoomBoxCoverBackdrop(
                  track: track,
                  cover: cover,
                  desk: desk,
                  reduce: reduce,
                ),
              if (desk)
                _DeskView(
                  header: header,
                  deck: deck,
                  track: track,
                  show: show,
                  glow: glow,
                  reduce: reduce,
                  stayAwake: collection?.awakeCharging ?? false,
                  clock12h: collection?.clock12h ?? false,
                  haptics: haptics,
                  onToggleClock: collection == null
                      ? null
                      : () {
                          collection.clock12h = !collection.clock12h;
                          unawaited(_save());
                        },
                  hideStatus: ref.watch(
                    appSettingsProvider.select((s) => s.miscHideStatusBar),
                  ),
                )
              else
                SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1060),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          children: [
                            header,
                            if (_page != 0 && collection == null)
                              Expanded(
                                child: Center(
                                  child: _failed
                                      ? const Text(
                                          'Could not open your BoomBox collection.',
                                          style: TextStyle(color: _cream),
                                        )
                                      : const CircularProgressIndicator(),
                                ),
                              )
                            else if (_page == 1)
                              Expanded(
                                child: _Tapes(
                                  collection!,
                                  _save,
                                  _loadTape,
                                  () => setState(() => _page = 3),
                                ),
                              )
                            else
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, box) {
                                    final wide = box.maxWidth > 620 &&
                                        box.maxWidth > box.maxHeight;
                                    if (wide) {
                                      return Row(
                                        children: [
                                          Expanded(
                                            child: SingleChildScrollView(
                                              child: Center(child: deck),
                                            ),
                                          ),
                                          const SizedBox(width: 26),
                                          Expanded(
                                            child: SingleChildScrollView(
                                              child: controls,
                                            ),
                                          ),
                                        ],
                                      );
                                    }
                                    final w = math.min(490.0, box.maxWidth);
                                    // Keep the live preview in view while browsing all
                                    // the lower hardware controls.
                                    if (_page == 2) {
                                      return Column(
                                        children: [
                                          SizedBox(
                                            width: math.min(
                                              w,
                                              box.maxHeight * .48,
                                            ),
                                            child: deck,
                                          ),
                                          Expanded(
                                            child: SizedBox(
                                              width: w,
                                              child: SingleChildScrollView(
                                                child: controls,
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    }
                                    return SingleChildScrollView(
                                      key: ValueKey(_page),
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          minHeight: box.maxHeight,
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceEvenly,
                                          children: [
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 10,
                                              ),
                                              child: SizedBox(
                                                width: w,
                                                child: deck,
                                              ),
                                            ),
                                            SizedBox(width: w, child: controls),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}

/// Custom hardware-styled subwoofer bass icon (cone, surround, dust cap + waves).
class _SubwooferIcon extends CustomPainter {
  const _SubwooferIcon({
    required this.active,
    required this.ring,
    required this.cone,
    required this.wave,
  });
  final bool active;
  final Color ring, cone, wave;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final center = Offset(h * .48, h * .5);
    final outerR = h * .40;
    final innerR = h * .16;

    // Woofer basket / surround ring
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    // Concentric cone rib
    canvas.drawCircle(
      center,
      outerR * .66,
      Paint()
        ..color = cone.withValues(alpha: active ? .55 : .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
    // Solid dust cap dome
    canvas.drawCircle(center, innerR, Paint()..color = cone);
    // 4 mounting screws on the basket flange
    final screwPaint = Paint()..color = ring.withValues(alpha: .7);
    for (int i = 0; i < 4; i++) {
      final a = i * math.pi / 2 + math.pi / 4;
      canvas.drawCircle(
        center + Offset.fromDirection(a, outerR * .84),
        1.05,
        screwPaint,
      );
    }

    // Radiating bass acoustic pressure arcs to the right of the driver
    final wavePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final radii = [outerR + 3.2, outerR + 6.6];
    for (int i = 0; i < radii.length; i++) {
      wavePaint
        ..color = wave.withValues(
          alpha: active ? (i == 0 ? 1.0 : .78) : (i == 0 ? .65 : .35),
        )
        ..strokeWidth = i == 0 ? 1.8 : 1.5;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radii[i]),
        -0.58,
        1.16,
        false,
        wavePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_SubwooferIcon old) =>
      old.active != active ||
      old.ring != ring ||
      old.cone != cone ||
      old.wave != wave;
}

/// Custom Bass+ emblem: level-responsive sub-bass equalizer bars crowned with
/// a crisp `+` boost spark and multi-pass neon glow matching the active tier.
class _BassPlusIcon extends CustomPainter {
  const _BassPlusIcon({
    required this.active,
    required this.intensity,
    required this.core,
    required this.glow,
    this.badgeColor,
  });

  final bool active;
  final double intensity;
  final Color core, glow;
  final Color? badgeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = intensity.clamp(0.0, 1.0);

    final barW = w * 0.135;
    final baseY = h * 0.88;
    final maxH = h * 0.76;
    final xs = [w * 0.11, w * 0.31, w * 0.51, w * 0.71];
    final heights = [
      (0.56 + 0.24 * t) * maxH,
      (0.70 + 0.22 * t) * maxH,
      (0.34 + 0.12 * t) * maxH,
      (0.46 + 0.18 * t) * maxH,
    ];
    final bars = <RRect>[
      for (var i = 0; i < 4; i++)
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            xs[i] - barW * 0.5,
            baseY - heights[i],
            barW,
            heights[i],
          ),
          Radius.circular(barW * 0.5),
        ),
    ];

    final plusCenter = Offset(w * 0.84, h * 0.24);
    final plusArm = w * 0.135;
    final plusStroke = math.max(1.7, w * 0.085);

    void drawShapes(Paint fillPaint, Paint strokePaint, [Offset shift = Offset.zero]) {
      if (shift != Offset.zero) {
        canvas.save();
        canvas.translate(shift.dx, shift.dy);
      }
      for (final bar in bars) {
        canvas.drawRRect(bar, fillPaint);
      }
      canvas.drawLine(
        Offset(plusCenter.dx - plusArm, plusCenter.dy),
        Offset(plusCenter.dx + plusArm, plusCenter.dy),
        strokePaint,
      );
      canvas.drawLine(
        Offset(plusCenter.dx, plusCenter.dy - plusArm),
        Offset(plusCenter.dx, plusCenter.dy + plusArm),
        strokePaint,
      );
      if (shift != Offset.zero) canvas.restore();
    }

    // 1. Subtle dark contrast shadow (whisper-thin when off, stronger under neon).
    final shadowAlpha = active ? 0x66000000 : 0x26000000;
    final shadowSigma = active ? 2.0 : 0.9;
    final shadowFill = Paint()
      ..color = Color(shadowAlpha)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadowSigma);
    final shadowStroke = Paint()
      ..color = Color(shadowAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = plusStroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadowSigma);
    drawShapes(shadowFill, shadowStroke, const Offset(0, 0.6));

    // 2. Per-level neon bloom when active.
    if (active) {
      for (final (alpha, sigma) in const [(0.75, 6.0), (0.95, 2.6)]) {
        final glowFill = Paint()
          ..color = glow.withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
        final glowStroke = Paint()
          ..color = glow.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = plusStroke + 0.4
          ..strokeCap = StrokeCap.round
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
        drawShapes(glowFill, glowStroke);
      }
    }

    // 3. Crisp foreground bars + `+` boost spark.
    final barPaint = Paint()..color = core;
    final plusPaint = Paint()
      ..color = badgeColor ??
          (active ? Color.lerp(Colors.white, glow, 0.30)! : core.withValues(alpha: 0.88))
      ..style = PaintingStyle.stroke
      ..strokeWidth = plusStroke
      ..strokeCap = StrokeCap.round;
    drawShapes(barPaint, plusPaint);
  }

  @override
  bool shouldRepaint(_BassPlusIcon old) =>
      old.active != active ||
      old.intensity != intensity ||
      old.core != core ||
      old.glow != glow ||
      old.badgeColor != badgeColor;
}

class _BassPlusButton extends StatelessWidget {
  const _BassPlusButton({
    super.key,
    required this.enabled,
    required this.level,
    required this.disabled,
    required this.reduce,
    required this.onTap,
    required this.onOpenLevels,
  });

  final bool enabled, disabled, reduce;
  final BoomBoxBassPlusLevel level;
  final VoidCallback? onTap;
  final VoidCallback? onOpenLevels;

  @override
  Widget build(BuildContext context) {
    const activeCore = Color(0xFFFFFFFF);
    const inactiveShadows = <Shadow>[
      Shadow(color: Color(0x33000000), blurRadius: 2, offset: Offset(0, 0.6)),
    ];
    final levelGlow = level.color;
    final activeShadows = <Shadow>[
      const Shadow(color: Color(0x66000000), blurRadius: 3, offset: Offset(0, 0.8)),
      Shadow(color: levelGlow, blurRadius: 10),
      Shadow(color: levelGlow.withValues(alpha: .9), blurRadius: 22),
      Shadow(color: levelGlow.withValues(alpha: .72), blurRadius: 34),
    ];
    return Opacity(
      opacity: disabled ? .42 : 1,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: disabled
                ? 'Unavailable while DSP is locked'
                : enabled
                    ? 'BoomBox Bass+ (${level.label}) active — disable to use Sound Lab EQ'
                    : 'Enable BoomBox-exclusive Bass+ (${level.label})',
            child: Semantics(
              button: true,
              toggled: enabled,
              enabled: !disabled,
              child: GestureDetector(
                key: const Key('boombox_bass_plus'),
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 20,
                        child: CustomPaint(
                          painter: _BassPlusIcon(
                            active: enabled,
                            intensity: level.index /
                                (BoomBoxBassPlusLevel.values.length - 1),
                            core: enabled ? activeCore : _cream,
                            glow: levelGlow,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      AnimatedDefaultTextStyle(
                        duration: reduce
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        style: _caption.copyWith(
                          color: enabled ? activeCore : _cream,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .4,
                          shadows: enabled ? activeShadows : inactiveShadows,
                        ),
                        child: const Text('Bass+'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Bass+ level (${level.label})',
            child: Semantics(
              button: true,
              enabled: !disabled,
              label: 'Bass+ level options',
              child: GestureDetector(
                key: const Key('boombox_bass_plus_levels'),
                behavior: HitTestBehavior.opaque,
                onTap: onOpenLevels,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(2, 10, 10, 10),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: enabled ? activeCore : _cream.withValues(alpha: .82),
                    shadows: enabled ? activeShadows : inactiveShadows,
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


class _BassExplosionButton extends StatelessWidget {
  const _BassExplosionButton({
    required this.enabled,
    required this.disabled,
    required this.accent,
    required this.reduce,
    required this.onTap,
  });

  final bool enabled, disabled, reduce;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final activeGlow = Color.lerp(_lime, accent, .28)!;
    return Tooltip(
      message: disabled
          ? 'Paused while Reduce Motion is on'
          : enabled
              ? 'Bass Explosion on — tap to disable'
              : 'Tap to activate Bass Explosion physics',
      child: Semantics(
        button: true,
        toggled: enabled,
        enabled: !disabled,
        child: Opacity(
          opacity: disabled ? .45 : 1,
          child: GestureDetector(
            key: const Key('boombox_explosion'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 28,
                        height: 22,
                        child: CustomPaint(
                          painter: _SubwooferIcon(
                            active: enabled,
                            ring: enabled ? _lime : _cream,
                            cone: enabled ? _lime : _orange,
                            wave: enabled ? _lime : _orange,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedDefaultTextStyle(
                        duration: reduce
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        style: _caption.copyWith(
                          color: enabled ? _lime : _cream,
                          fontSize: 13,
                          letterSpacing: -.1,
                          shadows: enabled
                              ? [
                                  Shadow(
                                    color: _lime.withValues(alpha: .85),
                                    blurRadius: 12,
                                  ),
                                  Shadow(
                                    color: activeGlow.withValues(alpha: .65),
                                    blurRadius: 24,
                                  ),
                                ]
                              : const [],
                        ),
                        child: const Text('Bass Explosion'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


class _TrackLine extends ConsumerWidget {
  const _TrackLine(this.track);
  final MediaTrack? track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = track;
    final liked = t != null &&
        ref.watch(favoriteTrackIdsProvider.select((ids) => ids.contains(t.id)));
    return Row(
      children: [
        if (t != null) ...[
          TrackArtwork(
            imageUrl: t.artworkUrl,
            localPath: t.localCoverPath,
            seed: t.id.hashCode,
            size: 52,
            radius: 11,
          ),
          const SizedBox(width: 13),
        ],
        Expanded(
          child: InkWell(
            onTap: () => _choose(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t?.title ?? 'Choose a song',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Urbanist',
                    color: _cream,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.65,
                    shadows: kSkiftLiquidGlassTextShadows,
                  ),
                ),
                Text(
                  t?.artist ?? 'Search your library or streaming services',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Urbanist',
                    color: Color(0xEBFFFFFF),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: .1,
                    shadows: [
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
              ],
            ),
          ),
        ),
        if (t != null && !t.isLive)
          IconButton(
            tooltip: liked ? 'Unlike' : 'Like',
            onPressed: () => ref
                .read(listeningTasteProvider.notifier)
                .toggleLikedTrack(t, !liked),
            icon: Icon(
              liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: liked ? _orange : _cream,
            ),
          )
        else if (t == null)
          IconButton(
            tooltip: 'Search songs',
            onPressed: () => _choose(context),
            icon: const Icon(Icons.arrow_forward_rounded, color: _lime),
          ),
      ],
    );
  }
}

class _Timeline extends StatefulWidget {
  const _Timeline({
    super.key,
    required this.audio,
    required this.live,
    required this.duration,
  });
  final SkiftAudioController audio;
  final bool live;
  final Duration duration;
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  double? _drag;
  String _time(int ms) =>
      '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final length = widget.duration.inMilliseconds;
    if (widget.live) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: Text(
          'ON AIR',
          style: TextStyle(
            color: _lime,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.audio.positionListenable,
      builder: (context, time, _) {
        final value = _drag ??
            (length <= 0
                ? 0.0
                : (time.inMilliseconds / length).clamp(0.0, 1.0));
        return Column(
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                key: const Key('boombox_seek'),
                value: value,
                activeColor: _lime,
                inactiveColor: Colors.white24,
                semanticFormatterCallback: (v) => _time((length * v).round()),
                onChanged:
                    length <= 0 ? null : (v) => setState(() => _drag = v),
                onChangeEnd: length <= 0
                    ? null
                    : (v) {
                        widget.audio.seek(
                          Duration(milliseconds: (v * length).round()),
                        );
                        setState(() => _drag = null);
                      },
              ),
            ),
            DefaultTextStyle(
              style: const TextStyle(
                color: _muted,
                fontFamily: 'Urbanist',
                fontSize: 12,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_time((length * value).round())),
                  Text(_time(length)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}


class _Mixer extends ConsumerWidget {
  const _Mixer({required this.live, this.accentTint});
  final bool live;
  final Color? accentTint;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final volume =
        ref.watch(audioControllerProvider.select((p) => p.playerVolume));
    final direct = ref.watch(
      audioEngineProvider.select(
        (s) => s.bitPerfectEnabled && (s.isDirectOutput || s.bitPerfectReady),
      ),
    );
    final fx = ref.watch(audioFxProvider);
    final studio = ref.read(audioFxProvider.notifier);
    final locked = live || direct || fx.masterBypass;
    return SkiftLiquidGlassSurface(
      forceDark: true,
      blurBackground: false,
      compactShadow: true,
      accentTint: accentTint ?? _blue,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
      child: Column(
          children: [
            Row(
              children: [
                _Dial(
                  label: 'Bass',
                  color: _orange,
                  fraction: fx.boomBoxBassPlus ? 0 : fx.boomBoxBassDb / 15,
                  readout: locked
                      ? 'Off'
                      : fx.boomBoxBassPlus
                          ? 'Locked'
                          : '+${fx.boomBoxBassDb.toStringAsFixed(1)} dB',
                  hideReadout: !locked && fx.boomBoxBassPlus,
                  change: locked || fx.boomBoxBassPlus
                      ? null
                      : (v) => studio.setBoomBoxBassDb((v * 150).round() / 10),
                ),
                _Dial(
                  label: 'Volume',
                  color: _lime,
                  fraction: volume,
                  readout: direct ? 'Direct' : '${(volume * 100).round()}%',
                  change: direct
                      ? null
                      : ref
                          .read(audioControllerProvider.notifier)
                          .setPlayerVolume,
                ),
                _Dial(
                  label: 'Width',
                  color: _blue,
                  fraction: fx.stereoWidth / 2,
                  readout: locked || fx.monoDownmix
                      ? 'Off'
                      : '${(fx.stereoWidth * 100).round()}%',
                  change: locked || fx.monoDownmix
                      ? null
                      : (v) => studio.setStereoWidth((v * 200).round() / 100),
                ),
              ],
            ),
            if (locked)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  direct
                      ? 'Bit-perfect output'
                      : live
                          ? 'Tone controls unavailable for live radio'
                          : 'Sound Lab effects bypassed',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ),
          ],
        ),
    );
  }
}


class _Dial extends ConsumerWidget {
  const _Dial({
    required this.label,
    required this.fraction,
    required this.readout,
    required this.color,
    required this.change,
    this.hideReadout = false,
  });
  final String label, readout;
  final double fraction;
  final Color color;
  final ValueChanged<double>? change;
  final bool hideReadout;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduce =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion)) ||
            MediaQuery.disableAnimationsOf(context);
    final haptics =
        ref.watch(appSettingsProvider.select((s) => s.hapticsEnabled));
    return Expanded(
      child: Column(
        children: [
          ExcludeSemantics(
            child: Text(
              label.toUpperCase(),
              style: const TextStyle(
                color: _cream,
                fontSize: 10,
                letterSpacing: 1.6,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 3),
          HardwareDial(
            key: Key('boombox_${label.toLowerCase()}'),
            fraction: fraction,
            readout: readout,
            label: label,
            color: color,
            change: change,
            haptics: haptics,
            reduce: reduce,
          ),
          ExcludeSemantics(
            child: Visibility(
              visible: !hideReadout,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Text(
                readout,
                style: TextStyle(
                  color: change == null ? _muted : color,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
