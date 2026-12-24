#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build the ROM Gemma GPU backend; model weights remain separate.
set -euo pipefail
: "${SRC_DIR:?Source buildenv.sh dm3q first}"
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
OUTPUT_DIR=${1:?Usage: build.sh NEW_OUTPUT_DIRECTORY}
[[ ! -e "$OUTPUT_DIR" ]] || { echo "Refusing existing output directory: $OUTPUT_DIR" >&2; exit 1; }
SDK=${ANDROID_HOME:-$HOME/Android/Sdk}; TOOLS=$SDK/build-tools/37.0.0
# LiteRT-LM 0.19 classes are Java 21 bytecode. javac 17 stops with
# "class file has wrong version 65.0, should be 61.0".
javac_major() { "$1" -version 2>&1 | awk '{print $2; exit}' | cut -d. -f1; }
gemma_javac_ok() {
    local major
    [[ -n "${1:-}" && -x "$1" ]] || return 1
    major=$(javac_major "$1")
    [[ "$major" =~ ^[0-9]+$ && "$major" -ge 21 ]]
}
GEMMA_JAVAC=""
for _javac in \
    "${JAVA_HOME:+$JAVA_HOME/bin/javac}" \
    "$(command -v javac || true)" \
    "$SRC_DIR/out/tools/jdk-21/bin/javac" \
    /usr/lib/jvm/java-21-openjdk/bin/javac \
    /usr/lib/jvm/java-21/bin/javac; do
    if gemma_javac_ok "$_javac"; then
        GEMMA_JAVAC=$_javac
        break
    fi
done
unset _javac
if [[ -z "$GEMMA_JAVAC" ]]; then
    _jdk21="$SRC_DIR/out/tools/jdk-21"
    if ! gemma_javac_ok "$_jdk21/bin/javac"; then
        echo "LiteRT-LM needs JDK 21 or newer. Downloading Temurin JDK 21..."
        mkdir -p "$(dirname "$_jdk21")"
        _tar=$(mktemp /tmp/npl-temurin21.XXXXXX.tar.gz)
        curl -fsSL "https://api.adoptium.net/v3/binary/latest/21/ga/linux/x64/jdk/hotspot/normal/eclipse?project=jdk" \
            -o "$_tar"
        rm -rf "$_jdk21"
        mkdir -p "$_jdk21"
        tar -xzf "$_tar" -C "$_jdk21" --strip-components=1
        rm -f "$_tar"
        unset _tar
    fi
    GEMMA_JAVAC="$_jdk21/bin/javac"
    unset _jdk21
fi
gemma_javac_ok "$GEMMA_JAVAC" || { echo "No JDK 21+ javac found for the Gemma backend" >&2; exit 1; }
echo "Gemma javac: $GEMMA_JAVAC ($("$GEMMA_JAVAC" -version 2>&1))"
WORK=$(mktemp -d /tmp/unica-gemma-backends.XXXXXX)
BASE=$ROOT/prebuilt/AIOS-V73-base.apk
printf '%s  %s\n' aef3822a21d4c8821bbfd0b8db2630d8db7b3a1f86bd3d3e9c5e2a0f7fbd5a8c "$BASE" | sha256sum -c -
python3 "$HERE/fetch_runtime.py" "$WORK/deps" "${GEMMA_RUNTIME_CACHE:-$SRC_DIR/out/archived/gemma4-e2b-device-20261031}"
python3 - "$WORK" <<'PY'
from pathlib import Path
from zipfile import ZipFile
import sys
work=Path(sys.argv[1])
with ZipFile(work/'deps/litertlm-android-0.19.0.aar') as z:
    (work/'deps/litertlm-classes.jar').write_bytes(z.read('classes.jar'))
    (work/'deps/liblitertlm_jni.so').write_bytes(z.read('jni/arm64-v8a/liblitertlm_jni.so'))
