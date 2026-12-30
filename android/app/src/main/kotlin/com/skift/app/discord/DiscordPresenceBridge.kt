package com.skift.app.discord

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.skift.app.BuildConfig
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** All native calls, including SDK callbacks, run on the main thread. */
object DiscordPresenceBridge {
    private val handler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var pending: MethodChannel.Result? = null
    private var deadline = 0L
    private var initialized = false

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        detach()
        channel = MethodChannel(messenger, "com.skift.app/discord_presence").apply {
            setMethodCallHandler { call, result ->
                val intent = activity.packageManager.getLaunchIntentForPackage("com.discord")
                when (call.method) {
                    "isConfigured" -> result.success(discordSdkIncluded)
                    "openDiscord" -> {
                        if (intent == null || runCatching { activity.startActivity(intent) }.isFailure) {
                            result.error("missing", "Install Discord on this phone first.", null)
                        } else {
                            result.success(null)
                        }
                    }
                    "prepare" -> {
                        when {
                            !discordSdkIncluded -> result.error(
                                "unconfigured", "This build of Skift lacks Discord app support. " +
                                    "The developer needs to include the Discord Social SDK and Application ID.", null,
                            )
                            intent == null -> result.error(
                                "missing", "Install Discord and sign in there first.", null,
                            )
                            else -> {
                                if (!initialized) {
                                    initialized = runCatching {
                                        initializeDiscordSdk(activity)
                                        nativeStart(BuildConfig.DISCORD_APPLICATION_ID)
                                    }.isSuccess
                                }
                                if (initialized) result.success(null)
                                else result.error("sdk", "Unable to start the Discord Social SDK.", null)
                            }
                        }
                    }
                    "update" -> {
                        if (!initialized) {
                            result.error("inactive", "Reconnect Discord in Settings.", null)
                            return@setMethodCallHandler
                        }
                        cancelPending()
                        nativeUpdate(
                            call.argument<String>("details").orEmpty().toByteArray(),
                            call.argument<String>("state").orEmpty().toByteArray(),
                            call.argument<Number>("start")?.toLong() ?: 0L,
                            call.argument<Number>("end")?.toLong() ?: 0L,
                        )
                        pending = result
                        deadline = SystemClock.elapsedRealtime() + 15000L
                        handler.post(poll)
                    }
                    "clear", "disconnect" -> {
                        clear(call.method == "disconnect")
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private val poll = object : Runnable {
        override fun run() {
            val result = pending ?: return
            val status = nativePoll()
            if (status == 0 && SystemClock.elapsedRealtime() < deadline) {
                handler.postDelayed(this, 50L)
                return
            }
            pending = null
            if (status == 1) result.success(null)
            else result.error("rejected", "Open Discord, sign in, then retry sharing.", null)
        }
    }

    private fun cancelPending() {
        handler.removeCallbacks(poll)
        pending?.error("cancelled", "Playback changed.", null)
        pending = null
    }

    private fun clear(close: Boolean) {
        cancelPending()
        if (initialized) nativeClear(close)
        if (close) initialized = false
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
        clear(true)
    }

    private external fun nativeStart(id: Long)
    private external fun nativeUpdate(details: ByteArray, state: ByteArray, start: Long, end: Long)
    private external fun nativePoll(): Int
    private external fun nativeClear(close: Boolean)
}
