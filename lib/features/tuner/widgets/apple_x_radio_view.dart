import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoSlidingSegmentedControl;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/radio_station.dart';
import '../../../core/network/direct_radio_client.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../shared/widgets/animated_playing_bars.dart';
import '../../../shared/widgets/skift_floating_more_modal.dart';
import '../../../shared/widgets/skift_skeleton.dart';
import '../../../shared/widgets/track_artwork.dart';
import '../../shell/widgets/apple_x_dock.dart';

const _art = 'assets/illustrations';
const _categories = '$_art/applex_categories';
const _covers = {
  'top': '$_art/mood_manila_fm.webp',
  'pop': '$_categories/cat_hits.webp',
  'jazz': '$_categories/cat_jazz.webp',
  'rock': '$_categories/cat_rock.webp',
  'electronic': '$_categories/cat_electronic.webp',
  'chill': '$_categories/cat_chill.webp',
  'trending': '$_categories/cat_party.webp',
  'lofi': '$_categories/cat_lofi.webp',
  'classical': '$_categories/cat_classical.webp',
  'hiphop': '$_categories/cat_hiphop.webp',
  'indie': '$_categories/cat_indie.webp',
  'dance': '$_categories/cat_dj_mixes.webp',
  'news': '$_art/radio_sunset.webp',
};
const _tabs = ['Discover', 'Saved', 'Recent', 'Custom'];
final _categoryNames = Map.fromEntries(
  DirectRadioClient.categories.map((c) => MapEntry(c.$1, c.$2)),
);
const _inset = EdgeInsets.symmetric(horizontal: 16);

TextStyle _type(double size, Color color,
        {FontWeight weight = FontWeight.w600, double spacing = 0}) =>
    TextStyle(
      fontSize: size,
      color: color,
      fontWeight: weight,
      letterSpacing: spacing,
      height: 1.18,
    );

Iterable<ImageProvider> get appleXRadioCovers sync* {
  yield const AssetImage('$_art/radio_sunset.webp');
  for (final path in _covers.values.take(6)) {
    yield ResizeImage(AssetImage(path), width: 420);
  }
}

class AppleXRadioView extends StatelessWidget {
  const AppleXRadioView({
    super.key,
    required this.offlineMode,
    required this.stationsAsync,
    required this.countries,
    required this.selectedCountry,
    required this.countryName,
    required this.selectedCategory,
    required this.searchController,
    required this.searchQuery,
    required this.vault,
    required this.activeStation,
    required this.activeStationKey,
    required this.isRadioPlaying,
    required this.isBuffering,
    required this.sleepTimerActive,
    required this.sleepTimerLabel,
    required this.selectedTabIndex,
    required this.onSelectTabIndex,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSelectCategory,
    required this.onOpenCountryPicker,
    required this.onTuneStation,
    required this.onTogglePlayPause,
    required this.onToggleSave,
    required this.onRandomStation,
    required this.onAddCustom,
    this.onDeleteCustom,
    required this.onOpenSleepTimer,
    required this.onRetryDirectory,
  });

  final bool offlineMode;
  final AsyncValue<List<RadioStation>> stationsAsync;
  final List<RadioCountryEntry> countries;
  final String selectedCountry;
  final String countryName;
  final String selectedCategory;
  final TextEditingController searchController;
  final String searchQuery;
  final RadioVaultState vault;
  final RadioStation? activeStation;
  final String? activeStationKey;
  final bool isRadioPlaying;
  final bool isBuffering;
  final bool sleepTimerActive;
  final String sleepTimerLabel;
  final int selectedTabIndex;
  final ValueChanged<int> onSelectTabIndex;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onOpenCountryPicker;
  final void Function(RadioStation station, List<RadioStation> context)
      onTuneStation;
  final VoidCallback onTogglePlayPause;
  final ValueChanged<RadioStation> onToggleSave;
  final VoidCallback onRandomStation;
  final VoidCallback onAddCustom;
  final ValueChanged<RadioStation>? onDeleteCustom;
  final VoidCallback onOpenSleepTimer;
  final VoidCallback onRetryDirectory;

