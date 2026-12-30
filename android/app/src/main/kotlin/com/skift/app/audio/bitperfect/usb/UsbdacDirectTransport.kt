/*
 * Copyright (C) 2026 ReChord Project
 * Adapted from ReChord v1.32.0 under GNU GPL version 3.
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect.usb

import android.content.Context
import android.hardware.usb.UsbDevice
import android.os.SystemClock
import android.util.Log
import com.skift.app.audio.bitperfect.BitPerfectDriver
import com.skift.app.audio.bitperfect.BitPerfectTransportException
import com.skift.app.audio.bitperfect.DacVolume
import com.skift.app.audio.bitperfect.DsdTransportMode
import dev.usbdac.DacCapabilities
import dev.usbdac.DacErrorCode
import dev.usbdac.DacEvent
import dev.usbdac.DacException
import dev.usbdac.DacPlaybackPreparation
import dev.usbdac.DacSession
import dev.usbdac.DacState
import dev.usbdac.DacStream
import dev.usbdac.DsdDopOutput
import dev.usbdac.HandBack
import dev.usbdac.PcmOutput
import dev.usbdac.RatePolicy
import dev.usbdac.StreamEncoding
import dev.usbdac.StreamFormat
import dev.usbdac.StreamRequest
import dev.usbdac.UacVersion
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Primary Direct USB DAC transport powered by `dev.usbdac` v0.2.6 (Rust `usbdac-core`),
 *:
 * - UAC 1.0 / 2.0 / 3.0 / BADD (including UAC3 legacy configuration fallback)
 * - Explicit & implicit asynchronous feedback + 222 ALSA DAC quirks
 * - PCM (16/24/32-bit), Native DSD (DSD64–DSD512), and DoP (DSD64–DSD256)
 * - Multi-path Feature Unit hardware volume with safe `-40 dB` startup attenuation
 * - Native software gain fallback (`stream.setSoftwareGain`) for PCM DACs without HW volume
 * - Live 8-check `BitPerfectState` hardware verification telemetry
 */
