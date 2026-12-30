package com.skift.app.dsp

import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.audio.AudioSink
import java.lang.reflect.Proxy
import java.nio.ByteBuffer
import org.junit.Assert.*
import org.junit.Test

class DspAudioSinkTest {
    // Known transform and one-frame tail. Exercise the actual sink's scheduling
    // separately from the native device probe that tests the DSP contents.
    private class Counter : SkiftDspAudioProcessor("test") {
        var calls = 0
        var ends = 0
        override fun prepare(f: Format, map: IntArray?, fallback16: Boolean): Format {
            flush()
            return f
        }
        override fun queueInput(inputBuffer: ByteBuffer) {
            calls++
            val n = minOf(inputBuffer.remaining(), 128)
            val out = replaceOutputBuffer(n)
            repeat(n) { out.put((inputBuffer.get()+1).toByte()) }
            out.flip()
        }
        override fun onQueueEndOfStream() {
            ends++
            replaceOutputBuffer(4).putInt(0).flip()
        }
    }

    @Test fun onlyRecentlyPlayingDecksCanReportOverload() {
        val deck = Counter()
        deck.noteRender(1_000_000_000L)
        assertFalse(deck.hasLiveMeter(1_010_000_000L))
        deck.playing = true
        assertTrue(deck.hasLiveMeter(1_020_000_000L))
        deck.trackVolume = 0f
        assertFalse(deck.hasLiveMeter(1_030_000_000L))
        deck.trackVolume = 0.4f
        assertTrue(deck.hasLiveMeter(1_040_000_000L))
        assertFalse(deck.hasLiveMeter(1_500_000_000L))
        deck.noteRender(1_600_000_000L)
        deck.playing = false
        assertFalse(deck.hasLiveMeter(1_610_000_000L))
    }

    @Test fun partialWritesGaplessAndDiscontinuity() {
        val received=ArrayList<Byte>()
        var pending: ByteBuffer?=null
        var timestamp=0L
        var ended=false
        val delegate=Proxy.newProxyInstance(AudioSink::class.java.classLoader,arrayOf(AudioSink::class.java)) { _, method, args ->
            when (method.name) {
                "getFormatSupport" -> AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY
                "handleBuffer" -> {
                    val b=args[0] as ByteBuffer
                    if (pending!=null) {
                        assertSame(pending,b)
                        assertEquals(timestamp,args[1] as Long)
                    }
                    timestamp=args[1] as Long
                    repeat(minOf(3,b.remaining())) { received.add(b.get()) }
                    pending=if (b.hasRemaining()) b else null
                    !b.hasRemaining()
                }
                "playToEndOfStream" -> { ended=true; null }
                "isEnded" -> ended
                "flush" -> { pending=null; null }
                else -> null
            }
        } as AudioSink
        val counter=Counter()
        val sink=DspAudioSink(delegate,counter)
        val fmt=Format.Builder().setSampleMimeType(MimeTypes.AUDIO_RAW)
            .setSampleRate(48000).setChannelCount(2).setPcmEncoding(C.ENCODING_PCM_16BIT).build()
        sink.configure(fmt,0,null)
        assertFalse(sink.handleBuffer(ByteBuffer.allocateDirect(256),0,1))
        sink.handleDiscontinuity()
        received.clear()
        repeat(2) { track ->
            if(track==1) sink.configure(fmt,0,null)
            val input=ByteBuffer.allocateDirect(1024)
            repeat(1024) { input.put(it.toByte()) }
            input.flip()
            var retries=0
            while (!sink.handleBuffer(input,0,1)) check(++retries<500)
        }
        repeat(10) { sink.playToEndOfStream() }
        assertTrue(sink.isEnded)
        assertEquals(17,counter.calls)
        assertEquals(2,counter.ends)
        assertEquals(2056,received.size)
        repeat(2056) {
            val n=it%1028
            assertEquals(if(n<1024) (n+1).toByte() else 0.toByte(),received[it])
        }
        sink.reset()
    }

    @Test fun loopRepeatResetsPtsClockAndAvoidsDiscontinuityStorm() {
        val timestamps = ArrayList<Long>()
        var discontinuities = 0
        val delegate = Proxy.newProxyInstance(
            AudioSink::class.java.classLoader,
            arrayOf(AudioSink::class.java),
        ) { _, method, args ->
            when (method.name) {
                "getFormatSupport" -> AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY
                "handleDiscontinuity" -> {
                    discontinuities++
                    null
                }
                "handleBuffer" -> {
                    val b = args[0] as ByteBuffer
                    timestamps.add(args[1] as Long)
                    b.position(b.limit())
                    true
                }
                "isEnded" -> false
                else -> null
            }
        } as AudioSink

        val counter = Counter()
        val sink = DspAudioSink(delegate, counter)
        val fmt = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_RAW)
            .setSampleRate(48000).setChannelCount(2).setPcmEncoding(C.ENCODING_PCM_16BIT).build()
        sink.configure(fmt, 0, null)

        // Simulate playing ~1 second into a track (48000 frames @ 4 bytes/frame).
        repeat(48) { idx ->
            val buf = ByteBuffer.allocateDirect(4000)
            val ptsUs = idx * 1000L * 1_000_000L / 48000L
            assertTrue(sink.handleBuffer(buf, ptsUs, 1))
        }
        assertEquals(0, discontinuities)

        // Simulate native LoopMode.one jumping back to 0:00 without flush().
        timestamps.clear()
        repeat(4) { idx ->
            val buf = ByteBuffer.allocateDirect(4000)
            val ptsUs = idx * 1000L * 1_000_000L / 48000L
            assertTrue(sink.handleBuffer(buf, ptsUs, 1))
        }
        assertEquals(1, discontinuities)
        assertEquals(0L, timestamps.first())
        assertTrue(timestamps.last() < 100_000L)
        sink.reset()
    }
}
