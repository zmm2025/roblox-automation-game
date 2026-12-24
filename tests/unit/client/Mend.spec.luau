--!strict
-- Breaks one thing in a factory in the middle of each quest of layers 2 to 6 that is only waited out, does nothing but
-- what the guide says, and holds it to getting the quest going again in the real simulation. The factories and what is
-- broken come from a number, as in GuideWalk.spec.
--   MEND_RUNS=20 lune run tests/run client/Mend                 20 of each kind for each quest, from a new number
--   MEND_SEED=1234 MEND_RUNS=20 lune run tests/run client/Mend  the same from 1234

local process = require("@lune/process")

local factories = require("./factories")
local harness = require("../../harness")
local kit = require("../build/kit")
local mending = require("./mending")
local place = require("../../place")

local Content = place.load("src/shared/content/Content")
local Preview = place.load("src/client/build/Preview")

local describe, it, expect = harness.describe, harness.it, harness.expect

local USUAL_SEED = 1
local RUNS = tonumber(process.env.MEND_RUNS or "")
local FIRST_SEED = tonumber(process.env.MEND_SEED or "") or if RUNS then os.time() % 1_000_000 else USUAL_SEED
-- The most steps to put one thing right.
local MOST_STEPS = 4

local GEMS = mending.wanted({ kind = "sellTag", tag = "gem" })
-- The least that makes each item, out of the balance player's steps: one line of it.
local LEAN: { [string]: { string } } = {
	sunstone_bar = { "1-middle-forge" },
	sporeglass_ore = { "2-middle" },
	glowglass = { "2-rich-forge" },
	gem_common = { "2-geode-left-cracker" },
	prism_ore = { "3-middle" },
	prism_lens = { "3-rich-forge" },
	sun_prism = { "3-crown" },
	glow_lantern = { "3-lantern-1" },
	ember_ore = { "4-middle" },
	ember_ingot = { "4-rich-forge" },
	heat_engine = { "4-engine" },
	voltite_ore = { "5-middle" },
	bolt_crystal = { "5-rich-forge" },
	volt_coil = { "5-back-right-forge" },
	storm_battery = { "5-battery" },
	magma_cell = { "4-magma" },
	stardust = { "6-middle" },
	starsteel = { "6-rich-forge" },
	pocket_star = { "6-star" },
}

local function optionsFor(factory: any, layer: number, quest: number): any
	return { knows = factory.knows, has = mending.has(layer, quest), floors = layer, standing = layer }
end

-- Follows the guide, and says where it got stuck.
local function follow(world: any, items: { string }, options: any, random: mending.Random, most: number): { string }
	local followed = mending.follow(world, items, options, random, most)
	if not followed.ok then
		error(`{followed.why}, after {table.concat(followed.steps, " | ")}`, 0)
	end
	return followed.steps
end

