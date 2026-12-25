--!strict
-- Builds the simulated player's factories again after a Recore, a layer at a time, as the cash for them comes in, and
-- plays each step: it never earns less than before, and ends as it was. See tests/factories.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Blueprints = require("../../../src/shared/rules/Blueprints")
local Content = require("../../../src/shared/content/Content")
local Flow = require("../../../src/shared/rules/Flow")
local Lookup = require("../../../src/shared/rules/Lookup")
local Prices = require("../../../src/shared/rules/Prices")
local SavedLayout = require("../../../src/shared/rules/SavedLayout")
local Sim = require("../../../src/shared/sim/Sim")
local Types = require("../../../src/shared/sim/Types")
local Upgrades = require("../../../src/shared/rules/Upgrades")
local harness = require("../../harness")

local describe, it, expect = harness.describe, harness.it, harness.expect

local MINUTE = 600
-- How long new goods take to come through.
local SETTLE = 400
-- A rebuild goes by an estimate of what a line earns, which can be this far off when a Belt is full: a step on layer 5
-- costs 2.4%. What is sold in a minute also depends a little on where the items are when it starts.
local LEAST = 0.97

type Factory = { floors: SavedLayout.Floors, recipes: { [string]: boolean } }

-- What a gem is worth on average: one Ancient Gem is worth more than all else in a minute.
local function gemValue(recipes: { [string]: boolean }): number
	local recipe = Lookup.recipes[if recipes.crack_geode_rare then "crack_geode_rare" else "crack_geode"] :: any
	local total, weight = 0, 0
	for _, entry in recipe.weighted do
		total += entry.weight * Lookup.items[entry.item].value
		weight += entry.weight
	end
	return total / weight
end

-- What a plot sells in the next minute.
local function income(world: Sim.World, recipes: { [string]: boolean }): number
	for _ = 1, SETTLE do
		world:step()
	end
	world:drainStats(1)
	for _ = 1, MINUTE do
		world:step()
	end
	local gem = gemValue(recipes)
	local total = 0
	for itemId, variants in world:drainStats(1).soldCount :: { [string]: { [any]: number } } do
		local item = Lookup.items[itemId]
		for _, count in variants do
			total += count * (if item.kind == "gem" then gem else item.value)
		end
	end
	return total
end

local function press(
	world: Sim.World,
	saved: Blueprints.Saved,
	factory: Factory,
	floor: number,
	cash: number?
): Blueprints.Rebuild
	local plot = {
		view = world:placement(1),
		owned = Prices.count(world:layout(1)),
		levels = Upgrades.new(),
		recipes = factory.recipes,
	}
	local result = Blueprints.rebuild(plot, saved, floor, cash)
	for _, command in result.commands do
		world:apply(1, command)
	end
	world:step()
	for _, event in world:drainStats(1).events do
		expect(event.kind == "Rejected").toBe(false)
	end
	return result
end

-- What is on some floors, without what differs once it has been built again: the order, and the tiers of lanes, which
-- come from Belt Speed.
local function looks(layout: { Types.LayoutBuilding }): { string }
	local list = {}
	for _, entry in layout do
		local tier = if Upgrades.isLane(entry.typeId) then 0 else entry.tier or 1
		local setting = entry.filter or entry.config or 0
		table.insert(list, `{entry.floor} {entry.x} {entry.z} {entry.typeId} {entry.rot} Mk{tier} {setting}`)
	end
	table.sort(list)
	return list
end

for layer = 1, #Content.floors do
	describe(`layer {layer}`, function()
		it("earns no less after any rebuild, and is as it was in the end", function()
			local factory: Factory = serde.decode("json", fs.readFile(`tests/factories/layer{layer}.json`))
			local layout = SavedLayout.unpack(factory.floors)
			local saved = Blueprints.capture(layout)
			local world = Sim.new(Content)
			world:addPlot(1, 1)
			for id in factory.recipes do
				world:apply(1, { kind = "UnlockRecipe", recipeId = id })
			end
			for floor = 1, layer - 1 do
				press(world, saved, factory, floor)
				world:apply(1, { kind = "UnlockFloor", floor = floor + 1 })
				world:step()
			end

			local before = income(world, factory.recipes)
			-- The Belts, which are free, then the first thing there is cash for, and so on up to the lot.
			local first = press(world, saved, factory, layer, 0)
			expect(first.price).toBe(0)
			local cash = first.next :: number
			local most = first.left
			local step = (most / cash) ^ (1 / 5)
			local result: Blueprints.Rebuild
			for number = 1, 20 do
				result = press(world, saved, factory, layer, math.ceil(cash))
				expect(result.price <= math.ceil(cash)).toBe(true)
				local now = income(world, factory.recipes)
				if now < before * LEAST then
					error(`with {math.ceil(cash)} cash, it earns {now} a minute instead of {before}`)
				end
				if result.price > 0 then
					expect(now > 0).toBe(true)
				end
				before = now
				cash = if number < 5 then cash * step else 1e15
				if result.left == 0 then
					break
				end
			end
			expect(result.left).toBe(0)
			-- What the floors above had waiting for this one.
			for _ = 1, 3 do
				for floor = 1, layer do
					press(world, saved, factory, floor)
				end
			end
			expect(looks(world:layout(1))).toEqual(looks(layout))

			-- What it goes by is close enough.
			local flow = Flow.new(world:placement(1), factory.recipes)
			local share = flow:solve() * MINUTE / income(world, factory.recipes)
			expect(share > 0.8 and share < 1.2).toBe(true)
		end)
	end)
end
