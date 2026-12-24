--!strict
--# selene: allow(mixed_table)
-- A named icon: real art where there is some, and otherwise drawn from shapes (see Icons).
--   Icon { name = "coin", size = 48 }      Icon { name = "ore", size = 48, color = Color3 }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Atlas = require(ReplicatedStorage.Shared.Icons)
local Icons = require("../Icons")
local New = require("../New")
local Props = require("../Props")
local Theme = require("../Theme")
local Vide = require(ReplicatedStorage.Packages.Vide)

export type Props = {
	-- An icon from Icons, or an item or building id.
	name: string | () -> string,
	size: number,
	-- Replaces the main colour of an icon drawn from shapes.
	color: (Color3 | () -> Color3)?,
	-- Tints an icon from the art, such as the white cargo_channel_dot. Can change.
	imageColor: (Color3 | () -> Color3)?,
	[any]: any,
}

local OUTLINE = Icons.OUTLINE / 100 -- of the icon's size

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

-- A ring is an empty circle with a stroke inside its edge.
local function ringStroke(color: Color3, thickness: number): any
	return New("UIStroke")({
		Color = color,
		Thickness = thickness,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		ZIndex = 2,
	})
end

-- Names that go by another one in the art.
local ART: { [string]: string } = {
	book = "codex",
	gem = "gem_rare",
	bolt = "power",
	circle = "mark_circle",
	triangle = "mark_triangle",
	diamond = "mark_diamond",
	hexagon = "mark_hexagon",
	star = "mark_star",
	burst = "mark_burst",
	heart = "mark_heart",
}
-- Art drawn in greys, so it takes the colour it's given (white becomes that colour exactly), or else its own from Icons.
local TINTED: { [string]: boolean } = {
	sparkle = true,
	mark_circle = true,
	mark_triangle = true,
	mark_diamond = true,
	mark_hexagon = true,
	mark_star = true,
	mark_burst = true,
	mark_heart = true,
}

-- The art leaves a little room around itself, so it's drawn this much bigger than the icon's box.
local ART_SCALE = 1.12

local function picture(name: string, tint: (Color3 | () -> Color3)?): any
	local art = Atlas.get(name)
	-- Centres what the art draws, not the square it's drawn in: some art sits off the middle of its square.
	local off = Atlas.offCentre(name) * ART_SCALE
	return New("ImageLabel")({
		Name = "Picture",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5 - off.X, 0.5 - off.Y),
		Size = UDim2.fromScale(ART_SCALE, ART_SCALE),
		Image = art.Image,
		ImageRectOffset = art.ImageRectOffset,
		ImageRectSize = art.ImageRectSize,
		ImageColor3 = tint or Color3.new(1, 1, 1),
		ScaleType = Enum.ScaleType.Fit,
	})
end

local function draw(name: string, size: number, color: Color3?, tint: (Color3 | () -> Color3)?): any
	local art = ART[name] or name
	if TINTED[art] and Atlas.has(art) then
		return picture(art, color or tint or Icons.colorOf(name))
	end
	if color == nil and Atlas.has(art) then
		return picture(art, tint)
	end
	-- A small mark in the outline's own colour needs no line to set it apart, and a thick one would only fill in its gaps:
	-- the cross on a tip would be a blot.
	local least = if color == Theme.colors.ink then 0 else Icons.LEAST_OUTLINE
	local outline = math.max(size * OUTLINE, least)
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
			local inner = { ringStroke(Theme.colors.ink, thickness + outline) }
			table.insert(outlines, shapeFrame(shape, Theme.colors.ink, outline, inner))
			table.insert(fills, shapeFrame(shape, shape.color, 0, { ringStroke(shape.color, thickness) }))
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
	local color = props.color
	local drawing: any
	if type(name) == "function" or type(color) == "function" then
		-- Drawn again only when the name or colour is another one, not each time what it is worked out from changes:
		-- drawing makes new Instances.
		local currentName = Vide.derive(function(): string
			return if type(name) == "function" then name() else name
		end)
		local currentColor = Vide.derive(function(): Color3?
			return if type(color) == "function" then color() else color
		end)
		drawing = function()
			return draw(currentName(), props.size, currentColor(), props.imageColor)
		end
	else
		drawing = draw(name, props.size, color, props.imageColor)
	end
	return New("Frame")(Props.forward(props, {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.size, props.size),
		drawing,
		Props.children(props),
	}))
end
