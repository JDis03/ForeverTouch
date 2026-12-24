-- Offline tests for ForeverTouch's bag window (run by ./init.sh: lua5.1 tests/test_bags.lua ForeverTouch).
-- Bags.lua runs against a mock of Blizzard's combined bag window that lays itself out in the order
-- of Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua (ContainerFrame_GenerateFrame). The mock is
-- strict about the rules that keep item use working in combat: it reports every field addon code
-- writes on a Blizzard frame, every Blizzard Lua function addon code calls, and every widget method
-- or global that the game would not have.
local ROOT = (arg and arg[1]) or "ForeverTouch"
local passed, failed = 0, 0
local function check(cond, name)
	if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end
local function near(a, b) return math.abs(a - b) < 0.01 end

local ns = {}
local env = {}
local function load(file, e)
	local chunk = assert(loadfile(ROOT .. "/" .. file))
	if e then setfenv(chunk, e) end
	chunk("ForeverTouch", ns)
end
load("Layout.lua")
load("Locale.lua")
local L, Loc = ns.Layout, ns.Locale

-- The mock game --------------------------------------------------------------------
local who = "test"        -- "addon" while Bags.lua's code runs, "blizzard" while Blizzard's does
local broken = {}         -- rule violations
local function as(name, fn, ...)
	local old = who
	who = name
	local out = { pcall(fn, ...) }
	who = old
	if not out[1] then error(out[2], 0) end
	return unpack(out, 2)
