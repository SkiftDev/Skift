# Chapter 2: Feature Map

Every screen and feature in Larrbi is wired up as a three-layer sandwich:

1. **UI Layer** — the Flutter widgets you see and touch.
2. **State Layer** — the Riverpod providers & `StateNotifier` controllers holding live values.
3. **Logic & Engine Layer** — the network clients, parsers, disk caches, and native Android Kotlin code doing the real work.

Below is a complete map of all **16 user-facing features** in `larrbi_app`, with exact file paths, class names, and provider names verified directly against the codebase.

---

## Quick Index

| # | User-Facing Feature | Main Entry Screen / Widget |
| :-: | :--- | :--- |
| 1 | [Onboarding & First-Launch Permissions](#1-onboarding--first-launch-permissions) | `LarrbiIntroScreen` |
| 2 | [Main App Shell, Bottom Bar & Mini-Player](#2-main-app-shell-bottom-bar--mini-player) | `MobileShell` |
| 3 | [Home Feed & Personalized Discovery ("Home" Tab)](#3-home-feed--personalized-discovery-home-tab) | `PulseScreen` |
| 4 | [Unified Search & Instant Autocomplete](#4-unified-search--instant-autocomplete) | `YtmSearchScreen` |
| 5 | [Personal Library & Local Device Music Vault ("Library" Tab)](#5-personal-library--local-device-music-vault-library-tab) | `ExploreScreen` |
| 6 | [Spotify Playlist Sync & Public Link Importer](#6-spotify-playlist-sync--public-link-importer) | `SpotifySyncBannerCard` / `SpotifyPlaylistDetailPage` |
| 7 | [Now Playing Sheet & 3 Player Appearances](#7-now-playing-sheet--3-player-appearances) | `NowPlayingSheet` |
| 8 | [Artwork Studio (Turntable, Half-Sleeve, Picture Disc, CD)](#8-artwork-studio-turntable-half-sleeve-picture-disc-cd) | `ArtworkStudioSheet` / `VinylArtworkStage` |
| 9 | [Core Audio Playback, Queue, Lossless Quality & Lock Screen](#9-core-audio-playback-queue-lossless-quality--lock-screen) | `QualityPickerSheet` + `LarrbiAudioController` |
| 10 | [Synced Karaoke Lyrics & Romanization](#10-synced-karaoke-lyrics--romanization) | `LyricsStage` |
| 11 | [YouTube Music Video Mode (Song \| Video)](#11-youtube-music-video-mode-song--video) | `NowPlayingVideoStage` / `FullscreenVideoPlayerPage` |
| 12 | [Sound Lab DAW Console, Vibe FX & AutoEQ ("Lab" Tab)](#12-sound-lab-daw-console-vibe-fx--autoeq-lab-tab) | `DeckScreen` / `FxConsolePanel` |
| 13 | [Real-Time 3D WebGL2 NCS Audio Visualizer](#13-real-time-3d-webgl2-ncs-audio-visualizer) | `NcsVisualizerScreen` / `NowPlayingNcsStage` |
| 14 | [Global Live Radio Tuner & World Hexbin Map ("Radio" Tab)](#14-global-live-radio-tuner--world-hexbin-map-radio-tab) | `TunerScreen` / `RadioHexMapCard` |
| 15 | [Offline Downloads & Music Sharing](#15-offline-downloads--music-sharing) | `track_download_share_actions.dart` |
| 16 | [Accounts, OAuth, Profile Menu, Settings, Themes & Creator Support](#16-accounts-oauth-profile-menu-settings-themes--creator-support) | `ProfileMenuSheet` / `AuthScreen` / `BuyMeACoffeePage` |

---

## 1. Onboarding & First-Launch Permissions

**What it does:** Greets brand-new users with a 3-slide animated matte-clay showcase (*"Hear Your Sound"*, *"Unified Discovery"*, *"Hi-Res Sound Lab"*) complete with a flowing liquid ribbon, a Skip button, and a circular progress button that morphs into a checkmark. On the very first launch of the app on mobile, it also prompts once for Notification permission (for lock-screen controls) and Audio/Storage permission (for scanning local songs).

- **UI:**
  - `lib/features/onboarding/intro_screen.dart` — `LarrbiIntroScreen`
  - `lib/app.dart` — `LarrbiApp` (switches smoothly between `LarrbiIntroScreen` and `MobileShell` via `AnimatedSwitcher`)
  - `assets/illustrations/intro_3d_slide1.png`, `intro_3d_slide2.png`, `intro_3d_slide3.png`, `intro_music_hero.svg`
- **State:**
  - `onboardingCompletedProvider` / `OnboardingNotifier` in `lib/core/providers/larrbi_providers.dart` (pre-loaded in `lib/main.dart`)
  - `startupPermissionsServiceProvider` in `lib/core/providers/larrbi_providers.dart`
- **Underlying Logic:**
  - `lib/core/permissions/app_startup_permissions_service.dart` — `AppStartupPermissionsService.requestOnFirstLaunch()` (uses `permission_handler` + `SharedPreferences` flag `larrbi_initial_permissions_prompted_v1` so it only asks once).

---

## 2. Main App Shell, Bottom Bar & Mini-Player

**What it does:** The permanent frame of the app once onboarding is done. It holds the 4 bottom navigation tabs (**Home**, **Library**, **Radio**, **Lab**) and floats the YouTube Music-style frosted Mini-Player above the bottom bar whenever a track is loaded. Users can swipe the Mini-Player horizontally to skip tracks, tap play/pause or the FX shortcut, see a live video preview thumbnail when Video Mode is on, or tap anywhere on it to slide up the full Now Playing sheet.

- **UI:**
  - `lib/features/shell/mobile_shell.dart` — `MobileShell`, `_YtMusicGlassMiniPlayer`, `_FullWidthBottomBar`
  - `lib/shared/widgets/marquee_text.dart`, `lib/shared/widgets/track_artwork.dart`, `lib/shared/widgets/tyfs_icons.dart`, `lib/shared/widgets/inline_svg_icons.dart`
- **State:**
  - `activeTabProvider` (index `0`–`3`) in `lib/core/providers/larrbi_providers.dart`
  - `audioControllerProvider` (selective `select(...)` for `currentTrack`, `isPlaying`, `isBuffering`, `duration` + `audioCtrl.positionListenable` for the 60/120fps progress filament)
  - `videoModeProvider` and `appSettingsProvider` (`videoModeEnabled`)
- **Underlying Logic:**
  - Lazy tab mounting (`_mountedTabs`) + `TickerMode` isolation inside `MobileShell` so off-screen tabs stay asleep while scrolling.

---

## 3. Home Feed & Personalized Discovery ("Home" Tab)

**What it does:** The main discovery screen. Features a circular glass header (brand mark, Search button, Profile avatar), a horizontal Suggested Genres rail that adapts to your chosen **Preferred Sound Source** (`YouTube Music` vs `SoundCloud`), a swipeable 3×3 Speed Dial (including Liked Music & Mix), editorial music shelves, Listen Again rows, a live audio telemetry bento card, and track action sheets. When **Offline Mode** is turned on, Home automatically transforms into an offline-only feed built from your local device music (`Quick picks`, `Lossless masters`, and top local artists).

- **UI:**
  - `lib/features/pulse/pulse_screen.dart` — `PulseScreen` (includes `PulseScreen.buildOfflineLocalFeed`)
  - `lib/features/pulse/widgets/suggested_genres_bar.dart` — `SuggestedGenresBar`
  - `lib/features/pulse/widgets/effects_tab_bar.dart` — `EffectsTabBar` *(standalone Vibe FX rail widget; currently defined here and available, though `PulseScreen` shows `SuggestedGenresBar`)*
  - Shared UI helpers: `lib/shared/widgets/animated_playing_bars.dart`, `lib/shared/widgets/larrbi_offline_view.dart`, `lib/shared/widgets/larrbi_skeleton.dart`, `lib/shared/widgets/source_badge.dart`, `lib/shared/widgets/tyfs_widgets.dart`
- **State:**
  - `pulseFeedProvider` (`FutureProvider<PulseFeedData>`), `homeSelectedGenreProvider`, `homeGenreTracksProvider`, `HomeGenreSpec` in `lib/core/providers/larrbi_providers.dart`
  - `listeningTasteProvider` / `ListeningTasteNotifier` (tracks last 80 played songs & 40 liked tracks to personalize shelves)
  - `appSettingsProvider` (`preferredSoundSource`, `offlineMode`)
- **Underlying Logic:**
  - `lib/core/models/home_feed.dart` — `PreferredSoundSource`, `MusicShelf`, `PulseFeedData`
  - `lib/core/taste/user_taste_profiler.dart` — `UserTasteProfiler`, `UserTasteProfile`, `ListeningHistoryEntry`
  - `lib/core/network/direct_ytmusic_client.dart` — `DirectYtMusicClient.fetchHomeShelves(...)`
  - `lib/core/network/direct_soundcloud_client.dart` — `DirectSoundCloudClient.fetchDiscoverTracks(...)`

---

## 4. Unified Search & Instant Autocomplete

Open Search from Home. **All sources** shows device and download matches as you type and requests autocomplete from the preferred streaming service. Submitting the query searches YouTube Music and SoundCloud in parallel. Each service has its own pagination and retry controls. Artist, album, video and playlist categories use YouTube Music.

Choose **Device**, **Downloads**, **YT Music** or **SoundCloud** before typing to limit the search. **Saved lyrics** searches phrases in the existing lyric cache for library files, downloads and, when online, liked and recently played tracks. Offline mode excludes streaming results and requests.

A stacked-layers button opens **Choose version** when a recording has multiple copies. Matching uses normalized title and artist plus a duration difference of at most three seconds, or a shared video ID when duration is unavailable. Local copies take priority. Choosing a streaming version explicitly bypasses the download for that play. If playback fails, **Try another** lets the listener pick an alternative.

- [Search screen](../../lib/features/search/ytm_search_screen.dart) handles autocomplete, filters and categories.
- [Catalog](../../lib/features/search/song_catalog.dart) matches local tracks and groups copies.
- [Search state](../../lib/features/search/song_search.dart) reads library data and manages streaming pagination.
- [Song results](../../lib/features/search/widgets/song_results.dart) displays versions and playback actions.
- [Search tests](../../test/universal_search_test.dart) cover matching, independent providers, playback and offline behavior.

---

## 5. Personal Library & Local Device Music Vault ("Library" Tab)

**What it does:** Your personal collection hub — note that while the folder is named `explore/`, its visible tab is **Library**. It provides icon sub-tabs (`Liked`, `Downloads`, `YT Music`, `SoundCloud`, `Device`, `Radio`, `Playlists`), editorial Mood & Genre filter cards, and a full **Local Device Music Vault** where you can link folders on your phone (up to 8 levels deep, 5,000 tracks), parse audio tags/filenames (including FLAC/WAV detection), filter local files, and automatically download & privately cache missing album covers.

- **UI:**
  - `lib/features/explore/explore_screen.dart` — `ExploreScreen`
  - `lib/shared/widgets/tactile_card.dart`, `lib/shared/widgets/track_artwork.dart`, `lib/shared/widgets/track_download_share_actions.dart`
- **State:**
  - `libraryTabProvider` (`enum LibraryTab`: `liked`, `downloads`, `ytmusic`, `soundcloud`, `device`, `radio`, `playlists`) in `lib/core/providers/larrbi_providers.dart`
  - `localLibraryProvider` (`LocalLibraryController` / `LocalLibraryState`)
  - `privateCoverVaultProvider` (`PrivateCoverVault`)
  - `favoriteTrackIdsProvider` + `listeningTasteProvider` (liked tracks)
  - `musicDownloadProvider` (downloaded tracks) & `radioVaultProvider` (saved radio)
- **Underlying Logic:**
  - `lib/core/local/local_library_controller.dart` — folder linking, recursive scanning, concurrent cover syncing
  - `lib/core/local/local_track_parser.dart` — reads embedded audio metadata & parses clean artist/title from messy filenames
  - `lib/core/local/private_cover_vault.dart` — downloads and stores album art in app-private storage (so your phone's photo gallery never gets cluttered)
  - **Native Android:** `android/app/src/main/kotlin/com/larrbi/app/MainActivity.kt` (`com.larrbi.app/local_folder` → `pickDirectory` via `ACTION_OPEN_DOCUMENT_TREE` + `resolveTreeUriToFilePath`)

---

## 6. Spotify Playlist Sync & Public Link Importer

**What it does:** Lives inside the Library (`Playlists` sub-tab). Lets users either (a) connect their real Spotify account via OAuth 2.0 PKCE to sync all their Spotify playlists & Liked Songs into Larrbi (cached offline in `SharedPreferences`), or (b) paste any public `open.spotify.com/playlist/...` link to import its tracklist without even logging in! Tracks inside synced playlists then play seamlessly through Larrbi's audio resolver.

- **UI:**
  - `lib/features/explore/widgets/spotify_playlists_section.dart` — `SpotifySyncBannerCard`, `SpotifyPlaylistTile`, `SpotifyPlaylistDetailPage`
- **State:**
  - `spotifySyncProvider` (`SpotifySyncController` / `SpotifySyncState`) in `lib/core/providers/larrbi_providers.dart`
  - `spotifySyncServiceProvider`, `levyraSpotifyImporterProvider`, `authProvider`
- **Underlying Logic:**
  - `lib/core/spotify/spotify_sync_controller.dart` — coordinates OAuth sign-in, token refresh, syncing, and local caching
  - `lib/core/spotify/spotify_playlist_sync_service.dart` — calls Spotify Web API for user playlists & tracks
  - `lib/core/spotify/levyra_spotify_playlist_importer.dart` — scrapes/parses public Spotify playlist links (embed & Pathfinder endpoints) without requiring Spotify login
  - `lib/core/spotify/spotify_playlist_models.dart` — `SpotifySyncedPlaylist`, `SpotifySyncState`

---

## 7. Now Playing Sheet & 3 Player Appearances

**What it does:** The full-screen slide-up music player (`NowPlayingSheet.show(context)`). It acts as a grand stage with **three switchable visual themes** (`MusicPlayerAppearance`):
1. **Classic** — Charcoal Obsidian stage, rounded artwork, inline action pills, 3px scrubber, pull-up lyrics handle.
2. **Vinyl Deck** — Edge-cropped spinning vinyl turntable with glowing tonearm, floating sidebar controls, curved kinetic lyrics, A-B loop controls, and selectable RPM speed (`6`, `10`, `18`, `33⅓`, `45 RPM`).
3. **Immersive Glass** — Full-bleed adaptive cover aura, frosted glass deck, and 44-bar tactile `WaveformScrubber`.

Inside `NowPlayingSheet`, internal drawers (`_PlayerDrawer`) smoothly slide in for **Artwork Studio**, **Appearance**, **NCS Visualizer**, **Lyrics**, **FX Console**, **Queue**, **Related / Up Next**, **Sleep Timer**, and **More** options.

- **UI:**
  - `lib/features/player/now_playing_sheet.dart` — `NowPlayingSheet`, `NowPlayingTab` (`song`, `lyrics`, `fx`)
  - `lib/features/player/widgets/vinyl_deck_player_view.dart` — `VinylDeckPlayerView`, `VinylAbLoopState`, `VinylCurvedWordSpan`, `VinylGlyphKineticState`
  - `lib/features/player/widgets/vinyl_player_svg_icons.dart` — `VinylPlayerGlyph`, `VinylPlayerSvgIcon`
  - `lib/features/player/widgets/immersive_glass_player_view.dart` — `ImmersiveGlassPlayerView`
  - `lib/features/player/widgets/waveform_scrubber.dart` — `WaveformScrubber` (used by `ImmersiveGlassPlayerView` and `lib/previews.dart`)
  - `lib/features/player/widgets/player_appearance_selector.dart` — `MusicPlayerAppearanceSelector`, `PlayerAppearancePanel`
- **State:**
  - `audioControllerProvider` (`PlaybackState` + `positionListenable`)
  - `appSettingsProvider` (`playerAppearance`, `playerAdaptiveColor`, `vinylDeckSpinEnabled`, `vinylDeckFullCover`, `vinylDeckAtmosphereFx`, `vinylDeckFlashingLyrics`, `vinylDeckReduceGlow`, `vinylDeckSpeed`)
  - `favoriteTrackIdsProvider`, `sleepTimerProvider`
- **Underlying Logic:**
  - `lib/core/models/player_appearance.dart` — `MusicPlayerAppearance`, `VinylDeckSpeed`
  - `lib/core/theme/cover_color_extractor.dart` — `CoverColorExtractor` / `CoverAtmosphere` (samples colors from album art to tint the player backdrop)

---

## 8. Artwork Studio (Turntable, Half-Sleeve, Picture Disc, CD)

**What it does:** Lets users customize *how* their album art looks on the Now Playing stage — choosing among 5 physical media presentations (`Classic Cover`, `Turntable Deck`, `Jacket & Vinyl`, `Picture Disc`, `Iridescent CD`), vinyl wax pressings (`180g Obsidian`, `Cover Aura`, `Liquid Marble`, `24K Master`, etc.), RPM speed, label style, and studio lighting mood, plus a full showcase modal.

- **UI:**
  - `lib/features/player/widgets/artwork_studio_sheet.dart` — `ArtworkStudioSheet`, `VinylDeskShowcaseModal`
  - `lib/features/player/widgets/vinyl_artwork_stage.dart` — `VinylArtworkStage`, `TurntableFullScreenCoverBackdrop`
- **State:**
  - `artworkStudioProvider` (`ArtworkStudioController` / `ArtworkStudioState`) in `lib/core/models/artwork_studio_state.dart`
- **Underlying Logic:**
  - `lib/core/models/artwork_studio_state.dart` — enums (`ArtworkDisplayMode`, `VinylPressingFinish`, `VinylRpm`, `VinylLabelStyle`, `StudioLightMood`) + `SharedPreferences` persistence (`larrbi_artwork_studio_v1`).

---

## 9. Core Audio Playback, Queue, Lossless Quality & Lock Screen

**What it does:** The heart of Larrbi. Plays audio across YouTube Music, SoundCloud, **Hi-Res / CD Lossless FLAC** (resolved directly from Monochrome, Tidal, Arcod/Qobuz, Kuwo, or JioSaavn 320k AAC), Live Radio, and local/downloaded files. Supports shuffle, repeat (`off`, `all`, `one`), autoplay related tracks, gapless next-track pre-caching, cellular data saver, volume boost, a live **Quality Picker** (`Auto`, `Hi-Res`, `Lossless`, `HQ 320`, `Opus`, `Medium`, `Low`), and full Android/iOS lock-screen & Bluetooth headset controls.

- **UI:**
  - `lib/features/player/widgets/quality_picker_sheet.dart` — `QualityPickerSheet`
  - Playback controls across `MobileShell`, `NowPlayingSheet`, `VinylDeckPlayerView`, `ImmersiveGlassPlayerView`
- **State:**
  - `audioControllerProvider` (`LarrbiAudioController` / `PlaybackState`) in `lib/core/providers/larrbi_providers.dart`
  - `audioHandlerProvider` (`LarrbiAudioHandler?`)
  - `initialLastPlayedTrackProvider` (`MediaTrack?`)
  - `audioFxProvider` (holds preferred `StreamQuality` & playback speed/pitch)
- **Underlying Logic:**
  - `lib/core/audio/larrbi_audio_controller.dart` — queue management, stream resolution waterfall, quality switching, last-played persistence, seek listeners, and `just_audio` + `audio_session` orchestration
  - `lib/core/audio/larrbi_audio_handler.dart` — `LarrbiAudioHandler` (`audio_service` lock-screen & notification controls)
  - `lib/core/audio/next_track_audio_cache.dart` — `NextTrackAudioCache` (prefetches the next song onto disk for instant gapless skips)
  - `lib/core/network/direct_ytmusic_client.dart` — direct YouTube Music stream/metadata client
  - `lib/core/network/direct_soundcloud_client.dart` — direct SoundCloud stream/metadata client
  - `lib/core/network/direct_lossless_providers_client.dart` — multi-provider FLAC & 320k AAC resolver with FLAC `STREAMINFO` binary header verification & circuit breakers
  - `lib/core/network/larrbi_api_client.dart` & `larrbi_endpoints.dart` — optional `Larrbi Web/api.php` fallback client
  - `lib/core/network/resolved_audio_stream.dart`, `lib/core/models/media_track.dart`, `lib/core/models/audio_quality_catalog.dart`, `lib/core/models/artwork_url_resolver.dart`
  - **Patched Native Plugin:** `packages/just_audio/android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java`

---

## 10. Synced Karaoke Lyrics & Romanization

**What it does:** Displays real-time time-synced (and word-by-word karaoke!) lyrics inside the Now Playing Lyrics drawer, with tap-to-seek on any line, per-track timing offset adjustment (ms), optional romanization for non-Latin scripts, and alternate source switching. Even prefetches lyrics for the current and upcoming track in the background as soon as playback starts!

- **UI:**
  - `lib/features/player/widgets/lyrics_stage.dart` — `LyricsStage`
  - Curved kinetic lyrics inside `lib/features/player/widgets/vinyl_deck_player_view.dart`
- **State:**
  - `activeTrackLyricsProvider` (`FutureProvider<LyricsDocument>`), `lyricsRomanizeProvider` (`LyricsRomanizeNotifier`), `lyricsOffsetMapProvider` (`LyricsOffsetNotifier`), `directLyricsClientProvider` in `lib/core/providers/larrbi_providers.dart`
- **Underlying Logic:**
  - `lib/core/network/direct_lyrics_client.dart` — `DirectLyricsClient`: multi-tier race engine (Phase 0 local `.lrc` sidecar → Tier 1 LRCLIB + BetterLyrics/LyricsPlus word-sync mirrors → Tier 2 Kugou, NetEase 163, LrcCx → Phase 3B YT Music native & Lyrics.ovh → Phase 4 optional `LarrbiApiClient` fallback) with L1 RAM LRU cache and L2 disk cache
  - `lib/core/models/lyrics_document.dart` — `LyricsDocument`, `LyricLine`, `LyricWord`, `LyricsAlternate` (LRC parser & word-sync data model)

---

## 11. YouTube Music Video Mode (Song | Video)

**What it does:** Lets users flip seamlessly between **Song** (album artwork) and **Video** (official YouTube Music video) inside the Now Playing player — and even shows a mini video thumbnail in the bottom Mini-Player and supports a full-screen video view. Automatically finds counterpart music videos, stays time-synced to the audio playback clock and playback speed, pre-prepares the next track's video on standby, and streams through a local disk-caching HTTP proxy so scrubbing doesn't re-buffer from scratch.

- **UI:**
  - `lib/features/player/widgets/video_stage.dart` — `YtSongVideoTogglePill`, `NowPlayingVideoStage`, `FullscreenVideoPlayerPage`
  - Mini video preview inside `lib/features/shell/mobile_shell.dart` (`_YtMusicGlassMiniPlayer`)
- **State:**
  - `videoModeProvider` (`LarrbiVideoController` / `VideoPlaybackState`), `videoCacheProxyProvider`, `videoSurfaceBuilderProvider`, `videoControllerFactoryProvider` in `lib/core/providers/larrbi_providers.dart`
  - `appSettingsProvider` (`videoModeEnabled`, `offlineMode`, `cellularDataSaver`)
- **Underlying Logic:**
  - `lib/core/video/larrbi_video_controller.dart` — syncs `video_player` with `LarrbiAudioController` seeks, play/pause, speed changes, and standby preloading
  - `lib/core/video/larrbi_video_cache_proxy.dart` — local `127.0.0.1` HTTP server that caches byte ranges on disk (`CachedByteRange`, `ByteRangeSet`)
  - `lib/core/network/resolved_video_stream.dart` & `direct_ytmusic_client.dart`

---

## 12. Sound Lab DAW Console, Vibe FX & AutoEQ ("Lab" Tab)

**What it does:** A full 500-series DAW mastering rack built into Larrbi! Users can either tap instant one-click **Vibe Macros** (*Original*, *Slowed + Reverb*, *Slowed + Reverb v2*, *Nightcore*, *Nightcore v2*, *8D Spatial*, *8D Slowed + Reverb*, *8D Nightcore*, *Underwater*, *Party Bathroom*) from the FX drawer, OR open the **Lab** tab (`DeckScreen`) to tweak all **11 live studio DSP modules** with CNC rotary knobs, precision faders, an interactive XY sweep filter pad, a 10-band graphic EQ, real-time OLED DSP scopes, A/B comparison, custom saved presets, a look-ahead True-Peak Volume Maximizer (Stage 12), and **offline headphone AutoEQ calibration** searchable across **6,290 headphone/IEM models**. Even when you suddenly hit Pause, a dedicated Android `AudioTrack` drains the live Reverb & Delay tail so echoes ring out naturally instead of clipping abruptly!

- **UI:**
  - `lib/features/deck/deck_screen.dart` — `DeckScreen` (full 11-module DAW console with category tabs & collapsible 1U rack cards)
  - `lib/features/deck/widgets/studio_fx_controls.dart` — `StudioRotaryKnob`, `StudioPrecisionFader`, `StudioGraphicEq10Band`, `StudioGrMeter`, `StudioSpatial8dRadar`, `StudioHardwareToggle`, `StudioModuleCard`, `StudioScrollLockController`
  - `lib/features/deck/widgets/studio_dsp_scopes.dart` — real-time OLED scopes (`StudioSignalChainBridge`, `StudioReverbIrScope`, `StudioDelayTapScope`, `StudioLfoGateScope`, `StudioWaveshaperScope`, `StudioToneShelfScope`, `StudioCompTransferBridge`, `StudioFilterXyPad`, `StudioAutoEqCurveGlyph`)
  - `lib/features/player/widgets/fx_console_sheet.dart` — `FxConsolePanel` (compact FX drawer inside Now Playing and Profile Menu)
- **State:**
  - `audioFxProvider` (`AudioFxNotifier` / `AudioFxState`) and `autoEqCatalogServiceProvider` in `lib/core/providers/larrbi_providers.dart`
- **Underlying Logic & Native Android Engine:**
  - `lib/core/models/audio_fx_state.dart` — `AudioFxState`, `VibeMacro`, `ReverbSpaceType`, `StutterShape`, `CompressorPreset`, `EqPreset`, `SweepFilterType`, `AutoEqEntry`, `CustomFxPreset`
  - `lib/core/audio/autoeq_catalog_service.dart` + `assets/autoeq/autoeq_index_v1.json.gz` (offline 6,290-model headphone measurement database)
  - `lib/core/audio/larrbi_sound_lab_dsp.dart` — `LarrbiSoundLabDsp` (`MethodChannel('com.larrbi.app/sound_lab_dsp')`)
  - **Native Kotlin DSP:**
    - `android/app/src/main/kotlin/com/larrbi/app/dsp/LarrbiDspEngine.kt` — attaches to patched `just_audio`, handles `MethodChannel`, manages pause-tail `AudioTrack` thread
    - `android/app/src/main/kotlin/com/larrbi/app/dsp/LarrbiDspCore.kt` — allocation-free 32-bit float stereo DSP engine (Tape wobble/vinyl crackle, FDN Reverb, Ping-Pong Delay, Stutter Gate & Auto-Pan, Overdrive/Bitcrusher/Chorus, Tone Shaper, Compressor, Spatial 8D, 10-Band EQ + Resonant Filter, AutoEQ, True-Peak Volume Maximizer)
    - `android/app/src/main/kotlin/com/larrbi/app/dsp/LarrbiDspParams.kt` — parameter parser & validator

---

## 13. Real-Time 3D WebGL2 NCS Audio Visualizer

**What it does:** Renders an authentic Three.js WebGL2 pulsing audio ring and particle field (inspired by NCS visualizers) driven directly by the live post-FX music stream — **requiring zero microphone permissions**. Available both embedded right inside the Now Playing stage (in Classic, Vinyl Deck, and Immersive Glass modes) and as a dedicated full-screen 3D touch-orbit stage with 9 genre color palettes, Glow / Particle Motion / Bass Response sliders, 30/60/120 FPS selector, custom backgrounds, and logo overlays.

- **UI:**
  - `lib/features/visualizer/ncs_visualizer_screen.dart` — `NcsVisualizerScreen` (full-screen stage + HUD)
  - `lib/features/visualizer/widgets/now_playing_ncs_stage.dart` — `NowPlayingNcsStage` (embedded inside Now Playing)
  - `lib/features/visualizer/ncs_visualizer_widget.dart` — `NcsVisualizerWidget` (hosts Android Hybrid Composition `PlatformView` `com.larrbi.app/ncs_webgl_view`)
  - `lib/features/visualizer/widgets/ncs_visualizer_settings_sheet.dart` — `NcsVisualizerSettingsSheet`
- **State:**
  - `ncsVisualizerSettingsProvider` (`NcsVisualizerSettingsController` / `NcsVisualizerSettings`) in `lib/features/visualizer/ncs_visualizer_state.dart`
- **Underlying Logic & Native Android Engine:**
  - `android/app/src/main/kotlin/com/larrbi/app/visualizer/LarrbiAudioFftTap.kt` — 2048-sample mono ring buffer + Blackman-windowed Radix-2 FFT fed directly from `LarrbiDspEngine.kt`, exporting Base64 frequency + time-domain frames
  - `android/app/src/main/kotlin/com/larrbi/app/visualizer/NcsWebGlView.kt` — `NcsWebGlViewFactory` & `NcsWebGlPlatformView` hosting offline `WebView`
  - `assets/ncs_webgl/index.html`, `ncs-visualizer.js`, `three.module.min.js`, `NCS_NEW.svg`, `NCS_OLD.svg`

---

## 14. Global Live Radio Tuner & World Hexbin Map ("Radio" Tab)

**What it does:** A global live radio receiver with 6 views (`Discover`, `Map`, `Saved`, `Recent`, `Countries`, `Custom`), defaulting to the Philippines (`PH`). Includes an interactive custom-painted world Hexbin station map (`RadioHexMapCard`), 13 station categories, station search, country flags, "Surprise Me" random tuning, quick sleep timer presets, and a Custom Stream URL modal that automatically unwraps `.pls` and `.m3u` playlist links. Live broadcasts automatically lock DSP to pure 1.0× uncolored audio (`liveBroadcastBypass`).

- **UI:**
  - `lib/features/tuner/tuner_screen.dart` — `TunerScreen`
  - `lib/features/tuner/widgets/radio_hexmap_card.dart` — `RadioHexMapCard`, `RadioMapLens`
  - `lib/shared/widgets/country_flag_icon.dart` — vector country flags
- **State:**
  - `radioCountryProvider`, `radioCategoryProvider`, `radioSearchQueryProvider`, `radioStationsProvider`, `radioCountriesProvider`, `radioVaultProvider` (`RadioVaultNotifier` / `RadioVaultState`), `directRadioClientProvider`, `sleepTimerProvider` in `lib/core/providers/larrbi_providers.dart`
- **Underlying Logic:**
  - `lib/core/network/direct_radio_client.dart` — `DirectRadioClient` (talks directly to Radio Browser mirrors + `.pls`/`.m3u` unwrapper)
  - `lib/core/models/radio_station.dart` — `RadioStation`, `RadioCountryEntry`

---

## 15. Offline Downloads & Music Sharing

**What it does:** Lets users permanently save online tracks onto their phone (including lossless FLAC or high-quality audio plus offline album art) so they play even with airplane mode on, and lets users share any song via Android's native system share sheet (or clipboard fallback on unsupported platforms).

- **UI:**
  - `lib/shared/widgets/track_download_share_actions.dart` — reusable download progress & share buttons placed across `NowPlayingSheet`, `PulseScreen`, `YtmSearchScreen`, and `ExploreScreen`
  - Downloads list inside `ExploreScreen` (`LibraryTab.downloads`)
- **State:**
  - `musicDownloadProvider` (`MusicDownloadController` / `MusicDownloadState`) and `musicShareServiceProvider` (`MusicShareService`) in `lib/core/providers/larrbi_providers.dart`
- **Underlying Logic & Native Android:**
  - `lib/core/downloads/music_download_controller.dart` — manages download queue, progress, file storage via `path_provider`, `DownloadedTrackRecord` persistence, and valid file lookup during playback
  - `lib/core/share/music_share_service.dart` — builds clean share payloads and calls `MethodChannel('com.larrbi.app/share')` (`shareText`)
  - `android/app/src/main/kotlin/com/larrbi/app/MainActivity.kt` (`com.larrbi.app/share`)

---

## 16. Accounts, OAuth, Profile Menu, Settings, Themes & Creator Support

**What it does:** Opened from the top-right profile avatar on the Home screen. `ProfileMenuSheet` is an all-in-one account & settings command center containing:
- **Account Sign-In / Sign-Up & OAuth:** Email + password accounts (stored with salted PBKDF2-HMAC-SHA256 in encrypted storage) plus real OAuth 2.0 sign-in with **Google**, **Facebook**, and **Spotify**, and display-name editing.
- **Appearance & Dual-Mode Themes:** Switch between Dark / Light / System, toggle Minimal Color Scheme, AMOLED Pure Black, Adaptive Cover Color, and pick among the 3 Now Playing appearances.
- **App Settings & Accessibility:** Preferred Sound Source (`YT Music` vs `SoundCloud`), Offline Mode, Video Mode, Gapless Playback, Cellular Data Saver, Auto-Cache Covers, Haptics, **Tactile UI Sounds** (synthesized natively in Kotlin!), and **Reduce Motion**.
- **Sleep Timer & About Larrbi:** Countdown timer that pauses playback automatically, plus app info & backend URL configuration (`LarrbiAppConfig`).
- **Creator Support ("Buy Me a Coffee"):** Dedicated page supporting international Buy Me a Coffee presets as well as Philippine direct donation channels (**GCash**, **Maya**, **Bank Transfer**) with ₱1+ validation and deterministic QR rendering.

- **UI:**
  - `lib/features/profile/profile_menu_sheet.dart` — `ProfileMenuSheet`, `SoundSourceSelector`, `ThemeModeSelector`, plus internal full-screen sub-pages (`_AppearancePage`, `_AppSettingsPage`, `_SleepTimerPage`, `_AboutLarrbiPage`, `_SoundEffectsConsolePage`, `_EditDisplayNameSheet`)
  - `lib/features/auth/auth_screen.dart` — `AuthScreen`, `AuthMode`
  - `lib/features/auth/widgets/auth_brand_artwork.dart` — `AuthSurfacePalette`, `AuthRibbonBackdrop`, `SocialProviderGlyph`
  - `lib/features/auth/widgets/auth_motion_hero.dart` — `AuthMotionHeroStage`, `AuthHeroLayout`, `AuthIntroSlideData`
  - `lib/features/profile/buy_me_a_coffee_page.dart` — `BuyMeACoffeePage`
  - `lib/shared/widgets/jigg_icon.dart` (animated duotone icons + `JiggFeedback` tactile sound trigger) & `lib/shared/widgets/larrbi_luxury_switch.dart`
- **State:**
  - `authProvider` (`AuthController` / `AuthState`), `authServiceProvider`, `appSettingsProvider` (`AppSettingsNotifier` / `AppSettingsState`), `themeModeProvider` (`ThemeModeNotifier`), `sleepTimerProvider` (`SleepTimerNotifier` / `SleepTimerState`), `appConfigProvider` (`AppConfigNotifier`), `buyMeACoffeeServiceProvider` in `lib/core/providers/larrbi_providers.dart`
- **Underlying Logic & Native Android:**
  - Auth stack: `lib/core/auth/larrbi_auth_service.dart`, `social_oauth_service.dart`, `auth_storage.dart`, `auth_crypto.dart`, `auth_models.dart`, `oauth_config.dart`
  - Theme & Physics: `lib/core/theme/larrbi_theme.dart` (`LarrbiTheme`, `LarrbiThemeTokens`, `LarrbiPalette`), `lib/core/theme/larrbi_scroll_behavior.dart`
  - Config: `lib/core/config/app_config.dart` (`LarrbiAppConfig`)
  - Support: `lib/core/support/buy_me_a_coffee_service.dart`, `lib/core/support/local_donation_channels.dart`
  - Native UI Sounds & Browser: `android/app/src/main/kotlin/com/larrbi/app/audio/LarrbiUiSoundPlayer.kt` (`com.larrbi.app/ui_sound`) & `MainActivity.kt` (`com.larrbi.app/share` → `openUrl`)

---

*(End of Chapters 1 & 2 — ready for your review before we write Chapter 3: File Encyclopedia and Chapter 4: Vibe-Coding Cheat Sheet!)*
