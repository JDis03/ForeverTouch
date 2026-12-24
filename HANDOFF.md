# HANDOFF: context for reviewers and agents without the memory server

The project's memory (decisions, learnings, todos) lives in a local memory server that is not
in this repo. This file copies what a reviewer needs. Read it with `AGENTS.md`,
`feature_list.json` and `progress.md`.

## State (2026-12-23)

- PRs #1–#12 are merged. #13 (editor tabs), #14 (languages) and #15 (releases) are open and wait
  for the user's in-game test. Merge them in that order: merging #15 publishes the public v0.2.0.
- The phone runs a test copy with the three (`0.2.0-dev.202612231031`), not `main`.
- The user's game client is English (`textLocale "enUS"` in Config.wtf), though they write Spanish.
  They want the addon in English too (2026-12-23), so #14 needs no language setting.
- Once there is a release, the Forever Plus launcher installs the addon where it is missing and
  Nexus (JDis03/DroidDeck) updates it. Neither keeps a copy of the addon.
- 2026-12-23 phone test of PR #11 and #12: the user reported that it works. The log had no Lua
  errors, and the ring buttons, bags, map, game menu and the row were saved at their new places.
- Not confirmed: PR #11's fix for `MicroMenuContainer.lua:137`. That error showed in 1 of 3 UI
  loads, and the tested session shows no `/reload`. If it comes back, look there first. Blocked
  actions were not checked either (taintLog was off).
- 2026-12-22 phone test of PR #9 and #10: works, no blocked actions with `/console taintLog 2` on.
  Not confirmed: whether the gear's tooltip (ping and FPS) stays on screen after a tap.
- F1 stays `in_progress` until its items are confirmed in game. F2 (fit to the MaliBridge
  controller) needs a full-screen screenshot with the controls visible. F3 (DroidDeck .icp) is
  pending.

### Next, first: open the map and the bags with Blizzard's own code (before publishing #15)

- User report, 2026-12-24: an interface error blamed on an addon, exact text and moment unknown.
  ForeverTouch was the only addon loaded (nothing else has written SavedVariables since 12-20).
- Logs: no Lua errors up to 22:54, where General.log stops (the game ran until 23:20). taintLog was
  on from about 22:59 to 23:20 and shows no blocked action. So the cause is not confirmed.
- Main suspect, from the 1.60.1 source: `ForeverTouchMap` calls `ToggleWorldMap()` from our code.
  Every map pin then calls `SetPassThroughButtons` (Blizzard_MapCanvas.lua:331,
  MapCanvas_DataProviderBase.lua:288-300), a protected function, so opening the map in combat
  should be blocked and blamed on us. To confirm: `/console taintLog 2`, then open the map in combat.
- `ForeverTouchBags` calls `ToggleAllBags()` the same way. It may taint the item buttons; not checked.
- Suggested fix: make both `SecureActionButtonTemplate` buttons with `type = "click"`. The map's
  `clickbutton` can be `MinimapCluster.ZoneTextButton`, whose OnClick only calls `ToggleWorldMap()`
  (Mainline/Minimap.lua:110-112). For the bags, a plain click on `MainMenuBarBackpackButton`
  only toggles the backpack (`ToggleBag`, MainMenuBarBagButtons.lua:69-83), not all the bags, so
  check that it is enough or find another secure way. Another way is Blizzard's bindings TOGGLEWORLDMAP and
  OPENALLBAGS, which ConsolePort uses.
- The row then holds protected buttons: `placeUtility()` in `Options.resetAll` runs at once today
  and must wait for the end of combat (`outOfCombat`), as `placeRing` does.
- Tests: neither button calls the globals from our code; `/ft reset` in combat makes no protected
  call. Then test on the phone, in and out of combat, with taintLog on.

### Next, second: a tooltip on every button (new branch and PR, after #13 and #14 are merged)

User request, 2026-12-23: "le falta el tooltip a cada boton". The two editor fixes that were listed
here are in #13.

