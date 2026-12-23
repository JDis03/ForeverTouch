#!/usr/bin/env python3
"""Checks the zip that package.py builds: one addon folder, tracked files only, licences inside."""
import importlib.util
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("package", ROOT / "package.py")
package = importlib.util.module_from_spec(spec)
spec.loader.exec_module(package)
passed = failed = 0


def check(cond, name):
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        print("FAIL:", name)


def refused(text):
    try:
        package.toc_version(text)
    except SystemExit:
        return True
    return False


with tempfile.TemporaryDirectory() as t:
    first, second = Path(t) / "a.zip", Path(t) / "b.zip"
    stray = ROOT / "ForeverTouch" / "untracked-by-test.tmp"
    stray.write_text("x")
    try:
        version = package.build(first)
    finally:
        stray.unlink()
    package.build(second)
    with zipfile.ZipFile(first) as z:
        names = z.namelist()
        toc = z.read("ForeverTouch/ForeverTouch.toc").decode("utf-8")
        same = all(z.read(n) == (ROOT / n).read_bytes() for n in names)
    tracked = subprocess.run(["git", "ls-files", "ForeverTouch"], cwd=ROOT, check=True, capture_output=True, text=True).stdout.split("\n")
    check({n.split("/")[0] for n in names} == {"ForeverTouch"}, "the zip holds only the ForeverTouch folder")
    check(names == sorted(n for n in tracked if n), "every tracked file and nothing else")
    check([n for n in names if n.endswith(".toc")] == ["ForeverTouch/ForeverTouch.toc"], "one .toc, so Nexus sees one addon")
    check(all(n in names for n in package.REQUIRED), "licence files are in the zip")
    check(same, "files are unchanged in the zip")
    check(f"## Version: {version}\n" in toc, "the printed version is the .toc's")
    check(first.read_bytes() == second.read_bytes(), "the same files give the same zip")

check(package.toc_version("## Title: x\r\n## Version: 1.20.3\r\n") == "1.20.3", "reads the version")
check(refused("## Version: 0.2.0-dev.202612230930\n"), "a test copy's version is refused")
check(refused("## Version: 0.2\n"), "a version without three numbers is refused")
check(refused("## Title: x\n"), "a missing version is refused")

print(f"test_package: {passed}/{passed + failed} checks passed")
sys.exit(1 if failed else 0)
