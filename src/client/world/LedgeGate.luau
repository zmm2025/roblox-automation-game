--!strict
-- Lets the local player fall through the public ledges of layers they haven't opened, so a dive down the shaft goes on
-- to the pool instead of landing them on a locked walkway. The player's own client moves their character, so turning
-- collision off here only changes things for them. The server still puts back anyone it finds there (see Sealed).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sealed = require(ReplicatedStorage.Shared.rules.Sealed)
local Store = require("../state/Store")
local Vide = require(ReplicatedStorage.Packages.Vide)
local WorldConfig = require(ReplicatedStorage.Shared.WorldConfig)

local LedgeGate = {}

local function gate(part: Instance, unlocked: number)
	local layer = part:GetAttribute("Layer")
	if part:IsA("BasePart") and typeof(layer) == "number" then
		part.CanCollide = Sealed.ledgeOpen(layer, unlocked)
	end
end

function LedgeGate.start()
	local tag = WorldConfig.LEDGE_TAG
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
		gate(part, Vide.untrack(Store.deepestFloor))
	end)
	Vide.root(function()
		Vide.effect(function()
			local unlocked = Store.deepestFloor()
			for _, part in CollectionService:GetTagged(tag) do
				gate(part, unlocked)
			end
		end)
	end)
end

return LedgeGate
