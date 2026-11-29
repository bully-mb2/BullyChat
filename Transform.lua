local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end
local pcall = pcall
local date = date

local Transform = {}
ns.Transform = Transform

local STAMP_COLOR = "|cff9d9d9d"

local function Stamp(when)
	local stamp
	if when then
		stamp = date("%H:%M", when)
	else
		stamp = date("%H:%M")
	end
	return STAMP_COLOR .. stamp .. "|r "
end

local function Enabled(key)
	return not (ns.config and ns.config[key] == false)
end

local nativePatterns = {}

local DATE_DIGITS = {
	H = "%d%d", I = "%d%d", M = "%d%d", S = "%d%d", d = "%d%d", m = "%d%d", y = "%d%d", j = "%d%d%d",
	Y = "%d%d%d%d", X = "%d%d:%d%d:%d%d", R = "%d%d:%d%d", T = "%d%d:%d%d:%d%d",
}

local function NativeStampPattern(format)
	local cached = nativePatterns[format]
	if cached ~= nil then
		return cached
	end
	local parts, i, length = { "^" }, 1, #format
	local ok = true
	while i <= length do
		local char = format:sub(i, i)
		if char == "%" then
			local code = format:sub(i + 1, i + 1)
			if DATE_DIGITS[code] then
				parts[#parts + 1] = DATE_DIGITS[code]
			elseif code == "p" then
				parts[#parts + 1] = "[^%s]+"
			elseif code == "%" then
				parts[#parts + 1] = "%%"
			else
				ok = false
				break
			end
			i = i + 2
		else
			if char:find("[%^%$%(%)%%%.%[%]%*%+%-%?]") then
				parts[#parts + 1] = "%" .. char
			else
				parts[#parts + 1] = char
			end
			i = i + 1
		end
	end
	cached = ok and table.concat(parts) or false
	nativePatterns[format] = cached
	return cached
end

local function NativeStampFormat()
	-- The CVar first: GetTimestampFormat reads Settings, which is not loaded yet at PLAYER_LOGIN (seen in game).
	local format = GetCVar and GetCVar("showTimestamps")
	if type(format) ~= "string" or issecretvalue(format) or format == "" then
		local util = ChatFrameUtil
		format = util and util.GetTimestampFormat and util.GetTimestampFormat()
	end
	if type(format) == "string" and not issecretvalue(format) and format ~= "" and format ~= "none" then
		return format
	end
	return nil
end

function Transform:StripNativeStamp(text)
	if type(text) ~= "string" or issecretvalue(text) or text == "" then
		return text
	end
	local format = NativeStampFormat()
	local pattern = format and NativeStampPattern(format)
	if pattern then
		text = text:gsub(pattern, "", 1)
	end
	return text
end

function Transform:Init()
end

function Transform:Apply(text, when, won)
	local stamp = Enabled("timestamps")
	local nativeFormat = stamp and NativeStampFormat()
	if issecretvalue(text) then
		if stamp and not nativeFormat and ns.stats and ns.stats.secretConcat == true then
			local ok, result = pcall(function()
				return Stamp(when) .. text
			end)
			if ok then
				return result
			end
		end
		return text
	end

	if text == nil or text == "" then
		return text
	end

	if nativeFormat then
		local pattern = NativeStampPattern(nativeFormat)
		if pattern then
			text = text:gsub(pattern, "", 1)
		end
	end

	if Enabled("lootRollIcons") and ns.LootRolls then
		local rewritten = ns.LootRolls:Rewrite(text, won)
		if rewritten == false then
			return nil
		elseif rewritten then
			text = rewritten
			won = nil
		end
	end
	if won and ns.LootRolls then
		text = ns.LootRolls:WonIcon() .. " " .. text
	end

	if Enabled("shortChannels") and ns.ChannelNames and ns.ChannelNames.Shorten then
		text = ns.ChannelNames:Shorten(text)
	end
	if Enabled("links") and ns.Links and ns.Links.Linkify then
		text = ns.Links:Linkify(text)
	end
	if stamp then
		return Stamp(when) .. text
	end
	return text
end
