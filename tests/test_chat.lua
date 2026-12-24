-- Offline tests for ForeverTouch's chat look (run by ./init.sh: lua5.1 tests/test_chat.lua ForeverTouch).
-- Chat.lua runs against a mock of the game's chat windows that is strict about the rules at the top
-- of that file: it reports every field addon code writes on a Blizzard object, every Blizzard Lua
-- method it calls that is not open to addons, every widget method or global the game does not have,
-- and everything done to the writing box beyond its look. Messages can be "secret", as in dungeons.
--
-- The message window below is a small stand-in for Blizzard_SharedXML/ScrollingMessageFrame.lua. To
-- run the same tests on Blizzard's own file, point WOW_SRC at the Interface/AddOns folder of the
-- game's exported interface source (it is not in this repository).
local ROOT = (arg and arg[1]) or "ForeverTouch"
local WOW_SRC = os.getenv("WOW_SRC")
local passed, failed = 0, 0
local function check(cond, name)
	if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end
local function near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 0.01 end

-- A value the game hides from addons: any use but passing it on is an error, as in the game.
local function noUse() error("a secret value was used", 2) end
local SECRET = setmetatable({}, { __add = noUse, __sub = noUse, __mul = noUse, __div = noUse, __unm = noUse,
	__lt = noUse, __le = noUse, __concat = noUse, __tostring = noUse, __index = noUse, __newindex = noUse, __call = noUse })

