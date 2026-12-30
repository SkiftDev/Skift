# Skift audio regression guide

Use this manual checklist before releasing changes that can affect playback level, clipping, tone, routing or timing. It covers EQ, Sound Lab, presets, Direct Volume Control (DVC), Android audio effects, the audio sink, DSP, ReplayGain, normalization, crossfade, spatial audio, resampling, USB output and bit-perfect playback. Repeat the relevant checks after Android, player library or device firmware changes.

**Release decision.** Hold an affected release for reproducible hard clipping, sudden gain jumps, failed mute, persistent overload, audible pumping or a failed comparison below. Record missing evidence as **untested**. A simulated pass covers the DSP scenario only. Keep physical device checks open until someone runs them. This document describes manual review and adds no automated release gate.

## 1. Acceptance criteria

| Check | Pass condition |
|---|---|
| Output integrity | Zero non-finite samples, clipped frames or samples above full scale after accounting for session gain and actual mixer gain. Inspect peaks before any saturating PCM conversion. |
| Bluetooth peak protection | For the synchronized Bass+ reference with Auto Preamp off, the protected sample peak is at most 0.975, allowing 0.000001 for floating-point rounding. The user limiter can be on or off. |
| Bass and vocals | The absolute change of the 1 kHz reference during and after each bass burst is below 0.5 dB. No audible vocal pumping, crackle or abrupt recovery on the music passages. |
| Skift EQ comparison | At each matched seek point, Skift's mean digital output power is within ±1.0 dB of Skift EQ on the same route. Check each passage individually. |
| Overload indication | No overload flags, post-limiter overrun or sustained limiter reduction on the reference passages at the default 0 dB threshold. A deliberately lower threshold may engage the limiter. |
| Handoff and reconnect | No unexpected surge, persistent volume drop, stale device setting or requirement to restart the app. Once settled, the destination is within ±1.0 dB of a fresh start on that same destination at the same settings. |
| Volume and mute | Every supported step is stable. Mute is silent after queued audio drains. Unmuting and changing volume must not produce a burst. |
| Bypass and timing | Bypass preserves the source at the intended playback volume. No missing intro, truncated tail, duplicated samples, new gap or stale warning after pause, seek or track change. |

These are regression targets. The numbers in section 5 are observations from particular builds. Digital sample peaks, mean power in dBFS, true peaks in dBTP and acoustic output at the ear are different measurements. Record true peak separately if available. Matching mean power alone cannot establish identical sound quality.

## 2. Route and gain rules

Determine the active **media output** and its current volume behavior whenever the route, session or volume changes. The same Q45 has used both synchronized and independent volume. A device name, a Bluetooth connection or a nominal volume curve alone cannot establish downstream attenuation.

| Output | Expected handling | What to verify |
|---|---|---|
| Phone speaker | Use the phone's normal media volume path. | No inherited headset boost, pad, device preset or independent-volume confirmation. |
| Wired headset, headphones or analog line-out | When a session effect is paired, use only the available local mixer attenuation, capped at 24 dB. | Recognize line-out as well as headset routes. Check actual attenuation, DVC pairing and bypass. |
| Synchronized Bluetooth A2DP | Assume the mixer can send at 0 dB at any volume step. Leave **Separate Bluetooth volume** off. | A paired +24 dB effect has a matching 24 dB PCM pad. Software-only playback has neither. Both use the same software gain calculation. |
| Independent Bluetooth A2DP | Use local attenuation only after confirming that phone and device volume controls are independent. | Lower the volume before enabling the option. Confirmation applies only to the current port and clears on disconnect or rerouting. |
| Unknown Bluetooth behavior | Use the protected synchronized path. | Missing or late route information must never grant extra mixer headroom. |
| USB DAC or USB headset | Identify Android mixer, hardware volume and bit-perfect state separately. | Check for duplicate gain, unintended DSP and inherited analog or A2DP compensation. Verify sample rate and format in bit-perfect mode. |

### Gain accounting

- Keep the preset's EQ, tone and manual preamp independent of route compensation. Apply app volume, ReplayGain, AutoEQ gain, track fades and normalization once each. Check both players during a crossfade.
- Android DynamicsProcessing (DP) belongs to a specific audio session. Attach positive gain only when the matching PCM attenuation is ready before playback. Never attach it late to an already buffered stream. Release the local boost on reroute and refresh both the playing and standby players.
- For nonzero samples, add the following terms in dB to estimate the final peak from the signal immediately before the transport pad.

  `final peak = protected peak − PCM pad + actual DP gain + actual mixer gain`

  Include any additional active track or output gain separately. If the measurement is already after the pad, omit the subtraction. For the wired reference, +24 − 2.975 − 21.025 = 0 dB. For synchronized Bluetooth, +24 − 24 + 0 = 0 dB. Without DP, the corresponding Bluetooth transport gain is 0 dB.
