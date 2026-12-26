#!/usr/bin/env bash
# Copyright (c) 2025 Salvo Giangreco
# SPDX-License-Identifier: GPL-3.0-or-later

# [
source "$SRC_DIR/scripts/utils/build_utils.sh" || exit 1

# Integrity protection and the ZIP changelog are opt-in for this invocation.
export NPL_PACKAGE_SHA=false
export NPL_CHANGELOG=false
export UNICA_PACKAGE_SHA=false
export UNICA_CHANGELOG=false
for option in "$@"; do
    if [[ "$option" == "-sha" ]]; then
        export NPL_PACKAGE_SHA=true
        export UNICA_PACKAGE_SHA=true
    fi
    if [[ "$option" == "-c" ]] || [[ "$option" == "--changelog" ]]; then
        export NPL_CHANGELOG=true
        export UNICA_CHANGELOG=true
    fi
done

FORCE=false
BUILD_ROM=false
BUILD_TARGET_FILES=true
BUILD_FLASHABLE_ZIP=true
BUILD_DIRECT_FLASHABLE_ZIP=false

START_TIME="$(date +%s)"

SOURCE_FIRMWARE_PATH="$(cut -d "/" -f 1 -s <<< "$SOURCE_FIRMWARE")_$(cut -d "/" -f 2 -s <<< "$SOURCE_FIRMWARE")"
TARGET_FIRMWARE_PATH="$(cut -d "/" -f 1 -s <<< "$TARGET_FIRMWARE")_$(cut -d "/" -f 2 -s <<< "$TARGET_FIRMWARE")"

GET_WORK_DIR_HASH()
{
    find "$SRC_DIR/unica" "$SRC_DIR/target/$TARGET_CODENAME" -type f -print0 | \
        sort -z | xargs -0 sha1sum | sha1sum | cut -d " " -f 1
}

PREPARE_SCRIPT()
{
    while [ "$#" != 0 ]; do
        if [[ "$1" == "--force" ]] || [[ "$1" == "-f" ]]; then
            FORCE=true
        elif [[ "$1" == "--no-target-files" ]] || [[ "$1" == "-x" ]]; then
            BUILD_TARGET_FILES=false
            BUILD_FLASHABLE_ZIP=false
            BUILD_DIRECT_FLASHABLE_ZIP=false
        elif [[ "$1" == "--build-rom-zip" ]] || [[ "$1" == "-z" ]]; then
            BUILD_TARGET_FILES=true
            BUILD_FLASHABLE_ZIP=true
            BUILD_DIRECT_FLASHABLE_ZIP=false
        elif [[ "$1" == "--build-rom-direct" ]] || [[ "$1" == "-r" ]]; then
            BUILD_TARGET_FILES=false
            BUILD_FLASHABLE_ZIP=false
            BUILD_DIRECT_FLASHABLE_ZIP=true
        elif [[ "$1" == "-sha" ]] || [[ "$1" == "-c" ]] || [[ "$1" == "--changelog" ]]; then
            : # Already exported above.
        else
            if [[ "$1" == "-"* ]]; then
                LOGE "Unknown option: $1"
            fi
            PRINT_USAGE
            exit 1
        fi

        shift
    done
}

# shellcheck disable=SC2317,SC2329
PRINT_BUILD_OUTCOME()
{
    local EXIT_CODE="$?"
    local END_TIME
    local ESTIMATED

    END_TIME="$(date +%s)"
    ESTIMATED="$((END_TIME - START_TIME))"

    if [ "$EXIT_CODE" != "0" ]; then
        echo -n -e '\n\033[1;31m'"Build failed "
    else
        echo -n -e '\n\033[1;32m'"Build completed "
    fi
    echo -e "in $((ESTIMATED / 3600))hrs $(((ESTIMATED / 60) % 60))min $((ESTIMATED % 60))sec."'\033[0m\n'
}

