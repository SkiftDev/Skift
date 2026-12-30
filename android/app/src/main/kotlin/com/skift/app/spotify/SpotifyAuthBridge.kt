package com.skift.app.spotify

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.lang.ref.WeakReference

/**
 * Flutter MethodChannel bridge for Skift-style Spotify account sign-in
 * (`sp_dc` cookie capture + offscreen WebView `/api/token` harvest).
 */
object SpotifyAuthBridge {
    private const val CHANNEL_NAME = "com.skift.app/spotify_web_auth"
    const val REQ_SPOTIFY_LOGIN = 49103

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var activityRef: WeakReference<Activity>? = null
    private var pendingLoginResult: MethodChannel.Result? = null
    private var channel: MethodChannel? = null

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        activityRef = WeakReference(activity)
        channel = MethodChannel(messenger, CHANNEL_NAME).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "login" -> startLogin(result)
                    "harvestToken" -> {
                        val spDc = call.argument<String>("spDc").orEmpty()
                        val act = activityRef?.get()
                        if (act == null || spDc.isBlank()) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            val token = SpotifyTokenHarvester.harvest(act, spDc)
                            if (token == null) {
                                result.success(null)
                            } else {
                                result.success(
                                    mapOf(
                                        "accessToken" to token.accessToken,
                                        "expiresAtMs" to token.expiresAtMs,
                                        "clientId" to token.clientId,
                                    ),
                                )
                            }
                        }
                    }
                    "clearSession" -> {
                        val act = activityRef?.get()
                        if (act != null) {
                            act.runOnUiThread {
                                SpotifyTokenHarvester.clearSpotifyWebSession()
                                result.success(true)
                            }
                        } else {
                            SpotifyTokenHarvester.invalidate()
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
        pendingLoginResult = null
        activityRef = null
    }

    private fun startLogin(result: MethodChannel.Result) {
        val activity = activityRef?.get()
        if (activity == null) {
            result.error("NO_ACTIVITY", "Activity is not attached", null)
            return
        }
        if (pendingLoginResult != null) {
            result.error("ALREADY_ACTIVE", "Spotify login already open", null)
            return
        }
        pendingLoginResult = result
        try {
            val intent = Intent(activity, SpotifyLoginActivity::class.java)
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_SPOTIFY_LOGIN)
        } catch (e: Exception) {
            pendingLoginResult = null
            result.error("LOGIN_ERROR", e.message, null)
        }
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_SPOTIFY_LOGIN) return false
        val callback = pendingLoginResult
        pendingLoginResult = null
        if (callback == null) return true

        if (resultCode != Activity.RESULT_OK) {
            callback.success(null)
            return true
        }
        val spDc = data?.getStringExtra(SpotifyLoginActivity.EXTRA_SP_DC)?.trim()
        callback.success(if (spDc.isNullOrEmpty()) null else spDc)
        return true
    }
}
