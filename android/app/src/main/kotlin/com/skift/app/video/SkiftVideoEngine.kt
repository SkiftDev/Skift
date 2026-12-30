package com.skift.app.video

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import com.metrolist.innertubex.extraction.StreamResolveException
import com.skift.app.ytmusic.SkiftInnerTubeXBridge
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.abs

/**
 * Native video-only ExoPlayer engine rendered into a Flutter GPU surface
 * texture and locked to the main audio clock via smooth playback-rate nudging
 * and adaptive lead-seeks.
 *
 * Audio stays untouched in the primary audio pipeline; this decoder disables
 * audio tracks completely, streams progressive googlevideo URLs through
 * [ChunkedVideoDataSource] (1 MiB bounded Range chunks) or [HlsMediaSource],
 * and uses low-latency buffer thresholds (500 ms start / 1000 ms rebuffer).
 */
@UnstableApi
object SkiftVideoEngine {
    private const val TAG = "SkiftVideoEngine"
    private const val METHOD_CHANNEL = "com.skift.app/native_video_engine"
    private const val EVENT_CHANNEL = "com.skift.app/native_video_engine/events"

    private const val SEEK_DRIFT_MS = 280L
    private const val IGNORE_DRIFT_MS = 25L
    private const val SYNC_EVERY_MS = 180L
    private const val SEEK_COOLDOWN_MS = 900L
    private const val RELEASE_GRACE_MS = 4_000L
    private const val CHUNK_BYTES = 1024L * 1024L
    private const val STREAM_TTL_MS = 60L * 60L * 1000L
    private const val AUTO_HEIGHT = 1080
    private const val MAX_REFUSED_CLIENTS = 3
    private val REFUSAL_CODES = setOf(403, 404, 410)

    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private var appContext: Context? = null
    private var textureRegistry: TextureRegistry? = null
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null

    private var surfaceProducer: TextureRegistry.SurfaceProducer? = null
    private var player: ExoPlayer? = null

    private var loadedId: String? = null
    private var loadedCap: Int = AUTO_HEIGHT
    private var loadedProfile: String? = null
    private var loadedMimeType: String = ""
    private var loadedIsHls: Boolean = false
    private var loadedHeights: List<Int> = emptyList()
    private var activeWidth: Int = 0
    private var activeHeight: Int = 0
    private var aspectRatio: Float = 16f / 9f
    private var firstFrameRendered: Boolean = false
    private var isBuffering: Boolean = false
    private var isReady: Boolean = false
    private var isForeground: Boolean = true
    private var lastError: String? = null

    private var anchorAudioPosMs: Long = 0L
    private var anchorElapsedMs: Long = 0L
    private var audioPlaying: Boolean = false
    private var audioSpeed: Float = 1f

    private var lastSeekAt: Long = 0L
    private var seekStartedAt: Long = 0L
    private var seekLeadMs: Long = 180L

    private var loadJob: Job? = null
    private var syncJob: Job? = null
    private var releaseJob: Job? = null

    private data class CachedStream(
        val stream: SkiftInnerTubeXBridge.VideoStream,
        val askedCap: Int,
        val cachedAtMs: Long,
    )

    private val streamCache = LinkedHashMap<String, CachedStream>()
    private val ageGated = HashSet<String>()
    private val refused = HashMap<String, MutableSet<String>>()
    private val stepDown = HashSet<String>()

