--!strict
--# selene: allow(mixed_table)
-- A named icon. Drawn from shapes for now (see Icons); real art can replace the inside of this without changing how
-- it's used.
--   Icon { name = "coin", size = 48 }      Icon { name = "ore", size = 48, color = Color3 }

local Icons = require("../Icons")
local New = require("../New")
local Props = require("../Props")
local Theme = require("../Theme")

export type Props = {
	-- An icon from Icons, or an item or building id.
	name: string | () -> string,
	size: number,
	-- Replaces the icon's main colour.
	color: Color3?,
	[any]: any,
}

local OUTLINE = 0.06 -- of the icon's size

local function shapeFrame(shape: Icons.Shape, color: Color3, outline: number, children: { any }): any
	local isRing = shape.kind == "ring"
	return New("Frame")({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(shape.x / 100, shape.y / 100),
		Size = UDim2.fromScale(shape.width / 100, shape.height / 100),
		Rotation = shape.rotation,
		BackgroundColor3 = color,
		BackgroundTransparency = if isRing then 1 else 0,
		New("UICorner")({ CornerRadius = UDim.new(shape.corner, 0) }),
		if outline > 0 then New("UIStroke")({ Color = color, Thickness = outline }) else nil,
		children,
	})
end

-- A ring is an empty circle with a stroke inside its edge. `sweep` below 1 leaves a gap.
local function ringStroke(shape: Icons.Shape, color: Color3, thickness: number): any
	local sweep = shape.sweep or 1
	return New("UIStroke")({
		Color = color,
		Thickness = thickness,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		ZIndex = 2,
		if sweep < 1
			then New("UIGradient")({
				Type = Enum.GradientType.Conical,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(sweep, 0),
					NumberSequenceKeypoint.new(math.min(sweep + 0.001, 0.999), 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			})
			else nil,
	})
end

local function draw(name: string, size: number, color: Color3?): any
	local outline = math.max(size * OUTLINE, 1.5)
	local outlines, fills = {}, {}
	for _, shape in Icons.get(name, color) do
		if shape.kind == "text" then
			table.insert(
				fills,
				New("TextLabel")({
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(shape.x / 100, shape.y / 100),
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					FontFace = Theme.fonts.display,
					Text = shape.text or "",
					TextColor3 = shape.color,
					TextSize = size * shape.height / 100,
					New("UIStroke")({ Color = Theme.colors.ink, Thickness = outline * 0.8 }),
				})
			)
		elseif shape.kind == "ring" then
			local thickness = size * (shape.thickness or 12) / 100
			table.insert(
				outlines,
				shapeFrame(
					shape,
					Theme.colors.ink,
					if shape.sweep then 0 else outline,
					{ ringStroke(shape, Theme.colors.ink, thickness + outline) }
				)
			)
			table.insert(fills, shapeFrame(shape, shape.color, 0, { ringStroke(shape, shape.color, thickness) }))
		else
			table.insert(outlines, shapeFrame(shape, Theme.colors.ink, outline, {}))
			table.insert(fills, shapeFrame(shape, shape.color, 0, {}))
		end
	end

	-- Every outline goes behind every fill, so the icon is outlined as one shape.
	return {
		New("Frame")({ Name = "Outline", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), outlines }),
		New("Frame")({ Name = "Fill", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, fills }),
	}
end

return function(props: Props): any
	local name = props.name
	return New("Frame")(Props.forward(props, {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.size, props.size),
		if type(name) == "function"
			then function()
				return draw(name(), props.size, props.color)
			end
			else draw(name, props.size, props.color),
	}))
end
