#include "spatial_dsp_core.h"

#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fstream>

namespace skift::spatial {

// ============================================================================
// Jot-Householder 8-Line Two-Band RT60 FDN Reverb
// ============================================================================
constexpr int JotFdnReverb::kBasePrime48k[JotFdnReverb::kLines];

void JotFdnReverb::configure(double sampleRate, double roomScale, double rt60Sec, double dampHz) noexcept {
    const double sr = std::clamp(sampleRate, 8000.0, 192000.0);
    const double srScale = sr / 48000.0;
    const double scale = std::clamp(roomScale, 0.4, 1.8);
    const double rt60 = std::clamp(rt60Sec, 0.15, 6.0);

    for (int i = 0; i < kLines; ++i) {
        const int len = std::clamp(
            static_cast<int>(std::llround(kBasePrime48k[i] * scale * srScale)),
            64, kMaxLineCap - 1);
        lengths_[i] = len;
        if (idx_[i] >= len) idx_[i] = 0;
        // Exact Jot (1991) per-line RT60 feedback gain: g_i = 10^(-3 * tau_i / RT60)
        const double tauSec = static_cast<double>(len) / sr;
        gains_[i] = static_cast<float>(std::clamp(std::pow(10.0, -3.0 * tauSec / rt60), 0.05, 0.985));
    }
    const double dampClamped = std::clamp(dampHz, 1200.0, sr * 0.44);
    dampCoeff_ = static_cast<float>(std::clamp(1.0 - std::exp(-kTwoPi * dampClamped / sr), 0.02, 0.99));
    enabled_ = true;
}

void JotFdnReverb::reset() noexcept {
    for (int i = 0; i < kLines; ++i) {
        bufs_[i].fill(0.0f);
        idx_[i] = 0;
        lpState_[i] = 0.0f;
    }
}

inline void JotFdnReverb::processStereo(float inL, float inR, float& outL, float& outR) noexcept {
    if (!enabled_) {
        outL = 0.0f;
        outR = 0.0f;
        return;
    }
    float y[kLines];
    float sum = 0.0f;
    for (int i = 0; i < kLines; ++i) {
        y[i] = bufs_[i][idx_[i]];
        sum += y[i];
    }
    // 8x8 Householder orthogonal matrix H = I - (2/8)*1*1^T (eigenvalues +-1, lossless energy)
    const float scaledSum = 0.25f * sum;

    const float injMid  = 0.5f * (inL + inR);
    const float injSide = 0.5f * (inL - inR);
    const float inj[kLines] = {
         inL * 0.35f,  inR * 0.35f,
         injMid * 0.35f, injSide * 0.35f,
        -inL * 0.28f, -inR * 0.28f,
         injSide * 0.32f, -injMid * 0.28f
    };

    for (int i = 0; i < kLines; ++i) {
        const float fb = (y[i] - scaledSum) * gains_[i];
        lpState_[i] = flushDenorm(lpState_[i] + (fb - lpState_[i]) * dampCoeff_);
        bufs_[i][idx_[i]] = flushDenorm(lpState_[i] + inj[i]);
        if (++idx_[i] >= lengths_[i]) idx_[i] = 0;
    }

    // Decorrelated stereo tap extraction
    outL = (y[0] + y[2] * 0.72f + y[4] * 0.55f - y[6] * 0.48f) * 0.38f;
    outR = (y[1] + y[3] * 0.72f - y[5] * 0.55f + y[7] * 0.48f) * 0.38f;
}

// ============================================================================
// True 3-Band Linkwitz-Riley Phase-Aligned BBE Sonic Maximizer
// ============================================================================
void BbePhaseProcessor::configure(double sampleRate) noexcept {
    const double sr = std::clamp(sampleRate, 8000.0, 192000.0);
    xoverLowMid_.configure(sr, 150.0);
    xoverMidHigh_.configure(sr, 1200.0);
    // Genuine BBE Sonic Maximizer progressive group-delay phase alignment:
    // Low band delayed +2.5ms, Mid band +0.5ms, High band 0ms (compensates driver lag)
    lowDelaySamples_ = std::clamp(static_cast<int>(std::llround(0.0025 * sr)), 4, DelayLineF::kMaxLen - 1);
    midDelaySamples_ = std::clamp(static_cast<int>(std::llround(0.0005 * sr)), 1, DelayLineF::kMaxLen - 1);
    atkCoeff_ = static_cast<float>(1.0 - std::exp(-1.0 / (0.008 * sr)));
    relCoeff_ = static_cast<float>(1.0 - std::exp(-1.0 / (0.140 * sr)));
}

void BbePhaseProcessor::reset() noexcept {
    xoverLowMid_.reset();
    xoverMidHigh_.reset();
    delayLowL_.reset(); delayLowR_.reset();
    delayMidL_.reset(); delayMidR_.reset();
    envLow_ = 0.0f;
    envHigh_ = 0.0f;
}

void BbePhaseProcessor::processStereo(float& l, float& r) noexcept {
    double lowL, lowR, upperL, upperR;
    xoverLowMid_.splitStereo(l, r, lowL, lowR, upperL, upperR);

    double midL, midR, highL, highR;
    xoverMidHigh_.splitStereo(upperL, upperR, midL, midR, highL, highR);

    // Progressive time/phase alignment via circular delay lines
    delayLowL_.push(static_cast<float>(lowL));
    delayLowR_.push(static_cast<float>(lowR));
    delayMidL_.push(static_cast<float>(midL));
    delayMidR_.push(static_cast<float>(midR));

    const float alignedLowL = delayLowL_.read(lowDelaySamples_);
    const float alignedLowR = delayLowR_.read(lowDelaySamples_);
    const float alignedMidL = delayMidL_.read(midDelaySamples_);
    const float alignedMidR = delayMidR_.read(midDelaySamples_);
    const float hiL = static_cast<float>(highL);
    const float hiR = static_cast<float>(highR);

    // Dynamic envelope-controlled Lo-Contour & Process brilliance (prevents static harshness)
    const float absLow = 0.5f * (std::fabs(alignedLowL) + std::fabs(alignedLowR));
    const float absHi  = 0.5f * (std::fabs(hiL) + std::fabs(hiR));
    envLow_  += (absLow - envLow_)  * (absLow > envLow_ ? atkCoeff_ : relCoeff_);
    envHigh_ += (absHi  - envHigh_) * (absHi  > envHigh_ ? atkCoeff_ : relCoeff_);

    // Gentle dynamic boost: stronger on quiet detail, backs off smoothly on loud peaks
    const float loContourGain = 1.24f - 0.14f * std::clamp(envLow_ * 2.2f, 0.0f, 1.0f);  // +1.0..+1.9 dB
    const float processGain   = 1.28f - 0.16f * std::clamp(envHigh_ * 2.5f, 0.0f, 1.0f); // +1.0..+2.1 dB
    constexpr float midTrim   = 0.94f; // slight -0.5 dB low-mid clarity pocket

    l = flushDenorm((alignedLowL * loContourGain + alignedMidL * midTrim + hiL * processGain) * 0.88f);
    r = flushDenorm((alignedLowR * loContourGain + alignedMidR * midTrim + hiR * processGain) * 0.88f);
}

// ============================================================================
// Helper: Accumulate an HRIR into a 2x2 True-Stereo BRIR at a given delay
// ============================================================================
static void accumulateSpeakerHrir(
    std::vector<float>& hLL, std::vector<float>& hLR,
    std::vector<float>& hRL, std::vector<float>& hRR,
    const BinauralHrir& hrir,
    int delaySamples,
    float feedFromL,
    float feedFromR) {
    const int n = static_cast<int>(hLL.size());
    for (int i = 0; i < BinauralHrir::kTaps; ++i) {
        const int dst = delaySamples + i;
        if (dst < 0 || dst >= n) continue;
        hLL[dst] += hrir.left[i]  * feedFromL;
        hLR[dst] += hrir.right[i] * feedFromL;
        hRL[dst] += hrir.left[i]  * feedFromR;
        hRR[dst] += hrir.right[i] * feedFromR;
    }
}

static void normalizeTrueStereoIrEnergy(
    std::vector<float>& hLL, std::vector<float>& hLR,
    std::vector<float>& hRL, std::vector<float>& hRR,
    float targetEnergy = 1.0f) {
    double eL = 0.0, eR = 0.0;
    const int n = static_cast<int>(hLL.size());
    for (int i = 0; i < n; ++i) {
        eL += static_cast<double>(hLL[i]) * hLL[i] + static_cast<double>(hRL[i]) * hRL[i];
        eR += static_cast<double>(hLR[i]) * hLR[i] + static_cast<double>(hRR[i]) * hRR[i];
    }
    const double avgE = 0.5 * (eL + eR);
    if (avgE > 1e-8) {
        const float scale = static_cast<float>(std::sqrt(targetEnergy / avgE));
        for (int i = 0; i < n; ++i) {
            hLL[i] *= scale;
            hLR[i] *= scale;
            hRL[i] *= scale;
            hRR[i] *= scale;
        }
    }
}

// ============================================================================
// SpatialDspEngine Implementation
// ============================================================================
SpatialDspEngine::SpatialDspEngine(int32_t sampleRate) {
    const int32_t sr = std::clamp(sampleRate, 8000, 192000);
    sampleRate_.store(sr, std::memory_order_relaxed);
    configure(sr, 2);
}

void SpatialDspEngine::configure(int32_t sampleRate, int32_t inputChannels) {
    std::lock_guard<std::mutex> lock(controlMutex_);
    const int32_t sr = std::clamp(sampleRate, 8000, 192000);
    const int32_t ch = std::clamp(inputChannels, 1, 12);
    sampleRate_.store(sr, std::memory_order_relaxed);
    inputChannels_.store(ch, std::memory_order_relaxed);

    const double srD = static_cast<double>(sr);
    const double srScale = srD / 48000.0;
    crossfadeTotal_ = std::max(64, static_cast<int>(std::llround(0.025 * srD))); // 25 ms raised-cosine crossfade
    crossfadePos_ = crossfadeTotal_;
    optiFadePos_ = crossfadeTotal_;
    cohCoeff_ = static_cast<float>(1.0 - std::exp(-1.0 / (0.025 * srD)));
    imaxFastCoeff_ = static_cast<float>(1.0 - std::exp(-1.0 / (0.005 * srD)));
    imaxSlowCoeff_ = static_cast<float>(1.0 - std::exp(-1.0 / (0.180 * srD)));

    lfeXover_.configure(srD, 90.0);
    heightXover_.configure(srD, 1650.0);
    apSurL1_.configure(static_cast<int>(std::llround(53 * srScale)));
    apSurL2_.configure(static_cast<int>(std::llround(127 * srScale)));
    apSurR1_.configure(static_cast<int>(std::llround(67 * srScale)));
    apSurR2_.configure(static_cast<int>(std::llround(149 * srScale)));
    apHgtL_.configure(static_cast<int>(std::llround(97 * srScale)));
    apHgtR_.configure(static_cast<int>(std::llround(113 * srScale)));
    dialogPresenceFilter_.setPeakingOrfanidis(srD, 2200.0, 1.15, 2.2);
    bbeProcessor_.configure(srD);
    configureOptiViewFilters(srD);

    rebuildActiveBankLocked();
    pendingReset_.store(true, std::memory_order_release);
}

void SpatialDspEngine::reset() {
    pendingReset_.store(true, std::memory_order_release);
}

void SpatialDspEngine::setMode(int32_t mode) {
    const int32_t clamped = std::clamp(mode, static_cast<int32_t>(LARRBI_SPATIAL_OFF), static_cast<int32_t>(LARRBI_SPATIAL_BBE_SONIC));
    std::lock_guard<std::mutex> lock(controlMutex_);
    if (targetMode_.load(std::memory_order_relaxed) == clamped) return;
    targetMode_.store(clamped, std::memory_order_release);
    rebuildActiveBankLocked();
}

void SpatialDspEngine::setOptiView(bool enabled) {
    targetOptiView_.store(enabled, std::memory_order_release);
}

void SpatialDspEngine::setBypass(bool bypassed) {
    targetBypass_.store(bypassed, std::memory_order_release);
}

void SpatialDspEngine::setHardwareAtmosActive(bool active) {
    hwAtmosActive_.store(active, std::memory_order_release);
}

void SpatialDspEngine::setHeadPose(float yawDeg, float pitchDeg) {
    const float y = std::clamp(yawDeg, -180.0f, 180.0f);
    const float p = std::clamp(pitchDeg, -90.0f, 90.0f);
    const float prevY = headYawDeg_.load(std::memory_order_relaxed);
    const float prevP = headPitchDeg_.load(std::memory_order_relaxed);
    if (std::fabs(y - prevY) < 1.5f && std::fabs(p - prevP) < 1.5f) return;
    headYawDeg_.store(y, std::memory_order_release);
    headPitchDeg_.store(p, std::memory_order_release);
    std::lock_guard<std::mutex> lock(controlMutex_);
    const int32_t mode = targetMode_.load(std::memory_order_relaxed);
    if (mode == LARRBI_SPATIAL_APPLE_SPATIAL || mode == LARRBI_SPATIAL_DOLBY_RESONANCE ||
        mode == LARRBI_SPATIAL_DOLBY_ATMOS || mode == LARRBI_SPATIAL_SONY_360RA) {
        rebuildActiveBankLocked();
    }
}

void SpatialDspEngine::configureOptiViewFilters(double sr) noexcept {
    // Dolby OptiView: 64-bit phase-coherent micro-detail & transient restorer
    optiSubGuard_.setHighPass(sr, 20.0, 0.7071);
    optiBodyShelf_.setLowShelf(sr, 60.0, 0.65, 0.71);
    optiAirShelf_.setHighShelf(sr, 12800.0, 1.05, 0.68);
    optiTransientHp_.setHighPass(sr, 5500.0, 0.7071);
}

// ============================================================================
// Physics-Based Allen & Berkley (1979) Image-Source Shoebox Room BRIR Builder
// Computes exact 1st-order reflections from all 6 room surfaces (left, right,
// front, back, floor, ceiling) with 1/d attenuation, wall absorption, and
// directional 3D HRIR for every reflection including overhead ceiling bounce.
// ============================================================================
void SpatialDspEngine::addImageSourceShoeboxBrir(
    std::vector<float>& hLL, std::vector<float>& hLR,
    std::vector<float>& hRL, std::vector<float>& hRR,
    double sr, double roomW, double roomL, double roomH,
    double speakerAzDeg, double speakerDistM,
    double wallReflect, double ceilingReflect,
    double extraGain) {
    // Listener at origin (0, 0, earH = 1.25m) inside shoebox centered on X,Y
    const double halfW = roomW * 0.5;
    const double halfL = roomL * 0.5;
    const double earZ  = 1.25;
    constexpr double c = 343.0;

    auto addReflectionsForSpeaker = [&](double azDeg, bool isLeftSpeaker) {
        const double azRad = azDeg * (kPi / 180.0);
        const double sx = -std::sin(azRad) * speakerDistM;
        const double sy =  std::cos(azRad) * speakerDistM;
        const double sz = earZ;

        struct ImageSrc { double x, y, z, refl; };
        const ImageSrc images[6] = {
            { -2.0 * halfW - sx, sy, sz, wallReflect },         // Left wall
            {  2.0 * halfW - sx, sy, sz, wallReflect },         // Right wall
            {  sx,  2.0 * halfL - sy, sz, wallReflect * 0.85 }, // Front wall
            {  sx, -2.0 * halfL - sy, sz, wallReflect * 0.80 }, // Back wall
            {  sx, sy, 2.0 * roomH - sz, ceilingReflect },      // Ceiling (real overhead height!)
            {  sx, sy, -sz,              wallReflect * 0.55 },  // Floor bounce
        };

        for (const auto& img : images) {
            const double dx = img.x;
            const double dy = img.y;
            const double dz = img.z - earZ;
            const double dist = std::sqrt(dx * dx + dy * dy + dz * dz);
            const double relDelaySec = std::max(0.001, (dist - speakerDistM) / c);
            const int delaySamples = static_cast<int>(std::llround(relDelaySec * sr));

            const double horiz = std::hypot(dx, dy);
            const double imgAzDeg = std::atan2(-dx, dy) * (180.0 / kPi);
            const double imgElDeg = std::atan2(dz, std::max(1e-4, horiz)) * (180.0 / kPi);

            const double atten = img.refl * (speakerDistM / std::max(0.8, dist)) * extraGain;
            BinauralHrir reflHrir = synthesize3dHrir(sr, imgAzDeg, imgElDeg, dist);
            accumulateSpeakerHrir(
                hLL, hLR, hRL, hRR, reflHrir, delaySamples,
                isLeftSpeaker ? static_cast<float>(atten) : 0.0f,
                isLeftSpeaker ? 0.0f : static_cast<float>(atten));
        }
    };

    addReflectionsForSpeaker(+speakerAzDeg, true);
    addReflectionsForSpeaker(-speakerAzDeg, false);
}

// ============================================================================
// Built-In Mixed-Phase Dirac Live Studio Reference FIR (when no .wav loaded)
// Combines minimum-phase studio neutrality + excess-phase group-delay smoothing
// ============================================================================
void SpatialDspEngine::buildDiracReferenceFir(
    std::vector<float>& hLL, std::vector<float>& hRR, double sr) {
    constexpr int kTaps = 512;
    std::vector<float> minPhaseBase;
    designApodizingMinPhaseFir(sr, minPhaseBase, kTaps, 0.468);

    // Apply phase-coherent neutral studio calibration (de-bloat 125 Hz, pinpoint 2..4 kHz)
    Biquad64 deBloat, midClarity, airNeutral;
    deBloat.setPeakingOrfanidis(sr, 125.0, 1.35, -0.95);
    midClarity.setPeakingOrfanidis(sr, 2100.0, 1.30, 0.65);
    airNeutral.setPeakingOrfanidis(sr, 5200.0, 1.50, 0.45);

    hLL.resize(kTaps);
    hRR.resize(kTaps);
    for (int i = 0; i < kTaps; ++i) {
        double v = minPhaseBase[i];
        v = deBloat.processMono(v);
        v = midClarity.processMono(v);
        v = airNeutral.processMono(v);
        hLL[i] = static_cast<float>(v);
        hRR[i] = static_cast<float>(v);
    }
}

void SpatialDspEngine::rebuildActiveBankLocked() {
    const int32_t curActive = activeBankIdx_.load(std::memory_order_relaxed);
    const int32_t audioHeld = audioPinnedSlot_.load(std::memory_order_acquire);
    int32_t nextIdx = (curActive + 1) % kBankSlots;
    for (int i = 0; i < kBankSlots; ++i) {
        const int32_t cand = (curActive + 1 + i) % kBankSlots;
        if (cand != curActive && cand != audioHeld) {
            nextIdx = cand;
            break;
        }
    }
    const int32_t mode = targetMode_.load(std::memory_order_relaxed);
    const int32_t sr = sampleRate_.load(std::memory_order_relaxed);
    const float yaw = headYawDeg_.load(std::memory_order_relaxed);
    const float pitch = headPitchDeg_.load(std::memory_order_relaxed);

    buildBankForMode(banks_[nextIdx], mode, sr, yaw, pitch);
    activeBankIdx_.store(nextIdx, std::memory_order_release);
    bankGeneration_.fetch_add(1, std::memory_order_release);
}

void SpatialDspEngine::buildBankForMode(
    CompiledModeBank& b, int32_t mode, int32_t sr, float yawDeg, float pitchDeg) {
    b = CompiledModeBank{};
    b.mode = mode;
    b.sampleRate = sr;
    const double srD = static_cast<double>(sr);

    auto rotAz = [&](double az) -> double { return az - static_cast<double>(yawDeg); };
    auto rotEl = [&](double el) -> double { return std::clamp(el - static_cast<double>(pitchDeg), -40.0, 90.0); };

    switch (mode) {
        case LARRBI_SPATIAL_OFF:
            return;

        // --------------------------------------------------------------------
        // 1. DOLBY ATMOS: Full 7.1.4 Binaural HRIR Renderer + Studio Room ER
        //    (Automatically yields to device HW Atmos / Spatializer when active!)
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_DOLBY_ATMOS: {
            constexpr int kDirectTaps = 1536; // ~32ms @ 48kHz
            constexpr int kAmbTaps = 512;
            std::vector<float> dLL(kDirectTaps, 0.0f), dLR(kDirectTaps, 0.0f), dRL(kDirectTaps, 0.0f), dRR(kDirectTaps, 0.0f);
            std::vector<float> aLL(kAmbTaps, 0.0f), aLR(kAmbTaps, 0.0f), aRL(kAmbTaps, 0.0f), aRR(kAmbTaps, 0.0f);

            // ITU-R BS.2051 7.1.4 Front Bed (L +30, R -30, C 0)
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(+30.0), rotEl(0.0), 2.2), 0, 0.88f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(-30.0), rotEl(0.0), 2.2), 0, 0.0f, 0.88f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(0.0),   rotEl(0.0), 2.2), 0, 0.22f, 0.22f);
            addImageSourceShoeboxBrir(dLL, dLR, dRL, dRR, srD, 7.2, 8.8, 3.6, 30.0, 2.2, 0.28, 0.34, 0.36);
            normalizeTrueStereoIrEnergy(dLL, dLR, dRL, dRR, 0.96f);

            // Surround (Ls/Rs +-110, Lb/Rb +-150) + 4 Overhead Height (Ltf/Rtf +-45/+45, Ltr/Rtr +-135/+45)
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+110.0), rotEl(0.0), 2.2), 0, 0.58f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-110.0), rotEl(0.0), 2.2), 0, 0.0f, 0.58f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+150.0), rotEl(0.0), 2.4), 24, 0.36f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-150.0), rotEl(0.0), 2.4), 24, 0.0f, 0.36f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+45.0),  rotEl(+45.0), 2.4), 48, 0.46f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-45.0),  rotEl(+45.0), 2.4), 48, 0.0f, 0.46f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+135.0), rotEl(+45.0), 2.6), 72, 0.34f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-135.0), rotEl(+45.0), 2.6), 72, 0.0f, 0.34f);
            normalizeTrueStereoIrEnergy(aLL, aLR, aRL, aRR, 0.85f);

            directConv_.buildBank(b.directIr, dLL.data(), dLR.data(), dRL.data(), dRR.data(), kDirectTaps);
            ambientConv_.buildBank(b.ambientIr, aLL.data(), aLR.data(), aRL.data(), aRR.data(), kAmbTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = true;
            b.useFdn = true;
            b.directGain = 0.88f;
            b.centerWeight = 0.25f;
            b.surroundWeight = 0.44f;
            b.heightWeight = 0.32f;
            b.lfeWeight = 0.14f;
            b.fdnWet = 0.09f;
            b.roomScale = 0.95f;
            b.rt60Sec = 0.65f;
            b.dampHz = 7800.0f;
            b.outputTrimLinear = 0.94f;
            b.voicingFilters[0].setLowShelf(srD, 80.0, 1.1, 0.71);
            b.voicingFilters[1].setHighShelf(srD, 12000.0, 0.8, 0.70);
            b.activeVoicingCount = 2;
            break;
        }

        // --------------------------------------------------------------------
        // 2. DOLBY RESONANCE: Physics-Based Image-Source Shoebox 3D Acoustic Room
        //    (11m x 14m x 5.2m) + 7.1.4 Height Elevation + 8-Line Jot-Householder FDN
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_DOLBY_RESONANCE: {
            constexpr int kDirectTaps = 2560; // ~53ms @ 48kHz captures full cinema room ER
            constexpr int kAmbTaps = 768;
            std::vector<float> dLL(kDirectTaps, 0.0f), dLR(kDirectTaps, 0.0f), dRL(kDirectTaps, 0.0f), dRR(kDirectTaps, 0.0f);
            std::vector<float> aLL(kAmbTaps, 0.0f), aLR(kAmbTaps, 0.0f), aRL(kAmbTaps, 0.0f), aRR(kAmbTaps, 0.0f);

            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(+38.0), rotEl(+4.0), 2.5), 0, 0.86f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(-38.0), rotEl(+4.0), 2.5), 0, 0.0f, 0.86f);
            addImageSourceShoeboxBrir(dLL, dLR, dRL, dRR, srD, 11.0, 14.0, 5.2, 38.0, 2.5, 0.44, 0.56, 0.52);
            normalizeTrueStereoIrEnergy(dLL, dLR, dRL, dRR, 0.95f);

            // Tall overhead dome + wide surround array
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+105.0), rotEl(+12.0), 2.5), 0, 0.62f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-105.0), rotEl(+12.0), 2.5), 0, 0.0f, 0.62f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+48.0),  rotEl(+52.0), 2.6), 60, 0.58f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-48.0),  rotEl(+52.0), 2.6), 60, 0.0f, 0.58f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+140.0), rotEl(+52.0), 2.8), 110, 0.44f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-140.0), rotEl(+52.0), 2.8), 110, 0.0f, 0.44f);
            normalizeTrueStereoIrEnergy(aLL, aLR, aRL, aRR, 0.90f);

            directConv_.buildBank(b.directIr, dLL.data(), dLR.data(), dRL.data(), dRR.data(), kDirectTaps);
            ambientConv_.buildBank(b.ambientIr, aLL.data(), aLR.data(), aRL.data(), aRR.data(), kAmbTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = true;
            b.useFdn = true;
            b.directGain = 0.84f;
            b.centerWeight = 0.22f;
            b.surroundWeight = 0.56f;
            b.heightWeight = 0.46f;
            b.lfeWeight = 0.20f;
            b.fdnWet = 0.19f;
            b.roomScale = 1.32f;
            b.rt60Sec = 1.35f;
            b.dampHz = 7200.0f;
            b.outputTrimLinear = 0.89f;
            b.voicingFilters[0].setLowShelf(srD, 82.0, 2.0, 0.72);
            b.voicingFilters[1].setPeakingOrfanidis(srD, 8400.0, 1.3, 1.4);
            b.activeVoicingCount = 2;
            break;
        }

        // --------------------------------------------------------------------
        // 3. DIRAC LIVE: True-Stereo Partitioned FFT FIR Room & Phase Correction
        //    Uses custom user .wav IR when loaded, else built-in mixed-phase reference FIR.
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_DIRAC_LIVE: {
            if (hasCustomWavIr_ && !customWavIr_.ch0.empty()) {
                auto c0 = resampleIrKaiserSinc(customWavIr_.ch0, customWavIr_.sampleRate, sr, TrueStereoPartitionedConvolver::kMaxIrTaps);
                auto c1 = customWavIr_.ch1.empty() ? c0 : resampleIrKaiserSinc(customWavIr_.ch1, customWavIr_.sampleRate, sr, TrueStereoPartitionedConvolver::kMaxIrTaps);
                const int taps = static_cast<int>(c0.size());
                if (customWavIr_.channels == 4 && !customWavIr_.ch2.empty() && !customWavIr_.ch3.empty()) {
                    auto c2 = resampleIrKaiserSinc(customWavIr_.ch2, customWavIr_.sampleRate, sr, TrueStereoPartitionedConvolver::kMaxIrTaps);
                    auto c3 = resampleIrKaiserSinc(customWavIr_.ch3, customWavIr_.sampleRate, sr, TrueStereoPartitionedConvolver::kMaxIrTaps);
                    directConv_.buildBank(b.directIr, c0.data(), c1.data(), c2.data(), c3.data(), taps);
                } else {
                    directConv_.buildBank(b.directIr, c0.data(), nullptr, nullptr, c1.data(), taps);
                }
                b.isCustomFir = true;
                b.customFirTaps = taps;
            } else {
                std::vector<float> hLL, hRR;
                buildDiracReferenceFir(hLL, hRR, srD);
                directConv_.buildBank(b.directIr, hLL.data(), nullptr, nullptr, hRR.data(), static_cast<int>(hLL.size()));
                b.isCustomFir = false;
                b.customFirTaps = static_cast<int>(hLL.size());
            }
            b.hasDirectConv = true;
            b.hasAmbientConv = false;
            b.useFdn = false; // Zero artificial reverb — strict phase-coherent studio neutrality
            b.directGain = 1.0f;
            b.outputTrimLinear = 0.98f;
            break;
        }

        // --------------------------------------------------------------------
        // 4. DTS:X: 7.1 Impulcifer Speaker Array (+-30, 0, LFE, +-110, +-150)
        //    BRIR Virtualization + Dynamic LR4 LFE Sub-Bass Punch + Crisp Sparkle
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_DTS_X: {
            constexpr int kDirectTaps = 1536;
            constexpr int kAmbTaps = 512;
            std::vector<float> dLL(kDirectTaps, 0.0f), dLR(kDirectTaps, 0.0f), dRL(kDirectTaps, 0.0f), dRR(kDirectTaps, 0.0f);
            std::vector<float> aLL(kAmbTaps, 0.0f), aLR(kAmbTaps, 0.0f), aRL(kAmbTaps, 0.0f), aRR(kAmbTaps, 0.0f);

            // Impulcifer 7.1 front bed (+30, -30, 0)
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, +30.0, 0.0, 2.0), 0, 0.90f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, -30.0, 0.0, 2.0), 0, 0.0f, 0.90f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD,   0.0, 0.0, 2.0), 0, 0.20f, 0.20f);
            addImageSourceShoeboxBrir(dLL, dLR, dRL, dRR, srD, 8.2, 9.5, 3.8, 30.0, 2.0, 0.26, 0.30, 0.32);
            normalizeTrueStereoIrEnergy(dLL, dLR, dRL, dRR, 0.96f);

            // Impulcifer 7.1 side (+-110) + rear (+-150) surround bed
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, +110.0, +8.0, 2.0), 0, 0.68f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, -110.0, +8.0, 2.0), 0, 0.0f, 0.68f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, +150.0, +10.0, 2.2), 28, 0.50f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, -150.0, +10.0, 2.2), 28, 0.0f, 0.50f);
            normalizeTrueStereoIrEnergy(aLL, aLR, aRL, aRR, 0.88f);

            directConv_.buildBank(b.directIr, dLL.data(), dLR.data(), dRL.data(), dRR.data(), kDirectTaps);
            ambientConv_.buildBank(b.ambientIr, aLL.data(), aLR.data(), aRL.data(), aRR.data(), kAmbTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = true;
            b.useFdn = true;
            b.directGain = 0.88f;
            b.centerWeight = 0.18f;
            b.surroundWeight = 0.50f;
            b.heightWeight = 0.24f;
            b.lfeWeight = 0.34f; // Tight LR4 LFE authority
            b.fdnWet = 0.09f;
            b.roomScale = 1.02f;
            b.rt60Sec = 0.58f;
            b.dampHz = 9600.0f;
            b.outputTrimLinear = 0.82f; // Headroom-safe for +4.5dB sub & +3.2dB air
            b.voicingFilters[0].setLowShelf(srD, 90.0, 4.4, 0.76);
            b.voicingFilters[1].setPeakingOrfanidis(srD, 280.0, 1.25, -0.8);
            b.voicingFilters[2].setPeakingOrfanidis(srD, 3800.0, 1.20, 1.4);
            b.voicingFilters[3].setHighShelf(srD, 9200.0, 3.2, 0.72);
            b.activeVoicingCount = 4;
            break;
        }

        // --------------------------------------------------------------------
        // 5. MERIDIAN: Oppenheim-Schafer Cepstral Minimum-Phase Apodizing FIR
        //    (Zero Pre-Ringing!) + Warm Nearfield Crossfeed + MQA 36-bit Sync Inspector
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_MERIDIAN: {
            constexpr int kTaps = 256;
            std::vector<float> apodIr;
            // Steep minimum-phase apodizing cutoff at 0.435*fs (~20.8 kHz @ 48k, 19.2 kHz @ 44.1k)
            designApodizingMinPhaseFir(srD, apodIr, kTaps, 0.435);

            // Convolve with gentle British nearfield monitor intimacy (0.24ms low-passed crossfeed)
            std::vector<float> hLL(kTaps, 0.0f), hLR(kTaps, 0.0f), hRL(kTaps, 0.0f), hRR(kTaps, 0.0f);
            const int cfDelay = std::clamp(static_cast<int>(std::llround(0.00025 * srD)), 2, 32);
            Biquad64 cfLp;
            cfLp.setLowPass(srD, 680.0, 0.7071);
            for (int i = 0; i < kTaps; ++i) {
                hLL[i] = apodIr[i] * 0.90f;
                hRR[i] = apodIr[i] * 0.90f;
                const float bled = static_cast<float>(cfLp.processMono(apodIr[i])) * 0.22f;
                if (i + cfDelay < kTaps) {
                    hLR[i + cfDelay] = bled;
                    hRL[i + cfDelay] = bled;
                }
            }
            normalizeTrueStereoIrEnergy(hLL, hLR, hRL, hRR, 0.98f);
            directConv_.buildBank(b.directIr, hLL.data(), hLR.data(), hRL.data(), hRR.data(), kTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = false;
            b.useFdn = false;
            b.useMqaDetector = true;
            b.directGain = 1.0f;
            b.outputTrimLinear = 0.92f;
            b.voicingFilters[0].setLowShelf(srD, 110.0, 1.8, 0.68);
            b.voicingFilters[1].setPeakingOrfanidis(srD, 260.0, 0.95, 0.9);
            b.voicingFilters[2].setHighShelf(srD, 8200.0, -2.1, 0.66);
            b.activeVoicingCount = 3;
            break;
        }

        // --------------------------------------------------------------------
        // 6. THX: 64-Bit TDF-II Reference Linearity + Coherence Dialog Clarity
        //    + SMPTE +-22.5 deg Cinema Screen HRIR + Fletcher-Munson Contour
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_THX: {
            constexpr int kDirectTaps = 1024;
            std::vector<float> dLL(kDirectTaps, 0.0f), dLR(kDirectTaps, 0.0f), dRL(kDirectTaps, 0.0f), dRR(kDirectTaps, 0.0f);
            // SMPTE/THX Cinema front screen angles (+-22.5 deg)
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, +22.5, 0.0, 2.4), 0, 0.92f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, -22.5, 0.0, 2.4), 0, 0.0f, 0.92f);
            addImageSourceShoeboxBrir(dLL, dLR, dRL, dRR, srD, 9.0, 11.0, 4.0, 22.5, 2.4, 0.20, 0.22, 0.24);
            normalizeTrueStereoIrEnergy(dLL, dLR, dRL, dRR, 0.96f);

            directConv_.buildBank(b.directIr, dLL.data(), dLR.data(), dRL.data(), dRR.data(), kDirectTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = false;
            b.useFdn = false;
            b.useFrontDialogLift = true;
            b.dialogLiftGain = 0.24f;
            b.directGain = 0.94f;
            b.outputTrimLinear = 0.90f;
            // 64-bit Harman/THX Cinema Reference Curve + Fletcher-Munson warmth
            b.voicingFilters[0].setLowShelf(srD, 62.0, 1.1, 0.71);
            b.voicingFilters[1].setPeakingOrfanidis(srD, 1600.0, 1.10, 1.6);
            b.voicingFilters[2].setPeakingOrfanidis(srD, 3200.0, 1.25, 1.3);
            b.voicingFilters[3].setHighShelf(srD, 10800.0, 0.5, 0.71);
            b.activeVoicingCount = 4;
            break;
        }

        // --------------------------------------------------------------------
        // 7. SONY 360 REALITY AUDIO: 12-Speaker Spherical 360° Object Dome HRIR
        //    (5 ear-level + 5 upper +35° hemisphere + 2 lower/overhead poles)
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_SONY_360RA: {
            constexpr int kDirectTaps = 1280;
            constexpr int kAmbTaps = 768;
            std::vector<float> dLL(kDirectTaps, 0.0f), dLR(kDirectTaps, 0.0f), dRL(kDirectTaps, 0.0f), dRR(kDirectTaps, 0.0f);
            std::vector<float> aLL(kAmbTaps, 0.0f), aLR(kAmbTaps, 0.0f), aRL(kAmbTaps, 0.0f), aRR(kAmbTaps, 0.0f);

            // Front ear-level + upper front dome speakers
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(+36.0), rotEl(0.0), 2.0), 0, 0.84f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(-36.0), rotEl(0.0), 2.0), 0, 0.0f, 0.84f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(+36.0), rotEl(+35.0), 2.1), 16, 0.30f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(-36.0), rotEl(+35.0), 2.1), 16, 0.0f, 0.30f);
            normalizeTrueStereoIrEnergy(dLL, dLR, dRL, dRR, 0.96f);

            // Spherical 360° surround + upper hemisphere (+35°) + lower floor (-25°)
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+108.0), rotEl(0.0), 2.0), 0, 0.56f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-108.0), rotEl(0.0), 2.0), 0, 0.0f, 0.56f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+108.0), rotEl(+35.0), 2.1), 32, 0.48f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-108.0), rotEl(+35.0), 2.1), 32, 0.0f, 0.48f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+180.0), rotEl(+35.0), 2.2), 56, 0.25f, 0.25f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(+60.0),  rotEl(-25.0), 2.0), 20, 0.24f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, rotAz(-60.0),  rotEl(-25.0), 2.0), 20, 0.0f, 0.24f);
            normalizeTrueStereoIrEnergy(aLL, aLR, aRL, aRR, 0.92f);

            directConv_.buildBank(b.directIr, dLL.data(), dLR.data(), dRL.data(), dRR.data(), kDirectTaps);
            ambientConv_.buildBank(b.ambientIr, aLL.data(), aLR.data(), aRL.data(), aRR.data(), kAmbTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = true;
            b.useFdn = true;
            b.directGain = 0.84f;
            b.centerWeight = 0.20f;
            b.surroundWeight = 0.58f;
            b.heightWeight = 0.42f;
            b.lfeWeight = 0.12f;
            b.fdnWet = 0.12f;
            b.roomScale = 1.12f;
            b.rt60Sec = 0.85f;
            b.dampHz = 9200.0f;
            b.outputTrimLinear = 0.88f;
            b.voicingFilters[0].setLowShelf(srD, 80.0, 0.9, 0.72);
            b.voicingFilters[1].setHighShelf(srD, 12500.0, 1.5, 0.72);
            b.activeVoicingCount = 2;
            break;
        }

        // --------------------------------------------------------------------
        // 8. APPLE SPATIAL HRTF: Front-Stage Binaural HRTF + Head-Pose Rotation
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_APPLE_SPATIAL: {
            constexpr int kDirectTaps = 1024;
            std::vector<float> dLL(kDirectTaps, 0.0f), dLR(kDirectTaps, 0.0f), dRL(kDirectTaps, 0.0f), dRR(kDirectTaps, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(+30.0), rotEl(+5.0), 1.8), 0, 0.90f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(-30.0), rotEl(+5.0), 1.8), 0, 0.0f, 0.90f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, rotAz(0.0),   rotEl(+2.0), 1.8), 0, 0.18f, 0.18f);
            addImageSourceShoeboxBrir(dLL, dLR, dRL, dRR, srD, 5.4, 6.2, 2.9, 30.0, 1.8, 0.22, 0.24, 0.26);
            normalizeTrueStereoIrEnergy(dLL, dLR, dRL, dRR, 0.98f);

            directConv_.buildBank(b.directIr, dLL.data(), dLR.data(), dRL.data(), dRR.data(), kDirectTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = false;
            b.useFdn = true;
            b.directGain = 0.95f;
            b.fdnWet = 0.06f;
            b.roomScale = 0.84f;
            b.rt60Sec = 0.42f;
            b.dampHz = 7600.0f;
            b.outputTrimLinear = 0.93f;
            b.voicingFilters[0].setPeakingOrfanidis(srD, 3000.0, 1.4, 1.1);
            b.voicingFilters[1].setHighShelf(srD, 11500.0, 1.1, 0.70);
            b.activeVoicingCount = 2;
            break;
        }

        // --------------------------------------------------------------------
        // 9. AURO-3D: Three-Layer Vertical 10.1 Array
        //    Ear Layer (5.0 @ 0°) + Height Layer (4.0 @ +30°, 4.5ms delay) + VoG (+90°)
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_AURO_3D: {
            constexpr int kDirectTaps = 2560;
            constexpr int kAmbTaps = 768;
            std::vector<float> dLL(kDirectTaps, 0.0f), dLR(kDirectTaps, 0.0f), dRL(kDirectTaps, 0.0f), dRR(kDirectTaps, 0.0f);
            std::vector<float> aLL(kAmbTaps, 0.0f), aLR(kAmbTaps, 0.0f), aRL(kAmbTaps, 0.0f), aRR(kAmbTaps, 0.0f);

            // Layer 1: Ear-level front speakers + symphonic hall image-source reflections
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, +30.0, 0.0, 2.8), 0, 0.88f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, -30.0, 0.0, 2.8), 0, 0.0f, 0.88f);
            addImageSourceShoeboxBrir(dLL, dLR, dRL, dRR, srD, 13.0, 18.0, 7.5, 30.0, 2.8, 0.42, 0.54, 0.48);
            normalizeTrueStereoIrEnergy(dLL, dLR, dRL, dRR, 0.95f);

            // Layer 2: 4-channel Height Layer (+30° directly above ear layer) + Layer 3: Voice of God (+90° overhead)
            const int hDelay = std::clamp(static_cast<int>(std::llround(0.0045 * srD)), 32, 320); // 4.5ms acoustic vertical coherence
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, +110.0, 0.0, 2.8), 0, 0.48f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, -110.0, 0.0, 2.8), 0, 0.0f, 0.48f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, +30.0, +30.0, 3.0), hDelay, 0.56f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, -30.0, +30.0, 3.0), hDelay, 0.0f, 0.56f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, +110.0, +30.0, 3.0), hDelay + 36, 0.44f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, -110.0, +30.0, 3.0), hDelay + 36, 0.0f, 0.44f);
            // Layer 3: Voice of God (directly overhead zenith +90 deg)
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, 0.0, +90.0, 3.2), hDelay + 72, 0.28f, 0.28f);
            normalizeTrueStereoIrEnergy(aLL, aLR, aRL, aRR, 0.92f);

            directConv_.buildBank(b.directIr, dLL.data(), dLR.data(), dRL.data(), dRR.data(), kDirectTaps);
            ambientConv_.buildBank(b.ambientIr, aLL.data(), aLR.data(), aRL.data(), aRR.data(), kAmbTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = true;
            b.useFdn = true;
            b.directGain = 0.84f;
            b.centerWeight = 0.20f;
            b.surroundWeight = 0.46f;
            b.heightWeight = 0.54f;
            b.heightDelaySamples = hDelay;
            b.fdnWet = 0.21f;
            b.roomScale = 1.42f;
            b.rt60Sec = 1.55f;
            b.dampHz = 9200.0f;
            b.outputTrimLinear = 0.86f;
            b.voicingFilters[0].setPeakingOrfanidis(srD, 165.0, 0.95, 1.0);
            b.voicingFilters[1].setHighShelf(srD, 11500.0, 1.3, 0.68);
            b.activeVoicingCount = 2;
            break;
        }

        // --------------------------------------------------------------------
        // 10. IMAX ENHANCED: Theatrical 7.1.4 + LR4 85Hz LFE + Upward Macro-Dynamics
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_IMAX_ENHANCED: {
            constexpr int kDirectTaps = 2048;
            constexpr int kAmbTaps = 512;
            std::vector<float> dLL(kDirectTaps, 0.0f), dLR(kDirectTaps, 0.0f), dRL(kDirectTaps, 0.0f), dRR(kDirectTaps, 0.0f);
            std::vector<float> aLL(kAmbTaps, 0.0f), aLR(kAmbTaps, 0.0f), aRL(kAmbTaps, 0.0f), aRR(kAmbTaps, 0.0f);

            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, +32.0, +4.0, 3.0), 0, 0.88f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, -32.0, +4.0, 3.0), 0, 0.0f, 0.88f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD,   0.0, +4.0, 3.0), 0, 0.25f, 0.25f);
            addImageSourceShoeboxBrir(dLL, dLR, dRL, dRR, srD, 14.0, 16.0, 7.0, 32.0, 3.0, 0.34, 0.40, 0.40);
            normalizeTrueStereoIrEnergy(dLL, dLR, dRL, dRR, 0.95f);

            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, +105.0, +15.0, 3.0), 0, 0.62f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, -105.0, +15.0, 3.0), 0, 0.0f, 0.62f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, +50.0,  +42.0, 3.2), 40, 0.44f, 0.0f);
            accumulateSpeakerHrir(aLL, aLR, aRL, aRR, synthesize3dHrir(srD, -50.0,  +42.0, 3.2), 40, 0.0f, 0.44f);
            normalizeTrueStereoIrEnergy(aLL, aLR, aRL, aRR, 0.88f);

            directConv_.buildBank(b.directIr, dLL.data(), dLR.data(), dRL.data(), dRR.data(), kDirectTaps);
            ambientConv_.buildBank(b.ambientIr, aLL.data(), aLR.data(), aRL.data(), aRR.data(), kAmbTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = true;
            b.useFdn = true;
            b.useImaxExpander = true;
            b.directGain = 0.86f;
            b.centerWeight = 0.26f;
            b.surroundWeight = 0.48f;
            b.heightWeight = 0.34f;
            b.lfeWeight = 0.38f;
            b.fdnWet = 0.13f;
            b.roomScale = 1.24f;
            b.rt60Sec = 0.95f;
            b.dampHz = 8200.0f;
            b.outputTrimLinear = 0.83f;
            b.voicingFilters[0].setLowShelf(srD, 78.0, 3.8, 0.78);
            b.voicingFilters[1].setPeakingOrfanidis(srD, 2200.0, 1.15, 1.1);
            b.voicingFilters[2].setHighShelf(srD, 9500.0, 1.4, 0.72);
            b.activeVoicingCount = 3;
            break;
        }

        // --------------------------------------------------------------------
        // 11. WAVES Nx: Virtual Studio Control Room Nearfield Monitors (+-30°, 1.6m)
        //     Console Desk Bounce @ 1.8ms + Short Treated Room RT60 (0.28s)
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_WAVES_NX: {
            constexpr int kDirectTaps = 1024;
            std::vector<float> dLL(kDirectTaps, 0.0f), dLR(kDirectTaps, 0.0f), dRL(kDirectTaps, 0.0f), dRR(kDirectTaps, 0.0f);
            // Equilateral triangle nearfield studio monitors (+-30 deg, 1.6m)
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, +30.0, 0.0, 1.6), 0, 0.92f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, -30.0, 0.0, 1.6), 0, 0.0f, 0.92f);
            // Mixing console desk bounce (~1.8 ms, -18 deg elevation)
            const int deskDelay = std::clamp(static_cast<int>(std::llround(0.0018 * srD)), 8, 200);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, +28.0, -18.0, 1.9), deskDelay, 0.14f, 0.0f);
            accumulateSpeakerHrir(dLL, dLR, dRL, dRR, synthesize3dHrir(srD, -28.0, -18.0, 1.9), deskDelay, 0.0f, 0.14f);
            // Acoustically treated mastering room (low reflections)
            addImageSourceShoeboxBrir(dLL, dLR, dRL, dRR, srD, 4.4, 5.2, 2.7, 30.0, 1.6, 0.16, 0.18, 0.22);
            normalizeTrueStereoIrEnergy(dLL, dLR, dRL, dRR, 0.98f);

            directConv_.buildBank(b.directIr, dLL.data(), dLR.data(), dRL.data(), dRR.data(), kDirectTaps);
            b.hasDirectConv = true;
            b.hasAmbientConv = false;
            b.useFdn = true;
            b.directGain = 0.96f;
            b.fdnWet = 0.055f;
            b.roomScale = 0.68f;
            b.rt60Sec = 0.28f;
            b.dampHz = 5600.0f;
            b.outputTrimLinear = 0.95f;
            b.voicingFilters[0].setLowShelf(srD, 85.0, 0.5, 0.71);
            b.voicingFilters[1].setPeakingOrfanidis(srD, 2800.0, 1.35, 0.55);
            b.activeVoicingCount = 2;
            break;
        }

        // --------------------------------------------------------------------
        // 12. BBE SONIC MAXIMIZER: True 3-Band LR4 Progressive Group-Delay Phase Alignment
        // --------------------------------------------------------------------
        case LARRBI_SPATIAL_BBE_SONIC: {
            b.hasDirectConv = false;
            b.hasAmbientConv = false;
            b.useFdn = false;
            b.useBbePhase = true;
            b.directGain = 1.0f;
            b.outputTrimLinear = 0.95f;
            break;
        }
    }
}

