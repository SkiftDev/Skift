/*
 * Copyright (C) 2026 ReChord Project
 * Adapted from ReChord v1.32.0 under GNU GPL version 3.
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect.usb

import com.skift.app.audio.bitperfect.DsdTransportMode
import dev.usbdac.BitPerfectBlocker
import dev.usbdac.BitPerfectState
import dev.usbdac.ClockChoice
import dev.usbdac.DacStreamStats
import dev.usbdac.Pacing
import dev.usbdac.StreamFormat
import dev.usbdac.UacVersion
import kotlin.math.sqrt

/**
 * Pure, JVM-testable bounded ring tracking async USB feedback clock drift in
 * parts-per-million (`ppm = (feedbackHz - nominalHz) / nominalHz * 1e6`).
 *
 * Only records real feedback measurements when `feedbackHz > 0` and
 * `nominalRateHz > 0` (Adaptive/Synchronous DACs stay empty with zero fake data).
 */
internal class FeedbackClockDriftTracker(private val capacity: Int = 30) {
    private val ring = DoubleArray(capacity.coerceAtLeast(2))
    private var head = 0
    private var count = 0

    data class Snapshot(
        val currentPpm: Double,
        val jitterPpm: Double,
        val history: List<Double>,
    )

    @Synchronized
    fun record(nominalRateHz: Int, feedbackHz: Double?): Snapshot {
        if (nominalRateHz > 0 && feedbackHz != null && feedbackHz.isFinite() && feedbackHz > 0.0) {
            val ppm = ((feedbackHz - nominalRateHz.toDouble()) / nominalRateHz.toDouble()) * 1_000_000.0
            if (ppm.isFinite() && ppm in -5000.0..5000.0) {
                ring[head] = ppm
                head = (head + 1) % ring.size
                if (count < ring.size) count++
            }
        }
        return snapshot()
    }

    @Synchronized
    fun snapshot(): Snapshot {
        if (count == 0) return Snapshot(0.0, 0.0, emptyList())
        val out = ArrayList<Double>(count)
        val start = if (count < ring.size) 0 else head
        var sum = 0.0
        for (i in 0 until count) {
            val v = ring[(start + i) % ring.size]
            out.add(v)
            sum += v
        }
        val mean = sum / count
        var varSum = 0.0
        for (v in out) {
            val d = v - mean
            varSum += d * d
        }
        val rmsJitter = sqrt(varSum / count)
        return Snapshot(
            currentPpm = out.last(),
            jitterPpm = rmsJitter,
            history = out,
        )
    }

    @Synchronized
    fun reset() {
        head = 0
        count = 0
        ring.fill(0.0)
    }
}

/**
 * Pure, JVM-testable mapper from `dev.usbdac` live runtime telemetry into
 * Skift's [UsbDirectTransport.LiveTelemetry].
 */
internal object UsbdacTelemetry {

    const val BLOCKER_NO_STREAM = "NO_STREAM"
    const val BLOCKER_LOST_FRAMES = "LOST_FRAMES"
    const val BLOCKER_FORMAT_CHANGED = "FORMAT_CHANGED"
    const val BLOCKER_CLOCK_UNVERIFIED = "CLOCK_UNVERIFIED"
    const val BLOCKER_SOFTWARE_GAIN = "SOFTWARE_GAIN"
    const val BLOCKER_UNSYNCHRONIZED_ASYNC = "UNSYNCHRONIZED_ASYNC"
    const val BLOCKER_FEEDBACK_UNLOCKED = "FEEDBACK_UNLOCKED"
    const val BLOCKER_PAYLOAD_UNVERIFIED = "PAYLOAD_UNVERIFIED"
    const val BLOCKER_UNKNOWN = "UNKNOWN"

    fun blockerCode(blocker: BitPerfectBlocker): String = when (blocker) {
        BitPerfectBlocker.NO_STREAM -> BLOCKER_NO_STREAM
        BitPerfectBlocker.LOST_FRAMES -> BLOCKER_LOST_FRAMES
        BitPerfectBlocker.FORMAT_CHANGED -> BLOCKER_FORMAT_CHANGED
        BitPerfectBlocker.CLOCK_UNVERIFIED -> BLOCKER_CLOCK_UNVERIFIED
        BitPerfectBlocker.SOFTWARE_GAIN -> BLOCKER_SOFTWARE_GAIN
        BitPerfectBlocker.UNSYNCHRONIZED_ASYNC -> BLOCKER_UNSYNCHRONIZED_ASYNC
        BitPerfectBlocker.FEEDBACK_UNLOCKED -> BLOCKER_FEEDBACK_UNLOCKED
        BitPerfectBlocker.PAYLOAD_UNVERIFIED -> BLOCKER_PAYLOAD_UNVERIFIED
        BitPerfectBlocker.UNKNOWN -> BLOCKER_UNKNOWN
    }

    fun uacVersionInt(version: UacVersion): Int = when (version) {
        UacVersion.V1 -> 1
        UacVersion.V2 -> 2
        UacVersion.V3 -> 3
        UacVersion.UNKNOWN -> 0
    }

