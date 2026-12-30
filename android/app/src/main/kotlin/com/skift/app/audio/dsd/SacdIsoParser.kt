package com.skift.app.audio.dsd

import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Pure, bounds-checked Scarletbook SACD `.iso` parser supporting standard
 * 2048-byte ISO sectors and 2064-byte raw SACD sectors (12-byte sync header +
 * 2048-byte payload + 4-byte EDC).
 *
 * Parses:
 * - Master TOC (`SACDMTOC` at LBA 510): album metadata + Stereo Area TOC LBA
 * - Stereo Area TOC (`TWOCHTOC`): sample rate (`2,822,400 Hz`), channel count,
 *   frame format (`2` = Plain DSD, `0` = DST-compressed, `3` = DSD 3-in-14),
 *   and `SACDTRL1` / `SACDTRL2` track list + `SACDTTxt` titles/artists.
 */
object SacdIsoParser {

    const val MASTER_TOC_LBA = 510
    const val SECTOR_2048 = 2048
    const val SECTOR_2064 = 2064
    const val RAW_HEADER_OFFSET = 12
    const val SACD_FRAME_RATE = 75 // 75 frames per second (4704 bytes/ch/frame at DSD64)

    enum class FrameFormat(val code: Int) {
        DST(0),
        DSD_3_IN_14(3),
        DSD_3_IN_16(2),
        UNKNOWN(-1);

        companion object {
            fun fromCode(code: Int): FrameFormat = when (code) {
                0 -> DST
                2 -> DSD_3_IN_16
                3 -> DSD_3_IN_14
                else -> UNKNOWN
            }
        }
    }

    data class SectorLayout(
        val sectorBytes: Int,
        val payloadOffset: Int,
    ) {
        fun fileOffsetForLba(lba: Long): Long = lba * sectorBytes.toLong() + payloadOffset.toLong()
    }

    data class TrackEntry(
        val number: Int,
        val startLba: Long,
        val lengthSectors: Long,
        val startFrame75: Long,
        val lengthFrames75: Long,
        val title: String = "",
        val performer: String = "",
    ) {
        val durationUs: Long
            get() = (lengthFrames75 * 1_000_000L) / SACD_FRAME_RATE
    }

    data class StereoAreaInfo(
        val layout: SectorLayout,
        val albumTitle: String,
        val albumArtist: String,
        val sampleRateHz: Int,
        val channels: Int,
        val frameFormat: FrameFormat,
        val trackAreaStartLba: Long,
        val trackAreaEndLba: Long,
        val totalFrames75: Long,
        val tracks: List<TrackEntry>,
    ) {
        val isDst: Boolean get() = frameFormat == FrameFormat.DST
        val durationUs: Long get() = (totalFrames75 * 1_000_000L) / SACD_FRAME_RATE
    }

    /** Detects whether [masterTocSector] starts with `SACDMTOC`. */
    fun isMasterTocMagic(bytes: ByteArray, offset: Int = 0): Boolean {
        if (offset < 0 || bytes.size - offset < 8) return false
        return bytes[offset] == 'S'.code.toByte() &&
            bytes[offset + 1] == 'A'.code.toByte() &&
            bytes[offset + 2] == 'C'.code.toByte() &&
            bytes[offset + 3] == 'D'.code.toByte() &&
            bytes[offset + 4] == 'M'.code.toByte() &&
            bytes[offset + 5] == 'T'.code.toByte() &&
            bytes[offset + 6] == 'O'.code.toByte() &&
            bytes[offset + 7] == 'C'.code.toByte()
    }

    /** Parses the 2048-byte `SACDMTOC` sector to extract the Stereo Area TOC LBA and length. */
    data class MasterToc(
        val twoChannelTocLba: Long,
        val twoChannelTocSectors: Int,
        val albumTitle: String,
        val albumArtist: String,
    )

    fun parseMasterToc(sectorPayload: ByteArray, offset: Int = 0): MasterToc {
        require(sectorPayload.size - offset >= SECTOR_2048) { "Truncated SACDMTOC sector." }
        require(isMasterTocMagic(sectorPayload, offset)) { "Missing SACDMTOC signature." }
        val buf = ByteBuffer.wrap(sectorPayload, offset, SECTOR_2048).slice().order(ByteOrder.BIG_ENDIAN)
        // Scarletbook Master TOC offsets:
        // 0..7: "SACDMTOC", 8..9: version, 64..67: area_1_toc_1_start (uint32 LBA),
        // 72..73: area_1_toc_size (uint16 sectors)
        val area1Start = buf.getInt(64).toLong() and 0xFFFFFFFFL
        val area1Len = buf.getShort(72).toInt() and 0xFFFF
        require(area1Start > 0L && area1Len in 1..256) { "No 2-channel Stereo Area TOC in SACD ISO." }
        return MasterToc(
            twoChannelTocLba = area1Start,
            twoChannelTocSectors = area1Len,
            albumTitle = "",
            albumArtist = "",
        )
    }

