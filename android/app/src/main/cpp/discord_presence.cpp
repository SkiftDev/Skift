#include <jni.h>
#include <memory>
#include <string>

#define DISCORDPP_IMPLEMENTATION
#include "discordpp.h"

namespace {
std::unique_ptr<discordpp::Client> client;
uint64_t revision = 0;
int status = 0;

// Kotlin supplies standard UTF-8 so titles with emoji survive JNI.
std::string utf8(JNIEnv* env, jbyteArray bytes) {
    const auto length = env->GetArrayLength(bytes);
    std::string value(length, '\0');
    env->GetByteArrayRegion(bytes, 0, length, reinterpret_cast<jbyte*>(value.data()));
    return value;
}
}

extern "C" JNIEXPORT void JNICALL
Java_com_skift_app_discord_DiscordPresenceBridge_nativeStart(JNIEnv*, jobject, jlong id) {
    client = std::make_unique<discordpp::Client>();
    client->SetApplicationId(id);
}

extern "C" JNIEXPORT void JNICALL
Java_com_skift_app_discord_DiscordPresenceBridge_nativeUpdate(
    JNIEnv* env, jobject, jbyteArray details, jbyteArray state, jlong start, jlong end) {
    discordpp::Activity activity;
    activity.SetType(discordpp::ActivityTypes::Listening);
    activity.SetName("Skift");
    activity.SetDetails(utf8(env, details));
    activity.SetState(utf8(env, state));
    if (start > 0) {
        discordpp::ActivityTimestamps timestamps;
        timestamps.SetStart(start);
        if (end > start) timestamps.SetEnd(end);
        activity.SetTimestamps(timestamps);
    }
    status = 0;
    client->UpdateRichPresence(activity, [request = ++revision](const discordpp::ClientResult& result) {
        if (request == revision) status = result.Successful() ? 1 : -1;
    });
}

extern "C" JNIEXPORT jint JNICALL
Java_com_skift_app_discord_DiscordPresenceBridge_nativePoll(JNIEnv*, jobject) {
    discordpp::RunCallbacks();
    return status;
}

extern "C" JNIEXPORT void JNICALL
Java_com_skift_app_discord_DiscordPresenceBridge_nativeClear(JNIEnv*, jobject, jboolean close) {
    ++revision;
    client->ClearRichPresence();
    discordpp::RunCallbacks();
    if (close) client.reset();
}