    private val playerListener = object : Player.Listener {
        override fun onRenderedFirstFrame() {
            firstFrameRendered = true
            isReady = true
            isBuffering = player?.playbackState == Player.STATE_BUFFERING
            emitState()
        }

        override fun onVideoSizeChanged(videoSize: VideoSize) {
            val w = (videoSize.width * videoSize.pixelWidthHeightRatio).toInt()
            val h = videoSize.height
            if (w > 0 && h > 0) {
                activeWidth = w
                activeHeight = h
                aspectRatio = w.toFloat() / h.toFloat()
                surfaceProducer?.setSize(w, h)
                emitState()
            }
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            if (playbackState == Player.STATE_READY) {
                if (seekStartedAt > 0L) {
                    val took = System.currentTimeMillis() - seekStartedAt
                    seekLeadMs = ((seekLeadMs + took) / 2L).coerceIn(0L, 500L)
                    seekStartedAt = 0L
                }
                isReady = true
                isBuffering = false
                emitState()
            } else if (playbackState == Player.STATE_BUFFERING) {
                isBuffering = true
                emitState()
            }
        }

        override fun onPlayerError(error: PlaybackException) {
            val id = loadedId ?: return
            Log.w(TAG, "Video playback error for $id at ${loadedCap}p: ${error.errorCodeName}", error)
            streamCache.remove(id)

            val profile = loadedProfile
            if (profile != null && isRefusal(error)) {
                val skip = refused.getOrPut(id) { HashSet() }
                if (skip.add(profile) && skip.size <= MAX_REFUSED_CLIENTS) {
                    Log.w(TAG, "Video stream refused by $profile for $id; retrying next client")
                    SkiftInnerTubeXBridge.onVideoRefused()
                    loadInternal(id, loadedCap)
                    return
                }
            }

            if (loadedCap > AUTO_HEIGHT && stepDown.add(id)) {
                loadInternal(id, AUTO_HEIGHT)
                return
            }

            isBuffering = false
            isReady = false
            lastError = error.errorCodeName
            emitState()
        }
    }

    fun attach(
        context: Context,
        registry: TextureRegistry,
        messenger: BinaryMessenger,
    ) {
        detach()
        appContext = context.applicationContext
        textureRegistry = registry
        SkiftInnerTubeXBridge.init(context.applicationContext)

        val mc = MethodChannel(messenger, METHOD_CHANNEL)
        mc.setMethodCallHandler { call, result ->
            when (call.method) {
                "load" -> {
                    val videoId = call.argument<String>("videoId")?.trim().orEmpty()
                    val maxHeight = (call.argument<Int>("maxHeight") ?: AUTO_HEIGHT).coerceIn(144, 2160)
                    val positionMs = (call.argument<Number>("positionMs")?.toLong() ?: 0L).coerceAtLeast(0L)
                    val playing = call.argument<Boolean>("isPlaying") ?: false
                    val speed = (call.argument<Number>("speed")?.toFloat() ?: 1f).coerceIn(0.25f, 2.0f)
                    val bypassCache = call.argument<Boolean>("bypassCache") ?: false
                    if (videoId.isEmpty()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    updateAudioAnchor(positionMs, playing, speed)
                    if (bypassCache) {
                        streamCache.remove(videoId)
                        refused.remove(videoId)
                    }
                    val effectiveCap = if (videoId in stepDown) minOf(maxHeight, AUTO_HEIGHT) else maxHeight
                    loadInternal(videoId, effectiveCap)
                    result.success(surfaceProducer?.id())
                }

                "setQuality" -> {
                    val maxHeight = (call.argument<Int>("maxHeight") ?: AUTO_HEIGHT).coerceIn(144, 2160)
                    val id = loadedId
                    if (id != null) {
                        streamCache.remove(id)
                        stepDown.remove(id)
                        loadInternal(id, maxHeight)
                    }
                    result.success(true)
                }

                "syncClock" -> {
                    val positionMs = (call.argument<Number>("positionMs")?.toLong() ?: 0L).coerceAtLeast(0L)
                    val playing = call.argument<Boolean>("isPlaying") ?: false
                    val speed = (call.argument<Number>("speed")?.toFloat() ?: 1f).coerceIn(0.25f, 2.0f)
                    val forceSeek = call.argument<Boolean>("forceSeek") ?: false
                    updateAudioAnchor(positionMs, playing, speed)
                    if (forceSeek) {
                        lastSeekAt = 0L
                    }
                    syncNow()
                    result.success(true)
                }

                "pause" -> {
                    audioPlaying = false
                    player?.playWhenReady = false
                    syncJob?.cancel()
                    syncJob = null
                    result.success(true)
                }

                "unload" -> {
                    val releaseImmediately = call.argument<Boolean>("release") ?: false
                    unloadInternal(releaseImmediately = releaseImmediately)
                    result.success(true)
                }

                "setForeground" -> {
                    val fg = call.argument<Boolean>("foreground") ?: true
                    isForeground = fg
                    if (!fg) {
                        player?.playWhenReady = false
                        syncJob?.cancel()
                        syncJob = null
                    } else if (loadedId != null) {
                        lastSeekAt = 0L
                        syncNow()
                        startSyncLoop()
                    }
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
        methodChannel = mc

        val ec = EventChannel(messenger, EVENT_CHANNEL)
        ec.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
                emitState()
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })
        eventChannel = ec
    }

    fun detach() {
        releaseJob?.cancel()
        releaseJob = null
        unloadInternal(releaseImmediately = true)
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        eventSink = null
        textureRegistry = null
        appContext = null
    }

    private fun ensureSurfaceAndPlayer(): ExoPlayer? {
        val ctx = appContext ?: return null
        val reg = textureRegistry ?: return null
        releaseJob?.cancel()
        releaseJob = null

        val producer = surfaceProducer ?: reg.createSurfaceProducer().also { sp ->
            sp.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
                override fun onSurfaceAvailable() {
                    mainHandler.post {
                        val exo = player ?: return@post
                        exo.setVideoSurface(sp.surface)
                        if (!exo.playWhenReady && exo.playbackState != Player.STATE_IDLE) {
                            exo.seekTo(exo.currentPosition)
                        }
                    }
                }

                override fun onSurfaceCleanup() {
                    mainHandler.post {
                        player?.clearVideoSurface()
                    }
                }
            })
            surfaceProducer = sp
        }

        val exo = player ?: ExoPlayer.Builder(ctx)
            .setLoadControl(
                DefaultLoadControl.Builder()
                    .setBufferDurationsMs(
                        /* minBufferMs = */ 10_000,
                        /* maxBufferMs = */ 25_000,
                        /* bufferForPlaybackMs = */ 500,
                        /* bufferForPlaybackAfterRebufferMs = */ 1_000,
                    )
                    .build(),
            )
            .build()
            .apply {
                volume = 0f
                trackSelectionParameters = trackSelectionParameters.buildUpon()
                    .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true)
                    .build()
                setVideoSurface(producer.surface)
                addListener(playerListener)
            }
            .also { player = it }

