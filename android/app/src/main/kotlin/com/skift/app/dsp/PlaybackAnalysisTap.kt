package com.skift.app.dsp

import com.skift.app.audio.pipeline.LiveAudioForensics
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** Single producer and single consumer. Analysis may drop a block but can
 * never delay a write to AudioTrack. All snapshot work runs off the renderer. */
internal class PlaybackAnalysisTap {
    private class Block {
        val bytes = ByteBuffer.allocateDirect(4096*8)
        var rate = 0
        var encoding = 0
        var epoch = 0
    }

    private val slots = Array(8) { Block() }
    @Volatile private var read = 0
    @Volatile private var write = 0
    @Volatile private var epoch = 0
    private var observed = -1
    private var worker: java.util.concurrent.ScheduledFuture<*>? = null

    fun start() {
        if (worker == null) worker = executor.scheduleWithFixedDelay(::consume,20,20,TimeUnit.MILLISECONDS)
    }
    fun stop() { worker?.cancel(false); worker=null }
    fun reset() { epoch++ }

    fun offer(buffer: ByteBuffer, rate: Int, encoding: Int) {
        val next = (write+1) and 7
        if (next == read || !buffer.hasRemaining()) return
        val slot = slots[write]
        slot.encoding = encoding
        slot.rate = rate
        slot.epoch = epoch
        val pos = buffer.position()
        slot.bytes.clear()
        slot.bytes.put(buffer)
        slot.bytes.flip()
        buffer.position(pos)
        write = next
    }
    private fun consume() {
        val end = write
        while (read != end) {
            val slot = slots[read]
            if (slot.epoch == epoch) {
                if (observed != epoch) {
                    LiveAudioForensics.reset(slot.rate)
                    observed = epoch
                }
                LiveAudioForensics.observeIntegerPcmBlock(slot.bytes,0,slot.bytes.remaining(),
                    slot.encoding,2,slot.rate)
            }
            read = (read+1) and 7
        }
    }

    companion object {
        private val executor = Executors.newSingleThreadScheduledExecutor { task ->
            Thread(task,"SoundLabAnalysis").apply { isDaemon=true }
        }
    }
}
