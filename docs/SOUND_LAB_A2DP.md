# Sound Lab A2DP gain verification

## Synchronized Bluetooth volume and wired handoff

For synchronized Bluetooth volume the fixed session boost and the PCM pad cancel each other. A session that lost its Android effect during a route change uses the same software volume curve with neither the boost nor the pad. The JNI decoder permits this combination only on the software path and bounds its combined volume correction to 9 dB. Missing volume data on an active A2DP route selects conservative unity gain. DVC and limiter settings remain separate.

Boosted EQ with Auto Preamp off keeps a working margin of up to 6 dB for ordinary boosts, with further attenuation above 17 dB. Two one-millisecond moving averages form a linear-phase triangular low-pass filter. Over the next 2 ms, the processor calculates the stereo-linked bass reduction needed to keep the peak at or below 0.975. A separate gain envelope handles peaks that low-frequency attenuation alone cannot cover. The release time constant is 35 ms. A quiet signal retains its EQ curve. Auto Preamp keeps its original full-response budget.

This stage adds 143 frames at 48 kHz, followed by the existing 144-frame PCM guard. All PCM routes use the same delay so a live route or EQ change does not shift the playback timeline. The sink trims and drains the reported latency. The optional limiter and overload meter operate after the bass adjustment and before the PCM guard.

The ARM64 `bluetoothHandoff` regression compares a paired session with the user limiter enabled against an unpaired session with it off. Both process mixed 55 Hz and 6.7 kHz input at 44.1 and 48 kHz. The test checks the output after transport gain to within 0.000001 of full scale. See the [Q45 comparison](Q45_AUX_COMPARISON.md) for playback measurements.

## Earlier Bass+ protection with the limiter switched off

The previous X20 fix tied Bluetooth headroom to the user limiter. Switching it off restored a 0 dB preamp and left the stereo PCM guard to handle the entire boost. On strong bass hits the guard reduced both channels, including the midrange. Paired Bluetooth playback and the missing-pair fallback now keep headroom with either limiter setting. The limiter still controls the user's ceiling separately.

When the bass tone sets the peak of the paired EQ response, the render plan measures the remaining boost with the added low-pass signal scaled to 40%. If this frees more than 0.5 dB, the plan uses that response to set headroom. A stereo-linked envelope reduces only the added bass on large peaks, with a 0.7 ms attack, about 31 ms of hold and a 120 ms release. Quiet signals retain the original curve. Auto Preamp keeps its static full-curve budget. The PCM guard remains active for extreme transients.

The ARM64 `bluetoothBassDynamics` regression uses a 1 kHz reference in both channels and a 55 Hz burst in the left channel. At steps 3 and 6, the largest 10 ms change in the right channel was below 0.15 dB at 44.1 and 48 kHz, with either limiter setting.

## W-KING X20 and absolute volume

