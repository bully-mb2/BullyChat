local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end
local hooksecurefunc = hooksecurefunc
local InCombatLockdown = InCombatLockdown
local pcall = pcall
local tostring = tostring
local type = type
local time = time
local GetTime = GetTime
local math = math
local _G = _G

local Source = {}
ns.Source = Source

local sinks = {}
local hookedIDs = {}
local hookedFrames = {}
local callbacks = {}
local pendingHolder = {}
local holder
local initialised = false
local hidden = false
local hideRequested = false
local hidePending = false
local tabsPending = false

local function GetMaxChatWindows()
	local constants = Constants and Constants.ChatFrameConstants
	return (constants and constants.MaxChatWindows) or NUM_CHAT_WINDOWS or 10
end

local function IsCombatLogFrame(frame, id)
	if IsCombatLog then
		return IsCombatLog(frame) and true or false
	end
	return id == 2
end

local function ProbeSecret(text)
	local stats = ns.stats
	stats.secretLines = stats.secretLines + 1
	if stats.secretConcat ~= nil then
		return
	end
	local ok, err = pcall(function()
		local s = "[00:00] " .. text
		return s
	end)
	stats.secretConcat = ok and true or false
	stats.secretConcatError = ok and nil or tostring(err)
end

local function Fire(event, ...)
	local list = callbacks[event]
	if not list then
		return
	end
	for i = 1, #list do
		local ok, err = pcall(list[i], ...)
		if not ok then
			geterrorhandler()(err)
		end
	end
end

local function OnAddMessage(frame, text, r, g, b, chatTypeID, accessID, typeID)
	local stats = ns.stats
	stats.mirrored = stats.mirrored + 1
	if issecretvalue(text) then
		ProbeSecret(text)
	end
	local sink = sinks[frame:GetID()]
	if sink then
		local ok, err = pcall(sink, text, r, g, b, chatTypeID, accessID, typeID, nil)
		if not ok then
			geterrorhandler()(err)
		end
	end
	if callbacks.Line then
		Fire("Line", frame:GetID(), text, r, g, b, chatTypeID)
	end
end

local function OnRemoveMessages(frame, predicate)
	if type(predicate) ~= "function" then
		return
	end
	Fire("MessagesRemoved", frame:GetID(), function(text, r, g, b, chatTypeID, accessID, lineID, ...)
		if issecretvalue(chatTypeID) or issecretvalue(accessID) or issecretvalue(lineID) then
			return false
		end
		return predicate(text, r, g, b, chatTypeID, accessID, lineID, ...)
	end)
end

local function MatchAll()
	return true
end

local function OnClear(frame)
	Fire("MessagesRemoved", frame:GetID(), MatchAll)
end

