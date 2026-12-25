-- ForeverTouch: every bag in one window, laid out like Bagnon's and sized for a finger. Own code:
-- Bagnon and BagBrother 12.1.20 (All Rights Reserved) were read only for how they behave.
--
-- The window is Blizzard's own combined bag window (ContainerFrameCombinedBags, the combinedBags
-- setting; Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua), not a new one with new buttons as
-- Bagnon does. Blizzard keeps opening and closing it (bag key, merchant, mail, bank, trade) and its
-- item buttons keep using, equipping, selling and sending items, so none of that runs from addon
-- code and nothing can be blamed on it in combat. After Blizzard lays the window out, this file
-- puts its pieces in other places. Three rules keep it that way:
--   * never write a field on a Blizzard frame or table (our own data lives in local tables);
--   * never call Blizzard's Lua functions or methods that write (Update, UpdateItemLayout,
--     ToggleAllBags, CloseAllBags...): only the game's own widget methods, and reads;
--   * hook with hooksecurefunc and HookScript only.
-- Two bags are not in that window with touch: the reagent bag and the keyring, which Blizzard shows
-- in small windows of their own. Their slots are our own buttons, made from Blizzard's item button
-- template inside frames that carry the bag's number, as Bagnon does: the template's click reads
-- the bag from there and runs Blizzard's code. No field is written on those buttons either.
local _, ns = ...
local Layout = ns.Layout
local L = ns.Locale.For(GetLocale and GetLocale() or "enUS")

local Bags = {}
ns.Bags = Bags

-- Settings and layout math (no frames, tested outside the game) -----------------------

Bags.MIN_SCALE, Bags.MAX_SCALE, Bags.SCALE_STEP = 0.8, 2.0, 0.1
Bags.MIN_COLUMNS, Bags.MAX_COLUMNS = 8, 20
Bags.LAST_BAG = 4 -- the combined window holds the backpack (0) and the four bags
Bags.REAGENT_BAG = 5 -- ContainerFrame.lua ContainerFrame_IsReagentBag

-- In the window's own units. Slots are Blizzard's 37; at the default scale one is about 5 mm wide
-- on the user's phone (88 units are about 9 mm, Layout.lua). Bagnon also has 10 columns by default.
Bags.SLOT, Bags.GAP, Bags.PAD = 37, 4, 10
Bags.TOOL, Bags.TOOL_GAP = 32, 4 -- the round of buttons on top
Bags.ROW_H = 40                  -- the row of bags and the row of sizes, when open
Bags.EDGE = 8                    -- free space kept to the screen's edges and to the ring
Bags.BOTTOM = 90                 -- clear of the experience bar and the row that opens over it

Bags.DEFAULTS = {
	on = true,
	scale = 1.3,
	columns = 10,
	row = false,     -- the row with the equipped bags
	hidden = {},     -- bags left out of the window: bag (0-5) or "keys" -> true
	others = true,   -- save this character's items and show the other characters' (Characters.lua)
	anchor = "auto", -- "auto": beside the ring; an anchor table once the player drags the window
}
Layout.DEFAULTS.bags = Bags.DEFAULTS

local function number(v, lo, hi, default)
	if type(v) ~= "number" or v ~= v then return default end
	return Layout.Clamp(v, lo, hi)
end

function Bags.Normalize(t)
	local out = Layout.Copy(Bags.DEFAULTS)
	if type(t) ~= "table" then return out end
	if type(t.on) == "boolean" then out.on = t.on end
	if type(t.row) == "boolean" then out.row = t.row end
	if type(t.others) == "boolean" then out.others = t.others end
	out.scale = number(t.scale, Bags.MIN_SCALE, Bags.MAX_SCALE, out.scale)
	out.columns = math.floor(number(t.columns, Bags.MIN_COLUMNS, Bags.MAX_COLUMNS, out.columns))
	if type(t.hidden) == "table" then
		for bag = 0, Bags.REAGENT_BAG do
			if t.hidden[bag] == true then out.hidden[bag] = true end
		end
		if t.hidden.keys == true then out.hidden.keys = true end
	end
	if type(t.anchor) == "table" then out.anchor = Layout.ValidAnchor(t.anchor, nil) or "auto" end
	-- What the game's combinedBags setting was before we turned it on, to give it back.
	if t.before == "0" then out.before = "0" end
	return out
end

-- Window size for n slots; above and below are what the header and the money row take.
function Bags.Size(n, columns, above, below)
	local pitch = Bags.SLOT + Bags.GAP
	local rows = math.max(1, math.ceil(n / columns))
	return columns * pitch - Bags.GAP + 2 * Bags.PAD, above + rows * pitch - Bags.GAP + below, rows
end

-- The columns and scale that fit on the screen: when the window is too tall it gets more columns
-- first and only then a smaller scale. maxW and maxH are in screen units.
function Bags.Plan(n, columns, scale, above, below, maxW, maxH)
	local w, h, rows = Bags.Size(n, columns, above, below)
	while h * scale > maxH and rows > 1 and columns < Bags.MAX_COLUMNS do
		local wider = Bags.Size(n, columns + 1, above, below)
		if wider * scale > maxW then break end
		columns = columns + 1
		w, h, rows = Bags.Size(n, columns, above, below)
	end
	-- Cut to two decimals, the most the sizes row shows.
	local fit = math.floor(math.min(maxW / w, maxH / h) * 100) / 100
	return { columns = columns, rows = rows, width = w, height = h, scale = math.min(scale, fit) }