PRINT_USAGE()
{
    echo "Usage: make_rom [options]" >&2
    echo " -f, --force : Force ROM build" >&2
    echo " -x, --no-target-files : Do not build target-files zip" >&2
    echo " -z, --build-rom-zip : Build flashable zip" >&2
    echo " -r, --build-rom-direct : Build flashable zip directly without target-files zip" >&2
    echo " -sha : Check ZIP payloads in recovery and write a .sha256 file" >&2
    echo " -c, --changelog : Add unica/changelog.txt to the ZIP" >&2
}
# ]

PREPARE_SCRIPT "$@"
if $NPL_PACKAGE_SHA; then
    case "$TARGET_CODENAME" in
        dm1q|dm2q|dm3q) ;;
        *) LOGE "-sha supports dm1q, dm2q, and dm3q"; exit 1 ;;
    esac
    $BUILD_FLASHABLE_ZIP || $BUILD_DIRECT_FLASHABLE_ZIP || { LOGE "-sha requires -r or -z"; exit 1; }
fi
if $NPL_CHANGELOG; then
    $BUILD_FLASHABLE_ZIP || $BUILD_DIRECT_FLASHABLE_ZIP || { LOGE "-c requires -r or -z"; exit 1; }
fi

if $FORCE; then
    BUILD_ROM=true
else
    if [ -f "$WORK_DIR/.completed" ]; then
        if [[ "$(cat "$WORK_DIR/.completed")" == "$(GET_WORK_DIR_HASH)" ]]; then
            LOGW "No changes have been detected in the build environment"
            BUILD_ROM=false
        else
            LOGW "Changes detected in the build environment"
            BUILD_ROM=true
        fi
    else
        BUILD_ROM=true
    fi
fi

trap 'PRINT_BUILD_OUTCOME' EXIT
trap 'echo' INT

if $BUILD_ROM; then
    [ -d "$APKTOOL_DIR" ] && rm -rf "$APKTOOL_DIR"
    [ -f "$WORK_DIR/.completed" ] && rm -f "$WORK_DIR/.completed"

    if [ ! -f "$FW_DIR/$SOURCE_FIRMWARE_PATH/.extracted" ] || [ ! -f "$FW_DIR/$TARGET_FIRMWARE_PATH/.extracted" ]; then
        if [ ! -f "$ODIN_DIR/$SOURCE_FIRMWARE_PATH/.downloaded" ] || [ ! -f "$ODIN_DIR/$TARGET_FIRMWARE_PATH/.downloaded" ]; then
            LOG_STEP_IN true "Downloading required firmwares"
            "$SRC_DIR/scripts/download_fw.sh" || exit 1
            LOG_STEP_OUT
        fi
        LOG_STEP_IN true "Extracting required firmwares"
        "$SRC_DIR/scripts/extract_fw.sh" || exit 1
        LOG_STEP_OUT
    fi

    LOG_STEP_IN true "Creating work dir"
    "$SRC_DIR/scripts/internal/create_work_dir.sh" || exit 1
    LOG_STEP_OUT

    if [ -d "$SRC_DIR/platform/$TARGET_PLATFORM/patches" ]; then
        LOG_STEP_IN true "Applying platform patches"
        "$SRC_DIR/scripts/internal/apply_modules.sh" "$SRC_DIR/platform/$TARGET_PLATFORM/patches" || exit 1
        LOG_STEP_OUT
    fi
    if [ -d "$SRC_DIR/target/$TARGET_CODENAME/patches" ]; then
        LOG_STEP_IN true "Applying device patches"
        "$SRC_DIR/scripts/internal/apply_modules.sh" "$SRC_DIR/target/$TARGET_CODENAME/patches" || exit 1
        LOG_STEP_OUT
    fi
    if [ -d "$SRC_DIR/unica/patches" ]; then
        LOG_STEP_IN true "Applying ROM patches"
        "$SRC_DIR/scripts/internal/apply_modules.sh" "$SRC_DIR/unica/patches" || exit 1
        LOG_STEP_OUT
    fi

    if [ -d "$SRC_DIR/unica/mods" ]; then
        LOG_STEP_IN true "Applying ROM mods"
        "$SRC_DIR/scripts/internal/apply_modules.sh" "$SRC_DIR/unica/mods" || exit 1
        LOG_STEP_OUT
    fi

    if [ -d "$APKTOOL_DIR" ]; then
        LOG_STEP_IN true "Building APKs/JARs"

        LOG "- Cleaning apktool patch leftovers"
        find "$APKTOOL_DIR" -type f \( -name "*.orig" -o -name "*.rej" \) -delete

        # Each apktool rebuild starts a 1 GiB JVM plus aapt2. Starting every
        # APK at once exhausts an 8 GiB VM: swap fills, and aapt2 is killed
        # with no error after "Building resources with aapt2...".
        MAX_APKTOOL_JOBS=1
        MEM_TOTAL_KB="$(awk '/MemTotal/ { print $2 }' /proc/meminfo)"
        # A VM given 16 GiB usually reports a little under 16777216 KB.
        if [ "${MEM_TOTAL_KB:-0}" -ge 15000000 ]; then
            MAX_APKTOOL_JOBS=4
        elif [ "${MEM_TOTAL_KB:-0}" -ge 11500000 ]; then
            MAX_APKTOOL_JOBS=2
        fi
        LOG "- Rebuilding at most ${MAX_APKTOOL_JOBS} APK/JAR at a time"

        while IFS= read -r f; do
            while [ "$(jobs -rp | wc -l)" -ge "$MAX_APKTOOL_JOBS" ]; do
                wait -n || exit 1
            done
            f="${f/$APKTOOL_DIR\//}"
            PARTITION="$(cut -d "/" -f 1 -s <<< "$f")"
            if [[ "$PARTITION" == "system" ]]; then
                "$SRC_DIR/scripts/apktool.sh" b "system" "$f" &
            else
                "$SRC_DIR/scripts/apktool.sh" b "$PARTITION" "$(cut -d "/" -f 2- -s <<< "$f")" &
            fi
        done < <(find "$APKTOOL_DIR" -type d \( -name "*.apk" -o -name "*.jar" \))

        # shellcheck disable=SC2046
        wait $(jobs -p) || exit 1

        LOG_STEP_OUT
    fi

    echo -n "$(GET_WORK_DIR_HASH)" > "$WORK_DIR/.completed"
