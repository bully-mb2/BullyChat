local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local GetCVar = GetCVar
local hooksecurefunc = hooksecurefunc
local securecallfunction = securecallfunction or function(fn, ...) return fn(...) end

local EditBox = {}
ns.EditBox = EditBox

local function IsIM()
	return GetCVar("chatStyle") == "im"
end

local function ClassicBox()
	local frame = _G.DEFAULT_CHAT_FRAME or _G.ChatFrame1
	return frame and frame.editBox
end

local DISPLAY_DEFAULTS = { inputBorder = "Blizzard", inputPadding = 0, inputTextPadding = 0, inputHeight = 32 }

local function Setting(key)
	local display = ns.Display
	if display and display.Get then
		local value = display:Get(key)
		if value ~= nil then
			return value
		end
	end
	return DISPLAY_DEFAULTS[key]
end

local function InputWindow()
	local layout = ns.Layout
	if not layout then
		return nil
	end
	if layout.GetInputWindow then
		return layout:GetInputWindow()
	end
	return layout:GetActiveWindow()
end

local function HasInput(win)
	local layout = ns.Layout
	if layout and layout.HasInput then
		return layout:HasInput(win)
	end
	return true
end

local ART_SUFFIXES = { "Left", "Mid", "Right" }
local ART_KEYS = { "focusLeft", "focusMid", "focusRight" }

local function SetNativeArtAlpha(box, alpha)
	local name = box:GetName()
	if name then
		for _, suffix in ipairs(ART_SUFFIXES) do
			local texture = _G[name .. suffix]
			if texture and texture.SetAlpha then
				texture:SetAlpha(alpha)
			end
		end
	end
	for _, key in ipairs(ART_KEYS) do
		local texture = box[key]
		if texture and texture.SetAlpha then
			texture:SetAlpha(alpha)
		end
	end
end

local holders = {}
local managed = {}

local function IsRestricted(box)
	box = box or ClassicBox()
	if not box then
		return false
	end
	if issecretvalue(box:GetNumPoints()) or issecretvalue(box:GetRight()) then
		return true
	end
	local header = box.header
	return header ~= nil and issecretvalue(header:GetRight())
end

local function SyncOverlay(box, holder)
	local borders = ns.Borders
	local overlay = borders and borders.GetOverlay and borders:GetOverlay(holder, "input")
	if not overlay then
		return
	end
	local shown = box:IsShown()
	if issecretvalue(shown) then
		shown = true
	end
	local show = holder.custom and holder.active and shown or false
	if overlay:IsShown() ~= show then
		overlay:SetShown(show)
	end
end

local function IsBoxActive(box)
	local util = _G.ChatFrameUtil
	if util and util.GetActiveWindow and util.GetActiveWindow() == box then
		return true
	end
	local focused = box:HasFocus()
	if issecretvalue(focused) then
		return false
	end
	return focused and true or false
end

local function NotifyTyping(holder)
	local want = holder.active and holder.win or nil
	local current = holder.typingWin
	if current and current ~= want and current.SetTyping then
		pcall(current.SetTyping, current, holder, false)
	end
	holder.typingWin = want
	if want and want.SetTyping then
		pcall(want.SetTyping, want, holder, true, holder.chatColor)
	end
end

local function SyncLook(box, holder, force)
	local active = IsBoxActive(box)
	if force or holder.active ~= active then
		holder.active = active
		SetNativeArtAlpha(box, (holder.native and active) and 1 or 0)
		NotifyTyping(holder)
	end
	SyncOverlay(box, holder)
end

local NATIVE_HEIGHT = 32
local NATIVE_HEADER_X = 15
local NATIVE_RIGHT_INSET = 13
local SCROLL_COLUMN_FROM_RIGHT = 8 + 8 + 4
local INPUT_TEXT_GAP = 3
local ART_HEIGHT_SUFFIXES = { "Left", "Mid", "Right" }

local function TextPadding()
	return math.max(0, tonumber(Setting("inputTextPadding")) or 0)
end

local function PadInsets(box)
	local holder = holders[box]
	if not holder or not managed[box] then
		return
	end
	local left, right, top, bottom = box:GetTextInsets()
	if issecretvalue(left) or issecretvalue(right) or issecretvalue(top) or issecretvalue(bottom) then
		return
	end
	if holder.padRight and right == holder.padRight then
		left, right = left - holder.padLeft, holder.baseRight
	elseif right > NATIVE_RIGHT_INSET then
		return
	end
	local pad = TextPadding()
	local column = math.max(0, SCROLL_COLUMN_FROM_RIGHT + INPUT_TEXT_GAP - right)
	holder.padLeft = pad
	holder.baseRight = right
	holder.padRight = right + column + pad
	box:SetTextInsets(left + pad, holder.padRight, top, bottom)
