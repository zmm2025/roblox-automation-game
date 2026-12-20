--!strict
--# selene: allow(mixed_table)
-- An item's own model, turning slowly in a frame, for showing it off big. Falls back to its icon when there's no model.
-- It's lit like its icon: one strong light from the upper left of the viewer, which stays put while the model turns, and
-- little ambient light, so every face is shaded. Glowing parts are drawn as plain colour here, as a neon part would show
-- as one flat shape.
--   ItemModel { item = "sunstone_bar", size = 150, turn = seconds }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require(ReplicatedStorage.Shared.Assets)
local Colors = require(script.Parent.Parent.Parent.factory.Colors)
local Icon = require("./Icon")
local New = require("../New")
local Pieces = require(script.Parent.Parent.Parent.factory.Pieces)
local Props = require("../Props")
local Vide = require(ReplicatedStorage.Packages.Vide)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

export type Props = {
	item: string,
	size: number,
	-- Seconds, going up; it turns with them.
	turn: () -> number,
	[any]: any,
}

-- Radians a second, and how far down the camera looks.
local SPEED = 0.9
local TILT = math.rad(18)
local FIELD_OF_VIEW = 32

local function colorOf(art: Visuals.Item, piece: Pieces.Piece): Color3
	local color = piece.part.Color
	if piece.role == "Glow" and art.tint then
		return Colors.glow(art.tint)
	elseif piece.role == "Glow" and art.glow then
		return Colors.scale(color, art.glow / Visuals.glowBrightness)
	end
	return color
end

return function(props: Props): any
	local art = Visuals.items[props.item]
	if art == nil or not Assets.has(art.model) then
		return Icon({ name = props.item, size = props.size })
	end

	local model = Instance.new("Model")
	for _, piece in Pieces.of(art.model) do
		local part = piece.part:Clone()
		for _, child in part:GetChildren() do
			if not child:IsA("DataModelMesh") then
				child:Destroy()
			end
		end
		part.Anchored = true
		part.CFrame = piece.offset
		part.Color = colorOf(art, piece)
		if part.Material == Enum.Material.Neon or part.Material == Enum.Material.ForceField then
			-- Neon brightens a colour as it glows; plain, it needs that brightness put back to look like its tile.
			part.Material = Enum.Material.SmoothPlastic
			local color, lift = part.Color, 1 / Visuals.glowBrightness
			part.Color = Color3.new(
				math.min(color.R * lift, 1),
				math.min(color.G * lift, 1),
				math.min(color.B * lift, 1)
			)
		end
		part.Parent = model
	end
	local centre, extent = model:GetBoundingBox()
	local radius = extent.Magnitude / 2
	local distance = radius / math.tan(math.rad(FIELD_OF_VIEW / 2)) * 1.05
	-- Each part's place, from the middle, to turn about it.
	local rest: { [BasePart]: CFrame } = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			rest[part] = centre:ToObjectSpace(part.CFrame)
		end
	end

	-- The camera stays put, looking a little down on it, and the model turns.
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	camera.CFrame = CFrame.lookAt((CFrame.Angles(-TILT, 0, 0) * CFrame.new(0, 0, distance)).Position, Vector3.zero)
	Vide.effect(function()
		local turned = CFrame.Angles(0, props.turn() * SPEED, 0)
		for part, offset in rest do
			part.CFrame = turned * offset
		end
	end)

	return New("ViewportFrame")(Props.forward(props, {
		Name = "ItemModel",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.size, props.size),
		CurrentCamera = camera,
		-- The light comes from up and to the left of the viewer, as on the icons.
		Ambient = Color3.fromRGB(140, 135, 150),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(0.7, -1, -0.6),
		camera,
		model,
		Props.children(props),
	}))
end
