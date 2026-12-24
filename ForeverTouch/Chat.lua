-- ForeverTouch: the game's chat with the look of Glass Forever, sized for a finger. Own code: Glass
-- (Mitchel Cabuloy) and Glass Forever 1.3.3 (Nelson Abrantes), both MIT, were read for how they look
-- and for what broke in them; no code or art of theirs is here.
--
-- Glass hides the game's chat and draws every message again. Nearly all its errors on Forever came
-- from that: in dungeons the game hides chat text from addons ("secret" values), and anything an
-- addon changed in the game's chat code then stops working. Here the game's own chat window stays,
-- with its text, links, menus, tabs and writing box; this file only dresses it:
--   * a dark band that fades out behind each message, and no window frame;
--   * new messages slide in from below and fade out later (the window's own fading, sooner);
--   * a finger drags the messages, a tap brings the faded ones back, a big button goes to the newest;
--   * bigger text, tabs and writing box.
-- Rules that keep it from breaking the chat (tests/test_chat.lua checks them):
--   * never write a field on a Blizzard frame or table, never replace or hook a chat function, and
--     never add a message filter (our own data lives in local tables);
--   * of the chat window's Lua methods, call only the ones Blizzard opens to addons as secure
--     (ScrollingMessageFrameSecureMixin in Blizzard_SharedXML/ScrollingMessageFrame.lua) and reads;
--   * never read or compare message text or names; measures may be hidden too, so they are checked;
--   * never open, focus or fill the writing box, send a message, or open a menu or a link;
--   * our frames belong to UIParent, not to the chat window: the game's controller interface walks
--     the window's children and measures them (Blizzard_GamepadSmartNavigation/Utility.lua);
--   * nothing is saved in the game's own chat settings, so turning this off leaves no trace;
--   * any error of ours puts the game's look back for the session (guard).
local _, ns = ...
local Layout = ns.Layout
local L = ns.Locale.For(GetLocale and GetLocale() or "enUS")

local Chat = {}
ns.Chat = Chat

-- Settings and math (no frames, tested outside the game) ------------------------------

Chat.MIN_TEXT, Chat.MAX_TEXT, Chat.TEXT_STEP = 14, 32, 2
Chat.MIN_BACK, Chat.MAX_BACK, Chat.BACK_STEP = 0, 0.9, 0.1
Chat.MIN_SCALE, Chat.MAX_SCALE, Chat.SCALE_STEP = 1, 1.6, 0.1
Chat.HOLDS = { 10, 20, 30, 60, 0 } -- seconds a message stays; 0: always
Chat.BOX_H, Chat.BOX_GAP = 32, 2   -- the writing box hangs this far under the chat (FloatingChatFrame.xml)

Chat.DEFAULTS = {
	on = true,
	text = 22,    -- the game's own is 18 (CHAT_FRAME_DEFAULT_FONT_SIZE), small on a phone
	hold = 20,
	back = 0.4,   -- how dark the bands are
	slide = true,
	drag = true,
	scale = 1.2,  -- tabs and writing box
}
Layout.DEFAULTS.chat = Chat.DEFAULTS

local function number(v, lo, hi, default)
	if type(v) ~= "number" or v ~= v then return default end
	return Layout.Clamp(v, lo, hi)
end

function Chat.Normalize(t)
	local out = Layout.Copy(Chat.DEFAULTS)
	if type(t) ~= "table" then return out end
	for _, k in ipairs({ "on", "slide", "drag" }) do
		if type(t[k]) == "boolean" then out[k] = t[k] end
	end
	out.text = math.floor(number(t.text, Chat.MIN_TEXT, Chat.MAX_TEXT, out.text))
	out.back = number(t.back, Chat.MIN_BACK, Chat.MAX_BACK, out.back)
	out.scale = number(t.scale, Chat.MIN_SCALE, Chat.MAX_SCALE, out.scale)
	for _, s in ipairs(Chat.HOLDS) do
		if t.hold == s then out.hold = s end
	end
	return out
end

-- How far under its place the newest message still is, t from 0 to 1 (fast first, then slower).
function Chat.SlideOffset(from, t)
	if t >= 1 then return 0 end
	local k = 1 - math.max(t, 0)
	return from * k * k * k
end

-- Whole messages a finger moved over (up to older ones is positive), and what is left for later.
function Chat.DragLines(distance, lineHeight)
	if not lineHeight or lineHeight <= 0 then return 0, 0 end
	local n = distance / lineHeight
	n = n >= 0 and math.floor(n) or math.ceil(n)
	return n, distance - n * lineHeight
end

-- The writing box hangs under the chat, so it only grows as far as the screen's edge allows.
function Chat.BoxScale(wanted, bottom)
	if not bottom then return 1 end
	return Layout.Clamp(bottom / (Chat.BOX_H + Chat.BOX_GAP), 1, wanted)
end

-- The look ----------------------------------------------------------------------------

local SLIDE_TIME, FADE_IN_TIME, FADE_OUT_TIME = 0.3, 0.4, 0.8
local MAX_NEW = 3          -- more new messages at once than this (login, /reload) just appear
local GAP = 4              -- between messages, half of it on each side of a band
local PAD = 12             -- a band reaches this far out of the text on both sides
local LEFT_FADE, RIGHT_FADE = 0.12, 0.45 -- the part of a band's width that fades at each end
local JUMP = 44            -- the button to the newest message
local TICK = 0.2           -- seconds between looks at what the game may have changed
local DARK = { 0.067, 0.067, 0.067 }
local GOLD = { 1, 0.82, 0 }
local BOX_BACK, LINE_ALPHA = 0.6, 0.9

-- The chat window's own frame and background (CHAT_FRAME_TEXTURES, FloatingChatFrame.lua:43-64).
-- The game only fades the ones that are shown (FCF_FadeInChatFrame), so hiding them is enough.
local ART = { "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture", "BottomRightTexture",
	"LeftTexture", "RightTexture", "BottomTexture", "TopTexture", "ButtonFrameBackground",
	"ButtonFrameTopLeftTexture", "ButtonFrameBottomLeftTexture", "ButtonFrameTopRightTexture",
	"ButtonFrameBottomRightTexture", "ButtonFrameLeftTexture", "ButtonFrameRightTexture",
	"ButtonFrameBottomTexture", "ButtonFrameTopTexture" }
-- The game shows, hides and tints these itself (FCFTab_UpdateColors, SetFocusRegionsShown), so
-- they lose their picture instead, and get it back later.
local TAB_ART = { "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight",
	"HighlightLeft", "HighlightMiddle", "HighlightRight" }
local BOX_ART = { "Left", "Mid", "Right" }
local BOX_FOCUS_ART = { "FocusLeft", "FocusMid", "FocusRight" }

-- Addons that bring their own chat. With one of them on, the chat is theirs.
local RIVALS = { "Glass", "ls_Glass", "Prat-3.0", "Chattynator", "BasicChatMods", "NatterForever", "ElvUI" }

local db               -- ForeverTouchDB
local driver           -- our frame, whose OnUpdate moves everything
local looks = {}       -- chat window -> what we know and made for it
local order = {}       -- the same, in the order the game made the windows
local tabs, boxes = {}, {} -- a window's tab and writing box, dressed on their own
local undo = {}        -- how to give the game's look back, last change first
local wearing = false
local failed = false   -- one of our own errors turned it off for this session
local since = 0

local function say(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffForeverTouch|r: " .. msg)
end

local function changed()
	if Chat.OnChange then Chat.OnChange() end
end

-- In dungeons the game hides the text from addons, and with it the size of the lines that hold it.
local function secret(v)
	return issecretvalue ~= nil and issecretvalue(v)
end

local function rival()
	local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
	if not loaded then return nil end
	for _, name in ipairs(RIVALS) do
		if loaded(name) then return name end
	end
end

local function active()
	return db ~= nil and db.enabled and db.chat.on and not failed and not rival()
end

-- The chat has no protected parts in Blizzard's source. This is a safety net in case another addon
-- puts one inside: then its size waits for the end of combat.
local function blocked(frame)
	return InCombatLockdown() and frame:IsProtected()
end

local takeOff

-- Runs our code. If it fails, the game's look comes back until the next /reload (or until the
-- player turns the look on again), and the chat itself goes on.
local function guard(fn, ...)
	if failed then return end
	local ok, err = pcall(fn, ...)
	if ok then return end
	failed = true
	pcall(takeOff)
	-- Later: a message added while the window is being drawn would not show.
	C_Timer.After(0, function() say(L.CHAT_FAILED); changed() end)
	local handler = geterrorhandler and geterrorhandler()
	if handler then handler(err) end
end

local function onUndo(fn) undo[#undo + 1] = fn end

local function putAway(region)
	if not region or not region:IsShown() then return false end
	region:Hide()
	return true
end

local function takePicture(region, tiled)
	if not region then return end
	local atlas, file = region:GetAtlas(), region:GetTexture()
	onUndo(function()
		if atlas then
			region:SetAtlas(atlas)
		elseif tiled then
			region:SetTexture(file, "REPEAT")
		else
			region:SetTexture(file)
		end
	end)
	region:SetTexture(nil)
end

local function color(tex, side, c, a)
	tex:SetColorTexture(1, 1, 1, 1)
	local full, clear = CreateColor(c[1], c[2], c[3], a), CreateColor(c[1], c[2], c[3], 0)
	if side == "LEFT" then
		tex:SetGradient("HORIZONTAL", clear, full)
	else
		tex:SetGradient("HORIZONTAL", full, clear)
	end
end

-- A band: solid in the middle, fading out at both ends. width is the band's.
local function paintBand(b, width, a)
	b.left:SetWidth(width * LEFT_FADE)
	b.right:SetWidth(width * RIGHT_FADE)
	color(b.left, "LEFT", DARK, a)
	color(b.right, "RIGHT", DARK, a)
	b.middle:SetColorTexture(DARK[1], DARK[2], DARK[3], a)
end

local function makeBand(parent, layer)
	local b = {}
	for _, k in ipairs({ "left", "middle", "right" }) do b[k] = parent:CreateTexture(nil, layer) end
	b.left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
	b.left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
	b.right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
	b.right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
	b.middle:SetPoint("TOPLEFT", b.left, "TOPRIGHT", 0, 0)
	b.middle:SetPoint("BOTTOMRIGHT", b.right, "BOTTOMLEFT", 0, 0)
	return b
end

-- A thin line, bright in the middle and fading to both ends (under a tab, under the writing box).
local function makeLine(parent, inset, y, height)
	local line = { left = parent:CreateTexture(nil, "OVERLAY"), right = parent:CreateTexture(nil, "OVERLAY") }
	line.left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", inset, y)
	line.left:SetPoint("BOTTOMRIGHT", parent, "BOTTOM", 0, y)
	line.right:SetPoint("BOTTOMLEFT", parent, "BOTTOM", 0, y)
	line.right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, y)
	for _, t in pairs(line) do t:SetHeight(height) end
	return line
end

local function paintLine(line, c)
	color(line.left, "LEFT", c, LINE_ALPHA)
	color(line.right, "RIGHT", c, LINE_ALPHA)
end

local function showLine(line, on)
	line.left:SetShown(on)
	line.right:SetShown(on)
end

-- The messages ------------------------------------------------------------------------

-- The game hangs its lines one on top of the other from the newest, so moving the first moves
-- them all, and the bands with them. Where the game puts it is 0.
local function moveLines(look, y)
	local first = look.frame.visibleLines[1]
	if first then first:SetPoint("BOTTOMLEFT", look.frame, "BOTTOMLEFT", 0, y) end
end

local function sliding(look, now)
	if not look.slideAt then return 0 end
	return Chat.SlideOffset(look.slideFrom, (now - look.slideAt) / SLIDE_TIME)
end

-- Everything in its place at once: the end of a slide, or a window that was hidden in the middle.
local function settle(look)
	if look.slideAt then
		look.slideAt = nil
		moveLines(look, 0)
	end
	if next(look.fresh) then
		for _, line in ipairs(look.frame.visibleLines) do
			if line.messageInfo and look.fresh[line.messageInfo] then line:SetAlpha(1) end
		end
		look.fresh = {}
	end
end

-- Messages newer than look.newest start one line lower and invisible. Their text is never looked
-- at: a line's messageInfo is only compared as the same table or another one.
local function startSlide(look, now)
	local lines, rise, fresh = look.frame.visibleLines, sliding(look, now), {}
	for i, line in ipairs(lines) do
		local info = line.messageInfo
		if not info or info == look.newest then break end
		if i > MAX_NEW or now - (info.timestamp or 0) > 1 then return settle(look) end
		local h = line:GetHeight()
		if secret(h) or not h or h <= 0 then h = line:GetLineHeight() end
		if secret(h) or not h then h = db.chat.text end
		rise = rise + h + GAP
		fresh[#fresh + 1] = info
	end
	if #fresh == 0 then return end
	for _, info in ipairs(fresh) do look.fresh[info] = now end
	look.slideFrom, look.slideAt, look.freshUntil = rise, now, now + FADE_IN_TIME
	moveLines(look, -rise)
end

local function lineAlpha(line)
	local shown, a = line:IsShown(), line:GetAlpha()
	if secret(shown) or secret(a) then return 1 end
	return shown and a or 0
end

local function moveOn(look, now)
	if look.slideAt then
		if now - look.slideAt >= SLIDE_TIME then
			look.slideAt = nil
			moveLines(look, 0)
		else
			moveLines(look, -sliding(look, now))
		end
	end
	local fading = next(look.fresh) ~= nil
	for _, line in ipairs(look.frame.visibleLines) do
		local info = line.messageInfo
		local at = fading and info and look.fresh[info]
		if at then
			local t = (now - at) / FADE_IN_TIME
			line:SetAlpha(t < 1 and math.max(t, 0) or 1)
		end
		-- The band follows its line: how faded it is, and whether there is one.
		local b = look.bands[line]
		local a = b and info and lineAlpha(line) or 0
		if b and b.alpha ~= a then
			b.alpha = a
			b:SetAlpha(a)
			b:SetShown(a > 0)
		end
	end
	if fading and now >= look.freshUntil then look.fresh = {} end
end

local function bandFor(look, line)
	local b = look.bands[line]
	if not b then
		b = CreateFrame("Frame", nil, look.holder)
		b.parts = makeBand(b, "BACKGROUND")
		b:SetPoint("TOPLEFT", line, "TOPLEFT", -PAD, GAP / 2)
		b:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", PAD, -GAP / 2)
		look.bands[line] = b
	end
	return b
end

-- Paints a window's bands: new ones, or all of them when the setting or the width changed.
local function paint(look)
	local width = look.frame:GetWidth()
	if secret(width) then return end
	local all = look.back ~= db.chat.back or look.width ~= width
	look.back, look.width = db.chat.back, width
	for _, b in pairs(look.bands) do
		if all or not b.painted then
			b.painted = true
			paintBand(b.parts, width + 2 * PAD, db.chat.back)
		end
	end
end

-- After the game draws a window's lines again: a new message, a scroll, another size.
local function onRefreshed(look)
	if not wearing then return end
	local frame = look.frame
	local lines, history = frame.visibleLines, frame.historyBuffer
	if not lines or not history then return end
	local now = GetTime()
	local newest, bottom = history:GetEntryAtIndex(1), frame:GetScrollOffset() == 0
	if newest ~= look.newest then
		if bottom and look.newest and db.chat.slide and frame:IsVisible()
			and frame:GetInsertMode() == SCROLLING_MESSAGE_FRAME_INSERT_MODE_BOTTOM then
			startSlide(look, now)
		end
		look.unread = not bottom
		look.newest = newest
	end
	if bottom then look.unread = false elseif look.slideAt then settle(look) end
	local used = {}
	for _, line in ipairs(lines) do
		used[line] = true
		bandFor(look, line)
	end
	-- The game keeps the lines it does not need for later (another text size, a smaller window).
	for line, b in pairs(look.bands) do
		if not used[line] then
			b.alpha = 0
			b:Hide()
		end
	end
	paint(look)
	moveOn(look, now)
end

-- The finger --------------------------------------------------------------------------

local function dragOn(look)
	if not IsMouseButtonDown("LeftButton") then
		look.touch:SetScript("OnUpdate", nil)
		return
	end
	local _, y = GetCursorPosition()
	local s = look.frame:GetEffectiveScale()
	local first = look.frame.visibleLines[1]
	local height = first and first:GetLineHeight()
	if secret(height) or not height or height <= 0 then height = db.chat.text end
	-- The finger going down brings older messages down with it.
	local n, rest = Chat.DragLines((look.dragY - y) / s, height + GAP)
	if n ~= 0 then
		look.dragY = y + rest * s
		look.frame:ScrollByAmount(n)
	end
end

local function makeTouch(look)
	-- Under the chat window, as the game's own "click anywhere" button is, so links keep their taps.
	local t = CreateFrame("Frame", nil, UIParent)
	t:SetFrameStrata("BACKGROUND")
	t:SetAllPoints(look.frame)
	t:EnableMouse(true)
	t:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then return end
		guard(function()
			look.frame:ResetAllFadeTimes() -- the faded messages come back
			look.dragY = select(2, GetCursorPosition())
			t:SetScript("OnUpdate", function() guard(dragOn, look) end)
		end)
	end)
	t:SetScript("OnMouseUp", function() t:SetScript("OnUpdate", nil) end)
	t:Hide()
	return t
end

local function makeJump(look)
	local b = CreateFrame("Button", nil, UIParent)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(look.frame:GetFrameLevel() + 20) -- over the messages
	b:SetSize(JUMP, JUMP)
	b:SetPoint("BOTTOMRIGHT", look.frame, "BOTTOMRIGHT", -4, 4)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
	bg:SetVertexColor(DARK[1], DARK[2], DARK[3], 0.85)
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("CENTER", b, "CENTER", 0, 0)
	icon:SetAtlas("minimal-scrollbar-arrow-returntobottom") -- the chat's own arrow
	icon:SetSize(26, 23)
	b.icon = icon
	b:SetScript("OnClick", function() guard(function() look.frame:ScrollToBottom() end) end)
	b:Hide()
	return b
end

-- Dressing and undressing -------------------------------------------------------------

-- The window's own frame. The first time a part is hidden it is noted, to show it again later.
local function hideArt(look)
	for _, region in ipairs(look.art) do
		if putAway(region) then look.hidden[region] = true end
	end
end

-- What the settings change in a window. The game sets its own text size again now and then
-- (UPDATE_CHAT_WINDOWS), so each value is set when it is not the one we left there.
local function fit(look)
	local frame, c = look.frame, db.chat
	local file, size, flags = frame:GetFont()
	if file and (look.text ~= c.text or look.size ~= size) then
		frame:SetFont(file, c.text, flags)
		look.text, look.size = c.text, select(2, frame:GetFont())
	end
	if not look.spacing or look.spacing ~= frame:GetSpacing() then
		frame:SetSpacing(GAP)
		look.spacing = frame:GetSpacing()
	end
	if frame:GetFadeDuration() ~= FADE_OUT_TIME then frame:SetFadeDuration(FADE_OUT_TIME) end
	if c.hold > 0 and frame:GetTimeVisible() ~= c.hold then frame:SetTimeVisible(c.hold) end
	-- The game stops the fading itself while its controller interface is on the chat, so it is only
	-- touched for "always", and put back once after it.
	if c.hold == 0 then
		if frame:GetFading() then frame:SetFading(false) end
	elseif look.always then
		frame:SetFading(true)
	end
	look.always = c.hold == 0
end

local function newLook(frame, name)
	local look = { frame = frame, bands = {}, fresh = {}, art = {}, hidden = {} }
	for _, k in ipairs(ART) do look.art[#look.art + 1] = _G[name .. k] end
	-- Cut at the window's edges, as the game cuts its lines: messages come in from under the edge.
	local holder = CreateFrame("Frame", nil, UIParent)
	holder:SetFrameStrata("BACKGROUND")
	holder:SetClipsChildren(true)
	holder:SetPoint("TOPLEFT", frame, "TOPLEFT", -PAD, 0)
	holder:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", PAD, -GAP / 2)
	holder:Hide()
	look.holder = holder
	look.touch = makeTouch(look)
	look.jump = makeJump(look)
	-- The one place where our code runs inside the game's drawing. The game made it for addons: it
	-- calls each function on its own, so an error or a taint of ours stays out of the chat.
	frame:AddOnDisplayRefreshedCallback(function() guard(onRefreshed, look) end)
	return look
end

local function dressWindow(frame, name)
	local look = looks[frame]
	if not look then
		look = newLook(frame, name)
		looks[frame] = look
		order[#order + 1] = look
	end
	if look.on then return end
	look.on = true
	onUndo(function()
		look.on, look.text, look.size, look.spacing, look.always, look.newest, look.unread = false, nil, nil, nil, nil, nil, false
		settle(look)
		look.holder:Hide()
		look.touch:Hide()
		look.jump:Hide()
		frame:ResetAllFadeTimes()
	end)
	onUndo(function()
		for region in pairs(look.hidden) do region:Show() end
		look.hidden = {}
	end)
	hideArt(look)
	local file, size, flags = frame:GetFont()
	local spacing, visible, duration = frame:GetSpacing(), frame:GetTimeVisible(), frame:GetFadeDuration()
	onUndo(function()
		-- The size the player has in the game's own chat menu, else the one we found. Whisper
		-- windows, opened as needed, are not in that menu's list.
		local id = frame:GetID()
		local saved = id <= Constants.ChatFrameConstants.MaxChatWindows and select(2, GetChatWindowInfo(id))
		if file then frame:SetFont(file, saved and saved > 0 and saved or size, flags) end
		frame:SetSpacing(spacing or 0)
		frame:SetTimeVisible(visible)
		frame:SetFadeDuration(duration)
		if look.always then frame:SetFading(true) end
	end)
	fit(look)
	frame:ResetAllFadeTimes() -- draws the lines again, which gives them their bands
end

local function dressTab(frame, name)
	local tab = _G[name .. "Tab"]
	if not tab then return end
	local t = tabs[tab]
	if not t then
		t = { line = makeLine(tab, 8, 2, 2), frame = frame }
		paintLine(t.line, GOLD)
		tabs[tab] = t
	end
	if t.on then return end
	t.on = true
	onUndo(function() t.on, t.lit = false, nil; showLine(t.line, false) end)
	for _, k in ipairs(TAB_ART) do takePicture(tab[k], k:find("Middle") ~= nil) end
end

local function dressBox(frame, name)
	local box = _G[name .. "EditBox"]
	if not box then return end
	local e = boxes[box]
	if not e then
		e = { frame = frame, band = makeBand(box, "BACKGROUND"), line = makeLine(box, 4, 3, 2) }
		boxes[box] = e
	end
	if e.on then return end
	e.on = true
	for _, t in pairs(e.band) do t:Show() end
	showLine(e.line, true)
	local before = box:GetScale()
	onUndo(function()
		e.on = false
		for _, t in pairs(e.band) do t:Hide() end
		showLine(e.line, false)
		if not blocked(box) then box:SetScale(before) end
	end)
	for _, k in ipairs(BOX_ART) do
		local region = _G[name .. "EditBox" .. k]
		if putAway(region) then onUndo(function() region:Show() end) end
	end
	for _, k in ipairs(BOX_FOCUS_ART) do takePicture(_G[name .. "EditBox" .. k], k == "FocusMid") end
end

-- Every window in use, whisper windows opened later included (the game makes ten and hides most).
-- The combat log keeps the game's look, as it has its own row of filters, but not its tab.
local function dressAll()
	for _, name in ipairs(CHAT_FRAMES) do
		local frame, tab = _G[name], _G[name .. "Tab"]
		if frame and (frame:IsShown() or tab and tab:IsShown()) then
			if frame ~= _G.ChatFrame2 then dressWindow(frame, name) end
			dressTab(frame, name)
			dressBox(frame, name)
		end
	end
end

-- What the game may have changed since the last look, and what depends on the settings.
local function tick()
	dressAll()
	local dock = _G.GeneralDockManager
	if dock and not blocked(dock) and math.abs(dock:GetScale() - db.chat.scale) > 0.01 then dock:SetScale(db.chat.scale) end
	for _, look in ipairs(order) do
		if look.frame:IsVisible() then
			hideArt(look)
			fit(look)
			paint(look)
		end
	end
	for _, t in pairs(tabs) do
		-- Of the windows in the chat, the game shows only the one whose tab is chosen.
		local lit = t.frame:IsShown() and true or false
		if t.lit ~= lit then
			t.lit = lit
			showLine(t.line, lit)
		end
	end
	for box, e in pairs(boxes) do
		if box:IsShown() then
			-- The line under the box has the colour of the channel you write in.
			local r, g, b = 1, 1, 1
			if box.header then r, g, b = box.header:GetTextColor() end
			if secret(r) or not r then r, g, b = 1, 1, 1 end
			if e.r ~= r or e.g ~= g or e.b ~= b then
				e.r, e.g, e.b = r, g, b
				paintLine(e.line, { r, g, b })
			end
			local width = box:GetWidth()
			if not secret(width) and e.width ~= width then
				e.width = width
				paintBand(e.band, width, BOX_BACK)
			end
			if not blocked(box) then
				local bottom = e.frame:GetBottom()
				if secret(bottom) then bottom = nil end
				if bottom then bottom = bottom * e.frame:GetEffectiveScale() / UIParent:GetEffectiveScale() end
				local s = Chat.BoxScale(db.chat.scale, bottom)
				if math.abs(box:GetScale() - s) > 0.01 then box:SetScale(s) end
			end
		end
	end
end

local function onUpdate(elapsed)
	since = since + elapsed
	if since >= TICK then
		since = 0
		tick()
	end
	local now = GetTime()
	for _, look in ipairs(order) do
		local visible = look.on and look.frame:IsVisible() and true or false
		if look.visible ~= visible then
			look.visible = visible
			look.holder:SetShown(visible)
			if not visible then settle(look) end
		end
		look.touch:SetShown(visible and db.chat.drag)
		if visible then moveOn(look, now) end
		local up = visible and look.frame:GetScrollOffset() > 0
		look.jump:SetShown(up)
		if up and look.jump.lit ~= look.unread then
			look.jump.lit = look.unread
			-- Gold when something new came in below.
			local c = look.unread and GOLD or { 1, 1, 1 }
			look.jump.icon:SetVertexColor(c[1], c[2], c[3], 1)
		end
	end
end

local function putOn()
	if wearing then return end
	wearing = true
	local dock = _G.GeneralDockManager
	if dock then
		local before = dock:GetScale()
		onUndo(function() if not blocked(dock) then dock:SetScale(before) end end)
	end
	driver = driver or CreateFrame("Frame", nil, UIParent)
	driver:SetScript("OnUpdate", function(_, elapsed) guard(onUpdate, elapsed) end)
	since = 0
	tick()
end

-- Gives everything back, last change first. Each step runs on its own, so one that fails does not
-- keep the others from running.
function takeOff()
	if not wearing then return end
	wearing = false
	if driver then driver:SetScript("OnUpdate", nil) end
	local steps = undo
	undo = {}
	local problem
	for i = #steps, 1, -1 do
		local ok, err = pcall(steps[i])
		if not ok then problem = problem or err end
	end
	for _, look in ipairs(order) do look.visible = nil end
	if problem then error(problem, 0) end
end

-- Puts the look on, off or up to date with the settings.
function Chat.Refresh()
	if not db or not _G.CHAT_FRAMES then return end
	if not active() then
		local ok, err = pcall(takeOff)
		local handler = not ok and geterrorhandler and geterrorhandler()
		if handler then handler(err) end
		return
	end
	if wearing then guard(tick) else guard(putOn) end
end

-- Core.lua calls this once the settings are loaded, out of combat.
function Chat.Start(settings)
	db = settings
	Chat.Refresh()
end

-- Settings shared by /ft chat and the editor window's Chat tab --------------------------

function Chat.Settings()
	return db and db.chat or Chat.DEFAULTS
end

-- Whether the look is on: not after an error of ours, nor with another chat addon.
function Chat.IsOn()
	return Chat.Settings().on and not failed and not rival()
end

local function set(key, value)
	if not db then return end
	db.chat[key] = value
	Chat.Refresh()
	changed()
end

function Chat.SetOn(on)
	if not db then return end
	failed = false -- turning it on again is also how to try again after an error
	set("on", on and true or false)
	local other = on and rival()
	if other then say(L.CHAT_RIVAL:format(other)) else say(on and L.CHAT_ON or L.CHAT_OFF) end
end

function Chat.SetText(v) set("text", math.floor(Layout.Clamp(v, Chat.MIN_TEXT, Chat.MAX_TEXT))) end
function Chat.SetBack(v) set("back", Layout.Clamp(v, Chat.MIN_BACK, Chat.MAX_BACK)) end
function Chat.SetScale(v) set("scale", Layout.Clamp(v, Chat.MIN_SCALE, Chat.MAX_SCALE)) end
function Chat.SetHold(v) set("hold", v) end
function Chat.SetSlide(on) set("slide", on and true or false) end
function Chat.SetDrag(on) set("drag", on and true or false) end

-- /ft chat: this look or the game's own chat.
function Chat.Slash(arg)
	local on = not Chat.IsOn()
	if arg == "on" or arg == "off" then on = arg == "on" end
	Chat.SetOn(on)
end

return ns
