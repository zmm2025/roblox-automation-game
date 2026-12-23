--!strict
-- The boxes that a plot's buildings stand in, floor by floor, for finding the building under the pointer every frame
-- without going through the whole plot. They are worked out again when the plot's version goes up, which it does with
-- every building drawn or taken down, and otherwise kept. No Roblox APIs, so the tests run it under Lune.

-- In studs from the floor's north-west corner, on its surface: `x0` to `x1` east and `z0` to `z1` south.
export type Box = { x0: number, z0: number, x1: number, z1: number, height: number, building: any }

export type Footprints = { version: number, floors: { [number]: { Box } } }

local Footprints = {}

local NONE: { Box } = table.freeze({})

function Footprints.new(): Footprints
	return { version = -1, floors = {} }
end

-- The boxes on a floor. `buildings` is every building of the plot at `version`, each with its `floor`, and `boxOf` works
-- out the box of one.
function Footprints.on(
	self: Footprints,
	floor: number,
	version: number,
	buildings: { [number]: any },
	boxOf: (building: any) -> Box
): { Box }
	if self.version ~= version then
		self.version = version
		table.clear(self.floors)
		for _, building in buildings do
			local list = self.floors[building.floor]
			if list == nil then
				list = {}
				self.floors[building.floor] = list
			end
			table.insert(list, boxOf(building))
		end
	end
	return self.floors[floor] or NONE
end

return Footprints
