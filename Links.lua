local addonName, ns = ...

local issecretvalue = issecretvalue or function() return false end
local type = type
local pcall = pcall
local tonumber = tonumber
local find = string.find
local sub = string.sub
local gsub = string.gsub
local match = string.match
local gmatch = string.gmatch
local lower = string.lower

local Links = {}
ns.Links = Links

local PAYLOAD_PREFIX = "bullychat:url:"
local LINK_COLOR = "|cff71c0ff"

local BENIGN_ESCAPES = "crHTAKn"

local TLD_LIST = [[
com net org edu gov mil int info biz name pro mobi aero asia coop museum travel jobs tel cat arpa
xyz app dev io gg tv me co online site tech store shop blog cloud live news wiki link top club vip
icu fun gl ly onion
ac ad ae af ag ai al am ao aq ar as at au aw ax az ba bb bd be bf bg bh bi bj bm bn bo br bs bt bv
bw by bz ca cc cd cf cg ch ci ck cl cm cn cr cu cv cx cy cz de dj dk dm do dz ec ee eg er es et eu
fi fj fk fm fo fr ga gb gd ge gf gh gi gm gn gp gq gr gs gt gu gw gy hk hm hn hr ht hu id ie il im in
iq ir is it je jm jo jp ke kg kh ki km kn kp kr kw ky kz la lb lc li lk lr ls lt lu lv ly ma mc md
mg mh mk ml mm mn mo mp mq mr ms mt mu mv mw mx my mz na nc ne nf ng ni nl no np nr nu nz om pa pe
pf pg ph pk pl pm pn pr ps pt pw py qa re ro rs ru rw sa sb sc sd se sg sh si sj sk sl sm sn so sr
st su sv sy sz tc td tf tg th tj tk tl tm tn to tr tt tw tz ua ug uk um us uy uz va vc ve vg vi vn
vu wf ws ye yt za zm zw
]]

local STRONG_LIST = "com net org edu gov info biz io gg tv me co dev app xyz gl ly uk de fr ru nl eu us ca au"

local TLDS, STRONG = {}, {}
for tld in gmatch(TLD_LIST, "%a+") do
	TLDS[tld] = true
end
for tld in gmatch(STRONG_LIST, "%a+") do
	STRONG[tld] = true
end

local function Wrap(url)
	return LINK_COLOR .. "|H" .. PAYLOAD_PREFIX .. url .. "|h" .. url .. "|h|r"
end

local function HostTld(host)
	if host == "" or #host > 253 then
		return nil
	end
	if find(host, "[^%w%.%-]") or find(host, "^[%.%-]") or find(host, "[%.%-]$") or find(host, "%.%.") then
		return nil
	end
	local last, count = nil, 0
	for label in gmatch(host, "[^%.]+") do
		if find(label, "^%-") or find(label, "%-$") then
			return nil
		end
		last = label
		count = count + 1
	end
	if count < 2 then
		return nil
	end
	return lower(last)
end