-- One game session. Everything is made again for each, as after a /reload.
local function newGame(options)
	options = options or {}
	local G = { now = 100, combat = false, protected = {}, said = {}, errors = {}, broken = {}, loaded = {}, fontCalls = 0, cursor = { 0, 0 }, button = false }
	local who = "blizzard" -- whose code runs: "addon" or "blizzard"
	local env, ns = {}, {}
	G.env, G.ns = env, ns
	local function violation(text) G.broken[#G.broken + 1] = text end
	local function as(name, fn, ...)
		local old = who
		who = name
		local out = { pcall(fn, ...) }
		who = old
		if not out[1] then error(out[2], 0) end
		return unpack(out, 2, table.maxn(out))
	end
	G.as = as

	-- Widgets ----------------------------------------------------------------------------
	local priv, objects = {}, {} -- object -> its state, outside the object's own fields
	G.priv = priv
	local impl, new = {}, nil
	local GROUPS = {
		region = { "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth", "SetHeight", "GetWidth", "GetHeight", "GetBottom",
			"Show", "Hide", "SetShown", "IsShown", "IsVisible", "SetAlpha", "GetAlpha", "GetParent", "GetEffectiveScale", "IsProtected" },
		texture = { "SetTexture", "GetTexture", "SetColorTexture", "SetAtlas", "GetAtlas", "SetVertexColor", "SetGradient" },
		font = { "SetText", "GetText", "ClearText", "SetFontObject", "GetFontObject", "SetNonSpaceWrap", "GetLineHeight", "GetSpacing", "SetTextColor", "GetTextColor" },
		frame = { "SetScale", "GetScale", "CreateTexture", "SetScript", "GetName", "GetID", "SetFrameStrata", "SetFrameLevel", "GetFrameLevel",
			"EnableMouse", "SetClipsChildren", "GetChildren" },
		editbox = { "SetText", "GetText", "SetFocus", "ClearFocus" },
	}
	local KINDS = { texture = { "region", "texture" }, font = { "region", "font" }, frame = { "region", "frame" },
		button = { "region", "frame" }, editbox = { "region", "frame", "editbox" } }

	function impl:SetPoint(point, a, b, c, d)
		local rel, relPoint, x, y = priv[self].parent, point, 0, 0
		if type(a) == "table" then
			rel = a
			if type(b) == "string" then relPoint, x, y = b, c or 0, d or 0 else x, y = b or 0, c or 0 end
		elseif type(a) == "number" then x, y = a, b or 0 end
		local pts = priv[self].points
		pts[point] = { rel, relPoint, x, y }
	end
	function impl:ClearAllPoints() priv[self].points = {} end
	function impl:SetAllPoints(rel)
		rel = rel or priv[self].parent
		priv[self].points = { TOPLEFT = { rel, "TOPLEFT", 0, 0 }, BOTTOMRIGHT = { rel, "BOTTOMRIGHT", 0, 0 } }
	end
	function impl:SetSize(w, h) priv[self].w, priv[self].h = w, h end
	function impl:SetWidth(w) priv[self].w = w end
	function impl:SetHeight(h) priv[self].h = h end
	function impl:GetWidth() return priv[self].w end
	function impl:GetHeight()
		local p = priv[self]
		if p.kind ~= "font" then return p.h end
		if p.text == SECRET then return SECRET end
		local _, breaks = (p.text or ""):gsub("\n", "")
		local size = select(2, p.font:GetFont())
		return p.text and (breaks + 1) * size + breaks * p.font:GetSpacing() or 0
	end
	function impl:GetBottom() return priv[self].bottom end
	function impl:GetEffectiveScale()
		local s, o = 1, self
		while o do s = s * (priv[o].scale or 1); o = priv[o].parent end
		return s
	end
	local function setShown(o, v)
		v = v and true or false
		if priv[o].shown == v then return end
		priv[o].shown = v
		local h = priv[o].scripts[v and "OnShow" or "OnHide"]
		if h then as(h.who, h.fn, o) end
	end
	function impl:Show() setShown(self, true) end
	function impl:Hide() setShown(self, false) end
	function impl:SetShown(v) setShown(self, v) end
	function impl:IsShown() return priv[self].shown end
	function impl:IsVisible()
		local o = self
		while o do
			if not priv[o].shown then return false end
			o = priv[o].parent
		end
		return true
	end
	function impl:SetAlpha(a) assert(type(a) == "number" and a >= 0 and a <= 1, "SetAlpha needs 0 to 1"); priv[self].alpha = a end
	function impl:GetAlpha() return priv[self].alpha end
	function impl:GetParent() return priv[self].parent end
	function impl:IsProtected() return G.protected[self] == true, false end
	function impl:SetScale(s) assert(s > 0, "SetScale needs a positive number"); priv[self].scale = s end
	function impl:GetScale() return priv[self].scale end
	function impl:GetChildren() return unpack(priv[self].children) end
	function impl:GetName() return priv[self].name end
	function impl:GetID() return priv[self].id end
	function impl:SetFrameStrata(s) priv[self].strata = s end
	function impl:SetFrameLevel(l) priv[self].level = l end
	function impl:GetFrameLevel() return priv[self].level end
	function impl:EnableMouse(v) priv[self].mouse = v end
	function impl:SetClipsChildren(v) priv[self].clips = v end
	function impl:SetScript(k, fn) priv[self].scripts[k] = fn and { who = who, fn = fn } or nil end
	function impl:CreateTexture(_, layer) local t = new("texture", self); priv[t].layer = layer; return t end
	function impl:SetTexture(f, wrap) local p = priv[self]; p.file, p.atlas, p.color, p.wrap = f, nil, nil, wrap or p.wrap end
	function impl:GetTexture() return priv[self].file end
	function impl:SetAtlas(a) priv[self].atlas, priv[self].file = a, "atlas file" end
	function impl:GetAtlas() return priv[self].atlas end
	function impl:SetColorTexture(r, g, b, a) priv[self].color, priv[self].gradient = { r, g, b, a }, nil end
	function impl:SetVertexColor(r, g, b, a) priv[self].vertex = { r, g, b, a } end
	function impl:SetGradient(way, from, to)
		assert(way == "HORIZONTAL" or way == "VERTICAL")
		assert(from.isColor and to.isColor, "SetGradient needs two colors")
		priv[self].gradient = { way, from, to }
	end
	function impl:SetText(t) priv[self].text = t end
	function impl:GetText() return priv[self].text end
	function impl:ClearText() priv[self].text = nil end
	function impl:SetFontObject(f) priv[self].font = f end
	function impl:GetFontObject() return priv[self].font end
	function impl:SetNonSpaceWrap() end
	function impl:GetLineHeight() return (select(2, priv[self].font:GetFont())) end
	function impl:GetSpacing() return priv[self].font:GetSpacing() end
	function impl:SetTextColor(r, g, b) priv[self].textColor = { r, g, b } end
	function impl:GetTextColor() return unpack(priv[self].textColor or { 1, 1, 1 }) end
	function impl:SetFocus() priv[self].focus = true end
	function impl:ClearFocus() priv[self].focus = false end

	function new(kind, parent, name)
		local o, methods = {}, {}
		for _, group in ipairs(KINDS[kind]) do for _, m in ipairs(GROUPS[group]) do methods[m] = true end end
		priv[o] = { kind = kind, parent = parent, owner = who, name = name, points = {}, children = {}, scripts = {},
			shown = true, w = 0, h = 0, scale = 1, alpha = 1, level = 1, strata = "MEDIUM", id = 0 }
		objects[#objects + 1] = o
		if parent and kind ~= "texture" and kind ~= "font" then table.insert(priv[parent].children, o) end
		if name then rawset(env, name, o) end
		return setmetatable(o, {
			__index = function(_, k)
				if not methods[k] then return nil end
				return function(self, ...)
					local p = priv[self]
					if who == "addon" and p.owner ~= "addon" then
						if G.combat and G.protected[self] and not k:find("^[GI]") then violation(k .. " on a protected frame in combat") end
						if (k == "SetScript") then violation("SetScript on a Blizzard frame") end
						-- Edit Mode owns the window's place and size; a link or text in the box is the player's.
						if p.window and (k:find("Point") or k:find("^Set[SWH]") or k == "Show" or k == "Hide") then violation(k .. " on a chat window") end
						if p.kind == "editbox" and k:find("^[SCH]") and k ~= "SetScale" and k ~= "CreateTexture" then violation(k .. " on the writing box") end
						if p.kind == "font" and not (k:find("^[GI]") or k == "SetAlpha" or k == "SetPoint") then violation(k .. " on a message line") end
					end
					if p.window and k == "GetFont" then return nil end
					return impl[k](self, ...)
				end
			end,
			__newindex = function(t, k, v)
				if who == "addon" and priv[t].owner ~= "addon" then violation("field " .. tostring(k) .. " written on a Blizzard frame") end
				rawset(t, k, v)
			end,
		})
	end

	-- Shared globals -----------------------------------------------------------------------
	for _, k in ipairs({ "math", "table", "string", "type", "pairs", "ipairs", "next", "select", "unpack", "pcall", "error", "tostring", "assert", "setmetatable" }) do env[k] = _G[k] end
	local MAY_BE_NIL = { issecretvalue = true }
	env._G = setmetatable({}, { __index = function(_, k) return rawget(env, k) end })
	setmetatable(env, { __index = function(_, k) if not MAY_BE_NIL[k] then violation("unknown global " .. tostring(k)) end end })
	env.issecretvalue = function(v) return rawequal(v, SECRET) end
	env.GetTime = function() return G.now end
	env.GetLocale = function() return "enUS" end
	env.InCombatLockdown = function() return G.combat end
	env.geterrorhandler = function() return function(e) G.errors[#G.errors + 1] = tostring(e) end end
	env.CreateColor = function(r, g, b, a) return { isColor = true, r = r, g = g, b = b, a = a } end
	env.C_AddOns = { IsAddOnLoaded = function(n) return G.loaded[n] == true end }
	local timers = {}
	env.C_Timer = { After = function(_, fn) timers[#timers + 1] = { who = who, fn = fn } end }
	env.IsMouseButtonDown = function() return G.button end
	env.GetCursorPosition = function() return G.cursor[1], G.cursor[2] end
	env.Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
	env.CreateFrame = function(kind, name, parent) return new(kind:lower(), parent, name) end
	local UIParent = new("frame", nil, "UIParent")
	priv[UIParent].w, priv[UIParent].h, priv[UIParent].scale = 1663, 768, 0.9

	-- The message window -------------------------------------------------------------------
	env.SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP, env.SCROLLING_MESSAGE_FRAME_INSERT_MODE_BOTTOM = 1, 2
	local function font(name)
		local f = { file = "Fonts\\ARIALN.TTF", size = 14, flags = "", spacing = 0 }
		return { name = name, SetFont = function(_, file, size, flags) f.file, f.size, f.flags = file, size, flags end,
			GetFont = function() return f.file, f.size, f.flags end, SetSpacing = function(_, v) f.spacing = v end,
			GetSpacing = function() return f.spacing end, GetTextColor = function() return 1, 1, 1 end,
			CopyFontObject = function(_, o) f.file, f.size, f.flags = o:GetFont(); f.spacing = o:GetSpacing() end }
	end
	-- Runs each callback on its own, as its owner, like secureexecuterange.
	local function runCallbacks(list, ...)
		for _, cb in ipairs(list) do
			local ok, err = pcall(as, cb.who, cb.fn, ...)
			if not ok then G.errors[#G.errors + 1] = tostring(err) end
		end
	end

	local Mixin = {}
	if WOW_SRC then
		local e = setmetatable({}, { __index = env })
		e._G = e
		e.CreateFromMixins = function(...)
			local o = {}
			for _, m in ipairs({ ... }) do for k, v in pairs(m) do o[k] = v end end
			return o
		end
		e.securecall = function(fn, ...) return fn(...) end
		e.CreateFont = font
		e.Clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
		local function number(v) return { v = v or 0, SetValue = function(s, x) s.v = x end, GetValue = function(s) return s.v end,
			Increment = function(s) s.v = s.v + 1; return s.v end, Decrement = function(s) s.v = s.v - 1; return s.v end } end
		e.SecureTypes = { CreateSecureNumber = number }
		e.secureexecuterange = function(list, fn, ...)
			local wrapped = {}
			for i, cb in ipairs(list) do wrapped[i] = { who = "addon", fn = function(...) fn(i, cb, ...) end } end
			runCallbacks(wrapped, ...)
		end
		e.Pool_HideAndSetToDefaults = function() end
		e.CreateFontStringPool = function(parent)
			local free, used = {}, {}
			return {
				Acquire = function()
					local f = table.remove(free) or new("font", parent)
					used[f] = true
					priv[f].shown = true
					return f
				end,
				Release = function(_, f) used[f] = nil; f:Hide(); f:ClearAllPoints(); priv[f].alpha = 1; free[#free + 1] = f end,
				ReleaseAll = function(self) for f in pairs(used) do self:Release(f) end end,
			}
		end
		for _, file in ipairs({ "FontableFrameMixin.lua", "CircularBuffer.lua", "ScrollingMessageFrame.lua" }) do
			local chunk = assert(loadfile(WOW_SRC .. "/Blizzard_SharedXML/" .. file))
			setfenv(chunk, e)
			chunk()
		end
		-- Some of its helpers are local to files that are not loaded here.
		for k, v in pairs(e.ScrollingMessageFrameMixin) do Mixin[k] = v end
		Mixin.RegisterEvent = function() end
	else
		function Mixin:OnPreLoad()
			self.visibleLines, self.onDisplayRefreshedCallbacks, self.spare = {}, {}, {}
			self.history, self.scrollOffset, self.insertMode = {}, 0, 2
			self.fontObject, self.fading, self.timeVisibleSecs, self.fadeSecs, self.override = font("chat"), true, 10, 3, 0
			local history = self.history
			self.historyBuffer = { GetEntryAtIndex = function(_, i) return history[i] end, GetNumElements = function() return #history end }
		end
		function Mixin:AddMessage(m, r, g, b)
			table.insert(self.history, 1, { message = m, r = r, g = g, b = b, timestamp = G.now })
			self.history[129] = nil
			if self.scrollOffset ~= 0 then self:ScrollByAmount(1) end
			self.isDisplayDirty = true
		end
		function Mixin:SetScrollOffset(o)
			self.scrollOffset = math.max(0, math.min(o, math.max(#self.history - 1, 0)))
			self.isDisplayDirty = true
		end
		function Mixin:GetScrollOffset() return self.scrollOffset end
		function Mixin:ScrollByAmount(n) self:SetScrollOffset(self.scrollOffset + n); self:ResetAllFadeTimes() end
		function Mixin:ScrollToBottom() self:SetScrollOffset(0); self:ResetAllFadeTimes() end
		function Mixin:ResetAllFadeTimes() self.override, self.isDisplayDirty = G.now, true end
		function Mixin:AddOnDisplayRefreshedCallback(fn) table.insert(self.onDisplayRefreshedCallbacks, fn) end
		function Mixin:GetFont() return self.fontObject:GetFont() end
		function Mixin:SetFont(...) self.fontObject:SetFont(...); self.isLayoutDirty = true end
		function Mixin:SetSpacing(v) self.fontObject:SetSpacing(v); self.isLayoutDirty = true end
		function Mixin:GetSpacing() return self.fontObject:GetSpacing() end
		function Mixin:SetFading(v) self.fading, self.isDisplayDirty = v, true end
		function Mixin:GetFading() return self.fading end
		function Mixin:SetTimeVisible(v) self.timeVisibleSecs, self.isDisplayDirty = v, true end
		function Mixin:GetTimeVisible() return self.timeVisibleSecs end
		function Mixin:SetFadeDuration(v) self.fadeSecs, self.isDisplayDirty = v, true end
		function Mixin:GetFadeDuration() return self.fadeSecs end
		function Mixin:GetInsertMode() return self.insertMode end
		function Mixin:MarkLayoutDirty() self.isLayoutDirty = true end
		-- How faded a message is now: whole for its time, then less and less.
		local function fade(self, info)
			if not self.fading or self.scrollOffset ~= 0 then return 1 end
			local over = G.now - math.max(info.timestamp, self.override) - self.timeVisibleSecs
			return over <= 0 and 1 or math.max(0, 1 - over / self.fadeSecs)
		end
		-- Lines hang one over the other from the newest, at the bottom.
		function Mixin:layout()
			for i, line in ipairs(self.visibleLines) do line:Hide(); line:ClearAllPoints(); table.insert(self.spare, 1, line); self.visibleLines[i] = nil end
			for i = 1, math.ceil(self:GetHeight() / select(2, self:GetFont())) + 1 do
				local line = table.remove(self.spare) or new("font", self.FontStringContainer)
				line:SetFontObject(self.fontObject)
				if i == 1 then line:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT") else line:SetPoint("BOTTOMLEFT", self.visibleLines[i - 1], "TOPLEFT", 0, self:GetSpacing()) end
				line:SetWidth(self:GetWidth())
				self.visibleLines[i] = line
			end
			self.isLayoutDirty, self.isDisplayDirty = false, true
		end
		function Mixin:OnPostUpdate()
			if self.isLayoutDirty then self:layout() end
			local draw = self.isDisplayDirty
			for i, line in ipairs(self.visibleLines) do
				if draw then
					line.messageInfo = self.history[i + self.scrollOffset]
					line:SetText(line.messageInfo and line.messageInfo.message)
				end
				local a = line.messageInfo and fade(self, line.messageInfo) or 0
				-- Between redraws the game only touches lines while some are fading.
				if draw or (line.messageInfo and a < 1) then line:SetAlpha(a); line:SetShown(a > 0) end
			end
			if draw then
				local list = {}
				for i, cb in ipairs(self.onDisplayRefreshedCallbacks) do list[i] = { who = "addon", fn = cb } end
				runCallbacks(list, self)
				self.isDisplayDirty = false
			end
		end
	end
	-- What addons may call: the functions Blizzard made safe for them, and the ones that only read.
	local OPEN = { AddMessage = true, ScrollByAmount = true, ScrollToBottom = true, AddOnDisplayRefreshedCallback = true, SetFading = true,
		SetTimeVisible = true, SetFadeDuration = true, ResetAllFadeTimes = true, SetFont = true, SetSpacing = true }
	local READS = { GetScrollOffset = true, GetFont = true, GetSpacing = true, GetFading = true, GetTimeVisible = true, GetFadeDuration = true, GetInsertMode = true }
	local function window(id)
		local name = "ChatFrame" .. id
		local f = new("frame", UIParent, name)
		local p = priv[f]
		p.window, p.id, p.w, p.h, p.level, p.shown, p.bottom = true, id, 430, 190, 5, false, 41
		f.FontStringContainer = new("frame", f)
		for k, fn in pairs(Mixin) do
			f[k] = function(...)
				if who ~= "addon" then return fn(...) end
				if k == "SetFont" then G.fontCalls = G.fontCalls + 1 end
				if READS[k] then return fn(...) end
				if not OPEN[k] then violation(k .. " called from the addon") end
				return as("blizzard", fn, ...)
			end
		end
		f.allowScroll = true -- a key of ScrollingMessageFrame.xml
		f:OnPreLoad()
		f:SetTimeVisible(120)
		for _, k in ipairs({ "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture", "BottomRightTexture", "LeftTexture",
			"RightTexture", "BottomTexture", "TopTexture", "ButtonFrameBackground", "ButtonFrameTopLeftTexture", "ButtonFrameBottomLeftTexture",
			"ButtonFrameTopRightTexture", "ButtonFrameBottomRightTexture", "ButtonFrameLeftTexture", "ButtonFrameRightTexture",
			"ButtonFrameBottomTexture", "ButtonFrameTopTexture" }) do
			local t = new("texture", f, name .. k)
			t:SetTexture("chat " .. k)
			t:SetAlpha(0.25)
		end
		local tab = new("button", UIParent, name .. "Tab")
		tab:Hide()
		for _, k in ipairs({ "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight", "HighlightLeft", "HighlightMiddle", "HighlightRight" }) do
			tab[k] = new("texture", tab)
			tab[k]:SetTexture("tab " .. k, k:find("Middle") and "REPEAT" or nil)
		end
		local box = new("editbox", UIParent, name .. "EditBox")
		priv[box].w, priv[box].h = 440, 32
		box:Hide()
		for _, k in ipairs({ "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }) do
			local t = new("texture", box, name .. "EditBox" .. k)
			t:SetTexture("box " .. k, k:find("Mid") and "REPEAT" or nil)
			if k:find("Focus") then t:Hide() end
		end
		box.header = new("font", box)
		table.insert(env.CHAT_FRAMES, name)
		return f
	end
	G.saved = {} -- the size of the text in the game's own chat menu
	env.GetChatWindowInfo = function(id) assert(id <= 10, "no such saved chat window"); return "tab", G.saved[id] or 0 end
	env.CHAT_FRAMES = {}
	for i = 1, 10 do window(i) end
	env.GeneralDockManager = new("frame", UIParent, "GeneralDockManager")
	env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) G.said[#G.said + 1] = m end }

	-- What the player and the game do ---------------------------------------------------------
	local lastWho = who
	function G.select(id) -- chooses a tab
		as("blizzard", function()
			for _, name in ipairs(env.CHAT_FRAMES) do
				if env[name .. "Tab"]:IsShown() then env[name]:SetShown(env[name]:GetID() == id) end
			end
		end)
	end
	function G.open(id) as("blizzard", function() env["ChatFrame" .. id .. "Tab"]:Show() end) end
	-- A whisper opens a window of its own, made the first time and kept for later ones.
	function G.whisper()
		as("blizzard", function()
			if not rawget(env, "ChatFrame11") then window(11) end
			env.ChatFrame11:SetFont("Fonts\\ARIALN.TTF", 18, "")
			env.ChatFrame11Tab:Show()
		end)
	end
	function G.message(text, frame) as("blizzard", function() (frame or env.ChatFrame1):AddMessage(text, 1, 1, 1) end) end
	local function script(o, k, ...)
		local h = priv[o].scripts[k]
		if h then as(h.who, h.fn, o, ...) end
	end
	G.script = script
	-- One picture on the screen: the game's windows first, then every OnUpdate of a visible frame.
	function G.frame(dt)
		dt = dt or 0.02
		G.now = G.now + dt
		as("blizzard", function()
			for _, name in ipairs(env.CHAT_FRAMES) do if env[name]:IsVisible() then env[name]:OnPostUpdate(dt) end end
		end)
		for i = 1, #objects do
			local o = objects[i]
			if priv[o].scripts.OnUpdate and o:IsVisible() then script(o, "OnUpdate", dt) end
		end
		local due = timers
		timers = {}
		for _, t in ipairs(due) do as(t.who, t.fn) end
	end
	function G.run(seconds) for _ = 1, math.ceil(seconds / 0.05 - 0.001) do G.frame(0.05) end end
	function G.touch(o, y) G.cursor, G.button = { 200, y }, true; script(o, "OnMouseDown", "LeftButton") end
	function G.move(y) G.cursor = { 200, y }; G.frame() end
	function G.lift(o) G.button = false; script(o, "OnMouseUp", "LeftButton") end
	-- Our own frames, by what they are.
	function G.mine(test)
		local out = {}
		for _, o in ipairs(objects) do if priv[o].owner == "addon" and test(priv[o], o) then out[#out + 1] = o end end
		return out
	end
	-- Every Blizzard object as it is now, as text, to compare before and after.
	function G.picture()
		local id, out = {}, {}
		for i, o in ipairs(objects) do id[o] = i end
		for i, o in ipairs(objects) do
			local p = priv[o]
			if p.owner == "blizzard" and p.kind ~= "font" then
				local pts = {}
				for k, v in pairs(p.points) do pts[#pts + 1] = k .. tostring(id[v[1]]) .. v[2] .. v[3] .. "," .. v[4] end
				table.sort(pts)
				local s = { tostring(p.name or i), tostring(p.shown), p.alpha, p.scale, tostring(p.file), tostring(p.atlas), tostring(p.wrap), p.w, p.h, p.level, p.strata,
					tostring(p.text), tostring(p.focus), tostring(p.color ~= nil), table.concat(pts, " ") }
				if p.window then
					local file, size, flags = o:GetFont()
					for _, v in ipairs({ file, size, tostring(flags), o:GetSpacing(), o:GetTimeVisible(), o:GetFadeDuration(), tostring(o:GetFading()), o:GetInsertMode() }) do s[#s + 1] = v end
				end
				out[#out + 1] = table.concat(s, "|")
			end
		end
		return out
	end
	function G.clean(name) check(#G.broken == 0, name .. ": " .. table.concat(G.broken, "; ")); G.broken = {} end
	function G.fine(name)
		G.clean(name)
		check(#G.errors == 0, name .. ", without errors: " .. table.concat(G.errors, "; "))
	end

	-- The windows of a new character: General in front, Combat Log behind.
	as("blizzard", function() env.ChatFrame1Tab:Show(); env.ChatFrame2Tab:Show(); env.ChatFrame1:Show() end)
	for _, id in ipairs({ 1, 2 }) do env["ChatFrame" .. id]:SetFont("Fonts\\ARIALN.TTF", 18, "") end
	if options.before then options.before(G) end
	G.frame()
	G.first = G.picture()

	-- The addon ---------------------------------------------------------------------------------
	local function load(file, strict)
		local chunk = assert(loadfile(ROOT .. "/" .. file))
		if strict then setfenv(chunk, env) end
		as("addon", chunk, "ForeverTouch", ns)
	end
	load("Layout.lua"); load("Locale.lua"); load("Chat.lua", true)
	G.db = ns.Layout.Normalize({ enabled = true, chat = options.chat })
	function G.start() as("addon", ns.Chat.Start, G.db) end
	function G.call(name, ...) as("addon", ns.Chat[name], ...) end
	-- The band behind the nth message from the bottom.
	function G.band(n, frame)
		local line = (frame or env.ChatFrame1).visibleLines[n]
		return G.mine(function(p) return p.points.TOPLEFT and p.points.TOPLEFT[1] == line and p.kind == "frame" end)[1], line
	end
	function G.offset(frame)
		frame = frame or env.ChatFrame1
		local pt = priv[frame.visibleLines[1]].points.BOTTOMLEFT
		return pt[4], pt[1] == frame and pt[2] == "BOTTOMLEFT" and pt[3] == 0
	end
	function G.touchPad(frame) return G.mine(function(p) return p.scripts.OnMouseDown and p.points.TOPLEFT[1] == (frame or env.ChatFrame1) end)[1] end
	function G.jump(frame) return G.mine(function(p) return p.scripts.OnClick and p.points.BOTTOMRIGHT[1] == (frame or env.ChatFrame1) end)[1] end
	function G.lines(parent) return G.mine(function(p) return p.kind == "texture" and p.parent == parent and p.layer == "OVERLAY" end) end
	return G
end

local function same(a, b)
	for i = 1, math.max(#a, #b) do if a[i] ~= b[i] then return false, tostring(a[i]) .. "  ->  " .. tostring(b[i]) end end
	return true
end
local function checkSame(a, b, name)
	local ok, what = same(a, b)
	check(ok, name .. (ok and "" or ": " .. what))
end

-- Settings and math -------------------------------------------------------------------------
do
	local G = newGame()
	local L, C = G.ns.Layout, G.ns.Chat
	local d = L.Normalize({}).chat
	check(d.on and d.text == 22 and d.hold == 20 and near(d.back, 0.4) and d.slide and d.drag and near(d.scale, 1.2), "defaults: the look on, text bigger than the game's 18")
	check(d ~= L.DEFAULTS.chat, "defaults are copied")
	local n = L.Normalize({ chat = { on = "x", text = 900, hold = 7, back = -3, slide = false, drag = 0, scale = 0 / 0 } }).chat
	check(n.on == true and n.text == C.MAX_TEXT and n.hold == 20 and n.back == 0 and n.slide == false and n.drag == true and near(n.scale, 1.2), "broken settings go back to good ones")
	local again = L.Normalize(L.Normalize({ chat = { on = false, text = 26, hold = 0, back = 0.7, drag = false, scale = 1.5 } })).chat
	check(again.on == false and again.text == 26 and again.hold == 0 and near(again.back, 0.7) and again.drag == false and near(again.scale, 1.5), "saved settings are read back")
	check(C.SlideOffset(30, 0) == 30 and C.SlideOffset(30, 1) == 0 and C.SlideOffset(30, 5) == 0 and C.SlideOffset(30, 0.5) < 15 and C.SlideOffset(30, -1) == 30, "a slide starts fast and ends exactly in place")
	local up, rest = C.DragLines(55, 24)
	local down, rest2 = C.DragLines(-55, 24)
	check(up == 2 and near(rest, 7) and down == -2 and near(rest2, -7), "a drag moves whole messages and keeps the rest, both ways")
	check(C.DragLines(100, 0) == 0 and C.DragLines(100, nil) == 0, "no line height, no move")
	check(near(C.BoxScale(1.6, 41), 41 / 34) and C.BoxScale(1.6, 200) == 1.6 and C.BoxScale(1.6, 10) == 1 and C.BoxScale(1.6, nil) == 1, "the writing box grows only while it stays on the screen")
end

-- The look goes on ----------------------------------------------------------------------------
do
	local G = newGame()
	local env, priv = G.env, G.priv
	G.start(); G.run(0.5)
	G.fine("the look goes on by the rules")
	local file, size = env.ChatFrame1:GetFont()
	check(size == 22 and file == "Fonts\\ARIALN.TTF", "bigger text, in the game's own letter")
	check(env.ChatFrame1:GetTimeVisible() == 20 and env.ChatFrame1:GetFadeDuration() < 1 and env.ChatFrame1:GetFading(), "messages fade sooner, with the window's own fading")
	check(not env.ChatFrame1Background:IsShown() and not env.ChatFrame1TopTexture:IsShown() and not env.ChatFrame1ButtonFrameBackground:IsShown(), "no window frame or background")
	check(env.ChatFrame1Tab.Left:GetTexture() == nil and env.ChatFrame2Tab.Middle:GetTexture() == nil, "tabs without the game's art")
	check(near(env.GeneralDockManager:GetScale(), 1.2), "bigger tabs")
	local l1, l2 = G.lines(env.ChatFrame1Tab), G.lines(env.ChatFrame2Tab)
	check(#l1 == 2 and l1[1]:IsShown() and #l2 == 2 and not l2[1]:IsShown(), "a gold line under the chosen tab only")
	check(select(2, env.ChatFrame2:GetFont()) == 18 and env.ChatFrame2Background:IsShown(), "the combat log keeps the game's look")
	check(select(2, env.ChatFrame5:GetFont()) == 14, "windows that are not in use are left alone")
	local children, ours = { env.ChatFrame1:GetChildren() }, 0
	for _, c in ipairs(children) do if priv[c].owner == "addon" then ours = ours + 1 end end
	check(ours == 0, "nothing of ours inside the chat window, where the controller interface looks")
	check(#G.mine(function(p) return p.name ~= nil end) == 0, "no names of ours in the game's list of names")

	-- Another window is chosen.
	G.open(3); G.select(3); G.run(0.5)
	check(l1[1]:IsShown() == false and G.lines(env.ChatFrame3Tab)[1]:IsShown() and select(2, env.ChatFrame3:GetFont()) == 22, "the line follows the chosen tab, and its window gets the look")
	check(not G.touchPad():IsShown() and G.touchPad(env.ChatFrame3):IsShown(), "the finger works on the window in front")
	G.fine("changing windows")
end

-- Messages --------------------------------------------------------------------------------------
do
	local G = newGame({ before = function(G) for i = 1, 40 do G.message("old " .. i) end end })
	local env, priv = G.env, G.priv
	G.start(); G.frame()
	check(G.offset() == 0, "messages from before (login, /reload) do not slide")
	G.run(0.5)
	local shown = 0
	for i, line in ipairs(env.ChatFrame1.visibleLines) do
		local b = G.band(i)
		if b and b:IsShown() and b:GetAlpha() == 1 and line:IsShown() then shown = shown + 1 end
	end
	check(shown == #env.ChatFrame1.visibleLines and shown > 5, "a dark band behind every message")
	local parts = G.mine(function(p) return p.kind == "texture" and p.parent == G.band(1) end)
	local left, right, middle
	for _, t in ipairs(parts) do
		local g = priv[t].gradient
		if not g then middle = t elseif g[2].a == 0 then left = t else right = t end
	end
	check(#parts == 3 and left and right and near(priv[middle].color[4], 0.4) and near(priv[left].gradient[3].a, 0.4) and priv[right].gradient[3].a == 0,
		"solid in the middle, fading out at both ends")
	check(priv[left].w + priv[right].w < 430, "the ends fit in the window")

	G.message("hello")
	G.frame()
	local y, own = G.offset()
	local b, line = G.band(1)
	check(y < -20 and y >= -26 and own, "a new message starts under the window's edge: " .. y)
	check(line:GetText() == "hello" and line:GetAlpha() < 0.2 and near(b:GetAlpha(), line:GetAlpha()), "almost invisible, its band too")
	check(G.band(2) and select(2, G.band(2)):GetAlpha() == 1, "the others stay as they were")
	local last, rising = y, true
	for _ = 1, 10 do G.frame(); local now = G.offset(); rising = rising and now >= last; last = now end
	check(rising and last < 0, "it comes up")
	G.run(0.5)
	check(G.offset() == 0 and line:GetAlpha() == 1 and b:GetAlpha() == 1, "and ends exactly where the game puts it")

	G.message("one"); G.frame(); G.message("two\nof two lines"); G.frame()
	check(G.offset() < -46 and G.offset() > -90, "messages one after the other slide together: " .. G.offset())
	G.run(0.5)
	check(G.offset() == 0, "and end in place")
	for i = 1, 10 do G.message("many " .. i) end
	G.frame()
	check(G.offset() == 0 and select(2, G.band(1)):GetAlpha() == 1, "many at once just appear")

	-- Fading.
	G.run(20.6)
	local a = select(2, G.band(1)):GetAlpha()
	check(a > 0 and a < 1 and near(G.band(1):GetAlpha(), a), "after their time messages fade, bands with them")
	G.run(2)
	check(not select(2, G.band(1)):IsShown() and not G.band(1):IsShown(), "until there is nothing on the screen")
	G.touch(G.touchPad(), 300); G.frame(); G.lift(G.touchPad()); G.frame()
	check(select(2, G.band(1)):GetAlpha() == 1 and G.band(1):IsShown() and env.ChatFrame1:GetScrollOffset() == 0, "a tap brings them back")

	-- The window is hidden in the middle of a slide.
	G.message("hidden"); G.frame()
	check(G.offset() < 0, "sliding")
	G.open(3); G.select(3); G.frame()
	check(G.offset() == 0 and select(2, G.band(1)):GetAlpha() == 1, "a window hidden while sliding is left in place")
	G.select(1); G.run(0.5)

	-- Without the slide.
	G.call("SetSlide", false)
	G.message("still"); G.frame()
	check(G.offset() == 0 and select(2, G.band(1)):GetAlpha() == 1, "without the slide messages just appear")
	G.call("SetBack", 0.8); G.run(0.3)
	check(near(priv[middle].color[4], 0.8), "darker bands from the settings")
	G.call("SetHold", 0); G.run(200)
	check(env.ChatFrame1:GetFading() == false and select(2, G.band(1)):GetAlpha() == 1, "always: messages never fade")
	G.call("SetHold", 10); G.run(12)
	check(env.ChatFrame1:GetFading() and not G.band(1):IsShown(), "10 s: they fade again")
	G.fine("messages")
end

-- The finger ----------------------------------------------------------------------------------------
do
	local G = newGame({ before = function(G) for i = 1, 60 do G.message("old " .. i) end end })
	local env, priv = G.env, G.priv
	G.start(); G.run(0.5)
	local pad, jump = G.touchPad(), G.jump()
	check(priv[pad].mouse and priv[pad].strata == "BACKGROUND" and pad:IsShown(), "the finger's frame is under the chat, so links are touched first")
	check(not jump:IsShown(), "no button at the newest message")
	local step = 26 * env.ChatFrame1:GetEffectiveScale()
	G.touch(pad, 300); G.move(300 - 3.5 * step)
	check(env.ChatFrame1:GetScrollOffset() == 3, "finger down: older messages come down, one per line's height")
	G.move(300 - 4.1 * step)
	check(env.ChatFrame1:GetScrollOffset() == 4, "what was left over counts")
	G.move(300 - 2 * step)
	check(env.ChatFrame1:GetScrollOffset() == 2, "finger up: back to newer ones")
	G.frame()
	check(jump:IsShown() and priv[jump].w >= 44 and priv[jump].level > priv[env.ChatFrame1].level, "a button to the newest, big enough for a finger, over the text")
	G.button = false; G.move(0)
	check(env.ChatFrame1:GetScrollOffset() == 2 and not priv[pad].scripts.OnUpdate, "lifted outside the window: it stops")
	local reading = select(2, G.band(1)):GetText()
	G.message("new one"); G.frame(); G.frame()
	check(G.offset() == 0 and select(2, G.band(1)):GetText() == reading, "a new message does not move what you read")
	local icon = G.mine(function(p) return p.parent == jump and p.atlas end)[1]
	check(priv[icon].vertex[3] == 0, "the button turns gold")
	G.script(jump, "OnClick"); G.frame(); G.frame()
	check(env.ChatFrame1:GetScrollOffset() == 0 and select(2, G.band(1)):GetText() == "new one" and not jump:IsShown(), "one tap goes to the newest")
	G.touch(pad, 0); G.move(9000); G.move(-90000)
	check(env.ChatFrame1:GetScrollOffset() == 60, "it stops at the oldest")
	G.lift(pad)
	G.call("SetDrag", false); G.run(0.3)
	check(not pad:IsShown(), "the finger can be turned off")
	G.script(pad, "OnMouseDown", "RightButton")
	check(not priv[pad].scripts.OnUpdate, "only the first finger drags")
	G.fine("the finger")
end

-- Dungeons, combat, whispers, the writing box ---------------------------------------------------------
do
	local G = newGame({ before = function(G) for i = 1, 20 do G.message("old " .. i) end end })
	local env, priv = G.env, G.priv
	G.start(); G.run(0.5)
	G.combat = true
	for i = 1, 6 do
		G.message(SECRET); G.frame()
		check(G.offset() < -20 and near(G.band(1):GetAlpha(), select(2, G.band(1)):GetAlpha()), "hidden text " .. i .. " slides in too, by the height of a line")
		G.run(0.1)
	end
	G.run(0.6)
	check(G.offset() == 0 and rawequal(select(2, G.band(1)):GetText(), SECRET), "hidden text arrives untouched")
	local pad = G.touchPad()
	G.touch(pad, 300); G.move(200); G.move(330); G.lift(pad); G.frame()
	G.run(25)
	check(not G.band(1):IsShown(), "and fades")
	G.fine("a dungeon, in combat")

	-- A whisper opens its own window, in combat, with hidden text.
	G.whisper(); G.message(SECRET, env.ChatFrame11); G.message("hi", env.ChatFrame11)
	G.select(11); G.run(0.5)
	check(select(2, env.ChatFrame11:GetFont()) == 22 and not env.ChatFrame11Background:IsShown() and G.band(1, env.ChatFrame11):IsShown(), "a whisper's own window gets the look")
	G.message(SECRET, env.ChatFrame11); G.frame()
	check(G.offset(env.ChatFrame11) < 0, "and its messages slide")
	G.select(1); G.run(0.5)
	G.whisper(); G.select(11); G.run(0.5); G.select(1); G.run(0.5)
	local before = #G.mine(function() return true end)
	G.whisper(); G.select(11); G.run(0.5)
	check(select(2, env.ChatFrame11:GetFont()) == 22 and #G.mine(function() return true end) == before, "used again for another whisper: dressed again, nothing made twice")
	G.select(1); G.run(0.3)
	G.fine("whispers")

	-- The game sets its own size again.
	local calls = G.fontCalls
	G.run(3)
	check(G.fontCalls == calls, "the text size is not set over and over")
	G.as("blizzard", function() env.ChatFrame1:SetFont("Fonts\\ARIALN.TTF", 18, "") end)
	G.run(0.5)
	check(select(2, env.ChatFrame1:GetFont()) == 22 and G.fontCalls == calls + 1, "the game set its size again: ours comes back once")
	G.as("blizzard", function() env.ChatFrame1Background:Show() end)
	G.run(0.5)
	check(not env.ChatFrame1Background:IsShown(), "and so does the background, if the game shows it")

	-- The writing box.
	local box = env.ChatFrame1EditBox
	G.as("blizzard", function() box:Show(); box:SetText("my words"); box:SetFocus(); box.header:SetTextColor(1, 0.5, 1); env.ChatFrame1EditBoxFocusMid:Show() end)
	G.run(0.5)
	check(near(box:GetScale(), 1.2), "a bigger writing box")
	check(not env.ChatFrame1EditBoxMid:IsShown() and env.ChatFrame1EditBoxFocusMid:GetTexture() == nil, "without the game's frame")
	local line = G.lines(box)[1]
	check(priv[line].gradient and near(priv[line].gradient[3].g, 0.5), "its line has the channel's colour")
	G.as("blizzard", function() box.header:SetTextColor(0.25, 1, 0.25) end); G.run(0.5)
	check(near(priv[line].gradient[3].r, 0.25), "and changes with it")
	check(box:GetText() == "my words" and priv[box].focus, "the words and the keyboard are left alone")
	priv[env.ChatFrame1].bottom = 20
	G.call("SetScale", 1.6); G.run(0.5)
	check(box:GetScale() == 1 and near(env.GeneralDockManager:GetScale(), 1.6), "close to the screen's edge the box stays small")
	G.fine("the writing box")

	-- Another addon made them protected: their size waits for the end of combat.
	G.protected[box], G.protected[env.GeneralDockManager] = true, true
	priv[env.ChatFrame1].bottom = 200
	G.call("SetScale", 1.4); G.run(0.5)
	check(box:GetScale() == 1 and near(env.GeneralDockManager:GetScale(), 1.6), "nothing protected changes in combat")
	G.combat = false; G.run(0.5)
	check(near(box:GetScale(), 1.4) and near(env.GeneralDockManager:GetScale(), 1.4), "it changes after it")
	G.fine("protected frames")
end

-- Off: the game's chat as it was -------------------------------------------------------------------------
do
	local G = newGame({ before = function(G) for i = 1, 20 do G.message("old " .. i) end end })
	local env = G.env
	G.start(); G.run(0.5)
	G.message("sliding"); G.frame()
	G.call("SetOn", false); G.frame()
	checkSame(G.first, G.picture(), "off gives the game's chat back exactly as it was")
	check(G.offset() == 0 and select(2, env.ChatFrame1.visibleLines[1]:GetAlpha(), 1) == 1, "its messages in place")
	check(#G.mine(function(p, o) return p.kind ~= "texture" and p.parent == env.UIParent and o:IsVisible() and next(p.points) end) == 0, "nothing of ours on the screen")
	check(not G.ns.Chat.IsOn() and G.said[#G.said] == nil or G.said[#G.said]:find(G.ns.Locale.enUS.CHAT_OFF, 1, true), "and says so")
	G.message("plain"); G.frame()
	check(G.offset() == 0 and env.ChatFrame1.visibleLines[1]:GetAlpha() == 1 and env.ChatFrame1.visibleLines[1]:GetText() == "plain", "the game's chat goes on by itself")
	G.run(1)
	checkSame(G.first, G.picture(), "and is not touched again")
	G.call("Slash", ""); G.run(0.5)
	check(G.ns.Chat.IsOn() and select(2, env.ChatFrame1:GetFont()) == 22 and G.band(1):IsShown(), "/ft chat puts the look on again")
	G.db.enabled = false; G.call("Refresh"); G.frame()
	checkSame(G.first, G.picture(), "/ft off gives it back too")
	G.db.enabled = true; G.call("Refresh"); G.run(0.5)
	check(select(2, env.ChatFrame1:GetFont()) == 22, "/ft on puts it on")
	G.whisper(); G.select(11); G.run(0.5); G.select(1); G.run(0.3)
	G.saved[1] = 24
	G.call("SetHold", 0); G.call("Slash", "off"); G.frame()
	check(select(2, env.ChatFrame1:GetFont()) == 24 and env.ChatFrame1:GetFading(), "the size chosen in the game's own menu meanwhile is used")
	check(select(2, env.ChatFrame11:GetFont()) == 18, "a whisper window gets its size back")
	G.fine("on and off")
end

-- Off from the start, and other chat addons -----------------------------------------------------------------
do
	local G = newGame({ chat = { on = false } })
	G.start(); G.run(1)
	checkSame(G.first, G.picture(), "off in the settings: the game's chat is never touched")
	check(#G.mine(function() return true end) == 0, "and nothing is made")
	G.fine("off from the start")
	for _, name in ipairs({ "Glass", "Prat-3.0", "BasicChatMods", "NatterForever", "Chattynator", "ElvUI", "ls_Glass" }) do
		local R = newGame({ before = function(R) R.loaded[name] = true end })
		R.start(); R.run(1)
		local ok = same(R.first, R.picture())
		check(ok and not R.ns.Chat.IsOn() and #R.mine(function() return true end) == 0, "with " .. name .. " the chat is left to it")
		R.call("SetOn", true)
		check(R.said[#R.said]:find(name, 1, true), "and says why")
	end
end

-- Our own errors --------------------------------------------------------------------------------------------
do
	-- Each way in is broken in turn: the game's chat must come back and go on.
	local function breaks(name, change, act)
		local G = newGame({ before = function(G) for i = 1, 20 do G.message("old " .. i) end end })
		local env = G.env
		G.start(); G.run(0.5)
		local mend = change(G)
		act(G)
		G.run(0.5)
		check(#G.errors == 1 and G.errors[1]:find("broken on purpose", 1, true), name .. ": the error is passed on, once: " .. table.concat(G.errors, "; "))
		checkSame(G.first, G.picture(), name .. ": the game's look is back")
		check(not G.ns.Chat.IsOn() and G.db.chat.on, name .. ": off for this session only")
		check(#G.said == 1 and G.said[1]:find(G.ns.Locale.enUS.CHAT_FAILED, 1, true), name .. ": one line says so")
		G.message("after"); G.run(0.5)
		check(env.ChatFrame1.visibleLines[1]:GetText() == "after" and env.ChatFrame1.visibleLines[1]:GetAlpha() == 1 and G.offset() == 0, name .. ": the chat goes on")
		G.errors = {}
		mend()
		G.call("SetOn", true); G.run(0.5)
		check(G.ns.Chat.IsOn() and select(2, env.ChatFrame1:GetFont()) == 22, name .. ": it can be tried again")
		G.fine(name)
	end
	local function broken() error("broken on purpose") end
	local function global(key) return function(G)
		local old = G.env[key]
		G.env[key] = broken
		return function() G.env[key] = old end
	end end
	breaks("an error on a new message", function(G)
		local c, old = G.ns.Chat, G.ns.Chat.SlideOffset
		c.SlideOffset = broken
		return function() c.SlideOffset = old end
	end, function(G) G.message("x") end)
	breaks("an error on each picture", global("GetCursorPosition"), function(G) G.touch(G.touchPad(), 300) end)
	breaks("an error with the settings", global("CreateColor"), function(G) G.call("SetBack", 0.1) end)

	-- And while it goes on for the first time.
	local G = newGame()
	G.env.CreateColor = broken
	G.start(); G.run(0.5)
	check(#G.errors == 1 and #G.said == 1, "an error at the start is passed on, once")
	checkSame(G.first, G.picture(), "and leaves the game's chat as it was")
	G.clean("an error at the start")
end

-- An older game without hidden text.
do
	local G = newGame()
	G.env.issecretvalue = nil
	G.start(); G.run(0.5); G.message("x"); G.run(0.5)
	G.fine("without issecretvalue")
end

print(("test_chat: %d/%d checks passed%s"):format(passed, passed + failed, WOW_SRC and " (with Blizzard's own message window)" or ""))
os.exit(failed == 0 and 0 or 1)
