--!strict
-- Marks a word or an icon, or a frame of them, that is meant to stand over the edge of the button, card or panel it is
-- on. Anything else that draws past that edge is a fault, which `align` lists (tools/studio). What has a fill of its
-- own, such as a count badge or a keycap, needs no mark: its words are on it, not on what it stands over.
--   Icon { name = "crown", OverEdge.mark() }

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage.Packages.Vide)

local OverEdge = {}

-- The tag, for the measuring script.
OverEdge.TAG = "OverEdge"

function OverEdge.mark(): any
	return Vide.action(function(instance)
		CollectionService:AddTag(instance, OverEdge.TAG)
	end)
end

return OverEdge
