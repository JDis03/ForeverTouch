#!/usr/bin/env python3
"""Builds dist/ForeverTouch.zip, the file a GitHub release carries and Nexus installs.

The zip holds one folder, ForeverTouch/, with the addon's tracked files only (licences included).
Prints the version of ForeverTouch.toc on stdout; anything unfit to publish stops with an error."""
import re
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ADDON = "ForeverTouch"
# The licences of the bundled libraries and art require these to travel with every copy.
REQUIRED = (f"{ADDON}/{ADDON}.toc", f"{ADDON}/LICENSES.txt", f"{ADDON}/LICENSE.txt",
            f"{ADDON}/Media/ConsolePort/LICENSE.md", f"{ADDON}/Media/ConsolePort/NOTICE.txt")


def toc_version(text):
    found = re.findall(r"^## Version:[ \t]*(\S+)[ \t]*\r?$", text, re.MULTILINE)
    if len(found) != 1 or not re.fullmatch(r"\d+\.\d+\.\d+", found[0]):
        raise SystemExit(f"{ADDON}.toc needs one '## Version: X.Y.Z' line, found {found}")
    return found[0]


def build(out):
    listed = subprocess.run(["git", "ls-files", "-z", "--", ADDON], cwd=ROOT, check=True, capture_output=True, text=True)
    names = sorted(n for n in listed.stdout.split("\0") if n)
    missing = [n for n in REQUIRED if n not in names]
    if missing:
        raise SystemExit(f"missing from the package: {missing}")
    toc = (ROOT / REQUIRED[0]).read_text(encoding="utf-8")
    version = toc_version(toc)
    loaded = [f"{ADDON}/" + l.strip().replace("\\", "/") for l in toc.splitlines() if l.strip() and not l.startswith("#")]
    absent = [n for n in loaded if n not in names]
    if absent:
        raise SystemExit(f"{ADDON}.toc loads files that are not committed: {absent}")
    out.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name in names:
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))  # same files, same zip
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o100644 << 16
            z.writestr(info, (ROOT / name).read_bytes())
    return version


if __name__ == "__main__":
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "dist" / f"{ADDON}.zip"
    print(build(target))
