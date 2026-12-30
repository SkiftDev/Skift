# Soundcore Q45 playback comparison

## Bluetooth update verified on the Space Q45

After the handoff and bass headroom changes, the phone was at 7/15. Both players were measured again over the same synchronized Bluetooth connection with *Every Time I Touch You*. Each reading covers 1.5 to 7 seconds after the seek command. The Android mixer was at 0 dB for both players. These measurements compare digital signal power. They do not establish acoustic loudness or identical EQ response.

| Seek point | Skift EQ, dBFS | Skift Bass+, dBFS | Skift minus Skift EQ |
|---|---:|---:|---:|
| 30.0 s | −6.962 | −7.142 | −0.180 dB |
| 50.0 s | −6.374 | −6.440 | −0.066 dB |
| 58.6 s | −6.074 | −6.015 | +0.059 dB |
| 95.0 s | −6.824 | −6.802 | +0.022 dB |

The largest absolute difference was 0.18 dB across four single runs. Seek timing varies by player. Skift's 85 diagnostic reports covered 2,058,155 frames with zero PCM overloads. The maximum logged input to the optional limiter was 0.975 and its output peak matched its input peak in every report.

The installed build's SHA-256 is `4f08f92ecd21833974a34f8f34739e2944e8c56f6f35ec4b67c09f83d3977465`. The phone also decoded 165 seconds of the same track for in-memory tests using the earlier 8/15 Bluetooth volume curve. Software after handoff, paired DVC and paired DVC with the limiter disabled each measured −6.923 dBFS over the analysis window, with a peak of 0.975 and no overload flags. This tested the session states without physically reconnecting the AUX cable. The simulated X20 sweep passed all 64 clipping cases and 300 bass-burst cases. The largest midrange change rounded to 0.00 dB. See [Bluetooth processing](SOUND_LAB_A2DP.md) for the signal path.

## Wired DVC update

With the Soundcore Q45 connected by AUX at 8/15, Skift Bass+ gained an average of 10.27 dB over the previous build. The largest difference from Skift EQ in the repeat comparison was 0.23 dB. These are digital signal power measurements on a Xiaomi 22101317C. They do not measure acoustic output or establish that the EQ curves sound identical.

| Seek point | Skift EQ repeat, dBFS | Updated Skift, dBFS | Skift minus Skift EQ | Change from previous Skift |
|---|---:|---:|---:|---:|
| 30.0 s | −18.57 | −18.34 | +0.23 dB | +9.87 dB |
| 58.6 s | −16.80 | −16.84 | −0.04 dB | +10.38 dB |
| 95.0 s | −18.14 | −18.05 | +0.09 dB | +10.57 dB |

Both players used the same track and the same 48 kHz line-out mixer. The repeat uses the 1.5–7 s measurement window described below. Skift EQ resumed its prior position on the first 30 s seek. That run was excluded and two successful repeats were averaged in linear power. The 58.6 s results also average two plays per app. Seek timing varies slightly, so differences of a few tenths of a decibel fall within the observed run-to-run variation.

On the installed debug APK (SHA-256 `749154de325b25dbc8aec2cab73dfc7e063772d95d253d5badbb917fad63be3e`), Skift reported −21.025 dB local mixer gain, +24 dB DynamicsProcessing gain and a 2.975 dB PCM pad. The master was −21.025 dB, with 0 dB preamp and no extra pre-limiter makeup. During playback the logged peak before the limiter reached 0.4881. The logged limiter gain stayed at unity and the PCM overrun count stayed at zero.

## Bluetooth regression checks

The phone stayed on AUX. For independent Bluetooth volume, the installed engine rendered the same passages in memory with the earlier Q45 local attenuation of 25.5 dB at 8/15. Results of −18.405, −16.806 and −17.910 dBFS match the pre-X20 build. The separate-volume option requires confirmation for the current Bluetooth connection. Leave it off when phone and device volume are linked.

The default A2DP path retained a full 24 dB pad. With simulated unity mixer gain all 64 X20 clipping cases passed. Across 300 bass burst cases the largest measured midrange change was 0.14 dB. These checks use the installed Kotlin and native code without sending test tones to the headphones.

## Bluetooth diagnosis before the handoff fix

The phone switched from AUX to the Soundcore Space Q45. Android reported A2DP, AVRCP absolute volume enabled, a nominal −25.5 dB at 8/15 and an actual music mixer gain of 0 dB. The local-attenuation simulation above does not describe this connection. Leave **Separate Bluetooth volume** off.

The same three passages were replayed in the existing Skift session, Skift EQ and a newly opened Skift session. The measurements use the same 1.5–7 s window as the AUX runs, with one confirmed play per cell. Values are digital output power in dBFS.

