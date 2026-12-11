--!strict
-- Puts copies of the 3D models in the world as loose parts, sized, coloured and ready to stand still.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayerPalettes = require(ReplicatedStorage.Shared.LayerPalettes)
local Visuals = require(ReplicatedStorage.Shared.content.Visuals)

local models = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Models")

export type Colors = {
	rock: Color3,
	wall: Color3,
	floor: Color3,
	glow: Color3,
	accent: Color3,
	accent2: Color3,
}

export type Options = {
	-- Goes in front of the parts' names.
	name: string?,
	scale: Vector3?,
	-- For the parts the game colours.
	tint: Color3?,
	-- Instead of the model's own. Dimmed, as theirs are.
	glow: Color3?,
	-- Whether the body can be stood on and walked into. It counts as a box.
	solid: boolean?,
	shadow: boolean?,
}

local Kit = {}

local palettes: { Colors } = {}
for layer, palette in LayerPalettes do
	palettes[layer] = {
		rock = Color3.fromHex(palette.rock),
		wall = Color3.fromHex(palette.wall),
		floor = Color3.fromHex(palette.floor),
		glow = Color3.fromHex(palette.glow),
		accent = Color3.fromHex(palette.accent),
		accent2 = Color3.fromHex(palette.accent2),
	}
end

-- A layer's palette.
function Kit.colors(layer: number): Colors
	return palettes[layer]
end

-- A layer's rock, from its darkest at 0 to its lightest at 1.
function Kit.rock(layer: number, shade: number): Color3
	local colors = palettes[layer]
	return colors.rock:Lerp(colors.wall, shade)
end

-- Adds a model's parts to `parent` and returns them by name, such as "Body", "Tint", "Glow", "Spin" or "Bob", after
-- options.name.
function Kit.place(parent: Instance, model: string, at: CFrame, options: Options?): { [string]: BasePart }
	local settings: Options = options or {}
	local scale = settings.scale or Vector3.one
	local prefix = settings.name or ""
	local template = models:FindFirstChild(model)
	if not template then
		error(`There is no model called "{model}".`, 2)
	end
	local placed: { [string]: BasePart } = {}
	for _, original in template:GetChildren() do
		if original:IsA("BasePart") then
			local part = original:Clone()
			local role = part:GetAttribute("Role")
			part.Name = prefix .. original.Name
			part.Size = original.Size * scale
			part.PivotOffset = original.PivotOffset.Rotation + original.PivotOffset.Position * scale
			part.CFrame = at * (original.CFrame.Rotation + original.CFrame.Position * scale)
			part.CastShadow = settings.shadow == true and original.CastShadow
			if role == "Tint" and settings.tint then
				part.Color = settings.tint
			elseif role == "Glow" and settings.glow then
				local level = Visuals.glowBrightness
				local glow = settings.glow
				part.Color = Color3.new(glow.R * level, glow.G * level, glow.B * level)
			end
			if role == "Bob" then
				-- How far it slides grows with it.
				for _, name in { "BobMin", "BobMax" } do
					local studs: any = part:GetAttribute(name)
					if type(studs) == "number" then
						part:SetAttribute(name, studs * scale.Y)
					end
				end
			end
			if settings.solid and (role == "Body" or role == "Tint") then
				part.CanCollide = true
				part.CanQuery = true
			end
			part.Parent = parent
			placed[part.Name] = part
		end
	end
	return placed
end

return Kit
