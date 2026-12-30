# Sound Lab Phase 3

## Scope and manual edits

The Android application owns the resolver, route observer and preset store for the lifetime of playback. Flutter sends the saved EQ settings through `com.larrbi.app/sound_lab_presets`. Media3 also receives a stable track ID with each tagged source. Preloading a paused standby player does not select its song. An active transition publishes a new plan through the same control executor and native crossfade path used by the other DSP edits. The UI can reconnect to the selected preset without resetting the players.

The order of selection is **song → specific device → output type → global**. A 200 ms quiet period coalesces device callbacks. A preferred output takes precedence over the platform media route. Remote playback uses the HDMI/Cast group. Bluetooth includes A2DP, BLE headset and BLE speaker. USB keys use vendor and product IDs plus a serial when accessible. Bluetooth uses the address with permission. A normalized name and remembered aliases allow reconnection when Android redacts an identifier. If Android hides the distinguishing identifiers of two identical devices, reliable per-unit matching is impossible. The resolver avoids reusing an ambiguous remembered address.

- `saveGlobalDefault` updates the fallback. Before the first narrower assignment, the current EQ is captured as the default if there is no saved default. The same fallback is captured on migration of legacy device assignments. The fallback is persisted separately from the device list exposed to Flutter.
- `assignCurrentEqToSong`, `assignCurrentEqToDevice` and `assignCurrentEqToOutputType` save snapshots and resume selection. Removing an assignment exposes the next match.
- EQ, tone and correction edits pin a draft while automatic rules exist. A route or track change cannot overwrite the draft. Saving a named copy to the library leaves that draft active. Reassign it, save a new default, or call `resumeAutoAssignment` to discard it and follow the current route. A preview temporarily overrides a draft. Cancel returns to the draft or the current automatic selection.
- The resolver overlays EQ, tone, limiter and correction parameters. It leaves live-track bypass, exclusive USB, DSD, ReplayGain and volume routing under playback control.

## Formats and correction

`SkiftEqCodec` reads APO channel scopes and legacy channel comments, enabled and disabled bands, preamp and all requested filter codes. The conversion uses [Equalizer APO's parser defaults](https://github.com/mirror/equalizerapo/blob/master/filters/BiQuadFilterFactory.cpp) and [corner-to-center conversion](https://github.com/mirror/equalizerapo/blob/master/filters/BiQuadFilter.cpp). With explicit slope, S = slope/12, A = 10^(gain/40) and Q = 1/√((A+1/A)(1/S−1)+2). The editor stores center frequencies and exports changed shelves as LSC/HSC. Unchanged APO transfers retain original comments and spelling. A notch defaults to Q 30. The parser rejects malformed or over-capacity input as a unit.

Skift EQ single objects and arrays retain original fields on unedited export, including colors, numeric precision, disabled states, channel masks and the graphic Q sentinel. `exportPresets` preserves the document shape. New exports use top-level preamp, leading tone bands 0 and 1, and type 2 for a standard peak. Legacy Larrbi exports with a synthetic preamp are recognized separately. Graphic layouts accept 5–32 bands. Left/right or disabled graphic entries are materialized as individual peaking filters for playback. Edited exports use the canonical schema and may lose vendor-specific extension fields. The tests use numeric data adapted from [published Skift EQ examples](https://github.com/jaakkopasanen/AutoEq/issues/888) and [AutoEq HD 650 measurements](https://github.com/jaakkopasanen/AutoEq/tree/master/results/oratory1990/over-ear/Sennheiser%20HD%20650). Direct imports into the proprietary Skift EQ app and acoustic comparisons were outside these tests.

AutoEQ search uses the existing offline catalog and the existing local cache and download paths. `previewAutoEq`, `cancelAutoEqPreview`, `applyAutoEqPreview` and `setAutoEqEnabled` work independently of the user EQ. The enabled correction bank has 64 slots and a dedicated offset. The user EQ retains its 64 slots, tone and preamp. `cloneAutoEqToUserBands` explicitly replaces the user bands and manual preamp with the profile and switches off the correction slot to avoid double application.

## Verification

| Check | Result |
| --- | --- |
| Targeted Flutter tests | 25 passed across preset interop, AutoEQ and Skift EQ features |
| Android unit tests | 77 passed, 0 skipped, 0 failures |
| Android debug build | Clean Kotlin compilation, ARM64 NDK build and normal debug APK assembly succeeded. Existing deprecation warnings remain. |
| 48 kHz native impulse, 1 kHz measurement | 64 user peaks at +0.125 dB each and 64 right-only corrections at −0.0625 dB each, with −3.75 and −6.125 dB preamps |
| Left channel | Expected −1.875 dB, measured −1.874999999999 dB |
| Right channel | Expected −5.875 dB, measured −5.874999999999 dB |
| Notch | Q 30 at 1 kHz, right-channel residual below 1e−9 linear |
| Allocation audit | 0 intercepted allocations across 49,356 guarded render calls, including the 128-section case and full-chain tests |
| Stability | 11,520,000 frames at 192 kHz, 0 nonfinite values, 0 subnormals |
| Device | Xiaomi 22101317C, Android 14, API 34 |

During the final isolated run, the first player's frame counter rose from 65,536 before detachment to 122,880 while detached and 158,720 after reattachment. Both live players accepted revision 7 and reported 4.488560829869806 dB at the first response sample with a 4.5 dB bass shelf. The same player and DSP instances survived reattachment. The staging regression passed 10,003 frames over 11,434 partial writes, float precision, fade, end-of-stream drain and PCM16 fallback. The probe checks the native playback and service path. It does not drive the Flutter widgets.

Dart analysis returned no issues on the 14 targeted application and test files. The four prior Flutter UI failures are excluded from these counts.

The Android instrumentation uses the isolated `com.larrbi.app.phase2probe` package, silent sources, controlled device descriptions and a song change. It checks persistence, permission fallback, draft protection, concurrent playback and reattachment. Bluetooth and USB bursts are simulated with a deterministic clock. Physical hot-plug cycles, remote Cast output, process-death recovery and an acoustic click test were not measured.

The USB fader test uses a fake bridge. The vinyl fader sends a drag to `onVolumeChanged` even when a separate hardware callback is supplied. The backend still handles hardware volume through `DacVolume.set`. The failure is at the Flutter fader boundary. No change was made to `BitPerfectBridge` or the four deferred Flutter UI tests.

## Reproduction

From `larrbi_app` run the following commands in PowerShell with the existing Android SDK and a connected ARM64 device.

```powershell
flutter test --no-pub --concurrency=1 test/eq_preset_interop_test.dart test/autoeq_calibration_test.dart test/skift_eq_features_test.dart
& "C:/Android/cmake/3.22.1/bin/cmake.exe" --build build/phase1-arm64 --target check_device
Set-Location android
.\gradlew.bat --offline :app:cleanCompileDebugKotlin :app:compileDebugKotlin :app:externalNativeBuildDebug :app:testDebugUnitTest :app:assembleDebug -Ptarget-platform=android-arm64 --max-workers=2
```

The standalone test command uses the configured build tree from Phase 1. The playback probe uses the separate `-Pphase2Probe` build described in the Phase 2 report. The regular application was left installed. Phase 4 remains pending approval.
