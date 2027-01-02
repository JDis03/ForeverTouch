# ForeverTouch

Touch addon for WoW Forever 1.60.1 on Android (MaliBridge / DroidDeck). It imitates the
Imito Touch UI features with our own code; no WoW Imito code, art or names are included.

## Layout

- `ForeverTouch/`: the addon folder that goes into `World of Warcraft/_forever_/Interface/AddOns/`.
- `extras/ForeverTouch-DroidDeck.icp`: on-screen controls profile for DroidDeck. MaliBridge 0.5.7
  can import it from "Diseños guardados…" → "Importar" (not tested yet).
- `tests/`: offline tests (mock WoW API) run by `./init.sh`.
- `deploy.sh`: runs `init.sh` and copies the addon to the phone over ADB, marked as a test copy.
- `package.py`: builds `dist/ForeverTouch.zip`, the file a release carries.

## Install by hand

1. Copy `ForeverTouch/` to `World of Warcraft/_forever_/Interface/AddOns/`.
2. In MaliBridge, set the touch mode to direct touch, so a tap clicks where you touch.
3. On the character screen, under AddOns, enable ForeverTouch and disable the WoW Imito addons.

## Publish a version

Raise `## Version:` in `ForeverTouch/ForeverTouch.toc` (three numbers) in the pull request. When it
is merged into `main`, GitHub Actions runs `init.sh` and publishes the release `vX.Y.Z` with
`ForeverTouch.zip`. A merge that keeps the version publishes nothing. Nexus installs the newest
release on its own; a copy put there by `deploy.sh` stays until a version is published after it.

## In game

- Bottom right: action bar 1 as a ring of large buttons (slot 1 is the big one). It follows
  forms, stealth and bar paging like the main bar. Drag spells from the spellbook onto them.
- The button above the ring targets the nearest enemy. On top of the ring: bags, map and game menu.
- Look (`/ft redondo off` turns it off after a /reload): round buttons built like ConsolePort's,
  with its art: the icon cut round, cooldowns and Blizzard's casting fill under the same round
  mask, ConsolePort's gold ring on top (lit on hover, checked, equipped items and the attack
  flash), and its proc glow above the ring. Bigger charge numbers. A tap makes the ring shrink a
  little and spring back. An interrupted cast flashes the button round instead of Blizzard's
  square border, and Blizzard's square targeting reticle is not shown. `/ft efectos` shows the
  proc glow on every button until you type it again, to see it without waiting for a proc.
  ConsolePort's textures are in `ForeverTouch/Media/ConsolePort/`, unchanged, under the Artistic
  License 2.0 (see `NOTICE.txt` and `LICENSE.md` there).
- Blizzard's action bars 1, 2 and 3 and its experience bar are hidden, like with ConsolePort.
  Their spells and items are in the extra buttons (next point).
  At the bottom edge, a thin experience bar in your class colour (rested part in blue) takes
  their place. The micro menu (character, talents, etc.) and the bag slots move into a toolbar:
  touch the experience bar (a small gold bar at the level cap) and the toolbar opens right above
  it, centred on it like ConsolePort's (it slides left only if a big ring reaches it),
  with your experience numbers and the rest tooltip; it hides a second after you touch somewhere
  else, or after you use one of its buttons. Only that bar takes touches while the toolbar is
  hidden. `/ft off` reloads the UI to give Blizzard's bars back. Bars 4 and up are left as set
  in WoW's options.
- More buttons (`Extra.lua`), for the rest of the spells, items and macros: action bars 2 and 3, 24 slots, whatever
  is on them already. At first six of bar 2 stay in view around the ring, and the book button next to the big one
  opens the rest in a ring around itself. A tap on a spell there uses it and closes the ring; the cross in the
  middle closes it without using anything. It all works in combat. The editor window's Extra tab sets how many stay in view:
  with 12 all of bar 2 does and bar 3 is in the ring that opens; with 0 only the opener buttons show, and with
  five or fewer each bar has its own. It also sets their size and turns them off, and each one can be dragged
  to another place in the Move tab. A ring that opens shows its empty slots only while the spells are unlocked
  or one is on the cursor. `/ft extra` turns them off and on, `/ft extra 8` leaves eight in view, and `/ft extra reset`
  goes back to the start. With Bartender4 or the game's own bars, the same slots are bars 2 and 3.
- Shift and Alt change what the ring's twelve buttons hold while they are down, as ConsolePort's modifiers do: Shift
  shows bar 2, Alt bar 3 and both together 12 more slots (page 2 of the main bar). With the key up the ring
  is back. The Extra tab picks the bar for each, or none. It needs a Shift or Alt key: a keyboard's, or a
  button for that key in the on-screen controls, which may also be one that stays down until the next tap. In a vehicle or
  with a boss's special bar the ring keeps that bar. Shift and Alt still do everything else they do in WoW.
