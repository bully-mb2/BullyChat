local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end
local issecurevariable = issecurevariable

local Debug = {}
ns.Debug = Debug

local MAX_ENTRIES = 60

local function Enabled()
	return ns.db and ns.db.debug == true
end

local function NameOf(region)
	if not region then
		return "nil"
	end
	local ok, name = pcall(region.GetDebugName or region.GetName, region)
	if ok and type(name) == "string" and not issecretvalue(name) and name ~= "" then
		return name
	end
	return tostring(region)
end

local function TaintOf(name)
	if not issecurevariable then
		return "?"
	end
	local ok, isSecure, taint = pcall(issecurevariable, name)
	if not ok then
		return "error"
	end
	if isSecure then
		return "secure"
	end
	return "tainted by " .. tostring(taint)
end

local function Round(value)
	if type(value) ~= "number" or issecretvalue(value) then
		return value and "?" or "nil"
	end
	return math.floor(value + 0.5)
end

local function BoxState(box)
	if not box then
		return "nil"
	end
	local parts = { NameOf(box) }
	local function add(label, value)
		parts[#parts + 1] = label .. "=" .. tostring(value)
	end
	add("shown", box:IsShown())
	add("visible", box:IsVisible())
	add("alpha", Round((box:GetAlpha() or 0) * 100))
	add("focus", box:HasFocus())
	add("parent", NameOf(box:GetParent()))
	add("strata", box:GetFrameStrata())
	local point, relativeTo, relativePoint, x, y = box:GetPoint(1)
	add("point", tostring(point) .. ">" .. NameOf(relativeTo) .. "." .. tostring(relativePoint) .. " " .. tostring(Round(x)) .. "," .. tostring(Round(y)))
	local left, bottom, width, height = box:GetRect()
	add("rect", tostring(Round(left)) .. "," .. tostring(Round(bottom)) .. " " .. tostring(Round(width)) .. "x" .. tostring(Round(height)))
	if box.GetChatType then
		local ok, chatType = pcall(box.GetChatType, box)
		add("chatType", ok and chatType or "error")
	end
	local chatFrame = box.chatFrame
	add("chatFrame", NameOf(chatFrame))
	return table.concat(parts, " ")
end

local function Geometry(region)
	if not region then
		return "nil"
	end
	local parts = { NameOf(region), "shown=" .. tostring(region:IsShown()) }
	local okValid, valid = pcall(function() return region:IsRectValid() end)
	parts[#parts + 1] = "rectValid=" .. (okValid and tostring(valid) or "n/a")
	local okN, numPoints = pcall(region.GetNumPoints, region)
	numPoints = okN and numPoints or 0
	parts[#parts + 1] = "points=" .. tostring(numPoints)
	for i = 1, numPoints do
		local point, relativeTo, relativePoint, x, y = region:GetPoint(i)
		parts[#parts + 1] = tostring(point) .. ">" .. NameOf(relativeTo) .. "." .. tostring(relativePoint)
			.. "(" .. tostring(Round(x)) .. "," .. tostring(Round(y)) .. ")"
	end
	local left, bottom, width, height = region:GetRect()
	parts[#parts + 1] = "rect=" .. tostring(Round(left)) .. "," .. tostring(Round(bottom)) .. " " .. tostring(Round(width)) .. "x" .. tostring(Round(height))
	local okSize, w, h = pcall(region.GetSize, region)
	parts[#parts + 1] = "size=" .. (okSize and (tostring(Round(w)) .. "x" .. tostring(Round(h))) or "n/a")
	return table.concat(parts, " ")
end

function Debug:Snapshot(tag)
	if not Enabled() then
		return
	end
	local win = ns.Window and ns.Window.list and ns.Window.list[1]
	local entry = {
		date("%H:%M:%S") .. " SNAPSHOT " .. tag,
		"UIParent: " .. Geometry(UIParent),
		"ChatFrame1: " .. Geometry(_G.ChatFrame1),
	}
	if win then
		entry[#entry + 1] = "window: " .. Geometry(win.frame)
		entry[#entry + 1] = "background: " .. Geometry(win.frame.Background)
		entry[#entry + 1] = "strip: " .. Geometry(win.strip and win.strip.frame)
		entry[#entry + 1] = "pane: " .. Geometry(win.activePane)
		entry[#entry + 1] = "moving=" .. tostring(win.moving) .. " sizing=" .. tostring(win.sizing)
			.. " isMovable=" .. tostring(win.frame:IsMovable()) .. " userPlaced=" .. tostring(win.frame.IsUserPlaced and win.frame:IsUserPlaced())
	end
	local util = _G.ChatFrameUtil
	entry[#entry + 1] = "lastActive: " .. Geometry(util and util.GetLastActiveWindow and util.GetLastActiveWindow())
	local log = ns.db.debugLog
	if type(log) ~= "table" then
		log = {}
		ns.db.debugLog = log
	end
	log[#log + 1] = entry
	while #log > MAX_ENTRIES do
		table.remove(log, 1)
	end
end

function Debug:Record(tag, box)
	if not Enabled() then
		return
	end
	local util = _G.ChatFrameUtil
	local entry = {
		date("%H:%M:%S") .. " " .. tag,
		"chatStyle=" .. tostring(GetCVar("chatStyle")) .. " combat=" .. tostring(InCombatLockdown()),
		"arg: " .. BoxState(box),
		"active: " .. BoxState(util and util.GetActiveWindow and util.GetActiveWindow()),
		"lastActive: " .. BoxState(util and util.GetLastActiveWindow and util.GetLastActiveWindow()),
		"ACTIVE_CHAT_EDIT_BOX " .. TaintOf("ACTIVE_CHAT_EDIT_BOX") .. ", LAST_ACTIVE_CHAT_EDIT_BOX " .. TaintOf("LAST_ACTIVE_CHAT_EDIT_BOX"),
	}
	local layout = ns.Layout
	local win = layout and layout.GetActiveWindow and layout:GetActiveWindow()
	if win then
		local left, bottom, width, height = win.frame:GetRect()
		entry[#entry + 1] = "window " .. tostring(win.index) .. " selected=" .. tostring(win.selected)
			.. " shown=" .. tostring(win.frame:IsShown()) .. " rect=" .. tostring(Round(left)) .. "," .. tostring(Round(bottom))
			.. " " .. tostring(Round(width)) .. "x" .. tostring(Round(height))
	end
	local log = ns.db.debugLog
	if type(log) ~= "table" then
		log = {}
		ns.db.debugLog = log
	end
	log[#log + 1] = entry
	while #log > MAX_ENTRIES do
		table.remove(log, 1)
	end
end

function Debug:IsEnabled()
	return Enabled()
end

function Debug:Note(message, box)
	if not Enabled() then
		return
	end
	ns.Print("debug: " .. tostring(message))
	self:Record(message, box)
end

function Debug:Init()
	if self.initialised then
		return
	end
	self.initialised = true
	local util = _G.ChatFrameUtil
	if not util then
		return
	end

	if Enabled() then
		ns.db.debugLog = {}
	end

	pcall(Debug.Snapshot, Debug, "login")
	C_Timer.After(3, function()
		pcall(Debug.Snapshot, Debug, "login+3s")
	end)
	if ns.Layout and ns.Layout.RegisterCallback then
		ns.Layout:RegisterCallback("TabSelected", function(win, tab, fromUser)
			if fromUser then
				pcall(Debug.Snapshot, Debug, "tab clicked " .. tostring(tab and tab.id))
				C_Timer.After(0.5, function()
					pcall(Debug.Snapshot, Debug, "tab clicked +0.5s")
				end)
			end
		end)
	end
	local win = ns.Window and ns.Window.list and ns.Window.list[1]
	if win then
		for _, name in ipairs({ "StartMove", "StopMove", "SavePosition" }) do
			hooksecurefunc(win, name, function()
				pcall(Debug.Snapshot, Debug, "after " .. name)
			end)
		end
	end

	for _, name in ipairs({ "ActivateChat", "SetLastActiveWindow" }) do
		if type(util[name]) == "function" then
			hooksecurefunc(util, name, function(box)
				local main = _G.ChatFrame1 and _G.ChatFrame1.editBox
				if box ~= main or not Enabled() then
					return
				end
				pcall(function()
					local entry = { date("%H:%M:%S") .. " STACK " .. name .. " ChatFrame1EditBox" }
					for line in string.gmatch(debugstack(2, 8, 0) or "", "[^\n]+") do
						entry[#entry + 1] = line
					end
					local log = ns.db.debugLog
					log[#log + 1] = entry
					while #log > MAX_ENTRIES do
						table.remove(log, 1)
					end
				end)
			end)
		end
	end

	local mouse = CreateFrame("Frame")
	if pcall(mouse.RegisterEvent, mouse, "GLOBAL_MOUSE_UP") then
		mouse:SetScript("OnEvent", function(_, _, button)
			if not Enabled() then
				return
			end
			pcall(function()
				local names = {}
				local foci = GetMouseFoci and GetMouseFoci()
				if type(foci) == "table" then
					for i = 1, math.min(#foci, 4) do
						names[#names + 1] = NameOf(foci[i])
					end
				end
				Debug:Note(("mouse up %s shift=%s under cursor: %s"):format(tostring(button),
					tostring(IsShiftKeyDown()), #names > 0 and table.concat(names, ", ") or "nothing (the world)"))
			end)
		end)
	end

	for _, name in ipairs({ "OpenChat" }) do
		if type(util[name]) == "function" then
			hooksecurefunc(util, name, function(...)
				local box = select(1, ...)
				if name == "OpenChat" then
					box = util.GetActiveWindow and util.GetActiveWindow()
				end
				pcall(Debug.Record, Debug, name, type(box) == "table" and box or nil)
			end)
		end
	end
end

function Debug:Toggle(arg)
	if arg == "clear" then
		ns.db.debugLog = {}
		ns.Print("debug log cleared.")
		return
	end
	ns.db.debug = not Enabled()
	ns.Print("debug recording " .. (Enabled() and "on" or "off") .. ".")
end
