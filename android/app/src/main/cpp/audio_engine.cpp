#include "audio_engine.h"

#include "linux_usbdevfs_transport.h"
#include "lock_free_pcm_ring.h"
#include "uac2_descriptor.h"
#include "uac2_driver.h"

#include <algorithm>
#include <atomic>
#include <cstddef>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#if defined(__ANDROID__)
#include <android/log.h>
#include <jni.h>
#define LARRBI_AE_LOGI(...) __android_log_print(ANDROID_LOG_INFO, "SkiftAudioEngine", __VA_ARGS__)
#define LARRBI_AE_LOGW(...) __android_log_print(ANDROID_LOG_WARN, "SkiftAudioEngine", __VA_ARGS__)
#define LARRBI_AE_LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "SkiftAudioEngine", __VA_ARGS__)
#else
#define LARRBI_AE_LOGI(...) ((void)0)
#define LARRBI_AE_LOGW(...) ((void)0)
#define LARRBI_AE_LOGE(...) ((void)0)
#endif

// Verify deterministic ABI layout shared with Dart FFI (`lib/core/audio/audio_engine_ffi_io.dart`).
static_assert(offsetof(AudioEngineTelemetry, output_mode) == 0, "ABI offset mismatch");
static_assert(offsetof(AudioEngineTelemetry, underrun_count) == 32, "ABI offset mismatch");
static_assert(offsetof(AudioEngineTelemetry, frames_delivered) == 40, "ABI offset mismatch");
static_assert(offsetof(AudioEngineTelemetry, feedback_hz) == 48, "ABI offset mismatch");
static_assert(offsetof(AudioEngineTelemetry, short_urb_count) == 56, "ABI offset mismatch");
static_assert(offsetof(AudioEngineTelemetry, is_bit_perfect_active) == 60, "ABI offset mismatch");
static_assert(offsetof(AudioEngineTelemetry, device_name) == 68, "ABI offset mismatch");
static_assert(offsetof(AudioEngineTelemetry, codec_name) == 132, "ABI offset mismatch");
static_assert(sizeof(AudioEngineTelemetry) == 168, "ABI size mismatch");

namespace {

using skift::audio::LinuxUsbDevFsTransport;
using skift::audio::LockFreePcmRing;
using skift::audio::Uac2Driver;

constexpr int32_t kEngineVersion = 2;
constexpr int32_t kInvalidFd = -1;

void copyCString(char* dst, size_t dst_size, const std::string& src) {
    if (!dst || dst_size == 0) return;
    const size_t n = std::min(src.size(), dst_size - 1u);
    if (n > 0) {
        std::memcpy(dst, src.data(), n);
    }
    dst[n] = '\0';
}

uint32_t clampToSupportedUac2Rate(uint32_t requested_hz) {
    switch (requested_hz) {
        case 44100u:
        case 48000u:
        case 88200u:
        case 96000u:
        case 176400u:
        case 192000u:
        case 352800u:
        case 384000u:
            return requested_hz;
        default:
            break;
    }
    if (requested_hz == 0u) return 48000u;
    if (requested_hz <= 44100u) return 44100u;
    if (requested_hz <= 48000u) return 48000u;
    if (requested_hz <= 88200u) return 88200u;
    if (requested_hz <= 96000u) return 96000u;
    if (requested_hz <= 176400u) return 176400u;
    if (requested_hz <= 192000u) return 192000u;
    if (requested_hz <= 352800u) return 352800u;
    return 384000u;
}

uint32_t sanitizeBitDepth(uint32_t bits) {
    if (bits == 16u || bits == 24u || bits == 32u) return bits;
    if (bits > 24u) return 32u;
    if (bits > 16u) return 24u;
    return 16u;
}

#if defined(__ANDROID__)
JavaVM* g_java_vm = nullptr;
std::mutex g_jni_callback_mutex;
jobject g_alt_callback_global_ref = nullptr;
jmethodID g_alt_callback_method = nullptr;

bool invokeJavaSetAltSetting(uint32_t interface_num, uint32_t alt_setting) {
    std::lock_guard<std::mutex> lock(g_jni_callback_mutex);
    if (!g_java_vm || !g_alt_callback_global_ref || !g_alt_callback_method) {
        return false;
    }

    JNIEnv* env = nullptr;
    bool attached = false;
    const jint env_status = g_java_vm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6);
    if (env_status == JNI_EDETACHED) {
        if (g_java_vm->AttachCurrentThread(&env, nullptr) != JNI_OK || !env) {
            return false;
        }
        attached = true;
    } else if (env_status != JNI_OK || !env) {
        return false;
    }

