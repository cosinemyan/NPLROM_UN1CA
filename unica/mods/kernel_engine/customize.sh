#!/usr/bin/env bash
#
# GoRhanHee kernel implant for dm1q, matched to alrigroup/un1ca-carbon
# carbon_ours/kernel_engine. Replaces boot Image, vendor_boot ramdisk
# modules, and vendor_dlkm/system_dlkm together.
#
# Do not install an EXIT trap here. apply_modules sources this file, and a
# trap would replace make_rom's build-outcome trap.
SKIPUNZIP=1

if [ "$TARGET_CODENAME" != "dm1q" ]; then
    LOG "- Skipping GoRhanHee Kernel integration (target is not dm1q: ${TARGET_CODENAME:-unknown})"
    return 0 2>/dev/null || exit 0
fi

LOG_STEP_IN "- Integrating GoRhanHee Kernel (Linux 5.15.220 + KernelSU-Next + SUSFS) for Galaxy S23 (dm1q)"

GORHANHEE_ZIP="$MODPATH/gorhanhee/GoRhanHee_Kernel.zip"
[ -f "$GORHANHEE_ZIP" ] || ABORT "GoRhanHee kernel zip not found: ${GORHANHEE_ZIP//$SRC_DIR\//}"

ENGINE_TMP="$(mktemp -d "${TMP_DIR:-/tmp}/kernel_engine.XXXXXX")"
GORHANHEE_DIR="$ENGINE_TMP/gorhanhee"
mkdir -p "$GORHANHEE_DIR" || ABORT "Failed to create kernel extract dir"

LOG "- Extracting GoRhanHee Image, DLKM images, and ramdisk modules"
unzip -qo "$GORHANHEE_ZIP" -d "$GORHANHEE_DIR" \
    "Image" "vendor_dlkm.img" "system_dlkm.img" "sm8550_ramdisk/*" \
    || ABORT "Failed to extract GoRhanHee assets from zip"

IMAGE_SRC="$GORHANHEE_DIR/Image"
VENDOR_DLKM_SRC="$GORHANHEE_DIR/vendor_dlkm.img"
SYSTEM_DLKM_SRC="$GORHANHEE_DIR/system_dlkm.img"
RAMDISK_MODULES_SRC="$GORHANHEE_DIR/sm8550_ramdisk/ramdisk/lib/modules"

[ -f "$IMAGE_SRC" ] || ABORT "GoRhanHee Image not found in kernel zip"
[ -f "$VENDOR_DLKM_SRC" ] || ABORT "GoRhanHee vendor_dlkm.img not found in kernel zip"
[ -f "$SYSTEM_DLKM_SRC" ] || ABORT "GoRhanHee system_dlkm.img not found in kernel zip"
[ -d "$RAMDISK_MODULES_SRC" ] || ABORT "GoRhanHee ramdisk modules not found in kernel zip"

MAGISKBOOT_SRC=""
for candidate in \
    "$SRC_DIR/unica/mods/rezoss/ksu-next/magiskboot" \
    "$SRC_DIR/prebuilts/tools/linux-x86/magiskboot" \
    "$TOOLS_DIR/bin/magiskboot" \
    "$(command -v magiskboot 2>/dev/null || true)"; do
    if [ -n "$candidate" ] && [ -f "$candidate" ]; then
        MAGISKBOOT_SRC="$candidate"
        break
    fi
done
[ -n "$MAGISKBOOT_SRC" ] || ABORT "magiskboot not found"

# Source tree may be noexec and the vendored binary is mode 644.
MAGISKBOOT="$ENGINE_TMP/magiskboot"
cp -f "$MAGISKBOOT_SRC" "$MAGISKBOOT" || ABORT "Failed to copy magiskboot"
chmod +x "$MAGISKBOOT" || ABORT "Failed to mark magiskboot executable"

_KERNEL_ENGINE_CLEANUP() {
    rm -rf "$ENGINE_TMP"
}

