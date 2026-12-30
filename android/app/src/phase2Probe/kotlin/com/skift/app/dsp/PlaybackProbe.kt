package com.skift.app.dsp

import android.app.Instrumentation
import android.os.Bundle
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.exoplayer.audio.AudioSink
import com.ryanheise.audioservice.AudioService
import com.ryanheise.just_audio.AudioPlayer
import com.ryanheise.just_audio.MainMethodCallHandler
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.IBinder
import com.ryanheise.audioservice.AudioServicePlugin
import com.ryanheise.just_audio.JustAudioPlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.reflect.Proxy
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Runs only in the isolated -Pphase2Probe package. Never uses the user's library. */
class PlaybackProbe : Instrumentation() {
    override fun onCreate(arguments: Bundle?) { super.onCreate(arguments); start() }
    override fun onStart() {
        val report = Bundle()
        try {
            report.putString("staging", staging())
            report.putString("lifecycle", lifecycle())
            finish(-1,report)
        } catch (e: Throwable) {
            report.putString("failure", e.stackTraceToString())
            finish(0,report)
        }
    }

    private fun staging(): String {
        var previous: ByteBuffer? = null
        var pts = 0L
        var calls = 0
        var ended = false
        var precision = true
        var encoding = 0
        val frames = 10003
        val output = ByteBuffer.allocate(frames*8).order(ByteOrder.nativeOrder())
        val sink = Proxy.newProxyInstance(AudioSink::class.java.classLoader, arrayOf(AudioSink::class.java)) { _, method, args ->
            when(method.name) {
                "configure" -> { encoding = (args[0] as Format).pcmEncoding; null }
                "getFormatSupport" -> if (precision) AudioSink.SINK_FORMAT_SUPPORTED_DIRECTLY else AudioSink.SINK_FORMAT_UNSUPPORTED
                "handleBuffer" -> {
                    val b = args[0] as ByteBuffer
                    if (previous != null) check(previous === b && pts == args[1])
                    pts = args[1] as Long
                    repeat(minOf(7,b.remaining())) { output.put(b.get()) }
                    previous = if (b.hasRemaining()) b else null
                    calls++
                    !b.hasRemaining()
                }
                "playToEndOfStream" -> { ended = true; null }
                "isEnded" -> ended
                else -> null
            }
        } as AudioSink
        val p = SkiftDspAudioProcessor("stage")
        val dsp = DspAudioSink(sink,p)
        val fmt = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_RAW).setSampleRate(48000)
            .setChannelCount(2).setPcmEncoding(C.ENCODING_PCM_24BIT).build()
        dsp.configure(fmt,0,null)
        check(encoding == C.ENCODING_PCM_FLOAT)
        val input = ByteBuffer.allocateDirect(6*frames)
        repeat(frames*2) { input.put(1).put(0).put(0) }
        input.flip()
        while (!dsp.handleBuffer(input,1000000,1)) check(calls<20000)
        while (!dsp.isEnded) { dsp.playToEndOfStream(); check(calls<20000) }
        check(output.position()==8*frames && p.renderedFrames==frames.toLong()+p.latencyFrames)
        check(output.getFloat(8*2000)==1f/8388608 && output.getFloat(8*frames-4)==1f/8388608)
        check(output.getFloat(0)<output.getFloat(8*2000))
        check(p.curve(256)?.all { kotlin.math.abs(it)<1e-8 } == true)
        dsp.handleDiscontinuity()
        dsp.flush()
        dsp.reset()
        precision=false
        dsp.configure(fmt,0,null)
        check(encoding==C.ENCODING_PCM_16BIT)
        p.releaseNative()
        return "$frames frames, $calls partial writes, float LSB, fade, EOS and PCM16 fallback passed"
    }

    private fun lifecycle(): String {
        val ctx = targetContext.applicationContext
        lateinit var engine: FlutterEngine
        val key=AudioServicePlugin.getFlutterEngineId()
        val bound=CountDownLatch(1)
        val connection=object: ServiceConnection {
            override fun onServiceConnected(name: ComponentName, service: IBinder) { bound.countDown() }
            override fun onServiceDisconnected(name: ComponentName) {}
        }
        fun attach(): MainMethodCallHandler {
            val plugin=JustAudioPlugin()
            engine.plugins.add(plugin)
            val field=plugin.javaClass.getDeclaredField("methodCallHandler").also { it.isAccessible=true }
            return field.get(plugin) as MainMethodCallHandler
        }
        runOnMainSync {
            // Cache an engine without starting the user's Dart entrypoint.
            engine=FlutterEngine(ctx,null,false)
            FlutterEngineCache.getInstance().put(key,engine)
            val intent=Intent("android.media.browse.MediaBrowserService").setClass(ctx,AudioService::class.java)
            check(ctx.bindService(intent,connection,Context.BIND_AUTO_CREATE))
        }
        check(bound.await(10,TimeUnit.SECONDS))
        fun player(handler: MainMethodCallHandler,id: String): AudioPlayer {
            val result = object : MethodChannel.Result {
                override fun success(o: Any?) {}
                override fun error(code: String, message: String?, details: Any?) = error("$code $message")
                override fun notImplemented() = error("unsupported")
            }
            handler.onMethodCall(MethodCall("init",mapOf("id" to id)),result)
            val field = handler.javaClass.getDeclaredField("players").also { it.isAccessible=true }
            val player = (field.get(handler) as Map<*,*>)[id] as AudioPlayer
            if (id=="first" || id=="other") {
                player.onMethodCall(MethodCall("load",mapOf("audioSource" to mapOf(
                    "type" to "silence","id" to "silent","duration" to 20000000L))),result)
                player.onMethodCall(MethodCall("play",null),result)
            }
            return player
        }
        fun waitFor(condition: ()->Boolean) {
            val end = SystemClock.elapsedRealtime()+6000
            while (!condition()) { check(SystemClock.elapsedRealtime()<end); Thread.sleep(30) }
        }
        lateinit var first: AudioPlayer
        lateinit var handler: MainMethodCallHandler
        runOnMainSync {
            handler=attach()
            first=player(handler,"first")
            player(handler,"other")
        }
        val p=SkiftDspEngine.processor("first")
        val other=SkiftDspEngine.processor("other")
        waitFor { p.renderedFrames>48000 && other.renderedFrames>48000 }
        val before=p.renderedFrames
        val otherBefore=other.renderedFrames
        runOnMainSync {
            engine.plugins.remove(JustAudioPlugin::class.java)
            val presets=checkNotNull(SkiftDspEngine.presets)
            val raw=mapOf("bassGainDb" to 4.5,"limiterEnabled" to true,"smoothGains" to true)
            val rules=mapOf("global" to mapOf("bassGainDb" to 1.0),
                "bluetooth" to mapOf("bassGainDb" to 2.0),
                "bt:abc" to mapOf("bassGainDb" to 3.0), "song:probe" to raw)
            presets.update(mapOf("masterBypass" to false))
            presets.control("replace",mapOf("rules" to rules,"resume" to true))
            check(PresetStore(ctx).read()==PresetStore.decode(rules))
            presets.route(PlaybackRoute.forOutput("bluetooth","Probe","ABC"))
            check(presets.session.key=="bt:abc")
            presets.route(PlaybackRoute.forOutput("bluetooth","Probe"))
            check(presets.session.key=="bt:abc")
            presets.control("edit",mapOf("bassGainDb" to -3.0))
            SkiftDspEngine.onPresetTrack("probe")
            check(presets.session.effective?.get("bassGainDb")==-3.0)
            presets.control("resume",emptyMap<Any,Any>())
            check(presets.session.key=="song:probe")
        }
        waitFor { p.renderedFrames>before+24000 && other.renderedFrames>otherBefore+24000 &&
            p.acceptedRevision>0 && p.acceptedRevision==other.acceptedRevision &&
            (p.curve(256)?.first() ?: 0.0)>4 && (other.curve(256)?.first() ?: 0.0)>4 }
        val detached=p.renderedFrames
        var same=false
        runOnMainSync {
            handler=attach()
            same=player(handler,"rebound")===first
        }
        check(same && SkiftDspEngine.processor("first")===p)
        val bass=checkNotNull(p.curve(256)).first()
        check(bass==checkNotNull(other.curve(256)).first())
        waitFor { p.renderedFrames>detached+24000 }
        val after=p.renderedFrames
        runOnMainSync {
            engine.plugins.remove(JustAudioPlugin::class.java)
            SkiftDspEngine.presets?.control("replace",mapOf("rules" to emptyMap<String,Any>()))
            ctx.unbindService(connection)
            FlutterEngineCache.getInstance().remove(key)
            engine.destroy()
        }
        waitFor { runCatching { SkiftDspEngine.processor("first") }.isFailure }
        return "AudioService + Flutter plugin, same player and DSP, frames $before -> $detached -> $after, both live players at $bass dB, revision ${p.acceptedRevision}"
    }
}
