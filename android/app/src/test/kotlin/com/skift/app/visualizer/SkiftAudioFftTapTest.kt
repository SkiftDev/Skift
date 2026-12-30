package com.skift.app.visualizer

import androidx.media3.common.C
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.sin

class SkiftAudioFftTapTest {

    private var fakeTimeNs = 10_000_000_000L // 10 s

    @Before
    fun setUp() {
        SkiftAudioFftTap.nanoClock = { fakeTimeNs }
        SkiftAudioFftTap.setAppInForeground(true)
        SkiftAudioFftTap.clear()
        SkiftAudioFftTap.touchConsumerRead()
    }

    @After
    fun tearDown() {
        SkiftAudioFftTap.clear()
    }

    private fun u8(frame: ByteArray, index: Int): Int = frame[index].toInt() and 0xFF

    private fun pushStereoChunk(
        frameCount: Int,
        sampleRate: Int = 48000,
        startSample: Int = 0,
        generator: (Int) -> Float,
    ) {
        val stereo = FloatArray(frameCount * 2)
        for (f in 0 until frameCount) {
            val s = generator(startSample + f)
            stereo[f shl 1] = s
            stereo[(f shl 1) + 1] = s
        }
        SkiftAudioFftTap.pushInterleavedStereo(stereo, frameCount, sampleRate)
    }

    @Test
    fun stereoMeterUsesSeparateChannelsAndPreservesLegacyBandCount() {
        val pcm = FloatArray(8192) { if (it % 2 == 0) 0.25f else -0.5f }
        SkiftAudioFftTap.pushInterleavedStereo(pcm, 4096, 44100)
        assertEquals(36, SkiftAudioFftTap.readLogSpectrumBands(36).size)
        val frame = SkiftAudioFftTap.readLogSpectrumBands(36, stereo = true)
        assertEquals(listOf(0.25, 0.5, 0.25, 0.5, 44100.0), frame.takeLast(5))
        SkiftAudioFftTap.clear()
        assertTrue(SkiftAudioFftTap.readLogSpectrumBands(36, true).all { it == 0.0 })
    }

    @Test
    fun driversRespondIndependentlyToEncodedBassAndRejectTreble() {
        for (rate in listOf(44100, 48000, 96000)) {
            SkiftAudioFftTap.clear()
            SkiftAudioFftTap.touchConsumerRead()
            val pcm = ByteBuffer.allocate(rate / 10 * 4).order(ByteOrder.LITTLE_ENDIAN)
            for (i in 0 until rate / 10) {
                pcm.putShort((16000 * sin(2 * PI * 55 * i / rate)).toInt().toShort())
                pcm.putShort((26000 * sin(2 * PI * 1700 * i / rate)).toInt().toShort())
            }
            pcm.flip()
            SkiftAudioFftTap.pushEncodedPcm(pcm, C.ENCODING_PCM_16BIT, 2, rate)
            val frame = SkiftAudioFftTap.readLogSpectrumBands(36, stereo = true, drivers = true)
            assertEquals(45, frame.size)
            assertTrue("Sustained bass at $rate", frame[41] > .18)
            assertTrue("Sustain should not keep striking", frame[42] < .10)
            assertTrue("Treble must not drive the other cone", frame[43] < .005 && frame[44] < .005)
        }
    }

    @Test
    fun driverPressureSurvivesStereoCancellationAndReturnsToSilence() {
        val pcm = FloatArray(9600) {
            val x = (.5 * sin(2.0 * PI * 65.0 * (it / 2) / 48000)).toFloat()
            if (it % 2 == 0) x else -x
        }
        SkiftAudioFftTap.pushInterleavedStereo(pcm, 4800, 48000)
        val frame = SkiftAudioFftTap.readLogSpectrumBands(36, true, true)
        assertTrue(frame.take(36).all { it == 0.0 })
        assertTrue(frame[41] > .15 && frame[43] > .15)
        pushStereoChunk(4800) { 0f }
        assertTrue(SkiftAudioFftTap.readLogSpectrumBands(36, true, true).takeLast(4).all { it == 0.0 })
    }