# =============================================================================
# 1. REPACK BOOT.IMG WITH GORHANHEE IMAGE
# =============================================================================
TARGET_BOOT="$WORK_DIR/kernel/boot.img"
if [ -f "$TARGET_BOOT" ]; then
    LOG "- Repacking boot.img with GoRhanHee Linux 5.15.220 kernel Image"
    BOOT_TMP="$ENGINE_TMP/boot"
    mkdir -p "$BOOT_TMP"
    cp -f "$TARGET_BOOT" "$BOOT_TMP/boot.img" || {
        _KERNEL_ENGINE_CLEANUP
        ABORT "Failed to copy boot.img"
    }

    (
        cd "$BOOT_TMP" || exit 1
        "$MAGISKBOOT" unpack -n -h boot.img || exit 1
        cp -f "$IMAGE_SRC" kernel || exit 1
        PATCHVBMETAFLAG=false "$MAGISKBOOT" repack boot.img new-boot.img || exit 1
        [ -f new-boot.img ] || exit 1
        cp -f new-boot.img "$TARGET_BOOT" || exit 1
    ) || {
        _KERNEL_ENGINE_CLEANUP
        ABORT "Failed to repack boot.img with GoRhanHee kernel Image"
    }
    LOG "- boot.img repacked with GoRhanHee Kernel"
else
    LOGW "Target boot.img not found at ${TARGET_BOOT//$SRC_DIR\//}; skipping boot.img repack"
fi

# =============================================================================
# 2. REPACK VENDOR_BOOT.IMG WITH GORHANHEE RAMDISK MODULES
# =============================================================================
TARGET_VBOOT="$WORK_DIR/kernel/vendor_boot.img"
if [ -f "$TARGET_VBOOT" ]; then
    LOG "- Repacking vendor_boot.img with GoRhanHee ramdisk modules"
    VBOOT_TMP="$ENGINE_TMP/vendor_boot"
    mkdir -p "$VBOOT_TMP"
    cp -f "$TARGET_VBOOT" "$VBOOT_TMP/vendor_boot.img" || {
        _KERNEL_ENGINE_CLEANUP
        ABORT "Failed to copy vendor_boot.img"
    }

    (
        cd "$VBOOT_TMP" || exit 1
        "$MAGISKBOOT" unpack -n -h vendor_boot.img
        vb_status=$?
        case "$vb_status" in
            0|3) ;;
            *) exit 1 ;;
        esac

        RAMDISK_RAW=""
        for cand in ramdisk.cpio vendor_ramdisk/*.cpio vendor_ramdisk/ramdisk.cpio; do
            if [ -f "$cand" ]; then
                RAMDISK_RAW="$cand"
                break
            fi
        done
        [ -n "$RAMDISK_RAW" ] || exit 1

        if cpio -it -F "$RAMDISK_RAW" >/dev/null 2>&1; then
            cp -f "$RAMDISK_RAW" platform.cpio
        else
            "$MAGISKBOOT" decompress "$RAMDISK_RAW" platform.cpio || exit 1
        fi

        if "$MAGISKBOOT" cpio platform.cpio "exists first_stage_ramdisk/fstab.qcom"; then
            "$MAGISKBOOT" cpio platform.cpio "extract first_stage_ramdisk/fstab.qcom fstab.qcom" || exit 1
            awk '
                BEGIN { OFS = "\t" }
                $1 == "vendor_dlkm" || $1 == "system_dlkm" {
                    count = split($5, flags, ",")
                    value = ""
                    for (i = 1; i <= count; i++) {
                        if (flags[i] ~ /^avb(=|$)/)
                            continue
                        value = value (value == "" ? "" : ",") flags[i]
                    }
                    $5 = value
                }
                { print }
            ' fstab.qcom > fstab.qcom.tmp && mv -f fstab.qcom.tmp fstab.qcom
        fi

        cpio -it -F platform.cpio > module-entries || exit 1
        CPIO_ACTIONS=()
        while IFS= read -r entry; do
            case "$entry" in
                lib/modules|lib/modules/*|./lib/modules|./lib/modules/*)
                    CPIO_ACTIONS+=("rm $entry")
                    ;;
            esac
        done < module-entries

        CPIO_ACTIONS+=("mkdir 0755 lib" "mkdir 0755 lib/modules")
        for mod in "$RAMDISK_MODULES_SRC"/*; do
            [ -f "$mod" ] || continue
            mod_name="${mod##*/}"
            CPIO_ACTIONS+=("add 0644 lib/modules/$mod_name $mod")
        done

        if [ -f fstab.qcom ]; then
            CPIO_ACTIONS+=("add 0644 first_stage_ramdisk/fstab.qcom fstab.qcom")
        fi

        "$MAGISKBOOT" cpio platform.cpio "${CPIO_ACTIONS[@]}" || exit 1
        "$MAGISKBOOT" compress=lz4_legacy platform.cpio "$RAMDISK_RAW" || exit 1
        PATCHVBMETAFLAG=false "$MAGISKBOOT" repack vendor_boot.img new-vendor_boot.img || exit 1
        [ -f new-vendor_boot.img ] || exit 1
        cp -f new-vendor_boot.img "$TARGET_VBOOT" || exit 1
    ) || {
        _KERNEL_ENGINE_CLEANUP
        ABORT "Failed to repack vendor_boot.img with GoRhanHee ramdisk modules"
    }
    LOG "- vendor_boot.img repacked with GoRhanHee ramdisk modules"
