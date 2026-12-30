-- ForeverTouch: layout math, saved settings and slash parsing.
-- No frames are created here, so tests/test_forever_touch.lua can load it outside the game.
local _, ns = ...
ns = ns or {}

local Layout = {}
ns.Layout = Layout

Layout.VERSION = 2
Layout.SCALE_MIN, Layout.SCALE_MAX = 0.6, 1.8
Layout.SPEED_MIN, Layout.SPEED_MAX = 0.2, 3.0

-- Camera keys: the arrow keys that MaliBridge's D-pad sends with "Controller as mouse and
-- keyboard" on, or the camera stick of the DroidDeck profile (extras/ForeverTouch-DroidDeck.icp).
Layout.CAMERA_KEYS = { UP = "UP", DOWN = "DOWN", LEFT = "LEFT", RIGHT = "RIGHT" }

-- Default places (UIParent units). The ring sits 285 from the right edge, clear of the quest
-- tracker and of the bag slots' old place; the utility row sits on top of the ring ("auto") so
-- it stays clear at any scale; the menu and bags toolbar (its handle, which is the experience
-- bar while the character levels; the row opens right above it) sits at the bottom edge, a
-- little left of the centre so the open row stays clear of the ring.
Layout.DEFAULTS = {
	version = 2,
	enabled = true,
	scale = 1.0,
	round = true,
	camera = "turn",      -- "turn": left/right turn the character; "orbit": they only move the camera; "off"
	cameraSpeed = 1.0,
	actions = { point = "BOTTOMRIGHT", x = -285, y = 60 },
	utility = "auto",     -- "auto": on top of the ring; an anchor table once the player moves it
	toolbar = { point = "BOTTOM", x = -120, y = 4 },
	buttons = {},         -- ring buttons the player moved: slot (1-12) or "target" -> { x, y } from the main button
	utilityButtons = {},  -- bags, map, menu moved one by one: key -> { x, y } from its place in the row
	minimap = { angle = 200, hide = false }, -- the round button on the minimap's edge (degrees, 0 = right)
	tooltips = "nocombat", -- a button's tooltip: "off", "nocombat" (out of combat only) or "always"
	lockSpells = true,    -- the ring's spells cannot be dragged off their buttons
}

-- The utility row's buttons, left to right, as keys of utilityButtons.
Layout.UTILITY_ORDER = { "bags", "map", "menu" }
Layout.UTILITY_KEYS = { bags = 1, map = 2, menu = 3 }

-- Version 1 defaults: saved settings still holding them were never moved by the player, so they
-- move to the new defaults instead of needing /ft reset.
local V1_ACTIONS = { point = "BOTTOMRIGHT", x = -40, y = 36 }
local V1_UTILITY = { point = "RIGHT", x = -10, y = 40 }

local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in pairs(value) do out[k] = copy(v) end
	return out
end
Layout.Copy = copy

local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end
Layout.Clamp = clamp

-- "1,5" or "1.5" -> 1.5. Returns nil for text that is not a number and for NaN ("nan"), which
-- tonumber accepts and which would pass clamp() and break SetScale.
function Layout.ParseNumber(text)
	local v = tonumber((tostring(text or ""):gsub(",", ".")))
	if v == nil or v ~= v then return nil end
	return v
end

