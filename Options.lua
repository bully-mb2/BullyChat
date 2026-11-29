local addonName, ns = ...

local Options = {}
ns.Options = Options

local NO_SEARCH_TAGS = false

local CHECKBOXES = {
	{ "enabled", "Enable BullyChat",
		"Replace Blizzard's chat windows with BullyChat windows. Takes effect after /reload. When off, Blizzard's own chat is shown untouched.",
		false },
	{ "timestamps", "Timestamps",
		"Show the time (HH:MM, 24-hour) in front of every chat line. Applies to new lines.",
		true },
	{ "shortChannels", "Short channel names",
		"Show \"[4. Trade - City]\" as \"[4. Trade]\". Applies to new lines.",
		true },
	{ "links", "Clickable web links",
		"Turn web addresses into links. Click one to copy it, shift-click to put it in the chat input. Applies to new lines.",
		true },
	{ "hoverTips", "Link tooltips on hover",
		"Hovering over an item, spell, enchant, quest (Questie's too), talent, currency, appearance or battle pet link shows its tooltip, like Prat's HoverTips.",
		true },
	{ "lootRollIcons", "Loot roll icons",
		"Show group loot lines as roll icon, roll, player and item: the need, greed, pass and winner icons from Blizzard's loot window, player names in class colors, passes in grey. Applies to new lines.",
		true },
	{ "lootHidePasses", "Hide pass lines",
		"Hide the lines saying a player passed on an item. \"Everyone passed\" still shows. Needs Loot roll icons. Applies to new lines.",
		true, false },
	{ "tabChatType", "Tabs set the chat type",
		"Selecting a tab that shows a single kind of chat, such as Guild only, makes that the chat type of the input box. Classic chat style.",
		true },
	{ "imEnterRouting", "Enter opens the selected tab's input",
		"In Instant Messenger chat style, pressing Enter opens the input box of the tab selected in BullyChat.",
		true },
	{ "lockWindows", "Lock all windows",
		"Windows cannot be moved, resized, have tabs dragged out or be merged, and their resize grips are hidden. Tabs can still be selected. Also in every tab's right-click menu, and /bullychat lock or unlock. A single window can be locked from its tab menu.",
		true, false },
}

local function OnChanged(key, value, live)
	if key == "lockWindows" and ns.Window and ns.Window.RefreshLocks then
		ns.Window:RefreshLocks()
	end
	if live then
		return
	end
	if key == "enabled" then
		ns.Print(value and "will be on after /reload." or "will be off after /reload, Blizzard's chat comes back.")
	end
end

local function RegisterBullyCategory(Settings, name)
	if type(Settings.RegisterVerticalLayoutSubcategory) ~= "function" then
		return Settings.RegisterVerticalLayoutCategory(name)
	end

	local parent = _G.BullySettingsCategory
	if not parent then
		parent = Settings.RegisterVerticalLayoutCategory("Bully")
		Settings.RegisterAddOnCategory(parent)
		_G.BullySettingsCategory = parent
	end

	local category, layout = Settings.RegisterVerticalLayoutSubcategory(parent, name)
	if type(CreateSettingsButtonInitializer) == "function" and type(Settings.RegisterInitializer) == "function" then
		local notes = C_AddOns and C_AddOns.GetAddOnMetadata(name, "Notes")
		Settings.RegisterInitializer(parent, CreateSettingsButtonInitializer(name, "Open", function()
			Settings.OpenToCategory(category:GetID())
		end, notes, false))
	end

	return category, layout
end

function Options:Init()
	if self.category then
		return
	end
	local Settings = _G.Settings
	if type(Settings) ~= "table" or type(Settings.RegisterVerticalLayoutCategory) ~= "function"
		or type(Settings.RegisterAddOnSetting) ~= "function" or not ns.config then
		return
	end

	local category = RegisterBullyCategory(Settings, "BullyChat")
	local boolean = (Settings.VarType and Settings.VarType.Boolean) or "boolean"

	self:AddProfileControls(Settings, category)
	self:AddHeader(Settings, category, "General")

	for _, entry in ipairs(CHECKBOXES) do
		local key, label, tooltip, live = entry[1], entry[2], entry[3], entry[4]
		local default = entry[5]
		if default == nil then
			default = true
		end
		local setting = Settings.RegisterAddOnSetting(category, "BULLYCHAT_" .. string.upper(key), key, ns.config, boolean, label, default)
		if setting then
			if setting.SetValueChangedCallback then
				setting:SetValueChangedCallback(function(_, value)
					OnChanged(key, value, live)
				end)
			end
			Settings.CreateCheckbox(category, setting, tooltip)
		end
	end

	self:AddHeader(Settings, category, "Tabs")
	self:AddTabControls(Settings, category)
	self:AddDisplayControls(Settings, category)
	self:AddComboControls(Settings, category, boolean)
	self:AddMotionControls(Settings, category, boolean)
	self:AddHistoryControls(Settings, category)

	Settings.RegisterAddOnCategory(category)
	self.category = category