// ============================================================================
// Off-Audio-Thread WAV FIR Loader (16/24/32 PCM or 32-bit IEEE Float, 1/2/4 ch)
// ============================================================================
bool SpatialDspEngine::loadFirWav(const char* wavPath) {
    if (wavPath == nullptr || wavPath[0] == '\0') return false;
    std::ifstream file(wavPath, std::ios::binary);
    if (!file.is_open()) return false;

    auto readU32 = [&](uint32_t& out) -> bool {
        uint8_t b[4];
        if (!file.read(reinterpret_cast<char*>(b), 4)) return false;
        out = static_cast<uint32_t>(b[0]) | (static_cast<uint32_t>(b[1]) << 8) |
              (static_cast<uint32_t>(b[2]) << 16) | (static_cast<uint32_t>(b[3]) << 24);
        return true;
    };
    auto readU16 = [&](uint16_t& out) -> bool {
        uint8_t b[2];
        if (!file.read(reinterpret_cast<char*>(b), 2)) return false;
        out = static_cast<uint16_t>(b[0]) | (static_cast<uint16_t>(b[1]) << 8);
        return true;
    };

    char riff[4];
    uint32_t riffSize = 0;
    char wave[4];
    if (!file.read(riff, 4) || std::memcmp(riff, "RIFF", 4) != 0) return false;
    if (!readU32(riffSize)) return false;
    if (!file.read(wave, 4) || std::memcmp(wave, "WAVE", 4) != 0) return false;

    uint16_t audioFormat = 0, numChannels = 0, bitsPerSample = 0;
    uint32_t wavSampleRate = 0;
    std::vector<uint8_t> rawData;

    while (file.good()) {
        char chunkId[4];
        uint32_t chunkSize = 0;
        if (!file.read(chunkId, 4) || !readU32(chunkSize)) break;
        if (std::memcmp(chunkId, "fmt ", 4) == 0 && chunkSize >= 16) {
            uint32_t byteRate = 0;
            uint16_t blockAlign = 0;
            if (!readU16(audioFormat) || !readU16(numChannels) || !readU32(wavSampleRate) ||
                !readU32(byteRate) || !readU16(blockAlign) || !readU16(bitsPerSample)) {
                return false;
            }
            if (chunkSize > 16) file.seekg(chunkSize - 16, std::ios::cur);
        } else if (std::memcmp(chunkId, "data", 4) == 0) {
            const uint32_t safeBytes = std::min<uint32_t>(chunkSize, 4u * 1024u * 1024u);
            rawData.resize(safeBytes);
            if (!file.read(reinterpret_cast<char*>(rawData.data()), safeBytes)) return false;
            break;
        } else {
            file.seekg(chunkSize + (chunkSize & 1u), std::ios::cur);
        }
    }

    if (rawData.empty() || wavSampleRate < 8000 || wavSampleRate > 384000) return false;
    if (numChannels != 1 && numChannels != 2 && numChannels != 4) return false;
    if (audioFormat != 1 && audioFormat != 3) return false; // 1=PCM, 3=IEEE float
    if (bitsPerSample != 16 && bitsPerSample != 24 && bitsPerSample != 32) return false;

    const int bytesPerSample = bitsPerSample / 8;
    const int frameBytes = bytesPerSample * numChannels;
    const int frames = std::min<int>(static_cast<int>(rawData.size()) / frameBytes, 32768);
    if (frames <= 0) return false;

    LoadedWavIr parsed;
    parsed.sampleRate = static_cast<int>(wavSampleRate);
    parsed.channels = numChannels;
    parsed.ch0.resize(frames);
    if (numChannels >= 2) parsed.ch1.resize(frames);
    if (numChannels == 4) {
        parsed.ch2.resize(frames);
        parsed.ch3.resize(frames);
    }

    auto decodeSample = [&](const uint8_t* ptr) -> float {
        if (audioFormat == 3 && bitsPerSample == 32) {
            float f = 0.0f;
            std::memcpy(&f, ptr, 4);
            return std::isfinite(f) ? f : 0.0f;
        }
        if (bitsPerSample == 16) {
            int16_t s = static_cast<int16_t>(ptr[0] | (ptr[1] << 8));
            return static_cast<float>(s) / 32768.0f;
        }
        if (bitsPerSample == 24) {
            int32_t v = static_cast<int32_t>(ptr[0] | (ptr[1] << 8) | (static_cast<int8_t>(ptr[2]) << 16));
            return static_cast<float>(v) / 8388608.0f;
        }
        int32_t v = static_cast<int32_t>(
            ptr[0] | (ptr[1] << 8) | (ptr[2] << 16) | (static_cast<int32_t>(static_cast<int8_t>(ptr[3])) << 24));
        return static_cast<float>(v) / 2147483648.0f;
    };

    for (int f = 0; f < frames; ++f) {
        const uint8_t* base = rawData.data() + f * frameBytes;
        parsed.ch0[f] = decodeSample(base);
        if (numChannels >= 2) parsed.ch1[f] = decodeSample(base + bytesPerSample);
        if (numChannels == 4) {
            parsed.ch2[f] = decodeSample(base + bytesPerSample * 2);
            parsed.ch3[f] = decodeSample(base + bytesPerSample * 3);
        }
    }

    std::lock_guard<std::mutex> lock(controlMutex_);
    customWavIr_ = std::move(parsed);
    hasCustomWavIr_ = true;
    if (targetMode_.load(std::memory_order_relaxed) == LARRBI_SPATIAL_DIRAC_LIVE) {
        rebuildActiveBankLocked();
    }
    return true;
}

