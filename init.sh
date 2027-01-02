#!/usr/bin/env bash
# Health check for the ForeverTouch addon: Lua 5.1 syntax (WoW's Lua), offline unit and
# smoke tests against a strict mock WoW API, file checks (XML, library checksums), a deploy.sh
# test against a fake adb and a check of the release zip. Run at the start and end of every session.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

for tool in luac5.1 lua5.1 python3; do
  command -v "${tool}" >/dev/null || { echo "missing ${tool}"; exit 1; }
done

find "${HERE}/ForeverTouch" -name '*.lua' -print0 | xargs -0 -n1 luac5.1 -p
echo "ok: luac5.1 -p"
lua5.1 "${HERE}/tests/test_forever_touch.lua" "${HERE}/ForeverTouch"
lua5.1 "${HERE}/tests/test_bags.lua" "${HERE}/ForeverTouch"
lua5.1 "${HERE}/tests/test_characters.lua" "${HERE}/ForeverTouch"
lua5.1 "${HERE}/tests/test_chat.lua" "${HERE}/ForeverTouch"
lua5.1 "${HERE}/tests/test_extra.lua" "${HERE}/ForeverTouch"
python3 "${HERE}/tests/test_forever_touch_files.py" "${HERE}/ForeverTouch" "${HERE}/extras/ForeverTouch-DroidDeck.icp"
python3 "${HERE}/tests/test_deploy.py"
python3 "${HERE}/tests/test_package.py"
echo "init.sh: OK"
