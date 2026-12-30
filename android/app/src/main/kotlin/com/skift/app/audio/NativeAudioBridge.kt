package com.skift.app.audio

import android.hardware.usb.UsbDeviceConnection
import android.util.Log
import java.nio.ByteBuffer

/**
 * JNI bridge connecting Android Kotlin USB Host management and the Media3
 * audio pipeline to the native C++ `libaudio_engine.so` UAC 2.0 engine.
 */
object NativeAudioBridge {
    private const val TAG = "NativeAudioBridge"

    const val OUTPUT_MODE_STANDARD = 0
    const val OUTPUT_MODE_USB_DIRECT = 1

    @Volatile
    var isNativeLoaded: Boolean = false
        private set

    init {
        isNativeLoaded = try {
            System.loadLibrary("audio_engine")
            true
        } catch (t: Throwable) {
            try {
                Log.w(TAG, "libaudio_engine.so not loaded (JVM test or unsupported ABI): ${t.message}")
            } catch (_: Throwable) {
                // android.util.Log is unmocked in pure JVM unit tests.
            }
            false
        }
    }

    // Legacy USB fd JNI entry points
    external fun nativeSetUsbDeviceFd(fd: Int): Int
    external fun nativeClearUsbDeviceFd()
    external fun nativeGetUsbDeviceFd(): Int

    // Part 2 USB DAC lifecycle JNI entry points
    external fun nativeOnUsbDacConnected(fd: Int, productName: String): Int
    external fun nativeOnUsbDacConnectedWithDescriptors(
        fd: Int,
        productName: String,
        rawDescriptors: ByteArray?,
    ): Int
    external fun nativeOnUsbDacDisconnected()
    external fun nativeRegisterAltSettingCallback(callback: Any?)

    // Zero-float bit-perfect PCM ring buffer & stream control JNI entry points
    external fun nativeConfigureStream(sampleRate: Int, bitDepth: Int, channels: Int): Int
    external fun nativeWritePcmDirect(
        buffer: ByteBuffer,
        offset: Int,
        length: Int,
        inputBitDepth: Int,
    ): Int
    external fun nativeWritePcmBytes(
        pcm: ByteArray,
        offset: Int,
        length: Int,
        inputBitDepth: Int,
    ): Int
    external fun nativeFlushStream()
    external fun nativeStopStream()
    external fun nativeIsBitPerfectEnabled(): Boolean
    external fun nativeGetOutputMode(): Int
    external fun nativeIsBitPerfectActive(): Boolean

    /** Legacy helper kept for compatibility. */
    fun attachUsbConnection(connection: UsbDeviceConnection): Int {
        if (!isNativeLoaded) return -1
        return nativeSetUsbDeviceFd(connection.fileDescriptor)
    }

    /** Legacy helper kept for compatibility. */
    fun detachUsbConnection() {
        if (!isNativeLoaded) return
        nativeClearUsbDeviceFd()
    }

    fun onUsbDacConnected(
        fd: Int,
        productName: String,
        rawDescriptors: ByteArray? = null,
    ): Int {
        if (!isNativeLoaded) return -1
        return if (rawDescriptors != null && rawDescriptors.isNotEmpty()) {
            nativeOnUsbDacConnectedWithDescriptors(fd, productName, rawDescriptors)
        } else {
            nativeOnUsbDacConnected(fd, productName)
        }
    }

    fun onUsbDacDisconnected() {
        if (!isNativeLoaded) return
        nativeOnUsbDacDisconnected()
    }

    fun registerAltSettingCallback(callback: Any?) {
        if (!isNativeLoaded) return
        nativeRegisterAltSettingCallback(callback)
    }

    fun getOutputModeSafe(): Int {
        if (!isNativeLoaded) return OUTPUT_MODE_STANDARD
        return nativeGetOutputMode()
    }

    fun isBitPerfectEnabledSafe(): Boolean {
        if (!isNativeLoaded) return false
        return nativeIsBitPerfectEnabled()
    }

    fun isBitPerfectActiveSafe(): Boolean {
        if (!isNativeLoaded) return false
        return nativeIsBitPerfectActive()
    }

    fun configureStreamIfDirect(sampleRate: Int, bitDepth: Int, channels: Int) {
        if (!isNativeLoaded) return
        if (nativeGetOutputMode() != OUTPUT_MODE_STANDARD) {
            nativeConfigureStream(sampleRate, bitDepth, channels)
        }
    }

    /**
     * Pushes raw integer PCM bytes from [buffer] (without advancing its position)
     * directly into the native lock-free PCM ring buffer. Zero floating-point math.
     */
    fun writePcmBufferPreservingPosition(buffer: ByteBuffer, inputBitDepth: Int): Int {
        if (!isNativeLoaded) return 0
        val length = buffer.remaining()
        if (length <= 0) return 0
        val startPos = buffer.position()

        return if (buffer.isDirect) {
            nativeWritePcmDirect(buffer, startPos, length, inputBitDepth)
        } else if (buffer.hasArray()) {
            nativeWritePcmBytes(
                buffer.array(),
                buffer.arrayOffset() + startPos,
                length,
                inputBitDepth,
            )
        } else {
            val copy = ByteArray(length)
            val dup = buffer.duplicate()
            dup.get(copy)
            nativeWritePcmBytes(copy, 0, length, inputBitDepth)
        }
    }

    fun flushStreamSafe() {
        if (!isNativeLoaded) return
        nativeFlushStream()
    }
}
