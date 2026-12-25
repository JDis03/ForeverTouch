-- Offline tests for ForeverTouch's bag window (run by ./init.sh: lua5.1 tests/test_bags.lua ForeverTouch).
-- Bags.lua and Characters.lua run against the game mocked in tests/game_bags.lua.
setfenv(1, setmetatable({}, { __index = _G }))
ROOT = (arg and arg[1]) or "ForeverTouch"
local passed, failed = 0, 0
local function check(cond, name)
	if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end
local function near(a, b) return math.abs(a - b) < 0.01 end
setfenv(assert(loadfile((arg and arg[0] or "tests/test_bags.lua"):gsub("[^/]*$", "") .. "game_bags.lua")), getfenv(1))()

as("addon", load, "Bags.lua", env)
as("addon", load, "Characters.lua", env)
local B = ns.Bags
local db = L.Normalize({ enabled = true })
local function run(fn, ...) return as("addon", fn, ...) end
local function tap(b) fireScript(b, "OnClick", "LeftButton") end
local function clean(name) check(#broken == 0, name .. ": " .. table.concat(broken, "; ")); broken = {} end

-- Settings --------------------------------------------------------------------------
check(db.bags.on and db.bags.scale == 1.3 and db.bags.columns == 10 and db.bags.anchor == "auto" and not db.bags.row, "defaults, ten columns as Bagnon")
do
	local n = L.Normalize({ bags = { on = false, scale = 9, columns = 2.7, row = true, hidden = { [1] = true, [5] = true, [9] = true, x = true, [2] = "y", keys = true },
		others = "no",
		anchor = { point = "BAD", x = 1, y = 1 }, before = "0" } }).bags
	check(n.on == false and n.scale == B.MAX_SCALE and n.columns == B.MIN_COLUMNS and n.row and n.anchor == "auto" and n.before == "0",
		"broken bag settings go back to good ones")
	check(n.hidden[1] and n.hidden[5] and n.hidden.keys and not n.hidden[9] and not n.hidden.x and not n.hidden[2] and n.others,
		"only bags 0-5 and the keyring can be left out")
	local again = L.Normalize(L.Normalize({ bags = { columns = 14, anchor = { point = "TOPLEFT", x = 5, y = -6 } } })).bags
	check(again.columns == 14 and again.anchor.point == "TOPLEFT" and again.anchor.y == -6, "saved bag settings are read back")
	check(L.Normalize({}).bags.hidden ~= L.DEFAULTS.bags.hidden, "defaults are copied")
end

-- Layout math -------------------------------------------------------------------------
do
	local ok = true
	for n = 1, 200, 7 do
		for _, c in ipairs({ 8, 10, 20 }) do
			for _, s in ipairs({ 0.8, 1.3, 2 }) do
				local p = B.Plan(n, c, s, 126, 50, 1647, 670)
				ok = ok and p.width * p.scale <= 1647.01 and p.height * p.scale <= 670.01 and p.scale <= s and p.scale > 0
					and p.columns >= c and p.columns <= math.max(c, B.MAX_COLUMNS) and p.rows * p.columns >= n
			end
		end
	end
	check(ok, "the window fits the screen for any number of slots, columns and size")
	local small = B.Plan(48, 10, 1.3, 46, 30, 1647, 670)
	check(small.columns == 10 and small.scale == 1.3 and small.rows == 5, "a window that fits keeps the chosen columns and size")
	check(B.Plan(160, 10, 1.3, 46, 30, 1647, 670).columns > 10, "a window too tall gets more columns first")
	local x1, y1 = B.Cell(1, 10, 46)
	local x11, y11 = B.Cell(11, 10, 46)
	check(x1 == B.PAD and y1 == -46 and x11 == x1 and y11 == y1 - 41, "slots go left to right and then down")
	check(B.AutoX(500, 1663, 1280, 1650) == 772, "left of the ring")
	check(B.AutoX(500, 1663, 100, 480) == 488, "right of a ring on the left side")
	check(B.AutoX(500, 1663, nil, nil) == 1155, "right edge without a ring")
	check(B.AutoX(500, 1663, 600, 980, 420) == 428, "clear of an open merchant window")
	check(B.AutoX(1640, 1663, 600, 980, 900) >= B.EDGE, "never past the left edge")
	check(B.FamilyColor(0) == nil and B.FamilyColor(nil) == nil and B.FamilyColor(1) and B.FamilyColor(999999), "only special bags are tinted")
end

-- Starting --------------------------------------------------------------------------
run(B.Start, db)
check(cvars.combinedBags == "1" and sets == 1 and db.bags.before == "0", "the game's one-window setting goes on, the old one is remembered")
run(B.Sync)
check(sets == 1, "and it is not set again")
clean("start")

local ring = new("frame", UIParent, "addon")
priv[ring].fixed = { 1270, 30, 1650, 410 }
env.ForeverTouchActions = ring

-- The open window ---------------------------------------------------------------------
local function shownItems()
	local list = {}
	for _, b in ipairs(window.Items) do if b:IsShown() then list[#list + 1] = b end end
	for _, holder in ipairs({ window:GetChildren() }) do
		for _, b in ipairs(holder:IsShown() and { holder:GetChildren() } or {}) do
			if priv[b].template and b:IsShown() then list[#list + 1] = b end
		end
	end
	table.sort(list, function(a, b)
		local la, _, _, ta = rect(a)
		local lb, _, _, tb = rect(b)
		if math.abs(ta - tb) > 1 then return ta > tb end
		return la < lb
	end)
	return list
end
local function inside(o, frame)
	local l, b, r, t = rect(o)
	local L0, B0, R0, T0 = rect(frame)
	return l >= L0 - 0.01 and b >= B0 - 0.01 and r <= R0 + 0.01 and t <= T0 + 0.01
end
local function apart(list)
	for i, a in ipairs(list) do
		local l1, b1, r1, t1 = rect(a)
		for j = i + 1, #list do
			local l2, b2, r2, t2 = rect(list[j])
			if l1 < r2 - 0.01 and l2 < r1 - 0.01 and b1 < t2 - 0.01 and b2 < t1 - 0.01 then return false, i, j end
		end
	end
	return true
end
-- Our buttons, found by their place: every shown child of the window that is not an item.
local function ours()
	local list = {}
	for _, c in ipairs({ window:GetChildren() }) do
		if priv[c].owner == "addon" and priv[c].kind == "button" and c:IsShown() then list[#list + 1] = c end
	end
	return list
end
local function byIcon(icon)
	for _, c in ipairs(ours()) do if c.icon and priv[c.icon].file:find(icon, 1, true) then return c end end
end
-- Everything that must hold whenever the window is open and ours.
local function wellLaid(name)
	local items = shownItems()
	local good = inside(window, UIParent)
	for _, b in ipairs(items) do good = good and inside(b, window) end
	check(good, name .. ": the window is on the screen and every slot inside it")
	local all = { window.CloseButton, window.PortraitButton, sortButton, window.MoneyFrame }
	for _, b in ipairs(items) do all[#all + 1] = b end
	for _, b in ipairs(ours()) do all[#all + 1] = b; for _, c in ipairs({ b:GetChildren() }) do all[#all + 1] = c end end
	for _, c in ipairs({ window:GetChildren() }) do
		if priv[c].owner == "addon" and priv[c].kind == "frame" and c:IsShown() and #{ c:GetChildren() } > 0
			and not priv[(c:GetChildren())].template then -- the frames around our item slots have no size
			all[#all + 1] = c end
	end
	local ok, i, j = apart(all)
	check(ok, name .. ": nothing overlaps (" .. tostring(i) .. ", " .. tostring(j) .. ")")
	local ordered, last = true, -1
	for _, b in ipairs(items) do
		local bag = b:GetBagID()
		local key = (bag == -1 and 99 or bag) * 1000 + b:GetID() -- the keyring last
		ordered = ordered and key > last
		last = key
	end
	check(ordered, name .. ": backpack first, slots in order")
	return items
end

openBags()
local items = wellLaid("open")
check(#items == 48, "every slot of the bags is shown, without the locked extra ones")
clean("open")
check(near(window:GetScale(), 1.3) and near(rect(items[11]), rect(items[1])), "ten columns at the default size")
do
	local l, b, r = rect(window)
	check(near(b, 90) and near(r, 1270 - 8), "beside the ring, over the experience bar")
	check(not window.NineSlice:IsShown() and not window.Bg:IsShown() and not window.TitleContainer:IsShown() and not router:IsShown(),
		"Blizzard's frame, background and title are hidden")
	check(not window.AddSlotsButton:IsShown(), "no locked slots button")
	check(window.CloseButton:GetWidth() == 32 and inside(window.CloseButton, window) and inside(window.PortraitButton, window), "Blizzard's close and bag menu in the header")
	local w = window.CloseButton:GetWidth() * window:GetEffectiveScale()
	check(w >= 40 and items[1]:GetWidth() * window:GetEffectiveScale() >= 44, "buttons and slots big enough for a finger")
	check(l > 0, "on screen")
end
do
	local empty, tinted, icons = 0, 0, 0
	for _, b in ipairs(items) do
		if b.EmptyBagIcon:IsShown() then icons = icons + 1 end
		if not b.hasItem then empty = empty + 1 end
	end
	check(empty == 17 and icons == 0, "free slots without the bag's icon")
	local function countTints()
		local n = 0
		for _, b in ipairs(window.Items) do for t, p in pairs(priv) do
			if p.parent == b and p.color and p.shown and b:IsShown() then n = n + 1 end
		end end
		return n
	end
	tinted = countTints()
	check(tinted == 2, "the two free quiver slots are tinted")
	as("blizzard", function() window:UpdateCooldowns() end)
	local back = 0
	for _, b in ipairs(items) do if b.EmptyBagIcon:IsShown() then back = back + 1 end end
	check(back == 0, "and stay so when Blizzard updates cooldowns")
	bags[3][2] = 0
	closeBags(); openBags()
	check(countTints() == 0, "a full quiver has no tint")
	bags[3][2] = 2
	closeBags(); openBags()
end
clean("slots")

-- Search and sort -----------------------------------------------------------------------
local title = env.ForeverTouchBagsTitle
local search, rowToggle, gear = byIcon("Spyglass"), byIcon("Bag_08"), byIcon("Gear")
check(search and rowToggle and gear and #ours() == 5, "header: other characters, bags, search, sizes and the title")
check(searchBox:GetAlpha() == 0 and priv[searchBox].mouse == false and searchBox:IsShown() and title:IsShown(), "the search box waits unseen behind the title")
local texts = {}
for o, p in pairs(priv) do if p.parent == title and p.kind == "font" then texts[#texts + 1] = p.text end end
check(texts[1] == "Tester's bags", "the title says whose bags they are")
tap(search)
check(searchBox:GetAlpha() == 1 and priv[searchBox].mouse and searchBox:HasFocus() and not title:IsShown() and inside(searchBox, window), "search opens over the title")
as("blizzard", function() searchBox:SetText("potion"); window:UpdateSearchBox() end)
check(searchBox:GetAlpha() == 1 and searchBox:GetText() == "potion" and near((rect(searchBox)), (rect(title)) + 6 * window:GetEffectiveScale()),
	"and stays there when Blizzard puts it back")
tap(search)
check(searchBox:GetText() == "" and not searchBox:HasFocus() and searchBox:GetAlpha() == 0 and title:IsShown(), "a second tap clears it")
tap(search)
closeBags(); openBags()
check(searchBox:GetAlpha() == 0 and title:IsShown(), "closing the bags ends the search")
clean("search")

-- The row of bags -------------------------------------------------------------------------
tap(rowToggle)
wellLaid("bag row")
local bagRow
for _, c in ipairs({ window:GetChildren() }) do if priv[c].owner == "addon" and #{ c:GetChildren() } == 7 then bagRow = c end end
local bagButtons = { bagRow:GetChildren() }
check(db.bags.row and bagRow:IsShown() and bagButtons[1].count:GetText() == "3" and bagButtons[5].count:GetText() == "", "the row shows each bag's free slots")
do
	local fits = apart(bagButtons)
	for _, b in ipairs(bagButtons) do fits = fits and inside(b, bagRow) end
	check(fits and inside(bagRow, window), "the bags fit in their row")
end
tap(bagButtons[2])
items = wellLaid("a bag left out")
local fromBag1 = 0
for _, b in ipairs(items) do if b.bagID == 1 then fromBag1 = fromBag1 + 1 end end
check(#items == 34 and fromBag1 == 0 and db.bags.hidden[1] and priv[bagButtons[2].icon].gray, "a tap leaves that bag out")
closeBags(); openBags()
check(#shownItems() == 34, "it stays out the next time")
tap(bagButtons[2])
check(#wellLaid("bag back") == 48 and db.bags.hidden[1] == nil, "a second tap brings it back")
tap(bagButtons[5])
check(db.bags.hidden[4] == nil, "an empty place does nothing")
cursorItem = true
tap(bagButtons[1]); tap(bagButtons[3]); fireScript(bagButtons[5], "OnReceiveDrag")
check(table.concat(moved, ",") == "put 0,put 32,put 34" and next(db.bags.hidden) == nil, "with an item in hand it goes into that bag")
cursorItem, moved = false, {}
fireScript(bagButtons[4], "OnDragStart"); fireScript(bagButtons[1], "OnDragStart")
check(table.concat(moved, ",") == "pick 33", "dragging takes a bag off, never the backpack")
moved, inCombat, cursorItem = {}, true, true
tap(bagButtons[1]); fireScript(bagButtons[4], "OnDragStart")
check(#moved == 0 and chat[#chat]:find(Loc.enUS.BAGS_COMBAT, 1, true), "bags do not change in combat, and it says so")
inCombat, cursorItem = false, false
bags[4] = { 8, 8, 0 }
for o, p in pairs(priv) do if p.events.BAG_UPDATE_DELAYED then fireScript(o, "OnEvent", "BAG_UPDATE_DELAYED") end end
check(bagButtons[5].count:GetText() == "8", "a new bag shows in the row")
closeBags(); openBags()
check(#wellLaid("a new bag") == 56, "and in the window")
bags[4] = { 0, 0, 0 }
closeBags(); openBags()
clean("bag row")

-- Size and columns --------------------------------------------------------------------------
tap(gear)
wellLaid("sizes row")
local sizes
for _, c in ipairs({ window:GetChildren() }) do if priv[c].owner == "addon" and #{ c:GetChildren() } == 2 then sizes = c end end
local scaleRow, columnRow = sizes:GetChildren()
tap(scaleRow.more)
check(near(db.bags.scale, 1.4) and near(window:GetScale(), 1.4) and scaleRow.value:GetText() == "1.4", "+ makes it bigger")
tap(scaleRow.less); tap(scaleRow.less)
check(near(window:GetScale(), 1.2), "- makes it smaller")
tap(columnRow.more)
check(db.bags.columns == 11 and columnRow.value:GetText() == "11", "one more column")
wellLaid("eleven columns")
for _ = 1, 30 do tap(scaleRow.more); tap(columnRow.less) end
wellLaid("biggest and narrowest")
for _ = 1, 40 do tap(scaleRow.less); tap(columnRow.less) end
wellLaid("smallest and narrowest")
check(apart({ scaleRow, columnRow }) and inside(scaleRow, sizes) and inside(columnRow, sizes) and inside(sizes, window)
	and apart({ scaleRow:GetChildren() }) and inside(scaleRow.less, scaleRow), "the sizes fit in the narrowest window")
check(near(window:GetScale(), B.MIN_SCALE) and columnRow.value:GetText() == "8", "stops at the limits")
bags[1], bags[2], bags[4] = { 28, 28, 0 }, { 28, 28, 0 }, { 28, 28, 0 }
db.bags.scale = 2
closeBags(); openBags(); tap(gear)
wellLaid("many slots at the biggest size")
bags[1], bags[2], bags[4] = { 14, 0, 0 }, { 12, 12, 0 }, { 0, 0, 0 }
run(B.Slash, "reset")
check(db.bags.scale == 1.3 and db.bags.columns == 10 and db.bags.before == "0" and db.bags.on, "/ft bags reset")
closeBags(); openBags()
check(not sizes:IsShown(), "the sizes row is closed the next time")
clean("sizes")

-- Moving ---------------------------------------------------------------------------------
fireScript(title, "OnDragStart")
check(priv[window].moving, "dragging the title moves the window")
do -- the finger leaves it at 60, 200 from the bottom left
	local s = window:GetEffectiveScale()
	window:ClearAllPoints()
	window:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 60 / s, 200 / s)
end
fireScript(title, "OnDragStop")
local l0, b0 = rect(window)
check(not priv[window].moving and priv[window].userPlaced == false and near(l0, 60) and near(b0, 200) and type(db.bags.anchor) == "table", "the place is kept")
closeBags(); openBags()
local l1, b1 = rect(window)
check(near(l1, 60) and near(b1, 200), "and used the next time")
check(L.Normalize(db).bags.anchor.point == db.bags.anchor.point, "and saved")
fireScript(title, "OnDragStart")
closeBags()
check(not priv[window].moving, "closing the bags ends a drag")
openBags()
fireScript(title, "OnDragStart")
as("blizzard", function() env.UpdateContainerFrameAnchors() end)
check(not priv[window].moving, "a layout by Blizzard ends a drag")
run(B.Slash, "reset")
check(near(select(3, rect(window)), 1262), "reset puts it beside the ring again")
local merchant = new("frame", UIParent, "blizzard")
priv[merchant].fixed = { 16, 300, 1000, 760 }
env.MerchantFrame = merchant
closeBags(); openBags()
check(near(rect(window), 1008), "clear of an open merchant")
wellLaid("merchant")
priv[merchant].shown = false
closeBags(); openBags()
clean("moving")

-- Combat -----------------------------------------------------------------------------------
inCombat = true
closeBags(); openBags()
wellLaid("opened in combat")
tap(gear); tap(gear); tap(search); tap(search)
fireScript(title, "OnDragStart"); fireScript(title, "OnDragStop")
run(B.Slash, "")
check(db.bags.on and chat[#chat]:find(Loc.enUS.BAGS_COMBAT, 1, true), "/ft bags waits for the end of combat")
clean("combat")
protectedWindow = true
closeBags()
local before = window:GetScale()
openBags()
fireScript(title, "OnDragStart")
check(near(window:GetScale(), 0.9) and not priv[window].moving, "if another addon makes the window protected, it is left alone in combat")
protectedWindow, inCombat = false, false
run(B.Slash, "reset")
closeBags(); openBags()
clean("protected")

-- Off and on ------------------------------------------------------------------------------
run(B.Slash, "")
check(db.bags.on == false and cvars.combinedBags == "0" and db.bags.before == nil and separate and not window:IsShown(), "off: the game's separate bags are back")
check(window.NineSlice:IsShown() and window.Bg:IsShown() and window.TitleContainer:IsShown() and router:IsShown(), "and Blizzard's window has its own look again")
do
	local point, rel, relPoint, x, y = window.CloseButton:GetPoint(1)
	check(point == "TOPRIGHT" and rel == window and x == 0 and y == 0 and window.CloseButton:GetWidth() == 24 and portrait:GetWidth() == 36
		and window.PortraitButton:GetWidth() == 40 and select(4, window.PortraitButton:GetPoint(1)) == 3 and not window:IsClampedToScreen(), "with its pieces where they were")
	check(searchBox:GetAlpha() == 1 and priv[searchBox].mouse == true and searchBox:GetHeight() == 18 and sortButton:GetWidth() == 28, "and its search and sort")
	check(#ours() == 0, "and none of ours")
end
run(B.Slash, "on")
check(cvars.combinedBags == "1" and window:IsShown() and #wellLaid("on again") == 48, "on again, with the bags open")
closeBags()
db.enabled = false
run(B.Sync)
check(cvars.combinedBags == "0", "turning ForeverTouch off gives the setting back")
db.enabled = true
run(B.Sync)
check(cvars.combinedBags == "1", "and on takes it again")
-- "Reset everything" empties the settings: the game's own choice is still remembered.
for k in pairs(db) do db[k] = nil end
for k, v in pairs(L.Normalize(nil)) do db[k] = v end
run(B.Sync); run(B.Refresh)
check(db.bags.before == "0", "a full reset keeps what the game had")
clean("off and on")

-- A player who already had one window: it stays one, only without our layout.
run(B.Slash, "off")
cvars.combinedBags = "1"
run(B.Slash, "on")
openBags()
check(db.bags.before == nil and #wellLaid("already combined") == 48, "already combined")
sets = 0
run(B.Slash, "off")
check(sets == 0 and cvars.combinedBags == "1" and window:IsShown() and not window.NineSlice:IsShown(), "an open window waits until it closes")
closeBags()
check(window.NineSlice:IsShown(), "and then has Blizzard's look")
openBags()
check(near(window:GetScale(), 0.9) and window:GetWidth() == 430 and window.Items[1].EmptyBagIcon:IsShown() == not window.Items[1].hasItem and #ours() == 0, "Blizzard's own layout is untouched")
closeBags()
run(B.Slash, "on")
clean("already combined")

-- Gamepad interface and Bagnon ---------------------------------------------------------------
gamepad = true
openBags()
check(window.NineSlice:IsShown() and near(window:GetScale(), 0.9), "in the gamepad interface the window stays Blizzard's")
closeBags()
run(B.Slash, "off"); run(B.Slash, "on")
check(chat[#chat]:find(Loc.enUS.BAGS_GAMEPAD, 1, true), "and /ft bags says so")
gamepad = false
openBags()
check(#wellLaid("back from gamepad") == 48 and not window.NineSlice:IsShown(), "back to touch, ours again")
closeBags()
loaded.BagBrother, cvars.combinedBags, sets = true, "0", 0
run(B.Sync)
check(sets == 0, "with Bagnon on, the game's setting is Bagnon's")
run(B.Slash, "off"); run(B.Slash, "on")
check(sets == 0 and chat[#chat]:find(Loc.enUS.BAGS_BAGNON, 1, true), "and /ft bags says so")
loaded.BagBrother = nil
clean("gamepad and Bagnon")

-- Settings for the editor window's Bags tab ------------------------------------------------
-- The tab (Core.lua) reads Bags.Settings and calls the setters; the window's own buttons tell it
-- through Bags.OnChange, so both show the same values.
do
	local changes = 0
	B.OnChange = function() changes = changes + 1 end
	run(B.Sync)
	openBags()
	tap(gear)
	local sizes2
	for _, c in ipairs({ window:GetChildren() }) do if priv[c].owner == "addon" and #{ c:GetChildren() } == 2 then sizes2 = c end end
	local scaleRow2, columnRow2 = sizes2:GetChildren()
	tap(scaleRow2.more); tap(columnRow2.more); tap(rowToggle)
	check(changes == 3, "the window's size, columns and bag row buttons tell the editor")
	local on, scale, columns, row = B.Settings()
	check(on == db.bags.on and near(scale, window:GetScale()) and columns == db.bags.columns and row == db.bags.row,
		"Bags.Settings shows what is on screen")
	run(B.SetScale, 1.5)
	check(near(db.bags.scale, 1.5) and near(window:GetScale(), 1.5) and scaleRow2.value:GetText() == "1.5" and changes == 4,
		"the editor's size changes the open window and its own row")
	run(B.SetColumns, 12)
	check(db.bags.columns == 12 and columnRow2.value:GetText() == "12" and changes == 5, "the editor's columns too")
	run(B.SetColumns, 99)
	check(db.bags.columns == B.MAX_COLUMNS, "columns stop at the limit")
	run(B.SetRow, false)
	check(db.bags.row == false and changes == 7, "the editor turns the bag row off")
	wellLaid("set from the editor")
	closeBags()
	run(B.SetScale, 1.1)
	check(near(select(2, B.Settings()), 1.1), "with the window closed the tab shows the saved size")
	inCombat = true
	local before = db.bags.scale
	run(B.SetScale, 1.9)
	check(db.bags.scale == before and chat[#chat]:find(Loc.enUS.BAGS_COMBAT, 1, true), "the editor's changes wait for the end of combat too")
	inCombat = false
	run(B.Reset)
	check(db.bags.scale == 1.3 and db.bags.columns == 10 and db.bags.on and near(select(2, B.Settings()), 1.3), "reset from the editor")
	run(B.SetOn, false)
	check(db.bags.on == false and chat[#chat]:find(Loc.enUS.BAGS_OFF, 1, true), "the editor gives the game's bags back")
	run(B.SetOn, true)
	B.OnChange = nil
	clean("editor settings")
end

-- The keyring and the reagent bag ----------------------------------------------------------
-- Blizzard's window does not hold them: their slots are ours, made from Blizzard's button template.
do
	check(B.KeySlots(32, 0) == 0 and B.KeySlots(32, 1) == 4 and B.KeySlots(32, 3) == 4 and B.KeySlots(32, 4) == 8 and B.KeySlots(32, 32) == 32,
		"the keyring grows by rows of four, with a free slot")
	local function extra(bag)
		local list = {}
		for _, b in ipairs(shownItems()) do if priv[b].template and b:GetBagID() == bag then list[#list + 1] = b end end
		return list
	end
	local function rowButton(icon)
		for _, b in ipairs({ bagRow:GetChildren() }) do if priv[b.icon].file and priv[b.icon].file:find(icon, 1, true) then return b end end
	end
	run(B.Reset); run(B.SetRow, true)
	openBags()
	check(#extra(-1) == 0 and #extra(5) == 0, "without keys or a reagent bag there is nothing more")
	local keys = rowButton("keyring")
	check(keys and keys.count:GetText() == "32", "the keyring is in the row of bags, with its free slots")
	-- The first key, with the window open.
	bags[-1] = { 32, 30, 0, has = { [1] = true, [3] = true } }
	bags[5] = { 6, 4, 0 }
	event("BAG_UPDATE_DELAYED")
	check(#wellLaid("keys and reagents") == 48 + 6 + 4 and #extra(-1) == 4 and #extra(5) == 6, "they come after the bags, the keyring last")
	check(keys.count:GetText() == "30", "and the row counts them")
	local k1, k2 = extra(-1)[1], extra(-1)[2]
	check(priv[k1.icon].file == 1001 and priv[k2.icon].atlas == "bags-item-slot-blank", "a key shows its icon, a free slot is plain")
	check(k1.Count:GetText() == "" and extra(5)[2].Count:GetText() == "2", "with its count")
	check(not k1.IconBorder:IsShown() == (1 % 5 < 2) and extra(-1)[3].IconBorder:IsShown() and priv[extra(-1)[3].IconBorder].vertex[1] == 0.3, "and its quality's border")
	local function tinted(b)
		for _, p in pairs(priv) do if p.parent == b and p.color and p.shown then return p.color[1] end end
	end
	check(tinted(k2) == B.FAMILY_COLORS.keys[1] and tinted(k1) == nil and tinted(extra(5)[6]) == B.FAMILY_COLORS.reagents[1], "free slots tell the two bags apart")
	check(not k1.BattlepayItemTexture:IsShown() and not k1.NewItemTexture:IsShown() and not k1.IconQuestTexture:IsShown(), "without the shop and new item marks")
	check(k1:GetFrameLevel() == window.Items[1]:GetFrameLevel(), "at the same depth as the other slots")
	clean("keyring")
	-- The click is Blizzard's, also in combat.
	inCombat = true
	fireScript(k1, "OnClick", "LeftButton"); fireScript(extra(5)[2], "OnClick", "RightButton")
	check(table.concat(clicks, ",") == "LeftButton -1 1,RightButton 5 2", "a tap runs Blizzard's code with the right bag and slot")
	inCombat = false
	locked["-1:1"], filtered["5:1"] = true, true
	event("ITEM_LOCK_CHANGED", -1, 1); event("INVENTORY_SEARCH_UPDATE")
	check(priv[k1.icon].gray and not priv[extra(-1)[3].icon].gray, "a key in the player's hand is grey")
	check(extra(5)[1].searchOverlay:IsShown() and not extra(5)[2].searchOverlay:IsShown(), "the search darkens what does not match")
	locked, filtered = {}, {}
	event("ITEM_LOCK_CHANGED", -1, 1); event("INVENTORY_SEARCH_UPDATE")
	check(not priv[k1.icon].gray and not extra(5)[1].searchOverlay:IsShown(), "and back")
	-- Another key fills the row: a new row of slots.
	bags[-1] = { 32, 28, 0, has = { true, true, true, true } }
	event("BAG_UPDATE_DELAYED")
	check(#extra(-1) == 8 and #wellLaid("a second row of keys") == 48 + 6 + 8, "a full row of keys gets another")
	-- The row's button and the editor hide and show it, and tell each other.
	local changes = 0
	B.OnChange = function() changes = changes + 1 end
	tap(keys)
	check(#extra(-1) == 0 and db.bags.hidden.keys and select(5, B.Settings()) == false and changes == 1 and priv[keys.icon].gray, "a tap on the keyring hides its slots")
	closeBags(); openBags()
	check(#wellLaid("keyring hidden") == 54, "also the next time")
	run(B.SetKeys, true)
	check(#extra(-1) == 8 and db.bags.hidden.keys == nil and select(5, B.Settings()) == true and changes == 2, "the editor brings it back")
	B.OnChange = nil
	local reagents = bagRow and select(6, bagRow:GetChildren())
	tap(reagents)
	check(#extra(5) == 0 and db.bags.hidden[5], "the reagent bag has its button too")
	tap(reagents)
	-- With an item in hand.
	moved, cursorItem = {}, true
	tap(keys); tap(reagents)
	check(table.concat(moved, ",") == "slot -1:5,put 35", "a key in hand goes to the first free place of the keyring")
	bags[-1].has[2] = nil
	moved = {}
	tap(keys)
	check(moved[1] == "slot -1:2", "also when that is between two keys")
	moved, inCombat = {}, true
	tap(keys)
	check(#moved == 0, "not in combat")
	cursorItem, inCombat = false, false
	fireScript(keys, "OnDragStart")
	check(#moved == 0, "the keyring cannot be taken off")
	clean("keyring buttons")

	-- Blizzard's small windows for the same bags.
	openSmall(5)
	local five = smallFor(5)
	check(five:GetAlpha() == 0 and select(3, rect(five)) < 0 and select(4, rect(five)) < 0, "Blizzard's own reagent window stays out of sight while ours is open")
	openSmall(-1)
	check(smallFor(-1):GetAlpha() == 0, "and the keyring's")
	closeSmall(-1)
	tap(keys)
	openSmall(-1)
	local ring2 = smallFor(-1)
	check(ring2:GetAlpha() == 1 and inside(ring2, UIParent) and apart({ ring2, window }), "a keyring left out of ours opens beside it")
	tap(keys)
	check(ring2:GetAlpha() == 0, "until ours shows it again")
	closeBags()
	check(five:GetAlpha() == 1 and ring2:GetAlpha() == 1 and inside(five, UIParent) and inside(ring2, UIParent), "what is still open shows when our window closes")
	closeAll()
	priv[merchant].shown = true
	openBags(); openSmall(5)
	closeBags()
	check(smallFor(5):GetAlpha() == 0, "at a merchant it waits unseen for the merchant to close it")
	openBags()
	check(smallFor(5):GetAlpha() == 0, "also when our window opens again")
	priv[merchant].shown = false
	closeAll()
	check(five:GetAlpha() == 1, "a closed window is left as Blizzard had it")
	openBags(); openSmall(5)
	run(B.SetOn, false)
	check(cvars.combinedBags == "0" or smallFor(5) == nil or smallFor(5):GetAlpha() == 1, "turned off, nothing of ours is left on it")
	run(B.SetOn, true)
	closeAll()
	clean("small windows")
	-- Without our window's looks, no slot of ours.
	run(B.Slash, "off")
	cvars.combinedBags = "1"
	openBags()
	check(#shownItems() == 48 + 4 and #extra(5) == 0, "off: only Blizzard's slots")
	closeAll()
	run(B.Slash, "on")
	openBags()
	check(#extra(5) == 6 and #extra(-1) == 8, "on: back")
	-- Everything at once, at the biggest size.
	bags[5] = { 36, 36, 0 }
	bags[-1] = { 32, 0, 0 }
	bags[1], bags[2], bags[4] = { 36, 36, 0 }, { 36, 36, 0 }, { 36, 36, 0 }
	db.bags.scale = 2
	closeBags(); openBags()
	wellLaid("every bag full of slots")
	bags[1], bags[2], bags[4], bags[5], bags[-1] = { 14, 0, 0 }, { 12, 12, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, { 32, 32, 0 }
	run(B.Reset)
	closeBags()
	clean("keyring and reagents")
end

-- Texts --------------------------------------------------------------------------------------
do
	local f = assert(io.open(ROOT .. "/Bags.lua"))
	local src = f:read("*a"):gsub("%-%-[^\n]*", "")
	f:close()
	local unknown, literal = {}, {}
	for key in src:gmatch("[^%w_]L%.([%u_]+)") do if not (Loc.enUS[key] and Loc.esES[key]) then unknown[#unknown + 1] = key end end
	check(#unknown == 0, "Bags.lua only uses texts Locale.lua has: " .. table.concat(unknown, " "))
	for line in src:gmatch("[^\n]+") do
		if line:find('say%("') or line:find('SetText%("%a') then literal[#literal + 1] = line end
	end
	check(#literal == 0, "no text is written in Bags.lua itself")
end

print(("test_bags: %d/%d checks passed"):format(passed, passed + failed))
os.exit(failed == 0 and 0 or 1)
