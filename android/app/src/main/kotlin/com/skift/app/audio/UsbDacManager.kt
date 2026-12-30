package com.skift.app.audio

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.os.Build
import android.util.Log
import androidx.annotation.Keep

/**
 * Android USB Host bridge managing USB Audio Class (UAC 2.0) DAC attach/detach
 * events, automatic `PendingIntent` permission negotiation, interface claiming
 * (detaching kernel `snd-usb-audio`), and JNI handoff to `libaudio_engine.so`.
 */
class UsbDacManager(context: Context) {
    private val appContext = context.applicationContext
    private val usbManager: UsbManager? =
        appContext.getSystemService(Context.USB_SERVICE) as? UsbManager

    private val actionUsbPermission = "${appContext.packageName}.USB_DAC_PERMISSION"

    private val lock = Any()
    private var started = false
    private var activeDevice: UsbDevice? = null
    private var activeConnection: UsbDeviceConnection? = null
    private val claimedInterfaces = mutableListOf<UsbInterface>()

    companion object {
        private const val TAG = "UsbDacManager"
        private const val USB_SUBCLASS_AUDIO_CONTROL = 1
        private const val USB_SUBCLASS_AUDIO_STREAMING = 2
        private const val REQ_CODE_USB_PERMISSION = 49201
    }

