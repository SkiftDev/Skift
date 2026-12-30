package com.skift.app.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.SoundPool
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.sin

/**
 * Low-latency native tactile UI sound engine for Skift's `Sounds` toggle and
 * icon-click interactions.
 *
 * Uses [SoundPool] routed through `USAGE_MEDIA` + `CONTENT_TYPE_SONIFICATION`
 * (with a properly-sized `MODE_STREAM` [AudioTrack] fallback during cold-start
 * load) without requesting AudioFocus so icon clicks play reliably even when
 * the phone is in Silent/Vibrate ringer mode and never interrupt music playback.
 */
class SkiftUiSoundPlayer(private val appContext: Context) {
    companion object {
        private const val TAG = "SkiftUiSound"
        private const val SAMPLE_RATE = 44100
        private const val TRAILING_SILENCE_MS = 35
        private const val CACHE_DIR_NAME = "skift_ui_sounds_v2"
        private val CUES = listOf("tap", "toggle_off", "enable")
    }

    private val executor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "skift-ui-sound").apply { isDaemon = true }
    }

    private val lock = Any()
    private val pcmCache = mutableMapOf<String, ShortArray>()
    private val soundIds = ConcurrentHashMap<String, Int>()
    private val loadedSoundIds = ConcurrentHashMap.newKeySet<Int>()

    @Volatile
    private var soundPool: SoundPool? = null

    @Volatile
    private var initialized = false

    @Volatile
    private var released = false

    fun preload() {
        if (released) return
        executor.execute {
            synchronized(lock) {
                if (!released && !initialized) {
                    initSoundPoolLocked()
                }
            }
        }
    }

    fun play(cue: String) {
        if (released) return
        executor.execute {
            synchronized(lock) {
                if (released) return@synchronized
                try {
                    if (!initialized) {
                        initSoundPoolLocked()
                    }
                    val key = when (cue) {
                        "enable", "toggle_off", "tap" -> cue
                        else -> "tap"
                    }
                    val pool = soundPool
                    val sid = soundIds[key]
                    if (pool != null && sid != null && loadedSoundIds.contains(sid)) {
                        val streamId = pool.play(sid, 1.0f, 1.0f, 1, 0, 1.0f)
                        if (streamId != 0) return@synchronized
                    }
                    // Cold-start or SoundPool fallback: play via MODE_STREAM AudioTrack
                    // sized >= getMinBufferSize so Android HALs never drop short clips.
                    val pcm = pcmCache.getOrPut(key) { synthesizePadded(key) }
                    playViaAudioTrack(pcm)
                } catch (e: Exception) {
                    Log.w(TAG, "UI sound play failed for cue=$cue", e)
                }
            }
        }
    }

    fun release() {
        released = true
        executor.execute {
            synchronized(lock) {
                try {
                    soundPool?.release()
                } catch (_: Exception) {}
                soundPool = null
                soundIds.clear()
                loadedSoundIds.clear()
                pcmCache.clear()
            }
            executor.shutdown()
        }
    }

    private fun initSoundPoolLocked() {
        initialized = true
        try {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val pool = SoundPool.Builder()
                .setMaxStreams(4)
                .setAudioAttributes(attrs)
                .build()
            pool.setOnLoadCompleteListener { _, sampleId, status ->
                if (status == 0) {
                    loadedSoundIds.add(sampleId)
                }
            }
            soundPool = pool

            val dir = File(appContext.cacheDir, CACHE_DIR_NAME)
            if (!dir.exists()) dir.mkdirs()

            for (cue in CUES) {
                val pcm = pcmCache.getOrPut(cue) { synthesizePadded(cue) }
                val wavFile = File(dir, "$cue.wav")
                writeWavFile(wavFile, pcm)
                val sid = pool.load(wavFile.absolutePath, 1)
                if (sid != 0) {
                    soundIds[cue] = sid
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "SoundPool init failed; will use AudioTrack fallback", e)
        }
    }

    private fun playViaAudioTrack(pcm: ShortArray) {
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val format = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(SAMPLE_RATE)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()
        val minBuf = AudioTrack.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(4096)
        val byteLen = pcm.size * 2
        val bufSize = max(minBuf, byteLen)
        val track = AudioTrack.Builder()
            .setAudioAttributes(attrs)
            .setAudioFormat(format)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setBufferSizeInBytes(bufSize)
            .build()
        if (track.state != AudioTrack.STATE_INITIALIZED) {
            track.release()
            return
        }
        try {
            track.play()
            track.write(pcm, 0, pcm.size)
            val padSamples = (bufSize / 2) - pcm.size
            if (padSamples > 0) {
                track.write(ShortArray(padSamples), 0, padSamples)
            }
            val durMs = ((pcm.size.toLong() * 1000L) / SAMPLE_RATE) + 30L
            Thread.sleep(durMs.coerceIn(40L, 220L))
            track.stop()
        } finally {
            track.release()
        }
    }

    private fun writeWavFile(file: File, pcm: ShortArray) {
        val dataBytes = pcm.size * 2
        val totalLen = 44 + dataBytes
        val buf = ByteBuffer.allocate(totalLen).order(ByteOrder.LITTLE_ENDIAN)
        buf.put("RIFF".toByteArray(Charsets.US_ASCII))
        buf.putInt(36 + dataBytes)
        buf.put("WAVE".toByteArray(Charsets.US_ASCII))
        buf.put("fmt ".toByteArray(Charsets.US_ASCII))
        buf.putInt(16) // PCM chunk size
        buf.putShort(1) // PCM format
        buf.putShort(1) // mono
        buf.putInt(SAMPLE_RATE)
        buf.putInt(SAMPLE_RATE * 2) // byte rate
        buf.putShort(2) // block align
        buf.putShort(16) // bits per sample
        buf.put("data".toByteArray(Charsets.US_ASCII))
        buf.putInt(dataBytes)
        for (sample in pcm) {
            buf.putShort(sample)
        }
        FileOutputStream(file).use { it.write(buf.array()) }
    }

    private fun synthesizePadded(cue: String): ShortArray {
        val core = when (cue) {
            "enable" -> synthesizeEnableChime()
            "toggle_off" -> synthesizeToggleOff()
            else -> synthesizeTap()
        }
        val padSamples = (SAMPLE_RATE * TRAILING_SILENCE_MS) / 1000
        return ShortArray(core.size + padSamples).also { dst ->
            core.copyInto(dst, 0, 0, core.size)
        }
    }

    /** Crisp 36ms tactile pop (upward resonant micro-chirp, studio click). */
    private fun synthesizeTap(): ShortArray {
        val samples = (SAMPLE_RATE * 0.036).toInt()
        val out = ShortArray(samples)
        var phase = 0.0
        for (i in 0 until samples) {
            val t = i.toDouble() / SAMPLE_RATE
            val freq = 820.0 + (380.0 * (i.toDouble() / samples))
            phase += 2.0 * PI * freq / SAMPLE_RATE
            val attack = if (i < 64) 0.5 * (1.0 - cos(PI * i / 64.0)) else 1.0
            val decay = exp(-t * 95.0)
            val wave = sin(phase) * 0.78 + sin(phase * 2.0) * 0.22
            val v = (wave * attack * decay * 0.72 * Short.MAX_VALUE).toInt()
            out[i] = v.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
        return out
    }

    /** Soft 30ms downward micro-click when switching a toggle OFF. */
    private fun synthesizeToggleOff(): ShortArray {
        val samples = (SAMPLE_RATE * 0.030).toInt()
        val out = ShortArray(samples)
        var phase = 0.0
        for (i in 0 until samples) {
            val t = i.toDouble() / SAMPLE_RATE
            val freq = 660.0 - (210.0 * (i.toDouble() / samples))
            phase += 2.0 * PI * freq / SAMPLE_RATE
            val attack = if (i < 64) 0.5 * (1.0 - cos(PI * i / 64.0)) else 1.0
            val decay = exp(-t * 115.0)
            val v = (sin(phase) * attack * decay * 0.58 * Short.MAX_VALUE).toInt()
            out[i] = v.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
        return out
    }

    /** Clean 130ms two-note ascending studio chime (E5 -> B5) when enabling Sounds. */
    private fun synthesizeEnableChime(): ShortArray {
        val samples = (SAMPLE_RATE * 0.130).toInt()
        val split = (SAMPLE_RATE * 0.046).toInt()
        val out = ShortArray(samples)
        for (i in 0 until samples) {
            val t = i.toDouble() / SAMPLE_RATE
            val a1 = if (i < 96) 0.5 * (1.0 - cos(PI * i / 96.0)) else 1.0
            val d1 = exp(-t * 30.0)
            val n1 = (sin(2.0 * PI * 659.25 * t) * 0.78 +
                sin(2.0 * PI * 1318.5 * t) * 0.22) * a1 * d1

            var n2 = 0.0
            if (i >= split) {
                val i2 = i - split
                val t2 = i2.toDouble() / SAMPLE_RATE
                val a2 = if (i2 < 96) 0.5 * (1.0 - cos(PI * i2 / 96.0)) else 1.0
                val d2 = exp(-t2 * 26.0)
                n2 = (sin(2.0 * PI * 987.77 * t2) * 0.82 +
                    sin(2.0 * PI * 1975.53 * t2) * 0.18) * a2 * d2
            }

            val tailSamples = 260
            val tail = if (i > samples - tailSamples) {
                (samples - i).toDouble() / tailSamples
            } else {
                1.0
            }

            val mixed = (n1 * 0.52 + n2 * 0.62) * tail
            val v = (mixed * Short.MAX_VALUE).toInt()
            out[i] = v.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
        return out
    }
}
