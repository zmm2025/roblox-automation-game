--!strict
--# selene: allow(mixed_table)
-- An item's own model, turning slowly in a frame, for showing it off big. Falls back to its icon when there's no model.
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
		part.Parent = model
	end
	local centre, extent = model:GetBoundingBox()
	local radius = extent.Magnitude / 2
	local distance = radius / math.tan(math.rad(FIELD_OF_VIEW / 2)) * 1.05

	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	Vide.effect(function()
		local angle = props.turn() * SPEED
		local from = CFrame.Angles(0, angle, 0) * CFrame.Angles(-TILT, 0, 0) * CFrame.new(0, 0, distance)
		camera.CFrame = CFrame.lookAt(centre.Position + from.Position, centre.Position)
	end)

	return New("ViewportFrame")(Props.forward(props, {
		Name = "ItemModel",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.size, props.size),
		CurrentCamera = camera,
		Ambient = Color3.fromRGB(190, 180, 225),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-0.6, -1, -0.4),
		camera,
		model,
		Props.children(props),
	}))
end
