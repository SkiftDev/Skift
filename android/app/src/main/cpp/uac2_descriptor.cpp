#include "uac2_descriptor.h"

#include <algorithm>

namespace skift::audio {

namespace {

constexpr uint8_t kDescTypeDevice = 0x01u;
constexpr uint8_t kDescTypeInterface = 0x04u;
constexpr uint8_t kDescTypeEndpoint = 0x05u;
constexpr uint8_t kDescTypeCsInterface = 0x24u;

constexpr uint8_t kUsbClassAudio = 0x01u;
constexpr uint8_t kUsbSubClassAudioControl = 0x01u;
constexpr uint8_t kUsbSubClassAudioStreaming = 0x02u;
constexpr uint8_t kUac2Protocol = 0x20u;

// AudioControl CS_INTERFACE subtypes (UAC 2.0)
constexpr uint8_t kAcSubtypeInputTerminal = 0x02u;
constexpr uint8_t kAcSubtypeFeatureUnit = 0x06u;
constexpr uint8_t kAcSubtypeClockSource = 0x0Au;

// AudioStreaming CS_INTERFACE subtypes (UAC 2.0)
constexpr uint8_t kAsSubtypeGeneral = 0x01u;
constexpr uint8_t kAsSubtypeFormatType = 0x02u;

inline uint16_t readLe16(const uint8_t* p) {
    return static_cast<uint16_t>(p[0]) | (static_cast<uint16_t>(p[1]) << 8);
}

inline uint32_t readLe32(const uint8_t* p) {
    return static_cast<uint32_t>(p[0]) |
           (static_cast<uint32_t>(p[1]) << 8) |
           (static_cast<uint32_t>(p[2]) << 16) |
           (static_cast<uint32_t>(p[3]) << 24);
}

}  // namespace

// Exact 329-byte raw USB descriptor dump from Cayin RU7 (VID 0x2D87, PID 0xC002).
// AudioControl iface 0: Clock Source 0x05, Input Terminal 0x01, Feature Unit 0x03, Output Terminal 0x04.
// AudioStreaming iface 1: Alt 0 (0-bw), Alt 1 (16-bit), Alt 2 (24-bit), Alt 3 (32-bit), Alt 4 (32-bit special).
// EP 0x01 OUT ISO Async (maxPacket=776, interval=1), EP 0x81 IN ISO Feedback (maxPacket=4, interval=4).
const uint8_t kCayinRu7RawDescriptors[329] = {
    0x12, 0x01, 0x00, 0x02, 0xef, 0x02, 0x01, 0x40, 0x87, 0x2d, 0x02, 0xc0, 0x01, 0x02, 0x01, 0x02,
    0x03, 0x01, 0x09, 0x02, 0x37, 0x01, 0x02, 0x01, 0x00, 0x80, 0x32, 0x08, 0x0b, 0x00, 0x02, 0x01,
    0x00, 0x20, 0x00, 0x09, 0x04, 0x00, 0x00, 0x00, 0x01, 0x01, 0x20, 0x02, 0x09, 0x24, 0x01, 0x00,
    0x02, 0x04, 0x40, 0x00, 0x00, 0x08, 0x24, 0x0a, 0x05, 0x03, 0x07, 0x00, 0x00, 0x11, 0x24, 0x02,
    0x01, 0x01, 0x01, 0x00, 0x05, 0x02, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x12, 0x24,
    0x06, 0x03, 0x01, 0x0f, 0x00, 0x00, 0x00, 0x0c, 0x00, 0x00, 0x00, 0x0c, 0x00, 0x00, 0x00, 0x00,
    0x0c, 0x24, 0x03, 0x04, 0x01, 0x03, 0x00, 0x03, 0x05, 0x00, 0x00, 0x00, 0x09, 0x04, 0x01, 0x00,
    0x00, 0x01, 0x02, 0x20, 0x04, 0x09, 0x04, 0x01, 0x01, 0x02, 0x01, 0x02, 0x20, 0x00, 0x10, 0x24,
    0x01, 0x01, 0x05, 0x01, 0x01, 0x00, 0x00, 0x00, 0x02, 0x03, 0x00, 0x00, 0x00, 0x00, 0x06, 0x24,
    0x02, 0x01, 0x02, 0x10, 0x07, 0x05, 0x01, 0x05, 0x08, 0x03, 0x01, 0x08, 0x25, 0x01, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x07, 0x05, 0x81, 0x11, 0x04, 0x00, 0x04, 0x09, 0x04, 0x01, 0x02, 0x02, 0x01,
    0x02, 0x20, 0x00, 0x10, 0x24, 0x01, 0x01, 0x05, 0x01, 0x01, 0x00, 0x00, 0x00, 0x02, 0x03, 0x00,
    0x00, 0x00, 0x00, 0x06, 0x24, 0x02, 0x01, 0x03, 0x18, 0x07, 0x05, 0x01, 0x05, 0x08, 0x03, 0x01,
    0x08, 0x25, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x07, 0x05, 0x81, 0x11, 0x04, 0x00, 0x04, 0x09,
    0x04, 0x01, 0x03, 0x02, 0x01, 0x02, 0x20, 0x00, 0x10, 0x24, 0x01, 0x01, 0x05, 0x01, 0x01, 0x00,
    0x00, 0x00, 0x02, 0x03, 0x00, 0x00, 0x00, 0x00, 0x06, 0x24, 0x02, 0x01, 0x04, 0x20, 0x07, 0x05,
    0x01, 0x05, 0x08, 0x03, 0x01, 0x08, 0x25, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x07, 0x05, 0x81,
    0x11, 0x04, 0x00, 0x04, 0x09, 0x04, 0x01, 0x04, 0x02, 0x01, 0x02, 0x20, 0x00, 0x10, 0x24, 0x01,
    0x01, 0x05, 0x01, 0x00, 0x00, 0x00, 0x80, 0x02, 0x03, 0x00, 0x00, 0x00, 0x00, 0x06, 0x24, 0x02,
    0x01, 0x04, 0x20, 0x07, 0x05, 0x01, 0x05, 0x08, 0x03, 0x01, 0x08, 0x25, 0x01, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x07, 0x05, 0x81, 0x11, 0x04, 0x00, 0x04,
};

const Uac2AltSetting* Uac2DeviceDescriptor::selectAltSettingForBitDepth(uint32_t target_bit_depth) const {
    const Uac2AltSetting* exact = nullptr;
    const Uac2AltSetting* next_higher = nullptr;
    const Uac2AltSetting* highest = nullptr;

    for (const auto& alt : alt_settings) {
        if (!alt.isPcmType1()) continue;

        if (!highest || alt.bit_resolution > highest->bit_resolution) {
            highest = &alt;
        }
        if (alt.bit_resolution == target_bit_depth) {
            // Prefer exact subslot match (e.g. 24-bit in 3-byte subslot or 32-bit in 4-byte)
            if (!exact || alt.subslot_size < exact->subslot_size) {
                exact = &alt;
            }
        } else if (alt.bit_resolution > target_bit_depth) {
            if (!next_higher || alt.bit_resolution < next_higher->bit_resolution) {
                next_higher = &alt;
            }
        }
    }

    if (exact) return exact;
    if (next_higher) return next_higher;
    return highest;
}

const Uac2AltSetting* Uac2DeviceDescriptor::selectBestAltSetting() const {
    const Uac2AltSetting* best = nullptr;
    for (const auto& alt : alt_settings) {
        if (!alt.isPcmType1()) continue;
        if (!best || alt.bit_resolution > best->bit_resolution) {
            best = &alt;
        }
    }
    return best;
}

Uac2DeviceDescriptor Uac2DescriptorParser::parse(const uint8_t* raw, size_t len) {
    Uac2DeviceDescriptor out{};
    if (!raw || len < 2) return out;

    bool in_audio_control = false;
    bool in_audio_streaming = false;
    bool has_active_alt = false;
    Uac2AltSetting current_alt{};
    uint8_t playback_input_terminal_id = 0;

    auto commitCurrentAlt = [&]() {
        if (has_active_alt && current_alt.isPcmType1()) {
            out.alt_settings.push_back(current_alt);
        }
        has_active_alt = false;
    };

    size_t i = 0;
    while (i + 1 < len) {
        const uint8_t b_length = raw[i];
        if (b_length < 2 || i + b_length > len) {
            break;
        }
        const uint8_t b_type = raw[i + 1];

        if (b_type == kDescTypeDevice && b_length >= 18) {
            out.vendor_id = readLe16(raw + i + 8);
            out.product_id = readLe16(raw + i + 10);
            out.bcd_device = readLe16(raw + i + 12);
        } else if (b_type == kDescTypeInterface && b_length >= 9) {
            commitCurrentAlt();

            const uint8_t if_num = raw[i + 2];
            const uint8_t alt_num = raw[i + 3];
            const uint8_t if_class = raw[i + 5];
            const uint8_t if_subclass = raw[i + 6];
            const uint8_t if_protocol = raw[i + 7];

            in_audio_control = (if_class == kUsbClassAudio && if_subclass == kUsbSubClassAudioControl);
            in_audio_streaming = (if_class == kUsbClassAudio && if_subclass == kUsbSubClassAudioStreaming);

            if (if_class == kUsbClassAudio && if_protocol == kUac2Protocol) {
                out.is_uac2 = true;
            }
            if (in_audio_control) {
                out.audio_control_interface = if_num;
            } else if (in_audio_streaming) {
                if (alt_num == 0 && out.alt_settings.empty()) {
                    out.audio_streaming_interface = if_num;
                }
                if (alt_num > 0) {
                    current_alt = Uac2AltSetting{};
                    current_alt.interface_number = if_num;
                    current_alt.alternate_setting = alt_num;
                    has_active_alt = true;
                }
            }
        } else if (b_type == kDescTypeCsInterface && b_length >= 3) {
            const uint8_t subtype = raw[i + 2];

            if (in_audio_control) {
                if (subtype == kAcSubtypeClockSource && b_length >= 8) {
                    if (out.clock_source_id == 0) {
                        out.clock_source_id = raw[i + 3];
                        out.clock_attributes = raw[i + 4];
                        out.clock_controls = raw[i + 5];
                    }
                } else if (subtype == kAcSubtypeInputTerminal && b_length >= 17) {
                    // USB Streaming input terminal type = 0x0101
                    const uint16_t term_type = readLe16(raw + i + 4);
                    if (term_type == 0x0101u && playback_input_terminal_id == 0) {
                        playback_input_terminal_id = raw[i + 3];
                        const uint8_t c_source = raw[i + 7];
                        if (c_source != 0) {
                            out.clock_source_id = c_source;
                        }
                    }
                } else if (subtype == kAcSubtypeFeatureUnit && b_length >= 10) {
                    const uint8_t unit_id = raw[i + 3];
                    const uint8_t source_id = raw[i + 4];
                    // Prefer the Feature Unit directly downstream of the USB Streaming Input Terminal
                    const bool is_playback_fu =
                        (playback_input_terminal_id == 0 || source_id == playback_input_terminal_id);
                    if (is_playback_fu && out.feature_unit_id == 0) {
                        out.feature_unit_id = unit_id;
                        out.feature_unit_source_id = source_id;
                        // UAC 2.0 bmaControls are 32-bit LE entries starting at offset 5
                        // Bits 0..1 = Mute (0b11 = Host-writable), Bits 2..3 = Volume (0b11 = Host-writable)
                        const size_t ctrl_bytes = static_cast<size_t>(b_length) - 6u;
                        const size_t num_channels = ctrl_bytes / 4u;
                        for (size_t ch = 0; ch < num_channels; ++ch) {
                            const uint32_t bm = readLe32(raw + i + 5 + ch * 4u);
                            const bool mute_rw = ((bm & 0x03u) == 0x03u);
                            const bool vol_rw = (((bm >> 2) & 0x03u) == 0x03u);
                            if (mute_rw) out.has_hardware_mute = true;
                            if (vol_rw) {
                                out.has_hardware_volume = true;
                                if (ch == 0) {
                                    out.has_master_volume = true;
                                } else if (ch <= 8) {
                                    out.channel_volume_mask |= static_cast<uint8_t>(1u << (ch - 1u));
                                }
                            }
                        }
                    }
                }
            } else if (in_audio_streaming && has_active_alt) {
                if (subtype == kAsSubtypeGeneral && b_length >= 16) {
                    current_alt.format_type = raw[i + 5];
                    current_alt.bm_formats = readLe32(raw + i + 6);
                    current_alt.channels = raw[i + 10];
                    if (current_alt.channels == 0) current_alt.channels = 2;
                } else if (subtype == kAsSubtypeFormatType && b_length >= 6) {
                    if (current_alt.format_type == 0) {
                        current_alt.format_type = raw[i + 3];
                    }
                    current_alt.subslot_size = raw[i + 4];
                    current_alt.bit_resolution = raw[i + 5];
                }
            }
        } else if (b_type == kDescTypeEndpoint && in_audio_streaming && has_active_alt && b_length >= 7) {
            const uint8_t ep_addr = raw[i + 2];
            const uint8_t bm_attr = raw[i + 3];
            const uint16_t max_pkt = readLe16(raw + i + 4) & 0x07FFu;
            const uint8_t interval = raw[i + 6];
            const bool is_iso = (bm_attr & 0x03u) == 0x01u;
            const bool is_in = (ep_addr & 0x80u) != 0u;
            const bool is_feedback = ((bm_attr >> 4) & 0x03u) == 0x01u;

            if (is_iso && !is_in) {
                current_alt.ep_out_address = ep_addr;
                current_alt.ep_out_max_packet = max_pkt;
                current_alt.ep_out_interval = interval;
                // Record the streaming interface that owns the ISO OUT playback endpoint
                out.audio_streaming_interface = current_alt.interface_number;
            } else if (is_iso && is_in && is_feedback) {
                current_alt.ep_feedback_address = ep_addr;
                current_alt.ep_feedback_max_packet = max_pkt;
                current_alt.ep_feedback_interval = interval;
            }
        }

        i += b_length;
    }

    commitCurrentAlt();
    return out;
}

}  // namespace skift::audio
