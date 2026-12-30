# Chapter 1: The Big Picture

Welcome to the **Larrbi Mobile** (`larrbi_app`) handbook.

If you open this repository for the first time, it can feel like walking into a recording studio full of glowing racks, cables, and screens. Don't worry — underneath all the visual polish, Larrbi follows a very clean, predictable blueprint.

Think of the entire app like a **modern DJ booth & mastering studio**:

- **The Touchscreens & Knobs (`lib/features/` and `lib/shared/`)** are the Flutter UI widgets the user taps, swipes, and scrolls.
- **The Mixing Desk Memory (`lib/core/providers/larrbi_providers.dart` + Riverpod controllers)** remembers *everything* currently happening — which song is playing, which tab is open, which audio effects are turned on, whether Offline Mode is active — and notifies only the exact parts of the screen that need to repaint.
- **The Music Couriers (`lib/core/network/direct_*.dart`)** fetch songs, lossless FLAC streams, live radio stations, and synced lyrics **directly from the phone to the internet** (with `LarrbiApiClient` talking to `Larrbi Web/api.php` only as an optional fallback).
- **The Custom Hardware Rack Inside Android (`android/app/src/main/kotlin/com/larrbi/app/` + our patched `packages/just_audio/`)** sits underneath Flutter and does the heavy real-time audio math: an 11-module studio DSP processor, a live 2048-point FFT spectrum analyzer, a hardware-accelerated Three.js WebGL2 3D visualizer, synthesized UI click sounds, and native folder/share dialogs.

---

## 1. How the App Starts Up (Boot Sequence)

When a user taps the Larrbi icon on their phone, **two worlds wake up in parallel**: the **Android native shell** (`MainActivity.kt`) and the **Flutter Dart app** (`lib/main.dart` → `lib/app.dart`).

### Step A: Android Native Boot (`MainActivity.kt`)
Before Flutter paints its first screen, Android launches `MainActivity` (`android/app/src/main/kotlin/com/larrbi/app/MainActivity.kt`), which extends `AudioServiceActivity` (from `audio_service`) so music keeps playing with lock-screen controls even when the app is minimized.

Inside `configureFlutterEngine()`, `MainActivity` plugs in five native superpowers:
1. **Real-Time Audio DSP Engine** — Calls `LarrbiDspEngine.attachToFlutterEngine(...)`. This registers a `MethodChannel` (`com.larrbi.app/sound_lab_dsp`) **and** plugs `LarrbiDspEngine` directly into our local patched copy of `just_audio` (`AudioPlayer.audioProcessorProvider = this`). Every time ExoPlayer plays audio, it routes raw PCM audio frames straight through Larrbi's Kotlin DSP processor!
2. **3D WebGL2 NCS Visualizer View** — Registers `NcsWebGlViewFactory` for platform view type `com.larrbi.app/ncs_webgl_view`, allowing Flutter to embed an offline Three.js WebGL2 canvas running inside a hardware-accelerated Android `WebView`.
3. **Local Folder Picker Channel** — Opens `com.larrbi.app/local_folder` (`pickDirectory`) to launch Android's Storage Access Framework folder picker for local music libraries.
4. **Native Share & Browser Channel** — Opens `com.larrbi.app/share` (`shareText`, `openUrl`) to open Android's system share sheet and external links (used for sharing songs and opening Buy Me a Coffee).
5. **Tactile UI Sound Synthesizer** — Opens `com.larrbi.app/ui_sound` (`play`) backed by `LarrbiUiSoundPlayer.kt`, which synthesizes crisp click/chime audio clips on the fly without interrupting your music's audio focus.

### Step B: Flutter Dart Boot (`lib/main.dart`)
Next, `main()` in `lib/main.dart` runs a fast pre-flight checklist *before* drawing a single pixel, so the app opens smoothly without jarring flashes:

1. **Engine & Memory Prep**
   - Calls `WidgetsFlutterBinding.ensureInitialized()` so plugins and storage are ready.
   - Expands Flutter's RAM image cache (`PaintingBinding.instance.imageCache`) to **350 images / 128 MB** so album covers stay warm in memory during fast scrolling.
   - Enables edge-to-edge full-screen mode (`SystemUiMode.edgeToEdge`) with transparent status and navigation bars.
