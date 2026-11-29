local addonName, ns = ...

local Display = {}
ns.Display = Display

local DEFAULT_COLOR = { r = 1, g = 1, b = 1, a = 1 }

local DEFAULTS = {
	tabBorder = "Blizzard",
	tabBorderSize = 12,
	tabBorderColor = DEFAULT_COLOR,
	tabPadding = 0,
	tabSpacing = 1,
	chatBorder = "Blizzard",
	chatBorderSize = 12,
	chatBorderColor = DEFAULT_COLOR,
	chatPadding = 0,
	inputBorder = "Blizzard",
	inputBorderSize = 12,
	inputBorderColor = DEFAULT_COLOR,
	inputPadding = 0,
	inputTextPadding = 0,
	inputBorderChatColor = true,
	inputHeight = 32,
	fadeBackground = 2,
	fadeTabs = true,
	tabRestAlpha = 40,
	fadeText = true,
	peekText = true,
	clickRefreshText = true,
	textVisibleSeconds = 120,
	fadeDelay = 1,
	fadeDuration = 2,
}
Display.DEFAULTS = DEFAULTS

local RANGES = {
	tabBorderSize = { 1, 32 },
	chatBorderSize = { 1, 32 },
	inputBorderSize = { 1, 32 },
	tabPadding = { 0, 20 },
	tabSpacing = { -10, 20 },
	chatPadding = { 0, 30 },
	inputPadding = { 0, 30 },
	inputTextPadding = { 0, 30 },
	inputHeight = { 20, 48 },
	fadeBackground = { 1, 3 },
	tabRestAlpha = { 0, 100 },
	textVisibleSeconds = { 5, 600 },
	fadeDelay = { 0, 10 },
	fadeDuration = { 0, 10 },
}
Display.RANGES = RANGES

local callbacks = {}

local function Store(create)
	local db = ns.config
	if type(db) ~= "table" then
		return nil
	end
	if type(db.display) ~= "table" then
		if not create then
			return nil
		end
		db.display = {}
	end
	return db.display
end

local function IsColor(value)
	return type(value) == "table" and type(value.r) == "number" and type(value.g) == "number"
		and type(value.b) == "number"
end

function Display:Get(key)
	local default = DEFAULTS[key]
	local store = Store(false)
	local value = store and store[key]
	if value == nil then
		return default
	end
	if type(default) == "table" then
		if not IsColor(value) then
			return default
		end
		if value.a == nil then
			return { r = value.r, g = value.g, b = value.b, a = 1 }
		end
		return value
	end
	if type(value) ~= type(default) then
		return default
	end
	local range = RANGES[key]
	if range then
		if value < range[1] then
			return range[1]
		elseif value > range[2] then
			return range[2]
		end
	end
	return value
end

function Display:RegisterCallback(fn)
	if type(fn) == "function" then
		callbacks[#callbacks + 1] = fn
	end
end

function Display:Changed(key)
	local value = self:Get(key)
	for _, fn in ipairs(callbacks) do
		local ok, err = pcall(fn, key, value)
		if not ok and ns.Print then
			ns.Print("display callback error: " .. tostring(err))
		end
	end
end

function Display:Set(key, value)
	if DEFAULTS[key] == nil then
		return
	end
	local store = Store(true)
	if not store then
		return
	end
	store[key] = value
	self:Changed(key)
end
