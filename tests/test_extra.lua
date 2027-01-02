-- Offline tests for the buttons around the ring and for what the ring shows while Shift or Alt is held
-- (run by ./init.sh: lua5.1 tests/test_extra.lua ForeverTouch).
-- Core.lua and Extra.lua run together in the mock game of tests/test_forever_touch.lua (its MOCK part),
-- with the game's restricted code from tests/secure_game.lua, so opening a ring, using a spell and holding
-- a key go through the same snippets as in combat. WOW_SRC=<exported interface source>/Interface/AddOns
-- runs them on Blizzard's own restricted code (not in this repository).
local ROOT = (arg and arg[1]) or "ForeverTouch"
local HERE = arg[0]:match("^(.*)/[^/]*$") or "."
local passed, failed = 0, 0
local function check(cond, name)
	if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function read(path)
	local f = assert(io.open(path))
	local text = f:read("*a")
	f:close()
	return text
end
local function load(file, ns) return assert(loadfile(ROOT .. "/" .. file))("ForeverTouch", ns) end

local ns = {}
for _, file in ipairs({ "Layout.lua", "Locale.lua", "Extra.lua" }) do load(file, ns) end
local L, Loc, X = ns.Layout, ns.Locale, ns.Extra
local T = Loc.esES

-- Settings -----------------------------------------------------------------------
do
	local d = L.Normalize(nil)
	check(d.extra.on and d.extra.view == 6 and d.extra.size == 1 and d.extra.shift == X.BAR2 and d.extra.alt == X.BAR3
		and d.extra.both == X.FREE and next(d.extraButtons) == nil, "first settings: 6 in view, Shift bar 2, Alt bar 3, both 12 more")
	check(d.extra ~= L.DEFAULTS.extra and d.extraButtons ~= L.DEFAULTS.extraButtons, "defaults are copied, not shared")
	check(L.Normalize({ version = 2, scale = 1.4 }).extra.view == 6, "settings saved before this version get them")
	local n = L.Normalize({ extra = { on = false, view = 40, size = 0 / 0, shift = 3, alt = 0, both = "x" },
		extraButtons = { [1] = { x = 8, y = -16 }, open1 = { x = 9999, y = 0 }, [13] = { x = 1, y = 1 }, [2] = { x = 0 / 0, y = 1 }, target = { x = 1, y = 1 } } })
	check(n.extra.on == false and n.extra.view == 12 and n.extra.size == 1 and n.extra.shift == X.BAR2 and n.extra.alt == 0
		and n.extra.both == X.FREE, "the saved choice is kept; values out of range or broken fall back")
	check(L.Normalize({ extra = { view = -3 } }).extra.view == 0 and L.Normalize({ extra = { view = 7.9 } }).extra.view == 7
		and L.Normalize({ extra = "x" }).extra.view == 6, "how many in view is a whole number from 0 to 12")
	local b = n.extraButtons
	check(b[1].x == 8 and b[1].y == -16 and b.open1.x == 2000 and b[13] == nil and b[2] == nil and b.target == nil,
		"places of moved buttons kept and clamped; unknown and broken ones dropped")
	check(select(1, L.ParseSlash("extra 8")) == "extra" and select(2, L.ParseSlash("extra 8")) == "8"
		and L.ParseSlash("Más") == "extra" and L.ParseSlash("botones") == "extra", "/ft extra, in Spanish too")
end

