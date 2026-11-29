local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end

local _G = _G
local ipairs, pairs, type, pcall, tostring = ipairs, pairs, type, pcall, tostring
local tinsert, tsort = table.insert, table.sort

local Layout = {}
ns.Layout = Layout

local callbacks = {}
local tempWindow = {}
local tempKey = {}

local NEW_WINDOW_OFFSET = 30

local DEFAULT_STATE = { point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = 32, y = 95, width = 430, height = 120, locked = false }

function Layout:RegisterCallback(event, fn)
	local list = callbacks[event]
	if not list then
		list = {}
		callbacks[event] = list
	end
	list[#list + 1] = fn
end

local function Fire(event, ...)
	local list = callbacks[event]
	if not list then
		return
	end
	for i = 1, #list do
		local ok, err = pcall(list[i], ...)
		if not ok then
			geterrorhandler()(err)
		end
	end
end

function Layout:OnTabSelected(win, tab, fromUser)
	if fromUser then
		self:SetActive(win)
	end
	Fire("TabSelected", win, tab, fromUser)
end

function Layout:SetActive(win)
	if not win or win.destroyed then
		return
	end
	self.active = win
	if ns.db then
		ns.db.activeWindow = win.index
	end
end

function Layout:NotifyWindowsChanged()
	Fire("WindowsChanged")
end

local function SortedIndexes(t)
	local result = {}
	for key in pairs(t) do
		if type(key) == "number" then
			result[#result + 1] = key
		end
	end
	tsort(result)
	return result
end

function Layout:GetWindows()
	local result = {}
	for _, index in ipairs(SortedIndexes(ns.Window.list)) do
		local win = ns.Window.list[index]
		if win and not win.destroyed then
			result[#result + 1] = win
		end
	end
	return result
end

function Layout:GetWindowForTab(id)
	for _, win in ipairs(self:GetWindows()) do
		if win.tabsByID and win.tabsByID[id] then
			return win
		end
	end
	return nil
end

function Layout:GetActiveWindow()
	local active = self.active
	if active and not active.destroyed and ns.Window.list[active.index] == active then
		return active
	end
	local saved = ns.db and ns.db.activeWindow
	local win = saved and ns.Window.list[saved]
	if win and not win.destroyed then
		self.active = win
		return win
	end
	return ns.Window.list[1]
end

function Layout:HasInput(win)
	if not win then
		return false
	end
	local state = ns.db and ns.db.windows and ns.db.windows[win.index]
	return not (state and state.noInput)
end

function Layout:SetInput(win, on)
	local state = win and ns.db and ns.db.windows and ns.db.windows[win.index]
	if not state then
		return
	end
	on = on and true or false
	if on == self:HasInput(win) then
		return
	end
	if not on then
		local others = false
		for _, other in ipairs(self:GetWindows()) do
			if other ~= win and self:HasInput(other) then
				others = true
				break
			end
		end
		if not others then
			ns.Print("At least one window needs the input box, it was not turned off.")
			return
		end
	end
	state.noInput = (not on) or nil
	Fire("WindowsChanged")
end

function Layout:GetInputWindow()
	local active = self:GetActiveWindow()
	if active and self:HasInput(active) then
		return active
	end
	local windows = self:GetWindows()
	for _, win in ipairs(windows) do
		if self:HasInput(win) then
			return win
		end
	end
	local first = ns.Window.list[1] or windows[1]
	if first then
		local state = ns.db and ns.db.windows and ns.db.windows[first.index]
		if state then
			state.noInput = nil
		end
	end
	return first
end

local function TempKey(frame)
	if not frame then
		return "?"
	end
	local chatType, chatTarget = frame.chatType, frame.chatTarget
	if issecretvalue(chatType) then
		chatType = "?"
	end
	if issecretvalue(chatTarget) then
		chatTarget = "?"
	end
	return tostring(chatType) .. ":" .. tostring(chatTarget)
end

local function HasWhisperGroup(frame)
	if not frame or type(frame.ContainsMessageGroup) ~= "function" then
		return false
	end
	local ok, result = pcall(frame.ContainsMessageGroup, frame, "WHISPER")
	return ok and result == true
end

local function ValidIndex(index)
	return index ~= nil and ns.db.windows[index] ~= nil
end

local function NextFreeIndex()
	local index = 1
	while ns.db.windows[index] do
		index = index + 1
	end
	return index
end

function Layout:DestroyWindow(index)
	local db = ns.db
	local win = ns.Window.list[index]
	db.windows[index] = nil
	if db.selected then
		db.selected[index] = nil
	end
	for id, windowIndex in pairs(db.tabWindow) do
		if windowIndex == index then
			db.tabWindow[id] = nil
		end
	end
	for id, windowIndex in pairs(tempWindow) do
		if windowIndex == index then
			tempWindow[id] = nil
		end
	end
	if win then
		if self.active == win then
			self.active = nil
		end
		if db.activeWindow == index then
			db.activeWindow = nil
		end
		ns.Window:Destroy(win)
	end
end

function Layout:DoDistribute()
	local db = ns.db
	local tabs = ns.Source:GetTabs()

	local present = {}
	for _, tab in ipairs(tabs) do
		present[tab.id] = true
	end
	for id in pairs(tempWindow) do
		if not present[id] then
			tempWindow[id] = nil
			tempKey[id] = nil
		end
	end

	local assigned = {}
	for _, tab in ipairs(tabs) do
		local id = tab.id
		if tab.isTemporary then
			local key = TempKey(tab.frame)
			if tempKey[id] ~= key then
				tempKey[id] = key
				tempWindow[id] = nil
			end
			if ValidIndex(tempWindow[id]) then
				assigned[id] = tempWindow[id]
			else
				tempWindow[id] = nil
			end
		else
			local index = db.tabWindow[id]
			assigned[id] = ValidIndex(index) and index or 1
		end
	end

	local whisperWindow
	for _, tab in ipairs(tabs) do
		if not tab.isTemporary and HasWhisperGroup(tab.frame) then
			whisperWindow = assigned[tab.id]
			break
		end
	end
	for _, tab in ipairs(tabs) do
		if tab.isTemporary and not assigned[tab.id] then
			local index = ValidIndex(whisperWindow) and whisperWindow or 1
			assigned[tab.id] = index
			tempWindow[tab.id] = index
		end
	end

	local groups = {}
	for _, tab in ipairs(tabs) do
		local index = assigned[tab.id]
		local group = groups[index]
		if not group then
			group = {}
			groups[index] = group
		end
		group[#group + 1] = tab
	end

	local indexes = SortedIndexes(db.windows)
	for _, index in ipairs(indexes) do
		local win = ns.Window.list[index] or ns.Window:Create(index)
		local group = groups[index] or {}
		win:SetTabs(group)
		if #group > 0 then
			win.hadTabs = true
		end
	end

	for _, index in ipairs(indexes) do
		local win = ns.Window.list[index]
		if index ~= 1 and not groups[index] and win and (win.hadTabs or self.settled) then
			self:DestroyWindow(index)
		end
	end
end

function Layout:Distribute()
	if self.distributing then
		self.redo = true
		return
	end
	self.distributing = true
	local ok, err = pcall(self.DoDistribute, self)
	self.distributing = false
	if not ok then
		geterrorhandler()(err)
	end
	if self.redo then
		self.redo = false
		self:Distribute()
		return
	end
	Fire("WindowsChanged")
end

local function StateFromFrame(frame)
	local left, bottom, width, height = ns.Window.RectOf(frame)
	if not left then
		return nil
	end
	return { point = "BOTTOMLEFT", relativePoint = "BOTTOMLEFT", x = left, y = bottom, width = width, height = height, locked = false }
end

local function CopyState(state)
	local copy = {}
	for key, value in pairs(state) do
		copy[key] = value
	end
	return copy
end

function Layout:FirstRun()
	local db = ns.db
	db.windows[1] = StateFromFrame(_G.ChatFrame1) or CopyState(DEFAULT_STATE)
	for _, tab in ipairs(ns.Source:GetTabs()) do
		local frame = tab.frame
		if frame and tab.id ~= 1 and not tab.isCombatLog and not tab.isTemporary and not frame.isDocked then
			local state = StateFromFrame(frame)
			if state then
				local index = NextFreeIndex()
				db.windows[index] = state
				db.tabWindow[tab.id] = index
			end
		end
	end
end

function Layout:CreateWindowNear(from)
	local db = ns.db
	local index = NextFreeIndex()
	local state = CopyState(DEFAULT_STATE)
	from = from or ns.Window.list[1]
	if from then
		local left, bottom, width, height = ns.Window.RectOf(from.frame)
		if left then
			state.x, state.y = left + NEW_WINDOW_OFFSET, bottom - NEW_WINDOW_OFFSET
			state.width, state.height = width, height
		end
	end
	db.windows[index] = state
	local win = ns.Window:Create(index)
	win:SavePosition()
	return index
end

function Layout:MoveTab(id, target, newWindow)
	local db = ns.db
	local current = self:GetWindowForTab(id)
	local tab = current and current.tabsByID[id]
	if not tab then
		return
	end
	if newWindow then
		target = self:CreateWindowNear(current)
	end
	if not ValidIndex(target) then
		return
	end
	if tab.isTemporary then
		tempWindow[id] = target
		tempKey[id] = TempKey(tab.frame)
	else
		db.tabWindow[id] = target
	end
	self:Distribute()
	local win = ns.Window.list[target]
	if win and win.tabsByID[id] then
		win:SelectTab(id, true)
	end
	return win
end

local TAB_GRAB_X = 20

function Layout:PullOutTab(id, from)
	local win = self:MoveTab(id, nil, true)
	if not win then
		return
	end
	local _, _, _, height = ns.Window.RectOf(win.frame)
	local tabHeight = ns.Tabs and ns.Tabs:GetHeight() or 32
	win:BeginMove(TAB_GRAB_X, (height or 120) + 3 + tabHeight * 0.4)
end

local function WindowUnderCursor(except)
	for _, win in ipairs(Layout:GetWindows()) do
		if win ~= except then
			local strip = win.strip and win.strip.frame
			if (strip and strip:IsMouseOver()) or win.frame:IsMouseOver() then
				return win
			end
		end
	end
	return nil
end

function Layout:TryMergeAtCursor(win)
	if win.index == 1 or #win.tabs ~= 1 then
		return false
	end
	local target = WindowUnderCursor(win)
	if not target then
		return false
	end
	self:MoveTab(win.tabs[1].id, target.index)
	return true
end

local FONT_SIZES = { 6, 7, 8, 9, 10, 11, 12, 13, 14, 16, 18, 20, 24 }

local function ModifyTabMenu(owner, rootDescription)
	if not owner or type(owner.GetID) ~= "function" then
		return
	end
	local id = owner:GetID()
	if issecretvalue(id) or type(id) ~= "number" then
		return
	end
	local win = Layout:GetWindowForTab(id)
	if not win then
		return
	end

	rootDescription:CreateDivider()
	rootDescription:CreateTitle("BullyChat")

	local submenu = rootDescription:CreateButton("Move to window")
	for _, other in ipairs(Layout:GetWindows()) do
		if other ~= win then
			local index = other.index
			submenu:CreateButton("Window " .. index, function()
				Layout:MoveTab(id, index)
			end)
		end
	end
	local newButton = submenu:CreateButton("New window", function()
		Layout:MoveTab(id, nil, true)
	end)
	if #win.tabs <= 1 and newButton and newButton.SetEnabled then
		newButton:SetEnabled(false)
	end

	rootDescription:CreateCheckbox("Lock window", function()
		return win.locked
	end, function()
		win:SetLocked(not win.locked)
	end)
	rootDescription:CreateCheckbox("Lock all windows", function()
		return ns.config and ns.config.lockWindows == true
	end, function()
		ns.Window:SetAllLocked(not (ns.config and ns.config.lockWindows == true))
	end)

	rootDescription:CreateCheckbox("Show input box here", function()
		return Layout:HasInput(win)
	end, function()
		Layout:SetInput(win, not Layout:HasInput(win))
	end)

	local chatFrame = _G["ChatFrame" .. id]
	if chatFrame and type(FCF_SetChatWindowFontSize) == "function" then
		local fontSizes = rootDescription:CreateButton("Font size")
		local function IsSelected(size)
			local _, height = chatFrame:GetFont()
			return type(height) == "number" and math.floor(height + 0.5) == size
		end
		local function SetSelected(size)
			FCF_SetChatWindowFontSize(nil, chatFrame, size)
		end
		for _, size in ipairs(FONT_SIZES) do
			fontSizes:CreateRadio(size .. " pt", IsSelected, SetSelected, size)
		end
	end

	local tab = win.tabsByID[id]
	local permanent = tab and not tab.isTemporary
	local setIcon = rootDescription:CreateButton("Set tab icon...", function()
		if ns.IconPicker then
			ns.IconPicker:Open(id)
		end
	end)
	if not permanent and setIcon and setIcon.SetEnabled then
		setIcon:SetEnabled(false)
	end
	if permanent and ns.Tabs and ns.Tabs:GetIcon(id) then
		rootDescription:CreateButton("Remove tab icon", function()
			ns.Tabs:SetIcon(id, nil)
		end)
	end

	rootDescription:CreateButton("BullyChat settings...", function()
		if ns.Options and ns.Options.Open then
			ns.Options:Open()
		end
	end)
end

function Layout:InstallMenu()
	if self.menuInstalled then
		return
	end
	if type(_G.Menu) ~= "table" or type(_G.Menu.ModifyMenu) ~= "function" then
		return
	end
	self.menuInstalled = true
	_G.Menu.ModifyMenu("MENU_FCF_TAB", ModifyTabMenu)
end

function Layout:Init()
	if self.initialised then
		return
	end
	self.initialised = true

	local db = ns.db
	db.windows = db.windows or {}
	db.tabWindow = db.tabWindow or {}
	db.selected = db.selected or {}

	if next(db.windows) == nil then
		self:FirstRun()
	end
	if not db.windows[1] then
		db.windows[1] = CopyState(DEFAULT_STATE)
	end

	self:Distribute()
	ns.Source:RegisterCallback("TabsChanged", function()
		Layout:Distribute()
	end)
	self:InstallMenu()

	C_Timer.After(5, function()
		Layout.settled = true
		Layout:Distribute()
	end)
end
