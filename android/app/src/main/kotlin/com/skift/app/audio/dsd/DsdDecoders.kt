/*
 * Includes material from BitChord and ReChord.
 * Upstream projects are distributed under GNU GPL version 3.
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.dsd

import kotlin.math.pow

/**
 * Reads a DSD stream's bytes in the container's own layout (DSF 4096-byte
 * channel blocks or DFF byte-interleaved) and outputs interleaved MSB-first
 * bytes ready for Native DSD / DoP USB transport or FIR decimation.
 */
class DsdRawSource(val format: DsdFormat) {
    private val normalized = ByteArray(8192)
    var bytePosition: Long = 0
        private set
    val ended: Boolean get() = bytePosition == format.bytesPerChannel
    val filePosition: Long get() = format.position(bytePosition)
    val readSize: Int
        get() = if (ended) {
            0
        } else if (format.container == DsdContainer.DSF) {
            format.blockBytes * format.channels
        } else {
            minOf(8192L / format.channels, format.bytesPerChannel - bytePosition).toInt() * format.channels
        }

    fun seek(firstByte: Long) {
        require(firstByte in 0..format.bytesPerChannel)
        require(format.container != DsdContainer.DSF || firstByte == format.bytesPerChannel || firstByte % format.blockBytes == 0L)
        bytePosition = firstByte
    }

    fun consume(containerBytes: ByteArray, size: Int): DsdRawBlock {
        require(!ended && size == readSize && containerBytes.size >= size)
        val count = minOf((size / format.channels).toLong(), format.bytesPerChannel - bytePosition).toInt()
        val samples = minOf(count * 8L, format.sampleCount - bytePosition * 8)
        for (frame in 0 until count) {
            for (channel in 0 until format.channels) {
                val index = if (format.container == DsdContainer.DSF) {
                    channel * format.blockBytes + frame
                } else {
                    frame * format.channels + channel
                }
                val value = containerBytes[index].toInt() and 255
                normalized[frame * format.channels + channel] =
                    (if (format.leastSignificantBitFirst) Integer.reverse(value) ushr 24 else value).toByte()
            }
        }
        return DsdRawBlock(normalized, count * format.channels, bytePosition * 8, samples).also {
            bytePosition += count
        }
    }
}

/** Interleaved, MSB-first DSD bytes; only valid until the next read from the same source. */
class DsdRawBlock(val bytes: ByteArray, val size: Int, val firstSample: Long, val sampleCount: Long)

/**
 * Pure-Kotlin LUT Blackman-sinc FIR decimator from DSD64–DSD1024 to 176.4 kHz
 * Float32 PCM, with configurable low-pass cutoff (24/30/48/50 kHz) and SACD
 * loudness compensation gain (0/+3/+6 dB).
 */
class DsdBlockDecoder(
    val format: DsdFormat,
    val cutoffHz: Int = DsdFilter.CUTOFF_HZ,
    val gainDb: Int = 0,
) : AutoCloseable {
    private val channels = format.channels
    private val decimationBytes = (format.decimation / 8).coerceAtLeast(1)
    private val byteTaps = (format.filterTaps / 8).coerceAtLeast(1)
    private val linearGain: Float = 10.0.pow(gainDb.coerceIn(0, 6) / 20.0).toFloat()
    private val lut: Array<FloatArray>
    private val history: Array<ByteArray>
    private var histPos = 0
    private var bytesSinceOutput = 0
    private var pendingPrerollOutputs = byteTaps / 2 / decimationBytes

    var outputFrame: Long = 0
        private set
    val ended: Boolean get() = outputFrame >= format.pcmFrames

    init {
        val coeffs = DsdFilter.coefficients(format, cutoffHz)
        lut = Array(byteTaps) { t ->
            val table = FloatArray(256)
            val base = t * 8
            for (b in 0 until 256) {
                var acc = 0.0
                for (bit in 0 until 8) {
                    val v = if ((b and (0x80 ushr bit)) != 0) 1.0 else -1.0
                    acc += v * coeffs[base + bit]
                }
                table[b] = acc.toFloat()
            }
            table
        }
        history = Array(channels) { ByteArray(byteTaps) { 0x69.toByte() } }
    }

    fun reset(firstByte: Long, firstFrame: Long) {
        require(firstFrame in 0..format.pcmFrames && firstByte in 0..format.prerollByte(firstFrame))
        for (ch in 0 until channels) history[ch].fill(0x69.toByte())
        histPos = 0
        bytesSinceOutput = 0
        pendingPrerollOutputs = (byteTaps / 2) / decimationBytes
        outputFrame = firstFrame
    }

    fun decode(block: DsdRawBlock?, output: FloatArray): Int {
        if (ended) return 0
        val maxFrames = output.size / channels
        var outFrames = 0
        if (block != null) {
            val byteFrames = block.size / channels
            for (f in 0 until byteFrames) {
                if (ended || outFrames >= maxFrames) break
                for (ch in 0 until channels) {
                    history[ch][histPos] = block.bytes[f * channels + ch]
                }
                histPos = (histPos + 1) % byteTaps
                bytesSinceOutput++
                if (bytesSinceOutput >= decimationBytes) {
                    bytesSinceOutput = 0
                    if (pendingPrerollOutputs > 0) {
                        pendingPrerollOutputs--
                    } else {
                        emitFrame(output, outFrames++)
                        outputFrame++
                    }
                }
            }
        } else {
            while (!ended && outFrames < maxFrames) {
                for (ch in 0 until channels) {
                    history[ch][histPos] = 0x69.toByte()
                }
                histPos = (histPos + 1) % byteTaps
                bytesSinceOutput++
                if (bytesSinceOutput >= decimationBytes) {
                    bytesSinceOutput = 0
                    emitFrame(output, outFrames++)
                    outputFrame++
                }
            }
        }
        return outFrames
    }

    private fun emitFrame(output: FloatArray, frameIndex: Int) {
        val base = frameIndex * channels
        for (ch in 0 until channels) {
            val ring = history[ch]
            var acc = 0f
            var idx = histPos
            for (t in 0 until byteTaps) {
                acc += lut[t][ring[idx].toInt() and 0xFF]
                idx++
                if (idx == byteTaps) idx = 0
            }
            output[base + ch] = (acc * linearGain).coerceIn(-1f, 1f)
        }
    }

    override fun close() = Unit
}
