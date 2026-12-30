package com.skift.app.audio.bitperfect

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.PositionHolder
import com.skift.app.audio.bitperfect.usb.DirectUsbTransport
import com.skift.app.audio.bitperfect.usb.UsbDirectTransport
import com.skift.app.audio.bitperfect.usb.UsbVolume
import com.skift.app.audio.dsd.DsdBlockDecoder
import com.skift.app.audio.dsd.DsdContainer
import com.skift.app.audio.dsd.DsdExtractorsFactory
import com.skift.app.audio.dsd.DsdFormat
import com.skift.app.audio.dsd.DsdRawSource
import com.skift.app.audio.dsd.SacdIsoExtractor
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

class BitPerfectGaplessAndDsdTest {

    private class RecordingTransport(
        override val driver: BitPerfectDriver = BitPerfectDriver.USB_DIRECT,
        override val sampleRate: Int = 48_000,
        override val channelCount: Int = 2,
        override val outputBits: Int = 16,
        override val dsdMode: DsdTransportMode = DsdTransportMode.NONE,
        override val dsdBitRate: Int? = null,
        override var routeVerified: Boolean = true,
    ) : BitPerfectTransport {
        override val deviceName = "Mock DAC"
        override val bufferSizeFrames = 4096L
        val written = ByteArrayOutputStream()
        var played = 0L
        var stopped = false

        override fun write(buffer: ByteBuffer): Int {
            val n = buffer.remaining()
            val arr = ByteArray(n)
            buffer.get(arr)
            written.write(arr)
            return n
        }

        override fun play() = Unit
        override fun pause() = Unit
        override fun flush() = Unit
        override fun stop() { stopped = true }
        override fun playedFrames(): Long = played
        override fun release() = Unit
    }

    @Test
    fun gaplessTrimmerStripsLeadingPrimingAndDiscardsTrailingPadding() {
        val frameBytes = 4 // stereo PCM16
        val trimmer = GaplessPcmTrimmer(
            frameBytes = frameBytes,
            encoderDelay = 2,
            encoderPadding = 3,
        )

        // 10 frames labeled 0..9 (each frame has left=i, right=i)
        val input = ByteBuffer.allocate(10 * frameBytes).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until 10) {
            input.putShort(i.toShort())
            input.putShort(i.toShort())
        }
        input.flip()

        // Split across two chunks to test sliding holdback buffer
        val chunk1 = input.duplicate().apply { limit(4 * frameBytes) }
        val out1 = trimmer.process(chunk1)
        // Frames 0,1 skipped (priming); frames 2,3 fit inside 3-frame holdback -> emit 0 frames
        assertEquals(0, out1.remaining())
        assertEquals(0, trimmer.remainingPrimingFrames)
        assertEquals(2, trimmer.heldPaddingFrames)

        val chunk2 = input.duplicate().apply { position(4 * frameBytes) }
        val out2 = trimmer.process(chunk2)
        // Total non-priming frames = 8 (2..9). Hold last 3 (7,8,9), emit 5 frames (2,3,4,5,6).
        assertEquals(5 * frameBytes, out2.remaining())
        val emitted = IntArray(5) {
            val l = out2.short.toInt()
            val r = out2.short.toInt()
            assertEquals(l, r)
            l
        }
        assertArrayEquals(intArrayOf(2, 3, 4, 5, 6), emitted)
        assertEquals(3, trimmer.heldPaddingFrames)

