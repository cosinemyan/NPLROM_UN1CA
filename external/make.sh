#!/bin/bash
# Copyright (c) 2025 Salvo Giangreco
# SPDX-License-Identifier: GPL-3.0-or-later

# [
BUILD()
{
    local PDR
    PDR="$(pwd)"

    local NAME="$1"; shift
    local DIR="$1"; shift
    local CMDS=("$@")

    LOG "- Building $NAME..."

    cd "$DIR" || return 1
    for CMD in "${CMDS[@]}"; do
        local OUT
        OUT="$(eval "$CMD" 2>&1)"
        # shellcheck disable=SC2181,SC2291
        if [ $? -ne 0 ]; then
            echo -e    '\033[1;31m'"BUILD FAILED!"'\033[0m\n' >&2
            echo -e    '\033[0;31m'"$CMD"'\033[0m\n' >&2
            echo -n -e '\033[0;33m' >&2
            echo -n    "$OUT" >&2
            echo -e    '\033[0m' >&2
            exit 1
        fi
    done
    cd "$PDR" || return 1

    return 0
}

CHECK_TOOLS()
{
    local EXECUTABLES=("$@")

    local EXISTS=true
    for i in "${EXECUTABLES[@]}"; do
        [ ! -f "$TOOLS_DIR/bin/$i" ] && EXISTS=false
    done

    $EXISTS
}

GET_CMAKE_FLAGS()
{
    local FLAGS

    FLAGS+="-DCMAKE_SYSTEM_NAME=\"$(uname -s)\" "
    FLAGS+="-DCMAKE_SYSTEM_PROCESSOR=\"$(uname -m)\" "
    FLAGS+="-DCMAKE_BUILD_TYPE=\"Release\" "
    if type ccache &> /dev/null; then
        FLAGS+="-DCMAKE_C_COMPILER_LAUNCHER=\"ccache\" "
        FLAGS+="-DCMAKE_CXX_COMPILER_LAUNCHER=\"ccache\" "
    fi
    FLAGS+="-DCMAKE_C_COMPILER=\"clang\" "
    FLAGS+="-DCMAKE_CXX_COMPILER=\"clang++\""
    if [ -d "$SRC_DIR/tools/include" ]; then
        FLAGS+=" -DCMAKE_CXX_FLAGS=\"-I$SRC_DIR/tools/include\""
        FLAGS+=" -DCMAKE_C_FLAGS=\"-I$SRC_DIR/tools/include\""
    fi
    # clang+lld -static needs explicit -L for libc.a / libstdc++.a
    local LFLAGS="" d gcc_lib
    for d in /usr/lib64 /usr/lib /usr/lib/x86_64-linux-gnu /usr/lib/aarch64-linux-gnu; do
        [ -d "$d" ] && LFLAGS+=" -L$d"
    done
    gcc_lib="$(dirname "$(gcc -print-file-name=libgcc.a 2>/dev/null || true)")"
    [ -n "$gcc_lib" ] && [ -d "$gcc_lib" ] && LFLAGS+=" -L$gcc_lib"
    [ -n "$LFLAGS" ] && FLAGS+=" -DCMAKE_EXE_LINKER_FLAGS=\"${LFLAGS# }\""

    echo "$FLAGS"
}

# shellcheck disable=SC1007,SC2164
# https://android.googlesource.com/platform/build/+/refs/tags/android-15.0.0_r1/envsetup.sh#18
GET_SRC_DIR()
{
    local TOPFILE="unica/configs/version.sh"
    if [ -n "$SRC_DIR" ] && [ -f "$SRC_DIR/$TOPFILE" ]; then
        # The following circumlocution ensures we remove symlinks from SRC_DIR.
        (cd "$SRC_DIR"; PWD= /bin/pwd)
    else
        if [ -f "$TOPFILE" ]; then
            # The following circumlocution (repeated below as well) ensures
            # that we record the true directory name and not one that is
            # faked up with symlink names.
            PWD= /bin/pwd
        else
            local HERE="$PWD"
            local T=
            while [ \( ! \( -f "$TOPFILE" \) \) ] && [ \( "$PWD" != "/" \) ]; do
                \cd ..
                T="$(PWD= /bin/pwd -P)"
            done
            \cd "$HERE"
            if [ -f "$T/$TOPFILE" ]; then
                echo "$T"
            fi
        fi
    fi
}

