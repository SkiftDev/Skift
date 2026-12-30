package com.skift.app.dsp

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessingPipeline
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.util.UnstableApi
import com.google.common.collect.ImmutableList
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

class SkiftDspCoreTest {

    private fun makeStereoSine(
        sampleRate: Int,
        freqHz: Double,
        frames: Int,
        amp: Float = 0.6f,
    ): FloatArray {
        val buf = FloatArray(frames * 2)
        for (i in 0 until frames) {
            val s = (sin(2.0 * PI * freqHz * i / sampleRate) * amp).toFloat()
            buf[i * 2] = s
            buf[i * 2 + 1] = s
        }
        return buf
    }

    private fun rms(buf: FloatArray, startFrame: Int = 0, frameCount: Int = buf.size / 2): Float {
        var sumSq = 0.0
        val end = minOf(buf.size / 2, startFrame + frameCount)
        val n = maxOf(1, end - startFrame)
        for (i in startFrame until end) {
            val l = buf[i * 2]
            val r = buf[i * 2 + 1]
            sumSq += l * l + r * r
        }
        return sqrt(sumSq / (n * 2.0)).toFloat()
    }

    private fun channelRms(buf: FloatArray, channel: Int): Float {
        var sumSq = 0.0
        val frames = buf.size / 2
        for (i in 0 until frames) {
            val v = buf[i * 2 + channel]
            sumSq += v * v
        }
        return sqrt(sumSq / maxOf(1, frames)).toFloat()
    }

    @Test
    fun reverbTailAudiblyRingsOutWhenMusicSuddenlyPauses() {
        val sr = 48000
        val core = SkiftDspCore(sr)
        core.updateParams(
            SkiftDspParams(
                reverbSpace = "hall",
                reverbWet = 0.55f,
                reverbDecaySec = 2.8f,
                reverbPreDelayMs = 20f,
                reverbHfDampingHz = 8000f,
            )
        )

        // Feed 0.35s of rich harmonic music-like audio, then suddenly pause!
        val burstFrames = (sr * 0.35).toInt()
        val burst = FloatArray(burstFrames * 2)
        for (i in 0 until burstFrames) {
            val s = (
                0.35 * sin(2.0 * PI * 220.0 * i / sr) +
                    0.25 * sin(2.0 * PI * 440.0 * i / sr) +
                    0.20 * sin(2.0 * PI * 880.0 * i / sr)
                ).toFloat()
            burst[i * 2] = s
            burst[i * 2 + 1] = s
        }
        core.processStereo(burst, burstFrames)

        // Now music is suddenly paused: render pure tail blocks (0 dry input)
        val blockFrames = 4800 // 100 ms per block
        val tailBuf = FloatArray(blockFrames * 2)
        val blockRms = FloatArray(25) // 2.5 seconds of pause tail
        for (b in blockRms.indices) {
            blockRms[b] = core.processTailStereo(tailBuf, blockFrames)
            for (sample in tailBuf) {
                assertTrue("Tail sample must remain finite", sample.isFinite())
                assertTrue("Tail sample must stay within [-1, 1]", abs(sample) <= 1.001f)
            }
        }

        // Immediately after pause (0..300ms), tail must be clearly audible (> 0.04 RMS / > -28 dBFS)
        val earlyRms = (blockRms[0] + blockRms[1] + blockRms[2]) / 3f
        val midRms = (blockRms[8] + blockRms[9] + blockRms[10]) / 3f
        val lateRms = (blockRms[22] + blockRms[23] + blockRms[24]) / 3f

        assertTrue("Reverb tail must be clearly audible right after pause (got $earlyRms)", earlyRms > 0.04f)
        assertTrue("Reverb tail must still sustain around 1s after pause (got $midRms)", midRms > 0.005f)
        assertTrue("Reverb tail must decay smoothly over time ($earlyRms > $midRms > $lateRms)", earlyRms > midRms && midRms > lateRms)
    }

    @Test
    fun reverbSpacesAndDecayTimesDifferMeasurably() {
        val sr = 48000

        fun measureLateTail(space: String, decaySec: Float): Float {
            val core = SkiftDspCore(sr)
            core.updateParams(
                SkiftDspParams(
                    reverbSpace = space,
                    reverbWet = 0.6f,
                    reverbDecaySec = decaySec,
                    reverbPreDelayMs = 10f,
                    reverbHfDampingHz = 9000f,
                )
            )
            val burst = makeStereoSine(sr, 440.0, sr / 4, 0.7f)
            core.processStereo(burst, sr / 4)

            val block = FloatArray(4800 * 2)
            var rmsAt1200ms = 0f
            for (b in 0 until 13) {
                rmsAt1200ms = core.processTailStereo(block, 4800)
            }
            return rmsAt1200ms
        }

        val roomLate = measureLateTail("room", 1.0f)
        val cathedralLate = measureLateTail("cathedral", 5.2f)
        val plateLate = measureLateTail("plate", 2.1f)
        val reverseLate = measureLateTail("reverse", 3.4f)

        assertTrue("Cathedral 5.2s ($cathedralLate) must sustain much longer than Room 1.0s ($roomLate)", cathedralLate > roomLate * 2.5f)
        assertTrue("Plate reverb must produce audible tail ($plateLate)", plateLate > 0.002f)
        assertTrue("Reverse Space reverb must produce audible tail ($reverseLate)", reverseLate > 0.004f)
    }

    @Test
    fun reverbHfDampingAttenuatesHighFrequenciesInTail() {
        val sr = 48000

        fun tailEnergyForHighTone(dampHz: Float): Float {
            val core = SkiftDspCore(sr)
            core.updateParams(
                SkiftDspParams(
                    reverbSpace = "hall",
                    reverbWet = 0.6f,
                    reverbDecaySec = 2.8f,
                    reverbPreDelayMs = 0f,
                    reverbHfDampingHz = dampHz,
                )
            )
            val burst = makeStereoSine(sr, 6000.0, sr / 5, 0.7f)
            core.processStereo(burst, sr / 5)
            val block = FloatArray(4800 * 2)
            var e = 0f
            for (b in 0 until 5) {
                e = core.processTailStereo(block, 4800)
            }
            return e
        }

        val darkTail = tailEnergyForHighTone(1000f)
        val brightTail = tailEnergyForHighTone(15000f)
        assertTrue("Bright damping ($brightTail) must retain more 6kHz energy than dark damping ($darkTail)", brightTail > darkTail * 1.4f)
    }

    @Test
    fun masterBypassSilencesTailAndPassesAudioUnchanged() {
        val sr = 48000
        val core = SkiftDspCore(sr)
        core.updateParams(
            SkiftDspParams(
                masterBypass = true,
                reverbWet = 0.8f,
                bassGainDb = 12f,
                overdrive = 0.9f,
            )
        )
        val dry = makeStereoSine(sr, 440.0, 2048, 0.5f)
        val processed = dry.copyOf()
        core.processStereo(processed, 2048)

        for (i in dry.indices) {
            assertEquals(dry[i], processed[i], 1e-6f)
        }

        val tail = FloatArray(1024 * 2)
        val tailRms = core.processTailStereo(tail, 1024)
        assertEquals(0f, tailRms, 1e-6f)
    }

    @Test
    fun stereoDelayPingPongEchoesAndDrainsOnPause() {
        val sr = 48000
        val core = SkiftDspCore(sr)
        core.updateParams(
            SkiftDspParams(
                delayPingPong = true,
                delayMix = 0.7f,
                delayTimeMs = 100f,
                delayFeedback = 0.65f,
                delayToneHz = 8000f,
            )
        )
        // 50ms burst
        val burst = makeStereoSine(sr, 660.0, 2400, 0.7f)
        core.processStereo(burst, 2400)

        // Drain 400ms after pause -> echoes must ring out
        val tail = FloatArray(4800 * 4 * 2)
        val tailRms = core.processTailStereo(tail, 4800 * 4)
        assertTrue("Ping-pong delay tail should ring out on pause (rms=$tailRms)", tailRms > 0.03f)
    }

    @Test
    fun toneShaperGraphicEqAutoEqAndSweepFilterShapeSpectrum() {
        val sr = 48000
        val frames = 8192

        // 1. Tone Shaper Bass Shelf (+10 dB @ 120 Hz) boosts 80 Hz tone
        val bassCore = SkiftDspCore(sr)
        bassCore.updateParams(SkiftDspParams(bassGainDb = 10f, bassFreqHz = 120f))
        val lowDry = makeStereoSine(sr, 80.0, frames, 0.25f)
        val lowBoosted = lowDry.copyOf()
        bassCore.processStereo(lowBoosted, frames)
        assertTrue(
            "Bass shelf +10dB should boost 80Hz RMS",
            rms(lowBoosted, 2048, 4096) > rms(lowDry, 2048, 4096) * 1.8f,
        )

        // 2. 10-Band Graphic EQ (+10 dB @ band 5 = 1 kHz) boosts 1 kHz tone
        val eqCore = SkiftDspCore(sr)
        val bands = FloatArray(10).also { it[5] = 10f }
        eqCore.updateParams(SkiftDspParams(eqBandsDb = bands))
        val midDry = makeStereoSine(sr, 1000.0, frames, 0.2f)
        val midBoosted = midDry.copyOf()
        eqCore.processStereo(midBoosted, frames)
        assertTrue(
            "1kHz EQ band +10dB should strongly boost 1kHz sine",
            rms(midBoosted, 2048, 4096) > rms(midDry, 2048, 4096) * 2.2f,
        )

        // 3. Headphone AutoEQ (+5 dB @ 32 Hz) boosts sub-bass
        val autoEqCore = SkiftDspCore(sr)
        val autoBands = FloatArray(10).also { it[0] = 5f }
        autoEqCore.updateParams(SkiftDspParams(autoEqBandsDb = autoBands))
        val subDry = makeStereoSine(sr, 35.0, frames, 0.25f)
        val subBoosted = subDry.copyOf()
        autoEqCore.processStereo(subBoosted, frames)
        assertTrue(
            "AutoEQ sub-bass curve should lift 35Hz energy",
            rms(subBoosted, 2048, 4096) > rms(subDry, 2048, 4096) * 1.35f,
        )

        // 4. Sweep Low-Pass Filter heavily attenuates 8 kHz when cutoff is low
        val lpCore = SkiftDspCore(sr)
        lpCore.updateParams(SkiftDspParams(filterType = "lowpass", filterCutoffNorm = 0.35f, filterResonanceQ = 1f))
        val hiDry = makeStereoSine(sr, 8000.0, frames, 0.5f)
        val hiFiltered = hiDry.copyOf()
        lpCore.processStereo(hiFiltered, frames)
        assertTrue(
            "Lowpass filter should cut 8kHz heavily",
            rms(hiFiltered, 2048, 4096) < rms(hiDry, 2048, 4096) * 0.15f,
        )

        // 5. Sweep High-Pass Filter heavily attenuates 80 Hz when cutoff is high
        val hpCore = SkiftDspCore(sr)
        hpCore.updateParams(SkiftDspParams(filterType = "highpass", filterCutoffNorm = 0.65f, filterResonanceQ = 1f))
        val loFiltered = lowDry.copyOf()
        hpCore.processStereo(loFiltered, frames)
        assertTrue(
            "Highpass filter should cut 80Hz heavily",
            rms(loFiltered, 2048, 4096) < rms(lowDry, 2048, 4096) * 0.15f,
        )
    }

