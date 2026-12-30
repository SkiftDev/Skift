package com.skift.app.dsp

import org.junit.Assert.*
import org.junit.Test

class PresetResolverTest {
    @Test fun android14OutputClassification() {
        // Constants are inlined from the Android SDK, no mocked devices required.
        val kinds=mapOf(
            android.media.AudioDeviceInfo.TYPE_BLUETOOTH_A2DP to "bluetooth",
            android.media.AudioDeviceInfo.TYPE_BLE_HEADSET to "bluetooth",
            android.media.AudioDeviceInfo.TYPE_BLE_SPEAKER to "bluetooth",
            android.media.AudioDeviceInfo.TYPE_USB_HEADSET to "usb",
            android.media.AudioDeviceInfo.TYPE_USB_DEVICE to "usb",
            android.media.AudioDeviceInfo.TYPE_WIRED_HEADPHONES to "wired",
            android.media.AudioDeviceInfo.TYPE_BUILTIN_SPEAKER to "speaker",
            android.media.AudioDeviceInfo.TYPE_HDMI_EARC to "hdmi"
        )
        kinds.forEach { (type,kind) -> assertEquals(kind,PlaybackRouteObserver.kind(type)) }
    }
    private val bt=PlaybackRoute.forOutput("bluetooth","Buds","AA:BB")
    private val usb=PlaybackRoute.forOutput("usb","DAC",usbProduct="12:34",serial="abc")

    @Test fun precedenceAndRemoval() {
        val keys=linkedSetOf("song:t","bt:aa:bb","bluetooth","global")
        for (key in keys.toList()) {
            assertEquals(key,PresetResolver.resolve(keys,"t",bt))
            keys.remove(key)
        }
        assertNull(PresetResolver.resolve(keys,"t",bt))
        for (type in listOf("speaker","wired","hdmi","usb","bluetooth"))
            assertEquals(type,PresetResolver.resolve(setOf(type,"global"),null,PlaybackRoute(type)))
    }

    @Test fun permissionFallbackAndReconnection() {
        val hidden=PlaybackRoute.forOutput("bluetooth"," Buds ","02:00:00:00:00:00")
        assertEquals("bt:buds",hidden.key)
        assertEquals(hidden.key,PresetResolver.resolve(setOf("bt:buds","bluetooth"),null,bt))
        assertEquals("usb:12:34:abc",usb.key)
        assertEquals("usb:12:34",PresetResolver.resolve(setOf("usb:12:34","usb"),null,usb))
    }

    @Test fun debounceBursts() {
        var time=0L
        var route=bt
        val applied=mutableListOf<PlaybackRoute>()
        val callbacks=mutableListOf<Pair<Long,()->Unit>>()
        fun tick(ms: Long) {
            time+=ms
            callbacks.filter { it.first<=time }.forEach { callbacks.remove(it); it.second() }
        }
        val debounce=RouteDebouncer({d,f -> callbacks.add(time+d to f)}) { applied.add(route) }
        for (device in listOf(bt,usb)) {
            route=device
            debounce.change()
            tick(65)
            route=PlaybackRoute("speaker")
            debounce.change()
            tick(90)
            route=device
            debounce.change()
            val before=applied.size
            tick(199)
            assertEquals(before,applied.size)
            tick(1)
            route=PlaybackRoute("speaker")
            debounce.change()
            tick(200)
        }
        assertEquals(listOf(bt,PlaybackRoute("speaker"),usb,PlaybackRoute("speaker")),applied)
    }

    @Test fun tuningWidthDoesNotOverrideBypassOrVolume() {
        val s=PresetSession()
        val original=mapOf("stereoWidth" to 1.0, "masterBypass" to true, "volumeBoost" to 1.0)
        s.preview=PresetSession.extract(mapOf("stereoWidth" to 1.25, "masterBypass" to false, "volumeBoost" to 2.0))
        assertEquals(original + ("stereoWidth" to 1.25),s.merged(original))
        s.preview=null
        assertEquals(original,s.merged(original))
    }

    @Test fun pinnedDraftAndPreviewRollback() {
        val s=PresetSession()
        s.rules=mapOf("song:t" to mapOf("preampDb" to 2),"global" to mapOf("preampDb" to 1))
        s.draft=mapOf("preampDb" to 3)
        s.song="t"
        s.route=usb
        s.preview=mapOf("preampDb" to 4)
        assertEquals(4,s.effective?.get("preampDb"))
        s.preview=null
        assertEquals(3,s.effective?.get("preampDb"))
        s.draft=null
        assertEquals(2,s.effective?.get("preampDb"))
        assertEquals(true,s.merged(mapOf("liveBroadcastBypass" to true))["liveBroadcastBypass"])
    }
}