- Bypass, disabled DVC, mute or missing level data must cancel any still-attached +24 dB boost. An unpaired session must never retain an unmatched pad. The software-only Bluetooth path bounds combined pre-limiter volume correction to 9 dB.
- Keep bass peak protection independent of the optional limiter. Maintain quieter manual preamps and Auto Preamp's full-response budget. Avoid raising the entire mix to compensate for a route error.
- The current boosted Bluetooth path separates the low band using two 1 ms moving averages, looks ahead 2 ms and releases with a 35 ms time constant. Reduce bass first. Use broadband reduction only for peaks the low band cannot handle. The limiter and meter follow this adjustment, ahead of the final PCM guard.
- At 48 kHz, the added delay is 143 frames plus 144 PCM guard frames, or 287 frames total. Use the engine's reported latency at each rate. Trim startup padding and drain the full tail, including in bypass.

## 3. Reference setup

1. Record the build identifier or APK SHA-256, phone, Android build, player versions, audio device and firmware, connection mode, codec, sample rate, PCM format, active system effects and volume settings. Save the original player settings and playback positions.
2. Begin with playback paused and a low volume. Keep headphones off ears during gain and route tests. Run full-scale tones and all-step sweeps in memory or through an isolated measurement setup. Never play a maximum-level sweep into worn headphones or a live speaker.
3. Use the same local recording of *Every Time I Touch You* by Mondello'G x Distrion x Sarah De Warren in both apps. Verify file hashes when using separate copies. A different master or streaming normalization invalidates the historical comparison. Also listen to a quiet vocal passage, a strong kick, sustained bass and a dense section.
4. Use the same output, volume step, device volume, codec, system EQ and spatial settings throughout each A/B pair. Play one app at a time. Disable unrelated fades, normalization, ReplayGain, AutoEQ offsets, volume boost and other enhancements for the reference run. Check that automatic device or song presets have not overridden the active curve.
5. Select **Bass+** in Skift with global bypass off and DVC on. Match Skift EQ controls as closely as possible and record any differences. The original reference used Skift EQ build 1039, 0 dB preamp, approximately 80% bass and 75% treble.

| Skift reference setting | Value |
|---|---|
| Preset and mode | `bass_plus`, graphic EQ, 10 default bands, tone enabled |
| Bands in dB, lowest to highest | −2.9, +4.3, +7.8, +4.2, −2.0, +3.7, +7.6, +3.6, −1.3, +3.3 |
| Bass | +12.0 dB, 90 Hz, Q 0.8 |
| Treble | +11.2 dB, 10 kHz, Q 0.6 |
| Preamp | 0 dB, Auto Preamp off |
| Optional limiter | On, threshold 0 dB, scaled threshold off |
| No-DVC headroom | −6 dB for the fallback comparison |

## 4. Manual test procedure

### A. Measure each steady route

- [ ] Start Skift with the destination already connected. Record the active session ID, route, DP ownership, DVC mode, nominal volume curve, actual mixer gain, track gains and PCM pad. Repeat with Skift EQ on the same route.
- [ ] Play, then seek to **30.0, 50.0, 58.6 and 95.0 seconds**. The 50 s seek includes the earlier overload event. Verify the reported position advances from the requested point. Discard a stale seek or a run interrupted by another source, a route change or a volume change.
- [ ] Capture the active AudioFlinger output thread's signal power history from **1.5 to 7.0 seconds after each seek**. Match the active track, session, timestamps and output device. Exclude old history. If the device does not expose power, use calibrated digital capture or mark the numeric comparison unmeasured.
- [ ] For equally spaced dBFS power readings, calculate `10 × log10(mean(10^(reading / 10)))`. Combine repeated runs in linear power. Compute `Skift − Skift EQ` per passage. Repeat inconsistent or borderline results and keep the raw readings and any exclusion reasons.
- [ ] Check the native pre-limiter and post-limiter peaks, gain reduction, overrun count and final output after transport gain. Listen separately at a comfortable volume for distortion, missing bass, vocal dips and clicks.
- [ ] Repeat Skift with the limiter off, then with DVC off. Change one control at a time. Check EQ bypass, flat EQ, a quiet manual preamp, Auto Preamp and a deliberately lowered limiter threshold. Restore the reference settings between cases.

