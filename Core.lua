local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local PREFIX = "|cff33ccffBullyChat:|r "

local PROFILE_ACCOUNT, PROFILE_CHARACTER = "account", "character"

local CHARACTER_KEYS = {
	windows = true, tabWindow = true, selected = true, activeWindow = true, tabIcons = true,
	debug = true, debugLog = true, profile = true, settings = true,
}

local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in pairs(value) do
		copy[key] = Copy(item)
	end
	return copy
end

local Profile = {}
ns.Profile = Profile
Profile.ACCOUNT, Profile.CHARACTER = PROFILE_ACCOUNT, PROFILE_CHARACTER

local PROFILE_NAMES = {
	[PROFILE_ACCOUNT] = "the account-wide settings",
	[PROFILE_CHARACTER] = "this character's own settings",
}

local activeProfile

function Profile:Load()
	if type(BullyChatCharDB) ~= "table" then
		BullyChatCharDB = {}
	end
	if type(BullyChatDB) ~= "table" then
		BullyChatDB = {}
	end
	local char, account = BullyChatCharDB, BullyChatDB

	if type(char.settings) ~= "table" then
		local settings = {}
		for key, value in pairs(char) do
			if not CHARACTER_KEYS[key] then
				settings[key] = value
			end
		end
		for key in pairs(settings) do
			char[key] = nil
		end
		char.settings = settings
	end
	if type(account.settings) ~= "table" then
		account.settings = Copy(char.settings)
	end
	if char.profile ~= PROFILE_CHARACTER then
		char.profile = PROFILE_ACCOUNT
	end

	activeProfile = char.profile
	ns.db = char
	ns.config = activeProfile == PROFILE_CHARACTER and char.settings or account.settings
end

function Profile:Get()
	return BullyChatCharDB and BullyChatCharDB.profile or PROFILE_ACCOUNT
end

function Profile:GetActive()
	return activeProfile
end

function Profile:Set(profile)
	local char = BullyChatCharDB
	if type(char) ~= "table" or type(BullyChatDB) ~= "table" then
		return
	end
	if profile ~= PROFILE_CHARACTER then
		profile = PROFILE_ACCOUNT
	end
	if char.profile == profile then
		return
	end
	char.profile = profile
	if profile == PROFILE_CHARACTER and char.settings ~= ns.config and next(char.settings) == nil then
		char.settings = Copy(BullyChatDB.settings)
	end
	if profile == activeProfile then
		ns.Print("stays on " .. PROFILE_NAMES[profile] .. ".")
	else
		ns.Print("switches to " .. PROFILE_NAMES[profile] .. " after /reload. Until then changes go to "
			.. PROFILE_NAMES[activeProfile] .. ".")
	end
end

function Profile:CopyToAccount()
	if activeProfile ~= PROFILE_CHARACTER or type(BullyChatDB) ~= "table" then
		ns.Print("this character uses the account-wide settings already, there is nothing to copy.")
		return
	end
	BullyChatDB.settings = Copy(ns.config)
	ns.Print("the account-wide settings are now a copy of this character's. Characters on account-wide settings get them at their next login or /reload.")
end

local function ProfileCommand(arg)
	if arg == "account" or arg == "character" then
		Profile:Set(arg)
	elseif arg == "copy" then
		Profile:CopyToAccount()
	else
		ns.Print("this character uses " .. PROFILE_NAMES[activeProfile] .. ".")
		if Profile:Get() ~= activeProfile then
			ns.Print("after /reload: " .. PROFILE_NAMES[Profile:Get()] .. ".")
		end
		ns.Print("usage: /bullychat profile [account|character|copy]. copy makes the account-wide settings a copy of this character's own.")
	end
end

ns.stats = {
	mirrored = 0,
	secretLines = 0,
	secretConcat = nil,
	secretConcatError = nil,
}

function ns.Print(...)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = tostring((select(i, ...)))
	end
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. table.concat(parts, " "))
end

local function Start()
	if C_AddOns.IsAddOnLoaded("Prat-3.0") then
		ns.Print("Prat-3.0 is loaded. It rewrites the native chat output BullyChat mirrors, disable it.")
	end

	ns.Source:Init()
	ns.Transform:Init()
	ns.History:Init()
	local built, err = pcall(ns.Layout.Init, ns.Layout)
	if built then
		ns.Source:HideNative()
		ns.EditBox:Init()
	else
		geterrorhandler()(err)
		ns.Print("could not build its windows, so Blizzard's chat stays as it is. Type /reload to try again.")
	end
	ns.Debug:Init()
end

