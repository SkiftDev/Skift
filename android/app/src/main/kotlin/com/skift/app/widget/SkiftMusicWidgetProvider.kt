package com.skift.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.RectF
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.widget.RemoteViews
import com.skift.app.MainActivity
import com.skift.app.R
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Native Android home-screen Now Playing widget for Skift.
 *
 * Mirrors live track metadata, rounded album artwork, and Prev / Play-Pause /
 * Next transport actions pushed from Flutter over `com.skift.app/home_widget`,
 * and falls back cleanly to standard Android media-button intents when the UI
 * Activity is backgrounded.
 */
class SkiftMusicWidgetProvider : AppWidgetProvider() {
    companion object {
        const val ACTION_PLAY_PAUSE = "com.skift.app.widget.ACTION_PLAY_PAUSE"
        const val ACTION_NEXT = "com.skift.app.widget.ACTION_NEXT"
        const val ACTION_PREV = "com.skift.app.widget.ACTION_PREV"
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        SkiftWidgetBridge.renderWidgets(context, appWidgetManager, appWidgetIds)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_PLAY_PAUSE -> SkiftWidgetBridge.handleTransportAction(context, "playPause", KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)
            ACTION_NEXT -> SkiftWidgetBridge.handleTransportAction(context, "next", KeyEvent.KEYCODE_MEDIA_NEXT)
            ACTION_PREV -> SkiftWidgetBridge.handleTransportAction(context, "previous", KeyEvent.KEYCODE_MEDIA_PREVIOUS)
        }
    }
}

object SkiftWidgetBridge {
    private const val CHANNEL_NAME = "com.skift.app/home_widget"
    private const val PREFS_NAME = "skift_home_widget_v1"
    private const val KEY_TITLE = "title"
    private const val KEY_ARTIST = "artist"
    private const val KEY_ARTWORK_URL = "artworkUrl"
    private const val KEY_LOCAL_ARTWORK = "localArtworkPath"
    private const val KEY_IS_PLAYING = "isPlaying"
    private const val KEY_SOURCE_LABEL = "sourceLabel"

    private val mainHandler = Handler(Looper.getMainLooper())
    private val artExecutor = Executors.newSingleThreadExecutor()

    @Volatile
    private var methodChannel: MethodChannel? = null

    @Volatile
    private var cachedArtKey: String = ""

    @Volatile
    private var cachedArtBitmap: Bitmap? = null

