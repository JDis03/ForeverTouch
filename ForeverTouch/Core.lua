-- ForeverTouch: large touch buttons and camera keys for WoW Forever on Android (MaliBridge).
-- Own code. Action buttons use LibActionButton-1.0 (see Libs/ and LICENSES.txt).
local ADDON, ns = ...
local Layout = ns.Layout
-- Texts in the client's language (Locale.lua): Spanish for esES and esMX, English otherwise.
local L = ns.Locale.For(GetLocale and GetLocale() or "enUS")
local LAB = LibStub("LibActionButton-1.0")

local FT = CreateFrame("Frame", "ForeverTouchFrame", UIParent)
ns.FT = FT

local db
local built = false
local unlocked = false
-- The ring's spells, locked on their buttons or not (Spells.Apply below; the rest after the editor).
-- loose: the player unlocked them for now; never saved.
local Spells = { loose = false }
local hudApplied = false -- Blizzard bars hidden and micro menu/bags taken this session
local pending = {}
local actions, utility, toolbar
local movers = {}
-- The ring's buttons for the editor: { button, key (slot or "target"), size } in ring units. Extra.lua adds
-- its own, with functions for what differs: place, offset, inView (some are out of sight) and tip.
local ringButtons = {}
local ringCX, ringCY = 0, 0 -- the main button's centre inside the ring frame

-- Puts a ring button where the player placed it in the editor, or on the arc.
local function placeRingButton(entry)
	if entry.place then return entry.place() end
	local x, y = Layout.ButtonOffset(db.buttons, entry.key)
	local s = entry.button:GetScale()
	entry.button:ClearAllPoints()
	entry.button:SetPoint("CENTER", actions, "BOTTOMLEFT", (ringCX + x) / s, (ringCY + y) / s)
end

local function placeRing()
	for _, entry in ipairs(ringButtons) do placeRingButton(entry) end
end

-- The utility row's buttons (bags, map, game menu), each movable on its own in the editor:
-- { button, key, size, index }, offsets saved in db.utilityButtons from the button's place in the row.
local utilityButtons = {}

local function placeUtilityButton(entry)
	local size, gap = Layout.UTILITY_SIZE, Layout.UTILITY_GAP
	local v = db.utilityButtons[entry.key]
	entry.button:ClearAllPoints()
	entry.button:SetPoint("LEFT", utility, "LEFT", (entry.index - 1) * (size + gap) + (v and v.x or 0), v and v.y or 0)
end

local function placeUtility()
	for _, entry in ipairs(utilityButtons) do placeUtilityButton(entry) end
end

-- Editor entries are ring buttons (db.buttons, in the ring frame), the extra buttons around it
-- (db.extraButtons, Extra.lua) or utility row buttons (db.utilityButtons, in the utility frame).
local function entryOffset(entry)
	if entry.offset then return entry.offset() end
	if entry.store == "buttons" then return Layout.ButtonOffset(db.buttons, entry.key) end
	local v = db.utilityButtons[entry.key]
	if v then return v.x, v.y end
	return 0, 0
end

local function placeEntry(entry)
	if entry.store == "utilityButtons" then placeUtilityButton(entry) else placeRingButton(entry) end
end

-- Tooltips -----------------------------------------------------------------------
-- A tap leaves the cursor on the button, so a normal tooltip would stay open. ForeverTouch shows
-- the tooltip itself for a few seconds, owned by its own frame: LibActionButton's own tooltip stays
-- off (LAB_CONFIG.tooltip), because the library calls UpdateTooltip for a button that owns
-- GameTooltip, which moves it back to the default corner, where the ring is. Only a tooltip that
-- ForeverTouch owns is ever hidden here, never another addon's or Blizzard's.
local tipOwner      -- ForeverTouch's frame that owns its tooltips
local tipWatch      -- the owner whose tooltip hides when the time runs out
local tipLeft = 0

local function tipAllowed()
	if unlocked or db.tooltips == "off" then return false end
	return db.tooltips == "always" or not InCombatLockdown()
end

local function tooltipFree()
	return GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden())
end

local function hideTip()
	if tipWatch and tooltipFree() and GameTooltip:GetOwner() == tipWatch then GameTooltip:Hide() end
	tipWatch = nil
	if tipOwner then tipOwner:SetScript("OnUpdate", nil) end
end

local function onTipUpdate(_, elapsed)
	tipLeft = tipLeft - elapsed
	if tipLeft <= 0 then hideTip() end
end

-- Hide owner's tooltip after Layout.TIP_TIME; a new touch starts the time again.
local function watchTip(owner)
	tipWatch, tipLeft = owner, Layout.TIP_TIME
	tipOwner:SetScript("OnUpdate", onTipUpdate)
end

-- Beside the button's group (the ring, or the menu row), on the side away from the screen edge
-- the group is near, so the tooltip covers neither the buttons nor the finger.
local function placeTip(group)
	local x, y = group:GetCenter()
	local W, H = UIParent:GetSize()
	local k = group:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local onRight = x and x * k > W / 2
	local v = (y and y * k > H / 2) and "TOP" or "BOTTOM"
	GameTooltip:ClearAllPoints()
	if onRight then
		GameTooltip:SetPoint(v .. "RIGHT", group, v .. "LEFT", -Layout.TIP_GAP, 0)
	else
		GameTooltip:SetPoint(v .. "LEFT", group, v .. "RIGHT", Layout.TIP_GAP, 0)
	end
end

-- fill writes the tooltip's text and returns false when there is nothing to show (an empty slot).
local function showTip(group, fill)
	if not tipOwner or not tipAllowed() or not tooltipFree() then return end
	GameTooltip:SetOwner(tipOwner, "ANCHOR_NONE")
	placeTip(group)
	if fill() then
		GameTooltip:Show()
		watchTip(tipOwner)
	else
		GameTooltip:Hide()
		tipWatch = nil
	end
end

local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local RING_COLOR = { 0.86, 0.70, 0.30, 0.95 }
-- Round buttons use ConsolePort 3.3.20's art (Artistic License 2.0, Sebastian Lindfors), copied
-- unchanged into Media/ConsolePort/; Media/ConsolePort/NOTICE.txt lists where each file comes from.
local CP_MEDIA = "Interface\\AddOns\\ForeverTouch\\Media\\ConsolePort\\"
local CP_ART = {
	ring = CP_MEDIA .. "Main",               -- the gold ring (Cluster/RoundGold/Main)
	ringLit = CP_MEDIA .. "MainHighlight",   -- its lit version for hover, checked and flashes
	mask = CP_MEDIA .. "Mask",               -- the round icon mask (ConsolePort Button/Mask)
	swipe = CP_MEDIA .. "Round",             -- the round cooldown swipe (Masks/Cooldowns/Round)
	empty = CP_MEDIA .. "EmptyIcon",         -- an empty slot (ConsolePort Button/EmptyIcon)
	procStart = CP_MEDIA .. "RoundStart",    -- proc glow flipbooks (Cluster/Glow/Flipbooks)
	procLoop = CP_MEDIA .. "RoundLoop",
	shadow = CP_MEDIA .. "Shadow",           -- the soft shadow under a button (Button/Shadow)
	bags = CP_MEDIA .. "Bags.png",           -- utility row icons (ConsolePort_Bar Icons/Bags.png,
	map = CP_MEDIA .. "Map.png",             -- Map.png and Menu.png, its icons for opening the
	menu = CP_MEDIA .. "Menu.png",           -- bags, the world map and the game menu)
}
local LBG = LibStub("LibButtonGlow-1.0", true) -- the proc glow LibActionButton uses

BINDING_HEADER_FOREVERTOUCH = "ForeverTouch"
BINDING_NAME_FOREVERTOUCH_CAMERA_UP = L.BINDING_UP
BINDING_NAME_FOREVERTOUCH_CAMERA_DOWN = L.BINDING_DOWN
BINDING_NAME_FOREVERTOUCH_CAMERA_LEFT = L.BINDING_LEFT
BINDING_NAME_FOREVERTOUCH_CAMERA_RIGHT = L.BINDING_RIGHT

