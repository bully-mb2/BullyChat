local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local _G = _G
local CreateFrame = CreateFrame
local GetCVarBool = GetCVarBool
local GetCVar = GetCVar
local strupper = strupper
local max, min = math.max, math.min
local ipairs, pairs, type, pcall = ipairs, pairs, type, pcall
local tinsert, tremove = table.insert, table.remove

local Window = {}
ns.Window = Window

Window.list = {}

Window.sinkOwner = {}

Window.logOwner = nil

Window.serial = 0

local MIN_WIDTH = 150
local MIN_HEIGHT = 60
local MAX_WIDTH = 800
local MAX_HEIGHT = 800

local MARGIN_TOP = 32
local MARGIN_BOTTOM = 8
local MARGIN_LEFT = 4
local MARGIN_RIGHT = 7 + 8 + 2

local FADE_IN_TIME = _G.CHAT_FRAME_FADE_TIME or 0.15
local FADE_OUT_TIME = _G.CHAT_FRAME_FADE_OUT_TIME or 2.0
local HIDE_DELAY = _G.CHAT_TAB_HIDE_DELAY or 1
local MIN_HOVER_ALPHA = _G.DEFAULT_CHATFRAME_ALPHA or 0.25
local DEFAULT_FONT_SIZE = _G.CHAT_FRAME_DEFAULT_FONT_SIZE or 18
local SCROLLBAR_HOVER_ALPHA = 0.6
local BOTTOM_BUTTON_HOVER_ALPHA = 0.65
local BOTTOM_FLASH_INTERVAL = (_G.ChatFrameConstants and _G.ChatFrameConstants.ScrollToBottomFlashInterval) or 0.5
local BOTTOM_ATLAS = "minimal-scrollbar-arrow-returntobottom"
local MAX_LINES = 500
local TIME_VISIBLE = 120

local DISPLAY_DEFAULTS = {
	chatPadding = 0,
	fadeBackground = 2,
	fadeText = true,
	peekText = true,
	clickRefreshText = true,
	textVisibleSeconds = TIME_VISIBLE,
	fadeDelay = HIDE_DELAY,
	fadeDuration = FADE_OUT_TIME,
}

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

local function KeyMatches(key, ...)
	if type(key) ~= "string" then
		return true
	end
	for i = 1, select("#", ...) do
		if key:find("^" .. (select(i, ...))) then
			return true
		end
	end
	return false
end

local TEXTURE_SUFFIXES = {
	"Background",
	"TopLeftTexture",
	"BottomLeftTexture",
	"TopRightTexture",
	"BottomRightTexture",
	"LeftTexture",
	"RightTexture",
	"BottomTexture",
	"TopTexture",
}

local SCROLLBAR_WIDTH = 8

local function AnchorBackground(background, frame, extra)
	local bottom = -6 - (extra or 0)
	background:ClearAllPoints()
	background:SetPoint("TOPLEFT", frame, "TOPLEFT", -2, 3)
	background:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 7 + SCROLLBAR_WIDTH, 3)
	background:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -2, bottom)
	background:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 7 + SCROLLBAR_WIDTH, bottom)
end

local function GetWindowInfo(id)
	local name, fontSize, r, g, b, a = FCF_GetChatWindowInfo(id)
	if type(fontSize) ~= "number" or fontSize <= 0 then
		fontSize = DEFAULT_FONT_SIZE
	end
	return name, fontSize, r or 0, g or 0, b or 0, a or MIN_HOVER_ALPHA
end

local whisperKeyByID

local function GetWhisperKey(chatTypeID)
	if chatTypeID == nil or issecretvalue(chatTypeID) then
		return nil
	end
	if not whisperKeyByID then
		whisperKeyByID = {}
		if ChatTypeInfo then
			for _, key in ipairs({ "WHISPER", "BN_WHISPER" }) do
				local info = ChatTypeInfo[key]
				if info and info.id ~= nil then
					whisperKeyByID[info.id] = key
				end
			end
		end
	end
	return whisperKeyByID[chatTypeID]
end

local function SetPaneFontSize(pane, fontSize)
	local fontFile, _, fontFlags = pane:GetFont()
	if fontFile then
		pane:SetFont(fontFile, fontSize, fontFlags)
	end
end

local function AnchorPane(pane, frame)
	local pad = tonumber(Setting("chatPadding")) or 0
	pane:ClearAllPoints()
	pane:SetPoint("TOPLEFT", frame, "TOPLEFT", pad, -pad)
	pane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -pad, pad)
end

local function ApplyPaneText(pane)
	pane:SetFading(Setting("fadeText") and true or false)
	pane:SetTimeVisible(tonumber(Setting("textVisibleSeconds")) or TIME_VISIBLE)
end

local OpenLinkMenu

local HOVER_TYPES = {
	item = true, spell = true, enchant = true, quest = true, achievement = true, currency = true,
	talent = true, instancelock = true,
}
local hoverShown

local function SetQuestieTooltip(link)
	local questie, loader = _G.Questie, _G.QuestieLoader
	if type(questie) ~= "table" or questie.started ~= true or type(loader) ~= "table"
		or type(loader.ImportModule) ~= "function" then
		return false
	end
	local questieLink = loader:ImportModule("QuestieLink")
	if type(questieLink) ~= "table" or type(questieLink.CreateQuestTooltip) ~= "function" then
		return false
	end
	GameTooltip:ClearLines()
	if not pcall(questieLink.CreateQuestTooltip, questieLink, link, GameTooltip) then
		return false
	end
	local lines = GameTooltip:NumLines()
	return type(lines) == "number" and not issecretvalue(lines) and lines > 0
end

local function TransmogItemLink(link)
	local collection = C_TransmogCollection
	if type(collection) ~= "table" or type(collection.GetAppearanceSourceInfo) ~= "function" then
		return nil
	end
	local sourceID = tonumber(link:match("^transmogappearance:(%d+)"))
	if not sourceID then
		return nil
	end
	local ok, info = pcall(collection.GetAppearanceSourceInfo, sourceID)
	local itemLink = ok and type(info) == "table" and info.itemLink
	if type(itemLink) == "string" and not issecretvalue(itemLink) then
		return itemLink
	end
	return nil
end

local function ShowHoverTip(pane, link, text)
	if ns.config and ns.config.hoverTips == false then
		return
	end
	if type(link) ~= "string" or issecretvalue(link) then
		return
	end
	local linkType = link:match("^([^:]+):")
	if linkType == "battlepet" and BattlePetToolTip_ShowLink and BattlePetTooltip
		and type(text) == "string" and not issecretvalue(text) then
		GameTooltip:Hide()
		GameTooltip:SetOwner(pane, "ANCHOR_CURSOR")
		if pcall(BattlePetToolTip_ShowLink, text) then
			hoverShown = BattlePetTooltip
		end
	elseif linkType == "questie" then
		GameTooltip:SetOwner(pane, "ANCHOR_CURSOR")
		if SetQuestieTooltip(link) then
			GameTooltip:Show()
			hoverShown = GameTooltip
		else
			GameTooltip:Hide()
		end
	else
		local hyperlink = (HOVER_TYPES[linkType] and link)
			or (linkType == "transmogappearance" and TransmogItemLink(link))
		if not hyperlink then
			return
		end
		GameTooltip:SetOwner(pane, "ANCHOR_CURSOR")
		if pcall(GameTooltip.SetHyperlink, GameTooltip, hyperlink) then
			GameTooltip:Show()
			hoverShown = GameTooltip
		else
			GameTooltip:Hide()
		end
	end
end

local function HideHoverTip()
	if hoverShown then
		hoverShown:Hide()
		hoverShown = nil
	end
end

local SMF_INSERT_TOP = _G.SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP or 1
local GLIDE_MAX_LINES = 3
local HIGHLIGHT_ALPHA = 0.12
local HIGHLIGHT_HOLD = 0.15

local function SlotSerial(slot)
	local info = slot and slot.messageInfo
	local extra = info and info.extraData
	local serial = extra and extra[4]
	if type(serial) == "number" and not issecretvalue(serial) then
		return serial
	end
	return nil
end

local function SetGlide(pane, offset)
	pane.glide = offset
	local slot = pane.visibleLines and pane.visibleLines[1]
	if slot then
		slot:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 0, offset)
	end
end

