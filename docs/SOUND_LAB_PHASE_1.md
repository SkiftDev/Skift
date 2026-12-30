# Sound Lab · Phase 1 implementation and verification

**Passed on ARM64 Android 14 (API 34)** with NDK 28.2.13676358, Clang 19.0.1, CMake 3.22.1, Release, C++17, `-O3 -fno-fast-math -fno-math-errno`. The Windows host compiler search found only NDK Clang. I used the approved ADB fallback and executed the standalone binary on the attached phone. I also built the `sound_lab` static library through the Android app's parent CMake project with its cached Oboe and libusb sources. The production playback path remains unchanged.

[Core API](../android/app/src/main/cpp/sound_lab/engine.h) · [Filter equations](../android/app/src/main/cpp/sound_lab/filter_design.cpp) · [Response evaluator](../android/app/src/main/cpp/sound_lab/response.cpp) · [Tests](../android/app/src/main/cpp/sound_lab/tests) · [Phase 2 contract](SOUND_LAB_PHASE_0.md)

## Accuracy

The independent reference uses complex analog prototypes with the bilinear frequency ratio. It does not reuse engine coefficients. A unit impulse is processed in 257-frame blocks. A separate 131,072-point FFT checks every bin from 20 Hz to 18 kHz, augmented by direct DFT measurements at the boundaries and band centers. The filter order and parameters are LS 30 Hz +6 dB Q 0.7071, PK 125 Hz −4 dB Q 1, PK 1 kHz +3 dB Q 1.4, PK 12 kHz +6 dB Q 1, HS 18 kHz −5 dB Q 0.7071.

| Mode | Input → filter rate in kHz | Max digital reference error through 18 kHz | Max native curve error through 20 kHz |
|---|---|---:|---:|
| APO | 44.1 → 44.1 | 5.12248021778e−11 dB | 5.32160981948e−11 dB |
| APO | 48 → 48 | 3.87680998415e−11 dB | 7.40714156677e−11 dB |
| APO | 96 → 96 | 5.59440493930e−10 dB | 1.61843094482e−10 dB |
| Anti-cramping | 44.1 → 88.2 | 2.93001550077e−5 dB | 2.49363196758e−10 dB |
| Anti-cramping | 48 → 96 | 1.64836673726e−5 dB | 3.19779758229e−10 dB |
| Anti-cramping | 96 → 96 | 5.59440493930e−10 dB | 1.61843094482e−10 dB |

The **0.05 dB APO gate** uses the input-rate digital reference. The anti-cramping rows compare with digital RBJ at the active processing rate. The curve column compares the complex native evaluator's magnitude with the actual output including interpolation, decimation and the folded image. The 512-point graph API uses a single snapshot for both channels. A fade displays the frozen complex blend at the last published block boundary.

The unwarped analog reference is a separate measurement. At 44.1 kHz, 2× reduces maximum deviation through 20 kHz from 4.32462248 to 0.88209501 dB. At 48 kHz it reduces it from 3.55166021 to 0.73539145 dB. Above 48 kHz the converter is skipped. Those residuals are material if an unwarped analog target is desired. No proprietary Skift EQ captures were available for comparison.

## Modulation, stability and allocations

- Continuous Q 8 control changes ran for three seconds per update interval. The two-tone input was 440 Hz at 0.10 amplitude plus 790 Hz at 0.03. A separately implemented direct-form I oracle tracks the intended 10 ms fade boundaries using sine-squared weights. The test rejects peaks above 0.55, adjacent steps above 0.04, sample disagreement above 1e−8 or first-difference disagreement above 1e−9. The worst measured first-difference disagreement was 2.3925e−14. No threshold violations occurred. TDF-II was retained.
- The 5 ms test submitted 600 updates. It completed 301 fades including the final pending update. During a fade the newest waiting target supersedes earlier waiting targets. The current transition runs to completion. Additional 5 ms Q 8 sweeps covered 30 Hz–18 kHz with ±15 dB controls at 1× and 2×. Separate tests exercised routing, bypass and band removal.
- The 192 kHz run processed 11,520,000 stereo frames, with 30 seconds of seeded white noise followed by 30 seconds of silence, PK 30 Hz +15 dB Q 10. Final-second RMS of 2.67477236336e−53 corresponds to −1051.4543 dBFS in undithered double precision. This describes numerical filter decay, not the phone's analog noise floor. No nonfinite input/output blocks or subnormal output samples occurred. The tail and equal-work zero control had identical median and p95 callback times in the recorded run. Timing varies with scheduling and clock speed.
- The harness aborts on intercepted allocations during processing. Positive controls verified ordinary new, aligned array new and C malloc interception. Linker wrapping also covers direct calloc, realloc and posix_memalign calls. The audit covered first call, updates, 64 user plus 64 correction sections, envelope convolution, crossfades, concurrent producer and resets between calls. The main-thread count excludes the separate concurrency worker. Plan design, storage allocation and reclamation run on the control thread.
- Smooth graphic EQ passed flat equal-gain checks at all counts 5–32. The mixed ten-band fixture had 0.299263 dB maximum center error. The +6 dB interior plateau varied from 5.907213 to 6.054616 dB. The smooth option targets lower ripple and is separate from raw PK cascade. The optional minimum-phase envelope FIR uses a finite impulse length and partitioned convolution. Coincident boosts were verified, with no general error bound claimed for every possible envelope.

