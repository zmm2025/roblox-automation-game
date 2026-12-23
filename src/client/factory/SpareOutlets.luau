--!strict
-- A machine's way out that nothing takes from shows only in build mode, as a place a Belt could go. Outside it, the
-- way out is shut, with no arrow, so a machine that works never looks like it is missing a Belt. Mouths tags these.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Mouths = require(script.Parent.Mouths)
local Store = require("../state/Store")
local FrameProbe = require("../FrameProbe")

local SpareOutlets = {}

local shown = false

-- Opens or shuts each spare way out of a model that has just been made, for whether build mode is on.
function SpareOutlets.settle(model: Model)
	for _, part in model:GetChildren() do
		if CollectionService:HasTag(part, Mouths.SPARE) then
			Mouths.setOpen(model, part:GetAttribute("OpeningSlot") :: string, shown)
		end
	end
end

function SpareOutlets.start()
	RunService.Heartbeat:Connect(FrameProbe.wrap("factory.SpareOutlets", function()
		local wanted = Store.buildActive()
		if wanted == shown then
			return
		end
		shown = wanted
		for _, part in CollectionService:GetTagged(Mouths.SPARE) do
			local model = part.Parent
			if model and model:IsA("Model") then
				Mouths.setOpen(model, part:GetAttribute("OpeningSlot") :: string, shown)
			end
		end
	end))
end

return SpareOutlets
