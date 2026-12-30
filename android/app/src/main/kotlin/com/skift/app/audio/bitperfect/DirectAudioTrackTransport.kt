/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from ReChord v1.32.0.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect

import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRouting
import android.media.AudioTrack
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.annotation.RequiresApi
import java.nio.ByteBuffer

/** How a Direct PCM track is steered to its output device. */
internal enum class DirectRouting(val requiresReportedRoute: Boolean) {
    PINNED(requiresReportedRoute = true),
    USB(requiresReportedRoute = true),
    REQUESTED(requiresReportedRoute = true),
    SYSTEM(requiresReportedRoute = false);

    companion object {
        fun of(wired: Boolean, usbAttached: Boolean, competing: Boolean = false): DirectRouting = when {
            !wired -> if (competing) PINNED else USB
            usbAttached -> REQUESTED
            else -> SYSTEM
        }
    }
}

/**
 * Exact-rate, mixer-free PCM through Android's Direct AudioTrack path
 * (`AUDIO_OUTPUT_FLAG_DIRECT`) for Android 10+
 * DAPs and LG Quad DAC wired outputs:
 * - Respects [DeviceProfiles] (`depthOrder`, `progressTimeoutMs`, `allowFloatDirectPcm`)
 * - Keeps streaming buffer below AOSP's 100 ms `FLAG_DEEP_BUFFER` threshold (90 ms target)
 * - Rejects tracks downgraded onto `DEEP_BUFFER` / `FAST` mixers (`performanceMode != NONE`)
 * - Enforces live route verification (`routeVerified`) and playback-head progress watchdog
 *   (`progressTimeoutMs`) so silent or misrouted HAL tracks fail fast and fall back cleanly.
 */
