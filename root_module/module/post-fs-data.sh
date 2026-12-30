#!/system/bin/sh
MODDIR="${0%/*}"

# Ensure vendor soundfx libraries and XML configs have exact vendor SELinux contexts
# before audioserver and android.hardware.audio.service initialize.
if [ -f "$MODDIR/system/vendor/lib64/soundfx/liblarrbi_fx.so" ]; then
    chmod 0644 "$MODDIR/system/vendor/lib64/soundfx/liblarrbi_fx.so"
    chcon u:object_r:vendor_file:s0 "$MODDIR/system/vendor/lib64/soundfx/liblarrbi_fx.so" 2>/dev/null
fi
if [ -f "$MODDIR/system/vendor/lib/soundfx/liblarrbi_fx.so" ]; then
    chmod 0644 "$MODDIR/system/vendor/lib/soundfx/liblarrbi_fx.so"
    chcon u:object_r:vendor_file:s0 "$MODDIR/system/vendor/lib/soundfx/liblarrbi_fx.so" 2>/dev/null
fi
if [ -f "$MODDIR/system/vendor/etc/audio_effects.xml" ]; then
    chmod 0644 "$MODDIR/system/vendor/etc/audio_effects.xml"
    chcon u:object_r:vendor_configs_file:s0 "$MODDIR/system/vendor/etc/audio_effects.xml" 2>/dev/null
fi
if [ -f "$MODDIR/system/vendor/etc/audio_effects.conf" ]; then
    chmod 0644 "$MODDIR/system/vendor/etc/audio_effects.conf"
    chcon u:object_r:vendor_configs_file:s0 "$MODDIR/system/vendor/etc/audio_effects.conf" 2>/dev/null
fi
if [ -f "$MODDIR/system/etc/audio_effects.xml" ]; then
    chmod 0644 "$MODDIR/system/etc/audio_effects.xml"
    chcon u:object_r:system_file:s0 "$MODDIR/system/etc/audio_effects.xml" 2>/dev/null
fi