else
    LOGW "Target vendor_boot.img not found at ${TARGET_VBOOT//$SRC_DIR\//}; skipping vendor_boot repack"
fi

# =============================================================================
# 3. EXTRACT DLKM MODULES AND REGENERATE FS_CONFIG / FILE_CONTEXTS
# =============================================================================
LOG "- Extracting GoRhanHee vendor_dlkm and system_dlkm"

FSCK_EROFS="$(command -v fsck.erofs 2>/dev/null || true)"
if [ -z "$FSCK_EROFS" ] && [ -x "$TOOLS_DIR/bin/fsck.erofs" ]; then
    FSCK_EROFS="$TOOLS_DIR/bin/fsck.erofs"
fi
[ -n "$FSCK_EROFS" ] || {
    _KERNEL_ENGINE_CLEANUP
    ABORT "fsck.erofs not found; required to extract GoRhanHee DLKM images"
}

DLKM_EXTRACT_TMP="$ENGINE_TMP/dlkm_extract"
mkdir -p "$DLKM_EXTRACT_TMP/vendor_dlkm" "$DLKM_EXTRACT_TMP/system_dlkm"
"$FSCK_EROFS" --extract="$DLKM_EXTRACT_TMP/vendor_dlkm" "$VENDOR_DLKM_SRC" \
    || { _KERNEL_ENGINE_CLEANUP; ABORT "Failed to extract vendor_dlkm.img"; }
"$FSCK_EROFS" --extract="$DLKM_EXTRACT_TMP/system_dlkm" "$SYSTEM_DLKM_SRC" \
    || { _KERNEL_ENGINE_CLEANUP; ABORT "Failed to extract system_dlkm.img"; }

[ -d "$WORK_DIR/vendor_dlkm" ] || {
    _KERNEL_ENGINE_CLEANUP
    ABORT "work_dir vendor_dlkm partition is missing"
}
[ -d "$WORK_DIR/system_dlkm" ] || {
    _KERNEL_ENGINE_CLEANUP
    ABORT "work_dir system_dlkm partition is missing"
}

LOG "- Replacing modules in vendor_dlkm/lib/modules"
rm -rf "$WORK_DIR/vendor_dlkm/lib/modules"
mkdir -p "$WORK_DIR/vendor_dlkm/lib/modules"
cp -a "$DLKM_EXTRACT_TMP/vendor_dlkm/lib/modules/." "$WORK_DIR/vendor_dlkm/lib/modules/" \
    || { _KERNEL_ENGINE_CLEANUP; ABORT "Failed to copy vendor_dlkm modules"; }
