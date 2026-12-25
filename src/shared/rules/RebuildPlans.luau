--!strict
-- Remembers what it would take to build each floor again (see Blueprints.rebuild), as that takes a while to work out and
-- is asked for all the time. A plan holds until the plot changes, or there is cash for the next part of it.

local Blueprints = require("./Blueprints")
local Grid = require("../sim/Grid")

type Kept = { plot: string, plan: Blueprints.Rebuild }

local RebuildPlans = {}
RebuildPlans.__index = RebuildPlans

export type RebuildPlans = typeof(setmetatable(
	{} :: {
		saved: Blueprints.Saved,
		kept: { [number]: Kept },
	},
	RebuildPlans
))

function RebuildPlans.new(saved: Blueprints.Saved): RebuildPlans
	return setmetatable({ saved = saved, kept = {} }, RebuildPlans)
end

-- Everything about a plot that a plan depends on, apart from the cash.
local function describe(plot: Blueprints.Plot): string
	local view = plot.view
	-- Recipes are only ever added.
	local recipes = 0
	for _ in plot.recipes or {} :: { [string]: boolean } do
		recipes += 1
	end
	local parts: { any } = { view.floors, plot.levels.belt_speed or 0, recipes }
	for floor = 1, view.floors do
		local cells = view.grid[floor]
		for key = 1, Grid.CELLS do
			local there = cells[key]
			if there and there.id ~= 0 and Grid.cell(there.x, there.z) == key then
				table.insert(parts, there.id)
				table.insert(parts, there.tier or 1)
				table.insert(parts, there.config or 0)
				-- One that is on its way may not have a number of its own yet.
				table.insert(parts, `{there.typeId}{there.rot}{there.paused == true} {floor} {key}`)
			end
		end
	end
	return table.concat(parts, " ")
end

-- What Blueprints.rebuild returns.
function RebuildPlans.plan(
	self: RebuildPlans,
	plot: Blueprints.Plot,
	floor: number,
	cash: number,
	pause: (() -> ())?
): Blueprints.Rebuild
	local now = describe(plot)
	local kept = self.kept[floor]
	if kept and kept.plot == now then
		local left = cash - kept.plan.price
		if left >= 0 and (kept.plan.next == nil or left < kept.plan.next) then
			return kept.plan
		end
	end
	local plan = Blueprints.rebuild(plot, self.saved, floor, cash, pause)
	self.kept[floor] = { plot = now, plan = plan }
	return plan
end

return RebuildPlans
