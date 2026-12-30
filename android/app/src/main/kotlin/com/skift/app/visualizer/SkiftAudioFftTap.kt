package com.skift.app.visualizer

import android.os.SystemClock
import android.util.Base64
import androidx.media3.common.C
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Zero-permission, speaker-clock-synced real-time PCM ring buffer, zero-phase-lag
 * Blackman-windowed 2048-point Radix-2 FFT tap, and 4-band time-domain Butterworth
 * biquad kick/sub-bass analyzer fed from [com.skift.app.dsp.SkiftDspEngine] and
 * synchronized to hardware output playhead by [com.skift.app.audio.bitperfect.BitPerfectRoutingSink].
 *
 * Compensates Media3/ExoPlayer's 900ms-1800ms AudioTrack PCM buffer so the NCS WebGL
 * visualizer reacts within a few milliseconds of the exact sound wave leaving the speaker.
 */
object SkiftAudioFftTap {

    const val FFT_SIZE = 2048
    const val FFT_BINS = FFT_SIZE / 2 // 1024
    const val TIME_TAIL_LEN = 512     // 512 speaker-aligned samples (~10.6ms at 48 kHz)
    const val DSP_META_LEN = 8        // Calibrated native NCS sub-bass/kick/dominance metrics
    const val PACKED_LEN = FFT_BINS + TIME_TAIL_LEN + DSP_META_LEN // 1544 bytes

    // Packed metadata byte offsets (relative to start of packed frame)
    const val META_SUB_ENERGY = FFT_BINS + TIME_TAIL_LEN + 0
    const val META_KICK_TRANSIENT = FFT_BINS + TIME_TAIL_LEN + 1
    const val META_KICK_IMPACT = FFT_BINS + TIME_TAIL_LEN + 2
    const val META_BASS_BODY = FFT_BINS + TIME_TAIL_LEN + 3
    const val META_MID_HIGH = FFT_BINS + TIME_TAIL_LEN + 4
    const val META_LOW_DOMINANCE = FFT_BINS + TIME_TAIL_LEN + 5
    const val META_SUB_TRANSIENT = FFT_BINS + TIME_TAIL_LEN + 6
    const val META_FLAGS = FFT_BINS + TIME_TAIL_LEN + 7

    const val FLAG_NATIVE_DSP_VALID = 1
    const val FLAG_SPEAKER_CLOCK_SYNCED = 2

    // 131,072 samples = 2.73 s at 48 kHz (2.97 s at 44.1 kHz): comfortably absorbs
    // ExoPlayer's 900..1800 ms PCM AudioTrack buffer + Bluetooth A2DP latency.
    internal const val RING_CAPACITY = 131072
    private const val RING_MASK = RING_CAPACITY - 1

    // 64 ms causal window (at 48 kHz) for 4th-order Butterworth sub/kick biquads
    private const val DSP_WINDOW = 3072
    private const val DSP_WARMUP = 1024
    private const val DSP_FAST_LEN = 448      // ~9.3 ms attack window at speaker time
    private const val DSP_SUB_CUR_LEN = 768   // ~16 ms sub-bass RMS window (eliminates 2x ripple)

    // Compensates ~16-18 ms WebGL2/SurfaceFlinger presentation + ~7 ms Butterworth biquad group delay
    private const val VISUAL_LEAD_MS = 25.0

    private const val MIN_DECIBELS = -88.0
    private const val MAX_DECIBELS = -16.0
    private const val INV_DB_RANGE = 255.0 / (MAX_DECIBELS - MIN_DECIBELS)
    private const val LN10 = 2.302585092994046
    private const val INV_FFT_SIZE = 1.0 / FFT_SIZE.toDouble()
    private const val BUTTERWORTH_Q = 0.7071067811865476

    private const val CONSUMER_ACTIVE_WINDOW_MS = 1800L
    private const val CLOCK_STALE_NS = 750_000_000L
    private const val DIRECT_TAIL_ACTIVE_MS = 400L

    /** Injectable monotonic nanosecond clock for deterministic JVM unit tests. */
    @Volatile
    internal var nanoClock: () -> Long = ::safeElapsedRealtimeNanos

    private fun safeElapsedRealtimeNanos(): Long {
        return try {
            SystemClock.elapsedRealtimeNanos()
        } catch (_: Throwable) {
            System.nanoTime()
        }
    }

    private fun nowMs(): Long = nanoClock() / 1_000_000L

    // Lock-free single-producer ring buffer (audio thread NEVER blocks on UI/WebView!)
    private val ringBuffer = FloatArray(RING_CAPACITY)
    // Mid + side reconstructs the two channels at the same speaker clock as the FFT.
    // The existing volatile frame counter publishes both rings together.
    private val sideBuffer = FloatArray(RING_CAPACITY)

    @Volatile
    private var totalWrittenFrames: Long = 0L

    @Volatile
    private var sampleRateHz = 48000

    @Volatile
    private var lastAudioFlowMs = 0L

    @Volatile
    private var lastDirectTailMs = 0L

    @Volatile
    private var appInForeground = true

    @Volatile
    private var lastConsumerReadMs = 0L

    // AudioSink presentation-time -> ring-frame anchor (written on ExoPlayer playback thread)
    @Volatile
    private var anchorWrittenFrames: Long = 0L

