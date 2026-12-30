package com.skift.app.ytmusic

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.webkit.CookieManager
import com.skift.app.ytmusic.potoken.PoTokenGenerator
import com.skift.app.ytmusic.potoken.PoTokenWebView
import com.metrolist.innertubex.InnerTube
import com.metrolist.innertubex.InnerTubeLogLevel
import com.metrolist.innertubex.InnerTubeLogger
import com.metrolist.innertubex.cipher.PlayerConfigRepository
import com.metrolist.innertubex.cipher.RemotePlayerConfigStore
import com.metrolist.innertubex.cipher.YouTubeCipherService
import com.metrolist.innertubex.extraction.AudioQuality
import com.metrolist.innertubex.extraction.ContentHints
import com.metrolist.innertubex.extraction.InnerTubeExtractor
import com.metrolist.innertubex.extraction.PoTokenResult
import com.metrolist.innertubex.extraction.TokenProvider
import com.metrolist.innertubex.extraction.TokenProviderCapabilities
import com.metrolist.innertubex.extraction.YtConfigParserImpl
import com.metrolist.innertubex.extraction.generateClientPlaybackNonce
import com.metrolist.innertubex.models.YouTubeLocale
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.serialization.kotlinx.json.json
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/**
 * Native Android YouTube Music stream extractor using Skift exact
 * InnerTubeX v0.13.2 + Faraday remote player config + QuackJS cipher solver +
 * BotGuard PoToken WebView stack.
 */
object SkiftInnerTubeXBridge {
    private const val TAG = "SkiftITX"
    private const val CHANNEL = "com.skift.app/yt_innertubex"
    private const val PLAYER_CONFIG_URL =
        "https://raw.githubusercontent.com/MetrolistGroup/faraday/master/registry/player_configs.json"
    private const val EXCLUDE_MS = 10 * 60 * 1000L
    private const val MAX_REMEMBERED = 64
    private const val AUTH_BOUNDARY_BYTES = 1024L * 1024L
    private const val PROBE_READ_BYTES = 16L * 1024L
    private const val RANGE_BYTES = 1024L * 1024L
    private const val NARROW_RANGE_BYTES = 512L * 1024L