    @Test
    fun speakerClockCompensates900msAudioTrackBuffer() {
        val sr = 48000
        // Simulate 1.0 s of buffered PCM: silence for 0..900 ms, then a sharp 60 Hz kick at 900..940 ms
        val silenceFrames = (0.900 * sr).toInt()
        val kickFrames = (0.040 * sr).toInt()
        val tailFrames = (0.060 * sr).toInt()

        pushStereoChunk(silenceFrames, sr) { 0f }
        pushStereoChunk(kickFrames, sr) { i ->
            (0.60 * sin(2.0 * PI * 60.0 * i / sr)).toFloat()
        }
        pushStereoChunk(tailFrames, sr) { 0f }

        // Anchor the ring write head to mediaTime = 1,000,000 us (1.0 s)
        SkiftAudioFftTap.onSinkBufferQueued(1_000_000L, sr)

        // 1) Speaker is currently at 100 ms (800 ms BEFORE the kick leaves the speaker!)
        SkiftAudioFftTap.onSinkPlaybackPosition(100_000L, 1.0f, true)
        val earlyFrame = SkiftAudioFftTap.readPackedFrameBytes()
        assertTrue(SkiftAudioFftTap.readLogSpectrumBands(36, true, true).takeLast(4).all { it == 0.0 })
        assertEquals(SkiftAudioFftTap.PACKED_LEN, earlyFrame.size)
        val earlyFlags = u8(earlyFrame, SkiftAudioFftTap.META_FLAGS)
        assertTrue(
            "Expected speaker clock sync flag",
            (earlyFlags and SkiftAudioFftTap.FLAG_SPEAKER_CLOCK_SYNCED) != 0,
        )
        assertTrue(
            "Kick buffered 800 ms in the future must NOT trigger early (was ${u8(earlyFrame, SkiftAudioFftTap.META_KICK_TRANSIENT)})",
            u8(earlyFrame, SkiftAudioFftTap.META_KICK_TRANSIENT) == 0,
        )
        assertTrue(
            "Sub energy must be 0 before kick arrives",
            u8(earlyFrame, SkiftAudioFftTap.META_SUB_ENERGY) == 0,
        )

        // 2) Advance speaker playhead to 892 ms (+18 ms visual lead -> targetFrame = 910 ms, right inside the kick attack!)
        fakeTimeNs += 100_000_000L
        SkiftAudioFftTap.touchConsumerRead()
        SkiftAudioFftTap.onSinkPlaybackPosition(892_000L, 1.0f, true)
        val syncedFrame = SkiftAudioFftTap.readPackedFrameBytes()
        val drivers = SkiftAudioFftTap.readLogSpectrumBands(36, true, true)
        assertTrue("BoomBox missed the buffered kick", drivers[42] > .25 && drivers[44] > .25)
        assertTrue(
            "Kick transient must punch strongly right on speaker hit (was ${u8(syncedFrame, SkiftAudioFftTap.META_KICK_TRANSIENT)})",
            u8(syncedFrame, SkiftAudioFftTap.META_KICK_TRANSIENT) >= 140,
        )
        assertTrue(
            "Kick impact must be strong on speaker hit (was ${u8(syncedFrame, SkiftAudioFftTap.META_KICK_IMPACT)})",
            u8(syncedFrame, SkiftAudioFftTap.META_KICK_IMPACT) >= 140,
        )
        assertTrue(
            "Low dominance must be high for pure kick (was ${u8(syncedFrame, SkiftAudioFftTap.META_LOW_DOMINANCE)})",
            u8(syncedFrame, SkiftAudioFftTap.META_LOW_DOMINANCE) >= 200,
        )
    }

    @Test
    fun loudMidHighVocalsAndChordsDoNotTriggerKickOrSubBass() {
        val sr = 48000
        // 120 ms of LOUD vocals/chords (880 Hz + 1760 Hz + 3100 Hz, peak ~0.78) with ZERO bass
        pushStereoChunk((0.120 * sr).toInt(), sr) { i ->
            val t = i.toDouble() / sr
            (0.32 * sin(2.0 * PI * 880.0 * t) +
                0.26 * sin(2.0 * PI * 1760.0 * t) +
                0.20 * sin(2.0 * PI * 3100.0 * t)).toFloat()
        }

        val frame = SkiftAudioFftTap.readPackedFrameBytes()
        val midHigh = u8(frame, SkiftAudioFftTap.META_MID_HIGH)
        val sub = u8(frame, SkiftAudioFftTap.META_SUB_ENERGY)
        val kickTrans = u8(frame, SkiftAudioFftTap.META_KICK_TRANSIENT)
        val kickImp = u8(frame, SkiftAudioFftTap.META_KICK_IMPACT)
        val lowDom = u8(frame, SkiftAudioFftTap.META_LOW_DOMINANCE)

        assertTrue("Vocal/chord chord should register as loud mid/high (was $midHigh)", midHigh >= 180)
        assertTrue("Loud vocal/chord must NOT trigger subEnergy (was $sub)", sub <= 5)
        assertTrue("Loud vocal/chord must NOT trigger kickTransient (was $kickTrans)", kickTrans <= 5)
        assertTrue("Loud vocal/chord must NOT trigger kickImpact (was $kickImp)", kickImp <= 5)
        assertTrue("Loud vocal/chord must have near-zero lowDominance (was $lowDom)", lowDom <= 15)
    }