        return exo
    }

    private fun loadInternal(videoId: String, cap: Int) {
        loadJob?.cancel()
        loadJob = null
        syncJob?.cancel()
        syncJob = null

        val exo = ensureSurfaceAndPlayer() ?: return
        exo.stop()
        exo.clearMediaItems()

        loadedId = videoId
        loadedCap = cap
        loadedProfile = null
        loadedMimeType = ""
        loadedIsHls = false
        firstFrameRendered = false
        isReady = false
        isBuffering = true
        lastError = null
        emitState()

        loadJob = scope.launch {
            val stream = try {
                cachedStream(videoId, cap)
                    ?: resolveStream(videoId, cap)?.also {
                        streamCache[videoId] = CachedStream(it, cap, System.currentTimeMillis())
                        while (streamCache.size > 8) {
                            streamCache.remove(streamCache.keys.first())
                        }
                    }
            } catch (e: CancellationException) {
                throw e
            } catch (e: StreamResolveException) {
                Log.w(TAG, "Video resolve failed for $videoId (${e.reason}): ${e.message}")
                if (loadedId == videoId) {
                    isBuffering = false
                    isReady = false
                    lastError = e.message ?: e.reason.name
                    emitState()
                }
                return@launch
            } catch (t: Throwable) {
                Log.w(TAG, "Video resolve error for $videoId: ${t.message}")
                if (loadedId == videoId) {
                    isBuffering = false
                    isReady = false
                    lastError = t.message ?: "Unable to resolve video stream."
                    emitState()
                }
                return@launch
            }

            if (loadedId != videoId) return@launch
            if (stream == null) {
                isBuffering = false
                isReady = false
                lastError = "No playable video stream available."
                emitState()
                return@launch
            }

            val activeExo = player ?: return@launch
            val upstream = OkHttpDataSource.Factory(SkiftInnerTubeXBridge.httpClient)
                .setDefaultRequestProperties(stream.headers)
            val mediaItem = MediaItem.Builder()
                .setMediaId(videoId)
                .setUri(stream.url)
                .build()

            val isHls = SkiftInnerTubeXBridge.isHlsStream(stream.url, stream.mimeType)
            activeExo.trackSelectionParameters = activeExo.trackSelectionParameters.buildUpon().apply {
                setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true)
                if (isHls) {
                    setMaxVideoSize(Int.MAX_VALUE, cap)
                } else {
                    clearVideoSizeConstraints()
                }
            }.build()

            val source = if (isHls) {
                HlsMediaSource.Factory(upstream).createMediaSource(mediaItem)
            } else {
                ProgressiveMediaSource.Factory(
                    ChunkedVideoDataSource.Factory(upstream, CHUNK_BYTES),
                ).createMediaSource(mediaItem)
            }

            if (stream.width > 0 && stream.height > 0) {
                activeWidth = stream.width
                activeHeight = stream.height
                aspectRatio = stream.aspect
                surfaceProducer?.setSize(stream.width, stream.height)
            }
            loadedProfile = stream.profileId
            loadedMimeType = stream.mimeType
            loadedIsHls = isHls
            loadedHeights = stream.heights

            val startPos = estimatedAudioPosMs() + if (audioPlaying) seekLeadMs else 0L
            activeExo.setMediaSource(source, startPos.coerceAtLeast(0L))
            activeExo.playbackParameters = PlaybackParameters(audioSpeed)
            activeExo.playWhenReady = audioPlaying && isForeground
            activeExo.prepare()

            lastSeekAt = System.currentTimeMillis()
            seekStartedAt = 0L
            emitState()
            startSyncLoop()
        }
    }

    private suspend fun resolveStream(
        videoId: String,
        cap: Int,
    ): SkiftInnerTubeXBridge.VideoStream? {
        val skip = refused[videoId].orEmpty().toSet()
        if (videoId !in ageGated) {
            try {
                withContext(Dispatchers.IO) {
                    SkiftInnerTubeXBridge.extractVideo(
                        videoId = videoId,
                        maxHeight = cap,
                        skipClients = skip,
                        ageRestricted = false,
                        allowHls = true,
                    )
                }?.let { return it }
            } catch (e: StreamResolveException) {
                if (e.reason != StreamResolveException.Reason.AGE_RESTRICTED &&
                    e.reason != StreamResolveException.Reason.NO_PLAYABLE_STREAM
                ) {
                    throw e
                }
            }
        }
        return withContext(Dispatchers.IO) {
            SkiftInnerTubeXBridge.extractVideo(
                videoId = videoId,
                maxHeight = cap,
                skipClients = skip,
                ageRestricted = true,
                allowHls = true,
            )
        }?.also {
            ageGated += videoId
        }
    }

    private fun cachedStream(videoId: String, cap: Int): SkiftInnerTubeXBridge.VideoStream? {
        val entry = streamCache[videoId] ?: return null
        if (entry.askedCap != cap || System.currentTimeMillis() - entry.cachedAtMs > STREAM_TTL_MS) {
            streamCache.remove(videoId)
            return null
        }
        return entry.stream
    }

    private fun unloadInternal(releaseImmediately: Boolean) {
        loadJob?.cancel()
        loadJob = null
        syncJob?.cancel()
        syncJob = null

        loadedId = null
        loadedProfile = null
        loadedMimeType = ""
        loadedIsHls = false
        loadedHeights = emptyList()
        firstFrameRendered = false
        isReady = false
        isBuffering = false
        lastError = null

        player?.let {
            it.stop()
            it.clearMediaItems()
        }

        if (releaseImmediately) {
            releaseJob?.cancel()
            releaseJob = null
            releaseResources()
        } else if (player != null) {
            releaseJob?.cancel()
            releaseJob = scope.launch {
                delay(RELEASE_GRACE_MS)
                if (loadedId == null) {
                    releaseResources()
                }
            }
        }
        emitState()
    }

    private fun releaseResources() {
        player?.let {
            it.removeListener(playerListener)
            it.clearVideoSurface()
            it.release()
        }
        player = null
        surfaceProducer?.release()
        surfaceProducer = null
    }

    private fun updateAudioAnchor(positionMs: Long, playing: Boolean, speed: Float) {
        anchorAudioPosMs = positionMs
        anchorElapsedMs = SystemClock.elapsedRealtime()
        audioPlaying = playing
        audioSpeed = speed
    }

    private fun estimatedAudioPosMs(): Long {
        if (!audioPlaying || anchorElapsedMs <= 0L) return anchorAudioPosMs
        val elapsed = (SystemClock.elapsedRealtime() - anchorElapsedMs).coerceAtLeast(0L)
        return (anchorAudioPosMs + (elapsed * audioSpeed).toLong()).coerceAtLeast(0L)
    }

    private fun startSyncLoop() {
        if (syncJob?.isActive == true) return
        syncJob = scope.launch {
            while (isActive) {
                syncNow()
                delay(SYNC_EVERY_MS)
            }
        }
    }

    private fun syncNow() {
        val exo = player ?: return
        if (loadedId == null || exo.playbackState == Player.STATE_IDLE || !isForeground) return

        val audioPos = estimatedAudioPosMs()
        val now = System.currentTimeMillis()

        if (exo.playbackState == Player.STATE_ENDED) {
            val dur = exo.duration
            if (dur > 0L && audioPos < dur - 100L && now - lastSeekAt > 120L) {
                seekTo(exo, audioPos)
            }
            return
        }

        if (!audioPlaying) {
            exo.playWhenReady = false
            setSpeed(exo, audioSpeed)
            if (abs(exo.currentPosition - audioPos) > 40L && now - lastSeekAt > 120L) {
                seekTo(exo, audioPos)
            }
            return
        }

        exo.playWhenReady = true
        if (exo.playbackState == Player.STATE_BUFFERING) return

        val drift = exo.currentPosition - audioPos
        if (abs(drift) > SEEK_DRIFT_MS) {
            if (now - lastSeekAt > SEEK_COOLDOWN_MS) {
                seekTo(exo, audioPos + seekLeadMs)
            }
            return
        }

        val nudge = if (abs(drift) > IGNORE_DRIFT_MS) {
            (-drift / 650f).coerceIn(-0.15f, 0.15f)
        } else {
            0f
        }
        setSpeed(exo, audioSpeed * (1f + nudge))
    }

    private fun seekTo(exo: ExoPlayer, positionMs: Long) {
        val dur = exo.duration
        val clamped = if (dur > 0L) {
            positionMs.coerceIn(0L, (dur - 150L).coerceAtLeast(0L))
        } else {
            positionMs.coerceAtLeast(0L)
        }
        lastSeekAt = System.currentTimeMillis()
        seekStartedAt = lastSeekAt
        exo.seekTo(clamped)
    }

    private fun setSpeed(exo: ExoPlayer, speed: Float) {
        val clamped = speed.coerceIn(0.25f, 2.25f)
        if (abs(exo.playbackParameters.speed - clamped) > 0.005f) {
            exo.playbackParameters = PlaybackParameters(clamped)
        }
    }

    private fun isRefusal(error: PlaybackException): Boolean =
        generateSequence<Throwable>(error) { it.cause }
            .filterIsInstance<HttpDataSource.InvalidResponseCodeException>()
            .any { it.responseCode in REFUSAL_CODES }

    private fun emitState() {
        val sink = eventSink ?: return
        val payload = hashMapOf<String, Any?>(
            "textureId" to surfaceProducer?.id(),
            "videoId" to loadedId,
            "isReady" to isReady,
            "isBuffering" to isBuffering,
            "firstFrameRendered" to firstFrameRendered,
            "width" to activeWidth,
            "height" to activeHeight,
            "aspectRatio" to aspectRatio.toDouble(),
            "activeHeight" to activeHeight,
            "availableHeights" to loadedHeights,
            "mimeType" to loadedMimeType,
            "isHls" to loadedIsHls,
            "error" to lastError,
        )
        mainHandler.post {
            runCatching { sink.success(payload) }
        }
    }
}
