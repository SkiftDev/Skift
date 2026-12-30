/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from BitChord.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.util.Log
import com.skift.app.audio.bitperfect.usb.DacDsdPreference
import com.skift.app.audio.bitperfect.usb.DacVolumePreference
import com.skift.app.audio.bitperfect.usb.DirectUsbTransport
import com.skift.app.audio.bitperfect.usb.UsbDacProfile
import com.skift.app.audio.bitperfect.usb.UsbDacProfileStore
import com.skift.app.audio.bitperfect.usb.UsbDirectDevices
import com.skift.app.audio.bitperfect.usb.UsbDirectTransport
import com.skift.app.audio.bitperfect.usb.UsbVolume
import com.skift.app.audio.bitperfect.usb.UsbdacDirectTransport
import com.skift.app.audio.bitperfect.usb.UsbdacNativeGuard
import com.skift.app.audio.bitperfect.usb.UsbdacSessionHost
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** What a [BitPerfectAudioSink] asks of [BitPerfectOutput], kept narrow so a test can stand in for it. */
internal interface BitPerfectOutputs {
    fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any): Boolean

    fun canOpenDsd(dsdBitRate: Int, channels: Int, requester: Any): Boolean = false

    fun isOwnedByOther(requester: Any): Boolean

    fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any): BitPerfectTransport

    fun openDsd(dsdBitRate: Int, channels: Int, requester: Any): BitPerfectTransport =
        throw BitPerfectTransportException("unsupported")

    fun release(requester: Any)

    fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any)

    fun publish(status: BitPerfectOutput.Status, requester: Any)

    fun publishIdle(requester: Any)

    /** See [BitPerfectOutput.normalOutputPending]. */
    fun normalOutputPending(): Boolean
}

/**
 * Process-wide owner of the one exclusive output.
 *
 * A DAC opened bit-perfect has room for a single stream: Android's bit-perfect
 * mixer mutes everything else, and a claimed USB interface belongs to one
 * handle. Whichever sink opens first holds it until it releases; any other is
 * told no and stays on the ordinary path.
 */
object BitPerfectOutput {

    private const val TAG = "BitPerfectOutput"
    private const val NO_DEVICE = -1
    private const val DIRECT_HANDBACK_MS = 1200L
    /** Safe medium (50%) default Direct USB volume (-25 dB perceptual) so headphones never get blasted. */
    private const val DEFAULT_MEDIUM_VOLUME = 0.50f

    data class Status(
        val active: Boolean = false,
        /** True while Direct USB is open and awaiting first confirmed hardware frame advancement. */
        val openingUsb: Boolean = false,
        val driver: String? = null,
        val driverCode: Int = 0,
        val deviceName: String? = null,
        val sampleRateHz: Int = 0,
        val outputBits: Int = 0,
        val sourceBits: Int = 0,
        val sourceRateHz: Int = 0,
        /** False once any sample of the current track had to be rounded. */
        val exact: Boolean = true,
        /** Whether the active driver's bit-perfect mode was independently verified. */
        val verified: Boolean = false,
        /**
         * The DAC can't take this track as it is, so it is being converted to
         * the best format the DAC has. Never [exact]: check this one first.
         */
        val dacLimited: Boolean = false,
        /** Why the last attempt fell back to normal output, if it did. */
        val fallbackReason: String? = null,
        val activeAlternate: Int = 0,
        val clockSourceId: Int = 0,
        val softwareVolume: Boolean = false,
        val appliedGain: Float = 1.0f,
        val dsdMode: DsdTransportMode = DsdTransportMode.NONE,
        val dsdBitRate: Int = 0,
        val oversamplingActive: Boolean = false,
        val resamplerFilter: String? = null,
        val ditherMode: String? = null,
        val pcmToDsdActive: Boolean = false,
    )

    data class HardwareReplayGainResult(
        val targetHardwareDb: Double,
        val appliedOffsetDb: Double,
        val active: Boolean,
    )

    /**
     * Pure, JVM-testable Bit-Perfect Hardware ReplayGain calculator.
     * Applies per-track/album ReplayGain offset directly on the USB DAC's
     * hardware UAC Feature Unit attenuator while respecting ear-safety ceilings.
     */
    internal fun computeHardwareReplayGainTarget(
        userBaseDb: Double,
        replayGainDb: Double,
        snapshot: UsbVolume.Snapshot,
        userConfirmedCeilingDb: Double? = null,
    ): HardwareReplayGainResult {
        val safeRg = if (replayGainDb.isFinite()) replayGainDb.coerceIn(-18.0, 12.0) else 0.0
        val ceiling = minOf(
            snapshot.maxDb,
            maxOf(snapshot.restoreLimitDb, userConfirmedCeilingDb ?: snapshot.restoreLimitDb),
        ).coerceAtLeast(snapshot.minDb)
        val clampedBase = userBaseDb.coerceIn(snapshot.minDb, ceiling)
        val targetDb = (clampedBase + safeRg).coerceIn(snapshot.minDb, ceiling)
        val appliedOffset = targetDb - clampedBase
        return HardwareReplayGainResult(
            targetHardwareDb = targetDb,
            appliedOffsetDb = appliedOffset,
            active = kotlin.math.abs(appliedOffset) >= 0.05,
        )
    }

