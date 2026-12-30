package com.skift.app.visualizer

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import android.webkit.ConsoleMessage
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileInputStream
import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.atomic.AtomicLong
import org.json.JSONObject

/**
 * Registers the native hardware-accelerated Android WebGL2 [PlatformView]
 * (`com.skift.app/ncs_webgl_view`) hosting Skift Web's exact Three.js
 * `ncs-visualizer.js` offline directly from bundled Flutter assets.
 */
class NcsWebGlViewFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    companion object {
        const val VIEW_TYPE = "com.skift.app/ncs_webgl_view"
        private val activeViews = CopyOnWriteArraySet<NcsWebGlPlatformView>()

        internal fun register(view: NcsWebGlPlatformView) {
            activeViews.add(view)
        }

        internal fun unregister(view: NcsWebGlPlatformView) {
            activeViews.remove(view)
        }

        /** Pauses/resumes all active WebGL2 visualizers when the app leaves/returns to foreground. */
        fun setAppInForeground(foreground: Boolean) {
            for (v in activeViews) {
                v.setHostForeground(foreground)
            }
        }
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val creationParams = args as? Map<*, *>
        return NcsWebGlPlatformView(
            context = context,
            messenger = messenger,
            viewId = viewId,
            initialParams = creationParams,
        )
    }
}

