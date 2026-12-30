package com.skift.app.dsp

import java.nio.ByteBuffer

/** Stereo low shelf on this deck alone. No allocation or locking on the audio thread. */
internal class MixShelf {
    @Volatile private var target = 0f
    private var amount = 0f
    private var left = 0f
    private var right = 0f

    fun setCut(cut: Float) {
        target = if (cut.isFinite()) cut.coerceIn(0f, 0.78f) else 0f
    }

    fun reset() {
        target = 0f
        amount = 0f
        left = 0f
        right = 0f
    }

    fun process(data: ByteBuffer, rate: Int, floating: Boolean) {
        val cut = target
        if (cut == 0f && amount < 0.00001f) return
        val low = 950f / (rate + 950f) // one pole near 150 Hz
        val slew = 70f / rate
        var i = data.position()
        while (i < data.limit()) {
            amount += slew * (cut - amount)
            val l = if (floating) data.getFloat(i) else data.getShort(i) / 32768f
            val r = if (floating) data.getFloat(i+4) else data.getShort(i+2) / 32768f
            left += low * (l - left)
            right += low * (r - right)
            val a = l - amount * left
            val b = r - amount * right
            if (floating) {
                data.putFloat(i, a.coerceIn(-1f, 1f))
                data.putFloat(i+4, b.coerceIn(-1f, 1f))
                i += 8
            } else {
                data.putShort(i, (a * 32768).toInt().coerceIn(-32768,32767).toShort())
                data.putShort(i+2, (b * 32768).toInt().coerceIn(-32768,32767).toShort())
                i += 4
            }
        }
    }
}
