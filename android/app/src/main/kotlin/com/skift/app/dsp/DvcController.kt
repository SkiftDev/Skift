package com.skift.app.dsp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.audiofx.DynamicsProcessing
import android.os.Build
import android.util.Log
import com.skift.app.audio.bitperfect.BitPerfectOutput
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.abs

/**
 * DP input gain is fixed for the life of the AudioTrack. Only spend headroom
 * from the mixer when the phone attenuates the signal locally. A2DP may send
 * unity at any index, including when a headset also supports local volume.
 */
internal object DvcController {
    data class Level(
        val androidDb: Double, val targetDb: Double,
        val localVolume: Boolean = false, val bluetoothPort: Int? = null,
    ) {
        private val availableDb = if (targetDb <= -96) 0.0 else (-androidDb).coerceIn(0.0, RESERVE_DB)
        val makeupDb = if (localVolume) 0.0 else availableDb
        val padDb = if (localVolume) RESERVE_DB - availableDb else RESERVE_DB
        val masterDb = if (targetDb <= -96) -96.0
            else (targetDb - androidDb - availableDb).coerceAtMost(0.0)
    }

    // Build 1039's non-speaker DVC curve uses integer indices 1..100.
    // getStreamVolumeDb() describes the nominal curve, not guaranteed mixer headroom.
    fun level(step: Int, max: Int, db: Double): Level? {
        if (step == 0) return Level(-96.0, -96.0)
        if (step !in 1..max || !db.isFinite() || db !in -96.0..0.0) return null
        val x = (100L * step / max).coerceAtLeast(1).toInt()
        val target = when {
            x < 20 -> -58.0 + (x - 1) * 18.0 / 19.0
            x < 60 -> -40.0 + (x - 20) * 23.0 / 40.0
            else -> -17.0 + (x - 60) * 17.0 / 40.0
        }
        // Never compensate an unexpected route or nonstandard volume curve.
        return if (abs(target - db) <= 9.0) Level(db, target) else Level(db, db)
    }
    private const val TAG = "SkiftDVC"
    const val RESERVE_DB = 24.0
    private val executor = Executors.newSingleThreadScheduledExecutor { r ->
        Thread(r, "SkiftDvcControl").apply { isDaemon = true }
    }
    private val sessions = mutableMapOf<String, Int>()
    private val configured = mutableSetOf<String>()
    private val effects = mutableMapOf<String, DynamicsProcessing>()
    @Volatile private var manager: AudioManager? = null
    @Volatile private var changed: (() -> Unit)? = null
    @Volatile private var streamDb: Level? = null
    // A confirmation applies to one connected audio port only, never a
    // model name, saved preset, future connection or a second device.
    private var independentPort: Int? = null

    @Synchronized fun setIndependentVolume(port: Int, enabled: Boolean): Boolean {
        if (port <= 0 || readAndPublish()?.bluetoothPort != port) return false
        independentPort = if (enabled) port else null
        val now = readAndPublish()
        return now?.bluetoothPort == port && now.localVolume == enabled
    }

