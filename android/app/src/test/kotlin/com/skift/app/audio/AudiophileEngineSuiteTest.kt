package com.skift.app.audio

import androidx.media3.common.C
import com.skift.app.audio.bitperfect.BitPerfectOutput
import com.skift.app.audio.bitperfect.BitPerfectPcm
import com.skift.app.audio.bitperfect.DacFormatConverter
import com.skift.app.audio.bitperfect.DitherMode
import com.skift.app.audio.bitperfect.DsdTransportMode
import com.skift.app.audio.bitperfect.OversamplingMode
import com.skift.app.audio.bitperfect.PcmToDsdMode
import com.skift.app.audio.bitperfect.ResamplerFilterMode
import com.skift.app.audio.bitperfect.ShibataDither
import com.skift.app.audio.bitperfect.usb.DacDsdPreference
import com.skift.app.audio.bitperfect.usb.DacVolumePreference
import com.skift.app.audio.bitperfect.usb.FeedbackClockDriftTracker
import com.skift.app.audio.bitperfect.usb.PersistedDsdCapabilities
import com.skift.app.audio.bitperfect.usb.UsbDacProfile
import com.skift.app.audio.bitperfect.usb.UsbDacProfileStore
import com.skift.app.audio.bitperfect.usb.UsbVolume
import com.skift.app.audio.bitperfect.usb.UsbdacSessionHost
import com.skift.app.audio.dsd.DsdBlockDecoder
import com.skift.app.audio.dsd.DsdContainer
import com.skift.app.audio.dsd.DsdFilter
import com.skift.app.audio.dsd.DsdFormat
import com.skift.app.audio.dsd.DsdRawBlock
import com.skift.app.audio.dsd.DstDecoder
import com.skift.app.audio.dsd.PcmToDsdModulator
import com.skift.app.audio.dsd.SacdIsoParser
import com.skift.app.audio.pipeline.LiveAudioForensics
import com.skift.app.dsp.LegacyPcm
import com.skift.app.dsp.SkiftDspCore
import com.skift.app.dsp.SkiftDspParams
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.log10
import kotlin.math.sin
import kotlin.math.sqrt

class AudiophileEngineSuiteTest {

    @Test
    fun hardwareReplayGainRespectsEarSafetyCeilingAndPerDacProfilesRoundTrip() {
        val snap = UsbVolume.Snapshot(
            available = true,
            minDb = -60.0,
            maxDb = 0.0,
            currentDb = -20.0,
            restoreLimitDb = -10.0,
        )

        // Quietening ReplayGain (-6.4 dB) shifts hardware attenuator accurately with zero PCM scaling
        val atten = BitPerfectOutput.computeHardwareReplayGainTarget(
            userBaseDb = -20.0,
            replayGainDb = -6.4,
            snapshot = snap,
        )
        assertTrue(atten.active)
        assertEquals(-26.4, atten.targetHardwareDb, 0.001)
        assertEquals(-6.4, atten.appliedOffsetDb, 0.001)

        // Positive ReplayGain (+8 dB) never exceeds safe ceiling (-10 dB)
        val capped = BitPerfectOutput.computeHardwareReplayGainTarget(
            userBaseDb = -12.0,
            replayGainDb = 8.0,
            snapshot = snap,
        )
        assertEquals(-10.0, capped.targetHardwareDb, 0.001)
        assertEquals(2.0, capped.appliedOffsetDb, 0.001)

        // Per-DAC profile encode/decode + DSD preference routing
        UsbDacProfileStore.clearInMemoryForTest()
        val profile = UsbDacProfile(
            dacKey = "1234:abcd:ser99",
            displayName = "Cayin RU7",
            keepDacParked = true,
            hardwareReplayGainEnabled = true,
            dsdPreference = DacDsdPreference.DOP_ONLY,
            volumePreference = DacVolumePreference.AUTO,
            safeVolumeCeilingDb = -24.0,
        )
        val decoded = UsbDacProfile.decode(profile.dacKey, profile.encode())
        assertEquals(profile, decoded)

        val caps = PersistedDsdCapabilities(
            channels = setOf(2),
            nativeDsdBitRates = setOf(2_822_400, 5_644_800),
            dopMaxDsdBitRate = 5_644_800,
        )
        assertEquals(
            DsdTransportMode.DOP,
            UsbdacSessionHost.resolveDsdMode(caps, 2_822_400, 2, DacDsdPreference.DOP_ONLY),
        )
        assertEquals(
            DsdTransportMode.NONE,
            UsbdacSessionHost.resolveDsdMode(caps, 2_822_400, 2, DacDsdPreference.PCM_ONLY),
        )
    }

