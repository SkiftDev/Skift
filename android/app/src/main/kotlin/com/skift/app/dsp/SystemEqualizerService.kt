package com.skift.app.dsp

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import android.media.audiofx.AudioEffect
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import com.skift.app.MainActivity
import com.skift.app.R

/**
 * Lightweight persistent Foreground Service keeping Skift's System-Wide
 * Multi-App Equalizer alive when the user switches to Spotify, YouTube Music,
 * SoundCloud, TikTok, or any other Android media app.
 */
class SystemEqualizerService : Service() {

    companion object {
        const val ACTION_START = "com.skift.app.system_eq.ACTION_START"
        const val ACTION_STOP_FROM_NOTIFICATION =
            "com.skift.app.system_eq.ACTION_STOP_FROM_NOTIFICATION"
        const val ACTION_REFRESH_NOTIFICATION =
            "com.skift.app.system_eq.ACTION_REFRESH_NOTIFICATION"
        const val ACTION_VOL_DOWN_1 = "com.skift.app.system_eq.ACTION_VOL_DOWN_1"
        const val ACTION_VOL_UP_1 = "com.skift.app.system_eq.ACTION_VOL_UP_1"
        private const val CHANNEL_ID = "skift_system_eq_channel"
        private const val NOTIFICATION_ID = 49120
    }

    private var sessionReceiverRegistered = false
    private var playbackCallback: AudioManager.AudioPlaybackCallback? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private val dynamicSessionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val ctx = context ?: return
            val action = intent?.action ?: return
            val sessionId = intent.getIntExtra(
                AudioEffect.EXTRA_AUDIO_SESSION,
                AudioEffect.ERROR_BAD_VALUE,
            )
            val pkg = intent.getStringExtra(AudioEffect.EXTRA_PACKAGE_NAME)
            when (action) {
                AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION ->
                    SystemEqualizerManager.onExternalSessionOpened(ctx, sessionId, pkg)
                AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION ->
                    SystemEqualizerManager.onExternalSessionClosed(ctx, sessionId, pkg)
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        SystemEqualizerManager.initContext(applicationContext)
        registerDynamicReceiver()
        registerPlaybackCallback()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP_FROM_NOTIFICATION -> {
                SystemEqualizerManager.stopFromNotification(applicationContext)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_VOL_DOWN_1 -> {
                SystemEqualizerManager.stepPreciseVolumeFromNotification(applicationContext, -1)
            }
            ACTION_VOL_UP_1 -> {
                SystemEqualizerManager.stepPreciseVolumeFromNotification(applicationContext, +1)
            }
        }
        // If user already disabled before this start command was dispatched, exit quietly.
        if (!SystemEqualizerManager.isEnabled()) {
            stopSelf()
            return START_NOT_STICKY
        }
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        unregisterPlaybackCallback()
        unregisterDynamicReceiver()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun registerDynamicReceiver() {
        if (sessionReceiverRegistered) return
        val filter = IntentFilter().apply {
            addAction(AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION)
            addAction(AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION)
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(dynamicSessionReceiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                @Suppress("DEPRECATION")
                registerReceiver(dynamicSessionReceiver, filter)
            }
            sessionReceiverRegistered = true
        } catch (_: Throwable) {
        }
    }

    private fun unregisterDynamicReceiver() {
        if (!sessionReceiverRegistered) return
        try {
            unregisterReceiver(dynamicSessionReceiver)
        } catch (_: Throwable) {
        }
        sessionReceiverRegistered = false
    }

    private fun registerPlaybackCallback() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || playbackCallback != null) return
        val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        val cb = object : AudioManager.AudioPlaybackCallback() {
            override fun onPlaybackConfigChanged(configs: MutableList<AudioPlaybackConfiguration>?) {
                SystemEqualizerManager.requestActiveSessionScan(applicationContext, debounceMs = 220L)
            }
        }
        try {
            am.registerAudioPlaybackCallback(cb, mainHandler)
            playbackCallback = cb
        } catch (_: Throwable) {
        }
    }

    private fun unregisterPlaybackCallback() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val cb = playbackCallback ?: return
        playbackCallback = null
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            am?.unregisterAudioPlaybackCallback(cb)
        } catch (_: Throwable) {
        }
    }

    private fun buildNotification(): Notification {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val ch = NotificationChannel(
                CHANNEL_ID,
                "System-Wide Equalizer",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Keeps Skift Equalizer active for external media apps"
                setShowBadge(false)
            }
            nm.createNotificationChannel(ch)
        }

        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(
            this,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stopIntent = Intent(this, SystemEqualizerService::class.java).apply {
            action = ACTION_STOP_FROM_NOTIFICATION
        }
        val stopPending = PendingIntent.getService(
            this,
            1,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val preciseOn = SystemEqualizerManager.isPreciseVolumeEnabled()
        val precisePct = SystemEqualizerManager.getPreciseVolumePercent()
        val contentText = if (preciseOn) {
            "Precise Volume $precisePct% · Shaping external apps"
        } else {
            "Shaping audio for external apps"
        }

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_skift)
            .setContentTitle("Skift System EQ Active")
            .setContentText(contentText)
            .setOngoing(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(openPending)

        if (preciseOn) {
            val volDownPending = PendingIntent.getService(
                this,
                2,
                Intent(this, SystemEqualizerService::class.java).apply {
                    action = ACTION_VOL_DOWN_1
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val volUpPending = PendingIntent.getService(
                this,
                3,
                Intent(this, SystemEqualizerService::class.java).apply {
                    action = ACTION_VOL_UP_1
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            builder.addAction(0, "-1%", volDownPending)
            builder.addAction(0, "+1%", volUpPending)
        }

        return builder
            .addAction(0, "Turn Off", stopPending)
            .build()
    }
}