    @Volatile
    private var anchorQueuedEndUs: Long = Long.MIN_VALUE

    @Volatile
    private var anchorSampleRate: Int = 48000

    private class ClockSnapshot(
        val playedFrame: Long,
        val timestampNs: Long,
        val sampleRate: Int,
        val speed: Float,
        val isPlaying: Boolean,
    )

    @Volatile
    private var clockSnap: ClockSnapshot? = null

    /** Called by MainActivity lifecycle so background playback skips all FFT capture & CPU work. */
    fun setAppInForeground(foreground: Boolean) {
        appInForeground = foreground
    }

    /** Fast wait-free check used by the audio thread to skip FFT ring writes when backgrounded or idle. */
    fun shouldCaptureAudio(): Boolean {
        if (!appInForeground) return false
        val lastRead = lastConsumerReadMs
        if (lastRead <= 0L) return false
        return (nowMs() - lastRead) <= CONSUMER_ACTIVE_WINDOW_MS
    }

    /** Marks a visualizer consumer as active (used internally and by unit tests). */
    internal fun touchConsumerRead() {
        lastConsumerReadMs = nowMs()
    }

    // Dedicated compute buffers synchronized on computeLock (never touched on audio thread)
    private val computeLock = Any()
    private val timeSnap = FloatArray(FFT_SIZE)
    private val dspSnap = FloatArray(DSP_WINDOW)
    private val fftRe = FloatArray(FFT_SIZE)
    private val fftIm = FloatArray(FFT_SIZE)
    private val packedBytes = ByteArray(PACKED_LEN)

    // Precomputed Chromium AnalyserNode Blackman window (alpha = 0.16)
    private val blackmanWindow = FloatArray(FFT_SIZE) { n ->
        val phase = 2.0 * PI * n / FFT_SIZE
        (0.42 - 0.50 * cos(phase) + 0.08 * cos(2.0 * phase)).toFloat()
    }

    // Precomputed bit-reversal permutation and twiddle tables for 2048-point Radix-2 FFT
    private val bitRev = IntArray(FFT_SIZE).also { table ->
        val bits = 11 // log2(2048)
        for (i in 0 until FFT_SIZE) {
            var x = i
            var r = 0
            for (b in 0 until bits) {
                r = (r shl 1) or (x and 1)
                x = x ushr 1
            }
            table[i] = r
        }
    }

    private val cosTable = FloatArray(FFT_SIZE / 2) { k ->
        cos(-2.0 * PI * k / FFT_SIZE).toFloat()
    }
    private val sinTable = FloatArray(FFT_SIZE / 2) { k ->
        sin(-2.0 * PI * k / FFT_SIZE).toFloat()
    }

    // Cached 2nd-order Butterworth biquad coefficients for current sampleRateHz
    private class BiquadCoeffs(
        val b0: Double,
        val b1: Double,
        val b2: Double,
        val a1: Double,
        val a2: Double,
    )

    private class FilterBank(
        val sr: Int,
        val subHp: BiquadCoeffs,
        val subLp: BiquadCoeffs,
        val kickHp: BiquadCoeffs,
        val kickLp: BiquadCoeffs,
        val bassHp: BiquadCoeffs,
        val bassLp: BiquadCoeffs,
        val midHighHp: BiquadCoeffs,
        val midHighLp: BiquadCoeffs,
    )

    private var cachedFilterBank: FilterBank? = null

    private fun designLowPass(sr: Double, cutoffHz: Double): BiquadCoeffs {
        val fc = cutoffHz.coerceIn(10.0, sr * 0.45)
        val w0 = 2.0 * PI * fc / sr
        val cosW0 = cos(w0)
        val alpha = sin(w0) / (2.0 * BUTTERWORTH_Q)
        val a0 = 1.0 + alpha
        val oneMinusCos = 1.0 - cosW0
        return BiquadCoeffs(
            b0 = (oneMinusCos * 0.5) / a0,
            b1 = oneMinusCos / a0,
            b2 = (oneMinusCos * 0.5) / a0,
            a1 = (-2.0 * cosW0) / a0,
            a2 = (1.0 - alpha) / a0,
        )
    }

    private fun designHighPass(sr: Double, cutoffHz: Double): BiquadCoeffs {
        val fc = cutoffHz.coerceIn(10.0, sr * 0.45)
        val w0 = 2.0 * PI * fc / sr
        val cosW0 = cos(w0)
        val alpha = sin(w0) / (2.0 * BUTTERWORTH_Q)
        val a0 = 1.0 + alpha
        val onePlusCos = 1.0 + cosW0
        return BiquadCoeffs(
            b0 = (onePlusCos * 0.5) / a0,
            b1 = (-onePlusCos) / a0,
            b2 = (onePlusCos * 0.5) / a0,
            a1 = (-2.0 * cosW0) / a0,
            a2 = (1.0 - alpha) / a0,
        )
    }

