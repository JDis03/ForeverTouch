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

-- Locale ------------------------------------------------------------------------
load("Locale.lua", ns)
local Loc = ns.Locale
check(Loc and Loc.enUS and Loc.esES, "Locale loaded")
do
local function specs(s)
	local out = {}
	for spec in s:gmatch("%%[%d%.]*[sdf]") do out[#out + 1] = spec end
	return table.concat(out, ",")
end
local missingEs, missingEn, badSpec = {}, {}, {}
for k, v in pairs(Loc.enUS) do
	if type(Loc.esES[k]) ~= "string" or Loc.esES[k] == "" then missingEs[#missingEs + 1] = k
	elseif specs(v) ~= specs(Loc.esES[k]) then badSpec[#badSpec + 1] = k end
end
for k in pairs(Loc.esES) do if type(Loc.enUS[k]) ~= "string" then missingEn[#missingEn + 1] = k end end
check(#missingEs == 0, "every English text has a Spanish one (missing: " .. table.concat(missingEs, " ") .. ")")
check(#missingEn == 0, "every Spanish text has an English one (missing: " .. table.concat(missingEn, " ") .. ")")
check(#badSpec == 0, "both languages use the same %s/%d/%f slots (" .. table.concat(badSpec, " ") .. ")")
local helpOk = true
for _, key in ipairs(Loc.HELP) do helpOk = helpOk and Loc.enUS[key] ~= nil and Loc.esES[key] ~= nil end
check(helpOk and #Loc.HELP == 16, "help lines exist in both languages")
check(Loc.For("esES").ROW_SIZE == Loc.esES.ROW_SIZE and Loc.For("esMX").ROW_SIZE == Loc.esES.ROW_SIZE,
	"Spanish clients (esES, esMX) get the Spanish texts")
check(Loc.For("enUS").ROW_SIZE == Loc.enUS.ROW_SIZE and Loc.For("deDE").ROW_SIZE == Loc.enUS.ROW_SIZE
	and Loc.For(nil).ROW_SIZE == Loc.enUS.ROW_SIZE, "other clients get English")
Loc.enUS.TEST_ONLY_EN = "only in English"
check(Loc.For("esES").TEST_ONLY_EN == "only in English" and Loc.For("esES").NO_SUCH_TEXT == "NO_SUCH_TEXT",
	"a missing text falls back to English, then to its key")
Loc.enUS.TEST_ONLY_EN = nil
-- Every text Core.lua asks for exists.
do
	local f = assert(io.open(ROOT .. "/Core.lua"))
	local src = f:read("*a"); f:close()
	local unknown = {}
	for key in src:gmatch("[^%w_]L%.([%u_]+)") do
		if not Loc.enUS[key] then unknown[#unknown + 1] = key end
	end
	check(#unknown == 0, "Core.lua only uses texts Locale.lua has (" .. table.concat(unknown, " ") .. ")")
	local spanishLeft = {}
	for line in src:gmatch("[^\n]+") do
		local code = line:gsub("%-%-.*", "")
		if code:find('say%("') or code:find('SetText%("') then spanishLeft[#spanishLeft + 1] = line end
	end
	check(#spanishLeft == 0, "no chat line or label is written in Core.lua itself")
end
end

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

-- Ring buttons the player moved in the editor.
local nb = L.Normalize({ buttons = { [1] = { x = 10, y = -20 }, target = { x = 5000, y = 0 }, [13] = { x = 1, y = 1 },
	[2] = { x = 0 / 0, y = 1 }, junk = { x = 1, y = 1 }, [3] = "x" } }).buttons
check(nb[1].x == 10 and nb[1].y == -20 and nb.target.x == 2000 and nb[13] == nil and nb[2] == nil and nb.junk == nil and nb[3] == nil,
	"moved buttons kept, clamped; unknown slots, NaN and junk dropped")
check(next(L.Normalize(nil).buttons) == nil and L.Normalize(nil).buttons ~= L.DEFAULTS.buttons, "no moved buttons by default, table copied")
local ax, ay = L.ButtonOffset({}, 7)
check(ax == L.Arc()[7].x and ay == L.Arc()[7].y, "a button not moved sits on the arc")
local tx0, ty0 = L.TargetOffset()
local tx1, ty1 = L.ButtonOffset(nil, "target")
check(tx1 == tx0 and ty1 == ty0 and select(1, L.ButtonOffset({ [7] = { x = 3, y = 4 } }, 7)) == 3, "target default and saved offsets")
check(L.Snap(11) == 8 and L.Snap(12) == 16 and L.Snap(-13) == -16 and L.Snap(5, 10) == 10, "editor grid snap")
check(L.StepValue(0.8, 1, 0.1, 0.6, 1.8) == 0.9 and L.StepValue(1.8, 1, 0.1, 0.6, 1.8) == 1.8
	and L.StepValue(0.6, -1, 0.1, 0.6, 1.8) == 0.6 and L.StepValue(1.25, 1, 0.1, 0.6, 1.8) == 1.35,
	"option steps go from the current value and stop at the limits")
check(L.Normalize({ tooltips = "always" }).tooltips == "always" and L.Normalize({ tooltips = "x" }).tooltips == "nocombat"
	and L.Normalize(nil).tooltips == "nocombat", "tooltip mode saved, bad values fall back to out of combat")
check(L.Normalize(nil).lockSpells == true and L.Normalize({}).lockSpells == true and L.Normalize({ lockSpells = false }).lockSpells == false
	and L.Normalize({ lockSpells = "x" }).lockSpells == true, "spells locked by default, the saved choice kept, bad values fall back to locked")
check(L.ShortNumber(1.2) == "1.2" and L.ShortNumber(1.25) == "1.25" and L.ShortNumber(1) == "1.0", "values shown with one decimal, or two when needed")
check(L.Cycle({ "a", "b", "c" }, "c", 1) == "a" and L.Cycle({ "a", "b", "c" }, "a", -1) == "c" and L.Cycle({ "a", "b" }, "x", 1) == "a",
	"option lists wrap around")
check(L.EditorHeight(4) > L.EditorHeight(0) and L.EDITOR_ROW_H >= 44 and L.EDITOR_STEP_W >= 44, "editor rows and buttons sized for a finger")
do
local ub = L.Normalize({ utilityButtons = { bags = { x = 16, y = 8 }, map = { x = 0 / 0, y = 1 }, gear = { x = 1, y = 1 },
	menu = { x = 9999, y = -24 } } }).utilityButtons
check(ub.bags.x == 16 and ub.bags.y == 8 and ub.map == nil and ub.gear == nil and ub.menu.x == 2000 and ub.menu.y == -24,
	"utility buttons: known keys kept, broken and unknown dropped, far values clamped")
-- Settings saved before this update (11 moved ring buttons, a moved utility row) come through.
local old = { version = 2, utility = { point = "TOPLEFT", x = 32, y = -48 }, buttons = {} }
for i = 2, 12 do old.buttons[i] = { x = -8 * i, y = 8 * i } end
local up = L.Normalize(old)
local kept = 0
for i = 2, 12 do if up.buttons[i] and up.buttons[i].x == -8 * i and up.buttons[i].y == 8 * i then kept = kept + 1 end end
check(kept == 11 and up.utility.point == "TOPLEFT" and up.utility.x == 32 and up.utility.y == -48 and next(up.utilityButtons) == nil,
	"places saved before the update survive it")
end
local mm = L.Normalize({ minimap = { angle = 370, hide = true } }).minimap
check(mm.angle == 10 and mm.hide == true, "minimap button angle wraps, hide kept")
check(L.Normalize({ minimap = { angle = 0 / 0, hide = "x" } }).minimap.angle == L.DEFAULTS.minimap.angle
	and L.Normalize(nil).minimap.hide == false, "broken minimap settings fall back")
check(near(L.AngleFrom(0, 5), 90) and near(L.AngleFrom(-1, 0), 180) and near(L.AngleFrom(0, -2), 270), "angle from the minimap centre")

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
-- The user's phone with the game's UI scale at 1.15 (UI 1447 x 668), a 670 x 48 row, and the places
-- his characters saved: { ring scale, centre of the bar, its y }.
do
	local W = 1447
	local function boxes(scale)
		local out = {}
		for _, p in ipairs(L.Arc()) do
			local x = W + D.actions.x + (p.x - L.MAIN_SIZE / 2) * scale
			local y, half = D.actions.y + (p.y + L.MAIN_SIZE / 2) * scale, p.size / 2 * scale
			out[#out + 1] = { x - half, y - half, x + half, y + half }
		end
		return out
	end
	for _, case in ipairs({ { 0.9, W / 2 + D.toolbar.x, 4 }, { 1, 752, 8 }, { 1, W - 720, 8 }, { 1.4, W / 2 + D.toolbar.x, 4 } }) do
		local k, shift = L.RowFit(case[2], case[3] + L.TOOLBAR_HANDLE_H, 670, 48, boxes(case[1]))
		check(shift == 0 and k >= L.ROW_MIN_SCALE and k <= 1, "the row stays centred at ring scale " .. case[1] .. ", bar at " .. case[2])
		local clear, right, top = true, case[2] + 335 * k, case[3] + L.TOOLBAR_HANDLE_H + 48 * k
		for _, box in ipairs(boxes(case[1])) do clear = clear and (box[1] >= right or box[2] >= top) end
		check(clear, "and touches no button of the ring")
	end
	check(L.RowFit(603, 28, 670, 48, {}) == 1, "full size with nothing in the way")
	check(L.RowFit(603, 28, 670, 48, { { 300, 30, 358, 88 } }) == 1, "a button moved to the left does not change it")
	local k, shift = L.RowFit(603, 28, 670, 48, { { 700, 30, 758, 88 } })
	check(k == 1 and shift == L.RowShift(603, 670, 700) and shift < 0, "slides at full size when a smaller row does not help")
end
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
check(parse("spells") == "spells|" and parse("hechizos") == "spells|" and parse("Poderes") == "spells|", "/ft spells, in Spanish too")
check(parse("camara orbitar") == "camera|orbitar" and parse("cámara girar") == "camera|girar", "camera words")
check(parse("xyz 1") == "help|1", "unknown command")
check(L.ParseNumber("1,5") == 1.5 and L.ParseNumber(" 2 ") == 2, "numbers with comma or point")
check(L.ParseNumber("nan") == nil and L.ParseNumber("-nan") == nil, "NaN is not a number")
check(L.ParseNumber("abc") == nil and L.ParseNumber("") == nil and L.ParseNumber(nil) == nil, "text is not a number")

-- Core smoke test with a mock WoW API ---------------------------------------------
-- tests/test_extra.lua runs the part between the two MOCK marks too, to have the same game.
-- MOCK BEGIN
local calls = { bindings = {}, drivers = {}, protectedInCombat = 0, chat = {} }
local inCombat = false
local frames = {}

-- Strict mock: each widget type only has the methods the real WoW widget has (the subset this
-- addon may use). A misspelled or missing method is nil, so calling it fails the test the way it
-- would fail in game. Plain fields (button.IconMask, button.Border...) are nil unless set.
local REGION = { "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "GetSize", "GetWidth", "GetHeight",
	"Show", "Hide", "SetShown", "IsShown", "SetAlpha", "GetRect", "GetParent", "CreateAnimationGroup", "GetCenter",
	"SetHeight", "GetTop", "SetWidth" }
local KINDS = {
	texture = { "SetTexture", "SetTexCoord", "SetVertexColor", "SetBlendMode", "SetColorTexture",
		"AddMaskTexture", "RemoveMaskTexture", "SetAtlas", "SetDrawLayer", "SetDesaturated", "SetParent",
		"SetTexelSnappingBias", "SetSnapToPixelGrid", "SetGradient" },
	animgroup = { "CreateAnimation", "Play", "Stop", "IsPlaying", "SetLooping", "SetScript", "GetScript" },
	animation = { "SetScaleFrom", "SetScaleTo", "SetFromAlpha", "SetToAlpha", "SetDuration", "SetSmoothing",
		"SetTarget", "SetOrder", "SetFlipBookRows", "SetFlipBookColumns", "SetFlipBookFrames",
		"SetFlipBookFrameWidth", "SetFlipBookFrameHeight" },
	mask = { "SetTexture" },
	font = { "SetText", "SetTextColor", "SetJustifyH" },
	cooldown = { "SetSwipeTexture", "SetUseCircularEdge", "SetSwipeColor", "SetDrawBling" },
	frame = { "SetScale", "GetScale", "GetEffectiveScale", "SetAttribute", "GetAttribute", "SetScript", "GetScript",
		"RegisterEvent", "UnregisterEvent", "CreateTexture", "CreateMaskTexture", "CreateFontString", "SetMovable",
		"SetClampedToScreen", "StartMoving", "StopMovingOrSizing", "EnableMouse", "RegisterForDrag",
		"SetFrameStrata", "SetUserPlaced", "SetDontSavePosition", "Execute", "IsProtected",
		"HookScript", "IsMouseOver", "SetParent", "UnregisterAllEvents", "GetChildren", "SetFrameLevel", "GetFrameLevel",
		"SetUsingParentLevel", "GetFrameStrata", "SetAttributeNoHandler" },
}
KINDS.button = { "RegisterForClicks", "SetHighlightTexture", "SetPushedTexture", "GetHighlightTexture",
	"GetPushedTexture", "GetNormalTexture", "Click", "IsEnabled", "SetText", "SetFontString", "SetPushedTextOffset" }
KINDS.checkbutton = { "GetCheckedTexture" }
KINDS.statusbar = { "SetStatusBarTexture", "SetStatusBarColor", "SetMinMaxValues", "SetValue" }
local INHERITS = { animgroup = {}, animation = {}, texture = { "region" }, mask = { "region" }, font = { "region" }, cooldown = { "region", "frame" },
	frame = { "region" }, button = { "region", "frame" }, checkbutton = { "region", "frame", "button" }, statusbar = { "region", "frame" } }
KINDS.region = REGION

local protectedCalls = { SetPoint = true, ClearAllPoints = true, SetAllPoints = true, SetSize = true,
	SetScale = true, Show = true, Hide = true, SetShown = true, SetAttribute = true, SetParent = true,
	StartMoving = true, StopMovingOrSizing = true }

-- Protected: created from a secure template, or the parent of a protected frame (moving or
-- hiding the parent would move or hide the secure child).
local function isProtected(o)
	if o._protected then return true end
	for _, c in ipairs(o._children) do if isProtected(c) then return true end end
	return false
end

local newObject -- defined below; impl methods create child regions
local impl = {}
function impl:SetAttribute(k, v) self._attrs[k] = v; self._handled = (self._handled or 0) + 1 end
function impl:SetAttributeNoHandler(k, v) self._attrs[k] = v end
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
function impl:SetHeight(h) self._h = h end
function impl:SetWidth(w) self._w = w end
function impl:SetTextColor(r, g, b) self._color = { r, g, b } end
function impl:SetGradient(o, a, b) self._gradient = { o, a, b } end
function impl:SetColorTexture(r, g, b, a) self._colorTexture = { r, g, b, a } end
function impl:SetFontString(f) self._fontString = f end
function impl:SetPushedTexture(t) if type(t) == "table" then self._pu = t end end
function impl:SetBackdropColor(...) self._backdrop = { ... } end
function impl:SetBackdropBorderColor(...) self._backdropBorder = { ... } end
function impl:GetTop()
	local _, b, _, h = self:GetRect()
	return b + h
end
function impl:GetCenter()
	-- A frame placed by its centre on another frame's bottom-left corner (the ring buttons).
	local p = self._points[#self._points]
	if not self._rect and p and p[1] == "CENTER" and type(p[2]) == "table" and p[3] == "BOTTOMLEFT" then
		local l, b = p[2]:GetRect()
		local k = p[2]:GetEffectiveScale() / self:GetEffectiveScale()
		return l * k + p[4], b * k + p[5]
	end
	-- A frame placed by its left edge on another frame's left edge (the utility row's buttons).
	if not self._rect and p and p[1] == "LEFT" and type(p[2]) == "table" and p[3] == "LEFT" then
		local l, b, _, h = p[2]:GetRect()
		local k = p[2]:GetEffectiveScale() / self:GetEffectiveScale()
		return l * k + p[4] + self._w / 2, (b + h / 2) * k + p[5]
	end
	local l, b, w, h = self:GetRect()
	return l + w / 2, b + h / 2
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
function impl:RemoveMaskTexture(m)
	for i, x in ipairs(self._masks or {}) do if x == m then table.remove(self._masks, i); return end end
end
function impl:SetDrawLayer(layer, sub) self._layer, self._sublevel = layer, sub end
function impl:SetDesaturated(v) self._desaturated = v end
function impl:SetTarget(t) self._target = t end
function impl:SetUsingParentLevel(v) self._parentLevel = v end
function impl:SetSwipeTexture(f) self._swipeFile = f end
function impl:SetDrawBling(v) self._bling = v end
function impl:SetUseCircularEdge(v) self._circular = v end
function impl:SetFlipBookFrames(n) self._frames = n end
function impl:SetFrameLevel(l) self._level = l end
function impl:SetFrameStrata(s) self._strata = s end
function impl:EnableMouse(v) self._mouse = v end
function impl:GetFrameStrata() return self._strata or "MEDIUM" end
function impl:SetTexelSnappingBias(v) self._snapBias = v end
function impl:SetSnapToPixelGrid(v) self._snapGrid = v end
function impl:IsEnabled() return self._disabled ~= true end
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
function impl:CreateTexture(_, layer, _, sublevel) local t = newObject("texture", nil, self); t._layer, t._sublevel = layer, sublevel; return t end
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
-- The frame type's own methods, past any method a frame has as a field (Edit Mode's Hide
-- override): GetFrameMetatable().__index, as in game.
env.GetFrameMetatable = function()
	return { __index = setmetatable({}, { __index = function(_, k)
		return function(self, ...) return getmetatable(self).__index(self, k)(self, ...) end
	end }) }
end
local secureChecks = 0
env.issecurevariable = function() secureChecks = secureChecks + 1; return secureChecks % 3 == 0 end
env.UIParent = newObject("frame", "UIParent")
env.UIParent._w, env.UIParent._h = 1663, 768
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) calls.chat[#calls.chat + 1] = m end }
env.InCombatLockdown = function() return inCombat end
-- Cursor position in screen pixels, as GetCursorPosition returns it (the editor's drags read it).
local cursor = { x = 0, y = 0 }
env.GetCursorPosition = function() return cursor.x, cursor.y end
-- The game's own "Lock Action Bars" is off here: ForeverTouch has its own setting and never reads it.
-- (Kept in calls, like the clock: this file is close to Lua's limit of 200 local variables.)
calls.cvarReads = 0
env.GetCVarBool = function() calls.cvarReads = calls.cvarReads + 1; return false end
calls.clock = 100 -- GetTime: the same value during a frame, as in game
env.GetTime = function() return calls.clock end
env.SlashCmdList = {}
env.ClearOverrideBindings = function() calls.bindings = {} end
-- The player's own binding of a key, and the game's settings ForeverTouch may change.
calls.own = { F = "ASSISTTARGET" }
calls.cvars = { SoftTargetInteract = "1" }
env.GetBindingAction = function(key) return calls.own[key] or "" end
env.C_CVar = {
	GetCVar = function(k) return calls.cvars[k] end,
	SetCVar = function(k, v)
		assert(calls.cvars[k] ~= nil, "unexpected setting " .. tostring(k))
		calls.cvars[k] = v
	end,
}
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
	o._template = template
	if template and template:find("Backdrop") then
		-- BackdropTemplate's mixin (Blizzard_SharedXML/Backdrop.lua); the plain frame has none of it.
		rawset(o, "SetBackdropColor", impl.SetBackdropColor)
		rawset(o, "SetBackdropBorderColor", impl.SetBackdropBorderColor)
	end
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
-- Atlases the mock game has: the glow, and those Forever 1.60.1's own interface uses that the editor
-- window draws (the rest of the editor's look falls back to plain colours).
do
calls.atlases = { ["GarrLanding-CircleGlow"] = true, ["perks-list-hover"] = true, ["perks-divider"] = true,
	["glues-characterselect-tophud-middle-bg"] = true, ["glues-characterselect-tophud-bg-divider"] = true,
	["glues-characterselect-tophud-selected-middle"] = true, ["glues-characterselect-tophud-selected-line-middle"] = true,
	["common-button-square-gray-up"] = true, ["common-button-square-gray-down"] = true, ["common-icon-redx"] = true }
env.C_Texture = { GetAtlasInfo = function(name)
	if calls.atlases[name] then
		return { width = 64, height = 64, file = 4000000, leftTexCoord = 0.1, rightTexCoord = 0.6, topTexCoord = 0.2, bottomTexCoord = 0.3 }
	end
end }
env.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
end
env.LibStub = function(lib, silent)
	if lib == "LibButtonGlow-1.0" then return LBG end
	assert(lib == "LibActionButton-1.0", "unexpected library " .. tostring(lib))
	return { CreateButton = function(_, id, name, header, config)
		local b = newObject("checkbutton", name, header)
		b._config = config
		b._protected = true
		b._states = {}
		b._attrs.OnDragStart = "return 'drag'" -- the library's own drag code
		function b:SetState(state, kind, action) self._states[tostring(state)] = { kind, action } end
		b._hasAction = true
		function b:HasAction() return self._hasAction end
		function b:SetTooltip() env.GameTooltip:SetText("action " .. id) end
		b._level = 3
		-- The parts of Blizzard's ActionButtonTemplate (Blizzard_ActionBar/Mainline/
		-- ActionButtonTemplate.xml) and ActionButtonSpellFXTemplate the round skin touches.
		b.icon = newObject("texture", nil, b)
		b.IconMask = newObject("mask", nil, b)
		b.icon:AddMaskTexture(b.IconMask)
		b.cooldown = newObject("cooldown", nil, b)
		b.lossOfControlCooldown = newObject("cooldown", nil, b)
		b.chargeCooldown = newObject("cooldown", nil, b)
		b.NormalTexture = newObject("texture", nil, b)
		b.HighlightTexture = b:GetHighlightTexture()
		b.PushedTexture = b:GetPushedTexture()
		b.CheckedTexture = b:GetCheckedTexture()
		for _, k in ipairs({ "Border", "Flash", "NewActionTexture", "SpellHighlightTexture", "SlotBackground", "SlotArt" }) do
			b[k] = newObject("texture", nil, b)
		end
		b.InterruptDisplay = newObject("frame", nil, b); b.InterruptDisplay._shown = false
		b.TargetReticleAnimFrame = newObject("frame", nil, b); b.TargetReticleAnimFrame._shown = false
		local anim = newObject("frame", nil, b)
		anim.Fill = newObject("frame", nil, anim)
		anim.Fill.InnerGlowTexture = newObject("texture", nil, anim.Fill)
		anim.Fill.CastFill = newObject("texture", nil, anim.Fill)
		anim.Fill.FillMask = newObject("mask", nil, anim.Fill)
		anim.Fill.CastFill:AddMaskTexture(anim.Fill.FillMask)
		anim.EndBurst = newObject("frame", nil, anim)
		anim.EndBurst.GlowRing = newObject("texture", nil, anim.EndBurst)
		anim.EndBurst.EndMask = newObject("mask", nil, anim.EndBurst)
		anim.EndBurst.GlowRing:AddMaskTexture(anim.EndBurst.EndMask)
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
-- Edit Mode replaces Hide on its bars (EditModeActionBarMixin:HideOverride) and keeps their
-- shown state in isShownExternal; neither may run or stay from addon code.
local editModeHides = 0
for _, name in ipairs({ "MainActionBar" }) do
	rawset(env[name], "Hide", function(self) editModeHides = editModeHides + 1; self.isShownExternal = false; self._shown = false end)
	env[name].isShownExternal = true
end
env.MainActionBar:RegisterEvent("PLAYER_REGEN_ENABLED"); env.MainActionBar:RegisterEvent("ACTIONBAR_SHOWGRID")
for i = 1, 12 do
	local b = blizz("CheckButton", "ActionButton" .. i, env.MainActionBar, 45, 45, "SecureActionButtonTemplate")
	b:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
end
blizz("Frame", "GamepadMainActionBarFrame", env.UIParent, 300, 80)
rawset(env.GamepadMainActionBarFrame, "Hide", function(self) editModeHides = editModeHides + 1; self._shown = false end)
blizz("Frame", "MicroMenu", env.UIParent, 300, 40)
local microOrder = { "CharacterMicroButton", "TalentMicroButton", "MainMenuMicroButton" }
for i, name in ipairs(microOrder) do blizz("Button", name, env.MicroMenu, 32, 40).layoutIndex = i end
blizz("Frame", "BagsBar", env.UIParent, 200, 40)
rawset(env.BagsBar, "Layout", function() end)
blizz("Button", "MainMenuBarBackpackButton", env.BagsBar, 40, 40)
blizz("Button", "CharacterBag0Slot", env.BagsBar, 30, 30)
-- Forever hides and disables the key ring when the character has none.
blizz("Button", "KeyRingButton", env.BagsBar, 30, 30)
env.KeyRingButton._shown, env.KeyRingButton._disabled = false, true
for _, bar in ipairs({ "MultiBarBottomLeft", "MultiBarBottomRight" }) do
	blizz("Frame", bar, env.UIParent, 500, 40):RegisterEvent("ACTIONBAR_SHOWGRID")
	for i = 1, 12 do blizz("CheckButton", bar .. "Button" .. i, env[bar], 45, 45, "SecureActionButtonTemplate"):RegisterEvent("ACTIONBAR_SLOT_CHANGED") end
end
blizz("Frame", "StatusTrackingBarManager", env.UIParent, 800, 14)
blizz("Frame", "Minimap", env.UIParent, 140, 140)
-- The zone name button over the minimap (MinimapCluster.ZoneTextButton), which opens the world map.
blizz("Frame", "MinimapCluster", env.UIParent, 256, 256)
env.MinimapCluster.ZoneTextButton = blizz("Button", nil, env.MinimapCluster, 152, 23)
env.Minimap._rect = { 1500, 600, 140, 140 }
blizz("Frame", "MainStatusTrackingBarContainer", env.StatusTrackingBarManager, 800, 14)
blizz("Frame", "SecondaryStatusTrackingBarContainer", env.StatusTrackingBarManager, 800, 14)
env.MicroMenu:RegisterEvent("PLAYER_LEVEL_CHANGED"); env.BagsBar:RegisterEvent("BAG_UPDATE")
-- Taking a micro button fires its OnHide, which lays the micro menu out again unless the menu has
-- left its container (MicroMenuContainer.lua:45-49): record where the menu was then.
local menuParentWhenTaken
rawset(env.CharacterMicroButton, "SetParent", function(self, p)
	if menuParentWhenTaken == nil then menuParentWhenTaken = env.MicroMenu._parent end
	impl.SetParent(self, p)
end)
-- Blizzard's dispatchers that drive its action buttons (ActionButton.lua:253-375).
env.ActionBarActionEventsFrame = { frames = { [env.ActionButton1] = env.ActionButton1 } }
env.ActionBarButtonUpdateFrame = { frames = { [env.ActionButton2] = env.ActionButton2 } }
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
env.GameTooltip = { SetOwner = function(_, owner, anchor) tooltip.owner, tooltip.anchor, tooltip.points = owner, anchor, {} end,
	SetText = function(_, t) tooltip.text = t end, Show = function() tooltip.shown = true end,
	Hide = function() tooltip.shown = false end, GetOwner = function() return tooltip.owner end,
	IsForbidden = function() return false end, ClearAllPoints = function() tooltip.points = {} end,
	SetPoint = function(_, ...) tooltip.points[#tooltip.points + 1] = { ... } end }
env.UpdateMicroButtons = function() end -- Blizzard calls it on many events
env.UpdateMicroButtonsParent = function(parent)
	for _, name in ipairs(microOrder) do env[name]:SetParent(parent) end
end

-- MOCK END

-- The bags have their own file and tests (tests/test_bags.lua); here only that Core.lua calls them.
local coreNs = { Layout = L, Locale = Loc, Bags = { log = {} } }
load("Chat.lua", coreNs) -- its settings and math; the chat itself is tested in tests/test_chat.lua
for _, k in ipairs({ "Start", "Sync", "Refresh", "Slash" }) do
	coreNs.Bags[k] = function(v) coreNs.Bags.log[#coreNs.Bags.log + 1] = k; coreNs.Bags[k .. "Arg"] = v end
end
-- The bag settings the editor's Bags tab reads and sets (Bags.lua has them; tests/test_bags.lua
-- checks them there). Here they keep their own values and call OnChange like Bags.lua does.
do
	local B = coreNs.Bags
	B.MIN_SCALE, B.MAX_SCALE, B.SCALE_STEP, B.MIN_COLUMNS, B.MAX_COLUMNS = 0.8, 2.0, 0.1, 8, 20
	B.state = { on = true, scale = 1.3, columns = 10, row = false, keys = true, others = true }
	function B.Settings() local s = B.state; return s.on, s.scale, s.columns, s.row, s.keys, s.others end
	local function set(k) return function(v)
		B.log[#B.log + 1] = k
		B.state[k] = v
		if B.OnChange then B.OnChange() end
	end end
	B.SetOn, B.SetScale, B.SetRow = set("on"), set("scale"), set("row")
	B.SetKeys, B.SetOthers = set("keys"), set("others")
	B.SetColumns = function(n) set("columns")(math.max(B.MIN_COLUMNS, math.min(B.MAX_COLUMNS, n))) end
	function B.Reset()
		B.log[#B.log + 1] = "Reset"
		B.state.scale, B.state.columns, B.state.row = 1.3, 10, false
		if B.OnChange then B.OnChange() end
	end
end
-- The chat's look (Chat.lua): the same, with its own settings and limits.
do
	local C = coreNs.Chat
	C.log, C.on, C.state = {}, true, L.Copy(C.DEFAULTS)
	function C.Settings() return C.state end
	function C.IsOn() return C.state.on end
	for _, k in ipairs({ "Start", "Refresh", "Slash" }) do C[k] = function(v) C.log[#C.log + 1] = k; C[k .. "Arg"] = v end end
	for name, key in pairs({ SetOn = "on", SetText = "text", SetHold = "hold", SetBack = "back", SetSlide = "slide", SetDrag = "drag", SetScale = "scale" }) do
		C[name] = function(v) C.log[#C.log + 1] = name; C.state[key] = v; if C.OnChange then C.OnChange() end end
	end
end
-- The buttons around the ring (Extra.lua): built and tested in tests/test_extra.lua; here only the calls.
do
	load("Extra.lua", coreNs)
	local X = coreNs.Extra
	X.log, X.state = {}, L.Copy(X.DEFAULTS)
	function X.Settings() return X.state end
	function X.Group() return nil end
	function X.RingButtons() return {} end
	for _, k in ipairs({ "Build", "Apply", "SetLoose", "Combat", "CloseRing", "Slash" }) do
		X[k] = function(...) X.log[#X.log + 1] = k; X[k .. "Args"] = { ... } end
	end
end
env.GetLocale = function() return "esES" end -- a Spanish client, so the checks below read Spanish (the user's own client is enUS)
-- The world map and what the game does in combat to whoever opens it (game_map.lua; WOW_SRC runs the
-- same presses on Blizzard's own files).
calls.map = dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/game_map.lua")
	.new({ env = env, root = ROOT, src = os.getenv("WOW_SRC"), combat = function() return inCombat end })
env.date = os.date
env.debugstack = debug.traceback
env.C_AddOns = { GetAddOnMetadata = function() return "test-1" end }
do
	local report = assert(loadfile(ROOT .. "/Report.lua"))
	setfenv(report, env)
	report("ForeverTouch", coreNs)
end
local chunk = assert(loadfile(ROOT .. "/Core.lua"))
setfenv(chunk, env)
chunk("ForeverTouch", coreNs)

local FT = env.ForeverTouchFrame
check(FT and FT._scripts.OnEvent, "event frame created")
check(env.BINDING_NAME_FOREVERTOUCH_CAMERA_UP == Loc.esES.BINDING_UP, "key binding names in the client's language")
local fire = function(event, a1) FT._scripts.OnEvent(FT, event, a1) end

-- Saved settings from an older or damaged session.
env.ForeverTouchDB = { scale = 5, camera = "orbit", actions = { point = "TOPLEFT", x = 1, y = 2 } }
fire("ADDON_LOADED", "SomethingElse")
check(env.ForeverTouchDB.scale == 5, "ignores other addons")
fire("ADDON_LOADED", "ForeverTouch")
check(env.ForeverTouchDB.scale == L.SCALE_MAX and env.ForeverTouchDB.camera == "orbit", "settings normalized on load")
env.ForeverTouchDB.camera = "turn"

env.C_AddOns.IsAddOnLoaded = function(name) return name == "WoWImito" end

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
check(calls.bindings.F == "INTERACTTARGET" and calls.cvars.SoftTargetInteract == "3", "the hand's key interacts, with the game's interact key option on")
check(labButtons[1]._scale > labButtons[2]._scale, "main button is bigger")
check(labButtons[1].MasqueSkinned == true, "round skin applied")

-- Look: round buttons built like ConsolePort's (its art in Media/ConsolePort, our own code).
local MEDIA = "Interface\\AddOns\\ForeverTouch\\Media\\ConsolePort\\"
local function emptySlot(parent)
	for _, c in ipairs(parent._children) do
		if c._kind == "texture" and c._file == MEDIA .. "EmptyIcon" then return c end
	end
end
for _, b in ipairs({ labButtons[1], labButtons[7], env.ForeverTouchTarget, env.ForeverTouchBags }) do
	local name, art = b._name or "?", b.ftArt
	local ring = art and art.ring
	check(ring and ring._file == MEDIA .. "Main" and ring._layer == "OVERLAY" and ring._points[1][1] == "CENTER"
		and ring._w == b:GetWidth() and ring._h == b:GetWidth(), name .. " has ConsolePort's gold ring, button-sized, on top")
	local hl = b:GetHighlightTexture()
	check(hl._file == MEDIA .. "MainHighlight" and hl._blend == "ADD" and b:GetPushedTexture()._file == MEDIA .. "Main",
		name .. " hover and press use the ring textures, not a square")
	local icon = b.icon
	local mask = icon and icon._masks and icon._masks[1]
	check(mask and mask._file == MEDIA .. "Mask" and #icon._masks == 1, name .. " icon cut once by ConsolePort's round mask")
	local slotParent = (b == labButtons[1] or b == labButtons[7]) and icon:GetParent() or b
	local empty = emptySlot(slotParent)
	check(empty and empty._masks[1] == mask and empty._desaturated and empty._sublevel == -8, name .. " empty slot is ConsolePort's, round")
	check(ring._snapBias == 0 and ring._snapGrid == false and hl._snapBias == 0 and hl._snapGrid == false,
		name .. " ring drawn without pixel snapping (ConsolePort's sharpness)")
	local w, shadow = b:GetWidth() * b:GetScale(), b.ftShadow -- the ring buttons are scaled
	local sp = shadow and shadow._points[1]
	check(shadow and shadow._file == MEDIA .. "Shadow" and shadow:GetParent() == b:GetParent() and shadow._layer == "BACKGROUND"
		and shadow._sublevel == 7 and shadow._alpha == 0.3 and near(shadow._w, w * 82 / 64) and near(shadow._h, w * 82 / 64)
		and sp[1] == "CENTER" and sp[2] == b and sp[3] == "CENTER" and sp[4] == 0 and near(sp[5], -w * 6 / 64),
		name .. " has ConsolePort's soft shadow under it, on its parent")
	b._scripts.OnHide(b)
	local hidden = shadow and shadow._shown == false
	b._scripts.OnShow(b)
	check(hidden and shadow._shown == true, name .. " shadow hides and shows with the button")
end
check(env.ForeverTouchBags.icon._file == MEDIA .. "Bags.png" and env.ForeverTouchMap.icon._file == MEDIA .. "Map.png"
	and env.ForeverTouchMenu.icon._file == MEDIA .. "Menu.png", "utility row uses ConsolePort's bag, map and menu icons")

local b1 = labButtons[1]
check(b1._level == 5 and b1.icon:GetParent()._level == 3, "icon on its own frame below the button (ConsolePort's layers)")
for _, k in ipairs({ "cooldown", "lossOfControlCooldown", "chargeCooldown" }) do
	local cd = b1[k]
	check(cd._allPoints == b1.IconMask and cd._level == 4 and cd._parentLevel == false and cd._bling == false and cd._circular,
		k .. " between icon and ring, round edge, no bling")
end
check(b1.cooldown._swipeFile == MEDIA .. "Round" and b1.lossOfControlCooldown._swipeFile == MEDIA .. "Round",
	"cooldown and loss-of-control swipes are ConsolePort's round one")
check(b1.lossOfControlCooldown._swipe[1] == 0.17 and b1.lossOfControlCooldown._swipe[2] == 0, "loss of control stays red")
check(b1.Border._file == MEDIA .. "MainHighlight" and b1.Border._desaturated, "equipped-item border is a round ring")
for _, k in ipairs({ "Flash", "NewActionTexture", "SpellHighlightTexture", "CheckedTexture" }) do
	check(b1[k]._file == MEDIA .. "MainHighlight" and b1[k]._w == 45, k .. " is the round lit ring, not Blizzard's square")
end
check(b1.SlotBackground._shown == false and b1.SlotArt._shown == false, "Blizzard's square slot art hidden")

check(b1._config.text.count.font.size == 20, "bigger charge numbers")
check(b1._config.spellCastVFX == true, "Blizzard's casting effects on the buttons are on")
local anim = b1.SpellCastAnimFrame
local fill = anim.Fill
check(#fill.CastFill._masks == 1 and fill.CastFill._masks[1] == b1.IconMask, "casting fill: Blizzard's square mask off, round mask on")
check(fill.InnerGlowTexture._masks[1] == b1.IconMask and fill.InnerGlowTexture._allPoints == b1.IconMask, "casting glow fills the round mask")
check(#anim.EndBurst.GlowRing._masks == 1 and anim.EndBurst.GlowRing._masks[1] == b1.IconMask, "end-of-cast burst cut round")
check(math.abs(anim._scale - 45 / 46) < 1e-9 and anim._level == 4, "casting animation sized to the button, under the ring")
anim._scripts.OnHide(anim)
check(b1.cooldown._swipe[4] == 0.75, "cooldown swipe keeps its lighter shade after a cast")

b1.TargetReticleAnimFrame:Show()
check(b1.TargetReticleAnimFrame._shown == false, "square targeting reticle stays hidden")
b1.InterruptDisplay:Show()
check(b1.InterruptDisplay._shown == false and b1.ftInterrupt._shown and b1.ftInterrupt._masks[1] == b1.IconMask,
	"an interrupt flashes round instead of Blizzard's square border")

local art2 = labButtons[2].ftArt
check(art2.glow and art2.glow._file == MEDIA .. "RoundLoop" and art2.burst._file == MEDIA .. "RoundStart"
	and art2.glow._blend == "ADD" and art2.glow._layer == "OVERLAY" and art2.glow._sublevel == 6
	and art2.burst._sublevel == 7 and not art2.glow._shown, "ConsolePort's proc flipbooks ready and hidden")
local gp = art2.glow._points
check(gp[1][2] == art2.ring and gp[1][4] == -0.2 * 45 and art2.burst._points[1][4] == -0.6 * 45, "proc glow a fifth bigger than the ring, burst bigger")
check(art2.loop._anims[1]._type == "FlipBook" and art2.loop._anims[1]._frames == 30 and art2.loop._looping == "REPEAT", "proc loop is a 30-frame flipbook")
check(env.ForeverTouchTarget.ftArt.glow == nil, "no proc glow on the target button")
LBG.ShowOverlayGlow(labButtons[2])
check(art2.burst._shown and art2.intro:IsPlaying() and not art2.glow._shown, "proc starts with the burst")
art2.intro:GetScript("OnFinished")(art2.intro)
check(not art2.burst._shown and art2.glow._shown and art2.loop:IsPlaying(), "then loops")
local function nextFrame(o) local f = o:GetScript("OnUpdate"); if f then f(o, 0.016) end end
nextFrame(labButtons[2].__LBGoverlay)
check(labButtons[2].__LBGoverlay._alpha == 0, "square glow stays invisible on our button after its next frame")
LBG.HideOverlayGlow(labButtons[2])
check(not art2.glow._shown and not art2.burst._shown and not art2.loop:IsPlaying(), "proc end hides the round glow")
art2.intro:GetScript("OnFinished")(art2.intro)
check(not art2.glow._shown, "a burst ending after the proc ended does not start the loop")
local other = newObject("checkbutton", "OtherAddonButton", nil)
LBG.ShowOverlayGlow(other)
check(other.__LBGoverlay._alpha == 1 and other.__LBGoverlay:GetScript("OnUpdate") ~= nil,
	"pooled glow gets its alpha and its OnUpdate back on another addon's button")
LBG.HideOverlayGlow(other)
local press = b1.ftArt.press
b1._scripts.OnMouseDown(b1)
check(press:IsPlaying() and press._anims[1]._type == "Scale" and press._anims[1]._from[1] < 1
	and press._anims[1]._target == b1.ftArt.ring, "tap makes the ring shrink and spring back")
press:Stop()
b1._scripts.PreClick(b1)
check(press:IsPlaying(), "a click without a touch-down plays it too")
press:Stop()
inCombat = true
LBG.ShowOverlayGlow(labButtons[3]); LBG.HideOverlayGlow(labButtons[3])
labButtons[3]._scripts.OnMouseDown(labButtons[3])
labButtons[3].InterruptDisplay:Show(); labButtons[3].TargetReticleAnimFrame:Show()
check(calls.protectedInCombat == 0, "glow, tap and cast feedback change nothing protected in combat")
inCombat = false
function calls.allLocked(v)
	for _, b in ipairs(labButtons) do if b._attrs.buttonlock ~= v then return false end end
	return #labButtons == 12
end
check(calls.allLocked(true), "the ring's spells are locked by default, with the game's own option off")
do
	local prevent = true
	for _, b in ipairs(labButtons) do prevent = prevent and b._attrs.unlockedpreventdrag == true end
	check(prevent, "every ring button casts on release while its spells are unlocked (unlockedpreventdrag)")
end
check(env.ForeverTouchTarget._attrs.type == "macro" and env.ForeverTouchTarget._attrs.macrotext == "/targetenemy", "target button")
-- The gear: Blizzard's own game menu button sits invisible on top of it, so a tap is a click on it.
local gear, mmb = env.ForeverTouchMenu, env.MainMenuMicroButton
check(gear._attrs.type == nil and gear._mouse == false, "the gear itself takes no taps and is not a click proxy")
check(mmb._parent == gear and mmb._allPoints == gear and mmb._alpha == 0 and mmb._level > gear:GetFrameLevel()
	and mmb._strata == gear:GetFrameStrata(), "Blizzard's game menu button lies invisible on top of the gear")
mmb:SetAlpha(1); mmb._scripts.OnEnable(mmb)
check(mmb._alpha == 0, "stays invisible when Blizzard enables it again")
mmb:SetAlpha(0.5); mmb._scripts.OnDisable(mmb)
check(mmb._alpha == 0, "and when Blizzard disables it")
gear.ftArt.press:Stop()
mmb._scripts.OnMouseDown(mmb)
check(gear.ftArt.press:IsPlaying(), "a tap on it makes the gear's ring spring")
gear.ftArt.press:Stop()
-- Bags and map open Blizzard's windows through Blizzard's own buttons, with a secure click, so no
-- addon code opens the world map (its pins call a protected function) or the bags.
local bagsB, mapB = env.ForeverTouchBags, env.ForeverTouchMap
check(bagsB._protected and bagsB._attrs.type == "click"
	and bagsB._attrs.clickbutton == env.MainMenuBarBackpackButton and bagsB._scripts.OnClick == nil,
	"bags button: a secure click on Blizzard's backpack button")
check(mapB._protected and mapB._attrs.type == "click"
	and mapB._attrs.clickbutton == env.MinimapCluster.ZoneTextButton and mapB._scripts.OnClick == nil,
	"map button: a secure click on the minimap's zone button, which opens the world map")
do
	local f = assert(io.open(ROOT .. "/Core.lua"))
	local src = f:read("*a"):gsub("%-%-[^\n]*", "")
	f:close()
	local direct = 0
	for _ in src:gmatch("ToggleWorldMap%(%)") do direct = direct + 1 end
	local bagsDirect = 0
	for _ in src:gmatch("ToggleAllBags%(%)") do bagsDirect = bagsDirect + 1 end
	check(direct == 1 and bagsDirect == 1, "ToggleWorldMap and ToggleAllBags appear only in the fallback for a missing Blizzard button")
end
-- The map in combat, pressed as a finger does it.
do
	local game, report = calls.map, env.ForeverTouchReport
	local function said(text) return calls.chat[#calls.chat]:find(text, 1, true) ~= nil end
	local mockSecure = env.issecurevariable
	env.issecurevariable = function(t, name)
		if type(t) == "string" then return true end
		if t == game.map and game.tainted["WorldMapFrame." .. name] then return false, "ForeverTouch" end
		return true
	end
	-- The game's side works as in game: what an addon calls is refused in combat and only there.
	local addonOpens = setfenv(assert(loadstring("return function(open) open() end", "@" .. ROOT .. "/Core.lua")), env)()
	inCombat = true
	addonOpens(env.ToggleWorldMap)
	check(game.refused == 1 and not game.map:IsShown(), "in combat the game refuses a map opened from addon code, as the old button did")
	local entry = report.blocked[1]
	check(#report.blocked == 1 and entry.what == "ShowUIPanel/HideUIPanel" and entry.combat and entry.version == "test-1"
		and entry.tainted == "" and entry.stack:find("Core.lua", 1, true) ~= nil, "the refusal is written down, with who called")
	addonOpens(env.ToggleWorldMap)
	check(#report.blocked == 1 and entry.times == 2, "the same refusal again only adds to its count")
	local events
	for _, f in ipairs(frames) do if f._ev and f._ev.ADDON_ACTION_BLOCKED then events = f end end
	local function blockedCall(addon, what) events._scripts.OnEvent(events, "ADDON_ACTION_BLOCKED", addon, what) end
	blockedCall("OtherAddon", "Frame:Hide()")
	check(#report.blocked == 1, "another addon's blocked call is not ours")
	for i = 1, 7 do blockedCall("ForeverTouch", "Frame:Test" .. i .. "()") end
	check(#report.blocked == 5 and report.blocked[1].what == "Frame:Test7()", "ForeverTouch's are kept, the last five")
	env.SlashCmdList.FOREVERTOUCH("informe")
	check(said("Frame:Test3()") and said("en combate"), "/ft report shows them")
	for _, mini in ipairs({ false, true }) do
		for _, onDown in ipairs({ true, false }) do
			for _, finger in ipairs({ "LeftButton", "RightButton" }) do
				game.cvars.miniWorldMap, game.cvars.ActionButtonUseKeyDown = mini, onDown
				local how = (mini and "small" or "full screen") .. (onDown and ", acting on press" or ", acting on release")
					.. (finger == "LeftButton" and ", a tap" or ", a long touch")
				local o, c, r = game.opened, game.closed, game.refused
				game.press(mapB, finger)
				check(game.opened == o + 1 and game.map:IsShown() and game.refused == r, "the map button opens the map in combat (" .. how .. ")")
				game.press(mapB, finger)
				check(game.closed == c + 1 and not game.map:IsShown() and game.refused == r, "and closes it (" .. how .. ")")
			end
		end
	end
	check(#game.zoneClicks == 16 and table.concat(game.zoneClicks, ""):gsub("LeftButton", "") == "", "Blizzard's zone button only gets left clicks")
	check(next(game.tainted) == nil, "no field of the map is written from addon code")
	check(report.map.opened == 8 and report.map.closed == 8 and not report.map.refused, "every press in combat is counted")
	game.press(bagsB); game.press(bagsB, "RightButton")
	check(game.bagClicks == 2, "the bags button clicks Blizzard's backpack button once per press, from secure code")
	inCombat = false
	game.press(mapB); game.press(mapB)
	check(report.map.opened == 8, "presses out of combat are not")
	-- If an addon had spoiled something the game reads on the way, the button says so and the cause is kept.
	inCombat = true
	report.blocked = {}
	game.cvars.miniWorldMap = false
	game.press(mapB)
	local spoil = setfenv(assert(loadstring("return function(map) map.isMaximized = true end", "@" .. ROOT .. "/Core.lua")), env)()
	spoil(game.map)
	game.press(mapB)
	check(game.map:IsShown() and report.map.refused == 1 and said(Loc.esES.REPORT_MAP_REFUSED), "a press that does nothing in combat is said and counted")
	check(report.blocked[1].tainted == "WorldMapFrame.isMaximized (ForeverTouch)", "with the field that addon code had written")
	inCombat = false
	game.press(mapB)
	check(not game.map:IsShown(), "out of combat it closes")
	game.map.isMaximized = nil
	env.issecurevariable = mockSecure
end

-- Blizzard bars and the menu/bags toolbar.
local strip, zone = env.ForeverTouchToolbarMenu, env.ForeverTouchToolbar
local hiddenP = env.MainActionBar._parent
check(hiddenP ~= env.UIParent and hiddenP._shown == false, "main bar moved into a hidden frame")
check(env.MainActionBar._ev.PLAYER_REGEN_ENABLED == nil and env.MainActionBar._ev.ACTIONBAR_SHOWGRID == nil, "main bar no longer reacts to combat or dragging")
check(env.ActionButton1._attrs.statehidden == true and env.ActionButton12._shown == false and next(env.ActionButton1._ev) == nil, "Blizzard action buttons hidden and quiet")
check(env.ActionButton1._handled == nil and env.MultiBarBottomLeftButton3._handled == nil, "statehidden set without the button's handler (no action update from addon code)")
check(env.ActionBarActionEventsFrame.frames[env.ActionButton1] == nil and env.ActionBarButtonUpdateFrame.frames[env.ActionButton2] == nil,
	"hidden buttons left Blizzard's event and update lists")
check(editModeHides == 0, "Edit Mode's Hide override never runs from addon code (the frame type's Hide is used)")
check(env.MainActionBar.isShownExternal == nil, "Edit Mode's shown state cleared")
check(env.GamepadMainActionBarFrame._parent == env.UIParent and env.GamepadMainActionBarFrame._shown == false, "gamepad bar hidden in place, like ConsolePort")
check(env.MicroMenu._parent == hiddenP and env.BagsBar._parent == hiddenP and next(env.MicroMenu._ev) == nil and next(env.BagsBar._ev) == nil,
	"micro menu and bag bar hidden without their events")
check(env.StatusTrackingBarManager._parent == hiddenP and env.MainStatusTrackingBarContainer._parent == env.StatusTrackingBarManager
	and env.SecondaryStatusTrackingBarContainer._parent == env.StatusTrackingBarManager, "only the status bar manager is hidden; its bars stay in it")
check(menuParentWhenTaken == hiddenP, "Blizzard's micro menu is hidden before its first button is taken")
check(env.CharacterMicroButton._parent == strip and env.CharacterBag0Slot._parent == strip
	and env.MainMenuBarBackpackButton._parent == strip, "micro menu and bag slots moved into the toolbar")
check(env.MainMenuMicroButton._parent == env.ForeverTouchMenu, "the game menu button stays on the gear, not in the row")
check(env.KeyRingButton._shown == false, "a key ring Blizzard hid stays hidden")
check(near(env.MainMenuBarBackpackButton._scale, L.TOOLBAR_BAG_SIZE / 40) and near(env.CharacterBag0Slot._scale, L.TOOLBAR_BAG_SIZE / 30), "bag slots sized for the toolbar")
local cp = env.CharacterMicroButton._points[#env.CharacterMicroButton._points]
local tp = env.TalentMicroButton._points[#env.TalentMicroButton._points]
local bp = env.MainMenuBarBackpackButton._points[#env.MainMenuBarBackpackButton._points]
check(cp[4] == L.TOOLBAR_PAD and tp[4] == L.TOOLBAR_PAD + 32 + L.TOOLBAR_GAP, "menu buttons in Blizzard's order")
check(near(bp[4] * env.MainMenuBarBackpackButton._scale, L.TOOLBAR_PAD + 2 * (32 + L.TOOLBAR_GAP) + 36 + L.TOOLBAR_GAP), "backpack last, after the bag slot")
local _, rowW, rowH = L.Row({ 32, 32, 36, 36 }, { 40, 40, 36, 36 })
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
do
	zone._rect = { 712 - L.XP_BAR_W / 2, 4, L.XP_BAR_W, L.TOOLBAR_HANDLE_H }
	local lowest = env.ForeverTouchButton7
	local k = lowest:GetEffectiveScale() / zone:GetEffectiveScale()
	lowest._rect = { 1086 / k, 40 / k, 58 / k, 58 / k }
	zone._scripts.OnEnter(zone)
	local op = strip._points[#strip._points]
	check(#strip._points == 1 and op[1] == "BOTTOM" and op[3] == "TOP" and op[4] == 0, "opens centred over the experience bar when the ring is clear")
	zone._mouseOver = false; zone._scripts.OnUpdate(zone, 2)
	check(strip._scale == 1, "at its full size")
	local savedW, savedH = strip._w, strip._h
	strip._w, strip._h = 670, 48
	lowest._rect = { 848 / k, 70 / k, 58 / k, 58 / k }
	zone._scripts.OnEnter(zone)
	op = strip._points[#strip._points]
	check(op[4] == 0 and near(strip._scale, 0.83), "a button just above it makes it smaller, still centred over the bar")
	zone._mouseOver = false; zone._scripts.OnUpdate(zone, 2)
	lowest._rect = { 848 / k, 40 / k, 58 / k, 58 / k }
	zone._scripts.OnEnter(zone)
	op = strip._points[#strip._points]
	check(op[1] == "BOTTOM" and near(op[4], 848 - L.TOOLBAR_RING_GAP - (712 + 335)), "slides left just clear of a button it cannot fit under")
	check(strip._scale == 1, "at its full size again")
	zone._mouseOver = false; zone._scripts.OnUpdate(zone, 2)
	strip._w, strip._h = savedW, savedH
	lowest._rect = nil; zone._rect = nil
end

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
-- Blizzard's bag bar layout anchors the bag slots to its hidden bar: the row is laid out again.
env.CharacterBag0Slot._points = { "MARK" }
env.BagsBar:Layout()
local bagP = env.CharacterBag0Slot._points[#env.CharacterBag0Slot._points]
check(bagP and bagP[1] == "BOTTOMLEFT" and bagP[2] == strip, "bag slots laid out again after Blizzard's bag bar layout")
check(env.KeyRingButton._shown == false, "the hidden key ring stays hidden after it")

-- Blizzard moves the micro buttons back (vehicle, its own layout) or shows its bars again.
env.UpdateMicroButtonsParent(env.MicroMenu)
check(env.CharacterMicroButton._parent == strip and env.TalentMicroButton._parent == strip, "micro buttons taken back")
check(env.MainMenuMicroButton._parent == env.ForeverTouchMenu and env.MainMenuMicroButton._alpha == 0, "game menu button back on the gear, invisible")
local cp2 = env.CharacterMicroButton._points[#env.CharacterMicroButton._points]
check(cp2 and cp2[1] == "BOTTOMLEFT" and cp2[4] == L.TOOLBAR_PAD, "buttons taken back are laid out again")
env.MainActionBar:Show()
check(env.MainActionBar._parent == hiddenP, "main bar shown by Blizzard stays inside the hidden frame")
-- Edit Mode shows its bars when it opens: nothing of ours runs then.
local takenBefore = env.CharacterMicroButton._points
env.MainStatusTrackingBarContainer:Show(); env.MultiBarBottomLeft:Show(); env.MainActionBar:Show()
check(env.CharacterMicroButton._points == takenBefore and editModeHides == 0 and rawget(env.MainActionBar, "Show") == nil
	and rawget(env.MainStatusTrackingBarContainer, "Show") == nil and rawget(env.MultiBarBottomLeft, "Show") == nil,
	"Blizzard showing its hidden bars runs none of our code")
env.GamepadMainActionBarFrame:Show()
check(env.GamepadMainActionBarFrame._shown == false and editModeHides == 0, "gamepad bar hidden again when Blizzard shows it")
env.GamepadMainActionBarFrame._protected = true
inCombat = true
local chatN, protN = #calls.chat, calls.protectedInCombat
env.UpdateMicroButtonsParent(env.MicroMenu)
check(env.CharacterMicroButton._parent == strip and env.MainMenuMicroButton._parent == env.ForeverTouchMenu
	and calls.protectedInCombat == protN, "micro buttons taken back in combat without protected calls")
env.GamepadMainActionBarFrame:Show() -- Blizzard's own Show counts once; ours must add nothing
check(env.GamepadMainActionBarFrame._shown == true and calls.protectedInCombat == protN + 1, "protected bar waits for the end of combat")
check(#calls.chat == chatN, "Blizzard's own changes in combat print nothing")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(env.GamepadMainActionBarFrame._shown == false and env.GamepadMainActionBarFrame._parent == env.UIParent, "protected bar hidden again after combat")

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
check(calls.bindings.F == "INTERACTTARGET" and next(calls.bindings, next(calls.bindings)) == nil, "camera off leaves only the hand's key")
calls.own.F = "MULTIACTIONBAR1BUTTON4"
slash("camera off")
check(calls.bindings.F == nil, "a key the player gave to an ability stays the player's")
calls.own.F = nil
slash("camera off")
check(calls.bindings.F == "INTERACTTARGET", "an unbound key interacts")
calls.own.F = "ASSISTTARGET"
slash("camara")
check(calls.chat[#calls.chat]:find("modo de cámara: off", 1, true) ~= nil, "camera mode shown in Spanish")
slash("camara orbitar"); slash("camara")
check(calls.chat[#calls.chat]:find("orbitar", 1, true) ~= nil and not calls.chat[#calls.chat]:find("orbit ", 1, true), "orbit shown as orbitar")
slash("camara off")
slash("off")
check(env.ForeverTouchDB.enabled == false and reloads == 1, "off reloads the UI to give Blizzard's bars back")
slash("on")
check(env.ForeverTouchDB.enabled == true and calls.drivers["ForeverTouchActions:visibility"], "on shows")
slash("efectos")
local a1 = labButtons[1].ftArt
check(a1.burst._shown and a1.intro:IsPlaying() and a1.press:IsPlaying(), "/ft efectos shows the proc glow and the press")
slash("efectos")
check(not a1.burst._shown and not a1.glow._shown and not a1.loop:IsPlaying(), "/ft efectos again turns it off")
slash("redondo off")
check(env.ForeverTouchDB.round == false and calls.chat[#calls.chat]:find("/reload", 1, true), "/ft redondo off asks for a reload")
slash("redondo on")
slash("velocidad 2")
env.ForeverTouch_Camera("UP", "down"); env.ForeverTouch_Camera("UP", "up")
check(moves[1] == "UpStart:2" and moves[2] == "UpStop", "camera binding moves the view at the set speed")
slash("mover")
-- Shown on screen: the frame and every parent shown (a child hides with its parent in game).
local function visible(f)
	while f do
		if f._shown == false then return false end
		f = f._parent
	end
	return true
end
local movers = 0
for _, f in ipairs(frames) do if f._scripts.OnDragStart and visible(f) and f ~= env.ForeverTouchMinimapButton then movers = movers + 1 end end
check(movers == 3 + 1 + 13 + 3, "editor shows the three group movers, the menu row's tab, and a handle on each ring and utility button")
check(env.ForeverTouchEditor._shown == true, "editor window shown")
-- Drag the action ring: the new position is saved as a corner anchor in UIParent units.
local actionMover
for _, f in ipairs(frames) do if f._scripts.OnDragStart and f._allPoints == env.ForeverTouchActions then actionMover = f end end
check(actionMover ~= nil, "mover covers the action ring")
local A = env.ForeverTouchActions
local ringBefore = L.Copy(env.ForeverTouchDB.actions)
actionMover._scripts.OnDragStart(actionMover)
check(A._moving == true, "drag starts moving the ring")
A._rect = { 1100, 40, A._w, A._h }
actionMover._scripts.OnDragStop(actionMover)
local s = A._scale
local want = L.AnchorFromRect(1100 * s, 40 * s, A._w * s, A._h * s, 1663, 768)
check(A._moving == false and env.ForeverTouchDB.actions.point == want.point and env.ForeverTouchDB.actions.x == L.Snap(want.x)
	and env.ForeverTouchDB.actions.y == L.Snap(want.y), "drag stop saves the anchor, snapped to the grid")
A._rect = nil
env.ForeverTouchEditorUndo._scripts.OnClick(env.ForeverTouchEditorUndo)
check(env.ForeverTouchDB.actions.x == ringBefore.x and env.ForeverTouchDB.actions.y == ringBefore.y
	and env.ForeverTouchDB.actions.point == ringBefore.point, "Deshacer puts the ring back")

-- Editor: drag one ring button by its handle, larger than the button, above the ring's mover.
local function handleOf(button)
	for _, f in ipairs(frames) do
		if f._scripts.OnDragStart and f._points[1] and f._points[1][2] == button then return f end
	end
end
local b1h, k = handleOf(labButtons[1]), A:GetEffectiveScale() / env.UIParent:GetEffectiveScale()
check(b1h and near(b1h._w, 88 * k * L.EDIT_GRAB) and b1h._level > actionMover._level and b1h._strata == "DIALOG",
	"main button handle: bigger than the button, on top of the ring mover")
local function center(b) local p = b._points[#b._points]; return p[4] * b._scale, p[5] * b._scale end
local x0, y0 = center(labButtons[1])
-- A finger on a button's centre, in screen pixels.
local function touch(b) local x, y = b:GetCenter(); local s = b:GetEffectiveScale(); return x * s, y * s end
local t1x, t1y = touch(labButtons[1])
cursor.x, cursor.y = t1x, t1y
b1h._scripts.OnDragStart(b1h)
cursor.x, cursor.y = t1x + 50 * A:GetEffectiveScale(), t1y + 21 * A:GetEffectiveScale()
b1h._scripts.OnUpdate(b1h, 0.1)
local x1, y1 = center(labButtons[1])
check(near(x1 - x0, 50) and near(y1 - y0, 21), "the button follows the finger")
b1h._scripts.OnDragStop(b1h)
x1, y1 = center(labButtons[1])
check(env.ForeverTouchDB.buttons[1].x == 48 and env.ForeverTouchDB.buttons[1].y == 24 and near(x1 - x0, 48) and near(y1 - y0, 24),
	"on release it snaps to the grid and is saved")
-- Grab circles overlap: a finger on button 4 that lands in button 3's circle still moves button 4.
local b3h, b4h = handleOf(labButtons[3]), handleOf(labButtons[4])
local x3, y3 = center(labButtons[3])
local x4, y4 = center(labButtons[4])
local t4x, t4y = touch(labButtons[4])
cursor.x, cursor.y = t4x, t4y
b3h._scripts.OnDragStart(b3h)
cursor.x, cursor.y = t4x + 40, t4y
check(b3h._scripts.OnUpdate == nil and b4h._scripts.OnUpdate ~= nil, "a drag in an overlap goes to the button nearest the finger")
b4h._scripts.OnUpdate(b4h, 0.1)
b3h._scripts.OnDragStop(b3h)
local x3b, y3b = center(labButtons[3])
local x4b = center(labButtons[4])
check(near(x3b, x3) and near(y3b, y3) and not near(x4b, x4) and env.ForeverTouchDB.buttons[3] == nil
	and env.ForeverTouchDB.buttons[4] ~= nil and b4h._scripts.OnUpdate == nil, "button 4 moved and button 3 stayed")
env.ForeverTouchEditorUndo._scripts.OnClick(env.ForeverTouchEditorUndo)
check(env.ForeverTouchDB.buttons[4] == nil, "Deshacer puts button 4 back")
local th = handleOf(env.ForeverTouchTarget)
check(th and near(th._w, L.SMALL_SIZE * k * L.EDIT_GRAB), "the target button has a handle too")
env.ForeverTouchEditorUndo._scripts.OnClick(env.ForeverTouchEditorUndo)
x1, y1 = center(labButtons[1])
check(env.ForeverTouchDB.buttons[1] == nil and near(x1, x0) and near(y1, y0), "Deshacer puts the button back on the arc")
env.ForeverTouchEditorUndo._scripts.OnClick(env.ForeverTouchEditorUndo)
check(calls.chat[#calls.chat]:find("nada que deshacer", 1, true) ~= nil, "nothing left to undo")
-- Restablecer: every place back to the default, and Deshacer brings the moves back.
env.ForeverTouchDB.buttons[5] = { x = -300, y = 40 }
env.ForeverTouchDB.toolbar = { point = "BOTTOMLEFT", x = 16, y = 8 }
env.ForeverTouchEditorReset._scripts.OnClick(env.ForeverTouchEditorReset)
check(next(env.ForeverTouchDB.buttons) == nil and env.ForeverTouchDB.toolbar.point == L.DEFAULTS.toolbar.point, "Restablecer: default places")
env.ForeverTouchEditorUndo._scripts.OnClick(env.ForeverTouchEditorUndo)
check(env.ForeverTouchDB.buttons[5].x == -300 and env.ForeverTouchDB.toolbar.point == "BOTTOMLEFT", "Deshacer after Restablecer")
env.ForeverTouchDB.buttons[5] = nil; env.ForeverTouchDB.toolbar = L.Copy(L.DEFAULTS.toolbar)
-- Bags, map and game menu move one by one; the row's mover still moves all three.
do
local bagsH, mapH, menuH = handleOf(env.ForeverTouchBags), handleOf(env.ForeverTouchMap), handleOf(env.ForeverTouchMenu)
local function ucenter(b) local x, y = b:GetCenter(); return x, y end
check(bagsH and mapH and menuH and menuH._strata == "DIALOG" and env.MainMenuMicroButton._strata ~= "DIALOG"
	and near(mapH._w, L.UTILITY_SIZE * env.ForeverTouchUtility:GetEffectiveScale() / env.UIParent:GetEffectiveScale() * L.EDIT_GRAB),
	"bags, map and menu have their own handles, above Blizzard's game menu button")
local bx0, by0 = ucenter(env.ForeverTouchBags)
local mx0, my0 = ucenter(env.ForeverTouchMap)
local gx0, gy0 = ucenter(env.ForeverTouchMenu)
local tmx, tmy = touch(env.ForeverTouchMap)
local us = env.ForeverTouchUtility:GetEffectiveScale()
cursor.x, cursor.y = tmx, tmy
mapH._scripts.OnDragStart(mapH)
cursor.x, cursor.y = tmx + 13 * us, tmy - 30 * us
mapH._scripts.OnUpdate(mapH, 0.1)
mapH._scripts.OnDragStop(mapH)
local mx1, my1 = ucenter(env.ForeverTouchMap)
local bx1, by1 = ucenter(env.ForeverTouchBags)
local gx1, gy1 = ucenter(env.ForeverTouchMenu)
check(env.ForeverTouchDB.utilityButtons.map.x == 16 and env.ForeverTouchDB.utilityButtons.map.y == -32
	and near(mx1 - mx0, 16) and near(my1 - my0, -32), "the map button moves alone, snapped and saved")
check(near(bx1, bx0) and near(by1, by0) and near(gx1, gx0) and near(gy1, gy0)
	and env.ForeverTouchDB.utilityButtons.bags == nil and env.ForeverTouchDB.utilityButtons.menu == nil, "bags and menu stay")
local tgx, tgy = touch(env.ForeverTouchMenu)
cursor.x, cursor.y = tgx, tgy
menuH._scripts.OnDragStart(menuH)
cursor.x, cursor.y = tgx - 40 * us, tgy + 24 * us
menuH._scripts.OnUpdate(menuH, 0.1)
menuH._scripts.OnDragStop(menuH)
check(env.ForeverTouchDB.utilityButtons.menu.x == -40 and env.ForeverTouchDB.utilityButtons.menu.y == 24
	and env.MainMenuMicroButton._parent == env.ForeverTouchMenu and env.MainMenuMicroButton._allPoints == env.ForeverTouchMenu,
	"the game menu slot moves and Blizzard's button stays on it")
env.ForeverTouchEditorUndo._scripts.OnClick(env.ForeverTouchEditorUndo)
check(env.ForeverTouchDB.utilityButtons.menu == nil and env.ForeverTouchDB.utilityButtons.map ~= nil, "Deshacer puts the menu back")
env.ForeverTouchEditorReset._scripts.OnClick(env.ForeverTouchEditorReset)
mx1, my1 = ucenter(env.ForeverTouchMap)
check(next(env.ForeverTouchDB.utilityButtons) == nil and near(mx1, mx0) and near(my1, my0), "Restablecer puts the map back")
env.ForeverTouchEditorUndo._scripts.OnClick(env.ForeverTouchEditorUndo)
check(env.ForeverTouchDB.utilityButtons.map.x == 16, "Deshacer after Restablecer brings the map move back")
env.ForeverTouchEditorReset._scripts.OnClick(env.ForeverTouchEditorReset)
-- The buttons' grab circles cover the whole row, so the row moves by a tab just outside them.
local U = env.ForeverTouchUtility
local rowMover
for _, f in ipairs(frames) do if f._scripts.OnDragStart and f._allPoints == U then rowMover = f end end
local tab = rowMover and rowMover.tab
local uk = U:GetEffectiveScale() / env.UIParent:GetEffectiveScale()
local overhang = L.UTILITY_SIZE * (L.EDIT_GRAB - 1) / 2 * uk
local tp = tab and tab._points[1]
check(tab and visible(tab) and tab._level > mapH._level and tab._h == L.EDIT_TAB_H and tp[1] == "BOTTOMLEFT" and tp[2] == rowMover
	and tp[3] == "TOPLEFT" and tp[5] > overhang, "the menu row has a tab above it, clear of the buttons' grab circles")
local placesBefore = L.Copy(env.ForeverTouchDB.utilityButtons)
local uRect = U._rect
U._rect = { 400, 300, 148, 44 }
tab._scripts.OnDragStart(tab)
check(U._moving == true, "dragging the tab moves the whole row")
tab._scripts.OnDragStop(tab)
check(U._moving == false and type(env.ForeverTouchDB.utility) == "table" and next(env.ForeverTouchDB.utilityButtons) == next(placesBefore),
	"the row's new place is saved and the buttons keep their places in it")
env.ForeverTouchEditorUndo._scripts.OnClick(env.ForeverTouchEditorUndo)
check(env.ForeverTouchDB.utility == "auto", "Deshacer puts the row back")
-- A row at the top of the screen gets its tab below it.
local sl, sb, sw, sh = env.UIParent:GetRect()
U._rect = { 400, (sb + sh) / U:GetEffectiveScale() * env.UIParent:GetEffectiveScale() - 50, 148, 44 }
env.ForeverTouchEditorDone._scripts.OnClick(env.ForeverTouchEditorDone)
slash("mover")
tp = tab._points[1]
check(tp[1] == "TOPLEFT" and tp[3] == "BOTTOMLEFT" and tp[5] < -overhang, "a row at the top of the screen has its tab below it")
U._rect = uRect
-- The label "Menú" is drawn by the tab itself, not under its green.
local labelOnTab = false
for _, c in ipairs(tab._children) do if c._kind == "font" and c._text == "Menú" then labelOnTab = true end end
check(labelOnTab, "the menu row's label belongs to its tab")
-- The tab picks its side again when the row moves without reopening the editor (/ft escala here,
-- Deshacer and Restablecer go through the same layout step).
U._rect = { 400, 300, 148, 44 }
slash("escala 0,8")
check(tab._points[1][1] == "BOTTOMLEFT", "tab above a row in the middle of the screen")
U._rect = { 400, (sb + sh) / U:GetEffectiveScale() * env.UIParent:GetEffectiveScale() - 50, 148, 44 }
slash("escala 0,8")
check(tab._points[1][1] == "TOPLEFT", "tab moves below when the row reaches the top, with the editor still open")
U._rect = uRect
end
-- Opciones and Avanzado tabs: the /ft options as rows, in step with the commands.
do
local E = env.ForeverTouchEditor
local tabs = { mover = env.ForeverTouchEditorTabMover, options = env.ForeverTouchEditorTabOptions,
	advanced = env.ForeverTouchEditorTabAdvanced }
check(tabs.mover and tabs.options and tabs.advanced and tabs.options._h >= 36 and tabs.options._w >= 44,
	"the editor has Mover, Opciones and Avanzado tabs big enough for a finger")
check(E.tabMark._points[1][2] == tabs.mover and E.undo._shown ~= false and E._h == L.EditorHeight(0),
	"the editor opens on Mover with Deshacer and Restablecer")
local function rowsOf(name)
	local out = {}
	for _, c in ipairs(E._children) do
		if c._kind == "frame" and c.label and c.refresh then out[#out + 1] = c end
	end
	local shown = {}
	for _, r in ipairs(out) do if visible(r) then shown[#shown + 1] = r end end
	return shown, out
end
local function rowNamed(text)
	local _, all = rowsOf()
	for _, r in ipairs(all) do if r.label._text == text then return r end end
end
local function tap(b) b._scripts.OnClick(b, "LeftButton") end
check(#rowsOf() == 0, "no option rows on the Mover tab")
tap(tabs.options)
local count = 0
for _, f in ipairs(frames) do if f._scripts.OnDragStart and visible(f) and f ~= env.ForeverTouchMinimapButton then count = count + 1 end end
check(#rowsOf() == 6 and count == 0 and E.undo._shown == false and E.reset._shown == false and E._h == L.EditorHeight(6)
	and E.tabMark._points[1][2] == tabs.options, "Opciones: six rows, no movers or handles, no Deshacer or Restablecer")
-- Size: - and + in steps of 0.1, shown on the row and kept in step with /ft escala.
local size = rowNamed("Tamaño de los botones")
check(size and size.less._w >= 44 and size.less._h >= 36 and size.value._text == "0.8", "size row shows the scale")
tap(size.more)
check(near(env.ForeverTouchDB.scale, 0.9) and near(env.ForeverTouchActions._scale, 0.9) and size.value._text == "0.9", "+ makes the buttons bigger")
slash("escala 1,8")
tap(size.more)
check(near(env.ForeverTouchDB.scale, L.SCALE_MAX) and size.value._text == "1.8", "/ft escala shows on the row, + stops at the largest size")
slash("escala 0,8")
-- Camera stick: < and > go through girar, orbitar and no, and rebind the stick.
local cam = rowNamed("Stick de cámara")
check(cam.value._text == "no", "camera row shows the mode")
tap(cam.more)
check(env.ForeverTouchDB.camera == "turn" and cam.value._text == "girar" and calls.bindings.LEFT == "TURNLEFT", "> picks girar and rebinds")
tap(cam.more)
check(env.ForeverTouchDB.camera == "orbit" and cam.value._text == "orbitar" and calls.bindings.LEFT == "FOREVERTOUCH_CAMERA_LEFT", "> again picks orbitar")
tap(cam.less); tap(cam.less)
check(env.ForeverTouchDB.camera == "off" and calls.bindings.LEFT == nil and calls.bindings.F == "INTERACTTARGET", "< goes back to no, which clears the camera's bindings")
slash("camara girar")
check(cam.value._text == "girar", "/ft camara shows on the row")
slash("camara off")
-- Camera speed.
local speed = rowNamed("Velocidad de la cámara")
for _ = 1, 40 do tap(speed.less) end
check(near(env.ForeverTouchDB.cameraSpeed, L.SPEED_MIN) and speed.value._text == ("%.1f"):format(L.SPEED_MIN), "- stops at the slowest speed")
slash("velocidad 2")
check(speed.value._text == "2.0", "/ft velocidad shows on the row")
-- Minimap button: yes or no.
local mm = rowNamed("Botón del minimapa")
check(mm.button._text == "Sí" and mm.button._w >= 44, "minimap row: shown")
tap(mm.button)
check(env.ForeverTouchDB.minimap.hide == true and env.ForeverTouchMinimapButton._shown == false and mm.button._text == "No", "tap hides the minimap button")
slash("minimapa")
check(mm.button._text == "Sí" and env.ForeverTouchMinimapButton._shown == true, "/ft minimapa shows on the row")
-- Lock spells: the row decides the ring's lock, the game's own option does not.
local lockRow = rowNamed("Bloquear hechizos")
check(lockRow and lockRow.button._text == "Sí" and calls.allLocked(true), "lock row: on by default")
tap(lockRow.button)
check(env.ForeverTouchDB.lockSpells == false and lockRow.button._text == "No" and calls.allLocked(nil), "No: the spells can always be dragged, and it is saved")
tap(lockRow.button)
check(env.ForeverTouchDB.lockSpells == true and lockRow.button._text == "Sí" and calls.allLocked(true), "Sí locks them again")
-- Avanzado.
tap(tabs.advanced)
check(#rowsOf() == 4 and E._h == L.EditorHeight(4) and visible(rowNamed("Botones redondos (con /reload)")), "Avanzado: four rows")
local round = rowNamed("Botones redondos (con /reload)")
tap(round.button)
check(env.ForeverTouchDB.round == false and round.button._text == "No" and calls.chat[#calls.chat]:find("/reload", 1, true), "round buttons off, asks for /reload")
tap(round.button)
check(env.ForeverTouchDB.round == true and round.button._text == "Sí", "and back on")
local fx = rowNamed("Probar el brillo de proc")
tap(fx.button)
check(a1.burst._shown and fx.button._text == "Sí", "tap shows the proc glow")
slash("efectos")
check(not a1.glow._shown and fx.button._text == "No", "/ft efectos turns it off and the row follows")
-- Factory settings: the first tap asks, the second one resets.
local resetRow = rowNamed("Valores de fábrica")
slash("escala 1,2")
tap(resetRow.button)
check(near(env.ForeverTouchDB.scale, 1.2) and resetRow.button._text:find("Seguro", 1, true)
	and calls.chat[#calls.chat]:find(Loc.esES.RESET_WARNING, 1, true) ~= nil, "first tap only asks, and warns that the places are erased too")
tap(resetRow.button)
check(env.ForeverTouchDB.scale == L.DEFAULTS.scale and env.ForeverTouchDB.enabled == true and resetRow.button._text == "Restablecer todo",
	"second tap restores the factory settings, keeps the addon on")
tap(resetRow.button)
tap(tabs.options)
tap(tabs.advanced)
check(resetRow.button._text == "Restablecer todo" and resetRow.armed == false, "changing tab cancels a pending confirmation")
-- Back to Mover: movers and handles come back.
tap(tabs.mover)
count = 0
for _, f in ipairs(frames) do if f._scripts.OnDragStart and visible(f) and f ~= env.ForeverTouchMinimapButton then count = count + 1 end end
check(count == 3 + 1 + 13 + 3 and #rowsOf() == 0 and E.undo._shown == true and E._h == L.EditorHeight(0), "Mover again: movers and handles back")
-- A finger still on a button when another tab is tapped: that move goes back.
local h7 = handleOf(labButtons[7])
local t7x, t7y = touch(labButtons[7])
cursor.x, cursor.y = t7x, t7y
h7._scripts.OnDragStart(h7)
cursor.x, cursor.y = t7x + 60, t7y
h7._scripts.OnUpdate(h7, 0.1)
check(env.ForeverTouchDB.buttons[7] ~= nil, "move in progress")
tap(tabs.options)
check(env.ForeverTouchDB.buttons[7] == nil and h7._scripts.OnUpdate == nil, "switching tab puts the move in progress back")
tap(tabs.mover)
-- /ft opciones opens the window on Opciones.
env.ForeverTouchEditorDone._scripts.OnClick(env.ForeverTouchEditorDone)
slash("opciones")
check(E._shown and E.tabMark._points[1][2] == tabs.options and #rowsOf() == 6, "/ft opciones opens on Opciones")
-- Desactivar: two taps, then the UI reloads to give Blizzard's bars back.
tap(tabs.advanced)
local off = rowNamed("Quitar ForeverTouch (recarga)")
local r0 = reloads
tap(off.button)
check(reloads == r0 and env.ForeverTouchDB.enabled == true, "first tap only asks")
tap(off.button)
check(reloads == r0 + 1 and env.ForeverTouchDB.enabled == false, "second tap turns it off and reloads")
env.ForeverTouchEditorDone._scripts.OnClick(env.ForeverTouchEditorDone)
slash("on")
slash("velocidad 2"); slash("escala 0,8")
slash("mover")
end
-- Bags tab: the bag window's settings, the same values as its own gear and /ft bags.
do
	local E = env.ForeverTouchEditor
	local B = coreNs.Bags
	local tab = env.ForeverTouchEditorTabBags
	check(tab and tab._w >= 44 and tab._h >= 36, "a Bags tab, big enough for a finger")
	local fits = true
	for _, b in ipairs({ env.ForeverTouchEditorTabMover, env.ForeverTouchEditorTabOptions, env.ForeverTouchEditorTabAdvanced, env.ForeverTouchEditorTabExtra, tab, env.ForeverTouchEditorTabChat }) do
		local x = b._points[1][4]
		if math.abs(x) + b._w / 2 > L.EDITOR_W / 2 then fits = false end
	end
	check(fits, "the six tabs fit across the window")
	tab._scripts.OnClick(tab)
	local rows = {}
	for _, c in ipairs(E._children) do
		if c._kind == "frame" and c.label and c.refresh and visible(c) then rows[c.label._text] = c end
	end
	local count = 0
	for _ in pairs(rows) do count = count + 1 end
	check(count == 7 and E._h == L.EditorHeight(7), "Bags tab: seven rows")
	local on, size, cols, row, reset = rows[Loc.esES.ROW_BAGS_ON], rows[Loc.esES.ROW_BAGS_SIZE], rows[Loc.esES.BAGS_COLUMNS],
		rows[Loc.esES.ROW_BAGS_ROW], rows[Loc.esES.ROW_BAGS_RESET]
	check(on and size and cols and row and reset and on.button._text == "Sí" and size.value._text == "1.3"
		and cols.value._text == "10" and row.button._text == "No", "the rows show the bag window's settings")
	on.button._scripts.OnClick(on.button)
	check(B.state.on == false and on.button._text == "No", "one tap gives the game's own bags back")
	on.button._scripts.OnClick(on.button)
	size.more._scripts.OnClick(size.more)
	check(near(B.state.scale, 1.4) and size.value._text == "1.4", "+ makes the bag window bigger")
	for _ = 1, 20 do size.more._scripts.OnClick(size.more) end
	check(near(B.state.scale, B.MAX_SCALE), "and stops at the largest size")
	cols.less._scripts.OnClick(cols.less)
	check(B.state.columns == 9 and cols.value._text == "9", "- takes a column away")
	row.button._scripts.OnClick(row.button)
	check(B.state.row == true and row.button._text == "Sí", "the row of equipped bags turns on")
	local keys, others = rows[Loc.esES.ROW_BAGS_KEYS], rows[Loc.esES.ROW_BAGS_OTHERS]
	check(keys and others and keys.button._text == "Sí" and others.button._text == "Sí", "the keyring and the other characters are on at first")
	keys.button._scripts.OnClick(keys.button); others.button._scripts.OnClick(others.button)
	check(B.state.keys == false and B.state.others == false and keys.button._text == "No" and others.button._text == "No", "and one tap leaves each one out")
	-- The window's own gear changes a setting: the tab follows.
	B.state.scale, B.state.columns = 1.6, 12
	B.OnChange()
	check(size.value._text == "1.6" and cols.value._text == "12", "the tab follows the bag window's own buttons")
	B.log = {}
	reset.button._scripts.OnClick(reset.button)
	check(#B.log == 0 and reset.button._text:find("Seguro", 1, true), "first tap only asks")
	reset.button._scripts.OnClick(reset.button)
	check(B.log[1] == "Reset" and size.value._text == "1.3" and cols.value._text == "10" and row.button._text == "No",
		"second tap puts the bag window back to its first size and place")
	env.ForeverTouchEditorTabMover._scripts.OnClick(env.ForeverTouchEditorTabMover)
end
-- Chat tab: every setting of the chat's look, the first row to go back to the game's own chat.
do
	local E, C = env.ForeverTouchEditor, coreNs.Chat
	local tab = env.ForeverTouchEditorTabChat
	check(tab and tab._w >= 44 and tab._h >= 36, "a Chat tab, big enough for a finger")
	tab._scripts.OnClick(tab)
	local rows, count = {}, 0
	for _, c in ipairs(E._children) do
		if c._kind == "frame" and c.label and c.refresh and visible(c) then rows[c.label._text] = c; count = count + 1 end
	end
	check(count == 7 and E._h == L.EditorHeight(7) and E._h * 1.2 < 768, "Chat tab: seven rows, on the screen")
	local T = Loc.esES
	local on, text, hold, back, slide, drag, scale = rows[T.ROW_CHAT_ON], rows[T.ROW_CHAT_TEXT], rows[T.ROW_CHAT_HOLD], rows[T.ROW_CHAT_BACK],
		rows[T.ROW_CHAT_SLIDE], rows[T.ROW_CHAT_DRAG], rows[T.ROW_CHAT_SCALE]
	check(on.button._text == "Sí" and text.value._text == "22" and hold.value._text == "20 s" and back.value._text == "40%"
		and slide.button._text == "Sí" and drag.button._text == "Sí" and scale.value._text == "1.2", "the rows show the chat's settings")
	on.button._scripts.OnClick(on.button)
	check(C.state.on == false and on.button._text == "No", "one tap gives the game's own chat back")
	on.button._scripts.OnClick(on.button)
	text.more._scripts.OnClick(text.more)
	check(C.state.text == 24 and text.value._text == "24", "+ makes the text bigger")
	for _ = 1, 3 do hold.more._scripts.OnClick(hold.more) end
	check(C.state.hold == 0 and hold.value._text == T.CHAT_ALWAYS, "messages can stay for good")
	hold.less._scripts.OnClick(hold.less)
	check(C.state.hold == 60 and hold.value._text == "60 s", "and back")
	for _ = 1, 20 do back.less._scripts.OnClick(back.less) end
	check(C.state.back == 0 and back.value._text == "0%", "the dark bands can go")
	slide.button._scripts.OnClick(slide.button); drag.button._scripts.OnClick(drag.button)
	check(C.state.slide == false and C.state.drag == false, "the slide and the finger turn off")
	for _ = 1, 20 do scale.more._scripts.OnClick(scale.more) end
	check(near(C.state.scale, C.MAX_SCALE) and scale.value._text == "1.6", "tabs and writing box stop at the largest size")
	env.ForeverTouchEditorTabMover._scripts.OnClick(env.ForeverTouchEditorTabMover)
end
-- The editor window's look: ConsolePort's settings windows, drawn with atlases Forever's own
-- interface uses, big enough for a finger.
do
	local E = env.ForeverTouchEditor
	local function rowNamed(text)
		for _, c in ipairs(E._children) do
			if c._kind == "frame" and c.label and c.refresh and c.label._text == text then return c end
		end
	end
	slash("opciones")
	check(E._template == "TooltipBackdropTemplate" and E._backdrop and E._backdrop[4] > 0.9, "a dark panel with the game's tooltip frame, like the bag window")
	local tabs = { env.ForeverTouchEditorTabMover, env.ForeverTouchEditorTabOptions, env.ForeverTouchEditorTabAdvanced, env.ForeverTouchEditorTabBags, env.ForeverTouchEditorTabChat }
	local plain, bg, gold = true, true, true
	for _, b in ipairs(tabs) do
		if b._template then plain = false end
		local found = false
		for _, c in ipairs(b._children) do if c._atlas == "glues-characterselect-tophud-middle-bg" then found = true end end
		bg = bg and found
		if b ~= env.ForeverTouchEditorTabOptions and not (b.label._color and b.label._color[3] == 0) then gold = false end
	end
	check(plain and bg and tabs[1]._h >= 44, "tabs are the character select bar's pieces, not red buttons, 44 high")
	check(env.ForeverTouchEditorTabOptions.label._color[3] == 1 and gold, "the chosen tab is white, the others gold")
	check(E.tabLit._atlas == "glues-characterselect-tophud-selected-middle" and E.tabLit._points[1][2] == env.ForeverTouchEditorTabOptions
		and E.tabMark._atlas == "glues-characterselect-tophud-selected-line-middle", "the chosen tab is lit, with its line under it")
	check(E.inner._shown ~= false and E.inner._gradient, "a darker inside behind the rows")
	local row = rowNamed(Loc.esES.ROW_SIZE)
	check(row.band._file == 4000000 and row.band._coords[1] == 0.6 and row.band._coords[2] == 0.1, "each row has ConsolePort's band, mirrored")
	check(row.more._w == L.EDITOR_STEP_W and row.more._h == L.EDITOR_STEP_W and row.more._template == nil, "- and + are square buttons for a finger")
	local up, down
	for _, c in ipairs(row.more._children) do
		if c._atlas == "common-button-square-gray-up" then up = true end
		if c._atlas == "common-button-square-gray-down" then down = c end
	end
	check(up and down and row.more._pu == down, "ConsolePort's grey square, pressed in when touched")
	check(row.well and row.well._w >= 100 and row.well._h >= 40 and row.value._text ~= nil, "the value sits in a dark box")
	local minimap = rowNamed(Loc.esES.ROW_MINIMAP)
	local before = env.ForeverTouchDB.minimap.hide
	check(minimap.check.border._colorTexture[1] == 1 and minimap.check.dot._shown ~= false, "an on row has the gold box with its dot")
	minimap._scripts.OnMouseUp(minimap)
	check(env.ForeverTouchDB.minimap.hide == not before and minimap.check.dot._shown == false
		and minimap.check.border._colorTexture[1] == 0.25 and minimap.button._text == "No", "a tap anywhere on the row turns it off, and the box goes grey")
	minimap._scripts.OnMouseUp(minimap)
	check(env.ForeverTouchDB.minimap.hide == before, "and on again")
	slash("opciones")
	env.ForeverTouchEditorTabAdvanced._scripts.OnClick(env.ForeverTouchEditorTabAdvanced)
	local off = rowNamed(Loc.esES.ROW_OFF)
	off.button._scripts.OnClick(off.button)
	check(off.button.label._color[1] == 1 and off.button.label._color[2] < 0.5, "a row that asks to confirm turns red")
	env.ForeverTouchEditorTabOptions._scripts.OnClick(env.ForeverTouchEditorTabOptions)
	check(off.button.label._color[2] > 0.8 and not off.armed, "and gold again on another tab")
	local tall = true
	for _, b in ipairs({ env.ForeverTouchEditorDone, env.ForeverTouchEditorUndo, env.ForeverTouchEditorReset, off.button, minimap.button }) do
		if b._h < 40 or b._template then tall = false end
	end
	check(tall, "every button in the window is a flat button at least 40 high")
	local X = env.ForeverTouchEditorClose
	check(X and X._w >= 44 and X.icon._atlas == "common-icon-redx", "a close square with the red X in the corner")
	X._scripts.OnClick(X)
	check(E._shown == false, "the X closes the window like Listo")
	-- Every atlas the window draws is one Forever 1.60.1's own interface uses (Gethe/wow-ui-source
	-- forever 1.60.1): perks-list-hover (Blizzard_CatalogShopRefundFlow_Elements.xml:105),
	-- perks-divider (Blizzard_CatalogShopRefundFlow.xml:60), glues-characterselect-tophud-*
	-- (Blizzard_CharacterSelectNavBar), common-button-square-gray-up/-down
	-- (Blizzard_SharedXML/ModelSceneControlFrame.xml), common-icon-redx (Blizzard_CharacterCreate).
	local f = assert(io.open(ROOT .. "/Core.lua"))
	local src = f:read("*a")
	f:close()
	local unknown = {}
	for name in src:gmatch('lookAtlas%([^,]+, "([^"]+)"') do if not calls.atlases[name] then unknown[#unknown + 1] = name end end
	for name in src:gmatch('lookSquare%([^\n]-"([%w%-]+)"%)') do if not calls.atlases[name] then unknown[#unknown + 1] = name end end
	check(#unknown == 0, "the window draws only atlases Forever uses: " .. table.concat(unknown, " "))
end

-- The menu row holds secure buttons now, so it is protected in combat: /ft reset there changes
-- nothing protected and places the row's buttons when combat ends.
do
	env.ForeverTouchEditorDone._scripts.OnClick(env.ForeverTouchEditorDone)
	check(env.ForeverTouchUtility:IsProtected(), "the menu row is protected (it holds secure buttons)")
	env.ForeverTouchDB.utilityButtons.map = { x = 40, y = 8 }
	local saved = L.Copy(env.ForeverTouchDB)
	local mapB = env.ForeverTouchMap
	local function mapPlace() local q = mapB._points[#mapB._points]; return q[4], q[5] end
	local pts = mapB._points -- ClearAllPoints gives the mock a new table
	inCombat = true
	local pc = calls.protectedInCombat
	slash("reset")
	check(calls.protectedInCombat == pc and mapB._points == pts, "/ft reset in combat makes no protected call and leaves the row alone")
	inCombat = false
	fire("PLAYER_REGEN_ENABLED")
	local ax, ay = mapPlace()
	check(mapB._points ~= pts and ax == L.UTILITY_SIZE + L.UTILITY_GAP and ay == 0, "the map button is placed after combat")
	for k in pairs(env.ForeverTouchDB) do env.ForeverTouchDB[k] = nil end
	for k, v in pairs(saved) do env.ForeverTouchDB[k] = v end
	env.ForeverTouchDB.utilityButtons.map = nil
	slash("mover")
end
-- Tooltips: shown on a touch by ForeverTouch's own frame, beside the ring, hidden after a few
-- seconds, on leaving, in combat (by default) or with the editor open; never someone else's.
do
	env.ForeverTouchEditorDone._scripts.OnClick(env.ForeverTouchEditorDone)
	local owner = env.ForeverTouchTipOwner
	local function tick(s) if owner._scripts.OnUpdate then owner._scripts.OnUpdate(owner, s) end end
	local function enter(b) b._scripts.OnEnter(b) end
	local b3, b4 = labButtons[3], labButtons[4]
	check(owner and env.ForeverTouchDB.tooltips == "nocombat" and labButtons[1]._config.tooltip == "disabled",
		"tooltips out of combat by default, LibActionButton's own tooltip stays off")
	enter(b3)
	local tp = tooltip.points[1]
	check(tooltip.shown and tooltip.owner == owner and tooltip.text == "action 3" and tooltip.anchor == "ANCHOR_NONE",
		"a touch on a ring button shows its spell, owned by ForeverTouch's frame")
	check(tp and tp[2] == env.ForeverTouchActions and tp[1]:find("RIGHT$") and tp[3]:find("LEFT$") and tp[4] == -L.TIP_GAP,
		"the tooltip sits beside the ring, on the side away from the screen edge")
	tick(1.5)
	check(tooltip.shown, "still shown after 1.5 seconds")
	tick(1.6)
	check(not tooltip.shown and owner._scripts.OnUpdate == nil, "hidden after 3 seconds")
	enter(b3); tick(2); enter(b4); tick(2)
	check(tooltip.shown and tooltip.text == "action 4", "a second button starts the time again")
	tick(1.1)
	check(not tooltip.shown, "and hides 3 seconds after the second touch")
	b4._hasAction = false
	enter(b4)
	check(not tooltip.shown, "no tooltip for an empty slot")
	b4._hasAction = true
	enter(b3); b3._scripts.OnLeave(b3)
	check(not tooltip.shown, "leaving the button hides it")
	-- Someone else's tooltip is left alone.
	enter(b3)
	local other = env.CreateFrame("Frame", nil, env.UIParent)
	env.GameTooltip:SetOwner(other, "ANCHOR_TOP"); env.GameTooltip:SetText("other"); env.GameTooltip:Show()
	tick(3.5)
	b3._scripts.OnLeave(b3)
	check(tooltip.shown and tooltip.owner == other, "another owner's tooltip is never hidden")
	env.GameTooltip:Hide()
	-- Target, bags and map show their names.
	enter(env.ForeverTouchTarget)
	check(tooltip.shown and tooltip.text == Loc.esES.TIP_TARGET, "target button tooltip")
	enter(env.ForeverTouchBags)
	check(tooltip.shown and tooltip.text == Loc.esES.TIP_BAGS and tooltip.points[1][2] == env.ForeverTouchUtility, "bags tooltip, beside the menu row")
	enter(env.ForeverTouchMap)
	check(tooltip.text == Loc.esES.TIP_MAP, "map tooltip")
	tick(3.1)
	-- Combat: out of combat only by default.
	enter(b3)
	inCombat = true
	fire("PLAYER_REGEN_DISABLED")
	check(not tooltip.shown, "combat hides it")
	enter(b3)
	check(not tooltip.shown, "no tooltip in combat by default")
	env.ForeverTouchDB.tooltips = "always"
	enter(b3)
	check(tooltip.shown and tooltip.text == "action 3", "'always' shows it in combat too")
	fire("PLAYER_REGEN_DISABLED")
	check(tooltip.shown, "and combat starting leaves it on")
	tick(3.1)
	inCombat = false
	fire("PLAYER_REGEN_ENABLED")
	env.ForeverTouchDB.tooltips = "off"
	enter(b3)
	check(not tooltip.shown, "'off': no tooltips")
	env.ForeverTouchDB.tooltips = "nocombat"
	-- None while the editor is open.
	slash("mover")
	enter(b3)
	check(not tooltip.shown, "no tooltips from the ring while the editor is open")
	env.ForeverTouchEditorDone._scripts.OnClick(env.ForeverTouchEditorDone)
	-- Blizzard's own game menu tooltip hides after the same time.
	local mmb = env.MainMenuMicroButton
	env.GameTooltip:SetOwner(mmb, "ANCHOR_RIGHT"); env.GameTooltip:Show()
	mmb._scripts.OnEnter(mmb)
	tick(2)
	check(tooltip.shown and tooltip.owner == mmb, "the game menu's tooltip stays for a moment")
	tick(1.1)
	check(not tooltip.shown, "then hides after the same time")
	env.ForeverTouchDB.tooltips = "off"
	env.GameTooltip:SetOwner(mmb, "ANCHOR_RIGHT"); env.GameTooltip:Show()
	mmb._scripts.OnEnter(mmb)
	check(not tooltip.shown, "with tooltips off it hides at once")
	env.ForeverTouchDB.tooltips = "nocombat"
	-- The Opciones row.
	slash("opciones")
	local row
	for _, c in ipairs(env.ForeverTouchEditor._children) do
		if c.label and c.label._text == Loc.esES.ROW_TOOLTIPS then row = c end
	end
	check(row and row.value._text == Loc.esES.TIP_NOCOMBAT, "Opciones has the tooltips row")
	row.more._scripts.OnClick(row.more)
	check(env.ForeverTouchDB.tooltips == "always" and row.value._text == Loc.esES.TIP_ALWAYS, "> picks always")
	row.more._scripts.OnClick(row.more)
	check(env.ForeverTouchDB.tooltips == "off" and row.value._text == Loc.esES.TIP_OFF, "> again picks off")
	row.less._scripts.OnClick(row.less); row.less._scripts.OnClick(row.less)
	check(env.ForeverTouchDB.tooltips == "nocombat", "< goes back")
	env.ForeverTouchEditorDone._scripts.OnClick(env.ForeverTouchEditorDone)
	slash("mover")
end
-- Listo closes it and says how the places are kept; Blizzard's AddOn button opens and closes it.
env.ForeverTouchEditorDone._scripts.OnClick(env.ForeverTouchEditorDone)
check(env.ForeverTouchEditor._shown == false and b1h._shown == false and actionMover._shown == false, "Listo closes the editor")
check(calls.chat[#calls.chat]:find("menú", 1, true) ~= nil and calls.chat[#calls.chat]:find("/reload", 1, true) ~= nil
	and calls.chat[#calls.chat]:find("launcher", 1, true) ~= nil and env.ForeverTouchEditorSave == nil,
	"Listo closes without a reload, like Bartender4, and says when the game writes the places")
env.ForeverTouch_OnAddonCompartmentClick("ForeverTouch", "LeftButton")
check(env.ForeverTouchEditor._shown == true and b1h._shown == true, "the AddOn button by the minimap opens the editor")
env.ForeverTouch_OnAddonCompartmentClick("ForeverTouch", "LeftButton")
check(env.ForeverTouchEditor._shown == false, "and closes it")
inCombat = true
env.ForeverTouch_OnAddonCompartmentClick("ForeverTouch", "LeftButton")
check(env.ForeverTouchEditor._shown == false and calls.chat[#calls.chat]:find("combate", 1, true) ~= nil, "no editor in combat")
inCombat = false
-- ForeverTouch's own round button on the minimap's edge: easy to tap, opens the editor, slides
-- around the edge with a drag and keeps its angle.
local mb = env.ForeverTouchMinimapButton
local function mbOffset() local p = mb._points[#mb._points]; return p[4], p[5] end
local r = 70 + L.MINIMAP_BUTTON_GAP
local ox, oy = mbOffset()
check(mb and mb._parent == env.Minimap and mb._w == L.MINIMAP_BUTTON_SIZE and mb._w >= 36 and mb._shown
	and mb._points[#mb._points][2] == env.Minimap and near(ox, r * math.cos(math.rad(200))) and near(oy, r * math.sin(math.rad(200))),
	"minimap button on the minimap's edge at its default angle, big enough to tap")
mb._scripts.OnClick(mb, "LeftButton")
check(env.ForeverTouchEditor._shown == true, "a tap on the minimap button opens the editor")
mb._scripts.OnClick(mb, "LeftButton")
check(env.ForeverTouchEditor._shown == false, "another tap closes it")
local mx, my = env.Minimap:GetCenter()
local ms = env.Minimap:GetEffectiveScale()
mb._scripts.OnDragStart(mb)
cursor.x, cursor.y = mx * ms, (my + 100) * ms
mb._scripts.OnUpdate(mb, 0.1)
mb._scripts.OnDragStop(mb)
ox, oy = mbOffset()
check(env.ForeverTouchDB.minimap.angle == 90 and near(ox, 0) and near(oy, r) and mb._scripts.OnUpdate == nil,
	"dragging slides it around the edge and saves the angle")
slash("minimapa")
check(mb._shown == false and env.ForeverTouchDB.minimap.hide == true, "/ft minimapa hides it")
slash("minimapa")
check(mb._shown == true and env.ForeverTouchDB.minimap.hide == false, "and shows it again")
-- Combat starts in the middle of a move: the editor closes, that move goes back after combat.
slash("mover")
local b7h = handleOf(labButtons[7])
local x7, y7 = center(labButtons[7])
local t7x, t7y = touch(labButtons[7])
cursor.x, cursor.y = t7x, t7y
b7h._scripts.OnDragStart(b7h)
cursor.x, cursor.y = t7x + 80, t7y + 80
b7h._scripts.OnUpdate(b7h, 0.1)
check(env.ForeverTouchDB.buttons[7] ~= nil, "a move in progress")
inCombat = true
fire("PLAYER_REGEN_DISABLED")
movers = 0
for _, f in ipairs(frames) do if f._scripts.OnDragStart and visible(f) and f ~= env.ForeverTouchMinimapButton then movers = movers + 1 end end
check(movers == 0 and env.ForeverTouchEditor._shown == false, "editor, movers and handles hidden when combat starts")
check(calls.chat[#calls.chat]:find("combate", 1, true) ~= nil, "says the editor closed for combat")
local before = calls.protectedInCombat
slash("escala 0,8")
check(calls.protectedInCombat == before, "scale waits for the end of combat")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(near(env.ForeverTouchActions._scale, 0.8), "deferred scale applied after combat")
local x7b, y7b = center(labButtons[7])
check(env.ForeverTouchDB.buttons[7] == nil and near(x7b, x7) and near(y7b, y7), "the move combat cut short went back after combat")
-- The ring's group mover: combat starts mid-drag, then the finger lifts while still in combat.
slash("mover")
local anchorBefore = L.Copy(env.ForeverTouchDB.actions)
actionMover._scripts.OnDragStart(actionMover)
check(A._moving == true, "the ring moves with its mover")
inCombat = true
fire("PLAYER_REGEN_DISABLED")
before = calls.protectedInCombat
actionMover._scripts.OnDragStop(actionMover)
check(calls.protectedInCombat == before, "a drag stop after the combat close makes no protected call")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
actionMover._scripts.OnDragStop(actionMover)
check(A._moving == false and env.ForeverTouchDB.actions.x == anchorBefore.x and env.ForeverTouchDB.actions.y == anchorBefore.y
	and env.ForeverTouchDB.actions.point == anchorBefore.point, "the ring went back and a late drag stop saves nothing")
-- The editor needs the addon on, and follows /ft escala while open.
env.ForeverTouchDB.enabled = false
slash("mover")
check(env.ForeverTouchEditor._shown == false and calls.chat[#calls.chat]:find("/ft on", 1, true) ~= nil, "no editor while the addon is off")
env.ForeverTouchDB.enabled = true
slash("mover")
local w1 = b1h._w
slash("escala 1,6")
check(near(b1h._w / w1, 1.6 / 0.8), "/ft escala resizes the grab circles while the editor is open")
slash("escala 0,8")
slash("fijar")
check(env.ForeverTouchEditor._shown == false, "editor closed again")

-- NaN from "/ft escala nan" (tonumber accepts it) must not reach SetScale or the saved settings.
slash("escala nan")
check(env.ForeverTouchDB.scale == 0.8 and env.ForeverTouchActions._scale == 0.8, "escala nan keeps the scale")
slash("velocidad nan")
check(env.ForeverTouchDB.cameraSpeed == 2, "velocidad nan keeps the speed")
slash("escala inf")
check(env.ForeverTouchDB.scale == L.SCALE_MAX, "escala inf is clamped")
slash("escala 0,8")

-- The ring's spells: locked, unlocked for a while by holding the minimap button, by a right click on
-- it or by /ft spells, and locked again by the same, by the editor or by combat. (In a function of its
-- own, for the same limit of local variables.)
function calls.testSpells()
local mb, E, T = env.ForeverTouchMinimapButton, env.ForeverTouchEditor, Loc.esES
local function said(text) return calls.chat[#calls.chat]:find(text, 1, true) ~= nil end
local function run(script, ...) local f = mb._scripts[script]; if f then f(mb, ...) end end
local function down(button) run("OnMouseDown", button) end
local function up(button) run("OnMouseUp", button); run("OnClick", button) end
local function wait(seconds) calls.clock = calls.clock + seconds; run("OnUpdate", seconds) end
local function editorOpen() return E._shown == true end
-- The light blue marks a button shows.
local function marksOn(b)
	local list = {}
	for _, c in ipairs(b._children) do
		local color = c._kind == "texture" and (c._vertex or c._colorTexture)
		if color and color[1] == 0.25 and color[2] == 0.85 and color[3] == 1 and c._shown then list[#list + 1] = c end
	end
	return list
end
local function edges()
	local n = 0
	for _, b in ipairs(labButtons) do if #marksOn(b) > 0 then n = n + 1 end end
	return n
end
local function loose() return calls.allLocked(nil) and edges() == 12 end
local function locked() return calls.allLocked(true) and edges() == 0 end

-- A hold. (Button 12 is made square for a moment, to see its mark too.)
local art12 = labButtons[12].ftArt
labButtons[12].ftArt = nil
wait(1)
down("LeftButton"); wait(0.6)
check(locked(), "half a hold does nothing")
wait(0.5)
check(loose() and said(T.SPELLS_LOOSE), "holding the minimap button for a second unlocks the spells, with an edge on all 12 buttons and a chat line")
labButtons[12].ftArt = art12
wait(3)
up("LeftButton")
check(loose() and not editorOpen(), "holding on does not lock them again, and lifting the finger does not open the editor")
local m = marksOn(labButtons[1])
check(#m == 2 and m[1]._file == MEDIA .. "MainHighlight" and m[1]._desaturated and m[1]._layer == "OVERLAY"
	and m[1]._sublevel > 2 and m[2]._sublevel < 6 and m[2]._blend == "ADD" and m[1]._w > b1.ftArt.ring._w and m[1]._w < 1.07 * b1.ftArt.ring._w,
	"the edge is a light blue ring over the gold one and under the proc glow, clear of the next button")
check(#marksOn(labButtons[12]) == 4, "a square button gets a line on each side")
check(#marksOn(env.ForeverTouchTarget) == 0, "the target button has no spell to move and no edge")
wait(5)
down("LeftButton"); wait(1.1); up("LeftButton")
check(locked() and said(T.SPELLS_LOCKED) and not editorOpen(), "holding it again locks them")

-- A short tap still opens the editor, and only that.
wait(5)
down("LeftButton"); wait(0.3); up("LeftButton")
check(editorOpen() and locked() and mb._scripts.OnUpdate == nil, "a short tap opens the editor and leaves the spells locked")
wait(1)
down("LeftButton"); wait(0.3); up("LeftButton")
check(not editorOpen() and locked(), "and another one closes it")

-- MaliBridge's long touch: a right click, or the right button for as long as the finger stays.
wait(5)
down("RightButton"); wait(0.05); up("RightButton")
check(loose() and not editorOpen(), "a right click unlocks them, without the editor")
wait(5)
down("RightButton"); wait(3); up("RightButton")
check(locked() and not editorOpen(), "a held right button counts once")
-- A launcher that sends both for the same touch.
wait(5)
down("LeftButton"); wait(0.4); down("RightButton"); up("RightButton")
check(loose(), "a right click during a touch unlocks them")
wait(1); up("LeftButton")
check(loose() and not editorOpen(), "and the hold of that same touch does not lock them again")
wait(5)
down("LeftButton"); wait(1.1)
check(locked(), "the next hold locks them")
down("RightButton"); up("RightButton")
wait(0.2); up("LeftButton"); wait(0.1)
down("RightButton"); up("RightButton")
check(locked() and not editorOpen(), "a right click late in that touch, or right after it, does not unlock them")
wait(1)
down("RightButton"); up("RightButton")
check(loose(), "a later one is a new touch")
wait(1)
down("RightButton"); up("RightButton")
check(locked(), "and so is the next")

-- A drag along the edge moves the button and nothing else; a finger that moves after a hold does not.
wait(5)
local minimap = env.Minimap
local cx, cy = minimap:GetCenter()
local ms = minimap:GetEffectiveScale()
local function finger(dx, dy) cursor.x, cursor.y = (cx + dx) * ms, (cy + dy) * ms end
env.ForeverTouchDB.minimap.angle = 90
finger(-100, 0)
down("LeftButton"); wait(0.2); run("OnDragStart"); wait(3); run("OnDragStop"); up("LeftButton")
check(env.ForeverTouchDB.minimap.angle == 180 and locked() and not editorOpen() and mb._scripts.OnUpdate == nil,
	"a slow drag moves the minimap button, without unlocking or opening the editor")
wait(1)
down("RightButton"); up("RightButton")
check(loose(), "a right click after a drag works")
wait(5)
finger(0, -100)
down("LeftButton"); wait(1.1); run("OnDragStart"); wait(0.5); run("OnDragStop"); up("LeftButton")
check(locked() and env.ForeverTouchDB.minimap.angle == 180 and not editorOpen(), "a finger that slips after the hold does not move the button")

-- A long frame before the touch does not count as part of it, and hiding the button ends it.
wait(5)
down("LeftButton"); run("OnUpdate", 4)
check(locked(), "a slow frame right at the touch is not a hold")
up("LeftButton"); wait(1); down("LeftButton"); wait(0.1); up("LeftButton")
check(not editorOpen() and locked(), "two short taps: the editor opened and closed")
wait(1)
down("LeftButton"); wait(0.5); run("OnHide")
check(mb._scripts.OnUpdate == nil, "hiding the button drops the hold")
wait(3)
check(locked(), "and it never unlocks")

-- Combat locks them: the event comes just before the game blocks secure buttons.
slash("hechizos")
check(loose() and said(T.SPELLS_LOOSE) and env.ForeverTouchDB.lockSpells == true, "/ft hechizos unlocks them; nothing of it is saved")
local pc = calls.protectedInCombat
fire("PLAYER_REGEN_DISABLED")
inCombat = true
check(locked() and said(T.SPELLS_COMBAT) and calls.protectedInCombat == pc, "combat locks them, before the lockdown")
down("LeftButton"); wait(1.1); up("LeftButton")
check(locked() and said(T.SPELLS_NO_COMBAT) and not editorOpen(), "no unlocking in combat")
slash("spells")
check(locked() and calls.protectedInCombat == pc, "nor with /ft spells, and nothing protected is touched")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(locked(), "they stay locked after combat")
slash("spells")
inCombat = true
fire("PLAYER_REGEN_DISABLED")
check(calls.protectedInCombat == pc and edges() == 0, "if the lockdown were already on, nothing protected is called")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(locked(), "and the lock comes when combat ends")

-- Not with the editor open: opening it locks them, and a hold there only says so.
slash("spells")
slash("mover")
check(editorOpen() and locked(), "opening the editor locks them")
wait(5)
down("LeftButton"); wait(1.1); up("LeftButton")
check(locked() and editorOpen() and said(T.SPELLS_EDITOR), "no unlocking with the editor open, which stays open")
slash("fijar")

-- The setting off: always unlocked, without the edge; there is nothing to unlock for a while.
local saved = L.Copy(env.ForeverTouchDB)
env.ForeverTouchDB.lockSpells = false
slash("spells")
check(said(T.SPELLS_ALWAYS) and edges() == 0, "with the setting off /ft spells says they are already unlocked")
-- /ft reset: back to locked, in combat too (after it).
slash("reset")
check(env.ForeverTouchDB.lockSpells == true and locked(), "/ft reset locks them")
slash("spells")
slash("reset")
check(locked(), "and ends an unlock")
env.ForeverTouchDB.lockSpells = false
slash("opciones"); slash("fijar")
for _, b in ipairs(labButtons) do b._attrs.buttonlock = nil end
inCombat = true
pc = calls.protectedInCombat
slash("reset")
check(calls.protectedInCombat == pc and calls.allLocked(nil), "/ft reset in combat makes no protected call")
inCombat = false
fire("PLAYER_REGEN_ENABLED")
check(locked(), "and locks them when combat ends")
for k in pairs(env.ForeverTouchDB) do env.ForeverTouchDB[k] = nil end
for k, v in pairs(saved) do env.ForeverTouchDB[k] = v end
slash("escala 0,8")
-- The addon off: /ft off locks them, and there is no unlocking until it is on.
slash("spells")
slash("off")
check(locked(), "/ft off locks them")
slash("spells")
check(locked() and said(T.SPELLS_OFF), "no unlocking while the addon is off")
slash("on")

-- ForeverTouch neither reads nor writes the game's "Lock Action Bars".
fire("CVAR_UPDATE", "lockActionBars")
check(locked() and calls.cvarReads == 0 and not FT._ev.CVAR_UPDATE, "the game's own lock option changes nothing")
do
	local f = assert(io.open(ROOT .. "/Core.lua"))
	local src = f:read("*a"):gsub("%-%-[^\n]*", "")
	f:close()
	check(not src:find("lockActionBars", 1, true) and select(2, src:gsub("SetCVar%(", "")) == 1
		and src:find('SetCVar("SoftTargetInteract", "3")', 1, true), "and ForeverTouch never sets it")
end

-- What the two attributes do in the bundled library, run from its own secure code: a drag starts only
-- from an unlocked button (ForeverTouch's lock goes before the library's code, whatever key is held), a
-- tap on an unlocked button casts on release, and dropping a spell does not look at the lock.
do
	local f = assert(io.open(ROOT .. "/Libs/LibActionButton-1.0/LibActionButton-1.0.lua"))
	local lib = f:read("*a")
	f:close()
	local shift = false
	local function secure(body, attrs, ...)
		local self = {}
		function self:GetAttribute(k) return attrs[k] end
		function self:SetAttribute(k, v) attrs[k] = v end
		function self:RunAttribute(_, ...) return ... end
		local fn = assert(loadstring("local self, button, down, owner = ...\n" .. body))
		setfenv(fn, setmetatable({ format = string.format, IsModifiedClick = function() return shift end,
			GetActionInfo = function() return "spell", 7 end }, { __index = _G }))
		return fn(self, ...)
	end
	local drag = lib:match('button:SetAttribute%("OnDragStart", %[%[(.-)%]%]%)')
	local click = lib:match('WrapScript%(button, "OnClick", %[%[(.-)%]%], %[%[')
	local drop = lib:match('button:SetAttribute%("OnReceiveDrag", %[%[(.-)%]%]%)')
	check(drag and click and drop and not drop:find("buttonlock", 1, true), "the library's drag, click and drop code found; dropping ignores the lock")
	-- The button's drag code: ours, then the library's (the mock's one line stands for it).
	local ours, rest = labButtons[1]._attrs.OnDragStart:match("^(.-end)\n(.*)$")
	check(ours and rest == "return 'drag'" and lib:find('return self:RunAttribute("OnDragStart")', 1, true) ~= nil,
		"ForeverTouch's lock goes before the library's own drag code, which the library runs from the attribute")
	drag = ours .. "\n" .. drag
	local owner = { GetFrameRef = function() end }
	local function try()
		local attrs = L.Copy(labButtons[1]._attrs)
		attrs.type, attrs.action, attrs.action_field = "action", 1, "action"
		local kind = secure(drag, attrs)
		secure(click, attrs, "LeftButton", true, owner)
		return kind == "action", attrs.useOnKeyDown == false
	end
	local drags, onRelease = try()
	check(not drags and not onRelease, "locked: a drag takes nothing, and a tap casts as the game is set")
	shift = true
	drags = try()
	check(not drags, "locked: not even with Shift held, which changes the ring and may stay down for long")
	shift = false
	slash("spells")
	drags, onRelease = try()
	check(drags and onRelease, "unlocked: a drag takes the spell, and a tap casts when the finger lifts")
	slash("spells")
end
end
calls.testSpells()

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
coreNs.Bags.log, coreNs.Chat.log = {}, {}
slash("reset")
check(env.ForeverTouchDB.scale == 1.0 and env.ForeverTouchDB.camera == "turn" and env.ForeverTouchDB.enabled == true, "reset")
check(table.concat(coreNs.Bags.log, " ") == "Sync Refresh" and coreNs.Bags.StartArg == env.ForeverTouchDB,
	"the bags start with the saved settings and follow a reset")
slash("bolsas reset")
check(coreNs.Bags.log[3] == "Slash" and coreNs.Bags.SlashArg == "reset" and select(1, L.ParseSlash("bags")) == "bags",
	"/ft bags and /ft bolsas go to the bags")
check(coreNs.Chat.log[1] == "Refresh" and coreNs.Chat.StartArg == env.ForeverTouchDB and env.ForeverTouchDB.chat.text == L.DEFAULTS.chat.text,
	"the chat's look starts with the saved settings and follows a reset")
slash("chat off")
check(coreNs.Chat.log[#coreNs.Chat.log] == "Slash" and coreNs.Chat.SlashArg == "off", "/ft chat goes to the chat")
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