local function StopPaneMotion(pane)
	local motion = ns.Motion
	if motion then
		motion:StopAll(pane)
	end
	pane:SetAlpha(1)
	if pane.glide and pane.glide ~= 0 then
		SetGlide(pane, 0)
	end
	pane.glideSerials = nil
	pane.mergeSerials = nil
	if pane.mergeHighlight then
		pane.mergeHighlight:SetAlpha(0)
		pane.mergeHighlight:Hide()
	end
end

local function AgeOf(when)
	if type(when) ~= "number" or issecretvalue(when) then
		return nil
	end
	return max(0, time() - when)
end

local PEEK_STEPS = 50

local function SetPeek(pane, value)
	value = math.floor(value * PEEK_STEPS + 0.5) / PEEK_STEPS
	if pane.peek == value then
		return
	end
	pane.peek = value
	if pane:GetFading() then
		pane:MarkDisplayDirty()
	end
end

local chatInfoByID

local function GetChatInfo(chatTypeID)
	if chatTypeID == nil or issecretvalue(chatTypeID) or not ChatTypeInfo then
		return nil
	end
	if not chatInfoByID then
		chatInfoByID = {}
		for _, info in pairs(ChatTypeInfo) do
			if type(info) == "table" and info.id ~= nil and not issecretvalue(info.id) then
				chatInfoByID[info.id] = info
			end
		end
	end
	return chatInfoByID[chatTypeID]
end

local function NewPane(win)
	local pane = CreateFrame("ScrollingMessageFrame", nil, win.frame)
	AnchorPane(pane, win.frame)
	ApplyPaneText(pane)
	local historyLines = ns.History and ns.History:GetLimit() or 0
	pane:SetMaxLines(math.max(MAX_LINES, historyLines + MAX_LINES))
	pane:SetFontObject(ChatFontNormal)
	pane:SetIndentedWordWrap(true)
	pane:SetJustifyH("LEFT")
	pane:SetHyperlinksEnabled(true)
	pane:Hide()

	local bottom = CreateFrame("Button", nil, pane)
	pane.bottomButton = bottom
	bottom:SetSize(17, 15)
	local background = win.frame.Background
	if background then
		bottom:SetPoint("BOTTOMRIGHT", background, "BOTTOMRIGHT", -2, 14)
	else
		bottom:SetPoint("BOTTOMRIGHT", win.frame, "BOTTOMRIGHT", 13, 8)
	end
	bottom:SetFrameLevel(pane:GetFrameLevel() + 5)
	bottom:SetNormalAtlas(BOTTOM_ATLAS)
	bottom:SetPushedAtlas(BOTTOM_ATLAS .. "-down")
	bottom:SetHighlightAtlas(BOTTOM_ATLAS .. "-over", "ADD")
	bottom:SetDisabledAtlas(BOTTOM_ATLAS)
	local disabled = bottom:GetDisabledTexture()
	if disabled then
		disabled:SetDesaturated(true)
		disabled:SetVertexColor(0.6, 0.6, 0.6)
	end
	bottom:Disable()
	bottom:SetAlpha(0)
	local flash = bottom:CreateTexture(nil, "OVERLAY")
	flash:SetAtlas(BOTTOM_ATLAS, true)
	flash:SetBlendMode("ADD")
	flash:SetPoint("CENTER")
	flash:Hide()
	local flashAnim = flash:CreateAnimationGroup()
	flashAnim:SetLooping("REPEAT")
	local fadeIn = flashAnim:CreateAnimation("Alpha")
	fadeIn:SetOrder(1)
	fadeIn:SetDuration(0.1)
	fadeIn:SetFromAlpha(0)
	fadeIn:SetToAlpha(1)
	fadeIn:SetEndDelay(BOTTOM_FLASH_INTERVAL)
	local fadeOut = flashAnim:CreateAnimation("Alpha")
	fadeOut:SetOrder(2)
	fadeOut:SetDuration(0.1)
	fadeOut:SetFromAlpha(1)
	fadeOut:SetToAlpha(0)
	fadeOut:SetEndDelay(BOTTOM_FLASH_INTERVAL)
	bottom.flash = flash
	bottom.flashAnim = flashAnim
	bottom:SetScript("OnClick", function()
		if _G.SOUNDKIT and PlaySound then
			PlaySound(_G.SOUNDKIT.IG_CHAT_BOTTOM)
		end
		pane:ScrollToBottom()
	end)

	local scrollBar = CreateFrame("EventFrame", nil, pane, "MinimalScrollBar")
	pane.scrollBar = scrollBar
	scrollBar:SetPoint("TOPLEFT", win.frame, "TOPRIGHT", 0, 0)
	scrollBar:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT", 0, 2)
	ScrollUtil.InitScrollingMessageFrameWithScrollBar(pane, scrollBar, false)
	pane:EnableMouseWheel(GetCVarBool("chatMouseScroll"))
	scrollBar:SetAlpha(SCROLLBAR_HOVER_ALPHA * win.fade)

	local function UpdateScrollShown(frame)
		local shown = frame:GetNumMessages() > 1
		scrollBar:SetShown(shown)
		bottom:SetShown(shown)
	end
	UpdateScrollShown(pane)
	pane:AddOnDisplayRefreshedCallback(UpdateScrollShown)

	pane.glide = 0
	local highlight = pane:CreateTexture(nil, "BACKGROUND")
	highlight:SetColorTexture(1, 1, 1, 1)
	highlight:SetAlpha(0)
	highlight:Hide()
	pane.mergeHighlight = highlight
	pane:AddOnDisplayRefreshedCallback(function(frame)
		win:OnPaneRefreshed(frame)
	end)

	local packageEntry = pane.PackageEntry
	pane.addAge = nil
	pane.PackageEntry = function(self, ...)
		local entry = packageEntry(self, ...)
		local age = self.addAge
		if age and age > 0 and type(entry) == "table" and type(entry.timestamp) == "number" then
			entry.timestamp = entry.timestamp - age
		end
		return entry
	end

	local lineAlpha = pane.CalculateLineAlphaValueFromTimestamp
	pane.peek = 0
	pane.CalculateLineAlphaValueFromTimestamp = function(self, now, timestamp)
		local alpha = lineAlpha(self, now, timestamp)
		local peek = self.peek or 0
		if peek > alpha then
			return peek
		end
		return alpha
	end

	pane:SetScript("OnHyperlinkClick", function(self, link, text, button)
		if ns.Debug and ns.Debug:IsEnabled() then
			local label = type(link) == "string" and not issecretvalue(link) and link:match("^[^:]*") or "?"
			pcall(ns.Debug.Note, ns.Debug, ("link click %s %s shift=%s chatlink=%s in %s"):format(label, tostring(button),
				tostring(IsShiftKeyDown()), tostring(IsModifiedClick("CHATLINK")), tostring(self:GetDebugName())))
		end
		local links = ns.Links
		if links and links.HandleClick and links:HandleClick(link, text, button, self) then
			return
		end
		if button == "RightButton" and OpenLinkMenu(self, link) then
			return
		end
		local linkFrame = self.nativeFrame or self
		EventRegistry:TriggerEvent("ChatFrame.OnHyperlinkClick", linkFrame, link, text, button)
		local editBox = ns.EditBox
		local debug = ns.Debug and ns.Debug:IsEnabled() and IsModifiedClick("CHATLINK") and ns.Debug or nil
		local util = _G.ChatFrameUtil
		local handled, reason = false, "EditBox.lua not loaded"
		if editBox and editBox.LinkToChat then
			local ok, result, why = pcall(editBox.LinkToChat, editBox, link, text, button)
			if ok then
				handled, reason = result, why
			else
				reason = "error: " .. tostring(result)
			end
		end
		if debug then
			local label = type(link) == "string" and not issecretvalue(link) and link:match("^[^:]*") or "?"
			pcall(debug.Note, debug, "shift-click " .. label .. ": " .. tostring(reason), util and util.GetActiveWindow())
		end
		if handled then
			return
		end
		SetItemRef(link, text, button, linkFrame)
		if debug then
			local active = util and util.GetActiveWindow()
			pcall(debug.Note, debug, "after Blizzard's link handling the active box is "
				.. tostring(active and active.GetName and active:GetName()), active)
		end
	end)
	pane:SetScript("OnHyperlinkEnter", function(self, link, text, region, left, bottom, width, height)
		if ns.Debug and ns.Debug:IsEnabled() then
			local label = type(link) == "string" and not issecretvalue(link) and link:match("^[^:]*") or "?"
			pcall(ns.Debug.Record, ns.Debug, "hover link " .. label .. " in " .. tostring(self:GetDebugName()))
		end
		local links = ns.Links
		if links and links.IsOwnLink and links:IsOwnLink(link) then
			self.ownLinkHovered = true
			return
		end
		self.ownLinkHovered = nil
		ShowHoverTip(self, link, text)
		local linkFrame = self.nativeFrame or self
		EventRegistry:TriggerEvent("ChatFrame.OnHyperlinkEnter", linkFrame, link, text, region, left, bottom, width, height)
	end)
	pane:SetScript("OnHyperlinkLeave", function(self)
		HideHoverTip(self)
		if self.ownLinkHovered then
			self.ownLinkHovered = nil
			return
		end
		EventRegistry:TriggerEvent("ChatFrame.OnHyperlinkLeave", self.nativeFrame or self)
	end)

	return pane