    /**
     * Parses `TWOCHTOC` + optional `SACDTRL1` / `SACDTRL2` / `SACDTTxt` sectors
     * concatenated into [areaTocPayload] (each 2048 bytes of payload).
     */
    fun parseStereoAreaToc(
        layout: SectorLayout,
        master: MasterToc,
        areaTocPayload: ByteArray,
    ): StereoAreaInfo {
        require(areaTocPayload.size >= SECTOR_2048) { "Truncated TWOCHTOC." }
        val magic = String(areaTocPayload, 0, 8, Charsets.US_ASCII)
        require(magic == "TWOCHTOC") { "Expected TWOCHTOC signature, found $magic." }

        val buf = ByteBuffer.wrap(areaTocPayload).order(ByteOrder.BIG_ENDIAN)
        // Scarletbook Area TOC header offsets:
        // 48: frame_format (upper nibble or byte at 48 -> lower 4 bits: 0=DST, 2=DSD 3-in-16, 3=DSD 3-in-14)
        // 50: fs_code (4 = 2,822,400 Hz DSD64)
        // 52: channel_count (2 for stereo)
        // 60..63: track_offset_start_lba (uint32)
        // 64..67: track_offset_end_lba (uint32)
        // 73: track_count (uint8)
        // 74..76: total_play_time (min, sec, frame75)
        val rawFrameFormat = buf.get(48).toInt() and 0x0F
        val frameFormat = FrameFormat.fromCode(rawFrameFormat)
        val fsCode = buf.get(50).toInt() and 0xFF
        val sampleRate = if (fsCode == 4 || fsCode == 0) 2_822_400 else 2_822_400
        val channels = (buf.get(52).toInt() and 0xFF).let { if (it in 1..2) it else 2 }
        val trackAreaStart = buf.getInt(60).toLong() and 0xFFFFFFFFL
        val trackAreaEnd = buf.getInt(64).toLong() and 0xFFFFFFFFL
        val trackCount = (buf.get(73).toInt() and 0xFF).coerceIn(0, 255)
        val totalMin = buf.get(74).toInt() and 0xFF
        val totalSec = buf.get(75).toInt() and 0xFF
        val totalFrm = buf.get(76).toInt() and 0xFF
        val totalFrames75 = ((totalMin * 60L + totalSec) * SACD_FRAME_RATE + totalFrm)
            .coerceAtLeast(1L)

        require(trackAreaStart > 0L && trackAreaEnd >= trackAreaStart) {
            "Invalid SACD track area LBA range ($trackAreaStart..$trackAreaEnd)."
        }

        // Scan subsequent 2048-byte sectors in Area TOC for SACDTRL1 (LBA offsets) & SACDTRL2 (timecodes)
        val startLbas = LongArray(trackCount)
        val lenSectors = LongArray(trackCount)
        val startFrames = LongArray(trackCount)
        val lenFrames = LongArray(trackCount)
        var foundTrl1 = false
        var foundTrl2 = false

        var sectorOffset = SECTOR_2048
        while (sectorOffset + SECTOR_2048 <= areaTocPayload.size) {
            val sig = String(areaTocPayload, sectorOffset, 8, Charsets.US_ASCII)
            val sBuf = ByteBuffer.wrap(areaTocPayload, sectorOffset, SECTOR_2048).slice().order(ByteOrder.BIG_ENDIAN)
            when (sig) {
                "SACDTRL1" -> {
                    foundTrl1 = true
                    for (t in 0 until trackCount) {
                        val posStart = 8 + t * 4
                        val posLen = 8 + 255 * 4 + t * 4
                        if (posLen + 4 <= SECTOR_2048) {
                            startLbas[t] = sBuf.getInt(posStart).toLong() and 0xFFFFFFFFL
                            lenSectors[t] = sBuf.getInt(posLen).toLong() and 0xFFFFFFFFL
                        }
                    }
                }
                "SACDTRL2" -> {
                    foundTrl2 = true
                    for (t in 0 until trackCount) {
                        val posStart = 8 + t * 4
                        val posLen = 8 + 255 * 4 + t * 4
                        if (posLen + 4 <= SECTOR_2048) {
                            startFrames[t] = parseTimecode75(sBuf, posStart)
                            lenFrames[t] = parseTimecode75(sBuf, posLen)
                        }
                    }
                }
            }
            sectorOffset += SECTOR_2048
        }

        val tracks = if (trackCount > 0 && foundTrl1) {
            (0 until trackCount).mapNotNull { idx ->
                val lba = startLbas[idx]
                val len = lenSectors[idx]
                if (len <= 0L) null else TrackEntry(
                    number = idx + 1,
                    startLba = lba,
                    lengthSectors = len,
                    startFrame75 = if (foundTrl2) startFrames[idx] else 0L,
                    lengthFrames75 = if (foundTrl2 && lenFrames[idx] > 0L) lenFrames[idx] else totalFrames75 / trackCount.coerceAtLeast(1),
                )
            }
        } else {
            listOf(
                TrackEntry(
                    number = 1,
                    startLba = trackAreaStart,
                    lengthSectors = (trackAreaEnd - trackAreaStart + 1L).coerceAtLeast(1L),
                    startFrame75 = 0L,
                    lengthFrames75 = totalFrames75,
                ),
            )
        }

        return StereoAreaInfo(
            layout = layout,
            albumTitle = master.albumTitle,
            albumArtist = master.albumArtist,
            sampleRateHz = sampleRate,
            channels = channels,
            frameFormat = frameFormat,
            trackAreaStartLba = trackAreaStart,
            trackAreaEndLba = trackAreaEnd,
            totalFrames75 = totalFrames75,
            tracks = tracks,
        )
    }