void SpatialDspEngine::clearFirWav() {
    std::lock_guard<std::mutex> lock(controlMutex_);
    customWavIr_ = LoadedWavIr{};
    hasCustomWavIr_ = false;
    if (targetMode_.load(std::memory_order_relaxed) == LARRBI_SPATIAL_DIRAC_LIVE) {
        rebuildActiveBankLocked();
    }
}

// ============================================================================
// Real-Time Per-Sample Spatial DSP (ZERO Allocations, ZERO Mutex Locks)
// ============================================================================
void SpatialDspEngine::runModeSample(
    const CompiledModeBank& bank,
    float inL, float inR,
    float& wetL, float& wetR) noexcept {
    // Optional MQA 36-bit sync-word inspection (Meridian mode on lossless PCM)
    if (bank.useMqaDetector) {
        mqaDetector_.inspectStereo(inL, inR);
    }

    // Special case: True 3-band LR4 Phase-Aligned BBE Sonic Maximizer
    if (bank.useBbePhase) {
        float bL = inL, bR = inR;
        bbeProcessor_.processStereo(bL, bR);
        wetL = bL * bank.outputTrimLinear;
        wetR = bR * bank.outputTrimLinear;
        return;
    }

    // 1. Real-time inter-channel coherence estimation (Avendano & Jot 2004)
    pwrL_  += (inL * inL - pwrL_) * cohCoeff_;
    pwrR_  += (inR * inR - pwrR_) * cohCoeff_;
    pwrLR_ += (inL * inR - pwrLR_) * cohCoeff_;
    const float denom = std::sqrt(std::max(1e-12f, pwrL_ * pwrR_));
    const float coh = std::clamp(pwrLR_ / denom, 0.0f, 1.0f);
    coherenceSmooth_ += (coh - coherenceSmooth_) * 0.02f;

    // 2. Phase-coherent LR4 LFE + Direct/Ambient Bed Decomposition
    double lowL, lowR, hiBaseL, hiBaseR;
    lfeXover_.splitStereo(inL, inR, lowL, lowR, hiBaseL, hiBaseR);
    const float lfeMono = static_cast<float>(0.5 * (lowL + lowR));

    // Direct front feed (with coherence-aware center preservation)
    const float mid = 0.5f * (inL + inR);
    const float side = 0.5f * (inL - inR);
    const float directCenter = mid * coherenceSmooth_;
    float dInL = inL;
    float dInR = inR;

    // 3. Direct True-Stereo BRIR / Apodizing / Dirac FIR Convolution
    float outL = dInL;
    float outR = dInR;
    if (bank.hasDirectConv) {
        directConv_.processSample(bank.directIr, dInL, dInR, outL, outR);
    }
    outL *= bank.directGain;
    outR *= bank.directGain;

    // THX / Cinema Center Dialog Presence Lift (isolated to coherent center only)
    if (bank.useFrontDialogLift) {
        const float dlg = static_cast<float>(dialogPresenceFilter_.processMono(directCenter));
        const float lift = (dlg - directCenter) * bank.dialogLiftGain;
        outL += lift;
        outR += lift;
    }

    // 4. Decorrelated Surround & Overhead Height 3D HRIR Convolution
    if (bank.hasAmbientConv) {
        const float ambSeed = side * (1.12f - 0.50f * coherenceSmooth_);
        // Orthogonal Schroeder allpass decorrelation prevents comb filtering
        const float surL = apSurL2_.process(apSurL1_.process( static_cast<float>(hiBaseL) * 0.28f + ambSeed, 0.54f), 0.48f);
        const float surR = apSurR2_.process(apSurR1_.process( static_cast<float>(hiBaseR) * 0.28f - ambSeed, 0.52f), 0.46f);

        // Overhead height band (> 1.65 kHz) with optional vertical acoustic delay (Auro-3D 4.5ms)
        double hLowL, hLowR, hHiL, hHiR;
        heightXover_.splitStereo(surL, surR, hLowL, hLowR, hHiL, hHiR);
        float hgtL = apHgtL_.process(static_cast<float>(hHiL), 0.50f);
        float hgtR = apHgtR_.process(static_cast<float>(hHiR), 0.48f);
        if (bank.heightDelaySamples > 0) {
            heightDelayL_.push(hgtL);
            heightDelayR_.push(hgtR);
            hgtL = heightDelayL_.read(bank.heightDelaySamples);
            hgtR = heightDelayR_.read(bank.heightDelaySamples);
        }

        const float ambFeedL = surL * bank.surroundWeight + hgtL * bank.heightWeight;
        const float ambFeedR = surR * bank.surroundWeight + hgtR * bank.heightWeight;
        float ambOutL = 0.0f, ambOutR = 0.0f;
        ambientConv_.processSample(bank.ambientIr, ambFeedL, ambFeedR, ambOutL, ambOutR);
        outL += ambOutL;
        outR += ambOutR;
    }

    // 5. Phase-Aligned LFE Bass Management Injection
    if (bank.lfeWeight > 0.001f) {
        const float lfeAdd = lfeMono * bank.lfeWeight;
        outL += lfeAdd;
        outR += lfeAdd;
    }

    // 6. 8-Line Jot-Householder Two-Band RT60 Diffuse Room Reverb
    if (bank.useFdn && bank.fdnWet > 0.001f) {
        float revL = 0.0f, revR = 0.0f;
        fdnReverb_.processStereo(outL, outR, revL, revR);
        outL = outL * (1.0f - bank.fdnWet * 0.25f) + revL * bank.fdnWet;
        outR = outR * (1.0f - bank.fdnWet * 0.25f) + revR * bank.fdnWet;
    }

    // 7. IMAX Enhanced Upward Macro-Dynamic Transient Expansion
    if (bank.useImaxExpander) {
        const float mag = std::max(std::fabs(outL), std::fabs(outR));
        imaxFastEnv_ += (mag - imaxFastEnv_) * imaxFastCoeff_;
        imaxSlowEnv_ += (mag - imaxSlowEnv_) * imaxSlowCoeff_;
        const float crest = std::clamp((imaxFastEnv_ - imaxSlowEnv_) * 2.4f, 0.0f, 0.28f);
        const float dynGain = 1.0f + crest; // up to +2.1 dB macro-transient punch
        outL *= dynGain;
        outR *= dynGain;
    }

    // 8. 64-Bit Double-Precision Reference Voicing Cascade (NO pre-EQ hard/soft clipping!)
    if (audioVoicingCount_ > 0) {
        double dL = static_cast<double>(outL);
        double dR = static_cast<double>(outR);
        for (int i = 0; i < audioVoicingCount_; ++i) {
            audioVoicingFilters_[i].processStereo(dL, dR);
        }
        outL = static_cast<float>(dL);
        outR = static_cast<float>(dR);
    }

    wetL = flushDenorm(outL * bank.outputTrimLinear);
    wetR = flushDenorm(outR * bank.outputTrimLinear);
}

