-- ForeverTouch: what the account's other characters have, inside the bag window (Bags.lua). Own
-- code: Bagnon and BagBrother 12.1.20 (All Rights Reserved) were read only for how they behave.
--
-- The game only tells an addon what the character being played carries. So each character's bags,
-- keys, worn gear and money are saved while it is played, and its bank while the bank is open, in
-- ForeverTouchCharacters, which the whole account shares. The others see that copy, with its date.
-- The game writes it to disk on logout, exit through its menu or /reload, like every setting.
--
-- The view is a panel of ours laid over the bag window. Its slots only show an item and its
-- tooltip: none of them is Blizzard's, and none can move or use anything.
local _, ns = ...
local Layout, Bags = ns.Layout, ns.Bags
local L = ns.Locale.For(GetLocale and GetLocale() or "enUS")

local Chars = {}
ns.Characters = Chars

-- The saved copy (no frames, tested outside the game) -----------------------------------

Chars.PARTS = { "bags", "bank", "worn" }
Chars.LAST_WORN = 19 -- the equipment slots, head to tabard
local MAX_SIZE = 500 -- slots of one saved bag; anything bigger is a broken file

-- An item as "count;quality;icon;item:..." : enough to draw it without asking the game, which may
-- not know an item this character has never seen.
function Chars.Pack(icon, count, quality, link, id)
	local item = type(link) == "string" and link:match("|H(item:[^|]+)|h") or id and "item:" .. id
	if not icon or not item then return nil end
	return ("%d;%d;%s;%s"):format(count or 1, quality or 1, tostring(icon), item)
end

-- icon, count, quality, link
function Chars.Unpack(text)
	if type(text) ~= "string" then return nil end
	local count, quality, icon, item = text:match("^(%d+);(%d+);([^;]+);(item:.+)$")
	if not count then return nil end
	return tonumber(icon) or icon, tonumber(count), tonumber(quality), item
end

local function number(v) return type(v) == "number" and v == v and v >= 0 and v or nil end

