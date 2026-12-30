package com.ryanheise.just_audio;

import java.util.LinkedHashMap;
import java.util.Map;

/** Main-looper ownership. A service can take over players created during startup. */
public final class PlaybackStore {
    static final Map<String, AudioPlayer> retained = new LinkedHashMap<>();
    private static PlaybackStore owner;

    public PlaybackStore() {
        if (owner != null) throw new IllegalStateException("Multiple playback services");
        owner = this;
    }

    static boolean hosted() { return owner != null; }

    static AudioPlayer take(String id) {
        AudioPlayer match = retained.remove(id);
        if (match != null || retained.isEmpty()) return match;
        String key = retained.keySet().iterator().next();
        for (Map.Entry<String, AudioPlayer> entry : retained.entrySet()) {
            if (entry.getValue().playing()) { key = entry.getKey(); break; }
        }
        return retained.remove(key);
    }

    public boolean transport(String command, long positionMs) {
        boolean handled = false;
        for (AudioPlayer player : retained.values()) {
            if (command.equals("play") && handled) continue;
            handled |= player.transport(command, positionMs);
        }
        return handled;
    }

    public void close() {
        if (owner != this) return;
        owner = null;
        for (AudioPlayer player : retained.values()) player.dispose();
        retained.clear();
    }
}
