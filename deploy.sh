#!/usr/bin/env bash
# Copies the addon to the phone's WoW Forever install over ADB (after init.sh passes).
# Usage: ./deploy.sh [adb-serial]   (default 127.0.0.1:15555, the user's ADB tunnel)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
export ANDROID_SERIAL="${1:-${ANDROID_SERIAL:-127.0.0.1:15555}}"
DEST="/sdcard/wow/World of Warcraft/_forever_/Interface/AddOns"

"${HERE}/init.sh"
adb connect "${ANDROID_SERIAL}" >/dev/null 2>&1 || true
adb get-state >/dev/null
adb shell "test -d '${DEST}'" || { echo "AddOns folder not found on the phone: ${DEST}"; exit 2; }
adb shell "rm -rf '${DEST}/ForeverTouch'"
adb push "${HERE}/ForeverTouch" "${DEST}/" | tail -1
echo "deployed to ${ANDROID_SERIAL}:${DEST}/ForeverTouch (type /reload in game)"
