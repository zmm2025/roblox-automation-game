--!strict
-- The factory that the pacing check's players build, put up in one go: every step has to fit, and every line has to run.

local Content = require("../../../src/shared/content/Content")
local Plans = require("../../../tools/balance/plans")
local Sim = require("../../../src/shared/sim/Sim")
local harness = require("../../harness")
local simkit = require("../../simkit")

local describe, it, expect = harness.describe, harness.it, harness.expect

local PLOT = 1
local WARM_TICKS = 1_500
local COUNT_TICKS = 600

local function levelOf(typeId: string): number
	for _, def in Content.buildings do
		if def.id == typeId then
			-- What goes with belts has the belts' Level, which is at its highest by the end.
			return if def.id == "belt" or def.tiersWith == "belt" then #def.tiers else 1
		end
	end
	error(`no building called {typeId}`)
end

-- Carries out every step but those left out, each after the ones it needs. Also returns what the rules refused.
local function build(without: { [string]: boolean }): (Sim.World, { string })
	local world = Sim.new(Content)
	world:addPlot(PLOT, 1)
	local refused: { string } = {}
	local step = ""
	local function apply(command: any)
		world:apply(PLOT, command)
		world:step()
		for _, event in world:drainStats(PLOT).events do
			if event.kind == "Rejected" then
				table.insert(refused, `{step}: {command.kind} {command.typeId or ""} {event.reason}`)
			end
		end
	end
	for floor = 2, #Content.floors do
		apply({ kind = "UnlockFloor", floor = floor })
	end
	for _, recipe in Content.recipes do
		if recipe.boosted then
			apply({ kind = "UnlockRecipe", recipeId = recipe.id })
		end
	end

	local steps: { [string]: Plans.Step } = {}
	for _, list in Plans do
		for _, each in list do
			steps[each.id] = each
		end
	end
	local done: { [string]: boolean } = table.clone(without)
	local function carryOut(each: Plans.Step)
		if done[each.id] then
			return
		end
		done[each.id] = true
		local replaces: { string } = each.replaces or {}
		for _, id in replaces do
			done[id] = true
		end
		local needs: { string } = each.needs or {}
		for _, id in needs do
			carryOut(steps[id])
		end
		step = each.id
		for _, op in each.ops do
			if op.kind == "belt" then
				for _, cell in op.cells do
					apply({
						kind = "Place",
						typeId = "belt",
						floor = op.floor,
						x = cell.x,
						z = cell.z,
						rot = cell.rot,
						tier = levelOf("belt"),
					})
				end
			elseif op.kind == "place" then
				apply({
					kind = "Place",
					typeId = op.typeId,
					floor = op.floor,
					x = op.x,
					z = op.z,
					rot = op.rot,
					filter = op.filter,
					config = op.config,
					tier = levelOf(op.typeId),
				})
			elseif op.kind == "clear" then
				for x = op.x0, op.x1 do
					for z = op.z0, op.z1 do
						local building = world:buildingAt(PLOT, op.floor, x, z)
						if building and building.id > 0 then
							apply({ kind = "Remove", id = building.id })
						end
					end
				end
			elseif op.kind == "tier" then
				local building = world:buildingAt(PLOT, op.floor, op.x, op.z)
				if building then
					apply({ kind = "SetTier", id = building.id, tier = op.tier })
				else
					table.insert(refused, `{step}: nothing to upgrade at {op.x}, {op.z}`)
				end
			end
		end
	end
	for _, list in Plans do
		for _, each in list do
			carryOut(each)
		end
	end
	return world, refused
end

-- What a factory sells once it is running.
local function sold(world: Sim.World): (string) -> number
	simkit.steps(world, WARM_TICKS)
	world:drainStats(PLOT)
	simkit.steps(world, COUNT_TICKS)
	local counts = world:drainStats(PLOT).soldCount
	return function(item)
		return simkit.total(counts, item)
	end
end

describe("the simulated players' factory", function()
	local whole, refused = build({})
	local all = sold(whole)

	it("fits, step by step", function()
		expect(refused).toEqual({})
	end)

	it("gives no machine an item it can't use", function()
		local stuck: { string } = {}
		whole:forEachBuilding(PLOT, function(building)
			local status = whole:view(PLOT, building.id)
			if status == "WrongItem" then
				table.insert(stuck, `{building.typeId} at {building.x}, {building.z} on floor {building.floor}`)
			end
		end)
		expect(stuck).toEqual({})
	end)

	it("earns more with each Double recipe's line than without", function()
		local without = build({ ["3-double-crown"] = true, ["6-rich-double"] = true, ["6-middle-double"] = true })
		local fewer = sold(without)
		expect(all("sun_prism") > fewer("sun_prism") * 1.4).toBe(true)
		expect(all("starsteel") > fewer("starsteel") * 1.1).toBe(true)
		-- And takes nothing from what the same belts carry elsewhere.
		expect(all("glow_lantern") >= fewer("glow_lantern") * 0.98).toBe(true)
		expect(all("pocket_star") >= fewer("pocket_star") * 0.98).toBe(true)
	end)
end)
