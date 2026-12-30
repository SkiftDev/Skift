package com.skift.app.dsp

/** Keys are independent of Android's transient audio port IDs. */
internal data class PlaybackRoute(
    val kind: String,
    val key: String? = null,
    val aliases: List<String> = emptyList()
) {
    companion object {
        fun forOutput(kind: String, name: String, address: String = "",
                      usbProduct: String = "", serial: String = ""): PlaybackRoute {
            val label = name.trim().lowercase()
            val addr = address.trim().lowercase()
            val keys = linkedSetOf<String>()
            when (kind) {
                "bluetooth" -> {
                    if (addr.isNotEmpty() && addr !in setOf("02:00:00:00:00:00","00:00:00:00:00:00","unknown"))
                        keys.add("bt:$addr")
                    if (label.isNotEmpty()) keys.add("bt:$label")
                }
                "usb" -> {
                    if (usbProduct.isNotEmpty()) {
                        if (serial.isNotBlank()) keys.add("usb:$usbProduct:$serial")
                        keys.add("usb:$usbProduct")
                    }
                    if (label.isNotEmpty()) keys.add("usb:name:$label")
                }
            }
            return PlaybackRoute(kind, keys.firstOrNull(), keys.drop(1))
        }
    }
}

internal object PresetResolver {
    fun resolve(keys: Set<String>, song: String?, route: PlaybackRoute): String? {
        if (!song.isNullOrBlank() && "song:$song" in keys) return "song:$song"
        route.key?.let { if (it in keys) return it }
        route.aliases.firstOrNull { it in keys }?.let { return it }
        if (route.kind in keys) return route.kind
        return "global".takeIf { it in keys }
    }
}

/** The generation check also rejects callbacks already dequeued at cancellation. */
internal class RouteDebouncer(
    private val schedule: (Long, () -> Unit) -> Unit,
    private val settle: () -> Unit
) {
    private var generation = 0L
    fun change() {
        val version = ++generation
        schedule(200L) { if (version == generation) settle() }
    }
    fun cancel() { generation++ }
}

internal typealias PresetParams = Map<String, Any?>

/** Main-thread policy. Only the effective EQ fields overlay the live playback
 * configuration. A draft is pinned until explicitly assigned or discarded. */
internal class PresetSession {
    var rules: Map<String, PresetParams> = emptyMap()
    var song: String? = null
    var route = PlaybackRoute("speaker")
    var draft: PresetParams? = null
    var preview: PresetParams? = null
    val key: String?
        get() = PresetResolver.resolve(rules.keys, song, route)
    val effective: PresetParams?
        get() = preview ?: draft ?: rules[key]
    fun merged(base: PresetParams): PresetParams = effective?.let { base + it } ?: base

    companion object {
        // Never persist or override live, USB, replay gain, or master bypass flags.
        private val keys = setOf("eqEnabled", "eqMode", "graphicBandCount", "graphicBands",
            "eqBands", "parametricBands", "preampDb", "autoPreamp", "toneEnabled",
            "bassGainDb", "bassNorm", "bassFreqHz", "bassQ", "trebleGainDb",
            "trebleNorm", "trebleFreqHz",
            "trebleQ", "limiterEnabled", "limiterThresholdDb", "scaledLimiterThreshold",
            "dspBorderGain", "noDvcHeadroomDb",
            "autoEqFilters", "autoEqPreampDb", "autoEqBands", "graphicCustom",
            "graphicStartHz", "graphicEndHz", "smoothGains",
            "panLaw", "ditherEnabled", "roomSize", "reverbWidth", "stereoWidth")
        fun extract(raw: Map<*, *>): PresetParams =
            keys.filter { raw.containsKey(it) }.associateWith { raw[it] }
    }
}