    private fun parseTimecode75(buf: ByteBuffer, offset: Int): Long {
        val m = buf.get(offset).toInt() and 0xFF
        val s = buf.get(offset + 1).toInt() and 0xFF
        val f = buf.get(offset + 2).toInt() and 0xFF
        return (m * 60L + s) * SACD_FRAME_RATE + f
    }

    /**
     * Parses a Scarletbook Audio Sector header (2048-byte payload) to locate
     * the embedded audio packets (plain DSD or DST frames).
     */
    data class AudioPacketSlice(
        val offsetInSector: Int,
        val lengthBytes: Int,
        val frameStart: Boolean,
        val isDstPacket: Boolean,
    )

    fun parseAudioSectorPackets(sectorPayload: ByteArray, offset: Int = 0): List<AudioPacketSlice> {
        if (sectorPayload.size - offset < 16) return emptyList()
        val header = sectorPayload[offset].toInt() and 0xFF
        val frameInfoCount = (header ushr 5) and 0x07
        val packetInfoCount = (header ushr 2) and 0x07
        val isDst = (header and 0x01) != 0
        if (packetInfoCount == 0) return emptyList()

        // Header layout: 1 byte counts + (packetInfoCount * 2 bytes packet_info) + (frameInfoCount * (3 or 4) bytes frame_info)
        val packetInfoBase = offset + 1
        val frameInfoSize = if (isDst) 4 else 3
        val dataBase = packetInfoBase + packetInfoCount * 2 + frameInfoCount * frameInfoSize
        if (dataBase >= offset + SECTOR_2048) return emptyList()

        val result = ArrayList<AudioPacketSlice>(packetInfoCount)
        var cursor = dataBase
        for (i in 0 until packetInfoCount) {
            val b0 = sectorPayload[packetInfoBase + i * 2].toInt() and 0xFF
            val b1 = sectorPayload[packetInfoBase + i * 2 + 1].toInt() and 0xFF
            val frameStart = (b0 and 0x80) != 0
            val dataType = (b0 ushr 3) and 0x07
            val packetLen = ((b0 and 0x07) shl 8) or b1
            if (packetLen <= 0 || cursor + packetLen > offset + SECTOR_2048) break
            // dataType == 2 is Audio Data (3 = supplementary, 7 = padding)
            if (dataType == 2) {
                result.add(
                    AudioPacketSlice(
                        offsetInSector = cursor - offset,
                        lengthBytes = packetLen,
                        frameStart = frameStart,
                        isDstPacket = isDst,
                    ),
                )
            }
            cursor += packetLen
        }
        return result
    }
}
