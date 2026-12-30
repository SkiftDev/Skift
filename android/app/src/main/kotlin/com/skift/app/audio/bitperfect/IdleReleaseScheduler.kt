/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from BitChord.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect

import android.os.Handler
import android.os.Looper

/**
 * Runs the idle-release check even when Media3 stops offering buffers while
 * paused. The sink calls this on its playback thread, so the continuation
 * stays on the thread that owns the transport.
 */
internal fun interface IdleReleaseScheduler {
    fun schedule(delayMs: Long, task: () -> Unit): () -> Unit

    companion object {
        /** Used by plain-JVM tests and callers that do not own a looper. */
        val NONE = IdleReleaseScheduler { _, _ -> {} }
    }
}

internal class AndroidIdleReleaseScheduler : IdleReleaseScheduler {
    override fun schedule(delayMs: Long, task: () -> Unit): () -> Unit {
        val looper = Looper.myLooper() ?: return {}
        val handler = Handler(looper)
        val runnable = Runnable { task() }
        handler.postDelayed(runnable, delayMs)
        return { handler.removeCallbacks(runnable) }
    }
}