2. **Pre-Loading Critical State (No Flicker on Frame 1)**
   - `LarrbiAudioHandler.init()` — boots the OS lock-screen & notification media controller (`audio_service`). Returns `null` safely on unsupported desktop/web platforms.
   - `OnboardingNotifier.loadSavedValue()` — checks `SharedPreferences` to see if the user already completed the 3-slide welcome intro.
   - `LarrbiAudioController.loadSavedLastPlayedTrack()` — loads the last song you listened to so the docked bottom Mini-Player appears immediately on Frame 1.
   - `LarrbiAuthService().hydrateSession()` — loads your saved login/OAuth session from encrypted storage (`SecureAuthStorage`) and silently refreshes an expired Spotify PKCE token if a refresh token exists.
3. **Launching the App Tree (`runApp`)**
   - Wraps `LarrbiApp` in a Riverpod `ProviderScope`, injecting those pre-loaded values via `overrides` (`audioHandlerProvider`, `initialLastPlayedTrackProvider`, `onboardingCompletedProvider`, `authServiceProvider`, `authProvider`).

### Step C: Root App Shell & First Screen (`lib/app.dart`)
`LarrbiApp` (`lib/app.dart`) is the top-level widget. Here is what it does:
- **Pre-builds 6 Theme Variants** once in memory using `LarrbiTheme.light()` and `LarrbiTheme.dark()` across combinations of `minimal` and `amoled` settings.
- **First-Launch Permissions**: On the very first frame (`addPostFrameCallback`), it triggers `AppStartupPermissionsService.requestOnFirstLaunch()` (via `startupPermissionsServiceProvider`) to ask for Notification permission and Local Audio/Storage permission once.
- **Intro vs. Main App Gate**: Watches `onboardingCompletedProvider` and uses an `AnimatedSwitcher` to show either:
  - `LarrbiIntroScreen` (`lib/features/onboarding/intro_screen.dart`) for first-time users, OR
  - `MobileShell` (`lib/features/shell/mobile_shell.dart`) for returning users.

> **Developer Bonus Entrypoints:**
> - `lib/main_preview.dart` is a separate `main()` entrypoint that wraps `LarrbiApp(useDevicePreview: true)` inside `device_preview` so you can preview the app live inside iPhone / Pixel / Galaxy frames on desktop or browser during development.
> - `lib/previews.dart` holds standalone widget previews for UI components.

---

## 2. How Navigation Works (Important Reality Check)

If you glance at `pubspec.yaml`, you will see `go_router` listed as a dependency — **however, the codebase does not actually use `go_router` anywhere in `lib/`.**

Instead, navigation in Larrbi is intentionally simple and direct:

1. **Four Permanent Bottom Tabs inside `MobileShell`** (`lib/features/shell/mobile_shell.dart`):
   - Controlled by a single Riverpod integer: `activeTabProvider` (`0`..`3`).
   - Uses a **lazy-mounted `IndexedStack`**: tabs aren't even built until you tap them for the first time (`_mountedTabs`), and off-screen tabs have their animations paused with `TickerMode(enabled: active)` so hidden screens never waste CPU or battery.
   - The 4 tabs are:
     | Index | Visible Tab Label | Screen Widget | Folder |
     | :---: | :--- | :--- | :--- |
     | `0` | **Home** | `PulseScreen` | `lib/features/pulse/` |
     | `1` | **Library** | `ExploreScreen` | `lib/features/explore/` *(legacy folder name!)* |
     | `2` | **Radio** | `TunerScreen` | `lib/features/tuner/` |
     | `3` | **Lab** | `DeckScreen` | `lib/features/deck/` |
2. **Docked Mini-Player Always Rides Above the Bottom Bar**:
   - Whenever `audioControllerProvider` has a `currentTrack`, `MobileShell` shows `_YtMusicGlassMiniPlayer` right above `_FullWidthBottomBar`.
   - Tapping the Mini-Player opens `NowPlayingSheet.show(context)`.
3. **Overlays, Full-Screen Pages & Bottom Sheets**:
   - Everything outside those 4 tabs opens using standard Flutter `Navigator.push` (`PageRouteBuilder`) or modal bottom sheets — for example:
     - `NowPlayingSheet.show(context)` (full-screen slide-up player)
     - `YtmSearchScreen.open(context)` (search screen launched from the Home header)
     - `ProfileMenuSheet` (account, settings, appearance, sleep timer, about)
     - `AuthScreen.show(context)` (Sign In / Sign Up / OAuth)
     - `NcsVisualizerScreen.show(context)` (full-screen 3D WebGL2 visualizer)
     - `BuyMeACoffeePage` (creator support & PH direct donations)

---

## 3. Overall Folder Structure

Think of `larrbi_app/` as having **four neighborhoods**: `lib/` (the Flutter app), `android/` (native Kotlin engines), `packages/` (patched third-party plugin), and `assets/` (bundled data & visuals).

