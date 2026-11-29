local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local Combo = {}
ns.Combo = Combo

Combo.WINDOW_MIN, Combo.WINDOW_MAX, Combo.WINDOW_DEFAULT = 5, 300, 30

local GROUP_IDLE = 300
local GROUP_MAX_AGE = 600
local GROUP_MAX_LINES = 120
local GROUP_MAX_OPEN = 20
local SWEEP_EVERY = 200

local COUNTER_COLOR = "|cff9d9d9d"

function Combo:RepeatsEnabled()
	return not (ns.config and ns.config.comboLines == false)
end

function Combo:GroupsEnabled()
	return not (ns.config and ns.config.lootGroups == false)
end

function Combo:GetWindow()
	local value = ns.config and ns.config.comboWindow
	if type(value) ~= "number" then
		return self.WINDOW_DEFAULT
	end
	return math.max(self.WINDOW_MIN, math.min(self.WINDOW_MAX, value))
end

function Combo:Counter(count)
	return " " .. COUNTER_COLOR .. "(x" .. count .. ")|r"
end

local function LootTypeID()
	local info = ChatTypeInfo and ChatTypeInfo.LOOT
	return info and info.id
end

local function Normalise(text)
	text = text:gsub("(|Hplayer:[^:|]*):%d+", "%1:0")
	text = text:gsub("(|HBNplayer:[^:|]*:[^:|]*):%d+", "%1:0")
	return text
end

local function Classify(text, chatTypeID)
	if type(text) ~= "string" or issecretvalue(text) or text == "" then
		return nil
	end
	if issecretvalue(chatTypeID) then
		return nil
	end
	if ns.Transform and ns.Transform.StripNativeStamp then
		text = ns.Transform:StripNativeStamp(text)
	end
	local lootID = LootTypeID()
	if lootID ~= nil and chatTypeID == lootID and Combo:GroupsEnabled() then
		local drop = text:match("^|HlootHistory:(%d+)|h")
		if drop then
			return "roll", drop, text
		end
		local item = text:match("|Hitem:(%d+)")
		if item then
			return "lootitem", item, text
		end
	end
	if not (Combo:RepeatsEnabled() or Combo:GainsEnabled()) then
		return nil
	end
	return "line", tostring(chatTypeID) .. "\31" .. Normalise(text), text
end

local GAINS = {
	{ "lootSelf", "sum", {
		{ "LOOT_ITEM_SELF_MULTIPLE", { "item", "qty" }, "You receive loot: %sx%d." },
		{ "LOOT_ITEM_SELF", { "item" }, "You receive loot: %s." } } },
	{ "lootOther", "sum", {
		{ "LOOT_ITEM_MULTIPLE", { "name", "item", "qty" }, "%s receives loot: %sx%d." },
		{ "LOOT_ITEM", { "name", "item" }, "%s receives loot: %s." } } },
	{ "pushedSelf", "sum", {
		{ "LOOT_ITEM_PUSHED_SELF_MULTIPLE", { "item", "qty" }, "You receive item: %sx%d." },
		{ "LOOT_ITEM_PUSHED_SELF", { "item" }, "You receive item: %s." } } },
	{ "createdSelf", "sum", {
		{ "LOOT_ITEM_CREATED_SELF_MULTIPLE", { "item", "qty" }, "You create: %sx%d." },
		{ "LOOT_ITEM_CREATED_SELF", { "item" }, "You create: %s." } } },
	{ "createdOther", "sum", {
		{ "CREATED_ITEM_MULTIPLE", { "name", "item", "qty" }, "%s creates: %sx%d." },
		{ "CREATED_ITEM", { "name", "item" }, "%s creates: %s." } } },
	{ "currency", "sum", {
		{ "CURRENCY_GAINED_MULTIPLE", { "item", "qty" }, "You receive currency: %s x%d." },
		{ "CURRENCY_GAINED", { "item" }, "You receive currency: %s." } } },
	{ "moneySelf", "money", { { "YOU_LOOT_MONEY", { "money" }, "You loot %s" } } },
	{ "moneyShare", "money", { { "LOOT_MONEY_SPLIT", { "money" }, "Your share of the loot is %s." } } },
	{ "moneyOther", "money", { { "LOOT_MONEY", { "name", "money" }, "%s loots %s." } } },
	{ "repUp", "sum", { { "FACTION_STANDING_INCREASED", { "faction", "qty" }, "Your reputation with %s has increased by %d." } } },
	{ "repDown", "sum", { { "FACTION_STANDING_DECREASED", { "faction", "qty" }, "Your reputation with %s has decreased by %d." } } },
	{ "xpKill", "sum", { { "COMBATLOG_XPGAIN_FIRSTPERSON", { "target", "qty" }, "%s dies, you gain %d experience." } } },
	{ "xp", "sum", { { "COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED", { "qty" }, "You gain %d experience." } } },
	{ "honor", "sum", { { "COMBATLOG_HONORAWARD", { "qty" }, "You have been awarded %d honor points." } } },
	{ "skill", "latest", { { "SKILL_RANK_UP", { "skill", "qty" }, "Your skill in %s has increased to %d." } } },
}

