local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local _G = _G
local CreateFrame = CreateFrame
local hooksecurefunc = hooksecurefunc
local ipairs, pairs, type = ipairs, pairs, type
local format = string.format

local Tabs = {}
ns.Tabs = Tabs

Tabs.list = {}

local SELECTED_OVER = _G.CHAT_FRAME_TAB_SELECTED_MOUSEOVER_ALPHA or 1.0
local SELECTED_REST = _G.CHAT_FRAME_TAB_SELECTED_NOMOUSE_ALPHA or 0.4
local ALERTING_OVER = _G.CHAT_FRAME_TAB_ALERTING_MOUSEOVER_ALPHA or 1.0
local ALERTING_REST = _G.CHAT_FRAME_TAB_ALERTING_NOMOUSE_ALPHA or 1.0
local NORMAL_OVER = _G.CHAT_FRAME_TAB_NORMAL_MOUSEOVER_ALPHA or 0.6
local NORMAL_REST = _G.CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA or 0.2

local DEFAULT_COLOR = { r = 1, g = 0.5, b = 0.25 }

local BADGE_SIZE = 14
local BADGE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local TAB_SIDES_PADDING = 20
local TAB_GAP = 1

local DISPLAY_DEFAULTS = {
	tabBorder = "Blizzard",
	tabPadding = 0,
	tabSpacing = TAB_GAP,
	fadeTabs = true,
	tabRestAlpha = 40,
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

local function IsNative()
	local borders = ns.Borders
	if not (borders and borders.Apply) then
		return true
	end
	return Setting("tabBorder") == "Blizzard"
end

local NATIVE_HEIGHT = 32
local NATIVE_CAP_WIDTH = 16
local NATIVE_TEXT_Y = -5
local NATIVE_STRIP_HEIGHT = 26
local NATIVE_TAB_Y = -2

Tabs.HEIGHT_MIN, Tabs.HEIGHT_MAX, Tabs.HEIGHT_DEFAULT = 16, NATIVE_HEIGHT, NATIVE_HEIGHT
Tabs.WIDTH_MIN, Tabs.WIDTH_MAX, Tabs.WIDTH_DEFAULT = 40, 150, 90
Tabs.STYLE_NAME, Tabs.STYLE_BOTH, Tabs.STYLE_ICON = 1, 2, 3

local function NumberSetting(key, default, low, high)
	local value = ns.config and ns.config[key]
	if type(value) ~= "number" then
		return default
	end
	return math.max(low, math.min(high, value))
end

function Tabs:GetHeight()
	return NumberSetting("tabHeight", self.HEIGHT_DEFAULT, self.HEIGHT_MIN, self.HEIGHT_MAX)
end

function Tabs:GetWidth()
	return NumberSetting("tabWidth", self.WIDTH_DEFAULT, self.WIDTH_MIN, self.WIDTH_MAX)
end

function Tabs:GetStyle()
	return NumberSetting("tabLabels", self.STYLE_BOTH, self.STYLE_NAME, self.STYLE_ICON)
end

function Tabs:GetIcon(id)
	local icons = ns.db and ns.db.tabIcons
	return icons and icons[id]
end

function Tabs:SetIcon(id, icon)
	if not ns.db then
		return
	end
	ns.db.tabIcons = ns.db.tabIcons or {}
	ns.db.tabIcons[id] = icon
	self:RefreshAll()
end

function Tabs:RefreshAll()
	for _, strip in ipairs(self.list) do
		strip:SetTabs(strip.tabs or {})
	end
end

local function GetNativeTab(id)
	return _G["ChatFrame" .. id .. "Tab"]
end

local function GetColorTable(id)
	local nativeTab = GetNativeTab(id)
	return nativeTab and nativeTab.selectedColorTable
end

local function ShowTooltip(button)
	local name = button.tabName
	if type(name) ~= "string" or issecretvalue(name) or not GameTooltip then
		return
	end
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	if GameTooltip_SetTitle and _G.CHAT_TAB_NAME then
		GameTooltip_SetTitle(GameTooltip, format(_G.CHAT_TAB_NAME, name))
	else
		GameTooltip:SetText(name)
	end
	if GameTooltip_AddColoredLine and _G.CHAT_TAB_RIGHT_CLICK and _G.GREEN_FONT_COLOR then
		GameTooltip_AddColoredLine(GameTooltip, _G.CHAT_TAB_RIGHT_CLICK, _G.GREEN_FONT_COLOR)
	end
	GameTooltip:Show()
end

local function CreateButton(strip)
	local button = CreateFrame("Button", nil, strip.frame, "ChatTabArtTemplate")
	button.strip = strip
	button:SetFrameLevel(strip.frame:GetFrameLevel() + 1)

	local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	text:SetSize(50, 8)
	text:SetPoint("CENTER", button, "CENTER", 0, -5)
	text:SetWordWrap(false)
	button:SetFontString(text)
	button.Text = text

	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:Hide()
	button.Icon = icon
	local mask = button:CreateMaskTexture()
	mask:SetAtlas("UI-HUD-ActionBar-IconFrame-Mask")
	mask:SetPoint("CENTER", icon, "CENTER")
	icon:AddMaskTexture(mask)
	button.IconMask = mask
	local ability = {}
	button.ability = ability
	ability.frame = button:CreateTexture(nil, "OVERLAY")
	ability.frame:SetAtlas("UI-HUD-ActionBar-IconFrame")
	ability.highlight = button:CreateTexture(nil, "HIGHLIGHT")
	ability.highlight:SetAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")
	ability.checked = button:CreateTexture(nil, "OVERLAY", nil, 1)
	ability.checked:SetAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")
	ability.checked:SetBlendMode("ADD")
	ability.flash = button:CreateTexture(nil, "OVERLAY", nil, 2)
	ability.flash:SetAtlas("UI-HUD-ActionBar-IconFrame-Flash")
	ability.flash:SetBlendMode("ADD")
	local flashAnim = ability.flash:CreateAnimationGroup()
	flashAnim:SetLooping("REPEAT")
	local fadeIn = flashAnim:CreateAnimation("Alpha")
	fadeIn:SetOrder(1)
	fadeIn:SetDuration(1.0)
	fadeIn:SetFromAlpha(0)
	fadeIn:SetToAlpha(1)
	local fadeOut = flashAnim:CreateAnimation("Alpha")
	fadeOut:SetOrder(2)
	fadeOut:SetDuration(1.0)
	fadeOut:SetFromAlpha(1)
	fadeOut:SetToAlpha(0)
	ability.flashAnim = flashAnim
	for _, key in ipairs({ "frame", "highlight", "checked", "flash" }) do
		ability[key]:Hide()
	end

	local holder = CreateFrame("Frame", nil, button)
	holder:SetSize(1, 1)
	holder:SetFrameLevel(button:GetFrameLevel() + 4)
	local badge = CreateFrame("Frame", nil, holder)
	badge:SetPoint("CENTER", holder, "CENTER")
	badge:SetSize(BADGE_SIZE, BADGE_SIZE)
	badge:Hide()
	local function Disc(layer, sublevel, inset)
		local texture = badge:CreateTexture(nil, layer, nil, sublevel)
		texture:SetPoint("TOPLEFT", badge, "TOPLEFT", inset, -inset)
		texture:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", -inset, inset)
		texture:SetColorTexture(1, 1, 1, 1)
		local mask = badge:CreateMaskTexture()
		mask:SetTexture(BADGE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(texture)
		texture:AddMaskTexture(mask)
		return texture
	end
	local shadow = Disc("ARTWORK", 0, 0)
	shadow:SetVertexColor(0, 0, 0, 0.7)
	local fill = Disc("ARTWORK", 1, 1)
	local count = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	count:SetPoint("CENTER", badge, "CENTER", 0.5, 0)
	count:SetShadowOffset(0, 0)
	button.badge = { holder = holder, frame = badge, fill = fill, count = count }

	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	button:RegisterForDrag("LeftButton")
	local function EndDrag(self)
		self:SetScript("OnUpdate", nil)
		if not self.dragging then
			return
		end
		self.dragging = nil
		local strip = self.strip
		if strip.onDragStop then
			strip.onDragStop(self.id)
		end
	end
	button:SetScript("OnDragStart", function(self)
		local strip = self.strip
		self.dragging = true
		if strip.onDragStart then
			strip.onDragStart(self.id)
		end
		self:SetScript("OnUpdate", function(updating)
			if not IsMouseButtonDown("LeftButton") then
				EndDrag(updating)
			end
		end)
	end)
	button:SetScript("OnDragStop", EndDrag)
	button:SetScript("OnHide", EndDrag)

	button:SetScript("OnClick", function(self, mouseButton)
		local id = self.id
		if not id then
			return
		end
		if mouseButton == "RightButton" then
			if FCF_Tab_OnClick and self:GetID() == id then
				FCF_Tab_OnClick(self, "RightButton")
			end
		else
			if self.strip.onSelect then
				self.strip.onSelect(id)
			end
		end
		if _G.SOUNDKIT and PlaySound then
			PlaySound(_G.SOUNDKIT.U_CHAT_SCROLL_BUTTON)
		end
	end)
	button:SetScript("OnEnter", ShowTooltip)
	button:SetScript("OnLeave", function()
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)

	return button
end

local function ApplyColors(button, selected, alerting)
	if not button.native then
		button.ActiveLeft:Hide()
		button.ActiveMiddle:Hide()
		button.ActiveRight:Hide()
		button.ability.checked:Hide()
		local colorTable = GetColorTable(button.id)
		local normal = _G.NORMAL_FONT_COLOR
		if colorTable then
			local dim = selected and 1 or 0.7
			button.Text:SetTextColor(colorTable.r * dim, colorTable.g * dim, colorTable.b * dim)
			button.glow:SetVertexColor(colorTable.r, colorTable.g, colorTable.b)
		else
			if selected then
				button.Text:SetTextColor(normal and normal.r or 1, normal and normal.g or 0.82, normal and normal.b or 0)
			else
				button.Text:SetTextColor(0.75, 0.75, 0.75)
			end
			button.glow:SetVertexColor(DEFAULT_COLOR.r, DEFAULT_COLOR.g, DEFAULT_COLOR.b)
		end
		local borders = ns.Borders
		if borders and borders.SetOverlayAlpha and button.borderHolder then
			borders:SetOverlayAlpha(button.borderHolder, "tab", (selected or alerting) and 1 or 0.5)
		end
		return
	end
	if button.abilityMode then
		button.ability.checked:SetShown(selected)
		button.ActiveLeft:Hide()
		button.ActiveMiddle:Hide()
		button.ActiveRight:Hide()
		local colorTable = GetColorTable(button.id)
		local normal = _G.NORMAL_FONT_COLOR
		if colorTable then
			button.Text:SetTextColor(colorTable.r, colorTable.g, colorTable.b)
		elseif selected and normal then
			button.Text:SetTextColor(normal.r, normal.g, normal.b)
		else
			button.Text:SetTextColor(0.75, 0.75, 0.75)
		end
		return
	end
	local colorTable = GetColorTable(button.id)
	local r, g, b
	if colorTable then
		r, g, b = colorTable.r, colorTable.g, colorTable.b
	else
		r, g, b = DEFAULT_COLOR.r, DEFAULT_COLOR.g, DEFAULT_COLOR.b
	end

	button.ActiveLeft:SetShown(selected)
	button.ActiveMiddle:SetShown(selected)
	button.ActiveRight:SetShown(selected)

	if colorTable then
		button.Text:SetTextColor(r, g, b)
	else
		local normal = _G.NORMAL_FONT_COLOR
		if normal then
			button.Text:SetTextColor(normal.r, normal.g, normal.b)
		else
			button.Text:SetTextColor(1, 0.82, 0)
		end
	end

	button.ActiveLeft:SetVertexColor(r, g, b)
	button.ActiveMiddle:SetVertexColor(r, g, b)
	button.ActiveRight:SetVertexColor(r, g, b)
	button.HighlightLeft:SetVertexColor(r, g, b)
	button.HighlightMiddle:SetVertexColor(r, g, b)
	button.HighlightRight:SetVertexColor(r, g, b)
	button.glow:SetVertexColor(r, g, b)
end

local function ApplyAlpha(button, selected, alerting, fade)
	local restPercent = tonumber(Setting("tabRestAlpha")) or DISPLAY_DEFAULTS.tabRestAlpha
	restPercent = math.max(0, math.min(100, restPercent)) / 100
	if not Setting("fadeTabs") then
		fade = 1
	end
	local over, rest
	if selected then
		over, rest = SELECTED_OVER, restPercent
	elseif alerting then
		over, rest = ALERTING_OVER, ALERTING_REST
	else
		over, rest = NORMAL_OVER, restPercent / 2
	end
	button:SetAlpha(rest + (over - rest) * fade)
end

local CAP_KEYS = { "Left", "Right", "ActiveLeft", "ActiveRight", "HighlightLeft", "HighlightRight" }
local MIDDLE_KEYS = { "Middle", "ActiveMiddle", "HighlightMiddle", "glow" }

local function ApplySize(button, height)
	local scale = height / NATIVE_HEIGHT
	for _, key in ipairs(CAP_KEYS) do
		button[key]:SetSize(NATIVE_CAP_WIDTH * scale, height)
	end
	for _, key in ipairs(MIDDLE_KEYS) do
		button[key]:SetHeight(height)
	end
	button:SetHeight(height)
end

local CHAT_ART_KEYS = { "Left", "Middle", "Right", "HighlightLeft", "HighlightMiddle", "HighlightRight" }

local function SetChatArtShown(button, shown)
	for _, key in ipairs(CHAT_ART_KEYS) do
		button[key]:SetShown(shown)
	end
	if not shown then
		button.ActiveLeft:Hide()
		button.ActiveMiddle:Hide()
		button.ActiveRight:Hide()
	end
end

local ICON_FRAME_RATIO = 46 / 45
local MASK_RATIO = 45 / 31
local ABILITY_GAP = 4

local function AbilitySize(height)
	return math.max(12, math.floor(height * 0.75 + 0.5))
end

local function LayoutAbility(button, name, icon, showName, height, maxWidth, pad, native)
	local size = AbilitySize(height)
	local ability = button.ability
	local iconTexture = button.Icon
	iconTexture:SetTexture(icon)
	iconTexture:ClearAllPoints()
	iconTexture:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 1 + pad, 1)
	iconTexture:SetSize(size, size)
	button.IconMask:SetSize(size * MASK_RATIO, size * MASK_RATIO)
	iconTexture:Show()
	for _, key in ipairs({ "frame", "highlight", "checked", "flash" }) do
		local texture = ability[key]
		texture:ClearAllPoints()
		texture:SetPoint("TOPLEFT", iconTexture, "TOPLEFT")
		texture:SetSize(size * ICON_FRAME_RATIO, size)
	end
	ability.frame:SetShown(native)
	ability.highlight:SetShown(native)

	local text = button.Text
	text:ClearAllPoints()
	if not showName then
		button:SetText("")
		text:Hide()
		button:SetWidth(size + 2 + pad * 2)
		return
	end
	button:SetText(name)
	text:Show()
	text:SetPoint("LEFT", iconTexture, "RIGHT", ABILITY_GAP, 0)
	local room = math.max(1, maxWidth - size - ABILITY_GAP - 4)
	local textWidth = room
	if not issecretvalue(name) then
		text:SetWidth(0)
		textWidth = math.min(room, math.ceil(text:GetStringWidth()))
	end
	text:SetWidth(textWidth)
	button:SetWidth(1 + size + ABILITY_GAP + textWidth + 4 + pad * 2)
end

local function LayoutChatTab(button, name, height, maxWidth, pad, native)
	local textY = native and (NATIVE_TEXT_Y * height / NATIVE_HEIGHT) or 0
	button.Icon:Hide()
	for _, key in ipairs({ "frame", "highlight", "checked", "flash" }) do
		button.ability[key]:Hide()
	end
	local text = button.Text
	button:SetText(name)
	text:Show()
	if issecretvalue(name) then
		text:SetWidth(math.max(1, maxWidth - TAB_SIDES_PADDING))
		button:SetWidth(maxWidth)
	elseif type(PanelTemplates_TabResize) == "function" then
		PanelTemplates_TabResize(button, 0, nil, nil, maxWidth)
	else
		text:SetWidth(math.max(1, maxWidth - TAB_SIDES_PADDING))
		button:SetWidth(maxWidth)
	end
	button:SetWidth(button:GetWidth() + pad * 2)
	text:ClearAllPoints()
	text:SetPoint("CENTER", button, "CENTER", 0, textY)
end

local function ApplyLabel(button, name, icon, style, height, maxWidth, pad, native)
	button.tabName = name
	button.native = native
	local abilityMode = icon ~= nil and style ~= Tabs.STYLE_NAME
	local wasAbility = button.abilityMode
	button.abilityMode = abilityMode
	if wasAbility ~= abilityMode and button.glowing then
		button.glowing = nil
		button.glow.FlashAnim:Stop()
		button.glow:Hide()
		button.ability.flashAnim:Stop()
		button.ability.flash:Hide()
	end
	SetChatArtShown(button, not abilityMode and native)
	if abilityMode then
		LayoutAbility(button, name, icon, style ~= Tabs.STYLE_ICON, height, maxWidth, pad, native)
	else
		LayoutChatTab(button, name, height, maxWidth, pad, native)
	end
	if not native then
		button:SetHeight(AbilitySize(height) + 2)
	end
end

local function ApplyBorder(button)
	local borders = ns.Borders
	if not (borders and borders.Apply and ns.Display) then
		return
	end
	local holder = button.borderHolder
	if not holder then
		holder = {}
		button.borderHolder = holder
	end
	pcall(borders.Apply, borders, holder, button, "tab")
end

local function HideBorder(button)
	local borders = ns.Borders
	local holder = button.borderHolder
	if borders and borders.GetOverlay and holder then
		local overlay = borders:GetOverlay(holder, "tab")
		if overlay then
			overlay:Hide()
		end
	end
end

local function GlowParts(button)
	if button.abilityMode then
		return button.ability.flash, button.ability.flashAnim
	end
	return button.glow, button.glow.FlashAnim
end

local function StopGlow(button)
	button.glowing = nil
	for _, pair in ipairs({ { button.glow, button.glow.FlashAnim }, { button.ability.flash, button.ability.flashAnim } }) do
		pair[2]:Stop()
		pair[1]:SetAlpha(1)
		pair[1]:Hide()
	end
end

local function StartGlow(button)
	local texture, anim = GlowParts(button)
	if anim:IsPlaying() then
		return
	end
	button.glowing = true
	texture:SetAlpha(0)
	texture:Show()
	anim:Play()
end

local function BadgesEnabled()
	return not (ns.config and ns.config.tabBadges == false)
end

local function PlaceBadge(button)
	local badge = button.badge
	local scale = Tabs:GetHeight() / NATIVE_HEIGHT
	local size = math.max(10, math.floor(BADGE_SIZE * scale + 0.5))
	badge.frame:SetSize(size, size)
	badge.holder:ClearAllPoints()
	if button.abilityMode then
		badge.holder:SetPoint("CENTER", button.Icon, "TOPRIGHT", -2, -2)
	elseif button.native then
		badge.holder:SetPoint("CENTER", button, "TOPRIGHT", -8 * scale, -10 * scale)
	else
		badge.holder:SetPoint("CENTER", button, "TOPRIGHT", -2, -2)
	end
end

local WHISPER_FALLBACK = { r = 1, g = 0.5, b = 1 }

local function PaintBadge(button, info)
	local badge = button.badge
	local number = info and info.count or 0
	badge.count:SetText(number >= 10 and "+" or tostring(math.max(1, number)))
	local whisper = ChatTypeInfo and ChatTypeInfo.WHISPER
	local r = info and info.r or (whisper and whisper.r) or WHISPER_FALLBACK.r
	local g = info and info.g or (whisper and whisper.g) or WHISPER_FALLBACK.g
	local b = info and info.b or (whisper and whisper.b) or WHISPER_FALLBACK.b
	badge.fill:SetVertexColor(r, g, b, 1)
	if 0.299 * r + 0.587 * g + 0.114 * b > 0.55 then
		badge.count:SetTextColor(0.08, 0.08, 0.08)
	else
		badge.count:SetTextColor(1, 1, 1)
	end
end

local function ShowBadge(button, info, instant)
	local badge = button.badge
	PaintBadge(button, info)
	if button.badgeShown then
		return
	end
	button.badgeShown = true
	PlaceBadge(button)
	badge.frame:Show()
	local motion = ns.Motion
	if instant or not motion then
		if motion then
			motion:Stop(badge, "scale")
		end
		badge.frame:SetScale(1)
		return
	end
	local from = motion:Value(badge, "scale") or 0.01
	motion:Tween(badge, "scale", from, 1, motion.DURATION.short4, "emphasizedDecelerate", function(value)
		badge.frame:SetScale(math.max(0.01, value))
	end)
end

local function HideBadge(button, instant)
	local badge = button.badge
	if not button.badgeShown then
		if instant then
			if ns.Motion then
				ns.Motion:Stop(badge, "scale")
			end
			badge.frame:Hide()
			badge.frame:SetScale(1)
		end
		return
	end
	button.badgeShown = nil
	local motion = ns.Motion
	if instant or not motion then
		if motion then
			motion:Stop(badge, "scale")
		end
		badge.frame:Hide()
		badge.frame:SetScale(1)
		return
	end
	local from = motion:Value(badge, "scale") or 1
	motion:Tween(badge, "scale", from, 0.01, motion.DURATION.short3, "emphasizedAccelerate",
		function(value)
			badge.frame:SetScale(math.max(0.01, value))
		end,
		function()
			badge.frame:Hide()
			badge.frame:SetScale(1)
		end)
end

local function ShowAlert(button, info, instant)
	if BadgesEnabled() then
		StopGlow(button)
		ShowBadge(button, info, instant)
	else
		HideBadge(button, true)
		StartGlow(button)
	end
end

local function HideAlert(button, instant)
	StopGlow(button)
	HideBadge(button, instant)
end

local StripMixin = {}

function StripMixin:Refresh()
	local selectedID = self.selected
	for _, button in ipairs(self.buttons) do
		if button:IsShown() then
			local selected = button.id == selectedID
			ApplyColors(button, selected, self.alerting[button.id])
			ApplyAlpha(button, selected, self.alerting[button.id], self.fade)
		end
	end
end

function StripMixin:SetTabs(tabs)
	local buttons = self.buttons
	local present = {}
	local previous
	self.tabs = tabs

	local height = Tabs:GetHeight()
	local maxWidth = Tabs:GetWidth()
	local style = Tabs:GetStyle()
	local scale = height / NATIVE_HEIGHT
	self.frame:SetHeight(NATIVE_STRIP_HEIGHT * scale)
	local native = IsNative()
	local tabY = native and (NATIVE_TAB_Y * scale) or 1
	local pad = math.max(0, tonumber(Setting("tabPadding")) or 0)
	local gap = tonumber(Setting("tabSpacing")) or TAB_GAP

	for index, tab in ipairs(tabs) do
		local button = buttons[index]
		if not button then
			button = CreateButton(self)
			buttons[index] = button
		end
		local id = tab.id
		present[id] = true
		if button.id ~= id then
			HideAlert(button, true)
		end
		button.id = id
		button:SetID(id)
		ApplySize(button, height)
		ApplyLabel(button, tab.name, Tabs:GetIcon(id), style, height, maxWidth, pad, native)

		button:ClearAllPoints()
		if previous then
			button:SetPoint("LEFT", previous, "RIGHT", gap, 0)
		else
			button:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 0, tabY)
		end
		previous = button
		button:Show()
		ApplyBorder(button)
		if self.alerting[id] then
			HideBadge(button, true)
			ShowAlert(button, self.unread[id], true)
		else
			HideAlert(button, true)
		end
	end

	for index = #tabs + 1, #buttons do
		local button = buttons[index]
		HideAlert(button, true)
		HideBorder(button)
		button.id = nil
		button:Hide()
	end

	for id in pairs(self.alerting) do
		if not present[id] then
			self.alerting[id] = nil
		end
	end
	for id in pairs(self.unread) do
		if not present[id] then
			self.unread[id] = nil
		end
	end

	self:Refresh()
