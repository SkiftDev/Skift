/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from BitChord.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect

import java.nio.ByteBuffer

/** Active raw DSD transport encoding over Direct USB. */
enum class DsdTransportMode {
    NONE,
    NATIVE_DSD,
    DOP,
}

/**
 * One exclusive, mixer-free output opened at a track's own rate and channel
 * count, or at the closest the DAC offers when it cannot take the track's own;
 * [sampleRate] and [validBits] say which. [BitPerfectAudioSink] owns exactly
 * one at a time and drives it from the playback thread; nothing here
 * resamples, mixes or applies gain.
 */
internal interface BitPerfectTransport {
    val driver: BitPerfectDriver
    val deviceName: String
    val sampleRate: Int
    val channelCount: Int

    /** Integer precision on the wire: 16, 24 or 32 (or 8 for raw DSD byte-frames). */
    val outputBits: Int

    /** How many of [outputBits] the DAC actually resolves: 24 of a 32-bit USB slot, say. */
    val validBits: Int get() = outputBits

    /** True when the wire format is IEEE 754 32-bit float (e.g. Android 10–11 Direct PCM 24-bit container). */
    val wireIsFloat: Boolean get() = false

    /** Active raw DSD mode (`NONE` for PCM). */
    val dsdMode: DsdTransportMode get() = DsdTransportMode.NONE

    /** Raw DSD bit rate in Hz (e.g. `2_822_400` for DSD64), or `null` for PCM. */
    val dsdBitRate: Int? get() = null

    /**
     * Whether Android has confirmed the active hardware output route (and mixer
     * attributes, if applicable). Transports without a separate route handshake
     * default to `true`.
     */
    val routeVerified: Boolean get() = true

    /** How much audio the transport itself buffers, in frames. */
    val bufferSizeFrames: Long

    /** Copies as much of [buffer] as fits without blocking; returns the byte count taken. */
    fun write(buffer: ByteBuffer): Int

    fun play()

    fun pause()

    /** Drops buffered audio and resets [playedFrames] to zero. */
    fun flush()

    /** No more audio follows: play out what is buffered. */
    fun stop()

    /** Frames the device has actually played since the last [flush], excluding inserted silence. */
    fun playedFrames(): Long

    fun release()
}

/**
 * [releasesWhenIdle]: whether a long pause should hand the device back.
 * Direct USB, AAudio Exclusive, and Android 14+ Bit-Perfect Mixer all release
 * on idle pause ( 60 s idle policy so Android's bit-perfect
 * mixer never keeps other apps muted indefinitely).
 */
internal enum class BitPerfectDriver(val label: String, val releasesWhenIdle: Boolean) {
    ANDROID_MIXER("Android bit-perfect mixer", releasesWhenIdle = true),
    USB_DIRECT("Direct USB", releasesWhenIdle = true),
    AAUDIO_EXCLUSIVE("AAudio exclusive", releasesWhenIdle = true),
    DIRECT_PCM("Direct Hi-Res PCM", releasesWhenIdle = false),
}

/**
 * Skift-aligned verification tiers for exclusive / direct transports:
 * - [VERIFIED]: Direct USB passing all 8 runtime hardware bus checks.
 * - [DIRECT_UNVERIFIED]: Direct USB active, awaiting clock/feedback/payload proof or blocked.
 * - [PLATFORM_REQUESTED]: Android 14+ AudioMixerAttributes bit-perfect request (unverifiable via public SDK).
 * - [EXCLUSIVE_REQUESTED]: AAudio exclusive mixer-free request (downstream HAL/OEM DSP unverifiable).
 * - [DIRECT_REQUESTED]: Direct AudioTrack PCM request (downstream HAL unverifiable).
 */
internal enum class VerificationTier {
    VERIFIED,
    DIRECT_UNVERIFIED,
    PLATFORM_REQUESTED,
    EXCLUSIVE_REQUESTED,
    DIRECT_REQUESTED,
}

/**
 * Only Direct USB with runtime hardware bus proof is independently verified.
 * AAudio Exclusive, Direct PCM, and Android 14+ USB Mixer are platform-requested
 * paths whose downstream HAL/DSP cannot be bus-verified through the public Android SDK.
 */
internal fun driverIsIndependentlyVerified(driver: BitPerfectDriver): Boolean =
    driver == BitPerfectDriver.USB_DIRECT

internal class BitPerfectTransportException(message: String, cause: Throwable? = null) : Exception(message, cause)
