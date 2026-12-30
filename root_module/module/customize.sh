#!/system/bin/sh
# Larrbi Sound Lab Root DSP - APatch / Magisk / KernelSU Installer

ui_print "*********************************************"
ui_print "      Larrbi Sound Lab Root DSP v1.0         "
ui_print "  System-Wide AudioFlinger Native FX Engine  "
ui_print "*********************************************"

patch_xml() {
    SRC="$1"
    DST="$2"
    [ -f "$SRC" ] || return 0
    mkdir -p "$(dirname "$DST")"
    cp -f "$SRC" "$DST"
    # Remove any prior larrbi_fx entries for clean upgrades
    sed -i '/larrbi_fx/d' "$DST"
    # Insert library & effect entries into audio_effects.xml v2.0
    sed -i 's|<libraries>|<libraries>\n        <library name="larrbi_fx" path="liblarrbi_fx.so"/>|' "$DST"
    sed -i 's|<effects>|<effects>\n        <effect name="larrbi_fx" library="larrbi_fx" uuid="a84f3d90-7c12-4b5a-9e21-4c6172726269"/>|' "$DST"
    chmod 0644 "$DST"
    ui_print "- Patched $SRC"
}

patch_conf() {
    SRC="$1"
    DST="$2"
    [ -f "$SRC" ] || return 0
    mkdir -p "$(dirname "$DST")"
    cp -f "$SRC" "$DST"
    if ! grep -q "larrbi_fx" "$DST"; then
        sed -i '/^libraries {/a \  larrbi_fx {\n    path /vendor/lib/soundfx/liblarrbi_fx.so\n  }' "$DST"
        sed -i '/^effects {/a \  larrbi_fx {\n    library larrbi_fx\n    uuid a84f3d90-7c12-4b5a-9e21-4c6172726269\n  }' "$DST"
        chmod 0644 "$DST"
        ui_print "- Patched legacy $SRC"
    fi
}

ui_print "- Detecting device audio_effects configurations..."
patch_xml "/vendor/etc/audio_effects.xml" "$MODPATH/system/vendor/etc/audio_effects.xml"
patch_xml "/odm/etc/audio_effects.xml" "$MODPATH/system/odm/etc/audio_effects.xml"
patch_xml "/system/etc/audio_effects.xml" "$MODPATH/system/etc/audio_effects.xml"
patch_conf "/vendor/etc/audio_effects.conf" "$MODPATH/system/vendor/etc/audio_effects.conf"

ui_print "- Setting library permissions & SELinux labels..."
set_perm_recursive "$MODPATH" 0 0 0755 0644
if [ -f "$MODPATH/system/vendor/lib64/soundfx/liblarrbi_fx.so" ]; then
    set_perm "$MODPATH/system/vendor/lib64/soundfx/liblarrbi_fx.so" 0 0 0644 u:object_r:vendor_file:s0
fi
if [ -f "$MODPATH/system/vendor/lib/soundfx/liblarrbi_fx.so" ]; then
    set_perm "$MODPATH/system/vendor/lib/soundfx/liblarrbi_fx.so" 0 0 0644 u:object_r:vendor_file:s0
fi
if [ -f "$MODPATH/system/vendor/etc/audio_effects.xml" ]; then
    set_perm "$MODPATH/system/vendor/etc/audio_effects.xml" 0 0 0644 u:object_r:vendor_configs_file:s0
fi
if [ -f "$MODPATH/system/vendor/etc/audio_effects.conf" ]; then
    set_perm "$MODPATH/system/vendor/etc/audio_effects.conf" 0 0 0644 u:object_r:vendor_configs_file:s0
fi
if [ -f "$MODPATH/post-fs-data.sh" ]; then
    set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
fi

ui_print "- Done! Reboot your device, then open Larrbi Sound Lab."
