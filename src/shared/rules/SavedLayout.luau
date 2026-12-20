--!strict
-- A plot's buildings, made small enough to save. Everything in it is an id or a plain number, so it still makes sense
-- after the content tables change.

local Catalog = require("../sim/Catalog")
local Lookup = require("./Lookup")
local Types = require("../sim/Types")

-- typeId, x, z, rot, tier, and last its setting, unless that is 0: a sorter's filter, or else a config. A paused
-- building has its setting, 0 or not, and then 1.
export type Building = { any }

-- The buildings on each floor, in the order they were placed. Plain data, to be saved as it is.
export type Floors = { { Building } }

local SavedLayout = {}

-- Takes what world:layout returns.
function SavedLayout.pack(layout: { Types.LayoutBuilding }): Floors
	local floors: Floors = {}
	for _, entry in layout do
		-- Without gaps, which can't be saved.
		for floor = #floors + 1, entry.floor do
			floors[floor] = {}
		end
		local building: Building = { entry.typeId, entry.x, entry.z, entry.rot, entry.tier or 1 }
		local setting: any = entry.filter or entry.config or 0
		if setting ~= 0 or entry.paused then
			table.insert(building, setting)
		end
		if entry.paused then
			table.insert(building, 1)
		end
		table.insert(floors[entry.floor], building)
	end
	return floors
end

local function isWhole(value: unknown, least: number): boolean
	return type(value) == "number" and value % 1 == 0 and value >= least
end

-- Gives back what was packed, in the order it was placed on each floor. Leaves out anything that makes no sense. A
-- filter or Mk that isn't in the game any more goes back to one that is.
function SavedLayout.unpack(floors: Floors): { Types.LayoutBuilding }
	local layout: { Types.LayoutBuilding } = {}
	for floor, buildings in floors do
		for _, building in buildings do
			local typeId, x, z, rot, tier = building[1], building[2], building[3], building[4], building[5]
			if
				type(typeId) == "string"
				and isWhole(x, 0)
				and isWhole(z, 0)
				and isWhole(rot, 0)
				and isWhole(tier, 1)
			then
				local entry: Types.LayoutBuilding =
					{ typeId = typeId, floor = floor, x = x, z = z, rot = rot, tier = tier }
				local def = Lookup.buildings[typeId]
				if def then
					entry.tier = math.min(tier, #def.tiers)
				end
				local setting = building[6]
				if type(setting) == "string" then
					if setting == Catalog.ANY_VARIANT_FILTER or Lookup.items[setting] then
						entry.filter = setting
					end
				elseif isWhole(setting, 1) then
					entry.config = setting
				end
				if building[7] == 1 then
					entry.paused = true
				end
				table.insert(layout, entry)
			end
		end
	end
	return layout
end

return SavedLayout
