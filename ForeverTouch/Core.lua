-- ForeverTouch: large touch buttons and camera keys for WoW Forever on Android (MaliBridge).
-- Own code. Action buttons use LibActionButton-1.0 (see Libs/ and LICENSES.txt).
local ADDON, ns = ...
local Layout = ns.Layout
local LAB = LibStub("LibActionButton-1.0")

local FT = CreateFrame("Frame", "ForeverTouchFrame", UIParent)
ns.FT = FT

local db
local built = false
local unlocked = false
local hudApplied = false -- Blizzard bars hidden and micro menu/bags taken this session
local pending = {}
local actions, utility, toolbar
local movers = {}

local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local RING_COLOR = { 0.86, 0.70, 0.30, 0.95 }
-- Blizzard art that Forever 1.60.1's own interface uses (Blizzard's UI source, tag 1.60.1), read
-- from the game files, nothing shipped with the addon:
-- - the gold ring of the loot and item frames (Blizzard_FrameXML/ItemDisplay.xml:84 and
--   Blizzard_UIPanels_Game/Mainline/GroupLootFrame.xml:94, both loaded on Forever);
-- - the round glow of the minimap's landing button (Blizzard_Minimap/Mainline/Minimap.xml:153).
local RING_FILE = "Interface\\Minimap\\MiniMap-TrackingBorder"
-- The ring sits in the texture's top-left part, centred about (19, 18) of 64 px, as Blizzard
-- anchors it (ItemDisplay.xml:84-87); these coordinates cut a square centred on it.
local RING_COORDS = { 0.017, 0.577, 0.001, 0.561 }
local GLOW_ATLAS = "GarrLanding-CircleGlow"
local GLOW_COLOR = { 1, 0.82, 0.35 }
local EMPTY_COLOR = { 0.08, 0.08, 0.09, 0.92 } -- an empty slot: dark, the ring shows its edge
local LBG = LibStub("LibButtonGlow-1.0", true) -- the proc glow LibActionButton uses

BINDING_HEADER_FOREVERTOUCH = "ForeverTouch"
BINDING_NAME_FOREVERTOUCH_CAMERA_UP = "Cámara arriba"
BINDING_NAME_FOREVERTOUCH_CAMERA_DOWN = "Cámara abajo"
BINDING_NAME_FOREVERTOUCH_CAMERA_LEFT = "Cámara izquierda (sin girar)"
BINDING_NAME_FOREVERTOUCH_CAMERA_RIGHT = "Cámara derecha (sin girar)"

