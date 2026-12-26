#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Re-derive the validated gesture patch for the launcher being built.

The checked-in patch pins line numbers and the helper DEX slot of one launcher
build. This re-applies the same anchor-checked method edits (generate-patch.py)
to the current decode, reuses the checked-in compiled helper smali unchanged,
and verifies every One UI Home class/field/method the hooks and helpers link to.
Any missing anchor, changed method structure or missing member is a hard error;
nothing is fuzzed. The decode is only read.

Usage: adapt-launcher-patch.py CLEAN_LAUNCHER_DECODE OUTPUT.patch
Prints "<gesture smali dir> <helper smali dir>" on success.
"""
from pathlib import Path
import importlib.util
import re
import sys

ROOT = Path(__file__).resolve().parent
VALIDATED = ROOT / "patches/0001-Add-independent-Memory-capture-gestures.patch"
HELPER_PREFIX = "io/mesalabs/rezoss/memory/"
PLATFORM_ENUM_METHODS = {"name()Ljava/lang/String;", "ordinal()I"}

spec = importlib.util.spec_from_file_location("memory_generate", ROOT / "generate-patch.py")
generate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(generate)


def validated_helpers(patch):
    """Return {relative smali path: text} for the new-file hunks of the validated patch."""
    helpers, name, body, pending_new = {}, None, None, False
    for line in patch.splitlines(True) + ["diff --git end\n"]:
        if line.startswith("diff --git "):
            if name is not None:
                helpers[name] = "".join(body)
            name, body = None, None
        elif line.startswith("+++ b/") and body is None and pending_new:
            path = line[len("+++ b/"):].rstrip("\n")
            name = path.split("/", 1)[1]
            body = []
        elif body is not None and line.startswith("+"):
            body.append(line[1:])
        if line.startswith("--- "):
            pending_new = line.startswith("--- /dev/null")
    if not helpers or any(not n.startswith(HELPER_PREFIX) for n in helpers):
        raise ValueError("Validated patch has no Memory helper classes")
    return helpers


def class_file(clean, descriptor):
    found = list(clean.glob("smali*/" + descriptor[1:-1] + ".smali"))
    return found[0] if len(found) == 1 else None


def declares(clean, descriptor, member, seen=None):
    """True when the class or a launcher superclass declares the member."""
    path = class_file(clean, descriptor)
    if path is None:
        return False
    text = path.read_text()
    if "(" in member:
        name, sig = member.split("(", 1)
        if re.search(r"^\.method .*\b" + re.escape(name) + r"\(" + re.escape(sig) + r"$", text, re.M):
            return True
    elif re.search(r"^\.field .*\b" + re.escape(member) + r"(?: =.*)?$", text, re.M):
        return True
    parent = re.search(r"^\.super (L[^;]+;)", text, re.M)
    if parent and parent.group(1) == "Ljava/lang/Enum;" and member in PLATFORM_ENUM_METHODS:
        return True
    seen = (seen or set()) | {descriptor}
    # Only launcher-owned supertypes are searched; a member missing from them
    # is missing, never assumed to come from java.lang.Object.
    supers = ([parent.group(1)] if parent else []) + re.findall(r"^\.implements (L[^;]+;)", text, re.M)
    return any(declares(clean, s, member, seen) for s in supers
               if s.startswith("Lcom/honeyspace/") and s not in seen)


def verify_linkage(clean, texts):
    missing = set()
    for text in texts:
        for cls in set(re.findall(r"Lcom/honeyspace/[\w/$]+;", text)):
            if class_file(clean, cls) is None:
                missing.add(cls)
        for cls, member in set(re.findall(r"(Lcom/honeyspace/[\w/$]+;)->([\w$<>]+(?:\([^)]*\)\S+|:\S+))", text)):
            if not declares(clean, cls, member):
                missing.add(cls + "->" + member)
    if missing:
        raise ValueError("Launcher no longer provides: " + ", ".join(sorted(missing)))


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    clean, output = Path(sys.argv[1]), Path(sys.argv[2])
    if output.exists():
        raise ValueError(f"Refusing to overwrite {output}")
    validated = VALIDATED.read_text()
    helpers = validated_helpers(validated)
    patch = generate.render(clean, helpers)
    verify_linkage(clean, [patch])
    dirs = sorted({line[len("+++ b/"):].split("/", 1)[0] for line in patch.splitlines()
                   if line.startswith("+++ b/")})
    slot = generate.helper_slot(clean)
    gesture = [d for d in dirs if d != slot]
    if len(gesture) != 1:
        raise ValueError("Gesture hooks span several DEX files; revalidate packaging: " + ", ".join(gesture))
    output.write_text(patch)
    same = patch == validated.replace("smali_classes6/", slot + "/")
    print(("Validated patch matches this launcher" if same else
           "Launcher changed; patch re-derived from validated anchors") + f" ({gesture[0]}, {slot})",
          file=sys.stderr)
    print(gesture[0], slot)


if __name__ == "__main__":
    main()