    private fun getFilterBank(sr: Int): FilterBank {
        val clampedSr = sr.coerceIn(8000, 192000)
        val existing = cachedFilterBank
        if (existing != null && existing.sr == clampedSr) return existing
        val srD = clampedSr.toDouble()
        val bank = FilterBank(
            sr = clampedSr,
            subHp = designHighPass(srD, 26.0),
            subLp = designLowPass(srD, 78.0),
            kickHp = designHighPass(srD, 46.0),
            kickLp = designLowPass(srD, 118.0),
            bassHp = designHighPass(srD, 72.0),
            bassLp = designLowPass(srD, 165.0),
            midHighHp = designHighPass(srD, 320.0),
            midHighLp = designLowPass(srD, 5500.0),
        )
        cachedFilterBank = bank
        return bank
    }

    /**
     * Appends processed interleaved stereo float32 PCM (`[L0, R0, L1, R1, ...]`)
     * into the 131,072-sample mono ring buffer completely lock-free on ExoPlayer's audio thread.
     *
     * Set [isDirectLowLatency] = true for the tiny ~40 ms pause-tail AudioTrack so it bypasses
     * ExoPlayer's 900..1800 ms AudioTrack delay compensation.
     */
    fun pushInterleavedStereo(
        stereo: FloatArray,
        frameCount: Int,
        sampleRate: Int,
        isDirectLowLatency: Boolean = false,
    ) {
        if (frameCount <= 0 || stereo.size < frameCount * 2) return
        if (sampleRate in 8000..192000) {
            sampleRateHz = sampleRate
        }
        val now = nowMs()
        lastAudioFlowMs = now
        if (isDirectLowLatency) {
            lastDirectTailMs = now
        } else {
            lastDirectTailMs = 0L
        }
        if (!appInForeground) return
        val lastRead = lastConsumerReadMs
        if (lastRead <= 0L || (now - lastRead) > CONSUMER_ACTIVE_WINDOW_MS) return

        var total = totalWrittenFrames
        var f = 0
        while (f < frameCount) {
            val idx = f shl 1
            val mono = (stereo[idx] + stereo[idx + 1]) * 0.5f
            val slot = (total and RING_MASK.toLong()).toInt()
            ringBuffer[slot] = mono.coerceIn(-1.5f, 1.5f)
            sideBuffer[slot] = stereo[idx] - mono
            total++
            f++
        }
        // Single volatile store publishes all written samples without locking the audio thread
        totalWrittenFrames = total
    }

    /**
     * Read-only PCM tap for zero-copy passthrough / Bit-Perfect USB DAC paths.
     * Never mutates [buffer]'s contents or position (operates on a caller-provided duplicate).
     */
    fun pushEncodedPcm(
        buffer: ByteBuffer,
        pcmEncoding: Int,
        channelCount: Int,
        sampleRate: Int,
    ) {
        if (channelCount <= 0 || sampleRate !in 8000..192000) return
        val now = nowMs()
        sampleRateHz = sampleRate
        lastAudioFlowMs = now
        if (!appInForeground) return
        val lastRead = lastConsumerReadMs
        if (lastRead <= 0L || (now - lastRead) > CONSUMER_ACTIVE_WINDOW_MS) return

        val bytesPerSample = when (pcmEncoding) {
            C.ENCODING_PCM_16BIT -> 2
            C.ENCODING_PCM_24BIT -> 3
            C.ENCODING_PCM_32BIT, C.ENCODING_PCM_FLOAT -> 4
            else -> return
        }
        val frameBytes = bytesPerSample * channelCount
        val remaining = buffer.remaining()
        val frameCount = remaining / frameBytes
        if (frameCount <= 0) return

        buffer.order(ByteOrder.LITTLE_ENDIAN)
        var total = totalWrittenFrames
        val invCh = 1f / min(2, channelCount).toFloat()

        when (pcmEncoding) {
            C.ENCODING_PCM_16BIT -> {
                val inv16 = 1f / 32768f
                var f = 0
                while (f < frameCount) {
                    var sum = 0f
                    var left = 0f
                    var ch = 0
                    while (ch < channelCount) {
                        val s = buffer.short.toFloat() * inv16
                        if (ch == 0) left = s
                        if (ch < 2) sum += s
                        ch++
                    }
                    val slot = (total and RING_MASK.toLong()).toInt()
                    ringBuffer[slot] = (sum * invCh).coerceIn(-1.5f, 1.5f)
                    sideBuffer[slot] = left - sum * invCh
                    total++
                    f++
                }
            }
            C.ENCODING_PCM_24BIT -> {
                val inv24 = 1f / 8388608f
                var f = 0
                while (f < frameCount) {
                    var sum = 0f
                    var left = 0f
                    var ch = 0
                    while (ch < channelCount) {
                        val b0 = buffer.get().toInt() and 0xFF
                        val b1 = buffer.get().toInt() and 0xFF
                        val b2 = buffer.get().toInt()
                        val sample = (b2 shl 16) or (b1 shl 8) or b0
                        if (ch == 0) left = sample.toFloat() * inv24
                        if (ch < 2) sum += sample.toFloat() * inv24
                        ch++
                    }
                    val slot = (total and RING_MASK.toLong()).toInt()
                    ringBuffer[slot] = (sum * invCh).coerceIn(-1.5f, 1.5f)
                    sideBuffer[slot] = left - sum * invCh
                    total++
                    f++
                }
            }
            C.ENCODING_PCM_32BIT -> {
                val inv32 = 1f / 2147483648f
                var f = 0
                while (f < frameCount) {
                    var sum = 0f
                    var left = 0f
                    var ch = 0
                    while (ch < channelCount) {
                        val s = buffer.int.toFloat() * inv32
                        if (ch == 0) left = s
                        if (ch < 2) sum += s
                        ch++
                    }
                    val slot = (total and RING_MASK.toLong()).toInt()
                    ringBuffer[slot] = (sum * invCh).coerceIn(-1.5f, 1.5f)
                    sideBuffer[slot] = left - sum * invCh
                    total++
                    f++
                }
            }
            C.ENCODING_PCM_FLOAT -> {
                var f = 0
                while (f < frameCount) {
                    var sum = 0f
                    var left = 0f
                    var ch = 0
                    while (ch < channelCount) {
                        val s = buffer.float
                        if (ch == 0) left = s
                        if (ch < 2) sum += s
                        ch++
                    }
                    val slot = (total and RING_MASK.toLong()).toInt()
                    ringBuffer[slot] = (sum * invCh).coerceIn(-1.5f, 1.5f)
                    sideBuffer[slot] = left - sum * invCh
                    total++
                    f++
                }
            }
        }
        totalWrittenFrames = total
    }

