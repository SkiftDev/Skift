package com.skift.app.audio.bitperfect.usb

import android.content.Context
import android.content.SharedPreferences
import android.hardware.usb.UsbDevice
import com.skift.app.audio.bitperfect.BitPerfectSettings
import java.util.concurrent.ConcurrentHashMap

enum class DacVolumePreference(val wire: String) {
    AUTO("auto"),
    FIXED_100("fixed_100"),
    SAFE_SW("safe_sw");

    companion object {
        fun fromWire(raw: String?): DacVolumePreference = when (raw?.trim()?.lowercase()) {
            "fixed_100", "fixed" -> FIXED_100
            "safe_sw", "software" -> SAFE_SW
            else -> AUTO
        }
    }
}

enum class DacDsdPreference(val wire: String) {
    AUTO("auto"),
    NATIVE_ONLY("native_only"),
    DOP_ONLY("dop_only"),
    PCM_ONLY("pcm_only");

    companion object {
        fun fromWire(raw: String?): DacDsdPreference = when (raw?.trim()?.lowercase()) {
            "native_only", "native" -> NATIVE_ONLY
            "dop_only", "dop" -> DOP_ONLY
            "pcm_only", "pcm" -> PCM_ONLY
            else -> AUTO
        }
    }
}

/**
 * Per-DAC persisted audiophile hardware profile keyed by USB identity
 * (`vid:pid:serial` when a non-generic serial exists, else `vid:pid`).
 */
data class UsbDacProfile(
    val dacKey: String,
    val displayName: String = "USB DAC",
    val keepDacParked: Boolean = false,
    val hardwareReplayGainEnabled: Boolean = true,
    val dsdPreference: DacDsdPreference = DacDsdPreference.AUTO,
    val volumePreference: DacVolumePreference = DacVolumePreference.AUTO,
    val safeVolumeCeilingDb: Double = UsbdacSessionHost.STARTUP_CAP_DB,
) {
    fun encode(): String {
        val safeName = displayName.replace("|", " ").replace(";", " ").replace("=", " ").trim()
        return buildString {
            append("name=").append(safeName)
            append(";keep=").append(if (keepDacParked) "1" else "0")
            append(";hwrg=").append(if (hardwareReplayGainEnabled) "1" else "0")
            append(";dsd=").append(dsdPreference.wire)
            append(";vol=").append(volumePreference.wire)
            append(";ceil=").append(safeVolumeCeilingDb)
        }
    }

    fun toMap(): Map<String, Any?> = linkedMapOf(
        "dacKey" to dacKey,
        "displayName" to displayName,
        "keepDacParked" to keepDacParked,
        "hardwareReplayGainEnabled" to hardwareReplayGainEnabled,
        "dsdPreference" to dsdPreference.wire,
        "volumePreference" to volumePreference.wire,
        "safeVolumeCeilingDb" to safeVolumeCeilingDb,
    )

    companion object {
        fun decode(dacKey: String, encoded: String?): UsbDacProfile? {
            if (encoded.isNullOrBlank()) return null
            var name = "USB DAC"
            var keep = false
            var hwrg = true
            var dsd = DacDsdPreference.AUTO
            var vol = DacVolumePreference.AUTO
            var ceil = UsbdacSessionHost.STARTUP_CAP_DB
            for (part in encoded.split(';')) {
                val eq = part.indexOf('=')
                if (eq <= 0) continue
                val k = part.substring(0, eq)
                val v = part.substring(eq + 1)
                when (k) {
                    "name" -> if (v.isNotBlank()) name = v
                    "keep" -> keep = (v == "1" || v.equals("true", ignoreCase = true))
                    "hwrg" -> hwrg = !(v == "0" || v.equals("false", ignoreCase = true))
                    "dsd" -> dsd = DacDsdPreference.fromWire(v)
                    "vol" -> vol = DacVolumePreference.fromWire(v)
                    "ceil" -> v.toDoubleOrNull()?.takeIf { it.isFinite() }?.let {
                        ceil = it.coerceIn(-80.0, 0.0)
                    }
                }
            }
            return UsbDacProfile(
                dacKey = dacKey,
                displayName = name,
                keepDacParked = keep,
                hardwareReplayGainEnabled = hwrg,
                dsdPreference = dsd,
                volumePreference = vol,
                safeVolumeCeilingDb = ceil,
            )
        }
    }
}

/**
 * Persists and resolves per-DAC hardware profiles (`VID:PID[:serial]`).
 * Pure in-memory operations remain JVM-testable without an Android Context.
 */
internal object UsbDacProfileStore {
    private const val PREFS_NAME = "skift_usb_dac_profiles_v1"

    private var prefs: SharedPreferences? = null
    private val cache = ConcurrentHashMap<String, UsbDacProfile>()

    @Synchronized
    fun init(context: Context) {
        if (prefs != null) return
        val sp = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs = sp
        for ((k, raw) in sp.all) {
            if (raw is String) {
                UsbDacProfile.decode(k, raw)?.let { cache[k] = it }
            }
        }
    }

    fun keyFor(vendorId: Int, productId: Int, serialNumber: String?): String {
        val stableSerial = UsbVolumeIdentity.stableKey(serialNumber)
        val vid = vendorId.toString(16).padStart(4, '0').lowercase()
        val pid = productId.toString(16).padStart(4, '0').lowercase()
        return if (stableSerial != null) "$vid:$pid:$stableSerial" else "$vid:$pid"
    }

    fun keyFor(device: UsbDevice): String {
        val serial = runCatching { device.serialNumber }.getOrNull()
        return keyFor(device.vendorId, device.productId, serial)
    }

    fun getOrDefault(dacKey: String, displayName: String = "USB DAC"): UsbDacProfile {
        cache[dacKey]?.let { existing ->
            return if (displayName != "USB DAC" && existing.displayName == "USB DAC") {
                existing.copy(displayName = displayName)
            } else {
                existing
            }
        }
        return UsbDacProfile(
            dacKey = dacKey,
            displayName = displayName,
            keepDacParked = BitPerfectSettings.keepDacParked.value,
            hardwareReplayGainEnabled = BitPerfectSettings.hardwareReplayGainEnabled.value,
            dsdPreference = BitPerfectSettings.dsdPreference.value,
            volumePreference = if (BitPerfectSettings.usbAllowFixedVolume.value) {
                DacVolumePreference.FIXED_100
            } else {
                DacVolumePreference.AUTO
            },
            safeVolumeCeilingDb = UsbdacSessionHost.STARTUP_CAP_DB,
        )
    }

    fun getOrDefault(device: UsbDevice): UsbDacProfile {
        val name = runCatching { device.productName }.getOrNull()?.takeIf { it.isNotBlank() } ?: "USB DAC"
        return getOrDefault(keyFor(device), name)
    }

    fun save(profile: UsbDacProfile) {
        val sanitized = profile.copy(
            safeVolumeCeilingDb = profile.safeVolumeCeilingDb.coerceIn(-80.0, 0.0),
        )
        cache[sanitized.dacKey] = sanitized
        prefs?.edit()?.putString(sanitized.dacKey, sanitized.encode())?.apply()
    }

    fun update(dacKey: String, displayName: String = "USB DAC", transform: (UsbDacProfile) -> UsbDacProfile): UsbDacProfile {
        val next = transform(getOrDefault(dacKey, displayName))
        save(next)
        return next
    }

    fun allProfiles(): List<UsbDacProfile> = cache.values.sortedBy { it.displayName.lowercase() }

    internal fun clearInMemoryForTest() {
        cache.clear()
    }
}
