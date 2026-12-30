#include "spatial_dsp_abi.h"

#include <jni.h>
#include <cstdint>

extern "C" {

JNIEXPORT jlong JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeCreate(JNIEnv*, jclass, jint sampleRate) {
    return reinterpret_cast<jlong>(skift_spatial_create(static_cast<int32_t>(sampleRate)));
}

JNIEXPORT void JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeDestroy(JNIEnv*, jclass, jlong handle) {
    skift_spatial_destroy(reinterpret_cast<void*>(handle));
}

JNIEXPORT void JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeConfigure(
    JNIEnv*, jclass, jlong handle, jint sampleRate, jint inputChannels) {
    skift_spatial_configure(
        reinterpret_cast<void*>(handle),
        static_cast<int32_t>(sampleRate),
        static_cast<int32_t>(inputChannels));
}

JNIEXPORT void JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeReset(JNIEnv*, jclass, jlong handle) {
    skift_spatial_reset(reinterpret_cast<void*>(handle));
}

JNIEXPORT void JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeSetMode(JNIEnv*, jclass, jlong handle, jint mode) {
    skift_spatial_set_mode(reinterpret_cast<void*>(handle), static_cast<int32_t>(mode));
}

JNIEXPORT void JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeSetOptiView(JNIEnv*, jclass, jlong handle, jboolean enabled) {
    skift_spatial_set_optiview(reinterpret_cast<void*>(handle), enabled ? 1 : 0);
}

JNIEXPORT void JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeSetBypass(JNIEnv*, jclass, jlong handle, jboolean bypassed) {
    skift_spatial_set_bypass(reinterpret_cast<void*>(handle), bypassed ? 1 : 0);
}

JNIEXPORT void JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeSetHwAtmosActive(JNIEnv*, jclass, jlong handle, jboolean active) {
    skift_spatial_set_hw_atmos_active(reinterpret_cast<void*>(handle), active ? 1 : 0);
}

JNIEXPORT void JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeSetHeadPose(
    JNIEnv*, jclass, jlong handle, jfloat yawDeg, jfloat pitchDeg) {
    skift_spatial_set_head_pose(reinterpret_cast<void*>(handle), yawDeg, pitchDeg);
}

JNIEXPORT jboolean JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeLoadFirWav(
    JNIEnv* env, jclass, jlong handle, jstring wavPath) {
    if (!wavPath) return JNI_FALSE;
    const char* path = env->GetStringUTFChars(wavPath, nullptr);
    if (!path) return JNI_FALSE;
    const int32_t ok = skift_spatial_load_fir_wav(reinterpret_cast<void*>(handle), path);
    env->ReleaseStringUTFChars(wavPath, path);
    return ok ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT void JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeClearFirWav(JNIEnv*, jclass, jlong handle) {
    skift_spatial_clear_fir_wav(reinterpret_cast<void*>(handle));
}

// Zero-copy direct ByteBuffer processing (passes raw native pointers directly to C++)
JNIEXPORT jint JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeProcessDirect(
    JNIEnv* env, jclass,
    jlong handle,
    jobject inDirectBuf,
    jobject outDirectBuf,
    jint frameCount,
    jint inputChannels) {
    if (!handle || !inDirectBuf || !outDirectBuf || frameCount <= 0) return 0;
    const auto* inPtr = static_cast<const float*>(env->GetDirectBufferAddress(inDirectBuf));
    auto* outPtr = static_cast<float*>(env->GetDirectBufferAddress(outDirectBuf));
    if (!inPtr || !outPtr) return 0;
    return static_cast<jint>(skift_spatial_process(
        reinterpret_cast<void*>(handle),
        inPtr, outPtr,
        static_cast<int32_t>(frameCount),
        static_cast<int32_t>(inputChannels)));
}

// Primitive-array fallback for interleaved float buffers (zero heap allocation via critical array)
JNIEXPORT jint JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeProcessFloatArray(
    JNIEnv* env, jclass,
    jlong handle,
    jfloatArray inArr,
    jfloatArray outArr,
    jint frameCount,
    jint inputChannels) {
    if (!handle || !inArr || !outArr || frameCount <= 0) return 0;
    const bool inPlace = env->IsSameObject(inArr, outArr) == JNI_TRUE;
    if (inPlace) {
        auto* ptr = static_cast<float*>(env->GetPrimitiveArrayCritical(inArr, nullptr));
        if (!ptr) return 0;
        const int32_t res = skift_spatial_process(
            reinterpret_cast<void*>(handle), ptr, ptr,
            static_cast<int32_t>(frameCount), static_cast<int32_t>(inputChannels));
        env->ReleasePrimitiveArrayCritical(inArr, ptr, 0);
        return static_cast<jint>(res);
    }
    auto* inPtr = static_cast<float*>(env->GetPrimitiveArrayCritical(inArr, nullptr));
    auto* outPtr = static_cast<float*>(env->GetPrimitiveArrayCritical(outArr, nullptr));
    if (!inPtr || !outPtr) {
        if (inPtr) env->ReleasePrimitiveArrayCritical(inArr, inPtr, JNI_ABORT);
        if (outPtr) env->ReleasePrimitiveArrayCritical(outArr, outPtr, JNI_ABORT);
        return 0;
    }
    const int32_t res = skift_spatial_process(
        reinterpret_cast<void*>(handle), inPtr, outPtr,
        static_cast<int32_t>(frameCount), static_cast<int32_t>(inputChannels));
    env->ReleasePrimitiveArrayCritical(outArr, outPtr, 0);
    env->ReleasePrimitiveArrayCritical(inArr, inPtr, JNI_ABORT);
    return static_cast<jint>(res);
}

JNIEXPORT jboolean JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeIsActive(JNIEnv*, jclass, jlong handle) {
    return skift_spatial_is_active(reinterpret_cast<void*>(handle)) ? JNI_TRUE : JNI_FALSE;
}

// Packs telemetry into a fixed 14-element float array to avoid JNI object allocations
JNIEXPORT jboolean JNICALL
Java_com_skift_app_dsp_NativeSpatialDsp_nativeGetTelemetry(
    JNIEnv* env, jclass, jlong handle, jfloatArray outPacked) {
    if (!handle || !outPacked || env->GetArrayLength(outPacked) < 14) return JNI_FALSE;
    SkiftSpatialTelemetry tel{};
    skift_spatial_get_telemetry(reinterpret_cast<void*>(handle), &tel);
    jfloat vals[14] = {
        static_cast<jfloat>(tel.activeMode),
        static_cast<jfloat>(tel.sampleRate),
        static_cast<jfloat>(tel.inputChannels),
        static_cast<jfloat>(tel.dolbyOptiView),
        static_cast<jfloat>(tel.hardwareAtmosActive),
        static_cast<jfloat>(tel.hardwarePassthrough),
        static_cast<jfloat>(tel.customFirLoaded),
        static_cast<jfloat>(tel.firTapCount),
        static_cast<jfloat>(tel.mqaSyncDetected),
        static_cast<jfloat>(tel.crossfading),
        tel.coherenceEstimate,
        tel.headYawDeg,
        tel.outputPeakDbfs,
        tel.processingMicros,
    };
    env->SetFloatArrayRegion(outPacked, 0, 14, vals);
    return JNI_TRUE;
}

} // extern "C"