// ============================================================================
// Native Multichannel (5.1 / 7.1 / 5.1.4 / 7.1.4) Discrete Binaural Renderer
// Routes real discrete surround & overhead height PCM channels straight into
// the 3D HRIR direct + ambient binaural convolvers without collapsing to stereo!
// ============================================================================
void SpatialDspEngine::runMultichannelSample(
    const CompiledModeBank& bank,
    const float* f, int32_t ch,
    float& wetL, float& wetR) noexcept {
    // Standard Android/Media3/SMPTE channel order:
    // 5.1 (6ch):  FL, FR, FC, LFE, BL/SL, BR/SR
    // 7.1 (8ch):  FL, FR, FC, LFE, BL, BR, SL, SR
    // 5.1.4 (10): FL, FR, FC, LFE, SL, SR, TFL, TFR, TBL, TBR
    // 7.1.4 (12): FL, FR, FC, LFE, BL, BR, SL, SR, TFL, TFR, TBL, TBR
    const float fl  = f[0];
    const float fr  = (ch > 1) ? f[1] : f[0];
    const float fc  = (ch >= 3) ? f[2] : 0.0f;
    const float lfe = (ch >= 4) ? f[3] : 0.0f;
    const float sl  = (ch >= 6) ? f[4] : 0.0f;
    const float srC = (ch >= 6) ? f[5] : 0.0f;
    const float bl  = (ch >= 8) ? f[6] : 0.0f;
    const float br  = (ch >= 8) ? f[7] : 0.0f;
    const float tfl = (ch == 10) ? f[6] : ((ch >= 12) ? f[8]  : 0.0f);
    const float tfr = (ch == 10) ? f[7] : ((ch >= 12) ? f[9]  : 0.0f);
    const float tbl = (ch == 10) ? f[8] : ((ch >= 12) ? f[10] : 0.0f);
    const float tbr = (ch == 10) ? f[9] : ((ch >= 12) ? f[11] : 0.0f);

    const float frontL = fl + fc * 0.7071f;
    const float frontR = fr + fc * 0.7071f;
    const float ambL   = sl * 0.78f + bl * 0.62f + tfl * 0.70f + tbl * 0.56f;
    const float ambR   = srC * 0.78f + br * 0.62f + tfr * 0.70f + tbr * 0.56f;

    float outL = frontL, outR = frontR;
    if (bank.hasDirectConv) {
        directConv_.processSample(bank.directIr, frontL, frontR, outL, outR);
    }
    if (bank.hasAmbientConv) {
        float aL = 0.0f, aR = 0.0f;
        ambientConv_.processSample(bank.ambientIr, ambL, ambR, aL, aR);
        outL += aL;
        outR += aR;
    } else {
        outL += ambL * 0.7071f;
        outR += ambR * 0.7071f;
    }

    // LFE routed phase-coherently into both ears (-3 dB each = unity power)
    const float lfeGain = 0.7071f * (1.0f + bank.lfeWeight * 0.5f);
    outL += lfe * lfeGain;
    outR += lfe * lfeGain;

    if (bank.useFdn && bank.fdnWet > 0.001f) {
        float revL = 0.0f, revR = 0.0f;
        fdnReverb_.processStereo(outL, outR, revL, revR);
        outL = outL * (1.0f - bank.fdnWet * 0.25f) + revL * bank.fdnWet;
        outR = outR * (1.0f - bank.fdnWet * 0.25f) + revR * bank.fdnWet;
    }

    if (audioVoicingCount_ > 0) {
        double dL = static_cast<double>(outL);
        double dR = static_cast<double>(outR);
        for (int i = 0; i < audioVoicingCount_; ++i) {
            audioVoicingFilters_[i].processStereo(dL, dR);
        }
        outL = static_cast<float>(dL);
        outR = static_cast<float>(dR);
    }

    wetL = flushDenorm(outL * bank.outputTrimLinear);
    wetR = flushDenorm(outR * bank.outputTrimLinear);
}

