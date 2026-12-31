import '../../shared/widgets/classic_backdrop.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/media_track.dart';
import '../../core/models/radio_station.dart';
import '../../core/network/direct_radio_client.dart';
import '../../core/providers/skift_providers.dart';
import '../../core/theme/skift_scroll_behavior.dart';
import '../../shared/widgets/classic_heading.dart';
import '../../core/theme/skift_theme.dart';
import '../../shared/widgets/country_flag_icon.dart';
import '../../shared/widgets/skift_offline_view.dart';
import '../../shared/widgets/skift_skeleton.dart';
import '../../shared/widgets/tyfs_icons.dart';
import '../deck/widgets/sound_lab_minimal_widgets.dart';
import 'widgets/apple_x_radio_view.dart';
import 'widgets/minx_radio_view.dart';
import 'widgets/radio_hexmap_card.dart';
import 'widgets/radio_player.dart';
import 'widgets/radio_station_row.dart';

enum _RadioView {
  discover('Discover'),
  map('Map'),
  saved('Saved'),
  recent('Recent'),
  countries('Countries'),
  custom('Custom');

  const _RadioView(this.label);
  final String label;
}

/// Bespoke precision-stroked SVG icons for the 6 Radio section tabs
/// (Discover, Map, Saved, Recent, Countries, Custom).
class _RadioTabSvgIcon extends StatelessWidget {
  const _RadioTabSvgIcon({
    required this.view,
    required this.color,
    this.size = 14,
    super.key,
  });

  final _RadioView view;
  final Color color;
  final double size;

  static const String _discoverSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="9" fill="#FFFFFF" fill-opacity="0.14"/>
  <polygon points="15.8,8.2 13.7,13.7 8.2,15.8 10.3,10.3" fill="#FFFFFF" fill-opacity="0.28"/>
  <circle cx="12" cy="12" r="1.2" fill="#FFFFFF" stroke="none"/>
</svg>
''';

  static const String _mapSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <path d="M3.5 6.4L9 4.2L15 6.6L20.5 4.4V17.6L15 19.8L9 17.4L3.5 19.6V6.4Z" fill="#FFFFFF" fill-opacity="0.14"/>
  <path d="M9 4.2V17.4M15 6.6V19.8"/>
  <circle cx="12" cy="11.5" r="1.5" fill="#FFFFFF" stroke="none"/>
</svg>
''';

  static const String _savedSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M6.5 4.2H17.5C18.3 4.2 19 4.9 19 5.7V20L12 16.2L5 20V5.7C5 4.9 5.7 4.2 6.5 4.2Z" fill="#FFFFFF" fill-opacity="0.18"/>
  <path d="M12 12.6C12 12.6 9.3 10.9 9.3 9.1C9.3 8.1 10.1 7.4 11 7.4C11.5 7.4 11.8 7.7 12 8.1C12.2 7.7 12.5 7.4 13 7.4C13.9 7.4 14.7 8.1 14.7 9.1C14.7 10.9 12 12.6 12 12.6Z" fill="#FFFFFF" stroke="none"/>
</svg>
''';

  static const String _recentSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <path d="M4.2 12A7.8 7.8 0 1 0 6.5 6.5L4 8.8"/>
  <path d="M4 4.8V8.8H8"/>
  <path d="M12 8.2V12.2L14.8 13.8"/>
</svg>
''';

  static const String _countriesSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="9" fill="#FFFFFF" fill-opacity="0.14"/>
  <ellipse cx="12" cy="12" rx="4.2" ry="9"/>
  <path d="M3.5 9.2H20.5M3.5 14.8H20.5"/>
</svg>
''';

  static const String _customSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="2.2" fill="#FFFFFF"/>
  <path d="M7.9 16.1A5.8 5.8 0 0 1 7.9 7.9M16.1 7.9A5.8 5.8 0 0 1 16.1 16.1"/>
  <path d="M5 19A9.9 9.9 0 0 1 5 5M19 5A9.9 9.9 0 0 1 19 19"/>
</svg>
''';

