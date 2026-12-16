-- ForeverTouch: layout math, saved settings and slash parsing.
-- No frames are created here, so tests/test_forever_touch.lua can load it outside the game.
local _, ns = ...
ns = ns or {}

local Layout = {}
ns.Layout = Layout

Layout.VERSION = 1
Layout.SCALE_MIN, Layout.SCALE_MAX = 0.6, 1.8
Layout.SPEED_MIN, Layout.SPEED_MAX = 0.2, 3.0

-- Camera keys: the arrow keys that MaliBridge's D-pad sends with "Controller as mouse and
-- keyboard" on, or the camera stick of the DroidDeck profile (extras/ForeverTouch-DroidDeck.icp).
Layout.CAMERA_KEYS = { UP = "UP", DOWN = "DOWN", LEFT = "LEFT", RIGHT = "RIGHT" }

Layout.DEFAULTS = {
	version = 1,
	enabled = true,
	scale = 1.0,
	round = true,
	camera = "turn",      -- "turn": left/right turn the character; "orbit": they only move the camera; "off"
	cameraSpeed = 1.0,
	actions = { point = "BOTTOMRIGHT", x = -40, y = 36 },
	utility = { point = "RIGHT", x = -10, y = 40 },
}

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

-- Returns a clean settings table; unknown or broken values fall back to the defaults.
function Layout.Normalize(db)
	local d = Layout.DEFAULTS
	if type(db) ~= "table" then return copy(d) end
	local out = copy(d)
	if type(db.enabled) == "boolean" then out.enabled = db.enabled end
	if type(db.round) == "boolean" then out.round = db.round end
	if type(db.scale) == "number" and db.scale == db.scale then out.scale = clamp(db.scale, Layout.SCALE_MIN, Layout.SCALE_MAX) end
	if db.camera == "turn" or db.camera == "orbit" or db.camera == "off" then out.camera = db.camera end
	if type(db.cameraSpeed) == "number" and db.cameraSpeed == db.cameraSpeed then
		out.cameraSpeed = clamp(db.cameraSpeed, Layout.SPEED_MIN, Layout.SPEED_MAX)
	end
	out.actions = validAnchor(db.actions, d.actions)
	out.utility = validAnchor(db.utility, d.utility)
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
function Layout.PageDriver(api)
	api = api or {}
	local vehicle = api.GetVehicleBarIndex and api.GetVehicleBarIndex() or 16
	local override = api.GetOverrideBarIndex and api.GetOverrideBarIndex() or 18
	local shapeshift = api.GetTempShapeshiftBarIndex and api.GetTempShapeshiftBarIndex() or 17
	return table.concat({
		("[overridebar] %d"):format(override),
		("[vehicleui][possessbar] %d"):format(vehicle),
		("[shapeshift] %d"):format(shapeshift),
		"[bonusbar:5] 11",
		"[bar:2] 2", "[bar:3] 3", "[bar:4] 4", "[bar:5] 5", "[bar:6] 6",
		"[bonusbar:1] 7", "[bonusbar:2] 8", "[bonusbar:3] 9", "[bonusbar:4] 10",
		"1",
	}, "; "), math.max(vehicle, override, shapeshift, 11)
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

-- "/ft scale 1.2" -> "scale", "1.2". Unknown commands become "help".
local COMMANDS = {
	[""] = "help", help = "help", ayuda = "help",
	on = "on", off = "off", show = "on", hide = "off",
	unlock = "unlock", lock = "lock", mover = "unlock", fijar = "lock",
	scale = "scale", escala = "scale",
	camera = "camera", camara = "camera", ["cámara"] = "camera",
	speed = "speed", velocidad = "speed",
	round = "round", redondo = "round",
	reset = "reset",
}

function Layout.ParseSlash(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	local cmd, arg = msg:match("^(%S*)%s*(.-)$")
	return COMMANDS[cmd or ""] or "help", arg or ""
end

return ns