- Today: `LAB_CONFIG.tooltip = "disabled"` in Core.lua, on purpose. A tap leaves the cursor on the
  button, so a normal tooltip would stay open. The target, bags and map buttons have none either.
- Wanted: touching or hovering a button shows its tooltip, and it hides by itself after about 3
  seconds, on `OnLeave`, or when combat starts. Out of combat only by default. A row in the Options
  tab picks off / out of combat / always, saved and checked in `Layout.Normalize`, with texts in
  both languages.
- The 12 ring buttons show their spell or item (`button:SetTooltip()`; nothing for an empty slot).
  Target, bags and map show their name. The game menu button already has Blizzard's own tooltip:
  hide that one after the same time too.
- Place: not over the ring or under the finger. LibActionButton's `UpdateTooltip` uses the game's
  default corner when the `UberTooltips` CVar is 1, and that is the bottom right, where the ring is.
  Anchor it on our own, clear of the ring and on screen wherever the ring was moved.
- Keep LibActionButton's own tooltip disabled and do not make the button the tooltip's owner:
  the library calls `UpdateTooltip` for a button that owns GameTooltip, which moves it back to the
  default corner. Use one of our frames as the owner and hide the tooltip only while we own it.
- Do not change the bundled library. No tooltips from the ring while the editor is open.
- Tests: shows and hides after the time; a second button restarts the time; empty slot; combat; the
  three modes; another owner's tooltip is left alone; the tooltip does not overlap the ring.

### Earlier

- 2026-12-16: PRs #1–#3 merged. PR 6 (hide Blizzard's main bar, menu and bags toolbar, new
  ring and utility places, settings version 2) is open and waits for the user's phone test.
- 2026-12-17: first phone test of PR 6: bars 2 and 3 stayed on screen (only bar 1 was hidden).
  The user asked to hide them and to show the experience like ConsolePort's thin yellow bar
  (their screenshot). PR 6 now hides bars 2 and 3 and Blizzard's experience bar and makes the
  toolbar's handle an experience bar; waits for a second phone test. Before updating, drag the
  spells and items on bars 2 and 3 onto the ring: their slots are on no ring page and vanish
  from the screen.
- 2026-12-18: the user tested main after PR 8 ("ya se ve mejor y funciona") but the game showed
  Blizzard's "too many AddOn errors" warning, the gear did nothing and the utility icons looked
  like Imito's. A new PR (branch claude/rosca-iconos-sombra) makes the gear Blizzard's own game
  menu button, uses ConsolePort's bag, map and menu icons, turns off pixel snapping on the ring,
  adds ConsolePort's soft shadow and fixes two toolbar bugs (bag slots after Blizzard's bag bar
  layout, a hidden key ring shown). The Lua errors were taint from how the bars were hidden; fixed
  in PR #10.

## Decisions

- Own project and repo, separate from the user's private launcher repo, with its own
  health check (`init.sh`), deploy script and feature list.
- The repo is public (the user's choice). Push only commits that passed `./init.sh`.
- `progress.md` (session log written by the memory server) is committed with each session's work.
- The game menu is never opened from addon code (ShowUIPanel, ToggleGameMenu or a secure click
  proxy): opened by an addon, GameMenuFrame builds its buttons in addon code and the game then
  blocks Log Out and Exit Game. The gear is Blizzard's MainMenuMicroButton, moved invisible on
  top of our round button (2026-12-18).
- Blizzard's bars are hidden the way ConsolePort 3.3.20 hides them on Forever, where the user saw
  no errors (ConsolePort_Bar/Controller/Blizzard/Mainline.lua): the frame type's own methods
  (GetFrameMetatable().__index) instead of Edit Mode's Hide override, isShownExternal purged,
  statehidden set with SetAttributeNoHandler, the buttons purged from Blizzard's dispatchers, only
  StatusTrackingBarManager hidden, the gamepad bar hidden in place, and no Show hooks except the
  gamepad bar's (2026-12-19, after the phone's taint.log blamed ForeverTouch).
