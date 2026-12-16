# ForeverTouch

Touch addon for WoW Forever 1.60.1 on Android (MaliBridge / DroidDeck). It imitates the
Imito Touch UI features with our own code; no WoW Imito code, art or names are included.

## Layout

- `ForeverTouch/`: the addon folder that goes into `World of Warcraft/_forever_/Interface/AddOns/`.
- `extras/ForeverTouch-DroidDeck.icp`: on-screen controls profile for DroidDeck 0.7+ (not used by
  MaliBridge 0.5.7).
- `tests/`: offline tests (mock WoW API) run by `./init.sh`.
- `deploy.sh`: runs `init.sh` and copies the addon to the phone over ADB.

## Install by hand

1. Copy `ForeverTouch/` to `World of Warcraft/_forever_/Interface/AddOns/`.
2. In MaliBridge, set the touch mode to direct touch, so a tap clicks where you touch.
3. On the character screen, under AddOns, enable ForeverTouch and disable the WoW Imito addons.

## In game

- Bottom right: action bar 1 as a ring of large buttons (slot 1 is the big one). It follows
  forms, stealth and bar paging like the main bar. Drag spells from the spellbook onto them.
- The button above the ring targets the nearest enemy. Right side: bags, map and game menu.
- Camera: the arrow keys (MaliBridge's D-pad with "Controller as mouse and keyboard" on).
  `/ft camara girar`: left/right turn the character and up/down tilt the camera;
  `orbitar`: the camera turns without the character; `off`: arrows work as normal.
- Commands (`/ft` or `/forevertouch`): `/ft` (help), `/ft on`, `/ft off`, `/ft mover`, `/ft fijar`,
  `/ft escala 1.2`, `/ft camara girar|orbitar|off`, `/ft velocidad 1.5`, `/ft redondo off`, `/ft reset`.
- With WoW's "Lock Action Bars" option on, hold Shift while dragging a spell off a button to
  remove it (WoW's pick-up modifier).
