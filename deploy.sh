#!/usr/bin/env bash
# Copies the addon to the phone's WoW Forever install over ADB (after init.sh passes).
# Usage: ./deploy.sh [adb-serial]   (default 127.0.0.1:15555, the user's ADB tunnel)
# The new copy is pushed next to the old one first; the old addon is only replaced once the
# push succeeded, so a failed push leaves the previous version in place.
# The copy on the phone is marked as a test copy ("0.2.0-dev.202612230930", UTC): Nexus replaces it
# only with a version published after it was made.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
export ANDROID_SERIAL="${1:-${ANDROID_SERIAL:-127.0.0.1:15555}}"
DEST="/sdcard/wow/World of Warcraft/_forever_/Interface/AddOns"
NEW="${DEST}/ForeverTouch.new"
CUR="${DEST}/ForeverTouch"
OLD="${DEST}/ForeverTouch.old"

"${HERE}/init.sh"
STAGE="$(mktemp -d)"
trap 'rm -rf "${STAGE}"' EXIT
cp -R "${HERE}/ForeverTouch" "${STAGE}/ForeverTouch"
sed -E "s/^(## Version: [0-9.]+).*/\\1-dev.$(date -u +%Y%m%d%H%M)/" "${HERE}/ForeverTouch/ForeverTouch.toc" > "${STAGE}/ForeverTouch/ForeverTouch.toc"
adb connect "${ANDROID_SERIAL}" >/dev/null 2>&1 || true
adb get-state >/dev/null
adb shell "test -d '${DEST}'" || { echo "AddOns folder not found on the phone: ${DEST}"; exit 2; }
adb shell "rm -rf '${NEW}'"
if ! adb push "${STAGE}/ForeverTouch" "${NEW}" | tail -1; then
  adb shell "rm -rf '${NEW}'" || true
  echo "push failed; the previous ForeverTouch on the phone was left unchanged"
  exit 3
fi
adb shell "test -f '${NEW}/ForeverTouch.toc'" || { echo "push incomplete: ForeverTouch.toc missing in ${NEW}"; exit 3; }
# Swap; if the last move fails, put the old copy back so WoW still finds ForeverTouch.
adb shell "rm -rf '${OLD}' && { if [ -d '${CUR}' ]; then mv '${CUR}' '${OLD}'; fi; } && { mv '${NEW}' '${CUR}' || { mv '${OLD}' '${CUR}'; exit 1; }; } && rm -rf '${OLD}'"
echo "deployed to ${ANDROID_SERIAL}:${CUR} (type /reload in game)"
