local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local GetCVar = GetCVar
local hooksecurefunc = hooksecurefunc
local securecallfunction = securecallfunction or function(fn, ...) return fn(...) end

local EditBox = {}
ns.EditBox = EditBox

local function Enabled(key)
	return not (ns.config and ns.config[key] == false)
end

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

local pendingRestricted = false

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
	local pad = TextPadding()
	local left, right, top, bottom = box:GetTextInsets()
	if issecretvalue(left) or issecretvalue(right) then
		return
	end
	if right > NATIVE_RIGHT_INSET then
		return
	end
	local column = math.max(0, SCROLL_COLUMN_FROM_RIGHT + INPUT_TEXT_GAP - right)
	box:SetTextInsets(left + pad, right + column + pad, top, bottom)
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
	if holder.appliedPad ~= pad then
		if IsRestricted(box) then
			pendingRestricted = true
			return
		end
		holder.appliedPad = pad
		securecallfunction(box.UpdateHeader, box)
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
	if holder.appliedPad ~= nil then
		holder.appliedPad = nil
		if not IsRestricted(box) then
			securecallfunction(box.UpdateHeader, box)
		end
	end
end

local RouteSelectedTab

local RETRY_INTERVAL = 0.5

local function CreateDriver()
	local driver = CreateFrame("Frame")
	local sinceRetry = 0
	driver:SetScript("OnUpdate", function(_, elapsed)
		for box, holder in pairs(managed) do
			SyncLook(box, holder)
		end
		if pendingRestricted then
			sinceRetry = sinceRetry + elapsed
			if sinceRetry >= RETRY_INTERVAL then
				sinceRetry = 0
				if not IsRestricted() then
					pendingRestricted = false
					EditBox:Refresh()
					if RouteSelectedTab then
						RouteSelectedTab()
					end
				end
			end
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

local pendingTab

local function RouteIM(tab)
	local box = tab and tab.frame and tab.frame.editBox
	if not box or not IsIM() or not Enabled("imEnterRouting") then
		return
	end
	local util = _G.ChatFrameUtil
	if not util then
		return
	end
	if util.GetActiveWindow() then
		pendingTab = tab
		return
	end
	pendingTab = nil
	if util.GetLastActiveWindow() ~= box then
		if IsRestricted(box) or IsRestricted() then
			pendingRestricted = true
			return
		end
		securecallfunction(util.SetLastActiveWindow, box)
		if ns.Debug then
			pcall(ns.Debug.Record, ns.Debug, "BullyChat RouteIM", box)
		end
	end
end

local function SelectedTab()
	local layout = ns.Layout
	local win = layout and layout:GetActiveWindow()
	if not win then
		return nil
	end
	for _, tab in ipairs(win.tabs or {}) do
		if tab.id == win.selected then
			return tab
		end
	end
	return nil
end

function RouteSelectedTab()
	local tab = SelectedTab()
	if tab then
		RouteIM(tab)
	end
end

local guardPending = false

local function GuardLastActive(box)
	if guardPending or not IsIM() or not Enabled("imEnterRouting") then
		return
	end
	local util = _G.ChatFrameUtil
	if not util or util.GetActiveWindow() then
		return
	end
	if IsRestricted() then
		pendingRestricted = true
		return
	end
	local tab = SelectedTab()
	local wanted = tab and tab.frame and tab.frame.editBox
	if not wanted or box == wanted then
		return
	end
	guardPending = true
	C_Timer.After(0, function()
		guardPending = false
		RouteSelectedTab()
	end)
end

local function ApplyDefaultChatType(tab)
	if not Enabled("tabChatType") or IsIM() then
		return
	end
	local frame = tab and tab.frame
	local box = ClassicBox()
	local util = _G.ChatFrameUtil
	if not frame or not box or not util or util.GetActiveWindow() then
		return
	end
	if IsRestricted(box) then
		return
	end

	local chatType, channelTarget, tellTarget
	if frame.isTemporary then
		local t = frame.chatType
		if (t == "WHISPER" or t == "BN_WHISPER") and frame.chatTarget then
			chatType = t
			tellTarget = frame.chatTarget
		end
	elseif type(frame.GetDefaultChatTarget) == "function" then
		chatType, channelTarget = securecallfunction(frame.GetDefaultChatTarget, frame)
	end
	if not chatType then
		return
	end

	securecallfunction(box.SetChatType, box, chatType)
	securecallfunction(box.SetStickyType, box, chatType)
	if tellTarget then
		securecallfunction(box.SetTellTarget, box, tellTarget)
	else
		securecallfunction(box.SetChannelTarget, box, channelTarget)
	end
	securecallfunction(box.UpdateHeader, box)
	if ns.Debug then
		pcall(ns.Debug.Record, ns.Debug, "BullyChat ApplyDefaultChatType " .. tostring(chatType), box)
	end
end

function EditBox:InsertText(text)
	if text == nil or issecretvalue(text) or type(text) ~= "string" or text == "" then
		return false
	end
	local util = _G.ChatFrameUtil
	if not util or IsRestricted() then
		return false
	end
	if securecallfunction(util.InsertLink, text) then
		return true
	end
	securecallfunction(util.OpenChat, text)
	return true
end

local CHAT_LINK_TYPES = {
	item = true, spell = true, enchant = true, talent = true, achievement = true, trade = true,
	quest = true, currency = true, instancelock = true, battlepet = true,
}

local function Ask(frame, method, unknown)
	if not frame or type(frame[method]) ~= "function" then
		return false
	end
	local ok, value = pcall(frame[method], frame)
	if not ok or issecretvalue(value) then
		return unknown
	end
	return value and true or false
end

local function LinkTargetElsewhere()
	if Ask(_G.MacroFrameText, "HasFocus", false) then
		return "macro text focused"
	end
	local professions = _G.ProfessionsFrame
	local search = professions and professions.CraftingPage and professions.CraftingPage.RecipeList
		and professions.CraftingPage.RecipeList.SearchBox
	if Ask(search, "HasFocus", false) then
		return "profession search focused"
	end
	local communities = _G.CommunitiesFrame
	if communities and Ask(communities.ChatEditBox, "HasFocus", false) then
		return "communities chat focused"
	end
	if Ask(_G.AuctionHouseFrame, "IsVisible", false) then
		return "auction house open"
	end
	return nil
end

function EditBox:LinkToChat(link, text, button)
	if button ~= "LeftButton" or type(link) ~= "string" or type(text) ~= "string" then
		return false, "not a left click"
	end
	if issecretvalue(link) or issecretvalue(text) then
		return false, "secret link"
	end
	if not IsModifiedClick("CHATLINK") then
		return false, "no chat link modifier (shift)"
	end
	local linkType = link:match("^([^:]+)")
	if not linkType or not CHAT_LINK_TYPES[linkType] then
		return false, "link type " .. tostring(linkType) .. " is left to Blizzard"
	end
	local util = _G.ChatFrameUtil
	if not util or not util.OpenChat then
		return false, "ChatFrameUtil.OpenChat missing"
	end
	local active = util.GetActiveWindow()
	if active and Ask(active, "IsVisible", true) then
		return false, "a chat box is open (" .. tostring(active.GetName and active:GetName()) .. "), Blizzard inserts"
	end
	local elsewhere = LinkTargetElsewhere()
	if elsewhere then
		return false, elsewhere .. ", Blizzard inserts there"
	end
	if IsRestricted() then
		return false, "restricted content: chat cannot be opened from addon code"
	end
	local insert
	if linkType == "item" and C_Item and C_Item.GetItemInfo then
		local ok, _, itemLink = pcall(C_Item.GetItemInfo, text)
		if ok and type(itemLink) == "string" and not issecretvalue(itemLink) then
			insert = itemLink
		end
	end
	if not insert and type(GetFixedLink) == "function" then
		local ok, fixed = pcall(GetFixedLink, text)
		if ok and type(fixed) == "string" and not issecretvalue(fixed) then
			insert = fixed
		end
	end
	insert = insert or text
	securecallfunction(util.OpenChat, insert)
	local opened = util.GetActiveWindow()
	if opened then
		return true, "opened " .. tostring(opened.GetName and opened:GetName()) .. " with the " .. linkType .. " link"
	end
	return true, "OpenChat ran but no chat box is active afterwards"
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

	layout:RegisterCallback("TabSelected", function(win, tab, fromUser)
		EditBox:Refresh()
		if fromUser then
			ApplyDefaultChatType(tab)
			RouteIM(tab)
		end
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
					GuardLastActive(box)
				end
			end)
		end
		if type(util.DeactivateChat) == "function" then
			hooksecurefunc(util, "DeactivateChat", function()
				C_Timer.After(0, function()
					if pendingTab then
						RouteIM(pendingTab)
					else
						GuardLastActive(util.GetLastActiveWindow())
					end
				end)
			end)
		end
	end

	local events = CreateFrame("Frame")
	events:RegisterEvent("CVAR_UPDATE")
	events:SetScript("OnEvent", function(_, _, cvar)
		if not issecretvalue(cvar) and cvar == "chatStyle" then
			EditBox:Refresh()
			RouteSelectedTab()
		end
	end)

	self:Refresh()
	RouteSelectedTab()
	-- Login keeps moving the last active box for a few seconds (seen in game), so it is checked again.
	for _, delay in ipairs({ 2, 6 }) do
		C_Timer.After(delay, function()
			if util and util.GetLastActiveWindow then
				GuardLastActive(util.GetLastActiveWindow())
			end
		end)
	end
end
