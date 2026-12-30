/*
 * Copyright (C) 2026 ReChord Project
 * Adapted from ReChord v1.32.0 under GNU GPL version 3.
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect.usb

import android.content.Context
import android.hardware.usb.UsbDevice
import android.os.Build
import com.skift.app.audio.bitperfect.BitPerfectTransportException
import com.skift.app.audio.bitperfect.DsdTransportMode
import dev.usbdac.AltFormat
import dev.usbdac.AsyncFallbackPolicy
import dev.usbdac.ClockReadbackPolicy
import dev.usbdac.DacCapabilities
import dev.usbdac.DacConfig
import dev.usbdac.DacDeviceInfo
import dev.usbdac.DacErrorCode
import dev.usbdac.DacException
import dev.usbdac.DacPlaybackOpenException
import dev.usbdac.DacPlaybackPreparation
import dev.usbdac.DacSession
import dev.usbdac.HandBack
import dev.usbdac.PendingUsbConfigurationRestore
import dev.usbdac.PlaybackConfigurationFallback
import dev.usbdac.QuirkPolicy
import dev.usbdac.StartupVolume
import dev.usbdac.StreamRequest
import dev.usbdac.UsbDac
import dev.usbdac.DacVolume as UsbdacVolume
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Guards loading `libusbdac.so` (Rust `usbdac-core` v0.2.6) so startup and
 * fallback playback never crash with `UnsatisfiedLinkError`.
 */
internal object UsbdacNativeGuard {
    val available: Boolean by lazy {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            runCatching { System.loadLibrary("usbdac") }.isSuccess
    }
}

/** Lightweight per-DAC DSD summary persisted across cold attaches and restarts. */
internal data class PersistedDsdCapabilities(
    val channels: Set<Int>,
    val nativeDsdBitRates: Set<Int>,
    val dopMaxDsdBitRate: Int?,
) {
    fun encode(): String = buildString {
        append("ch=").append(channels.sorted().joinToString(","))
        append(";native=").append(nativeDsdBitRates.sorted().joinToString(","))
        dopMaxDsdBitRate?.takeIf { it > 0 }?.let { append(";dop=").append(it) }
    }

    companion object {
        fun from(capabilities: DacCapabilities): PersistedDsdCapabilities = PersistedDsdCapabilities(
            channels = capabilities.channelCounts.filter { it in 1..2 }.toSet(),
            nativeDsdBitRates = if (capabilities.supportsNativeDsd) {
                capabilities.nativeDsdBitRates.filter { it > 0 }.toSet()
            } else {
                emptySet()
            },
            dopMaxDsdBitRate = capabilities.dopMaxDsdBitRate?.takeIf { capabilities.supportsDop && it > 0 },
        )

        fun decode(encoded: String?): PersistedDsdCapabilities? {
            if (encoded.isNullOrBlank()) return null
            var channels: Set<Int> = emptySet()
            var nativeRates: Set<Int> = emptySet()
            var dopMax: Int? = null
            var sawChannels = false
            for (part in encoded.split(';')) {
                when {
                    part.startsWith("ch=") -> {
                        sawChannels = true
                        channels = part.substringAfter("ch=")
                            .split(',')
                            .mapNotNullTo(LinkedHashSet()) { it.toIntOrNull()?.takeIf { ch -> ch in 1..2 } }
                    }
                    part.startsWith("native=") -> {
                        nativeRates = part.substringAfter("native=")
                            .split(',')
                            .mapNotNullTo(LinkedHashSet()) { it.toIntOrNull()?.takeIf { rate -> rate > 0 } }
                    }
                    part.startsWith("dop=") -> {
                        dopMax = part.substringAfter("dop=").toIntOrNull()?.takeIf { it > 0 }
                    }
                }
            }
            if (!sawChannels) return null
            return PersistedDsdCapabilities(channels, nativeRates, dopMax)
        }
    }
}