internal class UsbdacDirectTransport private constructor(
    private val session: DacSession,
    private val stream: DacStream,
    private val output: PcmOutput,
    private val format: StreamFormat,
    override val usbDeviceId: Int,
    override val dacProfileKey: String,
    override val usbVolumeKey: String?,
    override val usbSoftwareVolumeKey: String?,
    override val deviceName: String,
    override val isSoftwareVolume: Boolean,
    override val dsdMode: DsdTransportMode,
    override val dsdBitRate: Int?,
    @Volatile private var keepDacParked: Boolean,
) : DirectUsbTransport {

    override val driver = BitPerfectDriver.USB_DIRECT
    override val sampleRate: Int = when (dsdMode) {
        DsdTransportMode.NONE -> format.sampleRate
        DsdTransportMode.NATIVE_DSD, DsdTransportMode.DOP -> requireNotNull(dsdBitRate) / 8
    }
    override val channelCount: Int = format.channels
    override val outputBits: Int = when (dsdMode) {
        DsdTransportMode.NONE -> format.subslotBytes * 8
        DsdTransportMode.NATIVE_DSD, DsdTransportMode.DOP -> 8
    }
    override val validBits: Int = when (dsdMode) {
        DsdTransportMode.NONE -> format.validBits
        DsdTransportMode.NATIVE_DSD, DsdTransportMode.DOP -> 1
    }
    override val activeAlternate: Int = format.altSetting
    override val activeClockId: Int = format.clock?.sourceId ?: 0
    override val bufferSizeFrames: Long =
        maxOf(1L, (sampleRate.toLong() * UsbdacSessionHost.RING_TARGET_MS) / 1_000L)
    override val usesNativeSoftwareGain: Boolean =
        isSoftwareVolume && dsdMode == DsdTransportMode.NONE

    val capabilities: DacCapabilities get() = session.capabilities

    override val volume: UsbVolume.Snapshot?
        get() = UsbdacSessionHost.snapshotOf(session.volume)

    private val openedAtMs: Long = SystemClock.elapsedRealtime()
    private val driftTracker = FeedbackClockDriftTracker(capacity = 30)

    // Native DSD wire-word accumulator: DacStream.write expects multiples of channels * subslotBytes.
    private val nativeDsdWordBytes = if (dsdMode == DsdTransportMode.NATIVE_DSD) {
        maxOf(format.channels, format.bytesPerFrame)
    } else {
        0
    }
    private val nativeDsdStaging: ByteBuffer? = if (nativeDsdWordBytes > format.channels) {
        ByteBuffer.allocateDirect(
            maxOf(nativeDsdWordBytes, (64 * 1024 / nativeDsdWordBytes) * nativeDsdWordBytes),
        )
    } else {
        null
    }

    @Volatile private var failure: String? = null
    @Volatile private var detached = false
    @Volatile private var closed = false
    @Volatile private var lastFrames = 0L
    @Volatile private var lastAppliedGain = 1.0
    private val streamClosed = AtomicBoolean(false)

    private val eventScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val eventJob: Job

    init {
        eventJob = eventScope.launch {
            session.events.collect { event ->
                when (event) {
                    is DacEvent.DeviceLost -> {
                        detached = true
                        failure = "USB disconnected"
                    }
                    is DacEvent.StreamFailed -> {
                        if (event.error.code == DacErrorCode.DEVICE_LOST) {
                            detached = true
                            failure = "USB disconnected"
                        } else {
                            failure = event.error.detail.ifBlank { event.error.code.name.lowercase() }
                        }
                    }
                    else -> Unit
                }
            }
        }
    }

    override fun setSoftwareGain(gain: Double) {
        if (!usesNativeSoftwareGain || closed) return
        val clamped = gain.coerceIn(0.0, 1.0)
        if (kotlin.math.abs(clamped - lastAppliedGain) < 0.0005) return
        lastAppliedGain = clamped
        runCatching { stream.setSoftwareGain(clamped.toFloat()) }
    }

    override fun setVolume(db: Double): UsbVolume.Snapshot {
        val vol = session.volume ?: throw IllegalStateException("USB hardware volume unavailable")
        vol.setDb(db)
        UsbdacSessionHost.noteUserConfirmedVolumeDb(usbDeviceId, db)
        val clamped = db.coerceIn(vol.range.minDb, vol.range.maxDb)
        val snap = UsbdacSessionHost.snapshotOf(vol)
        return snap?.copy(currentDb = clamped) ?: UsbVolume.Snapshot(
            available = true,
            minDb = vol.range.minDb,
            maxDb = vol.range.maxDb,
            currentDb = clamped,
            restoreLimitDb = UsbdacSessionHost.resolveRestoreLimitDb(
                vol.startup.limitDb,
                vol.range.minDb,
                vol.range.maxDb,
            ),
        )
    }

    override fun setKeepDacParked(keep: Boolean) {
        keepDacParked = keep
    }

    override fun markDetached() {
        detached = true
        failure = "USB disconnected"
    }

    override fun write(buffer: ByteBuffer): Int {
        checkAlive()
        val frameBytes = channelCount * (outputBits / 8)
        if (frameBytes <= 0) return 0
        val toOffer = minOf(buffer.remaining(), MAX_WRITE_BYTES).let { (it / frameBytes) * frameBytes }
        if (toOffer <= 0) return 0
        val slice = buffer.duplicate()
        slice.limit(slice.position() + toOffer)
        val written = try {
            val staging = nativeDsdStaging
            if (staging != null) {
                writeNativeDsdWordAligned(slice, staging)
            } else {
                output.write(slice)
            }
        } catch (error: DacException) {
            handleDacError(error)
        } catch (error: Throwable) {
            failure = error.message ?: "USB write failed"
            throw BitPerfectTransportException(failure!!, error)
        }
        if (written > 0) {
            buffer.position(buffer.position() + written)
        }
        return written.coerceAtLeast(0)
    }

    private fun writeNativeDsdWordAligned(input: ByteBuffer, staging: ByteBuffer): Int {
        flushNativeDsdWords(staging)
        val room = (staging.remaining() / channelCount) * channelCount
        val take = minOf(input.remaining(), room)
        if (take <= 0) return 0
        val part = input.duplicate()
        part.limit(part.position() + take)
        staging.put(part)
        input.position(input.position() + take)
        flushNativeDsdWords(staging)
        return take
    }

    private fun flushNativeDsdWords(staging: ByteBuffer) {
        val completeBytes = (staging.position() / nativeDsdWordBytes) * nativeDsdWordBytes
        if (completeBytes <= 0) return
        val total = staging.position()
        val view = staging.duplicate()
        view.position(0)
        view.limit(completeBytes)
        val written = output.write(view)
        if (written > 0) {
            staging.position(written)
            staging.limit(total)
            staging.compact()
        }
    }

    override fun play() {
        checkAlive()
        try {
            output.play()
        } catch (error: DacException) {
            handleDacError(error)
        } catch (error: Throwable) {
            failure = error.message ?: "USB play failed"
            throw BitPerfectTransportException(failure!!, error)
        }
    }

    override fun pause() {
        if (closed || detached) return
        runCatching { output.pause() }
    }

    override fun flush() {
        if (closed || detached) return
        lastFrames = 0L
        nativeDsdStaging?.clear()
        try {
            output.flush()
            output.pause()
        } catch (error: DacException) {
            handleDacError(error)
        }
    }

    override fun stop() {
        if (closed || detached) return
        runCatching {
            val staging = nativeDsdStaging
            if (staging != null && staging.position() > 0) {
                while (staging.position() % nativeDsdWordBytes != 0) {
                    staging.put(DSD_IDLE_BYTE)
                }
                flushNativeDsdWords(staging)
            }
            output.drain()
        }
    }

    override fun playedFrames(): Long {
        if (closed || detached || failure != null) return lastFrames
        val raw = runCatching { output.playedFrames }.getOrDefault(lastFrames).coerceAtLeast(0L)
        val scaled = if (
            dsdMode == DsdTransportMode.NATIVE_DSD &&
            format.counterRateHz > 0 &&
            format.counterRateHz != sampleRate
        ) {
            (raw * sampleRate.toLong()) / format.counterRateHz.toLong()
        } else {
            raw
        }
        lastFrames = maxOf(lastFrames, scaled)
        return lastFrames
    }

    override fun liveTelemetry(): UsbDirectTransport.LiveTelemetry? {
        if (closed || detached || failure != null) return null
        val stats = runCatching { stream.stats() }.getOrNull()
        val elapsed = (SystemClock.elapsedRealtime() - openedAtMs).coerceAtLeast(0L)
        val drift = driftTracker.record(format.sampleRate, stats?.feedbackRateHz)
        return UsbdacTelemetry.fromStream(
            bitPerfectState = output.bitPerfect.value,
            uacVersion = session.capabilities.uacVersion,
            format = format,
            stats = stats,
            playedFrames = playedFrames(),
            streamElapsedMs = elapsed,
            dsdMode = dsdMode,
            drift = drift,
        )
    }

    override fun usbXraySnapshot(): Map<String, Any?>? {
        if (closed || detached) return null
        val stats = runCatching { stream.stats() }.getOrNull()
        return UsbdacSessionHost.buildUsbXray(
            info = session.info,
            capabilities = session.capabilities,
            format = format,
            stats = stats,
            volume = session.volume,
            dacKey = dacProfileKey,
            keepDacParked = keepDacParked,
        )
    }

    override fun release() {
        if (closed) return
        closed = true
        eventJob.cancel()
        eventScope.cancel()
        if (streamClosed.compareAndSet(false, true)) {
            runCatching { output.close() }
                .onFailure { Log.w(TAG, "usbdac stream close failed", it) }
        }
        val handBack = if (keepDacParked || detached || session.state.value == DacState.LOST) {
            HandBack.KEEP
        } else {
            HandBack.RESTORE_ORIGINAL
        }
        runCatching { session.close(handBack) }
            .onFailure { Log.w(TAG, "usbdac session close failed", it) }
    }

    private fun checkAlive() {
        if (detached || session.state.value == DacState.LOST) {
            detached = true
            failure = "USB disconnected"
        }
        failure?.let { throw BitPerfectTransportException(it) }
        if (closed) throw BitPerfectTransportException("USB stream closed")
    }

    private fun handleDacError(error: DacException): Nothing {
        if (error.code == DacErrorCode.DEVICE_LOST) {
            detached = true
            failure = "USB disconnected"
        } else {
            failure = error.detail.ifBlank { error.code.name.lowercase() }
        }
        throw UsbdacSessionHost.mapException(error)
    }

    companion object {
        private const val TAG = "UsbdacDirectTransport"
        private const val MAX_WRITE_BYTES = 64 * 1024
        private const val DSD_IDLE_BYTE: Byte = 0x69

        fun open(
            context: Context,
            device: UsbDevice,
            rate: Int,
            channels: Int,
            sourceBits: Int,
            convert: Boolean,
            allowFixedVolume: Boolean,
            rememberedDb: Double?,
            dsdBitRate: Int? = null,
            requestedDsdMode: DsdTransportMode = DsdTransportMode.NONE,
            profile: UsbDacProfile? = null,
            replayGainDb: Double = 0.0,
        ): UsbdacDirectTransport {
            val activeProfile = profile ?: UsbDacProfileStore.getOrDefault(device)
            val effectiveKeepParked = activeProfile.keepDacParked
            val effectiveStartupCap = activeProfile.safeVolumeCeilingDb.coerceIn(-80.0, 0.0)
            val isDsd = requestedDsdMode != DsdTransportMode.NONE && dsdBitRate != null
            var session = UsbdacSessionHost.openSession(
                context = context,
                device = device,
                requireHardwareVolume = false,
                startupCapDb = effectiveStartupCap,
                keepDacParked = effectiveKeepParked,
            )
            var preNegotiatedFormat: StreamFormat? = null
            try {
                if (!isDsd &&
                    session.capabilities.uacVersion == UacVersion.V3 &&
                    !UsbdacSessionHost.isUac3LegacyRejected(device.deviceId, rate, channels, sourceBits)
                ) {
                    val initial = runCatching {
                        negotiateBestFormat(session, rate, channels, sourceBits, convert = false, null, DsdTransportMode.NONE)
                    }
                    if (initial.isSuccess) {
                        preNegotiatedFormat = initial.getOrNull()
                    } else {
                        runCatching { session.close(HandBack.RESTORE_ORIGINAL) }
                        val fallbackPrep = tryOpenUac3LegacyFallback(
                            context = context,
                            device = device,
                            rate = rate,
                            channels = channels,
                            sourceBits = sourceBits,
                        )
                        if (fallbackPrep != null) {
                            session = fallbackPrep.session
                            preNegotiatedFormat = fallbackPrep.format
                        } else {
                            UsbdacSessionHost.noteUac3LegacyRejected(device.deviceId, rate, channels, sourceBits)
                            if (!UsbdacSessionHost.awaitPendingCleanup(device.deviceId)) {
                                throw BitPerfectTransportException("usb_closing")
                            }
                            session = UsbdacSessionHost.openSession(
                                context = context,
                                device = device,
                                requireHardwareVolume = false,
                            )
                        }
                    }
                }

                val effectiveDsdMode = if (isDsd) {
                    val resolved = UsbdacSessionHost.resolveDsdMode(
                        session.capabilities,
                        requireNotNull(dsdBitRate),
                        channels,
                        preference = activeProfile.dsdPreference,
                    )
                    if (resolved == DsdTransportMode.NONE) {
                        throw BitPerfectTransportException("unsupported")
                    }
                    resolved
                } else {
                    DsdTransportMode.NONE
                }

                val resolvedFormat = preNegotiatedFormat ?: negotiateBestFormat(
                    session = session,
                    rate = rate,
                    channels = channels,
                    sourceBits = sourceBits,
                    convert = convert,
                    dsdBitRate = dsdBitRate,
                    dsdMode = effectiveDsdMode,
                )

                val stream = try {
                    session.openStream(resolvedFormat)
                } catch (error: DacException) {
                    throw UsbdacSessionHost.mapException(error)
                }
                val output: PcmOutput = if (effectiveDsdMode == DsdTransportMode.DOP) {
                    DsdDopOutput(
                        target = stream,
                        channels = resolvedFormat.channels,
                        slotBytes = resolvedFormat.subslotBytes,
                        confirmedDop = true,
                    )
                } else {
                    stream
                }
                runCatching { output.pause() }

                val hwVol = session.volume?.takeIf { it.available }
                val effectiveFixed = allowFixedVolume || activeProfile.volumePreference == DacVolumePreference.FIXED_100
                val forceSafeSw = activeProfile.volumePreference == DacVolumePreference.SAFE_SW
                val useSoftwareVolume = !isDsd && (forceSafeSw || (hwVol == null && !effectiveFixed))
                if (hwVol != null && !useSoftwareVolume) {
                    UsbdacSessionHost.snapshotOf(hwVol)?.let { snap ->
                        val mediumDb = minOf(DacVolume.dbOf(snap, 0.50f), -24.0)
                        val baseDb = rememberedDb ?: mediumDb
                        val rgOffset = if (activeProfile.hardwareReplayGainEnabled && replayGainDb.isFinite()) {
                            replayGainDb.coerceIn(-18.0, 12.0)
                        } else {
                            0.0
                        }
                        val desiredDb = baseDb + rgOffset
                        val ceiling = UsbdacSessionHost.userConfirmedVolumeDb(device.deviceId)
                            ?.let { maxOf(snap.restoreLimitDb, it) }
                            ?: snap.restoreLimitDb
                        val safeCeiling = minOf(snap.maxDb, ceiling).coerceAtLeast(snap.minDb)
                        val targetDb = desiredDb.coerceIn(snap.minDb, safeCeiling)
                        runCatching { hwVol.applyInitialHandoff(targetDb, muted = false) }
                            .onFailure { runCatching { hwVol.setDb(targetDb) } }
                    }
                }

                val name = session.info.productName.ifBlank {
                    device.productName?.takeIf { it.isNotBlank() } ?: "USB DAC"
                }
                val volumeKey = runCatching { UsbVolumeIdentity.stableKey(device.serialNumber) }.getOrNull()
                val swVolumeKey = volumeKey ?: "vidpid:${device.vendorId}:${device.productId}"

                Log.i(
                    TAG,
                    "Opened usbdac (${UsbdacSessionHost.nativeVersion() ?: "0.2.6"}) on $name: " +
                        "mode=$effectiveDsdMode uac=${session.capabilities.uacVersion} " +
                        "rate=${resolvedFormat.sampleRate} bits=${resolvedFormat.validBits}/${resolvedFormat.subslotBytes * 8} " +
                        "pacing=${resolvedFormat.pacing.description} hwVol=${hwVol != null} swVol=$useSoftwareVolume keep=$effectiveKeepParked",
                )

                return UsbdacDirectTransport(
                    session = session,
                    stream = stream,
                    output = output,
                    format = resolvedFormat,
                    usbDeviceId = device.deviceId,
                    dacProfileKey = activeProfile.dacKey,
                    usbVolumeKey = volumeKey,
                    usbSoftwareVolumeKey = swVolumeKey,
                    deviceName = name,
                    isSoftwareVolume = useSoftwareVolume,
                    dsdMode = effectiveDsdMode,
                    dsdBitRate = if (effectiveDsdMode != DsdTransportMode.NONE) dsdBitRate else null,
                    keepDacParked = effectiveKeepParked,
                )
            } catch (error: Throwable) {
                runCatching { session.close(HandBack.RESTORE_ORIGINAL) }
                if (error is BitPerfectTransportException) throw error
                if (error is DacException) throw UsbdacSessionHost.mapException(error)
                throw BitPerfectTransportException(error.message ?: "unsupported", error)
            }
        }

        private fun tryOpenUac3LegacyFallback(
            context: Context,
            device: UsbDevice,
            rate: Int,
            channels: Int,
            sourceBits: Int,
        ): DacPlaybackPreparation? {
            val channelCandidates = if (channels == 1) listOf(1, 2) else listOf(channels)
            val depthCandidates = listOf(16, 24, 32).filter { it >= sourceBits }.ifEmpty { listOf(sourceBits) }
            for (ch in channelCandidates) {
                for (bits in depthCandidates) {
                    val req = StreamRequest.pcm(rate, ch, bits, RatePolicy.EXACT)
                    val prep = try {
                        UsbdacSessionHost.openPlaybackWithLegacyFallback(
                            context = context,
                            device = device,
                            request = req,
                            requireHardwareVolume = false,
                        )
                    } catch (_: BitPerfectTransportException) {
                        if (!UsbdacSessionHost.awaitPendingCleanup(device.deviceId)) {
                            throw BitPerfectTransportException("usb_closing")
                        }
                        continue
                    }
                    if (prep.format.encoding == StreamEncoding.PCM) return prep
                    runCatching { prep.close() }
                }
            }
            return null
        }

        private fun negotiateBestFormat(
            session: DacSession,
            rate: Int,
            channels: Int,
            sourceBits: Int,
            convert: Boolean,
            dsdBitRate: Int?,
            dsdMode: DsdTransportMode,
        ): StreamFormat {
            if (dsdMode == DsdTransportMode.NATIVE_DSD && dsdBitRate != null) {
                return try {
                    session.negotiate(StreamRequest.dsdNative(dsdBitRate, channels))
                } catch (error: DacException) {
                    throw UsbdacSessionHost.mapException(error)
                }
            }
            if (dsdMode == DsdTransportMode.DOP && dsdBitRate != null) {
                return try {
                    session.negotiate(StreamRequest.dop(dsdBitRate, channels))
                } catch (error: DacException) {
                    throw UsbdacSessionHost.mapException(error)
                }
            }
            val caps = session.capabilities
            val channelCandidates = buildList {
                add(channels)
                if (channels == 1 && 2 in caps.channelCounts) add(2)
            }
            val availableDepths = caps.pcmBitDepths.ifEmpty { listOf(16, 24, 32) }.distinct()
            val exactDepths = availableDepths.filter { it >= sourceBits }.sorted()
            val narrowerDepths = if (convert) availableDepths.filter { it < sourceBits }.sortedDescending() else emptyList()
            val depthOrder = (exactDepths + narrowerDepths).ifEmpty { listOf(sourceBits) }

            var lastError: DacException? = null
            for (ch in channelCandidates) {
                for (bits in depthOrder) {
                    if (!convert && bits < sourceBits) continue
                    try {
                        val candidate = session.negotiate(StreamRequest.pcm(rate, ch, bits, RatePolicy.EXACT))
                        if (candidate.encoding == StreamEncoding.PCM) return candidate
                        lastError = DacException(DacErrorCode.UNSUPPORTED, "Unsupported PCM encoding ${candidate.encoding}")
                    } catch (error: DacException) {
                        lastError = error
                        if (error.code == DacErrorCode.DEVICE_LOST || error.code == DacErrorCode.VOLUME_UNAVAILABLE) {
                            throw UsbdacSessionHost.mapException(error)
                        }
                    }
                }
            }
            if (convert) {
                for (ch in channelCandidates) {
                    for (bits in depthOrder) {
                        try {
                            val candidate = session.negotiate(
                                StreamRequest.pcm(rate, ch, bits, RatePolicy.NEAREST_SUPPORTED),
                            )
                            if (candidate.encoding == StreamEncoding.PCM) return candidate
                            lastError = DacException(DacErrorCode.UNSUPPORTED, "Unsupported PCM encoding ${candidate.encoding}")
                        } catch (error: DacException) {
                            lastError = error
                            if (error.code == DacErrorCode.DEVICE_LOST || error.code == DacErrorCode.VOLUME_UNAVAILABLE) {
                                throw UsbdacSessionHost.mapException(error)
                            }
                        }
                    }
                }
            }
            throw lastError?.let(UsbdacSessionHost::mapException)
                ?: BitPerfectTransportException("format")
        }
    }
}