    val httpClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .writeTimeout(10, TimeUnit.SECONDS)
            .followRedirects(true)
            .followSslRedirects(true)
            .build()
    }

    private val probeClient: OkHttpClient by lazy {
        httpClient.newBuilder()
            .connectTimeout(4, TimeUnit.SECONDS)
            .readTimeout(5, TimeUnit.SECONDS)
            .callTimeout(6, TimeUnit.SECONDS)
            .build()
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private var initialized = false
    private var prefs: android.content.SharedPreferences? = null
    private var poTokens: TokenProvider? = null
    private var warmupJob: Job? = null

    private data class MintedEntry(
        val videoId: String,
        val profileId: String,
    )

    private val minted = ConcurrentHashMap<String, MintedEntry>()
    private val excluded = ConcurrentHashMap<String, ConcurrentHashMap<String, Long>>()

    private val tokenProvider = object : TokenProvider {
        override val capabilities: TokenProviderCapabilities
            get() = poTokens?.capabilities ?: TokenProviderCapabilities(
                providers = emptySet(),
                usesWebView = false,
            )

        override suspend fun getPoToken(
            videoId: String,
            visitorData: String,
            cookie: String?,
        ): PoTokenResult? = poTokens?.getPoToken(videoId, visitorData, cookie)

        override suspend fun close() {
            poTokens?.close()
        }
    }

    private val ktorHttp by lazy {
        HttpClient(OkHttp) {
            engine { preconfigured = httpClient }
            install(ContentNegotiation) {
                json(
                    Json {
                        ignoreUnknownKeys = true
                        explicitNulls = false
                        encodeDefaults = true
                    },
                )
            }
            install(HttpTimeout) {
                requestTimeoutMillis = 20_000
                connectTimeoutMillis = 10_000
                socketTimeoutMillis = 15_000
            }
            expectSuccess = false
        }
    }

    private val logger = InnerTubeLogger { event ->
        val details = if (event.details.isEmpty()) {
            ""
        } else {
            event.details.entries.joinToString(prefix = " [", postfix = "]") { "${it.key}=${it.value}" }
        }
        val line = "ITX ${event.tag}: ${event.message}$details"
        when (event.level) {
            InnerTubeLogLevel.DEBUG -> Log.d(TAG, line)
            InnerTubeLogLevel.INFO -> Log.i(TAG, line)
            else -> Log.w(TAG, line)
        }
    }

    private val repository = object : PlayerConfigRepository {
        override val enabled: Boolean get() = prefs != null
        override val sourceUrl: String = PLAYER_CONFIG_URL
        override val defaultSourceUrl: String = PLAYER_CONFIG_URL
        override var cachedJson: String
            get() = prefs?.getString("json", null).orEmpty()
            set(value) { prefs?.edit()?.putString("json", value)?.apply() }
        override var cachedAtMs: Long
            get() = prefs?.getLong("cached_at_ms", 0L) ?: 0L
            set(value) { prefs?.edit()?.putLong("cached_at_ms", value)?.apply() }
        override var cachedSourceUrl: String
            get() = prefs?.getString("source_url", null).orEmpty()
            set(value) { prefs?.edit()?.putString("source_url", value)?.apply() }
        override var cachedEtag: String
            get() = prefs?.getString("etag", null).orEmpty()
            set(value) { prefs?.edit()?.putString("etag", value)?.apply() }
    }

    private val innerTube by lazy { InnerTube(ktorHttp, logger = logger) }
    private val remoteStore by lazy { RemotePlayerConfigStore(ktorHttp, repository, logger) }
    private val cipherService by lazy { YouTubeCipherService(ktorHttp, remoteStore, logger) }
    private val extractor by lazy {
        InnerTubeExtractor(
            configParser = YtConfigParserImpl(ktorHttp, innerTube, remoteStore, logger, cipherService),
            cipherService = cipherService,
            innerTube = innerTube,
            tokenProvider = tokenProvider,
            logger = logger,
        )
    }

    @Synchronized
    fun init(context: Context) {
        if (initialized) return
        initialized = true
        val app = context.applicationContext
        prefs = app.getSharedPreferences("skift_innertubex_config", Context.MODE_PRIVATE)
        val webViewSupported by lazy { runCatching { CookieManager.getInstance() }.isSuccess }
        val generator = PoTokenGenerator(
            createMinter = { PoTokenWebView.getNewPoTokenGenerator(app) },
            available = { webViewSupported },
        )
        poTokens = generator.asTokenProvider()
        File(app.filesDir, "innertubex_players").mkdirs()
        innerTube.locale = YouTubeLocale(gl = "US", hl = "en")
        // Flutter sends prewarm after the cold-start transition. Starting
        // WebView on a wall-clock timer blocks the UI thread mid-animation.
    }

    private fun warm() {
        warmupJob?.cancel()
        warmupJob = scope.launch {
            val start = SystemClock.elapsedRealtime()
            runCatching {
                extractor.prewarm()
            }.onFailure {
                if (it is CancellationException) throw it
                Log.w(TAG, "InnerTubeX prewarm failed: ${it.message}")
            }.onSuccess {
                Log.i(TAG, "InnerTubeX prewarmed in ${SystemClock.elapsedRealtime() - start}ms")
            }
        }
    }

    fun attach(context: Context, messenger: BinaryMessenger) {
        init(context)
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "prewarm" -> {
                    warm()
                    result.success(true)
                }

                "reportRefused" -> {
                    val url = call.argument<String>("url").orEmpty()
                    if (url.isNotEmpty()) {
                        onRefused(url)
                    }
                    result.success(true)
                }

                "extractAudio" -> {
                    val videoId = call.argument<String>("videoId")?.trim().orEmpty()
                    val quality = call.argument<String>("quality")?.trim()?.lowercase().orEmpty()
                    val visitorData = call.argument<String>("visitorData")?.trim().orEmpty()
                    if (videoId.isEmpty()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    scope.launch {
                        try {
                            val extracted = extractAndVerify(
                                videoId = videoId,
                                quality = quality,
                                visitorData = visitorData,
                            )
                            mainHandler.post { result.success(extracted) }
                        } catch (t: Throwable) {
                            Log.w(TAG, "extractAudio($videoId) failed: ${t.message}")
                            mainHandler.post { result.success(null) }
                        }
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private suspend fun extractAndVerify(
        videoId: String,
        quality: String,
        visitorData: String,
    ): Map<String, Any?>? {
        if (visitorData.length >= 20) {
            innerTube.replaceSession(
                cookie = null,
                visitorData = visitorData,
                dataSyncId = null,
                authUser = "0",
                useLoginForBrowse = false,
                delegatedSessionId = null,
            )
        }
        val audioQuality = when (quality) {
            "low" -> AudioQuality.LOW
            "auto" -> AudioQuality.MP4
            "opus", "high", "lossless", "hires", "hq320" -> AudioQuality.HIGH
            else -> AudioQuality.AUTO
        }

        val sessionSkip = mutableSetOf<String>()
        for (attempt in 0 until 3) {
            val stream = try {
                extractor.extract(
                    videoId = videoId,
                    hints = ContentHints()
                        .withStreamCapabilities(
                            allowHls = false,
                            allowSabr = false,
                            allowBoundedRange = true,
                        ),
                    excludedClients = excludedFor(videoId) + sessionSkip,
                    audioQuality = audioQuality,
                    clientPlaybackNonce = generateClientPlaybackNonce(),
                )
            } catch (t: Throwable) {
                if (t is CancellationException) throw t
                Log.w(TAG, "InnerTubeX attempt #$attempt failed for $videoId: ${t.message}")
                null
            } ?: return null

            if (stream.sabrBootstrap != null || stream.audioUrl.isBlank()) {
                sessionSkip.add(stream.profileId)
                continue
            }

            val probeCode = probeUrl(stream.audioUrl, stream.headers)
            if (probeCode == 200 || probeCode == 206) {
                if (minted.size >= MAX_REMEMBERED) minted.clear()
                minted[stream.audioUrl] = MintedEntry(videoId, stream.profileId)
                val mime = stream.mimeType.orEmpty()
                val fullMime = if (stream.codecs.isNullOrBlank()) {
                    mime
                } else {
                    "$mime; codecs=\"${stream.codecs}\""
                }
                val codec = when {
                    fullMime.contains("opus", ignoreCase = true) -> "OPUS"
                    fullMime.contains("mp4a.40.5", ignoreCase = true) -> "HE-AAC"
                    fullMime.contains("mp4a", ignoreCase = true) -> "AAC-LC"
                    fullMime.contains("flac", ignoreCase = true) -> "FLAC"
                    else -> "AAC-LC"
                }
                val kbps = ((stream.bitrate ?: 0) / 1000).coerceAtLeast(0)
                Log.i(
                    TAG,
                    "Resolved $videoId via ${stream.profileId} (${stream.clientName}) $codec ${kbps}k HTTP $probeCode",
                )
                return mapOf(
                    "url" to stream.audioUrl,
                    "headers" to stream.headers,
                    "mimeType" to mime,
                    "codec" to codec,
                    "bitrateKbps" to kbps,
                    "loudnessDb" to stream.loudnessDb,
                    "clientName" to stream.clientName,
                    "profileId" to stream.profileId,
                )
            }

            Log.w(TAG, "Probe HTTP $probeCode for $videoId via ${stream.profileId}; excluding")
            sessionSkip.add(stream.profileId)
            exclude(videoId, stream.profileId)
        }
        return null
    }

    /**
     * Exact Skift StreamResolver.probe logic: probes past the 1 MiB auth
     * boundary with a full chunk-sized Range window and verifies audio
     * Content-Type + 16 KiB of real bytes arrive before trusting the URL.
     */
    private fun probeUrl(url: String, headers: Map<String, String>): Int {
        return try {
            val parsed = url.toHttpUrlOrNull()
            val length = parsed?.queryParameter("clen")?.toLongOrNull()
            val client = parsed?.queryParameter("c")?.uppercase(Locale.ROOT)
            val isGooglevideo = parsed?.host?.endsWith("googlevideo.com", ignoreCase = true) == true
            val window = when {
                !isGooglevideo -> Long.MAX_VALUE
                client == "ANDROID_VR" || client?.startsWith("TVHTML5_SIMPLY") == true -> NARROW_RANGE_BYTES
                else -> RANGE_BYTES
            }
            val start = if (length != null && length > AUTH_BOUNDARY_BYTES + PROBE_READ_BYTES) {
                AUTH_BOUNDARY_BYTES
            } else {
                0L
            }
            val range = when {
                window != Long.MAX_VALUE -> "bytes=$start-${minOf(start + window, length ?: Long.MAX_VALUE) - 1}"
                length != null -> "bytes=$start-${length - 1}"
                else -> "bytes=$start-"
            }
            val builder = Request.Builder()
                .url(url)
                .get()
                .header("Range", range)
            for ((k, v) in headers) {
                builder.header(k, v)
            }
            probeClient.newCall(builder.build()).execute().use { resp ->
                val code = resp.code
                if (code !in 200..299 && code != 416) {
                    return code
                }
                val contentType = resp.header("Content-Type")
                if (contentType?.startsWith("audio/", ignoreCase = true) != true) {
                    Log.w(TAG, "probeUrl non-audio contentType=$contentType range=$range")
                    return 403
                }
                val hasBytes = resp.body?.source()?.request(PROBE_READ_BYTES) == true
                if (!hasBytes) {
                    Log.w(TAG, "probeUrl stalled before ${PROBE_READ_BYTES}B range=$range")
                    return 0
                }
                code
            }
        } catch (t: Throwable) {
            Log.w(TAG, "probeUrl failed: ${t.message}")
            0
        }
    }

    private fun onRefused(url: String) {
        val entry = minted.remove(url) ?: return
        exclude(entry.videoId, entry.profileId)
        scope.launch {
            runCatching { cipherService.refreshAfterStreamRejection() }
        }
    }

    /** Resolved video-only or HLS picture stream with its request headers. */
    class VideoStream(
        val videoId: String,
        val url: String,
        val width: Int,
        val height: Int,
        val mimeType: String,
        val headers: Map<String, String>,
        val heights: List<Int>,
        val profileId: String,
    ) {
        val aspect: Float get() = if (height > 0) width.toFloat() / height else 0f
    }

    suspend fun extractVideo(
        videoId: String,
        maxHeight: Int,
        skipClients: Set<String> = emptySet(),
        ageRestricted: Boolean = false,
        allowHls: Boolean = true,
    ): VideoStream? {
        val stream = extractor.extract(
            videoId = videoId,
            hints = ContentHints(
                isAgeRestricted = true.takeIf { ageRestricted },
                wantVideo = true,
                maxVideoHeight = maxHeight,
            ).withStreamCapabilities(
                allowHls = allowHls,
                allowSabr = false,
                allowBoundedRange = true,
            ),
            excludedClients = excludedFor(videoId) + skipClients,
            audioQuality = AudioQuality.LOW,
            clientPlaybackNonce = generateClientPlaybackNonce(),
        ) ?: return null

        val url = stream.videoUrl?.takeUnless(::isLiveUrl) ?: return null
        val isHls = isHlsStream(url, stream.videoMimeType)
        val width = stream.videoWidth ?: 0
        val height = stream.videoHeight ?: 0
        val mime = if (isHls) "application/x-mpegURL" else stream.videoMimeType.orEmpty()
        Log.i(
            TAG,
            "Resolved video $videoId: ${width}x$height $mime ${stream.videoCodecs.orEmpty()} via ${stream.profileId}" +
                (if (isHls) " (hls)" else "") +
                (if (ageRestricted) " (age-restricted)" else ""),
        )
        return VideoStream(
            videoId = videoId,
            url = url,
            width = width,
            height = height,
            mimeType = mime,
            headers = stream.headers,
            heights = (stream.availableVideoHeights.orEmpty() + height)
                .filter { it > 0 }
                .distinct()
                .sortedDescending(),
            profileId = stream.profileId,
        )
    }

    fun isHlsStream(url: String, mimeType: String?): Boolean =
        mimeType.equals("application/x-mpegURL", ignoreCase = true) ||
            url.contains(".m3u8", ignoreCase = true)

    fun onVideoRefused() {
        scope.launch {
            runCatching { cipherService.refreshAfterStreamRejection() }
        }
    }

    private fun isLiveUrl(url: String): Boolean =
        url.contains("source=yt_live_broadcast", ignoreCase = true) ||
            url.contains("yt_live_broadcast", ignoreCase = true)

    private fun exclude(videoId: String, profileId: String) {
        excluded.getOrPut(videoId) { ConcurrentHashMap() }[profileId] =
            SystemClock.elapsedRealtime() + EXCLUDE_MS
    }

    private fun excludedFor(videoId: String): Set<String> {
        val entries = excluded[videoId] ?: return emptySet()
        val now = SystemClock.elapsedRealtime()
        entries.entries.removeAll { it.value <= now }
        return entries.keys.toSet()
    }
}