describe("a quest whose line stops", function()
	for layer = 2, 6 do
		it(`is told what gets it going again, on layer {layer}`, function()
			local problems: { string } = {}
			local broken = 0
			for quest, def in Content.quests[layer] do
				local goal = def.goal
				if goal.kind ~= "sell" and goal.kind ~= "sellTag" then
					continue
				end
				local items = mending.wanted(goal)
				for index, kind in mending.KINDS do
					-- One of them for each quest, turn about, unless there are more runs.
					if RUNS == nil and (quest + layer) % #mending.KINDS + 1 ~= index then
						continue
					end
					for run = 1, RUNS or 1 do
						local random = mending.random((FIRST_SEED + run) * 1_000 + layer * 100 + quest * 10 + index)
						local factory = factories.by(layer, quest, LEAN[items[1]])
						mending.run(factory.world, mending.WARM_TICKS)
						-- One that a new recipe has stopped needs nothing more to go wrong.
						local runs = mending.sells(factory.world, items)
						local what = if runs then mending.spoil(factory.world, kind :: any, random) else "nothing"
						if what == nil or mending.sells(factory.world, items) then
							continue
						end
						broken += 1
						local options = optionsFor(factory, layer, quest)
						local ok, problem = pcall(follow :: any, factory.world, items, options, random, MOST_STEPS)
						if not ok then
							table.insert(problems, `quest {quest}, {kind}, {what}: {problem}`)
						end
					end
				end
			end
			if RUNS then
				print(`      layer {layer}: {broken} lines stopped, {#problems} left stuck, from {FIRST_SEED}`)
			end
			if #problems > 0 then
				error(table.concat(problems, "\n    "), 0)
			end
			expect(broken > 0).toBe(true)
		end)
	end

	it("is told how to begin when nothing makes what it asks for", function()
		for _, case in { { 2, 1, "sporeglass_ore" }, { 3, 2, "prism_lens" }, { 4, 2, "ember_ingot" } } :: { { any } } do
			local factory = factories.by(case[1], case[2], { "1-middle-forge" })
			follow(factory.world, { case[3] }, optionsFor(factory, case[1], case[2]), mending.random(FIRST_SEED), 4)
		end
	end)

	it("never goes without a step, whatever has to be made first", function()
		-- Each layer as it is once the line for the quest before is up, with nothing for this one's.
		for _, case in
			{
				{ 3, 4, "glow_lantern", { "2-rich-forge", "3-crown" } },
				{ 4, 4, "heat_engine", { "3-lantern-1", "4-rich-forge" } },
				{ 5, 4, "storm_battery", { "4-engine", "5-back-right-forge" } },
				{ 6, 3, "pocket_star", { "5-battery", "6-rich-forge" } },
			} :: { { any } }
		do
			local factory = factories.by(case[1], case[2], case[4])
			local options = optionsFor(factory, case[1], case[2])
			local followed = mending.follow(factory.world, { case[3] }, options, mending.random(FIRST_SEED), 8)
			expect(followed.ok or followed.isTold == true).toBe(true)
			expect(#followed.steps > 0).toBe(true)
			-- A place for a machine only when all that it takes gets there.
			expect(string.find(followed.steps[1], "^place_machine assembler [%w_]+ %d any") ~= nil).toBe(true)
		end
	end)

	it("only ever needs what is unlocked by then", function()
		for layer = 2, 6 do
			for quest, def in Content.quests[layer] do
				local goal = def.goal
				if goal.kind == "sell" or goal.kind == "sellTag" then
					local has = mending.has(layer, quest)
					local factory = factories.by(layer, quest, LEAN[mending.wanted(goal)[1]])
					factory.world:forEachBuilding(1, function(building)
						if
							building.typeId == "forge"
							or building.typeId == "assembler"
							or building.typeId == "cracker"
						then
							expect(`{layer} {quest} {building.typeId} {has(building.typeId)}`).toBe(
								`{layer} {quest} {building.typeId} true`
							)
						end
					end)
				end
			end
		end
	end)
end)

describe("layer 2's gem quest", function()
	local function drill(at: any, rot: number): (any, any)
		local factory = factories.by(2, 3, { "2-rich-forge", "2-middle-forge" })
		kit.apply(factory.world, {
			{ kind = "Place", typeId = "drill", floor = 2, x = at.x, z = at.z, rot = rot, tier = 1 },
		})
		mending.run(factory.world, 300)
		return factory.world, optionsFor(factory, 2, 3)
	end

	it("gets gems from a Drill on any Geode rock, whichever way it faces", function()
		for _, node in Content.floors[2].nodes do
			if node.item == "geode" then
				for rot = 0, 3 do
					local world, options = drill(node, rot)
					follow(world, GEMS, options, mending.random(FIRST_SEED), MOST_STEPS)
				end
			end
		end
	end)

	-- It said nothing at all.
	it("has a Drill at the back wall turned that leaves no room for a Cracker", function()
		local world, options = drill({ x = 10, z = 1 }, kit.N)
		local steps = follow(world, GEMS, options, mending.random(FIRST_SEED), MOST_STEPS)
		expect(steps[1]).toBe("turn_part drill  2 10,1")
	end)
end)

describe("old items on a belt", function()
	-- Sun Bars left on it from before, with a new Forge at its end.
	it("are to be cleared when a machine has no use for them", function()
		local factory = factories.by(1, 9, { "1-middle-forge" })
		local world = factory.world
		mending.run(world, mending.WARM_TICKS)
		expect(mending.spoil(world, "items", mending.random(FIRST_SEED)) ~= nil).toBe(true)
		expect(mending.sells(world, { "sunstone_bar" })).toBe(false)
		local fix = mending.ask(world, { "sunstone_bar" }, optionsFor(factory, 1, 9))
		expect(fix.id).toBe("clear_belt")
		expect(Preview.new(world, 1):building(fix.building.id).typeId).toBe("belt")
		expect(#follow(world, { "sunstone_bar" }, optionsFor(factory, 1, 9), mending.random(FIRST_SEED), 1)).toBe(1)
	end)
end)

describe("the place for a machine", function()
	-- A Drill on layer 2, with `belts` cells of Belt in front of it that end nowhere.
	local function placed(belts: number): any
		local factory = factories.by(2, 2, { "1-middle-forge" })
		local commands: { any } = {
			{ kind = "Place", typeId = "drill", floor = 2, x = 13, z = 5, rot = kit.S, tier = 1 },
		}
		for z = 7, 6 + belts do
			table.insert(commands, { kind = "Place", typeId = "belt", floor = 2, x = 13, z = z, rot = kit.S, tier = 1 })
		end
		kit.apply(factory.world, commands)
		return (mending.ask(factory.world, { "glowglass" }, optionsFor(factory, 2, 2)))
	end

	it("is on the Belt where one ends, and by the Drill only right in front of it", function()
		local atEnd = placed(4)
		expect(`{atEnd.id} {atEnd.pick} {atEnd.onBelt}`).toBe("place_machine forge true")
		local inFront = placed(0)
		expect(`{inFront.id} {inFront.pick} {inFront.onBelt}`).toBe("place_machine forge false")
	end)
end)
