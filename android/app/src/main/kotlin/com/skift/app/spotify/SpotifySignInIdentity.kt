package com.skift.app.spotify

import android.os.Build
import android.webkit.WebSettings
import android.webkit.WebView
import androidx.webkit.UserAgentMetadata
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature

/**
 * Mirrors Skift Spotify WebView identity setup:
 * - Strips WebView `; wv` markers from the user agent.
 * - Sets matching Chrome `UserAgentMetadata` client hints.
 * - Clears the `X-Requested-With` origin allowlist and injects
 *   `X-Requested-With: XMLHttpRequest` on same-origin fetch/XHR requests on
 *   Spotify sign-in origins.
 */
internal object SpotifySignInIdentity {
    private val CHROME_VERSION = Regex("""Chrome/(\d+)((?:\.\d+)*)""")
    private val WV_TOKEN = Regex(""";\s*wv(?=[;)])""")
    private val VERSION_TOKEN = Regex("""\s*Version/\d+(?:\.\d+)*""")

    val SPOTIFY_SIGN_IN_ORIGINS = setOf(
        "https://accounts.spotify.com",
        "https://challenge.spotify.com",
    )

    private const val PLAIN_REQUESTED_WITH_SCRIPT = """
(function () {
  if (window.__skiftSpotifyXrw) return;
  window.__skiftSpotifyXrw = true;
  var H = 'X-Requested-With', V = 'XMLHttpRequest';
  function sameOrigin(u) {
    try { return new URL(u, location.href).origin === location.origin; } catch (e) { return false; }
  }
  var origFetch = window.fetch;
  if (origFetch) {
    window.fetch = function (input, init) {
      try {
        var isRequest = typeof Request !== 'undefined' && input instanceof Request;
        var url = isRequest ? input.url : String(input);
        if (sameOrigin(url)) {
          var headers = new Headers((init && init.headers) || (isRequest ? input.headers : undefined));
          if (!headers.has(H)) {
            headers.set(H, V);
            init = Object.assign({}, init || {}, { headers: headers });
          }
        }
      } catch (e) {}
      return origFetch.call(this, input, init);
    };
  }
  var proto = XMLHttpRequest.prototype;
  var open = proto.open, setHeader = proto.setRequestHeader, send = proto.send;
  proto.open = function (method, url) {
    this.__lrSame = sameOrigin(url);
    this.__lrHasXrw = false;
    return open.apply(this, arguments);
  };
  proto.setRequestHeader = function (name, value) {
    if (String(name).toLowerCase() === 'x-requested-with') this.__lrHasXrw = true;
    return setHeader.apply(this, arguments);
  };
  proto.send = function () {
    try {
      if (this.__lrSame && !this.__lrHasXrw) setHeader.call(this, H, V);
    } catch (e) {}
    return send.apply(this, arguments);
  };
})();
"""

    fun browserUserAgent(rawUa: String?): String {
        if (rawUa.isNullOrBlank()) return ""
        return rawUa
            .replace(WV_TOKEN, "")
            .replace(VERSION_TOKEN, "")
            .replace(Regex("""\s{2,}"""), " ")
            .trim()
    }

    private fun chromeVersionOf(userAgent: String?): Pair<String, String>? {
        val match = CHROME_VERSION.find(userAgent ?: return null) ?: return null
        val major = match.groupValues[1]
        val full = major + match.groupValues[2].ifEmpty { ".0.0.0" }
        return major to full
    }

    fun apply(webView: WebView, settings: WebSettings) {
        settings.userAgentString = browserUserAgent(settings.userAgentString)
        val version = chromeVersionOf(settings.userAgentString)

        if (version != null && WebViewFeature.isFeatureSupported(WebViewFeature.USER_AGENT_METADATA)) {
            val (major, full) = version
            fun brand(name: String, maj: String, fullVersion: String) =
                UserAgentMetadata.BrandVersion.Builder()
                    .setBrand(name)
                    .setMajorVersion(maj)
                    .setFullVersion(fullVersion)
                    .build()
            val brands = listOf(
                brand("Google Chrome", major, full),
                brand("Chromium", major, full),
                brand("Not_A Brand", "24", "24.0.0.0"),
            )
            runCatching {
                WebSettingsCompat.setUserAgentMetadata(
                    settings,
                    UserAgentMetadata.Builder()
                        .setBrandVersionList(brands)
                        .setFullVersion(full)
                        .setPlatform("Android")
                        .setPlatformVersion(Build.VERSION.RELEASE ?: "")
                        .setModel(Build.MODEL ?: "")
                        .setMobile(true)
                        .build(),
                )
            }
        }

        if (WebViewFeature.isFeatureSupported(WebViewFeature.REQUESTED_WITH_HEADER_ALLOW_LIST)) {
            runCatching {
                WebSettingsCompat.setRequestedWithHeaderOriginAllowList(settings, emptySet())
            }
        }

        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            runCatching {
                WebViewCompat.addDocumentStartJavaScript(
                    webView,
                    PLAIN_REQUESTED_WITH_SCRIPT,
                    SPOTIFY_SIGN_IN_ORIGINS,
                )
            }
        }
    }
}