    @Test
    fun modulationDriveSpatialCompressorAndTapeModulesProcessAudio() {
        val sr = 48000
        val frames = 12000

        // Overdrive + Bitcrusher + Chorus alter clean sine
        val driveCore = SkiftDspCore(sr)
        driveCore.updateParams(SkiftDspParams(overdrive = 0.7f, bitcrusher = 0.5f, chorusMix = 0.5f))
        val dry = makeStereoSine(sr, 330.0, frames, 0.5f)
        val driven = dry.copyOf()
        driveCore.processStereo(driven, frames)
        var maxDiff = 0f
        for (i in dry.indices) maxDiff = maxOf(maxDiff, abs(dry[i] - driven[i]))
        assertTrue("Drive/Bitcrusher/Chorus must noticeably process waveform", maxDiff > 0.15f)

        // Stutter Gate reduces average RMS compared to ungated signal
        val stutterCore = SkiftDspCore(sr)
        stutterCore.updateParams(SkiftDspParams(stutterShape = "square", stutterDepth = 0.9f, stutterRateHz = 8f))
        val gated = dry.copyOf()
        stutterCore.processStereo(gated, frames)
        assertTrue("Square stutter gate should chop RMS down", rms(gated) < rms(dry) * 0.8f)

        // Spatial Stereo Pan hard-left concentrates energy in Left channel
        val panCore = SkiftDspCore(sr)
        panCore.updateParams(SkiftDspParams(stereoPan = -1f))
        val panned = dry.copyOf()
        panCore.processStereo(panned, frames)
        assertTrue("Hard left pan should place energy in Left channel", channelRms(panned, 0) > channelRms(panned, 1) * 10f)

        // Spatial 8D Orbit creates L/R difference on mono signal
        val orbitCore = SkiftDspCore(sr)
        orbitCore.updateParams(SkiftDspParams(spatial8d = true, orbit8dSpeedHz = 1.0f))
        val orbited = dry.copyOf()
        orbitCore.processStereo(orbited, frames)
        var lrDiff = 0f
        for (i in 0 until frames) lrDiff += abs(orbited[i * 2] - orbited[i * 2 + 1])
        assertTrue("8D Spatial Orbit should produce stereo ILD/ITD separation", lrDiff / frames > 0.05f)

        // Stereo Width = 0 collapses stereo signal to mono (L == R)
        val monoCore = SkiftDspCore(sr)
        monoCore.updateParams(SkiftDspParams(stereoWidth = 0f))
        val stereoSig = FloatArray(2048 * 2)
        for (i in 0 until 2048) {
            stereoSig[i * 2] = 0.6f
            stereoSig[i * 2 + 1] = -0.2f
        }
        monoCore.processStereo(stereoSig, 2048)
        for (i in 0 until 2048) {
            assertEquals(stereoSig[i * 2], stereoSig[i * 2 + 1], 1e-5f)
        }

        // Dynamics Compressor engages gain reduction on hot signal
        val compCore = SkiftDspCore(sr)
        compCore.updateParams(
            SkiftDspParams(
                compMix = 1f,
                compThresholdDb = -24f,
                compRatio = 8f,
                compMakeupDb = 0f,
                compAttackMs = 2f,
                compReleaseMs = 100f,
            )
        )
        val hot = makeStereoSine(sr, 440.0, frames, 0.85f)
        val compressed = hot.copyOf()
        compCore.processStereo(compressed, frames)
        assertTrue("Compressor should report positive gain reduction dB", compCore.lastGainReductionDb > 6f)
        assertTrue("Compressor without makeup should reduce RMS", rms(compressed, 2048, 8000) < rms(hot, 2048, 8000) * 0.6f)

        // Vinyl crackle generates subtle texture even on silence
        val vinylCore = SkiftDspCore(sr)
        vinylCore.updateParams(SkiftDspParams(vinylCrackle = 0.8f))
        val silence = FloatArray(sr * 2)
        vinylCore.processStereo(silence, sr)
        assertTrue("Vinyl crackle should synthesize warm noise/pops", rms(silence) > 0.001f)
        assertFalse("Vinyl crackle must not clip", rms(silence) > 0.25f)
    }

    @Test
    fun volumeMaximizerCleanlyBoostsQuietSignalWithoutDistortion() {
        val sr = 48000
        val frames = sr / 2 // 500 ms so 5ms look-ahead + 18ms ramp fully settle
        val dry = makeStereoSine(sr, 440.0, frames, amp = 0.125f) // -18 dBFS quiet passage
        val boosted = dry.copyOf()

        val core = SkiftDspCore(sr)
        core.updateParams(SkiftDspParams(volumeBoost = 2.0f))
        core.processStereo(boosted, frames)

        // Steady-state window after look-ahead & ramp settle (100ms..450ms)
        val dryRms = rms(dry, 4800, 16800)
        val boostedRms = rms(boosted, 4800, 16800)
        val ratio = boostedRms / dryRms
        assertTrue(
            "200% volume boost on -18 dBFS sine should strongly lift RMS cleanly, got $ratio",
            ratio in 2.4f..3.3f,
        )

        var peak = 0f
        var maxLrDiff = 0f
        for (i in 4800 until frames) {
            val l = boosted[i * 2]
            val r = boosted[i * 2 + 1]
            assertTrue("Sample must remain finite", l.isFinite() && r.isFinite())
            peak = maxOf(peak, abs(l), abs(r))
            maxLrDiff = maxOf(maxLrDiff, abs(l - r))
        }
        assertTrue("Quiet boosted sine peak should stay well below ceiling, got $peak", peak in 0.30f..0.46f)
        assertTrue("Stereo-linked maximizer must preserve exact L/R balance, diff=$maxLrDiff", maxLrDiff < 1e-5f)
    }

    @Test
    fun volumeMaximizerAudiblyBoostsRealPeakNormalizedMasteredMusicWithKickTransients() {
        val sr = 48000
        val frames = sr // 1.0 second of simulated mastered pop track
        val dry = FloatArray(frames * 2)
        // Musical body (-12 dBFS vocal/synth chords) PLUS full-scale 0.96 kick hits every 250ms
        for (i in 0 until frames) {
            val vocal = (0.18 * sin(2.0 * PI * 440.0 * i / sr) + 0.12 * sin(2.0 * PI * 1320.0 * i / sr)).toFloat()
            val beatPos = i % (sr / 4) // 120 BPM kick every 250ms
            val kick = if (beatPos < 720) { // 15ms kick transient hitting ~0.95 peak
                val env = 1f - (beatPos / 720f)
                (sin(2.0 * PI * 75.0 * beatPos / sr) * 0.72 * env).toFloat()
            } else {
                0f
            }
            val s = (vocal + kick).coerceIn(-0.98f, 0.98f)
            dry[i * 2] = s
            dry[i * 2 + 1] = s
        }

        val boosted = dry.copyOf()
        val core = SkiftDspCore(sr)
        core.updateParams(SkiftDspParams(volumeBoost = 2.0f))
        core.processStereo(boosted, frames)

        val dryRms = rms(dry, 4800, frames - 6000)
        val boostedRms = rms(boosted, 4800, frames - 6000)
        val ratio = boostedRms / dryRms
        assertTrue(
            "200% boost on a peak-normalized mastered track MUST audibly raise RMS (>= +4.5 dB / 1.68x), got $ratio",
            ratio >= 1.68f,
        )

        var peak = 0f
        var maxLrDiff = 0f
        for (i in 0 until frames) {
            val l = boosted[i * 2]
            val r = boosted[i * 2 + 1]
            assertTrue("Sample must remain finite", l.isFinite() && r.isFinite())
            peak = maxOf(peak, abs(l), abs(r))
            maxLrDiff = maxOf(maxLrDiff, abs(l - r))
        }
        assertTrue("Mastered boost must remain strictly below hard-clipping ceiling, peak=$peak", peak <= 0.995f)
        assertTrue("Stereo-linked 2-band maximizer must keep exact L/R symmetry, diff=$maxLrDiff", maxLrDiff < 1e-5f)
    }

    @Test
    fun volumeMaximizerPreventsClippingOnFullScaleAndSuddenTransients() {
        val sr = 48000
        val frames = sr / 2

        // 1. Hot 0 dBFS stereo sine driven at 200% (+6 dB)
        val hotCore = SkiftDspCore(sr)
        hotCore.updateParams(SkiftDspParams(volumeBoost = 2.0f))
        val hot = makeStereoSine(sr, 440.0, frames, amp = 0.98f)
        hotCore.processStereo(hot, frames)

        var maxPeak = 0f
        var maxLrDiff = 0f
        for (i in 0 until frames) {
            val l = hot[i * 2]
            val r = hot[i * 2 + 1]
            assertTrue("Output sample must be finite", l.isFinite() && r.isFinite())
            maxPeak = maxOf(maxPeak, abs(l), abs(r))
            maxLrDiff = maxOf(maxLrDiff, abs(l - r))
        }
        assertTrue("Look-ahead true-peak ceiling must prevent hard clipping, peak=$maxPeak", maxPeak <= 0.995f)
        assertTrue("Stereo-linked limiting must preserve L/R symmetry, diff=$maxLrDiff", maxLrDiff < 1e-5f)
        assertTrue(
            "Hot signal at 200% boost must engage positive gain reduction dB, got ${hotCore.lastGainReductionDb}",
            hotCore.lastGainReductionDb > 2.5f,
        )

        // 2. Sudden quiet-to-drum-transient jump (0.10 -> 0.98) caught cleanly by 5ms look-ahead
        val burstCore = SkiftDspCore(sr)
        burstCore.updateParams(SkiftDspParams(volumeBoost = 2.0f))
        val burst = FloatArray(frames * 2)
        val split = frames / 2
        for (i in 0 until frames) {
            val amp = if (i < split) 0.10f else 0.98f
            val s = (sin(2.0 * PI * 1000.0 * i / sr) * amp).toFloat()
            burst[i * 2] = s
            burst[i * 2 + 1] = s
        }
        burstCore.processStereo(burst, frames)

        var burstPeak = 0f
        for (i in 0 until frames) {
            val l = burst[i * 2]
            val r = burst[i * 2 + 1]
            assertTrue("Transient sample must be finite", l.isFinite() && r.isFinite())
            burstPeak = maxOf(burstPeak, abs(l), abs(r))
        }
        assertTrue(
            "5ms look-ahead must tame sudden transient below hard-clipping ceiling, peak=$burstPeak",
            burstPeak <= 0.995f,
        )
    }

