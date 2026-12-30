package com.skift.app.spotify

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView

/**
 * Full-screen in-app Spotify login matching Skift `SpotifyLoginScreen`.
 * Lets the real `accounts.spotify.com` page handle sign-in (email, password,
 * Google, Facebook, Apple), then returns the `sp_dc` cookie once navigation
 * lands on `https://open.spotify.com`.
 */
class SpotifyLoginActivity : Activity() {
    companion object {
        const val EXTRA_SP_DC = "sp_dc"
        private const val LOGIN_URL =
            "https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F"
        private val LOGIN_HOST_SUFFIXES = listOf(
            "spotify.com",
            "scdn.co",
            "google.com",
            "gstatic.com",
            "facebook.com",
            "apple.com",
        )

        private fun isLoginHost(uri: Uri?): Boolean {
            if (uri?.scheme != "https") return false
            val host = uri.host?.lowercase() ?: return false
            return LOGIN_HOST_SUFFIXES.any { host == it || host.endsWith(".$it") }
        }
    }

    private var webView: WebView? = null
    private var completed = false

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.parseColor("#121212"))
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        }

        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setBackgroundColor(Color.parseColor("#121212"))
            val padH = dp(16)
            val padV = dp(12)
            setPadding(padH, padV, padH, padV)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            )
        }

        val title = TextView(this).apply {
            text = "Sign in to Spotify"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(
                0,
                LinearLayout.LayoutParams.WRAP_CONTENT,
                1f,
            )
        }

        val closeButton = TextView(this).apply {
            text = "Close"
            setTextColor(Color.parseColor("#B3B3B3"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            setPadding(dp(12), dp(6), dp(4), dp(6))
            setOnClickListener {
                setResult(RESULT_CANCELED)
                finish()
            }
        }

        topBar.addView(title)
        topBar.addView(closeButton)

        val progressBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            isIndeterminate = false
            max = 100
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(2),
            )
            visibility = View.VISIBLE
        }

        val wv = WebView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f,
            )
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            SpotifySignInIdentity.apply(this, settings)
            setBackgroundColor(Color.parseColor("#121212"))

            val cookies = CookieManager.getInstance()
            cookies.setAcceptCookie(true)
            cookies.setAcceptThirdPartyCookies(this, true)

            webChromeClient = object : WebChromeClient() {
                override fun onProgressChanged(view: WebView?, newProgress: Int) {
                    progressBar.progress = newProgress
                    progressBar.visibility = if (newProgress >= 100) View.GONE else View.VISIBLE
                }
            }

            webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(
                    view: WebView,
                    request: WebResourceRequest,
                ): Boolean = !isLoginHost(request.url)

                override fun onPageFinished(view: WebView, url: String?) {
                    if (completed || url?.startsWith("https://open.spotify.com") != true) return
                    val rawCookies = CookieManager.getInstance().getCookie("https://open.spotify.com")
                        ?: return
                    val spDc = rawCookies.split(";")
                        .map { it.trim() }
                        .firstOrNull { it.startsWith("sp_dc=") }
                        ?.substringAfter("=")
                        ?.takeIf { it.isNotBlank() }
                        ?: return

                    completed = true
                    view.visibility = View.GONE
                    val data = Intent().putExtra(EXTRA_SP_DC, spDc)
                    setResult(RESULT_OK, data)
                    finish()
                }
            }
        }

        root.addView(topBar)
        root.addView(progressBar)
        root.addView(wv)
        setContentView(root)

        webView = wv
        wv.loadUrl(LOGIN_URL)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        val wv = webView
        if (wv != null && wv.canGoBack()) {
            wv.goBack()
        } else {
            @Suppress("DEPRECATION")
            super.onBackPressed()
        }
    }

    override fun onDestroy() {
        webView?.stopLoading()
        webView?.destroy()
        webView = null
        super.onDestroy()
    }

    private fun dp(value: Int): Int = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP,
        value.toFloat(),
        resources.displayMetrics,
    ).toInt()
}
