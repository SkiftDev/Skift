package com.skift.app.dsp

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.audio.AudioOffloadSupport
import androidx.media3.exoplayer.audio.AudioSink
import com.skift.app.audio.bitperfect.BitPerfectSettings
import com.skift.app.audio.bitperfect.DitherMode
import com.skift.app.visualizer.SkiftAudioFftTap
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicBoolean

@OptIn(UnstableApi::class)
open class SkiftDspAudioProcessor(val playerId: String) : BaseAudioProcessor() {
    private val rendering = AtomicBoolean()
    private val clear = AtomicBoolean()
    private val closing = AtomicBoolean()
    private val analysis = PlaybackAnalysisTap()
    private val mixShelf = MixShelf()
    internal fun setMixBass(cut: Float) = mixShelf.setCut(cut)
    @Volatile private var handle = 0L
    @Volatile private var spatial: NativeSpatialDsp? = null
    @Volatile internal var configuredRate = 48000
    @Volatile internal var queuedFrames = 0
    @Volatile internal var latencyFrames = 0
    @Volatile internal var renderedFrames = 0L
    @Volatile internal var acceptedRevision = 0L
    @Volatile private var ditherEnabled = true
    @Volatile private var settings = SkiftDspEngine.settings
    internal val dvcActive get() = settings.packed[4] != 0.0
    internal val dvcMode get() = when {
        !dvcActive -> "off"
        settings.paired -> "dp_paired"
        else -> "software"
    }
    internal val dvcMasterDb get() = if (dvcActive) settings.packed[9] / 100.0 else 0.0
    private fun forSession(value: SoundLabSettings): SoundLabSettings {
        val (paired, level) = DvcController.sessionState(playerId)
        return SoundLabSettings(value.raw, value.p, paired, level)
    }
    private var revision = 1L
    private var formatGeneration = 0L
    @Volatile internal var playing = false
    @Volatile internal var trackVolume = 1f
    @Volatile private var lastRenderNs = 0L

    // A paused or preloaded deck can retain its final meter bin indefinitely.
    // Keep both decks live during an audible crossfade.
    internal fun noteRender(nowNs: Long = System.nanoTime()) {
        lastRenderNs = nowNs
    }

    internal fun hasLiveMeter(nowNs: Long = System.nanoTime()): Boolean {
        val last = lastRenderNs
        return playing && trackVolume > 0f && last != 0L && nowNs - last <= 400_000_000L
    }
    private var trim = 0
    private var fed = false
    private var format = 0
    private var channels = 0
    private var out = 0
    private var inputBytes = 0
    private var outputBytes = 0
    private var force16 = false
    private var trace = false
    private fun logPlan(action: String) {
        if (!trace) return
        val a = settings.packed
        android.util.Log.d("SkiftGain", "$action id=$playerId rate=$configuredRate in=$format out=$out " +
            "seq=$acceptedRevision rev=$revision rawMaster=${settings.raw["masterVolumeDb"]} " +
            "bypass=${a[0]} dvc=${a[4]} sw=${a[6]} preMb=${a[7]} reserveMb=${a[8]} " +
            "masterMb=${a[9]} level=${settings.level} postDb=${a[72]} rgMb=${a[10]} autoMb=${a[11]} bass=${a[14]} treble=${a[17]} " +
            "lim=${a[35]} threshold=${a[37]} eq=${a.slice(73 until 73+a[68].toInt())}")
    }