# https://github.com/canonical/snapd/blob/ec7ea857712028b7e3be7a5f4448df575216dbfd/release/release.go#L169-L190
IS_WSL()
{
    if [ -e "/proc/sys/fs/binfmt_misc/WSLInterop" ] || [ -e "/run/WSL" ]; then
        echo "ON"
    else
        echo "OFF"
    fi
}
# ]

SRC_DIR="$(GET_SRC_DIR)"
if [ ! "$SRC_DIR" ]; then
    echo "Couldn't locate the top of the tree. Try setting SRC_DIR." >&2
    exit 1
else
    source "$SRC_DIR/scripts/utils/log_utils.sh" || exit 1
fi
OUT_DIR="$SRC_DIR/out"
TOOLS_DIR="$OUT_DIR/tools"

mkdir -p "$TOOLS_DIR/bin"

ANDROID_TOOLS=true
APKTOOL=true
EROFS_UTILS=true
IMG2SDAT=true
SAMLOADER=true
SIGNAPK=true

ANDROID_TOOLS_EXEC=(
    "adb" "append2simg" "avbtool" "bsdiff" "bspatch" "e2fsdroid"
    "ext2simg" "fastboot" "fec" "gki/generate_gki_certificate.py"
    "img2simg" "lpadd" "lpdump" "lpflash" "lpmake"
    "lpunpack" "make_f2fs" "mkbootfs" "mkbootimg" "mkdtboimg" "mke2fs"
    "mke2fs.android" "mke2fs.conf" "mkf2fsuserimg" "mkuserimg_mke2fs"
    "repack_bootimg" "simg2img" "sload_f2fs" "unpack_bootimg" "zipalign"
)
CHECK_TOOLS "${ANDROID_TOOLS_EXEC[@]}" && ANDROID_TOOLS=false
APKTOOL_EXEC=(
    "apktool" "apktool.jar"
)
CHECK_TOOLS "${APKTOOL_EXEC[@]}" && APKTOOL=false
# Stock iBotPeaches 3.x has no -srp; UN1CA needs the aapt-optimization patch.
if ! $APKTOOL && [ -x "$TOOLS_DIR/bin/apktool" ]; then
    if ! "$TOOLS_DIR/bin/apktool" b --help 2>&1 | grep -q 'shorten-res-paths'; then
        APKTOOL=true
    fi
fi
EROFS_UTILS_EXEC=(
    "dump.erofs" "extract.erofs" "fsck.erofs" "fuse.erofs" "mkfs.erofs"
)
CHECK_TOOLS "${EROFS_UTILS_EXEC[@]}" && EROFS_UTILS=false
IMG2SDAT_EXEC=(
    "blockimgdiff.py" "common.py" "images.py" "img2sdat" "rangelib.py" "sparse_img.py"
)
CHECK_TOOLS "${IMG2SDAT_EXEC[@]}" && IMG2SDAT=false
SAMLOADER_EXEC=(
    "../venv/bin/samloader"
)
CHECK_TOOLS "${SAMLOADER_EXEC[@]}" && SAMLOADER=false
SIGNAPK_EXEC=(
    "signapk" "signapk.jar"
)
CHECK_TOOLS "${SIGNAPK_EXEC[@]}" && SIGNAPK=false
# AOSP prebuilt stub (~3MB) cannot sign APEX (missing conscrypt JNI).
if ! $SIGNAPK && [ -f "$TOOLS_DIR/bin/signapk.jar" ]; then
    if [ "$(stat -c%s "$TOOLS_DIR/bin/signapk.jar")" -le 8000000 ]; then
        SIGNAPK=true
    fi
