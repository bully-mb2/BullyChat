local NOTES = "Multi-window chat that mirrors Blizzard's chat frames with the native look."

local function Contains(list, wanted)
	for _, item in ipairs(list) do
		if (item == wanted) then
			return true
		end
	end

	return false
end

Test("the settings page sits under the shared Bully category", function()
	Load()
	local bully = CategoryNamed("Bully")
	local page = CategoryNamed("BullyChat")
	Is(page.parent, bully)
	Is(BullySettingsCategory, bully)
	Is(Contains(Settings.registered, bully), true, "Bully is not registered")
	Is(Contains(Settings.registered, page), true, "BullyChat's page is not registered")
end)

Test("a Bully category another addon registered is reused", function()
	Boot()
	BullySettingsCategory = Settings.RegisterVerticalLayoutCategory("Bully")
	local bully = BullySettingsCategory
	Fire("ADDON_LOADED", "BullyChat")
	Is(CategoryNamed("BullyChat").parent, bully)
	local count = 0
	for _, category in ipairs(Settings.categories) do
		if (category.name == "Bully") then
			count = count + 1
		end
	end

	Is(count, 1)
end)

Test("the Bully page has an Open button that opens BullyChat's page", function()
	Load()
	local bully = CategoryNamed("Bully")
	local open
	for _, entry in ipairs(Settings.initializers) do
		if (entry.category == bully and entry.initializer.label == "BullyChat") then
			open = entry.initializer
		end
	end

	Is(open.buttonText, "Open")
	Is(open.tooltip, NOTES)
	open.onClick()
	Eq(Settings.opened, {CategoryNamed("BullyChat").id})
end)

Test("no settings button adds search tags", function()
	Load()
	local buttons = Buttons()
	Is(#buttons > 0, true, "no buttons registered")
	for _, button in ipairs(buttons) do
		Is(button.addSearchTags, false, tostring(button.label) .. " passes search tags")
	end
end)

Test("every setting has its own variable name starting with BULLYCHAT_", function()
	Load()
	local seen = {}
	for _, setting in ipairs(Settings.settings) do
		Is(setting.variable:sub(1, 10), "BULLYCHAT_", setting.variable)
		Is(seen[setting.variable], nil, setting.variable .. " is registered twice")
		seen[setting.variable] = true
	end
end)

Test("the switches default on, except Hide pass lines and Lock all windows", function()
	Load()
	local config = Addon().config
	for _, key in ipairs({"enabled", "timestamps", "shortChannels", "links", "hoverTips", "lootRollIcons", "comboLines", "comboGains", "lootGroups", "animations", "tabBadges", "typingBorder"}) do
		Is(config[key], true, key)
	end

	Is(config.lootHidePasses, false)
	Is(config.lockWindows, false)
	Is(config.historyLines, 500)
	Is(config.comboWindow, 30)
end)

Test("a saved switch keeps its value", function()
	Load({settings = {timestamps = false, lootHidePasses = true}})
	Is(Addon().config.timestamps, false)
	Is(Addon().config.lootHidePasses, true)
	Is(SettingFor("timestamps"):GetValue(), false)
end)

Test("the old tabStyle setting is dropped", function()
	Load({settings = {tabStyle = 1}})
	Is(BullyChatDB.settings.tabStyle, nil)
end)

Test("the removed chat type and Enter routing settings are dropped", function()
	Load({settings = {tabChatType = true, imEnterRouting = false}})
	Is(BullyChatDB.settings.tabChatType, nil)
	Is(BullyChatDB.settings.imEnterRouting, nil)
end)

Test("turning Enable BullyChat off or on says it applies after a reload", function()
	Load()
	Clear()
	SettingFor("enabled"):SetValue(false)
	SettingFor("enabled"):SetValue(true)
	Eq(Printed(), {"BullyChat: will be off after /reload, Blizzard's chat comes back.", "BullyChat: will be on after /reload."})
end)

Test("a switch that applies at once prints nothing", function()
	Load()
	Clear()
	SettingFor("timestamps"):SetValue(false)
	Is(Addon().config.timestamps, false)
	Eq(Printed(), {})
end)

Test("the profile dropdown switches the profile", function()
	Load()
	local profile = SettingFor("BULLYCHAT_PROFILE")
	Is(profile:GetValue(), "account")
	profile:SetValue("character")
	Is(BullyChatCharDB.profile, "character")
	Is(profile:GetValue(), "character")
end)

Test("the history slider runs from 0 to 10000 lines", function()
	Load()
	for _, control in ipairs(Settings.controls) do
		if (control.setting.key == "historyLines") then
			Eq({control.kind, control.extra.low, control.extra.high}, {"slider", 0, 10000})
			return
		end
	end

	error("no history slider")
end)

Test("the addon compartment opens the settings page, but not in combat", function()
	Load()
	BullyChat_OnAddonCompartmentClick()
	Eq(Settings.opened, {CategoryNamed("BullyChat").id})
	Combat(true)
	Clear()
	BullyChat_OnAddonCompartmentClick()
	Slash("config")
	Eq(Settings.opened, {CategoryNamed("BullyChat").id})
	Eq(Printed(), {"BullyChat: the settings page cannot be opened in combat.", "BullyChat: the settings page cannot be opened in combat."})
end)

Test("without the Settings API BullyChat still loads", function()
	WithoutSettings()
	Load()
	Is(Addon().config.enabled, true)
	Clear()
	Slash("options")
	Eq(Printed(), {"BullyChat: the settings page is not available."})
end)
