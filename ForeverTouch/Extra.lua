-- ForeverTouch: more buttons than the ring's twelve, for the rest of the spells, items and macros.
--
-- They hold action bars 2 and 3 (action slots 61-72 and 49-60), whose own bars ForeverTouch hides, so
-- whatever was there shows here at once and nothing is copied or moved. The player sets how many of bar
-- 2's slots stay in view around the ring (0 to 12). Everything else is in rings that open over their
-- opener button and close after a use: one ring while six or fewer of bar 2 are left, otherwise one for
-- each bar. So no slot is ever out of reach, whatever the number.
--
-- Holding Shift, Alt or both also changes what the ring's own twelve buttons hold, as ConsolePort does
-- with its modifiers (Layout.PageDriver); the settings for that are kept here too.
--
-- In combat the game lets only its own restricted code show, hide or place these buttons, so a ring is
-- opened and closed by the snippets below and never from Lua (ConsolePort_Rings and LibActionButton's
-- flyouts work the same way). How many are in view and where they sit changes out of combat only.
--
-- No frames are created until Extra.Build, so the tests can load this file outside the game.
local _, ns = ...
ns = ns or {}
local Layout = ns.Layout

local Extra = {}
ns.Extra = Extra

local BAR = 12
Extra.BAR2, Extra.BAR3, Extra.FREE = 6, 5, 2 -- action pages; page 2 is on no bar unless the player switches to it
Extra.MAX_VIEW = BAR
Extra.MIN_SIZE, Extra.MAX_SIZE, Extra.SIZE_STEP = 0.6, 1.4, 0.1
-- What the ring can show while a key is held, in the order of the editor's < and > (0: no change).
Extra.PAGES = { 0, Extra.BAR2, Extra.BAR3, Extra.FREE }
Extra.HELD = { "shift", "alt", "both" }

Extra.DEFAULTS = {
	on = true,
	view = 6,   -- how many of bar 2's buttons stay in view
	size = 1,   -- of a small ring button
	shift = Extra.BAR2, alt = Extra.BAR3, both = Extra.FREE,
}
Layout.DEFAULTS.extra = Extra.DEFAULTS
Layout.DEFAULTS.extraButtons = {} -- the ones the player moved: 1-12, "open1" or "open2" -> { x, y } from the main button

local function known(list, value)
	for _, v in ipairs(list) do if v == value then return true end end
	return false
end

function Extra.Normalize(t)
	local out = Layout.Copy(Extra.DEFAULTS)
	if type(t) ~= "table" then return out end
	if type(t.on) == "boolean" then out.on = t.on end
	if type(t.view) == "number" and t.view == t.view then out.view = math.floor(Layout.Clamp(t.view, 0, Extra.MAX_VIEW)) end
	if type(t.size) == "number" and t.size == t.size then out.size = Layout.Clamp(t.size, Extra.MIN_SIZE, Extra.MAX_SIZE) end
	for _, which in ipairs(Extra.HELD) do
		if known(Extra.PAGES, t[which]) then out[which] = t[which] end
	end
	return out
end

function Extra.KnownKey(key)
	return key == "open1" or key == "open2" or (type(key) == "number" and key >= 1 and key <= BAR and key % 1 == 0)
end

-- Places -------------------------------------------------------------------------
-- From the main button's centre, in the ring's own units, like Layout.Arc.

local function polar(radius, angle)
	local a = math.rad(angle)
	return radius * math.cos(a), radius * math.sin(a)
end

-- The buttons in view go around the ring, the first ones where the thumb is: { radius, angle }. The
-- target button sits at 284, 135 degrees, and the bags row above the ring starts at x -104.
local PLACES = {
	{ 284, 180 }, { 284, 167.5 }, { 284, 155 }, { 346, 180 }, { 346, 169.7 }, { 346, 159.4 },
	{ 346, 149.1 }, { 346, 138.8 }, { 346, 128.5 }, { 284, 122.5 }, { 346, 118.2 }, { 408, 175 },
}
-- The openers sit in the empty pocket between the main button and the first arc.
local ONE_OPENER, TWO_OPENERS = { { 88, 135, 58 } }, { { 96, 157, 56 }, { 96, 113, 56 } }

-- Bar 2 has a ring of its own when more than six of its slots are out of view.
function Extra.TwoRings(view) return BAR - view > 6 end

local function opener(view, k)
	return (Extra.TwoRings(view) and TWO_OPENERS or ONE_OPENER)[k] or TWO_OPENERS[k]
end

function Extra.OpenerSize(view, k) return opener(view, k)[3] end