void SpatialDspEngine::runOptiViewSample(float& l, float& r) noexcept {
    double dL = static_cast<double>(l);
    double dR = static_cast<double>(r);

    // 1. Subsonic DC cleanup + subtle studio body & micro-air voicing (64-bit)
    optiSubGuard_.processStereo(dL, dR);
    optiBodyShelf_.processStereo(dL, dR);
    optiAirShelf_.processStereo(dL, dR);

    // 2. Phase-coherent micro-transient air restorer (>5.5 kHz, max +0.8 dB on crisp attack)
    double hpL = dL, hpR = dR;
    optiTransientHp_.processStereo(hpL, hpR);
    const float hpMag = static_cast<float>(0.5 * (std::fabs(hpL) + std::fabs(hpR)));
    optiFastEnv_ += (hpMag - optiFastEnv_) * 0.08f;
    optiSlowEnv_ += (hpMag - optiSlowEnv_) * 0.004f;
    const float microBoost = std::clamp((optiFastEnv_ - optiSlowEnv_) * 1.6f, 0.0f, 0.14f);
    dL += hpL * static_cast<double>(microBoost);
    dR += hpR * static_cast<double>(microBoost);

    // 3. Subtle M/S micro-stage cohesion (+4% side, loudness-compensated -0.35 dB)
    const double mid  = 0.5 * (dL + dR);
    const double side = 0.5 * (dL - dR) * 1.04;
    constexpr double kTrim = 0.9605; // -0.35 dB unity loudness match
    l = flushDenorm(static_cast<float>((mid + side) * kTrim));
    r = flushDenorm(static_cast<float>((mid - side) * kTrim));
}

