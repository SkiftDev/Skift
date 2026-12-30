/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from BitChord.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect

import android.media.AudioFormat
import android.media.AudioTrack
import android.os.SystemClock
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.AuxEffectInfo
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.audio.AudioSink
import com.skift.app.audio.bitperfect.usb.DirectUsbTransport
import com.skift.app.audio.dsd.DsdFormat
import com.skift.app.audio.dsd.PcmToDsdModulator
import com.skift.app.audio.pipeline.LiveAudioForensics
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs

/**
 * Writes decoded PCM to a [BitPerfectTransport] untouched.
 *
 * Bypasses Media3's `DefaultAudioSink` float conversion and 20ms start/seek
 * fade-in. Volume, playback speed, silence skipping and audio effects are
 * accepted and ignored. A pause longer than [IDLE_RELEASE_MS] hands a direct
 * USB or AAudio exclusive device back ([suspend]) while preserving unplayed
 * buffered audio in [RecentBytes] so [resume] continues from that exact frame.
 */
@OptIn(UnstableApi::class)
internal class BitPerfectAudioSink(
    private val outputs: BitPerfectOutputs,
    private val idleScheduler: IdleReleaseScheduler = IdleReleaseScheduler.NONE,
    private val clock: () -> Long = SystemClock::elapsedRealtime,
) : AudioSink {

    private data class Input(val format: Format) {
        val isRawDsd = format.sampleMimeType == DsdFormat.RAW_DSD_MIME
        val dsdBitRate = DsdFormat.rawDsdBitRate(format.sampleMimeType, format.codecs, format.sampleRate) ?: 0
        val encoding = format.pcmEncoding
        val sampleRate = format.sampleRate
        val channelCount = format.channelCount
        val sourceBits = if (isRawDsd) 1 else (BitPerfectPcm.sourceBits(encoding) ?: 0)
        val frameBytes = if (isRawDsd) channelCount else BitPerfectPcm.bytesPerSample(encoding) * channelCount
        val encoderDelay = if (isRawDsd) 0 else format.encoderDelay.coerceAtLeast(0)
        val encoderPadding = if (isRawDsd) 0 else format.encoderPadding.coerceAtLeast(0)

        fun sameStream(other: Input?) = other != null &&
            isRawDsd == other.isRawDsd &&
            dsdBitRate == other.dsdBitRate &&
            encoding == other.encoding &&
            sampleRate == other.sampleRate &&
            channelCount == other.channelCount
    }

    /** What a reopened transport must match for audio kept from the old one to play on it unchanged. */
    private data class Wire(
        val driver: BitPerfectDriver,
        val sampleRate: Int,
        val channelCount: Int,
        val outputBits: Int,
        val validBits: Int,
    ) {
        constructor(transport: BitPerfectTransport) : this(
            transport.driver,
            transport.sampleRate,
            transport.channelCount,
            transport.outputBits,
            transport.validBits,
        )
    }

    private var listener: AudioSink.Listener? = null
    private var audioAttributes = AudioAttributes.DEFAULT

    /** The most recent [configure]; opened lazily, at its first buffer. */
    private var configured: Input? = null

    /** What [transport] is carrying. */
    private var current: Input? = null
    private var transport: BitPerfectTransport? = null
    private var transportStarted = false

    /** Set only while [transport] could not be opened at the track's own format. */
    private var converter: DacFormatConverter? = null
    private var oversamplingActive = false
    private var sdmModulator: PcmToDsdModulator? = null

    /** Gapless priming & trailing-padding trimmer. */
    private var gaplessTrimmer: GaplessPcmTrimmer? = null
    private var pendingTrimmedInput: ByteBuffer? = null

    private var output: ByteBuffer = ByteBuffer.allocateDirect(0)
    private var outputFrameBytes = 0

    private var writtenFrames = 0L
    private var transportFrames = 0L
    private var framesBase = 0L
    private var recent: RecentBytes? = null

    private var pausedAtMs = NOT_PAUSED
    private var busyWaitStartMs = NOT_PAUSED
    private var cancelIdleRelease: (() -> Unit)? = null
    private var suspended = false
    private var suspendedWire: Wire? = null
    private var resumeTail: ByteBuffer? = null

    private var submittedFrames = 0L
    private var startMediaTimeUs = C.TIME_UNSET
    private var needsResync = false
    private var currentInput: ByteBuffer? = null

    private var playing = false
    private var endOfStream = false
    private var stopped = false
    private var exact = true
    private var joinedFrame = Long.MAX_VALUE
    private var joinedExact: Boolean? = null
    private var pendingForensicResetSampleRate = 0
    private var pendingForensicResetBits = 0
    private var appliedGain = 1.0f
    private var advancingReported = false

    private var pendingFailure: BitPerfectTransportException? = null

    /** Whether this exact stream could be opened now; asks nothing of the device beyond a query. */
    fun canAccept(format: Format): Boolean {
        if (format.sampleMimeType == DsdFormat.RAW_DSD_MIME) {
            val dsdRate = DsdFormat.rawDsdBitRate(format.sampleMimeType, format.codecs, format.sampleRate)
                ?: return false
            if (format.channelCount !in 1..2) return false
            return outputs.canOpenDsd(dsdRate, format.channelCount, this)
        }
        if (format.sampleMimeType != MimeTypes.AUDIO_RAW) return false
        val bits = BitPerfectPcm.sourceBits(format.pcmEncoding) ?: return false
        if (format.channelCount !in 1..2 || format.sampleRate <= 0) return false
        val sdmTarget = PcmToDsdModulator.resolveTargetDsdBitRate(
            format.sampleRate,
            BitPerfectSettings.pcmToDsdMode.value,
        )
        if (sdmTarget != null && outputs.canOpenDsd(sdmTarget, format.channelCount, this)) {
            return true
        }
        return outputs.canOpen(format.sampleRate, format.channelCount, bits, this)
    }

    /** Whether normal output must wait for the DAC to come back to Android. */
    fun holdsNormalOutput(): Boolean = outputs.normalOutputPending()

    override fun setListener(listener: AudioSink.Listener) {
        this.listener = listener
    }

    override fun supportsFormat(format: Format): Boolean =
        getFormatSupport(format) == AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY

    override fun getFormatSupport(format: Format): Int =
        if (canAccept(format)) AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY else AudioSink.SINK_FORMAT_UNSUPPORTED

    override fun configure(inputFormat: Format, specifiedBufferSize: Int, outputChannels: IntArray?) {
        if (outputChannels != null && outputChannels.indices.any { outputChannels[it] != it }) {
            throw AudioSink.ConfigurationException("Channel remapping is not bit-perfect", inputFormat)
        }
        if (!canAccept(inputFormat)) {
            throw AudioSink.ConfigurationException("Bit-perfect output unavailable", inputFormat)
        }
        val nextInput = Input(inputFormat)
        // Gapless same-format track switch: keep the DAC open, discard previous trailing
        // padding, and install the new track's encoder priming & padding counts.
        if (transport != null && nextInput.sameStream(current) && !nextInput.isRawDsd) {
            val existing = gaplessTrimmer
            if (existing != null) {
                existing.onGaplessTrackChanged(nextInput.encoderDelay, nextInput.encoderPadding)
            } else if (nextInput.encoderDelay > 0 || nextInput.encoderPadding > 0) {
                gaplessTrimmer = GaplessPcmTrimmer(
                    frameBytes = nextInput.frameBytes,
                    encoderDelay = nextInput.encoderDelay,
                    encoderPadding = nextInput.encoderPadding,
                )
            }
            current = nextInput
            // Defer exactness & forensic reset until hardware playback crosses the
            // exact gapless join frame so the outgoing track's stats are never wiped early.
            joinedFrame = writtenFrames
            joinedExact = true
            pendingForensicResetSampleRate = nextInput.sampleRate
            pendingForensicResetBits = nextInput.sourceBits
        }
        // Opening waits for the first buffer: whatever is being replaced may
        // still be playing out into this same device.
        configured = nextInput
    }

    override fun handleBuffer(
        buffer: ByteBuffer,
        presentationTimeUs: Long,
        encodedAccessUnitCount: Int,
    ): Boolean {
        pendingFailure?.let { pendingFailure = null; throw writeException(it) }
        releaseIfIdle()
        val input = configured ?: return true
        if (suspended) {
            // Media3 keeps offering buffers while paused; the device stays released until play.
            if (!playing) return false
            try {
                resume()
            } catch (error: BitPerfectTransportException) {
                throw initializationException(input, error)
            }
        }
        if (transport != null && !input.sameStream(current)) {
            if (!drainForReconfiguration()) return false
            closeTransport()
        }
        if (transport == null) {
            // If an outgoing player is still releasing the DAC during a track swap,
            // yield briefly (up to 350 ms) instead of immediately falling back.
            // Never block prepare() when !playing — ExoPlayer needs initial buffers
            // accepted to transition STATE_BUFFERING -> STATE_READY.
            if (outputs.isOwnedByOther(this)) {
                val now = clock()
                if (busyWaitStartMs == NOT_PAUSED) busyWaitStartMs = now
                if (now - busyWaitStartMs < BUSY_HANDOFF_WAIT_MS) return false
            }
            busyWaitStartMs = NOT_PAUSED
            open(input)
        }

        if (buffer !== currentInput) {
            currentInput = buffer
            pendingTrimmedInput = null
            syncTimestamp(input, presentationTimeUs)
        }
        val activeInput = if (!input.isRawDsd) {
            val existing = pendingTrimmedInput
            if (existing != null && existing.hasRemaining()) {
                existing
            } else {
                val trimmed = gaplessTrimmer?.process(buffer) ?: buffer
                if (trimmed !== buffer) {
                    pendingTrimmedInput = trimmed
                }
                trimmed
            }
        } else {
            buffer
        }
        try {
            if (!writeResumeTail()) return false
            if (output.hasRemaining()) {
                writeOutput()
                if (output.hasRemaining()) return false
            }
            while (activeInput.remaining() >= input.frameBytes) {
                output.clear()
                val before = activeInput.position()
                val converter = converter
                val sdm = sdmModulator
                if (input.isRawDsd) {
                    val copyBytes = minOf(activeInput.remaining(), output.remaining())
                        .let { (it / input.frameBytes) * input.frameBytes }
                    if (copyBytes <= 0) break
                    val oldLimit = activeInput.limit()
                    activeInput.limit(before + copyBytes)
                    output.put(activeInput)
                    activeInput.limit(oldLimit)
                } else if (sdm != null) {
                    sdm.processInterleaved(activeInput, input.encoding, output)
                } else if (converter != null) {
                    converter.process(activeInput, output)
                } else {
                    val activeTransport = requireNotNull(transport)
                    val preserved = if (activeTransport.wireIsFloat) {
                        BitPerfectPcm.convertToFloat32(activeInput, input.encoding, input.channelCount, output)
                    } else {
                        BitPerfectPcm.convert(activeInput, input.encoding, input.channelCount, activeTransport.outputBits, output)
                    }
                    if (!preserved) markInexact()
                }
                submittedFrames += (activeInput.position() - before) / input.frameBytes
                val blockEnd = activeInput.position()
                output.flip()
                if (!input.isRawDsd && blockEnd > before) {
                    val activeTransport = requireNotNull(transport)
                    val usb = activeTransport as? DirectUsbTransport
                    val swAtten = usb?.isSoftwareVolume == true && DacVolume.softwareGain() < 0.999
                    LiveAudioForensics.observeIntegerPcmBlock(
                        input = activeInput,
                        inputOffset = before,
                        inputBytes = blockEnd - before,
                        inputEncoding = input.encoding,
                        channels = input.channelCount,
                        sampleRate = input.sampleRate,
                        wireOutput = if (sdm == null) output else null,
                        wireOffset = output.position(),
                        wireBytes = output.remaining(),
                        wireBits = activeTransport.outputBits,
                        verifyWireIdentity = converter == null && sdm == null && !activeTransport.wireIsFloat && !swAtten,
                    )
                    if (sdm == null) {
                        applyDirectSoftwareGainIfNeeded()
                    }
                }
                try {
                    writeOutput()
                } catch (error: BitPerfectTransportException) {
                    val taken = output.position()
                    val blockFrames = (blockEnd - before) / input.frameBytes
                    val blockOutputFrames = output.limit() / outputFrameBytes
                    val rewoundTo = if (
                        taken > 0 &&
                        converter == null &&
                        sdm == null &&
                        blockFrames == blockOutputFrames
                    ) {
                        before + (taken / outputFrameBytes) * input.frameBytes
                    } else {
                        if (converter != null) {
                            markInexact()
                            logWarn(
                                "Direct route failed after a resampled block was partly accepted; " +
                                    "replaying up to $blockFrames source frames on the fallback",
                            )
                        }
                        before
                    }
                    submittedFrames -= (blockEnd - rewoundTo) / input.frameBytes
                    activeInput.position(rewoundTo)
                    throw writeException(error)
                }
                if (output.hasRemaining()) return false
            }
        } catch (error: BitPerfectTransportException) {
            throw writeException(error)
        }
        // A trailing partial frame cannot be played; drop it rather than stall.
        pendingTrimmedInput = null
        buffer.position(buffer.limit())
        currentInput = null
        return true
    }

    override fun play() {
        cancelScheduledIdleRelease()
        playing = true
        pausedAtMs = NOT_PAUSED
        busyWaitStartMs = NOT_PAUSED
        startIfReady()
    }

    override fun pause() {
        playing = false
        transportStarted = false
        pausedAtMs = clock()
        runCatching { transport?.pause() }
        scheduleIdleRelease()
    }

    override fun handleDiscontinuity() {
        needsResync = true
    }

    override fun playToEndOfStream() {
        endOfStream = true
        releaseIfIdle()
        if (suspended) {
            if (!playing) return
            try {
                resume()
            } catch (error: BitPerfectTransportException) {
                throw writeException(error)
            }
        }
        val active = transport ?: return
        try {
            finishEndOfStream(active)
        } catch (error: BitPerfectTransportException) {
            throw writeException(error)
        }
    }

    override fun isEnded(): Boolean {
        if (endOfStream && !stopped) {
            transport?.let { active ->
                runCatching { finishEndOfStream(active) }
                    .onFailure { error ->
                        if (error is BitPerfectTransportException) {
                            pendingFailure = error
                        } else {
                            logWarn("end-of-stream drain failed", error)
                        }
                    }
            }
        }
        return (transport == null && !suspended) || (endOfStream && stopped && !hasPendingData())
    }

    override fun hasPendingData(): Boolean {
        val held = output.hasRemaining() || resumeTail != null
        if (suspended) return held
        val active = transport ?: return false
        return held || playedFrames(active) < writtenFrames
    }

    override fun getCurrentPositionUs(sourceEnded: Boolean): Long {
        val active = transport ?: return AudioSink.CURRENT_POSITION_NOT_SET
        if (current == null || startMediaTimeUs == C.TIME_UNSET) return AudioSink.CURRENT_POSITION_NOT_SET
        val played = minOf(playedFrames(active), writtenFrames)
        val playedUs = Util.sampleCountToDurationUs(played, active.sampleRate)
        if (maybeAdvancePlaybackState(active, played)) {
            listener?.onPositionAdvancing(System.currentTimeMillis() - playedUs / 1000)
        }
        return startMediaTimeUs + playedUs
    }

    override fun flush() {
        runCatching { transport?.flush() }
        transportStarted = false
        resetCounters()
    }

    override fun reset() {
        flush()
        closeTransport()
    }

    override fun release() {
        reset()
    }

    // Accepted and ignored: each would have to alter the samples to take effect.
    override fun setPlaybackParameters(playbackParameters: PlaybackParameters) = Unit
    override fun getPlaybackParameters(): PlaybackParameters = PlaybackParameters.DEFAULT
    override fun setSkipSilenceEnabled(skipSilenceEnabled: Boolean) = Unit
    override fun getSkipSilenceEnabled(): Boolean = false
    override fun setVolume(volume: Float) = Unit
    override fun setAuxEffectInfo(auxEffectInfo: AuxEffectInfo) = Unit
    override fun setAudioSessionId(audioSessionId: Int) = Unit

    override fun setAudioAttributes(audioAttributes: AudioAttributes) {
        this.audioAttributes = audioAttributes
    }

    override fun getAudioAttributes(): AudioAttributes = audioAttributes

    override fun enableTunnelingV21() = Unit
    override fun disableTunneling() = Unit

    override fun getAudioTrackBufferSizeUs(): Long {
        val active = transport ?: return C.TIME_UNSET
        return Util.sampleCountToDurationUs(active.bufferSizeFrames, active.sampleRate)
    }

    private fun open(input: Input) {
        val sdmTargetRate = if (!input.isRawDsd) {
            PcmToDsdModulator.resolveTargetDsdBitRate(
                input.sampleRate,
                BitPerfectSettings.pcmToDsdMode.value,
            )?.takeIf { outputs.canOpenDsd(it, input.channelCount, this) }
        } else {
            null
        }
        val opened = try {
            if (input.isRawDsd) {
                outputs.openDsd(input.dsdBitRate, input.channelCount, this)
            } else if (sdmTargetRate != null) {
                try {
                    outputs.openDsd(sdmTargetRate, input.channelCount, this)
                } catch (_: BitPerfectTransportException) {
                    outputs.open(input.sampleRate, input.channelCount, input.sourceBits, this)
                }
            } else {
                outputs.open(input.sampleRate, input.channelCount, input.sourceBits, this)
            }
        } catch (error: BitPerfectTransportException) {
            if (error.message != "busy") {
                outputs.markFailed(
                    input.sampleRate,
                    input.channelCount,
                    input.sourceBits,
                    error.message.orEmpty(),
                    this,
                )
            }
            throw initializationException(input, error)
        }
        transport = opened
        current = input
        pausedAtMs = NOT_PAUSED
        busyWaitStartMs = NOT_PAUSED
        gaplessTrimmer = if (!input.isRawDsd && (input.encoderDelay > 0 || input.encoderPadding > 0)) {
            GaplessPcmTrimmer(
                frameBytes = input.frameBytes,
                encoderDelay = input.encoderDelay,
                encoderPadding = input.encoderPadding,
            )
        } else {
            null
        }
        sdmModulator = if (!input.isRawDsd && opened.dsdMode != DsdTransportMode.NONE && sdmTargetRate != null) {
            PcmToDsdModulator(input.sampleRate, input.channelCount, sdmTargetRate)
        } else {
            null
        }
        val needsConvert = !input.isRawDsd &&
            sdmModulator == null &&
            (opened.sampleRate != input.sampleRate || opened.validBits < input.sourceBits)
        oversamplingActive = needsConvert &&
            opened.sampleRate > input.sampleRate &&
            BitPerfectSettings.oversamplingMode.value != OversamplingMode.OFF
        converter = if (needsConvert) {
            DacFormatConverter(
                encoding = input.encoding,
                channels = input.channelCount,
                inputRate = input.sampleRate,
                outputRate = opened.sampleRate,
                validBits = opened.validBits,
                containerBits = opened.outputBits,
                filterMode = BitPerfectSettings.resamplerFilter.value,
                ditherMode = BitPerfectSettings.ditherMode.value,
            )
        } else {
            null
        }
        LiveAudioForensics.reset(
            sampleRate = if (input.isRawDsd) input.dsdBitRate else input.sampleRate,
            containerBitDepth = if (input.isRawDsd) 1 else input.sourceBits,
        )
        outputFrameBytes = opened.channelCount * (opened.outputBits / 8)
        val capacity = if (sdmModulator != null) {
            maxOf(OUTPUT_CHUNK_FRAMES * outputFrameBytes, 64 * 1024)
        } else {
            OUTPUT_CHUNK_FRAMES * outputFrameBytes
        }
        if (output.capacity() < capacity) {
            output = ByteBuffer.allocateDirect(capacity).order(ByteOrder.LITTLE_ENDIAN)
        }
        output.clear().limit(0)
        recent = if (opened.driver.releasesWhenIdle) {
            val bytes = (opened.bufferSizeFrames * 2).coerceAtMost(Int.MAX_VALUE.toLong() / outputFrameBytes).toInt() * outputFrameBytes
            recent?.takeIf { it.capacity == bytes } ?: RecentBytes(bytes)
        } else {
            null
        }
        exact = true
        appliedGain = if ((opened as? DirectUsbTransport)?.isSoftwareVolume == true) {
            DacVolume.softwareGain().toFloat()
        } else {
            1.0f
        }
        resetCounters()
        logInfo(
            "Opened ${opened.driver.label} on ${opened.deviceName}: ${opened.sampleRate} Hz, " +
                "${input.sourceBits}-bit source as ${opened.outputBits}-bit" +
                if (converter != null) " (DAC limit, source ${input.sampleRate} Hz)" else "",
        )
        publishStatus()
        startIfReady()
    }

    private fun closeTransport() {
        cancelScheduledIdleRelease()
        suspended = false
        suspendedWire = null
        resumeTail = null
        val active = transport ?: return
        runCatching { active.release() }
        outputs.publishIdle(this)
        outputs.release(this)
        transport = null
        current = null
        converter = null
        oversamplingActive = false
        sdmModulator = null
        gaplessTrimmer = null
        pendingTrimmedInput = null
        transportStarted = false
        output.clear().limit(0)
    }

    private fun releaseIfIdle() {
        val active = transport ?: return
        if (playing || !active.driver.releasesWhenIdle) return
        if (pausedAtMs == NOT_PAUSED) pausedAtMs = clock()
        if (clock() - pausedAtMs >= IDLE_RELEASE_MS) suspend()
    }

    private fun scheduleIdleRelease() {
        cancelScheduledIdleRelease()
        val active = transport ?: return
        if (playing || !active.driver.releasesWhenIdle) return
        val pausedAt = pausedAtMs.takeIf { it != NOT_PAUSED } ?: clock().also { pausedAtMs = it }
        val remaining = (IDLE_RELEASE_MS - (clock() - pausedAt)).coerceAtLeast(0L)
        cancelIdleRelease = idleScheduler.schedule(remaining + 1) {
            cancelIdleRelease = null
            if (!playing) releaseIfIdle()
        }
    }

    private fun cancelScheduledIdleRelease() {
        cancelIdleRelease?.invoke()
        cancelIdleRelease = null
    }

    private fun suspend() {
        val active = transport ?: return
        val history = recent ?: return
        cancelScheduledIdleRelease()
        val played = runCatching { active.playedFrames() }.getOrDefault(0L).coerceIn(0L, transportFrames)
        val keptBytes = minOf((transportFrames - played) * outputFrameBytes, history.size.toLong()).toInt()
        val unwritten = resumeTail
        val tail = ByteBuffer.allocateDirect(keptBytes + (unwritten?.remaining() ?: 0)).order(ByteOrder.LITTLE_ENDIAN)
        history.copyLast(keptBytes, tail)
        unwritten?.let(tail::put)
        tail.flip()
        framesBase = writtenFrames - tail.remaining() / outputFrameBytes
        resumeTail = tail.takeIf { it.hasRemaining() }
        suspendedWire = Wire(active)
        suspended = true
        logInfo("Released ${active.driver.label} after a long pause, keeping ${tail.remaining() / outputFrameBytes} frames")
        runCatching { active.release() }
        outputs.publishIdle(this)
        outputs.release(this)
        transport = null
        transportStarted = false
    }

    private fun resume() {
        val wire = suspendedWire
        suspended = false
        suspendedWire = null
        if (resumeTail == null && !output.hasRemaining()) {
            current = null
            converter = null
            return
        }
        val previous = requireNotNull(current)
        val activeSdm = sdmModulator
        val opened = if (previous.isRawDsd) {
            outputs.openDsd(previous.dsdBitRate, previous.channelCount, this)
        } else if (activeSdm != null) {
            outputs.openDsd(activeSdm.targetDsdBitRate, previous.channelCount, this)
        } else {
            outputs.open(previous.sampleRate, previous.channelCount, previous.sourceBits, this)
        }
        if (Wire(opened) != wire) {
            runCatching { opened.release() }
            outputs.release(this)
            current = null
            converter = null
            throw BitPerfectTransportException("device_changed")
        }
        transport = opened
        transportFrames = 0
        recent?.clear()
        stopped = false
        logInfo("Reopened ${opened.driver.label} on ${opened.deviceName} after a long pause")
        publishStatus()
    }

    private fun writeResumeTail(): Boolean {
        val tail = resumeTail ?: return true
        val active = transport ?: return false
        handOver(active, tail, countAsWritten = false)
        startIfReady()
        if (tail.hasRemaining()) return false
        resumeTail = null
        return true
    }

    private fun playedFrames(active: BitPerfectTransport): Long = framesBase + active.playedFrames()

    private fun finishEndOfStream(active: BitPerfectTransport): Boolean {
        gaplessTrimmer?.discardTrailingPadding()
        if (!flushOutput()) return false
        if (!stopped) {
            active.stop()
            stopped = true
        }
        return true
    }

    private fun drainForReconfiguration(): Boolean {
        val active = transport ?: return true
        try {
            if (!flushOutput()) return false
            if (!stopped) {
                active.stop()
                stopped = true
            }
        } catch (error: BitPerfectTransportException) {
            throw writeException(error)
        }
        return playedFrames(active) >= writtenFrames
    }

    private fun flushOutput(): Boolean {
        if (!writeResumeTail()) return false
        while (true) {
            if (output.hasRemaining()) writeOutput()
            if (output.hasRemaining()) return false
            val converter = converter ?: return true
            output.clear()
            val done = converter.drain(output)
            output.flip()
            if (done && !output.hasRemaining()) return true
        }
    }

    private fun writeOutput() {
        val active = transport ?: return
        handOver(active, output)
        startIfReady()
    }

    private fun handOver(
        active: BitPerfectTransport,
        buffer: ByteBuffer,
        countAsWritten: Boolean = true,
    ): Int {
        val start = buffer.position()
        val taken = active.write(buffer)
        if (taken > 0) {
            recent?.record(buffer, start, taken)
            transportFrames += taken / outputFrameBytes
            if (countAsWritten) writtenFrames += taken / outputFrameBytes
        }
        maybeAdvancePlaybackState(active, minOf(playedFrames(active), writtenFrames))
        return taken
    }

    /**
     * Advances gapless join state and reports first confirmed hardware audio only
     * once frames actually advance on a route-verified transport across all 4 drivers.
     */
    private fun maybeAdvancePlaybackState(active: BitPerfectTransport, played: Long): Boolean {
        var statusDirty = false
        val joined = joinedExact
        if (joined != null && played > joinedFrame) {
            joinedExact = null
            joinedFrame = Long.MAX_VALUE
            exact = joined
            if (pendingForensicResetSampleRate > 0) {
                LiveAudioForensics.reset(pendingForensicResetSampleRate, pendingForensicResetBits)
                pendingForensicResetSampleRate = 0
                pendingForensicResetBits = 0
            }
            statusDirty = true
        }
        var newlyAdvancing = false
        if (!advancingReported && playing && played > 0L && active.routeVerified) {
            advancingReported = true
            newlyAdvancing = true
            statusDirty = true
        }
        if (statusDirty) {
            publishStatus()
        }
        return newlyAdvancing
    }

    private fun startIfReady() {
        val active = transport ?: return
        if (!playing || transportStarted || transportFrames == 0L) return
        try {
            active.play()
            transportStarted = true
        } catch (error: BitPerfectTransportException) {
            pendingFailure = error
        }
    }

    private fun syncTimestamp(input: Input, presentationTimeUs: Long) {
        if (startMediaTimeUs == C.TIME_UNSET) {
            startMediaTimeUs = presentationTimeUs
            needsResync = false
            return
        }
        val expectedUs = startMediaTimeUs + Util.sampleCountToDurationUs(submittedFrames, input.sampleRate)
        if (needsResync || abs(expectedUs - presentationTimeUs) > MAX_TIMESTAMP_DRIFT_US) {
            if (expectedUs != presentationTimeUs) {
                startMediaTimeUs += presentationTimeUs - expectedUs
                listener?.onPositionDiscontinuity()
            }
            needsResync = false
        }
    }

    private fun markInexact() {
        if (joinedExact != null) {
            if (joinedExact == true) joinedExact = false
            return
        }
        if (!exact) return
        exact = false
        logInfo("Source is not integer PCM; samples are rounded to the DAC's depth")
        publishStatus()
    }

    private fun applyDirectSoftwareGainIfNeeded() {
        val usb = transport as? DirectUsbTransport ?: return
        if (!usb.isSoftwareVolume) return
        val gain = DacVolume.softwareGain()
        if (usb.usesNativeSoftwareGain) {
            usb.setSoftwareGain(gain)
        } else if (gain < 0.999999) {
            BitPerfectPcm.applyGain(
                output,
                output.position(),
                output.remaining(),
                usb.outputBits,
                gain,
            )
        }
        val gainF = gain.toFloat()
        if (abs(gainF - appliedGain) > 0.002f) {
            appliedGain = gainF
            publishStatus()
        }
    }

    private fun publishStatus() {
        val active = transport ?: return
        val usb = active as? DirectUsbTransport
        val driverCode = when (active.driver) {
            BitPerfectDriver.USB_DIRECT -> 1
            BitPerfectDriver.AAUDIO_EXCLUSIVE -> 2
            BitPerfectDriver.ANDROID_MIXER -> 3
            BitPerfectDriver.DIRECT_PCM -> 4
        }
        val swVol = usb?.isSoftwareVolume == true && active.dsdMode == DsdTransportMode.NONE
        val curGain = if (swVol) appliedGain else 1.0f
        // Strict route & frame-advance gate across ALL 4 exclusive drivers
        // (Direct USB, Android 14+ USB Mixer, AAudio Exclusive, Direct PCM):
        // never publish `active = true` until hardware frames advance on a verified route.
        val waitingFirstFrame = !advancingReported
        outputs.publish(
            BitPerfectOutput.Status(
                active = !waitingFirstFrame,
                openingUsb = waitingFirstFrame,
                driver = active.driver.label,
                driverCode = driverCode,
                deviceName = active.deviceName,
                sampleRateHz = active.sampleRate,
                outputBits = active.validBits,
                sourceBits = current?.sourceBits ?: 0,
                sourceRateHz = current?.sampleRate ?: 0,
                // PCM format exactness is independent of USB software volume:
                // AudioFidelity deducts software volume (-4 / -100) separately
                // and must not double-deduct -12 ("altered PCM samples").
                exact = exact && converter == null && sdmModulator == null,
                verified = driverIsIndependentlyVerified(active.driver) && !waitingFirstFrame,
                dacLimited = converter != null && !oversamplingActive,
                activeAlternate = usb?.activeAlternate ?: 0,
                clockSourceId = usb?.activeClockId ?: 0,
                softwareVolume = swVol,
                appliedGain = curGain,
                dsdMode = active.dsdMode,
                dsdBitRate = active.dsdBitRate ?: 0,
                oversamplingActive = oversamplingActive,
                resamplerFilter = converter?.filterMode?.wire,
                ditherMode = converter?.ditherMode?.wire,
                pcmToDsdActive = sdmModulator != null,
            ),
            this,
        )
    }

    private fun resetCounters() {
        converter?.reset()
        sdmModulator?.reset()
        gaplessTrimmer?.resetForSeek()
        pendingTrimmedInput = null
        output.clear().limit(0)
        writtenFrames = 0
        transportFrames = 0
        framesBase = 0
        recent?.clear()
        resumeTail = null
        submittedFrames = 0
        startMediaTimeUs = C.TIME_UNSET
        needsResync = false
        currentInput = null
        endOfStream = false
        stopped = false
        advancingReported = false
        joinedFrame = Long.MAX_VALUE
        joinedExact = null
        pendingForensicResetSampleRate = 0
        pendingForensicResetBits = 0
    }

    private fun initializationException(input: Input, error: BitPerfectTransportException): AudioSink.InitializationException {
        val channelConfig = if (input.channelCount == 1) {
            AudioFormat.CHANNEL_OUT_MONO
        } else {
            AudioFormat.CHANNEL_OUT_STEREO
        }
        return AudioSink.InitializationException(
            AudioTrack.STATE_UNINITIALIZED,
            input.sampleRate,
            channelConfig,
            input.encoding,
            0,
            input.format,
            /* isRecoverable = */ true,
            error,
        )
    }

    private fun writeException(error: BitPerfectTransportException): AudioSink.WriteException {
        val reason = error.message?.takeIf { it.isNotBlank() } ?: "transfer_failed"
        logWarn("Bit-perfect output stopped: $reason")
        val stream = current ?: configured
        if (stream != null) {
            outputs.markFailed(stream.sampleRate, stream.channelCount, stream.sourceBits, reason, this)
        }
        return AudioSink.WriteException(
            AudioTrack.ERROR_DEAD_OBJECT,
            current?.format ?: configured?.format ?: Format.Builder().build(),
            /* isRecoverable = */ true,
        )
    }

    private fun logInfo(message: String) {
        try {
            Log.i(TAG, message)
        } catch (_: Throwable) {
        }
    }

    private fun logWarn(message: String, error: Throwable? = null) {
        try {
            if (error != null) Log.w(TAG, message, error) else Log.w(TAG, message)
        } catch (_: Throwable) {
        }
    }

    companion object {
        private const val TAG = "BitPerfectAudioSink"
        private const val OUTPUT_CHUNK_FRAMES = 4096
        private const val MAX_TIMESTAMP_DRIFT_US = 200_000L

        /** A pause this long releases a direct USB or AAudio exclusive device. */
        const val IDLE_RELEASE_MS = 30_000L
        /** Max wait while an outgoing player finishes releasing the DAC on track swap. */
        private const val BUSY_HANDOFF_WAIT_MS = 350L
        private const val NOT_PAUSED = -1L
    }
}

