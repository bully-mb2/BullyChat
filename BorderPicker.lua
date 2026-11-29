local addonName, ns = ...

local BorderPicker = {}
ns.BorderPicker = BorderPicker

local WIDTH = 360
local ROW_HEIGHT = 30
local VISIBLE_ROWS = 10
local POOL = VISIBLE_ROWS + 1
local SEARCH_HEIGHT = 22
local PADDING = 12
local BAR_SPACE = 20
local PREVIEW_WIDTH = 90
local PREVIEW_HEIGHT = 22

local picker

local function Normalize(text)
	return strlower(strtrim(text or ""))
end

local function PreviewEdgeSize(path)
	if path == "Interface\\Buttons\\WHITE8X8" then
		return 1
	end
	return 8
end

local function UpdatePreview(row, entry, kind)
	local preview = row.preview
	local Display = ns.Display
	if not entry.edgeFile then
		preview:ClearBackdrop()
		preview.bullyPath = nil
		row.previewText:SetText(entry.name == "None" and "none" or "default")
		row.previewText:Show()
		return
	end
	row.previewText:Hide()
	local size = PreviewEdgeSize(entry.edgeFile)
	if preview.bullyPath ~= entry.edgeFile or preview.bullySize ~= size then
		preview:SetBackdrop({ edgeFile = entry.edgeFile, edgeSize = size })
		preview.bullyPath = entry.edgeFile
		preview.bullySize = size
	end
	local color = Display and Display:Get(kind .. "BorderColor") or { r = 1, g = 1, b = 1, a = 1 }
	preview:SetBackdropBorderColor(color.r, color.g, color.b, color.a or 1)
end

local function CreateRow(frame)
	local row = CreateFrame("Button", nil, frame.content)
	row:SetHeight(ROW_HEIGHT)
	row:RegisterForClicks("LeftButtonUp")

	local highlight = row:CreateTexture(nil, "BACKGROUND")
	highlight:SetAllPoints()
	highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	highlight:SetBlendMode("ADD")
	highlight:Hide()
	row.highlight = highlight

	local radio = row:CreateTexture(nil, "ARTWORK")
	radio:SetPoint("LEFT", row, "LEFT", 4, 0)
	radio:SetAtlas("common-dropdown-tickradial", true)

	local selected = row:CreateTexture(nil, "OVERLAY")
	selected:SetPoint("TOPLEFT", radio, "TOPLEFT")
	selected:SetAtlas("common-dropdown-icon-radialtick-yellow", true)
	row.selected = selected

	local preview = CreateFrame("Frame", nil, row, "BackdropTemplate")
	preview:SetSize(PREVIEW_WIDTH, PREVIEW_HEIGHT)
	preview:SetPoint("RIGHT", row, "RIGHT", -8, 0)
	row.preview = preview

	local previewText = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	previewText:SetPoint("CENTER", preview, "CENTER")
	row.previewText = previewText

	local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetJustifyH("LEFT")
	label:SetMaxLines(1)
	label:SetPoint("LEFT", radio, "RIGHT", 8, 0)
	label:SetPoint("RIGHT", preview, "LEFT", -8, 0)
	row.label = label

	row:SetScript("OnEnter", function()
		highlight:Show()
	end)
	row:SetScript("OnLeave", function()
		highlight:Hide()
	end)
	row:SetScript("OnClick", function()
		local entry = row.entry
		local kind = frame.kind
		if entry and kind and ns.Display then
			ns.Display:Set(kind .. "Border", entry.name)
		end
		frame:Hide()
	end)
	return row
end

local function UpdateRows(frame)
	local firstIndex = math.floor(frame.scroll:GetVerticalScroll() / ROW_HEIGHT) + 1
	local current = ns.Display and ns.Display:Get(frame.kind .. "Border")
	for index = 1, POOL do
		local row = frame.rows[index]
		if not row then
			row = CreateRow(frame)
			frame.rows[index] = row
		end
		local entryIndex = firstIndex + index - 1
		local entry = frame.filtered[entryIndex]
		if entry then
			row.entry = entry
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0, -(entryIndex - 1) * ROW_HEIGHT)
			row:SetWidth(frame.content:GetWidth())
			row.label:SetText(entry.name)
			row.selected:SetShown(entry.name == current)
			UpdatePreview(row, entry, frame.kind)
			row:Show()
		else
			row.entry = nil
			row:Hide()
		end
	end
end

