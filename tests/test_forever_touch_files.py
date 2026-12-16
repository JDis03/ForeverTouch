#!/usr/bin/env python3
"""Checks the ForeverTouch addon files and the DroidDeck controls profile."""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ADDON = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE.parent / "ForeverTouch"
ICP = Path(sys.argv[2]) if len(sys.argv) > 2 else HERE.parent / "extras" / "ForeverTouch-DroidDeck.icp"
passed = failed = 0


def check(cond, name):
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        print("FAIL:", name)


# Key names DroidDeck's InputLayoutFile.kt understands (subset we may use).
DROIDDECK_KEYS = {
    "KEY_UP", "KEY_RIGHT", "KEY_DOWN", "KEY_LEFT", "KEY_ENTER", "KEY_ESC", "KEY_BKSP", "KEY_DEL",
    "KEY_TAB", "KEY_SPACE", "KEY_CTRL_L", "KEY_INSERT", "KEY_SHIFT_L", "KEY_ALT_L", "KEY_HOME",
    "KEY_END", "KEY_PG_UP", "KEY_PG_DOWN", "KEY_NUM_LOCK", "KEY_GRAVE", "KEY_MINUS",
    *[f"KEY_{c}" for c in "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"],
    *[f"KEY_F{i}" for i in range(1, 13)], *[f"KEY_KP_{i}" for i in range(10)],
}

toc = (ADDON / "ForeverTouch.toc").read_text(encoding="utf-8")
check("## Interface: 16001" in toc, "TOC targets Forever 1.60.1 (16001)")
check("## SavedVariablesPerCharacter: ForeverTouchDB" in toc, "TOC saves per character")
for line in toc.splitlines():
    line = line.strip()
    if line and not line.startswith("#"):
        check((ADDON / line.replace("\\", "/")).is_file(), f"TOC file exists: {line}")

libs = (ADDON / "Libs" / "Libs.xml").read_text(encoding="utf-8")
for f in re.findall(r'file="([^"]+)"', libs):
    check((ADDON / "Libs" / f.replace("\\", "/")).is_file(), f"Libs.xml file exists: {f}")

bindings = (ADDON / "Bindings.xml").read_text(encoding="utf-8")
names = set(re.findall(r'<Binding name="([A-Z_]+)"', bindings))
core = (ADDON / "Core.lua").read_text(encoding="utf-8")
layout = (ADDON / "Layout.lua").read_text(encoding="utf-8")
for n in names:
    check(f"BINDING_NAME_{n}" in core, f"binding label for {n}")
for n in set(re.findall(r'"(FOREVERTOUCH_[A-Z_]+)"', layout)):
    check(n in names, f"Layout binding {n} defined in Bindings.xml")
check((ADDON / "LICENSES.txt").is_file(), "LICENSES.txt present")
lic = (ADDON / "LICENSES.txt").read_text(encoding="utf-8")
for lib in ("LibStub", "CallbackHandler-1.0", "LibButtonGlow-1.0", "LibActionButton-1.0"):
    check(lib in lic, f"license notice for {lib}")
# BSD licenses require their text: LibButtonGlow and LibActionButton carry it in their headers,
# CallbackHandler (Ace3) does not, so LICENSES.txt must include it.
check("Copyright (c) 2007, Ace3 Development Team" in lic and "Redistributions of source code" in lic,
      "Ace3 license text for CallbackHandler-1.0")
for lib in ("LibButtonGlow-1.0", "LibActionButton-1.0"):
    head = (ADDON / "Libs" / lib / f"{lib}.lua").read_text(encoding="utf-8")[:2000]
    check("Redistribution and use in source and binary forms" in head, f"BSD text in the {lib} header")
check("DroidDeck" not in core.splitlines()[0] and "DroidDeck." not in toc, "no stale DroidDeck wording")
# Imito may only be named to warn about running both addons at once.
check("Imito" not in layout and all("Imito" not in l or "loaded(" in l or "WoW Imito" in l
      for l in core.splitlines()), "no Imito code in the addon")

icp = json.loads(ICP.read_text(encoding="utf-8"))
els = icp.get("elements", [])
check(isinstance(icp.get("name"), str) and icp["name"], "profile has a name")
check(0 < len(els) <= 64, "profile element count")
sticks = [e for e in els if e["type"] == "STICK"]
check(len(sticks) == 2, "two sticks")
# Sticks use the 8-sector form (up, up-right, right, ..., up-left) with empty diagonals:
# MaliBridge 0.5.x reads the list as 8 sectors as-is, DroidDeck 0.7+ also accepts 8 entries,
# and empty diagonals press both neighbouring keys in both apps.
check(sticks[0]["bindings"] == ["KEY_W", "", "KEY_D", "", "KEY_S", "", "KEY_A", ""], "movement stick is WASD")
check(sticks[1]["bindings"] == ["KEY_UP", "", "KEY_RIGHT", "", "KEY_DOWN", "", "KEY_LEFT", ""], "camera stick sends the arrow keys")
for e in els:
    check(e["type"] in ("BUTTON", "STICK", "D_PAD"), f"element type {e['type']}")
    check(all(b in DROIDDECK_KEYS or (b == "" and e["type"] == "STICK") for b in e["bindings"]),
          f"DroidDeck knows keys {e['bindings']}")
    check(0 <= e["x"] <= 1 and 0 <= e["y"] <= 1, f"element inside the screen {e.get('text')}")
    # The action arc lives in the bottom-right corner of the game. With a 16:9 game
    # letterboxed on a 2.17:1 phone it starts near x 0.73, y 0.6.
    check(not (e["x"] > 0.70 and e["y"] > 0.55), f"element clear of the action arc {e.get('text')}")

print(f"test_forever_touch_files: {passed}/{passed + failed} checks passed")
sys.exit(1 if failed else 0)
