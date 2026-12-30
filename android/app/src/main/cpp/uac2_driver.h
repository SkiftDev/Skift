#ifndef LARRBI_UAC2_DRIVER_H
#define LARRBI_UAC2_DRIVER_H

#include "lock_free_pcm_ring.h"
#include "uac2_descriptor.h"
#include "usb_transport.h"

#include <array>
#include <atomic>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace skift::audio {

/// Bit-perfect UAC 2.0 Audio Driver + 80-URB Isochronous Packetizer.
///
/// Implements the full protocol-matched lifecycle validated in `Ma145/decent-player`:
/// 1. Parse raw USB descriptors (AudioControl / AudioStreaming / Clock Source / Feature Unit)
/// 2. Claim interfaces (detaching kernel `snd-usb-audio` driver on real USB)
/// 3. Sample rate switch: drain URBs -> alt=0 reset -> Clock Source `SET_CUR` +
///    `GET_CUR` + `CLOCK_VALID` -> PLL settle -> alt=N activation -> feedback sync
/// 4. Dedicated consumer thread pulling raw integer PCM from `LockFreePcmRing`
///    straight into an 80-URB x 8-packet isochronous ring (zero float math,
///    zero short URBs, continuous async feedback clock calibration).
class Uac2Driver {
public:
    static constexpr int kNumAudioUrbs = 80;
    static constexpr int kPacketsPerUrb = 8;
    static constexpr size_t kUrbBufferSize = 4096;

    explicit Uac2Driver(std::shared_ptr<UsbTransportInterface> transport);
    ~Uac2Driver();

    Uac2Driver(const Uac2Driver&) = delete;
    Uac2Driver& operator=(const Uac2Driver&) = delete;

    /// Parses descriptors, claims interfaces, and probes Feature Unit volume range.
    bool initialize();

    /// Protocol-matched rate/format switch and starts the 80-URB streaming thread.
    bool configureAndStart(
        uint32_t sample_rate,
        uint32_t input_bit_depth,
        uint32_t channels,
        LockFreePcmRing* pcm_ring);

    /// Stops streaming thread and drains all in-flight URBs safely before alt=0.
    void stopStream();

    /// Resets packetizer accumulators/residual bytes (e.g., on seek).
    void flush();

    /// Sets UAC 2.0 Feature Unit hardware volume (0..100%). Returns true on success.
    bool setHardwareVolumePercent(uint8_t percent);

    /// Enables or bypasses Feature Unit hardware volume (fixed 100% line-out mode).
    void setHardwareVolumeBypass(bool bypass);

    /// Releases interfaces and shuts down cleanly.
    void shutdown();

    // ── Thread-safe telemetry accessors ─────────────────────────────────────

    const Uac2DeviceDescriptor& descriptor() const { return descriptor_; }
    std::shared_ptr<UsbTransportInterface> transport() const { return transport_; }
    bool isInitialized() const { return initialized_.load(std::memory_order_acquire); }
    bool isStreaming() const { return streaming_.load(std::memory_order_acquire); }
    uint32_t outputSampleRate() const { return active_sample_rate_.load(std::memory_order_acquire); }
    uint32_t outputBitDepth() const { return active_bit_depth_.load(std::memory_order_acquire); }
    uint8_t activeAltSetting() const { return active_alt_setting_.load(std::memory_order_acquire); }
    uint32_t urbsInFlight() const { return urbs_in_flight_atomic_.load(std::memory_order_acquire); }
    uint64_t framesDelivered() const { return frames_delivered_.load(std::memory_order_acquire); }
    double feedbackHz() const { return feedback_hz_.load(std::memory_order_acquire); }
    bool isHardwareVolumeSupported() const { return hw_vol_supported_.load(std::memory_order_acquire); }
    bool isHardwareVolumeActive() const {
        return hw_vol_supported_.load(std::memory_order_acquire) &&
               !hw_vol_bypassed_.load(std::memory_order_acquire);
    }
    uint8_t hardwareVolumePercent() const { return hw_vol_percent_.load(std::memory_order_acquire); }
    uint32_t shortUrbCount() const { return short_urb_count_.load(std::memory_order_acquire); }

    // Pure integer bit-depth matching helpers (zero floating-point math).
    static void padInt16ToInt32(const uint8_t* src, uint8_t* dst, size_t num_samples);
    static void padInt24ToInt32(const uint8_t* src, uint8_t* dst, size_t num_samples);
    static void padInt16ToInt24(const uint8_t* src, uint8_t* dst, size_t num_samples);

private:
    struct AudioUrbSlot {
        UsbUrb urb{};
        std::array<uint8_t, kUrbBufferSize> buffer{};
    };

    bool probeHardwareVolumeRange();
    bool switchClockSourceRate(uint32_t sample_rate);
    double probeInitialFeedback(uint8_t ep_feedback);
    bool submitFeedbackUrb();
    void handleFeedbackCompletion();
    int submitRingUrb(const int* pkt_sizes, int num_packets, int total_bytes);
    int reapOldestAudioUrb(int timeout_ms);
    int drainAllUrbs();
    void submitPcmBytesToUrbs(const uint8_t* pcm_data, size_t total_bytes);
    void consumerThreadMain();

    std::shared_ptr<UsbTransportInterface> transport_;
    Uac2DeviceDescriptor descriptor_{};
    Uac2AltSetting current_alt_{};

    std::mutex control_mutex_;
    std::atomic<bool> initialized_{false};
    std::atomic<bool> streaming_{false};
    std::atomic<bool> stop_requested_{false};
    std::atomic<bool> flush_requested_{false};

    LockFreePcmRing* pcm_ring_ = nullptr;
    uint32_t input_bit_depth_ = 16;
    uint32_t channels_ = 2;
    uint32_t bytes_per_sample_ = 2;
    uint32_t bytes_per_frame_ = 4;

    // Pre-allocated 80-URB ring + 1 recycled feedback URB (zero hot-path malloc).
    std::array<AudioUrbSlot, kNumAudioUrbs> urb_ring_{};
    UsbUrb feedback_urb_{};
    std::array<uint8_t, 4> feedback_buffer_{};
    bool feedback_in_flight_ = false;

    int submit_idx_ = 0;
    int reap_idx_ = 0;
    int urbs_in_flight_ = 0;
    double frame_accumulator_ = 0.0;
    double calibrated_fpmf_ = 6.0;

    std::array<uint8_t, kUrbBufferSize> residual_buffer_{};
    size_t residual_bytes_ = 0;

    // Hardware volume state (UAC 2.0 Feature Unit, 1/256 dB signed int16)
    std::atomic<bool> hw_vol_supported_{false};
    std::atomic<bool> hw_vol_bypassed_{false};
    std::atomic<uint8_t> hw_vol_percent_{100};
    int16_t hw_vol_min_db256_ = -16384;
    int16_t hw_vol_max_db256_ = 0;
    int16_t hw_vol_res_db256_ = 128;

    // Telemetry atomics
    std::atomic<uint32_t> active_sample_rate_{0};
    std::atomic<uint32_t> active_bit_depth_{0};
    std::atomic<uint8_t> active_alt_setting_{0};
    std::atomic<uint32_t> urbs_in_flight_atomic_{0};
    std::atomic<uint64_t> frames_delivered_{0};
    std::atomic<double> feedback_hz_{0.0};
    std::atomic<uint32_t> short_urb_count_{0};

    std::thread consumer_thread_;
};

}  // namespace skift::audio

#endif  // LARRBI_UAC2_DRIVER_H
