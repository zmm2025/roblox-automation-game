--!strict
-- What a building does at a Mk, for the upgrade preview: items a minute for a Drill, things made a minute for a
-- machine, and the boost a Generator gives, in percent. At the plot's usual speed, with no events or power.

local Content = require("../content/Content")
local Grid = require("../sim/Grid")
local Lookup = require("./Lookup")

local Throughput = {}

local TICKS_PER_MINUTE = Grid.TICKS_PER_SECOND * 60

-- The quickest recipe a machine has, in ticks.
local function quickest(machine: string): number?
	local best: number? = nil
	for _, recipe in Content.recipes do
		if recipe.machine == machine and not recipe.boosted then
			best = math.min(best or math.huge, recipe.ticks)
		end
	end
	return best
end

-- "rate" and how many a minute, "boost" and the percent, or nil for a building whose Mk changes neither.
function Throughput.of(typeId: string, tier: number): (("rate" | "boost")?, number)
	local def = Lookup.buildings[typeId]
	local level = def and def.tiers[tier]
	if level == nil then
		return nil, 0
	end
	if level.period then
		return "rate", TICKS_PER_MINUTE // level.period
	elseif level.boostPermille then
		return "boost", level.boostPermille // 10
	elseif def.kind == "machine" and level.speed then
		local ticks = quickest(typeId)
		if ticks then
			return "rate", TICKS_PER_MINUTE * level.speed // ticks
		end
	end
	return nil, 0
end

return Throughput