end

local function UnpadInsets(box, holder)
	local padLeft, padRight, baseRight = holder.padLeft, holder.padRight, holder.baseRight
	holder.padLeft, holder.padRight, holder.baseRight = nil, nil, nil
	if not padRight then
		return
	end
	local left, right, top, bottom = box:GetTextInsets()
	if issecretvalue(left) or issecretvalue(right) or issecretvalue(top) or issecretvalue(bottom) then
		return
	end
	if right == padRight then
		box:SetTextInsets(left - padLeft, baseRight, top, bottom)
	end
end

local function SetBoxHeight(box, height, headerX)
	box:SetHeight(height)
	local name = box:GetName()
	for _, suffix in ipairs(ART_HEIGHT_SUFFIXES) do
		local texture = name and _G[name .. suffix]
		if texture then
			texture:SetHeight(height)
		end
	end
	for _, key in ipairs(ART_KEYS) do
		if box[key] then
			box[key]:SetHeight(height)
		end
	end
	if box.header then
		box.header:ClearAllPoints()
		box.header:SetPoint("LEFT", box, "LEFT", headerX, 0)
	end
end

local function TintOverlay(box, holder)
	if not holder.custom or not holder.chatColor or Setting("inputBorderChatColor") == false then
		return
	end
	local borders = ns.Borders
	local overlay = borders and borders.GetOverlay and borders:GetOverlay(holder, "input")
	if not overlay or not overlay.SetBackdropBorderColor then
		return
	end
	local configured = ns.Display and ns.Display:Get("inputBorderColor")
	local alpha = configured and configured.a or 1
	local color = holder.chatColor
	overlay:SetBackdropBorderColor(color.r, color.g, color.b, alpha)
end

local function OnFocusColors(box, info)
	local holder = holders[box]
	if not holder or type(info) ~= "table" then
		return
	end
	local r, g, b = info.r, info.g, info.b
	if type(r) ~= "number" or issecretvalue(r) or issecretvalue(g) or issecretvalue(b) then
		return
	end
	holder.chatColor = { r = r, g = g, b = b }
	TintOverlay(box, holder)
	if holder.active then
		NotifyTyping(holder)
	end
end

local function ApplyBoxText(box, holder)
	if not holder.headerHooked and type(box.UpdateHeader) == "function" then
		holder.headerHooked = true
		hooksecurefunc(box, "UpdateHeader", PadInsets)
		if type(box.SetFocusRegionVertexColors) == "function" then
			hooksecurefunc(box, "SetFocusRegionVertexColors", OnFocusColors)
		end
	end
	local pad = TextPadding()
	SetBoxHeight(box, tonumber(Setting("inputHeight")) or NATIVE_HEIGHT, NATIVE_HEADER_X + pad)
	if holder.padLeft ~= pad then
		PadInsets(box)
	end
end

local function ApplyBoxLook(box)
	local holder = holders[box]
	if not holder then
		holder = {}
		holders[box] = holder
	end
	local borders = ns.Borders
	local native = true
	if borders and borders.Apply and ns.Display then
		local ok, result = pcall(borders.Apply, borders, holder, box, "input")
		if ok and result == false then
			native = false
		end
	end
	holder.custom = (not native) and Setting("inputBorder") ~= "None"
	holder.native = native
	managed[box] = holder
	ApplyBoxText(box, holder)
	TintOverlay(box, holder)
	SyncLook(box, holder, true)
end

local function ReleaseBoxLook(box, holder)
	local borders = ns.Borders
	local overlay = borders and borders.GetOverlay and borders:GetOverlay(holder, "input")
	if overlay then
		overlay:Hide()
	end
	holder.active = false
	holder.win = nil
	NotifyTyping(holder)
	SetNativeArtAlpha(box, 1)
	SetBoxHeight(box, NATIVE_HEIGHT, NATIVE_HEADER_X)
	box:SetHitRectInsets(0, 0, 0, 0)
	UnpadInsets(box, holder)
end

local function CreateDriver()
	local driver = CreateFrame("Frame")
	driver:SetScript("OnUpdate", function()
		for box, holder in pairs(managed) do
			SyncLook(box, holder)
		end
	end)
end