local function Status()
	local print = ns.Print
	local hidden, pending = ns.Source:IsHidden()
	local hiddenText = hidden and "hidden" or (pending and "deferred by combat" or "not hidden")
	local ids = ns.Source:GetHookedIDs()
	local stats = ns.stats

	print("enabled:", ns.config.enabled and "yes" or "no")
	print("settings:", PROFILE_NAMES[activeProfile])
	print("hooked chat frame ids:", #ids > 0 and table.concat(ids, ",") or "none")
	print("native UI:", hiddenText)
	local windows = ns.Layout and ns.Layout.GetWindows and ns.Layout:GetWindows()
	print("windows:", windows and #windows or 0)
	print("mirrored lines:", stats.mirrored, "secret lines:", stats.secretLines)
	if stats.secretConcat == nil then
		print("secret concat probe: not run yet")
	else
		print("secret concat probe:", stats.secretConcat and "allowed" or "blocked")
		if stats.secretConcatError and not issecretvalue(stats.secretConcatError) then
			print("secret concat error:", stats.secretConcatError)
		end
	end
	print("chatStyle CVar:", tostring(GetCVar("chatStyle")))
	local fmt = ChatFrameUtil and ChatFrameUtil.GetTimestampFormat and ChatFrameUtil.GetTimestampFormat()
	print("showTimestamps:", fmt and tostring(fmt) or "none")
end

local function NotLoaded(file)
	return file .. " is not loaded. Quit and restart the game, /reload does not pick up new files."
end

local SIMS = {
	{ "loot", "LootRolls", "Simulate", "LootRolls.lua", "three rounds of group loot with roll icons" },
	{ "combo", "Combo", "Simulate", "Combo.lua", "repeated lines, a loot roll group and added up gains" },
	{ "motion", "Motion", "Simulate", "Motion.lua", "gliding lines, a burst and the merge highlight" },
	{ "badge", "Motion", "SimulateBadge", "Motion.lua", "whispers into every tab that is not selected, the unread count from 1 to +" },
}

local function RunSim(name)
	for _, sim in ipairs(SIMS) do
		if sim[1] == name then
			local module = ns[sim[2]]
			if module and type(module[sim[3]]) == "function" then
				module[sim[3]](module)
			else
				ns.Print(NotLoaded(sim[4]))
			end
			return
		end
	end
	local names = {}
	for _, sim in ipairs(SIMS) do
		names[#names + 1] = sim[1]
	end
	ns.Print("usage: /bullychat sim <" .. table.concat(names, " | ") .. ">")
	for _, sim in ipairs(SIMS) do
		print("  " .. sim[1] .. ": " .. sim[5])
	end
end

SLASH_BULLYCHAT1 = "/bullychat"
SLASH_BULLYCHAT2 = "/bchat"
SlashCmdList["BULLYCHAT"] = function(msg)
	local arg = strlower(strtrim(msg or ""))
	if arg == "on" then
		ns.config.enabled = true
		ns.Print("enabled. Type /reload to apply.")
	elseif arg == "off" then
		ns.config.enabled = false
		ns.Print("disabled. Type /reload to apply.")
	elseif arg == "" or arg == "status" then
		Status()
	elseif arg == "selftest" then
		ns.ChannelNames:SelfTest()
		if ns.Links and ns.Links.SelfTest then
			ns.Links:SelfTest()
		end
	elseif arg == "loot" then
		if ns.LootRolls then
			ns.LootRolls:Report()
		else
			ns.Print(NotLoaded("LootRolls.lua"))
		end
	elseif arg == "sim" or arg:match("^sim%s") then
		RunSim(strtrim(arg:sub(4)))
	elseif arg == "profile" or arg:match("^profile%s") then
		ProfileCommand(strtrim(arg:sub(8)))
	elseif arg == "config" or arg == "options" then
		ns.Options:Open()
	elseif arg == "lock" or arg == "unlock" then
		ns.Window:SetAllLocked(arg == "lock")
	elseif arg == "debug" or arg == "debug clear" then
		ns.Debug:Toggle(arg == "debug clear" and "clear" or nil)
	else
		ns.Print("usage: /bullychat [on|off|status|selftest|loot|sim <name>|config|profile|lock|unlock]")
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= addonName then
			return
		end
		Profile:Load()
		if ns.config.enabled == nil then
			ns.config.enabled = true
		end
		ns.Options:Init()
		self:UnregisterEvent("ADDON_LOADED")
	elseif event == "PLAYER_LOGIN" then
		self:UnregisterEvent("PLAYER_LOGIN")
		if ns.config.enabled then
			Start()
		else
			ns.Print("is off. Type /bullychat on, then /reload, to turn it on.")
		end
	end
end)