/**
 * Single owner of `dev.usbdac` configuration mapping, cached per-attachment
 * [DacCapabilities], persisted cold-start DSD capabilities, UAC3 legacy
 * configuration restore cleanup, and safe `UsbDac.open` / volume snapshot
 * translation ().
 */
internal object UsbdacSessionHost {

    private const val PREFS_DSD_CAPS = "skift_usbdac_dsd_caps"

    /** Startup attenuation cap in dB: matches Skift ear-safety rule. */
    const val STARTUP_CAP_DB = -40.0

    /** Balanced 1,000 ms in-memory ring depth for glitch-free multitasking. */
    const val RING_TARGET_MS = 1_000

    private val capabilitiesByDeviceId = ConcurrentHashMap<Int, DacCapabilities>()
    private val userConfirmedDbByDeviceId = ConcurrentHashMap<Int, Double>()
    private val uac3LegacyRejectedByDeviceId = ConcurrentHashMap<Int, MutableSet<String>>()

    internal interface PendingCleanupHandle {
        val isReady: Boolean
        fun finish(): Boolean
    }

    private class PendingCleanupEntry(val cleanup: PendingCleanupHandle) {
        var finished: Boolean = false
    }

    private val pendingCleanupsByDeviceId = ConcurrentHashMap<Int, PendingCleanupEntry>()
    private val lastCleanupErrorByDeviceId = ConcurrentHashMap<Int, DacException>()

    private val cleanupExecutor by lazy {
        Executors.newSingleThreadScheduledExecutor { task ->
            Thread(task, "Skift-usbdac-cleanup").apply { isDaemon = true }
        }
    }

    fun cachedCapabilities(deviceId: Int): DacCapabilities? = capabilitiesByDeviceId[deviceId]

    fun rememberCapabilities(
        deviceId: Int,
        capabilities: DacCapabilities,
        context: Context? = null,
        device: UsbDevice? = null,
    ) {
        capabilitiesByDeviceId[deviceId] = capabilities
        if (context != null && device != null) {
            val key = "${device.vendorId}:${device.productId}"
            val encoded = PersistedDsdCapabilities.from(capabilities).encode()
            runCatching {
                context.applicationContext
                    .getSharedPreferences(PREFS_DSD_CAPS, Context.MODE_PRIVATE)
                    .edit()
                    .putString(key, encoded)
                    .apply()
            }
        }
    }

    fun persistedDsdCapabilities(context: Context, device: UsbDevice): PersistedDsdCapabilities? {
        val key = "${device.vendorId}:${device.productId}"
        val raw = runCatching {
            context.applicationContext
                .getSharedPreferences(PREFS_DSD_CAPS, Context.MODE_PRIVATE)
                .getString(key, null)
        }.getOrNull()
        return PersistedDsdCapabilities.decode(raw)
    }

    fun userConfirmedVolumeDb(deviceId: Int): Double? = userConfirmedDbByDeviceId[deviceId]

    fun noteUserConfirmedVolumeDb(deviceId: Int, db: Double) {
        if (db.isFinite()) userConfirmedDbByDeviceId[deviceId] = db
    }

    fun onDetached(deviceId: Int) {
        capabilitiesByDeviceId.remove(deviceId)
        userConfirmedDbByDeviceId.remove(deviceId)
        uac3LegacyRejectedByDeviceId.remove(deviceId)
        lastCleanupErrorByDeviceId.remove(deviceId)
        pendingCleanupsByDeviceId[deviceId]?.let { entry ->
            cleanupExecutor.execute {
                runCatching { tryFinishEntry(deviceId, entry, recordError = false) }
                pendingCleanupsByDeviceId.remove(deviceId, entry)
            }
        }
    }

    fun describe(device: UsbDevice): DacDeviceInfo? {
        if (!UsbdacNativeGuard.available) return null
        return runCatching { UsbDac.describe(device) }.getOrNull()
    }

