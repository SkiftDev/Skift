/*
 * Includes material from BitChord and ReChord.
 * Upstream projects are distributed under GNU GPL version 3.
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.dsd

import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.Metadata
import androidx.media3.common.MimeTypes
import androidx.media3.common.ParserException
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.UnstableApi
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.SeekPoint
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.metadata.id3.Id3Decoder
import androidx.media3.extractor.metadata.id3.TextInformationFrame
import com.skift.app.audio.bitperfect.BitPerfectOutput
import com.skift.app.audio.bitperfect.BitPerfectSettings
import java.io.EOFException
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Wraps Media3's [ExtractorsFactory] with [DsdExtractor] ahead of stock
 * extractors so `.dsf` and `.dff` files sniff and play via Native DSD / DoP
 * (when the connected USB DAC supports it) or 176.4 kHz FIR-decimated PCM.
 */
@OptIn(UnstableApi::class)
class DsdExtractorsFactory(
    private val delegate: ExtractorsFactory = DefaultExtractorsFactory(),
) : ExtractorsFactory {
    override fun createExtractors(): Array<Extractor> {
        val stock = delegate.createExtractors()
        return Array(stock.size + 2) { index ->
            when {
                index == 0 -> DsdExtractor()
                index <= stock.size -> stock[index - 1]
                else -> SacdIsoExtractor()
            }
        }
    }

    override fun createExtractors(
        uri: Uri,
        responseHeaders: Map<String, List<String>>,
    ): Array<Extractor> {
        val stock = delegate.createExtractors(uri, responseHeaders)
        val scheme = uri.scheme?.lowercase().orEmpty()
        val path = uri.path?.lowercase().orEmpty()
        val isHttp = scheme == "http" || scheme == "https"

        if (path.endsWith(".iso")) {
            return Array(stock.size + 1) { index ->
                if (index == 0) SacdIsoExtractor() else stock[index - 1]
            }
        }
        if (path.endsWith(".dsf") || path.endsWith(".dff")) {
            return Array(stock.size + 1) { index ->
                if (index == 0) DsdExtractor() else stock[index - 1]
            }
        }

        if (isHttp) {
            val hasIcyHeader = responseHeaders.keys.any {
                it.startsWith("icy-", ignoreCase = true)
            }
            val contentType = responseHeaders.entries
                .firstOrNull { it.key.equals("content-type", ignoreCase = true) }
                ?.value
                ?.firstOrNull()
                ?.lowercase()
                .orEmpty()
            val isNonDsdStream = hasIcyHeader ||
                contentType.startsWith("audio/mpeg") ||
                contentType.startsWith("audio/aac") ||
                contentType.startsWith("audio/ogg") ||
                contentType.startsWith("application/ogg") ||
                contentType.startsWith("audio/mp4") ||
                contentType.startsWith("audio/webm") ||
                contentType.startsWith("audio/flac") ||
                contentType.startsWith("audio/wav") ||
                contentType.startsWith("audio/x-mpeg") ||
                contentType.startsWith("audio/x-scpls")
            if (isNonDsdStream) {
                return stock
            }
            // Omit SacdIsoExtractor for non-.iso HTTP streams so ExoPlayer never
            // probes >1 MiB into live radio or remote progressive streams.
            return Array(stock.size + 1) { index ->
                if (index < stock.size) stock[index] else DsdExtractor()
            }
        }

        val isKnownNonIsoLocal = path.endsWith(".mp3") ||
            path.endsWith(".m4a") ||
            path.endsWith(".aac") ||
            path.endsWith(".ogg") ||
            path.endsWith(".opus") ||
            path.endsWith(".flac") ||
            path.endsWith(".wav") ||
            path.endsWith(".wma") ||
            path.endsWith(".webm") ||
            path.endsWith(".mp4")
        if (isKnownNonIsoLocal) {
            return stock
        }

        return Array(stock.size + 2) { index ->
            when {
                index == 0 -> DsdExtractor()
                index <= stock.size -> stock[index - 1]
                else -> SacdIsoExtractor()
            }
        }
    }
}

