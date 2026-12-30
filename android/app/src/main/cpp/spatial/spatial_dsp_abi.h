#pragma once

#include <cstdint>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#  define LARRBI_SPATIAL_API
#else
#  define LARRBI_SPATIAL_API __attribute__((visibility("default")))
#endif

// Matches SpatialAudioService enum IDs in Dart & Kotlin 1:1.
enum SkiftSpatialMode : int32_t {
    LARRBI_SPATIAL_OFF             = 0,
    LARRBI_SPATIAL_DOLBY_ATMOS     = 1,
    LARRBI_SPATIAL_DOLBY_RESONANCE = 2,
    LARRBI_SPATIAL_DIRAC_LIVE      = 3,
    LARRBI_SPATIAL_DTS_X           = 4,
    LARRBI_SPATIAL_MERIDIAN        = 5,
    LARRBI_SPATIAL_THX             = 6,
    LARRBI_SPATIAL_SONY_360RA      = 7,
    LARRBI_SPATIAL_APPLE_SPATIAL   = 8,
    LARRBI_SPATIAL_AURO_3D         = 9,
    LARRBI_SPATIAL_IMAX_ENHANCED   = 10,
    LARRBI_SPATIAL_WAVES_NX        = 11,
    LARRBI_SPATIAL_BBE_SONIC       = 12,
};

// Telemetry snapshot exported via C ABI (Dart FFI) and JNI (Kotlin).
struct SkiftSpatialTelemetry {
    int32_t activeMode;
    int32_t sampleRate;
    int32_t inputChannels;
    int32_t dolbyOptiView;
    int32_t hardwareAtmosActive;     // 1 when device HW Atmos/Spatializer handles spatialization
    int32_t hardwarePassthrough;     // 1 when yielding software virtualization to HW Atmos
    int32_t customFirLoaded;         // 1 when a user .wav FIR impulse response is active
    int32_t firTapCount;
    int32_t mqaSyncDetected;         // 1 when 36-bit MQA magic sync word seen in PCM stream
    int32_t crossfading;             // 1 while 15ms cosine crossfade is in progress
    float   coherenceEstimate;       // Smoothed inter-channel coherence [0..1]
    float   headYawDeg;              // Active head-tracking yaw [-180..180]
    float   headPitchDeg;            // Active head-tracking pitch [-90..90]
    float   outputPeakDbfs;          // Last block peak level in dBFS
    float   processingMicros;        // Last block C++ processing time in microseconds
};

// Lifecycle & Real-Time Processing (C ABI for JNI & Dart FFI)
LARRBI_SPATIAL_API void*   skift_spatial_create(int32_t sample_rate);
LARRBI_SPATIAL_API void    skift_spatial_destroy(void* handle);
LARRBI_SPATIAL_API void    skift_spatial_configure(void* handle, int32_t sample_rate, int32_t input_channels);
LARRBI_SPATIAL_API void    skift_spatial_reset(void* handle);

// Lock-free parameter controls (safe to call from Dart FFI / UI thread)
LARRBI_SPATIAL_API void    skift_spatial_set_mode(void* handle, int32_t mode);
LARRBI_SPATIAL_API void    skift_spatial_set_optiview(void* handle, int32_t enabled);
LARRBI_SPATIAL_API void    skift_spatial_set_bypass(void* handle, int32_t bypassed);
LARRBI_SPATIAL_API void    skift_spatial_set_hw_atmos_active(void* handle, int32_t active);
LARRBI_SPATIAL_API void    skift_spatial_set_head_pose(void* handle, float yaw_deg, float pitch_deg);

// Off-audio-thread .wav FIR loader for Dirac Live / custom BRIR (16/24/32 PCM or float32)
// Returns 1 on success, 0 on failure.
LARRBI_SPATIAL_API int32_t skift_spatial_load_fir_wav(void* handle, const char* wav_path);
LARRBI_SPATIAL_API void    skift_spatial_clear_fir_wav(void* handle);

// Real-time audio callback (ZERO heap allocations, ZERO mutex locks).
// Reads `frame_count * input_channels` floats from `in_interleaved` and writes
// `frame_count * 2` binaural stereo floats into `out_stereo`.
// May be called in-place when `input_channels == 2` (`in_interleaved == out_stereo`).
// Returns 1 if audio was processed, 0 if completely neutral passthrough.
LARRBI_SPATIAL_API int32_t skift_spatial_process(
    void*        handle,
    const float* in_interleaved,
    float*       out_stereo,
    int32_t      frame_count,
    int32_t      input_channels);

// Returns 1 when engine is actively processing or finishing a 15ms cosine fade-out.
LARRBI_SPATIAL_API int32_t skift_spatial_is_active(void* handle);

// Lock-free telemetry read.
LARRBI_SPATIAL_API void    skift_spatial_get_telemetry(void* handle, SkiftSpatialTelemetry* out_telemetry);

// Global shared handle helper for Dart FFI -> active Android Media3 engine bridge.
LARRBI_SPATIAL_API void*   skift_spatial_get_global_instance(void);

#ifdef __cplusplus
}
#endif
