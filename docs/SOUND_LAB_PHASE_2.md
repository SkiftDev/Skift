# Sound Lab Phase 2

## Playback path

The Android application installs the processor provider and routing wrapper before the first player is created. The pinned local audio_service plugin calls the application's host factory on service creation. The host keeps native players available across Flutter plugin detach, rebinds their method and event channels on init, and releases unclaimed players at service destruction. A regular UI detach leaves the cached audio_service engine running. Explicit player disposal still stops playback. Service destruction, OS process death and explicitly loading replacement media are separate events from a UI detach.

Only the ordinary PCM branch of BitPerfectRoutingSink is wrapped. Exclusive USB and DSD retain their own sinks. Audio offload is disabled through the player preferences and sink support queries. The wrapper receives decoder buffers before Media3 can reduce them to 16 bits. It converts high-resolution PCM to stereo float for a float-capable delegate. PCM16 is used for low-resolution sources or a delegate without direct float support. TPDF and optional first-order error feedback are confined to integer 16-bit output. The pre-existing optional binaural renderer has a float interface upstream of the double-precision chain.

In the C++ sound_lab directory, Stream decodes PCM into planar doubles and Engine applies the preamp, RBJ shelves, correction and user EQ. APO is the default. Anti-cramping doubles the EQ processing rate through 48 kHz. Above 48 kHz it uses the input rate. The response query uses the active filter coefficients and conversion response. It returns the left and right dB arrays consecutively on a 20 Hz to 20 kHz log grid. Smooth Gains is signal dependent, so the static curve describes the unattenuated linear filter response. Dynamic gain reduction is separate.

EffectsRack keeps creative processing, width, side-channel high-pass filtering, pan, mono, the eight-line feedback delay network, compression and limiting in double precision. The limiter uses a 64-tap windowed sinc detector at 4× with 16× refinement around steep edges. Both channels use the same gain. A rolling 35 ms minimum, two moving averages and a depth-dependent 55–240 ms release govern the envelope. The limiter reserves a small margin for interpolation and integer rounding at both ceiling settings. At 48 kHz the limiter accounts for 210 frames and the EQ alignment buffer adds 96. The wrapper skips that initial delay, retains staged output on partial writes, and drains exactly the pending delay at EOS or a gapless format switch. A reset clears the histories and applies a 5 ms fade-in.

A single control executor broadcasts each version to all registered processors. The render callback reads prebuilt plans. The gain and overload meter uses atomically published 1 ms bins, the estimated queue depth from the sink position and a 150 ms window. MethodChannel telemetry caches snapshots for 34 ms. Analysis uses a bounded single-producer, single-consumer staging queue. An overloaded analysis worker can drop a block without blocking playback.

## ARM64 verification

The Xiaomi 22101317C ran the standalone Android NDK test binary. These are internal digital measurements. They do not include DAC noise, hardware volume, vendor effects or speaker response.

| Check | Measured result |
| --- | --- |
| Bass 90 Hz +12 dB, treble 10 kHz +9 dB, 131072-point impulse FFT at 44.1 kHz | 2.06323846896e-11 dB maximum absolute error |
| Same shelves at 48 kHz | 1.02886588138e-11 dB |
| Same shelves at 96 kHz | 6.56470433569e-11 dB |
| Largest FFT versus native curve error across those rates | 6.18864959279e-11 dB |
| Smooth Gains with +18 dB bass and +6 dB peak at 40 Hz | −19.195920 dB steady peak change |
| Full-scale 40 Hz, +18 dB bass and +6 dB preamp, −0.1 dB ceiling | −0.135890173 dBFS sample peak, −0.135888927 dBTP reconstructed, 22.9847 dB reduction |
| Stereo link, right input one eighth of left | 6.93889e-17 maximum absolute ratio residual |
| Coherent THD at 48 kHz | 3.782848122e-10% over the second full second, harmonics 2 through 599 |
| Held reduction 100 / 200 / 400 / 800 ms after switching to silence | 22.9847 / 19.9940 / 1.3852 / 0.0013 dB |
| Recovery with meter hold | First reading below 0.1 dB at 560 ms, 0.00000 dB at 2 s |
| 0 dB ceiling, 2 dB soft knee, 12 kHz intersample burst and impulse | −0.03587784 dBTP |
| 17.5, 21.2, 22.5 and 23.5 kHz bursts, four starting phases each | −0.13589017 dBTP worst case |
| M/S width 2, linear balance +0.5, mono on input (0.6, 0.2) | (0.8, 0), (0.3, 0.2), (0.4, 0.4) respectively, within 1e-12 |
| Constant-power center | −3.0103000 dB |
| Side channel with 120 Hz bass centering | −24.745595 dB at 30 Hz, −0.150504 dB at 3 kHz |
| Studio / Hall / Auditorium, final second of 8 s impulse test | −420.374 / −420.943 / −420.862 dBFS RMS, no nonfinite or subnormal tail samples |
| TPDF silence and linearity over 1048576 frames | −96.317026 dBFS RMS, 0.25 LSB input averaged 0.2499380 LSB, cross moment −0.000515 LSB² |
| 192 kHz Q 10 stability rerun, 60 s | 11520000 frames, 0 nonfinite, 0 subnormal, final RMS −1051.4543 dBFS |