### B. Change routes without restarting

For each transition, measure the destination first from a fresh launch. Then repeat the same passage after switching from the source without restarting Skift. Compare the two destination readings. The phone can remember different volume steps on different outputs.

- [ ] Q45 AUX → Q45 Bluetooth and Q45 Bluetooth → Q45 AUX.
- [ ] Q45 Bluetooth → W-KING X20 and X20 → Q45 Bluetooth. Verify the separate-volume option clears and the correct preset loads.
- [ ] Disconnect to the phone speaker, reconnect the same device and connect a different device. Include USB attach and detach when supported.
- [ ] Repeat while paused and while playing at a low level. Respect the app's pause-on-unplug behavior. Check immediately, again around 350 ms and 1.5 s while routing settles, and after the next song starts.
- [ ] Test a reused session, a new session and an unavailable DP effect. Confirm that changing the volume or restarting is never needed to recover the expected level.
- [ ] Seek, skip, pause, resume, mute and unmute. Test a crossfade with two active players and a preloaded silent player. Confirm that only audible players contribute to overload warnings.
- [ ] Restore the original settings, disable temporary diagnostics and leave test playback paused. Confirm the saved preset and connection behavior after a normal relaunch.

### C. Verify the DSP in isolation

Use in-memory captures to separate gain errors from device behavior. Record both 44.1 and 48 kHz results with the optional limiter enabled and disabled. Cover every volume step supported by the reference curve, including mute.

| Scenario | Reference method |
|---|---|
| X20 clipping | Render a 0.95-peak 55 Hz sine for 49,152 stereo frames. Model +24 dB DP and a 0 dB mixer. Check all 16 steps, including mute, at two rates and two limiter settings for 64 cases. |
| Bass pumping | Mix a 0.1-peak 1 kHz reference with 0.7-peak bass bursts at 40, 55, 80, 100 and 125 Hz. Use a 1.2 s buffer with a burst from 0.30 to 0.70 s and 10 ms ramps. Test 15 non-muted steps, two rates and two limiter settings for 300 cases. |
| Midrange measurement | Put bass in phase and the 1 kHz tone in opposite polarity across channels. Recover the reference with `(left − right) / 2`. Compare mean square over 0.20–0.30 s, 0.50–0.60 s and 1.00–1.10 s. Also check short windows through the attack and recovery for brief dips. |
| Handoff | Render the same PCM with paired DP plus the pad and with software only. Compare after transport gain. The native mixed 55 Hz and 6.7 kHz test requires agreement within 0.000001 of full scale, including with different limiter settings. |
| Continuity and timing | Check transient peaks during release, different decoder buffer sizes, live parameter updates, resampling, bypass and end-of-stream drainage. Preserve stereo balance and frame count. |

## 5. Recorded baselines and known failures

The reference phone was a Xiaomi 22101317C running Android 14 with a 48 kHz mixer. All table values are mean digital power in dBFS. Compare within each pair of columns. AUX and Bluetooth used different mixer gains and volume steps.

| Seek | Q45 Bluetooth Skift EQ, 7/15 | Q45 Bluetooth Skift, 7/15 | Q45 AUX Skift EQ, 8/15 | Q45 AUX Skift, 8/15 |
|---|---:|---:|---:|---:|
| 30.0 s | −6.962 | −7.142 | −18.57 | −18.34 |
| 50.0 s | −6.374 | −6.440 | Unmeasured | Unmeasured |
| 58.6 s | −6.074 | −6.015 | −16.80 | −16.84 |
| 95.0 s | −6.824 | −6.802 | −18.14 | −18.05 |

- **Live Bluetooth, final debug APK** `4f08f92ecd21833974a34f8f34739e2944e8c56f6f35ec4b67c09f83d3977465`. The maximum difference was 0.18 dB. Across 85 diagnostic reports and 2,058,155 frames, Skift logged zero PCM overloads. Pre-limiter and post-limiter peaks matched, with a maximum of 0.975.
- **Live AUX, earlier wired debug APK** `749154de325b25dbc8aec2cab73dfc7e063772d95d253d5badbb917fad63be3e`. The maximum difference was 0.23 dB. Treat this as the wired reference for a fresh test of later builds.
- **In-memory checks on the final Bluetooth build.** The 165 s track render using the earlier 8/15 curve measured −6.923 dBFS with software only, with paired DP and with paired DP plus the limiter disabled. All three peaked at 0.975 with no overload flags. The 64 simulated X20 cases had zero clipped frames. The largest midrange change in the 300 burst cases rounded to 0.00 dB.
- **Physical coverage still to confirm.** The final Bluetooth build was tested live on the Q45. The X20 sweep and handoff comparison used simulated signal paths. Repeat actual cable changes, X20 playback, independent Bluetooth, phone speaker and USB checks on the release candidate. Never infer a physical pass from the in-memory results.

