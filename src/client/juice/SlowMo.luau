--!strict
-- The feel of time slowing down for a moment: the world drains of colour and blurs, as if holding its breath, then floods
-- back tinted in a colour. Only for show: nothing actually slows.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local Comfort = require("../state/Comfort")

local SlowMo = {}

local HOLD = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RELEASE = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BLUR = 10

local grade: ColorCorrectionEffect? = nil
local blur: BlurEffect? = nil
-- Only the latest one lets go.
local latest = 0

local function effects(): (ColorCorrectionEffect, BlurEffect)
	local made = grade
	if made == nil or made.Parent == nil then
		local new = Instance.new("ColorCorrectionEffect")
		new.Name = "RareMoment"
		new.Parent = Lighting
		made = new
		grade = new
	end
	local soft = blur
	if soft == nil or soft.Parent == nil then
		local new = Instance.new("BlurEffect")
		new.Name = "RareMoment"
		new.Size = 0
		new.Parent = Lighting
		soft = new
		blur = new
	end
	return made :: ColorCorrectionEffect, soft :: BlurEffect
end

-- Holds the world still for `seconds`, then lets it go with a wash of `color`. Returns at once.
function SlowMo.play(color: Color3, seconds: number)
	local made, soft = effects()
	latest += 1
	local mine = latest
	local reduced = Comfort.still() or not Comfort.freezes()
	TweenService:Create(made, HOLD, {
		Saturation = -0.75,
		Contrast = 0.18,
		TintColor = Color3.new(1, 1, 1):Lerp(color, 0.25),
	}):Play()
	if not reduced then
		TweenService:Create(soft, HOLD, { Size = BLUR }):Play()
	end
	task.delay(seconds, function()
		if mine ~= latest then
			return
		end
		made.Saturation = 0.5
		made.TintColor = Color3.new(1, 1, 1):Lerp(color, 0.4)
		made.Brightness = if reduced then 0 else 0.12
		TweenService:Create(made, RELEASE, {
			Saturation = 0,
			Contrast = 0,
			Brightness = 0,
			TintColor = Color3.new(1, 1, 1),
		}):Play()
		TweenService:Create(soft, RELEASE, { Size = 0 }):Play()
	end)
end

return SlowMo
