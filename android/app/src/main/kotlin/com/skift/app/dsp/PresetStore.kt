package com.skift.app.dsp

import android.content.Context
import android.util.Base64
import io.flutter.plugin.common.StandardMessageCodec
import java.nio.ByteBuffer

/** Durable copy for service startup before a Dart isolate or Activity exists. */
internal class PresetStore(context: Context) {
    private val prefs=context.getSharedPreferences("sound_lab_presets_v3",Context.MODE_PRIVATE)
    private val codec=StandardMessageCodec.INSTANCE
    fun read(): Map<String,PresetParams> = runCatching {
        val bytes=Base64.decode(prefs.getString("rules",""),Base64.NO_WRAP)
        decode(codec.decodeMessage(ByteBuffer.wrap(bytes)) as? Map<*,*>)
    }.getOrDefault(emptyMap())

    fun write(rules: Map<String,PresetParams>) {
        val buf=checkNotNull(codec.encodeMessage(rules))
        val bytes=ByteArray(buf.position())
        buf.flip()
        buf.get(bytes)
        prefs.edit().putString("rules",Base64.encodeToString(bytes,Base64.NO_WRAP)).apply()
    }

    // Remember only unambiguous aliases. A second identically named device
    // invalidates the association instead of stealing another device's preset.
    fun remember(route: PlaybackRoute): PlaybackRoute {
        val key=route.key ?: return route
        val aliases=route.aliases.toMutableList()
        val remembered=prefs.getString("alias:$key",null)?.takeIf { it.isNotEmpty() }
        for (alias in aliases) {
            val old=prefs.getString("alias:$alias",null)
            if (old==remembered && remembered!=null) continue
            if (old!=null && old in aliases) {
                prefs.edit().putString("alias:$alias",key).apply()
                continue
            }
            val next=if (old==null || old==key) key else ""
            if (old!=next) prefs.edit().putString("alias:$alias",next).apply()
        }
        if (remembered!=null) aliases.add(0,remembered)
        return route.copy(aliases=aliases)
    }

    companion object {
        fun decode(raw: Map<*,*>?): Map<String,PresetParams> = buildMap {
            raw?.forEach { (key,params) ->
                if (key is String && key.isNotBlank() && params is Map<*,*>) {
                    val eq=PresetSession.extract(params)
                    if (eq.isNotEmpty()) put(key,eq)
                }
            }
        }
    }
}

/** Owns the resolver independently of Flutter. Calls arrive on Android's main
 * looper. DSP plan construction and crossfades use the normal engine path. */
internal class PresetRuntime(context: Context, private val apply: (PresetParams)->Unit) {
    val session=PresetSession()
    private val store=PresetStore(context)
    private var base: PresetParams=emptyMap()
    var notifySelection: ((String?)->Unit)? = null
    val observer=PlaybackRouteObserver(context,::route)

    fun start() {
        session.rules=store.read()
        observer.start()
        publish()
    }
    fun route(route: PlaybackRoute) {
        val next=store.remember(route)
        if (next==session.route) return
        val previous=session.key
        session.route=next
        if (previous!=session.key) publish()
    }
    fun track(id: String?) {
        if (session.song==id) return
        val previous=session.key
        session.song=id
        if (previous!=session.key) publish()
    }
    fun update(raw: Map<*,*>) {
        base=raw.entries.filter { it.key is String }.associate { it.key as String to it.value }
        apply(session.merged(base))
        base=base-"volumeBoost"
    }
    private fun publish() {
        if (base.isNotEmpty() || session.effective!=null) apply(session.merged(base))
        if (session.draft==null && session.preview==null) notifySelection?.invoke(session.key)
    }
    fun control(method: String, raw: Map<*,*>): String? {
        when (method) {
            "replace" -> {
                val next=PresetStore.decode(raw["rules"] as? Map<*,*>)
                if (session.rules!=next) { store.write(next); session.rules=next }
                if (raw["resume"]==true) { session.draft=null; session.preview=null }
            }
            "track" -> { track(raw["id"] as? String); return session.key }
            "edit", "stageEdit" -> {
                session.preview=null
                session.draft=PresetSession.extract(raw)
                // A drag stages its draft before the coalesced player update.
                // Restore on reattach still uses edit to publish immediately.
                if (method=="stageEdit") return session.key
            }
            "preview" -> session.preview=PresetSession.extract(raw)
            "cancelPreview" -> session.preview=null
            "resume" -> { session.draft=null; session.preview=null }
            "selection" -> return session.key
            else -> throw IllegalArgumentException(method)
        }
        publish()
        return session.key
    }
}
