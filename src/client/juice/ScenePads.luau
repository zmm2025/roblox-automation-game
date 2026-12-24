--!strict
-- Takes what is only there for playing out of the camera scenes on the Top Level, and puts it back after: the glowing
-- pad that rides home, on the deck behind the Core Drill's crown, with everything inside it. The buttons over the pads
-- hide themselves (see Signs). Only this client's look of it changes, so for everyone else, and for the server, it is still there.

local PADS = { "RimSpawn" }

local ScenePads = {}

local hidden: { BasePart } = {}
local lights: { Light } = {}

local function take(part: Instance)
	if part:IsA("BasePart") then
		part.LocalTransparencyModifier = 1
		table.insert(hidden, part)
	elseif part:IsA("Light") and part.Enabled then
		part.Enabled = false
		table.insert(lights, part)
	end
end

function ScenePads.hide()
	local world = workspace:FindFirstChild("World")
	local shaft = world and world:FindFirstChild("Shaft")
	if shaft == nil then
		return
	end
	for _, name in PADS do
		local pad = shaft:FindFirstChild(name)
		if pad then
			take(pad)
			for _, inside in pad:GetDescendants() do
				take(inside)
			end
		end
	end
end

function ScenePads.show()
	for _, pad in hidden do
		pad.LocalTransparencyModifier = 0
	end
	table.clear(hidden)
	for _, light in lights do
		light.Enabled = true
	end
	table.clear(lights)
end

return ScenePads
