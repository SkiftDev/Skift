#include "pcm.h"
#include "spatial_dsp_abi.h"
#include <jni.h>
#include <algorithm>
#include <memory>

namespace {
using namespace soundlab;

struct Instance {
    Stream stream;
    int mapping[32]{}, mapped = 0;
    float spatialInput[Stream::chunk * 12]{}, spatialOutput[Stream::chunk * 2]{};
    GainTrace collecting{}, report{};
    std::atomic<bool> ready{false};
    int sampleRate;
    Instance(int rate, const Parameters& p) : stream(rate, p), sampleRate(rate) {}
};
Instance* instance(jlong handle) { return reinterpret_cast<Instance*>(handle); }

// Control thread only. SoundLabSettings.pack in NativeSoundLab.kt owns this fixed wire layout.
// Layout: 73 header + 32 graphic gains + 2 * (1 + 64 * 7) bank values + DVC makeup + fallback flag.
bool unpack(JNIEnv* env, jdoubleArray packed, Parameters& p) {
    constexpr int count = 1005;
    if (!packed || env->GetArrayLength(packed) != count) return false;
    std::array<double, count> values;
    env->GetDoubleArrayRegion(packed, 0, count, values.data());
    for (double x : values) if (!std::isfinite(x)) return false;

    int i = 0;
    p.bypass = values[i++] != 0.0;
    p.eqEnabled = values[i++] != 0.0;
    p.mode = static_cast<Mode>(int(values[i++]));
    p.autoPreamp = values[i++] != 0.0;
    p.dvcEnabled = values[i++] != 0.0;
    p.dspBorderGain = values[i++] != 0.0;
    p.softwareMasterVolume = values[i++] != 0.0;
    p.preampMb = values[i++];
    p.noDvcHeadroomMb = values[i++];
    p.masterMb = values[i++];
    p.replayGainMb = values[i++];
    p.autoEqMb = values[i++];
    p.trackVolumeLinear = values[i++];

    p.tone.enabled = values[i++] != 0.0;
    p.tone.bassNorm = values[i++];
    p.tone.bassHz = values[i++];
    p.tone.bassQ = values[i++];
    p.tone.trebleNorm = values[i++];
    p.tone.trebleHz = values[i++];
    p.tone.trebleQ = values[i++];

    p.effects.width = values[i++];
    p.effects.monoBassHz = values[i++];
    p.effects.balance = values[i++];
    p.effects.centerDb = values[i++];
    p.effects.constantPower = values[i++] != 0.0;
    p.effects.mono = values[i++] != 0.0;
    p.effects.monoSource = int(values[i++]);
    p.effects.swap = values[i++] != 0.0;
    p.effects.room = static_cast<Room>(int(values[i++]));
    p.effects.wet = values[i++];
    p.effects.roomSize = values[i++];
    p.effects.reverbWidth = values[i++];
    p.effects.decaySec = values[i++];
    p.effects.preDelayMs = values[i++];
    p.effects.dampingHz = values[i++];
    p.effects.limiter = values[i++] != 0.0;
    p.effects.scaledLimiterThreshold = values[i++] != 0.0;
    p.effects.thresholdDb = values[i++];
    p.effects.drive = values[i++];
    p.effects.crush = values[i++];
    p.effects.chorus = values[i++];
    p.effects.chorusHz = values[i++];
    p.effects.wobble = values[i++];
    p.effects.crackle = values[i++];
    p.effects.gate = values[i++];
    p.effects.gateHz = values[i++];
    p.effects.pan = values[i++];
    p.effects.panHz = values[i++];
    p.effects.echo = values[i++];
    p.effects.echoMs = values[i++];
    p.effects.feedback = values[i++];
    p.effects.echoHz = values[i++];
    p.effects.crossfeed = values[i++];
    p.effects.compressor = values[i++];
    p.effects.compThreshold = values[i++];
    p.effects.ratio = values[i++];
    p.effects.makeup = values[i++];
    p.effects.attackMs = values[i++];
    p.effects.releaseMs = values[i++];
    p.effects.gateShape = int(values[i++]);
    p.effects.pingPong = values[i++] != 0.0;
    p.effects.orbit = values[i++];
    p.effects.crossfeedHz = values[i++];
    p.effects.crossfeedDelay = values[i++];

    p.sweep.enabled = values[i++] != 0.0;
    p.sweep.type = static_cast<Filter>(int(values[i++]));
    p.sweep.hz = values[i++];
    p.sweep.q = values[i++];
    p.sweep.useRawGainDb = true;

    p.graphic.count = int(values[i++]);
    p.graphic.custom = values[i++] != 0.0;
    p.graphic.firstHz = values[i++];
    p.graphic.lastHz = values[i++];
    const double reserveDb = values[i++];
    if (reserveDb < 0 || reserveDb > 24) return false;
    p.effects.outputDivisor = linear(reserveDb);
    for (double& g : p.graphic.gains) g = values[i++];

    for (int bankIdx = 0; bankIdx < 2; ++bankIdx) {
        Bank* bank = (bankIdx == 0) ? &p.user : &p.correction;
        const bool isAutoEq = (bankIdx == 1);
        bank->count = int(values[i++]);
        if (bank->count > maxBands || bank->count < 0) return false;
        for (auto& b : bank->bands) {
            b.type = static_cast<Filter>(int(values[i++]));
            b.hz = values[i++];
            const double g = values[i++];
            b.useRawGainDb = isAutoEq;
            if (isAutoEq) {
                b.gainDb = g;
                b.gainNorm = 0.0;
            } else {
                b.gainNorm = g;
                b.gainDb = g * 15.0;
            }
            b.q = values[i++];
            b.route = static_cast<Route>(int(values[i++]));
            b.enabled = values[i++] != 0.0;
            b.id = uint32_t(values[i++]);
        }
    }
    p.dvcMakeupDb = values[i++];
    p.protectDvcFallback = values[i++] != 0.0;
    // When rerouting leaves no DP effect, the correction stays before
    // peak protection and the corresponding transport pad must be zero.
    const bool software = p.protectDvcFallback && p.dvcEnabled && reserveDb == 0;
    if (p.dvcMakeupDb < 0 || p.dvcMakeupDb > (software ? 24.0 : reserveDb)) return false;
    if (software && p.masterMb / 100.0 + p.dvcMakeupDb > 9.00001) return false;
    return i == count;
}
} // namespace

