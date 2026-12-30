#include "audio_effect_abi.h"
#include "larrbi_dsp_native.h"
#include "larrbi_param_protocol.h"

#include <atomic>
#include <cerrno>
#include <cstring>
#include <new>
#include <vector>

#ifdef __ANDROID__
#include <android/log.h>
#define LARRBI_LOGI(...) __android_log_print(ANDROID_LOG_INFO,  "LarrbiRootDSP", __VA_ARGS__)
#define LARRBI_LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "LarrbiRootDSP", __VA_ARGS__)
#else
#define LARRBI_LOGI(...) do {} while (0)
#define LARRBI_LOGE(...) do {} while (0)
#endif

namespace {

static const effect_descriptor_t kLarrbiDescriptor = {
    // type UUID: a84f3d90-7c12-4b5a-9e21-4c6172726200
    {
        larrbi::kTypeUuidTimeLow,
        larrbi::kTypeUuidTimeMid,
        larrbi::kTypeUuidTimeHi,
        larrbi::kTypeUuidClockSeq,
        {
            larrbi::kTypeUuidNode[0], larrbi::kTypeUuidNode[1], larrbi::kTypeUuidNode[2],
            larrbi::kTypeUuidNode[3], larrbi::kTypeUuidNode[4], larrbi::kTypeUuidNode[5],
        }
    },
    // impl UUID: a84f3d90-7c12-4b5a-9e21-4c6172726269
    {
        larrbi::kImplUuidTimeLow,
        larrbi::kImplUuidTimeMid,
        larrbi::kImplUuidTimeHi,
        larrbi::kImplUuidClockSeq,
        {
            larrbi::kImplUuidNode[0], larrbi::kImplUuidNode[1], larrbi::kImplUuidNode[2],
            larrbi::kImplUuidNode[3], larrbi::kImplUuidNode[4], larrbi::kImplUuidNode[5],
        }
    },
    EFFECT_CONTROL_API_VERSION,
    EFFECT_FLAG_TYPE_INSERT | EFFECT_FLAG_INSERT_LAST | EFFECT_FLAG_VOLUME_NONE | EFFECT_FLAG_DEVICE_IND,
    25,  // cpuLoad (0.1 MIPS units estimate)
    12,  // memoryUsage (KB estimate)
    "Larrbi Sound Lab Root DSP",
    "Larrbi Audio"
};

static bool uuidEquals(const effect_uuid_t* a, const effect_uuid_t* b) {
    return a && b && std::memcmp(a, b, sizeof(effect_uuid_t)) == 0;
}

struct LarrbiEffectContext {
    const struct effect_interface_s* itfe = nullptr;
    effect_config_t config{};
    int32_t sessionId = 0;
    int32_t ioId = 0;
    std::atomic<bool> enabled{false};

    // Double-buffered lock-free parameter handoff (command thread -> real-time process thread)
    larrbi::DspSnapshot pendingSlots[2]{};
    std::atomic<uint32_t> writeSlot{0};
    std::atomic<uint32_t> publishedSeq{0};
    uint32_t appliedSeq = 0;

    // Staging buffer for chunked @UnsupportedAppUsage setParameter(int[], short[])
    uint32_t stagingWords[larrbi::kMaxStagingWords]{};

    // Real-time DSP engine + pre-allocated scratch buffers (never allocate in process())
    larrbi::LarrbiNativeDsp dsp{};
    std::vector<float> scratchIn;
    std::vector<float> scratchOut;

    LarrbiEffectContext() : scratchIn(8192, 0.0f), scratchOut(8192, 0.0f) {
        config.inputCfg.samplingRate = 48000;
        config.inputCfg.channels = AUDIO_CHANNEL_OUT_STEREO;
        config.inputCfg.format = AUDIO_FORMAT_PCM_FLOAT;
        config.inputCfg.accessMode = EFFECT_BUFFER_ACCESS_READ;
        config.inputCfg.mask = EFFECT_CONFIG_ALL;

        config.outputCfg.samplingRate = 48000;
        config.outputCfg.channels = AUDIO_CHANNEL_OUT_STEREO;
        config.outputCfg.format = AUDIO_FORMAT_PCM_FLOAT;
        config.outputCfg.accessMode = EFFECT_BUFFER_ACCESS_WRITE;
        config.outputCfg.mask = EFFECT_CONFIG_ALL;
    }