  void _openRadioMenu(BuildContext context) {
    HapticFeedback.selectionClick();
    showSkiftFloatingMoreModal<void>(
      context,
      barrierLabel: 'Radio options',
      builder: (sheetCtx) => SkiftFloatingMoreModal(
        maxWidth: 280,
        children: [
          SkiftFloatingMoreItem(
            icon: Icons.public_rounded,
            label: 'Country · $countryName',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onOpenCountryPicker();
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.shuffle_rounded,
            label: 'Surprise Station',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onRandomStation();
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.bedtime_outlined,
            label: sleepTimerActive ? sleepTimerLabel : 'Sleep Timer',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onOpenSleepTimer();
            },
          ),
          SkiftFloatingMoreItem(
            icon: Icons.add_link_rounded,
            label: 'Add Custom Stream',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onAddCustom();
            },
          ),
          const SkiftFloatingMoreDivider(),
          SkiftFloatingMoreItem(
            icon: Icons.refresh_rounded,
            label: 'Refresh Directory',
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onRetryDirectory();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF121214);
    final muted = dark ? const Color(0xFFABABB0) : const Color(0xFF64646B);
    final accent = appleXAccent(context);
    final safe = MediaQuery.paddingOf(context);
    final compact = MediaQuery.sizeOf(context).width < 350 ||
        MediaQuery.textScalerOf(context).scale(13) > 15;
    final discover = selectedTabIndex == 0;
    final category = selectedCategory == 'all' ? 'top' : selectedCategory;
    final available = switch (selectedTabIndex) {
      1 => vault.saved,
      2 => vault.recent,
      3 => vault.custom,
      _ => stationsAsync.valueOrNull ?? const <RadioStation>[],
    };
    final q = searchQuery.trim().toLowerCase();
    final filtered = q.isEmpty
        ? available
        : available
            .where(
              (s) =>
                  s.name.toLowerCase().contains(q) ||
                  s.locationLabel.toLowerCase().contains(q) ||
                  s.tags.any((t) => t.toLowerCase().contains(q)),
            )
            .toList(growable: false);
    final saved = vault.saved.map((s) => s.stableKey).toSet();
    final loading = discover && !offlineMode && stationsAsync.isLoading;
    final featured = filtered.take(6).toList();
    // Keep the station under the listener's finger when playback changes.
    if (activeStation != null &&
        activeStationKey != null &&
        q.isEmpty &&
        !featured.any((s) => s.stableKey == activeStation!.stableKey) &&
        filtered.any((s) => s.stableKey == activeStation!.stableKey)) {
      featured.add(activeStation!);
    }
    void play(RadioStation station) {
      if (offlineMode) return;
      if (activeStationKey == station.stableKey) {
        if (!isBuffering) onTogglePlayPause();
      } else {
        onTuneStation(station, filtered);
      }
    }

    final heading = switch (selectedTabIndex) {
      1 => 'Saved Stations',
      2 => 'Recently Played',
      3 => 'Custom Streams',
      _ when q.isNotEmpty => 'Search Results',
      _ when category == 'top' => 'Top Stations',
      _ => '${_categoryNames[category] ?? 'Live'} Stations',
    };
    return ColoredBox(
      key: const Key('apple_x_radio_view'),
      color: dark ? Colors.black : const Color(0xFFF7F7F9),
      child: CustomScrollView(
        key: const Key('apple_x_radio_scroll'),
        physics: SkiftScrollPhysics.vertical,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, safe.top + 10, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Radio',
                            key: const Key('apple_x_radio_title'),
                            style: _type(34, ink,
                                weight: FontWeight.w800, spacing: -1),
                            maxLines: 1,
                          ),
                        ),
                      ),
                      if (discover && !offlineMode) ...[
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(context).width * .5),
                          child: AppleXGlassCapsule(
                            borderRadius: BorderRadius.circular(24),
                            dark: dark,
                            child: TextButton(
                              key: const Key('apple_x_radio_country_pill'),
                              onPressed: onOpenCountryPicker,
                              style: TextButton.styleFrom(
                                foregroundColor: ink,
                                minimumSize: const Size(0, 44),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(CupertinoIcons.globe,
                                      size: 17, color: ink),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      compact && selectedCountry.isNotEmpty
                                          ? selectedCountry
                                          : countryName,
                                      semanticsLabel: countryName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _type(13, ink),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(CupertinoIcons.chevron_down,
                                      color: ink, size: 12),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      AppleXGlassCapsule(
                        borderRadius: BorderRadius.circular(24),
                        dark: dark,
                        child: IconButton(
                          key: const Key('apple_x_radio_more_btn'),
                          tooltip: 'Radio options',
                          onPressed: () => _openRadioMenu(context),
                          icon: Badge(
                            isLabelVisible: sleepTimerActive,
                            child: Icon(CupertinoIcons.ellipsis,
                                size: 22, color: ink),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  CupertinoSlidingSegmentedControl<int>(
                    groupValue: selectedTabIndex,
                    backgroundColor: ink.withAlpha(dark ? 26 : 16),
                    thumbColor: dark ? const Color(0xFF424245) : Colors.white,
                    onValueChanged: (i) {
                      if (i != null && i != selectedTabIndex) {
                        onClearSearch();
                        onSelectTabIndex(i);
                      }
                    },
                    children: {
                      for (var i = 0; i < _tabs.length; i++)
                        i: Padding(
                          key: Key('apple_x_radio_tab_$i'),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 9),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _tabs[i],
                              style: _type(
                                14,
                                i == selectedTabIndex ? ink : muted,
                                weight: i == selectedTabIndex
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                    },
                  ),
                ],
              ),
            ),
          ),
          if (offlineMode)
            SliverToBoxAdapter(
              child: _Notice(
                icon: CupertinoIcons.wifi_slash,
                title: 'Radio is offline',
                detail: 'Turn off Offline Mode to stream stations.',
                ink: ink,
                muted: muted,
              ),
            ),
          if (discover && !offlineMode) ...[
            if (loading && featured.isEmpty)
              const SliverPadding(
                padding: _inset,
                sliver: SliverToBoxAdapter(
                  child:
                      SkiftShimmer(child: SkeletonBox(height: 215, radius: 21)),
                ),
              )
            else if (featured.isNotEmpty)
              SliverToBoxAdapter(
                child: _LiveCarousel(
                  key: ValueKey((selectedCountry, category, q)),
                  stations: featured,
                  saved: saved,
                  activeKey: activeStationKey,
                  playing: isRadioPlaying,
                  buffering: isBuffering,
                  onPlay: play,
                  onSave: onToggleSave,
                  ink: ink,
                ),
              ),
            _CategoryGrid(
              selected: category,
              ink: ink,
              accent: accent,
              onSelect: onSelectCategory,
            ),
          ],
          if (!offlineMode || !discover) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, discover ? 16 : 2, 12, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        heading,
                        style: _type(
                          22,
                          ink,
                          weight: FontWeight.w800,
                          spacing: -.5,
                        ),
                      ),
                    ),
                    if (selectedTabIndex == 3)
                      IconButton(
                        onPressed: onAddCustom,
                        tooltip: 'Add Custom Stream',
                        icon: Icon(CupertinoIcons.plus_circle_fill,
                            color: accent),
                      )
                    else if (discover && available.isNotEmpty)
                      IconButton(
                        onPressed: onRandomStation,
                        tooltip: 'Surprise Station',
                        icon: Icon(CupertinoIcons.shuffle, color: accent),
                      ),
                  ],
                ),
              ),
            ),
            if (discover || available.isNotEmpty)
              SliverToBoxAdapter(
                key: const Key('apple_x_radio_search_section'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 5, 16, 8),
                  child: TextField(
                    key: const Key('apple_x_radio_search'),
                    controller: searchController,
                    onChanged: onSearchChanged,
                    style: _type(16, ink, weight: FontWeight.w500),
                    textInputAction: TextInputAction.search,
                    cursorColor: accent,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: ink.withAlpha(dark ? 26 : 15),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      prefixIcon:
                          Icon(CupertinoIcons.search, color: muted, size: 20),
                      hintText: discover
                          ? 'Search stations'
                          : 'Filter stations or genres',
                      hintStyle: _type(16, muted, weight: FontWeight.w500),
                      suffixIcon: searchController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: onClearSearch,
                              icon: Icon(CupertinoIcons.xmark_circle_fill,
                                  color: muted, size: 18),
                            ),
                    ),
                  ),
                ),
              ),
            if (loading && filtered.isEmpty)
              const SliverToBoxAdapter(
                child: SkiftShimmer(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      spacing: 14,
                      children: [
                        SkeletonBox(height: 54),
                        SkeletonBox(height: 54),
                      ],
                    ),
                  ),
                ),
              )
            else if (filtered.isEmpty)
              SliverToBoxAdapter(child: _emptyState(ink, muted, q))
            else
              SliverList.builder(
                itemCount: filtered.length,
                itemBuilder: (context, i) {
                  final station = filtered[i];
                  final active = station.stableKey == activeStationKey;
                  return _StationRow(
                    key: ValueKey(station.stableKey),
                    station: station,
                    ink: ink,
                    muted: muted,
                    accent: accent,
                    active: active,
                    playing: active && isRadioPlaying,
                    buffering: active && isBuffering,
                    saved: saved.contains(station.stableKey),
                    onPlay: offlineMode ? null : () => play(station),
                    onSave: () => onToggleSave(station),
                    onDelete: station.isCustom && onDeleteCustom != null
                        ? () => onDeleteCustom!(station)
                        : null,
                  );
                },
              ),
          ],
          SliverToBoxAdapter(child: SizedBox(height: 176 + safe.bottom)),
        ],
      ),
    );
  }

  Widget _emptyState(Color ink, Color muted, String query) {
    final (icon, title, detail, action, callback) = switch (selectedTabIndex) {
      0 when stationsAsync.hasError => (
          CupertinoIcons.antenna_radiowaves_left_right,
          'Stations unavailable',
          'Check your connection and try again.',
          'Try Again',
          onRetryDirectory
        ),
      _ when query.isNotEmpty => (
          CupertinoIcons.search,
          'No matches',
          'Try a different station name.',
          'Clear search',
          onClearSearch
        ),
      1 => (
          CupertinoIcons.heart,
          'No saved stations',
          'Tap a heart to save a station here.',
          'Discover',
          () => onSelectTabIndex(0)
        ),
      2 => (
          CupertinoIcons.clock,
          'Nothing played yet',
          'Stations you listen to will appear here.',
          'Discover',
          () => onSelectTabIndex(0)
        ),
      3 => (
          CupertinoIcons.link,
          'Add your first stream',
          'Listen using a station’s stream URL.',
          'Add Custom Stream',
          onAddCustom
        ),
      _ => (
          CupertinoIcons.globe,
          'No stations found',
          'Try another category or country.',
          'Choose Country',
          onOpenCountryPicker
        ),
    };
    return _Notice(
      icon: icon,
      title: title,
      detail: detail,
      ink: ink,
      muted: muted,
      action: action,
      onTap: callback,
    );
  }
}

