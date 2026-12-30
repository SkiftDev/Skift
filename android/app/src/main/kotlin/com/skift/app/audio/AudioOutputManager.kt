package com.skift.app.audio

import android.bluetooth.BluetoothA2dp
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaRouter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.KeyEvent
import com.skift.app.audio.bitperfect.BitPerfectBridge
import com.skift.app.audio.bitperfect.BitPerfectOutput
import com.skift.app.audio.bitperfect.DacVolume
import com.skift.app.dsp.SystemEqualizerManager
import com.ryanheise.just_audio.AudioPlayer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.ceil
import kotlin.math.roundToInt

/**
 * Spotify Connect-style Android audio output detector & switcher.
 *
 * Uses [AudioManager.getDevices] + [MediaRouter] + [AudioDeviceCallback] to
 * surface real connected Bluetooth headphones/speakers, USB-C DACs, wired
 * headsets, HDMI sinks, and the built-in phone speaker with exact device names,
 * live plug/unplug notifications, real hardware volume control, and instant
 * per-player routing via Media3 [ExoPlayer.setPreferredAudioDevice].
 */
class AudioOutputManager(
    private val context: Context,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "com.skift.app/audio_output"
        const val EVENT_CHANNEL = "com.skift.app/audio_output_events"
        private const val ACTION_VOLUME_CHANGED = "android.media.VOLUME_CHANGED_ACTION"
        private const val ACTION_A2DP_ACTIVE_DEVICE_CHANGED =
            "android.bluetooth.a2dp.profile.action.ACTIVE_DEVICE_CHANGED"
        private const val ACTION_LAUNCH_MEDIA_OUTPUT_DIALOG =
            "com.android.systemui.action.LAUNCH_MEDIA_OUTPUT_DIALOG"
        private const val PREFS_NAME = "skift_audio_output_prefs"
        private const val KEY_PRECISE_VOLUME_ENABLED = "precise_volume_enabled"
    }

    private val audioManager =
        context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val mediaRouter =
        context.getSystemService(Context.MEDIA_ROUTER_SERVICE) as? MediaRouter
    private val prefs =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private var selectedDeviceId: Int? = null
    private var receiverRegistered = false
    private var deviceCallbackRegistered = false
    private var started = false

    @Volatile
    private var preciseVolumeEnabled: Boolean =
        prefs.getBoolean(KEY_PRECISE_VOLUME_ENABLED, false)
    private var preciseVolumePercent: Int = (getSystemMusicVolumeNormalized() * 100.0).roundToInt().coerceIn(0, 100)
    private var lastAppliedHwStep: Int = -1
    private var lastPreciseHwWriteMs: Long = 0L
    private var hardwareVolumeEventSeq: Int = 0

    val isPreciseVolumeEnabled: Boolean
        get() = preciseVolumeEnabled

    private val audioDeviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
            // When a new external device connects (e.g. Bluetooth earbuds), follow
            // Android's natural auto-switch unless the user explicitly switches back.
            val addedExternal = addedDevices?.any { isExternalMediaOutput(it.type) } == true
            if (addedExternal) {
                selectedDeviceId = null
                AudioPlayer.setPreferredAudioDeviceGlobal(null)
            }
            syncPrecisePercentFromSystem()
            pushStateToFlutter()
        }

        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
            if (selectedDeviceId != null &&
                removedDevices?.any { it.id == selectedDeviceId } == true
            ) {
                selectedDeviceId = null
                AudioPlayer.setPreferredAudioDeviceGlobal(null)
            }
            syncPrecisePercentFromSystem()
            pushStateToFlutter()
        }
    }

    private val routeBroadcastReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            when (intent?.action) {
                ACTION_A2DP_ACTIVE_DEVICE_CHANGED,
                BluetoothA2dp.ACTION_CONNECTION_STATE_CHANGED,
                AudioManager.ACTION_AUDIO_BECOMING_NOISY,
                Intent.ACTION_HEADSET_PLUG -> {
                    syncPrecisePercentFromSystem()
                    pushStateToFlutter()
                }
                ACTION_VOLUME_CHANGED -> {
                    if (preciseVolumeEnabled) {
                        val elapsed = SystemClock.elapsedRealtime() - lastPreciseHwWriteMs
                        if (elapsed < 450L) {
                            return
                        }
                        val currentStep = currentSystemHwStep()
                        if (currentStep != lastAppliedHwStep) {
                            syncPrecisePercentFromSystem()
                        }
                    }
                    pushStateToFlutter()
                }
            }
        }
    }

    fun attach(messenger: BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
        start()
    }

    fun start() {
        if (started) return
        started = true
        SystemEqualizerManager.registerAudioOutputSync { pct, fromSystemEq ->
            preciseVolumePercent = pct.coerceIn(0, 100)
            lastPreciseHwWriteMs = SystemClock.elapsedRealtime()
            lastAppliedHwStep = currentSystemHwStep()
            if (fromSystemEq && !preciseVolumeEnabled) {
                // Keep internal player at unity if internal precise volume is off
                AudioPlayer.setPreciseVolumeScaleGlobal(1.0f)
            }
            pushStateToFlutter()
        }
        if (preciseVolumeEnabled) {
            syncPrecisePercentFromSystem()
        }
        if (!deviceCallbackRegistered) {
            try {
                audioManager.registerAudioDeviceCallback(audioDeviceCallback, mainHandler)
                deviceCallbackRegistered = true
            } catch (_: Throwable) {
            }
        }
        if (!receiverRegistered) {
            val filter = IntentFilter().apply {
                addAction(BluetoothA2dp.ACTION_CONNECTION_STATE_CHANGED)
                addAction(ACTION_A2DP_ACTIVE_DEVICE_CHANGED)
                addAction(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
                addAction(Intent.ACTION_HEADSET_PLUG)
                addAction(ACTION_VOLUME_CHANGED)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    context.registerReceiver(
                        routeBroadcastReceiver,
                        filter,
                        Context.RECEIVER_EXPORTED,
                    )
                } else {
                    @Suppress("DEPRECATION")
                    context.registerReceiver(routeBroadcastReceiver, filter)
                }
                receiverRegistered = true
            } catch (_: Throwable) {
            }
        }
    }

    fun stop() {
        started = false
        SystemEqualizerManager.registerAudioOutputSync(null)
        if (deviceCallbackRegistered) {
            try {
                audioManager.unregisterAudioDeviceCallback(audioDeviceCallback)
            } catch (_: Throwable) {
            }
            deviceCallbackRegistered = false
        }
        if (receiverRegistered) {
            try {
                context.unregisterReceiver(routeBroadcastReceiver)
            } catch (_: Throwable) {
            }
            receiverRegistered = false
        }
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        eventSink = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        pushStateToFlutter()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getState" -> result.success(buildStatePayload())
            "refresh" -> {
                syncPrecisePercentFromSystem()
                runCatching { BitPerfectOutput.refreshReady(context) }
                runCatching { BitPerfectBridge.pushStateToFlutter() }
                val payload = buildStatePayload()
                pushStateToFlutter()
                result.success(payload)
            }
            "selectDevice" -> {
                val targetId = call.argument<Int>("id")
                val ok = selectOutputDevice(targetId)
                pushStateToFlutter()
                result.success(
                    mapOf(
                        "ok" to ok,
                        "state" to buildStatePayload(),
                    ),
                )
            }
            "setVolume" -> {
                val vol = (call.argument<Number>("volume")?.toDouble() ?: 0.5)
                    .coerceIn(0.0, 1.0)
                setMusicVolume(vol)
                pushStateToFlutter()
                result.success(true)
            }
            "setPreciseVolumeEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                setPreciseVolumeEnabled(enabled)
                pushStateToFlutter()
                result.success(buildStatePayload())
            }
            "stepPreciseVolume" -> {
                val delta = call.argument<Int>("delta") ?: 0
                stepPreciseVolume(delta, fromHardwareKey = false)
                result.success(buildStatePayload())
            }
            "openSystemOutputSwitcher" -> {
                result.success(openSystemOutputSwitcher())
            }
            "openBluetoothSettings" -> {
                result.success(openBluetoothSettings())
            }
            else -> result.notImplemented()
        }
    }

    private fun pushStateToFlutter() {
        if (eventSink == null) return
        val payload = buildStatePayload()
        mainHandler.post {
            try {
                eventSink?.success(payload)
            } catch (_: Throwable) {
            }
        }
    }

    private fun selectOutputDevice(targetId: Int?): Boolean {
        if (targetId == null) {
            selectedDeviceId = null
            com.skift.app.dsp.SkiftDspEngine.presets?.observer?.prefer(null)
            AudioPlayer.setPreferredAudioDeviceGlobal(null)
            return true
        }
        val outputs = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        val match = outputs.firstOrNull { it.id == targetId } ?: return false
        selectedDeviceId = match.id
        com.skift.app.dsp.SkiftDspEngine.presets?.observer?.prefer(match.id)
        AudioPlayer.setPreferredAudioDeviceGlobal(match)
        return true
    }

    /**
     * Intercepts physical hardware Volume Up / Volume Down key presses when
     * Precise Volume is enabled so each click steps by exactly +1% or -1%
     * instead of Android's coarse 15-step (~7%) jump.
     */
    fun handleVolumeKeyEvent(event: KeyEvent): Boolean {
        val code = event.keyCode
        if (code != KeyEvent.KEYCODE_VOLUME_UP && code != KeyEvent.KEYCODE_VOLUME_DOWN) {
            return false
        }
        // When Direct USB DAC hardware volume is active,
        // route hardware volume keys directly to the DAC's Feature Unit (16 steps).
        if (DacVolume.level.value != null) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                val delta = if (code == KeyEvent.KEYCODE_VOLUME_UP) +1 else -1
                DacVolume.step(delta)
            }
            return true
        }
        if (!preciseVolumeEnabled && !SystemEqualizerManager.isPreciseVolumeEnabled()) return false
        if (event.action == KeyEvent.ACTION_DOWN) {
            val delta = if (code == KeyEvent.KEYCODE_VOLUME_UP) 1 else -1
            if (preciseVolumeEnabled) {
                stepPreciseVolume(delta, fromHardwareKey = true)
            } else {
                SystemEqualizerManager.stepPreciseVolumeFromNotification(context, delta)
                hardwareVolumeEventSeq++
                pushStateToFlutter()
            }
        }
        return true
    }

    private fun setPreciseVolumeEnabled(enabled: Boolean) {
        preciseVolumeEnabled = enabled
        prefs.edit().putBoolean(KEY_PRECISE_VOLUME_ENABLED, enabled).apply()
        if (enabled) {
            syncPrecisePercentFromSystem()
            applyPreciseVolumePercent(preciseVolumePercent)
        } else {
            AudioPlayer.setPreciseVolumeScaleGlobal(1.0f)
            SystemEqualizerManager.onExternalPreciseVolumeUpdated(preciseVolumePercent, 1.0f)
            lastAppliedHwStep = -1
            setSystemMusicVolumeNormalized(preciseVolumePercent / 100.0)
        }
    }

    private fun stepPreciseVolume(delta: Int, fromHardwareKey: Boolean) {
        if (delta == 0) return
        val next = (preciseVolumePercent + delta).coerceIn(0, 100)
        preciseVolumePercent = next
        if (preciseVolumeEnabled) {
            applyPreciseVolumePercent(next)
        } else {
            setSystemMusicVolumeNormalized(next / 100.0)
        }
        if (fromHardwareKey) {
            hardwareVolumeEventSeq++
        }
        pushStateToFlutter()
    }

    private fun applyPreciseVolumePercent(percent: Int) {
        val clampedPercent = percent.coerceIn(0, 100)
        preciseVolumePercent = clampedPercent
        val targetGain = clampedPercent / 100.0
        val maxHw = try {
            audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        } catch (_: Throwable) {
            15
        }.coerceAtLeast(1)

        if (clampedPercent <= 0) {
            lastAppliedHwStep = 0
            lastPreciseHwWriteMs = SystemClock.elapsedRealtime()
            try {
                audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, 0, 0)
            } catch (_: Throwable) {
            }
            AudioPlayer.setPreciseVolumeScaleGlobal(0.0f)
            SystemEqualizerManager.onExternalPreciseVolumeUpdated(0, 0.0f)
            return
        }

        // Select the ceiling hardware step just above targetGain to preserve
        // dynamic range & low noise floor, then apply exact sub-step fine gain.
        val hwStep = ceil(targetGain * maxHw).toInt().coerceIn(1, maxHw)
        val hwGain = hwStep.toDouble() / maxHw.toDouble()
        val fineScale = (targetGain / hwGain).toFloat().coerceIn(0.0f, 1.0f)

        if (currentSystemHwStep() != hwStep) {
            lastAppliedHwStep = hwStep
            lastPreciseHwWriteMs = SystemClock.elapsedRealtime()
            try {
                audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, hwStep, 0)
            } catch (_: Throwable) {
            }
        } else {
            lastAppliedHwStep = hwStep
        }
        AudioPlayer.setPreciseVolumeScaleGlobal(fineScale)
        SystemEqualizerManager.onExternalPreciseVolumeUpdated(clampedPercent, fineScale)
    }

    private fun currentSystemHwStep(): Int {
        return try {
            audioManager.getStreamVolume(AudioManager.STREAM_MUSIC)
        } catch (_: Throwable) {
            0
        }
    }

    private fun syncPrecisePercentFromSystem() {
        val norm = getSystemMusicVolumeNormalized()
        preciseVolumePercent = (norm * 100.0).roundToInt().coerceIn(0, 100)
        lastAppliedHwStep = currentSystemHwStep()
        if (preciseVolumeEnabled) {
            AudioPlayer.setPreciseVolumeScaleGlobal(1.0f)
            SystemEqualizerManager.onExternalPreciseVolumeUpdated(preciseVolumePercent, 1.0f)
        }
    }

    private fun setMusicVolume(normalized: Double) {
        val clamped = normalized.coerceIn(0.0, 1.0)
        // When Direct USB DAC volume (hardware Feature Unit or safe in-app software)
        // is active, drive DacVolume directly so the Audio Output modal slider
        // controls the USB DAC without touching AudioFlinger.
        if (DacVolume.level.value != null) {
            DacVolume.set(clamped.toFloat())
            preciseVolumePercent = (clamped * 100.0).roundToInt().coerceIn(0, 100)
            pushStateToFlutter()
            return
        }
        if (preciseVolumeEnabled) {
            applyPreciseVolumePercent((clamped * 100.0).roundToInt())
        } else {
            setSystemMusicVolumeNormalized(clamped)
            preciseVolumePercent = (clamped * 100.0).roundToInt().coerceIn(0, 100)
        }
    }

    private fun setSystemMusicVolumeNormalized(normalized: Double) {
        try {
            val max = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            if (max <= 0) return
            val target = (normalized * max).roundToInt().coerceIn(0, max)
            audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
        } catch (_: Throwable) {
        }
    }

    private fun getSystemMusicVolumeNormalized(): Double {
        return try {
            val max = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            if (max <= 0) 0.5 else {
                (audioManager.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max.toDouble())
                    .coerceIn(0.0, 1.0)
            }
        } catch (_: Throwable) {
            0.5
        }
    }

    private fun getMusicVolume(): Double {
        val dacLevel = DacVolume.level.value
        if (dacLevel != null) {
            return dacLevel.toDouble().coerceIn(0.0, 1.0)
        }
        return if (preciseVolumeEnabled) {
            (preciseVolumePercent / 100.0).coerceIn(0.0, 1.0)
        } else {
            getSystemMusicVolumeNormalized()
        }
    }

    private fun openSystemOutputSwitcher(): Boolean {
        // Android 11+ native Media Output Switcher (same dialog Spotify uses for OEM switching)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val switcherIntent = Intent(ACTION_LAUNCH_MEDIA_OUTPUT_DIALOG).apply {
                    setPackage("com.android.systemui")
                    putExtra("package_name", context.packageName)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.sendBroadcast(switcherIntent)
                // Also try startActivity fallback if SystemUI expects an activity on some OEMs
                val activityIntent = Intent(ACTION_LAUNCH_MEDIA_OUTPUT_DIALOG).apply {
                    putExtra("package_name", context.packageName)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (activityIntent.resolveActivity(context.packageManager) != null) {
                    context.startActivity(activityIntent)
                }
                return true
            } catch (_: Throwable) {
            }
        }
        return openBluetoothSettings()
    }

    private fun openBluetoothSettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_BLUETOOTH_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun buildStatePayload(): Map<String, Any?> {
        val rawOutputs = try {
            audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        } catch (_: Throwable) {
            emptyArray()
        }

        val mediaRouteName = resolveActiveMediaRouteName()
        val phoneModel = Build.MODEL?.trim().orEmpty()

        // Prefer A2DP/BLE over SCO when the same Bluetooth device exposes multiple profiles.
        val hasHighQualityBt = rawOutputs.any { isBluetoothMediaType(it.type) }

        val candidates = mutableListOf<AudioDeviceInfo>()
        for (info in rawOutputs) {
            if (!isMediaOutputType(info.type, includeSco = !hasHighQualityBt)) continue
            candidates.add(info)
        }

        // Deduplicate by (kind, normalizedName/address) keeping the highest-priority profile.
        val deduped = linkedMapOf<String, AudioDeviceInfo>()
        val sortedCandidates = candidates.sortedByDescending { priorityForType(it.type) }
        for (info in sortedCandidates) {
            val kind = kindForType(info.type)
            val address = safeAddress(info)
            val rawName = info.productName?.toString()?.trim().orEmpty()
            val dedupeKey = when {
                kind == "speaker" -> "speaker"
                address.isNotEmpty() -> "$kind:$address"
                rawName.isNotEmpty() -> "$kind:${rawName.lowercase()}"
                else -> "$kind:${info.id}"
            }
            if (!deduped.containsKey(dedupeKey)) {
                deduped[dedupeKey] = info
            }
        }

        val orderedInfos = deduped.values.sortedWith(
            compareByDescending<AudioDeviceInfo> { priorityForType(it.type) }
                .thenBy { it.productName?.toString()?.lowercase().orEmpty() },
        )

        // Determine active device ID
        val explicitSelected = selectedDeviceId?.takeIf { id ->
            orderedInfos.any { it.id == id }
        }
        if (explicitSelected == null && selectedDeviceId != null) {
            selectedDeviceId = null
            AudioPlayer.setPreferredAudioDeviceGlobal(null)
        }

        val activeId: Int? = explicitSelected
            ?: com.skift.app.audio.pipeline.AudioPipelineProbe.resolveActiveOutputDevice(audioManager)?.id
            ?: orderedInfos.firstOrNull { info ->
                isExternalMediaOutput(info.type) &&
                    mediaRouteName.isNotEmpty() &&
                    info.productName?.toString()?.trim()?.equals(mediaRouteName, ignoreCase = true) == true
            }?.id
            ?: orderedInfos.firstOrNull { isExternalMediaOutput(it.type) }?.id
            ?: orderedInfos.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }?.id
            ?: orderedInfos.firstOrNull()?.id

        val deviceMaps = orderedInfos.map { info ->
            val kind = kindForType(info.type)
            val rawProductName = info.productName?.toString()?.trim().orEmpty()
            val resolvedName = resolveDisplayName(
                info = info,
                kind = kind,
                rawProductName = rawProductName,
                phoneModel = phoneModel,
                mediaRouteName = mediaRouteName,
            )
            val maxSampleRate = info.sampleRates.maxOrNull() ?: 0
            val subtitle = buildSubtitle(info.type, kind, phoneModel, maxSampleRate)
            mapOf(
                "id" to info.id,
                "name" to resolvedName,
                "subtitle" to subtitle,
                "kind" to kind,
                "isActive" to (info.id == activeId),
                "isExternal" to isExternalMediaOutput(info.type),
                "maxSampleRateHz" to maxSampleRate,
                "address" to safeAddress(info),
                "presetKey" to com.skift.app.dsp.PlaybackRouteObserver.describe(context,info).key,
            )
        }

        val activeMap = deviceMaps.firstOrNull { it["isActive"] == true }
        val maxHwSteps = try {
            audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        } catch (_: Throwable) {
            15
        }.coerceAtLeast(1)
        return mapOf(
            "devices" to deviceMaps,
            "activeDeviceId" to activeId,
            "activeDeviceName" to (activeMap?.get("name") as? String ?: "This phone"),
            "isExternalActive" to (activeMap?.get("isExternal") as? Boolean ?: false),
            "volume" to getMusicVolume(),
            "preciseVolumeEnabled" to preciseVolumeEnabled,
            "preciseVolumePercent" to preciseVolumePercent,
            "systemVolumeSteps" to maxHwSteps,
            "hardwareVolumeEventSeq" to hardwareVolumeEventSeq,
            "supported" to true,
        )
    }

    private fun resolveActiveMediaRouteName(): String {
        return try {
            @Suppress("DEPRECATION")
            val route = mediaRouter?.getSelectedRoute(MediaRouter.ROUTE_TYPE_LIVE_AUDIO)
            @Suppress("DEPRECATION")
            route?.getName(context)?.toString()?.trim().orEmpty()
        } catch (_: Throwable) {
            ""
        }
    }

    private fun resolveDisplayName(
        info: AudioDeviceInfo,
        kind: String,
        rawProductName: String,
        phoneModel: String,
        mediaRouteName: String,
    ): String {
        if (kind == "speaker") {
            return "This phone"
        }
        val isGenericPhoneName = rawProductName.isEmpty() ||
            (phoneModel.isNotEmpty() && rawProductName.equals(phoneModel, ignoreCase = true))
        if (!isGenericPhoneName) {
            return rawProductName
        }
        if (kind == "bluetooth" &&
            mediaRouteName.isNotEmpty() &&
            !mediaRouteName.equals("Phone", ignoreCase = true) &&
            !mediaRouteName.equals(phoneModel, ignoreCase = true)
        ) {
            return mediaRouteName
        }
        return when (kind) {
            "bluetooth" -> "Bluetooth audio"
            "usb" -> "USB Audio DAC"
            "wired" -> "Wired headphones"
            "hdmi" -> "HDMI audio"
            else -> rawProductName.ifEmpty { "Audio output" }
        }
    }

    private fun buildSubtitle(
        type: Int,
        kind: String,
        phoneModel: String,
        maxSampleRateHz: Int,
    ): String {
        val rateSuffix = if (maxSampleRateHz >= 44100) {
            val khz = maxSampleRateHz / 1000.0
            val formatted = if (maxSampleRateHz % 1000 == 0) {
                "${maxSampleRateHz / 1000} kHz"
            } else {
                String.format(java.util.Locale.US, "%.1f kHz", khz)
            }
            " · $formatted"
        } else {
            ""
        }
        return when (kind) {
            "speaker" -> phoneModel.ifEmpty { "Phone speaker" }
            "bluetooth" -> {
                val proto = when {
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                        (type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                            type == AudioDeviceInfo.TYPE_BLE_SPEAKER) -> "Bluetooth LE"
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
                        type == AudioDeviceInfo.TYPE_HEARING_AID -> "Hearing aid"
                    else -> "Bluetooth"
                }
                "$proto$rateSuffix"
            }
            "usb" -> "USB-C DAC$rateSuffix"
            "wired" -> "Wired headphones$rateSuffix"
            "hdmi" -> "External display$rateSuffix"
            else -> "Audio output$rateSuffix"
        }
    }

    private fun safeAddress(info: AudioDeviceInfo): String {
        if (Build.VERSION.SDK_INT >= 31 && isBluetoothMediaType(info.type) &&
            context.checkSelfPermission(android.Manifest.permission.BLUETOOTH_CONNECT) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED) return ""
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                info.address.trim()
            } catch (_: Throwable) {
                ""
            }
        } else {
            ""
        }
    }

    private fun isBluetoothMediaType(type: Int): Boolean {
        if (type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP) return true
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
            type == AudioDeviceInfo.TYPE_HEARING_AID
        ) {
            return true
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            (type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                type == AudioDeviceInfo.TYPE_BLE_SPEAKER ||
                type == AudioDeviceInfo.TYPE_BLE_BROADCAST)
        ) {
            return true
        }
        return false
    }

    private fun isExternalMediaOutput(type: Int): Boolean {
        if (isBluetoothMediaType(type)) return true
        return when (type) {
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
            AudioDeviceInfo.TYPE_USB_DEVICE,
            AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_USB_ACCESSORY,
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_LINE_ANALOG,
            AudioDeviceInfo.TYPE_LINE_DIGITAL,
            AudioDeviceInfo.TYPE_HDMI,
            AudioDeviceInfo.TYPE_HDMI_ARC,
            AudioDeviceInfo.TYPE_AUX_LINE -> true
            else -> Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                type == AudioDeviceInfo.TYPE_HDMI_EARC
        }
    }

    private fun isMediaOutputType(type: Int, includeSco: Boolean): Boolean {
        if (type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER) return true
        if (type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO) return includeSco
        return isExternalMediaOutput(type)
    }

    private fun kindForType(type: Int): String {
        if (isBluetoothMediaType(type) || type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO) {
            return "bluetooth"
        }
        return when (type) {
            AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "speaker"
            AudioDeviceInfo.TYPE_USB_DEVICE,
            AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_USB_ACCESSORY -> "usb"
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_LINE_ANALOG,
            AudioDeviceInfo.TYPE_LINE_DIGITAL -> "wired"
            AudioDeviceInfo.TYPE_HDMI,
            AudioDeviceInfo.TYPE_HDMI_ARC,
            AudioDeviceInfo.TYPE_AUX_LINE -> "hdmi"
            else -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                type == AudioDeviceInfo.TYPE_HDMI_EARC
            ) {
                "hdmi"
            } else {
                "other"
            }
        }
    }

    private fun priorityForType(type: Int): Int {
        return when {
            type == AudioDeviceInfo.TYPE_USB_DEVICE ||
                type == AudioDeviceInfo.TYPE_USB_HEADSET ||
                type == AudioDeviceInfo.TYPE_USB_ACCESSORY -> 100
            type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> 95
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                (type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                    type == AudioDeviceInfo.TYPE_BLE_SPEAKER) -> 92
            type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                type == AudioDeviceInfo.TYPE_WIRED_HEADSET -> 85
            type == AudioDeviceInfo.TYPE_HDMI ||
                type == AudioDeviceInfo.TYPE_HDMI_ARC -> 75
            type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> 60
            type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> 10
            else -> 20
        }
    }
}