-- Where a button sits: the place the player gave it, or its own.
function Extra.Offset(saved, key, view)
	local v = type(saved) == "table" and saved[key]
	if v then return v.x, v.y end
	local p = key == "open1" and opener(view, 1) or key == "open2" and opener(view, 2) or PLACES[key]
	return polar(p[1], p[2])
end

-- The rings that open. A slot keeps its place in its ring whether the others are empty or not, so the
-- hand can learn it.
local INNER, OUTER, WIDE = 68, 118, 130
Extra.CLOSE_SIZE = 50

-- One bar alone: six around the middle and six more between them, further out.
local function alone(j)
	if j <= 6 then return polar(INNER, 90 - 60 * (j - 1)) end
	return polar(OUTER, 60 - 60 * (j - 7))
end

-- For each of the 24 slots (1-12: bar 2; 13-24: bar 3) the ring it is in, 1 or 2, and its place from that
-- ring's middle; nothing for a slot that is in view. Then the ring's radius.
function Extra.Rings(view)
	local out, two = {}, Extra.TwoRings(view)
	local left = BAR - view
	for i = view + 1, BAR do
		local j = i - view
		local x, y
		if two then x, y = alone(j) else x, y = polar(INNER, 90 - 60 * (j - 1)) end
		out[i] = { ring = 1, x = x, y = y }
	end
	for j = 1, BAR do
		local x, y
		if two or left == 0 then x, y = alone(j) else x, y = polar(WIDE, 90 - 30 * (j - 1)) end
		out[BAR + j] = { ring = two and 2 or 1, x = x, y = y }
	end
	return out, (two or left == 0) and OUTER or WIDE
end

-- The action slot of button i of the 24.
function Extra.Slot(i)
	if i <= BAR then return Layout.ActionFor(Extra.BAR2, i) end
	return Layout.ActionFor(Extra.BAR3, i - BAR)
end

-- In game ------------------------------------------------------------------------

local db, kit
local extra, popup
local fixed, rings, openers = {}, {}, {} -- rings: the 24 buttons of the rings that open
local entries = {}
local loose, carrying = false, false

-- Restricted code. "ftring" is a button's ring, or the one that is open; "ftall": show empty slots too.
local FILL = [[
	local ring, all = self:GetAttribute("ftring"), self:GetAttribute("ftall")
	if not all then
		all = true
		for i = 1, 24 do
			local b = self:GetFrameRef("b" .. i)
			if b:GetAttribute("ftring") == ring and HasAction(b:GetAttribute("ftslot")) then all = false end
		end
	end
	for i = 1, 24 do
		local b = self:GetFrameRef("b" .. i)
		if b:GetAttribute("ftring") == ring and (all or HasAction(b:GetAttribute("ftslot"))) then
			b:Show()
		else
			b:Hide()
		end
	end
]]
local OPEN = [[
	local popup, ring = self:GetFrameRef("popup"), self:GetAttribute("ftring")
	if popup:IsShown() and popup:GetAttribute("ftring") == ring then
		popup:Hide()
		return
	end
	popup:SetAttribute("ftring", ring)
	popup:ClearAllPoints()
	popup:SetPoint("CENTER", self, "CENTER", 0, 0)
	popup:RunAttribute("ftfill")
	popup:Show()
]]
local CLOSE = [[ self:GetFrameRef("popup"):Hide() ]]
-- After a use, when the finger lifts: closing on the way down would lose a spell that is cast on the way
-- up. It stays open while spells are being moved, and for a spell that opens a list of its own.
local USED = [[
	if down or owner:GetAttribute("ftall") then return end
	if GetActionInfo(self:GetAttribute("ftslot")) == "flyout" then return end
	return nil, "close"
]]
local AFTER = [[ owner:Hide() ]]

local function inView(key)
	if not db.extra.on then return false end
	if key == "open1" then return true end
	if key == "open2" then return Extra.TwoRings(db.extra.view) end
	return key <= db.extra.view
end

local function place(entry)
	local x, y = Extra.Offset(db.extraButtons, entry.key, db.extra.view)
	local cx, cy = kit.centre()
	local s = entry.button:GetScale()
	entry.button:ClearAllPoints()
	entry.button:SetPoint("CENTER", kit.actions, "BOTTOMLEFT", (cx + x) / s, (cy + y) / s)
end

-- A size in the ring's units; the shadow lies on the button's parent, so it follows by hand.
local function resize(entry, size)
	local b = entry.button
	local old = b:GetWidth() * b:GetScale()
	b:SetScale(size / b:GetWidth())
	if b.ftShadow and size ~= old then
		b.ftShadow:SetSize(b.ftShadow:GetWidth() * size / old, b.ftShadow:GetHeight() * size / old)
	end
	entry.size = size
