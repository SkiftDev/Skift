package com.skift.app.audio.dsd

import kotlin.math.abs

/**
 * Pure-Kotlin, bit-exact ISO/IEC 14496-3 Part 3 Subpart 10 **Direct Stream
 * Transfer (DST)** lossless decoder for compressed `.dff` and SACD `.iso`
 * streams (supports both uncompressed DSD frames and arithmetically-coded
 * single- or multi-segment FIR-predicted DST frames).
 *
 * Outputs interleaved MSB-first DSD bytes (`[L0, R0, L1, R1, ...]`) directly
 * ready for Native DSD / DoP USB transport or [DsdBlockDecoder] PCM fallback.
 */
class DstDecoder(
    val sampleRateHz: Int,
    val channels: Int,
) {
    init {
        require(channels in 1..MAX_CHANNELS) { "Unsupported DST channel count: $channels" }
        require(sampleRateHz > 0 && (sampleRateHz % 44_100 == 0 || sampleRateHz % 48_000 == 0)) {
            "Unsupported DST sample rate: $sampleRateHz"
        }
    }

    /** Samples (1-bit DSD bits) per channel in one 1/75 s SACD DST frame (37,632 at DSD64). */
    val samplesPerChannelPerFrame: Int = sampleRateHz / 75
    val bytesPerChannelPerFrame: Int = samplesPerChannelPerFrame / 8
    val outputFrameBytes: Int = bytesPerChannelPerFrame * channels

    private val fsetsLength = IntArray(MAX_ELEMENTS)
    private val fsetsCoeff = Array(MAX_ELEMENTS) { IntArray(128) }
    private var fsetsCount = 0

    private val probsLength = IntArray(MAX_ELEMENTS)
    private val probsCoeff = Array(MAX_ELEMENTS) { IntArray(128) }
    private var probsCount = 0

    // 16 x 256 precomputed signed 16-bit FIR lookup tables per filter element
    private val filterLut = Array(MAX_ELEMENTS) { Array(16) { ShortArray(256) } }

    // 128-bit per-channel shift register (lo = most recent 64 bits, hi = bits 64..127)
    private val statusLo = LongArray(MAX_CHANNELS)
    private val statusHi = LongArray(MAX_CHANNELS)

    // Segmentation state (up to MAX_SEGMENTS per channel)
    private val fSegCount = IntArray(MAX_CHANNELS)
    private val fSegLen = Array(MAX_CHANNELS) { IntArray(MAX_SEGMENTS) }
    private val fSegNr = Array(MAX_CHANNELS) { IntArray(MAX_SEGMENTS) }
    private val pSegCount = IntArray(MAX_CHANNELS)
    private val pSegLen = Array(MAX_CHANNELS) { IntArray(MAX_SEGMENTS) }
    private val pSegNr = Array(MAX_CHANNELS) { IntArray(MAX_SEGMENTS) }
    private val halfProb = BooleanArray(MAX_CHANNELS)

    private var acA = 4095
    private var acC = 0

    /**
     * Decodes one DST frame from [src] (`offset .. offset+length`) into [dest]
     * (must hold at least [outputFrameBytes]). Returns [outputFrameBytes].
     */
    fun decodeFrame(src: ByteArray, offset: Int, length: Int, dest: ByteArray): Int {
        require(length >= 1 && offset >= 0 && offset + length <= src.size) { "Invalid DST packet bounds." }
        require(dest.size >= outputFrameBytes) { "DST output buffer too small." }

        val br = BitReader(src, offset, length)
        val dstCoded = br.readBit()
        if (dstCoded == 0) {
            // Uncompressed DSD frame inside DST container (1 bit flag + 1 bit stuff + 6 zero bits)
            br.readBit()
            val pad = br.readBits(6)
            require(pad == 0) { "Invalid uncompressed DST frame padding ($pad)." }
            val copyBytes = minOf(length - 1, outputFrameBytes)
            System.arraycopy(src, offset + 1, dest, 0, copyBytes)
            if (copyBytes < outputFrameBytes) {
                dest.fill(0x69.toByte(), copyBytes, outputFrameBytes)
            }
            return outputFrameBytes
        }

        // 1. Segmentation (ISO 14496-3 §10.4–10.6)
        val sameSegmentation = br.readBit() == 1
        readSegmentation(br, fSegCount, fSegLen, sameSegmentation)
        if (sameSegmentation) {
            for (ch in 0 until channels) {
                pSegCount[ch] = fSegCount[ch]
                System.arraycopy(fSegLen[ch], 0, pSegLen[ch], 0, fSegCount[ch])
            }
        } else {
            readSegmentation(br, pSegCount, pSegLen, sameSegmentation = false)
        }

        // 2. Mapping (ISO 14496-3 §10.7–10.9)
        val sameMapping = br.readBit() == 1
        fsetsCount = readMapping(br, fSegCount, fSegNr)
        if (sameMapping) {
            probsCount = fsetsCount
            for (ch in 0 until channels) {
                val n = minOf(fSegCount[ch], pSegCount[ch])
                System.arraycopy(fSegNr[ch], 0, pSegNr[ch], 0, n)
            }
        } else {
            probsCount = readMapping(br, pSegCount, pSegNr)
        }

        // 3. Half-probability flags (§10.10)
        for (ch in 0 until channels) {
            halfProb[ch] = br.readBit() == 1
        }

        // 4. Filter coefficient sets (§10.12) & Probability tables (§10.13)
        readTable(
            br = br,
            count = fsetsCount,
            lengths = fsetsLength,
            coeffs = fsetsCoeff,
            predCoeffs = FSETS_PRED_COEFF,
            lengthBits = 7,
            coeffBits = 9,
            isSigned = true,
            offset = 0,
        )
        readTable(
            br = br,
            count = probsCount,
            lengths = probsLength,
            coeffs = probsCoeff,
            predCoeffs = PROBS_PRED_COEFF,
            lengthBits = 6,
            coeffBits = 7,
            isSigned = false,
            offset = 1,
        )

        // 5. Build 16x256 LUTs for each filter set
        buildFilterLuts()

        // 6. Arithmetic-coded residual stream (§10.11)
        val initBit = br.readBit()
        require(initBit == 0) { "Invalid DST arithmetic coder init bit." }
        acA = 4095
        acC = br.readBits(12)

        // Reset 128-bit channel shift registers to 0xAA pattern per ISO spec
        val initPattern = 0xAAAAAAAAAAAAAAAAuL.toLong()
        for (ch in 0 until channels) {
            statusLo[ch] = initPattern
            statusHi[ch] = initPattern
        }
        dest.fill(0, 0, outputFrameBytes)

        // Leading DST X-bit (ISO 14496-3 §10.11)
        acGet(br, probDstXBit(fsetsCoeff[0][0]))

        val singleSegment = (0 until channels).all { fSegCount[it] == 1 && pSegCount[it] == 1 }
        if (singleSegment) {
            decodeSingleSegmentLoop(br, dest)
        } else {
            decodeMultiSegmentLoop(br, dest)
        }
        return outputFrameBytes
    }

    private fun decodeSingleSegmentLoop(br: BitReader, dest: ByteArray) {
        val felemByCh = IntArray(channels) { fSegNr[it][0] }
        val pelemByCh = IntArray(channels) { pSegNr[it][0] }
        val fLenByCh = IntArray(channels) { fsetsLength[felemByCh[it]] }
        val pLenByCh = IntArray(channels) { probsLength[pelemByCh[it]] }

        var i = 0
        while (i < samplesPerChannelPerFrame) {
            val byteBase = (i ushr 3) * channels
            val bitShift = 7 - (i and 7)
            var ch = 0
            while (ch < channels) {
                val predict = evalFilter16(filterLut[felemByCh[ch]], statusLo[ch], statusHi[ch])
                val prob = if (!halfProb[ch] || i >= fLenByCh[ch]) {
                    val idx = minOf(abs(predict) ushr 3, pLenByCh[ch] - 1)
                    probsCoeff[pelemByCh[ch]][idx]
                } else {
                    128
                }
                val residual = acGet(br, prob)
                val v = ((predict shr 15) xor residual) and 1
                if (v != 0) {
                    dest[byteBase + ch] = (dest[byteBase + ch].toInt() or (1 shl bitShift)).toByte()
                }
                val lo = statusLo[ch]
                statusHi[ch] = (statusHi[ch] shl 1) or (lo ushr 63)
                statusLo[ch] = (lo shl 1) or v.toLong()
                ch++
            }
            i++
        }
    }

    private fun decodeMultiSegmentLoop(br: BitReader, dest: ByteArray) {
        val fIdx = IntArray(channels)
        val fRem = IntArray(channels) { fSegLen[it][0] }
        val pIdx = IntArray(channels)
        val pRem = IntArray(channels) { pSegLen[it][0] }

        var i = 0
        while (i < samplesPerChannelPerFrame) {
            val byteBase = (i ushr 3) * channels
            val bitShift = 7 - (i and 7)
            var ch = 0
            while (ch < channels) {
                if (fRem[ch] <= 0 && fIdx[ch] + 1 < fSegCount[ch]) {
                    fIdx[ch]++
                    fRem[ch] = fSegLen[ch][fIdx[ch]]
                }
                if (pRem[ch] <= 0 && pIdx[ch] + 1 < pSegCount[ch]) {
                    pIdx[ch]++
                    pRem[ch] = pSegLen[ch][pIdx[ch]]
                }
                val felem = fSegNr[ch][fIdx[ch]]
                val pelem = pSegNr[ch][pIdx[ch]]
                val predict = evalFilter16(filterLut[felem], statusLo[ch], statusHi[ch])
                val prob = if (!halfProb[ch] || i >= fsetsLength[felem]) {
                    val idx = minOf(abs(predict) ushr 3, probsLength[pelem] - 1)
                    probsCoeff[pelem][idx]
                } else {
                    128
                }
                val residual = acGet(br, prob)
                val v = ((predict shr 15) xor residual) and 1
                if (v != 0) {
                    dest[byteBase + ch] = (dest[byteBase + ch].toInt() or (1 shl bitShift)).toByte()
                }
                val lo = statusLo[ch]
                statusHi[ch] = (statusHi[ch] shl 1) or (lo ushr 63)
                statusLo[ch] = (lo shl 1) or v.toLong()
                fRem[ch]--
                pRem[ch]--
                ch++
            }
            i++
        }
    }

    private fun evalFilter16(lut: Array<ShortArray>, lo: Long, hi: Long): Int {
        var sum = 0
        sum += lut[0][(lo and 0xFFL).toInt()].toInt()
        sum += lut[1][((lo ushr 8) and 0xFFL).toInt()].toInt()
        sum += lut[2][((lo ushr 16) and 0xFFL).toInt()].toInt()
        sum += lut[3][((lo ushr 24) and 0xFFL).toInt()].toInt()
        sum += lut[4][((lo ushr 32) and 0xFFL).toInt()].toInt()
        sum += lut[5][((lo ushr 40) and 0xFFL).toInt()].toInt()
        sum += lut[6][((lo ushr 48) and 0xFFL).toInt()].toInt()
        sum += lut[7][((lo ushr 56) and 0xFFL).toInt()].toInt()
        sum += lut[8][(hi and 0xFFL).toInt()].toInt()
        sum += lut[9][((hi ushr 8) and 0xFFL).toInt()].toInt()
        sum += lut[10][((hi ushr 16) and 0xFFL).toInt()].toInt()
        sum += lut[11][((hi ushr 24) and 0xFFL).toInt()].toInt()
        sum += lut[12][((hi ushr 32) and 0xFFL).toInt()].toInt()
        sum += lut[13][((hi ushr 40) and 0xFFL).toInt()].toInt()
        sum += lut[14][((hi ushr 48) and 0xFFL).toInt()].toInt()
        sum += lut[15][((hi ushr 56) and 0xFFL).toInt()].toInt()
        // Sign-extend to 16-bit signed integer matching ISO 14496-3 int16_t arithmetic
        return sum.toShort().toInt()
    }

    private fun readSegmentation(
        br: BitReader,
        segCounts: IntArray,
        segLens: Array<IntArray>,
        sameSegmentation: Boolean,
    ) {
        val sameForAll = br.readBit() == 1
        var resolution = 0
        var resolutionRead = false
        val chLimit = if (sameForAll) 1 else channels
        for (ch in 0 until chLimit) {
            var seg = 0
            var remaining = samplesPerChannelPerFrame
            while (seg < MAX_SEGMENTS) {
                val endOfChannel = br.readBit() == 1
                if (endOfChannel) {
                    require(remaining > 0) { "Empty trailing DST segment." }
                    segLens[ch][seg] = remaining
                    remaining = 0
                    seg++
                    break
                }
                if (!resolutionRead) {
                    resolution = br.readBits(3) + 1
                    resolutionRead = true
                }
                val maxBits = bitWidth((remaining / resolution).coerceAtLeast(1))
                val lenUnits = br.readBits(maxBits)
                val segSamples = lenUnits * resolution
                require(segSamples in 1..remaining) { "Invalid DST segment length." }
                segLens[ch][seg] = segSamples
                remaining -= segSamples
                seg++
            }
            require(seg in 1..MAX_SEGMENTS) { "Invalid DST segment count." }
            if (remaining > 0) {
                segLens[ch][seg - 1] += remaining
            }
            segCounts[ch] = seg
        }
        if (sameForAll) {
            for (ch in 1 until channels) {
                segCounts[ch] = segCounts[0]
                System.arraycopy(segLens[0], 0, segLens[ch], 0, segCounts[0])
            }
        }
    }

    private fun readMapping(
        br: BitReader,
        segCounts: IntArray,
        segNr: Array<IntArray>,
    ): Int {
        var elements = 1
        val sameForAll = br.readBit() == 1
        if (sameForAll) {
            for (ch in 0 until channels) {
                for (s in 0 until segCounts[ch]) segNr[ch][s] = 0
            }
            return 1
        }
        var first = true
        for (ch in 0 until channels) {
            for (s in 0 until segCounts[ch]) {
                if (first) {
                    segNr[ch][s] = 0
                    first = false
                } else {
                    val bits = bitWidth(elements)
                    val idx = br.readBits(bits)
                    require(idx <= elements) { "Invalid DST mapping index $idx > $elements." }
                    if (idx == elements) {
                        elements++
                        require(elements <= MAX_ELEMENTS) { "Too many DST table elements ($elements)." }
                    }
                    segNr[ch][s] = idx
                }
            }
        }
        return elements
    }

    private fun readTable(
        br: BitReader,
        count: Int,
        lengths: IntArray,
        coeffs: Array<IntArray>,
        predCoeffs: Array<IntArray>,
        lengthBits: Int,
        coeffBits: Int,
        isSigned: Boolean,
        offset: Int,
    ) {
        for (i in 0 until count) {
            val len = br.readBits(lengthBits) + 1
            require(len in 1..128) { "Invalid DST table length: $len" }
            lengths[i] = len
            val coded = br.readBit() == 1
            if (!coded) {
                readUncodedCoeffs(br, coeffs[i], len, coeffBits, isSigned, offset)
            } else {
                val method = br.readBits(2)
                require(method in 0..2) { "Invalid DST table coding method: $method" }
                val order = method + 1
                readUncodedCoeffs(br, coeffs[i], minOf(order, len), coeffBits, isSigned, offset)
                val lsbSize = br.readBits(3)
                for (j in order until len) {
                    var x = 0
                    for (k in 0 until order) {
                        x += predCoeffs[method][k] * coeffs[i][j - k - 1]
                    }
                    var c = readSignedGolombDst(br, lsbSize)
                    c = if (x >= 0) c - (x + 4) / 8 else c + (-x + 3) / 8
                    if (!isSigned) {
                        require(c in offset until (offset + (1 shl coeffBits))) {
                            "DST probability out of range: $c"
                        }
                    }
                    coeffs[i][j] = c
                }
            }
        }
    }

    private fun readUncodedCoeffs(
        br: BitReader,
        dest: IntArray,
        count: Int,
        bits: Int,
        isSigned: Boolean,
        offset: Int,
    ) {
        for (i in 0 until count) {
            dest[i] = (if (isSigned) br.readSignedBits(bits) else br.readBits(bits)) + offset
        }
    }

    private fun readSignedGolombDst(br: BitReader, k: Int): Int {
        var prefix = 0
        while (br.readBit() == 0) {
            prefix++
            require(prefix < 256) { "Runaway DST Rice/Golomb prefix." }
        }
        val suffix = if (k > 0) br.readBits(k) else 0
        var v = (prefix shl k) or suffix
        if (v != 0 && br.readBit() == 1) v = -v
        return v
    }

    private fun buildFilterLuts() {
        for (i in 0 until fsetsCount) {
            val length = fsetsLength[i]
            val cArr = fsetsCoeff[i]
            val lut = filterLut[i]
            for (j in 0 until 16) {
                val total = (length - j * 8).coerceIn(0, 8)
                val row = lut[j]
                if (total == 0) {
                    row.fill(0)
                    continue
                }
                for (k in 0 until 256) {
                    var v = 0
                    for (l in 0 until total) {
                        val bitSign = (((k ushr l) and 1) shl 1) - 1
                        v += bitSign * cArr[j * 8 + l]
                    }
                    require(v in Short.MIN_VALUE..Short.MAX_VALUE) { "DST filter LUT overflow: $v" }
                    row[k] = v.toShort()
                }
            }
        }
    }

    private fun acGet(br: BitReader, prob: Int): Int {
        val k = (acA ushr 8) or ((acA ushr 7) and 1)
        val q = k * prob
        val aMinusQ = acA - q
        val e = if (acC < aMinusQ) 1 else 0
        if (e != 0) {
            acA = aMinusQ
        } else {
            acA = q
            acC -= aMinusQ
        }
        if (acA < 2048) {
            val n = 11 - floorLog2(acA.coerceAtLeast(1))
            acA = acA shl n
            acC = (acC shl n) or br.readBits(n)
        }
        return e
    }

    private fun probDstXBit(c: Int): Int = ((Integer.reverse(c and 0x7F) ushr 24) ushr 1) + 1

    private fun floorLog2(v: Int): Int = 31 - Integer.numberOfLeadingZeros(v)
    private fun bitWidth(v: Int): Int = if (v <= 0) 1 else (32 - Integer.numberOfLeadingZeros(v))

    private class BitReader(
        private val data: ByteArray,
        private val baseOffset: Int,
        private val lengthBytes: Int,
    ) {
        private var bitPos = 0
        private val totalBits = lengthBytes * 8

        fun readBit(): Int {
            if (bitPos >= totalBits) return 0
            val byteIdx = baseOffset + (bitPos ushr 3)
            val shift = 7 - (bitPos and 7)
            bitPos++
            return (data[byteIdx].toInt() ushr shift) and 1
        }

        fun readBits(count: Int): Int {
            var acc = 0
            var n = count
            while (n > 0) {
                acc = (acc shl 1) or readBit()
                n--
            }
            return acc
        }

        fun readSignedBits(count: Int): Int {
            val raw = readBits(count)
            val signBit = 1 shl (count - 1)
            return if ((raw and signBit) != 0) raw - (signBit shl 1) else raw
        }
    }

    companion object {
        private const val MAX_CHANNELS = 6
        private const val MAX_ELEMENTS = 2 * MAX_CHANNELS
        private const val MAX_SEGMENTS = 8

        // ISO/IEC 14496-3 Subpart 10 Table 10.9 & Table 10.10
        private val FSETS_PRED_COEFF = arrayOf(
            intArrayOf(-8),
            intArrayOf(-16, 8),
            intArrayOf(-9, -5, 6),
        )
        private val PROBS_PRED_COEFF = arrayOf(
            intArrayOf(-8),
            intArrayOf(-16, 8),
            intArrayOf(-24, 24, -8),
        )
    }
}