    @Test
    fun edmDropKickPunchesCleanlyUnderLoudSupersaws() {
        val sr = 48000
        // 80 ms of loud supersaw chords alone, followed by a 16 ms 60 Hz kick impact layered on top!
        val baseFrames = (0.080 * sr).toInt()
        val hitFrames = (0.016 * sr).toInt()
        pushStereoChunk(baseFrames, sr, 0) { i ->
            val t = i.toDouble() / sr
            (0.24 * sin(2.0 * PI * 1200.0 * t) + 0.18 * sin(2.0 * PI * 2400.0 * t)).toFloat()
        }
        pushStereoChunk(hitFrames, sr, baseFrames) { i ->
            val t = i.toDouble() / sr
            (0.24 * sin(2.0 * PI * 1200.0 * t) +
                0.18 * sin(2.0 * PI * 2400.0 * t) +
                0.55 * sin(2.0 * PI * 60.0 * t)).toFloat()
        }

        val frame = SkiftAudioFftTap.readPackedFrameBytes()
        assertTrue(
            "Drop supersaws should be present in midHigh (was ${u8(frame, SkiftAudioFftTap.META_MID_HIGH)})",
            u8(frame, SkiftAudioFftTap.META_MID_HIGH) >= 90,
        )
        assertTrue(
            "Drop kick transient must punch strongly over loud supersaws (was ${u8(frame, SkiftAudioFftTap.META_KICK_TRANSIENT)})",
            u8(frame, SkiftAudioFftTap.META_KICK_TRANSIENT) >= 130,
        )
        assertTrue(
            "Drop kick impact must be strong (was ${u8(frame, SkiftAudioFftTap.META_KICK_IMPACT)})",
            u8(frame, SkiftAudioFftTap.META_KICK_IMPACT) >= 130,
        )
        assertTrue(
            "Drop lowDominance must pass NCS gate (was ${u8(frame, SkiftAudioFftTap.META_LOW_DOMINANCE)})",
            u8(frame, SkiftAudioFftTap.META_LOW_DOMINANCE) >= 130,
        )
    }

    @Test
    fun pure45HzSubBassProducesStrongSubAndDominance() {
        val sr = 48000
        pushStereoChunk((0.100 * sr).toInt(), sr) { i ->
            (0.50 * sin(2.0 * PI * 45.0 * i / sr)).toFloat()
        }

        val frame = SkiftAudioFftTap.readPackedFrameBytes()
        assertTrue(
            "45 Hz sub-bass should produce strong subEnergy (was ${u8(frame, SkiftAudioFftTap.META_SUB_ENERGY)})",
            u8(frame, SkiftAudioFftTap.META_SUB_ENERGY) >= 160,
        )
        assertTrue(
            "45 Hz sub-bass should have very high lowDominance (was ${u8(frame, SkiftAudioFftTap.META_LOW_DOMINANCE)})",
            u8(frame, SkiftAudioFftTap.META_LOW_DOMINANCE) >= 230,
        )
        assertTrue(
            "45 Hz sub-bass should have negligible midHigh (was ${u8(frame, SkiftAudioFftTap.META_MID_HIGH)})",
            u8(frame, SkiftAudioFftTap.META_MID_HIGH) <= 5,
        )
    }

    @Test
    fun seekFlushClearsStaleBufferCleanly() {
        val sr = 48000
        pushStereoChunk((0.080 * sr).toInt(), sr) { i ->
            (0.60 * sin(2.0 * PI * 60.0 * i / sr)).toFloat()
        }
        SkiftAudioFftTap.onSinkFlush()

        val frame = SkiftAudioFftTap.readPackedFrameBytes()
        assertEquals(0, u8(frame, SkiftAudioFftTap.META_SUB_ENERGY))
        assertEquals(0, u8(frame, SkiftAudioFftTap.META_KICK_TRANSIENT))
        assertEquals(0, u8(frame, SkiftAudioFftTap.META_KICK_IMPACT))
        assertEquals(0, u8(frame, SkiftAudioFftTap.META_MID_HIGH))
    }

    @Test
    fun encodedPcm16TapCapturesWithoutMutatingOriginalBuffer() {
        val sr = 48000
        val frames = 4096
        val buf = ByteBuffer.allocate(frames * 4).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until frames) {
            val s = ((0.55 * sin(2.0 * PI * 60.0 * i / sr)) * 32767.0).toInt().toShort()
            buf.putShort(s)
            buf.putShort(s)
        }
        buf.flip()
        val snapshot = ByteArray(buf.remaining())
        buf.duplicate().get(snapshot)

        SkiftAudioFftTap.pushEncodedPcm(buf.duplicate(), C.ENCODING_PCM_16BIT, 2, sr)

        // Verify original buffer position & bytes untouched (bit-perfect safe!)
        assertEquals(0, buf.position())
        val after = ByteArray(buf.remaining())
        buf.duplicate().get(after)
        assertTrue("Original PCM buffer must remain bit-identical", snapshot.contentEquals(after))

        val frame = SkiftAudioFftTap.readPackedFrameBytes()
        assertTrue(
            "Bit-perfect PCM16 tap must feed kick/sub metrics (was ${u8(frame, SkiftAudioFftTap.META_SUB_ENERGY)})",
            u8(frame, SkiftAudioFftTap.META_SUB_ENERGY) >= 140,
        )
    }
}
