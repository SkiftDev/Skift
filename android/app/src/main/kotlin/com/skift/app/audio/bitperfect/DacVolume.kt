/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from BitChord.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect

import com.skift.app.audio.bitperfect.usb.UsbVolume
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlin.math.pow

/**
 * Direct USB output volume as one 0..1 level for the player's volume fader,
 * Audio Output modal slider, Signal Path volume control, and physical volume keys.
 *
 * Supports two modes transparently:
 * 1. **Hardware Feature Unit volume** (`snapshot?.available == true`) — adjusts
 *    the DAC's own attenuator via UAC control transfers (0 sample scaling).
 * 2. **Safe In-App Software Direct USB volume** (`softwareLevel != null`) —
 *    used automatically for USB DACs without writable hardware volume (unless
 *    Fixed 100% is explicitly enabled), protecting ears from 0 dBFS blasts while
 *    keeping native sample-rate Direct USB transport active. At 100% (`1.0f`),
 *    gain is exact `1.0` (zero sample alteration).
 */
object DacVolume {

    /** Key presses from silent to full (5% per step). */
    const val STEPS = 20

    private const val FLOOR_DB = -80.0
    // -50 dB perceptual taper gives fine low-volume control on sensitive headphones/IEMs
    // (50% = -25 dB safe medium, 100% = exact 0 dB bit-untouched unity).
    private const val SOFTWARE_FLOOR_DB = -50.0

    private val _level = MutableStateFlow<Float?>(null)
    val level: StateFlow<Float?> = _level.asStateFlow()

    private val _softwareLevel = MutableStateFlow<Float?>(null)
    val softwareLevel: StateFlow<Float?> = _softwareLevel.asStateFlow()

    private var snapshot: UsbVolume.Snapshot? = null

    @Volatile
    internal var onLevelChanged: (() -> Unit)? = null

    val isSoftwareMode: Boolean
        get() = _softwareLevel.value != null

    val isHardwareMode: Boolean
        get() = _softwareLevel.value == null && snapshot?.available == true

    /** Linear PCM gain for software Direct USB volume (`1.0` at 100% or in hardware/fixed mode). */
    fun softwareGain(): Double {
        val level = _softwareLevel.value ?: return 1.0
        return linearGainForFraction(level)
    }

    /** Perceptual dB attenuation for software Direct USB volume (`-Infinity` muted, `0.0` unity, `-50..0 dB` in between). */
    internal fun softwareDbForFraction(fraction: Float): Double {
        val clamped = fraction.coerceIn(0f, 1f)
        if (clamped <= 0.001f) return Double.NEGATIVE_INFINITY
        if (clamped >= 0.999f) return 0.0
        return SOFTWARE_FLOOR_DB * (1.0 - clamped.toDouble())
    }

    /** Inverse of [softwareDbForFraction]: maps a relative dB attenuation (`<= 0 dB`) to Direct USB software fraction. */
    internal fun softwareFractionForDb(db: Double): Float {
        if (db == Double.NEGATIVE_INFINITY || db.isNaN()) return 0f
        if (db >= 0.0) return 1.0f
        if (db <= SOFTWARE_FLOOR_DB) return 0.05f
        return (1.0 + db / (-SOFTWARE_FLOOR_DB)).toFloat().coerceIn(0.05f, 1.0f)
    }

    /** Active Direct USB attenuation relative to full scale (`<= 0 dB`), or `null` when Direct USB volume is inactive/fixed. */
    fun currentDb(): Double? = synchronized(this) {
        val sw = _softwareLevel.value
        if (sw != null) {
            softwareDbForFraction(sw)
        } else {
            val v = snapshot?.takeIf { it.available } ?: return null
            val floor = maxOf(v.minDb, FLOOR_DB)
            if (v.currentDb <= floor) Double.NEGATIVE_INFINITY
            else (v.currentDb - v.maxDb).coerceAtMost(0.0)
        }
    }

    /** Perceptual logarithmic gain curve (`0.0` muted, `1.0` exact unity, `-50 dB..0 dB` in between). */
    internal fun linearGainForFraction(fraction: Float): Double {
        val db = softwareDbForFraction(fraction)
        if (db == Double.NEGATIVE_INFINITY) return 0.0
        if (db >= 0.0) return 1.0
        return 10.0.pow(db / 20.0).coerceIn(0.0, 1.0)
    }

    /** Called by [BitPerfectOutput] whenever the DAC reports its hardware volume, or stops having one. */
    internal fun onSnapshot(value: UsbVolume.Snapshot?) {
        synchronized(this) {
            snapshot = value
            if (value != null && value.available) {
                _softwareLevel.value = null
                _level.value = fractionOf(value)
            } else if (_softwareLevel.value == null) {
                _level.value = null
            }
        }
        // Invoke outside the lock to prevent AB-BA deadlock with BitPerfectOutput.
        onLevelChanged?.invoke()
    }

    /** Called by [BitPerfectOutput] when a Direct USB DAC uses safe in-app software volume. */
    internal fun onSoftwareLevel(value: Float?) {
        synchronized(this) {
            val clamped = value?.coerceIn(0f, 1f)
            _softwareLevel.value = clamped
            if (clamped != null) {
                _level.value = clamped
            } else if (snapshot?.available != true) {
                _level.value = null
            }
        }
        onLevelChanged?.invoke()
    }

    /** Sets Direct USB volume (hardware or software) to [fraction] of its travel. */
    fun set(fraction: Float) {
        val target = fraction.coerceIn(0f, 1f)
        val hardwareTarget: UsbVolume.Snapshot? = synchronized(this) {
            if (_softwareLevel.value != null) {
                _softwareLevel.value = target
                _level.value = target
                null
            } else {
                val v = snapshot?.takeIf { it.available } ?: return
                _level.value = target
                v
            }
        }
        if (hardwareTarget != null) {
            BitPerfectOutput.setHardwareVolume(dbOf(hardwareTarget, target))
        } else {
            BitPerfectOutput.rememberSoftwareVolume(target)
        }
        onLevelChanged?.invoke()
    }

    /**
     * One key press up (+1) or down (-1). Returns false when the level was
     * already at that end.
     */
    fun step(direction: Int): Boolean {
        val next = synchronized(this) {
            val current = _level.value ?: return false
            val computed = ((Math.round(current * STEPS) + direction).coerceIn(0, STEPS)).toFloat() / STEPS
            if (computed == current) return false
            computed
        }
        set(next)
        return true
    }

    internal fun fractionOf(volume: UsbVolume.Snapshot): Float {
        val floor = maxOf(volume.minDb, FLOOR_DB)
        if (volume.maxDb <= floor || volume.currentDb <= floor) return 0f
        return ((volume.currentDb - floor) / (volume.maxDb - floor)).toFloat().coerceIn(0f, 1f)
    }

    internal fun dbOf(volume: UsbVolume.Snapshot, fraction: Float): Double {
        if (fraction <= 0f) return volume.minDb
        val floor = maxOf(volume.minDb, FLOOR_DB)
        return floor + fraction * (volume.maxDb - floor)
    }
}
