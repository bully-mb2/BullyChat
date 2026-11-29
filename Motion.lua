local addonName, ns = ...

local Motion = {}
ns.Motion = Motion

local abs = math.abs
local pairs, next, pcall, type = pairs, next, pcall, type

Motion.DURATION = {
	short1 = 0.05, short2 = 0.10, short3 = 0.15, short4 = 0.20,
	medium1 = 0.25, medium2 = 0.30, medium3 = 0.35, medium4 = 0.40,
}

local function Bezier(x1, y1, x2, y2)
	local cx = 3 * x1
	local bx = 3 * (x2 - x1) - cx
	local ax = 1 - cx - bx
	local cy = 3 * y1
	local by = 3 * (y2 - y1) - cy
	local ay = 1 - cy - by
	local function X(t)
		return ((ax * t + bx) * t + cx) * t
	end
	local function Y(t)
		return ((ay * t + by) * t + cy) * t
	end
	local function DX(t)
		return (3 * ax * t + 2 * bx) * t + cx
	end
	return function(x)
		if x <= 0 then
			return 0
		elseif x >= 1 then
			return 1
		end
		local t = x
		for _ = 1, 8 do
			local err = X(t) - x
			if abs(err) < 1e-5 then
				return Y(t)
			end
			local slope = DX(t)
			if abs(slope) < 1e-6 then
				break
			end
			t = t - err / slope
		end
		local low, high = 0, 1
		t = x
		for _ = 1, 40 do
			local value = X(t)
			if abs(value - x) < 1e-5 then
				break
			end
			if value < x then
				low = t
			else
				high = t
			end
			t = (low + high) / 2
		end
		return Y(t)
	end
end
Motion.Bezier = Bezier

Motion.EASE = {
	linear = function(t) return t end,
	emphasized = Bezier(0.2, 0, 0, 1),
	emphasizedDecelerate = Bezier(0.05, 0.7, 0.1, 1),
	emphasizedAccelerate = Bezier(0.3, 0, 0.8, 0.15),
	standard = Bezier(0.2, 0, 0, 1),
	standardDecelerate = Bezier(0, 0, 0, 1),
	standardAccelerate = Bezier(0.3, 0, 1, 1),
}

function Motion:Enabled()
	return not (ns.config and ns.config.animations == false)
end

local running = {}
local count = 0
local driver

local function Report(err)
	if ns.Print then
		ns.Print("animation error: " .. tostring(err))
	end
end

local function Call(fn, ...)
	if fn then
		local ok, err = pcall(fn, ...)
		if not ok then
			Report(err)
			return false
		end
	end
	return true
end

local function Remove(owner, key)
	local list = running[owner]
	local tween = list and list[key]
	if not tween then
		return nil
	end
	list[key] = nil
	if next(list) == nil then
		running[owner] = nil
	end
	count = count - 1
	if count <= 0 then
		count = 0
		if driver then
			driver:Hide()
		end
	end
	return tween
end

local function Step(tween, elapsed)
	if tween.delay > 0 then
		tween.delay = tween.delay - elapsed
		if tween.delay > 0 then
			return false
		end
		elapsed = -tween.delay
		tween.delay = 0
	end
	tween.elapsed = tween.elapsed + elapsed
	local fraction = tween.duration > 0 and tween.elapsed / tween.duration or 1
	if fraction >= 1 then
		tween.value = tween.to
		return true
	end
	tween.value = tween.from + (tween.to - tween.from) * tween.ease(fraction)
	return false
end

