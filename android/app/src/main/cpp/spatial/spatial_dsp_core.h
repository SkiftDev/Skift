#pragma once

#include "spatial_dsp_abi.h"
#include "spatial_math.h"

#include <array>
#include <atomic>
#include <cstdint>
#include <mutex>
#include <vector>

namespace skift::spatial {

// ============================================================================
// Schroeder Allpass Decorrelator (for orthogonal surround/height beds)
// ============================================================================
struct AllpassFilterF {
    static constexpr int kMaxDelay = 1024;
    std::array<float, kMaxDelay> buf{};
    int len = 37;
    int idx = 0;

    void configure(int delaySamples) noexcept {
        len = std::clamp(delaySamples, 4, kMaxDelay - 1);
        if (idx >= len) idx = 0;
    }

    void reset() noexcept {
        buf.fill(0.0f);
        idx = 0;
    }

    inline float process(float x, float g) noexcept {
        const float d = buf[idx];
        const float v = flushDenorm(x - g * d);
        buf[idx] = v;
        if (++idx >= len) idx = 0;
        return flushDenorm(d + g * v);
    }
};

// ============================================================================
// Fixed-Capacity Circular Delay Line (Zero-Allocation)
// ============================================================================
struct DelayLineF {
    static constexpr int kMaxLen = 2048; // > 42ms @ 48kHz, > 10ms @ 192kHz
    std::array<float, kMaxLen> buf{};
    int writeIdx = 0;

    void reset() noexcept {
        buf.fill(0.0f);
        writeIdx = 0;
    }

    inline void push(float x) noexcept {
        buf[writeIdx] = x;
        if (++writeIdx >= kMaxLen) writeIdx = 0;
    }

    inline float read(int delaySamples) const noexcept {
        const int d = std::clamp(delaySamples, 1, kMaxLen - 1);
        int r = writeIdx - d;
        if (r < 0) r += kMaxLen;
        return buf[r];
    }
};

// ============================================================================
// 8-Line Jot-Householder Two-Band RT60 Diffuse FDN Reverb (Zero-Allocation)
// ============================================================================
class JotFdnReverb {
public:
    static constexpr int kLines = 8;
    static constexpr int kMaxLineCap = 12288; // Supports up to 192kHz cathedral scale

    void configure(double sampleRate, double roomScale, double rt60Sec, double dampHz) noexcept;
    void reset() noexcept;
    inline void processStereo(float inL, float inR, float& outL, float& outR) noexcept;

private:
    static constexpr int kBasePrime48k[kLines] = {
        911, 1187, 1451, 1759, 2081, 2417, 2791, 3181
    };

    std::array<std::array<float, kMaxLineCap>, kLines> bufs_{};
    std::array<int, kLines> lengths_{};
    std::array<int, kLines> idx_{};
    std::array<float, kLines> gains_{};
    std::array<float, kLines> lpState_{};
    float dampCoeff_ = 0.5f;
    bool enabled_ = false;
};

// ============================================================================
// True 3-Band Linkwitz-Riley Phase-Aligned BBE Sonic Maximizer
// ============================================================================
class BbePhaseProcessor {
public:
    void configure(double sampleRate) noexcept;
    void reset() noexcept;
    void processStereo(float& l, float& r) noexcept;

private:
    Lr4Crossover64 xoverLowMid_;   // 150 Hz LR4
    Lr4Crossover64 xoverMidHigh_;  // 1200 Hz LR4
    DelayLineF delayLowL_, delayLowR_;
    DelayLineF delayMidL_, delayMidR_;
    int lowDelaySamples_ = 120;    // +2.5 ms group-delay alignment
    int midDelaySamples_ = 24;     // +0.5 ms group-delay alignment
    float envLow_ = 0.0f;
    float envHigh_ = 0.0f;
    float atkCoeff_ = 0.01f;
    float relCoeff_ = 0.0005f;
};

// ============================================================================
// Per-Mode Compiled Acoustic Preset (Built Off-Audio-Thread, Swapped Lock-Free)
// ============================================================================
struct CompiledModeBank {
    int32_t mode = LARRBI_SPATIAL_OFF;
    int32_t sampleRate = 48000;
    bool hasDirectConv = false;
    bool hasAmbientConv = false;
    bool useFdn = false;
    bool useBbePhase = false;
    bool useImaxExpander = false;
    bool useMqaDetector = false;
    bool useFrontDialogLift = false;
    bool isCustomFir = false;
    int  customFirTaps = 0;

