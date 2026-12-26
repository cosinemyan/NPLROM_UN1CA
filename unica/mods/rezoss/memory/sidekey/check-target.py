#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reject changed native chord semantics or a previously applied Memory hook.

Hashes cover code only. Samsung rebuilds rewrite the `.source "qb/<build> <hash>"`
header on every firmware even when the class is unchanged, and `.line` entries
depend on whether apktool keeps debug info, so both are excluded. Any change to
instructions, registers, labels, fields or methods still fails the check.

Usage: check-target.py SERVICES_DECODE [--print]
  --print  emit normalized hashes for targets.sha256 (revalidation only)
"""
import hashlib
from pathlib import Path
import re
import sys

NOISE = re.compile(r"^(?:\.source .*|[ \t]*\.line \d+)$")


def normalized_sha256(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    code = "\n".join(line for line in lines if not NOISE.match(line))
    return hashlib.sha256(code.encode("utf-8")).hexdigest()


def main():
    if len(sys.argv) not in (2, 3) or (len(sys.argv) == 3 and sys.argv[2] != "--print"):
        raise SystemExit(__doc__)
    root = Path(sys.argv[1])
    manifest = Path(__file__).with_name("targets.sha256")
    failed = []
    for line in manifest.read_text().splitlines():
        expected, name = line.split(maxsplit=1)
        path = root / name
        actual = normalized_sha256(path) if path.is_file() else None
        if len(sys.argv) == 3:
            print(f"{actual}  {name}")
        elif actual != expected:
            failed.append(name)
    if failed:
        raise SystemExit("Memory side-key native policy changed; revalidate before applying: " + ", ".join(failed))
    if len(sys.argv) == 2:
        print("PASS: Samsung chord detector, rule and local handler code match the validated policy")


if __name__ == "__main__":
    main()