-- One part of a character: { seen = when, { size, kind, items = { [slot] = packed } }, ... }.
local function cleanPart(t)
	if type(t) ~= "table" or not number(t.seen) then return nil end
	local out = { seen = t.seen }
	for _, bag in ipairs(t) do
		local size = type(bag) == "table" and number(bag.size)
		if size and size <= MAX_SIZE and type(bag.items) == "table" then
			local kind = bag.kind
			local clean = { size = math.floor(size), items = {},
				kind = (kind == "keys" or kind == "reagents" or number(kind)) and kind or nil }
			for slot = 1, clean.size do
				if Chars.Unpack(bag.items[slot]) then clean.items[slot] = bag.items[slot] end
			end
			out[#out + 1] = clean
		end
	end
	return out
end

-- The saved table with anything broken left out.
function Chars.Normalize(t)
	local out = { version = 1, chars = {} }
	for id, c in pairs(type(t) == "table" and type(t.chars) == "table" and t.chars or {}) do
		if type(id) == "string" and type(c) == "table" and type(c.name) == "string" and c.name ~= "" then
			local clean = { name = c.name, class = type(c.class) == "string" and c.class or nil,
				level = number(c.level) or 0, money = number(c.money) or 0 }
			for _, part in ipairs(Chars.PARTS) do clean[part] = cleanPart(c[part]) end
			out.chars[id] = clean
		end
	end
	return out
end

-- The other characters, highest level first, then by name: a list of { id, char }.
function Chars.Sorted(chars, me)
	local list = {}
	for id, c in pairs(chars) do
		if id ~= me then list[#list + 1] = { id = id, char = c } end
	end
	table.sort(list, function(a, b)
		if a.char.level ~= b.char.level then return a.char.level > b.char.level end
		if a.char.name ~= b.char.name then return a.char.name < b.char.name end
		return a.id < b.id
	end)
	return list
end

-- Saving this character --------------------------------------------------------------------

local db     -- ForeverTouchDB
local store  -- ForeverTouchCharacters
local me     -- this character's id in the store (its GUID, which a new name does not change)
local who    -- its name, class and level
local atBank = false

local function saving() return db ~= nil and me ~= nil and db.enabled and db.bags.others end

local function mine()
	local c = store.chars[me]
	if not c then
		c = { money = 0 }
		store.chars[me] = c
	end
	c.name, c.class, c.level = who.name, who.class, who.level
	return c
end

local function readBag(bag, size, kind)
	local out = { size = size, kind = kind, items = {} }
	for slot = 1, size do
		local info = C_Container.GetContainerItemInfo(bag, slot)
		if info then
			out.items[slot] = Chars.Pack(info.iconFileID, info.stackCount, info.quality, info.hyperlink, info.itemID)
		end
	end
	return out
end

local function saveBags()
	local part = { seen = time() }
	for _, held in ipairs(Bags.Held()) do part[#part + 1] = readBag(held.bag, held.size, held.kind) end
	if #part > 0 then mine().bags = part end -- none yet: the game has not sent them
end

local function saveWorn()
	local items, n = {}, 0
	for slot = 1, Chars.LAST_WORN do
		local icon = GetInventoryItemTexture("player", slot)
		local item = icon and Chars.Pack(icon, 1, GetInventoryItemQuality("player", slot),
			GetInventoryItemLink("player", slot), GetInventoryItemID("player", slot))
		if item then
			n = n + 1
			items[n] = item
		end
	end
	mine().worn = { seen = time(), { size = n, items = items } }
end

-- The character's own bank. The account's shared bank is not any one character's.
local function saveBank(opening)
	if not (C_Bank and C_Bank.FetchPurchasedBankTabIDs and Enum.BankType) then return end
	local character = Enum.BankType.Character
	if C_Bank.CanViewBank and not C_Bank.CanViewBank(character) then return end
	local part, any = { seen = time() }, false
	for _, bag in ipairs(C_Bank.FetchPurchasedBankTabIDs(character) or {}) do
		local size = C_Container.GetContainerNumSlots(bag) or 0
		if size > 0 then
			part[#part + 1] = readBag(bag, size)
			any = any or next(part[#part].items) ~= nil
		end
	end
	-- A bank that looks empty as it opens may not have reached the game yet: the copy stays until
	-- the bank changes while it is open.
	if #part > 0 and (any or not (opening and mine().bank)) then mine().bank = part end
end

local function saveMoney() mine().money = GetMoney() or 0 end

local onEvent = {
	BAG_UPDATE_DELAYED = function()
		saveBags()
		if atBank then saveBank() end
	end,
	PLAYER_EQUIPMENT_CHANGED = saveWorn,
	PLAYER_MONEY = saveMoney,
	PLAYER_LEVEL_UP = function(level)
		who.level = level or who.level
		mine()
	end,
	BANKFRAME_OPENED = function()
		atBank = true
		saveBank(true)
	end,
	PLAYERBANKSLOTS_CHANGED = function() if atBank then saveBank() end end,
	BANKFRAME_CLOSED = function() atBank = false end,
}

-- After the setting changes: saves everything again, or forgets this character.
function Chars.Sync()
	if not me then return end
	if saving() then
		saveBags(); saveWorn(); saveMoney()
	elseif not db.bags.others then
		store.chars[me] = nil
		Chars.Hide()
	end
end

-- A text the game gave, unless it is one of the values it keeps addons from reading.
local function text(v)
	if issecretvalue and issecretvalue(v) then return nil end
	return type(v) == "string" and v ~= "" and v or nil
end

-- Bags.lua calls this at login, once the saved files are read; its Sync then saves the first copy.
function Chars.Start(settings)
	db = settings
	ForeverTouchCharacters = Chars.Normalize(ForeverTouchCharacters)
	store = ForeverTouchCharacters
	-- On Forever a character has a surname, which UnitName gives second (NameUtil.lua, Camelot).
	local name, surname = UnitName("player")
	name, surname = text(name), text(surname)
	me = text(UnitGUID("player"))
	if not name or not me then me = nil return end
	who = { name = surname and name .. " " .. surname or name,
		class = select(2, UnitClass("player")), level = UnitLevel("player") or 0 }
	local events = CreateFrame("Frame")
	for event in pairs(onEvent) do events:RegisterEvent(event) end
	events:SetScript("OnEvent", function(_, event, ...)
		if saving() then onEvent[event](...) elseif event == "BANKFRAME_CLOSED" then atBank = false end
	end)
end

-- The panel ----------------------------------------------------------------------------------

Chars.LINE_H = 40 -- a character in the list, for a finger
local LINE_GAP = 4
local HEADER_H, TABS_H, FOOTER_H = Bags.EDGE + Bags.TOOL + 6, Bags.ROW_H, 34

local window        -- the bag window under the panel
local panel         -- our frame
local shownId       -- the character on view, or nil for the list
local shownPart     -- "bags", "bank" or "worn"
local page = 1      -- of the list
local forgetting = false -- "Forget" was tapped once
local lines, slots = {}, {}

local render

local function when(t) return date("%Y-%m-%d %H:%M", t) end

local function showItemTip(b)
	if not b.link or not GameTooltip or GameTooltip:IsForbidden() then return end
	-- On the side with more room.
	local x = b:GetRect()
	local onRight = x and x * b:GetEffectiveScale() > UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
	GameTooltip:SetOwner(b, onRight and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink(b.link)
	GameTooltip:Show()
end

local function hideItemTip(b)
	if GameTooltip and not GameTooltip:IsForbidden() and GameTooltip:GetOwner() == b then GameTooltip:Hide() end
end

-- A slot with the same regions Bags.PaintSlot draws on Blizzard's item buttons.
local function slotButton(i)
	if slots[i] then return slots[i] end
	local b = CreateFrame("Button", nil, panel)
	b:SetSize(Bags.SLOT, Bags.SLOT)
	b.icon = b:CreateTexture(nil, "BORDER")
	b.icon:SetAllPoints()
	b.IconBorder = b:CreateTexture(nil, "OVERLAY")
	b.IconBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
	b.IconBorder:SetAllPoints()
	b.Count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	b.Count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -5, 2)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
	b:GetHighlightTexture():SetBlendMode("ADD")
	b:RegisterForClicks("AnyUp")
	b:SetScript("OnEnter", showItemTip)
	b:SetScript("OnClick", showItemTip)
	b:SetScript("OnLeave", hideItemTip)
	slots[i] = b
	return b
end

local function textButton(label, w, onClick)
	local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	b:SetSize(w, Bags.TOOL)
	b:SetText(label)
	b:RegisterForClicks("AnyUp") -- the launcher turns a slow tap into a right click
	b:SetScript("OnClick", onClick)
	return b
end

local function classColor(c)
	local color = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
	if color then return color.r, color.g, color.b end
	return 1, 1, 1
end

local function nameOf(c) return c.level > 0 and L.CHARS_LEVEL:format(c.name, c.level) or c.name end

local function lineButton(i)
	if lines[i] then return lines[i] end
	local b = CreateFrame("Button", nil, panel)
	b:SetHeight(Chars.LINE_H)
	local back = b:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(1, 1, 1, 0.08)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
	b:GetHighlightTexture():SetBlendMode("ADD")
	b.money = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.money:SetPoint("RIGHT", b, "RIGHT", -8, 0)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -5)
	b.name:SetPoint("RIGHT", b.money, "LEFT", -8, 0)
	b.name:SetJustifyH("LEFT")
	b.name:SetWordWrap(false)
	b.seen = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	b.seen:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 8, 5)
	b:RegisterForClicks("AnyUp")
	b:SetScript("OnClick", function()
		shownId, shownPart, forgetting = b.id, "bags", false
		render()
	end)
	lines[i] = b
	return b
end

local function build()
	panel = CreateFrame("Frame", "ForeverTouchCharactersPanel", window, "TooltipBackdropTemplate")
	panel:EnableMouse(true) -- taps must not reach the bags underneath
	panel:SetClampedToScreen(true)
	panel:SetBackdropColor(0, 0, 0, 1)
	panel:SetBackdropBorderColor(1, 1, 1, 1)
	local dark = panel:CreateTexture(nil, "BACKGROUND")
	dark:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
	dark:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 4)
	dark:SetColorTexture(0.03, 0.03, 0.03, 1)

	-- The portrait, where the bag window has it: back to this character's own bags.
	local own = Bags.ToolButton(panel, nil, function() Chars.Hide() end)
	own:SetPoint("TOPLEFT", panel, "TOPLEFT", Bags.ToolX(1), -Bags.EDGE)
	own.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	own.lit:Show()
	panel.own = own
	panel.back = Bags.ToolButton(panel, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up", function()
		shownId, forgetting = nil, false
		render()
	end)
	panel.back:SetPoint("TOPLEFT", panel, "TOPLEFT", Bags.ToolX(2), -Bags.EDGE)
	panel.close = Bags.ToolButton(panel, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", function() Chars.Hide() end)
	panel.close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Bags.ToolX(1), -Bags.EDGE)
	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Bags.ToolX(2), -Bags.EDGE)
	title:SetHeight(Bags.TOOL)
	title:SetWordWrap(false)
	panel.title = title

	panel.tabs = {}
	for i, part in ipairs(Chars.PARTS) do
		local b = textButton(L["CHARS_" .. part:upper()], 72, function()
			shownPart, forgetting = part, false
			render()
		end)
		b:SetPoint("TOPLEFT", panel, "TOPLEFT", Bags.PAD + (i - 1) * 76, -(HEADER_H - 2))
		panel.tabs[part] = b
	end
	panel.forget = textButton(L.CHARS_FORGET, 88, function()
		if not forgetting then
			forgetting = true
		else
			store.chars[shownId] = nil
			shownId, forgetting = nil, false
		end
		render()
	end)
	panel.forget:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Bags.PAD, -(HEADER_H - 2))

	panel.seen = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	panel.seen:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", Bags.PAD, 12)
	panel.money = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.money:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -Bags.PAD, 12)
	panel.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	panel.empty:SetPoint("LEFT", panel, "LEFT", 24, 0)
	panel.empty:SetPoint("RIGHT", panel, "RIGHT", -24, 0)

	-- The list's pages, only when the characters do not fit.
	local function turn(dir) return function() page = page + dir; render() end end
	panel.less = textButton("<", 44, turn(-1))
	panel.less:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", Bags.PAD, 4)
	panel.more = textButton(">", 44, turn(1))
	panel.more:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -Bags.PAD, 4)
	panel.page = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.page:SetPoint("BOTTOM", panel, "BOTTOM", 0, 14)
