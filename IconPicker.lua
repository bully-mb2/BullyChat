local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local IconPicker = {}
ns.IconPicker = IconPicker

local PickerMixin = {}

function PickerMixin:OnShow()
	IconSelectorPopupFrameTemplateMixin.OnShow(self)
	self.iconDataProvider = CreateAndInitFromMixin(IconDataProviderMixin, IconDataProviderExtraType.None)
	self:SetIconFilter(IconSelectorPopupFrameIconFilterTypes.All)
	self:Update()
	self.BorderBox.IconSelectorEditBox:OnTextChanged()

	local picker = self
	self.IconSelector:SetSelectedCallback(function(selectionIndex, icon)
		local area = picker.BorderBox.SelectedIconArea
		area.SelectedIconButton:SetIconTexture(icon)
		area.SelectedIconText.SelectedIconDescription:SetText(ICON_SELECTION_CLICK)
		area.SelectedIconText.SelectedIconDescription:SetFontObject(GameFontHighlightSmall)
	end)
end

function PickerMixin:OnHide()
	IconSelectorPopupFrameTemplateMixin.OnHide(self)
	if self.iconDataProvider then
		self.iconDataProvider:Release()
		self.iconDataProvider = nil
	end
end

function PickerMixin:SetIconFilterInternal(iconFilter)
	if not self.iconDataProvider then
		self.iconFilter = iconFilter
		return
	end
	IconSelectorPopupFrameTemplateMixin.SetIconFilterInternal(self, iconFilter)
end

function PickerMixin:Update()
	local editBox = self.BorderBox.IconSelectorEditBox
	local name = self.tabName
	if type(name) == "string" and not issecretvalue(name) then
		editBox:SetText(name)
		editBox:HighlightText()
	else
		editBox:SetText("")
	end

	local current = ns.Tabs:GetIcon(self.tabID)
	local index = current and self:GetIndexOfIcon(current)
	if not index then
		index = 1
		current = self:GetIconByIndex(index)
	end
	self.IconSelector:SetSelectedIndex(index)
	self.BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture(current)

	local getSelection = GenerateClosure(self.GetIconByIndex, self)
	local getNumSelections = GenerateClosure(self.GetNumIcons, self)
	self.IconSelector:SetSelectionsDataProvider(getSelection, getNumSelections)
	self.IconSelector:ScrollToSelectedIndex()
	self:SetSelectedIconText()
end

function PickerMixin:OkayButton_OnClick()
	local icon = self.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture()
	local text = self.BorderBox.IconSelectorEditBox:GetText()
	local id, frame, oldName = self.tabID, self.tabFrame, self.tabName
	IconSelectorPopupFrameTemplateMixin.OkayButton_OnClick(self)

	if id and icon then
		ns.Tabs:SetIcon(id, icon)
	end
	local canRename = frame and not frame.isTemporary and type(FCF_SetWindowName) == "function"
	if canRename and type(text) == "string" and text ~= "" and not issecretvalue(oldName) and text ~= oldName then
		FCF_SetWindowName(frame, text)
	end
end

local function CreatePicker()
	local holder = CreateFrame("Frame")
	holder:Hide()
	local frame = CreateFrame("Frame", "BullyChatIconPicker", holder, "IconSelectorPopupFrameTemplate")
	Mixin(frame, PickerMixin)
	-- The template binds its own OnShow and OnHide at creation, so ours are set here (seen in game).
	frame:SetScript("OnShow", PickerMixin.OnShow)
	frame:SetScript("OnHide", PickerMixin.OnHide)
	frame:Hide()
	frame:SetParent(UIParent)
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:EnableMouse(true)
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER")
	frame.BorderBox.EditBoxHeaderText:SetText("Tab name (Blizzard's chat window name):")
	return frame
end

function IconPicker:Open(id)
	local layout = ns.Layout
	local win = layout and layout:GetWindowForTab(id)
	local tab = win and win.tabsByID[id]
	if not tab then
		return
	end
	self.frame = self.frame or CreatePicker()
	local frame = self.frame
	if frame:IsShown() then
		frame:Hide()
	end
	frame.tabID = id
	frame.tabFrame = tab.frame
	frame.tabName = tab.name
	frame:Show()
end
