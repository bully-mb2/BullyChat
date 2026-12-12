local WHEN = 1795900000

local function Stamp(when)
	return "|cff9d9d9d" .. date("%H:%M", when) .. "|r "
end

local function Apply(text, when, won)
	return Addon().Transform:Apply(text, when, won)
end

Test("a line gets an HH:MM stamp from its own time", function()
	Load()
	Is(Apply("hello", WHEN), Stamp(WHEN) .. "hello")
end)

Test("a line without a time is stamped now", function()
	Load()
	Is(Apply("hello"), "|cff9d9d9d" .. date("%H:%M") .. "|r hello")
end)

Test("with timestamps off a line is left as it is", function()
	Load({settings = {timestamps = false}})
	Is(Apply("hello", WHEN), "hello")
end)

Test("Blizzard's own timestamp is replaced by BullyChat's", function()
	Load()
	CVar("showTimestamps", "%H:%M:%S ")
	Is(Apply("12:34:56 hello", WHEN), Stamp(WHEN) .. "hello")
end)

Test("a 12-hour Blizzard timestamp with AM or PM is replaced too", function()
	Load()
	CVar("showTimestamps", "[%I:%M %p] ")
	Is(Apply("[07:31 PM] hello", WHEN), Stamp(WHEN) .. "hello")
end)

Test("a Blizzard timestamp format with an unknown code leaves lines alone", function()
	Load()
	CVar("showTimestamps", "%Q ")
	Is(Apply("x hello", WHEN), Stamp(WHEN) .. "x hello")
end)

Test("Blizzard's timestamp stays while BullyChat's is off", function()
	Load({settings = {timestamps = false}})
	CVar("showTimestamps", "%H:%M ")
	Is(Apply("12:34 hello", WHEN), "12:34 hello")
end)

Test("StripNativeStamp removes Blizzard's timestamp whatever BullyChat's setting", function()
	Load({settings = {timestamps = false}})
	CVar("showTimestamps", "%H:%M ")
	Is(Addon().Transform:StripNativeStamp("12:34 hello"), "hello")
	CVar("showTimestamps", "none")
	Is(Addon().Transform:StripNativeStamp("12:34 hello"), "12:34 hello")
end)

Test("a secret line is passed through untouched", function()
	Load()
	local secret = Secret()
	Is(Apply(secret, WHEN), secret)
end)

Test("a secret line is stamped once the probe found concatenation allowed", function()
	Load()
	Addon().stats.secretConcat = true
	local secret = Secret()
	local result = Apply(secret, WHEN)
	Is(IsSecret(result), true)
	Is(result ~= secret, true, "the secret line was not stamped")
end)

Test("a secret line keeps Blizzard's timestamp and gets no second one", function()
	Load()
	Addon().stats.secretConcat = true
	CVar("showTimestamps", "%H:%M ")
	local secret = Secret()
	Is(Apply(secret, WHEN), secret)
end)

Test("empty and missing lines pass through", function()
	Load()
	Is(Apply("", WHEN), "")
	Is(Apply(nil, WHEN), nil)
end)

Test("one line gets the short channel name, a web link and the stamp", function()
	Load()
	local link = Addon().Links:Wrap("foo.com")
	Is(Apply("|Hchannel:channel:4|h[4. Trade - City]|h [Bob]: see foo.com", WHEN),
		Stamp(WHEN) .. "|Hchannel:channel:4|h[4. Trade]|h [Bob]: see " .. link)
end)

Test("short channel names and web links can each be turned off", function()
	Load({settings = {shortChannels = false, links = false}})
	Is(Apply("|Hchannel:channel:4|h[4. Trade - City]|h [Bob]: see foo.com", WHEN),
		Stamp(WHEN) .. "|Hchannel:channel:4|h[4. Trade - City]|h [Bob]: see foo.com")
end)

Test("channel names and links leave secret text alone", function()
	Load()
	local secret = Secret()
	Is(Addon().ChannelNames:Shorten(secret), secret)
	Is(Addon().Links:Linkify(secret), secret)
end)

Test("only BullyChat's own URL links are claimed", function()
	Load()
	local links = Addon().Links
	Is(links:IsOwnLink("bullychat:url:https://x.org"), true)
	Is(links:IsOwnLink("item:19019"), false)
	Is(links:IsOwnLink(Secret()), false)
	Is(links:IsOwnLink(nil), false)
	Is(links:HandleClick("item:19019"), false)
end)

Test("clicking a web link opens the copy dialog with the address", function()
	Load()
	Is(Addon().Links:HandleClick("bullychat:url:https://x.org/a?b=c"), true)
	local dialog = FrameNamed("BullyChatURLDialog")
	Is(dialog.url, "https://x.org/a?b=c")
	Is(dialog:IsShown(), true)
	Eq(Inserted(), {})
end)

Test("shift-clicking a web link puts the address in the chat input", function()
	Load()
	IsShiftKeyDown = function()
		return true
	end
	Is(Addon().Links:HandleClick("bullychat:url:https://x.org"), true)
	Eq(Inserted(), {"https://x.org"})
	Is(FrameNamed("BullyChatURLDialog"), nil)
end)

Test("shift-clicking a web link with no chat input open shows the copy dialog and leaves the chat closed", function()
	Load()
	IsShiftKeyDown = function()
		return true
	end
	ChatFrameUtil.InsertLink = function()
		return false
	end
	ChatFrameUtil.OpenChat = function()
		error("BullyChat opened the chat")
	end
	Is(Addon().Links:HandleClick("bullychat:url:https://x.org"), true)
	Is(FrameNamed("BullyChatURLDialog").url, "https://x.org")
end)
