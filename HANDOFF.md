# HANDOFF: context for reviewers and agents without the memory server

The project's memory (decisions, learnings, todos) lives in a local memory server that is not
in this repo. This file copies what a reviewer needs. Read it with `AGENTS.md`,
`feature_list.json` and `progress.md`.

## State (2026-12-15)

- F1 (base addon v0.1) is `in_progress`: code and offline tests pass (`./init.sh`), but it has
  **not** been deployed or tested in game on the phone yet. F2 (fit to the MaliBridge controller)
  and F3 (DroidDeck .icp) are pending.
- Nothing has been verified in game. Treat every claim about in-game behaviour as unverified.

## Decisions

- Own project and repo, separate from the user's private launcher repo, with its own
  health check (`init.sh`), deploy script and feature list.
- The repo is public (the user's choice). Push only commits that passed `./init.sh`.
- `progress.md` (session log written by the memory server) is committed with each session's work.

## Learnings

- MaliBridge 0.5.7 (the installed app) has these options, checked in the APK strings:
  "Controller as mouse and keyboard" (left stick WASD, right stick mouse, D-pad arrow keys,
  A Space, Start Esc, Back Tab), "Screen keys", "Layout", "Edit", "Snap", "Adaptive sticks",
  and per-button targets including "Hidden". There is **no** "Button mapping" option and no
  profile import. Do not name app menus that are not in the installed APK.
- The default on-screen gamepad (L1/L2, D-pad, left stick on the left; right stick and face
  buttons on the right) covers the bottom-right area where the action ring sits (F2).
- The bundled libraries in `ForeverTouch/Libs/` are byte-identical to `ConsolePort/Libs/External`
  in the ConsolePort 3.3.20 release. LibActionButton treats Forever (16001) as mainline.

## Known findings from a first review (2026-12-15, not fixed yet)

An earlier read-only agent review found these. Confirm or refute them, then look for more.

High:
1. The git history shows the author's personal email. Rewriting history is the user's decision.
2. There is no LICENSE for the project's own code (all rights reserved by default).
3. Fixed in PR #1: `LICENSES.txt` now includes the Ace3 BSD text for
   CallbackHandler-1.0.

Medium (`ForeverTouch/Core.lua`, `Layout.lua`):
4. Camera `MoveView*Start` can keep running if the key release is lost (bindings changed while
   held, app loses focus). Suggested: call the `MoveView*Stop` functions in `applyBindings` and
   on `PLAYER_ENTERING_WORLD`.
5. Fixed in PR #3: `Layout.ParseNumber` rejects NaN for `/ft escala`
   and `/ft velocidad`.
6. Fixed in PR #3: only `lockActionBars` (or `LOCK_ACTIONBAR_TEXT` on
   older clients) refreshes the button lock. Not yet checked which name Forever sends.
7. Entering combat during a drag hides the movers without `StopMovingOrSizing`.
8. `StartMoving` can make WoW save its own position (user-placed) besides the addon's saved one.
9. Fixed in PR #3: the after-combat queue runs in a fixed order and
   each step on its own; an error is reported in chat and the other steps still run.
10. With `/ft redondo off` the circle highlight/pushed textures show as an opaque disc.
11. `ToggleGameMenu()` fallback is likely protected on mainline; `pcall` hides the failure.
12. At scale about 1.5–1.8 the utility column overlaps the outer ring (F2 placement).

Tests and scripts:
13. Fixed in PR #2: the mock only has the real widget methods per type,
    counts protected calls in combat (parents of secure frames included), and tests dragging and
    errors hidden by the round-skin pcall. NaN and `CVAR_UPDATE` tests come with their fixes.
14. Fixed in PR #2: `tests/libs.sha256` and XML parse checks.
15. Fixed in PR #2: `deploy.sh` pushes to `ForeverTouch.new` and swaps
    only after a good push; `tests/test_deploy.py` checks it with a fake adb.

Low (fixed in PR #1): stale "DroidDeck" wording, stale Lua test header,
`/ft camara` printing the internal mode name, README missing `/ft on`, `/forevertouch` and the Shift
note. The bundled LibActionButton is upstream commit 43267bb; upstream 4fd370a later fixed
`not self._state_type == "action"` in SpellVFX_PlayTargettingReticleAnim without a MINOR bump.
It does not affect ForeverTouch, which only uses "action" states.

## What a reviewer cannot check here

In-game behaviour on WoW Forever 1.60.1 (API surface, paging, state conditions, secure clicks
on touch). That needs the user's phone; do not automate it.