local function OnUpdate(_, elapsed)
	local finished
	for owner, list in pairs(running) do
		for key, tween in pairs(list) do
			local over = Step(tween, elapsed)
			if not Call(tween.set, tween.value) then
				tween.failed = true
				over = true
			end
			if over then
				finished = finished or {}
				finished[#finished + 1] = { owner, key, tween }
			end
		end
	end
	if finished then
		for _, entry in ipairs(finished) do
			local owner, key, tween = entry[1], entry[2], entry[3]
			if running[owner] and running[owner][key] == tween then
				Remove(owner, key)
				if not tween.failed then
					Call(tween.done)
				end
			end
		end
	end
end

function Motion:Tween(owner, key, from, to, duration, ease, set, done, delay)
	if type(ease) ~= "function" then
		ease = self.EASE[ease] or self.EASE.standard
	end
	Remove(owner, key)
	if not self:Enabled() or (duration or 0) <= 0 and (delay or 0) <= 0 then
		Call(set, to)
		Call(done)
		return
	end
	local tween = {
		from = from, to = to, value = from, duration = duration or 0, delay = delay or 0, elapsed = 0,
		ease = ease, set = set, done = done,
	}
	local list = running[owner]
	if not list then
		list = {}
		running[owner] = list
	end
	list[key] = tween
	count = count + 1
	Call(set, from)
	if not driver then
		driver = CreateFrame("Frame")
		driver:SetScript("OnUpdate", OnUpdate)
	end
	driver:Show()
end

function Motion:Value(owner, key)
	local list = running[owner]
	local tween = list and list[key]
	return tween and tween.value
end

function Motion:IsRunning(owner, key)
	local list = running[owner]
	return list ~= nil and list[key] ~= nil
end

function Motion:Stop(owner, key, finish)
	local tween = Remove(owner, key)
	if tween and finish then
		Call(tween.set, tween.to)
		Call(tween.done)
	end
end

function Motion:StopAll(owner, finish)
	local list = running[owner]
	if not list then
		return
	end
	local keys = {}
	for key in pairs(list) do
		keys[#keys + 1] = key
	end
	for _, key in ipairs(keys) do
		self:Stop(owner, key, finish)
	end
end

local SIM_STEP = 1.2
local BADGE_STEP = 0.6

local function SimInfo(chatType)
	local info = ChatTypeInfo and ChatTypeInfo[chatType]
	if info then
		return info.r or 1, info.g or 1, info.b or 1, info.id
	end
	return 1, 1, 1, nil
end

local simLineID = 0

local function SimLine(chatType, name, verb, message)
	simLineID = simLineID + 1
	if chatType == "BN_WHISPER" then
		return { chatType, "[" .. name .. "] " .. verb .. ": " .. message }
	end
	return { chatType, "|Hplayer:" .. name .. ":" .. (95000 + simLineID) .. ":" .. chatType .. "|h[" .. name .. "]|h "
		.. verb .. ": " .. message }
end

local function ActiveWindow()
	local layout = ns.Layout
	local win = layout and layout:GetActiveWindow()
	if not win or not ns.Source or not ns.Source.Inject then
		return nil
	end
	return win
end

local function Play(win, scene)
	local at = 0
	for _, step in ipairs(scene) do
		at = at + step[1]
		C_Timer.After(at, function()
			if win.destroyed then
				return
			end
			local target = step[3] or win.selected
			for _, line in ipairs(step[2]) do
				local r, g, b, chatTypeID = SimInfo(line[1])
				ns.Source:Inject(target, line[2], r, g, b, chatTypeID)
			end
			if step[4] and win.OnAlertFlash and target ~= win.selected then
				win:OnAlertFlash(target, true)
			end
		end)
	end
	return at
end

function Motion:Simulate()
	local win = ActiveWindow()
	if not win then
		ns.Print("no BullyChat window to simulate in.")
		return
	end
	local function Say(name, message)
		return SimLine("SAY", name, "says", message)
	end
	Play(win, {
		{ 0, { Say("Bully Bully", "one line glides in") } },
		{ SIM_STEP, { Say("Bully Bully", "and another one") } },
		{ SIM_STEP, { Say("Bully Bully", "a longer line that should wrap onto a second row in a narrow window, so the glide uses the real height of the new line rather than one row") } },
		{ SIM_STEP, { Say("Bully Bully", "two at once"), Say("Bully Bully", "in the same frame") } },
		{ SIM_STEP, {
			Say("Spammer", "burst 1"), Say("Spammer", "burst 2"), Say("Spammer", "burst 3"),
			Say("Spammer", "burst 4"), Say("Spammer", "burst 5"),
		} },
		{ SIM_STEP, { Say("Bully Bully", "WTS Runecloth") } },
		{ SIM_STEP, { Say("Bully Bully", "this line sits between the repeats") } },
		{ SIM_STEP, { Say("Bully Bully", "WTS Runecloth") } },
		{ SIM_STEP, { Say("Bully Bully", "WTS Runecloth") } },
	})
	ns.Print("sim motion: single lines, a wrapped line, two at once, a burst of five (jumps), then repeats (highlight, needs \"Combine repeated lines\").")
end

function Motion:SimulateBadge()
	local layout = ns.Layout
	if not layout or not layout.GetWindows or not ns.Source or not ns.Source.Inject then
		ns.Print("no BullyChat window to simulate in.")
		return
	end
	local targets = {}
	local forced = 0
	for _, win in ipairs(layout:GetWindows() or {}) do
		if not win.destroyed then
			for _, tab in ipairs(win.tabs or {}) do
				if tab.id ~= win.selected and not tab.isCombatLog and win.panes and win.panes[tab.id] then
					targets[#targets + 1] = { win = win, id = tab.id }
					if tab.frame == _G.DEFAULT_CHAT_FRAME then
						forced = forced + 1
					end
				end
			end
		end
	end
	if #targets == 0 then
		ns.Print("sim badge needs a tab that is not selected: the badge never shows on the tab you are looking at.")
		return
	end
	if ns.config and ns.config.tabBadges == false then
		ns.Print("\"Unread count on tabs\" is off, so the tabs blink instead of showing the count.")
	end

	local function Send(line, raise)
		local r, g, b, chatTypeID = SimInfo(line[1])
		for _, target in ipairs(targets) do
			local win, id = target.win, target.id
			local pane = win.panes and win.panes[id]
			if not win.destroyed and pane and id ~= win.selected then
				local before = pane.unread or 0
				ns.Source:Inject(id, line[2], r, g, b, chatTypeID)
				if (pane.unread or 0) == before and win.strip and win.strip.SetUnread then
					pane.unread = before + 1
					win.strip:SetUnread(id, pane.unread, r, g, b)
				end
				if raise and win.OnAlertFlash then
					win:OnAlertFlash(id, true)
				end
			end
		end
	end

	local function Whisper(message)
		return SimLine("WHISPER", "Bully Bully", "whispers", message)
	end
	local scene = {
		{ 0, Whisper("psst"), true },
		{ BADGE_STEP, Whisper("you there?") },
		{ BADGE_STEP, Whisper("hello?") },
		{ BADGE_STEP * 2, SimLine("BN_WHISPER", "Friend", "whispers", "a Battle.net whisper turns the badge blue") },
	}
	for i = 5, 11 do
		scene[#scene + 1] = { BADGE_STEP, Whisper("message " .. i) }
	end
	local at = 0
	for _, step in ipairs(scene) do
		at = at + step[1]
		C_Timer.After(at, function()
			Send(step[2], step[3])
		end)
	end

	local message = ("sim badge: 11 whispers into %d tab%s, counting 1 to 9, then +. Select a tab to clear it.")
		:format(#targets, #targets == 1 and "" or "s")
	if forced > 0 then
		message = message .. " The main window does not count whispers, its count is raised by the sim."
	end
	ns.Print(message)
end