fi
# Class file 65 (Java 21) fails on JDK 17 with UnsupportedClassVersionError.
if ! $SIGNAPK && [ -f "$TOOLS_DIR/bin/signapk.jar" ]; then
    _signapk_major="$(unzip -p "$TOOLS_DIR/bin/signapk.jar" com/android/signapk/SignApk.class 2>/dev/null | od -An -t u1 -j 6 -N 2 | awk '{print $1*256+$2}')"
    _java_spec="$(java -XshowSettings:properties -version 2>&1 | awk -F'= *' '/java.specification.version/ { print $2; exit }')"
    if [ "$_java_spec" = "1.8" ]; then
        _java_max=52
    elif [ -n "$_java_spec" ]; then
        _java_max=$((${_java_spec%%.*} + 44))
    fi
    if [ -n "${_signapk_major:-}" ] && [ -n "${_java_max:-}" ] && [ "$_signapk_major" -gt "$_java_max" ]; then
        SIGNAPK=true
    fi
    unset _signapk_major _java_spec _java_max
fi

if [[ "$1" == "--check-tools" ]]; then
    if ! $ANDROID_TOOLS && \
            ! $APKTOOL && \
            ! $EROFS_UTILS && \
            ! $IMG2SDAT && \
            ! $SAMLOADER && \
            ! $SIGNAPK; then
        exit 0
    else
        exit 1
    fi
elif [ "$1" ]; then
    echo "Usage: $(basename "$0" | sed 's/build_dependencies.sh/build_dependencies/')" >&2
    echo "This script does not accept any arguments." >&2
    exit 1
fi

if $ANDROID_TOOLS; then
    ANDROID_TOOLS_CMDS=(
        "git submodule foreach --recursive \"git am --abort || true\""
        "cmake -B \"build\" $(GET_CMAKE_FLAGS) -DANDROID_TOOLS_USE_BUNDLED_FMT=ON -DANDROID_TOOLS_USE_BUNDLED_LIBUSB=ON"
        "make -C \"build\" -j\"$(nproc)\""
        "find \"build/vendor\" -maxdepth 1 -type f -exec test -x {} \; -exec cp -a {} \"$TOOLS_DIR/bin\" \;"
        "cp -a \"vendor/avb/avbtool.py\" \"$TOOLS_DIR/bin/avbtool\""
        "cp -a \"vendor/mkbootimg/mkbootimg.py\" \"$TOOLS_DIR/bin/mkbootimg\""
        "cp -a \"vendor/mkbootimg/repack_bootimg.py\" \"$TOOLS_DIR/bin/repack_bootimg\""
        "cp -a \"vendor/mkbootimg/unpack_bootimg.py\" \"$TOOLS_DIR/bin/unpack_bootimg\""
        "cp -a \"vendor/libufdt/utils/src/mkdtboimg.py\" \"$TOOLS_DIR/bin/mkdtboimg\""
        "mkdir -p \"$TOOLS_DIR/bin/gki\""
        "cp -a \"vendor/mkbootimg/gki/generate_gki_certificate.py\" \"$TOOLS_DIR/bin/gki/generate_gki_certificate.py\""
        "ln -sf \"$TOOLS_DIR/bin/mke2fs.android\" \"$TOOLS_DIR/bin/mke2fs\""
        "cp -a \"../ext4_utils/mkuserimg_mke2fs.py\" \"$TOOLS_DIR/bin/mkuserimg_mke2fs.py\""
        "ln -sf \"$TOOLS_DIR/bin/mkuserimg_mke2fs.py\" \"$TOOLS_DIR/bin/mkuserimg_mke2fs\""
        "cp -a \"../ext4_utils/mke2fs.conf\" \"$TOOLS_DIR/bin/mke2fs.conf\""
        "cp -a \"../f2fs_utils/mkf2fsuserimg.sh\" \"$TOOLS_DIR/bin/mkf2fsuserimg\""
    )

    BUILD "android-tools" "$SRC_DIR/external/android-tools" "${ANDROID_TOOLS_CMDS[@]}"
