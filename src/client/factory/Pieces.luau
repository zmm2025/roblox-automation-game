--!strict
-- The parts that models are made of, and simple parts made here to go with them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require(ReplicatedStorage.Shared.Assets)

export type Piece = {
	-- The one to copy.
	part: BasePart,
	-- From the model's pivot.
	offset: CFrame,
	size: Vector3,
	-- "Body", "Glow", "Spin" or "Bob".
	role: string,
}

local Pieces = {}

local models: { [string]: { Piece } } = {}

-- A model's parts, with the body first.
function Pieces.of(name: string): { Piece }
	local pieces = models[name]
	if pieces then
		return pieces
	end
	local model = Assets.model(name)
	local pivot = model:GetPivot()
	local list: { Piece } = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local role = part:GetAttribute("Role") :: string? or "Body"
			local piece = { part = part, offset = pivot:ToObjectSpace(part.CFrame), size = part.Size, role = role }
			table.insert(list, if role == "Body" then 1 else #list + 1, piece)
		end
	end
	models[name] = list
	return list
end

-- A part for show.
function Pieces.block(size: Vector3, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	Pieces.still(part, color, material)
	part.Size = size
	return part
end

-- Sets a part up so that nothing can touch it or hit it.
function Pieces.still(part: BasePart, color: Color3, material: Enum.Material?)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	-- So that pointing at it in a Studio playtest doesn't draw Studio's own selection box round it.
	part.Locked = true
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
end

return Pieces
