package com.skift.app.dsp

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.net.Uri
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.media.AudioManager
import android.media.audiofx.DynamicsProcessing
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Base64
import androidx.annotation.RequiresApi
import com.skift.app.xposed.SkiftVarispeedProvider
import com.skift.app.xposed.SkiftXposedStatus
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * Pure zero-Android-dependency log-frequency curve interpolation & band integration math
 * for Android `DynamicsProcessing` and legacy `Equalizer` band mapping.
 */
internal object SystemEqCurveMath {
    val ISO_31_CENTERS_HZ = floatArrayOf(
        20.0f, 25.0f, 31.5f, 40.0f, 50.0f, 63.0f, 80.0f, 100.0f, 125.0f, 160.0f,
        200.0f, 250.0f, 315.0f, 400.0f, 500.0f, 630.0f, 800.0f, 1000.0f, 1250.0f, 1600.0f,
        2000.0f, 2500.0f, 3150.0f, 4000.0f, 5000.0f, 6300.0f, 8000.0f, 10000.0f, 12500.0f, 16000.0f, 20000.0f,
    )

    fun interpolateLogCurve(freqsHz: FloatArray, gainsDb: FloatArray, targetHz: Float): Float {
        val n = minOf(freqsHz.size, gainsDb.size)
        if (n <= 0) return 0f
        if (n == 1 || targetHz <= freqsHz[0]) return gainsDb[0]
        if (targetHz >= freqsHz[n - 1]) return gainsDb[n - 1]
        var lo = 0
        var hi = n - 1
        while (lo + 1 < hi) {
            val mid = (lo + hi) ushr 1
            if (freqsHz[mid] <= targetHz) lo = mid else hi = mid
        }
        val f0 = freqsHz[lo].coerceAtLeast(1f)
        val f1 = freqsHz[hi].coerceAtLeast(f0 + 1e-4f)
        val lf0 = ln(f0.toDouble())
        val lf1 = ln(f1.toDouble())
        val lt = ln(targetHz.coerceAtLeast(1f).toDouble())
        val frac = if (lf1 > lf0) ((lt - lf0) / (lf1 - lf0)).coerceIn(0.0, 1.0) else 0.0
        return (gainsDb[lo] + (gainsDb[hi] - gainsDb[lo]) * frac).toFloat()
    }

    /**
     * Computes the accurate band gain (dB) for a `DynamicsProcessing` band covering `[lowHz, highHz]`
     * by 3-point Simpson log-frequency integration centered on the band's true geometric center
     * `sqrt(lowHz * highHz)`.
     */
    fun computeBandGainDb(
        lowHz: Float,
        highHz: Float,
        freqs: FloatArray,
        gainsL: FloatArray,
        gainsR: FloatArray,
        channel: Int = -1,
    ): Float {
        val fLo = lowHz.coerceIn(15f, 20000f)
        val fHi = highHz.coerceIn(fLo, 20000f)

        fun evalAt(hz: Float): Float {
            return when (channel) {
                0 -> interpolateLogCurve(freqs, gainsL, hz)
                1 -> interpolateLogCurve(freqs, gainsR, hz)
                else -> 0.5f * (interpolateLogCurve(freqs, gainsL, hz) + interpolateLogCurve(freqs, gainsR, hz))
            }
        }

        if (fHi <= fLo * 1.02f) {
            return evalAt(fLo).coerceIn(-15f, 15f)
        }
        val fMid = sqrt((fLo * fHi).toDouble()).toFloat()
        val fQ1 = sqrt((fLo * fMid).toDouble()).toFloat()
        val fQ3 = sqrt((fMid * fHi).toDouble()).toFloat()
        val integrated = (evalAt(fQ1) + 2f * evalAt(fMid) + evalAt(fQ3)) * 0.25f
        return integrated.coerceIn(-15f, 15f)
    }

    /**
     * Computes curvature-weighted Peak-Adaptive `DynamicsProcessing` upper band cutoffs
     * (`20 Hz .. 20 kHz`). On flat/smooth curves this reproduces uniform log-spacing;
     * around sharp Parametric / AutoEQ peaks & notches (`Q = 8..18`), extra bands
     * automatically cluster tightly around the high-curvature region, improving narrow-peak
     * resolution by > 5x over fixed-band grids with zero extra HAL overhead.
     */
    fun computeAdaptiveCutoffs(
        bandCount: Int,
        freqs: FloatArray,
        gainsL: FloatArray,
        gainsR: FloatArray,
        fallbackCutoffs: FloatArray,
    ): FloatArray {
        if (bandCount < 16 || freqs.size < 8 || gainsL.size != freqs.size) {
            return fallbackCutoffs
        }
        val right = if (gainsR.size == freqs.size) gainsR else gainsL
        val nGrid = 256
        val logMin = ln(20.0)
        val logMax = ln(20000.0)
        val dl = (logMax - logMin) / (nGrid - 1)
        val dlOct = dl / ln(2.0)

        val gL = FloatArray(nGrid)
        val gR = FloatArray(nGrid)
        for (i in 0 until nGrid) {
            val hz = exp(logMin + i * dl).toFloat()
            gL[i] = interpolateLogCurve(freqs, gainsL, hz)
            gR[i] = interpolateLogCurve(freqs, right, hz)
        }

        val cdf = DoubleArray(nGrid)
        var maxEnergy = 0.0
        for (i in 1 until nGrid) {
            val slopeL = abs(gL[i] - gL[i - 1]) / dlOct
            val slopeR = abs(gR[i] - gR[i - 1]) / dlOct
            val curvL = if (i < nGrid - 1) abs(gL[i + 1] - 2f * gL[i] + gL[i - 1]) / (dlOct * dlOct) else 0.0
            val curvR = if (i < nGrid - 1) abs(gR[i + 1] - 2f * gR[i] + gR[i - 1]) / (dlOct * dlOct) else 0.0
            val maxSlope = maxOf(slopeL, slopeR)
            val maxCurv = maxOf(curvL, curvR)
            if (maxSlope > maxEnergy) maxEnergy = maxSlope
            val w = 1.0 + minOf(24.0, 0.45 * maxSlope + 0.06 * maxCurv)
            cdf[i] = cdf[i - 1] + w
        }
        // Flat curve fast path: keep exact canonical ISO cutoffs
        if (maxEnergy < 0.15) return fallbackCutoffs

        val total = cdf[nGrid - 1]
        if (!total.isFinite() || total <= 1e-6) return fallbackCutoffs

        val out = FloatArray(bandCount)
        var prev = 20.0
        for (b in 0 until bandCount) {
            if (b == bandCount - 1) {
                out[b] = 20000f
                break
            }
            val target = total * (b + 1).toDouble() / bandCount.toDouble()
            var lo = 0
            var hi = nGrid - 1
            while (lo + 1 < hi) {
                val mid = (lo + hi) ushr 1
                if (cdf[mid] <= target) lo = mid else hi = mid
            }
            val span = (cdf[hi] - cdf[lo]).coerceAtLeast(1e-9)
            val frac = ((target - cdf[lo]) / span).coerceIn(0.0, 1.0)
            val rawHz = exp(logMin + (lo + frac) * dl)
            val rem = bandCount - 1 - b
            val maxHz = 20000.0 / 1.012.pow(rem)
            val hz = rawHz.coerceIn(prev * 1.012, maxHz)
            out[b] = hz.toFloat()
            prev = hz
        }
        return out
    }
}

/**
 * Android System-Wide Multi-App Equalizer using native [DynamicsProcessing]
 * (API 28+) with automatic band-count negotiation (31 -> 15 -> 10) and legacy
 * [Equalizer] fallback so OEM Android HALs (Xiaomi/Qualcomm/Samsung/Pixel)
 * never fail with "AudioEffect: invalid parameter operation".
 */
