package com.skift.app

import android.app.Application
import com.skift.app.audio.bitperfect.BitPerfectBridge
import com.skift.app.dsp.SkiftDspEngine
import com.ryanheise.audioservice.AudioService
import com.ryanheise.just_audio.PlaybackStore

class SkiftApplication : Application(), AudioService.HostFactory {
    override fun onCreate() {
        super.onCreate()
        SkiftDspEngine.install(this)
        BitPerfectBridge.install(this)
    }

    override fun createPlaybackHost(): AudioService.PlaybackHost = PlaybackHost()
}

internal class PlaybackHost : AudioService.PlaybackHost {
    private val store = PlaybackStore()
    override fun transport(command: String, positionMs: Long) = store.transport(command, positionMs)
    override fun close() = store.close()
}