    const jboolean result = env->CallBooleanMethod(
        g_alt_callback_global_ref,
        g_alt_callback_method,
        static_cast<jint>(interface_num),
        static_cast<jint>(alt_setting));

    if (env->ExceptionCheck()) {
        env->ExceptionClear();
        if (attached) g_java_vm->DetachCurrentThread();
        return false;
    }

    if (attached) {
        g_java_vm->DetachCurrentThread();
    }
    return result == JNI_TRUE;
}
#endif

/// Central thread-safe coordinator owning the lock-free integer PCM ring buffer,
/// active UAC 2.0 driver (`LinuxUsbDevFsTransport`), and live telemetry state.
class AudioEngineState {
public:
    static AudioEngineState& instance() {
        static AudioEngineState engine;
        return engine;
    }

    int32_t init() {
        bool expected = false;
        if (initialized_.compare_exchange_strong(expected, true, std::memory_order_acq_rel)) {
            LARRBI_AE_LOGI("Audio engine initialized (v%d)", kEngineVersion);
        }
        return 0;
    }

    void shutdown() {
        std::lock_guard<std::mutex> lock(mutex_);
        teardownDriverLocked();
        usb_fd_.store(kInvalidFd, std::memory_order_release);
        usb_connected_ = false;
        usb_product_name_.clear();
        usb_raw_descriptors_.clear();
        output_mode_.store(AUDIO_OUTPUT_MODE_STANDARD, std::memory_order_release);
        pcm_ring_.clear();
        pcm_ring_.resetUnderrunCount();
        initialized_.store(false, std::memory_order_release);
        LARRBI_AE_LOGI("Audio engine shut down");
    }

    int32_t attachUsbDevice(
        int32_t fd,
        const std::string& product_name,
        const std::vector<uint8_t>& raw_descriptors) {
        if (fd < 0) {
            LARRBI_AE_LOGW("Rejected invalid USB fd: %d", fd);
            return -1;
        }

        std::lock_guard<std::mutex> lock(mutex_);
        init();
        teardownDriverLocked();

        usb_fd_.store(fd, std::memory_order_release);
        usb_connected_ = true;
        usb_product_name_ = product_name.empty() ? "USB Audio DAC" : product_name;
        usb_raw_descriptors_ = raw_descriptors;

        LinuxUsbDevFsTransport::AltSettingCallback cb = nullptr;
#if defined(__ANDROID__)
        cb = [](uint32_t iface, uint32_t alt) {
            return invokeJavaSetAltSetting(iface, alt);
        };
#endif

        auto transport = std::make_shared<LinuxUsbDevFsTransport>(
            fd, usb_product_name_, usb_raw_descriptors_, std::move(cb));
        auto driver = std::make_unique<Uac2Driver>(transport);

        if (driver->initialize()) {
            driver->setHardwareVolumeBypass(hw_vol_bypass_.load(std::memory_order_acquire));
            driver_ = std::move(driver);
            output_mode_.store(AUDIO_OUTPUT_MODE_USB_DIRECT, std::memory_order_release);

            // Auto-configure stream if we already know a source format.
            const uint32_t rate = clampToSupportedUac2Rate(source_sample_rate_);
            const uint32_t bits = sanitizeBitDepth(source_bit_depth_);
            const uint32_t ch = (source_channels_ == 1u || source_channels_ == 2u) ? source_channels_ : 2u;
            pcm_ring_.clear();
            pcm_ring_.resetUnderrunCount();
            driver_->configureAndStart(rate, bits, ch, &pcm_ring_);
            LARRBI_AE_LOGI("USB Direct DAC attached: %s (fd=%d, cs=0x%02x)",
                           usb_product_name_.c_str(), fd, driver_->descriptor().clock_source_id);
        } else {
            // Keep fd recorded even if raw descriptors weren't supplied yet.
            output_mode_.store(AUDIO_OUTPUT_MODE_USB_DIRECT, std::memory_order_release);
            LARRBI_AE_LOGW("USB DAC fd=%d attached without parsed UAC2 descriptors (%s)",
                           fd, usb_product_name_.c_str());
        }

        return 0;
    }