end
local function violation(text) broken[#broken + 1] = text end
local inCombat, protectedWindow = false, false

local WIDGET = {
	region = { "SetPoint", "ClearAllPoints", "SetAllPoints", "GetNumPoints", "GetPoint", "SetSize", "SetWidth", "SetHeight",
		"GetWidth", "GetHeight", "GetSize", "GetRect", "Show", "Hide", "SetShown", "IsShown", "SetAlpha", "GetAlpha",
		"GetParent", "GetEffectiveScale", "IsProtected" },
	texture = { "SetTexture", "SetColorTexture", "SetDesaturated", "SetBlendMode", "SetAtlas", "SetVertexColor" },
	font = { "SetText", "GetText", "SetWordWrap" },
	frame = { "SetScale", "GetScale", "SetParent", "GetChildren", "CreateTexture", "CreateFontString", "SetScript", "GetScript",
		"HookScript", "RegisterEvent", "UnregisterEvent", "SetFrameLevel", "GetFrameLevel", "EnableMouse", "RegisterForDrag",
		"StartMoving", "StopMovingOrSizing", "SetUserPlaced", "SetClampedToScreen", "IsClampedToScreen", "GetID", "SetID" },
	button = { "RegisterForClicks", "SetHighlightTexture", "GetHighlightTexture", "SetText" },
	editbox = { "SetText", "GetText", "SetFocus", "ClearFocus", "HasFocus" },
}
local KINDS = { texture = { "region", "texture" }, font = { "region", "font" }, frame = { "region", "frame" },
	button = { "region", "frame", "button" }, editbox = { "region", "frame", "editbox" } }

local priv = {} -- object -> its state, outside the object's own fields
local impl, new = {}, nil

local function fireScript(o, name, ...)
	for _, h in ipairs(priv[o].scripts[name] or {}) do as(h.who, h.fn, o, ...) end
end

function impl:SetPoint(point, a, b, c, d)
	local rel, relPoint, x, y = priv[self].parent, point, 0, 0
	if type(a) == "table" then
		rel = a
		if type(b) == "string" then relPoint, x, y = b, c or 0, d or 0 else x, y = b or 0, c or 0 end
	elseif type(a) == "number" then x, y = a, b or 0 end
	local pts = priv[self].points
	for i, p in ipairs(pts) do if p[1] == point then table.remove(pts, i) break end end
	pts[#pts + 1] = { point, rel, relPoint, x, y }
end
function impl:ClearAllPoints() priv[self].points = {} end
function impl:SetAllPoints(rel)
	self:ClearAllPoints()
	rel = rel or priv[self].parent
	self:SetPoint("TOPLEFT", rel, "TOPLEFT", 0, 0)
	self:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0)
end
function impl:GetNumPoints() return #priv[self].points end
function impl:GetPoint(i) return unpack(priv[self].points[i or 1]) end
function impl:SetSize(w, h) priv[self].w, priv[self].h = w, h end
function impl:SetWidth(w) priv[self].w = w end
function impl:SetHeight(h) priv[self].h = h end
function impl:GetWidth() return priv[self].w end
function impl:GetHeight() return priv[self].h end
function impl:GetSize() return priv[self].w, priv[self].h end
function impl:GetEffectiveScale()
	local s, o = 1, self
	while o do s = s * (priv[o].scale or 1); o = priv[o].parent end
	return s
end

-- Screen rectangle (left, bottom, right, top), from the points as the game resolves them.
local function rect(o)
	local p = priv[o]
	if p.fixed then return unpack(p.fixed) end
	local s = o:GetEffectiveScale()
	local at = {}
	for _, pt in ipairs(p.points) do
		if not pt[2] then return nil end
		local l, b, r, t = rect(pt[2])
		if not l then return nil end
		local rx = pt[3]:find("LEFT") and l or pt[3]:find("RIGHT") and r or (l + r) / 2
		local ry = pt[3]:find("TOP") and t or pt[3]:find("BOTTOM") and b or (b + t) / 2
		local x, y = rx + pt[4] * s, ry + pt[5] * s
		if pt[1]:find("LEFT") then at.l = x elseif pt[1]:find("RIGHT") then at.r = x else at.cx = x end
		if pt[1]:find("TOP") then at.t = y elseif pt[1]:find("BOTTOM") then at.b = y else at.cy = y end
	end
	if not next(at) then return nil end
	local w, h = p.w * s, p.h * s
	if at.l and at.r then w = at.r - at.l end
	if at.t and at.b then h = at.t - at.b end
	local l = at.l or (at.r and at.r - w) or at.cx - w / 2
	local b = at.b or (at.t and at.t - h) or at.cy - h / 2
	return l, b, l + w, b + h
end
function impl:GetRect()
	local l, b, r, t = rect(self)
	if not l then return nil end
	local s = self:GetEffectiveScale()
	return l / s, b / s, (r - l) / s, (t - b) / s
end

local function setShown(o, v)
	local p = priv[o]
	v = v and true or false
	if p.shown == v then return end
	p.shown = v
	if p.window and who == "addon" then violation((v and "Show" or "Hide") .. " on Blizzard's window from the addon") end
	fireScript(o, v and "OnShow" or "OnHide")
end
function impl:Show() setShown(self, true) end
function impl:Hide() setShown(self, false) end
function impl:SetShown(v) setShown(self, v) end
function impl:IsShown() return priv[self].shown end
function impl:SetAlpha(a) priv[self].alpha = a end
function impl:GetAlpha() return priv[self].alpha end
function impl:GetParent() return priv[self].parent end
function impl:SetParent(q)
	local old = priv[self].parent
	for i, c in ipairs(old and priv[old].children or {}) do if c == self then table.remove(priv[old].children, i) break end end
	priv[self].parent = q
	table.insert(priv[q].children, self)
end
function impl:GetChildren() return unpack(priv[self].children) end
function impl:IsProtected() return priv[self].window == true and protectedWindow, false end
function impl:SetScale(s) assert(s > 0, "SetScale needs a positive number"); priv[self].scale = s end
function impl:GetScale() return priv[self].scale end
function impl:CreateTexture(_, layer) local t = new("texture", self, who); priv[t].layer = layer; return t end
function impl:CreateFontString() return new("font", self, who) end
function impl:SetScript(k, fn) priv[self].scripts[k] = { { who = who, fn = fn } } end
function impl:HookScript(k, fn) local s = priv[self].scripts; s[k] = s[k] or {}; table.insert(s[k], { who = who, fn = fn }) end
function impl:RegisterEvent(e) priv[self].events[e] = true end
function impl:SetFrameLevel(l) priv[self].level = l end
function impl:GetFrameLevel() return priv[self].level end
function impl:EnableMouse(v) priv[self].mouse = v end
function impl:StartMoving() assert(priv[self].movable, "StartMoving on a frame that is not movable"); priv[self].moving = true end
function impl:StopMovingOrSizing() priv[self].moving = false end
function impl:SetUserPlaced(v) priv[self].userPlaced = v end
function impl:SetClampedToScreen(v) priv[self].clamped = v end
function impl:IsClampedToScreen() return priv[self].clamped or false end
function impl:GetID() return priv[self].id end
function impl:SetID(v) priv[self].id = v end
function impl:SetText(t) priv[self].text = t end
function impl:GetText() return priv[self].text or "" end
function impl:SetFocus() priv[self].focus = true end
function impl:ClearFocus() priv[self].focus = false end
function impl:HasFocus() return priv[self].focus == true end
function impl:SetTexture(f) priv[self].file = f end
function impl:SetColorTexture(...) priv[self].color = { ... } end
function impl:SetDesaturated(v) priv[self].gray = v end
function impl:SetHighlightTexture() priv[self].hl = priv[self].hl or new("texture", self, who) end
function impl:GetHighlightTexture() return priv[self].hl end

function new(kind, parent, owner)
	local o, methods = {}, {}
	for _, group in ipairs(KINDS[kind]) do for _, m in ipairs(WIDGET[group]) do methods[m] = true end end
	priv[o] = { kind = kind, parent = parent, owner = owner or who, points = {}, children = {}, scripts = {}, events = {},
		shown = true, w = 0, h = 0, scale = 1, alpha = 1, level = parent and priv[parent].level + 1 or 0, id = 0 }
	if parent and kind ~= "texture" and kind ~= "font" then table.insert(priv[parent].children, o) end
	return setmetatable(o, {
		__index = function(_, k) if methods[k] then return impl[k] or function() end end end,
		__newindex = function(t, k, v)
			if who == "addon" and priv[t].owner ~= "addon" then violation("field " .. tostring(k) .. " written on a Blizzard frame") end
			rawset(t, k, v)
		end,
	})
end

-- What the game blocks on a protected frame in combat.
for _, k in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "SetScale", "StartMoving", "Show", "Hide" }) do
	local fn = impl[k]
	impl[k] = function(self, ...)
		if inCombat and protectedWindow and who == "addon" and priv[self].window then violation(k .. " on a protected window in combat") end
		return fn(self, ...)
	end