    @Synchronized internal fun reportGain(generation: Long): Boolean {
        if (closing.get() || generation != formatGeneration || handle == 0L) return false
        NativeSoundLab.gainTrace(handle)?.let { t ->
            android.util.Log.d("SkiftGain", "render id=$playerId rev=${t[0]} n=${t[1]} " +
                "preGain=${t[2]} master=${t[3]} lim=${t[4]} input=${t[5]} eq=${t[6]} " +
                "preLim=${t[7]} postLim=${t[8]} pcmIn=${t[9]} over=${t[10]} queued=$queuedFrames")
        }
        return true
    }

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        configuredRate = inputAudioFormat.sampleRate
        format = when(inputAudioFormat.encoding) {
            C.ENCODING_PCM_8BIT -> 1
            C.ENCODING_PCM_16BIT -> 2
            C.ENCODING_PCM_16BIT_BIG_ENDIAN -> -2
            C.ENCODING_PCM_24BIT -> 3
            C.ENCODING_PCM_24BIT_BIG_ENDIAN -> -3
            C.ENCODING_PCM_32BIT -> 4
            C.ENCODING_PCM_32BIT_BIG_ENDIAN -> -4
            C.ENCODING_PCM_FLOAT -> 5
            else -> throw AudioProcessor.UnhandledAudioFormatException(inputAudioFormat)
        }
        channels = inputAudioFormat.channelCount
        if (configuredRate !in 8000..384000 || channels !in 1..32)
            throw AudioProcessor.UnhandledAudioFormatException(inputAudioFormat)
        inputBytes = inputAudioFormat.bytesPerFrame
        out = if(force16) 2 else 5
        outputBytes = if(out == 2) 4 else 8
        return AudioProcessor.AudioFormat(configuredRate, 2, if(out==2) C.ENCODING_PCM_16BIT else C.ENCODING_PCM_FLOAT)
    }

    // Configuration/control only. No monitor is acquired by queueInput.
    @Synchronized internal open fun prepare(f: Format, map: IntArray?, fallback16: Boolean): Format {
        force16 = fallback16
        val output = configure(AudioProcessor.AudioFormat(f.sampleRate, f.channelCount, f.pcmEncoding))
        require(map == null || (map.isNotEmpty() && map.all { it in 0 until channels }))
        trace = android.util.Log.isLoggable("SkiftGain", android.util.Log.DEBUG)
        DvcController.open(playerId, settings.raw["dvcEnabled"] != false && !settings.p.isBypassed)
        settings = forSession(settings)
        val next = NativeSoundLab.create(configuredRate, settings.packed, map, trace)
        check(next != 0L) { "Invalid Sound Lab configuration" }
        val old = handle
        handle = next
        formatGeneration++
        lastRenderNs = 0L
        revision = 1
        logPlan("create")
        if (trace) SkiftDspEngine.watchGain(this, formatGeneration)
        latencyFrames = NativeSoundLab.latency(next)
        spatial?.configure(configuredRate, channels)
        if (old!=0L) NativeSoundLab.destroy(old)
        flush()
        replaceOutputBuffer(4096 * 8).limit(0)
        analysis.start()
        return f.buildUpon().setChannelCount(2).setPcmEncoding(output.encoding).build()
    }

    @Synchronized internal fun submit(value: SoundLabSettings, version: Long): Boolean {
        if (closing.get() || version < acceptedRevision) return true
        val next = forSession(value)
        if (handle != 0L) {
            val rc = NativeSoundLab.update(handle,next.packed,++revision)
            when (rc) {
                1 -> return false // Pool saturated during a fade. Retry the latest edit.
                0 -> Unit
                else -> {
                    android.util.Log.w("SkiftDVC", "NativeSoundLab.update rejected rc=$rc masterMb=${next.packed[9]} dvc=${next.packed[4]}")
                    return true
                }
            }
        }
        settings = next
        ditherEnabled = value.raw["ditherEnabled"] != false && !value.p.isBypassed
        acceptedRevision = version
        logPlan("submit")
        return true
    }

    @Synchronized internal fun meter(): Int =
        if(handle==0L || !hasLiveMeter()) 0 else NativeSoundLab.meter(handle,queuedFrames + latencyFrames)

    @Synchronized internal fun curve(points: Int): DoubleArray? =
        if(handle==0L) null else NativeSoundLab.curve(handle,points)

    // Only the control executor builds response arrays. The render thread
    // never waits for a graph, and a steady curve crosses the channel once.
    @Synchronized internal fun fillLabFrame(frame: MutableMap<String,Any>, previous: String?): Boolean {
        if (handle==0L || closing.get()) return false
        val paused = !hasLiveMeter()
        val version=if (paused) "p$acceptedRevision" else "r${NativeSoundLab.curveVersion(handle)}"
        val token="${System.identityHashCode(this)}:$formatGeneration:$version"
        frame["output"]=if(out==5) "Float32" else "PCM16"
        frame["input"]=if(format==5) "Float32" else "PCM${kotlin.math.abs(format)*8}"
        frame["preview"]=paused
        if(previous!=token) {
            val response=if(paused) NativeSoundLab.labResponse(0L,configuredRate,settings.packed)
                else NativeSoundLab.labResponse(handle,configuredRate,null)
            if(response!=null) {
                frame["response"]=response
                frame["token"]=token
            }
        }
        return true
    }

    internal fun acquire() = !closing.get() && rendering.compareAndSet(false,true)
    internal fun relinquish() { rendering.set(false) }
    internal fun requestClear() { clear.set(true) }

    private fun clearStream() {
        lastRenderNs = 0L
        mixShelf.reset()
        analysis.reset()
        if (handle!=0L) NativeSoundLab.reset(handle)
        spatial?.reset()
        trim = latencyFrames
        fed = false
        queuedFrames = 0
    }

    override fun onFlush() {
        if (acquire()) {
            try { clear.set(false); clearStream() } finally { relinquish() }
        } else requestClear()
    }
    override fun onReset() { requestClear() }

    private fun produce(input: ByteBuffer?, frames: Int) {
        val buffer = replaceOutputBuffer(frames * outputBytes)
        val dither = when {
            out!=2 || !ditherEnabled -> 0
            BitPerfectSettings.ditherMode.value == DitherMode.TPDF -> 1
            else -> 2
        }
        check(NativeSoundLab.process(handle,input,input?.position() ?: 0,format,channels,
            buffer,out,frames,dither,spatial?.pointer ?: 0L))
        val skip = minOf(trim,frames)
        trim -= skip
        buffer.limit(frames*outputBytes)
        buffer.position(skip*outputBytes)
        mixShelf.process(buffer, configuredRate, out == 5)
        if (input!=null) input.position(input.position()+frames*inputBytes)
        renderedFrames += frames
        analysis.offer(buffer,configuredRate,outputAudioFormat.encoding)
        if (SkiftAudioFftTap.shouldCaptureAudio()) {
            val pos = buffer.position()
            SkiftAudioFftTap.pushEncodedPcm(buffer,outputAudioFormat.encoding,2,configuredRate)
            buffer.position(pos)
        }
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        if (clear.getAndSet(false)) clearStream()
        val frames = minOf(1024,inputBuffer.remaining()/inputBytes)
        require(frames>0 && inputBuffer.isDirect)
        produce(inputBuffer,frames)
        noteRender()
        if (playing && trackVolume > 0f) SkiftDspEngine.onProcessorAudioFlow(this)
        fed=true
    }

    override fun onQueueEndOfStream() {
        if (fed && latencyFrames > 0) produce(null, latencyFrames)
        fed = false
    }

    @Synchronized internal fun tail(output: ByteBuffer, frames: Int): Boolean {
        if (!acquire()) return false
        try {
            val h=handle
            return h!=0L && !clear.get() && NativeSoundLab.process(h,null,0,format,channels,output,2,frames,1,0)
        } finally { relinquish() }
    }

    @Synchronized internal fun syncSpatialParams(p: SkiftDspParams, hw: Boolean, path: String?) {
        if (closing.get()) return
        val active = !p.isBypassed && (p.spatialAudioService!="off" || p.dolbyOptiView)
        if (active && spatial==null) {
            spatial = NativeSpatialDsp.create(configuredRate)?.also { it.configure(configuredRate,channels.coerceAtLeast(2)) }
        }
        spatial?.apply {
            setBypass(p.isBypassed)
            setHardwareAtmosActive(hw)
            setServiceId(p.spatialAudioService)
            setOptiView(p.dolbyOptiView)
            if (path!=null && p.spatialAudioService=="dirac_live") loadFirWav(path)
        }
    }
    @Synchronized internal fun loadFirWav(path: String): Boolean {
        if (closing.get()) return false
        if (spatial==null) spatial=NativeSpatialDsp.create(configuredRate)
        return spatial?.loadFirWav(path) ?: false
    }
    @Synchronized internal fun clearFirWav() { spatial?.clearFirWav() }
    @Synchronized internal fun setHardwareAtmosActive(active: Boolean) { spatial?.setHardwareAtmosActive(active) }
    @Synchronized internal fun setHeadPose(yaw: Float,pitch: Float) { spatial?.setHeadPose(yaw,pitch) }
    @Synchronized internal fun getNativeSpatialTelemetry() = spatial?.getTelemetry() ?: emptyMap<String,Any>()

    @Synchronized internal fun releaseNative() {
        closing.set(true)
        analysis.stop()
        if (!rendering.compareAndSet(false,true)) {
            SkiftDspEngine.retryRelease(this)
            return
        }
        if (handle!=0L) NativeSoundLab.destroy(handle)
        handle=0L
        spatial?.close()
        spatial=null
    }
}