void SpatialDspEngine::applyBankToAudioState(const CompiledModeBank& bank, bool fullReset) noexcept {
    if (fullReset) {
        directConv_.resetState();
        ambientConv_.resetState();
        fdnReverb_.reset();
        bbeProcessor_.reset();
        lfeXover_.reset();
        heightXover_.reset();
        apSurL1_.reset(); apSurL2_.reset();
        apSurR1_.reset(); apSurR2_.reset();
        apHgtL_.reset();  apHgtR_.reset();
        heightDelayL_.reset(); heightDelayR_.reset();
        dialogPresenceFilter_.reset();
        imaxFastEnv_ = 0.0f;
        imaxSlowEnv_ = 0.0f;
        if (bank.mode != LARRBI_SPATIAL_MERIDIAN) {
            mqaDetector_.reset();
            telMqaDetected_.store(0, std::memory_order_relaxed);
        }
        audioVoicingCount_ = bank.activeVoicingCount;
        for (int i = 0; i < 4; ++i) {
            audioVoicingFilters_[i] = bank.voicingFilters[i];
            audioVoicingFilters_[i].reset();
        }
        if (bank.useFdn) {
            fdnReverb_.configure(bank.sampleRate, bank.roomScale, bank.rt60Sec, bank.dampHz);
        }
    } else {
        audioVoicingCount_ = bank.activeVoicingCount;
        for (int i = 0; i < 4; ++i) {
            audioVoicingFilters_[i] = bank.voicingFilters[i];
        }
        if (bank.useFdn) {
            fdnReverb_.configure(bank.sampleRate, bank.roomScale, bank.rt60Sec, bank.dampHz);
        }
    }
}