end

-- Top-left corner of slot i (1, 2, ...) from the window's top-left corner: left to right, then
-- down, as Bagnon does.
function Bags.Cell(i, columns, above)
	local pitch = Bags.SLOT + Bags.GAP
	return Bags.PAD + ((i - 1) % columns) * pitch, -(above + math.floor((i - 1) / columns) * pitch)
end

-- Where a window of width w goes while the player has not dragged it: left of the ring, else right
-- of it, else at the right edge. panelRight is the right edge of an open merchant, mail or bank
-- window; the bags move clear of it, over the ring if they have to.
function Bags.AutoX(w, screenW, ringLeft, ringRight, panelRight)
	local edge = Bags.EDGE
	local last = screenW - edge - w
	local x = ringLeft and ringLeft - edge - w or last
	if x < edge and ringRight then x = ringRight + edge end
	if panelRight and x < panelRight + edge then x = panelRight + edge end
	return math.max(edge, math.min(x, last))
end

-- Free slots of special bags (quiver, soul bag, herbs...) are tinted by the bag's family, as Bagnon
-- tints them; the colours are ours. A family not listed gets a plain gold.
Bags.FAMILY_COLORS = {
	[1] = { 0.85, 0.65, 0.35 }, [2] = { 0.85, 0.65, 0.35 }, -- quiver, ammo pouch
	[4] = { 0.60, 0.30, 0.90 },                             -- soul bag
	[8] = { 0.75, 0.45, 0.20 },                             -- leatherworking
	[32] = { 0.25, 0.80, 0.30 },                            -- herbs
	[64] = { 0.30, 0.60, 1.00 },                            -- enchanting
	[128] = { 0.90, 0.75, 0.20 },                           -- engineering
	[1024] = { 0.65, 0.65, 0.70 },                          -- mining
}
Bags.FAMILY_COLORS.keys = { 0.90, 0.75, 0.20 }     -- the keyring and the reagent bag have no family
Bags.FAMILY_COLORS.reagents = { 0.20, 0.75, 0.70 }  -- of their own in the game
local OTHER_FAMILY = { 0.90, 0.80, 0.30 }
function Bags.FamilyColor(family)
	if not family or family == 0 then return nil end
	return Bags.FAMILY_COLORS[family] or OTHER_FAMILY
end

-- Slots of the keyring to show, for its size and its last slot with a key: rows of four with at
-- least one free slot, as the game's own keyring grows, and none without keys, as Bagnon does.
function Bags.KeySlots(size, last)
	if last == 0 then return 0 end
	return math.min(size, last + 4 - last % 4)
end

-- The window ----------------------------------------------------------------------