    // Upmix / Bed Weights
    float directGain = 1.0f;
    float centerWeight = 0.0f;
    float surroundWeight = 0.0f;
    float heightWeight = 0.0f;
    float lfeWeight = 0.0f;
    float fdnWet = 0.0f;
    float roomScale = 1.0f;
    float rt60Sec = 0.5f;
    float dampHz = 7000.0f;
    float dialogLiftGain = 0.0f;
    float outputTrimLinear = 1.0f;
    int   heightDelaySamples = 0;

    // 64-bit Reference Voicing / Fletcher-Munson / THX / LFE Polish Filters
    std::array<Biquad64, 4> voicingFilters{};
    int activeVoicingCount = 0;

    // Partitioned Convolution Spectra
    TrueStereoPartitionedConvolver::IrBank directIr;
    TrueStereoPartitionedConvolver::IrBank ambientIr;
};

// ============================================================================
// Main Real-Time Native Spatial Audio DSP Engine
// ============================================================================
class SpatialDspEngine {
public:
    explicit SpatialDspEngine(int32_t sampleRate = 48000);
    ~SpatialDspEngine() = default;

    // Control API (may be called from Dart FFI or Kotlin UI thread)
    void configure(int32_t sampleRate, int32_t inputChannels);
    void reset();
    void setMode(int32_t mode);
    void setOptiView(bool enabled);
    void setBypass(bool bypassed);
    void setHardwareAtmosActive(bool active);
    void setHeadPose(float yawDeg, float pitchDeg);

    // Off-audio-thread .wav FIR loader for Dirac Live / custom BRIR
    bool loadFirWav(const char* wavPath);
    void clearFirWav();

    // Real-time audio thread callback (ZERO heap allocs, ZERO mutex locks)
    int32_t process(
        const float* inInterleaved,
        float*       outStereo,
        int32_t      frameCount,
        int32_t      inputChannels) noexcept;

    bool isActive() const noexcept;
    void getTelemetry(SkiftSpatialTelemetry& out) const noexcept;

private:
    static constexpr int kWorkBlockMax = 4096;

    // Offline preset synthesis (runs under controlMutex_, swaps activeBankIdx_ atomically)
    void rebuildActiveBankLocked();
    void buildBankForMode(CompiledModeBank& bank, int32_t mode, int32_t sr, float yawDeg, float pitchDeg);
    void addImageSourceShoeboxBrir(
        std::vector<float>& hLL, std::vector<float>& hLR,
        std::vector<float>& hRL, std::vector<float>& hRR,
        double sr, double roomW, double roomL, double roomH,
        double speakerAzDeg, double speakerDistM,
        double wallReflect, double ceilingReflect,
        double extraGain);
    void buildDiracReferenceFir(
        std::vector<float>& hLL, std::vector<float>& hRR, double sr);
    void configureOptiViewFilters(double sr) noexcept;

    // Real-time helpers (audio thread only)
    void applyBankToAudioState(const CompiledModeBank& bank, bool fullReset) noexcept;
    void runModeSample(
        const CompiledModeBank& bank,
        float inL, float inR,
        float& wetL, float& wetR) noexcept;
    void runMultichannelSample(
        const CompiledModeBank& bank,
        const float* frameIn, int32_t channels,
        float& wetL, float& wetR) noexcept;
    void runOptiViewSample(float& l, float& r) noexcept;

    // Atomic control state (lock-free read on audio thread)
    std::atomic<int32_t> targetMode_{ LARRBI_SPATIAL_OFF };
    std::atomic<bool>    targetOptiView_{ false };
    std::atomic<bool>    targetBypass_{ false };
    std::atomic<bool>    hwAtmosActive_{ false };
    std::atomic<float>   headYawDeg_{ 0.0f };
    std::atomic<float>   headPitchDeg_{ 0.0f };
    std::atomic<int32_t> sampleRate_{ 48000 };
    std::atomic<int32_t> inputChannels_{ 2 };
    std::atomic<bool>    pendingReset_{ false };