end

-- A Blizzard Lua method or function; addon code may only call the ones that just read.
local function blizzard(name, fn, readOnly)
	return function(...)
		if who == "addon" and not readOnly then violation(name .. " called from the addon") end
		return as("blizzard", fn, ...)
	end
end

local UIParent = new("frame", nil, "blizzard")
priv[UIParent].w, priv[UIParent].h, priv[UIParent].fixed = 1663, 768, { 0, 0, 1663, 768 }

local chat, cvars, moved = {}, { combinedBags = "0" }, {}
local bags = { -- slots, free, family
	[0] = { 16, 3, 0 }, [1] = { 14, 0, 0 }, [2] = { 12, 12, 0 }, [3] = { 6, 2, 1 }, [4] = { 0, 0, 0 } }
local extended = 4 -- locked slots Blizzard adds to the backpack
local gamepad, loaded, cursorItem = false, {}, false

local window = new("frame", UIParent, "blizzard")
priv[window].window, priv[window].movable, priv[window].shown = true, true, false
local function part(kind, key, w, h, parent)
	local o = new(kind, parent or window, "blizzard")
	priv[o].w, priv[o].h = w or 0, h or 0
	if key then rawset(parent or window, key, o) end
	return o
end
part("frame", "NineSlice"):SetAllPoints(window)
part("frame", "Bg"):SetAllPoints(window)
part("frame", "TitleContainer"):SetPoint("TOPLEFT", window, "TOPLEFT", 35, -1)
part("frame", "PortraitContainer")
local portrait = part("texture", "portrait", 36, 36, window.PortraitContainer)
portrait:SetPoint("TOPLEFT", window, "TOPLEFT", -4, 1)
part("button", "PortraitButton", 40, 40):SetPoint("CENTER", portrait, "CENTER", 3, -3)
part("button", "CloseButton", 24, 24):SetPoint("TOPRIGHT", window, "TOPRIGHT", 0, 0)
priv[window.CloseButton].level = 510
local router = part("button", nil, 200, 20)
rawset(router, "routeToSibling", "PortraitButton")
part("frame", "MoneyFrame", 100, 16)
part("button", "AddSlotsButton", 80, 30)
local searchBox, sortButton = part("editbox", nil, 150, 18), part("button", nil, 28, 26)
priv[searchBox].shown, priv[sortButton].shown = false, false

