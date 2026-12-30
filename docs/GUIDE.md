# Skift guide

[Back to Skift](../README.md)

## Music tweaks

Open **Appearance → Music tweaks**, or search for **Music tweaks** in App Settings. These preferences stay on this device.

- **Names** lets you choose the case of song titles and artist names independently. Tap the swap arrows to reverse the pair. Clean up video titles hides common trailing video labels. The original metadata stays available for tag editing, searching and scrobbling.
- **App icon** queues a launcher change for the next cold start on Android and iOS. Fully close Skift and reopen it. Returning from the background does not apply the change. Select the current icon to cancel, or choose Original to restore the black icon. Some launchers cache icons.
- **Lock screen** controls the details and artwork sent to system media controls, including Bluetooth displays and the system queue. Hide details replaces the track information with a generic label. This setting leaves the home widget and listening history alone. The operating system determines which buttons it shows.
- **Covers** changes the shape and color of small track thumbnails. Large covers and custom player frames keep their own styling.

Open **Now Playing → More → Listening screen** to use the clock, playback controls and optional touch lock. Tap the padlock to hide the controls. Hold **Hold to unlock** to bring them back. This guards against accidental touches inside Skift. It does not unlock your phone or replace its security settings.

## Waveform & cues

Open **Now Playing → More → Waveform & cues**. In Immersive Glass you can also hold the waveform to open it. Taller bars show louder passages. The colors show the balance of bass, mids and highs.

Preview the screen with a synthetic test signal in [dark mode](waveform-dark.png) or [light mode with larger text](waveform-light.png).

Tap or drag to seek. Pinch or use the zoom buttons to magnify the timeline up to 16×. Move the slider to look around without seeking. Tap the zoom level to reset or the target button to center on playback.

Tap **Add** to save the current time and an optional name. Tap a saved cue to jump back or use its menu to rename or delete it. Cues stay on this device for the current account and clear on sign-out.

Analysis runs on the device for readable local files and completed audio caches. Skift keeps up to 128 compact overviews in temporary storage. Private listening skips that cache. Uncached streams, unsupported formats, tracks longer than two hours and scans that time out keep a plain seek bar and cue controls. Live radio skips this view.

## DJ Automix

In **Playback & Transitions**, turn on **DJ Automix** to choose a mixing style. Turning it off leaves the Crossfade slider and Gapless playback settings intact.

- **Adaptive** uses the crossfade setting as a starting point. With the slider off, it aims for eight seconds for compatible beats and 4.5 seconds for other analyzed pairs.
- **Smooth** blends at the original tempo for up to six seconds.
- **DJ Club** aims for nine seconds and allows tempo adjustments up to 5.5%. Adaptive and Extended Mix use a 3.5% limit.
- **Radio** aims for a short 2.2-second transition at the original tempo.
- **Extended Mix** allows up to 12 seconds.

On Android and iOS, Automix reads up to 16 seconds from the end and beginning of accessible local or cached files. Analysis runs on the device. It estimates beat spacing, phase, quiet passages, pitch classes and energy in the bass and vocal ranges. Strong midrange in both tracks can shorten the blend, including for instrumental tracks. Timing and key estimates can be inaccurate. Android also attenuates overlapping bass on compatible beat-matched tracks through the Sound Lab processor.

Automix keeps the queue order. Temporary speed adjustments return to normal as the transition ends. When analysis is unavailable, including for uncached streams, it uses the original equal-power fade if the next track is ready. Bit-perfect output, live radio and repeat-one skip the DJ mix.

## Offline check

Open a playlist in **Library** and tap **Check offline access**. On an imported playlist, clear the search filter first to check every song.

- **Ready** includes accessible local files and downloads linked by track or video ID. The check opens files without playing them. It cannot confirm a complete decode or guarantee continued access to a storage provider.
- **Review** lets you compare possible local versions. Bulk acceptance is available for multiple songs with one candidate each, matching title and artist, durations within three seconds and no conflicting album names. Use **Ready** to undo a choice.
- **Missing** lets you search the device library and downloads for a replacement. After linking or rescanning a folder, refresh the check to start over.

**Save offline copy** rechecks the selected files and creates a separate playlist in the original order, including repeats. It skips unresolved entries and leaves the source playlist alone. The copy references existing files, so moving or deleting those files affects playback.

## Listening journal

Open **Library → Listening journal** to revisit recent plays grouped by day. Search by song, artist, note or date (YYYY-MM-DD). Tap a play to add a mood or a note. Use the play button to replay an available track. The journal uses the latest 600 tracked plays and keeps annotated entries when older plays leave that list. Private listening and live radio create no new entries.

Notes and moods stay on this device. You can remove them from an entry, reset listening stats to erase the journal, or sign out. Notes and moods do not influence recommendations.

## Lyric tools

Open **Now Playing → More → Lyric tools** or use the search icon in the lyrics view. Search plain or synced lines, translations and romanized readings where available. Bookmarks are specific to the song and lyric version. They store line identifiers on the device and clear on sign-out.