        trimmer.discardTrailingPadding()
        assertEquals(0, trimmer.heldPaddingFrames)
    }

    @Test
    fun bitPerfectSinkAcceptsGaplessPrimedPcmAndHoldsOpeningUsbUntilFirstFrameAdvances() {
        val format = Format.Builder()
            .setSampleMimeType(MimeTypes.AUDIO_RAW)
            .setSampleRate(48_000)
            .setChannelCount(2)
            .setPcmEncoding(C.ENCODING_PCM_16BIT)
            .setEncoderDelay(2)
            .setEncoderPadding(2)
            .build()

        val transport = RecordingTransport()
        val published = ArrayList<BitPerfectOutput.Status>()
        val outputs = object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = true
            override fun isOwnedByOther(requester: Any) = false
            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = transport
            override fun release(requester: Any) = Unit
            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) = Unit
            override fun publish(status: BitPerfectOutput.Status, requester: Any) {
                published += status
            }
            override fun publishIdle(requester: Any) = Unit
            override fun normalOutputPending(): Boolean = false
        }

        val sink = BitPerfectAudioSink(outputs, clock = { 0L })
        assertTrue("Gapless track with priming/padding must be accepted", sink.canAccept(format))
        sink.configure(format, 0, null)
        sink.play()

        // Feed 8 frames (indices 0..7): priming=2 skips 0,1; padding=2 holds 6,7 -> writes 4 frames (2,3,4,5)
        val pcm = ByteBuffer.allocateDirect(8 * 4).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until 8) {
            pcm.putShort(i.toShort())
            pcm.putShort(i.toShort())
        }
        pcm.flip()

        assertTrue(sink.handleBuffer(pcm, 0L, 1))
        // Before transport reports playedFrames() > 0, Direct USB must stay in openingUsb (not active/verified).
        assertTrue(published.isNotEmpty())
        assertTrue(published.last().openingUsb)
        assertFalse(published.last().active)
        assertFalse(published.last().verified)

        // Once DAC advances frames, sink transitions from openingUsb -> active & verified.
        transport.played = 2L
        sink.getCurrentPositionUs(false)
        assertFalse(published.last().openingUsb)
        assertTrue(published.last().active)
        assertTrue(published.last().verified)

        // End of stream discards trailing padding (frames 6,7).
        sink.playToEndOfStream()
        assertTrue(transport.stopped)
        val outBuf = ByteBuffer.wrap(transport.written.toByteArray()).order(ByteOrder.LITTLE_ENDIAN)
        assertEquals(4 * 4, outBuf.remaining())
        for (expected in 2..5) {
            assertEquals(expected.toShort(), outBuf.short)
            assertEquals(expected.toShort(), outBuf.short)
        }
    }

    @Test
    fun bitPerfectSinkStreamsRawNativeDsdUntouchedAndDecimatorProducesFinitePcm() {
        val dsdFormat = Format.Builder()
            .setSampleMimeType(DsdFormat.RAW_DSD_MIME)
            .setCodecs("dsd128")
            .setSampleRate(5_644_800 / 8)
            .setChannelCount(2)
            .build()
        assertEquals(
            5_644_800,
            DsdFormat.rawDsdBitRate(dsdFormat.sampleMimeType, dsdFormat.codecs, dsdFormat.sampleRate),
        )

        val dsdTransport = RecordingTransport(
            sampleRate = 5_644_800 / 8,
            channelCount = 2,
            outputBits = 8,
            dsdMode = DsdTransportMode.NATIVE_DSD,
            dsdBitRate = 5_644_800,
        )
        val published = ArrayList<BitPerfectOutput.Status>()
        val outputs = object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = false
            override fun canOpenDsd(dsdBitRate: Int, channels: Int, requester: Any) =
                dsdBitRate == 5_644_800 && channels == 2
            override fun isOwnedByOther(requester: Any) = false
            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any): BitPerfectTransport =
                throw AssertionError("PCM open should not be called for raw DSD")
            override fun openDsd(dsdBitRate: Int, channels: Int, requester: Any) = dsdTransport
            override fun release(requester: Any) = Unit
            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) = Unit
            override fun publish(status: BitPerfectOutput.Status, requester: Any) {
                published += status
            }
            override fun publishIdle(requester: Any) = Unit
            override fun normalOutputPending(): Boolean = false
        }

        val sink = BitPerfectAudioSink(outputs, clock = { 0L })
        assertTrue(sink.canAccept(dsdFormat))
        sink.configure(dsdFormat, 0, null)
        sink.play()

        val rawPayload = byteArrayOf(0x69, 0x96.toByte(), 0x55, 0xAA.toByte(), 0x69, 0x69)
        assertTrue(sink.handleBuffer(ByteBuffer.wrap(rawPayload), 0L, 1))
        assertArrayEquals(rawPayload, dsdTransport.written.toByteArray())
        assertEquals(DsdTransportMode.NATIVE_DSD, published.last().dsdMode)
        assertEquals(5_644_800, published.last().dsdBitRate)

        // Verify pure-Kotlin DSD64 -> 176.4 kHz Float32 FIR decimator & DsdRawSource bit-reversal
        val dsf = DsdFormat(
            container = DsdContainer.DSF,
            bitRate = 2_822_400,
            channels = 2,
            sampleCount = 4096L * 8L,
            dataOffset = 0L,
            dataBytes = 4096L * 2L,
            leastSignificantBitFirst = true,
        )
        val rawSrc = DsdRawSource(dsf)
        val blockBytes = ByteArray(4096 * 2) { 0x69.toByte() }
        val rawBlock = rawSrc.consume(blockBytes, blockBytes.size)
        assertEquals(4096 * 2, rawBlock.size)
        // 0x69 reversed is 0x96
        assertEquals(0x96.toByte(), rawBlock.bytes[0])

        val decoder = DsdBlockDecoder(dsf)
        val outPcm = FloatArray(4096 * 2)
        val frames = decoder.decode(rawBlock, outPcm) + decoder.decode(null, outPcm)
        assertTrue("Expected > 0 decimated PCM frames", frames > 0)
        assertTrue(outPcm.take(frames * 2).all { it.isFinite() && it in -1f..1f })
        decoder.close()
    }

    @Test
    fun directUsbSoftwareVolumePreservesFormatExactnessWithoutDoublePenalty() {
        val format = Format.Builder()
            .setSampleMimeType(MimeTypes.AUDIO_RAW)
            .setSampleRate(48_000)
            .setChannelCount(2)
            .setPcmEncoding(C.ENCODING_PCM_24BIT)
            .build()

        var lastNativeGain = 1.0
        val usbTransport = object : DirectUsbTransport {
            override val driver = BitPerfectDriver.USB_DIRECT
            override val deviceName = "UGREEN CM720 USB Audio"
            override val sampleRate = 48_000
            override val channelCount = 2
            override val outputBits = 24
            override val validBits = 24
            override val bufferSizeFrames = 4096L
            override val usbDeviceId = 1
            override val dacProfileKey = "0001:0002"
            override val usbVolumeKey: String? = null
            override val usbSoftwareVolumeKey = "vidpid:1:2"
            override val activeAlternate = 1
            override val activeClockId = 30
            override val volume: UsbVolume.Snapshot? = null
            override val isSoftwareVolume = true
            override val usesNativeSoftwareGain = true
            var played = 0L

            override fun setSoftwareGain(gain: Double) {
                lastNativeGain = gain
            }

            override fun setVolume(db: Double): UsbVolume.Snapshot = error("unused")
            override fun markDetached() = Unit
            override fun liveTelemetry(): UsbDirectTransport.LiveTelemetry? = null
            override fun write(buffer: ByteBuffer): Int {
                val n = buffer.remaining()
                buffer.position(buffer.limit())
                return n
            }

            override fun play() = Unit
            override fun pause() = Unit
            override fun flush() = Unit
            override fun stop() = Unit
            override fun playedFrames(): Long = played
            override fun release() = Unit
        }

        val published = ArrayList<BitPerfectOutput.Status>()
        val outputs = object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = true
            override fun isOwnedByOther(requester: Any) = false
            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = usbTransport
            override fun release(requester: Any) = Unit
            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) = Unit
            override fun publish(status: BitPerfectOutput.Status, requester: Any) {
                published += status
            }
            override fun publishIdle(requester: Any) = Unit
            override fun normalOutputPending(): Boolean = false
        }

        try {
            DacVolume.onSoftwareLevel(0.5f)
            val sink = BitPerfectAudioSink(outputs, clock = { 0L })
            sink.configure(format, 0, null)
            sink.play()
            val pcm24 = ByteBuffer.allocateDirect(64 * 6).order(ByteOrder.LITTLE_ENDIAN)
            assertTrue(sink.handleBuffer(pcm24, 0L, 1))
            usbTransport.played = 32L
            sink.getCurrentPositionUs(false)

            val st = published.last()
            assertTrue(st.active)
            assertTrue("USB software volume must be reported", st.softwareVolume)
            assertTrue("Software gain should be attenuated below unity", st.appliedGain < 0.99f)
            assertTrue("Native software gain should be forwarded to usbdac", lastNativeGain < 0.99)
            assertTrue(
                "PCM format exactness must remain true so AudioFidelity deducts only -4 (not -4 and -12)",
                st.exact,
            )
            assertFalse(st.dacLimited)
        } finally {
            DacVolume.onSoftwareLevel(null)
            DacVolume.onSnapshot(null)
        }
    }

    @Test
    fun nonUsbExclusiveDriversWaitForRouteVerificationAndFrameAdvancement() {
        val format = Format.Builder()
            .setSampleMimeType(MimeTypes.AUDIO_RAW)
            .setSampleRate(96_000)
            .setChannelCount(2)
            .setPcmEncoding(C.ENCODING_PCM_24BIT)
            .build()

        val transport = RecordingTransport(
            driver = BitPerfectDriver.DIRECT_PCM,
            sampleRate = 96_000,
            outputBits = 24,
            routeVerified = false,
        )
        val published = ArrayList<BitPerfectOutput.Status>()
        val outputs = object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = true
            override fun isOwnedByOther(requester: Any) = false
            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = transport
            override fun release(requester: Any) = Unit
            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) = Unit
            override fun publish(status: BitPerfectOutput.Status, requester: Any) {
                published += status
            }
            override fun publishIdle(requester: Any) = Unit
            override fun normalOutputPending(): Boolean = false
        }

        val sink = BitPerfectAudioSink(outputs, clock = { 0L })
        sink.configure(format, 0, null)
        sink.play()

        val pcm24 = ByteBuffer.allocateDirect(16 * 6).order(ByteOrder.LITTLE_ENDIAN)
        assertTrue(sink.handleBuffer(pcm24, 0L, 1))
        assertTrue("Direct PCM must stay gated until frames advance and route verifies", published.last().openingUsb)
        assertFalse(published.last().active)

        // Frames advanced, but Android hasn't confirmed route yet -> must STILL stay gated.
        transport.played = 4L
        sink.getCurrentPositionUs(false)
        assertTrue(published.last().openingUsb)
        assertFalse(published.last().active)

        // Once routeVerified flips true, Direct PCM transitions to active (still verified=false as non-USB).
        transport.routeVerified = true
        sink.getCurrentPositionUs(false)
        assertFalse(published.last().openingUsb)
        assertTrue(published.last().active)
        assertFalse(published.last().verified)
    }

    @Test
    fun gaplessTrackSwitchDefersForensicResetUntilHardwareCrossesJoinFrame() {
        val format = Format.Builder()
            .setSampleMimeType(MimeTypes.AUDIO_RAW)
            .setSampleRate(48_000)
            .setChannelCount(2)
            .setPcmEncoding(C.ENCODING_PCM_16BIT)
            .build()

        val transport = RecordingTransport(sampleRate = 48_000, outputBits = 16)
        val outputs = object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = true
            override fun isOwnedByOther(requester: Any) = false
            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) = transport
            override fun release(requester: Any) = Unit
            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) = Unit
            override fun publish(status: BitPerfectOutput.Status, requester: Any) = Unit
            override fun publishIdle(requester: Any) = Unit
            override fun normalOutputPending(): Boolean = false
        }

        val sink = BitPerfectAudioSink(outputs, clock = { 0L })
        sink.configure(format, 0, null)
        sink.play()

        // Track 1: write 10 frames (0..9)
        val pcm1 = ByteBuffer.allocateDirect(10 * 4).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until 10) {
            pcm1.putShort((1000 + i).toShort())
            pcm1.putShort((1000 + i).toShort())
        }
        pcm1.flip()
        assertTrue(sink.handleBuffer(pcm1, 0L, 1))
        val framesBeforeJoin = com.skift.app.audio.pipeline.LiveAudioForensics.snapshot().wireIntegrityFrames
        assertEquals(10L, framesBeforeJoin)

        // Gapless switch to Track 2 while hardware has only played 5 of Track 1's 10 frames.
        transport.played = 5L
        sink.configure(format, 0, null)
        sink.getCurrentPositionUs(false)
        assertEquals(
            "Outgoing track's forensic wire proof must not be wiped before crossing join frame",
            10L,
            com.skift.app.audio.pipeline.LiveAudioForensics.snapshot().wireIntegrityFrames,
        )

        // Feed Track 2 and advance hardware past frame 10 -> deferred reset executes cleanly.
        val pcm2 = ByteBuffer.allocateDirect(6 * 4).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until 6) {
            pcm2.putShort((2000 + i).toShort())
            pcm2.putShort((2000 + i).toShort())
        }
        pcm2.flip()
        assertTrue(sink.handleBuffer(pcm2, 208_333L, 1))
        transport.played = 12L
        sink.getCurrentPositionUs(false)
        assertEquals(
            0L,
            com.skift.app.audio.pipeline.LiveAudioForensics.snapshot().wireIntegrityFrames,
        )
    }

    @Test
    fun sacdIsoExtractorImmediatelyRejectsUnboundedLiveStreamsWithoutPeeking() {
        var peekedBytes = 0
        val liveInput = object : ExtractorInput {
            override fun read(buffer: ByteArray, offset: Int, length: Int): Int = C.RESULT_END_OF_INPUT
            override fun readFully(target: ByteArray, offset: Int, length: Int, allowEndOfInput: Boolean): Boolean = false
            override fun readFully(target: ByteArray, offset: Int, length: Int) = Unit
            override fun skip(length: Int): Int = 0
            override fun skipFully(length: Int, allowEndOfInput: Boolean): Boolean = false
            override fun skipFully(length: Int) = Unit
            override fun peek(target: ByteArray, offset: Int, length: Int): Int {
                peekedBytes += length
                return 0
            }
            override fun peekFully(target: ByteArray, offset: Int, length: Int, allowEndOfInput: Boolean): Boolean {
                peekedBytes += length
                return false
            }
            override fun peekFully(target: ByteArray, offset: Int, length: Int) {
                peekedBytes += length
            }
            override fun advancePeekPosition(length: Int, allowEndOfInput: Boolean): Boolean {
                peekedBytes += length
                return false
            }
            override fun advancePeekPosition(length: Int) {
                peekedBytes += length
            }
            override fun resetPeekPosition() = Unit
            override fun getPeekPosition(): Long = 0L
            override fun getPosition(): Long = 0L
            override fun getLength(): Long = C.LENGTH_UNSET.toLong()
            override fun <E : Throwable> setRetryPosition(position: Long, e: E) {
                throw e
            }
        }

        val extractor = SacdIsoExtractor()
        assertFalse("Live streams (LENGTH_UNSET) must not sniff as SACD ISO", extractor.sniff(liveInput))
        assertEquals("SacdIsoExtractor must not peek into unbounded live streams", 0, peekedBytes)

        val dummyStock = object : Extractor {
            override fun sniff(input: ExtractorInput): Boolean = false
            override fun init(output: ExtractorOutput) = Unit
            override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int = Extractor.RESULT_END_OF_INPUT
            override fun seek(position: Long, timeUs: Long) = Unit
            override fun release() = Unit
        }
        val defaultExtractors = DsdExtractorsFactory(
            delegate = ExtractorsFactory { arrayOf(dummyStock) },
        ).createExtractors()
        assertEquals(3, defaultExtractors.size)
        assertTrue(
            "Stock extractors must run before SacdIsoExtractor in default order",
            defaultExtractors[1] === dummyStock && defaultExtractors.last() is SacdIsoExtractor,
        )
    }
}