end

function Options:AddProfileControls(Settings, category)
	local Profile = ns.Profile
	if not Profile or type(Settings.RegisterProxySetting) ~= "function" or type(Settings.CreateDropdown) ~= "function"
		or type(Settings.CreateControlTextContainer) ~= "function" then
		return
	end
	self:AddHeader(Settings, category, "Settings profile")
	local string_ = (Settings.VarType and Settings.VarType.String) or "string"
	local setting = Settings.RegisterProxySetting(category, "BULLYCHAT_PROFILE", string_, "Settings used",
		Profile.ACCOUNT,
		function()
			return Profile:Get()
		end,
		function(value)
			Profile:Set(value)
		end)
	if setting then
		local function GetOptions()
			local container = Settings.CreateControlTextContainer()
			container:Add(Profile.ACCOUNT, "All characters")
			container:Add(Profile.CHARACTER, "This character only")
			return container:GetData()
		end
		Settings.CreateDropdown(category, setting, GetOptions,
			"All characters: one set of settings shared by every character set to it (account-wide). This character only: settings of its own. Takes effect after /reload. Everything on this page follows it, Enable BullyChat included. Window positions, which tab is in which window, tab icons and saved chat history always stay per character.")
	end
	if type(CreateSettingsButtonInitializer) == "function" and type(Settings.RegisterInitializer) == "function" then
		Settings.RegisterInitializer(category, CreateSettingsButtonInitializer("Copy to all characters", "Copy",
			function()
				Profile:CopyToAccount()
			end,
			"Replace the account-wide settings with this character's own. Only while this character uses \"This character only\". Characters on \"All characters\" get them at their next login or /reload.", false))
	end
end

function Options:AddTabControls(Settings, category)
	local Tabs = ns.Tabs
	if not Tabs or type(Settings.CreateDropdown) ~= "function" or type(Settings.CreateSlider) ~= "function" then
		return
	end
	local number = (Settings.VarType and Settings.VarType.Number) or "number"
	local function Relayout()
		Tabs:RefreshAll()
	end

	ns.config.tabStyle = nil
	local style = Settings.RegisterAddOnSetting(category, "BULLYCHAT_TABLABELS", "tabLabels", ns.config, number,
		"Tab labels", Tabs.STYLE_BOTH)
	if style then
		style:SetValueChangedCallback(Relayout)
		local function GetOptions()
			local container = Settings.CreateControlTextContainer()
			container:Add(Tabs.STYLE_NAME, "Name")
			container:Add(Tabs.STYLE_BOTH, "Icon and name")
			container:Add(Tabs.STYLE_ICON, "Icon only")
			return container:GetData()
		end
		Settings.CreateDropdown(category, style, GetOptions,
			"What a tab shows. Pick an icon per tab with \"Set tab icon...\" in the tab's right-click menu. A tab without an icon always shows its name.")
	end

	local function WholeNumber(value)
		return string.format("%d", value)
	end
	local function AddSlider(key, label, default, low, high, tooltip)
		local setting = Settings.RegisterAddOnSetting(category, "BULLYCHAT_" .. string.upper(key), key, ns.config, number,
			label, default)
		if not setting then
			return
		end
		setting:SetValueChangedCallback(Relayout)
		local options = Settings.CreateSliderOptions(low, high, 1)
		if options.SetLabelFormatter and MinimalSliderWithSteppersMixin then
			options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, WholeNumber)
		end
		Settings.CreateSlider(category, setting, options, tooltip)
	end
	AddSlider("tabHeight", "Tab height", Tabs.HEIGHT_DEFAULT, Tabs.HEIGHT_MIN, Tabs.HEIGHT_MAX,
		"Height of the tabs. 32 is Blizzard's size.")
	AddSlider("tabWidth", "Maximum tab width", Tabs.WIDTH_DEFAULT, Tabs.WIDTH_MIN, Tabs.WIDTH_MAX,
		"Tabs fit their label up to this width. Blizzard's tabs are always 90 wide.")
