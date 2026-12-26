#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Opt-in download-corruption protection; not publisher authentication."""
import concurrent.futures
import hashlib
import os
import pathlib
import re
import sys
import zipfile

MANIFEST = "unica/integrity/sha256.list"
WRAPPER = "META-INF/com/google/android/update-binary"
# Avoid a cycle with the OTA signature, which itself covers this manifest.
EXCLUDED = {MANIFEST, WRAPPER, "unica/ota/update.json"}
ROOT = pathlib.Path(__file__).resolve().parents[2]
WRAPPER_SOURCE = ROOT / "unica/mods/settings/ota/update-binary-wrapper.sh"


def digest(stream):
    hasher = hashlib.sha256()
    while chunk := stream.read(1024 * 1024):
        hasher.update(chunk)
    return hasher.hexdigest()


def prepare(directory):
    wrapper = directory / WRAPPER
    if not (directory / (WRAPPER + ".unica")).is_file():
        raise ValueError("-sha requires the wrapped NPL installer")
    # Always use the current wrapper; a copied baseline may carry an old digest.
    wrapper.write_bytes(WRAPPER_SOURCE.read_bytes())
    wrapper.chmod(0o755)
    rows = []
    for path in sorted(directory.rglob("*")):
        if not path.is_file():
            continue
        name = path.relative_to(directory).as_posix()
        if name in EXCLUDED:
            continue
        # unzip treats wildcard characters as patterns; forbid ambiguous names.
        if not re.fullmatch(r"[A-Za-z0-9_./+@= -]+", name):
            raise ValueError(f"Unsupported integrity entry name: {name!r}")
        with path.open("rb") as stream:
            rows.append(f"{digest(stream)}  {name}\n")
    if not rows:
        raise ValueError("Empty integrity manifest")
    manifest = directory / MANIFEST
    manifest.parent.mkdir(parents=True, exist_ok=True)
    manifest.write_text("".join(rows))
    expected = hashlib.sha256(manifest.read_bytes()).hexdigest()
    text = wrapper.read_text()
    if text.count('INTEGRITY_SHA256=""') != 1:
        raise ValueError("Missing wrapper integrity switch")
    wrapper.write_text(text.replace('INTEGRITY_SHA256=""', f'INTEGRITY_SHA256="{expected}"'))


def _entry_digest(archive, name):
    # Reading to EOF makes zipfile verify the entry CRC-32 (BadZipFile on mismatch).
    try:
        with zipfile.ZipFile(archive) as archive_zip, archive_zip.open(name) as stream:
            return name, digest(stream)
    except zipfile.BadZipFile as error:
        raise ValueError(f"ZIP CRC failure: {name}: {error}") from error


def _file_digest(archive):
    with archive.open("rb") as stream:
        return digest(stream)


def finish(archive):
    with zipfile.ZipFile(archive) as archive_zip:
        names = archive_zip.namelist()
        if len(names) != len(set(names)):
            raise ValueError("Duplicate archive entries")
        manifest = archive_zip.read(MANIFEST)
        wrapper = archive_zip.read(WRAPPER).decode()
        expected = hashlib.sha256(manifest).hexdigest()
        if f'INTEGRITY_SHA256="{expected}"' not in wrapper:
            raise ValueError("Installer/manifest checksum mismatch")
        rows = {}
        for row in manifest.decode().splitlines():
            checksum, name = row.split("  ", 1)
            if name in rows:
                raise ValueError("Duplicate manifest entry")
            rows[name] = checksum
        covered = set(rows)
        expected_names = {name for name in names if not name.endswith("/")} - EXCLUDED
        # signapk may add the certificate after full-ROM manifest generation.
        if covered - expected_names or (expected_names - covered) - {"META-INF/com/android/otacert"}:
            raise ValueError("Incomplete integrity manifest")
        # Largest first so the multi-GB payloads start immediately.
        files = sorted(
            (item for item in archive_zip.infolist() if not item.is_dir()),
            key=lambda item: item.file_size,
            reverse=True,
        )
    workers = max(2, min(len(files) + 1, os.cpu_count() or 4))
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        whole = pool.submit(_file_digest, archive)
        jobs = [pool.submit(_entry_digest, archive, item.filename) for item in files]
        for job in concurrent.futures.as_completed(jobs):
            name, actual = job.result()
            if name in rows and actual != rows[name]:
                raise ValueError(f"Payload checksum mismatch: {name}")
        checksum = whole.result()
    pathlib.Path(str(archive) + ".sha256").write_text(f"{checksum}  {archive.name}\n")
    print(f"ZIP integrity verified; checksum: {archive}.sha256")


if __name__ == "__main__":
    {"prepare": prepare, "finish": finish}[sys.argv[1]](pathlib.Path(sys.argv[2]))