    fun nativeVersion(): String? {
        if (!UsbdacNativeGuard.available) return null
        return runCatching { UsbDac.nativeVersion }.getOrNull()?.takeIf(String::isNotBlank)
    }

    internal fun isUac3LegacyRejected(deviceId: Int, rate: Int, channels: Int, sourceBits: Int): Boolean =
        uac3LegacyRejectedByDeviceId[deviceId]?.contains("$rate:$channels:$sourceBits") == true

    internal fun noteUac3LegacyRejected(deviceId: Int, rate: Int, channels: Int, sourceBits: Int) {
        uac3LegacyRejectedByDeviceId
            .computeIfAbsent(deviceId) { ConcurrentHashMap.newKeySet() }
            .add("$rate:$channels:$sourceBits")
    }

    internal fun registerPendingCleanup(deviceId: Int, cleanup: PendingUsbConfigurationRestore) {
        val entry = PendingCleanupEntry(
            object : PendingCleanupHandle {
                override val isReady: Boolean get() = cleanup.isReady
                override fun finish(): Boolean = cleanup.finish()
            },
        )
        lastCleanupErrorByDeviceId.remove(deviceId)
        pendingCleanupsByDeviceId[deviceId] = entry
        scheduleCleanupPoll(deviceId, entry, remainingAttempts = 100)
    }

    private fun tryFinishEntry(deviceId: Int, entry: PendingCleanupEntry, recordError: Boolean): Boolean {
        synchronized(entry) {
            if (entry.finished) {
                pendingCleanupsByDeviceId.remove(deviceId, entry)
                return true
            }
            if (!entry.cleanup.isReady) return false
            return try {
                if (entry.cleanup.finish()) {
                    entry.finished = true
                    pendingCleanupsByDeviceId.remove(deviceId, entry)
                    true
                } else {
                    false
                }
            } catch (error: DacException) {
                entry.finished = true
                pendingCleanupsByDeviceId.remove(deviceId, entry)
                if (recordError) lastCleanupErrorByDeviceId[deviceId] = error
                throw error
            }
        }
    }

    internal fun awaitPendingCleanup(
        deviceId: Int,
        timeoutMs: Long = 1_500L,
        pollStepMs: Long = 25L,
    ): Boolean {
        lastCleanupErrorByDeviceId.remove(deviceId)?.let { throw mapException(it) }
        val entry = pendingCleanupsByDeviceId[deviceId] ?: return true
        val deadlineNs = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(timeoutMs.coerceAtLeast(0L))
        while (true) {
            lastCleanupErrorByDeviceId.remove(deviceId)?.let { throw mapException(it) }
            if (pendingCleanupsByDeviceId[deviceId] !== entry) {
                lastCleanupErrorByDeviceId.remove(deviceId)?.let { throw mapException(it) }
                return !pendingCleanupsByDeviceId.containsKey(deviceId)
            }
            try {
                if (tryFinishEntry(deviceId, entry, recordError = false)) return true
            } catch (error: DacException) {
                throw mapException(error)
            }
            if (System.nanoTime() >= deadlineNs) return false
            try {
                Thread.sleep(pollStepMs.coerceAtLeast(1L))
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
                return false
            }
        }
    }

    private fun scheduleCleanupPoll(
        deviceId: Int,
        entry: PendingCleanupEntry,
        remainingAttempts: Int,
    ) {
        if (remainingAttempts <= 0) return
        cleanupExecutor.schedule(
            {
                if (pendingCleanupsByDeviceId[deviceId] !== entry) return@schedule
                try {
                    if (!tryFinishEntry(deviceId, entry, recordError = true)) {
                        scheduleCleanupPoll(deviceId, entry, remainingAttempts - 1)
                    }
                } catch (_: DacException) {
                    // Captured in lastCleanupErrorByDeviceId.
                } catch (_: Throwable) {
                    pendingCleanupsByDeviceId.remove(deviceId, entry)
                }
            },
            100L,
            TimeUnit.MILLISECONDS,
        )
    }

