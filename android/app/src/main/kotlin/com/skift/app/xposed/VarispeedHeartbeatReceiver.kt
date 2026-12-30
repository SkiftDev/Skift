package com.skift.app.xposed

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.skift.app.dsp.SystemEqualizerManager

/**
 * Exported receiver for live heartbeats sent by external media apps hooked
 * through Vector / LSPosed / Xposed (`ACTION_VARISPEED_HEARTBEAT`).
 *
 * Uses explicit package-targeted broadcasts instead of ContentProvider queries
 * so Android 11–16 package visibility never blocks the handshake from
 * YouTube Music, Spotify, or any third-party player.
 */
class VarispeedHeartbeatReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context?, intent: Intent?) {
        val ctx = context ?: return
        if (intent?.action != SkiftVarispeedProvider.ACTION_VARISPEED_HEARTBEAT) return
        val pkg = intent.getStringExtra(SkiftVarispeedProvider.EXTRA_PKG)?.trim().orEmpty()
        if (pkg.isEmpty()) return
        val sessionId = intent.getIntExtra(SkiftVarispeedProvider.EXTRA_SESSION_ID, -1)
        SystemEqualizerManager.onXposedHookHeartbeat(ctx, pkg, sessionId)
    }
}