    void detachUsbDevice() {
        std::lock_guard<std::mutex> lock(mutex_);
        const int32_t prev_fd = usb_fd_.exchange(kInvalidFd, std::memory_order_acq_rel);
        usb_connected_ = false;
        usb_product_name_.clear();
        usb_raw_descriptors_.clear();

        if (output_mode_.load(std::memory_order_acquire) == AUDIO_OUTPUT_MODE_USB_DIRECT) {
            teardownDriverLocked();
        }
        output_mode_.store(AUDIO_OUTPUT_MODE_STANDARD, std::memory_order_release);

        if (prev_fd >= 0) {
            LARRBI_AE_LOGI("Detached USB DAC fd=%d", prev_fd);
        }
    }

    int32_t getUsbFd() const {
        return usb_fd_.load(std::memory_order_acquire);
    }

    void setBitPerfectEnabled(bool enabled) {
        bit_perfect_enabled_.store(enabled, std::memory_order_release);
        LARRBI_AE_LOGI("Bit-Perfect mode: %s", enabled ? "ON" : "OFF");
    }

    bool isBitPerfectEnabled() const {
        return bit_perfect_enabled_.load(std::memory_order_acquire);
    }

    int32_t setHardwareVolume(int32_t percent) {
        std::lock_guard<std::mutex> lock(mutex_);
        if (!driver_ || !driver_->isInitialized()) return -1;
        const int32_t clamped = std::clamp(percent, 0, 100);
        return driver_->setHardwareVolumePercent(static_cast<uint8_t>(clamped)) ? 0 : -1;
    }

    void setHardwareVolumeBypass(bool bypass) {
        hw_vol_bypass_.store(bypass, std::memory_order_release);
        std::lock_guard<std::mutex> lock(mutex_);
        if (driver_ && driver_->isInitialized()) {
            driver_->setHardwareVolumeBypass(bypass);
        }
    }

    void setSourceMetadata(
        const char* codec_name,
        uint32_t sample_rate,
        uint32_t bit_depth,
        uint32_t channels,
        uint32_t bitrate_kbps) {
        std::lock_guard<std::mutex> lock(mutex_);
        if (codec_name && codec_name[0] != '\0') {
            source_codec_name_ = codec_name;
        }
        if (sample_rate > 0u) source_sample_rate_ = sample_rate;
        if (bit_depth > 0u) source_bit_depth_ = bit_depth;
        if (channels > 0u) source_channels_ = channels;
        source_bitrate_kbps_ = bitrate_kbps;
    }

    int32_t configureStream(uint32_t sample_rate, uint32_t bit_depth, uint32_t channels) {
        std::lock_guard<std::mutex> lock(mutex_);
        if (sample_rate > 0u) source_sample_rate_ = sample_rate;
        if (bit_depth > 0u) source_bit_depth_ = bit_depth;
        if (channels > 0u) source_channels_ = channels;

        if (!driver_ || !driver_->isInitialized()) {
            return -1;
        }

        const uint32_t target_rate = clampToSupportedUac2Rate(sample_rate);
        const uint32_t target_bits = sanitizeBitDepth(bit_depth);
        const uint32_t target_ch = (channels == 1u || channels == 2u) ? channels : 2u;

        // Avoid redundant hardware PLL relock if already configured identically and streaming.
        if (driver_->isStreaming() &&
            driver_->outputSampleRate() == target_rate &&
            driver_->outputBitDepth() == target_bits &&
            active_input_bit_depth_.load(std::memory_order_acquire) == target_bits) {
            return 0;
        }

        pcm_ring_.clear();
        pcm_ring_.resetUnderrunCount();
        active_input_bit_depth_.store(target_bits, std::memory_order_release);

        return driver_->configureAndStart(target_rate, target_bits, target_ch, &pcm_ring_) ? 0 : -1;
    }