    private fun ensureNoPendingCleanup(deviceId: Int) {
        lastCleanupErrorByDeviceId.remove(deviceId)?.let { throw mapException(it) }
        val entry = pendingCleanupsByDeviceId[deviceId] ?: return
        try {
            if (tryFinishEntry(deviceId, entry, recordError = false)) return
        } catch (error: DacException) {
            throw mapException(error)
        }
        throw BitPerfectTransportException("usb_closing")
    }

    /**
     * Exact Skift balanced `DacConfig`:
     * - 1,000 ms target / 1,500 ms capacity ring buffer, 30 ms bus queue (15 x 2 ms URBs)
     * - Full clock readback + explicit/implicit feedback attempted first (`VERIFIED` when confirmed)
     * - Graceful fallback on quirky dongles (reported honestly as `Direct Output` / `DIRECT_UNVERIFIED`)
     * - Verified ALSA quirk policy + `-40 dB` startup ear-safety attenuation + `HandBack.RESTORE_ORIGINAL`
     */
    fun buildConfig(
        requireHardwareVolume: Boolean,
        strictClockVerification: Boolean = false,
        extendedQuirks: Boolean = false,
        startupCapDb: Double = STARTUP_CAP_DB,
        keepDacParked: Boolean = false,
    ): DacConfig = DacConfig(
        bufferTargetMs = RING_TARGET_MS,
        bufferCapacityMs = 1_500,
        startThresholdMs = 100,
        requireVerifiedRate = strictClockVerification,
        allowUnsynchronizedAsync = !strictClockVerification,
        asyncFallbackPolicy = if (strictClockVerification) {
            AsyncFallbackPolicy.FORBID
        } else {
            AsyncFallbackPolicy.FULL_SPEED_UAC1
        },
        clockReadbackPolicy = if (strictClockVerification) {
            ClockReadbackPolicy.REQUIRE_VERIFIED
        } else {
            ClockReadbackPolicy.ALLOW_UNUSABLE_AFTER_SUCCESSFUL_SET
        },
        quirkPolicy = if (extendedQuirks) QuirkPolicy.SOURCE_BACKED else QuirkPolicy.VERIFIED_ONLY,
        busQueueMs = 30,
        transfersInFlight = 15,
        transferPeriodUs = 2_000,
        startupVolume = StartupVolume.Attenuate(startupCapDb.coerceIn(-80.0, 0.0)),
        requireHardwareVolume = requireHardwareVolume,
        captureFeedbackTrace = false,
        handBack = if (keepDacParked) HandBack.KEEP else HandBack.RESTORE_ORIGINAL,
        cancelInFlightOnFlush = true,
        adaptiveQueue = false,
    )

    fun openSession(
        context: Context,
        device: UsbDevice,
        requireHardwareVolume: Boolean,
        startupCapDb: Double = STARTUP_CAP_DB,
        keepDacParked: Boolean = false,
    ): DacSession {
        if (!UsbdacNativeGuard.available) {
            throw BitPerfectTransportException("unsupported")
        }
        ensureNoPendingCleanup(device.deviceId)
        val info = UsbDac.describe(device)
            ?: throw BitPerfectTransportException("no_usb")
        val config = buildConfig(
            requireHardwareVolume = requireHardwareVolume,
            startupCapDb = startupCapDb,
            keepDacParked = keepDacParked,
        )
        return try {
            val session = UsbDac.open(context.applicationContext, info, config)
            rememberCapabilities(device.deviceId, session.capabilities, context, device)
            session
        } catch (error: DacException) {
            throw mapException(error)
        } catch (error: Throwable) {
            throw BitPerfectTransportException(error.message ?: "usb_open_failed", error)
        }
    }

