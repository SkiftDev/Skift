package com.skift.app

import android.app.Activity
import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.Build
import android.os.Process
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

object LauncherIcons {
    private val names = listOf(
        "original", "snow", "arctic", "amethyst", "coral", "matcha"
    )

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        // The audio service can retain this engine after the activity goes away.
        val host = WeakReference(activity)
        val context = activity.applicationContext
        val pm = context.packageManager
        val aliases = names.associateWith { ComponentName(context, "com.skift.app.Launcher_$it") }
        fun enabled(name: String) = when (pm.getComponentEnabledSetting(aliases.getValue(name))) {
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> name == "original"
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            else -> false
        }
        MethodChannel(messenger, "com.skift.app/launcher").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "current" -> result.success(names.firstOrNull(::enabled))
                    "apply" -> {
                        val target = call.arguments as String
                        require(target in names)
                        // Enable first on earlier releases so a launcher always remains available.
                        val changes = (listOf(target) + (names - target))
                            .filter { enabled(it) != (it == target) }
                            .map { aliases.getValue(it) to if (it == target)
                                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED }
                        val flags = PackageManager.DONT_KILL_APP
                        if (Build.VERSION.SDK_INT >= 33 && changes.isNotEmpty()) {
                            pm.setComponentEnabledSettings(changes.map { (alias, state) ->
                                PackageManager.ComponentEnabledSetting(alias, state, flags)
                            })
                        } else {
                            changes.forEach { (alias, state) -> pm.setComponentEnabledSetting(alias, state, flags) }
                        }
                        check(names.filter(::enabled) == listOf(target))
                        result.success(null)
                    }
                    "closeAfterIconChange" -> {
                        // Only a confirmed picker action may end a playback process.
                        val target = call.arguments as String
                        check(target in names && names.filter(::enabled) == listOf(target))
                        val owner = checkNotNull(host.get())
                        check(!owner.isFinishing && !owner.isDestroyed)
                        owner.finishAndRemoveTask()
                        result.success(null)
                        // Finishing the activity alone leaves the audio engine alive.
                        Process.killProcess(Process.myPid())
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("ICON", e.message, null)
            }
        }
    }
}
