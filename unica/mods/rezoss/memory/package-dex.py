#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Preserve original APK entries; replace gesture DEX and append the helper DEX."""
from pathlib import Path
import copy
import sys
import zipfile

def package(source, gesture_dex, helper_dex, output):
    # Entry names follow the input file names (e.g. classes3.dex, classes6.dex),
    # so a launcher that moves its gesture code or DEX count still packages.
    gesture_name, helper_name = Path(gesture_dex).name, Path(helper_dex).name
    if gesture_name == helper_name:
        raise ValueError("Gesture and helper DEX names must differ")
    replacements = {gesture_name: gesture_dex.read_bytes(), helper_name: helper_dex.read_bytes()}
    for name, data in replacements.items():
        if len(data) < 112 or not data.startswith(b"dex\n"):
            raise ValueError(f"Invalid DEX input: {name}")
    if output.exists():
        raise ValueError(f"Refusing to overwrite: {output}")
    with zipfile.ZipFile(source) as src:
        if helper_name in src.namelist() or gesture_name not in src.namelist():
            raise ValueError("Unexpected launcher DEX layout")
        with zipfile.ZipFile(output, "w") as dst:
            for info in src.infolist():
                # Old signing metadata cannot describe the replaced DEX. signapk supplies it.
                if info.filename.startswith("META-INF/") and info.filename.upper().endswith((".RSA", ".DSA", ".EC", ".SF", "MANIFEST.MF")):
                    continue
                # ZipFile.writestr updates header_offset; do not mutate src's ZipInfo.
                dst.writestr(copy.copy(info), replacements.get(info.filename, src.read(info)))
            dst.writestr(helper_name, replacements[helper_name], compress_type=zipfile.ZIP_STORED)
        with zipfile.ZipFile(output) as dst:
            for info in src.infolist():
                if info.filename == gesture_name or info.filename.startswith("META-INF/"):
                    continue
                if src.read(info) != dst.read(info.filename):
                    raise ValueError(f"Unrelated APK entry changed: {info.filename}")

if __name__ == "__main__":
    if len(sys.argv) != 5:
        raise SystemExit("Usage: package-dex.py ORIGINAL.apk GESTURE_classesN.dex HELPER_classesM.dex OUTPUT.apk")
    package(*map(Path, sys.argv[1:]))