    fun openPlaybackWithLegacyFallback(
        context: Context,
        device: UsbDevice,
        request: StreamRequest,
        requireHardwareVolume: Boolean,
        startupCapDb: Double = STARTUP_CAP_DB,
        keepDacParked: Boolean = false,
    ): DacPlaybackPreparation {
        if (!UsbdacNativeGuard.available) {
            throw BitPerfectTransportException("unsupported")
        }
        ensureNoPendingCleanup(device.deviceId)
        val info = UsbDac.describe(device)
            ?: throw BitPerfectTransportException("no_usb")
        val config = buildConfig(
            requireHardwareVolume = requireHardwareVolume,
            startupCapDb = startupCapDb,
            keepDacParked = keepDacParked,
        )
        return try {
            val prep = UsbDac.openPlaybackForRequest(
                context = context.applicationContext,
                device = info,
                request = request,
                config = config,
                configurationId = null,
                fallback = PlaybackConfigurationFallback.LEGACY_FIRST_IF_DESCRIPTOR_INCOMPATIBLE,
            )
            rememberCapabilities(device.deviceId, prep.session.capabilities, context, device)
            prep
        } catch (error: DacPlaybackOpenException) {
            registerPendingCleanup(device.deviceId, error.pendingCleanup)
            val failure = error.failure
            if (failure is DacException) throw mapException(failure)
            throw BitPerfectTransportException(failure.message ?: "usb_open_failed", failure)
        } catch (error: DacException) {
            throw mapException(error)
        } catch (error: Throwable) {
            throw BitPerfectTransportException(error.message ?: "usb_open_failed", error)
        }
    }

    /**
     * Resolves raw DSD transport mode for ([dsdBitRate], [channels]) from the
     * DAC's cached `dev.usbdac` capabilities (prefers Native DSD64–512 when
     * advertised, otherwise DoP DSD64–256, else `NONE` for 176.4 kHz PCM).
     */
    fun resolveDsdMode(
        capabilities: DacCapabilities?,
        dsdBitRate: Int,
        channels: Int,
        preference: DacDsdPreference = DacDsdPreference.AUTO,
    ): DsdTransportMode {
        val caps = capabilities ?: return DsdTransportMode.NONE
        return resolveDsdMode(
            channelsAvailable = caps.channelCounts,
            nativeDsdBitRates = if (caps.supportsNativeDsd) caps.nativeDsdBitRates else emptyList(),
            dopMaxDsdBitRate = caps.dopMaxDsdBitRate?.takeIf { caps.supportsDop },
            dsdBitRate = dsdBitRate,
            channels = channels,
            preference = preference,
        )
    }

    fun resolveDsdMode(
        capabilities: PersistedDsdCapabilities?,
        dsdBitRate: Int,
        channels: Int,
        preference: DacDsdPreference = DacDsdPreference.AUTO,
    ): DsdTransportMode {
        val caps = capabilities ?: return DsdTransportMode.NONE
        return resolveDsdMode(
            channelsAvailable = caps.channels,
            nativeDsdBitRates = caps.nativeDsdBitRates,
            dopMaxDsdBitRate = caps.dopMaxDsdBitRate,
            dsdBitRate = dsdBitRate,
            channels = channels,
            preference = preference,
        )
    }

    private fun resolveDsdMode(
        channelsAvailable: Collection<Int>,
        nativeDsdBitRates: Collection<Int>,
        dopMaxDsdBitRate: Int?,
        dsdBitRate: Int,
        channels: Int,
        preference: DacDsdPreference,
    ): DsdTransportMode {
        if (preference == DacDsdPreference.PCM_ONLY) return DsdTransportMode.NONE
        if (dsdBitRate <= 0 || channels !in 1..2) return DsdTransportMode.NONE
        if (channels !in channelsAvailable) return DsdTransportMode.NONE
        val nativeOk = dsdBitRate in nativeDsdBitRates
        val dopOk = (dopMaxDsdBitRate ?: 0) >= dsdBitRate
        return when (preference) {
            DacDsdPreference.AUTO -> when {
                nativeOk -> DsdTransportMode.NATIVE_DSD
                dopOk -> DsdTransportMode.DOP
                else -> DsdTransportMode.NONE
            }
            DacDsdPreference.NATIVE_ONLY -> if (nativeOk) DsdTransportMode.NATIVE_DSD else DsdTransportMode.NONE
            DacDsdPreference.DOP_ONLY -> if (dopOk) DsdTransportMode.DOP else DsdTransportMode.NONE
            DacDsdPreference.PCM_ONLY -> DsdTransportMode.NONE
        }
    }

