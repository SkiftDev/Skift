/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from Mornye (https://github.com/mornyeapp/Mornye),
 * android/app/src/main/kotlin/com/zarz/mornye/UsbDirectPlayback.kt,
 * Copyright 2026 zarzet.
 * SPDX-License-Identifier: LGPL-3.0-only
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect.usb

import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbManager
import android.util.Log
import androidx.annotation.Keep
import com.skift.app.audio.bitperfect.BitPerfectDriver
import com.skift.app.audio.bitperfect.BitPerfectTransport
import com.skift.app.audio.bitperfect.BitPerfectTransportException
import com.skift.app.audio.bitperfect.DacVolume
import com.skift.app.audio.bitperfect.DsdTransportMode
import java.nio.ByteBuffer

/** JNI over `usb_transport.cpp`. Handles are opaque ids, never pointers. */
@Keep
internal object UsbDirectNative {
    @Volatile
    private var nativeLoaded: Boolean = false

    init {
        nativeLoaded = try {
            System.loadLibrary("skift_usb")
            true
        } catch (_: Throwable) {
            false
        }
    }

    fun ensureLoaded() {
        if (!nativeLoaded) {
            throw UnsatisfiedLinkError("libskift_usb.so unavailable")
        }
    }

    /** [candidates] holds [CANDIDATE_INTS] values per candidate, in preference order. */
    external fun open(fd: Int, candidates: IntArray): Long
    external fun chosen(handle: Long): Int
    external fun capacity(handle: Long): Int
    external fun write(handle: Long, data: ByteBuffer, offset: Int, count: Int): Int
    external fun setPlaying(handle: Long, playing: Boolean)
    external fun flush(handle: Long)
    external fun frames(handle: Long): Long
    external fun telemetry(handle: Long): LongArray?
    external fun control(handle: Long, input: Boolean, request: Int, value: Int, index: Int, data: ByteArray): ByteArray
    external fun close(handle: Long)

    const val CANDIDATE_INTS = 17

    fun encode(plans: List<UsbDescriptors.Plan>): IntArray = plans.flatMap { plan ->
        val a = plan.alternate
        val f = plan.format
        listOf(
            a.control, a.interface_, a.alternate, if (a.uac2) 1 else 0, a.clock,
            plan.data.address, plan.data.attributes, plan.data.maxPacket, plan.data.interval,
            if (plan.data.rateControl) 1 else 0,
            plan.feedback?.address ?: -1, plan.feedback?.maxPacket ?: 0,
            f.sampleRate, f.channels, f.subslot, f.bits, f.encoding.code,
        )
    }.toIntArray()
}

/**
 * The direct USB driver: Android grants permission and opens the device, and
 * a native worker drives its isochronous endpoint with libusb, detaching
 * Android's own USB audio driver for as long as the stream is open.
 *
 * Volume is the DAC's Feature Unit, never the samples. Before the first
 * transfer every controlled channel is brought down to at most -40 dB, and a
 * level the listener chose earlier on the same DAC is put back only as far as
 * the DAC's own knob now allows. On release the DAC is returned to the level
 * it had before the stream opened. A DAC with no usable volume control plays
 * only if the listener has explicitly allowed fixed-volume output.
 */
internal class UsbDirectTransport private constructor(
    private val connection: UsbDeviceConnection,
    private var handle: Long,
    override val usbDeviceId: Int,
    override val dacProfileKey: String,
    override val usbVolumeKey: String?,
    override val usbSoftwareVolumeKey: String?,
    override val deviceName: String,
    private val format: UsbDescriptors.OutputFormat,
    override val activeAlternate: Int,
    override val activeClockId: Int,
    private val volumeControl: UsbVolume.Volume?,
    override val isSoftwareVolume: Boolean,
) : DirectUsbTransport {

    override val driver = BitPerfectDriver.USB_DIRECT
    override val sampleRate = format.sampleRate
    override val channelCount = format.channels

    /** Samples are written left-aligned in the endpoint's container. */
    override val outputBits = format.subslot * 8
    override val validBits = format.bits
    override val bufferSizeFrames: Long = UsbDirectNative.capacity(handle).toLong()

    @Volatile private var failure: String? = null
    private var lastFrames = 0L

    private val control: UsbControl = UsbControl { input, request, value, index, data ->
        val reply = UsbDirectNative.control(handle, input, request, value, index, data)
        if (input && reply.isNotEmpty()) {
            reply.copyInto(data, endIndex = minOf(reply.size, data.size))
        }
    }

    override val volume: UsbVolume.Snapshot? get() = volumeControl?.snapshot

    /** Called off the playback thread; the native worker serializes it with streaming. */
    override fun setVolume(db: Double): UsbVolume.Snapshot {
        val volume = volumeControl ?: throw IllegalStateException("USB hardware volume unavailable")
        return synchronized(volume) { volume.set(control, db) }
    }

    override fun markDetached() {
        failure = "USB disconnected"
    }

    override fun write(buffer: ByteBuffer): Int {
        val count = call { UsbDirectNative.write(handle, buffer, buffer.position(), minOf(buffer.remaining(), MAX_WRITE)) }
        buffer.position(buffer.position() + count)
        return count
    }

    override fun play() = call { UsbDirectNative.setPlaying(handle, true) }

    override fun pause() = call { UsbDirectNative.setPlaying(handle, false) }

    override fun flush() {
        call { UsbDirectNative.flush(handle) }
        lastFrames = 0
    }

    /** The queue runs dry and the worker pads with silence that is not counted as played. */
    override fun stop() = Unit

    data class LiveTelemetry(
        val framesDelivered: Long = 0L,
        val lostFrames: Long = 0L,
        val underruns: Long = 0L,
        val shortUrbs: Long = 0L,
        val activeUrbsInFlight: Int = 0,
        val feedbackHz: Double = 0.0,
        val uacVersion: Int = 0,
        val syncType: Int = 0,
        val clockVerified: Boolean = false,
        val hasFeedbackEndpoint: Boolean = false,
        val feedbackLocked: Boolean = false,
        val hostPacedFallback: Boolean = false,
        val payloadVerified: Boolean = false,
        val streamElapsedMs: Long = 0L,
        val pacingModeOverride: String? = null,
        val blockerOverride: String? = null,
        val dsdMode: DsdTransportMode = DsdTransportMode.NONE,
        val dsdBitRate: Int? = null,
        val feedbackPpmCurrent: Double = 0.0,
        val feedbackPpmJitter: Double = 0.0,
        val feedbackPpmHistory: List<Double> = emptyList(),
        val effectiveRateHz: Double = 0.0,
        val lastTurnaroundUs: Long = 0L,
        val maxTurnaroundUs: Long = 0L,
    ) {
        val pacingMode: String
            get() = pacingModeOverride ?: when (syncType) {
                1 -> when {
                    hostPacedFallback || !hasFeedbackEndpoint -> "Host-paced"
                    feedbackLocked -> "Explicit (locked)"
                    else -> "Explicit (syncing)"
                }
                2 -> "Adaptive"
                3 -> "Synchronous"
                else -> "USB paced"
            }

        /**
         * Strict runtime USB hardware verification blocker.
         * Null means every runtime bus check passed: verified 1:1 hardware bit-perfect.
         */
        fun verificationBlocker(
            dacLimited: Boolean,
            softwareGainAttenuated: Boolean,
        ): String? = when {
            lostFrames > 0L -> "LOST_FRAMES"
            dacLimited -> "FORMAT_CHANGED"
            softwareGainAttenuated -> "SOFTWARE_GAIN"
            blockerOverride != null -> blockerOverride.takeIf { it.isNotEmpty() }
            !clockVerified -> "CLOCK_UNVERIFIED"
            syncType == 1 && (hostPacedFallback || !hasFeedbackEndpoint) -> "UNSYNCHRONIZED_ASYNC"
            syncType == 1 && hasFeedbackEndpoint && !feedbackLocked -> "FEEDBACK_UNLOCKED"
            framesDelivered <= 0L -> "NO_STREAM"
            !payloadVerified -> "PAYLOAD_UNVERIFIED"
            else -> null
        }
    }

    override fun liveTelemetry(): LiveTelemetry? {
        if (handle == 0L || failure != null) return null
        val raw = runCatching { UsbDirectNative.telemetry(handle) }.getOrNull() ?: return null
        if (raw.size < 10) return null
        val flags = raw[8].toInt()
        return LiveTelemetry(
            framesDelivered = raw[0].coerceAtLeast(0L),
            lostFrames = raw[1].coerceAtLeast(0L),
            underruns = raw[2].coerceAtLeast(0L),
            shortUrbs = raw[3].coerceAtLeast(0L),
            activeUrbsInFlight = raw[4].toInt().coerceAtLeast(0),
            feedbackHz = raw[5].toDouble() / 1000.0,
            uacVersion = raw[6].toInt(),
            syncType = raw[7].toInt(),
            clockVerified = (flags and 1) != 0,
            hasFeedbackEndpoint = (flags and 2) != 0,
            feedbackLocked = (flags and 4) != 0,
            hostPacedFallback = (flags and 8) != 0,
            payloadVerified = (flags and 16) != 0,
            streamElapsedMs = raw[9].coerceAtLeast(0L),
        )
    }

    override fun playedFrames(): Long {
        if (handle == 0L || failure != null) return lastFrames
        lastFrames = maxOf(lastFrames, runCatching { UsbDirectNative.frames(handle) }.getOrDefault(lastFrames))
        return lastFrames
    }

    override fun release() {
        if (handle != 0L && failure == null) {
            volumeControl?.let { volume -> runCatching { synchronized(volume) { volume.restore(control) } } }
        }
        if (handle != 0L) runCatching { UsbDirectNative.close(handle) }
        handle = 0
        runCatching { connection.close() }
    }

    private inline fun <T> call(block: () -> T): T {
        failure?.let { throw BitPerfectTransportException(it) }
        return try {
            block()
        } catch (error: IllegalStateException) {
            failure = error.message ?: "USB output failed"
            throw BitPerfectTransportException(failure!!, error)
        } catch (error: LinkageError) {
            failure = error.message ?: "USB native bridge unavailable"
            throw BitPerfectTransportException(failure!!, error)
        }
    }

    companion object {
        private const val MAX_WRITE = 256 * 1024

        fun open(
            manager: UsbManager,
            device: UsbDevice,
            rate: Int,
            channels: Int,
            sourceBits: Int,
            convert: Boolean,
            allowFixedVolume: Boolean,
            rememberedDb: Double?,
        ): UsbDirectTransport {
            val connection = manager.openDevice(device) ?: throw BitPerfectTransportException("cannot_open_usb")
            var handle = 0L
            try {
                val raw = connection.rawDescriptors ?: throw BitPerfectTransportException("no_descriptors")
                val plans = plans(raw, rate, channels, sourceBits, convert)
                if (plans.isEmpty()) throw BitPerfectTransportException("format")
                UsbDirectNative.ensureLoaded()
                handle = UsbDirectNative.open(connection.fileDescriptor, UsbDirectNative.encode(plans))
                val chosenIndex = UsbDirectNative.chosen(handle)
                val plan = plans.getOrNull(chosenIndex) ?: throw BitPerfectTransportException("unsupported")
                val opened = handle
                val control = UsbControl { input, request, value, index, data ->
                    val reply = UsbDirectNative.control(opened, input, request, value, index, data)
                    if (input && reply.isNotEmpty()) {
                        reply.copyInto(data, endIndex = minOf(reply.size, data.size))
                    }
                }
                // Startup attenuation happens inside Volume.open, before any audio.
                val volume = UsbVolume.feature(raw, plan.alternate.control, plan.alternate.terminal, channels)
                    ?.let { feature -> runCatching { UsbVolume.Volume.open(control, feature) }.getOrNull() }
                // When the DAC has no usable hardware Feature Unit and Fixed 100% is OFF,
                // engage safe in-app Direct USB software attenuation instead of failing or blasting 0 dBFS.
                val useSoftwareVolume = volume == null && !allowFixedVolume
                if (volume != null) {
                    val snapshot = volume.snapshot
                    // Default hardware volume to comfortable medium (50%, capped at -24 dB)
                    // when no previous user level is remembered so headphones never blast full scale.
                    val mediumDb = minOf(DacVolume.dbOf(snapshot, 0.50f), -24.0)
                    val desiredDb = rememberedDb ?: mediumDb
                    val target = minOf(maxOf(desiredDb, snapshot.minDb), snapshot.restoreLimitDb)
                    try {
                        volume.set(control, target)
                    } catch (error: Throwable) {
                        runCatching { volume.restore(control) }
                        throw BitPerfectTransportException("volume_restore", error)
                    }
                }
                Log.i(
                    "UsbDirectTransport",
                    "Opened ${device.productName}: rate=${plan.format.sampleRate} bits=${plan.format.bits} " +
                        "hwVol=${volume != null} swVol=$useSoftwareVolume allowFixed=$allowFixedVolume",
                )
                return UsbDirectTransport(
                    connection = connection,
                    handle = handle,
                    usbDeviceId = device.deviceId,
                    dacProfileKey = UsbDacProfileStore.keyFor(device),
                    usbVolumeKey = runCatching { UsbVolumeIdentity.stableKey(device.serialNumber) }.getOrNull(),
                    usbSoftwareVolumeKey = runCatching {
                        UsbVolumeIdentity.stableKey(device.serialNumber)
                            ?: "vidpid:${device.vendorId}:${device.productId}"
                    }.getOrNull(),
                    deviceName = device.productName?.takeIf { it.isNotBlank() } ?: "USB audio",
                    format = plan.format,
                    activeAlternate = plan.alternate.alternate,
                    activeClockId = plan.alternate.clock,
                    volumeControl = volume,
                    isSoftwareVolume = useSoftwareVolume,
                )
            } catch (error: Throwable) {
                if (error is VirtualMachineError) throw error
                if (handle != 0L) runCatching { UsbDirectNative.close(handle) }
                runCatching { connection.close() }
                throw error as? BitPerfectTransportException ?: BitPerfectTransportException("unsupported", error)
            }
        }

        /** Every way the attached DAC could carry this stream, best first; only unchanged without [convert]. */
        fun plans(raw: ByteArray, rate: Int, channels: Int, sourceBits: Int, convert: Boolean): List<UsbDescriptors.Plan> {
            val device = try {
                UsbDescriptors.parse(raw)
            } catch (_: UsbDescriptors.MalformedDescriptorException) {
                return emptyList()
            }
            return UsbDescriptors.dacFormats(device, rate, channels, sourceBits, convert)
                .mapNotNull { (alternate, format) -> UsbDescriptors.plan(alternate, format) }
                .take(32)
        }
    }
}
