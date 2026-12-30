package com.skift.app.audio.bitperfect.usb

import com.skift.app.audio.bitperfect.BitPerfectTransport

/**
 * Common contract shared by the primary Rust `dev.usbdac` v0.2.6 transport
 * ([UsbdacDirectTransport]) and the legacy C++ fallback ([UsbDirectTransport]).
 */
internal interface DirectUsbTransport : BitPerfectTransport {
    val usbDeviceId: Int
    val dacProfileKey: String
    val usbVolumeKey: String?
    val usbSoftwareVolumeKey: String?
    val activeAlternate: Int
    val activeClockId: Int
    val volume: UsbVolume.Snapshot?
    val isSoftwareVolume: Boolean

    /**
     * When true, the transport applies software gain internally (e.g. via
     * `dev.usbdac.DacStream.setSoftwareGain`) so [BitPerfectAudioSink] must
     * not double-scale PCM samples before calling [write].
     */
    val usesNativeSoftwareGain: Boolean get() = false

    fun setSoftwareGain(gain: Double) = Unit

    fun setVolume(db: Double): UsbVolume.Snapshot

    fun setKeepDacParked(keep: Boolean) = Unit

    fun markDetached()

    fun liveTelemetry(): UsbDirectTransport.LiveTelemetry?

    /** Rich live UAC 1/2/3 descriptor & streaming topology ("USB X-Ray"). */
    fun usbXraySnapshot(): Map<String, Any?>? = null
}