/**
 * DSF and uncompressed DFF extractor supporting raw interleaved MSB-first DSD
 * passthrough (`audio/x-skift-dsd`) to Direct USB DACs and 176.4 kHz Float32
 * PCM FIR decimation fallback ().
 */
@OptIn(UnstableApi::class)
class DsdExtractor(
    private val preferRawDsd: (bitRate: Int, channels: Int) -> Boolean = { bitRate, channels ->
        BitPerfectOutput.canStreamRawDsd(bitRate, channels)
    },
) : Extractor {
    private enum class State { HEADER, DFF_CHUNKS, DSF_METADATA, AUDIO }

    private var state = State.HEADER
    private lateinit var output: ExtractorOutput
    private var track: TrackOutput? = null
    private var format: DsdFormat? = null
    private var rawPassthrough = false
    private var decoder: DsdBlockDecoder? = null
    private var rawSource: DsdRawSource? = null
    private var dstCompressed = false
    private var dstDecoder: DstDecoder? = null
    private var dstChunkEnd = 0L
    private var dstFrameCount = 0L
    private var dstFrameRate = 75
    private var dstCursor = 0L
    private var dstFramesRead = 0L
    private var dstOutBuf = ByteArray(0)
    private var fileEnd = 0L
    private var scanPosition = 0L
    private var metadataOffset = 0L
    private var chunks = 0
    private var versionSeen = false
    private var properties: DsdHeaders.DffProperties? = null
    private var dffDataOffset = -1L
    private var dffDataBytes = 0L
    private val metadata = ArrayList<Metadata.Entry>()
    private val cache = ByteArray(8192)
    private val pcm = FloatArray(4160)
    private val pcmBytes = ByteArray(16640)
    private val pcmBuffer = ByteBuffer.wrap(pcmBytes).order(ByteOrder.LITTLE_ENDIAN)
    private val packet = ParsableByteArray(pcmBytes)

    override fun sniff(input: ExtractorInput): Boolean {
        val bytes = ByteArray(4)
        return try {
            input.peekFully(bytes, 0, 4, true) &&
                (bytes.contentEquals("DSD ".toByteArray()) || bytes.contentEquals("FRM8".toByteArray()))
        } catch (_: EOFException) {
            false
        } finally {
            input.resetPeekPosition()
        }
    }

    override fun init(output: ExtractorOutput) {
        this.output = output
    }

    override fun release() {
        decoder?.close()
        decoder = null
        dstDecoder = null
    }

    override fun seek(position: Long, timeUs: Long) {
        val f = format ?: return
        if (dstCompressed) {
            val targetFrame = if (timeUs > 0 && timeUs >= f.durationUs) {
                dstFrameCount
            } else {
                (timeUs.coerceAtLeast(0L) * dstFrameRate / 1_000_000L).coerceAtMost(dstFrameCount)
            }
            // Linear DST frame seek starts cleanly at DST chunk start (exact for frame 0, approximate restart otherwise)
            dstCursor = dffDataOffset
            dstFramesRead = 0L
            if (!rawPassthrough) {
                decoder?.reset(0L, if (targetFrame == 0L) 0L else f.seekFrame(timeUs))
            }
            return
        }
        if (rawPassthrough) {
            val byteFrameRate = f.bitRate / 8L
            val targetByte = if (timeUs > 0 && timeUs >= f.durationUs) {
                f.bytesPerChannel
            } else {
                (timeUs.coerceAtLeast(0) * byteFrameRate / 1_000_000L).coerceAtMost(f.bytesPerChannel)
            }
            val alignedByte = if (f.container == DsdContainer.DSF) {
                (targetByte / f.blockBytes) * f.blockBytes
            } else {
                targetByte
            }
            rawSource?.seek(alignedByte)
            return
        }
        val frame = f.seekFrame(timeUs)
        val requestedByte = f.prerollByte(frame)
        decoder?.reset(requestedByte, frame)
        rawSource?.seek(requestedByte)
    }

    override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int = try {
        when (state) {
            State.HEADER -> readHeader(input)
            State.DFF_CHUNKS -> readDffChunk(input, seekPosition)
            State.DSF_METADATA -> readDsfMetadata(input, seekPosition)
            State.AUDIO -> readAudio(input, seekPosition)
        }
    } catch (failure: IllegalArgumentException) {
        throw ParserException.createForMalformedContainer(failure.message ?: "Invalid DSD file.", failure)
    } catch (failure: EOFException) {
        throw ParserException.createForMalformedContainer("Truncated DSD file.", failure)
    } catch (failure: UnsupportedOperationException) {
        throw ParserException.createForUnsupportedContainerFeature(failure.message ?: "Unsupported DSD format.")
    }

    private fun readHeader(input: ExtractorInput): Int {
        require(input.position == 0L) { "Missing DSD header." }
        val first = bytes(input, 12)
        val id = String(first, 0, 4, Charsets.US_ASCII)
        if (id == "DSD ") {
            require(long(first, 4, true) == 28L) { "Invalid DSF header." }
            val header = bytes(input, 16)
            fileEnd = long(header, 0, true)
            metadataOffset = long(header, 8, true)
            checkLength(input)
            val fmt = bytes(input, 12)
            require(String(fmt, 0, 4, Charsets.US_ASCII) == "fmt ") { "Missing DSF format." }
            val size = long(fmt, 4, true)
            require(size in 52..4096) { "Invalid DSF format size." }
            val body = bytes(input, size.toInt() - 12)
            val data = bytes(input, 12)
            require(String(data, 0, 4, Charsets.US_ASCII) == "data") { "Missing DSF data." }
            val dataSize = long(data, 4, true)
            require(dataSize >= 12)
            val end = boundedEnd(input.position, dataSize - 12, fileEnd)
            require(if (metadataOffset == 0L) end == fileEnd else metadataOffset == end && metadataOffset < fileEnd) {
                "Invalid DSF metadata offset."
            }
            format = DsdHeaders.dsf(body, input.position, dataSize - 12)
            if (metadataOffset > 0) state = State.DSF_METADATA else startAudio()
        } else {
            require(id == "FRM8") { "Unsupported DSD container." }
            val size = long(first, 4, false)
            require(size >= 4 && size <= Long.MAX_VALUE - 12)
            fileEnd = size + 12
            checkLength(input)
            require(String(bytes(input, 4), Charsets.US_ASCII) == "DSD ") { "Unsupported DFF form." }
            scanPosition = input.position
            state = State.DFF_CHUNKS
        }
        return Extractor.RESULT_CONTINUE
    }

    private fun readDffChunk(input: ExtractorInput, seek: PositionHolder): Int {
        if (scanPosition == fileEnd) {
            val p = requireNotNull(properties) { "Missing DFF properties." }
            require(versionSeen && dffDataOffset >= 0 && dffDataBytes > 0) { "Missing DFF data." }
            if (p.dst) {
                dstCompressed = true
                val dd = DstDecoder(p.rate, p.channels)
                dstDecoder = dd
                dstOutBuf = ByteArray(dd.outputFrameBytes)
                val frames = if (dstFrameCount > 0L) dstFrameCount else 1L
                val samples = frames * dd.samplesPerChannelPerFrame.toLong()
                val estDataBytes = (samples / 8L) * p.channels
                dstCursor = dffDataOffset
                dstFramesRead = 0L
                format = DsdFormat(DsdContainer.DFF, p.rate, p.channels, samples, dffDataOffset, estDataBytes.coerceAtLeast(p.channels.toLong()))
                startAudio()
                return Extractor.RESULT_CONTINUE
            }
            require(dffDataBytes % p.channels == 0L && dffDataBytes / p.channels <= Long.MAX_VALUE / 8) {
                "Misaligned DFF data."
            }
            val samples = dffDataBytes / p.channels * 8
            format = DsdFormat(DsdContainer.DFF, p.rate, p.channels, samples, dffDataOffset, dffDataBytes)
            startAudio()
            return Extractor.RESULT_CONTINUE
        }
        if (input.position != scanPosition) return reposition(seek, scanPosition)
        require(++chunks <= 4096 && fileEnd - scanPosition >= 12) { "Invalid DFF chunk count or size." }
        val header = bytes(input, 12)
        val id = String(header, 0, 4, Charsets.US_ASCII)
        val size = long(header, 4, false)
        val end = boundedEnd(input.position, size, fileEnd)
        scanPosition = boundedEnd(end, size and 1, fileEnd)
        require(versionSeen || id == "FVER") { "DFF must begin with its version." }
        when (id) {
            "FVER" -> {
                require(!versionSeen && size == 4L) { "Invalid DFF version chunk." }
                val version = ByteBuffer.wrap(bytes(input, 4)).int
                require(version ushr 24 == 1) { "Unsupported DFF version." }
                versionSeen = true
            }
            "PROP" -> {
                require(properties == null && dffDataOffset < 0 && size in 4..65_536) { "Invalid DFF properties." }
                properties = DsdHeaders.dffSoundProperties(bytes(input, size.toInt()))
            }
            "DSD " -> {
                require(properties != null && properties?.dst == false && dffDataOffset < 0) {
                    "Invalid or duplicate DFF sound data."
                }
                dffDataOffset = input.position
                dffDataBytes = size
            }
            "DST " -> {
                require(properties != null && properties?.dst == true && dffDataOffset < 0 && size >= 18L) {
                    "Invalid or duplicate DST chunk."
                }
                val subHdr = bytes(input, 12)
                require(String(subHdr, 0, 4, Charsets.US_ASCII) == "FRTE") { "DST chunk missing FRTE header." }
                val frteSize = long(subHdr, 4, false)
                require(frteSize == 6L) { "Invalid FRTE size." }
                val frteBody = ByteBuffer.wrap(bytes(input, 6)).order(ByteOrder.BIG_ENDIAN)
                dstFrameCount = frteBody.int.toLong() and 0xFFFFFFFFL
                dstFrameRate = (frteBody.short.toInt() and 0xFFFF).coerceAtLeast(1)
                dffDataOffset = input.position
                dstChunkEnd = end
                dffDataBytes = (end - dffDataOffset).coerceAtLeast(1L)
            }
            "DIIN" -> if (size <= MAX_METADATA_BYTES) readDffText(bytes(input, size.toInt()))
            "ID3 " -> if (size <= MAX_METADATA_BYTES) addId3(bytes(input, size.toInt()))
        }
        return Extractor.RESULT_CONTINUE
    }

    private fun readDsfMetadata(input: ExtractorInput, seek: PositionHolder): Int {
        if (input.position != metadataOffset) return reposition(seek, metadataOffset)
        if (fileEnd - metadataOffset >= 10) {
            val header = bytes(input, 10)
            if (String(header, 0, 3, Charsets.US_ASCII) == "ID3" && (6..9).all { header[it].toInt() and 128 == 0 }) {
                var length = 0
                for (i in 6..9) length = (length shl 7) or (header[i].toInt() and 127)
                if (length <= MAX_METADATA_BYTES - 10 && length <= fileEnd - input.position) {
                    val tag = ByteArray(length + 10)
                    header.copyInto(tag)
                    input.readFully(tag, 10, length)
                    addId3(tag)
                }
            }
        }
        startAudio()
        return Extractor.RESULT_CONTINUE
    }

    private fun addId3(bytes: ByteArray) {
        val tag = Id3Decoder().decode(bytes, bytes.size) ?: return
        for (i in 0 until tag.length()) if (metadata.size < 256) metadata.add(tag[i])
    }

    private fun readDffText(bytes: ByteArray) {
        val b = ByteBuffer.wrap(bytes)
        var count = 0
        while (b.hasRemaining()) {
            require(++count <= 1024 && b.remaining() >= 12) { "Invalid DFF metadata." }
            val id = DsdHeaders.id(b)
            val size = b.long
            require(size >= 0 && size <= b.remaining() && size + (size and 1) <= b.remaining()) {
                "Truncated DFF metadata."
            }
            val end = b.position() + size.toInt()
            if ((id == "DIAR" || id == "DITI") && size >= 4) {
                val length = b.int
                require(length >= 0 && length <= size - 4) { "Invalid DFF text size." }
                if (length <= 4096 && metadata.size < 256) {
                    val text = ByteArray(length).also(b::get).toString(Charsets.US_ASCII).trimEnd('\u0000')
                    metadata.add(TextInformationFrame(if (id == "DIAR") "TPE1" else "TIT2", null, listOf(text)))
                }
            }
            b.position(end + (size and 1).toInt())
        }
    }

    private fun startAudio() {
        val f = checkNotNull(format)
        decoder?.close()
        decoder = null
        rawPassthrough = preferRawDsd(f.bitRate, f.channels)
        if (!rawPassthrough) {
            decoder = DsdBlockDecoder(
                format = f,
                cutoffHz = BitPerfectSettings.dsdPcmCutoffHz.value,
                gainDb = BitPerfectSettings.dsdPcmGainDb.value,
            )
        }
        rawSource = if (dstCompressed) null else DsdRawSource(f)
        track = output.track(0, C.TRACK_TYPE_AUDIO).also { track ->
            val builder = Format.Builder()
                .setContainerMimeType(if (f.container == DsdContainer.DSF) "audio/x-dsf" else "audio/x-dff")
                .setCodecs("dsd${f.bitRate / 44_100}")
                .setChannelCount(f.channels)
                .setAverageBitrate(f.bitRate * f.channels)
                .setMetadata(Metadata(metadata))
            if (rawPassthrough) {
                builder
                    .setSampleMimeType(DsdFormat.RAW_DSD_MIME)
                    .setSampleRate(f.bitRate / 8)
                    .setMaxInputSize(8192)
            } else {
                builder
                    .setSampleMimeType(MimeTypes.AUDIO_RAW)
                    .setSampleRate(f.pcmRate)
                    .setPcmEncoding(C.ENCODING_PCM_FLOAT)
                    .setMaxInputSize(pcmBytes.size)
            }
            track.format(builder.build())
        }
        output.seekMap(object : SeekMap {
            override fun isSeekable() = true
            override fun getDurationUs() = f.durationUs
            override fun getSeekPoints(timeUs: Long): SeekMap.SeekPoints {
                if (rawPassthrough) {
                    val byteFrameRate = f.bitRate / 8L
                    val targetByte = if (timeUs > 0 && timeUs >= f.durationUs) {
                        f.bytesPerChannel
                    } else {
                        (timeUs.coerceAtLeast(0) * byteFrameRate / 1_000_000L).coerceAtMost(f.bytesPerChannel)
                    }
                    val alignedByte = if (f.container == DsdContainer.DSF) {
                        (targetByte / f.blockBytes) * f.blockBytes
                    } else {
                        targetByte
                    }
                    return SeekMap.SeekPoints(
                        SeekPoint(alignedByte * 1_000_000L / byteFrameRate, f.position(alignedByte)),
                    )
                }
                val frame = f.seekFrame(timeUs)
                val first = f.prerollByte(frame)
                return SeekMap.SeekPoints(SeekPoint(frame * 1_000_000L / f.pcmRate, f.position(first)))
            }
        })
        output.endTracks()
        state = State.AUDIO
    }

    private fun readAudio(input: ExtractorInput, seek: PositionHolder): Int {
        if (dstCompressed) {
            return readDstAudio(input, seek)
        }
        if (rawPassthrough) {
            val raw = checkNotNull(rawSource)
            if (raw.ended) return Extractor.RESULT_END_OF_INPUT
            if (input.position != raw.filePosition) return reposition(seek, raw.filePosition)
            val size = raw.readSize
            input.readFully(cache, 0, size)
            writeRawDsd(raw.consume(cache, size))
            return Extractor.RESULT_CONTINUE
        }
        val d = checkNotNull(decoder)
        if (d.ended) return Extractor.RESULT_END_OF_INPUT
        val raw = checkNotNull(rawSource)
        val firstFrame = d.outputFrame
        val block = if (raw.ended) {
            null
        } else {
            if (input.position != raw.filePosition) return reposition(seek, raw.filePosition)
            val size = raw.readSize
            input.readFully(cache, 0, size)
            raw.consume(cache, size)
        }
        writePcm(d.decode(block, pcm), firstFrame)
        return Extractor.RESULT_CONTINUE
    }

    private fun readDstAudio(input: ExtractorInput, seek: PositionHolder): Int {
        val f = checkNotNull(format)
        val dd = checkNotNull(dstDecoder)
        if (dstCursor + 12L > dstChunkEnd || (dstFrameCount > 0L && dstFramesRead >= dstFrameCount)) {
            if (!rawPassthrough) {
                val d = checkNotNull(decoder)
                if (!d.ended) {
                    val firstFrame = d.outputFrame
                    writePcm(d.decode(null, pcm), firstFrame)
                    return Extractor.RESULT_CONTINUE
                }
            }
            return Extractor.RESULT_END_OF_INPUT
        }
        if (input.position != dstCursor) return reposition(seek, dstCursor)
        val hdr = bytes(input, 12)
        val subId = String(hdr, 0, 4, Charsets.US_ASCII)
        val subSize = long(hdr, 4, false)
        val subEnd = boundedEnd(input.position, subSize, dstChunkEnd)
        dstCursor = boundedEnd(subEnd, subSize and 1L, dstChunkEnd)
        if (subId != "DSTF") {
            return Extractor.RESULT_CONTINUE
        }
        require(subSize in 1..(1024 * 1024)) { "Invalid DSTF frame size: $subSize" }
        val payload = bytes(input, subSize.toInt())
        val decodedBytes = dd.decodeFrame(payload, 0, payload.size, dstOutBuf)
        val firstSample = dstFramesRead * dd.samplesPerChannelPerFrame.toLong()
        dstFramesRead++
        val block = DsdRawBlock(dstOutBuf, decodedBytes, firstSample, dd.samplesPerChannelPerFrame.toLong())
        if (rawPassthrough) {
            writeRawDsd(block)
        } else {
            val d = checkNotNull(decoder)
            val firstFrame = d.outputFrame
            writePcm(d.decode(block, pcm), firstFrame)
        }
        return Extractor.RESULT_CONTINUE
    }

    private fun writeRawDsd(block: DsdRawBlock) {
        if (block.size <= 0) return
        val f = checkNotNull(format)
        packet.reset(block.bytes, block.size)
        val out = checkNotNull(track)
        out.sampleData(packet, block.size)
        val ptsUs = block.firstSample * 1_000_000L / f.bitRate
        out.sampleMetadata(ptsUs, C.BUFFER_FLAG_KEY_FRAME, block.size, 0, null)
    }

    private fun writePcm(frames: Int, firstFrame: Long) {
        if (frames <= 0) return
        val f = checkNotNull(format)
        pcmBuffer.clear()
        repeat(frames * f.channels) { pcmBuffer.putFloat(pcm[it]) }
        val size = frames * f.channels * 4
        packet.reset(pcmBytes, size)
        val out = checkNotNull(track)
        out.sampleData(packet, size)
        out.sampleMetadata(firstFrame * 1_000_000L / f.pcmRate, C.BUFFER_FLAG_KEY_FRAME, size, 0, null)
    }

    private fun checkLength(input: ExtractorInput) {
        require(fileEnd >= 16 && (input.length == C.LENGTH_UNSET.toLong() || input.length == fileEnd)) {
            "DSD file length mismatch."
        }
    }

    private fun boundedEnd(start: Long, size: Long, limit: Long): Long {
        require(size >= 0 && start <= limit && size <= limit - start) { "Truncated DSD chunk." }
        return start + size
    }

    private fun reposition(seek: PositionHolder, position: Long): Int {
        seek.position = position
        return Extractor.RESULT_SEEK
    }

    private fun bytes(input: ExtractorInput, count: Int): ByteArray =
        ByteArray(count).also { input.readFully(it, 0, count) }

    private fun long(bytes: ByteArray, offset: Int, littleEndian: Boolean): Long =
        ByteBuffer.wrap(bytes, offset, 8)
            .order(if (littleEndian) ByteOrder.LITTLE_ENDIAN else ByteOrder.BIG_ENDIAN)
            .long

    companion object {
        private const val MAX_METADATA_BYTES = 16 * 1024 * 1024L
    }
}
