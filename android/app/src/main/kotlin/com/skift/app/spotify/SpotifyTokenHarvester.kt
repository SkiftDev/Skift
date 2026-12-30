package com.skift.app.spotify

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject
import java.net.URI
import java.util.concurrent.atomic.AtomicReference

/**
 * Mirrors Skift `SpotifyToken` offscreen WebView token harvester.
 * Applies the listener's `sp_dc` cookie, clears Spotify WebStorage so a fresh
 * `/api/token` call is guaranteed, and hooks `fetch`/`XMLHttpRequest` to
 * capture the non-anonymous bearer token, expiration timestamp, and `clientId`.
 */
object SpotifyTokenHarvester {
    private const val BRIDGE_NAME = "SkiftSpotifyTokenBridge"
    private const val HARVEST_TIMEOUT_MS = 20_000L
    private const val DEFAULT_TOKEN_LIFETIME_MS = 3_600_000L
    private const val USER_AGENT =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
            "(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36"

    private val SPOTIFY_COOKIE_URLS = listOf(
        "https://open.spotify.com",
        "https://accounts.spotify.com",
        "https://www.spotify.com",
        "https://spotify.com",
    )

    private val SPOTIFY_ORIGINS = listOf(
        "https://open.spotify.com",
        "https://accounts.spotify.com",
    )

    private val harvestMutex = Mutex()

    @Volatile
    private var cachedToken: HarvestedToken? = null

    data class HarvestedToken(
        val accessToken: String,
        val expiresAtMs: Long,
        val clientId: String?,
        val spDc: String,
    )

    fun invalidate() {
        cachedToken = null
    }

    /**
     * Clears only Spotify's cookies and WebStorage origins so other WebView
     * sessions inside the app remain untouched.
     */
    fun clearSpotifyWebSession() {
        invalidate()
        val cookies = CookieManager.getInstance()
        for (url in SPOTIFY_COOKIE_URLS) {
            val names = cookies.getCookie(url)?.split(";")
                ?.map { it.substringBefore("=").trim() }
                ?.filter { it.isNotEmpty() }
                .orEmpty()
            for (name in names) {
                val expired = "$name=; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT; Path=/"
                cookies.setCookie(url, expired)
                cookies.setCookie(url, "$expired; Domain=.spotify.com")
            }
        }
        cookies.flush()
        runCatching {
            val storage = WebStorage.getInstance()
            SPOTIFY_COOKIE_URLS.forEach { storage.deleteOrigin(it) }
        }
    }

    suspend fun harvest(context: Context, spDc: String): HarvestedToken? {
        val cleanCookie = spDc.trim()
        if (cleanCookie.isEmpty()) return null

        val now = System.currentTimeMillis()
        cachedToken?.let {
            if (it.spDc == cleanCookie && now < it.expiresAtMs - 30_000L) {
                return it
            }
        }

        return harvestMutex.withLock {
            val stillNow = System.currentTimeMillis()
            cachedToken?.let {
                if (it.spDc == cleanCookie && stillNow < it.expiresAtMs - 30_000L) {
                    return@withLock it
                }
            }

            val harvested = withContext(Dispatchers.Main) {
                harvestViaWebView(context.applicationContext, cleanCookie)
            }
            if (harvested != null) {
                cachedToken = harvested
            }
            harvested
        }
    }

    private fun isAllowedSpotifyWebUrl(url: String?): Boolean {
        val host = runCatching { URI(url ?: return false).host?.lowercase() }.getOrNull()
            ?: return false
        return host == "open.spotify.com" ||
            host == "accounts.spotify.com" ||
            host.endsWith(".spotify.com")
    }

