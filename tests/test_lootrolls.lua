local ITEM = "|cffffffff|Hitem:2589::::::::60:::::::::|h[Linen Cloth]|h|r"
local NEED = "|A:lootroll-icon-need:0:0|a"
local GREED = "|A:lootroll-icon-greed:0:0|a"
local PASS = "|A:lootroll-icon-pass:0:0|a"
local WON = "|A:lootroll-icon-checkmark:0:0|a"
local WARRIOR = "|cffc69b6d"
local PALADIN = "|cfff48cba"
local DIM = "|cff808080"

local function Rewrite(text, won)
	return Addon().LootRolls:Rewrite(text, won)
end

local function Setup(settings)
	Load(settings and {settings = settings} or nil)
	Player("Gnorbert Sprocket", "WARRIOR")
end

Test("a need choice becomes icon, player in class color, item", function()
	Setup()
	Is(Rewrite("Gnorbert Sprocket has selected Need for: " .. ITEM), NEED .. " " .. WARRIOR .. "Gnorbert Sprocket|r " .. ITEM)
end)

Test("a roll line shows the rolled number", function()
	Setup()
	Is(Rewrite("Greed Roll - 87 for " .. ITEM .. " by Gnorbert Sprocket"), GREED .. " |cffffffff87|r " .. WARRIOR .. "Gnorbert Sprocket|r " .. ITEM)
end)

Test("a pass line shows the player in grey", function()
	Setup()
	Is(Rewrite("Gnorbert Sprocket passed on: " .. ITEM), PASS .. " " .. DIM .. "Gnorbert Sprocket|r " .. ITEM)
	Is(Rewrite("Gnorbert Sprocket automatically passed on: " .. ITEM .. " because he cannot loot that item."), PASS .. " " .. DIM .. "Gnorbert Sprocket|r " .. ITEM)
end)

Test("your own choice is written with your whole Forever name", function()
	Setup()
	Is(Rewrite("You have selected Need for: " .. ITEM), NEED .. " " .. PALADIN .. "Bully Bully|r " .. ITEM)
end)

Test("the won line shows the check", function()
	Setup()
	Is(Rewrite("Gnorbert Sprocket won: " .. ITEM), WON .. " " .. WARRIOR .. "Gnorbert Sprocket|r " .. ITEM)
	Is(Rewrite("You won: " .. ITEM), WON .. " " .. PALADIN .. "Bully Bully|r " .. ITEM)
end)

Test("everyone passing is shown dimmed", function()
	Setup()
	Is(Rewrite("Everyone passed on: " .. ITEM), PASS .. " " .. DIM .. "Everyone passed on: " .. ITEM .. "|r")
end)

Test("Forever's loot history link moves onto the icon", function()
	Setup()
	Is(Rewrite("|HlootHistory:42|h[Loot]|h: Gnorbert Sprocket won: " .. ITEM), "|HlootHistory:42|h" .. WON .. "|h " .. WARRIOR .. "Gnorbert Sprocket|r " .. ITEM)
end)

Test("the winner's roll line that the won line folded into gets the check in front", function()
	Setup()
	Is(Rewrite("Need Roll - 87 for " .. ITEM .. " by Gnorbert Sprocket", true), WON .. " " .. NEED .. " |cffffffff87|r " .. WARRIOR .. "Gnorbert Sprocket|r " .. ITEM)
end)

Test("Hide pass lines hides choices to pass, but not everyone passing", function()
	Setup({lootHidePasses = true})
	Is(Rewrite("Gnorbert Sprocket passed on: " .. ITEM), false)
	Is(Addon().Transform:Apply("Gnorbert Sprocket passed on: " .. ITEM, 1), nil)
	Is(type(Rewrite("Everyone passed on: " .. ITEM)), "string")
end)

Test("without the atlases the old group loot textures are used", function()
	NoAtlases()
	Setup()
	Is(Rewrite("Gnorbert Sprocket has selected Need for: " .. ITEM), "|TInterface\\Buttons\\UI-GroupLoot-Dice-Up:0|t " .. WARRIOR .. "Gnorbert Sprocket|r " .. ITEM)
end)

Test("a line that is not a roll line is left alone", function()
	Setup()
	Is(Rewrite("hello"), nil)
	Is(Rewrite("Gnorbert Sprocket has selected Need for: Linen Cloth"), nil)
	Is(Rewrite("You receive loot: " .. ITEM .. "."), nil)
end)

Test("the client's own roll strings are read, in any language", function()
	Setup()
	LOOT_ROLL_NEED = "%s choisit Besoin pour : %s"
	Is(Rewrite("Gnorbert Sprocket choisit Besoin pour : " .. ITEM), NEED .. " " .. WARRIOR .. "Gnorbert Sprocket|r " .. ITEM)
end)

Test("a client roll string led by the loot history link is read without it", function()
	Setup()
	LOOT_ROLL_NEED = "|HlootHistory:%d|h[%s]|h: %s has selected Need for: %s"
	Is(Rewrite("|HlootHistory:7|h[Loot]|h: Gnorbert Sprocket has selected Need for: " .. ITEM), "|HlootHistory:7|h" .. NEED .. "|h " .. WARRIOR .. "Gnorbert Sprocket|r " .. ITEM)
end)

Test("with loot roll icons off a roll line is left as it is, the won check still shows", function()
	Setup({lootRollIcons = false, timestamps = false})
	local roll = "Need Roll - 87 for " .. ITEM .. " by Gnorbert Sprocket"
	Is(Addon().Transform:Apply(roll, 1), roll)
	Is(Addon().Transform:Apply(roll, 1, true), WON .. " " .. roll)
end)

Test("the shape of a roll line names who it is about", function()
	Setup()
	local rolls = Addon().LootRolls
	Eq({rolls:Shape("Gnorbert Sprocket has selected Need for: " .. ITEM)}, {"choice", "need", "Gnorbert Sprocket"})
	Eq({rolls:Shape("Need Roll - 87 for " .. ITEM .. " by Bully Bully")}, {"roll", "need", "self"})
	Eq({rolls:Shape("You have selected Need for: " .. ITEM)}, {"choice", "need", "self"})
	Eq({rolls:Shape("Everyone passed on: " .. ITEM)}, {"allpass", "pass"})
	Is(rolls:Shape(Secret()), nil)
end)

Test("a player who shares your first name is not you", function()
	Setup()
	local rolls = Addon().LootRolls
	Eq({rolls:Shape("Need Roll - 87 for " .. ITEM .. " by Bully")}, {"roll", "need", "Bully"})
	Eq({rolls:Shape("Bully has selected Need for: " .. ITEM)}, {"choice", "need", "Bully"})
	Eq({rolls:Shape("Need Roll - 87 for " .. ITEM .. " by Bully Bully")}, {"roll", "need", "self"})
end)