```text
larrbi_app/
├── pubspec.yaml                       # Dependencies, assets, and `dependency_overrides` for local `just_audio`
├── lib/
│   ├── main.dart                      # Real app startup (preloads audio handler, auth, onboarding, last track)
│   ├── main_preview.dart              # Multi-device IDE preview startup (DevicePreview wrapper)
│   ├── app.dart                       # Root MaterialApp, 6 theme variants, startup permissions, Intro vs Shell gate
│   ├── previews.dart                  # Standalone widget preview showcase
│   │
│   ├── core/                          # THE ENGINE ROOM (state, networking, audio, video, storage, models)
│   │   ├── audio/                     # Playback controller, lockscreen handler, DSP bridge, AutoEQ, track prefetch cache
│   │   ├── auth/                      # Local encrypted auth vault, PBKDF2 crypto, Google/Facebook/Spotify OAuth 2.0
│   │   ├── config/                    # Build-time (`--dart-define`) & runtime URLs/keys (LarrbiAppConfig)
│   │   ├── data/                      # Stub note (`demo_catalog.dart` — demo mode intentionally removed)
│   │   ├── downloads/                 # Permanent offline track downloader & file registry
│   │   ├── local/                     # On-device folder scanner, ID3/filename parser, private cover art cache
│   │   ├── models/                    # Immutable data blueprints (MediaTrack, AudioFxState, LyricsDocument, etc.)
│   │   ├── network/                   # Direct clients (YTM, SoundCloud, Lossless FLAC, Radio, Lyrics) + optional LarrbiApiClient
│   │   ├── permissions/               # One-time first-launch Notification & Storage permission requester
│   │   ├── providers/                 # Central Riverpod state hub (`larrbi_providers.dart` — ~45 providers)
│   │   ├── share/                     # Share track links via native Android share sheet or clipboard fallback
│   │   ├── spotify/                   # Spotify OAuth playlist sync + public Spotify playlist link importer
│   │   ├── support/                   # Buy Me a Coffee & PH local donation (GCash / Maya / Bank) helpers
│   │   ├── taste/                     # Listening history tracker & personalized taste profiler
│   │   ├── theme/                     # Design tokens (`LarrbiTheme`), cover-art color extraction, smooth scroll physics
│   │   └── video/                     # YT Music Song|Video controller & local loopback HTTP disk-caching proxy
│   │
│   ├── features/                      # THE SCREENS (organized by user feature)
│   │   ├── auth/                      # Sign In / Sign Up / OAuth screen + animated 3D hero & ribbon backdrop
│   │   ├── deck/                      # "Lab" tab: 11-module DAW Sound Lab console, rotary knobs, OLED DSP scopes
│   │   ├── explore/                   # "Library" tab: Liked, Downloads, YT, SC, Device Files, Radio, Playlists + Spotify sync
│   │   ├── onboarding/                # 3-slide first-launch welcome experience (`LarrbiIntroScreen`)
│   │   ├── player/                    # Full-screen Now Playing sheet + Classic, Vinyl Deck, Immersive Glass, Video, Lyrics, Artwork Studio, FX, Quality
│   │   ├── profile/                   # Account & Settings menu hub (Appearance, Settings, Sleep Timer, About) + Buy Me a Coffee page
│   │   ├── pulse/                     # "Home" tab: Speed Dial, editorial shelves, genre chips, SoundCloud cuts, offline home
│   │   ├── search/                    # Standalone YT Music / SoundCloud search with instant autocomplete & category tabs
│   │   ├── shell/                     # Root `MobileShell` (4-tab IndexedStack + docked Mini-Player + bottom bar)
│   │   ├── tuner/                     # "Radio" tab: Live Radio directory, interactive Hexbin world map, custom streams
│   │   └── visualizer/                # Real-time 3D WebGL2 NCS visualizer (embedded stage, full-screen stage, settings sheet)
│   │
│   └── shared/widgets/                # Reusable UI building blocks (icons, SVGs, artwork loader, switches, skeletons, marquee, download/share pills)
│
├── android/app/src/main/kotlin/com/larrbi/app/
│   ├── MainActivity.kt                # Registers DSP engine, WebGL2 view factory, and 3 MethodChannels
│   ├── audio/LarrbiUiSoundPlayer.kt   # Real-time PCM synthesizer for tactile UI clicks & chimes
│   ├── dsp/                           # Real-time 32-bit float Kotlin audio DSP (`LarrbiDspEngine`, `LarrbiDspCore`, `LarrbiDspParams`)
│   └── visualizer/                    # Zero-permission PCM FFT tap (`LarrbiAudioFftTap`) + WebGL2 WebView host (`NcsWebGlView`)
│
├── packages/just_audio/               # LOCAL PATCHED FORK of `just_audio` exposing `AudioPlayer.audioProcessorProvider`
├── assets/                            # Bundled AutoEQ database (`.json.gz`), Three.js WebGL2 visualizer JS/HTML, SVGs, 3D PNGs
├── docs/                              # Documentation (IDE preview setup, PWA removal checklist, and this handbook!)
└── test/                              # 25+ automated Flutter unit & widget tests (plus Kotlin JVM DSP unit tests in `android/app/src/test/`)
```

