/*
 * Copyright (C) 2026 BitChord Project
 * Adapted from BitChord.
 * SPDX-License-Identifier: Apache-2.0
 * Modified for Skift on 2026-12-30. See THIRD_PARTY_NOTICES.md.
 */
package com.skift.app.audio.bitperfect.usb

/**
 * A DAC's stable persisted-volume identity. Only a non-blank serial number is
 * accepted: model/vendor fallbacks could apply one DAC's level to another.
 */
internal object UsbVolumeIdentity {
    fun stableKey(serialNumber: String?): String? =
        serialNumber?.trim()?.takeIf { it.isNotEmpty() }?.let { "serial:$it" }
}
