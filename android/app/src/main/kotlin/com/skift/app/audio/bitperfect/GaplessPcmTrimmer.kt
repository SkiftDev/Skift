package com.skift.app.audio.bitperfect

import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Pure, JVM-testable gapless PCM priming & trailing-padding trimmer matching
 * Skift `DecodedPcmStaging` semantics:
 * - Drops the first [encoderDelay] decoded frames (priming) before emitting audio.
 * - Holds back the final [encoderPadding] frames in a bounded sliding tail buffer
 *   so that on EOS (or gapless next-track transition), trailing encoder padding is
 *   discarded without ever reaching the DAC.
 */
internal class GaplessPcmTrimmer(
    val frameBytes: Int,
    encoderDelay: Int,
    encoderPadding: Int,
) {
    init {
        require(frameBytes > 0) { "frameBytes must be > 0" }
    }

    var remainingPrimingFrames: Int = encoderDelay.coerceAtLeast(0)
        private set

    var trailingPaddingFrames: Int = encoderPadding.coerceAtLeast(0)
        private set

    private var tail: ByteArray = ByteArray(trailingPaddingFrames * frameBytes)
    private var tailBytes: Int = 0
    private var scratch: ByteBuffer = ByteBuffer.allocateDirect(0).order(ByteOrder.LITTLE_ENDIAN)

    val isActive: Boolean get() = remainingPrimingFrames > 0 || trailingPaddingFrames > 0

    val heldPaddingFrames: Int get() = tailBytes / frameBytes

    /**
     * Switches to the next gapless track sharing the same wire format:
     * discards the previous track's held trailing padding and installs the
     * incoming track's priming & padding counts without tearing down the DAC.
     */
    fun onGaplessTrackChanged(nextEncoderDelay: Int, nextEncoderPadding: Int) {
        remainingPrimingFrames = nextEncoderDelay.coerceAtLeast(0)
        trailingPaddingFrames = nextEncoderPadding.coerceAtLeast(0)
        val needed = trailingPaddingFrames * frameBytes
        if (tail.size < needed) tail = ByteArray(needed)
        tailBytes = 0
    }

    /** Clears held padding on flush/seek while preserving any priming still owed. */
    fun resetForSeek() {
        tailBytes = 0
    }

    /** Discards the held trailing padding frames at end-of-stream. */
    fun discardTrailingPadding() {
        tailBytes = 0
    }

    /**
     * Trims [input] in-place (advancing its position) and returns a ready-to-read
     * [ByteBuffer] containing only playable frames (never priming, never held tail).
     * When neither priming nor padding is active, returns [input] zero-copy.
     */
    fun process(input: ByteBuffer): ByteBuffer {
        if (!isActive && tailBytes == 0) return input

        // 1. Skip leading encoder priming frames.
        if (remainingPrimingFrames > 0) {
            val availableFrames = input.remaining() / frameBytes
            val skipFrames = minOf(availableFrames, remainingPrimingFrames)
            if (skipFrames > 0) {
                input.position(input.position() + skipFrames * frameBytes)
                remainingPrimingFrames -= skipFrames
            }
            if (input.remaining() < frameBytes) {
                return EMPTY_BUFFER
            }
        }

        // 2. If no trailing padding is configured, return remaining input zero-copy.
        val holdLimit = trailingPaddingFrames * frameBytes
        if (holdLimit <= 0) return input

        val inAlignedBytes = (input.remaining() / frameBytes) * frameBytes
        if (inAlignedBytes <= 0) return EMPTY_BUFFER

        val totalBytes = tailBytes + inAlignedBytes
        if (totalBytes <= holdLimit) {
            // Everything fits inside the padding holdback window; hold it and emit nothing yet.
            input.get(tail, tailBytes, inAlignedBytes)
            tailBytes = totalBytes
            return EMPTY_BUFFER
        }

        val emitBytes = totalBytes - holdLimit
        ensureScratch(emitBytes)
        scratch.clear()

        // Emit from held tail first, then directly from input.
        val fromTail = minOf(tailBytes, emitBytes)
        if (fromTail > 0) {
            scratch.put(tail, 0, fromTail)
        }
        val fromInput = emitBytes - fromTail
        if (fromInput > 0) {
            val oldLimit = input.limit()
            input.limit(input.position() + fromInput)
            scratch.put(input)
            input.limit(oldLimit)
        }

        // Shift remaining tail bytes down and refill tail with the trailing holdLimit bytes.
        val keptFromTail = tailBytes - fromTail
        if (keptFromTail > 0 && fromTail > 0) {
            System.arraycopy(tail, fromTail, tail, 0, keptFromTail)
        }
        val newTailFromInput = inAlignedBytes - fromInput
        if (newTailFromInput > 0) {
            input.get(tail, keptFromTail, newTailFromInput)
        }
        tailBytes = keptFromTail + newTailFromInput

        scratch.flip()
        return scratch
    }

    private fun ensureScratch(minBytes: Int) {
        if (scratch.capacity() < minBytes) {
            scratch = ByteBuffer.allocateDirect(minBytes).order(ByteOrder.LITTLE_ENDIAN)
        }
    }

    companion object {
        private val EMPTY_BUFFER: ByteBuffer = ByteBuffer.allocateDirect(0).order(ByteOrder.LITTLE_ENDIAN)
    }
}