    @Test
    fun liveForensicsDetectsFake24BitVerifiesWireCrc32MeasuresIspAndLufs() {
        // 1. Fake 24-bit (16-bit audio zero-padded into 24-bit container)
        LiveAudioForensics.reset(sampleRate = 48_000, containerBitDepth = 24)
        val frames = 26_000
        val fake24 = ByteBuffer.allocate(frames * 6).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until frames) {
            val s16 = (sin(2.0 * PI * 1000.0 * i / 48_000.0) * 16000.0).toInt()
            val s24 = s16 shl 8 // bottom 8 bits strictly zero!
            repeat(2) {
                fake24.put((s24 and 0xFF).toByte())
                fake24.put(((s24 ushr 8) and 0xFF).toByte())
                fake24.put(((s24 ushr 16) and 0xFF).toByte())
            }
        }
        fake24.flip()
        // Wire buffer is identical -> verify 0 bit diffs and non-empty CRC32
        LiveAudioForensics.observeIntegerPcmBlock(
            input = fake24,
            inputOffset = 0,
            inputBytes = fake24.remaining(),
            inputEncoding = C.ENCODING_PCM_24BIT,
            channels = 2,
            sampleRate = 48_000,
            wireOutput = fake24,
            wireOffset = 0,
            wireBytes = fake24.remaining(),
            wireBits = 24,
            verifyWireIdentity = true,
        )
        val snapFake = LiveAudioForensics.snapshot()
        assertEquals(24, snapFake.containerBitDepth)
        assertEquals(16, snapFake.effectiveBitDepth)
        assertTrue("Zero-padded 16-in-24 PCM must be flagged", snapFake.isZeroPaddedBitDepth)
        assertEquals(0, snapFake.bitActivityMask and 0xFF)
        assertTrue(snapFake.wireIntegrityVerified)
        assertEquals(0L, snapFake.wireBitDiffCount)
        assertEquals(8, snapFake.wireCrc32Hex.length)

        // Flip 1 wire bit -> must catch exact bit diff immediately
        val corruptedWire = ByteBuffer.allocate(fake24.limit()).order(ByteOrder.LITTLE_ENDIAN)
        corruptedWire.put(fake24.duplicate())
        corruptedWire.put(0, (corruptedWire.get(0).toInt() xor 0x01).toByte())
        corruptedWire.flip()
        LiveAudioForensics.observeIntegerPcmBlock(
            input = fake24,
            inputOffset = 0,
            inputBytes = 60,
            inputEncoding = C.ENCODING_PCM_24BIT,
            channels = 2,
            sampleRate = 48_000,
            wireOutput = corruptedWire,
            wireOffset = 0,
            wireBytes = 60,
            wireBits = 24,
            verifyWireIdentity = true,
        )
        assertFalse(LiveAudioForensics.snapshot().wireIntegrityVerified)
        assertEquals(1L, LiveAudioForensics.snapshot().wireBitDiffCount)

