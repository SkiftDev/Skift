import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoSlidingSegmentedControl;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/media_track.dart';
import '../../core/models/music_style.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/appearance_controls.dart';
import '../../shared/widgets/apple_x_settings.dart';
import '../../shared/widgets/track_artwork.dart';
import '../player/listening_screen.dart';
import 'widgets/artwork_choice.dart';
import 'widgets/launcher_picker.dart';

class MusicTweaksPage extends ConsumerWidget {
  const MusicTweaksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(musicStyleProvider);
    final track =
        ref.watch(audioControllerProvider.select((s) => s.currentTrack));
    final reduceMotion =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion)) ||
            MediaQuery.disableAnimationsOf(context);
    final colors = context.tokens;

    Future<void> save(MusicStyle value) async {
      final saved = await ref.read(musicStyleProvider.notifier).save(value);
      if (!saved && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Changed for this session. Could not save to this device.',
            ),
          ),
        );
      }
    }

    Future<void> reset() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reset personalization?'),
          content: const Text(
            'Restore the original names, covers and lock screen settings. Your app icon will stay the same.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reset'),
            ),
          ],
        ),
      );
      if (confirmed == true && context.mounted) await save(const MusicStyle());
    }

    final preview = _Preview(track: track, style: style);
    final pages = <Widget>[
      _Pane(
        id: 'names',
        preview: preview,
        children: [
          _NameStyles(style: style, save: save),
          const SizedBox(height: 16),
          AppearanceGroup(
            children: [
              AppearanceToggle(
                'Clean up video titles',
                style.cleanTitles,
                (v) => save(style.copyWith(cleanTitles: v)),
                hint: 'Remove labels like (Official Video) and [Lyrics].',
              ),
            ],
          ),
          AppearanceNote(
            colors.isAppleX
                ? 'Name changes appear in Now Playing and on the lock screen. AppleX tabs keep the original names.'
                : 'File tags, searches and scrobbles keep the original spelling.',
          ),
        ],
      ),
      const _Pane(id: 'icons', children: [LauncherPicker()]),
      _Pane(
        id: 'lock',
        preview: _Preview(track: track, style: style, lock: true),
        children: [
          const AppearanceHeading('Lock screen & notifications'),
          AppearanceGroup(
            children: [
              _Options(
                id: 'lock',
                choices: const {
                  LockDetails.full: 'Full details',
                  LockDetails.text: 'Text only',
                  LockDetails.hidden: 'Hide details',
                },
                selected: style.lockDetails,
                change: (v) => save(style.copyWith(lockDetails: v)),
              ),
              for (final first in [true, false])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          first ? 'First extra button' : 'Second extra button',
                        ),
                      ),
                      DropdownButton<LockAction>(
                        value: first ? style.firstAction : style.secondAction,
                        items: [
                          for (final action in LockAction.values)
                            DropdownMenuItem(
                              value: action,
                              child: Text(action.label),
                            ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          final other =
                              first ? style.secondAction : style.firstAction;
                          final remaining = value == other &&
                                  value != LockAction.none
                              ? (first ? style.firstAction : style.secondAction)
                              : other;
                          save(
                            style.copyWith(
                              firstAction: first ? value : remaining,
                              secondAction: first ? remaining : value,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const AppearanceNote(
            'Android can tint the notification player using the cover. Your phone chooses the final colors and button layout. Extra buttons are hidden for live radio. Track details also apply to Bluetooth and car displays.',
          ),
          const SizedBox(height: 20),
          const AppearanceHeading('Listening screen'),
          AppearanceGroup(
            children: [
              _Options(
                id: 'backdrop',
                choices: const {
                  ListeningBackdrop.glow: 'Glow',
                  ListeningBackdrop.black: 'Black',
                  ListeningBackdrop.sleeve: 'Full cover',
                },
                selected: style.backdrop,
                change: (v) => save(style.copyWith(backdrop: v)),
              ),
              if (style.lockDetails != LockDetails.full)
                const Padding(
                  padding: EdgeInsets.only(left: 16, right: 16, bottom: 12),
                  child: Text('Choose Full details to show the cover.'),
                ),
              AppearanceToggle(
                'Glass panel',
                style.glass,
                (v) => save(style.copyWith(glass: v)),
              ),
              AppearanceToggle(
                'Animate artwork',
                style.motion,
                (v) => save(style.copyWith(motion: v)),
                hint:
                    'Gently zooms the cover during playback. Respects reduced motion.',
              ),
              AppearanceToggle(
                'Synced lyrics',
                style.lyrics,
                (v) => save(style.copyWith(lyrics: v)),
                hint:
                    'Shows the current line when available. Hidden in private playback.',
              ),
              AppearanceToggle(
                'Show clock',
                style.clock,
                (v) => save(style.copyWith(clock: v)),
              ),
              AppearanceToggle(
                'Time remaining',
                style.remaining,
                (v) => save(style.copyWith(remaining: v)),
              ),
              AppearanceToggle(
                'Start with touch lock',
                style.startLocked,
                (v) => save(style.copyWith(startLocked: v)),
              ),
              TextButton(
                onPressed:
                    track == null ? null : () => ListeningScreen.show(context),
                child: const Text('Open listening screen'),
              ),
            ],
          ),
          AppearanceNote(
            track == null
                ? 'Play a song to open the listening screen. Hold the lock to restore controls.'
                : 'Also available under More in Now Playing. Hold the lock to restore controls.',
          ),
        ],
      ),
      _Pane(
        id: 'covers',
        preview: preview,
        children: [
          const AppearanceHeading('Cover thumbnails'),
          AppearanceGroup(
            children: [
              _Shapes(style: style, save: save),
              AppearanceToggle(
                'Black and white',
                style.monochrome,
                (v) => save(style.copyWith(monochrome: v)),
              ),
            ],
          ),
          AppearanceNote(
            colors.isAppleX
                ? 'Changes small covers outside the main AppleX tabs. Large artwork and player frames keep their own design.'
                : 'Applies to small track covers. Large artwork and custom player frames keep their own design.',
          ),
        ],
      ),
    ];
    return DefaultTabController(
      length: pages.length,
      animationDuration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 320),
      child: Scaffold(
        backgroundColor:
            colors.isAppleX ? AppleXSettings.canvas(context) : colors.canvas,
        appBar: colors.isAppleX
            ? AppleXSettingsHeader(
                title: 'Personalization',
                closeLabel: 'Back',
                onClose: () => Navigator.of(context).maybePop(),
                trailing: IconButton(
                  tooltip: 'Reset personalization',
                  icon: const Icon(CupertinoIcons.arrow_counterclockwise),
                  onPressed: reset,
                ),
              )
            : AppBar(
                backgroundColor: colors.canvas,
                foregroundColor: colors.ink,
                centerTitle: true,
                title: Text(
                  'Personalization',
                  style: context.text.titleLarge?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.45,
                  ),
                ),
                actions: [
                  IconButton(
                    tooltip: 'Reset personalization',
                    icon: const Icon(Icons.restore_rounded, size: 23),
                    onPressed: reset,
                  ),
                ],
              ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 572),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Tabs(),
                  Expanded(
                    child: TabBarView(children: pages),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs();

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textStyle = context.text.labelLarge?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      letterSpacing: -.2,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 2),
      decoration: BoxDecoration(
        color: colors.ink.withValues(alpha: dark ? .08 : .07),
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, bounds) {
          // Leave room for the longer labels, scrolling only at larger type sizes.
          final width = bounds.maxWidth.clamp(
            MediaQuery.textScalerOf(context).scale(13) * 22,
            double.infinity,
          );
          return TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: EdgeInsets.zero,
            labelStyle: textStyle,
            unselectedLabelStyle: textStyle,
            labelColor: colors.ink,
            unselectedLabelColor: colors.ink.withValues(alpha: .72),
            dividerHeight: 0,
            indicatorSize: TabBarIndicatorSize.tab,
            indicatorAnimation: TabIndicatorAnimation.linear,
            indicatorPadding: const EdgeInsets.all(4),
            indicator: BoxDecoration(
              color: dark
                  ? Color.alphaBlend(
                      colors.ink.withValues(alpha: .18),
                      colors.canvas,
                    )
                  : Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x20000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? colors.accent.withValues(alpha: .14)
                  : Colors.transparent,
            ),
            enableFeedback: false,
            tabs: [
              for (final (name, fraction) in const [
                ('Names', .22),
                ('App icon', .245),
                ('Lock screen', .31),
                ('Covers', .225),
              ])
                SizedBox(
                  width: width * fraction,
                  height: 42,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    child: Center(
                      child:
                          FittedBox(fit: BoxFit.scaleDown, child: Text(name)),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Pane extends StatelessWidget {
  const _Pane({required this.id, required this.children, this.preview});

  final String id;
  final List<Widget> children;
  final Widget? preview;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final pin = preview != null &&
            bounds.maxHeight > 480 &&
            MediaQuery.textScalerOf(context).scale(16) <= 22;
        final scroll = SingleChildScrollView(
          key: PageStorageKey(id),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!pin && preview != null) ...[
                preview!,
                const SizedBox(height: 16),
              ],
              ...children,
            ],
          ),
        );
        if (!pin) return scroll;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: preview,
            ),
            Expanded(child: scroll),
          ],
        );
      },
    );
  }
}

