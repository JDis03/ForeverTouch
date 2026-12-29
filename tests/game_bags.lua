-- The game's bags for the offline tests (tests/test_bags.lua and tests/test_characters.lua): a mock
-- of Blizzard's combined bag window that lays itself out in the order of
-- Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua (ContainerFrame_GenerateFrame), its small
-- windows, its item button template, the bank, worn gear, money and tooltips. The mock is strict
-- about the rules that keep item use working in combat: it reports every field addon code writes on
-- a Blizzard frame, every Blizzard Lua function addon code calls, and every widget method or
-- global that the game would not have.
-- It runs in the test's own environment, so its names (window, bags, inCombat...) are the test's.
ns = {}
env = {}
function load(file, e)
	local chunk = assert(loadfile(ROOT .. "/" .. file))
	if e then setfenv(chunk, e) end
	chunk("ForeverTouch", ns)
end
load("Layout.lua")
load("Locale.lua")
L, Loc = ns.Layout, ns.Locale

-- The mock game --------------------------------------------------------------------
who = "test"        -- "addon" while Bags.lua's code runs, "blizzard" while Blizzard's does
broken = {}         -- rule violations
function as(name, fn, ...)
	local old = who
	who = name
	local out = { pcall(fn, ...) }
	who = old
	if not out[1] then error(out[2], 0) end
	return unpack(out, 2)