end

local LINK_PLAYER = (LinkTypes and LinkTypes.Player) or "player"
local LINK_PLAYER_COMMUNITY = (LinkTypes and LinkTypes.PlayerCommunity) or "playerCommunity"
local LINK_BNPLAYER = (LinkTypes and LinkTypes.BNPlayer) or "BNplayer"
local LINK_BNPLAYER_COMMUNITY = (LinkTypes and LinkTypes.BNPlayerCommunity) or "BNplayerCommunity"
local LINK_CHANNEL = (LinkTypes and LinkTypes.Channel) or "channel"
local DISCORD_LINKS = {
	[(LinkTypes and LinkTypes.DiscordUser) or "discorduser"] = true,
	[(LinkTypes and LinkTypes.DiscordUserCommunity) or "discorduserCommunity"] = true,
}

local function OpenChannelMenu(pane, native, chatType, chatTarget)
	local util = _G.ChatFrameUtil
	if not util or not MenuUtil then
		return false
	end
	chatType = string.upper(chatType)
	if chatType == "CHANNEL" and GetChannelName(tonumber(chatTarget)) == 0 then
		return true
	end
	local chatName = util.GetColoredChatName(chatType, chatTarget)
	MenuUtil.CreateContextMenu(pane, function(owner, rootDescription)
		rootDescription:SetTag("MENU_CHAT_FRAME_CHANNEL")
		rootDescription:CreateTitle(util.ResolveChannelName(chatName))
		local clubId, streamId = util.GetCommunityAndStreamFromChannel(chatName)
		if clubId and streamId and C_Club.IsEnabled() then
			rootDescription:CreateButton(CHAT_CHANNEL_DROP_DOWN_OPEN_COMMUNITIES_FRAME, function()
				if not CommunitiesFrame or not CommunitiesFrame:IsShown() then
					ToggleCommunitiesFrame()
				end
				CommunitiesFrame:SelectStream(clubId, streamId)
				CommunitiesFrame:SelectClub(clubId)
			end)
		end
		local button = rootDescription:CreateButton(MOVE_TO_NEW_WINDOW, function()
			util.PopOutChat(native, chatType, chatTarget)
		end)
		if not FCF_CanOpenNewWindow() then
			button:SetEnabled(false)
		end
	end)
	return true
end

function OpenLinkMenu(pane, link)
	if type(link) ~= "string" or issecretvalue(link) or IsModifiedClick("CHATLINK") then
		return false
	end
	local linkType, options = link:match("^([^:]+):?(.*)$")
	if DISCORD_LINKS[linkType] then
		return true
	end
	local native = pane.nativeFrame
	if not native or type(UnitPopup_OpenMenu) ~= "function" then
		return false
	end
	if linkType == LINK_PLAYER or linkType == LINK_PLAYER_COMMUNITY then
		local name, lineID, chatType, communityClubID, communityStreamID, communityEpoch, communityPosition
		if linkType == LINK_PLAYER_COMMUNITY then
			name, communityClubID, communityStreamID, communityEpoch, communityPosition = strsplit(":", options)
		else
			name, lineID, chatType = strsplit(":", options)
		end
		if not name or name == "" then
			return false
		end
		UnitPopup_OpenMenu("FRIEND", {
			name = name, lineID = lineID, chatType = chatType, chatTarget = name,
			communityClubID = communityClubID, communityStreamID = communityStreamID,
			communityEpoch = communityEpoch, communityPosition = communityPosition,
			chatFrame = native, ownerFrame = pane,
		})
		return true
	elseif linkType == LINK_BNPLAYER or linkType == LINK_BNPLAYER_COMMUNITY then
		local name, bnetIDAccount, lineID, chatType, communityClubID, communityStreamID, communityEpoch, communityPosition
		if linkType == LINK_BNPLAYER_COMMUNITY then
			name, bnetIDAccount, communityClubID, communityStreamID, communityEpoch, communityPosition = strsplit(":", options)
		else
			name, bnetIDAccount, lineID, chatType = strsplit(":", options)
		end
		if not name or name == "" then
			return false
		end
		if linkType == LINK_BNPLAYER and BNIsSelf and BNIsSelf(bnetIDAccount) then
			return true
		end
		UnitPopup_OpenMenu("BN_FRIEND", {
			name = name, bnetIDAccount = bnetIDAccount, chatType = chatType, chatTarget = name,
			communityClubID = communityClubID, communityStreamID = communityStreamID,
			communityEpoch = communityEpoch, communityPosition = communityPosition,
			chatFrame = native, ownerFrame = pane,
		})
		return true
	elseif linkType == LINK_CHANNEL then
		local chatType, chatTarget = strsplit(":", options)
		if chatType then
			return OpenChannelMenu(pane, native, chatType, chatTarget)
		end
	end
	return false
end

local function UpdatePaneColorByID(pane, chatTypeID, r, g, b)
	if chatTypeID == nil then
		return
	end
	local function TransformColorByID(text, messageR, messageG, messageB, messageChatTypeID)
		if messageChatTypeID == chatTypeID then
			return true, r, g, b
		end
		return false
	end
	pane:AdjustMessageColors(TransformColorByID)
end

local WindowMixin = {}

function WindowMixin:SetColor(r, g, b)
	for _, texture in ipairs(self.textures) do
		texture:SetVertexColor(r, g, b)
	end
end

function WindowMixin:SetBaseAlpha(alpha)
	self.baseAlpha = alpha or MIN_HOVER_ALPHA
	self:ApplyFade()
end

function WindowMixin:SetArtShown(shown)
	shown = shown and true or false
	if self.artShown == shown then
		return
	end
	self.artShown = shown
	self:ApplyChatBorder()
end

function WindowMixin:ApplyChatBorder()
	local borders = ns.Borders
	local native = true
	if borders and borders.Apply and ns.Display then
		local ok, result = pcall(borders.Apply, borders, self, self.frame.Background, "chat")
		if ok and result == false then
			native = false
		end
	end
	self.nativeBorder = native
	local shown = self.artShown ~= false
	self.background:SetShown(shown)
	for _, texture in ipairs(self.borderTextures) do
		texture:SetShown(shown and native)
	end
	if not shown and borders and borders.GetOverlay then
		local overlay = borders:GetOverlay(self, "chat")
		if overlay then
			overlay:Hide()
		end
	end
	self:ApplyFade()
end

function WindowMixin:ApplyPaneSettings(padding, text)
	for _, pane in pairs(self.panes) do
		if padding then
			AnchorPane(pane, self.frame)
		end
		if text then
			ApplyPaneText(pane)
		end
	end
	for _, pane in ipairs(self.freePanes) do
		if padding then
			AnchorPane(pane, self.frame)
		end
		if text then
			ApplyPaneText(pane)
		end
	end
end

function WindowMixin:InputExtra()
	local layout = ns.Layout
	if not layout or not layout.HasInput or not layout:HasInput(self) then
		return 0
	end
	return 2 + (tonumber(Setting("inputPadding")) or 0) + (tonumber(Setting("inputHeight")) or 32)
end

function WindowMixin:UpdateBackground()
	local extra = self:InputExtra()
	if self.backgroundExtra == extra then
		return
	end
	self.backgroundExtra = extra
	AnchorBackground(self.frame.Background, self.frame, extra)
	self:RedrawTyping()
end

function WindowMixin:ApplyDisplay(key)
	if KeyMatches(key, "input") then
		self:UpdateBackground()
	end
	local padding = KeyMatches(key, "chatPadding")
	local text = KeyMatches(key, "fadeText", "textVisibleSeconds")
	if padding or text then
		self:ApplyPaneSettings(padding, text)
	end
	if KeyMatches(key, "chatBorder") then
		self:ApplyChatBorder()
	else
		self:ApplyFade()
	end
	if KeyMatches(key, "input", "chatBorder") then
		self:ResetTypingColor()
		self:RedrawTyping()
	end
