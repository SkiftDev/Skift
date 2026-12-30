# Sound Lab Phase 4

## What changed

The EQ page now renders 512 logarithmic samples per channel from the native double-precision signal path. The curve covers 20 Hz to 20 kHz, stops at Nyquist, and includes preamp, Tone, user EQ and AutoEQ. It follows live crossfades and Smooth Gains. The header distinguishes paused preview from playback and reports input, output and processing rates. Anti-cramping doubles rates up to 48 kHz.

The graph and limiter have separate repaint boundaries. A single 32 ms poll runs while the EQ route is visible and resumed. The native revision token avoids resending unchanged curves. An optional spectrum uses the same poll. Drag updates retain the last pending snapshot. The USB fader uses the hardware callback. Exclusive USB and DSD transport code was left unchanged.

The editor exposes graphic and parametric overlap, custom band layouts, Tone, preamp, spatial and mono controls, reverb, limiter, 16-bit dithering, AutoEQ preview and assignments. Android supports file and clipboard exchange in both formats and selection from multi-preset Skift EQ files.

## Verification

- All four deferred regressions passed. The focused run passed **123 of 123** tests in 13 files, including six new widget and channel tests. Coverage includes stereo curve coordinates, meter lifecycle, late replies, final drag delivery, editor switching and preset file actions.
- The Android 14 phone (22101317C, API 34) launched the app's MainActivity under a separate test package. The test used the real Flutter response card, MethodChannel, Media3 sink and JNI with a muted, locally synthesized 48 kHz PCM16 test signal. Both frames had 512 samples per channel and 48 spectrum bins. The displayed tier changed from Global to Manual. The test package was removed and the original app remained installed with its data intact.
- The device C++ suite passed **49,356 guarded render calls**. The full-chain audit intercepted **0 allocations** over 524,288 active and 65,536 post-reset frames. Maximum 512-point curve error across 44.1, 48 and 96 kHz and both modes was **3.19779758229 × 10⁻¹⁰ dB**.

| Mode | Processing | Expected near 1 kHz | Native reading | Held reduction | Overload |
| --- | ---: | ---: | ---: | ---: | --- |
| APO compatibility | 48 kHz | −3 dB | −3.00034426 dB | 0 dB | No |
| Anti-cramping | 96 kHz | +15 dB | +14.99965721 dB | 11.6753 dB | Yes |

Both cases used a +3 dB peak at 1 kHz. The preamp changed from −6 to +12 dB to trigger limiting. The graph reports the linear response before the limiter. Gain reduction is displayed separately.

## Build and analysis

- Clean Gradle build passed with `:app:clean :app:compileDebugKotlin :app:externalNativeBuildDebug :app:testDebugUnitTest :app:assembleDebug --no-build-cache`, targeting Android ARM64. All **77 JVM tests passed**, 0 skipped. Kotlin and Gradle emitted deprecation warnings including Media3 `flush()`.
- [ARM64 debug APK](../build/Larrbi-Sound-Lab-Phase-4-arm64-debug.apk) · `com.larrbi.app` · 102,788,106 bytes · APK v2 signature verified. SHA-256 `875fc935d6b9bac77c6afcfa16dab0026e0bfcf4f222d32d34d5f5dab03a9ca5`. This is a debug artifact. The phone ran the isolated test entry point. The normal APK was verified on the host.
- `flutter analyze --no-pub lib` found **0 issues**. Workspace analysis reported **90 errors and 4 warnings** in deep device linking, FLAC credits, free credit codes and YTM download/share tests. The vendored audio_service package contributed 156 informational lints.

## Remaining verification

The full Flutter gate remains open. The run recorded **579 passes, 46 failures and 1 incomplete test**. The last Home artwork worker stopped making progress in the local cover test and was stopped after two minutes. The run preceded the sixth new widget test and two playback fixes. The video prefetch case passed on rerun. The local-track spinner check also passed on rerun, then that combined test failed on the unrelated library cover SVG assertion.

Other failures involve account and appearance screens, player skins and artwork, library and Home screens, search, navigation, listening stats, Spotify, and removed credits APIs. Those fixes are outside the agreed scope. [Full test log](../build/phase4-tests.log) · [Focused run](../build/phase4-verified.log) · [Analyzer log](../build/phase4-analysis.log) · [Phone measurements](../build/phase4-probe-result.log)

For listening checks, drag a Q 8 peak during music, compare both modes at matched level, and listen for clicks during track changes, Bluetooth reconnection and USB route switches. Confirm hardware DAC volume and native DSD bypass on the actual DAC. Physical 120 Hz frame pacing and subjective listening quality were not measured.