@SuppressLint("SetJavaScriptEnabled")
class NcsWebGlPlatformView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    initialParams: Map<*, *>?,
) : PlatformView, MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "SkiftNcsWebGl"
        private const val VIRTUAL_HOST = "appassets.androidplatform.net"
        private const val VIRTUAL_ORIGIN = "https://$VIRTUAL_HOST"
        private const val ASSET_DIR = "assets/ncs_webgl/"
        private const val NCS_NEW_LOGO_ASSET = "assets/ncs_webgl/NCS_NEW.svg"
        private const val NCS_OLD_LOGO_ASSET = "assets/ncs_webgl/NCS_OLD.svg"
    }

    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "${NcsWebGlViewFactory.VIEW_TYPE}_$viewId")
    private val webView: WebView
    private val assetRev = AtomicLong(1L)

    @Volatile
    private var isDisposed = false

    @Volatile
    private var isJsReady = false

    private var currentGenre: String = (initialParams?.get("genre") as? String) ?: "aether"
    private var currentGlow: Double = (initialParams?.get("glow") as? Number)?.toDouble() ?: 42.0
    private var currentParticles: Double = (initialParams?.get("particles") as? Number)?.toDouble() ?: 78.0
    private var currentPump: Double = (initialParams?.get("pump") as? Number)?.toDouble() ?: 92.0
    private var currentFps: Int = (initialParams?.get("fps") as? Number)?.toInt() ?: 60
    private var currentDemoMode: Boolean = (initialParams?.get("demoMode") as? Boolean) ?: false
    private var currentPlaying: Boolean = (initialParams?.get("playing") as? Boolean) ?: false
    private var currentPosition: String = (initialParams?.get("visualizerPosition") as? String) ?: "right"
    private var currentBackgroundMode: String = (initialParams?.get("backgroundMode") as? String) ?: "albumCover"
    @Volatile
    private var currentBackgroundSource: String = (initialParams?.get("backgroundSource") as? String) ?: ""
    private var currentLogoMode: String = (initialParams?.get("logoMode") as? String) ?: "skift"
    @Volatile
    private var currentLogoSource: String = (initialParams?.get("logoSource") as? String) ?: ""
    private var currentLogoPosition: String = (initialParams?.get("logoPosition") as? String) ?: "left"
    private var currentLogoScale: Double = (initialParams?.get("logoScale") as? Number)?.toDouble() ?: 1.0

    init {
        NcsWebGlViewFactory.register(this)
        channel.setMethodCallHandler(this)

        webView = WebView(context).apply {
            setBackgroundColor(Color.BLACK)
            setLayerType(View.LAYER_TYPE_NONE, null)
            isVerticalScrollBarEnabled = false
            isHorizontalScrollBarEnabled = false
            overScrollMode = View.OVER_SCROLL_NEVER

            settings.apply {
                javaScriptEnabled = true
                domStorageEnabled = true
                mediaPlaybackRequiresUserGesture = false
                allowFileAccess = false
                allowContentAccess = false
                cacheMode = WebSettings.LOAD_NO_CACHE
                setSupportZoom(false)
                builtInZoomControls = false
                displayZoomControls = false
            }

            addJavascriptInterface(NativeAudioBridge(), "SkiftNativeBridge")

            webChromeClient = object : WebChromeClient() {
                override fun onConsoleMessage(consoleMessage: ConsoleMessage?): Boolean {
                    if (consoleMessage != null) {
                        val msg = "${consoleMessage.message()} (${consoleMessage.sourceId()}:${consoleMessage.lineNumber()})"
                        when (consoleMessage.messageLevel()) {
                            ConsoleMessage.MessageLevel.ERROR -> Log.e(TAG, "JS ERROR: $msg")
                            ConsoleMessage.MessageLevel.WARNING -> Log.w(TAG, "JS WARN: $msg")
                            else -> Log.d(TAG, "JS LOG: $msg")
                        }
                    }
                    return true
                }
            }

            webViewClient = object : WebViewClient() {
                override fun onReceivedError(
                    view: WebView?,
                    request: WebResourceRequest?,
                    error: WebResourceError?,
                ) {
                    super.onReceivedError(view, request, error)
                    Log.e(TAG, "WebView error on ${request?.url}: ${error?.errorCode} ${error?.description}")
                }

                override fun shouldInterceptRequest(
                    view: WebView?,
                    request: WebResourceRequest?,
                ): WebResourceResponse? {
                    val uri = request?.url ?: return null
                    if (!VIRTUAL_HOST.equals(uri.host, ignoreCase = true)) {
                        return null
                    }
                    val rawPath = (uri.path ?: "/index.html").trimStart('/')
                    val safePath = if (rawPath.isEmpty()) "index.html" else rawPath
                    if (safePath.contains("..")) return null

                    // Serve local uploaded background / cover / logo files safely without base64 IPC
                    if (safePath == "user/background") {
                        return serveLocalFile(currentBackgroundSource)
                    }
                    if (safePath == "user/logo") {
                        return serveLocalFile(currentLogoSource)
                    }
                    if (safePath == "brand/skift_header_white.svg" || safePath == "brand/skift_logo_mark.svg") {
                        return serveFlutterAsset("assets/$safePath")
                    }
                    if (safePath == "brand/ncs_new.svg") {
                        return serveFlutterAsset(NCS_NEW_LOGO_ASSET)
                    }
                    if (safePath == "brand/ncs_old.svg") {
                        return serveFlutterAsset(NCS_OLD_LOGO_ASSET)
                    }

                    return serveFlutterAsset(ASSET_DIR + safePath)
                }

                override fun onPageFinished(view: WebView?, url: String?) {
                    super.onPageFinished(view, url)
                    Log.d(TAG, "WebView page finished: $url")
                    pushInitialConfig()
                }
            }
        }

        Log.d(TAG, "Creating NcsWebGlPlatformView #$viewId -> $VIRTUAL_ORIGIN/index.html")
        webView.loadUrl("$VIRTUAL_ORIGIN/index.html")
    }

    private fun serveFlutterAsset(flutterKey: String): WebResourceResponse {
        val assetPath = FlutterInjector.instance()
            .flutterLoader()
            .getLookupKeyForAsset(flutterKey)
        return try {
            val stream = appContext.assets.open(assetPath)
            val mime = guessMime(flutterKey)
            val encoding = if (
                mime.startsWith("text/") ||
                mime == "application/javascript" ||
                mime == "image/svg+xml"
            ) {
                "UTF-8"
            } else {
                null
            }
            val headers = mapOf(
                "Access-Control-Allow-Origin" to "*",
                "Cache-Control" to "no-store",
            )
            WebResourceResponse(mime, encoding, 200, "OK", headers, stream)
        } catch (e: Exception) {
            Log.e(TAG, "Missing offline asset: $assetPath", e)
            notFoundResponse()
        }
    }

    private fun serveLocalFile(filePath: String): WebResourceResponse {
        if (filePath.isBlank()) return notFoundResponse()
        val file = File(filePath)
        if (!file.exists() || !file.isFile || !file.canRead()) {
            Log.w(TAG, "Local visualizer media unreadable: $filePath")
            return notFoundResponse()
        }
        return try {
            val mime = guessMime(file.name)
            val headers = mapOf(
                "Access-Control-Allow-Origin" to "*",
                "Cache-Control" to "no-store",
            )
            WebResourceResponse(mime, null, 200, "OK", headers, FileInputStream(file))
        } catch (e: Exception) {
            Log.e(TAG, "Failed reading local visualizer media: $filePath", e)
            notFoundResponse()
        }
    }

    private fun notFoundResponse(): WebResourceResponse = WebResourceResponse(
        "text/plain",
        "UTF-8",
        404,
        "Not Found",
        emptyMap(),
        ByteArrayInputStream(ByteArray(0)),
    )

    private fun guessMime(path: String): String = when {
        path.endsWith(".html", ignoreCase = true) -> "text/html"
        path.endsWith(".js", ignoreCase = true) -> "application/javascript"
        path.endsWith(".css", ignoreCase = true) -> "text/css"
        path.endsWith(".svg", ignoreCase = true) -> "image/svg+xml"
        path.endsWith(".png", ignoreCase = true) -> "image/png"
        path.endsWith(".webp", ignoreCase = true) -> "image/webp"
        path.endsWith(".gif", ignoreCase = true) -> "image/gif"
        path.endsWith(".jpg", ignoreCase = true) || path.endsWith(".jpeg", ignoreCase = true) -> "image/jpeg"
        else -> "application/octet-stream"
    }

    private fun resolveBackgroundUrl(mode: String, source: String): String {
        if (mode == "black" || mode == "nebula") return ""
        if (source.isBlank()) return ""
        if (source.startsWith("http://", ignoreCase = true) ||
            source.startsWith("https://", ignoreCase = true) ||
            source.startsWith("data:", ignoreCase = true)
        ) {
            return source
        }
        return "$VIRTUAL_ORIGIN/user/background?v=${assetRev.incrementAndGet()}"
    }

    private fun resolveLogoUrl(mode: String, source: String): String {
        return when (mode) {
            "none" -> ""
            "skift" -> "$VIRTUAL_ORIGIN/brand/skift_header_white.svg"
            "ncsNew" -> "$VIRTUAL_ORIGIN/brand/ncs_new.svg"
            "ncsOld" -> "$VIRTUAL_ORIGIN/brand/ncs_old.svg"
            "custom" -> {
                if (source.isBlank()) ""
                else if (source.startsWith("http://", ignoreCase = true) ||
                    source.startsWith("https://", ignoreCase = true) ||
                    source.startsWith("data:", ignoreCase = true)
                ) source
                else "$VIRTUAL_ORIGIN/user/logo?v=${assetRev.incrementAndGet()}"
            }
            else -> ""
        }
    }

    override fun getView(): View = webView

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (isDisposed) {
            result.success(false)
            return
        }
        when (call.method) {
            "setGenre" -> {
                val genre = call.argument<String>("genre") ?: "aether"
                currentGenre = genre
                evalJs("window.__SKIFT_HOST__ && window.__SKIFT_HOST__.setGenre(${JSONObject.quote(genre)});")
                result.success(true)
            }
            "setParams" -> {
                val glow = call.argument<Number>("glow")?.toDouble() ?: currentGlow
                val particles = call.argument<Number>("particles")?.toDouble() ?: currentParticles
                val pump = call.argument<Number>("pump")?.toDouble() ?: currentPump
                currentGlow = glow
                currentParticles = particles
                currentPump = pump
                evalJs("window.__SKIFT_HOST__ && window.__SKIFT_HOST__.setParams($glow, $particles, $pump);")
                result.success(true)
            }
            "setFps" -> {
                val fps = call.argument<Number>("fps")?.toInt() ?: 60
                currentFps = fps
                evalJs("window.__SKIFT_HOST__ && window.__SKIFT_HOST__.setFps($fps);")
                result.success(true)
            }
            "setDemoMode" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                currentDemoMode = enabled
                evalJs("window.__SKIFT_HOST__ && window.__SKIFT_HOST__.setDemoMode($enabled);")
                result.success(true)
            }
            "setPlaybackActive" -> {
                val playing = call.argument<Boolean>("playing") ?: false
                currentPlaying = playing
                evalJs("window.__SKIFT_HOST__ && window.__SKIFT_HOST__.setPlaybackActive($playing);")
                result.success(true)
            }
            "setPosition" -> {
                val pos = call.argument<String>("position") ?: "center"
                currentPosition = pos
                evalJs("window.__SKIFT_HOST__ && window.__SKIFT_HOST__.setPosition(${JSONObject.quote(pos)});")
                result.success(true)
            }
            "setBackground" -> {
                val mode = call.argument<String>("mode") ?: "black"
                val source = call.argument<String>("source") ?: ""
                currentBackgroundMode = mode
                currentBackgroundSource = source
                val resolvedUrl = resolveBackgroundUrl(mode, source)
                evalJs(
                    "window.__SKIFT_HOST__ && window.__SKIFT_HOST__.setBackground(${JSONObject.quote(mode)}, ${JSONObject.quote(resolvedUrl)});",
                )
                result.success(true)
            }
            "setLogo" -> {
                val mode = call.argument<String>("mode") ?: "none"
                val source = call.argument<String>("source") ?: ""
                val pos = call.argument<String>("position") ?: currentLogoPosition
                val scale = call.argument<Number>("scale")?.toDouble() ?: currentLogoScale
                currentLogoMode = mode
                currentLogoSource = source
                currentLogoPosition = pos
                currentLogoScale = scale
                val resolvedUrl = resolveLogoUrl(mode, source)
                evalJs(
                    "window.__SKIFT_HOST__ && window.__SKIFT_HOST__.setLogo(${JSONObject.quote(mode)}, ${JSONObject.quote(resolvedUrl)}, ${JSONObject.quote(pos)}, $scale);",
                )
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun pushInitialConfig() {
        val cfg = JSONObject().apply {
            put("genre", currentGenre)
            put("glow", currentGlow)
            put("particles", currentParticles)
            put("pump", currentPump)
            put("fps", currentFps)
            put("demoMode", currentDemoMode)
            put("playing", currentPlaying)
            put("visualizerPosition", currentPosition)
            put("backgroundMode", currentBackgroundMode)
            put("backgroundUrl", resolveBackgroundUrl(currentBackgroundMode, currentBackgroundSource))
            put("logoMode", currentLogoMode)
            put("logoUrl", resolveLogoUrl(currentLogoMode, currentLogoSource))
            put("logoPosition", currentLogoPosition)
            put("logoScale", currentLogoScale)
        }
        evalJs("window.__SKIFT_HOST__ && window.__SKIFT_HOST__.applyConfig($cfg);")
    }

    private fun evalJs(script: String) {
        if (isDisposed) return
        mainHandler.post {
            if (isDisposed) return@post
            try {
                webView.evaluateJavascript(script, null)
            } catch (_: Throwable) {
            }
        }
    }

    internal fun setHostForeground(foreground: Boolean) {
        if (isDisposed) return
        mainHandler.post {
            if (isDisposed) return@post
            try {
                if (foreground) {
                    webView.onResume()
                } else {
                    webView.onPause()
                }
            } catch (_: Throwable) {
            }
        }
    }

    override fun dispose() {
        if (isDisposed) return
        isDisposed = true
        NcsWebGlViewFactory.unregister(this)
        channel.setMethodCallHandler(null)
        mainHandler.post {
            try {
                webView.evaluateJavascript(
                    "window.__SKIFT_HOST__ && window.__SKIFT_HOST__.dispose();",
                    null,
                )
            } catch (_: Throwable) {
            }
            try {
                webView.removeJavascriptInterface("SkiftNativeBridge")
                webView.stopLoading()
                webView.onPause()
                webView.loadUrl("about:blank")
                webView.destroy()
            } catch (_: Throwable) {
            }
        }
    }

    private inner class NativeAudioBridge {
        @JavascriptInterface
        fun getSampleRate(): Int = SkiftAudioFftTap.getSampleRateHz()

        @JavascriptInterface
        fun isAudioActive(): Boolean = SkiftAudioFftTap.isAudioFlowing()

        @JavascriptInterface
        fun pullAudioFrameB64(): String = SkiftAudioFftTap.readPackedFrameBase64()

        @JavascriptInterface
        fun onReady() {
            isJsReady = true
            pushInitialConfig()
            mainHandler.post {
                if (isDisposed) return@post
                try {
                    channel.invokeMethod("onReady", null)
                } catch (_: Throwable) {
                }
            }
        }

        @JavascriptInterface
        fun onStageTap() {
            mainHandler.post {
                if (isDisposed) return@post
                try {
                    channel.invokeMethod("onStageTap", null)
                } catch (_: Throwable) {
                }
            }
        }

        @JavascriptInterface
        fun reportTelemetry(fps: Double, audioFlowing: Boolean, sampleRate: Int) {
            mainHandler.post {
                if (isDisposed) return@post
                try {
                    channel.invokeMethod(
                        "onTelemetry",
                        hashMapOf(
                            "fps" to fps,
                            "audioFlowing" to audioFlowing,
                            "sampleRate" to sampleRate,
                        ),
                    )
                } catch (_: Throwable) {
                }
            }
        }
    }
}