    fun attach(messenger: BinaryMessenger, appContext: Context) {
        val channel = MethodChannel(messenger, CHANNEL_NAME)
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidget" -> {
                    val title = call.argument<String>("title")?.trim().orEmpty()
                    val artist = call.argument<String>("artist")?.trim().orEmpty()
                    val artworkUrl = call.argument<String>("artworkUrl")?.trim().orEmpty()
                    val localArtworkPath = call.argument<String>("localArtworkPath")?.trim().orEmpty()
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                    val sourceLabel = call.argument<String>("sourceLabel")?.trim().orEmpty()
                    saveAndRefresh(
                        context = appContext,
                        title = title,
                        artist = artist,
                        artworkUrl = artworkUrl,
                        localArtworkPath = localArtworkPath,
                        isPlaying = isPlaying,
                        sourceLabel = sourceLabel,
                    )
                    result.success(true)
                }
                "isPinSupported" -> {
                    val supported = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        AppWidgetManager.getInstance(appContext).isRequestPinAppWidgetSupported
                    } else {
                        false
                    }
                    result.success(supported)
                }
                "requestPinWidget" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val mgr = AppWidgetManager.getInstance(appContext)
                        if (mgr.isRequestPinAppWidgetSupported) {
                            val provider = ComponentName(appContext, SkiftMusicWidgetProvider::class.java)
                            val ok = mgr.requestPinAppWidget(provider, null, null)
                            result.success(ok)
                            return@setMethodCallHandler
                        }
                    }
                    result.success(false)
                }
                "getActiveWidgetCount" -> {
                    val mgr = AppWidgetManager.getInstance(appContext)
                    val ids = mgr.getAppWidgetIds(
                        ComponentName(appContext, SkiftMusicWidgetProvider::class.java),
                    )
                    result.success(ids.size)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun detach() {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
    }

    fun handleTransportAction(context: Context, flutterAction: String, mediaKeyCode: Int) {
        val ch = methodChannel
        if (ch != null) {
            mainHandler.post {
                try {
                    ch.invokeMethod("widgetAction", mapOf("action" to flutterAction))
                } catch (_: Exception) {
                    dispatchMediaButtonFallback(context, mediaKeyCode)
                }
            }
            return
        }
        dispatchMediaButtonFallback(context, mediaKeyCode)
    }

    private fun dispatchMediaButtonFallback(context: Context, keyCode: Int) {
        try {
            val downIntent = Intent(Intent.ACTION_MEDIA_BUTTON).apply {
                component = ComponentName(
                    context.packageName,
                    "com.ryanheise.audioservice.MediaButtonReceiver",
                )
                putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, keyCode))
            }
            val upIntent = Intent(Intent.ACTION_MEDIA_BUTTON).apply {
                component = ComponentName(
                    context.packageName,
                    "com.ryanheise.audioservice.MediaButtonReceiver",
                )
                putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_UP, keyCode))
            }
            context.sendBroadcast(downIntent)
            context.sendBroadcast(upIntent)
        } catch (_: Exception) {
            // No active audio service running; launch app gracefully.
            try {
                val launch = Intent(context, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                }
                context.startActivity(launch)
            } catch (_: Exception) {}
        }
    }

    private fun saveAndRefresh(
        context: Context,
        title: String,
        artist: String,
        artworkUrl: String,
        localArtworkPath: String,
        isPlaying: Boolean,
        sourceLabel: String,
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(KEY_TITLE, title)
            .putString(KEY_ARTIST, artist)
            .putString(KEY_ARTWORK_URL, artworkUrl)
            .putString(KEY_LOCAL_ARTWORK, localArtworkPath)
            .putBoolean(KEY_IS_PLAYING, isPlaying)
            .putString(KEY_SOURCE_LABEL, sourceLabel)
            .apply()

        val mgr = AppWidgetManager.getInstance(context)
        val ids = mgr.getAppWidgetIds(
            ComponentName(context, SkiftMusicWidgetProvider::class.java),
        )
        if (ids.isEmpty()) return

        renderWidgets(context, mgr, ids)

        val artKey = localArtworkPath.ifEmpty { artworkUrl }
        if (artKey.isNotEmpty() && artKey != cachedArtKey) {
            artExecutor.execute {
                val bmp = loadRoundedArtworkBitmap(localArtworkPath, artworkUrl)
                if (bmp != null) {
                    cachedArtKey = artKey
                    cachedArtBitmap = bmp
                    mainHandler.post {
                        renderWidgets(context, mgr, ids)
                    }
                }
            }
        }
    }

    fun renderWidgets(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        if (appWidgetIds.isEmpty()) return
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val title = prefs.getString(KEY_TITLE, "").orEmpty().ifEmpty { "Nothing Playing" }
        val artist = prefs.getString(KEY_ARTIST, "").orEmpty().ifEmpty { "Tap to open Skift" }
        val isPlaying = prefs.getBoolean(KEY_IS_PLAYING, false)
        val sourceLabel = prefs.getString(KEY_SOURCE_LABEL, "").orEmpty()
        val artKey = prefs.getString(KEY_LOCAL_ARTWORK, "").orEmpty()
            .ifEmpty { prefs.getString(KEY_ARTWORK_URL, "").orEmpty() }

        val eyebrow = when {
            isPlaying && sourceLabel.isNotEmpty() -> "PLAYING · $sourceLabel"
            isPlaying -> "NOW PLAYING"
            else -> "SKIFT"
        }

        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val openPendingIntent = PendingIntent.getActivity(context, 100, openAppIntent, piFlags)

        val prevPending = buildActionPendingIntent(context, SkiftMusicWidgetProvider.ACTION_PREV, 101, piFlags)
        val playPending = buildActionPendingIntent(context, SkiftMusicWidgetProvider.ACTION_PLAY_PAUSE, 102, piFlags)
        val nextPending = buildActionPendingIntent(context, SkiftMusicWidgetProvider.ACTION_NEXT, 103, piFlags)

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_skift_music)
            views.setTextViewText(R.id.widget_status_label, eyebrow)
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_artist, artist)
            views.setImageViewResource(
                R.id.widget_btn_play_pause,
                if (isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )

            val artBmp = if (artKey.isNotEmpty() && artKey == cachedArtKey) cachedArtBitmap else null
            if (artBmp != null && !artBmp.isRecycled) {
                views.setImageViewBitmap(R.id.widget_artwork, artBmp)
            } else {
                views.setImageViewResource(R.id.widget_artwork, R.drawable.ic_widget_music_note)
            }

            views.setOnClickPendingIntent(R.id.widget_root, openPendingIntent)
            views.setOnClickPendingIntent(R.id.widget_info_container, openPendingIntent)
            views.setOnClickPendingIntent(R.id.widget_artwork_frame, openPendingIntent)
            views.setOnClickPendingIntent(R.id.widget_btn_prev, prevPending)
            views.setOnClickPendingIntent(R.id.widget_btn_play_pause, playPending)
            views.setOnClickPendingIntent(R.id.widget_btn_next, nextPending)

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun buildActionPendingIntent(
        context: Context,
        action: String,
        requestCode: Int,
        flags: Int,
    ): PendingIntent {
        val intent = Intent(context, SkiftMusicWidgetProvider::class.java).apply {
            this.action = action
        }
        return PendingIntent.getBroadcast(context, requestCode, intent, flags)
    }

    private fun loadRoundedArtworkBitmap(localPath: String, remoteUrl: String): Bitmap? {
        val raw = try {
            when {
                localPath.isNotEmpty() && File(localPath).exists() -> decodeSampledFile(localPath, 192)
                remoteUrl.startsWith("http://") || remoteUrl.startsWith("https://") -> decodeSampledUrl(remoteUrl, 192)
                else -> null
            }
        } catch (_: Exception) {
            null
        } ?: return null

        return try {
            val size = 192
            val minSide = minOf(raw.width, raw.height).coerceAtLeast(1)
            val left = (raw.width - minSide) / 2
            val top = (raw.height - minSide) / 2
            val square = Bitmap.createBitmap(raw, left, top, minSide, minSide)
            if (square !== raw) raw.recycle()
            val scaled = Bitmap.createScaledBitmap(square, size, size, true)
            if (scaled !== square) square.recycle()

            val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            val rect = Rect(0, 0, size, size)
            val rectF = RectF(rect)
            val radius = size * 0.22f
            canvas.drawRoundRect(rectF, radius, radius, paint)
            paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            canvas.drawBitmap(scaled, rect, rect, paint)
            scaled.recycle()
            out
        } catch (_: Exception) {
            raw
        }
    }

    private fun decodeSampledFile(path: String, reqSize: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val opts = BitmapFactory.Options().apply {
            inSampleSize = calcInSampleSize(bounds.outWidth, bounds.outHeight, reqSize)
        }
        return BitmapFactory.decodeFile(path, opts)
    }

    private fun decodeSampledUrl(urlStr: String, reqSize: Int): Bitmap? {
        val conn = (URL(urlStr).openConnection() as? HttpURLConnection) ?: return null
        return try {
            conn.connectTimeout = 5000
            conn.readTimeout = 6000
            conn.instanceFollowRedirects = true
            if (conn.responseCode !in 200..299) return null
            val bytes = conn.inputStream.use { it.readBytes() }
            if (bytes.isEmpty() || bytes.size > 6 * 1024 * 1024) return null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
            val opts = BitmapFactory.Options().apply {
                inSampleSize = calcInSampleSize(bounds.outWidth, bounds.outHeight, reqSize)
            }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
        } finally {
            conn.disconnect()
        }
    }

    private fun calcInSampleSize(width: Int, height: Int, reqSize: Int): Int {
        var inSampleSize = 1
        val halfW = width / 2
        val halfH = height / 2
        while (halfW / inSampleSize >= reqSize && halfH / inSampleSize >= reqSize) {
            inSampleSize *= 2
        }
        return inSampleSize.coerceAtLeast(1)
    }
}