    // 4-slot lock-free bank pool (control thread never overwrites active or audio-pinned slot)
    static constexpr int kBankSlots = 4;
    std::array<CompiledModeBank, kBankSlots> banks_{};
    std::atomic<int32_t>  activeBankIdx_{ 0 };
    std::atomic<int32_t>  audioPinnedSlot_{ 0 };
    std::atomic<uint32_t> bankGeneration_{ 0 };
    uint32_t audioObservedGen_ = 0;
    int32_t  audioActiveSlot_ = 0;
    bool     activeSpatialEngaged_ = false;

    // Control-thread serialization for rebuilding IR banks / loading WAVs
    std::mutex controlMutex_;
    LoadedWavIr customWavIr_{};
    bool hasCustomWavIr_ = false;

    // Audio-thread DSP state (touched ONLY on audio thread)
    TrueStereoPartitionedConvolver directConv_;
    TrueStereoPartitionedConvolver ambientConv_;
    JotFdnReverb fdnReverb_;
    BbePhaseProcessor bbeProcessor_;
    MqaSyncDetector mqaDetector_;

    // Coherence upmixer & LR4 crossover state
    Lr4Crossover64 lfeXover_;
    Lr4Crossover64 heightXover_;
    AllpassFilterF apSurL1_, apSurL2_, apSurR1_, apSurR2_;
    AllpassFilterF apHgtL_, apHgtR_;
    DelayLineF     heightDelayL_, heightDelayR_;
    Biquad64       dialogPresenceFilter_;
    std::array<Biquad64, 4> audioVoicingFilters_{};
    int            audioVoicingCount_ = 0;

    // Coherence estimator state
    float pwrL_ = 1e-6f;
    float pwrR_ = 1e-6f;
    float pwrLR_ = 0.0f;
    float coherenceSmooth_ = 0.5f;
    float cohCoeff_ = 0.002f;

    // IMAX upward dynamic expander state
    float imaxFastEnv_ = 0.0f;
    float imaxSlowEnv_ = 0.0f;
    float imaxFastCoeff_ = 0.05f;
    float imaxSlowCoeff_ = 0.001f;

    // Dolby OptiView 64-bit phase-coherent micro-detail state
    Biquad64 optiSubGuard_;
    Biquad64 optiAirShelf_;
    Biquad64 optiBodyShelf_;
    Biquad64 optiTransientHp_;
    float    optiFastEnv_ = 0.0f;
    float    optiSlowEnv_ = 0.0f;

    // Clickless 2-phase 25 ms raised-cosine crossfade state (FadeOut old -> zero-gain reset/prime -> FadeIn new)
    enum class TransitionPhase : int32_t { Steady = 0, FadeOut = 1, PrimeNew = 2, FadeIn = 3 };
    TransitionPhase phase_ = TransitionPhase::Steady;
    float crossfadeGain_ = 0.0f;     // 0 = dry, 1 = active spatial wet
    float crossfadeTarget_ = 0.0f;
    float crossfadeStart_ = 0.0f;
    int   crossfadePos_ = 1200;
    int   crossfadeTotal_ = 1200;    // 25 ms @ 48 kHz
    int   primeRemaining_ = 0;

    // Independent 25 ms raised-cosine ramp for Dolby OptiView micro-detail layer
    float optiGain_ = 0.0f;
    float optiFadeStart_ = 0.0f;
    float optiFadeTarget_ = 0.0f;
    int   optiFadePos_ = 1200;
    bool  lastWantOpti_ = false;
    std::atomic<bool> audioTransitioning_{ false };

    // Live telemetry atomics (written lock-free on audio thread)
    std::atomic<float>   telCoherence_{ 0.0f };
    std::atomic<float>   telPeakDbfs_{ -120.0f };
    std::atomic<float>   telMicros_{ 0.0f };
    std::atomic<int32_t> telMqaDetected_{ 0 };
    std::atomic<int32_t> telCrossfading_{ 0 };
    std::atomic<int32_t> telHwPassthrough_{ 0 };
};

} // namespace skift::spatial
