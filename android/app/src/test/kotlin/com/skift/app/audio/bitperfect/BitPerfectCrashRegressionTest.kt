package com.skift.app.audio.bitperfect

import android.media.AudioDeviceInfo
import androidx.media3.common.AudioAttributes
import androidx.media3.common.AuxEffectInfo
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.util.Clock
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.audio.AudioOffloadSupport
import androidx.media3.exoplayer.audio.AudioSink
import com.skift.app.audio.bitperfect.usb.UsbDirectTransport
import com.skift.app.audio.bitperfect.usb.UsbVolume
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder

class BitPerfectCrashRegressionTest {

    private fun pcmFormat(
        sampleRate: Int = 48_000,
        channels: Int = 2,
        pcmEncoding: Int = C.ENCODING_PCM_FLOAT,
    ): Format = Format.Builder()
        .setSampleMimeType(MimeTypes.AUDIO_RAW)
        .setSampleRate(sampleRate)
        .setChannelCount(channels)
        .setPcmEncoding(pcmEncoding)
        .build()

    private class FakeNormalAudioSink(
        var failConfigureWith: AudioSink.ConfigurationException? = null,
        var pendingData: Boolean = false,
    ) : AudioSink {
        var configureCount = 0
        var handledCount = 0
        var resetCount = 0
        var playCount = 0

        override fun setListener(listener: AudioSink.Listener) = Unit
        override fun supportsFormat(format: Format): Boolean = true
        override fun getFormatSupport(format: Format): Int = AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY

        override fun configure(inputFormat: Format, specifiedBufferSize: Int, outputChannels: IntArray?) {
            configureCount++
            failConfigureWith?.let { throw it }
        }

        override fun handleBuffer(
            buffer: ByteBuffer,
            presentationTimeUs: Long,
            encodedAccessUnitCount: Int,
        ): Boolean {
            handledCount++
            buffer.position(buffer.limit())
            return true
        }

        override fun playToEndOfStream() = Unit
        override fun isEnded(): Boolean = !pendingData
        override fun hasPendingData(): Boolean = pendingData
        override fun getCurrentPositionUs(sourceEnded: Boolean): Long = 0L
        override fun play() { playCount++ }
        override fun pause() = Unit
        override fun flush() = Unit
        override fun reset() { resetCount++ }
        override fun release() = Unit
        override fun handleDiscontinuity() = Unit
        override fun setPlaybackParameters(playbackParameters: PlaybackParameters) = Unit
        override fun getPlaybackParameters(): PlaybackParameters = PlaybackParameters.DEFAULT
        override fun setSkipSilenceEnabled(skipSilenceEnabled: Boolean) = Unit
        override fun getSkipSilenceEnabled(): Boolean = false
        override fun setAudioAttributes(audioAttributes: AudioAttributes) = Unit
        override fun getAudioAttributes(): AudioAttributes = AudioAttributes.DEFAULT
        override fun setAudioSessionId(audioSessionId: Int) = Unit
        override fun setAuxEffectInfo(auxEffectInfo: AuxEffectInfo) = Unit
        override fun setPreferredDevice(audioDeviceInfo: AudioDeviceInfo?) = Unit
        override fun setOutputStreamOffsetUs(outputStreamOffsetUs: Long) = Unit
        override fun setVolume(volume: Float) = Unit
        override fun setOffloadMode(offloadMode: Int) = Unit
        override fun setOffloadDelayPadding(delayInFrames: Int, paddingInFrames: Int) = Unit
        override fun enableTunnelingV21() = Unit
        override fun disableTunneling() = Unit
        override fun getAudioTrackBufferSizeUs(): Long = 0L
        override fun setPlayerId(playerId: PlayerId?) = Unit
        override fun setClock(clock: Clock) = Unit
        override fun getFormatOffloadSupport(format: Format): AudioOffloadSupport =
            AudioOffloadSupport.DEFAULT_UNSUPPORTED
    }

    private class FakeTransport(
        var throwOnStop: BitPerfectTransportException? = null,
    ) : BitPerfectTransport {
        override val driver = BitPerfectDriver.USB_DIRECT
        override val deviceName = "Test USB DAC"
        override val sampleRate = 48_000
        override val channelCount = 2
        override val outputBits = 24
        override val validBits = 24
        override val bufferSizeFrames = 4096L

        override fun write(buffer: ByteBuffer): Int {
            val took = buffer.remaining()
            buffer.position(buffer.limit())
            return took
        }

        override fun play() = Unit
        override fun pause() = Unit
        override fun flush() = Unit
        override fun stop() {
            throwOnStop?.let { throw it }
        }
        override fun playedFrames(): Long = 0L
        override fun release() = Unit
    }

