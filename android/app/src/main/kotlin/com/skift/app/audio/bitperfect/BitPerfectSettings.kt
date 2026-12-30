package com.skift.app.audio.bitperfect

import android.content.Context
import android.content.SharedPreferences
import com.skift.app.audio.bitperfect.usb.DacDsdPreference
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * Unprocessed bit-perfect output modes.
 *
 * Bit-perfect output bypasses Sound Lab DSP, crossfade, playback speed/pitch,
 * and software volume: any of them would alter PCM samples. (Hardware UAC
 * Feature Unit ReplayGain alters the DAC's hardware attenuator without touching
 * PCM samples on the wire.)
 */
enum class BitPerfectMode {
    OFF,

    /**
     * Direct userspace USB Audio Class (UAC 1.0/2.0/3.0) driver on Rust `libusbdac`:
     * hardware volume set on the DAC's Feature Unit.
     */
    USB_DIRECT,

    /** Direct Hi-Res PCM or AAudio exclusive stream to a built-in / wired DAC / DAP. */
    DAP_EXCLUSIVE,

    /** Android 14+ bit-perfect mixer (`MIXER_BEHAVIOR_BIT_PERFECT`) for a USB DAC. */
    USB_ANDROID,
}

/** Integer-ratio-only oversampling targets (never cross-family 44.1 <-> 48 kHz). */
enum class OversamplingMode(val wire: String, val multiplier: Int) {
    OFF("off", 1),
    X2("2x", 2),
    X4("4x", 4),
    MAX_INTEGER("max_integer", 0);

    companion object {
        fun fromWire(raw: String?): OversamplingMode = when (raw?.trim()?.lowercase()) {
            "2x", "x2" -> X2
            "4x", "x4" -> X4
            "max_integer", "max" -> MAX_INTEGER
            else -> OFF
        }
    }
}

/** Selectable FIR resampler phase/roll-off topology (HQPlayer-class options). */
enum class ResamplerFilterMode(val wire: String, val label: String) {
    LINEAR_PHASE("linear_phase", "Linear-Phase Kaiser"),
    MINIMUM_PHASE("minimum_phase", "Minimum-Phase (Zero Pre-Ring)"),
    APODIZING("apodizing", "Apodizing (Steep Nyquist)");

    companion object {
        fun fromWire(raw: String?): ResamplerFilterMode = when (raw?.trim()?.lowercase()) {
            "minimum_phase", "min_phase", "minimum" -> MINIMUM_PHASE
            "apodizing", "apo" -> APODIZING
            else -> LINEAR_PHASE
        }
    }
}

/** Selectable quantization dither when narrowing PCM bit depth. */
enum class DitherMode(val wire: String, val label: String) {
    TPDF("tpdf", "Flat TPDF"),
    SHIBATA_NS("shibata_ns", "Shibata Noise-Shaped");

    companion object {
        fun fromWire(raw: String?): DitherMode = when (raw?.trim()?.lowercase()) {
            "tpdf", "flat" -> TPDF
            else -> SHIBATA_NS
        }
    }
}

/** Real-time 5th-order Sigma-Delta Modulator (PCM -> DSD) target for DSD USB DACs. */
enum class PcmToDsdMode(val wire: String, val dsdMultiplier: Int) {
    OFF("off", 0),
    DSD64("dsd64", 64),
    DSD128("dsd128", 128);

    companion object {
        fun fromWire(raw: String?): PcmToDsdMode = when (raw?.trim()?.lowercase()) {
            "dsd64", "64" -> DSD64
            "dsd128", "128" -> DSD128
            else -> OFF
        }
    }
}

/**
 * Process-wide persisted bit-perfect & audiophile engine configuration.
 */
object BitPerfectSettings {
    private const val PREFS_NAME = "skift_bitperfect_prefs"
    private const val KEY_MODE = "bit_perfect_mode"
    private const val KEY_PREFERRED_ACTIVE_MODE = "bit_perfect_preferred_active_mode"
    private const val KEY_CONVERT_FOR_LIMITED_DAC = "convert_for_limited_dac"
    // v2 key resets stale Fixed 100% workarounds saved before safe in-app Direct USB volume existed.
    private const val KEY_USB_ALLOW_FIXED_VOLUME = "usb_allow_fixed_volume_v2"
    private const val KEY_KEEP_DAC_PARKED = "usb_keep_dac_parked"
    private const val KEY_HARDWARE_REPLAYGAIN = "usb_hardware_replaygain_enabled"
    private const val KEY_DSD_PREFERENCE = "usb_dsd_preference"
    private const val KEY_DSD_PCM_CUTOFF_HZ = "dsd_pcm_cutoff_hz"
    private const val KEY_DSD_PCM_GAIN_DB = "dsd_pcm_gain_db"
    private const val KEY_OVERSAMPLING_MODE = "oversampling_mode"
    private const val KEY_RESAMPLER_FILTER = "resampler_filter_mode"
    private const val KEY_DITHER_MODE = "dither_mode"
    private const val KEY_PCM_TO_DSD_MODE = "pcm_to_dsd_mode"
    private const val KEY_DSP_64BIT_PRECISION = "dsp_64bit_precision"