| Seek | Skift after unplugging AUX | Skift opened on Bluetooth | Skift EQ |
|---|---:|---:|---:|
| 30.0 s | −16.89 | −12.98 | −7.36 |
| 58.6 s | −15.07 | −11.18 | −5.80 |
| 95.0 s | −16.60 | −12.04 | −6.75 |

The existing session retained its AUX session ID after the controller released DynamicsProcessing. Without that effect Skift used the Bluetooth fallback. Restarting paired a new session with a full 24 dB pad. This recovered 4.12 dB on average but left a 5.43 dB gap. Fresh playback logs show an effective −17.52 dB preamp followed by +4.48 dB master correction. The limiter stayed at unity, with a maximum logged input peak of 0.800 and no reported PCM overloads.

### Earlier overload event

At 21:56:39.9 the phone's output rose sharply while the volume index remained 8. For the interval from 21:56:31.05 to 21:56:39.78, the phone recorded −16.29 dBFS. Decoding the local file and running the installed DSP in memory with the unpaired Bluetooth fallback produced −16.08 dBFS at the corresponding song position. From 21:56:40.05 to 21:56:46.35, the phone recorded −6.54 dBFS. An unpaired −6 dB headroom path produced −6.36 dBFS and reproduced the overload indication, with up to 4.69 dB of limiter reduction. The final PCM guard still bounded the rendered samples.

Missing route information, disabled DVC and an independent-volume selection on an unpaired session all produced the same second result in memory. Historical logs did not identify the trigger. No separate-volume boost was applied to the connected headphones during testing.

## Original investigation before wired DVC

Skift EQ wired output averaged 10.02 dB above Skift Bass+ across three passages. Skift Bass+ raised the level relative to bypass on each passage. The archived and X20-patched Skift DSP builds produced matching wired output in a separate in-memory comparison.

## Live wired playback

Android reported line-out, a 48 kHz mixer, −21 dB music stream gain and 0 dB left and right track gain for both players. Skift EQ used PCM16 with an active NXP Volume effect and displayed DVC, EQ, tone and limiter. Skift used float PCM and had no session Volume effect. Skift EQ visible EQ bands, preamp at 0 dB, 80% bass and 75% treble corresponded to Bass+ within display rounding. Skift reported bass 12.0, treble 11.2, preamp 0, Auto Preamp off, limiter on, no ReplayGain or AutoEQ offset, DVC inactive, −6 dB headroom and no post-limiter pad. The two local copies of *Every Time I Touch You* had identical SHA-256 digests.

| Seek point | Skift EQ EQ | Skift Bass+ | Skift bypass | Skift EQ advantage |
|---|---:|---:|---:|---:|
| 30.0 s | −18.76 | −28.20 | −32.12 | 9.44 dB |
| 58.6 s | −17.04 | −27.22 | −30.62 | 10.18 dB |
| 95.0 s | −18.17 | −28.62 | −33.58 | 10.45 dB |

Values are energy means in dBFS from the active AudioFlinger line-out thread's signal power history, 1.5 to 7 seconds after each seek command. The 58.6 s row averages the first two runs for each configuration in linear power. A third Skift run gave −27.25 dBFS. At 95 s the first Skift run had a stale final playback position, so the table uses the confirmed repeat. Timing is approximate because the apps seek and buffer differently. This measures digital output, not headphone SPL. The session effects were observed separately and their individual gains were not isolated.

## Comparing the two Skift engines

The phone decoded the same local MP3 using Android MediaCodec. A test program passed seven seconds of stereo PCM at each seek point to the Kotlin settings encoder and native DSP from each debug build. It did not play these test buffers through the headphones. The pre-X20 build used a 1004-value packet and the updated build used 1005. CRC32 covers each complete float output buffer. Level comparisons exclude the first 1.5 seconds.

| Seek point | Wired CRC32, both builds | Wired before / after, dBFS | Simulated BT before, dBFS | Simulated BT after, dBFS |
|---|---|---:|---:|---:|
| 30.0 s | 2764c00c | −7.3733 / −7.3733 | −18.405 | −38.258 |
| 58.6 s | e8ab87e5 | −6.1146 / −6.1146 | −16.806 | −36.780 |
| 95.0 s | 39b70ae0 | −7.2768 / −7.2768 | −17.910 | −37.365 |

The wired columns precede Android stream attenuation. Setting the wired reserve to 0 dB in memory changed the energy means by at most 0.18 dB. The PCM guard was already reaching 0.9999 peak with either setting.

The Bluetooth columns model a paired connection at 8/15 **with local attenuation**, including +24 dB session gain and −25.5 dB mixer gain as in the earlier Q45 setup. Under that assumption the X20 fix reduces output by 19.46–19.97 dB. The current Bluetooth mode was not measured because the phone stayed on AUX. A unity mixer, as previously observed with the X20, would overload with the old compensation.

In these builds the wired path reached its output ceiling before Android attenuated the signal. The wired DVC update above accounts for local mixer attenuation while retaining protection on absolute-volume connections.
