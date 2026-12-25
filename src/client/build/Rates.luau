--!strict
-- What a building of the player's own is doing, for what its card says and what its next Level would change: so that both
-- go by the same rate, with the overcharge, an event and power in it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Facts = require(script.Parent.Facts)
local Preview = require(script.Parent.Preview)

local Rates = {}

-- The plot's speed for drills and machines, with what power adds.
function Rates.speed(preview: Preview.Preview?): number
	if preview == nil then
		return 1000
	end
	local plotIndex = preview.plotIndex
	return preview.world:speed(plotIndex) * (1000 + preview.world:power(plotIndex)) // 1000
end

-- The rock on a cell, if there is one.
function Rates.nodeAt(floor: number, x: number, z: number): any?
	local def = Content.floors[floor]
	for _, node in (if def then def.nodes else {}) :: { any } do
		if x >= node.x and x < node.x + Content.nodeSize and z >= node.z and z < node.z + Content.nodeSize then
			return node
		end
	end
	return nil
end

function Rates.of(preview: Preview.Preview, building: Preview.Building): Facts.Building
	local node = Rates.nodeAt(building.floor, building.x, building.z)
	return {
		typeId = building.typeId,
		tier = building.tier,
		speed = Rates.speed(preview),
		making = if building.id > 0 then preview.world:making(preview.plotIndex, building.id) else nil,
		digs = if node then node.item else nil,
		rich = if node then node.rich == true else nil,
	}
end

return Rates
