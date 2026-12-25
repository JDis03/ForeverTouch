## 2026-12-25 17:30 — ForeverTouch
**Summary**: New branch claude/llavero-y-otros-pjs on top of claude/project-thread-1316nz (5390dba), no PR (user: "para el addon falta agregar y lo que tienen los otros pjs", with a picture of Bagnon's bag row). The bag window now holds the reagent bag and the keyring, each with its button in the row that hides and shows it; their slots are our own buttons from Blizzard's item button template, and Blizzard's small windows for them are kept out of sight. New ForeverTouch/Characters.lua: a portrait in the bag window's header lists the account's other characters; each shows its bags, keys, bank, worn gear and money as last seen, with the date. Two new rows in the editor's Bags tab. The bags' mock game moved to tests/game_bags.lua, shared by both tests.
**Verified**: ./init.sh OK (Lua 499/499, bags 206/206, characters 119/119, chat 152/152, files 100/100, deploy 10/10). 16 rules broken on purpose in a copy, all caught by the tests. Read Bagnon and BagBrother 12.1.20's keyring, owner and caching code and Blizzard's Forever 1.60.1 ContainerFrame, ItemButton, BankFrame and BagIndex code. Not tested in game.
**Completed**: none
---
## 2026-12-25 05:15 — ForeverTouch
**Summary**: The user's map does not open in combat and the game shows its addon error (user: "rrvisa y arregla", "No se abre"). In the game's source that is what the map button from before #16 does every time; #16's secure click goes through. Not known which build the report comes from. Fixed in new branch claude/project-thread-1316nz (no PR), made on #16's head and merged up through #17-#21, the spell lock and main, one commit each (list in HANDOFF.md); the PR branches do not have it yet, that waits for the user's word. The fix: a finger still for 0.3 s reaches the button as a right click only (MaliBridge), which the zone text button may drop, so the map and bags buttons now pass it on as a left click. New Report.lua and /ft report (informe): counts what each press of the map button in combat did, and keeps the last five things the game blocked with the stack, in ForeverTouchReport, because the game's refusal of a panel fires no event, is not in taint.log and prints once per session. The comment on secureClick names CheckProtectedFunctionsAllowed as the cause, with SetPassThroughButtons second.
**Verified**: ./init.sh OK on each of those commits; on this branch: Lua 497/497, bags 155/155, chat 152/152, files 99/99, deploy 10/10. The map checks also pass on Blizzard's own SecureTemplates, Minimap, WorldMap, QuestLogOwnerMixin and UIParentPanelManager files (WOW_SRC, forever 1.60.1.71619, not in the repo): the old button is refused both ways in combat, the new one opens and closes, small and maximized. 6 faults put in on purpose, each caught. Read ConsolePort 3.3.20's map handling (game binding TOGGLEWORLDMAP; its override of the pins' SetPassThroughButtons is for its own cursor, not copied). Not tested in game.
**Completed**: none
---
## 2026-12-25 01:48 — ForeverTouch
**Summary**: User reported the interface error appears in combat when opening the map. Found the likely cause in Blizzard's source: ShowUIPanel refuses calls from addon code in combat, which the old map button did. PR #16 already replaces that call; commented there. Waiting for the user to say whether the map opens in combat on the current build.
**Verified**: Read ShowUIPanel, CheckProtectedFunctionsAllowed and SECURE_ACTIONS.click in Gethe/wow-ui-source 1.60.1; main's button calls ToggleWorldMap() from our code, d22bc5a uses the secure click. Phone has 0.2.0-dev.202612250327. taint.log ends 12/24 23:15 with 0 blocked and was not written in the game opened at 00:59, so there is no log of the current error. No code changed, nothing tested in game.
**Completed**: none
---
## 2026-12-25 00:27 — ForeverTouch
**Summary**: Reviewed the spell lock (d22bc5a, branch claude/project-thread-8jvfp4 on top of #21, no PR opened yet): no blockers. Deployed it to the phone with #13-#21, #15 and main, unmerged, as 0.2.0-dev.202612250327. Waiting for the user's in-game test.
**Verified**: init.sh OK on d22bc5a (467+155+152+98+10 checks) and on a local merge with main and #15 d32c32e (adds test_deploy 13, test_package 11). Read the Core/Layout/Locale diff. Phone: 27 files, SHA-256 equal except the .toc version line; user settings backed up to ~/ForeverTouch-backup/ForeverTouch-Xjdx-20261225.lua. Not tested in game.
**Completed**: none
---
## 2026-12-25 00:26 — ForeverTouch
**Summary**: Checked for the 'Lock spells' PR: not opened yet. The user has been playing the #13-#21 build; its log up to 23:14 has no Lua errors and the bag window and chat settings were changed and saved. The game is still open, so taint.log is empty.
**Verified**: gh pr list: no PR above #21, all heads unchanged; phone General.log 12/24 22:30-23:14: 0 [E] lines, two UI closes logged (22:53, 23:14); SavedVariables 23:14 has bags (scale 1.1, moved) and chat (text 18, hold 10) changed; taint.log 0 bytes (opened 23:15, game running). Blocked actions in combat not checked yet.
**Completed**: none
---
## 2026-12-25 02:40 — ForeverTouch
**Summary**: New branch claude/project-thread-8jvfp4 on top of claude/chat-como-glass-forever (#21), with main merged in (user: "falta el bloqueo de los anillos y el atajo para poder mover como bartender", "hablo de los poderes"; spec in HANDOFF.md). "Lock spells" row in Options, on by default, decides LibActionButton's buttonlock in place of the game's lockActionBars. Holding the minimap button for a second, a right click on it or /ft spells unlocks the spells for a while: light blue edge on the 12 buttons, a chat line, and locked again by the same, the editor, /ft reset, /ft off or combat. One touch on the minimap button does one thing only, so a hold never opens the editor and a drag never unlocks. unlockedpreventdrag, which nothing set, is now set on each ring button. No PR opened: the review on #21 asks for the phone test first.
**Verified**: ./init.sh OK (Lua 467/467, bags 155/155, chat 152/152, files 98/98, deploy 10/10). 16 faults put in on purpose in a copy, one by one, all caught by the tests. Blizzard's SecureActionButton_OnClick (1.60.1) run outside the repo with the library's click code: locked taps cast as the game is set, unlocked ones on release, and on press without unlockedpreventdrag. Read Bartender4 c47c45d (ActionBar.lua:131-133, Options/Options.lua:44-56, Bartender4.lua:218-221; all rights reserved, nothing copied), SecureHandlers.lua Wrapped_Click/Wrapped_Drag, and MaliBridge's DirectTouchHold.kt, TouchGestureConfig.kt and GesturePrefs.kt. Not tested in game.
**Completed**: none
---
## 2026-12-24 23:21 — ForeverTouch
**Summary**: The user confirmed the lock is for the spells on the ring. Wrote the spec for the other agent in HANDOFF.md (Lock spells setting, hold the minimap button to unlock, auto-lock in combat) and updated its State section to the open PRs.
**Verified**: Read LibActionButton's OnDragStart, OnReceiveDrag and unlockedpreventdrag code and Core.lua's minimap button at 84c635d. Checked with git merge-tree whether the HANDOFF change conflicts with #21. No addon code changed; nothing tested in game.
**Completed**: none
---
## 2026-12-24 23:16 — ForeverTouch
**Summary**: The user asks for a lock on the rings and a shortcut to move, like Bartender4. Compared both addons: the missing part is Bartender's Button Lock with a touch shortcut instead of Shift. Asked the user to confirm which lock they mean.
**Verified**: Read Core.lua at 84c635d (updateButtonLock follows lockActionBars), LibActionButton OnDragStart (buttonlock, PICKUPACTION) and Bartender4 c47c45d Options.lua (Lock, Button Lock). lockActionBars is not in the phone's Config.wtf. No code changed; nothing tested in game.
**Completed**: none
---
## 2026-12-24 22:20 — ForeverTouch
**Summary**: Reviewed the six new stacked PRs #16-#21 (secure map and bags buttons, tooltips, one bag window, Bags tab, editor look, chat look) and found no blockers. Deployed everything with #13-#15 to the phone, unmerged, for one test.
**Verified**: Read the addon diffs of #16-#21; ./init.sh OK on all eight heads and on 84c635d + main + d32c32e (419, 155, 152, 98, 13, 11); test_chat 152/152 on Blizzard's 1.60.1 ScrollingMessageFrame code; key functions checked in the 1.60.1 source; the user's saved places unchanged through Normalize; 27 phone files match by sha256 except the .toc version. The game was open during the deploy. Not tested in game; not compared with Glass or Bagnon code.
**Completed**: none
---
## 2026-12-24 20:50 — ForeverTouch
**Summary**: New branch claude/chat-como-glass-forever on top of claude/ventana-bonita (#20) (user: "Como Glass Forever", "ps haz q no falle"). New ForeverTouch/Chat.lua dresses Blizzard's chat window with Glass Forever's look instead of replacing it: a fading dark band behind each message, slide and fade in, the window's own fading sooner (20 s), no window frame, a gold line under the chosen tab, a line in the channel's colour under the writing box, text 22, tabs and writing box 1.2. Finger: drag to read back, tap to bring back faded messages, round button to the newest. No hooks, filters, replaced functions or fields on Blizzard frames; an error of ours gives the game's look back. Fifth editor tab Chat with seven rows (tabs now 88 wide so five fit in 460), /ft chat. Core.lua only starts it, adds the tab and passes on the command, reset and /ft on/off. Drawing in /mnt/project-files/forevertouch/vista-previa-chat.png (not the game).
**Verified**: ./init.sh OK (Lua 419/419, bags 155/155, chat 152/152, files 98/98, deploy 10/10). The 152 chat checks also pass on Blizzard's own ScrollingMessageFrame.lua, CircularBuffer.lua and FontableFrameMixin.lua (forever 1.60.1, not in the repo). 17 rules broken on purpose, each makes the tests fail. Read Glass Forever 1.3.3's display code and changelog (not its whisper, options, bubbles, history and copy files in full) and Blizzard's FloatingChatFrame.lua/.xml, ChatFrameEditBox, ChatFrameOverrides.lua and GamepadSmartNavigation. Not tested in game.
**Completed**: none
---
## 2026-12-24 13:30 — ForeverTouch
**Summary**: New branch claude/ventana-bonita on top of claude/ajustes-ventana (#19) (user: "la interfaz mas bonita como consoleport de referencia"). The editor window now follows ConsolePort 3.3.20's settings windows, in our own code: dark panel with the game's tooltip frame (as the bag window), gold "ForeverTouch" title in Fancy22Font with the Mover hint beside it, a close square with the red X, tabs made of the character select bar's pieces (selected-middle and its gold line), the perks-divider line, a darker inside behind the rows, ConsolePort's mirrored perks-list-hover band on each row, grey square - + < > buttons (48), the value in a dark box, flat dark buttons with gold text, ConsolePort's gold on/off box (and a tap anywhere on an on/off row flips it), red text while a reset asks to confirm. No ConsolePort file added. Preview drawing in /mnt/project-files/forevertouch/vista-previa-ventana.png (a drawing, not the game).
**Verified**: ./init.sh OK (Lua 407/407, bags 155/155, files 97/97, deploy 10/10). Read ConsolePort_Config Widget/Settings/Settings.xml and Settings.lua (Bool, Number, Select), Widget/Button/Button.xml and Button.lua (CPSquareButtonTemplate, CPNavBarButton), Widget/Templates/Templates.xml, Compat.xml, Elements.lua, Scroll.xml, View/Config/Config.xml; ConsolePort/Widget/Popup/Popup.xml, XML/Templates/Templates.xml and .lua, Utils/Assets.lua; ConsolePort_Bar/View/Config/Config.xml and Config.lua. Every atlas drawn is used by Forever 1.60.1's own interface (wow-ui-source forever 1.60.1). Popup_Atlas.png (ConsolePort's copy of perks-list art) not taken: Blizzard art. Not seen in game.
**Completed**: none
---
## 2026-12-24 12:50 — ForeverTouch
**Summary**: New branch claude/ajustes-ventana on top of claude/bolsas-como-bagnon-t0m48f (#18) (user: "ve agregando los ajustes a la interface"). Went through every /ft command and saved setting: only the bag window's had no row in the editor. New fourth tab Bags/Bolsas (tabs 104 wide so four fit in 460): all bags in one window (Sí/No), window size (- +, 0.1, 0.8-2.0), columns (- +, 8-20), row of equipped bags (Sí/No), first size and place (two taps). Bags.lua: Slash split into Bags.SetOn and Bags.Reset; new Bags.SetScale, SetColumns, SetRow and Bags.Settings (what is on screen, else the saved values); the window's gear and bag-row buttons call Bags.OnChange, which Core sets to refresh the tab. Left out: hiding one bag (tap it in the bag window) and the window's place (drag the title).
**Verified**: ./init.sh OK (Lua 389/389, bags 155/155, files 97/97, deploy 10/10). Not tested in game.
**Completed**: none
---
## 2026-12-24 12:35 — ForeverTouch
**Summary**: New branch claude/bolsas-como-bagnon-t0m48f on top of claude/tooltips (#17): every bag in one window like Bagnon's (user: "los bags deven ser como bagnon"). New ForeverTouch/Bags.lua lays out Blizzard's combined bag window again after Blizzard does: dark panel, ten columns from the backpack on, header (bag menu, bag row with free slots, sort, search, sizes, close), title to drag, tinted special bags, money and followed currencies below, beside the ring until moved, never larger than the screen. Item buttons stay Blizzard's. /ft bags (bolsas) turns it off and on, /ft bags reset restores place and size. Core.lua only starts it and passes on the command, the reset and /ft on. The bags button from #16 needs no change.
**Verified**: ./init.sh OK (Lua 377/377, bags 141/141, files 97/97, deploy 10/10). test_bags.lua runs the window against a strict mock in the order of ContainerFrame_GenerateFrame and fails if addon code writes on a Blizzard frame, calls a Blizzard function that writes or hides the window; breaking those rules on purpose made it fail. Read Bagnon and BagBrother 12.1.20, Blizzard's Forever 1.60.1 ContainerFrame.lua/.xml and ConsolePort's bag handling. Not tested in game: look, touch, item use in combat, blocked actions, and whether turning the setting on from the addon leaves taint until the first /reload.
**Completed**: none
---
## 2026-12-24 13:20 — ForeverTouch
**Summary**: New branch claude/tooltips on top of claude/mapa-bolsas-seguro (#16), for HANDOFF's "Next, second" (user: "le falta el tooltip a cada boton"). Touching a ring button shows its spell or item through LibActionButton's SetTooltip (nothing for an empty slot); target, bags and map show their name. The tooltip is owned by ForeverTouchTipOwner (LAB's own tooltip stays disabled), placed beside the ring or menu row on the side away from the screen edge, and hides after 3 s (a new touch restarts it), on OnLeave, when combat starts (unless "always") and while the editor is open. Blizzard's game menu tooltip hides after the same time. New Opciones row "Textos de ayuda": off / out of combat (default) / always, saved as db.tooltips. Only tooltips ForeverTouch owns are ever hidden.
**Verified**: ./init.sh OK (Lua 375/375, files 96/96, deploy 10/10). Read the bundled LibActionButton-1.0 (OnEnter 1227-1245, OnLeave 1247-1256, UpdateTooltip 2365-2376, events 1527-1530 and 1603-1623) to keep it from taking the tooltip back. Tests: show/hide after time, restart, empty slot, leave, other owner left alone, target/bags/map, combat in each mode, editor, game menu tooltip, the row, Normalize. Not tested in game.
**Completed**: none
---
## 2026-12-24 12:40 — ForeverTouch
**Summary**: New branch claude/mapa-bolsas-seguro on top of claude/idiomas (#14), for HANDOFF's "Next, first" (suspected cause of the addon interface error). ForeverTouchMap and ForeverTouchBags are now SecureActionButtonTemplate buttons with type "click": the map clicks MinimapCluster.ZoneTextButton (its OnClick only calls ToggleWorldMap), the bags click MainMenuBarBackpackButton (ToggleBag(0)). Addon code no longer opens the world map, whose pins call the protected SetPassThroughButtons. If a Blizzard button is missing, the old call runs out of combat only. The row is protected now, so placeUtility() in resetAll waits for the end of combat. Also: the Restablecer todo row warns in chat that places are erased; option steps go from the current value (1.25 + 0.1 = 1.35) and show two decimals when needed; test comment about the user's client fixed.
**Verified**: ./init.sh OK (Lua 348/348, files 96/96, deploy 10/10). Read Gethe/wow-ui-source forever 1.60.1 (71619): Blizzard_MapCanvas.lua AcquirePin, MapCanvas_DataProviderBase.lua:288-300, SimpleScriptRegionAPIDocumentation.lua:665-667, Mainline/Minimap.xml:24 (ZoneTextButton on MinimapCluster), Minimap.lua:110-112, SecureTemplates.lua:557-564 and 802-826, MainMenuBarBagButtons.lua:69-83 and the backpack template. ConsolePort Bindings.lua:135-138. Not reproduced in game; combined bags default on Forever not checked.
**Completed**: none
---
## 2026-12-23 10:30 — ForeverTouch
**Summary**: New branch claude/idiomas on top of claude/editor-opciones (PR #13): ForeverTouch's texts follow the client's language. Locale.lua (loaded before Core.lua) has English (base) and Spanish (esES, also esMX); Locale.For(GetLocale()) falls back to English and then to the key. Every chat line, help line, key binding name, editor label and option row in Core.lua now comes from it. README lists the English command names.
**Verified**: ./init.sh OK (Lua 342/342, files 96/96, deploy 10/10). Tests: both languages hold every text with the same format slots, help lines in both, esMX gets Spanish, other clients English, fallback to English then key, Core.lua uses only known keys and has no literal say()/SetText() text, binding names follow the client. Read ConsolePort/Utils/Locale.lua and Locale/esES.lua, enUS.lua (TOC line 28 uses Locale\[TextLocale].lua); GetLocale is a global in Forever (Blizzard_CharacterCreate Camelot:1029). The mock runs Core in esES; an English client was not run through Core. Not tested in game.
**Completed**: none
---
## 2026-12-23 09:55 — ForeverTouch
**Summary**: New branch claude/editor-opciones (PR 2 of the editor, user: "vamos con la interfaz y las mejoras"): the editor window gets Mover, Opciones and Avanzado tabs. Opciones: size (- +, 0.1 steps), camera stick (< > girar/orbitar/no), camera speed (- +), minimap button (Sí/No). Avanzado: round buttons (Sí/No, needs /reload), proc glow test (Sí/No), factory settings and turning the addon off (second tap confirms). /ft and the rows share setters (Options.*) and stay in step; /ft opciones opens the Opciones tab. Movers and handles only show on Mover; switching tab mid-drag puts that move back. Leftovers from PR #12 review: the menu row's tab picks its side again after Deshacer/Restablecer/escala (applyLayout), and its "Menú" label is drawn on the tab. Per-button size not included (separate PR).
**Verified**: ./init.sh OK (Lua 331/331, files 95/95, deploy 10/10). Read ConsolePort_Config Widget/Settings/Settings.lua (Bool 253-307, Number 311-449, Select 844+) and View/Settings/Panel.lua for the row model; combat handling there only in Mover.lua:225-229 and ActionPlacer.lua:486. Not tested in game.
**Completed**: none
---
## 2026-12-24 09:02 — ForeverTouch
**Summary**: Investigated the user's 'interface error by an addon'. ForeverTouch was the only addon loaded. The logs do not hold the error; the source points to our map button opening the map from addon code in combat. Wrote the suspected cause and a fix in HANDOFF.md. Nothing merged.
**Verified**: Phone logs of 12/23 21:20-23:20: General.log has 0 [E] lines but stops at 22:54; taint.log 22:59-23:20 has 0 blocked actions, only reads of BINDING_NAME globals; other addons' SavedVariables unchanged since 12/20. Forever 1.60.1 source: SetPassThroughButtons IsProtectedFunction, called for every pin; ZoneTextButton OnClick. The cause is not reproduced. User settings backed up.
**Completed**: none
---
## 2026-12-23 22:34 — ForeverTouch
**Summary**: The user has been playing with the #13-#15 build and asks for a tooltip on every button. Found the cause (LibActionButton tooltips disabled on purpose for touch) and wrote the spec in HANDOFF.md for the other agent. Nothing merged.
**Verified**: Read Core.lua at 9559ae1 (LAB_CONFIG.tooltip = disabled; no tooltip code for target, bags, map) and LibActionButton OnEnter/UpdateTooltip. Phone still has 0.2.0-dev.202612231031; its General.log is empty (0 bytes, 21:20), so this session's errors could not be checked.
**Completed**: none
---
## 2026-12-23 10:20 — ForeverTouch
**Summary**: The user plays in English and wants the addon in English, so PR #14 needs no language setting. Noted on the PR and in HANDOFF.md. Still waiting for the phone test of #13, #14 and #15.
**Verified**: User statement; Config.wtf textLocale enUS read earlier today. No code changed, nothing merged, no new in-game test.
**Completed**: none
---
## 2026-12-23 10:20 — ForeverTouch
**Summary**: Reviewed PRs #13, #14 and #15 and posted the reviews. Found that the user's client is English, so PR #14 turns the addon's texts English for them. Nothing merged; waiting for the user's test and language choice.
**Verified**: Read the three diffs; ./init.sh OK with the three merged locally (342/342, 96/96, 13/13, 11/11); phone files match that merge by sha256 except the .toc's dev version; Config.wtf textLocale enUS; phone log 09:24-09:28: 0 [E] lines, clean exit, SavedVariables unchanged in content; PR #15 check job passed on GitHub. User settings copied to ~/ForeverTouch-backup. What the user tested in game is unknown.
**Completed**: none
---
## 2026-12-23 08:44 — ForeverTouch
**Summary**: Reviewed PRs #13, #14 and #15 and recorded the state: all open, test copy with the three on the main phone, waiting for the user's in-game test. No addon code changed.
**Verified**: init.sh OK with the three merged in a scratch worktree (Lua 342/342, files 96/96, deploy 13/13, package 11/11); the phone's Core.lua and Locale.lua match PR #14 by md5; the zip built by package.py passes Nexus's updater test and the launcher's installer under Wine. Not tested in game; the publishing step has never run.
**Completed**: none
---
## 2026-12-23 00:41 — ForeverTouch
**Summary**: Merged PR #11 and PR #12 into main at the user's request (3091525, d87fcce), keeping both sides of progress.md. Updated HANDOFF.md and feature_list.json; no open PRs left.
**Verified**: ./init.sh OK after each merge (239/239, then 294/294, files 95/95, deploy 10/10); ForeverTouch/ on main is identical by sha256 to the build the user tested, and the 24 phone files match main; GitHub shows #11 and #12 as MERGED. Not confirmed: the #11 menu error over several /reloads.
**Completed**: none
---
## 2026-12-23 02:55 — ForeverTouch
**Summary**: Third PR #12 review (e07c704): the three utility handles covered the whole menu row, so the row's mover could not be grabbed. The row's mover now has a labelled tab just outside the grab circles (above the row, or below it when the row is near the top of the screen), level 60, which moves all three buttons together with undo.
**Verified**: ./init.sh OK (Lua 293/293, files 95/95, deploy 10/10). New tests: tab shown, above the handles, clear of their overhang; dragging it moves the row and saves its anchor while the buttons keep their places; undo; tab below at the top of the screen. Mock gained SetHeight/GetTop. Not tested in game.
**Completed**: none
---
## 2026-12-23 00:31 — ForeverTouch
**Summary**: The user tested PR #11 + #12 on the phone and says it works well. Logs of that session are clean and the new places were saved. Waiting for 'fusiona' to merge #11, then #12.
**Verified**: User report; phone General.log 23:56-00:16: 0 [E] lines, clean logout; SavedVariables written 00:16 with 13 ring buttons, 3 utilityButtons and the row's new anchor; phone files still match 7b8c6c2 + a682929 by sha256. taint.log is from 12/22 14:26 (taintLog off), so blocked actions were not checked.
**Completed**: none
---
## 2026-12-23 00:12 — ForeverTouch
**Summary**: Removed the editor's "Guardar" reload button at the user's request ("Sí, quítalo"): like Bartender4 (Bar.lua:95-107,310-312, AceDB + LibWindow into Bartender4DB), moves are stored in ForeverTouchDB at once and the game writes it on logout, exit through its menu or /reload; Forever 1.60.1 has no API to write saved variables earlier (AddOnsDocumentation: SaveAddOns is the addon list only). "Listo" closes and says when the places are written and that closing from the launcher loses them. Window back to 360 wide with three buttons.
**Verified**: ./init.sh OK (Lua 288/288, files 95/95, deploy 10/10). Read Bartender4 HEAD (Nevcairiel/Bartender4) Bar.lua, Bartender4.lua:38, Bartender4.toc:20. Not tested in game.
**Completed**: none
---
## 2026-12-22 23:58 — ForeverTouch
**Summary**: Second PR #12 review (a8cca6c) plus the user's phone test: edits were lost because the game was closed from the launcher (SavedVariables written only on logout/exit/reload). Added "Guardar" to the editor (closes it and reloads, out of combat); "Listo" now says the places are kept only after Guardar, /reload or leaving through the game menu. Bags, map and game menu now move one by one with their own handles, saved in db.utilityButtons (Normalize keeps bags/map/menu only), with Deshacer and Restablecer; the menu handle moves the slot and Blizzard's button follows. Editor window widened to 450 for four buttons.
**Verified**: ./init.sh OK (Lua 290/290, files 95/95, deploy 10/10). New tests: map moves alone, bags and menu stay; menu slot moves and MainMenuMicroButton stays on it; undo and reset; Normalize of utilityButtons; 11 saved ring buttons and utility TOPLEFT 32,-48 survive; Guardar reloads, not in combat; Listo message. Not tested in game.
**Completed**: none
---
## 2026-12-22 23:47 — ForeverTouch
**Summary**: Fourth review of PR #12 (a682929): the menu row now has a tab outside the grab circles, so it can be moved as a group. No blockers left, two minor notes posted. Deployed #11 + #12 to the phone, unmerged.
**Verified**: Read the diff e07c704..a682929; ./init.sh OK on a682929 (293/293) and on 7b8c6c2 + a682929 merged locally (294/294, 95/95, 10/10); 24 phone files match by sha256. Not tested in game.
**Completed**: none
---
## 2026-12-22 23:42 — ForeverTouch
**Summary**: Third review of PR #12 (e07c704): bags, map and game menu move one by one, no Guardar button (user's choice). One fix requested: the row's group mover is fully covered by the new handles. Deployed #11 + #12 to the phone, unmerged.
**Verified**: ./init.sh OK on e07c704 (288/288) and on 7b8c6c2 + e07c704 merged locally (289/289, 95/95, 10/10); read the full diff; computed handle coverage of the row (no uncovered point); 1.60.1 source: MainMenuBarMicroButton has no secure template; 24 phone files match by sha256. Phone log of the 22:52-23:36 session (previous build): 0 [E] lines, clean logout, SavedVariables written 23:35 with 13 moved buttons. New build not tested in game.
**Completed**: none
---
## 2026-12-22 21:35 — ForeverTouch
**Summary**: Addressed the PR #12 review (d555364): a drag in overlapping grab circles now moves the button whose centre is nearest the finger (fix 1); the group mover's OnDragStop returns unless its own move is still in progress, so no protected StopMovingOrSizing after the combat close (fix 2); the editor refuses to open while the addon is off and /ft off closes it (3); /ft escala resizes the grab circles while the editor is open (4). Point 5 (a moved button can leave the screen after moving/scaling the ring) not changed; Restablecer recovers it.
**Verified**: ./init.sh OK (Lua 278/278, files 95/95, deploy 10/10). Mock now gives ring buttons a real GetCenter and counts StartMoving/StopMovingOrSizing in combat as protected; new tests: overlap drag goes to button 4 not 3, late OnDragStop in combat makes no protected call and saves nothing, no editor while off, handles follow /ft escala. Not tested in game.
**Completed**: none
---
## 2026-12-22 20:55 — ForeverTouch
**Summary**: Investigated 'edits are not saved': the save works (11 moved buttons written at 20:32), but the next session was closed from the launcher, so WoW never wrote its settings. Reviewed the PR #12 fixes, requested a save button and individual bags/map/menu buttons, and deployed the updated PR #11 + #12 to the phone.
**Verified**: adb read-only: SavedVariables of Xjdx written 20:32 with 11 buttons, not after; General.log without shutdown lines; usagestats shows SessionActivity left for the launcher at 20:50. Loaded the real saved file in the mock with d555364: 12 buttons and the row at the saved places. ./init.sh OK on f84de53 + a8cca6c (279/279, 95/95, 10/10); 24 phone files match by sha256. Not tested in game.
**Completed**: none
---
## 2026-12-22 19:20 — ForeverTouch
**Summary**: Added ForeverTouch's own round minimap button to PR #12 (user: "ps obvio debe tener su propio boton"): 36 px button on the minimap's edge with the gold ring icon and Blizzard's round tracking border; a tap opens/closes the editor, a drag moves it around the edge and saves the angle (db.minimap, rounded, survives /reload), /ft minimapa hides/shows it. Own code instead of LibDBIcon because its licence could not be confirmed. The AddOn compartment entry and /ft mover are kept.
**Verified**: ./init.sh OK (Lua 269/269, files 95/95, deploy 10/10); new tests cover position at the default angle, tap open/close, drag to 90 degrees, /ft minimapa, Normalize of minimap settings. Border placement follows GroupLootFrame.xml:85-97. grep found no minimap code elsewhere in ForeverTouch. Not tested in game; look of the border unverified.
**Completed**: none
---
## 2026-12-22 18:50 — ForeverTouch
**Summary**: New branch claude/editor-posiciones (PR 1 of the editor the user asked for, "como console port"): a ForeverTouch window (Deshacer, Restablecer, Listo) opened from Blizzard's AddOn button by the minimap (.toc AddonCompartmentFunc + IconTexture) or /ft mover; every ring button and the target button can be dragged by touch through a grab circle 1.4x the button, plus the ring, menu row and toolbar movers; moves snap to an 8 px grid and are saved per slot (db.buttons, from the main button centre); Deshacer takes moves back one by one; combat closes the editor and puts back only the move in progress. Bags are left to Bagnon (user's choice).
**Verified**: ./init.sh OK (Lua 260/260, files 95/95, deploy 10/10); read Blizzard_Minimap Mainline/AddonCompartment.lua (all), Camelot/AddonCompartment.xml, Blizzard_SharedXML toc :193 (UIPanelButtonTemplate is a Family template, Mainline/SharedUIPanelTemplates.xml:315), ConsolePort Mover.lua and Config.lua for the editor's behaviour (no code copied). Not tested in game.
---
## 2026-12-22 18:22 — ForeverTouch
**Summary**: Reviewed PR #11 (no blockers) and PR #12 (editor window: two fixes suggested before merge, overlapping grab areas and a possible protected call in combat). Deployed both combined to the phone, unmerged, for one phone test.
**Verified**: ./init.sh OK on 4ad5d6f (239/239), d555364 (269/269) and a local merge of both (270/270); read both diffs; checked Forever 1.60.1 source (StopMovingOrSizing IsProtectedFunction, Camelot/Mainline AddonCompartment.lua, MicroMenuContainer.lua); simulated wrong grabs for the default layout (up to 23%); sha256 of all 24 files on the phone match the local merge. Reviews posted on both PRs. Not tested in game.
**Completed**: none
---
## 2026-12-22 17:55 — ForeverTouch
**Summary**: New branch claude/menu-antes-de-botones: Blizzard's micro menu is moved into the hidden frame (parent first, then Hide) before its buttons are taken, so the OnHide of each button taken no longer lays out a half-emptied menu (the one Lua error left in the 12/22 phone log, MicroMenuContainer.lua:137). The purge comment now credits the technique to foxlit / Bartender4 Util:PurgeKey, with ConsolePort as where we read it.
**Verified**: ./init.sh OK (Lua 239/239, files 93/93, deploy 10/10); the new test fails when the menu is not hidden first; read MainMenuBarMicroButtons.lua:505-509 (OnHide -> MicroMenuContainer:Layout), MicroMenuContainer.lua:41-55 and 112-137, ConsolePort_Bar/Model/Utils.lua:21-24 (HideBlizzard before OnEnvLoaded). Not tested in game.
---
## 2026-12-22 14:33 — ForeverTouch
**Summary**: Updated HANDOFF.md for the next agent: current state after merging PR #9 and #10, the 12/22 phone test, how to read the phone logs, and the next task (MicroMenuContainer.lua:137 error, cause and suggested fix).
**Verified**: ./init.sh OK on main; git fetch showed main equal to origin/main before this change and no open PRs; local branch pr4 is already in main. Documentation only, no addon code changed.
**Completed**: none
---
## 2026-12-22 14:30 — ForeverTouch
**Summary**: Merged PR #9 (f6234a3) and PR #10 (02304d3) into main at the user's request, resolving progress.md conflicts by keeping both sides' entries. The phone already runs the same files as main. Next: follow-up PR for the MicroMenuContainer.lua:137 error, then F2.
**Verified**: ./init.sh OK on main after both merges (Lua 238/238, files 93/93, deploy 10/10); main differs from the phone-tested head 850edf0 only in progress.md; sha256 of all 24 addon files on the phone identical to main (no deploy needed). User reported the build works; look items and gear tooltip not confirmed one by one.
**Completed**: none
---
## 2026-12-22 14:27 — ForeverTouch
**Summary**: Phone test of PR #10 (includes #9) passed: the SetCooldown/Edit Mode taint errors are gone and nothing was blocked with taintLog on. One unrelated MicroMenuContainer.lua:137 error after /reload, cause posted on PR #10 for a follow-up. #9 and #10 wait for the user's 'fusiona'; #9 conflicts with main only in progress.md.
**Verified**: adb pull (read-only) of Logs after game exit 12/22 14:26: General.log 1 [E] line, taint.log 128 lines with 8 entries, all BINDING_NAME reads, 0 blocked; earlier 14:05-14:12 session 0 errors; phone Core.lua sha256 6d4ae59027ff = PR #10 head; read Forever 1.60.1 MicroMenuContainer.lua and MainMenuBarMicroButtons.lua; merge-tree of #9 vs main: only progress.md conflicts; ./init.sh OK on main. User reported it works; gear tooltip and looks not confirmed in detail. No code changed.
**Completed**: none
---
## 2026-12-19 11:45 — ForeverTouch
**Summary**: New branch claude/barras-como-consoleport (stacked on PR #9): Blizzard's bars hidden as ConsolePort 3.3.20 does on Forever, to stop the taint the phone's taint.log and General.log blamed on ForeverTouch (SetCooldown secret values, Edit Mode errors, blocked ClearTarget). Frame type methods instead of Edit Mode's Hide override, isShownExternal purged, statehidden without handler, buttons out of Blizzard's dispatchers, only StatusTrackingBarManager hidden, gamepad bar hidden in place, Show hooks removed except the gamepad bar's.
**Verified**: ./init.sh OK (Lua 238/238, files 93/93, deploy 10/10); read ConsolePort_Bar/Controller/Blizzard/Mainline.lua (all 164 lines), Model/Utils.lua:1-45, ConsolePort/Utils/Utils.lua:255-266; Blizzard ActionButton.lua:211-375 and 534-560, ActionBar.lua:280 and 326-336, StatusTrackingManager.lua:222-228, StatusTrackingBar.xml:35-49, GamepadActionBars MainActionBarFrame.lua:187-193. Each new test fails when its fix is taken out. Not tested in game; the cooldown errors' exact line still needs /console taintLog 2.
**Completed**: none
---
## 2026-12-19 10:50 — ForeverTouch
**Summary**: PR #9 review fix: the shadow is sized in the parent's units (button width × its scale), so the scaled ring buttons (88 and 58 px drawn from a 45 px template) get ConsolePort's full shadow instead of one hidden under them. Comments corrected: the micro button hooks are a safety net (not globals in 1.60.1), and take() leaves any disabled bag slot hidden.
**Verified**: ./init.sh OK (Lua 230/230, files 93/93, deploy 10/10); the test now compares with width × scale and fails on the old code (ForeverTouchButton1 and 7); buildActions sets the scale before trySkin (Core.lua:518-525). Not tested in game.
**Completed**: none
---
## 2026-12-19 08:41 — ForeverTouch
**Summary**: Reviewed PR #10 (stacked on #9): hides Blizzard bars the ConsolePort-on-Forever way to stop the taint errors. No blockers; noted residual OnHide taint to watch and that purge/hide code closely follows ConsolePort (suggest crediting foxlit/Bartender4). Deployed #10 head (includes #9) to the phone unmerged.
**Verified**: ./init.sh OK on pull/10/head 850edf0 in a temp worktree (Lua 238/238, files 93/93, deploy 10/10); read diff vs #9 head; compared with ConsolePort aafe828 Mainline.lua and CPAPI.Purge; Forever 1.60.1 source: SetAttributeNoHandler documented, MainStatusTrackingBarContainer is child of StatusTrackingBarManager (StatusTrackingBar.xml:35-41), RangeCheck UnregisterFrame writes; GetFrameMetatable/issecurevariable not in generated docs (guarded). Review posted (issuecomment-7866348575). deploy.sh pushed 24 files; phone Core.lua sha256 matches PR head. Not tested in game.
**Completed**: none