PY
mkdir -p "$OUTPUT_DIR"
for BACKEND in gpu; do
    STAGE=$WORK/$BACKEND
    mkdir -p "$STAGE/classes" "$STAGE/dex"
    cp -a "$ROOT/backend" "$STAGE/"
    patch --dry-run --fuzz=0 -p1 -d "$STAGE" -i "$HERE/0001-Use-LiteRT-for-local-inference.patch"
    patch --fuzz=0 -p1 -d "$STAGE" -i "$HERE/0001-Use-LiteRT-for-local-inference.patch"
    patch --dry-run --fuzz=0 -p1 -d "$STAGE" -i "$HERE/0002-Use-Gemma-for-diagnostic-analysis.patch"
    patch --fuzz=0 -p1 -d "$STAGE" -i "$HERE/0002-Use-Gemma-for-diagnostic-analysis.patch"
    patch --dry-run --fuzz=0 -p1 -d "$STAGE" -i "$HERE/0003-Add-Memory-context.patch"
    patch --fuzz=0 -p1 -d "$STAGE" -i "$HERE/0003-Add-Memory-context.patch"
    cp -a "$HERE/java/." "$STAGE/backend/java/"
    cat > "$STAGE/backend/java/io/mesalabs/rezoss/nudge/GemmaBuild.java" <<JAVA
package io.mesalabs.rezoss.nudge;
final class GemmaBuild { static final String BACKEND="$BACKEND"; }
JAVA
    python3 - "$STAGE/backend/AndroidManifest.xml" "$BACKEND" <<'PY'
import sys,xml.etree.ElementTree as ET
path,backend=sys.argv[1:];ns='{http://schemas.android.com/apk/res/android}'
ET.register_namespace('android',ns[1:-1]);tree=ET.parse(path);root=tree.getroot()
root.set(ns+'versionCode','142801212');root.set(ns+'versionName','1.4.28')
app=root.find('application');app.set(ns+'label','AIOS Gemma '+backend.upper())
ET.SubElement(app,'meta-data',{ns+'name':'unica.local_model_name',ns+'value':'Gemma 4 E2B GPU'})
for lib in ['libOpenCL.so','libvndksupport.so']:
    ET.SubElement(app,'uses-native-library',{ns+'name':lib,ns+'required':'false'})
activity=ET.SubElement(app,'activity',{ns+'name':'io.mesalabs.rezoss.nudge.GemmaSetupActivity',ns+'exported':'true',ns+'configChanges':'orientation|screenSize|uiMode'})
f=ET.SubElement(activity,'intent-filter');ET.SubElement(f,'action',{ns+'name':'android.intent.action.MAIN'});ET.SubElement(f,'category',{ns+'name':'android.intent.category.LAUNCHER'})
tree.write(path,encoding='utf-8',xml_declaration=True)
PY
    mapfile -t SOURCES < <(find "$STAGE/backend/java" -name '*.java' -type f | sort)
    "$GEMMA_JAVAC" -source 8 -target 8 -Xlint:-options -classpath "$SDK/platforms/android-37.0/android.jar:$WORK/deps/litertlm-classes.jar:$WORK/deps/kotlin-stdlib.jar" -d "$STAGE/classes" "${SOURCES[@]}"
    jar cf "$STAGE/backend.jar" -C "$STAGE/classes" .
    "$TOOLS/d8" --min-api 30 --lib "$SDK/platforms/android-37.0/android.jar" --output "$STAGE/dex" "$STAGE/backend.jar" "$WORK/deps/"*.jar
    "$TOOLS/aapt2" link --manifest "$STAGE/backend/AndroidManifest.xml" -I "$SDK/platforms/android-37.0/android.jar" -o "$STAGE/manifest.apk"
    python3 "$HERE/package.py" "$BASE" "$STAGE" "$WORK/deps" "$BACKEND"
    "$TOOLS/zipalign" -P 16 -f 4 "$STAGE/unsigned.apk" "$STAGE/aligned.apk"
    CERT=aosp
    if ${ROM_IS_OFFICIAL:-false}; then CERT=unica; fi
    OUTPUT=$OUTPUT_DIR/AIOS-Gemma4-E2B-${BACKEND^^}.apk
    "$TOOLS/apksigner" sign --key "$SRC_DIR/security/${CERT}_platform.pk8" --cert "$SRC_DIR/security/${CERT}_platform.x509.pem" --out "$OUTPUT" "$STAGE/aligned.apk"
    "$TOOLS/apksigner" verify "$OUTPUT"
    "$TOOLS/zipalign" -c -P 16 4 "$OUTPUT"
    unzip -tq "$OUTPUT"
done
python3 "$HERE/write_metadata.py" "$OUTPUT_DIR"
printf 'Staged source and build intermediates: %s\n' "$WORK"
printf 'Built backend: %s\n' "$OUTPUT_DIR"