local function HostEditBox(editBox, win)
	local gap = -2 - math.max(0, tonumber(Setting("inputPadding")) or 0)
	editBox:ClearAllPoints()
	editBox:SetPoint("TOPLEFT", win.frame, "BOTTOMLEFT", -5, gap)
	-- TOPRIGHT, not the native RIGHT: ClassicUIForever rewrites RIGHT anchors on chat edit boxes (seen in game).
	editBox:SetPoint("TOPRIGHT", win.scrollBar, "BOTTOMRIGHT", 8, gap)
	editBox:SetHitRectInsets(0, SCROLL_COLUMN_FROM_RIGHT, 0, 0)
	local holder = holders[editBox]
	if not holder then
		holder = {}
		holders[editBox] = holder
	end
	holder.win = win
	ApplyBoxLook(editBox)
end

local function IsHosted(editBox, win)
	local count = editBox:GetNumPoints()
	if issecretvalue(count) then
		return true
	end
	if count ~= 2 then
		return false
	end
	local _, first = editBox:GetPoint(1)
	local _, second = editBox:GetPoint(2)
	return first == win.frame and second == win.scrollBar
end

local function WindowForBox(box)
	local layout = ns.Layout
	if not layout or not box then
		return nil
	end
	if IsIM() then
		local frame = box.chatFrame
		if not frame then
			return nil
		end
		for _, win in ipairs(layout:GetWindows() or {}) do
			for _, tab in ipairs(win.tabs or {}) do
				if tab.frame == frame then
					if HasInput(win) then
						return win
					end
					return InputWindow()
				end
			end
		end
		return nil
	end
	if box == ClassicBox() then
		return InputWindow()
	end
	return nil
end

local function Reapply(box)
	local win = WindowForBox(box)
	if win and not IsHosted(box, win) then
		HostEditBox(box, win)
	end
end

function EditBox:Refresh()
	local layout = ns.Layout
	if not layout then
		return
	end
	local before = managed
	managed = {}
	if IsIM() then
		for _, win in ipairs(layout:GetWindows() or {}) do
			local host = HasInput(win) and win or InputWindow()
			for _, tab in ipairs(win.tabs or {}) do
				local box = tab.frame and tab.frame.editBox
				if box and host then
					HostEditBox(box, host)
				end
			end
		end
	else
		local box = ClassicBox()
		local win = InputWindow()
		if box and win then
			HostEditBox(box, win)
		end
	end
	for box, holder in pairs(before) do
		if not managed[box] then
			ReleaseBoxLook(box, holder)
		end
	end
end

function EditBox:InsertText(text)
	if text == nil or issecretvalue(text) or type(text) ~= "string" or text == "" then
		return false
	end
	local util = _G.ChatFrameUtil
	if not util or not util.InsertLink or IsRestricted() then
		return false
	end
	return securecallfunction(util.InsertLink, text) and true or false
end

local CHAT_OPENING_LINKS = {
	player = true,
	playerCommunity = true,
	playerGM = true,
	BNplayer = true,
	BNplayerCommunity = true,
	channel = true,
}

function EditBox:BlockLinkClick(link, button)
	if type(link) ~= "string" or issecretvalue(link) or button == "RightButton" or IsModifiedClick("CHATLINK") then
		return false
	end
	local linkType = link:match("^[^:]+")
	if not CHAT_OPENING_LINKS[linkType] or not IsRestricted() then
		return false
	end
	ns.Print("the game has locked the chat input, so clicking a name or channel can't open it. Press Enter to type instead.")
	return true
end

function EditBox:Init()
	local layout = ns.Layout
	if not layout then
		ns.Print("Layout is missing, the edit box was not moved.")
		return
	end
	if self.initialised then
		return
	end
	self.initialised = true

	layout:RegisterCallback("TabSelected", function()
		EditBox:Refresh()
	end)
	layout:RegisterCallback("WindowsChanged", function()
		EditBox:Refresh()
	end)

	CreateDriver()
	local display = ns.Display
	if display and display.RegisterCallback then
		display:RegisterCallback(function(key)
			if type(key) ~= "string" or key:find("^input") then
				EditBox:Refresh()
			end
		end)
	end

	local util = _G.ChatFrameUtil
	if util then
		if type(util.ActivateChat) == "function" then
			hooksecurefunc(util, "ActivateChat", function(box)
				if box then
					Reapply(box)
				end
			end)
		end
		if type(util.SetLastActiveWindow) == "function" then
			hooksecurefunc(util, "SetLastActiveWindow", function(box)
				if box then
					Reapply(box)
				end
			end)
		end
	end

	local events = CreateFrame("Frame")
	events:RegisterEvent("CVAR_UPDATE")
	events:SetScript("OnEvent", function(_, _, cvar)
		if not issecretvalue(cvar) and cvar == "chatStyle" then
			EditBox:Refresh()
		end
	end)

	self:Refresh()
end
