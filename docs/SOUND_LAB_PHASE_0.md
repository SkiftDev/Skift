# Sound Lab DSP · Phase 0 audit and architecture

**Phase 1 approved.** Line numbers below refer to the inspected workspace under `larrbi_app/`. The following acceptance requirements take precedence over the initial proposals.

1. Test uninterrupted 10 ms complementary TDF-II fades with Q 8 frequency and gain drags every 5–10 ms. Finish an active fade before using the newest coalesced target. Switch to double Cytomic TPT SVF if the continuous test reveals discontinuities.
2. Default to APO compatibility. In anti-cramping mode use 2× only at 48 kHz and below. The evaluator must use the active rate, both converter responses, and any delay or transition.
3. In Phase 2 retain processed direct staging data and its timestamp until DefaultAudioSink accepts the final byte. On retry advance only the staged read position, never process the input twice. Disable offload for DSP. On flush, reset or discontinuity clear all histories and pending audio. Publish shared edits to every live crossfade instance, preserving per-track offsets. Throttle MethodChannel telemetry to 30–60 Hz.
4. Prefer a Windows host compiler. If unavailable, build a standalone NDK executable and run via ADB on an attached device or emulator. Compilation alone is insufficient.

## What the current engine actually does

I compiled the unmodified `LarrbiDspCore.kt` and `LarrbiDspParams.kt` with Kotlin 2.2.21 on JDK 17. For each row I created a fresh core, selected one stereo PK band at +6 dB, Q 1, and left all other parameters at their defaults. I sent a left impulse of 0.125 followed by silence for one second total through `processStereo64` in 256-frame blocks. I evaluated the complex DFT at the listed frequency, divided by 0.125 and converted to dB. This isolates the existing Kotlin filters from the decoder, device, volume, dither and Android sink.

| Input rate | PK center | Probe | Measured dB | Digital RBJ dB | Difference dB |
|---|---:|---:|---:|---:|---:|
| 48 kHz | 30 Hz | 30 Hz | +5.736672 | +6.000000 | −0.263328 |
| 44.1 kHz | 12 kHz | 18 kHz | +3.231053 | +0.818030 | +2.413023 |
| 384 kHz | 1 kHz | 1 kHz | +1.883565 | +6.000000 | −4.116435 |
| 384 kHz | 1 kHz | 2 kHz | +6.000000 | +1.883565 | +4.116435 |

