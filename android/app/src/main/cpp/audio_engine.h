#ifndef LARRBI_AUDIO_ENGINE_H
#define LARRBI_AUDIO_ENGINE_H

#include <stdint.h>

#if defined(_WIN32)
#define LARRBI_AE_EXPORT __declspec(dllexport)
#else
#define LARRBI_AE_EXPORT __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

// -----------------------------------------------------------------------------
// Output mode enum (ABI-stable int32_t)
// -----------------------------------------------------------------------------
typedef enum AudioOutputMode {
    AUDIO_OUTPUT_MODE_STANDARD = 0,
    AUDIO_OUTPUT_MODE_USB_DIRECT = 1,
} AudioOutputMode;

// -----------------------------------------------------------------------------
// Thread-safe FFI telemetry snapshot struct (168 bytes, naturally aligned across
// 32-bit ARMv7 and 64-bit ARM64/x86_64 with zero implicit padding).
// -----------------------------------------------------------------------------
typedef struct AudioEngineTelemetry {
    int32_t output_mode;              // offset 0   (AudioOutputMode)
    uint32_t source_sample_rate;      // offset 4   (Hz)
    uint32_t source_bit_depth;        // offset 8   (16, 24, 32)
    uint32_t source_channels;         // offset 12  (1 or 2)
    uint32_t bitrate_kbps;            // offset 16  (kbps, 0 if unknown)
    uint32_t output_sample_rate;      // offset 20  (active DAC/output Hz)
    uint32_t output_bit_depth;        // offset 24  (active DAC/output bits)
    uint32_t active_urbs_in_flight;   // offset 28  (0..80)
    uint64_t underrun_count;          // offset 32  (total PCM ring underruns)
    uint64_t frames_delivered;        // offset 40  (total USB PCM frames sent)
    double feedback_hz;               // offset 48  (measured async feedback clock Hz)
    uint32_t short_urb_count;         // offset 56  (should always be 0)
    uint8_t is_bit_perfect_active;    // offset 60  (bool: 1 when 1:1 direct bit-perfect)
    uint8_t bit_perfect_enabled;      // offset 61  (bool: user toggle state)
    uint8_t is_hardware_volume;       // offset 62  (bool: 1 when UAC2 Feature Unit vol active)
    uint8_t hardware_volume_supported;// offset 63  (bool: 1 when DAC exposes UAC2 FU vol)
    uint8_t hardware_volume_percent;  // offset 64  (0..100)
    uint8_t clock_source_id;          // offset 65  (parsed UAC2 bClockID, e.g. 0x05)
    uint8_t active_alt_setting;       // offset 66  (active AudioStreaming alt setting)
    uint8_t _reserved;                // offset 67  (alignment pad)
    char device_name[64];             // offset 68  (UTF-8 NUL-terminated)
    char codec_name[32];              // offset 132 (UTF-8 NUL-terminated)
    uint8_t _pad_tail[4];             // offset 164..167 (pads struct to 168 bytes)
} AudioEngineTelemetry;

// -----------------------------------------------------------------------------
// Legacy lifecycle & USB fd exports (preserved for compatibility)
// -----------------------------------------------------------------------------

/// Returns the native audio engine ABI/implementation version.
LARRBI_AE_EXPORT int32_t audio_engine_get_version(void);

/// Initializes internal engine state. Idempotent; returns 0 on success.
LARRBI_AE_EXPORT int32_t audio_engine_init(void);

/// Resets internal engine state, stops streaming, and clears any USB descriptor.
LARRBI_AE_EXPORT void audio_engine_shutdown(void);

/// Stores a non-negative USB device file descriptor borrowed from UsbDeviceConnection.
/// Returns 0 on success, or -1 if fd < 0.
LARRBI_AE_EXPORT int32_t audio_engine_set_usb_fd(int32_t fd);

/// Returns the currently stored USB device file descriptor, or -1 if unset.
LARRBI_AE_EXPORT int32_t audio_engine_get_usb_fd(void);

/// Clears the stored USB device file descriptor (sets it to -1) and disconnects USB Direct.
LARRBI_AE_EXPORT void audio_engine_clear_usb_fd(void);

/// Returns 1 if a valid USB file descriptor (>= 0) is currently set, 0 otherwise.
LARRBI_AE_EXPORT int32_t audio_engine_is_usb_ready(void);

// -----------------------------------------------------------------------------
// Bit-Perfect UAC 2.0 Engine & Telemetry exports for dart:ffi
// -----------------------------------------------------------------------------

/// Returns `sizeof(AudioEngineTelemetry)` so dart:ffi can verify exact ABI parity
/// before reading any fields.
LARRBI_AE_EXPORT uint32_t audio_engine_get_telemetry_size(void);

/// Copies a thread-safe snapshot of `AudioEngineTelemetry` into `out_telemetry`.
/// Returns 0 on success, -1 if `out_telemetry` is null.
LARRBI_AE_EXPORT int32_t audio_engine_get_telemetry(AudioEngineTelemetry* out_telemetry);

/// Enables (non-zero) or disables (0) Bit-Perfect mode (bypasses all DSP/FX & SW volume).
LARRBI_AE_EXPORT void audio_engine_set_bit_perfect_enabled(int32_t enabled);

/// Returns 1 if Bit-Perfect mode is enabled, 0 otherwise.
LARRBI_AE_EXPORT int32_t audio_engine_is_bit_perfect_enabled(void);

/// Routes volume (0..100%) to the DAC's UAC 2.0 Feature Unit hardware volume register.
/// Returns 0 on success, -1 if hardware volume is unsupported or bypassed.
LARRBI_AE_EXPORT int32_t audio_engine_set_hardware_volume(int32_t percent);

/// Bypasses (1) or re-enables (0) UAC 2.0 Feature Unit hardware volume (Fixed 100% line-out).
LARRBI_AE_EXPORT void audio_engine_set_hardware_volume_bypass(int32_t bypass);

/// Updates source track metadata displayed in telemetry (codec, Hz, bit depth, channels, kbps).
LARRBI_AE_EXPORT void audio_engine_set_source_metadata(
    const char* codec_name,
    uint32_t sample_rate,
    uint32_t bit_depth,
    uint32_t channels,
    uint32_t bitrate_kbps);

/// Configures the active UAC 2.0 stream (alt=0 -> Clock Source SET_CUR -> alt=N -> 80-URB thread).
/// Returns 0 on success, -1 if no USB transport is active or rate unsupported.
LARRBI_AE_EXPORT int32_t audio_engine_configure_stream(
    uint32_t sample_rate,
    uint32_t bit_depth,
    uint32_t channels);

/// Pushes raw decoded integer PCM bytes into the lock-free PCM ring buffer (zero-float).
/// Returns bytes written (>= 0), or -1 on error.
LARRBI_AE_EXPORT int32_t audio_engine_write_pcm(
    const uint8_t* pcm_bytes,
    uint32_t byte_count,
    uint32_t input_bit_depth);

/// Flushes the lock-free PCM ring buffer and packetizer residuals (e.g., on seek).
LARRBI_AE_EXPORT void audio_engine_flush(void);

/// Stops the active 80-URB streaming thread and drains all in-flight URBs cleanly.
LARRBI_AE_EXPORT void audio_engine_stop_stream(void);

/// Simple C-heap allocator helpers for zero-dependency `dart:ffi` string passing.
LARRBI_AE_EXPORT void* audio_engine_alloc(uint32_t size);
LARRBI_AE_EXPORT void audio_engine_free(void* ptr);

#ifdef __cplusplus
}
#endif

#endif  // LARRBI_AUDIO_ENGINE_H
