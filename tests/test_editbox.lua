local PLAYER = "player:Molly Santana:42:RAID"

local function ChatInput(locked)
	local function Edge()
		return locked and Secret() or 100
	end
	DEFAULT_CHAT_FRAME.editBox = {
		GetNumPoints = function() return 1 end,
		GetRight = Edge,
		header = {GetRight = Edge},
	}
end

local function Modified(on)
	IsModifiedClick = function()
		return on
	end
end

Test("clicking a name while the game has locked the chat input is stopped with a note", function()
	Load()
	ChatInput(true)
	Modified(false)
	Is(Addon().EditBox:BlockLinkClick(PLAYER, "LeftButton"), true)
	Is(Addon().EditBox:BlockLinkClick("BNplayer:Kat:7:1:BN_WHISPER", "LeftButton"), true)
	Is(Addon().EditBox:BlockLinkClick("channel:CHANNEL:2", "LeftButton"), true)
	Eq(Printed(), {
		"BullyChat: the game has locked the chat input, so clicking a name or channel can't open it. Press Enter to type instead.",
		"BullyChat: the game has locked the chat input, so clicking a name or channel can't open it. Press Enter to type instead.",
		"BullyChat: the game has locked the chat input, so clicking a name or channel can't open it. Press Enter to type instead.",
	})
end)

Test("clicking a name opens the whisper as usual when the chat input is free", function()
	Load()
	ChatInput(false)
	Modified(false)
	Is(Addon().EditBox:BlockLinkClick(PLAYER, "LeftButton"), false)
	Eq(Printed(), {})
end)

Test("a locked chat input leaves right-clicks, shift-clicks and other links to Blizzard", function()
	Load()
	ChatInput(true)
	Modified(false)
	Is(Addon().EditBox:BlockLinkClick(PLAYER, "RightButton"), false)
	Is(Addon().EditBox:BlockLinkClick("item:2589::::::::60", "LeftButton"), false)
	Is(Addon().EditBox:BlockLinkClick(Secret(), "LeftButton"), false)
	Modified(true)
	Is(Addon().EditBox:BlockLinkClick(PLAYER, "LeftButton"), false)
	Eq(Printed(), {})
end)