    private var prefs: SharedPreferences? = null

    private val _bitPerfectMode = MutableStateFlow(BitPerfectMode.USB_DIRECT)
    val bitPerfectMode: StateFlow<BitPerfectMode> = _bitPerfectMode.asStateFlow()

    private val _preferredActiveMode = MutableStateFlow(BitPerfectMode.USB_DIRECT)
    val preferredActiveMode: StateFlow<BitPerfectMode> = _preferredActiveMode.asStateFlow()

    private val _convertForLimitedDac = MutableStateFlow(false)
    val convertForLimitedDac: StateFlow<Boolean> = _convertForLimitedDac.asStateFlow()

    private val _usbAllowFixedVolume = MutableStateFlow(false)
    val usbAllowFixedVolume: StateFlow<Boolean> = _usbAllowFixedVolume.asStateFlow()

    private val _keepDacParked = MutableStateFlow(false)
    val keepDacParked: StateFlow<Boolean> = _keepDacParked.asStateFlow()

    private val _hardwareReplayGainEnabled = MutableStateFlow(true)
    val hardwareReplayGainEnabled: StateFlow<Boolean> = _hardwareReplayGainEnabled.asStateFlow()

    private val _dsdPreference = MutableStateFlow(DacDsdPreference.AUTO)
    val dsdPreference: StateFlow<DacDsdPreference> = _dsdPreference.asStateFlow()

    private val _dsdPcmCutoffHz = MutableStateFlow(48_000)
    val dsdPcmCutoffHz: StateFlow<Int> = _dsdPcmCutoffHz.asStateFlow()

    private val _dsdPcmGainDb = MutableStateFlow(0)
    val dsdPcmGainDb: StateFlow<Int> = _dsdPcmGainDb.asStateFlow()

    private val _oversamplingMode = MutableStateFlow(OversamplingMode.OFF)
    val oversamplingMode: StateFlow<OversamplingMode> = _oversamplingMode.asStateFlow()

    private val _resamplerFilter = MutableStateFlow(ResamplerFilterMode.LINEAR_PHASE)
    val resamplerFilter: StateFlow<ResamplerFilterMode> = _resamplerFilter.asStateFlow()

    private val _ditherMode = MutableStateFlow(DitherMode.SHIBATA_NS)
    val ditherMode: StateFlow<DitherMode> = _ditherMode.asStateFlow()

    private val _pcmToDsdMode = MutableStateFlow(PcmToDsdMode.OFF)
    val pcmToDsdMode: StateFlow<PcmToDsdMode> = _pcmToDsdMode.asStateFlow()

    private val _dsp64BitPrecision = MutableStateFlow(true)
    val dsp64BitPrecision: StateFlow<Boolean> = _dsp64BitPrecision.asStateFlow()

    @Synchronized
    fun init(context: Context) {
        if (prefs != null) return
        val sp = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs = sp
        _bitPerfectMode.value = runCatching {
            BitPerfectMode.valueOf(sp.getString(KEY_MODE, null) ?: BitPerfectMode.USB_DIRECT.name)
        }.getOrDefault(BitPerfectMode.USB_DIRECT)
        _preferredActiveMode.value = runCatching {
            val parsed = BitPerfectMode.valueOf(
                sp.getString(KEY_PREFERRED_ACTIVE_MODE, null) ?: BitPerfectMode.USB_DIRECT.name,
            )
            if (parsed == BitPerfectMode.OFF) BitPerfectMode.USB_DIRECT else parsed
        }.getOrDefault(BitPerfectMode.USB_DIRECT)
        _convertForLimitedDac.value = sp.getBoolean(KEY_CONVERT_FOR_LIMITED_DAC, false)
        _usbAllowFixedVolume.value = sp.getBoolean(KEY_USB_ALLOW_FIXED_VOLUME, false)
        _keepDacParked.value = sp.getBoolean(KEY_KEEP_DAC_PARKED, false)
        _hardwareReplayGainEnabled.value = sp.getBoolean(KEY_HARDWARE_REPLAYGAIN, true)
        _dsdPreference.value = DacDsdPreference.fromWire(sp.getString(KEY_DSD_PREFERENCE, null))
        _dsdPcmCutoffHz.value = sanitizeDsdCutoff(sp.getInt(KEY_DSD_PCM_CUTOFF_HZ, 48_000))
        _dsdPcmGainDb.value = sp.getInt(KEY_DSD_PCM_GAIN_DB, 0).coerceIn(0, 6)
        _oversamplingMode.value = OversamplingMode.fromWire(sp.getString(KEY_OVERSAMPLING_MODE, null))
        _resamplerFilter.value = ResamplerFilterMode.fromWire(sp.getString(KEY_RESAMPLER_FILTER, null))
        _ditherMode.value = DitherMode.fromWire(sp.getString(KEY_DITHER_MODE, null))
        _pcmToDsdMode.value = PcmToDsdMode.fromWire(sp.getString(KEY_PCM_TO_DSD_MODE, null))
        _dsp64BitPrecision.value = sp.getBoolean(KEY_DSP_64BIT_PRECISION, true)
    }