- Bags: all of them in one window that works like Bagnon's, with our own code (`Bags.lua`). It is
  Blizzard's combined bag window laid out again, so every way of opening the bags opens it and its
  slots do what Blizzard's do: tap an item to pick it up or put it down, hold it to use, equip or
  sell it (or put it in a mail), drag it to move it. On top: Blizzard's bag menu, a row with each bag and its
  free slots (tap a bag to leave it out; drop an item on it to put it there), sort, search, sizes
  (the gear) and close. Drag the title to move the window; it opens beside the ring until you do.
  Special bags' free slots are tinted. The reagent bag and the keyring are in the same window, after
  the other bags, each with its button in the row (their slots are our own buttons, which run Blizzard's
  click). The keyring's slots show once it holds a key. `/ft bags` goes back to the game's own bags (and again
  returns), `/ft bags reset` restores its place and size. The editor window's Bags tab (`/ft opciones`,
  then Bags) has the same settings: on/off, size, columns, the row of bags, the keyring, the other
  characters' items and reset. The bank keeps Blizzard's window. With
  Bagnon on, or in the game's gamepad interface, ForeverTouch leaves the bags alone.
- Other characters' items (`Characters.lua`): the portrait, first button of the bag window, lists the
  account's other characters with their level and money. Tap one to see its bags (with the reagent bag
  and the keys), its bank and what it wears, with the date of that copy. It is only to look: the items
  show their tooltip and cannot be moved. The game tells an addon only what the character being played
  has, so each one is saved while you play it, and its bank while it is open: enter once with each
  character, open its bank once, and leave from the game's menu so that the game writes the file
  (`ForeverTouchCharacters`). "Forget" deletes one character's copy; turning the setting off deletes the
  copy of the one you are playing.
- Chat: the game's own chat with the look of Glass Forever, with our own code (`Chat.lua`). No window
  frame: a dark band that fades out behind each message, new messages slide in from below and fade out
  after a while, a line under the chosen tab and under the writing box (in the channel's colour).
  For a finger: bigger text, tabs and writing box, drag the messages to read older ones, tap them to
  bring back the faded ones, and a round button that goes to the newest (gold when something new came
  in). It only dresses Blizzard's chat window: the text, links, menus, tabs and writing box are still
  the game's. The editor window's Chat tab has every setting; its first row (or `/ft chat`) gives the
  game's own look back, and an error in our code does the same by itself. With Glass, Prat,
  BasicChatMods, Natter, Chattynator or ElvUI on, ForeverTouch leaves the chat alone. The combat log
  keeps the game's look, and Edit Mode still sets the chat's place and size.
- `/ft informe` (`/ft report`): the version that is running, how many times the map button opened and
  closed the map in combat or did nothing, and the last five things of ForeverTouch's that the game
  blocked. It is saved with the settings (`ForeverTouchReport`), with the call that led to each one.
- Camera: the arrow keys (MaliBridge's D-pad with "Controller as mouse and keyboard" on).
  `/ft camara girar`: left/right turn the character and up/down tilt the camera;
  `orbitar`: the camera turns without the character; `off`: arrows work as normal.
- Commands (`/ft` or `/forevertouch`): `/ft` (help), `/ft on`, `/ft off`, `/ft mover`, `/ft fijar`,
  `/ft escala 1.2`, `/ft camara girar|orbitar|off`, `/ft velocidad 1.5`, `/ft redondo off`, `/ft efectos`, `/ft extra`, `/ft bolsas`, `/ft chat`, `/ft reset`.
  `/ft mover` also moves the toolbar ("Menú y bolsas").
  Every command also has an English name: `/ft edit`, `/ft lock`, `/ft options`, `/ft scale`,
  `/ft camera turn|orbit|off`, `/ft speed`, `/ft round`, `/ft effects`, `/ft minimap`, `/ft bags`, `/ft spells` (`/ft hechizos`).
- Tooltips: touching a button shows its spell or item (target, bags and map show their name) for
  3 seconds, beside the ring and away from the finger. Out of combat only by default; the Options
  tab sets off / out of combat / always.
- Language: the texts follow the game client's language (`Locale.lua`): Spanish for esES and esMX,
  English for every other client, and English for any text a language lacks.
- Spells stay locked on the ring ("Lock spells" in the Options tab, on by default; WoW's own "Lock
  Action Bars" does not count here). To move one, hold ForeverTouch's minimap button for a second, or
  right-click it, or type `/ft spells`: every button gets a light blue edge and the spells can be
  dragged to another button or off the ring. The same again locks them, and so does combat. While they
  are unlocked a tap casts when the finger lifts. Shift (WoW's pick-up modifier) does not take a locked
  spell off, since it changes the ring. Dropping a spell from the spellbook on a button always works.