local function say(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForeverTouch|r: " .. msg)
end

-- Runs fn now, or after combat when protected frames cannot be changed. quiet: no chat line
-- (for changes Blizzard started, not the player).
local function outOfCombat(key, fn, quiet)
	if InCombatLockdown() then
		if not pending[key] and not quiet then say(L.AFTER_COMBAT) end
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

-- WoW's option "Enable Interact Key": without it the key only works on something already targeted.
-- Same value as Blizzard's checkbox (Enum.SoftTargetEnableFlags.Any, Settings Controls.lua).
local function enableInteract()
	if not (C_CVar and C_CVar.GetCVar and C_CVar.SetCVar) then return end
	local now = C_CVar.GetCVar("SoftTargetInteract")
	if now ~= nil and now ~= "3" then C_CVar.SetCVar("SoftTargetInteract", "3") end
end

local function applyBindings()
	outOfCombat("bindings", function()
		ClearOverrideBindings(FT)
		if db.enabled then
			local plain = Layout.CameraBindings(db.camera)
			-- After ClearOverrideBindings, so this is the player's own binding.
			if Layout.InteractTakes(GetBindingAction(Layout.INTERACT_KEY)) then
				plain[Layout.INTERACT_KEY] = "INTERACTTARGET"
				enableInteract()
			end
			for _, list in ipairs({ plain, Layout.HeldBindings(db.extra, plain, GetBindingAction) }) do
				for key, command in pairs(list) do SetOverrideBinding(FT, false, key, command) end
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
		-- The menu row's tab picks its side again (above, or below at the top of the screen)
		-- after Deshacer, Restablecer or /ft escala move the row while the editor is open.
		for _, m in ipairs(movers) do
			if m.placeTab and m:IsShown() then m.placeTab() end
		end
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
-- Built the way ConsolePort 3.3.20 builds its round action buttons (ConsolePort_Bar/Widget/
-- Cluster/Skins.lua and Buttons.lua), in our own code: the icon at the bottom, the cooldowns and
-- Blizzard's casting fill above it cut by the same round mask, the gold ring and every state
-- texture above that, and the proc glow on top of the ring.

local EMPTY_SLOT_COLOR = { 0.26, 0.23, 0.20, 0.76 } -- ConsolePort's GoldEmptySlotColor
local RING_REST, RING_PRESSED = 0.86, 0.68           -- its ring brightness at rest and pressed
local HOVER_ALPHA, CHECKED_ALPHA = 0.55, 0.67         -- its gold hover and checked opacity
local PROC_LOOP_PADDING, PROC_INTRO_PADDING = 0.2, 0.6
local PROC_LOOP_DURATION, PROC_INTRO_DURATION = 1, 0.4
local PROC_ROWS, PROC_COLUMNS, PROC_FRAMES = 4, 8, 30
local CAST_NATIVE_SIZE = 46 -- the button size Blizzard's casting animation is drawn for
local INTERRUPT_ALPHA, INTERRUPT_DURATION = 0.55, 0.2
local SWIPE_ALPHA = 0.75

-- One round mask for the icon, the empty slot and the casting fill. Blizzard's own icon mask is
-- reused, as ConsolePort does, so the icon is not cut twice.
local function roundMask(button, icon)
	local mask = button.IconMask
	if not mask then
		mask = button:CreateMaskTexture(nil, "BACKGROUND")
		icon:AddMaskTexture(mask)
		button.IconMask = mask
	end
	mask:SetTexture(CP_ART.mask)
	mask:ClearAllPoints()
	mask:SetAllPoints(icon)
	return mask
end

-- No pixel snapping, so the scaled ring stays smooth instead of jagged (ConsolePort does this to
-- its ring and state textures, Skins.lua:25-35 and 128; older clients lack the two methods).
local function sharp(t)
	if t.SetTexelSnappingBias and t.SetSnapToPixelGrid then
		t:SetTexelSnappingBias(0)
		t:SetSnapToPixelGrid(false)
	end
end

-- A ring-sized texture centred on the button.
local function ringTexture(t, file, size)
	sharp(t)
	t:SetTexture(file)
	t:SetTexCoord(0, 1, 0, 1)
	t:ClearAllPoints()
	t:SetPoint("CENTER", 0, 0)
	t:SetSize(size, size)
end

-- The ring and the state textures, ConsolePort's gold design (Skins.lua:39-51 and 120-153,
-- Buttons.lua:382-401). Plain buttons get the ring as a texture of their own.
local function ringArt(button, size)
	local states = {
		{ "NormalTexture", CP_ART.ring }, { "PushedTexture", CP_ART.ring },
		{ "HighlightTexture", CP_ART.ringLit }, { "CheckedTexture", CP_ART.ringLit },
		{ "Border", CP_ART.ringLit }, { "NewActionTexture", CP_ART.ringLit },
		{ "SpellHighlightTexture", CP_ART.ringLit }, { "Flash", CP_ART.ringLit },
	}
	local art = { button = button }
	for _, s in ipairs(states) do
		local key, file = s[1], s[2]
		local t = button[key]
		if not t and key == "HighlightTexture" then t = button:GetHighlightTexture() end
		if not t and key == "PushedTexture" then t = button:GetPushedTexture() end
		if not t and key == "NormalTexture" then t = button:CreateTexture(nil, "OVERLAY") end
		if t then ringTexture(t, file, size); art[key] = t end
	end
	local n, p, h, c, b = art.NormalTexture, art.PushedTexture, art.HighlightTexture, art.CheckedTexture, art.Border
	n:SetDrawLayer("OVERLAY")
	n:SetVertexColor(RING_REST, RING_REST, RING_REST, 1)
	n:SetAlpha(1)
	n:Show()
	p:SetBlendMode("BLEND")
	p:SetDrawLayer("OVERLAY", 2)
	p:SetVertexColor(RING_PRESSED, RING_PRESSED, RING_PRESSED, 1)
	h:SetBlendMode("ADD")
	h:SetAlpha(HOVER_ALPHA)
	if c then c:SetBlendMode("ADD"); c:SetDrawLayer("OVERLAY", 1); c:SetAlpha(CHECKED_ALPHA) end
	if b then b:SetBlendMode("BLEND"); b:SetDrawLayer("OVERLAY", 1); b:SetDesaturated(true) end
	art.ring = n

	-- A tap makes the ring shrink a little and spring back. Both the touch going down and the
	-- click itself start it: a click can come without a mouse-down (a key binding, or a touch
	-- layer that only sends the click), and one tap that sends both plays it once.
	local press = button:CreateAnimationGroup()
	for _, t in ipairs({ n, p }) do
		local pop = press:CreateAnimation("Scale")
		pop:SetTarget(t)
		pop:SetScaleFrom(0.85, 0.85)
		pop:SetScaleTo(1, 1)
		pop:SetDuration(0.2)
		pop:SetSmoothing("OUT")
	end
	art.press = press
	local function play() if not press:IsPlaying() then press:Play() end end
	button:HookScript("OnMouseDown", play)
	button:HookScript("PreClick", play)
	button.ftArt = art
	return art
end

-- ConsolePort's proc glow (Buttons.lua:417-515): a burst flipbook, then a looping one, above the
-- ring and a fifth (loop) or more (burst) bigger than it.
local function procGlow(art, size)
	local button = art.button
	local glow = button:CreateTexture(nil, "OVERLAY", nil, 6)
	local burst = button:CreateTexture(nil, "OVERLAY", nil, 7)
	for _, v in ipairs({ { glow, CP_ART.procLoop, PROC_LOOP_PADDING }, { burst, CP_ART.procStart, PROC_INTRO_PADDING } }) do
		local t, file, pad = v[1], v[2], v[3] * size
		t:SetTexture(file)
		t:SetBlendMode("ADD")
		t:SetPoint("TOPLEFT", art.ring, "TOPLEFT", -pad, pad)
		t:SetPoint("BOTTOMRIGHT", art.ring, "BOTTOMRIGHT", pad, -pad)
		t:Hide()
	end
	local function flipBook(group, target, duration)
		local fb = group:CreateAnimation("FlipBook")
		fb:SetTarget(target)
		fb:SetOrder(1)
		fb:SetDuration(duration)
		fb:SetFlipBookRows(PROC_ROWS)
		fb:SetFlipBookColumns(PROC_COLUMNS)
		fb:SetFlipBookFrames(PROC_FRAMES)
		fb:SetFlipBookFrameWidth(0)
		fb:SetFlipBookFrameHeight(0)
	end
	local loop, intro = button:CreateAnimationGroup(), button:CreateAnimationGroup()
	loop:SetLooping("REPEAT")
	flipBook(loop, glow, PROC_LOOP_DURATION)
	flipBook(intro, burst, PROC_INTRO_DURATION)
	intro:SetScript("OnFinished", function()
		burst:Hide()
		if art.procActive then glow:Show(); loop:Play() end
	end)
	art.glow, art.burst, art.loop, art.intro = glow, burst, loop, intro
end

local function showGlow(art)
	if not art.glow then return end
	art.procActive = true
	if not (art.glow:IsShown() or art.burst:IsShown()) then
		art.burst:Show()
		art.intro:Play()
	end
end

local function hideGlow(art)
	if not art.glow then return end
	art.procActive = nil
	art.loop:Stop(); art.intro:Stop()
	art.glow:Hide(); art.burst:Hide()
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

-- The icon on a frame of its own at the button's old level, the cooldowns and the casting fill one
-- level up, the button (ring and states) two levels up (Skins.lua:179-213).
local function layers(button, icon, mask)
	local level = button:GetFrameLevel()
	button:SetFrameLevel(level + 2)
	local iconFrame = CreateFrame("Frame", nil, button)
	iconFrame:SetAllPoints(button)
	iconFrame:SetFrameLevel(level)
	icon:SetParent(iconFrame)
	icon:SetDrawLayer("BACKGROUND")
	local empty = iconFrame:CreateTexture(nil, "BACKGROUND", nil, -8)
	empty:SetAllPoints(icon)
	empty:SetTexture(CP_ART.empty)
	empty:AddMaskTexture(mask)
	empty:SetDesaturated(true)
	empty:SetVertexColor(unpack(EMPTY_SLOT_COLOR))
	return level + 1
end

-- Cooldowns cut to the round mask's bounds, with ConsolePort's round swipe; the charge timer and
-- the loss-of-control timer keep their edge but run it round. Nothing here draws a square.
local function roundCooldowns(button, mask, level)
	for _, key in ipairs({ "cooldown", "lossOfControlCooldown", "chargeCooldown" }) do
		local cd = button[key]
		if cd then
			cd:ClearAllPoints()
			cd:SetAllPoints(mask)
			if cd.SetUsingParentLevel then cd:SetUsingParentLevel(false) end
			cd:SetFrameLevel(level)
			cd:SetDrawBling(false)
			cd:SetUseCircularEdge(true)
			if key ~= "chargeCooldown" then cd:SetSwipeTexture(CP_ART.swipe) end
		end
	end
	if button.cooldown then button.cooldown:SetSwipeColor(0, 0, 0, SWIPE_ALPHA) end
	if button.lossOfControlCooldown then button.lossOfControlCooldown:SetSwipeColor(0.17, 0, 0, 0.64) end
end

-- Blizzard's casting animation (ActionButtonCastingAnimFrameTemplate, Blizzard_ActionBar/Shared/
-- ActionButtonComponentTemplate.xml:136-210), skinned as ConsolePort does (Skins.lua:199-212 and
-- 280-283): its square masks taken off, the fill, its inner glow and the end burst cut by the round
-- mask, and the whole animation scaled to the button. LibActionButton sets the swipe fully dark
-- when the animation hides (LibActionButton-1.0.lua:2450-2455); ours is a little lighter, so it is
-- set back after it. On Forever LibActionButton shows loss of control on its own timer
-- (Feat_CooldownDurationObject, LibActionButton-1.0.lua:62 and 2253-2275), never on this one, so
-- this cannot cover a red loss-of-control swipe.
local function roundCastAnim(button, mask, level)
	local anim = button.SpellCastAnimFrame
	if not anim then return end
	if anim.SetUsingParentLevel then anim:SetUsingParentLevel(false) end
	anim:SetFrameLevel(level)
	local fill, burst = anim.Fill, anim.EndBurst
	if fill then
		if fill.FillMask then fill.CastFill:RemoveMaskTexture(fill.FillMask) end
		fill.InnerGlowTexture:ClearAllPoints()
		fill.InnerGlowTexture:SetAllPoints(mask)
		fill.InnerGlowTexture:AddMaskTexture(mask)
		fill.CastFill:AddMaskTexture(mask)
	end
	if burst and burst.GlowRing then
		if burst.EndMask then burst.GlowRing:RemoveMaskTexture(burst.EndMask) end
		burst.GlowRing:AddMaskTexture(mask)
	end
	anim:SetScale(button:GetWidth() / CAST_NATIVE_SIZE)
	local cd = button.cooldown
	if cd then anim:HookScript("OnHide", function() cd:SetSwipeColor(0, 0, 0, SWIPE_ALPHA) end) end
end

-- Blizzard's square interrupt border and targeting reticle have no round version; ConsolePort
-- never shows them. The interrupt becomes ConsolePort's round flash (Casting.lua:658-673) and the
-- reticle stays hidden.
local function roundFeedback(button, mask)
	local reticle, interrupt = button.TargetReticleAnimFrame, button.InterruptDisplay
	if reticle then
		reticle:Hide()
		hooksecurefunc(reticle, "Show", reticle.Hide)
	end
	if interrupt then
		local flash = button:CreateTexture(nil, "ARTWORK", nil, 2)
		flash:SetAllPoints(mask)
		flash:AddMaskTexture(mask)
		flash:SetColorTexture(1, 1, 1, 1)
		flash:Hide()
		local group = flash:CreateAnimationGroup()
		local fade = group:CreateAnimation("Alpha")
		fade:SetFromAlpha(INTERRUPT_ALPHA)
		fade:SetToAlpha(0)
		fade:SetDuration(INTERRUPT_DURATION)
		fade:SetSmoothing("OUT")
		group:SetScript("OnFinished", function() flash:Hide() end)
		interrupt:Hide()
		hooksecurefunc(interrupt, "Show", function(self)
			self:Hide()
			flash:Show()
			group:Stop()
			group:Play()
		end)
		button.ftInterrupt = flash
	end
end

-- ConsolePort's soft shadow under a round button (Database.lua:455, Cluster.lua:201-231 and
-- 341-345): a texture on the button's parent, so it lies under every button, 82/64 of the
-- button's size, at 0.3 alpha, a little lower (6 px for ConsolePort's 64 px button, scaled here
-- to each button's size), and shown and hidden with the button. The ring buttons are scaled
-- (buildActions), so the size is taken in the parent's units.
local SHADOW_SIZE, SHADOW_ALPHA, SHADOW_DROP = 82 / 64, 0.3, 6 / 64
local function dropShadow(button)
	local parent = button:GetParent()
	if not parent or button.ftShadow then return end
	local size = button:GetWidth() * button:GetScale()
	local shadow = parent:CreateTexture(nil, "BACKGROUND", nil, 7)
	shadow:SetTexture(CP_ART.shadow)
	sharp(shadow)
	shadow:SetAlpha(SHADOW_ALPHA)
	shadow:SetSize(size * SHADOW_SIZE, size * SHADOW_SIZE)
	shadow:SetPoint("CENTER", button, "CENTER", 0, -size * SHADOW_DROP)
	shadow:SetShown(button:IsShown())
	button:HookScript("OnShow", function() shadow:Show() end)
	button:HookScript("OnHide", function() shadow:Hide() end)
	button.ftShadow = shadow
end

local function skinRound(button)
	button.MasqueSkinned = true -- tells LibActionButton not to restore its square art
	local icon = button.icon or button.Icon
	if not icon then return end
	icon:ClearAllPoints(); icon:SetAllPoints()
	for _, key in ipairs({ "SlotBackground", "SlotArt" }) do
		local t = button[key]
		if t then t:SetAlpha(0); t:Hide() end
	end
	local size = button:GetWidth()
	local mask = roundMask(button, icon)
	local level = layers(button, icon, mask)
	roundCooldowns(button, mask, level)
	roundCastAnim(button, mask, level)
	local art = ringArt(button, size)
	procGlow(art, size)
	roundFeedback(button, mask)
	dropShadow(button)
end

local function trySkin(button)
	if not db.round then return end
	local ok, err = pcall(skinRound, button)
	if not ok then say(L.ROUND_UNAVAILABLE:format(tostring(err))) end
end

-- The target button and the utility row: plain buttons, same ring, mask and empty slot.
local function roundPlain(button, icon)
	local mask = roundMask(button, icon)
	local empty = button:CreateTexture(nil, "BACKGROUND", nil, -8)
	empty:SetAllPoints(icon)
	empty:SetTexture(CP_ART.empty)
	empty:AddMaskTexture(mask)
	empty:SetDesaturated(true)
	empty:SetVertexColor(unpack(EMPTY_SLOT_COLOR))
	ringArt(button, button:GetWidth())
	dropShadow(button)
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

