#pragma once

#include <cstdint>

namespace larrbi {

// Effect Type UUID: a84f3d90-7c12-4b5a-9e21-4c6172726200
static constexpr uint32_t kTypeUuidTimeLow  = 0xa84f3d90u;
static constexpr uint16_t kTypeUuidTimeMid  = 0x7c12u;
static constexpr uint16_t kTypeUuidTimeHi   = 0x4b5au;
static constexpr uint16_t kTypeUuidClockSeq = 0x9e21u;
static constexpr uint8_t  kTypeUuidNode[6]  = {0x4c, 0x61, 0x72, 0x72, 0x62, 0x00};

// Effect Impl UUID: a84f3d90-7c12-4b5a-9e21-4c6172726269 ("Larrbi" in ASCII node)
static constexpr uint32_t kImplUuidTimeLow  = 0xa84f3d90u;
static constexpr uint16_t kImplUuidTimeMid  = 0x7c12u;
static constexpr uint16_t kImplUuidTimeHi   = 0x4b5au;
static constexpr uint16_t kImplUuidClockSeq = 0x9e21u;
static constexpr uint8_t  kImplUuidNode[6]  = {0x4c, 0x61, 0x72, 0x72, 0x62, 0x69};

// Wire protocol commands for EFFECT_CMD_SET_PARAM / EFFECT_CMD_GET_PARAM
static constexpr uint32_t kParamStageWord  = 0x4C520001u; // param=[cmd, wordIdx], val=[lo16, hi16]
static constexpr uint32_t kParamCommit     = 0x4C520002u; // param=[cmd, wordCount], val=[version, flags]
static constexpr uint32_t kParamFullPacket = 0x4C520003u; // param=[cmd], val=raw uint32_t words
static constexpr uint32_t kParamGetInfo    = 0x4C520010u; // GET_PARAM: returns [version, sampleRate, activeFlag, pitchEnabled]

static constexpr uint16_t kProtocolVersion   = 1u;
static constexpr uint32_t kMaxGraphicBands   = 31u;
static constexpr uint32_t kMaxAutoEqIsoBands = 10u;
static constexpr uint32_t kMaxParametricBands = 32u;
static constexpr uint32_t kMaxAutoEqFilters  = 16u;

// Fixed word indices in the flat 32-bit word wire buffer:
//   0..3    : header/flags/counts/pitchFactor
//   4..43   : 40 scalar floats
//   44..74  : 31 graphic EQ gain floats
//   75..84  : 10 AutoEQ ISO fallback gain floats
//   85..212 : 32 parametric EQ bands * 4 words (freqHz, gainDb, q, packedMeta)
//   213..276: 16 AutoEQ parametric filters * 4 words
static constexpr uint32_t kWordFlags           = 0u;
static constexpr uint32_t kWordEnums           = 1u;
static constexpr uint32_t kWordCounts          = 2u;
static constexpr uint32_t kWordPitchFactor     = 3u;
static constexpr uint32_t kWordScalarsStart    = 4u;
static constexpr uint32_t kWordGraphicStart    = 44u;
static constexpr uint32_t kWordAutoEqIsoStart  = 75u;
static constexpr uint32_t kWordParametricStart = 85u;
static constexpr uint32_t kWordAutoEqFiltStart = 213u;
static constexpr uint32_t kWordMonoBassHz      = 277u;
static constexpr uint32_t kWordStereoExpander  = 278u;
static constexpr uint32_t kWordCenterFocusDb   = 279u;
static constexpr uint32_t kWordCrossfeedLevel  = 280u;
static constexpr uint32_t kTotalPacketWords    = 281u;
static constexpr uint32_t kMaxStagingWords     = 288u;

// Bit masks for kWordFlags
enum FlagBits : uint32_t {
    kFlagMasterBypass        = 1u << 0,
    kFlagLiveBroadcastBypass = 1u << 1,
    kFlagDelayPingPong       = 1u << 2,
    kFlagToneEnabled         = 1u << 3,
    kFlagSpatial8d           = 1u << 4,
    kFlagMonoDownmix         = 1u << 5,
    kFlagSwapChannels        = 1u << 6,
    kFlagEqEnabled           = 1u << 7,
    kFlagEqModeParametric    = 1u << 8,
    kFlagLimiterEnabled      = 1u << 9,
    kFlagMonoModeShift       = 10u, // 2 bits: 0=sum, 1=left, 2=right
};

// Enum IDs packed into kWordEnums
enum ReverbSpaceId : uint8_t {
    kReverbHall      = 0,
    kReverbRoom      = 1,
    kReverbCathedral = 2,
    kReverbPlate     = 3,
    kReverbSpring    = 4,
    kReverbReverse   = 5,
};

enum StutterShapeId : uint8_t {
    kStutterSquare   = 0,
    kStutterSine     = 1,
    kStutterSaw      = 2,
    kStutterTriangle = 3,
};

enum SweepFilterId : uint8_t {
    kFilterOff = 0,
    kFilterLp  = 1,
    kFilterHp  = 2,
    kFilterBp  = 3,
};

enum BandFilterTypeId : uint8_t {
    kBandPeaking   = 0,
    kBandLowShelf  = 1,
    kBandHighShelf = 2,
    kBandLowPass   = 3,
    kBandHighPass  = 4,
    kBandBandPass  = 5,
};

enum BandChannelId : uint8_t {
    kChanStereo = 0,
    kChanLeft   = 1,
    kChanRight  = 2,
};

} // namespace larrbi
