-- ForeverTouch: what the game refuses in combat, written down with its cause.
--
-- The game turns addon code away in two ways, and its chat line ("Interface action failed because of an
-- AddOn") shows only the first time in a session and names nothing:
--   * a protected function: ADDON_ACTION_BLOCKED or ADDON_ACTION_FORBIDDEN, with the addon and function;
--   * opening or closing a window: a plain Lua check in UIParentPanelManager.lua (853-861, first thing in
--     ShowUIPanel and HideUIPanel), which fires no event and leaves nothing in taint.log.
-- Both are kept in ForeverTouchReport, saved with the settings, and /ft report shows them. This file
-- only reads and listens: it changes nothing in the game's code.
local ADDON, ns = ...
local L = ns.Locale.For(GetLocale and GetLocale() or "enUS")

local Report = { KEEP = 5 }
ns.Report = Report

local store -- ForeverTouchReport

-- What the game reads between a press on the map button and that check, opening or closing
-- (Minimap.lua:110-112, Blizzard_WorldMap.lua:1446-1452, QuestLogOwnerMixin.lua:7-50 and 107-118). If
-- addon code wrote one of these, the game's own press counts as the addon's from there on.
local GLOBALS = { "MinimapCluster", "WorldMapFrame", "ToggleWorldMap", "ShowUIPanel", "HideUIPanel", "GetCVarBool", "C_CVar", "C_GameRules", "Enum" }
local MAP_FIELDS = { "HandleUserActionToggleSelf", "GetOpenDisplayState", "SetDisplayState", "IsMaximized", "isMaximized",
	"ShouldBeMinimized", "ShouldBeMaximized", "ShouldShowQuestLogPanel", "QuestLog", "editModeManuallyShown" }
local ZONE_FIELDS = { "OnClick" }

local function tainted()
	local found = {}
	local function look(label, t, names)
		for _, name in ipairs(t and names or {}) do
			local secure, by
			if t == _G then secure, by = issecurevariable(name) else secure, by = issecurevariable(t, name) end
			if not secure then found[#found + 1] = ("%s%s (%s)"):format(label, name, tostring(by)) end
		end
	end
	if issecurevariable then
		look("", _G, GLOBALS)
		look("WorldMapFrame.", _G.WorldMapFrame, MAP_FIELDS)
		look("ZoneTextButton.", _G.MinimapCluster and _G.MinimapCluster.ZoneTextButton, ZONE_FIELDS)
	end
	return table.concat(found, ", ")
end

-- Both ends of the call stack: what was refused is at the start and who asked for it at the end.
local function short(stack)
	if not stack or #stack <= 2000 then return stack end
	return stack:sub(1, 1000) .. "\n(...)\n" .. stack:sub(-1000)
end

local function note(what, stack)
	local list = store.blocked
	local last = list[1]
	if last and last.what == what and last.version == store.version then
		last.times, last.at = (last.times or 1) + 1, date("%Y-%m-%d %H:%M:%S")
		return
	end
	table.insert(list, 1, { what = what, at = date("%Y-%m-%d %H:%M:%S"), times = 1, version = store.version,
		combat = InCombatLockdown() and true or false, tainted = tainted(), stack = short(stack) })
	list[Report.KEEP + 1] = nil
end

-- The addon's version as the game read it when it started, which tells one test copy from another.
local function version()
	local get = C_AddOns and C_AddOns.GetAddOnMetadata
	return get and get(ADDON, "Version") or "?"
end

-- Core.lua calls this when the saved variables are loaded.
function Report.Start()
	if type(ForeverTouchReport) ~= "table" then ForeverTouchReport = {} end
	store = ForeverTouchReport
	if type(store.blocked) ~= "table" then store.blocked = {} end
	-- The map's count starts again with each version, so it speaks of the copy that is running.
	if store.version ~= version() or type(store.map) ~= "table" then store.map = {} end
	store.version = version()

	local events = CreateFrame("Frame")
	events:RegisterEvent("ADDON_ACTION_BLOCKED")
	events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
	events:SetScript("OnEvent", function(_, _, addon, what)
		if addon == ADDON then note(tostring(what), debugstack and debugstack(2)) end
	end)
	if type(DisplayInterfaceActionBlockedMessage) == "function" then
		hooksecurefunc("DisplayInterfaceActionBlockedMessage", function()
			-- The game calls this for the events above too; here only the window check counts.
			local stack = debugstack and debugstack(2) or ""
			if stack:find("UIParentPanelManager", 1, true) then note("ShowUIPanel/HideUIPanel", stack) end
		end)
	end
end

-- Counts, in combat, whether a press on the map button opened or closed the map or did nothing. The
-- press is a click on the way down and another on the way up, and the game acts on one of them.
function Report.Watch(button, say)
	local before
	button:HookScript("PreClick", function(_, _, down)
		if WorldMapFrame and (down or before == nil) then before = WorldMapFrame:IsShown() end
	end)
	button:HookScript("PostClick", function(_, _, down)
		if down or before == nil then return end
		local was, now = before, WorldMapFrame:IsShown()
		before = nil
		if not (store and InCombatLockdown()) then return end
		local result = now == was and "refused" or now and "opened" or "closed"
		store.map[result] = (store.map[result] or 0) + 1
		if result == "refused" then say(L.REPORT_MAP_REFUSED) end
	end)
end

-- /ft report
function Report.Print(say)
	if not store then return end
	say(L.REPORT_VERSION:format(store.version))
	say(L.REPORT_MAP:format(store.map.opened or 0, store.map.closed or 0, store.map.refused or 0))
	if #store.blocked == 0 then say(L.REPORT_NONE) end
	for _, b in ipairs(store.blocked) do
		say(("%s x%d %s%s [%s]"):format(b.at, b.times or 1, b.what, b.combat and L.REPORT_COMBAT or "", b.version))
	end
end

return ns