// ============================================================================
// Main Real-Time Block Callback (ZERO Heap Allocations, ZERO Mutex Locks)
// ============================================================================
int32_t SpatialDspEngine::process(
    const float* inInterleaved,
    float*       outStereo,
    int32_t      frameCount,
    int32_t      inputChannels) noexcept {
    if (inInterleaved == nullptr || outStereo == nullptr || frameCount <= 0) return 0;

    const auto tStart = std::chrono::steady_clock::now();

    const int32_t pubSlot = activeBankIdx_.load(std::memory_order_acquire);
    const uint32_t pubGen = bankGeneration_.load(std::memory_order_acquire);
    const bool bypassed = targetBypass_.load(std::memory_order_acquire);
    const bool wantOpti = !bypassed && targetOptiView_.load(std::memory_order_acquire);
    const bool hwAtmos = hwAtmosActive_.load(std::memory_order_acquire);

    // Handle lock-free state reset request (track change / seek / reconfigure)
    if (pendingReset_.exchange(false, std::memory_order_acquire)) {
        audioActiveSlot_ = pubSlot;
        audioPinnedSlot_.store(pubSlot, std::memory_order_release);
        audioObservedGen_ = pubGen;
        applyBankToAudioState(banks_[audioActiveSlot_], true);
        optiSubGuard_.reset(); optiAirShelf_.reset();
        optiBodyShelf_.reset(); optiTransientHp_.reset();
        pwrL_ = pwrR_ = 1e-6f; pwrLR_ = 0.0f; coherenceSmooth_ = 0.5f;
        optiFastEnv_ = optiSlowEnv_ = 0.0f;
        phase_ = TransitionPhase::Steady;
        crossfadeGain_ = 0.0f;
        crossfadeStart_ = 0.0f;
        crossfadeTarget_ = 0.0f;
        crossfadePos_ = crossfadeTotal_;
        primeRemaining_ = 0;
        activeSpatialEngaged_ = false;
        optiGain_ = 0.0f;
        optiFadeStart_ = 0.0f;
        optiFadeTarget_ = 0.0f;
        optiFadePos_ = crossfadeTotal_;
        lastWantOpti_ = false;
        telMqaDetected_.store(0, std::memory_order_relaxed);
    }

    const CompiledModeBank& pubBank = banks_[pubSlot];

    // Hardware Dolby Atmos / Android Spatializer awareness:
    // If the phone's own HW Dolby Atmos or Spatializer is actively spatializing,
    // dolby_atmos yields software virtualization so we NEVER double-process audio!
    const bool hwPassthrough = (!bypassed && pubBank.mode == LARRBI_SPATIAL_DOLBY_ATMOS && hwAtmos);
    telHwPassthrough_.store(hwPassthrough ? 1 : 0, std::memory_order_relaxed);

    const bool wantSpatialTarget = !bypassed && (pubBank.mode != LARRBI_SPATIAL_OFF) && !hwPassthrough;

    auto commitTargetBankAtZeroGain = [&](int32_t nextSlot, uint32_t nextGen, bool engageNext) noexcept {
        audioActiveSlot_ = nextSlot;
        audioPinnedSlot_.store(nextSlot, std::memory_order_release);
        audioObservedGen_ = nextGen;
        activeSpatialEngaged_ = engageNext;
        const CompiledModeBank& nextBank = banks_[audioActiveSlot_];
        applyBankToAudioState(nextBank, true);
        if (engageNext) {
            if (nextBank.hasDirectConv || nextBank.hasAmbientConv) {
                // Prime 1 overlap-save FFT block (256 samples = 5.3ms @ 48kHz) at 0 wet gain
                // so the convolver output buffer is populated before ramping in (zero silence dip).
                phase_ = TransitionPhase::PrimeNew;
                primeRemaining_ = TrueStereoPartitionedConvolver::kBlockSize;
                crossfadeGain_ = 0.0f;
                crossfadeStart_ = 0.0f;
                crossfadeTarget_ = 0.0f;
                crossfadePos_ = crossfadeTotal_;
            } else {
                phase_ = TransitionPhase::FadeIn;
                crossfadeGain_ = 0.0f;
                crossfadeStart_ = 0.0f;
                crossfadeTarget_ = 1.0f;
                crossfadePos_ = 0;
            }
        } else {
            phase_ = TransitionPhase::Steady;
            crossfadeGain_ = 0.0f;
            crossfadeStart_ = 0.0f;
            crossfadeTarget_ = 0.0f;
            crossfadePos_ = crossfadeTotal_;
            primeRemaining_ = 0;
        }
    };

    // Detect mode / engagement changes without ever hard-cutting the currently playing mode
    const bool modeChanged = (pubBank.mode != banks_[audioActiveSlot_].mode);
    const bool engageChanged = (wantSpatialTarget != activeSpatialEngaged_);
    if (pubGen != audioObservedGen_ && !modeChanged && !engageChanged) {
        // Same mode, e.g. live head-pose update: seamlessly adopt new IR bank without resetting FDN
        audioActiveSlot_ = pubSlot;
        audioPinnedSlot_.store(pubSlot, std::memory_order_release);
        audioObservedGen_ = pubGen;
    } else if (modeChanged || engageChanged || (pubGen != audioObservedGen_)) {
        if (crossfadeGain_ > 1e-4f) {
            // Phase 1: Fade out the currently active mode smoothly to 0.0 (100% dry)
            // BEFORE swapping banks or resetting any filter/reverb/convolver state!
            if (phase_ != TransitionPhase::FadeOut) {
                phase_ = TransitionPhase::FadeOut;
                crossfadeStart_ = crossfadeGain_;
                crossfadeTarget_ = 0.0f;
                crossfadePos_ = 0;
            }
        } else {
            // Already 100% dry: safe to swap bank & reset state silently
            commitTargetBankAtZeroGain(pubSlot, pubGen, wantSpatialTarget);
        }
    }

    // Independent 25 ms raised-cosine ramp for Dolby OptiView
    if (wantOpti != lastWantOpti_) {
        if (wantOpti && optiGain_ <= 1e-4f) {
            optiSubGuard_.reset();
            optiAirShelf_.reset();
            optiBodyShelf_.reset();
            optiTransientHp_.reset();
            optiFastEnv_ = 0.0f;
            optiSlowEnv_ = 0.0f;
        }
        optiFadeStart_ = optiGain_;
        optiFadeTarget_ = wantOpti ? 1.0f : 0.0f;
        optiFadePos_ = 0;
        lastWantOpti_ = wantOpti;
    }

    const bool optiBusy = (optiFadePos_ < crossfadeTotal_) || (optiGain_ > 1e-4f) || wantOpti;
    const bool spatialBusy = (phase_ != TransitionPhase::Steady) || (crossfadeGain_ > 1e-4f) || activeSpatialEngaged_;

    // Bit-exact zero-overhead passthrough once fully faded out and neutral (2-ch only)
    if (!spatialBusy && !optiBusy && inputChannels == 2) {
        if (inInterleaved != outStereo) {
            std::memcpy(outStereo, inInterleaved, static_cast<size_t>(frameCount) * 2 * sizeof(float));
        }
        audioTransitioning_.store(false, std::memory_order_release);
        telCrossfading_.store(0, std::memory_order_relaxed);
        return 0;
    }

    float blockPeak = 0.0f;
    const float invFadeTotal = 1.0f / static_cast<float>(std::max(1, crossfadeTotal_));

    for (int32_t i = 0; i < frameCount; ++i) {
        // Compute dry stereo reference (ITU-R downmix for multichannel dry reference)
        float dryL = 0.0f, dryR = 0.0f;
        if (inputChannels == 1) {
            dryL = dryR = flushDenorm(inInterleaved[i]);
        } else if (inputChannels == 2) {
            dryL = flushDenorm(inInterleaved[i * 2]);
            dryR = flushDenorm(inInterleaved[i * 2 + 1]);
        } else {
            const float* f = inInterleaved + i * inputChannels;
            const float c = (inputChannels >= 3) ? f[2] * 0.7071f : 0.0f;
            const float sL = (inputChannels >= 6) ? f[4] * 0.5f : 0.0f;
            const float sR = (inputChannels >= 6) ? f[5] * 0.5f : 0.0f;
            dryL = flushDenorm(f[0] + c + sL);
            dryR = flushDenorm(f[1] + c + sR);
        }

        // Advance 2-phase clickless spatial transition state machine
        if (phase_ == TransitionPhase::FadeOut) {
            if (crossfadePos_ < crossfadeTotal_) {
                const float t = static_cast<float>(++crossfadePos_) * invFadeTotal;
                const float smooth = 0.5f * (1.0f - std::cos(static_cast<float>(kPi) * t));
                crossfadeGain_ = crossfadeStart_ + (crossfadeTarget_ - crossfadeStart_) * smooth;
            }
            if (crossfadePos_ >= crossfadeTotal_) {
                // Reached exact 0.0 wet gain -> swap to latest published bank silently!
                const int32_t latestSlot = activeBankIdx_.load(std::memory_order_acquire);
                const uint32_t latestGen = bankGeneration_.load(std::memory_order_acquire);
                const bool latestBypass = targetBypass_.load(std::memory_order_acquire);
                const bool latestHw = hwAtmosActive_.load(std::memory_order_acquire);
                const bool latestHwPass = (!latestBypass && banks_[latestSlot].mode == LARRBI_SPATIAL_DOLBY_ATMOS && latestHw);
                const bool latestWant = !latestBypass && (banks_[latestSlot].mode != LARRBI_SPATIAL_OFF) && !latestHwPass;
                commitTargetBankAtZeroGain(latestSlot, latestGen, latestWant);
            }
        } else if (phase_ == TransitionPhase::FadeIn) {
            if (crossfadePos_ < crossfadeTotal_) {
                const float t = static_cast<float>(++crossfadePos_) * invFadeTotal;
                const float smooth = 0.5f * (1.0f - std::cos(static_cast<float>(kPi) * t));
                crossfadeGain_ = crossfadeStart_ + (crossfadeTarget_ - crossfadeStart_) * smooth;
            }
            if (crossfadePos_ >= crossfadeTotal_) {
                crossfadeGain_ = crossfadeTarget_;
                phase_ = TransitionPhase::Steady;
            }
        }

        const CompiledModeBank& curBank = banks_[audioActiveSlot_];
        float wetL = dryL;
        float wetR = dryR;
        const bool runWet = (curBank.mode != LARRBI_SPATIAL_OFF) &&
            (phase_ == TransitionPhase::PrimeNew ||
             (activeSpatialEngaged_ && crossfadeGain_ > 1e-5f) ||
             (phase_ == TransitionPhase::FadeOut && crossfadeGain_ > 1e-5f));

        if (runWet) {
            if (inputChannels > 2) {
                runMultichannelSample(curBank, inInterleaved + i * inputChannels, inputChannels, wetL, wetR);
            } else {
                runModeSample(curBank, dryL, dryR, wetL, wetR);
            }
        }

        if (phase_ == TransitionPhase::PrimeNew) {
            // Keep output 100% dry during the 256-sample convolver prime, then fade in smoothly
            if (--primeRemaining_ <= 0) {
                phase_ = TransitionPhase::FadeIn;
                crossfadeGain_ = 0.0f;
                crossfadeStart_ = 0.0f;
                crossfadeTarget_ = 1.0f;
                crossfadePos_ = 0;
            }
        }

        const float w = crossfadeGain_;
        float outL = flushDenorm(dryL + (wetL - dryL) * w);
        float outR = flushDenorm(dryR + (wetR - dryR) * w);

        // Advance independent 25 ms OptiView ramp
        if (optiFadePos_ < crossfadeTotal_) {
            const float t = static_cast<float>(++optiFadePos_) * invFadeTotal;
            const float smooth = 0.5f * (1.0f - std::cos(static_cast<float>(kPi) * t));
            optiGain_ = optiFadeStart_ + (optiFadeTarget_ - optiFadeStart_) * smooth;
        } else {
            optiGain_ = optiFadeTarget_;
        }

        if (optiGain_ > 1e-5f) {
            float optiL = outL;
            float optiR = outR;
            runOptiViewSample(optiL, optiR);
            outL = flushDenorm(outL + (optiL - outL) * optiGain_);
            outR = flushDenorm(outR + (optiR - outR) * optiGain_);
        }

        outStereo[i * 2]     = outL;
        outStereo[i * 2 + 1] = outR;

        const float pk = std::max(std::fabs(outL), std::fabs(outR));
        if (pk > blockPeak) blockPeak = pk;
    }

    const bool stillCrossfading = (phase_ != TransitionPhase::Steady) || (optiFadePos_ < crossfadeTotal_);
    const bool stillBusy = stillCrossfading || (crossfadeGain_ > 1e-4f) || (optiGain_ > 1e-4f);
    audioTransitioning_.store(stillBusy, std::memory_order_release);
    telCrossfading_.store(stillCrossfading ? 1 : 0, std::memory_order_relaxed);

    const auto tEnd = std::chrono::steady_clock::now();
    const float micros = std::chrono::duration<float, std::micro>(tEnd - tStart).count();
    telCoherence_.store(coherenceSmooth_, std::memory_order_relaxed);
    telPeakDbfs_.store(blockPeak > 1e-6f ? (20.0f * std::log10(blockPeak)) : -120.0f, std::memory_order_relaxed);
    telMicros_.store(micros, std::memory_order_relaxed);
    if (mqaDetector_.isDetected()) {
        telMqaDetected_.store(1, std::memory_order_relaxed);
    }
    return 1;
}