end

-- Sizes the panel (w, h in its own units at scale s) and lays it over the bag window: from the
-- window's corner nearest the screen's, never smaller than the window, so nothing shows behind.
local function cover(w, h, s)
	local ws = window:GetScale()
	local l, b, ww, wh = window:GetRect()
	if not l then
		l, b = 0, 0
		ww, wh = window:GetWidth(), window:GetHeight()
	end
	local W, H = UIParent:GetSize()
	local corner = Layout.AnchorFromRect(l * ws, b * ws, ww * ws, wh * ws, W, H).point
	panel:SetScale(s / ws)
	panel:SetSize(math.max(w, ww * ws / s), math.max(h, wh * ws / s))
	panel:ClearAllPoints()
	panel:SetPoint(corner, window, corner, 0, 0)
	local top = (window.CloseButton and window.CloseButton:GetFrameLevel() or window:GetFrameLevel() + 20) + 10
	panel:SetFrameLevel(top)
	for _, child in ipairs({ panel:GetChildren() }) do
		if child ~= panel.NineSlice then child:SetFrameLevel(top + 2) end -- the panel's own background
	end
end

local function screen()
	local W, H = UIParent:GetSize()
	return W - 2 * Bags.EDGE, H - Bags.BOTTOM - Bags.EDGE