True peak was checked separately by 16-phase, 64-sample windowed sinc reconstruction. The first detector overshot on burst edges. A longer interpolation window and a rolling minimum fixed the observed overshoot. The measured ceiling applies to the tested signals. The extremely low coherent THD is a numerical result for a periodic signal with settled constant gain.

## Allocation audit

The allocation guard traps ordinary, array and aligned C++ allocation and deallocation, plus linked calls to malloc, calloc, realloc and posix_memalign. Positive controls exercised the traps. The audit covers native rendering, PCM conversion, oversampling, 64 EQ bands, shelves, Smooth Gains, stereo processing, mono transitions, creative effects, FDN, compression, limiter, dither, parameter transitions and reset. Configuration, control-side plan compilation, the Android framework, Flutter and asynchronous analysis are outside the guard.

On the device there were **zero intercepted allocations** in 524288 active frames across 512 PCM calls, followed by 65536 silent frames after resetting the full history. The post-reset output was exactly zero with synthetic crackle disabled. Latency-compensated steady bypass reproduced 16-, 24- and 32-bit integer PCM in both byte orders and float32 PCM byte for byte. The full standalone suite also completed 48588 guarded main-thread render calls.

## Media3 and service verification

The isolated Android instrumentation package bound the real AudioService. It used a Flutter engine with the just_audio plugin and two silent ExoPlayers. The test removed the plugin, changed the parameters, registered a new plugin and checked that the original player and native processor survived. It then unbound the service and checked that the processor was released. This exercises the plugin lifecycle without starting the Dart UI.

| Device check | Observation |
| --- | --- |
| Rendered frames before detach, during detach and after rebind | 81920 → 118784 → 160768 |
| 20 Hz curve after a +4.5 dB bass edit during detach | Both active players reported +4.488560829869806 dB at revision 1 |
| Backpressure using a delegate accepting at most seven bytes per call | 10003 input frames delivered once over 11434 writes, with retained buffer identity and timestamp |
| High-resolution output | One 24-bit LSB survived in float output, including the final drained frame. A delegate rejecting float negotiated PCM16 |
| Lifecycle | Initial fade, discontinuity, flush, reset, EOS drain, service release and rebind checks passed |

The normal application was left installed and untouched. The temporary test package was removed. The device test establishes frame progression and native state continuity. It does not measure acoustic output, USB hardware or process-death recovery.

The additional Flutter run covered Sound Lab, playback services, crossfading, bit-perfect controls and Skift EQ EQ features. 31 tests passed and four failed. The two label assertions expected `REFERENCE 1:1` and `BT · LDAC`, while the current report produced `VERIFIED 1:1` and `Bluetooth`. The modal test found a circular decoration. The USB volume test observed 100% after a simulated fader tap at 65%. No USB volume or DSD routing behavior was changed to accommodate those tests.

All 71 Android JVM tests passed, with zero skips. The sink test exercised three-byte partial writes, gapless reconfiguration, a discontinuity during a pending write, and repeated EOS calls. The retained Kotlin reference code is test-only. Native signal measurements and the service lifecycle results are in the [device log](SOUND_LAB_PHASE_2_DEVICE.txt).

The debug NDK, Kotlin, Gradle tests and application build succeeded. A stale armeabi-v7a library initially lacked the response-curve entry point. After a clean rebuild of the native target, inspection of the final `com.larrbi.app` APK confirmed all eight Sound Lab JNI exports for arm64-v8a, armeabi-v7a and x86_64. Only arm64-v8a was executed on hardware.

## Reproduction

Build the standalone CMake project under `android/app/src/main/cpp/sound_lab` for arm64-v8a with the Android NDK toolchain and `SOUND_LAB_TESTS=ON`. Run the `check_device` target with one ADB device connected. The build tree stores the console output under `tests/results.txt`.

Run Gradle from `android` with `:app:externalNativeBuildDebug :app:compileDebugKotlin :app:testDebugUnitTest`. The independent Android probe uses `:app:assembleDebug -Pphase2Probe -Ptarget-platform=android-arm64`. Verify its application ID ends in `.phase2probe` before installing that test APK. Run `adb shell am instrument -w com.larrbi.app.phase2probe/com.larrbi.app.dsp.PlaybackProbe`. It uses synthetic PCM and a silent media source. No tracks from the device library are loaded.