### Why Is `packages/just_audio/` Inside the Repo?
Look at `pubspec.yaml` lines 54–56:
```yaml
dependency_overrides:
  just_audio:
    path: packages/just_audio
```
Normally, Flutter's `just_audio` plugin doesn't let an app insert custom native C++/Kotlin audio effects into Android's Media3 ExoPlayer audio chain. Larrbi includes a lightly patched local copy of `just_audio` (`packages/just_audio/android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java`) that adds one static hook: `AudioPlayer.AudioProcessorProvider`. That single hook lets `LarrbiDspEngine.kt` intercept every frame of music before it hits the speaker — powering both the **11-module Sound Lab DSP** and the **zero-permission NCS 3D visualizer**.

---

## 4. How Data Flows Through Larrbi

### Flow A: From User Tap → Music Stream → Native DSP → Speakers & Screen

Here is what happens the moment a user taps a song card on the Home screen:

```text
  [1. USER TAP ON SCREEN]
  PulseScreen / YtmSearchScreen / ExploreScreen
        │  calls ref.read(audioControllerProvider.notifier).playTrack(track)
        ▼
  [2. RIVERPOD AUDIO CONTROLLER]
  LarrbiAudioController (lib/core/audio/larrbi_audio_controller.dart)
        │
        ├──► Checks downloaded files first (MusicDownloadController)
        ├──► Checks local disk prefetch cache (NextTrackAudioCache)
        ├──► Resolves stream URL on-device via Direct Clients:
        │      • DirectYtMusicClient        (YouTube Music audio/video)
        │      • DirectSoundCloudClient     (SoundCloud streams)
        │      • DirectLosslessProvidersClient (Monochrome/Tidal/Qobuz/Kuwo FLAC, JioSaavn 320k)
        │      • DirectRadioClient          (Radio Browser / .pls / .m3u unwrap)
        │      • LarrbiApiClient            (optional Larrbi Web api.php fallback)
        │
        ├──► Side effects fired in parallel (via `larrbi_providers.dart`):
        │      • ListeningTasteNotifier.recordPlay(track)  -> updates personalization
        │      • DirectLyricsClient.fetchLyricsForTrack()  -> prefetches synced lyrics
        │      • LarrbiVideoController.onTrackChanged()    -> checks for YT Music video
        ▼
  [3. PLAYBACK ENGINE + PATCHED JUST_AUDIO]
  just_audio (Dart) ──► AudioPlayer.java (patched) ──► Media3 ExoPlayer (Android)
                                                            │
                                                            ▼
  [4. CUSTOM NATIVE KOTLIN DSP & FFT TAP]
  LarrbiDspEngine.kt ──► LarrbiDspCore.kt (32-bit float stereo, 11 FX modules + Volume Maximizer)
        │                                   │
        │ (Audio output)                    │ (Copies post-FX stereo PCM)
        ▼                                   ▼
  Phone Speakers / Headphones        LarrbiAudioFftTap.kt (2048-pt Blackman FFT)
  (+ dedicated Pause-Tail AudioTrack        │  Base64 1536-byte frame pulled by JS
   so Reverb/Delay rings out on pause!)     ▼
                                     NcsWebGlView.kt (Android WebView + Three.js WebGL2)
                                            │
  [5. STATE FLOWS BACK TO THE SCREEN]       ▼
  LarrbiAudioController updates:     60–120 FPS 3D Visualizer Canvas
   • PlaybackState (Riverpod) ──► Mini-Player, Now Playing Sheet, Playing Bars, Queue
   • positionListenable       ──► Progress bar, Scrubber, Synced Lyrics (60fps without rebuilding the whole app!)
   • LarrbiAudioHandler       ──► Android Notification Shade, Lock Screen & Bluetooth buttons
```

> **Performance Secret Worth Knowing:**
> Notice how `positionListenable` is separated from Riverpod's `PlaybackState`! Because the song's playback timer ticks dozens of times per second, only tiny widgets like the scrubber bar, progress filament, and lyrics highlighter listen to `audioCtrl.positionListenable`. That prevents the entire Home screen or Mini-Player from rebuilding every frame.

