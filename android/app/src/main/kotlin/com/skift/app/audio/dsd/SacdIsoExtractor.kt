package com.skift.app.audio.dsd

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.ParserException
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.UnstableApi
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.SeekPoint
import androidx.media3.extractor.TrackOutput
import com.skift.app.audio.bitperfect.BitPerfectOutput
import com.skift.app.audio.bitperfect.BitPerfectSettings
import java.io.ByteArrayOutputStream
import java.io.EOFException
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Media3 [Extractor] for Scarletbook SACD `.iso` disc images (2048-byte ISO or
 * 2064-byte raw sectors).
 *
 * Streams the 2-channel Stereo Area (`TWOCHTOC`), supporting both plain DSD
 * sectors and DST-compressed sectors (decoded via [DstDecoder]), outputting
 * either raw interleaved MSB-first DSD (`audio/x-skift-dsd`) straight to a
 * Direct USB Native DSD / DoP DAC or 176.4 kHz Float32 PCM via [DsdBlockDecoder].
 */
@OptIn(UnstableApi::class)
class SacdIsoExtractor(
    private val preferRawDsd: (bitRate: Int, channels: Int) -> Boolean = { bitRate, channels ->
        BitPerfectOutput.canStreamRawDsd(bitRate, channels)
    },
) : Extractor {
    private enum class State { MASTER_TOC, AREA_TOC, AUDIO }

    private var state = State.MASTER_TOC
    private lateinit var output: ExtractorOutput
    private var track: TrackOutput? = null

    private var layout = SacdIsoParser.SectorLayout(SacdIsoParser.SECTOR_2048, 0)
    private var masterToc: SacdIsoParser.MasterToc? = null
    private var areaInfo: SacdIsoParser.StereoAreaInfo? = null
    private var format: DsdFormat? = null
    private var rawPassthrough = false
    private var pcmDecoder: DsdBlockDecoder? = null
    private var dstDecoder: DstDecoder? = null

    private var currentLba = 0L
    private var endLba = 0L
    private var startLba = 0L
    private var emittedDsdByteFrames = 0L
    private val dstAccumulator = ByteArrayOutputStream(65536)
    private var dstOutputBuf = ByteArray(0)

    private val sectorBuf = ByteArray(SacdIsoParser.SECTOR_2064)
    private val pcm = FloatArray(4160)
    private val pcmBytes = ByteArray(16640)
    private val pcmBuffer = ByteBuffer.wrap(pcmBytes).order(ByteOrder.LITTLE_ENDIAN)
    private val packet = ParsableByteArray(pcmBytes)

    override fun sniff(input: ExtractorInput): Boolean {
        val len = input.length
        val off2048 = SacdIsoParser.MASTER_TOC_LBA.toLong() * SacdIsoParser.SECTOR_2048
        // Live / unbounded streams have LENGTH_UNSET and can never be seekable SACD ISOs;
        // skipping immediately avoids blocking >1 MiB of real-time audio inside sniff().
        if (len == C.LENGTH_UNSET.toLong() || len < off2048 + 8) return false
        return try {
            if (peekMagicAt(input, off2048)) {
                layout = SacdIsoParser.SectorLayout(SacdIsoParser.SECTOR_2048, 0)
                return true
            }
            val off2064 = SacdIsoParser.MASTER_TOC_LBA.toLong() * SacdIsoParser.SECTOR_2064 +
                SacdIsoParser.RAW_HEADER_OFFSET
            if (len >= off2064 + 8 && peekMagicAt(input, off2064)) {
                layout = SacdIsoParser.SectorLayout(SacdIsoParser.SECTOR_2064, SacdIsoParser.RAW_HEADER_OFFSET)
                return true
            }
            false
        } catch (_: Throwable) {
            false
        } finally {
            input.resetPeekPosition()
        }
    }

    private fun peekMagicAt(input: ExtractorInput, fileOffset: Long): Boolean {
        input.resetPeekPosition()
        if (fileOffset > Int.MAX_VALUE) return false
        if (!input.advancePeekPosition(fileOffset.toInt(), true)) return false
        val magic = ByteArray(8)
        if (!input.peekFully(magic, 0, 8, true)) return false
        return SacdIsoParser.isMasterTocMagic(magic, 0)
    }

    override fun init(output: ExtractorOutput) {
        this.output = output
    }

    override fun release() {
        pcmDecoder?.close()
        pcmDecoder = null
        dstDecoder = null
    }

    override fun seek(position: Long, timeUs: Long) {
        val info = areaInfo ?: return
        val totalUs = info.durationUs.coerceAtLeast(1L)
        val clampedUs = timeUs.coerceIn(0L, totalUs)
        val totalSectors = (endLba - startLba + 1L).coerceAtLeast(1L)
        val targetLba = startLba + ((clampedUs * totalSectors) / totalUs).coerceIn(0L, totalSectors - 1L)
        currentLba = targetLba
        dstAccumulator.reset()

        val fmt = format ?: return
        val byteFrameRate = fmt.bitRate / 8L
        emittedDsdByteFrames = (clampedUs * byteFrameRate) / 1_000_000L
        if (!rawPassthrough) {
            val pcmFrame = fmt.seekFrame(clampedUs)
            pcmDecoder?.reset(0L, pcmFrame)
        }
    }

    override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int = try {
        when (state) {
            State.MASTER_TOC -> readMasterToc(input, seekPosition)
            State.AREA_TOC -> readAreaToc(input, seekPosition)
            State.AUDIO -> readAudioSector(input, seekPosition)
        }
    } catch (failure: IllegalArgumentException) {
        throw ParserException.createForMalformedContainer(failure.message ?: "Invalid SACD ISO.", failure)
    } catch (failure: EOFException) {
        Extractor.RESULT_END_OF_INPUT
    }

    private fun readMasterToc(input: ExtractorInput, seekPosition: PositionHolder): Int {
        val targetOffset = layout.fileOffsetForLba(SacdIsoParser.MASTER_TOC_LBA.toLong())
        if (input.position != targetOffset) {
            seekPosition.position = targetOffset
            return Extractor.RESULT_SEEK
        }
        val payload = ByteArray(SacdIsoParser.SECTOR_2048)
        input.readFully(payload, 0, SacdIsoParser.SECTOR_2048)
        if (!SacdIsoParser.isMasterTocMagic(payload)) {
            // Retry 2064-byte raw layout if sniff() wasn't invoked before read()
            layout = SacdIsoParser.SectorLayout(SacdIsoParser.SECTOR_2064, SacdIsoParser.RAW_HEADER_OFFSET)
            seekPosition.position = layout.fileOffsetForLba(SacdIsoParser.MASTER_TOC_LBA.toLong())
            return Extractor.RESULT_SEEK
        }
        masterToc = SacdIsoParser.parseMasterToc(payload)
        state = State.AREA_TOC
        return Extractor.RESULT_CONTINUE
    }

    private fun readAreaToc(input: ExtractorInput, seekPosition: PositionHolder): Int {
        val master = requireNotNull(masterToc)
        val tocOffset = layout.fileOffsetForLba(master.twoChannelTocLba)
        if (input.position != tocOffset) {
            seekPosition.position = tocOffset
            return Extractor.RESULT_SEEK
        }
        val count = master.twoChannelTocSectors.coerceIn(1, 32)
        val combined = ByteArray(count * SacdIsoParser.SECTOR_2048)
        for (i in 0 until count) {
            input.readFully(combined, i * SacdIsoParser.SECTOR_2048, SacdIsoParser.SECTOR_2048)
            val skipTail = layout.sectorBytes - SacdIsoParser.SECTOR_2048
            if (skipTail > 0 && i + 1 < count) {
                input.skipFully(skipTail)
            }
        }
        val info = SacdIsoParser.parseStereoAreaToc(layout, master, combined)
        areaInfo = info
        startLba = info.trackAreaStartLba
        endLba = info.trackAreaEndLba
        currentLba = startLba

        val totalSamples = (info.totalFrames75 * (info.sampleRateHz / SacdIsoParser.SACD_FRAME_RATE)).coerceAtLeast(8L)
        val estimatedDataBytes = (totalSamples / 8L) * info.channels
        val fmt = DsdFormat(
            container = DsdContainer.DFF,
            bitRate = info.sampleRateHz,
            channels = info.channels,
            sampleCount = totalSamples,
            dataOffset = layout.fileOffsetForLba(startLba),
            dataBytes = estimatedDataBytes.coerceAtLeast(info.channels.toLong()),
            leastSignificantBitFirst = false,
        )
        format = fmt
        rawPassthrough = preferRawDsd(fmt.bitRate, fmt.channels)
        if (info.isDst) {
            val dd = DstDecoder(fmt.bitRate, fmt.channels)
            dstDecoder = dd
            dstOutputBuf = ByteArray(dd.outputFrameBytes)
        }
        if (!rawPassthrough) {
            pcmDecoder = DsdBlockDecoder(
                format = fmt,
                cutoffHz = BitPerfectSettings.dsdPcmCutoffHz.value,
                gainDb = BitPerfectSettings.dsdPcmGainDb.value,
            )
        }

        val trackOut = output.track(0, C.TRACK_TYPE_AUDIO)
        track = trackOut
        val mediaFormat = if (rawPassthrough) {
            Format.Builder()
                .setSampleMimeType(DsdFormat.RAW_DSD_MIME)
                .setContainerMimeType("audio/x-sacd-iso")
                .setCodecs("dsd${fmt.bitRate / 44_100}")
                .setChannelCount(fmt.channels)
                .setSampleRate(fmt.bitRate / 8)
                .setAverageBitrate(fmt.bitRate * fmt.channels)
                .setPeakBitrate(fmt.bitRate * fmt.channels)
                .build()
        } else {
            Format.Builder()
                .setSampleMimeType(MimeTypes.AUDIO_RAW)
                .setContainerMimeType("audio/x-sacd-iso")
                .setChannelCount(fmt.channels)
                .setSampleRate(fmt.pcmRate)
                .setPcmEncoding(C.ENCODING_PCM_FLOAT)
                .setAverageBitrate(fmt.bitRate * fmt.channels)
                .setPeakBitrate(fmt.bitRate * fmt.channels)
                .build()
        }
        trackOut.format(mediaFormat)
        output.endTracks()
        output.seekMap(object : SeekMap {
            override fun isSeekable(): Boolean = true
            override fun getDurationUs(): Long = info.durationUs
            override fun getSeekPoints(timeUs: Long): SeekMap.SeekPoints {
                val totalUs = info.durationUs.coerceAtLeast(1L)
                val clamped = timeUs.coerceIn(0L, totalUs)
                val sectors = (endLba - startLba + 1L).coerceAtLeast(1L)
                val lba = startLba + ((clamped * sectors) / totalUs).coerceIn(0L, sectors - 1L)
                return SeekMap.SeekPoints(SeekPoint(clamped, layout.fileOffsetForLba(lba)))
            }
        })
        state = State.AUDIO
        return Extractor.RESULT_CONTINUE
    }

    private fun readAudioSector(input: ExtractorInput, seekPosition: PositionHolder): Int {
        val info = requireNotNull(areaInfo)
        val fmt = requireNotNull(format)
        if (currentLba > endLba) {
            flushPendingDstFrame(fmt)
            if (!rawPassthrough) {
                drainPcmTail(fmt)
            }
            return Extractor.RESULT_END_OF_INPUT
        }
        val expectedOffset = layout.fileOffsetForLba(currentLba)
        if (input.position != expectedOffset) {
            seekPosition.position = expectedOffset
            return Extractor.RESULT_SEEK
        }
        val ok = input.readFully(sectorBuf, 0, SacdIsoParser.SECTOR_2048, true)
        if (!ok) {
            flushPendingDstFrame(fmt)
            return Extractor.RESULT_END_OF_INPUT
        }
        val tailSkip = layout.sectorBytes - SacdIsoParser.SECTOR_2048
        if (tailSkip > 0) {
            runCatching { input.skipFully(tailSkip) }
        }
        currentLba++

        val slices = SacdIsoParser.parseAudioSectorPackets(sectorBuf, 0)
        for (slice in slices) {
            if (info.isDst || slice.isDstPacket) {
                if (dstDecoder == null) {
                    val dd = DstDecoder(fmt.bitRate, fmt.channels)
                    dstDecoder = dd
                    dstOutputBuf = ByteArray(dd.outputFrameBytes)
                }
                if (slice.frameStart && dstAccumulator.size() > 0) {
                    flushPendingDstFrame(fmt)
                }
                if (dstAccumulator.size() + slice.lengthBytes > MAX_DST_PACKET_BYTES) {
                    dstAccumulator.reset()
                }
                dstAccumulator.write(sectorBuf, slice.offsetInSector, slice.lengthBytes)
            } else {
                emitRawDsdBytes(fmt, sectorBuf, slice.offsetInSector, slice.lengthBytes)
            }
        }
        return Extractor.RESULT_CONTINUE
    }

    private fun flushPendingDstFrame(fmt: DsdFormat) {
        val dd = dstDecoder ?: return
        if (dstAccumulator.size() <= 0) return
        val compressed = dstAccumulator.toByteArray()
        dstAccumulator.reset()
        val decodedLen = runCatching {
            dd.decodeFrame(compressed, 0, compressed.size, dstOutputBuf)
        }.getOrDefault(0)
        if (decodedLen > 0) {
            emitRawDsdBytes(fmt, dstOutputBuf, 0, decodedLen)
        }
    }

    private fun emitRawDsdBytes(fmt: DsdFormat, bytes: ByteArray, offset: Int, length: Int) {
        val aligned = (length / fmt.channels) * fmt.channels
        if (aligned <= 0) return
        val trackOut = track ?: return

        if (rawPassthrough) {
            val byteFrameRate = fmt.bitRate / 8L
            val timeUs = (emittedDsdByteFrames * 1_000_000L) / byteFrameRate
            val slice = if (offset == 0) bytes else bytes.copyOfRange(offset, offset + aligned)
            trackOut.sampleData(ParsableByteArray(slice, aligned), aligned)
            trackOut.sampleMetadata(timeUs, C.BUFFER_FLAG_KEY_FRAME, aligned, 0, null)
            emittedDsdByteFrames += aligned / fmt.channels
        } else {
            val dec = pcmDecoder ?: return
            val slice = if (offset == 0 && aligned == bytes.size) bytes else bytes.copyOfRange(offset, offset + aligned)
            val block = DsdRawBlock(
                bytes = slice,
                size = aligned,
                firstSample = emittedDsdByteFrames * 8L,
                sampleCount = (aligned / fmt.channels).toLong() * 8L,
            )
            emittedDsdByteFrames += aligned / fmt.channels
            val firstFrame = dec.outputFrame
            val count = dec.decode(block, pcm)
            emitPcmFrames(fmt, firstFrame, count)
        }
    }

    private fun drainPcmTail(fmt: DsdFormat) {
        val dec = pcmDecoder ?: return
        while (!dec.ended) {
            val firstFrame = dec.outputFrame
            val count = dec.decode(null, pcm)
            if (count <= 0) break
            emitPcmFrames(fmt, firstFrame, count)
        }
    }

    private fun emitPcmFrames(fmt: DsdFormat, firstFrame: Long, frames: Int) {
        if (frames <= 0) return
        val trackOut = track ?: return
        val samples = frames * fmt.channels
        val size = samples * 4
        pcmBuffer.clear()
        for (i in 0 until samples) pcmBuffer.putFloat(pcm[i])
        packet.reset(pcmBytes, size)
        trackOut.sampleData(packet, size)
        trackOut.sampleMetadata(
            firstFrame * 1_000_000L / fmt.pcmRate,
            C.BUFFER_FLAG_KEY_FRAME,
            size,
            0,
            null,
        )
    }

    companion object {
        private const val MAX_DST_PACKET_BYTES = 256 * 1024
    }
}
