# Contributing to ForeverTouch

English or Spanish, both are fine. Puedes escribir en español.

## Report a bug

Open an [issue](https://github.com/JDis03/ForeverTouch/issues) with what you did, what happened, and a screenshot if it helps. Type
`/ft report` in the game and paste what it shows. Problems with the app itself go to [Nexus](https://github.com/JDis03/DroidDeck/issues).

## Send a change

1. Branch from `main`, one change per pull request.
2. Run `./init.sh`. It needs `lua5.1` and Python 3, and runs the addon against a mock of the game. GitHub runs it on your pull request too.
3. Say what you tried in the game and on which phone. The mock cannot tell how a button feels under a finger.

Leave `## Version:` in `ForeverTouch.toc` as it is: a new number publishes a release as soon as it reaches `main`.

## Where things are

| Path | What it is |
| --- | --- |
| `ForeverTouch/Core.lua`, `Layout.lua` | the action ring, menu row, editor and where everything goes |
| `ForeverTouch/Extra.lua` | the buttons of action bars 2 and 3, Shift and Alt |
| `ForeverTouch/Bags.lua`, `Characters.lua`, `Chat.lua` | bags, other characters' items, chat |
| `ForeverTouch/Locale.lua` | every text, in English and Spanish |
| `ForeverTouch/Libs/`, `Media/ConsolePort/` | other people's work, unchanged; do not edit |
| `tests/` | the mock of the game and the checks |
| `deploy.sh` | copies your version to a phone over adb |
| `HANDOFF.md`, `AGENTS.md` | pending work and notes, mostly for coding agents |

## Rules

- Your change is published under GPL-3.0, like the rest. Say where any code or art that is not yours comes from.
- Nothing from WoW Imito: its licence does not allow it.
- Never show, hide, move or rebind a protected button in combat. Use `outOfCombat` in `Core.lua`.
- Nothing that plays by itself. Blizzard forbids it.

## Publish a version

Raise `## Version:` in `ForeverTouch/ForeverTouch.toc` (three numbers) in the pull request. When it
is merged into `main`, GitHub Actions runs `init.sh` and publishes the release `vX.Y.Z` with
`ForeverTouch.zip`. A merge that keeps the version publishes nothing. Nexus installs the newest
release on its own; a copy put there by `deploy.sh` stays until a version is published after it.
