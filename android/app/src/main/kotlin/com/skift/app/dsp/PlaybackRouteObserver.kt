package com.skift.app.dsp

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaRouter
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.skift.app.audio.pipeline.AudioPipelineProbe

/** Application context only. Never changes the player's route. */
internal class PlaybackRouteObserver(private val context: Context, private val publish: (PlaybackRoute) -> Unit) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val router = context.getSystemService(MediaRouter::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var preferred: Int? = null
    private val debounce = RouteDebouncer({ delay, action -> main.postDelayed({action()},delay) }, ::refresh)
    private val devices = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>) = debounce.change()
        override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>) {
            if (removed.any { it.id==preferred }) preferred=null
            debounce.change()
        }
    }
    private val routes = object : MediaRouter.SimpleCallback() {
        override fun onRouteSelected(r: MediaRouter, type: Int, info: MediaRouter.RouteInfo) = debounce.change()
        override fun onRouteChanged(r: MediaRouter, info: MediaRouter.RouteInfo) = debounce.change()
        override fun onRouteUnselected(r: MediaRouter, type: Int, info: MediaRouter.RouteInfo) = debounce.change()
    }
    fun start() {
        runCatching { audio.registerAudioDeviceCallback(devices, main) }
        runCatching { router.addCallback(MediaRouter.ROUTE_TYPE_LIVE_AUDIO, routes) }
        refresh()
    }
    fun prefer(id: Int?) { preferred=id; debounce.change() }
    fun refresh() {
        val cast = runCatching {
            router.getSelectedRoute(MediaRouter.ROUTE_TYPE_LIVE_AUDIO)?.playbackType ==
                MediaRouter.RouteInfo.PLAYBACK_TYPE_REMOTE
        }.getOrDefault(false)
        if (cast) { publish(PlaybackRoute("hdmi")); return }
        val device = runCatching {
            preferred?.let { id -> audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).firstOrNull { it.id==id } }
                ?: AudioPipelineProbe.resolveActiveOutputDevice(audio)
        }.getOrNull() ?: return
        publish(describe(context,device))
    }

    companion object {
        fun kind(type: Int): String = when(type) {
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
            AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_BLE_SPEAKER,
            AudioDeviceInfo.TYPE_BLE_BROADCAST, AudioDeviceInfo.TYPE_HEARING_AID -> "bluetooth"
            AudioDeviceInfo.TYPE_USB_ACCESSORY, AudioDeviceInfo.TYPE_USB_DEVICE,
            AudioDeviceInfo.TYPE_USB_HEADSET -> "usb"
            AudioDeviceInfo.TYPE_LINE_ANALOG, AudioDeviceInfo.TYPE_LINE_DIGITAL,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_WIRED_HEADSET -> "wired"
            AudioDeviceInfo.TYPE_HDMI, AudioDeviceInfo.TYPE_HDMI_ARC,
            AudioDeviceInfo.TYPE_HDMI_EARC, AudioDeviceInfo.TYPE_REMOTE_SUBMIX,
            AudioDeviceInfo.TYPE_AUX_LINE -> "hdmi"
            AudioDeviceInfo.TYPE_BUILTIN_SPEAKER, AudioDeviceInfo.TYPE_BUILTIN_SPEAKER_SAFE,
            AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> "speaker"
            else -> "other"
        }
        fun describe(context: Context, info: AudioDeviceInfo): PlaybackRoute {
            val kind = kind(info.type)
            val name = runCatching { info.productName.toString() }.getOrDefault("")
            val address = runCatching {
                if (Build.VERSION.SDK_INT >= 28 && (kind != "bluetooth" || Build.VERSION.SDK_INT < 31 ||
                    context.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT)==PackageManager.PERMISSION_GRANTED))
                    info.address.orEmpty() else ""
            }.getOrDefault("")
            if (kind=="usb") runCatching {
                val manager=context.getSystemService(UsbManager::class.java)
                val devices=manager.deviceList.values.filter { dev ->
                    (0 until dev.interfaceCount).any { dev.getInterface(it).interfaceClass==UsbConstants.USB_CLASS_AUDIO }
                }
                val dev=devices.singleOrNull { it.productName.equals(name,true) } ?: devices.singleOrNull()
                if (dev!=null) {
                    val serial=runCatching { if (manager.hasPermission(dev)) dev.serialNumber else null }.getOrNull()
                    return PlaybackRoute.forOutput(kind,name,usbProduct="${dev.vendorId}:${dev.productId}",
                        serial=serial.orEmpty())
                }
            }
            return PlaybackRoute.forOutput(kind,name,address)
        }
    }
}