        // 2. Genuine 24-bit PCM -> effectiveBitDepth == 24, not zero-padded
        LiveAudioForensics.reset(sampleRate = 48_000, containerBitDepth = 24)
        val true24 = ByteBuffer.allocate(frames * 6).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until frames) {
            val s24 = (sin(2.0 * PI * 1000.0 * i / 48_000.0) * 4_000_000.0).toInt() or (i and 1)
            repeat(2) {
                true24.put((s24 and 0xFF).toByte())
                true24.put(((s24 ushr 8) and 0xFF).toByte())
                true24.put(((s24 ushr 16) and 0xFF).toByte())
            }
        }
        true24.flip()
        LiveAudioForensics.observeIntegerPcmBlock(
            input = true24,
            inputOffset = 0,
            inputBytes = true24.remaining(),
            inputEncoding = C.ENCODING_PCM_24BIT,
            channels = 2,
            sampleRate = 48_000,
        )
        val snapTrue = LiveAudioForensics.snapshot()
        assertEquals(24, snapTrue.effectiveBitDepth)
        assertFalse(snapTrue.isZeroPaddedBitDepth)

        // 3. ITU-R BS.1770-4 True-Peak ISP overshoot (+3.01 dBTP on fs/4 [+1, +1, -1, -1])
        LiveAudioForensics.reset(sampleRate = 48_000, containerBitDepth = 16)
        val ispWave = FloatArray(1024 * 2)
        val pattern = floatArrayOf(0.9999f, 0.9999f, -0.9999f, -0.9999f)
        for (i in 0 until 1024) {
            val v = pattern[i and 3]
            ispWave[i * 2] = v
            ispWave[i * 2 + 1] = v
        }
        LiveAudioForensics.observeStereoFloatBlock(ispWave, 1024, 48_000, 16)
        val snapIsp = LiveAudioForensics.snapshot()
        assertTrue("Expected True-Peak > +2.5 dBTP, got ${snapIsp.truePeakDbtp}", snapIsp.truePeakDbtp > 2.5)
        assertTrue("Expected intersample peaks > 0", snapIsp.intersamplePeakCount > 0L)

        // 4. ITU-R BS.1770-4 K-weighting coefficients at 48 kHz match standard Table 1
        val k48 = LiveAudioForensics.computeKWeightCoeffs(48_000)
        assertEquals(1.53512485958697, k48.s1b0, 1e-6)
        assertEquals(-1.69065929318241, k48.s1a1, 1e-6)
        assertEquals(-1.99004745483398, k48.s2a1, 1e-6)

        // 5. EBU R128 Short-Term LUFS for a -14 dBFS 1 kHz stereo sine (at 96 kHz!)
        LiveAudioForensics.reset(sampleRate = 96_000, containerBitDepth = 24)
        val amp = 0.20 // -14 dBFS peak -> RMS -17 dBFS per ch -> stereo sum -14 dB -> ~-14.7 LUFS
        val lufsFrames = 48_000 // 0.5 s = 5 blocks at 96 kHz
        val lufsWave = FloatArray(lufsFrames * 2)
        for (i in 0 until lufsFrames) {
            val s = (sin(2.0 * PI * 1000.0 * i / 96_000.0) * amp).toFloat()
            lufsWave[i * 2] = s
            lufsWave[i * 2 + 1] = s
        }
        LiveAudioForensics.observeStereoFloatBlock(lufsWave, lufsFrames, 96_000, 24)
        val snapLufs = LiveAudioForensics.snapshot()
        assertTrue("Expected Short-Term LUFS near -14 LUFS, got ${snapLufs.shortTermLufs}", snapLufs.shortTermLufs in -16.5..-12.0)
        assertTrue("Expected positive live DR, got ${snapLufs.liveDynamicRangeDb}", snapLufs.liveDynamicRangeDb > 0.5)
    }

    @Test
    fun feedbackClockDriftTrackerRecordsOnlyRealAsyncMeasurements() {
        val tracker = FeedbackClockDriftTracker(capacity = 5)
        // Adaptive DAC (no feedback endpoint) -> empty history
        assertTrue(tracker.record(48_000, null).history.isEmpty())
        assertTrue(tracker.record(48_000, 0.0).history.isEmpty())

        // Async DAC at +3.0 ppm & +5.0 ppm
        tracker.record(48_000, 48_000.144) // +3.0 ppm
        tracker.record(48_000, 48_000.240) // +5.0 ppm
        val snap = tracker.snapshot()
        assertEquals(2, snap.history.size)
        assertEquals(5.0, snap.currentPpm, 0.01)
        assertEquals(1.0, snap.jitterPpm, 0.01)

        // Bounded capacity
        repeat(10) { tracker.record(48_000, 48_000.096) }
        assertEquals(5, tracker.snapshot().history.size)
    }

    @Test
    fun minimumPhaseResamplerHasZeroPreRingingAndShibataDitherLowersMidbandNoise() {
        // 1. Minimum-phase cepstral conversion concentrates energy at causal start
        val lin = DoubleArray(64) { i ->
            val x = i - 31.5
            sin(PI * 0.48 * x) / (PI * x)
        }
        val minP = DacFormatConverter.toMinimumPhase(lin)
        val firstQuarterEnergy = (0 until 16).sumOf { minP[it] * minP[it] }
        val totalEnergy = minP.sumOf { it * it }
        assertTrue(
            "Minimum-phase filter must concentrate >80% energy in first quarter (got ${firstQuarterEnergy / totalEnergy})",
            firstQuarterEnergy / totalEnergy > 0.80,
        )

        // 2. Integer-ratio oversampling never crosses 44.1 <-> 48 kHz families
        val dacRates = listOf(44_100, 48_000, 88_200, 96_000, 176_400, 192_000, 352_800, 384_000)
        assertEquals(176_400, BitPerfectOutput.resolveOversampledRate(44_100, OversamplingMode.X4, dacRates))
        assertEquals(352_800, BitPerfectOutput.resolveOversampledRate(44_100, OversamplingMode.MAX_INTEGER, dacRates))
        assertEquals(192_000, BitPerfectOutput.resolveOversampledRate(48_000, OversamplingMode.X4, dacRates))
        assertEquals(384_000, BitPerfectOutput.resolveOversampledRate(48_000, OversamplingMode.MAX_INTEGER, dacRates))

        // 3. Shibata 5th-order noise-shaped dither reduces 2-4 kHz noise floor by > 10 dB vs TPDF
        val n = 4096
        val shibata = ShibataDither(channels = 1, sampleRateHz = 44_100, mode = DitherMode.SHIBATA_NS, seed = 42)
        val tpdf = ShibataDither(channels = 1, sampleRateHz = 44_100, mode = DitherMode.TPDF, seed = 42)
        val errShibataRe = DoubleArray(n)
        val errShibataIm = DoubleArray(n)
        val errTpdfRe = DoubleArray(n)
        val errTpdfIm = DoubleArray(n)
        val scale = 32768.0
        for (i in 0 until n) {
            val s = sin(2.0 * PI * 430.664 * i / 44_100.0) * 0.001 // quiet -60 dBFS tone
            val qS = shibata.quantize(0, s, scale) / scale
            val qT = tpdf.quantize(0, s, scale) / scale
            errShibataRe[i] = qS - s
            errTpdfRe[i] = qT - s
        }
        DacFormatConverter.fftRadix2(errShibataRe, errShibataIm, inverse = false)
        DacFormatConverter.fftRadix2(errTpdfRe, errTpdfIm, inverse = false)
        // Measure quantization error power in 2000..4000 Hz bins
        val binStart = (2000.0 * n / 44_100.0).toInt()
        val binEnd = (4000.0 * n / 44_100.0).toInt()
        var pShibata = 0.0
        var pTpdf = 0.0
        for (b in binStart..binEnd) {
            pShibata += errShibataRe[b] * errShibataRe[b] + errShibataIm[b] * errShibataIm[b]
            pTpdf += errTpdfRe[b] * errTpdfRe[b] + errTpdfIm[b] * errTpdfIm[b]
        }
        val gainDb = 10.0 * log10(pTpdf / maxOf(pShibata, 1e-20))
        assertTrue("Expected Shibata > 10 dB quieter in 2-4 kHz than TPDF, got $gainDb dB", gainDb > 10.0)

        // Digital silence stays exact 0 after decay tail
        shibata.reset()
        repeat(40) { shibata.quantize(0, 0.0, scale) }
        assertEquals(0L, shibata.quantize(0, 0.0, scale))
    }

    @Test
    fun dsp64BitPathPreserves32BitPrecisionAppliesIspHeadroomAndBs2bPresets() {
        val core = SkiftDspCore(48_000)

        // 1. Neutral 32-bit PCM decode -> 64-bit DSP -> double precision accuracy (< 1e-12)
        val inBuf = ByteBuffer.allocate(16 * 8).order(ByteOrder.LITTLE_ENDIAN)
        val expected = DoubleArray(32)
        for (i in 0 until 32) {
            val s32 = (i * 134_217_727) - 1_000_000_001
            inBuf.putInt(s32)
            expected[i] = s32 / 2147483648.0
        }
        inBuf.flip()
        val work64 = DoubleArray(32)
        LegacyPcm.decodeToStereoDouble(inBuf, C.ENCODING_PCM_32BIT, 2, 16, work64)
        core.updateParams(SkiftDspParams())
        assertTrue(core.canRunPure64BitPath())
        core.processStereo64(work64, 16)
        for (i in 0 until 32) {
            assertEquals(expected[i], work64[i], 1e-12)
        }

        // 2. Auto ISP Headroom attenuates cleanly by -3.0 dB (~0.7079)
        core.clearState()
        core.updateParams(SkiftDspParams(autoIspHeadroom = true))
        val ispBuf = DoubleArray(512 * 2) { 0.8 }
        core.processStereo64(ispBuf, 512)
        assertEquals(0.8 * 0.70794578, ispBuf[511 * 2], 0.005)

        // 3. BS2B presets (cmoy vs jmeier) bleed contralateral channel strictly in 64-bit double
        val cmoyCore = SkiftDspCore(48_000).apply {
            updateParams(SkiftDspParams(crossfeedLevel = 1.0f, crossfeedPreset = "cmoy"))
        }
        val jmeierCore = SkiftDspCore(48_000).apply {
            updateParams(SkiftDspParams(crossfeedLevel = 1.0f, crossfeedPreset = "jmeier"))
        }
        val n = 2048
        val bufCmoy = DoubleArray(n * 2)
        val bufMeier = DoubleArray(n * 2)
        for (i in 0 until n) {
            val l = sin(2.0 * PI * 300.0 * i / 48_000.0) * 0.5
            bufCmoy[i * 2] = l; bufCmoy[i * 2 + 1] = 0.0
            bufMeier[i * 2] = l; bufMeier[i * 2 + 1] = 0.0
        }
        cmoyCore.processStereo64(bufCmoy, n)
        jmeierCore.processStereo64(bufMeier, n)
        var rmsRightCmoy = 0.0
        var rmsRightMeier = 0.0
        for (i in n / 2 until n) {
            rmsRightCmoy += bufCmoy[i * 2 + 1] * bufCmoy[i * 2 + 1]
            rmsRightMeier += bufMeier[i * 2 + 1] * bufMeier[i * 2 + 1]
        }
        rmsRightCmoy = sqrt(rmsRightCmoy / (n / 2))
        rmsRightMeier = sqrt(rmsRightMeier / (n / 2))
        assertTrue("BS2B cmoy must feed right channel from left-only signal", rmsRightCmoy > 0.05)
        assertTrue("BS2B jmeier must feed right channel more gently than cmoy", rmsRightMeier > 0.02 && rmsRightMeier < rmsRightCmoy)
    }

    @Test
    fun pcmToDsd5thOrderModulatorRoundTrips1KhzSineWithHighSnr() {
        val targetRate = PcmToDsdModulator.resolveTargetDsdBitRate(44_100, PcmToDsdMode.DSD64)
        assertEquals(2_822_400, targetRate)
        assertEquals(6_144_000, PcmToDsdModulator.resolveTargetDsdBitRate(48_000, PcmToDsdMode.DSD128))

        val sdm = PcmToDsdModulator(inputRateHz = 44_100, channels = 2, targetDsdBitRate = 2_822_400)
        val pcmFrames = 4096 // ~93 ms of 44.1 kHz stereo PCM
        val pcm = DoubleArray(pcmFrames * 2)
        val freq = 44_100.0 * 92.0 / 4096.0 // exact bin 46.0 in 8192-pt FFT @ 176.4 kHz (~990.5 Hz)
        for (i in 0 until pcmFrames) {
            val s = sin(2.0 * PI * freq * i / 44_100.0) * 0.5 // -6 dBFS
            pcm[i * 2] = s
            pcm[i * 2 + 1] = s
        }
        val dsdBytes = ByteArray(pcmFrames * sdm.dsdBytesPerInputFrame * 2)
        val produced = sdm.processDoubleFrames(pcm, pcmFrames, dsdBytes)
        assertEquals(dsdBytes.size, produced)

        // Decimate DSD64 back to 176.4 kHz PCM via DsdBlockDecoder (+6 dB SACD gain restores original scale!)
        val dsdFmt = DsdFormat(
            container = DsdContainer.DFF,
            bitRate = 2_822_400,
            channels = 2,
            sampleCount = (produced / 2).toLong() * 8L,
            dataOffset = 0L,
            dataBytes = produced.toLong(),
            leastSignificantBitFirst = false,
        )
        val dec0 = DsdBlockDecoder(dsdFmt, cutoffHz = 48_000, gainDb = 0)
        val dec6 = DsdBlockDecoder(dsdFmt, cutoffHz = 48_000, gainDb = 6)
        val pcmOut0 = FloatArray(pcmFrames * 4 * 2)
        val pcmOut6 = FloatArray(pcmFrames * 4 * 2)
        val block = DsdRawBlock(dsdBytes, produced, 0L, dsdFmt.sampleCount)
        val n0 = dec0.decode(block, pcmOut0)
        val n6 = dec6.decode(block, pcmOut6)
        assertTrue("Expected decimated PCM frames > 8192, got $n0", n0 > 8192)
        assertEquals(n0, n6)
        assertTrue(pcmOut0.take(n0 * 2).all { it.isFinite() })

        // Verify +6 dB SACD gain doubles RMS amplitude (~1.995x)
        var rms0 = 0.0; var rms6 = 0.0
        for (i in 2048 until 6144) {
            val a = pcmOut0[i * 2].toDouble()
            val b = pcmOut6[i * 2].toDouble()
            rms0 += a * a
            rms6 += b * b
        }
        val ratio = sqrt(rms6 / rms0)
        assertEquals(1.995, ratio, 0.05)

        // FFT SNR check over 8192 samples of 176.4 kHz decimated output in 20 Hz .. 20 kHz band
        val fftN = 8192
        val re = DoubleArray(fftN)
        val im = DoubleArray(fftN)
        val start = 2048
        for (k in 0 until fftN) {
            // 4-term Blackman-Harris window (-92 dB sidelobes) for accurate >100 dB SNR measurement
            val a = 2.0 * PI * k / (fftN - 1)
            val w = 0.35875 - 0.48829 * kotlin.math.cos(a) +
                0.14128 * kotlin.math.cos(2.0 * a) - 0.01168 * kotlin.math.cos(3.0 * a)
            re[k] = pcmOut6[(start + k) * 2].toDouble() * w
        }
        DacFormatConverter.fftRadix2(re, im, inverse = false)
        val fundBin = (freq * fftN / 176_400.0).toInt()
        val maxAudioBin = (20_000.0 * fftN / 176_400.0).toInt()
        var sigPow = 0.0
        var noisePow = 0.0
        for (b in 4..maxAudioBin) {
            val p = re[b] * re[b] + im[b] * im[b]
            if (abs(b - fundBin) <= 4) sigPow += p else noisePow += p
        }
        val snrDb = 10.0 * log10(sigPow / maxOf(noisePow, 1e-20))
        assertTrue("Expected 5th-order Butterworth SDM passband SNR > 95 dB, got $snrDb dB", snrDb > 95.0)
    }

    @Test
    fun dstDecoderAndSacdIsoParserDecodeFramesAndTrackTable() {
        // 1. Uncompressed DST frame (DSTCoded = 0) round-trip
        val dst = DstDecoder(sampleRateHz = 2_822_400, channels = 2)
        assertEquals(9408, dst.outputFrameBytes) // 37632 bits / 8 * 2 ch
        val rawPayload = ByteArray(1 + dst.outputFrameBytes)
        rawPayload[0] = 0x00 // DSTCoded=0, stuff=0, 6 zero bits
        for (i in 0 until dst.outputFrameBytes) rawPayload[1 + i] = ((i * 37) and 0xFF).toByte()
        val out = ByteArray(dst.outputFrameBytes)
        assertEquals(dst.outputFrameBytes, dst.decodeFrame(rawPayload, 0, rawPayload.size, out))
        assertArrayEquals(rawPayload.copyOfRange(1, rawPayload.size), out)

        // 1B. Arithmetically-coded DST frame (DSTCoded = 1, single segment, 1-tap zero filter, p=128)
        // With coeff[0]=0 -> predict=0 (sign bit 0) -> v = residual; with p=128 and all-0 AC bits,
        // ac_get outputs residual=1 (since c=0 < a_q), producing deterministic all-0xFF DSD bytes!
        val bw = StringBuilder()
        bw.append('1') // DSTCoded = 1
        bw.append('1') // SameSegmentation = 1
        bw.append('1') // SameSegForAllChannels = 1
        bw.append('1') // EndOfChannelSeg = 1 (single segment)
        bw.append('1') // SameMapping = 1
        bw.append('1') // SameMapForAllChannels = 1 (1 element)
        bw.append("00") // HalfProb[0..1] = 0
        // Filter table: len-1 = 0 (7 bits: 0000000), Coded = 0, 1 signed 9-bit coeff = 0 (000000000)
        bw.append("0000000").append('0').append("000000000")
        // Prob table: len-1 = 0 (6 bits: 000000), Coded = 0, 1 unsigned 7-bit prob = 127 (+1 -> 128)
        bw.append("000000").append('0').append("1111111")
        bw.append('0') // AC init bit = 0
        val headerBits = bw.toString()
        val codedPkt = ByteArray((headerBits.length + 7) / 8 + 16)
        for (idx in headerBits.indices) {
            if (headerBits[idx] == '1') {
                codedPkt[idx ushr 3] = (codedPkt[idx ushr 3].toInt() or (1 shl (7 - (idx and 7)))).toByte()
            }
        }
        val codedOut = ByteArray(dst.outputFrameBytes)
        assertEquals(dst.outputFrameBytes, dst.decodeFrame(codedPkt, 0, codedPkt.size, codedOut))
        assertTrue("Arithmetically coded DST frame must decode cleanly to all 0xFF", codedOut.all { it == 0xFF.toByte() })

        // 2. Configurable DSD filter cutoff (24 kHz vs 48 kHz) keeps exact unity DC gain
        val fmt = DsdFormat(DsdContainer.DFF, 2_822_400, 2, 1024L * 8L, 0L, 2048L)
        val c24 = DsdFilter.coefficients(fmt, 24_000)
        val c48 = DsdFilter.coefficients(fmt, 48_000)
        assertEquals(1.0, c24.sum(), 1e-9)
        assertEquals(1.0, c48.sum(), 1e-9)
        assertTrue("24 kHz and 48 kHz kernels must differ", abs(c24[c24.size / 2] - c48[c48.size / 2]) > 0.001)

        // 3. Scarletbook SACD ISO Master TOC + TWOCHTOC + SACDTRL1 + SACDTRL2 + audio sector packets
        val mtoc = ByteArray(SacdIsoParser.SECTOR_2048)
        "SACDMTOC".toByteArray(Charsets.US_ASCII).copyInto(mtoc, 0)
        val mBuf = ByteBuffer.wrap(mtoc).order(ByteOrder.BIG_ENDIAN)
        mBuf.putInt(64, 512) // area_1_toc_1_start = LBA 512
        mBuf.putShort(72, 3) // 3 sectors (TWOCHTOC + SACDTRL1 + SACDTRL2)
        val parsedMaster = SacdIsoParser.parseMasterToc(mtoc)
        assertEquals(512L, parsedMaster.twoChannelTocLba)
        assertEquals(3, parsedMaster.twoChannelTocSectors)

        val areaToc = ByteArray(3 * SacdIsoParser.SECTOR_2048)
        "TWOCHTOC".toByteArray(Charsets.US_ASCII).copyInto(areaToc, 0)
        val aBuf = ByteBuffer.wrap(areaToc).order(ByteOrder.BIG_ENDIAN)
        aBuf.put(48, 2) // DSD 3-in-16 (plain DSD)
        aBuf.put(50, 4) // 2,822,400 Hz
        aBuf.put(52, 2) // stereo
        aBuf.putInt(60, 600) // trackAreaStartLba
        aBuf.putInt(64, 1599) // trackAreaEndLba
        aBuf.put(73, 2) // 2 tracks
        aBuf.put(74, 3); aBuf.put(75, 20); aBuf.put(76, 0) // 3m 20s

        val trl1Off = SacdIsoParser.SECTOR_2048
        "SACDTRL1".toByteArray(Charsets.US_ASCII).copyInto(areaToc, trl1Off)
        aBuf.putInt(trl1Off + 8, 600); aBuf.putInt(trl1Off + 12, 1100)
        aBuf.putInt(trl1Off + 8 + 255 * 4, 500); aBuf.putInt(trl1Off + 8 + 255 * 4 + 4, 500)

        val trl2Off = 2 * SacdIsoParser.SECTOR_2048
        "SACDTRL2".toByteArray(Charsets.US_ASCII).copyInto(areaToc, trl2Off)
        aBuf.put(trl2Off + 8 + 255 * 4, 1); aBuf.put(trl2Off + 8 + 255 * 4 + 1, 40) // 1m 40s
        aBuf.put(trl2Off + 8 + 255 * 4 + 4, 1); aBuf.put(trl2Off + 8 + 255 * 4 + 5, 40)

        val layout = SacdIsoParser.SectorLayout(SacdIsoParser.SECTOR_2048, 0)
        val stereo = SacdIsoParser.parseStereoAreaToc(layout, parsedMaster, areaToc)
        assertEquals(2_822_400, stereo.sampleRateHz)
        assertEquals(2, stereo.channels)
        assertEquals(SacdIsoParser.FrameFormat.DSD_3_IN_16, stereo.frameFormat)
        assertEquals(2, stereo.tracks.size)
        assertEquals(600L, stereo.tracks[0].startLba)
        assertEquals(1100L, stereo.tracks[1].startLba)
        assertEquals(100_000_000L, stereo.tracks[0].durationUs)

        // Audio sector with 1 audio packet (dataType=2, frameStart=true, len=512)
        val audioSec = ByteArray(SacdIsoParser.SECTOR_2048)
        audioSec[0] = ((1 shl 5) or (1 shl 2) or 0).toByte() // 1 frameInfo, 1 packetInfo, plain DSD
        audioSec[1] = (0x80 or (2 shl 3) or ((512 ushr 8) and 0x07)).toByte()
        audioSec[2] = (512 and 0xFF).toByte()
        val slices = SacdIsoParser.parseAudioSectorPackets(audioSec)
        assertEquals(1, slices.size)
        assertTrue(slices[0].frameStart)
        assertEquals(512, slices[0].lengthBytes)
        assertEquals(6, slices[0].offsetInSector) // 1 + 2 + 3
        assertNotNull(slices)
    }

    @Test
    fun liveForensicsFlowWindowAndResetBehavePredictably() {
        LiveAudioForensics.reset(sampleRate = 48_000, containerBitDepth = 16)
        assertFalse(LiveAudioForensics.isFlowingRecently())

        val block = FloatArray(128) { 0.1f }
        LiveAudioForensics.observeStereoFloatBlock(block, 64, 48_000, 16)
        assertTrue(LiveAudioForensics.isFlowingRecently())

        // Reset clears flow window so idle polling stops cleanly between tracks
        LiveAudioForensics.reset(sampleRate = 48_000, containerBitDepth = 24)
        assertFalse(LiveAudioForensics.isFlowingRecently())
        assertEquals(0L, LiveAudioForensics.snapshot().analyzedFrames)
    }

    @Test
    fun liveForensicsHandlesMedia3Float24BitFlacLedsFake24BitAndWireProof() {
        // 1. Genuine 24-bit FLAC decoded to C.ENCODING_PCM_FLOAT (x / 2^23) -> LEDs lit, 24-bit, 0 wire diffs
        val frames = 26_000
        LiveAudioForensics.reset(sampleRate = 44_100, containerBitDepth = 24)
        val flacFloat = ByteBuffer.allocate(frames * 8).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until frames) {
            val s24 = (sin(2.0 * PI * 997.0 * i / 44_100.0) * 6_000_000.0).toInt() or (i and 1)
            val f = s24 / 8_388_608f
            flacFloat.putFloat(f)
            flacFloat.putFloat(f)
        }
        flacFloat.flip()

        // Pack wire output through the real BitPerfectPcm.convert (Float32 -> 24-bit packed LE)
        val wire24 = ByteBuffer.allocate(frames * 6).order(ByteOrder.LITTLE_ENDIAN)
        val srcDup = flacFloat.duplicate().order(ByteOrder.LITTLE_ENDIAN)
        assertTrue(BitPerfectPcm.convert(srcDup, C.ENCODING_PCM_FLOAT, 2, 24, wire24))
        wire24.flip()

        LiveAudioForensics.observeIntegerPcmBlock(
            input = flacFloat,
            inputOffset = 0,
            inputBytes = flacFloat.remaining(),
            inputEncoding = C.ENCODING_PCM_FLOAT,
            channels = 2,
            sampleRate = 44_100,
            wireOutput = wire24,
            wireOffset = 0,
            wireBytes = wire24.remaining(),
            wireBits = 24,
            verifyWireIdentity = true,
        )
        val snapReal = LiveAudioForensics.snapshot()
        assertEquals(24, snapReal.effectiveBitDepth)
        assertFalse(snapReal.isZeroPaddedBitDepth)
        assertTrue("Expected all 24 LEDs active, got 0x${snapReal.bitActivityMask.toString(16)}", (snapReal.bitActivityMask and 0x8000FF) == 0x8000FF)
        assertTrue("Expected wire proof verified on Float32->24-bit FLAC", snapReal.wireIntegrityVerified)
        assertEquals(0L, snapReal.wireBitDiffCount)
        assertEquals(8, snapReal.wireCrc32Hex.length)

        // 2. Zero-padded 16-in-24 FLAC decoded to C.ENCODING_PCM_FLOAT -> low 8 LEDs dark + fake-24-bit flagged
        LiveAudioForensics.reset(sampleRate = 44_100, containerBitDepth = 24)
        val fakeFloat = ByteBuffer.allocate(frames * 8).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until frames) {
            val s16 = (sin(2.0 * PI * 440.0 * i / 44_100.0) * 20_000.0).toInt()
            val f = (s16 shl 8) / 8_388_608f
            fakeFloat.putFloat(f)
            fakeFloat.putFloat(f)
        }
        fakeFloat.flip()
        LiveAudioForensics.observeIntegerPcmBlock(
            input = fakeFloat,
            inputOffset = 0,
            inputBytes = fakeFloat.remaining(),
            inputEncoding = C.ENCODING_PCM_FLOAT,
            channels = 2,
            sampleRate = 44_100,
        )
        val snapFake = LiveAudioForensics.snapshot()
        assertEquals(16, snapFake.effectiveBitDepth)
        assertTrue("Expected fake 16-in-24 detection on Float32 FLAC", snapFake.isZeroPaddedBitDepth)
        assertEquals("Bottom 8 LSB LEDs must be dark for 16-in-24", 0, snapFake.bitActivityMask and 0xFF)
        assertTrue("Top 16 MSB LEDs must be lit", (snapFake.bitActivityMask and 0xFFFF00) != 0)
    }
}