    @SuppressLint("SetJavaScriptEnabled")
    private suspend fun harvestViaWebView(context: Context, spDc: String): HarvestedToken? {
        val deferred = CompletableDeferred<HarvestedToken?>()
        val cookieManager = CookieManager.getInstance().apply {
            setAcceptCookie(true)
            setCookie("https://open.spotify.com/", "sp_dc=$spDc; Domain=.spotify.com; Path=/; Secure")
            setCookie("https://accounts.spotify.com/", "sp_dc=$spDc; Domain=.spotify.com; Path=/; Secure")
            flush()
        }
        runCatching {
            val storage = WebStorage.getInstance()
            SPOTIFY_ORIGINS.forEach { storage.deleteOrigin(it) }
        }

        val pageUrl = AtomicReference<String?>(null)
        var webView: WebView? = null
        return try {
            webView = WebView(context).apply {
                settings.javaScriptEnabled = true
                settings.domStorageEnabled = true
                settings.userAgentString = USER_AGENT
                cookieManager.setAcceptThirdPartyCookies(this, true)
                addJavascriptInterface(TokenBridge(spDc, deferred) { pageUrl.get() }, BRIDGE_NAME)
                webChromeClient = WebChromeClient()

                webViewClient = object : WebViewClient() {
                    override fun shouldOverrideUrlLoading(
                        view: WebView,
                        request: WebResourceRequest,
                    ): Boolean = !isAllowedSpotifyWebUrl(request.url?.toString())

                    override fun onPageStarted(view: WebView, url: String?, favicon: Bitmap?) {
                        super.onPageStarted(view, url, favicon)
                        pageUrl.set(url)
                        view.evaluateJavascript(HOOK_SCRIPT, null)
                    }

                    override fun onPageFinished(view: WebView, url: String?) {
                        super.onPageFinished(view, url)
                        pageUrl.set(url)
                        view.evaluateJavascript(HOOK_SCRIPT, null)
                    }
                }
                loadUrl("https://open.spotify.com/")
            }
            withTimeoutOrNull(HARVEST_TIMEOUT_MS) { deferred.await() }
        } catch (_: Exception) {
            null
        } finally {
            runCatching {
                webView?.removeJavascriptInterface(BRIDGE_NAME)
                webView?.stopLoading()
                webView?.destroy()
            }
        }
    }

    private class TokenBridge(
        private val spDc: String,
        private val deferred: CompletableDeferred<HarvestedToken?>,
        private val pageUrl: () -> String?,
    ) {
        @JavascriptInterface
        fun onTokenPayload(payload: String?) {
            if (payload.isNullOrBlank() || deferred.isCompleted) return
            if (!isAllowedSpotifyWebUrl(pageUrl())) return
            runCatching {
                val root = JSONObject(payload)
                val token = root.optString("accessToken", "").trim()
                val anonymous = root.optBoolean("isAnonymous", false)
                if (token.isEmpty() || anonymous) return
                val rawExpiry = root.optLong("accessTokenExpirationTimestampMs", 0L)
                val expiresAt = if (rawExpiry > System.currentTimeMillis()) {
                    rawExpiry
                } else {
                    System.currentTimeMillis() + DEFAULT_TOKEN_LIFETIME_MS
                }
                val clientId = root.optString("clientId", "").trim().ifEmpty { null }
                deferred.complete(
                    HarvestedToken(
                        accessToken = token,
                        expiresAtMs = expiresAt,
                        clientId = clientId,
                        spDc = spDc,
                    ),
                )
            }
        }
    }

    private const val HOOK_SCRIPT = """
(function () {
  if (window.__skiftTokenHook) return;
  window.__skiftTokenHook = true;
  var report = function (body) {
    try { SkiftSpotifyTokenBridge.onTokenPayload(body); } catch (e) {}
  };
  var isToken = function (u) {
    try { return String(u).indexOf('/api/token') !== -1; } catch (e) { return false; }
  };
  var origFetch = window.fetch;
  if (origFetch) {
    window.fetch = function (input, init) {
      var url = (input && input.url) ? input.url : input;
      var result = origFetch.apply(this, arguments);
      if (isToken(url)) {
        try {
          result.then(function (res) {
            res.clone().text().then(report).catch(function () {});
          }).catch(function () {});
        } catch (e) {}
      }
      return result;
    };
  }
  var origOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (method, url) {
    this.__skiftUrl = url;
    return origOpen.apply(this, arguments);
  };
  var origSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.send = function () {
    var xhr = this;
    try {
      xhr.addEventListener('load', function () {
        if (isToken(xhr.__skiftUrl)) {
          try { report(xhr.responseText); } catch (e) {}
        }
      });
    } catch (e) {}
    return origSend.apply(this, arguments);
  };
})();
"""
}