local db             -- ForeverTouchDB
local window         -- ContainerFrameCombinedBags
local parts          -- our frames inside it
local plan           -- the last Bags.Plan
local skinned = false
local dragging = false
local searching = false
local sizing = false -- the row with size and columns is open
local clamped = false -- whether Blizzard keeps the window inside the screen
local gameSetting    -- combinedBags as it was before we turned it on ("0"), kept in db.bags.before
local tints = setmetatable({}, { __mode = "k" }) -- item button -> our texture on it
local keyring        -- the keyring's bag number, or nil when the game has no keyring
local extraBags = {} -- the bags Blizzard's window leaves out: the reagent bag, then the keyring
local extras = {}    -- extra bag -> { frame = with the bag's number, shown = slots on screen, slot -> button }
local tucked = {}    -- Blizzard's small window of an extra bag -> true while it is out of sight

-- The editor window's Bags tab (Core.lua) sets Bags.OnChange to refresh its rows when the window's
-- own buttons change a setting, so the window, the tab and /ft bags show the same values.
local function changed()
	if Bags.OnChange then Bags.OnChange() end
end

local function say(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForeverTouch|r: " .. msg)
end

local function gamepadStyle()
	return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() or false
end

-- Bagnon's core. When the player has it, the bags are Bagnon's.
local function bagnonLoaded()
	return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("BagBrother") or false
end

-- In the game's gamepad style the window is left as Blizzard draws it: there it has the bags inside
-- the grid and its own pad navigation and button hints.
local function active()
	return window ~= nil and db ~= nil and db.enabled and db.bags.on and not gamepadStyle() and not bagnonLoaded()
end

-- The window has no protected parts in Blizzard's source, so moving it in combat is allowed. This
-- is a safety net in case another addon puts one inside.
local function blocked()
	return InCombatLockdown() and window:IsProtected()
end

-- The keyring's number changes between versions of the game, so settings call it "keys".
local function hideKey(bag) return bag == keyring and "keys" or bag end

local function slotsIn(bag)
	local size = C_Container.GetContainerNumSlots(bag) or 0
	if bag ~= keyring then return size end
	local last = 0
	for slot = 1, size do
		if C_Container.GetContainerItemInfo(bag, slot) then last = slot end
	end
	return Bags.KeySlots(size, last)
end

-- What tints a bag's free slots: its family's number, "keys", "reagents" or nil.
local function kindOf(bag)
	if bag == keyring then return "keys" end
	local family = select(2, C_Container.GetContainerNumFreeSlots(bag))
	if family and family ~= 0 then return family end
	return bag == Bags.REAGENT_BAG and "reagents" or nil
end

-- Every bag the character carries, in the window's order: { bag, size, kind }. Characters.lua
-- saves them.
function Bags.Held()
	local list = {}
	local function add(bag)
		local size = slotsIn(bag)
		if size > 0 then list[#list + 1] = { bag = bag, size = size, kind = kindOf(bag) } end
	end
	for bag = 0, Bags.LAST_BAG do add(bag) end
	for _, bag in ipairs(extraBags) do add(bag) end
	return list
end

-- Blizzard's pieces we move or hide, with where they were, to put them back.
local before = {}
local function remember(region)
	if before[region] then return end
	local s = { shown = region:IsShown(), w = region:GetWidth(), h = region:GetHeight() }
	for i = 1, region:GetNumPoints() do s[i] = { region:GetPoint(i) } end
	before[region] = s
end

local function putAway(region)
	if not region then return end
	remember(region)
	region:Hide()
end

local function putAt(region, w, h, ...)
	if not region then return end
	remember(region)
	region:ClearAllPoints()
	region:SetPoint(...)
	region:SetSize(w, h)
end

local function putBack()
	for region, s in pairs(before) do
		region:ClearAllPoints()
		for _, p in ipairs(s) do region:SetPoint(unpack(p)) end
		region:SetSize(s.w, s.h)
		if s.shown ~= nil then region:SetShown(s.shown) end
	end
	before = {}
end

-- The invisible button Blizzard lays over the title to open the bag menu: it would take the drags.
local function titleRouter()
	for _, child in ipairs({ window:GetChildren() }) do
		if child.routeToSibling == "PortraitButton" then return child end
	end
end

local QUICKSLOT = "Interface\\Buttons\\UI-Quickslot2"

local function toolButton(parent, icon, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(Bags.TOOL, Bags.TOOL)
	b:RegisterForClicks("AnyUp")
	local t = b:CreateTexture(nil, "BORDER")
	t:SetAllPoints()
	t:SetTexture(icon)
	b.icon = t
	local border = b:CreateTexture(nil, "ARTWORK")
	border:SetTexture(QUICKSLOT)
	border:SetSize(Bags.TOOL * 64 / 37, Bags.TOOL * 64 / 37) -- Blizzard's border file is 64 for a 37 slot
	border:SetPoint("CENTER", 0, -1)
	local lit = b:CreateTexture(nil, "OVERLAY")
	lit:SetAllPoints()
	lit:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	lit:SetBlendMode("ADD")
	lit:Hide()
	b.lit = lit
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
	b:GetHighlightTexture():SetBlendMode("ADD")
	b:SetScript("OnClick", onClick)
	return b
end

Bags.ToolButton = toolButton

-- x of the header's button number i, from the left (or from the right with a minus sign).
local function toolX(i) return Bags.PAD + (i - 1) * (Bags.TOOL + Bags.TOOL_GAP) end
Bags.ToolX = toolX
local HEADER_RIGHT = 2 -- buttons to the right of the title
-- The buttons to its left, in Bagnon's order. Without the other characters the rest move up.
local HEADER = { "others", "menu", "row", "sort", "search" }
local function leftX(name)
	local i = 0
	for _, k in ipairs(HEADER) do
		if k ~= "others" or db.bags.others then i = i + 1 end
		if k == name then return toolX(i) end
	end
	return toolX(i + 1) -- the title, after the last one
end

-- The colour over a free slot of a special bag, or none.
local function tint(b, color)
	local t = tints[b]
	if color then
		if not t then
			t = b:CreateTexture(nil, "ARTWORK")
			t:SetPoint("TOPLEFT", 2, -2)
			t:SetPoint("BOTTOMRIGHT", -2, 2)
			tints[b] = t
		end
		t:SetColorTexture(color[1], color[2], color[3], 0.3)
		t:Show()
	elseif t then
		t:Hide()
	end
end

-- Draws an item, or a free slot (icon nil) tinted with color, on a button with the regions of
-- Blizzard's item buttons.
function Bags.PaintSlot(b, icon, count, quality, color)
	if icon then
		b.icon:SetTexture(icon)
		b.icon:SetTexCoord(0, 1, 0, 1)
	else
		b.icon:SetAtlas("bags-item-slot-blank", false, nil, true)
	end
	b.icon:Show()
	b.Count:SetText(count and count > 1 and tostring(count) or "")
	b.Count:Show()
	local good = icon and quality and quality > 1
	if good then
		local r, g, bl = C_Item.GetItemQualityColor(quality)
		b.IconBorder:SetVertexColor(r, g, bl)
	end
	b.IconBorder:SetShown(good or false)
	tint(b, not icon and color)
end

-- Space over the first row of slots.
local function headerHeight()
	local h = Bags.EDGE + Bags.TOOL + 6
	if db.bags.row then h = h + Bags.ROW_H end
	if sizing then h = h + Bags.ROW_H end
	return h
end

-- Blizzard's money row and, over the bottom edge, its row of followed currencies keep the places
-- Blizzard gives them (ContainerFrameTokenWatcherMixin:UpdateCurrencyFrames).
local function footerHeight()
	local h = 8 + (window.MoneyFrame and window.MoneyFrame:GetHeight() or 16) + 6
	local tokens = _G.BackpackTokenFrame
	if tokens and tokens:GetParent() == window and tokens:IsShown() then h = h + tokens:GetHeight() + 3 end
	return h
end

local function refreshRow()
	if not parts then return end
	for bag, b in pairs(parts.bags) do
		local slots = C_Container.GetContainerNumSlots(bag) or 0
		local icon = "Interface\\Icons\\INV_Misc_Bag_08"
		if bag == keyring then
			icon = "Interface\\Icons\\ui-hud-actionbar-keyring"
		elseif bag > 0 then
			icon = GetInventoryItemTexture("player", C_Container.ContainerIDToInventoryID(bag))
				or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
		end
		local hidden = db.bags.hidden[hideKey(bag)] and slots > 0
		b.icon:SetTexture(icon)
		b.icon:SetDesaturated(hidden or false)
		b.icon:SetAlpha(hidden and 0.4 or 1)
		b.lit:SetShown(slots > 0 and not hidden)
		b.count:SetText(slots > 0 and tostring(C_Container.GetContainerNumFreeSlots(bag) or 0) or "")
	end
end

local refresh -- lays the window out again after the player changes something in it

-- A bag in the row, as in Bagnon: a tap leaves its slots out of the window or brings them back; with
-- an item on the cursor it goes into that bag (or a new bag into that place); dragging it out takes
-- the bag off. Moving bags and items this way waits until combat ends.
local function onBagTap(b)
	local bag = b.bag
	if CursorHasItem() then
		if InCombatLockdown() then say(L.BAGS_COMBAT) return end
		if bag == keyring then
			-- Its first free slot, as Blizzard's keyring button does (PutKeyInKeyRing).
			for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
				if not C_Container.GetContainerItemInfo(bag, slot) then
					C_Container.PickupContainerItem(bag, slot)
					return
				end
			end
		elseif bag == 0 then
			PutItemInBackpack()
		else
			PutItemInBag(C_Container.ContainerIDToInventoryID(bag))
		end
		return
	end
	if (C_Container.GetContainerNumSlots(bag) or 0) == 0 then return end
	local key = hideKey(bag)
	db.bags.hidden[key] = not db.bags.hidden[key] or nil
	refresh()
	changed()
end

local function onBagDrag(b)
	if b.bag == 0 or b.bag == keyring then return end
	if InCombatLockdown() then say(L.BAGS_COMBAT) return end
	PickupBagFromSlot(C_Container.ContainerIDToInventoryID(b.bag))
end

-- A number between - and +, for half of the sizes row.
local function stepper(row, label, left, step)
	local half = CreateFrame("Frame", nil, row)
	half:SetSize(160, Bags.TOOL)
	half:SetPoint(left and "LEFT" or "RIGHT", row, left and "LEFT" or "RIGHT", 0, 0)
	local text = half:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("LEFT", half, "LEFT", 0, 0)
	text:SetText(label)
	local function button(sign, x, dir)
		local b = CreateFrame("Button", nil, half, "UIPanelButtonTemplate")
		b:SetSize(Bags.TOOL, Bags.TOOL)
		b:SetPoint("RIGHT", half, "RIGHT", x, 0)
		b:SetText(sign)
		b:SetScript("OnClick", function() step(dir) end)
		return b
	end
	half.more = button("+", 0, 1)
	half.less = button("-", -(Bags.TOOL + 38), -1)
	local value = half:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	value:SetPoint("CENTER", half, "RIGHT", -(Bags.TOOL + 19), 0)
	half.value = value
	return half
end

local function saveDrag()
	if not dragging then return end
	dragging = false
	window:StopMovingOrSizing()
	window:SetUserPlaced(false) -- the place is saved here, not in the game's own layout file
	local l, b, w, h = window:GetRect()
	if not l then return end
	local s = window:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local W, H = UIParent:GetSize()
	db.bags.anchor = Layout.AnchorFromRect(l * s, b * s, w * s, h * s, W, H)
end

local place

local function setSearching(on)
	searching = on
	local box = _G.BagItemSearchBox
	if box then
		if on then
			box:SetFocus()
		else
			box:SetText("")
			box:ClearFocus()
		end
	end
end

local function buildParts()
	parts = { bags = {} }
	-- The dark panel with a thin light edge that Bagnon has by default, drawn with Blizzard's
	-- tooltip border.
	local back = CreateFrame("Frame", nil, window, "TooltipBackdropTemplate")
	back:SetAllPoints(window)
	back:SetBackdropColor(0, 0, 0, 0.75)
	back:SetBackdropBorderColor(1, 1, 1, 1)
	parts.back = back

	-- The title: whose bags they are. Dragging it moves the window.
	local title = CreateFrame("Button", "ForeverTouchBagsTitle", window)
	title:SetPoint("TOPRIGHT", window, "TOPRIGHT", -toolX(HEADER_RIGHT + 1), -Bags.EDGE)
	title:SetHeight(Bags.TOOL)
	title:RegisterForDrag("LeftButton")
	title:SetScript("OnDragStart", function()
		if blocked() then return end
		dragging = true
		window:StartMoving()
	end)
	title:SetScript("OnDragStop", function() saveDrag(); place() end)
	local text = title:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	text:SetAllPoints()
	text:SetWordWrap(false)
	text:SetText(L.BAGS_TITLE:format(UnitName("player") or ""))
	parts.title = title

	-- Bagnon's portrait: what the other characters have (Characters.lua).
	parts.others = toolButton(window, nil, function() ns.Characters.Toggle(window) end)
	parts.others.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	parts.rowToggle = toolButton(window, "Interface\\Icons\\INV_Misc_Bag_08", function()
		db.bags.row = not db.bags.row
		refresh()
		changed()
	end)
	-- Blizzard's own sort button goes between these two (placeSearch).
	parts.search = toolButton(window, "Interface\\Icons\\INV_Misc_Spyglass_03", function()
		setSearching(not searching)
		refresh()
	end)
	parts.sizeToggle = toolButton(window, "Interface\\Icons\\INV_Misc_Gear_01", function()
		sizing = not sizing
		refresh()
	end)
	parts.sizeToggle:SetPoint("TOPRIGHT", window, "TOPRIGHT", -toolX(2), -Bags.EDGE)

	local row = CreateFrame("Frame", nil, window)
	row:SetHeight(Bags.ROW_H)
	parts.row = row
	local inRow = {}
	for bag = 0, Bags.LAST_BAG do inRow[#inRow + 1] = bag end
	for _, bag in ipairs(extraBags) do inRow[#inRow + 1] = bag end
	for i, bag in ipairs(inRow) do
		local b = toolButton(row, nil, onBagTap)
		b.bag = bag
		b:SetPoint("LEFT", row, "LEFT", (i - 1) * (Bags.TOOL + 8), 0)
		b:RegisterForDrag("LeftButton")
		b:SetScript("OnDragStart", onBagDrag)
		b:SetScript("OnReceiveDrag", onBagTap)
		local count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
		count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
		b.count = count
		parts.bags[bag] = b
	end

	local sizes = CreateFrame("Frame", nil, window)
	sizes:SetHeight(Bags.ROW_H)
	parts.sizes = sizes
	-- Both step from what is on screen, which can differ from the setting when it would not fit.
	parts.scale = stepper(sizes, L.BAGS_SIZE, true, function(dir)
		db.bags.scale = Layout.StepValue(plan and plan.scale or db.bags.scale, dir, Bags.SCALE_STEP, Bags.MIN_SCALE, Bags.MAX_SCALE)
		refresh()
		changed()
	end)
	parts.columns = stepper(sizes, L.BAGS_COLUMNS, false, function(dir)
		db.bags.columns = Layout.Clamp((plan and plan.columns or db.bags.columns) + dir, Bags.MIN_COLUMNS, Bags.MAX_COLUMNS)
		refresh()
		changed()
	end)
end

local function placeRow(row, shown, y)
	row:SetShown(shown)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", window, "TOPLEFT", Bags.PAD, -y)
	row:SetPoint("TOPRIGHT", window, "TOPRIGHT", -Bags.PAD, -y)
	return shown and y + Bags.ROW_H or y
end

-- Blizzard's window becomes ours to look at: its metal frame, background and title are hidden, its
-- bag menu (which bag gets what, what the sort skips) and close button move to the header.
local function skin()
	if not parts then buildParts() end
	if not skinned then
		skinned = true
		putAway(window.NineSlice)
		putAway(window.Bg)
		putAway(window.TitleContainer)
		putAway(titleRouter())
		local size = Bags.TOOL
		local portrait = window.PortraitContainer and window.PortraitContainer.portrait
		putAt(portrait, size, size, "TOPLEFT", window, "TOPLEFT", leftX("menu"), -Bags.EDGE)
		if portrait then putAt(window.PortraitButton, size, size, "CENTER", portrait, "CENTER", 0, 0) end
		putAt(window.CloseButton, size, size, "TOPRIGHT", window, "TOPRIGHT", -toolX(1), -Bags.EDGE)
		-- Blizzard shows and hides these two itself, so only their place and size are put back.
		for _, region in ipairs({ _G.BagItemSearchBox or false, _G.BagItemAutoSortButton or false }) do
			if region then remember(region); before[region].shown = nil end
		end
		clamped = window:IsClampedToScreen()
		window:SetClampedToScreen(true)
		parts.back:Show()
		for _, k in ipairs({ "title", "rowToggle", "search", "sizeToggle" }) do parts[k]:Show() end
	end
	-- Beside Blizzard's own pieces in depth, whatever level the window was raised to.
	if window.Bg then parts.back:SetFrameLevel(window.Bg:GetFrameLevel()) end
	local top = window.CloseButton and window.CloseButton:GetFrameLevel() or window:GetFrameLevel() + 20
	for _, k in ipairs({ "title", "others", "rowToggle", "search", "sizeToggle", "row", "sizes" }) do parts[k]:SetFrameLevel(top) end
	-- The header's left side, which depends on whether the other characters' button is there.
	local function at(region, name)
		region:ClearAllPoints()
		region:SetPoint("TOPLEFT", window, "TOPLEFT", leftX(name), -Bags.EDGE)
	end
	at(parts.others, "others")
	parts.others:SetShown(db.bags.others)
	SetPortraitTexture(parts.others.icon, "player")
	local portrait = window.PortraitContainer and window.PortraitContainer.portrait
	if portrait then at(portrait, "menu") end
	at(parts.rowToggle, "row")
	at(parts.search, "search")
	parts.title:SetPoint("TOPLEFT", window, "TOPLEFT", leftX("title"), -Bags.EDGE)
end

local function unskin()
	if not skinned then return end
	skinned = false
	putBack()
	for _, k in ipairs({ "back", "title", "others", "rowToggle", "search", "sizeToggle", "row", "sizes" }) do parts[k]:Hide() end
	for _, t in pairs(tints) do t:Hide() end
	for _, e in pairs(extras) do e.frame:Hide() end
	for small in pairs(tucked) do small:SetAlpha(1) end
	tucked = {}
	ns.Characters.Hide()
	local box = _G.BagItemSearchBox
	if box then box:SetAlpha(1); box:EnableMouse(true) end
	window:SetClampedToScreen(clamped)
end

-- Blizzard puts its search box and sort button back in its own places on every update.
local function placeSearch()
	if not skinned or not active() or blocked() then return end
	local box, sort = _G.BagItemSearchBox, _G.BagItemAutoSortButton
	if box and box:GetParent() == window then
		-- Over the title while searching, as Bagnon does. It is made invisible instead of hidden:
		-- hiding it makes Blizzard clear the search each time.
		box:ClearAllPoints()
		box:SetPoint("LEFT", window, "TOPLEFT", leftX("title") + 6, -(Bags.EDGE + Bags.TOOL / 2))
		box:SetPoint("RIGHT", window, "TOPRIGHT", -toolX(HEADER_RIGHT + 1), -(Bags.EDGE + Bags.TOOL / 2))
		box:SetHeight(26)
		box:SetAlpha(searching and 1 or 0)
		box:EnableMouse(searching)
	end
	if sort and sort:GetParent() == window then
		sort:ClearAllPoints()
		sort:SetPoint("TOPLEFT", window, "TOPLEFT", leftX("sort"), -Bags.EDGE)
		sort:SetSize(Bags.TOOL, Bags.TOOL)
	end
	parts.title:SetShown(not searching)
	parts.search.lit:SetShown(searching)
end

-- Free slots look plain, as in Bagnon (Forever draws the bag's own icon in each one), and those of
-- special bags are tinted.
local function paintSlots()
	if not skinned or not active() then return end
	local colors = {}
	for _, b in ipairs(window.Items or {}) do
		local bag, empty = b:GetBagID(), not b.hasItem
		if colors[bag] == nil then
			colors[bag] = Bags.FamilyColor(select(2, C_Container.GetContainerNumFreeSlots(bag))) or false
		end
		if empty and b.EmptyBagIcon then b.EmptyBagIcon:Hide() end
		tint(b, empty and colors[bag])
	end
end

-- A slot of the reagent bag or the keyring: Blizzard's item button template in a frame with the
-- bag's number. The template's click, drag and tooltip read bag and slot from those numbers.
local function extraButton(bag, slot)
	local e = extras[bag]
	if e[slot] then return e[slot] end
	local b = CreateFrame("ItemButton", nil, e.frame, "ContainerFrameItemButtonTemplate")
	b:SetID(slot)
	b.IconQuestTexture:Hide()
	b.NewItemTexture:Hide()
	b.BattlepayItemTexture:Hide()
	e[slot] = b
	return b
end

local function paintExtras()
	if not skinned or not active() then return end
	for _, bag in ipairs(extraBags) do
		local e = extras[bag]
		local color = Bags.FamilyColor(kindOf(bag))
		for slot = 1, e and e.shown or 0 do
			local b, info = e[slot], C_Container.GetContainerItemInfo(bag, slot)
			Bags.PaintSlot(b, info and info.iconFileID, info and info.stackCount, info and info.quality, color)
			b.icon:SetDesaturated(info and info.isLocked or false) -- in the player's hand
			b.searchOverlay:SetShown(info and info.isFiltered or false)
		end
	end
end

local function shownSlots(bag) return db.bags.hidden[hideKey(bag)] and 0 or slotsIn(bag) end

-- Adds the extra bags' slots after Blizzard's to the list of buttons to lay out.
local function addExtras(list)
	for _, bag in ipairs(extraBags) do
		local e = extras[bag]
		if not e then
			e = { frame = CreateFrame("Frame", nil, window), shown = 0 }
			e.frame:SetID(bag)
			e.frame:SetPoint("TOPLEFT", window, "TOPLEFT", 0, 0)
			e.frame:SetSize(1, 1)
			extras[bag] = e
		end
		local n = shownSlots(bag)
		-- As high as Blizzard's own item buttons, whatever level the window was raised to.
		local item = window.Items and window.Items[1]
		local level = item and item:GetFrameLevel() or window:GetFrameLevel() + 6
		e.frame:SetFrameLevel(level)
		e.frame:Show()
		for slot = 1, n do
			local b = extraButton(bag, slot)
			b:SetFrameLevel(level)
			b:Show()
			list[#list + 1] = { button = b, bag = bag, slot = slot }
		end
		for slot = n + 1, #e do e[slot]:Hide() end
		e.shown = n
	end
end

-- Whether an extra bag shows more or fewer slots now (a new key, another bag).
local function extrasChanged()
	for _, bag in ipairs(extraBags) do
		if not extras[bag] or extras[bag].shown ~= shownSlots(bag) then return true end
	end
	return false
end

local function byPlace(a, b)
	if a.bag ~= b.bag then return a.bag < b.bag end
	return a.slot < b.slot
end

-- Runs after Blizzard's own layout of the item buttons: the same buttons, backpack first, left to
-- right and down, without the bags the player left out.
local function layout()
	if not active() then unskin() return end
	if blocked() then return end
	skin()
	local list = {}
	for _, b in ipairs(window.Items or {}) do
		local bag, slot = b:GetBagID(), b:GetID()
		-- Blizzard adds four locked slots to the backpack of accounts without an authenticator.
		local shown = not db.bags.hidden[bag] and slot <= (C_Container.GetContainerNumSlots(bag) or 0)
		if b:IsShown() ~= shown then b:SetShown(shown) end
		if shown then list[#list + 1] = { button = b, bag = bag, slot = slot } end
	end
	table.sort(list, byPlace)
	addExtras(list)
	if window.AddSlotsButton then window.AddSlotsButton:Hide() end

	local above = headerHeight()
	local W, H = UIParent:GetSize()
	plan = Bags.Plan(#list, db.bags.columns, db.bags.scale, above, footerHeight(),
		W - 2 * Bags.EDGE, H - Bags.BOTTOM - Bags.EDGE)
	for i, item in ipairs(list) do
		item.button:ClearAllPoints()
		item.button:SetPoint("TOPLEFT", window, "TOPLEFT", Bags.Cell(i, plan.columns, above))
	end
	window:SetSize(plan.width, plan.height)

	local y = placeRow(parts.row, db.bags.row, Bags.EDGE + Bags.TOOL + 2)
	placeRow(parts.sizes, sizing, y)
	parts.rowToggle.lit:SetShown(db.bags.row)
	parts.sizeToggle.lit:SetShown(sizing)
	parts.scale.value:SetText(Layout.ShortNumber(plan.scale))
	parts.columns.value:SetText(tostring(plan.columns))
	refreshRow()
	paintSlots()
	paintExtras()
end

-- A frame's left and right edges in screen units, or nil while it is hidden or has no place yet.
local function edges(frame)
	if not frame or not frame:IsShown() then return nil end
	local l, _, w = frame:GetRect()
	if not l then return nil end
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, (l + w) * s
end

-- Windows that open the bags from the left side of the screen.
local PANELS = { "BankFrame", "MerchantFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame", "GuildBankFrame" }

-- Runs after Blizzard anchors the open bags (UpdateContainerFrameAnchors).
function place()
	if not skinned or not plan or not active() or not window:IsShown() or blocked() then return end
	if dragging then
		-- Blizzard has just moved the window under the finger: end the drag where the bags belong.
		dragging = false
		window:StopMovingOrSizing()
		window:SetUserPlaced(false)
	end
	local s = plan.scale
	window:SetScale(s)
	window:ClearAllPoints()
	local a = db.bags.anchor
	if type(a) == "table" then
		window:SetPoint(a.point, UIParent, a.point, a.x / s, a.y / s)
		return
	end
	local W, H = UIParent:GetSize()
	local ringLeft, ringRight = edges(_G.ForeverTouchActions)
	local panel
	for _, name in ipairs(PANELS) do
		local l, r = edges(_G[name])
		if l and l < W / 2 then panel = math.max(panel or 0, r) end
	end
	local x = Bags.AutoX(plan.width * s, W, ringLeft, ringRight, panel)
	local y = math.max(Bags.EDGE, math.min(Bags.BOTTOM, H - Bags.EDGE - plan.height * s))
	window:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
end

-- Whether a window that opened the bags is on screen; closing it makes Blizzard close them all.
local function panelOpen()
	for _, name in ipairs(PANELS) do
		if _G[name] and _G[name]:IsShown() then return true end
	end
	return false
end

-- Blizzard also opens its small windows for the extra bags (at a merchant, with the key that opens
-- every bag, the key ring button). While ours shows those bags the small ones are moved out of
-- sight, not hidden: hiding them would run Blizzard's list of open bags from addon code. Runs
-- after Blizzard anchors the open bags. When our window closes they come back, unless a merchant
-- or a bank is about to close them: one left open and unseen would make Blizzard think the bags
-- are open and not open them at the next merchant.
local OFF = 200
local function tuck()
	local mineShown = active() and window:IsShown()
	local loose
	for i = 1, _G.NUM_CONTAINER_FRAMES or 0 do
		local small = _G["ContainerFrame" .. i]
		local bag = small and small:IsShown() and small:GetID()
		local e = bag and extras[bag]
		-- A keyring left out of our window can still be opened on its own with its button.
		if e and (mineShown and (bag ~= keyring or e.shown > 0) or tucked[small] and not mineShown and panelOpen()) then
			tucked[small] = true
			small:SetAlpha(0)
			small:ClearAllPoints()
			small:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -OFF, -OFF)
		elseif bag then
			if tucked[small] then
				tucked[small] = nil
				small:SetAlpha(1)
			end
			loose = small
		end
	end
	-- Blizzard hangs each small window from the one before, which may be out of sight now.
	if loose and mineShown and next(tucked) then
		local left = edges(window)
		loose:ClearAllPoints()
		if left and left > UIParent:GetWidth() / 2 then
			loose:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", -11, 0)
		else
			loose:SetPoint("BOTTOMLEFT", window, "BOTTOMRIGHT", 11, 0)
		end
	end
end

local function anchored()
	place()
	tuck()
	ns.Characters.Refresh()
end

function refresh()
	if not window or not window:IsShown() then return end
	layout()
	placeSearch()
	anchored()
end
Bags.Refresh = refresh

-- Turns Blizzard's combined window on, or gives the player's own choice back. Blizzard answers a
-- change by closing the open bags and opening them again the other way (ContainerFrame.lua
-- OnCombinedBagSettingChanged). The game keeps the setting, so it changes once, not every session.
function Bags.Sync()
	if not db or not window then return end
	ns.Characters.Sync()
	if not (C_CVar and C_CVar.GetCVar and C_CVar.SetCVar) then return end
	if InCombatLockdown() or bagnonLoaded() then return end
	local now = C_CVar.GetCVar("combinedBags")
	if now == nil then return end
	local wanted
	if db.enabled and db.bags.on then
		if now ~= "1" then gameSetting, wanted = "0", "1" end
	elseif gameSetting then
		wanted, gameSetting = gameSetting, nil
	end
	-- Written again each time: "Reset everything" empties the saved settings.
	db.bags.before = gameSetting
	if wanted then C_CVar.SetCVar("combinedBags", wanted) end
end

-- Core.lua calls this once the settings are loaded, out of combat.
function Bags.Start(settings)
	db = settings
	if window or not _G.ContainerFrameCombinedBags then return end
	window = _G.ContainerFrameCombinedBags
	gameSetting = db.bags.before
	for bag = Bags.LAST_BAG + 1, _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0 do extraBags[#extraBags + 1] = bag end
	if _G.KEYRING_CONTAINER and C_ActionBar and C_ActionBar.ShouldShowKeyring and C_ActionBar.ShouldShowKeyring() then
		keyring = _G.KEYRING_CONTAINER
		extraBags[#extraBags + 1] = keyring
	end
	hooksecurefunc(window, "UpdateItemLayout", layout)
	hooksecurefunc(window, "UpdateSearchBox", placeSearch)
	hooksecurefunc(window, "UpdateItems", paintSlots)
	hooksecurefunc(window, "UpdateCooldowns", paintSlots)
	hooksecurefunc("UpdateContainerFrameAnchors", anchored)
	for i = 1, _G.NUM_CONTAINER_FRAMES or 0 do
		local small = _G["ContainerFrame" .. i]
		if small then
			small:HookScript("OnHide", function()
				if tucked[small] then
					tucked[small] = nil
					small:SetAlpha(1)
				end
			end)
		end
	end
	window:HookScript("OnHide", function()
		if dragging then saveDrag() end
		searching, sizing = false, false
		ns.Characters.Hide()
		if not active() then unskin() end
	end)
	local events = CreateFrame("Frame")
	events:RegisterEvent("BAG_UPDATE_DELAYED")
	events:RegisterEvent("ITEM_LOCK_CHANGED")
	events:RegisterEvent("INVENTORY_SEARCH_UPDATE")
	events:SetScript("OnEvent", function(_, event)
		if not skinned or not window:IsShown() then return end
		if event ~= "BAG_UPDATE_DELAYED" then
			paintExtras()
		elseif extrasChanged() then
			refresh()
		else
			refreshRow()
			paintExtras()
		end
	end)
	ns.Characters.Start(settings)
	Bags.Sync()
end

-- Settings shared by /ft bags, the window's own buttons and the editor window's Bags tab.
-- They need the game's bag window and wait for the end of combat, as /ft bags always did.
local function ready()
	if not window then say(L.BAGS_MISSING) return false end
	if InCombatLockdown() then say(L.BAGS_COMBAT) return false end
	return true
end

-- A closed window's last layout no longer shows a changed setting.
local function forget()
	if not window:IsShown() then plan = nil end
end

-- What the settings show: the size and columns on screen (the window shrinks them to fit), else
-- the saved ones; before Start, the defaults.
function Bags.Settings()
	local b = db and db.bags or Bags.DEFAULTS
	local shown = plan and skinned and window:IsShown() and plan
	return b.on, shown and shown.scale or b.scale, shown and shown.columns or b.columns, b.row,
		not b.hidden.keys, b.others
end

function Bags.SetOn(on)
	if not ready() then return end
	db.bags.on = on and true or false
	Bags.Sync()
	-- An open window changes when it closes. It is never hidden from here: its OnHide writes
	-- Blizzard's list of open bags, and that has to stay Blizzard's own writing.
	if on then refresh() elseif not window:IsShown() then unskin() end
	say(on and L.BAGS_ON or L.BAGS_OFF)
	if on and bagnonLoaded() then say(L.BAGS_BAGNON) elseif on and gamepadStyle() then say(L.BAGS_GAMEPAD) end
	changed()
end

function Bags.SetScale(v)
	if not ready() then return end
	db.bags.scale = Layout.Clamp(v, Bags.MIN_SCALE, Bags.MAX_SCALE)
	forget()
	refresh()
	changed()
end

function Bags.SetColumns(n)
	if not ready() then return end
	db.bags.columns = Layout.Clamp(math.floor(n), Bags.MIN_COLUMNS, Bags.MAX_COLUMNS)
	forget()
	refresh()
	changed()
end

function Bags.SetRow(on)
	if not ready() then return end
	db.bags.row = on and true or false
	refresh()
	changed()
end

function Bags.SetKeys(on)
	if not ready() then return end
	db.bags.hidden.keys = not on or nil
	refresh()
	changed()
end

-- Off also deletes this character's saved copy.
function Bags.SetOthers(on)
	if not ready() then return end
	db.bags.others = on and true or false
	ns.Characters.Sync()
	refresh()
	changed()
end

function Bags.Reset()
	if not ready() then return end
	local on, others = db.bags.on, db.bags.others
	db.bags = Bags.Normalize(nil)
	db.bags.on, db.bags.others, db.bags.before = on, others, gameSetting
	forget()
	refresh()
	say(L.BAGS_RESET)
	changed()
end

-- /ft bags: one window or Blizzard's separate bags; /ft bags reset: its first place and size.
function Bags.Slash(arg)
	if not ready() then return end
	if arg == "reset" then return Bags.Reset() end
	local on = not db.bags.on
	if arg == "on" or arg == "off" then on = arg == "on" end
	Bags.SetOn(on)
end

return ns
