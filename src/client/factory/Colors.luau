--!strict
-- Colours out of "#rrggbb".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local Colors = {}

local plain: { [string]: Color3 } = {}

function Colors.of(hex: string): Color3
	local known = plain[hex]
	if known then
		return known
	end
	local color = Color3.fromHex(hex)
	plain[hex] = color
	return color
end

function Colors.scale(color: Color3, brightness: number): Color3
	return Color3.new(color.R * brightness, color.G * brightness, color.B * brightness)
end

-- A colour for a Neon part.
function Colors.glow(hex: string): Color3
	return Colors.scale(Colors.of(hex), Visuals.glowBrightness)
end

return Colors
