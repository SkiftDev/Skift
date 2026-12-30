#include "uac2_driver.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstring>

#if defined(__ANDROID__)
#include <android/log.h>
#define LARRBI_UAC2_LOGI(...) __android_log_print(ANDROID_LOG_INFO, "SkiftUac2", __VA_ARGS__)
#define LARRBI_UAC2_LOGW(...) __android_log_print(ANDROID_LOG_WARN, "SkiftUac2", __VA_ARGS__)
#define LARRBI_UAC2_LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "SkiftUac2", __VA_ARGS__)
#else
#define LARRBI_UAC2_LOGI(...) ((void)0)
#define LARRBI_UAC2_LOGW(...) ((void)0)
#define LARRBI_UAC2_LOGE(...) ((void)0)
#endif

namespace skift::audio {

namespace {

inline uint16_t readLe16(const uint8_t* p) {
    return static_cast<uint16_t>(p[0]) | (static_cast<uint16_t>(p[1]) << 8);
}

inline uint32_t readLe32(const uint8_t* p) {
    return static_cast<uint32_t>(p[0]) |
           (static_cast<uint32_t>(p[1]) << 8) |
           (static_cast<uint32_t>(p[2]) << 16) |
           (static_cast<uint32_t>(p[3]) << 24);
}

inline void writeLe16(uint8_t* p, uint16_t v) {
    p[0] = static_cast<uint8_t>(v & 0xFFu);
    p[1] = static_cast<uint8_t>((v >> 8) & 0xFFu);
}

inline void writeLe32(uint8_t* p, uint32_t v) {
    p[0] = static_cast<uint8_t>(v & 0xFFu);
    p[1] = static_cast<uint8_t>((v >> 8) & 0xFFu);
    p[2] = static_cast<uint8_t>((v >> 16) & 0xFFu);
    p[3] = static_cast<uint8_t>((v >> 24) & 0xFFu);
}

}  // namespace

Uac2Driver::Uac2Driver(std::shared_ptr<UsbTransportInterface> transport)
    : transport_(std::move(transport)) {}

Uac2Driver::~Uac2Driver() {
    shutdown();
}

void Uac2Driver::padInt16ToInt32(const uint8_t* src, uint8_t* dst, size_t num_samples) {
    const auto* in16 = reinterpret_cast<const int16_t*>(src);
    auto* out32 = reinterpret_cast<int32_t*>(dst);
    for (size_t i = 0; i < num_samples; ++i) {
        out32[i] = static_cast<int32_t>(in16[i]) << 16;
    }
}

void Uac2Driver::padInt24ToInt32(const uint8_t* src, uint8_t* dst, size_t num_samples) {
    auto* out32 = reinterpret_cast<int32_t*>(dst);
    for (size_t i = 0; i < num_samples; ++i) {
        uint32_t raw = static_cast<uint32_t>(src[i * 3]) |
                       (static_cast<uint32_t>(src[i * 3 + 1]) << 8) |
                       (static_cast<uint32_t>(src[i * 3 + 2]) << 16);
        if (raw & 0x00800000u) {
            raw |= 0xFF000000u;
        }
        out32[i] = static_cast<int32_t>(raw << 8);
    }
}

void Uac2Driver::padInt16ToInt24(const uint8_t* src, uint8_t* dst, size_t num_samples) {
    for (size_t i = 0; i < num_samples; ++i) {
        dst[i * 3] = 0x00u;
        dst[i * 3 + 1] = src[i * 2];
        dst[i * 3 + 2] = src[i * 2 + 1];
    }
}

bool Uac2Driver::initialize() {
    std::lock_guard<std::mutex> lock(control_mutex_);
    if (!transport_ || !transport_->isValid()) {
        return false;
    }

    std::vector<uint8_t> raw_desc;
    if (transport_->getRawDescriptors(raw_desc) && !raw_desc.empty()) {
        descriptor_ = Uac2DescriptorParser::parse(raw_desc.data(), raw_desc.size());
    }

    if (!descriptor_.isValid()) {
        LARRBI_UAC2_LOGE("initialize: failed to parse valid UAC 2.0 descriptors (uac2=%d cs=0x%02x alts=%zu)",
                         descriptor_.is_uac2 ? 1 : 0,
                         descriptor_.clock_source_id,
                         descriptor_.alt_settings.size());
        return false;
    }

    // Claim AudioControl and AudioStreaming interfaces (detaching snd-usb-audio).
    transport_->claimInterface(descriptor_.audio_control_interface, true);
    if (transport_->claimInterface(descriptor_.audio_streaming_interface, true) < 0) {
        LARRBI_UAC2_LOGE("initialize: failed to claim AudioStreaming interface %u",
                         descriptor_.audio_streaming_interface);
        return false;
    }

    // Reset AudioStreaming interface to zero-bandwidth alt=0.
    transport_->setInterface(descriptor_.audio_streaming_interface, 0u);
    active_alt_setting_.store(0u, std::memory_order_release);

    // Probe UAC 2.0 Feature Unit hardware volume capability if declared.
    const bool vol_ok = probeHardwareVolumeRange();
    hw_vol_supported_.store(vol_ok, std::memory_order_release);

    LARRBI_UAC2_LOGI("initialize: %s cs=0x%02x fu=0x%02x hwVol=%d alts=%zu",
                     transport_->deviceName().c_str(),
                     descriptor_.clock_source_id,
                     descriptor_.feature_unit_id,
                     vol_ok ? 1 : 0,
                     descriptor_.alt_settings.size());

    initialized_.store(true, std::memory_order_release);
    return true;
}

bool Uac2Driver::probeHardwareVolumeRange() {
    if (!descriptor_.has_hardware_volume || descriptor_.feature_unit_id == 0) {
        return false;
    }

    const uint8_t target_ch = descriptor_.has_master_volume ? 0u : 1u;
    UsbControlTransfer req{};
    req.bRequestType = kUsbReqTypeClassInterfaceIn;
    req.bRequest = kUac2ReqRange;
    req.wValue = static_cast<uint16_t>((static_cast<uint16_t>(kUac2FuVolumeControl) << 8) | target_ch);
    req.wIndex = static_cast<uint16_t>(
        (static_cast<uint16_t>(descriptor_.feature_unit_id) << 8) | descriptor_.audio_control_interface);
    req.wLength = 8;
    req.timeout_ms = 500;

    uint8_t range_buf[8]{};
    const int ret = transport_->controlTransfer(req, range_buf);
    if (ret < 8) {
        return false;
    }

    const uint16_t subranges = readLe16(range_buf);
    if (subranges == 0) return false;

    const auto min_db = static_cast<int16_t>(readLe16(range_buf + 2));
    const auto max_db = static_cast<int16_t>(readLe16(range_buf + 4));
    const auto res_db = static_cast<int16_t>(readLe16(range_buf + 6));
    if (max_db <= min_db) return false;

    hw_vol_min_db256_ = min_db;
    hw_vol_max_db256_ = max_db;
    hw_vol_res_db256_ = res_db > 0 ? res_db : 128;

    // Read current hardware volume if available; default to 100% (max_db).
    UsbControlTransfer cur_req = req;
    cur_req.bRequest = kUac2ReqCur;
    cur_req.wLength = 2;
    uint8_t cur_buf[2]{};
    if (transport_->controlTransfer(cur_req, cur_buf) >= 2) {
        const auto cur_db = static_cast<int16_t>(readLe16(cur_buf));
        const double span = static_cast<double>(hw_vol_max_db256_ - hw_vol_min_db256_);
        const double norm = std::clamp(
            static_cast<double>(cur_db - hw_vol_min_db256_) / span, 0.0, 1.0);
        hw_vol_percent_.store(static_cast<uint8_t>(std::lround(norm * 100.0)),
                              std::memory_order_release);
    } else {
        hw_vol_percent_.store(100u, std::memory_order_release);
    }
    return true;
}

bool Uac2Driver::switchClockSourceRate(uint32_t sample_rate) {
    uint8_t rate_bytes[4]{};
    writeLe32(rate_bytes, sample_rate);

    const uint16_t w_index = static_cast<uint16_t>(
        (static_cast<uint16_t>(descriptor_.clock_source_id) << 8) |
        descriptor_.audio_control_interface);

    // 1) SET_CUR on UAC 2.0 Clock Source CS_SAM_FREQ_CONTROL
    UsbControlTransfer set_req{};
    set_req.bRequestType = kUsbReqTypeClassInterfaceOut;
    set_req.bRequest = kUac2ReqCur;
    set_req.wValue = static_cast<uint16_t>(static_cast<uint16_t>(kUac2CsSamFreqControl) << 8);
    set_req.wIndex = w_index;
    set_req.wLength = 4;
    set_req.timeout_ms = 1000;

    if (transport_->controlTransfer(set_req, rate_bytes) < 0) {
        LARRBI_UAC2_LOGE("switchClockSourceRate(%u): SET_CUR failed (cs=0x%02x)",
                         sample_rate, descriptor_.clock_source_id);
        return false;
    }

    // 2) GET_CUR readback verification
    uint8_t readback[4]{};
    UsbControlTransfer get_req = set_req;
    get_req.bRequestType = kUsbReqTypeClassInterfaceIn;
    if (transport_->controlTransfer(get_req, readback) >= 4) {
        const uint32_t confirmed = readLe32(readback);
        if (confirmed != sample_rate) {
            LARRBI_UAC2_LOGW("switchClockSourceRate: requested %u Hz, GET_CUR returned %u Hz",
                             sample_rate, confirmed);
        }
    }

    // 3) CLOCK_VALID check (CS = 0x02)
    uint8_t valid_byte = 0;
    UsbControlTransfer valid_req = get_req;
    valid_req.wValue = static_cast<uint16_t>(static_cast<uint16_t>(kUac2CsClockValidControl) << 8);
    valid_req.wLength = 1;
    transport_->controlTransfer(valid_req, &valid_byte);

    // 4) PLL lock settling delay (50 ms on real Cayin RU7 hardware; immediate on mock).
    if (!transport_->isMock()) {
        std::this_thread::sleep_for(std::chrono::milliseconds(50));
    }

    return true;
}

double Uac2Driver::probeInitialFeedback(uint8_t ep_feedback) {
    if (ep_feedback == 0) return 0.0;

    std::memset(&feedback_urb_, 0, sizeof(feedback_urb_));
    feedback_buffer_.fill(0u);

    feedback_urb_.type = kUsbUrbTypeIso;
    feedback_urb_.flags = kUsbUrbFlagIsoAsap;
    feedback_urb_.endpoint = ep_feedback;
    feedback_urb_.buffer = feedback_buffer_.data();
    feedback_urb_.buffer_length = 4;
    feedback_urb_.number_of_packets = 1;
    feedback_urb_.iso_frame_desc[0].length = 4;

    if (transport_->submitUrb(&feedback_urb_) < 0) {
        return 0.0;
    }

    UsbUrb* done = nullptr;
    for (int attempt = 0; attempt < 25; ++attempt) {
        const auto res = transport_->reapUrb(&done, true);
        if (res == UsbReapResult::kOk && done == &feedback_urb_) {
            if (feedback_urb_.iso_frame_desc[0].actual_length >= 4) {
                const uint32_t raw = readLe32(feedback_buffer_.data());
                return static_cast<double>(raw) / 65536.0;
            }
            return 0.0;
        }
        std::this_thread::sleep_for(std::chrono::microseconds(250));
    }

    transport_->discardUrb(&feedback_urb_);
    transport_->reapUrb(&done, true);
    return 0.0;
}

bool Uac2Driver::submitFeedbackUrb() {
    if (current_alt_.ep_feedback_address == 0 || feedback_in_flight_) {
        return false;
    }
    std::memset(&feedback_urb_, 0, sizeof(feedback_urb_));
    feedback_urb_.type = kUsbUrbTypeIso;
    feedback_urb_.flags = kUsbUrbFlagIsoAsap;
    feedback_urb_.endpoint = current_alt_.ep_feedback_address;
    feedback_urb_.buffer = feedback_buffer_.data();
    feedback_urb_.buffer_length = 4;
    feedback_urb_.number_of_packets = 1;
    feedback_urb_.iso_frame_desc[0].length = 4;

    if (transport_->submitUrb(&feedback_urb_) < 0) {
        return false;
    }
    feedback_in_flight_ = true;
    return true;
}

void Uac2Driver::handleFeedbackCompletion() {
    feedback_in_flight_ = false;
    if (feedback_urb_.iso_frame_desc[0].actual_length >= 4) {
        const uint32_t raw = readLe32(feedback_buffer_.data());
        const double fpmf = static_cast<double>(raw) / 65536.0;
        const double nominal =
            static_cast<double>(active_sample_rate_.load(std::memory_order_relaxed)) / 8000.0;
        if (nominal > 0.0 && fpmf > nominal * 0.99 && fpmf < nominal * 1.01) {
            calibrated_fpmf_ = fpmf;
            feedback_hz_.store(fpmf * 8000.0, std::memory_order_release);
        }
    }
    if (!stop_requested_.load(std::memory_order_acquire)) {
        submitFeedbackUrb();
    }
}

int Uac2Driver::submitRingUrb(const int* pkt_sizes, int num_packets, int total_bytes) {
    AudioUrbSlot& slot = urb_ring_[static_cast<size_t>(submit_idx_)];
    UsbUrb& u = slot.urb;
    std::memset(&u, 0, sizeof(u));

    u.type = kUsbUrbTypeIso;
    u.flags = kUsbUrbFlagIsoAsap;  // Bug 2 fix: mandatory ISO_ASAP
    u.endpoint = current_alt_.ep_out_address;
    u.buffer = slot.buffer.data();
    u.buffer_length = total_bytes;
    u.number_of_packets = num_packets;
    for (int p = 0; p < num_packets; ++p) {
        u.iso_frame_desc[p].length = static_cast<uint32_t>(pkt_sizes[p]);
    }

    const int ret = transport_->submitUrb(&u);
    if (ret < 0) {
        return ret;
    }

    submit_idx_ = (submit_idx_ + 1) % kNumAudioUrbs;
    ++urbs_in_flight_;
    urbs_in_flight_atomic_.store(static_cast<uint32_t>(urbs_in_flight_), std::memory_order_release);
    return 0;
}

int Uac2Driver::reapOldestAudioUrb(int timeout_ms) {
    const int iterations = std::max(1, timeout_ms * 8);
    for (int i = 0; i < iterations; ++i) {
        UsbUrb* completed = nullptr;
        const auto res = transport_->reapUrb(&completed, true);
        if (res == UsbReapResult::kOk && completed != nullptr) {
            if (completed == &feedback_urb_) {
                handleFeedbackCompletion();
                continue;
            }
            reap_idx_ = (reap_idx_ + 1) % kNumAudioUrbs;
            if (urbs_in_flight_ > 0) --urbs_in_flight_;
            urbs_in_flight_atomic_.store(static_cast<uint32_t>(urbs_in_flight_),
                                         std::memory_order_release);
            return 0;
        }
        if (res == UsbReapResult::kError) {
            return -1;
        }
        std::this_thread::sleep_for(std::chrono::microseconds(125));
    }
    return -2;
}

int Uac2Driver::drainAllUrbs() {
    int drained = 0;

    // 1) Discard feedback URB first so it doesn't stall draining.
    if (feedback_in_flight_) {
        transport_->discardUrb(&feedback_urb_);
        for (int i = 0; i < 40; ++i) {
            UsbUrb* c = nullptr;
            if (transport_->reapUrb(&c, true) == UsbReapResult::kOk && c == &feedback_urb_) {
                break;
            }
            std::this_thread::sleep_for(std::chrono::microseconds(100));
        }
        feedback_in_flight_ = false;
    }

    // 2) Reap completed audio URBs naturally.
    while (urbs_in_flight_ > 0) {
        if (reapOldestAudioUrb(120) == 0) {
            ++drained;
        } else {
            break;
        }
    }

    // 3) Discard any remaining stuck audio URBs and flush the completion ring.
    if (urbs_in_flight_ > 0) {
        const int remaining = urbs_in_flight_;
        for (int i = 0; i < remaining; ++i) {
            const int idx = (reap_idx_ + i) % kNumAudioUrbs;
            transport_->discardUrb(&urb_ring_[static_cast<size_t>(idx)].urb);
        }
        int reaped = 0;
        for (int attempt = 0; attempt < 200 && reaped < remaining; ++attempt) {
            UsbUrb* c = nullptr;
            const auto res = transport_->reapUrb(&c, true);
            if (res == UsbReapResult::kOk && c != nullptr) {
                ++reaped;
            } else if (res == UsbReapResult::kError) {
                break;
            } else {
                std::this_thread::sleep_for(std::chrono::milliseconds(1));
            }
        }
        drained += reaped;
    }

    // 4) Drain any residual stale completions.
    for (int i = 0; i < 8; ++i) {
        UsbUrb* c = nullptr;
        if (transport_->reapUrb(&c, true) != UsbReapResult::kOk || c == nullptr) {
            break;
        }
        ++drained;
    }

    urbs_in_flight_ = 0;
    submit_idx_ = 0;
    reap_idx_ = 0;
    urbs_in_flight_atomic_.store(0u, std::memory_order_release);
    return drained;
}

bool Uac2Driver::configureAndStart(
    uint32_t sample_rate,
    uint32_t input_bit_depth,
    uint32_t channels,
    LockFreePcmRing* pcm_ring) {
    if (sample_rate < 8000u || sample_rate > 768000u) return false;
    if (channels == 0 || channels > 2) return false;
    if (input_bit_depth != 16u && input_bit_depth != 24u && input_bit_depth != 32u) return false;

    stopStream();

    std::lock_guard<std::mutex> lock(control_mutex_);
    if (!initialized_.load(std::memory_order_acquire) || !transport_ || !transport_->isValid()) {
        return false;
    }

    const Uac2AltSetting* selected = descriptor_.selectAltSettingForBitDepth(input_bit_depth);
    if (!selected) {
        LARRBI_UAC2_LOGE("configureAndStart: no suitable PCM alt setting for %u-bit", input_bit_depth);
        return false;
    }

    // Protocol-matched sample rate switch sequence:
    // Step 1: Reset streaming interface to alt=0 (zero-bandwidth).
    transport_->setInterface(descriptor_.audio_streaming_interface, 0u);
    active_alt_setting_.store(0u, std::memory_order_release);

    // Step 2: Clock Source SET_CUR + GET_CUR + CLOCK_VALID + PLL settle.
    if (!switchClockSourceRate(sample_rate)) {
        return false;
    }

    // Step 3: Activate chosen streaming alt setting (Java setInterface on Android for ISO BW).
    if (transport_->setInterface(selected->interface_number, selected->alternate_setting) < 0) {
        LARRBI_UAC2_LOGE("configureAndStart: setInterface(%u, %u) failed",
                         selected->interface_number, selected->alternate_setting);
        return false;
    }

    current_alt_ = *selected;
    input_bit_depth_ = input_bit_depth;
    channels_ = channels;
    bytes_per_sample_ = current_alt_.subslot_size;
    bytes_per_frame_ = bytes_per_sample_ * channels_;
    pcm_ring_ = pcm_ring;

    frame_accumulator_ = 0.0;
    residual_bytes_ = 0;
    submit_idx_ = 0;
    reap_idx_ = 0;
    urbs_in_flight_ = 0;
    urbs_in_flight_atomic_.store(0u, std::memory_order_release);
    frames_delivered_.store(0u, std::memory_order_release);
    short_urb_count_.store(0u, std::memory_order_release);

    active_sample_rate_.store(sample_rate, std::memory_order_release);
    active_bit_depth_.store(current_alt_.bit_resolution, std::memory_order_release);
    active_alt_setting_.store(current_alt_.alternate_setting, std::memory_order_release);

    // Step 4: Async feedback sync & initial clock calibration.
    const double nominal_fpmf = static_cast<double>(sample_rate) / 8000.0;
    calibrated_fpmf_ = nominal_fpmf;
    if (current_alt_.ep_feedback_address != 0) {
        const double fb = probeInitialFeedback(current_alt_.ep_feedback_address);
        if (fb > nominal_fpmf * 0.99 && fb < nominal_fpmf * 1.01) {
            calibrated_fpmf_ = fb;
        }
        feedback_hz_.store(calibrated_fpmf_ * 8000.0, std::memory_order_release);
        submitFeedbackUrb();
    } else {
        feedback_hz_.store(static_cast<double>(sample_rate), std::memory_order_release);
    }

    // If pcm_ring is provided, spawn the 80-URB consumer packetizer thread.
    if (pcm_ring_ != nullptr) {
        stop_requested_.store(false, std::memory_order_release);
        flush_requested_.store(false, std::memory_order_release);
        streaming_.store(true, std::memory_order_release);
        consumer_thread_ = std::thread(&Uac2Driver::consumerThreadMain, this);
    }

    LARRBI_UAC2_LOGI("configureAndStart: rate=%uHz inBits=%u outBits=%u alt=%u epOut=0x%02x epFb=0x%02x fpmf=%.4f",
                     sample_rate, input_bit_depth, current_alt_.bit_resolution,
                     current_alt_.alternate_setting, current_alt_.ep_out_address,
                     current_alt_.ep_feedback_address, calibrated_fpmf_);
    return true;
}

void Uac2Driver::submitPcmBytesToUrbs(const uint8_t* pcm_data, size_t total_bytes) {
    if (!pcm_data || total_bytes == 0 || bytes_per_frame_ == 0) return;

    std::vector<uint8_t> merged;
    const uint8_t* data = pcm_data;
    size_t data_len = total_bytes;

    if (residual_bytes_ > 0) {
        merged.resize(residual_bytes_ + total_bytes);
        std::memcpy(merged.data(), residual_buffer_.data(), residual_bytes_);
        std::memcpy(merged.data() + residual_bytes_, pcm_data, total_bytes);
        data = merged.data();
        data_len = merged.size();
        residual_bytes_ = 0;
    }

    size_t offset = 0;
    while (offset < data_len && !stop_requested_.load(std::memory_order_acquire)) {
        int pkt_sizes[kPacketsPerUrb]{};
        int num_packets = 0;
        int urb_bytes = 0;
        const double saved_accumulator = frame_accumulator_;
        const double fpmf = calibrated_fpmf_;

        for (int p = 0; p < kPacketsPerUrb; ++p) {
            const size_t remaining = data_len - offset - static_cast<size_t>(urb_bytes);
            if (remaining == 0) break;

            frame_accumulator_ += fpmf;
            const int frames = static_cast<int>(frame_accumulator_);
            frame_accumulator_ -= static_cast<double>(frames);

            int pkt_bytes = frames * static_cast<int>(bytes_per_frame_);
            if (current_alt_.ep_out_max_packet > 0 &&
                pkt_bytes > static_cast<int>(current_alt_.ep_out_max_packet)) {
                pkt_bytes = (static_cast<int>(current_alt_.ep_out_max_packet) /
                             static_cast<int>(bytes_per_frame_)) *
                            static_cast<int>(bytes_per_frame_);
            }

            if (pkt_bytes <= 0 || static_cast<size_t>(pkt_bytes) > remaining) {
                // Never truncate an ISO packet (prevents silence microframe pops).
                break;
            }
            if (static_cast<size_t>(urb_bytes + pkt_bytes) > kUrbBufferSize) {
                break;
            }

            pkt_sizes[p] = pkt_bytes;
            urb_bytes += pkt_bytes;
            ++num_packets;
        }

        // Never submit short URBs (< 8 full packets). Carry leftover into residual_buffer_.
        if (num_packets < kPacketsPerUrb || urb_bytes <= 0) {
            frame_accumulator_ = saved_accumulator;
            const size_t leftover = data_len - offset;
            if (leftover > 0 && leftover <= residual_buffer_.size()) {
                std::memcpy(residual_buffer_.data(), data + offset, leftover);
                residual_bytes_ = leftover;
            }
            break;
        }

        // Maintain 80-URB pipeline depth; reap oldest when full.
        if (urbs_in_flight_ >= kNumAudioUrbs) {
            const int reap_rc = reapOldestAudioUrb(200);
            if (reap_rc < 0) {
                LARRBI_UAC2_LOGE("submitPcmBytesToUrbs: reap failed (%d)", reap_rc);
                stop_requested_.store(true, std::memory_order_release);
                return;
            }
        }

        AudioUrbSlot& slot = urb_ring_[static_cast<size_t>(submit_idx_)];
        std::memcpy(slot.buffer.data(), data + offset, static_cast<size_t>(urb_bytes));

        if (submitRingUrb(pkt_sizes, num_packets, urb_bytes) < 0) {
            LARRBI_UAC2_LOGE("submitPcmBytesToUrbs: submitRingUrb failed");
            stop_requested_.store(true, std::memory_order_release);
            return;
        }

        frames_delivered_.fetch_add(static_cast<uint64_t>(urb_bytes / bytes_per_frame_),
                                    std::memory_order_relaxed);
        offset += static_cast<size_t>(urb_bytes);
    }

    const size_t leftover = data_len - offset;
    if (leftover > 0 && leftover <= residual_buffer_.size() && residual_bytes_ == 0) {
        std::memcpy(residual_buffer_.data(), data + offset, leftover);
        residual_bytes_ = leftover;
    }
}

void Uac2Driver::consumerThreadMain() {
    std::vector<uint8_t> raw_chunk(16384);
    std::vector<uint8_t> matched_chunk(32768);
    bool received_any_audio = false;

    while (!stop_requested_.load(std::memory_order_acquire)) {
        if (flush_requested_.exchange(false, std::memory_order_acq_rel)) {
            frame_accumulator_ = 0.0;
            residual_bytes_ = 0;
            if (pcm_ring_) pcm_ring_->clear();
        }

        if (!pcm_ring_) {
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
            continue;
        }

        const uint32_t in_bps = input_bit_depth_ / 8u;
        const uint32_t in_frame_bytes = in_bps * channels_;
        const size_t avail = pcm_ring_->availableRead();
        const size_t aligned_avail = (avail / in_frame_bytes) * in_frame_bytes;

        if (aligned_avail == 0) {
            // Drain any completed URBs so feedback keeps updating cleanly.
            if (urbs_in_flight_ > 0) {
                UsbUrb* c = nullptr;
                while (transport_->reapUrb(&c, true) == UsbReapResult::kOk && c != nullptr) {
                    if (c == &feedback_urb_) {
                        handleFeedbackCompletion();
                    } else {
                        reap_idx_ = (reap_idx_ + 1) % kNumAudioUrbs;
                        if (urbs_in_flight_ > 0) --urbs_in_flight_;
                        urbs_in_flight_atomic_.store(static_cast<uint32_t>(urbs_in_flight_),
                                                     std::memory_order_release);
                    }
                }
            }
            if (received_any_audio && urbs_in_flight_ == 0) {
                pcm_ring_->recordUnderrun();
                received_any_audio = false;
            }
            std::this_thread::sleep_for(std::chrono::microseconds(500));
            continue;
        }

        const size_t to_read = std::min(aligned_avail, raw_chunk.size());
        const size_t got = pcm_ring_->read(raw_chunk.data(), to_read);
        if (got == 0) continue;

        received_any_audio = true;
        const size_t num_samples = got / in_bps;

        // Lossless integer-only bit-depth matching (zero floating-point math).
        const uint8_t* tx_ptr = raw_chunk.data();
        size_t tx_bytes = got;
        if (input_bit_depth_ != current_alt_.bit_resolution) {
            tx_bytes = num_samples * bytes_per_sample_;
            if (matched_chunk.size() < tx_bytes) {
                matched_chunk.resize(tx_bytes);
            }
            if (input_bit_depth_ == 16u && current_alt_.bit_resolution == 32u) {
                padInt16ToInt32(raw_chunk.data(), matched_chunk.data(), num_samples);
            } else if (input_bit_depth_ == 24u && current_alt_.bit_resolution == 32u) {
                padInt24ToInt32(raw_chunk.data(), matched_chunk.data(), num_samples);
            } else if (input_bit_depth_ == 16u && current_alt_.bit_resolution == 24u) {
                padInt16ToInt24(raw_chunk.data(), matched_chunk.data(), num_samples);
            } else {
                continue;
            }
            tx_ptr = matched_chunk.data();
        }

        submitPcmBytesToUrbs(tx_ptr, tx_bytes);
    }

    drainAllUrbs();
    streaming_.store(false, std::memory_order_release);
}

void Uac2Driver::flush() {
    flush_requested_.store(true, std::memory_order_release);
}

void Uac2Driver::stopStream() {
    stop_requested_.store(true, std::memory_order_release);
    if (consumer_thread_.joinable()) {
        consumer_thread_.join();
    }
    std::lock_guard<std::mutex> lock(control_mutex_);
    if (urbs_in_flight_ > 0 || feedback_in_flight_) {
        drainAllUrbs();
    }
    if (transport_ && transport_->isValid() && initialized_.load(std::memory_order_acquire)) {
        transport_->setInterface(descriptor_.audio_streaming_interface, 0u);
        active_alt_setting_.store(0u, std::memory_order_release);
    }
    streaming_.store(false, std::memory_order_release);
}

bool Uac2Driver::setHardwareVolumePercent(uint8_t percent) {
    std::lock_guard<std::mutex> lock(control_mutex_);
    if (!initialized_.load(std::memory_order_acquire) || !transport_ || !transport_->isValid()) {
        return false;
    }
    if (!hw_vol_supported_.load(std::memory_order_acquire) ||
        hw_vol_bypassed_.load(std::memory_order_acquire)) {
        return false;
    }

    const uint8_t clamped = percent > 100u ? 100u : percent;
    const uint16_t w_index = static_cast<uint16_t>(
        (static_cast<uint16_t>(descriptor_.feature_unit_id) << 8) |
        descriptor_.audio_control_interface);

    // Handle hardware mute at 0% if supported by Feature Unit.
    if (descriptor_.has_hardware_mute) {
        uint8_t mute_val = (clamped == 0u) ? 1u : 0u;
        UsbControlTransfer mute_req{};
        mute_req.bRequestType = kUsbReqTypeClassInterfaceOut;
        mute_req.bRequest = kUac2ReqCur;
        mute_req.wValue = static_cast<uint16_t>(static_cast<uint16_t>(kUac2FuMuteControl) << 8);
        mute_req.wIndex = w_index;
        mute_req.wLength = 1;
        mute_req.timeout_ms = 500;
        transport_->controlTransfer(mute_req, &mute_val);
    }

    const double span = static_cast<double>(hw_vol_max_db256_ - hw_vol_min_db256_);
    const int32_t raw_db = hw_vol_min_db256_ +
                           static_cast<int32_t>(std::lround(span * (static_cast<double>(clamped) / 100.0)));
    const int16_t target_db = static_cast<int16_t>(
        std::clamp<int32_t>(raw_db, hw_vol_min_db256_, hw_vol_max_db256_));

    uint8_t vol_bytes[2]{};
    writeLe16(vol_bytes, static_cast<uint16_t>(target_db));

    auto writeChannelVol = [&](uint8_t ch) -> bool {
        UsbControlTransfer req{};
        req.bRequestType = kUsbReqTypeClassInterfaceOut;
        req.bRequest = kUac2ReqCur;
        req.wValue = static_cast<uint16_t>((static_cast<uint16_t>(kUac2FuVolumeControl) << 8) | ch);
        req.wIndex = w_index;
        req.wLength = 2;
        req.timeout_ms = 500;
        return transport_->controlTransfer(req, vol_bytes) >= 0;
    };

    bool ok = false;
    if (descriptor_.has_master_volume) {
        ok = writeChannelVol(0u);
    }
    if (descriptor_.channel_volume_mask != 0u) {
        bool ch_ok = true;
        for (uint8_t ch = 0; ch < 8; ++ch) {
            if ((descriptor_.channel_volume_mask & (1u << ch)) != 0u) {
                ch_ok = writeChannelVol(static_cast<uint8_t>(ch + 1u)) && ch_ok;
            }
        }
        ok = ok || ch_ok;
    }

    if (ok) {
        hw_vol_percent_.store(clamped, std::memory_order_release);
    }
    return ok;
}

void Uac2Driver::setHardwareVolumeBypass(bool bypass) {
    hw_vol_bypassed_.store(bypass, std::memory_order_release);
    if (bypass && hw_vol_supported_.load(std::memory_order_acquire)) {
        // Restore unity 0.0 dB (100%) on the DAC when bypassing hardware volume.
        std::lock_guard<std::mutex> lock(control_mutex_);
        if (initialized_.load(std::memory_order_acquire) && transport_ && transport_->isValid()) {
            uint8_t zero_db[2]{};
            writeLe16(zero_db, static_cast<uint16_t>(hw_vol_max_db256_));
            const uint16_t w_index = static_cast<uint16_t>(
                (static_cast<uint16_t>(descriptor_.feature_unit_id) << 8) |
                descriptor_.audio_control_interface);
            UsbControlTransfer req{};
            req.bRequestType = kUsbReqTypeClassInterfaceOut;
            req.bRequest = kUac2ReqCur;
            req.wValue = static_cast<uint16_t>(static_cast<uint16_t>(kUac2FuVolumeControl) << 8);
            req.wIndex = w_index;
            req.wLength = 2;
            req.timeout_ms = 500;
            transport_->controlTransfer(req, zero_db);
            hw_vol_percent_.store(100u, std::memory_order_release);
        }
    }
}

void Uac2Driver::shutdown() {
    stopStream();
    std::lock_guard<std::mutex> lock(control_mutex_);
    if (initialized_.exchange(false, std::memory_order_acq_rel) && transport_ && transport_->isValid()) {
        transport_->releaseInterface(descriptor_.audio_streaming_interface);
        transport_->releaseInterface(descriptor_.audio_control_interface);
    }
}

}  // namespace skift::audio
