#ifndef LARRBI_UAC2_DESCRIPTOR_H
#define LARRBI_UAC2_DESCRIPTOR_H

#include <cstddef>
#include <cstdint>
#include <vector>

namespace skift::audio {

/// Parsed UAC 2.0 AudioStreaming alternate setting.
struct Uac2AltSetting {
    uint8_t interface_number = 0;
    uint8_t alternate_setting = 0;
    uint8_t format_type = 0;        // 1 = FORMAT_TYPE_I
    uint32_t bm_formats = 0;        // bit 0 = PCM
    uint8_t channels = 2;
    uint8_t subslot_size = 0;       // 2, 3, or 4 bytes per sample
    uint8_t bit_resolution = 0;     // 16, 24, or 32 bits
    uint8_t ep_out_address = 0;     // e.g., 0x01
    uint16_t ep_out_max_packet = 0; // e.g., 776
    uint8_t ep_out_interval = 1;    // microframes (1 = 125 us)
    uint8_t ep_feedback_address = 0;// e.g., 0x81 (0 if absent)
    uint16_t ep_feedback_max_packet = 0;
    uint8_t ep_feedback_interval = 4;

    bool isPcmType1() const {
        return alternate_setting > 0 &&
               format_type == 1u &&
               (bm_formats & 0x01u) != 0u &&
               bit_resolution > 0u &&
               subslot_size > 0u &&
               ep_out_address != 0u;
    }
};

/// Parsed UAC 2.0 AudioControl + AudioStreaming topology extracted from raw USB
/// descriptors (eliminates Bug 1: ghost clock-source entity ID guessing).
struct Uac2DeviceDescriptor {
    uint16_t vendor_id = 0;
    uint16_t product_id = 0;
    uint16_t bcd_device = 0;

    bool is_uac2 = false;
    uint8_t audio_control_interface = 0;
    uint8_t audio_streaming_interface = 1;

    uint8_t clock_source_id = 0;       // 0 = unset/not found
    uint8_t clock_attributes = 0;
    uint8_t clock_controls = 0;

    uint8_t feature_unit_id = 0;       // 0 = unset/not found
    uint8_t feature_unit_source_id = 0;
    bool has_hardware_volume = false;
    bool has_hardware_mute = false;
    bool has_master_volume = false;
    uint8_t channel_volume_mask = 0;   // bit 0 = ch1 (L), bit 1 = ch2 (R)

    std::vector<Uac2AltSetting> alt_settings;

    bool isValid() const {
        return is_uac2 && clock_source_id != 0 && !alt_settings.empty();
    }

    /// Selects the best PCM Type I alt setting for `target_bit_depth`:
    /// 1) Exact match (e.g., 16->Alt 1, 24->Alt 2, 32->Alt 3)
    /// 2) Next higher bit depth (lossless zero-pad shift)
    /// 3) Highest available PCM bit depth
    const Uac2AltSetting* selectAltSettingForBitDepth(uint32_t target_bit_depth) const;

    /// Returns highest-resolution PCM Type I alt setting.
    const Uac2AltSetting* selectBestAltSetting() const;
};

class Uac2DescriptorParser {
public:
    /// Parses a flat USB TLV descriptor blob (as returned by Linux sysfs
    /// `/sys/bus/usb/devices/.../descriptors` or Android `UsbDeviceConnection.getRawDescriptors()`).
    static Uac2DeviceDescriptor parse(const uint8_t* raw, size_t len);
};

/// Real 329-byte raw UAC 2.0 USB descriptor dump captured from a physical Cayin RU7
/// (VID 0x2D87, PID 0xC002, bcdDevice 2.01, High-Speed 480 Mbps).
/// Provenance: Ma145/decent-player (MIT), docs/driver/05-cayin-ru7-hardware-reference.md.
extern const uint8_t kCayinRu7RawDescriptors[329];
inline constexpr size_t kCayinRu7RawDescriptorsSize = sizeof(kCayinRu7RawDescriptors);

}  // namespace skift::audio

#endif  // LARRBI_UAC2_DESCRIPTOR_H