    private val usbEventReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) {
            when (intent.action) {
                UsbManager.ACTION_USB_DEVICE_ATTACHED -> {
                    val device = extractUsbDevice(intent)
                    if (device != null && isUsbAudioPlaybackDevice(device)) {
                        Log.i(TAG, "USB Audio DAC attached: ${resolveProductName(device)}")
                        requestPermissionOrOpen(device)
                    }
                }
                UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                    val device = extractUsbDevice(intent)
                    synchronized(lock) {
                        if (device != null && activeDevice?.deviceId == device.deviceId) {
                            Log.i(TAG, "USB Audio DAC detached: ${resolveProductName(device)}")
                            disconnectLocked()
                        }
                    }
                }
            }
        }
    }

    private val permissionReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) {
            if (intent.action != actionUsbPermission) return
            val device = extractUsbDevice(intent) ?: return
            val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
            Log.i(TAG, "USB permission result granted=$granted for ${resolveProductName(device)}")
            if (granted && isUsbAudioPlaybackDevice(device)) {
                openAndAttachDevice(device)
            }
        }
    }

    /**
     * Starts listening for USB DAC attach/detach and permission broadcasts,
     * and probes any USB Audio DAC already connected at startup.
     */
    fun start() {
        synchronized(lock) {
            if (started) return
            started = true
        }

        val attachDetachFilter = IntentFilter().apply {
            addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
            addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
        }
        val permFilter = IntentFilter(actionUsbPermission)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            appContext.registerReceiver(
                usbEventReceiver,
                attachDetachFilter,
                Context.RECEIVER_EXPORTED,
            )
            appContext.registerReceiver(
                permissionReceiver,
                permFilter,
                Context.RECEIVER_NOT_EXPORTED,
            )
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            appContext.registerReceiver(usbEventReceiver, attachDetachFilter)
            @Suppress("UnspecifiedRegisterReceiverFlag")
            appContext.registerReceiver(permissionReceiver, permFilter)
        }

        scanConnectedDevices()
    }

    /** Handles `ACTION_USB_DEVICE_ATTACHED` intents delivered directly to `MainActivity`. */
    fun handleIntent(intent: Intent?) {
        if (intent == null) return
        if (intent.action == UsbManager.ACTION_USB_DEVICE_ATTACHED) {
            val device = extractUsbDevice(intent)
            if (device != null && isUsbAudioPlaybackDevice(device)) {
                requestPermissionOrOpen(device)
            }
        }
    }

    /** Scans currently connected USB devices for a UAC AudioStreaming DAC. */
    fun scanConnectedDevices() {
        val manager = usbManager ?: return
        val audioDevice = manager.deviceList.values.firstOrNull { isUsbAudioPlaybackDevice(it) }
        if (audioDevice != null) {
            Log.i(TAG, "Detected connected USB Audio DAC: ${resolveProductName(audioDevice)}")
            requestPermissionOrOpen(audioDevice)
        }
    }

    /** Stops receivers and cleanly releases the USB connection and native engine state. */
    fun stop() {
        synchronized(lock) {
            if (!started) return
            started = false
            disconnectLocked()
        }
        try {
            appContext.unregisterReceiver(usbEventReceiver)
        } catch (_: Exception) {
        }
        try {
            appContext.unregisterReceiver(permissionReceiver)
        } catch (_: Exception) {
        }
    }

    /**
     * Invoked from C++ (`LinuxUsbDevFsTransport::setInterface`) via JNI when
     * activating a non-zero isochronous alternate setting so Android allocates
     * xHCI isochronous bandwidth (Bug 3 fix from `Ma145/decent-player`).
     */
    @Keep
    fun setAltSettingFromNative(interfaceId: Int, altSetting: Int): Boolean {
        synchronized(lock) {
            val device = activeDevice ?: return false
            val conn = activeConnection ?: return false
            for (i in 0 until device.interfaceCount) {
                val iface = device.getInterface(i)
                if (iface.id == interfaceId && iface.alternateSetting == altSetting) {
                    val ok = conn.setInterface(iface)
                    Log.i(
                        TAG,
                        "setAltSettingFromNative(iface=$interfaceId, alt=$altSetting): $ok",
                    )
                    return ok
                }
            }
            Log.w(TAG, "setAltSettingFromNative: no matching interface $interfaceId alt=$altSetting")
            return false
        }
    }

    private fun requestPermissionOrOpen(device: UsbDevice) {
        val manager = usbManager ?: return
        if (manager.hasPermission(device)) {
            openAndAttachDevice(device)
            return
        }

        val permIntent = Intent(actionUsbPermission).apply {
            setPackage(appContext.packageName)
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getBroadcast(
            appContext,
            REQ_CODE_USB_PERMISSION,
            permIntent,
            flags,
        )
        Log.i(TAG, "Requesting USB permission for ${resolveProductName(device)}")
        manager.requestPermission(device, pendingIntent)
    }

    private fun openAndAttachDevice(device: UsbDevice) {
        val manager = usbManager ?: return
        synchronized(lock) {
            if (activeDevice?.deviceId == device.deviceId && activeConnection != null) {
                Log.d(TAG, "USB DAC already attached: ${resolveProductName(device)}")
                return
            }

            // Tear down any previous DAC cleanly before opening a new one.
            disconnectLocked()

            val connection = manager.openDevice(device)
            if (connection == null) {
                Log.e(TAG, "openDevice failed for ${resolveProductName(device)}")
                return
            }

            // Claim AudioControl (subclass 1) and AudioStreaming (subclass 2) with
            // force=true to detach the kernel `snd-usb-audio` driver (Bug 5 mitigation).
            var streamingClaimed = false
            val seenInterfaceIds = mutableSetOf<Int>()
            for (i in 0 until device.interfaceCount) {
                val iface = device.getInterface(i)
                if (iface.interfaceClass != UsbConstants.USB_CLASS_AUDIO) continue
                if (iface.interfaceSubclass != USB_SUBCLASS_AUDIO_CONTROL &&
                    iface.interfaceSubclass != USB_SUBCLASS_AUDIO_STREAMING
                ) {
                    continue
                }
                if (!seenInterfaceIds.add(iface.id)) continue
                val claimed = connection.claimInterface(iface, true)
                Log.i(
                    TAG,
                    "claimInterface(id=${iface.id}, sub=${iface.interfaceSubclass}, force=true): $claimed",
                )
                if (claimed) {
                    claimedInterfaces.add(iface)
                    if (iface.interfaceSubclass == USB_SUBCLASS_AUDIO_STREAMING) {
                        streamingClaimed = true
                    }
                }
            }

            if (!streamingClaimed) {
                Log.e(TAG, "Failed to claim AudioStreaming interface for ${resolveProductName(device)}")
                releaseClaimedInterfacesLocked(connection)
                connection.close()
                return
            }

            // Force zero-bandwidth alt=0 before handing off to native UAC 2.0 driver.
            for (i in 0 until device.interfaceCount) {
                val iface = device.getInterface(i)
                if (iface.interfaceClass == UsbConstants.USB_CLASS_AUDIO &&
                    iface.interfaceSubclass == USB_SUBCLASS_AUDIO_STREAMING &&
                    iface.alternateSetting == 0
                ) {
                    connection.setInterface(iface)
                    break
                }
            }

            val fd = connection.fileDescriptor
            val rawDescriptors = connection.rawDescriptors
            val productName = resolveProductName(device)
            if (fd < 0) {
                Log.e(TAG, "Invalid fileDescriptor ($fd) for $productName")
                releaseClaimedInterfacesLocked(connection)
                connection.close()
                return
            }

            activeDevice = device
            activeConnection = connection

            NativeAudioBridge.registerAltSettingCallback(this)
            val rc = NativeAudioBridge.onUsbDacConnected(fd, productName, rawDescriptors)
            if (rc != 0) {
                Log.e(TAG, "nativeOnUsbDacConnected failed (rc=$rc) for $productName")
                disconnectLocked()
                return
            }
            Log.i(
                TAG,
                "Attached USB DAC '$productName' (fd=$fd, rawDesc=${rawDescriptors?.size ?: 0}B)",
            )
        }
    }

    private fun disconnectLocked() {
        val conn = activeConnection
        activeDevice = null
        activeConnection = null

        // Stop native 80-URB thread & drain all in-flight URBs BEFORE closing fd.
        NativeAudioBridge.onUsbDacDisconnected()
        NativeAudioBridge.registerAltSettingCallback(null)

        if (conn != null) {
            releaseClaimedInterfacesLocked(conn)
            try {
                conn.close()
            } catch (_: Exception) {
            }
        }
    }

    private fun releaseClaimedInterfacesLocked(connection: UsbDeviceConnection) {
        for (iface in claimedInterfaces) {
            try {
                connection.releaseInterface(iface)
            } catch (_: Exception) {
            }
        }
        claimedInterfaces.clear()
    }

    private fun isUsbAudioPlaybackDevice(device: UsbDevice): Boolean {
        for (i in 0 until device.interfaceCount) {
            val iface = device.getInterface(i)
            if (iface.interfaceClass == UsbConstants.USB_CLASS_AUDIO &&
                iface.interfaceSubclass == USB_SUBCLASS_AUDIO_STREAMING
            ) {
                for (e in 0 until iface.endpointCount) {
                    val ep = iface.getEndpoint(e)
                    if (ep.type == UsbConstants.USB_ENDPOINT_XFER_ISOC &&
                        ep.direction == UsbConstants.USB_DIR_OUT
                    ) {
                        return true
                    }
                }
            }
        }
        return false
    }

    private fun resolveProductName(device: UsbDevice): String {
        val product = device.productName?.trim().orEmpty()
        if (product.isNotEmpty()) return product
        val manufacturer = device.manufacturerName?.trim().orEmpty()
        if (manufacturer.isNotEmpty()) return "$manufacturer USB DAC"
        return "USB Audio DAC"
    }

    private fun extractUsbDevice(intent: Intent): UsbDevice? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
        }
    }
}
