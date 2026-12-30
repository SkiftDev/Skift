import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/radio_station.dart';
import '../../../core/network/direct_radio_client.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../shared/widgets/country_flag_icon.dart';
import '../../../shared/widgets/skift_skeleton.dart';
import '../../../shared/widgets/minx_m3e_kit.dart';
import 'radio_player.dart';
import 'radio_station_row.dart';

class MinxRadioView extends ConsumerWidget {
  const MinxRadioView({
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
    this.hasLiveTrack = false,
    required this.onOpenSleepTimer,
    required this.onRetryDirectory,
    super.key,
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
  final bool hasLiveTrack;
  final bool isBuffering;
  final bool sleepTimerActive;
  final String sleepTimerLabel;
  final int selectedTabIndex; // 0 = Discover, 1 = Saved, 2 = Recent, 3 = Custom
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

  static const _categories = DirectRadioClient.categories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bottomInset = MinxPalette.bottomScrollClearance(context);
    final loadedStations = stationsAsync.valueOrNull ?? const <RadioStation>[];
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );

    final featured = activeStation ?? loadedStations.firstOrNull;
    final showPlayer = !offlineMode &&
        featured != null &&
        searchQuery.isEmpty &&
        (activeStation != null ||
            (selectedTabIndex == 0 && !stationsAsync.isLoading));
    return ColoredBox(
      color: MinxPalette.canvas(context),
      child: Column(
        children: [
          // 1. MinX-M3E large title header + glass controls
          MinxGlassHeader(
            key: const Key('minx_radio_header'),
            title: 'Radio',
            actions: [
              MinxGlassIconButton(
                key: const Key('minx_radio_sleep_btn'),
                icon: Icons.bedtime_outlined,
                tooltip: sleepTimerActive ? sleepTimerLabel : 'Sleep timer',
                active: sleepTimerActive,
                badgeDot: sleepTimerActive,
                onTap: onOpenSleepTimer,
              ),
              MinxGlassIconButton(
                key: const Key('minx_radio_add_btn'),
                icon: Icons.add_rounded,
                tooltip: 'Add custom stream',
                onTap: onAddCustom,
              ),
            ],
          ),

          // 2. Scrollable radio experience
          Expanded(
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              primary: false,
              physics: SkiftScrollPhysics.vertical,
              slivers: [
                if (!offlineMode &&
                    selectedTabIndex == 0 &&
                    searchQuery.isEmpty &&
                    stationsAsync.isLoading &&
                    !showPlayer)
                  const SliverPadding(
                    padding: EdgeInsets.fromLTRB(18, 4, 18, 14),
                    sliver: SliverToBoxAdapter(
                      child: SkeletonBox(height: 180, radius: 24),
                    ),
                  ),
                if (showPlayer)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                    sliver: SliverToBoxAdapter(
                      child: RadioPlayer(
                        station: featured,
                        isCurrent: hasLiveTrack,
                        isPlaying: isRadioPlaying,
                        isBuffering: isBuffering,
                        isSaved: vault.isSaved(featured),
                        reduceMotion: reduceMotion ||
                            MediaQuery.disableAnimationsOf(context),
                        onPlay: activeStation == null
                            ? () => onTuneStation(featured, loadedStations)
                            : onTogglePlayPause,
                        onSave: () => onToggleSave(featured),
                        onShuffle:
                            loadedStations.length > 1 ? onRandomStation : null,
                      ),
                    ),
                  ),
                // Search bar + Country pill
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
                  sliver: SliverToBoxAdapter(
                    child: Builder(
                      builder: (context) {
                        final expressive = MinxPalette.isExpressive(context);
                        final barRadius = BorderRadius.circular(
                          expressive ? 999 : 14,
                        );
                        return Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 44,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: MinxPalette.groupedSurface(context),
                                  borderRadius: barRadius,
                                  border: Border.all(
                                    color: MinxPalette.glassBorder(context),
                                    width: 0.75,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.search_rounded,
                                      size: 19,
                                      color:
                                          MinxPalette.secondaryLabel(context),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: TextField(
                                        key: const Key(
                                          'minx_radio_search_input',
                                        ),
                                        controller: searchController,
                                        enabled: !offlineMode,
                                        onChanged: onSearchChanged,
                                        maxLines: 1,
                                        textInputAction: TextInputAction.search,
                                        textAlignVertical:
                                            TextAlignVertical.center,
                                        style: TextStyle(
                                          fontSize: 14,
                                          height: 1.25,
                                          color: MinxPalette.label(context),
                                        ),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          isCollapsed: true,
                                          filled: false,
                                          contentPadding: EdgeInsets.zero,
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          disabledBorder: InputBorder.none,
                                          hintText: offlineMode
                                              ? 'Search unavailable offline'
                                              : 'Search stations',
                                          hintStyle: TextStyle(
                                            fontSize: 14,
                                            height: 1.25,
                                            color: MinxPalette.tertiaryLabel(
                                              context,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    ValueListenableBuilder<TextEditingValue>(
                                      valueListenable: searchController,
                                      builder: (context, value, _) {
                                        if (value.text.isEmpty &&
                                            searchQuery.isEmpty) {
                                          return const SizedBox.shrink();
                                        }
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(left: 6),
                                          child: GestureDetector(
                                            key: const Key(
                                              'minx_radio_search_clear_btn',
                                            ),
                                            behavior: HitTestBehavior.opaque,
                                            onTap: onClearSearch,
                                            child: Padding(
                                              padding: const EdgeInsets.all(4),
                                              child: Icon(
                                                Icons.close_rounded,
                                                size: 17,
                                                color:
                                                    MinxPalette.secondaryLabel(
                                                  context,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Material(
                              color: MinxPalette.groupedSurface(context),
                              borderRadius: barRadius,
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                borderRadius: barRadius,
                                onTap: onOpenCountryPicker,
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: barRadius,
                                    border: Border.all(
                                      color: MinxPalette.glassBorder(context),
                                      width: 0.75,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (selectedCountry.isNotEmpty) ...[
                                        CountryFlagIcon(
                                          countryCode: selectedCountry,
                                          width: 18,
                                          height: 13,
                                        ),
                                        const SizedBox(width: 6),
                                      ] else ...[
                                        Icon(
                                          Icons.public_rounded,
                                          size: 16,
                                          color: MinxPalette.label(context),
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Text(
                                        selectedCountry.isEmpty
                                            ? 'All'
                                            : selectedCountry,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: MinxPalette.label(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),

                // Radio segmented tabs (text-only in MinimalX, expressive icons when enabled)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                  sliver: SliverToBoxAdapter(
                    child: MinxCapsuleTabs<int>(
                      selected: selectedTabIndex,
                      onSelected: onSelectTabIndex,
                      accents: MinxPalette.isDark(context)
                          ? const [
                              Color(0xFFB59AE8),
                              Color(0xFFE598AC),
                              Color(0xFF84C9C2),
                              Color(0xFFDFB885),
                            ]
                          : const [
                              Color(0xFF6B53A6),
                              Color(0xFFB8546E),
                              Color(0xFF39827B),
                              Color(0xFF7B8598),
                            ],
                      items: MinxPalette.useExpressiveIcons(context)
                          ? const [
                              (
                                value: 0,
                                label: 'Discover',
                                icon: Icons.explore_rounded,
                              ),
                              (
                                value: 1,
                                label: 'Saved',
                                icon: Icons.favorite_rounded,
                              ),
                              (
                                value: 2,
                                label: 'Recent',
                                icon: Icons.history_rounded,
                              ),
                              (
                                value: 3,
                                label: 'Custom',
                                icon: Icons.cell_tower_rounded,
                              ),
                            ]
                          : const [
                              (value: 0, label: 'Discover', icon: null),
                              (value: 1, label: 'Saved', icon: null),
                              (value: 2, label: 'Recent', icon: null),
                              (value: 3, label: 'Custom', icon: null),
                            ],
                    ),
                  ),
                ),

                // Category pills when browsing Discover
                if (selectedTabIndex == 0 &&
                    !offlineMode &&
                    searchQuery.isEmpty)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 36,
                      child: ListView.separated(
                        primary: false,
                        scrollDirection: Axis.horizontal,
                        physics: SkiftScrollPhysics.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        itemCount: _categories.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 7),
                        itemBuilder: (context, idx) {
                          final (id, label) = _categories[idx];
                          return MinxGlassPill(
                            label: label,
                            selected: selectedCategory == id,
                            onTap: () => onSelectCategory(id),
                          );
                        },
                      ),
                    ),
                  ),

                // Station list content
                ..._buildStationSlivers(context, loadedStations),

                SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildStationSlivers(
    BuildContext context,
    List<RadioStation> loadedStations,
  ) {
    if (selectedTabIndex == 1) {
      return _stationGroup(
        context,
        title: 'Saved Stations',
        stations: vault.saved,
        emptyIcon: Icons.favorite_border_rounded,
        emptyTitle: 'No saved stations yet',
        emptySubtitle: 'Tap the heart on any live broadcast to pin it here.',
      );
    }
    if (selectedTabIndex == 2) {
      return _stationGroup(
        context,
        title: 'Recently Tuned',
        stations: vault.recent,
        emptyIcon: Icons.history_rounded,
        emptyTitle: 'No listening history',
        emptySubtitle: 'Stations you tune into will appear here.',
      );
    }
    if (selectedTabIndex == 3) {
      return _stationGroup(
        context,
        title: 'Custom Streams',
        stations: vault.custom,
        emptyIcon: Icons.cell_tower_rounded,
        emptyTitle: 'No custom streams',
        emptySubtitle:
            'Tap + in the header to add an icecast, .pls or .m3u URL.',
      );
    }

    if (offlineMode) {
      return [
        const SliverPadding(
          padding: EdgeInsets.fromLTRB(18, 12, 18, 0),
          sliver: SliverToBoxAdapter(
            child: _MRRadioNotice(
              icon: Icons.wifi_off_rounded,
              title: 'Offline Mode is active',
              subtitle:
                  'Disable Offline Mode in Settings to browse live global radio.',
            ),
          ),
        ),
      ];
    }

    return stationsAsync.when(
      loading: () => const [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(18, 14, 18, 0),
          sliver: SliverToBoxAdapter(
            child: SkiftShimmer(
              child: Column(
                children: [
                  SkeletonBox(height: 60, radius: 12),
                  SizedBox(height: 8),
                  SkeletonBox(height: 60, radius: 12),
                  SizedBox(height: 8),
                  SkeletonBox(height: 60, radius: 12),
                ],
              ),
            ),
          ),
        ),
      ],
      error: (_, __) => [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          sliver: SliverToBoxAdapter(
            child: SkeletonReveal(
              child: _MRRadioNotice(
                icon: Icons.radio_rounded,
                title: 'Directory unavailable',
                subtitle: 'Could not reach radio directory right now.',
                actionLabel: 'Retry',
                onAction: onRetryDirectory,
              ),
            ),
          ),
        ),
      ],
      data: (_) => _stationGroup(
        context,
        title:
            searchQuery.isNotEmpty ? 'Search Results' : '$countryName Stations',
        stations: loadedStations,
        emptyIcon: Icons.search_off_rounded,
        emptyTitle: 'No stations found',
        emptySubtitle: 'Try another genre, country, or search keyword.',
      )
          .map((sliver) => SliverSkeletonReveal(sliver: sliver))
          .toList(growable: false),
    );
  }

  List<Widget> _stationGroup(
    BuildContext context, {
    required String title,
    required List<RadioStation> stations,
    required IconData emptyIcon,
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    return [
      SliverToBoxAdapter(
        child: MinxSectionHeader(
          title: title,
          subtitle: '${stations.length} stations',
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        ),
      ),
      if (stations.isEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverToBoxAdapter(
            child: _MRRadioNotice(
              icon: emptyIcon,
              title: emptyTitle,
              subtitle: emptySubtitle,
            ),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverList.builder(
            itemCount: stations.length,
            itemBuilder: (context, index) {
              final station = stations[index];
              final active = activeStationKey == station.stableKey;
              return RadioStationRow(
                key: ValueKey(station.stableKey),
                station: station,
                isActive: active,
                isPlaying: active && isRadioPlaying,
                isBuffering: active && isBuffering,
                isSaved: vault.isSaved(station),
                onTap:
                    offlineMode ? null : () => onTuneStation(station, stations),
                onToggleSave: () => onToggleSave(station),
                onDelete: selectedTabIndex == 3 && onDeleteCustom != null
                    ? () => onDeleteCustom!(station)
                    : null,
              );
            },
          ),
        ),
    ];
  }
}

class _MRRadioNotice extends StatelessWidget {
  const _MRRadioNotice({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: MinxPalette.groupedSurface(context),
        borderRadius: BorderRadius.circular(MinxPalette.radiusCard),
        border: Border.all(color: MinxPalette.glassBorder(context), width: 0.7),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MinxIconTile(icon: icon, monochrome: true, size: 42, iconSize: 21),
          const SizedBox(height: 11),
          Text(
            title,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: MinxPalette.label(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: MinxPalette.secondaryLabel(context),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: onAction,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                decoration: BoxDecoration(
                  color: MinxPalette.monoPillBg(context),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  actionLabel!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: MinxPalette.monoPillFg(context),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
