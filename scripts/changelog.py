#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Generate a plain-language NPL ROM changelog since the last public release.

  python3 scripts/changelog.py
  python3 scripts/changelog.py --since f7f7f13f
  python3 scripts/changelog.py --output FILE
  python3 scripts/changelog.py --mark-released NAME

make_rom -c runs it and ships the text as unica/changelog.txt in the ZIP.
Overrides:
  NPL_CHANGELOG_SINCE=f7f7f13f
  NPL_CHANGELOG_FILE=~/my.txt
"""
import argparse
import datetime
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LAST = ROOT / "unica/changelog-last-release.txt"
TITLES = ROOT / "unica/changelog-titles.json"
NOTES = ROOT / "changelog-notes.txt"
SKIP = re.compile(
    r"(\.bak(\..*)?$|\.log$|\.md$|\.orig$|\.rej$|__pycache__/|^out/|^website/|^[^/]+$|^unica/changelog-)"
)
SPLIT = {"rezoss", "settings", "cosine"}
HIDE = object()


def git(*args):
    return subprocess.run(
        ["git", "-C", str(ROOT), *args], check=True, capture_output=True, text=True
    ).stdout


def commit_of(since):
    match = re.search(r"(?:^|_)([0-9a-f]{7,40})(?:_|$)", since.strip())
    ref = match.group(1) if match else since.strip()
    return git("rev-parse", "--verify", ref + "^{commit}").strip()


def release_date(since):
    match = re.match(r"(\d{6})-\d{6}_", since.strip())
    return match.group(1) if match else None


def version():
    text = (ROOT / "unica/configs/version.sh").read_text()
    release = re.search(r'^export NPL_VERSION="([^"]+)"', text, re.M)
    codename = re.search(r'^export NPL_CODENAME="([^"]+)"', text, re.M)
    base = ".".join(
        re.search(rf"^VERSION_{key}=(\S+)", text, re.M).group(1)
        for key in ("MAJOR", "MINOR", "PATCH")
    )
    name = release.group(1) if release else "NPL ROM"
    code = codename.group(1) if codename else ""
    return f"{name} · {code} · base {base}".strip(" ·")


def changed_files(base):
    files = {}
    for line in git("diff", "--name-status", base).splitlines():
        parts = line.split("\t")
        files[parts[-1]] = {"A": "A", "D": "D"}.get(parts[0][0], "M")
    for path in git("ls-files", "--others", "--exclude-standard").splitlines():
        files[path] = "A"
    return {path: status for path, status in files.items() if not SKIP.search(path)}


def module_name(folder):
    prop = ROOT / folder / "module.prop"
    if prop.exists():
        for line in prop.read_text(errors="replace").splitlines():
            if line.startswith("name="):
                return line[5:].strip()
    return None


def disabled(folder):
    path = ROOT / folder
    while path != ROOT and path.is_relative_to(ROOT / "unica/mods"):
        if (path / "disable").exists():
            return True
        path = path.parent
    return False


def describe(table, key, fallback):
    if key in table:
        return HIDE if table[key] is None else table[key]
    return fallback


def area(path, areas, apps):
    parts = path.split("/")
    if parts[:2] == ["unica", "mods"] and len(parts) > 3:
        folder = "/".join(parts[:3])
        if parts[2] in SPLIT and len(parts) > 4 and (ROOT / "/".join(parts[:4])).is_dir():
            folder = "/".join(parts[:4])
        elif parts[2] in SPLIT and len(parts) == 4 and (ROOT / "/".join(parts[:4])).is_dir():
            folder = "/".join(parts[:4])
        key = folder[len("unica/mods/") :]
        fallback = module_name(folder) or key.split("/")[-1].replace("-", " ").replace("_", " ").capitalize()
        return "mod", key, describe(areas, key, fallback)
    if parts[0] == "prebuilts" and len(parts) > 5 and parts[4] in ("app", "priv-app"):
        return "app", parts[5], describe(apps, parts[5], parts[5])
    if parts[0] == "prebuilts":
        return "area", "prebuilt-support", describe(areas, "prebuilt-support", HIDE)
    if parts[0] == "target" and len(parts) > 2:
        return "area", "target/" + parts[2], describe(areas, "target/" + parts[2], "Device updates")
    return "area", parts[0], describe(areas, parts[0], HIDE)


def build(since, base, notes_file):
    table = json.loads(TITLES.read_text()) if TITLES.exists() else {}
    areas, apps_table = table.get("areas", {}), table.get("apps", {})
    files = changed_files(base)
    groups, apps, wip = {}, {}, set()
    for path, status in sorted(files.items()):
        kind, key, text = area(path, areas, apps_table)
        if text is HIDE:
            continue
        if kind == "mod" and disabled("unica/mods/" + key):
            wip.add(text)
            continue
        bucket = apps if kind == "app" else groups
        bucket.setdefault(text, set()).add(status)
    notes = []
    if notes_file.exists():
        notes = [
            line.strip().lstrip("-•* ").strip()
            for line in notes_file.read_text().splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        ]
    head = git("rev-parse", "--short=8", "HEAD").strip()
    return {
        "version": version(),
        "since": since,
        "sinceDate": release_date(since),
        "sinceCommit": base[:8],
        "head": head,
        "built": datetime.datetime.now().strftime("%d%m%y"),
        "highlights": notes,
        "new": sorted(text for text, status in groups.items() if status == {"A"}),
        "improved": sorted(
            text for text, status in groups.items() if status != {"A"} and status != {"D"}
        ),
        "removed": sorted(text for text, status in groups.items() if status == {"D"}),
        "newApps": sorted(text for text, status in apps.items() if status == {"A"}),
        "updatedApps": sorted(text for text, status in apps.items() if status != {"A"}),
        "notIncluded": sorted(wip),
    }


def text(changelog):
    since = (
        f"the {changelog['sinceDate']} release"
        if changelog["sinceDate"]
        else f"release {changelog['sinceCommit']}"
    )
    out = [
        f"NPL ROM {changelog['version']}".strip(),
        f"Build {changelog['built']} · changes since {since}",
        "",
    ]
    sections = [
        ("Highlights", changelog["highlights"]),
        ("New", changelog["new"]),
        ("Improved", changelog["improved"]),
        ("Removed", changelog["removed"]),
    ]
    for title, items in sections:
        if items:
            out += [title] + [f"• {item}" for item in items] + [""]
    if changelog["newApps"]:
        out += ["New apps", "• " + ", ".join(changelog["newApps"]), ""]
    if changelog["updatedApps"]:
        out += ["Updated apps", "• " + ", ".join(changelog["updatedApps"]), ""]
    if changelog["notIncluded"]:
        out += ["Not included"] + [f"• {item}" for item in changelog["notIncluded"]] + [""]
    return "\n".join(out).rstrip() + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--since", help="commit or release build name")
    parser.add_argument("--notes", default=str(NOTES))
    parser.add_argument("--out", default=str(ROOT / "out/changelog"))
    parser.add_argument("--output", help="also write the changelog text to this file")
    parser.add_argument("--json", help="also write the changelog data to this file")
    parser.add_argument("--mark-released", metavar="NAME")
    args = parser.parse_args()
    if args.mark_released:
        commit_of(args.mark_released)
        LAST.write_text(args.mark_released.strip() + "\n")
        print(f"Last public release set to {args.mark_released.strip()}")
        return
    custom = os.environ.get("NPL_CHANGELOG_FILE", "").strip()
    if custom and args.output:
        source = Path(os.path.expanduser(custom))
        if not source.is_absolute() and not source.is_file():
            source = ROOT / source
        if not source.is_file() or source.stat().st_size == 0:
            sys.exit(f"NPL_CHANGELOG_FILE not found or empty: {source}")
        Path(args.output).parent.mkdir(parents=True, exist_ok=True)
        Path(args.output).write_text(source.read_text())
        print(f"Using custom changelog {source}")
        return
    since = (
        args.since
        or os.environ.get("NPL_CHANGELOG_SINCE", "").strip()
        or (LAST.read_text().strip() if LAST.exists() else None)
    )
    if not since:
        sys.exit("No baseline: pass --since or create unica/changelog-last-release.txt")
    changelog = build(since, commit_of(since), Path(args.notes))
    body = text(changelog)
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    stem = f"CHANGELOG_{datetime.datetime.now():%d%m%y-%H%M}_{changelog['sinceCommit']}-{changelog['head']}"
    (out / f"{stem}.txt").write_text(body)
    (out / f"{stem}.json").write_text(json.dumps(changelog, indent=2, ensure_ascii=False) + "\n")
    if args.output:
        Path(args.output).parent.mkdir(parents=True, exist_ok=True)
        Path(args.output).write_text(body)
    if args.json:
        Path(args.json).parent.mkdir(parents=True, exist_ok=True)
        Path(args.json).write_text(json.dumps(changelog, indent=2, ensure_ascii=False) + "\n")
    print(body)
    print(f"Archived: {out / stem}.txt" + (f"; ROM copy: {args.output}" if args.output else ""))


if __name__ == "__main__":
    main()
