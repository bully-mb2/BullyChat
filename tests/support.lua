local world = __world
local ADDON = "BullyChat"

local cases = {}
local addon
local people = {}
local atlases = true
local settingsEnabled = true

local function Strip(text)
	return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function Copy(list, raw)
	local copy = {}
	for i, item in ipairs(list) do
		copy[i] = raw and item or Strip(item)
	end

	return copy
end

local function Dump(value)
	if (type(value) == "string") then
		return string.format("%q", value)
	end

	if (type(value) ~= "table") then
		return tostring(value)
	end

	local parts = {}
	for i, item in ipairs(value) do
		parts[i] = Dump(item)
	end

	local keys = {}
	for key in pairs(value) do
		if (type(key) ~= "number" or key < 1 or key > #value or key % 1 ~= 0) then
			table.insert(keys, key)
		end
	end

	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	for _, key in ipairs(keys) do
		table.insert(parts, tostring(key) .. " = " .. Dump(value[key]))
	end

	return "{" .. table.concat(parts, ", ") .. "}"
end

local function Same(a, b)
	if (type(a) ~= "table" or type(b) ~= "table") then
		return a == b
	end

	for key, value in pairs(a) do
		if (not Same(value, b[key])) then
			return false
		end
	end

	for key in pairs(b) do
		if (a[key] == nil) then
			return false
		end
	end

	return true
end

function Eq(actual, expected, message)
	if (not Same(actual, expected)) then
		error((message or "unexpected value") .. ": expected " .. Dump(expected) .. ", got " .. Dump(actual), 2)
	end
end

function Is(actual, expected, message)
	if (actual ~= expected) then
		error((message or "not the same value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
	end
end

function Find(lines, text)
	for i, line in ipairs(lines) do
		if (tostring(line):find(text, 1, true) ~= nil) then
			return i
		end
	end

	return nil
end

function CountOf(lines, text)
	local count = 0
	for _, line in ipairs(lines) do
		if (tostring(line):find(text, 1, true) ~= nil) then
			count = count + 1
		end
	end

	return count
end

function Has(lines, text, message)
	if (Find(lines, text) == nil) then
		error((message or "missing line") .. ": " .. Dump(text) .. " is not in " .. Dump(lines), 2)
	end
end

function Lacks(lines, text, message)
	if (Find(lines, text) ~= nil) then
		error((message or "unexpected line") .. ": " .. Dump(text) .. " is in " .. Dump(lines), 2)
	end
end

function Test(name, run)
	for _, case in ipairs(cases) do
		assert(case.name ~= name, "duplicate test name " .. name)
	end

	table.insert(cases, {name = name, run = run})
end

function CaseNames()
	local names = {}
	for i, case in ipairs(cases) do
		names[i] = case.name
	end

	return names
end

function RunCase(name)
	for _, case in ipairs(cases) do
		if (case.name == name) then
			case.run()
			return
		end
	end

	error("no test named " .. name, 0)
end

function Secret()
	local value = setmetatable({}, {__concat = function(a, b)
		local secret = Secret()
		return secret
	end})
	world.secrets[value] = true
	return value
end

function IsSecret(value)
	return world.secrets[value] == true
end

function Printed(raw)
	return Copy(world.printed, raw)
end

function Clear()
	world.printed = {}
end

function Advance(seconds)
	world.Advance(seconds)
end

function Combat(on)
	world.combat = on and true or false
end

function CVar(name, value)
	world.cvars[name] = value
end

function Loaded(name)
	world.loaded[name] = true
end

function NoAtlases()
	atlases = false
end

function WithoutSettings()
	settingsEnabled = false
end

function Player(name, class)
	people[name] = {class = class}
end

function Addon()
	return addon
end

DEFAULT_CHAT_FRAME = {
	AddMessage = function(_, text)
		table.insert(world.printed, tostring(text))
	end
}

ChatTypeInfo = {
	SYSTEM = {r = 1, g = 1, b = 0, id = 1},
	SAY = {r = 1, g = 1, b = 1, id = 2},
	LOOT = {r = 0, g = 0.67, b = 0, id = 3},
	MONEY = {r = 1, g = 1, b = 0, id = 4},
	COMBAT_FACTION_CHANGE = {r = 0.5, g = 0.5, b = 1, id = 5},
	GUILD = {r = 0.25, g = 1, b = 0.25, id = 6},
	WHISPER = {r = 1, g = 0.5, b = 1, id = 7, flashTab = true}
}

NUM_CHAT_WINDOWS = 10
Constants = {ChatFrameConstants = {MaxChatWindows = 10}}

C_Texture = {
	GetAtlasInfo = function()
		if (atlases) then
			return {}
		end
	end
}

UnitName = function(unit)
	if (unit == "player") then
		return "Bully", "Bully"
	end
end

UnitClass = function(unit)
	if (unit == "player") then
		return "Paladin", "PALADIN", 2
	end

	local person = people[unit]
	if (person ~= nil) then
		return person.class, person.class, 1
	end
end

IsShiftKeyDown = function()
	return false
end

local inserted = {}

function Inserted()
	return inserted
end

securecallfunction = function(callback, ...)
	return callback(...)
end

ChatFrameUtil = {
	GetTimestampFormat = function()
		return nil
	end,
	InsertLink = function(text)
		table.insert(inserted, text)
		return true
	end,
	OpenChat = function()
	end
}

local function NativeFrame(id)
	local frame = CreateFrame("ScrollingMessageFrame", "ChatFrame" .. id)
	frame.id = id
	frame.lines = {}
	frame.isDocked = true
	frame.messageTypeList = id == 1 and {"SAY", "GUILD", "LOOT", "MONEY", "SYSTEM"} or {}

	function frame:GetID()
		return self.id
	end

	function frame:GetName()
		return self.frameName
	end

	function frame:AddMessage(text, r, g, b, chatTypeID, accessID, typeID)
		table.insert(self.lines, {message = text, r = r, g = g, b = b, extraData = {chatTypeID, accessID, typeID}, timestamp = GetTime()})
	end

	function frame:RemoveMessagesByPredicate()
	end

	function frame:Clear()
		self.lines = {}
	end

	function frame:ForEachMessage(callback)
		for i = #self.lines, 1, -1 do
			callback(self.lines[i])
		end
	end

	_G["ChatFrame" .. id] = frame
	return frame
end

for id = 1, NUM_CHAT_WINDOWS do
	NativeFrame(id)
end

for id = NUM_CHAT_WINDOWS + 1, 60 do
	world.Unset("ChatFrame" .. id)
	world.Unset("ChatFrame" .. id .. "Tab")
end

IsCombatLog = function(frame)
	return frame == ChatFrame2
end

function Say(id, text, chatType)
	local info = ChatTypeInfo[chatType or "SAY"]
	_G["ChatFrame" .. id]:AddMessage(text, info.r, info.g, info.b, info.id)
end

local function InstallSettings()
	if (not settingsEnabled) then
		world.Unset("Settings")
		world.Unset("CreateSettingsButtonInitializer")
		world.Unset("CreateSettingsListSectionHeaderInitializer")
		return
	end

	local fake = {categories = {}, registered = {}, settings = {}, controls = {}, initializers = {}, opened = {}}
	fake.VarType = {Boolean = "boolean", Number = "number", String = "string"}

	local function NewCategory(name, parent)
		local category = {name = name, parent = parent, id = #fake.categories + 1}
		function category:GetID()
			return self.id
		end

		table.insert(fake.categories, category)
		return category, {}
	end

	local function NewSetting(fields, get, set)
		local setting = fields
		function setting:GetValue()
			return get()
		end

		function setting:SetValueChangedCallback(callback)
			self.callback = callback
		end

		function setting:SetValue(value)
			set(value)
			if (self.callback ~= nil) then
				self.callback(self, value)
			end
		end

		table.insert(fake.settings, setting)
		return setting
	end

	function fake.RegisterVerticalLayoutCategory(name)
		return NewCategory(name)
	end

	function fake.RegisterVerticalLayoutSubcategory(parent, name)
		return NewCategory(name, parent)
	end

	function fake.RegisterAddOnCategory(category)
		table.insert(fake.registered, category)
	end

	function fake.RegisterAddOnSetting(category, variable, key, owner, varType, label, default)
		if (owner[key] == nil) then
			owner[key] = default
		end

		return NewSetting({category = category, variable = variable, key = key, owner = owner, varType = varType, label = label, default = default},
			function() return owner[key] end,
			function(value) owner[key] = value end)
	end

	function fake.RegisterProxySetting(category, variable, varType, label, default, getter, setter)
		return NewSetting({category = category, variable = variable, varType = varType, label = label, default = default, proxy = true}, getter, setter)
	end

	local function AddControl(kind, category, setting, extra, tooltip)
		local control = {kind = kind, category = category, setting = setting, extra = extra, tooltip = tooltip}
		table.insert(fake.controls, control)
		return control
	end

	function fake.CreateCheckbox(category, setting, tooltip)
		return AddControl("checkbox", category, setting, nil, tooltip)
	end

	function fake.CreateDropdown(category, setting, options, tooltip)
		return AddControl("dropdown", category, setting, options, tooltip)
	end

	function fake.CreateSlider(category, setting, options, tooltip)
		return AddControl("slider", category, setting, options, tooltip)
	end

	function fake.CreateColorSwatch(category, setting, tooltip)
		return AddControl("color", category, setting, nil, tooltip)
	end

	function fake.CreateSliderOptions(low, high, step)
		local options = {low = low, high = high, step = step}
		function options:SetLabelFormatter(_, formatter)
			self.formatter = formatter
		end

		return options
	end

	function fake.CreateControlTextContainer()
		local container = {items = {}}
		function container:Add(value, label)
			table.insert(self.items, {value = value, label = label})
		end

		function container:GetData()
			return self.items
		end

		return container
	end

	function fake.RegisterInitializer(category, initializer)
		table.insert(fake.initializers, {category = category, initializer = initializer})
	end

	function fake.OpenToCategory(id)
		table.insert(fake.opened, id)
	end

	Settings = fake
	CreateSettingsButtonInitializer = function(label, buttonText, onClick, tooltip, addSearchTags)
		return {kind = "button", label = label, buttonText = buttonText, onClick = onClick, tooltip = tooltip, addSearchTags = addSearchTags}
	end
	CreateSettingsListSectionHeaderInitializer = function(text)
		return {kind = "header", text = text}
	end
	MinimalSliderWithSteppersMixin = {Label = {Right = "right"}}
end

function SettingFor(key)
	for _, setting in ipairs(Settings.settings) do
		if (setting.key == key or setting.variable == key) then
			return setting
		end
	end

	error("no setting registered for " .. key, 2)
end

function Buttons()
	local buttons = {}
	for _, entry in ipairs(Settings.initializers) do
		if (entry.initializer.kind == "button") then
			table.insert(buttons, entry.initializer)
		end
	end

	return buttons
end

function CategoryNamed(name)
	for _, category in ipairs(Settings.categories) do
		if (category.name == name) then
			return category
		end
	end

	error("no category named " .. name, 2)
end

function FrameNamed(name)
	for _, frame in ipairs(world.frames) do
		if (frame.frameName == name) then
			return frame
		end
	end

	return nil
end

function Fire(event, ...)
	local count = 0
	for _, frame in ipairs(world.frames) do
		if (frame.events[event] and frame.scripts.OnEvent ~= nil) then
			count = count + 1
			frame.scripts.OnEvent(frame, event, ...)
		end
	end

	assert(count > 0, "no frame listens to " .. event)
end

function Slash(text)
	assert(SlashCmdList["BULLYCHAT"] ~= nil, "the slash command is not registered")
	SlashCmdList["BULLYCHAT"](text)
end

function Boot()
	for name in pairs(world.owned) do
		world.Unset(name)
	end

	world.frames = {}
	SlashCmdList["BULLYCHAT"] = nil
	InstallSettings()
	addon = {}
	for _, item in ipairs(__toc) do
		local chunk, err = loadstring(item.source, "@" .. item.name)
		if (not chunk) then
			error(err, 0)
		end

		setfenv(chunk, _G)
		chunk(ADDON, addon)
	end
end

function Load(account, character, history)
	Boot()
	BullyChatDB = account
	BullyChatCharDB = character
	BullyChatHistoryDB = history
	Fire("ADDON_LOADED", ADDON)
end

function Mirror()
	addon.Source:Init()
	addon.Source:HideNative()
	addon.History:Init()
end
