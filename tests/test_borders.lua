Test("a border waits to tile its edges until its size is readable", function()
	Load()
	local tiled = 0
	BackdropTemplateMixin = {
		SetupTextureCoordinates = function()
			tiled = tiled + 1
		end
	}
	local target = CreateFrame("Frame")
	target.IsObjectType = function()
		return true
	end
	local overlay = Addon().Borders:Draw({}, target, "input", "Interface\\Buttons\\WHITE8X8", 3, {r = 1, g = 1, b = 1})
	overlay.backdropInfo = {edgeSize = 3}
	local width = Secret()
	overlay.GetSize = function()
		return width, 20
	end
	overlay:SetupTextureCoordinates()
	Is(tiled, 0)
	Is(overlay.bullyCoordsPending, true)
	width = 200
	overlay:GetScript("OnShow")(overlay)
	Is(tiled, 1)
	Is(rawget(overlay, "bullyCoordsPending"), nil)
	overlay:GetScript("OnShow")(overlay)
	Is(tiled, 1)
end)