end

function WindowMixin:RefreshFont(id)
	local pane = self.panes[id]
	if pane then
		local _, fontSize = GetWindowInfo(id)
		SetPaneFontSize(pane, fontSize)
	end
end

function WindowMixin:RefreshFromNative()
	local id = self.selected
	local tab = id and self.tabsByID[id]
	if not tab or tab.isCombatLog then
		return
	end
	local _, fontSize, r, g, b, a = GetWindowInfo(id)
	self:SetColor(r, g, b)
	self:SetBaseAlpha(a)
	local pane = self.panes[id]
	if pane then
		SetPaneFontSize(pane, fontSize)
	end
end

function WindowMixin:ApplyFade()
	local fade = self.fade
	local base = self.baseAlpha
	local mode = Setting("fadeBackground")
	local alpha
	if mode == 3 then
		alpha = 0
	else
		alpha = base + (max(base, MIN_HOVER_ALPHA) - base) * (mode == 1 and 1 or fade)
	end
	local borderAlpha = alpha * (1 - (self.typingProgress or 0))
	for _, texture in ipairs(self.textures) do
		texture:SetAlpha(texture == self.background and alpha or borderAlpha)
	end
	local borders = ns.Borders
	if borders and borders.SetOverlayAlpha and not self.nativeBorder then
		borders:SetOverlayAlpha(self, "chat", borderAlpha)
	end
	local peek = 0
	if fade > 0 and Setting("peekText") ~= false then
		local motion = ns.Motion
		peek = motion and motion.EASE.standard(fade) or fade
	end
	for _, pane in pairs(self.panes) do
		SetPeek(pane, pane == self.activePane and peek or 0)
		pane.scrollBar:SetAlpha(SCROLLBAR_HOVER_ALPHA * fade)
		self:ApplyBottomButtonAlpha(pane)
	end
	if self.grip then
		self.grip:SetAlpha((mode == 1 or self.sizing) and 1 or fade)
	end
	if self.strip then
		self.strip:SetFade(fade)
	end
end

function WindowMixin:ApplyBottomButtonAlpha(pane)
	local bottom = pane.bottomButton
	if bottom then
		bottom:SetAlpha(bottom.flashing and 1 or BOTTOM_BUTTON_HOVER_ALPHA * self.fade)
	end
end

function WindowMixin:UpdateBottomFlash(pane)
	local bottom = pane and pane.bottomButton
	if not bottom then
		return
	end
	local shouldFlash = not pane:AtBottom()
	if shouldFlash == (bottom.flashing or false) then
		return
	end
	bottom.flashing = shouldFlash
	bottom:SetEnabled(shouldFlash)
	if shouldFlash then
		bottom.flash:Show()
		bottom.flashAnim:Play()
	else
		bottom.flashAnim:Stop()
		bottom.flash:Hide()
	end
	self:ApplyBottomButtonAlpha(pane)
end

function WindowMixin:OnPaneRefreshed(pane)
	local lines = pane.visibleLines
	if type(lines) ~= "table" then
		return
	end
	local motion = ns.Motion

	local pending = pane.glideSerials
	pane.glideSerials = nil
	local atBottom = pane:AtBottom()
	if pending then
		local shift = 0
		local lineHeight
		local ok = motion ~= nil and motion:Enabled() and atBottom and pane:IsVisible()
			and pane:GetInsertMode() ~= SMF_INSERT_TOP and not self.sizing
		if ok then
			for index = 1, #lines do
				local slot = lines[index]
				local serial = SlotSerial(slot)
				if not serial or not pending[serial] then
					break
				end
				local height, spacing = slot:GetHeight(), slot:GetSpacing()
				if issecretvalue(height) or issecretvalue(spacing) or type(height) ~= "number" then
					ok = false
					break
				end
				shift = shift + height + (tonumber(spacing) or 0)
				if not lineHeight then
					lineHeight = slot:GetLineHeight()
				end
			end
		end
		if type(lineHeight) ~= "number" or issecretvalue(lineHeight) or lineHeight <= 0 then
			lineHeight = 14
		end
		local from = (pane.glide or 0) - shift
		if ok and shift > 0 and -from <= GLIDE_MAX_LINES * lineHeight then
			motion:Tween(pane, "glide", from, 0, motion.DURATION.short4, "emphasizedDecelerate", function(value)
				SetGlide(pane, value)
			end)
		elseif ok and shift > 0 then
			motion:Stop(pane, "glide")
			SetGlide(pane, 0)
		end
	end
	if not atBottom and pane.glide ~= 0 then
		if motion then
			motion:Stop(pane, "glide")
		end
		SetGlide(pane, 0)
	end

	local merge = pane.mergeSerials
	local highlight = pane.mergeHighlight
	if merge and highlight then
		local top, bottom
		for index = 1, #lines do
			local slot = lines[index]
			local serial = SlotSerial(slot)
			if serial and merge[serial] and slot:IsShown() then
				bottom = bottom or slot
				top = slot
			end
		end
		if top then
			highlight:ClearAllPoints()
			highlight:SetPoint("TOPLEFT", top, "TOPLEFT", -2, 1)
			highlight:SetPoint("BOTTOMRIGHT", bottom, "BOTTOMRIGHT", 2, -1)
			highlight:Show()
		else
			highlight:Hide()
		end
	end
end

function WindowMixin:StartMergeHighlight(pane, serials, r, g, b)
	local motion = ns.Motion
	local highlight = pane.mergeHighlight
	if not motion or not motion:Enabled() or not highlight or not pane:IsVisible() then
		return
	end
	pane.mergeSerials = serials
	highlight:SetColorTexture(tonumber(r) or 1, tonumber(g) or 1, tonumber(b) or 1, 1)
	motion:Tween(pane, "highlight", HIGHLIGHT_ALPHA, 0, motion.DURATION.medium2, "standardAccelerate",
		function(value)
			highlight:SetAlpha(value)
		end,
		function()
			highlight:Hide()
			pane.mergeSerials = nil
		end,
		HIGHLIGHT_HOLD)
end

local TYPING_FALLBACK = "Blizzard Tooltip"
local TYPING_FALLBACK_SIZE = 12

local function TypingEnabled()
	return not (ns.config and ns.config.typingBorder == false)
end

local function TypingStyle()
	local borders = ns.Borders
	if not borders or not borders.GetPath or not borders.Draw then
		return nil
	end
	for _, kind in ipairs({ "input", "chat" }) do
		local path = borders:GetPath(Setting(kind .. "Border"))
		if path then
			return path, tonumber(Setting(kind .. "BorderSize")) or TYPING_FALLBACK_SIZE
		end
	end
	return borders:GetPath(TYPING_FALLBACK), TYPING_FALLBACK_SIZE
end

local function TypingColor(chatColor)
	local configured = Setting("inputBorderColor")
	local r, g, b, a = 1, 1, 1, 1
	if type(configured) == "table" then
		r, g, b, a = configured.r or 1, configured.g or 1, configured.b or 1, configured.a or 1
	end
	if type(chatColor) == "table" and Setting("inputBorderChatColor") ~= false then
		r, g, b = chatColor.r or r, chatColor.g or g, chatColor.b or b
	end
	return r, g, b, a
end

function WindowMixin:UpdateTypingAnchor()
	local anchor = self.typingAnchor
	if not anchor then
		return
	end
	local borders = ns.Borders
	local bottom = -6
	if self:InputExtra() > 0 and borders and borders.Offset then
		local pad = tonumber(Setting("inputPadding")) or 0
		local inputReach = 0
		if borders:GetPath(Setting("inputBorder")) then
			inputReach = borders:Offset(Setting("inputBorderSize"))
		end
		local _, size = TypingStyle()
		bottom = -2 - pad + inputReach + 1 + borders:Offset(size or TYPING_FALLBACK_SIZE)
	end
	anchor:ClearAllPoints()
	anchor:SetPoint("TOPLEFT", self.frame, "TOPLEFT", -2, 3)
	anchor:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", 7 + SCROLLBAR_WIDTH, bottom)
end

local function ApplyTypingColor(win, r, g, b, a)
	win.typingRGBA = { r, g, b, a }
	local borders = ns.Borders
	local overlay = borders and borders.GetOverlay and borders:GetOverlay(win, "typing")
	if overlay and overlay.SetBackdropBorderColor then
		overlay:SetBackdropBorderColor(r, g, b, a)
	end