if [ -d "$DLKM_EXTRACT_TMP/vendor_dlkm/etc" ]; then
    rm -rf "$WORK_DIR/vendor_dlkm/etc"
    mkdir -p "$WORK_DIR/vendor_dlkm/etc"
    cp -a "$DLKM_EXTRACT_TMP/vendor_dlkm/etc/." "$WORK_DIR/vendor_dlkm/etc/" \
        || { _KERNEL_ENGINE_CLEANUP; ABORT "Failed to copy vendor_dlkm etc"; }
fi

LOG "- Replacing modules in system_dlkm/lib/modules"
rm -rf "$WORK_DIR/system_dlkm/lib/modules"
mkdir -p "$WORK_DIR/system_dlkm/lib/modules"
cp -a "$DLKM_EXTRACT_TMP/system_dlkm/lib/modules/." "$WORK_DIR/system_dlkm/lib/modules/" \
    || { _KERNEL_ENGINE_CLEANUP; ABORT "Failed to copy system_dlkm modules"; }
if [ -d "$DLKM_EXTRACT_TMP/system_dlkm/etc" ]; then
    rm -rf "$WORK_DIR/system_dlkm/etc"
    mkdir -p "$WORK_DIR/system_dlkm/etc"
    cp -a "$DLKM_EXTRACT_TMP/system_dlkm/etc/." "$WORK_DIR/system_dlkm/etc/" \
        || { _KERNEL_ENGINE_CLEANUP; ABORT "Failed to copy system_dlkm etc"; }
fi

_KERNEL_ENGINE_REBUILD_CONFIGS() {
    local PART="$1"
    local PART_DIR="$WORK_DIR/$PART"
    local FSC="$WORK_DIR/configs/fs_config-$PART"
    local FC="$WORK_DIR/configs/file_context-$PART"
    local item rel esc_rel

    [ -d "$PART_DIR" ] || return 0
    LOG "- Regenerating fs_config and file_contexts for $PART"
    mkdir -p "$WORK_DIR/configs"

    {
        echo " 0 0 755 capabilities=0x0"
        while IFS= read -r item; do
            rel="${item#$PART_DIR/}"
            [ -n "$rel" ] || continue
            if [ -d "$item" ]; then
                echo "$PART/$rel 0 0 755 capabilities=0x0"
            else
                echo "$PART/$rel 0 0 644 capabilities=0x0"
            fi
        done < <(find "$PART_DIR" -mindepth 1 | sort)
    } > "$FSC"

    {
        if [ "$PART" = "system_dlkm" ]; then
            echo "/$PART u:object_r:system_dlkm_file:s0"
        else
            echo "/$PART u:object_r:vendor_file:s0"
            echo "/$PART/etc u:object_r:vendor_configs_file:s0"
        fi
        while IFS= read -r item; do
            rel="${item#$PART_DIR/}"
            [ -n "$rel" ] || continue
            esc_rel="$(printf '%s' "$rel" | sed -e 's/[.[\*^$()+?{|]/\\&/g')"
            if [ "$PART" = "system_dlkm" ]; then
                echo "/$PART/$esc_rel u:object_r:system_dlkm_file:s0"
            elif [[ "$rel" == "etc"* ]]; then
                echo "/$PART/$esc_rel u:object_r:vendor_configs_file:s0"
            else
                echo "/$PART/$esc_rel u:object_r:vendor_file:s0"
            fi
        done < <(find "$PART_DIR" -mindepth 1 | sort)
    } > "$FC"
    sort -o "$FC" "$FC"
}

_KERNEL_ENGINE_REBUILD_CONFIGS "vendor_dlkm" || {
    _KERNEL_ENGINE_CLEANUP
    ABORT "Failed to regenerate vendor_dlkm configs"
}
_KERNEL_ENGINE_REBUILD_CONFIGS "system_dlkm" || {
    _KERNEL_ENGINE_CLEANUP
    ABORT "Failed to regenerate system_dlkm configs"
}

_KERNEL_ENGINE_CLEANUP
unset -f _KERNEL_ENGINE_CLEANUP _KERNEL_ENGINE_REBUILD_CONFIGS

LOG_STEP_OUT
LOG "- GoRhanHee Kernel and matching DLKMs integrated for dm1q"