end

function StripMixin:SetSelected(id)
	self.selected = id
	self:Refresh()
end

function StripMixin:SetFlash(id, on)
	on = on and true or false
	if on then
		self.alerting[id] = true
	else
		self.alerting[id] = nil
	end
	for _, button in ipairs(self.buttons) do
		if button:IsShown() and button.id == id then
			if on then
				ShowAlert(button, self.unread[id])
			else
				HideAlert(button)
			end
		end
	end
	self:Refresh()
end

function StripMixin:SetUnread(id, count, r, g, b)
	if not count or count <= 0 then
		self.unread[id] = nil
	else
		self.unread[id] = { count = count, r = r, g = g, b = b }
	end
	if not self.alerting[id] then
		return
	end
	for _, button in ipairs(self.buttons) do
		if button:IsShown() and button.id == id and button.badgeShown then
			PaintBadge(button, self.unread[id])
		end
	end
end

function StripMixin:SetFade(fade)
	self.fade = fade or 0
	self:Refresh()
end

function Tabs:Create(win)
	local strip = {}
	for key, value in pairs(StripMixin) do
		strip[key] = value
	end
	strip.win = win
	strip.buttons = {}
	strip.alerting = {}
	strip.unread = {}
	strip.fade = 0
	strip.selected = nil
	strip.onSelect = nil
	strip.onDragStart = nil
	strip.onDragStop = nil

	local parent = win.frame
	local frame = CreateFrame("Frame", nil, parent)
	strip.frame = frame
	frame:SetHeight(NATIVE_STRIP_HEIGHT * self:GetHeight() / NATIVE_HEIGHT)
	local anchor = parent.Background or parent
	frame:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT")
	frame:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT")

	self.list[#self.list + 1] = strip
	self:InstallHooks()
	self:RegisterDisplay()
	return strip
end

function Tabs:RegisterDisplay()
	if self.displayRegistered then
		return
	end
	local display = ns.Display
	if not display or not display.RegisterCallback then
		return
	end
	self.displayRegistered = true
	display:RegisterCallback(function(key)
		local layout = type(key) ~= "string" or key:find("^tab") ~= nil
		local fading = key == "fadeTabs"
		if not (layout or fading) then
			return
		end
		for _, strip in ipairs(Tabs.list) do
			if layout then
				strip:SetTabs(strip.tabs or {})
			else
				strip:Refresh()
			end
		end
	end)
end

function Tabs:Destroy(strip)
	for index = #self.list, 1, -1 do
		if self.list[index] == strip then
			table.remove(self.list, index)
		end
	end
	strip:SetTabs({})
	strip.frame:Hide()
end

function Tabs:InstallHooks()
	if self.hooked then
		return
	end
	self.hooked = true
	if type(_G.FCFTab_UpdateColors) == "function" then
		hooksecurefunc("FCFTab_UpdateColors", function()
			for _, strip in ipairs(Tabs.list) do
				strip:Refresh()
			end
		end)
	end
end
