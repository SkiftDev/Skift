/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from BitChord.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect

import android.media.AudioDeviceInfo
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.AuxEffectInfo
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.util.Clock
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.audio.AudioOffloadSupport
import androidx.media3.exoplayer.audio.AudioSink
import com.skift.app.audio.dsd.DsdFormat
import com.skift.app.visualizer.SkiftAudioFftTap
import java.nio.ByteBuffer

/**
 * Sends each stream either to [bitPerfect] or to the app's ordinary [normal] sink
 *.
 *
 * Switching sinks mid-playlist hands over cleanly: the outgoing sink plays out
 * what it holds before the incoming one writes a frame. If the exclusive output
 * fails, the stream continues on [normal] from the next buffer rather than
 * surfacing a playback error. After direct USB releases a DAC, [normal] waits
 * for Android to take it back so nothing plays on the phone speaker in between.
 */
@OptIn(UnstableApi::class)
internal class BitPerfectRoutingSink(
    private val normal: AudioSink,
    private val bitPerfect: BitPerfectAudioSink,
) : AudioSink {

    private data class SavedConfig(
        val format: Format,
        val specifiedBufferSize: Int,
        val outputChannels: IntArray?,
    )

    private var active: AudioSink = normal
    private var retiring: AudioSink? = null
    private var lastConfig: SavedConfig? = null
    private var playing = false

    // Media-time presentation tracking for speaker-synced visualizer timing
    private var currentSampleRate = 48000
    private var currentChannelCount = 2
    private var currentPcmEncoding = C.ENCODING_PCM_16BIT
    private var currentIsRawDsd = false
    private var currentFrameBytes = 4
    private var pendingBufferStartUs = C.TIME_UNSET
    private var pendingBufferTotalFrames = 0

    /** Whether the current stream is going to the exclusive output. */
    val isBitPerfect: Boolean get() = active === bitPerfect

    override fun configure(inputFormat: Format, specifiedBufferSize: Int, outputChannels: IntArray?) {
        lastConfig = SavedConfig(inputFormat, specifiedBufferSize, outputChannels?.copyOf())
        currentSampleRate = if (inputFormat.sampleRate > 0) inputFormat.sampleRate else 48000
        currentChannelCount = if (inputFormat.channelCount > 0) inputFormat.channelCount else 2
        currentIsRawDsd = inputFormat.sampleMimeType == DsdFormat.RAW_DSD_MIME
        currentPcmEncoding = inputFormat.pcmEncoding
        val bps = if (currentIsRawDsd) {
            1
        } else {
            when (currentPcmEncoding) {
                C.ENCODING_PCM_16BIT -> 2
                C.ENCODING_PCM_24BIT -> 3
                C.ENCODING_PCM_32BIT, C.ENCODING_PCM_FLOAT -> 4
                else -> 2
            }
        }
        currentFrameBytes = bps * currentChannelCount
        pendingBufferStartUs = C.TIME_UNSET
        pendingBufferTotalFrames = 0
        val canUseBitPerfect = runCatching { bitPerfect.canAccept(inputFormat) }.getOrElse { error ->
            logWarn("Bit-perfect format check failed; using normal output", error)
            false
        }
        val target = if (canUseBitPerfect) {
            try {
                bitPerfect.configure(inputFormat, specifiedBufferSize, outputChannels)
                bitPerfect
            } catch (error: AudioSink.ConfigurationException) {
                logInfo("Using normal output: ${error.message}")
                normal.configure(inputFormat, specifiedBufferSize, outputChannels)
                normal
            }
        } else {
            normal.configure(inputFormat, specifiedBufferSize, outputChannels)
            normal
        }
        switchTo(target)
    }

    override fun handleBuffer(
        buffer: ByteBuffer,
        presentationTimeUs: Long,
        encodedAccessUnitCount: Int,
    ): Boolean {
        retiring?.let { outgoing ->
            try {
                outgoing.playToEndOfStream()
            } catch (error: AudioSink.WriteException) {
                if (outgoing === bitPerfect) {
                    logWarn("Retiring bit-perfect output failed; discarding tail", error)
                    runCatching { outgoing.reset() }
                    retiring = null
                    if (playing) active.play()
                    return@let
                }
                throw error
            }
            if (!outgoing.isEnded()) return false
            outgoing.reset()
            retiring = null
            if (playing) active.play()
        }
        val posBefore = buffer.position()
        val remBefore = buffer.remaining()
        if (remBefore > 0 && currentFrameBytes > 0 &&
            (pendingBufferStartUs == C.TIME_UNSET || presentationTimeUs != pendingBufferStartUs)
        ) {
            pendingBufferStartUs = presentationTimeUs
            pendingBufferTotalFrames = remBefore / currentFrameBytes
        }

        if (active !== bitPerfect) {
            if (bitPerfect.holdsNormalOutput()) return false
            val handled = active.handleBuffer(buffer, presentationTimeUs, encodedAccessUnitCount)
            if (handled) publishQueuedBufferEnd()
            return handled
        }

        val tapDup = if (!currentIsRawDsd && remBefore > 0 && SkiftAudioFftTap.shouldCaptureAudio()) {
            buffer.duplicate()
        } else {
            null
        }
        val handled = try {
            bitPerfect.handleBuffer(buffer, presentationTimeUs, encodedAccessUnitCount)
        } catch (error: AudioSink.InitializationException) {
            fallBackForPlayback(error)
            normal.handleBuffer(buffer, presentationTimeUs, encodedAccessUnitCount)
        } catch (error: AudioSink.WriteException) {
            fallBackForPlayback(error)
            normal.handleBuffer(buffer, presentationTimeUs, encodedAccessUnitCount)
        } catch (error: Throwable) {
            if (error is VirtualMachineError) throw error
            fallBackForPlayback(error)
            normal.handleBuffer(buffer, presentationTimeUs, encodedAccessUnitCount)
        }
        if (tapDup != null && active === bitPerfect) {
            val consumed = buffer.position() - posBefore
            if (consumed > 0) {
                tapDup.position(posBefore)
                tapDup.limit(posBefore + consumed)
                SkiftAudioFftTap.pushEncodedPcm(
                    tapDup,
                    currentPcmEncoding,
                    currentChannelCount,
                    currentSampleRate,
                )
            }
        }
        if (handled) publishQueuedBufferEnd()
        return handled
    }

    private fun publishQueuedBufferEnd() {
        val startUs = pendingBufferStartUs
        val frames = pendingBufferTotalFrames
        pendingBufferStartUs = C.TIME_UNSET
        pendingBufferTotalFrames = 0
        if (startUs != C.TIME_UNSET && frames > 0 && currentSampleRate > 0) {
            val durationUs = (frames.toLong() * 1_000_000L) / currentSampleRate.toLong()
            SkiftAudioFftTap.onSinkBufferQueued(startUs + durationUs, currentSampleRate)
        }
    }

    override fun playToEndOfStream() {
        retiring?.let { outgoing ->
            try {
                outgoing.playToEndOfStream()
            } catch (error: AudioSink.WriteException) {
                if (outgoing === bitPerfect) {
                    logWarn("Retiring bit-perfect output failed on end of stream", error)
                    runCatching { outgoing.reset() }
                    retiring = null
                    if (playing) active.play()
                    return@let
                }
                throw error
            }
            if (!outgoing.isEnded()) return
            outgoing.reset()
            retiring = null
            if (playing) active.play()
        }
        if (active !== bitPerfect) return active.playToEndOfStream()
        try {
            bitPerfect.playToEndOfStream()
        } catch (error: AudioSink.WriteException) {
            fallBackForEndOfStream(error)
        } catch (error: Throwable) {
            if (error is VirtualMachineError) throw error
            fallBackForEndOfStream(error)
        }
    }

    override fun isEnded(): Boolean = retiring == null && active.isEnded()

    override fun hasPendingData(): Boolean = retiring?.hasPendingData() == true || active.hasPendingData()

    override fun getCurrentPositionUs(sourceEnded: Boolean): Long {
        val sink = retiring ?: active
        val posUs = sink.getCurrentPositionUs(sourceEnded)
        if (posUs != AudioSink.CURRENT_POSITION_NOT_SET && posUs >= 0L) {
            val speed = runCatching { sink.playbackParameters.speed }.getOrDefault(1.0f)
            SkiftAudioFftTap.onSinkPlaybackPosition(posUs, speed, playing)
        }
        return posUs
    }

    override fun play() {
        playing = true
        SkiftAudioFftTap.onSinkPlayStateChanged(true)
        (retiring ?: active).play()
    }

    override fun pause() {
        playing = false
        SkiftAudioFftTap.onSinkPlayStateChanged(false)
        retiring?.pause()
        active.pause()
    }

    override fun flush() {
        pendingBufferStartUs = C.TIME_UNSET
        pendingBufferTotalFrames = 0
        SkiftAudioFftTap.onSinkFlush()
        retiring?.let { it.flush(); it.reset() }
        retiring = null
        active.flush()
    }

    override fun reset() {
        playing = false
        pendingBufferStartUs = C.TIME_UNSET
        pendingBufferTotalFrames = 0
        SkiftAudioFftTap.onSinkFlush()
        retiring?.reset()
        retiring = null
        normal.reset()
        bitPerfect.reset()
    }

    override fun release() {
        normal.release()
        bitPerfect.release()
    }

    override fun handleDiscontinuity() {
        pendingBufferStartUs = C.TIME_UNSET
        pendingBufferTotalFrames = 0
        SkiftAudioFftTap.onSinkFlush()
        active.handleDiscontinuity()
    }

    override fun supportsFormat(format: Format): Boolean =
        runCatching { bitPerfect.canAccept(format) }.getOrDefault(false) || normal.supportsFormat(format)

    /**
     * Answered for the exclusive output first: this is what tells a FLAC
     * decoder it may emit float, the only form in which Android's decoders
     * hand over a 24-bit sample intact.
     */
    override fun getFormatSupport(format: Format): Int =
        if (runCatching { bitPerfect.canAccept(format) }.getOrDefault(false)) {
            AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY
        } else {
            normal.getFormatSupport(format)
        }

    override fun getFormatOffloadSupport(format: Format): AudioOffloadSupport =
        normal.getFormatOffloadSupport(format)

    override fun getPlaybackParameters(): PlaybackParameters = active.playbackParameters

    override fun getSkipSilenceEnabled(): Boolean = active.skipSilenceEnabled

    override fun getAudioAttributes(): AudioAttributes? = normal.audioAttributes

    override fun setListener(listener: AudioSink.Listener) = both { it.setListener(listener) }
    override fun setPlayerId(playerId: PlayerId?) = both { it.setPlayerId(playerId) }
    override fun setClock(clock: Clock) = both { it.setClock(clock) }
    override fun setPlaybackParameters(playbackParameters: PlaybackParameters) =
        both { it.setPlaybackParameters(playbackParameters) }
    override fun setSkipSilenceEnabled(skipSilenceEnabled: Boolean) =
        both { it.setSkipSilenceEnabled(skipSilenceEnabled) }
    override fun setAudioAttributes(audioAttributes: AudioAttributes) = both { it.setAudioAttributes(audioAttributes) }
    override fun setAudioSessionId(audioSessionId: Int) = both { it.setAudioSessionId(audioSessionId) }
    override fun setAuxEffectInfo(auxEffectInfo: AuxEffectInfo) = both { it.setAuxEffectInfo(auxEffectInfo) }
    override fun setPreferredDevice(audioDeviceInfo: AudioDeviceInfo?) =
        both { it.setPreferredDevice(audioDeviceInfo) }
    override fun setOutputStreamOffsetUs(outputStreamOffsetUs: Long) =
        both { it.setOutputStreamOffsetUs(outputStreamOffsetUs) }
    override fun setVolume(volume: Float) = both { it.setVolume(volume) }
    override fun setOffloadMode(offloadMode: Int) = normal.setOffloadMode(offloadMode)
    override fun setOffloadDelayPadding(delayInFrames: Int, paddingInFrames: Int) =
        normal.setOffloadDelayPadding(delayInFrames, paddingInFrames)
    override fun enableTunnelingV21() = normal.enableTunnelingV21()
    override fun disableTunneling() = normal.disableTunneling()
    override fun getAudioTrackBufferSizeUs(): Long = (retiring ?: active).audioTrackBufferSizeUs

    private fun switchTo(target: AudioSink) {
        if (target === active) return
        val outgoing = active
        active = target
        if (outgoing.hasPendingData()) {
            retiring = outgoing
        } else {
            outgoing.reset()
            if (playing) target.play()
        }
    }

    private fun fallBackForPlayback(error: Throwable) {
        logWarn("Bit-perfect output failed; continuing on normal output", error)
        runCatching { bitPerfect.reset() }
        active = normal
        val cfg = lastConfig ?: return
        try {
            normal.configure(cfg.format, cfg.specifiedBufferSize, cfg.outputChannels)
            if (playing) normal.play()
        } catch (cfgError: AudioSink.ConfigurationException) {
            // MediaCodecAudioRenderer.processOutputBuffer does not catch ConfigurationException;
            // rethrow as InitializationException so ExoPlayer handles it without crashing the process.
            val initError = error as? AudioSink.InitializationException
            if (initError != null) {
                initError.addSuppressed(cfgError)
                throw initError
            }
            throw AudioSink.InitializationException(
                "Fallback audio sink configuration failed",
                0,
                cfg.format,
                /* isRecoverable = */ true,
                cfgError,
            )
        }
    }

    private fun fallBackForEndOfStream(error: Throwable) {
        logWarn("Bit-perfect output failed at end of stream; continuing on normal output", error)
        runCatching { bitPerfect.reset() }
        active = normal
        val cfg = lastConfig ?: return
        try {
            normal.configure(cfg.format, cfg.specifiedBufferSize, cfg.outputChannels)
            if (playing) normal.play()
        } catch (cfgError: AudioSink.ConfigurationException) {
            // MediaCodecAudioRenderer.renderToEndOfStream only catches WriteException.
            val writeError = error as? AudioSink.WriteException
            if (writeError != null) {
                writeError.addSuppressed(cfgError)
                throw writeError
            }
            throw AudioSink.WriteException(0, cfg.format, /* isRecoverable = */ true).apply {
                initCause(cfgError)
            }
        }
    }

    private inline fun both(action: (AudioSink) -> Unit) {
        action(normal)
        action(bitPerfect)
    }

    private fun logInfo(message: String) {
        try {
            Log.i(TAG, message)
        } catch (_: Throwable) {
        }
    }

    private fun logWarn(message: String, error: Throwable) {
        try {
            Log.w(TAG, message, error)
        } catch (_: Throwable) {
        }
    }

    private companion object {
        const val TAG = "BitPerfectRoutingSink"
    }
}