Tap a timed line to seek. To practice a section, tap the repeat icon beside its first line, then tap the last line or the same line to repeat it. Press Play if paused. Choose **End loop** to continue normally. Leaving the page, backgrounding the app or changing songs ends the loop. Timing depends on the lyric timestamps and playback source.

## Personalize your sound

Open **Sound Lab → Personalize your sound** while music is playing. Pick a goal, listen to two rounds and choose a version each time. Blind comparison randomizes the labels. A switches to B after six seconds of continuous playback. Tap either side for an immediate switch. Studio mode adds a strength slider and estimated level difference. You can also review the curve without playback.

On Android, the assistant estimates a level match using a short, in-memory sample of the current track’s spectrum when available. It falls back to a frequency-weighted estimate. The saved preamp accounts for EQ peaks on both channels. The clipping monitor distinguishes limiter activity from samples above full scale before final output protection. The estimates cannot predict every transient or the loudness at your ears.

Saving creates a named preset. Automatic assignment is offered on supported outputs and is off by default when it would replace a device rule. Song rules still take priority. Closing the assistant cancels the preview.

## Discovery

**Adaptive recommendations** is on by default. It uses up to 30 days of tracked plays to adjust Home and autoplay, with extra weight for the past week and the current time of day. Listening for 45 seconds or 60% of a track of at least 15 seconds counts toward artist preferences. Repeated tracks from the last day and frequently skipped songs move down. Explicit feedback takes priority. Turn this adjustment off in **Discovery controls**. It pauses during private listening or when listening statistics are disabled.

Open **Library → Smart playlists** for seven automatically updated playlists. Create a named list by choosing a rule and optionally filtering by artist or offline availability. Fresh finds uses likes and downloads from the last 30 days. On repeat requires listening to at least 90% of a song twice in seven days. Late-night rotation counts listens of at least 10 seconds between 10 PM and 4 AM local time.

Open **Discovery controls** from a song menu, Up Next or the slider icon on Smart playlists. Choose more or less like a track, exclude it from your taste profile, hide an artist, or change the mix of familiar and new artists. **Why am I hearing this?** explains Skift’s local ranking signals. Manual searches and queues stay available. Saved rules and feedback stay on this device and clear on sign-out.

**Private listening** pauses history, statistics, listening-based taste updates, scrobbling and queue saves until turned off or the app restarts. Streaming services still receive playback requests. Start a new queue or load a session after leaving private mode to resume saving. Explicit likes and feedback still count.

## Listening sessions

Open **Listening sessions** from Library or Up Next to save, switch, rename or delete a queue. Skift remembers the track, position, queue order, shuffle, repeat, playback source, speed and audio preset. Sessions load paused. Changes follow the active session until you start a new queue, which uses **Last queue**.

Progress is saved every 10 seconds during playback and when you pause, seek or leave the app. Sessions stay on this device and are cleared on sign-out. Live radio is excluded and missing local files are skipped.

## Architecture

- **`lib/core/config/app_config.dart`** — Build-time (`--dart-define`) and runtime base URL, Demo Mode toggle, API key, and Device UID config.
- **`lib/core/theme/skift_theme.dart`** — Dual-mode mobile design system (`SkiftTheme.dark()` & `SkiftTheme.light()`).
- **`lib/core/network/skift_endpoints.dart` & `skift_api_client.dart`** — Typed Dio client mapped directly to verified `Skift Web/api.php` endpoints (`ytm_home`, `ytm_search`, `yt_stream`, `sc_discover`, `sc_search`, `sc_stream`, `radio_stations`, `radio_search`, `radio_stream`, `lyrics_get`, `autoeq_catalog`, `bootstrap`, `ai_status`, `user_register`).
- **`lib/core/audio/skift_audio_controller.dart`** — `just_audio` + `audio_session` playback engine with real-time Speed/Pitch control and virtual deck clock in IDE Preview Demo Mode.
- **`lib/features/`**:
  - `pulse/` — Editorial Home feed, Quick Vibe rail, YouTube Music shelves, SoundCloud cuts, Vault tracks.
  - `explore/` — Library, including device files and downloads.
  - `search/` — All sources searches device files, downloads, YouTube Music and SoundCloud. Choose a source before typing to limit the search. Radio has its own station search.
  - `tuner/` — Global Live Radio tuner with receiver dial card, country pills (PH default), and genre filters.
  - `deck/` — Sound Lab console summary, Skift Web backend settings, live `api.php` connection tester.
  - `player/` — Full-screen modal Now Playing sheet (`DECK` · `LYRICS` · `FX LAB`), `WaveformScrubber`, `LyricsStage`, `FxConsolePanel`.
- **`lib/main_preview.dart`** — Multi-device real-time IDE preview harness (`device_preview`).

## Docs

- **Real-time IDE Preview & SDK Setup:** [`docs/IDE_REALTIME_PREVIEW.md`](IDE_REALTIME_PREVIEW.md)
- **Deferred Web PWA Removal Plan:** [`docs/PWA_REMOVAL_CHECKLIST.md`](PWA_REMOVAL_CHECKLIST.md)