local function ApplyFilter(frame)
	local query = Normalize(frame.search:GetText())
	wipe(frame.filtered)
	for _, entry in ipairs(frame.entries) do
		if query == "" or strfind(strlower(entry.name), query, 1, true) then
			frame.filtered[#frame.filtered + 1] = entry
		end
	end
	frame.content:SetHeight(math.max(1, #frame.filtered * ROW_HEIGHT))
	frame.scroll:SetVerticalScroll(0)
	UpdateRows(frame)
end

local function Create()
	local frame = CreateFrame("Frame", nil, UIParent)
	frame:SetSize(WIDTH, PADDING + SEARCH_HEIGHT + 5 + VISIBLE_ROWS * ROW_HEIGHT + 8)
	frame:SetFrameStrata("FULLSCREEN_DIALOG")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:Hide()

	local background = frame:CreateTexture(nil, "BACKGROUND")
	background:SetAtlas("common-dropdown-bg")
	background:SetPoint("TOPLEFT", frame, "TOPLEFT", -10, 3)
	background:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 10, -3)
	background:SetAlpha(0.925)

	local search = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
	search:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -8)
	search:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PADDING, -8)
	search:SetHeight(SEARCH_HEIGHT)
	frame.search = search

	local scroll = CreateFrame("ScrollFrame", nil, frame)
	scroll:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -5)
	scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -BAR_SPACE - 4, 8)
	scroll:EnableMouseWheel(true)
	frame.scroll = scroll

	local content = CreateFrame("Frame", nil, scroll)
	content:SetWidth(WIDTH - PADDING - BAR_SPACE - 4)
	content:SetHeight(1)
	scroll:SetScrollChild(content)
	frame.content = content

	frame.rows = {}
	frame.entries = {}
	frame.filtered = {}

	local hasBar = false
	if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
		local ok, bar = pcall(CreateFrame, "EventFrame", nil, frame, "MinimalScrollBar")
		if ok and bar then
			bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, -2)
			bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 2)
			ScrollUtil.InitScrollFrameWithScrollBar(scroll, bar)
			scroll:HookScript("OnVerticalScroll", function()
				if frame:IsShown() then
					UpdateRows(frame)
				end
			end)
			hasBar = true
		end
	end
	if not hasBar then
		scroll:SetScript("OnVerticalScroll", function(self, offset)
			self:SetVerticalScroll(offset)
			UpdateRows(frame)
		end)
		scroll:SetScript("OnMouseWheel", function(self, delta)
			local target = self:GetVerticalScroll() - delta * ROW_HEIGHT * 3
			self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), target)))
			UpdateRows(frame)
		end)
	end

	search:SetScript("OnTextChanged", function(box)
		SearchBoxTemplate_OnTextChanged(box)
		if frame:IsShown() then
			ApplyFilter(frame)
		end
	end)
	search:SetScript("OnEscapePressed", function()
		frame:Hide()
	end)

	frame:SetScript("OnKeyDown", function(self, key)
		if InCombatLockdown() then
			if key == "ESCAPE" then
				self:Hide()
			end
			return
		end
		if key == "ESCAPE" then
			self:SetPropagateKeyboardInput(false)
			self:Hide()
		else
			self:SetPropagateKeyboardInput(true)
		end
	end)
	frame:SetScript("OnShow", function(self)
		self:EnableKeyboard(true)
		if not InCombatLockdown() then
			self:SetPropagateKeyboardInput(true)
		end
		self:RegisterEvent("GLOBAL_MOUSE_DOWN")
	end)
	frame:SetScript("OnHide", function(self)
		self:EnableKeyboard(false)
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		self.search:ClearFocus()
		self.anchor = nil
		local onClose = self.onClose
		self.onClose = nil
		if onClose then
			onClose()
		end
	end)
	frame:SetScript("OnEvent", function(self)
		local anchor = self.anchor
		if not self:IsMouseOver() and not (anchor and anchor:IsMouseOver()) then
			self:Hide()
		end
	end)
	frame:SetScript("OnUpdate", function(self)
		local anchor = self.anchor
		if not anchor or not anchor:IsVisible() then
			self:Hide()
		end
	end)
	return frame
end

function BorderPicker:Open(anchor, kind, onClose)
	if not anchor or not ns.Borders or not ns.Display then
		return
	end
	picker = picker or Create()
	local wasOpen = picker:IsShown() and picker.anchor == anchor and picker.kind == kind
	if picker:IsShown() then
		picker:Hide()
	end
	if wasOpen then
		return
	end
	picker.anchor = anchor
	picker.kind = kind
	picker.onClose = onClose
	picker.entries = ns.Borders:List()
	picker:ClearAllPoints()
	picker:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	picker:Show()
	picker.search:SetText("")
	ApplyFilter(picker)
	C_Timer.After(0, function()
		if picker:IsShown() and picker.anchor == anchor then
			picker.search:SetFocus()
		end
	end)
end

function BorderPicker:Close()
	if picker and picker:IsShown() then
		picker:Hide()
	end
end