    /**
     * Called by [com.skift.app.audio.bitperfect.BitPerfectRoutingSink] immediately after
     * a decoded PCM buffer ending at media presentation timestamp [queuedEndUs] has been
     * accepted into the AudioSink (and therefore pushed into this ring buffer).
     */
    fun onSinkBufferQueued(queuedEndUs: Long, sampleRate: Int) {
        if (sampleRate !in 8000..192000) return
        anchorWrittenFrames = totalWrittenFrames
        anchorQueuedEndUs = queuedEndUs
        anchorSampleRate = sampleRate
    }

    /**
     * Called by [com.skift.app.audio.bitperfect.BitPerfectRoutingSink.getCurrentPositionUs]
     * with Media3's hardware-latency-calibrated speaker playhead [playedPosUs].
     */
    fun onSinkPlaybackPosition(playedPosUs: Long, playbackSpeed: Float, isPlaying: Boolean) {
        val queuedEnd = anchorQueuedEndUs
        if (queuedEnd == Long.MIN_VALUE || playedPosUs < 0L) return
        val delayUs = queuedEnd - playedPosUs
        // Ignore transient seek/discontinuity glitches outside realistic AudioTrack buffer bounds
        if (delayUs < -120_000L || delayUs > 2_800_000L) return

        val sr = anchorSampleRate.coerceIn(8000, 192000)
        val clampedDelayUs = delayUs.coerceIn(0L, 2_600_000L)
        val delayFrames = (clampedDelayUs * sr.toLong()) / 1_000_000L
        val playedFrame = anchorWrittenFrames - delayFrames
        val speed = playbackSpeed.coerceIn(0.25f, 4.0f)

        clockSnap = ClockSnapshot(
            playedFrame = playedFrame,
            timestampNs = nanoClock(),
            sampleRate = sr,
            speed = speed,
            isPlaying = isPlaying,
        )
    }

    fun onSinkPlayStateChanged(isPlaying: Boolean) {
        if (isPlaying) {
            lastDirectTailMs = 0L
        }
        val cur = clockSnap ?: return
        if (cur.isPlaying == isPlaying) return
        val nowNs = nanoClock()
        val elapsedSec = if (cur.isPlaying) {
            ((nowNs - cur.timestampNs).coerceIn(0L, 250_000_000L)) * 1e-9
        } else {
            0.0
        }
        val advanced = cur.playedFrame + (elapsedSec * cur.sampleRate * cur.speed).toLong()
        clockSnap = ClockSnapshot(
            playedFrame = advanced,
            timestampNs = nowNs,
            sampleRate = cur.sampleRate,
            speed = cur.speed,
            isPlaying = isPlaying,
        )
    }

    /** Clears ring & timing anchors cleanly on seek / track skip / sink flush. */
    fun onSinkFlush() {
        clear()
    }

    fun clear() {
        ringBuffer.fill(0f)
        sideBuffer.fill(0f)
        totalWrittenFrames = 0L
        anchorWrittenFrames = 0L
        anchorQueuedEndUs = Long.MIN_VALUE
        clockSnap = null
        lastAudioFlowMs = 0L
        lastDirectTailMs = 0L
    }

    fun getSampleRateHz(): Int = sampleRateHz

    /**
     * Returns true when ExoPlayer playback or a Sound Lab pause Reverb/Delay tail
     * is actively outputting audio.
     */
    fun isAudioFlowing(): Boolean {
        val now = nowMs()
        val snap = clockSnap
        if (snap != null && snap.isPlaying && (nanoClock() - snap.timestampNs) <= CLOCK_STALE_NS) {
            return true
        }
        val last = lastAudioFlowMs
        if (last <= 0L) return false
        return (now - last) <= 320L
    }

    private data class ReadWindow(
        val targetFrame: Long,
        val validOldestFrame: Long,
        val totalWritten: Long,
        val clockSynced: Boolean,
        val silentWarmup: Boolean,
    )

