local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local History = {}
ns.History = History

History.MIN, History.MAX, History.DEFAULT = 0, 10000, 500

local SLACK = 200

local store
local previous = {}
local combos = {}

local function MaxChatWindows()
	local constants = Constants and Constants.ChatFrameConstants
	return (constants and constants.MaxChatWindows) or 10
end

function History:GetLimit()
	local value = ns.config and ns.config.historyLines
	if type(value) ~= "number" then
		return self.DEFAULT
	end
	return math.max(self.MIN, math.min(self.MAX, math.floor(value)))
end

local function Trim(id, limit)
	local list = store and store.windows[id]
	if not list then
		return
	end
	local excess = #list - limit
	if excess <= 0 then
		return
	end
	local count = #list
	local keep = count - excess
	for i = 1, keep do
		list[i] = list[i + excess]
	end
	for i = count, keep + 1, -1 do
		list[i] = nil
	end
	if previous[id] then
		previous[id] = math.max(0, previous[id] - excess)
	end
end

local function RemoveEntries(id, set, count)
	local list = store and store.windows[id]
	if not list or count <= 0 then
		return
	end
	local first
	local found = 0
	for i = #list, 1, -1 do
		if set[list[i]] then
			first = i
			found = found + 1
			if found == count then
				break
			end
		end
	end
	if not first then
		return
	end
	local boundary = previous[id]
	local write = first
	local total = #list
	for read = first, total do
		local entry = list[read]
		if set[entry] then
			if boundary and read <= boundary then
				previous[id] = previous[id] - 1
			end
		else
			list[write] = entry
			write = write + 1
		end
	end
	for i = total, write, -1 do
		list[i] = nil
	end
end

local function Record(id, text, r, g, b, chatTypeID)
	if not store or type(id) ~= "number" or id > MaxChatWindows() then
		return
	end
	if issecretvalue(text) or type(text) ~= "string" or text == "" then
		return
	end
	local limit = History:GetLimit()
	if limit <= 0 then
		return
	end
	local list = store.windows[id]
	if not list then
		list = {}
		store.windows[id] = list
	end
	if issecretvalue(chatTypeID) then
		chatTypeID = nil
	end
	if ns.Transform and ns.Transform.StripNativeStamp then
		text = ns.Transform:StripNativeStamp(text)
	end
	local now = time()
	local entry = { text, r, g, b, chatTypeID, now }

	local combo = combos[id]
	if not combo and ns.Combo then
		combo = ns.Combo:NewState()
		combos[id] = combo
	end
	local kind, target, old, winner
	if combo then
		kind, target, old, winner = combo:Observe(text, chatTypeID, now)
	end
	if winner then
		entry[1] = winner
		entry[8] = true
	end
	if kind == "sum" then
		RemoveEntries(id, { [target.ref] = true }, 1)
		entry[1] = target.text
	elseif kind == "repeat" then
		RemoveEntries(id, { [target.ref] = true }, 1)
		entry[7] = target.count
	elseif kind == "group" and (#target.members > 0 or old ~= nil) then
		local set, count = {}, #target.members
		for _, member in ipairs(target.members) do
			set[member] = true
		end
		if old ~= nil then
			set[old] = true
			count = count + 1
		end
		RemoveEntries(id, set, count)
		for _, member in ipairs(target.members) do
			list[#list + 1] = member
		end
	end
	list[#list + 1] = entry
	if kind then
		combo:Keep(target, entry)
	end
	if #list > limit + SLACK then
		Trim(id, limit)
	end
end

function History:Restore(id, add)
	local list = store and store.windows[id]
	local count = math.min(previous[id] or 0, list and #list or 0)
	if count == 0 then
		return
	end
	local first = math.max(1, count - self:GetLimit() + 1)
	if first > count then
		return
	end
	for i = first, count do
		local entry = list[i]
		local text = entry[1]
		if type(text) == "string" then
			text = text:gsub("|K.-|k", "???")
			add(text, entry[2], entry[3], entry[4], entry[5], entry[6], entry[7], entry[8] == true)
		end
	end
	local info = ChatTypeInfo and ChatTypeInfo.SYSTEM
	add("|cff808080--- chat history restored, new session below ---|r", info and info.r or 1, info and info.g or 1,
		info and info.b or 0, info and info.id, nil)
end

function History:Clear()
	if store then
		store.windows = {}
	end
	previous = {}
	combos = {}
	ns.Print("saved chat history cleared.")
end

function History:Init()
	if self.initialised then
		return
	end
	self.initialised = true

	if type(BullyChatHistoryDB) ~= "table" then
		BullyChatHistoryDB = {}
	end
	store = BullyChatHistoryDB
	store.version = 1
	if type(store.windows) ~= "table" then
		store.windows = {}
	end
	local limit = self:GetLimit()
	for id, list in pairs(store.windows) do
		if type(id) ~= "number" or type(list) ~= "table" or id > MaxChatWindows() then
			store.windows[id] = nil
		else
			Trim(id, limit)
			previous[id] = #list
		end
	end

	if ns.Source and ns.Source.RegisterCallback then
		ns.Source:RegisterCallback("Line", Record)
	end

	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_LOGOUT")
	events:SetScript("OnEvent", function()
		local current = History:GetLimit()
		if current <= 0 then
			store.windows = {}
			return
		end
		for id in pairs(store.windows) do
			Trim(id, current)
		end
	end)
end
