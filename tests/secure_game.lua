-- The game's restricted code, for tests/test_extra.lua: what an addon may do in combat only by handing
-- the game snippets of Lua (SecureHandler templates, WrapScript, state drivers), and the two ways a
-- finger's press reaches a spell button.
--
-- By default these are small stand-ins written for the test, as strict as the game: no "function" and no
-- tables in a snippet, only the functions the restricted environment has, and in combat no handle to a
-- frame that is not protected. With WOW_SRC (the Interface/AddOns folder of the game's exported interface
-- source, not in this repository) the same tests run on Blizzard's own Blizzard_RestrictedAddOnEnvironment.
--
-- The spell buttons run the bundled LibActionButton's own secure code, cut out of its file.
local Secure = {}

-- mock: what the MOCK part of tests/test_forever_touch.lua returns.
function Secure.new(mock, root, src)
	local env, impl, KINDS = mock.env, mock.impl, mock.KINDS
	local S = { combat = false, depth = 0, errors = {}, slots = {}, cast = {}, picked = {}, mod = {}, state = {},
		cvars = { ActionButtonUseKeyDown = true }, drivers = {} }
	local function fail(text) S.errors[#S.errors + 1] = tostring(text) end

	-- The game runs the snippet: its own calls on protected frames are allowed in combat.
	local function secure(fn, ...)
		S.depth = S.depth + 1
		mock.combat(false)
		local out = { pcall(fn, ...) }
		S.depth = S.depth - 1
		if S.depth == 0 then mock.combat(S.combat) end
		if not out[1] then fail(out[2]) return end
		return unpack(out, 2, table.maxn(out))
	end
	-- A frame's script: the addon's own code in it is not the game's, whoever set it off.
	local function script(h, ...)
		if not h then return end
		local depth = S.depth
		S.depth = 0
		mock.combat(S.combat)
		h(...)
		S.depth = depth
		if depth > 0 then mock.combat(false) end
	end
	function S.setCombat(on)
		S.combat = on
		mock.combat(on)
	end

	-- Widgets: scripts that run with attributes and with showing and hiding, as in the game.
	for _, name in ipairs({ "SetClampRectInsets", "IsVisible", "HasScript", "HasAccessConstraints", "HasAnyForbiddenAspects",
		"SetForbidden", "GetName", "GetPoint" }) do KINDS.frame[#KINDS.frame + 1] = name end
	local function explicit(f) return f._protected == true end
	local function protected(f)
		if f._protected then return true end
		for _, c in ipairs(f._children) do if protected(c) then return true end end
		return false
	end
	function impl:IsProtected()
		local f = rawget(self, 1) or self -- Blizzard's frame handles ask through a copy that holds the frame
		return protected(f), explicit(f)
	end
	function impl:HasScript() return true end
	function impl:HasAccessConstraints() return false end
	function impl:HasAnyForbiddenAspects() return false end
	function impl:GetName() return self._name end
	function impl:SetClampRectInsets(...) self._clamp = { ... } end
	local function visible(f)
		while f do
			if f._shown == false then return false end
			f = f._parent
		end
		return true
	end
	S.visible = visible
	function impl:IsVisible() return visible(self) end
	local function sweep(f, was)
		for _, c in ipairs(f._children) do
			if c._scripts and c._shown ~= false then
				script(c._scripts[was and "OnHide" or "OnShow"], c)
				sweep(c, was)
			end
		end
	end
	local function setShown(f, on)
		on = on and true or false
		if f._shown == on then return end
		local parentVisible = not f._parent or visible(f._parent)
		f._shown = on
		if not parentVisible then return end
		script(f._scripts[on and "OnShow" or "OnHide"], f)
		sweep(f, not on)
	end
	function impl:Show() setShown(self, true) end
	function impl:Hide() setShown(self, false) end
	function impl:SetShown(on) setShown(self, on) end
	function impl:SetAttribute(k, v)
		self._attrs[k] = v
		local h = self._scripts.OnAttributeChanged
		if h then h(self, k, v) end
	end
	function impl:GetAttribute(k) return self._attrs[k] end
	function impl:GetChildren() -- frames only, as in the game (the mock keeps textures with them)
		local out = {}
		for _, c in ipairs(self._children) do if c.IsProtected then out[#out + 1] = c end end
		return unpack(out)
	end

	-- What the player's action slots, keys and state give.
	local function hasAction(slot) return S.slots[slot] ~= nil end
	local function actionInfo(slot)
		local v = S.slots[slot]
		if v then return v == "flyout" and "flyout" or "spell", slot, "spell" end
	end
	local function modified(what)
		if what == "PICKUPACTION" then return S.mod.shift == true end
		if what == "SELFCAST" then return S.mod.alt == true end
		return false
	end
	-- The macro conditions ForeverTouch's drivers use. A condition it does not know is an error.
	local function holds(condition)
		for term in condition:gmatch("[^,]+") do
			local word, value = term:match("^(%a+):?(.*)$")
			local ok
			if word == "mod" then ok = S.mod[value] == true
			elseif word == "bar" then ok = (S.state.bar or 1) == tonumber(value)
			elseif word == "bonusbar" then ok = (S.state.bonusbar or 0) == tonumber(value)
			elseif word == "petbattle" or word == "vehicleui" or word == "overridebar" or word == "possessbar" or word == "shapeshift" then
				ok = S.state[word] == true
			else error("unknown condition " .. term) end
			if not ok then return false end
		end
		return true
	end
	function env.SecureCmdOptionParse(text)
		for part in (text .. ";"):gmatch("%s*(.-)%s*;") do
			local conditions, value = part:match("^(%[.*%])%s*(.-)$")
			if not conditions then return part end
			for c in conditions:gmatch("%[(.-)%]") do if holds(c) then return value end end
		end
	end
	local function pickup(kind, target, ...)
		if kind == "clear" then return pickup(target, ...) end
		if kind == "action" then S.picked[#S.picked + 1] = target; S.slots[target] = nil end
	end

	env.InCombatLockdown = function() return S.combat end
	local evaluate, click_, state_, showhide_, onload_
	if src then
		-- Blizzard's own files. Their file scope copies functions out of the game's globals.
		local dir = src .. "/Blizzard_RestrictedAddOnEnvironment/"
		local real = setmetatable({}, { __index = env, __newindex = env })
		real._G = env
		env.issecure = function() return S.depth > 0 end
		env.GetGlobalEnvironment = function() return env end
		env.issecretvalue = function() return false end
		env.forceinsecure = function() end
		env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
		env.table = setmetatable({ wipe = env.wipe }, { __index = table })
		env.CopyTable = function(t) return t end
		env.strmatch, env.format, env.strsplit = string.match, string.format, function() end
		env.loadstring_untainted = loadstring
		env.geterrorhandler = function() return fail end
		env.securecall = function(f, ...) if type(f) == "string" then f = env[f] end return f(...) end
		env.scrub = function(...)
			local out = { ... }
			for i = 1, select("#", ...) do
				local t = type(out[i])
				if t ~= "string" and t ~= "number" and t ~= "boolean" then out[i] = nil end
			end
			return unpack(out, 1, select("#", ...))
		end
		env.mapvalues = function(f, ...)
			local out = { ... }
			for i = 1, select("#", ...) do out[i] = f(out[i]) end
			return unpack(out, 1, select("#", ...))
		end
		env.GetFrameMetatable = function()
			return { __index = setmetatable({}, { __index = function(_, k)
				return function(self, ...) return assert(self[k], "no method " .. k)(self, ...) end
			end }) }
		end
		env.GetButtonMetatable = env.GetFrameMetatable
		env.IsModifiedClick, env.GetActionInfo = modified, actionInfo
		local some = setmetatable({}, { __index = function() return function() end end })
		env.C_ActionBar = setmetatable({ HasAction = hasAction }, { __index = some })
		env.C_Item, env.C_Spell, env.C_GamePad = some, { PickupSpell = function() end }, some
		env.C_Widget = { IsFrameWidget = function(f) return type(f) == "table" and f._kind ~= nil end }
		env.GetCursorInfo = function() end
		env.ClearCursor = function() end
		env.PickupAction = function(slot) pickup("action", slot) end
		for _, k in ipairs({ "UnitExists", "UnitIsVisible", "SecureButton_GetUnit" }) do env[k] = function() end end
		local addonTable = {}
		secure(function()
			for _, file in ipairs({ "RestrictedInfrastructure.lua", "RestrictedEnvironment.lua", "RestrictedExecution.lua",
				"RestrictedFrames.lua", "SecureHandlers.lua", "SecureStateDriver.lua" }) do
				local chunk = assert(loadfile(dir .. file))
				setfenv(chunk, real)
				chunk("Blizzard_RestrictedAddOnEnvironment", addonTable)
			end
		end)
		assert(#S.errors == 0, S.errors[1])
		click_ = function(self, button, down) secure(env.SecureHandler_OnClick, self, "_onclick", button, down) end
		state_ = function(self, name, value) secure(env.SecureHandler_StateOnAttributeChanged, self, name, value) end
		showhide_ = function(self, name) secure(env.SecureHandler_OnSimpleEvent, self, name) end
		-- Out of combat the addon calls these from its own code; the game's frame underneath runs securely.
		for _, name in ipairs({ "SecureHandlerWrapScript", "SecureHandlerExecute", "SecureHandlerSetFrameRef", "RegisterStateDriver", "UnregisterStateDriver" }) do
			local fn = env[name]
			env[name] = function(...)
				assert(not S.combat, name .. " in combat")
				return secure(fn, ...)
			end
		end
		onload_ = function(f)
			f.Execute = function(self, body) return env.SecureHandlerExecute(self, body) end
			f.WrapScript = function(self, frame, script, pre, post) return env.SecureHandlerWrapScript(frame, script, self, pre, post) end
			f.SetFrameRef = function(self, id, frame) return env.SecureHandlerSetFrameRef(self, id, frame) end
		end
		evaluate = function() secure(function()
			local m = env.SecureStateDriverManager
			m._scripts.OnEvent(m, "MODIFIER_STATE_CHANGED")
			m._scripts.OnUpdate(m, 0.01)
		end) end
	else
		local handles, frameOf, METHODS = {}, {}, {}
		local meta = { __index = function(_, k) return METHODS[k] or error("a handle has no " .. tostring(k)) end }
		local function handle(f)
			if not f then return end
			if not handles[f] then
				handles[f] = setmetatable({}, meta)
				frameOf[handles[f]] = f
			end
			return handles[f]
		end
		local function frame(h)
			local f = frameOf[h] or error("not a frame handle")
			if S.combat and not protected(f) then error("Invalid frame handle: " .. tostring(f._name)) end
			return f
		end
		local environments = {}
		local base = { type = type, tostring = tostring, tonumber = tonumber, format = string.format, print = print,
			HasAction = hasAction, GetActionInfo = actionInfo, IsModifiedClick = modified }
		local function run(header, signature, body, ...)
			assert(not body:find("function") and not body:find("[{}]"), "not permitted in a snippet")
			local def = assert(loadstring("return function(" .. signature .. ") " .. body .. "\nend"))()
			environments[header] = environments[header] or setmetatable({ owner = handle(header), control = handle(header) },
				{ __index = function(_, k) return base[k] end })
			setfenv(def, environments[header])
			return def(...)
		end
		function METHODS:Show() local f = frame(self); f:Show(); f:SetAttribute("statehidden", nil) end
		function METHODS:Hide() local f = frame(self); f:Hide(); f:SetAttribute("statehidden", true) end
		function METHODS:IsShown() return frame(self):IsShown() end
		function METHODS:ClearAllPoints() frame(self):ClearAllPoints() end
		function METHODS:SetPoint(point, rel, relPoint, x, y)
			local r = frameOf[rel] or error("Invalid relative frame handle")
			assert(explicit(r), "the relative frame must be protected")
			frame(self):SetPoint(point, r, relPoint, x, y)
		end
		function METHODS:GetAttribute(k) if not k:find("^_") then return frame(self):GetAttribute(k) end end
		function METHODS:SetAttribute(k, v)
			assert(type(k) == "string" and not k:find("^_"), "Invalid attribute name")
			assert(type(v) ~= "table" or frameOf[v], "Invalid attribute value")
			frame(self):SetAttribute(k, v)
		end
		function METHODS:GetFrameRef(label) return frame(self):GetAttribute("frameref-" .. label) end
		function METHODS:RunAttribute(name, ...)
			local f = frame(self)
			return run(f, "self,...", assert(f._attrs[name], "Invalid snippet body"), self, ...)
		end
		function METHODS:RunFor(other, body, ...) return run(frame(self), "self,...", body, other, ...) end
		function METHODS:ChildUpdate(id, message)
			local f = frame(self)
			for _, c in ipairs(f._children) do
				local body = c._attrs and (c._attrs["_childupdate-" .. id] or c._attrs._childupdate)
				if body and explicit(c) then run(f, "self,scriptid,message", body, handle(c), id, message) end
			end
		end
		function METHODS:CallMethod(name, ...)
			local f = frame(self)
			assert(type(f[name]) == "function", "Invalid method " .. name)
			f[name](f, ...)
		end
		click_ = function(self, button, down) secure(run, self, "self,button,down", self._attrs._onclick, handle(self), button, down) end
		showhide_ = function(self, name) if self._attrs[name] then secure(run, self, "self", self._attrs[name], handle(self)) end end
		state_ = function(self, name, value)
			local id = name:match("^state%-(.+)")
			local body = id and self._attrs["_onstate-" .. id]
			if body then secure(run, self, "self,stateid,newstate", body, handle(self), id, value) end
		end
		onload_ = function(f)
			function f:Execute(body)
				assert(not S.combat, "Execute in combat")
				secure(run, self, "self", body, handle(self))
			end
			function f:SetFrameRef(id, other)
				assert(not S.combat, "SetFrameRef in combat")
				self:SetAttribute("frameref-" .. id, handle(other))
			end
			function f:WrapScript(b, script, pre, post)
				assert(not S.combat, "WrapScript in combat")
				local old = b._scripts[script]
				if script == "OnClick" then
					b._scripts[script] = function(self_, button, down)
						local new, message = secure(run, f, "self,button,down", pre, handle(self_), button, down)
						if new == false then return end
						if old then old(self_, new or button, down) end
						if post and message ~= nil then secure(run, f, "self,message,button,down", post, handle(self_), message, new or button, down) end
					end
				else -- a drag
					b._scripts[script] = function(self_, button)
						local kind, target, x = secure(run, f, "self,button,kind,value,...", pre, handle(self_), button)
						if kind == false then return end
						if kind and kind ~= "message" then pickup(kind, target, x) return end
						if old then old(self_, button) end
						if post and kind then secure(run, f, "self,message,button", post, handle(self_), target, button) end
					end
				end
			end
		end
		local function resolve(f, name, text)
			local value = env.SecureCmdOptionParse(text)
			if name == "visibility" then
				if value == "show" then f:Show() elseif value == "hide" then f:Hide() end
				return
			end
			value = tonumber(value) or value
			if f._attrs["state-" .. name] ~= value then f:SetAttribute("state-" .. name, value) end
		end
		env.RegisterStateDriver = function(f, name, text)
			assert(not S.combat, "RegisterStateDriver in combat")
			S.drivers[f] = S.drivers[f] or {}
			S.drivers[f][name] = text
			secure(resolve, f, name, text)
		end
		env.UnregisterStateDriver = function(f, name)
			assert(not S.combat, "UnregisterStateDriver in combat")
			if S.drivers[f] then S.drivers[f][name] = nil end
		end
		evaluate = function()
			for f, list in pairs(S.drivers) do for name, text in pairs(list) do secure(resolve, f, name, text) end end
		end
	end

	-- A key goes down or up, the player shifts form, enters a vehicle...: the game looks at the drivers again.
	function S.set(what, value)
		if what == "shift" or what == "alt" then S.mod[what] = value else S.state[what] = value end
		evaluate()
	end

	-- Frames made from the secure templates (SecureHandlerTemplates.xml).
	local create = env.CreateFrame
	env.CreateFrame = function(kind, name, parent, template)
		local f = create(kind, name, parent, template)
		if template and template:find("^SecureHandler") then
			onload_(f)
			if template == "SecureHandlerStateTemplate" then f._scripts.OnAttributeChanged = state_ end
			if template == "SecureHandlerClickTemplate" then f._scripts.OnClick = click_ end
			if template == "SecureHandlerShowHideTemplate" then
				f._scripts.OnShow = function(self) showhide_(self, "_onshow") end
				f._scripts.OnHide = function(self) showhide_(self, "_onhide") end
			end
		end
		return f
	end

	-- The library's secure code on each spell button, and the game's click under it: the spell is cast on the
	-- way down or up, by the game's option or the button's own attribute.
	local file = assert(io.open(root .. "/Libs/LibActionButton-1.0/LibActionButton-1.0.lua"))
	local lib = file:read("*a")
	file:close()
	local snippets = assert(lib:match("\n(function SetupSecureSnippets%(button%).-\nend)\n"), "SetupSecureSnippets not found")
	local wraps = assert(lib:match("\n(function WrapOnClick%(button, unwrapheader%).-\nend)\n"), "WrapOnClick not found")
	local libEnv = setmetatable({ Custom = {}, Feat_UseCustomFlyout = false }, { __index = env })
	local chunk = assert(loadstring(snippets .. "\n" .. wraps))
	setfenv(chunk, libEnv)
	chunk()
	local stub = env.LibStub
	env.LibStub = function(name, silent)
		local l = stub(name, silent)
		if name ~= "LibActionButton-1.0" then return l end
		return { CreateButton = function(_, id, name_, header, config)
			local b = l:CreateButton(id, name_, header, config)
			b.header = header
			b:RegisterForClicks("AnyDown", "AnyUp") -- as the library does
			b._scripts.OnClick = function(self, _, down)
				local onDown = self._attrs.useOnKeyDown
				if onDown == nil then onDown = S.cvars.ActionButtonUseKeyDown end
				if (down and true or false) == onDown and self._attrs.type == "action" then
					S.cast[#S.cast + 1] = self._attrs.action
				end
			end
			function b.UpdateAction() end
			function b.HasAction(self) return hasAction(self._attrs.action) end
			b:SetAttribute("state", 0)
			libEnv.SetupSecureSnippets(b)
			libEnv.WrapOnClick(b)
			function b:SetState(state, kind, action)
				self:SetAttribute("labtype-" .. state, kind)
				self:SetAttribute("labaction-" .. state, action)
				if tostring(state) ~= tostring(self._attrs.state) then return end
				self.header:SetFrameRef("updateButton", self)
				self.header:Execute([[
					local frame = self:GetFrameRef("updateButton")
					control:RunFor(frame, frame:GetAttribute("UpdateState"), frame:GetAttribute("state"))
				]])
			end
			return b
		end }
	end

	-- A finger on a button, as MaliBridge sends it: a quick tap is the left button, a finger that rests the
	-- right one, both down and up; one that slips presses the left button here and lifts it elsewhere.
	-- Nothing happens on a button that cannot be seen.
	function S.press(b, how)
		if not visible(b) then return false end
		local clicks = b._clicks or {}
		local button = how == "rest" and "RightButton" or "LeftButton"
		if clicks.AnyDown then secure(b._scripts.OnClick, b, button, true) end
		if how ~= "slip" and clicks.AnyUp then secure(b._scripts.OnClick, b, button, false) end
		return true
	end
	function S.drag(b)
		if visible(b) and b._scripts.OnDragStart then secure(b._scripts.OnDragStart, b, "LeftButton") end
	end
	function impl:RegisterForClicks(...)
		self._clicks = {}
		for i = 1, select("#", ...) do self._clicks[(select(i, ...))] = true end
	end
	return S
end

return Secure