    /**
     * Builds the structured "USB X-Ray" hardware descriptor snapshot straight
     * from `dev.usbdac`'s parsed UAC 1/2/3 topology and active stream state.
     */
    fun buildUsbXray(
        info: DacDeviceInfo,
        capabilities: DacCapabilities,
        format: dev.usbdac.StreamFormat,
        stats: dev.usbdac.DacStreamStats?,
        volume: UsbdacVolume?,
        dacKey: String,
        keepDacParked: Boolean,
    ): Map<String, Any?> {
        val altRows = capabilities.altSettings.take(16).map { alt ->
            linkedMapOf<String, Any?>(
                "interfaceNumber" to alt.interfaceNumber,
                "altSetting" to alt.altSetting,
                "endpointHex" to "0x${(alt.endpointAddress and 0xFF).toString(16).padStart(2, '0').uppercase()}",
                "format" to alt.format.name,
                "channels" to alt.channels,
                "validBits" to alt.validBits,
                "subslotBits" to (alt.subslotBytes * 8),
                "syncType" to alt.syncType.name,
                "pacing" to (alt.pacing?.description ?: ""),
                "maxPacketBytes" to alt.maxPacketBytes,
                "serviceIntervalUs" to alt.serviceIntervalUs,
                "feedbackEndpointHex" to alt.feedbackEndpoint?.let {
                    "0x${(it and 0xFF).toString(16).padStart(2, '0').uppercase()}"
                },
                "sampleRates" to alt.sampleRates.sorted(),
            )
        }
        val volRange = volume?.range ?: capabilities.volume
        return linkedMapOf(
            "dacKey" to dacKey,
            "vendorIdHex" to "0x${info.vendorId.toString(16).padStart(4, '0').uppercase()}",
            "productIdHex" to "0x${info.productId.toString(16).padStart(4, '0').uppercase()}",
            "manufacturer" to info.manufacturerName,
            "productName" to info.productName,
            "nativeLibVersion" to (nativeVersion() ?: "0.2.6"),
            "uacVersion" to "UAC ${UsbdacTelemetry.uacVersionInt(capabilities.uacVersion)}.0",
            "linkSpeed" to capabilities.linkSpeed.name,
            "supportsPcm" to capabilities.supportsPcm,
            "pcmSampleRates" to capabilities.pcmSampleRates.sorted(),
            "pcmBitDepths" to capabilities.pcmBitDepths.sorted(),
            "channelCounts" to capabilities.channelCounts.sorted(),
            "supportsNativeDsd" to capabilities.supportsNativeDsd,
            "nativeDsdBitRates" to capabilities.nativeDsdBitRates.sorted(),
            "supportsDop" to capabilities.supportsDop,
            "dopMaxDsdBitRate" to capabilities.dopMaxDsdBitRate,
            "hasExplicitFeedback" to capabilities.hasExplicitFeedback,
            "hasHardwareVolume" to capabilities.hasHardwareVolume,
            "hasMute" to capabilities.hasMute,
            "volumeMinDb" to volRange?.minDb,
            "volumeMaxDb" to volRange?.maxDb,
            "volumeStepDb" to volRange?.resDb,
            "activeInterface" to format.interfaceNumber,
            "activeAltSetting" to format.altSetting,
            "activeEndpointHex" to "0x${(format.endpointAddress and 0xFF).toString(16).padStart(2, '0').uppercase()}",
            "activeEncoding" to format.encoding.name,
            "activeSampleRateHz" to format.sampleRate,
            "activeValidBits" to format.validBits,
            "activeSubslotBits" to (format.subslotBytes * 8),
            "activeSyncType" to format.syncType.name,
            "activeServiceIntervalUs" to format.serviceIntervalUs,
            "activePacing" to format.pacing.description,
            "activeClockSourceId" to (format.clock?.sourceId ?: 0),
            "activeClockDescription" to (format.clock?.description ?: ""),
            "activeClockResolution" to (format.clock?.resolution?.name ?: ""),
            "keepDacParked" to keepDacParked,
            "transferQueueDepth" to (stats?.transferQueueDepth ?: 0),
            "effectiveRateHz" to (stats?.effectiveRateHz ?: 0.0),
            "lastTurnaroundUs" to (stats?.lastTurnaroundUs ?: 0L),
            "maxTurnaroundUs" to (stats?.maxTurnaroundUs ?: 0L),
            "feedbackReports" to (stats?.feedbackReports ?: 0L),
            "feedbackAgeMs" to stats?.feedbackAgeMs,
            "feedbackEmpty" to (stats?.feedbackEmpty ?: 0L),
            "feedbackRejected" to (stats?.feedbackRejected ?: 0L),
            "implicitFifoDepth" to (stats?.implicitFifoDepth ?: 0),
            "workerGapOver10ms" to (stats?.workerGapOver10ms ?: 0L),
            "altSettings" to altRows,
        )
    }