@OptIn(UnstableApi::class)
internal class DspAudioSink(
    private val normal: AudioSink,
    internal val processor: SkiftDspAudioProcessor
) : AudioSink by normal {
    private var staging: ByteBuffer? = null
    private var stagePts = 0L
    private var origin = C.TIME_UNSET
    private var written = 0L
    private var eos = false
    private var bytes = 4
    private var inputFrameBytes = 0
    private var inputFrames = 0L
    private var retry: ByteBuffer? = null
    private var pendingFormat: Format? = null
    private var pendingSize = 0
    private var pendingChannels: IntArray? = null

    override fun getFormatOffloadSupport(format: Format) = AudioOffloadSupport.DEFAULT_UNSUPPORTED
    override fun setOffloadMode(offloadMode: Int) = Unit
    override fun supportsFormat(format: Format) = getFormatSupport(format)!=AudioSink.SINK_FORMAT_UNSUPPORTED
    override fun getFormatSupport(format: Format): Int {
        if(format.sampleMimeType!=MimeTypes.AUDIO_RAW) return AudioSink.SINK_FORMAT_UNSUPPORTED
        return when(format.pcmEncoding) {
            C.ENCODING_PCM_FLOAT, C.ENCODING_PCM_32BIT, C.ENCODING_PCM_24BIT,
            C.ENCODING_PCM_16BIT, C.ENCODING_PCM_8BIT, C.ENCODING_PCM_16BIT_BIG_ENDIAN,
            C.ENCODING_PCM_24BIT_BIG_ENDIAN, C.ENCODING_PCM_32BIT_BIG_ENDIAN ->
                AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY
            else -> normal.getFormatSupport(format)
        }
    }

    override fun configure(inputFormat: Format, specifiedBufferSize: Int, outputChannels: IntArray?) {
        if (origin != C.TIME_UNSET && (!eos || staging != null)) {
            // Media3 can switch gapless formats without an explicit EOS.
            // Finish the old format before replacing its native delay line.
            pendingFormat = inputFormat
            pendingSize = specifiedBufferSize
            pendingChannels = outputChannels?.clone()
            return
        }
        configureNow(inputFormat,specifiedBufferSize,outputChannels)
    }
    private fun configureNow(inputFormat: Format, specifiedBufferSize: Int, outputChannels: IntArray?) {
        pendingFormat = null
        pendingChannels = null
        SkiftDspEngine.cancelPauseTail(false)
        val floatFormat=inputFormat.buildUpon().setChannelCount(2).setPcmEncoding(C.ENCODING_PCM_FLOAT).build()
        val fallback=normal.getFormatSupport(floatFormat)!=AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY
        val rendered=processor.prepare(inputFormat,outputChannels,fallback)
        inputFrameBytes=AudioProcessor.AudioFormat(inputFormat.sampleRate,inputFormat.channelCount,inputFormat.pcmEncoding).bytesPerFrame
        bytes=if(rendered.pcmEncoding==C.ENCODING_PCM_FLOAT) 8 else 4
        // Mapping is already applied. Media3 handles gapless trim exactly once.
        normal.configure(rendered,specifiedBufferSize,null)
        clearPending()
    }
    private fun clearPending() {
        staging=null
        retry=null
        origin=C.TIME_UNSET
        inputFrames=0
        written=0
        eos=false
    }
    private fun stage() {
        val out=processor.output
        if (!out.hasRemaining()) return
        stagePts=origin+written*1_000_000L/processor.configuredRate
        written+=out.remaining()/bytes
        staging=out
    }
    private fun drain(): Boolean {
        val out=staging ?: return true
        if (!normal.handleBuffer(out,stagePts,1)) return false
        staging=null
        return true
    }
    override fun handleBuffer(buffer: ByteBuffer,presentationTimeUs: Long,encodedAccessUnitCount: Int): Boolean {
        if (!drain()) return false
        val next=pendingFormat
        if (next!=null) {
            if (!finishStream()) return false
            configureNow(next,pendingSize,pendingChannels)
        }
        if (eos) {
            normal.flush()
            clearPending()
            processor.flush()
            if (processor.playing) normal.play()
        }
        if (origin==C.TIME_UNSET) origin=presentationTimeUs
        if (retry!==buffer) {
            val expected=origin+inputFrames*1_000_000L/processor.configuredRate
            if (presentationTimeUs!=C.TIME_UNSET && kotlin.math.abs(presentationTimeUs-expected)>200000L) {
                handleDiscontinuity()
                origin=presentationTimeUs
            }
            retry=buffer
        }
        require(inputFrameBytes>0 && buffer.remaining()%inputFrameBytes==0)
        while (buffer.hasRemaining()) {
            if(!processor.acquire()) return false
            val start=buffer.position()
            try {
                processor.queueInput(buffer)
                inputFrames+=(buffer.position()-start)/inputFrameBytes
                stage()
            } finally { processor.relinquish() }
            if(!drain()) return false
        }
        retry=null
        return true
    }
    private fun finishStream(): Boolean {
        if(!drain()) return false
        if(!eos && origin!=C.TIME_UNSET) {
            if(!processor.acquire()) return false
            try { processor.queueEndOfStream(); stage(); eos=true } finally { processor.relinquish() }
            if(!drain()) return false
        }
        return true
    }
    override fun playToEndOfStream() {
        if (finishStream()) normal.playToEndOfStream()
    }
    override fun getCurrentPositionUs(sourceEnded: Boolean): Long {
        val now=normal.getCurrentPositionUs(sourceEnded)
        if (now!=AudioSink.CURRENT_POSITION_NOT_SET && origin!=C.TIME_UNSET) {
            val lagUs=(origin+written*1_000_000L/processor.configuredRate-now).coerceIn(0,3_900_000L)
            processor.queuedFrames=(lagUs*processor.configuredRate/1_000_000L).toInt()
        }
        return now
    }
    override fun hasPendingData() = staging!=null || normal.hasPendingData()
    override fun isEnded() = staging==null && (eos || origin==C.TIME_UNSET) && normal.isEnded()
    override fun play() {
        normal.play()
        processor.playing = true
    }
    override fun pause() {
        processor.playing = false
        normal.pause()
    }
    override fun setVolume(volume: Float) {
        processor.trackVolume = volume
        if (android.util.Log.isLoggable("SkiftGain", android.util.Log.DEBUG))
            android.util.Log.d("SkiftGain", "track id=${processor.playerId} volume=$volume")
        normal.setVolume(volume)
    }
    override fun setAudioSessionId(audioSessionId: Int) {
        normal.setAudioSessionId(audioSessionId)
        if (audioSessionId > 0) {
            SkiftDspEngine.onAudioSessionIdChanged(processor.playerId, audioSessionId)
        }
    }
    override fun flush() { normal.flush(); clearPending(); processor.flush() }
    override fun reset() {
        processor.playing = false
        normal.reset()
        pendingFormat=null
        pendingChannels=null
        clearPending()
        processor.reset()
    }
    override fun handleDiscontinuity() {
        if(staging!=null) normal.flush()
        normal.handleDiscontinuity()
        clearPending()
        processor.flush()
    }
}
