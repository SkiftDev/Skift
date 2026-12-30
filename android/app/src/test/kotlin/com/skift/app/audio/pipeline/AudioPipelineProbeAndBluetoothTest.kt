package com.skift.app.audio.pipeline

import android.media.AudioTrack
import androidx.media3.common.C
import com.skift.app.audio.bitperfect.BitPerfectDriver
import com.skift.app.audio.bitperfect.DeviceProfiles
import com.skift.app.audio.bitperfect.DirectAudioTrackTransport
import com.skift.app.audio.bitperfect.DsdTransportMode
import com.skift.app.audio.bitperfect.driverIsIndependentlyVerified
import com.skift.app.audio.bitperfect.usb.PersistedDsdCapabilities
import com.skift.app.audio.bitperfect.usb.UsbdacSessionHost
import com.skift.app.audio.bitperfect.usb.UsbdacTelemetry
import dev.usbdac.BitPerfectBlocker
import dev.usbdac.BitPerfectState
import dev.usbdac.Pacing
import dev.usbdac.QuirkPolicy
import dev.usbdac.UacVersion
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AudioPipelineProbeAndBluetoothTest {

    @Test
    fun onlyDirectUsbIsIndependentlyVerifiedAndMixerReleasesOnIdle() {
        assertTrue(driverIsIndependentlyVerified(BitPerfectDriver.USB_DIRECT))
        assertFalse(driverIsIndependentlyVerified(BitPerfectDriver.AAUDIO_EXCLUSIVE))
        assertFalse(driverIsIndependentlyVerified(BitPerfectDriver.ANDROID_MIXER))
        assertFalse(driverIsIndependentlyVerified(BitPerfectDriver.DIRECT_PCM))
        assertTrue(BitPerfectDriver.ANDROID_MIXER.releasesWhenIdle)
        assertTrue(BitPerfectDriver.USB_DIRECT.releasesWhenIdle)
        assertTrue(BitPerfectDriver.AAUDIO_EXCLUSIVE.releasesWhenIdle)
    }

    @Test
    fun outputExactnessMarks32BitIntInexactThroughFloat32DspAndChecksFloatTo16() {
        val pcm16To16 = AudioPipelineProbe.evaluateOutputExactness(
            C.ENCODING_PCM_16BIT,
            C.ENCODING_PCM_16BIT,
        )
        assertTrue(pcm16To16.known)
        assertTrue(pcm16To16.exact)
        assertEquals("16-bit PCM → 16-bit PCM", pcm16To16.detail)

        val pcm24ToFloat = AudioPipelineProbe.evaluateOutputExactness(
            C.ENCODING_PCM_24BIT,
            C.ENCODING_PCM_FLOAT,
        )
        assertTrue(pcm24ToFloat.known)
        assertTrue(pcm24ToFloat.exact)
        assertEquals("24-bit PCM → 32-bit float", pcm24ToFloat.detail)

        val pcm24To16 = AudioPipelineProbe.evaluateOutputExactness(
            C.ENCODING_PCM_24BIT,
            C.ENCODING_PCM_16BIT,
        )
        assertTrue(pcm24To16.known)
        assertFalse(pcm24To16.exact)
        assertEquals("24-bit PCM → 16-bit PCM; precision reduced", pcm24To16.detail)

        // 32-bit integer PCM through Float32 DSP loses 8 bits even into a 32-bit container.
        val pcm32To32ViaFloatDsp = AudioPipelineProbe.evaluateOutputExactness(
            C.ENCODING_PCM_32BIT,
            C.ENCODING_PCM_32BIT,
            dspFloatRoundTrip = true,
        )
        assertTrue(pcm32To32ViaFloatDsp.known)
        assertFalse(pcm32To32ViaFloatDsp.exact)
        assertEquals("32-bit integer PCM → 32-bit PCM; precision reduced", pcm32To32ViaFloatDsp.detail)

        val pcm32ToFloat = AudioPipelineProbe.evaluateOutputExactness(
            C.ENCODING_PCM_32BIT,
            C.ENCODING_PCM_FLOAT,
            dspFloatRoundTrip = true,
        )
        assertTrue(pcm32ToFloat.known)
        assertFalse(pcm32ToFloat.exact)
        assertEquals("32-bit integer PCM → 32-bit float; precision reduced", pcm32ToFloat.detail)

        val floatTo16Inexact = AudioPipelineProbe.evaluateOutputExactness(
            C.ENCODING_PCM_FLOAT,
            C.ENCODING_PCM_16BIT,
            floatTo16Exact = false,
        )
        assertTrue(floatTo16Inexact.known)
        assertFalse(floatTo16Inexact.exact)

        val floatTo16Exact = AudioPipelineProbe.evaluateOutputExactness(
            C.ENCODING_PCM_FLOAT,
            C.ENCODING_PCM_16BIT,
            floatTo16Exact = true,
        )
        assertTrue(floatTo16Exact.known)
        assertTrue(floatTo16Exact.exact)
    }

    @Test
    fun trackTransitionClearsStaleAudioTrackAndEnforcesMediaIdMatch() {
        AudioPipelineProbe.clearDecoder()
        AudioPipelineProbe.recordMediaTrackTransition("flac_hi_res@1")
        AudioPipelineProbe.recordAudioInputFormat(192_000, 2, C.ENCODING_PCM_24BIT, mediaId = "flac_hi_res@1")
        AudioPipelineProbe.recordAudioTrackInitialized(
            encoding = C.ENCODING_PCM_16BIT,
            sampleRateHz = 192_000,
            channelConfig = android.media.AudioFormat.CHANNEL_OUT_STEREO,
            bufferSize = 8192,
            offload = false,
            mediaId = "flac_hi_res@1",
        )
        assertTrue(AudioPipelineProbe.audioTrackMatchesCurrentSource())
        assertEquals(16, AudioPipelineProbe.actualOutputBitDepth())

        // Switch to another FLAC track (same codec, different rate/depth): must immediately invalidate stale snapshot.
        AudioPipelineProbe.recordMediaTrackTransition("flac_cd@2")
        assertFalse(AudioPipelineProbe.audioTrackMatchesCurrentSource())
        assertEquals(0, AudioPipelineProbe.actualOutputBitDepth())
        assertEquals(0, AudioPipelineProbe.actualAudioTrackSampleRateHz)

        // Late AudioTrack callback carrying old mediaId must NOT match current track.
        AudioPipelineProbe.recordAudioTrackInitialized(
            encoding = C.ENCODING_PCM_16BIT,
            sampleRateHz = 192_000,
            channelConfig = android.media.AudioFormat.CHANNEL_OUT_STEREO,
            bufferSize = 8192,
            offload = false,
            mediaId = "flac_hi_res@1",
        )
        assertFalse(AudioPipelineProbe.audioTrackMatchesCurrentSource())
        assertEquals(0, AudioPipelineProbe.actualOutputBitDepth())

        // Once the new track's AudioTrack initializes, matching resumes cleanly.
        AudioPipelineProbe.recordAudioTrackInitialized(
            encoding = C.ENCODING_PCM_16BIT,
            sampleRateHz = 44_100,
            channelConfig = android.media.AudioFormat.CHANNEL_OUT_STEREO,
            bufferSize = 4096,
            offload = false,
            mediaId = "flac_cd@2",
        )
        assertTrue(AudioPipelineProbe.audioTrackMatchesCurrentSource())
        assertEquals(44_100, AudioPipelineProbe.actualAudioTrackSampleRateHz)
        AudioPipelineProbe.clearDecoder()
    }

    @Test
    fun bluetoothTrackerDecodesExtendedVendorIdsAndLdacModes() {
        val lhdcV5Id = 0xFFL or (0x053AL shl 8) or (0x4C35L shl 24)
        assertEquals("LHDC V5", BluetoothAudioTracker.mapExtendedCodecId(lhdcV5Id))

        val sscId = 0xFFL or (0x0075L shl 8)
        assertEquals("SSC", BluetoothAudioTracker.mapExtendedCodecId(sscId))
        assertEquals("SSC UHQ", BluetoothAudioTracker.formatDisplayCodecName("SSC", 96000))
        assertEquals("SSC", BluetoothAudioTracker.formatDisplayCodecName("SSC", 48000))

        assertEquals(
            "High Quality (990 kbps nominal)",
            BluetoothAudioTracker.parseLdacQualityMode(1000L),
        )
        assertEquals(
            "Adaptive Bitrate (ABR)",
            BluetoothAudioTracker.parseLdacQualityMode(1003L),
        )

        assertTrue(BluetoothAudioTracker.isBitExactBluetoothCodec("aptX Lossless"))
        assertFalse(BluetoothAudioTracker.isBitExactBluetoothCodec("LDAC"))
        assertFalse(BluetoothAudioTracker.isBitExactBluetoothCodec("aptX HD"))
    }

    @Test
    fun usbdacTelemetryNeverHardcodesUrbsOrFalselyInfersClockVerified() {
        val unverified = UsbdacTelemetry.buildTelemetry(
            bitPerfectState = BitPerfectState.NotVerified(
                reason = "feedback unlocked",
                blocker = BitPerfectBlocker.FEEDBACK_UNLOCKED,
            ),
            uacVersion = UacVersion.V2,
            clock = null,
            pacing = Pacing.Unsynchronized,
            stats = null,
            playedFrames = 4_800L,
            streamElapsedMs = 500L,
        )
        // Must report 0 when stats is absent (never hardcoded 15), and never falsely claim clockVerified.
        assertEquals(0, unverified.activeUrbsInFlight)
        assertFalse(unverified.clockVerified)
        assertFalse(unverified.payloadVerified)
        assertEquals(
            UsbdacTelemetry.BLOCKER_FEEDBACK_UNLOCKED,
            unverified.verificationBlocker(dacLimited = false, softwareGainAttenuated = false),
        )

        val verifiedDsd = UsbdacTelemetry.buildTelemetry(
            bitPerfectState = BitPerfectState.Verified,
            uacVersion = UacVersion.V3,
            clock = null,
            pacing = Pacing.Synchronous,
            stats = null,
            playedFrames = 705_600L,
            streamElapsedMs = 2_000L,
            dsdMode = DsdTransportMode.NATIVE_DSD,
            dsdBitRate = 5_644_800,
        )
        assertEquals(3, verifiedDsd.uacVersion)
        assertTrue(verifiedDsd.clockVerified)
        assertTrue(verifiedDsd.payloadVerified)
        assertEquals(DsdTransportMode.NATIVE_DSD, verifiedDsd.dsdMode)
        assertEquals(5_644_800, verifiedDsd.dsdBitRate)
        assertEquals("DSD128", UsbdacTelemetry.dsdRateShortLabel(5_644_800))
        assertNull(verifiedDsd.verificationBlocker(dacLimited = false, softwareGainAttenuated = false))

        val cfg = UsbdacSessionHost.buildConfig(requireHardwareVolume = false)
        assertEquals(1_000, cfg.bufferTargetMs)
        assertEquals(1_500, cfg.bufferCapacityMs)
        assertEquals(30, cfg.busQueueMs)
        assertEquals(QuirkPolicy.VERIFIED_ONLY, cfg.quirkPolicy)
    }

    @Test
    fun deviceProfilesAndDirectAudioTrackGuardsWork() {
        val lg = DeviceProfiles.forWiredJack(manufacturer = "LGE", model = "LM-V500N")
        assertTrue(lg.preferDirectPcm)
        assertFalse(lg.allowFloatDirectPcm)
        assertEquals(listOf(24, 32, 16), lg.depthOrder)
        assertEquals(2_000L, lg.progressTimeoutMs)
        assertEquals(
            listOf(24, 32, 16),
            DirectAudioTrackTransport.orderedDepthsForProfile(16, convert = false, profile = lg),
        )

        val hiby = DeviceProfiles.forWiredJack(manufacturer = "HiBy", model = "R6 III")
        assertTrue(hiby.preferDirectPcm)
        assertTrue(hiby.allowFloatDirectPcm)
        assertEquals(2_500L, hiby.progressTimeoutMs)

        val sony = DeviceProfiles.forWiredJack(manufacturer = "Sony", model = "NW-WM1AM2")
        assertTrue(sony.preferDirectPcm)

        val generic = DeviceProfiles.forWiredJack(manufacturer = "Google", model = "Pixel 9")
        assertFalse(generic.preferDirectPcm)

        val buf = DirectAudioTrackTransport.directBufferBytes(
            rate = 96_000,
            frameBytes = 6,
            minimumBytes = 8_192,
        )
        assertTrue("Expected buffer < 57600 bytes, got $buf", buf < 57_600)
        assertEquals(0, buf % 6)

        assertFalse(DirectAudioTrackTransport.isMixerDowngraded(AudioTrack.PERFORMANCE_MODE_NONE))
        assertTrue(DirectAudioTrackTransport.isMixerDowngraded(AudioTrack.PERFORMANCE_MODE_POWER_SAVING))
        assertTrue(DirectAudioTrackTransport.isMixerDowngraded(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY))

        // API 30 DAP allows Float32 24-bit Direct PCM; LG Quad DAC forbids Float32 Direct PCM.
        assertEquals(
            listOf(android.media.AudioFormat.ENCODING_PCM_FLOAT),
            DirectAudioTrackTransport.candidateEncodingsForBits(24, sdkInt = 30, allowFloat = true),
        )
        assertTrue(
            DirectAudioTrackTransport.candidateEncodingsForBits(24, sdkInt = 30, allowFloat = false).isEmpty(),
        )
    }

    @Test
    fun gaplessAudioTrackReuseAndFloatTo16ProbingAndPersistedDsdCapsWorkAccurately() {
        AudioPipelineProbe.clearDecoder()
        AudioPipelineProbe.recordMediaTrackTransition("t1@1")
        AudioPipelineProbe.recordAudioInputFormat(44_100, 2, C.ENCODING_PCM_16BIT, mediaId = "t1@1")
        AudioPipelineProbe.recordAudioTrackInitialized(
            encoding = C.ENCODING_PCM_16BIT,
            sampleRateHz = 44_100,
            channelConfig = android.media.AudioFormat.CHANNEL_OUT_STEREO,
            bufferSize = 4096,
            offload = false,
            mediaId = "t1@1",
        )
        // Gapless same-format transition: Media3 reuses open AudioTrack without re-firing onAudioTrackInitialized.
        AudioPipelineProbe.recordMediaTrackTransition("t2@2")
        assertFalse(AudioPipelineProbe.audioTrackMatchesCurrentSource())
        AudioPipelineProbe.recordAudioInputFormat(44_100, 2, C.ENCODING_PCM_16BIT, mediaId = "t2@2")
        assertTrue(AudioPipelineProbe.audioTrackMatchesCurrentSource())
        assertEquals(44_100, AudioPipelineProbe.actualAudioTrackSampleRateHz)

        // Different-format transition (FLAC 16/44.1 -> FLAC 24/96): must NOT reuse previous AudioTrack snapshot.
        AudioPipelineProbe.recordMediaTrackTransition("t3@3")
        AudioPipelineProbe.recordAudioInputFormat(96_000, 2, C.ENCODING_PCM_24BIT, mediaId = "t3@3")
        assertFalse(AudioPipelineProbe.audioTrackMatchesCurrentSource())

        // Live floatTo16Exact probing
        AudioPipelineProbe.clearDecoder()
        AudioPipelineProbe.observeFloatTo16Block(floatArrayOf(0f, 16384f / 32768f, -1000f / 32768f), 3)
        assertTrue(AudioPipelineProbe.floatTo16Exact)
        AudioPipelineProbe.observeFloatTo16Block(floatArrayOf(0.1234567f), 1)
        assertFalse(AudioPipelineProbe.floatTo16Exact)
        AudioPipelineProbe.clearDecoder()

        // Persisted cold-start DSD capability codec & resolution
        val persisted = PersistedDsdCapabilities(
            channels = setOf(2),
            nativeDsdBitRates = setOf(2_822_400, 5_644_800),
            dopMaxDsdBitRate = 5_644_800,
        )
        val decoded = PersistedDsdCapabilities.decode(persisted.encode())
        assertEquals(persisted, decoded)
        assertEquals(
            DsdTransportMode.NATIVE_DSD,
            UsbdacSessionHost.resolveDsdMode(decoded, 5_644_800, 2),
        )
        assertEquals(
            DsdTransportMode.NONE,
            UsbdacSessionHost.resolveDsdMode(decoded, 11_289_600, 2),
        )
    }

    @Test
    fun audioTrackMatchesCurrentSourceRejectsNullMediaIds() {
        AudioPipelineProbe.clearDecoder()
        // Without a tagged mediaId, an AudioTrack snapshot must NOT be treated as matching.
        AudioPipelineProbe.recordAudioTrackInitialized(
            encoding = C.ENCODING_PCM_16BIT,
            sampleRateHz = 48_000,
            channelConfig = android.media.AudioFormat.CHANNEL_OUT_STEREO,
            bufferSize = 4096,
            offload = false,
            mediaId = null,
        )
        assertFalse(AudioPipelineProbe.audioTrackMatchesCurrentSource())
        assertEquals(0, AudioPipelineProbe.actualOutputBitDepth())
        AudioPipelineProbe.clearDecoder()
    }
}
