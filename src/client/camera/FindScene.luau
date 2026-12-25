--!strict
-- What stands around a rare find that the camera is about to go to, for FindShot: the boxes of the buildings on its
-- floor, those of the Core, and the rock, in the plot's own space.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Clearing = require(script.Parent.Clearing)
local FindShot = require(script.Parent.FindShot)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local FindScene = {}

-- Parts no bigger than this can't hide much, and neither can what is no higher than the belts.
local SMALL_STUDS = 2.2
local LOW_STUDS = 1.5
-- What the floor's decorations and rocks are in, beside its buildings, and the buildings that are no higher than that but
-- for a slope up to a Bridge: there can be thousands.
local PROPS = "Props"
local FLAT = "belt"

local function half(size: Vector3, x: number, y: number, z: number): number
	return (math.abs(x) * size.X + math.abs(y) * size.Y + math.abs(z) * size.Z) / 2
end

-- The box around a part, along the axes of `origin`.
local function boxOf(origin: CFrame, part: BasePart): FindShot.Box
	local frame, size = origin:ToObjectSpace(part.CFrame), part.Size
	local at, right, up, back = frame.Position, frame.XVector, frame.YVector, frame.ZVector
	local x = half(size, right.X, up.X, back.X)
	local y = half(size, right.Y, up.Y, back.Y)
	local z = half(size, right.Z, up.Z, back.Z)
	return { x0 = at.X - x, y0 = at.Y - y, z0 = at.Z - z, x1 = at.X + x, y1 = at.Y + y, z1 = at.Z + z }
end

local function counts(part: Instance): boolean
	return part:IsA("BasePart")
		and part.Transparency < 0.9
		and math.max(part.Size.X, part.Size.Y, part.Size.Z) > SMALL_STUDS
end

-- Everything within `reach` studs of `middle` on a floor, but for what is in `skip`.
function FindScene.around(
	plotIndex: number,
	floor: number,
	middle: Vector3,
	reach: number,
	skip: { Instance }
): FindShot.Scene
	local scene: FindShot.Scene = { buildings = {}, loose = {} }
	local origin = WorldConfig.floorOrigin(plotIndex, floor)

	local factories = workspace:FindFirstChild("Factories")
	local plot = factories and factories:FindFirstChild(`Plot{plotIndex}`)
	local level = plot and plot:FindFirstChild(`Floor{floor}`)
	for _, child in if level then level:GetChildren() else {} do
		if child.Name == FLAT then
			continue
		end
		local boxes: { FindShot.Box } = {}
		for _, part in child:GetDescendants() do
			if counts(part) then
				local one = part :: BasePart
				if (one.Position - middle).Magnitude < reach + one.Size.Magnitude / 2 then
					local box = boxOf(origin, one)
					if box.y1 > LOW_STUDS then
						table.insert(boxes, box)
					end
				end
			end
		end
		if child.Name == PROPS then
			table.move(boxes, 1, #boxes, #scene.loose + 1, scene.loose)
		elseif #boxes > 0 then
			table.insert(scene.buildings, boxes)
		end
	end

	-- The Core's parts are together with the rest of the world's.
	local core: { FindShot.Box } = {}
	for _, part in Clearing.nearParts(middle, reach, SMALL_STUDS, skip) do
		local box = boxOf(origin, part)
		if box.y1 <= LOW_STUDS then
			continue
		end
		local x, z = (box.x0 + box.x1) / 2 // WorldConfig.CELL, (box.z0 + box.z1) / 2 // WorldConfig.CELL
		table.insert(if WorldConfig.inRect(WorldConfig.CORE, x, z) then core else scene.loose, box)
	end
	if #core > 0 then
		table.insert(scene.buildings, core)
	end
	return scene
end

return FindScene