    int32_t writePcm(const uint8_t* pcm_bytes, uint32_t byte_count, uint32_t input_bit_depth) {
        if (!pcm_bytes || byte_count == 0u) return 0;
        const int32_t mode = output_mode_.load(std::memory_order_acquire);
        if (mode == AUDIO_OUTPUT_MODE_STANDARD) {
            return 0;
        }

        const uint32_t sanitized_bits = sanitizeBitDepth(input_bit_depth);
        active_input_bit_depth_.store(sanitized_bits, std::memory_order_release);

        // Lock-free push straight into integer PCM ring buffer (zero float math).
        const size_t written = pcm_ring_.write(pcm_bytes, byte_count);
        return static_cast<int32_t>(written);
    }

    void flush() {
        pcm_ring_.clear();
        std::lock_guard<std::mutex> lock(mutex_);
        if (driver_) {
            driver_->flush();
        }
    }

    void stopStream() {
        std::lock_guard<std::mutex> lock(mutex_);
        if (driver_) {
            driver_->stopStream();
        }
        pcm_ring_.clear();
    }

    AudioEngineTelemetry getTelemetry() const {
        AudioEngineTelemetry t{};
        std::lock_guard<std::mutex> lock(mutex_);

        const int32_t mode = output_mode_.load(std::memory_order_acquire);
        const bool bp_enabled = bit_perfect_enabled_.load(std::memory_order_acquire);

        t.output_mode = mode;
        t.source_sample_rate = source_sample_rate_;
        t.source_bit_depth = source_bit_depth_;
        t.source_channels = source_channels_;
        t.bitrate_kbps = source_bitrate_kbps_;
        t.bit_perfect_enabled = bp_enabled ? 1u : 0u;
        t.is_bit_perfect_active =
            (bp_enabled && mode == AUDIO_OUTPUT_MODE_USB_DIRECT) ? 1u : 0u;
        t.underrun_count = pcm_ring_.underrunCount();

        copyCString(t.codec_name, sizeof(t.codec_name), source_codec_name_);

        if (driver_ && driver_->isInitialized()) {
            t.output_sample_rate = driver_->outputSampleRate();
            t.output_bit_depth = driver_->outputBitDepth();
            t.active_urbs_in_flight = driver_->urbsInFlight();
            t.frames_delivered = driver_->framesDelivered();
            t.feedback_hz = driver_->feedbackHz();
            t.short_urb_count = driver_->shortUrbCount();
            t.hardware_volume_supported = driver_->isHardwareVolumeSupported() ? 1u : 0u;
            t.is_hardware_volume = driver_->isHardwareVolumeActive() ? 1u : 0u;
            t.hardware_volume_percent = driver_->hardwareVolumePercent();
            t.clock_source_id = driver_->descriptor().clock_source_id;
            t.active_alt_setting = driver_->activeAltSetting();
            if (driver_->transport()) {
                copyCString(t.device_name, sizeof(t.device_name), driver_->transport()->deviceName());
            }
        } else {
            t.output_sample_rate = (mode == AUDIO_OUTPUT_MODE_STANDARD) ? 48000u : source_sample_rate_;
            t.output_bit_depth = (mode == AUDIO_OUTPUT_MODE_STANDARD) ? 16u : source_bit_depth_;
            t.hardware_volume_percent = 100u;
            if (mode == AUDIO_OUTPUT_MODE_USB_DIRECT && !usb_product_name_.empty()) {
                copyCString(t.device_name, sizeof(t.device_name), usb_product_name_);
            } else {
                copyCString(t.device_name, sizeof(t.device_name), "Standard Audio");
            }
        }

        return t;
    }

    int32_t outputModeFast() const {
        return output_mode_.load(std::memory_order_acquire);
    }

    bool isBitPerfectActiveFast() const {
        const int32_t mode = output_mode_.load(std::memory_order_acquire);
        return bit_perfect_enabled_.load(std::memory_order_acquire) &&
               mode == AUDIO_OUTPUT_MODE_USB_DIRECT;
    }

private:
    void teardownDriverLocked() {
        if (driver_) {
            driver_->shutdown();
            driver_.reset();
        }
    }