end

function Options:AddHistoryControls(Settings, category)
	local History = ns.History
	if not History or type(Settings.CreateSlider) ~= "function" then
		return
	end
	self:AddHeader(Settings, category, "Chat history")
	local number = (Settings.VarType and Settings.VarType.Number) or "number"
	local setting = Settings.RegisterAddOnSetting(category, "BULLYCHAT_HISTORYLINES", "historyLines", ns.config, number,
		"Saved lines per window", History.DEFAULT)
	if setting then
		local options = Settings.CreateSliderOptions(History.MIN, History.MAX, 50)
		if options.SetLabelFormatter and MinimalSliderWithSteppersMixin then
			options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
				return string.format("%d", value)
			end)
		end
		Settings.CreateSlider(category, setting, options,
			"How many lines of each chat window are kept for your next session on this character, 0 to turn it off. The combat log and whisper pop-out tabs are never kept. A larger number takes effect after /reload.")
	end
	if type(CreateSettingsButtonInitializer) == "function" and type(Settings.RegisterInitializer) == "function" then
		Settings.RegisterInitializer(category, CreateSettingsButtonInitializer("Saved chat history", "Clear",
			function()
				History:Clear()
			end,
			"Forget every saved line for this character. Lines already on screen stay until you reload.", NO_SEARCH_TAGS))
	end
end

function Options:AddComboControls(Settings, category, boolean)
	local Combo = ns.Combo
	if not Combo or type(Settings.CreateSlider) ~= "function" then
		return
	end
	self:AddHeader(Settings, category, "Repeated lines")
	local checks = {
		{ "comboLines", "Combine repeated lines",
			"When a line repeats one shown shortly before, the older copy is removed and the line moves to the bottom with a count, like (x3). Also merged in the saved history. Applies to new lines." },
		{ "comboGains", "Add up repeated gains",
			"Loot, money, reputation, experience, honor and currency lines of the same kind within the repeat window become one line with the total, like \"You receive loot: [Runecloth]x4.\" A skill line keeps the newest rank. Applies to new lines." },
		{ "lootGroups", "Keep loot rolls together",
			"The lines of one loot roll stay together: each new roll line moves the whole roll to the bottom, ending with the winner receiving the item. A player's roll replaces their Need or Greed choice line, and the winner's roll line takes the won check in place of a separate won line. Applies to new lines." },
	}
	for _, entry in ipairs(checks) do
		local setting = Settings.RegisterAddOnSetting(category, "BULLYCHAT_" .. string.upper(entry[1]), entry[1], ns.config,
			boolean, entry[2], true)
		if setting then
			Settings.CreateCheckbox(category, setting, entry[3])
		end
	end
	local number = (Settings.VarType and Settings.VarType.Number) or "number"
	local setting = Settings.RegisterAddOnSetting(category, "BULLYCHAT_COMBOWINDOW", "comboWindow", ns.config, number,
		"Repeat window (seconds)", Combo.WINDOW_DEFAULT)
	if setting then
		local options = Settings.CreateSliderOptions(Combo.WINDOW_MIN, Combo.WINDOW_MAX, 5)
		if options.SetLabelFormatter and MinimalSliderWithSteppersMixin then
			options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
				return string.format("%d", value)
			end)
		end
		Settings.CreateSlider(category, setting, options,
			"How long after a line a repeat still combines with it. Counted from the latest copy, so a message repeated more often than this keeps combining.")
	end
end