    @Test
    fun fallbackConfigurationExceptionInsideHandleBufferBecomesInitializationException() {
        val format = pcmFormat()
        val normal = FakeNormalAudioSink(
            failConfigureWith = AudioSink.ConfigurationException("Float rejected", format),
        )
        val outputs = object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = true
            override fun isOwnedByOther(requester: Any) = false
            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any): BitPerfectTransport {
                throw BitPerfectTransportException("volume_unavailable")
            }
            override fun release(requester: Any) = Unit
            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) = Unit
            override fun publish(status: BitPerfectOutput.Status, requester: Any) = Unit
            override fun publishIdle(requester: Any) = Unit
            override fun normalOutputPending(): Boolean = false
        }
        val routing = BitPerfectRoutingSink(normal, BitPerfectAudioSink(outputs, clock = { 0L }))
        routing.configure(format, 0, null)
        routing.play()

        val pcm = ByteBuffer.allocateDirect(64).order(ByteOrder.LITTLE_ENDIAN)
        try {
            routing.handleBuffer(pcm, 0L, 1)
            fail("Expected InitializationException when fallback configure also fails")
        } catch (expected: AudioSink.InitializationException) {
            assertTrue(
                expected.cause is AudioSink.ConfigurationException ||
                    expected.suppressed.any { it is AudioSink.ConfigurationException },
            )
            assertFalse(routing.isBitPerfect)
        }
    }

    @Test
    fun fallbackConfigurationExceptionInsidePlayToEndOfStreamBecomesWriteException() {
        val format = pcmFormat()
        val normal = FakeNormalAudioSink()
        val transport = FakeTransport()
        val outputs = object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = true
            override fun isOwnedByOther(requester: Any) = false
            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any): BitPerfectTransport = transport
            override fun release(requester: Any) = Unit
            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) = Unit
            override fun publish(status: BitPerfectOutput.Status, requester: Any) = Unit
            override fun publishIdle(requester: Any) = Unit
            override fun normalOutputPending(): Boolean = false
        }
        val routing = BitPerfectRoutingSink(normal, BitPerfectAudioSink(outputs, clock = { 0L }))
        routing.configure(format, 0, null)
        routing.play()
        val pcm = ByteBuffer.allocateDirect(64).order(ByteOrder.LITTLE_ENDIAN)
        assertTrue(routing.handleBuffer(pcm, 0L, 1))

        transport.throwOnStop = BitPerfectTransportException("USB disconnected")
        normal.failConfigureWith = AudioSink.ConfigurationException("Float rejected", format)
        try {
            routing.playToEndOfStream()
            fail("Expected WriteException when fallback configure throws ConfigurationException")
        } catch (expected: AudioSink.WriteException) {
            assertTrue(
                expected.cause is AudioSink.ConfigurationException ||
                    expected.suppressed.any { it is AudioSink.ConfigurationException },
            )
            assertFalse(routing.isBitPerfect)
        }
    }

    @Test
    fun canAcceptFailureDoesNotCrashSupportsFormatOrConfigure() {
        val format = pcmFormat()
        val normal = FakeNormalAudioSink()
        val throwingOutputs = object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any): Boolean {
                throw IllegalStateException("Transient USB state")
            }
            override fun isOwnedByOther(requester: Any) = false
            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any): BitPerfectTransport {
                error("Unreachable")
            }
            override fun release(requester: Any) = Unit
            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) = Unit
            override fun publish(status: BitPerfectOutput.Status, requester: Any) = Unit
            override fun publishIdle(requester: Any) = Unit
            override fun normalOutputPending(): Boolean = false
        }
        val routing = BitPerfectRoutingSink(normal, BitPerfectAudioSink(throwingOutputs, clock = { 0L }))
        assertTrue(routing.supportsFormat(format))
        routing.configure(format, 0, null)
        assertFalse(routing.isBitPerfect)
        assertEquals(0L, routing.audioTrackBufferSizeUs)
        assertEquals(1, normal.configureCount)
    }

    @Test
    fun dacVolumeCallbackDoesNotDeadlockAcrossLockOrders() {
        val prevCallback = DacVolume.onLevelChanged
        try {
            val reentrantCalls = mutableListOf<Long>()
            DacVolume.onLevelChanged = {
                reentrantCalls += BitPerfectOutput.activeFramesDelivered()
            }
            DacVolume.onSnapshot(
                UsbVolume.Snapshot(
                    available = true,
                    minDb = -60.0,
                    maxDb = 0.0,
                    currentDb = -30.0,
                    restoreLimitDb = 0.0,
                ),
            )
            assertTrue(reentrantCalls.isNotEmpty())
        } finally {
            DacVolume.onLevelChanged = prevCallback
            DacVolume.onSnapshot(null)
        }
    }

    @Test
    fun usbPlansHandleMalformedDescriptorsSafely() {
        assertTrue(UsbDirectTransport.plans(byteArrayOf(0x01), 48_000, 2, 16, convert = true).isEmpty())
        assertTrue(UsbDirectTransport.plans(ByteArray(0), 48_000, 2, 16, convert = false).isEmpty())
    }

    @Test
    fun fixedUsbVolumeToggleInvalidatesFailedOpenCacheScope() {
        val cache = FailedOpenCache(ttlMs = 30_000L, clock = { 1_000L })
        val scopeOff = BitPerfectOutput.failureScope(
            mode = BitPerfectMode.USB_DIRECT,
            deviceId = 42,
            convertForLimitedDac = false,
            usbAllowFixedVolume = false,
        )
        val scopeOn = BitPerfectOutput.failureScope(
            mode = BitPerfectMode.USB_DIRECT,
            deviceId = 42,
            convertForLimitedDac = false,
            usbAllowFixedVolume = true,
        )
        cache.mark(scopeOff, "48000/2/24")
        assertTrue(cache.contains(scopeOff, "48000/2/24"))
        assertFalse(cache.contains(scopeOn, "48000/2/24"))
    }

    @Test
    fun dacVolumeDbRoundTripMatchesSoftwareCurve() {
        assertEquals(Double.NEGATIVE_INFINITY, DacVolume.softwareDbForFraction(0f), 0.0)
        assertEquals(-25.0, DacVolume.softwareDbForFraction(0.5f), 0.01)
        assertEquals(0.0, DacVolume.softwareDbForFraction(1.0f), 0.01)

        assertEquals(0f, DacVolume.softwareFractionForDb(Double.NEGATIVE_INFINITY), 0.001f)
        assertEquals(0.5f, DacVolume.softwareFractionForDb(-25.0), 0.001f)
        assertEquals(1.0f, DacVolume.softwareFractionForDb(0.0), 0.001f)
        assertEquals(0.05f, DacVolume.softwareFractionForDb(-58.0), 0.001f)
    }

    @Test
    fun modeChangeWithoutReadyOrActiveBitPerfectSkipsPlayerReconfigure() {
        // Bluetooth / speaker: toggling Sound Lab Engine flips OFF <-> USB_DIRECT
        // while bit-perfect is neither engaged nor ready -> must NOT tear down ExoPlayer.
        assertFalse(
            shouldReconfigurePlayersForModeChange(
                previousMode = BitPerfectMode.OFF,
                newMode = BitPerfectMode.USB_DIRECT,
                wasEngagedOrReady = false,
                isEngagedOrReadyAfterChange = false,
            ),
        )
        assertFalse(
            shouldReconfigurePlayersForModeChange(
                previousMode = BitPerfectMode.USB_DIRECT,
                newMode = BitPerfectMode.OFF,
                wasEngagedOrReady = false,
                isEngagedOrReadyAfterChange = false,
            ),
        )
        // USB DAC / wired headphones: engaging or disengaging an actually ready/active path MUST reconfigure.
        assertTrue(
            shouldReconfigurePlayersForModeChange(
                previousMode = BitPerfectMode.OFF,
                newMode = BitPerfectMode.DAP_EXCLUSIVE,
                wasEngagedOrReady = false,
                isEngagedOrReadyAfterChange = true,
            ),
        )
        assertTrue(
            shouldReconfigurePlayersForModeChange(
                previousMode = BitPerfectMode.DAP_EXCLUSIVE,
                newMode = BitPerfectMode.OFF,
                wasEngagedOrReady = true,
                isEngagedOrReadyAfterChange = false,
            ),
        )
        // Unchanged mode never reconfigures.
        assertFalse(
            shouldReconfigurePlayersForModeChange(
                previousMode = BitPerfectMode.USB_DIRECT,
                newMode = BitPerfectMode.USB_DIRECT,
                wasEngagedOrReady = true,
                isEngagedOrReadyAfterChange = true,
            ),
        )
    }

    @Test
    fun routingSinkResetClearsPlayingStateBeforeNextConfigure() {
        val format = pcmFormat()
        val normal = FakeNormalAudioSink()
        var allowBitPerfect = true
        val transport = FakeTransport()
        val outputs = object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = allowBitPerfect
            override fun isOwnedByOther(requester: Any) = false
            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any): BitPerfectTransport = transport
            override fun release(requester: Any) = Unit
            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) = Unit
            override fun publish(status: BitPerfectOutput.Status, requester: Any) = Unit
            override fun publishIdle(requester: Any) = Unit
            override fun normalOutputPending(): Boolean = false
        }
        val routing = BitPerfectRoutingSink(normal, BitPerfectAudioSink(outputs, clock = { 0L }))
        routing.configure(format, 0, null)
        routing.play()
        assertTrue(routing.isBitPerfect)

        routing.reset()
        allowBitPerfect = false
        routing.configure(format, 0, null)
        assertFalse(routing.isBitPerfect)
        assertEquals(0, normal.playCount)
    }
}