- Placing buttons is done in ForeverTouch's own editor window, like ConsolePort's layout editor
  (user, 2026-12-22: "hay que crear interfaz como console port"). It opens from Blizzard's AddOn
  button by the minimap through the .toc (AddonCompartmentFunc), not LibDBIcon and not
  AddonCompartmentFrame:RegisterAddon, which writes into Blizzard's table.
- The addon has its own bag window (user, 2026-12-24: "los bags deven ser como bagnon"; read as part
  of ForeverTouch, not yet confirmed by the user). It replaces the 2026-12-22 choice of leaving the
  bags to Bagnon. `ForeverTouch/Bags.lua` lays out Blizzard's combined window
  (ContainerFrameCombinedBags) again instead of building a window with new buttons as Bagnon does:
  Blizzard's item buttons keep using, equipping, selling and mailing items from Blizzard's code, and
  every way of opening the bags works without replacing it. Bagnon needs its own item buttons,
  cooldowns and hooks that read the call stack for that. ConsolePort also keeps Blizzard's window.
  - Rules in that file (a test checks them): write no field on a Blizzard frame, call no Blizzard
    Lua function that writes, never show or hide the window from addon code. Hooks run after
    Blizzard's own layout.
  - It turns the game's `combinedBags` setting on once and gives the old value back with `/ft bags`
    or `/ft off`. That change runs Blizzard's code from ours, so the first session after installing
    needs one `/reload`; not seen in game, only a precaution.
  - `ForeverTouchBags` needs nothing from it: its secure click on MainMenuBarBackpackButton calls
    ToggleBag(0), which with combined bags is the whole window.
  - Left out of what Bagnon has: bank and guild bank windows, other characters' items, item counts in
    tooltips, filter tabs and rules, skins and colours, its own sorting and locked slots. The key ring
    (and a reagent bag, if Forever has one) keeps Blizzard's small window.
- ForeverTouch also has its own round button on the minimap's edge, like Bartender4 (user,
  2026-12-22: "ps obvio debe tener su propio boton"). It is our own code (ForeverTouchMinimapButton,
  Core.lua), not LibDBIcon/LibDataBroker: their licence could not be confirmed. A tap opens or
  closes the editor, a drag slides it around the edge, db.minimap.angle keeps the place, and
  /ft minimapa hides or shows it. The AddOn compartment entry and /ft mover stay.
- No reload button in the editor (user, 2026-12-23: "Sí, quítalo"). Like Bartender4 (Bar.lua:95-107,
  310-312, AceDB/LibWindow), moves go into ForeverTouchDB at once; the game writes it on logout,
  exit through its menu or /reload, and closing from the launcher loses it for any addon. Forever
  1.60.1 has no API to write saved variables earlier. "Listo" says so.
- Bags, map and game menu move one by one in the editor (user: "podrían ser individual"), saved
  in db.utilityButtons as offsets from their place in the row; the row's tab (outside the grab
  circles, above the row or below it at the top of the screen) still moves all three. The menu handle moves the slot; Blizzard's MainMenuMicroButton follows by SetAllPoints.

- The editor has three tabs (user, 2026-12-23: "vamos con la interfaz y las mejoras"): Mover
  (drag buttons, as before), Opciones (size, camera stick, camera speed, minimap button) and
  Avanzado (round buttons, proc glow test, factory settings and turning the addon off, both with a
  second tap to confirm). Rows follow ConsolePort's settings rows (name left, control right; its
  Number/Select step with the d-pad, here with 48-wide buttons). The /ft commands and the rows
  share the Options setters, so they stay in step. Per-button size is left for its own PR.

- Texts follow the client's language (user, 2026-12-23: "que use el idioma del cliente",
  "tambien los idiomas"): ForeverTouch/Locale.lua holds enUS (base) and esES (also used for esMX),
  picked by GetLocale(); a missing text falls back to English, then to its key. Core.lua writes no
  chat line or label itself (a test checks it). New texts go in both tables.