    private fun resolveSpeakerReadWindow(): ReadWindow {
        val nowNs = nanoClock()
        val nowMsVal = nowNs / 1_000_000L
        val written = totalWrittenFrames
        val validCount = min(written, RING_CAPACITY.toLong())
        val oldestValid = written - validCount

        val directTailActive = lastDirectTailMs > 0L && (nowMsVal - lastDirectTailMs) <= DIRECT_TAIL_ACTIVE_MS
        val snap = clockSnap
        if (directTailActive || snap == null || (nowNs - snap.timestampNs) > CLOCK_STALE_NS) {
            return ReadWindow(
                targetFrame = written,
                validOldestFrame = oldestValid,
                totalWritten = written,
                clockSynced = false,
                silentWarmup = validCount <= 0L,
            )
        }

        val elapsedSec = if (snap.isPlaying) {
            ((nowNs - snap.timestampNs).coerceIn(0L, 250_000_000L)) * 1e-9
        } else {
            0.0
        }
        val visualLeadFrames = ((VISUAL_LEAD_MS * 0.001) * snap.sampleRate * snap.speed).toLong()
        val predictedFrame = snap.playedFrame +
            (elapsedSec * snap.sampleRate * snap.speed).toLong() +
            visualLeadFrames

        // If the visualizer was just opened mid-song, the speaker may briefly still be
        // playing frames from before capture started. Stay calm until speaker enters captured audio.
        val missingLead = oldestValid - predictedFrame
        if (missingLead > (snap.sampleRate / 6).toLong()) {
            return ReadWindow(
                targetFrame = oldestValid,
                validOldestFrame = oldestValid,
                totalWritten = written,
                clockSynced = true,
                silentWarmup = true,
            )
        }

        val clampedTarget = predictedFrame.coerceIn(oldestValid, written)
        return ReadWindow(
            targetFrame = clampedTarget,
            validOldestFrame = oldestValid,
            totalWritten = written,
            clockSynced = true,
            silentWarmup = validCount <= 0L,
        )
    }

    /** Copies `[endFrame - dst.size .. endFrame)` from the ring buffer, zero-padding anything before [oldestValid]. */
    private fun copyRingSlice(endFrame: Long, oldestValid: Long, dst: FloatArray) {
        val len = dst.size
        val startFrame = endFrame - len.toLong()
        var i = 0
        while (i < len) {
            val frameIdx = startFrame + i.toLong()
            dst[i] = if (frameIdx in oldestValid until endFrame) {
                ringBuffer[(frameIdx and RING_MASK.toLong()).toInt()]
            } else {
                0f
            }
            i++
        }
    }