    @Test
    fun volumeMaximizerStaysActiveWhenCreativeFxBypassedAndNeutralAtUnity() {
        val sr = 48000
        val frames = sr / 2
        val dry = makeStereoSine(sr, 440.0, frames, amp = 0.15f)

        // When masterBypass = true and volumeBoost = 1.0 (unity), engine must stay bit-exact neutral
        val neutralParams = SkiftDspParams(masterBypass = true, overdrive = 0.9f, volumeBoost = 1.0f)
        assertTrue("Unity volume with masterBypass must be completely neutral", neutralParams.isCompletelyNeutral)
        val neutralCore = SkiftDspCore(sr)
        neutralCore.updateParams(neutralParams)
        val neutralOut = dry.copyOf()
        neutralCore.processStereo(neutralOut, frames)
        for (i in dry.indices) {
            assertEquals("Neutral pass-through must stay bit-exact", dry[i], neutralOut[i], 0f)
        }

        // When masterBypass = true and volumeBoost = 1.75f, creative FX stay bypassed while volume boost still works
        val boostBypassParams = SkiftDspParams(masterBypass = true, stereoPan = -1f, volumeBoost = 1.75f)
        assertFalse("Active volume boost must disable neutral short-circuit", boostBypassParams.isCompletelyNeutral)
        val boostCore = SkiftDspCore(sr)
        boostCore.updateParams(boostBypassParams)
        val boostedOut = dry.copyOf()
        boostCore.processStereo(boostedOut, frames)

        val ratio = rms(boostedOut, 4800, 16800) / rms(dry, 4800, 16800)
        assertTrue("Volume boost must still engage when creative FX are bypassed, ratio=$ratio", ratio in 2.0f..2.9f)
        // Hard-left creative stereoPan must remain bypassed (L == R)
        assertEquals(
            "Creative stereoPan must stay bypassed while volume maximizer runs",
            channelRms(boostedOut, 0),
            channelRms(boostedOut, 1),
            1e-4f,
        )
    }

    @Test
    @OptIn(UnstableApi::class)
    fun audioProcessorAccepts24BitAnd32BitHiResFlacAndOutputsFloat32() {
        val processor = SkiftDspAudioProcessor("test_hires_flac")

        // 24-bit 96 kHz stereo Hi-Res FLAC -> must stay active and output float32 stereo
        val out24 = processor.configure(
            AudioProcessor.AudioFormat(96000, 2, C.ENCODING_PCM_24BIT)
        )
        assertEquals(96000, out24.sampleRate)
        assertEquals(2, out24.channelCount)
        assertEquals(C.ENCODING_PCM_FLOAT, out24.encoding)
        assertEquals(96000, processor.configuredRate)

        // 24-bit big-endian 192 kHz mono -> stereo float32
        val out24Be = processor.configure(
            AudioProcessor.AudioFormat(192000, 1, C.ENCODING_PCM_24BIT_BIG_ENDIAN)
        )
        assertEquals(192000, out24Be.sampleRate)
        assertEquals(2, out24Be.channelCount)
        assertEquals(C.ENCODING_PCM_FLOAT, out24Be.encoding)

        // 32-bit int PCM -> stereo float32
        val out32 = processor.configure(
            AudioProcessor.AudioFormat(44100, 2, C.ENCODING_PCM_32BIT)
        )
        assertEquals(44100, out32.sampleRate)
        assertEquals(2, out32.channelCount)
        assertEquals(C.ENCODING_PCM_FLOAT, out32.encoding)

        // Standard 16-bit CD FLAC keeps PCM16 output
        val out16 = processor.configure(
            AudioProcessor.AudioFormat(44100, 2, C.ENCODING_PCM_16BIT)
        )
        assertEquals(44100, out16.sampleRate)
        assertEquals(2, out16.channelCount)
        assertEquals(C.ENCODING_PCM_16BIT, out16.encoding)
    }

    @Test
    @OptIn(UnstableApi::class)
    fun pcm24And32BitDecodersPreserveSignExtensionAndHiResFxProcessing() {
        // 1. Exact sign-extension check on 24-bit LE: [+8388607, -8388608, -1, 0]
        val samples24 = intArrayOf(8388607, -8388608, -1, 0)
        val buf24Le = ByteBuffer.allocate(samples24.size * 3)
        for (v in samples24) {
            buf24Le.put((v and 0xFF).toByte())
            buf24Le.put(((v shr 8) and 0xFF).toByte())
            buf24Le.put(((v shr 16) and 0xFF).toByte())
        }
        buf24Le.flip()
        val decoded24 = FloatArray(4)
        LegacyPcm.decodeToStereoFloat(
            buf24Le,
            C.ENCODING_PCM_24BIT,
            2,
            2,
            decoded24,
        )
        assertEquals(8388607f / 8388608f, decoded24[0], 1e-6f)
        assertEquals(-1.0f, decoded24[1], 1e-6f)
        assertEquals(-1f / 8388608f, decoded24[2], 1e-7f)
        assertEquals(0.0f, decoded24[3], 0f)

        // 2. Exact sign-extension check on 24-bit BE mono upmix
        val buf24Be = ByteBuffer.allocate(6)
        for (v in intArrayOf(4194304, -4194304)) {
            buf24Be.put(((v shr 16) and 0xFF).toByte())
            buf24Be.put(((v shr 8) and 0xFF).toByte())
            buf24Be.put((v and 0xFF).toByte())
        }
        buf24Be.flip()
        val decoded24Be = FloatArray(4)
        LegacyPcm.decodeToStereoFloat(
            buf24Be,
            C.ENCODING_PCM_24BIT_BIG_ENDIAN,
            1,
            2,
            decoded24Be,
        )
        assertEquals(0.5f, decoded24Be[0], 1e-6f)
        assertEquals(0.5f, decoded24Be[1], 1e-6f)
        assertEquals(-0.5f, decoded24Be[2], 1e-6f)
        assertEquals(-0.5f, decoded24Be[3], 1e-6f)

        // 3. Exact 32-bit LE check
        val buf32Le = ByteBuffer.allocate(8).order(ByteOrder.LITTLE_ENDIAN)
        buf32Le.putInt(1073741824) // +0.5
        buf32Le.putInt(-1073741824) // -0.5
        buf32Le.flip()
        val decoded32 = FloatArray(2)
        LegacyPcm.decodeToStereoFloat(
            buf32Le,
            C.ENCODING_PCM_32BIT,
            2,
            1,
            decoded32,
        )
        assertEquals(0.5f, decoded32[0], 1e-6f)
        assertEquals(-0.5f, decoded32[1], 1e-6f)

        // 4. End-to-end 24-bit / 96 kHz Hi-Res FLAC bass boost + float32 output check
        val sr = 96000
        val frames = sr / 4 // 250 ms at 96 kHz
        val raw24 = ByteBuffer.allocate(frames * 2 * 3)
        for (i in 0 until frames) {
            val s = (sin(2.0 * PI * 70.0 * i / sr) * 0.25).toFloat()
            val q = (s * 8388607f).roundToInt()
            for (ch in 0 until 2) {
                raw24.put((q and 0xFF).toByte())
                raw24.put(((q shr 8) and 0xFF).toByte())
                raw24.put(((q shr 16) and 0xFF).toByte())
            }
        }
        raw24.flip()

        val stereo = FloatArray(frames * 2)
        LegacyPcm.decodeToStereoFloat(
            raw24,
            C.ENCODING_PCM_24BIT,
            2,
            frames,
            stereo,
        )
        val dryRms = rms(stereo, frames / 4, frames / 2)

        val core = SkiftDspCore(sr)
        core.updateParams(SkiftDspParams(bassGainDb = 9f, bassFreqHz = 120f))
        core.processStereo(stereo, frames)

        val outBuf = ByteBuffer.allocate(frames * 2 * 4).order(ByteOrder.nativeOrder())
        LegacyPcm.encodeFromStereoFloat(
            stereo,
            frames * 2,
            C.ENCODING_PCM_FLOAT,
            outBuf,
        )
        outBuf.flip()
        val wet = FloatArray(frames * 2)
        for (k in wet.indices) {
            wet[k] = outBuf.float
            assertTrue("Hi-Res float output sample must be finite", wet[k].isFinite())
        }
        val wetRms = rms(wet, frames / 4, frames / 2)
        assertTrue(
            "9 dB bass boost on 24-bit 96 kHz FLAC must measurably increase 70 Hz RMS ($wetRms vs $dryRms)",
            wetRms > dryRms * 1.8f,
        )
    }

    @Test
    @OptIn(UnstableApi::class)
    fun media3UpstreamDspPreservesFloatOutputFor24BitAndFloatFlac() {
        val processor = SkiftDspAudioProcessor("test_pipeline_flac")
        val pipeline = AudioProcessingPipeline(
            ImmutableList.of<AudioProcessor>(processor)
        )

        // The wrapper receives decoder PCM before DefaultAudioSink.
        val out24 = pipeline.configure(
            AudioProcessor.AudioFormat(96000, 2, C.ENCODING_PCM_24BIT)
        )
        pipeline.flush()
        assertTrue("Media3 pipeline must be operational for 24-bit FLAC", pipeline.isOperational)
        assertTrue("SkiftDspAudioProcessor must be active for 24-bit FLAC", processor.isActive)
        assertEquals(96000, out24.sampleRate)
        assertEquals(2, out24.channelCount)
        assertEquals(C.ENCODING_PCM_FLOAT, out24.encoding)

        // Float should remain float across the wrapper.
        val outFloat = pipeline.configure(
            AudioProcessor.AudioFormat(44100, 2, C.ENCODING_PCM_FLOAT)
        )
        pipeline.flush()
        assertTrue("Media3 pipeline must be operational for float32 FLAC", pipeline.isOperational)
        assertTrue("SkiftDspAudioProcessor must be active for float32 FLAC", processor.isActive)
        assertEquals(44100, outFloat.sampleRate)
        assertEquals(2, outFloat.channelCount)
        assertEquals(C.ENCODING_PCM_FLOAT, outFloat.encoding)
    }

    @Test
    fun parametricEqIndependentLeftRightChannelsBoostsOnlyTargetChannel() {
        val sr = 48000
        val core = SkiftDspCore(sr)
        core.updateParams(
            SkiftDspParams(
                eqEnabled = true,
                eqMode = "parametric",
                parametricBands = listOf(
                    ParametricBandSpec(
                        type = "peaking",
                        freqHz = 1000f,
                        gainDb = 9f,
                        q = 1.4f,
                        channel = "left",
                        enabled = true,
                    ),
                ),
            )
        )
        val frames = sr / 2
        val buf = makeStereoSine(sr, 1000.0, frames, amp = 0.2f)
        val dryRms = channelRms(buf, 0)
        core.processStereo(buf, frames)

        val leftRms = channelRms(buf, 0)
        val rightRms = channelRms(buf, 1)
        assertTrue(
            "Left channel 1kHz must be boosted (~2.8x): got $leftRms vs dry $dryRms",
            leftRms > dryRms * 2.2f,
        )
        assertEquals(
            "Right channel must remain untouched by left-only PEQ band",
            dryRms,
            rightRms,
            0.01f,
        )
    }