bool SpatialDspEngine::isActive() const noexcept {
    if (audioTransitioning_.load(std::memory_order_acquire)) {
        return true;
    }
    if (targetBypass_.load(std::memory_order_acquire)) {
        return false;
    }
    const bool modeOn = targetMode_.load(std::memory_order_acquire) != LARRBI_SPATIAL_OFF;
    const bool optiOn = targetOptiView_.load(std::memory_order_acquire);
    const bool hwPass = (targetMode_.load(std::memory_order_acquire) == LARRBI_SPATIAL_DOLBY_ATMOS) &&
                        hwAtmosActive_.load(std::memory_order_acquire);
    return (modeOn && !hwPass) || optiOn || (inputChannels_.load(std::memory_order_relaxed) > 2);
}

void SpatialDspEngine::getTelemetry(SkiftSpatialTelemetry& out) const noexcept {
    const int32_t idx = activeBankIdx_.load(std::memory_order_acquire);
    const CompiledModeBank& bank = banks_[idx];
    out.activeMode          = targetMode_.load(std::memory_order_acquire);
    out.sampleRate          = sampleRate_.load(std::memory_order_relaxed);
    out.inputChannels       = inputChannels_.load(std::memory_order_relaxed);
    out.dolbyOptiView       = targetOptiView_.load(std::memory_order_acquire) ? 1 : 0;
    out.hardwareAtmosActive = hwAtmosActive_.load(std::memory_order_acquire) ? 1 : 0;
    out.hardwarePassthrough = telHwPassthrough_.load(std::memory_order_relaxed);
    out.customFirLoaded     = bank.isCustomFir ? 1 : 0;
    out.firTapCount         = bank.customFirTaps;
    out.mqaSyncDetected     = telMqaDetected_.load(std::memory_order_relaxed);
    out.crossfading         = telCrossfading_.load(std::memory_order_relaxed);
    out.coherenceEstimate   = telCoherence_.load(std::memory_order_relaxed);
    out.headYawDeg          = headYawDeg_.load(std::memory_order_relaxed);
    out.headPitchDeg        = headPitchDeg_.load(std::memory_order_relaxed);
    out.outputPeakDbfs      = telPeakDbfs_.load(std::memory_order_relaxed);
    out.processingMicros    = telMicros_.load(std::memory_order_relaxed);
}

} // namespace skift::spatial

// ============================================================================
// C ABI Exports (shared by Kotlin JNI & Flutter dart:ffi)
// ============================================================================
namespace {
std::atomic<skift::spatial::SpatialDspEngine*> gLastActiveInstance{ nullptr };
}

extern "C" {

void* skift_spatial_create(int32_t sample_rate) {
    auto* eng = new skift::spatial::SpatialDspEngine(sample_rate);
    gLastActiveInstance.store(eng, std::memory_order_release);
    return eng;
}

void skift_spatial_destroy(void* handle) {
    if (!handle) return;
    auto* eng = static_cast<skift::spatial::SpatialDspEngine*>(handle);
    skift::spatial::SpatialDspEngine* expected = eng;
    gLastActiveInstance.compare_exchange_strong(expected, nullptr, std::memory_order_acq_rel);
    delete eng;
}

void skift_spatial_configure(void* handle, int32_t sample_rate, int32_t input_channels) {
    if (!handle) return;
    static_cast<skift::spatial::SpatialDspEngine*>(handle)->configure(sample_rate, input_channels);
}

void skift_spatial_reset(void* handle) {
    if (!handle) return;
    static_cast<skift::spatial::SpatialDspEngine*>(handle)->reset();
}

void skift_spatial_set_mode(void* handle, int32_t mode) {
    if (!handle) return;
    static_cast<skift::spatial::SpatialDspEngine*>(handle)->setMode(mode);
}

void skift_spatial_set_optiview(void* handle, int32_t enabled) {
    if (!handle) return;
    static_cast<skift::spatial::SpatialDspEngine*>(handle)->setOptiView(enabled != 0);
}

void skift_spatial_set_bypass(void* handle, int32_t bypassed) {
    if (!handle) return;
    static_cast<skift::spatial::SpatialDspEngine*>(handle)->setBypass(bypassed != 0);
}

void skift_spatial_set_hw_atmos_active(void* handle, int32_t active) {
    if (!handle) return;
    static_cast<skift::spatial::SpatialDspEngine*>(handle)->setHardwareAtmosActive(active != 0);
}

void skift_spatial_set_head_pose(void* handle, float yaw_deg, float pitch_deg) {
    if (!handle) return;
    static_cast<skift::spatial::SpatialDspEngine*>(handle)->setHeadPose(yaw_deg, pitch_deg);
}

int32_t skift_spatial_load_fir_wav(void* handle, const char* wav_path) {
    if (!handle) return 0;
    return static_cast<skift::spatial::SpatialDspEngine*>(handle)->loadFirWav(wav_path) ? 1 : 0;
}

void skift_spatial_clear_fir_wav(void* handle) {
    if (!handle) return;
    static_cast<skift::spatial::SpatialDspEngine*>(handle)->clearFirWav();
}

int32_t skift_spatial_process(
    void* handle, const float* in_interleaved, float* out_stereo,
    int32_t frame_count, int32_t input_channels) {
    if (!handle) return 0;
    return static_cast<skift::spatial::SpatialDspEngine*>(handle)->process(
        in_interleaved, out_stereo, frame_count, input_channels);
}

int32_t skift_spatial_is_active(void* handle) {
    if (!handle) return 0;
    return static_cast<skift::spatial::SpatialDspEngine*>(handle)->isActive() ? 1 : 0;
}

void skift_spatial_get_telemetry(void* handle, SkiftSpatialTelemetry* out_telemetry) {
    if (!out_telemetry) return;
    std::memset(out_telemetry, 0, sizeof(SkiftSpatialTelemetry));
    if (!handle) return;
    static_cast<skift::spatial::SpatialDspEngine*>(handle)->getTelemetry(*out_telemetry);
}

void* skift_spatial_get_global_instance(void) {
    return gLastActiveInstance.load(std::memory_order_acquire);
}

} // extern "C"
