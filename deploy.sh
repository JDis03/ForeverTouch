#!/usr/bin/env bash
# Copies the addon to the phone's WoW Forever install over ADB (after init.sh passes).
# Usage: ./deploy.sh [adb-serial]   (default 127.0.0.1:15555, the user's ADB tunnel)
# The new copy is pushed next to the old one first; the old addon is only replaced once the
# push succeeded, so a failed push leaves the previous version in place.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
export ANDROID_SERIAL="${1:-${ANDROID_SERIAL:-127.0.0.1:15555}}"
DEST="/sdcard/wow/World of Warcraft/_forever_/Interface/AddOns"
NEW="${DEST}/ForeverTouch.new"
CUR="${DEST}/ForeverTouch"
OLD="${DEST}/ForeverTouch.old"

"${HERE}/init.sh"
adb connect "${ANDROID_SERIAL}" >/dev/null 2>&1 || true
adb get-state >/dev/null
adb shell "test -d '${DEST}'" || { echo "AddOns folder not found on the phone: ${DEST}"; exit 2; }
adb shell "rm -rf '${NEW}'"
if ! adb push "${HERE}/ForeverTouch" "${NEW}" | tail -1; then
  adb shell "rm -rf '${NEW}'" || true
  echo "push failed; the previous ForeverTouch on the phone was left unchanged"
  exit 3
fi
adb shell "test -f '${NEW}/ForeverTouch.toc'" || { echo "push incomplete: ForeverTouch.toc missing in ${NEW}"; exit 3; }
# Swap; if the last move fails, put the old copy back so WoW still finds ForeverTouch.
adb shell "rm -rf '${OLD}' && { if [ -d '${CUR}' ]; then mv '${CUR}' '${OLD}'; fi; } && { mv '${NEW}' '${CUR}' || { mv '${OLD}' '${CUR}'; exit 1; }; } && rm -rf '${OLD}'"
echo "deployed to ${ANDROID_SERIAL}:${CUR} (type /reload in game)"