@RequiresApi(29)
internal class DirectAudioTrackTransport private constructor(
    private val manager: AudioManager,
    private val device: AudioDeviceInfo,
    private val track: AudioTrack,
    override val sampleRate: Int,
    override val channelCount: Int,
    override val outputBits: Int,
    override val validBits: Int,
    override val wireIsFloat: Boolean,
    override val bufferSizeFrames: Long,
    private val routing: DirectRouting,
    private val progressTimeoutMs: Long,
    private val clockMs: () -> Long = SystemClock::elapsedRealtime,
) : BitPerfectTransport {

    override val driver = BitPerfectDriver.DIRECT_PCM
    override val deviceName: String =
        device.productName?.toString().orEmpty().ifBlank { "Wired Hi-Res DAC" }

    @Volatile private var failure: String? = null
    @Volatile override var routeVerified: Boolean = false
        private set
    private var routeReported = false
    private var playing = false
    private var acceptedFrames = 0L
    private var confirmedFrames = 0L
    private var previousHead = 0L
    private var headWrap = 0L
    private var startupDeadlineMs: Long? = null
    private var progressSinceMs: Long? = null

    private val frameBytes = channelCount * (outputBits / 8)

    private val deviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>) {
            if (removed.any { it.id == device.id }) {
                failure = "Wired Hi-Res device disconnected"
            }
        }
    }

    private val routingListener = AudioRouting.OnRoutingChangedListener {
        val routed = track.routedDevice
        if (routed != null && !acceptsRoute(routed)) {
            failure = "Direct PCM route changed"
        }
    }

    init {
        val handler = Handler(Looper.getMainLooper())
        manager.registerAudioDeviceCallback(deviceCallback, handler)
        track.addOnRoutingChangedListener(routingListener, handler)
    }

    private fun acceptsRoute(routed: AudioDeviceInfo): Boolean = when (routing) {
        DirectRouting.PINNED -> routed.id == device.id
        DirectRouting.USB -> routed.type == AudioDeviceInfo.TYPE_USB_DEVICE ||
            routed.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
            routed.type == AudioDeviceInfo.TYPE_USB_ACCESSORY
        DirectRouting.REQUESTED, DirectRouting.SYSTEM -> isWiredHiResDevice(routed)
    }

    override fun write(buffer: ByteBuffer): Int {
        pollWatchdog()
        failure?.let { throw BitPerfectTransportException(it) }
        val written = track.write(buffer, buffer.remaining(), AudioTrack.WRITE_NON_BLOCKING)
        if (written < 0) throw BitPerfectTransportException("Direct PCM write failed: $written")
        if (written > 0 && frameBytes > 0) {
            acceptedFrames += written / frameBytes
        }
        return written
    }

    override fun play() {
        failure?.let { throw BitPerfectTransportException(it) }
        track.play()
        if (track.playState != AudioTrack.PLAYSTATE_PLAYING) {
            failure = "Direct PCM start failed"
            throw BitPerfectTransportException(failure!!)
        }
        playing = true
        startupDeadlineMs = null
        progressSinceMs = null
        routeVerified = false
        routeReported = false
    }

    override fun pause() {
        playing = false
        if (track.playState == AudioTrack.PLAYSTATE_PLAYING) track.pause()
    }

    override fun flush() {
        pause()
        track.flush()
        acceptedFrames = 0L
        confirmedFrames = 0L
        previousHead = 0L
        headWrap = 0L
        startupDeadlineMs = null
        progressSinceMs = null
        routeVerified = false
        routeReported = false
    }

    override fun stop() {
        playing = false
        if (track.playState != AudioTrack.PLAYSTATE_STOPPED) track.stop()
    }

    override fun playedFrames(): Long {
        if (playing && failure == null) {
            runCatching { pollWatchdog() }
        }
        if (routeVerified) {
            updateConfirmed()
        }
        return confirmedFrames
    }

    private fun updateConfirmed() {
        val head = track.playbackHeadPosition.toLong() and 0xffff_ffffL
        if (head < previousHead && previousHead - head > 0x8000_0000L) headWrap += 1L shl 32
        previousHead = head
        val raw = headWrap + head
        confirmedFrames = maxOf(confirmedFrames, if (acceptedFrames > 0) raw.coerceAtMost(acceptedFrames) else raw)
    }

    /**
     * Exact Skift `AudioTrackTransportSession.pollPlaying` route & head-progress watchdog:
     * verifies the active routed device and ensures the hardware playback head actually
     * advances within [progressTimeoutMs] once audio has been written.
     */
    private fun pollWatchdog() {
        if (!playing || failure != null) return
        val now = clockMs()
        val routed = track.routedDevice
        if (routed != null && !acceptsRoute(routed)) {
            failure = "Direct PCM route changed"
            return
        }
        if (routed == null && routeReported) {
            failure = "Direct PCM route disappeared"
            return
        }
        if (routed != null) routeReported = true
        routeVerified = (routed != null) || !routing.requiresReportedRoute

        val before = confirmedFrames
        if (routeVerified) updateConfirmed()
        if (confirmedFrames >= acceptedFrames) {
            startupDeadlineMs = null
            progressSinceMs = null
            return
        }
        if (!routeVerified) {
            val deadline = startupDeadlineMs ?: (now + START_TIMEOUT_MS).also { startupDeadlineMs = it }
            if (now >= deadline) {
                failure = "Direct PCM route did not verify"
            }
        } else {
            startupDeadlineMs = null
            val since = progressSinceMs
            if (since == null || confirmedFrames > before) {
                progressSinceMs = now
            } else if (now - since >= progressTimeoutMs) {
                failure = "Direct PCM playback head stalled"
            }
        }
    }

    override fun release() {
        playing = false
        runCatching { track.removeOnRoutingChangedListener(routingListener) }
        runCatching { manager.unregisterAudioDeviceCallback(deviceCallback) }
        runCatching { track.release() }
    }

    companion object {
        private const val TAG = "DirectAudioTrack"
        private const val DEEP_BUFFER_THRESHOLD_MS = 100L
        private const val DIRECT_BUFFER_TARGET_MS = 90L
        private const val START_TIMEOUT_MS = 1_500L

        val ATTRIBUTES: AudioAttributes by lazy {
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()
        }

        internal fun isWiredHiResDevice(device: AudioDeviceInfo): Boolean =
            device.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                device.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                device.type == AudioDeviceInfo.TYPE_LINE_ANALOG ||
                device.type == AudioDeviceInfo.TYPE_LINE_DIGITAL ||
                device.type == AudioDeviceInfo.TYPE_AUX_LINE

        internal fun directBufferBytes(rate: Int, frameBytes: Int, minimumBytes: Int): Int {
            val frame = frameBytes.toLong().coerceAtLeast(1L)
            val deepBufferThreshold = (rate.toLong() * DEEP_BUFFER_THRESHOLD_MS / 1_000L) * frame
            val maxBelowDeepBuffer = ((deepBufferThreshold - frame) / frame).coerceAtLeast(1L) * frame
            val targetBytes = (rate.toLong() * DIRECT_BUFFER_TARGET_MS / 1_000L) * frame
            val minAligned = ((minimumBytes.toLong().coerceAtLeast(frame) + frame - 1L) / frame) * frame
            return if (minAligned <= maxBelowDeepBuffer) {
                minOf(maxOf(minAligned * 2L, targetBytes), maxBelowDeepBuffer).toInt()
            } else {
                minAligned.toInt()
            }
        }

        internal fun isMixerDowngraded(performanceMode: Int): Boolean =
            performanceMode != AudioTrack.PERFORMANCE_MODE_NONE

        internal fun orderedDepthsForProfile(
            sourceBits: Int,
            convert: Boolean,
            profile: DeviceProfile,
        ): List<Int> {
            val profileOrder = profile.depthOrder
            val exact = if (profileOrder != null) {
                profileOrder.filter { it >= sourceBits } + listOf(16, 24, 32).filter { it >= sourceBits && it !in profileOrder }
            } else {
                listOf(16, 24, 32).filter { it >= sourceBits }
            }
            val narrower = if (convert) {
                listOf(32, 24, 16).filter { it < sourceBits }
            } else {
                emptyList()
            }
            return (exact + narrower).distinct()
        }

        internal fun candidateEncodingsForBits(
            bits: Int,
            sdkInt: Int = Build.VERSION.SDK_INT,
            allowFloat: Boolean = true,
        ): List<Int> = when (bits) {
            16 -> listOf(AudioFormat.ENCODING_PCM_16BIT)
            24 -> if (sdkInt >= 31) {
                if (allowFloat) {
                    listOf(AudioFormat.ENCODING_PCM_24BIT_PACKED, AudioFormat.ENCODING_PCM_FLOAT)
                } else {
                    listOf(AudioFormat.ENCODING_PCM_24BIT_PACKED)
                }
            } else {
                if (allowFloat) listOf(AudioFormat.ENCODING_PCM_FLOAT) else emptyList()
            }
            32 -> if (sdkInt >= 31) listOf(AudioFormat.ENCODING_PCM_32BIT) else emptyList()
            else -> emptyList()
        }

        internal fun integerEncodingForBits(bits: Int, sdkInt: Int = Build.VERSION.SDK_INT): Int? =
            candidateEncodingsForBits(bits, sdkInt = sdkInt, allowFloat = false).firstOrNull()

        fun open(
            manager: AudioManager,
            rate: Int,
            channels: Int,
            sourceBits: Int,
            convert: Boolean,
            profile: DeviceProfile = DeviceProfiles.forWiredJack(),
        ): DirectAudioTrackTransport {
            val outputs = manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            val wired = outputs.firstOrNull(::isWiredHiResDevice)
                ?: throw BitPerfectTransportException("no_wired_output")
            val usbAttached = outputs.any {
                it.type == AudioDeviceInfo.TYPE_USB_DEVICE ||
                    it.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
                    it.type == AudioDeviceInfo.TYPE_USB_ACCESSORY
            }
            val routing = DirectRouting.of(wired = true, usbAttached = usbAttached)
            val forced = routing == DirectRouting.PINNED || routing == DirectRouting.REQUESTED

            val mask = if (channels == 1) AudioFormat.CHANNEL_OUT_MONO else AudioFormat.CHANNEL_OUT_STEREO
            val candidateDepths = orderedDepthsForProfile(sourceBits, convert, profile)
            val offered = wired.sampleRates.takeIf { it.isNotEmpty() }?.toList() ?: BitPerfectPcm.STANDARD_RATES
            val candidateRates = if (convert) {
                (listOf(rate) + BitPerfectPcm.rankRates(rate, offered).take(3)).distinct()
            } else {
                listOf(rate)
            }

            var lastError: Throwable? = null
            for (candRate in candidateRates) {
                for (bits in candidateDepths) {
                    val encodings = candidateEncodingsForBits(
                        bits = bits,
                        allowFloat = profile.allowFloatDirectPcm,
                    )
                    for (encoding in encodings) {
                        val isFloat = encoding == AudioFormat.ENCODING_PCM_FLOAT
                        val containerBits = if (isFloat) 32 else bits
                        val format = runCatching {
                            AudioFormat.Builder()
                                .setEncoding(encoding)
                                .setSampleRate(candRate)
                                .setChannelMask(mask)
                                .build()
                        }.getOrNull() ?: continue
                        if (!isDirectSupported(format)) continue

                        var built: AudioTrack? = null
                        try {
                            val minBytes = AudioTrack.getMinBufferSize(candRate, mask, encoding)
                            if (minBytes <= 0) continue
                            val frameBytes = channels * (containerBits / 8)
                            val bufferBytes = directBufferBytes(candRate, frameBytes, minBytes)
                            built = AudioTrack.Builder()
                                .setAudioAttributes(ATTRIBUTES)
                                .setAudioFormat(format)
                                .setTransferMode(AudioTrack.MODE_STREAM)
                                .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_NONE)
                                .setBufferSizeInBytes(bufferBytes)
                                .build()
                            if (forced) {
                                val accepted = built.setPreferredDevice(wired)
                                if (!accepted && routing == DirectRouting.PINNED) {
                                    built.release()
                                    continue
                                }
                                built.playbackHeadPosition
                            }
                            if (built.state != AudioTrack.STATE_INITIALIZED ||
                                built.sampleRate != candRate ||
                                built.audioFormat != encoding ||
                                built.channelCount != channels
                            ) {
                                built.release()
                                continue
                            }
                            if (isMixerDowngraded(built.performanceMode)) {
                                Log.w(TAG, "Rejecting Direct PCM ($candRate Hz/$bits-bit): routed to mixer")
                                built.release()
                                continue
                            }
                            built.setVolume(1f)
                            val transport = DirectAudioTrackTransport(
                                manager = manager,
                                device = wired,
                                track = built,
                                sampleRate = candRate,
                                channelCount = channels,
                                outputBits = containerBits,
                                validBits = bits,
                                wireIsFloat = isFloat,
                                bufferSizeFrames = built.bufferSizeInFrames.toLong(),
                                routing = routing,
                                progressTimeoutMs = profile.progressTimeoutMs,
                            )
                            Log.i(
                                TAG,
                                "Opened Direct Hi-Res PCM on ${wired.productName}: $candRate Hz/" +
                                    (if (isFloat) "32-bit float (24-bit)" else "$bits-bit") +
                                    " (routing=$routing, timeout=${profile.progressTimeoutMs}ms)",
                            )
                            built = null
                            return transport
                        } catch (error: Throwable) {
                            lastError = error
                            built?.let { runCatching { it.release() } }
                        }
                    }
                }
            }
            throw BitPerfectTransportException("exclusive_unavailable", lastError)
        }

        private fun isDirectSupported(format: AudioFormat): Boolean = runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                AudioManager.getDirectPlaybackSupport(format, ATTRIBUTES) !=
                    AudioManager.DIRECT_PLAYBACK_NOT_SUPPORTED
            } else {
                @Suppress("DEPRECATION")
                AudioTrack.isDirectPlaybackSupported(format, ATTRIBUTES)
            }
        }.getOrDefault(false)
    }
}
