local ITEM = "|cffffffff|Hitem:2589::::::::60:::::::::|h[Linen Cloth]|h|r"
local DROP = "|HlootHistory:9|h[Loot]|h: "
local DIVIDER = "|cff808080--- chat history restored, new session below ---|r"

local function Saved(id)
	local texts = {}
	for i, entry in ipairs(BullyChatHistoryDB.windows[id] or {}) do
		texts[i] = entry[1]
	end

	return texts
end

local function Restored(id)
	local lines = {}
	Addon().History:Restore(id, function(text, r, g, b, chatTypeID, when, count, won)
		table.insert(lines, {text = text, when = when, count = count, won = won})
	end)
	return lines
end

local function Texts(lines)
	local texts = {}
	for i, line in ipairs(lines) do
		texts[i] = line.text
	end

	return texts
end

Test("every native chat frame but the combat log is hooked", function()
	Load()
	Mirror()
	Eq(Addon().Source:GetHookedIDs(), {1, 3, 4, 5, 6, 7, 8, 9, 10})
	Is(Addon().Source:IsHidden(), true)
end)

Test("in combat the native chat is hidden once combat ends", function()
	Load()
	Combat(true)
	Mirror()
	Eq({Addon().Source:IsHidden()}, {false, true})
	Combat(false)
	Fire("PLAYER_REGEN_ENABLED")
	Eq({Addon().Source:IsHidden()}, {true, false})
end)

Test("hooking the native chat hides nothing until it is asked to, in combat or not", function()
	Load()
	Combat(true)
	Addon().Source:Init()
	Eq({Addon().Source:IsHidden()}, {false, false})
	Combat(false)
	Addon().Source:HideNative()
	Eq({Addon().Source:IsHidden()}, {true, false})
end)

Test("an error in a sink is reported and the line still reaches history", function()
	Load()
	Mirror()
	local reported = {}
	geterrorhandler = function()
		return function(message)
			table.insert(reported, tostring(message))
		end
	end
	Addon().Source:RegisterSink(1, function() error("boom") end)
	Say(1, "hello")
	Eq(Saved(1), {"hello"})
	Is(#reported, 1)
	Has(reported, "boom")
end)

Test("a live line is saved with its colour, chat type and time", function()
	Load()
	Mirror()
	Say(1, "hello")
	local entry = BullyChatHistoryDB.windows[1][1]
	Eq({entry[1], entry[2], entry[3], entry[4], entry[5], entry[6]}, {"hello", 1, 1, 1, 2, time()})
	Is(Addon().stats.mirrored, 1)
end)

Test("each window saves its own lines", function()
	Load()
	Mirror()
	Say(1, "say line")
	Say(3, "guild line", "GUILD")
	Eq(Saved(1), {"say line"})
	Eq(Saved(3), {"guild line"})
end)

Test("the combat log is never saved", function()
	Load()
	Mirror()
	Say(2, "Your Holy Strike hits Defias Thug for 87.")
	Is(BullyChatHistoryDB.windows[2], nil)
end)

Test("a secret line is not saved, and the probe finds out whether it can be stamped", function()
	Load()
	Mirror()
	ChatFrame1:AddMessage(Secret(), 1, 1, 1, 2)
	Is(BullyChatHistoryDB.windows[1], nil)
	Is(Addon().stats.secretLines, 1)
	Is(Addon().stats.secretConcat, true)
end)

Test("Blizzard's own timestamp is not saved", function()
	Load()
	CVar("showTimestamps", "%H:%M ")
	Mirror()
	Say(1, "12:00 hello")
	Eq(Saved(1), {"hello"})
end)

Test("a repeated line is saved once with how often it was said", function()
	Load()
	Mirror()
	Say(1, "hi")
	Say(1, "other")
	Say(1, "hi")
	Say(1, "hi")
	Eq(Saved(1), {"other", "hi"})
	Is(BullyChatHistoryDB.windows[1][2][7], 3)
end)

Test("a loot roll is saved as one block, ending with the winner's roll line marked as won", function()
	Player("Gnorbert Sprocket", "WARRIOR")
	Load()
	Mirror()
	Say(1, DROP .. ITEM, "LOOT")
	Say(1, DROP .. "Gnorbert Sprocket has selected Need for: " .. ITEM, "LOOT")
	Say(1, "unrelated")
	Say(1, DROP .. "Need Roll - 87 for " .. ITEM .. " by Gnorbert Sprocket", "LOOT")
	Say(1, DROP .. "Gnorbert Sprocket won: " .. ITEM, "LOOT")
	Eq(Saved(1), {"unrelated", DROP .. ITEM, DROP .. "Need Roll - 87 for " .. ITEM .. " by Gnorbert Sprocket"})
	Is(BullyChatHistoryDB.windows[1][3][8], true)
end)

Test("lines of the last session come back with a divider, this session's do not", function()
	Load(nil, nil, {windows = {[1] = {{"old line", 1, 1, 1, 2, 1000, 2}}}})
	Mirror()
	Say(1, "new line")
	local lines = Restored(1)
	Eq(Texts(lines), {"old line", DIVIDER})
	Is(lines[1].when, 1000)
	Is(lines[1].count, 2)
	Eq(Saved(1), {"old line", "new line"})
end)

Test("Battle.net name tokens are replaced on restore", function()
	Load(nil, nil, {windows = {[1] = {{"|Kq12|k says hi", 1, 1, 1, 2, 1000}}}})
	Mirror()
	Eq(Texts(Restored(1)), {"??? says hi", DIVIDER})
end)

Test("a window with nothing saved restores nothing", function()
	Load()
	Mirror()
	Eq(Restored(1), {})
end)

Test("saved lists are cut to the limit at login, oldest first", function()
	local list = {}
	for i = 1, 5 do
		list[i] = {"line " .. i, 1, 1, 1, 2, 1000 + i}
	end

	Load({settings = {historyLines = 2}}, nil, {windows = {[1] = list}})
	Mirror()
	Eq(Saved(1), {"line 4", "line 5"})
end)

Test("saved data for windows that cannot exist is dropped", function()
	Load(nil, nil, {windows = {[1] = {{"kept", 1, 1, 1, 2, 1000}}, [11] = {{"whisper", 1, 1, 1, 7, 1000}}, x = {}}})
	Mirror()
	Eq(Saved(1), {"kept"})
	Is(BullyChatHistoryDB.windows[11], nil)
	Is(BullyChatHistoryDB.windows.x, nil)
end)

Test("with 0 lines kept nothing is saved and logout empties the history", function()
	Load({settings = {historyLines = 0}}, nil, {windows = {[1] = {{"old", 1, 1, 1, 2, 1000}}}})
	Mirror()
	Say(1, "hello")
	Fire("PLAYER_LOGOUT")
	Eq(BullyChatHistoryDB.windows, {})
end)

Test("the Clear button on the settings page forgets every saved line", function()
	Load(nil, nil, {windows = {[1] = {{"old", 1, 1, 1, 2, 1000}}}})
	Mirror()
	for _, button in ipairs(Buttons()) do
		if (button.label == "Saved chat history") then
			Clear()
			button.onClick()
		end
	end

	Eq(BullyChatHistoryDB.windows, {})
	Eq(Printed(), {"BullyChat: saved chat history cleared."})
	Eq(Restored(1), {})
end)