end

function WindowMixin:RedrawTyping()
	if not self.typingShown then
		return
	end
	local path, size = TypingStyle()
	if not path then
		return
	end
	self:UpdateTypingAnchor()
	local rgba = self.typingRGBA or { TypingColor(self.typingChat) }
	ns.Borders:Draw(self, self.typingAnchor, "typing", path, size,
		{ r = rgba[1], g = rgba[2], b = rgba[3], a = rgba[4] })
end

function WindowMixin:ResetTypingColor()
	if not self.typingShown then
		return
	end
	if ns.Motion then
		ns.Motion:Stop(self, "typingColor")
	end
	self.typingRGBA = { TypingColor(self.typingChat) }
end

local function SetTypingProgress(win, value)
	win.typingProgress = value
	win.typingAnchor:SetAlpha(value)
	win.typingAnchor:SetShown(value > 0)
	win:ApplyFade()
end

function WindowMixin:ShowTyping(chatColor)
	local motion = ns.Motion
	if not self.typingAnchor or not TypingStyle() then
		return
	end
	self.typingChat = chatColor
	local r, g, b, a = TypingColor(chatColor)
	if not self.typingShown then
		self.typingShown = true
		if motion then
			motion:Stop(self, "typingColor")
		end
		self.typingRGBA = { r, g, b, a }
		self:RedrawTyping()
		local from = (motion and motion:Value(self, "typing")) or self.typingProgress or 0
		if motion then
			motion:Tween(self, "typing", from, 1, motion.DURATION.short3, "emphasizedDecelerate", function(value)
				SetTypingProgress(self, value)
			end)
		else
			SetTypingProgress(self, 1)
		end
		return
	end
	local current = self.typingRGBA or { r, g, b, a }
	if current[1] == r and current[2] == g and current[3] == b and current[4] == a then
		return
	end
	local r0, g0, b0, a0 = current[1], current[2], current[3], current[4]
	if motion then
		motion:Tween(self, "typingColor", 0, 1, motion.DURATION.short3, "standard", function(t)
			ApplyTypingColor(self, r0 + (r - r0) * t, g0 + (g - g0) * t, b0 + (b - b0) * t, a0 + (a - a0) * t)
		end)
	else
		ApplyTypingColor(self, r, g, b, a)
	end
end

function WindowMixin:HideTyping()
	if not self.typingShown then
		return
	end
	self.typingShown = false
	local motion = ns.Motion
	if motion then
		motion:Stop(self, "typingColor")
	end
	local from = (motion and motion:Value(self, "typing")) or self.typingProgress or 1
	if motion then
		motion:Tween(self, "typing", from, 0, motion.DURATION.short2, "emphasizedAccelerate", function(value)
			SetTypingProgress(self, value)
		end)
	else
		SetTypingProgress(self, 0)
	end
end

function WindowMixin:SetTyping(source, on, color)
	self.typingSources = self.typingSources or {}
	if on then
		self.typingSources[source] = true
		self.typingChat = color
	else
		self.typingSources[source] = nil
	end
	self:RefreshTyping()
end

function WindowMixin:RefreshTyping()
	if self.destroyed then
		return
	end
	if TypingEnabled() and self.typingSources and next(self.typingSources) ~= nil then
		self:ShowTyping(self.typingChat)
	else
		self:HideTyping()
	end
end

function Window:RefreshTyping()
	for _, win in pairs(Window.list) do
		win:RefreshTyping()
	end
end

function WindowMixin:RefreshTextFade()
	local pane = self.activePane
	if pane and pane:GetFading() then
		pane:ResetAllFadeTimes()
	end
end

function WindowMixin:IsHovered()
	local pane = self.activePane
	if pane and pane.scrollBar:IsThumbMouseDown() then
		return true
	end
	if self.frame:IsMouseOver(28, -2 - (self.backgroundExtra or 0), -2, 2) then
		return true
	end
	if pane == nil then
		return false
	end
	return pane.scrollBar:IsMouseOver() or (pane.bottomButton ~= nil and pane.bottomButton:IsMouseOver())
end

function WindowMixin:OnUpdate(elapsed)
	self:UpdateMove()
	self:UpdateBottomFlash(self.activePane)
	local hovered = self:IsHovered()
	local fade = self.fade
	if hovered then
		self.mouseOutTime = 0
		if fade < 1 then
			self.fade = min(1, fade + elapsed / FADE_IN_TIME)
			self:ApplyFade()
		end
	elseif fade > 0 then
		self.mouseOutTime = self.mouseOutTime + elapsed
		local delay = tonumber(Setting("fadeDelay")) or HIDE_DELAY
		if self.mouseOutTime > delay then
			local duration = tonumber(Setting("fadeDuration")) or FADE_OUT_TIME
			if duration > 0 then
				self.fade = max(0, fade - elapsed / duration)
			else
				self.fade = 0
			end
			self:ApplyFade()
		end
	end
end