function Options:AddMotionControls(Settings, category, boolean)
	if not ns.Motion then
		return
	end
	self:AddHeader(Settings, category, "Motion")
	local checks = {
		{ "animations", "Animations",
			"New lines glide in, merged lines light up briefly, tabs fade into each other, and badges and the typing border fade or scale in. Off: everything appears at once.",
			nil },
		{ "tabBadges", "Unread count on tabs",
			"A tab that wants your attention, such as one with new whispers, shows a round count of its unread lines (1 to 9, then +) instead of blinking. Off: Blizzard's blinking tab.",
			function()
				if ns.Tabs then
					ns.Tabs:RefreshAll()
				end
			end },
		{ "typingBorder", "Window border while typing",
			"While you type, the window the input box belongs to gets a border in the channel's color, in the same style as the input box border, ending just above the input box.",
			function()
				if ns.Window and ns.Window.RefreshTyping then
					ns.Window:RefreshTyping()
				end
			end },
	}
	for _, entry in ipairs(checks) do
		local setting = Settings.RegisterAddOnSetting(category, "BULLYCHAT_" .. string.upper(entry[1]), entry[1], ns.config,
			boolean, entry[2], true)
		if setting then
			if entry[4] and setting.SetValueChangedCallback then
				setting:SetValueChangedCallback(entry[4])
			end
			Settings.CreateCheckbox(category, setting, entry[3])
		end
	end
end

function Options:AddHeader(Settings, category, text)
	if type(CreateSettingsListSectionHeaderInitializer) ~= "function" or type(Settings.RegisterInitializer) ~= "function" then
		return
	end
	Settings.RegisterInitializer(category, CreateSettingsListSectionHeaderInitializer(text))
end

