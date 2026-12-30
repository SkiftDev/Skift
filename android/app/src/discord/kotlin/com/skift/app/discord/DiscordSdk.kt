package com.skift.app.discord

import android.app.Activity
import com.discord.socialsdk.DiscordSocialSdkInit

internal const val discordSdkIncluded = true

internal fun initializeDiscordSdk(activity: Activity) {
    DiscordSocialSdkInit.setEngineActivity(activity)
    System.loadLibrary("skift_discord")
}