local KEY_ROLES = { "name", "item", "faction", "target", "skill" }

local MONEY_UNITS = {
	{ "GOLD_AMOUNT", "%d Gold", 10000 },
	{ "SILVER_AMOUNT", "%d Silver", 100 },
	{ "COPPER_AMOUNT", "%d Copper", 1 },
}

local gainPatterns
local moneyUnits

function Combo:GainsEnabled()
	return not (ns.config and ns.config.comboGains == false)
end

local function GlobalOr(name, english)
	local value = _G[name]
	if type(value) == "string" and not issecretvalue(value) and value ~= "" then
		return value
	end
	return english
end

local function CompileGains()
	gainPatterns, moneyUnits = {}, {}
	local build = ns.LootRolls and ns.LootRolls.BuildPattern
	if not build then
		return
	end
	for _, family in ipairs(GAINS) do
		local strings = family[3]
		local multi = { format = GlobalOr(strings[1][1], strings[1][3]), roles = strings[1][2] }
		local single = strings[2] and { format = GlobalOr(strings[2][1], strings[2][3]), roles = strings[2][2] } or nil
		for index, entry in ipairs(strings) do
			local format = GlobalOr(entry[1], entry[3])
			local pattern, order = build(format, entry[2])
			if pattern then
				gainPatterns[#gainPatterns + 1] = {
					pattern = pattern, order = order, family = family[1], mode = family[2], multi = multi,
					single = single, length = #format,
				}
			end
		end
	end
	table.sort(gainPatterns, function(a, b)
		return a.length > b.length
	end)
	for _, unit in ipairs(MONEY_UNITS) do
		local format = GlobalOr(unit[1], unit[2])
		local pattern = format:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%d", "(%%d+)")
		if pattern:find("(%d+)", 1, true) then
			moneyUnits[#moneyUnits + 1] = { pattern = pattern, format = format, value = unit[3] }
		end
	end
end

local function ParseMoney(text)
	local copper, found, rest = 0, false, text
	for _, unit in ipairs(moneyUnits) do
		local amount = text:match(unit.pattern)
		if amount then
			copper = copper + tonumber(amount) * unit.value
			found = true
			rest = rest:gsub(unit.pattern, "")
		end
	end
	if not found or rest:gsub("[,%s]", "") ~= "" then
		return nil
	end
	return copper
end

local function FormatMoney(copper)
	local parts = {}
	for _, unit in ipairs(moneyUnits) do
		local amount = math.floor(copper / unit.value)
		copper = copper - amount * unit.value
		if amount > 0 then
			parts[#parts + 1] = unit.format:format(amount)
		end
	end
	if #parts == 0 and moneyUnits[#moneyUnits] then
		parts[1] = moneyUnits[#moneyUnits].format:format(0)
	end
	return table.concat(parts, ", ")
end

local function ParseGain(text)
	if not gainPatterns then
		CompileGains()
	end
	for _, entry in ipairs(gainPatterns) do
		local captures = { text:match(entry.pattern) }
		if captures[1] then
			local fields = {}
			for index, role in ipairs(entry.order) do
				fields[role] = captures[index]
			end
			local amount
			if entry.mode == "money" then
				amount = fields.money and ParseMoney(fields.money)
			else
				amount = fields.qty and tonumber(fields.qty) or 1
			end
			local valid = amount ~= nil
				and (fields.item == nil or fields.item:find("|H", 1, true))
				and (fields.qty == nil or tonumber(fields.qty))
			if valid then
				local key = { entry.family }
				for _, role in ipairs(KEY_ROLES) do
					if fields[role] then
						key[#key + 1] = role .. "=" .. Normalise(fields[role])
					end
				end
				return { key = table.concat(key, "\31"), mode = entry.mode, amount = amount, fields = fields, entry = entry }
			end
		end
	end
	return nil
end

local function FormatGain(gain, total)
	local entry = gain.entry
	local form = (total == 1 and entry.single) or entry.multi
	local args = {}
	for index, role in ipairs(form.roles) do
		if role == "qty" then
			args[index] = total
		elseif role == "money" then
			args[index] = FormatMoney(total)
		else
			args[index] = gain.fields[role]
		end
	end
	local ok, text = pcall(string.format, form.format, unpack(args, 1, #form.roles))
	return ok and text or nil
end

function Combo:GainLine(family, fields, total)
	if not gainPatterns then
		CompileGains()
	end
	for _, entry in ipairs(gainPatterns) do
		if entry.family == family then
			return FormatGain({ entry = entry, fields = fields }, total)
		end
	end
	return nil
end

local function RollShape(text)
	local rolls = ns.LootRolls
	if rolls and rolls.Shape then
		local ok, shape, _, player = pcall(rolls.Shape, rolls, text)
		if ok then
			return shape, player
		end
	end
	return nil
end

local State = {}
State.__index = State

function Combo:NewState()
	return setmetatable({ recent = {}, groups = {}, seen = 0 }, State)
end

function State:Reset()
	self.recent = {}
	self.groups = {}
	self.seen = 0
end

local function CloseExpired(self, now)
	local open = 0
	local oldest, oldestID
	for id, group in pairs(self.groups) do
		if now - group.last > GROUP_IDLE or now - group.opened > GROUP_MAX_AGE then
			self.groups[id] = nil
		else
			open = open + 1
			if not oldest or group.opened < oldest.opened then
				oldest, oldestID = group, id
			end
		end
	end
	if open > GROUP_MAX_OPEN and oldestID then
		self.groups[oldestID] = nil
	end
end

local function Sweep(self, now, window)
	self.seen = self.seen + 1
	if self.seen < SWEEP_EVERY then
		return
	end
	self.seen = 0
	for key, slot in pairs(self.recent) do
		if now - slot.time > window then
			self.recent[key] = nil
		end
	end
end

function State:Observe(text, chatTypeID, now)
	local kind, id, plain = Classify(text, chatTypeID)
	if not kind then
		return nil
	end

	if kind == "roll" or kind == "lootitem" then
		CloseExpired(self, now)
		local group
		if kind == "roll" then
			group = self.groups[id]
			if not group then
				local item = plain:match("|Hitem:(%d+)")
				group = { members = {}, item = item, opened = now, last = now }
				self.groups[id] = group
			end
		else
			for _, candidate in pairs(self.groups) do
				if candidate.item == id and not candidate.closed and (candidate.won or candidate.unknown)
					and (not group or candidate.last > group.last) then
					group = candidate
				end
			end
		end
		if group and not group.closed and #group.members < GROUP_MAX_LINES then
			group.last = now
			group.pending = nil
			local old, winner
			if kind == "lootitem" then
				group.closed = true
			else
				local body = plain:match("^|HlootHistory:[^|]*|h.-|h: (.*)$") or plain
				local header = body:match("^|c[^|]*|Hitem:[^|]*|h%[.-%]|h|r$") ~= nil
				local shape, player
				if not header then
					shape, player = RollShape(body)
					if shape == "won" then
						group.won = true
					elseif shape == "allpass" then
						group.closed = true
					elseif shape == nil then
						group.unknown = true
					end
				end
				if player and (shape == "choice" or shape == "roll") then
					group.pending = { player = player, shape = shape, raw = plain }
				end
				local replaced
				if player and shape == "roll" and group.choices then
					replaced = group.choices[player]
					group.choices[player] = nil
				elseif player and shape == "won" and group.rolls and group.rolls[player] then
					local roll = group.rolls[player]
					group.rolls[player] = nil
					replaced, winner = roll.ref, roll.raw
				end
				if replaced ~= nil then
					for index = #group.members, 1, -1 do
						if group.members[index] == replaced then
							table.remove(group.members, index)
							old = replaced
							break
						end
					end
					if old == nil then
						winner = nil
					end
				end
			end
			return "group", group, old, winner
		end
		if kind == "roll" then
			return nil
		end
		id = tostring(chatTypeID) .. "\31" .. Normalise(plain)
	end

	local window = Combo:GetWindow()
	Sweep(self, now, window)

	local gain = Combo:GainsEnabled() and ParseGain(plain)
	if gain then
		local key = "gain\31" .. tostring(chatTypeID) .. "\31" .. gain.key
		local slot = self.recent[key]
		if slot and now - slot.time <= window and slot.ref ~= nil then
			local total = gain.mode == "latest" and gain.amount or (slot.total + gain.amount)
			local text = FormatGain(gain, total)
			if text then
				slot.total, slot.time, slot.text = total, now, text
				return "sum", slot
			end
		end
		slot = { total = gain.amount, time = now }
		self.recent[key] = slot
		return "first", slot
	end

	if not Combo:RepeatsEnabled() then
		return nil
	end
	local slot = self.recent[id]
	if slot and now - slot.time <= window and slot.ref ~= nil then
		slot.count = slot.count + 1
		slot.time = now
		return "repeat", slot
	end
	slot = { count = 1, time = now }
	self.recent[id] = slot
	return "first", slot
end

function State:Keep(target, ref)
	if target.members then
		if ref ~= nil then
			target.members[#target.members + 1] = ref
			local pending = target.pending
			if pending and pending.shape == "choice" then
				target.choices = target.choices or {}
				target.choices[pending.player] = ref
			elseif pending then
				target.rolls = target.rolls or {}
				target.rolls[pending.player] = { ref = ref, raw = pending.raw }
			end
		end
		target.pending = nil
	else
		target.ref = ref
	end
end

local STEP = 0.8
local SIM_ITEM = "|cnIQ2:|Hitem:12753::::::::60:::::::::|h[Skin of Shadow]|h|r"
local SIM_CLOTH = "|cnIQ1:|Hitem:14047::::::::60:::::::::|h[Runecloth]|h|r"

function Combo:Simulate()
	local rolls = ns.LootRolls
	if not (rolls and rolls.SimLine and ns.Source and ns.Source.Inject) then
		ns.Print("loot rolls are not loaded, nothing simulated.")
		return
	end
	local ok, me, surname = pcall(UnitName, "player")
	if not ok or type(me) ~= "string" or issecretvalue(me) then
		me = "You"
	elseif type(surname) == "string" and not issecretvalue(surname) and surname ~= "" then
		me = me .. " " .. surname
	end
	local drop = 900000 + math.random(99999)
	local nextLineID = 0
	local function Say(name, message)
		nextLineID = nextLineID + 1
		return { "SAY", "|Hplayer:" .. name .. ":" .. (90000 + nextLineID) .. ":SAY|h[" .. name .. "]|h says: " .. message }
	end
	local function Roll(name, values)
		local text = rolls:SimLine(name, values, drop)
		return text and { "LOOT", text } or nil
	end
	local function Gain(chatType, family, fields, total)
		local text = Combo:GainLine(family, fields, total)
		return text and { chatType, text } or nil
	end
	local scene = {
		Say("Bully Bully", "WTS Runecloth, 2s each"),
		{ "LOOT", "|HlootHistory:" .. drop .. "|h[Loot]|h: " .. SIM_ITEM },
		Roll("LOOT_ROLL_NEED_SELF", { item = SIM_ITEM }),
		Roll("LOOT_ROLL_GREED", { name = "Gnorbert Sprocket", item = SIM_ITEM }),
		Say("Bully Bully", "WTS Runecloth, 2s each"),
		Roll("LOOT_ROLL_ROLLED_NEED", { roll = 87, item = SIM_ITEM, name = me }),
		Gain("LOOT", "lootSelf", { item = SIM_CLOTH }, 2),
		Gain("MONEY", "moneyShare", {}, 254),
		Roll("LOOT_ROLL_WON", { name = me, item = SIM_ITEM }),
		Gain("LOOT", "lootSelf", { item = SIM_CLOTH }, 2),
		Gain("COMBAT_FACTION_CHANGE", "repUp", { faction = "Argent Dawn" }, 25),
		Gain("MONEY", "moneyShare", {}, 312),
		Say("Bully Bully", "WTS Runecloth, 2s each"),
		Gain("COMBAT_FACTION_CHANGE", "repUp", { faction = "Argent Dawn" }, 25),
		Say("Bully Bully", "anyone up for strat?"),
		{ "LOOT", "You receive loot: " .. SIM_ITEM .. "." },
	}
	local ids = rolls:FrameIDs()
	local step = 0
	for i = 1, table.maxn(scene) do
		local line = scene[i]
		if line then
			step = step + 1
			C_Timer.After(step * STEP, function()
				local info = ChatTypeInfo and ChatTypeInfo[line[1]]
				local r, g, b = 1, 1, 1
				local chatTypeID
				if info then
					r, g, b, chatTypeID = info.r or r, info.g or g, info.b or b, info.id
				end
				for _, id in ipairs(ids) do
					ns.Source:Inject(id, line[2], r, g, b, chatTypeID)
				end
			end)
		end
	end
	ns.Print(("sim combo: %d lines, one every %.1f seconds."):format(step, STEP))
end
