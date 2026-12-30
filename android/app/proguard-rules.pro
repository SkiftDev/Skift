# Preserve JNI entry points for Skift-based bit-perfect native libraries
# (libskift_exclusive.so and libskift_usb.so) and legacy bridge shims
-keep class com.skift.app.audio.bitperfect.** {
    native <methods>;
    *;
}
-keep class com.skift.app.audio.NativeAudioBridge {
    native <methods>;
    *;
}

# Preserve custom just_audio AudioProcessor/AudioSink bridges, Sound Lab DSP, and FFT visualizer tap
-keep class com.ryanheise.just_audio.** { *; }
-keep interface com.ryanheise.just_audio.AudioPlayer$AudioProcessorProvider { *; }
-keep interface com.ryanheise.just_audio.AudioPlayer$AudioSinkWrapper { *; }
-keep class com.skift.app.dsp.** { *; }
-keep class com.skift.app.visualizer.** { *; }
-keep class com.skift.app.audio.** { *; }

# Preserve audio_service foreground service, notification icons, MediaButtonReceiver, and Media3 internals
-keep class com.skift.app.R$drawable { *; }
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.audio_session.** { *; }
-keep class io.flutter.plugins.videoplayer.** { *; }
-keep class androidx.media3.exoplayer.** { *; }
-keep class androidx.media3.extractor.** { *; }
-keep class androidx.media3.datasource.** { *; }
-keep class androidx.media3.common.** { *; }
-keep class androidx.media3.container.** { *; }
-keep class androidx.media3.decoder.** { *; }
-keep class androidx.media.** { *; }
-dontwarn androidx.media3.**
-dontwarn com.google.errorprone.annotations.**

-keep class com.skift.app.xposed.SkiftVarispeedXposedEntry { *; }
-dontwarn de.robv.android.xposed.**

-keep class com.skift.app.xposed.SkiftXposedStatus { *; }

# Preserve Spotify WebView and Discord Social SDK bridge entry points
-keep class com.discord.socialsdk.** { *; }
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keep class com.skift.app.discord.** { *; }
-keep class com.skift.app.spotify.** { *; }