local function say(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForeverTouch|r: " .. msg)
end

-- Runs fn now, or after combat when protected frames cannot be changed. quiet: no chat line
-- (for changes Blizzard started, not the player).
local function outOfCombat(key, fn, quiet)
	if InCombatLockdown() then
		if not pending[key] and not quiet then say("se aplicará al salir de combate.") end
		pending[key] = fn
		return false
	end
	fn()
	return true
end

-- Camera keys ----------------------------------------------------------------

local MOVE = {
	UP = { MoveViewUpStart, MoveViewUpStop },
	DOWN = { MoveViewDownStart, MoveViewDownStop },
	LEFT = { MoveViewLeftStart, MoveViewLeftStop },
	RIGHT = { MoveViewRightStart, MoveViewRightStop },
}

function ForeverTouch_Camera(direction, keystate)
	local fns = MOVE[direction]
	if not fns or not fns[1] then return end
	if keystate == "down" then
		fns[1](db and db.cameraSpeed or 1)
	else
		fns[2]()
	end
end

local function applyBindings()
	outOfCombat("bindings", function()
		ClearOverrideBindings(FT)
		if db.enabled then
			for key, command in pairs(Layout.CameraBindings(db.camera)) do
				SetOverrideBinding(FT, false, key, command)
			end
		end
	end)
end

-- Positions --------------------------------------------------------------------

local function scaleRatio(frame)
	return frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function applyAnchor(frame, anchor)
	local s = scaleRatio(frame)
	frame:ClearAllPoints()
	frame:SetPoint(anchor.point, UIParent, anchor.point, anchor.x / s, anchor.y / s)
end

local function readAnchor(frame)
	local s = scaleRatio(frame)
	local l, b, w, h = frame:GetRect()
	if not l then return nil end
	local W, H = UIParent:GetSize()
	return Layout.AnchorFromRect(l * s, b * s, w * s, h * s, W, H)
end

local function applyLayout()
	outOfCombat("layout", function()
		actions:SetScale(db.scale)
		utility:SetScale(db.scale)
		applyAnchor(actions, db.actions)
		if db.utility == "auto" then
			utility:ClearAllPoints()
			utility:SetPoint("BOTTOMRIGHT", actions, "TOPRIGHT", 0, Layout.UTILITY_GAP)
		else
			applyAnchor(utility, db.utility)
		end
		applyAnchor(toolbar, db.toolbar)
	end)
end

local function applyVisibility()
	outOfCombat("visibility", function()
		for _, frame in ipairs({ actions, utility }) do
			UnregisterStateDriver(frame, "visibility")
			if db.enabled then
				RegisterStateDriver(frame, "visibility", "[petbattle] hide; show")
			else
				frame:Hide()
			end
		end
		if toolbar then toolbar:SetShown(db.enabled and hudApplied) end
	end)
end

-- Round look -------------------------------------------------------------------

local function hide(region)
	if region then region:SetAlpha(0); if region.Hide then region:Hide() end end
end

local function circle(parent, layer, sublevel, inset, r, g, b, a)
	local t = parent:CreateTexture(nil, layer, nil, sublevel)
	t:SetTexture(CIRCLE)
	t:SetVertexColor(r, g, b, a)
	t:SetPoint("TOPLEFT", -inset, inset)
	t:SetPoint("BOTTOMRIGHT", inset, -inset)
	return t
end

local function roundIcon(button, icon)
	if button.IconMask then icon:RemoveMaskTexture(button.IconMask) end
	local mask = button:CreateMaskTexture()
	mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(icon)
	icon:AddMaskTexture(mask)
	return mask
end

local function roundStates(button)
	for _, getter in ipairs({ "GetHighlightTexture", "GetPushedTexture", "GetCheckedTexture" }) do
		local t = button[getter] and button[getter](button)
		if t then
			t:SetTexture(CIRCLE)
			t:SetTexCoord(0, 1, 0, 1)
			t:ClearAllPoints()
			t:SetAllPoints()
			t:SetBlendMode("ADD")
			t:SetVertexColor(1, 1, 1, getter == "GetPushedTexture" and 0.45 or 0.25)
		end
	end
end

local function atlasExists(name)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

local RING_OUTSET = 1.5 -- how far the ring reaches past the button edge (neighbours are close)

-- Art on top of a round button, on a plain frame without mouse so taps still reach the button:
-- Blizzard's gold ring over the icon and the cooldown swipe (the charge numbers stay above it),
-- and, with glow, a round Blizzard glow on a frame under the button for procs. A tap makes the
-- ring shrink a little and spring back.
local function buttonArt(button, outset, glow)
	local art = CreateFrame("Frame", nil, button)
	art:SetAllPoints()
	art:SetFrameLevel(button:GetFrameLevel() + 2)
	local ring = art:CreateTexture(nil, "ARTWORK")
	if ring:SetTexture(RING_FILE) then
		ring:SetTexCoord(unpack(RING_COORDS))
		ring:SetPoint("TOPLEFT", -outset, outset)
		ring:SetPoint("BOTTOMRIGHT", outset, -outset)
		art.ring = ring
	else -- texture missing: a thin flat gold rim under the dark slot instead
		ring:Hide()
		circle(button, "BACKGROUND", -8, outset + 1.5, unpack(RING_COLOR))
	end

	local press = art:CreateAnimationGroup()
	local pop = press:CreateAnimation("Scale")
	pop:SetScaleFrom(0.85, 0.85)
	pop:SetScaleTo(1, 1)
	pop:SetDuration(0.2)
	pop:SetSmoothing("OUT")
	art.press = press
	-- Both the touch going down and the click itself start it: a click can come without a
	-- mouse-down here (a key binding, or a touch layer that only sends the click), and one tap
	-- that sends both plays it once.
	local function play() if not press:IsPlaying() then press:Play() end end
	button:HookScript("OnMouseDown", play)
	button:HookScript("PreClick", play)

	if glow then
		local halo = CreateFrame("Frame", nil, button)
		halo:SetAllPoints()
		halo:SetFrameLevel(math.max(0, button:GetFrameLevel() - 1))
		local t = halo:CreateTexture(nil, "BACKGROUND")
		if atlasExists(GLOW_ATLAS) then t:SetAtlas(GLOW_ATLAS) else t:SetTexture(CIRCLE) end
		t:SetBlendMode("ADD")
		t:SetVertexColor(unpack(GLOW_COLOR))
		-- LibActionButton sets the button's size before trySkin runs, so this is the real size.
		local out = button:GetWidth() * 0.32
		t:SetPoint("TOPLEFT", -out, out)
		t:SetPoint("BOTTOMRIGHT", out, -out)
		t:Hide()
		local pulse = t:CreateAnimationGroup()
		pulse:SetLooping("BOUNCE")
		local fade = pulse:CreateAnimation("Alpha")
		fade:SetFromAlpha(0.45); fade:SetToAlpha(1); fade:SetDuration(0.5)
		local grow = pulse:CreateAnimation("Scale")
		grow:SetScaleFrom(0.92, 0.92); grow:SetScaleTo(1.06, 1.06); grow:SetDuration(0.5)
		art.glow, art.pulse = t, pulse
	end
	button.ftArt = art
	return art
end

local function showGlow(art)
	if not art.glow then return end
	art.glow:Show()
	if not art.pulse:IsPlaying() then art.pulse:Play() end
end

local function hideGlow(art)
	if not art.glow then return end
	art.pulse:Stop()
	art.glow:Hide()
end

-- LibActionButton shows a square glow (LibButtonGlow) on a proc. On our round buttons that glow
-- is kept but made invisible and the round one shows instead. Its OnUpdate sets the alpha back
-- every frame (LibButtonGlow-1.0.lua:60-74), so that script is set aside while it is ours; the
-- glow is not hidden, or its fade-out would never end and it would never return to the pool.
-- LibButtonGlow reuses its glow frames for every addon, so one we muted gets its script and
-- alpha back when it goes to another button.
if LBG and hooksecurefunc then
	hooksecurefunc(LBG, "ShowOverlayGlow", function(frame)
		local o = frame.__LBGoverlay
		if frame.ftArt and frame.ftArt.glow then
			if o then
				if not o.ftMuted then o.ftOnUpdate = o:GetScript("OnUpdate") end
				o:SetScript("OnUpdate", nil)
				o:SetAlpha(0)
				o.ftMuted = true
			end
			showGlow(frame.ftArt)
		elseif o and o.ftMuted then
			o:SetScript("OnUpdate", o.ftOnUpdate)
			o:SetAlpha(1)
			o.ftMuted = nil
		end
	end)
	hooksecurefunc(LBG, "HideOverlayGlow", function(frame)
		if frame.ftArt then hideGlow(frame.ftArt) end
	end)
end

local SWIPE_ALPHA = 0.75

-- Blizzard's casting animation on the button (ActionButtonCastingAnimFrameTemplate in
-- Blizzard_ActionBar/Shared/ActionButtonComponentTemplate.xml:136, part of every action button
-- on Forever). Its fill and inner glow are cut to Blizzard's square icon shape; a second, round
-- mask keeps them inside our ring. The burst at the end is left as is, it grows past the button
-- on purpose. LibActionButton sets the swipe fully dark when the animation hides
-- (LibActionButton-1.0.lua:2450-2455); ours is a little lighter, so it is set back after it.
local function roundCastAnim(button, cd)
	local anim = button.SpellCastAnimFrame
	local fill = anim and anim.Fill
	if not fill then return end
	local mask = fill:CreateMaskTexture()
	mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(button)
	for _, t in ipairs({ fill.InnerGlowTexture, fill.CastFill }) do t:AddMaskTexture(mask) end
	if cd and cd.SetSwipeColor then
		anim:HookScript("OnHide", function() cd:SetSwipeColor(0, 0, 0, SWIPE_ALPHA) end)
	end