local VALID_POINTS = {
	TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
	RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function validAnchor(a, default)
	if type(a) ~= "table" or not VALID_POINTS[a.point] or type(a.x) ~= "number" or type(a.y) ~= "number"
		or a.x ~= a.x or a.y ~= a.y then
		return copy(default)
	end
	return { point = a.point, x = clamp(a.x, -4000, 4000), y = clamp(a.y, -4000, 4000) }
end
Layout.ValidAnchor = validAnchor

local function sameAnchor(a, b)
	return type(a) == "table" and a.point == b.point and a.x == b.x and a.y == b.y
end

-- The places of buttons the player moved, without unknown buttons or broken values.
local function offsets(saved, known)
	local out = {}
	for key, v in pairs(type(saved) == "table" and saved or {}) do
		if known(key) and type(v) == "table" and type(v.x) == "number" and type(v.y) == "number"
			and v.x == v.x and v.y == v.y then
			out[key] = { x = clamp(v.x, -2000, 2000), y = clamp(v.y, -2000, 2000) }
		end
	end
	return out
end

-- Returns a clean settings table; unknown or broken values fall back to the defaults.
function Layout.Normalize(db)
	local d = Layout.DEFAULTS
	if type(db) ~= "table" then return copy(d) end
	local out = copy(d)
	local old = db.version ~= d.version
	if type(db.enabled) == "boolean" then out.enabled = db.enabled end
	if type(db.round) == "boolean" then out.round = db.round end
	if type(db.scale) == "number" and db.scale == db.scale then out.scale = clamp(db.scale, Layout.SCALE_MIN, Layout.SCALE_MAX) end
	if db.camera == "turn" or db.camera == "orbit" or db.camera == "off" then out.camera = db.camera end
	if db.tooltips == "off" or db.tooltips == "nocombat" or db.tooltips == "always" then out.tooltips = db.tooltips end
	if type(db.lockSpells) == "boolean" then out.lockSpells = db.lockSpells end
	if type(db.cameraSpeed) == "number" and db.cameraSpeed == db.cameraSpeed then
		out.cameraSpeed = clamp(db.cameraSpeed, Layout.SPEED_MIN, Layout.SPEED_MAX)
	end
	out.actions = validAnchor(db.actions, d.actions)
	if old and sameAnchor(db.actions, V1_ACTIONS) then out.actions = copy(d.actions) end
	if type(db.utility) == "table" and not (old and sameAnchor(db.utility, V1_UTILITY)) then
		out.utility = validAnchor(db.utility, nil) or "auto"
	end
	out.toolbar = validAnchor(db.toolbar, d.toolbar)
	if ns.Bags then out.bags = ns.Bags.Normalize(db.bags) end -- Bags.lua adds its own defaults
	if ns.Chat then out.chat = ns.Chat.Normalize(db.chat) end -- and so does Chat.lua
	if ns.Extra then -- and Extra.lua too
		out.extra = ns.Extra.Normalize(db.extra)
		out.extraButtons = offsets(db.extraButtons, ns.Extra.KnownKey)
	end
	if type(db.minimap) == "table" then
		local a = db.minimap.angle
		if type(a) == "number" and a == a and a > -1e6 and a < 1e6 then out.minimap.angle = a % 360 end
		if type(db.minimap.hide) == "boolean" then out.minimap.hide = db.minimap.hide end
	end
	out.buttons = offsets(db.buttons, function(key)
		return key == "target" or (type(key) == "number" and key >= 1 and key <= 12 and key % 1 == 0)
	end)
	out.utilityButtons = offsets(db.utilityButtons, function(key) return Layout.UTILITY_KEYS[key] end)
	return out
end

-- Action arc: slot 1 is the big main button in the corner; slots 2-6 sit on an inner
-- ring and 7-12 on an outer ring, from the left (180 degrees) up to the top (90 degrees).
-- Offsets are from the main button centre; x grows to the right and y grows upwards.
-- Sizes are UI units (768 = screen height); 88 is about 9 mm on a 6.8" phone.
Layout.MAIN_SIZE = 88
Layout.SMALL_SIZE = 58
Layout.INNER_RADIUS = 160
Layout.OUTER_RADIUS = 222
Layout.TARGET_RADIUS = 284
Layout.TARGET_ANGLE = 135

local function ring(count, radius, first)
	local list = {}
	for i = 0, count - 1 do
		local angle = math.rad(180 - 90 * i / (count - 1))
		list[#list + 1] = { slot = first + i, x = radius * math.cos(angle), y = radius * math.sin(angle) }
	end
	return list
end

function Layout.Arc()
	local list = { { slot = 1, x = 0, y = 0, size = Layout.MAIN_SIZE } }
	for _, p in ipairs(ring(5, Layout.INNER_RADIUS, 2)) do p.size = Layout.SMALL_SIZE; list[#list + 1] = p end
	for _, p in ipairs(ring(6, Layout.OUTER_RADIUS, 7)) do p.size = Layout.SMALL_SIZE; list[#list + 1] = p end
	return list
end

-- The target button sits on a third ring, diagonally above the arc.
function Layout.TargetOffset()
	local angle = math.rad(Layout.TARGET_ANGLE)
	return Layout.TARGET_RADIUS * math.cos(angle), Layout.TARGET_RADIUS * math.sin(angle)
end

-- Where a ring button sits, from the main button centre: the place the player gave it in the
-- editor (buttons[key]) or its place on the arc. key is a slot (1-12) or "target".
function Layout.ButtonOffset(buttons, key)
	local saved = type(buttons) == "table" and buttons[key]
	if saved then return saved.x, saved.y end
	if key == "target" then return Layout.TargetOffset() end
	for _, p in ipairs(Layout.Arc()) do
		if p.slot == key then return p.x, p.y end
	end
	return 0, 0
end

-- The editor: positions snap to this grid when a drag ends, and the area a finger can grab is
-- larger than the button it moves (ConsolePort snaps its moved frames to a grid too).
Layout.EDIT_SNAP = 8
Layout.EDIT_GRAB = 1.4
-- Editor window: a title, the tabs, the tab's rows and the bottom buttons.
-- Every control is at least 36 units tall and 44 wide, for a finger.
Layout.EDITOR_W = 460
Layout.EDITOR_BUTTON_W = 108
Layout.EDITOR_TAB_W = 74   -- six tabs side by side
Layout.EDITOR_ROW_H = 48
Layout.EDITOR_TOP = 108    -- title, tabs and the line under them
Layout.EDITOR_TAB_Y = 52   -- tabs: from the top of the window
Layout.EDITOR_TAB_H = 44
Layout.EDITOR_BOTTOM = 60  -- bottom buttons
Layout.EDITOR_STEP_W = 48  -- the - and + (or < and >) buttons
function Layout.EditorHeight(rows)
	return Layout.EDITOR_TOP + (rows or 0) * Layout.EDITOR_ROW_H + Layout.EDITOR_BOTTOM
end
Layout.EDITOR_H = Layout.EditorHeight(0)
-- Tooltips: shown for this many seconds after a touch, beside the button's group with this gap.
Layout.TIP_TIME, Layout.TIP_GAP = 3, 8
Layout.TIP_MODES = { "off", "nocombat", "always" }
-- Steps for the - and + buttons of the Opciones tab.
Layout.SCALE_STEP, Layout.SPEED_STEP = 0.1, 0.1
-- One step from the current value within [lo, hi], kept to two decimals so repeated taps do not
-- drift (1.25 and + gives 1.35, as /ft escala 1.25 left it).
function Layout.StepValue(v, delta, step, lo, hi)
	return Layout.Clamp(tonumber(("%.2f"):format(v + delta * step)), lo, hi)
end
-- A value with one decimal, or two when it has them (1.2, 1.25).
function Layout.ShortNumber(v)
	local s = ("%.2f"):format(v)
	if s:sub(-1) == "0" then s = s:sub(1, -2) end
	return s
end
-- The next item of a list after current (dir 1) or before it (dir -1), wrapping around.
function Layout.Cycle(list, current, dir)
	local n = #list
	for i, v in ipairs(list) do
		if v == current then return list[(i - 1 + dir) % n + 1] end
	end
	return list[1]
end
Layout.EDIT_TAB_H = 28 -- the tab that moves the whole utility row, outside its buttons' grab circles

-- The minimap button: its size (easy to tap, a little bigger than Blizzard's 31 px minimap
-- buttons), and where its centre sits for an angle on a minimap of the given width.
Layout.MINIMAP_BUTTON_SIZE = 36
Layout.MINIMAP_BUTTON_GAP = 6
-- Holding it this many seconds unlocks or locks the ring's spells; a click later than TOUCH_END after
-- the finger lifted belongs to another touch.
Layout.HOLD_TIME, Layout.TOUCH_END = 1, 0.3
function Layout.MinimapButtonOffset(angle, minimapWidth)
	local r = minimapWidth / 2 + Layout.MINIMAP_BUTTON_GAP
	local a = math.rad(angle)
	return r * math.cos(a), r * math.sin(a)
end

-- The angle (degrees, 0-360) of a point from the minimap's centre.
function Layout.AngleFrom(dx, dy)
	return math.deg(math.atan2(dy, dx)) % 360
end

function Layout.Snap(v, step)
	step = step or Layout.EDIT_SNAP
	return math.floor(v / step + 0.5) * step
end

-- Bounding box of the arc (left, bottom, right, top) relative to the main button centre.
function Layout.ArcBounds()
	local l, b, r, t = 0, 0, 0, 0
	local function add(x, y, size)
		local h = size / 2
		l, b, r, t = math.min(l, x - h), math.min(b, y - h), math.max(r, x + h), math.max(t, y + h)
	end
	for _, p in ipairs(Layout.Arc()) do add(p.x, p.y, p.size) end
	local tx, ty = Layout.TargetOffset()
	add(tx, ty, Layout.SMALL_SIZE)
	return l, b, r, t
end

-- The utility row (bags, map, game menu) on top of the ring: its bottom-right corner sits this far
-- above the ring frame's top-right corner, in the ring's own scale.
Layout.UTILITY_SIZE, Layout.UTILITY_GAP = 44, 8

function Layout.UtilitySize()
	local n = 3
	return n * Layout.UTILITY_SIZE + (n - 1) * Layout.UTILITY_GAP, Layout.UTILITY_SIZE
end

-- Toolbar row: left x of each button and the row size, for buttons of the given widths and
-- heights (already scaled), with pad around the row and gap between buttons.
Layout.TOOLBAR_PAD, Layout.TOOLBAR_GAP, Layout.TOOLBAR_BAG_SIZE = 4, 2, 36
Layout.TOOLBAR_CLOSE_DELAY = 1.0 -- seconds the cursor (last touch) is away before it hides
-- The only part that takes taps while the row is hidden: the handle at the bottom, so taps on
-- the rest of the screen still reach the world (click-to-move, targeting, looting). While the
-- character gains experience the handle is the experience bar, as wide as ConsolePort's (its
-- watch bar is 900 wide and the bar inside it 80 %); at the level cap it is a short gold mark.
Layout.TOOLBAR_HANDLE_W, Layout.TOOLBAR_HANDLE_H = 120, 24
Layout.XP_BAR_W, Layout.XP_BAR_H = 720, 10

-- Experience text, as ConsolePort writes it (XP: current / needed, and the rested part as a
-- percentage of the level when there is one). fmt formats the numbers (thousands separators);
-- label is the client's own word for experience (Blizzard's global XP), "XP" if missing.
function Layout.XPText(cur, max, rested, fmt, label)
	fmt = fmt or tostring
	local text = ("%s: %s / %s"):format(label or "XP", fmt(cur), fmt(max))
	local pct = (max and max > 0) and math.ceil((rested or 0) * 100 / max) or 0
	if pct > 0 then text = text .. (" (+%d%%)"):format(pct) end
	return text
end

-- The open row sits centred right above the experience bar, as ConsolePort puts its menu over
-- its notch (ConsolePort_Bar/View/Toolbar/Toolbar.lua:791-797). When the ring reaches it, the row
-- gets smaller first (RowFit); only if that is not enough it slides left, just enough to keep this
-- gap from the ring, and no further left than the screen edge. Returns the x offset (0 or negative)
-- for a row of width w centred on cx, with the ring's left edge at ringLeft (all in the same units).
Layout.TOOLBAR_RING_GAP = 8
function Layout.RowShift(cx, w, ringLeft)
	local right = cx + w / 2
	local limit = ringLeft - Layout.TOOLBAR_RING_GAP
	if right <= limit then return 0 end
	return math.min(0, math.max(limit - right, w / 2 - cx))
end

-- The scale and x offset of the open row: w x h, centred on cx, its bottom at y. boxes are the ring's
-- buttons as { left, bottom, right, top }; those left of cx are ones the player moved away, and the
-- row may cover them. A bigger game or ring scale leaves less room, and most often the row only
-- touches the lowest buttons from below, so a slightly smaller row clears them and stays centred.
Layout.ROW_MIN_SCALE, Layout.ROW_TOP_GAP = 0.75, 2
function Layout.RowFit(cx, y, w, h, boxes)
	local function nearest(k)
		local left
		for _, box in ipairs(boxes) do
			if box[1] > cx and box[1] < cx + w * k / 2 + Layout.TOOLBAR_RING_GAP
				and box[2] < y + h * k + Layout.ROW_TOP_GAP and box[4] > y then
				left = math.min(left or box[1], box[1])
			end
		end
		return left
	end
	for percent = 100, Layout.ROW_MIN_SCALE * 100, -1 do
		if not nearest(percent / 100) then return percent / 100, 0 end
	end
	-- Smaller does not clear them: full size, slid left.
	return 1, Layout.RowShift(cx, w, nearest(1))
end

function Layout.Row(widths, heights)
	local pad, gap = Layout.TOOLBAR_PAD, Layout.TOOLBAR_GAP
	local xs, x, h = {}, pad, 0
	for i, w in ipairs(widths) do
		xs[i] = x
		x = x + w + gap
		h = math.max(h, heights[i] or 0)
	end
	if #widths > 0 then x = x - gap end
	return xs, x + pad, h + 2 * pad
end

-- Turns a frame rectangle (left, bottom, width, height in UIParent units) into an
-- anchor on the nearest screen corner, so the position survives resolution changes.
function Layout.AnchorFromRect(l, b, w, h, W, H)
	local vertical = (b + h / 2 > H / 2) and "TOP" or "BOTTOM"
	local horizontal = (l + w / 2 > W / 2) and "RIGHT" or "LEFT"
	local x = horizontal == "LEFT" and l or (l + w - W)
	local y = vertical == "BOTTOM" and b or (b + h - H)
	return { point = vertical .. horizontal, x = x, y = y }
end

-- Paging like the default main bar: possess/vehicle/override bars, druid forms, rogue
-- stealth and the bar 2-6 page switches. Indexes come from the client when it has them.
-- held: the page to show while Shift, Alt or both are down ({ shift, alt, both }, 0 for no change), as
-- ConsolePort swaps its buttons' content with its modifiers. A held key comes before forms, stealth and
-- page switches, and after a vehicle's or a special bar, whose buttons are the only ones that work there.
-- The game looks at the keys again each time one changes, in combat too, and nothing is remembered: with
-- the key up, whatever page the rest of the list gives is back.
function Layout.PageDriver(api, held)
	api, held = api or {}, held or {}
	local vehicle = api.GetVehicleBarIndex and api.GetVehicleBarIndex() or 16
	local override = api.GetOverrideBarIndex and api.GetOverrideBarIndex() or 18
	local shapeshift = api.GetTempShapeshiftBarIndex and api.GetTempShapeshiftBarIndex() or 17
	local parts = {
		("[overridebar] %d"):format(override),
		("[vehicleui][possessbar] %d"):format(vehicle),
		("[shapeshift] %d"):format(shapeshift),
		"[bonusbar:5] 11",
	}
	local function add(condition, page) parts[#parts + 1] = ("[%s] %d"):format(condition, page) end
	local rest = { { "bar:2", 2 }, { "bar:3", 3 }, { "bar:4", 4 }, { "bar:5", 5 }, { "bar:6", 6 },
		{ "bonusbar:1", 7 }, { "bonusbar:2", 8 }, { "bonusbar:3", 9 }, { "bonusbar:4", 10 } }
	local shift, alt, both = held.shift or 0, held.alt or 0, held.both or 0
	local two = "mod:shift,mod:alt"
	if both > 0 then
		add(two, both)
	elseif shift > 0 or alt > 0 then
		-- Both together change nothing, so they must not count as one of them.
		for _, r in ipairs(rest) do add(two .. "," .. r[1], r[2]) end
		add(two, 1)
	end
	if shift > 0 then add("mod:shift", shift) end
	if alt > 0 then add("mod:alt", alt) end
	for _, r in ipairs(rest) do add(r[1], r[2]) end
	parts[#parts + 1] = "1"
	return table.concat(parts, "; "), math.max(vehicle, override, shapeshift, 11)
end

function Layout.ActionFor(page, slot)
	return (page - 1) * 12 + slot
end

-- Override bindings for the camera keys in each mode: key -> binding command.
function Layout.CameraBindings(mode)
	local k = Layout.CAMERA_KEYS
	if mode == "turn" then
		return { [k.LEFT] = "TURNLEFT", [k.RIGHT] = "TURNRIGHT",
			[k.UP] = "FOREVERTOUCH_CAMERA_UP", [k.DOWN] = "FOREVERTOUCH_CAMERA_DOWN" }
	elseif mode == "orbit" then
		return { [k.LEFT] = "FOREVERTOUCH_CAMERA_LEFT", [k.RIGHT] = "FOREVERTOUCH_CAMERA_RIGHT",
			[k.UP] = "FOREVERTOUCH_CAMERA_UP", [k.DOWN] = "FOREVERTOUCH_CAMERA_DOWN" }
	end
	return {}
end

-- The key of the hand button in Nexus's "WoW touch" controls: it talks, loots and uses what is near.
Layout.INTERACT_KEY = "F"

-- Whether the hand may take the key, given the command the player's own bindings give it: yes unless
-- the player put an ability, macro or addon button there (the game's own use of F, assisting the target, gives way).
function Layout.InteractTakes(command)
	if type(command) ~= "string" then return true end
	for _, kind in ipairs({ "ACTIONBUTTON", "MULTIACTIONBAR", "SPELL ", "MACRO ", "ITEM ", "CLICK " }) do
		if command:sub(1, #kind) == kind then return false end
	end
	return true
end

-- A key ForeverTouch uses has to do the same while Shift or Alt is down, since a button on the screen can
-- keep one down for long. The game does that by itself, except where the key together with Shift or Alt
-- has a binding of its own: WoW's usual one for Shift with the up or down arrow or the wheel switches the
-- action bar's page, which would leave the ring on another page after the key is up. Returns the bindings
-- that put it right: plain is what ForeverTouch binds now (key -> command) and own(key) the player's
-- binding of a key. An ability, macro or addon button the player put on one stays.
function Layout.HeldBindings(held, plain, own)
	local out = {}
	held = held or {}
	local function add(prefix)
		for key, command in pairs(plain) do
			local mine = own(prefix .. key) or ""
			if mine ~= "" and Layout.InteractTakes(mine) then out[prefix .. key] = command end
		end
		for _, key in ipairs({ "UP", "DOWN", "MOUSEWHEELUP", "MOUSEWHEELDOWN" }) do
			local command = own(key) or ""
			if not plain[key] and command ~= "" and (own(prefix .. key) or ""):find("ACTIONPAGE", 1, true) then
				out[prefix .. key] = command
			end
		end
	end
	local shift, alt, both = (held.shift or 0) > 0, (held.alt or 0) > 0, (held.both or 0) > 0
	if shift or both then add("SHIFT-") end
	if alt or both then add("ALT-") end
	if shift or alt or both then add("ALT-SHIFT-") end
	return out
end

-- "/ft scale 1.2" -> "scale", "1.2". Unknown commands become "help".
local COMMANDS = {
	[""] = "help", help = "help", ayuda = "help",
	on = "on", off = "off", show = "on", hide = "off",
	unlock = "unlock", lock = "lock", mover = "unlock", fijar = "lock", editar = "unlock", edit = "unlock",
	scale = "scale", escala = "scale",
	camera = "camera", camara = "camera", ["cámara"] = "camera",
	speed = "speed", velocidad = "speed",
	round = "round", redondo = "round",
	effects = "effects", efectos = "effects",
	minimap = "minimap", minimapa = "minimap",
	options = "options", opciones = "options",
	spells = "spells", hechizos = "spells", poderes = "spells",
	bags = "bags", bolsas = "bags",
	chat = "chat",
	extra = "extra", botones = "extra", mas = "extra", ["más"] = "extra",
	report = "report", informe = "report",
	reset = "reset",
}

function Layout.ParseSlash(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	local cmd, arg = msg:match("^(%S*)%s*(.-)$")
	return COMMANDS[cmd or ""] or "help", arg or ""
end

return ns
