part of 'player_appearance_selector.dart';

/// The full Settings page has space to show every player at once.
/// The Now Playing sheet keeps its own compact, horizontal selector.
class PlayerAppearanceSettings extends ConsumerWidget {
  const PlayerAppearanceSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final ctrl = ref.read(appSettingsProvider.notifier);
    final active = settings.playerAppearance;
    final vinyl = active == MusicPlayerAppearance.vinylDeck;
    final luma = active == MusicPlayerAppearance.lumaAura;
    final horizon = active == MusicPlayerAppearance.horizonNoir;
    final stack = active == MusicPlayerAppearance.cardStack;
    final classic = active == MusicPlayerAppearance.classic;

    Widget options<T extends Object>(
      String title,
      String id,
      String prefix,
      Map<T, String> choices,
      T selected,
      String Function(T) name,
      ValueChanged<T> change,
    ) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: AppearanceSegments(
          key: Key(id),
          title: title,
          choices: choices,
          selected: selected,
          optionKey: (v) => Key('${prefix}_${name(v)}'),
          onChanged: change,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LayoutGallery(settings: settings, change: ctrl.setPlayerAppearance),
        const SizedBox(height: 16),
        const BoomBoxEntry(),
        const SizedBox(height: 18),
        AppearanceGroup(
          key: const Key('player_theme_toggles_section'),
          children: [
            AppearanceToggle(
              'Adaptive Player Theme',
              settings.effectivePlayerAdaptiveColor,
              ctrl.setPlayerAdaptiveColor,
              key: const Key('appearance_adaptive_player_theme_toggle'),
              hint: 'Match player colors to the cover.',
            ),
            if (classic &&
                settings.classicPlayerStyle == ClassicPlayerStyle.defaultStyle)
              AppearanceToggle(
                'NCS Visualizer',
                settings.classicShowNcsVisualizer,
                ctrl.setClassicShowNcsVisualizer,
                key: const Key('classic_show_ncs_visualizer_toggle'),
              ),
            if (classic &&
                settings.classicPlayerStyle == ClassicPlayerStyle.mixify)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6, horizontal: 16),
                child: _MixifyMediaChoice(),
              ),
            if (vinyl || luma)
              AppearanceToggle(
                'Full-Fit Vinyl Cover',
                settings.vinylDeckFullCover,
                ctrl.setVinylDeckFullCover,
                key: const Key('vinyl_deck_full_cover_toggle'),
              ),
            if (horizon)
              AppearanceToggle(
                'Flash Lyrics',
                settings.vinylDeckFlashingLyrics,
                ctrl.setVinylDeckFlashingLyrics,
                key: const Key('horizon_flashing_lyrics_toggle'),
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (vinyl) ...[
          options(
            'Deck background',
            'vinyl_deck_bg_style_selector',
            'vinyl_deck_bg_style',
            {for (final v in VinylDeckBackgroundStyle.values) v: v.label},
            settings.vinylDeckBackgroundStyle,
            (v) => v.id,
            ctrl.setVinylDeckBackgroundStyle,
          ),
          AppearanceGroup(
            children: [
              AppearanceToggle(
                'Background Motion & Particles',
                settings.vinylDeckAtmosphereFx,
                ctrl.setVinylDeckAtmosphereFx,
                key: const Key('vinyl_deck_atmosphere_fx_toggle'),
              ),
              AppearanceToggle(
                'Curved Flashing Lyrics',
                settings.vinylDeckFlashingLyrics,
                ctrl.setVinylDeckFlashingLyrics,
                key: const Key('vinyl_deck_flashing_lyrics_toggle'),
              ),
              AppearanceToggle(
                'Reduce Glow',
                settings.vinylDeckReduceGlow,
                ctrl.setVinylDeckReduceGlow,
                key: const Key('vinyl_deck_reduce_glow_toggle'),
              ),
            ],
          ),
        ],
        if (luma) ...[
          options(
            'Spin speed (RPM)',
            'vinyl_deck_speed_selector',
            'vinyl_deck_speed',
            {for (final v in VinylDeckSpeed.values) v: v.shortLabel},
            settings.vinylDeckSpeed,
            (v) => v.id,
            ctrl.setVinylDeckSpeed,
          ),
          options(
            'Aura silhouette',
            'luma_aura_shape_selector',
            'luma_aura_shape',
            {for (final v in LumaAuraShape.values) v: v.label},
            settings.lumaAuraShape,
            (v) => v.id,
            ctrl.setLumaAuraShape,
          ),
          AppearanceGroup(
            children: [
              AppearanceToggle(
                'Chroma Split Canvas',
                settings.lumaAuraPolarity == LumaAuraPolarity.daylightSplit,
                (v) => ctrl.setLumaAuraPolarity(
                  v
                      ? LumaAuraPolarity.daylightSplit
                      : LumaAuraPolarity.obsidian,
                ),
                key: const Key('luma_aura_polarity_toggle'),
              ),
              AppearanceToggle(
                'Vinyl Only Stage',
                settings.lumaVinylOnly,
                ctrl.setLumaVinylOnly,
                key: const Key('luma_vinyl_only_toggle'),
              ),
            ],
          ),
        ],
        if (horizon) ...[
          if (settings.vinylDeckFlashingLyrics)
            options(
              'Flash lyrics style',
              'horizon_flash_lyrics_style_selector',
              'horizon_flash_style',
              {for (final v in HorizonFlashLyricsStyle.values) v: v.label},
              settings.horizonFlashLyricsStyle,
              (v) => v.id,
              ctrl.setHorizonFlashLyricsStyle,
            ),
          options(
            'Cover transition',
            'horizon_cover_transition_selector',
            'horizon_cover_transition',
            {for (final v in HorizonCoverTransitionStyle.values) v: v.label},
            settings.horizonCoverTransitionStyle,
            (v) => v.id,
            ctrl.setHorizonCoverTransitionStyle,
          ),
          options(
            'Cover quality label',
            'horizon_cover_stamp_selector',
            'horizon_cover_stamp',
            const {true: 'Show', false: 'Hide'},
            settings.horizonShowCoverStamp,
            (v) => v ? 'show' : 'hide',
            ctrl.setHorizonShowCoverStamp,
          ),
        ],
        if (stack) ...[
          options(
            'Liquid glass',
            'card_stack_glass_style_selector',
            'card_stack_glass',
            {for (final v in CardStackGlassStyle.values) v: v.label},
            settings.cardStackGlassStyle,
            (v) => v.id,
            ctrl.setCardStackGlassStyle,
          ),
          options(
            'Animated cover',
            'card_stack_cover_animation_selector',
            'card_stack_anim',
            {for (final v in CardStackCoverAnimation.values) v: v.label},
            settings.cardStackCoverAnimation,
            (v) => v.id,
            ctrl.setCardStackCoverAnimation,
          ),
          AppearanceGroup(
            children: [
              AppearanceToggle(
                'Color Palette Picker',
                settings.cardStackShowPalettePicker,
                ctrl.setCardStackShowPalettePicker,
                key: const Key('card_stack_palette_picker_toggle'),
              ),
              AppearanceToggle(
                'Bit-Perfect & Signal Path',
                settings.cardStackShowSignalCapsule,
                ctrl.setCardStackShowSignalCapsule,
                key: const Key('card_stack_signal_capsule_toggle'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _LayoutGallery extends StatelessWidget {
  const _LayoutGallery({required this.settings, required this.change});
  final AppSettingsState settings;
  final ValueChanged<MusicPlayerAppearance> change;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens;
    return LayoutBuilder(
      builder: (context, bounds) {
        final scaled = MediaQuery.textScalerOf(context).scale(13);
        final columns = (bounds.maxWidth / (scaled * 5.9)).floor().clamp(2, 4);
        final width = bounds.maxWidth / columns;
        return Wrap(
          alignment: WrapAlignment.center,
          runSpacing: 12,
          children: [
            for (final option in MusicPlayerAppearance.values)
              SizedBox(
                width: width,
                child: Semantics(
                  selected: settings.playerAppearance == option,
                  button: true,
                  child: InkWell(
                    key: Key('player_appearance_option_${option.id}'),
                    onTap: () => change(option),
                    splashFactory: NoSplash.splashFactory,
                    highlightColor: Colors.transparent,
                    child: Column(
                      children: [
                        Container(
                          key: settings.playerAppearance == option
                              ? Key(
                                  'player_appearance_selected_border_${option.id}',
                                )
                              : null,
                          width: math.min(102, width - 4),
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: settings.playerAppearance == option
                                  ? colors.accent
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: AspectRatio(
                            aspectRatio: .72,
                            child: RepaintBoundary(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width: 72,
                                    height: 100,
                                    child: _MiniPlayerAppearancePreview(
                                      appearance: option,
                                      isDark: Theme.of(context).brightness ==
                                          Brightness.dark,
                                      vinylFullCover:
                                          settings.vinylDeckFullCover,
                                      vinylReduceGlow:
                                          settings.vinylDeckReduceGlow,
                                      vinylBgStyle:
                                          settings.vinylDeckBackgroundStyle,
                                      vinylDiscDesign:
                                          settings.vinylDeckDiscDesign,
                                      lumaDaylightSplit:
                                          settings.lumaAuraPolarity ==
                                              LumaAuraPolarity.daylightSplit,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          option.label,
                          textAlign: TextAlign.center,
                          style: context.text.labelMedium?.copyWith(
                            color: settings.playerAppearance == option
                                ? colors.accent
                                : colors.ink,
                            fontWeight: settings.playerAppearance == option
                                ? FontWeight.w700
                                : FontWeight.w500,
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
    );
  }
}

class _MixifyMediaChoice extends ConsumerWidget {
  const _MixifyMediaChoice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ringColor = isDark
        ? (tokens.isMinimal ? tokens.ink : tokens.accent)
        : const Color(0xFF34312C);
    final videoModeEnabled =
        ref.watch(appSettingsProvider.select((s) => s.videoModeEnabled));
    final videoState = ref.watch(videoModeProvider);
    final videoCtrl = ref.read(videoModeProvider.notifier);
    final currentTrack = ref.watch(
      audioControllerProvider.select((s) => s.currentTrack),
    );
    final offlineMode = ref.watch(
      appSettingsProvider.select((s) => s.offlineMode),
    );
    final checkedForTrack = currentTrack != null &&
        videoState.availabilityTrackId == currentTrack.id;
    final canPlayVideo = SkiftVideoController.videoUnavailableReason(
          track: currentTrack,
          videoModeEnabled: videoModeEnabled,
          offlineMode: offlineMode,
          trackHasVideo: checkedForTrack
              ? (!videoState.isCheckingAvailability && videoState.trackHasVideo)
              : null,
        ) ==
        null;
    final isVideoActive = videoModeEnabled && videoState.isVideoMode;
    final subtitle = !videoModeEnabled
        ? 'Video Mode disabled in Settings'
        : isVideoActive
            ? 'Playing music video'
            : canPlayVideo
                ? 'Playing audio · Switch to Video'
                : 'No video available for this track';
    return Padding(
      key: const Key('mixify_video_mode_toggle'),
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        children: [
          Icon(
            Icons.ondemand_video_rounded,
            size: 19,
            color: isVideoActive ? ringColor : tokens.inkMuted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Music / Video',
                  style: context.text.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: tokens.inkMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          YtSongVideoTogglePill(
            key: const Key('now_playing_song_video_toggle'),
            mode: isVideoActive ? PlayerMediaMode.video : PlayerMediaMode.song,
            isDark: isDark,
            accent: ringColor,
            videoAvailable: canPlayVideo,
            compact: true,
            onSelectSong: () {
              unawaited(videoCtrl.switchToSong());
            },
            onSelectVideo: () {
              unawaited(videoCtrl.switchToVideo());
            },
          ),
        ],
      ),
    );
  }
}