## Phase 2 handoff

- Construct an engine per player and format generation off the render thread. One serialized control thread owns submission, status and graph reads. Submit increasing revisions and retry the newest desired state if the eight-slot pool reports Busy. Parameters carry doubles. Use persistent, unique, nonzero IDs inside each bank to retain state when reordering. Zero IDs fall back to slot position. Default gain range is ±15 dB and extended limits are configurable through ±36 dB. A center at or above source Nyquist is marked unavailable.
- Use planar double frames. Reserve 96 frames of latency at 44.1–48 kHz in both modes, including engine bypass, so live mode switches stay aligned. At higher rates EQ latency is zero. Account for this delay when draining EOS and adding the limiter. Never route bit-perfect data through this processing delay.
- Implement the approved Media3 staging, disabled offload, service-owned lifetime, discontinuity resets, crossfade broadcast and 30–60 Hz telemetry rules in Phase 2. No JNI, Android playback migration, limiter or Flutter changes were made in Phase 1.

## Reproduction

From `larrbi_app` in PowerShell, with ADB on PATH and one ARM64 device online, run

```powershell
$bin = 'C:/Android/cmake/3.22.1/bin'
$ndk = 'C:/Android/ndk/28.2.13676358'
& "$bin/cmake.exe" -S android/app/src/main/cpp/sound_lab -B build/phase1-arm64 -G Ninja `
  "-DCMAKE_MAKE_PROGRAM=$bin/ninja.exe" "-DCMAKE_TOOLCHAIN_FILE=$ndk/build/cmake/android.toolchain.cmake" `
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-24 -DANDROID_STL=c++_static `
  -DCMAKE_BUILD_TYPE=Release -DSOUND_LAB_TESTS=ON
& "$bin/cmake.exe" --build build/phase1-arm64 --parallel 4 --target check_device
```

The target pushes a uniquely named executable to the device, runs it, removes it and saves `build/phase1-arm64/tests/results.txt`. Set ANDROID_SERIAL to select one device if needed. A host with a native compiler can configure the same source directory without Android flags and run CTest.

## Recorded device output

Executable SHA-256 `F36D21C5207178AB46820FD5B87CF7DE0EFF57D3995197D3A05D83F9E695F6E9`

```text
2x fs=44100 roundtrip ripple=4.42692093e-05 dB image level=-111.87485 dB delay=96 frames
2x fs=48000 roundtrip ripple=4.29188625e-05 dB image level=-112.14392 dB delay=96 frames
APO fs=44100 processing=44100 max_ref=5.12248021778e-11 dB @ 20.000000 Hz max_curve=5.32160981948e-11 dB max_analog=4.32462248 dB
APO fs=48000 processing=48000 max_ref=3.87680998415e-11 dB @ 20.000000 Hz max_curve=7.40714156677e-11 dB max_analog=3.55166021 dB
APO fs=96000 processing=96000 max_ref=5.5944049393e-10 dB @ 20.000000 Hz max_curve=1.61843094482e-10 dB max_analog=0.73543436 dB
Anti fs=44100 processing=88200 max_ref=2.93001550077e-05 dB @ 17915.625000 Hz max_curve=2.49363196758e-10 dB max_analog=0.88209501 dB
Anti fs=48000 processing=96000 max_ref=1.64836673726e-05 dB @ 18000.000000 Hz max_curve=3.19779758229e-10 dB max_analog=0.73539145 dB
Anti fs=96000 processing=96000 max_ref=5.5944049393e-10 dB @ 20.000000 Hz max_curve=1.61843094482e-10 dB max_analog=0.73543436 dB
graphic smooth: equal levels flat (5..32), interior plateau 5.907213..6.054616 dB
graphic mixed max center error 0.299263 dB
envelope: coincident +6 dB peaks max target error 3.466414578e-08 dB
Q8 update=5.0 ms updates=600 fades=301 peak=0.38151200 step=0.02239964 max_oracle_error=3.6265e-13 step_residual=1.9706e-14
Q8 update=7.5 ms updates=400 fades=301 peak=0.35805006 step=0.02127243 max_oracle_error=4.3782e-13 step_residual=2.3925e-14
Q8 update=10.0 ms updates=300 fades=300 peak=0.38151200 step=0.02239964 max_oracle_error=3.6265e-13 step_residual=1.9706e-14
Q8 30 Hz..18 kHz 5ms edits processing=48000 peak=0.14237681 step=0.00957161
Q8 30 Hz..18 kHz 5ms edits processing=96000 peak=0.14224958 step=0.00957963
mode/route/bypass/band edits max step 0.01321438
192k 60s frames=11520000 peak=0.5209774 nonfinite=0 subnormal=0 final_1s_RMS=2.67477236336e-53 (-1051.4543 dBFS)
512 frame tail vs zero median 10833/10833 ns p95 10938/10938 ns
control: saturation, stale revision, rate boundaries, reset and concurrent SPSC wrap passed
allocation guard positive controls passed
allocation audit: 0 intercepted allocations in process, including 128 sections, mode changes and bypass
PASS all suites, 42342 guarded main-thread render calls
```
