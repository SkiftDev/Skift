package com.skift.app.xposed

import android.app.Application
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioTrack
import android.media.MediaPlayer
import android.media.PlaybackParams
import android.os.Build
import android.util.Log
import de.robv.android.xposed.IXposedHookLoadPackage
import de.robv.android.xposed.XC_MethodHook
import de.robv.android.xposed.XposedBridge
import de.robv.android.xposed.XposedHelpers
import de.robv.android.xposed.callbacks.XC_LoadPackage
import java.util.Collections
import java.util.WeakHashMap
import java.util.concurrent.Executors
import kotlin.math.abs

/**
 * Vector / LSPosed / Xposed entry point embedded directly inside Skift APK.
 *
 * Hooks [AudioTrack] inside external media apps (YouTube Music, Morphe YT Music,
 * Spotify, SoundCloud, VLC, etc.) to apply true single-pass native tape varispeed
 * (`speed` + `pitch` via [AudioTrack.setPlaybackParams]) synced in real time
 * from Skift Sound Lab — while reporting the active `audioSessionId` back to
 * Skift so `liblarrbi_fx.so` handles Reverb, 8D Orbit, EQ, Limiter, and Precise
 * Volume with zero double pitch-shifting.
 */
class SkiftVarispeedXposedEntry : IXposedHookLoadPackage {

    companion object {
        private const val TAG = "SkiftVarispeed"
        private const val LARRBI_PKG = "com.skift.app"
        private const val ACTION_UPDATE = "com.skift.app.ACTION_VARISPEED_UPDATE"
        private const val ACTION_HEARTBEAT = "com.skift.app.ACTION_VARISPEED_HEARTBEAT"
        private const val EXTRA_PKG = "pkg"
        private const val EXTRA_SESSION_ID = "session_id"

        private const val COL_ENABLED = "enabled"
        private const val COL_BYPASSED = "bypassed"
        private const val COL_SPEED = "speed"
        private const val COL_PITCH = "pitch"
        private const val COL_MODE = "mode"
        private const val COL_DISABLED_CSV = "disabled_csv"

        private val ioExecutor = Executors.newSingleThreadExecutor { r ->
            Thread(r, "skift-varispeed-ipc").apply { isDaemon = true }
        }

        private val trackedTracks: MutableMap<AudioTrack, Boolean> =
            Collections.synchronizedMap(WeakHashMap())
        private val trackedMediaPlayers: MutableMap<MediaPlayer, Boolean> =
            Collections.synchronizedMap(WeakHashMap())

        private val isSelfApplying = object : ThreadLocal<Boolean>() {
            override fun initialValue(): Boolean = false
        }

        @Volatile private var hostPackage: String = ""
        @Volatile private var appContext: Context? = null
        @Volatile private var receiverRegistered: Boolean = false
        @Volatile private var lastQueryMs: Long = 0L
        @Volatile private var lastEchoMs: Long = 0L

        @Volatile private var sysEnabled: Boolean = false
        @Volatile private var sysBypassed: Boolean = false
        @Volatile private var targetSpeed: Float = 1.0f
        @Volatile private var targetPitch: Float = 1.0f
        @Volatile private var engineMode: String = "global_mix"
        @Volatile private var disabledPackages: Set<String> = emptySet()

        private fun isAllowedForHost(): Boolean {
            if (!sysEnabled || sysBypassed) return false
            if (engineMode == "sessions" && disabledPackages.contains(hostPackage)) {
                return false
            }
            return true
        }

        /**
         * Returns effective (speed, pitch) to apply on [AudioTrack].
         * When |speed - pitch| <= 0.015 (e.g. Nightcore 1.20x / 1.19x), snaps
         * pitch = speed so Android's AudioFlinger bypasses Sonic time-stretching
         * and executes pure single-pass polyphase FIR tape varispeed resampling.
         */
        private fun effectiveSpeedPitch(): Pair<Float, Float> {
            if (!isAllowedForHost()) return 1.0f to 1.0f
            val s = targetSpeed.coerceIn(0.5f, 2.0f)
            var p = targetPitch.coerceIn(0.5f, 2.0f)
            if (abs(s - p) <= 0.015f) {
                p = s
            }
            return s to p
        }

        private fun isVarispeedNonUnity(): Boolean {
            val (s, p) = effectiveSpeedPitch()
            return abs(s - 1.0f) > 0.005f || abs(p - 1.0f) > 0.005f
        }

        private fun applyToTrack(track: AudioTrack) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
            try {
                if (track.state != AudioTrack.STATE_INITIALIZED) return
                if (track.sampleRate < 16000) return
                val (s, p) = effectiveSpeedPitch()
                val current = try {
                    track.playbackParams
                } catch (_: Throwable) {
                    PlaybackParams()
                }
                val curS = try { current.speed } catch (_: Throwable) { 1.0f }
                val curP = try { current.pitch } catch (_: Throwable) { 1.0f }
                if (abs(curS - s) < 0.003f && abs(curP - p) < 0.003f) return

                val next = PlaybackParams().apply {
                    speed = s
                    pitch = p
                }
                isSelfApplying.set(true)
                try {
                    track.playbackParams = next
                    Log.i(TAG, "Applied AudioTrack varispeed pkg=$hostPackage speed=$s pitch=$p sid=${track.audioSessionId}")
                } finally {
                    isSelfApplying.set(false)
                }
            } catch (_: Throwable) {
                // Ignore tracks that do not support playbackParams (e.g. offload or notification).
            }
        }

