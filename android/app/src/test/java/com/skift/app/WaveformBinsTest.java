package com.skift.app;

import static org.junit.Assert.*;
import org.junit.Test;

public class WaveformBinsTest {
    @Test public void peaksBandsAndOppositePhaseSurviveReduction() {
        WaveformBins bins = new WaveformBins(4000, 4);
        bins.configure(48000);
        int[] frequencies = {0, 60, 800, 7000};
        for (int i = 0; i < 4 * 48000; i++) {
            float x = (float)(.8 * Math.sin(2 * Math.PI * frequencies[i / 48000] * i / 48000));
            long us = i * 1000000L / 48000;
            bins.add(us, 0, x);
            bins.add(us, 1, -x);
        }
        byte[] wave = bins.finish();
        assertNotNull(wave);
        assertEquals(16, wave.length);
        assertEquals(0, wave[0]);
        assertEquals(0, wave[1]);
        assertEquals(204, wave[4] & 255);
        assertEquals(144, wave[5] & 255);
        assertTrue((wave[6] & 255) > 200);
        assertTrue((wave[10] & 255) + (wave[11] & 255) < 90);
        assertTrue((wave[15] & 255) > 200);
    }

    @Test public void truncatedInputIsNotAnOverview() {
        WaveformBins bins = new WaveformBins(4000, 100);
        bins.configure(44100);
        bins.add(0L, 0, .7f);
        assertNull(bins.finish());
    }
}