- Every setting can be changed by touch in the editor window, not only with /ft (user, 2026-12-24:
  "ve agregando los ajustes a la interface"). Each new feature brings its rows. The bag window's
  settings are on the editor's Bags tab; it calls the same Bags.Set*/Reset functions as /ft bags and
  the bag window's gear, and Bags.OnChange refreshes the tab when the window's own buttons change
  something. Per-bag hiding and the window's place stay in the bag window (tap a bag, drag the title).
- The editor window looks like ConsolePort's settings windows (user, 2026-12-24: "la interfaz mas
  bonita como consoleport de referencia"), drawn by our own code with atlases Forever's own
  interface uses (tabs from the character select bar, ConsolePort's row band, grey square buttons,
  the gold on/off box); no ConsolePort file was added. A missing atlas falls back to a plain colour.
  New rows use optionRow/stepperRow/toggleRow/actionRow and get the look for free.
- The chat looks like Glass Forever (user, 2026-12-24: "Como Glass Forever", then "ps haz q no falle":
  not failing comes before the look). `ForeverTouch/Chat.lua` dresses Blizzard's chat window instead of
  replacing it as Glass does. Read in Glass Forever 1.3.3 (4b2271a): its errors on Forever came from
  replacing or wrapping the game's chat code, not from the look. What it does, and what is done here:
  - It draws every message again and measures its text; in dungeons the text and its height are hidden
    from addons (overlapping messages, a queue stuck on one message; its 1.0.11). Here the game draws
    the text, our bands are anchored to its lines, and a hidden height is replaced by a line's height.
  - It replaces or wraps the message handlers and adds message filters (its 1.0.11, 1.1.1, 1.1.8). Here:
    no hook, no filter, no replaced function. New messages are noticed with
    AddOnDisplayRefreshedCallback, one of the functions Blizzard opens to addons as secure
    (Blizzard_SharedXML/ScrollingMessageFrame.lua:797-962).
  - It opens, fills or sends from the writing box (its 1.0.8, 1.1.4, 1.1.7, 1.2.2). Here the box only gets
    other art and a scale.
  - It anchors the game's chat to its own frame, and Edit Mode saves that (its 1.1.5). Here our frames
    are anchored to the chat, never the other way round, and nothing in the game's settings is written.
  - It opens menus and tooltips from its own code with the controller interface on (its 1.3.1). Here
    links and menus are Blizzard's, and our frames are not children of the chat window, which that
    interface walks and measures (Blizzard_GamepadSmartNavigation/Utility.lua).
  - Any error of ours is caught, passed on to the error handler, and gives the game's look back until
    the next /reload; the chat goes on. Turning the look off leaves the game's chat as it was.
  - Left out of Glass's look, because it needs the parts that failed: whisper windows and tabs of its
    own, emote picker, history kept between sessions, colours and icons inside the text, copy window,
    hiding the game's side buttons and scroll bar, and the fade at the top edge.
  - Not confirmed in game: everything about it. Look first at links under the finger's frame, tabs after
    their size changes, and the writing box at the bottom edge (it grows only as far as the screen lets it).
  - `WOW_SRC=<exported interface source>/Interface/AddOns lua5.1 tests/test_chat.lua ForeverTouch` runs
    the chat tests on Blizzard's own message window code. That code is not in this repo; do not add it.

## Learnings

- MaliBridge 0.5.7 is built from the branch `malibridge-v0.5.7` of the user's DroidDeck fork
  (github.com/JDis03/DroidDeck). Its real in-game menus, read in that branch's UI code
  (`ui/SessionOverlay.kt`, `ui/InputQuickSettings.kt`, `ui/InputSettingsPage.kt`,
  `ui/InputSurfaceDialog.kt`), with the labels the user sees in Spanish:
  - Game drawer, tab "Mando", group "Visibilidad": "Controles en pantalla" (Auto, Siempre,
    Nunca), "Tamaño de botones" (80–125 %) and "Sticks adaptables" (on by default; shown only
    when the layout can be edited and the on-screen controls are not set to Nunca).
  - Same tab, group "Input profile" (not translated, shows in English): "Perfiles de entrada" →
    "Editar" → "Disposición" → "Editar en pantalla" (drag to move, drag a corner to resize,
    "Quitar control", "Propiedades", "Ajustar", "Restablecer posiciones", "Deshacer", "Listo").
  - "Diseños guardados…" has "Importar", which reads an `.icp` file (`InputLayoutFile.import`),
    so `extras/ForeverTouch-DroidDeck.icp` can be imported in 0.5.7. Imported sticks are not
    floating.
  - An earlier note here said there was no import and named English menus ("Layout", "Edit",
    "Snap", "Adaptive sticks") taken from APK strings; those strings are not menus the user
    sees. Name only menus found in that branch's UI code or in the user's screenshots.