fi

if $BUILD_DIRECT_FLASHABLE_ZIP; then
    LOG_STEP_IN true "Creating flashable zip directly"
    "$SRC_DIR/scripts/internal/build_direct_flashable_zip.sh" || exit 1
    LOG_STEP_OUT
elif $BUILD_TARGET_FILES || $BUILD_FLASHABLE_ZIP; then
    ZIP_FILE_NAME="${TARGET_CODENAME}_"
    if [ "$(GET_PROP "system" "ro.unica.version")" ]; then
        ZIP_FILE_NAME+="$(GET_PROP "system" "ro.unica.version")"
    else
        ZIP_FILE_NAME+="$ROM_VERSION"
    fi
    ZIP_FILE_NAME+="-target_files.zip"

    NEED_TARGET_FILES=false
    if [ ! -f "$OUT_DIR/$ZIP_FILE_NAME" ]; then
        NEED_TARGET_FILES=true
    elif $BUILD_ROM; then
        LOGW "Regenerating target-files zip (work dir was rebuilt)"
        rm -f "$OUT_DIR/$ZIP_FILE_NAME"
        NEED_TARGET_FILES=true
    else
        LOGW "File already exists: ${OUT_DIR//$SRC_DIR\//}/$ZIP_FILE_NAME"
    fi

    if $NEED_TARGET_FILES; then
        LOG_STEP_IN true "Creating target-files zip"
        "$SRC_DIR/scripts/internal/create_target_files_zip.sh" "$OUT_DIR/$ZIP_FILE_NAME" || exit 1
        LOG_STEP_OUT
    fi

    if $BUILD_FLASHABLE_ZIP; then
        LOG_STEP_IN true "Creating flashable zip"
        "$SRC_DIR/scripts/build_flashable_zip.sh" "$OUT_DIR/$ZIP_FILE_NAME" || exit 1
        LOG_STEP_OUT
    fi
fi

exit 0