-- Offline tests for the other characters' items (run by ./init.sh: lua5.1 tests/test_characters.lua
-- ForeverTouch). Characters.lua runs with Bags.lua against the game mocked in tests/game_bags.lua.
-- Every login is a new game: only what the game writes to disk goes from one character to the next.
local ROOT = (arg and arg[1]) or "ForeverTouch"
local HERE = (arg and arg[0] or "tests/test_characters.lua"):gsub("[^/]*$", "")
local passed, failed = 0, 0
local function check(cond, name)
	if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end
local function near(a, b) return math.abs(a - b) < 0.01 end

-- What the game's saved files do: plain values only, read back as new tables.
local function save(v)
	local t = type(v)
	if t == "table" then
		local out = {}
		for k, x in pairs(v) do out[#out + 1] = "[" .. save(k) .. "]=" .. save(x) end
		return "{" .. table.concat(out, ",") .. "}"
	end
	assert(t == "number" or t == "string" or t == "boolean", "the game cannot save a " .. t)
	return t == "string" and ("%q"):format(v) or tostring(v)
end
local function read(text) return assert(loadstring("return " .. text))() end

-- A game with one character logged in. saved is what the account's file holds.
local function login(who, saved, settings)
	local G = setmetatable({ ROOT = ROOT }, { __index = _G })
	setfenv(assert(loadfile(HERE .. "game_bags.lua")), G)()
	for k, v in pairs(who) do
		if k == "bags" then for bag, b in pairs(v) do G.bags[bag] = b end
		elseif k == "worn" then G.worn = v
		elseif k == "bank" then G.bankTabs[0] = v
		else G.player[k] = v end
	end
	G.now = who.now or 1000
	G.as("addon", G.load, "Bags.lua", G.env)
	G.as("addon", G.load, "Characters.lua", G.env)
	rawset(G.env, "ForeverTouchCharacters", saved and read(saved) or nil)
	G.db = G.L.Normalize(settings or { enabled = true })
	G.run = function(fn, ...) return G.as("addon", fn, ...) end
	G.tap = function(b) G.fireScript(b, "OnClick", "LeftButton") end
	G.run(G.ns.Bags.Start, G.db)
	G.chars = function() return rawget(G.env, "ForeverTouchCharacters").chars end
	G.clean = function(name) check(#G.broken == 0, name .. ": " .. table.concat(G.broken, "; ")); G.broken = {} end
	return G
end
local function logout(G) return save(rawget(G.env, "ForeverTouchCharacters")) end

-- The saved copy ----------------------------------------------------------------------
do
	local G = login({})
	local C = G.ns.Characters
	local packed = C.Pack(135274, 20, 3, "|cnIQ3:|Hitem:858::::::::60|h[Potion]|h|r", 858)
	check(packed == "20;3;135274;item:858::::::::60", "an item is kept as text")
	local icon, count, quality, link = C.Unpack(packed)
	check(icon == 135274 and count == 20 and quality == 3 and link == "item:858::::::::60", "and read back")
	check(select(4, C.Unpack(C.Pack(1, nil, nil, nil, 77))) == "item:77", "an item whose link has not arrived keeps its number")
	check(C.Pack(nil, 1, 1, nil, 5) == nil and C.Pack(5, 1, 1, nil, nil) == nil, "nothing without an icon or an item")
	check(C.Unpack("junk") == nil and C.Unpack(nil) == nil and C.Unpack({}) == nil, "a broken text is no item")
	local good = { name = "Ana Sol", class = "MAGE", level = 20, money = 5,
		bags = { seen = 9, { size = 4, kind = "keys", items = { [2] = packed } } } }
	local n = C.Normalize({ chars = { a = good, b = { level = 3 }, c = "x", [4] = good, d = { name = "" },
		e = { name = "Bo", level = "x", money = -1, class = 5, bags = { seen = "x" }, bank = { seen = 5, "x", { size = 1e9, items = {} }, { size = 2 },
			{ size = 3, kind = {}, items = { "junk", [2] = packed, [99] = packed } } } } } }).chars
	check(n.a and n.a.bags[1].items[2] == packed and n.a.bags[1].kind == "keys" and n.a.class == "MAGE" and n.b == nil and n.c == nil and n[4] == nil and n.d == nil,
		"broken characters are dropped, good ones stay")
	check(n.e.level == 0 and n.e.money == 0 and n.e.class == nil and n.e.bags == nil and #n.e.bank == 1 and n.e.bank[1].kind == nil
		and n.e.bank[1].items[1] == nil and n.e.bank[1].items[2] == packed and n.e.bank[1].items[99] == nil, "and so are broken pieces")
	check(save(C.Normalize(C.Normalize({ chars = { a = good } }))):len() == save(C.Normalize({ chars = { a = good } })):len(), "a good copy does not change")
	check(next(C.Normalize(nil).chars) == nil and next(C.Normalize("x").chars) == nil and next(C.Normalize({ chars = 3 }).chars) == nil, "no copy yet")
	local list = C.Sorted({ me = { name = "Me", level = 60 }, x = { name = "B", level = 10 }, y = { name = "A", level = 10 }, z = { name = "Z", level = 40 } }, "me")
	check(#list == 3 and list[1].id == "z" and list[2].id == "y" and list[3].id == "x", "the others by level, then by name")
end

-- Saving the character being played -----------------------------------------------------
local warrior = { name = "Berta", surname = "Roca", id = "Player-1-000A", class = "WARRIOR", level = 60, money = 12345, now = 86400,
	bags = { [5] = { 6, 4, 0 }, [-1] = { 32, 30, 0, has = { [1] = true, [3] = true } } },
	worn = { [1] = 3, [5] = 2, [16] = 4 }, bank = { 6, 7 } }
local G = login(warrior)
local me = G.chars()["Player-1-000A"]
check(me and me.name == "Berta Roca" and me.class == "WARRIOR" and me.level == 60 and me.money == 12345, "at login: who it is and its money")
do
	local total, items = 0, 0
	for _, bag in ipairs(me.bags) do total = total + bag.size; for _ in pairs(bag.items) do items = items + 1 end end
	check(me.bags.seen == 86400 and #me.bags == 6 and total == 48 + 6 + 4 and items == 31 + 2 + 2, "every bag, the reagent bag and the keys")
	check(me.bags[5].kind == "reagents" and me.bags[6].kind == "keys" and me.bags[4].kind == 1 and me.bags[1].kind == nil, "with what kind of bag each one is")
	check(me.worn and #me.worn == 1 and me.worn[1].size == 3 and me.worn[1].items[3] == "1;4;7016;item:9016::::", "and what it wears")
	check(me.bank == nil, "not the bank, which nobody has opened")
end
G.now = 90000
G.bags[2] = { 12, 11, 0 }
G.event("BAG_UPDATE_DELAYED")
check(me.bags.seen == 90000 and me.bags[3].items[1] ~= nil, "a new item is saved")
G.player.money = 99
G.event("PLAYER_MONEY")
G.worn = { [1] = 3 }
G.event("PLAYER_EQUIPMENT_CHANGED", 5)
G.event("PLAYER_LEVEL_UP", 61)
check(me.money == 99 and me.worn[1].size == 1 and me.level == 61, "money, gear and level too")

-- The bank, only while it is open.
G.bags[6], G.bags[7], G.bags[15] = { 28, 28, 0 }, { 10, 10, 0 }, { 98, 0, 0 }
G.bankTabs[2] = { 15 }
G.event("BANKFRAME_OPENED")
check(me.bank == nil, "a bank out of reach is not saved")
G.event("BANKFRAME_CLOSED")
G.bankInReach = true
G.event("BANKFRAME_OPENED")
check(me.bank and #me.bank == 2 and next(me.bank[1].items) == nil, "the first time, as it is")
G.bags[6] = { 28, 25, 0 }
G.now = 95000
G.event("BAG_UPDATE_DELAYED")
check(me.bank.seen == 95000 and me.bank[1].items[3] ~= nil and me.bank[1].size == 28 and me.bank[2].size == 10, "what changes while it is open is saved, without the account's bank")
G.event("BANKFRAME_CLOSED")
G.bags[6], G.now = { 28, 28, 0 }, 97000
G.event("BAG_UPDATE_DELAYED"); G.event("PLAYERBANKSLOTS_CHANGED")
check(me.bank.seen == 95000 and me.bags.seen == 97000, "closed, the bank's copy stays")
G.event("BANKFRAME_OPENED")
check(me.bank.seen == 95000 and me.bank[1].items[3] ~= nil, "a bank that opens looking empty does not erase the copy")
G.event("PLAYERBANKSLOTS_CHANGED")
check(me.bank.seen == 97000 and me.bank[1].items[3] == nil, "until it changes while open")
G.bags[6] = { 28, 25, 0 }
G.event("PLAYERBANKSLOTS_CHANGED"); G.event("BANKFRAME_CLOSED")
G.bags[0] = { 0, 0, 0 }; G.bags[1] = { 0, 0, 0 }; G.bags[2] = { 0, 0, 0 }; G.bags[3] = { 0, 0, 0 }; G.bags[5] = { 0, 0, 0 }; G.bags[-1] = { 0, 0, 0 }
G.event("BAG_UPDATE_DELAYED")
check(#me.bags == 6, "bags the game has not sent do not erase the copy")
G.clean("saving")
local file = logout(G)

-- ForeverTouch off, or the setting.
do
	local O = login(warrior, nil, { enabled = false })
	O.event("BAG_UPDATE_DELAYED"); O.event("BANKFRAME_OPENED"); O.event("BANKFRAME_CLOSED")
	check(next(O.chars()) == nil, "nothing is saved with ForeverTouch off")
	O = login(warrior, file, { enabled = true, bags = { others = false } })
	check(next(O.chars()) == nil, "nor with the setting off, and this character's copy goes away")
	O.event("PLAYER_MONEY")
	check(next(O.chars()) == nil, "and stays away")
	O.run(O.ns.Bags.SetOthers, true)
	check(O.chars()["Player-1-000A"] ~= nil and select(6, O.ns.Bags.Settings()) == true, "on again, it is saved")
	O.run(O.ns.Bags.Slash, "reset")
	O.run(O.ns.Bags.SetOthers, false); O.run(O.ns.Bags.Slash, "reset")
	check(O.db.bags.others == false and next(O.chars()) == nil, "the bags' reset does not turn it on")
	O.clean("off")
	-- A name or an id the game keeps to itself.
	O = login({ id = false })
	O.event("BAG_UPDATE_DELAYED")
	check(next(O.chars()) == nil, "without an id nothing is saved")
	O.clean("no id")
end

-- Another character sees it ----------------------------------------------------------------
local mage = { name = "Lia", id = "Player-1-000B", class = "MAGE", level = 12, money = 7, now = 200000 }
G = login(mage, file)
check(G.chars()["Player-1-000A"].money == 99 and G.chars()["Player-1-000B"].name == "Lia", "both characters are in the account's file")
local window = G.window
local function portraitButton()
	for _, c in ipairs({ window:GetChildren() }) do
		if c.icon and G.priv[c.icon].file == "portrait player" and c:IsShown() then return c end
	end
end
local function inside(o, frame)
	local l, b, r, t = G.rect(o)
	local l0, b0, r0, t0 = G.rect(frame)
	return l >= l0 - 0.01 and b >= b0 - 0.01 and r <= r0 + 0.01 and t <= t0 + 0.01
end
local function apart(list)
	for i, a in ipairs(list) do
		local l1, b1, r1, t1 = G.rect(a)
		for j = i + 1, #list do
			local l2, b2, r2, t2 = G.rect(list[j])
			if l1 < r2 - 0.01 and l2 < r1 - 0.01 and b1 < t2 - 0.01 and b2 < t1 - 0.01 then return false end
		end
	end
	return true
end
local function shown(panel)
	local list = {}
	for _, c in ipairs({ panel:GetChildren() }) do if c:IsShown() and G.priv[c].kind == "button" then list[#list + 1] = c end end
	return list
end
local function slotsOf(panel)
	local list = {}
	for _, c in ipairs(shown(panel)) do if rawget(c, "Count") then list[#list + 1] = c end end
	return list
end
local function linesOf(panel)
	local list = {}
	for _, c in ipairs(shown(panel)) do if rawget(c, "seen") then list[#list + 1] = c end end
	return list
end
local function wellLaid(name)
	local panel = G.env.ForeverTouchCharactersPanel
	local ok = panel:IsShown() and inside(panel, G.UIParent) and inside(window, panel)
	check(ok, name .. ": the panel is on the screen and covers the bags")
	local buttons, good, high = shown(panel), true, true
	for _, b in ipairs(buttons) do good = good and inside(b, panel); high = high and b:GetFrameLevel() > panel:GetFrameLevel() end
	check(good and apart(buttons), name .. ": everything fits in it and nothing overlaps")
	local under = 0
	for _, c in ipairs({ window:GetChildren() }) do if c ~= panel then under = math.max(under, c:GetFrameLevel()) end end
	check(panel:GetFrameLevel() > under and high and G.priv[panel].mouse == true and panel.NineSlice:GetFrameLevel() < panel:GetFrameLevel() + 2,
		name .. ": over the bags, which do not get its taps")
	return panel
end

G.openBags()
local portrait = portraitButton()
check(portrait ~= nil and near((G.rect(portrait)), (G.rect(window)) + 10 * window:GetEffectiveScale()), "the portrait is the first button of the header")
G.tap(portrait)
local panel = wellLaid("list")
check(panel.title:GetText() == G.Loc.enUS.CHARS_TITLE and #linesOf(panel) == 1, "the others are listed, not the one playing")
local line = linesOf(panel)[1]
check(line.name:GetText() == "Berta Roca, level 61" and line.money:GetText() == "99c" and line.seen:GetText() == "Seen 1970-01-02 02:56"
	and near(G.priv[line.name].textColor[1], 0.78), "with level, money, class colour and the date of its copy")
check(line:GetHeight() * line:GetEffectiveScale() >= 40, "big enough for a finger")
G.tap(line)
wellLaid("bags")
local slots = slotsOf(panel)
check(panel.title:GetText() == "Berta Roca, level 61" and #slots == 48 + 6 + 4, "a tap shows its bags")
do
	local first, icons = slots[1], 0
	for _, b in ipairs(slots) do if b.link then icons = icons + 1 end end
	check(icons == 13 + 14 + 1 + 4 + 2 + 2 and G.priv[first.icon].file == 2001 and first.link == "item:2001::::", "with its items")
	check(G.priv[slots[#slots].icon].atlas == "bags-item-slot-blank" and slots[5].Count:GetText() == "5" and first.Count:GetText() == "", "its free slots and its counts")
	G.fireScript(first, "OnEnter")
	check(G.tip.owner == first and G.tip.link == "item:2001::::" and G.tip.shown, "a finger on an item shows its tooltip")
	G.fireScript(first, "OnLeave")
	check(not G.tip.shown, "which goes away")
	local calls = #G.moved
	for _, b in ipairs(slots) do G.fireScript(b, "OnClick", "RightButton") end
	check(#G.moved == calls and #G.clicks == 0, "and nothing there can be used or moved")
	check(panel.seen:GetText() == "Seen 1970-01-02 02:56" and panel.money:GetText() == "99c", "date and money at the bottom")
end
G.tap(panel.tabs.bank)
wellLaid("bank")
check(#slotsOf(panel) == 38 and panel.seen:GetText():find("^Seen 1970") and panel.empty:GetText() == "", "its bank")
G.tap(panel.tabs.worn)
wellLaid("worn")
check(#slotsOf(panel) == 1, "and what it wears")
check(G.priv[panel.tabs.worn].enabled == false and G.priv[panel.tabs.bags].enabled == true, "the tab on view is marked")
-- Forgetting asks first.
G.tap(panel.forget)
check(panel.forget:GetText() == G.Loc.enUS.CHARS_SURE and G.chars()["Player-1-000A"] ~= nil, "Forget asks first")
G.tap(panel.tabs.bags)
check(panel.forget:GetText() == G.Loc.enUS.CHARS_FORGET, "any other tap takes that back")
G.tap(panel.back)
check(#linesOf(panel) == 1 and #slotsOf(panel) == 0 and not panel.back:IsShown(), "back to the list")
G.clean("panel")

-- With the bags changing under it.
G.tap(linesOf(panel)[1])
G.run(G.ns.Bags.SetScale, 1.8)
wellLaid("bigger window")
G.run(G.ns.Bags.SetScale, 0.8); G.run(G.ns.Bags.SetColumns, 8)
wellLaid("smallest window")
G.tap(panel.back)
wellLaid("smallest list")
G.run(G.ns.Bags.Reset)
G.tap(panel.own)
check(not panel:IsShown() and window:IsShown(), "the portrait goes back to one's own bags")
G.tap(portrait); G.tap(panel.close)
check(not panel:IsShown(), "so does the cross")
G.tap(portrait); G.tap(linesOf(panel)[1])
G.closeBags()
check(not panel:IsShown(), "closing the bags closes it")
G.openBags()
check(not panel:IsShown(), "and it does not come back by itself")
G.tap(portrait)
check(#linesOf(panel) == 1, "it opens on the list")
G.closeBags()
G.inCombat = true
G.openBags(); G.tap(portrait); G.tap(linesOf(panel)[1]); G.tap(panel.tabs.bank)
wellLaid("in combat")
G.inCombat = false
G.clean("window")

-- The setting hides the button; the header closes up.
G.run(G.ns.Bags.SetOthers, false)
check(portraitButton() == nil and not panel:IsShown(), "without the setting there is no portrait")
do
	local list = { window.PortraitButton, window.CloseButton, G.sortButton }
	for _, c in ipairs(shown(window)) do if G.priv[c].owner == "addon" then list[#list + 1] = c end end
	check(apart(list) and near((G.rect(window.PortraitButton)), (G.rect(window)) + 10 * window:GetEffectiveScale()), "and the other buttons close up")
end
check(G.chars()["Player-1-000B"] == nil and G.chars()["Player-1-000A"] ~= nil, "only this character's copy goes away")
G.run(G.ns.Bags.SetOthers, true)
check(portraitButton() == portrait and G.chars()["Player-1-000B"] ~= nil, "and back")
G.tap(portrait); G.tap(linesOf(panel)[1])
G.run(G.ns.Bags.SetOn, false)
check(not panel:IsShown() and portraitButton() == nil, "the panel leaves with our window")
G.run(G.ns.Bags.SetOn, true)
G.openBags()

-- Forget.
G.tap(portrait); G.tap(linesOf(panel)[1])
G.tap(panel.forget); G.tap(panel.forget)
check(G.chars()["Player-1-000A"] == nil and #linesOf(panel) == 0 and panel.empty:GetText() == G.Loc.enUS.CHARS_NONE, "a second tap forgets the character")
wellLaid("nobody else")
G.clean("forget")

-- Many characters, a big bank, and a character whose bank nobody has seen.
do
	local many = { version = 1, chars = {} }
	for i = 1, 40 do many.chars["Player-1-1" .. i] = { name = "Alt " .. i, level = i, money = i, bags = { seen = 5, { size = 16, items = {} } } } end
	local bank = { seen = 5 }
	for i = 1, 9 do
		bank[i] = { size = 36, items = {} }
		for slot = 1, 36 do bank[i].items[slot] = "1;2;5;item:" .. slot end
	end
	many.chars["Player-1-140"].bank = bank
	many.chars["Player-1-140"].bags = nil
	G = login(mage, save(many))
	window = G.window
	G.bags[1], G.bags[2], G.bags[4] = { 36, 36, 0 }, { 36, 36, 0 }, { 36, 36, 0 } -- a window wider than the list
	G.openBags()
	check(window:GetWidth() > G.ns.Bags.Size(1, G.db.bags.columns, 0, 0), "a wide bag window")
	G.tap(portraitButton())
	panel = wellLaid("many characters")
	local seen, pages = {}, 0
	repeat
		pages = pages + 1
		for _, b in ipairs(linesOf(panel)) do seen[b.name:GetText()] = true end
		local more = G.priv[panel.more].enabled
		if more then G.tap(panel.more); wellLaid("page " .. pages + 1) end
	until not more or pages > 50
	local n = 0
	for _ in pairs(seen) do n = n + 1 end
	check(n == 40 and pages > 1 and panel.page:GetText() == pages .. "/" .. pages, "every character is on one of the pages")
	for _ = 1, pages do G.tap(panel.less) end
	check(linesOf(panel)[1].name:GetText() == "Alt 40, level 40" and G.priv[panel.less].enabled == false, "and back to the first one")
	G.tap(linesOf(panel)[1])
	check(panel.empty:GetText() == G.Loc.enUS.CHARS_NOTHING, "a character with no bags saved says so")
	G.tap(panel.tabs.bank)
	wellLaid("a full bank")
	check(#slotsOf(panel) == 324, "the biggest bank there can be fits on the screen")
	G.tap(panel.back); G.tap(linesOf(panel)[2]); G.tap(panel.tabs.bank)
	check(panel.empty:GetText() == G.Loc.enUS.CHARS_NO_BANK and #slotsOf(panel) == 0, "a bank nobody opened says how to see it")
	G.clean("many")
end

-- Texts -----------------------------------------------------------------------------------
do
	local f = assert(io.open(ROOT .. "/Characters.lua"))
	local src = f:read("*a"):gsub("%-%-[^\n]*", "")
	f:close()
	local unknown = {}
	for key in src:gmatch("[^%w_]L%.([%u_]+)") do if not (G.Loc.enUS[key] and G.Loc.esES[key]) then unknown[#unknown + 1] = key end end
	for _, part in ipairs(G.ns.Characters.PARTS) do
		local key = "CHARS_" .. part:upper()
		if not (G.Loc.enUS[key] and G.Loc.esES[key]) then unknown[#unknown + 1] = key end
	end
	check(#unknown == 0, "Characters.lua only uses texts Locale.lua has: " .. table.concat(unknown, " "))
	check(not src:find('SetText%("%a'), "no text is written in Characters.lua itself")
end

print(("test_characters: %d/%d checks passed"):format(passed, passed + failed))
os.exit(failed == 0 and 0 or 1)