### Recognize a recurrence

| Symptom | First checks |
|---|---|
| Hard clipping at a low Bluetooth step | On the X20 at 2/15 the nominal curve was −53 dB while the mixer applied 0 dB. Check for a missing 24 dB pad, stale local-volume permission or late DP attachment. |
| AUX roughly 10 dB quieter than Skift EQ | Check line-out detection, actual mixer attenuation, missing DVC pairing and a redundant preamp cut before Android volume. |
| Bluetooth level changes after restarting | Before the fix the Q45 trailed Skift EQ by about 9.55 dB after unplugging AUX and 5.43 dB after restart. Compare session ownership, the software path, pad and master correction. |
| Sudden jump or overload near 50–58 s | The earlier event matched an unpaired −6 dB headroom path in memory. Its exact trigger was unresolved. Capture route changes, active preset, DVC state and the applied render revision before restarting or touching volume. |
| Vocals duck on kick hits | Measure the isolated midrange, bass reduction and broadband gain separately. Check static preamp, compressor, optional limiter and PCM guard. |
| Overload warning with no obvious distortion | Compare limiter threshold crossings, post-limiter overrun, final PCM samples and mixer output. The warning alone cannot prove hard clipping. Check for stale paused-player readings. |

## 6. Evidence and sign-off

For Android diagnostics, use the active media session for position, Android audio service state for routing and volume behavior, and AudioFlinger for actual track and mixer gains. In a debug build, use `SkiftDVC` for session pairing and `SkiftGain` for the applied render plan. Match the player ID, session ID, rate, revision and timestamps. In gain traces, `masterMb` is in millibels, `postDb` is the positive pad amount, and `preGain` and `master` are linear gains. The `lim` field indicates enablement. Use the gain-reduction meter and `preLim` versus `postLim` for actual limiter activity. The `over` counter alone cannot catch clipping introduced downstream.

Copy this record into the release notes or issue for each run. Keep historical failures and document the reason for any new baseline.

| Field | Record |
|---|---|
| Run | Date, tester, commit or build, APK digest and change under review |
| Hardware | Phone, OS, endpoint, firmware, route, codec, format, rate, phone and device volume |
| Playback | Source digest, player versions, preset, overrides, DVC, limiter, other effects |
| Gain path | Session IDs, paired or software, nominal and actual mixer gain, master, DP and pad |
| Measurements | Seek, verified position, window, Skift EQ and Skift power, difference, peak, overload count, gain reduction, midrange change |
| Coverage | Live or simulated, route transition, cold start, reconnect, listener observations and missing cases |
| Decision | Pass, fail or untested per case, evidence location, follow-up owner and retest result |

### Related records and implementation

- [Q45 comparison and incident history](Q45_AUX_COMPARISON.md) and [Sound Lab A2DP verification](SOUND_LAB_A2DP.md)
- [Bass+ preset](../lib/core/models/audio_fx_state.dart), [route and session ownership](../android/app/src/main/kotlin/com/skift/app/dsp/DvcController.kt), [parameter encoding](../android/app/src/main/kotlin/com/skift/app/dsp/NativeSoundLab.kt) and [Android audio sink](../android/app/src/main/kotlin/com/skift/app/dsp/DspAudioSink.kt)
- [DSP gain plan](../android/app/src/main/cpp/sound_lab/engine.cpp), [effects order](../android/app/src/main/cpp/sound_lab/effects.cpp), [bass and PCM protection](../android/app/src/main/cpp/sound_lab/limiter.cpp) and [JNI validation](../android/app/src/main/cpp/sound_lab/sound_lab_jni.cpp)
- [Android gain cases](../android/app/src/test/kotlin/com/skift/app/dsp/GainPathTest.kt), [native playback cases](../android/app/src/main/cpp/sound_lab/tests/playback_test.cpp) and [Flutter meter and connection cases](../test/native_eq_response_test.dart)
