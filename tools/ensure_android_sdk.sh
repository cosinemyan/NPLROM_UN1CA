#!/usr/bin/env bash
# Source this file. It exports ANDROID_HOME for a host Android SDK that has
# platforms/android-37.0 and build-tools/37.0.0 (aapt2, d8, apksigner, zipalign).
# Several mods (rezoss local-summary, qwen stub, settings, pif, ...) compile
# Java and link APKs against it. When none is installed (fresh Mint VM) a
# minimal SDK is downloaded once into out/tools/android-sdk. No sudo needed.

_ANDROID_SDK_PLATFORM="android-37.0"
_ANDROID_SDK_BUILD_TOOLS="37.0.0"
_ANDROID_CMDLINE_TOOLS_URL="https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"

_android_sdk_ok() {
    [ -n "${1:-}" ] \
        && [ -f "$1/platforms/$_ANDROID_SDK_PLATFORM/android.jar" ] \
        && [ -x "$1/build-tools/$_ANDROID_SDK_BUILD_TOOLS/aapt2" ] \
        && [ -x "$1/build-tools/$_ANDROID_SDK_BUILD_TOOLS/d8" ] \
        && [ -x "$1/build-tools/$_ANDROID_SDK_BUILD_TOOLS/apksigner" ] \
        && [ -x "$1/build-tools/$_ANDROID_SDK_BUILD_TOOLS/zipalign" ] \
        && [ -f "$1/build-tools/$_ANDROID_SDK_BUILD_TOOLS/lib64/libc++.so" ]
}

# zipalign has RUNPATH, which the loader searches after LD_LIBRARY_PATH.
# npl_menu puts out/tools/lib first, and setup.sh can leave an older libc++.so
# there. SDK zipalign then loads that copy and dies with
# "undefined symbol: _ZNSt3__113__hash_memoryEPKvm". Put the SDK's own libc++ first.
_android_sdk_use() {
    local lib="$1/build-tools/$_ANDROID_SDK_BUILD_TOOLS/lib64"
    export ANDROID_HOME="$1"
    export ANDROID_SDK_ROOT="$1"
    case ":${LD_LIBRARY_PATH:-}:" in
        *":$lib:"*) ;;
        *) export LD_LIBRARY_PATH="$lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ;;
    esac
    local za_out
    za_out="$("$1/build-tools/$_ANDROID_SDK_BUILD_TOOLS/zipalign" 2>&1 || true)"
    if [[ "$za_out" != *"Zip alignment utility"* ]]; then
        echo "[!] SDK zipalign cannot start even with $lib/libc++.so" >&2
        echo "$za_out" >&2
        return 1
    fi
}

_ensure_android_sdk() {
    local root="${SRC_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
    local managed="${OUT_DIR:-$root/out}/tools/android-sdk"
    local cand

    for cand in \
            "${ANDROID_HOME:-}" \
            "${ANDROID_SDK_ROOT:-}" \
            "${HOME:-}/Android/Sdk" \
            "/home/cosine/Android/Sdk" \
            "/opt/android-sdk" \
            "/usr/lib/android-sdk" \
            "$managed"; do
        if _android_sdk_ok "$cand"; then
            _android_sdk_use "$cand"
            return $?
        fi
    done

    echo "[>] Android SDK ($_ANDROID_SDK_PLATFORM, build-tools $_ANDROID_SDK_BUILD_TOOLS) not found." >&2
    echo "[>] Installing a minimal SDK into ${managed#"$root"/} (one-time download)..." >&2

    if ! command -v java > /dev/null 2>&1 || ! command -v unzip > /dev/null 2>&1 || ! command -v curl > /dev/null 2>&1; then
        echo "[!] java, unzip and curl are required to install the Android SDK." >&2
        return 1
    fi

    local tmp sdkmanager
    tmp="$(mktemp -d)" || return 1
    if ! curl -fsSL "$_ANDROID_CMDLINE_TOOLS_URL" -o "$tmp/cmdline-tools.zip"; then
        echo "[!] Failed to download Android command-line tools." >&2
        rm -rf "$tmp"
        return 1
    fi

    mkdir -p "$managed/cmdline-tools"
    rm -rf "$managed/cmdline-tools/latest" "$tmp/extract"
    mkdir -p "$tmp/extract"
    unzip -q "$tmp/cmdline-tools.zip" -d "$tmp/extract" || { rm -rf "$tmp"; return 1; }
    mv "$tmp/extract/cmdline-tools" "$managed/cmdline-tools/latest" || { rm -rf "$tmp"; return 1; }
    rm -rf "$tmp"

    sdkmanager="$managed/cmdline-tools/latest/bin/sdkmanager"
    # `yes` ends with SIGPIPE once sdkmanager stops reading, so ignore its status.
    { yes 2> /dev/null || true; } | "$sdkmanager" --sdk_root="$managed" --licenses > /dev/null 2>&1 || true
    if ! { yes 2> /dev/null || true; } | "$sdkmanager" --sdk_root="$managed" \
            "platforms;$_ANDROID_SDK_PLATFORM" "build-tools;$_ANDROID_SDK_BUILD_TOOLS" >&2; then
        echo "[!] sdkmanager failed to install platform/build-tools." >&2
        return 1
    fi

    if _android_sdk_ok "$managed"; then
        echo "[✓] Android SDK installed in ${managed#"$root"/}" >&2
        _android_sdk_use "$managed"
        return $?
    fi

    echo "[!] Android SDK install finished but required files are missing." >&2
    return 1
}

_ensure_android_sdk
_ANDROID_SDK_STATUS=$?
unset -f _ensure_android_sdk _android_sdk_ok _android_sdk_use
unset _ANDROID_SDK_PLATFORM _ANDROID_SDK_BUILD_TOOLS _ANDROID_CMDLINE_TOOLS_URL
# shellcheck disable=SC2317
return "$_ANDROID_SDK_STATUS" 2> /dev/null || exit "$_ANDROID_SDK_STATUS"