end

local function addEntry(button, key, tip)
	local entry = { button = button, key = key, size = Layout.SMALL_SIZE, store = "extraButtons", tip = tip }
	entry.offset = function() return Extra.Offset(db.extraButtons, key, db.extra.view) end
	entry.place = function() place(entry) end
	entry.inView = function() return inView(key) end
	entries[#entries + 1] = entry
	kit.ring[#kit.ring + 1] = entry
end

-- Shows the settings: how many in view, their size and places, and what each ring holds.
function Extra.Apply()
	if not extra then return end
	kit.outOfCombat("extra", function()
		local view = db.extra.view
		popup:Hide()
		local left = 0
		for _, entry in ipairs(entries) do
			local key = entry.key
			local k = key == "open1" and 1 or key == "open2" and 2
			resize(entry, k and Extra.OpenerSize(view, k) or Layout.SMALL_SIZE * db.extra.size)
			entry.place()
			entry.button:SetShown(entry.inView())
			if entry.inView() then left = math.min(left, (Extra.Offset(nil, key, view)) - entry.size / 2) end
		end
		local spots, radius = Extra.Rings(view)
		for i, b in ipairs(rings) do
			local spot = spots[i]
			b:SetAttribute("ftring", spot and spot.ring or nil)
			if spot then
				local s = b:GetScale()
				b:ClearAllPoints()
				b:SetPoint("CENTER", popup, "CENTER", spot.x / s, spot.y / s)
			end
		end
		local half = Layout.SMALL_SIZE / 2
		popup:SetSize(2 * radius, 2 * radius)
		popup:SetClampRectInsets(-half, half, half, -half)
		popup.disc:SetSize(2 * (radius + half + 8), 2 * (radius + half + 8))
		-- The frame reaches as far as the buttons do: tooltips go beside it (Extra.Group).
		local cx = kit.centre()
		extra:SetSize(math.max(1, kit.actions:GetWidth() - math.min(0, cx + left)), kit.actions:GetHeight())
		UnregisterStateDriver(extra, "visibility")
		if db.extra.on then
			-- Away in a vehicle or with a special bar, like ConsolePort's extra bars.
			RegisterStateDriver(extra, "visibility", "[petbattle][vehicleui][overridebar] hide; show")
		else
			extra:Hide()
		end
	end)
end

-- What tooltips go beside: the ring with the buttons around it, or nothing when they are off.
function Extra.Group()
	return extra and db.extra.on and extra or nil
end

-- The buttons of the rings that open, for their tooltips.
function Extra.RingButtons() return rings end

-- Empty slots show in an open ring while the spells are unlocked or one is on the cursor, so it can be
-- dropped there.
local function showEmpty()
	if not popup then return end
	kit.outOfCombat("extraempty", function()
		popup:SetAttribute("ftall", (loose or carrying) and true or nil)
		if popup:IsShown() then popup:Execute([[ self:RunAttribute("ftfill") ]]) end
	end, true)
end

function Extra.SetLoose(on)
	loose = on and true or false
	showEmpty()
end

-- Just before combat locks the buttons: a spell on the cursor no longer keeps a ring open.
function Extra.Combat()
	if not carrying then return end
	carrying = false
	showEmpty()
end

-- The editor opens: a ring that is open would hide what it moves.
function Extra.CloseRing()
	if popup and not InCombatLockdown() then popup:Hide() end
end

-- settings: ForeverTouchDB. core: what Core.lua lends (its build function lists it).
function Extra.Build(settings, core)
	db, kit = settings, core
	local L = kit.texts
	extra = CreateFrame("Frame", "ForeverTouchExtra", kit.actions, "SecureHandlerStateTemplate")
	extra:SetPoint("BOTTOMRIGHT", kit.actions, "BOTTOMRIGHT", 0, 0)
	for i = 1, BAR do
		local b = kit.spell(i, "ForeverTouchExtra" .. i, extra, Layout.SMALL_SIZE)
		b:SetState(0, "action", Extra.Slot(i))
		fixed[i] = b
		addEntry(b, i)
	end

	popup = CreateFrame("Frame", "ForeverTouchPopup", extra, "SecureHandlerShowHideTemplate")
	popup:SetFrameStrata("HIGH")
	popup:EnableMouse(true) -- a tap between its buttons does not reach the ring under it
	popup:SetClampedToScreen(true)
	popup:Hide()
	local disc = popup:CreateTexture(nil, "BACKGROUND", nil, -8)
	disc:SetPoint("CENTER")
	disc:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
	disc:SetVertexColor(0, 0, 0, 0.7)
	popup.disc = disc
	popup:SetAttribute("ftfill", FILL)
	popup:SetAttribute("_onhide", [[ self:Hide() ]]) -- hidden with its parent (a vehicle): it does not come back open
	for i = 1, 2 * BAR do
		local b = kit.spell(i, "ForeverTouchPopup" .. i, popup, Layout.SMALL_SIZE)
		b:SetState(0, "action", Extra.Slot(i))
		b:SetAttribute("ftslot", Extra.Slot(i))
		popup:SetFrameRef("b" .. i, b)
		popup:WrapScript(b, "OnClick", USED, AFTER)
		rings[i] = b
	end
	local close = CreateFrame("Button", "ForeverTouchPopupClose", popup, "SecureHandlerClickTemplate")
	close:SetSize(Extra.CLOSE_SIZE, Extra.CLOSE_SIZE)
	close:SetPoint("CENTER", popup, "CENTER", 0, 0)
	close:RegisterForClicks("AnyDown")
	close:SetFrameRef("popup", popup)
	close:SetAttribute("_onclick", CLOSE)
	kit.round(close) -- no icon: the dark empty slot, with the red cross over it
	local cross = close:CreateTexture(nil, "OVERLAY", nil, 6)
	cross:SetPoint("CENTER")
	cross:SetSize(Extra.CLOSE_SIZE * 0.45, Extra.CLOSE_SIZE * 0.45)
	if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("common-icon-redx") then
		cross:SetAtlas("common-icon-redx")
	else
		cross:SetTexture("Interface\\Buttons\\UI-StopButton")
	end

	-- A press opens or closes, with any button: MaliBridge sends a finger that rests as a right click, and
	-- one that slips as a left press that ends somewhere else.
	for k, icon in ipairs({ "Interface\\Icons\\INV_Misc_Book_07", "Interface\\Icons\\INV_Misc_Bag_08" }) do
		local b = CreateFrame("Button", "ForeverTouchOpen" .. k, extra, "SecureHandlerClickTemplate")
		b:SetSize(Layout.SMALL_SIZE, Layout.SMALL_SIZE)
		b:RegisterForClicks("AnyDown")
		b:SetFrameRef("popup", popup)
		b:SetAttribute("ftring", k)
		b:SetAttribute("_onclick", OPEN)
		kit.round(b, icon)
		openers[k] = b
		addEntry(b, "open" .. k, k == 1 and L.TIP_OPEN or L.TIP_OPEN_THIRD)
	end

	local events = CreateFrame("Frame")
	events:RegisterEvent("ACTIONBAR_SHOWGRID")
	events:RegisterEvent("ACTIONBAR_HIDEGRID")
	events:SetScript("OnEvent", function(_, event)
		if InCombatLockdown() then return end
		carrying = event == "ACTIONBAR_SHOWGRID"
		showEmpty()
	end)
	Extra.Apply()
end

-- Settings, shared by the editor's tab and /ft extra -------------------------------

local function changed()
	if Extra.OnChange then Extra.OnChange() end
end

function Extra.Settings() return db.extra end

function Extra.SetOn(on)
	db.extra.on = on and true or false
	Extra.Apply()
	changed()
end

function Extra.SetView(n)
	db.extra.view = math.floor(Layout.Clamp(n, 0, Extra.MAX_VIEW))
	Extra.Apply()
	changed()
end

function Extra.SetSize(v)
	db.extra.size = Layout.Clamp(v, Extra.MIN_SIZE, Extra.MAX_SIZE)
	Extra.Apply()
	changed()
end

-- which: "shift", "alt" or "both". page: one of Extra.PAGES.
function Extra.SetHeld(which, page)
	db.extra[which] = page
	kit.held()
	changed()
end

-- The first settings and places again.
function Extra.Reset()
	db.extra, db.extraButtons = Layout.Copy(Extra.DEFAULTS), {}
	Extra.Apply()
	kit.held()
	changed()
end

function Extra.Slash(arg)
	local L = kit.texts
	local n = Layout.ParseNumber(arg)
	if arg == "reset" then
		Extra.Reset()
		kit.say(L.EXTRA_RESET)
	elseif n then
		db.extra.on = true
		Extra.SetView(n)
		kit.say(L.EXTRA_VIEW:format(db.extra.view))
	else
		local on = not db.extra.on
		if arg == "on" then on = true elseif arg == "off" or arg == "no" then on = false end
		Extra.SetOn(on)
		kit.say(on and L.EXTRA_ON or L.EXTRA_OFF)
	end
end

return ns