    @Test
    fun graphic31BandEqTargetsSpecificOneThirdOctaveBand() {
        val sr = 48000
        val bands31 = FloatArray(31)
        // Index 7 in ISO 31-band = 100 Hz
        bands31[7] = 10f
        val core = SkiftDspCore(sr)
        core.updateParams(
            SkiftDspParams(
                eqEnabled = true,
                eqMode = "graphic",
                graphicBandCount = 31,
                graphicBandsDb = bands31,
            )
        )

        val lowTone = makeStereoSine(sr, 100.0, sr / 2, amp = 0.2f)
        val dryLow = rms(lowTone)
        core.processStereo(lowTone, sr / 2)
        val wetLow = rms(lowTone, sr / 8, sr / 4)

        val highTone = makeStereoSine(sr, 8000.0, sr / 2, amp = 0.2f)
        val dryHigh = rms(highTone)
        core.processStereo(highTone, sr / 2)
        val wetHigh = rms(highTone, sr / 8, sr / 4)

        assertTrue("31-band 100Hz +10dB must strongly boost 100Hz ($wetLow vs $dryLow)", wetLow > dryLow * 2.4f)
        assertEquals("31-band 100Hz boost must leave 8kHz flat", dryHigh, wetHigh, 0.02f)
    }

    @Test
    fun preampAndDedicatedBrickwallLimiterControlHeadroomWithoutColoringQuietSignals() {
        val sr = 48000
        val core = SkiftDspCore(sr)

        // 1. Preamp -6 dB cuts RMS in half
        core.updateParams(SkiftDspParams(preampDb = -6.02f))
        val preBuf = makeStereoSine(sr, 440.0, sr / 2, amp = 0.6f)
        val dryPre = rms(preBuf, sr / 8, sr / 4)
        core.processStereo(preBuf, sr / 2)
        val wetPre = rms(preBuf, sr / 8, sr / 4)
        assertEquals(dryPre * 0.5f, wetPre, 0.03f)

        // 2. Dedicated brickwall limiter at -6 dBFS (~0.501) clamps hot +6dB signal cleanly
        core.clearState()
        core.updateParams(
            SkiftDspParams(
                preampDb = 6f,
                limiterEnabled = true,
                limiterThresholdDb = -6f,
            )
        )
        val hotBuf = makeStereoSine(sr, 440.0, sr / 2, amp = 0.7f)
        core.processStereo(hotBuf, sr / 2)
        var maxPeak = 0f
        for (i in (sr / 8 * 2) until hotBuf.size) {
            val a = abs(hotBuf[i])
            if (a > maxPeak) maxPeak = a
        }
        assertTrue("Brickwall limiter at -6 dBFS must clamp peak <= 0.52 (got $maxPeak)", maxPeak <= 0.52f)
        assertTrue("Limiter GR telemetry must report active limiting", core.lastLimiterGainReductionDb > 2.0f)
    }

    @Test
    fun monoDownmixAndChannelSwapWorkAccurately() {
        val sr = 48000
        val frames = 2048
        val stereo = FloatArray(frames * 2)
        for (i in 0 until frames) {
            stereo[i * 2] = 0.6f
            stereo[i * 2 + 1] = -0.2f
        }

        // Swap L/R
        val swapped = stereo.copyOf()
        val swapCore = SkiftDspCore(sr)
        swapCore.updateParams(SkiftDspParams(swapChannels = true))
        swapCore.processStereo(swapped, frames)
        assertEquals(-0.2f, swapped[100], 1e-4f)
        assertEquals(0.6f, swapped[101], 1e-4f)

        // Mono Downmix ((0.6 + -0.2) * 0.5 = 0.2)
        val monoBuf = stereo.copyOf()
        val monoCore = SkiftDspCore(sr)
        monoCore.updateParams(SkiftDspParams(monoDownmix = true))
        monoCore.processStereo(monoBuf, frames)
        assertEquals(0.2f, monoBuf[100], 1e-4f)
        assertEquals(0.2f, monoBuf[101], 1e-4f)
    }

    @Test
    fun nativeParametricAutoEqFiltersExecuteDirectlyWithPreamp() {
        val sr = 48000
        val core = SkiftDspCore(sr)
        core.updateParams(
            SkiftDspParams(
                autoEqPreampDb = -3.0f,
                autoEqFilters = listOf(
                    ParametricBandSpec(
                        type = "peaking",
                        freqHz = 3000f,
                        gainDb = 9.0f,
                        q = 2.0f,
                        channel = "stereo",
                        enabled = true,
                    ),
                ),
            )
        )
        val tone3k = makeStereoSine(sr, 3000.0, sr / 2, amp = 0.2f)
        val dryRms = rms(tone3k, sr / 8, sr / 4)
        core.processStereo(tone3k, sr / 2)
        val wetRms = rms(tone3k, sr / 8, sr / 4)
        // Net gain at 3kHz = -3 dB preamp + 9 dB peaking = +6 dB (~2.0x)
        assertTrue("Native parametric AutoEQ must apply net +6 dB at 3kHz ($wetRms vs $dryRms)", wetRms > dryRms * 1.75f)
    }

    @Test
    fun maxPreampWith31BandAndLookAheadLimiterRecoversCleanlyAfterReset() {
        val sr = 48000
        val core = SkiftDspCore(sr)
        val bassTreble31 = floatArrayOf(
            6f, 6f, 6f, 5.7f, 5.4f, 5f, 4.2f, 3.3f, 2.5f, 1.6f, 0.8f, 0f,
            -0.5f, -1f, -1.5f, -1.3f, -1.2f, -1f, -0.4f, 0.4f, 1f, 1.8f, 2.6f,
            3.5f, 4f, 4.5f, 5f, 5.2f, 5.3f, 5.5f, 5.5f,
        )
        // 1. Blast +15 dB preamp + 31-band Bass & Treble + Look-Ahead Limiter
        core.updateParams(
            SkiftDspParams(
                eqEnabled = true,
                eqMode = "graphic",
                graphicBandCount = 31,
                graphicBandsDb = bassTreble31,
                preampDb = 15f,
                limiterEnabled = true,
                limiterThresholdDb = -0.3f,
            )
        )
        val hot = makeStereoSine(sr, 440.0, sr / 2, amp = 0.6f)
        core.processStereo(hot, sr / 2)
        for (s in hot) {
            assertTrue("Hot sample must stay finite", s.isFinite())
            assertTrue("Hot sample must stay bounded <= 1.0", abs(s) <= 1.001f)
        }

        // 2. Return to Flat + 0 dB preamp + Limiter ON -> must recover cleanly to exact unity!
        core.updateParams(
            SkiftDspParams(
                eqEnabled = true,
                eqMode = "graphic",
                graphicBandCount = 10,
                preampDb = 0f,
                limiterEnabled = true,
                limiterThresholdDb = -0.3f,
            )
        )
        val settle = makeStereoSine(sr, 440.0, sr / 2, amp = 0.4f)
        val dryRms = rms(settle, sr / 4, sr / 8)
        core.processStereo(settle, sr / 2)
        val recoveredRms = rms(settle, sr / 4, sr / 8)
        assertEquals(
            "After resetting +15 dB preamp to 0 dB, RMS must return cleanly to unity",
            dryRms,
            recoveredRms,
            0.02f,
        )
    }

    @Test
    fun audioFlingerScannerParsesActiveExternalSessionsAndExcludesSelf() {
        val sampleDump = """
            Notification Clients:
                 pid    uid  name
                1358   1041  audioserver
               22648  10320  app.morphe.android.apps.youtube.music

            Global session refs:
              session  cnt     pid    uid  name
                10841    1    1868   1013  media
                33705    1   31862  10299  com.facebook.katana
                34729    1   22648  10320  app.morphe.android.apps.youtube.music
                34929    1   18982  10439  com.skift.app

              3 Tracks of which 2 are active
                Type     Id Active Client Session Port Id S  Flags   Format Chn mask  SRate
                         3510     no  31862   33705    4001 I  0x000 00000001 00000003  44100
                         3655    yes  22648   34729    4156 A  0x600 00000001 00000003  48000
                         3656    yes  18982   34929    4157 A  0x000 00000001 00000003  44100
              1 Effect Chains
        """.trimIndent()

        val sessions = AudioFlingerSessionScanner.parseAudioFlingerDump(
            dumpText = sampleDump,
            ownPackageName = "com.skift.app",
        )
        val ytm = sessions.firstOrNull { it.packageName == "app.morphe.android.apps.youtube.music" }
        val fb = sessions.firstOrNull { it.packageName == "com.facebook.katana" }
        val self = sessions.firstOrNull { it.packageName == "com.skift.app" }

        assertTrue("YouTube Music active session 34729 must be discovered", ytm != null && ytm.sessionId == 34729 && ytm.isActive)
        assertTrue("Facebook paused session 33705 must be discovered as inactive", fb != null && fb.sessionId == 33705 && !fb.isActive)
        assertTrue("Skift own package must be excluded", self == null)
    }

    @Test
    fun orfanidisPeakingEliminatesNyquistCrampingAndCancelsSymmetricallyAt44100Hz() {
        val sr = 44100
        val core = SkiftDspCore(sr)

        // 20 kHz +6 dB peaking band at 44.1 kHz (old RBJ clamped to 19.4k and collapsed near Nyquist!)
        core.updateParams(
            SkiftDspParams(
                eqEnabled = true,
                eqMode = "parametric",
                parametricBands = listOf(
                    ParametricBandSpec(
                        type = "peaking",
                        freqHz = 20000f,
                        gainDb = 6.0f,
                        q = 4.0f,
                        channel = "stereo",
                        enabled = true,
                    ),
                ),
            )
        )
        val tone20k = makeStereoSine(sr, 20000.0, sr / 2, amp = 0.2f)
        val dryRms = rms(tone20k, sr / 8, sr / 4)
        core.processStereo(tone20k, sr / 2)
        val wetRms = rms(tone20k, sr / 8, sr / 4)
        val measuredDb = 20.0 * kotlin.math.log10((wetRms / dryRms).toDouble())
        assertEquals("Orfanidis 20kHz +6dB at 44.1kHz must deliver exact +6dB", 6.0, measuredDb, 0.30)

        // Exact boost + cut cancellation at 16 kHz / 44.1 kHz
        core.clearState()
        core.updateParams(
            SkiftDspParams(
                eqEnabled = true,
                eqMode = "parametric",
                parametricBands = listOf(
                    ParametricBandSpec("peaking", 16000f, 9.0f, 1.41f, "stereo", true),
                    ParametricBandSpec("peaking", 16000f, -9.0f, 1.41f, "stereo", true),
                ),
            )
        )
        val tone16k = makeStereoSine(sr, 16000.0, sr / 2, amp = 0.25f)
        val dry16 = rms(tone16k, sr / 8, sr / 4)
        core.processStereo(tone16k, sr / 2)
        val wet16 = rms(tone16k, sr / 8, sr / 4)
        val cancelDb = 20.0 * kotlin.math.log10((wet16 / dry16).toDouble())
        assertEquals("Boost + Cut at 16kHz must cancel to 0.0 dB", 0.0, cancelDb, 0.05)
    }

    @Test
    fun shelfFilterQFactorProducesRealResonantShoulderAboveOne() {
        val sr = 48000
        fun measureAt70Hz(q: Float): Double {
            val core = SkiftDspCore(sr)
            core.updateParams(SkiftDspParams(toneEnabled = true, bassGainDb = 6f, bassFreqHz = 100f, bassQ = q))
            val tone = makeStereoSine(sr, 70.0, sr / 2, amp = 0.2f)
            val dry = rms(tone, sr / 8, sr / 4)
            core.processStereo(tone, sr / 2)
            val wet = rms(tone, sr / 8, sr / 4)
            return 20.0 * kotlin.math.log10((wet / dry).toDouble())
        }

        val butterworthDb = measureAt70Hz(0.7071f)
        val resonantDb = measureAt70Hz(2.0f)
        assertTrue(
            "True RBJ Q=2.0 low shelf ($resonantDb dB) must produce resonant lift above Q=0.707 ($butterworthDb dB)",
            resonantDb > butterworthDb + 2.0,
        )
    }

