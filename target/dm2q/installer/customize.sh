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

# Use the vbmeta patched from this build's target firmware. Do not ship a
# firmware-specific image in git: dm1q, dm2q, and dm3q each have their own BL vbmeta.
TARGET_FW_PATH="$(cut -d "/" -f 1 -s <<< "$TARGET_FIRMWARE")_$(cut -d "/" -f 2 -s <<< "$TARGET_FIRMWARE")"
VBMETA_SRC="$FW_DIR/$TARGET_FW_PATH/avb/vbmeta_patched.img"
if [ ! -f "$VBMETA_SRC" ]; then
    LOG "\033[0;31m! Patched vbmeta not found: ${VBMETA_SRC}\033[0m"
    return 1
fi
VBMETA_MAGIC="$(dd if="$VBMETA_SRC" bs=1 count=4 status=none)"
VBMETA_FLAGS="$(dd if="$VBMETA_SRC" bs=1 skip=123 count=1 status=none | od -An -tu1 | tr -d ' ')"
if [ "$VBMETA_MAGIC" != "AVB0" ] || [ "$VBMETA_FLAGS" != "3" ]; then
    LOG "\033[0;31m! Patched vbmeta is not AVB flags 3: ${VBMETA_SRC}\033[0m"
    return 1
fi
LOG "- Adding patched vbmeta.img"
cp -a "$VBMETA_SRC" "$TMP_DIR/vbmeta.img" || return 1

unset OTA_DIR UPDATE_BINARY TARGET_FW_PATH VBMETA_SRC VBMETA_MAGIC VBMETA_FLAGS