-- Locked spells stay on their buttons, like Bartender4's Button Lock (own code; read in its
-- ActionBar.lua:131-133 and Options/Options.lua:44-56): LibActionButton does not start a drag from a
-- button with "buttonlock". ForeverTouch's own setting decides it, not the game's "Lock Action Bars".
-- The library lets the game's pick-up key (Shift) through; Spells.NewButton stops that too, because Shift
-- now changes the ring and may stay down for long. Dropping a spell on a button always works.
function Spells.Apply()
	outOfCombat("buttonlock", function()
		local locked = db.lockSpells and not Spells.loose
		for _, b in ipairs(actions.buttons) do b:SetAttribute("buttonlock", locked or nil) end
	end, true)
end

-- What the ring shows on each page of the game's bars, and while Shift or Alt is held (db.extra).
function Spells.Pages()
	outOfCombat("pages", function()
		RegisterStateDriver(actions, "page", (Layout.PageDriver(_G, db.extra)))
	end)
end

-- A button for a spell, item or macro, of the given size in its header's units: the ring's twelve and
-- Extra.lua's.
function Spells.NewButton(id, name, header, size)
	local button = LAB:CreateButton(id, name, header, LAB_CONFIG)
	button:SetScale(size / button:GetWidth())
	-- While the spells are unlocked a tap casts when the finger lifts, so starting a drag does not
	-- cast (LibActionButton-1.0.lua:541-549, read only without "buttonlock"; Bartender4 sets it too).
	button:SetAttribute("unlockedpreventdrag", true)
	-- The library's own drag code runs from this attribute (LibActionButton-1.0.lua:411, 481): the lock
	-- goes before it, whatever key is held.
	button:SetAttribute("OnDragStart", 'if self:GetAttribute("buttonlock") then return false end\n'
		.. button:GetAttribute("OnDragStart"))
	trySkin(button)
	actions.buttons[#actions.buttons + 1] = button
	return button
end

-- A plain round button with an icon (the target button and Extra.lua's openers).
function Spells.Round(button, texture)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexture(texture)
	button.icon = icon
	button:SetHighlightTexture(CIRCLE)
	button:SetPushedTexture(CIRCLE)
	if db.round then
		local ok, err = pcall(roundPlain, button, icon)
		if not ok then say(L.ROUND_UNAVAILABLE:format(tostring(err))) end
	end
end

local function buildActions()
	actions = CreateFrame("Frame", "ForeverTouchActions", UIParent, "SecureHandlerStateTemplate")
	actions:SetMovable(true)
	actions:SetClampedToScreen(true)
	actions.buttons = {}

	local l, b, r, t = Layout.ArcBounds()
	actions:SetSize(r - l, t - b)
	local cx, cy = -l, -b -- main button centre inside the frame
	ringCX, ringCY = cx, cy

	local _, maxPage = Layout.PageDriver(_G)
	for _, p in ipairs(Layout.Arc()) do
		local button = Spells.NewButton(p.slot, "ForeverTouchButton" .. p.slot, actions, p.size)
		local entry = { button = button, key = p.slot, size = p.size, store = "buttons" }
		ringButtons[#ringButtons + 1] = entry
		placeRingButton(entry)
		button:SetState(0, "action", p.slot)
		for page = 1, maxPage do
			button:SetState(page, "action", Layout.ActionFor(page, p.slot))
		end
	end

	-- Target button: secure macro, so it works with a real tap even in combat.
	local target = CreateFrame("Button", "ForeverTouchTarget", actions, "SecureActionButtonTemplate")
	target:SetSize(Layout.SMALL_SIZE, Layout.SMALL_SIZE)
	local targetEntry = { button = target, key = "target", size = Layout.SMALL_SIZE, store = "buttons", tip = L.TIP_TARGET }
	ringButtons[#ringButtons + 1] = targetEntry
	placeRingButton(targetEntry)
	target:RegisterForClicks("AnyUp", "AnyDown")
	target:SetAttribute("type", "macro")
	target:SetAttribute("macrotext", "/targetenemy")
	Spells.Round(target, "Interface\\Icons\\Ability_Hunter_SniperShot")
	actions.target = target

	actions:SetAttribute("_onstate-page", [[
		self:SetAttribute("state", newstate)
		control:ChildUpdate("state", newstate)
	]])
	Spells.Pages()
end

local function utilityButton(key, name, texture, setup)
	local size = Layout.UTILITY_SIZE
	local button = setup(name)
	button:SetSize(size, size)
	local entry = { button = button, key = key, size = size, index = Layout.UTILITY_KEYS[key], store = "utilityButtons" }
	utilityButtons[#utilityButtons + 1] = entry
	placeUtilityButton(entry)
	Spells.Round(button, texture)
	return button
end

-- The game menu button. The game menu is only opened by Blizzard's own code: opened by an addon,
-- the menu builds its buttons from addon code and the game then blocks Log Out and Exit Game
-- (Blizzard_GameMenu GameMenuFrame.lua, OnShow -> InitButtons). So Blizzard's game menu button
-- itself (MainMenuMicroButton) is moved onto our round button, made invisible and put on top: a
-- tap is a real click on it. A secure "click" proxy does not work, because that button only acts
-- while the cursor is over it (MainMenuBarMicroButtons.lua:2041-2057). Micro buttons are not
-- protected, so this works in combat too.
local menuSlot, menuHooked
local function placeMenuButton()
	local b = _G.MainMenuMicroButton
	if not (b and menuSlot) then return end
	if b:GetParent() ~= menuSlot then b:SetParent(menuSlot) end
	b:ClearAllPoints()
	b:SetAllPoints(menuSlot)
	b:SetFrameStrata(menuSlot:GetFrameStrata())
	b:SetFrameLevel(menuSlot:GetFrameLevel() + 10)
	b:SetAlpha(0) -- Blizzard sets it back to 1 or 0.5 when it enables or disables the button
end

local function keepMenuInvisible(b)
	if b:GetParent() == menuSlot then b:SetAlpha(0) end
end

local function buildMenuButton()
	local slot = utilityButton("menu", "ForeverTouchMenu", CP_ART.menu, function(name)
		local b = CreateFrame("Button", name, utility)
		b:SetScript("OnClick", function() say(L.NO_GAME_MENU) end)
		return b
	end)
	local blizz = _G.MainMenuMicroButton
	if not blizz then return end
	slot:EnableMouse(false) -- the taps go to Blizzard's button above it
	menuSlot = slot
	placeMenuButton()
	if menuHooked then return end
	menuHooked = true
	blizz:HookScript("OnEnable", keepMenuInvisible)
	blizz:HookScript("OnDisable", keepMenuInvisible)
	blizz:HookScript("OnMouseDown", function()
		local art = slot.ftArt
		if art and not art.press:IsPlaying() then art.press:Play() end
	end)
	-- Safety net: in Forever 1.60.1 neither is a global (OverrideMicroMenuPosition is a MicroMenu
	-- method that moves the whole menu) and the micro menu adds its buttons only once, on load
	-- (MicroMenuContainer.lua:60-108), so the button stays here. Kept for clients that have them.
	for _, fn in ipairs({ "UpdateMicroButtonsParent", "OverrideMicroMenuPosition" }) do
		if type(_G[fn]) == "function" then hooksecurefunc(fn, placeMenuButton) end
	end
end

-- The bags and map buttons open Blizzard's windows through Blizzard's own buttons, with a secure
-- "click" (SecureTemplates.lua SECURE_ACTIONS.click: delegate:Click(button)), so the window opens
-- from Blizzard's code and not ours. In combat the game refuses the rest: ShowUIPanel and HideUIPanel
-- start with CheckProtectedFunctionsAllowed (UIParentPanelManager.lua:853-861, 886 and 920), which
-- turns addon code away before the map shows, with only a chat line and nothing in taint.log. Past
-- that, the pins of a map opened from addon code would call SetPassThroughButtons, a protected
-- function (SimpleScriptRegionAPIDocumentation.lua:665-667; Blizzard_MapCanvas.lua AcquirePin ->
-- CheckMouseButtonPassthrough, MapCanvas_DataProviderBase.lua:288-300). ConsolePort opens both
-- windows through the game's key bindings (TOGGLEWORLDMAP, OPENALLBAGS: ConsolePort/Model/Game/
-- Bindings.lua:135-138), which also run Blizzard's code.
-- Map: the zone name button over the minimap, whose OnClick only calls ToggleWorldMap()
-- (Blizzard_Minimap/Mainline/Minimap.lua:110-112). Bags: the backpack button, whose click toggles
-- the backpack (MainMenuBarBagButtons.lua BagSlotOnClick -> ToggleBag(0); with combined bags that
-- is every bag, and Bagnon replaces the backpack window with its own).
-- A finger that stays down for 0.3 s reaches the game as a right click (MaliBridge, DirectTouchHold.kt),
-- and the zone button asks for left clicks only (Camelot/MinimapZoneTextButton.xml sets no others). So
-- a right click is passed on as a left one, with the names SecureTemplates.lua gives a click on a
-- friendly unit ("helpbutton"; the unit is the player, who is always one).
local function secureClick(getDelegate, fallback)
	return function(name)
		local b = CreateFrame("Button", name, utility, "SecureActionButtonTemplate")
		b:RegisterForClicks("AnyUp", "AnyDown")
		local delegate = getDelegate()
		if delegate then
			b:SetAttribute("type", "click")
			b:SetAttribute("clickbutton", delegate)
			b:SetAttribute("unit", "player")
			b:SetAttribute("*helpbutton2", "LeftButton")
		else
			-- Blizzard's button is missing (another addon removed it): open it from here, out of
			-- combat only, where nothing is blocked.
			b:SetScript("OnClick", function()
				if InCombatLockdown() then say(L.OUT_OF_COMBAT_ONLY) else pcall(fallback) end
			end)
		end
		return b
	end
end

local function zoneButton()
	return _G.MinimapCluster and _G.MinimapCluster.ZoneTextButton
end

local function backpackButton()
	return _G.MainMenuBarBackpackButton
end

local function buildUtility()
	utility = CreateFrame("Frame", "ForeverTouchUtility", UIParent)
	utility:SetMovable(true)
	utility:SetClampedToScreen(true)
	utility:SetSize(Layout.UtilitySize())
	utilityButton("bags", "ForeverTouchBags", CP_ART.bags,
		secureClick(backpackButton, function() if ToggleAllBags then ToggleAllBags() else OpenAllBags() end end))
	ns.Report.Watch(utilityButton("map", "ForeverTouchMap", CP_ART.map,
		secureClick(zoneButton, function() ToggleWorldMap() end)), say)
	buildMenuButton()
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

-- Hiding Blizzard's bars the way ConsolePort 3.3.20 does on Forever without errors
-- (ConsolePort_Bar/Controller/Blizzard/Mainline.lua:1-116; own code). Edit Mode replaces Hide on
-- its bars (EditModeActionBarMixin:HideOverride, ActionBar.lua:280 and 326-336), and that runs
-- Edit Mode code from the addon: every field it writes becomes tainted, and Blizzard's buttons
-- then fail with secret values (SetCooldown) or block actions. So the frame type's own methods
-- are called instead of the frame's fields, the shown state Blizzard keeps is cleared, and the
-- hidden buttons' attribute is set without running their handler.
local frameMethods = GetFrameMetatable and GetFrameMetatable().__index
local function base(frame, method, ...)
	local fn = frameMethods and frameMethods[method] or frame[method]
	return fn(frame, ...)
end

-- Clears a key that addon code may have written on a Blizzard table: set it to nil, then touch
-- numeric keys until the game reports the key as secure again. A known community technique
-- (credited to foxlit; also Bartender4's Util:PurgeKey); we read it in ConsolePort's CPAPI.Purge
-- (ConsolePort/Utils/Utils.lua:255-266).
local PURGE_PROBE, PURGE_LIMIT = "__ftPurge", 100000
local function purge(t, key)
	if type(t) ~= "table" then return end
	t[key] = nil
	if not issecurevariable then return end
	local probe = type(key) == "string" and key or PURGE_PROBE
	if probe ~= key then t[probe] = nil end
	local i = 42
	repeat
		if t[i] == nil then t[i] = nil end
		i = i + 1
	until issecurevariable(t, probe) or i > PURGE_LIMIT
end

-- events: a list of events to stop, or true to stop them all.
local function hideFrame(frame, events)
	if not frame or frame:GetParent() == hiddenParent then return true end
	if blocked(frame) then return false end
	if events == true then
		base(frame, "UnregisterAllEvents")
	elseif events then
		for _, e in ipairs(events) do base(frame, "UnregisterEvent", e) end
	end
	purge(frame, "isShownExternal")
	base(frame, "Hide")
	base(frame, "SetParent", hiddenParent)
	return true
end

-- Events that make Blizzard show the main bar again (combat start/end, dragging a spell).
local MAIN_BAR_EVENTS = { "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID" }

-- Action bars 2 and 3 (bottom left and bottom right): ConsolePort hides them by default too.
local MULTI_BARS = { "MultiBarBottomLeft", "MultiBarBottomRight" }
-- Blizzard's experience and reputation bars; the toolbar's handle shows the experience instead.
-- Only their manager is hidden, as ConsolePort does: the two containers inside it ask their
-- parent to lay them out (StatusTrackingManager.lua:222-228), so they must stay in it.
local STATUS_BARS = { "StatusTrackingBarManager" }

-- Blizzard's buttons of a hidden bar: hidden once and without events, so nothing shows them.
-- statehidden is set without the button's handler, which would update the action from addon
-- code (ActionButton.lua:534-560); the button leaves Blizzard's event and update lists.
local hiddenButtons = {}
local function hideButtons(prefix)
	local ok = true
	for i = 1, 12 do
		local b = _G[prefix .. i]
		if b and not hiddenButtons[b] then
			if blocked(b) then
				ok = false
			else
				base(b, "Hide")
				base(b, "UnregisterAllEvents")
				if frameMethods and frameMethods.SetAttributeNoHandler then
					frameMethods.SetAttributeNoHandler(b, "statehidden", true)
				else
					b:SetAttribute("statehidden", true)
				end
				for _, dispatcher in ipairs({ _G.ActionBarActionEventsFrame, _G.ActionBarButtonUpdateFrame }) do
					if dispatcher then purge(dispatcher.frames, b) end
				end
				hiddenButtons[b] = true
			end
		end
	end
	return ok
end

-- Forever's own gamepad bar: hidden in place, not moved, and hidden again when Blizzard shows it
-- (interface style changes, its binding editor), after combat when it is protected
-- (ConsolePort Mainline.lua:118-146).
local hideGamepadBar
function hideGamepadBar()
	local frame = _G.GamepadMainActionBarFrame
	if not frame or not frame:IsShown() then return true end
	if blocked(frame) then
		outOfCombat("gamepadBar", hideGamepadBar, true)
		return true
	end
	base(frame, "Hide")
	return true
end

-- Blizzard's micro menu goes into the hidden frame before its buttons are taken. Each button
-- taken fires its OnHide, which lays the menu out again (MainMenuBarMicroButtons.lua:505-509) and
-- failed once on a half-emptied menu (GetEdgeButton, MicroMenuContainer.lua:128-137). Parented
-- away, the container skips that layout (MicroMenuContainer.lua:45-49), so the parent changes
-- before Hide. ConsolePort also hides the menu before its toolbar takes the buttons
-- (ConsolePort_Bar/Model/Utils.lua:22-24).
local function hideMicroMenu()
	local menu = _G.MicroMenu
	if not menu or menu:GetParent() == hiddenParent then return true end
	if blocked(menu) then return false end
	base(menu, "UnregisterAllEvents") -- as ConsolePort does on Forever (Mainline.lua:80-92)
	base(menu, "SetParent", hiddenParent)
	purge(menu, "isShownExternal")
	base(menu, "Hide")
	return true
end

local function hideBlizzardBars()
	local ok = hideFrame(_G.MainActionBar or _G.MainMenuBar, MAIN_BAR_EVENTS)
	ok = hideButtons("ActionButton") and ok
	for _, name in ipairs(MULTI_BARS) do
		ok = hideFrame(_G[name], true) and ok
		ok = hideButtons(name .. "Button") and ok
	end
	for _, name in ipairs(STATUS_BARS) do ok = hideFrame(_G[name]) and ok end
	hideGamepadBar()
	-- On Forever ConsolePort also stops the micro menu's and bag bar's events (Mainline.lua:80-92).
	ok = hideMicroMenu() and ok
	ok = hideFrame(_G.BagsBar, true) and ok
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

-- Centred above the experience bar; smaller, or at worst slid left, when the ring needs the room
-- (Layout.RowFit). The buttons' rectangles are turned into the toolbar's units first (each has its
-- own scale).
local function placeStrip()
	local scale, shift = 1, 0
	local tl, tb, tw, th = toolbar:GetRect()
	if tl and actions and actions:IsShown() then
		local boxes = {}
		for _, entry in ipairs(ringButtons) do
			local l, b, w, h = entry.button:GetRect()
			if l and (not entry.inView or entry.inView()) then
				local k = entry.button:GetEffectiveScale() / toolbar:GetEffectiveScale()
				boxes[#boxes + 1] = { l * k, b * k, (l + w) * k, (b + h) * k }
			end
		end
		scale, shift = Layout.RowFit(tl + tw / 2, tb + th, strip:GetWidth(), strip:GetHeight(), boxes)
	end
	strip:SetScale(scale)
	strip:ClearAllPoints()
	strip:SetPoint("BOTTOM", toolbar, "TOP", shift / scale, 0)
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
	"WorldMapMicroButton", "HelpMicroButton", "StoreMicroButton" } -- the game menu button is the gear
local BAG_NAMES = { "CharacterReagentBag0Slot", "CharacterBag3Slot", "CharacterBag2Slot",
	"CharacterBag1Slot", "CharacterBag0Slot", "MainMenuBarBackpackButton", "KeyRingButton" }

-- Micro buttons in Blizzard's order: the micro menu's children (by layoutIndex) and the ones
-- already taken; the client's MICRO_BUTTONS list or our names when there is no micro menu.
local function microButtons()
	local list, seen = {}, {}
	local function add(b, order)
		if b and not seen[b] and b ~= _G.MainMenuMicroButton then -- it lives in the gear slot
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
		-- A slot Blizzard disabled should not show, like the key ring when the character has
		-- none (Camelot MainMenuBarBagButtons.lua:117-120): leave it hidden then.
		if not button.IsEnabled or button:IsEnabled() then button:Show() end
	end
	if not hooked[button] then
		hooked[button] = true
		button:HookScript("OnClick", onToolbarButton)
		if kind == "bag" and button.SetBarExpanded then
			-- Blizzard hides the small bag slots when its bag bar collapses; keep them.
			hooksecurefunc(button, "SetBarExpanded", function(b)
				if hudApplied and b:GetParent() == strip and b:IsEnabled() then b:Show() end
			end)
		end
	end
	return true
end

local taking = false
function takeButtons()
	if not hudApplied or taking then return end
	taking = true
	local ok = hideMicroMenu()
	local list = {}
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
-- Blizzard's bag bar layout anchors the bag slots to its own (hidden) bar again without changing
-- their parent, so the row must be laid out again even when the same buttons are shown.
local function relayout() lastRow = nil; retake() end

local function hookBlizzard()
	for _, fn in ipairs({ "UpdateMicroButtonsParent", "OverrideMicroMenuPosition", "UpdateMicroButtons" }) do
		if type(_G[fn]) == "function" then hooksecurefunc(fn, retake) end
	end
	if _G.BagsBar and _G.BagsBar.Layout then hooksecurefunc(_G.BagsBar, "Layout", relayout) end
	local manager = _G.MainMenuBarBagManager
	if manager and manager.OnExpandBarChanged then hooksecurefunc(manager, "OnExpandBarChanged", relayout) end
	-- The hidden bars stay inside the hidden frame whatever Blizzard shows (Edit Mode shows its
	-- bars when it opens), so nothing runs then. ConsolePort hooks only the gamepad bar's Show.
	local pad = _G.GamepadMainActionBarFrame
	if pad and pad.Show then hooksecurefunc(pad, "Show", function() if hudApplied then hideGamepadBar() end end) end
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
	-- bar and its numbers stay in view (placeStrip makes it fit when the ring reaches it).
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

-- Editor -----------------------------------------------------------------------
-- Own code, after ConsolePort's layout editor (ConsolePort_Bar/View/Config/Config.lua and
-- ConsolePort_Config/Widget/Mover/Mover.lua): a window with Undo, Reset and Done, and every ring
-- button, the target button, the ring, the menu row and the toolbar can be dragged by touch. A
-- move is kept when the finger lifts, snapped to a grid; Undo takes moves back one by one. The
-- window opens from Blizzard's AddOn button by the minimap (ForeverTouch.toc) or with /ft mover.
-- Out of combat only: when combat starts the window closes and a move in progress goes back.

local editor
local handles = {}
local undo = {}
local dragging -- the move in progress: { restore = function }

local function pushUndo(fn) undo[#undo + 1] = fn end

-- A drag on one of the three groups: the frame moves with the finger and is saved as a corner
-- anchor, snapped to the grid.
local function makeMover(frame, key, label, withTab)
	local m = CreateFrame("Frame", nil, UIParent)
	m:SetFrameStrata("DIALOG")
	m:SetFrameLevel(10)
	m:SetAllPoints(frame)
	m:EnableMouse(true)
	m:RegisterForDrag("LeftButton")
	local bg = m:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.2, 0.8, 0.4, 0.35)
	local function startDrag()
		if InCombatLockdown() then return end
		local prev = Layout.Copy(db[key])
		local function restore()
			db[key] = Layout.Copy(prev)
			applyLayout()
		end
		dragging = { mover = m, restore = function() frame:StopMovingOrSizing(); restore() end }
		frame:StartMoving()
		m.restore = restore
	end
	local function stopDrag()
		-- Combat may already have ended this move (closeEditor stops it); StopMovingOrSizing is
		-- protected, so it is only called for a move that is still ours.
		if not dragging or dragging.mover ~= m then return end
		frame:StopMovingOrSizing()
		dragging = nil
		if InCombatLockdown() then return end
		local anchor = readAnchor(frame)
		if anchor then
			anchor.x, anchor.y = Layout.Snap(anchor.x), Layout.Snap(anchor.y)
			db[key] = anchor
			applyAnchor(frame, anchor)
			if m.restore then pushUndo(m.restore) end
		end
		m.restore = nil
		if m.placeTab then m.placeTab() end
	end
	m:SetScript("OnDragStart", startDrag)
	m:SetScript("OnDragStop", stopDrag)
	local text
	if withTab then
		-- A row whose buttons each have a grab circle is covered by them, so the whole row is moved
		-- by a labelled tab just outside it: above the row, or below when the row is at the top.
		local tab = CreateFrame("Frame", nil, m)
		tab:SetFrameStrata("DIALOG")
		tab:SetFrameLevel(60)
		tab:SetHeight(Layout.EDIT_TAB_H)
		tab:EnableMouse(true)
		tab:RegisterForDrag("LeftButton")
		local tbg = tab:CreateTexture(nil, "BACKGROUND")
		tbg:SetAllPoints()
		tbg:SetColorTexture(0.2, 0.8, 0.4, 0.6)
		-- The label belongs to the tab, so the tab's green does not cover and dim it.
		text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		text:SetText(label)
		text:SetPoint("CENTER", tab, "CENTER")
		tab:SetScript("OnDragStart", startDrag)
		tab:SetScript("OnDragStop", stopDrag)
		m.tab = tab
		function m.placeTab()
			local top, screenTop = frame:GetTop(), UIParent:GetTop()
			local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
			-- Clear of the buttons' grab circles, which stick out of the row by this much.
			local gap = (Layout.UTILITY_SIZE * (Layout.EDIT_GRAB - 1) / 2 + 2) * k
			local below = top and screenTop and top * k + gap + Layout.EDIT_TAB_H > screenTop
			tab:ClearAllPoints()
			if below then
				tab:SetPoint("TOPLEFT", m, "BOTTOMLEFT", 0, -gap)
				tab:SetPoint("TOPRIGHT", m, "BOTTOMRIGHT", 0, -gap)
			else
				tab:SetPoint("BOTTOMLEFT", m, "TOPLEFT", 0, gap)
				tab:SetPoint("BOTTOMRIGHT", m, "TOPRIGHT", 0, gap)
			end
		end
	else
		text = m:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		text:SetText(label)
		text:SetPoint("CENTER")
	end
	m:Hide()
	movers[#movers + 1] = m
	return m
end

-- A drag on one ring button: the area the finger grabs is a circle larger than the button, on
-- top of the ring's own mover, and the button follows the finger.
local function onHandleUpdate(h)
	local d = h.drag
	if not d or InCombatLockdown() then return end
	local cx, cy = GetCursorPosition()
	local e = h.entry
	local k = e.button:GetParent():GetEffectiveScale()
	db[e.store][e.key] = { x = d.x + (cx - d.cx) / k, y = d.y + (cy - d.cy) / k }
	placeEntry(e)
end

-- Neighbouring grab circles overlap (they are 1.4 times the button), and the frame that gets the
-- touch is a square. So a drag moves the button whose centre is nearest the finger, whichever
-- handle the game handed it to.
local function nearestHandle(fallback)
	local cx, cy = GetCursorPosition()
	local best, bestD = fallback, math.huge
	for _, h in ipairs(handles) do
		local b = h.entry.button
		local x, y = b:GetCenter()
		if x and (not h.entry.inView or h.entry.inView()) then
			local s = b:GetEffectiveScale()
			local d = (x * s - cx) ^ 2 + (y * s - cy) ^ 2
			if d < bestD then best, bestD = h, d end
		end
	end
	return best
end

local activeHandle -- the handle whose button is being dragged

local function startHandleDrag(grabbed)
	if InCombatLockdown() then return end
	local h = nearestHandle(grabbed)
	local entry = h.entry
	local key = entry.key
	local store = entry.store
	local x, y = entryOffset(entry)
	local cx, cy = GetCursorPosition()
	local prev = Layout.Copy(db[store][key])
	local function restore()
		db[store][key] = Layout.Copy(prev)
		placeEntry(entry)
	end
	h.drag = { x = x, y = y, cx = cx, cy = cy, restore = restore }
	activeHandle = h
	dragging = { restore = function() h.drag = nil; h:SetScript("OnUpdate", nil); activeHandle = nil; restore() end }
	h:SetScript("OnUpdate", onHandleUpdate)
end

local function stopHandleDrag()
	local h = activeHandle
	if not h then return end
	activeHandle = nil
	local d, entry = h.drag, h.entry
	h:SetScript("OnUpdate", nil)
	dragging = nil
	h.drag = nil
	if not d or InCombatLockdown() then return end
	onHandleUpdate({ drag = d, entry = entry })
	local pos = db[entry.store][entry.key]
	pos.x, pos.y = Layout.Snap(pos.x), Layout.Snap(pos.y)
	placeEntry(entry)
	pushUndo(d.restore)
end

local function makeHandle(entry)
	local h = CreateFrame("Button", nil, UIParent)
	h:SetFrameStrata("DIALOG")
	h:SetFrameLevel(50)
	h:EnableMouse(true)
	h:RegisterForDrag("LeftButton")
	h:SetPoint("CENTER", entry.button, "CENTER")
	local mark = h:CreateTexture(nil, "ARTWORK")
	mark:SetAllPoints()
	mark:SetTexture(CIRCLE)
	mark:SetVertexColor(0.3, 0.8, 1, 0.45)
	h.mark = mark
	h.entry = entry
	h:SetScript("OnDragStart", startHandleDrag)
	h:SetScript("OnDragStop", stopHandleDrag)
	h:Hide()
	handles[#handles + 1] = h
	return h
end

local function sizeHandles()
	for _, h in ipairs(handles) do
		local k = h.entry.button:GetParent():GetEffectiveScale() / UIParent:GetEffectiveScale()
		local size = h.entry.size * k * Layout.EDIT_GRAB
		h:SetSize(size, size)
	end
end

local closeEditor

-- The editor window's look -------------------------------------------------------
-- Modelled on ConsolePort 3.3.20's settings windows (own code, no ConsolePort file):
--   rows: a dark band under each setting, 'perks-list-hover' drawn mirrored
--     (ConsolePort_Config/Widget/Settings/Settings.xml CPSetting; ConsolePort_Bar/View/Config/Config.lua:7)
--   tabs: the character select bar's pieces, 'glues-characterselect-tophud-*'
--     (ConsolePort_Config/Widget/Button/Button.lua CPNavBarButton:SetMiddle)
--   header line: 'perks-divider' (ConsolePort/Widget/Popup/Popup.xml CPPopupHeaderBaseTemplate)
--   square buttons: 'common-button-square-gray-up'/'-down' and 'common-icon-redx'
--     (ConsolePort_Config/Widget/Button/Button.xml CPSquareButtonTemplate, View/Config/Config.xml)
--   on/off box: a grey or gold square around a black one with a gold dot when on
--     (ConsolePort_Config/Widget/Settings/Settings.lua, Bool)
-- Every atlas here is one Forever 1.60.1's own interface uses. If the client lacks one, a plain
-- colour takes its place, so the window always draws.
local LOOK = {
	checked = { 1, 0.7451, 0 },   -- ConsolePort's colour for "on" (Settings.lua COLOR_CHECKED)
	off = { 0.25, 0.25, 0.25 },   -- its colour for "off"
	gold = { 1, 0.82, 0 },        -- Blizzard's gold text
	white = { 1, 1, 1 },
	grey = { 0.6, 0.6, 0.6 },
	edge = { 0.45, 0.45, 0.5, 1 },
	danger = { 1, 0.35, 0.3 },
}

-- An atlas from the game, mirrored if asked, or a plain colour when the game lacks it.
local function lookAtlas(tex, atlas, mirror, r, g, b, a)
	local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
	if not info then
		tex:SetColorTexture(r or 0, g or 0, b or 0, a or 0)
		return false
	end
	if mirror and (info.file or info.filename) then
		tex:SetTexture(info.file or info.filename)
		tex:SetTexCoord(info.rightTexCoord, info.leftTexCoord, info.topTexCoord, info.bottomTexCoord)
	else
		tex:SetAtlas(atlas)
	end
	return true
end

-- A one pixel frame around a region, as ConsolePort's simple backdrop draws it.
local function lookEdge(frame, color)
	local lines = {}
	for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local line = frame:CreateTexture(nil, "BORDER")
		line:SetColorTexture(unpack(color or LOOK.edge))
		line:SetPoint(side[1], frame, side[1], 0, 0)
		line:SetPoint(side[2], frame, side[2], 0, 0)
		if i <= 2 then line:SetHeight(1) else line:SetWidth(1) end
		lines[i] = line
	end
	return lines
end

local function paintEdge(lines, color)
	for _, line in ipairs(lines) do line:SetColorTexture(unpack(color)) end
end

-- A flat button for a finger: dark inside, thin frame, gold text, gold wash while pressed.
local function lookButton(b, font)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.05, 0.05, 0.75)
	b.edge = lookEdge(b)
	local text = b:CreateFontString(nil, "OVERLAY", font or "GameFontNormalMed2")
	text:SetPoint("CENTER", b, "CENTER", 0, 0)
	b:SetFontString(text)
	b.label = text
	local pushed = b:CreateTexture(nil, "ARTWORK")
	pushed:SetAllPoints()
	pushed:SetColorTexture(LOOK.checked[1], LOOK.checked[2], LOOK.checked[3], 0.25)
	b:SetPushedTexture(pushed)
	b:SetPushedTextOffset(1, -1)
	return b
end

-- ConsolePort's square button (grey stone, pressed in when touched), with a sign or an icon.
local function lookSquare(b, sign, iconAtlas)
	local up = b:CreateTexture(nil, "BACKGROUND")
	up:SetAllPoints()
	lookAtlas(up, "common-button-square-gray-up", false, 0.12, 0.12, 0.14, 0.95)
	local down = b:CreateTexture(nil, "BACKGROUND")
	down:SetAllPoints()
	lookAtlas(down, "common-button-square-gray-down", false, 0.3, 0.25, 0.05, 0.95)
	b:SetPushedTexture(down)
	if iconAtlas then
		local icon = b:CreateTexture(nil, "ARTWORK")
		icon:SetSize(24, 24)
		icon:SetPoint("CENTER", b, "CENTER", 0, 0)
		if not lookAtlas(icon, iconAtlas) then
			icon:Hide()
			sign = sign or "X"
		end
		b.icon = icon
	end
	local text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	text:SetPoint("CENTER", b, "CENTER", 0, 1)
	b:SetFontString(text)
	b.label = text
	if sign then b:SetText(sign) end
	b:SetPushedTextOffset(1, -1)
	return b
end

-- ConsolePort's on/off box: grey frame when off; gold frame and gold dot when on.
local function lookCheck(parent)
	local border = parent:CreateTexture(nil, "ARTWORK", nil, 1)
	border:SetSize(26, 26)
	local fill = parent:CreateTexture(nil, "ARTWORK", nil, 2)
	fill:SetSize(22, 22)
	fill:SetPoint("CENTER", border, "CENTER", 0, 0)
	fill:SetColorTexture(0, 0, 0, 1)
	local dot = parent:CreateTexture(nil, "ARTWORK", nil, 3)
	dot:SetSize(14, 14)
	dot:SetPoint("CENTER", border, "CENTER", 0, 0)
	dot:SetColorTexture(LOOK.checked[1], LOOK.checked[2], LOOK.checked[3], 1)
	local check = { border = border, fill = fill, dot = dot }
	function check.set(on)
		local c = on and LOOK.checked or LOOK.off
		border:SetColorTexture(c[1], c[2], c[3], 1)
		dot:SetShown(on and true or false)
	end
	return check
end

local function editorButton(name, label, x, onClick)
	local b = lookButton(CreateFrame("Button", name, editor))
	b:SetSize(Layout.EDITOR_BUTTON_W, 40)
	b:SetPoint("BOTTOM", editor, "BOTTOM", x, 12)
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

local function resetPositions()
	local prev = {
		buttons = Layout.Copy(db.buttons), extraButtons = Layout.Copy(db.extraButtons), utilityButtons = Layout.Copy(db.utilityButtons),
		actions = Layout.Copy(db.actions), utility = Layout.Copy(db.utility), toolbar = Layout.Copy(db.toolbar),
	}
	pushUndo(function()
		for k, v in pairs(prev) do db[k] = Layout.Copy(v) end
		placeRing()
		placeUtility()
		applyLayout()
	end)
	local d = Layout.DEFAULTS
	db.buttons, db.extraButtons, db.utilityButtons = {}, {}, {}
	db.actions, db.utility, db.toolbar = Layout.Copy(d.actions), Layout.Copy(d.utility), Layout.Copy(d.toolbar)
	placeRing()
	placeUtility()
	applyLayout()
end

-- Opciones and Avanzado tabs --------------------------------------------------------
-- Like ConsolePort's settings (ConsolePort_Config/Widget/Settings/Settings.lua): one row per
-- setting, its name on the left and its control on the right. A value has buttons on both sides
-- (its Number and Select rows step with the d-pad; here they are buttons for a finger), a yes/no
-- setting is one button, and every row reads the saved settings each time it is shown, so the
-- window and the /ft commands stay in step. The editor closes in combat, so nothing here is
-- changed in combat; the setters below still defer what is protected (applyLayout, applyBindings).
local Options = {}        -- the setters, shared with /ft (defined with the slash commands)
local optionRows = {}     -- { tab = "options" | "advanced", refresh = function }
local effectsShown = false -- /ft efectos and "Probar brillo de proc"
local editorTab = "mover"
local TAB_ROWS = { mover = 0, options = 6, advanced = 4, extra = 7, bags = 7, chat = 7 }
local CAMERA_MODES = { "turn", "orbit", "off" }
local CAMERA_LABELS = { turn = L.CAMERA_TURN, orbit = L.CAMERA_ORBIT, off = L.CAMERA_OFF }
local TIP_LABELS = { off = L.TIP_OFF, nocombat = L.TIP_NOCOMBAT, always = L.TIP_ALWAYS }

local function refreshOptions()
	for _, row in ipairs(optionRows) do row.refresh() end
end

local function optionRow(tab, index, label)
	local row = CreateFrame("Frame", nil, editor)
	row:SetSize(Layout.EDITOR_W - 24, Layout.EDITOR_ROW_H)
	row:SetPoint("TOPLEFT", editor, "TOPLEFT", 12, -(Layout.EDITOR_TOP + (index - 1) * Layout.EDITOR_ROW_H))
	-- ConsolePort's row band: dark on the left, fading out to the right, 4 px apart.
	local band = row:CreateTexture(nil, "BACKGROUND")
	band:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
	band:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 2)
	lookAtlas(band, "perks-list-hover", true, 1, 1, 1, 0.05)
	row.band = band
	local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightMed2")
	text:SetPoint("LEFT", row, "LEFT", 14, 0)
	text:SetText(label)
	row.label, row.tab = text, tab
	row:Hide()
	optionRows[#optionRows + 1] = row
	return row
end

-- x is measured from the row's right edge.
local function rowButton(row, label, width, x, onClick, square)
	local b = CreateFrame("Button", nil, row)
	if square then lookSquare(b) else lookButton(b) end
	b:SetSize(width, square and width or 40)
	b:SetPoint("RIGHT", row, "RIGHT", x, 0)
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

-- A value between two buttons: - and + for a number, < and > for a list.
local function stepperRow(tab, index, label, less, more, step, show)
	local row = optionRow(tab, index, label)
	local w, box = Layout.EDITOR_STEP_W, 128
	row.more = rowButton(row, more, w, 0, function() step(1) end, true)
	row.less = rowButton(row, less, w, -(w + box), function() step(-1) end, true)
	-- The value in a dark box, as ConsolePort's number field.
	local well = CreateFrame("Frame", nil, row)
	well:SetSize(box - 8, 40)
	well:SetPoint("CENTER", row, "RIGHT", -(w + box / 2), 0)
	local wellBg = well:CreateTexture(nil, "BACKGROUND")
	wellBg:SetAllPoints()
	wellBg:SetColorTexture(0.05, 0.05, 0.05, 0.6)
	lookEdge(well, { 0.3, 0.3, 0.33, 1 })
	row.well = well
	local value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	value:SetPoint("CENTER", row, "RIGHT", -(w + box / 2), 0)
	value:SetWidth(box - 16) -- a long word is cut short inside the box, never over the buttons
	row.value = value
	row.refresh = function() value:SetText(show()) end
	return row
end

local function toggleRow(tab, index, label, get, set)
	local row = optionRow(tab, index, label)
	local function flip() set(not get()) end
	row.button = rowButton(row, "", 120, 0, flip)
	row.check = lookCheck(row.button)
	row.check.border:SetPoint("LEFT", row.button, "LEFT", 12, 0)
	row.button.label:ClearAllPoints()
	row.button.label:SetPoint("CENTER", row.button, "CENTER", 14, 0)
	-- As in ConsolePort, a tap anywhere on the row turns it on or off.
	row:EnableMouse(true)
	row:SetScript("OnMouseUp", flip)
	row.refresh = function()
		local on = get() and true or false
		row.button:SetText(on and L.YES or L.NO)
		row.check.set(on)
	end
	return row
end

-- An action that cannot be undone from the window: the first tap asks, the second one does it.
local function actionRow(tab, index, label, buttonLabel, run, warning)
	local row = optionRow(tab, index, label)
	row.button = rowButton(row, buttonLabel, 168, 0, function()
		if row.armed then
			row.armed = false
			run()
		else
			row.armed = true
			row.button:SetText(L.CONFIRM)
			row.button.label:SetTextColor(unpack(LOOK.danger))
			paintEdge(row.button.edge, LOOK.danger)
			if warning then say(warning) end
		end
	end)
	row.refresh = function()
		row.armed = false
		row.button:SetText(buttonLabel)
		row.button.label:SetTextColor(unpack(LOOK.gold))
		paintEdge(row.button.edge, LOOK.edge)
	end
	return row
end

local selectTab
local function buildOptionRows()
	stepperRow("options", 1, L.ROW_SIZE, "-", "+", function(dir)
		Options.setScale(Layout.StepValue(db.scale, dir, Layout.SCALE_STEP, Layout.SCALE_MIN, Layout.SCALE_MAX))
	end, function() return Layout.ShortNumber(db.scale) end)
	stepperRow("options", 2, L.ROW_CAMERA, "<", ">", function(dir)
		Options.setCamera(Layout.Cycle(CAMERA_MODES, db.camera, dir))
	end, function() return CAMERA_LABELS[db.camera] or db.camera end)
	stepperRow("options", 3, L.ROW_SPEED, "-", "+", function(dir)
		Options.setSpeed(Layout.StepValue(db.cameraSpeed, dir, Layout.SPEED_STEP, Layout.SPEED_MIN, Layout.SPEED_MAX))
	end, function() return Layout.ShortNumber(db.cameraSpeed) end)
	toggleRow("options", 4, L.ROW_MINIMAP,
		function() return not db.minimap.hide end, function(on) Options.setMinimapHidden(not on) end)
	stepperRow("options", 5, L.ROW_TOOLTIPS, "<", ">", function(dir)
		Options.setTooltips(Layout.Cycle(Layout.TIP_MODES, db.tooltips, dir))
	end, function() return TIP_LABELS[db.tooltips] or db.tooltips end)
	toggleRow("options", 6, L.ROW_LOCK_SPELLS,
		function() return db.lockSpells end, function(on) Options.setLockSpells(on) end)
	toggleRow("advanced", 1, L.ROW_ROUND,
		function() return db.round end, function(on) Options.setRound(on) end)
	toggleRow("advanced", 2, L.ROW_EFFECTS,
		function() return effectsShown end, function(on) Options.setEffects(on) end)
	actionRow("advanced", 3, L.ROW_RESET, L.BUTTON_RESET_ALL, function() Options.resetAll() end, L.RESET_WARNING)
	actionRow("advanced", 4, L.ROW_OFF, L.BUTTON_OFF, function() Options.setEnabled(false) end)
	-- The buttons around the ring and what the ring shows with Shift or Alt held (Extra.lua).
	local Extra = ns.Extra
	toggleRow("extra", 1, L.ROW_EXTRA_ON, function() return Extra.Settings().on end, Extra.SetOn)
	stepperRow("extra", 2, L.ROW_EXTRA_VIEW, "-", "+", function(dir) Extra.SetView(Extra.Settings().view + dir) end,
		function() return tostring(Extra.Settings().view) end)
	stepperRow("extra", 3, L.ROW_EXTRA_SIZE, "-", "+", function(dir)
		Extra.SetSize(Layout.StepValue(Extra.Settings().size, dir, Extra.SIZE_STEP, Extra.MIN_SIZE, Extra.MAX_SIZE))
	end, function() return Layout.ShortNumber(Extra.Settings().size) end)
	local pages = { [0] = L.HELD_NONE, [Extra.BAR2] = L.HELD_SECOND, [Extra.BAR3] = L.HELD_THIRD, [Extra.FREE] = L.HELD_FREE }
	for i, label in ipairs({ L.ROW_HELD_SHIFT, L.ROW_HELD_ALT, L.ROW_HELD_BOTH }) do
		local which = Extra.HELD[i]
		stepperRow("extra", 3 + i, label, "<", ">", function(dir)
			Extra.SetHeld(which, Layout.Cycle(Extra.PAGES, Extra.Settings()[which], dir))
		end, function() return pages[Extra.Settings()[which]] end)
	end
	actionRow("extra", 7, L.ROW_EXTRA_RESET, L.BUTTON_RESET, function() Extra.Reset() end)
	function Extra.OnChange()
		refreshOptions()
		if unlocked and editorTab == "mover" then selectTab("mover") end -- /ft extra: other buttons are in view
	end
	-- The bag window's settings (Bags.lua): the same values as its own gear and /ft bags.
	local Bags = ns.Bags
	toggleRow("bags", 1, L.ROW_BAGS_ON, function() return (Bags.Settings()) end, function(on) Bags.SetOn(on) end)
	stepperRow("bags", 2, L.ROW_BAGS_SIZE, "-", "+", function(dir)
		local _, scale = Bags.Settings()
		Bags.SetScale(Layout.StepValue(scale, dir, Bags.SCALE_STEP, Bags.MIN_SCALE, Bags.MAX_SCALE))
	end, function() return Layout.ShortNumber(select(2, Bags.Settings())) end)
	stepperRow("bags", 3, L.BAGS_COLUMNS, "-", "+", function(dir)
		Bags.SetColumns(select(3, Bags.Settings()) + dir)
	end, function() return tostring(select(3, Bags.Settings())) end)
	toggleRow("bags", 4, L.ROW_BAGS_ROW, function() return select(4, Bags.Settings()) end, function(on) Bags.SetRow(on) end)
	toggleRow("bags", 5, L.ROW_BAGS_KEYS, function() return select(5, Bags.Settings()) end, function(on) Bags.SetKeys(on) end)
	toggleRow("bags", 6, L.ROW_BAGS_OTHERS, function() return select(6, Bags.Settings()) end, function(on) Bags.SetOthers(on) end)
	actionRow("bags", 7, L.ROW_BAGS_RESET, L.BUTTON_RESET, function() Bags.Reset() end)
	Bags.OnChange = refreshOptions
	-- The chat's look (Chat.lua). No on the first row gives the game's own chat back.
	local Chat = ns.Chat
	toggleRow("chat", 1, L.ROW_CHAT_ON, Chat.IsOn, Chat.SetOn)
	stepperRow("chat", 2, L.ROW_CHAT_TEXT, "-", "+", function(dir)
		Chat.SetText(Chat.Settings().text + dir * Chat.TEXT_STEP)
	end, function() return tostring(Chat.Settings().text) end)
	stepperRow("chat", 3, L.ROW_CHAT_HOLD, "<", ">", function(dir)
		Chat.SetHold(Layout.Cycle(Chat.HOLDS, Chat.Settings().hold, dir))
	end, function()
		local s = Chat.Settings().hold
		return s == 0 and L.CHAT_ALWAYS or ("%d s"):format(s)
	end)
	stepperRow("chat", 4, L.ROW_CHAT_BACK, "-", "+", function(dir)
		Chat.SetBack(Layout.StepValue(Chat.Settings().back, dir, Chat.BACK_STEP, Chat.MIN_BACK, Chat.MAX_BACK))
	end, function() return ("%d%%"):format(Chat.Settings().back * 100 + 0.5) end)
	toggleRow("chat", 5, L.ROW_CHAT_SLIDE, function() return Chat.Settings().slide end, Chat.SetSlide)
	toggleRow("chat", 6, L.ROW_CHAT_DRAG, function() return Chat.Settings().drag end, Chat.SetDrag)
	stepperRow("chat", 7, L.ROW_CHAT_SCALE, "-", "+", function(dir)
		Chat.SetScale(Layout.StepValue(Chat.Settings().scale, dir, Chat.SCALE_STEP, Chat.MIN_SCALE, Chat.MAX_SCALE))
	end, function() return Layout.ShortNumber(Chat.Settings().scale) end)
	Chat.OnChange = refreshOptions
end

function selectTab(name)
	if not TAB_ROWS[name] then return end
	editorTab = name
	local moving = name == "mover"
	if not moving and dragging then
		-- A finger still on a button when another tab is tapped: that move goes back.
		local d = dragging
		dragging = nil
		d.restore()
	end
	for _, m in ipairs(movers) do
		if moving and m.placeTab then m.placeTab() end
		m:SetShown(moving)
	end
	if moving then sizeHandles() end -- the extra buttons' size may have changed on their tab
	for _, h in ipairs(handles) do h:SetShown(moving and (not h.entry.inView or h.entry.inView())) end
	editor.undo:SetShown(moving)
	editor.reset:SetShown(moving)
	editor.hint:SetShown(moving)
	editor:SetHeight(Layout.EditorHeight(TAB_ROWS[name]))
	for _, row in ipairs(optionRows) do row:SetShown(row.tab == name) end
	refreshOptions()
	local tab = editor.tabs[name]
	editor.tabMark:ClearAllPoints()
	editor.tabMark:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 0, 1)
	editor.tabMark:SetPoint("TOPRIGHT", tab, "BOTTOMRIGHT", 0, 1)
	editor.tabLit:ClearAllPoints()
	editor.tabLit:SetPoint("TOPLEFT", tab, "TOPLEFT", 0, -4)
	editor.tabLit:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, 0)
	for key, b in pairs(editor.tabs) do b.label:SetTextColor(unpack(key == name and LOOK.white or LOOK.gold)) end
	editor.inner:SetShown(not moving)
end

-- The window sits at the top centre, clear of the ring in the bottom right corner.
local function buildEditor()
	-- A dark panel with the game's tooltip frame, like the bag window's.
	editor = CreateFrame("Frame", "ForeverTouchEditor", UIParent, "TooltipBackdropTemplate")
	editor:SetFrameStrata("DIALOG")
	editor:SetFrameLevel(100)
	editor:SetSize(Layout.EDITOR_W, Layout.EDITOR_H)
	editor:SetPoint("TOP", UIParent, "TOP", 0, -60)
	editor:EnableMouse(true) -- taps on the window do not reach the world
	editor:SetBackdropColor(0.03, 0.03, 0.05, 0.94)
	editor:SetBackdropBorderColor(0.6, 0.6, 0.65, 1)
	-- A lighter band behind the title and tabs, and a darker inside behind the rows (ConsolePort's
	-- inner frame), both over the panel and under every button.
	local sheen = editor:CreateTexture(nil, "ARTWORK", nil, -8)
	sheen:SetPoint("TOPLEFT", editor, "TOPLEFT", 4, -4)
	sheen:SetPoint("TOPRIGHT", editor, "TOPRIGHT", -4, -4)
	sheen:SetHeight(Layout.EDITOR_TOP - 12)
	sheen:SetColorTexture(1, 1, 1, 1)
	sheen:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.07))
	local inner = editor:CreateTexture(nil, "ARTWORK", nil, -7)
	inner:SetPoint("TOPLEFT", editor, "TOPLEFT", 8, -(Layout.EDITOR_TOP - 6))
	inner:SetPoint("BOTTOMRIGHT", editor, "BOTTOMRIGHT", -8, Layout.EDITOR_BOTTOM - 4)
	inner:SetColorTexture(1, 1, 1, 1)
	inner:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.45), CreateColor(0.09, 0.09, 0.11, 0.45))
	editor.inner = inner
	-- The name in gold, as ConsolePort's windows have theirs; on Mover, what to do beside it.
	local title = editor:CreateFontString(nil, "OVERLAY", "Fancy22Font")
	title:SetPoint("TOPLEFT", editor, "TOPLEFT", 16, -16)
	title:SetTextColor(unpack(LOOK.gold))
	title:SetText(L.TITLE)
	editor.title = title
	local hint = editor:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	hint:SetPoint("LEFT", title, "RIGHT", 12, 0)
	hint:SetPoint("RIGHT", editor, "RIGHT", -56, 0)
	hint:SetJustifyH("LEFT")
	hint:SetText(L.MOVER_HINT)
	editor.hint = hint
	-- ConsolePort's close square with the red X; it does what Listo does.
	local close = lookSquare(CreateFrame("Button", "ForeverTouchEditorClose", editor), nil, "common-icon-redx")
	close:SetSize(44, 44)
	close:SetPoint("TOPRIGHT", editor, "TOPRIGHT", -6, -6)
	close:SetScript("OnClick", function() closeEditor() end)
	editor.close = close
	-- Tabs, like the mockup: Mover (drag the buttons), Opciones and Avanzado.
	editor.tabs = {}
	local tw = Layout.EDITOR_TAB_W
	local tabList = { { "mover", L.TAB_MOVER, "ForeverTouchEditorTabMover" },
		{ "options", L.TAB_OPTIONS, "ForeverTouchEditorTabOptions" },
		{ "advanced", L.TAB_ADVANCED, "ForeverTouchEditorTabAdvanced" },
		{ "extra", L.TAB_EXTRA, "ForeverTouchEditorTabExtra" },
		{ "bags", L.TAB_BAGS, "ForeverTouchEditorTabBags" },
		{ "chat", L.TAB_CHAT, "ForeverTouchEditorTabChat" } }
	-- The tabs are the character select screen's top bar pieces, side by side, as ConsolePort's
	-- own bar of sections draws them; the chosen one is lit with a gold line under it.
	for i, info in ipairs(tabList) do
		local b = CreateFrame("Button", info[3], editor)
		b:SetSize(tw, Layout.EDITOR_TAB_H)
		b:SetPoint("TOP", editor, "TOP", (i - (#tabList + 1) / 2) * tw, -Layout.EDITOR_TAB_Y)
		local bg = b:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		lookAtlas(bg, "glues-characterselect-tophud-middle-bg", false, 0.1, 0.1, 0.12, 0.9)
		if i < #tabList then
			local bar = b:CreateTexture(nil, "ARTWORK")
			bar:SetSize(2, Layout.EDITOR_TAB_H - 8)
			bar:SetPoint("RIGHT", b, "RIGHT", 1, 0)
			lookAtlas(bar, "glues-characterselect-tophud-bg-divider", false, 0.4, 0.4, 0.45, 0.8)
		end
		local text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalMed2")
		text:SetPoint("CENTER", b, "CENTER", 0, 0)
		b:SetFontString(text)
		b.label = text
		b:SetText(info[2])
		b:SetPushedTextOffset(1, -1)
		b:SetScript("OnClick", function() if not InCombatLockdown() then selectTab(info[1]) end end)
		editor.tabs[info[1]] = b
	end
	local lit = editor:CreateTexture(nil, "ARTWORK")
	lookAtlas(lit, "glues-characterselect-tophud-selected-middle", false, 1, 0.82, 0, 0.12)
	editor.tabLit = lit
	local mark = editor:CreateTexture(nil, "OVERLAY")
	mark:SetHeight(3)
	if not lookAtlas(mark, "glues-characterselect-tophud-selected-line-middle") then
		mark:SetColorTexture(LOOK.checked[1], LOOK.checked[2], LOOK.checked[3], 1)
	end
	editor.tabMark = mark
	-- ConsolePort's header line under the tabs.
	local line = editor:CreateTexture(nil, "ARTWORK")
	line:SetHeight(3)
	line:SetPoint("TOPLEFT", editor, "TOPLEFT", 16, -(Layout.EDITOR_TAB_Y + Layout.EDITOR_TAB_H + 4))
	line:SetPoint("TOPRIGHT", editor, "TOPRIGHT", -16, -(Layout.EDITOR_TAB_Y + Layout.EDITOR_TAB_H + 4))
	lookAtlas(line, "perks-divider", false, 0.6, 0.6, 0.65, 0.5)
	local step = Layout.EDITOR_BUTTON_W + 8
	editor.undo = editorButton("ForeverTouchEditorUndo", L.BUTTON_UNDO, -step, function()
		if InCombatLockdown() then return end
		local fn = table.remove(undo)
		if not fn then say(L.NOTHING_TO_UNDO) return end
		fn()
	end)
	editor.reset = editorButton("ForeverTouchEditorReset", L.BUTTON_RESET, 0, function()
		if not InCombatLockdown() then resetPositions() end
	end)
	-- Like Bartender4: a move is saved in the settings table at once (db), and the game writes
	-- that table to disk on logout, exit through the game menu or /reload. No reload here.
	editor.done = editorButton("ForeverTouchEditorDone", L.BUTTON_DONE, step, function() closeEditor() end)
	buildOptionRows()
	editor:Hide()
	for _, entry in ipairs(ringButtons) do makeHandle(entry) end
	for _, entry in ipairs(utilityButtons) do makeHandle(entry) end
end

-- Unlocking the spells ---------------------------------------------------------------
-- The touch version of holding Shift: while the spells are unlocked they can be dragged to another
-- button or off the ring. It lasts until the player locks them again, the editor opens or combat
-- starts, and it is not saved. Meanwhile every ring button has a light blue edge.
do
	local LOOSE_COLOR = { 0.25, 0.85, 1 }
	local LOOSE_SIZE = 1.06 -- of the ring; the ring's buttons are only 4 units apart
	local looseMarks

	-- Round buttons: ConsolePort's lit ring in light blue over the gold one, and once more on top as
	-- light so it stands out. Square ones: a line on each side.
	local function looseMark(button)
		local size, marks = button:GetWidth(), {}
		if button.ftArt then
			for i, blend in ipairs({ "BLEND", "ADD" }) do
				local t = button:CreateTexture(nil, "OVERLAY", nil, 2 + i)
				ringTexture(t, CP_ART.ringLit, size * LOOSE_SIZE)
				t:SetDesaturated(true)
				t:SetBlendMode(blend)
				t:SetVertexColor(unpack(LOOSE_COLOR))
				marks[i] = t
			end
		else
			for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
				local t = button:CreateTexture(nil, "OVERLAY", nil, 3)
				t:SetColorTexture(unpack(LOOSE_COLOR))
				t:SetPoint(side, button, side, 0, 0)
				if i <= 2 then t:SetSize(size, 3) else t:SetSize(3, size) end
				marks[i] = t
			end
		end
		return marks
	end

	function Spells.SetLoose(loose)
		Spells.loose = loose
		Spells.Apply()
		ns.Extra.SetLoose(loose)
		if loose and not looseMarks then
			looseMarks = {}
			for _, b in ipairs(actions.buttons) do
				for _, t in ipairs(looseMark(b)) do looseMarks[#looseMarks + 1] = t end
			end
		end
		for _, t in ipairs(looseMarks or {}) do t:SetShown(loose) end
	end

	-- Ends the unlock, if there is one, and says so.
	function Spells.Lock(message)
		if not Spells.loose then return end
		Spells.SetLoose(false)
		say(message)
	end

	function Spells.Toggle()
		if not built then say(L.LOADING) return end
		if Spells.loose then return Spells.Lock(L.SPELLS_LOCKED) end
		if InCombatLockdown() then say(L.SPELLS_NO_COMBAT) return end
		if not db.enabled then say(L.SPELLS_OFF) return end
		if unlocked then say(L.SPELLS_EDITOR) return end
		if not db.lockSpells then say(L.SPELLS_ALWAYS) return end
		Spells.SetLoose(true)
		say(L.SPELLS_LOOSE)
	end
end

local function openEditor(tab)
	if InCombatLockdown() then say(L.NO_EDIT_IN_COMBAT) return end
	if not db.enabled then say(L.EDITOR_OFF) return end
	if unlocked then
		if tab then selectTab(tab) end
		return
	end
	Spells.Lock(L.SPELLS_LOCKED)
	unlocked = true
	hideTip()
	undo = {}
	ns.Extra.CloseRing()
	editor:Show()
	selectTab(tab or "mover")
	if editorTab == "mover" then say(L.EDITOR_HINT) end
end

-- cancel: combat started. The move in progress goes back; finished moves stay.
function closeEditor(cancel)
	if not unlocked then return end
	unlocked = false
	if dragging then
		local d = dragging
		dragging = nil
		outOfCombat("editor", d.restore, true)
	end
	for _, m in ipairs(movers) do m:Hide() end
	for _, h in ipairs(handles) do h:Hide(); h.drag = nil; h:SetScript("OnUpdate", nil) end
	editor:Hide()
	undo = {}
	if cancel then
		say(L.EDITOR_COMBAT)
	else
		say(L.EDITOR_DONE)
	end
end

local function toggleEditor()
	if not built then say(L.LOADING) return end
	if unlocked then closeEditor() else openEditor() end
end

-- Blizzard's AddOn button by the minimap calls this (AddonCompartmentFunc in ForeverTouch.toc).
function ForeverTouch_OnAddonCompartmentClick()
	toggleEditor()
end

-- Minimap button -----------------------------------------------------------------
-- Own code (no LibDBIcon): a round button on the minimap's edge, like the ones Bartender4 and
-- other addons put there. A tap opens the editor; a drag slides it around the edge and the angle
-- is saved; holding it for Layout.HOLD_TIME unlocks or locks the ring's spells. /ft minimapa hides
-- or shows it.
local minimapButton

local function placeMinimapButton()
	if not minimapButton then return end
	local x, y = Layout.MinimapButtonOffset(db.minimap.angle, Minimap:GetWidth())
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
	minimapButton:SetShown(not db.minimap.hide)
end

-- One touch does one thing: whatever comes first (the hold, a drag or a click) takes it, and the rest
-- of the same touch does nothing. A right click counts as a hold, because MaliBridge can send a
-- still finger as one: right button down and up after 0.3 s, and no left button at all
-- (DirectTouchHold.kt and TouchGestureConfig.kt in the user's DroidDeck fork).
local function minimapTouch(b)
	local touch -- the left button's press: { start, taken, lifted }
	local sliding = false

	local function takeTouch()
		-- The click comes right after the finger lifts; later than that it is another touch.
		if touch and touch.lifted and GetTime() - touch.lifted > Layout.TOUCH_END then touch = nil end
		if touch and touch.taken then return false end
		if touch then touch.taken = true end
		return true
	end

	-- Measured with the game's clock and not by adding up frames: after a long frame the first one
	-- would count time from before the finger came down.
	local function onHold(self)
		if GetTime() - touch.start < Layout.HOLD_TIME then return end
		self:SetScript("OnUpdate", nil)
		if takeTouch() then Spells.Toggle() end
	end

	local function onDrag()
		local cx, cy = GetCursorPosition()
		local s = Minimap:GetEffectiveScale()
		local mx, my = Minimap:GetCenter()
		if not mx then return end
		db.minimap.angle = Layout.AngleFrom(cx / s - mx, cy / s - my)
		placeMinimapButton()
	end

	b:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		touch = { start = GetTime() }
		self:SetScript("OnUpdate", onHold)
	end)
	b:SetScript("OnMouseUp", function(self, button)
		if button ~= "LeftButton" or not touch then return end
		touch.lifted = GetTime()
		if not sliding then self:SetScript("OnUpdate", nil) end
	end)
	b:SetScript("OnClick", function(_, button)
		if not takeTouch() then return end
		if button == "RightButton" then Spells.Toggle() else toggleEditor() end
	end)
	b:SetScript("OnDragStart", function(self)
		if not takeTouch() then return end -- the finger moved after a hold: the button stays
		sliding = true
		self:SetScript("OnUpdate", onDrag)
	end)
	b:SetScript("OnDragStop", function(self)
		if not sliding then return end
		sliding = false
		if touch then touch.lifted = GetTime() end
		self:SetScript("OnUpdate", nil)
		onDrag()
		db.minimap.angle = math.floor(db.minimap.angle + 0.5) % 360
		placeMinimapButton()
	end)
	b:SetScript("OnHide", function(self)
		touch, sliding = nil, false
		self:SetScript("OnUpdate", nil)
	end)
end

local function buildMinimapButton()
	if not Minimap then return end
	local size = Layout.MINIMAP_BUTTON_SIZE
	local b = CreateFrame("Button", "ForeverTouchMinimapButton", Minimap)
	b:SetSize(size, size)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
	b:RegisterForClicks("AnyUp")
	b:RegisterForDrag("LeftButton")
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("CENTER")
	bg:SetSize(size * 0.8, size * 0.8)
	bg:SetTexture(CIRCLE)
	bg:SetVertexColor(0, 0, 0, 0.75)
	local ring = b:CreateTexture(nil, "ARTWORK")
	ring:SetPoint("CENTER")
	ring:SetSize(size * 0.8, size * 0.8)
	ring:SetTexture(CP_ART.ring) -- ForeverTouch's gold ring, as on its buttons
	b.icon = ring
	-- Blizzard's round border (Interface\Minimap\MiniMap-TrackingBorder, a 64 px file), placed
	-- around the icon as Forever's loot frame places it around a 24 px icon: top-left corner 8 px
	-- left and 7 px above the icon's (GroupLootFrame.xml:85-97), scaled to this icon.
	local f = size * 0.8 / 24
	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetSize(64 * f, 64 * f)
	border:SetPoint("TOPLEFT", ring, "TOPLEFT", -8 * f, 7 * f)
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	b:SetHighlightTexture(CIRCLE)
	b:GetHighlightTexture():SetVertexColor(1, 0.85, 0.4, 0.3)
	minimapTouch(b)
	minimapButton = b
	placeMinimapButton()
end

-- Setup ------------------------------------------------------------------------

-- The buttons with a spell or item show it (LibActionButton's SetTooltip, nothing for an empty slot);
-- target, the extra rings' openers, bags and map show their name. The game menu button keeps Blizzard's own tooltip,
-- which hides after the same time.
local function buildTooltips()
	tipOwner = CreateFrame("Frame", "ForeverTouchTipOwner", UIParent)
	tipOwner:SetSize(1, 1)
	tipOwner:SetPoint("BOTTOMLEFT")
	local function ringTip(b, text)
		local function fill()
			if text then
				GameTooltip:SetText(text)
			elseif b.HasAction and b:HasAction() then
				b:SetTooltip()
			else
				return false
			end
			return true
		end
		b:HookScript("OnEnter", function() showTip(ns.Extra.Group() or actions, fill) end)
		b:HookScript("OnLeave", hideTip)
	end
	for _, entry in ipairs(ringButtons) do ringTip(entry.button, entry.tip) end
	for _, b in ipairs(ns.Extra.RingButtons()) do ringTip(b) end
	local names = { bags = L.TIP_BAGS, map = L.TIP_MAP }
	for _, entry in ipairs(utilityButtons) do
		local text = names[entry.key]
		if text then
			entry.button:HookScript("OnEnter", function()
				showTip(utility, function() GameTooltip:SetText(text); return true end)
			end)
			entry.button:HookScript("OnLeave", hideTip)
		end
	end
	local mmb = _G.MainMenuMicroButton
	if mmb and menuSlot and mmb:GetParent() == menuSlot then
		mmb:HookScript("OnEnter", function(self)
			if not tooltipFree() or GameTooltip:GetOwner() ~= self then return end
			if tipAllowed() then watchTip(self) else GameTooltip:Hide() end
		end)
	end
end

local function build()
	if built then return end
	built = true
	buildActions()
	ns.Extra.Build(db, { -- the buttons around the ring (Extra.lua)
		actions = actions, ring = ringButtons, centre = function() return ringCX, ringCY end,
		spell = Spells.NewButton, round = Spells.Round, held = function() Spells.Pages(); applyBindings() end,
		outOfCombat = outOfCombat, say = say, texts = L,
	})
	Spells.Apply()
	buildUtility()
	buildToolbar()
	makeMover(actions, "actions", L.MOVER_RING)
	makeMover(utility, "utility", L.MOVER_ROW, true)
	makeMover(toolbar, "toolbar", L.MOVER_TOOLBAR)
	buildEditor()
	buildMinimapButton()
	buildTooltips()
	applyHud()
	applyLayout()
	applyVisibility()
	applyBindings()
	ns.Bags.Start(db) -- every bag in one window (Bags.lua)
	ns.Chat.Start(db) -- the chat's look (Chat.lua)
end

local HELP = {}
for i, key in ipairs(ns.Locale.HELP) do HELP[i] = L[key] end

-- After combat: run the deferred changes in a fixed order. Each step runs on its own, so an
-- error in one is reported and the others still run.
local PENDING_ORDER = { "build", "hud", "layout", "extra", "visibility", "pages", "bindings", "buttonlock" }

local function runStep(key, fn)
	local ok, err = pcall(fn)
	if not ok then
		say(L.STEP_ERROR:format(key, tostring(err)))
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

local CAMERA_WORDS = { girar = "turn", turn = "turn", orbitar = "orbit", orbit = "orbit", off = "off", no = "off" }
local CAMERA_NAMES = { turn = L.CAMERA_TURN, orbit = L.CAMERA_ORBIT, off = "off" } -- off is also the command word

-- Setters shared by /ft and the editor's Opciones and Avanzado tabs. Each one saves the setting,
-- applies it and refreshes the window's rows; /ft adds its chat message.
function Options.setScale(v)
	db.scale = Layout.Clamp(v, Layout.SCALE_MIN, Layout.SCALE_MAX)
	applyLayout()
	if unlocked then sizeHandles() end
	refreshOptions()
end

function Options.setCamera(mode)
	db.camera = mode
	applyBindings()
	refreshOptions()
end

function Options.setTooltips(mode)
	db.tooltips = mode
	refreshOptions()
end

function Options.setLockSpells(on)
	db.lockSpells = on and true or false
	Spells.Apply()
	refreshOptions()
end

function Options.setSpeed(v)
	db.cameraSpeed = Layout.Clamp(v, Layout.SPEED_MIN, Layout.SPEED_MAX)
	refreshOptions()
end

function Options.setRound(on)
	db.round = on and true or false
	refreshOptions()
	say(L.RELOAD_TO_APPLY)
end

function Options.setMinimapHidden(hide)
	db.minimap.hide = hide and true or false
	placeMinimapButton()
	refreshOptions()
end

-- A way to see the round proc glow and the press in game without waiting for a proc. Returns the
-- number of round buttons it changed (0: the buttons are square).
function Options.setEffects(on)
	local n = 0
	for _, b in ipairs(actions.buttons) do
		local art = b.ftArt
		if art and art.glow then
			n = n + 1
			if on then showGlow(art); art.press:Play() else hideGlow(art) end
		end
	end
	effectsShown = n > 0 and on or false
	refreshOptions()
	if n == 0 then say(L.NOT_ROUND) end
	return n
end

function Options.resetAll()
	local enabled = db.enabled
	for k in pairs(db) do db[k] = nil end
	for k, v in pairs(Layout.Normalize(nil)) do db[k] = v end
	db.enabled = enabled
	undo = {}
	outOfCombat("ring", placeRing, true)
	-- The row holds secure buttons (bags, map), so it is protected in combat like the ring.
	outOfCombat("utility", placeUtility, true)
	placeMinimapButton()
	applyLayout(); applyBindings()
	ns.Extra.Apply()
	Spells.Pages()
	Spells.SetLoose(false)
	ns.Bags.Sync(); ns.Bags.Refresh()
	ns.Chat.Refresh()
	if unlocked then selectTab(editorTab) end
	refreshOptions()
	say(L.RESET_DONE)
end

function Options.setEnabled(on)
	db.enabled = on and true or false
	if not db.enabled then Spells.Lock(L.SPELLS_LOCKED) end
	if not db.enabled and hudApplied then
		-- Blizzard's bars, experience bar, micro menu and bags only go back to normal with a reload.
		say(L.OFF_RELOAD)
		ReloadUI()
		return
	end
	if db.enabled then outOfCombat("hud", applyHud) else closeEditor() end
	applyVisibility(); applyBindings()
	ns.Bags.Sync()
	ns.Chat.Refresh()
	say(db.enabled and L.ON or L.OFF)
end

local function slash(msg)
	local cmd, arg = Layout.ParseSlash(msg)
	if not built then say(L.LOADING); return end
	if cmd == "on" or cmd == "off" then
		Options.setEnabled(cmd == "on")
	elseif cmd == "unlock" then
		openEditor()
	elseif cmd == "lock" then
		closeEditor()
	elseif cmd == "options" then
		openEditor("options")
	elseif cmd == "scale" then
		local v = Layout.ParseNumber(arg)
		if not v then say(L.SCALE_NOW:format(db.scale)); return end
		Options.setScale(v)
		say(L.SCALE_SET:format(db.scale))
	elseif cmd == "camera" then
		local mode = CAMERA_WORDS[arg]
		if not mode then say(L.CAMERA_MODE:format(CAMERA_NAMES[db.camera])); return end
		Options.setCamera(mode)
		say(L.CAMERA_SET:format(arg))
	elseif cmd == "speed" then
		local v = Layout.ParseNumber(arg)
		if not v then say(L.SPEED_NOW:format(db.cameraSpeed)); return end
		Options.setSpeed(v)
		say(L.SPEED_SET:format(db.cameraSpeed))
	elseif cmd == "round" then
		Options.setRound(not (arg == "off" or arg == "no"))
	elseif cmd == "effects" then
		if Options.setEffects(not effectsShown) == 0 then return end
		say(effectsShown and L.EFFECTS_ON or L.EFFECTS_OFF)
	elseif cmd == "report" then
		ns.Report.Print(say)
	elseif cmd == "minimap" then
		Options.setMinimapHidden(not db.minimap.hide)
		say(db.minimap.hide and L.MINIMAP_HIDDEN or L.MINIMAP_SHOWN)
	elseif cmd == "spells" then
		Spells.Toggle()
	elseif cmd == "bags" then
		ns.Bags.Slash(arg)
	elseif cmd == "chat" then
		ns.Chat.Slash(arg)
	elseif cmd == "extra" then
		ns.Extra.Slash(arg)
	elseif cmd == "reset" then
		Options.resetAll()
	else
		for i, line in ipairs(HELP) do
			say(line:find("%.1f", 1, true) and line:format(Layout.SCALE_MIN, Layout.SCALE_MAX) or line)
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
FT:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		ForeverTouchDB = Layout.Normalize(ForeverTouchDB)
		db = ForeverTouchDB
		ns.Report.Start()
	elseif event == "PLAYER_LOGIN" then
		outOfCombat("build", build)
		local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
		if loaded and (loaded("WoWImito") or loaded("ImitoTouchUI")) then
			say(L.IMITO)
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		if unlocked then closeEditor(true) end
		-- The game blocks changes to secure buttons right after this event, not during it.
		Spells.Lock(L.SPELLS_COMBAT)
		if built then ns.Extra.Combat() end
		if db.tooltips ~= "always" then hideTip() end
	elseif event == "PLAYER_REGEN_ENABLED" then
		runPending()
	end
end)
