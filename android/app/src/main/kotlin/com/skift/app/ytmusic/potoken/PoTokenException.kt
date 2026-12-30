/*
 * Includes material from BitChord and ReChord.
 * Upstream projects are distributed under GNU GPL version 3.
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.ytmusic.potoken

class PoTokenException(message: String) : Exception(message)

// to be thrown if the WebView provided by the system is broken
class BadWebViewException(message: String) : Exception(message)

fun buildExceptionForJsError(error: String): Exception {
    return if (error.contains("SyntaxError"))
        BadWebViewException(error)
    else
        PoTokenException(error)
}