end

local function renderList()
	local others = Chars.Sorted(store.chars, me)
	local _, maxH = screen()
	local s = window:GetScale()
	local w = Bags.Size(1, db.bags.columns, 0, 0)
	local pitch = Chars.LINE_H + LINE_GAP
	local fits = math.max(1, math.floor((maxH / s - HEADER_H - FOOTER_H) / pitch))
	local pages = math.max(1, math.ceil(#others / fits))
	page = math.max(1, math.min(page, pages))
	local first = (page - 1) * fits
	local n = math.min(fits, #others - first)
	cover(w, HEADER_H + math.max(n, 2) * pitch + (pages > 1 and FOOTER_H or Bags.PAD), s)
	for i = 1, n do
		local b, c = lineButton(i), others[first + i].char
		b.id = others[first + i].id
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", panel, "TOPLEFT", Bags.PAD, -(HEADER_H + (i - 1) * pitch))
		b:SetPoint("RIGHT", panel, "RIGHT", -Bags.PAD, 0)
		b.name:SetText(nameOf(c))
		b.name:SetTextColor(classColor(c))
		b.seen:SetText(c.bags and L.CHARS_SEEN:format(when(c.bags.seen)) or "")
		b.money:SetText(GetMoneyString(c.money, true))
		b:SetFrameLevel(panel:GetFrameLevel() + 2)
		b:Show()
	end
	panel.title:SetText(L.CHARS_TITLE)
	panel.title:SetTextColor(1, 0.82, 0)
	panel.empty:SetText(#others == 0 and L.CHARS_NONE or "")
	panel.less:SetShown(pages > 1)
	panel.more:SetShown(pages > 1)
	panel.less:SetEnabled(page > 1)
	panel.more:SetEnabled(page < pages)
	panel.page:SetText(pages > 1 and page .. "/" .. pages or "")
	return n
end

local function renderCharacter(c)
	local part = c[shownPart]
	local total = 0
	for _, bag in ipairs(part or {}) do total = total + bag.size end
	local maxW, maxH = screen()
	local above = HEADER_H + TABS_H
	local plan = Bags.Plan(total, db.bags.columns, window:GetScale(), above, FOOTER_H, maxW, maxH)
	cover(plan.width, plan.height, plan.scale)
	local i = 0
	for _, bag in ipairs(part or {}) do
		local color = Bags.FamilyColor(bag.kind)
		for slot = 1, bag.size do
			i = i + 1
			local b = slotButton(i)
			local icon, count, quality, link = Chars.Unpack(bag.items[slot])
			b.link = link
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", panel, "TOPLEFT", Bags.Cell(i, plan.columns, above))
			b:SetFrameLevel(panel:GetFrameLevel() + 2)
			Bags.PaintSlot(b, icon, count, quality, color)
			b:Show()
		end
	end
	panel.title:SetText(nameOf(c))
	panel.title:SetTextColor(classColor(c))
	panel.seen:SetText(part and L.CHARS_SEEN:format(when(part.seen)) or "")
	panel.money:SetText(GetMoneyString(c.money, true))
	panel.empty:SetText(total > 0 and "" or shownPart == "bank" and L.CHARS_NO_BANK or L.CHARS_NOTHING)
	panel.forget:SetText(forgetting and L.CHARS_SURE or L.CHARS_FORGET)
	for name, b in pairs(panel.tabs) do b:SetEnabled(name ~= shownPart) end
	return i
end

function render()
	local c = shownId and store.chars[shownId]
	if not c then shownId = nil end
	local one = c ~= nil
	panel.back:SetShown(one)
	panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", Bags.ToolX(one and 3 or 2), -Bags.EDGE)
	panel.forget:SetShown(one)
	for _, b in pairs(panel.tabs) do b:SetShown(one) end
	SetPortraitTexture(panel.own.icon, "player")
	local usedLines, usedSlots = 0, 0
	if one then
		panel.less:Hide()
		panel.more:Hide()
		panel.page:SetText("")
		usedSlots = renderCharacter(c)
	else
		panel.seen:SetText("")
		panel.money:SetText("")
		usedLines = renderList()
	end
	for i = usedLines + 1, #lines do lines[i]:Hide() end
	for i = usedSlots + 1, #slots do slots[i]:Hide() end
end

function Chars.Hide()
	if panel then panel:Hide() end
	shownId, page, forgetting = nil, 1, false
end

-- The portrait in the bag window's header.
function Chars.Toggle(bagWindow)
	if not store then return end
	window = bagWindow
	if not panel then build()
	elseif panel:IsShown() then Chars.Hide() return end
	panel:Show()
	render()
end

-- The bag window changed its size or place.
function Chars.Refresh()
	if panel and panel:IsShown() and window:IsShown() then render() end
end

return ns