function WindowMixin:OnChatColor(chatType, r, g, b)
	if type(chatType) ~= "string" or issecretvalue(chatType) then
		return
	end
	local ids = {}
	local key = strupper(chatType)
	local info = ChatTypeInfo and ChatTypeInfo[key]
	if info then
		ids[#ids + 1] = info.id
		if key == "WHISPER" then
			local reply = ChatTypeInfo["REPLY"]
			if reply then
				ids[#ids + 1] = reply.id
			end
		end
	else
		info = ChatAdditionalColors and ChatAdditionalColors[key]
		if info then
			ids[#ids + 1] = info.id
		end
	end
	for _, pane in pairs(self.panes) do
		for _, chatTypeID in ipairs(ids) do
			UpdatePaneColorByID(pane, chatTypeID, r, g, b)
		end
	end
end

function WindowMixin:CheckFlashGap(pane, chatTypeID)
	local id = pane.id
	if id == self.selected then
		return
	end
	local native = pane.nativeFrame
	if not native or not native:IsShown() then
		return
	end
	local key = GetWhisperKey(chatTypeID)
	if not key then
		return
	end
	local info = ChatTypeInfo and ChatTypeInfo[key]
	if not info then
		return
	end
	if native == _G.DEFAULT_CHAT_FRAME then
		if not info.flashTabOnGeneral then
			return
		end
	elseif not info.flashTab then
		return
	end
	if not native.chatType and GetCVar("whisperMode") == "popout_and_inline" then
		return
	end
	if self.strip then
		self.strip:SetFlash(id, true)
	end
end

function WindowMixin:CountUnread(pane, chatTypeID)
	if pane.id == nil or pane.id == self.selected then
		return
	end
	local info = GetChatInfo(chatTypeID)
	if not info then
		return
	end
	local native = pane.nativeFrame
	local counts
	if native ~= nil and native == _G.DEFAULT_CHAT_FRAME then
		counts = info.flashTabOnGeneral
	else
		counts = info.flashTab
	end
	if not counts then
		return
	end
	pane.unread = (pane.unread or 0) + 1
	if self.strip and self.strip.SetUnread then
		self.strip:SetUnread(pane.id, pane.unread, info.r, info.g, info.b)
	end
end

function WindowMixin:OnAlertFlash(id, on)
	if on and id == self.selected then
		return
	end
	if self.strip then
		self.strip:SetFlash(id, on and true or false)
	end
end

function WindowMixin:OnMessagesRemoved(id, predicate)
	local pane = self.panes[id]
	if pane and predicate then
		pcall(pane.RemoveMessagesByPredicate, pane, predicate)
	end
end

function WindowMixin:AddPane(tab)
	local id = tab.id
	local pane = tremove(self.freePanes) or NewPane(self)
	self.panes[id] = pane
	pane.id = id
	pane.nativeFrame = tab.frame
	pane.chatType, pane.chatTarget = self:ReadFrameType(tab.frame)
	pane:Hide()
	pane.scrollBar:SetAlpha(SCROLLBAR_HOVER_ALPHA * self.fade)

	local _, fontSize = GetWindowInfo(id)
	SetPaneFontSize(pane, fontSize)

	local win = self
	local backfilling = true

	local Combo = ns.Combo
	local combo = Combo and Combo:NewState()
	local serial = 0
	local function RemoveSerials(serials)
		pcall(pane.RemoveMessagesByPredicate, pane, function(...)
			local number = select(8, ...)
			return number ~= nil and serials[number] == true
		end)
	end

	local function sink(text, r, g, b, chatTypeID, accessID, typeID, when)
		local kind, target, old, winner
		if combo then
			kind, target, old, winner = combo:Observe(text, chatTypeID, when or time())
		end
		pane.addAge = AgeOf(when)
		local shown
		if winner then
			shown = ns.Transform:Apply(winner, when, true)
		else
			shown = ns.Transform:Apply(text, when)
		end
		if not issecretvalue(shown) and shown == nil then
			if kind then
				combo:Keep(target, nil)
			end
			return
		end
		local regroup = kind == "group" and (#target.members > 0 or old ~= nil)
		local merged = kind == "sum" or kind == "repeat" or regroup
		local mergedSerials
		if kind == "sum" then
			RemoveSerials({ [target.ref] = true })
			shown = ns.Transform:Apply(target.text, when)
		elseif kind == "repeat" then
			RemoveSerials({ [target.ref] = true })
			shown = shown .. Combo:Counter(target.count)
		elseif regroup then
			local serials = {}
			mergedSerials = {}
			for _, line in ipairs(target.members) do
				serials[line.serial] = true
				mergedSerials[line.serial] = true
			end
			if old ~= nil then
				serials[old.serial] = true
			end
			RemoveSerials(serials)
			for _, line in ipairs(target.members) do
				pane:AddMessage(line.text, line.r, line.g, line.b, line.chatTypeID, line.accessID, line.typeID, line.serial)
			end
		end
		serial = serial + 1
		pane:AddMessage(shown, r, g, b, chatTypeID, accessID, typeID, serial)
		if kind == "group" then
			combo:Keep(target, {
				text = shown, r = r, g = g, b = b, chatTypeID = chatTypeID, accessID = accessID, typeID = typeID,
				serial = serial,
			})
		elseif kind then
			combo:Keep(target, serial)
		end
		if not backfilling and when == nil then
			if merged then
				mergedSerials = mergedSerials or {}
				mergedSerials[serial] = true
				win:StartMergeHighlight(pane, mergedSerials, r, g, b)
			elseif pane:IsVisible() then
				pane.glideSerials = pane.glideSerials or {}
				pane.glideSerials[serial] = true
			end
			win:CountUnread(pane, chatTypeID)
			win:CheckFlashGap(pane, chatTypeID)
		end
	end
	if ns.History and ns.History.Restore then
		local lastAge
		ns.History:Restore(id, function(text, r, g, b, chatTypeID, when, count, won)
			local age = AgeOf(when)
			if age then
				lastAge = age
			end
			local shown = ns.Transform:Apply(text, when, won)
			if shown ~= nil then
				if Combo and type(count) == "number" and count > 1 then
					shown = shown .. Combo:Counter(count)
				end
				pane.addAge = age or lastAge
				pane:AddMessage(shown, r, g, b, chatTypeID)
			end
		end)
	end
	ns.Source:Backfill(id, sink)
	pane.addAge = nil
	ns.Source:RegisterSink(id, sink)
	Window.sinkOwner[id] = pane
	backfilling = false
end

function WindowMixin:ReleasePane(id)
	local pane = self.panes[id]
	if not pane then
		return
	end
	if Window.sinkOwner[id] == pane then
		Window.sinkOwner[id] = nil
		ns.Source:RegisterSink(id, nil)
	end
	self.panes[id] = nil
	if self.activePane == pane then
		self.activePane = nil
	end
	StopPaneMotion(pane)
	SetPeek(pane, 0)
	pane.unread = nil
	pane:Hide()
	pane:Clear()
	local bottom = pane.bottomButton
	if bottom and bottom.flashing then
		bottom.flashing = false
		bottom.flashAnim:Stop()
		bottom.flash:Hide()
		bottom:Disable()
	end
	pane.id = nil
	pane.nativeFrame = nil
	pane.chatType, pane.chatTarget = nil, nil
	tinsert(self.freePanes, pane)
end

function WindowMixin:ReadFrameType(frame)
	if not frame then
		return nil, nil
	end
	local chatType, chatTarget = frame.chatType, frame.chatTarget
	if issecretvalue(chatType) then
		chatType = nil
	end
	if issecretvalue(chatTarget) then
		chatTarget = nil
	end
	return chatType, chatTarget
end

function WindowMixin:PaneIsStale(pane, tab)
	local chatType, chatTarget = self:ReadFrameType(tab.frame)
	return pane.nativeFrame ~= tab.frame or pane.chatType ~= chatType or pane.chatTarget ~= chatTarget
end

function WindowMixin:LeaveCombatLog()
	local frame = self.logFrame
	self.logFrame = nil
	if not frame or Window.logOwner ~= self then
		return
	end
	Window.logOwner = nil
	if frame.isDocked then
		local dock = _G.GENERAL_CHAT_DOCK
		if dock and dock.primary then
			frame:ClearAllPoints()
			frame:SetAllPoints(dock.primary)
		end
		frame:Hide()
	end
end

function WindowMixin:AnchorLog()
	local frame = self.logFrame
	if frame and Window.logOwner == self and frame.isDocked then
		frame:ClearAllPoints()
		frame:SetAllPoints(self.frame)
	end
end

function WindowMixin:OnDockUpdated()
	local frame = self.logFrame
	if frame then
		if frame.isDocked and not frame:IsShown() then
			frame:Show()
		end
		return
	end
	local log = self.logTab and self.logTab.frame
	if log and log.isDocked and log:IsShown() then
		log:Hide()
	end
end

function WindowMixin:SelectTab(id, fromUser)
	local tab = self.tabsByID[id]
	if not tab then
		return
	end
	self.selected = id
	if fromUser then
		self.userSelected = true
		if ns.db then
			ns.db.selected = ns.db.selected or {}
			ns.db.selected[self.index] = id
		end
	end

	local selectedPane = self.panes[id]
	if selectedPane then
		selectedPane.unread = 0
	end
	if self.strip then
		self.strip:SetSelected(id)
		if self.strip.SetUnread then
			self.strip:SetUnread(id, 0)
		end
		self.strip:SetFlash(id, false)
	end

	if tab.isCombatLog then
		for _, pane in pairs(self.panes) do
			StopPaneMotion(pane)
			pane:Hide()
		end
		self.activePane = nil
		self:SetArtShown(false)
		self.logFrame = tab.frame
		if tab.frame then
			Window.logOwner = self
			self:AnchorLog()
			tab.frame:Show()
		end
		self:NotifySelected(tab, fromUser)
		return
	end

	self:LeaveCombatLog()
	local pane = self.panes[id]
	local previous = self.activePane
	local motion = ns.Motion
	local fade = fromUser and motion ~= nil and motion:Enabled() and pane ~= nil and previous ~= nil
		and previous ~= pane and previous:IsShown()
	for otherID, other in pairs(self.panes) do
		if otherID ~= id and not (fade and other == previous) then
			StopPaneMotion(other)
			other:Hide()
		end
	end
	self.activePane = pane
	self:SetArtShown(true)
	if pane then
		if fade then
			self:FadeThrough(previous, pane)
		else
			if motion then
				motion:Stop(pane, "alpha")
			end
			pane:SetAlpha(1)
			pane:Show()
		end
	end
	self:RefreshFromNative()
	local log = self.logTab and self.logTab.frame
	if log and log.isDocked and log:IsShown() then
		log:Hide()
	end
	self:NotifySelected(tab, fromUser)
end

local FADE_OUT_PART = 0.09
local FADE_IN_PART = 0.21

function WindowMixin:FadeThrough(outgoing, incoming)
	local motion = ns.Motion
	local win = self
	local outFrom = motion:Value(outgoing, "alpha") or outgoing:GetAlpha()
	motion:Stop(outgoing, "glide")
	if outgoing.glide and outgoing.glide ~= 0 then
		SetGlide(outgoing, 0)
	end
	motion:Tween(outgoing, "alpha", outFrom, 0, FADE_OUT_PART, "emphasizedAccelerate",
		function(value)
			outgoing:SetAlpha(value)
		end,
		function()
			if win.activePane ~= outgoing then
				outgoing:Hide()
			end
			outgoing:SetAlpha(1)
		end)
	local inFrom = motion:Value(incoming, "alpha") or 0
	if not incoming:IsShown() then
		inFrom = 0
	end
	incoming:SetAlpha(inFrom)
	incoming:Show()
	motion:Tween(incoming, "alpha", inFrom, 1, FADE_IN_PART, "emphasizedDecelerate", function(value)
		incoming:SetAlpha(value)
	end, nil, FADE_OUT_PART)
end

function WindowMixin:NotifySelected(tab, fromUser)
	local layout = ns.Layout
	if layout and layout.OnTabSelected then
		layout:OnTabSelected(self, tab, fromUser and true or false)
	end
end

function WindowMixin:SetTabs(tabs)
	local byID = {}
	local logTab
	for _, tab in ipairs(tabs) do
		byID[tab.id] = tab
		if tab.isCombatLog then
			logTab = tab
		end
	end

	for id, pane in pairs(self.panes) do
		local tab = byID[id]
		if not tab or tab.isCombatLog or self:PaneIsStale(pane, tab) then
			self:ReleasePane(id)
		end
	end
	for _, tab in ipairs(tabs) do
		if not tab.isCombatLog and not self.panes[tab.id] then
			self:AddPane(tab)
		end
	end

	self.tabs = tabs
	self.tabsByID = byID
	self.logTab = logTab
	if self.logFrame and not (logTab and logTab.frame == self.logFrame) then
		self:LeaveCombatLog()
	end

	if self.strip then
		self.strip:SetTabs(tabs)
	end

	local want = self.selected
	if not self.userSelected then
		local saved = ns.db and ns.db.selected and ns.db.selected[self.index]
		if saved and byID[saved] then
			want = saved
		end
	end
	if not (want and byID[want]) then
		want = tabs[1] and tabs[1].id
	end
	if want then
		self:SelectTab(want, false)
	else
		self.selected = nil
		self.activePane = nil
		if self.strip then
			self.strip:SetSelected(nil)
		end
	end
end

local function Clamp(value, low, high)
	if high < low then
		high = low
	end
	return max(low, min(high, value))
end

function Window.RectOf(frame)
	if not frame or not frame.GetRect then
		return nil
	end
	local left, bottom, width, height = frame:GetRect()
	if not left then
		return nil
	end
	local parentScale = UIParent:GetEffectiveScale()
	local scale = frame:GetEffectiveScale()
	if parentScale and parentScale > 0 and scale then
		local factor = scale / parentScale
		left, bottom, width, height = left * factor, bottom * factor, width * factor, height * factor
	end
	return left, bottom, width, height
end

function WindowMixin:ApplyGeometry(state)
	local frame = self.frame
	local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
	local width = Clamp(state.width or 430, MIN_WIDTH, screenWidth - MARGIN_LEFT - MARGIN_RIGHT)
	local height = Clamp(state.height or 120, MIN_HEIGHT, screenHeight - MARGIN_TOP - MARGIN_BOTTOM)
	local point = state.point or "BOTTOMLEFT"
	frame:ClearAllPoints()
	frame:SetPoint(point, UIParent, state.relativePoint or point, state.x or 0, state.y or 0)
	frame:SetSize(width, height)
	self.locked = state.locked and true or false
end

function WindowMixin:SavePosition()
	if not ns.db then
		return
	end
	local left, bottom, width, height = Window.RectOf(self.frame)
	if not left then
		local state = ns.db.windows and ns.db.windows[self.index]
		if state then
			self:ApplyGeometry(state)
		end
		return
	end
	local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
	left = Clamp(left, MARGIN_LEFT, screenWidth - MARGIN_RIGHT - width)
	bottom = Clamp(bottom, MARGIN_BOTTOM, screenHeight - MARGIN_TOP - height)

	local horiz, vert, x, y
	if left + width / 2 > screenWidth / 2 then
		horiz, x = "RIGHT", (left + width) - screenWidth
	else
		horiz, x = "LEFT", left
	end
	if bottom + height / 2 > screenHeight / 2 then
		vert, y = "TOP", (bottom + height) - screenHeight
	else
		vert, y = "BOTTOM", bottom
	end
	local point = vert .. horiz

	ns.db.windows = ns.db.windows or {}
	local state = ns.db.windows[self.index]
	if not state then
		state = {}
		ns.db.windows[self.index] = state
	end
	state.point, state.relativePoint, state.x, state.y = point, point, x, y
	state.width, state.height = width, height
	state.locked = self.locked and true or false
	self:ApplyGeometry(state)

	local layout = ns.Layout
	if layout and layout.NotifyWindowsChanged then
		layout:NotifyWindowsChanged()
	end
end

function WindowMixin:StartMove()
	if self:IsLocked() or self.moving or self.sizing then
		return
	end
	if GameTooltip then
		GameTooltip:Hide()
	end
	local left, bottom = Window.RectOf(self.frame)
	if not left then
		return
	end
	-- Not StartMoving: it left the window with no anchor points (seen in game), so the move is done by hand.
	local cursorX, cursorY = Window.CursorPosition()
	self:BeginMove(cursorX - left, cursorY - bottom)
	self:Focus()
end

function WindowMixin:Focus()
	local layout = ns.Layout
	if layout and layout.SetActive then
		layout:SetActive(self)
	end
end

function Window.CursorPosition()
	local scale = UIParent:GetEffectiveScale()
	local x, y = GetCursorPosition()
	return x / scale, y / scale
end

function WindowMixin:BeginMove(offsetX, offsetY)
	self.moveOffsetX, self.moveOffsetY = offsetX, offsetY
	self.moving = true
	self:UpdateMove()
end

function WindowMixin:UpdateMove()
	if self.sizing then
		if IsMouseButtonDown("LeftButton") then
			self:UpdateSize()
		else
			self:StopSize()
		end
		return
	end
	if not self.moving then
		return
	end
	if not IsMouseButtonDown("LeftButton") then
		self:StopMove()
		return
	end
	local cursorX, cursorY = Window.CursorPosition()
	local frame = self.frame
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cursorX - self.moveOffsetX, cursorY - self.moveOffsetY)
end

function WindowMixin:StopMove()
	if not self.moving then
		return
	end
	local cursorX, cursorY = Window.CursorPosition()
	local frame = self.frame
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cursorX - self.moveOffsetX, cursorY - self.moveOffsetY)
	self.moving = nil
	local layout = ns.Layout
	if layout and layout.TryMergeAtCursor and layout:TryMergeAtCursor(self) then
		return
	end
	self:SavePosition()
end

function WindowMixin:StartSize()
	if self:IsLocked() or self.moving or self.sizing then
		return
	end
	local left, bottom, width, height = Window.RectOf(self.frame)
	if not left then
		return
	end
	local cursorX, cursorY = Window.CursorPosition()
	self.sizeStart = { left = left, top = bottom + height, width = width, height = height, x = cursorX, y = cursorY }
	self.sizing = true
	self:Focus()
end

function WindowMixin:UpdateSize()
	local start = self.sizeStart
	if not start then
		return
	end
	local cursorX, cursorY = Window.CursorPosition()
	local width = Clamp(start.width + (cursorX - start.x), MIN_WIDTH, MAX_WIDTH)
	local height = Clamp(start.height - (cursorY - start.y), MIN_HEIGHT, MAX_HEIGHT)
	local frame = self.frame
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", start.left, start.top)
	frame:SetSize(width, height)
end

function WindowMixin:StopSize()
	if not self.sizing then
		return
	end
	self:UpdateSize()
	self.sizing = nil
	self.sizeStart = nil
	if self.grip then
		self.grip:SetButtonState("NORMAL", false)
		self.grip:GetHighlightTexture():Show()
	end
	self:SavePosition()
end

function WindowMixin:OnTabDragStart(id)
	if self:IsLocked() then
		return
	end
	local tabs = self.tabs
	local layout = ns.Layout
	if #tabs > 1 and tabs[1].id ~= id and layout and layout.PullOutTab then
		layout:PullOutTab(id, self)
	else
		self:StartMove()
	end
end

function WindowMixin:IsLocked()
	return self.locked or (ns.config and ns.config.lockWindows == true) or false
end

function Window:SetAllLocked(locked)
	if ns.config then
		ns.config.lockWindows = locked and true or false
	end
	self:RefreshLocks()
	ns.Print(locked and "all windows locked." or "windows unlocked (a window locked on its own stays locked).")
end

function Window:RefreshLocks()
	for _, win in pairs(self.list) do
		if not win.destroyed then
			win:UpdateLocked()
		end
	end
end

function WindowMixin:UpdateLocked()
	if self.grip then
		self.grip:SetShown(not self:IsLocked())
	end
end

function WindowMixin:SetLocked(locked)
	self.locked = locked and true or false
	if ns.db then
		ns.db.windows = ns.db.windows or {}
		local state = ns.db.windows[self.index]
		if state then
			state.locked = self.locked
		end
	end
	self:UpdateLocked()
end

function Window:Create(index)
	local existing = self.list[index]
	if existing then
		return existing
	end

	local win = {}
	for key, value in pairs(WindowMixin) do
		win[key] = value
	end
	win.index = index
	win.fade = 0
	win.mouseOutTime = 0
	win.baseAlpha = MIN_HOVER_ALPHA
	win.panes = {}
	win.freePanes = {}
	win.tabs = {}
	win.tabsByID = {}

	Window.serial = Window.serial + 1
	local frameName = "BullyChatWindow" .. Window.serial
	local frame = CreateFrame("Frame", frameName, UIParent, "FloatingBorderedFrame")
	win.frame = frame
	frame:SetFrameStrata("LOW")
	frame:SetFrameLevel(5)
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:SetResizable(true)
	if frame.SetDontSavePosition then
		frame:SetDontSavePosition(true)
	end
	frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)

	local state = ns.db and ns.db.windows and ns.db.windows[index]
	win:ApplyGeometry(state or { point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = 32, y = 95, width = 430, height = 120 })

	win:UpdateBackground()

	win.textures = {}
	win.borderTextures = {}
	win.nativeBorder = true
	for _, suffix in ipairs(TEXTURE_SUFFIXES) do
		local texture = _G[frameName .. suffix]
		if texture then
			win.textures[#win.textures + 1] = texture
			if suffix == "Background" then
				win.background = texture
			else
				win.borderTextures[#win.borderTextures + 1] = texture
			end
		end
	end
	win.background = win.background or frame.Background

	local scrollBar = CreateFrame("Frame", frameName .. "ScrollBar", frame)
	win.scrollBar = scrollBar
	scrollBar:SetWidth(SCROLLBAR_WIDTH)
	scrollBar:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
	scrollBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)

	local typingAnchor = CreateFrame("Frame", nil, frame)
	win.typingAnchor = typingAnchor
	typingAnchor:SetFrameLevel(frame:GetFrameLevel() + 6)
	typingAnchor:EnableMouse(false)
	typingAnchor:SetAlpha(0)
	typingAnchor:Hide()
	win.typingProgress = 0
	win:UpdateTypingAnchor()

	win.strip = ns.Tabs:Create(win)
	win.strip.onSelect = function(id)
		win:SelectTab(id, true)
	end
	win.strip.onDragStart = function(id)
		win:OnTabDragStart(id)
	end
	win.strip.onDragStop = function()
		win:StopMove()
	end

	local grip = CreateFrame("Button", nil, frame)
	win.grip = grip
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", frame.Background, "BOTTOMRIGHT", 0, 0)
	grip:SetFrameLevel(frame:GetFrameLevel() + 10)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function(self)
		if win:IsLocked() then
			return
		end
		self:SetButtonState("PUSHED", true)
		self:GetHighlightTexture():Hide()
		win:StartSize()
	end)
	grip:SetScript("OnMouseUp", function()
		win:StopSize()
	end)

	local events = CreateFrame("Frame", nil, frame)
	win.events = events
	events:RegisterEvent("UPDATE_CHAT_COLOR")
	events:RegisterEvent("UPDATE_CHAT_WINDOWS")
	events:SetScript("OnEvent", function(_, event, ...)
		if event == "UPDATE_CHAT_COLOR" then
			win:OnChatColor(...)
		else
			win:RefreshFromNative()
		end
	end)

	frame:SetScript("OnUpdate", function(_, elapsed)
		win:OnUpdate(elapsed)
	end)

	self.list[index] = win
	self:InstallHooks()
	self:RegisterDisplay()
	win:UpdateLocked()
	win:ApplyDisplay()
	return win
end

function Window:RegisterDisplay()
	if self.displayRegistered then
		return
	end
	local display = ns.Display
	if not display or not display.RegisterCallback then
		return
	end
	self.displayRegistered = true
	display:RegisterCallback(function(key)
		for _, win in pairs(Window.list) do
			if not win.destroyed then
				win:ApplyDisplay(key)
			end
		end
	end)
	local layout = ns.Layout
	if layout and layout.RegisterCallback then
		layout:RegisterCallback("WindowsChanged", function()
			for _, win in pairs(Window.list) do
				if not win.destroyed then
					win:UpdateBackground()
				end
			end
		end)
	end
end

function Window:Destroy(win)
	if not win or win.destroyed then
		return
	end
	win:StopMove()
	win:SetTabs({})
	win:LeaveCombatLog()
	win.destroyed = true
	win.events:UnregisterAllEvents()
	win.frame:SetScript("OnUpdate", nil)
	win.frame:Hide()
	local borders = ns.Borders
	local overlay = borders and borders.GetOverlay and borders:GetOverlay(win, "chat")
	if overlay then
		overlay:Hide()
	end
	if ns.Motion then
		ns.Motion:StopAll(win)
	end
	win.typingAnchor:Hide()
	if win.strip then
		ns.Tabs:Destroy(win.strip)
	end
	if self.list[win.index] == win then
		self.list[win.index] = nil
	end
end

function Window:InstallHooks()
	if self.hooked then
		return
	end
	self.hooked = true

	local function ForSelected(chatFrame, op, ...)
		if not chatFrame or not chatFrame.GetID then
			return
		end
		local id = chatFrame:GetID()
		for _, win in pairs(Window.list) do
			if win.selected == id then
				op(win, ...)
			end
		end
	end

	if type(_G.FCF_SetWindowColor) == "function" then
		hooksecurefunc("FCF_SetWindowColor", function(chatFrame, r, g, b)
			ForSelected(chatFrame, WindowMixin.SetColor, r, g, b)
		end)
	end
	if type(_G.FCF_SetWindowAlpha) == "function" then
		hooksecurefunc("FCF_SetWindowAlpha", function(chatFrame, alpha)
			ForSelected(chatFrame, WindowMixin.SetBaseAlpha, alpha)
		end)
	end
	if type(_G.FCF_SetChatWindowFontSize) == "function" then
		hooksecurefunc("FCF_SetChatWindowFontSize", function(_, chatFrame)
			chatFrame = chatFrame or (FCF_GetCurrentChatFrame and FCF_GetCurrentChatFrame())
			if not chatFrame or not chatFrame.GetID then
				return
			end
			local id = chatFrame:GetID()
			for _, win in pairs(Window.list) do
				win:RefreshFont(id)
			end
		end)
	end
	if type(_G.FCFDock_UpdateTabs) == "function" then
		hooksecurefunc("FCFDock_UpdateTabs", function()
			for _, win in pairs(Window.list) do
				win:OnDockUpdated()
			end
		end)
	end

	ns.Source:RegisterCallback("AlertFlash", function(id, on)
		for _, win in pairs(Window.list) do
			if not win.destroyed then
				win:OnAlertFlash(id, on)
			end
		end
	end)
	ns.Source:RegisterCallback("MessagesRemoved", function(id, predicate)
		for _, win in pairs(Window.list) do
			if not win.destroyed then
				win:OnMessagesRemoved(id, predicate)
			end
		end
	end)

	local function ReanchorLog()
		local owner = Window.logOwner
		if owner and not owner.destroyed then
			owner:AnchorLog()
		end
	end
	for _, name in ipairs({ "FCFDock_AddChatFrame", "FCFDock_ForceReanchoring" }) do
		if type(_G[name]) == "function" then
			hooksecurefunc(name, ReanchorLog)
		end
	end

	local cvars = CreateFrame("Frame")
	cvars:RegisterEvent("CVAR_UPDATE")
	cvars:SetScript("OnEvent", function(_, _, cvar)
		if issecretvalue(cvar) or cvar ~= "chatMouseScroll" then
			return
		end
		local enabled = GetCVarBool("chatMouseScroll")
		for _, win in pairs(Window.list) do
			for _, pane in pairs(win.panes) do
				pane:EnableMouseWheel(enabled)
			end
			for _, pane in ipairs(win.freePanes) do
				pane:EnableMouseWheel(enabled)
			end
		end
	end)

	local clicks = CreateFrame("Frame")
	if pcall(clicks.RegisterEvent, clicks, "GLOBAL_MOUSE_UP") then
		clicks:SetScript("OnEvent", function()
			if Setting("clickRefreshText") == false then
				return
			end
			for _, win in pairs(Window.list) do
				if not win.destroyed and win.frame:IsVisible() and win:IsHovered() then
					win:RefreshTextFade()
				end
			end
		end)
	end
end
