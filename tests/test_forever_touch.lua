-- Offline tests for the ForeverTouch addon (run by ./init.sh: lua5.1 tests/test_forever_touch.lua ForeverTouch).
-- Layout.lua is tested directly; Core.lua is smoke-tested against a small mock of the
-- WoW API to catch nil calls, wrong wiring and combat handling before testing in game.
local ROOT = (arg and arg[1]) or "ForeverTouch"
local passed, failed = 0, 0

local function check(cond, name)
	if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end

local function near(a, b) return math.abs(a - b) < 1e-6 end

local function load(file, ns)
	local chunk = assert(loadfile(ROOT .. "/" .. file))
	return chunk("ForeverTouch", ns)
end

-- Layout -----------------------------------------------------------------------
local ns = {}
load("Layout.lua", ns)
local L = ns.Layout
check(L ~= nil, "Layout loaded")

local d = L.Normalize(nil)
check(d.enabled == true and d.scale == 1.0 and d.camera == "turn" and d.round == true, "defaults")
check(d.actions ~= L.DEFAULTS.actions, "defaults are copied, not shared")
local n = L.Normalize({ enabled = false, scale = 9, camera = "bogus", cameraSpeed = 0 / 0,
	actions = { point = "TOPLEFT", x = 10, y = -20 }, utility = { point = "NOPE", x = 1, y = 2 } })
check(n.enabled == false, "keeps enabled=false")
check(n.scale == L.SCALE_MAX, "clamps scale")
check(n.camera == "turn", "bad camera falls back")
check(n.cameraSpeed == 1.0, "NaN speed falls back")
check(n.actions.point == "TOPLEFT" and n.actions.x == 10 and n.actions.y == -20, "keeps valid anchor")
check(n.utility == "auto", "bad utility anchor falls back to auto")
check(n.toolbar.point == "BOTTOM" and n.toolbar.x == L.DEFAULTS.toolbar.x, "missing toolbar anchor uses the default")
check(L.Normalize({ actions = { point = "TOP", x = 0 / 0, y = 0 } }).actions.point == "BOTTOMRIGHT", "NaN anchor falls back")
check(L.Normalize({ scale = 0.1 }).scale == L.SCALE_MIN, "clamps small scale")
check(L.Normalize("junk").scale == 1.0, "non-table settings")

-- Version 1 settings: untouched old defaults move to the new places, moved ones stay.
local v1 = L.Normalize({ version = 1, actions = { point = "BOTTOMRIGHT", x = -40, y = 36 },
	utility = { point = "RIGHT", x = -10, y = 40 } })
check(v1.version == 2 and v1.actions.x == -285 and v1.actions.y == 60 and v1.utility == "auto", "v1 defaults migrate")
local moved = L.Normalize({ actions = { point = "BOTTOMRIGHT", x = -100, y = 50 }, utility = { point = "TOPRIGHT", x = -5, y = -200 } })
check(moved.actions.x == -100 and moved.utility.point == "TOPRIGHT", "moved positions survive the migration")
local v2 = L.Normalize({ version = 2, actions = { point = "BOTTOMRIGHT", x = -40, y = 36 }, utility = "auto",
	toolbar = { point = "BOTTOMLEFT", x = 300, y = 10 } })
check(v2.actions.x == -40 and v2.utility == "auto" and v2.toolbar.point == "BOTTOMLEFT", "v2 settings are kept as they are")

-- Toolbar row: buttons left to right with padding and gaps.
local xs, rw, rh = L.Row({ 32, 32, 36 }, { 40, 40, 36 })
check(xs[1] == L.TOOLBAR_PAD and xs[2] == L.TOOLBAR_PAD + 32 + L.TOOLBAR_GAP and xs[3] == xs[2] + 32 + L.TOOLBAR_GAP, "row x positions")
check(rw == 2 * L.TOOLBAR_PAD + 100 + 2 * L.TOOLBAR_GAP and rh == 40 + 2 * L.TOOLBAR_PAD, "row size")
local _, ew, eh = L.Row({}, {})
check(ew == 2 * L.TOOLBAR_PAD and eh == 2 * L.TOOLBAR_PAD, "empty row")

