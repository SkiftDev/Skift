package com.skift.app.dsp

import org.junit.Assert.*
import org.junit.Test

class GainPathTest {
    private val flutter = mapOf(
        "softwareMasterVolume" to false, "masterVolumeDb" to -6.0,
        "dvcEnabled" to true, "noDvcHeadroomDb" to -6.0,
        "bassGainDb" to 12.0, "trebleGainDb" to 11.2,
    )
    private fun packet(raw: Map<String, Any>, paired: Boolean, db: Double?) =
        SoundLabSettings(raw, SkiftDspParams.fromMap(raw), paired, db?.let { DvcController.Level(it, it) }).packed

    @Test fun sessionOwnsGain() {
        val playing = packet(flutter, true, -21.5)
        val idle = packet(flutter, false, -21.5)
        assertEquals(1.0, playing[4], 0.0)
        assertEquals(1.0, playing[6], 0.0)
        assertEquals(-2150.0, playing[9], 0.0)
        assertEquals(1.0, playing[35], 0.0)
        assertEquals(24.0, playing[72], 0.0)
        assertEquals(21.5, playing[1003], 0.0)
        assertEquals(1.0, idle[4], 0.0)
        assertEquals(1.0, idle[6], 0.0)
        assertEquals(-600.0, idle[8], 0.0)
        assertEquals(0.0, idle[72], 0.0)
        assertEquals(21.5, idle[1003], 0.0)
        assertEquals(-9600.0, packet(flutter, true, -96.0)[9], 0.0)
        assertEquals(0.0, packet(flutter, true, null)[4], 0.0)
    }

    @Test fun protectOnlyMissingBluetoothGain() {
        assertEquals(1.0, packet(flutter, false, -25.5).last(), 0.0)
        val lost = packet(flutter, true, null)
        assertEquals(1.0, lost.last(), 0.0)
        assertEquals(24.0, lost[72], 0.0)
        assertEquals(0.0, lost[1003], 0.0)
        assertEquals(0.0, packet(flutter, true, -25.5).last(), 0.0)
        assertEquals(0.0, packet(flutter, false, null).last(), 0.0)
        assertEquals(1.0, packet(flutter + ("dvcEnabled" to false), false, -25.5).last(), 0.0)
        val off = flutter + ("limiterEnabled" to false)
        for (fallback in listOf(packet(off, false, -25.5), packet(off, true, null))) {
            assertEquals(0.0, fallback[35], 0.0)
            assertEquals(1.0, fallback.last(), 0.0)
        }
        assertEquals(0.0, packet(off + ("masterBypass" to true), true, -25.5).last(), 0.0)
    }

    @Test fun a2dpGainBudget() {
        val actual = listOf(Double.NEGATIVE_INFINITY, -58.016666, -53.0, -48.0, -43.114285,
            -38.3, -33.5, -29.471428, -25.5, -21.5, -17.5, -14.0, -10.5, -7.0, -3.5, 0.0)
        val target = listOf(-96.0, -53.263158, -46.631579, -40.0, -36.55, -32.525, -28.5,
            -25.05, -21.025, -17.0, -14.45, -11.475, -8.5, -5.95, -2.975, 0.0)
        actual.forEachIndexed { i, db ->
            val level = checkNotNull(DvcController.level(i, 15, db))
            val a = SoundLabSettings(flutter, SkiftDspParams.fromMap(flutter), true, level).packed
            val handoff = SoundLabSettings(flutter, SkiftDspParams.fromMap(flutter), false, level).packed
            assertEquals(0.0, handoff[72], 0.0)
            assertEquals(1.0, handoff.last(), 0.0)
            for (index in a.indices) if (index != 72 && index != a.lastIndex)
                assertEquals(a[index], handoff[index], 0.0)
            assertEquals(target[i], level.targetDb, 1e-5)
            assertTrue(a[9] <= 0 && a[1003] in 0.0..24.0)
            // With a remote volume control the Android mixer may apply 0 dB
            // at any step. The DP effect must never amplify a protected peak.
            assertEquals(DvcController.RESERVE_DB, a[72], 0.0)
            if (i == 0) {
                assertEquals(-9600.0, a[9], 0.0)
                assertEquals(0.0, a[1003], 0.0)
            } else assertEquals(target[i], a[9]/100.0 + a[1003] + db, 1e-5)
        }
        assertNull(DvcController.level(1, 15, Double.NaN))
    }

    @Test fun localMixerBudget() {
        for (port in listOf(null, 123)) {
            for (step in 0..15) {
                val db = (step - 15) * 3.0
                val level = checkNotNull(DvcController.level(step, 15, db))
                    .copy(localVolume = true, bluetoothPort = port)
                fun encode(raw: Map<String, Any>, paired: Boolean = true) =
                    SoundLabSettings(raw, SkiftDspParams.fromMap(raw), paired, level).packed
                val a = encode(flutter)
                assertEquals(0.0, a[1003], 0.0)
                assertTrue(a[72] in 0.0..24.0 && 24.0 - a[72] + db <= 0.0)
                if (step == 0) {
                    assertEquals(24.0, a[72], 0.0)
                    assertEquals(-9600.0, a[9], 0.0)
                } else {
                    assertEquals(level.targetDb, a[9]/100 + 24 - a[72] + db, 1e-5)
                }
                assertEquals(24.0, encode(flutter + ("dvcEnabled" to false))[72], 0.0)
                assertEquals(24.0, encode(flutter + ("masterBypass" to true))[72], 0.0)
                assertEquals(0.0, encode(flutter, false)[72], 0.0)
            }
        }
    }

    @Test fun wiredRoutesOnly() {
        for (type in 0..30) {
            assertEquals(type in setOf(3, 4, 5), DvcController.isAnalog(type))
        }
    }

    @Test fun x20AbsoluteVolume() {
        val level = checkNotNull(DvcController.level(2, 15, -53.0))
        for (enabled in listOf(true, false)) {
            val raw = flutter + ("dvcEnabled" to enabled)
            val a = SoundLabSettings(raw, SkiftDspParams.fromMap(raw), true, level).packed
            assertEquals(24.0, a[72], 0.0)
            assertEquals(if (enabled) 24.0 else 0.0, a[1003], 0.0)
            if (enabled) assertEquals(-1763.15789, a[9], 1e-5)
        }
    }

    @Test fun presetCannotReplaceLiveGain() {
        val session = PresetSession()
        session.draft = PresetSession.extract(mapOf("masterVolumeDb" to 9.0, "dvcEnabled" to false,
            "limiterEnabled" to false, "softwareMasterVolume" to false))
        val merged = session.merged(flutter)
        assertEquals(-6.0, merged["masterVolumeDb"])
        assertEquals(true, merged["dvcEnabled"])
        val p = SoundLabSettings(merged, SkiftDspParams.fromMap(merged), true, DvcController.Level(-10.5, -10.5)).packed
        assertEquals(0.0, p[35], 0.0)
        assertEquals(-1050.0, p[9], 0.0)
    }
}
