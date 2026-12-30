package com.skift.app.dsp

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.audiofx.AudioEffect

/**
 * Manifest-registered receiver for standard Android audio session open/close
 * broadcasts emitted by Spotify, YouTube Music, Tidal, SoundCloud, VLC, etc.
 */
class AudioSessionReceiver : BroadcastReceiver() {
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