For independent reproduction, let `r = tan(π f/fs)/tan(π fc/fs)`, `A = 10^(gainDb/40)`. The PK reference in dB is `10 log10(((1−r²)² + (A r/Q)²) / ((1−r²)² + (r/(A Q))²))`. See the [RBJ cookbook](https://www.w3.org/TR/audio-eq-cookbook/) and [Equalizer APO biquad implementation](https://github.com/mirror/equalizerapo/blob/master/filters/BiQuad.cpp). These are baseline spot measurements. The C++ FFT sweep, stability, THD, allocation audit, device and build tests belong to the later phases. No Skift EQ output was measured.

### Why the responses diverge

In this section **Core**, **Engine** and **Params** refer to `android/app/src/main/kotlin/com/larrbi/app/dsp/LarrbiDsp{Core,Engine,Params}.kt`.

1. **Hidden bass cut.** Core 2114–2148 triggers a high-pass for bass tone above +0.5 dB, active parametric boosts above +1.5 dB at or below 125 Hz or on a low shelf, and certain low graphic boosts. The comment says 20 Hz, the call requests 14.5 Hz and line 761 clamps it to **15 Hz** at Q 0.7071. At 48 kHz the calculated loss is 1.193969 dB at 20 Hz and 0.263328 dB at 30 Hz. Both paths apply it at 2963 and 4283. This alone exceeds the requested tolerance. Remove the implicit insertion and keep any rumble filter explicit.
2. **Different high-frequency target.** Core 206–518 and 760–821 switch design near 3% of the sample rate. Peaks and shelves use fitted magnitude constraints with RBJ fallbacks. LP, HP and BP switch designs too. A matched response deliberately differs from a bilinear response. For the second probe the unwarped analog target is +3.521075 dB. The measured result differs from that target by −0.290022 dB as well. Center gain and boost/cut cancellation tests cannot detect this skirt error.
3. **Rate and format.** Core 217, 365, 760 and 1410 cap the rate at 192 kHz. The last two probes confirm the octave shift. Engine 1328–1354 advertises the original rate, accepts only 1/2/6/8/10/12 channels, and always emits stereo. Other layouts can bypass processing. Engine 679–687 offers only 16-bit or float output. `NativeSpatialDsp.kt` also caps its creation rate.
4. **Early quantization.** The vendored player forces float output off at `AudioPlayer.java` 1053. In [Media3 1.9.2 DefaultAudioSink](https://github.com/androidx/media/blob/1.9.2/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/audio/DefaultAudioSink.java#L682-L709), trimming and mapping precede the 16-bit converter, which precedes custom processors. The float branch skips the custom chain. Turning on float alone would bypass the current EQ on high-resolution inputs. The current processor's 24/32-bit decoder tests do not establish end-to-end preservation.
5. **Mixed precision and clipping.** Core 563–594 and 901–993 already have double TDF-II filters. Engine 1486–1557 gates the all-double path on a setting and feature eligibility. Core 4142–4169 excludes limiter, width, reverb and more. The other path stages PCM in float arrays, rounds EQ output at 2972–2973 and soft-shapes above 0.996 even with the limiter off at 3037–3043. Engine 918–963 and 1108–1123 clamp float outputs and use differing 32767/32768 scales and dither rules. The spatial JNI call has direct pointers, but Engine 1566–1575 converts to float in Kotlin and copies the result back.
6. **Headroom is distributed.** `audio_fx_state.dart` 1921–1923 and `skift_eq_codec.dart` 1040–1071 compute auto-preamp from a finite grid at a default 48 kHz, round to 0.1 dB and cap compensation at 15 dB. Core 2014–2053 clamps user gain to ±15 dB and ignores the separate AutoEQ preamp in graphic fallback. Optional ISP headroom adds −3 dB at 2647/4197. ReplayGain enters the capped player volume and hardware offset logic in `larrbi_audio_controller.dart` 2263–2314. Post-EQ attenuation cannot recover already clipped audio. Audit the hardware offset path for double application when migrating.
7. **Preset and UI losses.** `larrbi_sound_lab_dsp.dart` 53–90, 121–128, 154–167 and Params 221–267, 293–298, 320–334 truncate user/AutoEQ lists at 32/16, narrow numbers to Float, cap frequency at 20 kHz and use Q up to 15. Tone gain is ±12 dB with 95 Hz/6.5 kHz defaults and limited cutoffs. The limiter defaults to −0.3 dB. Core ignores gains under 0.02 dB while several neutral tests use 0.05 dB. `autoeq_catalog_service.dart` 606–650 further sorts and truncates parsed filters to 12, and its graphic projection applies its own trim/bias.
8. **Graphic interaction.** Core 1837–1924 and 2083–2109 always solve for adjusted gains with fixed Q per 5/10/15/31 layout, weighted midpoints and bounded corrections. There is no raw cascade selector, adjustable grid or envelope mode. `skift_eq_codec.dart` 1267–1275 exports raw graphic gains as independent PK filters, changing the realized cascade.
9. **Import fidelity.** The same codec at 1170–1278 and 1312–1526 rounds values, resamples unsupported layouts and truncates bands. The text regex requires numbered filters, misses stateful channel directives and slope forms, and writes channel hints as comments. The [APO configuration reference](https://sourceforge.net/p/equalizerapo/wiki/Configuration%20reference/) distinguishes center and corner shelf conventions. Existing JSON tests round-trip the app's own encoding. Verify real Skift EQ schema variants with independent fixtures before claiming compatibility.
10. **Modulation and real-time safety.** Core 623–654 clears histories immediately on channel changes and interpolates raw coefficients. Slots are positional, so deleting a band can reuse another band's state. Core 2469–2473 and 4188–4192 rebuild filters and run the graphic solve inside processing. Examples of allocations include 252–253, 2903–2904 and 4232–4233. Engine 555, 1510 and 1599 share a monitor with pause-tail processing. Direct buffers, work arrays and dither objects can grow or be created in the callback. Engine 1361–1370 swallows failures and consumes input without guaranteeing equal-duration output.
11. **Dynamics and spatial stages.** The current limiter has a separate 160 Hz bass guard, a gated 4× peak estimator, fixed knees, two delays totaling about 6 ms and a 0.01 gain floor. See Core 1499–1524, 2629–2638 and 3940–4133. Toggling mixes delayed wet with undelayed dry at 3031–3032. The maximizer can run afterward. The processor has no explicit end-of-stream drain for the delayed frames. Metering exposes gain reduction but no latched overload. Pan at 3287–3292 uses a center-normalized trigonometric law with about +3 dB at the extremes. Existing width, bass centering, mono and reverb use float state and lack the requested full controls.
12. **Displayed curve.** `skift_eq_widgets.dart` 47–104 and 483–588 use 128 samples and a separate Dart design. The composite card omits AutoEQ and preamp from the plotted sum, caches by FX object and misses rate changes. Lines 343–453 allocate paints, offsets, lists and paths, clip the display to ±15 dB and always repaint. The existing composite drawing does use straight segments. The data source and allocation behavior need correction.

## Playback, routing and ownership

The app overrides `just_audio` locally in `pubspec.yaml` 58–59. The manifest at 86–95 uses `audio_service` 0.18.19 for foreground playback. `MainActivity.configureFlutterEngine` 73–81 installs the DSP provider via Engine 79–88. `AudioPlayer.java` 1023–1085 creates processors and wraps the normal sink. `BitPerfectBridge.kt` 239–248 constructs `BitPerfectRoutingSink`, which selects a sink at 63–99 and dispatches at 102–157.

**Current normal path**

```text
Media3 decoder → BitPerfectRoutingSink.normal → DefaultAudioSink
  → trim/map → PCM16 conversion → LarrbiDspAudioProcessor.queueInputInternal
  → Kotlin decode → optional native spatial → Kotlin Core → Kotlin encode → Sonic/output
```

**Planned normal path**

```text
Media3 decoder → BitPerfectRoutingSink.normal → DspAudioSink
  → LarrbiDspAudioProcessor → JNI direct input/output views → SoundLabEngine
  → DefaultAudioSink → AudioTrack
```

Wrap **only the normal delegate** at `BitPerfectBridge.wrapAudioSink` 248. Remove the old insertion at `AudioPlayer.java` 1059–1080 to prevent double processing. Replace Engine 1374–1629 with a bounded direct-buffer adapter. Configure against decoded PCM before conversion. Preserve mapping and gapless encoder-delay/padding trim exactly once before filters, reset downstream trim/map accordingly, account for fixed latency in timestamps and drain on EOS. Retain pending output on partial sink writes so the same input is never filtered twice. Distinguish seeks, gapless boundaries, rate-control flushes and actual format changes.

Negotiate float output for capable normal routes, with a single final native PCM16 quantization where required. Preserve speed/pitch behavior and verify the Sonic path independently because Media3's float branch skips its processor chain. Expose actual negotiated formats. Native int24/int32 support alone cannot guarantee a matching device sink. Keep exclusive Oboe, direct USB and DSD payloads untouched. Resolve normal fallback from **actual** sink ownership. Today Engine 1388–1403 and the controller at 6070–6087 can bypass based on the requested mode even after fallback. Keep the existing deliberate live-radio bypass explicit.

`android/app/src/main/cpp/CMakeLists.txt` builds exclusive Oboe, USB and spatial targets. `audio_engine.cpp` is outside those targets. `spatial_dsp_jni.cpp` 76–94 provides a direct-buffer example, while `spatial_dsp_core.cpp` 1244 onward is a float spatial renderer. The separate `root_module/jni/larrbi_audio_effect.cpp` is an OS effect. None is the normal user EQ. `SystemEqualizerManager.kt` 1045–1187 can instantiate platform effects for system-wide audio and already attempts self-exclusion. Exclude Larrbi at the native session boundary, disable platform-effect creation in the Larrbi playback path and prevent any simultaneous root/global pass on it. Preserve separately installed external-app functionality outside this engine. No platform audio effect is a DSP fallback.

### Service contract

- A Kotlin singleton alone is insufficient. `JustAudioPlugin.java` 34, 44–45 disposes the handler on restart/detach. `MainMethodCallHandler.java` 74–79 disposes all players. `just_audio.dart` 24–32 calls dispose-all on initialization. `AudioPlayer.java` 1578–1582 currently calls the processor teardown before releasing ExoPlayer. Engine 156–162 assigns active status to whichever player just submitted audio, including standby/crossfade players.
- Keep the existing foreground service and notification. Use a local copy of the pinned audio_service plugin with a small Android lifecycle interface implemented by the application, because the plugin explicitly targets `AudioService.class`. The actual service owns a Kotlin playback host from creation through final stop. Register providers at native startup before player creation. Give each player generation its own native handle, queues, filter histories, track identity and tails. Mark the foreground player explicitly. Retain native transport controls during UI detach.
- Detach messengers and event sinks independently. Rebind using stable session/player roles and synchronize position, queue and accepted state. Never dispose retained players through startup cleanup. On final release, block new control work, quiesce the player, render and tail callbacks, retire queued work, then destroy the native instance off the render thread. Restore settings after process death. Continuous rendering through process death is outside the lifecycle guarantee.
- `AudioOutputManager.kt` 82–107, 162–197 already has a callback, but `MainActivity.onDestroy` 322–330 stops it. Lines 551–568 guess the active route from preference, names and available devices. `larrbi_providers.dart` 2621–2646 and 4215 onward resolve a single Dart key and collapse all USB devices to one. Move observation and assignment to the service. Use actual routed-device changes and USB transport identity, with callbacks for inventory refresh. Resolve song → specific device → type → global on each player. Use Bluetooth address then name, USB vendor/product identity, and an explicit remote-route signal for Cast. Never imply local processing of receiver-decoded Cast audio.

## DSP design proposed for approval

**Use double TDF-II with crossfaded sections.** The static reference, processing and visualization can share the same normalized second-order sections. Two states per channel are sufficient. TPT SVF is attractive for continuous modulation, but this design lets us compare each coefficient set directly with the digital APO reference and transition between arbitrary types without interpolating unstable trajectories. All coefficients, states, delays, mixing and accumulators use IEEE binary64.

### Two distinct frequency targets

The [APO biquads](https://github.com/mirror/equalizerapo/blob/master/filters/BiQuad.cpp) implement digital cookbook responses. [Vicanek's analysis](https://www.vicanek.de/articles/BiquadFits.pdf) explains the different mapping targets. A single curve cannot meet ±0.05 dB simultaneously at +0.818030 and +3.521075 dB in the 12 kHz example above.

1. **APO compatibility** is the proposed default for imported APO/AutoEQ filters and the mandatory FFT gate. Use the actual stream rate and exact Q-based digital equations below. No implicit high-pass, compensation, limiter, dither or automatic attenuation in the linear reference test.
2. **Anti-cramping** is a selectable 2× mode for the tone/EQ bank. Use double polyphase half-band FIR interpolation and decimation, unity round-trip gain, matched bypass delay, and the same filters at twice the rate. Oversample the complete cascade once to avoid a rate converter per section. Specify the usable band through 20 kHz at 44.1 kHz and validate passband ripple, alias rejection, latency and response independently. Report the residual against the unwarped analog target separately. Plain 2× reduces warping and does not guarantee 0.05 dB analog accuracy. For the example, ideal 2× RBJ gives +2.920098 dB. Keep the test references distinct and never substitute the engine's own response for the independent reference.

Save the choice per preset. Retain the requested frequency up to 24 kHz in storage. At render time use only centers strictly below the source Nyquist frequency, flag unavailable centers and restore them when the rate permits. Never fold or silently move a 24 kHz center into the audible range.

### Filter equations

Let `w = 2π fc / F`, where F is the processing rate, `c = cos(w)`, `a = sin(w)/(2Q)`, `A = 10^(gainDb/40)`, `u = A+1`, `v = A−1` and `t = 2√A a`. Convert any explicitly encoded shelf slope, corner or bandwidth to the corresponding center and damping first. Divide all six coefficients by the original denominator leading term. BP is the constant 0 dB peak form.

| Section | Numerator before normalization | Denominator before normalization |
|---|---|---|
| PK | `[1+aA, −2c, 1−aA]` | `[1+a/A, −2c, 1−a/A]` |
| LS | `A [u−vc+t, 2(v−uc), u−vc−t]` | `[u+vc+t, −2(v+uc), u+vc−t]` |
| HS | `A [u+vc+t, −2(v+uc), u+vc−t]` | `[u−vc+t, 2(v−uc), u−vc−t]` |
| LP | `(1−c) [1,2,1]/2` | `[1+a, −2c, 1−a]` |
| HP | `(1+c) [1,−2,1]/2` | `[1+a, −2c, 1−a]` |
| BP | `[a,0,−a]` | `[1+a, −2c, 1−a]` |

For each routed channel, compute in this order using the previous states.

```text
y  = b0 x + s1
s1 = b1 x − a1 y + s2
s2 = b2 x − a2 y
H(z) = (b0 + b1 z⁻¹ + b2 z⁻²) / (1 + a1 z⁻¹ + a2 z⁻²)
```

Validate finite coefficients and strict pole stability before publication. Bind state by stable band ID. Initialize incoming sections from input/output history and crossfade old and new outputs with complementary raised-cosine weights over 10 ms, including channel changes, additions, removal and bypass. Keep two banks live at most, coalesce further edits to the newest target and never discard a live history mid-fade. Smooth scalar gain, width, balance and wet mix per sample with `k = 1−exp(−1/(τ fs))` and `value += k(target−value)`, starting with τ = 10 ms. Align path delays before fades. Test high-Q transients explicitly.

### Signal chain and controls

1. Decode direct PCM16, packed PCM24, PCM32 and float32 into bounded planar doubles. Use integer divisors 2¹⁵, 2²³ and 2³¹, preserve finite float headroom, and use explicit byte order and channel masks. Handle mono, stereo and multichannel input without dropping unmapped channels silently.
2. Apply manual preamp ±24 dB, per-player ReplayGain and AutoEQ offsets exactly once as `10^((preamp + replayGain + autoEqOffset)/20)`. Keep player volume and crossfade independent. Derive optional auto-preamp from the actual rate and both channels with peak refinement near extrema. Show any remaining headroom deficit.
3. Process tone shelves at 90 Hz and 10 kHz by default. Support 20–250 Hz and 5–15 kHz, Q 0.1–2, proposed symmetric ±22.5 and ±15 dB. Optional smooth gains use a linked peak envelope to reduce positive boost depth smoothly as the ceiling approaches, leaving cuts intact. Keep disabled in reference mode tests.
4. Apply AutoEQ correction and the selected user EQ. Support 64 independent user bands, L/R/stereo, Q 0.1–12, ±15 dB with explicit extended range. Keep AutoEQ capacity independent. Cascade is standard. For optional envelope mode, combine same-sign boost and cut curves separately using a smooth maximum on each channel. Realize the resulting magnitude with a control-thread-designed minimum-phase FIR and preallocated partitioned convolution. Cascade pass filters separately. Measure the realized response and error against the envelope target.
5. Provide 5–32 graphic bands, nominal ISO 10/15/31 grids or logarithmic custom endpoints. For neighbor ratio r, geometric half-spacing edges give `Q = √r/(r−1)`. Use local log spacing for rounded grids. Cascade uses raw PK sections. Smooth overlap uses a baseline gain and adjacent gain differences driving high shelves at geometric midpoints. Equal gains give a pure constant gain. Refine transitions against center and inter-band error on the control thread, and report ripple for plateaus and mixed gains.
6. Use `M=(L+R)/2`, `S=(L−R)/2`, optional low-frequency side removal near 120 Hz, then recombine with variable width. Offer linear balance and cosine/sine constant-power pan with −3.0103 dB center, explicit mono and stereo early reflections plus a damped eight-line FDN with room size, width, wet/dry and Studio/Hall/Auditorium. Preserve existing opt-in creative effects as native modules, including pause tails. Keep every optional effect out of the neutral reference path and before the final limiter.
7. Use linked stereo, continuous 4× polyphase true-peak detection, 3 ms look-ahead plus detector alignment, a bounded peak window, fast attack, selectable knee and program-dependent release. Default ceiling −0.1 dBFS. Delay the bypass path equally. Validate output with an independent higher-rate reconstruction, including gain transitions and final quantization. Meter gain reduction and latch overloads separately. Do not rely on a final clipper to pass.
8. Quantize once at the final output. Preserve float values until the negotiated boundary. Saturate integers only on conversion. Provide optional independently seeded TPDF and optional bounded noise shaping for PCM16. Reserve quantization margin when the limiter is enabled.

### Lock-free contract and visualization

| Direction | Contract |
|---|---|
| Flutter → service | Keep `com.larrbi.app/sound_lab_dsp`. Send a versioned full snapshot with player role, track ID, revision, stable band IDs, typed mode/route fields, enabled flags and double parameters. No PCM. Distinguish accepted and rendered revisions. Reject malformed data explicitly. |
| Service → native control | Serialize UI, device, track, preset and format events on one executor. Resolve the preset, validate ranges, compile immutable plans and reserve all storage off the callback. Tag each plan with player generation, format generation and revision. |
| Control → render | Fixed-capacity SPSC queue of prepared pool indices per player. Publish with release and consume with acquire at block boundaries. Coalesce slider revisions on the producer when full, retry the newest state, and order reset/stop separately. Reject stale generations. Never reuse an active, fading or queued slot. |
| Render → control | Return retired slot indices through a reverse SPSC queue sized for the pool. Use lock-free atomic counters for overloads and a bounded snapshot stream for revision, sample rate, peak, reduction, active slot IDs, fade and gain. Copy or pin plans through acknowledgement before reuse. Drop stale meter frames, never block audio. |
| Control → Flutter | Evaluate 512 log-spaced points from 20 Hz to 20 kHz on the native control side. Send L/R typed arrays keyed by generation and rendered revision plus meter data. Reuse Dart geometry, paints and buffers. Rebuild geometry only for changed data or size. Profile allocations during steady repaint. |

For a steady cascade sum `20 log10 |H(exp(j2πf/F))|` for each routed section plus actual preamp and offsets. Include the realized FIR where active. For 2× processing evaluate both image branches with interpolation and decimation responses, then take the complex sum before magnitude. For fades combine complex paths with their instantaneous weights. Show the frozen linear EQ response. A time-varying limiter, reverb and dynamic gain cannot be represented by one static transfer function.

Resolve direct addresses and validate positions, capacities, format and complete frames at the JNI boundary. Preallocate output and chunk oversized input. The C++ `process()` is `noexcept` and performs no JNI, heap operations, blocking, I/O or logging. Use guaranteed lock-free index atomics, scoped ARM64 FPCR flush-to-zero with restoration and explicit tiny-state cleanup elsewhere. Build the core with C++17, `-O3 -fno-math-errno` and strict finite checks without fast-math. Stage configuration separately from activation and fade around discontinuous 44.1–384 kHz or layout changes.

## Proposed file list

All paths are relative to `larrbi_app/`. Brace lists expand to each named file. A file listed once can be extended in subsequent phases. Build outputs and generated registrants are excluded.

| Prefix | Directory |
|---|---|
| C | `android/app/src/main/cpp` |
| K | `android/app/src/main/kotlin/com/larrbi/app` |
| T | `android/app/src/test/kotlin/com/larrbi/app` |
| J | `packages/just_audio/android/src/main/java/com/ryanheise/just_audio` |
| A | `lib/core/audio` |
| W | `lib/features/deck/widgets` |
| S | `packages/audio_service` |

### Phase 0

- Created only `docs/SOUND_LAB_PHASE_0.md` in the project.

### Phase 1 · Portable engine and executable tests

- Create `C/sound_lab/{CMakeLists.txt,parameters.h,spsc_queue.h,render_plan.h,biquad.h,filter_design.cpp,oversampling.h,oversampling.cpp,graphic_eq.cpp,envelope_eq.cpp,engine.h,engine.cpp,response.h,response.cpp}`.
- Create `C/sound_lab/tests/{CMakeLists.txt,test_main.cpp,reference.h,fft.h,response_test.cpp,stability_test.cpp,modulation_test.cpp,allocation_audit.cpp,control_test.cpp}`.
- Modify `C/CMakeLists.txt` to add the portable target. The host build starts at `C/sound_lab` so it needs neither Android headers nor Oboe/libusb downloads. No change to the active player in Phase 1.

### Phase 2 · Full chain, native ownership and Android integration

- Create `C/sound_lab/{pcm.h,pcm.cpp,tone.cpp,spatial_utils.cpp,reverb.cpp,creative_fx.cpp,limiter.h,limiter.cpp,telemetry.h,analysis_tap.cpp,sound_lab_jni.cpp,sound_lab_exports.map}` and `C/sound_lab/tests/{pcm_test.cpp,limiter_test.cpp,spatial_test.cpp,render_chain_test.cpp}`.
- Modify `C/spatial/{spatial_dsp_core.h,spatial_dsp_core.cpp,spatial_math.h,spatial_dsp_jni.cpp}` for the existing optional spatial renderer and direct native handoff.
- Create `K/LarrbiApplication.kt`, `K/audio/PlaybackHost.kt`, `K/dsp/{NativeSoundLab.kt,DspAudioSink.kt,LarrbiDspAudioProcessor.kt}`, `T/dsp/{DspAudioSinkTest.kt,PlaybackHostTest.kt}` and `android/app/src/androidTest/kotlin/com/larrbi/app/dsp/PlaybackLifecycleTest.kt`.
- Modify `android/app/{build.gradle.kts,src/main/AndroidManifest.xml}`, `K/MainActivity.kt`, `K/dsp/{LarrbiDspEngine.kt,LarrbiDspParams.kt,NativeSpatialDsp.kt,SystemEqualizerManager.kt}`, `K/audio/bitperfect/{BitPerfectBridge.kt,BitPerfectRoutingSink.kt,BitPerfectSettings.kt}`, `K/audio/pipeline/{AudioPipelineProbe.kt,LiveAudioForensics.kt}` and `K/visualizer/LarrbiAudioFftTap.kt`.
- Retire `K/dsp/LarrbiDspCore.kt` from production after native parity tests. Migrate coverage in `T/dsp/LarrbiDspCoreTest.kt`, `T/audio/AudiophileEngineSuiteTest.kt` and `T/visualizer/LarrbiAudioFftTapTest.kt`. Keep existing effect controls functional.
- Modify `J/{AudioPlayer.java,JustAudioPlugin.java,MainMethodCallHandler.java,BetterEventChannel.java}`, `packages/just_audio/lib/just_audio.dart`, `A/{larrbi_audio_handler.dart,larrbi_audio_controller.dart,larrbi_sound_lab_dsp.dart,audio_pipeline_report.dart,audio_engine_telemetry.dart}`, `lib/main.dart`, `pubspec.yaml` and `pubspec.lock`.
- Create the local pinned service dependency from the installed 0.18.19 sources. Retain `S/{LICENSE,pubspec.yaml,lib/audio_service.dart,android/build.gradle.kts,android/settings.gradle.kts,android/gradle.properties,android/src/main/AndroidManifest.xml,darwin/audio_service.podspec,darwin/audio_service/Package.swift,darwin/audio_service/Sources/audio_service/AudioServicePlugin.m,darwin/audio_service/Sources/audio_service/include/audio_service/AudioServicePlugin.h}`. Include `S/android/src/main/java/com/ryanheise/audioservice/{AudioProcessingState,AudioService,AudioServiceActivity,AudioServiceConfig,AudioServiceFragmentActivity,AudioServicePlugin,CustomMediaAction,MediaButton,MediaButtonReceiver,MediaControl}.java` and `S/android/src/main/res/drawable-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/audio_service_{fast_forward,fast_rewind,pause,play_arrow,skip_next,skip_previous,stop}.png`. Limit service changes to lifecycle and detached transport hooks in `AudioService.java` and `AudioServicePlugin.java`. Leave the shared Pub cache untouched.

### Phase 3 · Presets and automatic selection

- Create `K/dsp/{PresetStore.kt,PresetResolver.kt,PlaybackRouteObserver.kt}`, `T/dsp/{PresetStoreTest.kt,PresetResolverTest.kt}`, `test/eq_preset_interop_test.dart` and `test/fixtures/eq/{channels.txt,Skift EQ.json}`.
- Modify `K/audio/AudioOutputManager.kt`, `A/{audio_output_service.dart,skift_eq_codec.dart,autoeq_catalog_service.dart,system_equalizer_service.dart}`, `lib/core/models/audio_fx_state.dart`, `lib/core/providers/larrbi_providers.dart`, `lib/features/player/widgets/autoeq_calibration_card.dart` and `test/{autoeq_calibration_test.dart,skift_eq_features_test.dart}`. Reuse the offline AutoEQ catalog and migrate existing assignments without overwriting the global preset. Preview must restore the prior state on cancel.

### Phase 4 · Flutter controls and release checks

- Create `A/sound_lab_telemetry.dart`, `W/native_eq_response_painter.dart` and `test/native_eq_response_test.dart`.
- Modify `lib/features/deck/deck_screen.dart`, `W/{skift_eq_widgets.dart,studio_fx_controls.dart,studio_dsp_scopes.dart,minx_sound_lab_view.dart,sound_lab_minimal_widgets.dart}`, `lib/features/player/widgets/signal_path_audiophile_panels.dart` and `test/{sound_lab_dsp_and_gestures_test.dart,audio_services_integration_test.dart,audio_crossfade_playback_test.dart,bit_perfect_audio_engine_test.dart}`.

## Verification and approval gates

**Phase 1.** Compile and run an optimized standalone executable using the approved runner order above. Android NDK 28.2.13676358 and CMake 3.22.1 are present under `C:/Android`.

- Compare impulse FFT magnitudes at all bins spanning 20 Hz–18 kHz, plus exact probe points, with independently implemented digital APO equations at 44.1, 48 and 96 kHz. Proposed overlap fixture in order is LS 30 Hz +6 dB Q 0.7071, PK 125 Hz −4 dB Q 1, PK 1 kHz +3 dB Q 1.4, PK 12 kHz +6 dB Q 1 and HS 18 kHz −5 dB Q 0.7071. Report maximum absolute error and its frequency for each rate. Fail above 0.05 dB. Exercise inverse gains, routing, raw graphic and smooth plateaus separately.
- Run a seeded 60 s sequence at 192 kHz, 30 Hz Q 10, with 30 s of noise then 30 s of silence. Check finite values and subnormal state, final-second RMS below −130 dBFS, and compare callback timing distributions with an equal-work zero baseline. Add 384 kHz and rate-switch regressions.
- Change frequency and gain every block at multiple block sizes. Bound sample and first-difference excursions against a separately calculated transition reference. Include abrupt route, band deletion, bypass and preset changes. Record worst residual and the input-dependent bound.
- Trap allocation inside every render call including the first block, queue saturation, updates, fades and silence. Cover ordinary, array and aligned new, and audit C allocation paths. Exercise queue wraparound and stale generations.

**Phase 2.** Repeat the core suite with all stages present. Stress the limiter with a 0 dBFS low-frequency sine, +18 dB bass and +6 dB preamp, then bursts, near-Nyquist phase offsets and release to quiet audio. Require sample and independently reconstructed peaks at or below −0.1 dBFS. Report peak dBTP, gain reduction, release trace, latency and coherent steady-state THD with stated measurement window. Verify format round trips, dither, tails, backpressure, lifecycle, crossfade, output fallback and exact bypass. Build the NDK and Kotlin targets and run JVM and Android integration checks.

**Phases 3 and 4.** Validate imported files against independent examples and test song/device/type/global precedence, reconnection and preview rollback. Compare native curve data with rendered impulses. Profile steady repaint, run Flutter analysis and tests, and build the Android application. For a Skift EQ comparison, match the preset, track, rate, route, volume, normalization, limiter and any vendor effects, then compare captured responses and dynamics. Exact equivalence to a proprietary engine remains unverified without that evidence.

Stop after each phase and report measured results and any failed or unverified checks before requesting approval for the next phase.