    mutable std::mutex mutex_;
    std::atomic<bool> initialized_{false};
    std::atomic<int32_t> usb_fd_{kInvalidFd};
    std::atomic<int32_t> output_mode_{AUDIO_OUTPUT_MODE_STANDARD};
    std::atomic<bool> bit_perfect_enabled_{false};
    std::atomic<bool> hw_vol_bypass_{false};
    std::atomic<uint32_t> active_input_bit_depth_{16u};

    bool usb_connected_ = false;
    std::string usb_product_name_;
    std::vector<uint8_t> usb_raw_descriptors_;

    std::string source_codec_name_ = "AAC-LC";
    uint32_t source_sample_rate_ = 44100u;
    uint32_t source_bit_depth_ = 16u;
    uint32_t source_channels_ = 2u;
    uint32_t source_bitrate_kbps_ = 130u;

    LockFreePcmRing pcm_ring_{LockFreePcmRing::kDefaultCapacityBytes};
    std::unique_ptr<Uac2Driver> driver_;
};

}  // namespace

// =============================================================================
// extern "C" FFI Exports
// =============================================================================

extern "C" {

LARRBI_AE_EXPORT int32_t audio_engine_get_version(void) {
    return kEngineVersion;
}

LARRBI_AE_EXPORT int32_t audio_engine_init(void) {
    return AudioEngineState::instance().init();
}

LARRBI_AE_EXPORT void audio_engine_shutdown(void) {
    AudioEngineState::instance().shutdown();
}

LARRBI_AE_EXPORT int32_t audio_engine_set_usb_fd(int32_t fd) {
    return AudioEngineState::instance().attachUsbDevice(fd, "USB Audio DAC", {});
}

LARRBI_AE_EXPORT int32_t audio_engine_get_usb_fd(void) {
    return AudioEngineState::instance().getUsbFd();
}

LARRBI_AE_EXPORT void audio_engine_clear_usb_fd(void) {
    AudioEngineState::instance().detachUsbDevice();
}

LARRBI_AE_EXPORT int32_t audio_engine_is_usb_ready(void) {
    return AudioEngineState::instance().getUsbFd() >= 0 ? 1 : 0;
}

LARRBI_AE_EXPORT uint32_t audio_engine_get_telemetry_size(void) {
    return static_cast<uint32_t>(sizeof(AudioEngineTelemetry));
}

LARRBI_AE_EXPORT int32_t audio_engine_get_telemetry(AudioEngineTelemetry* out_telemetry) {
    if (!out_telemetry) return -1;
    *out_telemetry = AudioEngineState::instance().getTelemetry();
    return 0;
}

LARRBI_AE_EXPORT void audio_engine_set_bit_perfect_enabled(int32_t enabled) {
    AudioEngineState::instance().setBitPerfectEnabled(enabled != 0);
}

LARRBI_AE_EXPORT int32_t audio_engine_is_bit_perfect_enabled(void) {
    return AudioEngineState::instance().isBitPerfectEnabled() ? 1 : 0;
}

LARRBI_AE_EXPORT int32_t audio_engine_set_hardware_volume(int32_t percent) {
    return AudioEngineState::instance().setHardwareVolume(percent);
}

LARRBI_AE_EXPORT void audio_engine_set_hardware_volume_bypass(int32_t bypass) {
    AudioEngineState::instance().setHardwareVolumeBypass(bypass != 0);
}

LARRBI_AE_EXPORT void audio_engine_set_source_metadata(
    const char* codec_name,
    uint32_t sample_rate,
    uint32_t bit_depth,
    uint32_t channels,
    uint32_t bitrate_kbps) {
    AudioEngineState::instance().setSourceMetadata(
        codec_name, sample_rate, bit_depth, channels, bitrate_kbps);
}

LARRBI_AE_EXPORT int32_t audio_engine_configure_stream(
    uint32_t sample_rate,
    uint32_t bit_depth,
    uint32_t channels) {
    return AudioEngineState::instance().configureStream(sample_rate, bit_depth, channels);
}

LARRBI_AE_EXPORT int32_t audio_engine_write_pcm(
    const uint8_t* pcm_bytes,
    uint32_t byte_count,
    uint32_t input_bit_depth) {
    return AudioEngineState::instance().writePcm(pcm_bytes, byte_count, input_bit_depth);
}

LARRBI_AE_EXPORT void audio_engine_flush(void) {
    AudioEngineState::instance().flush();
}

LARRBI_AE_EXPORT void audio_engine_stop_stream(void) {
    AudioEngineState::instance().stopStream();
}

LARRBI_AE_EXPORT void* audio_engine_alloc(uint32_t size) {
    if (size == 0u || size > 64u * 1024u * 1024u) return nullptr;
    return std::malloc(size);
}

LARRBI_AE_EXPORT void audio_engine_free(void* ptr) {
    std::free(ptr);
}

// =============================================================================
// JNI Bridge: com.skift.app.audio.NativeAudioBridge
// =============================================================================

#if defined(__ANDROID__)

LARRBI_AE_EXPORT jint JNI_OnLoad(JavaVM* vm, void* /*reserved*/) {
    g_java_vm = vm;
    AudioEngineState::instance().init();
    return JNI_VERSION_1_6;
}

LARRBI_AE_EXPORT jint JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeSetUsbDeviceFd(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jint fd) {
    return static_cast<jint>(audio_engine_set_usb_fd(static_cast<int32_t>(fd)));
}

LARRBI_AE_EXPORT void JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeClearUsbDeviceFd(
    JNIEnv* /*env*/,
    jobject /*thiz*/) {
    audio_engine_clear_usb_fd();
}

LARRBI_AE_EXPORT jint JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeGetUsbDeviceFd(
    JNIEnv* /*env*/,
    jobject /*thiz*/) {
    return static_cast<jint>(audio_engine_get_usb_fd());
}

LARRBI_AE_EXPORT jint JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeOnUsbDacConnected(
    JNIEnv* env,
    jobject /*thiz*/,
    jint fd,
    jstring product_name) {
    std::string name = "USB Audio DAC";
    if (product_name != nullptr) {
        const char* chars = env->GetStringUTFChars(product_name, nullptr);
        if (chars != nullptr) {
            name.assign(chars);
            env->ReleaseStringUTFChars(product_name, chars);
        }
    }
    return static_cast<jint>(AudioEngineState::instance().attachUsbDevice(
        static_cast<int32_t>(fd), name, {}));
}

LARRBI_AE_EXPORT jint JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeOnUsbDacConnectedWithDescriptors(
    JNIEnv* env,
    jobject /*thiz*/,
    jint fd,
    jstring product_name,
    jbyteArray raw_descriptors) {
    std::string name = "USB Audio DAC";
    if (product_name != nullptr) {
        const char* chars = env->GetStringUTFChars(product_name, nullptr);
        if (chars != nullptr) {
            name.assign(chars);
            env->ReleaseStringUTFChars(product_name, chars);
        }
    }

    std::vector<uint8_t> descriptors;
    if (raw_descriptors != nullptr) {
        const jsize len = env->GetArrayLength(raw_descriptors);
        if (len > 0 && len <= 65536) {
            descriptors.resize(static_cast<size_t>(len));
            env->GetByteArrayRegion(
                raw_descriptors, 0, len, reinterpret_cast<jbyte*>(descriptors.data()));
        }
    }

    return static_cast<jint>(AudioEngineState::instance().attachUsbDevice(
        static_cast<int32_t>(fd), name, descriptors));
}

LARRBI_AE_EXPORT void JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeOnUsbDacDisconnected(
    JNIEnv* /*env*/,
    jobject /*thiz*/) {
    AudioEngineState::instance().detachUsbDevice();
}

LARRBI_AE_EXPORT void JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeRegisterAltSettingCallback(
    JNIEnv* env,
    jobject /*thiz*/,
    jobject callback_obj) {
    std::lock_guard<std::mutex> lock(g_jni_callback_mutex);
    if (g_alt_callback_global_ref != nullptr) {
        env->DeleteGlobalRef(g_alt_callback_global_ref);
        g_alt_callback_global_ref = nullptr;
        g_alt_callback_method = nullptr;
    }
    if (callback_obj != nullptr) {
        jclass cls = env->GetObjectClass(callback_obj);
        if (cls != nullptr) {
            jmethodID mid = env->GetMethodID(cls, "setAltSettingFromNative", "(II)Z");
            if (mid != nullptr) {
                g_alt_callback_global_ref = env->NewGlobalRef(callback_obj);
                g_alt_callback_method = mid;
            }
            env->DeleteLocalRef(cls);
        }
    }
}

LARRBI_AE_EXPORT jint JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeConfigureStream(
    JNIEnv* /*env*/,
    jobject /*thiz*/,
    jint sample_rate,
    jint bit_depth,
    jint channels) {
    if (sample_rate <= 0 || bit_depth <= 0 || channels <= 0) return -1;
    return static_cast<jint>(audio_engine_configure_stream(
        static_cast<uint32_t>(sample_rate),
        static_cast<uint32_t>(bit_depth),
        static_cast<uint32_t>(channels)));
}

LARRBI_AE_EXPORT jint JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeWritePcmDirect(
    JNIEnv* env,
    jobject /*thiz*/,
    jobject direct_buffer,
    jint offset,
    jint length,
    jint input_bit_depth) {
    if (!direct_buffer || offset < 0 || length <= 0 || input_bit_depth <= 0) return 0;
    auto* base = static_cast<const uint8_t*>(env->GetDirectBufferAddress(direct_buffer));
    const jlong cap = env->GetDirectBufferCapacity(direct_buffer);
    if (!base || cap <= 0 || static_cast<jlong>(offset) + static_cast<jlong>(length) > cap) {
        return -1;
    }
    return static_cast<jint>(audio_engine_write_pcm(
        base + offset,
        static_cast<uint32_t>(length),
        static_cast<uint32_t>(input_bit_depth)));
}

LARRBI_AE_EXPORT jint JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeWritePcmBytes(
    JNIEnv* env,
    jobject /*thiz*/,
    jbyteArray pcm_array,
    jint offset,
    jint length,
    jint input_bit_depth) {
    if (!pcm_array || offset < 0 || length <= 0 || input_bit_depth <= 0) return 0;
    const jsize arr_len = env->GetArrayLength(pcm_array);
    if (offset + length > arr_len) return -1;

    jboolean is_copy = JNI_FALSE;
    jbyte* elems = env->GetByteArrayElements(pcm_array, &is_copy);
    if (!elems) return -1;

    const int32_t written = audio_engine_write_pcm(
        reinterpret_cast<const uint8_t*>(elems) + offset,
        static_cast<uint32_t>(length),
        static_cast<uint32_t>(input_bit_depth));
    env->ReleaseByteArrayElements(pcm_array, elems, JNI_ABORT);
    return static_cast<jint>(written);
}

LARRBI_AE_EXPORT void JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeFlushStream(
    JNIEnv* /*env*/,
    jobject /*thiz*/) {
    audio_engine_flush();
}

LARRBI_AE_EXPORT void JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeStopStream(
    JNIEnv* /*env*/,
    jobject /*thiz*/) {
    audio_engine_stop_stream();
}

LARRBI_AE_EXPORT jboolean JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeIsBitPerfectEnabled(
    JNIEnv* /*env*/,
    jobject /*thiz*/) {
    return AudioEngineState::instance().isBitPerfectEnabled() ? JNI_TRUE : JNI_FALSE;
}

LARRBI_AE_EXPORT jint JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeGetOutputMode(
    JNIEnv* /*env*/,
    jobject /*thiz*/) {
    return static_cast<jint>(AudioEngineState::instance().outputModeFast());
}

LARRBI_AE_EXPORT jboolean JNICALL
Java_com_skift_app_audio_NativeAudioBridge_nativeIsBitPerfectActive(
    JNIEnv* /*env*/,
    jobject /*thiz*/) {
    return AudioEngineState::instance().isBitPerfectActiveFast() ? JNI_TRUE : JNI_FALSE;
}

#endif  // defined(__ANDROID__)

}  // extern "C"
