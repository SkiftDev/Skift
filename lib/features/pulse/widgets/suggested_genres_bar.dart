import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/home_feed.dart';
import '../../../core/providers/skift_providers.dart';
import '../../../core/theme/skift_scroll_behavior.dart';
import '../../../core/theme/skift_theme.dart';

/// Horizontal rectangular Suggested Genres tab rail for Home (`PulseScreen`).
/// Adapts its suggested genre list and active tab styling to the active
/// [PreferredSoundSource] (`YT Music` vs `SoundCloud`).
class SuggestedGenresBar extends ConsumerWidget {
  const SuggestedGenresBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final source = ref.watch(
      appSettingsProvider.select((s) => s.preferredSoundSource),
    );
    final offlineMode = ref.watch(
      appSettingsProvider.select((s) => s.offlineMode),
    );
    final selectedGenreId = ref.watch(homeSelectedGenreProvider);
    final selectedYtmChip = ref.watch(ytmSelectedHomeChipProvider);
    final haptics = ref.watch(
      appSettingsProvider.select((s) => s.hapticsEnabled),
    );
    final reduceMotion = ref.watch(
      appSettingsProvider.select((s) => s.reduceMotion),
    );

    final isSoundCloud = source == PreferredSoundSource.soundCloud;

    // When online on YT Music, prefer the exact live FEmusic_home mood/activity
    // chips returned by YouTube Music (`Energize`, `Relax`, `Workout`, ...).
    // Narrow watches with `.select` so unrelated feed/map updates don't rebuild.
    List<YtmHomeChip> liveYtmChips = const [];
    if (!offlineMode && !isSoundCloud) {
      final liveOverlayChips = ref.watch(
        homeFeedLiveOverlayProvider.select((m) => m[source]?.ytmHomeChips),
      );
      final preloadedChips = ref.watch(
        initialOnlineCachedHomeFeedProvider
            .select((m) => m[source]?.ytmHomeChips),
      );
      final feedChips = ref.watch(
        pulseFeedProvider.select((v) => v.valueOrNull?.ytmHomeChips),
      );
      final resolved = (liveOverlayChips != null && liveOverlayChips.isNotEmpty)
          ? liveOverlayChips
          : ((feedChips != null && feedChips.isNotEmpty)
              ? feedChips
              : preloadedChips);
      if (resolved != null && resolved.isNotEmpty) {
        liveYtmChips = resolved;
      }
    }

    final useLiveYtmChips = liveYtmChips.isNotEmpty;
    final genres = HomeGenreSpec.forSource(source);

    final activeBg = isSoundCloud && !tokens.isMinimal
        ? (isDark ? const Color(0xFFFF5500) : const Color(0xFFD9531E))
        : (isDark ? tokens.pureControl : const Color(0xFF34312C));
    final activeFg = isSoundCloud && !tokens.isMinimal
        ? (isDark ? Colors.white : const Color(0xFFFDFBF8))
        : (isDark ? tokens.onPureControl : const Color(0xFFF8F6F3));
    final inactiveBg = isDark ? tokens.surfaceHigh : const Color(0xFFF8F6F3);
    final inactiveBorder = isDark
        ? tokens.border.withAlpha(190)
        : const Color(0xFFD4CFC6);
    final inactiveFg = isDark ? tokens.ink : const Color(0xFF3D3934);

    final totalCount = (useLiveYtmChips ? liveYtmChips.length : genres.length) + 1;

    return SizedBox(
      key: const Key('home_genres_tab_menu'),
      height: 34,
      child: ListView.separated(
        key: const Key('home_genres_tab_rail'),
        primary: false,
        addAutomaticKeepAlives: false,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        scrollDirection: Axis.horizontal,
        physics: SkiftScrollPhysics.horizontal,
        itemCount: totalCount,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final isAll = index == 0;
          if (useLiveYtmChips) {
            final chip = isAll ? null : liveYtmChips[index - 1];
            final label = isAll ? 'All' : chip!.label;
            final active = isAll
                ? (selectedYtmChip == null && selectedGenreId == null)
                : selectedYtmChip?.params == chip!.params;
            final chipSlug = isAll
                ? 'all'
                : label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
            return Semantics(
              button: true,
              selected: active,
              label: '$label mood',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  key: Key(isAll ? 'genre_tab_all' : 'ytm_chip_$chipSlug'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (haptics) HapticFeedback.selectionClick();
                    ref.read(homeSelectedGenreProvider.notifier).state = null;
                    ref.read(ytmSelectedHomeChipProvider.notifier).state =
                        (isAll || active) ? null : chip;
                  },
                  child: AnimatedContainer(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 170),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    decoration: BoxDecoration(
                      color: active ? activeBg : inactiveBg,
                      borderRadius: BorderRadius.circular(8.5),
                      border: Border.all(
                        color: active ? activeBg : inactiveBorder,
                        width: 1.0,
                      ),
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      style: context.text.titleSmall?.copyWith(
                        fontSize: 12.2,
                        height: 1.0,
                        letterSpacing: -0.15,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                        color: active ? activeFg : inactiveFg,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          final spec = isAll ? null : genres[index - 1];
          final id = spec?.id;
          final label = isAll ? 'All' : spec!.label;
          final active = selectedGenreId == id && selectedYtmChip == null;

          return Semantics(
            button: true,
            selected: active,
            label: '$label genre',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                key: Key('genre_tab_${id ?? 'all'}'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (haptics) HapticFeedback.selectionClick();
                  ref.read(ytmSelectedHomeChipProvider.notifier).state = null;
                  ref.read(homeSelectedGenreProvider.notifier).state =
                      active && !isAll ? null : id;
                },
                child: AnimatedContainer(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 170),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  decoration: BoxDecoration(
                    color: active ? activeBg : inactiveBg,
                    borderRadius: BorderRadius.circular(8.5),
                    border: Border.all(
                      color: active ? activeBg : inactiveBorder,
                      width: 1.0,
                    ),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    style: context.text.titleSmall?.copyWith(
                      fontSize: 12.2,
                      height: 1.0,
                      letterSpacing: -0.15,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: active ? activeFg : inactiveFg,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
