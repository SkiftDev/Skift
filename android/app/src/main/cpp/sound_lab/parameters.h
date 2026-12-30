#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

namespace soundlab {
constexpr int maxBands = 64;
constexpr double pi = 3.14159265358979323846264338327950288;
// log2(10) / 20 — exact Skift EQ equ5 constant (native DSP engine RVA 0x455e0)
constexpr double log2_10_div_20 = 0.16609640474436813;

// Skift EQ native filter type IDs (native DSP engine equ5_calc_coefs_w_gain):
//   0=LP (Stage 1 parallel Bass), 1=HP (Stage 1 parallel Treble),
//   2=BP (Stage 2 parallel Graphic EQ),
//   3=PK, 4=LS, 5=HS, 6=BP_APO (Stage 3 cascaded Parametric EQ),
//   7=Notch (Stage 3 cascaded compatibility for AutoEQ/sweep).
enum class Filter : int {
    LP = 0,
    HP = 1,
    BP = 2,
    PK = 3,
    LS = 4,
    HS = 5,
    BP_APO = 6,
    Notch = 7,
};

enum class Route : unsigned { Left = 1, Right = 2, Stereo = 3 };
enum class Mode : int { Parametric = 0, Graphic = 1 };

struct Band {
    Filter type = Filter::PK;
    double hz = 1000.0;
    double gainNorm = 0.0;     // [-1.0, 1.0] for user parametric bands
    double gainDb = 0.0;       // raw dB (used when useRawGainDb == true, e.g., AutoEQ)
    double q = 1.5;            // [0.1, 12.0] parametric default 1.5 (up to 30 for AutoEQ)
    Route route = Route::Stereo;
    bool enabled = true;
    bool useRawGainDb = false;
    uint32_t id = 0;           // Zero gives a positional identity.
};

struct Bank {
    std::array<Band, maxBands> bands{};
    int count = 0;
};

struct Graphic {
    int count = 10;            // [5, 32]
    bool custom = false;       // false = Skift EQ preset spans, true = firstHz..lastHz
    double firstHz = 31.0;     // [20, 400] (or up to lastHz - 1)
    double lastHz = 16000.0;   // [10000, 24000] (or down to firstHz + 1)
    std::array<double, 32> gains{}; // normalized [-1.0, 1.0]
};

struct Tone {
    bool enabled = true;
    double bassNorm = 0.0;     // [0.0, 1.0] boost-only
    double bassHz = 90.0;      // [20.0, 250.0]
    double bassQ = 0.8;        // [0.1, 2.0]
    double trebleNorm = 0.0;   // [0.0, 1.0] boost-only
    double trebleHz = 10000.0; // [5000.0, 15000.0]
    double trebleQ = 0.6;      // [0.1, 2.0]
};

enum class Room { Studio, Hall, Auditorium };

struct Effects {
    // Attenuation after the limiter, paired only with the fixed DP input gain.
    double outputDivisor = 1.0;
    bool bassHeadroom = false;
    double width = 1.0, monoBassHz = 0.0, balance = 0.0, centerDb = 0.0;
    bool constantPower = false, mono = false, swap = false;
    int monoSource = 0;
    Room room = Room::Studio;
    double wet = 0.0, roomSize = 1.0, dampingHz = 8000.0, decaySec = 1.2;
    double preDelayMs = 12.0, reverbWidth = 1.0;
    bool limiter = false;
    bool scaledLimiterThreshold = false;
    double thresholdDb = 0.0; // 0 dBFS (T = 1.0) default
    double drive = 0.0, crush = 0.0, chorus = 0.0, chorusHz = 1.0;
    double wobble = 0.0, crackle = 0.0;
    double gate = 0.0, gateHz = 8.0, pan = 0.0, panHz = 0.25, orbit = 0.0;
    int gateShape = 0;
    double echo = 0.0, echoMs = 320.0, feedback = 0.4, echoHz = 4500.0;
    bool pingPong = true;
    double crossfeed = 0.0, crossfeedHz = 700.0, crossfeedDelay = 0.0003;
    double compressor = 0.0, compThreshold = -18.0, ratio = 4.0, makeup = 0.0;
    double attackMs = 10.0, releaseMs = 180.0;
};

struct Parameters {
    Tone tone{};
    Effects effects{};
    Band sweep{Filter::LP, 1000.0, 0.0, 0.0, 1.0, Route::Stereo, false, true, 0};
    Mode mode = Mode::Graphic;
    bool bypass = false;
    bool eqEnabled = true;
    bool autoPreamp = false;
    bool protectDvcFallback = false;
    bool dvcEnabled = false;
    double dvcMakeupDb = 0.0; // pre-limiter volume correction, independent of tone taper
    bool dspBorderGain = true;         // Skift EQ [ctx+0x154] & 1 ("Smooth Equalizer/Tone Gains")
    bool softwareMasterVolume = true;  // Skift EQ [ctx+0x6c] & 0x80
    // All volume/headroom fields in millibels (100 mB = 1.0 dB):
    double preampMb = 0.0;             // [-2400, +2400]
    double noDvcHeadroomMb = 0.0;      // [-2400, 0] (0 when dvcEnabled)
    double masterMb = 0.0;             // [-20000, +1000] (<= -9600 mutes)
    double replayGainMb = 0.0;         // [-4800, +4800]
    double autoEqMb = 0.0;             // [-2400, +1200]
    double trackVolumeLinear = 1.0;    // [0.0, 4.0]
    Bank user{};
    Bank correction{};
    Graphic graphic{};

    double effectiveNoDvcHeadroomMb() const noexcept {
        return dvcEnabled ? 0.0 : std::clamp(noDvcHeadroomMb, -2400.0, 0.0);
    }
    double volMb() const noexcept {
        return preampMb + effectiveNoDvcHeadroomMb() + masterMb;
    }
    double bassMaxDb() const noexcept {
        const double v = volMb();
        return (dspBorderGain && v > -800.0) ? std::max(0.0, 15.0 - 0.0075 * v) : 22.5;
    }
    double bandMaxDb() const noexcept {
        const double v = volMb();
        return (dspBorderGain && v > -300.0) ? std::max(0.0, 12.5 - (1.0 / 120.0) * v) : 15.0;
    }
    double masterLinear() const noexcept {
        if (!softwareMasterVolume) return 1.0;
        if (masterMb <= -9600.0) return 0.0;
        const double makeup = dvcEnabled ? dvcMakeupDb : 0.0;
        return std::pow(10.0, (masterMb / 100.0 + makeup) / 20.0);
    }
    double preGainDb(double effectivePreampMb) const noexcept {
        return (effectivePreampMb + effectiveNoDvcHeadroomMb() + replayGainMb + autoEqMb) / 100.0;
    }
};

struct Stereo { double left = 0.0, right = 0.0; };

struct Status {
    uint64_t revision = 0, nextRevision = 0;
    int sampleRate = 0, processingRate = 0, nextRate = 0, latencyFrames = 0;
    double fade = 0.0, preampDb = 0.0, headroomDeficitDb = 0.0;
    double volMb = 0.0, bassMaxDb = 22.5, bandMaxDb = 15.0;
    uint64_t unavailableUser = 0, unavailableCorrection = 0;
};

enum class Result { Accepted, Busy, Invalid, Stale };
} // namespace soundlab
