part of 'profile_menu_sheet.dart';

class _SettingsAudioQualityPage extends ConsumerWidget {
  const _SettingsAudioQualityPage({this.highlightId});

  final String? highlightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fx = ref.watch(audioFxProvider);
    final fxCtrl = ref.read(audioFxProvider.notifier);
    final settings = ref.watch(appSettingsProvider);
    final settingsCtrl = ref.read(appSettingsProvider.notifier);
    final extState = ref.watch(audioProviderExtensionsProvider);
    final extCtrl = ref.read(audioProviderExtensionsProvider.notifier);
    final caps = ref.watch(audioServiceCapabilitiesProvider).valueOrNull;
    final spatialSupport = caps != null
        ? caps.toSpatialCodecSupport()
        : extState.spatialCodecSupport;
    Widget mark(String id, Widget child) => _SettingsHighlightTarget(
          active: highlightId == id,
          targetId: id,
          child: child,
        );

    final colors = context.tokens;
    return AudioSettingsPage(
      pageKey: const Key('settings_page_audio_quality'),
      title: 'Audio & Stream Quality',
      closeLabel: 'Close audio quality',
      children: [
        mark(
          'feature_streaming_codec',
          AudioSection(
            'Stream quality',
            Icons.equalizer_rounded,
            action: TextButton(
              key: const Key('settings_open_quality_picker_button'),
              onPressed: () => QualityPickerSheet.show(context),
              child: const Text('Providers'),
            ),
            children: [
              Column(
                key: const Key('settings_quality_wrap'),
                children: [
                  for (final q in StreamQuality.values)
                    Semantics(
                      selected: fx.quality == q,
                      button: true,
                      child: InkWell(
                        key: Key('settings_quality_${q.name}'),
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          JiggFeedback.playTap(ref);
                          fxCtrl.setQuality(q);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          constraints: const BoxConstraints(minHeight: 45),
                          decoration: fx.quality == q
                              ? BoxDecoration(
                                  color: colors.accent.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(10),
                                )
                              : null,
                          child: Row(
                            children: [
                              SizedBox(
                                width: MediaQuery.textScalerOf(context)
                                    .scale(60)
                                    .clamp(64, 90),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    q.shortLabel,
                                    style: context.text.titleSmall?.copyWith(
                                      color: fx.quality == q
                                          ? colors.accent
                                          : colors.ink,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  q.specLine,
                                  style: context.text.bodySmall,
                                ),
                              ),
                              SizedBox(
                                width: 22,
                                child: fx.quality == q
                                    ? Icon(
                                        colors.isAppleX
                                            ? CupertinoIcons.check_mark
                                            : Icons.check_rounded,
                                        color: colors.accent,
                                        size: 20,
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  fx.quality.description,
                  style: context.text.bodySmall,
                ),
              ),
              mark(
                'feature_reset_fx',
                AudioRow(
                  'Active effect: ${fx.effectStatusLabel}',
                  trailing: TextButton(
                    key: const Key('settings_reset_fx_button'),
                    onPressed: () => fxCtrl.selectMacro(VibeMacro.original),
                    child: const Text('Reset'),
                  ),
                ),
              ),
            ],
          ),
        ),
        AudioSection(
          'Dolby Atmos',
          Icons.spatial_audio_off_rounded,
          children: [
            AudioScale(
              key: const Key('settings_spatial_mode_wrap'),
              value: extState.spatialStreamMode,
              choices: const {
                SpatialStreamMode.off: 'Stereo',
                SpatialStreamMode.auto: 'Auto',
                SpatialStreamMode.force: 'Force',
              },
              optionKey: (m) => Key('settings_spatial_mode_${m.storageValue}'),
              onChanged: extCtrl.setSpatialStreamMode,
              detail:
                  '${extState.spatialStreamMode.description} ${spatialSupport.summaryLabel}',
            ),
          ],
        ),
        AudioSection(
          'USB volume protection',
          Icons.usb_rounded,
          children: [
            mark(
              'feature_fixed_usb_vol_guard',
              AudioToggle(
                'Confirm fixed volume',
                settings.fixedUsbVolGuardEnabled,
                settingsCtrl.setFixedUsbVolGuardEnabled,
                detail: 'Warn before switching USB output to 100%.',
                key: const Key('settings_fixed_usb_vol_guard_toggle'),
              ),
            ),
            mark(
              'feature_fixed_usb_vol_auto_pause',
              AudioToggle(
                'Pause before switching',
                settings.fixedUsbVolAutoPause,
                settingsCtrl.setFixedUsbVolAutoPause,
                detail: 'Pause before switching to full output.',
                key: const Key('settings_fixed_usb_vol_auto_pause_toggle'),
              ),
            ),
            mark(
              'feature_fixed_usb_vol_lock',
              AudioToggle(
                'Lock fixed volume off',
                settings.fixedUsbVolLock,
                settingsCtrl.setFixedUsbVolLock,
                detail: 'Block fixed USB volume until you unlock it here.',
                key: const Key('settings_fixed_usb_vol_lock_toggle'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingsPlaybackPage extends ConsumerWidget {
  const _SettingsPlaybackPage({this.highlightId});

  final String? highlightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final settingsCtrl = ref.read(appSettingsProvider.notifier);
    final effectiveHighlight = (settings.replayGainMode == ReplayGainMode.off &&
            (highlightId == 'feature_replaygain_preamp' ||
                highlightId == 'feature_replaygain_clipping'))
        ? 'feature_replaygain'
        : highlightId;
    Widget mark(String id, Widget child) => _SettingsHighlightTarget(
          active: effectiveHighlight == id,
          targetId: id,
          child: child,
        );

    final restart = settings.skipPreviousRestartSeconds;
    final gain = settings.replayGainPreampDb;
    return AudioSettingsPage(
      pageKey: const Key('settings_page_playback'),
      title: 'Playback & Transitions',
      closeLabel: 'Close playback settings',
      children: [
        AudioSection(
          'Transitions',
          Icons.multitrack_audio_rounded,
          children: [
            mark(
              'feature_crossfade',
              AudioScale(
                title: 'Crossfade',
                value: settings.crossfadeSeconds,
                preview: _FadeDiagram(seconds: settings.crossfadeSeconds),
                choices: {
                  for (final s in const [0, 2, 4, 6, 8, 12])
                    s: s == 0 ? 'Off' : '${s}s',
                },
                optionKey: (s) => Key('settings_crossfade_${s}s'),
                onChanged: settingsCtrl.setCrossfadeSeconds,
              ),
            ),
            mark(
              'feature_gapless',
              AudioToggle(
                'Gapless playback',
                settings.gaplessPlayback,
                settingsCtrl.setGaplessPlayback,
                key: const Key('settings_gapless_toggle'),
              ),
            ),
            mark(
              'feature_automix',
              AudioToggle(
                'DJ Automix',
                settings.automixEnabled,
                settingsCtrl.setAutomixEnabled,
                detail: 'Analyze intros and endings on this device. Use a regular fade when analysis is unavailable.',
                key: const Key('settings_automix_toggle'),
              ),
            ),
            if (settings.automixEnabled)
              AudioScale<AutomixStyle>(
                title: 'Mixing style',
                value: settings.automixStyle,
                detail: settings.automixStyle.detail,
                choices: {for (final s in AutomixStyle.values) s: s.label},
                optionKey: (s) => Key('settings_automix_${s.name}'),
                onChanged: settingsCtrl.setAutomixStyle,
              ),
            mark(
              'feature_smooth_play_pause_fade',
              AudioToggle(
                'Fade on play and pause',
                settings.smoothPlayPauseFade,
                settingsCtrl.setSmoothPlayPauseFade,
                key: const Key('settings_smooth_play_pause_fade_toggle'),
              ),
            ),
            mark(
              'feature_sleep_timer_fade_out',
              AudioToggle(
                'Sleep timer fade',
                settings.sleepTimerFadeOut,
                settingsCtrl.setSleepTimerFadeOut,
                detail: 'Lower volume over the final 15 seconds.',
                key: const Key('settings_sleep_timer_fade_out_toggle'),
              ),
            ),
          ],
        ),
        AudioSection(
          'Player behavior',
          Icons.play_circle_outline_rounded,
          children: [
            mark(
              'feature_car_dap_mode',
              AudioToggle(
                'Car / DAP Mode',
                settings.carDapMode,
                settingsCtrl.setCarDapMode,
                detail: 'Larger controls for car mounts and music players.',
                key: const Key('settings_sheet_car_dap_mode_toggle'),
              ),
            ),
            mark(
              'feature_video_mode',
              AudioToggle(
                'Video Mode',
                settings.videoModeEnabled,
                settingsCtrl.setVideoModeEnabled,
                detail: 'Show the song and video switch in the player.',
                key: const Key('settings_sheet_video_mode_toggle'),
              ),
            ),
            mark(
              'misc_auto_open_player',
              AudioToggle(
                'Open player on play',
                settings.miscAutoOpenPlayer,
                settingsCtrl.setMiscAutoOpenPlayer,
                key: const Key('settings_misc_auto_open_player_toggle'),
              ),
            ),
            mark(
              'misc_open_on_lyrics_tab',
              AudioToggle(
                'Open player on lyrics',
                settings.miscOpenOnLyricsTab,
                settingsCtrl.setMiscOpenOnLyricsTab,
                key: const Key('settings_misc_open_lyrics_toggle'),
              ),
            ),
            mark(
              'misc_auto_play_next',
              AudioToggle(
                'Autoplay',
                settings.miscAutoPlayNext,
                settingsCtrl.setMiscAutoPlayNext,
                detail: 'Play related tracks when the queue ends.',
                key: const Key('settings_misc_autoplay_toggle'),
              ),
            ),
            mark(
              'misc_auto_shuffle_queue',
              AudioToggle(
                'Shuffle new queues',
                settings.miscAutoShuffleQueue,
                settingsCtrl.setMiscAutoShuffleQueue,
                detail: 'Keep your first pick in queues of three or more.',
                key: const Key('settings_misc_auto_shuffle_toggle'),
              ),
            ),
            mark(
              'misc_pause_on_mute',
              AudioToggle(
                'Pause when muted',
                settings.miscPauseOnMute,
                settingsCtrl.setMiscPauseOnMute,
                key: const Key('settings_misc_pause_mute_toggle'),
              ),
            ),
            mark(
              'misc_pause_on_headset_disconnect',
              AudioToggle(
                'Pause on disconnect',
                settings.miscPauseOnHeadsetDisconnect,
                settingsCtrl.setMiscPauseOnHeadsetDisconnect,
                detail: 'When headphones or Bluetooth disconnect.',
                key: const Key('settings_misc_pause_disconnect_toggle'),
              ),
            ),
          ],
        ),
        AudioSection(
          'Loudness',
          Icons.volume_up_rounded,
          children: [
            mark(
              'feature_max_volume_limiter',
              AudioScale(
                title: 'Volume limit',
                detail: 'Limits the maximum in-app volume.',
                value: settings.maxVolumePercent,
                choices: {
                  for (final p in const [65, 75, 85, 100])
                    p: p == 100 ? 'Off' : '$p%',
                },
                optionKey: (p) => Key('settings_max_vol_$p'),
                onChanged: settingsCtrl.setMaxVolumePercent,
              ),
            ),
            mark(
              'feature_replaygain',
              AudioScale(
                title: 'ReplayGain',
                value: settings.replayGainMode,
                choices: {for (final m in ReplayGainMode.values) m: m.label},
                optionKey: (m) => Key('settings_replaygain_${m.id}'),
                onChanged: settingsCtrl.setReplayGainMode,
                detail: settings.replayGainMode.description,
              ),
            ),
            if (settings.replayGainMode != ReplayGainMode.off) ...[
              mark(
                'feature_replaygain_preamp',
                Column(
                  children: [
                    AudioRow(
                      'Preamp gain',
                      trailing: Text(
                        '${gain >= 0 ? '+' : ''}${gain.toStringAsFixed(1)} dB',
                        style: context.text.titleSmall,
                      ),
                    ),
                    Slider(
                      value: gain,
                      min: -6,
                      max: 6,
                      divisions: 24,
                      onChanged: settingsCtrl.setReplayGainPreampDb,
                    ),
                  ],
                ),
              ),
              mark(
                'feature_replaygain_clipping',
                AudioToggle(
                  'Prevent clipping',
                  settings.replayGainPreventClipping,
                  settingsCtrl.setReplayGainPreventClipping,
                  detail: 'Limit gain using the peak level in track tags.',
                  key: const Key('settings_replaygain_clip_toggle'),
                ),
              ),
            ],
          ],
        ),
        AudioSection(
          'Seeking',
          Icons.fast_forward_rounded,
          children: [
            mark(
              'feature_seek_step',
              AudioScale(
                title: 'Seek interval',
                value: settings.seekStepSeconds,
                choices: {
                  for (final s in const [5, 10, 15, 30]) s: '${s}s',
                },
                optionKey: (s) => Key('settings_seek_step_${s}s'),
                onChanged: settingsCtrl.setSeekStepSeconds,
              ),
            ),
            mark(
              'feature_skip_previous_threshold',
              AudioScale(
                title: 'Restart with Previous',
                detail: restart == 0
                    ? 'Always go to the previous track.'
                    : 'Restart the current track after ${restart}s of playback.',
                value: restart,
                choices: {
                  for (final s in const [0, 3, 5, 10])
                    s: s == 0 ? 'Off' : '${s}s',
                },
                optionKey: (s) => Key('settings_prev_threshold_${s}s'),
                onChanged: settingsCtrl.setSkipPreviousRestartSeconds,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingsPlayerExperiencePage extends ConsumerWidget {
  const _SettingsPlayerExperiencePage({this.highlightId});

  final String? highlightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final settingsCtrl = ref.read(appSettingsProvider.notifier);
    final romanizeEnabled = ref.watch(lyricsRomanizeProvider);

    const fontScaleOptions = <(double, String)>[
      (0.85, '85%'),
      (1.0, '100%'),
      (1.18, '118%'),
      (1.35, '135%'),
    ];
    Widget mark(String id, Widget child) => _SettingsHighlightTarget(
          active: highlightId == id,
          targetId: id,
          child: child,
        );

    final alignment = settings.lyricsAlignment;
    final scale = settings.lyricsFontScale;
    return AudioSettingsPage(
      pageKey: const Key('settings_page_player_experience'),
      title: 'Player, Gestures & Lyrics',
      closeLabel: 'Close player, gestures and lyrics settings',
      children: [
        AudioSection(
          'Now Playing',
          Icons.album_outlined,
          children: [
            mark(
              'player_show_total_duration',
              AudioToggle(
                'Show total duration',
                settings.playerShowTotalDuration,
                settingsCtrl.setPlayerShowTotalDuration,
                detail: 'Turn off to show the remaining time.',
                key: const Key('settings_player_show_total_duration_toggle'),
              ),
            ),
            if (settings.playerAppearance == MusicPlayerAppearance.classic &&
                settings.classicPlayerStyle == ClassicPlayerStyle.defaultStyle)
              mark(
                'classic_show_ncs_visualizer',
                AudioToggle(
                  'NCS visualizer button',
                  settings.classicShowNcsVisualizer,
                  settingsCtrl.setClassicShowNcsVisualizer,
                  key: const Key('settings_classic_show_ncs_visualizer_toggle'),
                ),
              ),
          ],
        ),
        AudioSection(
          'Gestures',
          Icons.touch_app_outlined,
          children: [
            mark(
              'player_double_tap_action',
              AudioScale(
                key: const Key('settings_player_double_tap_group'),
                title: 'Double-tap cover',
                value: settings.playerDoubleTapAction,
                choices: {
                  for (final v in PlayerDoubleTapAction.values) v: v.shortLabel,
                },
                optionKey: (v) => Key('settings_double_tap_${v.id}'),
                onChanged: settingsCtrl.setPlayerDoubleTapAction,
                detail: settings.playerDoubleTapAction.description,
              ),
            ),
            mark(
              'player_swipe_artwork_skip',
              AudioToggle(
                'Swipe cover to skip',
                settings.playerSwipeArtworkToSkip,
                settingsCtrl.setPlayerSwipeArtworkToSkip,
                key: const Key('settings_player_swipe_cover_toggle'),
              ),
            ),
            mark(
              'mini_player_swipe_skip',
              AudioToggle(
                'Swipe mini-player to skip',
                settings.miniPlayerSwipeToSkip,
                settingsCtrl.setMiniPlayerSwipeToSkip,
                key: const Key('settings_mini_player_swipe_toggle'),
              ),
            ),
            mark(
              'mini_player_show_progress',
              AudioToggle(
                'Mini-player progress bar',
                settings.miniPlayerShowProgress,
                settingsCtrl.setMiniPlayerShowProgress,
                key: const Key('settings_mini_player_progress_toggle'),
              ),
            ),
          ],
        ),
        AudioSection(
          'Lyrics',
          Icons.lyrics_outlined,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Lost inside the midnight frequency',
                    textAlign: alignment.textAlign,
                    style: context.text.titleLarge?.copyWith(
                      fontSize: 20 * scale,
                      fontWeight: FontWeight.w700,
                      color: context.tokens.accent,
                      height: 1.22,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Every quiet note fades into gold',
                    textAlign: alignment.textAlign,
                    style: context.text.titleMedium?.copyWith(
                      fontSize: 16 * scale,
                      color: context.tokens.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            mark(
              'lyrics_font_scale',
              AudioScale(
                key: const Key('settings_lyrics_font_scale_group'),
                title: 'Text size',
                value: (scale * 100).round(),
                choices: {
                  for (final (v, name) in fontScaleOptions)
                    (v * 100).round(): name,
                },
                optionKey: (v) => Key('settings_lyrics_scale_$v'),
                onChanged: (v) => settingsCtrl.setLyricsFontScale(v / 100),
              ),
            ),
            mark(
              'lyrics_alignment',
              AudioScale(
                key: const Key('settings_lyrics_alignment_group'),
                title: 'Alignment',
                value: alignment,
                choices: {
                  for (final v in LyricsTextAlignment.values) v: v.label,
                },
                optionKey: (v) => Key('settings_lyrics_align_${v.id}'),
                onChanged: settingsCtrl.setLyricsAlignment,
              ),
            ),
            mark(
              'lyrics_romanize',
              AudioToggle(
                'Auto-romanize lyrics',
                romanizeEnabled,
                (_) => ref.read(lyricsRomanizeProvider.notifier).toggle(),
                detail:
                    'Show pronunciation in Latin letters below supported lyrics.',
                key: const Key('settings_lyrics_romanize_toggle'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingsSoundsMotionPage extends ConsumerWidget {
  const _SettingsSoundsMotionPage({this.highlightId});

  final String? highlightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final settingsCtrl = ref.read(appSettingsProvider.notifier);
    Widget mark(String id, Widget child) => _SettingsHighlightTarget(
          active: highlightId == id,
          targetId: id,
          child: child,
        );

    return AudioSettingsPage(
      pageKey: const Key('settings_page_sounds_motion'),
      title: 'Sounds & Motion',
      closeLabel: 'Close sounds and motion',
      children: [
        AudioSection(
          'Feedback',
          Icons.graphic_eq_rounded,
          children: [
            mark(
              'feature_sounds',
              AudioToggle(
                'Sounds',
                settings.soundsEnabled,
                settingsCtrl.setSoundsEnabled,
                detail: 'Play a sound when tapping controls.',
                master: true,
              ),
            ),
            mark(
              'feature_haptics',
              AudioToggle(
                'Haptic Feedback',
                settings.hapticsEnabled,
                settingsCtrl.setHapticsEnabled,
                detail: 'Feel taps on supported controls.',
                key: const Key('settings_haptics_toggle'),
              ),
            ),
          ],
        ),
        AudioSection(
          'Animation',
          Icons.motion_photos_on_outlined,
          children: [
            mark(
              'feature_reduce_motion',
              AudioToggle(
                'Reduce motion',
                settings.reduceMotion,
                settingsCtrl.setReduceMotion,
                detail: 'Limit animated icons and transitions.',
              ),
            ),
            mark(
              'feature_disable_splash_animation',
              AudioToggle(
                'Disable splash animation',
                settings.disableSplashAnimation,
                settingsCtrl.setDisableSplashAnimation,
                switchKey: const Key('settings_disable_splash_animation_toggle'),
                detail: 'Skip the startup intro animation and open straight into the app.',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingsStoragePage extends ConsumerWidget {
  const _SettingsStoragePage({this.highlightId});

  final String? highlightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final settingsCtrl = ref.read(appSettingsProvider.notifier);
    final downloadState = ref.watch(musicDownloadProvider);
    final downloadCtrl = ref.read(musicDownloadProvider.notifier);
    final supportsCustomFolder = !kIsWeb && !Platform.isIOS;
    final usingCustomDir = downloadState.usingCustomDownloadsDir;
    final activeDirLabel =
        downloadState.folderLabel?.trim().isNotEmpty == true
            ? downloadState.folderLabel!.trim()
            : 'App-managed storage';
    Widget mark(String id, Widget child) => _SettingsHighlightTarget(
          active: highlightId == id,
          targetId: id,
          child: child,
        );

    final records = downloadState.downloads.values;
    final bytes = records.fold<int>(0, (n, track) => n + track.sizeBytes);
    final size = bytes >= 1000000000
        ? '${(bytes / 1000000000).toStringAsFixed(2)} GB'
        : '${(bytes / 1000000).toStringAsFixed(1)} MB';
    return AudioSettingsPage(
      pageKey: const Key('settings_page_storage'),
      title: 'Storage, Offline & Backup',
      closeLabel: 'Close storage settings',
      children: [
        AudioSection(
          'Downloads',
          Icons.download_rounded,
          children: [
            if (downloadState.initialized)
              AudioRow(
                '${records.length} downloaded ${records.length == 1 ? 'track' : 'tracks'}',
                trailing: Text(
                  size,
                  style: context.text.titleMedium
                      ?.copyWith(color: context.tokens.accent),
                ),
              ),
            mark(
              'feature_download_location',
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AudioRow(
                    'Download Location',
                    key: const Key('settings_download_location_tile'),
                    detail: supportsCustomFolder
                        ? activeDirLabel
                        : kIsWeb
                            ? 'Managed by your browser'
                            : 'Managed by iOS (App Documents)',
                    trailing: supportsCustomFolder && !context.tokens.isAppleX
                        ? const Icon(Icons.folder_open_rounded)
                        : null,
                    onTap: !supportsCustomFolder
                        ? null
                        : () async {
                            JiggFeedback.playTap(ref);
                            final messenger =
                                ScaffoldMessenger.maybeOf(context);
                            String? picked;
                            try {
                              picked = Platform.isAndroid
                                  ? await downloadCtrl.pickAndroidDownloadsDirectory()
                                  : await getDirectoryPath(
                                      confirmButtonText: 'Use Folder',
                                    );
                            } catch (_) {
                              if (context.mounted) {
                                messenger?.showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Could not get folder access. Select a writable folder and allow access.',
                                    ),
                                  ),
                                );
                              }
                              return;
                            }
                            if (picked == null || picked.trim().isEmpty) {
                              return;
                            }
                            final ok = await downloadCtrl
                                .setCustomDownloadsDirectory(picked);
                            if (!context.mounted) return;
                            messenger?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'Future downloads will save to:\n${ref.read(musicDownloadProvider).folderLabel}'
                                      : 'Could not save the download location. Check folder access and try again.',
                                ),
                                behavior: SnackBarBehavior.floating,
                                duration: const Duration(seconds: 3),
                              ),
                            );
                          },
                  ),
                  if (supportsCustomFolder && usingCustomDir)
                    TextButton(
                      key: const Key('settings_download_location_reset'),
                      onPressed: () async {
                        JiggFeedback.playTap(ref);
                        await downloadCtrl.resetDownloadsDirectoryToDefault();
                        if (!context.mounted) return;
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Download location reset to App Default',
                            ),
                            behavior: SnackBarBehavior.floating,
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      child: const Text('Reset to app default folder'),
                    ),
                ],
              ),
            ),
            mark(
              'feature_auto_cache_covers',
              AudioToggle(
                'Cache private covers',
                settings.autoCacheCovers,
                settingsCtrl.setAutoCacheCovers,
                detail: 'Save local track artwork in app storage.',
                key: const Key('settings_auto_cache_covers_toggle'),
              ),
            ),
          ],
        ),
        AudioSection(
          'Network',
          Icons.wifi_rounded,
          children: [
            mark(
              'feature_offline_mode',
              AudioToggle(
                'Offline Mode',
                settings.offlineMode,
                settingsCtrl.setOfflineMode,
                detail: 'Play device music and disable online search.',
                key: const Key('settings_sheet_offline_mode_toggle'),
              ),
            ),
            mark(
              'feature_data_saver',
              AudioToggle(
                'Cellular Data Saver',
                settings.cellularDataSaver,
                settingsCtrl.setCellularDataSaver,
                detail: 'Prefer lower bitrates on mobile data.',
                key: const Key('settings_data_saver_toggle'),
              ),
            ),
          ],
        ),
        AudioSection(
          'Library backup',
          Icons.inventory_2_outlined,
          children: [
            mark(
              'feature_hires_backup_tools',
              AudioRow(
                'Hi-Res & Local Backup Tools',
                key: const Key('settings_sheet_hires_backup_tools_tile'),
                detail: 'Import or export playlists and manage local backups.',
                trailing: context.tokens.isAppleX
                    ? null
                    : const Icon(Icons.chevron_right_rounded),
                onTap: () => HiResLibraryToolsSheet.show(context),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FadeDiagram extends ConsumerWidget {
  const _FadeDiagram({required this.seconds});
  final int seconds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduce =
        ref.watch(appSettingsProvider.select((s) => s.reduceMotion)) ||
            MediaQuery.disableAnimationsOf(context);
    final colors = context.tokens;
    return SizedBox(
      height: 64,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: seconds / 12),
        duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => CustomPaint(
          painter: _FadePainter(t, colors.accent, colors.inkMuted),
        ),
      ),
    );
  }
}

class _FadePainter extends CustomPainter {
  const _FadePainter(this.overlap, this.first, this.second);
  final double overlap;
  final Color first, second;

  @override
  void paint(Canvas canvas, Size size) {
    final half = size.width / 2;
    final span = half * .8 * overlap;
    final bottom = size.height - 6;
    const top = 10.0;
    // Mirror a quarter-ellipse volume envelope for the incoming track.
    void envelope(Color color) {
      final line = Path()
        ..moveTo(1, top)
        ..lineTo(half - span, top)
        ..cubicTo(
          half + span * .1,
          top,
          half + span,
          top + (bottom - top) * .45,
          half + span,
          bottom,
        );
      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color,
      );
      line
        ..lineTo(1, bottom)
        ..close();
      canvas.drawPath(
        line,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: .30),
              color.withValues(alpha: .025),
            ],
          ).createShader(Offset.zero & size),
      );
    }

    envelope(first);
    canvas.save();
    canvas.translate(size.width, 0);
    canvas.scale(-1, 1);
    envelope(second);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FadePainter old) =>
      overlap != old.overlap || first != old.first || second != old.second;
}