- Adaptive sticks (floating, hidden when idle, drawn as a thin ring) take touches up to about
  1.7 times their drawn reach (`InputSurfaceView.kt`), and the default face buttons sat where the
  action ring is. The user has since edited the controls; with the touch mode "Directo" their
  taps reach the addon (screenshot 2026-12-16).
- The default on-screen gamepad (L1/L2, D-pad, left stick on the left; right stick and face
  buttons on the right) covers the bottom-right area where the action ring sat (F2).
- How ConsolePort 3.3.20 hides Blizzard's bar (read in the release source, tag 3.3.20):
  `ConsolePort_Bar/Controller/Blizzard/Mainline.lua` hides the main bar once on load and stops
  the events that show it again; Blizzard re-shows the gamepad bar on interface style changes
  and ConsolePort hides it again. The floating menu and bags the user sees come from
  `ConsolePort_Bar/View/Toolbar/Toolbar.lua`: the micro menu buttons and bag slots move into a
  toolbar at the bottom centre that opens on mouse over ("Hover", the default) and closes 1 s
  after the cursor leaves. ForeverTouch does the same with its own code (PR 6).
  ConsolePort also hides action bars 2 and 3 by default (`Model/Database.lua` 164-172,
  `Model/Utils.lua` 11-44) and Blizzard's `StatusTrackingBarManager` (`Mainline.lua` 88), and
  draws its own watch bar at the bottom edge: XP in the class colour (`xpBarColor`), rested part
  blue or purple, text "XP: cur / max (+rested%)" and Blizzard's rest tooltip on mouse over
  (`Widget/Watch/Watch.lua` 123-298, 343-350; `View/Toolbar/Watchbar.lua`).
- Blizzard's UI source for Forever is public (Gethe/wow-ui-source, branch `forever` = tag
  `1.60.1`). In its .toc files `[Game]` is the `Camelot` folder (Forever) and `[Family]` is
  `Mainline`; a Mainline file loads on Forever unless it says `ExcludeLoadGameType camelot`. Use it
  to check that a texture or atlas is used by Forever's own UI before using it (reference only,
  copy no code). The look PR uses `Interface\Minimap\MiniMap-TrackingBorder` (ItemDisplay.xml:84,
  GroupLootFrame.xml:94) and the atlas `GarrLanding-CircleGlow` (Mainline/Minimap.xml:153), with
  a runtime fallback (`SetTexture` returns false, `C_Texture.GetAtlasInfo` returns nil).
- The bundled libraries in `ForeverTouch/Libs/` are byte-identical to `ConsolePort/Libs/External`
  in the ConsolePort 3.3.20 release. LibActionButton treats Forever (16001) as mainline.
- Phone logs: Forever writes Lua errors with stacks to `_forever_/Logs/General.log` (`[E][Lua]`
  lines) and taint to `Logs/taint.log` after `/console taintLog 1` or `2` and `/reload`. The files
  stay at 0 bytes while the game runs and are written when it closes, so ask the user to exit the
  game first. An empty `taint.log` with an old date means the log was not on. Read with adb only.
- ADB: when the tunnel 127.0.0.1:15555 refuses the connection, the phone may still be listed by
  `adb devices` through wireless debugging; `./deploy.sh <serial>` accepts that serial.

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
12. Fixed in PR 6: the utility buttons are a row on top of the ring by default, so they stay
    clear at any scale (the old column overlapped the outer ring at scale 1.5–1.8).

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