    private fun smoothstep(edge0: Double, edge1: Double, x: Double): Double {
        val t = ((x - edge0) / (edge1 - edge0)).coerceIn(0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

    private fun fillSilenceFrame(clockSynced: Boolean) {
        packedBytes.fill(0, 0, FFT_BINS)
        packedBytes.fill(128.toByte(), FFT_BINS, FFT_BINS + TIME_TAIL_LEN)
        packedBytes.fill(0, FFT_BINS + TIME_TAIL_LEN, PACKED_LEN)
        packedBytes[META_FLAGS] = (FLAG_NATIVE_DSP_VALID or if (clockSynced) FLAG_SPEAKER_CLOCK_SYNCED else 0).toByte()
    }

    /**
     * Computes a speaker-aligned frame into [packedBytes] and returns a copy (JVM-testable).
     * Layout: `[1024 FFT bytes | 512 time bytes | 8 native NCS DSP bytes]`.
     */
    internal fun readPackedFrameBytes(): ByteArray {
        synchronized(computeLock) {
            computePackedFrameLocked()
            return packedBytes.copyOf()
        }
    }

    /**
     * Computes a fresh speaker-aligned 2048-point Blackman-windowed FFT + 512-sample time tail
     * + 8 calibrated native sub-bass/kick/dominance DSP bytes and encodes as Base64 for WebView.
     */
    fun readPackedFrameBase64(): String {
        if (!appInForeground) return ""
        lastConsumerReadMs = nowMs()
        synchronized(computeLock) {
            computePackedFrameLocked()
            return Base64.encodeToString(packedBytes, Base64.NO_WRAP)
        }
    }

    private fun computePackedFrameLocked() {
        val win = resolveSpeakerReadWindow()
        if (win.silentWarmup || win.totalWritten <= 0L) {
            fillSilenceFrame(win.clockSynced)
            return
        }

        // 1. Copy 3072-sample causal window ending RIGHT AT speaker targetFrame for biquad DSP & time tail
        copyRingSlice(win.targetFrame, win.validOldestFrame, dspSnap)

        // 2. Pack latest 512 time-domain samples ending at speaker targetFrame (128 = silence)
        val tailStart = DSP_WINDOW - TIME_TAIL_LEN
        for (i in 0 until TIME_TAIL_LEN) {
            val s = dspSnap[tailStart + i].coerceIn(-1f, 1f)
            val u8 = ((s * 128f) + 128f).toInt().coerceIn(0, 255)
            packedBytes[FFT_BINS + i] = u8.toByte()
        }

        // 3. Run 4-band Butterworth biquad filterbank for sample-accurate sub/kick & vocal rejection
        computeNativeNcsDspLocked(win.clockSynced)

        // 4. Zero-phase-lag FFT window: center the 2048-sample Blackman window on targetFrame
        //    using lookahead already sitting in the AudioTrack ring buffer (clamped to totalWritten)!
        val fftEnd = min(win.totalWritten, win.targetFrame + (FFT_SIZE / 2).toLong())
        copyRingSlice(fftEnd, win.validOldestFrame, timeSnap)

        // 5. Apply Blackman window and bit-reversed copy into FFT buffers
        for (i in 0 until FFT_SIZE) {
            val rev = bitRev[i]
            fftRe[rev] = timeSnap[i] * blackmanWindow[i]
            fftIm[rev] = 0f
        }

        // 6. In-place iterative Radix-2 Cooley-Tukey FFT (2048 points)
        runRadix2FftLocked()

        // 7. Magnitude -> dBFS -> Web Audio AnalyserNode byte [0..255] (-88..-16 dB)
        for (b in 0 until FFT_BINS) {
            val mag = hypot(fftRe[b].toDouble(), fftIm[b].toDouble()) * INV_FFT_SIZE
            val db = if (mag > 1e-10) 20.0 * (ln(mag) / LN10) else -200.0
            val scaled = ((db - MIN_DECIBELS) * INV_DB_RANGE).toInt().coerceIn(0, 255)
            packedBytes[b] = scaled.toByte()
        }
    }

    private fun computeNativeNcsDspLocked(
        clockSynced: Boolean,
        driverOut: MutableList<Double>? = null,
        rate: Int = sampleRateHz,
    ) {
        val bank = getFilterBank(rate)

        // Local scalar Direct Form II Transposed states (zero heap allocations)
        // Sub-bass (26..78 Hz, 2nd HP + 4th LP)
        var sHp1 = 0.0; var sHp2 = 0.0
        var sLp11 = 0.0; var sLp12 = 0.0
        var sLp21 = 0.0; var sLp22 = 0.0

        // Kick punch (46..118 Hz, 2nd HP + 4th LP)
        var kHp1 = 0.0; var kHp2 = 0.0
        var kLp11 = 0.0; var kLp12 = 0.0
        var kLp21 = 0.0; var kLp22 = 0.0

        // Bass body (72..165 Hz, 2nd HP + 4th LP)
        var bHp1 = 0.0; var bHp2 = 0.0
        var bLp11 = 0.0; var bLp12 = 0.0
        var bLp21 = 0.0; var bLp22 = 0.0

        // Mid/High vocal & synth loudness reference (320..5500 Hz)
        var mHp1 = 0.0; var mHp2 = 0.0
        var mLp1 = 0.0; var mLp2 = 0.0

        val subHp = bank.subHp; val subLp = bank.subLp
        val kickHp = bank.kickHp; val kickLp = bank.kickLp
        val bassHp = bank.bassHp; val bassLp = bank.bassLp
        val midHp = bank.midHighHp; val midLp = bank.midHighLp

        val fastStart = DSP_WINDOW - DSP_FAST_LEN
        val subCurStart = DSP_WINDOW - DSP_SUB_CUR_LEN

        var subBaseSq = 0.0; var subBasePeak = 0.0
        var subCurSq = 0.0
        var subFastSq = 0.0; var subFastPeak = 0.0

        var kickBaseSq = 0.0; var kickBasePeak = 0.0
        var kickFastSq = 0.0; var kickFastPeak = 0.0

        var bassFastSq = 0.0
        var midHighFastSq = 0.0

        var i = 0
        while (i < DSP_WINDOW) {
            val x = dspSnap[i].toDouble()

            // Band 1: Sub-Bass (26..78 Hz)
            val sh = subHp.b0 * x + sHp1
            sHp1 = subHp.b1 * x - subHp.a1 * sh + sHp2
            sHp2 = subHp.b2 * x - subHp.a2 * sh

            val sl1 = subLp.b0 * sh + sLp11
            sLp11 = subLp.b1 * sh - subLp.a1 * sl1 + sLp12
            sLp12 = subLp.b2 * sh - subLp.a2 * sl1

            val subY = subLp.b0 * sl1 + sLp21
            sLp21 = subLp.b1 * sl1 - subLp.a1 * subY + sLp22
            sLp22 = subLp.b2 * sl1 - subLp.a2 * subY

            // Band 2: Kick Punch (46..118 Hz)
            val kh = kickHp.b0 * x + kHp1
            kHp1 = kickHp.b1 * x - kickHp.a1 * kh + kHp2
            kHp2 = kickHp.b2 * x - kickHp.a2 * kh

            val kl1 = kickLp.b0 * kh + kLp11
            kLp11 = kickLp.b1 * kh - kickLp.a1 * kl1 + kLp12
            kLp12 = kickLp.b2 * kh - kickLp.a2 * kl1

            val kickY = kickLp.b0 * kl1 + kLp21
            kLp21 = kickLp.b1 * kl1 - kickLp.a1 * kickY + kLp22
            kLp22 = kickLp.b2 * kl1 - kickLp.a2 * kickY

            // Band 3: Bass Body (72..165 Hz)
            val bh = bassHp.b0 * x + bHp1
            bHp1 = bassHp.b1 * x - bassHp.a1 * bh + bHp2
            bHp2 = bassHp.b2 * x - bassHp.a2 * bh

            val bl1 = bassLp.b0 * bh + bLp11
            bLp11 = bassLp.b1 * bh - bassLp.a1 * bl1 + bLp12
            bLp12 = bassLp.b2 * bh - bassLp.a2 * bl1

            val bassY = bassLp.b0 * bl1 + bLp21
            bLp21 = bassLp.b1 * bl1 - bassLp.a1 * bassY + bLp22
            bLp22 = bassLp.b2 * bl1 - bassLp.a2 * bassY

            // Band 4: Mid/High Vocal & Chord Reference (320..5500 Hz)
            val mh = midHp.b0 * x + mHp1
            mHp1 = midHp.b1 * x - midHp.a1 * mh + mHp2
            mHp2 = midHp.b2 * x - midHp.a2 * mh

            val midY = midLp.b0 * mh + mLp1
            mLp1 = midLp.b1 * mh - midLp.a1 * midY + mLp2
            mLp2 = midLp.b2 * mh - midLp.a2 * midY

            if (i >= DSP_WARMUP) {
                val absSub = abs(subY)
                val absKick = abs(kickY)
                if (i < fastStart) {
                    subBaseSq += subY * subY
                    if (absSub > subBasePeak) subBasePeak = absSub
                    kickBaseSq += kickY * kickY
                    if (absKick > kickBasePeak) kickBasePeak = absKick
                } else {
                    subFastSq += subY * subY
                    if (absSub > subFastPeak) subFastPeak = absSub
                    kickFastSq += kickY * kickY
                    if (absKick > kickFastPeak) kickFastPeak = absKick
                    bassFastSq += bassY * bassY
                    midHighFastSq += midY * midY
                }
                if (i >= subCurStart) {
                    subCurSq += subY * subY
                }
            }
            i++
        }

        val baseLen = (fastStart - DSP_WARMUP).toDouble()
        val subBaseRms = sqrt(subBaseSq / baseLen)
        val subCurRms = sqrt(subCurSq / DSP_SUB_CUR_LEN.toDouble())
        val subFastRms = sqrt(subFastSq / DSP_FAST_LEN.toDouble())

        val kickBaseRms = sqrt(kickBaseSq / baseLen)
        val kickFastRms = sqrt(kickFastSq / DSP_FAST_LEN.toDouble())

        val bassRms = sqrt(bassFastSq / DSP_FAST_LEN.toDouble())
        val midHighRms = sqrt(midHighFastSq / DSP_FAST_LEN.toDouble())

        // Low-frequency dominance: high during kicks/808s/drops, near 0 during loud vocal/chord parts
        val lowEnergy = subCurRms * 1.15 + kickFastRms * 1.05 + bassRms * 0.45
        val lowDominance = (lowEnergy / (lowEnergy + midHighRms * 0.72 + 0.0045)).coerceIn(0.0, 1.0)
        val domGate = smoothstep(0.14, 0.46, lowDominance)

        val kickTransientRaw =
            max(0.0, kickFastRms - kickBaseRms * 1.06) * 3.1 +
                max(0.0, kickFastPeak - kickBasePeak * 1.10) * 1.25
        val subTransientRaw =
            max(0.0, subFastRms - subBaseRms * 1.06) * 2.8 +
                max(0.0, subFastPeak - subBasePeak * 1.10) * 1.15

        val kickImpactRaw = kickFastRms * 0.72 + kickFastPeak * 0.28

        if (driverOut != null) {
            // Keep linear amplitude and transient contrast. The log spectrum
            // saturates early on mastered music and compresses individual hits.
            val pressure = max(subCurRms, max(kickImpactRaw * .85, bassRms * .60))
            driverOut.add((pressure * domGate).coerceIn(0.0, 1.0))
            driverOut.add((max(kickTransientRaw, subTransientRaw) * domGate).coerceIn(0.0, 1.0))
            return
        }

        packedBytes[META_SUB_ENERGY] = ((subCurRms * 2.55).coerceIn(0.0, 1.0) * 255.0).toInt().toByte()
        packedBytes[META_KICK_TRANSIENT] = ((kickTransientRaw * domGate * 1.85).coerceIn(0.0, 1.0) * 255.0).toInt().toByte()
        packedBytes[META_KICK_IMPACT] = ((kickImpactRaw * domGate * 2.35).coerceIn(0.0, 1.0) * 255.0).toInt().toByte()
        packedBytes[META_BASS_BODY] = ((bassRms * 2.35).coerceIn(0.0, 1.0) * 255.0).toInt().toByte()
        packedBytes[META_MID_HIGH] = ((midHighRms * 2.45).coerceIn(0.0, 1.0) * 255.0).toInt().toByte()
        packedBytes[META_LOW_DOMINANCE] = (lowDominance * 255.0).toInt().coerceIn(0, 255).toByte()
        packedBytes[META_SUB_TRANSIENT] = ((subTransientRaw * domGate * 1.85).coerceIn(0.0, 1.0) * 255.0).toInt().toByte()
        packedBytes[META_FLAGS] = (FLAG_NATIVE_DSP_VALID or if (clockSynced) FLAG_SPEAKER_CLOCK_SYNCED else 0).toByte()
    }

    private fun runRadix2FftLocked() {
        var size = 2
        while (size <= FFT_SIZE) {
            val halfSize = size ushr 1
            val tableStep = FFT_SIZE / size
            var i = 0
            while (i < FFT_SIZE) {
                var k = 0
                var j = i
                while (j < i + halfSize) {
                    val l = j + halfSize
                    val wr = cosTable[k]
                    val wi = sinTable[k]
                    val tr = fftRe[l] * wr - fftIm[l] * wi
                    val ti = fftRe[l] * wi + fftIm[l] * wr
                    fftRe[l] = fftRe[j] - tr
                    fftIm[l] = fftIm[j] - ti
                    fftRe[j] += tr
                    fftIm[j] += ti
                    k += tableStep
                    j++
                }
                i += size
            }
            size = size shl 1
        }
    }

    /**
     * Computes [bandCount] logarithmically spaced spectrum bars (`20 Hz..20 kHz`,
     * normalized `0.0..1.0`) for real-time overlay behind the Equalizer curve.
     */
    // Reconstruct one channel at the audible playhead, so a panned or
    // phase-inverted kick is never cancelled by a mono FFT. Reuse the filter
    // bank and scratch space under computeLock, away from the playback thread.
    private fun appendDriverLocked(win: ReadWindow, sign: Float, out: MutableList<Double>) {
        val rate = sampleRateHz
        val stride = maxOf(1, rate / 44100)
        var frame = win.targetFrame - DSP_WINDOW.toLong() * stride
        for (i in dspSnap.indices) {
            var sum = 0f
            repeat(stride) {
                if (frame >= win.validOldestFrame) {
                    val slot = (frame and RING_MASK.toLong()).toInt()
                    sum += ringBuffer[slot] + sign * sideBuffer[slot]
                }
                frame++
            }
            dspSnap[i] = sum / stride
        }
        computeNativeNcsDspLocked(win.clockSynced, out, rate / stride)
    }

    fun readLogSpectrumBands(
        bandCount: Int = 48,
        stereo: Boolean = false,
        drivers: Boolean = false,
    ): List<Double> {
        val count = bandCount.coerceIn(16, 64)
        val length = count + (if (stereo) 5 else 0) + (if (drivers) 4 else 0)
        if (!appInForeground) return List(length) { 0.0 }
        lastConsumerReadMs = nowMs()
        if (!isAudioFlowing()) return List(length) { 0.0 }
        synchronized(computeLock) {
            val win = resolveSpeakerReadWindow()
            if (win.silentWarmup || win.totalWritten <= 0L) return List(length) { 0.0 }
            val fftEnd = min(win.totalWritten, win.targetFrame + (FFT_SIZE / 2).toLong())
            copyRingSlice(fftEnd, win.validOldestFrame, timeSnap)
            for (i in 0 until FFT_SIZE) {
                val rev = bitRev[i]
                fftRe[rev] = timeSnap[i] * blackmanWindow[i]
                fftIm[rev] = 0f
            }
            runRadix2FftLocked()

            val sr = sampleRateHz.toDouble().coerceIn(8000.0, 192000.0)
            val binHz = sr / FFT_SIZE.toDouble()
            val minLog = 1.3010299956639813 // log10(20)
            val maxLog = 4.301029995663981  // log10(20000)
            val out = ArrayList<Double>(length)
            for (b in 0 until count) {
                val f0 = 10.0.pow(minLog + (maxLog - minLog) * (b.toDouble() / count))
                val f1 = 10.0.pow(minLog + (maxLog - minLog) * ((b + 1).toDouble() / count))
                val binStart = (f0 / binHz).toInt().coerceIn(1, FFT_BINS - 1)
                val binEnd = (f1 / binHz).toInt().coerceIn(binStart, FFT_BINS - 1)
                var maxMag = 0.0
                for (bin in binStart..binEnd) {
                    val mag = hypot(fftRe[bin].toDouble(), fftIm[bin].toDouble()) * INV_FFT_SIZE
                    if (mag > maxMag) maxMag = mag
                }
                val db = if (maxMag > 1e-10) 20.0 * (ln(maxMag) / LN10) else -120.0
                val norm = ((db - MIN_DECIBELS) / (MAX_DECIBELS - MIN_DECIBELS)).coerceIn(0.0, 1.0)
                out.add(norm)
            }
            if (stereo) {
                // Append RMS L/R, sample peaks L/R and the active PCM rate. Never
                // allocate or run log/sqrt on the real-time producer thread.
                val first = maxOf(win.validOldestFrame, win.targetFrame - sampleRateHz / 25)
                var l2 = 0.0
                var r2 = 0.0
                var peakL = 0.0
                var peakR = 0.0
                for (frame in first until win.targetFrame) {
                    val slot = (frame and RING_MASK.toLong()).toInt()
                    val l = (ringBuffer[slot] + sideBuffer[slot]).toDouble()
                    val r = (ringBuffer[slot] - sideBuffer[slot]).toDouble()
                    l2 += l * l
                    r2 += r * r
                    peakL = maxOf(peakL, kotlin.math.abs(l))
                    peakR = maxOf(peakR, kotlin.math.abs(r))
                }
                val n = maxOf(1L, win.targetFrame - first)
                out.add(kotlin.math.sqrt(l2 / n))
                out.add(kotlin.math.sqrt(r2 / n))
                out.add(peakL)
                out.add(peakR)
                out.add(sampleRateHz.toDouble())
            }
            if (drivers) {
                appendDriverLocked(win, 1f, out)
                appendDriverLocked(win, -1f, out)
            }
            return out
        }
    }
}
