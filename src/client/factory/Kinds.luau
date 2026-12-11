--!strict
-- What each type of building is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Content = require(ReplicatedStorage.Shared.content.Content)
local Grid = require(ReplicatedStorage.Shared.sim.Grid)
local Types = require(ReplicatedStorage.Shared.sim.Types)

local Kinds = {
	def = {} :: { [string]: Types.BuildingDef },
	-- The kind of each type, with the Core too.
	of = { core = "seller" } :: { [string]: string },
}

for _, def in Content.buildings do
	Kinds.def[def.id] = def
	Kinds.of[def.id] = def.kind
end

-- The cells a building covers, east to west and north to south.
function Kinds.size(typeId: string, rot: number): (number, number)
	local def = Kinds.def[typeId]
	if def == nil then
		return Content.core.width, Content.core.depth
	end
	return Grid.size(def.width, def.depth, rot)
end

return Kinds