        private fun applyToMediaPlayer(mp: MediaPlayer) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
            try {
                val (s, p) = effectiveSpeedPitch()
                val current = try { mp.playbackParams } catch (_: Throwable) { PlaybackParams() }
                val curS = try { current.speed } catch (_: Throwable) { 1.0f }
                val curP = try { current.pitch } catch (_: Throwable) { 1.0f }
                if (abs(curS - s) < 0.003f && abs(curP - p) < 0.003f) return
                val next = PlaybackParams().apply {
                    speed = s
                    pitch = p
                }
                isSelfApplying.set(true)
                try {
                    mp.playbackParams = next
                    Log.i(TAG, "Applied MediaPlayer varispeed pkg=$hostPackage speed=$s pitch=$p sid=${mp.audioSessionId}")
                } finally {
                    isSelfApplying.set(false)
                }
            } catch (_: Throwable) {
            }
        }

        private fun applyToAllTracked() {
            val snapshot = synchronized(trackedTracks) {
                trackedTracks.keys.toList()
            }
            for (t in snapshot) {
                applyToTrack(t)
            }
            val mpSnapshot = synchronized(trackedMediaPlayers) {
                trackedMediaPlayers.keys.toList()
            }
            for (mp in mpSnapshot) {
                applyToMediaPlayer(mp)
            }
        }

        /**
         * Briefly re-binds active [AudioTrack]s onto AudioFlinger's newly created
         * per-session EffectChain when switching into Known Players mode mid-song
         * (same clean EffectChain re-attach as manual pause/resume, in ~15 ms).
         */
        private fun rebindPlayingTracksForSessionChainAsync() {
            ioExecutor.execute {
                try {
                    Thread.sleep(180L)
                    val snapshot = synchronized(trackedTracks) {
                        trackedTracks.keys.toList()
                    }
                    for (t in snapshot) {
                        try {
                            if (t.state == AudioTrack.STATE_INITIALIZED &&
                                t.playState == AudioTrack.PLAYSTATE_PLAYING &&
                                t.sampleRate >= 16000
                            ) {
                                t.pause()
                                Thread.sleep(18L)
                                t.play()
                                applyToTrack(t)
                                Log.i(TAG, "Re-bound playing AudioTrack to session EffectChain sid=${t.audioSessionId}")
                            }
                        } catch (_: Throwable) {
                        }
                    }
                } catch (_: Throwable) {
                }
            }
        }

        private fun updateStateFromValues(
            enabled: Boolean,
            bypassed: Boolean,
            speed: Float,
            pitch: Float,
            mode: String?,
            disabledCsv: String?,
        ) {
            sysEnabled = enabled
            sysBypassed = bypassed
            targetSpeed = if (speed.isFinite()) speed.coerceIn(0.5f, 2.0f) else 1.0f
            targetPitch = if (pitch.isFinite()) pitch.coerceIn(0.5f, 2.0f) else 1.0f
            engineMode = mode ?: "global_mix"
            disabledPackages = if (disabledCsv.isNullOrBlank()) {
                emptySet()
            } else {
                disabledCsv.split(',').map { it.trim() }.filter { it.isNotEmpty() }.toSet()
            }
            applyToAllTracked()
        }

        private fun queryStateAndPingAsync(sessionId: Int) {
            val ctx = appContext ?: return
            val pkg = hostPackage
            if (pkg.isEmpty()) return
            val now = System.currentTimeMillis()
            if (sessionId <= 0 && now - lastQueryMs < 350L) return
            lastQueryMs = now

            ioExecutor.execute {
                try {
                    // Explicit package-targeted broadcast bypasses Android 11–16 package visibility
                    // completely, registers the active session in Skift, disables double-pitching
                    // in liblarrbi_fx.so, and triggers an immediate ACTION_VARISPEED_UPDATE reply!
                    val hb = Intent(ACTION_HEARTBEAT).apply {
                        setPackage(LARRBI_PKG)
                        putExtra(EXTRA_PKG, pkg)
                        if (sessionId > 0) putExtra(EXTRA_SESSION_ID, sessionId)
                    }
                    ctx.sendBroadcast(hb)
                } catch (_: Throwable) {
                }
            }
        }

        private fun registerReceiverOnce(ctx: Context) {
            if (receiverRegistered) return
            receiverRegistered = true
            appContext = ctx.applicationContext ?: ctx
            val filter = IntentFilter(ACTION_UPDATE)
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (intent?.action != ACTION_UPDATE) return
                    updateStateFromValues(
                        enabled = intent.getBooleanExtra(COL_ENABLED, false),
                        bypassed = intent.getBooleanExtra(COL_BYPASSED, false),
                        speed = intent.getFloatExtra(COL_SPEED, 1.0f),
                        pitch = intent.getFloatExtra(COL_PITCH, 1.0f),
                        mode = intent.getStringExtra(COL_MODE),
                        disabledCsv = intent.getStringExtra(COL_DISABLED_CSV),
                    )
                    // Echo active session heartbeat once (never on reply broadcasts -> zero ping-pong!)
                    val isReply = intent.getBooleanExtra("is_reply", false)
                    val forceHb = intent.getBooleanExtra("force_heartbeat", false)
                    val modeSwitched = intent.getBooleanExtra("mode_switched", false)
                    val now = System.currentTimeMillis()
                    if (!isReply && (forceHb || now - lastEchoMs > 3000L)) {
                        val activeSid = synchronized(trackedTracks) {
                            trackedTracks.keys.firstOrNull {
                                try { it.playState == AudioTrack.PLAYSTATE_PLAYING } catch (_: Throwable) { false }
                            }?.audioSessionId ?: -1
                        }
                        if (activeSid > 0) {
                            lastEchoMs = now
                            queryStateAndPingAsync(activeSid)
                        }
                    }
                    // When switching into Known Players mid-playback, smoothly re-bind the live
                    // AudioTrack onto the newly attached per-session EffectChain automatically.
                    if (!isReply && modeSwitched && engineMode == "sessions" && isAllowedForHost()) {
                        rebindPlayingTracksForSessionChainAsync()
                    }
                }
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    appContext!!.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
                } else {
                    @Suppress("DEPRECATION")
                    appContext!!.registerReceiver(receiver, filter)
                }
            } catch (t: Throwable) {
                XposedBridge.log("$TAG registerReceiver failed in $hostPackage: ${t.message}")
            }
            queryStateAndPingAsync(-1)
        }
    }

    override fun handleLoadPackage(lpparam: XC_LoadPackage.LoadPackageParam) {
        val pkg = lpparam.packageName ?: return
        if (pkg == "android" || pkg == "com.android.systemui") return

        // Self-check inside Skift so the setup checklist detects Vector/LSPosed immediately.
        if (pkg == LARRBI_PKG) {
            try {
                XposedHelpers.findAndHookMethod(
                    "com.skift.app.xposed.SkiftXposedStatus",
                    lpparam.classLoader,
                    "isModuleActiveInFramework",
                    object : XC_MethodHook() {
                        override fun beforeHookedMethod(param: MethodHookParam) {
                            param.result = true
                        }
                    },
                )
                Log.i(TAG, "Self-hook active in $LARRBI_PKG")
            } catch (t: Throwable) {
                XposedBridge.log("$TAG self-hook failed: ${t.message}")
            }
            return
        }

        hostPackage = pkg

        // 1. Capture Application context & register live IPC receiver
        try {
            XposedHelpers.findAndHookMethod(
                Application::class.java,
                "onCreate",
                object : XC_MethodHook() {
                    override fun afterHookedMethod(param: MethodHookParam) {
                        val app = param.thisObject as? Application ?: return
                        registerReceiverOnce(app)
                    }
                },
            )
        } catch (t: Throwable) {
            XposedBridge.log("$TAG Application.onCreate hook failed: ${t.message}")
        }

        // 2. Prevent hardware offload on hooked music apps so AudioTrack.setPlaybackParams
        //    and liblarrbi_fx.so always process the PCM stream cleanly.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                XposedHelpers.findAndHookMethod(
                    AudioTrack.Builder::class.java,
                    "setOffloadedPlayback",
                    Boolean::class.javaPrimitiveType,
                    object : XC_MethodHook() {
                        override fun beforeHookedMethod(param: MethodHookParam) {
                            if (param.args[0] == true) {
                                param.args[0] = false
                            }
                        }
                    },
                )
            } catch (_: Throwable) {
            }
        }

        // 3. Track every AudioTrack instance created by the external player
        try {
            XposedBridge.hookAllConstructors(
                AudioTrack::class.java,
                object : XC_MethodHook() {
                    override fun afterHookedMethod(param: MethodHookParam) {
                        val track = param.thisObject as? AudioTrack ?: return
                        trackedTracks[track] = true
                        if (isVarispeedNonUnity()) {
                            applyToTrack(track)
                        }
                    }
                },
            )
        } catch (t: Throwable) {
            XposedBridge.log("$TAG AudioTrack ctor hook failed: ${t.message}")
        }

        // 4. On AudioTrack.play(), sync latest state, apply varispeed & ping Skift with sessionId
        try {
            XposedHelpers.findAndHookMethod(
                AudioTrack::class.java,
                "play",
                object : XC_MethodHook() {
                    override fun beforeHookedMethod(param: MethodHookParam) {
                        val track = param.thisObject as? AudioTrack ?: return
                        trackedTracks[track] = true
                        applyToTrack(track)
                        val sid = try { track.audioSessionId } catch (_: Throwable) { -1 }
                        queryStateAndPingAsync(sid)
                    }
                },
            )
        } catch (t: Throwable) {
            XposedBridge.log("$TAG AudioTrack.play hook failed: ${t.message}")
        }

        // 5. Intercept AudioTrack.setPlaybackParams so ExoPlayer/YT Music doesn't reset
        //    Skift's active varispeed back to 1.0x on track transitions.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                XposedHelpers.findAndHookMethod(
                    AudioTrack::class.java,
                    "setPlaybackParams",
                    PlaybackParams::class.java,
                    object : XC_MethodHook() {
                        override fun beforeHookedMethod(param: MethodHookParam) {
                            if (isSelfApplying.get() == true) return
                            if (!isVarispeedNonUnity()) return
                            val incoming = param.args[0] as? PlaybackParams ?: return
                            val (s, p) = effectiveSpeedPitch()
                            try {
                                incoming.speed = s
                                incoming.pitch = p
                            } catch (_: Throwable) {
                            }
                        }
                    },
                )
            } catch (t: Throwable) {
                XposedBridge.log("$TAG AudioTrack.setPlaybackParams hook failed: ${t.message}")
            }
        }

        // 6. Clean up released AudioTrack instances
        try {
            XposedHelpers.findAndHookMethod(
                AudioTrack::class.java,
                "release",
                object : XC_MethodHook() {
                    override fun beforeHookedMethod(param: MethodHookParam) {
                        val track = param.thisObject as? AudioTrack ?: return
                        trackedTracks.remove(track)
                    }
                },
            )
        } catch (_: Throwable) {
        }

        // 7. Also hook android.media.MediaPlayer for OEM / legacy music players (Samsung Music, Mi Music, etc.)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                XposedHelpers.findAndHookMethod(
                    MediaPlayer::class.java,
                    "start",
                    object : XC_MethodHook() {
                        override fun beforeHookedMethod(param: MethodHookParam) {
                            val mp = param.thisObject as? MediaPlayer ?: return
                            trackedMediaPlayers[mp] = true
                            applyToMediaPlayer(mp)
                            val sid = try { mp.audioSessionId } catch (_: Throwable) { -1 }
                            queryStateAndPingAsync(sid)
                        }
                    },
                )
                XposedHelpers.findAndHookMethod(
                    MediaPlayer::class.java,
                    "setPlaybackParams",
                    PlaybackParams::class.java,
                    object : XC_MethodHook() {
                        override fun beforeHookedMethod(param: MethodHookParam) {
                            if (isSelfApplying.get() == true) return
                            if (!isVarispeedNonUnity()) return
                            val incoming = param.args[0] as? PlaybackParams ?: return
                            val (s, p) = effectiveSpeedPitch()
                            try {
                                incoming.speed = s
                                incoming.pitch = p
                            } catch (_: Throwable) {
                            }
                        }
                    },
                )
                XposedHelpers.findAndHookMethod(
                    MediaPlayer::class.java,
                    "release",
                    object : XC_MethodHook() {
                        override fun beforeHookedMethod(param: MethodHookParam) {
                            val mp = param.thisObject as? MediaPlayer ?: return
                            trackedMediaPlayers.remove(mp)
                        }
                    },
                )
            } catch (_: Throwable) {
            }
        }

        XposedBridge.log("$TAG Hooked AudioTrack + MediaPlayer varispeed in $pkg")
    }
}