local pool = {}
local function itemButton(i)
	if not pool[i] then
		local b = new("button", window, "blizzard")
		priv[b].w, priv[b].h = 37, 37
		part("texture", "EmptyBagIcon", 37, 37, b)
		rawset(b, "GetBagID", blizzard("GetBagID", function(self) return self.bagID end, true))
		pool[i] = b
	end
	return pool[i]
end

local function hook(t, name, fn)
	local old, owner = assert(t[name], "hooksecurefunc: no " .. tostring(name)), who
	rawset(t, name, function(...)
		local out = { old(...) }
		as(owner, fn, ...)
		return unpack(out)
	end)
end

-- Blizzard's side, in its own order. slot 1 of the backpack is the last one Blizzard adds.
rawset(window, "UpdateItemLayout", blizzard("UpdateItemLayout", function(self)
	for i, b in ipairs(self.Items) do
		b:ClearAllPoints()
		b:SetPoint("BOTTOMRIGHT", self.MoneyFrame, "TOPRIGHT", -((i - 1) % 10) * 42, 4 + math.floor((i - 1) / 10) * 42)
	end
	self.AddSlotsButton:SetShown(extended > 0)
end))
rawset(window, "UpdateSearchBox", blizzard("UpdateSearchBox", function(self)
	searchBox:SetParent(self)
	searchBox:ClearAllPoints()
	searchBox:SetPoint("TOPLEFT", self, "TOPLEFT", 62, -37)
	searchBox:SetWidth(330)
	searchBox:Show()
	sortButton:SetParent(self)
	sortButton:SetPoint("TOPRIGHT", self, "TOPRIGHT", -9, -34)
	sortButton:Show()
end))
local function syncEmpty(self)
	for _, b in ipairs(self.Items) do b.EmptyBagIcon:SetShown(not b.hasItem) end
end
rawset(window, "UpdateItems", blizzard("UpdateItems", syncEmpty))
rawset(window, "UpdateCooldowns", blizzard("UpdateCooldowns", syncEmpty))
env.UpdateContainerFrameAnchors = blizzard("UpdateContainerFrameAnchors", function()
	if not window:IsShown() then return end
	window:SetScale(0.9)
	window:ClearAllPoints()
	window:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -100, 85)
end)

local separate = false -- the bags are open in Blizzard's own small windows
local function openBags()
	as("blizzard", function()
		if cvars.combinedBags ~= "1" and not gamepad then separate = true return end
		local n = 0
		window.Items = {}
		for bag = 4, 0, -1 do
			local size = bags[bag][1] + (bag == 0 and extended or 0)
			for slot = size, 1, -1 do
				n = n + 1
				local b = itemButton(n)
				b.bagID, b.hasItem = bag, slot <= bags[bag][1] - bags[bag][2]
				b:SetID(slot)
				b:Show()
				window.Items[n] = b
			end
		end
		for i = n + 1, #pool do pool[i]:Hide() end
		window:SetSize(430, 300)
		window:Show()
		window:UpdateItemLayout()
		env.UpdateContainerFrameAnchors()
		window.MoneyFrame:ClearAllPoints()
		window.MoneyFrame:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 8, 8)
		window.MoneyFrame:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -8, 8)
		window:SetSize(430, 300)
		window:UpdateItemLayout()
		window:UpdateSearchBox()
		env.UpdateContainerFrameAnchors()
		window:UpdateItems() -- when the items' data is loaded
	end)
end
local function closeBags() as("blizzard", function() separate = false; window:Hide(); env.UpdateContainerFrameAnchors() end) end

-- The game's globals. Reading a global that is neither here nor in the list below is reported.
local MAY_BE_NIL = { BackpackTokenFrame = true, BankFrame = true, MerchantFrame = true, MailFrame = true, TradeFrame = true,
	AuctionHouseFrame = true, GuildBankFrame = true, ForeverTouchActions = true }