---

### Flow B: Turning a Knob in Sound Lab (Real-Time Audio Effects)

When a user drags the **Reverb** knob, taps the **Slowed + Reverb** Vibe Macro, or picks a headphone profile from the **6,290-model AutoEQ** database:

```text
  DeckScreen ("Lab" tab) or FxConsolePanel (Now Playing FX drawer)
        │  calls ref.read(audioFxProvider.notifier).setReverbWet(...) / applyVibeMacro(...)
        ▼
  AudioFxNotifier (lib/core/providers/larrbi_providers.dart)
        │  • Updates immutable AudioFxState
        │  • Persists settings to SharedPreferences
        │  • Calls LarrbiAudioController to sync Speed/Pitch on just_audio
        │  • Calls LarrbiSoundLabDsp.updateParams(fx, isLiveTrack: ...)
        ▼
  MethodChannel: "com.larrbi.app/sound_lab_dsp"
        ▼
  LarrbiDspEngine.kt ──► LarrbiDspParams.fromMap(...) ──► LarrbiDspCore.updateParams(...)
        │
        ▼
  Next audio buffer processed on ExoPlayer's audio thread has the new EQ / Reverb / 8D / Delay immediately!
  (And if it's Live Radio, `liveBroadcastBypass: true` automatically locks pure 1.0x uncolored audio.)
```

---

### Flow C: Where Data Is Stored On-Device

Larrbi is built to work cleanly offline and remember everything across restarts. It splits local storage into three clear buckets:

| Storage Bucket | Technology | What Lives There |
| :--- | :--- | :--- |
| **Simple Preferences & Small JSON** | `SharedPreferences` | Theme mode, `AppSettingsState`, onboarding flag, last played track, listening taste history, liked track IDs, recent searches, Sound Lab FX settings & custom presets, Artwork Studio choices, NCS visualizer settings, saved radio stations, downloaded track index, linked local folders, cached Spotify playlists |
| **Sensitive Credentials & Tokens** | `FlutterSecureStorage` (`SecureAuthStorage`) | Local email/password accounts (salted PBKDF2-HMAC-SHA256 hashes — never plaintext!) and active `AuthSession` / OAuth access & refresh tokens |
| **Binary Media & Cache Files** | App Files / Cache Directories (`path_provider`) | Permanently downloaded songs (`MusicDownloadController`), privately cached local track covers (`PrivateCoverVault`), next-track gapless audio cache (`NextTrackAudioCache`), L2 lyrics disk cache (`DirectLyricsClient`), and video byte-range disk cache (`LarrbiVideoCacheProxy`) |

---

## 5. The Five Native Android Bridges at a Glance

Whenever Flutter needs something Dart alone cannot do, it talks to Android over one of these exact bridges wired in `android/app/src/main/kotlin/com/larrbi/app/MainActivity.kt`:

| Channel / View ID | Dart Caller | Kotlin Handler | Plain-English Job |
| :--- | :--- | :--- | :--- |
| `com.larrbi.app/sound_lab_dsp` | `lib/core/audio/larrbi_sound_lab_dsp.dart` | `dsp/LarrbiDspEngine.kt` | Sends 11-module FX parameters, controls pause-tail reverb drain, clears DSP buffers, reads live gain-reduction telemetry |
| `com.larrbi.app/ncs_webgl_view` | `lib/features/visualizer/ncs_visualizer_widget.dart` | `visualizer/NcsWebGlView.kt` | Embeds an Android WebView running bundled `assets/ncs_webgl/ncs-visualizer.js` fed by `LarrbiAudioFftTap.kt` |
| `com.larrbi.app/local_folder` | `lib/core/local/local_library_controller.dart` | `MainActivity.kt` (`pickDirectory`) | Opens Android's folder picker so the user can link local music folders |
| `com.larrbi.app/share` | `lib/core/share/music_share_service.dart` & `lib/core/support/buy_me_a_coffee_service.dart` | `MainActivity.kt` (`shareText`, `openUrl`) | Opens Android's native share sheet or launches external browser URLs |
| `com.larrbi.app/ui_sound` | `lib/shared/widgets/jigg_icon.dart` | `audio/LarrbiUiSoundPlayer.kt` | Plays synthesized tactile micro-clicks and chimes (`tap`, `toggle_off`, `enable`) |

---

Ready to see how every button and screen on the app maps to exact files? Continue to **[Chapter 2: Feature Map](02-feature-map.md)**.