fi
if $APKTOOL; then
    # shellcheck source=/dev/null
    source "$SRC_DIR/tools/ensure_build_jdk.sh"

    APKTOOL_CMDS=(
        "git reset --hard"
        "git apply \"$SRC_DIR/external/patches/apktool/0001-feat-support-aapt-optimization.patch\""
        "./gradlew shadowJar -x test --no-daemon"
        "cp -a \"scripts/linux/apktool\" \"$TOOLS_DIR/bin\""
        "cp -a \"brut.apktool/apktool-cli/build/libs/apktool-cli.jar\" \"$TOOLS_DIR/bin/apktool.jar\""
    )

    BUILD "apktool" "$SRC_DIR/external/apktool" "${APKTOOL_CMDS[@]}"
fi
if $EROFS_UTILS; then
    EROFS_UTILS_CMDS=(
        "cmake -S \"build/cmake\" -B \"out\" $(GET_CMAKE_FLAGS) -DRUN_ON_WSL=\"$(IS_WSL)\" -DENABLE_FULL_LTO=\"ON\" -DMAX_BLOCK_SIZE=\"4096\""
        "make -C \"out\" -j\"$(nproc)\""
        "find \"out/erofs-tools\" -maxdepth 1 -type f -exec test -x {} \; -exec cp -a {} \"$TOOLS_DIR/bin\" \;"
    )

    BUILD "erofs-utils" "$SRC_DIR/external/erofs-utils" "${EROFS_UTILS_CMDS[@]}"
fi
if $IMG2SDAT; then
    IMG2SDAT_CMDS=(
        "test -f \"img2sdat\""
        "find \".\" -maxdepth 1 -type f -exec test -x {} \; -exec cp -a {} \"$TOOLS_DIR/bin\" \;"
    )

    BUILD "img2sdat" "$SRC_DIR/external/img2sdat" "${IMG2SDAT_CMDS[@]}"
fi
if $SAMLOADER; then
    SAMLOADER_CMDS=(
        "python3 -m venv \"$TOOLS_DIR/venv\""
        "source \"$TOOLS_DIR/venv/bin/activate\"; pip3 install ."
    )

    BUILD "samloader" "$SRC_DIR/external/samloader" "${SAMLOADER_CMDS[@]}"
fi
if $SIGNAPK; then
    # Fedora often has java → JRE while javac lives in a different JAVA_HOME.
    # shellcheck source=/dev/null
    source "$SRC_DIR/tools/ensure_build_jdk.sh"
    if [ ! -x "${JAVA_HOME:-}/bin/javac" ]; then
        for _jdk in /usr/lib/jvm/java /usr/lib/jvm/java-latest-openjdk /usr/lib/jvm/java-21-openjdk /usr/lib/jvm/java-17-openjdk; do
            if [ -x "$_jdk/bin/javac" ]; then
                export JAVA_HOME="$_jdk"
                export PATH="$JAVA_HOME/bin:$PATH"
                break
            fi
        done
        unset _jdk
    fi

    SIGNAPK_CMDS=(
        "./gradlew build --init-script \"$SRC_DIR/tools/signapk-release21.init.gradle\""
        "cp -a \"$SRC_DIR/tools/signapk\" \"$TOOLS_DIR/bin/signapk\""
        "cp -a \"signapk/build/libs/signapk-all.jar\" \"$TOOLS_DIR/bin/signapk.jar\""
    )

    BUILD "signapk" "$SRC_DIR/external/signapk" "${SIGNAPK_CMDS[@]}"
fi

exit 0
