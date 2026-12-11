--!strict
-- The primitives the world is built from. Everything is anchored. Decorations don't collide or show up in raycasts;
-- `solid` parts do both.

local Shapes = {}

export type Look = {
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	-- Walkable, and hit by raycasts.
	solid: boolean?,
	shadow: boolean?,
	name: string?,
}

local function finish<T>(part: T & BasePart, parent: Instance, cframe: CFrame, size: Vector3, look: Look): T & BasePart
	local solid = look.solid == true
	part.Name = look.name or "Part"
	part.Anchored = true
	part.CanCollide = solid
	part.CanQuery = solid
	part.CanTouch = false
	part.CastShadow = look.shadow == true
	part.Color = look.color
	part.Material = look.material or Enum.Material.SmoothPlastic
	part.Transparency = look.transparency or 0
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

function Shapes.block(parent: Instance, cframe: CFrame, size: Vector3, look: Look): Part
	local part = Instance.new("Part")
	finish(part, parent, cframe, size, look)
	return part
end

-- Slopes up towards +z.
function Shapes.wedge(parent: Instance, cframe: CFrame, size: Vector3, look: Look): WedgePart
	local part = Instance.new("WedgePart")
	finish(part, parent, cframe, size, look)
	return part
end

function Shapes.ball(parent: Instance, position: Vector3, diameter: number, look: Look): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	finish(part, parent, CFrame.new(position), Vector3.one * diameter, look)
	return part
end

-- A cylinder whose axis is the CFrame's y axis.
function Shapes.cylinder(parent: Instance, cframe: CFrame, diameter: number, height: number, look: Look): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	finish(part, parent, cframe * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(height, diameter, diameter), look)
	return part
end

-- A squashed sphere.
function Shapes.dome(parent: Instance, cframe: CFrame, size: Vector3, look: Look): Part
	local part = Instance.new("Part")
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	finish(part, parent, cframe, size, look)
	return part
end

-- A pointed spike growing out of `base` along `direction`.
function Shapes.spike(
	parent: Instance,
	base: Vector3,
	direction: Vector3,
	width: number,
	length: number,
	spin: number,
	look: Look
): CornerWedgePart
	local part = Instance.new("CornerWedgePart")
	local upright = CFrame.new(base) * CFrame.fromRotationBetweenVectors(Vector3.yAxis, direction.Unit)
	finish(
		part,
		parent,
		upright * CFrame.Angles(0, spin, 0) * CFrame.new(0, length / 2, 0),
		Vector3.new(width, length, width),
		look
	)
	return part
end

function Shapes.light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

return Shapes