local arc = L.Arc()
check(#arc == 12, "12 action buttons")
local seen = {}
for _, p in ipairs(arc) do seen[p.slot] = true end
local all = true
for i = 1, 12 do all = all and seen[i] == true end
check(all, "slots 1..12 each used once")
check(arc[1].slot == 1 and arc[1].x == 0 and arc[1].y == 0 and arc[1].size == L.MAIN_SIZE, "slot 1 is the main button")
local tx, ty = L.TargetOffset()
local circles = {}
for _, p in ipairs(arc) do circles[#circles + 1] = p end
circles[#circles + 1] = { slot = "target", x = tx, y = ty, size = L.SMALL_SIZE }
local overlap = false
for i = 1, #circles do
	for j = i + 1, #circles do
		local a, b = circles[i], circles[j]
		local dist = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
		if dist < (a.size + b.size) / 2 + 4 then overlap = true; print("  overlap", a.slot, b.slot, dist) end
	end
end
check(not overlap, "buttons do not overlap (4 px gap)")
local allLeftUp = true
for _, p in ipairs(circles) do allLeftUp = allLeftUp and p.x <= 1e-9 and p.y >= -1e-9 end
check(allLeftUp, "arc opens to the left and up from the corner")
local l, b, r, t = L.ArcBounds()
check(near(l, -L.OUTER_RADIUS - L.SMALL_SIZE / 2) and near(b, -L.MAIN_SIZE / 2) and near(r, L.MAIN_SIZE / 2), "arc bounds")
check(t > L.OUTER_RADIUS and t - b < 0.4 * 768 and r - l < 0.4 * 768, "arc fits in 40% of the screen height")

-- Default places on the user's phone (UI about 1664 x 768): the ring plus the utility row on top
-- fit on screen at the largest scale, and the toolbar (12 menu buttons and 6 bags) stays below
-- and left of the ring.
local D = L.DEFAULTS
local uw, uh = L.UtilitySize()
check(uw == 3 * 44 + 2 * 8 and uh == 44, "utility row size")
check(D.actions.y + (t - b + L.UTILITY_GAP + uh) * L.SCALE_MAX <= 768, "ring and utility row fit at the largest scale")
local widths, heights = {}, {}
for i = 1, 12 do widths[i], heights[i] = 32, 40 end
for i = 13, 18 do widths[i], heights[i] = L.TOOLBAR_BAG_SIZE, L.TOOLBAR_BAG_SIZE end
local _, tw, th = L.Row(widths, heights)
check(D.toolbar.y + L.TOOLBAR_HANDLE_H <= D.actions.y, "the handle (experience bar) stays below the ring at any scale")
check(1664 / 2 + D.toolbar.x + L.XP_BAR_W / 2 <= 1664 + D.actions.x - (r - l), "the experience bar ends left of the ring at scale 1")
check(L.TOOLBAR_HANDLE_H <= th, "the handle is not taller than the row that opens over it")
-- The open row is centred over the experience bar, from y toolbar.y + handle height upwards,
-- and slides left only when the ring reaches it.
local rowCx = 1664 / 2 + D.toolbar.x
check(L.RowShift(rowCx, tw, 1664 + D.actions.x - (r - l)) == 0, "at scale 1 the full row sits centred over the experience bar")
local bigLeft = 1664 + D.actions.x - (r - l) * L.SCALE_MAX
local bigShift = L.RowShift(rowCx, tw, bigLeft)
check(bigShift < 0 and near(rowCx + tw / 2 + bigShift, bigLeft - L.TOOLBAR_RING_GAP), "at the largest scale it slides left just clear of the ring")
check(rowCx - tw / 2 + bigShift >= 0, "open row stays on screen")
check(L.RowShift(100, 300, 1000) == 0 and L.RowShift(200, 300, 300) == -50, "never slides past the left edge of the screen")

check(L.XPText(6502, 11400, 570) == "XP: 6502 / 11400 (+5%)", "experience text with the rested part, as ConsolePort writes it")
check(L.XPText(10, 100, 0) == "XP: 10 / 100" and L.XPText(1, 0, 5) == "XP: 1 / 0", "no rested part, no division by zero")
check(L.XPText(10, 100, 0, nil, "PX") == "PX: 10 / 100", "client's word for experience")
local a = L.AnchorFromRect(1500, 20, 200, 300, 1663, 768)
check(a.point == "BOTTOMRIGHT" and near(a.x, 1700 - 1663) and near(a.y, 20), "anchor bottom right")
a = L.AnchorFromRect(10, 600, 100, 100, 1663, 768)
check(a.point == "TOPLEFT" and near(a.x, 10) and near(a.y, 700 - 768), "anchor top left")

local driver, maxPage = L.PageDriver({ GetVehicleBarIndex = function() return 12 end,
	GetOverrideBarIndex = function() return 14 end, GetTempShapeshiftBarIndex = function() return 13 end })
check(driver:find("%[overridebar%] 14") and driver:find("%[vehicleui%]%[possessbar%] 12")
	and driver:find("%[shapeshift%] 13") and driver:sub(-1) == "1", "page driver uses client indexes")
check(maxPage == 14, "max page follows client indexes")
local _, defaultMax = L.PageDriver({})
check(defaultMax == 18, "default max page")
check(L.ActionFor(1, 1) == 1 and L.ActionFor(2, 12) == 24 and L.ActionFor(7, 3) == 75, "action slots")

local turn = L.CameraBindings("turn")
check(turn.LEFT == "TURNLEFT" and turn.RIGHT == "TURNRIGHT" and turn.UP == "FOREVERTOUCH_CAMERA_UP"
	and turn.DOWN == "FOREVERTOUCH_CAMERA_DOWN", "turn bindings")
local orbit = L.CameraBindings("orbit")
check(orbit.LEFT == "FOREVERTOUCH_CAMERA_LEFT" and orbit.RIGHT == "FOREVERTOUCH_CAMERA_RIGHT", "orbit bindings")
check(next(L.CameraBindings("off")) == nil, "off has no bindings")

local function parse(msg) local c, x = L.ParseSlash(msg); return c .. "|" .. x end
check(parse("") == "help|", "empty slash")
check(parse("  Escala 1,3 ") == "scale|1,3", "spanish scale with comma")
check(parse("mover") == "unlock|" and parse("fijar") == "lock|", "mover/fijar")
check(parse("camara orbitar") == "camera|orbitar" and parse("cámara girar") == "camera|girar", "camera words")
check(parse("xyz 1") == "help|1", "unknown command")
check(L.ParseNumber("1,5") == 1.5 and L.ParseNumber(" 2 ") == 2, "numbers with comma or point")
check(L.ParseNumber("nan") == nil and L.ParseNumber("-nan") == nil, "NaN is not a number")
check(L.ParseNumber("abc") == nil and L.ParseNumber("") == nil and L.ParseNumber(nil) == nil, "text is not a number")

-- Core smoke test with a mock WoW API ---------------------------------------------
local calls = { bindings = {}, drivers = {}, protectedInCombat = 0, chat = {} }
local inCombat = false
local frames = {}

-- Strict mock: each widget type only has the methods the real WoW widget has (the subset this
-- addon may use). A misspelled or missing method is nil, so calling it fails the test the way it
-- would fail in game. Plain fields (button.IconMask, button.Border...) are nil unless set.
local REGION = { "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "GetSize", "GetWidth", "GetHeight",
	"Show", "Hide", "SetShown", "IsShown", "SetAlpha", "GetRect", "GetParent", "CreateAnimationGroup" }
local KINDS = {
	texture = { "SetTexture", "SetTexCoord", "SetVertexColor", "SetBlendMode", "SetColorTexture",
		"AddMaskTexture", "RemoveMaskTexture", "SetAtlas" },
	animgroup = { "CreateAnimation", "Play", "Stop", "IsPlaying", "SetLooping" },
	animation = { "SetScaleFrom", "SetScaleTo", "SetFromAlpha", "SetToAlpha", "SetDuration", "SetSmoothing" },
	mask = { "SetTexture" },
	font = { "SetText" },
	cooldown = { "SetSwipeTexture", "SetUseCircularEdge", "SetSwipeColor" },
	frame = { "SetScale", "GetScale", "GetEffectiveScale", "SetAttribute", "GetAttribute", "SetScript", "GetScript",
		"RegisterEvent", "UnregisterEvent", "CreateTexture", "CreateMaskTexture", "CreateFontString", "SetMovable",
		"SetClampedToScreen", "StartMoving", "StopMovingOrSizing", "EnableMouse", "RegisterForDrag",
		"SetFrameStrata", "SetUserPlaced", "SetDontSavePosition", "Execute", "IsProtected",
		"HookScript", "IsMouseOver", "SetParent", "UnregisterAllEvents", "GetChildren", "SetFrameLevel", "GetFrameLevel" },
}
KINDS.button = { "RegisterForClicks", "SetHighlightTexture", "SetPushedTexture", "GetHighlightTexture",
	"GetPushedTexture", "GetNormalTexture", "Click" }
KINDS.checkbutton = { "GetCheckedTexture" }
KINDS.statusbar = { "SetStatusBarTexture", "SetStatusBarColor", "SetMinMaxValues", "SetValue" }
local INHERITS = { animgroup = {}, animation = {}, texture = { "region" }, mask = { "region" }, font = { "region" }, cooldown = { "region", "frame" },
	frame = { "region" }, button = { "region", "frame" }, checkbutton = { "region", "frame", "button" }, statusbar = { "region", "frame" } }
KINDS.region = REGION

local protectedCalls = { SetPoint = true, ClearAllPoints = true, SetAllPoints = true, SetSize = true,
	SetScale = true, Show = true, Hide = true, SetShown = true, SetAttribute = true, SetParent = true }

-- Protected: created from a secure template, or the parent of a protected frame (moving or
-- hiding the parent would move or hide the secure child).
local function isProtected(o)
	if o._protected then return true end
	for _, c in ipairs(o._children) do if isProtected(c) then return true end end
	return false
end

local newObject -- defined below; impl methods create child regions
local impl = {}
function impl:SetAttribute(k, v) self._attrs[k] = v end
function impl:GetAttribute(k) return self._attrs[k] end
function impl:SetScript(k, f) self._scripts[k] = f end
function impl:GetScript(k) return self._scripts[k] end
function impl:SetSize(w, h) self._w, self._h = w, h end
function impl:GetWidth() return self._w end
function impl:GetHeight() return self._h end
function impl:GetSize() return self._w, self._h end
function impl:SetScale(s) self._scale = s end
function impl:GetScale() return self._scale end
function impl:GetParent() return self._parent end
function impl:SetParent(p)
	local old = self._parent
	if old and old._children then
		for i, c in ipairs(old._children) do if c == self then table.remove(old._children, i); break end end
	end
	self._parent = p
	if p and p._children then p._children[#p._children + 1] = self end
end
function impl:GetChildren() return unpack(self._children) end
function impl:IsMouseOver() return self._mouseOver == true end
function impl:HookScript(k, f)
	local old = self._scripts[k]
	self._scripts[k] = function(...) if old then old(...) end; return f(...) end
end
function impl:UnregisterEvent(e) if self._ev then self._ev[e] = nil end end
function impl:UnregisterAllEvents() self._ev = {} end
function impl:GetEffectiveScale()
	local s, p = self._scale, self._parent
	while p do s = s * p._scale; p = p._parent end
	return s
end
function impl:SetPoint(...) self._points[#self._points + 1] = { ... } end
function impl:ClearAllPoints() self._points = {} end
function impl:SetAllPoints(rel) self._allPoints = rel or self._parent end
function impl:GetRect()
	if self._rect then return unpack(self._rect) end
	return 1400, 30, self._w, self._h
end
function impl:Show() self._shown = true end
function impl:Hide() self._shown = false end
function impl:SetShown(v) self._shown = v and true or false end
function impl:IsShown() return self._shown end
function impl:IsProtected() return isProtected(self) end
function impl:StartMoving() self._moving = true end
function impl:StopMovingOrSizing() self._moving = false end
function impl:SetUserPlaced(v) self._userPlaced = v end
function impl:SetText(t) self._text = t end
local missingFiles = {} -- texture files the mock game does not have
function impl:SetTexture(file) self._file = file; return not missingFiles[file] end
function impl:SetTexCoord(...) self._coords = { ... } end
function impl:SetAtlas(a) self._atlas = a end
function impl:SetVertexColor(...) self._vertex = { ... } end
function impl:SetBlendMode(m) self._blend = m end
function impl:SetAlpha(a) self._alpha = a end
function impl:SetSwipeColor(...) self._swipe = { ... } end
function impl:AddMaskTexture(m) self._masks = self._masks or {}; self._masks[#self._masks + 1] = m end
function impl:SetFrameLevel(l) self._level = l end
function impl:GetFrameLevel() return self._level or 1 end
function impl:CreateAnimationGroup() local g = newObject("animgroup", nil, self); g._anims = {}; return g end
function impl:CreateAnimation(kind) local a = newObject("animation", nil, self); a._type = kind; self._anims[#self._anims + 1] = a; return a end
function impl:Play() self._playing = true end
function impl:Stop() self._playing = false end
function impl:IsPlaying() return self._playing == true end
function impl:SetLooping(l) self._looping = l end
function impl:SetScaleFrom(x, y) self._from = { x, y } end
function impl:SetScaleTo(x, y) self._to = { x, y } end
function impl:SetMinMaxValues(a, b) self._min, self._max = a, b end
function impl:SetValue(v) self._value = v end
function impl:SetStatusBarColor(r, g, b) self._color = { r, g, b } end
function impl:RegisterEvent(e) self._ev = self._ev or {}; self._ev[e] = true end
function impl:GetHighlightTexture() self._hl = self._hl or newObject("texture", nil, self); return self._hl end
function impl:GetPushedTexture() self._pu = self._pu or newObject("texture", nil, self); return self._pu end
function impl:GetCheckedTexture() self._ch = self._ch or newObject("texture", nil, self); return self._ch end
function impl:GetNormalTexture() self._no = self._no or newObject("texture", nil, self); return self._no end
function impl:CreateTexture() return newObject("texture", nil, self) end
function impl:CreateMaskTexture() return newObject("mask", nil, self) end
function impl:CreateFontString() return newObject("font", nil, self) end

local function noop() end

function newObject(kind, name, parent)
	local o = { _kind = kind, _name = name, _parent = parent, _attrs = {}, _scripts = {}, _shown = true,
		_w = (kind == "checkbutton") and 45 or 1, _h = (kind == "checkbutton") and 45 or 1, _scale = 1,
		_points = {}, _children = {} }
	if parent and parent._children then parent._children[#parent._children + 1] = o end
	local methods = {}
	for _, group in ipairs(INHERITS[kind] or {}) do
		for _, m in ipairs(KINDS[group]) do methods[m] = true end
	end
	for _, m in ipairs(KINDS[kind] or {}) do methods[m] = true end
	return setmetatable(o, { __index = function(_, k)
		if not methods[k] then return nil end
		local f = impl[k] or noop
		if protectedCalls[k] then
			return function(self, ...)
				if inCombat and isProtected(self) then
					calls.protectedInCombat = calls.protectedInCombat + 1
					calls.lastProtected = (self._name or self._kind) .. ":" .. k
				end
				return f(self, ...)
			end
		end
		return f
	end })
end

local env = setmetatable({}, { __index = _G })
env._G = env
env.UIParent = newObject("frame", "UIParent")
env.UIParent._w, env.UIParent._h = 1663, 768
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) calls.chat[#calls.chat + 1] = m end }
env.InCombatLockdown = function() return inCombat end
env.GetCVarBool = function() return true end
env.SlashCmdList = {}
env.ClearOverrideBindings = function() calls.bindings = {} end
env.SetOverrideBinding = function(_, _, key, cmd)
	if inCombat then calls.protectedInCombat = calls.protectedInCombat + 1 end
	calls.bindings[key] = cmd
end
env.RegisterStateDriver = function(f, k, v) calls.drivers[(f._name or "?") .. ":" .. k] = v end
env.UnregisterStateDriver = function(f, k) calls.drivers[(f._name or "?") .. ":" .. k] = nil end
local moves = {}
for _, dir in ipairs({ "Up", "Down", "Left", "Right" }) do
	env["MoveView" .. dir .. "Start"] = function(speed) moves[#moves + 1] = dir .. "Start:" .. tostring(speed) end
	env["MoveView" .. dir .. "Stop"] = function() moves[#moves + 1] = dir .. "Stop" end
end
env.CreateFrame = function(kind, name, parent, template)
	local o = newObject(kind:lower(), name, parent)
	o._protected = template and template:find("Secure") ~= nil
	if name then env[name] = o end
	frames[#frames + 1] = o
	return o
end
local labButtons = {}
-- LibButtonGlow: one shared pool of glow frames for every addon, as the real library does.
local lbgPool = {}
local LBG = {}
function LBG.ShowOverlayGlow(frame)
	if frame.__LBGoverlay then return end
	local o = table.remove(lbgPool)
	if not o then
		o = newObject("frame", nil, nil)
		-- Like LibButtonGlow's OverlayGlow_OnUpdate: sets the alpha back every frame.
		o:SetScript("OnUpdate", function(self) self:SetAlpha(1) end)
	end
	o._alpha = o._alpha or 1
	frame.__LBGoverlay = o
end
function LBG.HideOverlayGlow(frame)
	if frame.__LBGoverlay then lbgPool[#lbgPool + 1] = frame.__LBGoverlay; frame.__LBGoverlay = nil end
end
env.C_Texture = { GetAtlasInfo = function(name) if name == "GarrLanding-CircleGlow" then return { width = 64 } end end }
env.LibStub = function(lib, silent)
	if lib == "LibButtonGlow-1.0" then return LBG end
	assert(lib == "LibActionButton-1.0", "unexpected library " .. tostring(lib))
	return { CreateButton = function(_, id, name, header, config)
		local b = newObject("checkbutton", name, header)
		b._config = config
		b._protected = true
		b._states = {}
		function b:SetState(state, kind, action) self._states[tostring(state)] = { kind, action } end
		b.icon = newObject("texture", nil, b)
		b.cooldown = newObject("cooldown", nil, b)
		b.NormalTexture = newObject("texture", nil, b)
		local anim = newObject("frame", nil, b)
		anim.Fill = newObject("frame", nil, anim)
		anim.Fill.InnerGlowTexture = newObject("texture", nil, anim.Fill)
		anim.Fill.CastFill = newObject("texture", nil, anim.Fill)
		anim:SetScript("OnHide", function() b.cooldown:SetSwipeColor(0, 0, 0, 1) end)
		b.SpellCastAnimFrame = anim
		labButtons[#labButtons + 1] = b
		env[name] = b
		return b
	end }
end
-- Blizzard frames the toolbar takes over (mainline names, as on Forever).
local reloads = 0
env.ReloadUI = function() reloads = reloads + 1 end
env.hooksecurefunc = function(a, b, c)
	if type(a) == "string" then
		local old = env[a]
		env[a] = function(...) local r = old(...); b(...); return r end
	else
		local old = a[b]
		rawset(a, b, function(...) local r = old(...); c(...); return r end)
	end
end
local function blizz(kind, name, parent, w, h, template)
	local o = env.CreateFrame(kind, name, parent, template)
	o._w, o._h = w or 1, h or 1
	return o
end
blizz("Frame", "MainActionBar", env.UIParent, 500, 40)
env.MainActionBar:RegisterEvent("PLAYER_REGEN_ENABLED"); env.MainActionBar:RegisterEvent("ACTIONBAR_SHOWGRID")
for i = 1, 12 do
	local b = blizz("CheckButton", "ActionButton" .. i, env.MainActionBar, 45, 45, "SecureActionButtonTemplate")
	b:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
end
blizz("Frame", "GamepadMainActionBarFrame", env.UIParent, 300, 80)
blizz("Frame", "MicroMenu", env.UIParent, 300, 40)
local microOrder = { "CharacterMicroButton", "TalentMicroButton", "MainMenuMicroButton" }
for i, name in ipairs(microOrder) do blizz("Button", name, env.MicroMenu, 32, 40).layoutIndex = i end
blizz("Frame", "BagsBar", env.UIParent, 200, 40)
rawset(env.BagsBar, "Layout", function() end)
blizz("Button", "MainMenuBarBackpackButton", env.BagsBar, 40, 40)
blizz("Button", "CharacterBag0Slot", env.BagsBar, 30, 30)
for _, bar in ipairs({ "MultiBarBottomLeft", "MultiBarBottomRight" }) do
	blizz("Frame", bar, env.UIParent, 500, 40):RegisterEvent("ACTIONBAR_SHOWGRID")
	for i = 1, 12 do blizz("CheckButton", bar .. "Button" .. i, env[bar], 45, 45, "SecureActionButtonTemplate"):RegisterEvent("ACTIONBAR_SLOT_CHANGED") end
end
blizz("Frame", "StatusTrackingBarManager", env.UIParent, 800, 14)
-- Experience: level 26 of 60, 6502 of 11400 with 570 rested (the user's ConsolePort screenshot).
local player = { level = 26, xp = 6502, xpMax = 11400, rested = 570 }
env.UnitLevel = function() return player.level end
env.GetMaxPlayerLevel = function() return 60 end
env.UnitXP = function() return player.xp end
env.UnitXPMax = function() return player.xpMax end
env.GetXPExhaustion = function() return player.rested end
env.GetRestState = function() return 1, "Rested", 2 end
env.IsResting = function() return false end
env.UnitClass = function() return "Rogue", "ROGUE" end
env.RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 0.96, b = 0.41 } }
env.BreakUpLargeNumbers = function(n) local s = tostring(n); return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")) end
env.XP_TEXT = "%s / %s (%d%%)"
env.EXHAUST_TOOLTIP1 = "\n%s\n%d%% of normal experience gained from monsters."
local tooltip = { shown = false }
env.GameTooltip = { SetOwner = function(_, owner, anchor) tooltip.owner, tooltip.anchor = owner, anchor end, SetText = function(_, t) tooltip.text = t end, Show = function() tooltip.shown = true end,
	Hide = function() tooltip.shown = false end }
env.UpdateMicroButtons = function() end -- Blizzard calls it on many events
env.UpdateMicroButtonsParent = function(parent)
	for _, name in ipairs(microOrder) do env[name]:SetParent(parent) end
end

local coreNs = { Layout = L }
local chunk = assert(loadfile(ROOT .. "/Core.lua"))
setfenv(chunk, env)
chunk("ForeverTouch", coreNs)

local FT = env.ForeverTouchFrame
check(FT and FT._scripts.OnEvent, "event frame created")
local fire = function(event, a1) FT._scripts.OnEvent(FT, event, a1) end

-- Saved settings from an older or damaged session.
env.ForeverTouchDB = { scale = 5, camera = "orbit", actions = { point = "TOPLEFT", x = 1, y = 2 } }
fire("ADDON_LOADED", "SomethingElse")
check(env.ForeverTouchDB.scale == 5, "ignores other addons")
fire("ADDON_LOADED", "ForeverTouch")
check(env.ForeverTouchDB.scale == L.SCALE_MAX and env.ForeverTouchDB.camera == "orbit", "settings normalized on load")
env.ForeverTouchDB.camera = "turn"

env.C_AddOns = { IsAddOnLoaded = function(name) return name == "WoWImito" end }

-- Login in combat (e.g. /reload while fighting) must wait.
inCombat = true
fire("PLAYER_LOGIN")
check(#labButtons == 0, "no secure frames built in combat")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(#labButtons == 12, "12 action buttons built after combat")
local warned = false
for _, m in ipairs(calls.chat) do warned = warned or m:find("WoW Imito", 1, true) ~= nil end
check(warned, "warns when WoW Imito addons are loaded too")
check(calls.protectedInCombat == 0, "no protected changes in combat during build")
local skinErrors = 0
for _, m in ipairs(calls.chat) do if m:find("no disponible", 1, true) then skinErrors = skinErrors + 1; print("  " .. m) end end
check(skinErrors == 0, "round skin runs without errors (pcall hides them in game)")

local states = labButtons[3]._states
check(states["0"][1] == "action" and states["0"][2] == labButtons[3]._name:match("%d+") + 0, "state 0 is the slot")
check(states["7"] and states["7"][2] == L.ActionFor(7, tonumber(labButtons[3]._name:match("%d+"))), "bonus bar page")
check(calls.drivers["ForeverTouchActions:page"] ~= nil, "page driver registered")
check(calls.drivers["ForeverTouchActions:visibility"] and calls.drivers["ForeverTouchUtility:visibility"], "visibility drivers")
check(env.ForeverTouchActions._attrs["_onstate-page"]:find("ChildUpdate"), "page snippet updates children")
check(calls.bindings.LEFT == "TURNLEFT" and calls.bindings.UP == "FOREVERTOUCH_CAMERA_UP", "camera bindings applied")
check(labButtons[1]._scale > labButtons[2]._scale, "main button is bigger")
check(labButtons[1].MasqueSkinned == true, "round skin applied")

-- Look: Blizzard's gold ring over each button, dark empty slots, round proc glow, bigger charges.
local RING = "Interface\\Minimap\\MiniMap-TrackingBorder"
local CIRCLE_FILE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function hasDarkSlot(b)
	for _, c in ipairs(b._children) do
		if c._kind == "texture" and c._vertex and c._vertex[1] < 0.1 and c._vertex[4] and c._vertex[4] > 0.9 then return true end
	end
end
for _, b in ipairs({ labButtons[1], labButtons[7], env.ForeverTouchTarget, env.ForeverTouchBags }) do
	local art = b.ftArt
	check(art and art.ring and art.ring._file == RING and #art.ring._coords == 4, (b._name or "?") .. " has Blizzard's ring")
	check(art._level == b:GetFrameLevel() + 2, (b._name or "?") .. " ring above icon and cooldown")
	check(hasDarkSlot(b), (b._name or "?") .. " empty slot is dark")
end
local c = labButtons[1].ftArt.ring._coords
check(math.abs((c[1] + c[2]) / 2 - 19 / 64) < 0.01 and math.abs((c[3] + c[4]) / 2 - 18 / 64) < 0.01
	and math.abs((c[2] - c[1]) - (c[4] - c[3])) < 1e-9, "ring cut is square and centred on the ring")
check(labButtons[1]._config.text.count.font.size == 20, "bigger charge numbers")
check(labButtons[1]._config.spellCastVFX == true, "Blizzard's casting effects on the buttons are on")
local fill = labButtons[1].SpellCastAnimFrame.Fill
local fm = fill.CastFill._masks and fill.CastFill._masks[1]
check(fm and fm._file == CIRCLE_FILE and fm._allPoints == labButtons[1] and fill.InnerGlowTexture._masks[1] == fm,
	"casting fill and glow cut round to the button")
labButtons[1].SpellCastAnimFrame._scripts.OnHide(labButtons[1].SpellCastAnimFrame)
check(labButtons[1].cooldown._swipe[4] == 0.75, "cooldown swipe keeps its lighter shade after a cast")
local art2 = labButtons[2].ftArt
check(art2.glow and art2.glow._atlas == "GarrLanding-CircleGlow" and art2.glow._blend == "ADD" and not art2.glow._shown,
	"round Blizzard glow ready and hidden")
check(env.ForeverTouchTarget.ftArt.glow == nil, "no proc glow on the target button")
LBG.ShowOverlayGlow(labButtons[2])
check(art2.glow._shown and art2.pulse:IsPlaying(), "proc shows the round glow")
local function nextFrame(o) local f = o:GetScript("OnUpdate"); if f then f(o, 0.016) end end
nextFrame(labButtons[2].__LBGoverlay)
check(labButtons[2].__LBGoverlay._alpha == 0, "square glow stays invisible on our button after its next frame")
LBG.HideOverlayGlow(labButtons[2])
check(not art2.glow._shown and not art2.pulse:IsPlaying(), "proc end hides the round glow")
local other = newObject("checkbutton", "OtherAddonButton", nil)
LBG.ShowOverlayGlow(other)
check(other.__LBGoverlay._alpha == 1 and other.__LBGoverlay:GetScript("OnUpdate") ~= nil,
	"pooled glow gets its alpha and its OnUpdate back on another addon's button")
LBG.HideOverlayGlow(other)
local press = labButtons[1].ftArt.press
labButtons[1]._scripts.OnMouseDown(labButtons[1])
check(press:IsPlaying() and press._anims[1]._type == "Scale" and press._anims[1]._from[1] < 1, "tap makes the ring shrink and spring back")
press:Stop()
labButtons[1]._scripts.PreClick(labButtons[1])
check(press:IsPlaying(), "a click without a touch-down plays it too")
inCombat = true
LBG.ShowOverlayGlow(labButtons[3]); LBG.HideOverlayGlow(labButtons[3])
labButtons[3]._scripts.OnMouseDown(labButtons[3])
check(calls.protectedInCombat == 0, "glow and tap feedback change nothing protected in combat")
inCombat = false
check(labButtons[1]._attrs.buttonlock == true, "button lock follows lockActionBars")
check(env.ForeverTouchTarget._attrs.type == "macro" and env.ForeverTouchTarget._attrs.macrotext == "/targetenemy", "target button")
check(env.ForeverTouchMenu._attrs.type == "click" and env.ForeverTouchMenu._attrs.clickbutton == env.MainMenuMicroButton, "menu proxies the micro button")
check(env.ForeverTouchBags._scripts.OnClick ~= nil and env.ForeverTouchMap._scripts.OnClick ~= nil, "bags and map buttons")

-- Blizzard bars and the menu/bags toolbar.
local strip, zone = env.ForeverTouchToolbarMenu, env.ForeverTouchToolbar
local hiddenP = env.MainActionBar._parent
check(hiddenP ~= env.UIParent and hiddenP._shown == false, "main bar moved into a hidden frame")
check(env.MainActionBar._ev.PLAYER_REGEN_ENABLED == nil and env.MainActionBar._ev.ACTIONBAR_SHOWGRID == nil, "main bar no longer reacts to combat or dragging")
check(env.ActionButton1._attrs.statehidden == true and env.ActionButton12._shown == false and next(env.ActionButton1._ev) == nil, "Blizzard action buttons hidden and quiet")
check(env.GamepadMainActionBarFrame._parent == hiddenP and env.MicroMenu._parent == hiddenP and env.BagsBar._parent == hiddenP, "gamepad bar, micro menu and bag bar hidden")
check(env.CharacterMicroButton._parent == strip and env.MainMenuMicroButton._parent == strip and env.CharacterBag0Slot._parent == strip
	and env.MainMenuBarBackpackButton._parent == strip, "micro menu and bag slots moved into the toolbar")
check(near(env.MainMenuBarBackpackButton._scale, L.TOOLBAR_BAG_SIZE / 40) and near(env.CharacterBag0Slot._scale, L.TOOLBAR_BAG_SIZE / 30), "bag slots sized for the toolbar")
local cp = env.CharacterMicroButton._points[#env.CharacterMicroButton._points]
local tp = env.TalentMicroButton._points[#env.TalentMicroButton._points]
local bp = env.MainMenuBarBackpackButton._points[#env.MainMenuBarBackpackButton._points]
check(cp[4] == L.TOOLBAR_PAD and tp[4] == L.TOOLBAR_PAD + 32 + L.TOOLBAR_GAP, "menu buttons in Blizzard's order")
check(near(bp[4] * env.MainMenuBarBackpackButton._scale, L.TOOLBAR_PAD + 3 * (32 + L.TOOLBAR_GAP) + 36 + L.TOOLBAR_GAP), "backpack last, after the bag slot")
local _, rowW, rowH = L.Row({ 32, 32, 32, 36, 36 }, { 40, 40, 40, 36, 36 })
check(near(strip._w, rowW) and near(strip._h, rowH), "the row has its buttons' size")
check(zone._w == L.XP_BAR_W and zone._h == L.TOOLBAR_HANDLE_H, "while levelling, the handle is as wide as the experience bar")
local sp = strip._points[#strip._points]
check(sp[1] == "BOTTOM" and sp[2] == zone and sp[3] == "TOP" and sp[4] == 0, "the row opens right above the experience bar, centred on it")
check(env.MultiBarBottomLeft._parent == hiddenP and env.MultiBarBottomRight._parent == hiddenP
	and next(env.MultiBarBottomLeft._ev) == nil, "action bars 2 and 3 hidden and quiet")
check(env.MultiBarBottomLeftButton1._attrs.statehidden == true and env.MultiBarBottomRightButton12._shown == false
	and next(env.MultiBarBottomRightButton12._ev) == nil, "their buttons hidden and quiet")
check(env.StatusTrackingBarManager._parent == hiddenP, "Blizzard's experience bar hidden")
local xp = env.ForeverTouchXPBar
check(xp._shown == true and xp._max == 11400 and xp._value == 6502, "own experience bar shows the character's experience")
check(xp._color[1] == 1 and xp._color[2] == 0.96, "in the class colour (yellow for a rogue)")
check(xp.rested._shown == true and near(xp.rested._w, L.XP_BAR_W * (6502 + 570) / 11400), "rested part behind it")
check(xp.text._text == "XP: 6,502 / 11,400 (+5%)" and xp.text._shown == false, "numbers ready, hidden until the toolbar opens")
check(zone.mark._shown == false, "the gold mark gives way to the experience bar")
local xb = xp._points[1]
check(xb[1] == "BOTTOMLEFT" and xb[2] == zone and xb[5] == 0, "experience bar on the bottom edge of the handle")
local zp = zone._points[#zone._points]
check(zp[1] == "BOTTOM" and zp[4] == L.DEFAULTS.toolbar.x and zp[5] == L.DEFAULTS.toolbar.y, "toolbar at its default place")
check(strip._shown == false and zone._shown == true, "toolbar starts hidden, its touch zone is there")
check(env.ForeverTouchUtility._points[1][1] == "BOTTOMRIGHT" and env.ForeverTouchUtility._points[1][2] == env.ForeverTouchActions
	and env.ForeverTouchUtility._points[1][3] == "TOPRIGHT", "utility row sits on top of the ring")

-- Where it opens: centred over the bar while the ring is clear of it, slid left when it is not.
local acts = env.ForeverTouchActions
zone._rect = { 712 - L.XP_BAR_W / 2, 4, L.XP_BAR_W, L.TOOLBAR_HANDLE_H }
local k = acts:GetEffectiveScale() / zone:GetEffectiveScale()
acts._rect = { 1086 / k, 60 / k, 300, 300 }
zone._scripts.OnEnter(zone)
local op = strip._points[#strip._points]
check(#strip._points == 1 and op[1] == "BOTTOM" and op[3] == "TOP" and op[4] == 0, "opens centred over the experience bar when the ring is clear")
zone._mouseOver = false; zone._scripts.OnUpdate(zone, 2)
local savedW = strip._w
strip._w = 670
acts._rect = { 848 / k, 60 / k, 300, 300 }
zone._scripts.OnEnter(zone)
op = strip._points[#strip._points]
check(op[1] == "BOTTOM" and near(op[4], 848 - L.TOOLBAR_RING_GAP - (712 + 335)), "slides left just clear of a big ring")
zone._mouseOver = false; zone._scripts.OnUpdate(zone, 2)
strip._w = savedW
acts._rect = nil; zone._rect = nil

-- Touch or mouse over the zone opens it; a second away closes it.
zone._scripts.OnEnter(zone)
check(strip._shown == true and zone._scripts.OnUpdate ~= nil, "touching the zone opens the toolbar")
check(xp.text._shown == true and tooltip.shown == true and tooltip.text:find("6,502 / 11,400 (58%)", 1, true)
	and tooltip.text:find("Rested", 1, true), "open toolbar shows the numbers and the rest tooltip")
check(tooltip.owner == strip and tooltip.anchor == "ANCHOR_TOP", "tooltip sits above the open row, not over the ring")
check(zone.zone._shown == true, "faint band shows the whole touch zone while levelling")
zone._mouseOver = true
zone._scripts.OnUpdate(zone, 5)
check(strip._shown == true, "stays open while the cursor is over it")
zone._mouseOver = false
zone._scripts.OnUpdate(zone, 0.6)
check(strip._shown == true, "still open half a second after leaving")
zone._scripts.OnUpdate(zone, 0.6)
check(strip._shown == false and zone._scripts.OnUpdate == nil, "closes a second after the cursor leaves")
check(xp.text._shown == false and tooltip.shown == false, "numbers and tooltip hide with it")
-- Using a button closes it, and it does not reopen until the cursor leaves or the zone is tapped.
zone._scripts.OnEnter(zone)
env.CharacterMicroButton._scripts.OnClick(env.CharacterMicroButton)
check(strip._shown == false, "using a menu button closes the toolbar")
zone._scripts.OnEnter(zone)
check(strip._shown == false, "does not reopen under the same touch")
zone._scripts.OnMouseDown(zone)
check(strip._shown == true, "a new tap on the zone opens it")
zone._scripts.OnMouseDown(zone)
check(strip._shown == true, "a tap while open keeps it open")
env.CharacterBag0Slot._scripts.OnClick(env.CharacterBag0Slot)
check(strip._shown == false, "using a bag slot closes the toolbar")
zone._scripts.OnLeave(zone); zone._scripts.OnEnter(zone)
check(strip._shown == true, "reopens after the cursor left and came back")
zone._mouseOver = false; zone._scripts.OnUpdate(zone, 2)

-- Blizzard's frequent UpdateMicroButtons must not redo the work.
env.ActionButton1._ev = { MARK = true }
env.CharacterMicroButton._points = { "MARK" }
env.UpdateMicroButtons(); env.UpdateMicroButtons()
check(env.ActionButton1._ev.MARK == true, "Blizzard action buttons are hidden only once")
check(env.CharacterMicroButton._points[1] == "MARK", "the row is not laid out again when nothing changed")

-- Blizzard moves the micro buttons back (vehicle, its own layout) or shows its bars again.
env.UpdateMicroButtonsParent(env.MicroMenu)
check(env.CharacterMicroButton._parent == strip and env.TalentMicroButton._parent == strip, "micro buttons taken back")
local cp2 = env.CharacterMicroButton._points[#env.CharacterMicroButton._points]
check(cp2 and cp2[1] == "BOTTOMLEFT" and cp2[4] == L.TOOLBAR_PAD, "buttons taken back are laid out again")
env.MainActionBar:Show()
check(env.MainActionBar._parent == hiddenP, "main bar shown by Blizzard stays inside the hidden frame")
env.GamepadMainActionBarFrame._protected = true
env.GamepadMainActionBarFrame:SetParent(env.UIParent) -- Blizzard put it back (out of combat)
inCombat = true
local chatN, protN = #calls.chat, calls.protectedInCombat
env.UpdateMicroButtonsParent(env.MicroMenu)
check(env.CharacterMicroButton._parent == strip and calls.protectedInCombat == protN, "micro buttons taken back in combat without protected calls")
env.GamepadMainActionBarFrame:Show() -- Blizzard's own Show counts once; ours must add nothing
check(env.GamepadMainActionBarFrame._parent == env.UIParent and calls.protectedInCombat == protN + 1, "protected bar waits for the end of combat")
check(#calls.chat == chatN, "Blizzard's own changes in combat print nothing")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(env.GamepadMainActionBarFrame._parent == hiddenP, "protected bar hidden again after combat")

local ap = env.ForeverTouchActions._points[#env.ForeverTouchActions._points]
check(ap[1] == "TOPLEFT" and ap[3] == "TOPLEFT", "saved anchor applied")
check(near(ap[4], 1 / L.SCALE_MAX), "anchor offset divided by scale")

-- Slash commands.
local slash = env.SlashCmdList.FOREVERTOUCH
check(env.SLASH_FOREVERTOUCH1 == "/ft", "slash /ft")
slash("escala 1,2")
check(near(env.ForeverTouchDB.scale, 1.2) and near(env.ForeverTouchActions._scale, 1.2), "scale command")
slash("camara orbitar")
check(calls.bindings.LEFT == "FOREVERTOUCH_CAMERA_LEFT", "orbit command rebinds")
slash("camara off")
check(next(calls.bindings) == nil, "camera off clears bindings")
slash("camara")
check(calls.chat[#calls.chat]:find("modo de cámara: off", 1, true) ~= nil, "camera mode shown in Spanish")
slash("camara orbitar"); slash("camara")
check(calls.chat[#calls.chat]:find("orbitar", 1, true) ~= nil and not calls.chat[#calls.chat]:find("orbit ", 1, true), "orbit shown as orbitar")
slash("camara off")
slash("off")
check(env.ForeverTouchDB.enabled == false and reloads == 1, "off reloads the UI to give Blizzard's bars back")
slash("on")
check(env.ForeverTouchDB.enabled == true and calls.drivers["ForeverTouchActions:visibility"], "on shows")
slash("velocidad 2")
env.ForeverTouch_Camera("UP", "down"); env.ForeverTouch_Camera("UP", "up")
check(moves[1] == "UpStart:2" and moves[2] == "UpStop", "camera binding moves the view at the set speed")
slash("mover")
local movers = 0
for _, f in ipairs(frames) do if f._scripts.OnDragStart and f._shown then movers = movers + 1 end end
check(movers == 3, "three movers shown (ring, utility row, toolbar)")
-- Drag the action ring: the new position is saved as a corner anchor in UIParent units.
local actionMover
for _, f in ipairs(frames) do if f._scripts.OnDragStart and f._allPoints == env.ForeverTouchActions then actionMover = f end end
check(actionMover ~= nil, "mover covers the action ring")
local A = env.ForeverTouchActions
actionMover._scripts.OnDragStart(actionMover)
check(A._moving == true, "drag starts moving the ring")
A._rect = { 1100, 40, A._w, A._h }
actionMover._scripts.OnDragStop(actionMover)
local s = A._scale
local want = L.AnchorFromRect(1100 * s, 40 * s, A._w * s, A._h * s, 1663, 768)
check(A._moving == false and env.ForeverTouchDB.actions.point == want.point and near(env.ForeverTouchDB.actions.x, want.x)
	and near(env.ForeverTouchDB.actions.y, want.y), "drag stop saves the anchor")
A._rect = nil
inCombat = true
fire("PLAYER_REGEN_DISABLED")
movers = 0
for _, f in ipairs(frames) do if f._scripts.OnDragStart and f._shown then movers = movers + 1 end end
check(movers == 0, "movers hidden when combat starts")
local before = calls.protectedInCombat
slash("escala 0,8")
check(calls.protectedInCombat == before, "scale waits for the end of combat")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(near(env.ForeverTouchActions._scale, 0.8), "deferred scale applied after combat")

-- NaN from "/ft escala nan" (tonumber accepts it) must not reach SetScale or the saved settings.
slash("escala nan")
check(env.ForeverTouchDB.scale == 0.8 and env.ForeverTouchActions._scale == 0.8, "escala nan keeps the scale")
slash("velocidad nan")
check(env.ForeverTouchDB.cameraSpeed == 2, "velocidad nan keeps the speed")
slash("escala inf")
check(env.ForeverTouchDB.scale == L.SCALE_MAX, "escala inf is clamped")
slash("escala 0,8")

-- CVAR_UPDATE: only "Lock Action Bars" matters; other settings changed in combat stay quiet.
inCombat = true
local chatBefore = #calls.chat
fire("CVAR_UPDATE", "Sound_MasterVolume")
check(#calls.chat == chatBefore, "unrelated setting in combat prints nothing")
env.GetCVarBool = function() return false end
fire("CVAR_UPDATE", "lockActionBars")
check(#calls.chat == chatBefore + 1 and labButtons[1]._attrs.buttonlock == true, "lock change in combat waits")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(labButtons[1]._attrs.buttonlock == nil, "lock change applied after combat")
fire("CVAR_UPDATE", "LOCK_ACTIONBAR_TEXT")
env.GetCVarBool = function() return true end
fire("CVAR_UPDATE", "LOCK_ACTIONBAR_TEXT")
check(labButtons[1]._attrs.buttonlock == true, "older clients' lock event name works")

-- After combat, an error in one deferred change must not drop the others.
inCombat = true
slash("escala 1,1")
slash("camara orbitar")
rawset(env.ForeverTouchActions, "SetScale", function() error("boom") end)
inCombat = false
fire("PLAYER_REGEN_ENABLED")
rawset(env.ForeverTouchActions, "SetScale", nil)
local reported = false
for _, m in ipairs(calls.chat) do reported = reported or (m:find("error al aplicar layout", 1, true) ~= nil) end
check(reported, "failed deferred step is reported")
check(calls.bindings.LEFT == "FOREVERTOUCH_CAMERA_LEFT", "other deferred steps still run")
slash("camara girar")
slash("escala 0,8")
slash("reset")
check(env.ForeverTouchDB.scale == 1.0 and env.ForeverTouchDB.camera == "turn" and env.ForeverTouchDB.enabled == true, "reset")
-- Reaching the level cap: the handle goes back to the short gold mark (the toolbar stays usable).
player.level = 60
env.ForeverTouchXPBar._scripts.OnEvent(env.ForeverTouchXPBar, "PLAYER_LEVEL_UP")
check(env.ForeverTouchXPBar._shown == false and env.ForeverTouchToolbar.mark._shown == true
	and env.ForeverTouchToolbar._w == L.TOOLBAR_HANDLE_W, "at the level cap the handle is the gold mark again")
check(env.ForeverTouchToolbar.zone._shown == false, "no grey band at the level cap")
player.level = 26
env.ForeverTouchXPBar._scripts.OnEvent(env.ForeverTouchXPBar, "PLAYER_XP_UPDATE")
check(env.ForeverTouchXPBar._shown == true and env.ForeverTouchToolbar._w == L.XP_BAR_W, "experience bar back while levelling")
slash("")
check(#calls.chat > 5, "help prints")

print(("test_forever_touch: %d/%d checks passed"):format(passed, passed + failed))
os.exit(failed == 0 and 0 or 1)
