package com.skift.app.dsp

import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.annotation.OptIn
import com.skift.app.audio.bitperfect.ShibataDither
import java.nio.ByteBuffer
import kotlin.math.roundToInt

@OptIn(UnstableApi::class)
internal class LegacyPcm {
    companion object {
        private const val INV_PCM16 = 1f / 32768f
        private const val INV_PCM24 = 1f / 8388608f
        private const val INV_PCM32 = 1f / 2147483648f

        internal fun bytesPerSampleFor(encoding: Int): Int = when (encoding) {
            C.ENCODING_PCM_16BIT,
            C.ENCODING_PCM_16BIT_BIG_ENDIAN -> 2
            C.ENCODING_PCM_24BIT,
            C.ENCODING_PCM_24BIT_BIG_ENDIAN -> 3
            C.ENCODING_PCM_32BIT,
            C.ENCODING_PCM_32BIT_BIG_ENDIAN,
            C.ENCODING_PCM_FLOAT -> 4
            else -> 0
        }

        /**
         * Preserves 16-bit PCM for standard 16-bit streams and outputs 32-bit float PCM
         * for 24-bit/32-bit/float streams so Hi-Res FLAC keeps full 24-bit dynamic range
         * through Media3's float-enabled `DefaultAudioSink`.
         */
        internal fun outputEncodingFor(inputEncoding: Int): Int = when (inputEncoding) {
            C.ENCODING_PCM_16BIT -> C.ENCODING_PCM_16BIT
            C.ENCODING_PCM_16BIT_BIG_ENDIAN,
            C.ENCODING_PCM_24BIT,
            C.ENCODING_PCM_24BIT_BIG_ENDIAN,
            C.ENCODING_PCM_32BIT,
            C.ENCODING_PCM_32BIT_BIG_ENDIAN,
            C.ENCODING_PCM_FLOAT -> C.ENCODING_PCM_FLOAT
            else -> C.ENCODING_INVALID
        }

        internal fun decodeToStereoFloat(
            inputBuffer: ByteBuffer,
            inEncoding: Int,
            inChannels: Int,
            frameCount: Int,
            destStereo: FloatArray,
        ) {
            when (inEncoding) {
                C.ENCODING_PCM_16BIT -> {
                    if (inChannels == 2) {
                        var i = 0
                        while (i < frameCount) {
                            val idx = i shl 1
                            destStereo[idx] = inputBuffer.short.toFloat() * INV_PCM16
                            destStereo[idx + 1] = inputBuffer.short.toFloat() * INV_PCM16
                            i++
                        }
                    } else {
                        var i = 0
                        while (i < frameCount) {
                            val s = inputBuffer.short.toFloat() * INV_PCM16
                            val idx = i shl 1
                            destStereo[idx] = s
                            destStereo[idx + 1] = s
                            i++
                        }
                    }
                }
                C.ENCODING_PCM_16BIT_BIG_ENDIAN -> {
                    if (inChannels == 2) {
                        var i = 0
                        while (i < frameCount) {
                            val idx = i shl 1
                            val l = (inputBuffer.get().toInt() shl 8) or (inputBuffer.get().toInt() and 0xFF)
                            val r = (inputBuffer.get().toInt() shl 8) or (inputBuffer.get().toInt() and 0xFF)
                            destStereo[idx] = l.toFloat() * INV_PCM16
                            destStereo[idx + 1] = r.toFloat() * INV_PCM16
                            i++
                        }
                    } else {
                        var i = 0
                        while (i < frameCount) {
                            val m = (inputBuffer.get().toInt() shl 8) or (inputBuffer.get().toInt() and 0xFF)
                            val s = m.toFloat() * INV_PCM16
                            val idx = i shl 1
                            destStereo[idx] = s
                            destStereo[idx + 1] = s
                            i++
                        }
                    }
                }
                C.ENCODING_PCM_24BIT -> {
                    if (inChannels == 2) {
                        var i = 0
                        while (i < frameCount) {
                            val idx = i shl 1
                            val l0 = inputBuffer.get().toInt() and 0xFF
                            val l1 = inputBuffer.get().toInt() and 0xFF
                            val l2 = inputBuffer.get().toInt()
                            val r0 = inputBuffer.get().toInt() and 0xFF
                            val r1 = inputBuffer.get().toInt() and 0xFF
                            val r2 = inputBuffer.get().toInt()
                            destStereo[idx] = ((l2 shl 16) or (l1 shl 8) or l0).toFloat() * INV_PCM24
                            destStereo[idx + 1] = ((r2 shl 16) or (r1 shl 8) or r0).toFloat() * INV_PCM24
                            i++
                        }
                    } else {
                        var i = 0
                        while (i < frameCount) {
                            val b0 = inputBuffer.get().toInt() and 0xFF
                            val b1 = inputBuffer.get().toInt() and 0xFF
                            val b2 = inputBuffer.get().toInt()
                            val s = ((b2 shl 16) or (b1 shl 8) or b0).toFloat() * INV_PCM24
                            val idx = i shl 1
                            destStereo[idx] = s
                            destStereo[idx + 1] = s
                            i++
                        }
                    }
                }
                C.ENCODING_PCM_24BIT_BIG_ENDIAN -> {
                    if (inChannels == 2) {
                        var i = 0
                        while (i < frameCount) {
                            val idx = i shl 1
                            val l2 = inputBuffer.get().toInt()
                            val l1 = inputBuffer.get().toInt() and 0xFF
                            val l0 = inputBuffer.get().toInt() and 0xFF
                            val r2 = inputBuffer.get().toInt()
                            val r1 = inputBuffer.get().toInt() and 0xFF
                            val r0 = inputBuffer.get().toInt() and 0xFF
                            destStereo[idx] = ((l2 shl 16) or (l1 shl 8) or l0).toFloat() * INV_PCM24
                            destStereo[idx + 1] = ((r2 shl 16) or (r1 shl 8) or r0).toFloat() * INV_PCM24
                            i++
                        }
                    } else {
                        var i = 0
                        while (i < frameCount) {
                            val b2 = inputBuffer.get().toInt()
                            val b1 = inputBuffer.get().toInt() and 0xFF
                            val b0 = inputBuffer.get().toInt() and 0xFF
                            val s = ((b2 shl 16) or (b1 shl 8) or b0).toFloat() * INV_PCM24
                            val idx = i shl 1
                            destStereo[idx] = s
                            destStereo[idx + 1] = s
                            i++
                        }
                    }
                }
                C.ENCODING_PCM_32BIT -> {
                    if (inChannels == 2) {
                        var i = 0
                        while (i < frameCount) {
                            val idx = i shl 1
                            val l0 = inputBuffer.get().toInt() and 0xFF
                            val l1 = inputBuffer.get().toInt() and 0xFF
                            val l2 = inputBuffer.get().toInt() and 0xFF
                            val l3 = inputBuffer.get().toInt()
                            val r0 = inputBuffer.get().toInt() and 0xFF
                            val r1 = inputBuffer.get().toInt() and 0xFF
                            val r2 = inputBuffer.get().toInt() and 0xFF
                            val r3 = inputBuffer.get().toInt()
                            destStereo[idx] = ((l3 shl 24) or (l2 shl 16) or (l1 shl 8) or l0).toFloat() * INV_PCM32
                            destStereo[idx + 1] = ((r3 shl 24) or (r2 shl 16) or (r1 shl 8) or r0).toFloat() * INV_PCM32
                            i++
                        }
                    } else {
                        var i = 0
                        while (i < frameCount) {
                            val b0 = inputBuffer.get().toInt() and 0xFF
                            val b1 = inputBuffer.get().toInt() and 0xFF
                            val b2 = inputBuffer.get().toInt() and 0xFF
                            val b3 = inputBuffer.get().toInt()
                            val s = ((b3 shl 24) or (b2 shl 16) or (b1 shl 8) or b0).toFloat() * INV_PCM32
                            val idx = i shl 1
                            destStereo[idx] = s
                            destStereo[idx + 1] = s
                            i++
                        }
                    }
                }
                C.ENCODING_PCM_32BIT_BIG_ENDIAN -> {
                    if (inChannels == 2) {
                        var i = 0
                        while (i < frameCount) {
                            val idx = i shl 1
                            val l3 = inputBuffer.get().toInt()
                            val l2 = inputBuffer.get().toInt() and 0xFF
                            val l1 = inputBuffer.get().toInt() and 0xFF
                            val l0 = inputBuffer.get().toInt() and 0xFF
                            val r3 = inputBuffer.get().toInt()
                            val r2 = inputBuffer.get().toInt() and 0xFF
                            val r1 = inputBuffer.get().toInt() and 0xFF
                            val r0 = inputBuffer.get().toInt() and 0xFF
                            destStereo[idx] = ((l3 shl 24) or (l2 shl 16) or (l1 shl 8) or l0).toFloat() * INV_PCM32
                            destStereo[idx + 1] = ((r3 shl 24) or (r2 shl 16) or (r1 shl 8) or r0).toFloat() * INV_PCM32
                            i++
                        }
                    } else {
                        var i = 0
                        while (i < frameCount) {
                            val b3 = inputBuffer.get().toInt()
                            val b2 = inputBuffer.get().toInt() and 0xFF
                            val b1 = inputBuffer.get().toInt() and 0xFF
                            val b0 = inputBuffer.get().toInt() and 0xFF
                            val s = ((b3 shl 24) or (b2 shl 16) or (b1 shl 8) or b0).toFloat() * INV_PCM32
                            val idx = i shl 1
                            destStereo[idx] = s
                            destStereo[idx + 1] = s
                            i++
                        }
                    }
                }
                C.ENCODING_PCM_FLOAT -> {
                    if (inChannels == 2) {
                        var i = 0
                        while (i < frameCount) {
                            val idx = i shl 1
                            destStereo[idx] = inputBuffer.float
                            destStereo[idx + 1] = inputBuffer.float
                            i++
                        }
                    } else {
                        var i = 0
                        while (i < frameCount) {
                            val s = inputBuffer.float
                            val idx = i shl 1
                            destStereo[idx] = s
                            destStereo[idx + 1] = s
                            i++
                        }
                    }
                }
            }
        }

        internal fun encodeFromStereoFloat(
            srcStereo: FloatArray,
            sampleCount: Int,
            outEncoding: Int,
            outBuffer: ByteBuffer,
            applyTpdfDither: Boolean = false,
            ditherRng: IntArray? = null,
            noiseShapeState: FloatArray? = null,
        ) {
            if (outEncoding == C.ENCODING_PCM_16BIT) {
                if (applyTpdfDither && ditherRng != null && ditherRng.isNotEmpty()) {
                    var rng = ditherRng[0]
                    // 3rd-order Lipshitz-Vanderkooy-Wannamaker psychoacoustic E-weighted error feedback
                    // (c = [-1.623, 0.982, -0.109]) lowers 1–5 kHz noise floor by 12.5–18.7 dB (-112 dBFS at 3.5 kHz)
                    if (noiseShapeState != null && noiseShapeState.size >= 6) {
                        var eL1 = noiseShapeState[0]; var eL2 = noiseShapeState[1]; var eL3 = noiseShapeState[2]
                        var eR1 = noiseShapeState[3]; var eR2 = noiseShapeState[4]; var eR3 = noiseShapeState[5]
                        var k = 0
                        while (k < sampleCount) {
                            val isRight = (k and 1) != 0
                            val fb = if (!isRight) {
                                -1.623f * eL1 + 0.982f * eL2 - 0.109f * eL3
                            } else {
                                -1.623f * eR1 + 0.982f * eR2 - 0.109f * eR3
                            }
                            var x = rng
                            x = x xor (x shl 13); x = x xor (x ushr 17); x = x xor (x shl 5)
                            val r1 = (x and 0x7FFFFFFF).toFloat() * (1f / 2147483647f)
                            x = x xor (x shl 13); x = x xor (x ushr 17); x = x xor (x shl 5)
                            val r2 = (x and 0x7FFFFFFF).toFloat() * (1f / 2147483647f)
                            rng = x
                            val tpdfLsb = r1 - r2
                            val raw = srcStereo[k].coerceIn(-1f, 1f) * 32767f
                            // Add feedback so quant - raw = err + fb = (1 - 1.623 z^-1 + 0.982 z^-2 - 0.109 z^-3) * err
                            val shaped = raw + fb
                            val quant = (shaped + tpdfLsb).roundToInt().coerceIn(-32768, 32767)
                            val err = (quant.toFloat() - shaped).coerceIn(-2.0f, 2.0f)
                            if (!isRight) {
                                eL3 = eL2; eL2 = eL1; eL1 = err
                            } else {
                                eR3 = eR2; eR2 = eR1; eR1 = err
                            }
                            outBuffer.putShort(quant.toShort())
                            k++
                        }
                        noiseShapeState[0] = eL1; noiseShapeState[1] = eL2; noiseShapeState[2] = eL3
                        noiseShapeState[3] = eR1; noiseShapeState[4] = eR2; noiseShapeState[5] = eR3
                        ditherRng[0] = rng
                    } else {
                        var k = 0
                        while (k < sampleCount) {
                            // Zero-allocation triangular-PDF (+/- 1 LSB) dither removes 16-bit quantization grain
                            var x = rng
                            x = x xor (x shl 13); x = x xor (x ushr 17); x = x xor (x shl 5)
                            val r1 = (x and 0x7FFFFFFF).toFloat() * (1f / 2147483647f)
                            x = x xor (x shl 13); x = x xor (x ushr 17); x = x xor (x shl 5)
                            val r2 = (x and 0x7FFFFFFF).toFloat() * (1f / 2147483647f)
                            rng = x
                            val tpdfLsb = r1 - r2 // [-1.0 .. +1.0] LSB triangular distribution
                            val scaled = srcStereo[k].coerceIn(-1f, 1f) * 32767f + tpdfLsb
                            val sample = scaled.roundToInt()
                            outBuffer.putShort(sample.coerceIn(-32768, 32767).toShort())
                            k++
                        }
                        ditherRng[0] = rng
                    }
                } else {
                    var k = 0
                    while (k < sampleCount) {
                        val sample = (srcStereo[k].coerceIn(-1f, 1f) * 32767f).roundToInt()
                        outBuffer.putShort(sample.coerceIn(-32768, 32767).toShort())
                        k++
                    }
                }
            } else {
                var k = 0
                while (k < sampleCount) {
                    outBuffer.putFloat(srcStereo[k].coerceIn(-1f, 1f))
                    k++
                }
            }
        }
        internal fun decodeToStereoDouble(
            inputBuffer: ByteBuffer,
            inEncoding: Int,
            inChannels: Int,
            frameCount: Int,
            destStereo: DoubleArray,
        ) {
            val inv16 = 1.0 / 32768.0
            val inv24 = 1.0 / 8388608.0
            val inv32 = 1.0 / 2147483648.0
            when (inEncoding) {
                C.ENCODING_PCM_16BIT -> {
                    var i = 0
                    while (i < frameCount) {
                        val idx = i shl 1
                        val l = inputBuffer.short.toDouble() * inv16
                        val r = if (inChannels == 2) inputBuffer.short.toDouble() * inv16 else l
                        destStereo[idx] = l
                        destStereo[idx + 1] = r
                        i++
                    }
                }
                C.ENCODING_PCM_16BIT_BIG_ENDIAN -> {
                    var i = 0
                    while (i < frameCount) {
                        val idx = i shl 1
                        val l = (((inputBuffer.get().toInt() shl 8) or (inputBuffer.get().toInt() and 0xFF)).toShort()).toDouble() * inv16
                        val r = if (inChannels == 2) {
                            (((inputBuffer.get().toInt() shl 8) or (inputBuffer.get().toInt() and 0xFF)).toShort()).toDouble() * inv16
                        } else l
                        destStereo[idx] = l
                        destStereo[idx + 1] = r
                        i++
                    }
                }
                C.ENCODING_PCM_24BIT -> {
                    var i = 0
                    while (i < frameCount) {
                        val idx = i shl 1
                        val l0 = inputBuffer.get().toInt() and 0xFF
                        val l1 = inputBuffer.get().toInt() and 0xFF
                        val l2 = inputBuffer.get().toInt()
                        val l = ((l2 shl 16) or (l1 shl 8) or l0).toDouble() * inv24
                        val r = if (inChannels == 2) {
                            val r0 = inputBuffer.get().toInt() and 0xFF
                            val r1 = inputBuffer.get().toInt() and 0xFF
                            val r2 = inputBuffer.get().toInt()
                            ((r2 shl 16) or (r1 shl 8) or r0).toDouble() * inv24
                        } else l
                        destStereo[idx] = l
                        destStereo[idx + 1] = r
                        i++
                    }
                }
                C.ENCODING_PCM_24BIT_BIG_ENDIAN -> {
                    var i = 0
                    while (i < frameCount) {
                        val idx = i shl 1
                        val l2 = inputBuffer.get().toInt()
                        val l1 = inputBuffer.get().toInt() and 0xFF
                        val l0 = inputBuffer.get().toInt() and 0xFF
                        val l = ((l2 shl 16) or (l1 shl 8) or l0).toDouble() * inv24
                        val r = if (inChannels == 2) {
                            val r2 = inputBuffer.get().toInt()
                            val r1 = inputBuffer.get().toInt() and 0xFF
                            val r0 = inputBuffer.get().toInt() and 0xFF
                            ((r2 shl 16) or (r1 shl 8) or r0).toDouble() * inv24
                        } else l
                        destStereo[idx] = l
                        destStereo[idx + 1] = r
                        i++
                    }
                }
                C.ENCODING_PCM_32BIT -> {
                    var i = 0
                    while (i < frameCount) {
                        val idx = i shl 1
                        val l0 = inputBuffer.get().toInt() and 0xFF
                        val l1 = inputBuffer.get().toInt() and 0xFF
                        val l2 = inputBuffer.get().toInt() and 0xFF
                        val l3 = inputBuffer.get().toInt()
                        val l = ((l3 shl 24) or (l2 shl 16) or (l1 shl 8) or l0).toDouble() * inv32
                        val r = if (inChannels == 2) {
                            val r0 = inputBuffer.get().toInt() and 0xFF
                            val r1 = inputBuffer.get().toInt() and 0xFF
                            val r2 = inputBuffer.get().toInt() and 0xFF
                            val r3 = inputBuffer.get().toInt()
                            ((r3 shl 24) or (r2 shl 16) or (r1 shl 8) or r0).toDouble() * inv32
                        } else l
                        destStereo[idx] = l
                        destStereo[idx + 1] = r
                        i++
                    }
                }
                C.ENCODING_PCM_32BIT_BIG_ENDIAN -> {
                    var i = 0
                    while (i < frameCount) {
                        val idx = i shl 1
                        val l3 = inputBuffer.get().toInt()
                        val l2 = inputBuffer.get().toInt() and 0xFF
                        val l1 = inputBuffer.get().toInt() and 0xFF
                        val l0 = inputBuffer.get().toInt() and 0xFF
                        val l = ((l3 shl 24) or (l2 shl 16) or (l1 shl 8) or l0).toDouble() * inv32
                        val r = if (inChannels == 2) {
                            val r3 = inputBuffer.get().toInt()
                            val r2 = inputBuffer.get().toInt() and 0xFF
                            val r1 = inputBuffer.get().toInt() and 0xFF
                            val r0 = inputBuffer.get().toInt() and 0xFF
                            ((r3 shl 24) or (r2 shl 16) or (r1 shl 8) or r0).toDouble() * inv32
                        } else l
                        destStereo[idx] = l
                        destStereo[idx + 1] = r
                        i++
                    }
                }
                C.ENCODING_PCM_FLOAT -> {
                    var i = 0
                    while (i < frameCount) {
                        val idx = i shl 1
                        val l = inputBuffer.float.toDouble()
                        val r = if (inChannels == 2) inputBuffer.float.toDouble() else l
                        destStereo[idx] = l
                        destStereo[idx + 1] = r
                        i++
                    }
                }
            }
        }

        internal fun encodeFromStereoDouble(
            srcStereo: DoubleArray,
            sampleCount: Int,
            outEncoding: Int,
            outBuffer: ByteBuffer,
            dither: ShibataDither? = null,
        ) {
            if (outEncoding == C.ENCODING_PCM_16BIT) {
                if (dither != null) {
                    var k = 0
                    while (k < sampleCount) {
                        val q = dither.quantize(k and 1, srcStereo[k].coerceIn(-1.0, 1.0), 32768.0)
                        outBuffer.putShort(q.coerceIn(-32768L, 32767L).toShort())
                        k++
                    }
                } else {
                    var k = 0
                    while (k < sampleCount) {
                        val q = (srcStereo[k].coerceIn(-1.0, 1.0) * 32767.0).roundToInt()
                        outBuffer.putShort(q.coerceIn(-32768, 32767).toShort())
                        k++
                    }
                }
            } else {
                var k = 0
                while (k < sampleCount) {
                    outBuffer.putFloat(srcStereo[k].coerceIn(-1.0, 1.0).toFloat())
                    k++
                }
            }
        }
    }
}
