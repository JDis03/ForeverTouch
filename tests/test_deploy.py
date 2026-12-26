#!/usr/bin/env python3
"""Runs deploy.sh against a fake adb that keeps a fake phone in a temp folder.

Checks that a good push replaces the addon and that a failed push leaves the old one in place.
deploy.sh is copied next to a stub init.sh, so this test does not run the health check again."""
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
passed = failed = 0
ADDONS = "sdcard/wow/World of Warcraft/_forever_/Interface/AddOns"

FAKE_ADB = r'''#!/usr/bin/env bash
# Fake adb: /sdcard lives under $FAKE_PHONE. Supports connect, get-state, shell, push.
set -u
case "$1" in
  connect) exit 0 ;;
  get-state) echo device ;;
  shell) shift; cmd="$*"; cmd="${cmd//\/sdcard/$FAKE_PHONE/sdcard}"; sh -c "$cmd" ;;
  push)
    src="$2"; dst="${3//\/sdcard/$FAKE_PHONE/sdcard}"; dst="${dst%/}"
    if [ -n "${FAKE_PUSH_FAIL:-}" ]; then
      mkdir -p "$dst"; cp "$src/ForeverTouch.toc" "$dst/" 2>/dev/null  # partial copy, then fail
      echo "adb: error: failed to copy" >&2; exit 1
    fi
    if [ -d "$dst" ]; then cp -r "$src" "$dst/"; else cp -r "$src" "$dst"; fi
    echo "1 file pushed" ;;
  *) echo "fake adb: unsupported $*" >&2; exit 1 ;;
esac
'''


def check(cond, name):
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        print("FAIL:", name)


def setup(tmp, with_addons=True):
    work = tmp / "repo"
    work.mkdir()
    shutil.copy(ROOT / "deploy.sh", work / "deploy.sh")
    (work / "init.sh").write_text("#!/usr/bin/env bash\nexit 0\n")
    (work / "init.sh").chmod(0o755)
    shutil.copytree(ROOT / "ForeverTouch", work / "ForeverTouch")
    bin_dir = tmp / "bin"
    bin_dir.mkdir()
    (bin_dir / "adb").write_text(FAKE_ADB)
    (bin_dir / "adb").chmod(0o755)
    phone = tmp / "phone"
    addons = phone / ADDONS
    if with_addons:
        old = addons / "ForeverTouch"
        old.mkdir(parents=True)
        (old / "old-version.txt").write_text("old")
    return work, bin_dir, phone, addons


def run(work, bin_dir, phone, **extra):
    env = dict(os.environ, PATH=f"{bin_dir}{os.pathsep}{os.environ['PATH']}", FAKE_PHONE=str(phone), **extra)
    return subprocess.run(["bash", str(work / "deploy.sh"), "fake-serial"], env=env,
                          capture_output=True, text=True, timeout=60)


with tempfile.TemporaryDirectory() as t:
    work, bin_dir, phone, addons = setup(Path(t))
    r = run(work, bin_dir, phone)
    cur = addons / "ForeverTouch"
    check(r.returncode == 0, f"deploy succeeds ({r.stdout.strip()} {r.stderr.strip()})")
    check((cur / "ForeverTouch.toc").is_file() and (cur / "Core.lua").is_file(), "new addon in place")
    check(not (cur / "old-version.txt").exists(), "old files removed")
    check(not (cur / "ForeverTouch").exists(), "addon not nested one folder too deep")
    check(sorted(p.name for p in addons.iterdir()) == ["ForeverTouch"], "no .new or .old folders left")
    toc = (cur / "ForeverTouch.toc").read_text(encoding="utf-8")
    source = (work / "ForeverTouch" / "ForeverTouch.toc").read_text(encoding="utf-8")
    check(re.search(r"^## Version: \d+\.\d+\.\d+-dev\.\d{12}$", toc, re.MULTILINE), "phone copy is marked as a test copy")
    check(re.sub(r"-dev\.\d{12}", "", toc) == source, "nothing else in the .toc changes")
    check("-dev" not in source, "the .toc in the repo keeps its version")

with tempfile.TemporaryDirectory() as t:
    work, bin_dir, phone, addons = setup(Path(t))
    r = run(work, bin_dir, phone, FAKE_PUSH_FAIL="1")
    check(r.returncode != 0, "failed push makes deploy fail")
    check((addons / "ForeverTouch" / "old-version.txt").is_file(), "failed push keeps the old addon")
    check(sorted(p.name for p in addons.iterdir()) == ["ForeverTouch"], "failed push leaves no partial copy")

with tempfile.TemporaryDirectory() as t:
    work, bin_dir, phone, addons = setup(Path(t), with_addons=False)
    r = run(work, bin_dir, phone)
    check(r.returncode == 2, "missing AddOns folder stops with code 2")

with tempfile.TemporaryDirectory() as t:
    work, bin_dir, phone, addons = setup(Path(t))
    shutil.rmtree(addons / "ForeverTouch")
    r = run(work, bin_dir, phone)
    check(r.returncode == 0 and (addons / "ForeverTouch" / "ForeverTouch.toc").is_file(), "first install works")

print(f"test_deploy: {passed}/{passed + failed} checks passed")
sys.exit(1 if failed else 0)
