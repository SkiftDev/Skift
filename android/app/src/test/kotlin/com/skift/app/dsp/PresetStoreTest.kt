package com.skift.app.dsp

import org.junit.Assert.*
import org.junit.Test

class PresetStoreTest {
    @Test fun decodeOnlyEqAndRetainBothSlots() {
        val bands=List(64){mapOf("id" to it,"enabled" to (it%2==0))}
        val rules=PresetStore.decode(mapOf("bad" to null, "usb" to mapOf("masterBypass" to true),
            "global" to mapOf("masterBypass" to true,"volumeBoost" to 3,"autoEqFilters" to bands,
                "parametricBands" to bands,"autoEqPreampDb" to -8)))
        assertEquals(setOf("global"),rules.keys)
        assertEquals(setOf("parametricBands","autoEqFilters","autoEqPreampDb"), rules["global"]!!.keys)
        val p=SkiftDspParams.fromMap(rules["global"])
        assertEquals(64,p.autoEqFilters.size)
        assertEquals(64,p.parametricBands.size)
        assertFalse(p.parametricBands.last().enabled)
    }
}