class _NameStyles extends StatelessWidget {
  const _NameStyles({required this.style, required this.save});
  final MusicStyle style;
  final ValueChanged<MusicStyle> save;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    final swap = IconButton(
      tooltip: 'Swap title and artist styles',
      icon: Icon(Icons.swap_horiz_rounded, color: colors.accent, size: 22),
      onPressed: () =>
          save(style.copyWith(titles: style.artists, artists: style.titles)),
    );
    if (MediaQuery.textScalerOf(context).scale(15) > 20) {
      final cases = {for (final value in LetterCase.values) value: value.label};
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: AppearanceHeading('Song titles')),
              swap,
            ],
          ),
          AppearanceGroup(
            children: [
              _Options(
                id: 'titles',
                choices: cases,
                selected: style.titles,
                change: (v) => save(style.copyWith(titles: v)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const AppearanceHeading('Artist names'),
          AppearanceGroup(
            children: [
              _Options(
                id: 'artists',
                choices: cases,
                selected: style.artists,
                change: (v) => save(style.copyWith(artists: v)),
              ),
            ],
          ),
        ],
      );
    }
    final header =
        context.text.titleSmall?.copyWith(color: colors.inkMuted, fontSize: 13);
    Widget row(Widget label, Widget title, Widget artist, {Widget? swap}) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
        child: Row(
          children: [
            Expanded(flex: 5, child: label),
            Expanded(flex: 2, child: title),
            SizedBox(width: 44, child: swap),
            Expanded(flex: 2, child: artist),
          ],
        ),
      );
    }

    Widget choice(LetterCase value, {required bool title}) {
      final active = (title ? style.titles : style.artists) == value;
      return Semantics(
        label: '${title ? 'Song titles' : 'Artist names'}, ${value.label}',
        checked: active,
        inMutuallyExclusiveGroup: true,
        child: InkResponse(
          key: ValueKey('${title ? 'titles' : 'artists'}_$value'),
          radius: 21,
          onTap: () => save(
            title
                ? style.copyWith(titles: value)
                : style.copyWith(artists: value),
          ),
          child: SizedBox(
            height: 46,
            child: Center(
              child: Container(
                width: 21,
                height: 21,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active ? colors.accent : null,
                  border: active
                      ? null
                      : Border.all(
                          color: colors.inkMuted.withValues(alpha: .5),
                          width: 1.4,
                        ),
                ),
                child: active
                    ? Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: colors.onAccent,
                      )
                    : null,
              ),
            ),
          ),
        ),
      );
    }

    return AppearanceGroup(
      children: [
        row(
          Text('Text style', style: header),
          Text('Title', style: header, textAlign: TextAlign.center),
          Text('Artist', style: header, textAlign: TextAlign.center),
          swap: swap,
        ),
        for (final value in LetterCase.values)
          row(
            Text(
              value.label,
              style: context.text.bodyMedium
                  ?.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
            ),
            choice(value, title: true),
            choice(value, title: false),
          ),
      ],
    );
  }
}