end

local function skinRound(button)
	button.MasqueSkinned = true -- tells LibActionButton not to restore its square art
	hide(button.NormalTexture or (button.GetNormalTexture and button:GetNormalTexture()))
	hide(button.SlotBackground); hide(button.SlotArt); hide(button.Border)
	circle(button, "BACKGROUND", -7, 0, unpack(EMPTY_COLOR))
	buttonArt(button, RING_OUTSET, true)
	local icon = button.icon or button.Icon
	if icon then
		icon:ClearAllPoints(); icon:SetAllPoints()
		roundIcon(button, icon)
	end
	roundStates(button)
	local cd = button.cooldown
	if cd then
		cd:ClearAllPoints(); cd:SetAllPoints()
		if cd.SetSwipeTexture then cd:SetSwipeTexture(CIRCLE) end
		if cd.SetUseCircularEdge then cd:SetUseCircularEdge(true) end
		if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, SWIPE_ALPHA) end
	end
	roundCastAnim(button, cd)
	hide(button.Flash)
end

local function trySkin(button)
	if not db.round then return end
	local ok, err = pcall(skinRound, button)
	if not ok then say("aspecto redondo no disponible: " .. tostring(err)) end
end

-- Buttons ----------------------------------------------------------------------

local LAB_CONFIG = {
	tooltip = "disabled",       -- a tap moves the cursor; tooltips would stay open
	showGrid = true,            -- empty slots stay visible so spells can be dropped on them
	hideElements = { macro = true, hotkey = true, equipped = false, border = false, borderIfEmpty = false },
	outOfRangeColoring = "button",
	flyoutDirection = "LEFT",
	text = { count = { font = { size = 20 } } }, -- charges and item counts, readable on a phone
	-- Blizzard's own effects on the button while casting: the fill that sweeps across it, the
	-- flash when the cast ends, the red border when it is interrupted and the reticle for
	-- targeted spells. LibActionButton has them off unless asked (LibActionButton-1.0.lua:170,
	-- checked at 2476, 2490 and 2520).
	spellCastVFX = true,
}

local function updateButtonLock()
	outOfCombat("buttonlock", function()
		local locked = GetCVarBool and GetCVarBool("lockActionBars")
		for _, b in ipairs(actions.buttons) do b:SetAttribute("buttonlock", locked and true or nil) end
	end)
end

