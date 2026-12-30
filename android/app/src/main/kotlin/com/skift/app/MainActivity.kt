package com.skift.app

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.IntentFilter
import android.os.BatteryManager
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.view.KeyEvent
import android.view.WindowManager
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import java.io.File
import com.skift.app.audio.AudioOutputManager
import com.skift.app.audio.SkiftUiSoundPlayer
import com.skift.app.audio.bitperfect.BitPerfectBridge
import com.skift.app.dsp.SkiftDspEngine
import com.skift.app.dsp.SystemEqualizerManager
import com.skift.app.discord.DiscordPresenceBridge
import com.skift.app.security.DeviceIdentityBridge
import com.skift.app.spotify.SpotifyAuthBridge
import com.skift.app.video.SkiftVideoEngine
import com.skift.app.visualizer.SkiftAudioFftTap
import com.skift.app.visualizer.NcsWebGlViewFactory
import com.skift.app.widget.SkiftWidgetBridge
import com.skift.app.ytmusic.SkiftInnerTubeXBridge
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val LOCAL_FOLDER_CHANNEL = "com.skift.app/local_folder"
        private const val SHARE_CHANNEL = "com.skift.app/share"
        private const val UI_SOUND_CHANNEL = "com.skift.app/ui_sound"
        private const val WINDOW_FOCUS_CHANNEL = "com.skift.app/window_focus"
        private const val REQ_PICK_MUSIC_FOLDER = 49102
        private const val REQ_SAVE_DOCUMENT = 49103
    }

    private var pickingDownloads = false
    private var pendingFolderResult: MethodChannel.Result? = null
    private var pendingDocument: Pair<ByteArray, MethodChannel.Result>? = null
    private var windowFocusChannel: MethodChannel? = null
    private var libraryRefreshRate = 0f
    private var playerKeepAwake = false
    private var deskWatching = false
    private var deskCharging = false
    private fun updateAwakeFlag() {
        if (playerKeepAwake || (deskWatching && deskCharging)) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    private val battery = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (!deskWatching) return
            val status = intent.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
            deskCharging = intent.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0 &&
                (status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL)
            updateAwakeFlag()
        }
    }

    private fun watchDeskPower(active: Boolean) {
        if (deskWatching == active) return
        deskWatching = active
        if (active) {
            registerReceiver(battery, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        } else {
            unregisterReceiver(battery)
            deskCharging = false
            updateAwakeFlag()
        }
    }

    // Make one seamless rate request on tab entry, never during a card tap.
    // Leave explicit display modes and other window preferences untouched.
    private fun setLibraryMotionActive(active: Boolean) {
        val params = window.attributes
        if (!active) {
            if (libraryRefreshRate > 0f && params.preferredRefreshRate == libraryRefreshRate) {
                params.preferredRefreshRate = 0f
                window.attributes = params
            }
            libraryRefreshRate = 0f
            return
        }
        if (params.preferredDisplayModeId != 0 || params.preferredRefreshRate != 0f) return
        val display = window.decorView.display ?: return
        val current = display.mode
        val rate = display.supportedModes.asSequence()
            .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
            .map { it.refreshRate }
            .filter { it > 60.5f }
            .minByOrNull { kotlin.math.abs(it - 120f) } ?: return
        if (rate < current.refreshRate - 0.5f) return
        params.preferredRefreshRate = rate
        window.attributes = params
        libraryRefreshRate = rate
    }
    private val uiSoundPlayer by lazy { SkiftUiSoundPlayer(applicationContext) }
    private val audioOutputManager by lazy { AudioOutputManager(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        @Suppress("DEPRECATION")
        window.statusBarColor = Color.TRANSPARENT
        @Suppress("DEPRECATION")
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                    } else {
                        WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                    }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val app = applicationContext
        WaveformBridge.attach(app, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.skift.app/automix")
            .setMethodCallHandler { call, result ->
                if (call.method != "window") {
                    result.notImplemented()
                } else {
                    AutomixDecoder.worker.execute {
                        val pcm = try {
                            AutomixDecoder.read(app, requireNotNull(call.argument<String>("path")),
                                requireNotNull(call.argument<Int>("startMs")), requireNotNull(call.argument<Int>("lengthMs")))
                        } catch (_: Exception) { null }
                        result.success(pcm)
                    }
                }
            }
        LauncherIcons.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        BitPerfectBridge.attach(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        BitPerfectBridge.handleIntent(intent)
        window.decorView.post { uiSoundPlayer.preload() }
        audioOutputManager.attach(flutterEngine.dartExecutor.binaryMessenger)
        SkiftWidgetBridge.attach(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        SkiftDspEngine.attachToFlutterEngine(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        SystemEqualizerManager.attach(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        DeviceIdentityBridge.attach(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        SpotifyAuthBridge.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        DiscordPresenceBridge.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        SkiftInnerTubeXBridge.attach(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        SkiftVideoEngine.attach(
            applicationContext,
            flutterEngine.renderer,
            flutterEngine.dartExecutor.binaryMessenger,
        )
        flutterEngine.platformViewsController.registry.registerViewFactory(
            NcsWebGlViewFactory.VIEW_TYPE,
            NcsWebGlViewFactory(flutterEngine.dartExecutor.binaryMessenger),
        )
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LOCAL_FOLDER_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveDownload", "deleteDownload", "downloadExists" -> {
                    kotlin.concurrent.thread {
                        try {
                            val uri = Uri.parse(requireNotNull(call.argument<String>("uri")))
                            val value: Any = when (call.method) {
                                "saveDownload" -> saveDownload(
                                    uri, File(requireNotNull(call.argument<String>("source"))),
                                    requireNotNull(call.argument<String>("name"))
                                ).toString()
                                "deleteDownload" -> DocumentsContract.deleteDocument(contentResolver, uri)
                                else -> contentResolver.openFileDescriptor(uri, "r")?.use { true } ?: false
                            }
                            result.success(value)
                        } catch (e: Exception) {
                            result.error("DOCUMENT_ERROR", e.message, null)
                        }
                    }
                }
                "pickDirectory", "pickDownloadsDirectory" -> {
                    if (pendingFolderResult != null) {
                        result.error("ALREADY_ACTIVE", "Folder picker already open", null)
                        return@setMethodCallHandler
                    }
                    pickingDownloads = call.method == "pickDownloadsDirectory"
                    pendingFolderResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                        if (pickingDownloads) addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                        addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                        )
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_MUSIC_FOLDER)
                    } catch (e: Exception) {
                        pendingFolderResult = null
                        result.error("PICKER_ERROR", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SHARE_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "shareText" -> {
                    val text = call.argument<String>("text")?.trim().orEmpty()
                    val subject = call.argument<String>("subject")?.trim().orEmpty()
                    val chooserTitle = call.argument<String>("title")?.trim().orEmpty()
                        .ifEmpty { "Share music" }
                    if (text.isEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                            if (subject.isNotEmpty()) {
                                putExtra(Intent.EXTRA_SUBJECT, subject)
                            }
                        }
                        val chooser = Intent.createChooser(sendIntent, chooserTitle)
                        startActivity(chooser)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_ERROR", e.message, null)
                    }
                }
                "openUrl" -> {
                    val rawUrl = call.argument<String>("url")?.trim().orEmpty()
                    val parsedUri = try {
                        Uri.parse(rawUrl)
                    } catch (_: Exception) {
                        null
                    }
                    val scheme = parsedUri?.scheme?.lowercase()
                    if (parsedUri == null || (scheme != "https" && scheme != "http") || parsedUri.host.isNullOrEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val viewIntent = Intent(Intent.ACTION_VIEW, parsedUri).apply {
                            addCategory(Intent.CATEGORY_BROWSABLE)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(viewIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("OPEN_URL_ERROR", e.message, null)
                    }
                }
                "saveEqPreset" -> {
                    val json = call.argument<Boolean>("json") == true
                    val text = call.argument<String>("text")
                    val requestedName = call.argument<String>("fileName")?.trim().orEmpty()
                    val defaultName = if (json) "Skift EQ.json" else "ParametricEQ.txt"
                    val fileName = requestedName
                        .replace(Regex("[^A-Za-z0-9._ -]+"), "_")
                        .trim()
                        .ifEmpty { defaultName }
                    if (text.isNullOrBlank()) {
                        result.error("INVALID_PRESET", "Empty preset", null)
                    } else {
                        chooseDestination(text.toByteArray(Charsets.UTF_8),
                            fileName, result,
                            if (json) "application/json" else "text/plain")
                    }
                }
                "saveImageToGallery" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val rawName = call.argument<String>("fileName")?.trim().orEmpty()
                    val album = call.argument<String>("album")?.trim().orEmpty()
                        .ifEmpty { "Skift" }
                    if (bytes == null || bytes.isEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val safeName = rawName
                        .replace(Regex("[^A-Za-z0-9._-]"), "_")
                        .ifEmpty { "lyric_card_${System.currentTimeMillis()}.png" }
                        .let { if (it.endsWith(".png", ignoreCase = true)) it else "$it.png" }
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                        chooseDestination(bytes, safeName, result)
                        return@setMethodCallHandler
                    }
                    Thread {
                        val saved = try {
                            savePngToGallery(bytes, safeName, album)
                        } catch (e: Exception) {
                            android.util.Log.w("Skift", "Gallery write failed, opening Save As", e)
                            false
                        }
                        runOnUiThread {
                            if (saved) result.success(true)
                            else chooseDestination(bytes, safeName, result)
                        }
                    }.start()
                }
                "shareImage" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val rawName = call.argument<String>("fileName")?.trim().orEmpty()
                    val caption = call.argument<String>("caption")?.trim().orEmpty()
                    val chooserTitle = call.argument<String>("title")?.trim().orEmpty()
                        .ifEmpty { "Share lyric card" }
                    if (bytes == null || bytes.isEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val safeName = rawName
                        .replace(Regex("[^A-Za-z0-9._-]"), "_")
                        .ifEmpty { "lyric_card_${System.currentTimeMillis()}.png" }
                        .let { if (it.endsWith(".png", ignoreCase = true)) it else "$it.png" }
                    Thread {
                        try {
                            val shareDir = File(cacheDir, "lyric_cards").apply { mkdirs() }
                            // Keep cacheDir tidy by keeping only the most recent 5 exported cards.
                            shareDir.listFiles()
                                ?.sortedByDescending { it.lastModified() }
                                ?.drop(5)
                                ?.forEach { it.delete() }
                            val outFile = File(shareDir, safeName)
                            outFile.writeBytes(bytes)
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                outFile
                            )
                            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "image/png"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                if (caption.isNotEmpty()) {
                                    putExtra(Intent.EXTRA_TEXT, caption)
                                }
                                clipData = ClipData.newRawUri("Lyric Card", uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            val chooser = Intent.createChooser(sendIntent, chooserTitle).apply {
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            runOnUiThread {
                                try {
                                    startActivity(chooser)
                                    result.success(true)
                                } catch (e: Exception) {
                                    result.error("SHARE_IMAGE_ERROR", e.message, null)
                                }
                            }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("SHARE_IMAGE_ERROR", e.message, null) }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UI_SOUND_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    val cue = call.argument<String>("cue") ?: "tap"
                    uiSoundPlayer.play(cue)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        windowFocusChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WINDOW_FOCUS_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "setLibraryMotionActive" -> {
                        setLibraryMotionActive(call.arguments == true)
                        result.success(null)
                    }
                    "watchDeskPower" -> {
                        watchDeskPower(call.arguments == true)
                        result.success(true)
                    }
                    "setKeepScreenOn" -> {
                        playerKeepAwake = call.argument<Boolean>("enabled") ?: false
                        updateAwakeFlag()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        windowFocusChannel?.invokeMethod("focusChanged", hasFocus)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        BitPerfectBridge.handleIntent(intent)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (audioOutputManager.handleVolumeKeyEvent(event)) {
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onStart() {
        super.onStart()
        SkiftAudioFftTap.setAppInForeground(true)
        NcsWebGlViewFactory.setAppInForeground(true)
    }

    override fun onStop() {
        watchDeskPower(false)
        SkiftAudioFftTap.setAppInForeground(false)
        NcsWebGlViewFactory.setAppInForeground(false)
        super.onStop()
    }

    override fun onDestroy() {
        watchDeskPower(false)
        SkiftDspEngine.presets?.run {
            notifySelection = null
            if (session.preview != null) control("cancelPreview",emptyMap<Any,Any>())
        }
        windowFocusChannel = null
        SkiftWidgetBridge.detach()
        SkiftVideoEngine.detach()
        BitPerfectBridge.detach()
        SpotifyAuthBridge.detach()
        DiscordPresenceBridge.detach()
        SystemEqualizerManager.detach()
        audioOutputManager.stop()
        uiSoundPlayer.release()
        super.onDestroy()
    }

    private fun chooseDestination(bytes: ByteArray, name: String, result: MethodChannel.Result, mime: String = "image/png") {
        if (pendingDocument != null || isFinishing || isDestroyed) {
            result.error("SAVE_BUSY", "Cannot open file picker", null)
            return
        }
        pendingDocument = bytes to result
        try {
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mime
                putExtra(Intent.EXTRA_TITLE, name)
            }
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_SAVE_DOCUMENT)
        } catch (e: Exception) {
            pendingDocument = null
            result.error("SAVE_PICKER_ERROR", e.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_SAVE_DOCUMENT) {
            val (bytes, result) = pendingDocument ?: return
            pendingDocument = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result.success("cancelled")
                return
            }
            Thread {
                try {
                    checkNotNull(contentResolver.openOutputStream(uri, "wt")).use { it.write(bytes) }
                    runOnUiThread { result.success("file") }
                } catch (e: Exception) {
                    runOnUiThread { result.error("SAVE_IMAGE_ERROR", e.message, null) }
                }
            }.start()
            return
        }
        if (SpotifyAuthBridge.handleActivityResult(requestCode, resultCode, data)) {
            return
        }
        if (requestCode == REQ_PICK_MUSIC_FOLDER) {
            val callback = pendingFolderResult
            pendingFolderResult = null
            if (callback == null) return

            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }

            val treeUri: Uri = data.data!!
            if (pickingDownloads) {
                try {
                    val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    check((data.flags and flags) == flags)
                    contentResolver.takePersistableUriPermission(treeUri, flags)
                    callback.success(treeUri.toString())
                } catch (e: Exception) {
                    callback.error("FOLDER_ACCESS", e.message, null)
                }
                return
            }
            try {
                contentResolver.takePersistableUriPermission(
                    treeUri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (_: SecurityException) {
                // Non-fatal: direct filesystem read uses READ_MEDIA_AUDIO / READ_EXTERNAL_STORAGE
            }

            val resolvedPath = resolveTreeUriToFilePath(treeUri)
            callback.success(resolvedPath)
            return
        }
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun saveDownload(tree: Uri, source: File, name: String): Uri {
        val parent = DocumentsContract.buildDocumentUriUsingTree(
            tree, DocumentsContract.getTreeDocumentId(tree)
        )
        val mime = when (name.substringAfterLast('.').lowercase()) {
            "flac" -> "audio/flac"
            "m4a", "mp4" -> "audio/mp4"
            "mp3" -> "audio/mpeg"
            "webm" -> "audio/webm"
            "opus", "ogg" -> "audio/ogg"
            "aac" -> "audio/aac"
            else -> "application/octet-stream"
        }
        val document = checkNotNull(DocumentsContract.createDocument(contentResolver, parent, mime, name))
        try {
            checkNotNull(contentResolver.openOutputStream(document)).use { output ->
                source.inputStream().use { input -> check(input.copyTo(output) == source.length()) }
            }
            return document
        } catch (e: Exception) {
            runCatching { DocumentsContract.deleteDocument(contentResolver, document) }
            throw e
        }
    }

    private fun resolveTreeUriToFilePath(treeUri: Uri): String? {
        val docId = try {
            DocumentsContract.getTreeDocumentId(treeUri)
        } catch (_: Exception) {
            return null
        } ?: return null

        val parts = docId.split(":", limit = 2)
        val volume = parts[0]
        val relPath = if (parts.size > 1) parts[1].trim('/') else ""

        return if (volume.equals("primary", ignoreCase = true)) {
            val root = Environment.getExternalStorageDirectory().absolutePath
            if (relPath.isEmpty()) root else "$root/$relPath"
        } else if (volume.equals("home", ignoreCase = true)) {
            val root = "${Environment.getExternalStorageDirectory().absolutePath}/Documents"
            if (relPath.isEmpty()) root else "$root/$relPath"
        } else if (volume.isNotEmpty()) {
            if (relPath.isEmpty()) "/storage/$volume" else "/storage/$volume/$relPath"
        } else {
            null
        }
    }

    @androidx.annotation.RequiresApi(Build.VERSION_CODES.Q)
    private fun savePngToGallery(bytes: ByteArray, fileName: String, album: String): Boolean {
        val resolver = applicationContext.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(
                MediaStore.Images.Media.RELATIVE_PATH,
                "${Environment.DIRECTORY_PICTURES}/$album/"
            )
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = resolver.insert(collection, values)
            ?: return false
        try {
            resolver.openOutputStream(uri)?.use { out ->
                out.write(bytes)
                out.flush()
            } ?: run {
                resolver.delete(uri, null, null)
                return false
            }
            val done = ContentValues().apply {
                put(MediaStore.Images.Media.IS_PENDING, 0)
            }
            check(resolver.update(uri, done, null, null) > 0)
            return true
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }
}
