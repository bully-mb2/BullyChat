local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end
local type = type
local find = string.find
local sub = string.sub
local gsub = string.gsub

local ChannelNames = {}
ns.ChannelNames = ChannelNames

local LINK_PATTERN = "(|Hchannel:[^|]*|h%[)([^|]*)(%]|h)"

local function ShortenName(name)
	if not find(name, "^%d+%. ") then
		return name
	end
	local dash = find(name, " - ", 1, true)
	if not dash then
		return name
	end
	return sub(name, 1, dash - 1)
end

local function Replace(open, name, close)
	return open .. ShortenName(name) .. close
end

function ChannelNames:Shorten(text)
	if type(text) ~= "string" or issecretvalue(text) or text == "" then
		return text
	end
	if not find(text, "|Hchannel:", 1, true) then
		return text
	end
	local ok, result = pcall(gsub, text, LINK_PATTERN, Replace)
	if ok and type(result) == "string" then
		return result
	end
	return text
end

local CASES = {
	{
		"message prefix",
		"|Hchannel:channel:4|h[4. Trade - French 34]|h [Bob]: hi",
		"|Hchannel:channel:4|h[4. Trade]|h [Bob]: hi",
	},
	{
		"general link",
		"|Hchannel:channel:1|h[1. General - Elwynn Forest]|h [Bob]: hi",
		"|Hchannel:channel:1|h[1. General]|h [Bob]: hi",
	},
	{
		"custom channel unchanged",
		"|Hchannel:channel:5|h[5. mychannel]|h [Bob]: hi",
		"|Hchannel:channel:5|h[5. mychannel]|h [Bob]: hi",
	},
	{
		"plain text unchanged",
		"[4. Trade - City] Bob: hi",
		"[4. Trade - City] Bob: hi",
	},
	{
		"notice with uppercase CHANNEL",
		"Joined Channel: |Hchannel:CHANNEL:4|h[4. Trade - French 34]|h",
		"Joined Channel: |Hchannel:CHANNEL:4|h[4. Trade]|h",
	},
	{
		"second dash in body unchanged",
		"|Hchannel:channel:4|h[4. Trade - French 34]|h [Bob]: a - b",
		"|Hchannel:channel:4|h[4. Trade]|h [Bob]: a - b",
	},
	{
		"empty string",
		"",
		"",
	},
	{
		"link plus plain text copy",
		"|Hchannel:channel:4|h[4. Trade - City]|h [Bob]: [4. Trade - City]",
		"|Hchannel:channel:4|h[4. Trade]|h [Bob]: [4. Trade - City]",
	},
}

function ChannelNames:SelfTest()
	local pass, fail = 0, 0
	for _, case in ipairs(CASES) do
		local name, input, expected = case[1], case[2], case[3]
		local got = self:Shorten(input)
		if got == expected then
			pass = pass + 1
		else
			fail = fail + 1
			ns.Print(("ChannelNames FAIL (%s): got %q, expected %q"):format(name, tostring(got), expected))
		end
	end
	ns.Print(("ChannelNames self test: %d passed, %d failed"):format(pass, fail))
end