for _, k in ipairs({ "math", "table", "string", "type", "pairs", "ipairs", "tostring", "setmetatable", "select", "unpack" }) do env[k] = _G[k] end
env._G = setmetatable({}, { __index = function(_, k)
	local v = rawget(env, k)
	if v == nil and not MAY_BE_NIL[k] then violation("unknown global " .. tostring(k)) end
	return v
end })
setmetatable(env, { __index = function(_, k) violation("unknown global " .. tostring(k)) end })
env.UIParent, env.ContainerFrameCombinedBags = UIParent, window
env.BagItemSearchBox, env.BagItemAutoSortButton = searchBox, sortButton
env.GetLocale = function() return "enUS" end
env.UnitName = function() return "Tester" end
env.InCombatLockdown = function() return inCombat end
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
env.InputUtil = { IsGamepadUIEnabled = function() return gamepad end }
env.C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] == true end }
env.C_Container = {
	GetContainerNumSlots = function(b) return bags[b][1] end,
	GetContainerNumFreeSlots = function(b) return bags[b][2], bags[b][3] end,
	ContainerIDToInventoryID = function(b) assert(b > 0, "the backpack has no inventory slot"); return 30 + b end,
}
env.GetInventoryItemTexture = function(_, id) return bags[id - 30][1] > 0 and "bag" .. id or nil end
local sets = 0
env.C_CVar = {
	GetCVar = function(k) return cvars[k] end,
	SetCVar = function(k, v)
		sets = sets + 1
		local open = window:IsShown() or separate
		-- Blizzard closes the open bags and opens them again the other way.
		if open then closeBags() end
		cvars[k] = v
		if open then openBags() end
	end,
}
env.CursorHasItem = function() return cursorItem end
env.PutItemInBackpack = function() moved[#moved + 1] = "put 0" end
env.PutItemInBag = function(id) moved[#moved + 1] = "put " .. id end
env.PickupBagFromSlot = function(id) moved[#moved + 1] = "pick " .. id end
env.CreateFrame = function(kind, name, parent, template)
	local o = new(kind:lower(), parent, who)
	if template == "TooltipBackdropTemplate" then
		rawset(o, "SetBackdropColor", function() end)
		rawset(o, "SetBackdropBorderColor", function() end)
	end
	if name then rawset(env, name, o) end
	return o
end
env.hooksecurefunc = function(t, name, fn)
	if type(t) == "string" then t, name, fn = env, t, name end
	hook(t, name, fn)
end

as("addon", load, "Bags.lua", env)
local B = ns.Bags
local db = L.Normalize({ enabled = true })
local function run(fn, ...) return as("addon", fn, ...) end
local function tap(b) fireScript(b, "OnClick", "LeftButton") end
local function clean(name) check(#broken == 0, name .. ": " .. table.concat(broken, "; ")); broken = {} end

-- Settings --------------------------------------------------------------------------
check(db.bags.on and db.bags.scale == 1.3 and db.bags.columns == 10 and db.bags.anchor == "auto" and not db.bags.row, "defaults, ten columns as Bagnon")
do
	local n = L.Normalize({ bags = { on = false, scale = 9, columns = 2.7, row = true, hidden = { [1] = true, [9] = true, x = true, [2] = "y" },
		anchor = { point = "BAD", x = 1, y = 1 }, before = "0" } }).bags
	check(n.on == false and n.scale == B.MAX_SCALE and n.columns == B.MIN_COLUMNS and n.row and n.anchor == "auto" and n.before == "0",
		"broken bag settings go back to good ones")
	check(n.hidden[1] and not n.hidden[9] and not n.hidden.x and not n.hidden[2], "only bags 0-4 can be left out")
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
		if priv[c].owner == "addon" and priv[c].kind == "frame" and c:IsShown() and #{ c:GetChildren() } > 0 then all[#all + 1] = c end
	end
	local ok, i, j = apart(all)
	check(ok, name .. ": nothing overlaps (" .. tostring(i) .. ", " .. tostring(j) .. ")")
	local ordered, last = true, -1
	for _, b in ipairs(items) do
		local key = b.bagID * 1000 + b:GetID()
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
check(search and rowToggle and gear and #ours() == 4, "header: bags, search, sizes and the title")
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
for _, c in ipairs({ window:GetChildren() }) do if priv[c].owner == "addon" and #{ c:GetChildren() } == 5 then bagRow = c end end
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
