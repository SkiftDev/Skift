/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from Mornye (https://github.com/mornyeapp/Mornye),
 * rust_backend/crates/mobile/src/usb_audio/{descriptors.rs (PacketClock), framing.rs},
 * Copyright 2026 zarzet.
 * SPDX-License-Identifier: LGPL-3.0-only
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
#pragma once

// The realtime arithmetic of the direct USB stream, free of libusb so a host
// compiler can test it: how many frames go into each isochronous packet, and
// how a transfer is completed when the queue runs short.

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace usbaudio {

enum class Encoding : int { Pcm = 0, Dop = 1, DsdBe = 2, DsdLe = 3 };

struct Format {
    uint32_t sampleRate = 0;
    int channels = 0;
    int bits = 0;
    int subslot = 0;
    Encoding encoding = Encoding::Pcm;
};

// Frames per packet at the nominal rate, or at the rate the DAC's feedback
// endpoint reports. Fractional rates (44.1 kHz in 1 ms packets) accumulate a
// remainder so the long-run count is exact.
class PacketClock {
    double nominal;
    double feedbackFrames = 0;
    double measuredRateHz = 0;
    bool hasFeedback = false;
    double remainder = 0;

public:
    PacketClock(uint32_t rate, uint32_t intervalUs)
        : nominal(static_cast<double>(rate) * intervalUs / 1000000.0) {}

    // 10.14 (3 bytes) or 16.16 (4 bytes) frames per (micro)frame.
    // Some High-Speed UAC2 dongles send 3-byte 10.14 feedback or report
    // 16.16 frames per 1 ms instead of per 125 us; accept whichever matches
    // nominal within 2.5% so valid hardware feedback locks reliably.
    bool feedback(const uint8_t *bytes, size_t size, bool highSpeed, uint32_t intervalUs) {
        double rawFrames;
        if (size == 3) {
            const uint32_t value = bytes[0] | (bytes[1] << 8) | (bytes[2] << 16);
            rawFrames = value / 16384.0;
        } else if (size >= 4) {
            uint32_t value;
            std::memcpy(&value, bytes, 4);
            rawFrames = value / 65536.0;
        } else {
            return false;
        }
        const double tolerance = nominal * 0.025;
        const double primaryBase = highSpeed ? 125.0 : 1000.0;
        const double primary = rawFrames * intervalUs / primaryBase;
        if (std::isfinite(primary) && std::fabs(primary - nominal) <= tolerance) {
            feedbackFrames = primary;
            measuredRateHz = primary * 1000000.0 / static_cast<double>(intervalUs);
            hasFeedback = true;
            return true;
        }
        if (highSpeed) {
            // Quirky UAC2 dongles that express feedback per 1 ms frame even at High Speed.
            const double perMs = rawFrames * intervalUs / 1000.0;
            if (std::isfinite(perMs) && std::fabs(perMs - nominal) <= tolerance) {
                feedbackFrames = perMs;
                measuredRateHz = perMs * 1000000.0 / static_cast<double>(intervalUs);
                hasFeedback = true;
                return true;
            }
        }
        return false;
    }

    double rateHz() const { return hasFeedback ? measuredRateHz : 0.0; }

    void resetFeedback() {
        hasFeedback = false;
        feedbackFrames = 0;
        measuredRateHz = 0;
    }

    size_t next() {
        remainder += hasFeedback ? feedbackFrames : nominal;
        const auto frames = static_cast<size_t>(std::floor(remainder));
        remainder -= static_cast<double>(frames);
        return frames;
    }
};

// Completes an underrun without putting PCM zero words into a DSD stream.
// DoP markers describe wire frames, so they continue through silence too.
inline void finishTransfer(uint8_t *bytes, size_t total, size_t realBytes, const Format &format, uint8_t &marker) {
    std::memset(bytes + realBytes, format.encoding == Encoding::Pcm ? 0 : 0x69, total - realBytes);
    if (format.encoding != Encoding::Dop) return;
    const size_t subslot = static_cast<size_t>(format.subslot);
    const size_t frame = subslot * static_cast<size_t>(format.channels);
    for (size_t at = 0; at + frame <= total; at += frame) {
        for (size_t sample = at; sample < at + frame; sample += subslot) {
            bytes[sample + subslot - 1] = marker;
            if (subslot == 4) bytes[sample] = 0;
        }
        marker ^= 0xff;
    }
}

} // namespace usbaudio
