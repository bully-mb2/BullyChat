local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local Borders = {}
ns.Borders = Borders

local NATIVE = "Blizzard"
local NONE = "None"
local PIXEL = "1 Pixel"
local WHITE = "Interface\\Buttons\\WHITE8X8"

Borders.NATIVE = NATIVE
Borders.NONE = NONE
Borders.PIXEL = PIXEL

local BUILTIN = {
	{ "Blizzard Achievement Wood", "Interface\\AchievementFrame\\UI-Achievement-WoodBorder" },
	{ "Blizzard Chat Bubble", "Interface\\Tooltips\\ChatBubble-Backdrop" },
	{ "Blizzard Dialog", "Interface\\DialogFrame\\UI-DialogBox-Border" },
	{ "Blizzard Dialog Gold", "Interface\\DialogFrame\\UI-DialogBox-Gold-Border" },
	{ "Blizzard Party", "Interface\\CharacterFrame\\UI-Party-Border" },
	{ "Blizzard Tooltip", "Interface\\Tooltips\\UI-Tooltip-Border" },
}
local BUILTIN_PATHS = {}
for _, entry in ipairs(BUILTIN) do
	BUILTIN_PATHS[entry[1]] = entry[2]
end

local function GetLSM()
	local libStub = _G.LibStub
	return libStub and libStub("LibSharedMedia-3.0", true) or nil
end

function Borders:List()
	local list = {
		{ name = NATIVE },
		{ name = NONE },
		{ name = PIXEL, edgeFile = WHITE },
	}
	local seen = { [NATIVE] = true, [NONE] = true, [PIXEL] = true }
	local rest = {}
	local lsm = GetLSM()
	if lsm then
		local names = lsm:List("border")
		for _, name in ipairs(names or {}) do
			if type(name) == "string" and not seen[name] then
				local path = lsm:Fetch("border", name, true)
				if type(path) == "string" and path ~= "" then
					seen[name] = true
					rest[#rest + 1] = { name = name, edgeFile = path }
				end
			end
		end
	end
	for _, entry in ipairs(BUILTIN) do
		if not seen[entry[1]] then
			seen[entry[1]] = true
			rest[#rest + 1] = { name = entry[1], edgeFile = entry[2] }
		end
	end
	table.sort(rest, function(a, b)
		return a.name < b.name
	end)
	for _, entry in ipairs(rest) do
		list[#list + 1] = entry
	end
	return list
end

function Borders:GetPath(name)
	if type(name) ~= "string" or name == NATIVE or name == NONE then
		return nil
	end
	if name == PIXEL then
		return WHITE
	end
	local lsm = GetLSM()
	if lsm then
		local path = lsm:Fetch("border", name, true)
		if type(path) == "string" and path ~= "" then
			return path
		end
	end
	return BUILTIN_PATHS[name]
end

function Borders:IsKnown(name)
	return name == NATIVE or name == NONE or self:GetPath(name) ~= nil
end

local function Offset(size)
	return math.floor(size / 4)
end

function Borders:Offset(size)
	return Offset(tonumber(size) or 0)
end

local function GetHolder(owner)
	local holder = owner.bullyBorders
	if not holder then
		holder = {}
		owner.bullyBorders = holder
	end
	return holder
end

function Borders:GetOverlay(owner, kind)
	local holder = owner and owner.bullyBorders
	return holder and holder[kind] or nil
end

function Borders:SetOverlayAlpha(owner, kind, alpha)
	local overlay = self:GetOverlay(owner, kind)
	if overlay then
		overlay:SetAlpha(alpha)
	end
end

local function SetupTextureCoordinates(overlay)
	local width, height = overlay:GetSize()
	if issecretvalue(width) or issecretvalue(height) then
		overlay.bullyCoordsPending = true
		return
	end
	overlay.bullyCoordsPending = nil
	BackdropTemplateMixin.SetupTextureCoordinates(overlay)
end

local function RetryTextureCoordinates(overlay)
	if overlay.bullyCoordsPending == true and overlay.backdropInfo then
		overlay:SetupTextureCoordinates()
	end
end

local function CreateOverlay(target)
	local parent = target
	if not target:IsObjectType("Frame") then
		parent = target:GetParent()
	end
	local overlay = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	overlay:SetFrameLevel(parent:GetFrameLevel() + 3)
	overlay:EnableMouse(false)
	overlay.SetupTextureCoordinates = SetupTextureCoordinates
	overlay:SetScript("OnShow", RetryTextureCoordinates)
	overlay:Hide()
	return overlay
end

function Borders:Apply(owner, target, kind)
	local Display = ns.Display
	if not Display or type(owner) ~= "table" or not target or not kind then
		return true
	end
	local holder = GetHolder(owner)
	local overlay = holder[kind]

	local name = Display:Get(kind .. "Border")
	local path = self:GetPath(name)
	if name == NATIVE or (name ~= NONE and not path) then
		if overlay then
			overlay:Hide()
		end
		return true
	end
	if name == NONE then
		if overlay then
			overlay:Hide()
		end
		return false
	end

	self:Draw(owner, target, kind, path, Display:Get(kind .. "BorderSize"), Display:Get(kind .. "BorderColor"))
	return false
end

function Borders:Draw(owner, target, kind, path, size, color)
	local holder = GetHolder(owner)
	local overlay = holder[kind]
	if not overlay then
		overlay = CreateOverlay(target)
		holder[kind] = overlay
	end

	local offset = Offset(size)
	overlay:ClearAllPoints()
	overlay:SetPoint("TOPLEFT", target, "TOPLEFT", -offset, offset)
	overlay:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", offset, -offset)

	-- SetBackdrop ignores a table it already holds, so a changed border needs a new one.
	if overlay.bullyPath ~= path or overlay.bullySize ~= size then
		overlay:SetBackdrop({ edgeFile = path, edgeSize = size })
		overlay.bullyPath = path
		overlay.bullySize = size
	end
	overlay:SetBackdropBorderColor(color.r, color.g, color.b, color.a or 1)
	overlay:Show()
	return overlay
end
