--!strict
-- Marks a frame whose icons are meant to lie over each other any way they fall, such as the coins in the Offline Vault.
-- `align` (tools/studio) then doesn't expect them to share centre lines. Anything else about them is still a fault,
-- such as one that draws past the edge of what they are on.
--   New("Frame")({ Name = "Pile", Heap.mark(), coins })

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage.Packages.Vide)

local Heap = {}

-- The tag, for the measuring script.
Heap.TAG = "Heap"

function Heap.mark(): any
	return Vide.action(function(instance)
		CollectionService:AddTag(instance, Heap.TAG)
	end)
end

return Heap