/** The last [capacity] bytes recorded, the oldest dropped first. */
internal class RecentBytes(val capacity: Int) {
    private val ring = ByteBuffer.allocateDirect(capacity)
    private var end = 0

    var size = 0
        private set

    fun clear() {
        end = 0
        size = 0
    }

    /** Records [count] bytes of [source] from index [from], leaving its position as it is. */
    fun record(source: ByteBuffer, from: Int, count: Int) {
        if (capacity == 0) return
        var left = minOf(count, capacity)
        var at = from + count - left
        size = minOf(capacity, size + left)
        val view = source.duplicate()
        while (left > 0) {
            val n = minOf(left, capacity - end)
            view.limit(at + n)
            view.position(at)
            ring.position(end)
            ring.put(view)
            end = (end + n) % capacity
            at += n
            left -= n
        }
    }

    /** Appends the newest [count] recorded bytes to [target], oldest first. */
    fun copyLast(count: Int, target: ByteBuffer) {
        require(count in 0..size) { "Only $size bytes recorded" }
        if (count == 0) return
        var at = (end - count + capacity) % capacity
        var left = count
        val view = ring.duplicate()
        while (left > 0) {
            val n = minOf(left, capacity - at)
            view.limit(at + n)
            view.position(at)
            target.put(view)
            at = (at + n) % capacity
            left -= n
        }
    }
}
