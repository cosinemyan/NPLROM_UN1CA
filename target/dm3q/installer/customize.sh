OTA_DIR="$SRC_DIR/unica/mods/settings/ota"
UPDATE_BINARY="$TMP_DIR/META-INF/com/google/android/update-binary"

mkdir -p "$TMP_DIR/unica/ota" || return 1
cp -a "$OTA_DIR/hooks.sh" "$OTA_DIR/cancel" "$TMP_DIR/unica/ota/" || return 1
chmod 0755 "$TMP_DIR/unica/ota/hooks.sh" "$TMP_DIR/unica/ota/cancel" || return 1

if [ -f "$UPDATE_BINARY" ]; then
    LOG "- Adding OTA recovery wrapper"
    mv "$UPDATE_BINARY" "$UPDATE_BINARY.unica" || return 1
    cp -a "$OTA_DIR/update-binary-wrapper.sh" "$UPDATE_BINARY" || return 1
    chmod 0755 "$UPDATE_BINARY" || return 1
fi

unset OTA_DIR UPDATE_BINARY
