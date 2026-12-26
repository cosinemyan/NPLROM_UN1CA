#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
[[ $# == 2 ]] || { echo "Usage: source buildenv.sh dm3q; $0 ORIGINAL.apk OUTPUT.apk" >&2; exit 2; }
: "${SRC_DIR:?Source buildenv.sh dm3q first}"
MEMORY_PORT_SOURCE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
MEMORY_PORT_INPUT=$(realpath "$1")
MEMORY_PORT_OUTPUT=$(realpath -m "$2")
[[ ! -e "$MEMORY_PORT_OUTPUT" ]] || { echo "Refusing to overwrite $MEMORY_PORT_OUTPUT" >&2; exit 1; }
# No byte-level pin: Samsung re-signs/rebuilds One UI Home on every firmware.
# adapt-launcher-patch.py instead proves the hooked methods keep their exact
# anchors and structure and that every launcher member the helpers use exists.
[[ "$(unzip -p "$MEMORY_PORT_INPUT" AndroidManifest.xml | strings -e l | grep -cx 'com.sec.android.app.launcher')" -ge 1 ]] || {
    echo "Input is not One UI Home (com.sec.android.app.launcher)" >&2; exit 1;
}
MEMORY_PORT_TMP=$(mktemp -d /tmp/rezoss-memory-launcher.XXXXXX)
[[ "${UNICA_KEEP_TMP:-false}" == true ]] || trap 'rm -rf -- "$MEMORY_PORT_TMP"' EXIT
"$SRC_DIR/out/tools/bin/apktool" d -r --no-debug-info -j 4 \
    -p "$SRC_DIR/out/tools/apktool/framework" "$MEMORY_PORT_INPUT" -o "$MEMORY_PORT_TMP/decoded"
read -r MEMORY_PORT_GESTURE MEMORY_PORT_HELPER < <(python3 "$MEMORY_PORT_SOURCE/adapt-launcher-patch.py" \
    "$MEMORY_PORT_TMP/decoded" "$MEMORY_PORT_TMP/gestures.patch")
[[ -n "${MEMORY_PORT_GESTURE:-}" && -n "${MEMORY_PORT_HELPER:-}" ]] || {
    echo "Memory gesture patch could not be adapted to this launcher" >&2; exit 1;
}
LC_ALL=C patch --dry-run --fuzz=0 -p1 -d "$MEMORY_PORT_TMP/decoded" -N --forward \
    < "$MEMORY_PORT_TMP/gestures.patch"
LC_ALL=C patch --fuzz=0 --no-backup-if-mismatch -p1 -d "$MEMORY_PORT_TMP/decoded" -N --forward \
    < "$MEMORY_PORT_TMP/gestures.patch"
MEMORY_PORT_GESTURE_DEX="${MEMORY_PORT_GESTURE/smali_/}.dex"
MEMORY_PORT_HELPER_DEX="${MEMORY_PORT_HELPER/smali_/}.dex"
[[ "$MEMORY_PORT_GESTURE" != smali ]] || MEMORY_PORT_GESTURE_DEX=classes.dex
MEMORY_PORT_ASSEMBLE=(smali assemble --api 35)
if ! command -v smali >/dev/null 2>&1; then
    # apktool's assembler writes DEX 039 for API 29, matching the stock launcher.
    # Its newer API levels produce DEX headers that this ART rejects.
    MEMORY_PORT_ASSEMBLE=(java -Xmx1024M -Dfile.encoding=utf-8 -cp "$SRC_DIR/out/tools/bin/apktool.jar"
        com.android.tools.smali.smali.Main assemble --api 29)
fi
"${MEMORY_PORT_ASSEMBLE[@]}" "$MEMORY_PORT_TMP/decoded/$MEMORY_PORT_GESTURE" -o "$MEMORY_PORT_TMP/$MEMORY_PORT_GESTURE_DEX"
"${MEMORY_PORT_ASSEMBLE[@]}" "$MEMORY_PORT_TMP/decoded/$MEMORY_PORT_HELPER" -o "$MEMORY_PORT_TMP/$MEMORY_PORT_HELPER_DEX"
python3 "$MEMORY_PORT_SOURCE/package-dex.py" "$MEMORY_PORT_INPUT" \
    "$MEMORY_PORT_TMP/$MEMORY_PORT_GESTURE_DEX" "$MEMORY_PORT_TMP/$MEMORY_PORT_HELPER_DEX" "$MEMORY_PORT_TMP/unsigned.apk"
MEMORY_PORT_CERT=aosp
if ${ROM_IS_OFFICIAL:-false}; then MEMORY_PORT_CERT=unica; fi
"$SRC_DIR/out/tools/bin/signapk" "$SRC_DIR/security/${MEMORY_PORT_CERT}_platform.x509.pem" \
    "$SRC_DIR/security/${MEMORY_PORT_CERT}_platform.pk8" \
    "$MEMORY_PORT_TMP/unsigned.apk" "$MEMORY_PORT_TMP/signed.apk"
apksigner verify "$MEMORY_PORT_TMP/signed.apk"
zipalign -c -p 4 "$MEMORY_PORT_TMP/signed.apk"
unzip -tq "$MEMORY_PORT_TMP/signed.apk"
mkdir -p "$(dirname "$MEMORY_PORT_OUTPUT")"
cp -p "$MEMORY_PORT_TMP/signed.apk" "$MEMORY_PORT_OUTPUT"
echo "Memory launcher package: $MEMORY_PORT_OUTPUT"
echo "Temporary validation files: $MEMORY_PORT_TMP"