class _Options<T extends Object> extends StatelessWidget {
  const _Options({
    required this.id,
    required this.choices,
    required this.selected,
    required this.change,
  });
  final String id;
  final Map<T, String> choices;
  final T selected;
  final ValueChanged<T> change;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    return LayoutBuilder(
      builder: (context, bounds) {
        if (choices.length > 3 ||
            bounds.maxWidth < MediaQuery.textScalerOf(context).scale(13) * 22) {
          return Column(
            children: [
              for (final entry in choices.entries)
                ListTile(
                  key: ValueKey('${id}_${entry.key}'),
                  title: Text(entry.value),
                  selected: selected == entry.key,
                  trailing: selected == entry.key
                      ? Icon(Icons.check_rounded, color: colors.accent)
                      : null,
                  onTap: () => change(entry.key),
                ),
            ],
          );
        }
        return Padding(
          padding: const EdgeInsets.all(12),
          child: CupertinoSlidingSegmentedControl<T>(
            groupValue: selected,
            backgroundColor: colors.ink.withValues(alpha: .07),
            thumbColor: Theme.of(context).brightness == Brightness.dark
                ? Color.alphaBlend(
                    colors.ink.withValues(alpha: .16),
                    colors.surface,
                  )
                : Colors.white,
            onValueChanged: (v) {
              if (v != null) change(v);
            },
            children: {
              for (final entry in choices.entries)
                entry.key: Padding(
                  key: ValueKey('${id}_${entry.key}'),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entry.value,
                      style: context.text.titleSmall
                          ?.copyWith(fontSize: 13, color: colors.ink),
                    ),
                  ),
                ),
            },
          ),
        );
      },
    );
  }
}

const _sampleCover = 'assets/illustrations/mood_city_pop.webp';

