package com.skift.app.xposed

/**
 * Self-hook target checked by Skift to detect instantaneously whether Skift
 * is enabled inside Vector / LSPosed / Xposed.
 *
 * When Skift is active in Vector/LSPosed with `com.skift.app` in scope,
 * [SkiftVarispeedXposedEntry] hooks [isModuleActiveInFramework] to return `true`.
 */
object SkiftXposedStatus {
    @JvmStatic
    fun isModuleActiveInFramework(): Boolean = false
}