local function IsIPv4(host)
	local a, b, c, d = match(host, "^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
	if not a then
		return false
	end
	for _, octet in ipairs({ a, b, c, d }) do
		if #octet > 3 or tonumber(octet) > 255 then
			return false
		end
	end
	return true
end

local function IsUrl(core)
	local low = lower(core)

	if find(low, "^https?://") then
		return find(core, "^%w", (find(core, "://", 1, true)) + 3) ~= nil
	end

	local hostport = match(core, "^([^/?#]*)")
	local rest = sub(core, #hostport + 1)
	local host, port = match(hostport, "^(.-):(%d+)$")
	if host then
		local n = tonumber(port)
		if not n or n < 1 or n > 65535 then
			return false
		end
	else
		host = hostport
	end

	if IsIPv4(host) then
		return true
	end

	local tld = HostTld(host)
	if not tld or not find(tld, "^%a%a+$") then
		return false
	end

	local lowHost = lower(host)
	if find(lowHost, "^www%.") then
		return true
	end
	if not TLDS[tld] then
		return false
	end
	if port or rest ~= "" then
		return true
	end
	return STRONG[tld] == true
end

local function Count(s, pattern)
	local _, n = gsub(s, pattern, "")
	return n
end

local function LinkToken(tok)
	local pre, core, post = match(tok, "^([\"'%(%[{<]*)(.-)([%.,;:!%?\"'%)%]}>]*)$")
	if not core or core == "" or not IsUrl(core) then
		return tok
	end
	while sub(post, 1, 1) == ")" and Count(core, "%(") > Count(core, "%)") do
		core = core .. ")"
		post = sub(post, 2)
	end
	return pre .. Wrap(core) .. post
end

local function ProcessPlain(seg, pipeBefore, pipeAfter)
	if seg == "" or not find(seg, ".", 1, true) then
		return seg
	end
	local last = #seg + 1
	return (gsub(seg, "()(%S+)()", function(s, tok, e)
		if (pipeBefore and s == 1) or (pipeAfter and e == last) then
			return tok
		end
		return LinkToken(tok)
	end))
end

local function Scan(text)
	local out, n = {}, 0
	local len = #text
	local i = 1
	local pipeBefore = false
	while i <= len do
		local p = find(text, "|", i, true)
		if not p then
			n = n + 1
			out[n] = ProcessPlain(sub(text, i), pipeBefore, false)
			break
		end
		local kind = sub(text, p + 1, p + 1)
		local pipeAfter = kind == "" or not find(BENIGN_ESCAPES, kind, 1, true)
		n = n + 1
		out[n] = ProcessPlain(sub(text, i, p - 1), pipeBefore, pipeAfter)

		local e
		if kind == "c" then
			if find(text, "^%x%x%x%x%x%x%x%x", p + 2) then
				e = p + 9
			else
				e = p + 1
			end
		elseif kind == "H" then
			local h1 = find(text, "|h", p + 2, true)
			local h2 = h1 and find(text, "|h", h1 + 2, true)
			e = h2 and (h2 + 1) or len
		elseif kind == "T" then
			local q = find(text, "|t", p + 2, true)
			e = q and (q + 1) or len
		elseif kind == "A" then
			local q = find(text, "|a", p + 2, true)
			e = q and (q + 1) or len
		elseif kind == "K" then
			local q = find(text, "|k", p + 2, true)
			e = q and (q + 1) or len
		else
			e = p + 1
		end
		if e > len then
			e = len
		end
		n = n + 1
		out[n] = sub(text, p, e)
		i = e + 1
		pipeBefore = pipeAfter
	end
	return table.concat(out)
end

function Links:Wrap(url)
	return Wrap(url)
end

function Links:Linkify(text)
	if type(text) ~= "string" or issecretvalue(text) or text == "" then
		return text
	end
	if not find(text, ".", 1, true) then
		return text
	end
	local ok, result = pcall(Scan, text)
	if ok and type(result) == "string" then
		return result
	end
	return text
end

function Links:IsOwnLink(link)
	if type(link) ~= "string" or issecretvalue(link) then
		return false
	end
	return sub(link, 1, #PAYLOAD_PREFIX) == PAYLOAD_PREFIX
end

local dialog

local function CreateDialog()
	local f = CreateFrame("Frame", "BullyChatURLDialog", UIParent)
	f:SetSize(420, 104)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:Hide()

	CreateFrame("Frame", nil, f, "DialogBorderTemplate")

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", f, "TOP", 0, -16)
	title:SetText(addonName)

	local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("BOTTOM", f, "BOTTOM", 0, 16)
	hint:SetText("Ctrl+C to copy, Escape or Enter to close")

	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -3)

	local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
	box:SetSize(366, 20)
	box:SetPoint("TOP", f, "TOP", 0, -42)
	box:SetAutoFocus(false)
	box:SetMaxLetters(0)
	f.editBox = box

	box:SetScript("OnEscapePressed", function()
		f:Hide()
	end)
	box:SetScript("OnEnterPressed", function()
		f:Hide()
	end)
	box:SetScript("OnTextChanged", function(self, userInput)
		if userInput and f.url then
			self:SetText(f.url)
			self:HighlightText()
		end
	end)
	box:SetScript("OnMouseUp", function(self)
		self:HighlightText()
	end)
	f:SetScript("OnMouseDown", function()
		box:SetFocus()
		box:HighlightText()
	end)
	return f
end

function Links:ShowDialog(url)
	if not dialog then
		dialog = CreateDialog()
	end
	dialog.url = url
	dialog:Show()
	local box = dialog.editBox
	box:SetText(url)
	box:SetFocus()
	box:HighlightText()
end

function Links:HandleClick(link, text, button, pane)
	if not self:IsOwnLink(link) then
		return false
	end
	local url = sub(link, #PAYLOAD_PREFIX + 1)
	if url == "" then
		return true
	end
	if IsShiftKeyDown() and ns.EditBox and ns.EditBox.InsertText then
		local ok, result = pcall(ns.EditBox.InsertText, ns.EditBox, url)
		if ok and result ~= false then
			return true
		end
	end
	self:ShowDialog(url)
	return true
end

local W = Wrap

local CASES = {
	{ "https url", "see https://www.wowhead.com/item=19019 now",
		"see " .. W("https://www.wowhead.com/item=19019") .. " now" },
	{ "www with trailing full stop", "go to www.example.com.",
		"go to " .. W("www.example.com") .. "." },
	{ "bare host with path", "try wowhead.com/spell=1 ok",
		"try " .. W("wowhead.com/spell=1") .. " ok" },
	{ "discord with path and bang", "join discord.gg/abc123!",
		"join " .. W("discord.gg/abc123") .. "!" },
	{ "ipv4 with port", "connect 192.168.1.10:8080 pls",
		"connect " .. W("192.168.1.10:8080") .. " pls" },
	{ "bare strong tld", "visit foo.com", "visit " .. W("foo.com") },
	{ "abbreviations", "e.g. this and i.e. that", "e.g. this and i.e. that" },
	{ "numbers and ellipsis", "I am lvl 60. Want 1.5 gold... or v1.2.3 maybe",
		"I am lvl 60. Want 1.5 gold... or v1.2.3 maybe" },
	{ "weak tld without path", "hello.it there", "hello.it there" },
	{ "email", "mail bob@foo.com", "mail bob@foo.com" },
	{ "bare scheme", "http:// nothing", "http:// nothing" },
	{ "inside an item link", "|cffa335ee|Hitem:19019::::::::60|h[foo.com/bar www.x.com]|h|r",
		"|cffa335ee|Hitem:19019::::::::60|h[foo.com/bar www.x.com]|h|r" },
	{ "colour code around url", "|cffff0000visit foo.com|r",
		"|cffff0000visit " .. W("foo.com") .. "|r" },
	{ "two urls", "a.com/x and https://b.org/y",
		W("a.com/x") .. " and " .. W("https://b.org/y") },
	{ "balanced parenthesis", "(https://en.wikipedia.org/wiki/Foo_(bar))",
		"(" .. W("https://en.wikipedia.org/wiki/Foo_(bar)") .. ")" },
	{ "pipe inside url", "http://a.com/x||y", "http://a.com/x||y" },
	{ "own link not wrapped twice", W("foo.com") .. " foo.com",
		W("foo.com") .. " " .. W("foo.com") },
	{ "player link then url", "|Hplayer:Bob|h[Bob]|h: visit foo.com",
		"|Hplayer:Bob|h[Bob]|h: visit " .. W("foo.com") },
	{ "uppercase scheme kept as typed", "HTTPS://Foo.com/A", W("HTTPS://Foo.com/A") },
	{ "empty", "", "" },
}

function Links:SelfTest()
	local pass, fail = 0, 0
	for _, case in ipairs(CASES) do
		local name, input, expected = case[1], case[2], case[3]
		local got = self:Linkify(input)
		if got == expected then
			pass = pass + 1
		else
			fail = fail + 1
			ns.Print(("Links FAIL (%s): got %q, expected %q"):format(name, tostring(got), expected))
		end
	end

	local url = "https://x.org/a?b=c#d"
	local link = Wrap(url)
	local payload = match(link, "|H([^|]*)|h")
	if payload and self:IsOwnLink(payload) and sub(payload, #PAYLOAD_PREFIX + 1) == url
		and not self:IsOwnLink("item:1") and not self:IsOwnLink(nil) then
		pass = pass + 1
	else
		fail = fail + 1
		ns.Print("Links FAIL (payload round trip)")
	end

	ns.Print(("Links self test: %d passed, %d failed"):format(pass, fail))
end