    @Test
    fun interactionCompensated31BandGraphicEqStaysAccurateFrom20HzTo20kHzWithoutBloat() {
        val sr = 44100
        val allPlus6 = FloatArray(31) { 6.0f }

        fun measureAt(freqHz: Double): Double {
            val core = SkiftDspCore(sr)
            core.updateParams(
                SkiftDspParams(
                    eqEnabled = true,
                    eqMode = "graphic",
                    graphicBandCount = 31,
                    graphicBandsDb = allPlus6,
                )
            )
            val tone = makeStereoSine(sr, freqHz, sr / 2, amp = 0.2f)
            val dry = rms(tone, sr / 6, sr / 4)
            core.processStereo(tone, sr / 2)
            val wet = rms(tone, sr / 6, sr / 4)
            return 20.0 * kotlin.math.log10((wet / dry).toDouble())
        }

        for (f in doubleArrayOf(31.5, 100.0, 1000.0, 8000.0, 16000.0, 20000.0)) {
            val db = measureAt(f)
            assertEquals("31B All +6dB at $f Hz must stay flat without bloat or Nyquist drop", 6.0, db, 0.35)
        }
    }

    @Test
    fun transparentGuardDoesNotDistortCleanHighLevelAudioAndRampsClickFree() {
        val sr = 48000
        val core = SkiftDspCore(sr)
        // Active EQ (+0.5 dB at 16 kHz) with limiter OFF -> a 440 Hz tone at 0.97 (-0.26 dBFS) must NOT be clipped by old 0.94 tanh!
        core.updateParams(
            SkiftDspParams(
                eqEnabled = true,
                eqMode = "parametric",
                limiterEnabled = false,
                parametricBands = listOf(ParametricBandSpec("peaking", 16000f, 0.5f, 2.0f, "stereo", true)),
            )
        )
        val hotClean = makeStereoSine(sr, 440.0, sr / 4, amp = 0.97f)
        val dryPeak = hotClean.maxOf { abs(it) }
        core.processStereo(hotClean, sr / 4)
        var wetPeak = 0f
        for (i in (sr / 8 * 2) until hotClean.size) {
            val a = abs(hotClean[i])
            if (a > wetPeak) wetPeak = a
        }
        assertEquals("0.97 peak clean signal must pass linearly without premature 0.94 tanh clipping", dryPeak, wetPeak, 0.005f)

        // Mid-stream parameter jump must ramp smoothly without transient spikes
        val stream = makeStereoSine(sr, 1000.0, 4096, amp = 0.25f)
        core.processStereo(stream, 1024)
        core.updateParams(
            SkiftDspParams(
                eqEnabled = true,
                eqMode = "parametric",
                limiterEnabled = false,
                parametricBands = listOf(ParametricBandSpec("peaking", 1000f, 12.0f, 2.0f, "stereo", true)),
            )
        )
        val part2 = makeStereoSine(sr, 1000.0, 4096, amp = 0.25f)
        core.processStereo(part2, 4096)
        for (s in part2) {
            assertTrue("Ramped sample must stay finite", s.isFinite())
            assertTrue("Ramped sample must not spike above bounded target", abs(s) <= 1.05f)
        }
    }

    @Test
    fun systemEqBandGainIntegratesTrueGeometricCenterWithoutUpperCutoffShift() {
        // High-res curve with a sharp +10 dB peak centered at 125 Hz, 0 dB at 180 Hz
        val freqs = floatArrayOf(40f, 80f, 90f, 110f, 125f, 145f, 180f, 250f, 1000f)
        val gains = floatArrayOf(0f, 0f, 1f, 7f, 10f, 7f, 0f, 0f, 0f)
        // 10-band DynamicsProcessing band covering [89.4 Hz .. 176.8 Hz] has geometric center ~125.7 Hz
        val bandGain = SystemEqCurveMath.computeBandGainDb(
            lowHz = 89.4f,
            highHz = 176.8f,
            freqs = freqs,
            gainsL = gains,
            gainsR = gains,
            channel = 0,
        )
        assertTrue("125 Hz band [89.4..176.8] must capture the 125 Hz peak (~8 dB), got $bandGain", bandGain > 7.0f)
    }

    @Test
    fun smartMonoBassSafeStereoXCenterFocusAndCrossfeedWorkAccurately() {
        val sr = 48000
        val frames = 8192

        // 1. Smart Mono modes: sum, left, right
        val asym = FloatArray(1024 * 2)
        for (i in 0 until 1024) {
            asym[i * 2] = 0.6f
            asym[i * 2 + 1] = -0.2f
        }
        val sumCore = SkiftDspCore(sr)
        sumCore.updateParams(SkiftDspParams(monoDownmix = true, monoMode = "sum"))
        val outSum = asym.copyOf()
        sumCore.processStereo(outSum, 1024)
        assertEquals(0.2f, outSum[512 * 2], 1e-5f)
        assertEquals(0.2f, outSum[512 * 2 + 1], 1e-5f)

        val leftCore = SkiftDspCore(sr)
        leftCore.updateParams(SkiftDspParams(monoDownmix = true, monoMode = "left"))
        val outLeft = asym.copyOf()
        leftCore.processStereo(outLeft, 1024)
        assertEquals(0.6f, outLeft[512 * 2], 1e-5f)
        assertEquals(0.6f, outLeft[512 * 2 + 1], 1e-5f)

        val rightCore = SkiftDspCore(sr)
        rightCore.updateParams(SkiftDspParams(monoDownmix = true, monoMode = "right"))
        val outRight = asym.copyOf()
        rightCore.processStereo(outRight, 1024)
        assertEquals(-0.2f, outRight[512 * 2], 1e-5f)
        assertEquals(-0.2f, outRight[512 * 2 + 1], 1e-5f)

        // 2. Bass-Safe Mono Crossover (140 Hz) collapses 55 Hz stereo-panned sub to mono
        //    while preserving stereo separation at 3500 Hz!
        val monoBassCore = SkiftDspCore(sr)
        monoBassCore.updateParams(SkiftDspParams(monoBassHz = 140f, stereoWidth = 1.4f))
        val subHardLeft = FloatArray(frames * 2)
        for (i in 0 until frames) {
            subHardLeft[i * 2] = (0.45 * sin(2.0 * PI * 55.0 * i / sr)).toFloat()
            subHardLeft[i * 2 + 1] = 0f
        }
        monoBassCore.processStereo(subHardLeft, frames)
        var subSideEnergy = 0f
        var subMidEnergy = 0f
        for (i in 4096 until frames) {
            val l = subHardLeft[i * 2]
            val r = subHardLeft[i * 2 + 1]
            subMidEnergy += abs(0.5f * (l + r))
            subSideEnergy += abs(0.5f * (l - r))
        }
        assertTrue(
            "Mono Bass crossover must heavily collapse 55 Hz side energy (side=$subSideEnergy, mid=$subMidEnergy)",
            subSideEnergy < subMidEnergy * 0.35f,
        )

        val hiHardLeft = FloatArray(frames * 2)
        for (i in 0 until frames) {
            hiHardLeft[i * 2] = (0.45 * sin(2.0 * PI * 3500.0 * i / sr)).toFloat()
            hiHardLeft[i * 2 + 1] = 0f
        }
        monoBassCore.clearState()
        monoBassCore.processStereo(hiHardLeft, frames)
        var hiSideEnergy = 0f
        var hiMidEnergy = 0f
        for (i in 4096 until frames) {
            val l = hiHardLeft[i * 2]
            val r = hiHardLeft[i * 2 + 1]
            hiMidEnergy += abs(0.5f * (l + r))
            hiSideEnergy += abs(0.5f * (l - r))
        }
        assertTrue(
            "Mono Bass crossover must expand 3.5 kHz stereo separation (side=$hiSideEnergy, mid=$hiMidEnergy)",
            hiSideEnergy > hiMidEnergy * 1.15f,
        )

        // 3. StereoX Pro Expander creates psychoacoustic width even from narrow/mono upper-band input
        val sxCore = SkiftDspCore(sr)
        sxCore.updateParams(SkiftDspParams(stereoExpander = 0.85f))
        val monoMidSig = makeStereoSine(sr, 1800.0, frames, 0.35f)
        sxCore.processStereo(monoMidSig, frames)
        var sxDiff = 0f
        for (i in 2048 until frames) {
            sxDiff += abs(monoMidSig[i * 2] - monoMidSig[i * 2 + 1])
        }
        assertTrue("StereoX Pro should generate decorrelated stereo width from mono upper-mid", sxDiff / (frames - 2048) > 0.02f)

        // 4. Center Vocal Focus (+6 dB) boosts center mono vocal without clipping
        val cfCore = SkiftDspCore(sr)
        cfCore.updateParams(SkiftDspParams(centerFocusDb = 6.0f))
        val dryVocal = makeStereoSine(sr, 1000.0, 2048, 0.2f)
        val focused = dryVocal.copyOf()
        cfCore.processStereo(focused, 2048)
        assertTrue("Center Focus +6 dB should ~2x center RMS", rms(focused, 512, 2048) > rms(dryVocal, 512, 2048) * 1.85f)

        // 5. BS2B Headphone Crossfeed bleeds low-passed Left signal into silent Right ear
        val bs2bCore = SkiftDspCore(sr)
        bs2bCore.updateParams(SkiftDspParams(crossfeedLevel = 0.8f))
        val hardLeft300 = FloatArray(frames * 2)
        for (i in 0 until frames) {
            hardLeft300[i * 2] = (0.5 * sin(2.0 * PI * 300.0 * i / sr)).toFloat()
            hardLeft300[i * 2 + 1] = 0f
        }
        bs2bCore.processStereo(hardLeft300, frames)
        val steadySlice = hardLeft300.copyOfRange(2048 * 2, frames * 2)
        val rBleed = channelRms(steadySlice, 1)
        val lMain = channelRms(steadySlice, 0)
        assertTrue(
            "BS2B Crossfeed should gently bleed 300 Hz into opposite ear (rBleed=$rBleed, lMain=$lMain)",
            rBleed > lMain * 0.20f && rBleed < lMain * 0.60f,
        )
    }

