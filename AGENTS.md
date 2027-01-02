# AGENTS.md: ForeverTouch

Touch addon for WoW Forever 1.60.1 (Interface 16001) played on Android through MaliBridge
(com.droiddeck.launcher.mali 0.5.7, a DroidDeck fork) on a Xiaomi 25069PTEBG (Mali-G720).

- **Own code only.** It imitates the Imito Touch UI features and look, but never copy WoW Imito
  code, art, textures or names. The Imito license limits its Touch UI to personal use with WoW Imito.
- Bundled libraries in `ForeverTouch/Libs/` are unchanged copies from ConsolePort 3.3.20
  (LibStub, CallbackHandler-1.0, LibButtonGlow-1.0, LibActionButton-1.0; BSD/public domain).
  Keep `LICENSES.txt` up to date. ConsolePort (Artistic 2.0) is the reference for APIs that work
  on Forever; Forever behaves like the mainline (retail) API.
- `ForeverTouch/Media/ConsolePort/` holds eleven of ConsolePort 3.3.20's files, unchanged: textures for the
  round buttons and their shadow (the user chose ConsolePort's look on 2026-12-17) and the bag, map and
  game menu icons of the utility row (2026-12-18). Keep them byte-identical
  (`tests/media.sha256`), keep `LICENSE.md` and `NOTICE.txt` next to them, and list any file added
  or changed there (Artistic License 2.0, section 4). Copy no ConsolePort code.
- Public remote: `origin` = github.com/JDis03/ForeverTouch (created 2026-12-15 at the user's request).
  Everything pushed is public: no secrets, personal data or Imito material. Push only commits
  that passed `./init.sh`.
- `progress.md`: session log (newest first) written by the memory server at the end of each
  session: summary, what was verified, what is still unverified. Reviewers without the memory
  server should read it with `feature_list.json`. Commit it together with the session's work.
  The server moves the oldest entries to `progress-archive.md`; commit that file too.
- `HANDOFF.md`: decisions, learnings and open review findings copied from the memory server for
  agents without it. Update it when they change.
- Health check: `./init.sh` (luac5.1 syntax, `tests/test_forever_touch.lua`, `tests/test_bags.lua`,
  `tests/test_characters.lua`, `tests/test_chat.lua` and `tests/test_extra.lua` with a strict mock WoW API,
  `tests/test_forever_touch_files.py` with XML and library checksum checks, `tests/test_deploy.py`
  with a fake adb). Run it at the start and end of every session. When a library in `Libs/` is
  upgraded on purpose, regenerate `tests/libs.sha256` and update `LICENSES.txt`.
- The world map tests (`tests/game_map.lua`) also run on Blizzard's own code, which is not in this repo:
  `WOW_SRC=<exported interface source>/Interface/AddOns lua5.1 tests/test_forever_touch.lua ForeverTouch`.
  So do the extra buttons' tests (`tests/secure_game.lua`, Blizzard_RestrictedAddOnEnvironment), with `tests/test_extra.lua`.
- Deploy to the phone: `./deploy.sh` (ADB through the user's tunnel, `adb connect 127.0.0.1:15555`).
  Phone AddOns folder: `/sdcard/wow/World of Warcraft/_forever_/Interface/AddOns`.
- Merging a new `## Version:` into `main` publishes a public release that Nexus installs on its own
  (`.github/workflows/release.yml`, `package.py`). Raise it only in a pull request the user has
  tested on the phone; without a new version a merge publishes nothing.
- Work one feature from `feature_list.json` at a time; mark it done only after it is verified
  in game on the phone.
- Only name MaliBridge menus that the user can see: check the UI code of the branch
  `malibridge-v0.5.7` in the user's DroidDeck fork, or their screenshots, before telling the user
  where an option is. APK strings alone are not menus (see HANDOFF.md).
- The user writes Spanish and types from the same phone: do not tap or automate the phone UI
  while they use it; read-only screenshots and logs only, after they say "listo".
- Protected frames: never change secure frames, attributes or bindings in combat; defer with
  the `outOfCombat` helper in Core.lua.
