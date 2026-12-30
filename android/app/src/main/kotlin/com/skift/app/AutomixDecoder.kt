package com.skift.app

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.SystemClock
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

/** Read one bounded local window. Never open a remote playback URL. */
object AutomixDecoder {
    val worker = Executors.newSingleThreadExecutor { job ->
        Thread(job, "Automix analysis").apply { priority = Thread.MIN_PRIORITY }
    }

    fun read(context: Context?, path: String, startMs: Int, lengthMs: Int): ByteArray? {
        require(startMs >= 0 && lengthMs in 1..16000)
        return decode(context, path, startMs, lengthMs, null) { false }
    }

    fun waveform(context: Context?, path: String, startMs: Int, lengthMs: Int,
                 bins: Int, cancelled: () -> Boolean): ByteArray? {
        require(startMs >= 0 && lengthMs in 1..7200000 && bins in 1..8192)
        return decode(context, path, startMs, lengthMs, WaveformBins(lengthMs, bins), cancelled)
    }

    private fun decode(context: Context?, path: String, startMs: Int, lengthMs: Int,
                       waveform: WaveformBins?, cancelled: () -> Boolean): ByteArray? {
        val extractor = MediaExtractor()
        try {
            if (path.startsWith("content://")) {
                requireNotNull(context).contentResolver.openAssetFileDescriptor(Uri.parse(path), "r")?.use {
                    extractor.setDataSource(it)
                } ?: return null
            } else {
                FileInputStream(path).use { extractor.setDataSource(it.fd) }
            }
            val index = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: return null
            extractor.selectTrack(index)
            val format = extractor.getTrackFormat(index)
            val start = startMs * 1000L
            if (start > 0) extractor.seekTo(start, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            val pcm = Window(start, lengthMs, format, waveform)
            val mime = requireNotNull(format.getString(MediaFormat.KEY_MIME))
            val deadline = SystemClock.elapsedRealtime() + if (waveform == null) 5000 else 60000
            if (mime == "audio/raw") {
                val buf = ByteBuffer.allocateDirect(512 * 1024)
                while (SystemClock.elapsedRealtime() < deadline) {
                    if (cancelled()) return null
                    buf.clear()
                    val n = extractor.readSampleData(buf, 0)
                    if (n <= 0) break
                    buf.limit(n)
                    if (pcm.consume(buf, extractor.sampleTime) || !extractor.advance()) break
                }
            } else {
                val decoder = MediaCodec.createDecoderByType(mime)
                try {
                    decoder.configure(format, null, null, 0)
                    decoder.start()
                    val info = MediaCodec.BufferInfo()
                    var ended = false
                    while (SystemClock.elapsedRealtime() < deadline) {
                        if (cancelled()) return null
                        val input = if (ended) -1 else decoder.dequeueInputBuffer(1000)
                        if (input >= 0) {
                            val n = extractor.readSampleData(requireNotNull(decoder.getInputBuffer(input)), 0)
                            if (n < 0) {
                                decoder.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                ended = true
                            } else {
                                decoder.queueInputBuffer(input, 0, n, extractor.sampleTime, 0)
                                extractor.advance()
                            }
                        }
                        val output = decoder.dequeueOutputBuffer(info, 2000)
                        if (output == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) pcm.format = decoder.outputFormat
                        if (output >= 0) {
                            var done = false
                            try {
                                if (info.size > 0) {
                                    val buf = requireNotNull(decoder.getOutputBuffer(output))
                                    buf.limit(info.offset + info.size)
                                    buf.position(info.offset)
                                    done = pcm.consume(buf, info.presentationTimeUs)
                                }
                            } finally {
                                decoder.releaseOutputBuffer(output, false)
                            }
                            if (done || info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                        }
                    }
                } finally {
                    decoder.release()
                }
            }
            if (cancelled() || SystemClock.elapsedRealtime() >= deadline) return null
            return pcm.finish()
        } finally {
            extractor.release()
        }
    }

    // Average the channels and samples in each 125 us bucket. Timestamp-based
    // indexing discards decoder preroll and keeps the beat phase tied to playback.
    private class Window(val start: Long, val ms: Int, var format: MediaFormat, val waveform: WaveformBins?) {
        private val samples = FloatArray(if (waveform == null) ms * 8 else 0)
        private val counts = IntArray(samples.size)
        fun consume(buf: ByteBuffer, pts: Long): Boolean {
            buf.order(ByteOrder.LITTLE_ENDIAN)
            val rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            val channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            require(rate in 8000..384000 && channels in 1..16)
            val encoding = if (format.containsKey("pcm-encoding")) format.getInteger("pcm-encoding")
                else AudioFormat.ENCODING_PCM_16BIT
            val bytes = when (encoding) {
                AudioFormat.ENCODING_PCM_FLOAT, 22 -> 4
                AudioFormat.ENCODING_PCM_16BIT -> 2
                AudioFormat.ENCODING_PCM_8BIT -> 1
                21 -> 3
                else -> error("Unsupported PCM")
            }
            val frames = buf.remaining() / (bytes * channels)
            waveform?.configure(rate)
            for (i in 0 until frames) {
                val t = pts - start + i * 1000000L / rate
                if (t < 0) {
                    buf.position(buf.position() + bytes * channels)
                    continue
                }
                val k = (t / 125).toInt()
                if (t >= ms * 1000L) return true
                var v = 0f
                repeat(channels) { ch ->
                    val sample = when (encoding) {
                        AudioFormat.ENCODING_PCM_FLOAT -> buf.float
                        AudioFormat.ENCODING_PCM_16BIT -> buf.short / 32768f
                        AudioFormat.ENCODING_PCM_8BIT -> ((buf.get().toInt() and 255) - 128) / 128f
                        21 -> ((buf.get().toInt() and 255) or (buf.short.toInt() shl 8)) / 8388608f
                        else -> buf.int / 2147483648f
                    }
                    if (waveform != null) waveform.add(t, ch, sample) else v += sample
                }
                if (waveform != null) continue
                samples[k] += v / channels
                counts[k]++
            }
            return false
        }

        fun finish(): ByteArray? {
            if (waveform != null) return waveform.finish()
            val out = ByteBuffer.allocate(samples.size * 4).order(ByteOrder.LITTLE_ENDIAN)
            var valid = 0
            for (i in samples.indices) {
                if (counts[i] > 0) valid++
                out.putFloat(if (counts[i] > 0) samples[i] / counts[i] else 0f)
            }
            return if (valid >= samples.size * 0.95) out.array() else null
        }
    }
}