With Skift playing Bass+ on the Xiaomi 22101317C, Android reported step 2 of 15, AVRCP absolute volume enabled and a nominal A2DP curve value of −53 dB. The active 48 kHz AudioFlinger mixer reported 0 dB for music. Its signal power history included long stretches around −0.2 dBFS. Skift's session applied +24 dB of DynamicsProcessing input gain. The previous compensation left the entire +24 dB after the PCM guard at this step. Android's [absolute volume documentation](https://source.android.com/docs/core/connect/bluetooth/services#absolute_volume_control) explains why the source can send unattenuated audio to a speaker that owns the volume control.

Paired A2DP sessions default to a full 24 dB PCM pad. The volume correction runs before the limiter and PCM guard, separately from the volume used to shape the tone curve. For boosted EQ the render plan budgets for a unity mixer using the measured response and a 1.5 dB reserve, within the preamp's −24 dB limit.

## Local volume controls

Analog line-out, wired headphones and wired headsets use Android's local music volume curve. A paired session with DVC enabled can use up to 24 dB of local attenuation. For example, with a −21 dB mixer and a +24 dB session effect, the processor retains a 3 dB pad and applies the target volume before the PCM guard. Bypass, mute, disabled DVC and missing volume information retain the full pad while paired. Auto Preamp still budgets for the full EQ response.

On A2DP the nominal curve alone cannot establish mixer gain. Sound Lab offers **Separate Bluetooth volume** when an active Bluetooth port is available and DVC is enabled. Only use it when the phone and device volume controls are independent. Lower the volume first. Leave it off with synced controls, including the X20 setup tested here. Confirmation applies to the current port and clears on disconnect or rerouting. The app discards the session boost when leaving a local route and waits for a fresh audio session to pair again. See [Q45 measurements](Q45_AUX_COMPARISON.md) for the wired playback results.

The ARM64 `absoluteVolumeBass` regression rendered a 0.95-peak 55 Hz sine through Bass+ in memory on the phone. The test multiplies each output sample by the session gain and assumes 0 dB mixer attenuation. The counts are simulated digital overloads, not acoustic measurements.

| Sample rate | Previous frames over full scale | Corrected frames over full scale | Corrected peak |
|---|---:|---:|---:|
| 44.1 kHz | 46,921 / 49,152 | 0 / 49,152 | 0.80149 |
| 48 kHz | 46,900 / 49,152 | 0 / 49,152 | 0.80161 |

## EQ transient protection update

The original measurements below used a block peak guard. That guard could lower the gain of an entire buffer abruptly, even when the peak occurred near its end. The current PCM path evaluates limiter gain per stereo frame and smooths the greater of the limiter and safety reductions over 3 ms. The Android sink skips the initial delay and drains the same number of frames at the end. Volume compensation travels with the delayed samples. The overload meter still measures the limiter before PCM protection.

The native `bassPeakContinuity` regression uses the Bass+ bands, bass at 9.7, treble at 11.2, and a 55 Hz tone with an 8 Hz volume envelope. At 44.1 kHz and a master level of −6 dB, the largest adjacent sample change dropped from 0.045975 to 0.009458 of full scale. At −19.525 dB it remained 0.004157. The updated stream produced identical float samples for 127-frame and 512-frame inputs at both 44.1 and 48 kHz. These tests exercise the app's PCM path in memory. Bluetooth encoding and headphone output remain unmeasured.

## Bluetooth session fallback

An A2DP session can open before the Bluetooth route settles or without control of Android's DynamicsProcessing effect. A later song can get a fresh session with normal DVC gain. Changes to the shared route level now reach the playing and standby players even when the standby player discovers them first. Route callbacks trigger fresh reads after 350 and 1500 ms. An unpaired session stays unpaired so that no positive gain is applied to buffered audio.

Earlier releases used a static fallback cap when the Bluetooth pairing was missing. This made fallback playback quieter. The current software path keeps the same EQ and gain plan as the paired path.

The native `bluetoothFallback` regression renders the same 55 Hz signal through the Bass+ curve at a 9.7 bass setting. With the native master at −19.525 dB, the peak before limiting is 0.5345. Simulating a fallback to −6 dB of fixed headroom produces 2.5364 and an overload. With bass protection it produces 0.9750 with no overload. Restoring the original configuration returns the peak to 0.5345. This is an in-memory simulation of a route change.

## Device and setup

Xiaomi 22101317C, Android 14, soundcore Space Q45 on Bluetooth A2DP with absolute volume off. Both players used the same MP3 of “Every Time I Touch You” by Mondello'G x Distrion x Sarah De Warren. The two MediaStore files had identical SHA-256 digests. The reference was Skift EQ build 1039. The user confirmed matching controls. The Larrbi packet showed BASS+, bass 12.0, treble 11.2, 10 graphic bands, preamp 0, no ReplayGain or AutoEQ preamp, limiter on at 0 dB, no bypass.

## Diagnosis

The Flutter playback controller already passes app volume and fades to ExoPlayer. It sends `softwareMasterVolume=false` along with the app volume in dB. In the old code this also suppressed the DVC master. On the playing 48 kHz session the volume update reached native revision 6 with slot 9 at −2150 mB, slot 4 at 1 and slot 6 at 0. The 44.1 kHz standby session accepted the same Kotlin revision. The live effects rack on the playing session reported 1.0 for master gain. In the baseline capture, 1,755 of 2,199,006 monitored frames exceeded full scale after limiting. Maximum EQ output and limiter output were 4.250 and 1.301 respectively. The PCM writer saturated those samples.

Android 14 [EffectDynamicsProcessing.cpp](https://android.googlesource.com/platform/frameworks/av/+/refs/tags/android-14.0.0_r1/media/libeffects/dynamicsproc/EffectDynamicsProcessing.cpp) sends unity back to the mixer for the volume controller and keeps the stream level as channel output gain. [DPFrequency.cpp](https://android.googlesource.com/platform/frameworks/av/+/refs/tags/android-14.0.0_r1/media/libeffects/dynamicsproc/dsp/DPFrequency.cpp) applies the independent input and output gains even with the processing stages off. On the Xiaomi a 500 Hz tone at 0.025 peak gave the following AudioFlinger output levels.

| Step | DP input | Float32 | PCM16 |
|---|---:|---:|---:|
| 9 | effect off | −56.5 | −56.5 |
| 9 | 0 | −56.6 | −56.6 |
| 9 | +18 | −38.6 | −38.6 |
| 1 | +24 | −69.1 | |
| 1 | +48 | −45.1 | |

At step 1, −58.02 dB of stream gain and +48 dB of DP gain left only −10.02 dB of attenuation. With the native gain stuck at unity, material already limited to around −5 dB RMS would leave the HAL near −15 dB. The original burst was not replayed. The low-level tone verifies the gain arithmetic.

## Playback changes

- The playing and standby sessions each own a DP effect. Configuration checks effect control, input gain readback and enablement before the first PCM write. A failed or unsupported setup uses the ordinary no-DVC headroom. A session that starts unpaired stays unpaired until a new audio session. This avoids enabling positive gain over previously buffered unattenuated PCM.
- Paired sessions use a fixed +24 dB DP gain. The playback master and post-limiter divisor supply matching attenuation, even during bypass. A volume-key event changes the native settings only. A preset can no longer replace live DVC enablement or the app master. ExoPlayer retains app volume, fine volume, ReplayGain and fades.
- The local ARM64 reference maps volume indices to integer percentages and interpolates its non-speaker DVC curve. The JNI registration points to 0x2dc5c0, the interpolation routine to 0x2ddbbc and the first curve to 0x97844. At step 7, the target is −25.05 dB while Android supplies −29.47 dB. The native master is −19.58 dB and DP supplies +24 dB. At step 9, native master −17 dB, post-limiter attenuation 2.5 dB, DP +24 dB and Android −21.5 dB again sum to the target of −17 dB. Mute uses zero master gain.
- The existing four-frame peak limiter is unchanged. A stereo-linked gain stage protects the PCM writer when the limiter overshoots. It reduces the current block and releases over 100 ms. This can affect loud transients. Ordinary unclipped blocks at unity protection retain their waveform. No additional audio delay was added.
- Media3 previously multiplied the configured PCM buffer by the maximum playback speed of eight. For the wrapped PCM sink, the buffer is now sized at normal speed. The observed 48 kHz AudioTrack changed from 61,440 frames to 7,680. Skift EQ used 7,688 frames. The float output was retained.

## Measurement method

Only compare the active A2DP thread. On this route it was AudioOut_1D with 48 kHz PCM16 HAL and MiSound. The first sweep started at 30 seconds and held each step for roughly four seconds. The second sweep sought to 58.6 seconds at every step. Each value below is the energy mean of the last 2.25 seconds of fresh signal-power history at the step, in dB. Positive differences mean Larrbi was louder. Timestamp filtering excludes old history at mute. Playback seeks, codec latency and the HAL's approximately 50 ms aggregation prevent sample-exact alignment.

| Step | Skift EQ sweep | Larrbi sweep | Δ | Skift EQ repeat | Larrbi repeat | Δ |
|---:|---:|---:|---:|---:|---:|---:|
| 0 | Mute | Mute | — | Mute | Mute | — |
| 1 | -49.054 | -48.678 | 0.376 | -49.541 | -49.038 | 0.503 |
| 2 | -42.141 | -42.005 | 0.136 | -42.867 | -42.725 | 0.142 |
| 3 | -41.003 | -40.529 | 0.474 | -36.225 | -36.171 | 0.054 |
| 4 | -32.472 | -32.357 | 0.115 | -32.385 | -32.818 | -0.433 |
| 5 | -28.198 | -27.965 | 0.233 | -28.323 | -28.288 | 0.035 |
| 6 | -24.197 | -24.026 | 0.171 | -24.324 | -24.225 | 0.099 |
| 7 | -21.036 | -20.890 | 0.146 | -20.960 | -20.879 | 0.081 |
| 8 | -16.749 | -16.463 | 0.286 | -16.932 | -16.846 | 0.086 |
| 9 | -12.758 | -12.348 | 0.410 | -13.286 | -13.090 | 0.196 |
| 10 | -10.414 | -10.320 | 0.094 | -10.766 | -10.709 | 0.057 |
| 11 | -8.545 | -8.702 | -0.157 | -7.711 | -7.243 | 0.468 |
| 12 | -9.083 | -9.844 | -0.761 | -6.371 | -6.044 | 0.327 |
| 13 | -12.163 | -13.212 | -1.049 | -6.137 | -6.491 | -0.354 |
| 14 | -11.245 | -12.177 | -0.932 | -6.191 | -6.584 | -0.393 |
| 15 | -10.341 | -10.183 | 0.158 | -6.670 | -6.767 | -0.097 |

Across steps 1–15, mean absolute differences were 0.367 dB in the moving sweep and 0.222 dB in the repeated passage. Maximum absolute differences were 1.049 dB at step 13 and 0.503 dB at step 1, respectively. In the pre-fix build the same section at step 7 measured −35.533 dB against Skift EQ’s −21.036 dB.

The corrected 48 kHz player reported **zero over-range frames in 6,868,285 monitored frames** across both runs, including startup and transitions. Both player sessions attached. The active player had zero reported underruns at each step. At step 7 the repeated passage peaked at 0.446 before and after the four-frame limiter, leaving 7.01 dB of peak headroom. Across both runs the pre-limiter peak reached 2.447, the four-frame limiter output reached 1.289, and the protected PCM input peaked at 0.674. The same values need not occur in the same block. At step 15, settled windows on the repeat reached 0.063096 at PCM, consistent with the 24 dB transport attenuation.

These are measurements of the mixer's output power. They do not establish sample identity, intersample peak safety, Bluetooth codec behavior or acoustic equivalence. A zero count refers to frames above ±1 at the app's PCM writer. During a volume change Android can apply new output gain to audio already in the queue. A render window may span a revision boundary. Its revision and master describe the final block in that window.

## Repeatability

- Enable the diagnostic tag with `adb shell setprop log.tag.LarrbiGain DEBUG` before preparing a new track. Read `adb logcat -s LarrbiGain:D LarrbiDVC:I`. The control thread reports linear peak maxima in windows of at least 0.5 seconds. Set the tag back to its previous value after the test and create a fresh playback session.
- Confirm the live route, stream dB, session IDs, format, frame count, underruns and output histories with `adb shell dumpsys media.audio_flinger`. Exclude history entries that predate the step. For a muted stream check the stream attenuation and the settled native output. Leave the headphones off your ears during sweeps.
- The Android test suite includes `GainPathTest`, `DspAudioSinkTest`, `PresetResolverTest` and `PresetStoreTest`. The ARM64 `sound_lab_tests` run includes the original limiter slew, kick, mute, PCM guard, reset, bypass, stale update and per-step gain tests. Flutter suites are `skift_eq_features_test.dart` and `sound_lab_dsp_and_gestures_test.dart`.
- The measured phone used Android 14. The code checks availability and curve bounds on other devices. Direct playback on Android 15 and later, session loss, rapid routing changes, fast playback and acoustic headphone output remain unverified.