    @Test
    fun audioServicesAllProcessCleanlyAndMatchAcousticSignaturesPreEq() {
        val sr = 48000
        val frames = 8192

        // 0. Off + dolbyOptiView=false stays 100% bit-exact neutral passthrough
        val neutralParams = SkiftDspParams(spatialAudioService = "off", dolbyOptiView = false)
        assertTrue("Off audio service must be completely neutral", neutralParams.isCompletelyNeutral)
        val neutralCore = SkiftDspCore(sr)
        neutralCore.updateParams(neutralParams)
        val dryRef = makeStereoSine(sr, 1000.0, 2048, 0.4f)
        val passthrough = dryRef.copyOf()
        neutralCore.processStereo(passthrough, 2048)
        for (i in dryRef.indices) {
            assertEquals("Off service must not alter PCM samples", dryRef[i], passthrough[i], 0.0f)
        }

        // 1. Every active spatial audio service + Dolby OptiView produces finite, bounded, non-trivial output
        val allServices = listOf(
            "dolby_atmos",
            "dolby_resonance",
            "dirac_live",
            "dts_x",
            "meridian",
            "thx",
            "sony_360ra",
            "apple_spatial",
            "auro_3d",
            "imax_enhanced",
            "waves_nx",
            "bbe_sonic",
        )
        for (svc in allServices) {
            val core = SkiftDspCore(sr)
            val p = SkiftDspParams.fromMap(mapOf("spatialAudioService" to svc, "dolbyOptiView" to false))
            assertFalse("$svc must not be neutral", p.isCompletelyNeutral)
            core.updateParams(p)
            val buf = FloatArray(frames * 2)
            for (i in 0 until frames) {
                val l = (0.22 * sin(2.0 * PI * 65.0 * i / sr) + 0.18 * sin(2.0 * PI * 1800.0 * i / sr) + 0.14 * sin(2.0 * PI * 9500.0 * i / sr)).toFloat()
                val r = (0.22 * sin(2.0 * PI * 65.0 * i / sr) + 0.18 * sin(2.0 * PI * 2400.0 * i / sr) + 0.14 * sin(2.0 * PI * 10500.0 * i / sr)).toFloat()
                buf[i * 2] = l
                buf[i * 2 + 1] = r
            }
            val orig = buf.copyOf()
            core.processStereo(buf, frames)
            var diffSum = 0.0
            for (i in buf.indices) {
                assertTrue("$svc sample must be finite", buf[i].isFinite())
                assertTrue("$svc sample must stay within [-1, 1]", abs(buf[i]) <= 1.001f)
                diffSum += abs(buf[i] - orig[i])
            }
            assertTrue("$svc must audibly shape the signal", diffSum / buf.size > 0.004)
        }

        // 2. Dolby OptiView alone shapes micro-detail cleanly without clipping
        val optiCore = SkiftDspCore(sr)
        optiCore.updateParams(SkiftDspParams(spatialAudioService = "off", dolbyOptiView = true))
        val hiTone = makeStereoSine(sr, 13000.0, frames, 0.3f)
        val hiOrig = hiTone.copyOf()
        optiCore.processStereo(hiTone, frames)
        assertTrue(
            "Dolby OptiView should gently lift 13 kHz studio air vs dry",
            rms(hiTone, 2048, frames - 2048) > rms(hiOrig, 2048, frames - 2048) * 1.04f,
        )

        // 3. Acoustic contrast: DTS:X has stronger sub-bass & sparkle than Meridian (warm/softer treble) and Dirac Live (neutral)
        fun measureGainAt(service: String, freqHz: Double): Float {
            val c = SkiftDspCore(sr)
            c.updateParams(SkiftDspParams(spatialAudioService = service))
            val sig = makeStereoSine(sr, freqHz, frames, 0.25f)
            val inRms = rms(sig, 2048, frames - 2048)
            c.processStereo(sig, frames)
            return rms(sig, 2048, frames - 2048) / inRms
        }

        val dtsBass = measureGainAt("dts_x", 55.0)
        val diracBass = measureGainAt("dirac_live", 55.0)
        val dtsSparkle = measureGainAt("dts_x", 11000.0)
        val meridianTreble = measureGainAt("meridian", 11000.0)
        assertTrue("DTS:X 55 Hz bass ($dtsBass) must exceed Dirac Live neutral ($diracBass)", dtsBass > diracBass * 1.15f)
        assertTrue("DTS:X 11 kHz sparkle ($dtsSparkle) must exceed Meridian softer treble ($meridianTreble)", dtsSparkle > meridianTreble * 1.35f)

        // 4. Dolby Resonance creates wider decorrelated stereo stage than Dirac Live
        fun measureSideEnergy(service: String): Float {
            val c = SkiftDspCore(sr)
            c.updateParams(SkiftDspParams(spatialAudioService = service))
            val sig = makeStereoSine(sr, 1500.0, frames, 0.30f)
            c.processStereo(sig, frames)
            var sideSum = 0.0
            for (i in 2048 until frames) {
                val side = 0.5f * (sig[i * 2] - sig[i * 2 + 1])
                sideSum += side * side
            }
            return sqrt(sideSum / (frames - 2048)).toFloat()
        }
        val resonanceSide = measureSideEnergy("dolby_resonance")
        val diracSide = measureSideEnergy("dirac_live")
        assertTrue(
            "Dolby Resonance ($resonanceSide) must create a wider decorrelated stage than Dirac Live ($diracSide)",
            resonanceSide > diracSide + 0.008f,
        )

        // 5. Pre-EQ verification: a steep post-stage low-pass sweep filter attenuates DTS:X's 11 kHz sparkle
        val preEqCore = SkiftDspCore(sr)
        preEqCore.updateParams(
            SkiftDspParams(
                spatialAudioService = "dts_x",
                filterType = "lowpass",
                filterCutoffNorm = 0.35f, // ~220 Hz lowpass AFTER spatial stage
            )
        )
        val hi11k = makeStereoSine(sr, 11000.0, frames, 0.25f)
        preEqCore.processStereo(hi11k, frames)
        assertTrue(
            "Post-spatial EQ/filter must attenuate 11 kHz generated by pre-EQ spatial stage",
            rms(hi11k, 2048, frames - 2048) < 0.03f,
        )
    }

    @Test
    fun binaural8dOrbitDeliversSmoothZeroClick360HeadShadowAndStereoPreservation() {
        val sr = 48000
        val orbitHz = 1.0f // 1 full 360° orbit = 48,000 frames

        // 1. Zero-click continuity across full 360° orbit (including Front 0° and Rear 180° crossings)
        val smoothCore = SkiftDspCore(sr)
        smoothCore.updateParams(SkiftDspParams(spatial8d = true, orbit8dSpeedHz = orbitHz))
        val fullOrbitFrames = sr * 2 // 2 full orbits
        val sine440 = makeStereoSine(sr, 440.0, fullOrbitFrames, 0.35f)
        smoothCore.processStereo(sine440, fullOrbitFrames)
        var maxDelta = 0f
        // Measure after initial 80ms ramp settles
        for (i in 4000 until fullOrbitFrames) {
            val dL = abs(sine440[i * 2] - sine440[(i - 1) * 2])
            val dR = abs(sine440[i * 2 + 1] - sine440[(i - 1) * 2 + 1])
            assertTrue("8D output must be finite", sine440[i * 2].isFinite() && sine440[i * 2 + 1].isFinite())
            if (dL > maxDelta) maxDelta = dL
            if (dR > maxDelta) maxDelta = dR
        }
        // Max analytical step for 0.35 amp 440Hz sine is ~0.020; allow generous headroom for ILD/halo but catch any 1-sample ITD jump/click
        assertTrue("8D orbit must have zero clicks/discontinuities across 360° (maxDelta=$maxDelta)", maxDelta < 0.07f)

        // 2. Stereo Preservation: hard-left-only instrument (L=sin, R=0) MUST orbit into the Right ear cleanly
        val stereoCore = SkiftDspCore(sr)
        stereoCore.updateParams(SkiftDspParams(spatial8d = true, orbit8dSpeedHz = orbitHz))
        val hardLeft = FloatArray(fullOrbitFrames * 2)
        for (i in 0 until fullOrbitFrames) {
            hardLeft[i * 2] = (0.4f * sin(2.0 * PI * 1000.0 * i / sr)).toFloat()
            hardLeft[i * 2 + 1] = 0f
        }
        stereoCore.processStereo(hardLeft, fullOrbitFrames)
        val win = (sr * 0.05).toInt()
        var bestRightRatio = 0f
        var bestRightRms = 0f
        var wStart = (sr * 0.40).toInt()
        while (wStart + win < fullOrbitFrames) {
            var sL = 0.0
            var sR = 0.0
            for (i in wStart until wStart + win) {
                val vl = hardLeft[i * 2]
                val vr = hardLeft[i * 2 + 1]
                sL += vl * vl
                sR += vr * vr
            }
            val rL = sqrt(sL / win).toFloat().coerceAtLeast(1e-6f)
            val rR = sqrt(sR / win).toFloat()
            if (rR / rL > bestRightRatio) {
                bestRightRatio = rR / rL
                bestRightRms = rR
            }
            wStart += win / 2
        }
        assertTrue(
            "Hard-left instrument must orbit into Right ear cleanly (bestR=$bestRightRms, ratio=$bestRightRatio)",
            bestRightRms > 0.14f && bestRightRatio > 1.7f,
        )

        // 3. Crisp Balanced Head Shadow & Sub-Bass Anchor (never overly hard-panned or muffled):
        //    Peak Right-ear ILD at 6 kHz stays in balanced 8.5..15.5 dB range while 60 Hz stays anchored!
        fun measurePeakRightIldDb(freqHz: Double): Double {
            val c = SkiftDspCore(sr)
            c.updateParams(SkiftDspParams(spatial8d = true, orbit8dSpeedHz = orbitHz))
            val sig = makeStereoSine(sr, freqHz, fullOrbitFrames, 0.35f)
            c.processStereo(sig, fullOrbitFrames)
            var peakDb = -100.0
            var ws = (sr * 0.40).toInt()
            while (ws + win < fullOrbitFrames) {
                var sumL = 0.0
                var sumR = 0.0
                for (i in ws until ws + win) {
                    val sL = sig[i * 2]
                    val sR = sig[i * 2 + 1]
                    sumL += sL * sL
                    sumR += sR * sR
                }
                val rmsL = sqrt(sumL / win).coerceAtLeast(1e-6)
                val rmsR = sqrt(sumR / win).coerceAtLeast(1e-6)
                val db = 20.0 * log10(rmsR / rmsL)
                if (db > peakDb) peakDb = db
                ws += win / 2
            }
            return peakDb
        }

        val bassIldDb = measurePeakRightIldDb(60.0)
        val trebleIldDb = measurePeakRightIldDb(6000.0)
        assertTrue("60 Hz sub-bass must stay anchored & enveloping (peak ILD=$bassIldDb dB)", bassIldDb in 0.5..4.5)
        assertTrue("6 kHz treble ILD must stay balanced & immersive without ear-slam ($trebleIldDb dB)", trebleIldDb in 8.5..15.5)
        assertTrue("Treble ILD ($trebleIldDb dB) must clearly exceed sub-bass ILD ($bassIldDb dB)", trebleIldDb > bassIldDb + 5.5)

        // 4. Airy Front vs Rear Pinna Cue at 7.4 kHz (clear behind-head cue WITHOUT muffling!)
        val pinnaCore = SkiftDspCore(sr)
        pinnaCore.updateParams(SkiftDspParams(spatial8d = true, orbit8dSpeedHz = orbitHz))
        val sig7k = makeStereoSine(sr, 7400.0, fullOrbitFrames, 0.30f)
        pinnaCore.processStereo(sig7k, fullOrbitFrames)
        var maxCenterRms = 0f
        var minCenterRms = Float.MAX_VALUE
        var ps = (sr * 0.40).toInt()
        while (ps + win < fullOrbitFrames) {
            var sumL = 0.0
            var sumR = 0.0
            for (i in ps until ps + win) {
                val vl = sig7k[i * 2]
                val vr = sig7k[i * 2 + 1]
                sumL += vl * vl
                sumR += vr * vr
            }
            val rL = sqrt(sumL / win).toFloat()
            val rR = sqrt(sumR / win).toFloat()
            // Near Front (0°) or Rear (180°), L and R levels are nearly balanced
            if (abs(rL - rR) < 0.03f) {
                val avg = 0.5f * (rL + rR)
                if (avg > maxCenterRms) maxCenterRms = avg
                if (avg < minCenterRms) minCenterRms = avg
            }
            ps += win / 4
        }
        assertTrue(
            "Rear 7.4 kHz pinna cue ($minCenterRms) must localize behind head without muffling vs front ($maxCenterRms)",
            minCenterRms < maxCenterRms * 0.85f && minCenterRms > maxCenterRms * 0.50f,
        )

        // 5. Smart Music-Adaptive Dynamic Speed: energetic beat-pulsing music orbits faster than a quiet passage
        fun countLrCrossings(energetic: Boolean): Int {
            val c = SkiftDspCore(sr)
            c.updateParams(SkiftDspParams(spatial8d = true, orbit8dSpeedHz = 0.35f))
            val sec = 8
            val n = sr * sec
            val buf = FloatArray(n * 2)
            for (i in 0 until n) {
                val t = i.toDouble() / sr
                val amp = if (energetic) {
                    val beatPhase = (t * 2.0) % 1.0 // 120 BPM kick hits
                    val kick = kotlin.math.exp(-beatPhase * 12.0)
                    (0.32 + 0.52 * kick).toFloat()
                } else {
                    0.10f
                }
                val tone = (sin(2.0 * PI * 900.0 * t) + 0.6 * sin(2.0 * PI * 80.0 * t)).toFloat() * amp * 0.5f
                buf[i * 2] = tone
                buf[i * 2 + 1] = tone
            }
            c.processStereo(buf, n)
            // Count L/R dominance crossings in 40ms frames after 0.5s settle
            val step = (sr * 0.04).toInt()
            var prevSign = 0
            var crossings = 0
            var k = (sr * 0.5).toInt()
            while (k + step < n) {
                var eL = 0.0
                var eR = 0.0
                for (j in k until k + step) {
                    val vl = buf[j * 2]
                    val vr = buf[j * 2 + 1]
                    assertTrue("Dynamic 8D sample must remain finite", vl.isFinite() && vr.isFinite())
                    eL += vl * vl
                    eR += vr * vr
                }
                val sign = if (eR > eL * 1.15) 1 else if (eL > eR * 1.15) -1 else 0
                if (sign != 0) {
                    if (prevSign != 0 && sign != prevSign) crossings++
                    prevSign = sign
                }
                k += step
            }
            return crossings
        }

        val quietCrossings = countLrCrossings(energetic = false)
        val beatCrossings = countLrCrossings(energetic = true)
        assertTrue(
            "Energetic beat music ($beatCrossings L/R sweeps) must orbit faster than quiet passage ($quietCrossings sweeps)",
            beatCrossings >= quietCrossings + 2,
        )

        // 6. Click-free smooth toggle OFF mid-playback
        val toggleCore = SkiftDspCore(sr)
        toggleCore.updateParams(SkiftDspParams(spatial8d = true, orbit8dSpeedHz = 0.5f))
        val blockA = makeStereoSine(sr, 440.0, 4800, 0.35f)
        toggleCore.processStereo(blockA, 4800)
        val lastSampleL = blockA[(4800 - 1) * 2]
        toggleCore.updateParams(SkiftDspParams(spatial8d = false))
        val blockB = FloatArray(4800 * 2)
        for (i in 0 until 4800) {
            val s = (0.35 * sin(2.0 * PI * 440.0 * (4800 + i) / sr)).toFloat()
            blockB[i * 2] = s
            blockB[i * 2 + 1] = s
        }
        toggleCore.processStereo(blockB, 4800)
        val boundaryJump = abs(blockB[0] - lastSampleL)
        assertTrue("Toggling 8D OFF mid-song must crossfade smoothly with zero click (jump=$boundaryJump)", boundaryJump < 0.06f)
    }