    void publishSnapshot(const larrbi::DspSnapshot& snap) {
        uint32_t slot = writeSlot.load(std::memory_order_relaxed) ^ 1u;
        pendingSlots[slot] = snap;
        writeSlot.store(slot, std::memory_order_release);
        publishedSeq.fetch_add(1u, std::memory_order_release);
    }

    void syncParamsOnAudioThread() {
        uint32_t seq = publishedSeq.load(std::memory_order_acquire);
        if (seq != appliedSeq) {
            uint32_t slot = writeSlot.load(std::memory_order_acquire);
            dsp.applyParams(pendingSlots[slot]);
            appliedSeq = seq;
        }
    }
};

static int32_t larrbiProcess(effect_handle_t self,
                             audio_buffer_t* inBuffer,
                             audio_buffer_t* outBuffer) {
    auto* ctx = reinterpret_cast<LarrbiEffectContext*>(self);
    if (!ctx || !inBuffer || !outBuffer || !inBuffer->raw || !outBuffer->raw) {
        return -EINVAL;
    }
    if (!ctx->enabled.load(std::memory_order_acquire)) {
        return -ENODATA;
    }

    ctx->syncParamsOnAudioThread();

    const size_t frames = inBuffer->frameCount;
    if (frames == 0) return 0;

    const bool accumulate = (ctx->config.outputCfg.accessMode == EFFECT_BUFFER_ACCESS_ACCUMULATE);
    const uint8_t fmt = ctx->config.inputCfg.format;
    const bool isMono = (ctx->config.inputCfg.channels == AUDIO_CHANNEL_OUT_MONO);

    if (fmt == AUDIO_FORMAT_PCM_FLOAT) {
        if (!isMono) {
            ctx->dsp.processStereoInterleaved(outBuffer->f32, inBuffer->f32, frames, accumulate);
            return 0;
        }
        // Mono float fallback: process in bounded chunks through stereo DSP
        size_t offset = 0;
        const size_t chunkMax = ctx->scratchIn.size() / 2;
        while (offset < frames) {
            size_t n = std::min(frames - offset, chunkMax);
            for (size_t i = 0; i < n; ++i) {
                float s = inBuffer->f32[offset + i];
                ctx->scratchIn[i * 2] = s;
                ctx->scratchIn[i * 2 + 1] = s;
            }
            ctx->dsp.processStereoInterleaved(ctx->scratchOut.data(), ctx->scratchIn.data(), n, false);
            for (size_t i = 0; i < n; ++i) {
                float m = 0.5f * (ctx->scratchOut[i * 2] + ctx->scratchOut[i * 2 + 1]);
                if (accumulate) outBuffer->f32[offset + i] += m;
                else            outBuffer->f32[offset + i]  = m;
            }
            offset += n;
        }
        return 0;
    }

    if (fmt == AUDIO_FORMAT_PCM_16_BIT) {
        constexpr float kInv32768 = 1.0f / 32768.0f;
        size_t offset = 0;
        const size_t chunkMax = ctx->scratchIn.size() / 2;
        while (offset < frames) {
            size_t n = std::min(frames - offset, chunkMax);
            if (!isMono) {
                for (size_t i = 0; i < n * 2; ++i) {
                    ctx->scratchIn[i] = static_cast<float>(inBuffer->s16[offset * 2 + i]) * kInv32768;
                }
            } else {
                for (size_t i = 0; i < n; ++i) {
                    float s = static_cast<float>(inBuffer->s16[offset + i]) * kInv32768;
                    ctx->scratchIn[i * 2] = s;
                    ctx->scratchIn[i * 2 + 1] = s;
                }
            }
            ctx->dsp.processStereoInterleaved(ctx->scratchOut.data(), ctx->scratchIn.data(), n, false);
            if (!isMono) {
                for (size_t i = 0; i < n * 2; ++i) {
                    float f = larrbi::clampf(ctx->scratchOut[i], -1.0f, 1.0f);
                    int32_t q = static_cast<int32_t>(std::lrint(f * 32767.0f));
                    if (accumulate) q += outBuffer->s16[offset * 2 + i];
                    if (q > 32767) q = 32767;
                    if (q < -32768) q = -32768;
                    outBuffer->s16[offset * 2 + i] = static_cast<int16_t>(q);
                }
            } else {
                for (size_t i = 0; i < n; ++i) {
                    float f = larrbi::clampf(0.5f * (ctx->scratchOut[i * 2] + ctx->scratchOut[i * 2 + 1]), -1.0f, 1.0f);
                    int32_t q = static_cast<int32_t>(std::lrint(f * 32767.0f));
                    if (accumulate) q += outBuffer->s16[offset + i];
                    if (q > 32767) q = 32767;
                    if (q < -32768) q = -32768;
                    outBuffer->s16[offset + i] = static_cast<int16_t>(q);
                }
            }
            offset += n;
        }
        return 0;
    }

    return -EINVAL;
}

static int32_t handleSetParam(LarrbiEffectContext* ctx, const effect_param_t* p, uint32_t cmdSize) {
    if (!p || cmdSize < sizeof(effect_param_t) + 4) return -EINVAL;
    if (p->psize < 4) return -EINVAL;

    uint32_t paddedPsize = ((p->psize - 1u) / 4u + 1u) * 4u;
    if (sizeof(effect_param_t) + paddedPsize + p->vsize > cmdSize) return -EINVAL;

    const auto* pData = reinterpret_cast<const uint8_t*>(p->data);
    uint32_t cmd = 0;
    std::memcpy(&cmd, pData, sizeof(uint32_t));
    const uint8_t* vData = pData + paddedPsize;

    if (cmd == larrbi::kParamStageWord) {
        if (p->psize < 8 || p->vsize < 4) return -EINVAL;
        uint32_t wordIdx = 0;
        uint32_t wordVal = 0;
        std::memcpy(&wordIdx, pData + 4, sizeof(uint32_t));
        std::memcpy(&wordVal, vData, sizeof(uint32_t));
        if (wordIdx >= larrbi::kMaxStagingWords) return -EINVAL;
        ctx->stagingWords[wordIdx] = wordVal;
        return 0;
    }

    if (cmd == larrbi::kParamCommit) {
        if (p->psize < 8 || p->vsize < 4) return -EINVAL;
        uint32_t wordCount = 0;
        uint16_t version = 0;
        std::memcpy(&wordCount, pData + 4, sizeof(uint32_t));
        std::memcpy(&version, vData, sizeof(uint16_t));
        if (version != larrbi::kProtocolVersion || wordCount > larrbi::kMaxStagingWords) {
            return -EINVAL;
        }
        auto snap = larrbi::DspSnapshot::fromWireWords(ctx->stagingWords, wordCount);
        ctx->publishSnapshot(snap);
        return 0;
    }

    if (cmd == larrbi::kParamFullPacket) {
        uint32_t wordCount = p->vsize / 4u;
        if (wordCount == 0 || wordCount > larrbi::kMaxStagingWords) return -EINVAL;
        std::memcpy(ctx->stagingWords, vData, wordCount * 4u);
        auto snap = larrbi::DspSnapshot::fromWireWords(ctx->stagingWords, wordCount);
        ctx->publishSnapshot(snap);
        return 0;
    }

    return -EINVAL;
}

static int32_t larrbiCommand(effect_handle_t self,
                             uint32_t cmdCode,
                             uint32_t cmdSize,
                             void* pCmdData,
                             uint32_t* replySize,
                             void* pReplyData) {
    auto* ctx = reinterpret_cast<LarrbiEffectContext*>(self);
    if (!ctx) return -EINVAL;

    switch (cmdCode) {
        case EFFECT_CMD_INIT: {
            if (!pReplyData || !replySize || *replySize < sizeof(int32_t)) return -EINVAL;
            *static_cast<int32_t*>(pReplyData) = 0;
            *replySize = sizeof(int32_t);
            return 0;
        }

        case EFFECT_CMD_SET_CONFIG: {
            if (!pCmdData || cmdSize != sizeof(effect_config_t) ||
                !pReplyData || !replySize || *replySize < sizeof(int32_t)) {
                return -EINVAL;
            }
            const auto* cfg = static_cast<const effect_config_t*>(pCmdData);
            int32_t status = 0;

            if (cfg->inputCfg.samplingRate != cfg->outputCfg.samplingRate ||
                cfg->inputCfg.channels != cfg->outputCfg.channels ||
                cfg->inputCfg.format != cfg->outputCfg.format) {
                status = -EINVAL;
            } else if (cfg->inputCfg.format != AUDIO_FORMAT_PCM_FLOAT &&
                       cfg->inputCfg.format != AUDIO_FORMAT_PCM_16_BIT) {
                status = -EINVAL;
            } else if (cfg->inputCfg.channels != AUDIO_CHANNEL_OUT_STEREO &&
                       cfg->inputCfg.channels != AUDIO_CHANNEL_OUT_MONO) {
                status = -EINVAL;
            } else {
                ctx->config = *cfg;
                if (cfg->inputCfg.samplingRate >= 8000 && cfg->inputCfg.samplingRate <= 192000) {
                    int nextSr = static_cast<int>(cfg->inputCfg.samplingRate);
                    if (nextSr != ctx->dsp.sampleRate()) {
                        ctx->dsp.configureSampleRate(nextSr);
                    }
                }
                LARRBI_LOGI("SET_CONFIG session=%d sr=%u ch=0x%x fmt=%u acc=%u",
                            ctx->sessionId, cfg->inputCfg.samplingRate,
                            cfg->inputCfg.channels, cfg->inputCfg.format,
                            cfg->outputCfg.accessMode);
            }
            *static_cast<int32_t*>(pReplyData) = status;
            *replySize = sizeof(int32_t);
            return 0;
        }

        case EFFECT_CMD_GET_CONFIG: {
            if (!pReplyData || !replySize || *replySize < sizeof(effect_config_t)) return -EINVAL;
            std::memcpy(pReplyData, &ctx->config, sizeof(effect_config_t));
            *replySize = sizeof(effect_config_t);
            return 0;
        }

        case EFFECT_CMD_RESET: {
            ctx->dsp.resetState();
            return 0;
        }

        case EFFECT_CMD_ENABLE: {
            if (!pReplyData || !replySize || *replySize < sizeof(int32_t)) return -EINVAL;
            ctx->enabled.store(true, std::memory_order_release);
            *static_cast<int32_t*>(pReplyData) = 0;
            *replySize = sizeof(int32_t);
            LARRBI_LOGI("ENABLE session=%d", ctx->sessionId);
            return 0;
        }

        case EFFECT_CMD_DISABLE: {
            if (!pReplyData || !replySize || *replySize < sizeof(int32_t)) return -EINVAL;
            ctx->enabled.store(false, std::memory_order_release);
            *static_cast<int32_t*>(pReplyData) = 0;
            *replySize = sizeof(int32_t);
            LARRBI_LOGI("DISABLE session=%d", ctx->sessionId);
            return 0;
        }

        case EFFECT_CMD_SET_PARAM: {
            if (!pCmdData || !pReplyData || !replySize || *replySize < sizeof(int32_t)) return -EINVAL;
            const auto* param = static_cast<const effect_param_t*>(pCmdData);
            *static_cast<int32_t*>(pReplyData) = handleSetParam(ctx, param, cmdSize);
            *replySize = sizeof(int32_t);
            return 0;
        }

        case EFFECT_CMD_GET_PARAM: {
            if (!pCmdData || cmdSize < sizeof(effect_param_t) + 4 ||
                !pReplyData || !replySize || *replySize < sizeof(effect_param_t) + 8) {
                return -EINVAL;
            }
            const auto* inP = static_cast<const effect_param_t*>(pCmdData);
            auto* outP = static_cast<effect_param_t*>(pReplyData);
            uint32_t cmd = 0;
            std::memcpy(&cmd, inP->data, sizeof(uint32_t));
            outP->psize = inP->psize;
            uint32_t paddedPsize = ((outP->psize - 1u) / 4u + 1u) * 4u;
            std::memcpy(outP->data, inP->data, outP->psize);

            if (cmd == larrbi::kParamGetInfo && *replySize >= sizeof(effect_param_t) + paddedPsize + 8) {
                uint32_t info[2] = {
                    static_cast<uint32_t>(larrbi::kProtocolVersion),
                    static_cast<uint32_t>(ctx->dsp.sampleRate())
                };
                outP->status = 0;
                outP->vsize = 8;
                std::memcpy(outP->data + paddedPsize, info, 8);
                *replySize = sizeof(effect_param_t) + paddedPsize + 8;
                return 0;
            }
            outP->status = -EINVAL;
            outP->vsize = 0;
            *replySize = sizeof(effect_param_t) + paddedPsize;
            return 0;
        }

        case EFFECT_CMD_SET_DEVICE:
        case EFFECT_CMD_SET_AUDIO_MODE:
        case EFFECT_CMD_SET_VOLUME:
        case EFFECT_CMD_DUMP: {
            if (pReplyData && replySize && *replySize >= sizeof(int32_t)) {
                *static_cast<int32_t*>(pReplyData) = 0;
                *replySize = sizeof(int32_t);
            }
            return 0;
        }

        case EFFECT_CMD_OFFLOAD: {
            if (!pCmdData || cmdSize != sizeof(effect_offload_param_t) ||
                !pReplyData || !replySize || *replySize < sizeof(int32_t)) {
                return -EINVAL;
            }
            const auto* off = static_cast<const effect_offload_param_t*>(pCmdData);
            // Reject offload so AudioFlinger routes playback through software mixer where our DSP runs.
            *static_cast<int32_t*>(pReplyData) = off->isOffload ? -EINVAL : 0;
            *replySize = sizeof(int32_t);
            return 0;
        }

        default:
            return -EINVAL;
    }
}

static int32_t larrbiGetDescriptor(effect_handle_t self, effect_descriptor_t* pDescriptor) {
    if (!self || !pDescriptor) return -EINVAL;
    *pDescriptor = kLarrbiDescriptor;
    return 0;
}

static const struct effect_interface_s kLarrbiInterface = {
    larrbiProcess,
    larrbiCommand,
    larrbiGetDescriptor,
    nullptr,
};

static int32_t libCreateEffect(const effect_uuid_t* uuid,
                               int32_t sessionId,
                               int32_t ioId,
                               effect_handle_t* pHandle) {
    if (!uuid || !pHandle) return -EINVAL;
    if (!uuidEquals(uuid, &kLarrbiDescriptor.uuid)) return -ENOENT;

    auto* ctx = new (std::nothrow) LarrbiEffectContext();
    if (!ctx) return -ENOMEM;

    ctx->itfe = &kLarrbiInterface;
    ctx->sessionId = sessionId;
    ctx->ioId = ioId;
    *pHandle = reinterpret_cast<effect_handle_t>(ctx);
    LARRBI_LOGI("create_effect OK session=%d io=%d", sessionId, ioId);
    return 0;
}

static int32_t libCreateEffect31(const effect_uuid_t* uuid,
                                 int32_t sessionId,
                                 int32_t ioId,
                                 int32_t /*deviceId*/,
                                 effect_handle_t* pHandle) {
    return libCreateEffect(uuid, sessionId, ioId, pHandle);
}

static int32_t libReleaseEffect(effect_handle_t handle) {
    if (!handle) return -EINVAL;
    auto* ctx = reinterpret_cast<LarrbiEffectContext*>(handle);
    LARRBI_LOGI("release_effect session=%d", ctx->sessionId);
    delete ctx;
    return 0;
}

static int32_t libGetDescriptor(const effect_uuid_t* uuid, effect_descriptor_t* pDescriptor) {
    if (!uuid || !pDescriptor) return -EINVAL;
    if (!uuidEquals(uuid, &kLarrbiDescriptor.uuid)) return -ENOENT;
    *pDescriptor = kLarrbiDescriptor;
    return 0;
}

} // namespace

extern "C" {

__attribute__((visibility("default")))
audio_effect_library_t AUDIO_EFFECT_LIBRARY_INFO_SYM = {
    AUDIO_EFFECT_LIBRARY_TAG,
    EFFECT_LIBRARY_API_VERSION_3_1,
    "Larrbi Sound Lab Root DSP",
    "Larrbi Audio",
    libCreateEffect,
    libReleaseEffect,
    libGetDescriptor,
    libCreateEffect31,
};

} // extern "C"