-- Places: nothing covers anything, at any number in view -------------------------------
do
	local function apart(a, b, gap) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) >= (a.size + b.size) / 2 + gap end
	local ring = {}
	for _, p in ipairs(L.Arc()) do ring[#ring + 1] = { x = p.x, y = p.y, size = p.size } end
	local tx, ty = L.TargetOffset()
	ring[#ring + 1] = { x = tx, y = ty, size = L.SMALL_SIZE }
	-- Bags, map and menu above the ring: from the frame's right edge, UTILITY_GAP over its top.
	local _, _, right, top = L.ArcBounds()
	for i = 0, 2 do
		ring[#ring + 1] = { x = right - L.UTILITY_SIZE / 2 - i * (L.UTILITY_SIZE + L.UTILITY_GAP), y = top + L.UTILITY_GAP + L.UTILITY_SIZE / 2, size = L.UTILITY_SIZE }
	end
	local clear, every, inside, ringsClear, onScreen = true, true, true, true, true
	for view = 0, 12 do
		local all = { unpack(ring) }
		for i = 1, view do
			local x, y = X.Offset({}, i, view)
			all[#all + 1] = { x = x, y = y, size = L.SMALL_SIZE }
		end
		for k = 1, X.TwoRings(view) and 2 or 1 do
			local x, y = X.Offset({}, "open" .. k, view)
			all[#all + 1] = { x = x, y = y, size = X.OpenerSize(view, k) }
		end
		for i = #ring + 1, #all do
			for j = 1, i - 1 do clear = clear and apart(all[i], all[j], 3.5) end
			-- The user's screen: 1447 x 668 units, the main button's centre at 1118, 104.
			local px, py, half = 1118 + all[i].x, 104 + all[i].y, all[i].size / 2
			inside = inside and px - half > 0 and py - half >= 60 and px + half < 1447 and py + half < 668
		end
		-- Each of the 24 slots is in view or in one ring that opens, never in both and never lost.
		local spots, radius = X.Rings(view)
		local seen = {}
		for i = 1, 24 do
			local out = i <= view
			every = every and (spots[i] == nil) == out
			if not out then every = every and (spots[i].ring == 1 or (spots[i].ring == 2 and X.TwoRings(view))) end
			seen[X.Slot(i)] = true
		end
		for slot = 49, 72 do every = every and seen[slot] == true end
		for i = 1, 24 do
			if spots[i] then
				local a = { x = spots[i].x, y = spots[i].y, size = L.SMALL_SIZE }
				ringsClear = ringsClear and apart(a, { x = 0, y = 0, size = X.CLOSE_SIZE }, 3.5)
				ringsClear = ringsClear and math.sqrt(a.x ^ 2 + a.y ^ 2) <= radius + 1e-6
				for j = i + 1, 24 do
					if spots[j] and spots[j].ring == spots[i].ring then
						ringsClear = ringsClear and apart(a, { x = spots[j].x, y = spots[j].y, size = L.SMALL_SIZE }, 3.5)
					end
				end
				local ox, oy = X.Offset({}, "open" .. spots[i].ring, view)
				local px, py = 1118 + ox + a.x, 104 + oy + a.y
				onScreen = onScreen and py - 29 >= 0 and px + 29 <= 1447
			end
		end
	end
	check(clear, "0 to 12 in view: no button covers another, the target button or the bags row")
	check(inside, "and all are on the user's screen, above the experience bar and its row")
	check(every, "0 to 12 in view: each slot of bars 2 and 3 is in view or in one ring that opens")
	check(ringsClear, "in a ring that opens no button covers another or the cross in the middle")
	check(onScreen, "and it fits on the user's screen")
	check(X.TwoRings(0) and X.TwoRings(5) and not X.TwoRings(6) and not X.TwoRings(12), "two rings up to 5 in view, one from 6")
	local x, y = X.Offset({ [3] = { x = 5, y = 6 } }, 3, 6)
	check(x == 5 and y == 6, "a button the player moved stays where they put it")
end

-- What the ring shows while a key is held, as the game reads it --------------------------
do
	local held = { shift = 6, alt = 5, both = 2 }
	local driver = L.PageDriver({}, held)
	local function at(text) return driver:find(text, 1, true) or error("not in the driver: " .. text) end
	check(at("[overridebar]") < at("[mod:shift,mod:alt] 2") and at("[vehicleui][possessbar]") < at("[mod:shift,mod:alt] 2")
		and at("[bonusbar:5]") < at("[mod:shift,mod:alt] 2"), "a vehicle's or special bar comes before a held key")
	check(at("[mod:shift,mod:alt] 2") < at("[mod:shift] 6") and at("[mod:shift] 6") < at("[mod:alt] 5")
		and at("[mod:alt] 5") < at("[bar:2] 2") and at("[bar:2] 2") < at("[bonusbar:1] 7"), "both keys first, then Shift, then Alt, then pages, forms and stealth")
	local none = L.PageDriver({}, { shift = 0, alt = 0, both = 0 })
	check(not none:find("mod:", 1, true) and none == L.PageDriver({}) and not L.PageDriver({}, { shift = 0, alt = 5, both = 0 }):find("[mod:shift] ", 1, true),
		"a key set to 'no change' is not in the driver")
	-- Keys ForeverTouch uses while Shift or Alt stays down.
	local mine = { ["SHIFT-UP"] = "PREVIOUSACTIONPAGE", ["SHIFT-DOWN"] = "NEXTACTIONPAGE", ["SHIFT-MOUSEWHEELUP"] = "PREVIOUSACTIONPAGE",
		MOUSEWHEELUP = "CAMERAZOOMIN", UP = "MOVEFORWARD", ["SHIFT-F"] = "FOCUSTARGET", ["ALT-F"] = "SPELL Vanish" }
	local own = function(key) return mine[key] or "" end
	local plain = L.CameraBindings("turn")
	plain.F = "INTERACTTARGET"
	local b = L.HeldBindings(held, plain, own)
	check(b["SHIFT-UP"] == "FOREVERTOUCH_CAMERA_UP" and b["SHIFT-DOWN"] == "FOREVERTOUCH_CAMERA_DOWN" and b["SHIFT-MOUSEWHEELUP"] == "CAMERAZOOMIN",
		"with Shift down the camera and the zoom keep working instead of switching the action bar's page")
	check(b["SHIFT-F"] == "INTERACTTARGET" and b["ALT-F"] == nil, "the hand too, unless the player put a spell on that combination")
	check(b["SHIFT-LEFT"] == nil and b["ALT-UP"] == nil and b["ALT-SHIFT-UP"] == nil, "a combination with no binding needs none: the game uses the plain key")
	check(L.HeldBindings(held, L.CameraBindings("off"), own)["SHIFT-UP"] == "MOVEFORWARD", "with the camera stick off, the arrow does what it does without Shift")
	check(next(L.HeldBindings({ shift = 0, alt = 0, both = 0 }, plain, own)) == nil and next(L.HeldBindings(nil, plain, own)) == nil
		and L.HeldBindings({ shift = 0, alt = 5, both = 0 }, plain, own)["SHIFT-UP"] == nil, "nothing is touched for a key that changes nothing")
end

-- Texts --------------------------------------------------------------------------
do
	local src = read(ROOT .. "/Extra.lua")
	local unknown = {}
	for key in src:gmatch("[^%w_]L%.([%u_]+)") do if not (Loc.enUS[key] and Loc.esES[key]) then unknown[#unknown + 1] = key end end
	check(#unknown == 0 and src:find("L.EXTRA_VIEW", 1, true), "Extra.lua only uses texts Locale.lua has (" .. table.concat(unknown, " ") .. ")")
	local code = src:gsub("%-%-[^\n]*", "")
	check(not code:find('say%("') and not code:find('SetText%("'), "and writes none itself")
	check(not code:find("PickupAction", 1, true) and not code:find("PlaceAction", 1, true), "ForeverTouch never moves what is on the bars")
end

-- The game -----------------------------------------------------------------------
local part = assert(read(HERE .. "/test_forever_touch.lua"):match("%-%- MOCK BEGIN\n(.-)%-%- MOCK END"), "MOCK part not found")
local mock = assert(loadstring("local ROOT, load, check, near, L, Loc = ...\n" .. part .. [[
	return { env = env, impl = impl, KINDS = KINDS, frames = frames, calls = calls, labButtons = labButtons, tooltip = tooltip,
		cursor = cursor, combat = function(on) inCombat = on end }]], "=mock"))(ROOT, load, check, near, L, Loc)
local env, calls = mock.env, mock.calls
local G = dofile(HERE .. "/secure_game.lua").new(mock, ROOT, os.getenv("WOW_SRC"))
local visible, press = G.visible, G.press

local game = { Layout = L, Locale = Loc }
local function stub(values)
	return setmetatable(values, { __index = function() return function() end end })
end
game.Bags = stub({ Settings = function() return true, 1.3, 10, false, true, true end })
game.Chat = stub({ Settings = function() return { on = true, text = 14, hold = 60, back = 0.5, slide = true, drag = true, scale = 1 } end,
	IsOn = function() return true end })
game.Report = stub({})
env.GetLocale = function() return "esES" end
for _, file in ipairs({ "Extra.lua", "Core.lua" }) do
	local chunk = assert(loadfile(ROOT .. "/" .. file))
	setfenv(chunk, env)
	chunk("ForeverTouch", game)
end
X = game.Extra
ns.Extra = X -- Layout.Normalize asks this one

-- Bar 1: five spells. Bar 2: 61-70 filled, 71 and 72 empty. Bar 3: 49-53 filled. Page 2: one.
for slot = 1, 5 do G.slots[slot] = "spell" end
for slot = 61, 70 do G.slots[slot] = "spell" end
for slot = 49, 53 do G.slots[slot] = "item" end
G.slots[13] = "spell"
for slot = 73, 76 do G.slots[slot] = "stealth" end
calls.own["SHIFT-UP"], calls.own["SHIFT-MOUSEWHEELUP"], calls.own.MOUSEWHEELUP = "PREVIOUSACTIONPAGE", "PREVIOUSACTIONPAGE", "CAMERAZOOMIN"

local FT = env.ForeverTouchFrame
local function fire(event, a1)
	FT._scripts.OnEvent(FT, event, a1)
end
local function startCombat() fire("PLAYER_REGEN_DISABLED"); G.setCombat(true) end
local function endCombat() G.setCombat(false); fire("PLAYER_REGEN_ENABLED") end
local function slash(msg) env.SlashCmdList.FOREVERTOUCH(msg) end
local function said(text) return calls.chat[#calls.chat]:find(text, 1, true) ~= nil end
env.ForeverTouchDB = nil
fire("ADDON_LOADED", "ForeverTouch")
fire("PLAYER_LOGIN")
local db = env.ForeverTouchDB
local popup, open1, open2, close = env.ForeverTouchPopup, env.ForeverTouchOpen1, env.ForeverTouchOpen2, env.ForeverTouchPopupClose
local ring, around, inside = {}, {}, {}
for i = 1, 12 do ring[i], around[i] = env["ForeverTouchButton" .. i], env["ForeverTouchExtra" .. i] end
for i = 1, 24 do inside[i] = env["ForeverTouchPopup" .. i] end
local bySlot = {}
for i = 1, 24 do bySlot[inside[i]._attrs.action] = inside[i] end

local function count(list)
	local n = 0
	for _, b in ipairs(list) do if visible(b) then n = n + 1 end end
	return n
end
-- The slots that show in the ring that is open, in order.
local function showing()
	local out = {}
	for slot = 49, 72 do if bySlot[slot] and visible(bySlot[slot]) then out[#out + 1] = slot end end
	return table.concat(out, " ")
end
local function casts(fn)
	G.cast = {}
	fn()
	return table.concat(G.cast, " ")
end
-- The slots the ring's twelve buttons hold now.
local function holds(page)
	for i = 1, 12 do if ring[i]._attrs.action ~= L.ActionFor(page, i) then return false end end
	return true
end
local function quiet(name)
	check(#G.errors == 0 and calls.protectedInCombat == 0, name .. ": no error in the game's restricted code, no blocked call ("
		.. tostring(G.errors[1] or calls.lastProtected) .. ")")
end

check(#mock.labButtons == 48 and holds(1), "the ring's 12 buttons, 12 around it and 24 in the rings that open")
check(count(around) == 6 and visible(open1) and not visible(open2) and not visible(popup), "at first: 6 in view, one opener, nothing open")
do
	local right = true
	for i = 1, 12 do right = right and around[i]._attrs.action == 60 + i end
	check(right, "the ones in view hold action bar 2 (slots 61-72)")
	local skinned, locked = true, true
	for _, b in ipairs(mock.labButtons) do
		skinned = skinned and b.ftArt ~= nil and b.MasqueSkinned == true
		locked = locked and b._attrs.buttonlock == true and b._attrs.unlockedpreventdrag == true
	end
	check(skinned and open1.ftArt and close.ftArt, "all with the ring's round look")
	check(locked, "and locked like the ring's spells")
	local s = around[1]:GetWidth() * around[1]:GetScale()
	check(near(s, L.SMALL_SIZE) and near(around[1].ftShadow._w, s * 82 / 64), "the size of a small ring button, shadow included")
	local p = around[1]._points[1]
	local cx = L.OUTER_RADIUS + L.SMALL_SIZE / 2
	check(p[2] == env.ForeverTouchActions and near(p[4] * around[1]._scale, cx - 284) and near(p[5] * around[1]._scale, L.MAIN_SIZE / 2),
		"placed from the ring, so they move and grow with it")
	check(env.ForeverTouchPopup._strata == "HIGH" and popup._mouse == true and popup._clamped ~= false and popup._clamp[1] < 0 and popup._clamp[2] > 0
		and popup._clamp[3] > 0 and popup._clamp[4] < 0, "the ring that opens lies over the others, takes the taps between its buttons and stays on the screen")
end
quiet("building")

-- In combat: open, use, close ----------------------------------------------------------
startCombat()
check(casts(function() press(around[1]) end) == "61" and casts(function() press(around[6], "rest") end) == "66",
	"combat: one tap on a button in view casts it once, also with a finger that rests")
check(casts(function() press(open1) end) == "" and visible(popup) and count(inside) == 9 and showing() == "49 50 51 52 53 67 68 69 70",
	"combat: the opener shows the rest of bar 2 and bar 3, without the empty slots, and casts nothing")
do
	local p = popup._points[1]
	check(p[1] == "CENTER" and p[2] == open1 and p[4] == 0 and p[5] == 0 and #popup._points == 1, "around the opener, so the cross is under the same finger")
end
check(casts(function() press(bySlot[50]) end) == "50" and not visible(popup), "combat: a tap uses it once and the ring closes")
check(casts(function() press(open1, "rest"); press(bySlot[69], "rest") end) == "69" and not visible(popup), "the same with a finger that rests")
press(open1, "slip")
check(visible(popup), "a finger that slips off the opener still opens it")
check(casts(function() press(bySlot[69], "slip") end) == "69" and visible(popup), "one that slips off a spell casts it, and the ring waits for the cross")
check(casts(function() press(close) end) == "" and not visible(popup), "combat: the cross closes it and casts nothing")
press(open1); press(close, "slip")
check(not visible(popup), "also when the finger slips off it")
press(open1); X.CloseRing()
check(visible(popup), "ForeverTouch's own code leaves an open ring alone in combat")
press(close)
press(open1); press(open1)
check(not visible(popup), "a second press on the opener closes it as well")
G.cvars.ActionButtonUseKeyDown = false
check(casts(function() press(around[2]); press(open1); press(bySlot[51]) end) == "62 51" and not visible(popup),
	"with the game casting on release: the same, and the ring closes after the cast, not before")
G.cvars.ActionButtonUseKeyDown = true
G.slots[68] = "flyout"
press(open1)
press(bySlot[68])
check(visible(popup), "a spell with a list of its own leaves the ring open, or its list would go with it")
press(close)
G.slots[68] = "spell"
-- A potion used up, or a slot emptied, leaves a gap: the others keep their place.
do
	local before = bySlot[51]._points[1]
	G.slots[50] = nil
	press(open1)
	check(showing() == "49 51 52 53 67 68 69 70" and bySlot[51]._points[1] == before, "a slot that is empty now is not shown, and the others do not move")
	press(close)
	G.slots[50] = "item"
end
quiet("opening, using and closing in combat")

for bar = 2, 6 do
	G.set("bar", bar)
	check(holds(bar), "the game's page " .. bar .. " shows on the ring")
end
G.set("bar", 1)
-- A vehicle, or a boss that gives its own bar.
press(open1)
G.set("vehicleui", true)
check(count(around) == 0 and not visible(open1) and not visible(popup) and holds(16), "in a vehicle they go away and the ring shows the vehicle's bar")
G.set("vehicleui", false)
check(count(around) == 6 and visible(open1) and not visible(popup), "afterwards they are back, with the ring that was open closed")
quiet("a vehicle in combat")

-- Shift and Alt, in combat ----------------------------------------------------------------
G.set("shift", true)
check(holds(6) and casts(function() press(ring[1]) end) == "61", "combat, Shift down: the ring holds bar 2, and a tap casts from it")
G.set("alt", true)
check(holds(2) and casts(function() press(ring[1], "rest") end) == "13", "with Alt down too: the 12 more")
G.set("shift", false)
check(holds(5) and casts(function() press(ring[3]) end) == "51", "Shift up, Alt still down: bar 3")
G.set("alt", false)
check(holds(1) and casts(function() press(ring[1]) end) == "1", "both up: the ring is back")
check(around[1]._attrs.action == 61 and bySlot[49]._attrs.action == 49, "the buttons around it and in the rings that open hold the same all along")
G.set("bonusbar", 1)
check(holds(7), "stealth shows its own page")
G.set("shift", true)
check(holds(6), "Shift in stealth shows bar 2")
G.set("bonusbar", 0)
G.set("shift", false)
check(holds(1), "leaving stealth with Shift down: with the key up the ring is on its first page, not on the stealth one")
G.set("shift", true)
G.set("vehicleui", true)
check(holds(16), "a vehicle's bar comes first even with Shift down")
G.set("shift", false); G.set("vehicleui", false)
check(holds(1), "and after it the ring is back")
-- A key that stays down for long (a button on the screen that holds it until the next tap).
G.set("shift", true)
endCombat()
check(holds(6), "Shift stays down after combat: still bar 2")
startCombat()
check(holds(6) and casts(function() press(ring[2]) end) == "62", "and in the next fight")
G.picked = {}
G.drag(ring[1]); G.drag(around[1])
check(#G.picked == 0 and G.slots[61] == "spell", "with Shift down a drag takes no locked spell off, in combat")
G.set("shift", false)
check(holds(1), "released in combat: the ring comes back at once")
endCombat()
G.set("shift", true)
G.drag(ring[1]); G.drag(around[1])
press(open1)
G.drag(bySlot[49])
press(close)
check(#G.picked == 0 and G.slots[61] == "spell" and G.slots[49] == "item", "nor out of combat")
G.set("shift", false)
quiet("Shift and Alt")
check(calls.bindings["SHIFT-UP"] == "FOREVERTOUCH_CAMERA_UP" and calls.bindings["SHIFT-MOUSEWHEELUP"] == "CAMERAZOOMIN",
	"with Shift down the camera stick and the zoom do not switch the game's bar page, which would keep the ring changed")

-- Unlocked spells ---------------------------------------------------------------------------
press(open1)
slash("spells")
check(visible(popup) and count(inside) == 18, "unlocking the spells with a ring open shows its empty slots, to drop spells there")
check(casts(function() press(bySlot[49]) end) == "49" and visible(popup), "and it stays open after a tap")
G.picked = {}
G.drag(bySlot[49]); G.drag(around[2])
check(table.concat(G.picked, " ") == "49 62", "unlocked: a drag takes the spell, there and around the ring")
G.slots[49], G.slots[62] = "item", "spell"
startCombat()
check(visible(popup) and count(inside) == 9 and bySlot[49]._attrs.buttonlock == true, "combat locks them again and hides the empty slots")
press(close)
endCombat()
quiet("unlocking")
-- A spell taken from the spellbook.
local events
for _, f in ipairs(mock.frames) do if f._ev and f._ev.ACTIONBAR_SHOWGRID and f._ev.ACTIONBAR_HIDEGRID and not f._name then events = f end end
press(open1)
events._scripts.OnEvent(events, "ACTIONBAR_SHOWGRID")
check(count(inside) == 18, "with a spell on the cursor an open ring shows its empty slots")
events._scripts.OnEvent(events, "ACTIONBAR_HIDEGRID")
check(count(inside) == 9, "and hides them once it is dropped")
events._scripts.OnEvent(events, "ACTIONBAR_SHOWGRID")
startCombat()
check(count(inside) == 9 and popup._attrs.ftall == nil, "combat starting with a spell on the cursor hides them too")
events._scripts.OnEvent(events, "ACTIONBAR_HIDEGRID")
events._scripts.OnEvent(events, "ACTIONBAR_SHOWGRID")
press(close)
endCombat()
quiet("a spell on the cursor")
do -- Nothing at all on bars 2 and 3: an empty circle would say nothing.
	local kept = G.slots
	G.slots = {}
	for slot, v in pairs(kept) do if slot < 49 or slot > 72 then G.slots[slot] = v end end
	press(open1)
	local n = count(inside)
	press(close)
	G.slots = kept
	check(n == 18, "a ring with nothing in it shows its empty slots")
end

-- The editor's tab ----------------------------------------------------------------------------
press(open1)
slash("mover")
check(not visible(popup), "opening the editor closes a ring that is open")
local E = env.ForeverTouchEditor
local function rows()
	local out, n = {}, 0
	for _, c in ipairs(E._children) do
		if c._kind == "frame" and c.label and c.refresh and visible(c) then out[c.label._text] = c; n = n + 1 end
	end
	return out, n
end
local function tap(b) b._scripts.OnClick(b, "LeftButton") end
local function handleOf(button)
	for _, f in ipairs(mock.frames) do
		if f._scripts.OnDragStart and f._points[1] and f._points[1][2] == button and f._strata == "DIALOG" then return f end
	end
end
check(visible(handleOf(around[6])) and not visible(handleOf(around[7])) and visible(handleOf(open1)) and not visible(handleOf(open2)),
	"editor: a handle on each button in view and on the opener, none on the others")
do
	local h, b = handleOf(around[4]), around[4]
	local x, y = b:GetCenter()
	local s = b:GetEffectiveScale()
	mock.cursor.x, mock.cursor.y = x * s, y * s
	h._scripts.OnDragStart(h)
	mock.cursor.x, mock.cursor.y = (x * s) - 40, (y * s) + 80
	h._scripts.OnUpdate(h, 0.1)
	h._scripts.OnDragStop(h)
	check(db.extraButtons[4] and db.extraButtons[4].x == L.Snap(-346 - 40) and db.extraButtons[4].y == 80 and next(db.buttons) == nil,
		"a button around the ring moves with the finger and its place is saved")
	tap(env.ForeverTouchEditorUndo)
	-- A finger where button 7 would be, if it were in view, on the edge of button 6's handle.
	x, y = around[7]:GetCenter()
	s = around[7]:GetEffectiveScale()
	h = handleOf(around[6])
	mock.cursor.x, mock.cursor.y = x * s, y * s
	h._scripts.OnDragStart(h)
	mock.cursor.y = y * s + 80
	h._scripts.OnUpdate(h, 0.1)
	h._scripts.OnDragStop(h)
	check(db.extraButtons[6] and not db.extraButtons[7], "a drag never takes a button that is not in view")
	tap(env.ForeverTouchEditorUndo)
	check(db.extraButtons[4] == nil and near(b._points[1][4] * b._scale, L.OUTER_RADIUS + 29 - 346), "Deshacer puts it back")
	db.extraButtons.open1 = { x = -40, y = 200 }
	tap(env.ForeverTouchEditorReset)
	check(next(db.extraButtons) == nil and near(open1._points[1][4] * open1._scale, L.OUTER_RADIUS + 29 + 88 * math.cos(math.rad(135))), "Restablecer puts all of them back")
	tap(env.ForeverTouchEditorUndo)
	check(db.extraButtons.open1.x == -40, "and Deshacer undoes that")
	db.extraButtons.open1 = nil
end
tap(env.ForeverTouchEditorTabExtra)
local row, n = rows()
check(n == 7 and E._h == L.EditorHeight(7), "Extra tab: seven rows")
local on, view, size = row[T.ROW_EXTRA_ON], row[T.ROW_EXTRA_VIEW], row[T.ROW_EXTRA_SIZE]
local shift, alt, both, reset = row[T.ROW_HELD_SHIFT], row[T.ROW_HELD_ALT], row[T.ROW_HELD_BOTH], row[T.ROW_EXTRA_RESET]
check(on.button._text == "Sí" and view.value._text == "6" and size.value._text == "1.0" and shift.value._text == T.HELD_SECOND
	and alt.value._text == T.HELD_THIRD and both.value._text == T.HELD_FREE and reset, "with the settings they start from")
for _ = 1, 8 do tap(view.more) end
check(db.extra.view == 12 and view.value._text == "12" and count(around) == 12 and visible(open1) and not visible(open2), "+ up to 12 in view, with bar 3 in the ring that opens")
press(open1)
check(showing() == "49 50 51 52 53", "so bar 3 is still at hand")
for _ = 1, 14 do tap(view.less) end
check(db.extra.view == 0 and view.value._text == "0" and count(around) == 0 and visible(open1) and visible(open2) and not visible(popup),
	"- down to 0: only two openers, and a change closes the ring")
startCombat()
endCombat()
startCombat()
press(open1)
check(showing() == "61 62 63 64 65 66 67 68 69 70" and popup._points[1][2] == open1, "0 in view, combat: the first opener has bar 2")
press(open2)
check(showing() == "49 50 51 52 53" and popup._points[1][2] == open2 and #popup._points == 1, "the second one has bar 3, and takes over from the first")
check(casts(function() press(bySlot[53]) end) == "53" and not visible(popup), "and its spells work the same")
-- What the settings change waits for the end of combat.
slash("extra 9")
check(db.extra.view == 9 and count(around) == 0 and visible(open2), "a change in combat waits")
G.set("shift", true)
X.SetHeld("shift", X.BAR3)
check(holds(6), "and so does a change of what Shift shows")
G.set("shift", false)
quiet("settings changed in combat")
endCombat()
check(count(around) == 9 and not visible(open2), "after combat it is applied")
G.set("shift", true)
check(holds(5), "both of them")
G.set("shift", false)
slash("mover")
check(visible(handleOf(around[9])) and not visible(handleOf(around[10])), "the editor follows the number in view")
slash("extra 2")
check(visible(handleOf(around[2])) and not visible(handleOf(around[3])) and visible(handleOf(open2)), "also when it changes with the editor open")
tap(env.ForeverTouchEditorTabExtra)
tap(size.less); tap(size.less)
check(near(db.extra.size, 0.8) and size.value._text == "0.8" and near(around[1]._w * around[1]._scale, 0.8 * L.SMALL_SIZE)
	and near(around[1].ftShadow._w, 0.8 * L.SMALL_SIZE * 82 / 64) and near(inside[1]._w * inside[1]._scale, L.SMALL_SIZE),
	"their size: only the ones in view, with their shadow")
tap(shift.more)
check(db.extra.shift == X.FREE and shift.value._text == T.HELD_FREE, "> picks what Shift shows")
tap(shift.more)
check(db.extra.shift == 0 and shift.value._text == T.HELD_NONE, "or nothing")
check(calls.bindings["SHIFT-UP"] == "FOREVERTOUCH_CAMERA_UP", "Shift with the camera stays ours while both keys do something")
X.SetHeld("both", 0)
check(calls.bindings["SHIFT-UP"] == nil, "and goes back to the player's binding when Shift changes nothing any more")
X.SetHeld("both", X.FREE)
G.set("shift", true)
check(holds(1), "then Shift leaves the ring as it is")
G.set("alt", true)
check(holds(2), "and both together still show theirs")
tap(both.less); tap(both.less); tap(both.less)
check(db.extra.both == 0 and both.value._text == T.HELD_NONE and holds(1), "unless both are set to no change, whatever each shows alone")
G.set("bonusbar", 1)
check(holds(7), "and then they leave stealth's page too")
G.set("bonusbar", 0)
G.set("bar", 3)
check(holds(3), "and the game's own page")
G.set("bar", 1)
X.SetHeld("shift", X.BAR2); X.SetHeld("alt", 0)
check(holds(1), "also when only Shift changes something")
X.SetHeld("shift", 0); X.SetHeld("alt", X.BAR3)
G.set("shift", false)
check(holds(5), "with Alt alone it is bar 3 again")
G.set("alt", false)
tap(on.button)
check(db.extra.on == false and count(around) == 0 and not visible(open1) and not visible(open2) and on.button._text == "No", "No takes them all away")
G.set("alt", true)
check(holds(5), "Alt still changes the ring, which has its own rows")
G.set("alt", false)
tap(on.button)
check(visible(open1) and count(around) == 2, "Sí brings them back")
db.extraButtons[1] = { x = 0, y = 300 }
tap(reset.button)
check(db.extra.view == 2 and reset.button._text == T.CONFIRM, "the reset asks first")
tap(reset.button)
check(db.extra.view == 6 and db.extra.shift == X.BAR2 and next(db.extraButtons) == nil and count(around) == 6
	and near(around[1]._w * around[1]._scale, L.SMALL_SIZE), "and then puts the first settings and places back")
G.set("shift", true)
check(holds(6), "what Shift shows too")
G.set("shift", false)
tap(env.ForeverTouchEditorDone)

-- /ft extra ------------------------------------------------------------------------------------
slash("extra")
check(db.extra.on == false and said(T.EXTRA_OFF), "/ft extra turns them off")
slash("mas")
check(db.extra.on == true and said(T.EXTRA_ON), "and on again")
slash("extra 40")
check(db.extra.view == 12 and said(T.EXTRA_VIEW:format(12)), "/ft extra 40 stops at 12")
slash("extra reset")
check(db.extra.view == 6 and said(T.EXTRA_RESET), "/ft extra reset")
slash("extra 3")
db.extraButtons[2] = { x = 1, y = 1 }
X.SetHeld("shift", 0)
slash("reset")
G.set("shift", true)
check(holds(6), "/ft reset puts what Shift shows back")
G.set("shift", false)
check(db.extra.view == 6 and next(db.extraButtons) == nil and count(around) == 6 and holds(1), "/ft reset puts them back too")

-- Tooltips and the toolbar's row know them --------------------------------------------------------
do
	local tip = mock.tooltip
	around[1]._scripts.OnEnter(around[1])
	check(tip.shown and tip.points[1][2] == env.ForeverTouchExtra and near(env.ForeverTouchExtra._w, env.ForeverTouchActions._w + 346 + 29 - 251),
		"a tooltip goes beside the whole group, not over the buttons around the ring")
	open1._scripts.OnEnter(open1)
	check(tip.text == T.TIP_OPEN, "the opener says what it is")
	open1._scripts.OnLeave(open1)
	press(open1)
	bySlot[49]._scripts.OnEnter(bySlot[49])
	check(tip.shown and tip.text ~= T.TIP_OPEN, "and the spells in the ring that opens say theirs")
	bySlot[49]._scripts.OnLeave(bySlot[49])
	press(close)
	slash("extra off")
	ring[3]._scripts.OnEnter(ring[3])
	check(tip.points[1][2] == env.ForeverTouchActions, "with them off, beside the ring as before")
	ring[3]._scripts.OnLeave(ring[3])
	slash("extra on")
end
do -- The row over the experience bar makes room for the buttons in view only.
	local strip, zone = env.ForeverTouchToolbarMenu, env.ForeverTouchToolbar
	local w, h = strip._w, strip._h
	zone._rect = { 712 - L.XP_BAR_W / 2, 4, L.XP_BAR_W, L.TOOLBAR_HANDLE_H }
	strip._w, strip._h = 670, 48
	for i, scale in pairs({ [6] = 0.83, [7] = 1 }) do -- 6 is in view, 7 is not
		local k = around[i]:GetEffectiveScale() / zone:GetEffectiveScale()
		around[i]._rect = { 848 / k, 70 / k, 58 / k, 58 / k }
		zone._scripts.OnEnter(zone)
		check(near(strip._scale, scale), "the row over the experience bar " .. (scale < 1 and "makes room for a button in view" or "ignores one that is not"))
		zone._mouseOver = false
		zone._scripts.OnUpdate(zone, 2)
		around[i]._rect = nil
	end
	strip._w, strip._h, zone._rect = w, h, nil
end
quiet("everything")

print(("test_extra: %d/%d checks passed%s"):format(passed, passed + failed, os.getenv("WOW_SRC") and " (on Blizzard's restricted code)" or ""))
os.exit(failed == 0 and 0 or 1)