    @Test
    fun matchedWideHighBellHighShelfAndGraphicMidpointsHighAccuracy() {
        val sr = 44100

        fun measureSteadyDb(params: SkiftDspParams, freqHz: Double): Double {
            val core = SkiftDspCore(sr)
            core.updateParams(params)
            val tone = makeStereoSine(sr, freqHz, sr / 2, amp = 0.2f)
            val dry = rms(tone, sr / 6, sr / 4)
            core.processStereo(tone, sr / 2)
            val wet = rms(tone, sr / 6, sr / 4)
            return 20.0 * kotlin.math.log10((wet / dry).toDouble())
        }

        // 1. Wide high-frequency bell (16 kHz, Q=0.70, +12 dB at 44.1 kHz):
        //    Old Orfanidis g1-clamp leaked +11.57 dB at f_lo=8246 Hz (analog = +6.00 dB)!
        val wideBellParams = SkiftDspParams(
            eqEnabled = true,
            eqMode = "parametric",
            limiterEnabled = false,
            parametricBands = listOf(ParametricBandSpec("peaking", 16000f, 12.0f, 0.70f, "stereo", true)),
        )
        assertEquals("16 kHz wide bell peak must hit +12.0 dB", 12.0, measureSteadyDb(wideBellParams, 16000.0), 0.25)
        assertEquals("16 kHz Q=0.70 lower half-gain edge (8246 Hz) must match analog +6.0 dB", 6.0, measureSteadyDb(wideBellParams, 8246.0), 0.55)

        // 2. Nyquist-matched High Shelf (12 kHz, Q=0.7071, +8 dB at 44.1 kHz):
        //    Plain RBJ cramped to +7.36 dB at 16 kHz; analog prototype is +5.98 dB.
        val hscParams = SkiftDspParams(
            eqEnabled = true,
            eqMode = "parametric",
            limiterEnabled = false,
            parametricBands = listOf(ParametricBandSpec("high_shelf", 12000f, 8.0f, 0.7071f, "stereo", true)),
        )
        assertEquals("Matched 12 kHz +8 dB High Shelf at 16 kHz must match analog +5.98 dB", 5.98, measureSteadyDb(hscParams, 16000.0), 0.35)

        // Exact High-Shelf boost + cut cancellation
        val hscCancelParams = SkiftDspParams(
            eqEnabled = true,
            eqMode = "parametric",
            limiterEnabled = false,
            parametricBands = listOf(
                ParametricBandSpec("high_shelf", 12000f, 8.0f, 0.7071f, "stereo", true),
                ParametricBandSpec("high_shelf", 12000f, -8.0f, 0.7071f, "stereo", true),
            ),
        )
        assertEquals("Matched High Shelf boost+cut must cancel to 0.0 dB", 0.0, measureSteadyDb(hscCancelParams, 16000.0), 0.05)

        // 3. 2N-1 Midpoint-Weighted Graphic EQ eliminates inter-band comb ripple
        val flat10 = SkiftDspParams(
            eqEnabled = true,
            eqMode = "graphic",
            graphicBandCount = 10,
            graphicBandsDb = FloatArray(10) { 6.0f },
            limiterEnabled = false,
        )
        val mid10Db = measureSteadyDb(flat10, kotlin.math.sqrt(250.0 * 500.0))
        assertEquals("10-band flat +6 dB midpoint must stay smooth (< 0.30 dB ripple)", 6.0, mid10Db, 0.30)

        val flat31 = SkiftDspParams(
            eqEnabled = true,
            eqMode = "graphic",
            graphicBandCount = 31,
            graphicBandsDb = FloatArray(31) { 6.0f },
            limiterEnabled = false,
        )
        val mid31Db = measureSteadyDb(flat31, kotlin.math.sqrt(1000.0 * 1250.0))
        assertEquals("31-band flat +6 dB midpoint must stay smooth (< 0.35 dB ripple)", 6.0, mid31Db, 0.35)
    }

    @Test
    fun itu1770SCurveLookAheadLimiterPreventsInterSamplePeakOvershootAndNoiseShapingLowersMidbandFloor() {
        val sr = 48000
        val core = SkiftDspCore(sr)
        core.updateParams(
            SkiftDspParams(
                eqEnabled = true,
                eqMode = "parametric",
                limiterEnabled = true,
                limiterThresholdDb = -0.3f,
                parametricBands = listOf(ParametricBandSpec("peaking", 1000f, 0.5f, 1.41f, "stereo", true)),
            )
        )
        // Worst-case ITU-R BS.1770 fs/4 inter-sample peak burst (+12 dB sudden jump at 45° phase)
        val frames = 1024
        val buf = FloatArray(frames * 2)
        for (i in 256 until frames) {
            val s = (3.5 * sin(0.5 * PI * i + 0.25 * PI)).toFloat()
            buf[i * 2] = s
            buf[i * 2 + 1] = s
        }
        core.processStereo(buf, frames)
        val ceiling = 10.0.pow(-0.3 / 20.0).toFloat()
        var maxSamplePeak = 0f
        for (s in buf) {
            val a = abs(s)
            if (a > maxSamplePeak) maxSamplePeak = a
        }
        assertTrue("ITU-1770 C1 S-curve limiter must hold fs/4 +12 dB burst <= ceiling ($ceiling), got $maxSamplePeak", maxSamplePeak <= ceiling * 1.005f)
        // Because fs/4 sample peak is 0.7071 * truePeak, an ITU-1770 limiter must actually pull sample peak down to ~0.7071 * ceiling!
        assertTrue("ITU-1770 4x FIR must catch inter-sample peak (sample peak should be <= 0.78, got $maxSamplePeak)", maxSamplePeak <= 0.78f)

        // Verify Peak-Adaptive 64-band DynamicsProcessing cutoffs resolve sharp Q=12 peak at 7320 Hz
        val fc = 7320.0
        val q = 12.0
        val gDb = 10.0
        val aLin = 10.0.pow(gDb / 40.0)
        val base = ArrayList<Float>(100)
        for (i in 0 until 96) base.add((20.0 * 1000.0.pow(i / 95.0)).toFloat())
        val hb = 0.5 / q
        val sRoot = sqrt(hb * hb + 1.0)
        base.add(fc.toFloat())
        base.add((fc * (-hb + sRoot)).toFloat())
        base.add((fc * (hb + sRoot)).toFloat())
        base.sort()
        val curveFreqs = base.toFloatArray()
        val curveGains = FloatArray(curveFreqs.size) { idx ->
            val f = curveFreqs[idx].toDouble()
            val u = f / fc - fc / f
            (10.0 * kotlin.math.log10((u * u + (aLin / q) * (aLin / q)) / (u * u + 1.0 / (aLin * q * aLin * q)))).toFloat()
        }
        val fixed64 = FloatArray(64) { idx ->
            if (idx == 63) 20000f else (20.0 * 1000.0.pow((idx + 1).toDouble() / 64.0)).toFloat().coerceAtMost(19800f)
        }
        val adaptive64 = SystemEqCurveMath.computeAdaptiveCutoffs(64, curveFreqs, curveGains, curveGains, fixed64)
        var captured = 0f
        for (i in 0 until 64) {
            val lo = if (i == 0) 20f else adaptive64[i - 1]
            val hi = adaptive64[i]
            if (lo <= fc.toFloat() && fc.toFloat() <= hi) {
                captured = SystemEqCurveMath.computeBandGainDb(lo, hi, curveFreqs, curveGains, curveGains, 0)
                break
            }
        }
        assertTrue("Peak-Adaptive 64-band cutoffs must capture Q=12 +10 dB peak > +9.0 dB (got $captured dB)", captured > 9.0f)

        // Verify 3rd-order psychoacoustic noise-shaped 16-bit dither measurably lowers 3.5 kHz quantization noise
        val nSamples = 8192
        val silentStereo = FloatArray(nSamples * 2) // 0.0 digital silence -> isolates pure dither noise floor
        val flatOut = java.nio.ByteBuffer.allocate(nSamples * 4).order(java.nio.ByteOrder.nativeOrder())
        val shapedOut = java.nio.ByteBuffer.allocate(nSamples * 4).order(java.nio.ByteOrder.nativeOrder())
        LegacyPcm.encodeFromStereoFloat(
            srcStereo = silentStereo,
            sampleCount = nSamples * 2,
            outEncoding = androidx.media3.common.C.ENCODING_PCM_16BIT,
            outBuffer = flatOut,
            applyTpdfDither = true,
            ditherRng = intArrayOf(0x1234567),
            noiseShapeState = null,
        )
        LegacyPcm.encodeFromStereoFloat(
            srcStereo = silentStereo,
            sampleCount = nSamples * 2,
            outEncoding = androidx.media3.common.C.ENCODING_PCM_16BIT,
            outBuffer = shapedOut,
            applyTpdfDither = true,
            ditherRng = intArrayOf(0x1234567),
            noiseShapeState = FloatArray(6),
        )
        flatOut.flip(); shapedOut.flip()
        // Band-averaged DFT power across peak ear-sensitivity band 2.5..4.5 kHz (left channel)
        fun bandPower(buf: java.nio.ByteBuffer): Double {
            var total = 0.0
            for (k in 0..16) {
                val freqHz = 2500.0 + k * 125.0
                var re = 0.0; var im = 0.0
                for (i in 0 until nSamples) {
                    val s = buf.getShort(i * 4).toDouble()
                    val ang = 2.0 * PI * freqHz * i / 44100.0
                    re += s * kotlin.math.cos(ang)
                    im -= s * sin(ang)
                }
                total += re * re + im * im
            }
            return total / 17.0
        }
        val flatMid = bandPower(flatOut)
        val shapedMid = bandPower(shapedOut)
        val gainDb = 10.0 * kotlin.math.log10((flatMid / shapedMid.coerceAtLeast(1e-9)))
        assertTrue("3rd-order psychoacoustic dither must reduce 2.5–4.5 kHz noise floor by > 14 dB (got $gainDb dB)", gainDb > 14.0)
    }

