/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from BitChord.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect

import android.os.SystemClock

/**
 * Remembers streams the exclusive output refused, but only for a retry
 * window. A DAC held by another app, a transient permission failure or a
 * just-replugged endpoint should not disable bit-perfect output for the rest
 * of the process.
 */
internal class FailedOpenCache(
    private val ttlMs: Long = 30_000L,
    private val clock: () -> Long = { SystemClock.elapsedRealtime() },
) {
    private var scope: String? = null
    private val failedAt = HashMap<String, Long>()

    @Synchronized
    fun contains(scope: String, key: String): Boolean {
        switch(scope)
        val at = failedAt[key] ?: return false
        if (clock() - at < ttlMs) return true
        failedAt.remove(key)
        return false
    }

    @Synchronized
    fun mark(scope: String, key: String) {
        switch(scope)
        failedAt[key] = clock()
    }

    private fun switch(scope: String) {
        if (this.scope != scope) {
            failedAt.clear()
            this.scope = scope
        }
    }
}