  @override
  Widget build(BuildContext context) {
    final svg = switch (view) {
      _RadioView.discover => _discoverSvg,
      _RadioView.map => _mapSvg,
      _RadioView.saved => _savedSvg,
      _RadioView.recent => _recentSvg,
      _RadioView.countries => _countriesSvg,
      _RadioView.custom => _customSvg,
    };
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// Full Live Radio Tuner ported from `.skift_web-reference-only/radio.php`:
/// - Direct Radio Browser streaming (pure 1.0x locked broadcast, zero FX)
/// - Discover, Interactive Hexbin Map, Saved, Recent, Countries & Custom views
/// - Station search, Country selector, 13 categories, Surprise Me & Sleep Timer
/// - Add Custom Stream URL modal with `.pls` / `.m3u` unwrapping
class TunerScreen extends ConsumerStatefulWidget {
  const TunerScreen({super.key});

  @override
  ConsumerState<TunerScreen> createState() => _TunerScreenState();
}

class _TunerScreenState extends ConsumerState<TunerScreen> {
  _RadioView _view = _RadioView.discover;
  final ScrollController _scrollController = ScrollController();
  late final TextEditingController _searchCtrl;
  Timer? _searchDebounce;
  final _countryCtrl = TextEditingController();
  String _countryFilter = '';
  bool _isRetryingDirectory = false;
  int _tuneSeq = 0;
  RadioStation? _resolving;

  Future<void> _retryDirectory() async {
    if (_isRetryingDirectory || !mounted) return;
    if (ref.read(appSettingsProvider).offlineMode) return;
    setState(() => _isRetryingDirectory = true);
    try {
      ref.invalidate(radioCountriesProvider);
      ref.invalidate(radioStationsProvider);
      await ref.read(radioStationsProvider.future);
    } catch (_) {
      // Offline/network errors are surfaced cleanly by SkiftOfflineView.
    } finally {
      if (mounted) {
        setState(() => _isRetryingDirectory = false);
      }
    }
  }

  static const _sleepPresets = <(String, int)>[
    ('Off', 0),
    ('15m', 15),
    ('30m', 30),
    ('45m', 45),
    ('60m', 60),
  ];

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(
      text: ref.read(radioSearchQueryProvider),
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController.dispose();
    _searchCtrl.dispose();
    _countryCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    if (ref.read(appSettingsProvider).offlineMode) {
      setState(() {});
      return;
    }
    _searchDebounce =
        Timer(const Duration(milliseconds: 300), () => _submitSearch(value));
    setState(() {});
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    ref.read(radioSearchQueryProvider.notifier).state = '';
    setState(() {});
  }

  String _countryLabelFor(String code, List<RadioCountryEntry> countries) {
    if (code.isEmpty) return 'Worldwide';
    for (final c in countries) {
      if (c.code.toUpperCase() == code.toUpperCase()) return c.name;
    }
    for (final c in RadioCountryEntry.curated) {
      if (c.code.toUpperCase() == code.toUpperCase()) return c.name;
    }
    return code.toUpperCase();
  }

  Future<void> _tuneStation(
    RadioStation station, {
    List<RadioStation>? listContext,
  }) async {
    if (ref.read(appSettingsProvider).offlineMode) {
      return;
    }
    HapticFeedback.lightImpact();
    final playback = ref.read(audioControllerProvider);
    final targetId = 'radio_${station.stableKey}';

    // Tapping the currently playing station toggles play/pause (matching radio-player.js)
    if (playback.currentTrack?.id == targetId) {
      ++_tuneSeq;
      if (_resolving != null) setState(() => _resolving = null);
      await ref.read(audioControllerProvider.notifier).togglePlayPause();
      return;
    }

    final tuneSeq = ++_tuneSeq;
    setState(() => _resolving = station);
    final client = ref.read(directRadioClientProvider);
    ref.read(radioVaultProvider.notifier).setActiveStation(station);
    unawaited(client.registerClick(station.uuid));

    final resolvedUrl = await client.resolvePlayableUrl(station.streamUrl);
    if (!mounted || tuneSeq != _tuneSeq) return;
    setState(() => _resolving = null);
    if (ref.read(appSettingsProvider).offlineMode) return;

    final resolvedStation = resolvedUrl != station.streamUrl
        ? RadioStation(
            uuid: station.uuid,
            name: station.name,
            streamUrl: resolvedUrl,
            proxyUrl: station.proxyUrl,
            favicon: station.favicon,
            homepage: station.homepage,
            country: station.country,
            countryCode: station.countryCode,
            state: station.state,
            city: station.city,
            lat: station.lat,
            lng: station.lng,
            language: station.language,
            codec: station.codec,
            bitrate: station.bitrate,
            tags: station.tags,
            votes: station.votes,
            clicks: station.clicks,
            isCustom: station.isCustom,
          )
        : station;

    final track = resolvedStation.toMediaTrack();
    final queue = listContext != null && listContext.isNotEmpty
        ? listContext
            .map(
              (s) =>
                  s.stableKey == station.stableKey ? track : s.toMediaTrack(),
            )
            .toList()
        : <MediaTrack>[track];

    await ref.read(audioControllerProvider.notifier).playTrack(
          track,
          queue: queue,
        );
  }

  void _toggleSaveStation(RadioStation station) {
    HapticFeedback.selectionClick();
    final vault = ref.read(radioVaultProvider);
    final willSave = !vault.isSaved(station);
    unawaited(ref.read(radioVaultProvider.notifier).toggleSaved(station));

    // Mirror into favoriteTrackIdsProvider so Saved Radio appears in Library -> Radio too
    final track = station.toMediaTrack();
    final favs = {...ref.read(favoriteTrackIdsProvider)};
    if (willSave) {
      favs.add(track.id);
    } else {
      favs.remove(track.id);
    }
    ref.read(favoriteTrackIdsProvider.notifier).state = favs;
    ref.read(listeningTasteProvider.notifier).toggleLikedTrack(track, willSave);
  }

  void _tuneRandom(List<RadioStation> pool, {RadioStation? except}) {
    if (pool.isEmpty) return;
    final candidates = pool
        .where((station) => station.stableKey != except?.stableKey)
        .toList();
    if (candidates.isEmpty) return;
    final picked = candidates[math.Random().nextInt(candidates.length)];
    unawaited(_tuneStation(picked, listContext: pool));
  }

  Future<void> _openAddCustomModal() async {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final countryCtrl = TextEditingController();
    final tokens = context.tokens;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);

    Widget buildCompactField({
      required Key fieldKey,
      required TextEditingController controller,
      required String hintText,
      TextInputType? keyboardType,
    }) {
      return Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: SoundLabMinimalPalette.capsuleFill(context),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: hairline, width: 0.8),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextField(
            key: fieldKey,
            controller: controller,
            keyboardType: keyboardType,
            maxLines: 1,
            textAlignVertical: TextAlignVertical.center,
            strutStyle: const StrutStyle(
              fontSize: 12.5,
              height: 1.2,
              forceStrutHeight: true,
            ),
            style: context.text.bodyMedium?.copyWith(
              color: fg,
              fontSize: 12.5,
              height: 1.2,
            ),
            decoration: InputDecoration(
              isDense: true,
              isCollapsed: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              hintText: hintText,
              hintStyle: context.text.bodySmall?.copyWith(
                color: muted,
                fontSize: 12.2,
                height: 1.2,
              ),
            ),
          ),
        ),
      );
    }

    final created = await showDialog<RadioStation>(
      context: context,
      builder: (ctx) {
        String? errorText;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              key: const Key('radio_custom_modal'),
              backgroundColor: isDark
                  ? const Color(0xFF0C0D10)
                  : SoundLabMinimalPalette.lightCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: hairline, width: 0.85),
              ),
              title: Text(
                'Add Custom Radio Stream',
                style: ctx.text.titleMedium?.copyWith(
                  color: fg,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Station Name',
                      style: ctx.text.bodySmall?.copyWith(
                        color: muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    buildCompactField(
                      fieldKey: const Key('radio_custom_name_input'),
                      controller: nameCtrl,
                      hintText: 'e.g. Smooth Jazz 24/7',
                    ),
                    const SizedBox(height: 11),
                    Text(
                      'Stream URL (MP3, AAC, OGG, PLS, M3U)',
                      style: ctx.text.bodySmall?.copyWith(
                        color: muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    buildCompactField(
                      fieldKey: const Key('radio_custom_url_input'),
                      controller: urlCtrl,
                      keyboardType: TextInputType.url,
                      hintText: 'https://stream.example.com/live.mp3',
                    ),
                    const SizedBox(height: 11),
                    Text(
                      'Country or Region (Optional)',
                      style: ctx.text.bodySmall?.copyWith(
                        color: muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    buildCompactField(
                      fieldKey: const Key('radio_custom_country_input'),
                      controller: countryCtrl,
                      hintText: 'e.g. Philippines',
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 9),
                      Text(
                        errorText!,
                        style: SkiftTheme.mono(
                          color: tokens.danger,
                          size: 10,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(
                    'Cancel',
                    style: TextStyle(color: muted, fontSize: 12.5),
                  ),
                ),
                FilledButton(
                  key: const Key('radio_custom_save_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        isDark ? const Color(0xFFF5F6F8) : tokens.ink,
                    foregroundColor:
                        isDark ? const Color(0xFF0A0B0E) : tokens.canvas,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  onPressed: () async {
                    final url = urlCtrl.text.trim();
                    final valid =
                        url.startsWith('http://') || url.startsWith('https://');
                    if (!valid) {
                      setModalState(
                        () => errorText =
                            'Enter a valid http:// or https:// stream URL.',
                      );
                      return;
                    }
                    final st = await ref
                        .read(radioVaultProvider.notifier)
                        .addCustomStream(
                          name: nameCtrl.text,
                          streamUrl: url,
                          country: countryCtrl.text,
                        );
                    if (ctx.mounted) Navigator.of(ctx).pop(st);
                  },
                  child: const Text(
                    'Save & Tune In',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    urlCtrl.dispose();
    countryCtrl.dispose();

    if (created != null && mounted) {
      _selectView(_RadioView.custom);
      unawaited(
        _tuneStation(
          created,
          listContext: ref.read(radioVaultProvider).custom,
        ),
      );
    }
  }

  Future<void> _openCountryPicker(List<RadioCountryEntry> countries) async {
    final tokens = context.tokens;
    final filterCtrl = TextEditingController();
    final selected = ref.read(radioCountryProvider);

    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? SkiftPalette.graphite
          : tokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final q = filterCtrl.text.trim().toLowerCase();
            final filtered = _countryChoices(countries, q);
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.68,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 14, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Choose Country',
                              style: ctx.text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => Navigator.of(ctx).pop(),
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: TyfsIcon(
                                TyfsIconGlyph.close,
                                size: 17,
                                color: tokens.inkMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: TextField(
                        controller: filterCtrl,
                        onChanged: (_) => setSheetState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'Filter country…',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) =>
                            Divider(height: 1, color: tokens.border),
                        itemBuilder: (ctx, idx) {
                          final entry = filtered[idx];
                          final isSel = entry.code == selected;
                          return InkWell(
                            onTap: () => Navigator.of(ctx).pop(entry.code),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Row(
                                children: [
                                  CountryFlagIcon(
                                    countryCode: entry.code,
                                    width: 28,
                                    height: 20,
                                    borderRadius: 4.5,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      entry.name,
                                      style: ctx.text.titleSmall?.copyWith(
                                        fontWeight: isSel
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color:
                                            isSel ? tokens.accent : tokens.ink,
                                      ),
                                    ),
                                  ),
                                  if (entry.stationCount > 0)
                                    Text(
                                      '${entry.stationCount}',
                                      style: SkiftTheme.mono(
                                        color: tokens.inkMuted,
                                        size: 10,
                                      ),
                                    ),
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
            );
          },
        );
      },
    );

    filterCtrl.dispose();
    if (picked != null && mounted) _selectCountry(picked);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    ref.listen<bool>(
      appSettingsProvider.select((s) => s.offlineMode),
      (prev, next) {
        if (prev == true && next == false) {
          unawaited(_retryDirectory());
        }
      },
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final offlineMode = ref.watch(
      appSettingsProvider.select((s) => s.offlineMode),
    );
    final selectedCountry = ref.watch(radioCountryProvider);
    final selectedCategory = ref.watch(radioCategoryProvider);
    final searchQuery = ref.watch(radioSearchQueryProvider);
    final AsyncValue<List<RadioStation>> stationsAsync = offlineMode
        ? const AsyncValue.error(
            SkiftOfflineException(
              'Offline Mode is on. Online radio directory and search are disabled.',
            ),
            StackTrace.empty,
          )
        : ref.watch(radioStationsProvider);
    final AsyncValue<List<RadioCountryEntry>> countriesAsync = offlineMode
        ? const AsyncValue.data(RadioCountryEntry.curated)
        : ref.watch(radioCountriesProvider);
    final vault = ref.watch(radioVaultProvider);
    final playbackSnap = ref.watch(
      audioControllerProvider.select(
        (s) => (
          trackId: s.currentTrack?.id,
          isLive: s.currentTrack?.isLive == true,
          isPlaying: s.isPlaying,
          isBuffering: s.isBuffering,
        ),
      ),
    );
    final timerActive = ref.watch(sleepTimerProvider.select((s) => s.isActive));

    final countries = countriesAsync.valueOrNull ?? RadioCountryEntry.curated;
    final loadedStations = stationsAsync.valueOrNull ?? const <RadioStation>[];
    final countryName = _countryLabelFor(selectedCountry, countries);

    final activeIsRadio = playbackSnap.isLive;
    final playingKey = _resolving?.stableKey ??
        (activeIsRadio
            ? playbackSnap.trackId?.replaceFirst('radio_', '')
            : null);
    final activeStation =
        playingKey == null || vault.activeStation?.stableKey == playingKey
            ? vault.activeStation
            : loadedStations
                .followedBy(vault.recent)
                .followedBy(vault.saved)
                .followedBy(vault.custom)
                .where((station) => station.stableKey == playingKey)
                .firstOrNull;

    final playing =
        _resolving == null && activeIsRadio && playbackSnap.isPlaying;
    final buffering =
        _resolving != null || (activeIsRadio && playbackSnap.isBuffering);
    final randomPool = loadedStations.isNotEmpty
        ? loadedStations
        : (vault.saved.isNotEmpty ? vault.saved : vault.custom);

    final uiStyle = ref.watch(
      appSettingsProvider.select((s) => s.uiStyle),
    );
    if (uiStyle.isAppleX) {
      final appleXTabIndex = switch (_view) {
        _RadioView.discover || _RadioView.map || _RadioView.countries => 0,
        _RadioView.saved => 1,
        _RadioView.recent => 2,
        _RadioView.custom => 3,
      };
      return AppleXRadioView(
        offlineMode: offlineMode,
        stationsAsync: stationsAsync,
        countries: countries,
        selectedCountry: selectedCountry,
        countryName: countryName,
        selectedCategory: selectedCategory,
        searchController: _searchCtrl,
        searchQuery: appleXTabIndex == 0 ? searchQuery : _searchCtrl.text,
        vault: vault,
        activeStation: activeStation,
        activeStationKey: playingKey,
        isRadioPlaying: playing,
        isBuffering: buffering,
        sleepTimerActive: timerActive,
        sleepTimerLabel: 'Sleep timer active',
        selectedTabIndex: appleXTabIndex,
        onSelectTabIndex: (idx) => _selectView(
          switch (idx) {
            1 => _RadioView.saved,
            2 => _RadioView.recent,
            3 => _RadioView.custom,
            _ => _RadioView.discover,
          },
        ),
        // Local collections filter immediately without submitting a directory
        // search, which would switch the listener back to Discover.
        onSearchChanged:
            appleXTabIndex == 0 ? _onSearchChanged : (_) => setState(() {}),
        onClearSearch: _clearSearch,
        onSelectCategory: _selectCategory,
        onOpenCountryPicker: () => _openCountryPicker(countries),
        onTuneStation: (station, ctx) => _tuneStation(
          station,
          listContext: ctx,
        ),
        onTogglePlayPause: () {
          if (activeIsRadio) {
            ref.read(audioControllerProvider.notifier).togglePlayPause();
          } else if (activeStation != null) {
            _tuneStation(activeStation, listContext: loadedStations);
          }
        },
        onToggleSave: _toggleSaveStation,
        onRandomStation: () => _tuneRandom(
          randomPool,
          except: activeStation ?? randomPool.firstOrNull,
        ),
        onAddCustom: _openAddCustomModal,
        onDeleteCustom: _removeCustom,
        onOpenSleepTimer: _openTimer,
        onRetryDirectory: () => unawaited(_retryDirectory()),
      );
    }
    if (uiStyle.isMinxM3e) {
      final mrTabIndex = switch (_view) {
        _RadioView.discover || _RadioView.map || _RadioView.countries => 0,
        _RadioView.saved => 1,
        _RadioView.recent => 2,
        _RadioView.custom => 3,
      };
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: MinxRadioView(
            offlineMode: offlineMode,
            stationsAsync: stationsAsync,
            countries: countries,
            selectedCountry: selectedCountry,
            countryName: countryName,
            selectedCategory: selectedCategory,
            searchController: _searchCtrl,
            searchQuery: searchQuery,
            vault: vault,
            activeStation: activeStation,
            activeStationKey: playingKey,
            isRadioPlaying: playing,
            isBuffering: buffering,
            sleepTimerActive: timerActive,
            sleepTimerLabel: 'Sleep timer active',
            selectedTabIndex: mrTabIndex,
            onSelectTabIndex: (idx) => _selectView(
              switch (idx) {
                1 => _RadioView.saved,
                2 => _RadioView.recent,
                3 => _RadioView.custom,
                _ => _RadioView.discover,
              },
            ),
            onSearchChanged: _onSearchChanged,
            onClearSearch: _clearSearch,
            onSelectCategory: _selectCategory,
            onOpenCountryPicker: () => _openCountryPicker(countries),
            onTuneStation: (station, ctx) => _tuneStation(
              station,
              listContext: ctx,
            ),
            onTogglePlayPause: () {
              if (activeIsRadio) {
                ref.read(audioControllerProvider.notifier).togglePlayPause();
              } else if (activeStation != null) {
                _tuneStation(activeStation, listContext: loadedStations);
              }
            },
            onToggleSave: _toggleSaveStation,
            onRandomStation: () => _tuneRandom(
              randomPool,
              except: activeStation ?? randomPool.firstOrNull,
            ),
            onAddCustom: _openAddCustomModal,
            onDeleteCustom: _removeCustom,
            hasLiveTrack: activeIsRadio,
            onOpenSleepTimer: _openTimer,
            onRetryDirectory: () => unawaited(_retryDirectory()),
          ),
        ),
      );
    }

    final fg = tokens.ink;
    final muted = tokens.inkMuted;
    final fill = tokens.surfaceHigh;
    final accent = radioAccent(context);
    final reduceMotion =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion)) ||
            MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180);
    final discover = _view == _RadioView.discover;
    final map = _view == _RadioView.map;
    final searching = searchQuery.isNotEmpty;
    final available = switch (_view) {
      _RadioView.saved => vault.saved,
      _RadioView.recent => vault.recent,
      _RadioView.custom => vault.custom,
      _RadioView.countries => const <RadioStation>[],
      _ => loadedStations,
    };

    final featured = activeStation ?? loadedStations.firstOrNull;
    final loading = stationsAsync.isLoading &&
        (_isRetryingDirectory ||
            !stationsAsync.hasValue ||
            stationsAsync.isReloading);
    final showPlayer = discover &&
        !offlineMode &&
        !searching &&
        featured != null &&
        (!loading || activeStation != null);
    final heading = switch (_view) {
      _RadioView.saved => 'Saved stations',
      _RadioView.recent => 'Recently played',
      _RadioView.custom => 'Custom streams',
      _ => searching ? 'Search results' : _categoryNameFor(selectedCategory),
    };
    final countryResults = _view == _RadioView.countries
        ? _countryChoices(countries, _countryFilter)
        : const <RadioCountryEntry>[];
    final mapStations =
        loadedStations.isNotEmpty ? loadedStations : vault.saved;

    Widget stationMap() => RepaintBoundary(
          child: RadioHexMapCard(
            stations: mapStations,
            countryCode: selectedCountry,
            activeStationKey: playingKey,
            isPlaying: playing,
            fullHeight: map,
            onTuneStation: (st) => _tuneStation(st, listContext: mapStations),
            onToggleSave: _toggleSaveStation,
            isStationSaved: vault.isSaved,
            onToggleFullMap: () =>
                _selectView(map ? _RadioView.discover : _RadioView.map),
          ),
        );

    Widget searchBar({bool country = false}) {
      final enabled = country || !offlineMode;
      return TextField(
        key: Key(country ? 'radio_country_search' : 'radio_search_input'),
        controller: country ? _countryCtrl : _searchCtrl,
        enabled: enabled,
        textInputAction: TextInputAction.search,
        onChanged: country
            ? (v) => setState(() => _countryFilter = v.trim())
            : _onSearchChanged,
        onSubmitted: country ? null : _submitSearch,
        style: TextStyle(color: fg, fontSize: 14),
        cursorColor: accent,
        decoration: InputDecoration(
          filled: true,
          fillColor: fill,
          isDense: true,
          hintText: country
              ? 'Find a country'
              : offlineMode
                  ? 'Search unavailable offline'
                  : 'Search stations',
          hintStyle: TextStyle(color: muted, fontSize: 14),
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          prefixIcon: Icon(Icons.search_rounded, size: 22, color: muted),
          suffixIcon: (country ? _countryCtrl : _searchCtrl).text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: Icon(Icons.close_rounded, size: 19, color: muted),
                  onPressed: country
                      ? () => setState(() {
                            _countryCtrl.clear();
                            _countryFilter = '';
                          })
                      : _clearSearch,
                ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: accent),
          ),
        ),
      );
    }

    final hasDirectory = discover || map;
    final showStations = !map &&
        _view != _RadioView.countries &&
        !(discover && (loading || stationsAsync.hasError)) &&
        available.isNotEmpty;
    Widget stationList(int start, int count) => SliverList.builder(
          itemCount: count,
          itemBuilder: (context, index) {
            final station = available[start + index];
            final active = playingKey == station.stableKey;
            return RadioStationRow(
              key: ValueKey(station.stableKey),
              station: station,
              reduceMotion: reduceMotion,
              isActive: active,
              isPlaying: active && playing,
              isBuffering: active && buffering,
              isSaved: vault.isSaved(station),
              onTap: offlineMode
                  ? null
                  : () => _tuneStation(station, listContext: available),
              onToggleSave: () => _toggleSaveStation(station),
              onDelete: _view == _RadioView.custom
                  ? () => _removeCustom(station)
                  : null,
            );
          },
        );

    final compact = MediaQuery.sizeOf(context).width < 365 ||
        MediaQuery.textScalerOf(context).scale(14) > 16;
    Widget header() => Row(
          children: [
            const Expanded(
              child:
                  ClassicHeading('Radio', titleKey: Key('radio_screen_title')),
            ),
            if (hasDirectory)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth:
                      (MediaQuery.sizeOf(context).width * .39).clamp(90, 190),
                ),
                child: TextButton(
                  key: const Key('radio_country_button'),
                  onPressed: () => _openCountryPicker(countries),
                  style: TextButton.styleFrom(
                    foregroundColor: fg,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CountryFlagIcon(
                        countryCode: selectedCountry,
                        width: 20,
                        height: 14,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          compact
                              ? (selectedCountry.isEmpty
                                  ? 'All'
                                  : selectedCountry)
                              : countryName.replaceFirst(RegExp(r'^The '), ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Icon(Icons.expand_more_rounded, size: 17),
                    ],
                  ),
                ),
              ),
            IconButton(
              tooltip: timerActive ? 'Sleep timer active' : 'Sleep timer',
              onPressed: _openTimer,
              color: timerActive ? accent : fg,
              icon: Badge(
                isLabelVisible: timerActive,
                backgroundColor: accent,
                child: const Icon(Icons.bedtime_outlined, size: 21),
              ),
            ),
            IconButton.filled(
              key: const Key('radio_add_custom_button'),
              tooltip: 'Add custom stream',
              style: IconButton.styleFrom(
                backgroundColor: fill,
                foregroundColor: fg,
              ),
              onPressed: _openAddCustomModal,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        );

    Widget tabs() => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: SkiftScrollPhysics.horizontal,
          child: Row(
            children: [
              for (final tab in _RadioView.values)
                Builder(
                  builder: (ctx) {
                    final selected = tab == _view;
                    final color = selected ? tokens.onClassicControl : fg;
                    final tint = const [
                      Color(0xffb69bff),
                      Color(0xff56cfb6),
                      Color(0xffff7693),
                      Color(0xffffb669),
                      Color(0xff7aaaff),
                      Color(0xfff790cc),
                    ][tab.index];
                    return Semantics(
                      selected: selected,
                      button: true,
                      child: InkWell(
                        key: Key('radio_view_${tab.name}'),
                        borderRadius: BorderRadius.circular(24),
                        onTap: () {
                          Scrollable.of(ctx).position.ensureVisible(
                                ctx.findRenderObject()!,
                                alignment: 0.5,
                                duration: duration,
                              );
                          _selectView(tab);
                        },
                        child: AnimatedContainer(
                          duration: duration,
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 13,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? tokens.classicControl
                                : tokens.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: selected
                                  ? Colors.transparent
                                  : tokens.border.withAlpha(130),
                            ),
                          ),
                          child: Row(
                            children: [
                              TweenAnimationBuilder<double>(
                                key: ValueKey(selected),
                                duration: reduceMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 450),
                                tween: Tween(
                                  begin: selected && !reduceMotion ? 0 : 1,
                                  end: 1,
                                ),
                                builder: (_, t, child) => Transform.rotate(
                                  angle:
                                      math.sin(t * math.pi * 2) * (1 - t) * .6,
                                  child: Transform.scale(
                                    scale: .7 +
                                        .3 * Curves.easeOutBack.transform(t),
                                    child: child,
                                  ),
                                ),
                                child: _RadioTabSvgIcon(
                                  key: Key('radio_view_icon_${tab.name}'),
                                  view: tab,
                                  color: isDark
                                      ? tint
                                      : Color.lerp(tint, Colors.black, .43)!,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                tab.label,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: color,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        );

    Widget categories() => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: SkiftScrollPhysics.horizontal,
          child: Row(
            children: [
              for (final (id, label) in DirectRadioClient.categories)
                Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: Semantics(
                    selected: id == selectedCategory,
                    child: TextButton(
                      key: Key('radio_cat_$id'),
                      onPressed: () => _selectCategory(id),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        backgroundColor: selectedCategory == id
                            ? (isDark
                                ? const Color(0xffe2d8ff)
                                : const Color(0xff473264))
                            : Colors.transparent,
                        foregroundColor: selectedCategory == id
                            ? (isDark ? const Color(0xff33214d) : Colors.white)
                            : muted,
                        textStyle: context.text.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(id == 'top' ? 'Top' : label),
                    ),
                  ),
                ),
            ],
          ),
        );

    return ColoredBox(
      color: tokens.canvas,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: RefreshIndicator(
            color: accent,
            backgroundColor: tokens.surface,
            onRefresh: _retryDirectory,
            child: CustomScrollView(
              key: const Key('live_radio_root'),
              controller: _scrollController,
              primary: false,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: SkiftScrollPhysics.vertical,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    10,
                    16,
                    MediaQuery.paddingOf(context).bottom + 196,
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            header(),
                            const SizedBox(height: 12),
                            if (discover &&
                                !searching &&
                                loading &&
                                !showPlayer) ...[
                              const SkeletonBox(height: 180, radius: 24),
                              const SizedBox(height: 16),
                            ],
                            if (showPlayer) ...[
                              RadioPlayer(
                                station: featured,
                                isCurrent: activeIsRadio &&
                                    playingKey == featured.stableKey,
                                isPlaying:
                                    playing && playingKey == featured.stableKey,
                                isBuffering: buffering &&
                                    playingKey == featured.stableKey,
                                isSaved: vault.isSaved(featured),
                                reduceMotion: reduceMotion,
                                onPlay: () => _tuneStation(
                                  featured,
                                  listContext: randomPool,
                                ),
                                onSave: () => _toggleSaveStation(featured),
                                onShuffle: randomPool.length > 1
                                    ? () => _tuneRandom(
                                          randomPool,
                                          except: featured,
                                        )
                                    : null,
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (hasDirectory) searchBar(),
                            if (_view == _RadioView.countries)
                              searchBar(country: true),
                            const SizedBox(height: 12),
                            tabs(),
                            const SizedBox(height: 8),
                            if (map) _timerOptions(),
                            if (discover && !offlineMode && !searching)
                              categories(),
                            if (hasDirectory && loading)
                              const TrackListSkeleton(itemCount: 6)
                            else if (hasDirectory &&
                                stationsAsync.hasError &&
                                !(map && mapStations.isNotEmpty))
                              SkiftOfflineView(
                                isRetrying: _isRetryingDirectory,
                                title: offlineMode
                                    ? 'Offline Mode is on'
                                    : 'Live Radio offline',
                                message: offlineMode
                                    ? 'Turn off Offline Mode to stream radio or play music from your device.'
                                    : 'Check your connection, or try a saved station or custom stream.',
                                onRetry: offlineMode ? null : _retryDirectory,
                                onOpenLocalLibrary: () {
                                  ref.read(libraryTabProvider.notifier).state =
                                      LibraryTab.device;
                                  ref.read(activeTabProvider.notifier).state =
                                      1;
                                },
                              )
                            else if (map && mapStations.isNotEmpty)
                              stationMap()
                            else if (_view == _RadioView.countries)
                              if (countryResults.isEmpty)
                                _EmptyRadioNotice(
                                  title: 'No countries found',
                                  subtitle:
                                      'Try a different name or country code.',
                                  actionLabel: 'Clear search',
                                  onAction: () => setState(() {
                                    _countryCtrl.clear();
                                    _countryFilter = '';
                                  }),
                                )
                              else
                                const SizedBox.shrink()
                            else if (available.isEmpty)
                              _emptyState(countryName, searchQuery)
                            else
                              Padding(
                                padding: const EdgeInsets.fromLTRB(3, 10, 4, 6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        heading,
                                        style: TextStyle(
                                          fontSize: 23,
                                          fontWeight: FontWeight.w800,
                                          color: fg,
                                          letterSpacing: -.45,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${available.length} ${available.length == 1 ? "station" : "stations"}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_view == _RadioView.countries)
                        SliverList.builder(
                          itemCount: countryResults.length,
                          itemBuilder: (context, index) {
                            final country = countryResults[index];
                            return ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              selectedTileColor: tokens.classicControl,
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              leading: CountryFlagIcon(
                                countryCode: country.code,
                                width: 26,
                                height: 18,
                              ),
                              title: Text(country.name),
                              selected: selectedCountry == country.code,
                              selectedColor: accent,
                              trailing: selectedCountry == country.code
                                  ? Icon(Icons.check_rounded, color: accent)
                                  : country.stationCount > 0
                                      ? Text('${country.stationCount}')
                                      : null,
                              onTap: () => _selectCountry(country.code),
                            );
                          },
                        ),
                      if (showStations)
                        if (discover && !searching) ...[
                          stationList(0, math.min(4, available.length)),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            sliver: SliverToBoxAdapter(child: stationMap()),
                          ),
                          if (available.length > 4)
                            stationList(4, available.length - 4),
                        ] else
                          stationList(0, available.length),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ).withClassicArt(context),
    );
  }

  void _submitSearch(String value) {
    _searchDebounce?.cancel();
    if (!mounted) return;
    ref.read(radioSearchQueryProvider.notifier).state = value.trim();
    if (_view != _RadioView.discover) {
      setState(() => _view = _RadioView.discover);
    }
  }

  void _selectCategory(String id) {
    HapticFeedback.selectionClick();
    if (_searchCtrl.text.isNotEmpty) _clearSearch();
    ref.read(radioCategoryProvider.notifier).state = id;
  }

  void _selectView(_RadioView view) {
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.selectionClick();
    _searchDebounce?.cancel();
    _searchCtrl.text = ref.read(radioSearchQueryProvider);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    setState(() => _view = view);
  }

  List<RadioCountryEntry> _countryChoices(
    List<RadioCountryEntry> countries,
    String query,
  ) {
    final filter = query.trim().toLowerCase();
    return <String, RadioCountryEntry>{
      for (final entry in RadioCountryEntry.curated.take(2)) entry.code: entry,
      for (final entry in countries) entry.code: entry,
    }
        .values
        .where(
          (entry) =>
              entry.name.toLowerCase().contains(filter) ||
              entry.code.toLowerCase().contains(filter),
        )
        .toList();
  }

  void _selectCountry(String code) {
    ref.read(radioCountryProvider.notifier).state = code;
    _countryCtrl.clear();
    _countryFilter = '';
    if (_view != _RadioView.map) _selectView(_RadioView.discover);
  }

  Future<void> _removeCustom(RadioStation station) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete custom stream?'),
        content: Text(station.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (mounted && remove == true) {
      await ref
          .read(radioVaultProvider.notifier)
          .removeCustomStream(station.stableKey);
    }
  }

  Widget _timerOptions({BuildContext? sheet}) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (sheet == null)
            const Padding(
              padding: EdgeInsets.only(right: 10),
              child: Icon(Icons.bedtime_outlined, size: 17),
            ),
          for (final (label, minutes) in _sleepPresets)
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                foregroundColor: SoundLabMinimalPalette.primaryText(context),
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                final timer = ref.read(sleepTimerProvider.notifier);
                if (minutes == 0) {
                  timer.cancel();
                } else {
                  timer.start(Duration(minutes: minutes));
                }
                if (sheet != null) Navigator.pop(sheet);
              },
              child: Text(label),
            ),
        ],
      ),
    );
  }

  void _openTimer() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: context.modalSheetColor,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Sleep timer', style: ctx.text.titleLarge),
              Consumer(
                builder: (context, ref, _) {
                  final timer = ref.watch(sleepTimerProvider);
                  return Text(
                    timer.isActive
                        ? '${timer.formattedRemaining} remaining'
                        : 'Stop playback after…',
                  );
                },
              ),
              const SizedBox(height: 12),
              _timerOptions(sheet: ctx),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(String country, String query) {
    final (title, subtitle, action) = switch (_view) {
      _RadioView.saved => (
          'No saved stations yet',
          'Tap the heart beside a station to save it here and in your library.',
          'Discover stations'
        ),
      _RadioView.recent => (
          'No recent stations',
          'Stations you play will appear here.',
          'Discover stations'
        ),
      _RadioView.custom => (
          'No custom streams yet',
          'Add a direct MP3, AAC, OGG, PLS or M3U stream.',
          'Add stream URL'
        ),
      _ => (
          query.isEmpty
              ? 'No stations found in $country'
              : 'No matches for “$query”',
          'Try another station name, country or genre.',
          query.isEmpty ? 'Browse worldwide' : 'Clear search'
        ),
    };
    return _EmptyRadioNotice(
      title: title,
      subtitle: subtitle,
      actionLabel: action,
      onAction: () {
        if (_view == _RadioView.custom) {
          _openAddCustomModal();
        } else if (_view == _RadioView.discover || _view == _RadioView.map) {
          if (query.isNotEmpty) {
            _clearSearch();
          } else {
            _selectCategory('top');
            _selectCountry('');
            _selectView(_RadioView.discover);
          }
        } else {
          _selectView(_RadioView.discover);
        }
      },
    );
  }

  String _categoryNameFor(String id) {
    for (final (k, label) in DirectRadioClient.categories) {
      if (k == id) return label;
    }
    return 'Top Stations';
  }
}

class _EmptyRadioNotice extends StatelessWidget {
  const _EmptyRadioNotice({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = SoundLabMinimalPalette.primaryText(context);
    final muted = SoundLabMinimalPalette.subtleText(context);
    final hairline = SoundLabMinimalPalette.hairline(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: SoundLabMinimalPalette.capsuleFill(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: hairline, width: 0.75),
      ),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.text.titleSmall?.copyWith(
              color: fg,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: muted,
              fontSize: 12.2,
            ),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onAction,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
              decoration: BoxDecoration(
                color: isDark ? radioPeach : const Color(0xFF241524),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Text(
                actionLabel,
                style: context.text.bodySmall?.copyWith(
                  color: isDark ? const Color(0xFF0A0B0E) : Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