    @Test
    fun heavyBassBoostAndSubSonicRumbleStayCrackleFreeWithUltraLowThdAndImd() {
        val sr = 48000
        val frames = sr // 1.0 second
        val core = SkiftDspCore(sr)
        // Extreme bass boost: Bass knob +12 dB @ 95 Hz + 31/62 Hz EQ +6 dB + Bass-Safe ITU-1770 Limiter ON
        val heavyEq = FloatArray(10) { i -> if (i <= 1) 6.0f else 0.0f }
        core.updateParams(
            SkiftDspParams(
                toneEnabled = true,
                bassGainDb = 12.0f,
                bassFreqHz = 95.0f,
                bassQ = 0.71f,
                eqEnabled = true,
                eqMode = "graphic",
                graphicBandCount = 10,
                graphicBandsDb = heavyEq,
                limiterEnabled = true,
                limiterThresholdDb = -0.3f,
            )
        )

        // Realistic heavy bass mix: 40 Hz sub-bass (0.70) + 10 Hz infrasonic rumble (0.35) + 7 kHz vocal (0.22)
        val mix = FloatArray(frames * 2)
        for (i in 0 until frames) {
            val s = (
                0.70 * sin(2.0 * PI * 40.0 * i / sr) +
                    0.35 * sin(2.0 * PI * 10.0 * i / sr) +
                    0.22 * sin(2.0 * PI * 7000.0 * i / sr)
                ).toFloat()
            mix[i * 2] = s
            mix[i * 2 + 1] = s
        }
        core.processStereo(mix, frames)

        val ceiling = 10.0.pow(-0.3 / 20.0).toFloat()
        var maxPeak = 0f
        for (s in mix) {
            assertTrue("Output sample must stay finite", s.isFinite())
            val a = abs(s)
            if (a > maxPeak) maxPeak = a
        }
        assertTrue("Max peak ($maxPeak) must stay <= ceiling ($ceiling) with zero clipping", maxPeak <= ceiling * 1.005f)

        // Analyze steady-state second half (0.5s..1.0s)
        val start = frames / 2
        val len = frames - start
        fun toneMag(freqHz: Double): Double {
            var re = 0.0; var im = 0.0
            val w = 2.0 * PI * freqHz / sr
            for (i in 0 until len) {
                val x = mix[(start + i) * 2].toDouble()
                re += x * kotlin.math.cos(w * i)
                im -= x * sin(w * i)
            }
            return sqrt(re * re + im * im) * 2.0 / len
        }

        val f40 = toneMag(40.0)
        val h120 = toneMag(120.0)
        val h200 = toneMag(200.0)
        val bassThdPct = 100.0 * sqrt(h120 * h120 + h200 * h200) / f40.coerceAtLeast(1e-9)

        val f7k = toneMag(7000.0)
        val sbLo = toneMag(6920.0)
        val sbHi = toneMag(7080.0)
        val vocalImdPct = 100.0 * sqrt(sbLo * sbLo + sbHi * sbHi) / f7k.coerceAtLeast(1e-9)
        val vocalDropDb = 20.0 * kotlin.math.log10((f7k / 0.22).coerceAtLeast(1e-6))

        val rumble10 = toneMag(10.0)
        assertTrue("20 Hz Sub-Sonic DC Guard must attenuate 10 Hz rumble cleanly (got $rumble10 vs 40 Hz $f40)", rumble10 < f40 * 0.25)
        assertTrue("Bass THD must stay < 0.5% for crackle-free sub-bass (got $bassThdPct%)", bassThdPct < 0.5)
        assertTrue("Vocal 7 kHz SMPTE IMD must stay < 0.6% (got $vocalImdPct%)", vocalImdPct < 0.6)
        assertTrue("2-Band Split Bass Guard must preserve vocal loudness > -5.5 dB (got $vocalDropDb dB)", vocalDropDb > -5.5)

        // Verify 100% transparency on clean moderate signal (zero coloration when bass is below ceiling)
        val cleanCore = SkiftDspCore(sr)
        cleanCore.updateParams(
            SkiftDspParams(
                toneEnabled = true,
                bassGainDb = 0.0f,
                trebleGainDb = 0.0f,
                limiterEnabled = true,
                limiterThresholdDb = -0.3f,
            )
        )
        val clean = makeStereoSine(sr, 1000.0, sr / 2, amp = 0.45f)
        val dryRms = rms(clean, sr / 6, sr / 4)
        cleanCore.processStereo(clean, sr / 2)
        val wetRms = rms(clean, sr / 6, sr / 4)
        val deltaDb = 20.0 * kotlin.math.log10((wetRms / dryRms).toDouble())
        assertEquals("Clean moderate audio must remain bit-transparent with 2-Band Bass-Safe Limiter", 0.0, deltaDb, 0.05)
    }

    @Test
    fun switchingSoundEffectsProducesZeroSampleDiscontinuities() {
        val sr = 48000
        val core = SkiftDspCore(sr)
        val blockFrames = 256
        val block = FloatArray(blockFrames * 2)
        var sampleIndex = 0L
        var prevL = 0f
        var prevR = 0f
        var hasPrev = false
        var worstJump = 0f
        var worstStage = ""

        fun feedBlocks(stageLabel: String, blocks: Int) {
            repeat(blocks) {
                for (i in 0 until blockFrames) {
                    val t = sampleIndex.toDouble() / sr
                    block[i * 2] = (sin(2.0 * PI * 330.0 * t) * 0.40).toFloat()
                    block[i * 2 + 1] = (sin(2.0 * PI * 330.0 * t + 0.9) * 0.40).toFloat()
                    sampleIndex++
                }
                core.processStereo(block, blockFrames)
                for (i in 0 until blockFrames) {
                    val l = block[i * 2]
                    val r = block[i * 2 + 1]
                    assertTrue("Sample L finite at $stageLabel", l.isFinite())
                    assertTrue("Sample R finite at $stageLabel", r.isFinite())
                    if (hasPrev) {
                        val jl = abs(l - prevL)
                        val jr = abs(r - prevR)
                        val j = maxOf(jl, jr)
                        if (j > worstJump) {
                            worstJump = j
                            worstStage = stageLabel
                        }
                    }
                    prevL = l
                    prevR = r
                    hasPrev = true
                }
            }
        }

        val sequence = listOf(
            "neutral_start" to SkiftDspParams(),
            "reverb_hall" to SkiftDspParams(reverbSpace = "hall", reverbWet = 0.50f, reverbDecaySec = 2.6f),
            "reverb_cathedral" to SkiftDspParams(reverbSpace = "cathedral", reverbWet = 0.55f, reverbDecaySec = 4.2f),
            "reverb_plate" to SkiftDspParams(reverbSpace = "plate", reverbWet = 0.45f, reverbDecaySec = 1.8f),
            "reverb_reverse" to SkiftDspParams(reverbSpace = "reverse", reverbWet = 0.45f, reverbDecaySec = 2.0f),
            "delay_chorus" to SkiftDspParams(delayMix = 0.35f, delayTimeMs = 240f, delayPingPong = true, chorusMix = 0.40f),
            "spatial_atmos" to SkiftDspParams(spatialAudioService = "dolby_atmos"),
            "spatial_dtsx" to SkiftDspParams(spatialAudioService = "dts_x"),
            "spatial_sony360" to SkiftDspParams(spatialAudioService = "sony_360ra"),
            "spatial_off" to SkiftDspParams(spatialAudioService = "off"),
            "mono_swap" to SkiftDspParams(monoDownmix = true, swapChannels = true, limiterEnabled = true),
            "bypass_all" to SkiftDspParams(masterBypass = true, reverbWet = 0.5f, delayMix = 0.4f, spatialAudioService = "dts_x"),
            "back_to_neutral" to SkiftDspParams(),
        )

        for ((label, params) in sequence) {
            core.updateParams(params)
            feedBlocks(label, 25) // ~133 ms per stage
        }

        assertTrue(
            "Max sample-to-sample jump across all FX switches must stay click-free (< 0.14), got $worstJump at $worstStage",
            worstJump < 0.14f,
        )
        assertTrue(
            "After settling at neutral, isCurrentlyNeutral() must return true",
            core.isCurrentlyNeutral(),
        )
    }
}
