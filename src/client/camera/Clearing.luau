--!strict
-- How much is in the way of a camera shot: whatever a ray from the subject to the camera hits, and the parts that the
-- line passes through or close by, which rays can miss (decorations that aren't solid, or a subject inside something
-- such as the Core's intake). The layer title shot and the push in on a rare find both pick, of the ways they could
-- frame something, the one with the least in the way (see ShotChoice).

local Sight = require("./Sight")

local Clearing = {}

-- The decorations of a layer's caves near a point, which are only for show and so are often not solid.
function Clearing.caveParts(layer: number, near: Vector3, reach: number): { BasePart }
	local found: { BasePart } = {}
	local dressing = workspace:FindFirstChild("CaveProps")
	if dressing == nil then
		return found
	end
	for _, folder in dressing:GetChildren() do
		local name = folder.Name
		if name:sub(-#`Layer{layer}`) ~= `Layer{layer}` and name:sub(-#`Floor{layer}`) ~= `Floor{layer}` then
			continue
		end
		for _, part in folder:GetDescendants() do
			if
				part:IsA("BasePart")
				and part.Transparency < 0.6
				and (part.Position - near).Magnitude < reach + part.Size.Magnitude / 2
			then
				table.insert(found, part)
			end
		end
	end
	return found
end

-- The parts near a point that are big enough to hide something, other than those in `skip`: the Core, walls and rock.
function Clearing.nearParts(near: Vector3, reach: number, smallest: number, skip: { Instance }): { BasePart }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	local found: { BasePart } = {}
	for _, part in workspace:GetPartBoundsInRadius(near, reach, params) do
		if part.Transparency < 0.9 and math.max(part.Size.X, part.Size.Y, part.Size.Z) > smallest then
			table.insert(found, part)
		end
	end
	return found
end

-- How many things are in the way of seeing `target` from each of `eyes`, all told. A ray starts `skip` studs out from
-- the target, to miss the target itself and its glow.
function Clearing.count(
	target: Vector3,
	eyes: { Vector3 },
	params: RaycastParams,
	parts: { BasePart },
	margin: number,
	skip: number?
): number
	local count = 0
	for _, eye in eyes do
		local toward = eye - target
		if toward.Magnitude <= (skip or 0) then
			continue
		end
		local origin = target + toward.Unit * (skip or 0)
		if workspace:Raycast(origin, eye - origin, params) then
			count += 1
		end
		for _, part in parts do
			if Sight.meets(part.CFrame, part.Size, eye, origin, margin) then
				count += 1
			end
		end
	end
	return count
end

return Clearing