double _radius(ThumbnailShape shape, double size) => switch (shape) {
      ThumbnailShape.square => 0,
      ThumbnailShape.circle => size / 2,
      ThumbnailShape.soft => size * .24,
      ThumbnailShape.original => size * .1,
    };

class _Shapes extends StatelessWidget {
  const _Shapes({required this.style, required this.save});
  final MusicStyle style;
  final ValueChanged<MusicStyle> save;

  @override
  Widget build(BuildContext context) {
    const labels = {
      ThumbnailShape.original: 'Original',
      ThumbnailShape.square: 'Square',
      ThumbnailShape.soft: 'Rounded',
      ThumbnailShape.circle: 'Circle',
    };
    return LayoutBuilder(
      builder: (context, bounds) {
        final columns =
            bounds.maxWidth < MediaQuery.textScalerOf(context).scale(13) * 22
                ? 2
                : 4;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: Wrap(
            runSpacing: 12,
            children: [
              for (final entry in labels.entries)
                SizedBox(
                  width: (bounds.maxWidth - 8) / columns,
                  child: ArtworkChoice(
                    key: ValueKey('shape_${entry.key}'),
                    label: entry.value,
                    asset: _sampleCover,
                    size: 52,
                    radius: _radius(entry.key, 52),
                    selected: style.thumbnails == entry.key,
                    onTap: () => save(style.copyWith(thumbnails: entry.key)),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.track, required this.style, this.lock = false});
  final MediaTrack? track;
  final MusicStyle style;
  final bool lock;

  @override
  Widget build(BuildContext context) {
    final hidden = lock && style.lockDetails == LockDetails.hidden;
    final showArt = !lock || style.lockDetails == LockDetails.full;
    final song = track;
    final title = hidden
        ? 'Skift'
        : style.title(song?.title ?? 'After Hours (Official Video)');
    final artist =
        hidden ? 'Private playback' : style.artist(song?.artist ?? 'Luna Park');
    final extras = song?.isLive != true;
    final size = lock ? 58.0 : 80.0;
    final radius = BorderRadius.circular(
      _radius(lock ? ThumbnailShape.original : style.thumbnails, size),
    );
    Widget cover = song == null || song.effectiveArtwork.isEmpty
        ? Image.asset(
            _sampleCover,
            width: size,
            height: size,
            fit: BoxFit.cover,
            alignment: Alignment.bottomCenter,
          )
        : TrackArtwork(
            imageUrl: song.artworkUrl,
            localPath: song.localCoverPath,
            seed: song.accentSeed,
            size: size,
            disableOuterClip: true,
            fallbackVideoId: song.videoId ?? '',
          );
    if (!lock && style.monochrome) {
      cover = ColorFiltered(
        colorFilter: TrackArtwork.monochromeFilter,
        child: cover,
      );
    }

    return Semantics(
      container: true,
      label: lock
          ? 'Lock screen preview'
          : song == null
              ? 'Sample track'
              : 'Now playing',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: ColoredBox(
          color: showArt ? const Color(0xff242426) : context.tokens.surface,
          child: Stack(
            children: [
              if (showArt)
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: RepaintBoundary(
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: 25,
                          sigmaY: 25,
                          tileMode: TileMode.clamp,
                        ),
                        child: FittedBox(fit: BoxFit.cover, child: cover),
                      ),
                    ),
                  ),
                ),
              ColoredBox(
                color: showArt
                    ? Colors.black.withValues(alpha: .55)
                    : Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          if (showArt) ...[
                            DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: radius,
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 10,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child:
                                  ClipRRect(borderRadius: radius, child: cover),
                            ),
                            const SizedBox(width: 16),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.titleMedium?.copyWith(
                                    fontSize: lock ? 16 : 18,
                                    letterSpacing: -.35,
                                    height: 1.16,
                                    color: showArt
                                        ? Colors.white
                                        : context.tokens.ink,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodyMedium?.copyWith(
                                    color: showArt
                                        ? Colors.white.withValues(alpha: .8)
                                        : context.tokens.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (lock) ...[
                        const SizedBox(height: 12),
                        ExcludeSemantics(
                          child: IconTheme(
                            data: IconThemeData(
                              color:
                                  showArt ? Colors.white : context.tokens.ink,
                              size: 25,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                if (extras)
                                  LockActionButton(
                                    style.firstAction,
                                    preview: true,
                                  ),
                                const Icon(Icons.skip_previous_rounded),
                                Consumer(
                                  builder: (_, ref, __) => Icon(
                                    ref.watch(
                                      audioControllerProvider
                                          .select((s) => s.isPlaying),
                                    )
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 34,
                                  ),
                                ),
                                const Icon(Icons.skip_next_rounded),
                                if (extras)
                                  LockActionButton(
                                    style.secondAction,
                                    preview: true,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
