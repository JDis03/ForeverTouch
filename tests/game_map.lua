-- The game's side of opening and closing the world map, for tests/test_forever_touch.lua: a finger's
-- press on a button, the secure click, the minimap's zone button, and the panel manager that turns
-- addon code away in combat.
--
-- By default these are small stand-ins written for the test. With WOW_SRC (the Interface/AddOns folder
-- of the game's exported interface source, not in this repository) the same presses run Blizzard's own
-- SecureTemplates.lua, UIParentPanelManager.lua, Blizzard_WorldMap.lua, QuestLogOwnerMixin.lua and the
-- zone button's OnClick from Minimap.lua.
--
-- Whose code runs is read from the call stack: with an addon function anywhere in it, the game's
-- issecure() is false. A field that addon code wrote on the map or the zone button also makes whoever
-- reads it insecure until the press ends, as in the game.
local Game = {}

function Game.new(options)
	local env, combat = options.env, options.combat
	local prefix = "@" .. options.root .. "/"
	local game = { opened = 0, closed = 0, refused = 0, zoneClicks = {}, cvars = { ActionButtonUseKeyDown = true, miniWorldMap = false } }
	local spoiled -- the tainted field this press has read, if any

	-- The game starts a script or event of its own here, so what called it does not count.
	local function fresh(fn, ...) return (fn(...)) end
	local function fromAddon()
		local level = 2
		while true do
			local info = debug.getinfo(level, "Sf")
			if not info or info.func == fresh then return false end
			if info.source:sub(1, #prefix) == prefix then return true end
			level = level + 1
		end
	end
	local function issecure() return not fromAddon() and not spoiled end

	-- A Blizzard object that remembers which of its fields addon code wrote.
	game.tainted = {}
	local function blizzard(name, fields)
		return setmetatable({}, {
			__index = function(_, key)
				if game.tainted[name .. "." .. tostring(key)] and not fromAddon() then spoiled = name .. "." .. tostring(key) end
				return fields[key]
			end,
			__newindex = function(_, key, value)
				game.tainted[name .. "." .. tostring(key)] = not issecure() or nil
				fields[key] = value
			end,
		})
	end

	local shown, attributes = false, {}
	local fields = { minimizedWidth = 702, minimizedHeight = 534, questLogWidth = 333 }
	function fields.IsShown() return shown end
	function fields.Show() if not shown then shown = true; game.opened = game.opened + 1 end end
	function fields.Hide()
		if not shown then return end
		shown = false
		game.closed = game.closed + 1
		env.UpdateMicroButtons() -- WorldMapMixin:OnHide; the addon hooks it
	end
	function fields.GetName() return "WorldMapFrame" end
	function fields.GetAttribute(_, key) return attributes[key] end
	function fields.SetAttributeNoHandler(_, key, value) attributes[key] = value end
	function fields.GetScale() return 1 end
	function fields.GetWidth() return 702 end
	function fields.GetHeight() return 534 end
	for _, name in ipairs({ "SetSize", "SetWidth", "ClearAllPoints", "SetPoint", "Raise" }) do fields[name] = function() end end
	local map = blizzard("WorldMapFrame", fields)
	game.map = map

	local zone, backpack = env.MinimapCluster.ZoneTextButton, env.MainMenuBarBackpackButton
	for _, b in ipairs({ zone, backpack }) do
		rawset(b, "HasAccessConstraints", function() return false end)
		rawset(b, "HasAnyForbiddenAspects", function() return false end)
	end
	rawset(backpack, "Click", function() if issecure() then game.bagClicks = (game.bagClicks or 0) + 1 end end)

	-- An attribute as a secure frame looks it up: "shift-type1", "*type1", "type*" and so on.
	local function attribute(frame, a, name, b)
		local attrs = frame._attrs
		if name == nil then return attrs[a] end
		for _, key in ipairs({ a .. name .. b, "*" .. name .. b, a .. name .. "*", "*" .. name .. "*", name }) do
			if attrs[key] ~= nil then return attrs[key] end
		end
	end

	local secureOnClick, toggleMap, zoneOnClick
	if options.src then
		-- Blizzard's files, in a global table of their own where whatever they need and the test does
		-- not care about is an object that answers nil to every call.
		local function idle()
			return setmetatable({}, { __call = function() end, __index = function(t, k) local v = idle(); rawset(t, k, v); return v end })
		end
		local G = setmetatable({}, { __index = function(t, k)
			local v = _G[k]
			if v == nil then v = idle(); rawset(t, k, v) end
			return v
		end })
		G._G = G
		for _, key in ipairs({ "QuestLog", "BorderFrame", "BlackoutFrame", "SidePanelToggle", "NavBar", "TitleCanvasSpacerFrame", "OnFrameSizeChanged", "GetParent" }) do
			fields[key] = idle()
		end
		fields.GetParent = function() return { GetSize = function() return 1663, 768 end } end
		fields.QuestLog.IsShown = function() return false end
		local function copy(...)
			local out = {}
			for i = 1, select("#", ...) do for k, v in pairs((select(i, ...)) or {}) do out[k] = v end end
			return out
		end
		G.CopyTable, G.CreateFromMixins = copy, copy
		G.MapCanvasMixin = {}
		G.strsplit = function(_, s) return s end
		G.GetFrameMetatable = function() return { __index = { GetAttribute = attribute, GetParent = function() end } } end
		for _, name in ipairs({ "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown", "SpellCanTargetItem", "SpellCanTargetItemID", "UnitIsDead", "UnitCanAttack", "UnitHasVehicleUI" }) do
			G[name] = function() return false end
		end
		G.gsub = string.gsub
		G.UnitExists = function(unit) return unit == "player" end
		G.UnitCanAssist = function(a, b) return a == "player" and b == "player" end
		G.GetCVarBool = function(name) return game.cvars[name] or false end
		G.InCombatLockdown, G.issecure = combat, issecure
		G.DisplayInterfaceActionBlockedMessage = function() env.DisplayInterfaceActionBlockedMessage() end
		G.securecall = function(fn, ...) return (type(fn) == "string" and G[fn] or fn)(...) end
		G.GetUIPanelLayoutAttribute = function() return 16 end
		G.UIParent = { GetRight = function() return 1663 end, GetTop = function() return 768 end, Show = function() end, Hide = function() end }
		G.CreateFrame = function()
			local values, onChanged = {}, nil
			local frame = { SetForbidden = function() end, GetAttribute = function(_, k) return values[k] end }
			function frame:SetScript(_, fn) onChanged = fn end
			function frame:SetAttribute(k, v) values[k] = v; fresh(onChanged, self, k, v) end
			return frame
		end
		G.WorldMapFrame = map
		local function run(file)
			setfenv(assert(loadfile(options.src .. "/" .. file)), G)("Blizzard", {})
		end
		run("Blizzard_FrameXML/SecureTemplates.lua")
		run("Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua")
		run("Blizzard_WorldMap/QuestLogOwnerMixin.lua")
		run("Blizzard_WorldMap/Blizzard_WorldMap.lua")
		for _, mixin in ipairs({ G.QuestLogOwnerMixin, G.WorldMapMixin }) do
			for k, v in pairs(mixin) do fields[k] = v end
		end
		G.UIPanelWindows.WorldMapFrame = { area = "left", pushable = 0, xoffset = 0, yoffset = 0, whileDead = 1, minYOffset = 0, maximizePoint = "TOP", allowOtherPanels = 1 }
		-- Only this function of the file is needed.
		local f = assert(io.open(options.src .. "/Blizzard_Minimap/Mainline/Minimap.lua"))
		local text = f:read("*a")
		f:close()
		G.MinimapZoneTextButtonMixin = {}
		setfenv(assert(loadstring(assert(text:match("(function MinimapZoneTextButtonMixin:OnClick%(%).-\nend)")), "=Minimap.lua")), G)()
		secureOnClick, toggleMap, zoneOnClick = G.SecureActionButton_OnClick, G.ToggleWorldMap, G.MinimapZoneTextButtonMixin.OnClick
	else
		-- UIParentPanelManager.lua, ShowUIPanel and HideUIPanel: nothing from addon code in combat.
		-- Named as its file is, because the addon looks for that name in the call stack.
		local allowed = assert(loadstring([[
			local combat, issecure, env = ...
			return function()
				if not combat() or issecure() then return true end
				env.DisplayInterfaceActionBlockedMessage()
				return false
			end]], "=UIParentPanelManager.lua"))(combat, issecure, env)
		-- Opening reads only settings; closing reads whether the map is maximized (QuestLogOwnerMixin.lua).
		function toggleMap()
			if not map:IsShown() then
				map.wasShowingQuestLog = nil
				if not allowed() then return end
				map:Show()
				map.isMaximized = not game.cvars.miniWorldMap
			else
				local closes = map.isMaximized or game.cvars.miniWorldMap
				if closes and allowed() then map:Hide() end
			end
		end
		zoneOnClick = function() toggleMap() end
		-- SecureTemplates.lua: once per press, on the way down or up as ActionButtonUseKeyDown says;
		-- "helpbutton" gives the press another button's name when the unit is a friend.
		secureOnClick = function(self, button, down)
			if (down and true or false) ~= game.cvars.ActionButtonUseKeyDown then return end
			local SUFFIX = { LeftButton = "1", RightButton = "2" }
			if attribute(self, "", "unit", SUFFIX[button]) == "player" then
				button = attribute(self, "", "helpbutton", SUFFIX[button]) or button
			end
			if attribute(self, "", "type", SUFFIX[button]) ~= "click" then return end
			attribute(self, "", "clickbutton", SUFFIX[button]):Click(button)
		end
	end

	-- The zone button asks for no other clicks than the left one, and the source does not say whether
	-- Click() passes the others on. Here it does not, so the test holds either way.
	rawset(zone, "Click", function(self, button)
		game.zoneClicks[#game.zoneClicks + 1] = button
		if button == "LeftButton" then zoneOnClick(self, button, false) end
	end)

	env.INTERFACE_ACTION_BLOCKED = "Interface action failed because of an AddOn"
	env.DisplayInterfaceActionBlockedMessage = function() game.refused = game.refused + 1 end
	env.WorldMapFrame, env.ToggleWorldMap = map, toggleMap

	-- One press of a finger: down and up, each a click of its own for a button that asks for both.
	function game.press(button, which)
		which = which or "LeftButton"
		for _, down in ipairs({ true, false }) do
			local scripts = button._scripts
			for _, name in ipairs({ "PreClick", "OnClick", "PostClick" }) do
				spoiled = nil
				local script = scripts[name] or (name == "OnClick" and secureOnClick)
				if script then fresh(script, button, which, down) end
			end
		end
		spoiled = nil
	end
	return game
end

return Game