class _LiveCarousel extends StatefulWidget {
  const _LiveCarousel({
    super.key,
    required this.stations,
    required this.saved,
    required this.activeKey,
    required this.playing,
    required this.buffering,
    required this.onPlay,
    required this.onSave,
    required this.ink,
  });

  final List<RadioStation> stations;
  final Set<String> saved;
  final String? activeKey;
  final bool playing, buffering;
  final ValueChanged<RadioStation> onPlay, onSave;
  final Color ink;

  @override
  State<_LiveCarousel> createState() => _LiveCarouselState();
}

class _LiveCarouselState extends State<_LiveCarousel> {
  late final _pages = PageController(
    keepPage: false,
    initialPage: widget.stations
        .indexWhere((s) => s.stableKey == widget.activeKey)
        .clamp(0, widget.stations.length - 1),
  );
  late int _index = _pages.initialPage;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, bounds) {
            final scaler = MediaQuery.textScalerOf(context);
            // Reserve both lines of the station name at large text sizes.
            final minHeight = 88 +
                1.18 *
                    (2 * scaler.scale(26) +
                        2 * scaler.scale(11) +
                        scaler.scale(14));
            return SizedBox(
              height: (bounds.maxWidth * .59)
                  .clamp(204.0, 320.0)
                  .clamp(minHeight, double.infinity),
              child: PageView.builder(
                key: const Key('apple_x_live_radio_heading'),
                controller: _pages,
                physics: SkiftScrollPhysics.page,
                itemCount: widget.stations.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final station = widget.stations[i];
                  final active = widget.activeKey == station.stableKey;
                  return Padding(
                    padding: _inset,
                    child: _Broadcast(
                      station: station,
                      index: i,
                      playing: active && widget.playing,
                      buffering: active && widget.buffering,
                      saved: widget.saved.contains(station.stableKey),
                      onPlay: () => widget.onPlay(station),
                      onSave: () => widget.onSave(station),
                    ),
                  );
                },
              ),
            );
          },
        ),
        if (widget.stations.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                for (var i = 0; i < widget.stations.length; i++)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color:
                          i == _index ? widget.ink : widget.ink.withAlpha(60),
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(dimension: 6),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Broadcast extends StatelessWidget {
  const _Broadcast({
    required this.station,
    required this.index,
    required this.playing,
    required this.buffering,
    required this.saved,
    required this.onPlay,
    required this.onSave,
  });

  final RadioStation station;
  final int index;
  final bool playing, buffering, saved;
  final VoidCallback onPlay, onSave;

  static const _artwork = [
    '$_art/radio_sunset.webp',
    '$_art/mood_city_pop.webp',
    '$_art/mood_late_night.webp',
    '$_art/mood_electronic.webp',
    '$_art/mood_lofi_tape.webp',
    '$_art/mood_slowed_reverb.webp',
    '$_art/mood_manila_fm.webp',
  ];

  @override
  Widget build(BuildContext context) {
    final status = buffering
        ? 'Connecting'
        : playing
            ? 'On Air'
            : 'Live Radio';
    return Material(
      borderRadius: BorderRadius.circular(21),
      clipBehavior: Clip.antiAlias,
      color: const Color(0xFF351F39),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            _artwork[index % _artwork.length],
            fit: BoxFit.cover,
            alignment: index == 0 ? Alignment.centerRight : Alignment.center,
            excludeFromSemantics: true,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x28000000),
                  Color(0x08000000),
                  Color(0xE0000000)
                ],
                stops: [0, .32, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 14, 14, 17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(120),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (playing && !buffering)
                              const AnimatedPlayingBars(
                                  color: Color(0xFFFF5366),
                                  width: 14,
                                  height: 12)
                            else
                              const Icon(Icons.circle,
                                  size: 8, color: Color(0xFFFF5366)),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                status.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _type(11, Colors.white,
                                    weight: FontWeight.w800, spacing: .85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 46),
                  ],
                ),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (station.tags.isNotEmpty) ...[
                            Text(
                              station.tags.take(2).join('  ·  ').toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _type(11, kAppleXAccent,
                                  weight: FontWeight.w700, spacing: 1.1),
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            station.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _type(26, Colors.white,
                                weight: FontWeight.w800, spacing: -.65),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            station.locationLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _type(14, Colors.white.withAlpha(223),
                                weight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    CircleAvatar(
                      radius: 25,
                      backgroundColor: Colors.white,
                      child: buffering
                          ? const _BufferIndicator(color: Colors.black)
                          : Icon(
                              playing
                                  ? CupertinoIcons.pause_fill
                                  : CupertinoIcons.play_fill,
                              size: 23,
                              color: Colors.black,
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Semantics(
              label: buffering
                  ? 'Connecting to ${station.name}'
                  : playing
                      ? 'Pause ${station.name}'
                      : 'Play ${station.name}',
              button: true,
              child: InkWell(
                key: Key('apple_x_radio_play_${station.stableKey}'),
                onTap: buffering ? null : onPlay,
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 9,
            child: IconButton(
              key: Key('apple_x_radio_save_${station.stableKey}'),
              tooltip: saved ? 'Remove from Saved' : 'Save station',
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withAlpha(95),
                foregroundColor: Colors.white,
              ),
              onPressed: onSave,
              icon: Icon(
                  saved ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
                  size: 21),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryGrid extends StatefulWidget {
  const _CategoryGrid(
      {required this.selected,
      required this.ink,
      required this.accent,
      required this.onSelect});
  final String selected;
  final Color ink, accent;
  final ValueChanged<String> onSelect;

  @override
  State<_CategoryGrid> createState() => _CategoryGridState();
}

class _CategoryGridState extends State<_CategoryGrid> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final ids = _covers.keys.toList();
    if (!_expanded && ids.indexOf(widget.selected) >= 6) {
      ids[5] = widget.selected;
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Categories',
                    style: _type(
                      22,
                      widget.ink,
                      weight: FontWeight.w800,
                      spacing: -.5,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Text(_expanded ? 'Show Less' : 'See All',
                      style: _type(15, widget.accent)),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: _inset,
          sliver: SliverLayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.crossAxisExtent;
              final columns = width >= 620
                  ? 6
                  : width < 270 ||
                          MediaQuery.textScalerOf(context).scale(16) > 20
                      ? 2
                      : 3;
              final height = (width / columns * .67).clamp(68.0, 128.0);
              return SliverGrid.builder(
                key: const Key('apple_x_radio_quick_grid'),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 9,
                  mainAxisSpacing: 9,
                  mainAxisExtent: height,
                ),
                itemCount: _expanded ? ids.length : 6,
                itemBuilder: (context, i) {
                  final id = ids[i];
                  final label = id == 'top' ? 'Top' : _categoryNames[id]!;
                  final selected = widget.selected == id;
                  return Semantics(
                    button: true,
                    selected: selected,
                    child: Material(
                      color: const Color(0xFF232326),
                      borderRadius: BorderRadius.circular(13),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(_covers[id]!,
                              fit: BoxFit.cover,
                              excludeFromSemantics: true,
                              cacheWidth: 420),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x14000000), Color(0xBA000000)],
                              ),
                              borderRadius: BorderRadius.circular(13),
                              border: selected
                                  ? Border.all(color: widget.accent, width: 2)
                                  : null,
                            ),
                          ),
                          Positioned(
                            left: 10,
                            right: 8,
                            bottom: 9,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                label,
                                style: _type(
                                  17,
                                  Colors.white,
                                  weight: FontWeight.w800,
                                  spacing: -.3,
                                ),
                              ),
                            ),
                          ),
                          if (selected)
                            const Positioned(
                              top: 7,
                              right: 7,
                              child: Icon(
                                CupertinoIcons.check_mark_circled_solid,
                                size: 17,
                                color: Colors.white,
                              ),
                            ),
                          Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              key: Key('apple_x_radio_tile_$id'),
                              onTap: () => widget.onSelect(id),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _StationRow extends StatelessWidget {
  const _StationRow({
    super.key,
    required this.station,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.active,
    required this.playing,
    required this.buffering,
    required this.saved,
    required this.onPlay,
    required this.onSave,
    required this.onDelete,
  });

  final RadioStation station;
  final Color ink, muted, accent;
  final bool active, playing, buffering, saved;
  final VoidCallback? onPlay, onDelete;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final seed = station.stableKey.hashCode.abs();
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: buffering ? null : onPlay,
        child: Padding(
          padding: const EdgeInsets.only(left: 16, right: 6),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: SizedBox.square(
                  dimension: 54,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (station.favicon.trim().isNotEmpty)
                        TrackArtwork(
                          imageUrl: station.favicon,
                          seed: seed,
                          size: 54,
                          radius: 0,
                          isLive: true,
                          disableInnerRepaintBoundary: true,
                          disableOuterClip: true,
                        )
                      else
                        ColoredBox(
                          color: Colors
                              .primaries[seed % Colors.primaries.length]
                              .shade800,
                          child: const Icon(
                            CupertinoIcons.antenna_radiowaves_left_right,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      if (active)
                        ColoredBox(
                          color: Colors.black54,
                          child: Center(
                            child: buffering
                                ? const _BufferIndicator(color: Colors.white)
                                : playing
                                    ? const AnimatedPlayingBars(
                                        color: kAppleXAccent,
                                        width: 20,
                                        height: 17)
                                    : const Icon(CupertinoIcons.play_fill,
                                        color: Colors.white, size: 17),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 72),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                      border: Border(
                          bottom:
                              BorderSide(color: ink.withAlpha(30), width: .5))),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              station.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _type(16, active ? accent : ink),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              buffering ? 'Connecting…' : station.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _type(13, muted, weight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: onSave,
                        tooltip: saved ? 'Remove from Saved' : 'Save station',
                        icon: Icon(
                          saved
                              ? CupertinoIcons.heart_fill
                              : CupertinoIcons.heart,
                          size: 21,
                          color: saved ? accent : muted,
                        ),
                      ),
                      if (onDelete != null)
                        IconButton(
                          onPressed: onDelete,
                          tooltip: 'Delete custom stream',
                          icon: Icon(
                            CupertinoIcons.trash,
                            size: 19,
                            color: muted,
                          ),
                        ),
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

class _BufferIndicator extends StatelessWidget {
  const _BufferIndicator({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 19,
        child: CircularProgressIndicator(color: color, strokeWidth: 2),
      );
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.title,
    required this.detail,
    required this.ink,
    required this.muted,
    this.action,
    this.onTap,
  });

  final IconData icon;
  final String title, detail;
  final Color ink, muted;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
      child: Column(
        children: [
          Icon(icon, color: muted, size: 34),
          const SizedBox(height: 12),
          Text(title,
              style: _type(19, ink, weight: FontWeight.w700),
              textAlign: TextAlign.center),
          const SizedBox(height: 5),
          Text(detail,
              style: _type(15, muted, weight: FontWeight.w500),
              textAlign: TextAlign.center),
          if (action != null)
            TextButton(
              onPressed: onTap,
              child: Text(
                action!,
                style: _type(15, appleXAccent(context)),
              ),
            ),
        ],
      ),
    );
  }
}
