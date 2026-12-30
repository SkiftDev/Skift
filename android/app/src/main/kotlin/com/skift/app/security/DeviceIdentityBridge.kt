package com.skift.app.security

import android.annotation.SuppressLint
import android.content.Context
import android.media.MediaDrm
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Hardware-anchored persistent device identity bridge for Android.
 *
 * Combines Widevine MediaDrm `PROPERTY_DEVICE_UNIQUE_ID` (TEE/DRM-backed) and
 * `Settings.Secure.ANDROID_ID` (app-signing-key-scoped SSAID). Both signals
 * survive "Clear Storage / Clear Data", app updates, OS updates, and
 * uninstall/reinstall without requiring any runtime permissions.
 */
object DeviceIdentityBridge {
    private const val CHANNEL_NAME = "com.skift.app/device_identity"
    private val WIDEVINE_UUID = UUID(-0x121074568629b532L, -0x5c37d8232ae2de13L)
    private val BOGUS_ANDROID_IDS = setOf(
        "9774d56d682e549c",
        "0000000000000000",
        "0123456789abcdef",
        "unknown",
        "null",
    )

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var cachedPayload: Map<String, Any?>? = null

    fun attach(context: Context, messenger: BinaryMessenger) {
        val appContext = context.applicationContext
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "getHardwareIdentity" -> {
                    val cached = cachedPayload
                    if (cached != null) {
                        result.success(cached)
                        return@setMethodCallHandler
                    }
                    executor.execute {
                        val payload = computeIdentity(appContext)
                        if (payload["canonicalDeviceUid"] != null) {
                            cachedPayload = payload
                        }
                        mainHandler.post {
                            result.success(payload)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun computeIdentity(context: Context): Map<String, Any?> {
        val widevineHex = readWidevineIdHex()
        val androidId = readSanitizedAndroidId(context)

        val anchors = mutableListOf<String>()
        if (widevineHex != null) {
            anchors.add("wv:${sha256Hex("larrbi:anchor:wv:v1:$widevineHex").take(32)}")
        }
        if (androidId != null) {
            anchors.add("aid:${sha256Hex("larrbi:anchor:aid:v1:$androidId").take(32)}")
        }

        val canonicalDeviceUid: String? = when {
            widevineHex != null && androidId != null ->
                "lrb_hw_${sha256Hex("larrbi:android:v1:wv=$widevineHex|aid=$androidId").take(32)}"
            widevineHex != null ->
                "lrb_wv_${sha256Hex("larrbi:android:v1:wv=$widevineHex").take(32)}"
            androidId != null ->
                "lrb_aid_${sha256Hex("larrbi:android:v1:aid=$androidId").take(32)}"
            else -> null
        }

        return mapOf(
            "platform" to "android",
            "canonicalDeviceUid" to canonicalDeviceUid,
            "anchors" to anchors,
            "hasWidevine" to (widevineHex != null),
            "hasAndroidId" to (androidId != null),
        )
    }

    private fun readWidevineIdHex(): String? {
        var drm: MediaDrm? = null
        return try {
            drm = MediaDrm(WIDEVINE_UUID)
            val raw = drm.getPropertyByteArray(MediaDrm.PROPERTY_DEVICE_UNIQUE_ID)
            if (raw.isEmpty() || raw.all { it == 0.toByte() }) {
                null
            } else {
                sha256Hex(raw)
            }
        } catch (_: Throwable) {
            null
        } finally {
            try {
                if (drm != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        drm.close()
                    } else {
                        @Suppress("DEPRECATION")
                        drm.release()
                    }
                }
            } catch (_: Throwable) {
                // Ignore cleanup failure.
            }
        }
    }

    @SuppressLint("HardwareIds")
    private fun readSanitizedAndroidId(context: Context): String? {
        return try {
            val raw = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ANDROID_ID,
            )?.trim()?.lowercase().orEmpty()
            if (raw.length < 8 || raw in BOGUS_ANDROID_IDS || raw.all { it == '0' }) {
                null
            } else {
                raw
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun sha256Hex(input: String): String =
        sha256Hex(input.toByteArray(Charsets.UTF_8))

    private fun sha256Hex(bytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        val sb = StringBuilder(digest.size * 2)
        for (b in digest) {
            sb.append(String.format("%02x", b))
        }
        return sb.toString()
    }
}