#define JNI(name) Java_com_skift_app_dsp_NativeSoundLab_##name
extern "C" {
JNIEXPORT jlong JNICALL JNI(create)(JNIEnv* env, jobject, jint rate, jdoubleArray params, jintArray map, jboolean trace) {
    Parameters p;
    if (!unpack(env, params, p)) return 0;
    try {
        auto h = std::make_unique<Instance>(rate, p);
        if (trace) h->stream.trace = &h->collecting;
        if (map) {
            h->mapped = env->GetArrayLength(map);
            if (h->mapped > 32) return 0;
            env->GetIntArrayRegion(map, 0, h->mapped, h->mapping);
        }
        return reinterpret_cast<jlong>(h.release());
    } catch (...) { return 0; }
}

// The control thread consumes completed windows. Never allocate or log on render.
JNIEXPORT jdoubleArray JNICALL JNI(gainTrace)(JNIEnv* env, jobject, jlong ptr) {
    auto& h = *instance(ptr);
    if (!h.ready.load(std::memory_order_acquire)) return nullptr;
    const auto t = h.report;
    h.ready.store(false, std::memory_order_release);
    const double values[] = {double(t.revision), double(t.frames), t.preGain, t.master,
        double(t.limiter), t.input, t.eq, t.pre, t.post, t.output, double(t.over)};
    auto result = env->NewDoubleArray(11);
    if (result) env->SetDoubleArrayRegion(result, 0, 11, values);
    return result;
}

JNIEXPORT jint JNICALL JNI(update)(JNIEnv* env, jobject, jlong ptr, jdoubleArray params, jlong rev) {
    Parameters p;
    if (!unpack(env, params, p)) return int(Result::Invalid);
    try { return int(instance(ptr)->stream.engine.submit(p, rev)); }
    catch (...) { return int(Result::Invalid); }
}

JNIEXPORT void JNICALL JNI(destroy)(JNIEnv*, jobject, jlong h) { delete instance(h); }
JNIEXPORT jint JNICALL JNI(latency)(JNIEnv*, jobject, jlong h) { return instance(h)->stream.engine.latency(); }
JNIEXPORT void JNICALL JNI(reset)(JNIEnv*, jobject, jlong h) { instance(h)->stream.reset(); }

JNIEXPORT jint JNICALL JNI(meter)(JNIEnv*, jobject, jlong h, jint lag) {
    Meter m = instance(h)->stream.engine.meter(std::max(0, lag));
    // The lower 30 bits retain the existing reduction meter protocol.
    return jint(m.reductionDb * 10000.0 + 0.5) | (m.overload ? 0x40000000 : 0)
        | (m.overFullScale ? INT32_MIN : 0);
}

JNIEXPORT jint JNICALL JNI(curveVersion)(JNIEnv*, jobject, jlong h) {
    return instance(h)->stream.engine.curveVersion();
}

JNIEXPORT jdoubleArray JNICALL JNI(labResponse)(JNIEnv* env, jobject, jlong h, jint rate, jdoubleArray preview) {
    try {
        std::unique_ptr<Engine> idle;
        if (!h) {
            Parameters p;
            if (!preview || !unpack(env, preview, p)) return nullptr;
            idle = std::make_unique<Engine>(rate, p);
        }
        auto& engine = h ? instance(h)->stream.engine : *idle;
        std::array<double, 1029> values;
        Status s;
        engine.curve(values.data(), values.data() + 512, 512, &s);
        values[1024] = s.sampleRate;
        values[1025] = s.processingRate;
        values[1026] = s.preampDb;
        values[1027] = s.revision;
        values[1028] = s.nextRate;
        auto out = env->NewDoubleArray(values.size());
        if (out) env->SetDoubleArrayRegion(out, 0, values.size(), values.data());
        return out;
    } catch (...) { return nullptr; }
}

JNIEXPORT jdoubleArray JNICALL JNI(curve)(JNIEnv* env, jobject, jlong h, jint points) {
    if (!h || points < 256 || points > 512) return nullptr;
    std::array<double, 1024> result;
    instance(h)->stream.engine.curve(result.data(), result.data() + points, points);
    auto out = env->NewDoubleArray(2 * points);
    if (out) env->SetDoubleArrayRegion(out, 0, 2 * points, result.data());
    return out;
}

JNIEXPORT jboolean JNICALL JNI(process)(JNIEnv* env, jobject, jlong ptr, jobject input, jint offset,
        jint format, jint channels, jobject output, jint outFormat, jint frames, jint dither, jlong spatial) {
    if (!ptr || !output || channels < 1 || channels > 32 || frames < 1 || frames > 16384 ||
        offset < 0 || format < -4 || format > 5 || format == 0 || format == -1 ||
        (outFormat != 5 && outFormat != 2)) {
        return false;
    }
    auto& h = *instance(ptr);
    const auto* src = input ? static_cast<const uint8_t*>(env->GetDirectBufferAddress(input)) : nullptr;
    auto* dst = static_cast<uint8_t*>(env->GetDirectBufferAddress(output));
    const int stride = Pcm::bytes(format) * channels;
    if (!dst || env->GetDirectBufferCapacity(output) < frames * 2 * Pcm::bytes(outFormat) ||
        (input && (!src || env->GetDirectBufferCapacity(input) < jlong(offset) + frames * stride))) {
        return false;
    }
    for (int i = 0; i < h.mapped; ++i) if (h.mapping[i] < 0 || h.mapping[i] >= channels) return false;
    if (src) src += offset;
    auto* renderer = reinterpret_cast<void*>(spatial);
    if (renderer && src && !h.mapped && channels <= 12 && skift_spatial_is_active(renderer)) {
        while (frames > 0) {
            const int n = std::min(frames, Stream::chunk);
            for (int i = 0; i < n * channels; ++i) {
                h.spatialInput[i] = float(Pcm::read(src + i * Pcm::bytes(format), format));
            }
            skift_spatial_process(renderer, h.spatialInput, h.spatialOutput, n, channels);
            h.stream.process(reinterpret_cast<uint8_t*>(h.spatialOutput), 5, 2, dst, outFormat, n, Dither(dither));
            src += n * stride;
            dst += n * 2 * Pcm::bytes(outFormat);
            frames -= n;
        }
    } else {
        h.stream.process(src, format, channels, dst, outFormat, frames, Dither(dither),
                         h.mapped ? h.mapping : nullptr, h.mapped);
    }
    if (h.collecting.frames >= h.sampleRate / 2 && !h.ready.load(std::memory_order_acquire)) {
        h.report = h.collecting;
        h.collecting = {};
        h.ready.store(true, std::memory_order_release);
    }
    return true;
}
}
