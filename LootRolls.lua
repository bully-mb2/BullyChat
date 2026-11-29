local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local LootRolls = {}
ns.LootRolls = LootRolls

local STRINGS = {
	{ "LOOT_ROLL_NEED", "need", "choice", { "name", "item" }, nil, "%s has selected Need for: %s" },
	{ "LOOT_ROLL_NEED_SELF", "need", "choice", { "item" }, true, "You have selected Need for: %s" },
	{ "LOOT_ROLL_GREED", "greed", "choice", { "name", "item" }, nil, "%s has selected Greed for: %s" },
	{ "LOOT_ROLL_GREED_SELF", "greed", "choice", { "item" }, true, "You have selected Greed for: %s" },
	{ "LOOT_ROLL_DISENCHANT", "disenchant", "choice", { "name", "item" }, nil, "%s has selected Disenchant for: %s" },
	{ "LOOT_ROLL_DISENCHANT_SELF", "disenchant", "choice", { "item" }, true, "You have selected Disenchant for: %s" },
	{ "LOOT_ROLL_TRANSMOG", "transmog", "choice", { "name", "item" } },
	{ "LOOT_ROLL_TRANSMOG_SELF", "transmog", "choice", { "item" }, true },
	{ "LOOT_ROLL_PASSED", "pass", "choice", { "name", "item" }, nil, "%s passed on: %s" },
	{ "LOOT_ROLL_PASSED_SELF", "pass", "choice", { "item" }, true, "You passed on: %s" },
	{ "LOOT_ROLL_PASSED_AUTO", "pass", "choice", { "name", "item" }, nil, "%s automatically passed on: %s because he cannot loot that item." },
	{ "LOOT_ROLL_PASSED_AUTO_FEMALE", "pass", "choice", { "name", "item" }, nil, "%s automatically passed on: %s because she cannot loot that item." },
	{ "LOOT_ROLL_PASSED_SELF_AUTO", "pass", "choice", { "item" }, true, "You automatically passed on: %s because you cannot loot that item." },
	{ "LOOT_ROLL_ROLLED_NEED", "need", "roll", { "roll", "item", "name" }, nil, "Need Roll - %d for %s by %s" },
	{ "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "need", "roll", { "roll", "item", "name" } },
	{ "LOOT_ROLL_ROLLED_GREED", "greed", "roll", { "roll", "item", "name" }, nil, "Greed Roll - %d for %s by %s" },
	{ "LOOT_ROLL_ROLLED_DE", "disenchant", "roll", { "roll", "item", "name" }, nil, "Disenchant Roll - %d for %s by %s" },
	{ "LOOT_ROLL_ROLLED_TRANSMOG", "transmog", "roll", { "roll", "item", "name" } },
	{ "LOOT_ROLL_WON", "won", "won", { "name", "item" }, nil, "%s won: %s" },
	{ "LOOT_ROLL_YOU_WON", "won", "won", { "item" }, true, "You won: %s" },
	{ "LOOT_ROLL_WON_NO_SPAM_NEED", "need", "won", { "name", "roll", "item" } },
	{ "LOOT_ROLL_WON_NO_SPAM_GREED", "greed", "won", { "name", "roll", "item" } },
	{ "LOOT_ROLL_WON_NO_SPAM_DE", "disenchant", "won", { "name", "roll", "item" } },
	{ "LOOT_ROLL_WON_NO_SPAM_TRANSMOG", "transmog", "won", { "name", "roll", "item" } },
	{ "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "need", "won", { "roll", "item" }, true },
	{ "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "greed", "won", { "roll", "item" }, true },
	{ "LOOT_ROLL_YOU_WON_NO_SPAM_DE", "disenchant", "won", { "roll", "item" }, true },
	{ "LOOT_ROLL_YOU_WON_NO_SPAM_TRANSMOG", "transmog", "won", { "roll", "item" }, true },
	{ "LOOT_ROLL_ALL_PASSED", "pass", "allpass", { "item" }, nil, "Everyone passed on: %s" },
}

local ATLAS = {
	need = "lootroll-icon-need",
	greed = "lootroll-icon-greed",
	pass = "lootroll-icon-pass",
	transmog = "lootroll-icon-transmog",
	won = "lootroll-icon-checkmark",
}
local FILE = {
	need = "Interface\\Buttons\\UI-GroupLoot-Dice-Up",
	greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
	pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
	disenchant = "Interface\\Buttons\\UI-GroupLoot-DE-Up",
	transmog = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
	won = "Interface\\RaidFrame\\ReadyCheck-Ready",
}

local ROLL_COLOR = "|cffffffff"
local DIM_COLOR = "|cff808080"

local compiled
local found, missing = {}, {}

local function BuildPattern(format, roles)
	local parts, order = { "^" }, {}
	local i, length, nextArg = 1, #format, 1
	while i <= length do
		local char = format:sub(i, i)
		if char == "%" then
			if format:sub(i + 1, i + 1) == "%" then
				parts[#parts + 1] = "%%"
				i = i + 2
			else
				local num, spec, after = format:match("^(%d+)%$([sd])()", i + 1)
				if not num then
					spec, after = format:match("^([sd])()", i + 1)
				end
				if not spec then
					return nil
				end
				local index = num and tonumber(num) or nextArg
				if not num then
					nextArg = nextArg + 1
				end
				local role = roles[index]
				if not role then
					return nil
				end
				parts[#parts + 1] = spec == "d" and "(%d+)" or "(.-)"
				order[#order + 1] = role
				i = after
			end
		else
			if char:find("[%^%$%(%)%.%[%]%*%+%-%?]") then
				parts[#parts + 1] = "%" .. char
			else
				parts[#parts + 1] = char
			end
			i = i + 1
		end
	end
	parts[#parts + 1] = "$"
	return table.concat(parts), order
end

LootRolls.BuildPattern = BuildPattern

local function StripHistoryLink(format)
	local link, rest = format:match("^(|HlootHistory:.-|h.-|h:%s*)(.*)$")
	if not link then
		return format
	end
	local skip = 0
	for spec in link:gmatch("%%(%%?)") do
		if spec == "" then
			skip = skip + 1
		end
	end
	if skip > 0 then
		rest = rest:gsub("%%(%d+)%$", function(num)
			return "%" .. (tonumber(num) - skip) .. "$"
		end)
	end
	return rest
end

local function Compile()
	compiled, found, missing = {}, {}, {}
	for _, entry in ipairs(STRINGS) do
		local name = entry[1]
		local format = _G[name]
		local fallback = false
		if type(format) ~= "string" or issecretvalue(format) or format == "" then
			format = entry[6]
			fallback = format ~= nil
		end
		local pattern, order
		if type(format) == "string" then
			format = StripHistoryLink(format)
			pattern, order = BuildPattern(format, entry[4])
			if not pattern and not fallback and entry[6] then
				format, fallback = entry[6], true
				pattern, order = BuildPattern(format, entry[4])
			end
		end
		if type(format) == "string" then
			if pattern then
				compiled[#compiled + 1] = {
					pattern = pattern, order = order, kind = entry[2], shape = entry[3], self = entry[5],
					name = name, length = #format, roles = entry[4], format = format,
				}
				found[#found + 1] = fallback and (name .. " (English fallback)") or name
			else
				missing[#missing + 1] = name .. " (shape not understood)"
			end
		else
			missing[#missing + 1] = name
		end
	end
	table.sort(compiled, function(a, b)
		return a.length > b.length
	end)
end

local iconCache = {}

local function Icon(kind)
	local markup = iconCache[kind]
	if markup then
		return markup
	end
	local atlas = ATLAS[kind]
	local hasAtlas = false
	if atlas and C_Texture and C_Texture.GetAtlasInfo then
		local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
		hasAtlas = ok and type(info) == "table"
	end
	if hasAtlas then
		markup = "|A:" .. atlas .. ":0:0|a"
	else
		markup = "|T" .. (FILE[kind] or FILE.pass) .. ":0|t"
	end
	iconCache[kind] = markup
	return markup
end

function LootRolls:WonIcon()
	return Icon("won")
end

local function ClassColored(name, unit)
	if name:find("|", 1, true) then
		return name
	end
	local ok, _, classFile = pcall(UnitClass, unit or name)
	if ok and type(classFile) == "string" and not issecretvalue(classFile) then
		local colors = _G.RAID_CLASS_COLORS
		local color = colors and colors[classFile]
		if color and type(color.colorStr) == "string" then
			return "|c" .. color.colorStr .. name .. "|r"
		end
	end
	return name
end

local function SelfName()
	local ok, name, surname = pcall(UnitName, "player")
	if not ok or type(name) ~= "string" or issecretvalue(name) or name == "" then
		return nil
	end
	if type(surname) == "string" and not issecretvalue(surname) and surname ~= "" then
		return name .. " " .. surname
	end
	return name
end

local function Parse(text)
	if not compiled then
		Compile()
	end
	for _, entry in ipairs(compiled) do
		local captures = { text:match(entry.pattern) }
		if captures[1] then
			local fields = {}
			for index, role in ipairs(entry.order) do
				fields[role] = captures[index]
			end
			local valid = fields.item and fields.item:find("|H", 1, true)
				and (fields.roll == nil or tonumber(fields.roll))
				and (fields.name == nil or (fields.name ~= "" and #fields.name <= 64 and not fields.name:find(": ", 1, true)))
			if valid then
				return entry, fields
			end
		end
	end
	return nil
end

local function PlayerKey(entry, fields)
	if entry.self then
		return "self"
	end
	local name = fields.name
	if type(name) ~= "string" then
		return nil
	end
	name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
	name = name:gsub("|H.-|h", ""):gsub("|h", "")
	name = name:match("^%s*([^%-]-)%s*$") or name:match("^%s*([^%-]-)%s*%-")
	if not name or name == "" then
		return nil
	end
	local own = SelfName()
	own = own and own:match("^([^%-]+)")
	if name == own or (type(_G.YOU) == "string" and name == _G.YOU) then
		return "self"
	end
	return name
end

function LootRolls:Shape(text)
	if type(text) ~= "string" or issecretvalue(text) then
		return nil
	end
	local entry, fields = Parse(text)
	if not entry then
		return nil
	end
	return entry.shape, entry.kind, PlayerKey(entry, fields)
end

function LootRolls:Rewrite(text, won)
	if type(text) ~= "string" or not text:find("|Hitem", 1, true) then
		return nil
	end
	local historyLink, body = text:match("^(|HlootHistory:[^|]*|h).-|h: (.*)$")
	if not historyLink then
		body = text
	end
	local entry, fields = Parse(body)
	if not entry then
		return nil
	end
	text = body
	local kind, shape = entry.kind, entry.shape
	if shape == "choice" and kind == "pass" and ns.config and ns.config.lootHidePasses == true then
		return false
	end

	local function Linked(icon)
		if historyLink then
			return historyLink .. icon .. "|h"
		end
		return icon
	end

	if shape == "allpass" then
		return Linked(Icon("pass")) .. " " .. DIM_COLOR .. text .. "|r"
	end

	local name
	if entry.self then
		local own = SelfName() or "You"
		name = kind == "pass" and (DIM_COLOR .. own .. "|r") or ClassColored(own, "player")
	else
		name = fields.name
		if kind == "pass" then
			name = DIM_COLOR .. name .. "|r"
		else
			name = ClassColored(name)
		end
	end

	local parts = {}
	if shape == "won" then
		parts[#parts + 1] = Linked(Icon("won"))
	elseif won then
		parts[#parts + 1] = Linked(Icon("won"))
		parts[#parts + 1] = Icon(kind)
	else
		parts[#parts + 1] = Linked(Icon(kind))
	end
	if fields.roll and shape ~= "won" then
		parts[#parts + 1] = ROLL_COLOR .. fields.roll .. "|r"
	end
	parts[#parts + 1] = name
	parts[#parts + 1] = fields.item
	if shape == "won" and fields.roll then
		parts[#parts + 1] = Icon(kind) .. " " .. ROLL_COLOR .. fields.roll .. "|r"
	end
	return table.concat(parts, " ")
end

function LootRolls:Report()
	Compile()
	local item = "|cffffffff|Hitem:2589::::::::60:::::::::|h[Linen Cloth]|h|r"
	local sample = { name = "Bully", item = item, roll = 87 }
	local pass, fail = 0, 0
	local shown = {}
	for _, entry in ipairs(compiled) do
		local args = {}
		for index, role in ipairs(entry.roles) do
			args[index] = sample[role]
		end
		local ok, line = pcall(string.format, entry.format, unpack(args, 1, #entry.roles))
		local parsed = ok and Parse(line)
		if parsed and parsed.kind == entry.kind and parsed.shape == entry.shape and parsed.self == entry.self then
			pass = pass + 1
			local key = entry.kind .. "/" .. entry.shape .. (entry.self and "/self" or "")
			if not shown[key] then
				shown[key] = true
				local hide = ns.config and ns.config.lootHidePasses
				if ns.config then
					ns.config.lootHidePasses = false
				end
				ns.Print(entry.name .. ": " .. tostring(self:Rewrite(line)))
				if ns.config then
					ns.config.lootHidePasses = hide
				end
			end
		else
			fail = fail + 1
			ns.Print("|cffff4040loot pattern FAIL|r " .. entry.name .. ": " .. tostring(ok and line or "format error"))
		end
	end
	ns.Print(("loot rolls: %d strings found, %d round trips passed, %d failed."):format(#found, pass, fail))
	local fallbacks = {}
	for _, name in ipairs(found) do
		if name:find("fallback", 1, true) then
			fallbacks[#fallbacks + 1] = name:match("^(%S+)")
		end
	end
	if #fallbacks > 0 then
		ns.Print("using English text for: " .. table.concat(fallbacks, ", "))
	end
	if #missing > 0 then
		ns.Print("not in this client: " .. table.concat(missing, ", "))
	end
end

local SIM_PREFIX = "|HlootHistory:0|h[Loot]|h: "
local SIM_ITEMS = {
	"|cnIQ2:|Hitem:12753::::::::60:::::::::|h[Skin of Shadow]|h|r",
	"|cnIQ3:|Hitem:13983::::::::60:::::::::|h[Gravestone War Axe]|h|r",
	"|cnIQ1:|Hitem:14047::::::::60:::::::::|h[Runecloth]|h|r",
}
local SIM_NAMES = { "Gnorbert Sprocket", "Mirella Thistlewick", "Doran Oakhallow", "Tessa Brightcog" }

local function SimNames()
	local names = {}
	for i = 1, 4 do
		local ok, name = pcall(UnitName, "party" .. i)
		if ok and type(name) == "string" and not issecretvalue(name) and name ~= "" then
			names[#names + 1] = name
		end
	end
	for _, name in ipairs(SIM_NAMES) do
		if #names >= 4 then
			break
		end
		names[#names + 1] = name
	end
	return names
end

local function LootFrameIDs()
	local ids = {}
	for id = 1, (NUM_CHAT_WINDOWS or 10) do
		local frame = _G["ChatFrame" .. id]
		local list = frame and frame.messageTypeList
		if type(list) == "table" then
			for _, group in ipairs(list) do
				if not issecretvalue(group) and group == "LOOT" then
					ids[#ids + 1] = id
					break
				end
			end
		end
	end
	if #ids == 0 then
		ids[1] = 1
	end
	return ids
end

function LootRolls:SimLine(name, values, drop)
	if not compiled then
		Compile()
	end
	for _, entry in ipairs(compiled) do
		if entry.name == name then
			local args = {}
			for index, role in ipairs(entry.roles) do
				args[index] = values[role]
			end
			local ok, text = pcall(string.format, entry.format, unpack(args, 1, #entry.roles))
			if ok then
				return "|HlootHistory:" .. tostring(drop or 0) .. "|h[Loot]|h: " .. text
			end
			return nil
		end
	end
	return nil
end

function LootRolls:FrameIDs()
	return LootFrameIDs()
end

function LootRolls:Simulate()
	Compile()
	local byName = {}
	for _, entry in ipairs(compiled) do
		byName[entry.name] = entry
	end
	local function Line(name, values)
		local entry = byName[name]
		if not entry then
			return nil
		end
		local args = {}
		for index, role in ipairs(entry.roles) do
			args[index] = values[role]
		end
		local ok, text = pcall(string.format, entry.format, unpack(args, 1, #entry.roles))
		return ok and (SIM_PREFIX .. text) or nil
	end

	local me = SelfName() or "You"
	local names = SimNames()
	local first, second, third = SIM_ITEMS[1], SIM_ITEMS[2], SIM_ITEMS[3]
	local lines = {
		SIM_PREFIX .. first,
		Line("LOOT_ROLL_NEED_SELF", { item = first }),
		Line("LOOT_ROLL_GREED", { name = names[1], item = first }),
		Line("LOOT_ROLL_NEED", { name = names[2], item = first }),
		Line("LOOT_ROLL_PASSED", { name = names[3], item = first }),
		Line("LOOT_ROLL_PASSED_AUTO", { name = names[4], item = first }),
		Line("LOOT_ROLL_ROLLED_NEED", { roll = 87, item = first, name = me }),
		Line("LOOT_ROLL_ROLLED_NEED", { roll = 42, item = first, name = names[2] }),
		Line("LOOT_ROLL_WON", { name = me, item = first }),
		SIM_PREFIX .. second,
		Line("LOOT_ROLL_GREED_SELF", { item = second }),
		Line("LOOT_ROLL_GREED", { name = names[1], item = second }),
		Line("LOOT_ROLL_PASSED", { name = names[2], item = second }),
		Line("LOOT_ROLL_ROLLED_GREED", { roll = 12, item = second, name = me }),
		Line("LOOT_ROLL_ROLLED_GREED", { roll = 61, item = second, name = names[1] }),
		Line("LOOT_ROLL_WON", { name = names[1], item = second }),
		SIM_PREFIX .. third,
		Line("LOOT_ROLL_PASSED_SELF", { item = third }),
		Line("LOOT_ROLL_ALL_PASSED", { item = third }),
	}

	local info = ChatTypeInfo and ChatTypeInfo.LOOT
	local r, g, b = 0, 0.67, 0
	local chatTypeID
	if info then
		r, g, b, chatTypeID = info.r or r, info.g or g, info.b or b, info.id
	end
	local shown = 0
	for _, id in ipairs(LootFrameIDs()) do
		local any = false
		for i = 1, table.maxn(lines) do
			local text = lines[i]
			if text and ns.Source:Inject(id, text, r, g, b, chatTypeID) then
				any = true
			end
		end
		if any then
			shown = shown + 1
		end
	end
	if shown == 0 then
		ns.Print("no BullyChat tab shows loot, nothing simulated.")
	end
end