    fun sanitizeDsdCutoff(hz: Int): Int = when {
        hz <= 25_000 -> 24_000
        hz <= 35_000 -> 30_000
        hz <= 49_000 -> 48_000
        else -> 50_000
    }

    fun setBitPerfectMode(value: BitPerfectMode) {
        _bitPerfectMode.value = value
        if (value != BitPerfectMode.OFF) {
            _preferredActiveMode.value = value
            prefs?.edit()
                ?.putString(KEY_MODE, value.name)
                ?.putString(KEY_PREFERRED_ACTIVE_MODE, value.name)
                ?.apply()
        } else {
            prefs?.edit()?.putString(KEY_MODE, value.name)?.apply()
        }
    }

    fun setConvertForLimitedDac(value: Boolean) {
        _convertForLimitedDac.value = value
        prefs?.edit()?.putBoolean(KEY_CONVERT_FOR_LIMITED_DAC, value)?.apply()
    }

    fun setUsbAllowFixedVolume(value: Boolean) {
        _usbAllowFixedVolume.value = value
        prefs?.edit()?.putBoolean(KEY_USB_ALLOW_FIXED_VOLUME, value)?.apply()
    }

    fun setKeepDacParked(value: Boolean) {
        _keepDacParked.value = value
        prefs?.edit()?.putBoolean(KEY_KEEP_DAC_PARKED, value)?.apply()
    }

    fun setHardwareReplayGainEnabled(value: Boolean) {
        _hardwareReplayGainEnabled.value = value
        prefs?.edit()?.putBoolean(KEY_HARDWARE_REPLAYGAIN, value)?.apply()
    }

    fun setDsdPreference(value: DacDsdPreference) {
        _dsdPreference.value = value
        prefs?.edit()?.putString(KEY_DSD_PREFERENCE, value.wire)?.apply()
    }

    fun setDsdPcmCutoffHz(hz: Int) {
        val safe = sanitizeDsdCutoff(hz)
        _dsdPcmCutoffHz.value = safe
        prefs?.edit()?.putInt(KEY_DSD_PCM_CUTOFF_HZ, safe)?.apply()
    }

    fun setDsdPcmGainDb(db: Int) {
        val safe = db.coerceIn(0, 6)
        _dsdPcmGainDb.value = safe
        prefs?.edit()?.putInt(KEY_DSD_PCM_GAIN_DB, safe)?.apply()
    }

    fun setOversamplingMode(value: OversamplingMode) {
        _oversamplingMode.value = value
        prefs?.edit()?.putString(KEY_OVERSAMPLING_MODE, value.wire)?.apply()
    }

    fun setResamplerFilter(value: ResamplerFilterMode) {
        _resamplerFilter.value = value
        prefs?.edit()?.putString(KEY_RESAMPLER_FILTER, value.wire)?.apply()
    }

    fun setDitherMode(value: DitherMode) {
        _ditherMode.value = value
        prefs?.edit()?.putString(KEY_DITHER_MODE, value.wire)?.apply()
    }

    fun setPcmToDsdMode(value: PcmToDsdMode) {
        _pcmToDsdMode.value = value
        prefs?.edit()?.putString(KEY_PCM_TO_DSD_MODE, value.wire)?.apply()
    }

    fun setDsp64BitPrecision(value: Boolean) {
        _dsp64BitPrecision.value = value
        prefs?.edit()?.putBoolean(KEY_DSP_64BIT_PRECISION, value)?.apply()
    }
}