    private val _status = MutableStateFlow(Status())
    val status: StateFlow<Status> = _status.asStateFlow()

    private val _ready = MutableStateFlow(false)
    val ready: StateFlow<Boolean> = _ready.asStateFlow()

    @Volatile
    internal var onStateChanged: (() -> Unit)? = null

    private var watching = false

    @Synchronized
    fun watch(context: Context) {
        appContext = context.applicationContext
        if (watching) return
        watching = true
        val app = context.applicationContext
        app.getSystemService(AudioManager::class.java)?.registerAudioDeviceCallback(
            object : android.media.AudioDeviceCallback() {
                override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) = refreshReady(app)
                override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>) = refreshReady(app)
            },
            android.os.Handler(android.os.Looper.getMainLooper()),
        )
        refreshReady(app)
    }

    fun refreshReady(context: Context) {
        val audio = context.getSystemService(AudioManager::class.java)
        val attached = when (BitPerfectSettings.bitPerfectMode.value) {
            BitPerfectMode.OFF -> false
            BitPerfectMode.USB_ANDROID ->
                Build.VERSION.SDK_INT >= 34 && audio?.let(::usbAudioOutputDevice) != null
            BitPerfectMode.USB_DIRECT ->
                UsbDirectDevices.manager(context)?.let(UsbDirectDevices::audioDevice) != null
            BitPerfectMode.DAP_EXCLUSIVE -> Build.VERSION.SDK_INT >= 27 &&
                audio?.getDevices(AudioManager.GET_DEVICES_OUTPUTS)?.any {
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                        it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET
                } == true
        }
        this.attached = attached
        recomputeReady()
    }

    @Volatile private var attached = false
    @Volatile private var appContext: Context? = null

    private fun recomputeReady() {
        _ready.value = BitPerfectSettings.bitPerfectMode.value != BitPerfectMode.OFF &&
            (attached || _status.value.active || _status.value.openingUsb)
        onStateChanged?.invoke()
    }

    /**
     * Whether the currently connected USB DAC can carry raw Native DSD or DoP
     * at ([dsdBitRate], [channels]) via `dev.usbdac` (called by `DsdExtractor`).
     */
    fun canStreamRawDsd(dsdBitRate: Int, channels: Int): Boolean {
        if (BitPerfectSettings.bitPerfectMode.value != BitPerfectMode.USB_DIRECT) return false
        if (!UsbdacNativeGuard.available) return false
        val ctx = appContext ?: return false
        val usb = UsbDirectDevices.manager(ctx) ?: return false
        val device = UsbDirectDevices.audioDevice(usb) ?: return false
        if (!usb.hasPermission(device)) return false
        val cached = UsbdacSessionHost.cachedCapabilities(device.deviceId)
        val profile = UsbDacProfileStore.getOrDefault(device)
        val mode = if (cached != null) {
            UsbdacSessionHost.resolveDsdMode(cached, dsdBitRate, channels, profile.dsdPreference)
        } else {
            UsbdacSessionHost.resolveDsdMode(
                UsbdacSessionHost.persistedDsdCapabilities(ctx, device),
                dsdBitRate,
                channels,
                profile.dsdPreference,
            )
        }
        return mode != DsdTransportMode.NONE
    }

    private fun usbAudioOutputDevice(manager: AudioManager): AudioDeviceInfo? =
        runCatching {
            manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS).firstOrNull {
                it.type == AudioDeviceInfo.TYPE_USB_DEVICE || it.type == AudioDeviceInfo.TYPE_USB_HEADSET
            }
        }.getOrNull()

    internal fun forContext(context: Context): BitPerfectOutputs {
        val app = context.applicationContext
        appContext = app
        return object : BitPerfectOutputs {
            override fun canOpen(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) =
                canOpen(app, sampleRate, channels, sourceBits, requester)

            override fun canOpenDsd(dsdBitRate: Int, channels: Int, requester: Any) =
                canOpenDsd(app, dsdBitRate, channels, requester)

            override fun isOwnedByOther(requester: Any) =
                this@BitPerfectOutput.isOwnedByOther(requester)

            override fun open(sampleRate: Int, channels: Int, sourceBits: Int, requester: Any) =
                open(app, sampleRate, channels, sourceBits, requester)

            override fun openDsd(dsdBitRate: Int, channels: Int, requester: Any) =
                openDsd(app, dsdBitRate, channels, requester)

            override fun release(requester: Any) = this@BitPerfectOutput.release(requester)

            override fun markFailed(sampleRate: Int, channels: Int, sourceBits: Int, reason: String, requester: Any) =
                markFailed(app, sampleRate, channels, sourceBits, reason, requester)

            override fun publish(status: Status, requester: Any) =
                this@BitPerfectOutput.publish(status, requester)

            override fun publishIdle(requester: Any) = this@BitPerfectOutput.publishIdle(requester)

            override fun normalOutputPending() = normalOutputPending(app)
        }
    }

    /** The DAC's Feature Unit volume while direct USB output is open; null otherwise. */
    private val _hardwareVolume = MutableStateFlow<UsbVolume.Snapshot?>(null)
    internal val hardwareVolume: StateFlow<UsbVolume.Snapshot?> = _hardwareVolume.asStateFlow()
    private val pendingVolume = AtomicReference<Double?>(null)
    private val volumeExecutor = Executors.newSingleThreadExecutor { Thread(it, "Skift-USB-volume") }

    @Volatile private var activeReplayGainDb: Double = 0.0
    @Volatile private var userBaseHardwareDb: Double? = null
    @Volatile var hardwareReplayGainActive: Boolean = false
        private set
    @Volatile var hardwareReplayGainAppliedDb: Double = 0.0
        private set
    @Volatile private var activeProfile: UsbDacProfile? = null

    init {
        UsbDirectDevices.onDetached = { deviceId ->
            UsbdacSessionHost.onDetached(deviceId)
            synchronized(this) { (active as? DirectUsbTransport)?.takeIf { it.usbDeviceId == deviceId } }
                ?.markDetached()
        }
    }

    @Volatile private var owner: Any? = null
    @Volatile private var active: BitPerfectTransport? = null

    @Volatile private var directReleasedAtMs = 0L

    @Synchronized
    internal fun isOwnedByOther(requester: Any): Boolean =
        owner != null && owner !== requester

    fun normalOutputPending(context: Context): Boolean {
        val releasedAt = directReleasedAtMs
        if (releasedAt == 0L) return false
        // If no USB audio device is physically connected anymore, never stall playback.
        val physicalUsb = UsbDirectDevices.manager(context)?.let(UsbDirectDevices::audioDevice) != null
        if (!physicalUsb) {
            directReleasedAtMs = 0L
            return false
        }
        if (android.os.SystemClock.elapsedRealtime() - releasedAt > DIRECT_HANDBACK_MS) {
            directReleasedAtMs = 0L
            return false
        }
        val usbOutput = context.getSystemService(AudioManager::class.java)
            ?.let(::usbAudioOutputDevice) != null
        if (usbOutput) {
            directReleasedAtMs = 0L
        }
        return !usbOutput
    }

    private val failures = FailedOpenCache()

    @Synchronized
    internal fun canOpen(context: Context, sampleRate: Int, channels: Int, sourceBits: Int, requester: Any): Boolean {
        if (owner != null && owner !== requester) return false
        val mode = BitPerfectSettings.bitPerfectMode.value
        if (mode == BitPerfectMode.OFF) return false
        val manager = context.getSystemService(AudioManager::class.java) ?: return false
        return when (mode) {
            BitPerfectMode.OFF -> false
            BitPerfectMode.USB_ANDROID -> {
                if (Build.VERSION.SDK_INT < 34) return false
                val device = MixerTransport.usbDevice(manager) ?: return false
                if (failures.contains(failureScope(mode, device.id), key(mode, device.id, sampleRate, channels, sourceBits))) {
                    return false
                }
                MixerTransport.bestFormat(manager, device, sampleRate, channels, sourceBits, BitPerfectSettings.convertForLimitedDac.value) != null
            }
            BitPerfectMode.DAP_EXCLUSIVE -> Build.VERSION.SDK_INT >= 27 &&
                manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any {
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                        it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET
                } &&
                !failures.contains(
                    failureScope(mode, NO_DEVICE),
                    key(mode, NO_DEVICE, sampleRate, channels, sourceBits),
                )
            BitPerfectMode.USB_DIRECT -> {
                val usb = UsbDirectDevices.manager(context) ?: return false
                val device = UsbDirectDevices.audioDevice(usb) ?: return false
                if (!usb.hasPermission(device)) return false
                if (failures.contains(
                        failureScope(mode, device.deviceId),
                        key(mode, device.deviceId, sampleRate, channels, sourceBits),
                    )
                ) {
                    return false
                }
                if (UsbdacNativeGuard.available) {
                    val cached = UsbdacSessionHost.cachedCapabilities(device.deviceId)
                    if (cached != null) {
                        val osRate = resolveOversampledRate(
                            sampleRate,
                            BitPerfectSettings.oversamplingMode.value,
                            cached.pcmSampleRates,
                        )
                        if (BitPerfectSettings.convertForLimitedDac.value || osRate != sampleRate) {
                            cached.supportsPcm
                        } else {
                            UsbdacSessionHost.supportsExactPcm(cached, sampleRate, channels, sourceBits)
                        }
                    } else {
                        UsbdacSessionHost.describe(device) != null
                    }
                } else {
                    val raw = UsbDirectDevices.rawDescriptors(usb, device) ?: return false
                    UsbDirectTransport.plans(raw, sampleRate, channels, sourceBits, BitPerfectSettings.convertForLimitedDac.value).isNotEmpty()
                }
            }
        }
    }

    // Avoid holding @Synchronized across blocking USB/native open or DacVolume.onSnapshot()
    // callbacks to eliminate AB-BA lock inversion with DacVolume.
    private val openMutex = Any()

    internal fun open(
        context: Context,
        sampleRate: Int,
        channels: Int,
        sourceBits: Int,
        requester: Any,
    ): BitPerfectTransport = synchronized(openMutex) {
        synchronized(this) {
            if (owner != null && owner !== requester) throw BitPerfectTransportException("busy")
        }
        val manager = context.getSystemService(AudioManager::class.java)
            ?: throw BitPerfectTransportException("no_audio_manager")
        val mode = BitPerfectSettings.bitPerfectMode.value
        val convert = BitPerfectSettings.convertForLimitedDac.value
        val transport = when (mode) {
            BitPerfectMode.OFF -> throw BitPerfectTransportException("off")
            BitPerfectMode.USB_ANDROID -> {
                if (Build.VERSION.SDK_INT < 34) throw BitPerfectTransportException("android_version")
                MixerTransport.open(manager, sampleRate, channels, sourceBits, convert)
            }
            BitPerfectMode.DAP_EXCLUSIVE -> {
                if (Build.VERSION.SDK_INT < 27) throw BitPerfectTransportException("android_version")
                val profile = DeviceProfiles.forWiredJack()
                if (profile.preferDirectPcm && Build.VERSION.SDK_INT >= 29) {
                    try {
                        DirectAudioTrackTransport.open(manager, sampleRate, channels, sourceBits, convert, profile)
                    } catch (_: BitPerfectTransportException) {
                        ExclusiveTransport.open(manager, sampleRate, channels, sourceBits, convert)
                    }
                } else {
                    try {
                        ExclusiveTransport.open(manager, sampleRate, channels, sourceBits, convert)
                    } catch (aaudioError: BitPerfectTransportException) {
                        if (Build.VERSION.SDK_INT >= 29) {
                            DirectAudioTrackTransport.open(manager, sampleRate, channels, sourceBits, convert, profile)
                        } else {
                            throw aaudioError
                        }
                    }
                }
            }
            BitPerfectMode.USB_DIRECT -> {
                val usb = UsbDirectDevices.manager(context) ?: throw BitPerfectTransportException("no_usb")
                val device = UsbDirectDevices.audioDevice(usb) ?: throw BitPerfectTransportException("no_usb")
                if (!usb.hasPermission(device)) throw BitPerfectTransportException("permission_denied")
                val profile = UsbDacProfileStore.getOrDefault(device)
                activeProfile = profile
                val effectiveFixed = BitPerfectSettings.usbAllowFixedVolume.value ||
                    profile.volumePreference == DacVolumePreference.FIXED_100
                val targetRate = resolveOversampledRate(
                    sourceRate = sampleRate,
                    mode = BitPerfectSettings.oversamplingMode.value,
                    supportedRates = UsbdacSessionHost.cachedCapabilities(device.deviceId)?.pcmSampleRates,
                )
                val effectiveConvert = convert || (targetRate != sampleRate)
                val rememberedUserDb = UsbDirectDevices.rememberedVolume(device)
                val rgOffset = if (profile.hardwareReplayGainEnabled) activeReplayGainDb else 0.0
                if (UsbdacNativeGuard.available) {
                    UsbdacDirectTransport.open(
                        context = context,
                        device = device,
                        rate = targetRate,
                        channels = channels,
                        sourceBits = sourceBits,
                        convert = effectiveConvert,
                        allowFixedVolume = effectiveFixed,
                        rememberedDb = rememberedUserDb,
                        profile = profile,
                        replayGainDb = rgOffset,
                    )
                } else {
                    UsbDirectTransport.open(
                        manager = usb,
                        device = device,
                        rate = targetRate,
                        channels = channels,
                        sourceBits = sourceBits,
                        convert = effectiveConvert,
                        allowFixedVolume = effectiveFixed,
                        rememberedDb = rememberedUserDb,
                    )
                }
            }
        }
        val usbTransport = transport as? DirectUsbTransport
        val hwSnapshot = usbTransport?.volume
        val useSoftwareVol = usbTransport?.isSoftwareVolume == true
        val effectiveHwSnap = if (hwSnapshot != null && !useSoftwareVol) {
            val baseDb = run {
                val usbMgr = UsbDirectDevices.manager(context)
                val usbDev = usbMgr?.let(UsbDirectDevices::audioDevice)
                usbDev?.let(UsbDirectDevices::rememberedVolume)
            } ?: minOf(DacVolume.dbOf(hwSnapshot, DEFAULT_MEDIUM_VOLUME), -24.0)
            userBaseHardwareDb = baseDb
            val profile = activeProfile
            val rgOffset = if (profile?.hardwareReplayGainEnabled != false) activeReplayGainDb else 0.0
            val rgRes = computeHardwareReplayGainTarget(
                userBaseDb = baseDb,
                replayGainDb = rgOffset,
                snapshot = hwSnapshot,
                userConfirmedCeilingDb = UsbdacSessionHost.userConfirmedVolumeDb(usbTransport.usbDeviceId),
            )
            hardwareReplayGainActive = rgRes.active
            hardwareReplayGainAppliedDb = rgRes.appliedOffsetDb
            hwSnapshot.copy(currentDb = baseDb.coerceIn(hwSnapshot.minDb, hwSnapshot.maxDb))
        } else {
            userBaseHardwareDb = null
            hardwareReplayGainActive = false
            hardwareReplayGainAppliedDb = 0.0
            null
        }
        // Keep Direct USB volume strictly independent of Android STREAM_MUSIC:
        // users with global Session-0 effects (Precise Volume, MiSound, Wavelet, EQ)
        // often keep STREAM_MUSIC near 90-100%, so copying STREAM_MUSIC into raw
        // Direct USB would blast ears, and overwriting STREAM_MUSIC on exit breaks
        // their normal Android listening volume.
        val initialSwLevel = if (useSoftwareVol) {
            UsbDirectDevices.rememberedSoftwareVolume(
                usbTransport.usbDeviceId,
                usbTransport.usbSoftwareVolumeKey,
            ) ?: DEFAULT_MEDIUM_VOLUME
        } else {
            null
        }
        if (initialSwLevel != null && usbTransport != null && usbTransport.usesNativeSoftwareGain) {
            usbTransport.setSoftwareGain(DacVolume.linearGainForFraction(initialSwLevel))
        }
        synchronized(this) {
            owner = requester
            active = transport
            _hardwareVolume.value = effectiveHwSnap
            directReleasedAtMs = 0L
        }
        DacVolume.onSnapshot(effectiveHwSnap)
        DacVolume.onSoftwareLevel(initialSwLevel)
        onStateChanged?.invoke()
        transport
    }

    @Synchronized
    internal fun canOpenDsd(context: Context, dsdBitRate: Int, channels: Int, requester: Any): Boolean {
        if (owner != null && owner !== requester) return false
        if (BitPerfectSettings.bitPerfectMode.value != BitPerfectMode.USB_DIRECT) return false
        if (!UsbdacNativeGuard.available) return false
        val usb = UsbDirectDevices.manager(context) ?: return false
        val device = UsbDirectDevices.audioDevice(usb) ?: return false
        if (!usb.hasPermission(device)) return false
        val cached = UsbdacSessionHost.cachedCapabilities(device.deviceId)
        val profile = UsbDacProfileStore.getOrDefault(device)
        val mode = if (cached != null) {
            UsbdacSessionHost.resolveDsdMode(cached, dsdBitRate, channels, profile.dsdPreference)
        } else {
            UsbdacSessionHost.resolveDsdMode(
                UsbdacSessionHost.persistedDsdCapabilities(context, device),
                dsdBitRate,
                channels,
                profile.dsdPreference,
            )
        }
        return mode != DsdTransportMode.NONE
    }

    internal fun openDsd(
        context: Context,
        dsdBitRate: Int,
        channels: Int,
        requester: Any,
    ): BitPerfectTransport = synchronized(openMutex) {
        synchronized(this) {
            if (owner != null && owner !== requester) throw BitPerfectTransportException("busy")
        }
        if (BitPerfectSettings.bitPerfectMode.value != BitPerfectMode.USB_DIRECT || !UsbdacNativeGuard.available) {
            throw BitPerfectTransportException("unsupported")
        }
        val usb = UsbDirectDevices.manager(context) ?: throw BitPerfectTransportException("no_usb")
        val device = UsbDirectDevices.audioDevice(usb) ?: throw BitPerfectTransportException("no_usb")
        if (!usb.hasPermission(device)) throw BitPerfectTransportException("permission_denied")
        val profile = UsbDacProfileStore.getOrDefault(device)
        activeProfile = profile
        val liveCaps = UsbdacSessionHost.cachedCapabilities(device.deviceId)
        val resolvedMode = if (liveCaps != null) {
            UsbdacSessionHost.resolveDsdMode(liveCaps, dsdBitRate, channels, profile.dsdPreference)
        } else {
            UsbdacSessionHost.resolveDsdMode(
                UsbdacSessionHost.persistedDsdCapabilities(context, device),
                dsdBitRate,
                channels,
                profile.dsdPreference,
            )
        }
        val requestedMode = if (resolvedMode != DsdTransportMode.NONE) resolvedMode else DsdTransportMode.NATIVE_DSD
        val rgOffset = if (profile.hardwareReplayGainEnabled) activeReplayGainDb else 0.0
        val transport = UsbdacDirectTransport.open(
            context = context,
            device = device,
            rate = dsdBitRate / 8,
            channels = channels,
            sourceBits = 1,
            convert = false,
            allowFixedVolume = BitPerfectSettings.usbAllowFixedVolume.value ||
                profile.volumePreference == DacVolumePreference.FIXED_100,
            rememberedDb = UsbDirectDevices.rememberedVolume(device),
            dsdBitRate = dsdBitRate,
            requestedDsdMode = requestedMode,
            profile = profile,
            replayGainDb = rgOffset,
        )
        val hwSnapshot = transport.volume
        val effectiveHwSnap = if (hwSnapshot != null) {
            val baseDb = UsbDirectDevices.rememberedVolume(device)
                ?: minOf(DacVolume.dbOf(hwSnapshot, DEFAULT_MEDIUM_VOLUME), -24.0)
            userBaseHardwareDb = baseDb
            val rgRes = computeHardwareReplayGainTarget(
                userBaseDb = baseDb,
                replayGainDb = rgOffset,
                snapshot = hwSnapshot,
                userConfirmedCeilingDb = UsbdacSessionHost.userConfirmedVolumeDb(device.deviceId),
            )
            hardwareReplayGainActive = rgRes.active
            hardwareReplayGainAppliedDb = rgRes.appliedOffsetDb
            hwSnapshot.copy(currentDb = baseDb.coerceIn(hwSnapshot.minDb, hwSnapshot.maxDb))
        } else {
            userBaseHardwareDb = null
            hardwareReplayGainActive = false
            hardwareReplayGainAppliedDb = 0.0
            null
        }
        synchronized(this) {
            owner = requester
            active = transport
            _hardwareVolume.value = effectiveHwSnap
            directReleasedAtMs = 0L
        }
        DacVolume.onSnapshot(effectiveHwSnap)
        DacVolume.onSoftwareLevel(null)
        onStateChanged?.invoke()
        transport
    }

    internal fun rememberSoftwareVolume(fraction: Float) {
        val usb = active as? DirectUsbTransport ?: return
        if (usb.usesNativeSoftwareGain) {
            usb.setSoftwareGain(DacVolume.linearGainForFraction(fraction))
        }
        UsbDirectDevices.rememberSoftwareVolume(usb.usbDeviceId, usb.usbSoftwareVolumeKey, fraction)
    }

    private fun publishVolume(snapshot: UsbVolume.Snapshot?) {
        _hardwareVolume.value = snapshot
        DacVolume.onSnapshot(snapshot)
        onStateChanged?.invoke()
    }

    internal fun release(requester: Any) {
        val released = synchronized(this) {
            if (owner !== requester) return
            if (active is DirectUsbTransport) {
                directReleasedAtMs = android.os.SystemClock.elapsedRealtime()
            }
            owner = null
            active = null
            _hardwareVolume.value = null
            userBaseHardwareDb = null
            hardwareReplayGainActive = false
            hardwareReplayGainAppliedDb = 0.0
            true
        }
        if (released) {
            DacVolume.onSnapshot(null)
            DacVolume.onSoftwareLevel(null)
            onStateChanged?.invoke()
        }
    }

    /**
     * Updates the active track's ReplayGain offset in dB. When a Direct USB DAC
     * with UAC Hardware Feature Unit volume is active and Hardware ReplayGain is
     * enabled, shifts the hardware attenuator immediately without touching PCM.
     */
    fun setReplayGainOffsetDb(gainDb: Double?) {
        val sanitized = if (gainDb != null && gainDb.isFinite()) gainDb.coerceIn(-18.0, 12.0) else 0.0
        activeReplayGainDb = sanitized
        reapplyHardwareReplayGain()
    }

    private fun reapplyHardwareReplayGain() {
        val transport = active as? DirectUsbTransport ?: run {
            hardwareReplayGainActive = false
            hardwareReplayGainAppliedDb = 0.0
            onStateChanged?.invoke()
            return
        }
        val hwSnap = transport.volume
        if (hwSnap == null || transport.isSoftwareVolume) {
            hardwareReplayGainActive = false
            hardwareReplayGainAppliedDb = 0.0
            onStateChanged?.invoke()
            return
        }
        val enabled = activeProfile?.hardwareReplayGainEnabled ?: BitPerfectSettings.hardwareReplayGainEnabled.value
        val baseDb = userBaseHardwareDb ?: hwSnap.currentDb
        val effectiveRg = if (enabled) activeReplayGainDb else 0.0
        val res = computeHardwareReplayGainTarget(
            userBaseDb = baseDb,
            replayGainDb = effectiveRg,
            snapshot = hwSnap,
            userConfirmedCeilingDb = UsbdacSessionHost.userConfirmedVolumeDb(transport.usbDeviceId),
        )
        hardwareReplayGainActive = enabled && res.active
        hardwareReplayGainAppliedDb = if (enabled) res.appliedOffsetDb else 0.0
        volumeExecutor.execute {
            runCatching { transport.setVolume(res.targetHardwareDb) }
                .onSuccess { onStateChanged?.invoke() }
                .onFailure { Log.w(TAG, "Hardware ReplayGain UAC write failed", it) }
        }
    }

    fun setHardwareVolume(db: Double) {
        if (pendingVolume.getAndSet(db) != null) return
        volumeExecutor.execute {
            val baseTarget = pendingVolume.getAndSet(null) ?: return@execute
            val transport = active as? DirectUsbTransport ?: return@execute
            userBaseHardwareDb = baseTarget
            val hwSnap = transport.volume
            val enabled = activeProfile?.hardwareReplayGainEnabled ?: BitPerfectSettings.hardwareReplayGainEnabled.value
            val effectiveTarget = if (hwSnap != null && enabled && kotlin.math.abs(activeReplayGainDb) >= 0.05) {
                val res = computeHardwareReplayGainTarget(
                    userBaseDb = baseTarget,
                    replayGainDb = activeReplayGainDb,
                    snapshot = hwSnap,
                    userConfirmedCeilingDb = baseTarget,
                )
                hardwareReplayGainActive = res.active
                hardwareReplayGainAppliedDb = res.appliedOffsetDb
                res.targetHardwareDb
            } else {
                hardwareReplayGainActive = false
                hardwareReplayGainAppliedDb = 0.0
                baseTarget
            }
            runCatching { transport.setVolume(effectiveTarget) }
                .onSuccess { snapshot ->
                    UsbDirectDevices.rememberVolume(transport.usbDeviceId, transport.usbVolumeKey, baseTarget)
                    val uiSnapshot = snapshot.copy(currentDb = baseTarget.coerceIn(snapshot.minDb, snapshot.maxDb))
                    if (pendingVolume.get() == null) publishVolume(uiSnapshot) else _hardwareVolume.value = uiSnapshot
                }
                .onFailure { Log.w(TAG, "USB volume change failed", it) }
        }
    }

    internal fun applyActiveDacProfileUpdate(profile: UsbDacProfile) {
        UsbDacProfileStore.save(profile)
        val curTransport = active as? DirectUsbTransport
        if (curTransport != null && curTransport.dacProfileKey == profile.dacKey) {
            activeProfile = profile
            curTransport.setKeepDacParked(profile.keepDacParked)
            reapplyHardwareReplayGain()
        } else {
            onStateChanged?.invoke()
        }
    }

    internal fun currentDacProfile(context: Context?): UsbDacProfile? {
        activeProfile?.let { return it }
        val ctx = context ?: appContext ?: return null
        val dev = UsbDirectDevices.manager(ctx)?.let(UsbDirectDevices::audioDevice) ?: return null
        return UsbDacProfileStore.getOrDefault(dev)
    }

    internal fun activeUsbXray(): Map<String, Any?>? =
        runCatching { (active as? DirectUsbTransport)?.usbXraySnapshot() }.getOrNull()

    /**
     * Pure integer-ratio-only oversampling target resolver (never cross-family
     * 44.1 <-> 48 kHz). Returns [sourceRate] when [mode] is OFF or no integer
     * multiple is supported by the connected DAC.
     */
    internal fun resolveOversampledRate(
        sourceRate: Int,
        mode: OversamplingMode,
        supportedRates: Collection<Int>?,
    ): Int {
        if (mode == OversamplingMode.OFF || sourceRate <= 0) return sourceRate
        val rates = supportedRates?.filter { it > sourceRate && it % sourceRate == 0 }?.sorted()
        if (rates.isNullOrEmpty()) {
            // When DAC capabilities aren't cached yet, honor explicit 2x/4x up to 384 kHz safely.
            val mult = mode.multiplier
            if (mult > 1) {
                val cand = sourceRate * mult
                if (cand <= 384_000) return cand
            }
            return sourceRate
        }
        return when (mode) {
            OversamplingMode.OFF -> sourceRate
            OversamplingMode.X2 -> rates.firstOrNull { it == sourceRate * 2 } ?: sourceRate
            OversamplingMode.X4 -> rates.firstOrNull { it == sourceRate * 4 }
                ?: rates.firstOrNull { it == sourceRate * 2 }
                ?: sourceRate
            OversamplingMode.MAX_INTEGER -> rates.lastOrNull { it <= 768_000 } ?: sourceRate
        }
    }

    @Synchronized
    internal fun markFailed(
        context: Context,
        sampleRate: Int,
        channels: Int,
        sourceBits: Int,
        reason: String,
        requester: Any,
    ) {
        // Standby/secondary players hitting "busy" while another sink actively owns
        // the exclusive DAC must never poison the cache or overwrite live status.
        if (reason == "busy" || (owner != null && owner !== requester)) {
            Log.d(TAG, "Ignoring secondary sink failure ($reason) while active owner holds output")
            return
        }
        val mode = BitPerfectSettings.bitPerfectMode.value
        val resolvedDeviceId = when (mode) {
            BitPerfectMode.USB_ANDROID ->
                context.getSystemService(AudioManager::class.java)?.let(::usbAudioOutputDevice)?.id ?: NO_DEVICE
            BitPerfectMode.USB_DIRECT ->
                UsbDirectDevices.manager(context)?.let(UsbDirectDevices::audioDevice)?.deviceId ?: NO_DEVICE
            else -> NO_DEVICE
        }
        failures.mark(
            failureScope(mode, resolvedDeviceId),
            key(mode, resolvedDeviceId, sampleRate, channels, sourceBits),
        )
        Log.i(TAG, "Bit-perfect output unavailable ($reason) for $sampleRate Hz/$channels ch/$sourceBits-bit")
        _status.value = Status(fallbackReason = reason)
        recomputeReady()
    }

    @Synchronized
    internal fun publish(status: Status, requester: Any) {
        if (owner != null && owner !== requester) return
        _status.value = status
        recomputeReady()
    }

    @Synchronized
    internal fun publishIdle(requester: Any) {
        if (owner != null && owner !== requester) return
        val cur = _status.value
        if (cur.active || cur.openingUsb) {
            _status.value = Status(fallbackReason = cur.fallbackReason)
        }
        recomputeReady()
    }

    @Synchronized
    internal fun clearFallback(reason: String) {
        if (!_status.value.active && _status.value.fallbackReason == reason) {
            _status.value = Status()
            recomputeReady()
        }
    }

    // Avoid @Synchronized here: BitPerfectBridge.buildPayload calls this from the main
    // thread while UsbDirectTransport.open() or hardware volume control may be in flight.
    internal fun activeFramesDelivered(): Long =
        runCatching { active?.playedFrames() ?: 0L }.getOrDefault(0L)

    internal fun activeUsbTelemetry(): UsbDirectTransport.LiveTelemetry? =
        runCatching { (active as? DirectUsbTransport)?.liveTelemetry() }.getOrNull()

    internal fun failureScope(
        mode: BitPerfectMode,
        deviceId: Int,
        convertForLimitedDac: Boolean = BitPerfectSettings.convertForLimitedDac.value,
        usbAllowFixedVolume: Boolean = BitPerfectSettings.usbAllowFixedVolume.value,
        oversampling: OversamplingMode = BitPerfectSettings.oversamplingMode.value,
        pcmToDsd: PcmToDsdMode = BitPerfectSettings.pcmToDsdMode.value,
        dsdPref: DacDsdPreference = BitPerfectSettings.dsdPreference.value,
    ): String =
        "$mode/$deviceId/$convertForLimitedDac/$usbAllowFixedVolume/${oversampling.wire}/${pcmToDsd.wire}/${dsdPref.wire}"

    private fun key(mode: BitPerfectMode, deviceId: Int, rate: Int, channels: Int, bits: Int) =
        "$mode/$deviceId/$rate/$channels/$bits"
}
