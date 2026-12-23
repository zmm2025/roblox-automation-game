--!strict
-- Takes what is only there for playing out of the camera scenes on the Top Level, and puts it back after: the glowing
-- pad that rides home, a bare yellow square on the deck behind the Core Drill's crown. Only this client's look of it
-- changes, so for everyone else, and for the server, it is still there.

local PADS = { "RimSpawn" }

local ScenePads = {}

local hidden: { BasePart } = {}

function ScenePads.hide()
	local world = workspace:FindFirstChild("World")
	local shaft = world and world:FindFirstChild("Shaft")
	if shaft == nil then
		return
	end
	for _, name in PADS do
		local pad = shaft:FindFirstChild(name)
		if pad and pad:IsA("BasePart") then
			pad.LocalTransparencyModifier = 1
			table.insert(hidden, pad)
		end
	end
end

function ScenePads.show()
	for _, pad in hidden do
		pad.LocalTransparencyModifier = 0
	end
	table.clear(hidden)
end

return ScenePads