    fun pacingLabel(pacing: Pacing, feedbackLocked: Boolean?): String = when (pacing) {
        is Pacing.ExplicitFeedback -> if (feedbackLocked == true) "Explicit (locked)" else "Explicit (syncing)"
        is Pacing.ImplicitFeedback -> if (feedbackLocked == true) "Implicit (locked)" else "Implicit (syncing)"
        Pacing.Adaptive -> "Adaptive"
        Pacing.Synchronous -> "Synchronous"
        Pacing.Unsynchronized -> "Host-paced"
        Pacing.Unknown -> "USB paced"
    }

    fun dsdRateShortLabel(dsdBitRate: Int?): String = when (dsdBitRate) {
        2_822_400, 3_072_000 -> "DSD64"
        5_644_800, 6_144_000 -> "DSD128"
        11_289_600, 12_288_000 -> "DSD256"
        22_579_200, 24_576_000 -> "DSD512"
        45_158_400, 49_152_000 -> "DSD1024"
        else -> "DSD"
    }

    fun fromStream(
        bitPerfectState: BitPerfectState,
        uacVersion: UacVersion,
        format: StreamFormat,
        stats: DacStreamStats?,
        playedFrames: Long,
        streamElapsedMs: Long,
        dsdMode: DsdTransportMode = DsdTransportMode.NONE,
        drift: FeedbackClockDriftTracker.Snapshot? = null,
    ): UsbDirectTransport.LiveTelemetry {
        val dsdRate = format.dsdBitRate ?: when (dsdMode) {
            DsdTransportMode.DOP -> format.sampleRate * 16
            else -> null
        }
        return buildTelemetry(
            bitPerfectState = bitPerfectState,
            uacVersion = uacVersion,
            clock = format.clock,
            pacing = format.pacing,
            stats = stats,
            playedFrames = playedFrames,
            streamElapsedMs = streamElapsedMs,
            dsdMode = dsdMode,
            dsdBitRate = dsdRate,
            drift = drift,
        )
    }

    internal fun buildTelemetry(
        bitPerfectState: BitPerfectState,
        uacVersion: UacVersion,
        clock: ClockChoice?,
        pacing: Pacing,
        stats: DacStreamStats?,
        playedFrames: Long,
        streamElapsedMs: Long,
        dsdMode: DsdTransportMode = DsdTransportMode.NONE,
        dsdBitRate: Int? = null,
        drift: FeedbackClockDriftTracker.Snapshot? = null,
    ): UsbDirectTransport.LiveTelemetry {
        val blocker = when (bitPerfectState) {
            is BitPerfectState.Verified -> null
            is BitPerfectState.NotVerified -> bitPerfectState.blocker ?: stats?.bitPerfectBlocker
            else -> stats?.bitPerfectBlocker
        }
        val blockerStr = blocker?.let(::blockerCode)
        val hasFeedback = pacing is Pacing.ExplicitFeedback || pacing is Pacing.ImplicitFeedback
        val feedbackLocked = stats?.feedbackLocked == true
        val syncType = when (pacing) {
            is Pacing.ExplicitFeedback, is Pacing.ImplicitFeedback, Pacing.Unsynchronized -> 1
            Pacing.Adaptive -> 2
            Pacing.Synchronous -> 3
            Pacing.Unknown -> 0
        }
        // Never infer clockVerified or payloadVerified as true from the absence of
        // a specific blocker string: dev.usbdac only reports the first active blocker.
        val verifiedAll = bitPerfectState.isVerified
        return UsbDirectTransport.LiveTelemetry(
            framesDelivered = playedFrames.coerceAtLeast(0L),
            lostFrames = (stats?.lostFrames ?: 0L).coerceAtLeast(0L),
            underruns = (stats?.underruns ?: 0L).coerceAtLeast(0L),
            shortUrbs = (stats?.shortPackets ?: 0L).coerceAtLeast(0L),
            activeUrbsInFlight = (stats?.transferQueueDepth ?: 0).coerceAtLeast(0),
            feedbackHz = stats?.feedbackRateHz ?: 0.0,
            uacVersion = uacVersionInt(uacVersion),
            syncType = syncType,
            clockVerified = verifiedAll,
            hasFeedbackEndpoint = hasFeedback,
            feedbackLocked = feedbackLocked,
            hostPacedFallback = pacing is Pacing.Unsynchronized,
            payloadVerified = verifiedAll,
            streamElapsedMs = streamElapsedMs.coerceAtLeast(0L),
            pacingModeOverride = pacingLabel(pacing, stats?.feedbackLocked),
            blockerOverride = if (verifiedAll) "" else (blockerStr ?: BLOCKER_UNKNOWN),
            dsdMode = dsdMode,
            dsdBitRate = dsdBitRate,
            feedbackPpmCurrent = drift?.currentPpm ?: 0.0,
            feedbackPpmJitter = drift?.jitterPpm ?: 0.0,
            feedbackPpmHistory = drift?.history ?: emptyList(),
            effectiveRateHz = stats?.effectiveRateHz ?: 0.0,
            lastTurnaroundUs = stats?.lastTurnaroundUs ?: 0L,
            maxTurnaroundUs = stats?.maxTurnaroundUs ?: 0L,
        )
    }
}
