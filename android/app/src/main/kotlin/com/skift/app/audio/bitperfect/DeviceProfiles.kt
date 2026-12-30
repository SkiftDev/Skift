/*
 * Includes material from ReChord v1.32.0 (based on BitChord).
 * Upstream projects are distributed under GNU GPL version 3.
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect

import android.os.Build

/**
 * Per-device wired Hi-Res / DAP quirks as data ().
 */
internal data class DeviceProfile(
    /** Direct PCM depths to try first; null keeps the default ladder. */
    val depthOrder: List<Int>? = null,
    /** Prefer Direct PCM ahead of AAudio Exclusive (e.g. LG Quad DAC / Android DAPs). */
    val preferDirectPcm: Boolean = false,
    /** How long an AudioTrack may go without presenting frames before the route is abandoned. */
    val progressTimeoutMs: Long = 1_500L,
    /**
     * Whether Direct PCM may probe and open `ENCODING_PCM_FLOAT` as a 24-bit container.
     * False on devices whose `direct_pcm` HAL only accepts integer PCM (e.g. LG Quad DAC).
     */
    val allowFloatDirectPcm: Boolean = true,
)

internal object DeviceProfiles {
    private val LG_QUAD_DAC_PROFILE = DeviceProfile(
        depthOrder = listOf(24, 32, 16),
        preferDirectPcm = true,
        progressTimeoutMs = 2_000L,
        allowFloatDirectPcm = false,
    )

    private val ANDROID_DAP_PROFILE = DeviceProfile(
        depthOrder = null,
        preferDirectPcm = true,
        progressTimeoutMs = 2_500L,
        allowFloatDirectPcm = true,
    )

    private val LG_QUAD_DAC_MODEL_PREFIXES = listOf(
        "LGM-V30", "LG-H93", "H930", "H931", "H932", "H933",
        "LG-VS996", "VS996", "LG-US998", "US998", "LG-LS998", "LS998", "LG-AS998", "AS998",
        "LM-V35", "LM-V40", "LM-V50", "LM-V51", "LM-V60",
        "LM-G71", "LM-G81", "LM-G82", "LM-G85",
    )

    private val DAP_MANUFACTURERS = setOf("FIIO", "HIBY", "SHANLING", "IBASSO", "CAYIN", "ASTELL&KERN")

    fun forWiredJack(
        manufacturer: String = Build.MANUFACTURER.orEmpty(),
        model: String = Build.MODEL.orEmpty(),
    ): DeviceProfile {
        val mfg = manufacturer.trim().uppercase()
        val mdl = model.trim().uppercase()
        if ((mfg == "LGE" || mfg == "LG" || mfg.startsWith("LG ")) &&
            LG_QUAD_DAC_MODEL_PREFIXES.any { mdl.startsWith(it) }
        ) {
            return LG_QUAD_DAC_PROFILE
        }
        if (mfg in DAP_MANUFACTURERS || (mfg == "SONY" && mdl.startsWith("NW-"))) {
            return ANDROID_DAP_PROFILE
        }
        return DeviceProfile()
    }
}