local function buildActions()
	actions = CreateFrame("Frame", "ForeverTouchActions", UIParent, "SecureHandlerStateTemplate")
	actions:SetMovable(true)
	actions:SetClampedToScreen(true)
	actions.buttons = {}

	local l, b, r, t = Layout.ArcBounds()
	actions:SetSize(r - l, t - b)
	local cx, cy = -l, -b -- main button centre inside the frame

	local driver, maxPage = Layout.PageDriver(_G)
	for _, p in ipairs(Layout.Arc()) do
		local button = LAB:CreateButton(p.slot, "ForeverTouchButton" .. p.slot, actions, LAB_CONFIG)
		local s = p.size / button:GetWidth()
		button:SetScale(s)
		button:SetPoint("CENTER", actions, "BOTTOMLEFT", (cx + p.x) / s, (cy + p.y) / s)
		button:SetState(0, "action", p.slot)
		for page = 1, maxPage do
			button:SetState(page, "action", Layout.ActionFor(page, p.slot))
		end
		trySkin(button)
		actions.buttons[#actions.buttons + 1] = button
	end

	-- Target button: secure macro, so it works with a real tap even in combat.
	local tx, ty = Layout.TargetOffset()
	local target = CreateFrame("Button", "ForeverTouchTarget", actions, "SecureActionButtonTemplate")
	target:SetSize(Layout.SMALL_SIZE, Layout.SMALL_SIZE)
	target:SetPoint("CENTER", actions, "BOTTOMLEFT", cx + tx, cy + ty)
	target:RegisterForClicks("AnyUp", "AnyDown")
	target:SetAttribute("type", "macro")
	target:SetAttribute("macrotext", "/targetenemy")
	local icon = target:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexture("Interface\\Icons\\Ability_Hunter_SniperShot")
	target.icon = icon
	target:SetHighlightTexture(CIRCLE)
	target:SetPushedTexture(CIRCLE)
	if db.round then
		pcall(function()
			circle(target, "BACKGROUND", -7, 0, unpack(EMPTY_COLOR))
			buttonArt(target, RING_OUTSET)
			roundIcon(target, icon)
			roundStates(target)
		end)
	end
	actions.target = target

	actions:SetAttribute("_onstate-page", [[
		self:SetAttribute("state", newstate)
		control:ChildUpdate("state", newstate)
	]])
	RegisterStateDriver(actions, "page", driver)
	updateButtonLock()
end

local function utilityButton(index, name, texture, setup)
	local size, gap = Layout.UTILITY_SIZE, Layout.UTILITY_GAP
	local button = setup(name)
	button:SetSize(size, size)
	button:SetPoint("LEFT", utility, "LEFT", (index - 1) * (size + gap), 0)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexture(texture)
	button:SetHighlightTexture(CIRCLE)
	button:SetPushedTexture(CIRCLE)
	if db.round then
		pcall(function()
			circle(button, "BACKGROUND", -7, 0, unpack(EMPTY_COLOR))
			buttonArt(button, RING_OUTSET)
			roundIcon(button, icon)
			roundStates(button)
		end)
	end
	return button
end

-- A secure button that clicks a Blizzard button, or a plain one calling fallback.
local function proxy(target, fallback)
	return function(name)
		local frame = _G[target]
		if frame then
			local b = CreateFrame("Button", name, utility, "SecureActionButtonTemplate")
			b:RegisterForClicks("AnyUp", "AnyDown")
			b:SetAttribute("type", "click")
			b:SetAttribute("clickbutton", frame)
			return b
		end
		local b = CreateFrame("Button", name, utility)
		b:SetScript("OnClick", function() if fallback then pcall(fallback) end end)
		return b
	end
end

local function plain(fn)
	return function(name)
		local b = CreateFrame("Button", name, utility)
		b:SetScript("OnClick", function() pcall(fn) end)
		return b
	end
end

local function buildUtility()
	utility = CreateFrame("Frame", "ForeverTouchUtility", UIParent)
	utility:SetMovable(true)
	utility:SetClampedToScreen(true)
	utility:SetSize(Layout.UtilitySize())
	utilityButton(1, "ForeverTouchBags", "Interface\\Icons\\INV_Misc_Bag_08",
		plain(function() if ToggleAllBags then ToggleAllBags() else OpenAllBags() end end))
	utilityButton(2, "ForeverTouchMap", "Interface\\Icons\\INV_Misc_Map_01",
		plain(function() ToggleWorldMap() end))
	utilityButton(3, "ForeverTouchMenu", "Interface\\Icons\\INV_Misc_Gear_01",
		proxy("MainMenuMicroButton", function() ToggleGameMenu() end))
end

-- Blizzard bars and the menu/bags toolbar -------------------------------------------
-- Like ConsolePort's toolbar (own code): the main action bar is hidden for the session, the
-- micro menu and bag slots move into a floating row at the bottom that shows while the cursor
-- (on the phone: the last touch) is over it and hides a second after it leaves or after one of
-- its buttons is used. Blizzard frames go back to normal only with a /reload (/ft off does it).

local hiddenParent = CreateFrame("Frame", nil, UIParent)
hiddenParent:Hide()
local strip
local taken, hooked = {}, {}
local takeButtons

-- Moving or hiding a protected frame (or the parent of one) is blocked in combat.
local function blocked(frame)
	return InCombatLockdown() and frame.IsProtected and frame:IsProtected()
end

-- events: a list of events to stop, or true to stop them all.
local function hideFrame(frame, events)
	if not frame or frame:GetParent() == hiddenParent then return true end
	if blocked(frame) then return false end
	if events == true then
		frame:UnregisterAllEvents()
	elseif events then
		for _, e in ipairs(events) do frame:UnregisterEvent(e) end
	end
	frame:Hide()
	frame:SetParent(hiddenParent)
	return true
end

-- Events that make Blizzard show the main bar again (combat start/end, dragging a spell).
local MAIN_BAR_EVENTS = { "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID" }

-- Action bars 2 and 3 (bottom left and bottom right): ConsolePort hides them by default too.
local MULTI_BARS = { "MultiBarBottomLeft", "MultiBarBottomRight" }
-- Blizzard's experience and reputation bars; the toolbar's handle shows the experience instead.
-- StatusTrackingBarManager is the frame ConsolePort hides; newer mainline clients keep the bars
-- in the two containers (nothing happens where a frame does not exist).
local STATUS_BARS = { "StatusTrackingBarManager", "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }

-- Blizzard's buttons of a hidden bar: hidden once and without events, so nothing shows them.
local function hideButtons(prefix)
	local ok = true
	for i = 1, 12 do
		local b = _G[prefix .. i]
		if b and not b.ftHidden then
			if blocked(b) then
				ok = false
			else
				b:Hide()
				b:UnregisterAllEvents()
				b:SetAttribute("statehidden", true)
				b.ftHidden = true
			end
		end
	end
	return ok
end

local function hideBlizzardBars()
	local ok = hideFrame(_G.MainActionBar or _G.MainMenuBar, MAIN_BAR_EVENTS)
	ok = hideButtons("ActionButton") and ok
	for _, name in ipairs(MULTI_BARS) do
		ok = hideFrame(_G[name], true) and ok
		ok = hideButtons(name .. "Button") and ok
	end
	for _, name in ipairs(STATUS_BARS) do ok = hideFrame(_G[name]) and ok end
	ok = hideFrame(_G.GamepadMainActionBarFrame) and ok
	ok = hideFrame(_G.MicroMenu) and ok
	ok = hideFrame(_G.BagsBar) and ok
	ok = hideFrame(_G.BagBarExpandToggle) and ok
	return ok
end

local xpBar
local showXPTooltip, hideXPTooltip -- defined with the experience bar below

local function closeToolbar()
	if not strip:IsShown() or blocked(strip) then return end
	strip:Hide()
	xpBar.text:Hide()
	hideXPTooltip()
	toolbar:SetScript("OnUpdate", nil)
end

local function onToolbarUpdate(self, elapsed)
	if self:IsMouseOver() or strip:IsMouseOver() then
		self.away = 0
		return
	end
	self.away = (self.away or 0) + elapsed
	if self.away > Layout.TOOLBAR_CLOSE_DELAY then closeToolbar() end
end

-- Centred above the experience bar; slid left only as far as the ring needs (Layout.RowShift).
-- Both rectangles are turned into the toolbar's units first (the ring has its own scale).
local function placeStrip()
	local shift = 0
	local tl, _, tw = toolbar:GetRect()
	local al = actions and actions:IsShown() and actions:GetRect()
	if tl and tw and al then
		local k = actions:GetEffectiveScale() / toolbar:GetEffectiveScale()
		shift = Layout.RowShift(tl + tw / 2, strip:GetWidth(), al * k)
	end
	strip:ClearAllPoints()
	strip:SetPoint("BOTTOM", toolbar, "TOP", shift, 0)
end

local function openToolbar()
	if not hudApplied or strip:IsShown() or blocked(strip) then return end
	takeButtons()
	placeStrip()
	strip:Show()
	xpBar.text:Show()
	showXPTooltip()
	toolbar.away = 0
	toolbar:SetScript("OnUpdate", onToolbarUpdate)
end

-- A button of the toolbar was used: hide it, and do not reopen until the cursor leaves the
-- zone or the player taps it again (the cursor stays where the last touch was).
local function onToolbarButton()
	toolbar.waitLeave = true
	closeToolbar()
end

local MICRO_NAMES = { "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton",
	"AchievementMicroButton", "QuestLogMicroButton", "GuildMicroButton", "SocialsMicroButton",
	"LFGMicroButton", "PVPMicroButton", "CollectionsMicroButton", "EJMicroButton",
	"WorldMapMicroButton", "HelpMicroButton", "StoreMicroButton", "MainMenuMicroButton" }
local BAG_NAMES = { "CharacterReagentBag0Slot", "CharacterBag3Slot", "CharacterBag2Slot",
	"CharacterBag1Slot", "CharacterBag0Slot", "MainMenuBarBackpackButton", "KeyRingButton" }

-- Micro buttons in Blizzard's order: the micro menu's children (by layoutIndex) and the ones
-- already taken; the client's MICRO_BUTTONS list or our names when there is no micro menu.
local function microButtons()
	local list, seen = {}, {}
	local function add(b, order)
		if b and not seen[b] then
			seen[b] = true
			b.ftOrder = b.layoutIndex or order or 99
			list[#list + 1] = b
		end
	end
	local menu = _G.MicroMenu
	if menu and menu.GetChildren then
		for _, b in ipairs({ menu:GetChildren() }) do
			if b.layoutIndex then add(b) end
		end
	end
	for _, b in ipairs(taken) do if b.ftKind == "micro" then add(b) end end
	if #list == 0 then
		for i, name in ipairs(type(_G.MICRO_BUTTONS) == "table" and _G.MICRO_BUTTONS or MICRO_NAMES) do
			add(_G[name], i)
		end
	end
	table.sort(list, function(a, b) return a.ftOrder < b.ftOrder end)
	return list
end

-- Lays out the row only when its buttons changed (Blizzard calls UpdateMicroButtons often).
local lastRow
local function layoutStrip()
	local shown, widths, heights, key = {}, {}, {}, {}
	for _, b in ipairs(taken) do
		if b:IsShown() then
			local s = b:GetScale()
			shown[#shown + 1] = b
			widths[#widths + 1] = b:GetWidth() * s
			heights[#heights + 1] = b:GetHeight() * s
			key[#key + 1] = tostring(b) .. ":" .. widths[#widths] .. "x" .. heights[#heights]
		end
	end
	key = table.concat(key, ",")
	if key == lastRow then return end
	lastRow = key
	local xs, w, h = Layout.Row(widths, heights)
	for i, b in ipairs(shown) do
		local s = b:GetScale()
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", xs[i] / s, Layout.TOOLBAR_PAD / s)
	end
	strip:SetSize(math.max(w, Layout.TOOLBAR_HANDLE_W), math.max(h, Layout.TOOLBAR_HANDLE_H))
end

local function take(button, kind)
	if button:GetParent() ~= strip then
		if blocked(button) then return false end
		button:SetParent(strip)
		button:ClearAllPoints()
		lastRow = nil -- its points were cleared: lay the row out again
	end
	button.ftKind = kind
	if kind == "bag" then
		local h = button:GetHeight()
		if h and h > 0 then button:SetScale(Layout.TOOLBAR_BAG_SIZE / h) end
		button:Show()
	end
	if not hooked[button] then
		hooked[button] = true
		button:HookScript("OnClick", onToolbarButton)
		if kind == "bag" and button.SetBarExpanded then
			-- Blizzard hides the small bag slots when its bag bar collapses; keep them.
			hooksecurefunc(button, "SetBarExpanded", function(b) if hudApplied and b:GetParent() == strip then b:Show() end end)
		end
	end
	return true
end

local taking = false
function takeButtons()
	if not hudApplied or taking then return end
	taking = true
	local list, ok = {}, true
	for _, b in ipairs(microButtons()) do list[#list + 1] = { b, "micro" } end
	for _, name in ipairs(BAG_NAMES) do
		if _G[name] then list[#list + 1] = { _G[name], "bag" } end
	end
	taken = {}
	for _, entry in ipairs(list) do
		if take(entry[1], entry[2]) then taken[#taken + 1] = entry[1] else ok = false end
	end
	ok = hideBlizzardBars() and ok
	layoutStrip()
	taking = false
	if not ok then outOfCombat("hud", takeButtons, true) end
end

-- Blizzard moves the micro buttons back (vehicles, pet battles, its own layout) and re-shows
-- some bars: take them again each time.
local function retake() if hudApplied then takeButtons() end end
local function rehide(frame) if hudApplied and frame:GetParent() ~= hiddenParent then outOfCombat("hud", takeButtons, true) end end

local function hookBlizzard()
	for _, fn in ipairs({ "UpdateMicroButtonsParent", "OverrideMicroMenuPosition", "UpdateMicroButtons" }) do
		if type(_G[fn]) == "function" then hooksecurefunc(fn, retake) end
	end
	if _G.BagsBar and _G.BagsBar.Layout then hooksecurefunc(_G.BagsBar, "Layout", retake) end
	local manager = _G.MainMenuBarBagManager
	if manager and manager.OnExpandBarChanged then hooksecurefunc(manager, "OnExpandBarChanged", retake) end
	local names = { "MainActionBar", "MainMenuBar", "GamepadMainActionBarFrame", "MicroMenu", "BagsBar" }
	for _, list in ipairs({ MULTI_BARS, STATUS_BARS }) do
		for _, name in ipairs(list) do names[#names + 1] = name end
	end
	for _, name in ipairs(names) do
		local frame = _G[name]
		if frame and frame.Show then hooksecurefunc(frame, "Show", rehide) end
	end
end

-- Experience bar ---------------------------------------------------------------------
-- Own code, after ConsolePort's watch bar: while the character gains experience, the handle is
-- an experience bar in the class colour with the rested part behind it, and the numbers show
-- while the toolbar is open. At the level cap the handle is the short gold mark again.
local XP_EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION",
	"PLAYER_UPDATE_RESTING", "ENABLE_XP_GAIN", "DISABLE_XP_GAIN" }

local function atMaxLevel()
	local rules = _G.GameRulesUtil
	if rules and rules.IsPlayerAtEffectiveMaxLevel then return rules.IsPlayerAtEffectiveMaxLevel() end
	if IsPlayerAtEffectiveMaxLevel then return IsPlayerAtEffectiveMaxLevel() end
	local max = GetMaxPlayerLevel and GetMaxPlayerLevel()
	return max ~= nil and UnitLevel("player") >= max
end

local function gainsXP()
	return not atMaxLevel() and not (IsXPUserDisabled and IsXPUserDisabled())
end

local function classColor()
	local class = select(2, UnitClass("player"))
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c then return c.r, c.g, c.b end
	return RING_COLOR[1], RING_COLOR[2], RING_COLOR[3]
end

local function bigNumber(n)
	return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

local function updateXP()
	local shown = gainsXP()
	local width = shown and Layout.XP_BAR_W or Layout.TOOLBAR_HANDLE_W
	if toolbar:GetWidth() ~= width then
		outOfCombat("toolbarsize", function() toolbar:SetSize(width, Layout.TOOLBAR_HANDLE_H) end, true)
	end
	toolbar.mark:SetShown(not shown)
	toolbar.zone:SetShown(shown)
	xpBar:SetShown(shown)
	if not shown then return end
	local cur, max = UnitXP("player") or 0, UnitXPMax("player") or 0
	if max <= 0 then max = 1 end
	local rested = GetXPExhaustion and GetXPExhaustion() or 0
	xpBar:SetMinMaxValues(0, max)
	xpBar:SetValue(math.min(cur, max))
	xpBar:SetStatusBarColor(classColor())
	local restedTo = Layout.Clamp((cur + rested) / max, 0, 1)
	if rested > 0 and restedTo > 0 then
		xpBar.rested:SetSize(Layout.XP_BAR_W * restedTo, Layout.XP_BAR_H)
		if GetRestState and GetRestState() == 2 then
			xpBar.rested:SetColorTexture(0.58, 0.0, 0.55, 0.25)
		else
			xpBar.rested:SetColorTexture(0.0, 0.39, 0.88, 0.5)
		end
		xpBar.rested:Show()
	else
		xpBar.rested:Hide()
	end
	xpBar.text:SetText(Layout.XPText(cur, max, rested, bigNumber, type(XP) == "string" and XP or nil))
end

-- Experience and rest state in the tooltip while the toolbar is open, as ConsolePort shows it
-- when the cursor is over its bar (Blizzard's own strings, so it follows the client language).
function showXPTooltip()
	if not (GameTooltip and XP_TEXT and xpBar:IsShown()) then return end
	local cur, max = UnitXP("player") or 0, UnitXPMax("player") or 0
	if max <= 0 then return end
	local ok, text = pcall(function()
		local t = XP_TEXT:format(bigNumber(cur), bigNumber(max), math.min(math.ceil(cur * 100 / max), 100))
		local state, name, mult = nil, nil, nil
		if GetRestState then state, name, mult = GetRestState() end
		if EXHAUST_TOOLTIP1 and name and mult then t = t .. EXHAUST_TOOLTIP1:format(name, mult * 100) end
		local wellRested = GetTimeToWellRested and GetTimeToWellRested()
		if IsResting and IsResting() then
			if EXHAUST_TOOLTIP4 and GetXPExhaustion and GetXPExhaustion() and wellRested then
				t = t .. EXHAUST_TOOLTIP4:format(wellRested / 60)
			end
		elseif (state == 4 or state == 5) and EXHAUST_TOOLTIP2 then
			t = t .. EXHAUST_TOOLTIP2
		end
		return t
	end)
	if not ok then return end
	-- Above the open row: the default place (bottom right) is where the ring is.
	GameTooltip:SetOwner(strip, "ANCHOR_TOP")
	GameTooltip:SetText(text)
	GameTooltip:Show()
	xpBar.tooltip = true
end

function hideXPTooltip()
	if xpBar.tooltip and GameTooltip then GameTooltip:Hide() end
	xpBar.tooltip = nil
end

local function buildXPBar()
	xpBar = CreateFrame("StatusBar", "ForeverTouchXPBar", toolbar)
	xpBar:SetPoint("BOTTOMLEFT", toolbar, "BOTTOMLEFT", 0, 0)
	xpBar:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, Layout.XP_BAR_H)
	xpBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	local back = xpBar:CreateTexture(nil, "BACKGROUND", nil, -1)
	back:SetAllPoints()
	back:SetColorTexture(0, 0, 0, 0.5)
	local rested = xpBar:CreateTexture(nil, "BACKGROUND", nil, 1)
	rested:SetPoint("BOTTOMLEFT", xpBar, "BOTTOMLEFT", 0, 0)
	rested:Hide()
	xpBar.rested = rested
	-- Thin dark marks split the bar in ten parts, so progress reads at a glance.
	for i = 1, 9 do
		local mark = xpBar:CreateTexture(nil, "OVERLAY")
		mark:SetSize(1, Layout.XP_BAR_H)
		mark:SetPoint("BOTTOMLEFT", xpBar, "BOTTOMLEFT", Layout.XP_BAR_W * i / 10, 0)
		mark:SetColorTexture(0, 0, 0, 0.6)
	end
	local text = xpBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	text:SetPoint("CENTER", xpBar, "CENTER", 0, 1)
	text:Hide()
	xpBar.text = text
	for _, e in ipairs(XP_EVENTS) do xpBar:RegisterEvent(e) end
	xpBar:SetScript("OnEvent", updateXP)
	xpBar:Hide()
end

local function applyHud()
	if hudApplied or not db.enabled then return end
	hudApplied = true
	hookBlizzard()
	takeButtons()
	updateXP()
end

local function buildToolbar()
	-- The handle: the only part that takes taps while the row is hidden.
	toolbar = CreateFrame("Frame", "ForeverTouchToolbar", UIParent)
	toolbar:SetMovable(true)
	toolbar:SetClampedToScreen(true)
	toolbar:SetSize(Layout.TOOLBAR_HANDLE_W, Layout.TOOLBAR_HANDLE_H)
	toolbar:EnableMouse(true)
	toolbar:SetScript("OnEnter", function(self) if not self.waitLeave then openToolbar() end end)
	toolbar:SetScript("OnLeave", function(self) self.waitLeave = nil end)
	toolbar:SetScript("OnMouseDown", function(self) self.waitLeave = nil; openToolbar() end)
	local mark = toolbar:CreateTexture(nil, "ARTWORK")
	mark:SetSize(Layout.TOOLBAR_HANDLE_W - 20, 6)
	mark:SetPoint("CENTER")
	mark:SetColorTexture(RING_COLOR[1], RING_COLOR[2], RING_COLOR[3], 0.45)
	toolbar.mark = mark
	-- The whole handle takes taps (24 high, easier for a finger than the 10-high bar), so a faint
	-- grey band shows that zone while the experience bar is there, like ConsolePort's backdrop
	-- behind its watch bar (Database.lua: '26606060').
	local zone = toolbar:CreateTexture(nil, "BACKGROUND")
	zone:SetAllPoints()
	zone:SetColorTexture(0.376, 0.376, 0.376, 0.15)
	zone:Hide()
	toolbar.zone = zone
	buildXPBar()
	-- The row opens right above the experience bar, centred on it like ConsolePort's menu, so the
	-- bar and its numbers stay in view (placeStrip moves it left only if the ring reaches it).
	-- It takes no taps itself; only its buttons do.
	strip = CreateFrame("Frame", "ForeverTouchToolbarMenu", toolbar)
	strip:SetPoint("BOTTOM", toolbar, "TOP", 0, 0)
	strip:SetClampedToScreen(true)
	strip:SetSize(Layout.TOOLBAR_HANDLE_W, Layout.TOOLBAR_HANDLE_H)
	strip:SetFrameStrata("HIGH")
	local bg = strip:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.6)
	strip:Hide()
	toolbar:SetShown(db.enabled)
end

-- Moving -----------------------------------------------------------------------

local function makeMover(frame, key, label)
	local m = CreateFrame("Frame", nil, UIParent)
	m:SetFrameStrata("DIALOG")
	m:SetAllPoints(frame)
	m:EnableMouse(true)
	m:RegisterForDrag("LeftButton")
	local bg = m:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.2, 0.8, 0.4, 0.35)
	local text = m:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	text:SetPoint("CENTER")
	text:SetText(label)
	m:SetScript("OnDragStart", function()
		if not InCombatLockdown() then frame:StartMoving() end
	end)
	m:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		if InCombatLockdown() then return end
		local anchor = readAnchor(frame)
		if anchor then db[key] = anchor; applyAnchor(frame, anchor) end
	end)
	m:Hide()
	movers[#movers + 1] = m
	return m
end

local function setUnlocked(value)
	if value and InCombatLockdown() then say("no se puede mover en combate."); return end
	unlocked = value
	for _, m in ipairs(movers) do m:SetShown(value) end
	if value then
		say("arrastra los recuadros verdes y escribe |cffffff00/ft fijar|r al terminar.")
	else
		say("posición guardada.")
	end
end

-- Setup ------------------------------------------------------------------------

local function build()
	if built then return end
	built = true
	buildActions()
	buildUtility()
	buildToolbar()
	makeMover(actions, "actions", "Botones")
	makeMover(utility, "utility", "Menú")
	makeMover(toolbar, "toolbar", "Menú y bolsas")
	applyHud()
	applyLayout()
	applyVisibility()
	applyBindings()
end

local HELP = {
	"|cffffff00/ft on|r o |cffffff00/ft off|r: mostrar u ocultar los botones táctiles (off recarga la interfaz y devuelve las barras de Blizzard).",
	"Abajo: toca la barra de experiencia (la barrita dorada al nivel máximo) para ver el menú y las bolsas; se esconden un segundo después de tocar fuera.",
	"|cffffff00/ft mover|r y |cffffff00/ft fijar|r: colocar los botones arrastrándolos.",
	"|cffffff00/ft escala 1.2|r: tamaño (%.1f a %.1f).",
	"|cffffff00/ft camara girar|r, |cffffff00orbitar|r u |cffffff00off|r: qué hace el stick de cámara.",
	"|cffffff00/ft velocidad 1.5|r: velocidad de la cámara.",
	"|cffffff00/ft redondo on|r u |cffffff00off|r: botones redondos o cuadrados (con /reload).",
	"|cffffff00/ft efectos|r: muestra u oculta el brillo de proc en todos los botones, para verlo sin esperar un proc.",
	"|cffffff00/ft reset|r: volver a la posición y el tamaño de fábrica.",
}

-- After combat: run the deferred changes in a fixed order. Each step runs on its own, so an
-- error in one is reported and the others still run.
local PENDING_ORDER = { "build", "hud", "layout", "visibility", "bindings", "buttonlock" }

local function runStep(key, fn)
	local ok, err = pcall(fn)
	if not ok then
		say("error al aplicar " .. key .. ": " .. tostring(err))
		local handler = geterrorhandler and geterrorhandler()
		if handler then handler(err) end
	end
end

local function runPending()
	local todo = pending
	pending = {}
	for _, key in ipairs(PENDING_ORDER) do
		if todo[key] then runStep(key, todo[key]); todo[key] = nil end
	end
	for key, fn in pairs(todo) do runStep(key, fn) end
end

-- CVAR_UPDATE fires for every setting; only "Lock Action Bars" matters here. Older clients send
-- the option's text key instead of the CVar name.
local LOCK_CVARS = { lockActionBars = true, LOCK_ACTIONBAR_TEXT = true }

local effectsShown = false -- /ft efectos

local CAMERA_WORDS = { girar = "turn", turn = "turn", orbitar = "orbit", orbit = "orbit", off = "off", no = "off" }
local CAMERA_NAMES = { turn = "girar", orbit = "orbitar", off = "off" }

local function slash(msg)
	local cmd, arg = Layout.ParseSlash(msg)
	if not built then say("todavía cargando, prueba en unos segundos."); return end
	if cmd == "on" or cmd == "off" then
		db.enabled = (cmd == "on")
		if not db.enabled and hudApplied then
			-- Blizzard's bars, experience bar, micro menu and bags only go back to normal with a reload.
			say("desactivado; recargando la interfaz para devolver las barras de Blizzard.")
			ReloadUI()
			return
		end
		if db.enabled then outOfCombat("hud", applyHud) end
		applyVisibility(); applyBindings()
		say(db.enabled and "activado." or "desactivado.")
	elseif cmd == "unlock" then
		setUnlocked(true)
	elseif cmd == "lock" then
		setUnlocked(false)
	elseif cmd == "scale" then
		local v = Layout.ParseNumber(arg)
		if not v then say(("escala actual %.2f."):format(db.scale)); return end
		db.scale = Layout.Clamp(v, Layout.SCALE_MIN, Layout.SCALE_MAX)
		applyLayout()
		say(("escala %.2f."):format(db.scale))
	elseif cmd == "camera" then
		local mode = CAMERA_WORDS[arg]
		if not mode then say("modo de cámara: " .. CAMERA_NAMES[db.camera] .. " (usa girar, orbitar u off)."); return end
		db.camera = mode
		applyBindings()
		say("cámara: " .. arg .. ".")
	elseif cmd == "speed" then
		local v = Layout.ParseNumber(arg)
		if not v then say(("velocidad actual %.1f."):format(db.cameraSpeed)); return end
		db.cameraSpeed = Layout.Clamp(v, Layout.SPEED_MIN, Layout.SPEED_MAX)
		say(("velocidad de cámara %.1f."):format(db.cameraSpeed))
	elseif cmd == "round" then
		db.round = not (arg == "off" or arg == "no")
		say("escribe /reload para aplicarlo.")
	elseif cmd == "effects" then
		-- A way to see the round proc glow and the press in game without waiting for a proc.
		effectsShown = not effectsShown
		local n = 0
		for _, b in ipairs(actions.buttons) do
			local art = b.ftArt
			if art and art.glow then
				n = n + 1
				if effectsShown then showGlow(art); art.press:Play() else hideGlow(art) end
			end
		end
		if n == 0 then say("los botones no son redondos (/ft redondo on y /reload).") return end
		say(effectsShown and "brillo de proc encendido en los botones; /ft efectos otra vez lo apaga."
			or "brillo de prueba apagado.")
	elseif cmd == "reset" then
		local enabled = db.enabled
		for k in pairs(db) do db[k] = nil end
		for k, v in pairs(Layout.Normalize(nil)) do db[k] = v end
		db.enabled = enabled
		applyLayout(); applyBindings()
		say("valores de fábrica restaurados.")
	else
		for i, line in ipairs(HELP) do
			say(i == 4 and line:format(Layout.SCALE_MIN, Layout.SCALE_MAX) or line)
		end
	end
end

SLASH_FOREVERTOUCH1 = "/ft"
SLASH_FOREVERTOUCH2 = "/forevertouch"
SlashCmdList.FOREVERTOUCH = slash

FT:RegisterEvent("ADDON_LOADED")
FT:RegisterEvent("PLAYER_LOGIN")
FT:RegisterEvent("PLAYER_REGEN_ENABLED")
FT:RegisterEvent("PLAYER_REGEN_DISABLED")
FT:RegisterEvent("CVAR_UPDATE")
FT:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		ForeverTouchDB = Layout.Normalize(ForeverTouchDB)
		db = ForeverTouchDB
	elseif event == "PLAYER_LOGIN" then
		outOfCombat("build", build)
		local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
		if loaded and (loaded("WoWImito") or loaded("ImitoTouchUI")) then
			say("los addons de WoW Imito también están activos y dibujan sus propios botones; desactívalos en la lista de AddOns para usar ForeverTouch.")
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		if unlocked then
			for _, m in ipairs(movers) do m:Hide() end
			unlocked = false
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		runPending()
	elseif event == "CVAR_UPDATE" and built and LOCK_CVARS[arg1] then
		updateButtonLock()
	end
end)