local function HookFrame(frame)
	if hookedFrames[frame] then
		return
	end
	hookedFrames[frame] = true
	hooksecurefunc(frame, "AddMessage", OnAddMessage)
	hooksecurefunc(frame, "RemoveMessagesByPredicate", OnRemoveMessages)
	hooksecurefunc(frame, "Clear", OnClear)
	local id = frame:GetID()
	for _, known in ipairs(hookedIDs) do
		if known == id then
			return
		end
	end
	hookedIDs[#hookedIDs + 1] = id
end

local function NotifyTabsChanged()
	if tabsPending then
		return
	end
	tabsPending = true
	C_Timer.After(0, function()
		tabsPending = false
		Fire("TabsChanged")
	end)
end

local function CollectHideTargets()
	local targets = {}
	local function Add(frame)
		if frame and frame.SetParent then
			targets[#targets + 1] = frame
		end
	end

	for _, id in ipairs(hookedIDs) do
		Add(_G["ChatFrame" .. id])
	end
	for id = 1, GetMaxChatWindows() do
		local frame = _G["ChatFrame" .. id]
		if not (frame and IsCombatLogFrame(frame, id)) then
			Add(_G["ChatFrame" .. id .. "Tab"])
		end
	end
	Add(_G.GeneralDockManager)
	Add(_G.ChatFrameMenuButton)
	Add(_G.ChatFrameChannelButton)
	Add(_G.ChatFrameToggleVoiceDeafenButton)
	Add(_G.ChatFrameToggleVoiceMuteButton)
	Add(_G.QuickJoinToastButton)
	Add(_G.TextToSpeechButtonFrame)
	return targets
end

local eventFrame = CreateFrame("Frame")
local ApplyHolder

local function DeferApply()
	hidePending = true
	eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function SendToHolder(frame)
	frame:SetParent(holder)
	local tab = _G[frame:GetName() .. "Tab"]
	if tab then
		tab:SetParent(holder)
	end
end

local function HideUndockedTabs()
	for _, id in ipairs(hookedIDs) do
		local frame = _G["ChatFrame" .. id]
		local tab = _G["ChatFrame" .. id .. "Tab"]
		if frame and tab and not frame.isDocked and tab:GetParent() ~= holder then
			tab:SetParent(holder)
		end
	end
end

ApplyHolder = function()
	if InCombatLockdown() then
		DeferApply()
		return
	end
	hidePending = false
	if not holder then
		holder = CreateFrame("Frame", nil, UIParent)
		holder:Hide()
	end
	if not hidden then
		for _, frame in ipairs(CollectHideTargets()) do
			frame:SetParent(holder)
		end
		hidden = true
	end
	for frame in pairs(pendingHolder) do
		SendToHolder(frame)
		pendingHolder[frame] = nil
	end
	HideUndockedTabs()
end

eventFrame:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if hidePending then
			ApplyHolder()
			if not hidePending then
				self:UnregisterEvent("PLAYER_REGEN_ENABLED")
			end
		else
			self:UnregisterEvent("PLAYER_REGEN_ENABLED")
		end
	elseif event == "UPDATE_CHAT_WINDOWS" then
		NotifyTabsChanged()
	end
end)

local function OnTabSetChanged()
	if initialised and hideRequested then
		if holder and not InCombatLockdown() then
			HideUndockedTabs()
		else
			DeferApply()
		end
	end
	NotifyTabsChanged()
end

local function OnTemporaryWindowType(chatFrame)
	if not chatFrame or not chatFrame.GetID then
		return
	end
	HookFrame(chatFrame)
	if hideRequested and holder and not InCombatLockdown() then
		SendToHolder(chatFrame)
	else
		pendingHolder[chatFrame] = true
		if hideRequested then
			DeferApply()
		end
	end
	NotifyTabsChanged()
end

local function OnAlertFlash(chatFrame, on)
	if chatFrame and chatFrame.GetID then
		Fire("AlertFlash", chatFrame:GetID(), on)
	end
end

local tabSetFunctions = {
	"FCF_SetWindowName",
	"FCF_OpenNewWindow",
	"FCF_OpenTemporaryWindow",
	"FCF_Close",
	"FCF_PopInWindow",
	"FCF_DockFrame",
	"FCF_UnDockFrame",
	"FCFDock_AddChatFrame",
	"FCFDock_RemoveChatFrame",
	"FCF_ResetChatWindows",
}

function Source:Init()
	if initialised then
		return
	end
	initialised = true

	for id = 1, GetMaxChatWindows() do
		local frame = _G["ChatFrame" .. id]
		if frame and not IsCombatLogFrame(frame, id) then
			HookFrame(frame)
		end
	end

	if type(_G.FCF_SetTemporaryWindowType) == "function" then
		hooksecurefunc("FCF_SetTemporaryWindowType", OnTemporaryWindowType)
	end
	for _, name in ipairs(tabSetFunctions) do
		if type(_G[name]) == "function" then
			hooksecurefunc(name, OnTabSetChanged)
		end
	end
	if type(_G.FCF_StartAlertFlash) == "function" then
		hooksecurefunc("FCF_StartAlertFlash", function(chatFrame) OnAlertFlash(chatFrame, true) end)
	end
	if type(_G.FCF_StopAlertFlash) == "function" then
		hooksecurefunc("FCF_StopAlertFlash", function(chatFrame) OnAlertFlash(chatFrame, false) end)
	end
	eventFrame:RegisterEvent("UPDATE_CHAT_WINDOWS")
end

function Source:HideNative()
	hideRequested = true
	ApplyHolder()
end

function Source:RegisterSink(chatFrameID, sink)
	sinks[chatFrameID] = sink
end

function Source:Inject(chatFrameID, text, r, g, b, chatTypeID)
	local sink = sinks[chatFrameID]
	if not sink then
		return false
	end
	sink(text, r, g, b, chatTypeID, nil, nil, nil)
	return true
end

function Source:RegisterCallback(event, fn)
	local list = callbacks[event]
	if not list then
		list = {}
		callbacks[event] = list
	end
	list[#list + 1] = fn
end

local function WindowName(id, frame)
	local name = FCF_GetChatWindowInfo and FCF_GetChatWindowInfo(id)
	if issecretvalue(name) or (type(name) == "string" and name ~= "") then
		return name
	end
	if type(frame.name) == "string" and frame.name ~= "" then
		return frame.name
	end
	return "Chat " .. id
end

local function Descriptor(frame, id)
	local isCombatLog = IsCombatLogFrame(frame, id)
	if not isCombatLog then
		HookFrame(frame)
	end
	return {
		id = id,
		name = WindowName(id, frame),
		frame = frame,
		isCombatLog = isCombatLog,
		isTemporary = frame.isTemporary and true or false,
	}
end

function Source:GetTabs()
	local tabs = {}
	local seen = {}

	local dock = _G.GENERAL_CHAT_DOCK
	local docked = dock and FCFDock_GetChatFrames and FCFDock_GetChatFrames(dock)
	if docked then
		for _, frame in ipairs(docked) do
			local id = frame:GetID()
			if not seen[id] then
				seen[id] = true
				tabs[#tabs + 1] = Descriptor(frame, id)
			end
		end
	end

	local maxWindows = GetMaxChatWindows()
	local id = 1
	while id <= maxWindows or _G["ChatFrame" .. id] do
		local frame = _G["ChatFrame" .. id]
		if frame and not seen[id] and not frame.isDocked and not IsCombatLogFrame(frame, id) then
			local shown = select(7, FCF_GetChatWindowInfo(id))
			if shown then
				seen[id] = true
				tabs[#tabs + 1] = Descriptor(frame, id)
			end
		end
		id = id + 1
	end

	return tabs
end

local function EntryWhen(timestamp)
	if type(timestamp) ~= "number" or issecretvalue(timestamp) then
		return nil
	end
	return math.floor(time() - (GetTime() - timestamp) + 0.5)
end

function Source:Backfill(chatFrameID, sink)
	local frame = _G["ChatFrame" .. chatFrameID]
	if not frame then
		return
	end

	if frame.ForEachMessage then
		local entries = {}
		frame:ForEachMessage(function(entry)
			entries[#entries + 1] = entry
		end)
		for i = #entries, 1, -1 do
			local entry = entries[i]
			local text = entry.message
			if issecretvalue(text) or text ~= nil then
				local extra = entry.extraData
				sink(text, entry.r, entry.g, entry.b, extra and extra[1], extra and extra[2], extra and extra[3], EntryWhen(entry.timestamp))
			end
		end
		return
	end

	if not frame.GetNumMessages then
		return
	end
	for i = 1, frame:GetNumMessages() do
		local text, r, g, b, chatTypeID, accessID, typeID = frame:GetMessageInfo(i)
		if issecretvalue(text) or text ~= nil then
			sink(text, r, g, b, chatTypeID, accessID, typeID, nil)
		end
	end
end

function Source:IsHidden()
	return hidden, hidePending
end

function Source:GetHookedIDs()
	return hookedIDs
end
