package com.skift.app.xposed

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import com.skift.app.dsp.SystemEqualizerManager

/**
 * Lightweight exported ContentProvider + broadcast publisher that streams
 * Skift Sound Lab's real-time Varispeed (speed & pitch) state into external
 * media players hooked via Vector / LSPosed / Xposed, and receives live
 * hook heartbeats + audioSessionIds back from those players.
 */
class SkiftVarispeedProvider : ContentProvider() {

    companion object {
        const val AUTHORITY = "com.skift.app.varispeed"
        val STATE_URI: Uri = Uri.parse("content://$AUTHORITY/state")
        const val ACTION_VARISPEED_UPDATE = "com.skift.app.ACTION_VARISPEED_UPDATE"
        const val ACTION_VARISPEED_HEARTBEAT = "com.skift.app.ACTION_VARISPEED_HEARTBEAT"
        const val METHOD_PING = "ping"
        const val EXTRA_PKG = "pkg"

        const val COL_ENABLED = "enabled"
        const val COL_BYPASSED = "bypassed"
        const val COL_SPEED = "speed"
        const val COL_PITCH = "pitch"
        const val COL_MODE = "mode"
        const val COL_DISABLED_CSV = "disabled_csv"

        const val EXTRA_ENABLED = "enabled"
        const val EXTRA_BYPASSED = "bypassed"
        const val EXTRA_SPEED = "speed"
        const val EXTRA_PITCH = "pitch"
        const val EXTRA_MODE = "mode"
        const val EXTRA_DISABLED_CSV = "disabled_csv"
        const val EXTRA_SESSION_ID = "session_id"
        const val EXTRA_IS_REPLY = "is_reply"
        const val EXTRA_FORCE_HEARTBEAT = "force_heartbeat"
        const val EXTRA_MODE_SWITCHED = "mode_switched"

        private const val PREFS_NAME = "skift_varispeed_ipc"

        @Volatile var enabled: Boolean = false
        @Volatile var bypassed: Boolean = false
        @Volatile var speed: Float = 1.0f
        @Volatile var pitch: Float = 1.0f
        @Volatile var mode: String = SystemEqualizerManager.MODE_GLOBAL_MIX
        @Volatile var disabledCsv: String = ""

        fun publishState(
            context: Context,
            enabled: Boolean,
            bypassed: Boolean,
            speed: Float,
            pitch: Float,
            mode: String,
            disabledPackages: Set<String>,
            targetPackage: String? = null,
            isReply: Boolean = false,
            forceHeartbeat: Boolean = false,
            modeSwitched: Boolean = false,
        ) {
            val safeSpeed = if (speed.isFinite()) speed.coerceIn(0.5f, 2.0f) else 1.0f
            val safePitch = if (pitch.isFinite()) pitch.coerceIn(0.5f, 2.0f) else 1.0f
            val csv = disabledPackages.joinToString(",")

            this.enabled = enabled
            this.bypassed = bypassed
            this.speed = safeSpeed
            this.pitch = safePitch
            this.mode = mode
            this.disabledCsv = csv

            try {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .edit()
                    .putBoolean(COL_ENABLED, enabled)
                    .putBoolean(COL_BYPASSED, bypassed)
                    .putFloat(COL_SPEED, safeSpeed)
                    .putFloat(COL_PITCH, safePitch)
                    .putString(COL_MODE, mode)
                    .putString(COL_DISABLED_CSV, csv)
                    .apply()
            } catch (_: Throwable) {
            }

            try {
                val intent = Intent(ACTION_VARISPEED_UPDATE).apply {
                    if (!targetPackage.isNullOrBlank()) {
                        setPackage(targetPackage)
                    }
                    putExtra(EXTRA_ENABLED, enabled)
                    putExtra(EXTRA_BYPASSED, bypassed)
                    putExtra(EXTRA_SPEED, safeSpeed)
                    putExtra(EXTRA_PITCH, safePitch)
                    putExtra(EXTRA_MODE, mode)
                    putExtra(EXTRA_DISABLED_CSV, csv)
                    putExtra(EXTRA_IS_REPLY, isReply)
                    putExtra(EXTRA_FORCE_HEARTBEAT, forceHeartbeat)
                    putExtra(EXTRA_MODE_SWITCHED, modeSwitched)
                }
                context.sendBroadcast(intent)
            } catch (_: Throwable) {
            }
        }

        private fun hydrateIfNeeded(context: Context) {
            if (enabled || speed != 1.0f || pitch != 1.0f) return
            try {
                val sp = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                enabled = sp.getBoolean(COL_ENABLED, false)
                bypassed = sp.getBoolean(COL_BYPASSED, false)
                speed = sp.getFloat(COL_SPEED, 1.0f).coerceIn(0.5f, 2.0f)
                pitch = sp.getFloat(COL_PITCH, 1.0f).coerceIn(0.5f, 2.0f)
                mode = sp.getString(COL_MODE, SystemEqualizerManager.MODE_GLOBAL_MIX)
                    ?: SystemEqualizerManager.MODE_GLOBAL_MIX
                disabledCsv = sp.getString(COL_DISABLED_CSV, "") ?: ""
            } catch (_: Throwable) {
            }
        }
    }

    override fun onCreate(): Boolean {
        context?.let { hydrateIfNeeded(it.applicationContext) }
        return true
    }

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        context?.let { hydrateIfNeeded(it.applicationContext) }
        val cursor = MatrixCursor(
            arrayOf(COL_ENABLED, COL_BYPASSED, COL_SPEED, COL_PITCH, COL_MODE, COL_DISABLED_CSV),
            1,
        )
        cursor.addRow(
            arrayOf<Any>(
                if (enabled) 1 else 0,
                if (bypassed) 1 else 0,
                speed,
                pitch,
                mode,
                disabledCsv,
            ),
        )
        return cursor
    }

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle? {
        if (method == METHOD_PING && !arg.isNullOrBlank()) {
            val ctx = context?.applicationContext
            val sessionId = extras?.getInt(EXTRA_SESSION_ID, -1) ?: -1
            if (ctx != null) {
                SystemEqualizerManager.onXposedHookHeartbeat(ctx, arg, sessionId)
            }
            return Bundle().apply {
                putBoolean(COL_ENABLED, enabled)
                putBoolean(COL_BYPASSED, bypassed)
                putFloat(COL_SPEED, speed)
                putFloat(COL_PITCH, pitch)
                putString(COL_MODE, mode)
                putString(COL_DISABLED_CSV, disabledCsv)
            }
        }
        return null
    }

    override fun getType(uri: Uri): String = "vnd.android.cursor.item/vnd.$AUTHORITY.state"
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = 0
}