    fun supportsExactPcm(capabilities: DacCapabilities, rate: Int, channels: Int, sourceBits: Int): Boolean {
        if (!capabilities.supportsPcm || channels !in 1..2) return false
        return capabilities.altSettings.any { alt ->
            alt.format == AltFormat.PCM &&
                (alt.channels == channels || (channels == 1 && alt.channels == 2)) &&
                alt.validBits >= sourceBits &&
                (rate in alt.sampleRates || alt.rateRanges.any { r ->
                    rate in r.minHz..r.maxHz && (r.stepHz <= 0 || (rate - r.minHz) % r.stepHz == 0)
                })
        }
    }

    internal fun resolveRestoreLimitDb(limitDb: Double, minDb: Double, maxDb: Double): Double {
        val safe = if (limitDb.isFinite()) limitDb else STARTUP_CAP_DB
        return safe.coerceIn(minDb, maxDb)
    }

    fun snapshotOf(volume: UsbdacVolume?): UsbVolume.Snapshot? {
        if (volume == null || !volume.available) return null
        val range = volume.range
        val state = volume.knownState.value ?: volume.state.value
        val currentDb = if (state.db.isFinite()) state.db else range.minDb
        val limitDb = resolveRestoreLimitDb(volume.startup.limitDb, range.minDb, range.maxDb)
        return UsbVolume.Snapshot(
            available = true,
            minDb = range.minDb,
            maxDb = range.maxDb,
            currentDb = currentDb.coerceIn(range.minDb, range.maxDb),
            restoreLimitDb = limitDb,
        )
    }

    fun mapException(error: DacException): BitPerfectTransportException {
        val codeMessage = when (error.code) {
            DacErrorCode.PERMISSION_DENIED -> "permission_denied"
            DacErrorCode.DEVICE_LOST -> "USB disconnected"
            DacErrorCode.VOLUME_UNAVAILABLE -> "volume_unavailable"
            DacErrorCode.UNSUPPORTED,
            DacErrorCode.IMPLICIT_FEEDBACK_UNSUPPORTED,
            DacErrorCode.CLOCK_UNVERIFIED -> "unsupported"
            DacErrorCode.BUSY -> "busy"
            else -> error.code.name.lowercase()
        }
        return BitPerfectTransportException(codeMessage, error)
    }
}