function Options:AddDisplayControls(Settings, category)
	local Display = ns.Display
	if not Display or type(Settings.RegisterProxySetting) ~= "function" or type(Settings.CreateSlider) ~= "function" then
		return
	end
	local VarType = Settings.VarType
	local number = (VarType and VarType.Number) or "number"
	local boolean = (VarType and VarType.Boolean) or "boolean"
	local string_ = (VarType and VarType.String) or "string"
	local defaults = Display.DEFAULTS
	local ranges = Display.RANGES

	local function Proxy(key, varType, label)
		return Settings.RegisterProxySetting(category, "BULLYCHAT_DISPLAY_" .. string.upper(key), varType, label,
			defaults[key],
			function()
				return Display:Get(key)
			end,
			function(value)
				Display:Set(key, value)
			end)
	end

	local function Whole(value)
		return string.format("%d", value)
	end
	local function Seconds(value)
		return string.format("%.1f s", value)
	end
	local function Percent(value)
		return string.format("%d%%", value)
	end

	local function AddSlider(key, label, step, tooltip, formatter)
		local setting = Proxy(key, number, label)
		if not setting then
			return
		end
		local range = ranges[key]
		local options = Settings.CreateSliderOptions(range[1], range[2], step)
		if options.SetLabelFormatter and MinimalSliderWithSteppersMixin then
			options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, formatter or Whole)
		end
		Settings.CreateSlider(category, setting, options, tooltip)
	end

	local function AddCheckbox(key, label, tooltip)
		local setting = Proxy(key, boolean, label)
		if setting then
			Settings.CreateCheckbox(category, setting, tooltip)
		end
	end

	local function AddColor(key, label, tooltip)
		if type(Settings.CreateColorSwatch) ~= "function" then
			return
		end
		local function ToHex()
			local color = Display:Get(key)
			return string.format("ff%02x%02x%02x", math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5),
				math.floor(color.b * 255 + 0.5))
		end
		local setting = Settings.RegisterProxySetting(category, "BULLYCHAT_DISPLAY_" .. string.upper(key), string_, label,
			"ffffffff", ToHex,
			function(hex)
				if type(hex) ~= "string" or #hex ~= 8 then
					return
				end
				local r = tonumber(hex:sub(3, 4), 16)
				local g = tonumber(hex:sub(5, 6), 16)
				local b = tonumber(hex:sub(7, 8), 16)
				if r and g and b then
					Display:Set(key, { r = r / 255, g = g / 255, b = b / 255, a = Display:Get(key).a or 1 })
				end
			end)
		if setting then
			Settings.CreateColorSwatch(category, setting, tooltip)
		end
	end

	local borderButtons = {}
	local function AddBorderButton(kind, label, tooltip)
		if type(CreateSettingsButtonInitializer) ~= "function" or type(Settings.RegisterInitializer) ~= "function" then
			return
		end
		local key = kind .. "Border"
		local function OnClick(button)
			if ns.BorderPicker then
				borderButtons[kind] = button
				ns.BorderPicker:Open(button, kind, function()
					borderButtons[kind] = nil
				end)
			end
		end
		local function Text()
			return tostring(Display:Get(key))
		end
		Settings.RegisterInitializer(category, CreateSettingsButtonInitializer(label, Text, OnClick, tooltip, NO_SEARCH_TAGS))
	end
	Display:RegisterCallback(function(key)
		for kind, button in pairs(borderButtons) do
			if key == kind .. "Border" and button:IsVisible() then
				button:SetText(tostring(Display:Get(key)))
			end
		end
	end)

	local function AddBorderGroup(kind, noun)
		AddBorderButton(kind, "Border", "The border drawn around the " .. noun .. ". Blizzard is the native look. More borders appear when a LibSharedMedia pack is installed.")
		AddSlider(kind .. "BorderSize", "Border size", 1, "Edge size of the border. Not used by the Blizzard look.")
		AddColor(kind .. "BorderColor", "Border color", "Color of the border. Not used by the Blizzard look.")
	end

	AddBorderGroup("tab", "tabs")
	AddSlider("tabPadding", "Tab padding", 1, "Extra space inside each tab, on both sides of its label.")
	AddSlider("tabSpacing", "Tab spacing", 1, "Gap between tabs. Negative values overlap them.")

	self:AddHeader(Settings, category, "Chat window")
	AddBorderGroup("chat", "message area")
	AddSlider("chatPadding", "Text padding", 1, "Space between the window edge and the message text, on all sides.")

	self:AddHeader(Settings, category, "Input box")
	AddBorderGroup("input", "chat input box")
	AddCheckbox("inputBorderChatColor", "Border in chat type color",
		"A custom input border takes the color of the chat type you are typing in (guild green, whisper pink, a channel's color), as Blizzard's own border does. Its opacity still comes from Border color.")
	AddSlider("inputTextPadding", "Text padding", 1, "Extra space between the input box's edges and the text you type, on both sides. The chat type label moves with it.")
	AddSlider("inputHeight", "Input box height", 1, "Height of the input box. 32 is Blizzard's size.")
	AddSlider("inputPadding", "Gap below window", 1, "Extra space between the window and its input box.")

	self:AddHeader(Settings, category, "Fading")
	if type(Settings.CreateDropdown) == "function" and type(Settings.CreateControlTextContainer) == "function" then
		local setting = Proxy("fadeBackground", number, "Window background")
		if setting then
			local function GetOptions()
				local container = Settings.CreateControlTextContainer()
				container:Add(1, "Always shown")
				container:Add(2, "Fade when the mouse leaves")
				container:Add(3, "Always hidden")
				return container:GetData()
			end
			Settings.CreateDropdown(category, setting, GetOptions,
				"Whether the window background stays, fades out when the mouse leaves (Blizzard's behavior), or is never drawn.")
		end
	end
	AddCheckbox("fadeTabs", "Fade tabs", "Tabs fade when the mouse leaves the window.")
	AddSlider("tabRestAlpha", "Tab opacity at rest", 5, "Opacity of the selected tab while faded. Other tabs use half of it, and tabs with new messages stay fully visible.", Percent)
	AddCheckbox("fadeText", "Fade old messages", "Old chat lines fade out.")
	AddCheckbox("peekText", "Show faded messages on hover",
		"While the mouse is over a window, its faded lines come back, and they fade again with the background when the mouse leaves. Needs Fade old messages.")
	AddCheckbox("clickRefreshText", "Click to restart the fade",
		"Clicking a window, its tabs or its input box shows all of its lines again for the full Message visible time, as if they had just arrived. Needs Fade old messages.")
	AddSlider("textVisibleSeconds", "Message visible time", 5, "How long a line stays before it fades.", function(value)
		return string.format("%d s", value)
	end)
	AddSlider("fadeDelay", "Fade delay", 0.5, "Time between the mouse leaving the window and the background, tabs and peeked messages fading.", Seconds)
	AddSlider("fadeDuration", "Fade duration", 0.5, "How long the fade out takes.", Seconds)
end

function Options:Open()
	local category = self.category
	if not category then
		ns.Print("the settings page is not available.")
		return
	end
	if InCombatLockdown() then
		ns.Print("the settings page cannot be opened in combat.")
		return
	end
	Settings.OpenToCategory(category:GetID())
end

function BullyChat_OnAddonCompartmentClick()
	Options:Open()
end