object SystemEqualizerManager : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    const val METHOD_CHANNEL = "com.skift.app/system_equalizer"
    const val EVENT_CHANNEL = "com.skift.app/system_equalizer_events"

    const val MODE_GLOBAL_MIX = "global_mix"
    const val MODE_SESSIONS = "sessions"

    private const val PREFS_NAME = "skift_system_eq_prefs"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_MODE = "mode"
    private const val KEY_DISABLED_PKGS = "disabled_packages"
    private const val KEY_KNOWN_PKGS = "known_packages"
    private const val KEY_PRECISE_VOL_ENABLED = "precise_volume_enabled"

    /** 64 logarithmically spaced upper cutoffs (20 Hz .. 20 kHz) for high-res DynamicsProcessing. */
    private val ISO_64_CUTOFFS_HZ = FloatArray(64) { idx ->
        if (idx == 63) 20000f
        else (20.0 * (1000.0).pow((idx + 1).toDouble() / 64.0)).toFloat().coerceAtMost(19800f)
    }

    /** 31 ISO 1/3-octave center frequencies matching `GraphicEqLayouts.freqs31`. */
    internal val ISO_31_CENTERS_HZ: FloatArray
        get() = SystemEqCurveMath.ISO_31_CENTERS_HZ

    /** 31 ISO 1/3-octave upper cutoff frequencies (geometric midpoints between centers). */
    private val ISO_31_CUTOFFS_HZ = floatArrayOf(
        22.4f, 28.0f, 35.5f, 45.0f, 56.0f, 71.0f, 90.0f, 112.0f, 140.0f, 180.0f,
        224.0f, 280.0f, 355.0f, 450.0f, 560.0f, 710.0f, 900.0f, 1120.0f, 1400.0f, 1800.0f,
        2240.0f, 2800.0f, 3550.0f, 4500.0f, 5600.0f, 7100.0f, 9000.0f, 11200.0f, 14000.0f, 17800.0f, 20000.0f,
    )

    private val ISO_15_CUTOFFS_HZ = floatArrayOf(
        31.6f, 50.2f, 79.4f, 126.5f, 200.0f, 316.2f, 502.0f, 793.7f,
        1264.9f, 2000.0f, 3162.3f, 5019.9f, 7937.3f, 12649.1f, 20000.0f,
    )

    private val ISO_10_CUTOFFS_HZ = floatArrayOf(
        45.2f, 89.4f, 176.8f, 353.6f, 707.1f, 1414.2f, 2828.4f, 5656.9f, 11313.7f, 20000.0f,
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    private val scanExecutor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "skift-af-scanner").apply { isDaemon = true }
    }
    private val scanScheduled = AtomicBoolean(false)
    @Volatile
    private var lastScanCompletedMs: Long = 0L
    private val lock = Any()

    private var appContext: Context? = null
    private var prefs: SharedPreferences? = null
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null

    @Volatile
    private var enabled: Boolean = false

    @Volatile
    private var engineMode: String = MODE_GLOBAL_MIX

    @Volatile
    private var internalSkiftPlaying: Boolean = false

    @Volatile
    private var lastError: String? = null

    // Opt-in System-Wide Precise Volume (100 steps / 1% resolution across external apps)
    @Volatile
    private var preciseVolumeEnabled: Boolean = false
    @Volatile
    private var preciseVolumePercent: Int = 50
    @Volatile
    private var preciseFineGainDb: Float = 0f
    @Volatile
    private var lastAppliedHwStep: Int = -1
    @Volatile
    private var audioOutputSyncCallback: ((Int, Boolean) -> Unit)? = null

    // Latest DSP snapshot: high-res 96-pt L/R curves + 31 ISO fallback + preamp + limiter
    private var currentBands31: FloatArray = FloatArray(31)
    private var currentCurveFreqs: FloatArray = FloatArray(0)
    private var currentCurveGainsL: FloatArray = FloatArray(0)
    private var currentCurveGainsR: FloatArray = FloatArray(0)
    private var currentHasChannelSplit: Boolean = false
    private var currentPreampDb: Float = 0f
    private var currentLimiterEnabled: Boolean = true
    private var currentLimiterThresholdDb: Float = -0.3f
    private var currentBypassed: Boolean = false

    // Full Sound Lab DSP snapshot for rooted AudioFlinger module (liblarrbi_fx.so)
    @Volatile
    private var currentFullDsp: SkiftDspParams = SkiftDspParams(limiterEnabled = true)
    @Volatile
    private var currentSpeedFactor: Float = 1.0f
    @Volatile
    private var currentPitchFactor: Float = 1.0f

    // Live heartbeats reported by external apps hooked via Vector / LSPosed / Xposed
    private val xposedHookHeartbeats = ConcurrentHashMap<String, Long>()
    private const val XPOSED_HEARTBEAT_TTL_MS = 10 * 60 * 1000L

    private class EffectHandle(
        val sessionId: Int,
        val packageName: String,
        val rootEffect: RootAudioEffectBridge.RootEffectSession? = null,
        val dynamics: DynamicsProcessing? = null,
        val dpBandCount: Int = 0,
        val dpCutoffs: FloatArray = FloatArray(0),
        val dpChannelCount: Int = 1,
        val dpHasLimiter: Boolean = false,
        val legacyEq: Equalizer? = null,
        val legacyLoudness: LoudnessEnhancer? = null,
    ) {
        fun release() {
            try {
                rootEffect?.release()
            } catch (_: Throwable) {
            }
            try {
                dynamics?.enabled = false
                dynamics?.release()
            } catch (_: Throwable) {
            }
            try {
                legacyEq?.enabled = false
                legacyEq?.release()
            } catch (_: Throwable) {
            }
            try {
                legacyLoudness?.enabled = false
                legacyLoudness?.release()
            } catch (_: Throwable) {
            }
        }
    }

    private data class KnownAppInfo(
        val packageName: String,
        val appName: String,
        var activeSessionId: Int? = null,
        var lastSeenMs: Long = System.currentTimeMillis(),
    )

    private val attachedEffects = ConcurrentHashMap<Int, EffectHandle>()
    private val knownApps = ConcurrentHashMap<String, KnownAppInfo>()
    private val disabledPackages = ConcurrentHashMap.newKeySet<String>()
    private val iconBase64Cache = ConcurrentHashMap<String, String>()

    @Volatile
    var onActiveEffectStateChanged: (() -> Unit)? = null

    private fun activeHandleForPlaybackSession(sessionId: Int): EffectHandle? {
        if (!enabled || currentBypassed) return null
        if (sessionId > 0) {
            attachedEffects[sessionId]?.let { return it }
        }
        val global = attachedEffects[0]
        if (global != null && !internalSkiftPlaying) {
            return global
        }
        return null
    }

    /** True when Android DynamicsProcessing / Equalizer / LoudnessEnhancer is actively processing Skift's playback session. */
    fun isSystemEqActiveForSession(sessionId: Int): Boolean {
        val h = activeHandleForPlaybackSession(sessionId) ?: return false
        return h.rootEffect == null && (h.dynamics != null || h.legacyEq != null || h.legacyLoudness != null)
    }

    /** True when the rooted AudioFlinger effect (`liblarrbi_fx.so`) is actively processing Skift's playback session. */
    fun isRootEffectActiveForSession(sessionId: Int): Boolean {
        val h = activeHandleForPlaybackSession(sessionId) ?: return false
        return h.rootEffect != null
    }

    fun attach(context: Context, messenger: BinaryMessenger) {
        initContext(context)
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
        pushStateToFlutter()
    }

    fun detach() {
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        eventSink = null
    }

    fun initContext(context: Context) {
        val ctx = context.applicationContext
        if (appContext != null) return
        appContext = ctx
        val sp = ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs = sp
        enabled = sp.getBoolean(KEY_ENABLED, false)
        engineMode = sp.getString(KEY_MODE, MODE_GLOBAL_MIX) ?: MODE_GLOBAL_MIX
        preciseVolumeEnabled = sp.getBoolean(KEY_PRECISE_VOL_ENABLED, false)
        syncPrecisePercentFromSystem(ctx)
        sp.getStringSet(KEY_DISABLED_PKGS, emptySet())?.let {
            disabledPackages.addAll(it)
        }
        sp.getStringSet(KEY_KNOWN_PKGS, emptySet())?.forEach { pkg ->
            if (pkg.isNotBlank() && pkg != ctx.packageName) {
                knownApps.putIfAbsent(
                    pkg,
                    KnownAppInfo(
                        packageName = pkg,
                        appName = resolveAppLabel(ctx, pkg),
                        activeSessionId = null,
                        lastSeenMs = 0L,
                    ),
                )
            }
        }
        if (enabled) {
            startForegroundServiceSafe(ctx)
            reconcileAttachments()
            requestActiveSessionScan(ctx, debounceMs = 150L)
        }
        publishVarispeedToXposed()
    }

    /**
     * Called by [SkiftVarispeedProvider] whenever an external player hooked in
     * Vector / LSPosed / Xposed starts or updates playback. Automatically
     * registers the live sessionId (instant "Playing" status even without DUMP)
     * and prevents double pitch-shifting in `liblarrbi_fx.so`.
     */
    fun onXposedHookHeartbeat(context: Context, packageName: String, sessionId: Int) {
        initContext(context)
        val pkg = packageName.trim()
        if (pkg.isEmpty() || pkg == appContext?.packageName) return
        val wasReady = isRootDspReady()
        xposedHookHeartbeats[pkg] = System.currentTimeMillis()
        if (sessionId > 0) {
            onExternalSessionOpened(context, sessionId, pkg)
        }
        // Immediately reply with latest speed/pitch targeted directly to this hooked app
        publishVarispeedToXposed(targetPackage = pkg, isReply = true)
        // If Root DSP just became ready (both module + Xposed verified), upgrade live attachments!
        if (enabled) {
            if (!wasReady && isRootDspReady()) {
                reconcileAttachments()
            } else {
                applyParamsToAllEffects()
            }
        }
        pushStateToFlutter()
    }

    private fun activeXposedHookPackages(): List<String> {
        val cutoff = System.currentTimeMillis() - XPOSED_HEARTBEAT_TTL_MS
        return xposedHookHeartbeats.entries
            .filter { it.value >= cutoff }
            .map { it.key }
            .sorted()
    }

    private fun isXposedHookActiveNow(): Boolean = activeXposedHookPackages().isNotEmpty()

    /**
     * True when Vector / LSPosed / Xposed is verified active (either via Skift's
     * self-hook or a live music-player varispeed heartbeat).
     */
    private fun isXposedSetupVerified(): Boolean {
        return SkiftXposedStatus.isModuleActiveInFramework() || isXposedHookActiveNow()
    }

    /**
     * Strict all-steps gate: Root DSP Engine activates ONLY when BOTH the
     * AudioFlinger module (`liblarrbi_fx.so`) AND the Vector/Xposed varispeed
     * hook are detected as active so external playback never sounds degraded.
     */
    private fun isRootDspReady(): Boolean {
        return RootAudioEffectBridge.isModuleInstalled() && isXposedSetupVerified()
    }

    private fun isXposedHookActiveForHandle(handle: EffectHandle): Boolean {
        val cutoff = System.currentTimeMillis() - XPOSED_HEARTBEAT_TTL_MS
        if (handle.sessionId == 0 || handle.packageName.startsWith("session.")) {
            return xposedHookHeartbeats.values.any { it >= cutoff }
        }
        val ts = xposedHookHeartbeats[handle.packageName] ?: return false
        return ts >= cutoff
    }

    private fun publishVarispeedToXposed(
        targetPackage: String? = null,
        isReply: Boolean = false,
        forceHeartbeat: Boolean = false,
        modeSwitched: Boolean = false,
    ) {
        val ctx = appContext ?: return
        SkiftVarispeedProvider.publishState(
            context = ctx,
            enabled = enabled,
            bypassed = currentBypassed || internalSkiftPlaying,
            speed = currentSpeedFactor,
            pitch = currentPitchFactor,
            mode = engineMode,
            disabledPackages = disabledPackages,
            targetPackage = targetPackage,
            isReply = isReply,
            forceHeartbeat = forceHeartbeat,
            modeSwitched = modeSwitched,
        )
    }

    /**
     * Schedules an asynchronous AudioFlinger active-track scan (when DUMP is granted)
     * so already-playing apps like YouTube Music immediately flip from "Detected"
     * to "Playing" and receive attached effects without restarting playback.
     */
    fun requestActiveSessionScan(context: Context? = appContext, debounceMs: Long = 0L) {
        val ctx = context?.applicationContext ?: appContext ?: return
        if (!AudioFlingerSessionScanner.hasDumpPermission(ctx)) return
        if (!scanScheduled.compareAndSet(false, true)) return
        val runnable = Runnable {
            scanExecutor.execute {
                try {
                    performActiveSessionScan(ctx)
                } finally {
                    lastScanCompletedMs = System.currentTimeMillis()
                    scanScheduled.set(false)
                }
            }
        }
        if (debounceMs > 0L) {
            mainHandler.postDelayed(runnable, debounceMs)
        } else {
            runnable.run()
        }
    }

    private fun performActiveSessionScan(ctx: Context) {
        val discovered = AudioFlingerSessionScanner.scanActiveSessions(ctx) ?: return
        val now = System.currentTimeMillis()
        var changed = false

        val activeByPkg = HashMap<String, Int>()
        val anyTrackByPkg = HashMap<String, Int>()
        for (sess in discovered) {
            if (sess.sessionId <= 0) continue
            anyTrackByPkg.putIfAbsent(sess.packageName, sess.sessionId)
            if (sess.isActive) {
                activeByPkg[sess.packageName] = sess.sessionId
            }
        }

        // Update / discover active external players
        for ((pkg, sid) in activeByPkg) {
            val label = resolveAppLabel(ctx, pkg)
            ensureIconCached(ctx, pkg)
            val prev = knownApps[pkg]
            if (prev == null || prev.activeSessionId != sid || prev.appName != label) {
                knownApps[pkg] = KnownAppInfo(
                    packageName = pkg,
                    appName = label,
                    activeSessionId = sid,
                    lastSeenMs = now,
                )
                changed = true
            }
        }

        // Also register known apps that have an open (paused) session without marking them Playing
        for ((pkg, _) in anyTrackByPkg) {
            if (!knownApps.containsKey(pkg)) {
                val label = resolveAppLabel(ctx, pkg)
                ensureIconCached(ctx, pkg)
                knownApps[pkg] = KnownAppInfo(
                    packageName = pkg,
                    appName = label,
                    activeSessionId = null,
                    lastSeenMs = now,
                )
                changed = true
            }
        }

        // Clear stale Playing status for apps no longer active in AudioFlinger
        for ((pkg, info) in knownApps) {
            val prevSid = info.activeSessionId
            if (prevSid != null && !activeByPkg.containsKey(pkg)) {
                knownApps[pkg] = info.copy(activeSessionId = null)
                changed = true
            }
        }

        if (changed) {
            persistKnownPackages()
        }

        // Attach / reconcile if Known Players mode is active and any active session is missing
        if (enabled && engineMode == MODE_SESSIONS) {
            val needsAttach = synchronized(lock) {
                activeByPkg.any { (pkg, sid) ->
                    !disabledPackages.contains(pkg) && !attachedEffects.containsKey(sid)
                } || attachedEffects.keys.any { sid ->
                    sid > 0 && !activeByPkg.values.contains(sid)
                }
            }
            if (needsAttach) {
                reconcileAttachments()
                changed = true
            }
        }

        if (changed) {
            pushStateToFlutter()
        }
    }

    /**
     * Copies the bundled flashable APatch / Magisk / KernelSU Root DSP module ZIP
     * from APK assets directly into the device's public Downloads folder.
     */
    private fun downloadRootModuleZip(ctx: Context): Map<String, Any?> {
        val assetPath = "root_modules/${RootAudioEffectBridge.MODULE_ZIP_NAME}"
        val fileName = RootAudioEffectBridge.MODULE_ZIP_NAME
        return try {
            val bytes = ctx.assets.open(assetPath).use { it.readBytes() }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val resolver = ctx.contentResolver
                val collection = MediaStore.Downloads.EXTERNAL_CONTENT_URI
                // Replace any previous copy with the exact same name cleanly
                try {
                    resolver.delete(
                        collection,
                        "${MediaStore.Downloads.DISPLAY_NAME} = ?",
                        arrayOf(fileName),
                    )
                } catch (_: Throwable) {
                }
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                    put(MediaStore.Downloads.MIME_TYPE, "application/zip")
                    put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val uri = resolver.insert(collection, values)
                    ?: return mapOf("success" to false, "error" to "Could not create Downloads entry")
                resolver.openOutputStream(uri)?.use { out ->
                    out.write(bytes)
                    out.flush()
                } ?: return mapOf("success" to false, "error" to "Could not open Downloads stream")
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                mapOf(
                    "success" to true,
                    "displayPath" to "Downloads/$fileName",
                    "bytes" to bytes.size,
                )
            } else {
                @Suppress("DEPRECATION")
                val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                dir.mkdirs()
                val outFile = File(dir, fileName)
                FileOutputStream(outFile).use { out ->
                    out.write(bytes)
                    out.flush()
                }
                mapOf(
                    "success" to true,
                    "displayPath" to outFile.absolutePath,
                    "bytes" to bytes.size,
                )
            }
        } catch (t: Throwable) {
            mapOf(
                "success" to false,
                "error" to (t.message ?: t.javaClass.simpleName),
            )
        }
    }

    fun isEnabled(): Boolean = enabled

    fun isPreciseVolumeEnabled(): Boolean = preciseVolumeEnabled

    fun getPreciseVolumePercent(): Int = preciseVolumePercent

    fun registerAudioOutputSync(callback: ((Int, Boolean) -> Unit)?) {
        audioOutputSyncCallback = callback
    }

    /**
     * Called by [com.skift.app.audio.AudioOutputManager] when the user adjusts
     * Precise Volume via hardware volume keys or the Connect Device sheet.
     * Applies the exact sub-step fine gain (dB) to external apps ONLY when the
     * user has explicitly enabled System-Wide Precise Volume.
     */
    fun onExternalPreciseVolumeUpdated(percent: Int, fineScale: Float) {
        preciseVolumePercent = percent.coerceIn(0, 100)
        if (!preciseVolumeEnabled) {
            if (preciseFineGainDb != 0f) {
                preciseFineGainDb = 0f
                if (enabled) applyParamsToAllEffects()
            }
            pushStateToFlutter()
            return
        }
        preciseFineGainDb = scaleToFineGainDb(fineScale)
        if (enabled) {
            applyParamsToAllEffects()
            appContext?.let { refreshForegroundNotificationSafe(it) }
        }
        pushStateToFlutter()
    }

    fun stepPreciseVolumeFromNotification(context: Context, delta: Int) {
        initContext(context)
        if (!preciseVolumeEnabled) return
        setPreciseVolumePercentInternal((preciseVolumePercent + delta).coerceIn(0, 100), notifyOutputManager = true)
    }

    private fun scaleToFineGainDb(fineScale: Float): Float {
        val safe = fineScale.coerceIn(0f, 1f)
        if (safe <= 0.0005f) return -60f
        if (safe >= 0.999f) return 0f
        return (20.0 * log10(safe.toDouble())).toFloat().coerceIn(-48f, 0f)
    }

    private fun syncPrecisePercentFromSystem(ctx: Context) {
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        val maxHw = try {
            am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        } catch (_: Throwable) {
            15
        }.coerceAtLeast(1)
        val curHw = try {
            am.getStreamVolume(AudioManager.STREAM_MUSIC)
        } catch (_: Throwable) {
            maxHw / 2
        }.coerceIn(0, maxHw)
        lastAppliedHwStep = curHw
        preciseVolumePercent = ((curHw.toDouble() / maxHw.toDouble()) * 100.0)
            .roundToInt()
            .coerceIn(0, 100)
        preciseFineGainDb = 0f
    }

    private fun setPreciseVolumeEnabledInternal(nextEnabled: Boolean) {
        val ctx = appContext
        preciseVolumeEnabled = nextEnabled
        prefs?.edit()?.putBoolean(KEY_PRECISE_VOL_ENABLED, nextEnabled)?.apply()
        if (nextEnabled) {
            if (ctx != null) syncPrecisePercentFromSystem(ctx)
            setPreciseVolumePercentInternal(preciseVolumePercent, notifyOutputManager = true)
        } else {
            preciseFineGainDb = 0f
            if (enabled) {
                applyParamsToAllEffects()
                if (ctx != null) refreshForegroundNotificationSafe(ctx)
            }
            pushStateToFlutter()
        }
    }

    private fun setPreciseVolumePercentInternal(percent: Int, notifyOutputManager: Boolean) {
        val ctx = appContext
        val clamped = percent.coerceIn(0, 100)
        preciseVolumePercent = clamped
        if (!preciseVolumeEnabled || ctx == null) {
            preciseFineGainDb = 0f
            pushStateToFlutter()
            return
        }

        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        val maxHw = try {
            am?.getStreamMaxVolume(AudioManager.STREAM_MUSIC) ?: 15
        } catch (_: Throwable) {
            15
        }.coerceAtLeast(1)

        if (clamped <= 0) {
            lastAppliedHwStep = 0
            preciseFineGainDb = -60f
            try {
                am?.setStreamVolume(AudioManager.STREAM_MUSIC, 0, 0)
            } catch (_: Throwable) {
            }
        } else {
            val targetGain = clamped / 100.0
            val hwStep = ceil(targetGain * maxHw).toInt().coerceIn(1, maxHw)
            val hwGain = hwStep.toDouble() / maxHw.toDouble()
            val fineScale = (targetGain / hwGain).toFloat().coerceIn(0f, 1f)
            preciseFineGainDb = scaleToFineGainDb(fineScale)

            val curHw = try {
                am?.getStreamVolume(AudioManager.STREAM_MUSIC) ?: -1
            } catch (_: Throwable) {
                -1
            }
            if (curHw != hwStep) {
                lastAppliedHwStep = hwStep
                try {
                    am?.setStreamVolume(AudioManager.STREAM_MUSIC, hwStep, 0)
                } catch (_: Throwable) {
                }
            } else {
                lastAppliedHwStep = hwStep
            }
        }

        if (notifyOutputManager) {
            try {
                audioOutputSyncCallback?.invoke(clamped, true)
            } catch (_: Throwable) {
            }
        }
        if (enabled) {
            applyParamsToAllEffects()
            refreshForegroundNotificationSafe(ctx)
        }
        pushStateToFlutter()
    }

    private fun refreshForegroundNotificationSafe(ctx: Context) {
        if (!enabled) return
        try {
            val intent = Intent(ctx, SystemEqualizerService::class.java).apply {
                action = SystemEqualizerService.ACTION_REFRESH_NOTIFICATION
            }
            ctx.startService(intent)
        } catch (_: Throwable) {
        }
    }

    fun onExternalSessionOpened(context: Context, sessionId: Int, packageName: String?) {
        initContext(context)
        if (sessionId <= 0) return
        val pkg = packageName?.trim().orEmpty()
        val ownPkg = appContext?.packageName
        if (pkg.isNotEmpty() && pkg == ownPkg) return

        val resolvedPkg = pkg.ifEmpty { "session.$sessionId" }
        val ctx = appContext ?: context.applicationContext
        val label = if (pkg.isNotEmpty()) resolveAppLabel(ctx, pkg) else "External Player #$sessionId"
        if (pkg.isNotEmpty()) {
            ensureIconCached(ctx, pkg)
        }
        knownApps.compute(resolvedPkg) { _, prev ->
            if (prev == null) {
                KnownAppInfo(
                    packageName = resolvedPkg,
                    appName = label,
                    activeSessionId = sessionId,
                    lastSeenMs = System.currentTimeMillis(),
                )
            } else {
                prev.copy(
                    appName = label,
                    activeSessionId = sessionId,
                    lastSeenMs = System.currentTimeMillis(),
                )
            }
        }
        persistKnownPackages()

        if (enabled && engineMode == MODE_SESSIONS && !disabledPackages.contains(resolvedPkg)) {
            synchronized(lock) {
                val existing = attachedEffects[sessionId]
                if (existing != null) {
                    if (!applyParamsToHandleLocked(existing)) {
                        attachToSessionLocked(sessionId, resolvedPkg)
                    }
                } else {
                    attachToSessionLocked(sessionId, resolvedPkg)
                }
            }
        }
        pushStateToFlutter()
    }

    fun onExternalSessionClosed(context: Context, sessionId: Int, packageName: String?) {
        initContext(context)
        if (sessionId <= 0) return
        synchronized(lock) {
            attachedEffects.remove(sessionId)?.release()
        }
        val pkg = packageName?.trim().orEmpty()
        if (pkg.isNotEmpty()) {
            knownApps[pkg]?.let { info ->
                if (info.activeSessionId == sessionId) {
                    knownApps[pkg] = info.copy(activeSessionId = null)
                }
            }
        } else {
            for ((k, v) in knownApps) {
                if (v.activeSessionId == sessionId) {
                    knownApps[k] = v.copy(activeSessionId = null)
                }
            }
        }
        pushStateToFlutter()
    }

    fun stopFromNotification(context: Context) {
        initContext(context)
        setEnabledInternal(false)
    }

    private fun setEnabledInternal(nextEnabled: Boolean) {
        val ctx = appContext
        enabled = nextEnabled
        lastError = null
        prefs?.edit()?.putBoolean(KEY_ENABLED, nextEnabled)?.apply()
        if (nextEnabled) {
            if (ctx != null) startForegroundServiceSafe(ctx)
            reconcileAttachments()
            if (ctx != null) requestActiveSessionScan(ctx, debounceMs = 80L)
        } else {
            releaseAllEffects()
            // Directly stopService (never send async ACTION_STOP that can race with re-enabling!)
            if (ctx != null) stopForegroundServiceSafe(ctx)
        }
        publishVarispeedToXposed()
        pushStateToFlutter()
    }

    private fun setModeInternal(nextMode: String) {
        val normalized = if (nextMode == MODE_SESSIONS) MODE_SESSIONS else MODE_GLOBAL_MIX
        if (engineMode == normalized) return
        engineMode = normalized
        lastError = null
        prefs?.edit()?.putString(KEY_MODE, normalized)?.apply()
        if (enabled) {
            reconcileAttachments()
            if (normalized == MODE_SESSIONS) {
                requestActiveSessionScan(appContext, debounceMs = 60L)
            }
        }
        publishVarispeedToXposed(
            forceHeartbeat = (normalized == MODE_SESSIONS),
            modeSwitched = true,
        )
        pushStateToFlutter()
    }

    private fun setInternalSkiftPlaying(playing: Boolean) {
        if (internalSkiftPlaying == playing) return
        internalSkiftPlaying = playing
        if (enabled) {
            applyParamsToAllEffects()
        }
        publishVarispeedToXposed()
        pushStateToFlutter()
    }

    private fun setPackageEnabled(packageName: String, allow: Boolean) {
        val pkg = packageName.trim()
        if (pkg.isEmpty()) return
        if (allow) {
            disabledPackages.remove(pkg)
        } else {
            disabledPackages.add(pkg)
        }
        prefs?.edit()?.putStringSet(KEY_DISABLED_PKGS, disabledPackages.toSet())?.apply()
        if (enabled && engineMode == MODE_SESSIONS) {
            reconcileAttachments()
        }
        publishVarispeedToXposed()
        pushStateToFlutter()
    }

    private fun reconcileAttachments() {
        synchronized(lock) {
            if (!enabled) {
                releaseAllEffectsLocked()
                return
            }
            if (engineMode == MODE_GLOBAL_MIX) {
                val toRemove = attachedEffects.keys.filter { it != 0 }
                for (id in toRemove) {
                    attachedEffects.remove(id)?.release()
                }
                val existing = attachedEffects[0]
                if (existing == null) {
                    attachToSessionLocked(0, "global_mix")
                } else {
                    if (!applyParamsToHandleLocked(existing)) {
                        attachedEffects.remove(0)?.release()
                        attachToSessionLocked(0, "global_mix")
                    }
                }
            } else {
                attachedEffects.remove(0)?.release()
                val activeAllowed = HashSet<Int>()
                for ((pkg, info) in knownApps) {
                    val sid = info.activeSessionId
                    if (sid != null && sid > 0 && !disabledPackages.contains(pkg)) {
                        activeAllowed.add(sid)
                        val existing = attachedEffects[sid]
                        if (existing == null) {
                            attachToSessionLocked(sid, pkg)
                        } else {
                            if (!applyParamsToHandleLocked(existing)) {
                                // Session died or HAL rejected handle -> clean up quietly
                                attachedEffects.remove(sid)?.release()
                                knownApps[pkg] = info.copy(activeSessionId = null)
                            }
                        }
                    }
                }
                val stale = attachedEffects.keys.filter { !activeAllowed.contains(it) }
                for (id in stale) {
                    attachedEffects.remove(id)?.release()
                }
            }
        }
    }

    private fun attachToSessionLocked(sessionId: Int, packageName: String) {
        attachedEffects.remove(sessionId)?.release()
        var handle: EffectHandle? = null
        var firstErr: Throwable? = null

        // 0. Priority 0 (Gated Root DSP): attach native liblarrbi_fx.so ONLY when
        //    BOTH the APatch/Magisk AudioFlinger module AND Vector/Xposed varispeed
        //    hook are detected as ready so external audio never sounds degraded.
        if (isRootDspReady()) {
            try {
                val rootSession = RootAudioEffectBridge.createSession(sessionId)
                if (rootSession != null) {
                    val candidate = EffectHandle(
                        sessionId = sessionId,
                        packageName = packageName,
                        rootEffect = rootSession,
                    )
                    if (applyParamsToHandleLocked(candidate)) {
                        handle = candidate
                    } else {
                        candidate.release()
                    }
                }
            } catch (t: Throwable) {
                if (firstErr == null) firstErr = t
            }
        }

        // 1. Try DynamicsProcessing on API 28+ with progressive HAL-safe negotiation:
        //    When L/R split PEQ is active, try 2-channel first, seamlessly falling back to 1-channel.
        //    (64B + lim) -> (31B + lim) -> (15B + lim) -> (10B + lim) -> (10B EQ-only)
        if (handle == null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val channelAttempts = if (currentHasChannelSplit) listOf(2, 1) else listOf(1)
            val bandAttempts = listOf(
                Triple(64, ISO_64_CUTOFFS_HZ, true),
                Triple(31, ISO_31_CUTOFFS_HZ, true),
                Triple(15, ISO_15_CUTOFFS_HZ, true),
                Triple(10, ISO_10_CUTOFFS_HZ, true),
                Triple(10, ISO_10_CUTOFFS_HZ, false),
            )
            outer@ for (chCount in channelAttempts) {
                for ((bandCount, cutoffs, useLimiter) in bandAttempts) {
                    try {
                        val candidate = createDynamicsProcessingHandle(
                            sessionId = sessionId,
                            packageName = packageName,
                            bandCount = bandCount,
                            cutoffs = cutoffs,
                            channelCount = chCount,
                            useLimiter = useLimiter,
                        )
                        if (candidate != null) {
                            if (applyParamsToHandleLocked(candidate)) {
                                handle = candidate
                                break@outer
                            } else {
                                candidate.release()
                            }
                        }
                    } catch (t: Throwable) {
                        if (firstErr == null) firstErr = t
                    }
                }
            }
        }

        // 2. Fallback to Android standard Equalizer + LoudnessEnhancer if DynamicsProcessing is
        //    blocked on this HAL or session.
        if (handle == null) {
            try {
                val legacy = createLegacyHandle(sessionId, packageName)
                if (legacy != null && applyParamsToHandleLocked(legacy)) {
                    handle = legacy
                } else {
                    legacy?.release()
                }
            } catch (t: Throwable) {
                if (firstErr == null) firstErr = t
            }
        }

        if (handle != null) {
            attachedEffects[sessionId] = handle
            lastError = null
        } else {
            // If an external player session closed silently, clear its stale activeSessionId
            // instead of flashing an error banner.
            if (sessionId > 0) {
                knownApps[packageName]?.let { info ->
                    if (info.activeSessionId == sessionId) {
                        knownApps[packageName] = info.copy(activeSessionId = null)
                    }
                }
                lastError = null
            } else {
                lastError = firstErr?.message ?: firstErr?.javaClass?.simpleName
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.P)
    private fun createDynamicsProcessingHandle(
        sessionId: Int,
        packageName: String,
        bandCount: Int,
        cutoffs: FloatArray,
        channelCount: Int,
        useLimiter: Boolean,
    ): EffectHandle? {
        val activeCutoffs = activeCutoffsFor(bandCount, cutoffs)
        val initPreEqL = DynamicsProcessing.Eq(true, true, bandCount)
        val initPreEqR = if (channelCount >= 2) DynamicsProcessing.Eq(true, true, bandCount) else null
        for (i in 0 until bandCount) {
            val loHz = if (i == 0) 20f else activeCutoffs[i - 1]
            val hiHz = activeCutoffs[i]
            val gainL = computeBandGainDb(loHz, hiHz, channel = 0)
            initPreEqL.setBand(i, DynamicsProcessing.EqBand(true, hiHz, gainL))
            if (initPreEqR != null) {
                val gainR = computeBandGainDb(loHz, hiHz, channel = 1)
                initPreEqR.setBand(i, DynamicsProcessing.EqBand(true, hiHz, gainR))
            }
        }

        val builder = DynamicsProcessing.Config.Builder(
            DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
            channelCount,
            true,
            bandCount,
            false,
            0,
            false,
            0,
            useLimiter,
        )
        if (channelCount >= 2 && initPreEqR != null) {
            builder.setPreEqByChannelIndex(0, initPreEqL)
            builder.setPreEqByChannelIndex(1, initPreEqR)
        } else {
            builder.setPreEqAllChannelsTo(initPreEqL)
        }
        if (useLimiter) {
            // Smooth bass-safe mastering limiter (2ms attack, 160ms release, 20:1) eliminates HAL bass crackle
            val initLimiter = DynamicsProcessing.Limiter(
                true,
                currentLimiterEnabled,
                0,
                2.0f,
                160.0f,
                20.0f,
                currentLimiterThresholdDb.coerceIn(-12f, 0f),
                0.0f,
            )
            builder.setLimiterAllChannelsTo(initLimiter)
        }

        val dp = DynamicsProcessing(0, sessionId, builder.build())
        return EffectHandle(
            sessionId = sessionId,
            packageName = packageName,
            dynamics = dp,
            dpBandCount = bandCount,
            dpCutoffs = cutoffs,
            dpChannelCount = channelCount,
            dpHasLimiter = useLimiter,
        )
    }

    private fun createLegacyHandle(sessionId: Int, packageName: String): EffectHandle? {
        val eq = Equalizer(0, sessionId)
        val loudness = try {
            LoudnessEnhancer(sessionId)
        } catch (_: Throwable) {
            null
        }
        return EffectHandle(
            sessionId = sessionId,
            packageName = packageName,
            legacyEq = eq,
            legacyLoudness = loudness,
        )
    }

    private fun applyParamsToAllEffects() {
        var removedAny = false
        synchronized(lock) {
            val deadIds = ArrayList<Int>()
            for ((sid, handle) in attachedEffects) {
                if (!applyParamsToHandleLocked(handle)) {
                    deadIds.add(sid)
                }
            }
            for (sid in deadIds) {
                val removed = attachedEffects.remove(sid)
                removed?.release()
                if (removed != null && sid > 0) {
                    knownApps[removed.packageName]?.let { info ->
                        if (info.activeSessionId == sid) {
                            knownApps[removed.packageName] = info.copy(activeSessionId = null)
                        }
                    }
                    removedAny = true
                }
            }
        }
        if (removedAny) {
            pushStateToFlutter()
        }
    }

    private fun applyParamsToHandleLocked(handle: EffectHandle): Boolean {
        val shouldProcess = enabled && !currentBypassed && !(handle.sessionId == 0 && internalSkiftPlaying)
        return if (handle.rootEffect != null) {
            val fineDb = if (preciseVolumeEnabled) preciseFineGainDb else 0f
            // When Vector/LSPosed AudioTrack varispeed hook is active in the player,
            // bypass liblarrbi_fx.so's STFT pitch shifter (1.0f) to prevent double pitch-shifting!
            val nativePitch = if (isXposedHookActiveForHandle(handle)) 1.0f else currentPitchFactor
            handle.rootEffect.applyFullDsp(currentFullDsp, nativePitch, fineDb, shouldProcess)
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && handle.dynamics != null) {
            applyToDynamicsProcessing(handle, shouldProcess)
        } else if (handle.legacyEq != null) {
            applyToLegacyEqualizer(handle.legacyEq, handle.legacyLoudness, shouldProcess)
        } else {
            false
        }
    }

    @RequiresApi(Build.VERSION_CODES.P)
    private fun applyToDynamicsProcessing(handle: EffectHandle, active: Boolean): Boolean {
        val dp = handle.dynamics ?: return false
        return try {
            if (!active) {
                dp.enabled = false
                return true
            }
            // Apply combined Preamp + AutoEQ Preamp + opt-in System-Wide Precise Volume fine gain
            val effectiveInputGainDb = if (preciseVolumeEnabled) {
                (currentPreampDb + preciseFineGainDb).coerceIn(-60f, 15f)
            } else {
                currentPreampDb.coerceIn(-24f, 15f)
            }
            try {
                dp.setInputGainAllChannelsTo(effectiveInputGainDb)
            } catch (_: Throwable) {
            }

            // Update each EQ band individually using Peak-Adaptive cutoffs + Simpson log-frequency integration
            val cutoffs = activeCutoffsFor(handle.dpBandCount, handle.dpCutoffs)
            if (handle.dpChannelCount >= 2) {
                for (i in 0 until handle.dpBandCount) {
                    val loHz = if (i == 0) 20f else cutoffs[i - 1]
                    val hiHz = cutoffs[i]
                    val gainL = computeBandGainDb(loHz, hiHz, channel = 0).coerceIn(-15f, 15f)
                    val gainR = computeBandGainDb(loHz, hiHz, channel = 1).coerceIn(-15f, 15f)
                    dp.setPreEqBandByChannelIndex(0, i, DynamicsProcessing.EqBand(true, hiHz, gainL))
                    dp.setPreEqBandByChannelIndex(1, i, DynamicsProcessing.EqBand(true, hiHz, gainR))
                }
            } else {
                for (i in 0 until handle.dpBandCount) {
                    val loHz = if (i == 0) 20f else cutoffs[i - 1]
                    val hiHz = cutoffs[i]
                    val gain = computeBandGainDb(loHz, hiHz, channel = -1).coerceIn(-15f, 15f)
                    dp.setPreEqBandAllChannelsTo(i, DynamicsProcessing.EqBand(true, hiHz, gain))
                }
            }

            if (handle.dpHasLimiter) {
                try {
                    val limiter = DynamicsProcessing.Limiter(
                        true,
                        currentLimiterEnabled,
                        0,
                        2.0f,
                        160.0f,
                        20.0f,
                        currentLimiterThresholdDb.coerceIn(-12f, 0f),
                        0.0f,
                    )
                    dp.setLimiterAllChannelsTo(limiter)
                } catch (_: Throwable) {
                    // Keep EQ running cleanly even if OEM HAL rejects runtime limiter update.
                }
            }

            dp.enabled = true
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun applyToLegacyEqualizer(
        eq: Equalizer,
        loudness: LoudnessEnhancer?,
        active: Boolean,
    ): Boolean {
        return try {
            if (!active) {
                eq.enabled = false
                loudness?.enabled = false
                return true
            }
            val numBands = eq.numberOfBands.toInt()
            val range = eq.bandLevelRange
            val minMb = range[0].toInt()
            val maxMb = range[1].toInt()
            for (b in 0 until numBands) {
                val centerHz = eq.getCenterFreq(b.toShort()) / 1000f
                val mappedGainDb = sampleBands31AtFreq(centerHz)
                val mb = (mappedGainDb * 100f).roundToInt().coerceIn(minMb, maxMb)
                eq.setBandLevel(b.toShort(), mb.toShort())
            }
            eq.enabled = true
            if (loudness != null) {
                try {
                    if (currentPreampDb > 0.2f) {
                        loudness.setTargetGain((currentPreampDb * 100f).roundToInt().coerceIn(0, 1200))
                        loudness.enabled = true
                    } else {
                        loudness.enabled = false
                    }
                } catch (_: Throwable) {
                }
            }
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun activeCutoffsFor(bandCount: Int, baseCutoffs: FloatArray): FloatArray {
        if (bandCount < 31 || currentCurveFreqs.size < 8 || currentCurveGainsL.size != currentCurveFreqs.size) {
            return baseCutoffs
        }
        val gainsR = if (currentCurveGainsR.size == currentCurveFreqs.size) currentCurveGainsR else currentCurveGainsL
        return SystemEqCurveMath.computeAdaptiveCutoffs(
            bandCount = bandCount,
            freqs = currentCurveFreqs,
            gainsL = currentCurveGainsL,
            gainsR = gainsR,
            fallbackCutoffs = baseCutoffs,
        )
    }

    private fun computeBandGainDb(
        lowHz: Float,
        highHz: Float,
        channel: Int = -1,
    ): Float {
        val freqs = if (currentCurveFreqs.size >= 8) currentCurveFreqs else ISO_31_CENTERS_HZ
        val gainsL = if (currentCurveFreqs.size >= 8 && currentCurveGainsL.size == currentCurveFreqs.size) {
            currentCurveGainsL
        } else {
            currentBands31
        }
        val gainsR = if (currentCurveFreqs.size >= 8 && currentCurveGainsR.size == currentCurveFreqs.size) {
            currentCurveGainsR
        } else {
            gainsL
        }
        return SystemEqCurveMath.computeBandGainDb(
            lowHz = lowHz,
            highHz = highHz,
            freqs = freqs,
            gainsL = gainsL,
            gainsR = gainsR,
            channel = channel,
        )
    }

    private fun sampleBands31AtFreq(freqHz: Float): Float {
        val freqs = if (currentCurveFreqs.size >= 8) currentCurveFreqs else ISO_31_CENTERS_HZ
        val gainsL = if (currentCurveFreqs.size >= 8 && currentCurveGainsL.size == currentCurveFreqs.size) {
            currentCurveGainsL
        } else {
            currentBands31
        }
        val gainsR = if (currentCurveFreqs.size >= 8 && currentCurveGainsR.size == currentCurveFreqs.size) {
            currentCurveGainsR
        } else {
            gainsL
        }
        return (0.5f * (
            SystemEqCurveMath.interpolateLogCurve(freqs, gainsL, freqHz) +
                SystemEqCurveMath.interpolateLogCurve(freqs, gainsR, freqHz)
            )).coerceIn(-15f, 15f)
    }

    private fun releaseAllEffects() {
        synchronized(lock) {
            releaseAllEffectsLocked()
        }
    }

    private fun releaseAllEffectsLocked() {
        for (handle in attachedEffects.values) {
            handle.release()
        }
        attachedEffects.clear()
    }

    private fun startForegroundServiceSafe(ctx: Context) {
        try {
            val intent = Intent(ctx, SystemEqualizerService::class.java).apply {
                action = SystemEqualizerService.ACTION_START
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ctx.startForegroundService(intent)
            } else {
                ctx.startService(intent)
            }
        } catch (t: Throwable) {
            lastError = t.message ?: t.javaClass.simpleName
        }
    }

    private fun stopForegroundServiceSafe(ctx: Context) {
        try {
            ctx.stopService(Intent(ctx, SystemEqualizerService::class.java))
        } catch (_: Throwable) {
        }
    }

    private fun resolveAppLabel(ctx: Context, packageName: String): String {
        return try {
            val pm = ctx.packageManager
            val appInfo = pm.getApplicationInfo(packageName, 0)
            pm.getApplicationLabel(appInfo)?.toString()?.trim()?.takeIf { it.isNotEmpty() }
                ?: prettifyPackageFallback(packageName)
        } catch (_: Throwable) {
            prettifyPackageFallback(packageName)
        }
    }

    private fun prettifyPackageFallback(pkg: String): String {
        val low = pkg.lowercase()
        return when {
            low.contains("youtube.music") -> "YouTube Music"
            low.contains("youtube") -> "YouTube"
            low.contains("spotify") -> "Spotify"
            low.contains("soundcloud") -> "SoundCloud"
            low.contains("tidal") -> "TIDAL"
            low.contains("apple.android.music") -> "Apple Music"
            low.contains("deezer") -> "Deezer"
            low.contains("vlc") -> "VLC"
            low.contains("plexamp") -> "Plexamp"
            else -> pkg.substringAfterLast('.').replaceFirstChar { it.uppercase() }
        }
    }

    private fun ensureIconCached(ctx: Context, packageName: String): String? {
        iconBase64Cache[packageName]?.let { return it }
        return try {
            val drawable = ctx.packageManager.getApplicationIcon(packageName)
            val sizePx = 72
            val bmp = if (drawable is BitmapDrawable && drawable.bitmap != null) {
                Bitmap.createScaledBitmap(drawable.bitmap, sizePx, sizePx, true)
            } else {
                Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888).also { canvasBmp ->
                    val canvas = Canvas(canvasBmp)
                    drawable.setBounds(0, 0, sizePx, sizePx)
                    drawable.draw(canvas)
                }
            }
            val baos = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.PNG, 90, baos)
            val encoded = Base64.encodeToString(baos.toByteArray(), Base64.NO_WRAP)
            iconBase64Cache[packageName] = encoded
            encoded
        } catch (_: Throwable) {
            null
        }
    }

    private fun hasDumpPermission(): Boolean {
        val ctx = appContext ?: return false
        return ctx.checkSelfPermission(Manifest.permission.DUMP) == PackageManager.PERMISSION_GRANTED
    }

    private fun persistKnownPackages() {
        val pkgs = knownApps.keys.filter { !it.startsWith("session.") }.take(40).toSet()
        prefs?.edit()?.putStringSet(KEY_KNOWN_PKGS, pkgs)?.apply()
    }

    private fun buildStatePayload(): Map<String, Any?> {
        val ctx = appContext
        val apps = knownApps.values
            .sortedWith(
                compareByDescending<KnownAppInfo> { it.activeSessionId != null }
                    .thenByDescending { it.lastSeenMs }
                    .thenBy { it.appName.lowercase() },
            )
            .map { info ->
                // Refresh display name & icon lazily now that <queries> is granted
                val resolvedLabel = if (ctx != null && info.appName == info.packageName) {
                    resolveAppLabel(ctx, info.packageName).also { better ->
                        knownApps[info.packageName] = info.copy(appName = better)
                    }
                } else {
                    info.appName
                }
                val iconB64 = if (ctx != null && !info.packageName.startsWith("session.")) {
                    ensureIconCached(ctx, info.packageName)
                } else {
                    null
                }
                mapOf(
                    "packageName" to info.packageName,
                    "appName" to resolvedLabel,
                    "iconBase64" to iconB64,
                    "activeSessionId" to info.activeSessionId,
                    "isActive" to (info.activeSessionId != null),
                    "enabled" to !disabledPackages.contains(info.packageName),
                )
            }

        val maxHwSteps = try {
            val am = ctx?.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            am?.getStreamMaxVolume(AudioManager.STREAM_MUSIC) ?: 15
        } catch (_: Throwable) {
            15
        }.coerceAtLeast(1)

        val rootInstalled = RootAudioEffectBridge.isModuleInstalled()
        val xposedFrameworkActive = SkiftXposedStatus.isModuleActiveInFramework()
        val hookedApps = activeXposedHookPackages()
        val xposedVerified = xposedFrameworkActive || hookedApps.isNotEmpty()
        val rootReady = rootInstalled && xposedVerified
        val rootActive = attachedEffects.values.any { it.rootEffect != null }

        return mapOf(
            "supported" to true,
            "apiLevel" to Build.VERSION.SDK_INT,
            "usesDynamicsProcessing" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P),
            "rootDspInstalled" to rootInstalled,
            "xposedModuleActive" to xposedFrameworkActive,
            "xposedVerified" to xposedVerified,
            "rootDspReady" to rootReady,
            "rootDspActive" to rootActive,
            "varispeedHookActive" to hookedApps.isNotEmpty(),
            "varispeedHookApps" to hookedApps,
            "enabled" to enabled,
            "mode" to engineMode,
            "attachedCount" to attachedEffects.size,
            "globalMixAttached" to attachedEffects.containsKey(0),
            "suspendedForInternalPlayback" to (enabled && engineMode == MODE_GLOBAL_MIX && internalSkiftPlaying),
            "hasDumpPermission" to hasDumpPermission(),
            "preciseVolumeEnabled" to preciseVolumeEnabled,
            "preciseVolumePercent" to preciseVolumePercent,
            "preciseFineGainDb" to (if (preciseVolumeEnabled) preciseFineGainDb.toDouble() else 0.0),
            "systemVolumeSteps" to maxHwSteps,
            "knownApps" to apps,
            "lastError" to lastError,
        )
    }

    private fun pushStateToFlutter() {
        onActiveEffectStateChanged?.invoke()
        val sink = eventSink ?: return
        val payload = buildStatePayload()
        mainHandler.post {
            try {
                sink.success(payload)
            } catch (_: Throwable) {
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getState" -> {
                val now = System.currentTimeMillis()
                if (now - lastScanCompletedMs > 1200L) {
                    requestActiveSessionScan(appContext, debounceMs = 0L)
                }
                result.success(buildStatePayload())
            }
            "scanActiveSessions" -> {
                requestActiveSessionScan(appContext, debounceMs = 0L)
                result.success(buildStatePayload())
            }
            "downloadRootModuleZip" -> {
                val ctx = appContext
                if (ctx == null) {
                    result.success(mapOf("success" to false, "error" to "App context unavailable"))
                } else {
                    result.success(downloadRootModuleZip(ctx))
                }
            }
            "openExternalUrl" -> {
                val url = call.argument<String>("url")?.trim().orEmpty()
                val ctx = appContext
                val opened = if (ctx != null && (url.startsWith("https://") || url.startsWith("http://"))) {
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        ctx.startActivity(intent)
                        true
                    } catch (_: Throwable) {
                        false
                    }
                } else {
                    false
                }
                result.success(opened)
            }
            "setEnabled" -> {
                val next = call.argument<Boolean>("enabled") ?: false
                setEnabledInternal(next)
                result.success(buildStatePayload())
            }
            "setMode" -> {
                val mode = call.argument<String>("mode") ?: MODE_GLOBAL_MIX
                setModeInternal(mode)
                result.success(buildStatePayload())
            }
            "setInternalPlaybackActive" -> {
                val playing = call.argument<Boolean>("playing") ?: false
                setInternalSkiftPlaying(playing)
                result.success(true)
            }
            "setPackageEnabled" -> {
                val pkg = call.argument<String>("packageName") ?: ""
                val allow = call.argument<Boolean>("enabled") ?: true
                setPackageEnabled(pkg, allow)
                result.success(buildStatePayload())
            }
            "setPreciseVolumeEnabled" -> {
                val next = call.argument<Boolean>("enabled") ?: false
                setPreciseVolumeEnabledInternal(next)
                result.success(buildStatePayload())
            }
            "setPreciseVolumePercent" -> {
                val pct = (call.argument<Number>("percent"))?.toInt() ?: preciseVolumePercent
                setPreciseVolumePercentInternal(pct, notifyOutputManager = true)
                result.success(buildStatePayload())
            }
            "stepPreciseVolume" -> {
                val delta = (call.argument<Number>("delta"))?.toInt() ?: 0
                setPreciseVolumePercentInternal(
                    (preciseVolumePercent + delta).coerceIn(0, 100),
                    notifyOutputManager = true,
                )
                result.success(buildStatePayload())
            }
            "updateParams" -> {
                val rawBands = call.argument<List<*>>("bands31")
                if (rawBands != null && rawBands.size == 31) {
                    val next = FloatArray(31)
                    for (i in 0 until 31) {
                        val v = (rawBands[i] as? Number)?.toFloat() ?: 0f
                        next[i] = if (v.isFinite()) v.coerceIn(-15f, 15f) else 0f
                    }
                    currentBands31 = next
                }
                val rawCurveFreqs = call.argument<List<*>>("curveFreqs")
                val rawCurveL = call.argument<List<*>>("curveGainsL")
                val rawCurveR = call.argument<List<*>>("curveGainsR")
                if (rawCurveFreqs != null && rawCurveL != null &&
                    rawCurveFreqs.size >= 8 && rawCurveFreqs.size == rawCurveL.size
                ) {
                    val n = rawCurveFreqs.size
                    val nextF = FloatArray(n)
                    val nextL = FloatArray(n)
                    val nextR = FloatArray(n)
                    val rightList = if (rawCurveR != null && rawCurveR.size == n) rawCurveR else null
                    for (i in 0 until n) {
                        val f = (rawCurveFreqs[i] as? Number)?.toFloat() ?: 1000f
                        val gl = (rawCurveL[i] as? Number)?.toFloat() ?: 0f
                        val gr = if (rightList != null) ((rightList[i] as? Number)?.toFloat() ?: gl) else gl
                        nextF[i] = if (f.isFinite()) f.coerceIn(15f, 20000f) else 1000f
                        nextL[i] = if (gl.isFinite()) gl.coerceIn(-15f, 15f) else 0f
                        nextR[i] = if (gr.isFinite()) gr.coerceIn(-15f, 15f) else 0f
                    }
                    currentCurveFreqs = nextF
                    currentCurveGainsL = nextL
                    currentCurveGainsR = nextR
                }
                val prevSplit = currentHasChannelSplit
                currentHasChannelSplit = call.argument<Boolean>("hasChannelSplit") ?: false
                val preamp = (call.argument<Number>("preampDb"))?.toFloat() ?: 0f
                currentPreampDb = if (preamp.isFinite()) preamp.coerceIn(-24f, 15f) else 0f
                currentLimiterEnabled = call.argument<Boolean>("limiterEnabled") ?: true
                val limThresh = (call.argument<Number>("limiterThresholdDb"))?.toFloat() ?: -0.3f
                currentLimiterThresholdDb = if (limThresh.isFinite()) limThresh.coerceIn(-12f, 0f) else -0.3f
                currentBypassed = call.argument<Boolean>("bypassed") ?: false

                val rawFull = call.argument<Map<*, *>>("fullDsp")
                if (rawFull != null) {
                    currentFullDsp = SkiftDspParams.fromMap(rawFull)
                    val speed = (rawFull["speed"] as? Number)?.toFloat() ?: 1.0f
                    currentSpeedFactor = if (speed.isFinite()) speed.coerceIn(0.5f, 2.0f) else 1.0f
                    val pitch = (rawFull["pitch"] as? Number)?.toFloat() ?: 1.0f
                    currentPitchFactor = if (pitch.isFinite()) pitch.coerceIn(0.5f, 2.0f) else 1.0f
                }

                publishVarispeedToXposed()
                if (enabled) {
                    if (currentHasChannelSplit && !prevSplit &&
                        attachedEffects.values.any { it.dynamics != null && it.dpChannelCount < 2 }
                    ) {
                        // Upgrade active 1-channel DynamicsProcessing handles to 2-channel L/R when split PEQ turns on
                        releaseAllEffects()
                        reconcileAttachments()
                    } else {
                        applyParamsToAllEffects()
                    }
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        pushStateToFlutter()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }
}