    @Synchronized fun install(context: Context, stateChangedCallback: () -> Unit) {
        changed = stateChangedCallback
        if (manager != null || Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        manager = am
        streamDb = readDb(am)
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.getIntExtra("android.media.EXTRA_VOLUME_STREAM_TYPE", -1) in
                    listOf(-1, AudioManager.STREAM_MUSIC)) refresh()
            }
        }
        val filter = IntentFilter().apply {
            addAction("android.media.VOLUME_CHANGED_ACTION")
            addAction("android.media.STREAM_DEVICES_CHANGED_ACTION")
        }
        if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        else {
            @Suppress("DEPRECATION")
            context.registerReceiver(receiver, filter)
        }
        am.registerAudioDeviceCallback(object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) = refresh()
            override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
                synchronized(this@DvcController) {
                    if (removedDevices?.any { it.id == independentPort } == true) independentPort = null
                }
                refresh()
            }
        }, null)
    }

    @Synchronized private fun readAndPublish(): Level? {
        val next = manager?.let(::readDb)
        if (next?.bluetoothPort != independentPort) independentPort = null
        if (streamDb != next) {
            val old = streamDb
            if (old?.localVolume == true && (next == null || old.bluetoothPort != next.bluetoothPort ||
                    (old.bluetoothPort == null && !next.localVolume))) {
                // PCM already queued for a local mixer has a smaller pad.
                // Drop the effect on reroute and wait for a fresh AudioTrack.
                effects.values.forEach(::release)
                effects.clear()
            }
            streamDb = next
            // A standby player can discover the new route before the
            // broadcast. The playing player must also receive that level.
            changed?.invoke()
        }
        return next
    }

    private fun refresh() {
        executor.execute { readAndPublish() }
        // Android can announce a device before media routing settles.
        // Read the current route again, never a captured volume value.
        executor.schedule({ readAndPublish() }, 350, TimeUnit.MILLISECONDS)
        executor.schedule({ readAndPublish() }, 1500, TimeUnit.MILLISECONDS)
    }

    // Do not attach a boost in response to a late onAudioSessionIdChanged.
    // It could then amplify PCM already queued at full scale.
    @Synchronized fun onSessionChanged(playerId: String, sessionId: Int) {
        if (sessions[playerId] == sessionId) return
        onPlayerDisposed(playerId)
        if (sessionId > 0) sessions[playerId] = sessionId
    }

    @Synchronized fun onOutputReconfiguring(playerId: String) {
        configured.remove(playerId)
        effects.remove(playerId)?.let(::release)
    }

    @Synchronized fun onPlayerDisposed(playerId: String) {
        configured.remove(playerId)
        sessions.remove(playerId)
        effects.remove(playerId)?.let(::release)
    }

    private fun release(dp: DynamicsProcessing) {
        runCatching { if (dp.hasControl()) dp.enabled = false }
        runCatching { dp.release() }
    }

    @Synchronized fun open(playerId: String, requested: Boolean): Boolean {
        val db = if (requested) readAndPublish() else null
        if (!configured.add(playerId)) return playerId in effects
        if (!requested || Build.VERSION.SDK_INT < Build.VERSION_CODES.P ||
            BitPerfectOutput.status.value.active) return false
        val sid = sessions[playerId] ?: return false
        if (sessions.values.count { it == sid } != 1) return false
        if (db == null) return false
        var effect: DynamicsProcessing? = null
        return try {
            val cfg = DynamicsProcessing.Config.Builder(
                DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
                2, false, 0, false, 0, false, 0, false,
            ).build()
            val dp = DynamicsProcessing(0, sid, cfg)
            effect = dp
            check(dp.hasControl())
            dp.setInputGainAllChannelsTo(RESERVE_DB.toFloat())
            check((0..1).all { abs(dp.getInputGainByChannelIndex(it) - RESERVE_DB) < 0.01 })
            dp.enabled = true
            check(dp.enabled && dp.hasControl())
            effects[playerId] = dp
            Log.i(TAG, "Paired id=$playerId sid=$sid dpDb=$RESERVE_DB streamDb=$db")
            true
        } catch (e: Exception) {
            effect?.let(::release)
            Log.w(TAG, "No DP control sid=$sid", e)
            false
        }
    }

    private fun readDb(am: AudioManager): Level? {
        val level = resolvedLevel(am)
        if (level != null) return level
        // A transient route/volume lookup failure must not drop a connected
        // A2DP stream to unprotected no-DVC gain. Never infer local headroom.
        @Suppress("DEPRECATION")
        return if (runCatching { am.isBluetoothA2dpOn }.getOrDefault(false)) Level(0.0, 0.0) else null
    }

    private fun resolvedLevel(am: AudioManager): Level? = runCatching {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P || am.isVolumeFixed) return null
        val route = if (Build.VERSION.SDK_INT >= 33) {
            am.getAudioDevicesForAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build()).singleOrNull()
        } else {
            @Suppress("DEPRECATION")
            val bt = am.isBluetoothA2dpOn
            am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).singleOrNull {
                if (bt) it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP else isAnalog(it.type)
            }
        } ?: return null
        val device = route.type
        val wired = isAnalog(device)
        if (!wired && device != AudioDeviceInfo.TYPE_BLUETOOTH_A2DP) return null
        val port = if (wired) null else route.id.takeIf { it > 0 }
        val music = AudioManager.STREAM_MUSIC
        val step = if (am.isStreamMute(music)) 0 else am.getStreamVolume(music)
        val db = if (step == 0) -96.0 else am.getStreamVolumeDb(music, step, device).toDouble()
        level(step, am.getStreamMaxVolume(music), db)?.copy(
            localVolume = wired || (port != null && port == independentPort),
            bluetoothPort = port,
        )
    }.getOrNull()

    fun isAnalog(type: Int) = type == AudioDeviceInfo.TYPE_LINE_ANALOG ||
        type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES || type == AudioDeviceInfo.TYPE_WIRED_HEADSET

    fun currentDb(): Level? = streamDb

    @Synchronized fun sessionState(playerId: String) = Pair(playerId in effects, streamDb)
}
