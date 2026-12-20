--!strict
--# selene: allow(mixed_table)
-- The layers solid shapes are made of. They're children for any Frame or button:
--   New "Frame" { BackgroundColor3 = white, Shape.corner(14), Shape.fill(Theme.fills.gold), Shape.outline(3) }

local New = require("../New")
local Theme = require("../Theme")

local Shape = {}

function Shape.corner(radius: number): any
	return New("UICorner")({
		CornerRadius = if radius >= Theme.radius.round then UDim.new(1, 0) else UDim.new(0, radius),
	})
end

-- A top-to-bottom gradient. The shape's own colour must be white.
function Shape.fill(fill: Theme.Fill | () -> Theme.Fill): any
	local color: any
	if type(fill) == "function" then
		color = function()
			local from = fill()
			return ColorSequence.new(from.top, from.bottom)
		end
	else
		color = ColorSequence.new(fill.top, fill.bottom)
	end
	return New("UIGradient")({ Rotation = 90, Color = color })
end

function Shape.outline(thickness: number, color: (Color3 | () -> Color3)?): any
	return New("UIStroke")({
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color or Theme.colors.ink,
		Thickness = thickness,
	})
end

-- A light edge just inside the shape, brightest at the top, so it looks raised. It goes over what is drawn in the
-- shape unless given a lower `zIndex`: a shape whose children reach its edge, such as a window's title bar and the
-- icon and close button that stand out of it, keeps it under them.
function Shape.bevel(radius: number, strength: number?, zIndex: number?): any
	return New("Frame")({
		Name = "Bevel",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex or 5,
		Shape.corner(radius),
		New("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
			Color = Theme.colors.white,
			Thickness = 2,
			New("UIGradient")({
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1 - (strength or 0.6)),
					NumberSequenceKeypoint.new(0.5, 0.95),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		}),
	})
end

-- A soft shine across the top half.
function Shape.gloss(radius: number): any
	return New("Frame")({
		Name = "Gloss",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.new(1, -9, 0.4, 0),
		BackgroundColor3 = Theme.colors.white,
		Shape.corner(math.max(radius - 4, 4)),
		New("UIGradient")({ Rotation = 90, Transparency = NumberSequence.new(0.6, 0.9) }),
	})
end

return Shape