end
function violation(text) broken[#broken + 1] = text end
inCombat, protectedWindow = false, false

WIDGET = {
	region = { "SetPoint", "ClearAllPoints", "SetAllPoints", "GetNumPoints", "GetPoint", "SetSize", "SetWidth", "SetHeight",
		"GetWidth", "GetHeight", "GetSize", "GetRect", "Show", "Hide", "SetShown", "IsShown", "SetAlpha", "GetAlpha",
		"GetParent", "GetEffectiveScale", "IsProtected" },
	texture = { "SetTexture", "SetColorTexture", "SetDesaturated", "SetBlendMode", "SetAtlas", "SetVertexColor", "SetTexCoord" },
	font = { "SetText", "GetText", "SetWordWrap", "SetTextColor", "SetJustifyH" },
	frame = { "SetScale", "GetScale", "SetParent", "GetChildren", "CreateTexture", "CreateFontString", "SetScript", "GetScript",
		"HookScript", "RegisterEvent", "UnregisterEvent", "SetFrameLevel", "GetFrameLevel", "EnableMouse", "RegisterForDrag",
		"StartMoving", "StopMovingOrSizing", "SetUserPlaced", "SetClampedToScreen", "IsClampedToScreen", "GetID", "SetID" },
	button = { "RegisterForClicks", "SetHighlightTexture", "GetHighlightTexture", "SetText", "GetText", "SetEnabled" },
	editbox = { "SetText", "GetText", "SetFocus", "ClearFocus", "HasFocus" },
}
KINDS = { texture = { "region", "texture" }, font = { "region", "font" }, frame = { "region", "frame" },
	button = { "region", "frame", "button" }, editbox = { "region", "frame", "editbox" } }

priv = {} -- object -> its state, outside the object's own fields
impl, new = {}, nil

function fireScript(o, name, ...)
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
function rect(o)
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

function setShown(o, v)
	local p = priv[o]
	v = v and true or false
	if p.shown == v then return end
	p.shown = v
	if (p.window or p.small) and who == "addon" then violation((v and "Show" or "Hide") .. " on Blizzard's window from the addon") end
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
function impl:SetTexture(f) priv[self].file, priv[self].atlas = f, nil end
function impl:SetAtlas(a) priv[self].atlas, priv[self].file = a, nil end
function impl:SetVertexColor(...) priv[self].vertex = { ... } end
function impl:SetTextColor(...) priv[self].textColor = { ... } end
function impl:SetEnabled(v) priv[self].enabled = v and true or false end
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
function blizzard(name, fn, readOnly)
	return function(...)
		if who == "addon" and not readOnly then violation(name .. " called from the addon") end
		return as("blizzard", fn, ...)
	end
end

UIParent = new("frame", nil, "blizzard")
priv[UIParent].w, priv[UIParent].h, priv[UIParent].fixed = 1663, 768, { 0, 0, 1663, 768 }

chat, cvars, moved = {}, { combinedBags = "0" }, {}
-- slots, free, family; the items are in the first slots, or the ones in .has. 5 is the reagent bag, -1
-- the keyring and 6 and up the bank.
bags = {
	[0] = { 16, 3, 0 }, [1] = { 14, 0, 0 }, [2] = { 12, 12, 0 }, [3] = { 6, 2, 1 }, [4] = { 0, 0, 0 }, [5] = { 0, 0, 0 },
	[-1] = { 32, 32, 0 } }
function hasItem(bag, slot)
	local b = bags[bag]
	if b.has then return b.has[slot] == true end
	return slot <= b[1] - b[2]
end
locked, filtered = {}, {} -- "bag:slot" -> in the player's hand; left out by the search
extended = 4 -- locked slots Blizzard adds to the backpack
gamepad, loaded, cursorItem = false, {}, false

window = new("frame", UIParent, "blizzard")
priv[window].window, priv[window].movable, priv[window].shown = true, true, false
function part(kind, key, w, h, parent)
	local o = new(kind, parent or window, "blizzard")
	priv[o].w, priv[o].h = w or 0, h or 0
	if key then rawset(parent or window, key, o) end
	return o
end
part("frame", "NineSlice"):SetAllPoints(window)
part("frame", "Bg"):SetAllPoints(window)
part("frame", "TitleContainer"):SetPoint("TOPLEFT", window, "TOPLEFT", 35, -1)
part("frame", "PortraitContainer")
portrait = part("texture", "portrait", 36, 36, window.PortraitContainer)
portrait:SetPoint("TOPLEFT", window, "TOPLEFT", -4, 1)
part("button", "PortraitButton", 40, 40):SetPoint("CENTER", portrait, "CENTER", 3, -3)
part("button", "CloseButton", 24, 24):SetPoint("TOPRIGHT", window, "TOPRIGHT", 0, 0)
priv[window.CloseButton].level = 510
router = part("button", nil, 200, 20)
rawset(router, "routeToSibling", "PortraitButton")
part("frame", "MoneyFrame", 100, 16)
part("button", "AddSlotsButton", 80, 30)
searchBox, sortButton = part("editbox", nil, 150, 18), part("button", nil, 28, 26)
priv[searchBox].shown, priv[sortButton].shown = false, false

pool = {}
function itemButton(i)
	if not pool[i] then
		local b = new("button", window, "blizzard")
		priv[b].w, priv[b].h = 37, 37
		part("texture", "EmptyBagIcon", 37, 37, b)
		rawset(b, "GetBagID", blizzard("GetBagID", function(self) return self.bagID end, true))
		pool[i] = b
	end
	return pool[i]
end

-- Blizzard's small windows, for the bags outside the combined one.
small = {}
for i = 1, 7 do
	local f = new("frame", UIParent, "blizzard")
	priv[f].small, priv[f].shown, priv[f].w, priv[f].h = true, false, 180, 200
	small[i], env["ContainerFrame" .. i] = f, f
end

-- ContainerFrameItemButtonTemplate, as CreateFrame gives it to an addon: Blizzard's fields and
-- scripts, which read the bag from the frame around the button.
clicks = {}
function fromTemplate(o)
	priv[o].owner, priv[o].template = "blizzard", true
	priv[o].w, priv[o].h, priv[o].shown = 37, 37, false
	as("blizzard", function()
		for _, k in ipairs({ "icon", "IconBorder", "searchOverlay", "IconQuestTexture", "NewItemTexture", "BattlepayItemTexture", "EmptyBagIcon" }) do
			part("texture", k, 37, 37, o)
		end
		o.searchOverlay:Hide(); o.IconBorder:Hide(); o.EmptyBagIcon:Hide()
		part("font", "Count", 20, 10, o)
		rawset(o, "GetBagID", blizzard("GetBagID", function(self) return self.bagID or self:GetParent():GetID() end, true))
		o:SetScript("OnClick", function(self, button) clicks[#clicks + 1] = button .. " " .. self:GetBagID() .. " " .. self:GetID() end)
	end)
end

function hook(t, name, fn)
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
function syncEmpty(self)
	for _, b in ipairs(self.Items) do b.EmptyBagIcon:SetShown(not b.hasItem) end
end
rawset(window, "UpdateItems", blizzard("UpdateItems", syncEmpty))
rawset(window, "UpdateCooldowns", blizzard("UpdateCooldowns", syncEmpty))
env.UpdateContainerFrameAnchors = blizzard("UpdateContainerFrameAnchors", function()
	local last
	if window:IsShown() then
		window:SetScale(0.9)
		window:ClearAllPoints()
		window:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -100, 85)
		last = window
	end
	for _, f in ipairs(small) do
		if f:IsShown() then
			f:ClearAllPoints()
			if not last then f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -100, 85)
			elseif last == window then f:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", -11, 0)
			else f:SetPoint("BOTTOMRIGHT", last, "TOPRIGHT", 0, 8) end
			last = f
		end
	end
end)
window:SetScript("OnHide", function() env.UpdateContainerFrameAnchors() end)

separate = false -- the bags are open in Blizzard's own small windows
function openBags()
	as("blizzard", function()
		if cvars.combinedBags ~= "1" and not gamepad then separate = true return end
		local n = 0
		window.Items = {}
		for bag = 4, 0, -1 do
			local size = bags[bag][1] + (bag == 0 and extended or 0)
			for slot = size, 1, -1 do
				n = n + 1
				local b = itemButton(n)
				b.bagID, b.hasItem = bag, hasItem(bag, slot)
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
function smallFor(bag)
	for _, f in ipairs(small) do if f:IsShown() and f:GetID() == bag then return f end end
end
function openSmall(bag)
	as("blizzard", function()
		if smallFor(bag) then return end
		for _, f in ipairs(small) do
			if not f:IsShown() then f:SetID(bag); f:Show(); break end
		end
		env.UpdateContainerFrameAnchors()
	end)
end
function closeSmall(bag)
	as("blizzard", function()
		local f = smallFor(bag)
		if f then f:Hide(); env.UpdateContainerFrameAnchors() end
	end)
end
-- The window's own close button or the backpack button; closeAll is a merchant closing.
function closeBags() as("blizzard", function() separate = false; window:Hide() end) end
function closeAll() closeBags(); for _, f in ipairs(small) do as("blizzard", f.Hide, f) end end

-- The game's globals. Reading a global that is neither here nor in the list below is reported.
MAY_BE_NIL = { BackpackTokenFrame = true, BankFrame = true, MerchantFrame = true, MailFrame = true, TradeFrame = true,
	AuctionHouseFrame = true, GuildBankFrame = true, ForeverTouchActions = true, ForeverTouchCharacters = true, issecretvalue = true }
for _, k in ipairs({ "math", "table", "string", "type", "pairs", "ipairs", "tostring", "tonumber", "next", "setmetatable", "select", "unpack" }) do env[k] = _G[k] end
env._G = setmetatable({}, { __index = function(_, k)
	local v = rawget(env, k)
	if v == nil and not MAY_BE_NIL[k] then violation("unknown global " .. tostring(k)) end
	return v
end })
setmetatable(env, { __index = function(_, k) if not MAY_BE_NIL[k] then violation("unknown global " .. tostring(k)) end end })
env.UIParent, env.ContainerFrameCombinedBags = UIParent, window
env.BagItemSearchBox, env.BagItemAutoSortButton = searchBox, sortButton
env.GetLocale = function() return "enUS" end
player = { name = "Tester", id = "Player-1-0001", class = "WARRIOR", level = 60, money = 12345 }
env.UnitName = function() return player.name, player.surname end
env.UnitGUID = function() return player.id end
env.UnitClass = function() return player.class, player.class end
env.UnitLevel = function() return player.level end
env.GetMoney = function() return player.money end
env.GetMoneyString = function(m) return m .. "c" end
env.RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
env.SetPortraitTexture = function(t, unit) priv[t].file = "portrait " .. unit end
now = 1000
env.time = function() return now end
env.date = function(f, t) return os.date("!" .. f, t) end
env.NUM_TOTAL_EQUIPPED_BAG_SLOTS, env.KEYRING_CONTAINER, env.NUM_CONTAINER_FRAMES = 5, -1, 7
env.C_ActionBar = { ShouldShowKeyring = function() return true end }
env.C_Item = { GetItemQualityColor = function(q) return q / 10, 0, 0, "ff" end }
-- The character's bank bags are 6 and up, the account's 15 and up.
env.Enum = { BankType = { Character = 0, Guild = 1, Account = 2 } }
bankTabs, bankInReach = { [0] = {}, [2] = {} }, false
env.C_Bank = {
	CanViewBank = function() return bankInReach end,
	FetchPurchasedBankTabIDs = function(t) return bankTabs[t] end,
}
worn = {} -- equipment slot -> quality
env.GetInventoryItemQuality = function(_, slot) return worn[slot] end
env.GetInventoryItemID = function(_, slot) return worn[slot] and 9000 + slot end
env.GetInventoryItemLink = function(_, slot) return worn[slot] and "|cnIQ" .. worn[slot] .. ":|Hitem:" .. 9000 + slot .. "::::|h[Gear]|h|r" end
tip = {}
env.GameTooltip = {
	IsForbidden = function() return false end,
	SetOwner = function(_, o) tip.owner, tip.link = o, nil end,
	GetOwner = function() return tip.owner end,
	SetHyperlink = function(_, link) tip.link = link end,
	Show = function() tip.shown = true end,
	Hide = function() tip.shown = false end,
}
env.InCombatLockdown = function() return inCombat end
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
env.InputUtil = { IsGamepadUIEnabled = function() return gamepad end }
env.C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] == true end }
env.C_Container = {
	GetContainerNumSlots = function(b) return bags[b][1] end,
	GetContainerNumFreeSlots = function(b) return bags[b][2], bags[b][3] end,
	ContainerIDToInventoryID = function(b) assert(b > 0, "only equipped bags have an inventory slot"); return 30 + b end,
	GetContainerItemInfo = function(b, slot)
		if not hasItem(b, slot) then return nil end
		local id = 1000 * (b + 2) + slot
		return { iconFileID = id, stackCount = slot, quality = slot % 5, itemID = id, isLocked = locked[b .. ":" .. slot] or false,
			isFiltered = filtered[b .. ":" .. slot] or false, hyperlink = "|cnIQ1:|Hitem:" .. id .. "::::|h[Thing]|h|r" }
	end,
	PickupContainerItem = function(b, slot) moved[#moved + 1] = "slot " .. b .. ":" .. slot end,
}
env.GetInventoryItemTexture = function(_, id)
	if id <= 19 then return worn[id] and 7000 + id or nil end
	return bags[id - 30][1] > 0 and "bag" .. id or nil
end
sets = 0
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
	local o = new(kind == "ItemButton" and "button" or kind:lower(), parent, who)
	if template == "ContainerFrameItemButtonTemplate" then
		assert(kind == "ItemButton", "that template is for an ItemButton")
		fromTemplate(o)
	end
	if template == "TooltipBackdropTemplate" then
		rawset(o, "SetBackdropColor", function() end)
		rawset(o, "SetBackdropBorderColor", function() end)
		if name then -- its background, a frame at the same level
			rawset(o, "NineSlice", new("frame", o, "blizzard"))
			priv[o.NineSlice].level = priv[o].level
		end
	end
	if name then rawset(env, name, o) end
	return o
end
function event(name, ...)
	for o, p in pairs(priv) do if p.events[name] then fireScript(o, "OnEvent", name, ...) end end
end
env.hooksecurefunc = function(t, name, fn)
	if type(t) == "string" then t, name, fn = env, t, name end
	hook(t, name, fn)
end
