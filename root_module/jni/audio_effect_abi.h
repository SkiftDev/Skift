#pragma once

// Verified against AOSP system/media/audio/include/system/audio_effect.h,
// audio_effect-base.h, audio-hal-enums.h, and hardware/libhardware/include/hardware/audio_effect.h
// (Android 14 / API 34 target: Xiaomi 22101317C, arm64-v8a + armeabi-v7a).

#include <cerrno>
#include <cstddef>
#include <cstdint>

extern "C" {

#define EFFECT_MAKE_API_VERSION(M, m)  (((uint32_t)(M) << 16) | ((uint32_t)(m) & 0xFFFFu))
#define EFFECT_CONTROL_API_VERSION     EFFECT_MAKE_API_VERSION(2, 0)
#define EFFECT_LIBRARY_API_VERSION_3_0 EFFECT_MAKE_API_VERSION(3, 0)
#define EFFECT_LIBRARY_API_VERSION_3_1 EFFECT_MAKE_API_VERSION(3, 1)

#define AUDIO_EFFECT_LIBRARY_TAG \
    (((uint32_t)('A') << 24) | ((uint32_t)('E') << 16) | ((uint32_t)('L') << 8) | ((uint32_t)('T')))

#define EFFECT_STRING_LEN_MAX 64

typedef uint32_t audio_channel_mask_t;

enum {
    AUDIO_FORMAT_PCM_16_BIT = 0x1u,
    AUDIO_FORMAT_PCM_32_BIT = 0x3u,
    AUDIO_FORMAT_PCM_FLOAT  = 0x5u,
};

enum {
    AUDIO_CHANNEL_OUT_FRONT_LEFT  = 0x1u,
    AUDIO_CHANNEL_OUT_FRONT_RIGHT = 0x2u,
    AUDIO_CHANNEL_OUT_MONO        = AUDIO_CHANNEL_OUT_FRONT_LEFT,
    AUDIO_CHANNEL_OUT_STEREO      = AUDIO_CHANNEL_OUT_FRONT_LEFT | AUDIO_CHANNEL_OUT_FRONT_RIGHT,
};

enum {
    EFFECT_FLAG_TYPE_INSERT        = 0u,
    EFFECT_FLAG_TYPE_AUXILIARY     = 1u,
    EFFECT_FLAG_INSERT_ANY         = 0u << 3,
    EFFECT_FLAG_INSERT_FIRST       = 1u << 3,
    EFFECT_FLAG_INSERT_LAST        = 2u << 3,
    EFFECT_FLAG_VOLUME_NONE        = 0u << 6,
    EFFECT_FLAG_VOLUME_CTRL        = 1u << 6,
    EFFECT_FLAG_VOLUME_IND         = 2u << 6,
    EFFECT_FLAG_DEVICE_NONE        = 0u << 9,
    EFFECT_FLAG_DEVICE_IND         = 1u << 9,
    EFFECT_FLAG_INPUT_DIRECT       = 1u << 12,
    EFFECT_FLAG_OUTPUT_DIRECT      = 1u << 14,
};

typedef enum {
    EFFECT_BUFFER_ACCESS_WRITE      = 0,
    EFFECT_BUFFER_ACCESS_READ       = 1,
    EFFECT_BUFFER_ACCESS_ACCUMULATE = 2,
} effect_buffer_access_e;

enum {
    EFFECT_CONFIG_BUFFER   = 1 << 0,
    EFFECT_CONFIG_SMP_RATE = 1 << 1,
    EFFECT_CONFIG_CHANNELS = 1 << 2,
    EFFECT_CONFIG_FORMAT   = 1 << 3,
    EFFECT_CONFIG_ACC_MODE = 1 << 4,
    EFFECT_CONFIG_ALL      = EFFECT_CONFIG_BUFFER | EFFECT_CONFIG_SMP_RATE |
                             EFFECT_CONFIG_CHANNELS | EFFECT_CONFIG_FORMAT | EFFECT_CONFIG_ACC_MODE,
};

enum effect_command_e {
    EFFECT_CMD_INIT = 0,
    EFFECT_CMD_SET_CONFIG = 1,
    EFFECT_CMD_RESET = 2,
    EFFECT_CMD_ENABLE = 3,
    EFFECT_CMD_DISABLE = 4,
    EFFECT_CMD_SET_PARAM = 5,
    EFFECT_CMD_SET_PARAM_DEFERRED = 6,
    EFFECT_CMD_SET_PARAM_COMMIT = 7,
    EFFECT_CMD_GET_PARAM = 8,
    EFFECT_CMD_SET_DEVICE = 9,
    EFFECT_CMD_SET_VOLUME = 10,
    EFFECT_CMD_SET_AUDIO_MODE = 11,
    EFFECT_CMD_SET_CONFIG_REVERSE = 12,
    EFFECT_CMD_SET_INPUT_DEVICE = 13,
    EFFECT_CMD_GET_CONFIG = 14,
    EFFECT_CMD_GET_CONFIG_REVERSE = 15,
    EFFECT_CMD_GET_FEATURE_SUPPORTED_CONFIGS = 16,
    EFFECT_CMD_GET_FEATURE_CONFIG = 17,
    EFFECT_CMD_SET_FEATURE_CONFIG = 18,
    EFFECT_CMD_SET_AUDIO_SOURCE = 19,
    EFFECT_CMD_OFFLOAD = 20,
    EFFECT_CMD_DUMP = 21,
    EFFECT_CMD_FIRST_PROPRIETARY = 0x10000,
};

typedef struct audio_uuid_s {
    uint32_t timeLow;
    uint16_t timeMid;
    uint16_t timeHiAndVersion;
    uint16_t clockSeq;
    uint8_t  node[6];
} audio_uuid_t;

typedef audio_uuid_t effect_uuid_t;

typedef struct effect_descriptor_s {
    effect_uuid_t type;
    effect_uuid_t uuid;
    uint32_t      apiVersion;
    uint32_t      flags;
    uint16_t      cpuLoad;
    uint16_t      memoryUsage;
    char          name[EFFECT_STRING_LEN_MAX];
    char          implementor[EFFECT_STRING_LEN_MAX];
} effect_descriptor_t;

typedef struct audio_buffer_s {
    size_t frameCount;
    union {
        void*    raw;
        float*   f32;
        int32_t* s32;
        int16_t* s16;
        uint8_t* u8;
    };
} audio_buffer_t;

typedef int32_t (*buffer_function_t)(void* cookie, audio_buffer_t* buffer);

typedef struct buffer_provider_s {
    buffer_function_t getBuffer;
    buffer_function_t releaseBuffer;
    void*             cookie;
} buffer_provider_t;

typedef struct buffer_config_s {
    audio_buffer_t    buffer;
    uint32_t          samplingRate;
    uint32_t          channels;
    buffer_provider_t bufferProvider;
    uint8_t           format;
    uint8_t           accessMode;
    uint16_t          mask;
} buffer_config_t;

typedef struct effect_config_s {
    buffer_config_t inputCfg;
    buffer_config_t outputCfg;
} effect_config_t;

typedef struct effect_param_s {
    int32_t  status;
    uint32_t psize;
    uint32_t vsize;
    char     data[];
} effect_param_t;

typedef struct effect_offload_param_s {
    bool isOffload;
    int  ioHandle;
} effect_offload_param_t;

typedef struct effect_interface_s** effect_handle_t;

struct effect_interface_s {
    int32_t (*process)(effect_handle_t self,
                       audio_buffer_t* inBuffer,
                       audio_buffer_t* outBuffer);
    int32_t (*command)(effect_handle_t self,
                       uint32_t cmdCode,
                       uint32_t cmdSize,
                       void* pCmdData,
                       uint32_t* replySize,
                       void* pReplyData);
    int32_t (*get_descriptor)(effect_handle_t self,
                              effect_descriptor_t* pDescriptor);
    int32_t (*process_reverse)(effect_handle_t self,
                               audio_buffer_t* inBuffer,
                               audio_buffer_t* outBuffer);
};

typedef struct audio_effect_library_s {
    uint32_t    tag;
    uint32_t    version;
    const char* name;
    const char* implementor;
    int32_t (*create_effect)(const effect_uuid_t* uuid,
                             int32_t sessionId,
                             int32_t ioId,
                             effect_handle_t* pHandle);
    int32_t (*release_effect)(effect_handle_t handle);
    int32_t (*get_descriptor)(const effect_uuid_t* uuid,
                              effect_descriptor_t* pDescriptor);
    int32_t (*create_effect_3_1)(const effect_uuid_t* uuid,
                                 int32_t sessionId,
                                 int32_t ioId,
                                 int32_t deviceId,
                                 effect_handle_t* pHandle);
} audio_effect_library_t;

#define AUDIO_EFFECT_LIBRARY_INFO_SYM        AELI
#define AUDIO_EFFECT_LIBRARY_INFO_SYM_AS_STR "AELI"

} // extern "C"

static_assert(sizeof(effect_uuid_t) == 16, "effect_uuid_t ABI mismatch");
static_assert(sizeof(effect_descriptor_t) == 172, "effect_descriptor_t ABI mismatch");
static_assert(sizeof(effect_param_t) == 12, "effect_param_t ABI mismatch");
#if UINTPTR_MAX == 0xFFFFFFFFFFFFFFFFULL
static_assert(sizeof(audio_effect_library_t) == 56, "arm64 audio_effect_library_t must be 56 bytes");
#else
static_assert(sizeof(audio_effect_library_t) == 32, "arm32 audio_effect_library_t must be 32 bytes");
#endif
